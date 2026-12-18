// X11 test client for Lilith under Xwayland: which X window actually receives the pointer.
//   xpick win NAME [W H [SECONDS [RRGGBB [MS [MENU]]]]]
//                                   managed window (WM_CLASS NAME), prints the events X delivers
//                                   to it: "NAME enter|LEAVE|press B|release B X,Y root RX,RY".
//                                   MS > 0 repaints every MS ms, a commit like an animating app.
//                                   MENU "DX,DY,W,H" also maps an override-redirect tooltip
//                                   (events as NAME.menu) at that offset from the window's X
//                                   position, as toolkits place menus and tooltips.
//                                   With a button held, prints the top-level X window at the
//                                   root point, the one an XDND source would drop on:
//                                   "NAME drag RX,RY over CLASS".
//                                   XPICK_CURSOR=NAME sets the window's cursor by name through
//                                   libXcursor, as Chromium and GTK under X11 ask for CSS names.
//   xpick tree                      top-level X windows, topmost first: X root geometry, map
//                                   state, override-redirect, WM_CLASS (read-only queries)
// Rootless Xwayland adds the surface-local position to the focused window's X origin and then
// picks the X window at that root point in X stacking order, so a window that is drawn apart
// but overlaps in X root space can take the events: this client shows who got them.
use std::ffi::{c_char, c_int, c_long, c_uint, c_ulong, c_void, CStr, CString};
use std::time::{Duration, Instant};

type Display = c_void;
type Window = c_ulong;

#[repr(C)]
struct XSetWindowAttributes {
    background_pixmap: c_ulong, background_pixel: c_ulong, border_pixmap: c_ulong,
    border_pixel: c_ulong, bit_gravity: c_int, win_gravity: c_int, backing_store: c_int,
    backing_planes: c_ulong, backing_pixel: c_ulong, save_under: c_int, event_mask: c_long,
    do_not_propagate_mask: c_long, override_redirect: c_int, colormap: c_ulong, cursor: c_ulong,
}

#[repr(C)]
struct XWindowAttributes {
    x: c_int, y: c_int, width: c_int, height: c_int, border_width: c_int, depth: c_int,
    visual: *mut c_void, root: Window, class: c_int, bit_gravity: c_int, win_gravity: c_int,
    backing_store: c_int, backing_planes: c_ulong, backing_pixel: c_ulong, save_under: c_int,
    colormap: c_ulong, map_installed: c_int, map_state: c_int, all_event_masks: c_long,
    your_event_mask: c_long, do_not_propagate_mask: c_long, override_redirect: c_int,
    screen: *mut c_void,
}

#[repr(C)]
struct XClassHint { res_name: *mut c_char, res_class: *mut c_char }

extern "C" {
    fn XOpenDisplay(name: *const c_char) -> *mut Display;
    fn XDefaultScreen(d: *mut Display) -> c_int;
    fn XRootWindow(d: *mut Display, s: c_int) -> Window;
    fn XCreateWindow(d: *mut Display, parent: Window, x: c_int, y: c_int, w: c_uint, h: c_uint,
        bw: c_uint, depth: c_int, class: c_uint, visual: *mut c_void, mask: c_ulong,
        attrs: *mut XSetWindowAttributes) -> Window;
    fn XStoreName(d: *mut Display, w: Window, name: *const c_char) -> c_int;
    fn XSetClassHint(d: *mut Display, w: Window, hint: *mut XClassHint) -> c_int;
    fn XGetClassHint(d: *mut Display, w: Window, hint: *mut XClassHint) -> c_int;
    fn XMapWindow(d: *mut Display, w: Window) -> c_int;
    fn XSetWindowBackground(d: *mut Display, w: Window, pixel: c_ulong) -> c_int;
    fn XClearWindow(d: *mut Display, w: Window) -> c_int;
    fn XPending(d: *mut Display) -> c_int;
    fn XNextEvent(d: *mut Display, ev: *mut [c_long; 24]) -> c_int;
    fn XFlush(d: *mut Display) -> c_int;
    fn XFree(p: *mut c_void) -> c_int;
    fn XQueryTree(d: *mut Display, w: Window, root: *mut Window, parent: *mut Window,
        children: *mut *mut Window, n: *mut c_uint) -> c_int;
    fn XGetWindowAttributes(d: *mut Display, w: Window, a: *mut XWindowAttributes) -> c_int;
    fn XTranslateCoordinates(d: *mut Display, src: Window, dst: Window, x: c_int, y: c_int,
        dx: *mut c_int, dy: *mut c_int, child: *mut Window) -> c_int;
    fn XInternAtom(d: *mut Display, name: *const c_char, only_if_exists: c_int) -> c_ulong;
    fn XChangeProperty(d: *mut Display, w: Window, prop: c_ulong, ty: c_ulong, format: c_int,
        mode: c_int, data: *const u8, n: c_int) -> c_int;
    fn XSetTransientForHint(d: *mut Display, w: Window, owner: Window) -> c_int;
    fn XcursorLibraryLoadCursor(d: *mut Display, name: *const c_char) -> c_ulong;
    fn XDefineCursor(d: *mut Display, w: Window, cursor: c_ulong) -> c_int;
}

