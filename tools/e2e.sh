#!/usr/bin/env bash
# In-game check for Domum Ornamentum slice 1 (Architect's Cutter).
#
# One offscreen creative launch on a stone platform at y=100 in the Overworld:
#   1. the cutter's shaped recipe (iron ingot / 3 stone slabs / 3 logs) crafts
#      `domum_ornamentum:architectscutter` in a real 3x3 crafting table, and the
#      seven ingredients are consumed;
#   2. the jar's `domum_ornamentum:architects_cutter` recipe kind cuts a paperwall
#      from oak planks (frame) + stone (center) for 6 outputs, carrying both
#      source materials in the stack's `domum_ornamentum:texture_data` component;
#      the cutter returns to its grid cell as a crafting remainder and both
#      materials are consumed;
#   3. the same kind cuts a pillar from bricks for 1 output, carrying
#      `pillar_materials=minecraft:bricks`;
#   4. controls that must craft nothing: dirt (outside the pillar tag) with the
#      cutter, and a single oak plank (paperwall needs frame and center);
#   5. the cutter and the paperwall place and read back by their own ids;
#   6. when SHOT_DIR is set, a frame of the placed cutter + paperwall is
#      captured in the same default leg for read-open visual verification.
#
# SELFTEST=1 inverts assertion 2's output count (expects 4, never 6), prints
# `FAIL: (selftest, must fail) ...` and exits 1, proving the scenario can fail.
#
# Hosted env: GAME, CTL, RES, SOCK, E2E_TMP, SHOT_DIR, SELFTEST. The package is
# one flat native `.hmod`, so GAME must be the launcher build carrying it.
set -Eeuo pipefail
export LC_ALL=C

PORT=${PORT:-$(cd "$(dirname "$0")/.." && pwd)}
CLONE=${CAMPAIGN_ROOT:-$(cd "$PORT/../../.." && pwd)}
CTL=${CTL:-$CLONE/ports/_shared/bin/horizon-ee172b7/horizon-ctl}
GAME=${GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.4.1}}
SOCK=${SOCK:-/tmp/opencode/domum_ornamentum-e2e.sock}
SHOT_DIR=${SHOT_DIR:-}
SELFTEST=${SELFTEST:-0}
WORLD=DomumOrnamentumE2E

CUTTER=domum_ornamentum:architectscutter
PAPERWALL=domum_ornamentum:blockpaperwall
TILEDWALL=domum_ornamentum:blocktiledpaperwall
PILLAR=domum_ornamentum:blockpillar
YPILLAR=domum_ornamentum:blockypillar

[ -n "$GAME" ] || { echo "GAME is required (the launcher-built horizon-client carrying this package)" >&2; exit 2; }
[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 2; }
mkdir -p "${E2E_TMP:-/tmp/opencode}"

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}/domum-home.XXXXXX")

ctl() { "$CTL" --socket "$SOCK" "$@"; }
say() { echo "== $* =="; }
fail() {
    echo "FAIL: $*" >&2
    local lg
    for lg in "${SOCK%.sock}.log" "${SOCK}.log"; do
        if [ -f "$lg" ]; then
            echo "--- game log errors ($lg) ---" >&2
            grep -iE "panic|error|exception|refus|Horizon: mod|content not loaded|unknown item|not loaded|unresolved" "$lg" | tail -60 >&2 || true
            break
        fi
    done
    exit 1
}
cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    rm -rf "$SCRATCH" 2>/dev/null || true
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() {
    rm -f "$SOCK"
    cd "$SCRATCH"
    local out
    if ! out=$("$CTL" --socket "$SOCK" launch --game "$GAME" --world "$WORLD" --seed 20261105 \
        --creative --offscreen --wait --game-dir "$SCRATCH/game" --resources "$RES" 2>&1); then
        echo "$out" | tail -3
        local lg
        for lg in "${SOCK%.sock}.log" "${SOCK}.log"; do
            if [ -f "$lg" ]; then
                echo "--- game log key lines ($lg) ---"
                grep -iE "Horizon: mod|content not loaded|content from|unknown item|unresolved|not a block|is not an item|refused|crash|panic" "$lg" | tail -120 || true
                break
            fi
        done
        echo "--- installed native package ($(dirname "$GAME")/horizon-native-mods) ---"
        find "$(dirname "$GAME")/horizon-native-mods" -maxdepth 6 -type f 2>/dev/null | sed "s#$(dirname "$GAME")/##" | sort | head -40
        local ov
        for ov in "$SCRATCH"/game/.horizon-cache/mod-content/*/items.json \
                  "$SCRATCH"/game/.horizon-cache/mod-content/*/command-registries.json; do
            if [ -f "$ov" ]; then
                echo "--- overlay $(basename "$(dirname "$ov")")/$(basename "$ov") domum ids: $(grep -o 'domum_ornamentum:[a-z_]*' "$ov" | sort -u | tr '\n' ' ')"
            fi
        done
        fail "the game did not launch"
    fi
    ctl wait-ready 180 >/dev/null || fail "the game never became ready"
    ctl wait 30 >/dev/null
}

