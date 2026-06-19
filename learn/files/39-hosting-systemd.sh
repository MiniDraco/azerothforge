#!/usr/bin/env bash
# =====================================================================
# 39-hosting-systemd.sh
# Install systemd services that auto-START on boot and auto-RESTART on
# crash for AzerothCore / TrinityCore on Linux. This is the cleanest
# Linux "watchdog" - systemd IS the watchdog.
#
# Run as root (sudo). Adjust SERVER_DIR / SERVER_USER for your install.
# =====================================================================
set -euo pipefail

SERVER_DIR="/home/acore/azerothcore/env/dist/bin"   # where authserver/worldserver live
SERVER_USER="acore"                                  # NON-root user that runs the cores

# ---------- authserver service ----------
cat >/etc/systemd/system/acore-auth.service <<EOF
[Unit]
Description=AzerothCore authserver
After=network.target mysql.service
Wants=mysql.service

[Service]
Type=simple
User=${SERVER_USER}
WorkingDirectory=${SERVER_DIR}
ExecStart=${SERVER_DIR}/authserver
Restart=always          # restart on ANY exit (crash or kill)
RestartSec=5            # wait 5s before relaunch (avoid crash-loop hammering)
StartLimitIntervalSec=0 # never give up restarting

[Install]
WantedBy=multi-user.target
EOF

# ---------- worldserver service ----------
# NOTE: worldserver has an interactive console. Running it under systemd
# detaches that console. To send GM commands use SOAP or `.server` via an
# admin tool, OR run worldserver inside tmux/screen instead (see lesson).
cat >/etc/systemd/system/acore-world.service <<EOF
[Unit]
Description=AzerothCore worldserver
After=network.target mysql.service acore-auth.service
Wants=mysql.service

[Service]
Type=simple
User=${SERVER_USER}
WorkingDirectory=${SERVER_DIR}
ExecStart=${SERVER_DIR}/worldserver
Restart=always
RestartSec=10
StartLimitIntervalSec=0
# Give the world a moment to flush on shutdown instead of a hard kill:
TimeoutStopSec=120
KillSignal=SIGINT       # SIGINT triggers a clean worldserver shutdown

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now acore-auth.service
systemctl enable --now acore-world.service

echo "Done. Useful commands:"
echo "  systemctl status acore-world        # is it up?"
echo "  journalctl -u acore-world -f        # live logs"
echo "  systemctl restart acore-world       # manual restart"
