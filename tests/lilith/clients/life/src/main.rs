// life NAME STEP...   a toplevel that goes through the given steps, for lifetime tests.
// map | null (attach no buffer) | commit | inhibit | uninhibit | deco | undeco | wait MS | destroy |
// output NAME on|off | lock | unlock (the session, with a surface on each output there is or comes) | hold (until killed)
use std::io::Write;
use std::os::fd::{AsFd, FromRawFd};
use wayland_client::{delegate_noop, protocol::{wl_buffer::WlBuffer, wl_compositor::WlCompositor, wl_output::WlOutput, wl_registry, wl_shm::{self, WlShm}, wl_shm_pool::WlShmPool, wl_surface::WlSurface}, Connection, Dispatch, EventQueue, Proxy, QueueHandle, event_created_child};
use wayland_protocols::ext::session_lock::v1::client::{ext_session_lock_manager_v1::ExtSessionLockManagerV1, ext_session_lock_surface_v1::{self, ExtSessionLockSurfaceV1}, ext_session_lock_v1::{self, ExtSessionLockV1}};
use wayland_protocols::wp::idle_inhibit::zv1::client::{zwp_idle_inhibit_manager_v1::ZwpIdleInhibitManagerV1, zwp_idle_inhibitor_v1::ZwpIdleInhibitorV1};
use wayland_protocols::xdg::decoration::zv1::client::{zxdg_decoration_manager_v1::ZxdgDecorationManagerV1, zxdg_toplevel_decoration_v1::ZxdgToplevelDecorationV1};
use wayland_protocols::xdg::shell::client::{xdg_surface::{self, XdgSurface}, xdg_toplevel::XdgToplevel, xdg_wm_base::{self, XdgWmBase}};
use wayland_protocols_wlr::output_management::v1::client::{zwlr_output_configuration_head_v1::ZwlrOutputConfigurationHeadV1, zwlr_output_configuration_v1::{self, ZwlrOutputConfigurationV1}, zwlr_output_head_v1::{self, ZwlrOutputHeadV1}, zwlr_output_manager_v1::{self, ZwlrOutputManagerV1}, zwlr_output_mode_v1::ZwlrOutputModeV1};

#[derive(Default)]
struct St { comp: Option<WlCompositor>, shm: Option<WlShm>, wm: Option<XdgWmBase>, idle: Option<ZwpIdleInhibitManagerV1>, deco: Option<ZxdgDecorationManagerV1>, om: Option<ZwlrOutputManagerV1>, heads: Vec<(ZwlrOutputHeadV1, String, bool)>, serial: u32, configured: u32, answer: Option<&'static str>,
    lm: Option<ExtSessionLockManagerV1>, lock: Option<ExtSessionLockV1>, locked: bool, screens: Vec<Screen> }
