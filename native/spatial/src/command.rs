//! The `chronos`, `nexus` and `gravity` requests of Lilith's control socket: one line in, one line out, and what the
//! compositor has to do about it.

use std::fmt::Write;

use crate::chronos::{Chronos, Plan, Refusal};
use crate::gravity::Gravity;
use crate::instinct::Instinct;
use crate::nexus::{Nexus, bounds};
use crate::scene::{Handle, Place, Scene};
use crate::wormhole::Wormholes;

#[derive(Clone, Debug, PartialEq)]
pub enum Action {
    Nothing,
    /// Put the windows there; the history already moved.
    Restore(Plan),
    /// Put the windows there as one gesture, between `begin` and `end`.
    Gesture(Plan),
    /// Look at this box and give the keyboard to its window.
    Look(Place),
}

#[derive(Default)]
pub struct Spatial {
    pub chronos: Chronos,
    pub nexus: Nexus,
    pub gravity: Gravity,
    pub wormholes: Wormholes,
    pub instinct: Instinct,
    /// Whether the outlines of the proposal were asked for.
    preview: bool,
}

const INSTINCT_USAGE: &str = "err instinct [on|off|learn on|off|need N PERCENT|rule APP BESIDE left|right|above|below|unrule APP BESIDE|accept|dismiss|mute|unmute APP BESIDE|forget [APP]]\n";
const WORMHOLE_USAGE: &str = "err wormhole [here|cancel|close ID|send ID END WINDOW]\n";
const GRAVITY_USAGE: &str = "err gravity [on|off|anchor ID|free ID]\n";
const NEXUS_USAGE: &str = "err nexus [link ID ID...|unlink ID|dissolve GROUP|fold|unfold|toggle|focus GROUP|name GROUP NAME]\n";
const USAGE: &str = "err chronos [windows|undo|redo|propose ID X Y W H ...|preview [off]|confirm|cancel|point save|propose|delete NAME]\n";

impl Spatial {
    /// The outlines to show, if any: of the windows that would make room, else of the proposal.
    pub fn preview(&self) -> Option<&Plan> {
        if let Some(plan) = self.gravity.plan() {
            return Some(plan);
        }
        if let Some(offer) = self.instinct.offer() {
            return Some(&offer.plan);
        }
        self.chronos.proposal().filter(|_| self.preview)
    }

    pub fn command(&mut self, line: &str, scene: &Scene) -> (Action, String) {
        let words: Vec<&str> = line.split_ascii_whitespace().collect();
        let mut action = Action::Nothing;
        let done = match words[..] {
            [] => return (action, self.info()),
            ["windows"] => return (action, windows(scene)),
            ["undo"] => {
                let done = self.chronos.undo().map(|p| action = Action::Restore(p));
                self.instinct.undone(self.chronos.depth().0);
                done
            }
            ["redo"] => self.chronos.redo().map(|p| action = Action::Restore(p)),
            ["propose", ref boxes @ ..] if !boxes.is_empty() => match parse(boxes) {
                Some(boxes) => self.chronos.propose(scene, &boxes),
                None => return (action, USAGE.into()),
            },
            ["preview"] => match self.chronos.proposal() {
                Some(_) => {
                    self.preview = true;
                    Ok(())
                }
                None => Err(Refusal::Nothing),
            },
            ["preview", "off"] => {
                self.preview = false;
                Ok(())
            }
            ["confirm"] => self.chronos.confirm().map(|p| action = Action::Gesture(p)),
            ["cancel"] => {
                self.chronos.cancel();
                Ok(())
            }
            ["point", "save", name] => self.chronos.point_save(name, scene.clone()),
            ["point", "propose", name] => self.chronos.point_propose(name),
            ["point", "delete", name] => self.chronos.point_delete(name),
            _ => return (action, USAGE.into()),
        };
        // An answered proposal takes its outlines along; the next one is only shown when asked.
        if self.chronos.proposal().is_none() {
            self.preview = false;
        }
        (action, answer(done))
    }

    /// A window closed: neither the history nor a group holds it any longer.
    pub fn window_gone(&mut self, window: Handle) {
        self.chronos.window_gone(window);
        let _ = self.nexus.unlink(window);
        self.gravity.window_gone(window);
        self.instinct.window_gone(window);
    }

    pub fn gravity(&mut self, line: &str) -> (Action, String) {
        let words: Vec<&str> = line.split_ascii_whitespace().collect();
        let done = match words[..] {
            [] => return (Action::Nothing, self.gravity.json()),
            [state @ ("on" | "off")] => {
                self.gravity.on = state == "on";
                self.gravity.forget();
                Ok(())
            }
            [what @ ("anchor" | "free"), id] => match id.parse() {
                Ok(id) => self
                    .gravity
                    .anchor(&self.chronos.handles, id, what == "anchor"),
                Err(_) => Err(Refusal::BadWindow),
            },
            _ => return (Action::Nothing, GRAVITY_USAGE.into()),
        };
        (Action::Nothing, answer(done))
    }

