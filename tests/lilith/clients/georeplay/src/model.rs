// Geometry in logical pixels. The sandbox has one 1920x1080 output at (0,0).
pub type Point = (f64, f64);
pub type Id = usize;
pub const CENTER: Point = (960., 540.);
pub const BORDER: i32 = 4;
pub const LEFT: u32 = 0x110;
pub const RIGHT: u32 = 0x111;
pub const LAYER: Id = 10;
pub const LEAF: Id = 11;
pub const PANEL: Rect = Rect(1500, 100, 120, 80);
pub const EXTENSION: Rect = Rect(80, 30, 100, 90);
pub const CHAT: Id = 1;
pub const CSD: Id = 4;
pub const SUB_PARENT: Id = 5;
pub const MENU_PARENT: Id = 7;
pub const SUB: Id = 8;
pub const MENU: Id = 9;
pub const OFFSET: (i32, i32) = (13, 17);
pub const INPUT_START: i32 = 75;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rect(pub i32, pub i32, pub i32, pub i32);

// Outer frames at home. Synthetic Steam and chat overlap, 2 and 3 share a seam.
pub const LAYOUT: [Rect; 8] = [
    Rect(-230, -140, 408, 308),
    Rect(-45, -70, 309, 225),
    Rect(400, 240, 320, 240),
    Rect(720, 240, 320, 240),
    Rect(1200, 200, 315, 225),
    Rect(500, 720, 319, 253),
    Rect(900, 740, 366, 201),
    Rect(1350, 680, 305, 262),
];
pub const CHILD: Rect = Rect(47, 51, 127, 89);
pub const POPUP: Rect = Rect(87, 73, 131, 91);

impl Rect {
    fn contains(self, (x, y): Point) -> bool {
        let Rect(a, b, w, h) = self;
        x >= a as f64 && x < (a + w) as f64 && y >= b as f64 && y < (b + h) as f64
    }

    pub fn inside(self, b: i32) -> Rect {
        let Rect(x, y, w, h) = self;
        Rect(x + b, y + b, w - 2 * b, h - 2 * b)
    }
}

#[derive(Debug, Clone, Copy)]
pub struct Camera(pub f64, pub f64, pub f64);

impl Camera {
    // Invert docs/LILITH.md Camera (camera_get) around the output centre.
    // Rasterise the frame origin, span and decoration thickness in output
    // pixels. Children share edges interpolated within the resulting content.
    fn frame(self, Rect(x, y, w, h): Rect) -> Rect {
        let Camera(cx, cy, z) = self;
        let axis = |v: i32, c: f64, mid: f64| (mid + (v as f64 - mid - c) * z).round() as i32;
        Rect(
            axis(x, cx, CENTER.0),
            axis(y, cy, CENTER.1),
            (w as f64 * z).round() as i32,
            (h as f64 * z).round() as i32,
        )
    }
}

fn parent(id: Id) -> Id {
    match id {
        SUB => SUB_PARENT,
        MENU => MENU_PARENT,
        _ => id,
    }
}

#[derive(Clone, Copy, Debug)]
pub enum Step {
    Camera(Camera),
    Absolute(i32, i32),
    Relative(f64, f64),
    Button(u32, bool),
    Popup(bool),
    Layer,
}

#[derive(Debug, PartialEq, Clone, Copy)]
pub enum Event {
    Enter(Id, Point),
    Motion(Id, Point),
    Leave(Id),
    Button(Id, u32, bool),
}

#[derive(Debug, Default)]
pub struct Trace {
    pub events: Vec<Event>,
    pub keys: Vec<(Id, bool)>,
}

impl Trace {
    pub fn matches(&self, actual: &Self, zoom: f64) -> bool {
        // Half an output pixel of sampling plus half a pixel at a projected
        // edge, converted back to surface units. Never relax surface IDs.
        let tol = (0.5 + 0.5) / zoom;
        self.keys == actual.keys
            && self.events.len() == actual.events.len()
            && self
                .events
                .iter()
                .zip(&actual.events)
                .all(|(want, got)| match (*want, *got) {
                    (Event::Enter(i, (x, y)), Event::Enter(j, (a, b)))
                    | (Event::Motion(i, (x, y)), Event::Motion(j, (a, b))) => {
                        i == j && (x - a).abs() <= tol && (y - b).abs() <= tol
                    }
                    _ => want == got,
                })
    }
}

