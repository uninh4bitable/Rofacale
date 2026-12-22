//! What Lilith remembers about where windows are: a layout can be proposed, confirmed and undone
//! (Chronos), windows can belong together (Nexus) and make room for each other (Gravity)
//! or be sent elsewhere (Wormholes). Instinct proposes a place for a new one.
//!
//! Nothing here knows about surfaces. Windows are handles and boxes in canvas units, and the
//! compositor applies the plans this crate returns.

pub mod chronos;
pub mod command;
pub mod ffi;
pub mod gravity;
pub mod instinct;
pub mod nexus;
pub mod scene;
pub mod wormhole;
