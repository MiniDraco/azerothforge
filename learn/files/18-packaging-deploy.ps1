# ==================================================================
#  18-packaging-deploy.ps1
#  Apply the SERVER half of a release: 30-build/server-deploy/{sql,lua,dbc}.
#
#  This is the half PLAYERS NEVER SEE. It loads your content into the realm:
#    sql\  -> run against the WORLD database, then .reload the touched tables
#    lua\  -> copy into the core's lua_scripts\, then .reload eluna
#    dbc\  -> copy into the core's data\dbc\, then RESTART worldserver
#
#  CORE NOTE (AzerothCore vs TrinityCore):
#    * World DB name differs: AzerothCore = acore_world, TrinityCore = world
#      (or your configured name). Set $WorldDb below.
#    * Eluna lives in lua_scripts\ on both (mod-eluna on AC, Eluna build on TC).
#    * data\dbc\ path is identical on both; DBC is only read at startup.
# ==================================================================

$ErrorActionPreference = 'Stop'

# ============================== CONFIG (edit me) ==============================
$Deploy     = "D:\Users\gamma\Documents\Claude\Projects\WoW-ModKit\30-build\server-deploy" # build output
$MysqlExe   = "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysql.exe"                       # mysql client
$MysqlUser  = "acore"
$MysqlPass  = "acore"
$WorldDb    = "acore_world"                              # TrinityCore: usually "world"
$LuaScripts = "C:\azerothcore\env\dist\bin\lua_scripts" # core's lua_scripts\ folder
$ServerDbc  = "C:\azerothcore\env\dist\bin\data\dbc"     # core's data\dbc\ folder
# =============================================================================

function Say($m,$c='Gray'){ Write-Host $m -ForegroundColor $c }

# 1) SQL -> world DB (alphabetical, so prefix files 01_, 02_ if order matters)
Say "`n=== sql -> $WorldDb ===" Cyan
Get-ChildItem (Join-Path $Deploy 'sql') -Filter *.sql -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
  Say "  applying $($_.Name)" Green
  & $MysqlExe "-u$MysqlUser" "-p$MysqlPass" $WorldDb -e "source $($_.FullName)"
  if ($LASTEXITCODE -ne 0) { throw "SQL failed on $($_.Name) - fix it; the realm may be half-updated." }
}

# 2) Lua -> lua_scripts\
Say "`n=== lua -> $LuaScripts ===" Cyan
Get-ChildItem (Join-Path $Deploy 'lua') -Filter *.lua -File -ErrorAction SilentlyContinue | ForEach-Object {
  Copy-Item $_.FullName (Join-Path $LuaScripts $_.Name) -Force; Say "  copied $($_.Name)" Green
}

# 3) DBC -> data\dbc\  (server side of the double-place rule; the SAME rows are in patch-MOD.MPQ)
Say "`n=== dbc -> $ServerDbc ===" Cyan
Get-ChildItem (Join-Path $Deploy 'dbc') -Filter *.dbc -File -ErrorAction SilentlyContinue | ForEach-Object {
  Copy-Item $_.FullName (Join-Path $ServerDbc $_.Name) -Force; Say "  copied $($_.Name)" Green
}

Say "`nNOW, in the worldserver console:" Yellow
Say "  * SQL: .reload <each table you changed>   (e.g. .reload creature_template)" Yellow
Say "  * Lua: .reload eluna" Yellow
Say "  * DBC: RESTART worldserver (DBC only loads at boot - no .reload exists)" Yellow
Say "`nVERIFY: log into the realm and confirm the new content behaves.`n" Green
