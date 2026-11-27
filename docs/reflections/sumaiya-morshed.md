# Reflection: Sumaiya Morshed

## What I owned this week


| Day  | Your work                                                                                                                                                                                          |
| ---- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1–2 | Frontend and backend Dockerfiles (non-root, multi-stage), MySQL StatefulSet + PVC, persistence test, NodePort, image loader                                                                        |
| 3    | DR-2: image tag + Trivy gate (CRITICAL with fix blocks), triage                                                                                                                                    |
| 4    | DR-4 monitoring in the DEV VM; Prometheus, Grafana, Alertmanager + email; scraping PROD through the office IP; release record                                                                      |
| 5    | kube-state-metrics on PROD (30081) for pod restarts; dashboard as code; alert test (fired 08:38, resolved 08:43); rollback + restore practice (17 s, under 1 s); decision log; runbook; RELEASE.md |

## The hardest problem and how I diagnosed it

DR-2: image tag + Trivy gate (CRITICAL with fix blocks), triage:

the trivy reports were scanned after every trial and error, tfrigured out the bad images in correspondence to the reports and changed them, ran the pipelines again until the severities (critical,high,medium,low) came down to 0.


## A decision I would make differently



## What I learned

## What I would do next
