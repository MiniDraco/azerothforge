# ============================================================================
# 01-engine-deploy-map.ps1
# Copy ModKit build output to the right places on an AzerothCore server, and
# enforce the "DBC double-place" rule (DBC must match on server AND client).
#
# Run AFTER build.ps1 has produced 30-build/server-deploy/ and client-patch/.
# Adjust the $Server* paths to your install, then run from a PowerShell prompt.
# ============================================================================

param(
    # ModKit build output (from build.ps1):
    [string]$DeployDir   = "30-build/server-deploy",
    [string]$ClientPatch = "30-build/client-patch/patch-W.MPQ",

    # Your server install (Docker shown; for repack/source point at the core root):
    [string]$ServerDataDbc   = "azerothcore-wotlk/env/dist/data/dbc",
    [string]$ServerLuaScripts = "azerothcore-wotlk/env/dist/etc/lua_scripts",

    # Your CLIENT install's Data folder (use a COPY of the client for dev):
    [string]$ClientDataDir = "C:/Games/WoW335-dev/Data",

    # MySQL connection for importing SQL into the world DB:
    [string]$MySqlExe = "mysql",
    [string]$DbUser   = "acore",
    [string]$DbPass   = "change-this-password",
    [string]$WorldDb  = "acore_world"
)

$ErrorActionPreference = "Stop"

Write-Host "== 1. DBC -> server data/dbc/ ==" -ForegroundColor Cyan
if (Test-Path "$DeployDir/dbc") {
    Copy-Item "$DeployDir/dbc/*.dbc" $ServerDataDbc -Force
    Write-Host "   copied custom DBC to server" -ForegroundColor Green
}

Write-Host "== 2. SQL -> world database ==" -ForegroundColor Cyan
if (Test-Path "$DeployDir/sql") {
    Get-ChildItem "$DeployDir/sql/*.sql" | Sort-Object Name | ForEach-Object {
        Write-Host "   importing $($_.Name)"
        & $MySqlExe "-u$DbUser" "-p$DbPass" $WorldDb "-e" "source $($_.FullName)"
    }
}

Write-Host "== 3. Lua -> lua_scripts/ (Eluna; hot-reload with .reload eluna) ==" -ForegroundColor Cyan
if (Test-Path "$DeployDir/lua") {
    Copy-Item "$DeployDir/lua/*.lua" $ServerLuaScripts -Force
}

Write-Host "== 4. DBC double-place: same DBC into the CLIENT patch MPQ ==" -ForegroundColor Cyan
# The build's client-patch already bundles the matching DBC. Drop it in the client.
if (Test-Path $ClientPatch) {
    Copy-Item $ClientPatch $ClientDataDir -Force
    Write-Host "   copied patch-W.MPQ to client Data\" -ForegroundColor Green
}

Write-Host ""
Write-Host "DONE. Now:" -ForegroundColor Yellow
Write-Host "  - SQL changes:  .reload <table>  in-game (no restart for most tables)"
Write-Host "  - Lua changes:  .reload eluna     in-game"
Write-Host "  - DBC changes:  RESTART worldserver (DBC load only at boot) AND"
Write-Host "                  the client must have the matching patch-W.MPQ."
Write-Host ""
Write-Host "REMEMBER the deploy map:"
Write-Host "  dbc -> server data/dbc/  AND  client patch MPQ  (must match!)"
Write-Host "  sql -> world DB only      (never the client)"
Write-Host "  lua -> lua_scripts/ only  (never the client)"
# ============================================================================
