# DR-4: Where the monitoring platform runs and how it reaches PROD

**Status:** Proposed (26 Nov) · final with D4-04.3/04.4 evidence · **Owner:** Sumaiya Morshed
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
- **No Kubernetes workload metrics from PROD.** kube-state-metrics and the kubelet are not reachable
  (10250 and 6443 stay closed). PROD pod and node health come from node-exporter, the app's `up`, and
  CloudWatch (D4-03).
- **DEV VM size stays 4 vCPU / 8 GB** (A-03): with monitoring, the app and Jenkins running, 2.2 GiB is used
  and 5.3 GiB available (see Evidence).

## Evidence

| Check | Result |
|---|---|
| DEV VM egress IP (`curl -s https://checkip.amazonaws.com`, in the VM, 26 Nov) | `119.148.18.62` = office /32 (A-06) |
| DEV VM memory with monitoring + app + Jenkins (`free -m`, 26 Nov) | total 7935 MiB, used 2255, available 5371 |
| DEV targets all up (`bash scripts/monitoring/verify.sh`) | 7 jobs up, `team=sirius`, `env=dev` (#657700) |
| PROD SG allows only 30080 and 9100 from the office /32 for monitoring | Pending: `terraform output node_ingress_rules`, added with D4-04.3 |
| PROD targets up (Prometheus targets page) | Pending: added when PROD is scraped |
