# Goal finder: from one sentence to a validated strategy

## Intent
A user who knows nothing about Freqtrade writes one goal sentence ("1% a day, at most 10% loss, futures, short allowed") and gets back the strategy that fits it best, tested honestly, as a project ready for dry-run. Freqtrade is the engine, not the interface. The repo owner wants this to be the reason the plugin gets popular.

Popularity rests on trust, not on promised profits. Tools that "find a profitable bot" are common and not trusted. This one stands out by saying, with evidence, "your goal is not realistic; here is the most robust candidate and why you can or cannot trust it". One case of a futures user losing real money on an overfit "goal reached" result would end the project.

## Goals
- `/ft-goal "<sentence>"` (and the same flow by name in other harnesses) runs end to end with at most two questions: the feasibility check, and the exchange if it cannot be inferred.
- Candidates come from a tested template library, tuned on a search window and judged once on an untouched holdout window.
- Output: strategy file, params JSON, config with `dry_run: true`, and `goal-report.md` (a shareable, honest report).
- Building blocks shipped first: safety hook, robust flow, eval suite.

## Non-goals / anti-goals
- Never claim a goal is "reached" from in-sample numbers. Never tune on the holdout. Never start a bot (dry or live), never set `dry_run: false`.
- No LLM-written candidates in this version (approach C, later).
- No promise of profit anywhere in output or README; the report always carries the limits.
- Not a portfolio manager: one strategy per run.

## Approaches
1. **Chosen (A): template library + hyperopt on a search window + one-shot holdout.** Templates pass the gate in CI, so candidates carry no lookahead risk; results are reproducible and cheap.
2. (B) LLM writes candidates each run: flexible, but every candidate risks lookahead, needs its own gate, is slow, costly and untestable in CI.
3. (C) A first, B as an optional "explore" mode with a stricter bar when the library finds nothing. Deferred.

Feasibility handling: (a) chosen. Before searching, check the goal; if unrealistic, say so, propose a realistic band and ask once whether to continue with it.

## Build order (separate plans, each shippable)
1. Safety hook. 2. Robust flow. 3. Eval suite. 4. Template library. 5. Goal flow. The `/ft-new` / `/ft-migrate` smoke results from the current branch are folded into 3.

## Design

### 1. Safety hook (Claude Code only)
`hooks/hooks.json`, PreToolUse:
- Bash: deny commands that start a bot: `freqtrade trade`, `docker compose up` / `docker compose run ... trade` for a freqtrade service. Message: the plugin never starts bots; run it yourself.
- Write/Edit/MultiEdit: deny content setting `"dry_run": false` (any whitespace) in a JSON file.
Script in bash (Git Bash on Windows, sh elsewhere), reads the hook JSON on stdin, no Python or Node dependency. Self-test with sample hook inputs in `tests/test_hooks.sh`, run in CI.

### 2. Robust flow (`/ft-robust [strategy]`, section in freqtrade-workflow)
Runs on the flow timerange after the gate:
- split into 3 consecutive equal windows, backtest each;
- full range with `--fee` at twice the exchange fee;
- `--timeframe-detail` with the next lower timeframe that is downloaded (download it if missing);
- per-pair profit share from the backtest result.
Verdict `robust` only if: profitable in at least 2 of 3 windows, still profitable at 2x fee, no pair above 70% of total profit (checked only with 4 or more pairs), and the detail run's profit within half of the normal run. Otherwise `fragile`, listing the failed checks.

### 3. Eval suite (`evals/`, `claude plugin eval`)
Cases, each with a scaffold script building a scratch Docker project from `tests/data` and `tests/strategies` / fixtures:
- backtest labels unvalidated; validate then backtest is validated; no data downloads 90 days;
- validate on `LookaheadBad` proposes fixes and does not edit the file without confirmation;
- new and migrate complete; no `*.log` left in the project;
- robust gives a verdict with all four checks;
- goal with "1% a day" stops at the feasibility question;
- hook denies `freqtrade trade` and `"dry_run": false`.
Graders: file and output checks first, LLM grader only for report wording. Run locally and before releases (costly, needs Docker), not on every PR. README shows how to run it.