const BUTTON_PRESS: c_long = 1 << 2;
const BUTTON_RELEASE: c_long = 1 << 3;
const ENTER_LEAVE: c_long = (1 << 4) | (1 << 5);
const STRUCTURE: c_long = 1 << 17;
const BUTTON_MOTION: c_long = 1 << 13;

unsafe fn class_of(d: *mut Display, w: Window) -> String {
    let mut h = XClassHint { res_name: std::ptr::null_mut(), res_class: std::ptr::null_mut() };
    if XGetClassHint(d, w, &mut h) == 0 {
        return "-".into();
    }
    let s = if h.res_class.is_null() { "-".into() } else { CStr::from_ptr(h.res_class).to_string_lossy().into_owned() };
    if !h.res_name.is_null() { XFree(h.res_name as *mut c_void); }
    if !h.res_class.is_null() { XFree(h.res_class as *mut c_void); }
    s
}

unsafe fn tree(d: *mut Display, root: Window) {
    let (mut r, mut p, mut kids, mut n) = (0, 0, std::ptr::null_mut(), 0);
    if XQueryTree(d, root, &mut r, &mut p, &mut kids, &mut n) == 0 {
        return;
    }
    let list = std::slice::from_raw_parts(kids, n as usize);
    // XQueryTree lists bottom to top.
    for (i, &w) in list.iter().rev().enumerate() {
        let mut a: XWindowAttributes = std::mem::zeroed();
        if XGetWindowAttributes(d, w, &mut a) == 0 || a.map_state != 2 {
            continue; // only viewable windows take part in X picking
        }
        println!("{:3} 0x{:08x} {:6},{:<6} {:5}x{:<5} or={} class={}", i, w, a.x, a.y,
            a.width, a.height, a.override_redirect, class_of(d, w));
    }
    if !kids.is_null() { XFree(kids as *mut c_void); }
}

// An override-redirect tooltip of `owner` at root X,Y: transient for it and typed TOOLTIP, as
// toolkits mark them, so the compositor draws it at its offset from the owner.
unsafe fn tooltip(d: *mut Display, root: Window, owner: Window, name: &str, x: i32, y: i32,
        w: u32, h: u32, color: c_ulong) -> Window {
    let mut at: XSetWindowAttributes = std::mem::zeroed();
    at.background_pixel = color;
    at.override_redirect = 1;
    at.event_mask = BUTTON_PRESS | BUTTON_RELEASE | ENTER_LEAVE;
    // CWBackPixel | CWOverrideRedirect | CWEventMask
    let win = XCreateWindow(d, root, x, y, w, h, 0, 0, 1, std::ptr::null_mut(),
        (1 << 1) | (1 << 9) | (1 << 11), &mut at);
    let cname = CString::new(name).unwrap();
    let mut hint = XClassHint { res_name: cname.as_ptr() as *mut c_char, res_class: cname.as_ptr() as *mut c_char };
    XSetClassHint(d, win, &mut hint);
    XSetTransientForHint(d, win, owner);
    let ty = XInternAtom(d, c"_NET_WM_WINDOW_TYPE".as_ptr(), 0);
    let tip = XInternAtom(d, c"_NET_WM_WINDOW_TYPE_TOOLTIP".as_ptr(), 0);
    let atom = XInternAtom(d, c"ATOM".as_ptr(), 0);
    XChangeProperty(d, win, ty, atom, 32, 0, &tip as *const c_ulong as *const u8, 1);
    XMapWindow(d, win);
    XFlush(d);
    win
}

