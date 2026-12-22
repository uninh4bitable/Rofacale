//! Instinct: where a new window could go, with the reason for thinking so.
//!
//! It proposes from the user's own rules and, only while learning is on, from how often a program
//! was put beside another by hand. It knows program names and sides, never titles or contents.
//! Nothing moves unless the proposal is accepted, and nothing is written unless the user asked
//! for learning, a rule or a mute.

use std::collections::HashMap;
use std::fmt::Write as _;
use std::io::{Read, Write as _};
use std::os::unix::fs::OpenOptionsExt;
use std::path::PathBuf;
use std::{env, fs};

use crate::chronos::{Plan, Refusal};
use crate::gravity::{Body, GAP, escape};
use crate::scene::{Handle, Place, Scene};

/// Outcomes kept per pair of programs, so that a new habit replaces an old one.
const KEPT: usize = 20;
const PAIRS: usize = 64;
/// Windows with at most this between them are beside each other, in canvas units.
const NEAR: i32 = 64;
const MAX_FILE: u64 = 64 * 1024;
const MAX_NAME: usize = 64;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Side {
    Left,
    Right,
    Above,
    Below,
}

const SIDES: [(Side, &str, char); 4] = [
    (Side::Left, "left", 'l'),
    (Side::Right, "right", 'r'),
    (Side::Above, "above", 'a'),
    (Side::Below, "below", 'b'),
];

impl Side {
    fn named(name: &str) -> Option<Self> {
        SIDES.iter().find(|s| s.1 == name).map(|s| s.0)
    }

    fn of(letter: char) -> Option<Self> {
        SIDES.iter().find(|s| s.2 == letter).map(|s| s.0)
    }

    pub fn name(self) -> &'static str {
        SIDES[self as usize].1
    }

    fn letter(self) -> char {
        SIDES[self as usize].2
    }
}

/// A pair of programs: the one placed and the one it was beside, or not ('-'), oldest first.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Habit {
    app: String,
    beside: String,
    sides: String,
}

#[derive(Clone, Debug, PartialEq, Eq)]
struct Rule {
    app: String,
    beside: String,
    side: Side,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Offer {
    pub window: Handle,
    neighbour: Handle,
    pub app: String,
    pub beside: String,
    pub side: Side,
    /// So many times of so many; 0 of 0 for a rule.
    pub hits: u32,
    pub of: u32,
    pub plan: Plan,
}

pub struct Instinct {
    pub on: bool,
    pub learn: bool,
    /// Least examples and least share in percent for a proposal.
    need: (u32, u32),
    rules: Vec<Rule>,
    /// The least recently used first.
    habits: Vec<Habit>,
    muted: Vec<(String, String)>,
    apps: HashMap<Handle, String>,
    offer: Option<Offer>,
    /// What the last placement taught, and the depth of the history then.
    last: Option<(usize, Vec<(String, String)>)>,
    file: Option<PathBuf>,
}

impl Offer {
    pub fn reason(&self) -> String {
        let side = match self.side {
            Side::Left => "left of",
            Side::Right => "right of",
            Side::Above => "above",
            Side::Below => "below",
        };
        let (app, beside) = (&self.app, &self.beside);
        if self.of == 0 {
            return format!("Your rule: {app} {side} {beside}");
        }
        let (hits, of) = (self.hits, self.of);
        format!("You put {app} {side} {beside} {hits} of {of} times")
    }
}

impl Default for Instinct {
    fn default() -> Self {
        Self {
            on: false,
            learn: false,
            need: (5, 80),
            rules: Vec::new(),
            habits: Vec::new(),
            muted: Vec::new(),
            apps: HashMap::new(),
            offer: None,
            last: None,
            file: None,
        }
    }
}

/// Names that need no escaping anywhere.
fn valid(app: &str) -> bool {
    !app.is_empty()
        && app.len() <= MAX_NAME
        && app
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || matches!(c, '-' | '_' | '.'))
}

/// On which side of `b` the window `a` is, if beside it at all.
fn side(a: &Place, b: &Place) -> Option<Side> {
    if a.output != b.output || a.tags & b.tags == 0 {
        return None;
    }
    let level = a.y < b.y + b.height && b.y < a.y + a.height;
    let stacked = a.x < b.x + b.width && b.x < a.x + a.width;
    let near = |gap: i32| (0..=NEAR).contains(&gap);
    if level && near(b.x - a.x - a.width) {
        Some(Side::Left)
    } else if level && near(a.x - b.x - b.width) {
        Some(Side::Right)
    } else if stacked && near(b.y - a.y - a.height) {
        Some(Side::Above)
    } else if stacked && near(a.y - b.y - b.height) {
        Some(Side::Below)
    } else {
        None
    }
}

