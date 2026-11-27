# Resilience test record: RTO and RPO (D5-04.1, D5-04.2)

**Status:** Draft, 27 Nov 2026 · **Task owner:** Safayet Ullah Neyam · **Tests run by:** Sumaiya Morshed, 27 Nov, 12:30 to 12:35 UTC (18:30 to 18:35 Dhaka)
**Environment:** PROD `3.18.216.35`, namespace `opsflow-prod`, release `1.0.0-611c85c`
**Scripts:** `scripts/resilience/rto-test.sh` (D5-04.1), `scripts/resilience/rebuild-drill.sh` + `terraform/drill.tf` (D5-04.2)
**Evidence:** probe logs `resilience-pod-kill-20261127T123006Z.log`, `resilience-db-restart-20261127T123112Z.log`, `resilience-reboot-20261127T123215Z.log` (git-ignored, attach them to the Redmine ticket)

## 1. Summary

| Failure | RTO measured | Outage seen by users | RPO (data lost) | Target met |
|---|---|---|---|---|
| Backend pod lost | **0 s** (replacement pod Ready in 19 s) | none | **0** | Yes |
| MySQL pod restart | **17.3 s** | 12.7 s | **0** | Yes |
| Node reboot | **60.8 s** | 50.4 s | **0** | Yes |
| Instance lost (rebuild) | **not measured yet**: interim value is the target, **≤ 60 min** (section 5) | | **≤ 1 h** (hourly S3 backup; the backup was 31 min old at 12:32) | Open: drill handed over |
| Backup restore (verify) | 34 s, newest backup into a throwaway MySQL | n/a | backup 31 min old at the time | Yes |

## 2. Definitions and targets

| | Meaning here | Target (proposed, to be agreed by the team) | Where it comes from |
|---|---|---|---|
| **RTO** | From the failure until `/health/ready` answers HTTP 200 again through the NodePort (frontend → backend → MySQL), measured from the laptop | Pod, DB or node failure: **≤ 5 min** · instance lost: **≤ 60 min** | Self-healing: 2 backend and 2 frontend replicas, StatefulSet, K3s starts on boot, CloudWatch reboot and recover alarms (A-25) · rebuild: Terraform + runbook + backup |
| **RPO** | Data lost, measured in time (and in orders) | Pod, DB or node failure: **0** · instance lost: **≤ 1 h** | MySQL data on the EBS volume survives restarts and reboots (`k8s/prod/mysql.yaml`) · off-instance backup to S3 every hour (DR-5) |

## 3. How it was measured

- **Prober:** the laptop on the office network (`119.148.18.62`) calls `http://3.18.216.35:30080/health/ready`, about once per second (1.8 to 2.1 s apart in the first test, `INTERVAL=0.2` for the other two). Each call is logged as `epoch_ms http_code`. Only 200 counts as up; the backend returns 503 while MySQL is unreachable. A failed call waits up to 2 s, so the outage figures are accurate to about ±2 s.
- **RTO** = failure injected → first 200 after the last failed probe. **Outage** = first failed probe → recovered. Recovered means 10 good probes in a row.
- **RPO** = row counts (products, orders, order_items) and the highest order id, read inside `mysql-0` before the failure and after recovery. Any drop means data was lost.

## 4. Failure tests on PROD (D5-04.1)

| Date | Failure | Injected (UTC) | First failed probe | Recovered | RTO | Outage | Failed probes | Counts before → after (products orders items max id) | Data lost |
|---|---|---|---|---|---|---|---|---|---|
| 27 Nov | pod-kill: `opsflow-backend-bcbf5cfc8-fcf9z` deleted | 12:30:16 | none | no outage | **0 s** | 0 s | 0 of 10 | 12 12 15 12 → 12 12 15 12 | none |
| 27 Nov | db-restart: `mysql-0` deleted | 12:31:23 | 12:31:27 | 12:31:40 | **17.3 s** | 12.7 s | 10 of 24 | 12 12 15 12 → 12 12 15 12 | none |
| 27 Nov | reboot: `systemctl reboot` on the node | 12:32:26 | 12:32:36 | 12:33:27 | **60.8 s** | 50.4 s | 19 of 36 | 12 12 15 12 → 12 12 15 12 | none |

Notes:
- **pod-kill:** the second backend replica kept serving through the Service, so no probe failed. The ReplicaSet had a new pod Ready 19 s after the delete (`opsflow-backend-bcbf5cfc8-4ncbw`).
- **db-restart:** the StatefulSet recreated `mysql-0` on the same volume and it was Ready after 14.8 s. Each backend's database monitor reconnected within about 3 s after that. No backend pod restarted.
- **reboot:** the node was back at 12:32:46 (`uptime -s`, previous boot 02:26:45). K3s and every pod started with no manual steps, and each container shows one restart. The app answered 200 again 41 s after the boot. Afterwards `/api/version` returned `1.0.0-611c85c`, all 7 pods were Running, and the hourly backup timer was still scheduled (next run 13:00:53 UTC).
- No test lost data: all four values were the same before and after each test. PROD took no writes during the tests.

