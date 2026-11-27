Fixes for bananapim5 (192.168.4.144)

Status as of 2026-11-27 (applied through `host_hardening.yml`; tags `nfs`, `boot` applied, tag `docker` pending approval to restart Docker)

| Item | State |
|---|---|
| 1 wait-online | Applied: `NetworkManager-wait-online` enabled (NetworkManager is the active manager, networkd is not) |
| 2-4 Docker drop-in, metrics-addr | Reviewed with `--check --diff`, **not yet written/applied**. Needs `--tags docker`, then `daemon-reload` + docker restart (DNS blip; live-restore is set in daemon.json) |
| 5 reset-failed docker | Not needed: docker is active |
| 6, 7 NFS mount | Applied: fstab uses `_netdev,nofail,x-systemd.automount`; mounts NFSv4.2. No NAS change needed: `/volume1/Backups` is exported to 192.168.0.0/16 and the `pihole` subdirectory mounts fine. The Nov 10 failure cause is unknown (journal rotated), likely a boot race |
| 8 bind-mount safeguard | Partly: unmounted mountpoint is made immutable (`chattr +i`) so writes fail instead of hitting the SD card, and `pihole_backup.sh` refuses to run unless the mount is active. `bind-propagation: rslave` in the compose definition is **not applied**: the running container still holds its original bind and needs a recreate to see the NFS mount |
| 9 backup | Done 2026-11-27 to `/home/pi/pihole-backup-2026-11-27` (config files checksum-verified; the live `pihole-FTL.db` copy is crash-consistent at best) |
| 10 compose location | No compose file on the host: pihole, haproxy and wireguard were started from deleted `/tmp/ansible*` files. Only pihole is in Ansible (`pihole.yml`); haproxy and wireguard are not |
| 11 restart policies | All three containers are `restart=always` |
| 12 passwordless sudo | Not applied; Ansible uses the vault password |
| 13 journald | Applied: `Storage=persistent`, `SystemMaxUse=100M`. The directory already existed, so the old 20M cap was what rotated the crash logs away |
| 14 docker.service alert | Not done |


Docker and boot

1. Wait for the network at boot.
   - Enable the wait-online service for whichever network manager the Pi uses: systemd-networkd-wait-online or NetworkManager-wait-online. Both are disabled now.
   - I haven't checked which one is in use. Check with systemctl is-active systemd-networkd NetworkManager.
2. Stop Docker giving up after quick failures. Add a drop-in at /etc/systemd/system/docker.service.d/override.conf:
[Unit]
StartLimitIntervalSec=0
[Service]
RestartSec=5
   Then run daemon-reload.
3. Make Docker start after the clock is synced and the network is up. In the same drop-in, add After=chrony.service network-online.target. Optionally add Wants=time-sync.target.
4. Reconsider metrics-addr in /etc/docker/daemon.json. It binds to 192.168.4.144:9323, which fails if eth0 has no address yet. Use 0.0.0.0:9323, or keep the IP once fix 1 is in place. This is a guess at the crash cause, not a confirmed one.
5. Reset the failed state and start Docker. Run systemctl reset-failed docker docker.socket, then start it. Do this only after a Pi-hole backup, since the containers are still running under live-restore.

NFS backups

6. Fix the fstab entry. Change it to 192.168.4.124:/volume1/Backups/pihole /mnt/pihole_backups nfs rw,hard,_netdev,nofail,x-systemd.automount 0 0.
7. Check that the export is reachable. Confirm the NAS allows the Pi's IP to mount /volume1/Backups/pihole. The mount failure may also be NAS-side, which I couldn't test.
8. Add a safeguard on the container's /backups bind mount. Today it falls back silently to the SD card's empty directory when the NFS mount is missing. Options are bind-propagation: rslave, or a systemd check that the mount is active before Pi-hole starts.

Pi-hole

9. Back up /home/pi/app_config/pihole/ (etc-pihole and etc-dnsmasq.d) before touching Docker.
10. Find where the compose file or run command lives, and put it under Ansible. I only saw the running containers, not their definition. There's also a third container (5f7c9e96…) I couldn't identify.
11. Check restart policies on all containers, so they come back cleanly after a reboot.

Hardening

12. Allow passwordless sudo for pi, limited to docker and systemctl, if you want me to handle this kind of fix directly.
13. Keep journal logs across reboots. The journal was truncated and rotated, which is why the crash cause is gone. Set Storage=persistent in journald.conf, and consider a larger SystemMaxUse.
14. Add an alert for docker.service being in the failed state, such as a node-exporter check. Port 9100 is already listening, so a systemd collector would work.

Items 1–6 and 13 are the ones that address the recurring failures.