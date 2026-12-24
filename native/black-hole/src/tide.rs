//! What a hole does to a window: a sheet of masses and springs that falls into it.
//!
//! Every knot feels the gravity of the hole, in the form of Paczynski and Wiita: Newton's, but for a
//! radius at which nothing holds out. The near side is pulled harder than the far one, so the sheet
//! is drawn out into a stream; what turns there takes it along. Its threads hold it together at
//! first, give way as they are stretched, and stay as long as they became. Nothing here knows how a
//! window that is swallowed should look.
//!
//! The way is computed once and kept as a list of pictures. Gravity does not know forward from
//! backward: a window that comes out goes the same way with the clock reversed, which is what a white
//! hole is, and so it is at rest where it arrives, exactly in its place.

/// Knots across and down, and moments kept.
pub const ACROSS: usize = 26;
pub const DOWN: usize = 18;
pub const MOMENTS: usize = 72;
/// With a rim, for a smooth curve through them.
pub const WIDE: usize = ACROSS + 2;
pub const HIGH: usize = DOWN + 2;

/// The pull of the hole, how much more of it there is in the end, and from when on.
const MASS: (f32, f32, f32) = (1.4, 20.0, 0.40);

/// How much what falls rubs, and from how near on.
const RUB: (f32, f32) = (60.0, 0.5);

/// The radius of the hole, as a share of the way, below which its turning reaches less far than that.
const TURNS: f32 = 0.0286;

const FINE: usize = 5;
const KNOTS: usize = ACROSS * DOWN;

pub struct Fall {
    /// How far every knot is from where it was, in pixels: moment, row, column, with the rim.
    pub flow: Vec<[f32; 2]>,
    /// The share of the sheet that is in the hole by then.
    pub eaten: Vec<f32>,
    /// The box the sheet is in by then, relative to the hole: left, top, right, bottom.
    pub reach: Vec<[f32; 4]>,
    /// The time from which on all of it is gone, 0 to 1.
    pub over: f64,
}

fn smooth(from: f32, to: f32, x: f32) -> f32 {
    let t = ((x - from) / (to - from)).clamp(0.0, 1.0);
    t * t * (3.0 - 2.0 * t)
}

