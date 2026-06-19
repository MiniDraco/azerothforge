#!/usr/bin/env bash
# =============================================================================
# 32-backups-offsite-rclone.sh  —  push local backups OFF the machine.
# A backup on the same disk as the DB dies with the disk. 3-2-1 rule:
#   3 copies, 2 different media, 1 off-site.
#
# Uses rclone (https://rclone.org) which talks to S3, Backblaze B2, Google
# Drive, an SFTP box, a NAS, etc. with one config.
#
# One-time setup:
#   sudo apt install rclone   (or download from rclone.org)
#   rclone config            # create a remote named "offsite"
#
# Then schedule this weekly (see 32-backups-crontab.txt).
# =============================================================================
set -euo pipefail

LOCAL="/srv/backups/wow"          # the folder your dumps land in
REMOTE="offsite:wow-backups"      # rclone remote:path  (CHANGE ME)

echo "=== off-site sync $(date +%F_%H%M) ==="

# 'sync' mirrors LOCAL into REMOTE (deletes on remote what's gone locally,
# so your retention/pruning policy carries over). Use 'copy' instead if you
# want the remote to keep everything forever.
rclone sync "${LOCAL}" "${REMOTE}" \
  --transfers 4 \
  --checksum \
  --log-level INFO

echo ">> verifying remote matches local"
rclone check "${LOCAL}" "${REMOTE}" --one-way

echo "=== off-site sync done ==="

# Cloud-cost tip: dumps are very compressible. The .sql.gz files this kit
# produces are already gzipped, so they upload small. For huge realms,
# enable rclone server-side encryption (a 'crypt' remote) so your players'
# data is encrypted at rest off-site.
