//! Pure Architect's Cutter rule (no `mod_api` types).
//!
//! Derived from the ATM10 jar's `ArchitectsCutterRecipe`, `ArchitectsCutterContainer`
//! and `data/domum_ornamentum/recipe/*` inventory. The cutter station uses one
//! material slot per component of the target decorative block; the source block
//! must belong to that component's tag, and the output stack carries the source
//! material for each slot plus the recipe's optional variant component. Count is
//! `max(components.len(), recipe.count)` as in `ArchitectsCutterRecipe#assemble`.

/// The cutter station item/block id.
pub const CUTTER: &str = "domum_ornamentum:architectscutter";
/// Component carrying slot name -> source block id.
pub const TEXTURE_DATA: &str = "domum_ornamentum:texture_data";
/// Component carrying the decorative block's variant type (`full`, `creeper`, ...).
pub const BLOCK_STATE: &str = "domum_ornamentum:block_state";

/// Jar's `domum_ornamentum:default` block tag, regenerated from its inventory.
pub const DEFAULT_MATERIALS: &[&str] = &[
    "minecraft:moss_block",
    "minecraft:bricks",
    "minecraft:calcite",
    "minecraft:hay_block",
    "minecraft:blackstone",
    "minecraft:polished_blackstone",
    "minecraft:polished_blackstone_bricks",
    "minecraft:netherrack",
    "minecraft:basalt",
    "minecraft:polished_basalt",
    "minecraft:smooth_basalt",
    "minecraft:deepslate_bricks",
    "minecraft:polished_deepslate",
    "minecraft:purpur_block",
    "minecraft:purpur_pillar",
    "minecraft:end_stone",
    "minecraft:obsidian",
    "minecraft:amethyst_block",
    "minecraft:packed_ice",
    "minecraft:snow_block",
    "minecraft:cracked_stone_bricks",
    "minecraft:smooth_stone",
    "minecraft:chiseled_stone_bricks",
    "minecraft:sandstone",
    "minecraft:cut_sandstone",
    "minecraft:red_sandstone",
    "minecraft:quartz_block",
    "minecraft:quartz_bricks",
    "minecraft:smooth_quartz",
    "minecraft:red_nether_bricks",
    "minecraft:tuff",
    "minecraft:nether_bricks",
    "minecraft:end_stone_bricks",
    "minecraft:prismarine",
    "minecraft:prismarine_bricks",
    "minecraft:dark_prismarine",
    "minecraft:chiseled_deepslate",
    "minecraft:cobbled_deepslate",
    "minecraft:cracked_deepslate_bricks",
    "minecraft:deepslate_tiles",
];

/// Vanilla planks members of `#minecraft:planks` needed by the paperwall tags.
pub const PLANKS: &[&str] = &[
    "minecraft:oak_planks",
    "minecraft:spruce_planks",
    "minecraft:birch_planks",
    "minecraft:jungle_planks",
    "minecraft:acacia_planks",
    "minecraft:dark_oak_planks",
    "minecraft:mangrove_planks",
    "minecraft:cherry_planks",
    "minecraft:bamboo_planks",
];

/// Vanilla stone members of `#c:stones` used by `paper_wall_center`.
pub const STONES: &[&str] = &[
    "minecraft:stone",
    "minecraft:cobblestone",
    "minecraft:granite",
    "minecraft:diorite",
    "minecraft:andesite",
    "minecraft:deepslate",
    "minecraft:tuff",
    "minecraft:calcite",
    "minecraft:dripstone_block",
];

/// One filled crafting-grid cell.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct GridCell {
    /// Item or block id, namespaced.
    pub item: String,
    /// Number of items in the cell.
    pub count: u32,
}

/// A decoded `domum_ornamentum:architects_cutter` recipe.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CutterRecipe {
    /// Output block id from the recipe's `block` field.
    pub block: String,
    /// Output count from the recipe's `count` field (default 1).
    pub count: u32,
    /// The material tags of the target block's components, in slot order.
    pub slots: &'static [&'static str],
    /// The optional variant type from the recipe's `components` field.
    pub variant: Option<String>,
}

/// One successful cut.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CraftOutcome {
    /// Output block id.
    pub block: String,
    /// Output stack count.
    pub count: u32,
    /// `(slot tag, source block id)` pairs in component order.
    pub materials: Vec<(String, String)>,
    /// Grid cell holding the cutter, returned as the crafting remainder.
    pub cutter_cell: usize,
    /// Optional decorative variant carried on the output stack.
    pub variant: Option<String>,
}

/// The four cutter recipes carried in this slice, keyed by their output block id.
pub const RECIPES: &[(&str, u32, &[&str])] = &[
    (
        "domum_ornamentum:blockpaperwall",
        6,
        &["paper_wall_frame", "paper_wall_center"],
    ),
    (
        "domum_ornamentum:blocktiledpaperwall",
        6,
        &["paper_wall_frame", "paper_wall_center"],
    ),
    ("domum_ornamentum:blockpillar", 1, &["pillar_materials"]),
    ("domum_ornamentum:blockypillar", 1, &["pillar_materials"]),
];

/// Source block ids accepted by a material tag.
#[must_use]
pub fn allowed_materials(tag: &str) -> &'static [&'static str] {
    match tag {
        "default" => DEFAULT_MATERIALS,
        "paper_wall_frame" => PLANKS,
        "paper_wall_center" | "pillar_materials" => STONES,
        _ => &[],
    }
}

