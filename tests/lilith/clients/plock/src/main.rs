// Test client: a (fullscreen) toplevel that locks or confines the pointer once it has pointer
// focus, and prints what it receives: enter/leave, absolute motion, relative motion (accelerated
// and unaccelerated deltas), locked/unlocked, confined/unconfined, its configure size.
//   plock [lock|confine|none] [fs|win] [SECONDS]
//   PLOCK_TEAR=1: ask for async presentation (wp_tearing_control_v1) and redraw every ~7 ms.
//   PLOCK_LAT=MS: redraw every MS ms without waiting for frame callbacks (a GPU-bound game) and
//   report commit->presented latency from wp_presentation (zero-copy = direct scan-out).
//   PLOCK_HALF=1: the right half is clear, and only the left one is declared opaque.
//   PLOCK_HALF=later: the same, after a second with a buffer that has no alpha.
//   PLOCK_DRAG=1: a button press starts a drag and drop inside the client. Keys are printed always.
#![allow(clippy::all)]
macro_rules! proto {
    ($m:ident, $f:literal) => {
        pub mod $m {
            #![allow(dead_code, non_camel_case_types, unused_unsafe, unused_variables, unused_imports)]
            use wayland_client;
            use wayland_client::protocol::*;
            pub mod __interfaces {
                use wayland_client::protocol::__interfaces::*;
                wayland_scanner::generate_interfaces!($f);
            }
            use self::__interfaces::*;
            wayland_scanner::generate_client_code!($f);
        }
    };
}
proto!(xdg, "protocols/xdg-shell.xml");
proto!(pc, "protocols/pointer-constraints-unstable-v1.xml");
proto!(rp, "protocols/relative-pointer-unstable-v1.xml");
proto!(tc, "protocols/tearing-control-v1.xml");
proto!(pt, "protocols/presentation-time.xml");

use pc::zwp_confined_pointer_v1::{self, ZwpConfinedPointerV1};
use pc::zwp_locked_pointer_v1::{self, ZwpLockedPointerV1};
use pc::zwp_pointer_constraints_v1::{Lifetime, ZwpPointerConstraintsV1};
use rp::zwp_relative_pointer_manager_v1::ZwpRelativePointerManagerV1;
use rp::zwp_relative_pointer_v1::{self, ZwpRelativePointerV1};
use std::os::fd::{AsFd, FromRawFd, OwnedFd};
use std::time::{Duration, Instant};
use wayland_client::{
    delegate_noop,
    protocol::{
        wl_buffer::WlBuffer, wl_compositor::WlCompositor, wl_data_device::{self, WlDataDevice}, wl_data_device_manager::WlDataDeviceManager,
        wl_data_offer::WlDataOffer, wl_keyboard::{self, WlKeyboard}, wl_pointer::{self, WlPointer}, wl_region::WlRegion, wl_registry,
        wl_seat::{self, WlSeat}, wl_shm::{self, WlShm}, wl_shm_pool::WlShmPool, wl_surface::WlSurface,
    },
    Connection, Dispatch, QueueHandle, WEnum,
};
use xdg::xdg_surface::{self, XdgSurface};
use xdg::xdg_toplevel::{self, XdgToplevel};
use xdg::xdg_wm_base::{self, XdgWmBase};

