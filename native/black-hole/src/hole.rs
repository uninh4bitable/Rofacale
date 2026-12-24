//! The life of a hole: borne by the eye at the rim of its iris, thrown, at work, and gone as light.
//!
//! It never stands where the pupil is, and leaves the eye as something else than that. The eye points and
//! the hole follows (`led`). Pixels of the output, y down, seconds.

use crate::cards::Cards;

use crate::geodesic::{CAUGHT, WIDEST};
use crate::tide::{self, Fall, MOMENTS};

/// Seconds from its birth at the rim of the iris to its place, to linger there with nothing left to
/// do, and to evaporate.
const THROW: f64 = 0.58;
const LINGER: f64 = 0.10;
const DEATH: f64 = 0.62;
/// The share of the throw for which the eye strains to bring it out, and after which it takes hold of the
/// windows.
pub const LABOUR: f64 = 0.30;
const GRASP: f64 = 0.80;
/// The share of its death after which it has no mass left, and only the light of it is seen.
const SPENT: f64 = 0.70;
/// Pixels that light reaches, as a share of the output's short side.
const FLASH: f64 = 0.16;
/// Seconds for a window to go in, and to come out.
const IN: f64 = 1.10;
const OUT: f64 = 0.95;
/// The radius of its shadow, as a share of the output's short side.
const SHADOW: f64 = 0.074;
/// How many of these it keeps away from the pointer.
const APART: f64 = 6.0;

/// The hole turns the other way round for nobody: the disc and the windows go with it.
pub const SPIN: f64 = -1.0;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u32)]
pub enum State {
    Unknown = 0,
    /// On its way.
    Falling = 1,
    /// Whole, and in its place: the window itself can take over.
    Landed = 2,
    /// Gone into the hole.
    Eaten = 3,
}

pub struct Sheet {
    pub key: u64,
    /// Where the window was when its way was computed, and where it is now.
    pub from: [f64; 4],
    pub now: [f64; 4],
    pub fall: Fall,
    /// 0 is the whole window, 1 is nothing.
    pub time: f64,
    out: bool,
    wait: f64,
}

impl Sheet {
    fn at(list: &[f32], time: f64) -> f64 {
        let t = time.clamp(0.0, 1.0) * (MOMENTS - 1) as f64;
        let (i, part) = (t as usize, t.fract());
        let next = (i + 1).min(MOMENTS - 1);
        f64::from(list[i]) * (1.0 - part) + f64::from(list[next]) * part
    }

    pub fn state(&self) -> State {
        match (self.out, self.time) {
            (true, t) if t <= 0.0 => State::Landed,
            (false, t) if t >= self.fall.over => State::Eaten,
            _ => State::Falling,
        }
    }

    /// How much of it still stands where the window is, and moves with it.
    pub fn stands(&self) -> f64 {
        let t = (self.time / (0.7 * self.fall.over)).clamp(0.0, 1.0);
        1.0 - t * t * (3.0 - 2.0 * t)
    }

    /// Its corner and size as they are drawn.
    pub fn place(&self) -> [f64; 4] {
        let stands = self.stands();
        [0, 1, 2, 3].map(|k| self.from[k] + (self.now[k] - self.from[k]) * stands)
    }

    /// The box of what is drawn of it.
    fn reach(&self, hole: [f64; 2]) -> [f64; 4] {
        let t = self.time.clamp(0.0, 1.0) * (MOMENTS - 1) as f64;
        let (a, b) = (
            &self.fall.reach[t.floor() as usize],
            &self.fall.reach[t.ceil() as usize],
        );
        let place = self.place();
        let moved = [place[0] - self.from[0], place[1] - self.from[1]];
        let grown = [
            (place[2] - self.from[2]).max(0.0),
            (place[3] - self.from[3]).max(0.0),
        ];
        [
            hole[0] + f64::from(a[0].min(b[0])) + moved[0].min(0.0),
            hole[1] + f64::from(a[1].min(b[1])) + moved[1].min(0.0),
            hole[0] + f64::from(a[2].max(b[2])) + moved[0].max(0.0) + grown[0],
            hole[1] + f64::from(a[3].max(b[3])) + moved[1].max(0.0) + grown[1],
        ]
    }
}

