//! The C side of the crate: `compositor/lilith` includes `include/spatial.h`, which mirrors this.
//!
//! Every pointer comes from Lilith's single thread. A plan and a reply are valid until the next
//! `sp_command`.

use std::ffi::{CStr, CString, c_char};
use std::{ptr, slice};

use crate::chronos::Plan;
use crate::command::{Action, Spatial};
use crate::instinct;
use crate::scene::{Handle, Place, Scene, View};
use crate::wormhole::End;

/// Results of `sp_command`.
const NOTHING: u32 = 0;
const RESTORE: u32 = 1;
const GESTURE: u32 = 2;
const LOOK: u32 = 3;
/// Receivers of `sp_command`; anything else is Chronos.
const NEXUS: u32 = 1;
const GRAVITY: u32 = 2;
const WORMHOLE: u32 = 3;
const INSTINCT: u32 = 4;

#[repr(C)]
pub struct RawScene {
    places: *const Place,
    places_len: usize,
    views: *const View,
    views_len: usize,
    focus: Handle,
}

#[repr(C)]
pub struct RawPlan {
    places: *const Place,
    places_len: usize,
    views: *const View,
    views_len: usize,
    views_moved: bool,
    focus: Handle,
}

impl RawPlan {
    fn of(plan: &Plan) -> Self {
        Self {
            places: plan.places.as_ptr(),
            places_len: plan.places.len(),
            views: plan.views.as_ptr(),
            views_len: plan.views.len(),
            views_moved: plan.views_moved,
            focus: plan.focus,
        }
    }
}

#[derive(Default)]
pub struct State {
    spatial: Spatial,
    plan: Plan,
    reply: String,
    events: String,
    label: CString,
    reason: CString,
}

/// What of a group is needed to show it.
#[repr(C)]
pub struct RawGroup {
    id: u32,
    windows: u32,
    folded: bool,
    leader: Handle,
    name: *const c_char,
}

/// # Safety
/// `items` is null or points to `len` values.
unsafe fn list<T: Copy>(items: *const T, len: usize) -> Vec<T> {
    if items.is_null() || len == 0 {
        return Vec::new();
    }
    // SAFETY: the caller's promise above.
    unsafe { slice::from_raw_parts(items, len) }.to_vec()
}

/// # Safety
/// `scene` points to a scene whose arrays hold their lengths.
unsafe fn scene(scene: *const RawScene) -> Scene {
    // SAFETY: the caller's promise above.
    unsafe {
        let raw = &*scene;
        Scene {
            places: list(raw.places, raw.places_len),
            views: list(raw.views, raw.views_len),
            focus: raw.focus,
        }
    }
}

#[unsafe(no_mangle)]
pub extern "C" fn sp_new() -> *mut State {
    let mut state = Box::<State>::default();
    state.spatial.instinct.open(instinct::default_file());
    Box::into_raw(state)
}

/// # Safety
/// `s` came from `sp_new`, here and below.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_window_new(s: *mut State) -> Handle {
    // SAFETY: the caller's promise above.
    unsafe { &mut *s }.spatial.chronos.handles.add()
}

/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_window_gone(s: *mut State, window: Handle) {
    // SAFETY: the caller's promise above.
    unsafe { &mut *s }.spatial.window_gone(window);
}

/// # Safety
/// See `sp_window_new` and `scene`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_begin(s: *mut State, from: *const RawScene) {
    // SAFETY: the caller's promise above.
    unsafe { (*s).spatial.chronos.begin(scene(from)) }
}

/// # Safety
/// See `sp_window_new` and `scene`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_end(s: *mut State, to: *const RawScene) -> bool {
    // SAFETY: the caller's promise above.
    unsafe { (*s).spatial.chronos.end(&scene(to)) }
}

/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_active(s: *const State) -> bool {
    // SAFETY: the caller's promise above.
    unsafe { &*s }.spatial.chronos.active()
}

/// One request of the control socket to the part `to`.
///
/// # Safety
/// See `sp_window_new` and `scene`; `line` is a C string and the rest may be written.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_command(
    s: *mut State,
    to: u32,
    line: *const c_char,
    now: *const RawScene,
    plan: *mut RawPlan,
    reply: *mut *const c_char,
    reply_len: *mut usize,
) -> u32 {
    // SAFETY: the caller's promise above.
    unsafe {
        let s = &mut *s;
        let line = CStr::from_ptr(line).to_string_lossy();
        let now = scene(now);
        let (action, text) = match to {
            NEXUS => s.spatial.nexus(&line, &now),
            GRAVITY => s.spatial.gravity(&line),
            WORMHOLE => s.spatial.wormhole(&line, &now),
            INSTINCT => s.spatial.instinct(&line),
            _ => s.spatial.command(&line, &now),
        };
        s.reply = text;
        *reply = s.reply.as_ptr().cast();
        *reply_len = s.reply.len();
        let (code, next) = match action {
            Action::Nothing => (NOTHING, Plan::default()),
            Action::Restore(plan) => (RESTORE, plan),
            Action::Gesture(plan) => (GESTURE, plan),
            Action::Look(place) => (
                LOOK,
                Plan {
                    focus: place.window,
                    places: vec![place],
                    ..Plan::default()
                },
            ),
        };
        s.plan = next;
        ptr::write(plan, RawPlan::of(&s.plan));
        code
    }
}