#[derive(Default)]
struct St {
    comp: Option<WlCompositor>,
    shm: Option<WlShm>,
    wm: Option<XdgWmBase>,
    seat: Option<WlSeat>,
    cons: Option<ZwpPointerConstraintsV1>,
    tear: Option<tc::wp_tearing_control_manager_v1::WpTearingControlManagerV1>,
    pres: Option<pt::wp_presentation::WpPresentation>,
    clock: i32,
    half: bool,
    keyboard: Option<WlKeyboard>,
    data: Option<WlDataDeviceManager>,
    device: Option<WlDataDevice>,
    origin: Option<WlSurface>,
    commits: Vec<f64>,
    trace: Option<Vec<(f64, f64, u32)>>,
    lat: Vec<(f64, bool)>,
    discarded: u32,
    refresh_ns: u32,
    relm: Option<ZwpRelativePointerManagerV1>,
    pointer: Option<WlPointer>,
    configured: bool,
    need_commit: bool,
    size: (i32, i32),
    entered: bool,
    want_constraint: bool,
    t0: Option<Instant>,
}
impl St {
    fn t(&self) -> f64 { self.t0.map(|t| t.elapsed().as_secs_f64()).unwrap_or(0.0) }
}
impl Dispatch<wl_registry::WlRegistry, ()> for St {
    fn event(s: &mut Self, r: &wl_registry::WlRegistry, e: wl_registry::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_registry::Event::Global { name, interface, version } = e {
            match interface.as_str() {
                "wl_compositor" => s.comp = Some(r.bind(name, version.min(4), qh, ())),
                "wl_shm" => s.shm = Some(r.bind(name, 1, qh, ())),
                "wl_data_device_manager" => s.data = Some(r.bind(name, 1, qh, ())),
                "xdg_wm_base" => s.wm = Some(r.bind(name, version.min(3), qh, ())),
                "wl_seat" => s.seat = Some(r.bind(name, version.min(5), qh, ())),
                "zwp_pointer_constraints_v1" => s.cons = Some(r.bind(name, 1, qh, ())),
                "zwp_relative_pointer_manager_v1" => s.relm = Some(r.bind(name, 1, qh, ())),
                "wp_tearing_control_manager_v1" => s.tear = Some(r.bind(name, 1, qh, ())),
                "wp_presentation" => s.pres = Some(r.bind(name, 1, qh, ())),
                _ => {}
            }
        }
    }
}
impl Dispatch<XdgWmBase, ()> for St {
    fn event(_: &mut Self, wm: &XdgWmBase, e: xdg_wm_base::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_wm_base::Event::Ping { serial } = e { wm.pong(serial); }
    }
}
impl Dispatch<XdgSurface, ()> for St {
    fn event(s: &mut Self, xs: &XdgSurface, e: xdg_surface::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_surface::Event::Configure { serial } = e { xs.ack_configure(serial); s.configured = true; s.need_commit = true; }
    }
}
impl Dispatch<XdgToplevel, ()> for St {
    fn event(s: &mut Self, _: &XdgToplevel, e: xdg_toplevel::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_toplevel::Event::Configure { width, height, states } = e {
            if width > 0 && height > 0 { s.size = (width, height); }
            let has = |state: xdg_toplevel::State| states.chunks_exact(4)
                .any(|bytes| bytes == (state as u32).to_ne_bytes());
            println!("{:7.3} configure {}x{} fullscreen={} activated={}", s.t(), width, height,
                has(xdg_toplevel::State::Fullscreen), has(xdg_toplevel::State::Activated));
        }
    }
}
impl Dispatch<WlSeat, ()> for St {
    fn event(s: &mut Self, seat: &WlSeat, e: wl_seat::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_seat::Event::Capabilities { capabilities: WEnum::Value(c) } = e {
            if c.contains(wl_seat::Capability::Pointer) && s.pointer.is_none() {
                let p = seat.get_pointer(qh, ());
                if let Some(m) = &s.relm { m.get_relative_pointer(&p, qh, ()); }
                s.pointer = Some(p);
            }
            if c.contains(wl_seat::Capability::Keyboard) && s.keyboard.is_none() {
                s.keyboard = Some(seat.get_keyboard(qh, ()));
            }
        }
    }
}
impl Dispatch<WlPointer, ()> for St {
    fn event(s: &mut Self, _: &WlPointer, e: wl_pointer::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if s.trace.is_some() { return; }
        match e {
            wl_pointer::Event::Enter { surface_x, surface_y, .. } => {
                s.entered = true;
                println!("{:7.3} enter {:.1},{:.1}", s.t(), surface_x, surface_y);
            }
            wl_pointer::Event::Leave { .. } => { s.entered = false; println!("{:7.3} LEAVE", s.t()); }
            wl_pointer::Event::Motion { surface_x, surface_y, .. } => println!("{:7.3} motion {:.1},{:.1}", s.t(), surface_x, surface_y),
            wl_pointer::Event::Button { button, state, serial, .. } => {
                println!("{:7.3} button {button} {state:?}", s.t());
                if state == WEnum::Value(wl_pointer::ButtonState::Pressed) {
                    if let (Some(d), Some(o)) = (&s.device, &s.origin) { d.start_drag(None, o, None, serial); println!("{:7.3} drag", s.t()); }
                }
            }
            _ => {}
        }
    }
}
impl Dispatch<ZwpRelativePointerV1, ()> for St {
    fn event(s: &mut Self, _: &ZwpRelativePointerV1, e: zwp_relative_pointer_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if s.trace.is_some() { return; }
        if let zwp_relative_pointer_v1::Event::RelativeMotion { dx, dy, dx_unaccel, dy_unaccel, .. } = e {
            println!("{:7.3} rel {:.2},{:.2} unaccel {:.2},{:.2}", s.t(), dx, dy, dx_unaccel, dy_unaccel);
        }
    }
}
impl Dispatch<ZwpLockedPointerV1, ()> for St {
    fn event(s: &mut Self, _: &ZwpLockedPointerV1, e: zwp_locked_pointer_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match e {
            zwp_locked_pointer_v1::Event::Locked => println!("{:7.3} locked", s.t()),
            zwp_locked_pointer_v1::Event::Unlocked => println!("{:7.3} UNLOCKED", s.t()),
            _ => {}
        }
    }
}
impl Dispatch<ZwpConfinedPointerV1, ()> for St {
    fn event(s: &mut Self, _: &ZwpConfinedPointerV1, e: zwp_confined_pointer_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match e {
            zwp_confined_pointer_v1::Event::Confined => println!("{:7.3} confined", s.t()),
            zwp_confined_pointer_v1::Event::Unconfined => println!("{:7.3} UNCONFINED", s.t()),
            _ => {}
        }
    }
}
impl Dispatch<WlKeyboard, ()> for St {
    fn event(s: &mut Self, _: &WlKeyboard, e: wl_keyboard::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if s.trace.is_some() { return; }
        if let wl_keyboard::Event::Key { key, state, .. } = e { println!("{:7.3} key {key} {state:?}", s.t()); }
    }
}
impl Dispatch<WlDataDevice, ()> for St {
    fn event(_: &mut Self, _: &WlDataDevice, _: wl_data_device::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {}
    wayland_client::event_created_child!(St, WlDataDevice, [wl_data_device::EVT_DATA_OFFER_OPCODE => (WlDataOffer, ())]);
}
delegate_noop!(St: ignore WlDataDeviceManager);
delegate_noop!(St: ignore WlDataOffer);
delegate_noop!(St: ignore WlCompositor);
delegate_noop!(St: ignore WlRegion);
delegate_noop!(St: ignore WlShm);
delegate_noop!(St: ignore WlShmPool);
// A continuous probe must release each SHM backing store during the run.
impl Dispatch<WlBuffer, ()> for St {
    fn event(_: &mut Self, b: &WlBuffer, e: wayland_client::protocol::wl_buffer::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let wayland_client::protocol::wl_buffer::Event::Release = e { b.destroy(); }
    }
}
delegate_noop!(St: ignore WlSurface);
delegate_noop!(St: ignore ZwpPointerConstraintsV1);
delegate_noop!(St: ignore ZwpRelativePointerManagerV1);

fn buffer(st: &St, qh: &QueueHandle<St>, w: i32, h: i32, argb: u32) -> WlBuffer {
    let size = (w * h * 4) as usize;
    let fd = unsafe { OwnedFd::from_raw_fd(libc::memfd_create(b"b\0".as_ptr() as _, 0)) };
    let f = std::fs::File::from(fd);
    let half = st.half;
    let px: Vec<u8> = (0..w * h).flat_map(|i| if half && i % w >= w / 2 { [0; 4] } else { argb.to_le_bytes() }).collect();
    use std::io::Write;
    (&f).write_all(&px).unwrap();
    let pool = st.shm.as_ref().unwrap().create_pool(f.as_fd(), size as i32, qh, ());
    let format = if half { wl_shm::Format::Argb8888 } else { wl_shm::Format::Xrgb8888 };
    let b = pool.create_buffer(0, w, h, w * 4, format, qh, ());
    pool.destroy();
    b
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mode = a.get(1).map(String::as_str).unwrap_or("lock").to_string();
    let fs = a.get(2).map(String::as_str).unwrap_or("fs") == "fs";
    let secs: u64 = a.get(3).and_then(|s| s.parse().ok()).unwrap_or(20);
    let conn = Connection::connect_to_env().unwrap();
    let mut q = conn.new_event_queue();
    let qh = q.handle();
    conn.display().get_registry(&qh, ());
    let mut st = St { trace: std::env::var_os("PLOCK_TRACE").map(|_| Vec::new()), want_constraint: mode != "none", t0: Some(Instant::now()), size: (800, 600), ..Default::default() };
    q.roundtrip(&mut st).unwrap();
    q.roundtrip(&mut st).unwrap();
    let comp = st.comp.clone().unwrap();
    let surf = comp.create_surface(&qh, ());
    let xs = st.wm.clone().unwrap().get_xdg_surface(&surf, &qh, ());
    let tl = xs.get_toplevel(&qh, ());
    tl.set_app_id(std::env::var("PLOCK_APP_ID").unwrap_or_else(|_| "plock".into()));
    tl.set_title("plock".into());
    if std::env::var_os("PLOCK_SIZE_HINTS").is_some() {
        tl.set_min_size(280, 160);
        tl.set_max_size(720, 480);
    }
    if fs { tl.set_fullscreen(None); }
    let tear = std::env::var("PLOCK_TEAR").map_or(false, |v| v == "1");
    let lat_ms: Option<u64> = std::env::var("PLOCK_LAT").ok().and_then(|v| v.parse().ok());
    if tear {
        match st.tear.as_ref() {
            Some(m) => {
                let t = m.get_tearing_control(&surf, &qh, ());
                t.set_presentation_hint(tc::wp_tearing_control_v1::PresentationHint::Async);
                println!("{:7.3} tearing hint async", st.t());
            }
            None => println!("{:7.3} no wp_tearing_control_manager_v1", st.t()),
        }
    }
    surf.commit();
    while !st.configured { q.blocking_dispatch(&mut st).unwrap(); }
    let (w, h) = st.size;
    let half = std::env::var("PLOCK_HALF").ok();
    st.half = half.as_deref() == Some("1");
    if std::env::var_os("PLOCK_DRAG").is_some() {
        if let (Some(d), Some(seat)) = (&st.data, &st.seat) { st.device = Some(d.get_data_device(seat, &qh, ())); }
        st.origin = Some(surf.clone());
    }
    if half.is_some() {
        let opaque = comp.create_region(&qh, ());
        opaque.add(0, 0, w / 2, h);
        surf.set_opaque_region(Some(&opaque));
        opaque.destroy();
    }
    let b = buffer(&st, &qh, w, h, 0xff204060);
    surf.attach(Some(&b), 0, 0);
    surf.damage(0, 0, w, h);
    surf.commit();
    q.roundtrip(&mut st).unwrap();
    // Persistent constraint on the whole surface: the compositor activates it while we have focus.
    if st.want_constraint {
        let (p, c) = (st.pointer.clone().unwrap(), st.cons.clone().unwrap());
        if mode == "lock" { c.lock_pointer(&surf, &p, None, Lifetime::Persistent, &qh, ()); }
        else { c.confine_pointer(&surf, &p, None, Lifetime::Persistent, &qh, ()); }
        surf.commit();
    }
    let end = Instant::now() + Duration::from_secs(secs);
    let mut last = (w, h);
    st.need_commit = true;
    let mut redraw = Instant::now();
    let mut shade = 0u32;
    while Instant::now() < end {
        if q.dispatch_pending(&mut st).is_err() { break; }
        if conn.flush().is_err() { break; }
        if let Some(g) = conn.prepare_read() {
            use std::os::fd::AsRawFd;
            let mut pfd = libc::pollfd { fd: g.connection_fd().as_raw_fd(), events: libc::POLLIN, revents: 0 };
            if unsafe { libc::poll(&mut pfd, 1, if lat_ms.is_some() { 1 } else { 20 }) } > 0 { let _ = g.read(); }
        }
        let _ = q.dispatch_pending(&mut st);
        if half.as_deref() == Some("later") && !st.half && st.t() > 1.0 {
            st.half = true;
            last = (0, 0); // a new buffer of the same size
            st.need_commit = true;
        }
        // Every acked configure needs a commit, with a new buffer when the size changed.
        // A game presents continuously; a static surface would never reach a second frame.
        let period = Duration::from_millis(lat_ms.unwrap_or(7));
        if st.size == last && (tear || lat_ms.is_some()) && redraw.elapsed() >= period {
            redraw = Instant::now();
            shade = (shade + 8) & 0xff;
            let b = buffer(&st, &qh, last.0, last.1, 0xff000000 | (shade << 16) | 0x4060);
            surf.attach(Some(&b), 0, 0);
            surf.damage(0, 0, last.0, last.1);
            st.need_commit = true;
        }
        if st.need_commit {
            st.need_commit = false;
            if st.size != last {
                last = st.size;
                let b = buffer(&st, &qh, last.0, last.1, 0xff204060);
                surf.attach(Some(&b), 0, 0);
                surf.damage(0, 0, last.0, last.1);
            }
            if lat_ms.is_some() {
                if let Some(p) = st.pres.as_ref() {
                    let idx = st.commits.len() as u32;
                    st.commits.push(now_on(st.clock));
                    p.feedback(&surf, &qh, idx);
                }
            }
            surf.commit();
        }
    }
    if lat_ms.is_some() {
        // Emit only after collection so stdout cannot pace presentation.
        if let Some(frames) = &st.trace {
            for (t, latency, refresh) in frames {
                println!("presented {t} {latency} {refresh}");
            }
            println!("discarded {}", st.discarded);
        }
        // Skip the first second: mapping, fullscreen configure and the open animation.
        let mut l: Vec<f64> = st.lat.iter().skip(1000 / lat_ms.unwrap().max(1) as usize).map(|x| x.0).collect();
        let zc = st.lat.iter().filter(|x| x.1).count();
        l.sort_by(|a, b| a.partial_cmp(b).unwrap());
        if !l.is_empty() {
            let q = |f: f64| l[((l.len() - 1) as f64 * f) as usize];
            let mean = l.iter().sum::<f64>() / l.len() as f64;
            println!("latency n={} mean={:.2}ms p50={:.2} p90={:.2} max={:.2} discarded={} zero_copy={}/{} refresh={:.2}ms",
                l.len(), mean, q(0.5), q(0.9), q(1.0), st.discarded, zc, st.lat.len(), st.refresh_ns as f64 / 1e6);
        } else {
            println!("latency: no presented frames (discarded={})", st.discarded);
        }
    }
    println!("{:7.3} exit", st.t());
}

delegate_noop!(St: ignore tc::wp_tearing_control_manager_v1::WpTearingControlManagerV1);
delegate_noop!(St: ignore tc::wp_tearing_control_v1::WpTearingControlV1);

fn now_on(clock: i32) -> f64 {
    let mut ts = libc::timespec { tv_sec: 0, tv_nsec: 0 };
    unsafe { libc::clock_gettime(clock, &mut ts) };
    ts.tv_sec as f64 * 1e3 + ts.tv_nsec as f64 / 1e6
}
impl Dispatch<pt::wp_presentation::WpPresentation, ()> for St {
    fn event(s: &mut Self, _: &pt::wp_presentation::WpPresentation, e: pt::wp_presentation::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let pt::wp_presentation::Event::ClockId { clk_id } = e { s.clock = clk_id as i32; }
    }
}
impl Dispatch<pt::wp_presentation_feedback::WpPresentationFeedback, u32> for St {
    fn event(s: &mut Self, _: &pt::wp_presentation_feedback::WpPresentationFeedback, e: pt::wp_presentation_feedback::Event, idx: &u32, _: &Connection, _: &QueueHandle<Self>) {
        use pt::wp_presentation_feedback::Event;
        match e {
            Event::Presented { tv_sec_hi, tv_sec_lo, tv_nsec, refresh, flags, .. } => {
                let t = (((tv_sec_hi as u64) << 32) | tv_sec_lo as u64) as f64 * 1e3 + tv_nsec as f64 / 1e6;
                let zero_copy = match flags { WEnum::Value(f) => f.contains(pt::wp_presentation_feedback::Kind::ZeroCopy), WEnum::Unknown(b) => b & 8 != 0 };
                s.refresh_ns = refresh;
                if let Some(trace) = &mut s.trace {
                    trace.push((t, t - s.commits[*idx as usize], refresh));
                }
                s.lat.push((t - s.commits[*idx as usize], zero_copy));
            }
            Event::Discarded => s.discarded += 1,
            _ => {}
        }
    }
}
