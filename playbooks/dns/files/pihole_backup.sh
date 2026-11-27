#!/bin/bash
# Daily Pi-hole teleporter backup into /backups (bind-mounted from /mnt/pihole_backups, an NFS share on the NAS).
set -euo pipefail

BACKUP_DIR=/mnt/pihole_backups

# Never write to the bare directory on the SD card if the NFS mount is missing.
if ! mountpoint -q "$BACKUP_DIR"; then
  echo "ERROR: $BACKUP_DIR is not mounted, skipping backup ($(date))" >&2
  exit 1
fi

# No -t/-i: cron has no TTY.
docker exec pihole /bin/bash -c "cd /backups && pihole -a -t"

echo "Job complete at $(date)"
