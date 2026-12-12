# playbooks/dns

Pi-hole (Docker) on `bananapi`, the homelab DNS server.

- `bananapi` is a low-power device kept separate from the k8s clusters and other physical infra, so DNS stays up independently of them.
- **Opt-in DNS:** the wifi router does *not* hand out this DNS server (ad-blocking sometimes gets in the way). The owner sets it manually on their own devices only, not on family devices.
- Also resolves local names like `<service-or-host>.local.abbottland.io`. All records, including physical hosts such as `nas`, come from the k8s `external-dns` (see TODOs).
- IPv4 only. Do not add IPv6 config.

## Playbooks

Run from the repo root (inventory defaults to `inventories/physical`, target host `bananapi`).

| File | Purpose |
|---|---|
| `main.yml` | Imports `custom_docker_network.yml` then `pihole.yml`. Does **not** include backups. |
| `custom_docker_network.yml` | Docker bridge network `custom-dns` (172.31.0.0/24). |
| `pihole.yml` | Creates config dirs, copies `files/pihole/*`, runs Pi-hole via docker compose (DNS on :53, web UI on :8081, container IP 172.31.0.2). Restarts the container when config files change. Uses `docker_container` (the old `docker_compose` v1 module failed and took DNS down, see BPI-FIXES-NEEDED.md). |
| `host_hardening.yml` | Host fixes from `BPI-FIXES-NEEDED.md`: NFS backup mount (automount, immutable bare mountpoint), wait-online, journald, and (tag `docker`, never run by default) the docker.service drop-in and daemon.json. Never restarts Docker. Use `--check --diff` first. |
| `pihole_watchdog.yml` | Self-healing: `pihole-watchdog.timer` (boot + every 30s) runs `/usr/local/sbin/pihole-watchdog`, which starts the container if it is down and restarts it if it stops answering DNS; logs to `journalctl -t pihole-watchdog` (includes what holds :53 if a start fails). Also adds `/etc/resolv.conf.tail` (1.1.1.1, 9.9.9.9) so the host itself has DNS while Pi-hole is down. In `main.yml`. Applied and failover-tested 2026-12-02. |
| `pihole_backups.yml` | Installs two daily cron jobs: `pihole_backup.sh` (`pihole -a -t` into `/backups`) and `remove_old_backups.sh` (deletes `pi-hole-*` files older than 30 days in `/mnt/pihole_backups`). |

```sh
ansible-playbook -e @./vault.yml playbooks/dns/pihole.yml
```

> Unverified: last run was a long time ago. See TODOs.

## Files

- `files/pihole/02-internal.conf`: dnsmasq settings (listen address, `dns-forward-max`).
- `files/pihole_backup.sh`, `files/remove_old_backups.sh`: cron scripts.

## Required variables

| Variable | Source |
|---|---|
| `pihole_config_dir`, `pihole_docker_image`, `cron_scripts_dir` | `inventories/physical/host_vars/bananapi.yml` |
| `host_tz` | `inventories/physical/group_vars/all.yml` |
| `host_puid`, `host_pgid` | `inventories/physical/group_vars/web_servers.yml` (`bananapi` is in `web_servers`) |
| `pihole.password` | Vault (`vault.yml`); not yet confirmed. TODO: name it explicitly. |
| `inventoryPasswords.bananapi` | Vault; SSH/sudo password. |
| `pihole_backup_dir` | Play var in `pihole.yml` (`/mnt/pihole_backups`). |

## TODO / open questions

- **Records are owned by external-dns, not this repo.** `pihole.yml` no longer touches `custom.list` (removed 2026-11-13, [#35](https://github.com/pbabbott/home-playbooks/issues/35)): Pi-hole v5 keeps all local DNS records in that file, external-dns writes them via the API, and with `policy=sync` + `registry=noop` it deletes anything it does not own. To add a host record, create a labelled `DNSEndpoint` (or an HTTPRoute for web UIs) in `home-kubernetes`; see the `dns-expert` agent. Running `pihole.yml` is now safe for DNS records, but it still recreates the container with the pinned image and may drift from the live state: use `--check --diff` first.
- Verify the exact working commands; goal is that `main.yml` runs end-to-end.
- Name and locate all vault variables and confirm where each required var comes from.
- **Backups are unfinished, state unknown:** the NFS mount is now handled by `host_hardening.yml`; `pihole_backups.yml` is not in `main.yml`; `pihole_backup.sh` uses `docker exec -it`, which may fail under cron (no TTY). Verify before relying on it.
- Write a restore procedure.
- **Host-level fixes on bananapi:** NFS mount, wait-online and journald are applied via `host_hardening.yml` (2026-11-27); the Docker drop-in and metrics-addr are applied too (docker restarted 2026-11-27) and so are `rslave` and the backup cron. haproxy and wireguard are still not under Ansible. Status per item: [BPI-FIXES-NEEDED.md](BPI-FIXES-NEEDED.md).
- **2026-12-02 outage:** after a power loss pihole stayed `Exited (255)`, error `Address already in use`; `restart=always` does not retry a failed start. Fixed by `pihole_watchdog.yml`. Root cause of the port conflict is unknown (nothing held :53 afterwards, boot logs were lost); bananapi has no RTC (fake-hwclock), so container timestamps right after boot are stale. Check `journalctl -t pihole-watchdog` if it recurs. A second Pi-hole (e.g. on `dumbledore`) would remove the single point of failure; not done.
- **Pi-hole blocking is disabled on purpose for the week of 2026-11-27.**