count_item() { # count_item ITEM: total count of ITEM in the player's inventory
    ctl inventory | jq -r --arg i "$1" \
        '[((.hotbar // [])[] | select(.item == $i) | .count), ((.main // [])[] | select(.item == $i) | .count)] | add // 0'
}
screen_slot() { # screen_slot SLOT: the open screen's slot object
    ctl screen | jq -c --argjson s "$1" \
        '([.slots[] | select(.slot == $s)][0]) // {slot: $s, item: null}'
}
open_table() { # open_table GIVE_ITEM [COUNT]: reset and open the crafting table at CTX CY CTZ
    ctl close >/dev/null 2>&1 || true
    ctl wait 3 >/dev/null
    ctl command "clear @s" >/dev/null
    ctl setblock "$CTX" "$CY" "$CTZ" minecraft:air >/dev/null
    ctl setblock "$CTX" "$CY" "$CTZ" minecraft:crafting_table >/dev/null
    ctl wait 3 >/dev/null
    ctl command "tp @s $((CTX - 1)).5 $CY $((CTZ)).5" >/dev/null
    ctl wait 4 >/dev/null
    ctl give "$1" "${2:-1}" >/dev/null || fail "cannot give $1"
    ctl wait 3 >/dev/null
    local i n
    for i in 1 2 3 4 5; do
        ctl interact "$CTX" "$CY" "$CTZ" >/dev/null || true
        ctl wait 4 >/dev/null
        n=$(ctl screen 2>/dev/null | jq -r '.slots // [] | length' 2>/dev/null || echo 0)
        n=${n:-0}
        [ "$n" -gt 0 ] && return 0
        ctl wait 4 >/dev/null
    done
    fail "the crafting table opened no screen: $(ctl screen | jq -c '{screen, title}')"
}
place_items() { # place_items ITEM TARGET_SLOT...: right-click one item into each grid slot
    local item=$1 slot
    shift
    slot=$(ctl screen | jq -r --arg i "$item" \
        '[.slots[] | select(.item == $i and .slot < 100)][0].slot // empty')
    [ -n "$slot" ] || fail "no $item in the inventory: $(ctl screen | jq -c '[.slots[] | select(.item != null)]')"
    ctl click-slot "$slot" >/dev/null || fail "cannot pick up $item from slot $slot"
    ctl wait 1 >/dev/null
    local target
    for target in "$@"; do
        ctl click-slot "$target" right >/dev/null || fail "cannot place $item into grid slot $target"
        ctl wait 1 >/dev/null
    done
    ctl click-slot "$slot" >/dev/null 2>&1 || true
    ctl wait 2 >/dev/null
}
take_result() { # take_result: click the result slot, then deposit the cursor in slot 9
    ctl click-slot 200 >/dev/null || fail "cannot click the crafting result"
    ctl wait 3 >/dev/null
    ctl click-slot 9 >/dev/null || fail "cannot deposit the crafted stack"
    ctl wait 3 >/dev/null
}
info_reply() { # info_reply PATTERN...: type /domum_ornamentum info and assert every pattern
    local before got pat
    before=$(ctl events | jq -r '.last // 0')
    ctl chat "/domum_ornamentum info" >/dev/null
    ctl wait 4 >/dev/null
    got=$(ctl events --since "$before" | jq -r \
        '[.events[]? | select(.event == "chat") | .text] | join(" / ")')
    echo "  /domum_ornamentum info -> $got"
    for pat in "$@"; do
        case "$got" in
            *"$pat"*) ;;
            *) fail "expected '$pat' in the info reply, got '$got'" ;;
        esac
    done
}

launch

