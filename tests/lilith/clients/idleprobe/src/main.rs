//! Prints "idled MS" and "resumed MS" (milliseconds since start) for one ext-idle-notify
//! notification of TIMEOUT_MS. With an active idle inhibitor the compositor never sends "idled".
//!
//!   idleprobe TIMEOUT_MS
use std::io::Write;
use std::time::Instant;
use wayland_client::{
    delegate_noop,
    globals::{registry_queue_init, GlobalListContents},
    protocol::{wl_registry, wl_seat::WlSeat},
    Connection, Dispatch, QueueHandle,
};
use wayland_protocols::ext::idle_notify::v1::client::{
    ext_idle_notification_v1::{Event, ExtIdleNotificationV1},
    ext_idle_notifier_v1::ExtIdleNotifierV1,
};

struct Probe {
    start: Instant,
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for Probe {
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
delegate_noop!(Probe: ignore WlSeat);
delegate_noop!(Probe: ExtIdleNotifierV1);

impl Dispatch<ExtIdleNotificationV1, ()> for Probe {
    fn event(
        state: &mut Self,
        _: &ExtIdleNotificationV1,
        event: Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        let what = match event {
            Event::Idled => "idled",
            Event::Resumed => "resumed",
            _ => return,
        };
        let mut out = std::io::stdout().lock();
        let _ = writeln!(out, "{what} {}", state.start.elapsed().as_millis());
        let _ = out.flush();
    }
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let timeout: u32 = std::env::args()
        .nth(1)
        .ok_or("usage: idleprobe TIMEOUT_MS")?
        .parse()?;
    let conn = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<Probe>(&conn)?;
    let qh = queue.handle();
    let notifier: ExtIdleNotifierV1 = globals.bind(&qh, 1..=1, ())?;
    let seat: WlSeat = globals.bind(&qh, 1..=1, ())?;
    let _notification = notifier.get_idle_notification(timeout, &seat, &qh, ());
    let mut probe = Probe {
        start: Instant::now(),
    };
    println!("ready 0");
    loop {
        queue.blocking_dispatch(&mut probe)?;
    }
}
