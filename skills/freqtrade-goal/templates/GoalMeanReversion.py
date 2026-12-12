# Goal-finder template: mean reversion (RSI extreme outside the Bollinger band, exit at the mid band).
# A starting point for /ft-goal, tuned by hyperopt on a search window and judged on a holdout.
# NOT a profitable strategy by itself. Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import DecimalParameter, IntParameter, IStrategy


class GoalMeanReversion(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.08, "360": 0.03, "720": 0}
    stoploss = -0.07
    startup_candle_count = 100

    buy_rsi_low = IntParameter(15, 40, default=32, space="buy")
    buy_rsi_high = IntParameter(60, 85, default=68, space="buy")
    buy_bb_std = DecimalParameter(1.5, 3.0, default=2.0, decimals=1, space="buy")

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
        dataframe["bb_mid"] = ta.SMA(dataframe["close"], timeperiod=20)
        dataframe["bb_dev"] = ta.STDDEV(dataframe["close"], timeperiod=20)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        band = dataframe["bb_dev"] * self.buy_bb_std.value
        active = dataframe["volume"] > 0
        dataframe.loc[active & (dataframe["rsi"] < self.buy_rsi_low.value)
                      & (dataframe["close"] < dataframe["bb_mid"] - band),
                      ["enter_long", "enter_tag"]] = (1, "oversold")
        if self.can_short:
            dataframe.loc[active & (dataframe["rsi"] > self.buy_rsi_high.value)
                          & (dataframe["close"] > dataframe["bb_mid"] + band),
                          ["enter_short", "enter_tag"]] = (1, "overbought")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe.loc[dataframe["close"] > dataframe["bb_mid"], ["exit_long", "exit_tag"]] = (1, "mid_band")
        dataframe.loc[dataframe["close"] < dataframe["bb_mid"], ["exit_short", "exit_tag"]] = (1, "mid_band")
        return dataframe
