#!/usr/bin/env bash
# =============================================================================
# 30-server-config-walkthrough.sh
# Complete start-to-finish setup of a "Friendly Mid-Rate" AzerothCore realm
# named "Cheeky Bugger" reachable from the public internet.
#
# This is a READABLE RECIPE, not a turnkey installer — run the steps that match
# your setup. Replace 203.0.113.10 with YOUR public IP/domain everywhere.
# Assumes a built AzerothCore in ~/azerothcore/env/dist/ (adjust paths to yours).
# =============================================================================

set -euo pipefail

DIST=~/azerothcore/env/dist          # where bin/ and etc/ live
ETC="$DIST/etc"
PUBLIC_ADDR="203.0.113.10"           # <-- YOUR public IP or domain
DB_USER="acore"
DB_PASS="acore"

# -----------------------------------------------------------------------------
# STEP 1 — Copy the .dist templates to live .conf files (the golden rule)
# -----------------------------------------------------------------------------
cp -n "$ETC/worldserver.conf.dist" "$ETC/worldserver.conf"
cp -n "$ETC/authserver.conf.dist"  "$ETC/authserver.conf"
echo "[1] Copied .dist -> .conf (existing copies left untouched by -n)"

# -----------------------------------------------------------------------------
# STEP 2 — Apply mid-rate identity to worldserver.conf
# (sed -i edits in place; each replaces the WHOLE line by key name)
# -----------------------------------------------------------------------------
setkey() { # setkey <file> <Key> <Value>
  local f="$1" k="$2" v="$3"
  if grep -qE "^\s*$k\s*=" "$f"; then
    sed -i -E "s|^\s*$k\s*=.*|$k = $v|" "$f"
  else
    echo "$k = $v" >> "$f"   # key not in this build's .dist — append it
  fi
}

W="$ETC/worldserver.conf"
setkey "$W" "Rate.XP.Kill"          5
setkey "$W" "Rate.XP.Quest"         5
setkey "$W" "Rate.XP.Quest.DF"      5
setkey "$W" "Rate.XP.Explore"       5
setkey "$W" "Rate.XP.Pet"           5
setkey "$W" "Rate.Drop.Money"       2
setkey "$W" "Rate.Reputation.Gain"  3
setkey "$W" "StartPlayerMoney"      1000000        # 100 gold (copper)
setkey "$W" "MinDualSpecLevel"      10
setkey "$W" "PlayerSaveInterval"    300000         # 5 min, not 15
setkey "$W" "GM.Visible"            0
setkey "$W" "AllowTwoSide.Accounts" 1
echo "[2] Mid-rate identity written to worldserver.conf"

# -----------------------------------------------------------------------------
# STEP 3 — Point the DB connections + bind addresses (the connection chain)
# -----------------------------------------------------------------------------
setkey "$W" "WorldDatabaseInfo"      "\"127.0.0.1;3306;$DB_USER;$DB_PASS;acore_world\""
setkey "$W" "CharacterDatabaseInfo"  "\"127.0.0.1;3306;$DB_USER;$DB_PASS;acore_characters\""
setkey "$W" "LoginDatabaseInfo"      "\"127.0.0.1;3306;$DB_USER;$DB_PASS;acore_auth\""
setkey "$W" "WorldServerPort"        8085

A="$ETC/authserver.conf"
setkey "$A" "LoginDatabaseInfo" "\"127.0.0.1;3306;$DB_USER;$DB_PASS;acore_auth\""
setkey "$A" "BindIP"            "\"0.0.0.0\""       # listen on all NICs, not just localhost
setkey "$A" "RealmServerPort"   3724
setkey "$A" "WrongPass.MaxCount" 5
setkey "$A" "WrongPass.BanTime"  600
echo "[3] DB connections + bind addresses set"

# -----------------------------------------------------------------------------
# STEP 4 — Register the realm in the auth DB (THE step people forget)
# address = PUBLIC IP so remote players reach the WORLD server; port = 8085.
# -----------------------------------------------------------------------------
mysql -u"$DB_USER" -p"$DB_PASS" acore_auth <<SQL
INSERT INTO realmlist (id, name, address, localAddress, localSubnetMask, port, icon, flag, timezone, allowedSecurityLevel)
VALUES (1, 'Cheeky Bugger', '$PUBLIC_ADDR', '127.0.0.1', '255.255.255.0', 8085, 0, 0, 1, 0)
ON DUPLICATE KEY UPDATE
  name='Cheeky Bugger', address='$PUBLIC_ADDR', localAddress='127.0.0.1',
  port=8085, icon=0, flag=0, allowedSecurityLevel=0;
SQL
echo "[4] realmlist row id=1 -> $PUBLIC_ADDR:8085"

# -----------------------------------------------------------------------------
# STEP 5 — Open the firewall (Linux example; do the equivalent on your host)
# -----------------------------------------------------------------------------
sudo ufw allow 3724/tcp comment 'WoW auth'  || true
sudo ufw allow 8085/tcp comment 'WoW world' || true
echo "[5] Firewall: 3724 (auth) + 8085 (world) opened"

# -----------------------------------------------------------------------------
# STEP 6 — Create a play account so you can log in
# (run inside the worldserver console once it's up; shown here for reference)
# -----------------------------------------------------------------------------
cat <<'NOTE'
[6] In the worldserver console, create your account:
      account create cheeky hunter2
      account set gmlevel cheeky 3 -1     # 3 = full GM on every realm
      account set addon cheeky 2          # 2 = WotLK expansion unlocked
NOTE

# -----------------------------------------------------------------------------
# STEP 7 — Start the servers
# -----------------------------------------------------------------------------
echo "[7] Start authserver, then worldserver:"
echo "      cd $DIST/bin && ./authserver &"
echo "      cd $DIST/bin && ./worldserver"

# -----------------------------------------------------------------------------
# CLIENT SIDE — on the PLAYER'S machine, edit WoW/Data/enUS/realmlist.wtf:
#   set realmlist "203.0.113.10"
# Expected in-game result: launch 3.3.5a client -> log in with cheeky/hunter2 ->
# "Cheeky Bugger" appears in realm list -> enter world -> killing a mob shows
# ~5x the normal XP, quest turn-ins give 100g seed money is already in the bag,
# and another machine on the internet can connect identically.
# =============================================================================
