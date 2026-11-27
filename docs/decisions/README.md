# Decision Log

Team Sirius · Nexora OpsFlow v1.0 · handbook 3.7. Each record has context, options considered, decision,
consequences and our own evidence. Assumptions they rely on are in [../assumptions-log.md](../assumptions-log.md).

| # | Decision | Record | Owner | Due | Status (27 Nov) |
|---|---|---|---|---|---|
| DR-1 | Kubernetes distribution for DEV and PROD, with measured resource use | [dr-1-kubernetes-distribution.md](dr-1-kubernetes-distribution.md) | Ahnaf Anan | Day 1 draft · final Day 3 | K3s `v1.31.4+k3s1`. DEV evidence filled; PROD column pending |
| DR-2 | Image versioning and the Trivy severity gate | [dr-2-image-versioning-severity-gate.md](dr-2-image-versioning-severity-gate.md) | Sumaiya Morshed | Day 3 | Accepted (25 Nov) |
| DR-3 | How Jenkins reaches and deploys to PROD securely | [dr-3-prod-access.md](dr-3-prod-access.md) | Ahnaf Anan | Day 4 | Proposed. Port and SSH checks filled; Jenkins key and release run pending |
| DR-4 | Where the monitoring platform runs and how it reaches DEV and PROD securely | [dr-4-monitoring-placement.md](dr-4-monitoring-placement.md) | Sumaiya Morshed | Day 4 | Accepted (27 Nov) |
| DR-5 | Backup method, schedule and storage location | [dr-5-backup.md](dr-5-backup.md) | Safayet Ullah Neyam | Day 5 | Draft (27 Nov), owner to confirm. Restore verified 34 s |

## Summary

- **DR-1:** K3s, same pinned version in DEV (Vagrant VM) and PROD (one EC2 t3a.medium). No EKS or managed Kubernetes.
- **DR-2:** one image per commit, built once and promoted by digest; `latest` is never used. Trivy `0.76.2` scans
  both images on every build and fails it on a CRITICAL vulnerability with a fix available (`GATE_SEVERITY`);
  HIGH and lower are reported and triaged in [../trivy-triage.md](../trivy-triage.md). Note: DR-2 names the
  7-character short SHA as the tag; the Jenkinsfile tags `<app version>-<short SHA>`, e.g. `1.0.0-26f6edc`.
- **DR-3:** Jenkins connects over SSH on port 22 from the office /32 with the `prod-ssh` key and runs
  `scripts/prod/deploy.sh` on the node. The admin kubeconfig never leaves PROD; 6443 and 10250 stay closed.
- **DR-4:** one Prometheus, Grafana and Alertmanager in the DEV VM. PROD is scraped from the office /32 on 9100,
  30080 and 30081 only. Dashboard `Nexora OpsFlow – Team Sirius` is code in `k8s/monitoring/dashboards/`.
- **DR-5:** hourly `mysqldump --single-transaction` from the node to S3 `nexora-sirius-backup-0408` (versioned,
  encrypted, 7 days, no delete for the node). RPO ≤ 1 h for instance loss, 0 otherwise. Restore checked by script.
