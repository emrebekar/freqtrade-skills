# Goal-finder template: range trading with a trend filter (buy RSI dips in an uptrend,
# short RSI rallies in a downtrend). A starting point for /ft-goal, tuned by hyperopt on a
# search window and judged on a holdout. NOT a profitable strategy by itself.
# Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import IntParameter, IStrategy


class GoalRange(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.06, "360": 0.025, "720": 0}
    stoploss = -0.05
    startup_candle_count = 220

    buy_rsi_low = IntParameter(20, 45, default=38, space="buy")
    buy_rsi_high = IntParameter(55, 80, default=62, space="buy")
    sell_rsi_target = IntParameter(50, 70, default=55, space="sell")

    def __init__(self, config: dict) -> None:
        super().__init__(config)
        self.can_short = config.get("trading_mode", "spot") == "futures"

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None, side: str,
                 **kwargs) -> float:
        # goal_leverage_cap is written into the config by /ft-goal (default 1: no leverage).
        return min(float(self.config.get("goal_leverage_cap", 1.0)), max_leverage)

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe["rsi"] = ta.RSI(dataframe, timeperiod=14)
        dataframe["ema_trend"] = ta.EMA(dataframe, timeperiod=200)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        active = dataframe["volume"] > 0
        uptrend = dataframe["close"] > dataframe["ema_trend"]
        dataframe.loc[active & uptrend & (dataframe["rsi"] < self.buy_rsi_low.value),
                      ["enter_long", "enter_tag"]] = (1, "dip_in_uptrend")
        if self.can_short:
            dataframe.loc[active & ~uptrend & (dataframe["rsi"] > self.buy_rsi_high.value),
                          ["enter_short", "enter_tag"]] = (1, "rally_in_downtrend")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        target = self.sell_rsi_target.value
        dataframe.loc[dataframe["rsi"] > target, ["exit_long", "exit_tag"]] = (1, "rsi_target")
        dataframe.loc[dataframe["rsi"] < 100 - target, ["exit_short", "exit_tag"]] = (1, "rsi_target")
        return dataframe
