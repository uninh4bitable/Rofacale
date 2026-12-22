// Headless-only Wayland geometry regression. No input devices or captures.
mod model;
use model::*;
use std::{
    env,
    fs::File,
    io::{BufRead, BufReader, Write},
    os::{
        fd::{AsFd, FromRawFd},
        unix::net::UnixStream,
    },
    path::PathBuf,
    time::Instant,
};
use wayland_client::{
    delegate_noop,
    globals::{registry_queue_init, GlobalListContents},
    protocol::{
        wl_buffer::WlBuffer,
        wl_compositor::WlCompositor,
        wl_keyboard, wl_pointer,
        wl_region::WlRegion,
        wl_registry,
        wl_seat::WlSeat,
        wl_shm::{self, WlShm},
        wl_shm_pool::WlShmPool,
        wl_subcompositor::WlSubcompositor,
        wl_subsurface::WlSubsurface,
        wl_surface::{self, WlSurface},
    },
    Connection, Dispatch, EventQueue, Proxy, QueueHandle, WEnum,
};

use wayland_protocols_wlr::layer_shell::v1::client::{
    zwlr_layer_shell_v1::{Layer, ZwlrLayerShellV1},
    zwlr_layer_surface_v1::{self, Anchor, ZwlrLayerSurfaceV1},
};

macro_rules! protocol {
    ($module:ident,$path:literal) => {
        #[allow(unused_imports)]
        mod $module {
            use wayland_client;
            use wayland_client::protocol::*;
            pub mod __interfaces {
                use wayland_client::protocol::__interfaces::*;
                wayland_scanner::generate_interfaces!($path);
            }
            use self::__interfaces::*;
            wayland_scanner::generate_client_code!($path);
        }
    };
}
protocol!(xdg, "protocols/xdg-shell.xml");
protocol!(vp, "protocols/wlr-virtual-pointer-unstable-v1.xml");
protocol!(vk, "protocols/virtual-keyboard-unstable-v1.xml");
use vk::{
    zwp_virtual_keyboard_manager_v1::ZwpVirtualKeyboardManagerV1 as KeyboardManager,
    zwp_virtual_keyboard_v1::ZwpVirtualKeyboardV1,
};
use vp::{
    zwlr_virtual_pointer_manager_v1::ZwlrVirtualPointerManagerV1 as PointerManager,
    zwlr_virtual_pointer_v1::ZwlrVirtualPointerV1 as Pointer,
};
use xdg::{
    xdg_popup::{self, XdgPopup},
    xdg_positioner::{self, XdgPositioner},
    xdg_surface::{self, XdgSurface},
    xdg_toplevel::XdgToplevel,
    xdg_wm_base::{self, XdgWmBase},
};

#[derive(Default)]
struct State {
    trace: Trace,
    pointer: Option<Id>,
    keyboard: Option<Id>,
    waiting: Option<XdgSurface>,
    layer_ready: bool,
    popup_rect: Option<Rect>,
}

fn id(surface: &WlSurface) -> Id {
    *surface.data::<Id>().unwrap()
}

impl Dispatch<wl_pointer::WlPointer, ()> for State {
    fn event(
        s: &mut Self,
        _: &wl_pointer::WlPointer,
        e: wl_pointer::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        use wl_pointer::Event::*;
        let event = match e {
            Enter {
                surface,
                surface_x,
                surface_y,
                ..
            } => {
                s.pointer = Some(id(&surface));
                Event::Enter(id(&surface), (surface_x, surface_y))
            }
            Leave { surface, .. } => {
                s.pointer = None;
                Event::Leave(id(&surface))
            }
            Motion {
                surface_x,
                surface_y,
                ..
            } => Event::Motion(s.pointer.unwrap_or(usize::MAX), (surface_x, surface_y)),
            Button { button, state, .. } => Event::Button(
                s.pointer.unwrap_or(usize::MAX),
                button,
                state == WEnum::Value(wl_pointer::ButtonState::Pressed),
            ),
            _ => return,
        };
        s.trace.events.push(event);
    }
}

