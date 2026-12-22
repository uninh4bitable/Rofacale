//! Gravity against its promises: rigid groups, anchors, no new overlap, the same answer every time.

use std::time::Instant;

use spatial::command::Spatial;
use spatial::gravity::{GAP, settle};
use spatial::scene::{Handle, Place, Scene};

fn at(window: Handle, x: i32, y: i32, width: i32, height: i32) -> Place {
    Place {
        window,
        output: 1,
        tags: 1,
        x,
        y,
        width,
        height,
    }
}

fn scene(places: Vec<Place>) -> Scene {
    Scene {
        places,
        ..Scene::default()
    }
}

fn apply(now: &Scene, plan: &[Place]) -> Scene {
    let mut s = now.clone();
    for p in plan {
        *s.places.iter_mut().find(|q| q.window == p.window).unwrap() = *p;
    }
    s
}

fn hit(a: &Place, b: &Place) -> bool {
    a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height
}

fn pair(s: &Scene, i: usize, j: usize) -> bool {
    hit(&s.places[i], &s.places[j])
}

fn windows(s: &mut Spatial, n: usize) -> Vec<Handle> {
    (0..n).map(|_| s.chronos.handles.add()).collect()
}

/// Row of `n` windows, 100 wide and `GAP` apart, and the first dragged onto the second.
fn row(w: &[Handle]) -> (Scene, Scene) {
    let step = 100 + GAP;
    let before = scene(
        w.iter()
            .enumerate()
            .map(|(i, &w)| at(w, i as i32 * step, 0, 100, 400))
            .collect(),
    );
    let mut now = before.clone();
    now.places[0].x = 60;
    (before, now)
}

#[test]
fn a_push_runs_down_the_row_by_the_least_step() {
    for n in [2, 10, 100] {
        let mut s = Spatial::default();
        let w = windows(&mut s, n);
        let (before, now) = row(&w);
        let plan = settle(Some(&before), &now, &s.nexus, &[], w[0]).unwrap();
        assert_eq!(plan.len(), n - 1);
        for (i, p) in plan.iter().enumerate() {
            assert_eq!((p.x, p.y), (before.places[i + 1].x + 60, 0));
        }
    }
}

#[test]
fn an_anchor_holds_and_bends_the_way() {
    let mut s = Spatial::default();
    let w = windows(&mut s, 3);
    let (before, now) = row(&w);
    // The second cannot go right any more, so it leaves up or down: the shortest is below or above.
    let plan = settle(Some(&before), &now, &s.nexus, &[w[2]], w[0]).unwrap();
    assert_eq!(plan.len(), 1);
    assert!(plan.iter().all(|p| p.window == w[1]));
    let end = apply(&now, &plan);
    assert!(!pair(&end, 0, 1) && !pair(&end, 1, 2) && !pair(&end, 0, 2));
    // Dropped on an anchor there is no answer.
    let mut now = before.clone();
    now.places[0].x = 60;
    assert_eq!(settle(Some(&before), &now, &s.nexus, &[w[1]], w[0]), None);
}

#[test]
fn a_group_moves_whole() {
    let mut s = Spatial::default();
    let w = windows(&mut s, 4);
    let (before, now) = row(&w);
    assert_eq!(
        s.nexus(&format!("link {} {}", w[1], w[3]), &before).1,
        "ok\n"
    );
    let plan = settle(Some(&before), &now, &s.nexus, &[], w[0]).unwrap();
    let end = apply(&now, &plan);
    let apart = |s: &Scene| (s.places[3].x - s.places[1].x, s.places[3].y - s.places[1].y);
    assert_eq!(apart(&before), apart(&end));
    assert!(plan.iter().any(|p| p.window == w[1]) && plan.iter().any(|p| p.window == w[3]));
}

