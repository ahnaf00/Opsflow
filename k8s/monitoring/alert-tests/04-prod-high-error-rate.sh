#!/usr/bin/env bash
# Alert 4: ProdHighErrorRate (PROD, critical, waits 5 min). UNIT test: PROD is not touched.
# Scenario (made-up data): PROD gets 2 good and 0.5 failing (HTTP 500) requests per second = 20% failing; a second case has failures but almost no traffic and must NOT fire.
# promtool, inside the running Prometheus pod, evaluates the DEPLOYED alert-rules.yml against this data and checks
# that the alert does not fire while healthy, then fires with the expected labels, summary and description.
# Why not live: breaking PROD on purpose needs an agreed window with the lead (and is not allowed after the freeze).
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/04-prod-high-error-rate.sh      (a few seconds)
source "$(dirname "$0")/lib.sh"
need
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
cat > "$TMP" <<'YAML'
rule_files: [/etc/prometheus/alert-rules.yml]
evaluation_interval: 30s
tests:
  - interval: 30s
    input_series:
      - series: 'opsflow_http_requests_total{job="prod-backend", env="prod", method="GET", route="/api/products", status_code="200"}'
        values: '0+60x40'
      - series: 'opsflow_http_requests_total{job="prod-backend", env="prod", method="GET", route="/api/products", status_code="500"}'
        values: '0+15x40'
    alert_rule_test:
      - eval_time: 2m
        alertname: ProdHighErrorRate
        exp_alerts: []
      - eval_time: 10m
        alertname: ProdHighErrorRate
        exp_alerts:
          - exp_labels: {severity: critical, team: sirius, env: prod}
            exp_annotations:
              summary: "PROD is failing more than 5% of requests"
              description: "More than 5 in 100 PROD requests returned a server error (5xx) for 5 minutes, with real traffic (more than 3 requests a minute)."
  - interval: 30s
    input_series:
      - series: 'opsflow_http_requests_total{job="prod-backend", env="prod", method="GET", route="/api/products", status_code="500"}'
        values: '0+0.5x40'
    alert_rule_test:
      - eval_time: 10m
        alertname: ProdHighErrorRate
        exp_alerts: []
YAML
unit_test ProdHighErrorRate "$TMP"
