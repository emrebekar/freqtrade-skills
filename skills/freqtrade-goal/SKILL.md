---
name: freqtrade-goal
description: Use when a user states a trading goal in plain words (for example "1% a day, max 10% loss, futures, can short") and wants Freqtrade to find a strategy for it, even with no Freqtrade experience. Covers turning the sentence into measurable targets, a feasibility check before any work, setup of a dry-run project, two years of data split into a search window and an untouched holdout, six tested strategy templates (trend, mean reversion, breakout, momentum, volatility squeeze, range), hyperopt with a drawdown-aware loss, the validation gate and robust checks per candidate, a one-shot holdout test, choosing a winner honestly, and the goal-report.md it delivers.
license: GPL-3.0
---

# Freqtrade goal finder

Turns one sentence into a validated candidate strategy, or into an honest "not reachable", using Freqtrade as the engine. Pinned Freqtrade release: 2026.11.

Rules (whole flow, on top of the freqtrade-workflow rules):
- Never set `dry_run: false`, never start a bot (`freqtrade trade`, `docker compose up`), never write API keys. The flow ends at a report and a dry-run-ready project; going live is the user's decision.
- Never claim a goal is reached from search-window (in-sample) numbers. Only the holdout run can accept a candidate.
- Never tune on the holdout, never look at holdout results before step 7, never re-run the search after seeing them. One look, then report.
- Never promise profit. Every report says a backtest is not a forecast.
- Ask at most two questions in the whole flow: the feasibility question (step 2) and, only if no config names one, the exchange.

## 1. Parse the goal

Turn the sentence into this table and show it to the user (no question unless something below says "ask"):

| Field | From the sentence | Default |
|-------|-------------------|---------|
| target return | "1% a day", "5% a month", "30% a year" | none: report the best robust candidate instead |
| max drawdown | "max 10% loss", "never lose more than 10%" | 20% |
| market | "futures", "leverage", "short" mean futures | spot |
| short allowed | "short", "both directions" | yes in futures, no in spot |
| leverage cap | a number ("3x") | futures 3x, "low risk" 2x; never above 5x unless the user wrote a number |
| pairs | named coins | BTC, ETH, SOL, XRP, BNB, DOGE against USDT |
| exchange | named exchange | the one in an existing config, else ask |

"Max loss" means the account's max drawdown with leverage included, never a per-trade stoploss.

## 2. Feasibility check (before any download)

Convert the target to a monthly compound rate: daily `(1 + d)^30 - 1`, yearly `(1 + y)^(1/12) - 1`. Flag it as unrealistic when either holds:
- the monthly target is above 10%;
- annual return divided by max drawdown is above 3 (annual = `(1 + monthly)^12 - 1`).

Example: 1% a day is about 35% a month and about 3500% a year; with a 10% drawdown the ratio is about 350. Say in two sentences why such targets come from overfitted backtests and lose money live, propose the realistic band: up to the monthly rate where annual return equals 3 times the drawdown, `(1 + 3 * DD)^(1/12) - 1` (10% drawdown: about 2.2% a month; 20%: about 4.0%), and ask once: "Continue with the band, or with your original goal?" With the original goal the search still runs, and the report shows the nearest candidate and its gap to the goal. With no target, skip this step.

## 3. Project setup

Use an existing Freqtrade project when the directory has one (freqtrade-workflow shared steps 1-2); otherwise set one up with Docker (freqtrade-setup). Write or update the config (freqtrade-config) with:
- `"dry_run": true`, `"dry_run_wallet": 1000`, `"stake_currency": "USDT"`, `"stake_amount": "unlimited"`, `"max_open_trades": 3`, `"timeframe": "1h"`;
- futures: `"trading_mode": "futures"`, `"margin_mode": "isolated"`, pairs as `BTC/USDT:USDT`;
- `"goal_leverage_cap": <cap>`: the templates read it in `leverage()`; spot ignores it;
- a `StaticPairList` with the pairs; empty `key` and `secret`.

## 4. Data and windows

Download two years of 1h candles plus 5m for the detail check (freqtrade-setup; add `--trading-mode futures` for futures):

```bash
freqtrade download-data --pairs BTC/USDT:USDT ETH/USDT:USDT --timeframes 1h 5m --days 740 --trading-mode futures
```

