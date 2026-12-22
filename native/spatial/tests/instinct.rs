//! Instinct on made-up sequences: steady, mixed and changing habits, bounds, and silence when off.

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::PathBuf;

use spatial::command::{Action, Spatial};
use spatial::instinct::{Instinct, Side};
use spatial::scene::{Handle, Place, Scene};

fn at(window: Handle, x: i32, y: i32) -> Place {
    Place {
        window,
        output: 1,
        tags: 1,
        x,
        y,
        width: 400,
        height: 300,
    }
}

fn scene(places: Vec<Place>) -> Scene {
    Scene {
        places,
        ..Scene::default()
    }
}

/// zen (1) relative to kitty (2) at the origin.
const RIGHT: (i32, i32) = (412, 0);
const LEFT: (i32, i32) = (-412, 0);
const AWAY: (i32, i32) = (3000, 3000);

fn pair(zen: (i32, i32)) -> Scene {
    scene(vec![at(1, zen.0, zen.1), at(2, 0, 0)])
}

fn instinct() -> Instinct {
    let mut i = Instinct::default();
    (i.on, i.learn) = (true, true);
    i.window(1, "zen");
    i.window(2, "kitty");
    i
}

fn idea(i: &mut Instinct) -> Option<(Side, u32, u32)> {
    i.consider(&pair(AWAY), 1);
    i.offer().map(|o| (o.side, o.hits, o.of))
}

#[test]
fn a_steady_habit_is_proposed_from_the_fifth_time_with_its_count() {
    let mut i = instinct();
    for n in 1..=4 {
        i.placed(&pair(RIGHT), 1, n);
        assert_eq!(idea(&mut i), None, "{n} are too few");
    }
    i.placed(&pair(RIGHT), 1, 5);
    assert_eq!(idea(&mut i), Some((Side::Right, 5, 5)));
    let offer = i.offer().unwrap();
    assert_eq!(offer.reason(), "You put zen right of kitty 5 of 5 times");
    assert_eq!((offer.plan.places[0].x, offer.plan.places[0].y), RIGHT);
    // Eight of ten still are 80 %, eight of eleven are not.
    for (n, zen) in [RIGHT, RIGHT, RIGHT, AWAY, AWAY].into_iter().enumerate() {
        i.placed(&pair(zen), 1, 6 + n);
    }
    assert_eq!(idea(&mut i), Some((Side::Right, 8, 10)));
    i.placed(&pair(LEFT), 1, 11);
    assert_eq!(idea(&mut i), None);
}

#[test]
fn judged_on_what_comes_after_the_learning() {
    // (sequence, share of later placements that a proposal, when made, got right)
    let steady: Vec<_> = (0..60)
        .map(|n| if n % 10 == 9 { AWAY } else { RIGHT })
        .collect();
    let mixed: Vec<_> = (0..60).map(|n| [RIGHT, LEFT, AWAY][n % 3]).collect();
    let changing: Vec<_> = (0..60).map(|n| if n < 30 { RIGHT } else { LEFT }).collect();
    let judge = |sequence: &[(i32, i32)]| {
        let mut i = instinct();
        let (mut made, mut right) = (0, 0);
        for (n, &zen) in sequence.iter().enumerate() {
            if let Some((side, ..)) = idea(&mut i) {
                made += 1;
                right += usize::from((side == Side::Right) == (zen == RIGHT) && zen != AWAY);
            }
            i.placed(&pair(zen), 1, n + 1);
        }
        (made, right)
    };
    let (made, right) = judge(&steady);
    println!("steady: {right} of {made}");
    assert!(made >= 50 && right * 100 >= made * 85);
    assert_eq!(judge(&mixed).0, 0, "no habit, no proposal");
    let (made, right) = judge(&changing);
    println!("changing: {right} of {made}");
    // It falls silent while the habit turns and then follows the new one.
    assert!(right * 100 >= made * 80, "{right} of {made}");
}

