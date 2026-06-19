# =====================================================================
#  00-install-toolkit.ps1  —  WoW 3.3.5a ModKit toolchain installer
#  ---------------------------------------------------------------------
#  What it does:
#    [1] winget installs the big GUI apps  (Git, VS Code, Blender, HeidiSQL)
#    [2] downloads the portable tools into .\00-tools\
#        (Ladik MPQ Editor, wow.export, WDBX Editor, BLP2PNG, listfiles)
#    [3] prints a pass/fail summary so you know what landed.
#
#  Run it:
#    powershell -ExecutionPolicy Bypass -File 00-install-toolkit.ps1
#
#  Safe to re-run: each tool is re-fetched / re-installed idempotently.
#  Best-effort: one failed download does NOT stop the rest.
# =====================================================================

$ErrorActionPreference = 'Continue'
$root  = $PSScriptRoot
$tools = Join-Path $root '00-tools'
New-Item -ItemType Directory -Force $tools | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$UA = @{ 'User-Agent' = 'WoW-ModKit-Installer' }

function Say($m,$c='Gray'){ Write-Host $m -ForegroundColor $c }
function Line { Say ('-'*60) DarkGray }
$results = @()

# --- winget helper: install one app id, record result ----------------
function Winget($id,$name){
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    $script:results += "SKIP  $name (winget not found - update App Installer from the Store)"; return
  }
  Say "Installing $name ..." Cyan
  winget install --id $id -e --silent --accept-package-agreements --accept-source-agreements 2>$null | Out-Null
  $script:results += "ok    $name"
}

# --- download + unzip a portable tool into 00-tools\<sub> -------------
function DlExtract($url,$sub,$name){
  try {
    $zip  = Join-Path $env:TEMP ('modkit_' + [IO.Path]::GetRandomFileName() + '.zip')
    Say "Downloading $name ..." Cyan
    Invoke-WebRequest -Uri $url -OutFile $zip -Headers $UA -UseBasicParsing
    $dest = Join-Path $tools $sub
    Remove-Item $dest -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive -Path $zip -DestinationPath $dest -Force
    Remove-Item $zip -ErrorAction SilentlyContinue
    $script:results += ("ok    {0} -> 00-tools\{1}" -f $name, $sub)
  } catch { $script:results += "FAIL  $name ($($_.Exception.Message))" }
}

# --- resolve "latest release" asset URL from a GitHub repo -----------
function GhLatestAsset($repo,$pattern){
  try {
    $r = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers $UA
    ($r.assets | Where-Object { $_.name -match $pattern } | Select-Object -First 1).browser_download_url
  } catch { $null }
}

Write-Host ''
Say "  WoW ModKit - Toolchain Installer" Yellow
Line

# --- 1) winget apps --------------------------------------------------
Say "[1/2] Apps (winget)" Yellow
Winget 'Git.Git'                     'Git'
Winget 'Microsoft.VisualStudioCode'  'VS Code'
Winget 'BlenderFoundation.Blender'   'Blender'
Winget 'HeidiSQL.HeidiSQL'           'HeidiSQL'
# Optional but handy - uncomment to also install:
# Winget 'OpenJS.NodeJS.LTS'         'Node.js (for Keira3)'
# Winget 'Docker.DockerDesktop'      'Docker Desktop'

# --- 2) portable tools into 00-tools ---------------------------------
Write-Host ''
Say "[2/2] Portable tools into 00-tools" Yellow

DlExtract 'http://www.zezula.net/download/mpqeditor_en.zip' 'MPQEditor' 'Ladik MPQ Editor'
try {
  Invoke-WebRequest 'http://www.zezula.net/download/listfiles.zip' -OutFile (Join-Path $tools 'listfiles.zip') -Headers $UA -UseBasicParsing
  $results += 'ok    listfile'
} catch { $results += 'FAIL  listfile' }

$we = GhLatestAsset 'Kruithne/wow.export' '(win).*(x64).*\.zip$'
if (-not $we) { $we = GhLatestAsset 'Kruithne/wow.export' '\.zip$' }
if ($we) { DlExtract $we 'wow.export' 'wow.export' } else { $results += 'FAIL  wow.export (no asset)' }

$wd = GhLatestAsset 'WowDevTools/WDBXEditor' '\.zip$'
if ($wd) { DlExtract $wd 'WDBXEditor' 'WDBX Editor' } else { $results += 'FAIL  WDBX Editor (no asset)' }

# BLP2PNG has no releases -> grab the repo zip (try main then master)
$blpOk = $false
foreach ($br in 'main','master') {
  if ($blpOk) { break }
  try {
    $zip = Join-Path $env:TEMP 'modkit_blp.zip'
    Invoke-WebRequest "https://github.com/wotlk-cloud/BLP2PNG/archive/refs/heads/$br.zip" -OutFile $zip -Headers $UA -UseBasicParsing
    Remove-Item (Join-Path $tools 'BLP2PNG') -Recurse -Force -ErrorAction SilentlyContinue
    Expand-Archive $zip (Join-Path $tools 'BLP2PNG') -Force; Remove-Item $zip -ErrorAction SilentlyContinue
    $results += 'ok    BLP2PNG -> 00-tools'; $blpOk = $true
  } catch {}
}
if (-not $blpOk) { $results += 'FAIL  BLP2PNG' }

# --- summary ---------------------------------------------------------
Write-Host ''
Line; Say "  Summary" Yellow; Line
$results | ForEach-Object { Say "  $_" ($(if($_ -like 'ok*'){'Green'}elseif($_ -like 'SKIP*'){'Yellow'}else{'Red'})) }
Line
Say "Manual installs you may still want: Docker Desktop, Node.js (Keira3)," DarkGray
Say "Blender add-ons (WoWbject / WoW Blender Studio), M2Mod. See 00-tools\LINKS.md." DarkGray
Write-Host ''
Read-Host 'Enter to close'