/// A window of `size` pixels whose corner is at `from`, relative to a hole of radius `r_s` that turns
/// clockwise for `spin` 1 and the other way for -1.
pub fn fall(from: [f64; 2], size: [f64; 2], r_s: f64, spin: f64) -> Fall {
    // The farthest corner is one unit away, and the whole fall takes one unit of time.
    let far = [
        from[0].abs().max((from[0] + size[0]).abs()),
        from[1].abs().max((from[1] + size[1]).abs()),
    ];
    let unit = far[0].hypot(far[1]).max(1.0);
    let r_s = (r_s / unit) as f32;
    let spin = spin as f32;
    let gone = 2.2 * r_s;
    // The turning of space falls off with the cube of the distance, in radii of the hole. From far away nearly all
    // of the way is a straight fall: what was turned out there would miss the hole.
    let turns = (r_s / TURNS).min(1.0).powi(3);
    let home: Vec<[f32; 2]> = (0..KNOTS)
        .map(|i| {
            let part = [
                (i % ACROSS) as f64 / (ACROSS - 1) as f64,
                (i / ACROSS) as f64 / (DOWN - 1) as f64,
            ];
            [0, 1].map(|k| ((from[k] + size[k] * part[k]) / unit) as f32)
        })
        .collect();
    let step = [
        (size[0] / unit) as f32 / (ACROSS - 1) as f32,
        (size[1] / unit) as f32 / (DOWN - 1) as f32,
    ];
    // Along the threads, and across the meshes, where they hold less.
    let mut threads: Vec<(usize, usize, f32, f32)> = Vec::with_capacity(4 * KNOTS);
    for y in 0..DOWN {
        for x in 0..ACROSS {
            let i = y * ACROSS + x;
            for (dx, dy, hold) in [(1, 0, 1.0), (0, 1, 1.0), (1, 1, 0.4), (-1, 1, 0.4)] {
                let (x, y) = (x as i32 + dx, y + dy as usize);
                if (0..ACROSS as i32).contains(&x) && y < DOWN {
                    let long = (dx as f32 * step[0]).hypot(dy as f32 * step[1]);
                    threads.push((i, y * ACROSS + x as usize, long, hold));
                }
            }
        }
    }
    let mut at = home.clone();
    let mut speed = vec![[0.0f32; 2]; KNOTS];
    let mut force = vec![[0.0f32; 2]; KNOTS];
    let mut inside = vec![false; KNOTS];
    let mut out = Fall {
        flow: Vec::with_capacity(MOMENTS * WIDE * HIGH),
        eaten: Vec::with_capacity(MOMENTS),
        reach: Vec::with_capacity(MOMENTS),
        over: 1.0,
    };
    let dt = 1.0 / ((MOMENTS - 1) * FINE) as f32;
    for moment in 0..MOMENTS {
        keep(&mut out, &home, &at, &inside, unit as f32);
        if moment == MOMENTS - 1 {
            break;
        }
        for fine in 0..FINE {
            let t = ((moment * FINE + fine) as f32 + 0.5) * dt;
            // The hole takes hold slowly, and in the end of everything.
            let mass = MASS.0 * smooth(0.0, 0.42, t) * (1.0 + MASS.1 * smooth(MASS.2, 0.92, t));
            let stiff = 1500.0 * (1.0 - 0.985 * smooth(0.15, 0.62, t));
            for i in 0..KNOTS {
                let [x, y] = at[i];
                let far = x.hypot(y).max(1e-4);
                let pull = -mass / (far - r_s).max(0.02).powi(2) / far;
                // Space turns with the hole, the more the nearer.
                let drag =
                    -spin * pull * 0.55 * (0.16 * turns / (far * far + 0.05 * turns)).min(1.0);
                force[i] = [pull * x - drag * y, pull * y + drag * x];
            }
            for (a, b, long, hold) in &mut threads {
                let [ex, ey] = [0, 1].map(|k| at[*b][k] - at[*a][k]);
                let is = ex.hypot(ey).max(1e-5);
                // Drawn out by more than a little it does not go back.
                if is > *long * 1.12 {
                    *long += (is / 1.12 - *long) * (24.0 * dt).min(1.0);
                }
                let along = [0, 1].map(|k| speed[*b][k] - speed[*a][k]);
                let tug = stiff * *hold * (is - *long) / is
                    + 7.0 * *hold * (along[0] * ex + along[1] * ey) / (is * is);
                let tug = tug.clamp(-stiff, stiff);
                force[*a][0] += tug * ex;
                force[*a][1] += tug * ey;
                force[*b][0] -= tug * ex;
                force[*b][1] -= tug * ey;
            }
            for i in 0..KNOTS {
                // What turns would go around for ever, or fly off. In the disc it rubs against what is
                // there already, which takes the turning from it, and lets it fall.
                let [x, y] = at[i];
                let far = x.hypot(y).max(1e-4);
                let round = (x * speed[i][1] - y * speed[i][0]) / (far * far);
                let rub = RUB.0 * (RUB.1 / far).min(1.0).powi(2) * dt;
                let away = ((x * speed[i][0] + y * speed[i][1]) / (far * far)).max(0.0);
                for k in 0..2 {
                    if inside[i] {
                        // Nothing comes back from there.
                        speed[i][k] = -at[i][k] * 30.0;
                    } else {
                        let turning = [-y, x][k] * round;
                        speed[i][k] +=
                            force[i][k] * dt - (turning + 3.0 * away * at[i][k]) * rub.min(0.3);
                        speed[i][k] -= 0.25 * speed[i][k] * dt;
                    }
                }
                // Nothing is faster than what fell from far away, so nothing flies off for good.
                let fast = speed[i][0].hypot(speed[i][1]).max(1e-6);
                let most = if inside[i] {
                    30.0
                } else {
                    0.4 + (2.0 * mass / (far - r_s).max(0.02)).sqrt()
                };
                let slower = (most / fast).min(1.0);
                let go = speed[i].map(|v| v * slower * dt);
                speed[i] = speed[i].map(|v| v * slower);
                // A step may be longer than the hole is wide.
                let near = (-(x * go[0] + y * go[1]) / (go[0] * go[0] + go[1] * go[1]).max(1e-12))
                    .clamp(0.0, 1.0);
                inside[i] |= (x + go[0] * near).hypot(y + go[1] * near) < gone;
                at[i] = [x + go[0], y + go[1]];
            }
        }
    }
    let last = out
        .eaten
        .iter()
        .position(|share| *share >= 1.0)
        .unwrap_or(MOMENTS - 1);
    out.over = last as f64 / (MOMENTS - 1) as f64;
    out
}