struct Screen { global: u32, output: WlOutput, shown: Option<(WlSurface, ExtSessionLockSurfaceV1)> }
impl St {
    fn cover(&mut self, qh: &QueueHandle<Self>) {
        let (Some(lock), Some(comp)) = (&self.lock, &self.comp) else { return };
        for x in self.screens.iter_mut().filter(|x| x.shown.is_none()) {
            let surf = comp.create_surface(qh, ());
            let ls = lock.get_lock_surface(&surf, &x.output, qh, surf.clone());
            x.shown = Some((surf, ls));
        }
    }
}
impl Dispatch<wl_registry::WlRegistry, ()> for St {
    fn event(s: &mut Self, r: &wl_registry::WlRegistry, e: wl_registry::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_registry::Event::Global { name, interface, version } = e {
            match interface.as_str() {
                "wl_compositor" => s.comp = Some(r.bind(name, version.min(4), qh, ())),
                "wl_shm" => s.shm = Some(r.bind(name, 1, qh, ())),
                "xdg_wm_base" => s.wm = Some(r.bind(name, version.min(3), qh, ())),
                "zwp_idle_inhibit_manager_v1" => s.idle = Some(r.bind(name, 1, qh, ())),
                "zxdg_decoration_manager_v1" => s.deco = Some(r.bind(name, 1, qh, ())),
                "zwlr_output_manager_v1" if std::env::args().any(|a| a == "output") => s.om = Some(r.bind(name, version.min(4), qh, ())),
                "ext_session_lock_manager_v1" => s.lm = Some(r.bind(name, 1, qh, ())),
                "wl_output" if std::env::args().any(|a| a == "lock") => { s.screens.push(Screen { global: name, output: r.bind(name, version.min(3), qh, ()), shown: None }); s.cover(qh); }
                _ => {}
            }
        } else if let wl_registry::Event::GlobalRemove { name } = e {
            if let Some(i) = s.screens.iter().position(|x| x.global == name) {
                let x = s.screens.remove(i);
                if let Some((surf, ls)) = x.shown { ls.destroy(); surf.destroy(); }
                x.output.release();
            }
        }
    }
}
impl Dispatch<ExtSessionLockSurfaceV1, WlSurface> for St {
    fn event(s: &mut Self, ls: &ExtSessionLockSurfaceV1, e: ext_session_lock_surface_v1::Event, surf: &WlSurface, _: &Connection, qh: &QueueHandle<Self>) {
        if let ext_session_lock_surface_v1::Event::Configure { serial, width, height } = e {
            ls.ack_configure(serial); surf.attach(Some(&buffer(s, qh, width as i32, height as i32)), 0, 0); surf.commit();
        }
    }
}
impl Dispatch<ExtSessionLockV1, ()> for St {
    fn event(s: &mut Self, _: &ExtSessionLockV1, e: ext_session_lock_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        s.locked = matches!(e, ext_session_lock_v1::Event::Locked);
    }
}
impl Dispatch<XdgWmBase, ()> for St {
    fn event(_: &mut Self, wm: &XdgWmBase, e: xdg_wm_base::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_wm_base::Event::Ping { serial } = e { wm.pong(serial); }
    }
}
impl Dispatch<XdgSurface, ()> for St {
    fn event(s: &mut Self, xs: &XdgSurface, e: xdg_surface::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_surface::Event::Configure { serial } = e { xs.ack_configure(serial); s.configured += 1; }
    }
}
impl Dispatch<ZwlrOutputManagerV1, ()> for St {
    fn event(s: &mut Self, _: &ZwlrOutputManagerV1, e: zwlr_output_manager_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match e { zwlr_output_manager_v1::Event::Head { head } => s.heads.push((head, String::new(), false)),
            zwlr_output_manager_v1::Event::Done { serial } => s.serial = serial, _ => {} }
    }
    event_created_child!(St, ZwlrOutputManagerV1, [zwlr_output_manager_v1::EVT_HEAD_OPCODE => (ZwlrOutputHeadV1, ())]);
}
impl Dispatch<ZwlrOutputHeadV1, ()> for St {
    fn event(s: &mut Self, h: &ZwlrOutputHeadV1, e: zwlr_output_head_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        let Some(x) = s.heads.iter_mut().find(|x| &x.0 == h) else { return };
        match e { zwlr_output_head_v1::Event::Name { name } => x.1 = name,
            zwlr_output_head_v1::Event::Enabled { enabled } => x.2 = enabled != 0, _ => {} }
    }
    event_created_child!(St, ZwlrOutputHeadV1, [zwlr_output_head_v1::EVT_MODE_OPCODE => (ZwlrOutputModeV1, ())]);
}
impl Dispatch<ZwlrOutputConfigurationV1, ()> for St {
    fn event(s: &mut Self, _: &ZwlrOutputConfigurationV1, e: zwlr_output_configuration_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        s.answer = Some(match e { zwlr_output_configuration_v1::Event::Succeeded => "ok", zwlr_output_configuration_v1::Event::Failed => "failed", _ => "cancelled" });
    }
}
delegate_noop!(St: ignore WlCompositor);
delegate_noop!(St: ignore WlShm);
delegate_noop!(St: ignore WlOutput);
delegate_noop!(St: ignore ExtSessionLockManagerV1);
delegate_noop!(St: ignore WlShmPool);
delegate_noop!(St: ignore WlBuffer);
delegate_noop!(St: ignore WlSurface);
delegate_noop!(St: ignore XdgToplevel);
delegate_noop!(St: ignore ZwpIdleInhibitManagerV1);
delegate_noop!(St: ignore ZwpIdleInhibitorV1);
delegate_noop!(St: ignore ZxdgDecorationManagerV1);
delegate_noop!(St: ignore ZxdgToplevelDecorationV1);
delegate_noop!(St: ignore ZwlrOutputModeV1);
delegate_noop!(St: ignore ZwlrOutputConfigurationHeadV1);