pub struct Model {
    pub layout: [Rect; 8],
    pub camera: Camera,
    cursor: Point,
    pub pointer: Option<Id>,
    local: Point,
    pub keyboard: Id,
    order: Vec<Id>,
    grab: Option<Id>,
    popup: bool,
    buttons: u8,
    layer: bool,
}

impl Model {
    pub fn new(layout: [Rect; 8]) -> Self {
        Self {
            layout,
            camera: Camera(0., 0., 1.),
            cursor: CENTER,
            pointer: None,
            local: (0., 0.),
            keyboard: 7,
            order: (0..8).collect(),
            grab: None,
            popup: false,
            buttons: 0,
            layer: false,
        }
    }

    // Return the destination and the corresponding native surface rectangle.
    // Extrapolate that same map for a grab, even far outside the destination.
    fn mapping(&self, id: Id) -> (Rect, Rect) {
        if id == LAYER || id == LEAF {
            let Rect(x, y, _, _) = PANEL;
            let dst = if id == LAYER {
                PANEL
            } else {
                let Rect(dx, dy, a, b) = EXTENSION;
                Rect(x + dx, y + dy, a, b)
            };
            return (dst, Rect(0, 0, dst.2, dst.3));
        }
        let f = self.layout[parent(id)];
        let dst = self
            .camera
            .frame(f)
            .inside((BORDER as f64 * self.camera.2).round() as i32);
        let Rect(_, _, w, h) = f.inside(BORDER);
        if id < SUB {
            let (x, y) = if id == CSD { OFFSET } else { (0, 0) };
            return (dst, Rect(x, y, w, h));
        }
        let Rect(x, y, a, b) = if id == SUB { CHILD } else { POPUP };
        let edge = |p: i32, n: i32, span: i32| (p as f64 * span as f64 / n as f64).round() as i32;
        let (l, t) = (edge(x, w, dst.2), edge(y, h, dst.3));
        (
            Rect(
                dst.0 + l,
                dst.1 + t,
                edge(x + a, w, dst.2) - l,
                edge(y + b, h, dst.3) - t,
            ),
            Rect(0, 0, a, b),
        )
    }

    fn local(&self, id: Id) -> Point {
        let (Rect(x, y, w, h), Rect(a, b, u, v)) = self.mapping(id);
        (
            a as f64 + (self.cursor.0 - x as f64) * u as f64 / w as f64,
            b as f64 + (self.cursor.1 - y as f64) * v as f64 / h as f64,
        )
    }

    // A decoration owns keyboard focus but has no wl_pointer receiver.
    fn pick(&self) -> (Option<Id>, Option<Id>) {
        if self.layer {
            for id in [LEAF, LAYER] {
                if self.mapping(id).0.contains(self.cursor) {
                    return (Some(id), None);
                }
            }
        }
        for &id in self.order.iter().rev() {
            if !self.camera.frame(self.layout[id]).contains(self.cursor) {
                continue;
            }
            if !self.mapping(id).0.contains(self.cursor) {
                return (None, Some(id));
            } // decorations
            if id == CHAT && self.local(id).0 < INPUT_START as f64 {
                continue;
            }
            if id == SUB_PARENT && self.mapping(SUB).0.contains(self.cursor) {
                return (Some(SUB), Some(id));
            }
            if id == MENU_PARENT && self.popup && self.mapping(MENU).0.contains(self.cursor) {
                return (Some(MENU), Some(id));
            }
            return (Some(id), Some(id));
        }
        (None, None)
    }

