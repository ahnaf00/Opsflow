# DR-3: Image versioning and the Trivy severity gate

**Status:** Accepted (25 Nov) · **Owner:** Sumaiya Morshed

## Context
Jenkins in the DEV VM builds the backend and frontend images on every change to `main`. The handbook requires *build once, promote everywhere*: the image tested in DEV is the image released to PROD, identified by tag and digest and never rebuilt. Both images must be scanned with Trivy before deployment, and the pipeline must stop when the severity gate is breached. The naming convention sets image tags to the short commit ID, plus the release tag on promotion.

## Options considered

**Image tag**

| Option | Traceable to commit | Immutable | Matches naming convention |
|---|---|---|---|
| `latest` | No | No | No |
| Jenkins build number | Only through Jenkins | Yes | No |
| `<version>-<short SHA>` | Yes | Yes | No |
| Short commit SHA, version as label, release tag added on promotion | Yes | Yes | Yes |

**Severity gate**

| Option | Effect |
|---|---|
| Report only, no gate | Nothing is ever blocked |
| Fail on CRITICAL with a fix available | Blocks real, fixable risk with little noise |
| Fail on HIGH and CRITICAL | Blocks often because of base-image churn that the team cannot fix in time |

## Decision
- **Tag:** the 7-character short commit SHA, for example `3f9c2ab`. Both images get the same tag. `latest` is never used. On promotion (Day 4) the same image also receives the release tag, for example `v1.0.0`.
- **Version:** the application version from `backend/package.json` is stored in the image label `org.opencontainers.image.version`, in the Jenkins build name (`#12 3f9c2ab (v1.0.0)`) and in `build-info.txt`. The commit and source repository are stored in `org.opencontainers.image.revision` and `.source`.
- **Digest:** every build writes `build-info.txt` (commit, version, tag, build number and the digest of each image) and archives it in Jenkins with a fingerprint. Locally the digest is the image ID. After the ECR push (D3-05.2) the registry digest is added, and PROD is checked against the same digest (D4-02.3).
- **Scan:** Trivy `0.76.2` (pinned image `aquasec/trivy:0.76.2`) scans both images on every build, after the build and before any push or deploy. The full report for each image (all severities, JSON and table) is archived under `reports/`.
- **Gate:** the build fails if either image has a **CRITICAL vulnerability with a fix available**. HIGH and lower are reported and triaged, not blocking. Both images are always scanned and reported before the stage fails. The threshold is the pipeline parameter `GATE_SEVERITY` (default `CRITICAL`).
- **Exceptions:** an accepted finding goes in `.trivyignore` with an `exp:` date and a row in [docs/trivy-triage.md](../trivy-triage.md). No exception without an expiry date and an owner.

## Consequences
- Any running pod's image tag maps directly to a commit in GitHub.
- A fixable CRITICAL stops the pipeline before the image reaches ECR, DEV or PROD.
- HIGH findings stay visible and are reviewed in the triage table, with a final review on Day 5 (D5-04.8).
- The Trivy vulnerability database is cached in the DEV VM (`/var/lib/jenkins/.cache/trivy`), so repeat scans take seconds. The first scan of the day downloads it.
- Jenkins keeps up to 200 runs, so the passing and failing runs used as evidence are not discarded during the week.

## Evidence

| Item | Build / link |
|---|---|
| Passing build, gate `CRITICAL`, reports archived | Jenkins #___ |
| Failing build, gate `HIGH,CRITICAL`, pipeline stopped at the Trivy stage | Jenkins #___ |
| `build-info.txt` with tag, version and digest | Jenkins #___ artifacts |
| Image labels (`docker image inspect`) | Redmine #657280 |
| Triage table v1 | [docs/trivy-triage.md](../trivy-triage.md) |
