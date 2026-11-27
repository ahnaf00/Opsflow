# DR-1: Kubernetes distribution for DEV and PROD

**Status:** Draft (23 Nov) · final Day 3 · **Owner:** Ahnaf Anan

## Context
Single-node Kubernetes in DEV (Vagrant VM on a workstation) and PROD (one EC2 instance). EKS and managed Kubernetes are not allowed. AWS budget is $10, so the PROD instance must be small. PROD must come back by itself after a reboot.

## Options considered

| Criterion | K3s | Kind | Minikube |
|---|---|---|---|
| Install | One binary, one command | Needs Docker | Needs a driver (Docker or VM) |
| Memory footprint | Low | Low, plus Docker | Higher |
| Survives reboot | Yes, systemd service | No, cluster lost unless recreated | Partly, needs `minikube start` |
| Built-in storage | Local-path provisioner (PVC works) | Local-path | Hostpath |
| Fit for a real server (PROD) | Designed for it | Test-only | Dev-only |
| Same tool in DEV and PROD | Yes | No | No |

## Decision
**K3s, same pinned version (`v1.31.4+k3s1`) in DEV and PROD.**

## Consequences
- One tool and one set of commands for both environments.
- Reboot resilience in PROD comes from systemd, with no manual steps.
- K3s ships Traefik and a local-path storage class. Whether to keep Traefik is decided on Day 2.
- The K8s API (6443) must stay closed to the internet, so access is by SSH to the node, which runs `kubectl` locally (DR-3).

## Evidence (fill in)
| Measure | DEV | PROD |
|---|---|---|
| `kubectl get nodes` | `opsflow-dev` Ready, `v1.31.4+k3s1`, Ubuntu 22.04.5, containerd 1.7.23-k3s2 (27 Nov 09:06 UTC) | |
| Node memory (`free -m`) | total 7935 MiB, used 2688, available 4980, with app + monitoring + Jenkins running (27 Nov) | Day 3 |
| K3s memory (`systemctl show k3s -p MemoryCurrent`) | 774 MiB for the k3s unit incl. containerd; `k3s-server` process 545 MiB (27 Nov) | Day 3 |
| Pod usage (`kubectl top pods -A`) | largest: mysql-0 458Mi, grafana 296Mi, prometheus 256Mi, traefik 30Mi, backend 28Mi, frontend 6Mi (27 Nov) | Day 3 |
| Reboot test result | | Day 3 |
