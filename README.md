# Freqtrade Skills

[![test](https://github.com/emrebekar/freqtrade-skills/actions/workflows/test.yml/badge.svg)](https://github.com/emrebekar/freqtrade-skills/actions/workflows/test.yml)
[![Freqtrade 2026.12](https://img.shields.io/badge/freqtrade-2026.12-blue)](https://github.com/freqtrade/freqtrade/releases/tag/2026.12)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-green)](LICENSE)

**Describe your trading goal in one sentence, get a validated Freqtrade strategy, or an honest "not reachable".**

```
/ft-goal "2% a month, max 15% drawdown, futures, can short"
```

The goal finder checks the goal is realistic, sets up a dry-run project, downloads two years of data, tunes six tested strategy templates on the first 70%, runs the lookahead/recursive gate and robustness checks on each, and judges the finalists once on the last 30% they never saw. It never starts a bot or turns dry-run off. Not affiliated with the Freqtrade project.

Works in Claude Code, Google Antigravity, OpenAI Codex CLI, GitHub Copilot CLI, Gemini CLI, OpenCode and Cursor. Quick install for Claude Code:

```text
/plugin marketplace add emrebekar/freqtrade-skills
/plugin install freqtrade-skills@freqtrade-skills
```

Every other agent: see [Install](#install).

### Example: a real run

Excerpt from the `goal-report.md` of an unedited headless run of the goal above (OKX futures, six USDT pairs, data to 2026-12-12):

> **Result: no strategy reached the goal.** None of the six families passed the search-window checks, so no candidate reached the holdout test. The holdout data was never used.

| Strategy type | Monthly return (search data) | Max drawdown | Holds up under stress tests? | Why it dropped |
|---|---|---|---|---|
| GoalTrend | 1.22% | 16.75% | yes | drawdown just over 15% |
| GoalMomentum | 5.58% | 45.3% | yes | drawdown 3× the limit |
| GoalSqueeze | 1.07% | 54.3% | no | lost money at double fees; one pair made all the profit |
| GoalBreakout | 0.47% | 71.6% | no | profitable in only 1 of 3 periods |
| GoalMeanReversion | lost 62% overall | 68.6% | no | lost money in every period |
| GoalRange | 0.11% (30 trades) | 4.8% | no | profitable in only 1 of 3 periods |

That is the point: about 600 parameter sets were tried, and the report says so instead of showing the best-looking one. A backtest is not a forecast.

### Why trust the numbers

- **Gate before numbers.** No result counts until `freqtrade lookahead-analysis` and `freqtrade recursive-analysis` pass.
- **One look at unseen data.** Parameters are tuned on the first 70% of the data; finalists are tested once on the last 30%, never re-tuned after that look.
- **Cannot trade.** A hook blocks starting a bot and setting `dry_run` to false. CI runs every template against the pinned Freqtrade Docker image on spot and futures.

Agent Skills (the open `SKILL.md` format) that help an AI coding agent develop [Freqtrade](https://www.freqtrade.io) strategies: set up and configure a bot, write strategies and callbacks, backtest, tune with hyperopt, use FreqAI, migrate old strategies, and check for lookahead bias and recursive-indicator bugs before anything runs on a live account. The skills work in any harness that supports Agent Skills; for the rest, `AGENTS.md` indexes them.

## Skills

| Skill | Use it when you want to |
|-------|-------------------------|
| `freqtrade-setup` | install Freqtrade (Docker or native), create the user dir and config, generate a strategy, download and list data |
| `freqtrade-config` | edit `config.json`: keys, secrets, pairlists, protections, pricing, exchange notes |
| `freqtrade-strategy` | write an `IStrategy` class: indicators, signals, ROI/stoploss, informative pairs, shorting and leverage |
| `freqtrade-callbacks` | add callbacks: `custom_stoploss`, `custom_exit`, `adjust_trade_position`, order and entry/exit confirmation hooks |
| `freqtrade-backtesting` | run and read backtests, use `--timeframe-detail`, `--breakdown`, exports and plots |
| `freqtrade-validation` | run `lookahead-analysis` and `recursive-analysis`, interpret results, fix the common causes |
| `freqtrade-hyperopt` | tune parameters, pick spaces and loss functions, avoid overfitting |
| `freqtrade-freqai` | build FreqAI machine-learning strategies and avoid training leakage |
| `freqtrade-migration` | move old (interface v2) strategies and configs to v3 |
| `freqtrade-workflow` | run a whole flow in one go: new strategy, migrate, quick backtest, validate or robust, with the gate built in |
| `freqtrade-goal` | state a goal in plain words and let the agent find, validate and holdout-test a strategy for it |

## Commands and agents

The `freqtrade-workflow` skill runs whole flows; these commands start them (which agents have them: [Install](#install)):

| Command | What it does |
|---------|--------------|
| `/ft-goal "<goal>"` | turns a one-sentence goal into a dry-run-ready strategy and `goal-report.md`, after a feasibility check, hyperopt on a search window, the gate, robust checks and one holdout test; reports honestly when nothing qualifies |
| `/ft-new <idea>` | writes a strategy from your idea, downloads data, backtests, runs the validation gate (fixing its own code, at most 3 rounds), reports, then offers hyperopt |
| `/ft-migrate <file>` | migrates a v2 strategy to v3, checks it makes the same trades, runs the gate, reports |
| `/ft-backtest [strategy] [timerange]` | finds config, strategy, timeframe and data by itself (default: last 90 days of downloaded data), backtests, reports; numbers are labeled unvalidated until the gate passes in the same conversation |
| `/ft-robust [strategy]` | stress-tests a strategy on three time windows, at double fee, with `--timeframe-detail` and by pair share, and gives a `robust` or `fragile` verdict |
| `/ft-validate [strategy]` | runs `lookahead-analysis` and `recursive-analysis`, proposes fixes and applies them only after you confirm (keeping a `.bak` copy) |

Two agents support them: `freqtrade-runner` runs long freqtrade commands and returns only the summary, so the conversation stays small; `strategy-reviewer` reads a strategy for lookahead patterns before the gate runs. No flow sets `dry_run: false` or starts a bot. In other agents, ask for the flow by name ("use freqtrade-workflow, backtest flow") and the skill does the same without the shortcuts.

A safety hook backs that promise wherever the plugin is installed (see the table under [Install](#install)): it blocks `freqtrade trade` (dry-run included), `docker compose up`, `docker compose run ... trade`, and any write or command that sets `"dry_run": false`. Backtests, analysis and data commands are not affected. Start a bot yourself when you decide to. It matches command text, so a script file that starts the bot is not detected.

The hook needs `bash` on the PATH (on Windows: Git for Windows). Without it, some agents let commands through unchecked (Antigravity, Gemini CLI) and others refuse them (OpenCode, Copilot CLI).

## Install

Install the plugin where your agent supports it: a copy of the skill folders has no hook, only the written rules.

| Agent | Install | Skills | `/ft-*` | Agents | Safety hook |
|---|---|---|---|---|---|
| Claude Code | `/plugin marketplace add emrebekar/freqtrade-skills`, then `/plugin install freqtrade-skills@freqtrade-skills` | yes | yes | yes | yes |
| Google Antigravity | `agy plugin install https://github.com/emrebekar/freqtrade-skills` | yes | yes | yes | yes |
| OpenAI Codex CLI | `codex plugin marketplace add emrebekar/freqtrade-skills`, then `codex plugin add freqtrade-skills@freqtrade-skills` | yes | no | no | after you trust it in `/hooks` |
| GitHub Copilot CLI | `copilot plugin marketplace add emrebekar/freqtrade-skills`, then `copilot plugin install freqtrade-skills@freqtrade-skills` | yes | yes | yes | yes |
| Gemini CLI | `gemini extensions install https://github.com/emrebekar/freqtrade-skills` | yes | yes | no | yes |
| OpenCode (1.x) | add `"plugin": ["freqtrade-skills@git+https://github.com/emrebekar/freqtrade-skills.git"]` to `opencode.json` | yes | yes | no | yes |
| Cursor | plugin manifest included but not tested; or the skills route below | yes | untested | untested | untested |
| Any other agent | `npx skills add emrebekar/freqtrade-skills` (needs Node.js; `-g` for global, `-a <agent>` to pick the agent) | yes | no | no | no |

Codex skips a plugin's hook until you review and trust it: run `/hooks` after installing and after an update that changes the hook. Gemini CLI prints warnings about the two agents and the `PreToolUse` event when it loads the extension; they are meant for other agents and can be ignored.

Without the commands, ask for the flow by name: "use freqtrade-workflow, backtest flow".

**By hand:** copy `skills/*` into `~/.agents/skills/` (all projects) or `<repo>/.agents/skills/` (one repository); Claude Code reads `.claude/skills/` instead.

**No native skill support:** point your agent at `AGENTS.md`.

## How the skills keep you safe

Every development skill carries a validation gate. An agent using these skills will not call a strategy finished, and will not suggest a dry-run or live run, until `freqtrade lookahead-analysis` and `freqtrade recursive-analysis` both pass. The one documented exception is FreqAI: `set_freqai_targets()` legitimately looks ahead and is reported as a false positive, so only the other columns count. `freqtrade-validation` explains each result and how to fix the usual causes (`shift(-1)`, whole-column statistics, `iloc`, resampling, merges, startup candles).

## Tested against

- Freqtrade `2026.12`
- Freqtrade docs commit: `docs_commit` in `freqtrade-version.json`
- Docker images `freqtradeorg/freqtrade:2026.12` and `freqtradeorg/freqtrade:2026.12_freqai`

## Running the tests

Needs Docker only; no host Python. Scripts run inside the pinned image.

Test data is OKX (spot and perpetual futures, 2026-07-01 to 2026-10-01, 5m and 1h) because GitHub-hosted runners are geo-blocked by Binance (HTTP 451) and freqtrade loads markets from the exchange even for backtests.

```bash
bash tests/run_all.sh                 # every strategy in tests/strategies.json: backtest + lookahead + recursive
bash tests/run_checks.sh SampleSmoke  # one strategy
bash tests/run_hyperopt.sh HyperoptExample
bash tests/test_validate_skills.sh && bash tests/test_bump_version.sh && bash tests/test_check_cli.sh && bash tests/test_docs_diff.sh
scripts/dpy.sh scripts/validate_skills.py && scripts/dpy.sh scripts/check_cli.py
```

Slow manual suites (also available as the `slow` job via `workflow_dispatch` in CI): `tests/test_lookahead_fixtures.sh`, `tests/test_migration_fixtures.sh`, `tests/test_freqai_fixtures.sh`. CI is `.github/workflows/test.yml`.

### Agent evals

`evals/` holds `claude plugin eval` cases that run the plugin end to end with a real Claude session and score what it does: the goal feasibility stop, the safety hook, the unvalidated label on a quick backtest, and a gate run that must not edit the user's file unasked. They cost model usage, so they run locally before a release, not on every PR.

```bash
claude plugin eval . --tag cheap --allow-tools Write Skill Read Glob Grep            # no shell, runs anywhere
claude plugin eval . --tag shell --scaffold --allow-tools Bash Write Edit Skill Read Glob Grep Agent    # Linux/macOS with the sandbox, Docker and the pinned image pulled
```

Cases tagged `shell` or `docker` need Bash, which `claude plugin eval` only grants inside its sandbox (Linux or macOS); on Windows run them from WSL or a Linux machine.

## Refreshing for a new Freqtrade release

`.github/workflows/release-watch.yml` runs weekly (and on demand). When Freqtrade publishes a newer stable release than `freqtrade-version.json`, it tests the skills against the new image (`FT_IMAGE` for `scripts/dpy.sh`, `FT_TAG` for `tests/run_all.sh`), runs `scripts/docs_diff.py` and opens an issue titled `Freqtrade <tag> released: refresh skills`. The issue lists changed doc sections mapped to the reference files whose `Source:` lines cite them, plus dangling anchors. The rewrite itself is always a reviewed PR; nothing is committed automatically. Locally: `scripts/dpy.sh` cannot clone (the image has no git), so run `python3 scripts/docs_diff.py --old 2026.9 --new 2026.12` on a host with Python and git, or pass `--old-dir/--new-dir`. Self-test: `bash tests/test_docs_diff.sh`. The version is set only in `freqtrade-version.json`: skills state it once (`Pinned Freqtrade release: <tag>.`) and say "the pinned release" elsewhere. `scripts/bump_version.py NEW_TAG` rewrites image tags, pinned lines, footers and the pin files (workflows, `scripts/dpy.sh`, tests, README) and writes nothing if a hand-written version is left. `scripts/validate_skills.py` fails on a stale or floating image tag (`latest`, `develop`, `stable`, untagged) and on a hand-written version in skill prose. Self-test: `bash tests/test_bump_version.sh`.

## Contributing

Issues and pull requests are welcome. Keep `SKILL.md` frontmatter to `name`, `description` and `license`, no harness-specific syntax, and run the validation and test commands above before opening a PR.

## Disclaimer

Not financial advice. Always dry-run before live trading.

Example strategies are teaching examples and lose money on the test data.

## License and attribution

GPL-3.0, see `LICENSE`. The skills are derived from the [freqtrade/freqtrade](https://github.com/freqtrade/freqtrade) documentation (GPL-3.0); each skill ends with the docs version it was built from.

Design: [docs/superpowers/specs/2026-11-21-freqtrade-skills-design.md](docs/superpowers/specs/2026-11-21-freqtrade-skills-design.md)
