//! The jar's `domum_ornamentum:architects_cutter` recipe type as a Horizon
//! crafting kind, plus the two data components its outputs carry.
//!
//! Upstream's `ArchitectsCutterRecipe` reads the target block's material
//! components and writes the source block id of each into `textureData`, sets
//! the count to `max(components.size(), count)` and merges the recipe's
//! `additionalTag` onto the result. Here the same rule runs through Horizon's
//! crafting grid with the cutter item as the station marker (returned as a
//! crafting remainder); the callback has no `Host`, so every item id a material
//! tag accepts is resolved once at registration.

use mod_api::serde_json::{Value, json};
use mod_api::{
    Component, CraftingGrid, CraftingRecipeCodec, CraftingRecipeKind, ItemKey, ItemStack,
    Registrar, Tag,
};

use crate::runtime::{self, BLOCK_STATE, CUTTER, GridCell, TEXTURE_DATA};

/// The serializer/recipe type the regenerated recipe files declare.
pub const RECIPE_TYPE: &str = "domum_ornamentum:architects_cutter";

/// `domum_ornamentum:texture_data`: slot name -> source block id.
#[derive(Debug, Clone, Copy)]
pub struct TextureDataComponent;

impl Component for TextureDataComponent {
    type Value = Tag;

    fn id(&self) -> &str {
        TEXTURE_DATA
    }

    fn decode(&self, value: &Tag) -> Option<Tag> {
        matches!(value, Tag::Compound(_)).then(|| value.clone())
    }

    fn encode(&self, value: Tag) -> Tag {
        value
    }
}

/// `domum_ornamentum:block_state`: the decorative variant type.
#[derive(Debug, Clone, Copy)]
pub struct BlockStateComponent;

impl Component for BlockStateComponent {
    type Value = Tag;

    fn id(&self) -> &str {
        BLOCK_STATE
    }

    fn decode(&self, value: &Tag) -> Option<Tag> {
        matches!(value, Tag::Compound(_)).then(|| value.clone())
    }

    fn encode(&self, value: Tag) -> Tag {
        value
    }
}

/// Declare the two components before content loads.
pub fn declare_components(types: &mut Vec<String>) {
    types.push(TEXTURE_DATA.to_owned());
    types.push(BLOCK_STATE.to_owned());
}

/// Decode a cutter recipe JSON object (its `type` field removed) into the pure
/// recipe rule, validating the block id, count and optional variant.
pub fn parse_recipe(text: &str) -> Result<runtime::CutterRecipe, String> {
    let value: Value = mod_api::serde_json::from_str(text).map_err(|e| e.to_string())?;
    let block = value
        .get("block")
        .and_then(Value::as_str)
        .ok_or("block is missing")?;
    let base = runtime::recipe_for_block(block).ok_or_else(|| format!("unknown block {block}"))?;
    let count = match value.get("count") {
        None => 1,
        Some(v) => u32::try_from(v.as_u64().ok_or("count must be an integer")?)
            .map_err(|_| "count is not a u32")?,
    };
    if !(1..=99).contains(&count) {
        return Err("count must be between 1 and 99".into());
    }
    let variant = value
        .get("components")
        .and_then(|c| c.get("minecraft:block_state"))
        .and_then(|s| s.get("type"))
        .and_then(Value::as_str)
        .map(str::to_owned);
    Ok(runtime::CutterRecipe {
        block: base.block,
        count,
        slots: base.slots,
        variant,
    })
}

/// Canonical JSON for client sync; the `type` field is restored by the engine.
pub fn write_recipe(recipe: &runtime::CutterRecipe) -> String {
    let mut body = json!({ "block": recipe.block });
    if recipe.count != 1 {
        body["count"] = json!(recipe.count);
    }
    if let Some(variant) = &recipe.variant {
        body["components"] = json!({ "minecraft:block_state": { "type": variant } });
    }
    body.to_string()
}

/// The registered `domum_ornamentum:architects_cutter` kind.
pub struct CutterKind {
    keys: Vec<(String, ItemKey)>,
}

impl CutterKind {
    /// Resolve every id the cutter or any carried material tag can name.
    pub fn resolve(r: &mut dyn Registrar) -> Self {
        let mut ids: Vec<&str> = vec![CUTTER];
        ids.extend(runtime::DEFAULT_MATERIALS.iter().copied());
        ids.extend(runtime::PLANKS.iter().copied());
        ids.extend(runtime::STONES.iter().copied());
        ids.extend([
            "minecraft:bricks",
            "minecraft:deepslate",
            "minecraft:cobbled_deepslate",
            "minecraft:polished_blackstone",
            "domum_ornamentum:blockpaperwall",
            "domum_ornamentum:blocktiledpaperwall",
            "domum_ornamentum:blockpillar",
            "domum_ornamentum:blockypillar",
        ]);
        ids.sort_unstable();
        ids.dedup();
        let keys = ids
            .into_iter()
            .map(|id| (id.to_owned(), r.item_key(id)))
            .collect();
        Self { keys }
    }

