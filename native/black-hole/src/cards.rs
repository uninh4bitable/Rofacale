//! Stored windows on their orbits around the eye, or the hole where there is none, to pick one from.
//!
//! They go around as Kepler has it, the inner ones faster; only slowly, and slower still under the
//! pointer, so that one can be hit.

use std::f64::consts::TAU;

/// How many share an orbit before there is a second one.
const CROWD: usize = 9;
/// The orbits, half axes in shares of the output's sides: a plane seen from a little above.
const ORBITS: [[f64; 2]; 3] = [[0.375, 0.355], [0.225, 0.20], [0.40, 0.375]];
/// Radians a second out there.
const SPEED: f64 = 0.10;
/// Seconds until one is out, or in again.
const RISE: f64 = 0.75;

#[derive(Clone, Debug)]
pub struct Card {
    pub key: u64,
    /// Pixels of the picture, and of the text below it.
    pub size: [f64; 2],
    pub label: [f64; 2],
    /// 0 to 1: how much it is the chosen one.
    pub chosen: f64,
    orbit: usize,
    angle: f64,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Shown {
    /// The middle, and the size of the picture.
    pub at: [f64; 2],
    pub size: [f64; 2],
    /// -1 behind the hole, 1 before it.
    pub depth: f64,
    /// 0 to 1: how much of it is there.
    pub there: f64,
}

#[derive(Clone, Debug, Default)]
pub struct Cards {
    pub all: Vec<Card>,
    pub open: bool,
    /// How far they are out of the hole.
    out: f64,
    /// 1 while they go around as they should, 0 while they wait.
    pace: f64,
    pub pick: Option<u64>,
    held: bool,
}

fn smooth(x: f64) -> f64 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

impl Cards {
    pub fn add(&mut self, key: u64, size: [f64; 2], label: [f64; 2]) {
        self.all.push(Card {
            key,
            size,
            label,
            chosen: 0.0,
            orbit: 0,
            angle: 0.0,
        });
        (self.open, self.pace) = (true, 1.0);
        // Spread evenly, with more of them on the outer orbit.
        let n = self.all.len();
        let outer = if n <= CROWD {
            n
        } else {
            n - (n * 3 / 8).min(CROWD)
        };
        for (i, card) in self.all.iter_mut().enumerate() {
            let (orbit, at, of) = if i < outer {
                (0, i, outer)
            } else {
                (1, i - outer, n - outer)
            };
            card.orbit = if n <= CROWD && orbit == 0 {
                0
            } else {
                [2, 1][orbit]
            };
            // The first one is in front.
            card.angle = TAU * (0.25 + at as f64 / of as f64);
        }
    }

    pub fn busy(&self) -> bool {
        self.open || self.out > 0.0
    }

    pub fn step(&mut self, dt: f64) {
        self.out = (self.out + if self.open { dt } else { -1.3 * dt } / RISE).clamp(0.0, 1.0);
        let pace = if self.held { 0.0 } else { 1.0 };
        self.pace += (pace - self.pace) * (1.0 - (-dt / 0.18).exp());
        for card in &mut self.all {
            card.angle = (card.angle + dt * self.pace * SPEED * [1.0, 2.1, 0.92][card.orbit]) % TAU;
            let to = f64::from(u8::from(self.pick == Some(card.key)));
            card.chosen += (to - card.chosen) * (1.0 - (-dt / 0.07).exp());
        }
        if !self.busy() {
            self.all.clear();
            self.pick = None;
        }
    }

    /// Where a card is on an output of `size`, on its way around `heart`, out of a hole at `hole`.
    pub fn shown(&self, card: &Card, size: [f64; 2], heart: [f64; 2], hole: [f64; 2]) -> Shown {
        let out = smooth(self.out);
        let depth = card.angle.sin();
        // It spirals out of the hole.
        let angle = card.angle - 2.2 * (1.0 - out);
        let middle = [0, 1].map(|k| hole[k] + (heart[k] - hole[k]) * out);
        let axes = [0, 1].map(|k| ORBITS[card.orbit][k] * size[k] * out);
        let crowd = (self.all.len() as f64 / 8.0).max(1.0).powf(0.33);
        let grown = (1.0 + 0.16 * depth) * (1.0 + 0.32 * card.chosen) / crowd * out.powf(0.7);
        let shown = card.size.map(|v| v * grown);
        // All of it stays on the output, with its text.
        let room = [
            shown[0].max(card.label[0]) / 2.0 + 8.0,
            shown[1] / 2.0 + 8.0,
        ];
        let low = room[1] + card.label[1] + 10.0;
        Shown {
            at: [
                (middle[0] + axes[0] * angle.cos())
                    .min(size[0] - room[0])
                    .max(room[0]),
                (middle[1] + axes[1] * angle.sin())
                    .min(size[1] - low)
                    .max(room[1]),
            ],
            size: shown,
            depth,
            there: out,
        }
    }

