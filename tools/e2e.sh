#!/usr/bin/env bash
# In-game check for Domum Ornamentum slice 1 (Architect's Cutter).
#
# One offscreen launch in The End on a stone floor:
#   1. the cutter's shaped recipe (iron ingot / 3 stone slabs / 3 logs) crafts
#      `domum_ornamentum:architectscutter` in a real 3x3 crafting table, with
#      all ingredients consumed;
#   2. the jar's `domum_ornamentum:architects_cutter` recipe kind cuts a
#      paperwall from oak planks (frame) + stone (center) for 6 outputs, carrying
#      both source materials in the stack's `domum_ornamentum:texture_data`
#      component; the cutter is returned as a remainder and materials consumed;
#   3. the same kind cuts a pillar from bricks for 1 output with a one-slot
#      texture record;
#   4. controls that must craft nothing: dirt (outside every pillar material
#      tag) with the cutter, and a single oak plank (paperwall needs frame and
#      center);
#   5. the cutter and the paperwall place and read back by their own ids;
#   6. when SHOT_DIR is set, a frame of the placed cutter + paperwall is
#      captured in the same default leg for read-open visual verification.
#
# SELFTEST=1 inverts assertion 2's output count (expects 4, never 6) and prints
# `FAIL: (selftest, must fail)` before exiting 1, proving the scenario can fail.
#
# Hosted env: GAME, CTL, RES, SOCK, E2E_TMP, SHOT_DIR, LOG, SELFTEST.
set -Eeuo pipefail
export LC_ALL=C

PORT=${PORT:-$(cd "$(dirname "$0")/.." && pwd)}
CLONE=${CAMPAIGN_ROOT:-$(cd "$PORT/../../.." && pwd)}
CTL=${CTL:-$CLONE/ports/_shared/bin/horizon-ee172b7/horizon-ctl}
GAME=${GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.4.1}}
SOCK=${SOCK:-/tmp/opencode/domum_ornamentum-e2e.sock}
E2E_TMP=${E2E_TMP:-/tmp/opencode}
SHOT_DIR=${SHOT_DIR:-}
SELFTEST=${SELFTEST:-0}
WORLD=DomumOrnamentumE2E

[ -n "$GAME" ] || { echo "GAME is required (launcher-built horizon-client carrying this package)" >&2; exit 2; }
[ -x "$CTL" ] || { echo "missing horizon-ctl: $CTL" >&2; exit 2; }
mkdir -p "$E2E_TMP"

SCRATCH=$(mktemp -d "$E2E_TMP/domum-home.XXXXXX")
LOG=${LOG:-$SCRATCH/e2e-transcript.log}
: > "$LOG"
exec > >(tee -a "$LOG") 2>&1

ctl() { "$CTL" --socket "$SOCK" "$@"; }
say() { echo "$*"; }
fail() { echo "FAIL: $*"; exit 1; }
pass() { echo "PASS: $*"; }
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
    export HORIZON_HOME="$SCRATCH/home" XDG_DATA_HOME="$SCRATCH/data" XDG_CONFIG_HOME="$SCRATCH/config"
    local out
    if ! out=$(ctl launch --game "$GAME" --world "$WORLD" --seed 20261105 --creative --offscreen --wait \
        --resources "$RES" 2>&1); then
        echo "$out" | tail -40
        fail "launch refused"
    fi
    ctl wait-ready 180 >/dev/null || fail "game never became ready"
    ctl wait 30 >/dev/null
    say "launch: $(tr -d '\n' <<<"$out" | cut -c1-160)"
}

