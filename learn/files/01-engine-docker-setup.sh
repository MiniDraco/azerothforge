#!/usr/bin/env bash
# =============================================================================
# 01-engine-docker-setup.sh
# Stand up a fresh AzerothCore 3.3.5a dev server with Docker, end to end.
# Works on Linux, macOS, and Windows (Git Bash / WSL2).
#
# Prereqs (install first):
#   - Docker Desktop  https://www.docker.com/products/docker-desktop/
#   - Git             https://git-scm.com/
# First run downloads ~3-5 GB of images + extracted client data. Be patient.
# =============================================================================
set -euo pipefail

# ---- 1. Clone the core (master = the live 3.3.5 branch) ---------------------
git clone https://github.com/azerothcore/azerothcore-wotlk.git \
    --branch master --single-branch
cd azerothcore-wotlk

# ---- 2. (Optional but recommended) add Eluna BEFORE the first build ---------
# Eluna lets you script NPCs/events in Lua without recompiling C++ (Lesson 05).
# If you skip this now you must rebuild later, so add it up front.
git clone https://github.com/azerothcore/mod-eluna.git modules/mod-eluna

# ---- 3. Build the images and start everything ------------------------------
# This compiles the core inside a container, downloads client data (dbc/maps/
# vmaps/mmaps), creates the three databases, and starts auth + world + MySQL.
docker compose up -d --build

# ---- 4. Tail the world server until it finishes importing the DB -----------
echo ">>> Watching worldserver boot. Wait for the 'AC>' prompt / 'World initialized'."
echo ">>> Ctrl-C here just stops the LOG view, not the server."
docker compose logs -f ac-worldserver

# -----------------------------------------------------------------------------
# Useful day-to-day commands (run from inside azerothcore-wotlk/):
#   docker compose ps                         # what's running
#   docker compose stop                       # graceful stop
#   docker compose start                      # start again
#   docker compose down                       # stop + remove containers (keeps DB volume)
#   docker compose logs -f ac-worldserver     # follow world log
#   docker attach azerothcore-wotlk-ac-worldserver-1   # get the AC> console
#       (detach WITHOUT killing it: press Ctrl+P then Ctrl+Q -- never Ctrl+C)
#
# Eluna Lua scripts live in:   env/dist/etc/lua_scripts/
# World config (.conf):        env/dist/etc/worldserver.conf
# Auth config (.conf):         env/dist/etc/authserver.conf
# Server-side DBC folder:      env/dist/data/dbc/   (custom DBC rows go here too)
# =============================================================================
