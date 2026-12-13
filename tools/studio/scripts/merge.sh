#!/usr/bin/env bash
# After Gemini approves: ./scripts/merge.sh 001-player
set -euo pipefail
cd "$(dirname "$0")/.."
NAME="${1:?Usage: ./scripts/merge.sh <task-name>}"
git checkout -q "${BASE_BRANCH:-master}"
git merge --no-ff -m "merge: $NAME" "feat/$NAME"
git worktree remove ".worktrees/$NAME"
git branch -d "feat/$NAME"
echo ">>> Merged and cleaned up $NAME"
