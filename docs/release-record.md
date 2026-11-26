# Release Record

One row per release promoted to PROD (D4-02.4). Fill it in **after** the PROD verification stage, from the
Jenkins build and `scripts/release/digest-check.ps1` (runbook section 5). A release is only recorded as
successful when the digest check passes and PROD verification is green.

| Field | v1.0.0 |
|---|---|
| Date / time (promotion approved) | `__ Nov 2026 hh:mm` |
| Git tag / commit | `v1.0.0` / `_______` |
| Image tag (both images) | `1.0.0-_______` |
| Jenkins build (tag build) | `#__` |
| Approver (manual approval) | `________` |
| Released by | Sumaiya Morshed |
| Backend digest (ECR = PROD) | `sha256:` |
| Frontend digest (ECR = PROD) | `sha256:` |
| Digest check DEV = ECR = PROD | PASS / FAIL: [docs/releases/v1.0.0-digest-check.md](releases/v1.0.0-digest-check.md) |
| PROD verification (rollout, health, smoke) | rollout ☐ health ☐ smoke ☐ (Jenkins `#__` console) |
| `/api/version` on PROD | `________` |
| Trivy gate | passed in build `#__` (`trivy-*.txt` artifacts) |
| Change ticket | Redmine #657671 |
| Rollback target | none (first release) |
| Notes | |

## History

| Version | Date | Commit | Image tag | Approver | Digest check | Verification | Result |
|---|---|---|---|---|---|---|---|
| v1.0.0 | | | | | | | |
