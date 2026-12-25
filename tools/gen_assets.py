#!/usr/bin/env python3
"""Regenerate every asset and data file in the Domum Ornamentum port.

The ATM10 jar is GPL-3.0-only with reserved art: **zero bytes from the jar** are
carried. The jar's inventory (block/item names, recipe shapes, tag membership)
is the specification; every texture, model, blockstate, lang entry, recipe,
loot table and tag is written fresh from the tables below.

    python3 tools/gen_assets.py            # write all generated files
    python3 tools/gen_assets.py --check    # exit 1 if any file differs
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
import zlib
from pathlib import Path

PORT = Path(__file__).resolve().parents[1]
NS = "domum_ornamentum"

# (name, display name, block template, hardness, texture RGB base, motif)
BLOCKS = [
    ("architectscutter", "Architect's Cutter", "minecraft:stone", 3.5, (126, 104, 86), "cutter"),
    ("blockpaperwall", "Paper Wall", "minecraft:stone", 3.0, (206, 186, 146), "lattice"),
    ("blocktiledpaperwall", "Tiled Paper Wall", "minecraft:stone", 3.0, (192, 174, 140), "tile"),
    ("blockpillar", "Pillar", "minecraft:stone", 3.0, (162, 154, 142), "flute"),
    ("blockypillar", "Y Pillar", "minecraft:stone", 3.0, (150, 142, 132), "y"),
]

# Jar's `data/domum_ornamentum/tags/block/default.json` inventory, regenerated
# as a plain list of vanilla ids (the tag's nested references are expanded in
# the port's pure material table in src/runtime.rs).
DEFAULT_MATERIALS = [
    "minecraft:moss_block", "minecraft:bricks", "minecraft:calcite",
    "minecraft:hay_block", "minecraft:blackstone", "minecraft:polished_blackstone",
    "minecraft:polished_blackstone_bricks", "minecraft:netherrack",
    "minecraft:basalt", "minecraft:polished_basalt", "minecraft:smooth_basalt",
    "minecraft:deepslate_bricks", "minecraft:polished_deepslate",
    "minecraft:purpur_block", "minecraft:purpur_pillar", "minecraft:end_stone",
    "minecraft:obsidian", "minecraft:amethyst_block", "minecraft:packed_ice",
    "minecraft:snow_block", "minecraft:cracked_stone_bricks",
    "minecraft:smooth_stone", "minecraft:chiseled_stone_bricks",
    "minecraft:sandstone", "minecraft:cut_sandstone", "minecraft:red_sandstone",
    "minecraft:quartz_block", "minecraft:quartz_bricks", "minecraft:smooth_quartz",
    "minecraft:red_nether_bricks", "minecraft:tuff", "minecraft:nether_bricks",
    "minecraft:end_stone_bricks", "minecraft:prismarine",
    "minecraft:prismarine_bricks", "minecraft:dark_prismarine",
    "minecraft:chiseled_deepslate", "minecraft:cobbled_deepslate",
    "minecraft:cracked_deepslate_bricks", "minecraft:deepslate_tiles",
]

PLANKS = [
    "minecraft:oak_planks", "minecraft:spruce_planks", "minecraft:birch_planks",
    "minecraft:jungle_planks", "minecraft:acacia_planks",
    "minecraft:dark_oak_planks", "minecraft:mangrove_planks",
    "minecraft:cherry_planks", "minecraft:bamboo_planks",
]


def png(size: int, rgba) -> bytes:
    """Write a plain RGBA PNG with stdlib only (no external image library)."""
    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(
            ">I", zlib.crc32(tag + data) & 0xFFFFFFFF
        )
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            raw.extend(rgba(x, y))
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )


def texture(base: tuple[int, int, int], motif: str) -> bytes:
    def px(x: int, y: int):
        r, g, b = base
        if x in (0, 15) or y in (0, 15):
            r, g, b = (r * 3) // 4, (g * 3) // 4, (b * 3) // 4
        elif motif == "cutter":
            if 2 <= x <= 13 and 2 <= y <= 13 and (x + y) % 5 == 0:
                r, g, b = 224, 214, 190
            if 6 <= x <= 9 and 6 <= y <= 9:
                r, g, b = 92, 76, 64
        elif motif == "lattice":
            if (x + y) % 4 == 0 or (x - y) % 4 == 0:
                r, g, b = (r * 4) // 5, (g * 4) // 5, (b * 4) // 5
        elif motif == "tile":
            if x == 8 or y == 8 or (x // 4 + y // 4) % 2 == 0:
                r, g, b = min(255, r + 14), min(255, g + 14), min(255, b + 14)
        elif motif == "flute":
            if x % 4 == 0:
                r, g, b = (r * 4) // 5, (g * 4) // 5, (b * 4) // 5
        elif motif == "y":
            if abs(x - 8) == abs(y - 8) or (5 <= y <= 11 and x == 8):
                r, g, b = (r * 3) // 4, (g * 3) // 4, (b * 3) // 4
        return (r, g, b, 255)
    return png(16, px)


def write(files: dict[Path, bytes | str], check: bool) -> int:
    bad = 0
    for rel, body in sorted(files.items()):
        path = PORT / rel
        data = body if isinstance(body, bytes) else body.encode("utf-8")
        if check:
            if not path.is_file() or path.read_bytes() != data:
                print(f"differs: {rel}", file=sys.stderr)
                bad += 1
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    return bad


def build() -> dict[Path, bytes | str]:
    files: dict[Path, bytes | str] = {}
    lang: dict[str, str] = {}
    for name, title, template, hardness, base, motif in BLOCKS:
        files[Path(f"data/{NS}/horizon/block/{name}.json")] = json.dumps(
            {"template": template, "properties": {
                "hardness": hardness, "explosion_resistance": hardness,
                "requires_tool": name == "architectscutter",
                "sounds": "minecraft:stone", "occludes": True,
            }}, indent=2) + "\n"
        files[Path(f"assets/{NS}/blockstates/{name}.json")] = json.dumps(
            {"variants": {"": {"model": f"{NS}:block/{name}"}}}, indent=2) + "\n"
        files[Path(f"assets/{NS}/models/block/{name}.json")] = json.dumps(
            {"parent": "minecraft:block/cube_all", "textures": {
                "all": f"{NS}:block/{name}"}}, indent=2) + "\n"
        files[Path(f"assets/{NS}/models/item/{name}.json")] = json.dumps(
            {"parent": f"{NS}:block/{name}"}, indent=2) + "\n"
        files[Path(f"assets/{NS}/items/{name}.json")] = json.dumps(
            {"model": {"type": "minecraft:model", "model": f"{NS}:item/{name}"}},
            indent=2) + "\n"
        files[Path(f"assets/{NS}/textures/block/{name}.png")] = texture(base, motif)
        files[Path(f"data/{NS}/loot_table/blocks/{name}.json")] = json.dumps({
            "type": "minecraft:block",
            "pools": [{"bonus_rolls": 0.0, "conditions": [
                {"condition": "minecraft:survives_explosion"}],
                "entries": [{"type": "minecraft:item", "name": f"{NS}:{name}"}],
                "rolls": 1.0}],
            "random_sequence": f"{NS}:blocks/{name}",
        }, indent=2) + "\n"
        lang[f"block.{NS}.{name}"] = title
    lang[f"itemGroup.{NS}.tab"] = "Domum Ornamentum"

    # The jar's shaped recipe for the cutter (`X / SSS / LLL`).
    files[Path(f"data/{NS}/recipe/architectscutter.json")] = json.dumps({
        "type": "minecraft:crafting_shaped", "category": "equipment",
        "key": {"L": {"tag": "minecraft:logs"}, "S": {"item": "minecraft:stone_slab"},
                "X": {"item": "minecraft:iron_ingot"}},
        "pattern": [" X ", "SSS", "LLL"],
        "result": {"count": 1, "id": f"{NS}:architectscutter"},
    }, indent=2) + "\n"

    # Four of the jar's 82 `domum_ornamentum:architects_cutter` recipes:
    # the paperwall pair (frame + center materials, 6 output) and the pillar
    # pair (one material, 1 output).
    for name, count in [("blockpaperwall", 6), ("blocktiledpaperwall", 6),
                        ("blockpillar", 1), ("blockypillar", 1)]:
        body = {"type": f"{NS}:architects_cutter", "block": f"{NS}:{name}"}
        if count != 1:
            body["count"] = count
        files[Path(f"data/{NS}/recipe/{name}.json")] = json.dumps(body, indent=2) + "\n"

    # Regenerated material tags from the jar inventory. The jar's
    # `#c:stones`/`#c:strings` convention tags do not exist in a vanilla-only
    # Horizon registry, so their vanilla members are listed directly (a
    # dangling tag reference failed the resource pack with "unresolved block
    # tags").
    stones = [
        "minecraft:stone", "minecraft:cobblestone", "minecraft:granite",
        "minecraft:diorite", "minecraft:andesite", "minecraft:deepslate",
        "minecraft:tuff", "minecraft:calcite", "minecraft:dripstone_block",
    ]
    for tag, values in [
        ("default", DEFAULT_MATERIALS),
        ("paper_wall_frame", ["#minecraft:planks", f"#{NS}:default"]),
        ("paper_wall_center", ["#minecraft:planks", *stones, f"#{NS}:default"]),
        ("pillar_materials", ["minecraft:bricks", "minecraft:deepslate",
                              "minecraft:cobbled_deepslate",
                              "minecraft:polished_blackstone",
                              f"#{NS}:default"]),
    ]:
        files[Path(f"data/{NS}/tags/block/{tag}.json")] = json.dumps(
            {"values": values}, indent=2) + "\n"
    files[Path(f"data/{NS}/tags/item/brick_items.json")] = json.dumps(
        {"values": [f"{NS}:blockpaperwall", f"{NS}:blocktiledpaperwall",
                    f"{NS}:blockpillar", f"{NS}:blockypillar"]}, indent=2) + "\n"

    files[Path(f"data/{NS}/horizon/creative_tab/main.json")] = json.dumps({
        "title": f"itemGroup.{NS}.tab",
        "icon": f"{NS}:architectscutter",
        "items": [f"{NS}:{name}" for name, *_ in BLOCKS],
    }, indent=2) + "\n"
    files[Path(f"assets/{NS}/lang/en_us.json")] = json.dumps(lang, indent=2, sort_keys=True) + "\n"
    return files


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    files = build()
    bad = write(files, args.check)
    if args.check:
        print(f"{len(files)} regenerated files, {bad} differing")
    else:
        print(f"{len(files)} regenerated files written, 0 jar-derived bytes")
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
