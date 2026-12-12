# node_exporter local app (Home Assistant OS)

Copy of `/local_apps/node_exporter` on `home_assistant` (192.168.4.37). It lives only on the Pi's SD card, so this is the
recovery source. Not Ansible-managed.

Restore: put `Dockerfile` and `config.yaml` into `/local_apps/node_exporter/` (Terminal & SSH app), then
`ha store reload && ha supervisor reload && ha apps install local_node_exporter && ha apps start local_node_exporter`.
Check `curl http://192.168.4.37:9100/metrics` (about 120 `node_` series).

Only cpu, meminfo, hwmon, diskstats and filesystem (`/data` only) are enabled; Prometheus keeps a further subset via the
`node-exporter-homeassistant` ScrapeConfig in `home-kubernetes` (what the home-hud hosts page queries). If you change
the Dockerfile, bump `version` in `config.yaml`, then `ha apps update` + `ha apps rebuild local_node_exporter`.