state_slot() { # state_slot SLOT
    ctl screen | jq -c --argjson s "$1" '([.slots[] | select(.slot == $s)][0]) // {slot:$s,item:null,count:0}'
}
grid_put() { # grid_put ITEM SLOT
    local item=$1 target=$2 slot
    slot=$(ctl screen | jq -r --arg i "$item" '[.slots[] | select(.item == $i)][0].slot // empty')
    [ -n "$slot" ] || fail "no $item in inventory to place in grid $target"
    ctl click-slot "$slot" >/dev/null
    ctl wait 1 >/dev/null
    ctl click-slot "$target" >/dev/null
    ctl wait 2 >/dev/null
}
clear_table() { # clear_table X Y Z
    ctl close >/dev/null 2>&1 || true
    ctl wait 3 >/dev/null
    ctl command "clear @s" >/dev/null
    ctl setblock "$1" "$2" "$3" minecraft:air >/dev/null
    ctl setblock "$1" "$2" "$3" minecraft:crafting_table >/dev/null
    ctl wait 3 >/dev/null
    ctl command "tp @s $(($1 - 1)).5 $2 $(($3 + 2)).5" >/dev/null
    ctl wait 4 >/dev/null
    ctl interact "$1" "$2" "$3" >/dev/null
    ctl wait 6 >/dev/null
    ctl screen | jq -e '.slots' >/dev/null || fail "crafting table did not open"
}
info_lines() {
    ctl chat "/domum_ornamentum info" >/dev/null
    ctl wait 3 >/dev/null
    ctl messages 30 | jq -r '.chat[]' | grep 'domum_ornamentum:' || true
}

launch
say "phase: arena"
ctl command "execute in minecraft:the_end run tp @s 40.5 64 3.5" >/dev/null
ctl wait 8 >/dev/null
for x in $(seq 36 48); do
    for z in $(seq 0 8); do
        ctl setblock "$x" 63 "$z" minecraft:stone >/dev/null
    done
done
ctl wait 4 >/dev/null

# 1. The cutter's own shaped recipe in a real 3x3 table.
say "phase: cutter-shaped-recipe"
clear_table 42 64 3
for item in "minecraft:iron_ingot:1" "minecraft:stone_slab:3" "minecraft:oak_log:3"; do
    ctl give "${item%:*}" "${item##*:}" >/dev/null
done
ctl wait 4 >/dev/null
grid_put "minecraft:iron_ingot" 101
grid_put "minecraft:stone_slab" 103
grid_put "minecraft:stone_slab" 104
grid_put "minecraft:stone_slab" 105
grid_put "minecraft:oak_log" 106
grid_put "minecraft:oak_log" 107
grid_put "minecraft:oak_log" 108
res=$(state_slot 200)
say "cutter recipe result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "domum_ornamentum:architectscutter" ] \
    || fail "cutter shaped recipe did not yield the cutter"
[ "$(jq -r '.count // 0' <<<"$res")" = "1" ] || fail "cutter shaped recipe yield != 1"
ctl click-slot 200 >/dev/null
ctl wait 3 >/dev/null
for s in 101 103 104 105 106 107 108; do
    [ "$(state_slot "$s" | jq -r '.item // empty')" = "" ] || fail "ingredient in grid slot $s was not consumed"
done
pass "cutter-shaped-recipe"

# 2. Paperwall via the mod's own `architects_cutter` recipe kind.
say "phase: paperwall-cut"
clear_table 42 64 3
for item in "domum_ornamentum:architectscutter:1" "minecraft:oak_planks:1" "minecraft:stone:1"; do
    ctl give "${item%:*}" "${item##*:}" >/dev/null
done
ctl wait 4 >/dev/null
grid_put "domum_ornamentum:architectscutter" 100
grid_put "minecraft:oak_planks" 101
grid_put "minecraft:stone" 102
res=$(state_slot 200)
say "paperwall result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "domum_ornamentum:blockpaperwall" ] \
    || fail "cutter recipe did not yield the paperwall"
want_count=6
[ "$SELFTEST" = "1" ] && want_count=4
got_count=$(jq -r '.count // 0' <<<"$res")
if [ "$got_count" != "$want_count" ]; then
    [ "$SELFTEST" = "1" ] && fail "(selftest, must fail) paperwall output count $got_count, expected inversion $want_count"
    fail "paperwall output count $got_count, want $want_count"
fi
ctl click-slot 200 >/dev/null
ctl wait 4 >/dev/null
[ "$(state_slot 100 | jq -r '.item // empty')" = "domum_ornamentum:architectscutter" ] \
    || fail "cutter was not returned as a crafting remainder"
[ "$(state_slot 101 | jq -r '.item // empty')" = "" ] || fail "frame material was not consumed"
[ "$(state_slot 102 | jq -r '.item // empty')" = "" ] || fail "center material was not consumed"
info=$(info_lines)
say "inventory readout: $info"
echo "$info" | grep -q "id=domum_ornamentum:blockpaperwall" || fail "crafted paperwall absent from inventory"
echo "$info" | grep -q "count=$want_count" || fail "crafted paperwall count wrong in inventory"
echo "$info" | grep -q "paper_wall_frame=minecraft:oak_planks" || fail "frame material missing from texture_data component"
echo "$info" | grep -q "paper_wall_center=minecraft:stone" || fail "center material missing from texture_data component"
pass "paperwall-cut"

