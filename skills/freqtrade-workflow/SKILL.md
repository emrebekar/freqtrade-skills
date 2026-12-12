---
name: freqtrade-workflow
description: Use when you want to run a whole Freqtrade flow in one go instead of step by step - new (idea to validated, backtested strategy), migrate (old v2 strategy to v3 with a same-trades check), backtest (quick backtest that finds config, strategy, timeframe and data by itself), validate (lookahead and recursive gate with fix rounds) or robust (stress test: three windows, double fee, timeframe-detail, pair share, robust or fragile verdict). Covers environment, config, strategy and data detection, the validation gate with a fix-round limit, gate state, the end report, and delegation to the freqtrade-runner and strategy-reviewer agents where the harness has them.
license: GPL-3.0
---

# Freqtrade workflow (one-command flows)

This skill chains the other freqtrade skills into five flows: `new`, `migrate`, `backtest`, `validate`, `robust`. It holds the order of steps and the stop rules; the commands, options and fixes live in the skills it names. Pinned Freqtrade release: 2026.11.

Rules (every flow):
- A flow ends at a report. Never set `dry_run: false`, never start `freqtrade trade`, never write API keys or secrets into any file. Live trading is the user's separate, explicit decision (freqtrade-config).
- The gate is `lookahead-analysis` plus `recursive-analysis` as freqtrade-validation runs and reads them. Backtest and hyperopt numbers do not count until the gate has passed on the same strategy file. A pass is not proof: say so in every report.
- Fix the cause, never the check (freqtrade-validation): do not shorten the timerange, lower thresholds or remove signals to make the gate pass.
- Ask once, never guess silently: when more than one config, strategy, exchange or user dir fits, list them and ask.
- Report what happened, including failed steps and their decisive error line.
- Leave the user's project as you found it apart from the files a flow is meant to change: redirect long command output to a temporary directory outside the project (for example `mktemp -d`) and delete it at the end.

## Shared steps

**1. Environment.** Docker if the project has a `docker-compose.yml` using the freqtrade image, else native if `freqtrade` is on PATH (activate `.venv` first if present). In Docker every command below is prefixed `docker compose run --rm` (freqtrade-setup). User dir: `user_data/` unless the user names another. Neither found: stop and route to freqtrade-setup.

**2. Config.** The `--config` the user gave, else list every `config*.json` in the project root and in the user dir. Exactly one: use it. Several or none: ask. Pass this config and the user dir (`--config <file> --userdir <dir>`) to every freqtrade command in the flow; the examples below leave them out for brevity. Read `exchange.name`, `trading_mode`, `stake_currency`, `pair_whitelist` (or the pairlist; a dynamic pairlist cannot be backtested as-is, see freqtrade-config) and `timeframe` if set.

**3. Strategy.** The name or file the user gave, else:

```bash
freqtrade list-strategies --userdir user_data
```

One strategy: use it. Several: ask. From the file read `timeframe`, `startup_candle_count`, informative timeframes, `can_short`, and whether it is FreqAI (then the freqtrade-freqai rules apply on top of this skill).

**4. Data.** Check what is downloaded:

```bash
freqtrade list-data --userdir user_data --show-timerange
```

Every pair needs the strategy timeframe, every informative timeframe and any `--timeframe-detail`, covering the timerange plus `startup_candle_count` candles before it. Download what is missing with `download-data` (freqtrade-setup), with `--trading-mode futures` for futures configs. No data at all: download the last 90 days plus the startup candles first (`--days`, freqtrade-setup; the default is only 30 days), then pick the timerange.

**5. Timerange.** The one the user gave, else the last 90 days of the downloaded data (after the startup candles). Use the same timerange for every gate run and backtest in one flow, so their results compare. If the gate has to widen it (step 6), the widened timerange becomes the flow's timerange and any backtest already reported is run again on it.

**6. Gate.** Run both checks on the chosen timerange (commands and how to read them: freqtrade-validation):

```bash
freqtrade lookahead-analysis --strategy MyStrategy --timerange 20260801-20261001
freqtrade recursive-analysis --strategy MyStrategy --timerange 20260801-20261001 -p BTC/USDT
```

If `recursive-analysis` stops because a default startup value exceeds the exchange's candle limit (OKX 5m: 1499), re-run with `--startup-candle` values up to that limit (freqtrade-validation). "Too few trades" is no verdict: widen the timerange and re-run, never call it a pass. On a failure, take fixes from the freqtrade-validation fix catalog, entries first, then exits, then indicators, and re-run both checks after every change. At most 3 fix rounds; still failing after round 3, stop and report what is left with its evidence. Who edits:
- Code this flow wrote (`new`): apply the fixes yourself.
- The user's own code (`validate`, `migrate`): show each proposed fix with its evidence, apply it only after the user confirms, and copy the file to `<name>.py.bak` before the first edit, unless the flow already made that backup (`migrate` keeps its step-1 backup of the original and never overwrites it).

**7. Gate state.** Kept in the conversation only; never write marker files into the user's project. The gate counts as passed for a later step when it passed in this conversation on the same strategy file and the file has not been edited since. Otherwise the gate status is `unvalidated`. A new session always starts `unvalidated`.

