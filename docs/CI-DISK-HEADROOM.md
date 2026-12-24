# CI disk headroom on the gen3 workers

## Why

CI docker builds run in dind runner pods (`prod-gen3-dind-runner` in `arc-runners`). Each pod writes Docker storage
(`/var/lib/docker`, emptyDir, up to ~20Gi) and a work dir (up to 10Gi) to the **node root disk**. The worker root disks
are 57Gi and already hold 26-38Gi (images, k3s, Longhorn engine data), so a few concurrent builds can fill one.

Incident 2026-12-24: worker-1 (`192.168.6.42`) fell to 1.05Gi free at 19:56:30 and `docker-build (budget-api)` failed
with `no space left on device` (home-web-apps PR 292, run 51656112352). Node exporter showed the same dip on workers 2 and 3.

Mitigation already in `home-kubernetes`: dind `maxRunners` 9 -> 6 with a hard one-spread-per-node rule, an
ephemeral-storage request/limit on the dind container, and a `K3sNodeRootDiskLow` / `K3sNodeRootDiskCritical` rule.
That caps the damage; it does not add space. This runbook does.

## Resize the worker root disks (done 2026-12-24)

Done online, no drain or downtime: workers 1, 2 and 3 went from 60G to 120G (`/` 116G, 77-90G free). The steps below
are what was run; the drain in step 1 turned out to be unnecessary for an online ext4 grow (qemu guest agent is on,
so `qm guest exec <vmid> -- <cmd>` on the Proxmox host runs the guest steps without ssh to the VM).

Terraform ignores root-disk changes (`ignore_changes = [disk]` in `terraform/modules/vm/main.tf`), so this is manual
and can only grow, never shrink. Do one worker at a time and drain it first.

| Worker | VM id | Proxmox host | Datastore |
|---|---|---|---|
| tf-prod-k3s-worker-1 | 211 | hogwarts | vm-nvme-01 |
| tf-prod-k3s-worker-2 | 212 | hogwarts | vm-nvme-02 |
| tf-prod-k3s-worker-3 | 216 | chimaera | nvme-fast |

Suggested size: +60G each (to ~117Gi). Check the pool has room first: `pvesm status` on the host.

1. `kubectl drain <worker> --ignore-daemonsets --delete-emptydir-data` (CI runners finish or requeue; Longhorn replicas
   rebuild after, wait for volumes to be healthy before the next worker).
2. On the Proxmox host: `qm resize <vmid> scsi0 +60G`.
3. In the VM: `sudo growpart /dev/sda 1` (or the root partition shown by `lsblk`), then `sudo resize2fs /dev/sda1`
   (`xfs_growfs /` for xfs). Confirm with `df -h /`.
4. `kubectl uncordon <worker>`; check Longhorn is healthy.
5. After all three (done: `maxRunners` is back to 9): raise `maxRunners` for `arc-runner-dind-amd64` back toward 9 in
   `home-kubernetes/apps/prod-gen3/ci-registry/arc/kustomization.yaml`, and update `HOSTS.md` with the new sizes.

Templates: the base template root disk is now 120G (`root_disk_gb` in `terraform/modules/ubuntu-template`, default 120), so
new clones start at that size. Rebuilt 2026-12-24 with `scripts/build-k3s-template.sh` on both hosts (hogwarts 900/901,
chimaera 910/911; all checks passed). Existing VMs are full clones and were not touched. On chimaera, Proxmox refused an
in-place resize of the existing template ("not owned by this VM"), so 910 was replaced with `terraform apply -replace`.
Controllers keep their 60G root disks.
