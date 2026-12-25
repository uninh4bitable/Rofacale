//! A well-behaved window: it takes the size it is given, and goes when it is asked to.
//!
//!   pane APP_ID [alpha A] [keys FILE] [bell MS] [draw FLAG]
//!       alpha A     how solid it is, 0 to 1
//!       keys FILE   write the first letter typed into it to FILE
//!       bell MS     ask for attention after MS
//!       draw FLAG   when FLAG.go is there, paint small pieces one by one, then make FLAG.done
//!   pane serve SOCKET         a program that already runs: it opens the window that is asked for there
//!   pane ask SOCKET APP_ID    ask it, and hand it the activation token of this process
//!
//! It prints the size of each configure.

use std::fs::File;
use std::io::{Read, Write};
use std::os::fd::{AsFd, AsRawFd, FromRawFd};
use std::os::unix::fs::FileExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::path::Path;
use std::time::{Duration, Instant};

use wayland_client::protocol::{
    wl_buffer::{self, WlBuffer},
    wl_compositor::WlCompositor,
    wl_keyboard::{self, WlKeyboard},
    wl_registry::{self, WlRegistry},
    wl_seat::{self, WlSeat},
    wl_shm::{Format, WlShm},
    wl_shm_pool::WlShmPool,
    wl_surface::WlSurface,
};
use wayland_client::{delegate_noop, Connection, Dispatch, EventQueue, QueueHandle, WEnum};
use wayland_protocols::xdg::activation::v1::client::{
    xdg_activation_token_v1::{self, XdgActivationTokenV1},
    xdg_activation_v1::XdgActivationV1,
};
use wayland_protocols::xdg::shell::client::{
    xdg_surface::{self, XdgSurface},
    xdg_toplevel::{self, XdgToplevel},
    xdg_wm_base::{self, XdgWmBase},
};

const PAPER: u32 = 0x20242c;
const CELL: (i32, i32) = (8, 16);

/// What is on the surface: the memory both sides see, and whether the compositor still reads it.
struct Sheet {
    memory: File,
    buffer: WlBuffer,
    size: (i32, i32),
    busy: bool,
}

struct Pane {
    compositor: Option<WlCompositor>,
    shm: Option<WlShm>,
    shell: Option<XdgWmBase>,
    activation: Option<XdgActivationV1>,
    keyboard: Option<WlKeyboard>,
    surface: Option<WlSurface>,
    sheet: Option<Sheet>,
    alpha: f32,
    wanted: (i32, i32),
    keys: Option<String>,
}

impl Pane {
    fn colour(&self, rgb: u32) -> [u8; 4] {
        let part = |shift: u32| ((rgb >> shift & 255) as f32 * self.alpha).round() as u32;
        let alpha = (255.0 * self.alpha).round() as u32;
        (alpha << 24 | part(16) << 16 | part(8) << 8 | part(0)).to_le_bytes()
    }

    /// A whole sheet of paper, of the size that the window is to have.
    fn cover(&mut self, qh: &QueueHandle<Self>) {
        let (w, h) = self.wanted;
        if self.sheet.as_ref().is_some_and(|s| s.size == (w, h)) {
            return self.surface.as_ref().unwrap().commit();
        }
        let bytes = self.colour(PAPER).repeat((w * h) as usize);
        let mut memory = unsafe { File::from_raw_fd(libc::memfd_create(c"pane".as_ptr(), 0)) };
        memory.write_all(&bytes).unwrap();
        let format = if self.alpha < 1.0 { Format::Argb8888 } else { Format::Xrgb8888 };
        let pool = self.shm.as_ref().unwrap().create_pool(memory.as_fd(), w * h * 4, qh, ());
        let buffer = pool.create_buffer(0, w, h, w * 4, format, qh, ());
        pool.destroy();
        if let Some(old) = self.sheet.replace(Sheet { memory, buffer, size: (w, h), busy: false }) {
            old.buffer.destroy();
        }
        self.show(0, 0, w, h);
    }

    fn show(&mut self, x: i32, y: i32, w: i32, h: i32) {
        let (surface, sheet) = (self.surface.as_ref().unwrap(), self.sheet.as_mut().unwrap());
        surface.attach(Some(&sheet.buffer), 0, 0);
        surface.damage_buffer(x, y, w, h);
        surface.commit();
        sheet.busy = true;
    }

