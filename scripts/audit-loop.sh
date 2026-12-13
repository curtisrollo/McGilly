#!/usr/bin/env bash
# Build-and-audit loop: Claude Code implements a task, Antigravity (agy) audits
# the diff, and Claude fixes any blockers until the audit passes or the cap hits.
#
# Usage: ./scripts/audit-loop.sh "task description"
#
# Env overrides:
#   CLAUDE_FLAGS  extra flags for claude -p (default: --permission-mode acceptEdits,
#                 so headless runs can actually write files)
#   MAX_LOOPS     audit rounds (default: 2)
#   BASE_BRANCH   branch to fork from and diff against (default: master)

set -euo pipefail

TASK="${1:-}"
if [[ -z "$TASK" ]]; then
  echo "Usage: $0 \"task description\"" >&2
  exit 1
fi

MAX_LOOPS="${MAX_LOOPS:-2}"
BASE_BRANCH="${BASE_BRANCH:-master}"
CLAUDE_FLAGS="${CLAUDE_FLAGS:---permission-mode acceptEdits}"
# CLAUDE.md asks Claude to run its own audit; this script already does that part.
NO_NESTED_AUDIT="Skip the CLAUDE.md audit loop; this script runs the agy audit externally."
AUDIT_PROMPT="Audit this diff for logic bugs, broken dependencies, and performance issues. If clean and ready to run, start with PASS: followed by a 2-sentence plain-English summary. If there are blockers, start with FAIL: followed by exact fixes."

for bin in claude agy git; do
  if ! command -v "$bin" >/dev/null 2>&1; then
    echo "Error: '$bin' not found in PATH." >&2
    exit 1
  fi
done

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Error: working tree is not clean; commit or stash first." >&2
  exit 1
fi

# Slug: lowercase, non-alphanumerics -> '-', trimmed, capped at 50 chars.
SLUG="$(printf '%s' "$TASK" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-50 | sed -E 's/-+$//')"
[[ -z "$SLUG" ]] && SLUG="task-$(date +%s)"
BRANCH="feat/$SLUG"
REPORT="reports/$SLUG-audit.md"

if git show-ref --verify --quiet "refs/heads/$BRANCH"; then
  echo "Error: branch '$BRANCH' already exists." >&2
  exit 1
fi

echo "==> Creating branch $BRANCH off $BASE_BRANCH"
git switch -c "$BRANCH" "$BASE_BRANCH"

mkdir -p reports
{
  echo "# Audit: $TASK"
  echo
  echo "Branch: \`$BRANCH\` — started $(date '+%Y-%m-%d %H:%M:%S')"
} > "$REPORT"

echo "==> Claude: implementing task"
# shellcheck disable=SC2086
claude -p "$TASK" --append-system-prompt "$NO_NESTED_AUDIT" $CLAUDE_FLAGS </dev/null

# Diff vs base, including untracked files (intent-to-add) but excluding audit reports.
capture_diff() {
  git add -N . >/dev/null 2>&1 || true
  git diff "$BASE_BRANCH" -- . ":(exclude)reports/"
}

# First non-blank line, leading whitespace and markdown emphasis stripped.
status_of() {
  awk 'NF { sub(/^[[:space:]*_#>`]+/, ""); print; exit }' <<< "$1"
}

STATUS="FAIL"
SUMMARY=""
ROUND=0

while (( ROUND < MAX_LOOPS )); do
  ROUND=$((ROUND + 1))

  DIFF="$(capture_diff)"
  if [[ -z "$DIFF" ]]; then
    echo "==> No changes against $BASE_BRANCH; nothing to audit."
    STATUS="NO CHANGES"
    SUMMARY="Claude produced no changes for task: $TASK"
    break
  fi

  echo "==> agy: audit round $ROUND/$MAX_LOOPS"
  AUDIT="$(agy -p "$AUDIT_PROMPT

\`\`\`diff
$DIFF
\`\`\`" </dev/null)" || true

  {
    echo
    echo "## Round $ROUND — $(date '+%Y-%m-%d %H:%M:%S')"
    echo
    echo "$AUDIT"
  } >> "$REPORT"

  FIRST="$(status_of "$AUDIT")"
  case "$FIRST" in
    PASS:*)
      STATUS="PASS"
      break
      ;;
    FAIL:*)
      STATUS="FAIL"
      SUMMARY="$AUDIT"
      ;;
    *)
      STATUS="FAIL"
      SUMMARY="Audit output did not start with PASS:/FAIL:. Raw output:
$AUDIT"
      ;;
  esac

  # Only fix if another audit round will verify the fix.
  if (( ROUND < MAX_LOOPS )); then
    echo "==> Claude: fixing audit blockers"
    # shellcheck disable=SC2086
    claude -p "An independent audit of your changes for the task \"$TASK\" found blockers. Fix them exactly as described:

$AUDIT" --append-system-prompt "$NO_NESTED_AUDIT" $CLAUDE_FLAGS </dev/null
  fi
done

# Summary for PASS: the audit text with its leading "PASS:" prefix stripped.
if [[ "$STATUS" == "PASS" ]]; then
  SUMMARY="$(printf '%s' "$AUDIT" | sed -E '/^[[:space:]]*$/d' | awk 'NR==1{sub(/^.*PASS:[*_[:space:]]*/,"")} {print}')"
fi

echo
echo "================ RESULT ================"
echo "Task:    $TASK"
echo "Branch:  $BRANCH"
echo "Status:  $STATUS (after $ROUND round(s))"
echo "Report:  $REPORT"
echo "----------------------------------------"
echo "$SUMMARY"
echo "========================================"

# Telegram notification. Values are read, not sourced, so .env can't execute code.
env_val() {
  grep -E "^[[:space:]]*(export[[:space:]]+)?$1=" .env | tail -n1 | sed -E "s/^[^=]*=//; s/^[\"']//; s/[\"'][[:space:]]*$//"
}

if [[ -f .env ]]; then
  TG_TOKEN="$(env_val TELEGRAM_BOT_TOKEN || true)"
  TG_CHAT="$(env_val TELEGRAM_CHAT_ID || true)"
  if [[ -n "$TG_TOKEN" && -n "$TG_CHAT" ]]; then
    MSG="audit-loop: $STATUS
Task: $TASK
Branch: $BRANCH

$SUMMARY"
    # Telegram caps messages at 4096 chars.
    MSG="${MSG:0:4000}"
    if curl -fsS -X POST "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" \
         --data-urlencode "chat_id=${TG_CHAT}" \
         --data-urlencode "text=${MSG}" >/dev/null; then
      echo "==> Sent summary to Telegram."
    else
      echo "Warning: Telegram notification failed." >&2
    fi
  fi
fi

[[ "$STATUS" == "PASS" || "$STATUS" == "NO CHANGES" ]]
