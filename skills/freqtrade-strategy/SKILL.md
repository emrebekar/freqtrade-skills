---
name: freqtrade-strategy
description: Use when you need to write, edit or debug a Freqtrade strategy class (IStrategy) in Python - populate_indicators, populate_entry_trend, populate_exit_trend, enter_long/enter_short/exit_long/exit_short, enter_tag/exit_tag, minimal_roi, stoploss, timeframe, startup_candle_count, informative pairs (@informative, merge_informative_pair), DataProvider, can_short, leverage, colliding signals, futures shorting, Trade object, common lookahead mistakes.
license: GPL-3.0
---

# Freqtrade strategy development

How to write a correct Freqtrade strategy. Pinned Freqtrade release: 2026.11. Strategy interface version 3. Every example class here was run through backtesting, `lookahead-analysis` and `recursive-analysis` on test data ([tests/strategies/](https://github.com/emrebekar/freqtrade-skills/tree/main/tests/strategies/)). They are teaching examples, not profitable strategies; never present them as such.
Sample outputs here and in the references come from older Binance data; expect different numbers.

Rules:
- Do not call a strategy finished, and do not suggest dry-run or live trading, until `lookahead-analysis` and `recursive-analysis` pass (commands, limits and allowed false positives: freqtrade-validation). Keep `dry_run: true`; live trading is the user's separate, explicit decision.
- Look names up in the references; do not invent attributes, columns or callback signatures. If unsure, run `freqtrade list-strategies` and the commands below to find out.
- Futures and shorting need `trading_mode` and `margin_mode` in the config and `can_short = True` in the strategy. Leverage can liquidate the position: warn the user.
- Read the user's existing strategy before editing; change only what was asked.

## Workflow

1. Anatomy: generate or open the file, confirm class name, `INTERFACE_VERSION = 3`, `timeframe`, and that it is in the strategy folder. See references/anatomy.md.
2. Indicators: add only the columns the signals use in `populate_indicators`. Use vectorized pandas, ta-lib (`talib.abstract`), `qtpylib` or pandas-ta. Set `startup_candle_count`. See references/anatomy.md.
3. Entry and exit signals: set `enter_long` / `exit_long` to `1` with `enter_tag` / `exit_tag`, add `volume > 0`, make sure signals cannot collide. See references/signals.md.
4. ROI, stoploss and timeframe: `minimal_roi`, `stoploss` (negative ratio), optional trailing. See references/signals.md and references/stoploss.md.
5. Higher timeframes or other pairs: `@informative` or `merge_informative_pair`. Use DataProvider only with run-mode guards for live-only data. See references/informative-pairs.md and references/dataprovider.md.
6. Shorting and leverage (futures): `can_short`, `enter_short` / `exit_short`, `leverage()` callback. See references/leverage-shorting.md.
7. Check the code against references/common-mistakes.md (collisions, live-only data, columns) and the freqtrade-validation fix catalog (lookahead, startup candles).
8. Advanced exits and stoploss that need trade data (`custom_exit`, `custom_stoploss`, `custom_roi`, position adjustment, confirm callbacks): hand off to freqtrade-callbacks. Trade and Order attributes: references/trade-object.md. Backtest and read results: freqtrade-backtesting. Lookahead and recursive checks and hyperopt gating: freqtrade-validation.
9. The strategy loads and backtests without errors and with trades; then run the freqtrade-validation gate.

## Minimal strategy (tested)

Class IndicatorsExample from [tests/strategies/IndicatorsExample.py](https://github.com/emrebekar/freqtrade-skills/tree/main/tests/strategies/IndicatorsExample.py): RSI, EMAs and Bollinger Bands, two tagged entries, one tagged exit, ROI, stoploss, startup candles. Full code and explanation: references/anatomy.md and references/signals.md.

<!-- tested: tests/strategies/IndicatorsExample.py lines 9-19 -->
```python
class IndicatorsExample(IStrategy):
    INTERFACE_VERSION = 3

    timeframe = "5m"
    can_short = False

    minimal_roi = {"60": 0.01, "30": 0.02, "0": 0.04}
    stoploss = -0.10

    # EMA is recursive: 200 candles is chosen via recursive-analysis for EMA50.
    startup_candle_count: int = 200
```

The exit signal: a column set to `1` (with a tag) for rows where the condition holds:

<!-- tested: tests/strategies/IndicatorsExample.py lines 53-61 -->
```python
    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe.loc[
            (
                (dataframe["rsi"] > 70)
                & (dataframe["volume"] > 0)
            ),
            ["exit_long", "exit_tag"],
        ] = (1, "rsi_high")
        return dataframe
```

## Key rules

- The dataframe holds one pair; the last row is the latest closed candle. Never reorder rows or change `open`, `high`, `low`, `close`, `volume`. Always `return dataframe`.
- Signals fire at candle close; the trade opens on the next candle. Vectorize: no row loops, no `iloc` in `populate_*`, use `shift(1)` (never `shift(-1)`) and `rolling()` (never a bare `.mean()`).
- `enter_long` must exist even for a short-only strategy. Exits of one side must not overlap entries of the other (colliding signals are silently ignored).
- `startup_candle_count`: set it from `recursive-analysis`, not by guess. Generated templates can default too low.
- Informative timeframes must be at least the strategy timeframe; merge only through `@informative` or `merge_informative_pair`, never a plain `merge`. `@informative` method names must be unique.
- `orderbook()`, `ticker()`, `funding_rate()` and trade-history calls return live values; do not use them for signals without a run-mode guard, and expect backtests to differ.
- Config values (`stoploss`, `minimal_roi`, `timeframe`, ...) override strategy values.
- Always set a stoploss. Stoploss is leverage-adjusted (at 10x, -0.10 triggers on a 1% move). Compare `trade.liquidation_price` with the stop price rather than assuming the stop fires before liquidation.

## Commands

Check that the strategy loads, then test (add `--config`, `--timerange`, `--strategy-path` as needed; pass global flags after the subcommand):

```bash
freqtrade list-strategies --strategy-path user_data/strategies
freqtrade backtesting --strategy MyStrategy --timerange 20260801-20261001
freqtrade lookahead-analysis --strategy MyStrategy --timerange 20260801-20261001
freqtrade recursive-analysis --strategy MyStrategy --timerange 20260801-20261001
```

Built from Freqtrade docs 2026.11 (5defb92b6064de80c19c197f7d7668015118f4ba). Source: https://github.com/freqtrade/freqtrade/tree/2026.11/docs
