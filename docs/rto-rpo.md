# RTO and RPO: Nexora OpsFlow v1.0 PROD

**Team:** T05 Sirius · **Tickets:** D5-04.1 (resilience tests), D5-04.2 (timed rebuild) · **Date:** Fri 27 Nov 2026
Figures are estimates unless marked **measured**. The live tests (`scripts/resilience/rto-test.sh`) and the timed rebuild (`scripts/resilience/rebuild-drill.sh`) were not run on PROD (section 6).

| Term | Meaning here |
|---|---|
| **RTO** | Time from the failure until customers can use OpsFlow again (`/health/ready` = 200 on the PROD NodePort) |
| **RPO** | How much data can be lost, as time: orders created after the last safe copy of the database |

## 1. RTO and RPO per failure

| Failure | RTO | RPO | Recovery |
|---|---|---|---|
| Backend or frontend pod dies | **0 s** for users (pod replaced in 10 to 30 s) | 0 | Automatic: 2 replicas, the other keeps serving |
| Bad release | **0 s** outage, rollback **9 s** (measured, run #33) | 0 | Automatic: readiness + `maxUnavailable: 0`, Jenkins rollback |
| MySQL pod restarts | 30 to 90 s | 0 | Automatic: StatefulSet on the same volume |
| Node reboot / EC2 host fault | 3 to 6 min | 0 | Automatic: K3s restarts, CloudWatch recovery alarm |
| Data deleted or corrupted | 5 to 10 min | up to 1 h | Manual: restore the newest hourly S3 backup |
| Instance or disk lost | 15 to 25 min (plan for 30) | up to 1 h | Manual: Terraform rebuild, runbook, restore |
| Whole AWS region down | hours | up to 1 h, only if backups were copied out of region (not today) | Out of scope for v1.0 |

**Targets for v1.0:** RTO 30 min, RPO 1 h. Every failure inside the region meets them; instance loss is the closest to the limit.

## 2. What we measured this week

| Measurement | Value | Evidence |
|---|---|---|
| Bad release v1.0.2 on PROD: detection | 328 s (300 s rollout timeout) | Jenkins run #33, `docs/rollback-record.md` |
| Bad release v1.0.2 on PROD: automatic rollback | **9 s**, outage **0** | Jenkins run #33 |
| Rollback on DEV (`rollout undo`) | 2 s and 4 s, no outage | `docs/rollback-practice-record-general.md` |
| Backup and restore on DEV | restore **5 s**, 0 records lost | same |
| PROD node reboot (D3-04.2) | node and workloads returned with no manual steps | Day 3 evidence |

## 3. How the estimates were made

- **Pod dies:** the Service sends traffic to the surviving replica at once; the image is already on the node, so the new pod is ready in seconds. Pods hold no data, so RPO is 0.
- **Bad release:** a new pod that never passes readiness never gets traffic. Detection is bounded by the 300 s rollout timeout; the rollback itself took 9 s.
- **MySQL restarts:** MySQL 8.4 start-up and crash recovery, then the backend reconnects. The site answers during this time but cannot read or save orders. Committed transactions are on the volume, so RPO is 0.
- **Node reboot:** EC2 boot 1 to 2 min + K3s 30 to 60 s + MySQL 30 to 90 s + app pods and probes about 30 s. The EBS root disk survives a reboot and an EC2 recovery.
- **Data corrupted:** RPO is the time since the last hourly backup (plus up to 2 min timer jitter). Restoring this small dataset takes seconds; most of the RTO is deciding and checking (`mysql-restore-verify.sh` checks SHA-256 and row counts).
- **Instance lost:** MySQL uses `local-path`, so its data is on the root disk and disappears with the instance. Rebuild budget:

| Rebuild step | Estimate |
|---|---|
| `terraform apply -replace=aws_instance.node` (keeps the Elastic IP) | 2 to 3 min |
| Boot, cloud-init, K3s Ready | 3 to 5 min |
| Copy manifests, `prepare-node.sh` | 1 to 2 min |
| Namespace, Secrets, MySQL ready | 2 to 3 min |
| Restore newest S3 backup and verify | 1 to 2 min |
| `deploy.sh <tag>` from ECR, probes pass | 2 to 4 min |
| Jenkins host key reset, Prometheus check, smoke test | 3 to 5 min |
| **Total** | **15 to 25 min** |

## 4. Why a rebuild depends on manual steps

| Dependency | Effect |
|---|---|
| MySQL data on the root disk (`local-path`) | Instance loss means restoring from the hourly backup |
| Secrets and MySQL created by hand over SSH | A person must recreate them during the rebuild |
| MySQL image from Docker Hub (recorded deviation) | The rebuild needs Docker Hub to be reachable |
| PROD IP in Jenkins, Prometheus and CORS | Fine while the Elastic IP is kept; a new IP means three edits |
| Jenkins `known_hosts_prod` | A new node has a new host key; the first promotion fails until it is reset |
| Office /32 only | Rebuild and checks must be run from the office network |

## 5. What would improve RTO and RPO

| Change | Effect | Effort |
|---|---|---|
| MySQL on its own EBS volume (kept on termination) | Instance loss: RPO **0**, reattach instead of restore | Medium |
| EBS snapshots (Data Lifecycle Manager) or 15-min backups | RPO **15 min** or less | Low |
| Hands-free bootstrap: cloud-init, Secrets in SSM, automatic restore and deploy | Instance loss RTO **about 10 min**, no manual steps | Medium |
| Auto Scaling group of 1 with a launch template | Replacement starts automatically | Medium |
| MySQL image mirrored to ECR, K3s version and AMI pinned | Predictable rebuild, no Docker Hub dependency | Low |
| Backups copied to a second region | Region loss becomes recoverable | Low |
| Two nodes or RDS Multi-AZ (roadmap) | Node loss RTO about 0 to 2 min, RPO about 0 | High |

With the first three changes, instance loss would move from **RTO about 25 min / RPO up to 1 h** to **RTO about 10 min / RPO 15 min or less**, still on one node.

## 6. Why not tested live, and how to test

After the 16:30 freeze only stop and start are allowed and no Terraform changes, and the drill files (`drill.tf`, `drill_node`, `drill_public_ip`, `SKIP_BACKUP_TIMER`) are not in the frozen code. With the lead's approval, from the office network:

1. Take a fresh backup (`scripts/prod/mysql-backup.sh`) and announce the window (alert emails are expected).
2. Run `rto-test.sh pod-kill`, then `db-restart`, then `reboot`, waiting for PROD to be healthy between runs.
3. Run `rebuild-drill.sh --check`, then the drill; it writes `docs/rebuild-drill-result.md`.
4. Replace the estimates in section 1 with the measured values.