    /// From the back to the front.
    pub fn order(&self) -> Vec<usize> {
        let mut order: Vec<usize> = (0..self.all.len()).collect();
        let rank = |i: &usize| self.all[*i].angle.sin() + 4.0 * self.all[*i].chosen;
        order.sort_by(|a, b| rank(a).total_cmp(&rank(b)));
        order
    }

    /// The card under a point.
    pub fn hit(
        &self,
        point: [f64; 2],
        size: [f64; 2],
        heart: [f64; 2],
        hole: [f64; 2],
    ) -> Option<u64> {
        self.order()
            .into_iter()
            .rev()
            .map(|i| &self.all[i])
            .find(|card| {
                let s = self.shown(card, size, heart, hole);
                (point[0] - s.at[0]).abs() <= s.size[0] / 2.0
                    && (point[1] - s.at[1]).abs() <= s.size[1] / 2.0 + 14.0
            })
            .map(|card| card.key)
    }

    /// The pointer or a key chose this one; `held` keeps all of them where they are.
    pub fn choose(&mut self, key: Option<u64>, held: bool) {
        self.pick = key.filter(|key| self.all.iter().any(|card| card.key == *key));
        self.held = held && self.pick.is_some();
    }

    /// The next one to the right (1) or left (-1) of the chosen one, as they stand around.
    pub fn next(&self, step: i32) -> Option<u64> {
        let mut order: Vec<&Card> = self.all.iter().collect();
        // Clockwise from the left, the outer orbit first.
        let turn = |card: &Card| (card.angle - TAU / 2.0).rem_euclid(TAU);
        order.sort_by(|a, b| {
            (a.orbit == 1)
                .cmp(&(b.orbit == 1))
                .then(turn(a).total_cmp(&turn(b)))
        });
        let n = order.len() as i32;
        let at = order.iter().position(|card| self.pick == Some(card.key));
        let to = match at {
            Some(at) => (at as i32 + step).rem_euclid(n.max(1)),
            None => {
                // The one in front.
                return self
                    .all
                    .iter()
                    .max_by(|a, b| a.angle.sin().total_cmp(&b.angle.sin()))
                    .map(|c| c.key);
            }
        };
        order.get(to as usize).map(|card| card.key)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const SIZE: [f64; 2] = [1920.0, 1080.0];
    const HOLE: [f64; 2] = [960.0, 540.0];

    fn circle(n: u64) -> Cards {
        let mut cards = Cards::default();
        for key in 1..=n {
            cards.add(key, [280.0, 175.0], [160.0, 18.0]);
        }
        for _ in 0..120 {
            cards.step(0.01);
        }
        cards
    }

    #[test]
    fn every_card_can_be_hit_and_is_on_the_output() {
        for n in [1, 5, 8, 24] {
            let cards = circle(n);
            for card in &cards.all {
                let s = cards.shown(card, SIZE, HOLE, HOLE);
                assert!(
                    (0..2)
                        .all(|k| s.at[k] - s.size[k] / 2.0 > 0.0
                            && s.at[k] + s.size[k] / 2.0 < SIZE[k]),
                    "{n} {s:?}"
                );
                // Somewhere on it, if another one covers its middle.
                let seen = (0..81).any(|i| {
                    let part = [i % 9, i / 9].map(|v| f64::from(v) / 9.0 - 0.45);
                    let point = [0, 1].map(|k| s.at[k] + part[k] * s.size[k]);
                    cards.hit(point, SIZE, HOLE, HOLE) == Some(card.key)
                });
                assert!(seen, "{n}: {}", card.key);
            }
        }
    }

    #[test]
    fn the_arrows_reach_all_of_them() {
        let mut cards = circle(14);
        let mut seen = std::collections::HashSet::new();
        for _ in 0..14 {
            cards.choose(cards.next(1), true);
            seen.insert(cards.pick);
        }
        assert_eq!(seen.len(), 14);
    }

    #[test]
    fn they_wait_for_the_pointer_and_fall_back_in() {
        let mut cards = circle(6);
        cards.choose(Some(3), true);
        (0..100).for_each(|_| cards.step(0.02));
        let still = cards.all[2].angle;
        cards.step(0.02);
        assert!((cards.all[2].angle - still).abs() < 1e-5);
        cards.open = false;
        (0..100).for_each(|_| cards.step(0.02));
        assert!(!cards.busy() && cards.all.is_empty());
    }
}
