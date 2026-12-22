//! Gravity: where the windows in the way of a dropped one have to go.
//!
//! Windows of a group are one rigid body. The dropped body stays. Every body in its way moves
//! once, by the shortest step that clears all bodies settled before it, and may in turn be in the
//! way of others. So the work is bounded, and the same windows always give the same answer.
//! Windows that already overlapped before the gesture may go on doing so.

use std::cmp::Ordering;
use std::fmt::Write;

use crate::chronos::{Plan, Refusal};
use crate::nexus::Nexus;
use crate::scene::{Handle, Handles, Place, Scene};

/// Between windows that had to make room, in canvas units.
pub const GAP: i32 = 12;
/// A canvas coordinate further out than this is not a place to put a window.
const EDGE: i64 = 1 << 28;

#[derive(Default)]
pub struct Gravity {
    pub on: bool,
    anchors: Vec<Handle>,
    /// What was asked last and its answer, which is shown until the window is dropped.
    last: Option<(Handle, Scene, Plan)>,
    /// Whether some window has no way out: then none moves.
    pub conflict: bool,
}

pub(crate) struct Body {
    /// The oldest member, to break ties.
    id: Handle,
    places: Vec<Place>,
    settled: bool,
    disturbed: bool,
    dx: i64,
    dy: i64,
}

impl Body {
    /// `places` is not empty.
    pub(crate) fn of(places: Vec<Place>) -> Self {
        Self {
            id: places[0].window,
            places,
            settled: false,
            disturbed: false,
            dx: 0,
            dy: 0,
        }
    }

    /// Twice the middle of what the body covers.
    fn middle(&self) -> (i64, i64) {
        let edge = |f: fn(&Place) -> i32, g: fn(&Place) -> i32| {
            let low = self.places.iter().map(f).min().unwrap_or(0);
            let high = self.places.iter().map(|p| f(p) + g(p)).max().unwrap_or(0);
            i64::from(low) + i64::from(high)
        };
        (edge(|p| p.x, |p| p.width), edge(|p| p.y, |p| p.height))
    }
}

/// How far a window may not be from another along one axis: strictly between the two.
fn forbidden(a: i32, a_size: i32, b: i64, b_size: i32) -> (i64, i64) {
    let (a, gap) = (i64::from(a), i64::from(GAP));
    (
        b - gap - i64::from(a_size) - a,
        b + i64::from(b_size) + gap - a,
    )
}

fn overlap(a: &Place, b: &Place, (bx, by): (i64, i64)) -> bool {
    let (ax, ay) = (i64::from(a.x), i64::from(a.y));
    ax < bx + i64::from(b.width)
        && bx < ax + i64::from(a.width)
        && ay < by + i64::from(b.height)
        && by < ay + i64::from(a.height)
}

fn same_canvas(a: &Place, b: &Place) -> bool {
    a.output == b.output && a.tags & b.tags != 0
}

/// The step of least size out of `spans`, each forbidden strictly inside; forward if both ways
/// are equal.
fn least(spans: &mut [(i64, i64)]) -> i64 {
    spans.sort_unstable();
    let (mut back, mut forward) = (0, 0);
    for &(low, high) in spans.iter() {
        if low < forward && forward < high {
            forward = high;
        }
    }
    spans.sort_unstable_by_key(|s| std::cmp::Reverse(s.1));
    for &(low, high) in spans.iter() {
        if low < back && back < high {
            back = low;
        }
    }
    if -back < forward { back } else { forward }
}

