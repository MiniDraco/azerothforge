# ==================================================================
#  04-creature-build.ps1
#  Build the CLIENT + SERVER assets for a custom creature reskin.
#
#  It does the two things a reskin needs:
#    1) convert your skin PNG -> BLP and pack it (with the right folder
#       path) into the client patch MPQ  (patch-MOD.MPQ)
#    2) copy the edited CreatureDisplayInfo.dbc (and CreatureModelData.dbc
#       if you made a new model) to the server-deploy/dbc/ staging folder
#
#  Then YOU: put server-deploy/dbc/*.dbc into the core's data\dbc\ and
#  RESTART the worldserver (DBCs load only at boot). The MPQ goes in the
#  client's Data\ folder. The SAME dbc must live in BOTH places.
#
#  This wraps the project build.ps1 / tools if present; otherwise it shows
#  exactly which tool to run. Edit the CONFIG block for your paths.
# ==================================================================

$ErrorActionPreference = 'Stop'

# ============================== CONFIG (edit me) ==============================
$Root      = "D:\Users\gamma\Documents\Claude\Projects\WoW-ModKit"
$Source    = Join-Path $Root "20-source"          # dbc\ and textures\ live here
$BuildOut  = Join-Path $Root "30-build"           # patch MPQ + server-deploy land here
$BlpConv   = "C:\tools\BLPConverter\BLPConverter.exe"  # PNG->BLP (or wow.export's converter)
$MpqEditor = "C:\tools\MPQEditor\MPQEditor.exe"        # Ladik's MPQ Editor (CLI)
$ClientData= "D:\Users\gamma\desktop\World of Warcraft 3.3.5a\Data"  # where patch-MOD.MPQ goes
# =============================================================================

function Say($m,$c='Gray'){ Write-Host $m -ForegroundColor $c }

$DbcSrc     = Join-Path $Source "dbc"
$TexSrc     = Join-Path $Source "textures"
$DeployDbc  = Join-Path $BuildOut "server-deploy\dbc"
$PatchStage = Join-Path $BuildOut "patch-stage"     # mirrors the in-MPQ folder tree
New-Item -ItemType Directory -Force -Path $DeployDbc, $PatchStage | Out-Null

# 1) Convert every skin PNG -> BLP into the patch staging tree -----------------
Say "`n=== textures: PNG -> BLP -> patch-stage ===" Cyan
Get-ChildItem $TexSrc -Recurse -Filter *.png -File -ErrorAction SilentlyContinue | ForEach-Object {
  $rel = $_.FullName.Substring($TexSrc.Length).TrimStart('\')      # e.g. Creature\Wolf\CheekyDireWolf.png
  $outBlp = Join-Path $PatchStage ([IO.Path]::ChangeExtension($rel, '.blp'))
  New-Item -ItemType Directory -Force -Path (Split-Path $outBlp) | Out-Null
  if (Test-Path $BlpConv) {
    & $BlpConv $_.FullName $outBlp
    Say "  blp  $rel" Green
  } else {
    Say "  [skip convert - BLPConverter not found] would convert $rel" Yellow
  }
}

# 2) Stage the DBCs into BOTH the patch tree AND server-deploy ----------------
Say "`n=== dbc: stage to patch (client) + server-deploy (server) ===" Cyan
$PatchDbc = Join-Path $PatchStage "DBFilesClient"   # DBCs live here inside the MPQ
New-Item -ItemType Directory -Force -Path $PatchDbc | Out-Null
foreach ($f in 'CreatureDisplayInfo.dbc','CreatureModelData.dbc') {
  $p = Join-Path $DbcSrc $f
  if (Test-Path $p) {
    Copy-Item $p (Join-Path $PatchDbc $f) -Force   # client copy (into MPQ)
    Copy-Item $p (Join-Path $DeployDbc $f) -Force  # server copy (data\dbc\)
    Say "  staged $f (client MPQ + server data\dbc)" Green
  }
}

# 3) Build the client patch MPQ from the staging tree ------------------------
Say "`n=== build patch-MOD.MPQ ===" Cyan
$PatchMpq = Join-Path $BuildOut "patch-MOD.MPQ"
if (Test-Path $MpqEditor) {
  Remove-Item $PatchMpq -ErrorAction SilentlyContinue
  & $MpqEditor /new $PatchMpq /add "$PatchStage\*" /auto
  Say "  built $PatchMpq" Green
} else {
  Say "  [skip MPQ build - MPQEditor not found]" Yellow
  Say "  Manually: open Ladik's MPQ Editor, create patch-MOD.MPQ, drag in" Yellow
  Say "  everything under: $PatchStage" Yellow
}

# 4) Tell the user the two placements -----------------------------------------
Say "`n=== NEXT (the double-place rule) ===" Yellow
Say "  CLIENT: copy $PatchMpq  ->  $ClientData" Yellow
Say "  SERVER: copy $DeployDbc\*.dbc  ->  <core>\data\dbc\  then RESTART worldserver" Yellow
Say "  (Same DBC in both places, or you get an invisible NPC / #132.)`n" Yellow
