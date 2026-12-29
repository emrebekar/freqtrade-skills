# Freqtrade Skills

Cross-harness Agent Skills (SKILL.md format) for developing Freqtrade strategies.

If your harness has no native skill support: when a task matches a row below, read the listed `skills/<name>/SKILL.md` in full and follow it, opening files in that skill's `references/` folder when the skill points to them. Do not call a strategy finished, or suggest dry-run or live trading, until the freqtrade-validation gate (lookahead-analysis and recursive-analysis) has passed.

| Skill | Path |
|-------|------|
| freqtrade-setup | skills/freqtrade-setup/SKILL.md - install, user dir, first config, download data |
| freqtrade-config | skills/freqtrade-config/SKILL.md - config keys, secrets, pairlists, protections, pricing, exchanges |
| freqtrade-strategy | skills/freqtrade-strategy/SKILL.md - write IStrategy classes: indicators, signals, ROI/stoploss, informative pairs, shorting |
| freqtrade-callbacks | skills/freqtrade-callbacks/SKILL.md - custom_stoploss, custom_exit, DCA, confirm and order callbacks |
| freqtrade-backtesting | skills/freqtrade-backtesting/SKILL.md - run, read, analyze and plot backtests |
| freqtrade-validation | skills/freqtrade-validation/SKILL.md - safety gate: lookahead-analysis, recursive-analysis, fix catalog |
| freqtrade-hyperopt | skills/freqtrade-hyperopt/SKILL.md - tune parameters, loss functions, overfitting checks |
| freqtrade-freqai | skills/freqtrade-freqai/SKILL.md - machine learning strategies |
| freqtrade-migration | skills/freqtrade-migration/SKILL.md - old (v2) strategies and configs to v3 |
| freqtrade-goal | skills/freqtrade-goal/SKILL.md - one-sentence trading goal to a validated strategy |
| freqtrade-workflow | skills/freqtrade-workflow/SKILL.md - one-command flows: new, migrate, backtest, validate, robust |
- Manual/slow suites (not in run_all.sh): tests/test_freqai_fixtures.sh (about 5 min), tests/test_lookahead_fixtures.sh and tests/test_migration_fixtures.sh.
