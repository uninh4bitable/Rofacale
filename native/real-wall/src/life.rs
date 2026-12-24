//! What the eye does: it looks at the pointer, feels it pass over its surface, and, where it may,
//! lives on by itself.
//!
//! Lengths are units of the eye's picture, angles are radians. Everything is integrated over time, so it
//! does not depend on the refresh rate, and everything comes to rest: without `breathing` an eye
//! that is left alone needs no frame and no clock.

use std::f64::consts::{FRAC_PI_2, PI};

use crate::eye::{BALL, CENTRE, depth};

/// Radians the eye turns for a pointer at the edge of the output, sideways and up or down.
pub const REACH: [f64; 2] = [0.46, 0.24];
/// Share of the way up or down that is lost at the sides, where the lids close.
const TIGHT: f64 = 0.4;
/// The muscle: how fast it pulls, and how much of the overshoot it swallows.
const PULL: f64 = 27.0;
const DAMP: f64 = 0.76;
/// Radians, and radians per second, below which it has arrived: a third of a character.
const REST: (f64, f64) = (0.0025, 0.03);
/// Share of a push on the canvas that moves the gaze, and seconds until it is back.
const CARRY: f64 = 0.55;
const RETURN: f64 = 0.15;

/// Seconds a lid takes to fall, stays down, and takes to rise.
const BLINK: [f64; 3] = [0.075, 0.035, 0.20];
/// Units per second at which the pointer hurts.
const HARSH: f64 = 700.0;
/// Seconds a scratch takes to heal.
const HEAL: f64 = 1.3;
/// Seconds without the pointer after which it stares ahead, at whoever is there.
const BORED: f64 = 6.0;

/// Where the counts of turns and beats start over: what depends on them has the same there as at 0.
pub const ROUND: f64 = 1024.0;

/// Steps of the light towards the pupil in a turn of the whirl.
const FALL: f64 = 40.0;

/// Milliseconds between two steps while only slow things go on: in anger, and at peace.
const PACE: (u32, u32) = (33, 66);

#[derive(Clone, Debug)]
pub struct Life {
    /// Where it looks: radians right and down.
    pub at: [f64; 2],
    /// Size of the pupil: 1 is the drawn one.
    pub hole: f64,
    /// 0 to 1: how far it has narrowed to a slit, and which way that points: at what it commands.
    pub slit: f64,
    pub toward: f64,
    /// How far each lid is on its way to the other; the upper one opens wider below 0.
    pub lids: [f64; 2],
    /// Turns of the whirl around the pupil.
    pub flow: f64,
    /// The heart: 0 between two beats, 1 at the height of one.
    pub pulse: f64,
    /// Beats so far.
    pub beat: f64,
    /// The pointer, how hard it presses into the surface, and how much the pupil reaches for it.
    pub touch: [f64; 2],
    pub press: f64,
    pub greed: f64,
    /// Ways of the pointer over the surface not yet scratched into it, and how much healed.
    pub strokes: Vec<[[f64; 2]; 2]>,
    pub healed: f64,

    /// The black hole it has made, while there is one.
    lure: Option<Lure>,
    aim: [f64; 2],
    /// Whether it has ever seen the pointer.
    awake: bool,
    speed: [f64; 2],
    carried: [f64; 2],
    /// Way of the pointer since the last step, and its speed.
    way: f64,
    haste: f64,
    rage: f64,
    /// Seconds until every scratch has healed.
    sore: f64,
    squint: f64,
    /// A blink: seconds since it began, how deep, and how slow.
    blink: Option<[f64; 3]>,
    /// Seconds since the last one, and until the next that nothing causes.
    rested: f64,
    next_blink: f64,
    /// A glance beside what it looks at, and seconds until the next.
    glance: [f64; 2],
    next_glance: f64,
    /// Seconds without the pointer, and how much of the pointer it still minds.
    alone: f64,
    mind: f64,
    chance: u32,
}

