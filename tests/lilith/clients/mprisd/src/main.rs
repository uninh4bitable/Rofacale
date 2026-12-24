//! Minimal MPRIS player for the sandbox (scripts/lilith/test-clients.sh), on its private session bus.
//! The playhead advances at `--rate`. Commands on stdin, one per line:
//!   seek SECONDS   jump there and emit Seeked, as a well-behaved player does
//!   jump SECONDS   jump there silently (a player that never signals Seeked)
//!   pause | play   PlaybackStatus change with PropertiesChanged
//!   rate R         change the playback rate silently
//!   notify-rate R  change Rate with PropertiesChanged
//! Next and Previous replace the track without Seeked. MPRIS_TEST_NAME sets a
//! separate bus suffix for simultaneous players in an isolated session.
//! Each read of the Player properties is counted (playerctl reads Position through GetAll on
//! every run); `stats` prints the count and the playhead last.
use dbus::{
    arg::{PropMap, RefArg, Variant},
    blocking::Connection,
    channel::Sender,
    Message, Path,
};
use std::{
    collections::HashMap,
    io::BufRead,
    sync::mpsc,
    thread,
    time::{Duration, Instant},
};

const OBJ: &str = "/org/mpris/MediaPlayer2";
const PLAYER: &str = "org.mpris.MediaPlayer2.Player";
const PROPS: &str = "org.freedesktop.DBus.Properties";
const LENGTH_US: i64 = 600_000_000;

struct State {
    track: u32,
    playing: bool,
    rate: f64,
    base_us: f64,
    since: Instant,
    position_reads: u64,
    player_reads: u64,
}
impl State {
    fn position_us(&self) -> i64 {
        let p = if self.playing {
            self.base_us + self.since.elapsed().as_secs_f64() * 1e6 * self.rate
        } else {
            self.base_us
        };
        (p as i64).clamp(0, LENGTH_US)
    }
    fn set_position(&mut self, us: f64) {
        self.base_us = us;
        self.since = Instant::now();
    }
}
fn var<T: RefArg + 'static>(v: T) -> Variant<Box<dyn RefArg>> {
    Variant(Box::new(v))
}
fn metadata(track: u32) -> PropMap {
    let mut m = PropMap::new();
    m.insert(
        "mpris:trackid".into(),
        var(Path::new(format!("/org/mpris/MediaPlayer2/track/{track}")).unwrap()),
    );
    m.insert("mpris:length".into(), var(LENGTH_US));
    m.insert(
        "xesam:title".into(),
        var(if track == 1 {
            "Pulse test".into()
        } else {
            format!("Track {track}")
        }),
    );
    m.insert("xesam:artist".into(), var(vec!["Sandbox".to_string()]));
    m.insert("xesam:album".into(), var("Fixture".to_string()));
    m
}
fn player_props(s: &State) -> PropMap {
    let mut m = PropMap::new();
    let status = if s.playing { "Playing" } else { "Paused" };
    m.insert("PlaybackStatus".into(), var(status.to_string()));
    m.insert("Rate".into(), var(s.rate));
    m.insert("Metadata".into(), var(metadata(s.track)));
    if std::env::var_os("MPRIS_TEST_NO_POSITION").is_none() {
        m.insert("Position".into(), var(s.position_us()));
    }
    m.insert("Volume".into(), var(1.0_f64));
    for k in [
        "CanPlay",
        "CanPause",
        "CanSeek",
        "CanControl",
        "CanGoNext",
        "CanGoPrevious",
    ] {
        m.insert(k.into(), var(true));
    }
    m
}
fn root_props() -> PropMap {
    let mut m = PropMap::new();
    m.insert("Identity".into(), var("Pulse test player".to_string()));
    m.insert("CanQuit".into(), var(false));
    m.insert("CanRaise".into(), var(false));
    m.insert("HasTrackList".into(), var(false));
    m.insert("SupportedUriSchemes".into(), var(Vec::<String>::new()));
    m.insert("SupportedMimeTypes".into(), var(Vec::<String>::new()));
    m
}
fn emit_status(bus: &Connection, s: &State) {
    let mut changed = PropMap::new();
    let status = if s.playing { "Playing" } else { "Paused" };
    changed.insert("PlaybackStatus".into(), var(status.to_string()));
    emit_properties(bus, changed);
}
fn emit_properties(bus: &Connection, changed: PropMap) {
    let m = Message::new_signal(OBJ, PROPS, "PropertiesChanged")
        .unwrap()
        .append3(PLAYER, changed, Vec::<String>::new());
    let _ = bus.send(m);
}
fn emit_seeked(bus: &Connection, s: &State) {
    let m = Message::new_signal(OBJ, PLAYER, "Seeked")
        .unwrap()
        .append1(s.position_us());
    let _ = bus.send(m);
}