#[test]
fn old_overlaps_stay_and_other_canvases_are_left_alone() {
    let mut s = Spatial::default();
    let w = windows(&mut s, 3);
    let before = scene(vec![
        at(w[0], 0, 0, 100, 100),
        at(w[1], 50, 50, 100, 100),
        Place {
            output: 2,
            ..at(w[2], 0, 0, 500, 500)
        },
    ]);
    let mut now = before.clone();
    now.places[0].x = 20;
    assert_eq!(
        settle(Some(&before), &now, &s.nexus, &[], w[0]),
        Some(vec![])
    );
    // A new window has no old overlaps.
    let first = Scene {
        places: before.places[1..].to_vec(),
        ..Scene::default()
    };
    let plan = settle(Some(&first), &before, &s.nexus, &[], w[0]).unwrap();
    assert_eq!(plan.len(), 1);
}

/// xorshift: the cases are the same on every run.
struct Dice(u64);
impl Dice {
    fn roll(&mut self, n: i32) -> i32 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 % n as u64) as i32
    }
}

#[test]
fn a_thousand_layouts_keep_every_promise() {
    let mut conflicts = 0;
    for seed in 1..=1000u64 {
        let mut d = Dice(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15));
        let mut s = Spatial::default();
        let n = 2 + d.roll(24) as usize;
        let w = windows(&mut s, n);
        let before = scene(
            w.iter()
                .map(|&w| {
                    let (x, y) = (d.roll(2400) - 1200, d.roll(1600) - 800);
                    at(w, x, y, 40 + d.roll(500), 40 + d.roll(400))
                })
                .collect(),
        );
        if n > 5 {
            let line = format!("link {} {}", w[2], w[4]);
            assert_eq!(s.nexus(&line, &before).1, "ok\n");
        }
        let anchors = if n > 8 { vec![w[7]] } else { vec![] };
        let mut now = before.clone();
        let step = (d.roll(1200) - 600, d.roll(800) - 400);
        now.places[0].x += step.0;
        now.places[0].y += step.1;
        let Some(plan) = settle(Some(&before), &now, &s.nexus, &anchors, w[0]) else {
            conflicts += 1;
            assert!(
                !anchors.is_empty(),
                "seed {seed}: nothing blocks, yet no way out"
            );
            continue;
        };
        assert_eq!(
            Some(&plan),
            settle(Some(&before), &now, &s.nexus, &anchors, w[0]).as_ref(),
        );
        let end = apply(&now, &plan);
        let moved = |i: usize| plan.iter().any(|p| p.window == w[i]);
        assert!(!moved(0) && !(n > 8 && moved(7)), "seed {seed}");
        for i in 0..n {
            for j in 0..i {
                // What did not overlap before does not overlap after, unless neither moved.
                let still = !moved(i) && !moved(j) && j != 0;
                let same = n > 5 && (i, j) == (4, 2);
                assert!(
                    pair(&before, i, j) || still || same || !pair(&end, i, j),
                    "seed {seed}: {i} and {j}"
                );
            }
        }
        if n > 5 {
            let apart = |s: &Scene| (s.places[4].x - s.places[2].x, s.places[4].y - s.places[2].y);
            assert_eq!(apart(&before), apart(&end), "seed {seed}");
        }
    }
    println!("{conflicts} of 1000 blocked by an anchor");
    assert!(conflicts < 200);
}

/// `cargo test --release -p spatial --test gravity -- --ignored --nocapture`
#[test]
#[ignore = "a measurement"]
fn cost() {
    for n in [2, 10, 100, 250] {
        let mut s = Spatial::default();
        let w = windows(&mut s, n);
        let (before, mut now) = row(&w);
        let mut t: Vec<u128> = (0..2000)
            .map(|i| {
                now.places[0].x = 20 + i % 90;
                now.places[0].y = i % 7;
                let start = Instant::now();
                let plan = settle(Some(&before), &now, &s.nexus, &[], w[0]);
                let t = start.elapsed().as_nanos();
                assert!(plan.is_some());
                t
            })
            .collect();
        t.sort_unstable();
        println!(
            "chain of {n:3}: median {:7.1} us, p99 {:7.1} us, worst {:7.1} us",
            t[1000] as f64 / 1e3,
            t[1980] as f64 / 1e3,
            t[1999] as f64 / 1e3
        );
    }
}
