#!/usr/bin/env bash
# 39-hosting-golive-walkthrough.sh
# ------------------------------------------------------------------------------
# A COMPLETE, in-order "bare VPS -> public realm" walkthrough for AzerothCore
# 3.3.5a (native build path). TrinityCore differences are noted with # TC:.
# This is meant to be READ and adapted, not blindly executed - edit the
# CAPITALISED variables first. Each block shows the EXPECTED result.
# ------------------------------------------------------------------------------

# === EDIT THESE FIRST =========================================================
PUBLIC_IP="203.0.113.5"          # your VPS's real public IPv4 (from your provider panel)
DOMAIN="logon.yourrealm.net"     # the A record you will point at PUBLIC_IP
ADMIN_IP="198.51.100.22"         # YOUR home/office IP (https://ifconfig.me) - SSH is locked to this
DB_USER="acore"                  # MySQL app user the cores use
DB_PASS="change_me_strong"       # MySQL app password (must match *.conf)
# AzerothCore DB names. TC: auth / world / characters
AUTH_DB="acore_auth"; WORLD_DB="acore_world"; CHAR_DB="acore_characters"
# ==============================================================================

set -euo pipefail

# --- STEP 1: create a non-root user that owns the cores ------------------------
# Never run worldserver as root. If it is exploited, the blast radius is this
# user only.  Expected: 'whoami' later prints 'acore', not 'root'.
sudo adduser --disabled-password --gecos "" acore
sudo usermod -aG sudo acore        # optional: lets acore use sudo for setup

# --- STEP 2: DNS (do this at your registrar/Cloudflare, NOT on the box) --------
# Create an A record:   logon.yourrealm.net  ->  203.0.113.5   TTL 300
# Verify from the VPS once it propagates. Expected: the dig answer == PUBLIC_IP.
dig +short "$DOMAIN"
# -> 203.0.113.5     (if blank, DNS hasn't propagated yet; wait, don't proceed)

# --- STEP 3: lock MySQL to localhost ------------------------------------------
# Port 3306 must NEVER face the internet. Expected: 'ss -tlnp' shows 3306 on
# 127.0.0.1 only, never 0.0.0.0.
sudo sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' /etc/mysql/mariadb.conf.d/50-server.cnf
sudo systemctl restart mariadb
sudo mysql_secure_installation     # answer Y to remove anon user/test DB/remote root
ss -tlnp | grep 3306
# -> LISTEN 0 ... 127.0.0.1:3306    (good)   |   0.0.0.0:3306 == EXPOSED, fix it

# --- STEP 4: firewall - open ONLY the two player ports + SSH-from-you ----------
# Expected after this: 'ufw status' shows 3724, 8085 ALLOW Anywhere, and 22 only
# from ADMIN_IP. Everything else denied.
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow from "$ADMIN_IP" to any port 22 proto tcp   # SSH locked to you
sudo ufw allow 3724/tcp    # authserver (logon)
sudo ufw allow 8085/tcp    # worldserver (game)
sudo ufw --force enable
sudo ufw status verbose

# --- STEP 5: set the realmlist row to the PUBLIC address -----------------------
# THE most-fumbled step. A fresh install ships address=127.0.0.1 which only
# works from the box itself. Expected: SELECT shows your DOMAIN, port 8085.
mysql -u "$DB_USER" -p"$DB_PASS" "$AUTH_DB" <<SQL
UPDATE realmlist
   SET address        = '${DOMAIN}',   -- public name handed to internet players
       localAddress   = '127.0.0.1',   -- same-box clients loop back fast
       localSubnetMask= '255.255.255.0',
       port           = 8085,          -- MUST match worldserver's WorldServerPort
       flag           = 0,             -- 0 = online/normal (2 = offline, 1 = invalid)
       gamebuild      = 12340          -- 3.3.5a build gate
 WHERE id = 1;
SELECT id, name, address, localAddress, port, flag, gamebuild FROM realmlist;
SQL
# -> 1 | YourRealm | logon.yourrealm.net | 127.0.0.1 | 8085 | 0 | 12340

# --- STEP 6: confirm the conf files agree -------------------------------------
# worldserver.conf:  RealmID = 1  (matches realmlist.id) ; WorldServerPort = 8085
# authserver.conf:   RealmServerPort = 3724  (the logon port)
# Both should have BindIP = 0.0.0.0 so they listen on the public interface.
grep -E 'RealmID|WorldServerPort|BindIP' /home/acore/azerothcore/env/dist/etc/worldserver.conf
grep -E 'RealmServerPort|BindIP'         /home/acore/azerothcore/env/dist/etc/authserver.conf
# TC: keys are the same names; SOAP default port is 3443 (AC: 7878).

# --- STEP 7: install systemd units so the cores auto-start + auto-restart ------
# (see files/39-hosting-systemd.sh for the full unit files). Expected: both
# 'active (running)'.
sudo systemctl enable --now acore-auth.service
sudo systemctl enable --now acore-world.service
systemctl is-active acore-auth.service acore-world.service
# -> active
# -> active

# --- STEP 8: prove the ports are actually listening on the public IP ----------
# Expected: both lines present, bound to 0.0.0.0 (all interfaces), not 127.0.0.1.
ss -tlnp | grep -E '3724|8085'
# -> LISTEN 0 ... 0.0.0.0:3724  (authserver)
# -> LISTEN 0 ... 0.0.0.0:8085  (worldserver)

# --- STEP 9: external reachability test (run from ANOTHER machine) ------------
# From your laptop on a DIFFERENT network (phone hotspot), not the VPS:
#   nc -vz logon.yourrealm.net 3724   -> "succeeded"
#   nc -vz logon.yourrealm.net 8085   -> "succeeded"
# If 3724 succeeds but 8085 fails: firewall/realmlist port problem (see lesson).

# --- STEP 10: point the client and log in -------------------------------------
# In the player's WoW: Data/enUS/realmlist.wtf must contain EXACTLY:
#   set realmlist logon.yourrealm.net
# Launch 3.3.5a (build 12340), create an account on your website, log in.
# Expected: realm shows GREEN (online), you enter the world from the internet.
echo "Go-live walkthrough complete. Final proof = log in from a phone hotspot."
