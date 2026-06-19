# =============================================================================
# 16-modules-install.sh  —  WoW-ModKit Lesson 16
# Install an AzerothCore module the SAME way for any module (here: mod-transmog).
# =============================================================================
# A module is a self-contained folder under  azerothcore-wotlk/modules/ .
# It is COMPILED INTO the worldserver, so adding/removing one ALWAYS means a
# rebuild — there is no hot-loading of C++ modules (Eluna Lua IS hot-reloadable).
#
# Four steps, every time:  clone -> rebuild -> SQL -> conf.
#
# HOW TO APPLY (pick the path that matches your install):
#   - SOURCE build:   run the "SOURCE BUILD" block below.
#   - DOCKER build:   run the "DOCKER" block below.
#   Replace mod-transmog with any module repo URL.
# =============================================================================

# ---- 0. always work from the repo root ----
cd ~/azerothcore-wotlk        # adjust to your clone path

# ---- 1. clone the module into modules/ ----
cd modules
git clone https://github.com/azerothcore/mod-transmog.git
# Optional but RECOMMENDED: pin to a known-good tag/commit so an upstream
# breaking change can't fail your next build unexpectedly:
#   cd mod-transmog && git checkout <tag-or-commit> && cd ..
cd ..

# =============================================================================
# 2A. SOURCE BUILD — re-run CMake so it discovers the new module, then compile.
# =============================================================================
# (run from the repo root)
mkdir -p build && cd build
cmake ../ -DCMAKE_INSTALL_PREFIX=$HOME/azeroth-server/ \
          -DTOOLS_BUILD=all -DSCRIPTS=static -DMODULES=static
make -j $(nproc)        # use all CPU cores; this recompiles the worldserver
make install
cd ..
# Most modules ship their SQL under  modules/<mod>/data/sql/  and AUTO-IMPORT
# on the next worldserver start (the DB updater applies pending files).
# If a module says "manual SQL", apply it yourself:
#   mysql -u acore -p acore_world      < modules/mod-transmog/data/sql/db-world/base/*.sql
#   mysql -u acore -p acore_characters < modules/mod-transmog/data/sql/db-characters/base/*.sql

# =============================================================================
# 2B. DOCKER — one command re-runs CMake AND rebuilds the image.
# =============================================================================
# (run from the repo root)
#   docker compose up -d --build
# The --build flag is what forces the recompile; without it Docker reuses the
# old image and your module will NOT be present. SQL auto-imports on boot.

# =============================================================================
# 3. CONFIG — copy the module's .conf.dist to .conf and edit.
# =============================================================================
# SOURCE: configs live in   $HOME/azeroth-server/etc/modules/
# DOCKER: configs live in    azerothcore-wotlk/env/dist/etc/modules/
cp $HOME/azeroth-server/etc/modules/transmog.conf.dist \
   $HOME/azeroth-server/etc/modules/transmog.conf
# edit transmog.conf, then restart the worldserver.

# =============================================================================
# 4. VERIFY
# =============================================================================
# - worldserver console on boot prints:  "Loading Transmogrification..." (or similar)
# - in game:  .reload config   then visit the feature (e.g. transmog NPC / .transmog)
# - DB:  SELECT * FROM updates WHERE name LIKE '%transmog%';   shows applied SQL.
