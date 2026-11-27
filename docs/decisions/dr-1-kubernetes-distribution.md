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
| `kubectl get nodes` | | |
| Idle node memory (`free -m`) | Day 2 | Day 3 |
| K3s memory (`systemctl status k3s`) | Day 2 | Day 3 |
| Pod usage (`kubectl top pods -A`) | Day 2 | Day 3 |
| Reboot test result | | Day 3 |
