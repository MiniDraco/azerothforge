# =============================================================================
# 32-backups-backup.ps1  —  WoW 3.3.5a DB backup for WINDOWS hosts.
# AzerothCore / TrinityCore. PowerShell 5.1+ (ships with Windows).
#
# What it does:
#   - Dumps auth, characters, world to timestamped .sql files, then zips them
#   - Uses --single-transaction (no live lock on InnoDB)
#   - Prunes daily backups older than $KeepDays
#   - Designed to be run by Windows Task Scheduler nightly (see 32-backups-taskscheduler.xml)
#
# Setup:
#   - Edit the CONFIG block below.
#   - Put the MySQL password in a my.cnf and point --defaults-file at it, OR
#     supply -p via $env (see note). Avoid hardcoding passwords in the script.
# =============================================================================

# ---- CONFIG -----------------------------------------------------------------
$MysqlBin   = "C:\Program Files\MySQL\MySQL Server 8.0\bin"   # CHANGE ME
$BackupRoot = "D:\backups\wow"                                # CHANGE ME
$KeepDays   = 7
$MyCnf      = "C:\wow\backup-my.cnf"   # contains [client] user/password (see 32-backups-my.cnf)

# AzerothCore default names; TrinityCore uses auth/characters/world
$Databases  = @("acore_auth", "acore_characters", "acore_world")

# ---- DERIVED ----------------------------------------------------------------
$ErrorActionPreference = "Stop"
$stamp  = Get-Date -Format "yyyy-MM-dd_HHmm"
$dest   = Join-Path $BackupRoot "daily"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
$mysqldump = Join-Path $MysqlBin "mysqldump.exe"

$dumpOpts = @(
    "--defaults-file=$MyCnf",
    "--single-transaction", "--quick",
    "--routines", "--events", "--triggers",
    "--hex-blob", "--default-character-set=utf8mb4"
)

Write-Host "=== WoW DB backup $stamp ==="
$created = @()
foreach ($db in $Databases) {
    $sqlOut = Join-Path $dest "${db}_$stamp.sql"
    Write-Host ">> dumping $db -> $sqlOut"
    & $mysqldump @dumpOpts $db | Out-File -FilePath $sqlOut -Encoding utf8
    if ((Get-Item $sqlOut).Length -lt 1000) {
        throw "$sqlOut is suspiciously small — backup likely failed"
    }
    $created += $sqlOut
}

# ---- compress the set into one zip, then remove the loose .sql files ---------
$zip = Join-Path $dest "wow_$stamp.zip"
Write-Host ">> compressing -> $zip"
Compress-Archive -Path $created -DestinationPath $zip -Force
Remove-Item $created -Force

# ---- RETENTION --------------------------------------------------------------
Write-Host ">> pruning zips older than $KeepDays days"
Get-ChildItem $dest -Filter "*.zip" |
    Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepDays) } |
    ForEach-Object { Write-Host "   delete $($_.Name)"; Remove-Item $_.FullName -Force }

Write-Host "=== done. current daily set: ==="
Get-ChildItem $dest -Filter "*.zip" | Format-Table Name, Length, LastWriteTime

# NOTE: to copy off-machine, add e.g.:
#   Copy-Item $zip -Destination "\\NAS\wow-backups\"
# or use rclone to push to cloud (see 32-backups-offsite-rclone.sh).