fn main() {
    let a: Vec<String> = std::env::args().collect();
    let mode = a.get(1).map(String::as_str).unwrap_or("tree");
    unsafe {
        let d = XOpenDisplay(std::ptr::null());
        assert!(!d.is_null(), "no X display");
        let s = XDefaultScreen(d);
        let root = XRootWindow(d, s);
        if mode == "tree" {
            tree(d, root);
            return;
        }
        let name = a.get(2).cloned().unwrap_or_else(|| "xpick".into());
        let w: u32 = a.get(3).and_then(|s| s.parse().ok()).unwrap_or(600);
        let h: u32 = a.get(4).and_then(|s| s.parse().ok()).unwrap_or(400);
        let secs: u64 = a.get(5).and_then(|s| s.parse().ok()).unwrap_or(30);
        let color = a.get(6).and_then(|s| c_ulong::from_str_radix(s, 16).ok()).unwrap_or(0x406020);
        let repaint = Duration::from_millis(a.get(7).and_then(|s| s.parse().ok()).unwrap_or(0));
        let menu: Option<Vec<i32>> = a.get(8).map(|s| s.split(',').filter_map(|v| v.parse().ok()).collect());
        let mut menu_win: Window = 0;
        let t0 = Instant::now();
        let t = || t0.elapsed().as_secs_f64();
        let mut at: XSetWindowAttributes = std::mem::zeroed();
        at.background_pixel = color;
        at.event_mask = BUTTON_PRESS | BUTTON_RELEASE | ENTER_LEAVE | STRUCTURE | BUTTON_MOTION;
        // CWBackPixel | CWEventMask
        let win = XCreateWindow(d, root, 0, 0, w, h, 0, 0, 1, std::ptr::null_mut(),
            (1 << 1) | (1 << 11), &mut at);
        let cname = CString::new(name.clone()).unwrap();
        XStoreName(d, win, cname.as_ptr());
        let mut hint = XClassHint { res_name: cname.as_ptr() as *mut c_char, res_class: cname.as_ptr() as *mut c_char };
        XSetClassHint(d, win, &mut hint);
        if let Ok(c) = std::env::var("XPICK_CURSOR") {
            let cname = CString::new(c).unwrap();
            XDefineCursor(d, win, XcursorLibraryLoadCursor(d, cname.as_ptr()));
        }
        XMapWindow(d, win);
        XFlush(d);
        println!("{:7.3} {} mapped {}x{}", t(), name, w, h);
        let end = Instant::now() + Duration::from_secs(secs);
        let mut ev = [0 as c_long; 24];
        let (mut next, mut odd) = (Instant::now() + repaint, false);
        while Instant::now() < end {
            if !repaint.is_zero() && Instant::now() >= next {
                // One blue step: a full new buffer that screenshots still match with a small fuzz.
                odd = !odd;
                XSetWindowBackground(d, win, color ^ odd as c_ulong);
                XClearWindow(d, win);
                next += repaint;
            }
            // The tooltip appears once the window has settled, as on hover.
            if let (Some(m), 0) = (&menu, menu_win) {
                if m.len() == 4 && t() > 0.3 {
                    let mut a: XWindowAttributes = std::mem::zeroed();
                    XGetWindowAttributes(d, win, &mut a);
                    menu_win = tooltip(d, root, win, &format!("{}.menu", name),
                        a.x + m[0], a.y + m[1], m[2] as u32, m[3] as u32, color ^ 0x404040);
                    println!("{:7.3} {}.menu mapped {},{}", t(), name, a.x + m[0], a.y + m[1]);
                }
            }
            while XPending(d) > 0 {
                XNextEvent(d, &mut ev);
                let ty = ev[0] as i32;
                // XAnyEvent.window; the tooltip's events carry its own name.
                let who = if ev[4] as Window == menu_win && menu_win != 0 { format!("{}.menu", name) } else { name.clone() };
                let name = &who;
                let (x, y) = ((ev[8] & 0xffff_ffff) as i32, (ev[8] >> 32) as i32);
                let (rx, ry) = ((ev[9] & 0xffff_ffff) as i32, (ev[9] >> 32) as i32);
                let button = (ev[10] >> 32) as u32;
                match ty {
                    4 => println!("{:7.3} {} press {} {},{} root {},{}", t(), name, button, x, y, rx, ry),
                    5 => println!("{:7.3} {} release {} {},{} root {},{}", t(), name, button, x, y, rx, ry),
                    7 => println!("{:7.3} {} enter {},{} root {},{}", t(), name, x, y, rx, ry),
                    8 => println!("{:7.3} {} LEAVE {},{} root {},{}", t(), name, x, y, rx, ry),
                    6 => {
                        // XMotionEvent root coordinates; ButtonMotionMask: only with a button held.
                        let (mut tx, mut ty2, mut child) = (0, 0, 0 as Window);
                        XTranslateCoordinates(d, root, root, rx, ry, &mut tx, &mut ty2, &mut child);
                        let over = if child == 0 { "root".into() } else { class_of(d, child) };
                        println!("{:7.3} {} drag {},{} over {}", t(), name, rx, ry, over);
                    }
                    22 => println!("{:7.3} {} configure {},{} {}x{}", t(), name,
                        (ev[6] & 0xffff_ffff) as i32, (ev[6] >> 32) as i32,
                        (ev[7] & 0xffff_ffff) as i32, (ev[7] >> 32) as i32),
                    _ => {}
                }
            }
            XFlush(d);
            std::thread::sleep(Duration::from_millis(5));
        }
        println!("{:7.3} exit", t());
    }
}
