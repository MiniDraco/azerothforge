# =============================================================================
# 35-localization-build-patch.ps1
# Build a per-locale client patch MPQ so a non-enUS client picks up your custom
# DBCs and assets. Windows PowerShell 5.1 friendly.
#
# WHY A SEPARATE LOCALE MPQ?
#   The 3.3.5a client reads enUS/enGB content from  Data\           (patch-Z.MPQ)
#   and localized content from                      Data\<locale>\  (patch-<locale>-Z.MPQ)
#   So a French client loads Data\frFR\patch-frFR-4.MPQ -- NOT Data\patch-4.MPQ.
#   If you only ship patch-4.MPQ, frFR clients will not see your edits.
#
# Pick a high free patch letter/number that nothing else uses (W..Z, or -2..-9).
# This script stages a folder tree, then packs it with MPQEditor's console mode.
# =============================================================================

param(
    [string]$Locale   = "frFR",
    [string]$PatchTag = "4",   # produces patch-frFR-4.MPQ
    [string]$WowDir   = "D:\Users\gamma\desktop\World of Warcraft 3.3.5a",
    [string]$MpqEditor= "D:\Users\gamma\desktop\World of Warcraft 3.3.5a\_HD-Tools\MPQEditor.exe"
)

$ErrorActionPreference = "Stop"
$stage   = Join-Path $env:TEMP "loc-stage-$Locale"
$outName = "patch-$Locale-$PatchTag.MPQ"
$destDir = Join-Path $WowDir "Data\$Locale"
$outPath = Join-Path $destDir $outName

Write-Host "Staging $Locale patch in $stage" -ForegroundColor Cyan
if (Test-Path $stage) { Remove-Item $stage -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

# --- 1) Place your localized DBCs at the path the client expects ---
#   Inside the MPQ, DBCs live under DBFilesClient\. Drop your WDBX-saved DBCs
#   (with the _Lang_<locale> columns filled in) into this folder.
$dbfiles = Join-Path $stage "DBFilesClient"
New-Item -ItemType Directory -Force -Path $dbfiles | Out-Null
# Example: copy edited DBCs you exported from WDBX into the staging tree.
#   Copy-Item ".\my-dbc-out\Spell.dbc"        $dbfiles
#   Copy-Item ".\my-dbc-out\Achievement.dbc"  $dbfiles
Write-Host "  -> put your edited DBCs in: $dbfiles" -ForegroundColor Yellow

# --- 2) (Optional) localized textures/UI go at their normal in-MPQ paths ---
#   e.g. $stage\Interface\..., $stage\Textures\...  (only if they differ per locale)

# --- 3) Pack the staging tree into an MPQ ---
New-Item -ItemType Directory -Force -Path $destDir | Out-Null
if (Test-Path $outPath) { Remove-Item $outPath -Force }

if (-not (Test-Path $MpqEditor)) {
    Write-Warning "MPQEditor not found at $MpqEditor."
    Write-Warning "Install Ladislav Zezula's MPQEditor (see Tools table) or pack with your own MPQ tool."
    Write-Host   "Staged tree is ready at: $stage"
    exit 1
}

Write-Host "Packing $outName ..." -ForegroundColor Cyan
# MPQEditor console: new archive, then add the staging tree recursively.
& $MpqEditor /console $outPath new
& $MpqEditor /console $outPath add "$stage\*" /r
Write-Host "Built: $outPath" -ForegroundColor Green

Write-Host ""
Write-Host "VERIFY:" -ForegroundColor Cyan
Write-Host "  1) Set the client to this locale: SET locale `"$Locale`"  in Config.wtf"
Write-Host "  2) Make sure Data\$Locale exists and contains realm enUS-equivalent base files."
Write-Host "  3) Launch with the 4GB-patched + DXVK exe; check the custom DBC text appears."
Write-Host "  4) If nothing loads, your patch letter/number is probably being overridden -- bump PatchTag."