    pub fn apply(&mut self, step: Step) -> Trace {
        let mut trace = Trace::default();
        if let Step::Button(code, down) = step {
            if let Some(id) = self.pointer {
                trace.events.push(Event::Button(id, code, down));
            }
            if down {
                if self.buttons == 0 {
                    self.grab = self.pointer;
                }
                self.buttons += 1;
            } else {
                self.buttons -= 1;
                if self.buttons == 0 {
                    self.grab = None;
                }
            }
        }
        match step {
            Step::Camera(c) => self.camera = c,
            Step::Absolute(x, y) => {
                // Absolute events are normalised before the layout conversion.
                // Preserve subpixel error when the next sample hits a seam.
                let axis = |p: i32, span: f64, old: f64| old + (p as f64 / span * span - old);
                self.cursor = (axis(x, 1920., self.cursor.0), axis(y, 1080., self.cursor.1));
            }
            Step::Relative(x, y) => {
                // wlroots clamps just inside the half-open output (wl_fixed).
                let clip = |v: f64, max: f64| v.clamp(0., max - 1. / 256.);
                self.cursor = (
                    clip(self.cursor.0 + x, 1920.),
                    clip(self.cursor.1 + y, 1080.),
                );
            }
            Step::Layer => self.layer = true,
            Step::Popup(on) => self.popup = on,
            _ => (),
        }
        let (hit, owner) = match self.grab {
            Some(id) => (Some(id), (id < LAYER).then_some(parent(id))),
            None => self.pick(),
        };
        let crossing = self.pointer != hit;
        if crossing {
            if let Some(old) = self.pointer {
                trace.events.push(Event::Leave(old))
            }
        }
        if let Some(id) = hit {
            let p = self.local(id);
            let fixed =
                |(x, y): Point| ((x * 256.).round_ties_even(), (y * 256.).round_ties_even());
            if crossing {
                trace.events.push(Event::Enter(id, p))
            } else if fixed(p) != fixed(self.local) {
                trace.events.push(Event::Motion(id, p))
            }
            self.local = p;
        }
        // Sloppy focus requires physical motion. Camera refresh and
        // release can change pointer focus without moving the keyboard.
        if matches!(step, Step::Button(_, true))
            || (crossing && matches!(step, Step::Relative(..) | Step::Absolute(..)))
        {
            if let Some(top) = owner {
                self.order.retain(|&i| i != top);
                self.order.push(top);
                if top != self.keyboard {
                    trace.keys.extend([(self.keyboard, false), (top, true)]);
                    self.keyboard = top;
                }
            }
        }
        self.pointer = hit;
        trace
    }
}

// Each seed selects camera jitter, fractional zoom, direction and target.
// Stratify gesture types so a short run still exercises every path.
pub fn gesture(seed: u64, index: u64, layout: &[Rect; 8]) -> Vec<Step> {
    use Step::*;
    let mut state = seed.wrapping_add(index.wrapping_mul(0x9e3779b97f4a7c15));
    let mut draw = |n: u64| {
        state = state
            .wrapping_mul(6364136223846793005)
            .wrapping_add(1442695040888963407);
        (state >> 32) % n
    };
    let kind = index % 10;
    let target = match kind {
        0 | 1 => CHAT,
        2..=4 => 2,
        5 => CSD,
        6 => SUB_PARENT,
        7 => MENU_PARENT,
        _ => 2 + draw(6) as usize,
    };
    let z = match index % 17 {
        0 => 0.3,
        1 => 1.,
        _ if kind == 3 => (20 + draw(45)) as f64 / 64.,
        _ => (308 + draw(716)) as f64 / 1024.,
    };
    let Rect(x, y, w, h) = layout[target];
    let cx = (x + w / 2 - 960) as f64 + draw(201) as f64 - 100.375;
    let cy = (y + h / 2 - 540) as f64 + draw(137) as f64 - 68.125;
    let cam = if kind == 3 {
        self::Camera((x + w - 960) as f64 + 0.125, cy, z)
    } else {
        self::Camera(cx, cy, z)
    };
    let mut steps = vec![Camera(cam)];
    let at = |u: i32, v: i32| {
        Absolute(
            (960. + (u as f64 - 960. - cam.0) * z).round() as i32,
            (540. + (v as f64 - 540. - cam.1) * z).round() as i32,
        )
    };
    let click = [Button(LEFT, true), Button(LEFT, false)];
    match kind {
        0 | 1 => {
            // Raise chat through its exposed side. Click the overlap both
            // inside its input region and through the hole to Steam.
            steps.extend([
                at(x + 260, y + 90),
                Button(LEFT, true),
                Button(LEFT, false),
                at(x + if kind == 0 { 130 } else { 30 }, y + 90),
            ]);
            steps.extend(click);
        }
        2 => {
            steps.push(at(x + w / 2, y + h / 2));
            steps.push(Button(LEFT, true));
            steps.push(at(x + w + 120, y + h / 2));
            let d = if draw(2) == 0 { -2500. } else { 2500. };
            steps.extend([Relative(d, d), Button(LEFT, false)]);
        }
        3 => {
            // Exactly at the shared outer border. Width * zoom is integral.
            steps.extend([
                Absolute(960, 540),
                Relative(-8., 0.),
                Relative(8., 0.),
                Button(LEFT, true),
                Button(LEFT, false),
                Relative(8., 0.),
            ]);
            steps.extend(click);
        }
        4 => {
            steps.push(at(x + w - 15, y + h / 2));
            steps.extend([
                Relative(10.25, 0.),
                Relative(6., 0.),
                Relative(7.5, 0.),
                Relative(-21., 0.),
            ]);
        }
        5 => {
            steps.push(at(x + 24 + draw(240) as i32, y + 38));
            steps.extend(click);
        }
        6 | 7 => {
            steps.push(at(x + 25, y + 25));
            if kind == 7 {
                steps.push(Popup(true))
            }
            let r = if kind == 6 { CHILD } else { POPUP };
            steps.push(at(x + BORDER + r.0 + r.2 / 2, y + BORDER + r.1 + r.3 / 2));
            steps.extend([Button(LEFT, true), at(x + 25, y + 25), Button(LEFT, false)]);
            if kind == 7 {
                steps.push(Popup(false))
            }
        }
        8 => {
            steps.push(at(x + w / 2, y + h / 2));
            steps.push(Camera(self::Camera(cx + 23.5, cy - 11.25, z)));
            steps.push(Camera(self::Camera(cx + 700.25, cy + 800.5, z)));
            steps.push(Camera(cam));
            steps.extend(click);
        }
        _ => {
            steps.push(at(
                x + 24 + draw((w - 48) as u64) as i32,
                y + 24 + draw((h - 48) as u64) as i32,
            ));
            steps.extend(click);
        }
    }
    steps
}

