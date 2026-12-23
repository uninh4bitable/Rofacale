//! What Lilith remembers about where windows are: a layout can be proposed, confirmed and undone
//! (Chronos), windows can belong together (Nexus) or be sent elsewhere
//! (Wormholes).
//!
//! Nothing here knows about surfaces. Windows are handles and boxes in canvas units, and the
//! compositor applies the plans this crate returns.

pub mod chronos;
pub mod command;
pub mod ffi;
pub mod nexus;
pub mod room;
pub mod scene;
pub mod wormhole;
