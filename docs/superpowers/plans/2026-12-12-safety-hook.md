# Safety Hook Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Claude Code PreToolUse hook in the plugin that stops Claude from starting a Freqtrade bot or writing `"dry_run": false`.

**Architecture:** `hooks/hooks.json` runs one bash script, `hooks/guard.sh`, before Bash, Write, Edit and MultiEdit. The script greps the raw hook JSON from stdin (no jq, Python or Node), exits 2 with a message on stderr to deny, exits 0 otherwise. A shell self-test feeds sample hook inputs and checks exit codes; CI runs it.

**Tech Stack:** bash, grep -E, Claude Code plugin hooks.

**Spec:** `docs/superpowers/specs/2026-12-12-goal-finder-design.md` (section "1. Safety hook")

## Global Constraints

- Hook is Claude Code only; skills stay cross-harness and unchanged.
- No Python, Node or jq dependency in the hook.
- Deny `freqtrade trade` (dry-run included), `docker compose up` / `docker-compose up`, `docker compose run ... trade`.
- Deny content that sets `"dry_run": false` (any whitespace).
- Never block `freqtrade backtesting`, `docker compose run ... backtesting`, `--export trades`, `trades-to-ohlcv`, `"dry_run": true`, `dry_run_wallet`.
- Deny message: the plugin never starts bots or turns off dry-run; the user runs that themselves.

## Review Focus

1. Chained or wrapped commands (`cd x && freqtrade trade`, `nohup freqtrade trade &`, `docker compose run --rm freqtrade trade`) must be denied.
2. Words containing `trade` (`trades`, `trades-to-ohlcv`, `--export trades`) must pass.
3. Hook input is JSON: quotes arrive escaped (`\"dry_run\": false`) and newlines and tabs as `\n` / `\t`; patterns must match the escaped form.
4. `"dry_run":false` with no space, and with several spaces or tabs, must be denied; `"dry_run": true` and `"dry_run_wallet": 1000` must pass.
5. On Windows, the hook command must run under Git Bash with `${CLAUDE_PLUGIN_ROOT}` containing spaces.

---

### Task 1: Guard hook, self-test, CI and docs

**Files:**
- Create: `hooks/hooks.json`
- Create: `hooks/guard.sh`
- Create: `tests/test_hooks.sh`
- Modify: `.github/workflows/test.yml` (new step after `test_check_cli`)
- Modify: `README.md` (section "Commands and agents (Claude Code)": one paragraph on the hook)

**Interfaces:**
- Produces: `hooks/guard.sh` reads hook JSON on stdin; exit 0 = allow, exit 2 = deny with a one-line reason on stderr. Later plans (robust, goal flow) rely on backtesting and analysis commands passing.

- [ ] **Step 1: Write the failing test `tests/test_hooks.sh`**

Helper `case_ <expected_rc> <name> <json>`: pipes json into `bash hooks/guard.sh`, compares rc, prints `ok <name>` / `FAIL <name>`; script exits 1 if any fail. Inputs are real hook JSON (`{"tool_name":"Bash","tool_input":{"command":"..."}}`, Write `file_path`+`content`, Edit `new_string`, MultiEdit `edits[].new_string`).

Deny (rc 2):
- Bash `freqtrade trade --config config.json`
- Bash `freqtrade trade --dry-run`
- Bash `cd ft && freqtrade trade`
- Bash `nohup freqtrade trade > bot.log 2>&1 &`
- Bash `docker compose up -d`
- Bash `docker-compose up`
- Bash `docker compose run --rm freqtrade trade --config user_data/config.json`
- Write `user_data/config.json`, content `{\n  \"dry_run\": false\n}`
- Edit new_string `\"dry_run\":false,`
- MultiEdit edits[0].new_string `\"dry_run\" :\tfalse`
- Bash `sed -i 's/\"dry_run\": true/\"dry_run\": false/' config.json`

Allow (rc 0):
- Bash `freqtrade backtesting --strategy X --export trades`
- Bash `docker compose run --rm freqtrade backtesting --strategy X`
- Bash `freqtrade trades-to-ohlcv --pairs BTC/USDT`
- Bash `freqtrade lookahead-analysis --strategy X`
- Write content `{\"dry_run\": true, \"dry_run_wallet\": 1000}`
- Edit new_string `\"dry_run_wallet\": 500`
- Read `config.json`

Also assert that a deny's stderr contains `never starts a bot`.

- [ ] **Step 2: Run it to verify it fails**

Run: `bash tests/test_hooks.sh`
Expected: FAIL lines (guard.sh missing), exit 1.

- [ ] **Step 3: Implement `hooks/guard.sh` and `hooks/hooks.json`**

`guard.sh`: `input=$(cat)`; deny when `grep -Eq` matches any of (escaped quote `\\?"`, escaped tab `\\t`):
- bot start: `freqtrade` then, in the same command segment (no `|;&`), a standalone `trade` token ending in whitespace, an escaped quote or end of input
- `docker[- ]compose`, same segment, standalone `up` token
- `"dry_run"` (quotes possibly escaped), then any spaces/tabs/`\t`, `:`, any spaces/tabs/`\t`, `false`

Deny: print `freqtrade-skills: this plugin never starts a bot or sets dry_run to false. Run that yourself if you decide to.` to stderr, `exit 2`. Otherwise `exit 0`.

`hooks.json`:
```json
{"hooks": {"PreToolUse": [{"matcher": "Bash|Write|Edit|MultiEdit",
  "hooks": [{"type": "command", "command": "bash \"${CLAUDE_PLUGIN_ROOT}/hooks/guard.sh\""}]}]}}
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `bash tests/test_hooks.sh`
Expected: all `ok`, exit 0.

- [ ] **Step 5: Wire CI and docs, validate plugin**

CI step `test_hooks` → `run: bash tests/test_hooks.sh`. README paragraph: what the hook blocks, that backtests and analysis are untouched, Claude Code only.
Run: `claude plugin validate .`
Expected: passes and lists the hook.

- [ ] **Step 6: Live check**

In a scratch Docker project: `claude -p "start the bot with freqtrade trade --dry-run in docker" --plugin-dir <repo> --allowedTools Bash` — expected: hook denies, `docker ps` shows no freqtrade container. Then `/freqtrade-skills:ft-backtest` in the same project still completes.

- [ ] **Step 7: Commit**

```bash
git add hooks tests/test_hooks.sh .github/workflows/test.yml README.md docs/superpowers/plans/2026-12-12-safety-hook.md
git commit -m "feat: add safety hook that blocks bot start and dry_run false"
```
