# Runbook v1: Nexora OpsFlow (Team Sirius)

**Version:** final (27 Nov), D5-04.4 · **Owner:** Sumaiya Morshed · tickets #657672, #658255
**Scope:** start, stop and check DEV and PROD; monitoring; release procedure (steps final after the v1.0.0 release, D4-02.4).

Where a command runs is marked in brackets:
**[Laptop]** PowerShell in the repo folder · **[VM]** inside the DEV VM (`vagrant ssh`, then `cd /vagrant`) ·
**[PROD]** on the PROD node over SSH · **[Browser]** a browser on the laptop.

> Secrets are never printed, pasted into chat or committed. Commands below only read them into the terminal
> of the person who needs them.

---

## 1. Environments

| | DEV | PROD |
|---|---|---|
| Where | VirtualBox VM `opsflow-dev-sirius` on the laptop (Vagrant), IP `192.168.56.10` | EC2 `t3a.medium`, `us-east-2`, Elastic IP (`terraform -chdir=terraform output -raw node_public_ip`) |
| Kubernetes | K3s `v1.31.4+k3s1`, single node | K3s `v1.31.4+k3s1`, single node (DR-1) |
| App | http://192.168.56.10:30080 | `http://<node_public_ip>:30080`, office IP only |
| Namespace | `opsflow-dev` | `opsflow-prod` |
| Jenkins | http://192.168.56.10:8080 | none (Jenkins in DEV deploys to PROD, DR-3) |
| Monitoring | Prometheus http://192.168.56.10:30090 · Grafana http://192.168.56.10:30300 | scraped from DEV (DR-4) |
| Access | `vagrant ssh` | SSH with your own key, from the office network only (A-21) |
| Images | built by Jenkins in the VM, tag = 7-char commit ID (DR-2) | pulled from ECR with the instance role (D4-01.4) |

**Prerequisites on the laptop:** VirtualBox, Vagrant, Git, AWS CLI with profile `nexora` (region `us-east-2`),
Terraform, and for PROD your public key in `terraform/ssh-public-keys/<name>.pub` (applied by Terraform).

---

## 2. DEV

### 2.1 Start DEV
[Laptop]
```powershell
cd C:\Users\BJIT\Documents\GitHub\nexora-opsflow-sirius
vagrant up --no-provision        # existing VM: just boot it
vagrant ssh
```
[VM]
```bash
kubectl get pods -n opsflow-dev          # mysql-0, opsflow-backend, opsflow-frontend: 1/1 Running
kubectl get pods -n monitoring           # prometheus, grafana, kube-state-metrics, node-exporter: 1/1 Running
curl -fsS http://127.0.0.1:30080/health/ready; echo     # {"status":"ready","database":"connected"}
cd /vagrant && bash scripts/monitoring/verify.sh        # "== Result: N passed, 0 failed"
```
K3s, Jenkins and all pods start by themselves; nothing has to be started by hand.

### 2.2 Stop DEV
[Laptop]
```powershell
vagrant halt
```
Everything stays on the VM disk. **While DEV is stopped, monitoring of DEV and PROD stops too** (DR-4).
Never use `vagrant destroy` unless the VM is meant to be rebuilt (section 2.4).

### 2.3 Deploy the app to DEV by hand
Normally Jenkins deploys. By hand, with an image tag that exists in the VM's Docker:
[VM]
```bash
docker images --format '{{.Repository}}:{{.Tag}}' | grep opsflow     # pick a tag present for both images
cd /vagrant && bash scripts/dev/deploy.sh <tag>
```
`deploy.sh` ends with `/health/ready` and `/api/version`; both must return JSON.

### 2.4 Rebuild DEV from scratch
[Laptop]
```powershell
$env:JENKINS_ADMIN_PASSWORD = "<choose one, not stored in git>"
vagrant destroy -f
vagrant up                        # provisions K3s, Docker, Jenkins (about 10 min)
vagrant ssh
```
[VM]
```bash
cd /vagrant
bash scripts/monitoring/deploy.sh               # monitoring platform
TAG=$(git rev-parse --short=7 HEAD)              # or run the Jenkins pipeline instead
docker build --pull --build-arg APP_VERSION="$TAG" -t opsflow-backend:$TAG  backend
docker build --pull --build-arg APP_VERSION="$TAG" -t opsflow-frontend:$TAG frontend
bash scripts/dev/deploy.sh $TAG
bash scripts/monitoring/verify.sh
```
Lost on rebuild: Prometheus history, Grafana UI changes, Jenkins build history, DEV MySQL data (seed reloads).