say "an Overworld stone platform at y=100"
PX=$(ctl state | jq -r '.player.position[0]' | cut -d. -f1)
PZ=$(ctl state | jq -r '.player.position[2]' | cut -d. -f1)
ctl command "fill $((PX - 10)) 100 $((PZ - 10)) $((PX + 10)) 100 $((PZ + 10)) minecraft:stone" >/dev/null
ctl command "fill $((PX - 10)) 101 $((PZ - 10)) $((PX + 10)) 112 $((PZ + 10)) minecraft:air" >/dev/null
ctl command "gamerule spawn_mobs false" >/dev/null
ctl command "gamerule spawn_monsters false" >/dev/null
ctl command "tp @s $PX.5 101 $((PZ + 3)).5" >/dev/null
ctl wait 10 >/dev/null
ctl command "kill @e[type=!minecraft:player]" >/dev/null || true
ctl wait 6 >/dev/null

CTX=$((PX - 5))
CY=101
CTZ=$((PZ - 2))

say "phase 1: the cutter's shaped recipe in a real crafting table"
open_table "minecraft:iron_ingot" 1
ctl give minecraft:stone_slab 3 >/dev/null
ctl give minecraft:oak_log 3 >/dev/null
ctl wait 4 >/dev/null
place_items minecraft:iron_ingot 101
place_items minecraft:stone_slab 103 104 105
place_items minecraft:oak_log 106 107 108
res=$(screen_slot 200)
echo "  shaped recipe result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "$CUTTER" ] || fail "the cutter's shaped recipe made $res"
[ "$(jq -r '.count // 0' <<<"$res")" = "1" ] || fail "the cutter's shaped recipe count is not 1: $res"
take_result
ctl close >/dev/null 2>&1 || true
ctl wait 3 >/dev/null
[ "$(count_item "$CUTTER")" -ge 1 ] || fail "the crafted cutter is not in the inventory: $(ctl inventory | jq -c '{hotbar,main}')"
for leftover in minecraft:iron_ingot minecraft:stone_slab minecraft:oak_log; do
    [ "$(count_item "$leftover")" = 0 ] || fail "$leftover was not consumed by the cutter recipe ($(count_item "$leftover") left)"
done
echo "  crafted $CUTTER reached the inventory; iron ingot, 3 slabs and 3 logs consumed"

say "phase 2: the jar's architects_cutter recipe cuts a paperwall (frame + center -> 6)"
open_table "$CUTTER" 1
ctl give minecraft:oak_planks 1 >/dev/null
ctl give minecraft:stone 1 >/dev/null
ctl wait 4 >/dev/null
place_items "$CUTTER" 100
place_items minecraft:oak_planks 101
place_items minecraft:stone 102
res=$(screen_slot 200)
echo "  paperwall cut result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "$PAPERWALL" ] || fail "the architects_cutter recipe made $res, expected $PAPERWALL"
want_count=6
[ "$SELFTEST" = "1" ] && want_count=4
got_count=$(jq -r '.count // 0' <<<"$res")
if [ "$got_count" != "$want_count" ]; then
    if [ "$SELFTEST" = "1" ]; then
        fail "(selftest, must fail) paperwall output count was $got_count, inverted expectation $want_count"
    fi
    fail "the paperwall cut made $got_count, expected $want_count"
fi
take_result
[ "$(screen_slot 100 | jq -r '.item // empty')" = "$CUTTER" ] || fail "the cutter was not returned to its grid cell: $(screen_slot 100)"
[ "$(screen_slot 101 | jq -r '.item // empty')" = "" ] || fail "the frame material stayed in grid slot 101: $(screen_slot 101)"
[ "$(screen_slot 102 | jq -r '.item // empty')" = "" ] || fail "the center material stayed in grid slot 102: $(screen_slot 102)"
ctl close >/dev/null 2>&1 || true
ctl wait 3 >/dev/null
[ "$(count_item "$PAPERWALL")" = "$want_count" ] || fail "the crafted paperwall count in the inventory is $(count_item "$PAPERWALL"), expected $want_count"
info_reply "id=$PAPERWALL count=$want_count" "paper_wall_frame=minecraft:oak_planks" "paper_wall_center=minecraft:stone"
echo "  paperwall count=$want_count, cutter returned as remainder, materials consumed, both materials in texture_data"