impl Dispatch<wl_keyboard::WlKeyboard, ()> for State {
    fn event(
        s: &mut Self,
        _: &wl_keyboard::WlKeyboard,
        e: wl_keyboard::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match e {
            wl_keyboard::Event::Enter { surface, .. } => {
                s.keyboard = Some(id(&surface));
                s.trace.keys.push((id(&surface), true));
            }
            wl_keyboard::Event::Leave { surface, .. } => {
                s.keyboard = None;
                s.trace.keys.push((id(&surface), false));
            }
            _ => (),
        }
    }
}

impl Dispatch<XdgWmBase, ()> for State {
    fn event(
        _: &mut Self,
        wm: &XdgWmBase,
        e: xdg_wm_base::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let xdg_wm_base::Event::Ping { serial } = e;
        wm.pong(serial);
    }
}
impl Dispatch<XdgSurface, ()> for State {
    fn event(
        s: &mut Self,
        x: &XdgSurface,
        e: xdg_surface::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let xdg_surface::Event::Configure { serial } = e;
        x.ack_configure(serial);
        if s.waiting.as_ref() == Some(x) {
            s.waiting = None;
        }
    }
}
impl Dispatch<XdgPopup, ()> for State {
    fn event(
        s: &mut Self,
        _: &XdgPopup,
        e: xdg_popup::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let xdg_popup::Event::Configure {
            x,
            y,
            width,
            height,
        } = e
        {
            s.popup_rect = Some(Rect(x, y, width, height));
        }
    }
}
impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(
        _: &mut Self,
        _: &wl_registry::WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}
impl Dispatch<WlSurface, Id> for State {
    fn event(
        _: &mut Self,
        _: &WlSurface,
        _: wl_surface::Event,
        _: &Id,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}
impl Dispatch<ZwlrLayerSurfaceV1, ()> for State {
    fn event(
        s: &mut Self,
        layer: &ZwlrLayerSurfaceV1,
        e: zwlr_layer_surface_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        match e {
            zwlr_layer_surface_v1::Event::Configure {
                serial,
                width,
                height,
            } => {
                assert_eq!((width, height), (PANEL.2 as u32, PANEL.3 as u32));
                layer.ack_configure(serial);
                s.layer_ready = true;
            }
            zwlr_layer_surface_v1::Event::Closed => panic!("layer closed"),
            _ => (),
        }
    }
}
delegate_noop!(State: ignore ZwlrLayerShellV1);
delegate_noop!(State: ignore WlCompositor);
delegate_noop!(State: ignore WlSubcompositor);
delegate_noop!(State: ignore WlSubsurface);
delegate_noop!(State: ignore WlRegion);
delegate_noop!(State: ignore WlShm);
delegate_noop!(State: ignore WlShmPool);
delegate_noop!(State: ignore WlBuffer);
delegate_noop!(State: ignore XdgToplevel);
delegate_noop!(State: ignore XdgPositioner);
delegate_noop!(State: ignore WlSeat);
delegate_noop!(State: ignore PointerManager);
delegate_noop!(State: ignore KeyboardManager);
delegate_noop!(State: ignore Pointer);
delegate_noop!(State: ignore ZwpVirtualKeyboardV1);

struct Replay {
    socket: BufReader<UnixStream>,
    queue: EventQueue<State>,
    state: State,
    comp: WlCompositor,
    sub: WlSubcompositor,
    shm: WlShm,
    layers: ZwlrLayerShellV1,
    wm: XdgWmBase,
    pointer: Pointer,
    time: u32,
    windows: Vec<(XdgSurface, XdgToplevel)>,
    popup: Option<(WlSurface, XdgSurface, XdgPopup, WlBuffer)>,
}

impl Replay {
    fn connect() -> Self {
        // Connect explicitly: an inherited WAYLAND_SOCKET must never win.
        let run = PathBuf::from(env::var_os("SANDBOX").unwrap())
            .join("run")
            .canonicalize()
            .unwrap();
        let socket = |name: &str| {
            let path = run.join(env::var_os(name).unwrap()).canonicalize().unwrap();
            assert_eq!(path.parent(), Some(run.as_path()));
            UnixStream::connect(path).unwrap()
        };
        let ipc = socket("LILITH_SOCKET");
        let conn = Connection::from_socket(socket("WAYLAND_DISPLAY")).unwrap();
        let (globals, queue) = registry_queue_init::<State>(&conn).unwrap();
        let qh = queue.handle();
        let seat: WlSeat = globals.bind(&qh, 1..=5, ()).unwrap();
        let pm: PointerManager = globals.bind(&qh, 1..=2, ()).unwrap();
        let km: KeyboardManager = globals.bind(&qh, 1..=1, ()).unwrap();
        let pointer = pm.create_virtual_pointer(Some(&seat), &qh, ());
        // Headless has no keyboard capability until a keyboard exists.
        // Only observe focus. No keymap or key injection is needed.
        km.create_virtual_keyboard(&seat, &qh, ());
        seat.get_pointer(&qh, ());
        seat.get_keyboard(&qh, ());
        Self {
            socket: BufReader::new(ipc),
            queue,
            state: State::default(),
            comp: globals.bind(&qh, 1..=4, ()).unwrap(),
            sub: globals.bind(&qh, 1..=1, ()).unwrap(),
            shm: globals.bind(&qh, 1..=1, ()).unwrap(),
            layers: globals.bind(&qh, 1..=1, ()).unwrap(),
            wm: globals.bind(&qh, 1..=3, ()).unwrap(),
            pointer,
            time: 1,
            windows: Vec::new(),
            popup: None,
        }
    }