/// The shortest step of a body that clears every obstacle it is not `allowed` to cover. For a given
/// horizontal step the vertical one is exact, and the best horizontal step touches an edge.
pub(crate) fn escape(
    body: &Body,
    obstacles: &[(Place, (i64, i64))],
    allowed: impl Fn(Handle, Handle) -> bool,
) -> Option<(i64, i64)> {
    let mut pairs = Vec::new();
    for a in &body.places {
        for (b, at) in obstacles {
            if same_canvas(a, b) && !allowed(a.window, b.window) {
                pairs.push((
                    forbidden(a.x, a.width, at.0, b.width),
                    forbidden(a.y, a.height, at.1, b.height),
                ));
            }
        }
    }
    let mut steps: Vec<i64> = pairs.iter().flat_map(|(x, _)| [x.0, x.1]).collect();
    steps.push(0);
    steps.sort_unstable_by(|a, b| a.abs().cmp(&b.abs()).then(b.cmp(a)));
    steps.dedup();
    let mut best: Option<(i64, i64, i64)> = None;
    let mut spans = Vec::with_capacity(pairs.len());
    for dx in steps {
        if best.is_some_and(|(size, ..)| dx * dx >= size) {
            break;
        }
        spans.clear();
        spans.extend(
            pairs
                .iter()
                .filter(|(x, _)| x.0 < dx && dx < x.1)
                .map(|(_, y)| *y),
        );
        let dy = least(&mut spans);
        let size = dx * dx + dy * dy;
        if best.is_none_or(|(least, ..)| size < least) {
            best = Some((size, dx, dy));
        }
    }
    best.map(|(_, dx, dy)| (dx, dy)).filter(|(dx, dy)| {
        body.places
            .iter()
            .all(|p| (i64::from(p.x) + dx).abs() < EDGE && (i64::from(p.y) + dy).abs() < EDGE)
    })
}

/// Where the others have to go when `held` is where `now` has it. `None` if some window has no
/// way out. `before` is the layout from before the gesture.
pub fn settle(
    before: Option<&Scene>,
    now: &Scene,
    nexus: &Nexus,
    anchors: &[Handle],
    held: Handle,
) -> Option<Vec<Place>> {
    let mut bodies: Vec<Body> = Vec::new();
    let mut of: Vec<(u32, usize)> = Vec::new();
    for p in &now.places {
        let group = nexus.of(p.window).map(|g| g.id);
        let known = group.and_then(|id| of.iter().find(|g| g.0 == id));
        let index = known.map_or(bodies.len(), |g| g.1);
        if index == bodies.len() {
            of.extend(group.map(|id| (id, index)));
            bodies.push(Body::of(vec![*p]));
        } else {
            bodies[index].places.push(*p);
        }
        let body = &mut bodies[index];
        body.id = body.id.min(p.window);
        body.settled |= p.window == held || anchors.contains(&p.window);
    }
    let first = bodies
        .iter()
        .position(|b| b.places.iter().any(|p| p.window == held))?;
    let was: Vec<&Place> = before.map_or(Vec::new(), |s| {
        let mut places: Vec<&Place> = s.places.iter().collect();
        places.sort_unstable_by_key(|p| p.window);
        places
    });
    let allowed = |a: Handle, b: Handle| {
        let find = |w| {
            was.binary_search_by_key(&w, |p| p.window)
                .ok()
                .map(|i| was[i])
        };
        match (find(a), find(b)) {
            (Some(a), Some(b)) => {
                same_canvas(a, b) && overlap(a, b, (i64::from(b.x), i64::from(b.y)))
            }
            _ => false,
        }
    };
    let at = |p: &Place, dx: i64, dy: i64| (i64::from(p.x) + dx, i64::from(p.y) + dy);
    let hits = |a: &Place, b: &Place, b_at| {
        same_canvas(a, b) && overlap(a, b, b_at) && !allowed(a.window, b.window)
    };
    let center = bodies[first].middle();
    let mut obstacles: Vec<(Place, (i64, i64))> = Vec::new();
    for body in bodies.iter().filter(|b| b.settled) {
        obstacles.extend(body.places.iter().map(|p| (*p, at(p, 0, 0))));
    }
    let stuck = bodies.iter().enumerate().any(|(i, b)| {
        i != first
            && b.settled
            && b.places
                .iter()
                .any(|p| bodies[first].places.iter().any(|h| hits(p, h, at(h, 0, 0))))
    });
    if stuck {
        return None;
    }
    let mut last = first;
    loop {
        let (dx, dy) = (bodies[last].dx, bodies[last].dy);
        let moved = std::mem::take(&mut bodies[last].places);
        for body in bodies.iter_mut().filter(|b| !b.settled && !b.disturbed) {
            body.disturbed = body
                .places
                .iter()
                .any(|p| moved.iter().any(|m| hits(p, m, at(m, dx, dy))));
        }
        bodies[last].places = moved;
        // The nearest first, so that a push spreads outwards.
        let next = bodies
            .iter()
            .enumerate()
            .filter(|(_, b)| b.disturbed && !b.settled)
            .map(|(i, b)| {
                let (x, y) = b.middle();
                let (x, y) = (i128::from(x - center.0), i128::from(y - center.1));
                (x * x + y * y, b.id, i)
            })
            .min_by(|a, b| a.0.cmp(&b.0).then_with(|| Ord::cmp(&a.1, &b.1)));
        let Some((_, _, i)) = next else { break };
        let (dx, dy) = escape(&bodies[i], &obstacles, allowed)?;
        let body = &mut bodies[i];
        (body.dx, body.dy, body.settled) = (dx, dy, true);
        obstacles.extend(body.places.iter().map(|p| (*p, at(p, dx, dy))));
        last = i;
    }
    let mut plan: Vec<Place> = bodies
        .iter()
        .filter(|b| (b.dx, b.dy) != (0, 0))
        .flat_map(|b| {
            b.places.iter().map(|p| Place {
                x: p.x + b.dx as i32,
                y: p.y + b.dy as i32,
                ..*p
            })
        })
        .collect();
    plan.sort_unstable_by(|a, b| Ord::cmp(&a.window, &b.window).then(Ordering::Equal));
    Some(plan)
}

