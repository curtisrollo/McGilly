#!/usr/bin/env bash
# Worker dispatcher: one task spec -> one isolated git worktree + branch -> Claude Code headless
# -> report in reports/ for Gemini to audit. Safe to run several in parallel.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE_BRANCH="${BASE_BRANCH:-master}"

TASK_FILE="${1:-}"
MODE="${2:-sonnet}"
if [[ -z "$TASK_FILE" || ! -f "$TASK_FILE" ]]; then
  echo "Usage: ./scripts/dispatch.sh tasks/001-feature.md [sonnet|opus]"; exit 1
fi
[[ "$MODE" == "sonnet" || "$MODE" == "opus" ]] || { echo "Mode must be sonnet or opus"; exit 1; }
# Resolve the spec before changing directory, so relative and absolute paths both work.
ABS_TASK="$(cd "$(dirname "$TASK_FILE")" && pwd)/$(basename "$TASK_FILE")"
cd "$ROOT"

TASK_NAME=$(basename "$TASK_FILE" .md)
BRANCH="feat/${TASK_NAME}"
WT="$ROOT/.worktrees/${TASK_NAME}"
REPORT="$ROOT/reports/${TASK_NAME}.diff"
LOG="$ROOT/reports/${TASK_NAME}.log"
mkdir -p "$ROOT/.worktrees" "$ROOT/reports"

if [[ -d "$WT" ]]; then
  echo ">>> [$TASK_NAME] Reusing existing worktree (rework pass)."
else
  git worktree add -q -B "$BRANCH" "$WT" "$BASE_BRANCH"
fi

echo ">>> [$TASK_NAME] Launching $MODE in .worktrees/$TASK_NAME ..."
PROMPT="Read the task spec at ${ABS_TASK} and implement it completely in the current directory. If reports/${TASK_NAME}.review.md exists at ${ROOT}/reports/, read it first and address every point. Only touch files relevant to this spec. When done, stage only the files you changed and commit with a short message."
( cd "$WT" && claude -p "$PROMPT" --model "$MODE" \
    --allowedTools "Read,Edit,Write,Bash(git add:*),Bash(git commit:*),Bash(git status:*),Bash(git diff:*)" </dev/null ) > "$LOG" 2>&1 || echo ">>> [$TASK_NAME] Claude exited with an error, see $LOG"

{
  echo "# Task: $TASK_NAME  Branch: $BRANCH  Model: $MODE"
  echo "# Commits:"; git -C "$WT" log --oneline "$BASE_BRANCH..HEAD" | sed 's/^/#   /'
  git -C "$WT" diff "$BASE_BRANCH...HEAD"
  if [[ -n "$(git -C "$WT" status --porcelain)" ]]; then
    echo "# WARNING: uncommitted changes left in worktree:"; git -C "$WT" status --porcelain | sed 's/^/#   /'
  fi
} > "$REPORT"
echo ">>> [$TASK_NAME] Done. Report: reports/${TASK_NAME}.diff ($(wc -l < "$REPORT") lines)"
