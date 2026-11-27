# DR-5: Backup method, schedule and storage location

**Status:** Draft (27 Nov), for the owner to confirm · **Owner:** Safayet Ullah Neyam
**Related:** A-10, A-25, DR-1 · tickets #658244 (D5-03), D5-04.1, D5-04.2 · evidence in [../resilience-test-record.md](../resilience-test-record.md)

## Context
PROD MySQL (`mysql:8.4` StatefulSet `mysql`, namespace `opsflow-prod`) keeps its data on the K3s local-path
volume, on the node's encrypted gp3 EBS root disk (`k8s/prod/mysql.yaml`). The volume survives pod restarts,
node reboots and stop/start, but it is lost if the instance is terminated or rebuilt, because the root disk has
`delete_on_termination = true` (`terraform/ec2.tf`). Constraints:

- The backup must be **off the instance** (A-10) and survive a `terraform destroy` of PROD.
- No AWS keys on the node: only the instance role (DR-3, Guidelines 9.1).
- AWS budget $10, and no managed database (single-node K3s, DR-1).
- A backup only counts once a restore has been done and checked.

## Options considered

| Criterion | A. Hourly `mysqldump` to S3 from the node | B. EBS snapshots (Data Lifecycle Manager) | C. Dump kept on the node's disk | D. Amazon RDS with automated backups |
|---|---|---|---|---|
| Survives instance loss | Yes | Yes | **No** | Yes |
| Consistency | `--single-transaction`: a consistent InnoDB snapshot, app stays online | Crash-consistent disk image | Same as A | Managed |
| Restore | Load one SQL file into any MySQL 8.4; checked by a script | New volume, attach, mount, find the local-path dir | Same as A, if the disk survives | Point-in-time restore |
| Granularity | Database `opsflow` only | Whole disk (K3s, OS, all data) | Database only | Database |
| Cost | Cents (dumps are a few KB, kept 7 days) | Snapshot storage per GB | $0 | Far over budget for the week |
| Fits the architecture | Yes | Yes | Yes | No: replaces MySQL in K3s (DR-1) |

## Decision
**Option A.**

- **Method:** `scripts/prod/mysql-backup.sh` runs `mysqldump --single-transaction --routines --triggers --events`
  for database `opsflow` inside `mysql-0`, gzips it and writes a manifest: sha256, size, row counts before and
  after the dump, highest order id. The root password is read inside the pod and never appears on the node's command line.
- **Schedule:** systemd timer `opsflow-mysql-backup.timer` on the node, `OnCalendar=hourly`,
  `RandomizedDelaySec=2min`, `Persistent=true` (a backup missed while the node was off runs after boot).
  It is installed by `scripts/prod/prepare-node.sh`, which also runs after every rebuild.
- **Storage:** S3 bucket `nexora-sirius-backup-0408` in us-east-2. It is created once by
  `scripts/aws/bootstrap-backup-bucket.sh`, not by Terraform, so it survives the rebuild. The bucket is
  versioned, encrypted (SSE-S3) and blocks all public access. Backups are kept 7 days (lifecycle rule) and old
  versions 1 day. Keys are `opsflow/YYYY/MM/DD/opsflow-<UTC>.sql.gz` plus a manifest; `opsflow/latest.json` points at the newest.
- **Access:** the instance role may `PutObject`, `GetObject` and `ListBucket` under `opsflow/` only, with
  **no delete** (`terraform/iam.tf`), so a compromised node cannot wipe the backups.
- **Restore check:** `scripts/prod/mysql-restore-verify.sh` restores a backup into a throwaway MySQL in its own
  namespace (never into PROD), compares the counts with the manifest and reports PASS/FAIL and the time taken.

## Why
- It is the only cheap option that survives losing the instance and gives a restore that can be checked
  table by table.
- The dump is small and portable: it restores into the rebuilt node, a throwaway pod or DEV.
- Hourly fits an RPO of 1 hour at almost no cost; the app keeps serving during the dump.

## Consequences
- **RPO ≤ 1 h for instance loss** (plus up to 2 min of timer delay and the dump time). Orders written since the
  last backup are lost if the instance is lost. RPO is 0 for pod, DB and node failures, where the data stays on EBS.
- **A rebuild needs a restore step:** create the credentials, start MySQL, load the newest dump, then deploy
  (`scripts/resilience/rebuild-drill.sh` times this).
- **Backups only run while the node runs.** While PROD is stopped there is nothing new to back up; `Persistent=true` catches up after start.
- **No point-in-time recovery** (no binlog shipping). Hardening roadmap: binlogs to S3 for a smaller RPO.
- **Same account and region as PROD.** A region or account loss also loses the backups. Hardening roadmap:
  cross-region replication.

## Evidence (27 Nov)

| Check | Result |
|---|---|
| Timer on PROD | `opsflow-mysql-backup.timer`: last run 12:01:08 UTC, next 13:00:53 UTC; still scheduled after the reboot test |
| Newest backup | `s3://nexora-sirius-backup-0408/opsflow/2026/11/27/opsflow-20261127T120108Z.sql.gz` |
| Restore verify (about 12:35 UTC) | sha256 PASS; products 12, orders 12, order_items 15, order_events 15, max order id 12, all PASS; **34 s** total; RESULT: PASS |
| Earlier restore | 33 s, marker order `OF-MWYPUCNA-1F331C` present after the restore (docs/reflections/ahnaf-anan.md) |
| Pod, DB and reboot tests | no data lost in any test (docs/resilience-test-record.md) |
| Bucket settings | ________ (output of `bootstrap-backup-bucket.sh`, owner to paste) |