say "phase 3: the same kind cuts a pillar (bricks -> 1)"
open_table "$CUTTER" 1
ctl give minecraft:bricks 1 >/dev/null
ctl wait 4 >/dev/null
place_items "$CUTTER" 100
place_items minecraft:bricks 101
res=$(screen_slot 200)
echo "  pillar cut result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "$PILLAR" ] || fail "the pillar cut made $res, expected $PILLAR"
[ "$(jq -r '.count // 0' <<<"$res")" = "1" ] || fail "the pillar cut count is not 1: $res"
take_result
ctl close >/dev/null 2>&1 || true
ctl wait 3 >/dev/null
[ "$(count_item "$PILLAR")" = 1 ] || fail "the crafted pillar is not in the inventory: $(ctl inventory | jq -c '{hotbar,main}')"
[ "$(count_item minecraft:bricks)" = 0 ] || fail "the pillar recipe did not consume the bricks"
info_reply "id=$PILLAR count=1" "pillar_materials=minecraft:bricks"
echo "  pillar count=1, bricks consumed, pillar_materials component recorded"

say "phase 4: negative controls that must craft nothing"
open_table "$CUTTER" 1
ctl give minecraft:dirt 1 >/dev/null
ctl wait 4 >/dev/null
place_items "$CUTTER" 100
place_items minecraft:dirt 101
res=$(screen_slot 200)
echo "  cutter + dirt result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "" ] || fail "dirt (outside the pillar material tag) was accepted: $res"
open_table "$CUTTER" 1
ctl give minecraft:oak_planks 1 >/dev/null
ctl wait 4 >/dev/null
place_items "$CUTTER" 100
place_items minecraft:oak_planks 101
res=$(screen_slot 200)
echo "  cutter + one plank result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "" ] || fail "one plank (missing paperwall center) was accepted: $res"
ctl close >/dev/null 2>&1 || true
ctl wait 3 >/dev/null
echo "  dirt and one-plank controls left the result slot empty"

say "phase 5: the cutter and the paperwall place and read back"
ctl command "clear @s" >/dev/null
ctl give "$CUTTER" 1 >/dev/null || fail "cannot give $CUTTER"
ctl give "$PAPERWALL" 1 >/dev/null || fail "cannot give $PAPERWALL"
ctl command "tp @s $((PX - 1)).5 101 $((PZ + 2)).5" >/dev/null
ctl wait 4 >/dev/null
ctl look 180 0 >/dev/null 2>&1 || true
ctl select "$CUTTER" >/dev/null || fail "cannot select $CUTTER in the hotbar"
ctl wait 2 >/dev/null
ctl place $((PX - 1)) 101 "$PZ" --item "$CUTTER" >/dev/null || fail "cannot place $CUTTER"
ctl wait 4 >/dev/null
ctl select "$PAPERWALL" >/dev/null || fail "cannot select $PAPERWALL in the hotbar"
ctl wait 2 >/dev/null
ctl place $((PX - 2)) 101 "$PZ" --item "$PAPERWALL" >/dev/null || fail "cannot place $PAPERWALL"
ctl wait 4 >/dev/null
b1=$(ctl block $((PX - 1)) 101 "$PZ" | jq -r '.block // empty')
b2=$(ctl block $((PX - 2)) 101 "$PZ" | jq -r '.block // empty')
echo "  placed blocks: cutter=$b1 paperwall=$b2"
[ "$b1" = "$CUTTER" ] || fail "the placed cutter block reads $b1, expected $CUTTER"
[ "$b2" = "$PAPERWALL" ] || fail "the placed paperwall block reads $b2, expected $PAPERWALL"

say "phase 6: screenshot of the placed blocks in the same default leg"
if [ -n "$SHOT_DIR" ]; then
    mkdir -p "$SHOT_DIR"
    ctl look-at-block $((PX - 1)) 101 "$PZ" >/dev/null 2>&1 || ctl look 180 20 >/dev/null 2>&1 || true
    ctl wait 4 >/dev/null
    for _ in 1 2 3; do
        ctl screenshot "$SHOT_DIR/cutter-paperwall.png" >/dev/null 2>&1 || true
        [ -s "$SHOT_DIR/cutter-paperwall.png" ] && break
        ctl wait 4 >/dev/null
    done
    [ -s "$SHOT_DIR/cutter-paperwall.png" ] || fail "ctl screenshot wrote no frame"
    echo "  screenshot: $SHOT_DIR/cutter-paperwall.png ($(stat -c %s "$SHOT_DIR/cutter-paperwall.png") bytes)"
fi
echo "PASS: domum_ornamentum slice 1 crafted the cutter and cut paper walls and pillars via the jar's architects_cutter recipe kind with the cutter returned as remainder, refused dirt/one-plank controls, recorded texture components, and placed both blocks"
