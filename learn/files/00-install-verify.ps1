# =====================================================================
#  00-install-verify.ps1  —  Confirm every ModKit tool is present & works
#  ---------------------------------------------------------------------
#  Run AFTER 00-install-toolkit.ps1. It prints a green OK / red MISSING
#  line for each tool so you know your workbench is ready before Lesson 01.
#
#  Run:  powershell -ExecutionPolicy Bypass -File 00-install-verify.ps1
# =====================================================================

$root  = $PSScriptRoot
$tools = Join-Path $root '00-tools'
$pass = 0; $fail = 0

function Check($label, [scriptblock]$test, $hint){
  $ok = $false
  try { $ok = & $test } catch { $ok = $false }
  if ($ok) { Write-Host ("  OK       " + $label) -ForegroundColor Green; $script:pass++ }
  else     { Write-Host ("  MISSING  " + $label + "  -> " + $hint) -ForegroundColor Red; $script:fail++ }
}

Write-Host ''
Write-Host '  WoW ModKit - Toolkit verification' -ForegroundColor Yellow
Write-Host ('  '+'-'*56) -ForegroundColor DarkGray

# --- system-installed apps (must be on PATH) -------------------------
Check 'Git'      { (Get-Command git  -ErrorAction SilentlyContinue) -ne $null } 'winget install Git.Git, then reopen the terminal'
Check 'VS Code'  { (Get-Command code -ErrorAction SilentlyContinue) -ne $null } 'winget install Microsoft.VisualStudioCode'
Check 'Blender'  { (Get-Command blender -ErrorAction SilentlyContinue) -ne $null -or (Test-Path 'C:\Program Files\Blender Foundation') } 'winget install BlenderFoundation.Blender'
Check 'HeidiSQL' { (Test-Path 'C:\Program Files\HeidiSQL\heidisql.exe') -or (Get-Command heidisql -ErrorAction SilentlyContinue) } 'winget install HeidiSQL.HeidiSQL'

# --- optional apps ---------------------------------------------------
Check 'Node.js (Keira3)' { (Get-Command node   -ErrorAction SilentlyContinue) -ne $null } '(optional) winget install OpenJS.NodeJS.LTS'
Check 'Docker (dev realm)' { (Get-Command docker -ErrorAction SilentlyContinue) -ne $null } '(optional) install Docker Desktop'

# --- portable tools in 00-tools\ -------------------------------------
Check 'MPQ Editor' { (Get-ChildItem $tools -Recurse -Filter 'MPQEditor.exe' -ErrorAction SilentlyContinue) } 're-run 00-install-toolkit.ps1'
Check 'wow.export' { (Get-ChildItem $tools -Recurse -Filter 'wow.export.exe' -ErrorAction SilentlyContinue) } 're-run 00-install-toolkit.ps1'
Check 'WDBX Editor' { (Get-ChildItem $tools -Recurse -Filter 'WDBXEditor.exe' -ErrorAction SilentlyContinue) } 're-run 00-install-toolkit.ps1'
Check 'BLP2PNG'    { (Test-Path (Join-Path $tools 'BLP2PNG')) } 're-run 00-install-toolkit.ps1'
Check 'listfiles'  { (Test-Path (Join-Path $tools 'listfiles.zip')) -or (Get-ChildItem $tools -Recurse -Filter '*listfile*' -ErrorAction SilentlyContinue) } 're-run 00-install-toolkit.ps1'

Write-Host ('  '+'-'*56) -ForegroundColor DarkGray
$color = if ($fail -eq 0) { 'Green' } else { 'Yellow' }
Write-Host ("  $pass OK, $fail missing.") -ForegroundColor $color
if ($fail -eq 0) { Write-Host '  Workbench ready. Continue to Lesson 01 - Engine Setup.' -ForegroundColor Green }
Write-Host ''
