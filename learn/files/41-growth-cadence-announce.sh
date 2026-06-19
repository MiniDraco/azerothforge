#!/usr/bin/env bash
# ===========================================================================
# 41-growth-cadence-announce.sh
# A tiny "heartbeat" automation that makes a small realm feel alive and cared
# for - the #1 retention signal (Lesson 41). It drives content cadence by:
#   * announcing the scheduled weekly event in-game (via SOAP), and
#   * posting the same announcement to your Discord (via a webhook).
#
# Run it from cron so events happen on a predictable schedule even when you're
# busy. Predictability ("Friday is always world-boss night") is what turns
# curious visitors into regulars.
#
# Deps: bash, curl. The worldserver must be running with SOAP enabled (Lesson 31).
# Schedule with crontab, e.g. every Friday 19:00 server time:
#     0 19 * * 5  /path/to/41-growth-cadence-announce.sh worldboss
# ===========================================================================
set -euo pipefail

# ---- CONFIG ---------------------------------------------------------------
SOAP_HOST="127.0.0.1"          # keep SOAP on localhost (Lesson 33)
SOAP_PORT="7878"
SOAP_USER="soapbot"            # dedicated GM account, gmlevel 3
SOAP_PASS="CHANGE-ME-soap-account-password"
SOAP_URI="urn:AC"              # urn:AC = AzerothCore, urn:TC = TrinityCore

DISCORD_WEBHOOK="https://discord.com/api/webhooks/CHANGE/ME"

# Event presets: key -> "in-game announce text :: discord text"
declare -A EVENTS
EVENTS[worldboss]="A world boss spawns in 15 minutes! Gather your raid.::**World Boss Night** starts in 15 minutes - get online!"
EVENTS[doublexp]="Double XP weekend is LIVE! Happy leveling.::**Double XP Weekend** is live all weekend. Bring a friend!"
EVENTS[arena]="Arena tournament sign-ups close in 30 minutes!::**Arena Tournament** sign-ups close in 30 min. Prizes await."
EVENTS[festival]="The seasonal festival has begun in the capital cities!::**Seasonal Festival** has begun - special vendors & cosmetics await."

# ---- ARGS -----------------------------------------------------------------
EVENT_KEY="${1:-}"
if [[ -z "${EVENT_KEY}" || -z "${EVENTS[$EVENT_KEY]:-}" ]]; then
  echo "Usage: $0 <event>   where <event> is one of: ${!EVENTS[*]}" >&2
  exit 1
fi

INGAME_TEXT="${EVENTS[$EVENT_KEY]%%::*}"
DISCORD_TEXT="${EVENTS[$EVENT_KEY]##*::}"

# ---- 1. IN-GAME ANNOUNCE VIA SOAP -----------------------------------------
# Builds the SOAP envelope for the worldserver's single method, executeCommand,
# running `.announce <text>`. We escape XML special chars in the text.
xml_escape() {
  printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}
SAFE_TEXT="$(xml_escape "announce ${INGAME_TEXT}")"

read -r -d '' SOAP_BODY <<XML || true
<?xml version="1.0" encoding="UTF-8"?>
<SOAP-ENV:Envelope xmlns:SOAP-ENV="http://schemas.xmlsoap.org/soap/envelope/"
  xmlns:ns1="${SOAP_URI}">
  <SOAP-ENV:Body>
    <ns1:executeCommand>
      <command>${SAFE_TEXT}</command>
    </ns1:executeCommand>
  </SOAP-ENV:Body>
</SOAP-ENV:Envelope>
XML

echo "[cadence] announcing in-game: ${INGAME_TEXT}"
curl -s --fail \
  -u "${SOAP_USER}:${SOAP_PASS}" \
  -H 'Content-Type: text/xml' \
  -d "${SOAP_BODY}" \
  "http://${SOAP_HOST}:${SOAP_PORT}/" >/dev/null \
  && echo "[cadence] in-game announce OK" \
  || echo "[cadence] WARNING: SOAP announce failed (is worldserver up?)" >&2

# ---- 2. POST TO DISCORD VIA WEBHOOK ---------------------------------------
echo "[cadence] posting to Discord"
curl -s --fail \
  -H 'Content-Type: application/json' \
  -d "$(printf '{"content": %s}' "$(printf '%s' "$DISCORD_TEXT" | python3 -c 'import json,sys; print(json.dumps(sys.stdin.read()))')")" \
  "${DISCORD_WEBHOOK}" >/dev/null \
  && echo "[cadence] Discord post OK" \
  || echo "[cadence] WARNING: Discord webhook failed" >&2

echo "[cadence] done: ${EVENT_KEY}"
