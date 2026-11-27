# DR-3: How Jenkins reaches and deploys to PROD securely

**Status:** Proposed (27 Nov) · accepted when the evidence below is filled in · **Owner:** Ahnaf Anan (D4-02.1)
**Related:** A-06, A-07, A-08, A-20, A-21, DR-1, DR-2, DR-4 · tickets #657643, #657662

## Context
Jenkins runs in the DEV VM on a workstation, on the office network, and is never reachable from the internet
(handbook 3.4). A release tag `v1.0.x` must promote the DEV-validated image (same digest) to PROD, but only
after a manual approval, and PROD must be verified automatically. Constraints:

- Handbook 5.3: SSH (22) only from the approved ranges and with key-based login. The Kubernetes API is never open
  to the internet, so only approved ranges or a tunnel may reach it. MySQL and metrics stay private.
- Least privilege for IAM, Jenkins credentials and Kubernetes access (handbook 5.1). All credentials stay in the
  Jenkins credential store and never appear in the Jenkinsfile, the repository or the console log (handbook 3.4).
  Handbook 5.2 lists the PROD kubeconfig under the Jenkins credential store, and never in Git.
- The only approved source is the office public IP `119.148.18.62/32` (A-06). The DEV VM's traffic leaves
  through it (checked 26 Nov, DR-4).
- The PROD node already pulls from ECR with its instance role, so no AWS keys are on the instance (A-20).
- No paid tools, Helm or Argo CD (handbook 3.8). AWS budget is $10.

## Options considered

| Criterion | A. SSH to the node, `kubectl` runs on the node | B. SSH tunnel to 6443, `kubectl` in Jenkins | C. Open 6443 to the office /32 | D. AWS SSM Run Command | E. PROD pulls releases itself |
|---|---|---|---|---|---|
| New exposure | None, uses the existing 22 rule | None, uses 22 | K8s API on the internet (office /32 only) | None, no inbound port | None |
| Meets handbook 5.3 | Yes | Yes ("tunnel only") | Allowed, but the API is reachable from the whole office network | Yes | Yes |
| Admin kubeconfig leaves the node | No | Yes, a copy in Jenkins | Yes, a copy in Jenkins | No | No |
| Credentials Jenkins needs | One SSH key | SSH key + kubeconfig | Kubeconfig | IAM keys with `ssm:SendCommand` on the instance | None |
| Fits manual approval + automatic verification | Yes, all in one pipeline | Yes | Yes | Yes | Hard: the deploy happens outside the pipeline run |
| Moving parts | Low | The tunnel must be opened and closed in each run | Low | SSM agent, extra IAM for both the role and the CI user | A poller or agent to build and run on PROD |
| Cost | $0 | $0 | $0 | $0 | $0 |

## Decision
**Option A.** Jenkins reaches PROD only by SSH and runs the deploy on the node itself (`Jenkinsfile`, stage
`Deploy PROD`):

- **Network path:** Jenkins in the DEV VM → office NAT `119.148.18.62` → PROD Elastic IP, port 22. The security
  group allows 22 only from `admin_cidrs`, the office /32 (`terraform/security.tf`). 6443, 10250, 2379-2380
  and 3306 have no rule.
- **Login:** keys only, with `PasswordAuthentication no`, `KbdInteractiveAuthentication no` and
  `PermitRootLogin no` (`terraform/templates/user-data.sh.tftpl`).
- **Credential:** Jenkins has its own key pair, separate from the engineers' keys. The private key is stored only in the
  Jenkins credential store as `prod-ssh` (SSH Username with private key) and is used through `withCredentials`
  with `set +x`, so it never appears in the repository or the console log. The PROD host key is pinned in its own
  `~/.ssh/known_hosts_prod` the first time Jenkins connects.
- **What runs:** Jenkins copies only `k8s/prod`, `scripts/prod` and the schema and seed SQL to `~/opsflow` on
  the node, then runs `scripts/prod/deploy.sh <image-tag>`. `kubectl` uses the kubeconfig on the node (mode
  600), so the cluster admin credential never leaves PROD. The node pulls the image from ECR with its instance role
  (A-20), so Jenkins sends no AWS keys to PROD.
