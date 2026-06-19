# =====================================================================
# 39-hosting-watchdog.ps1
# Windows watchdog for AzerothCore / TrinityCore. Keeps worldserver.exe
# and authserver.exe running; relaunches them if they die. Logs restarts.
#
# Run it as a scheduled task "At startup" (see bottom) so it survives
# reboots. Tune $ServerDir to your build's bin folder.
# =====================================================================

$ServerDir = "C:\Server\bin"                 # folder containing the .exe files
$LogFile   = "C:\Server\watchdog.log"
$CheckSec  = 15                              # how often to poll
$Procs = @("worldserver", "authserver")     # process names (no .exe)

function Write-Log($msg) {
    $line = "{0}  {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    Add-Content -Path $LogFile -Value $line
}

function Start-IfDown($name) {
    $running = Get-Process -Name $name -ErrorAction SilentlyContinue
    if (-not $running) {
        $exe = Join-Path $ServerDir "$name.exe"
        if (Test-Path $exe) {
            Write-Log "$name is DOWN - restarting"
            # WorkingDirectory must be the bin folder so the core finds its conf/dbc
            Start-Process -FilePath $exe -WorkingDirectory $ServerDir
        } else {
            Write-Log "ERROR: $exe not found"
        }
    }
}

Write-Log "Watchdog started. Watching: $($Procs -join ', ')"
while ($true) {
    foreach ($p in $Procs) { Start-IfDown $p }
    Start-Sleep -Seconds $CheckSec
}

# ---------------------------------------------------------------------
# Install as a boot-time scheduled task (run ONCE, in an elevated shell):
#
#   $action  = New-ScheduledTaskAction -Execute "powershell.exe" `
#       -Argument "-NoProfile -ExecutionPolicy Bypass -File C:\Server\39-hosting-watchdog.ps1"
#   $trigger = New-ScheduledTaskTrigger -AtStartup
#   $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -RunLevel Highest
#   Register-ScheduledTask -TaskName "WoW Watchdog" -Action $action `
#       -Trigger $trigger -Principal $principal
# ---------------------------------------------------------------------
