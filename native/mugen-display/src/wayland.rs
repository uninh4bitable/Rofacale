//! hyprland-ctm-control-v1 client, with wlr-gamma-control-unstable-v1 as the fallback for
//! wlroots compositors such as Lilith. Either way the compositor keeps our colour transform only
//! while our objects live, and restores the output when they are destroyed or this process dies,
//! so a crash can never leave the screen tinted.
//!
//! Gamma ramps are per channel, so on that backend the matrix is reduced to its row sums: the
//! white point (warmth) and brightness are exact, cross-channel terms (saturation) are dropped.

use std::io::Write;
use std::os::fd::{AsFd, BorrowedFd};

use wayland_client::protocol::{wl_callback, wl_display, wl_output, wl_registry};
use wayland_client::{Connection, Dispatch, EventQueue, Proxy, QueueHandle};

use crate::color;

pub mod proto {
    #![allow(
        dead_code,
        non_camel_case_types,
        unused_unsafe,
        unused_variables,
        clippy::all
    )]
    use wayland_client;
    use wayland_client::protocol::*;
    pub mod __interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("protocols/hyprland-ctm-control-v1.xml");
    }
    use self::__interfaces::*;
    wayland_scanner::generate_client_code!("protocols/hyprland-ctm-control-v1.xml");
}

pub mod gamma_proto {
    #![allow(
        dead_code,
        non_camel_case_types,
        unused_unsafe,
        unused_variables,
        clippy::all
    )]
    use wayland_client;
    use wayland_client::protocol::*;
    pub mod __interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("protocols/wlr-gamma-control-unstable-v1.xml");
    }
    use self::__interfaces::*;
    wayland_scanner::generate_client_code!("protocols/wlr-gamma-control-unstable-v1.xml");
}

use gamma_proto::zwlr_gamma_control_manager_v1::ZwlrGammaControlManagerV1;
use gamma_proto::zwlr_gamma_control_v1::{self as gamma_ctl, ZwlrGammaControlV1};
use proto::hyprland_ctm_control_manager_v1::{self as ctm_mgr, HyprlandCtmControlManagerV1};

const CTM_INTERFACE: &str = "hyprland_ctm_control_manager_v1";
const GAMMA_INTERFACE: &str = "zwlr_gamma_control_manager_v1";
/// v2 adds `blocked`, the only way to learn another client owns the CTM.
const CTM_VERSION: u32 = 2;
const OUTPUT_VERSION: u32 = 4;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CtmStatus {
    /// No global yet (or not this compositor).
    Unavailable,
    /// Bound; waiting for the round trip that tells us whether we were blocked.
    Pending,
    Active,
    /// Another client holds the CTM; our requests would be ignored.
    Blocked,
}

impl CtmStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Unavailable => "unavailable",
            Self::Pending => "connecting",
            Self::Active => "active",
            Self::Blocked => "blocked",
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Backend {
    None,
    Ctm,
    Gamma,
}

impl Backend {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::None => "none",
            Self::Ctm => "hyprland-ctm-control-v1",
            Self::Gamma => "wlr-gamma-control-unstable-v1",
        }
    }
}

pub struct Output {
    global: u32,
    proxy: wl_output::WlOutput,
    pub name: String,
    pub description: String,
    gamma: Option<ZwlrGammaControlV1>,
    /// Ramp length the compositor asked for; 0 until `gamma_size` arrives.
    gamma_size: u32,
    gamma_failed: bool,
}

pub struct State {
    display: wl_display::WlDisplay,
    registry: wl_registry::WlRegistry,
    ctm_global: Option<(u32, u32)>,
    ctm: Option<HyprlandCtmControlManagerV1>,
    gamma_global: Option<(u32, u32)>,
    gamma: Option<ZwlrGammaControlManagerV1>,
    pub backend: Backend,
    pub status: CtmStatus,
    pub version: u32,
    pub outputs: Vec<Output>,
    /// Set when outputs or ownership change: the current matrix must be committed again.
    pub dirty: bool,
    /// Set when something the UI shows changed (outputs, status).
    pub changed: bool,
}

pub struct Wayland {
    conn: Connection,
    queue: EventQueue<State>,
    pub state: State,
}

