# DR-4: Where the monitoring platform runs and how it reaches PROD

**Status:** Accepted (27 Nov) · **Owner:** Sumaiya Morshed
**Related:** A-03, A-06, A-09, A-19, DR-1, DR-3 · tickets #657700, #657701

## Context
The team needs one Prometheus + Grafana that watches both DEV and PROD, with `team` and `env` labels so the
two can be compared (D5-01). Constraints:

- PROD is a single EC2 node (t3a.medium, 2 vCPU, 4 GiB) running the app, MySQL and K3s. Spare memory is small.
- No new public exposure (handbook 5.3). 6443 (K8s API), 3306 (MySQL), 10250 (kubelet) and 2379-2380 (etcd)
  are never opened. The PROD security group already allows, from the office `/32` only (A-06, A-19):
  30080 (app NodePort; nginx proxies `/api`, `/health`, `/metrics` to the backend) and 9100 (node-exporter).
- AWS budget is $10; no managed monitoring services beyond the CloudWatch basics in D4-03.
- Monitoring must still show PROD as down when PROD itself is down.

## Options considered

| Criterion | A. Prometheus in the DEV VM, scrape PROD via the office /32 rule | B. Prometheus + Grafana on the PROD node | C. CloudWatch only | D. DEV VM scrapes PROD through an SSH tunnel |
|---|---|---|---|---|
| Load on PROD | None (only node-exporter, ~32 MiB) | ~0.5-1 GiB of 4 GiB, competes with app + MySQL | None | None |
| New exposure | None, rules already exist | Grafana port to the office | None | None (uses SSH 22) |
| Sees a PROD outage | Yes, from outside (`up == 0`) | No, dies with PROD | Yes | Yes, while the tunnel is up |
| App + K8s metrics | App via 30080, node via 9100 | Everything in-cluster | No app metrics | Everything, via the K8s API |
| Same tool for DEV and PROD | Yes, one Prometheus | Two Prometheus servers | No | Yes |
| Moving parts | Low | Low | Low | Tunnel must stay open; key on the DEV VM |
| Cost | $0 | $0, but may force a larger instance | Custom metrics cost money | $0 |

## Decision
**Option A.** One Prometheus + Grafana in namespace `monitoring` in the DEV VM (manifests in `k8s/monitoring/`,
deployed with `scripts/monitoring/deploy.sh`):

- **DEV** is scraped inside the cluster: app pods (one target per replica), kube-state-metrics, node-exporter,
  kubelet/cAdvisor and the API server. Labels `team=sirius`, `env=dev`.
- **PROD** is scraped over the internet from the office IP: `<node_public_ip>:9100` (job `prod-node`) and
  `<node_public_ip>:30080/metrics` (job `prod-backend`). Labels `team=sirius`, `env=prod`.
  Jobs are in `k8s/monitoring/prometheus.yml`, enabled in D4-04.3.
- **PROD workload health** (added 27 Nov, D5-01.1): a kube-state-metrics in `opsflow-prod` that sees only that
  namespace (namespaced Role: pods, deployments, replicasets, statefulsets), published on NodePort 30081 and
  scraped as `<node_public_ip>:30081` (job `prod-kube-state-metrics`). The security group opens 30081 to the
  office /32 only, like 9100 (`monitoring_ports`). Handbook 3.5 asks for pod restarts from PROD as well as DEV.
- **Dashboard** `Nexora OpsFlow – Team Sirius` is code: `k8s/monitoring/dashboards/opsflow-dev-vs-prod.json`,
  loaded by Grafana at start-up, so a rebuild of the DEV VM restores it.

## Why
- Nothing monitoring-related takes memory from the small PROD node.
- PROD is watched from outside, so an outage of the node or the app shows up as `up == 0` and can alert (D5-01.2).
- It uses exactly the security group rules already approved in D3-03.3. No port is added.
- One Prometheus holds DEV and PROD, so one Grafana dashboard compares them by the `env` label.

