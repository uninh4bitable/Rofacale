// Test-only virtual pointer for the headless Lilith sandbox (wlr-virtual-pointer-unstable-v1).
// usage: vinput STEP...   STEP = "move X Y" | "click [left|right]" | "down" | "up" |
//                                "scroll DY" | "wait MS"   (X/Y in layout pixels of a WxH layout,
//                                VINPUT_EXTENT=1920x1080 by default)
//                         | "key [super+][shift+][num+]NAME" (d, tab, f, escape, left, right, up, down, 1..3, kp/ kp* kp- kp.)
//                         | "hold COMBO MS"  the same, with the key down for that long
//                         | "mods MASK"  hold modifiers (xkb mask: 64 super, 4 ctrl, 1 shift) on one
//                                        virtual keyboard until "mods 0" or exit
//                         | "rel DX DY [STEPS [MS]]"  STEPS equal relative events MS apart (8)
#![allow(clippy::all)]
pub mod vp {
    #![allow(dead_code, non_camel_case_types, unused_unsafe, unused_variables, unused_imports)]
    use wayland_client;
    use wayland_client::protocol::*;
    pub mod __interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("protocols/wlr-virtual-pointer-unstable-v1.xml");
    }
    use self::__interfaces::*;
    wayland_scanner::generate_client_code!("protocols/wlr-virtual-pointer-unstable-v1.xml");
}
pub mod vk {
    #![allow(dead_code, non_camel_case_types, unused_unsafe, unused_variables, unused_imports)]
    use wayland_client;
    use wayland_client::protocol::*;
    pub mod __interfaces {
        use wayland_client::protocol::__interfaces::*;
        wayland_scanner::generate_interfaces!("protocols/virtual-keyboard-unstable-v1.xml");
    }
    use self::__interfaces::*;
    wayland_scanner::generate_client_code!("protocols/virtual-keyboard-unstable-v1.xml");
}
use std::os::fd::{AsFd, FromRawFd, OwnedFd};
use std::time::{Duration, Instant};
use vp::zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1 as Mgr;
use vp::zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1 as Ptr;
use wayland_client::protocol::{wl_pointer, wl_registry, wl_seat::WlSeat};
use wayland_client::{delegate_noop, Connection, Dispatch, QueueHandle};

#[derive(Default)]
struct St { seat: Option<WlSeat>, mgr: Option<Mgr>, kmgr: Option<vk::zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1> }
impl Dispatch<wl_registry::WlRegistry, ()> for St {
    fn event(s: &mut Self, r: &wl_registry::WlRegistry, e: wl_registry::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let wl_registry::Event::Global { name, interface, version } = e {
            match interface.as_str() {
                "wl_seat" if s.seat.is_none() => s.seat = Some(r.bind(name, version.min(5), qh, ())),
                "zwlr_virtual_pointer_manager_v1" => s.mgr = Some(r.bind(name, version.min(2), qh, ())),
                "zwp_virtual_keyboard_manager_v1" => s.kmgr = Some(r.bind(name, 1, qh, ())),
                _ => {}
            }
        }
    }
}
delegate_noop!(St: ignore WlSeat);
delegate_noop!(St: ignore Mgr);
delegate_noop!(St: ignore Ptr);
delegate_noop!(St: ignore vk::zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1);
delegate_noop!(St: ignore vk::zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1);

// A US keymap from xkbcommon's own compiler, handed over in a sealed memfd.
fn keymap_fd() -> (OwnedFd, u32) {
    let out = std::process::Command::new("xkbcli").args(["compile-keymap", "--layout", "us"])
        .output().expect("xkbcli compile-keymap");
    let mut text = out.stdout;
    text.push(0);
    unsafe {
        let fd = libc::memfd_create(b"vinput-keymap\0".as_ptr() as *const libc::c_char, 0);
        assert!(fd >= 0);
        assert_eq!(libc::write(fd, text.as_ptr() as *const libc::c_void, text.len()), text.len() as isize);
        (OwnedFd::from_raw_fd(fd), text.len() as u32)
    }
}

