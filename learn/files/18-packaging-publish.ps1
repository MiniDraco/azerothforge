# ==================================================================
#  18-packaging-publish.ps1
#  One-shot CLIENT release: build -> regenerate manifest -> (optional) upload.
#
#  Run from anywhere. Edit the CONFIG block once for your machine.
#  This wraps the ModKit's build.ps1 (which packs patch-MOD.MPQ and copies
#  it into the launcher's patches\Data) and then re-runs generate-manifest.js
#  so the launcher's manifest.json picks up the new file hash.
#
#  After this finishes, upload the contents of $LauncherServer (the patches\
#  folder + manifest.json) to your patch host. Players auto-update by hash.
#
#  CORE NOTE: nothing here is core-specific - the client half (MPQ + launcher)
#  is identical for AzerothCore and TrinityCore. Only the SERVER half differs
#  (see 18-packaging-deploy.sql / the deploy table in the lesson).
# ==================================================================

$ErrorActionPreference = 'Stop'

# ============================== CONFIG (edit me) ==============================
$ModKit          = "D:\Users\gamma\Documents\Claude\Projects\WoW-ModKit"                       # ModKit root (has build.ps1)
$LauncherServer  = "D:\Users\gamma\Documents\Claude\Projects\WoW-Launcher\server-example"       # has generate-manifest.js + patches\
$PublicBaseUrl   = "https://wowlauncher.cheekybugger.net/patches"                                # where players download patches from
$ClientVersion   = "1.5"                                                                          # BUMP THIS every content release
$LauncherVersion = "1.0.0"                                                                        # only bump if you ship a new launcher .exe
# Optional auto-upload (leave blank to skip and upload by hand):
$UploadCmd       = ""   # e.g. 'scp -r "{SRC}\*" user@host:/var/www/launcher/'  ({SRC} -> $LauncherServer)
# =============================================================================

function Say($m,$c='Gray'){ Write-Host $m -ForegroundColor $c }

# 1) BUILD: pack patch-MOD.MPQ and stage it into the launcher's patches\Data
Say "`n=== [1/3] build ===" Cyan
& powershell -ExecutionPolicy Bypass -File (Join-Path $ModKit 'build.ps1')
if ($LASTEXITCODE -ne 0) { throw "build.ps1 failed - fix it before publishing." }

# 2) MANIFEST: rescan patches\ and write a fresh manifest.json (new hashes)
Say "`n=== [2/3] regenerate manifest ===" Cyan
Push-Location $LauncherServer
try {
  node generate-manifest.js "./patches" $PublicBaseUrl $ClientVersion $LauncherVersion
  if ($LASTEXITCODE -ne 0) { throw "generate-manifest.js failed - is Node installed and on PATH?" }
} finally { Pop-Location }

# 3) UPLOAD (optional): push patches\ + manifest.json to the public host
Say "`n=== [3/3] upload ===" Cyan
if ($UploadCmd) {
  $cmd = $UploadCmd.Replace('{SRC}', $LauncherServer)
  Say "  $cmd" DarkGray
  Invoke-Expression $cmd
} else {
  Say "  (no UploadCmd set) Upload these to $PublicBaseUrl's host by hand:" Yellow
  Say "    - $LauncherServer\manifest.json" Yellow
  Say "    - everything under $LauncherServer\patches\" Yellow
}

Say "`nDone. Players who launch now will download only the changed file(s) by hash.`n" Green

# VERIFY:
#   1) Open manifest.json - the patch entry's "sha256" changed and "size" > 0.
#   2) Run the Cheeky Launcher on a clean test PC -> it downloads patch-MOD.MPQ -> Play.
#   3) Log in: your new content is present. If not, see the lesson's "common mistakes".
