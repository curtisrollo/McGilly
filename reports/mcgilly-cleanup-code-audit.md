# Audit: code added in the McGilly cleanup

Date: 2026-12-13. Scope: CLAUDE.md, .gitignore, scripts/, tools/studio and games/skyline-stack. edh-sim and the older Python files were not included.

## Round 1 (code as added)

FAIL: Found blocking CSS/JS, shell, and workflow bugs that break gameplay and script execution.

### 1. [index.html](file:///Users/curtis/McGilly/games/skyline-stack/index.html#L62-L67) — `.panel` overrides `[hidden]`, making the game unplayable
- **Bug:** `.panel` sets `display: flex;` in the author stylesheet, which overrides the user-agent `[hidden] { display: none; }` rule. On load, `#over` (`hidden`) renders on top of `#title`, and `elTitle.hidden = true; elOver.hidden = true;` in `start()` never hides either overlay, blocking all pointer input to `<canvas>`. Additionally, `.hud` precedes `.panel` in DOM order with no `z-index`, so overlays cover the `#sound` button.
- **Fix:** Add explicit `[hidden]` and stacking rules in `<style>`:
  ```css
  [hidden] { display: none !important; }
  .hud { z-index: 2; }
  .panel { z-index: 1; }
  ```

### 2. [dispatch.sh](file:///Users/curtis/McGilly/tools/studio/scripts/dispatch.sh#L26-L37), [merge.sh](file:///Users/curtis/McGilly/tools/studio/scripts/merge.sh#L6), and [setup.sh](file:///Users/curtis/McGilly/tools/studio/setup.sh#L7-L12) — Hardcoded `main` branch and nested `.git` repo creation
- **Bug:** `dispatch.sh` (`git worktree add ... main`, `main..HEAD`, `main...HEAD`) and `merge.sh` (`git checkout -q main`) hardcode `main`, but this repository's branch is `master` — running either script fails immediately with `fatal: invalid reference: main`. Meanwhile, `setup.sh` checks `if [[ ! -d .git ]]` inside `tools/studio/` and runs `git init -q -b main`, which creates a nested `.git` repository inside this tracked subdirectory.
- **Fix:**
  - In `dispatch.sh` and `merge.sh`, parameterize/detect the base branch instead of hardcoding `main`:
    ```bash
    BASE_BRANCH="${BASE_BRANCH:-$(git symbolic-ref --short HEAD 2>/dev/null || echo master)}"
    ```
    and replace all `main` references with `"$BASE_BRANCH"`.
  - In `setup.sh`, guard `git init` with `if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then` so it never initializes a nested repo inside an existing git checkout (or document/enforce copying `tools/studio` outside the repo first).

### 3. [dispatch.sh](file:///Users/curtis/McGilly/tools/studio/scripts/dispatch.sh#L5-L32) — Broken `TASK_FILE` path resolution and missing `</dev/null`
- **Bug:** `cd "$ROOT"` executes before validating `$TASK_FILE`, breaking invocations from the repo root (e.g. `./tools/studio/scripts/dispatch.sh tools/studio/tasks/000-smoke-test.md`). Passing an absolute path also breaks line 20 (`ABS_TASK="$ROOT/$TASK_FILE"` produces `$ROOT//abs/path`). Also, `claude -p` on line 31–32 omits `</dev/null`, which can hang in parallel/background runs.
- **Fix:** Resolve `ABS_TASK` before `cd "$ROOT"` and close stdin on `claude -p`:
  ```bash
  TASK_FILE="${1:-}"
  MODE="${2:-sonnet}"
  if [[ -z "$TASK_FILE" || ! -f "$TASK_FILE" ]]; then
    echo "Usage: ./scripts/dispatch.sh tasks/001-feature.md [sonnet|opus]"; exit 1
  fi
  ABS_TASK="$(cd "$(dirname "$TASK_FILE")" && pwd)/$(basename "$TASK_FILE")"
  ROOT="$(cd "$(dirname "$0")/.." && pwd)"
  cd "$ROOT"
  ```
  and change lines 31–32 to include `</dev/null`:
  ```bash
  ( cd "$WT" && claude -p "$PROMPT" --model "$MODE" \
      --allowedTools "Read,Edit,Write,Bash(git add:*),Bash(git commit:*),Bash(git status:*),Bash(git diff:*)" </dev/null ) > "$LOG" 2>&1 || echo ">>> [$TASK_NAME] Claude exited with an error, see $LOG"
  ```

### 4. [audit-loop.sh](file:///Users/curtis/McGilly/scripts/audit-loop.sh#L67-L75) & [CLAUDE.md](file:///Users/curtis/McGilly/CLAUDE.md#L1-L14) — `SIGPIPE` abort in `status_of()` and nested audit-loop conflict
- **Bug:** Under `set -euo pipefail`, `status_of()` pipes `printf '%s\n' "$1" | sed ... | head -n1`. When `$AUDIT` exceeds the pipe buffer (~64 KB), `head -n1` exits early and triggers `SIGPIPE` (exit 141), crashing the script before reporting or retrying. Separately, `audit-loop.sh` invokes `claude -p` in the repo root where `CLAUDE.md` instructs Claude to run its own `agy -p` audit loop and write to `reports/`, while `capture_diff()` only excludes `$REPORT` (not all of `reports/`), causing duplicate nested audits and report leakage into the diff.
- **Fix:**
  - Replace `status_of()` with a here-string (no pipe):
    ```bash
    status_of() {
      awk 'NF { sub(/^[[:space:]*_#>`]+/, ""); print; exit }' <<< "$1"
    }
    ```
  - In `capture_diff()`, exclude the entire `reports/` directory: `git diff "$BASE_BRANCH" -- . ":(exclude)reports/"`.
  - In `audit-loop.sh`, pass `--append-system-prompt "Skip the CLAUDE.md audit loop; this script runs the agy audit externally."` to `claude -p`.

### 5. [sw.js](file:///Users/curtis/McGilly/games/skyline-stack/sw.js#L11-L22) — `respondWith(undefined)` when offline on uncached requests
- **Bug:** For an uncached GET request while offline (such as Google Fonts), `hit` is `undefined` and `.catch(() => hit)` resolves to `undefined`, causing `e.respondWith(...)` to reject with a `TypeError`. Cache updates also run outside `e.waitUntil` and do not filter non-HTTP(S) schemes.
- **Fix:** Only return `hit` when defined, filter to `http:`/`https:`, and wrap background cache updates in `e.waitUntil`:
  ```js
  self.addEventListener('fetch', (e) => {
    if (e.request.method !== 'GET' || !e.request.url.startsWith('http')) return;
    e.respondWith(
      caches.match(e.request).then((hit) => {
        const fresh = fetch(e.request).then((res) => {
          if (res.ok) {
            const copy = res.clone();
            e.waitUntil(caches.open(CACHE).then((c) => c.put(e.request, copy)));
          }
          return res;
        });
        if (hit) {
          e.waitUntil(fresh.catch(() => {}));
          return hit;
        }
        return fresh;
      })
    );
  });
  ```

## Round 2 (fixes)

PASS: This diff cleanly fixes the Skyline Stack overlay visibility, HUD stacking, and service worker cache lifecycle while updating the audit and studio helper scripts to avoid nested audits, SIGPIPE failures, and hardcoded `main` branch assumptions. All shell syntax, CLI flags, git pathspecs, and browser APIs check out with no logic bugs, broken dependencies, or performance issues.
