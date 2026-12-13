# Curtis

A game project in its earliest stage. There is no game code yet; the repository currently contains only development tooling.

## Project layout

| Path | Purpose |
| --- | --- |
| `scripts/audit-loop.sh` | Has Claude Code build a task, then has Antigravity audit the changes |
| `reports/` | Audit reports, one per task, created by the script |

## Development

### Requirements

- Bash and Git
- [Claude Code](https://claude.com/claude-code) (`claude`)
- Antigravity CLI (`agy`)

### Running the audit loop

Start from a clean working tree, then run:

```bash
./scripts/audit-loop.sh "Describe the task here"
```

The script creates a `feat/...` branch, asks Claude to implement the task, and asks Antigravity to audit the diff. If the audit finds blockers, Claude fixes them and the audit runs again, up to the round limit. Changes are left uncommitted for you to review.

Optional environment variables:

| Variable | Default | Description |
| --- | --- | --- |
| `MAX_LOOPS` | `2` | Maximum number of audit rounds |
| `BASE_BRANCH` | `main` | Branch to start from and compare against |
| `CLAUDE_FLAGS` | `--permission-mode acceptEdits` | Extra flags passed to `claude -p` |

### Telegram notifications (optional)

To receive a summary when a run finishes, create a `.env` file in the repository root:

```bash
TELEGRAM_BOT_TOKEN=your-bot-token
TELEGRAM_CHAT_ID=your-chat-id
```

Add `.env` to `.gitignore` and commit that change first. This keeps your token out of Git, and the script won't start while there are untracked files.

## The game

Gameplay, controls, and setup instructions will be added here once development begins.