/// How the hole looks at a moment.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Look {
    pub at: [f64; 2],
    /// Pixels of its radius r_s. The shadow is 2.6 times as large.
    pub size: f64,
    /// 0 to 1: how far it bends light, and how far out its disc reaches.
    pub depth: f64,
    pub disc: f64,
    /// How much falls into the disc and makes it shine; 1 is a quiet one.
    pub glow: f64,
    /// 0 to 1: how far its disc is torn into rings, and how bright it goes out.
    pub torn: f64,
    pub flash: f64,
    /// 0 to 1: the jets along its axis, while it gives something back.
    pub jet: f64,
    /// Where the wave of a heartbeat is on its way in, 0 to 1.
    pub beat: f64,
    /// Radii that are drawn around it.
    pub wide: f64,
}

/// What the eye gets to know.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
#[repr(C)]
pub struct Felt {
    /// Where the eye points: there first, and the hole follows.
    pub x: f64,
    pub y: f64,
    /// 0 to 1: how far it is born and thrown.
    pub away: f64,
    /// How hard it works: above 0 it swallows, below it gives back.
    pub pull: f64,
    /// 0 to 1: how far the eye has crushed it.
    pub crush: f64,
}

pub struct Hole {
    pub size: [f64; 2],
    pub place: [f64; 2],
    /// The middle and the radius of the iris that brings it forth.
    pub home: Option<[f64; 3]>,
    pub sheets: Vec<Sheet>,
    pub cards: Cards,
    pub clock: f64,
    way: f64,
    closing: bool,
    /// How much of its death is over.
    dead: f64,
    idle: f64,
    beat: f64,
    mass: f64,
    flare: f64,
    pull: f64,
}

