#!/usr/bin/env bash
# =============================================================================
# 32-backups-restore.sh  —  Restore-TEST a WoW DB dump into a scratch database.
#
# The golden rule: a backup you have never restored is not a backup.
# This script restores a .sql.gz dump into a *throwaway* database, counts a few
# tables, and drops it again — proving the dump is good WITHOUT touching live.
#
# Usage:
#   ./32-backups-restore.sh /srv/backups/wow/daily/acore_characters_2026-06-06_0300.sql.gz
#
# To restore for REAL after a disaster, see RESTORE-FOR-REAL at the bottom.
# =============================================================================
set -euo pipefail

DUMP="${1:?usage: $0 path/to/dump.sql.gz}"
SCRATCH="restore_test_$$"          # unique scratch DB name ($$ = PID)
MYSQL_USER="root"                  # restore needs CREATE/DROP rights

echo ">> creating scratch DB ${SCRATCH}"
mysql -u "${MYSQL_USER}" -e "CREATE DATABASE \`${SCRATCH}\` DEFAULT CHARSET utf8mb4;"

cleanup () {
  echo ">> dropping scratch DB ${SCRATCH}"
  mysql -u "${MYSQL_USER}" -e "DROP DATABASE IF EXISTS \`${SCRATCH}\`;"
}
trap cleanup EXIT

echo ">> restoring ${DUMP} into ${SCRATCH} (this can take a while)"
gunzip -c "${DUMP}" | mysql -u "${MYSQL_USER}" "${SCRATCH}"

echo ">> sanity checks:"
mysql -u "${MYSQL_USER}" "${SCRATCH}" -e "
  SELECT COUNT(*) AS tables_restored
  FROM information_schema.tables WHERE table_schema='${SCRATCH}';"

# If this looks like the characters DB, prove characters actually came back.
if mysql -u "${MYSQL_USER}" "${SCRATCH}" -e "SHOW TABLES LIKE 'characters';" | grep -q characters; then
  mysql -u "${MYSQL_USER}" "${SCRATCH}" -e "SELECT COUNT(*) AS character_rows FROM characters;"
fi

echo ">> RESTORE TEST PASSED for ${DUMP}"

# =============================================================================
# RESTORE-FOR-REAL (do this only during a real recovery, server STOPPED):
#   1) Stop worldserver + authserver.
#   2) gunzip -c dump.sql.gz | mysql -u root acore_characters
#      (the dump from this kit already targets the right DB; for a fresh DB:
#       mysql -u root -e "CREATE DATABASE acore_characters CHARSET utf8mb4;" first)
#   3) Start the servers, log in, verify a known character.
# =============================================================================
