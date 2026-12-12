# Goal-finder template: trend following (EMA cross with an ADX strength filter).
# A starting point for /ft-goal, tuned by hyperopt on a search window and judged on a holdout.
# NOT a profitable strategy by itself. Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import DecimalParameter, IntParameter, IStrategy


class GoalTrend(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.12, "720": 0.04, "1440": 0}
    stoploss = -0.06
    startup_candle_count = 200

    buy_fast = IntParameter(5, 25, default=9, space="buy")
    buy_slow = IntParameter(26, 80, default=30, space="buy")
    buy_adx = IntParameter(15, 35, default=20, space="buy")
    sell_adx_drop = DecimalParameter(0.5, 1.0, default=0.8, decimals=2, space="sell")

    def __init__(self, config: dict) -> None:
        super().__init__(config)
        self.can_short = config.get("trading_mode", "spot") == "futures"

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None, side: str,
                 **kwargs) -> float:
        # goal_leverage_cap is written into the config by /ft-goal (default 1: no leverage).
        return min(float(self.config.get("goal_leverage_cap", 1.0)), max_leverage)

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        for period in set(self.buy_fast.range) | set(self.buy_slow.range):
            dataframe[f"ema_{period}"] = ta.EMA(dataframe, timeperiod=period)
        dataframe["adx"] = ta.ADX(dataframe, timeperiod=14)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        fast = dataframe[f"ema_{self.buy_fast.value}"]
        slow = dataframe[f"ema_{self.buy_slow.value}"]
        strong = (dataframe["adx"] > self.buy_adx.value) & (dataframe["volume"] > 0)
        dataframe.loc[strong & (fast > slow) & (fast.shift(1) <= slow.shift(1)),
                      ["enter_long", "enter_tag"]] = (1, "trend_up")
        if self.can_short:
            dataframe.loc[strong & (fast < slow) & (fast.shift(1) >= slow.shift(1)),
                          ["enter_short", "enter_tag"]] = (1, "trend_down")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        fast = dataframe[f"ema_{self.buy_fast.value}"]
        slow = dataframe[f"ema_{self.buy_slow.value}"]
        weak = dataframe["adx"] < self.buy_adx.value * self.sell_adx_drop.value
        dataframe.loc[(fast < slow) | weak, ["exit_long", "exit_tag"]] = (1, "trend_end")
        dataframe.loc[(fast > slow) | weak, ["exit_short", "exit_tag"]] = (1, "trend_end")
        return dataframe