**8. Report.** One short table and a few lines:
- strategy, file, config, timerange, timeframe, pairs;
- trades, total profit %, max drawdown, win rate, profit factor, Sharpe, Sortino, Calmar (as the backtest summary shows them; freqtrade-backtesting explains each);
- gate status: `passed`, `failed` (with what is left) or `unvalidated`;
- the caveats: a gate pass is not proof, and the backtest assumptions in freqtrade-backtesting limit how far the numbers can be trusted;
- next step (fix, validate, hyperopt, or dry-run only after a pass and only as a suggestion with `dry_run: true`).

## Delegation

In Claude Code, if the `freqtrade-runner` agent is available, give it each long command (download-data, backtesting, lookahead-analysis, recursive-analysis, hyperopt) in its final form, Docker prefix included; it returns the status, the summary table and the error lines. If the `strategy-reviewer` agent is available, run it on the strategy file before the first gate run in `new` and `migrate`, and use its findings as fix candidates. In other harnesses, or when these agents are missing, run the commands and the review yourself. A reviewer finding never replaces the gate.

## Flow: new

Input: a strategy idea.
1. Turn the idea into rules and confirm them with the user in a few lines: entry and exit conditions, timeframe, pairs, long and/or short, stoploss and ROI. Ask only what the idea leaves open.
2. Shared steps 1-2.
3. Write the strategy (freqtrade-strategy; callbacks only if the rules need them, freqtrade-callbacks). Set `startup_candle_count` to cover the longest indicator.
4. Shared steps 4-5, then a plain backtest to confirm it loads and trades:

```bash
freqtrade backtesting --strategy MyStrategy --timerange 20260801-20261001 --export trades
```

No trades: fix the conditions before the gate, which needs trades.
5. Gate (shared step 6, auto-fix, at most 3 rounds). If the code changed, backtest again.
6. Report (shared step 8).
7. Offer the `robust` flow, then hyperopt; start neither without the user. Hyperopt is slow and overfits easily. If the user agrees, follow freqtrade-hyperopt including its out-of-sample check, then re-run the gate on the final parameters.

## Flow: migrate

Input: a strategy file written for interface v2 or older.
1. Shared steps 1-2. Copy the file to `<name>.py.bak` and the config to `<config>.bak`. When migrating config keys, never print, move or rewrite `key`, `secret`, `password` or other secret values.
2. Follow the freqtrade-migration workflow: baseline backtest of the original with `--export trades` on a fixed timerange (shared steps 4-5 first), optional `strategy-updater` pass, manual fixes for what it misses, config key migration.
3. Backtest the migrated strategy on the same timerange and config and compare trades as freqtrade-migration says. Different trades: find the cause before going on.
4. Gate (shared step 6, user confirms fixes).
5. Report: shared step 8 plus the equivalence result (same trades, or the differences and why).

## Flow: backtest

Input: optional strategy and timerange.
1. Shared steps 1-5.
2. Run the backtest (freqtrade-backtesting for options such as `--timeframe-detail` and `--breakdown`).
3. Report (shared step 8). If the gate status is `unvalidated` or `failed`, label the numbers unvalidated at the top of the report and offer the `validate` flow.

## Flow: validate

Input: optional strategy.
1. Shared steps 1-5.
2. Gate (shared step 6, user confirms fixes).
3. Report: gate status, the two result tables in short, fixes made and the `.bak` path if any, and the caveats.

## Flow: robust

Input: optional strategy. Checks whether a result survives small changes to the test; it does not tune anything.
1. Shared steps 1-5. If the gate has not passed in this conversation (shared step 7), run it first (shared step 6, user confirms fixes); if the user declines, go on and label every number `unvalidated`.
2. Normal run on the flow timerange with `--export trades`. Note its total profit, the per-pair totals and the fee line the log prints (`Using fee 0.1500% ...`).
3. Windows: split the flow timerange into 3 consecutive equal parts and backtest each (`--timerange 20260801-20260821` and so on).
4. Double fee: the normal run again with `--fee` set to twice the logged fee as a fraction (0.1500% logged: `--fee 0.003`).
5. Detail: the normal run again with `--timeframe-detail` set to the next lower timeframe (1h: 5m; 15m or 5m: 1m), downloading it first if missing (shared step 4). A 1m strategy has no lower timeframe: mark this check `skipped`.
6. Verdict. `robust` only when every check that ran passes; otherwise `fragile`, naming the failed checks:

| Check | Pass when |
|-------|-----------|
| windows | total profit above 0 in at least 2 of the 3 windows (a window with no trades is not profitable) |
| double fee | total profit still above 0 |
| pair share | no pair holds more than 70% of the total profit; with fewer than 4 pairs the check is `n/a` |
| detail | abs(detail profit - normal profit) is at most half of abs(normal profit) |

7. Report: shared step 8 for the normal run, then the four checks with their numbers and pass, fail, `n/a` or `skipped`, the verdict, and the caveat that `robust` means the result held under these changes, not that it will hold live.

## Related skills

freqtrade-setup (install, data), freqtrade-config (config, pairlists), freqtrade-strategy, freqtrade-callbacks, freqtrade-backtesting, freqtrade-validation (the gate and its fixes), freqtrade-hyperopt, freqtrade-freqai, freqtrade-migration.

Built from Freqtrade docs 2026.11 (5defb92b6064de80c19c197f7d7668015118f4ba). Source: https://github.com/freqtrade/freqtrade/tree/2026.11/docs
