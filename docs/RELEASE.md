# Release Declaration: Nexora OpsFlow v1.0 (Production Readiness Review)

Handbook 11.4 · submitted as this file and as a Redmine ticket (#658258), confirmed by all three engineers.
Release freeze: Fri 27 Nov 2026, 23:59 (+06), moved from 16:30.

| Field | Team entry |
|---|---|
| Team and repository | Team Sirius (T05): Ahnaf Anan, Safayet Ullah Neyam, Sumaiya Morshed · https://github.com/safayetneyam/nexora-opsflow-sirius (private) |
| Release tag and commit ID | `v1.0-prr` → `________` (commit on `main` the tag points to). Application release in PROD: `v1.0.0`, image tag `1.0.0-34de97b` |
| PROD entry point and status | http://3.18.216.35:30080 (NodePort, office IP `119.148.18.62/32` only). EC2 t3a.medium `i-0eee45e5c99ae4123`, us-east-2, K3s `v1.31.4+k3s1`, namespace `opsflow-prod`. 27 Nov: `/health/ready` → `{"status":"ready","database":"connected"}`, `/api/version` → `1.0.0-34de97b`, environment PROD; backend 2/2, frontend 2/2, MySQL 1/1 |
| DEV status | Vagrant VM `opsflow-dev-sirius` (192.168.56.10), K3s `v1.31.4+k3s1`, namespace `opsflow-dev`: mysql, backend, frontend 1/1 Running, `/api/version` → `3df1fac`. Monitoring in namespace `monitoring`: 10/10 Prometheus targets up (DEV + PROD), dashboard `Nexora OpsFlow – Team Sirius`, alert tested (docs/alert-test-record.md) |
| Images in PROD (digests) | backend `072262450408.dkr.ecr.us-east-2.amazonaws.com/opsflow-sirius-backend@sha256:fe0ef7217f224ac243dfbfca84b132fa4ca2191eb5765533b62df27742820d36` · frontend `072262450408.dkr.ecr.us-east-2.amazonaws.com/opsflow-sirius-frontend@sha256:b6c3a4571294a9d227d46254970b79810088fa2562089486f53c0387e5adf9c1` (both `1.0.0-34de97b`, read from `kube_pod_container_info` on 27 Nov). Not from ECR: `mysql:8.4`, `prom/node-exporter:v1.12.1`, `kube-state-metrics:v2.20.0` (pinned, DR-4) |
| Measured RTO and RPO | **RTO** `60.8 s` node reboot · `17.3 s` MySQL restart · `0 s` backend pod lost · instance lost `≤ 60 min` *(target, not yet measured: the timed rebuild D5-04.2 was blocked by AWS access on the testing laptop and is handed over; `scripts/resilience/rebuild-drill.sh`)*. **RPO** `0` for pod, DB and node failures (no data lost in any test) · `≤ 1 h` for instance loss (hourly S3 backup, restore verified in 34 s). Measured on PROD 27 Nov 12:30 to 12:35 UTC: docs/resilience-test-record.md *(draft)* |
| AWS spend to date | about $1.43 *(est.)* on 27 Nov 15:45: $0.10 (Cost Explorer, 25 Nov) + 29 h × $0.046 since the rebuild on 26 Nov 10:42. Budget $10. Details: docs/cost-record.md |
| Known issues and open items | See below |
| Engineering lead verification | Verified ☐ · Not verified ☐ · Notes: |

## Known issues and open items

1. **DEV and PROD run different images.** DEV runs `3df1fac` (built locally, `imagePullPolicy: Never`); PROD runs
   `1.0.0-34de97b` from ECR, so DEV and PROD do not have the same digest at the freeze.
   docs/release-record.md is still the empty template, and the local tag `v1.0.0` points to `f7c6e01`, not
   `34de97b`. ________
2. **Monitoring runs only while the DEV VM runs** and only from the office network (DR-4). PROD is also covered by
   CloudWatch alarms and SNS e-mail (D4-03).
3. **Alert rule switches label set on recovery.** `OpsflowBackendDown` went from firing back to pending for about
   30 s after the restore (docs/alert-test-record.md). One-line fix recorded; not changed before the freeze.
4. **Image tag format:** DR-2 names the 7-character SHA; the Jenkinsfile uses `<version>-<SHA>`, e.g.
   `1.0.0-34de97b`. DR-2 to be corrected.
5. **DR-3 evidence open:** how the Jenkins key was added to PROD and the release run number (Ahnaf Anan).
6. **DR-5 (backup method, schedule, storage):** ________
7. **Traefik runs on PROD unused** (A-27). No security group rule exposes it; `--disable traefik` is on the hardening roadmap.
8. **Monitoring images are pulled from public registries**, not ECR (DR-4); mirroring them is on the hardening roadmap.
9. ________

## Documents

| Document | Path |
|---|---|
| Architecture diagrams v1, v2 | docs/architecture-v1.png, docs/architecture-v2.png |
| Decision log (DR-1 to DR-5) | docs/decisions/README.md |
| Runbook | docs/runbook.md |
| Release record | docs/release-record.md |
| Alert test record | docs/alert-test-record.md |
| Assumptions log | docs/assumptions-log.md |
| Cost record | docs/cost-record.md |
| Trivy triage | docs/trivy-triage.md |
| Hardening roadmap | ________ |
| Rollback, backup and restore records, resilience tests | docs/rollback-record-timestamp.md, docs/rollback-practice-record-general.md, docs/resilience-test-record.md |
| Reflections | ________ |

## Confirmation

| Engineer | Confirmed (date, time) |
|---|---|
| Ahnaf Anan | |
| Safayet Ullah Neyam | |
| Sumaiya Morshed | |
