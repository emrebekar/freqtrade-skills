# Goal-finder template: breakout (close beyond the previous N-candle Donchian channel).
# A starting point for /ft-goal, tuned by hyperopt on a search window and judged on a holdout.
# NOT a profitable strategy by itself. Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import IntParameter, IStrategy


class GoalBreakout(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.15, "1440": 0.05, "2880": 0}
    stoploss = -0.06
    startup_candle_count = 100

    buy_entry_period = IntParameter(10, 60, default=20, space="buy")
    sell_exit_period = IntParameter(5, 30, default=10, space="sell")

    def __init__(self, config: dict) -> None:
        super().__init__(config)
        self.can_short = config.get("trading_mode", "spot") == "futures"

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None, side: str,
                 **kwargs) -> float:
        # goal_leverage_cap is written into the config by /ft-goal (default 1: no leverage).
        return min(float(self.config.get("goal_leverage_cap", 1.0)), max_leverage)

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        # Channels of the previous candles only (shift(1)): the current candle never sets its own level.
        for period in set(self.buy_entry_period.range) | set(self.sell_exit_period.range):
            dataframe[f"hi_{period}"] = dataframe["high"].rolling(period).max().shift(1)
            dataframe[f"lo_{period}"] = dataframe["low"].rolling(period).min().shift(1)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        period = self.buy_entry_period.value
        active = dataframe["volume"] > 0
        dataframe.loc[active & (dataframe["close"] > dataframe[f"hi_{period}"]),
                      ["enter_long", "enter_tag"]] = (1, "break_up")
        if self.can_short:
            dataframe.loc[active & (dataframe["close"] < dataframe[f"lo_{period}"]),
                          ["enter_short", "enter_tag"]] = (1, "break_down")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        period = self.sell_exit_period.value
        dataframe.loc[dataframe["close"] < dataframe[f"lo_{period}"], ["exit_long", "exit_tag"]] = (1, "channel_exit")
        dataframe.loc[dataframe["close"] > dataframe[f"hi_{period}"], ["exit_short", "exit_tag"]] = (1, "channel_exit")
        return dataframe
