# ===========================================================================
# 15-world-editing-reextract.ps1
# One-shot re-extraction of maps / vmaps / mmaps for a SINGLE edited map.
#
# WHY
#   After you edit terrain or move/place WMOs+M2s in Noggit, the SERVER still
#   uses its OLD collision + pathing. This script re-runs the four extractor
#   tools (in the ONLY correct order) for one map id, so iteration takes
#   minutes instead of the hours a full re-extract of all maps costs.
#
# PREREQS
#   - You compiled your core (AzerothCore or TrinityCore). The four tools live
#     in  <core>\build\bin\Release\  (Windows) or  <core>/build/bin/  (Linux).
#   - Your EDITED client data (the loose World\ folder Noggit saved, OR your
#     patch MPQ) is visible to the tools. The tools read from the folder they
#     are RUN IN, expecting Data\ + the .MPQ files / extracted World\ beside it.
#   - Run this from a COPY of the client whose Data\ contains your edited ADTs
#     (or your patch-MOD.MPQ), NOT your pristine client.
#
# USAGE
#   Edit the three variables below, then:  .\15-world-editing-reextract.ps1
#   The flags shown are the common ones; ALWAYS confirm with  tool.exe --help
#   because they drift between core versions.
# ===========================================================================

# --- EDIT THESE ------------------------------------------------------------
$BIN     = "C:\acore\build\bin\Release"          # folder with the 4 exe tools
$CLIENT  = "C:\wow-335-editing"                  # client copy with EDITED Data\
$MAP_ID  = 700                                    # the map id you changed
# ---------------------------------------------------------------------------

$ErrorActionPreference = "Stop"
Set-Location $CLIENT
Write-Host ">> Re-extracting map $MAP_ID from $CLIENT" -ForegroundColor Cyan

# 1) maps/  — heightmap grid.  (Full extract; mapextractor has no per-map flag
#    on most builds, but it is the fastest of the four, so just run it.)
#    -e 1 also extract maps,  -f 0 don't overwrite if exists -> use -f 1 to force.
& "$BIN\mapextractor.exe" -e 1 -f 1

# 2) vmaps/  — collision from WMO + M2. Two stages: extract raw, then assemble.
& "$BIN\vmap4extractor.exe"
New-Item -ItemType Directory -Force -Path "$CLIENT\vmaps" | Out-Null
& "$BIN\vmap4assembler.exe" "$CLIENT\Buildings" "$CLIENT\vmaps"

# 3) mmaps/  — navmesh built FROM maps + vmaps. THE SLOW ONE. Restrict to one
#    map id while iterating.  AzerothCore + TrinityCore both accept a trailing
#    map id; some builds want  --mapId 700  instead — check --help.
New-Item -ItemType Directory -Force -Path "$CLIENT\mmaps" | Out-Null
& "$BIN\mmaps_generator.exe" $MAP_ID

# ---------------------------------------------------------------------------
# 4) Copy the regenerated folders into the SERVER data dir, overwriting the
#    files for this map only. Adjust $SERVER_DATA to your worldserver data path.
# ---------------------------------------------------------------------------
$SERVER_DATA = "C:\acore\data"   # contains maps\ vmaps\ mmaps\ dbc\ cameras\

# maps/  -> files named  0700*.map  (4-digit, zero-padded map id)
Copy-Item "$CLIENT\maps\$('{0:D4}' -f $MAP_ID)*"  "$SERVER_DATA\maps\"  -Force
# vmaps/ -> files named  0700*.vmtree / 0700*.vmtile
Copy-Item "$CLIENT\vmaps\$('{0:D4}' -f $MAP_ID)*" "$SERVER_DATA\vmaps\" -Force
# mmaps/ -> files named  0700*.mmtile  +  0700.mmap
Copy-Item "$CLIENT\mmaps\$('{0:D4}' -f $MAP_ID)*" "$SERVER_DATA\mmaps\" -Force

Write-Host ">> Done. RESTART worldserver, then  .tele  to the map and run  .worldcheck" -ForegroundColor Green
# NOTE: a re-extract change is NOT picked up by a  .reload  of anything — the
# collision/navmesh is loaded at worldserver startup. You MUST restart.