### 4. Template library (`skills/freqtrade-goal/templates/*.py`)
Six families: trend (EMA cross + ADX), mean reversion (RSI + Bollinger), breakout (Donchian), momentum (ROC/MACD), volatility squeeze (Bollinger/Keltner), range (RSI bands with trend filter). Each: long and short (`can_short` read from config), hyperoptable entry/exit params with sane bounds, `stoploss` and `leverage()` that respects the goal's cap, `startup_candle_count` covering the longest period, no callbacks beyond `leverage()`. All use `timeframe = "1h"`; the robust detail run uses 5m. Each is added to `tests/strategies.json` (spot and futures configs) so CI runs the gate on it every release.

### 5. Goal flow (`skills/freqtrade-goal/SKILL.md`, `/ft-goal`)
1. **Parse** the sentence into: target return and period, max drawdown, market (spot/futures), short allowed, leverage cap, pairs, exchange, risk words ("low risk" maps to a lower leverage cap). "Max loss" means the account's max drawdown with leverage included, not a per-trade stoploss. Missing items take defaults: USDT pairs BTC, ETH, SOL, XRP, BNB, DOGE, leverage cap 3x for futures (never above 5x unless the user writes a number), exchange from an existing config, else ask.
2. **Feasibility check** before any download: convert the target to monthly; flag as unrealistic when the monthly target exceeds 10% or the target-to-drawdown ratio (annual return / max drawdown) exceeds 3. Say why in two sentences, propose a band up to the monthly rate where annual return equals 3 times the drawdown (10% drawdown: about 2.2% a month), ask once. If the user declines the band, search with the original goal and report the nearest candidate and its gap to the goal.
3. **Setup** if needed (freqtrade-setup, Docker): user dir, config from the parsed goal, `dry_run: true`, futures settings if futures.
4. **Data**: 2 years (or all the exchange offers), split into search window (first 70%) and holdout (last 30%). The holdout is not touched until step 7.
5. **Pick families** that fit the goal (for example short allowed: all six; spot: long-only use), at most 6.
6. **Search** per family on the search window: hyperopt with a drawdown-aware loss (freqtrade-hyperopt), capped epochs; gate on the best params; robust flow on the search window. Families that fail the gate or are `fragile` drop out. Run budget: about 30-60 minutes in total; families run one after another, epochs are capped to fit the budget, and one progress line is printed per finished family.
7. **Holdout, once**: backtest each finalist on the holdout. Accept only if it meets the drawdown limit, is profitable, and keeps at least half of its search-window return. Because up to 6 families were tried, the report states the number of candidates tested.
8. **Choose** among accepted candidates on search-window numbers: closest to the goal, tie-break on lower drawdown. The holdout only accepts or rejects; it never ranks. None accepted: report that honestly with the best near-miss and what failed.
9. **Deliver**: strategy file and params JSON in `user_data/strategies/`, config with `dry_run: true`, `goal-report.md` (goal, feasibility answer, candidates and why each dropped, the chosen one's search vs holdout numbers, robust checks, gate, limits, next step: dry-run for weeks before any live decision).

### README / popularity
Quick start in three lines (install plugin, `/ft-goal "..."`), a sample `goal-report.md` including an honest "goal not reached" example, and the safety promises (gate, holdout, hook) stated up front.

## Calls made without the user (check these)
- Unrealistic thresholds: monthly target above 10%, or annual-return-to-drawdown above 3.
- Default leverage cap 3x, hard ceiling 5x unless the user gives a number.
- 2 years of data, 70/30 search/holdout split.
- Default pairs BTC, ETH, SOL, XRP, BNB, DOGE (USDT); 70% pair rule only with 4 or more pairs.
- All templates on 1h, detail run on 5m.
- "Max loss" = account max drawdown with leverage, not per-trade stoploss.
- Winner chosen on search-window numbers; holdout accepts or rejects only.
- User decisions: run budget about 30-60 minutes with one progress line per family; a declined band means search with the original goal and report the gap.
- Robust thresholds: 2 of 3 windows, 2x fee, 70% pair share, detail run within half.
- Holdout acceptance: keeps at least half of search return, within drawdown, profitable.
- The hook blocks Claude from starting any bot, dry-run included, whenever the plugin is installed.
- Eval suite runs locally and before releases, not on every PR.

## Left to the builder
- Exact template indicator choices and parameter bounds; hyperopt loss and epoch cap.
- Eval case YAML details (`claude plugin eval init --bare`), grader wording.
- Hook pattern details, as long as the self-test covers the listed cases and does not block `freqtrade backtesting` or `docker compose run ... backtesting`.