pub fn default_file() -> Option<PathBuf> {
    env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/state")))
        .filter(|p| p.is_absolute())
        .map(|p| p.join("lilith/instinct"))
}

impl Instinct {
    /// Read what an earlier session kept. No file, nothing kept, nothing switched on.
    pub fn open(&mut self, file: Option<PathBuf>) {
        self.file = file;
        let mut text = String::new();
        let read = self
            .file
            .as_ref()
            .and_then(|f| fs::File::open(f).ok())
            .map(|f| f.take(MAX_FILE).read_to_string(&mut text));
        if !matches!(read, Some(Ok(_))) {
            return;
        }
        for line in text.lines() {
            let words: Vec<&str> = line.split(' ').collect();
            match words[..] {
                ["on"] => self.on = true,
                ["learn"] => self.learn = true,
                ["need", n, share] => {
                    let _ = self.need(n, share);
                }
                ["rule", a, b, s] => {
                    let _ = self.rule(a, b, s);
                }
                ["mute", a, b] if valid(a) && valid(b) && self.muted.len() < PAIRS => {
                    self.muted.push((a.into(), b.into()));
                }
                ["habit", a, b, sides]
                    if valid(a)
                        && valid(b)
                        && self.habits.len() < PAIRS
                        && sides.len() <= KEPT
                        && sides.chars().all(|c| c == '-' || Side::of(c).is_some()) =>
                {
                    self.habits.push(Habit {
                        app: a.into(),
                        beside: b.into(),
                        sides: sides.into(),
                    });
                }
                _ => {}
            }
        }
    }

    /// Losing what was learnt is no reason to disturb the session, so errors are not reported.
    fn save(&self) {
        let Some(file) = &self.file else { return };
        let mut s = String::new();
        for (set, word) in [(self.on, "on\n"), (self.learn, "learn\n")] {
            if set {
                s.push_str(word);
            }
        }
        let _ = writeln!(s, "need {} {}", self.need.0, self.need.1);
        for r in &self.rules {
            let _ = writeln!(s, "rule {} {} {}", r.app, r.beside, r.side.name());
        }
        for (a, b) in &self.muted {
            let _ = writeln!(s, "mute {a} {b}");
        }
        for h in &self.habits {
            let _ = writeln!(s, "habit {} {} {}", h.app, h.beside, h.sides);
        }
        let new = file.with_extension("new");
        if let Some(dir) = file.parent() {
            let _ = fs::create_dir_all(dir);
        }
        // Which programs are used is nobody else's business.
        let _ = fs::remove_file(&new);
        let written = (fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(0o600))
        .open(&new)
        .and_then(|mut f| f.write_all(s.as_bytes()));
        if written.is_ok() {
            let _ = fs::rename(&new, file);
        }
    }

    pub fn window(&mut self, window: Handle, app: &str) {
        if valid(app) {
            self.apps.insert(window, app.into());
        }
    }

    pub fn window_gone(&mut self, window: Handle) {
        self.apps.remove(&window);
        if (self.offer.as_ref()).is_some_and(|o| o.window == window || o.neighbour == window) {
            self.offer = None;
        }
    }

    /// The user put `window` where `scene` has it. `depth` is that of the history with this step.
    pub fn placed(&mut self, scene: &Scene, window: Handle, depth: usize) {
        self.last = None;
        let (Some(app), Some(at)) = (self.apps.get(&window), scene.place(window)) else {
            return;
        };
        if !self.learn {
            return;
        }
        let app = app.clone();
        // Every other program around is one example: beside it on some side, or not.
        let mut seen: Vec<(String, Option<Side>)> = Vec::new();
        for p in &scene.places {
            let same = p.output == at.output && p.tags & at.tags != 0;
            let Some(other) = self.apps.get(&p.window).filter(|o| same && **o != app) else {
                continue;
            };
            let beside = side(at, p);
            match seen.iter_mut().find(|s| s.0 == *other) {
                Some(s) => s.1 = s.1.or(beside),
                None => seen.push((other.clone(), beside)),
            }
        }
        for (other, beside) in &seen {
            let old = (self.habits.iter()).position(|h| h.app == app && h.beside == *other);
            let mut habit = match old {
                Some(i) => self.habits.remove(i),
                None => Habit {
                    app: app.clone(),
                    beside: other.clone(),
                    sides: String::new(),
                },
            };
            if habit.sides.len() == KEPT {
                habit.sides.remove(0);
            }
            habit.sides.push(beside.map_or('-', Side::letter));
            if self.habits.len() == PAIRS {
                self.habits.remove(0);
            }
            self.habits.push(habit);
        }
        if !seen.is_empty() {
            let pairs = seen.into_iter().map(|(other, _)| (app.clone(), other));
            self.last = Some((depth, pairs.collect()));
            self.save();
        }
    }

