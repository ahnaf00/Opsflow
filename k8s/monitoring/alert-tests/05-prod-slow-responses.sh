#!/usr/bin/env bash
# Alert 5: ProdSlowResponses (PROD, warning, waits 10 min). UNIT test: PROD is not touched.
# Scenario (made-up data): every PROD request takes between 1 and 2 seconds (95th percentile about 1.9 s); a second case with fast requests must NOT fire.
# promtool, inside the running Prometheus pod, evaluates the DEPLOYED alert-rules.yml against this data and checks
# that the alert does not fire while healthy, then fires with the expected labels, summary and description.
# Why not live: breaking PROD on purpose needs an agreed window with the lead (and is not allowed after the freeze).
# Run in the DEV VM:  bash scripts/monitoring/alert-tests/05-prod-slow-responses.sh      (a few seconds)
source "$(dirname "$0")/lib.sh"
need
TMP=$(mktemp); trap 'rm -f "$TMP"' EXIT
cat > "$TMP" <<'YAML'
rule_files: [/etc/prometheus/alert-rules.yml]
evaluation_interval: 30s
tests:
  - interval: 30s
    input_series:
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="0.1"}'
        values: '0x40'
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="1"}'
        values: '0x40'
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="2"}'
        values: '0+10x40'
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="+Inf"}'
        values: '0+10x40'
    alert_rule_test:
      - eval_time: 5m
        alertname: ProdSlowResponses
        exp_alerts: []
      - eval_time: 15m
        alertname: ProdSlowResponses
        exp_alerts:
          - exp_labels: {severity: warning, team: sirius, env: prod}
            exp_annotations:
              summary: "PROD is answering slowly"
              description: "The slowest 5 in 100 PROD requests took longer than 1 second for 10 minutes."
  - interval: 30s
    input_series:
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="0.1"}'
        values: '0+10x40'
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="1"}'
        values: '0+10x40'
      - series: 'opsflow_http_request_duration_seconds_bucket{job="prod-backend", env="prod", le="+Inf"}'
        values: '0+10x40'
    alert_rule_test:
      - eval_time: 15m
        alertname: ProdSlowResponses
        exp_alerts: []
YAML
unit_test ProdSlowResponses "$TMP"
