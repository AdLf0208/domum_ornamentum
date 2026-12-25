//! Domum Ornamentum — the one `impl Hooks` at the crate root.
//!
//! Slice 1 registers the Architect's Cutter's custom crafting kind and item
//! components, plus the `/domum_ornamentum info` readout of a stack's material
//! data. The pure rule is in [`runtime`].
use mod_api::{self, Hooks};

pub mod runtime;

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {}