    fn request(&mut self, cmd: &str) -> String {
        writeln!(self.socket.get_mut(), "{cmd}").unwrap();
        let mut line = String::new();
        assert!(self.socket.read_line(&mut line).unwrap() > 0);
        line
    }

    fn command(&mut self, cmd: &str) {
        assert!(self.request(cmd) == "ok\n", "IPC rejected {cmd}");
    }

    fn sync(&mut self) {
        self.queue.roundtrip(&mut self.state).unwrap();
    }

    fn configure(&mut self, surface: &WlSurface, xs: &XdgSurface) {
        self.state.waiting = Some(xs.clone());
        surface.commit();
        while self.state.waiting.is_some() {
            self.queue.blocking_dispatch(&mut self.state).unwrap();
        }
    }

    fn attach(&self, surface: &WlSurface, w: i32, h: i32) -> WlBuffer {
        let qh = self.queue.handle();
        let fd = unsafe { libc::memfd_create(c"georeplay".as_ptr(), libc::MFD_CLOEXEC) };
        assert!(fd >= 0);
        // A fresh memfd is zero-filled. XRGB makes it opaque black.
        let file = unsafe { File::from_raw_fd(fd) };
        file.set_len((4 * w * h) as u64).unwrap();
        let pool = self.shm.create_pool(file.as_fd(), 4 * w * h, &qh, ());
        let buffer = pool.create_buffer(0, w, h, w * 4, wl_shm::Format::Xrgb8888, &qh, ());
        pool.destroy();
        surface.attach(Some(&buffer), 0, 0);
        surface.damage(0, 0, w, h);
        surface.commit();
        buffer
    }

