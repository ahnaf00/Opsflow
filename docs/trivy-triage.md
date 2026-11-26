# Trivy triage table

**Version:** v3 (26 Nov) · **Owner:** Sumaiya Morshed · **Source:** Jenkins build #___, tag `b43b8dd` (merge of PR #17), Trivy 0.76.2 · **Policy:** [DR-2](decisions/dr-2-image-versioning-severity-gate.md)

**Status:** all findings closed. Both images scan clean at every severity, and nothing is suppressed.

## Summary

| Image | Critical | High | Medium | Low | Gate result |
|---|---|---|---|---|---|
| opsflow-backend (before fix, base `node:24-alpine`) | 0 | 6 | | | Pass (gate `CRITICAL`); fails `HIGH,CRITICAL` |
| opsflow-backend (after fix, Alpine 3.24.4) | 0 | 0 | 0 | 0 | Pass (also passes `HIGH,CRITICAL`) |
| opsflow-frontend (`nginx-unprivileged:1.29-alpine`, Alpine 3.23.4) | 0 | 0 | 0 | 0 | Pass (also passes `HIGH,CRITICAL`) |

The "after fix" and frontend rows are from the Jenkins run's archived `reports/trivy-*.json`: `--scanners vuln`, all severities, no `--ignore-unfixed`, no `.trivyignore`. The "before fix" row is from the Day 3 pipeline scan (v1).

## Fixes in place

These changes give the zero counts above. Keep them. Reverting either one brings the findings back.

| Fix | Where | Clears |
|---|---|---|
| Remove the package managers bundled with `node:24-alpine` (npm, npx, corepack, yarn) from the runtime stage. The app runs with plain `node`. Dependencies are still installed with npm in the `deps` stage. | `backend/Dockerfile`, runtime stage `RUN` (PR #17) | T-01 to T-06 (HIGH, in npm's bundled `undici` and `brace-expansion`) |
| `apk upgrade --no-cache` in each runtime stage | `backend/Dockerfile`, `frontend/Dockerfile` (#657282) | Alpine base-image CVEs, including the 3 CRITICAL fixed before v1 |

When the base image or the Node major version changes, rescan before merging. A new `node` image can bring the package managers back in a different path.

## Findings (all CRITICAL and HIGH)

Decision values: **Fix** (rebuild or upgrade), **Accept** (in `.trivyignore` with expiry), **Not affected** (code path not used), **No fix yet** (no fixed version, watch).

All six findings were in the npm CLI that ships with `node:24-alpine` (`/usr/local/lib/node_modules/npm/node_modules/...`), not in OpsFlow's own dependencies. The runtime container only runs `node src/server.js` and never calls npm.

| ID | Image | CVE | Package | Installed | Fixed in | Severity | Decision | Reason | Owner | Status |
|---|---|---|---|---|---|---|---|---|---|---|
| T-01 | opsflow-backend | CVE-2026-102276 | brace-expansion (bundled in npm) | 5.0.9 | 5.0.10 | HIGH | Fix | npm, npx, corepack and yarn removed from the runtime stage of `backend/Dockerfile` | Sumaiya Morshed | Closed 26 Nov, not in rescan |
| T-02 | opsflow-backend | CVE-2026-102278 | brace-expansion (bundled in npm) | 5.0.9 | 5.0.11 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | Closed 26 Nov, not in rescan |
| T-03 | opsflow-backend | CVE-2026-109383 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | Closed 26 Nov, not in rescan |
| T-04 | opsflow-backend | CVE-2026-109869 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | Closed 26 Nov, not in rescan |
| T-05 | opsflow-backend | CVE-2026-19534 | undici (bundled in npm) | 6.28.0 | 6.28.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | Closed 26 Nov, not in rescan |
| T-06 | opsflow-backend | CVE-2026-87018 | undici (bundled in npm) | 6.28.0 | 6.29.1 | HIGH | Fix | Same as T-01 | Sumaiya Morshed | Closed 26 Nov, not in rescan |

No open findings. `.trivyignore` stays empty: no finding is accepted or suppressed.

## Change log

| Version | Date | Change |
|---|---|---|
| v1 | 25 Nov | First triage from Day 3 pipeline scan |
| v2 | 26 Nov | T-01 to T-06 fixed by removing the bundled package managers from the backend runtime image; both images 0 Critical / 0 High (local pre-merge scan). Table moved to `docs/` (handbook 4.3; DR-2 links here). |
| v3 | 26 Nov | Fix merged (PR #17). Jenkins scan confirms 0 at every severity on both images. T-01 to T-06 closed. Added "Fixes in place" section. |