    fn id(&self, key: ItemKey) -> Option<&str> {
        self.keys
            .iter()
            .find_map(|(id, known)| (*known == key).then_some(id.as_str()))
    }

    fn cells(&self, grid: &CraftingGrid) -> Vec<Option<GridCell>> {
        grid.cells
            .iter()
            .map(|cell| {
                cell.as_ref().map(|stack| GridCell {
                    item: self.id(stack.item()).unwrap_or("<other>").to_owned(),
                    count: stack.count(),
                })
            })
            .collect()
    }
}

impl CraftingRecipeKind for CutterKind {
    type Value = String;

    fn codec(&self) -> Option<CraftingRecipeCodec<String>> {
        Some(CraftingRecipeCodec::wire())
    }

    fn decode(&self, json: &str) -> Result<String, String> {
        Ok(write_recipe(&parse_recipe(json)?))
    }

    fn write(&self, value: &String) -> Result<String, String> {
        Ok(value.clone())
    }

    fn matches(&self, value: &String, grid: CraftingGrid) -> bool {
        let Ok(recipe) = parse_recipe(value) else {
            return false;
        };
        runtime::match_grid(&recipe, &self.cells(&grid)).is_some()
    }

    fn assemble(&self, value: &String, grid: CraftingGrid) -> Option<ItemStack> {
        let recipe = parse_recipe(value).ok()?;
        let outcome = runtime::match_grid(&recipe, &self.cells(&grid))?;
        let key = self
            .keys
            .iter()
            .find_map(|(id, key)| (id == &outcome.block).then_some(*key))?;
        let mut out = ItemStack::new(key, outcome.count)?;
        let data = Tag::compound(
            outcome
                .materials
                .iter()
                .map(|(slot, material)| (slot.as_str(), Tag::String(material.as_str().into()))),
        );
        let _ = out.set(&TextureDataComponent, data);
        if let Some(variant) = outcome.variant {
            let _ = out.set(
                &BlockStateComponent,
                Tag::compound([("type", Tag::String(variant.as_str().into()))]),
            );
        }
        Some(out)
    }

    fn remaining_items(
        &self,
        value: &String,
        grid: CraftingGrid,
    ) -> Option<Vec<Option<ItemStack>>> {
        let recipe = parse_recipe(value).ok()?;
        let outcome = runtime::match_grid(&recipe, &self.cells(&grid))?;
        let cutter_key = self
            .keys
            .iter()
            .find_map(|(id, key)| (id == CUTTER).then_some(*key))?;
        let mut cells: Vec<Option<ItemStack>> = vec![None; grid.cells.len()];
        cells[outcome.cutter_cell] = ItemStack::new(cutter_key, 1);
        Some(cells)
    }
}

/// Read a carried stack's id, count and texture/variant components as text.
pub fn describe(host: &dyn mod_api::Host, stack: &ItemStack) -> String {
    let mut line = format!("id={} count={}", stack.item().id(host), stack.count());
    if let Some(Tag::Compound(map)) = stack.get(&TextureDataComponent) {
        for (key, value) in map.iter() {
            if let Tag::String(material) = value {
                line.push_str(&format!(
                    " {}={}",
                    key.to_string_lossy(),
                    material.to_string_lossy()
                ));
            }
        }
    }
    if let Some(block_state @ Tag::Compound(_)) = stack.get(&BlockStateComponent)
        && let Some(Tag::String(variant)) = block_state.get("type")
    {
        line.push_str(&format!(" variant={}", variant.to_string_lossy()));
    }
    line
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_jar_paperwall_recipe_decodes_and_writes_canonically() {
        let json = r#"{"block":"domum_ornamentum:blockpaperwall","count":6}"#;
        let recipe = parse_recipe(json).expect("paperwall recipe decodes");
        assert_eq!(recipe.block, "domum_ornamentum:blockpaperwall");
        assert_eq!(recipe.count, 6);
        assert_eq!(recipe.slots.len(), 2);
        assert_eq!(parse_recipe(&write_recipe(&recipe)).unwrap(), recipe);
    }

    #[test]
    fn an_unknown_or_invalid_recipe_is_refused() {
        assert!(parse_recipe(r#"{"block":"minecraft:dirt"}"#).is_err());
        assert!(parse_recipe(r#"{"block":"domum_ornamentum:blockpillar","count":0}"#).is_err());
        assert!(parse_recipe("[]").is_err());
    }

    #[test]
    fn a_variant_recipe_decodes_its_component_type() {
        let json = r#"{"block":"domum_ornamentum:blockpillar","components":{"minecraft:block_state":{"type":"creeper"}}}"#;
        let recipe = parse_recipe(json).unwrap();
        assert_eq!(recipe.variant.as_deref(), Some("creeper"));
        assert!(write_recipe(&recipe).contains("creeper"));
    }
}
