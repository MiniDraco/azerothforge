#!/usr/bin/env bash
# =============================================================================
# 32-backups-mysqldump.sh  —  WoW 3.3.5a (AzerothCore / TrinityCore)
# Nightly database backup for a private realm.
#
# What it does:
#   - Dumps auth, characters, world (and an Eluna DB if you use one) to .sql.gz
#   - Uses --single-transaction so it does NOT lock the live DB (InnoDB)
#   - Names files with a timestamp so you keep a history
#   - Verifies the dump is non-empty and prints sizes
#
# Install (Linux):
#   chmod +x 32-backups-mysqldump.sh
#   Put credentials in ~/.my.cnf (see 32-backups-my.cnf) so no password on cmdline
#   Schedule with cron (see 32-backups-crontab.txt)
# =============================================================================
set -euo pipefail

# ---- CONFIG -----------------------------------------------------------------
# AzerothCore default DB names are acore_*; TrinityCore defaults are auth/characters/world.
DB_AUTH="acore_auth"
DB_CHARS="acore_characters"
DB_WORLD="acore_world"
# DB_ELUNA="acore_eluna"     # uncomment if you run the Eluna DB module

BACKUP_ROOT="/srv/backups/wow"     # CHANGE ME — where dumps live
KEEP_DAILY=7                       # keep this many daily dumps (see prune step)
MYSQL_USER="backup"                # a read-only/dump user is plenty (see lesson)
# Password is read from ~/.my.cnf — do NOT hardcode it here.

# ---- DERIVED ----------------------------------------------------------------
STAMP="$(date +%F_%H%M)"           # e.g. 2026-06-06_0300
DEST="${BACKUP_ROOT}/daily"
mkdir -p "${DEST}"

# Common mysqldump flags:
#   --single-transaction : consistent snapshot of InnoDB tables, no table locks
#   --quick              : stream rows instead of buffering (low RAM)
#   --routines --events --triggers : capture stored procs / events / triggers
#   --hex-blob           : safe export of binary columns
#   --default-character-set=utf8mb4 : avoid mojibake on names
DUMP_OPTS="--single-transaction --quick --routines --events --triggers --hex-blob --default-character-set=utf8mb4"

dump_db () {
  local db="$1"
  local out="${DEST}/${db}_${STAMP}.sql.gz"
  echo ">> dumping ${db} -> ${out}"
  mysqldump -u "${MYSQL_USER}" ${DUMP_OPTS} "${db}" | gzip -c > "${out}"
  # sanity check: a real dump is never tiny
  if [ "$(stat -c%s "${out}")" -lt 1000 ]; then
    echo "!! ${out} is suspiciously small — aborting" >&2
    exit 1
  fi
}

echo "=== WoW DB backup ${STAMP} ==="
dump_db "${DB_AUTH}"
dump_db "${DB_CHARS}"      # the irreplaceable one
dump_db "${DB_WORLD}"
# dump_db "${DB_ELUNA}"

# ---- RETENTION: prune daily dumps older than KEEP_DAILY days -----------------
echo ">> pruning daily dumps older than ${KEEP_DAILY} days"
find "${DEST}" -name '*.sql.gz' -type f -mtime "+${KEEP_DAILY}" -print -delete

echo "=== done. current daily set: ==="
ls -lh "${DEST}"