## 5. Timed rebuild (D5-04.2): not run yet

Losing the instance and its disk is the worst case. The drill builds a **second** node (`nexora-sirius-prod-drill`) from the same Terraform and leaves PROD running. The rebuild follows the runbook: prepare the node, set up MySQL, restore the newest S3 backup, deploy the release from ECR. The script destroys the node at the end.

**Why it was not run:** AWS access. The laptop that ran the tests has no `nexora` AWS profile and no `terraform/terraform.tfvars`. `rebuild-drill.sh --check` at 12:47 UTC showed tools, office network and SSH key OK, but `terraform.tfvars` and the AWS profile FAIL, and nothing was created. Handed over to an engineer with AWS access (Safayet Ullah Neyam or Ahnaf Anan).

**Steps for the engineer who runs it** (laptop, Git Bash, repo root, office network, about 30 min, a few cents):

1. Announce it in the team chat (A-18). PROD is not changed, but a second instance runs for about 30 min.
2. `git pull`, then check access. This creates nothing:
   ```bash
   bash scripts/resilience/rebuild-drill.sh --check
   ```
   Fix any `FAIL` line: `aws configure --profile nexora` (region us-east-2), `terraform/terraform.tfvars` from the example (own `owner`, `admin_cidrs = ["119.148.18.62/32"]`), and the SSH key at `~/.ssh/nexora-sirius-prod` (or set `SSH_KEY=`).
3. Run the drill:
   ```bash
   bash scripts/resilience/rebuild-drill.sh
   ```
   It stops before creating anything unless the Terraform plan is exactly "1 to add, 0 to change, 0 to destroy". It destroys the drill node at the end, also when a step fails.
4. Commit `docs/rebuild-drill-result.md`, which the script writes. Copy its numbers into the tables below and into `docs/RELEASE.md` (RTO, instance lost), and attach `rebuild-drill-<time>.log` to the Redmine ticket.
5. Add the instance hours to docs/cost-record.md.
6. If the script stopped with the node still up, destroy it: `terraform -chdir=terraform destroy -target=aws_instance.drill -var drill_node=true`.

| Stage | Seconds |
|---|---|
| 1 Terraform: new node | |
| 2 First boot: SSH, cloud-init, K3s Ready | |
| 3 Copy manifests and scripts | |
| 4 Prepare the node | |
| 5 MySQL: namespace, credentials, StatefulSet | |
| 6 Restore the newest S3 backup | |
| 7 Deploy the release from ECR | |
| 8 Ready through the NodePort | |
| **Total: RTO, instance lost** | |

| Item | Value |
|---|---|
| T0 (disaster declared) → T1 (ready), UTC | |
| Release deployed | |
| Backup used, time taken | |
| Counts: PROD at T0 · backup · rebuilt | |
| Data lost in this run (T0 − backup time, orders) | |
| Drill node destroyed (UTC) | |

**Not in the timed figure.** The drill keeps PROD's Elastic IP on PROD, so these steps are not timed: moving the Elastic IP (`terraform apply -replace=aws_instance.node` keeps it), resetting the Jenkins `known_hosts` entry (runbook 7), and Prometheus picking PROD up again. Each takes a few minutes at most.

## 6. RPO from backups (DR-5, D5-03)

| Item | Value |
|---|---|
| Method | `mysqldump --single-transaction`, gzip, sha256 and a row-count manifest (`scripts/prod/mysql-backup.sh`) |
| Schedule | systemd timer `opsflow-mysql-backup.timer`, `OnCalendar=hourly`, `RandomizedDelaySec=2min`, `Persistent=true` (`scripts/prod/prepare-node.sh`) |
| Storage | S3 `nexora-sirius-backup-0408` (off the instance): versioned, SSE-S3, public access blocked, kept 7 days. The node may write and read but not delete |
| Restore check, 27 Nov about 12:35 UTC | `sudo bash scripts/prod/mysql-restore-verify.sh` on PROD: backup `opsflow/2026/11/27/opsflow-20261127T120108Z.sql.gz`, sha256 PASS, products 12, orders 12, order_items 15, order_events 15, max order id 12, all PASS. **Total restore 34 s** (download, new MySQL, load, checks). RESULT: PASS |
| Earlier restore check | 33 s, marker order `OF-MWYPUCNA-1F331C` present (docs/reflections/ahnaf-anan.md) |
| Worst-case RPO | up to **1 h**, plus up to 2 min timer delay and the dump time: everything written since the last hourly backup |

## 7. Declared values (for docs/RELEASE.md)

**RTO:** 60.8 s for a node reboot (17.3 s for a MySQL restart, 0 s for a lost backend pod). Instance loss: **≤ 60 min (target, not yet measured)**. Replace it with the drill result once D5-04.2 has run.
**RPO:** 0 for pod, DB and node failures (data on EBS, nothing lost in any test). Instance loss: ≤ 1 h (hourly S3 backup, restore verified in 34 s).
