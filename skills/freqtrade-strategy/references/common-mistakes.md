Source: docs/strategy-customization.md#common-mistakes-when-developing-strategies
Source: docs/strategy-customization.md#colliding-signals
Source: docs/strategy-customization.md#dataframe

# Common mistakes

Lookahead patterns (negative shift, whole-column statistics, `iloc`, resample, plain merge, MACD signal period 1), too few startup candles and pairlist-dependent logic, each with WRONG and RIGHT code: freqtrade-validation references/fix-catalog.md. This file holds the other mistakes.

Each entry below shows a WRONG snippet (illustration only, never run by the tests) and a RIGHT snippet. RIGHT snippets marked "tested" are byte-identical to lines of a strategy that passes the repo checks; unmarked ones come straight from the docs.

## 1. Colliding signals

If `enter_long` and `exit_long` (or `enter_long` and `enter_short`, or `enter_short` and `exit_short`) are both `1` on one candle, freqtrade ignores the entry. You silently lose trades.

```python
# WRONG: exit_long fires on every candle where RSI is above 55, including every
# candle where enter_short (RSI above 70) fires, so enter_short is always ignored
dataframe.loc[(dataframe["rsi"] > 55), "exit_long"] = 1
dataframe.loc[(dataframe["rsi"] > 70), "enter_short"] = 1
```

RIGHT (tested): exits that cannot overlap the opposite entry condition.

<!-- tested: tests/strategies/ShortExample.py lines 55-66 -->
```python
    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        # Exit when RSI returns to 50. Not above 65/below 35: that would collide with
        # the entry signals of the opposite side (enter_short vs exit_long).
        dataframe.loc[
            (qtpylib.crossed_above(dataframe["rsi"], 50) & (dataframe["volume"] > 0)),
            ["exit_long", "exit_tag"],
        ] = (1, "rsi_mid")
        dataframe.loc[
            (qtpylib.crossed_below(dataframe["rsi"], 50) & (dataframe["volume"] > 0)),
            ["exit_short", "exit_tag"],
        ] = (1, "rsi_mid")
        return dataframe
```

## 2. Live-only data used in populate methods

`dp.orderbook()`, `dp.ticker()`, `dp.funding_rate()`, `dp.check_delisting()` return current values. In backtesting the whole column gets one value. Guard with `self.dp.runmode.value in ("live", "dry_run")` and do not base signals on them. Trade history (`Trade.get_trades_proxy`) and manual pair locks are also not usable in `populate_*` during backtesting.

## 3. Wrong column handling

- Short-only strategy without an `enter_long` column: `enter_long` must be set even if only shorting.
- `enter_short` signals with `can_short = False` (the default) are ignored, even on futures.
- Overwriting `open`, `high`, `low`, `close`, `volume`, sorting or reordering the dataframe, or forgetting `return dataframe`.
- `if dataframe["rsi"] > 30:` (use `.loc` with a boolean expression).
- Two `@informative` methods with the same name: the first silently disappears.
- Missing `dataframe["volume"] > 0` guard: trades in candles without volume.

## 4. Trusting the backtest

Backtests assume all orders fill and enter at the next candle's open. Dry-run differs (delays, unfilled limit orders). Dry-run before live, and do not assume results of public strategies are achievable.

Informative timeframe smaller than the strategy timeframe, a stoploss that sits beyond the liquidation price with leverage, and live-only values in signals are covered in informative-pairs.md, leverage-shorting.md and dataprovider.md.