    /// The history went back to `depth` steps: a placement that was undone taught nothing.
    pub fn undone(&mut self, depth: usize) {
        let Some((_, pairs)) = self.last.take_if(|l| depth < l.0) else {
            return;
        };
        for (app, beside) in pairs {
            let habit = (self.habits.iter_mut()).find(|h| h.app == app && h.beside == beside);
            if let Some(h) = habit {
                h.sides.pop();
            }
        }
        self.habits.retain(|h| !h.sides.is_empty());
        self.save();
    }

    /// The side a habit points to, if it is firm enough, and how firm.
    fn firm(&self, h: &Habit) -> Option<(Side, u32, u32)> {
        let of = h.sides.len() as u32;
        let count = |s: &(Side, &str, char)| h.sides.matches(s.2).count() as u32;
        let best = SIDES.iter().max_by_key(|s| count(s))?;
        let hits = count(best);
        (of >= self.need.0 && hits * 100 >= self.need.1 * of).then_some((best.0, hits, of))
    }

    /// A new window: is there a place for it?
    pub fn consider(&mut self, scene: &Scene, window: Handle) {
        self.offer = None;
        let (Some(app), Some(at)) = (self.apps.get(&window), scene.place(window)) else {
            return;
        };
        if !self.on {
            return;
        }
        let muted = |other: &str| self.muted.iter().any(|m| m.0 == *app && m.1 == other);
        // Rules first, then the firmest habit.
        let mut ideas: Vec<(&str, Side, u32, u32)> = (self.rules.iter())
            .filter(|r| r.app == *app)
            .map(|r| (r.beside.as_str(), r.side, 0, 0))
            .collect();
        let mut habits: Vec<_> = (self.habits.iter())
            .filter(|h| h.app == *app)
            .filter_map(|h| {
                self.firm(h)
                    .map(|(s, hits, of)| (h.beside.as_str(), s, hits, of))
            })
            .collect();
        habits.sort_by(|a, b| (b.2 * a.3).cmp(&(a.2 * b.3)).then(b.3.cmp(&a.3)));
        ideas.extend(habits);
        for (beside, side_of, hits, of) in ideas {
            if muted(beside) {
                continue;
            }
            let there = (scene.places.iter()).filter(|p| {
                p.window != window && self.apps.get(&p.window).is_some_and(|a| a == beside)
            });
            let nearest = there
                .filter(|p| p.output == at.output && p.tags & at.tags != 0)
                .min_by_key(|p| {
                    let (x, y) = (i64::from(p.x - at.x), i64::from(p.y - at.y));
                    x * x + y * y
                });
            let Some(b) = nearest else { continue };
            if side(at, b) == Some(side_of) {
                return; // It is there already.
            }
            let (x, y) = match side_of {
                Side::Left => (b.x - GAP - at.width, b.y),
                Side::Right => (b.x + b.width + GAP, b.y),
                Side::Above => (b.x, b.y - GAP - at.height),
                Side::Below => (b.x, b.y + b.height + GAP),
            };
            let to = Place { x, y, ..*at };
            let others: Vec<_> = (scene.places.iter())
                .filter(|p| p.window != window)
                .map(|p| (*p, (i64::from(p.x), i64::from(p.y))))
                .collect();
            let Some((dx, dy)) = escape(&Body::of(vec![to]), &others, |_, _| false) else {
                continue;
            };
            let to = Place {
                x: to.x + dx as i32,
                y: to.y + dy as i32,
                ..to
            };
            // Pushed away from that side by what is there, it is not what the reason says.
            if side(&to, b) != Some(side_of) {
                continue;
            }
            self.offer = Some(Offer {
                window,
                neighbour: b.window,
                app: app.clone(),
                beside: beside.into(),
                side: side_of,
                hits,
                of,
                plan: Plan {
                    places: vec![to],
                    ..Plan::default()
                },
            });
            return;
        }
    }