## Consequences
- **Monitoring runs only while the DEV VM runs.** A halted laptop or VM means no data and no alerts. Accepted for
  the engagement; recorded in the runbook. Long term, a small always-on monitoring host (hardening roadmap).
- **Depends on the office IP.** The scrape works only while the DEV VM's traffic leaves through `119.148.18.62`
  (checked 26 Nov, see Evidence). From home or another network, the PROD targets go down. If the office IP
  changes, update `admin_cidrs` in `terraform.tfvars` and re-apply (A-06).
- **Plain HTTP over the internet.** Metrics travel unencrypted, limited to the office /32. They hold no personal
  data or secrets. Hardening roadmap: TLS on the scrape or option D.
- **One PROD backend pod per scrape.** 30080 load-balances across the 2+ backend replicas, so each scrape may
  hit a different pod. Counters then jump between pods and `rate()` on PROD app counters is unreliable.
  PROD app metrics are used for availability (`up`, `/health`) and rough trends only; per-pod PROD metrics
  would need option D or an in-cluster agent (hardening roadmap).
- **PROD workload metrics come from kube-state-metrics only** (revised 27 Nov). Pod restarts, readiness and
  replica counts for `opsflow-prod` are scraped on 30081. The kubelet/cAdvisor stays unreachable (10250 and 6443
  stay closed), so there is no per-container CPU or memory for PROD; node-level use comes from node-exporter and
  CloudWatch (D4-03). 30081 is plain HTTP, office /32 only, and the metrics hold pod names and states, not data
  or secrets. Cost on PROD: about 20-30 MiB of memory (limit 64 MiB).
- **Monitoring images are not from ECR.** node-exporter (Docker Hub) and kube-state-metrics (`registry.k8s.io`)
  are pulled from their public registries with pinned versions. Handbook 3.3 says images come only from the
  team's ECR. We read that rule as covering the OpsFlow application images; mirroring these two into ECR is on the hardening roadmap.
- **DEV VM size stays 4 vCPU / 8 GB** (A-03): with monitoring, the app and Jenkins running, 2.2 GiB is used
  and 5.3 GiB available (see Evidence).

## Evidence

| Check | Result |
|---|---|
| DEV VM egress IP (`curl -s https://checkip.amazonaws.com`, in the VM, 26 Nov) | `119.148.18.62` = office /32 (A-06) |
| DEV VM memory with monitoring + app + Jenkins (`free -m`, 26 Nov) | total 7935 MiB, used 2255, available 5371 |
| DEV targets all up (`bash scripts/monitoring/verify.sh`) | 7 jobs up, `team=sirius`, `env=dev` (#657700) |
| PROD monitoring ports reachable from the office, private ports closed (TCP connect from `119.148.18.62`, 27 Nov 15:06 +06) | 9100, 30080, 30081 open; 6443, 10250, 3306, 2379 no answer. Rule source check: `terraform output node_ingress_rules` (Ahnaf Anan) |
| PROD targets up (`bash scripts/monitoring/dashboard-check.sh`, 27 Nov 08:07 UTC) | `prod-node`, `prod-backend`, `prod-kube-state-metrics` up, `env=prod`; 47 passed, 0 failed |
| `prod-kube-state-metrics` up, `kube_pod_container_status_restarts_total{env="prod"}` returns data (27 Nov, 12:08) | All 10 targets up, incl. `prod-kube-state-metrics` (`3.18.216.35:30081`); restarts query returns `dev 3`, `prod 1`. Screenshot `docs/screenshots/d5-01-1-targets.png` |
| Dashboard shows DEV and PROD side by side from real data (27 Nov) | `Nexora OpsFlow – Team Sirius` (uid `sirius-opsflow`) provisioned from git; 600 API requests sent to DEV and PROD at 12:09-12:12. Screenshot `docs/screenshots/d5-01-1-dashboard.png` |
