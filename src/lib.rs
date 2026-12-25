//! Domum Ornamentum — the one `impl Hooks` at the crate root.
//!
//! Slice 1 registers the Architect's Cutter's custom crafting kind and item
//! components, plus the `/domum_ornamentum info` readout of a stack's material
//! data. The pure rule is in [`runtime`].
use mod_api::{
    self, ComponentTypesEvent, Flow, Hooks, RegisterCommandsEvent, Registrar, RegistrationContext,
    RunModCommandEvent, ServerHost,
};

pub mod commands;
pub mod cutter;
pub mod runtime;

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    fn register(&self, r: &mut dyn Registrar, _: &RegistrationContext) {
        let kind = cutter::CutterKind::resolve(r);
        r.register_crafting_recipe_serializer(cutter::RECIPE_TYPE, kind);
    }

    fn component_types(&self, _: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        cutter::declare_components(event.types);
    }

    fn register_commands(&self, _: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        commands::register(event.commands);
    }

    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        if commands::run(host, event.command) {
            Flow::Cancel
        } else {
            Flow::Continue
        }
    }
}