/// The black hole that it brings forth, throws and commands (docs/ABYSS.md): where that has to go, how far
/// it is born and thrown, 0 to 1, how hard it swallows, or below 0 gives back, and how far it is crushed.
#[derive(Clone, Copy, Debug)]
struct Lure {
    aim: [f64; 2],
    toward: f64,
    away: f64,
    pull: f64,
    crush: f64,
}

/// The share of `away` for which it strains, before it lets go: as LABOUR of native/black-hole.
const LABOUR: f64 = 0.30;

impl Default for Life {
    fn default() -> Life {
        Life {
            at: [0.0; 2],
            hole: 1.0,
            slit: 0.0,
            toward: 0.0,
            lids: [0.0; 2],
            flow: 0.0,
            pulse: 0.0,
            beat: 0.0,
            touch: [-1000.0; 2],
            press: 0.0,
            greed: 0.0,
            strokes: Vec::new(),
            healed: 0.0,
            lure: None,
            aim: [0.0; 2],
            awake: false,
            speed: [0.0; 2],
            carried: [0.0; 2],
            way: 0.0,
            haste: 0.0,
            rage: 0.0,
            sore: 0.0,
            squint: 0.0,
            blink: None,
            rested: 9.0,
            next_blink: 3.0,
            glance: [0.0; 2],
            next_glance: 1.0,
            alone: 0.0,
            mind: 1.0,
            chance: 0x5eed_1e55,
        }
    }
}