/// Whether windows make room by Gravity. If so, `plan` is where they go for `held`, a window of
/// `now` that is new if `fresh`, or empty with `conflict` set. It is what `sp_preview` shows until `sp_gravity_end`.
///
/// # Safety
/// See `sp_window_new` and `scene`; `plan` and `conflict` may be written.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_gravity(
    s: *mut State,
    held: Handle,
    fresh: bool,
    now: *const RawScene,
    plan: *mut RawPlan,
    conflict: *mut bool,
) -> bool {
    // SAFETY: the caller's promise above.
    unsafe {
        let Spatial {
            gravity,
            chronos,
            nexus,
            ..
        } = &mut (*s).spatial;
        let now = scene(now);
        // A new window had no place before, whatever else is going on.
        let without = fresh.then(|| {
            let mut scene = now.clone();
            scene.places.retain(|p| p.window != held);
            scene
        });
        gravity.ask(without.as_ref().or(chronos.before()), now, nexus, held);
        let Some(shown) = gravity.plan() else {
            return false;
        };
        *conflict = gravity.conflict;
        ptr::write(plan, RawPlan::of(shown));
        true
    }
}

/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_gravity_on(s: *const State) -> bool {
    // SAFETY: the caller's promise above.
    unsafe { &*s }.spatial.gravity.on
}

/// The window was dropped.
///
/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_gravity_end(s: *mut State) {
    // SAFETY: the caller's promise above.
    unsafe { &mut *s }.spatial.gravity.forget()
}

/// Changes with every change of a group.
///
/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_revision(s: *const State) -> u64 {
    // SAFETY: the caller's promise above.
    unsafe { &*s }.spatial.nexus.revision()
}

/// The group at `index`, or of `window` when that is not 0. The name lives until the next call.
///
/// # Safety
/// See `sp_window_new`; `group` may be written.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_group(
    s: *mut State,
    index: usize,
    window: Handle,
    group: *mut RawGroup,
) -> bool {
    // SAFETY: the caller's promise above.
    unsafe {
        let s = &mut *s;
        let nexus = &s.spatial.nexus;
        let found = match window {
            0 => nexus.groups().get(index),
            window => nexus.of(window),
        };
        let Some(g) = found else { return false };
        s.label = CString::new(g.name.as_str()).unwrap_or_default();
        ptr::write(
            group,
            RawGroup {
                id: g.id,
                windows: g.members.len() as u32,
                folded: g.folded,
                leader: g.members[0],
                name: s.label.as_ptr(),
            },
        );
        true
    }
}

/// The program of a new window.
///
/// # Safety
/// See `sp_window_new`; `app` is a C string.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_window_app(s: *mut State, window: Handle, app: *const c_char) {
    // SAFETY: the caller's promise above.
    unsafe {
        let app = CStr::from_ptr(app).to_string_lossy();
        (*s).spatial.instinct.window(window, &app);
    }
}

/// The user put `window` where `now` has it, as the last step of the history.
///
/// # Safety
/// See `sp_window_new` and `scene`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_placed(s: *mut State, window: Handle, now: *const RawScene) {
    // SAFETY: the caller's promise above.
    unsafe {
        let spatial = &mut (*s).spatial;
        let depth = spatial.chronos.depth().0;
        spatial.instinct.placed(&scene(now), window, depth);
    }
}

/// See whether there is a proposal for `window`; 0 only withdraws the one there is. Whether the
/// outlines changed.
///
/// # Safety
/// See `sp_window_new` and `scene`; `now` may be null for 0.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_consider(s: *mut State, window: Handle, now: *const RawScene) -> bool {
    // SAFETY: the caller's promise above.
    unsafe {
        let instinct = &mut (*s).spatial.instinct;
        let had = instinct.dismiss();
        if window != 0 {
            instinct.consider(&scene(now), window);
        }
        had || instinct.offer().is_some()
    }
}

/// Why the proposal is made, in words, or null without one. It lives until the next call.
///
/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_reason(s: *mut State) -> *const c_char {
    // SAFETY: the caller's promise above.
    let s = unsafe { &mut *s };
    let Some(offer) = s.spatial.instinct.offer() else {
        return ptr::null();
    };
    s.reason = CString::new(offer.reason()).unwrap_or_default();
    s.reason.as_ptr()
}

/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_instinct_on(s: *const State) -> bool {
    // SAFETY: the caller's promise above.
    unsafe { (*s).spatial.instinct.on }
}

/// One more end of a wormhole. The second joins the first.
///
/// # Safety
/// See `sp_window_new`.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_wormhole_mark(s: *mut State, end: End) -> bool {
    // SAFETY: the caller's promise above.
    unsafe { &mut *s }.spatial.wormholes.mark(end).is_ok()
}

/// The ID of the wormhole at `index`, or 0, and its two ends.
///
/// # Safety
/// See `sp_window_new`; `ends` takes two.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_wormhole(s: *const State, index: usize, ends: *mut End) -> u32 {
    // SAFETY: the caller's promise above.
    unsafe {
        let Some(w) = (*s).spatial.wormholes.list().get(index) else {
            return 0;
        };
        ptr::copy_nonoverlapping(w.ends.as_ptr(), ends, 2);
        w.id
    }
}

/// The changes of groups since the last call, a line of JSON each. Null when there are none.
///
/// # Safety
/// See `sp_window_new`; `len` may be written.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_events(s: *mut State, len: *mut usize) -> *const c_char {
    // SAFETY: the caller's promise above.
    unsafe {
        let s = &mut *s;
        s.events = s.spatial.nexus.take_events();
        *len = s.events.len();
        if s.events.is_empty() {
            ptr::null()
        } else {
            s.events.as_ptr().cast()
        }
    }
}

/// The proposal whose outlines are to be on screen. Valid until the next call that is not this one.
///
/// # Safety
/// See `sp_window_new`; `plan` may be written.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sp_preview(s: *const State, plan: *mut RawPlan) -> bool {
    // SAFETY: the caller's promise above.
    unsafe {
        let Some(shown) = (*s).spatial.preview() else {
            return false;
        };
        ptr::write(plan, RawPlan::of(shown));
        true
    }
}