    /// One small piece, of two colours, as a character is.
    fn piece(&mut self, dice: &mut Dice) {
        let (w, h) = self.sheet.as_ref().unwrap().size;
        let (x, y) = (dice.roll(w / CELL.0) * CELL.0, dice.roll(h / CELL.1) * CELL.1);
        let inks = [dice.roll(1 << 24), dice.roll(1 << 24)].map(|c| self.colour(c as u32));
        for row in 0..CELL.1 {
            let line: Vec<u8> = (0..CELL.0).flat_map(|_| inks[dice.roll(2) as usize]).collect();
            let at = ((y + row) * w + x) as u64 * 4;
            self.sheet.as_ref().unwrap().memory.write_all_at(&line, at).unwrap();
        }
        self.show(x, y, CELL.0, CELL.1);
    }
}

/// The same numbers in every run.
struct Dice(u32);

impl Dice {
    fn roll(&mut self, sides: i32) -> i32 {
        self.0 = self.0.wrapping_mul(1_103_515_245).wrapping_add(12_345);
        (((self.0 >> 8) as u64 * sides as u64) >> 24) as i32
    }
}

impl Dispatch<WlRegistry, ()> for Pane {
    fn event(s: &mut Self, r: &WlRegistry, e: wl_registry::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        let wl_registry::Event::Global { name, interface, version } = e else { return };
        match interface.as_str() {
            "wl_compositor" => s.compositor = Some(r.bind(name, version.min(4), qh, ())),
            "wl_shm" => s.shm = Some(r.bind(name, 1, qh, ())),
            "xdg_wm_base" => s.shell = Some(r.bind(name, version.min(3), qh, ())),
            "xdg_activation_v1" => s.activation = Some(r.bind(name, 1, qh, ())),
            "wl_seat" => drop(r.bind::<WlSeat, _, _>(name, version.min(5), qh, ())),
            _ => {}
        }
    }
}

impl Dispatch<WlSeat, ()> for Pane {
    fn event(s: &mut Self, seat: &WlSeat, e: wl_seat::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        let wl_seat::Event::Capabilities { capabilities: WEnum::Value(has) } = e else { return };
        if has.contains(wl_seat::Capability::Keyboard) && s.keyboard.is_none() {
            s.keyboard = Some(seat.get_keyboard(qh, ()));
        }
    }
}

impl Dispatch<XdgWmBase, ()> for Pane {
    fn event(_: &mut Self, wm: &XdgWmBase, e: xdg_wm_base::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_wm_base::Event::Ping { serial } = e {
            wm.pong(serial);
        }
    }
}

impl Dispatch<XdgToplevel, ()> for Pane {
    fn event(s: &mut Self, _: &XdgToplevel, e: xdg_toplevel::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        match e {
            xdg_toplevel::Event::Configure { width, height, .. } => {
                println!("configure {width}x{height}");
                if width > 0 && height > 0 {
                    s.wanted = (width, height);
                }
            }
            xdg_toplevel::Event::Close => std::process::exit(0),
            _ => {}
        }
    }
}

impl Dispatch<XdgSurface, ()> for Pane {
    fn event(s: &mut Self, xs: &XdgSurface, e: xdg_surface::Event, _: &(), _: &Connection, qh: &QueueHandle<Self>) {
        if let xdg_surface::Event::Configure { serial } = e {
            xs.ack_configure(serial);
            s.cover(qh);
        }
    }
}

impl Dispatch<WlBuffer, ()> for Pane {
    fn event(s: &mut Self, b: &WlBuffer, e: wl_buffer::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let (wl_buffer::Event::Release, Some(sheet)) = (e, &mut s.sheet) {
            sheet.busy &= sheet.buffer != *b;
        }
    }
}

impl Dispatch<WlKeyboard, ()> for Pane {
    fn event(s: &mut Self, _: &WlKeyboard, e: wl_keyboard::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        let wl_keyboard::Event::Key { key, state: WEnum::Value(wl_keyboard::KeyState::Pressed), .. } = e else { return };
        let rows = [(16, "qwertyuiop"), (30, "asdfghjkl"), (44, "zxcvbnm")];
        let letter = rows.iter().find_map(|(first, row)| row.chars().nth(key.checked_sub(*first)? as usize));
        if let (Some(letter), Some(file)) = (letter, s.keys.take()) {
            std::fs::write(file, format!("{letter}\n")).unwrap();
        }
    }
}

