#!/usr/bin/env bash
# =====================================================================
# 39-hosting-monitor.sh
# Lightweight uptime monitor: checks the auth (3724) and world (8085)
# ports are accepting connections; alerts a Discord webhook if either is
# down. Run from cron every minute so YOU find out before your players do.
#
# cron:  * * * * *  /home/acore/39-hosting-monitor.sh
# Needs: bash, /dev/tcp (built-in), curl (for the webhook).
# =====================================================================
set -uo pipefail

HOST="127.0.0.1"                 # check locally; the firewall handles the edge
AUTH_PORT=3724
WORLD_PORT=8085
WEBHOOK="https://discord.com/api/webhooks/XXXX/YYYY"   # your Discord webhook URL
STATE_DIR="/tmp/wow-monitor"
mkdir -p "$STATE_DIR"

# Returns 0 if the TCP port accepts a connection within 3 seconds.
port_open() {
    local host="$1" port="$2"
    timeout 3 bash -c ">/dev/tcp/${host}/${port}" 2>/dev/null
}

alert() {
    local msg="$1"
    curl -fsS -H "Content-Type: application/json" \
        -d "{\"content\": \"$(date '+%H:%M') $msg\"}" "$WEBHOOK" >/dev/null || true
}

# Check a service, alert only on a STATE CHANGE (up->down or down->up),
# so you get one ping per outage, not one per minute.
check() {
    local name="$1" port="$2" flag="${STATE_DIR}/${name}.down"
    if port_open "$HOST" "$port"; then
        if [ -f "$flag" ]; then
            alert ":white_check_mark: **${name}** (port ${port}) is back UP"
            rm -f "$flag"
        fi
    else
        if [ ! -f "$flag" ]; then
            alert ":rotating_light: **${name}** (port ${port}) is DOWN"
            touch "$flag"
        fi
    fi
}

check "authserver" "$AUTH_PORT"
check "worldserver" "$WORLD_PORT"

# Bonus: disk-full kills a realm silently. Warn over 90%.
USE=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if [ "${USE:-0}" -ge 90 ]; then
    alert ":warning: Disk on / is ${USE}% full"
fi