fn main() {
    let mut rate = 1.0;
    let args: Vec<String> = std::env::args().skip(1).collect();
    if let [flag, r] = args.as_slice() {
        if flag == "--rate" {
            rate = r.parse().expect("rate");
        }
    }
    let bus = Connection::new_session().expect("session bus");
    let name = std::env::var("MPRIS_TEST_NAME").unwrap_or_else(|_| "pulsetest".into());
    bus.request_name(format!("org.mpris.MediaPlayer2.{name}"), false, true, true)
        .expect("name");
    let mut s = State {
        track: 1,
        playing: true,
        rate,
        base_us: 0.0,
        since: Instant::now(),
        position_reads: 0,
        player_reads: 0,
    };
    let (tx, rx) = mpsc::channel::<String>();
    thread::spawn(move || {
        for line in std::io::stdin().lock().lines().map_while(Result::ok) {
            if tx.send(line).is_err() {
                break;
            }
        }
    });
    loop {
        while let Ok(line) = rx.try_recv() {
            let mut w = line.split_whitespace();
            match (w.next(), w.next().and_then(|v| v.parse::<f64>().ok())) {
                (Some("seek"), Some(sec)) => {
                    s.set_position(sec * 1e6);
                    emit_seeked(&bus, &s);
                }
                (Some("jump"), Some(sec)) => s.set_position(sec * 1e6),
                (Some(op @ ("rate" | "notify-rate")), Some(r)) => {
                    let p = s.position_us() as f64;
                    s.rate = r;
                    s.set_position(p);
                    if op == "notify-rate" {
                        emit_properties(&bus, PropMap::from([("Rate".into(), var(r))]));
                    }
                }
                (Some("pause"), _) => {
                    let p = s.position_us() as f64;
                    s.playing = false;
                    s.set_position(p);
                    emit_status(&bus, &s);
                }
                (Some("play"), _) => {
                    s.playing = true;
                    s.since = Instant::now();
                    emit_status(&bus, &s);
                }
                (Some("stats"), _) => {
                    println!(
                        "position_reads {} player_reads {} playhead_s {:.3}",
                        s.position_reads,
                        s.player_reads,
                        s.position_us() as f64 / 1e6
                    );
                }
                _ => eprintln!("mprisd: unknown command {line:?}"),
            }
        }
        let m = match bus
            .channel()
            .blocking_pop_message(Duration::from_millis(50))
        {
            Ok(Some(m)) => m,
            Ok(None) => continue,
            Err(_) => break, // The disposable session bus is gone.
        };
        if m.msg_type() != dbus::MessageType::MethodCall {
            continue;
        }
        let (iface, member) = (
            m.interface().map(|i| i.to_string()),
            m.member().map(|i| i.to_string()),
        );
        let reply = match (iface.as_deref(), member.as_deref()) {
            (Some(PROPS), Some("Get")) => {
                let (i, p): (String, String) = m.read2().unwrap_or_default();
                if p == "Position" {
                    s.position_reads += 1;
                }
                let all: HashMap<String, Variant<Box<dyn RefArg>>> = if i == PLAYER {
                    player_props(&s)
                } else {
                    root_props()
                };
                match all.into_iter().find(|(k, _)| *k == p) {
                    Some((_, v)) => m.method_return().append1(v),
                    None => m.error(
                        &"org.freedesktop.DBus.Error.UnknownProperty".into(),
                        &std::ffi::CString::new("unknown").unwrap(),
                    ),
                }
            }
            (Some(PROPS), Some("GetAll")) => {
                let i: String = m.read1().unwrap_or_default();
                if i == PLAYER {
                    s.player_reads += 1;
                }
                m.method_return().append1(if i == PLAYER {
                    player_props(&s)
                } else {
                    root_props()
                })
            }
            (Some(PLAYER), Some(op @ ("Next" | "Previous"))) => {
                s.track = if op == "Next" {
                    s.track + 1
                } else {
                    s.track.saturating_sub(1).max(1)
                };
                s.set_position(0.);
                emit_properties(
                    &bus,
                    PropMap::from([("Metadata".into(), var(metadata(s.track)))]),
                );
                m.method_return()
            }
            (Some(PLAYER), Some("SetPosition" | "Seek"))
                if std::env::var_os("MPRIS_TEST_NO_POSITION").is_some() =>
            {
                m.error(
                    &"org.freedesktop.DBus.Error.NotSupported".into(),
                    &std::ffi::CString::new("seek unavailable").unwrap(),
                )
            }
            (Some(PLAYER), Some("SetPosition")) => {
                let (_, us): (Path, i64) = m.read2().unwrap_or((Path::new("/").unwrap(), 0));
                s.set_position(us as f64);
                emit_seeked(&bus, &s);
                m.method_return()
            }
            (Some(PLAYER), Some("Seek")) => {
                let off: i64 = m.read1().unwrap_or(0);
                let p = s.position_us() as f64 + off as f64;
                s.set_position(p);
                emit_seeked(&bus, &s);
                m.method_return()
            }
            (Some(PLAYER), Some(op @ ("Play" | "Pause" | "PlayPause"))) => {
                let p = s.position_us() as f64;
                s.playing = match op {
                    "Play" => true,
                    "Pause" => false,
                    _ => !s.playing,
                };
                s.set_position(p);
                emit_status(&bus, &s);
                m.method_return()
            }
            (Some(PLAYER), Some(_)) => m.method_return(),
            _ => m.error(
                &"org.freedesktop.DBus.Error.UnknownMethod".into(),
                &std::ffi::CString::new("unknown").unwrap(),
            ),
        };
        let _ = bus.send(reply);
    }
}
