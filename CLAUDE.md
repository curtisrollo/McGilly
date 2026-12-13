# Automated Build & Audit Workflow

Whenever the user asks you to build, change, or fix anything in this project, follow this loop automatically without asking them to run commands:

1. Implement the requested changes.
2. Stage untracked files minimally (`git add -N .`) and capture `git diff master -- . ':!reports/'`.
3. Run an automated audit using Antigravity CLI (`agy`) in headless mode (`</dev/null` is required so it never hangs):
   - Prompt `agy -p` with the diff and instruct it: *"Audit this diff for logic bugs, broken dependencies, and performance issues. If clean and ready to run, start with PASS: followed by a 2-sentence plain-English summary. If there are blockers, start with FAIL: followed by exact fixes."*
4. If `agy` replies with `FAIL:`, fix the issues and re-run the `agy` audit (maximum **2 audit rounds** total).
5. Save the final audit output to `reports/`.
6. Report back to the user in plain English with:
   - What you built
   - Gemini's (`agy`) final PASS/FAIL verdict and notes
   - Whether it's ready to test
