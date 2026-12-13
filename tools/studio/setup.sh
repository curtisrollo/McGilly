#!/usr/bin/env bash
# One-time init + smoke test. Run from the Mac's Terminal: cd ~/Projects/studio && ./setup.sh
set -euo pipefail
cd "$(dirname "$0")"
command -v claude >/dev/null || { echo "Claude Code not found. Install: npm i -g @anthropic-ai/claude-code"; exit 1; }
chmod +x scripts/*.sh
if [[ ! -d .git ]]; then
  git init -q -b main
  printf 'reports/\n.worktrees/\n.DS_Store\n' > .gitignore
  git add .gitignore scripts tasks setup.sh
  git commit -q -m "chore: init studio repo"
fi
./scripts/dispatch.sh tasks/000-smoke-test.md
echo; cat reports/000-smoke-test.diff
echo; git show feat/000-smoke-test:hello.txt 2>/dev/null | grep -q "Dev team online." && echo "SMOKE TEST PASSED" || echo "SMOKE TEST FAILED"