fn buffer(st: &St, qh: &QueueHandle<St>, w: i32, h: i32) -> WlBuffer {
    let mut f = unsafe { std::fs::File::from_raw_fd(libc::memfd_create(c"b".as_ptr(), 0)) };
    f.write_all(&vec![0xa0u8; (w * h * 4) as usize]).unwrap();
    st.shm.as_ref().unwrap().create_pool(f.as_fd(), w * h * 4, qh, ()).create_buffer(0, w, h, w * 4, wl_shm::Format::Xrgb8888, qh, ())
}
fn trip(q: &mut EventQueue<St>, st: &mut St, at: &str) {
    if let Err(e) = q.roundtrip(st) { println!("connection lost at {at}: {e}"); std::process::exit(3); }
}

fn main() {
    let a: Vec<String> = std::env::args().skip(1).collect();
    let conn = Connection::connect_to_env().unwrap();
    let mut q = conn.new_event_queue(); let qh = q.handle();
    conn.display().get_registry(&qh, ());
    let mut st = St::default(); trip(&mut q, &mut st, "start"); trip(&mut q, &mut st, "start");
    let surf = st.comp.as_ref().unwrap().create_surface(&qh, ());
    let mut role: Option<(XdgSurface, XdgToplevel)> = None;
    let (mut inh, mut deco) = (None, None);
    let mut i = 1;
    while i < a.len() {
        let step = a[i].clone();
        match step.as_str() {
            "map" => {
                let r = role.get_or_insert_with(|| { let xs = st.wm.as_ref().unwrap().get_xdg_surface(&surf, &qh, ()); let tl = xs.get_toplevel(&qh, ()); tl.set_app_id(a[0].clone()); tl.set_title(a[0].clone()); (xs, tl) });
                let _ = r; let c0 = st.configured; surf.commit();
                while st.configured == c0 { if let Err(e) = q.blocking_dispatch(&mut st) { println!("connection lost at map: {e}"); std::process::exit(3); } }
                surf.attach(Some(&buffer(&st, &qh, 400, 300)), 0, 0); surf.damage(0, 0, 400, 300); surf.commit();
            }
            "role" => { let xs = st.wm.as_ref().unwrap().get_xdg_surface(&surf, &qh, ()); let tl = xs.get_toplevel(&qh, ()); tl.set_app_id(a[0].clone()); role = Some((xs, tl)); }
            "null" => { surf.attach(None, 0, 0); surf.commit(); }
            "commit" => surf.commit(),
            "inhibit" => inh = Some(st.idle.as_ref().unwrap().create_inhibitor(&surf, &qh, ())),
            "uninhibit" => inh.take().unwrap().destroy(),
            "deco" => deco = Some(st.deco.as_ref().unwrap().get_toplevel_decoration(&role.as_ref().unwrap().1, &qh, ())),
            "undeco" => deco.take().unwrap().destroy(),
            "destroy" => { let (xs, tl) = role.take().unwrap(); tl.destroy(); xs.destroy(); }
            "wait" => { i += 1; let end = std::time::Instant::now() + std::time::Duration::from_millis(a[i].parse().unwrap()); while std::time::Instant::now() < end { std::thread::sleep(std::time::Duration::from_millis(20)); trip(&mut q, &mut st, "wait"); } }
            "hold" => loop { std::thread::sleep(std::time::Duration::from_millis(50)); trip(&mut q, &mut st, "hold"); },
            "output" => {
                let (name, on) = (a[i + 1].clone(), a[i + 2] == "on"); i += 2;
                let om = st.om.clone().unwrap(); let cfg = om.create_configuration(st.serial, &qh, ());
                for (h, n, e) in &st.heads { if !h.is_alive() { continue; } if if *n == name { on } else { *e } { cfg.enable_head(h, &qh, ()); } else { cfg.disable_head(h); } }
                st.answer = None; cfg.apply(); trip(&mut q, &mut st, "output"); trip(&mut q, &mut st, "output");
                println!("output {name} {}: {}", if on { "on" } else { "off" }, st.answer.unwrap_or("no answer"));
            }
            "lock" => { st.lock = Some(st.lm.as_ref().unwrap().lock(&qh, ())); st.cover(&qh); trip(&mut q, &mut st, "lock"); trip(&mut q, &mut st, "lock"); println!("locked {}", st.locked); }
            "unlock" => {
                let lock = st.lock.take().unwrap(); lock.unlock_and_destroy();
                for x in &mut st.screens { if let Some((surf, ls)) = x.shown.take() { ls.destroy(); surf.destroy(); } }
            }
            x => { eprintln!("unknown step {x}"); std::process::exit(2); }
        }
        trip(&mut q, &mut st, &step);
        i += 1;
    }
    println!("done");
}
