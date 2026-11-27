#!/usr/bin/env bash
# Alert 2: ProdBackendDown (PROD, critical, waits 2 min). UNIT test: PROD is not touched.
# Scenario (made-up data): the PROD backend answers for 1 minute, then stops answering.
# promtool, inside the running Prometheus pod, evaluates the DEPLOYED alert-rules.yml against this data and checks
# that the alert does not fire while healthy, then fires with the expected labels, summary and description.
# Why not live: breaking PROD on purpose needs an agreed window with the lead (and is not allowed after the freeze).
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/02-prod-backend-down.sh      (a few seconds)
source "$(dirname "$0")/lib.sh"
need
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
cat > "$TMP" <<'YAML'
rule_files: [/etc/prometheus/alert-rules.yml]
evaluation_interval: 30s
tests:
  - interval: 30s
    input_series:
      - series: 'up{job="prod-backend", instance="3.18.216.35:30080", env="prod", team="sirius"}'
        values: '1 1 0x12'
    alert_rule_test:
      - eval_time: 30s
        alertname: ProdBackendDown
        exp_alerts: []
      - eval_time: 4m
        alertname: ProdBackendDown
        exp_alerts:
          - exp_labels: {severity: critical, team: sirius, env: prod, job: prod-backend, instance: "3.18.216.35:30080"}
            exp_annotations:
              summary: "PROD OpsFlow backend is down"
              description: "Prometheus could not reach the PROD backend /metrics on 3.18.216.35:30080 for 2 minutes."
YAML
unit_test ProdBackendDown "$TMP"
