#!/usr/bin/env bash
# ==========================================================================
#  30-server-config-presets.sh
#  Swap your worldserver.conf RATE block between named "identity" presets.
#  Usage:   ./30-server-config-presets.sh blizzlike   /path/to/worldserver.conf
#           ./30-server-config-presets.sh midrate     /path/to/worldserver.conf
#           ./30-server-config-presets.sh fun         /path/to/worldserver.conf
#  It edits keys IN PLACE (with a .bak backup) so other settings are untouched.
#  Restart worldserver afterwards (rates are not hot-reloadable).
# ==========================================================================
set -euo pipefail

PRESET="${1:-}"
CONF="${2:-}"

if [[ -z "$PRESET" || -z "$CONF" ]]; then
  echo "usage: $0 <blizzlike|midrate|fun> /path/to/worldserver.conf"; exit 1
fi
if [[ ! -f "$CONF" ]]; then
  echo "ERROR: config not found: $CONF"; exit 1
fi

# define each preset: KEY=VALUE pairs
declare -A blizzlike=( [Rate.XP.Kill]=1 [Rate.XP.Quest]=1 [Rate.Drop.Money]=1
  [Rate.Drop.Item.Rare]=1 [Rate.Drop.Item.Epic]=1 [Rate.Honor]=1
  [Rate.Reputation.Gain]=1 [Rate.Rest.InGame]=1 )

declare -A midrate=( [Rate.XP.Kill]=5 [Rate.XP.Quest]=5 [Rate.Drop.Money]=2
  [Rate.Drop.Item.Rare]=2 [Rate.Drop.Item.Epic]=2 [Rate.Honor]=2
  [Rate.Reputation.Gain]=3 [Rate.Rest.InGame]=2 )

declare -A fun=( [Rate.XP.Kill]=15 [Rate.XP.Quest]=15 [Rate.Drop.Money]=5
  [Rate.Drop.Item.Rare]=4 [Rate.Drop.Item.Epic]=3 [Rate.Honor]=5
  [Rate.Reputation.Gain]=10 [Rate.Rest.InGame]=4 )

# pick the requested preset by name (bash nameref)
declare -n CHOSEN="$PRESET" 2>/dev/null || { echo "unknown preset: $PRESET"; exit 1; }

cp -f "$CONF" "${CONF}.bak.$(date +%s)"
echo "Backed up $CONF"

for KEY in "${!CHOSEN[@]}"; do
  VAL="${CHOSEN[$KEY]}"
  # replace an existing "Key = value" line; escape dots in the key for the regex
  ESC=$(printf '%s' "$KEY" | sed 's/\./\\./g')
  if grep -qE "^\s*${ESC}\s*=" "$CONF"; then
    sed -i -E "s|^(\s*${ESC}\s*=).*|\1 ${VAL}|" "$CONF"
  else
    echo "${KEY} = ${VAL}" >> "$CONF"   # append if missing
  fi
  printf "  set %-26s = %s\n" "$KEY" "$VAL"
done

echo "Done. Preset '${PRESET}' applied to $CONF"
echo "Now restart worldserver for rates to take effect."