#[test]
fn off_it_neither_learns_nor_proposes_nor_writes() {
    let dir = std::env::temp_dir().join(format!("instinct-off-{}", std::process::id()));
    let file = dir.join("state/instinct");
    let mut i = instinct();
    (i.on, i.learn) = (false, false);
    i.open(Some(file.clone()));
    for n in 1..=30 {
        i.placed(&pair(RIGHT), 1, n);
        i.undone(0);
        i.consider(&pair(AWAY), 1);
        i.dismiss();
    }
    assert!(i.offer().is_none() && i.json().contains("\"habits\":[]"));
    assert!(!dir.exists(), "nothing was written");
}

#[test]
fn what_is_kept_survives_and_is_bounded() {
    let dir = std::env::temp_dir().join(format!("instinct-kept-{}", std::process::id()));
    let file: PathBuf = dir.join("instinct");
    let mut i = instinct();
    i.open(Some(file.clone()));
    for n in 0..200u64 {
        i.window(2, &format!("app{}", n % 100));
        for k in 0..25 {
            i.placed(&pair(RIGHT), 1, k);
        }
    }
    let kept = fs::metadata(&file).unwrap();
    assert_eq!(kept.permissions().mode() & 0o777, 0o600);
    let size = kept.len();
    assert!(size < 8 * 1024, "{size} bytes");
    let mut again = instinct();
    again.open(Some(file.clone()));
    assert_eq!(again.json(), i.json());
    again.window(2, "app99");
    assert_eq!(idea(&mut again), Some((Side::Right, 20, 20)));
    // Nonsense in the file is skipped.
    fs::write(
        &file,
        "learn\nhabit a b xyz\nhabit a\nrule a a left\nneed 0 5\n\0\nhabit c d rrrrr\n",
    )
    .unwrap();
    let mut odd = Instinct::default();
    odd.open(Some(file));
    assert!(odd.learn && !odd.on);
    assert!(
        odd.json().contains("\"habits\":[[\"c\",\"d\",\"rrrrr\"]]"),
        "{}",
        odd.json()
    );
    fs::remove_dir_all(dir).unwrap();
}

#[test]
fn undo_teaches_nothing_and_requests_answer() {
    let mut s = Spatial::default();
    let (zen, kitty) = (s.chronos.handles.add(), s.chronos.handles.add());
    s.instinct.window(zen, "zen");
    s.instinct.window(kitty, "kitty");
    let away = scene(vec![at(zen, 3000, 0), at(kitty, 0, 0)]);
    let near = scene(vec![at(zen, 412, 0), at(kitty, 0, 0)]);
    let ok = |s: &mut Spatial, line: &str| assert_eq!(s.instinct(line).1, "ok\n", "{line}");
    ok(&mut s, "learn on");
    s.chronos.begin(away.clone());
    assert!(s.chronos.end(&near));
    s.instinct.placed(&near, zen, s.chronos.depth().0);
    assert!(s.instinct("").1.contains("\"zen\",\"kitty\",\"r\""));
    s.command("undo", &near);
    assert!(s.instinct("").1.contains("\"habits\":[]"), "undone");
    // A rule needs no examples. Accepting it is one gesture; muting ends it.
    ok(&mut s, "on");
    ok(&mut s, "rule zen kitty below");
    s.instinct.consider(&away, zen);
    assert!(s.preview().is_some(), "it is outlined");
    match s.instinct("accept") {
        (Action::Gesture(p), _) => assert_eq!((p.places[0].x, p.places[0].y), (0, 312)),
        other => panic!("{other:?}"),
    }
    assert_eq!(s.instinct("accept").1, "err none\n");
    s.instinct.consider(&away, zen);
    ok(&mut s, "mute");
    s.instinct.consider(&away, zen);
    assert!(s.instinct.offer().is_none());
    ok(&mut s, "unmute zen kitty");
    s.instinct.consider(&away, zen);
    s.window_gone(kitty);
    assert!(s.instinct.offer().is_none(), "the neighbour is gone");
    for bad in [
        "rule zen zen left",
        "rule zen a/b left",
        "need 0 80",
        "need 5 20",
    ] {
        assert_eq!(s.instinct(bad).1, "err bad name\n", "{bad}");
    }
    assert!(s.instinct("what").1.starts_with("err instinct"));
}
