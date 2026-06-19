# =============================================================================
# 18-packaging-rollback.ps1
# Un-ship a bad release in minutes. The client half rolls back by re-pointing
# the manifest at the PREVIOUS MPQ; the server half rolls back from a DB backup.
# Keep the last good patch-MOD.MPQ and the last good manifest.json archived.
# =============================================================================

# ---- CONFIG -----------------------------------------------------------------
$LauncherDir   = 'D:\WoW-Launcher\server-example'
$ArchiveDir    = 'D:\WoW-Launcher\archive'        # where you keep prior releases
$GoodVersion   = '1.5'                            # the last KNOWN-GOOD version
$PublicBaseUrl = 'https://wowlauncher.cheekybugger.net/patches'
$WorldDb       = 'acore_world'                    # 'world' on TrinityCore
$MysqlExe      = 'C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe'
# -----------------------------------------------------------------------------

# ---- CLIENT ROLLBACK --------------------------------------------------------
# 1. Restore the last-good MPQ into the launcher patch staging folder.
Copy-Item "$ArchiveDir\$GoodVersion\patch-MOD.MPQ" `
          "$LauncherDir\patches\Data\patch-MOD.MPQ" -Force

# 2. Regenerate the manifest off the restored MPQ (re-uses the GOOD version
#    string so players see they are back on a known-good build).
Set-Location $LauncherDir
node generate-manifest.js ./patches $PublicBaseUrl $GoodVersion 1.0.0

# 3. Upload MPQ first, then manifest (same order rule as a forward release).
#    Players' launchers see the hash differ from the bad build and pull the
#    good MPQ back down automatically — no client uninstall needed.

# ---- SERVER ROLLBACK --------------------------------------------------------
# SQL is NOT auto-undone. Restore from the pre-release dump you took:
#   & $MysqlExe -u root -p $WorldDb < "D:\backups\acore_world_pre-1.6_*.sql"
# If you only added rows (no schema change) you can instead DELETE the new rows
# by their custom id range, which is faster than a full restore:
& $MysqlExe -u root -p $WorldDb -e @"
DELETE FROM item_template WHERE entry = 90010;
DELETE FROM npc_vendor    WHERE item  = 90010;
"@
# Then .reload item_template / .reload npc_vendor (or restart). DBC: copy the
# previous data\dbc\ files back and RESTART the worldserver.
Write-Host "Rollback to $GoodVersion staged. Upload MPQ then manifest, then revert SQL/DBC."
