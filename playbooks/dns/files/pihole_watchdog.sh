#!/bin/sh
# Keeps the pihole container running and answering DNS. Run by pihole-watchdog.timer (boot + every 30s).
# Docker's restart policy does not retry a container whose start failed (e.g. "Address already in use" at boot),
# so this does. Output goes to the journal: journalctl -t pihole-watchdog
NAME=pihole
log() { logger -t pihole-watchdog "$*"; echo "$*"; }

running=$(docker inspect -f '{{.State.Running}}' "$NAME" 2>/dev/null)
if [ "$running" != "true" ]; then
  log "$NAME not running (state: $(docker inspect -f '{{.State.Status}} exit={{.State.ExitCode}} err={{.State.Error}}' "$NAME" 2>&1)); starting"
  if ! docker start "$NAME" >/dev/null 2>&1; then
    log "docker start failed; listeners on :53: $(ss -lunpt 2>/dev/null | grep ':53 ' | tr -s ' ' | tr '\n' ';')"
    exit 1
  fi
  log "$NAME started"
  exit 0
fi

# Running: confirm it answers (in-container dig, so host resolver and published ports are not involved).
# Give a fresh container 2 minutes to load its blocklists before judging it.
started=$(date -d "$(docker inspect -f '{{.State.StartedAt}}' "$NAME")" +%s 2>/dev/null || echo 0)
now=$(date +%s)
[ $((now - started)) -lt 120 ] && [ "$started" -gt 0 ] && [ "$now" -ge "$started" ] && exit 0

for i in 1 2 3; do
  docker exec "$NAME" dig +time=2 +tries=1 +short @127.0.0.1 pi.hole >/dev/null 2>&1 && exit 0
  sleep 5
done
log "$NAME running but not answering DNS on 127.0.0.1 (3 tries); restarting"
docker restart "$NAME" >/dev/null 2>&1 && log "$NAME restarted"