impl Dispatch<XdgActivationTokenV1, ()> for Pane {
    fn event(s: &mut Self, t: &XdgActivationTokenV1, e: xdg_activation_token_v1::Event, _: &(), _: &Connection, _: &QueueHandle<Self>) {
        if let xdg_activation_token_v1::Event::Done { token } = e {
            s.activation.as_ref().unwrap().activate(token, s.surface.as_ref().unwrap());
            t.destroy();
        }
    }
}

delegate_noop!(Pane: ignore WlCompositor);
delegate_noop!(Pane: ignore WlShm);
delegate_noop!(Pane: ignore WlShmPool);
delegate_noop!(Pane: ignore WlSurface);
delegate_noop!(Pane: ignore XdgActivationV1);

/// Handle what comes until `until` holds. It is asked again at least every 4 ms.
fn attend(queue: &mut EventQueue<Pane>, pane: &mut Pane, mut until: impl FnMut(&Pane) -> bool) {
    while !until(pane) {
        queue.flush().unwrap();
        if let Some(guard) = queue.prepare_read() {
            let mut fd = libc::pollfd { fd: guard.connection_fd().as_raw_fd(), events: libc::POLLIN, revents: 0 };
            if unsafe { libc::poll(&mut fd, 1, 4) } > 0 {
                guard.read().unwrap();
            }
        }
        queue.dispatch_pending(pane).unwrap();
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = args.iter().map(String::as_str).collect();
    if let ["ask", socket, app] = args[..] {
        let token = std::env::var("XDG_ACTIVATION_TOKEN").unwrap_or_default();
        return write!(UnixStream::connect(socket).unwrap(), "{app} {token}").unwrap();
    }
    let option = |name| args.iter().skip(1).position(|a| *a == name).map(|i| args[i + 2]);
    let mut pane = Pane {
        compositor: None,
        shm: None,
        shell: None,
        activation: None,
        keyboard: None,
        surface: None,
        sheet: None,
        alpha: option("alpha").map_or(1.0, |a| a.parse().unwrap()),
        wanted: (700, 500),
        keys: option("keys").map(String::from),
    };
    let connection = Connection::connect_to_env().unwrap();
    let mut queue = connection.new_event_queue();
    let qh = queue.handle();
    connection.display().get_registry(&qh, ());
    queue.roundtrip(&mut pane).unwrap();

    let mut asked = String::new();
    if let ["serve", socket] = args[..] {
        let (mut client, _) = UnixListener::bind(socket).unwrap().accept().unwrap();
        client.read_to_string(&mut asked).unwrap();
    }
    let (app, token) = asked.split_once(' ').unwrap_or((args[0], ""));

    let surface = pane.compositor.as_ref().unwrap().create_surface(&qh, ());
    let role = pane.shell.as_ref().unwrap().get_xdg_surface(&surface, &qh, ());
    let window = role.get_toplevel(&qh, ());
    window.set_app_id(app.into());
    window.set_title(app.into());
    if !token.is_empty() {
        pane.activation.as_ref().unwrap().activate(token.into(), &surface);
    }
    surface.commit();
    pane.surface = Some(surface);

    if let Some(ms) = option("bell") {
        let due = Instant::now() + Duration::from_millis(ms.parse().unwrap());
        attend(&mut queue, &mut pane, |_| Instant::now() >= due);
        pane.activation.as_ref().unwrap().get_activation_token(&qh, ()).commit();
    }
    if let Some(flag) = option("draw") {
        attend(&mut queue, &mut pane, |_| Path::new(&format!("{flag}.go")).exists());
        let mut dice = Dice(7);
        for _ in 0..250 {
            let next = Instant::now() + Duration::from_millis(4);
            attend(&mut queue, &mut pane, |p| Instant::now() >= next && p.sheet.as_ref().is_some_and(|s| !s.busy));
            pane.piece(&mut dice);
        }
        queue.flush().unwrap();
        File::create(format!("{flag}.done")).unwrap();
    }
    loop {
        queue.blocking_dispatch(&mut pane).unwrap();
    }
}