impl Gravity {
    /// Work out where the windows in the way of `held` go. The same question gives the plan that
    /// was shown; whatever changed since makes it a new one.
    pub fn ask(&mut self, before: Option<&Scene>, now: Scene, nexus: &Nexus, held: Handle) {
        if !self.on {
            return self.forget();
        }
        if let Some((window, scene, _)) = &self.last
            && *window == held
            && *scene == now
        {
            return;
        }
        let places = settle(before, &now, nexus, &self.anchors, held);
        self.conflict = places.is_none();
        self.last = Some((
            held,
            now,
            Plan {
                places: places.unwrap_or_default(),
                ..Plan::default()
            },
        ));
    }

    pub fn plan(&self) -> Option<&Plan> {
        self.last.as_ref().map(|l| &l.2)
    }

    pub fn forget(&mut self) {
        self.last = None;
        self.conflict = false;
    }

    /// An anchored window is never pushed, nor its group.
    pub fn anchor(&mut self, handles: &Handles, window: Handle, hold: bool) -> Result<(), Refusal> {
        if !handles.alive(window) {
            return Err(Refusal::BadWindow);
        }
        self.window_gone(window);
        if hold {
            self.anchors.push(window);
        }
        // The answer to the same question may be another one now.
        self.forget();
        Ok(())
    }

    pub fn window_gone(&mut self, window: Handle) {
        self.anchors.retain(|&w| w != window);
    }

    pub fn json(&self) -> String {
        let mut s = format!(
            "{{\"version\":1,\"on\":{},\"anchors\":{:?}",
            self.on, self.anchors
        );
        let _ = write!(s, ",\"conflict\":{},\"plan\":[", self.conflict);
        for (i, p) in self.plan().iter().flat_map(|p| &p.places).enumerate() {
            let comma = if i == 0 { "" } else { "," };
            let _ = write!(
                s,
                "{comma}{{\"id\":{},\"x\":{},\"y\":{}}}",
                p.window, p.x, p.y
            );
        }
        s.push_str("]}\n");
        s
    }
}