impl Wayland {
    pub fn connect() -> Result<Self, String> {
        let conn = Connection::connect_to_env().map_err(|e| format!("wayland: {e}"))?;
        let queue = conn.new_event_queue();
        let qh = queue.handle();
        let display = conn.display();
        let registry = display.get_registry(&qh, ());
        let mut w = Self {
            conn,
            queue,
            state: State {
                display,
                registry,
                ctm_global: None,
                ctm: None,
                gamma_global: None,
                gamma: None,
                backend: Backend::None,
                status: CtmStatus::Unavailable,
                version: 0,
                outputs: Vec::new(),
                dirty: true,
                changed: true,
            },
        };
        // Globals, then the output names and the blocked verdict they trigger.
        w.queue
            .roundtrip(&mut w.state)
            .map_err(|e| format!("wayland: {e}"))?;
        // Every global is known now: gamma only where the compositor has no CTM.
        if w.state.ctm_global.is_none() && w.state.gamma_global.is_some() {
            let qh = w.queue.handle();
            w.state.bind_gamma(&qh);
        }
        w.queue
            .roundtrip(&mut w.state)
            .map_err(|e| format!("wayland: {e}"))?;
        Ok(w)
    }

    pub fn fd(&self) -> BorrowedFd<'_> {
        self.conn.as_fd()
    }

    /// Sends queued requests. A full socket is retried on the next loop turn.
    pub fn flush(&self) -> Result<(), String> {
        match self.conn.flush() {
            Ok(()) => Ok(()),
            Err(wayland_client::backend::WaylandError::Io(e))
                if e.kind() == std::io::ErrorKind::WouldBlock =>
            {
                Ok(())
            }
            Err(e) => Err(format!("wayland: {e}")),
        }
    }

    /// Reads whatever the compositor sent (the fd polled readable) and dispatches it.
    pub fn read_and_dispatch(&mut self) -> Result<(), String> {
        self.queue
            .dispatch_pending(&mut self.state)
            .map_err(|e| format!("wayland: {e}"))?;
        if let Some(guard) = self.queue.prepare_read() {
            match guard.read() {
                Ok(_) => {}
                Err(wayland_client::backend::WaylandError::Io(e))
                    if e.kind() == std::io::ErrorKind::WouldBlock => {}
                Err(e) => return Err(format!("wayland: {e}")),
            }
        }
        self.queue
            .dispatch_pending(&mut self.state)
            .map_err(|e| format!("wayland: {e}"))?;
        Ok(())
    }

    /// Before polling: anything already queued must be dispatched, or poll would sleep on it.
    pub fn dispatch_pending(&mut self) -> Result<(), String> {
        self.queue
            .dispatch_pending(&mut self.state)
            .map(|_| ())
            .map_err(|e| format!("wayland: {e}"))
    }

    /// Commits `m` to every output. Returns false when nothing was sent.
    pub fn commit(&mut self, m: &[f64; 9]) -> bool {
        if self.state.status != CtmStatus::Active || !color::valid_ctm(m) {
            return false;
        }
        if self.state.backend == Backend::Gamma {
            return self.commit_gamma(m);
        }
        let Some(mgr) = &self.state.ctm else {
            return false;
        };
        for o in &self.state.outputs {
            mgr.set_ctm_for_output(
                &o.proxy, m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8],
            );
        }
        mgr.commit();
        self.state.dirty = false;
        true
    }

    /// Row sums of `m` as per-channel ramps on every output that announced its ramp size.
    fn commit_gamma(&mut self, m: &[f64; 9]) -> bool {
        let gains =
            [m[0] + m[1] + m[2], m[3] + m[4] + m[5], m[6] + m[7] + m[8]].map(|g| g.clamp(0.0, 1.0));
        let mut sent = false;
        for o in &self.state.outputs {
            let (Some(ctl), size) = (&o.gamma, o.gamma_size) else {
                continue;
            };
            if size == 0 || o.gamma_failed {
                continue;
            }
            match gamma_table(size, gains) {
                Ok(fd) => {
                    ctl.set_gamma(fd.as_fd());
                    sent = true;
                }
                Err(e) => eprintln!("mugen-display: gamma table: {e}"),
            }
        }
        if sent {
            self.state.dirty = false;
        }
        sent
    }

    /// Bind the CTM global again after a block; another client may have let go.
    pub fn retry(&mut self) {
        if self.state.status != CtmStatus::Blocked {
            return;
        }
        if self.state.backend == Backend::Gamma {
            let qh = self.queue.handle();
            self.state.drop_gamma();
            self.state.bind_gamma(&qh);
            return;
        }
        if let Some(old) = self.state.ctm.take() {
            old.destroy();
        }
        let qh = self.queue.handle();
        self.state.bind_ctm(&qh);
    }

    /// Destroying the manager resets every output to identity.
    pub fn release(&mut self) {
        if let Some(mgr) = self.state.ctm.take() {
            mgr.destroy();
        }
        self.state.drop_gamma();
        self.state.status = CtmStatus::Unavailable;
        let _ = self.conn.flush();
    }
}

