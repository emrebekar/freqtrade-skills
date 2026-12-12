# Robust Flow Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `/ft-robust [strategy]` and a `robust` flow in freqtrade-workflow that stress-test a gated strategy and give a `robust` / `fragile` verdict.

**Architecture:** Prose flow in `skills/freqtrade-workflow/SKILL.md` (cross-harness), thin command `commands/ft-robust.md`. Four backtests on the flow timerange: three equal windows, 2x fee, timeframe-detail; pair share read from the per-pair table. No new script: the verdict is four comparisons the agent reads off backtest tables.

**Tech Stack:** Markdown skills, freqtrade backtesting.

**Spec:** `docs/superpowers/specs/2026-12-12-goal-finder-design.md` (section "2. Robust flow")

## Global Constraints

- Verdict `robust` only if: profitable in at least 2 of 3 windows; still profitable at 2x fee; no pair above 70% of total profit (only with 4 or more pairs); detail run's profit within half of the normal run. Otherwise `fragile`, listing failed checks.
- Runs after the gate on the flow timerange; gate not passed means it runs but the report is labeled `unvalidated`.
- Fee: read `Using fee X%` from the normal run's log; 2x run uses `--fee` = 2·X/100.
- Detail timeframe: next lower downloaded timeframe below the strategy timeframe (1h→5m preferred, 5m→1m); download if missing.
- SKILL.md stays ≤300 lines; validator, check_cli, AGENTS.md row and README table updated.

## Review Focus

1. Strategy timeframe 1m: no lower timeframe exists; the detail check is `skipped`, not failed.
2. "Within half" compares the detail run's total profit to the normal run's: |detail − normal| ≤ |normal| / 2.
3. Fewer than 4 pairs: the pair-share check reads `n/a`, not pass or fail.
4. A window with zero trades counts as not profitable.
5. freqtrade-runner must return the `Using fee` line, or the 2x fee cannot be computed.

---

### Task 1: Robust flow, command, docs

**Files:**
- Modify: `skills/freqtrade-workflow/SKILL.md` (description, intro, new `## Flow: robust`, `new` flow step 7 offers robust before hyperopt)
- Create: `commands/ft-robust.md`
- Modify: `agents/freqtrade-runner.md` (return the `Using fee` line)
- Modify: `AGENTS.md` (workflow row), `README.md` (command table row)

- [x] **Step 1:** Validator RED: `commands/ft-robust.md` without `description` — Expected: `commands/ft-robust.md: description missing`, rc 1.
- [x] **Step 2:** Command frontmatter and flow text; run validator, check_cli (skills and agents), `tests/test_validate_skills.sh` — Expected: all rc 0.
- [x] **Step 3:** Smoke in the scratch Docker project: `claude -p "/freqtrade-skills:ft-robust"` — Expected: four backtests (3 windows, `--fee` 2x the logged fee, `--timeframe-detail`), a table with each check's result, verdict line, gate status; no stray files in the project.
- [x] **Step 4:** Commit `feat: add robust flow and /ft-robust`.