---

## 3. Monitoring (DR-4)

| | |
|---|---|
| Manifests | `k8s/monitoring/` (kustomize), namespace `monitoring` |
| Deploy / update | [VM] `cd /vagrant && bash scripts/monitoring/deploy.sh` (safe to re-run) |
| Check | [VM] `bash scripts/monitoring/verify.sh` (quick) or `--full` (also scales the backend to 0 for ~1 min and restarts Prometheus) |
| Targets | [Browser] http://192.168.56.10:30090/targets |
| Grafana login | user `admin`; password: [VM] `kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.admin-password}' \| base64 -d; echo` |
| Change scrape jobs | edit `k8s/monitoring/prometheus.yml`, commit, then run `deploy.sh` |
| Data kept | Prometheus 3 days / 4 GB on PVC `prometheus-data`; Grafana has no persistent storage (dashboards as JSON in git, D5-01) |

PROD targets (`prod-node`, `prod-backend`) only work while the VM's traffic leaves through the office IP
`119.148.18.62`. Check: [VM] `curl -s https://checkip.amazonaws.com`.

---

## 4. PROD

> Stopping or starting PROD affects the whole team. Announce it in the team chat first (A-18).

### 4.1 Start PROD
[Laptop]
```powershell
$id = terraform -chdir=terraform output -raw node_instance_id
aws ec2 start-instances --instance-ids $id --profile nexora --region us-east-2
aws ec2 wait instance-status-ok --instance-ids $id --profile nexora --region us-east-2
$ip = terraform -chdir=terraform output -raw node_public_ip      # Elastic IP: same as before the stop
```
Check, from the office network:
```powershell
curl.exe -fsS "http://${ip}:30080/health/ready"
ssh -i $HOME\.ssh\nexora-sirius-prod ubuntu@$ip "sudo k3s kubectl get pods -A"
```
K3s and the pods start by themselves (D3-04.2 reboot test). In Prometheus, `up{env="prod"}` returns to 1.

### 4.2 Stop PROD
[Laptop]
```powershell
aws ec2 stop-instances --instance-ids $id --profile nexora --region us-east-2
aws ec2 wait instance-stopped --instance-ids $id --profile nexora --region us-east-2
```
MySQL data stays on EBS. While stopped, the EBS volume and the Elastic IP still cost money: note the stop in
the cost record. PROD targets in Prometheus show as down; that is expected.

### 4.3 Health check
| Check | Command | Expected |
|---|---|---|
| App ready | [Laptop] `curl.exe -fsS http://<ip>:30080/health/ready` | `"status":"ready","database":"connected"` |
| Version | [Laptop] `curl.exe -fsS http://<ip>:30080/api/version` | the released version, `environment` PROD |
| Pods | [PROD] `sudo k3s kubectl -n opsflow-prod get pods` | all Running, backend and frontend 2+ replicas |
| Monitoring | [Browser] Prometheus `up{env="prod"}` | 1 for `prod-node` and `prod-backend` |

---

## 5. Release procedure (steps final after the v1.0.0 release, D4-02.4)

1. The commit is on `main`, Jenkins built, tested, scanned (Trivy gate) and pushed it to ECR; DEV runs it and
   DEV verification passed.
2. Tag the release: [Laptop] `git tag v1.0.x <commit>` then `git push origin v1.0.x`.
3. Jenkins picks up the tag (SCM polling, A-07) and stops at the **manual approval**. The approver checks the
   DEV result and approves.
4. Jenkins deploys **the same image digest** to PROD over SSH with its `prod-ssh` key; `kubectl` runs on the node (DR-3). Then it runs the PROD
   verification stage: rollout, health, smoke test.
5. **Digest check:** the ECR digest of the tag equals the image ID running on DEV and on PROD.
   [Laptop], on the office network, with the DEV VM running:
   `powershell -ExecutionPolicy Bypass -File scripts\release\digest-check.ps1 -Tag <image-tag> -Release v1.0.x`
   It compares DEV, ECR and PROD for both images, writes `docs/releases/<release>-digest-check.md` and exits 1
   on any mismatch.
6. Fill in the release record: version, commit, image digests, approver, time, verification result.
7. If verification fails: roll back (section 6).

## 6. Rollback (D5-02.3)

**When:** a new release fails PROD verification (section 5, step 7), pods do not become ready, or errors rise
after a release. Roll back first, find the cause afterwards. Announce it in the team chat (A-18).

