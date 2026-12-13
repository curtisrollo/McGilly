#!/usr/bin/env bash
# One-time init + smoke test. Run from the Mac's Terminal: cd ~/McGilly/tools/studio && ./setup.sh
set -euo pipefail
cd "$(dirname "$0")"
command -v claude >/dev/null || { echo "Claude Code not found. Install: npm i -g @anthropic-ai/claude-code"; exit 1; }
chmod +x scripts/*.sh
# Inside an existing repo (such as McGilly), use that one instead of nesting another.
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  git init -q -b master
  printf 'reports/\n.worktrees/\n.DS_Store\n' > .gitignore
  git add .gitignore scripts tasks setup.sh
  git commit -q -m "chore: init studio repo"
fi
./scripts/dispatch.sh tasks/000-smoke-test.md
echo; cat reports/000-smoke-test.diff
echo; git show feat/000-smoke-test:hello.txt 2>/dev/null | grep -q "Dev team online." && echo "SMOKE TEST PASSED" || echo "SMOKE TEST FAILED"
