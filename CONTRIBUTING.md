# Repository rules (Team Sirius)

**Flow:** GitHub Flow with release tags. `main` is always deployable and changes only through pull requests.

| Item | Rule | Example |
|---|---|---|
| Branch | `feature\|fix\|hotfix/RM-<ticket>-<name>`, merged within a day | `feature/RM-1234-dev-vm` |
| Commit | `refs #<ticket> <summary>` | `refs #1234 Add Vagrantfile` |
| PR title | `RM-<ticket> <title>` | `RM-1234 DEV VM foundation` |
| Review | 1 teammate who did not write it | |
| Merge | Merge commit or rebase. **Never squash.** | |
| Release tag | `v1.0.<n>` promotes to PROD. Freeze tag `v1.0-prr` | `v1.0.0` |

**Other rules**
- Use the Redmine ticket number, not the work-item ID (D1-05).
- Pair freely and credit with `Co-authored-by:` in the commit.
- Never commit secrets, `.env`, kubeconfigs, keys or Terraform state. A leaked secret is rotated first, then raised as an Incident in Redmine.
- Never push to `upstream` (the client repository).
- Do not modify `backend/`, `frontend/` or `database/`. Add delivery and operations files only.
- All documents live in `docs/`.