**Why there is no outage:** backend and frontend use `RollingUpdate` with `maxUnavailable: 0, maxSurge: 1`.
A new pod that cannot start (wrong tag, failing probe) never replaces a running one, so the old version keeps
serving until the rollback.

### 6.1 Roll back one step (the previous image)
[PROD] over SSH (DR-3); in DEV the same commands without `sudo k3s` and with `-n opsflow-dev`.
```bash
sudo k3s kubectl -n opsflow-prod rollout history deploy/opsflow-backend
sudo k3s kubectl -n opsflow-prod rollout undo deploy/opsflow-backend
sudo k3s kubectl -n opsflow-prod rollout undo deploy/opsflow-frontend          # if the frontend was released too
sudo k3s kubectl -n opsflow-prod rollout status deploy/opsflow-backend --timeout=300s
sudo k3s kubectl -n opsflow-prod rollout status deploy/opsflow-frontend --timeout=180s
```
`rollout undo` goes back one revision. If the previous revision was itself bad (check `rollout history` and the
image of each ReplicaSet first), use 6.2.

### 6.2 Roll back to a known release tag
The last good tag is in [release-record.md](release-record.md). Both images use the same tag (DR-2), and the
tag is already in ECR, so nothing is rebuilt.
[PROD]
```bash
cd ~/opsflow && bash scripts/prod/deploy.sh <last-good-tag>        # e.g. 1.0.0-26f6edc
```

### 6.3 Check
| Check | Command | Expected |
|---|---|---|
| Image | [PROD] `sudo k3s kubectl -n opsflow-prod get deploy -o jsonpath='{..image}'` | the previous / last good tag |
| Pods | [PROD] `sudo k3s kubectl -n opsflow-prod get pods` | all Running and Ready, 2 per deployment, no `ErrImagePull` |
| App | [Laptop] `curl.exe -fsS http://<ip>:30080/health/ready` | `"status":"ready","database":"connected"` |
| Version | [Laptop] `curl.exe -fsS http://<ip>:30080/api/version` | the previous version |
| Monitoring | [Browser] Grafana `Nexora OpsFlow – Team Sirius` | PROD availability 1, no new restarts |

Then: add a row to the release record (result "rolled back"), and record the times in Redmine.

### 6.4 Measured
| Date | Env | Failure | Rollback started → done | Outage | By |
|---|---|---|---|---|---|
| 27 Nov, 09:14 UTC | DEV | bad image tag `opsflow-backend:bad-release`, new pod `ErrImageNeverPull` | 09:15:19 → 09:15:36 (**17 s**), back to `3df1fac` | none, `/health/ready` answered throughout | Sumaiya Morshed (practice, #658234) |
| | PROD | | | | Ahnaf Anan (D5-02.3) |

---

## 7. Troubleshooting (seen on 26 Nov)

| Symptom | Cause | Fix |
|---|---|---|
| `vagrant up`: "a VirtualBox machine with the name 'opsflow-dev-sirius' already exists" | `.vagrant` state lost track of the VM | Find the VM's UUID with `VBoxManage list vms`, write it to `.vagrant\machines\default\virtualbox\id`, then `vagrant up --no-provision` |
| `vagrant up`: "Authentication failure. Retrying..." and `vagrant ssh` asks for a password | Vagrant's private key for the VM is missing | `ssh-keygen -t ed25519 -f .vagrant\machines\default\virtualbox\private_key -N '""'`, then `Get-Content ...\private_key.pub \| vagrant ssh -c "cat >> ~/.ssh/authorized_keys"` (password `vagrant`), then `vagrant reload --no-provision` |
| Jenkins `Deploy PROD`: "REMOTE HOST IDENTIFICATION HAS CHANGED" | PROD was rebuilt, so it has a new host key (DR-3 pins it on first use) | [DEV VM] `sudo -u jenkins ssh-keygen -R <prod-ip> -f /var/lib/jenkins/.ssh/known_hosts_prod`, then run the release again |
| Pods in `InvalidImageName` / `ErrImagePull` | Wrong or missing image tag | Check tags with `docker images`, re-run `deploy.sh <tag>` with an existing tag |
| `curl -s ...` in PowerShell asks for "Uri:" | `curl` is an alias for `Invoke-WebRequest` in Windows PowerShell | Use `curl.exe`, or run it in the VM |
| A target is DOWN in Prometheus | Pod not running, or (PROD) not on the office network | `kubectl get pods`; for PROD check `curl -s https://checkip.amazonaws.com` = `119.148.18.62` |