pub fn two_buttons(first: u32, last: u32) -> [Step; 6] {
    use Step::*;
    [
        Absolute(500, 310),
        Button(LEFT, true),
        Button(RIGHT, true),
        Button(first, false),
        Absolute(800, 310),
        Button(last, false),
    ]
}

pub fn layer_drag() -> [Step; 5] {
    use Step::*;
    [
        Absolute(1650, 150),
        Button(LEFT, true),
        Absolute(1520, 110),
        Absolute(1730, 260),
        Button(LEFT, false),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;
    use Step::{Absolute, Button, Relative};

    #[test]
    fn rounded_frame_focus_requires_a_surface_change() {
        let mut m = Model::new(LAYOUT);
        m.apply(Step::Camera(Camera(0., 0., 0.375)));
        // Shared edge at 870, rounded border width 2.
        m.apply(Absolute(860, 470));
        assert_eq!(m.apply(Absolute(871, 470)).keys, [(2, false), (3, true)]);
        assert_eq!(m.pointer, None);
        assert!(m.apply(Absolute(869, 470)).keys.is_empty());
        assert_eq!(m.keyboard, 3);
    }

    #[test]
    fn last_release_transfers_pointer_only() {
        for (first, last) in [(LEFT, RIGHT), (RIGHT, LEFT)] {
            let mut m = Model::new(LAYOUT);
            let t = two_buttons(first, last).map(|s| m.apply(s));
            assert_eq!(t[4].events, [Event::Motion(2, (396., 66.))]);
            assert_eq!(
                t[5].events,
                [
                    Event::Button(2, last, false),
                    Event::Leave(2),
                    Event::Enter(3, (76., 66.))
                ]
            );
            assert_eq!(m.keyboard, 2);
        }
    }

    #[test]
    fn layer_grab_retains_child_origin() {
        let mut m = Model::new(LAYOUT);
        m.layer = true;
        let t = layer_drag().map(|s| m.apply(s));
        assert_eq!(t[0].events, [Event::Enter(LEAF, (70., 20.))]);
        assert_eq!(t[2].events, [Event::Motion(LEAF, (-60., -20.))]);
        assert_eq!(t[3].events, [Event::Motion(LEAF, (150., 130.))]);
        assert_eq!(
            t[4].events,
            [Event::Button(LEAF, LEFT, false), Event::Leave(LEAF)]
        );
    }

    #[test]
    fn home_and_negative_coordinates() {
        let mut m = Model::new(LAYOUT);
        assert_eq!(
            m.apply(Absolute(1210, 210)).events,
            [Event::Enter(CSD, (19., 23.))]
        );
        m.apply(Step::Camera(Camera(-400.25, -200.375, 0.5)));
        // (-230 + 400.25 - 960)/2 + 960 = 565.125, plus two border pixels.
        assert_eq!(
            m.apply(Relative(-633., 102.)).events,
            [Event::Enter(0, (20., 20.))]
        );
    }

    #[test]
    fn shared_edges_are_half_open() {
        let mut m = Model::new(LAYOUT);
        m.apply(Absolute(715, 310));
        assert_eq!(m.apply(Relative(1., 0.)).events, [Event::Leave(2)]);
        assert!(m.apply(Relative(4., 0.)).events.is_empty());
        assert_eq!(
            m.apply(Relative(4., 0.)).events,
            [Event::Enter(3, (0., 66.))]
        );
    }

    #[test]
    fn drag_release_then_camera_refresh() {
        let mut m = Model::new(LAYOUT);
        m.apply(Absolute(600, 800));
        assert_eq!(m.pointer, Some(SUB));
        m.apply(Button(LEFT, true));
        assert_eq!(
            m.apply(Relative(400., 0.)).events,
            [Event::Motion(SUB, (449., 25.))]
        );
        assert_eq!(
            m.apply(Button(LEFT, false)).events,
            [
                Event::Button(SUB, LEFT, false),
                Event::Leave(SUB),
                Event::Enter(6, (96., 56.))
            ]
        );
        m.apply(Step::Camera(Camera(-400., 0., 1.)));
        assert_eq!(m.pointer, Some(SUB));
        assert_eq!(m.keyboard, SUB_PARENT);
    }

    #[test]
    fn rejects_wrong_target_and_extra_events_even_inside_tolerance() {
        let trace = |i, x| Trace {
            events: vec![Event::Enter(i, (x, 2.))],
            keys: vec![(3, true)],
        };
        let want = trace(3, 4.);
        assert!(want.matches(&trace(3, 6.), 0.5));
        assert!(!want.matches(&trace(3, 6.01), 0.5));
        assert!(!want.matches(&trace(2, 4.), 0.5));
        let mut got = trace(3, 4.);
        got.events.push(Event::Leave(3));
        assert!(!want.matches(&got, 0.5));
        got.events.pop();
        got.keys.clear();
        assert!(!want.matches(&got, 0.5));
    }

    #[test]
    fn seeded_roundtrips() {
        for seed in [20261222, 0, u64::MAX] {
            let mut m = Model::new(LAYOUT);
            let mut pressed = [0; 10];
            for i in 0..1000 {
                let mut hits = Vec::new();
                for step in gesture(seed, i, &m.layout) {
                    let trace = m.apply(step);
                    for e in trace.events {
                        if let Event::Button(id, LEFT, true) = e {
                            pressed[id] += 1
                        }
                    }
                    hits.push(m.pointer);
                    if let Some(id) = m.pointer {
                        let (Rect(x, y, w, h), Rect(a, b, u, v)) = m.mapping(id);
                        let (p, q) = m.local;
                        let back = (
                            x as f64 + (p - a as f64) * w as f64 / u as f64,
                            y as f64 + (q - b as f64) * h as f64 / v as f64,
                        );
                        assert!(
                            (back.0 - m.cursor.0).abs() < 1e-9
                                && (back.1 - m.cursor.1).abs() < 1e-9
                        );
                    }
                }
                assert!(m.grab.is_none() && !m.popup);
                match i % 10 {
                    0 => assert_eq!(hits[4], Some(CHAT)),
                    1 => assert_eq!(hits[4], Some(0)),
                    2 => assert_eq!(hits[1..6], [Some(2), Some(2), Some(2), Some(2), m.pick().0]),
                    3 => assert_eq!(hits[1..7], [None, Some(2), None, None, None, Some(3)]),
                    4 => assert!(hits.contains(&Some(2)) && hits.contains(&Some(3))),
                    6 => assert_eq!(hits[2], Some(SUB)),
                    7 => assert_eq!(hits[3], Some(MENU)),
                    _ => (),
                }
            }
            assert!(pressed.iter().all(|&n| n > 0), "{pressed:?}");
        }
    }
}