fn main() {
    let conn = Connection::connect_to_env().expect("wayland");
    let mut q = conn.new_event_queue();
    let qh = q.handle();
    conn.display().get_registry(&qh, ());
    let mut st = St::default();
    q.roundtrip(&mut st).unwrap();
    let mgr = st.mgr.clone().expect("no zwlr_virtual_pointer_manager_v1");
    let ptr = mgr.create_virtual_pointer(st.seat.as_ref(), &qh, ());
    let (w, h) = std::env::var("VINPUT_EXTENT").ok().and_then(|v| {
        let (a, b) = v.split_once('x')?; Some((a.parse().ok()?, b.parse().ok()?))
    }).unwrap_or((1920u32, 1080u32));
    let t0 = Instant::now();
    let ms = || t0.elapsed().as_millis() as u32;
    let flush = |q: &mut wayland_client::EventQueue<St>, st: &mut St| { q.roundtrip(st).unwrap(); };
    // One virtual keyboard kept for the whole run, so "mods" holds modifiers across steps.
    let mut held: Option<vk::zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1> = None;
    for step in std::env::args().skip(1) {
        let p: Vec<&str> = step.split_whitespace().collect();
        match p.as_slice() {
            ["move", x, y] => {
                ptr.motion_absolute(ms(), x.parse().unwrap(), y.parse().unwrap(), w, h);
                ptr.frame();
            }
            // Relative motion, as a mouse sends it: "rel DX DY [STEPS]" in STEPS equal events.
            ["mods", mask] => {
                if held.is_none() {
                    let kmgr = st.kmgr.clone().expect("no zwp_virtual_keyboard_manager_v1");
                    let kb = kmgr.create_virtual_keyboard(st.seat.as_ref().unwrap(), &qh, ());
                    let (fd, size) = keymap_fd();
                    kb.keymap(1, fd.as_fd(), size);
                    flush(&mut q, &mut st);
                    held = Some(kb);
                }
                held.as_ref().unwrap().modifiers(mask.parse().unwrap(), 0, 0, 0);
            }
            ["rel", dx, dy, rest @ ..] => {
                let n: u32 = rest.first().and_then(|s| s.parse().ok()).unwrap_or(1).max(1);
                let gap: u64 = rest.get(1).and_then(|s| s.parse().ok()).unwrap_or(8);
                let (dx, dy): (f64, f64) = (dx.parse().unwrap(), dy.parse().unwrap());
                for _ in 0..n {
                    ptr.motion(ms(), dx / n as f64, dy / n as f64);
                    ptr.frame();
                    flush(&mut q, &mut st);
                    std::thread::sleep(Duration::from_millis(gap));
                }
            }
            ["click", rest @ ..] | ["down", rest @ ..] | ["up", rest @ ..] => {
                let btn = if rest.first() == Some(&"right") { 0x111 } else { 0x110 };
                if p[0] != "up" { ptr.button(ms(), btn, wl_pointer::ButtonState::Pressed); ptr.frame(); }
                if p[0] == "click" { flush(&mut q, &mut st); std::thread::sleep(Duration::from_millis(40)); }
                if p[0] != "down" { ptr.button(ms(), btn, wl_pointer::ButtonState::Released); ptr.frame(); }
            }
            ["scroll", dy] => {
                ptr.axis(ms(), wl_pointer::Axis::VerticalScroll, dy.parse().unwrap());
                ptr.frame();
            }
            // keepmods leaves Super down on this keyboard until a subsequent "mods 0".
            ["key" | "keepmods" | "hold", combo, rest @ ..] => {
                let held_ms = rest.first().map_or(30, |ms| ms.parse().unwrap());
                let kmgr = st.kmgr.clone().expect("no zwp_virtual_keyboard_manager_v1");
                let kb = kmgr.create_virtual_keyboard(st.seat.as_ref().unwrap(), &qh, ());
                let (fd, size) = keymap_fd();
                kb.keymap(1, fd.as_fd(), size);
                let mut mods = 0u32;
                let mut locks = 0u32;
                let mut code = 0u32;
                for part in combo.split('+') {
                    match part {
                        "super" => mods |= 64, "shift" => mods |= 1, "ctrl" => mods |= 4, "alt" => mods |= 8, "num" => locks |= 16,
                        "q" => code = 16, "w" => code = 17, "z" => code = 44, "g" => code = 34, "period" => code = 52, "u" => code = 22, "n" => code = 49, "y" => code = 21, "m" => code = 50, "return" => code = 28,
                        "d" => code = 32, "tab" => code = 15, "f" => code = 33, "escape" => code = 1,
                        "left" => code = 105, "right" => code = 106, "up" => code = 103, "down" => code = 108,
                        "1" => code = 2, "2" => code = 3, "3" => code = 4,
                        "kp*" => code = 55, "kp-" => code = 74, "kp." => code = 83, "kp/" => code = 98,
                        _ => { eprintln!("bad key: {combo}"); std::process::exit(2); }
                    }
                }
                kb.modifiers(mods, 0, locks, 0);
                kb.key(ms(), code, 1);
                flush(&mut q, &mut st);
                std::thread::sleep(Duration::from_millis(held_ms));
                kb.key(ms(), code, 0);
                if p[0] == "keepmods" {
                    held = Some(kb);
                } else {
                    kb.modifiers(0, 0, 0, 0);
                    flush(&mut q, &mut st);
                    kb.destroy();
                }
            }
            ["wait", t] => { flush(&mut q, &mut st); std::thread::sleep(Duration::from_millis(t.parse().unwrap())); }
            _ => { eprintln!("bad step: {step}"); std::process::exit(2); }
        }
        flush(&mut q, &mut st);
    }
    if let Some(kb) = held { kb.modifiers(0, 0, 0, 0); flush(&mut q, &mut st); kb.destroy(); }
    ptr.destroy();
    flush(&mut q, &mut st);
}