    fn scene(&mut self) -> Model {
        self.command("camera-goto 0 0 1");
        let camera = self.request("camera");
        assert!(camera.contains("\"width\":1920,\"height\":1080"));
        let qh = self.queue.handle();
        for (i, frame) in LAYOUT.into_iter().enumerate() {
            let surface = self.comp.create_surface(&qh, i);
            let xs = self.wm.get_xdg_surface(&surface, &qh, ());
            let top = xs.get_toplevel(&qh, ());
            top.set_app_id(format!("geo-{i}"));
            if i == CHAT {
                // Transients are exempt from spawn eviction even with inertia on.
                top.set_parent(Some(&self.windows[0].1));
            }
            self.configure(&surface, &xs);
            let Rect(x, y, w, h) = frame;
            self.command(&format!("place {x} {y} {w} {h}"));
            let Rect(_, _, w, h) = frame.inside(BORDER);
            let (a, b) = if i == CSD { OFFSET } else { (0, 0) };
            xs.set_window_geometry(a, b, w, h);
            if i == CHAT {
                let region = self.comp.create_region(&qh, ());
                region.add(INPUT_START, 0, w - INPUT_START, h);
                surface.set_input_region(Some(&region));
                region.destroy();
            }
            if i == SUB_PARENT {
                let child = self.comp.create_surface(&qh, SUB);
                let sub = self.sub.get_subsurface(&child, &surface, &qh, ());
                let Rect(x, y, w, h) = CHILD;
                sub.set_position(x, y);
                self.attach(&child, w, h);
            }
            self.attach(&surface, w + 2 * a, h + 2 * b);
            self.windows.push((xs, top));
            self.sync();
            self.sync();
        }
        self.pointer
            .motion_absolute(self.time, 960, 540, 1920, 1080);
        self.pointer.frame();
        self.sync();
        assert_eq!(self.state.keyboard, Some(7));
        assert_eq!(self.state.pointer, None);
        self.state.trace = Trace::default();
        // The only geometry query. Fixed synthetic IDs, no free-form fields.
        let layout = capture(&self.request("state"));
        assert_eq!(layout, LAYOUT, "fixture moved");
        Model::new(layout)
    }

    fn mount_layer(&mut self) {
        let qh = self.queue.handle();
        let root = self.comp.create_surface(&qh, LAYER);
        let layer =
            self.layers
                .get_layer_surface(&root, None, Layer::Overlay, "georeplay".into(), &qh, ());
        let Rect(x, y, w, h) = PANEL;
        layer.set_anchor(Anchor::Top | Anchor::Left);
        layer.set_margin(y, 0, 0, x);
        layer.set_size(w as u32, h as u32);
        layer.set_exclusive_zone(-1);
        root.commit();
        while !self.state.layer_ready {
            self.queue.blocking_dispatch(&mut self.state).unwrap();
        }
        let leaf = self.comp.create_surface(&qh, LEAF);
        let sub = self.sub.get_subsurface(&leaf, &root, &qh, ());
        let Rect(dx, dy, a, b) = EXTENSION;
        sub.set_position(dx, dy);
        self.attach(&leaf, a, b);
        self.attach(&root, w, h);
    }

    fn menu(&mut self, on: bool) {
        if !on {
            let (s, x, p, b) = self.popup.take().unwrap();
            p.destroy();
            x.destroy();
            s.destroy();
            b.destroy();
            return;
        }
        let qh = self.queue.handle();
        let surface = self.comp.create_surface(&qh, MENU);
        let xs = self.wm.get_xdg_surface(&surface, &qh, ());
        let pos = self.wm.create_positioner(&qh, ());
        let Rect(x, y, w, h) = POPUP;
        pos.set_anchor_rect(x, y, 1, 1);
        pos.set_anchor(xdg_positioner::Anchor::TopLeft);
        pos.set_gravity(xdg_positioner::Gravity::BottomRight);
        pos.set_size(w, h);
        let popup = xs.get_popup(Some(&self.windows[MENU_PARENT].0), &pos, &qh, ());
        pos.destroy();
        self.state.popup_rect = None;
        self.configure(&surface, &xs);
        assert_eq!(self.state.popup_rect, Some(POPUP));
        let buffer = self.attach(&surface, w, h);
        self.popup = Some((surface, xs, popup, buffer));
    }

