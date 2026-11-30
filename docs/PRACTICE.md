# Practice runbook

Run everything in **Git Bash** from the repo root. The team VM (`nexora-opsflow-sirius-dev`) must be off: same IP.

| # | Step | Command |
|---|---|---|
| 1 | Keys and password (once) | `bash scripts/practice/init.sh` |
| 2 | Add the printed public key in GitHub, read only (once) | repo > Settings > Deploy keys |
| 3 | Commit and push the changes | `git push` |
| 4 | DEV: K3s, Docker, Jenkins, monitoring | `vagrant up` |
| 5 | PROD: buckets, apply, node, data, Jenkins | `bash scripts/practice/up.sh` |
| 6 | Deploy | Jenkins `opsflow` > Build Now. For PROD tag the commit first: `git tag v1.0.3 && git push origin v1.0.3`, then approve |
| 7 | Stop paying | `bash scripts/practice/down.sh` |

Start over: DEV `vagrant destroy` then `vagrant up`. PROD `down.sh` then `up.sh`, then Build Now (ECR is empty after a destroy).

- Jenkins http://192.168.56.10:8080 (user `admin`), Grafana :30300, Prometheus :30090.
- A plain `terraform apply` also works, but then run `bash scripts/prod/bootstrap-node.sh` and `bash scripts/practice/sync.sh`.
  Your public IP changed? Run `up.sh` again.
- Data: `down.sh` takes a last backup and `up.sh` restores the newest one. Backups are kept 7 days.
- While PROD is down the pipeline stops after DEV and the PROD alerts fire. That is normal.
- Alert e-mail: put the SMTP password in `~/.opsflow-practice/smtp-password` before `vagrant up`.
- The end of the practice: empty and delete the two `opsflow-ahnaf-*` buckets last.