/// Adds the moment as it is.
fn keep(out: &mut Fall, home: &[[f32; 2]], at: &[[f32; 2]], inside: &[bool], unit: f32) {
    let start = out.flow.len();
    out.flow.resize(start + WIDE * HIGH, [0.0; 2]);
    let flow = &mut out.flow[start..];
    let mut reach = [f32::MAX, f32::MAX, f32::MIN, f32::MIN];
    for i in 0..KNOTS {
        flow[(i / ACROSS + 1) * WIDE + i % ACROSS + 1] =
            [0, 1].map(|k| (at[i][k] - home[i][k]) * unit);
        for k in 0..2 {
            reach[k] = reach[k].min(at[i][k] * unit);
            reach[k + 2] = reach[k + 2].max(at[i][k] * unit);
        }
    }
    // The rim goes on as the sheet ends.
    let on = |a: [f32; 2], b: [f32; 2]| [2.0 * a[0] - b[0], 2.0 * a[1] - b[1]];
    for y in 1..=DOWN {
        let row = y * WIDE;
        flow[row] = on(flow[row + 1], flow[row + 2]);
        flow[row + WIDE - 1] = on(flow[row + WIDE - 2], flow[row + WIDE - 3]);
    }
    for x in 0..WIDE {
        flow[x] = on(flow[WIDE + x], flow[2 * WIDE + x]);
        let last = (HIGH - 1) * WIDE + x;
        flow[last] = on(flow[last - WIDE], flow[last - 2 * WIDE]);
    }
    out.eaten
        .push(inside.iter().filter(|gone| **gone).count() as f32 / KNOTS as f32);
    out.reach.push(reach);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn nothing_is_left_from_however_far() {
        for (size, r_s) in [
            ([220.0, 160.0], 25.8),
            ([703.0, 492.0], 25.8),
            ([1300.0, 900.0], 25.8),
        ] {
            for i in 0..9 {
                let gap = [
                    f64::from(i % 3) * (1759.0 - size[0]) / 2.0,
                    f64::from(i / 3) * (919.0 - size[1]) / 2.0,
                ];
                let from = [-size[0] - gap[0], -size[1] - gap[1]];
                let fall = fall(from, size, r_s, -1.0);
                assert!(fall.over < 0.9, "{size:?} from {from:?}: {}", fall.over);
            }
        }
    }

    /// Windows and where the hole is: beside a terminal, in a full screen, far from a small one.
    const CASES: [([f64; 2], [f64; 2]); 4] = [
        ([90.0, 40.0], [700.0, 490.0]),
        ([-700.0, -400.0], [1920.0, 1080.0]),
        ([900.0, 300.0], [240.0, 160.0]),
        ([-1100.0, -500.0], [900.0, 1000.0]),
    ];

    #[test]
    fn it_starts_as_the_window_and_ends_in_the_hole() {
        for (from, size) in CASES {
            let fall = fall(from, size, 26.0, 1.0);
            assert!(fall.flow[..WIDE * HIGH].iter().all(|d| *d == [0.0; 2]));
            assert_eq!(fall.eaten[0], 0.0);
            assert_eq!(fall.eaten[MOMENTS - 1], 1.0, "{from:?}");
            assert!((0.3..1.0).contains(&fall.over), "{}", fall.over);
            assert!(fall.eaten.windows(2).all(|w| w[0] <= w[1]));
            assert!(fall.flow.iter().flatten().all(|v| v.is_finite()));
            // It is still mostly there when a third of the time is over: one sees what goes.
            assert!(fall.eaten[MOMENTS / 3] < 0.5, "{from:?}");
        }
    }

    #[test]
    fn the_near_side_goes_first_and_it_is_drawn_out() {
        let fall = fall([150.0, -200.0], [700.0, 400.0], 26.0, 1.0);
        let moment = (0..MOMENTS).find(|m| fall.eaten[*m] > 0.12).unwrap();
        let row = &fall.flow[(moment * HIGH + HIGH / 2) * WIDE..][..WIDE];
        assert!(row[1][0] < 2.0 * row[ACROSS][0], "{row:?}");
    }
}