    fn send(&mut self, step: Step) -> Trace {
        self.time += 1;
        match step {
            Step::Camera(Camera(x, y, z)) => self.command(&format!("camera-goto {x} {y} {z}")),
            Step::Absolute(x, y) => self
                .pointer
                .motion_absolute(self.time, x as u32, y as u32, 1920, 1080),
            Step::Relative(x, y) => self.pointer.motion(self.time, x, y),
            Step::Layer => self.mount_layer(),
            Step::Button(code, down) => {
                use wl_pointer::ButtonState::*;
                self.pointer
                    .button(self.time, code, if down { Pressed } else { Released });
            }
            Step::Popup(on) => self.menu(on),
        }
        self.pointer.frame();
        self.sync();
        // Button release and camera changes schedule an idle re-pick.
        if matches!(
            step,
            Step::Layer | Step::Button(_, false) | Step::Camera(_) | Step::Popup(_)
        ) {
            self.sync()
        }
        std::mem::take(&mut self.state.trace)
    }
}

fn capture(state: &str) -> [Rect; 8] {
    std::array::from_fn(|id| {
        let marker = format!("\"app_id\":\"geo-{id}\"");
        let row = state
            .split_once(&marker)
            .expect("missing test window")
            .1
            .split('}')
            .next()
            .unwrap();
        let number = |key: &str| {
            row.split_once(&format!("\"{key}\":"))
                .unwrap()
                .1
                .split(',')
                .next()
                .unwrap()
                .parse()
                .unwrap()
        };
        Rect(number("x"), number("y"), number("width"), number("height"))
    })
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = env::args().skip(1);
    let seed: u64 = args.next().ok_or("seed")?.parse()?;
    let cases: u64 = args.next().ok_or("cases")?.parse()?;
    if cases == 0 {
        return Err("empty run".into());
    }
    // A broken connection or a rejected fixture must also be reproducible.
    std::panic::set_hook(Box::new(move |info| {
        eprintln!("FAIL seed={seed} {info} | scripts/lilith/test-geometry-replay.sh \"$LILITH_PREFIX\" {seed} {cases}");
        std::process::exit(1);
    }));
    let start = Instant::now();
    println!("georeplay seed={seed} cases={cases}");
    let mut client = Replay::connect();
    let mut model = client.scene();
    let mut failures = 0;
    for (class, count) in [("geometry", cases), ("layer-child", 1), ("two-buttons", 2)] {
        let mut failed = 0;
        for index in 0..count {
            let steps = match class {
                "geometry" => gesture(seed, index, &model.layout),
                "layer-child" => {
                    let mut steps = vec![
                        Step::Absolute(960, 540),
                        Step::Camera(Camera(0., 0., 1.)),
                        Step::Layer,
                    ];
                    steps.extend(layer_drag());
                    steps
                }
                _ if index == 0 => two_buttons(LEFT, RIGHT).to_vec(),
                _ => two_buttons(RIGHT, LEFT).to_vec(),
            };
            for step in steps {
                let want = model.apply(step);
                let got = client.send(step);
                if !want.matches(&got, model.camera.2)
                    || client.state.keyboard != Some(model.keyboard)
                    || client.state.pointer != model.pointer
                {
                    failed += 1;
                    if failed <= 5 {
                        let replay = if class == "geometry" {
                            index + 1
                        } else {
                            cases
                        };
                        eprintln!("FAIL class={class} seed={seed} case={} {:?} {step:?} expected={want:?} focus={:?}/{} got={got:?} focus={:?}/{:?} | scripts/lilith/test-geometry-replay.sh \"$LILITH_PREFIX\" {seed} {replay}",
                          index+1,model.camera,model.pointer,model.keyboard,client.state.pointer,client.state.keyboard);
                    }
                }
            }
        }
        println!("class={class} cases={count} failures={failed}");
        failures += failed;
    }
    let cases = cases + 3;
    println!(
        "seed={seed} cases={cases} failures={failures} elapsed={:?}",
        start.elapsed()
    );
    if failures > 0 {
        std::process::exit(1)
    }
    Ok(())
}
