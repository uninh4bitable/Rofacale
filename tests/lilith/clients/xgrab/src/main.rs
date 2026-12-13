// X11 test client for Lilith under Xwayland: a fullscreen (EWMH) or override-redirect window
// that can grab the pointer confined to itself, printing enter/leave/motion and grab status.
//   xgrab [ewmh|override|override-win] [confine|none] [SECONDS]   (override-win: 800x600 at 0,0)
use std::ffi::{c_char, c_int, c_long, c_uint, c_ulong, c_void, CString};
use std::time::{Duration, Instant};

type Display = c_void;
type Window = c_ulong;
type Atom = c_ulong;

#[repr(C)]
struct XSetWindowAttributes {
    background_pixmap: c_ulong, background_pixel: c_ulong, border_pixmap: c_ulong,
    border_pixel: c_ulong, bit_gravity: c_int, win_gravity: c_int, backing_store: c_int,
    backing_planes: c_ulong, backing_pixel: c_ulong, save_under: c_int, event_mask: c_long,
    do_not_propagate_mask: c_long, override_redirect: c_int, colormap: c_ulong, cursor: c_ulong,
}

extern "C" {
    fn XOpenDisplay(name: *const c_char) -> *mut Display;
    fn XDefaultScreen(d: *mut Display) -> c_int;
    fn XRootWindow(d: *mut Display, s: c_int) -> Window;
    fn XDisplayWidth(d: *mut Display, s: c_int) -> c_int;
    fn XDisplayHeight(d: *mut Display, s: c_int) -> c_int;
    fn XCreateWindow(d: *mut Display, parent: Window, x: c_int, y: c_int, w: c_uint, h: c_uint,
        bw: c_uint, depth: c_int, class: c_uint, visual: *mut c_void, mask: c_ulong,
        attrs: *mut XSetWindowAttributes) -> Window;
    fn XInternAtom(d: *mut Display, name: *const c_char, only_if_exists: c_int) -> Atom;
    fn XChangeProperty(d: *mut Display, w: Window, prop: Atom, ty: Atom, format: c_int, mode: c_int,
        data: *const u8, n: c_int) -> c_int;
    fn XStoreName(d: *mut Display, w: Window, name: *const c_char) -> c_int;
    fn XMapRaised(d: *mut Display, w: Window) -> c_int;
    fn XPending(d: *mut Display) -> c_int;
    fn XNextEvent(d: *mut Display, ev: *mut [c_long; 24]) -> c_int;
    fn XFlush(d: *mut Display) -> c_int;
    fn XGrabPointer(d: *mut Display, w: Window, owner: c_int, mask: c_uint, pm: c_int, km: c_int,
        confine: Window, cursor: c_ulong, time: c_ulong) -> c_int;
    fn XSetInputFocus(d: *mut Display, w: Window, revert: c_int, time: c_ulong) -> c_int;
}

const XA_ATOM: Atom = 4;
const POINTER_MOTION: c_long = 1 << 6;
const ENTER_LEAVE: c_long = (1 << 4) | (1 << 5);
const STRUCTURE: c_long = 1 << 17;

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let kind = a.get(1).map(String::as_str).unwrap_or("ewmh").to_string();
    let grab = a.get(2).map(String::as_str).unwrap_or("confine") == "confine";
    let secs: u64 = a.get(3).and_then(|s| s.parse().ok()).unwrap_or(10);
    let t0 = Instant::now();
    let t = || t0.elapsed().as_secs_f64();
    unsafe {
        let d = XOpenDisplay(std::ptr::null());
        assert!(!d.is_null(), "no X display");
        let s = XDefaultScreen(d);
        let (sw, sh) = (XDisplayWidth(d, s), XDisplayHeight(d, s));
        let over = kind.starts_with("override");
        let mut at: XSetWindowAttributes = std::mem::zeroed();
        at.background_pixel = 0x00204060;
        at.event_mask = POINTER_MOTION | ENTER_LEAVE | STRUCTURE;
        at.override_redirect = over as c_int;
        // CWBackPixel | CWOverrideRedirect | CWEventMask
        let mask = (1 << 1) | (1 << 9) | (1 << 11);
        let (w, h) = if kind == "override" { (sw as u32, sh as u32) } else { (800, 600) };
        let win = XCreateWindow(d, XRootWindow(d, s), 0, 0, w, h, 0, 0, 1, std::ptr::null_mut(), mask, &mut at);
        let name = CString::new("xgrab").unwrap();
        XStoreName(d, win, name.as_ptr());
        if !over {
            let st = XInternAtom(d, CString::new("_NET_WM_STATE").unwrap().as_ptr(), 0);
            let fs = XInternAtom(d, CString::new("_NET_WM_STATE_FULLSCREEN").unwrap().as_ptr(), 0);
            XChangeProperty(d, win, st, XA_ATOM, 32, 0, &fs as *const Atom as *const u8, 1);
        }
        XMapRaised(d, win);
        XFlush(d);
        println!("{:7.3} mapped {} {}x{} on {}x{}", t(), kind, w, h, sw, sh);
        let end = Instant::now() + Duration::from_secs(secs);
        let mut grabbed = !grab;
        let mut ev = [0 as c_long; 24];
        while Instant::now() < end {
            if !grabbed {
                if over { XSetInputFocus(d, win, 1, 0); }
                // ButtonPress|ButtonRelease|PointerMotion, async, confined to the window.
                let r = XGrabPointer(d, win, 1, (1 << 2 | 1 << 3 | 1 << 6) as c_uint, 1, 1, win, 0, 0);
                if r == 0 { grabbed = true; println!("{:7.3} grabbed (confine_to window)", t()); }
            }
            while XPending(d) > 0 {
                XNextEvent(d, &mut ev);
                let ty = ev[0] as i32;
                let xy = ev[8];
                let (x, y) = ((xy & 0xffff_ffff) as i32, (xy >> 32) as i32);
                match ty {
                    6 => println!("{:7.3} motion {},{}", t(), x, y),
                    7 => println!("{:7.3} enter {},{}", t(), x, y),
                    8 => println!("{:7.3} LEAVE {},{}", t(), x, y),
                    _ => {}
                }
            }
            XFlush(d);
            std::thread::sleep(Duration::from_millis(5));
        }
        println!("{:7.3} exit", t());
    }
}