    pub fn offer(&self) -> Option<&Offer> {
        self.offer.as_ref()
    }

    pub fn dismiss(&mut self) -> bool {
        self.offer.take().is_some()
    }

    fn need(&mut self, examples: &str, share: &str) -> Result<(), Refusal> {
        match (examples.parse(), share.parse()) {
            (Ok(n @ 1..=20), Ok(share @ 51..=100)) => {
                self.need = (n, share);
                Ok(())
            }
            _ => Err(Refusal::BadName),
        }
    }

    fn rule(&mut self, app: &str, beside: &str, side: &str) -> Result<(), Refusal> {
        let side = Side::named(side).ok_or(Refusal::BadName)?;
        if !valid(app) || !valid(beside) || app == beside {
            return Err(Refusal::BadName);
        }
        self.rules
            .retain(|r| (&*r.app, &*r.beside) != (app, beside));
        if self.rules.len() == PAIRS {
            return Err(Refusal::Full);
        }
        self.rules.push(Rule {
            app: app.into(),
            beside: beside.into(),
            side,
        });
        Ok(())
    }

    /// Every request that changes what is kept; `accept` is the caller's.
    pub fn command(&mut self, words: &[&str]) -> Option<Result<(), Refusal>> {
        let done = match *words {
            [state @ ("on" | "off")] => {
                self.on = state == "on";
                Ok(())
            }
            ["learn", state @ ("on" | "off")] => {
                self.learn = state == "on";
                Ok(())
            }
            ["need", n, share] => self.need(n, share),
            ["rule", app, beside, side] => self.rule(app, beside, side),
            ["unrule", app, beside] => {
                self.rules
                    .retain(|r| (&*r.app, &*r.beside) != (app, beside));
                Ok(())
            }
            ["mute"] => match self.offer.take() {
                Some(o) if self.muted.len() < PAIRS => {
                    self.muted.push((o.app, o.beside));
                    Ok(())
                }
                Some(_) => Err(Refusal::Full),
                None => Err(Refusal::Nothing),
            },
            ["unmute", app, beside] => {
                self.muted.retain(|m| (&*m.0, &*m.1) != (app, beside));
                Ok(())
            }
            ["forget"] => {
                self.habits.clear();
                self.last = None;
                Ok(())
            }
            ["forget", app] => {
                self.habits.retain(|h| h.app != app && h.beside != app);
                self.last = None;
                Ok(())
            }
            _ => return None,
        };
        self.offer = None;
        if done.is_ok() {
            self.save();
        }
        Some(done)
    }

    pub fn json(&self) -> String {
        let mut s = format!(
            "{{\"version\":1,\"on\":{},\"learn\":{},\"need\":[{},{}],\"rules\":[",
            self.on, self.learn, self.need.0, self.need.1
        );
        let comma = |i: usize| if i == 0 { "" } else { "," };
        for (i, r) in self.rules.iter().enumerate() {
            let (a, b, side) = (&r.app, &r.beside, r.side.name());
            let _ = write!(s, "{}[\"{a}\",\"{b}\",\"{side}\"]", comma(i));
        }
        s.push_str("],\"muted\":[");
        for (i, (a, b)) in self.muted.iter().enumerate() {
            let _ = write!(s, "{}[\"{a}\",\"{b}\"]", comma(i));
        }
        s.push_str("],\"habits\":[");
        for (i, h) in self.habits.iter().enumerate() {
            let (a, b) = (&h.app, &h.beside);
            let _ = write!(s, "{}[\"{a}\",\"{b}\",\"{}\"]", comma(i), h.sides);
        }
        s.push_str("],\"offer\":");
        match &self.offer {
            None => s.push_str("null"),
            Some(o) => {
                let _ = write!(
                    s,
                    "{{\"window\":{},\"app\":\"{}\",\"beside\":\"{}\",\"side\":\"{}\",\"hits\":{},\"of\":{}}}",
                    o.window,
                    o.app,
                    o.beside,
                    o.side.name(),
                    o.hits,
                    o.of
                );
            }
        }
        s.push_str("}\n");
        s
    }
}
