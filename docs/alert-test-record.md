# Alert Test Record

D5-01.3 (Redmine #658233) · Owner: Sumaiya Morshed · Handbook 10.4/10.5: "the alert has fired and resolved, with timestamps".

## Test

| Field | Value |
|---|---|
| Date | Fri 27 Nov 2026 |
| Environment | DEV only (`opsflow-dev`, K3s in the DEV VM). PROD not changed. |
| Alert | `OpsflowBackendDown` (`k8s/monitoring/alert-rules.yml`): `sum(up{job="opsflow-backend"}) == 0 or absent(up{job="opsflow-backend"})`, `for: 1m`, severity critical, team sirius, env dev |
| Failure injected | `kubectl -n opsflow-dev scale deploy/opsflow-backend --replicas=0`, restored to 1 |
| How | `vagrant ssh -c "bash /vagrant/scripts/monitoring/alert-test.sh"` |
| Notification | Alertmanager to e-mail (Mailtrap sandbox), `group_wait: 30s`, `group_interval: 5m`, `send_resolved: true` |
| Run by | ________ |

## Timeline

Times in UTC (Dhaka = UTC+6). Sources: K = Kubernetes events (`kubectl -n opsflow-dev get events`), P = Prometheus
(`ALERTS`, `up`, 5 s query step, rules evaluated every 30 s), A = Alertmanager (`alertmanager_notifications_total`), M = Mailtrap inbox.

| # | Event | UTC | Dhaka | Source |
|---|---|---|---|---|
| 1 | Backend scaled to 0, pod `opsflow-backend-5799cdfc9-xgnnw` stopped: outage starts | 08:35:53 | 14:35:53 | K |
| 2 | `OpsflowBackendDown` pending | 08:37:00 | 14:37:00 | P |
| 3 | `OpsflowBackendDown` firing (after `for: 1m`) | 08:38:00 | 14:38:00 | P |
| 4 | Firing e-mail sent (the script restores the backend only after Alertmanager reports the send) | between 08:38:00 and 08:38:30 | | A |
| 5 | Firing e-mail received: `[FIRING:1] OpsflowBackendDown (dev opsflow-backend critical sirius)` | 08:38 | 14:38 | M |
| 6 | Backend scaled back to 1, pod `opsflow-backend-5799cdfc9-2nnz2` created | 08:38:30 | 14:38:30 | K |
| 7 | Backend pod Ready | 08:38:37 | 14:38:37 | K |
| 8 | `OpsflowBackendDown` no longer firing | 08:39:00 | 14:39:00 | P |
| 9 | First successful scrape of the new pod (`up = 1`), alert fully cleared | 08:39:05 / 08:39:30 | 14:39:05 / 14:39:30 | P |
| 10 | Resolved e-mail sent (2 e-mails sent in total, 0 failed, checked 08:43:44) | before 08:43:44 | | A |
| 11 | Resolved e-mail received: `[RESOLVED] OpsflowBackendDown (dev opsflow-backend critical sirius)` | 08:43 | 14:43 | M |

## Measurements

| Measure | Value |
|---|---|
| Outage (scale to 0 → pod Ready) | 2 min 44 s (08:35:53 → 08:38:37) |
| Time to detect (outage → pending) | 1 min 07 s |
| Time to fire (outage → firing) | 2 min 07 s (1 min 07 s to detect + `for: 1m`) |
| Time to resolve in Prometheus (pod Ready → not firing) | 23 s |
| E-mails | 2 sent (firing + resolved), 0 failed |
| Outage → firing e-mail received | about 2 min (08:35:53 → 08:38) |
| Resolved e-mail after recovery | about 5 min after the pod was Ready (08:38:37 → 08:43): Alertmanager sends the resolve at the next `group_interval` (5m) after the firing e-mail |
| PROD during the test | `up{job="prod-backend"}` = 1 for all 157 samples 08:33-08:46; `ProdBackendDown` never active |

## Observation

After the restore, the alert went from firing back to pending at 08:39:00 and cleared at 08:39:30, without firing
again. The two halves of the rule produce different label sets: `absent(...)` (no target, labels `job=opsflow-backend`)
and `sum(...) == 0` (new pod discovered but not yet scraped, no labels). Prometheus treats them as two alerts, so the
first resolved when the new pod's target appeared and the second was pending until the first successful scrape.
No extra e-mail was sent. A single expression, `(sum(up{job="opsflow-backend"}) or vector(0)) == 0`, avoids the
switch; recorded for the hardening roadmap, not changed before the freeze.

## Evidence

- Script output of `scripts/monitoring/alert-test.sh` (timeline table, `PROD: up for the whole test`, `== PASS`)
- Mailtrap: firing e-mail 2026-11-27 08:38 UTC `docs/screenshots/d5-01-3-email-firing.png`,
  resolved e-mail 2026-11-27 08:43 UTC `docs/screenshots/d5-01-3-email-resolved.png`
- Live: Prometheus http://192.168.56.10:30090/alerts, Grafana http://192.168.56.10:30300/d/sirius-opsflow ("Alerts firing" panel)
