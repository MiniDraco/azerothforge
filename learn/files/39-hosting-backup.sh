#!/usr/bin/env bash
# =====================================================================
# 39-hosting-backup.sh
# Nightly off-machine backup of all three WoW databases, with rotation.
# Dumps auth + characters + world, compresses, copies off-box, prunes old.
#
# Schedule with cron (run `crontab -e`):
#   30 4 * * *  /home/acore/39-hosting-backup.sh >> /home/acore/backup.log 2>&1
#   (every day at 04:30 server time)
# =====================================================================
set -euo pipefail

# --- config ---
DB_USER="acore"
DB_PASS="your-db-password"
DB_HOST="127.0.0.1"
DBS=("acore_auth" "acore_characters" "acore_world")   # TrinityCore: auth characters world
DEST="/home/acore/backups"
KEEP_DAYS=14                                           # retention
STAMP="$(date +%Y-%m-%d_%H%M)"

mkdir -p "$DEST"

# --- dump each DB (characters = most precious; never skip it) ---
for db in "${DBS[@]}"; do
    out="${DEST}/${db}_${STAMP}.sql.gz"
    echo "Dumping ${db} -> ${out}"
    mysqldump --single-transaction --quick --routines --triggers \
        -h "$DB_HOST" -u "$DB_USER" -p"$DB_PASS" "$db" | gzip > "$out"
done

# --- OPTIONAL: copy off-box so a dead VPS doesn't take backups with it ---
# rsync -az "$DEST"/ user@backup-host:/srv/wow-backups/      # another server
# rclone copy "$DEST" remote:wow-backups                     # S3/B2/Drive via rclone

# --- prune anything older than KEEP_DAYS ---
find "$DEST" -name "*.sql.gz" -type f -mtime +"$KEEP_DAYS" -delete

echo "Backup complete: $(ls -1 "$DEST"/*_"${STAMP}".sql.gz | wc -l) files for ${STAMP}"

# RESTORE (when you need it):
#   gunzip < acore_characters_2026-06-06_0430.sql.gz | \
#     mysql -u acore -p acore_characters
# A backup you've never test-restored is a wish, not a backup.