/// A sealed memfd holding the red, green and blue ramps (u16, native endian) for `gains`.
fn gamma_table(size: u32, gains: [f64; 3]) -> Result<std::fs::File, String> {
    let fd = rustix::fs::memfd_create("mugen-gamma", rustix::fs::MemfdFlags::CLOEXEC)
        .map_err(|e| e.to_string())?;
    let mut file = std::fs::File::from(fd);
    let n = size as usize;
    let last = (n.max(2) - 1) as f64;
    let mut buf = Vec::with_capacity(n * 3 * 2);
    for g in gains {
        for i in 0..n {
            let v = (i as f64 / last * g * 65535.0).round().clamp(0.0, 65535.0) as u16;
            buf.extend_from_slice(&v.to_ne_bytes());
        }
    }
    file.write_all(&buf).map_err(|e| e.to_string())?;
    Ok(file)
}

impl State {
    fn bind_gamma(&mut self, qh: &QueueHandle<State>) {
        let Some((name, version)) = self.gamma_global else {
            return;
        };
        let mgr =
            self.registry
                .bind::<ZwlrGammaControlManagerV1, _, _>(name, version.min(1), qh, ());
        for o in &mut self.outputs {
            o.gamma = Some(mgr.get_gamma_control(&o.proxy, qh, o.global));
            o.gamma_size = 0;
            o.gamma_failed = false;
        }
        self.gamma = Some(mgr);
        self.backend = Backend::Gamma;
        self.version = version.min(1);
        self.status = CtmStatus::Pending;
        self.changed = true;
    }

    fn drop_gamma(&mut self) {
        for o in &mut self.outputs {
            if let Some(ctl) = o.gamma.take() {
                ctl.destroy();
            }
            o.gamma_size = 0;
        }
        if let Some(mgr) = self.gamma.take() {
            mgr.destroy();
        }
    }

    /// Active once any output reports its ramp size; blocked when one is owned by another client.
    fn gamma_status(&mut self) {
        let failed = self.outputs.iter().any(|o| o.gamma_failed);
        let ready = self.outputs.iter().any(|o| o.gamma_size > 0);
        let status = if failed {
            CtmStatus::Blocked
        } else if ready {
            CtmStatus::Active
        } else {
            CtmStatus::Pending
        };
        if status != self.status {
            self.status = status;
            self.dirty = true;
            self.changed = true;
        }
    }

    fn bind_ctm(&mut self, qh: &QueueHandle<State>) {
        let Some((name, version)) = self.ctm_global else {
            return;
        };
        let v = version.min(CTM_VERSION);
        self.backend = Backend::Ctm;
        self.ctm = Some(
            self.registry
                .bind::<HyprlandCtmControlManagerV1, _, _>(name, v, qh, ()),
        );
        self.version = v;
        if v >= 2 {
            // `blocked` is sent at bind time; a sync after it closes the window.
            self.status = CtmStatus::Pending;
            self.display.sync(qh, SyncTag::CtmBind);
        } else {
            // v1 cannot report a block, so ownership is assumed.
            self.status = CtmStatus::Active;
            self.dirty = true;
        }
        self.changed = true;
    }
}

#[derive(Clone, Copy)]
enum SyncTag {
    CtmBind,
}

impl Dispatch<wl_registry::WlRegistry, ()> for State {
    fn event(
        state: &mut Self,
        registry: &wl_registry::WlRegistry,
        event: wl_registry::Event,
        _: &(),
        _: &Connection,
        qh: &QueueHandle<Self>,
    ) {
        match event {
            wl_registry::Event::Global {
                name,
                interface,
                version,
            } => {
                if interface == wl_output::WlOutput::interface().name {
                    let proxy = registry.bind::<wl_output::WlOutput, _, _>(
                        name,
                        version.min(OUTPUT_VERSION),
                        qh,
                        name,
                    );
                    let gamma = state
                        .gamma
                        .as_ref()
                        .map(|mgr| mgr.get_gamma_control(&proxy, qh, name));
                    state.outputs.push(Output {
                        global: name,
                        proxy,
                        name: String::new(),
                        description: String::new(),
                        gamma,
                        gamma_size: 0,
                        gamma_failed: false,
                    });
                    state.dirty = true;
                    state.changed = true;
                } else if interface == GAMMA_INTERFACE && state.gamma_global.is_none() {
                    state.gamma_global = Some((name, version));
                } else if interface == CTM_INTERFACE && state.ctm_global.is_none() {
                    state.ctm_global = Some((name, version));
                    state.bind_ctm(qh);
                }
            }
            wl_registry::Event::GlobalRemove { name } => {
                if let Some(i) = state.outputs.iter().position(|o| o.global == name) {
                    let o = state.outputs.remove(i);
                    if let Some(ctl) = &o.gamma {
                        ctl.destroy();
                    }
                    if o.proxy.version() >= 3 {
                        o.proxy.release();
                    }
                    state.changed = true;
                } else if state.ctm_global.map(|(n, _)| n) == Some(name) {
                    state.ctm_global = None;
                    state.ctm = None;
                    state.status = CtmStatus::Unavailable;
                    state.changed = true;
                }
            }
            _ => {}
        }
    }
}

