// Throwaway: a toplevel with a popup; then destroy the xdg_popup role but keep its xdg_surface
// and wl_surface for HOLD seconds (what a client may do), then exit.
#![allow(clippy::all)]
pub mod xdg {
    #![allow(dead_code, non_camel_case_types, unused_unsafe, unused_variables, unused_imports)]
    use wayland_client;
    use wayland_client::protocol::*;
    pub mod __interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("protocols/xdg-shell.xml");
    }
    use self::__interfaces::*;
    wayland_scanner::generate_client_code!("protocols/xdg-shell.xml");
}
use std::os::fd::{AsFd, FromRawFd, OwnedFd};
use wayland_client::{protocol::{wl_registry, wl_compositor::WlCompositor, wl_shm::{self, WlShm}, wl_shm_pool::WlShmPool, wl_buffer::WlBuffer, wl_surface::WlSurface, wl_callback::WlCallback}, Connection, Dispatch, QueueHandle, delegate_noop};
use xdg::xdg_wm_base::{self, XdgWmBase};
use xdg::xdg_surface::{self, XdgSurface};
use xdg::xdg_toplevel::XdgToplevel;
use xdg::xdg_popup::{self, XdgPopup};
use xdg::xdg_positioner::XdgPositioner;

#[derive(Default)]
struct St { comp: Option<WlCompositor>, shm: Option<WlShm>, wm: Option<XdgWmBase>, configured: u32, popup_done: bool }
impl Dispatch<wl_registry::WlRegistry, ()> for St {
    fn event(s: &mut Self, r: &wl_registry::WlRegistry, e: wl_registry::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_registry::Event::Global { name, interface, version } = e {
            match interface.as_str() {
                "wl_compositor" => s.comp = Some(r.bind(name, version.min(4), qh, ())),
                "wl_shm" => s.shm = Some(r.bind(name, 1, qh, ())),
                "xdg_wm_base" => s.wm = Some(r.bind(name, version.min(3), qh, ())),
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
        if let xdg_surface::Event::Configure { serial } = e { xs.ack_configure(serial); s.configured += 1; }
    }
}
impl Dispatch<XdgPopup, ()> for St {
    fn event(s: &mut Self, _: &XdgPopup, e: xdg_popup::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_popup::Event::PopupDone = e { s.popup_done = true; }
    }
}
delegate_noop!(St: ignore WlCompositor);
delegate_noop!(St: ignore WlShm);
delegate_noop!(St: ignore WlShmPool);
delegate_noop!(St: ignore WlBuffer);
delegate_noop!(St: ignore WlSurface);
delegate_noop!(St: ignore WlCallback);
delegate_noop!(St: ignore XdgToplevel);
delegate_noop!(St: ignore XdgPositioner);

fn buffer(st: &St, qh: &QueueHandle<St>, w: i32, h: i32, argb: u32) -> WlBuffer {
    let size = (w * h * 4) as usize;
    let fd = unsafe { OwnedFd::from_raw_fd(libc::memfd_create(b"b\0".as_ptr() as _, 0)) };
    let f = std::fs::File::from(fd);
    let px: Vec<u8> = std::iter::repeat(argb.to_le_bytes()).take((w * h) as usize).flatten().collect();
    use std::io::Write; (&f).write_all(&px).unwrap();
    let pool = st.shm.as_ref().unwrap().create_pool(f.as_fd(), size as i32, qh, ());
    pool.create_buffer(0, w, h, w * 4, wl_shm::Format::Argb8888, qh, ())
}

fn main() {
    let hold: u64 = std::env::args().nth(1).and_then(|s| s.parse().ok()).unwrap_or(3);
    let conn = Connection::connect_to_env().unwrap();
    let mut q = conn.new_event_queue(); let qh = q.handle();
    conn.display().get_registry(&qh, ());
    let mut st = St::default(); q.roundtrip(&mut st).unwrap();
    let comp = st.comp.clone().unwrap(); let wm = st.wm.clone().unwrap();
    let surf = comp.create_surface(&qh, ());
    let xs = wm.get_xdg_surface(&surf, &qh, ());
    let tl = xs.get_toplevel(&qh, ()); tl.set_app_id("popkeep".into()); tl.set_title("popkeep".into());
    surf.commit(); while st.configured < 1 { q.blocking_dispatch(&mut st).unwrap(); }
    let b = buffer(&st, &qh, 400, 300, 0xff304060); surf.attach(Some(&b), 0, 0); surf.commit();
    q.roundtrip(&mut st).unwrap(); std::thread::sleep(std::time::Duration::from_millis(800)); q.roundtrip(&mut st).unwrap();
    let ps = comp.create_surface(&qh, ());
    let pxs = wm.get_xdg_surface(&ps, &qh, ());
    let pos = wm.create_positioner(&qh, ()); pos.set_size(120, 80); pos.set_anchor_rect(50, 50, 1, 1);
    let pop = pxs.get_popup(Some(&xs), &pos, &qh, ());
    ps.commit(); let c0 = st.configured; while st.configured <= c0 { q.blocking_dispatch(&mut st).unwrap(); }
    let pb = buffer(&st, &qh, 120, 80, 0xffe0c040); ps.attach(Some(&pb), 0, 0); ps.commit();
    q.roundtrip(&mut st).unwrap();
    println!("popup mapped"); std::thread::sleep(std::time::Duration::from_millis(1500)); q.roundtrip(&mut st).unwrap();
    pop.destroy(); q.roundtrip(&mut st).unwrap();
    println!("popup role destroyed, surface kept {hold}s");
    for _ in 0..(hold * 10) { std::thread::sleep(std::time::Duration::from_millis(100)); if q.roundtrip(&mut st).is_err() { println!("connection lost (compositor died?)"); return; } }
    pxs.destroy(); ps.destroy(); q.roundtrip(&mut st).ok();
    println!("done");
}
