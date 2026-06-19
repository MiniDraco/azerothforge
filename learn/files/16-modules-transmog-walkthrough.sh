#!/usr/bin/env bash
# =============================================================================
# 16-modules-transmog-walkthrough.sh
# Complete, start-to-finish install of mod-transmog on AzerothCore 3.3.5a.
# Covers BOTH Docker and source builds, the conf edit, and in-game verification.
# Run the block that matches YOUR install. Lines starting with #>> are things
# you do in-game or in a SQL client, not in this shell.
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# 0. Decide where your repo is. Adjust this to your actual path.
# -----------------------------------------------------------------------------
AC_ROOT="$HOME/azerothcore-wotlk"          # the cloned core repo
INSTALL_PREFIX="$HOME/azeroth-server"       # source builds only (CMAKE_INSTALL_PREFIX)

cd "$AC_ROOT/modules"

# -----------------------------------------------------------------------------
# 1. CLONE  — pin a tag/commit so an upstream change can't surprise you.
#    (Transmog has no version tags; pin a commit instead with: git checkout <sha>)
# -----------------------------------------------------------------------------
git clone https://github.com/azerothcore/mod-transmog.git
# Optional but recommended — pin it:
# (cd mod-transmog && git checkout <known-good-commit-sha>)


# =============================================================================
# 2A. REBUILD — DOCKER PATH
# =============================================================================
cd "$AC_ROOT"
docker compose up -d --build        # --build re-runs CMake (finds the folder) AND rebuilds the image
# SQL auto-imports on boot. Config lives in env/dist/etc/modules/ inside the repo,
# already populated from the .conf.dist. Edit transmog.conf there, then:
# docker compose restart ac-worldserver


# =============================================================================
# 2B. REBUILD — SOURCE PATH  (skip if you used Docker above)
# =============================================================================
cd "$AC_ROOT/build"
# MUST re-run cmake — plain `make` will NOT discover the new module folder:
cmake ../ -DCMAKE_INSTALL_PREFIX="$INSTALL_PREFIX" -DSCRIPTS=static -DMODULES=static
make -j "$(nproc)"          # on a 2 GB box use -j2 or even -j1 to avoid OOM-kill
make install

# 3. CONFIG — copy the dist file, then edit it
cp "$INSTALL_PREFIX/etc/modules/transmog.conf.dist" \
   "$INSTALL_PREFIX/etc/modules/transmog.conf"

# Key toggles in transmog.conf (defaults shown — they are sensible, change if you like):
#   Transmogrification.Enable                = 1   # master on/off
#   Transmogrification.RequireToken          = 0   # 1 = charge an item token per transmog
#   Transmogrification.TokenEntry            = 49426 # Emblem of Frost, only if RequireToken=1
#   Transmogrification.TokenAmount           = 1
#   Transmogrification.AllowMixedArmorTypes  = 0   # 1 = mog plate onto cloth, etc.
#   Transmogrification.AllowMixedWeaponTypes = 0
#   Transmogrification.IgnoreReqClass        = 0
# Then start/restart the worldserver so it picks up the module + conf.


# =============================================================================
# 4. VERIFY IT APPLIED  — run in your SQL client against acore_world
# =============================================================================
#>> SELECT * FROM acore_world.updates WHERE name LIKE '%transmog%';      -- rows = SQL applied
#>> SELECT entry,name FROM acore_world.creature_template WHERE entry=190010; -- the transmog NPC

# =============================================================================
# 5. VERIFY IN-GAME  (the payoff)
# =============================================================================
# Worldserver console on boot should print:  "Loading Transmogrification..."
#
# In-game as any player:
#   1. Travel to Ironforge / Stormwind (Alliance) or Orgrimmar / Undercity (Horde) —
#      the transmog NPC is spawned there by the module's SQL.
#      (Or, as a GM, summon it:  .npc add 190010 )
#   2. Talk to the NPC -> "Transmogrify" gossip.
#   3. Put a plain weapon in the slot, choose a fancy appearance you own -> Apply.
#   4. RESULT: the weapon's STATS are unchanged but its MODEL is now the fancy one.
#
# Done. The feature is live for every player on the realm.
