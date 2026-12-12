FROM quay.io/prometheus/node-exporter:v1.8.2
ENTRYPOINT ["/bin/node_exporter"]
CMD ["--web.listen-address=:9100", "--web.disable-exporter-metrics", "--collector.disable-defaults", "--collector.cpu", "--collector.meminfo", "--collector.hwmon", "--collector.diskstats", "--collector.diskstats.device-exclude=^((ram|loop|fd|zram|sr|md|dm-)[0-9]*|mmcblk[0-9]+p[0-9]+|nvme[0-9]+n[0-9]+p[0-9]+|sd[a-z]+[0-9]+)$", "--collector.filesystem", "--collector.filesystem.mount-points-exclude=^/(etc|run|proc|sys|dev)(/.*)?$"]
