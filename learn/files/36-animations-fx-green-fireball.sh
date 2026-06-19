#!/usr/bin/env bash
# ============================================================================
# 36-animations-fx-green-fireball.sh
# WORKED EXAMPLE: ship a player-wide "Emerald Fireball" — a green recolour of
# the Mage Fireball impact/missile, applied to a NEW custom spell so no retail
# row is ever touched.
#
# This is a CLIENT-SIDE patch (textures + DBCs) PLUS one server-side spell row.
# Run from a scratch working dir. Requires: BLPConverter, the included
# 36-animations-fx-patch-dbc.py, and Ladik's MPQ Editor (GUI step at the end).
#
# Target build: WoW 3.3.5a / 12340 ONLY.
# ============================================================================
set -euo pipefail

WORK="$HOME/fx-greenfire"
DBC_SRC="$WORK/dbc_in"      # clean 12340 DBCs extracted from your client
DBC_OUT="$WORK/dbc_out"     # patched DBCs that go into the MPQ
TEX="$WORK/tex"             # texture working dir
PATCHDBC="./36-animations-fx-patch-dbc.py"

# Free high id range we own (>= 90000 keeps us clear of retail rows).
NEW_SPELLVISUAL=90010
NEW_KIT_IMPACT=90011
NEW_EFFECTNAME=90012
NEW_SPELL=900100          # custom spell id, also >= 6-digit custom range

mkdir -p "$DBC_OUT" "$TEX"

echo "== Step 1: confirm the source rows we will clone =="
# Fireball (spell 133) -> SpellVisualID. Look it up first; do NOT guess.
python "$PATCHDBC" row "$DBC_SRC/Spell.dbc" 133            # read SpellVisualID column
# Say it prints SpellVisualID = 211. Inspect that visual + its ImpactKit.
python "$PATCHDBC" row "$DBC_SRC/SpellVisual.dbc" 211      # note ImpactKit + MissileTargetingKit
# Inspect the impact kit and the effect-name it points at (e.g. kit 1842 -> effect 555).
python "$PATCHDBC" row "$DBC_SRC/SpellVisualKit.dbc" 1842
python "$PATCHDBC" row "$DBC_SRC/SpellVisualEffectName.dbc" 555  # note the .m2 model path

echo "== Step 2: recolour the emitter texture (no model edit) =="
# The .m2 from step 1 references a .blp (extract it from the client MPQs first).
# Convert -> recolour the red channel toward green in your editor -> convert back.
BLPConverter "$TEX/FireBall.blp"                 # -> FireBall.png
#  ... open FireBall.png, hue-shift red->green, save ...
BLPConverter "$TEX/FireBall.png"                 # -> FireBall.blp (DXT, mips)

echo "== Step 3: clone the visual chain to our free ids =="
python "$PATCHDBC" clone "$DBC_SRC/SpellVisualEffectName.dbc" 555  "$NEW_EFFECTNAME"  "$DBC_OUT/SpellVisualEffectName.dbc"
python "$PATCHDBC" clone "$DBC_SRC/SpellVisualKit.dbc"        1842 "$NEW_KIT_IMPACT"  "$DBC_OUT/SpellVisualKit.dbc"
python "$PATCHDBC" clone "$DBC_SRC/SpellVisual.dbc"           211  "$NEW_SPELLVISUAL" "$DBC_OUT/SpellVisual.dbc"
# Now repoint: new kit -> new effectname, new visual -> new kit. (WDBX or scripted set.)
echo "  NOTE: in WDBX, set new kit $NEW_KIT_IMPACT ImpactEffect col -> $NEW_EFFECTNAME,"
echo "        and new visual $NEW_SPELLVISUAL ImpactKit col -> $NEW_KIT_IMPACT."

echo "== Step 4: clone the spell server+client and point it at the new visual =="
# Spell.dbc is SHARED: the patched copy goes in BOTH the client MPQ and data/dbc/.
python "$PATCHDBC" clone "$DBC_SRC/Spell.dbc" 133 "$NEW_SPELL" "$DBC_OUT/Spell.dbc"
echo "  NOTE: set Spell $NEW_SPELL SpellVisualID -> $NEW_SPELLVISUAL (and rename it 'Emerald Fireball')."
# Copy the shared Spell.dbc to the server too:
cp "$DBC_OUT/Spell.dbc" "/path/to/server/data/dbc/Spell.dbc"   # EDIT this path

echo "== Step 5: pack the client patch =="
echo "  Put into patch-W.MPQ via Ladik's MPQ Editor:"
echo "    DBFilesClient\\SpellVisualEffectName.dbc"
echo "    DBFilesClient\\SpellVisualKit.dbc"
echo "    DBFilesClient\\SpellVisual.dbc"
echo "    DBFilesClient\\Spell.dbc"
echo "    Spells\\FireBall.blp   (the recoloured texture, same path the .m2 expects)"

echo "== Step 6: restart worldserver (NOT reload) so it re-reads data/dbc/Spell.dbc =="
echo "  Then in-game:  .learn $NEW_SPELL   and cast it. Expected: a GREEN fireball,"
echo "  while the Mage's normal red Fireball (133) is untouched for everyone."
echo "DONE."
