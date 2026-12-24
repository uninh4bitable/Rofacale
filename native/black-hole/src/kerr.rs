//! The outline of a hole that spins (Bardeen 1973). It is not a circle: light that goes around with
//! the spin comes nearer before it is caught than light that goes against it, so the shadow is flat
//! on the side that comes towards us, and pushed over to the other.

use std::f64::consts::PI;

/// Its spin, as a share of the fastest there can be; and how far its axis leans away from the eye.
pub const SPIN: f64 = 0.96;
pub const TILT: f64 = 1.27;

/// Points of the edge in radii r_s: `[x, y]`, x towards the side that approaches.
fn edge(spin: f64, tilt: f64) -> Vec<[f64; 2]> {
    let a = spin;
    // The circular orbits of light, with the spin and against it, and all that wind between them.
    let orbit = |a: f64| 2.0 * (1.0 + (2.0 / 3.0 * a.acos()).cos());
    let (near, far) = (orbit(-a), orbit(a));
    const FINE: usize = 1500;
    (0..=FINE)
        .filter_map(|i| {
            let r = near + (far - near) * i as f64 / FINE as f64;
            let turn = -(r * r * (r - 3.0) + a * a * (r + 1.0)) / (a * (r - 1.0));
            let rest = r.powi(3) * (4.0 * a * a - r * (r - 3.0).powi(2)) / (a * (r - 1.0)).powi(2);
            let up = rest + (a * tilt.cos()).powi(2) - (turn / tilt.tan()).powi(2);
            // Lengths of M; r_s is two of them.
            (up >= 0.0).then(|| [turn / tilt.sin() / 2.0, up.sqrt() / 2.0])
        })
        .collect()
}

/// The radius of the shadow at an angle from the side that approaches, as a polynomial in the cosine of
/// that angle, lowest power first.
pub fn outline(spin: f64, tilt: f64) -> [f64; 4] {
    let mut points: Vec<[f64; 2]> = edge(spin, tilt)
        .iter()
        .map(|[x, y]| [y.atan2(*x), x.hypot(*y)])
        .collect();
    points.sort_by(|a, b| a[0].total_cmp(&b[0]));
    let radius = |angle: f64| {
        let i = points
            .partition_point(|p| p[0] < angle)
            .clamp(1, points.len() - 1);
        let ([a, from], [b, to]) = (points[i - 1], points[i]);
        from + (to - from) * ((angle - a) / (b - a).max(1e-9)).clamp(0.0, 1.0)
    };
    const PARTS: usize = 64;
    let part = |k: f64| {
        (0..PARTS)
            .map(|j| (j as f64 + 0.5) * PI / PARTS as f64)
            .map(|angle| radius(angle) * (k * angle).cos())
            .sum::<f64>()
            / PARTS as f64
            * if k > 0.0 { 2.0 } else { 1.0 }
    };
    let [c0, c1, c2, c3] = [0.0, 1.0, 2.0, 3.0].map(part);
    [c0 - c2, c1 - 3.0 * c3, 2.0 * c2, 4.0 * c3]
}

/// How each of the three rings stands, from the inside out: its axis, and a direction in its plane; right,
/// up, and towards us.
///
/// A hole that spins drags space along. That turns the plane of an orbit around its own axis (Lense and
/// Thirring 1918), with the third power faster further in, and tears a disc that does not lie in the plane of
/// its equator into rings that stand in planes of their own (Nixon and others 2012). Only the innermost one is
/// forced into that plane (Bardeen and Petterson 1975).
pub fn rings(seconds: f64, torn: f64) -> [[[f64; 3]; 2]; 3] {
    const LEANS: [f64; 3] = [0.05, 0.62, 1.02];
    const START: [f64; 3] = [0.0, 1.1, 3.9];
    const RATE: [f64; 3] = [0.9, 0.85, 0.30];
    let tilt = TILT + 0.03 * (seconds * 0.9).sin();
    let lean = 0.32 + 0.04 * (seconds * 0.7).cos();
    let spin = [tilt.sin() * lean.sin(), tilt.sin() * lean.cos(), tilt.cos()];
    // Two directions across it.
    let flat = spin[0].hypot(spin[2]);
    let one = [spin[2] / flat, 0.0, -spin[0] / flat];
    let two = [
        spin[1] * one[2],
        spin[2] * one[0] - spin[0] * one[2],
        -spin[1] * one[0],
    ];
    [0, 1, 2].map(|k| {
        let (sin, cos) = (START[k] + RATE[k] * seconds).sin_cos();
        let (off, on) = (LEANS[k] * torn).sin_cos();
        [
            [0, 1, 2].map(|i| spin[i] * on + (one[i] * cos + two[i] * sin) * off),
            [0, 1, 2].map(|i| two[i] * cos - one[i] * sin),
        ]
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::geodesic::CAUGHT;

    fn at(shape: [f64; 4], cos: f64) -> f64 {
        shape.iter().rev().fold(0.0, |sum, c| sum * cos + c)
    }

    #[test]
    fn hardly_spinning_it_is_the_circle_of_schwarzschild() {
        let shape = outline(0.001, 1.2);
        for cos in [-1.0, -0.3, 0.4, 1.0] {
            assert!((at(shape, cos) - CAUGHT).abs() < 0.01, "{}", at(shape, cos));
        }
    }

    #[test]
    fn spinning_it_has_the_known_width() {
        // From the side: 2 M and 7 M for the fastest hole (Bardeen).
        let edge = edge(0.9999, PI / 2.0);
        let (near, far) = (edge[0][0], edge[edge.len() - 1][0]);
        assert!(
            (near - 1.0).abs() < 0.03 && (far + 3.5).abs() < 0.01,
            "{near} {far}"
        );
    }

    #[test]
    fn the_polynomial_is_the_outline() {
        let shape = outline(SPIN, TILT);
        for [x, y] in edge(SPIN, TILT) {
            let r = x.hypot(y);
            assert!(
                (at(shape, x / r) / r - 1.0).abs() < 0.04,
                "{x} {y} {}",
                at(shape, x / r)
            );
        }
        assert!(at(shape, 1.0) < 0.75 * at(shape, -1.0));
    }

    #[test]
    fn the_rings_are_one_disc_until_it_tears() {
        let dot = |a: [f64; 3], b: [f64; 3]| (0..3).map(|i| a[i] * b[i]).sum::<f64>();
        for seconds in [0.0, 1.7, 40.0] {
            for torn in [0.0, 1.0] {
                let all = rings(seconds, torn);
                for [axis, arm] in all {
                    assert!((dot(axis, axis) - 1.0).abs() < 1e-9 && dot(axis, arm).abs() < 1e-9);
                }
                let apart = dot(all[0][0], all[2][0]);
                assert_eq!(apart > 0.999, torn == 0.0, "{apart}");
            }
        }
    }
}
