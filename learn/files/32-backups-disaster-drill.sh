#!/usr/bin/env bash
# 32-backups-disaster-drill.sh — end-to-end disaster-recovery drill on a SPARE/dev box.
# Proves your backups + git content can rebuild a dead realm. NEVER run against production.
#
# Scenario: "the characters disk died at 03:14, the box is gone." You have:
#   - last night's gzipped dumps in $BACKUP_DIR
#   - your world content in a git repo at $CONTENT_REPO
#
# Usage:  ./32-backups-disaster-drill.sh
# Expects MySQL/MariaDB reachable with a root-ish account via ~/.my.cnf or DEFAULTS below.
set -euo pipefail

# ---- config -----------------------------------------------------------------
DEFAULTS="$HOME/.my-backup.cnf"          # [client] user=... password=... (chmod 600)
BACKUP_DIR="/srv/backups/wow/daily"
CONTENT_REPO="/srv/realm-content"        # your git'd SQL (world content)
DB_PREFIX="acore"                        # AzerothCore: acore  |  TrinityCore: "" (empty)
DATE_TAG="$(date +%F)"
MYSQL=(mysql --defaults-file="$DEFAULTS")
# -----------------------------------------------------------------------------

db() { [ -n "$DB_PREFIX" ] && echo "${DB_PREFIX}_$1" || echo "$1"; }
latest() { ls -t "$BACKUP_DIR"/$(db "$1")_*.sql.gz 2>/dev/null | head -1; }

echo "== STEP 0: confirm servers are DOWN =="
pgrep -x worldserver && { echo "ABORT: worldserver running. Stop it first."; exit 1; }
pgrep -x authserver  && { echo "ABORT: authserver running. Stop it first.";  exit 1; }
echo "ok, no live cores"

echo "== STEP 1: recreate empty databases (utf8mb4) =="
for d in auth characters world; do
  "${MYSQL[@]}" -e "DROP DATABASE IF EXISTS \`$(db $d)\`;
                    CREATE DATABASE \`$(db $d)\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
  echo "  created $(db $d)"
done

echo "== STEP 2: restore IRREPLACEABLE dumps (characters, auth) =="
for d in characters auth; do
  f="$(latest "$d")"
  [ -z "$f" ] && { echo "ABORT: no dump found for $(db $d)"; exit 1; }
  echo "  restoring $d from $f"
  t0=$(date +%s)
  gunzip -c "$f" | "${MYSQL[@]}" "$(db $d)"
  echo "  $d restored in $(( $(date +%s) - t0 ))s"
done

echo "== STEP 3: REBUILD reproducible world DB from git content =="
# Option A (AzerothCore): let the core's dbimport rebuild base world, then apply your module SQL.
# Option B (shown): replay your tracked SQL straight into the fresh world DB.
if [ -d "$CONTENT_REPO/sql/world" ]; then
  for sql in "$CONTENT_REPO"/sql/world/*.sql; do
    echo "  applying $(basename "$sql")"
    "${MYSQL[@]}" "$(db world)" < "$sql"
  done
else
  echo "  WARNING: no $CONTENT_REPO/sql/world — restore world from a dump instead:"
  f="$(latest world)"; [ -n "$f" ] && gunzip -c "$f" | "${MYSQL[@]}" "$(db world)"
fi

echo "== STEP 4: sanity counts (proof it's real, not empty) =="
chars=$("${MYSQL[@]}" -N -e "SELECT COUNT(*) FROM \`$(db characters)\`.characters;")
accts=$("${MYSQL[@]}" -N -e "SELECT COUNT(*) FROM \`$(db auth)\`.account;")
items=$("${MYSQL[@]}" -N -e "SELECT COUNT(*) FROM \`$(db world)\`.item_template;")
echo "  characters.characters = $chars  (expect > 0)"
echo "  auth.account          = $accts  (expect > 0)"
echo "  world.item_template   = $items  (expect ~ tens of thousands)"
[ "$chars" -gt 0 ] && [ "$accts" -gt 0 ] && [ "$items" -gt 0 ] \
  && echo "== DRILL PASSED ==" \
  || { echo "== DRILL FAILED: a DB came back empty =="; exit 1; }

echo "Now start the cores on this box and log in a known character to finish verification."
