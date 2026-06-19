#!/usr/bin/env bash
# =====================================================================
# 39-hosting-firewall.sh
# Lock a Linux VPS down to ONLY the ports a WoW realm needs, using ufw.
# Open: 3724 (auth), 8085 (world), and SSH (locked to your admin IP).
# Everything else - including MySQL 3306 and SOAP 7878 - stays closed
# to the internet (they bind to localhost; the firewall is belt+braces).
#
# Run as root.  EDIT $ADMIN_IP first or you can lock yourself out of SSH.
# =====================================================================
set -euo pipefail

ADMIN_IP="203.0.113.10"     # <-- YOUR home/office IP. Find it: curl ifconfig.me
SSH_PORT="22"               # match your sshd_config Port

# Default-deny inbound, allow all outbound.
ufw default deny incoming
ufw default allow outgoing

# --- Game ports: open to the world ---
ufw allow 3724/tcp comment 'WoW authserver'
ufw allow 8085/tcp comment 'WoW worldserver'

# --- SSH: ONLY from your admin IP (huge brute-force reduction) ---
ufw allow from "${ADMIN_IP}" to any port "${SSH_PORT}" proto tcp comment 'SSH admin only'

# --- Things that must NEVER be world-open (they are denied by default,
#     listed here only to document intent):
#       3306  MySQL   -> bind-address = 127.0.0.1 in MySQL config
#       7878  SOAP    -> SOAP.IP = 127.0.0.1 in worldserver.conf
#       3443  TrinityCore SOAP default (if used)

# Enable. --force skips the interactive y/n prompt.
ufw --force enable
ufw status verbose

echo
echo "Now install fail2ban to auto-ban brute-forcers on the open ports:"
echo "  apt install fail2ban -y && systemctl enable --now fail2ban"
echo "See lesson 33 (Security) for the matching authserver WrongPass.* settings."
