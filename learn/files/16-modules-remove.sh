#!/usr/bin/env bash
# =============================================================================
# 16-modules-remove.sh
# How to CLEANLY REMOVE an AzerothCore module. Removing is NOT just deleting the
# folder — the C++ is compiled INTO the worldserver, so you must rebuild, and
# the module's SQL/tables stay in your DB unless you drop them yourself.
# =============================================================================
set -euo pipefail

AC_ROOT="$HOME/azerothcore-wotlk"
INSTALL_PREFIX="$HOME/azeroth-server"
MODULE="mod-transmog"          # change to the module you are removing

# -----------------------------------------------------------------------------
# 1. Remove the module folder
# -----------------------------------------------------------------------------
rm -rf "$AC_ROOT/modules/$MODULE"

# -----------------------------------------------------------------------------
# 2. REBUILD so the binary no longer contains the module's code
# -----------------------------------------------------------------------------
# Docker:
#   cd "$AC_ROOT" && docker compose up -d --build
# Source (MUST re-run cmake so it re-scans modules/):
cd "$AC_ROOT/build"
cmake ../ -DCMAKE_INSTALL_PREFIX="$INSTALL_PREFIX" -DSCRIPTS=static -DMODULES=static
make -j "$(nproc)"
make install

# -----------------------------------------------------------------------------
# 3. (Optional) remove the leftover config so it can't confuse a future build
# -----------------------------------------------------------------------------
rm -f "$INSTALL_PREFIX/etc/modules/transmog.conf" \
      "$INSTALL_PREFIX/etc/modules/transmog.conf.dist"

# -----------------------------------------------------------------------------
# 4. The DATABASE IS NOT TOUCHED by removal. The module's tables, NPCs and the
#    rows in `updates` REMAIN. AzerothCore does NOT auto-roll-back SQL.
#    If you want a truly clean DB you must drop them by hand, e.g.:
#
#>> DROP TABLE IF EXISTS acore_characters.custom_transmogrification;
#>> DELETE FROM acore_world.creature WHERE id1 = 190010;          -- the spawned NPC
#>> DELETE FROM acore_world.creature_template WHERE entry = 190010;
#>> DELETE FROM acore_world.updates WHERE name LIKE '%transmog%'; -- so a reinstall re-applies SQL
#
#    Leaving the tables is harmless if you might reinstall later. Drop them only
#    if you want the DB pristine.
# -----------------------------------------------------------------------------
echo "Module $MODULE removed and worldserver rebuilt. DB tables left intact (see step 4)."
