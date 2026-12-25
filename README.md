# Domum Ornamentum — Horizon port

A clean-room Rust rewrite of [Domum Ornamentum](https://github.com/ldtteam/Domum-Ornamentum)
(ldtteam / OrionDevelopment) for Horizon 26.4.1 at pin `ee172b7`.

Upstream is **GPL-3.0-only** with reserved art. This port publishes its complete
Rust source and regenerated assets/data under the same GPL-3.0-only licence;
**zero bytes** are carried from the ATM10 jar (`python3 tools/gen_assets.py --check`
verifies every generated file).

## Slice 1 — Architect's Cutter

The cutter station block (`domum_ornamentum:architectscutter`) has its jar
shaped recipe, and the mod's own `domum_ornamentum:architects_cutter` recipe
kind cuts materially textured paper walls and pillars from vanilla material
blocks through Horizon's crafting grid. The source material for each component
slot travels in the output stack's `domum_ornamentum:texture_data` component;
the optional decorative variant travels in `domum_ornamentum:block_state`.
`/domum_ornamentum info` reads back the material data of carried stacks.

## Build and test

The hosted pipeline (`ports/tools/gh-slice.sh prepare|dispatch|watch-bg|await|mirror domum_ornamentum`)
runs the full ladder and in-game `tools/e2e.sh` on `test/github-actions-domum_ornamentum`.
Locally, `python3 tools/gen_assets.py --check` verifies the regenerated content.