    pub fn nexus(&mut self, line: &str, scene: &Scene) -> (Action, String) {
        let words: Vec<&str> = line.split_ascii_whitespace().collect();
        let group = |s: &str| s.parse().map_err(|_| Refusal::Nothing);
        let nexus = &mut self.nexus;
        let done = match words[..] {
            [] => return (Action::Nothing, nexus.json()),
            ["link", ref ids @ ..] if ids.len() > 1 => ids
                .iter()
                .map(|id| id.parse().map_err(|_| Refusal::BadWindow))
                .collect::<Result<Vec<Handle>, _>>()
                .and_then(|ids| nexus.link(&self.chronos.handles, scene, &ids))
                .map(|_| ()),
            ["unlink", id] => match id.parse() {
                Ok(id) => nexus.unlink(id),
                Err(_) => Err(Refusal::BadWindow),
            },
            ["dissolve", id] => group(id).and_then(|id| nexus.dissolve(id)),
            ["fold", id] => group(id).and_then(|id| nexus.fold(scene, id, true)),
            ["unfold", id] => group(id).and_then(|id| nexus.fold(scene, id, false)),
            ["toggle", id] => group(id).and_then(|id| {
                let folded = nexus.groups().iter().any(|g| g.id == id && g.folded);
                nexus.fold(scene, id, !folded)
            }),
            ["name", id, name] => group(id).and_then(|id| nexus.rename(id, name)),
            ["focus", id] => {
                match group(id).and_then(|id| nexus.fold(scene, id, false).map(|()| id)) {
                    Ok(id) => {
                        let members = nexus.groups().iter().find(|g| g.id == id);
                        let place = members.and_then(|g| bounds(scene, &g.members));
                        match place {
                            Some(place) => return (Action::Look(place), "ok\n".into()),
                            None => Err(Refusal::Nothing),
                        }
                    }
                    Err(e) => Err(e),
                }
            }
            _ => return (Action::Nothing, NEXUS_USAGE.into()),
        };
        (Action::Nothing, answer(done))
    }

    pub fn instinct(&mut self, line: &str) -> (Action, String) {
        let words: Vec<&str> = line.split_ascii_whitespace().collect();
        let done = match words[..] {
            [] => return (Action::Nothing, self.instinct.json()),
            ["accept"] => match self.instinct.offer().map(|o| o.plan.clone()) {
                Some(plan) => {
                    self.instinct.dismiss();
                    return (Action::Gesture(plan), "ok\n".into());
                }
                None => Err(Refusal::Nothing),
            },
            ["dismiss"] if self.instinct.dismiss() => Ok(()),
            ["dismiss"] => Err(Refusal::Nothing),
            _ => match self.instinct.command(&words) {
                Some(done) => done,
                None => return (Action::Nothing, INSTINCT_USAGE.into()),
            },
        };
        (Action::Nothing, answer(done))
    }

    /// `here` is the compositor's: it knows where that is.
    pub fn wormhole(&mut self, line: &str, scene: &Scene) -> (Action, String) {
        let words: Vec<&str> = line.split_ascii_whitespace().collect();
        let mut action = Action::Nothing;
        let done = match words[..] {
            [] => return (action, self.wormholes.json()),
            ["cancel"] => {
                self.wormholes.cancel();
                Ok(())
            }
            ["close", id] => match id.parse() {
                Ok(id) => self.wormholes.close(id),
                Err(_) => Err(Refusal::Nothing),
            },
            ["send", id, end, window] => match (id.parse(), end.parse(), window.parse()) {
                (Ok(id), Ok(end), Ok(window)) => self
                    .wormholes
                    .send(scene, &self.nexus, id, end, window)
                    .map(|p| action = Action::Gesture(p)),
                _ => Err(Refusal::Nothing),
            },
            _ => return (action, WORMHOLE_USAGE.into()),
        };
        (action, answer(done))
    }

    fn info(&self) -> String {
        let (undo, redo) = self.chronos.depth();
        let mut s = format!(
            "{{\"version\":1,\"undo\":{undo},\"redo\":{redo},\"bytes\":{},\"busy\":{},\"proposal\":{},\"preview\":{},\"points\":[",
            self.chronos.bytes(),
            self.chronos.active(),
            self.chronos.proposal().map_or(0, |p| p.places.len()),
            self.preview().is_some(),
        );
        for (i, (name, windows)) in self.chronos.points().enumerate() {
            let comma = if i == 0 { "" } else { "," };
            // Names hold nothing that JSON escapes.
            let _ = write!(s, "{comma}{{\"name\":\"{name}\",\"windows\":{windows}}}");
        }
        s.push_str("]}\n");
        s
    }
}

fn answer(done: Result<(), Refusal>) -> String {
    match done {
        Ok(()) => "ok\n",
        Err(Refusal::Busy) => "err busy\n",
        Err(Refusal::Nothing) => "err none\n",
        Err(Refusal::BadWindow) => "err bad window\n",
        Err(Refusal::BadName) => "err bad name\n",
        Err(Refusal::Full) => "err too many points\n",
        Err(Refusal::Apart) => "err windows on different outputs or tags\n",
    }
    .into()
}

fn windows(scene: &Scene) -> String {
    let mut s = String::from("[");
    for (i, p) in scene.places.iter().enumerate() {
        let comma = if i == 0 { "" } else { "," };
        let _ = write!(
            s,
            "{comma}{{\"id\":{},\"focused\":{},\"tags\":{},\"x\":{},\"y\":{},\"width\":{},\"height\":{}}}",
            p.window,
            p.window == scene.focus,
            p.tags,
            p.x,
            p.y,
            p.width,
            p.height
        );
    }
    s.push_str("]\n");
    s
}

/// `ID X Y W H` groups. The compositor's canvas arithmetic is 32 bits wide; half of that leaves
/// room for the camera.
fn parse(words: &[&str]) -> Option<Vec<(Handle, [i32; 4])>> {
    const LIMIT: i32 = i32::MAX / 4;
    if words.len() % 5 != 0 {
        return None;
    }
    words
        .chunks_exact(5)
        .map(|group| {
            let mut b = [0; 4];
            for (to, word) in b.iter_mut().zip(&group[1..]) {
                *to = word.parse().ok().filter(|n| (-LIMIT..=LIMIT).contains(n))?;
            }
            Some((group[0].parse().ok()?, b))
        })
        .collect()
}