fn smooth(from: f64, to: f64, x: f64) -> f64 {
    let t = ((x - from) / (to - from)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

impl Hole {
    pub fn new(size: [f64; 2], place: [f64; 2], home: Option<[f64; 3]>) -> Hole {
        Hole {
            size,
            place,
            home,
            sheets: Vec::new(),
            cards: Cards::default(),
            clock: 0.0,
            way: 0.0,
            closing: false,
            dead: 0.0,
            idle: 0.0,
            beat: 0.0,
            mass: 1.0,
            flare: 0.0,
            pull: 0.0,
        }
    }

    /// The radius r_s of a hole at work.
    fn radius(&self) -> f64 {
        SHADOW * self.size[0].min(self.size[1]) / CAUGHT
    }

    /// Where a hole opens: across the output from the pointer, or from the middle of the windows where there is
    /// none, and always whole. In front of the iris that looks at it, it would be taken for the pupil: then it goes on
    /// outwards, never to the side of the pointer, and clear of the windows if that can be.
    pub fn choose(
        size: [f64; 2],
        windows: Option<[f64; 4]>,
        pointer: Option<[f64; 2]>,
        home: Option<[f64; 3]>,
    ) -> [f64; 2] {
        let shadow = SHADOW * size[0].min(size[1]);
        let room = 2.4 * shadow;
        let inside = |at: [f64; 2]| [0, 1].map(|k| at[k].clamp(room, (size[k] - room).max(room)));
        let far = |a: [f64; 2], b: [f64; 2]| (a[0] - b[0]).hypot(a[1] - b[1]);
        let middle = size.map(|v| v / 2.0);
        let Some(windows) = windows else {
            // For the cards: they go around it, or around an eye. Then it is in the corner across from the
            // pointer, out of their way.
            let [x, y] = pointer.unwrap_or([0.0, size[1]]);
            return match home {
                Some(_) => inside([
                    if x > middle[0] { 0.0 } else { size[0] },
                    if y < middle[1] { size[1] } else { 0.0 },
                ]),
                None => middle,
            };
        };
        let [x, y, w, h] = windows;
        let from = pointer.unwrap_or([x + w / 2.0, y + h / 2.0]);
        let across = inside([0, 1].map(|k| size[k] - from[k]));
        // How much is missing until it is clear of the iris, and of the pointer.
        let short = |at: [f64; 2]| {
            let iris = home.map_or(0.0, |home| {
                home[2] + 1.5 * shadow - far(at, Hole::iris(size, home, at))
            });
            iris.max(APART * shadow - far(at, from)).max(0.0)
        };
        if short(across) <= 0.0 {
            return across;
        }
        let covers = |at: [f64; 2]| {
            let deep = |k: usize, from: f64, long: f64| {
                (at[k] - from).min(from + long - at[k]) + 1.6 * shadow
            };
            deep(0, x, w).min(deep(1, y, h)).clamp(0.0, 4.0 * shadow)
        };
        const GRID: [usize; 2] = [64, 36];
        let mut best = (f64::MAX, across);
        for i in 0..GRID[0] * GRID[1] {
            let part = [i % GRID[0], i / GRID[0]];
            let at = [0, 1].map(|k| {
                room + (size[k] - 2.0 * room).max(0.0) * part[k] as f64 / (GRID[k] - 1) as f64
            });
            let beyond: f64 = (0..2)
                .map(|k| (at[k] - middle[k]) * (middle[k] - from[k]))
                .sum();
            if beyond >= 0.0 {
                let price = far(at, across) + 8.0 * short(at) + 1.5 * covers(at);
                if price < best.0 {
                    best = (price, at);
                }
            }
        }
        best.1
    }

    /// Where the middle of the iris goes when the eye looks at a place: as `REACH`, `BALL` and `IRIS` of
    /// native/real-wall have it, and close enough.
    fn iris(size: [f64; 2], home: [f64; 3], at: [f64; 2]) -> [f64; 2] {
        const TURN: [f64; 2] = [0.46, 0.24];
        const BALL: f64 = 2.66;
        [0, 1].map(|k| {
            let look = (2.0 * at[k] / size[k] - 1.0).clamp(-1.0, 1.0);
            size[k] / 2.0 + BALL * home[2] * (TURN[k] * look).sin()
        })
    }

    /// What the cards go around: the eye, or the hole itself where there is none.
    pub fn heart(&self) -> [f64; 2] {
        match self.home {
            Some(_) => self.size.map(|v| v / 2.0),
            None => self.place,
        }
    }

    /// The small round on which the eye leads it, in pixels, `ahead` seconds from now.
    fn led(&self, ahead: f64) -> [f64; 2] {
        let turn = 2.3 * (self.clock + ahead);
        let far = 0.24 * SHADOW * self.size[0].min(self.size[1]) * (0.35 + 0.65 * self.pull.abs());
        [turn.cos() * far, 0.7 * (1.31 * turn).sin() * far]
    }

    pub fn look(&self) -> Look {
        let way = self.way.clamp(0.0, 1.0);
        // The heavier, the slower: a hole evaporates with the third root of the time that it has left.
        let mass = (1.0 - self.dead / SPENT).max(0.0).cbrt();
        let work = self.radius() * self.mass * mass;
        let led = self.led(0.0).map(|v| v * smooth(0.8, 1.0, way));
        let (at, grown) = match self.home {
            Some([x, y, r]) => {
                let to = [self.place[0] - x, self.place[1] - y];
                let far = to[0].hypot(to[1]).max(1.0);
                let [a, b] = to.map(|v| v / far);
                // It swells at the rim of the iris, trembling, until it tears off and flies in a bow.
                let gone = 1.0 - (1.0 - ((way - LABOUR) / (1.0 - LABOUR)).max(0.0)).powf(2.6);
                let along = r + (far - r) * gone;
                let bow = 0.30 * far * gone * (1.0 - gone);
                let shake = 0.035 * r * (way / LABOUR).min(1.0) * (1.0 - gone).powi(3);
                let aside = bow + shake * (self.clock * 95.0).sin();
                let at = [
                    x + a * along - b * aside + led[0],
                    y + b * along + a * aside + led[1],
                ];
                (
                    at,
                    0.34 * smooth(0.0, LABOUR, way) + 0.66 * smooth(LABOUR, 0.92, way),
                )
            }
            None => (
                [self.place[0] + led[0], self.place[1] + led[1]],
                smooth(0.0, 0.8, way),
            ),
        };
        // What is left of it at the end is as hot as it is small.
        let fading = smooth(0.0, SPENT, self.dead);
        let flash = smooth(0.93 * SPENT, SPENT, self.dead) * (1.0 - smooth(SPENT, 1.0, self.dead));
        let size = (work * grown).max(0.3);
        let light = FLASH * self.size[0].min(self.size[1]);
        Look {
            at,
            size,
            depth: smooth(0.0, 0.3, way),
            disc: smooth(0.12, 0.95, way),
            glow: 1.0 + 1.3 * self.flare + 2.5 * fading,
            torn: smooth(0.42, 1.0, way) * (1.0 - fading),
            flash,
            jet: smooth(0.85, 1.0, way) * (-1.6 * self.pull).clamp(0.0, 1.0) * mass,
            beat: self.beat,
            wide: WIDEST.max(if flash > 0.0 { light / size } else { 0.0 }),
        }
    }

    pub fn felt(&self) -> Felt {
        let led = self.led(0.35).map(|v| 9.0 * v * smooth(0.8, 1.0, self.way));
        Felt {
            x: self.place[0] + led[0],
            y: self.place[1] + led[1],
            away: self.way.clamp(0.0, 1.0),
            pull: self.pull,
            crush: self.dead,
        }
    }

    /// A window for it: `out` of the hole, `wait` seconds from now, or into it.
    pub fn add(&mut self, key: u64, window: [f64; 4], out: bool, wait: f64) {
        self.remove(key);
        let from = [window[0] - self.place[0], window[1] - self.place[1]];
        let fall = tide::fall(from, [window[2], window[3]], self.radius(), SPIN);
        self.sheets.push(Sheet {
            key,
            from: window,
            now: window,
            time: if out { fall.over } else { 0.0 },
            fall,
            out,
            wait,
        });
        (self.closing, self.idle) = (false, 0.0);
    }

    pub fn sheet(&self, key: u64) -> Option<&Sheet> {
        self.sheets.iter().find(|sheet| sheet.key == key)
    }

    pub fn state(&self, key: u64) -> State {
        self.sheet(key).map_or(State::Unknown, Sheet::state)
    }

    pub fn remove(&mut self, key: u64) {
        self.sheets.retain(|sheet| sheet.key != key);
    }

    /// The other way, from wherever it is.
    pub fn turn(&mut self, key: u64, out: bool) -> bool {
        let Some(sheet) = self.sheets.iter_mut().find(|sheet| sheet.key == key) else {
            return false;
        };
        (sheet.out, sheet.wait) = (out, 0.0);
        (self.closing, self.idle) = (false, 0.0);
        true
    }

    /// The window is there now.
    pub fn follow(&mut self, key: u64, window: [f64; 4]) {
        if let Some(sheet) = self.sheets.iter_mut().find(|sheet| sheet.key == key) {
            sheet.now = window;
        }
    }

    /// Advances by `dt`; false when it has evaporated.
    pub fn step(&mut self, dt: f64) -> bool {
        self.clock += dt;
        self.beat = (self.beat + dt * (1.1 + 0.9 * self.flare)).fract();
        let (mut eaten, mut rate) = (0.0, 0.0);
        let grasps = self.way >= GRASP;
        for sheet in &mut self.sheets {
            let before = Sheet::at(&sheet.fall.eaten, sheet.time);
            if grasps || (sheet.time > 0.0 && sheet.time < sheet.fall.over) {
                let late = (dt - sheet.wait).max(0.0);
                sheet.wait = (sheet.wait - dt).max(0.0);
                let on = if sheet.out { -late / OUT } else { late / IN };
                sheet.time = (sheet.time + on * sheet.fall.over).clamp(0.0, sheet.fall.over);
            }
            let after = Sheet::at(&sheet.fall.eaten, sheet.time);
            eaten += after;
            // What turns the sheet draws it too, before anything is in.
            let sway = if sheet.wait > 0.0 || !grasps {
                0.0
            } else {
                (6.0 * sheet.time).min(1.0) * 0.5
            };
            rate += if sheet.out { -1.0 } else { 1.0 }
                * ((after - before).abs() / dt.max(1e-4) * 0.35 + sway);
        }
        self.cards.step(dt);
        let busy = self.sheets.iter().any(|s| s.state() == State::Falling) || self.cards.busy();
        let toward = |value: &mut f64, to: f64, over: f64| {
            *value += (to - *value) * (1.0 - (-dt / over).exp())
        };
        toward(
            &mut self.mass,
            1.0 + 0.30 * eaten.tanh() + if self.cards.busy() { 0.25 } else { 0.0 },
            0.12,
        );
        toward(&mut self.flare, rate.abs().min(1.0), 0.09);
        toward(&mut self.pull, rate.clamp(-1.0, 1.0), 0.07);
        if self.closing && busy {
            self.closing = false;
        }
        if self.closing {
            self.dead += dt / DEATH;
            return self.dead < 1.0;
        }
        // Something new for it: it is fed before it is gone.
        self.dead = (self.dead - 4.0 * dt / DEATH).max(0.0);
        self.way = (self.way + dt / THROW).min(1.0);
        if self.way >= 1.0 && !busy {
            self.idle += dt;
            self.closing = self.idle > LINGER;
        } else {
            self.idle = 0.0;
        }
        true
    }

    /// The box of the hole itself, as far as it bends light.
    pub fn field(&self) -> [f64; 4] {
        let look = self.look();
        let far = look.wide * look.size + 1.0;
        [
            look.at[0] - far,
            look.at[1] - far,
            look.at[0] + far,
            look.at[1] + far,
        ]
    }

    /// The box around everything that is drawn.
    pub fn reach(&self) -> [f64; 4] {
        let mut all = self.field();
        let mut add = |other: [f64; 4]| {
            all = [
                all[0].min(other[0]),
                all[1].min(other[1]),
                all[2].max(other[2]),
                all[3].max(other[3]),
            ];
        };
        for sheet in &self.sheets {
            if sheet.time < sheet.fall.over {
                add(sheet.reach(self.place));
            }
        }
        if self.cards.busy() {
            for card in &self.cards.all {
                let s = self
                    .cards
                    .shown(card, self.size, self.heart(), self.look().at);
                let wide = s.size[0].max(card.label[0]) / 2.0 + 6.0;
                let high = s.size[1] / 2.0 + card.label[1] + 14.0;
                add([
                    s.at[0] - wide,
                    s.at[1] - high,
                    s.at[0] + wide,
                    s.at[1] + high,
                ]);
            }
        }
        [
            all[0].floor() - 2.0,
            all[1].floor() - 2.0,
            all[2].ceil() + 2.0,
            all[3].ceil() + 2.0,
        ]
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SIZE: [f64; 2] = [1920.0, 1080.0];
    const IRIS: Option<[f64; 3]> = Some([655.0, 474.0, 292.0]);
    const WINDOW: [f64; 4] = [608.0, 294.0, 703.0, 492.0];

    fn run(hole: &mut Hole, until: impl Fn(&Hole) -> bool) -> f64 {
        let mut time = 0.0;
        while !until(hole) {
            hole.step(1.0 / 144.0);
            time += 1.0 / 144.0;
            assert!(time < 6.0, "never");
        }
        time
    }

    #[test]
    fn it_is_born_at_the_rim_of_the_iris_and_ends_out_there() {
        let mut hole = Hole::new(SIZE, [1500.0, 300.0], IRIS);
        let rim = |hole: &Hole| {
            let [x, y] = hole.look().at;
            (x - 655.0).hypot(y - 474.0) / 292.0
        };
        assert!((rim(&hole) - 1.0).abs() < 1e-6 && hole.look().size < 1.0);
        hole.add(7, WINDOW, false, 0.0);
        run(&mut hole, |hole| hole.way >= LABOUR);
        let look = hole.look();
        assert!(
            (rim(&hole) - 1.0).abs() < 0.2 && look.size > 3.0,
            "{look:?}"
        );
        // The eye looks where it is to go before it is there.
        assert!((hole.felt().x - 1500.0).abs() < 1.0);
        let time = run(&mut hole, |hole| hole.state(7) == State::Eaten);
        assert!((1.0..1.6).contains(&time), "{time}");
        hole.remove(7);
        let (mut alive, mut size, mut light) = (true, f64::MAX, 0.0f64);
        for _ in 0..200 {
            alive = alive && hole.step(1.0 / 144.0);
            let look = hole.look();
            assert!((look.at[0] - 1500.0).hypot(look.at[1] - 300.0) < 40.0);
            (size, light) = (size.min(look.size), light.max(look.flash));
        }
        assert!(!alive && size < 0.5 && light > 0.9, "{size} {light}");
    }

    #[test]
    fn it_is_not_where_the_pupil_is() {
        let iris = [960.0, 540.0, 292.0];
        for window in [
            None,
            Some(WINDOW),
            Some([660.0, 340.0, 600.0, 400.0]),
            Some([100.0, 100.0, 600.0, 400.0]),
        ] {
            let at = Hole::choose(SIZE, window, None, Some(iris));
            let [x, y] = Hole::iris(SIZE, iris, at);
            let far = (x - at[0]).hypot(y - at[1]);
            assert!(far > 292.0 + 67.0, "{window:?} {at:?} {far}");
        }
    }

    /// Every place of the pointer, with a window around it.
    fn pointers() -> impl Iterator<Item = ([f64; 2], [f64; 4])> {
        (0..33 * 19).map(|i| {
            let at = [(i % 33) as f64 * 59.9, (i / 33) as f64 * 59.9];
            let corner = [
                (at[0] - 351.0).clamp(0.0, 1217.0),
                (at[1] - 246.0).clamp(0.0, 588.0),
            ];
            (at, [corner[0], corner[1], 703.0, 492.0])
        })
    }

    #[test]
    fn it_opens_across_from_the_pointer() {
        let iris = [960.0, 540.0, 292.0];
        let (mut exact, mut all) = (0, 0);
        for (from, window) in pointers() {
            for (windows, home) in [
                (Some(window), Some(iris)),
                (Some(window), None),
                (None, Some(iris)),
            ] {
                let at = Hole::choose(SIZE, windows, Some(from), home);
                let mirror = [1920.0 - from[0], 1080.0 - from[1]];
                let room = 2.4 * SHADOW * 1080.0;
                let held = [
                    mirror[0].clamp(room, 1920.0 - room),
                    mirror[1].clamp(room, 1080.0 - room),
                ];
                all += u32::from(windows.is_some());
                exact += u32::from(windows.is_some() && at == held);
                // On the other side, away from the pointer, whole, and not before the iris.
                let beyond =
                    (at[0] - 960.0) * (960.0 - from[0]) + (at[1] - 540.0) * (540.0 - from[1]);
                assert!(beyond >= 0.0, "{from:?} {at:?}");
                assert!(
                    (at[0] - from[0]).hypot(at[1] - from[1]) > 390.0,
                    "{from:?} {at:?}"
                );
                assert!(at[0] >= room - 1.0 && at[0] <= 1921.0 - room);
                assert!(at[1] >= room - 1.0 && at[1] <= 1081.0 - room);
                if home.is_some() {
                    let [x, y] = Hole::iris(SIZE, iris, at);
                    let far = (x - at[0]).hypot(y - at[1]);
                    assert!(far > 292.0 + 67.0, "{from:?} {at:?} {far}");
                }
            }
        }
        assert!(exact * 2 > all, "{exact} of {all}");
    }

    #[test]
    fn a_window_comes_back_to_where_it_belongs() {
        let mut hole = Hole::new(SIZE, [300.0, 300.0], IRIS);
        hole.add(7, WINDOW, true, 0.1);
        run(&mut hole, |hole| hole.sheet(7).unwrap().time < 0.3);
        // It was moved meanwhile, and called back, and sent again.
        hole.follow(7, [500.0, 200.0, 703.0, 492.0]);
        assert!(hole.turn(7, false));
        run(&mut hole, |hole| hole.sheet(7).unwrap().time > 0.5);
        hole.turn(7, true);
        run(&mut hole, |hole| hole.state(7) == State::Landed);
        assert_eq!(hole.sheet(7).unwrap().place(), [500.0, 200.0, 703.0, 492.0]);
        let reach = hole.reach();
        assert!(reach[0] <= 500.0 && reach[2] >= 1203.0);
    }

    #[test]
    fn its_place_is_whole_on_the_output() {
        for window in [
            WINDOW,
            [0.0, 0.0, 1920.0, 1080.0],
            [-300.0, 700.0, 640.0, 480.0],
            [1800.0, -50.0, 400.0, 300.0],
        ] {
            for home in [IRIS, None] {
                let [x, y] = Hole::choose(SIZE, Some(window), None, home);
                assert!(
                    (100.0..=1820.0).contains(&x) && (100.0..=980.0).contains(&y),
                    "{window:?} {x} {y}"
                );
            }
        }
    }

    #[test]
    fn a_second_window_keeps_it_open() {
        let mut hole = Hole::new(SIZE, [300.0, 300.0], None);
        hole.add(1, WINDOW, false, 0.0);
        run(&mut hole, |hole| hole.state(1) == State::Eaten);
        for _ in 0..40 {
            hole.step(1.0 / 144.0);
        }
        hole.add(2, WINDOW, false, 0.0);
        run(&mut hole, |hole| hole.state(2) == State::Eaten);
    }
}