If the exchange has less history, use what it has and say so; under one year, stop and report that the data is too short to judge. Split the covered range in time: the first 70% is the search window, the last 30% the holdout. Write both timeranges down now; the holdout is not used until step 7.

## 5. Families

Copy the templates from this skill's `templates/` folder into the user dir's `strategies/`: GoalTrend, GoalMeanReversion, GoalBreakout, GoalMomentum, GoalSqueeze, GoalRange. All are 1h, long and short (short only in futures), with hyperoptable entry and exit parameters. They pass the validation gate in this repository's CI; edits you make here are your own code and need the gate again. Use all six unless the goal rules one out (for example a user who asks only for trend following).

## 6. Search (search window only)

Per family, one after another, printing one progress line when each finishes (`3/6 GoalBreakout: robust, 2.1%/month, DD 8%`). Budget about 30-60 minutes in total: lower the epochs if a family takes much longer than its share. Stay with the run: execute each command and wait for it before the next step. Never detach the search into a background job and end your turn; a session that ends leaves containers running and loses the results.

1. Hyperopt with a drawdown-aware loss (freqtrade-hyperopt):

```bash
freqtrade hyperopt --strategy GoalTrend --hyperopt-loss CalmarHyperOptLoss --spaces buy sell -e 100 --timerange 20250101-20260520 --min-trades 30 --random-state 42
```

The best parameters land in `GoalTrend.json` next to the strategy (freqtrade-hyperopt explains precedence).
2. Gate on the best parameters over the last 90 days of the search window (freqtrade-validation; at most 3 fix rounds as in freqtrade-workflow). The template copies count as code this flow wrote: fix them yourself without asking, then re-run this family's hyperopt once on the fixed code. If the gate needs a wider timerange, widen it backwards only, never into the holdout. A family that still fails drops out.
3. Backtest the whole search window with `--timeframe-detail 5m` (the holdout run uses it too, so both are filled the same way) and note monthly return, max drawdown, trades and the per-pair table. Monthly return is compound: `(1 + total profit)^(30 / days in the window) - 1`, with total profit as a fraction (12% over 300 days: about 1.1% a month).
4. Robust flow on the search window (freqtrade-workflow, flow robust). `fragile` drops the family.
5. Drop the family if its search-window drawdown is above the limit.

## 7. Holdout, once

Backtest each remaining finalist on the holdout with the same config and parameters, no changes in between:

```bash
freqtrade backtesting --strategy GoalTrend --timerange 20260520-20261210 --timeframe-detail 5m
```

Accept a finalist only if on the holdout it is profitable, its max drawdown is within the limit, and its monthly return (same formula as step 6) is at least half of its search-window monthly return. Rejected ones stay rejected.

## 8. Choose

Among accepted finalists, rank on search-window numbers (the holdout only accepts or rejects; ranking on it would tune on it): closest monthly return to the target (or highest, with no target), then lower drawdown. None accepted: no winner. Say so plainly, and name the best near-miss with the check it failed.

## 9. Deliver

Keep the chosen strategy and its params JSON in `strategies/`; delete the other template copies and their JSON files this flow created. Leave the config with `dry_run: true`. Write `goal-report.md` in the project root:
- the goal as written, the parsed table, and the feasibility answer;
- the number of candidates tested (six families, each with many hyperopt epochs) and why that number matters: the more tried, the likelier a lucky one;
- every family: dropped at which step and why, or its numbers;
- the winner (or none): search vs holdout monthly return, drawdown, trades, robust checks, gate status;
- the gap to the goal, if any;
- limits: backtest assumptions (freqtrade-backtesting), no slippage model, past data;
- next step: run it in dry-run for several weeks and compare with the holdout before any live decision. Show the command for the user to run; do not run it.

## Related skills

freqtrade-workflow (shared steps, gate, robust flow), freqtrade-setup, freqtrade-config, freqtrade-hyperopt, freqtrade-validation, freqtrade-backtesting, freqtrade-strategy.

Built from Freqtrade docs 2026.11 (5defb92b6064de80c19c197f7d7668015118f4ba). Source: https://github.com/freqtrade/freqtrade/tree/2026.11/docs