/// Whether `item` belongs to the given material tag.
#[must_use]
pub fn accepts_material(tag: &str, item: &str) -> bool {
    allowed_materials(tag).contains(&item)
        || (tag != "default" && DEFAULT_MATERIALS.contains(&item))
        || (tag == "paper_wall_frame" && PLANKS.contains(&item))
        || (tag == "paper_wall_center" && (PLANKS.contains(&item) || STONES.contains(&item)))
        || (tag == "pillar_materials"
            && (item == "minecraft:bricks"
                || item == "minecraft:deepslate"
                || item == "minecraft:cobbled_deepslate"
                || item == "minecraft:polished_blackstone"))
}

/// The fixed recipe for one output block, or `None` for an unknown block.
#[must_use]
pub fn recipe_for_block(block: &str) -> Option<CutterRecipe> {
    RECIPES
        .iter()
        .find(|(id, _, _)| *id == block)
        .map(|(id, count, slots)| CutterRecipe {
            block: (*id).to_owned(),
            count: *count,
            slots,
            variant: None,
        })
}

/// Match a grid against a cutter recipe. The cutter occupies exactly one cell
/// and is kept as a remainder; every other filled cell supplies one component
/// material in grid order, and empty cells are ignored.
#[must_use]
pub fn match_grid(recipe: &CutterRecipe, cells: &[Option<GridCell>]) -> Option<CraftOutcome> {
    let mut cutters = cells
        .iter()
        .enumerate()
        .filter(|(_, cell)| {
            cell.as_ref()
                .is_some_and(|stack| stack.item == CUTTER && stack.count >= 1)
        })
        .map(|(i, _)| i);
    let cutter_cell = cutters.next()?;
    if cutters.next().is_some() {
        return None;
    }
    let materials: Vec<&GridCell> = cells
        .iter()
        .enumerate()
        .filter(|(i, _)| *i != cutter_cell)
        .filter_map(|(_, cell)| cell.as_ref())
        .collect();
    if materials.len() != recipe.slots.len() {
        return None;
    }
    let mut mapped = Vec::with_capacity(materials.len());
    for (slot, stack) in recipe.slots.iter().zip(materials) {
        if stack.count == 0 || !accepts_material(slot, &stack.item) {
            return None;
        }
        mapped.push(((*slot).to_owned(), stack.item.clone()));
    }
    Some(CraftOutcome {
        block: recipe.block.clone(),
        count: recipe.count.max(recipe.slots.len() as u32),
        materials: mapped,
        cutter_cell,
        variant: recipe.variant.clone(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cell(item: &str) -> Option<GridCell> {
        Some(GridCell {
            item: item.to_owned(),
            count: 1,
        })
    }

    #[test]
    fn paperwall_uses_frame_and_center_materials_and_yields_six() {
        let recipe = recipe_for_block("domum_ornamentum:blockpaperwall").unwrap();
        let grid = [
            cell("domum_ornamentum:architectscutter"),
            cell("minecraft:oak_planks"),
            cell("minecraft:stone"),
            None,
        ];
        let got = match_grid(&recipe, &grid).expect("valid paperwall cut");
        assert_eq!(got.block, "domum_ornamentum:blockpaperwall");
        assert_eq!(got.count, 6, "jar count 6 >= 2 components");
        assert_eq!(
            got.materials,
            vec![
                (
                    "paper_wall_frame".to_owned(),
                    "minecraft:oak_planks".to_owned()
                ),
                ("paper_wall_center".to_owned(), "minecraft:stone".to_owned()),
            ]
        );
        assert_eq!(got.cutter_cell, 0);
    }

    #[test]
    fn pillar_cuts_one_material_into_one_output() {
        let recipe = recipe_for_block("domum_ornamentum:blockpillar").unwrap();
        let grid = [
            None,
            cell("minecraft:bricks"),
            None,
            cell("domum_ornamentum:architectscutter"),
        ];
        let got = match_grid(&recipe, &grid).expect("valid pillar cut");
        assert_eq!(got.count, 1);
        assert_eq!(
            got.materials,
            vec![("pillar_materials".to_owned(), "minecraft:bricks".to_owned()),]
        );
        assert_eq!(got.cutter_cell, 3);
    }

    #[test]
    fn a_material_outside_the_tag_is_refused() {
        let recipe = recipe_for_block("domum_ornamentum:blockpillar").unwrap();
        let grid = [
            cell("domum_ornamentum:architectscutter"),
            cell("minecraft:dirt"),
            None,
        ];
        assert_eq!(
            match_grid(&recipe, &grid),
            None,
            "dirt is not pillar material"
        );
    }

    #[test]
    fn missing_or_duplicate_cutter_is_refused() {
        let recipe = recipe_for_block("domum_ornamentum:blockpillar").unwrap();
        assert_eq!(match_grid(&recipe, &[cell("minecraft:bricks")]), None);
        assert_eq!(
            match_grid(
                &recipe,
                &[
                    cell("domum_ornamentum:architectscutter"),
                    cell("domum_ornamentum:architectscutter"),
                    cell("minecraft:bricks"),
                ]
            ),
            None
        );
    }

    #[test]
    fn wrong_material_count_is_refused() {
        let recipe = recipe_for_block("domum_ornamentum:blockpaperwall").unwrap();
        assert_eq!(
            match_grid(
                &recipe,
                &[
                    cell("domum_ornamentum:architectscutter"),
                    cell("minecraft:oak_planks"),
                ]
            ),
            None,
            "paperwall needs frame and center"
        );
    }

    #[test]
    fn variant_component_is_carried_to_the_outcome() {
        let recipe = CutterRecipe {
            block: "domum_ornamentum:fancy_door".to_owned(),
            count: 1,
            slots: &["paper_wall_frame"],
            variant: Some("creeper".to_owned()),
        };
        let got = match_grid(
            &recipe,
            &[
                cell("domum_ornamentum:architectscutter"),
                cell("minecraft:oak_planks"),
            ],
        )
        .unwrap();
        assert_eq!(got.variant.as_deref(), Some("creeper"));
    }
}
