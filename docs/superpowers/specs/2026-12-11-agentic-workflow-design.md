# Agentic workflow: one-command strategy flows

## Intent
Today the plugin is nine reference skills: the agent reads them, but the user still drives every step (write, download data, validate, backtest, report). The user wants single-command flows: create or convert a strategy end to end, and a backtest shortcut that figures out config, strategy, timeframe and data by itself.

## Goals
- One orchestration skill, `freqtrade-workflow`, that chains the existing skills into flows and works in every harness (Codex, Cursor, Gemini, Copilot, AGENTS.md fallback).
- Claude Code slash commands as thin shortcuts into that skill: `/ft-new`, `/ft-migrate`, `/ft-backtest`, `/ft-validate`.
- Two Claude Code subagents: `freqtrade-runner` (runs long freqtrade commands, returns only metrics) and `strategy-reviewer` (read-only lookahead audit of strategy code).
- The validation gate stays mandatory inside every flow.

## Non-goals / anti-goals
- No hooks (gate enforcement, edit reminders): noisy and harness-bound. Revisit later.
- No duplication of skill content in commands or agents: commands say which flow to run, the skill holds the steps. Two copies would drift, and only `skills/` is version-bumped and CLI-checked today.
- Never set `dry_run: false`, never start `trade`, never write API keys. A flow ends at a report, not a running bot.
- `/ft-backtest` must not present numbers as trustworthy when the gate has not passed on that strategy file.
- Hyperopt is not run by default (slow, overfit-prone); `/ft-new` offers it at the end.

## Approaches
1. **Chosen (A): orchestration skill + thin commands + 2 agents.** Flow logic is cross-harness; Claude Code gets shortcuts and context-saving subagents on top.
2. (B) Flow logic written directly into commands: fewer files, but Claude Code only, against the repo's cross-harness aim.
3. (C) A plus hooks enforcing the gate: strongest guarantee, but noisy and harness-specific. Deferred.

## Design

### `skills/freqtrade-workflow/SKILL.md`
Same conventions as the other skills: frontmatter `name`/`description`/`license`, `Pinned Freqtrade release: <tag>.` line, footer last, under 300 lines, listed in AGENTS.md. It routes to the existing skills for detail rather than repeating them.

Shared steps every flow uses:
- **Detect environment:** Docker (`docker-compose.yml` / `freqtradeorg/freqtrade` image) or native (`freqtrade` on PATH); user dir; config (`user_data/config.json`, `config.json`, or `--config` given). If several candidates exist, ask once.
- **Detect strategy:** argument, else `freqtrade list-strategies`; ask if ambiguous. Read `timeframe`, `startup_candle_count`, informative timeframes, `can_short`.
- **Ensure data:** check `list-data`; download missing pairs/timeframes for the timerange plus startup candles (freqtrade-setup).
- **Gate:** lookahead-analysis + recursive-analysis per freqtrade-validation. On failure, fixes come from the fix catalog; the gate is re-run after each fix.
  - Code the flow wrote itself (`new`): the agent applies fixes and re-runs the gate, at most 3 rounds; still failing after 3, it stops and reports what remains.
  - The user's own code (`validate`, `migrate`): the agent proposes fixes (with `strategy-reviewer` output as evidence) and applies them only after the user confirms, copying the file to `<name>.py.bak` first. Same 3-round limit.
- **Gate state:** kept only in the conversation. A later step in the same session counts the gate as passed if it passed on the same strategy file and the file has not been edited since. No marker files are written into the user's project, so a new session always starts "unvalidated".
- **Report:** short table (trades, profit %, max drawdown, win rate, profit factor, Sharpe/Sortino/Calmar where shown), gate status, timerange, and the "a pass is not proof" caveat.

Flows (sections in the skill, one per command):
- **new** (`/ft-new <idea>`): clarify idea into entry/exit rules, timeframe, pairs, long/short; write strategy (freqtrade-strategy, callbacks if needed); ensure data; plain backtest; gate; backtest again if code changed; report; offer hyperopt (freqtrade-hyperopt with out-of-sample check).
- **migrate** (`/ft-migrate <file>`): back up the original, run `strategy-updater`, fix what it misses (freqtrade-migration), migrate config keys, run the before/after trade equivalence check, then gate and report.
- **backtest** (`/ft-backtest [strategy] [timerange]`): detect env/config/strategy; default timerange is the last 90 days of downloaded data, downloading if none; run backtest; report. If the gate has not passed on the current file in this conversation (see Gate state), the report is labeled "unvalidated" and offers `/ft-validate`.
- **validate** (`/ft-validate [strategy]`): detect, ensure data, gate, report.

### `commands/*.md` (Claude Code only)
Four files: frontmatter `description` and `argument-hint`; body a few lines: "Use the freqtrade-workflow skill, <flow> flow, with: $ARGUMENTS." No freqtrade CLI and no pinned version inside them.

### `agents/*.md` (Claude Code only)
- `freqtrade-runner`: tools Bash, Read, Glob, Grep. Runs one freqtrade command it is given (backtest, lookahead/recursive analysis, download-data, hyperopt), returns exit status, the summary metrics or result table, and the decisive error lines; never edits strategy or config files. The workflow skill says "in Claude Code, delegate long runs to the freqtrade-runner agent if available".
- `strategy-reviewer`: tools Read, Grep, Glob. Audits a strategy against the freqtrade-validation fix catalog (`shift(-1)`, whole-column stats, `iloc` in populate, resample/merge, startup candles, informative merges) and returns `file:line: problem. fix.` lines. Used before the gate in new/migrate flows; does not replace the gate.

### Repo changes
- `.claude-plugin/plugin.json`: add `commands` and `agents` paths if auto-discovery does not pick them up; descriptions say ten skills plus commands/agents. Same in `marketplace.json`, README (skill table, new "Commands and agents (Claude Code)" section), AGENTS.md row.
- `scripts/validate_skills.py`: also check `commands/*.md` (frontmatter with `description`) and `agents/*.md` (frontmatter with `name`, `description`), and flag pinned-version mentions there. Fixtures + cases in `tests/test_validate_skills.sh`.
- CI: `check_cli.py --root agents` alongside the skills run (agents may quote freqtrade commands).

## Calls made without the user (check these)
- Default backtest timerange: last 90 days of downloaded data.
- Hyperopt only offered at the end of `new`, never run by default.
- Command names use the `ft-` prefix.
- Validator extended to `commands/` and `agents/`; CI runs `check_cli` on `agents/`.
- Fallback where subagents don't exist: the skill runs the commands itself.

## Left to the builder
- Exact wording of skill sections and agent prompts.
- Whether Claude Code needs explicit `commands`/`agents` entries in plugin.json (verify against current plugin docs).
- Version bump to 0.3.0 is a separate release step.
- Agent behavior cannot be tested in CI; tests cover structure only. A manual smoke run of each command on `tests/strategies` is part of finishing.