- **When:** only after the `Approve PROD` input (approver recorded) and `Check release tag` (the `v1.0.x` tag
  in GitHub must point at the commit this run built and tested in DEV).
- **Verification:** `Verify PROD` checks `/health/ready`, `/api/version` and `/api/products` on port 30080 from
  the office IP, then compares the PROD pod image IDs with the ECR digest in `release-record.txt`. A
  mismatch fails the run.

**Change from A-08:** A-08 (23 Nov) proposed option B, an SSH tunnel to 6443. Option A uses the same port and the
same key but keeps the admin kubeconfig on the node and removes the step of opening and closing a tunnel. The
K8s API certificate still includes `127.0.0.1` (`--tls-san`), so an engineer can open a tunnel by hand for
troubleshooting if needed.

**Handbook 5.2 (kubeconfig for PROD):** our PROD deploy credential is the `prod-ssh` key, and it lives in
the Jenkins credential store as 5.2 requires. Jenkins never holds a PROD kubeconfig, because `kubectl` runs on the node, and
none is committed. We read 5.2 as "whatever gives Jenkins PROD access is only in the credential store" and
record that reading here (handbook 2.2). If option B is used later, the kubeconfig goes into the Jenkins credential store as
a Secret file.

## Why
- No new port is opened. The deploy uses the SSH rule already approved in D3-03.3.
- The most powerful credential, the K3s admin kubeconfig, stays on the node. Jenkins holds only one SSH key.
- One pipeline run covers approval, deploy and verification, so the run history is the release evidence.
- The method uses only tools that are already installed (OpenSSH, `kubectl` in K3s) and costs nothing.

## Consequences
- **The Jenkins key effectively has full control of the node.** It logs in as `ubuntu`, which has passwordless
  `sudo` (the Ubuntu cloud image default) and the cluster-admin kubeconfig. This risk is accepted for the
  engagement because the key is only in Jenkins and port 22 is open only to the office /32. Hardening roadmap: a dedicated `deploy` user with
  a `command=`-restricted key, and a kubeconfig for a ServiceAccount limited to namespace `opsflow-prod`.
- **Depends on the office IP**, the same as DR-4. Jenkins cannot deploy from another network. If the IP changes, update
  `admin_cidrs` and re-apply (A-06).
- **The host key is trusted on first use** (`StrictHostKeyChecking=accept-new`). After PROD is rebuilt the host
  key changes and the deploy fails until the old line is removed from `known_hosts_prod`. This is intended,
  and the fix is in the runbook (section 7).
- **`PROD_HOST` is set in the Jenkinsfile.** The Elastic IP survives stop and start, but a full rebuild gives a new IP, so the
  Jenkinsfile must be updated.
- **MySQL is not touched by the pipeline.** `deploy.sh` refuses to run if the MySQL secret or StatefulSet is missing.
- **Key rotation:** create a new key pair, add the public key to the node, update `prod-ssh` in Jenkins, run a
  release, then remove the old key from `authorized_keys`.

## Evidence

| Check | Result |
|---|---|
| SG: 22 only from the office /32, no 6443/10250/3306 rule (`terraform output node_ingress_rules`) | Pending |
| 6443 and 10250 closed from the office (TCP connect from the office IP `119.148.18.62`, 4 s timeout, 27 Nov 15:06 +06) | 6443, 10250, 3306, 2379 no answer; 22, 30080, 9100, 30081 open (see A-27, #657649) |
| Password login refused (`ssh -o PubkeyAuthentication=no ubuntu@<ip>`, 27 Nov 15:06 +06) | `ubuntu@3.18.216.35: Permission denied (publickey).` |
| Jenkins public key in `/home/ubuntu/.ssh/authorized_keys`, separate from the engineers' keys | Pending: record how it was added |
| `prod-ssh` listed in Jenkins credentials (screenshot, no key visible) | Pending |
| Release run: `Approve PROD` → `Deploy PROD` → `Verify PROD` green, `release-record.txt` shows PROD MATCH | Jenkins #___ |
| Console log of that run shows no key material | Jenkins #___ |