impl Dispatch<wl_output::WlOutput, u32> for State {
    fn event(
        state: &mut Self,
        _: &wl_output::WlOutput,
        event: wl_output::Event,
        global: &u32,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let Some(o) = state.outputs.iter_mut().find(|o| o.global == *global) else {
            return;
        };
        match event {
            wl_output::Event::Name { name } => {
                o.name = name;
                state.changed = true;
            }
            wl_output::Event::Description { description } => {
                o.description = description;
                state.changed = true;
            }
            _ => {}
        }
    }
}

impl Dispatch<HyprlandCtmControlManagerV1, ()> for State {
    fn event(
        state: &mut Self,
        mgr: &HyprlandCtmControlManagerV1,
        event: ctm_mgr::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        // `blocked` is the manager's only event. The protocol asks a blocked client to destroy it.
        let ctm_mgr::Event::Blocked = event;
        mgr.destroy();
        if state.ctm.as_ref() == Some(mgr) {
            state.ctm = None;
        }
        state.status = CtmStatus::Blocked;
        state.changed = true;
    }
}

impl Dispatch<ZwlrGammaControlManagerV1, ()> for State {
    fn event(
        _: &mut Self,
        _: &ZwlrGammaControlManagerV1,
        _: <ZwlrGammaControlManagerV1 as Proxy>::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        // The manager has no events.
    }
}

impl Dispatch<ZwlrGammaControlV1, u32> for State {
    fn event(
        state: &mut Self,
        ctl: &ZwlrGammaControlV1,
        event: gamma_ctl::Event,
        global: &u32,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let Some(o) = state.outputs.iter_mut().find(|o| o.global == *global) {
            match event {
                gamma_ctl::Event::GammaSize { size } => o.gamma_size = size,
                gamma_ctl::Event::Failed => {
                    // Another client owns this output's gamma; the object is dead now.
                    o.gamma_failed = true;
                    o.gamma = None;
                    ctl.destroy();
                }
            }
        }
        state.gamma_status();
    }
}

impl Dispatch<wl_callback::WlCallback, SyncTag> for State {
    fn event(
        state: &mut Self,
        _: &wl_callback::WlCallback,
        event: wl_callback::Event,
        tag: &SyncTag,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        // The only callback we create is the one after binding the CTM manager.
        let SyncTag::CtmBind = tag;
        if let wl_callback::Event::Done { .. } = event
            && state.status == CtmStatus::Pending
            && state.ctm.is_some()
        {
            state.status = CtmStatus::Active;
            state.dirty = true;
            state.changed = true;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::gamma_table;
    use std::io::{Read, Seek, SeekFrom};

    fn ramps(size: u32, gains: [f64; 3]) -> Vec<u16> {
        let mut f = gamma_table(size, gains).unwrap();
        f.seek(SeekFrom::Start(0)).unwrap();
        let mut b = Vec::new();
        f.read_to_end(&mut b).unwrap();
        b.chunks(2)
            .map(|c| u16::from_ne_bytes([c[0], c[1]]))
            .collect()
    }

    #[test]
    fn identity_ramp_spans_the_range() {
        let r = ramps(256, [1.0, 1.0, 1.0]);
        assert_eq!(r.len(), 3 * 256);
        assert_eq!((r[0], r[255], r[256], r[767]), (0, 65535, 0, 65535));
    }

    #[test]
    fn gains_scale_each_channel() {
        let r = ramps(4, [1.0, 0.5, 0.0]);
        assert_eq!(&r[0..4], &[0, 21845, 43690, 65535]);
        assert_eq!(r[7], 32768);
        assert_eq!(&r[8..12], &[0, 0, 0, 0]);
    }
}
