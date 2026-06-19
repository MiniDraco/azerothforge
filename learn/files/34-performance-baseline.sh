#!/usr/bin/env bash
# 34-performance-baseline.sh
# Capture a BEFORE/AFTER performance baseline so you can prove a change helped
# (or didn't). Run it during a busy hour, make ONE change, restart, run it again,
# and diff the two output files. "Measure first" — this is the file that does it.
#
# Usage:
#   ./34-performance-baseline.sh before
#   ... make exactly one change (e.g. lower Visibility.Distance.Continents), restart ...
#   ./34-performance-baseline.sh after
#   diff perf-before.txt perf-after.txt
#
# Edit these for your install:
SOAP_USER="GMACCOUNT"          # an account with GM/console rights
SOAP_PASS="GMPASSWORD"
SOAP_HOST="127.0.0.1"
SOAP_PORT="7878"               # worldserver.conf SOAP.Port (enable SOAP first!)
MYSQL_USER="root"
MYSQL_PASS="rootpass"
MYSQL_HOST="127.0.0.1"
WORLD_DB="acore_world"         # TrinityCore: "world"
CHAR_DB="acore_characters"     # TrinityCore: "characters"

TAG="${1:-snapshot}"
OUT="perf-${TAG}.txt"

soap() {
  # Fire a console command over SOAP and print the raw result.
  curl -s -m 10 --user "${SOAP_USER}:${SOAP_PASS}" \
    -H 'Content-Type: text/xml' \
    --data "<?xml version=\"1.0\" encoding=\"UTF-8\"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV=\"http://schemas.xmlsoap.org/soap/envelope/\" xmlns:ns1=\"urn:AC\">
<SOAP-ENV:Body><ns1:executeCommand><command>$1</command></ns1:executeCommand></SOAP-ENV:Body>
</SOAP-ENV:Envelope>" \
    "http://${SOAP_HOST}:${SOAP_PORT}/" | sed -e 's/<[^>]*>//g'
}

mysql_q() {
  mysql -u"${MYSQL_USER}" -p"${MYSQL_PASS}" -h"${MYSQL_HOST}" -N -B -e "$1"
}

{
  echo "=== PERFORMANCE BASELINE [${TAG}] $(date) ==="
  echo
  echo "--- .server info (uptime, players, AVG TICK DIFF ms) ---"
  soap "server info"
  echo
  echo "--- InnoDB buffer pool size (bytes) vs DB on-disk size (MB) ---"
  mysql_q "SHOW VARIABLES LIKE 'innodb_buffer_pool_size';"
  mysql_q "SELECT table_schema AS db, ROUND(SUM(data_length+index_length)/1024/1024,1) AS mb
           FROM information_schema.tables
           WHERE table_schema IN ('${WORLD_DB}','${CHAR_DB}') GROUP BY table_schema;"
  echo
  echo "--- InnoDB buffer-pool read-hit ratio (want >= 99.9%) ---"
  mysql_q "SELECT ROUND(100*(1-(
             (SELECT VARIABLE_VALUE FROM information_schema.global_status WHERE VARIABLE_NAME='Innodb_buffer_pool_reads')/
             (SELECT VARIABLE_VALUE FROM information_schema.global_status WHERE VARIABLE_NAME='Innodb_buffer_pool_read_requests')
           )),4) AS hit_ratio_pct;"
  echo
  echo "--- Slow queries seen so far (counter) ---"
  mysql_q "SHOW GLOBAL STATUS LIKE 'Slow_queries';"
  echo
  echo "--- Threads currently running in MySQL ---"
  mysql_q "SHOW GLOBAL STATUS LIKE 'Threads_running';"
  echo
  echo "=== END ${TAG} ==="
} | tee "${OUT}"

echo
echo "Wrote ${OUT}. After your change + restart, run again with a different tag and:"
echo "  diff perf-before.txt perf-after.txt"
