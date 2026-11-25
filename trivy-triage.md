# Trivy triage table

**Version:** v1 (25 Nov) · **Owner:** Sumaiya Morshed · **Source:** Jenkins build #___, tag `_______` (short commit SHA), Trivy 0.76.2 · **Policy:** [DR-2](decisions/dr-2-image-versioning-severity-gate.md)

## Summary

| Image | Critical | High | Medium | Low | Gate result |
|---|---|---|---|---|---|
| opsflow-backend | | | | | |
| opsflow-frontend | | | | | |

## Findings (all CRITICAL and HIGH)

Decision values: **Fix** (rebuild or upgrade), **Accept** (in `.trivyignore` with expiry), **Not affected** (code path not used), **No fix yet** (no fixed version, watch).

| ID | Image | CVE | Package | Installed | Fixed in | Severity | Decision | Reason | Owner | Review by |
|---|---|---|---|---|---|---|---|---|---|---|
| T-01 | | | | | | | | | Sumaiya Morshed | 27 Nov |

## Change log

| Version | Date | Change |
|---|---|---|
| v1 | 25 Nov | First triage from Day 3 pipeline scan |
