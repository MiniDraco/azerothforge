#!/usr/bin/env bash
# ============================================================================
# 33-security-harden-walkthrough.sh
# End-to-end "lock down a brand-new realm" walkthrough for AzerothCore (Linux).
# Run as a sudo-capable user. Read each block — do NOT paste blind.
# Adapt acore_* -> your DB names. TrinityCore differences noted inline.
# ============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# STEP 0 — facts we assume
#   - Cores already build + run (see lesson 00/01).
#   - DB names: acore_auth, acore_world, acore_characters  (TC: auth, world, characters)
#   - You administer over SSH from one office IP. Replace 203.0.113.5 below.
# ---------------------------------------------------------------------------
ADMIN_IP="203.0.113.5"
DB_PASS="$(openssl rand -base64 24)"          # generate a strong DB password
echo "Generated DB password (store in your secrets manager): ${DB_PASS}"

# ---------------------------------------------------------------------------
# STEP 1 — dedicated non-root OS user to run the cores
#   Expected result: 'acore' user exists, owns the server dir.
# ---------------------------------------------------------------------------
sudo adduser --disabled-password --gecos "" acore || true
sudo chown -R acore:acore /opt/azerothcore        # adjust to your install path

# ---------------------------------------------------------------------------
# STEP 2 — lock MySQL to localhost + a least-privilege user
#   Expected result: 3306 is NOT listening on 0.0.0.0; cores use 'acore' user.
# ---------------------------------------------------------------------------
# 2a. bind-address (Debian/Ubuntu path; CentOS: /etc/my.cnf)
sudo sed -i 's/^bind-address.*/bind-address = 127.0.0.1/' /etc/mysql/mysql.conf.d/mysqld.cnf
sudo systemctl restart mysql

# 2b. create the limited user (NOT root) — paste into mysql -u root -p
sudo mysql -u root <<SQL
CREATE USER IF NOT EXISTS 'acore'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON acore_world.*      TO 'acore'@'localhost';
GRANT ALL PRIVILEGES ON acore_characters.* TO 'acore'@'localhost';
GRANT ALL PRIVILEGES ON acore_auth.*       TO 'acore'@'localhost';
-- read-only user for the website/armory: a web bug can't write the DB
CREATE USER IF NOT EXISTS 'web'@'localhost' IDENTIFIED BY '$(openssl rand -base64 18)';
GRANT SELECT ON acore_characters.* TO 'web'@'localhost';
GRANT SELECT ON acore_world.*      TO 'web'@'localhost';
FLUSH PRIVILEGES;
SQL

# 2c. remove anonymous user, test DB, remote root
sudo mysql_secure_installation

# 2d. verify the bind worked — should show 127.0.0.1:3306 only
sudo ss -ltnp | grep 3306 || echo "3306 not externally listening — good"

# ---------------------------------------------------------------------------
# STEP 3 — point the cores at the limited user
#   Edit authserver.conf AND worldserver.conf LoginDatabaseInfo / WorldDatabaseInfo /
#   CharacterDatabaseInfo:  "127.0.0.1;3306;acore;<DB_PASS>;acore_world"
#   (same line format on TrinityCore)
# ---------------------------------------------------------------------------
echo "Now edit your *.conf *DatabaseInfo lines to user 'acore' with the password above."

# ---------------------------------------------------------------------------
# STEP 4 — host firewall: only the game ports public, everything else private
#   Expected result: 3724 + 8085 world-open; SSH only from ADMIN_IP; DB/SOAP closed.
# ---------------------------------------------------------------------------
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 3724/tcp comment 'auth (realmlist)'
sudo ufw allow 8085/tcp comment 'worldserver'
sudo ufw allow from "${ADMIN_IP}" to any port 22 proto tcp comment 'SSH admin only'
# 3306 (MySQL) and 7878 (SOAP) intentionally NOT opened — localhost only.
sudo ufw enable
sudo ufw status verbose

# ---------------------------------------------------------------------------
# STEP 5 — fail2ban for SSH + auth brute force at the OS firewall
# ---------------------------------------------------------------------------
sudo apt-get install -y fail2ban
sudo tee /etc/fail2ban/jail.d/sshd.local >/dev/null <<'JAIL'
[sshd]
enabled  = true
maxretry = 4
bantime  = 1h
findtime = 10m
JAIL
sudo systemctl restart fail2ban
sudo fail2ban-client status sshd

# ---------------------------------------------------------------------------
# STEP 6 — SSH hardening: key-only, no root login
#   Make sure your key already works BEFORE you disable passwords, or you lock out.
# ---------------------------------------------------------------------------
sudo sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
sudo sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sudo systemctl restart ssh

echo "=========================================================="
echo "DONE. Verify:"
echo "  - nmap from OUTSIDE shows ONLY 3724,8085 open (run from another host)."
echo "  - cores connect to DB as 'acore', not root."
echo "  - you can still SSH in (key, from ADMIN_IP)."
echo "=========================================================="