fn smooth(from: f64, to: f64, x: f64) -> f64 {
    let t = ((x - from) / (to - from)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// Eases a value to another, `over` seconds to do most of the way; what is left in the end is
/// too little to see.
fn ease(value: &mut f64, to: f64, over: f64, dt: f64) {
    *value += (to - *value) * (1.0 - (-dt / over).exp());
    if (to - *value).abs() < 0.02 {
        *value = to;
    }
}

impl Life {
    /// The pointer is `out` half outputs from the middle, and here in the picture. Beyond the edge
    /// the eye goes no farther. True the first time, when there is nowhere to come from.
    pub fn look(&mut self, out: [f64; 2], here: [f64; 2]) -> bool {
        if !out.iter().chain(&here).all(|v| v.is_finite()) {
            return false;
        }
        let first = !std::mem::replace(&mut self.awake, true);
        self.aim = [0, 1].map(|k| out[k].clamp(-1.0, 1.0) * REACH[k]);
        let way = (here[0] - self.touch[0]).hypot(here[1] - self.touch[1]);
        if way > 0.0 && !first {
            self.way += way;
            self.alone = 0.0;
            if depth(here).max(depth(self.touch)) > 0.0 && self.strokes.len() < 64 {
                self.strokes.push([self.touch, here]);
            }
        }
        self.touch = here;
        first
    }

    /// It has a black hole out there, until `away` is 0: `toward` is where that lies from the pupil, an angle. The
    /// eye points and the hole follows; when it is over the light of its end makes the eye blink.
    pub fn feel(&mut self, out: [f64; 2], toward: f64, away: f64, pull: f64, crush: f64) {
        if !out
            .iter()
            .chain([&toward, &away, &pull, &crush])
            .all(|v| v.is_finite())
        {
            return;
        }
        if away > 0.0 {
            if self.lure.is_none() {
                self.toward = toward;
            }
            self.lure = Some(Lure {
                aim: [0, 1].map(|k| out[k].clamp(-1.0, 1.0) * REACH[k]),
                toward,
                away: away.min(1.0),
                pull: pull.clamp(-1.0, 1.0),
                crush: crush.clamp(0.0, 1.0),
            });
        } else if self.lure.take().is_some() {
            self.blink = None;
            self.start_blink(1.0, 1.25);
        }
    }

    /// Something calls, or is too much: the lids twitch.
    pub fn wink(&mut self, deep: f64) {
        self.start_blink(deep.clamp(0.0, 1.0), 0.7);
        self.squint = self.squint.max(0.6 * deep);
    }

    /// How much of its mind is with the hole out there, and how hard that works. It looks there first.
    fn lured(&self) -> (f64, f64) {
        self.lure
            .map_or((0.0, 0.0), |lure| (smooth(0.0, 0.12, lure.away), lure.pull))
    }

    /// The three things it does with its body: it strains to bring the hole out, flies open as that tears
    /// off, and at the end closes on it. 0 to 1 each.
    fn labour(&self) -> [f64; 3] {
        self.lure.map_or([0.0; 3], |lure| {
            let off = smooth(LABOUR, LABOUR + 0.10, lure.away);
            [
                smooth(0.0, 0.14, lure.away) * (1.0 - off),
                off * (1.0 - smooth(0.55, 1.0, lure.away)),
                smooth(0.0, 0.5, lure.crush),
            ]
        })
    }

    fn target(&self) -> [f64; 2] {
        let lured = self.lured().0;
        let [x, y] = [0, 1].map(|k| {
            let own = self.aim[k] * self.mind + self.glance[k];
            let to = self
                .lure
                .map_or(own, |lure| own + (lure.aim[k] - own) * lured)
                + self.carried[k];
            to.clamp(-REACH[k], REACH[k])
        });
        [x, y * (1.0 - TIGHT * x.abs() / REACH[0])]
    }

    /// How much the pointer is on the ball, and how near to the pupil.
    fn felt(&self) -> [f64; 2] {
        let on = smooth(0.0, 12.0, depth(self.touch));
        let [a, b] = self.at;
        let pupil = [a.sin() * b.cos(), b.sin()];
        let far = [0, 1].map(|k| self.touch[k] - f64::from(CENTRE[k]) - f64::from(BALL) * pupil[k]);
        let here = 1.0 - self.lured().0;
        [on, here * on * smooth(92.0, 26.0, far[0].hypot(far[1]))]
    }

    /// Whether something goes on that every refresh should show.
    pub fn moving(&self) -> bool {
        let to = self.target();
        let [on, near] = self.felt();
        self.lure.is_some()
            || self.slit > 0.0
            || (to[0] - self.at[0]).hypot(to[1] - self.at[1]) > REST.0
            || self.speed[0].hypot(self.speed[1]) > REST.1
            || self.carried.iter().any(|v| v.abs() > REST.0)
            || self.blink.is_some()
            || self.press != on
            || self.greed != near
            || !self.strokes.is_empty()
    }

    /// Milliseconds until the next step that nothing but itself asks for, 0 for never.
    pub fn pace(&self, breathing: bool) -> u32 {
        // Breath alone moves the lids too slowly to hurry for.
        let off = (self.squint - self.scowl(breathing)).abs();
        if self.rage > 0.0 || self.sore > 0.0 || off > if breathing { 0.04 } else { 0.0 } {
            PACE.0
        } else if breathing {
            PACE.1
        } else {
            0
        }
    }

    /// How far the lids close in anger, or against the finger on the ball.
    fn scowl(&self, breathing: bool) -> f64 {
        let breath = if breathing {
            0.05 * (self.beat * 0.9).sin()
        } else {
            0.0
        };
        // It opens wide to swallow, and strains to give back.
        let (lured, pull) = self.lured();
        let [bears, throws, crushes] = self.labour();
        let strain = -0.45 * lured * pull + 0.80 * bears - 0.60 * throws + 0.75 * crushes;
        (0.18 * self.press + 0.85 * self.rage + breath + strain).min(1.0)
    }

    /// Steps that the light has fallen towards the pupil; between two of them nothing of it moves.
    pub fn fallen(&self) -> usize {
        (self.flow * FALL) as usize
    }

    /// The first look: it is there already.
    pub fn arrive(&mut self) {
        self.at = self.target();
        self.speed = [0.0; 2];
        let [on, near] = self.felt();
        (self.press, self.greed) = (on, near);
        self.squint = self.scowl(false);
        self.settle_lids();
        self.hole = self.wide(false);
    }

    fn random(&mut self, from: f64, to: f64) -> f64 {
        self.chance ^= self.chance << 13;
        self.chance ^= self.chance >> 17;
        self.chance ^= self.chance << 5;
        from + (to - from) * f64::from(self.chance >> 8) / 16_777_216.0
    }

    fn start_blink(&mut self, deep: f64, slow: f64) {
        if self.blink.is_none() {
            self.blink = Some([0.0, deep, slow]);
            self.rested = 0.0;
        }
    }

    /// How closed the blink leaves the lids.
    fn shut(&self) -> f64 {
        let Some([age, deep, slow]) = self.blink else {
            return 0.0;
        };
        let [fall, stay, rise] = BLINK.map(|part| part * slow);
        deep * smooth(0.0, fall, age) * (1.0 - smooth(fall + stay, fall + stay + rise, age))
    }

    fn settle_lids(&mut self) {
        // The upper lid rides on the ball: it goes down with the gaze and up with it.
        let look = self.at[1] / REACH[1];
        let shut = self.shut();
        let upper = 0.24 * look.max(0.0) + 0.09 * look.min(0.0) + 0.30 * self.squint;
        let lower = -0.06 * look.max(0.0) - 0.05 * look.min(0.0) + 0.27 * self.squint;
        // Closed they meet at the lower one.
        self.lids = [upper + (1.0 - upper) * shut, lower + (0.12 - lower) * shut];
    }

    fn wide(&self, breathing: bool) -> f64 {
        let away = (self.at[0] / REACH[0])
            .hypot(0.6 * self.at[1] / REACH[1])
            .min(1.0);
        let stare = if breathing {
            0.28 * (1.0 - self.mind)
        } else {
            0.0
        };
        0.92 + 0.14 * away + 0.85 * self.greed + 0.25 * self.rage + stare - 0.35 * self.shut()
    }

    /// Advances by `dt` seconds, in which the canvas turned things by `turn` radians. Returns how
    /// much there is to see of it, in radians of the ball's surface.
    pub fn step(&mut self, dt: f64, turn: [f64; 2], breathing: bool) -> f64 {
        let fallen = self.fallen();
        let was = (self.at, self.hole, self.lids, self.pulse, self.press);
        if breathing {
            self.live(dt);
        } else {
            (self.mind, self.glance) = (1.0, [0.0; 2]);
        }

        // The muscles: a spring that is let go a little early, solved for any length of step.
        let back = (-dt / RETURN).exp();
        for (carried, turn) in self.carried.iter_mut().zip(turn) {
            *carried = (*carried + CARRY * turn) * back;
        }
        let to = self.target();
        let (soft, swing) = (DAMP * PULL, PULL * (1.0 - DAMP * DAMP).sqrt());
        let (fade, (sin, cos)) = ((-soft * dt).exp(), (swing * dt).sin_cos());
        for k in 0..2 {
            let (off, speed) = (self.at[k] - to[k], self.speed[k]);
            let side = (speed + soft * off) / swing;
            self.at[k] = to[k] + fade * (off * cos + side * sin);
            self.speed[k] = fade * (speed * cos - (soft * side + swing * off) * sin);
        }

        // The skin of the ball feels the pointer.
        let way = std::mem::take(&mut self.way);
        ease(&mut self.haste, way / dt.max(1e-4), 0.05, dt);
        let [on, near] = self.felt();
        if on > 0.3 && self.press < 0.3 && self.haste > HARSH && self.rested > 0.9 {
            // Something flies into it.
            self.start_blink(0.62 + 0.38 * smooth(1.0, 4.0, self.haste / HARSH), 0.8);
        }
        let over = if on > self.press { 0.05 } else { 0.14 };
        ease(&mut self.press, on, over, dt);
        ease(&mut self.greed, near, 0.11, dt);
        let pain = on * (self.haste / HARSH).min(2.0);
        let calm = (0.25 + 1.2 * self.rage) * if breathing { 0.35 } else { 1.0 };
        self.rage = (self.rage + (2.4 * pain - calm) * dt).clamp(0.0, 1.0);
        self.healed += dt / HEAL;
        self.sore = if self.strokes.is_empty() {
            (self.sore - dt).max(0.0)
        } else {
            HEAL
        };
        let scowl = self.scowl(breathing);
        let over = if scowl > self.squint { 0.09 } else { 0.35 };
        ease(&mut self.squint, scowl, over, dt);

        self.rested += dt;
        if let Some([age, _, slow]) = &mut self.blink {
            *age += dt;
            if *age >= BLINK.iter().sum::<f64>() * *slow {
                self.blink = None;
            }
        }

        // The heart, and what falls into the pupil.
        let alive = f64::from(u8::from(breathing));
        let (lured, pull) = self.lured();
        let [bears, throws, crushes] = self.labour();
        let work = lured * pull.abs().max(bears).max(crushes);
        self.beat = (self.beat + dt * (0.8 * alive + 1.4 * self.rage + 1.8 * work)) % ROUND;
        // What the hole takes and gives back the blood of the iris does too.
        let fall = alive * (0.13 + 0.45 * self.greed) + 0.5 * self.rage + 1.3 * lured * pull;
        self.flow = (self.flow + dt * fall).rem_euclid(ROUND);
        let beat = self.beat.fract();
        let thump = |at: f64| (-((beat - at) / 0.07).powi(2)).exp();
        self.pulse = (thump(0.14) + 0.55 * thump(0.40)) * (0.6 * alive + self.rage + work).min(1.0);

        if !self.moving() {
            // What is left of a push first: it would stay in the gaze.
            (self.speed, self.carried) = ([0.0; 2], [0.0; 2]);
            self.at = self.target();
        }
        self.settle_lids();
        // To command is to narrow the pupil: to a slit, which points at what has to obey.
        let hold = 0.92 + 0.22 * pull.max(0.0) + 0.16 * work * self.pulse;
        let will = hold * (1.0 - 0.50 * bears) * (1.0 + 0.55 * throws) * (1.0 - 0.45 * crushes);
        let soon = 1.0 - (-dt / 0.055).exp();
        let slit = lured * (1.0 - bears) * (1.0 - throws) * (0.62 + 0.30 * pull.abs());
        self.slit += (slit - self.slit) * soon;
        if let Some(lure) = &self.lure {
            // A slit has no front: never more than a quarter turn.
            let turn = (lure.toward - self.toward + FRAC_PI_2).rem_euclid(PI) - FRAC_PI_2;
            self.toward += turn * soon;
        }
        let over = if lured > 0.0 { 0.045 } else { 0.09 };
        let wide = self.wide(breathing);
        let wide = wide + (will - wide) * lured;
        self.hole += (wide - self.hole) * (1.0 - (-dt / over).exp());
        if self.lure.is_none() && self.slit < 0.01 {
            self.slit = 0.0;
        }
        if !self.moving() && self.pace(breathing) == 0 {
            (self.hole, self.pulse) = (self.wide(false), 0.0);
        }

        let lids = (self.lids[0] - was.2[0]).abs() + (self.lids[1] - was.2[1]).abs();
        (self.at[0] - was.0[0]).hypot(self.at[1] - was.0[1])
            + 0.15 * (self.hole - was.1).abs()
            + 0.7 * lids
            + f64::from(u8::from(self.fallen() != fallen))
            + 0.05 * (self.pulse - was.3).abs()
            + 0.1 * (self.press - was.4).abs()
            + self.press * way / f64::from(BALL)
            + if self.sore > 0.0 { 0.05 * dt } else { 0.0 }
    }

    /// What nothing causes: blinks, glances, and boredom.
    fn live(&mut self, dt: f64) {
        self.alone += dt;
        let bored = self.alone > BORED;
        ease(
            &mut self.mind,
            if bored { 0.0 } else { 1.0 },
            if bored { 0.5 } else { 0.06 },
            dt,
        );
        self.next_blink -= dt;
        if self.next_blink < 0.0 {
            // Seldom, and now and then so slowly that it seems meant.
            let slow = if self.random(0.0, 1.0) < 0.3 {
                2.6
            } else {
                1.0
            };
            self.start_blink(1.0, slow);
            self.next_blink = self.random(4.0, 11.0);
        }
        self.next_glance -= dt;
        if self.next_glance < 0.0 {
            let far = if self.random(0.0, 1.0) < 0.15 {
                0.12
            } else {
                0.022
            };
            self.glance = [self.random(-far, far), self.random(-0.5 * far, 0.5 * far)];
            if far < 0.1 && self.speed == [0.0; 2] {
                // So short a one takes an eye no time.
                self.at = self.target();
            }
            self.next_glance = self.random(0.35, 2.4);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const AWAY: [f64; 2] = [-500.0; 2];

    /// Steps until it rests, and the seconds that took.
    fn settle(life: &mut Life, period: f64) -> f64 {
        let mut time = 0.0;
        while life.moving() || life.pace(false) > 0 {
            life.step(period, [0.0; 2], false);
            life.strokes.clear();
            time += period;
            assert!(time < 4.0, "never rests");
        }
        time
    }

    #[test]
    fn it_follows_the_pointer_and_stops_on_it() {
        for period in [1.0 / 144.0, 1.0 / 60.0, 1.0 / 15.0] {
            let mut life = Life::default();
            assert!(!life.moving() && life.pace(false) == 0);
            life.look([0.0; 2], AWAY);
            life.arrive();
            life.look([-1.0, 0.5], AWAY);
            assert!(settle(&mut life, period) < 0.6);
            assert_eq!(life.at, [-REACH[0], 0.5 * REACH[1] * (1.0 - TIGHT)]);
            // At rest there is nothing to see and nothing to wait for.
            assert_eq!(life.step(period, [0.0; 2], false), 0.0);
        }
    }

    #[test]
    fn a_pixel_of_the_pointer_is_not_worth_a_frame() {
        let mut life = Life::default();
        life.look([0.0; 2], AWAY);
        life.arrive();
        life.look([1.0 / 960.0, 0.0], [AWAY[0] + 1.0, AWAY[1]]);
        assert!(!life.moving());
        life.look([12.0 / 960.0, 0.0], [AWAY[0] + 4.0, AWAY[1]]);
        assert!(life.moving());
    }

    #[test]
    fn a_push_carries_it_and_lets_it_come_back() {
        let mut life = Life::default();
        life.look([0.2, 0.0], AWAY);
        life.arrive();
        let home = life.at;
        let mut far = home[0];
        life.step(0.007, [0.4, 0.0], false);
        // Not a step more than it asks for: it is home when it says so.
        while life.moving() {
            life.step(0.007, [0.0; 2], false);
            far = far.max(life.at[0]);
        }
        assert!(far > home[0] + 0.05, "{far}");
        assert_eq!(life.at, home);
    }

    #[test]
    fn it_blinks_at_what_flies_into_it_and_calms_down() {
        let mut life = Life::default();
        life.look([-0.9, 0.0], [20.0, 172.0]);
        life.arrive();
        let mut shut = 0.0f64;
        for i in 1..=60 {
            let x = 20.0 + 220.0 * f64::from(i.min(12)) / 12.0;
            life.look([0.0; 2], [x, 172.0]);
            life.step(0.007, [0.0; 2], false);
            life.strokes.clear();
            shut = shut.max(life.lids[0]);
        }
        assert!(shut > 0.6 && life.rage > 0.1, "{shut} {}", life.rage);
        settle(&mut life, 0.007);
        assert_eq!(
            (life.rage, life.sore, life.blink.is_some()),
            (0.0, 0.0, false)
        );
        // The finger is still there: the pupil stays open for it.
        assert!(life.greed == 1.0 && life.hole > 1.5, "{}", life.hole);
    }

    #[test]
    fn it_bears_a_hole_and_commands_it_and_keeps_its_pupil() {
        let mut life = Life::default();
        life.look([0.7, 0.4], AWAY);
        life.arrive();
        let (home, whole) = (life.at, life.hole);
        let to = |life: &mut Life, steps: i32, away: [f64; 2], pull: f64, crush: f64| {
            for i in 1..=steps {
                let part = f64::from(i) / f64::from(steps);
                let away = away[0] + (away[1] - away[0]) * part;
                life.feel([-0.8, -0.2], 0.4, away, pull, crush * part);
                life.step(0.007, [0.0; 2], false);
                assert!(life.moving() && life.hole > 0.3, "{}", life.hole);
            }
        };
        // It strains, with a small pupil, and looks where the hole has to go before that is out.
        to(&mut life, 25, [0.0, LABOUR], 0.0, 0.0);
        let (strained, small) = (life.lids[0], life.hole);
        assert!(strained > 0.12 && small < 0.8 * whole, "{strained} {small}");
        assert!(life.at[0] < home[0]);
        // It flies open as it throws.
        to(&mut life, 16, [LABOUR, 0.6], 0.0, 0.0);
        assert!(life.lids[0] < strained && life.hole > 1.4 * small);
        // Then the pupil is a slit that points at the hole, and the blood goes the way of the windows.
        let flow = life.flow;
        to(&mut life, 80, [0.6, 1.0], 1.0, 0.0);
        assert!(life.slit > 0.8 && (life.toward - 0.4).abs() < 1e-6 && life.flow > flow);
        assert!((life.at[0] + 0.8 * REACH[0]).abs() < 0.03 && life.lids[0] < 0.0);
        let flow = life.flow;
        to(&mut life, 80, [1.0, 1.0], -1.0, 0.0);
        assert!(life.flow < flow && life.lids[0] > 0.0);
        // It closes on it, blinks at the light, and is as it was.
        to(&mut life, 60, [1.0, 1.0], 0.0, 1.0);
        life.feel([-0.8, -0.2], 0.4, 0.0, 0.0, 0.0);
        let mut shut = 0.0f64;
        for _ in 0..20 {
            life.step(0.007, [0.0; 2], false);
            shut = shut.max(life.lids[0]);
        }
        assert!(shut > 0.9, "{shut}");
        settle(&mut life, 0.007);
        assert_eq!((life.at, life.hole, life.slit), (home, whole, 0.0));
    }

    #[test]
    fn the_slit_never_turns_the_long_way() {
        let mut life = Life::default();
        life.arrive();
        life.feel([0.0; 2], 3.0, 1.0, 0.0, 0.0);
        for toward in [-3.0f64, 0.1, 1.5, -1.5] {
            let was = life.toward;
            for _ in 0..200 {
                life.feel([0.0; 2], toward, 1.0, 0.0, 0.0);
                life.step(0.007, [0.0; 2], false);
            }
            assert!((life.toward - was).abs() <= FRAC_PI_2 + 1e-9);
            // The same line.
            assert!((life.toward - toward).sin().abs() < 1e-3, "{toward}");
        }
    }

    #[test]
    fn a_slow_finger_does_not_anger_it() {
        let mut life = Life::default();
        life.look([-0.9, 0.0], [20.0, 172.0]);
        life.arrive();
        for i in 1..=300 {
            life.look([0.0; 2], [20.0 + f64::from(i) * 0.7, 172.0]);
            life.step(0.007, [0.0; 2], false);
            life.strokes.clear();
            assert!(life.blink.is_none());
        }
        assert!(life.rage < 0.15, "{}", life.rage);
    }

    #[test]
    fn left_alone_it_lives_on_only_where_it_may() {
        let mut life = Life::default();
        life.look([0.8, 0.3], AWAY);
        life.arrive();
        let aside = life.at[0];
        let mut blinks = 0;
        for _ in 0..450 {
            let before = life.blink.is_some();
            life.step(0.066, [0.0; 2], true);
            assert!(life.pace(true) > 0);
            blinks += u32::from(life.blink.is_some() && !before);
        }
        // It is bored by now, and stares ahead.
        assert!((2..10).contains(&blinks), "{blinks}");
        assert!(life.at[0].abs() < 0.13 && aside > 0.3, "{:?}", life.at);
        settle(&mut life, 0.007);
        assert_eq!(life.pace(false), 0);
    }
}
