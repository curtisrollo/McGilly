# Audit: switch audit base branch to master

Scope: only the CLAUDE.md and scripts/audit-loop.sh edits, not the full diff against master.

PASS: This diff updates the default base branch from `main` to `master` in [CLAUDE.md](file:///Users/curtis/McGilly/CLAUDE.md#L6) and [audit-loop.sh](file:///Users/curtis/McGilly/scripts/audit-loop.sh#L11-L22) so git diffing and branch creation match this repository's actual `master` branch. The script passes syntax checks with no logic bugs, broken dependencies, or performance issues, and `BASE_BRANCH` remains overridable via environment variable.