# 3. Pillar via the same recipe kind, one material slot.
say "phase: pillar-cut"
clear_table 42 64 3
for item in "domum_ornamentum:architectscutter:1" "minecraft:bricks:1"; do
    ctl give "${item%:*}" "${item##*:}" >/dev/null
done
ctl wait 4 >/dev/null
grid_put "domum_ornamentum:architectscutter" 100
grid_put "minecraft:bricks" 101
res=$(state_slot 200)
say "pillar result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "domum_ornamentum:blockpillar" ] || fail "pillar cut did not yield the pillar"
[ "$(jq -r '.count // 0' <<<"$res")" = "1" ] || fail "pillar cut count != 1"
ctl click-slot 200 >/dev/null
ctl wait 4 >/dev/null
info=$(info_lines)
echo "$info" | grep -q "id=domum_ornamentum:blockpillar" || fail "crafted pillar absent from inventory"
echo "$info" | grep -q "pillar_materials=minecraft:bricks" || fail "pillar material missing from texture_data component"
pass "pillar-cut"

# 4. Negative controls that must craft nothing.
say "phase: negative-controls"
clear_table 42 64 3
ctl give domum_ornamentum:architectscutter 1 >/dev/null
ctl give minecraft:dirt 1 >/dev/null
ctl wait 4 >/dev/null
grid_put "domum_ornamentum:architectscutter" 100
grid_put "minecraft:dirt" 101
res=$(state_slot 200)
say "dirt control result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "" ] || fail "dirt (outside pillar tag) was accepted"
clear_table 42 64 3
ctl give domum_ornamentum:architectscutter 1 >/dev/null
ctl give minecraft:oak_planks 1 >/dev/null
ctl wait 4 >/dev/null
grid_put "domum_ornamentum:architectscutter" 100
grid_put "minecraft:oak_planks" 101
res=$(state_slot 200)
say "one-material control result: $res"
[ "$(jq -r '.item // empty' <<<"$res")" = "" ] || fail "one material was accepted for a two-slot paperwall"
pass "negative-controls"

# 5. Place both blocks and read them back.
say "phase: place-and-readback"
ctl close >/dev/null 2>&1 || true
ctl wait 3 >/dev/null
ctl give domum_ornamentum:architectscutter 1 >/dev/null
ctl give domum_ornamentum:blockpaperwall 1 >/dev/null
ctl wait 4 >/dev/null
ctl place 40 64 3 --item domum_ornamentum:architectscutter >/dev/null || fail "cutter did not place"
ctl place 41 64 3 --item domum_ornamentum:blockpaperwall >/dev/null || fail "paperwall did not place"
ctl wait 4 >/dev/null
b1=$(ctl block 40 64 3 | jq -r '.block // .state // empty')
b2=$(ctl block 41 64 3 | jq -r '.block // .state // empty')
say "placed blocks: cutter=$b1 paperwall=$b2"
echo "$b1" | grep -q "domum_ornamentum:architectscutter" || fail "cutter block readback wrong"
echo "$b2" | grep -q "domum_ornamentum:blockpaperwall" || fail "paperwall block readback wrong"

# 6. Screenshot in the same default e2e leg.
if [ -n "$SHOT_DIR" ]; then
    mkdir -p "$SHOT_DIR"
    ctl command "tp @s 40.5 66 6.5" >/dev/null
    ctl wait 5 >/dev/null
    for _ in 1 2 3; do
        ctl screenshot "$SHOT_DIR/cutter-paperwall.png" >/dev/null 2>&1 || true
        [ -s "$SHOT_DIR/cutter-paperwall.png" ] && break
        ctl wait 4 >/dev/null
    done
    [ -s "$SHOT_DIR/cutter-paperwall.png" ] || fail "ctl screenshot wrote no frame"
    say "screenshot: $SHOT_DIR/cutter-paperwall.png ($(stat -c %s "$SHOT_DIR/cutter-paperwall.png") bytes)"
fi
pass "all-slice-1-assertions"
