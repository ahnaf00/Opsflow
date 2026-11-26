# Trivy triage table

**Version:** v2 (26 Nov) · **Owner:** Sumaiya Morshed · **Source:** Jenkins build #___, tag `_______` (short commit SHA), Trivy 0.76.2 · **Policy:** [DR-2](decisions/dr-2-image-versioning-severity-gate.md)

## Summary

| Image | Critical | High | Medium | Low | Gate result |
|---|---|---|---|---|---|
| opsflow-backend (before fix, base `node:24-alpine`) | 0 | 6 | | | Pass (gate `CRITICAL`); fails `HIGH,CRITICAL` |
| opsflow-backend (after fix, Alpine 3.24.4) | 0 | 0 | 0 | 0 | Pass |
| opsflow-frontend (`nginx-unprivileged:1.29-alpine`, Alpine 3.23.4) | 0 | 0 | 0 | 0 | Pass |

Counts above are from a local pre-merge scan on 26 Nov with the pipeline's pinned `aquasec/trivy:0.76.2` (`--scanners vuln`, all severities, no `--ignore-unfixed`, no `.trivyignore`). Replace them with the Jenkins run's archived `reports/trivy-*.json` once the change is merged.

## Findings (all CRITICAL and HIGH)

Decision values: **Fix** (rebuild or upgrade), **Accept** (in `.trivyignore` with expiry), **Not affected** (code path not used), **No fix yet** (no fixed version, watch).

All six findings were in the npm CLI that ships with `node:24-alpine` (`/usr/local/lib/node_modules/npm/node_modules/...`). They were not in OpsFlow's own dependencies. The runtime container only runs `node src/server.js` and never calls npm.

| ID | Image | CVE | Package | Installed | Fixed in | Severity | Decision | Reason | Owner | Review by |
|---|---|---|---|---|---|---|---|---|---|---|
| T-01 | opsflow-backend | CVE-2026-102276 | brace-expansion (bundled in npm) | 5.0.9 | 5.0.10 | HIGH | Fix | npm, npx, corepack and yarn removed from the runtime stage of `backend/Dockerfile` | Sumaiya Morshed | 27 Nov |
| T-02 | opsflow-backend | CVE-2026-102278 | brace-expansion (bundled in npm) | 5.0.9 | 5.0.11 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | 27 Nov |
| T-03 | opsflow-backend | CVE-2026-109383 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | 27 Nov |
| T-04 | opsflow-backend | CVE-2026-109869 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | 27 Nov |
| T-05 | opsflow-backend | CVE-2026-19534 | undici (bundled in npm) | 6.28.0 | 6.28.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | 27 Nov |
| T-06 | opsflow-backend | CVE-2026-87018 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | 27 Nov |

`.trivyignore` stays empty: no finding is accepted or suppressed.

## Change log

| Version | Date | Change |
|---|---|---|
| v1 | 25 Nov | First triage from Day 3 pipeline scan |
| v2 | 26 Nov | T-01 to T-06 fixed by removing the bundled package managers from the backend runtime image; both images 0 Critical / 0 High. Table moved to `docs/` (handbook 4.3; DR-2 links here). |
