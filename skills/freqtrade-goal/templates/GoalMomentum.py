# Goal-finder template: momentum (MACD cross confirmed by rate of change).
# A starting point for /ft-goal, tuned by hyperopt on a search window and judged on a holdout.
# NOT a profitable strategy by itself. Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import DecimalParameter, IntParameter, IStrategy


class GoalMomentum(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.10, "720": 0.04, "1440": 0}
    stoploss = -0.06
    startup_candle_count = 200

    buy_roc_period = IntParameter(6, 24, default=12, space="buy")
    buy_roc_min = DecimalParameter(0.0, 3.0, default=0.5, decimals=1, space="buy")

    def __init__(self, config: dict) -> None:
        super().__init__(config)
        self.can_short = config.get("trading_mode", "spot") == "futures"

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None, side: str,
                 **kwargs) -> float:
        # goal_leverage_cap is written into the config by /ft-goal (default 1: no leverage).
        return min(float(self.config.get("goal_leverage_cap", 1.0)), max_leverage)

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        macd = ta.MACD(dataframe, fastperiod=12, slowperiod=26, signalperiod=9)
        dataframe["macd"] = macd["macd"]
        dataframe["macdsignal"] = macd["macdsignal"]
        for period in self.buy_roc_period.range:
            dataframe[f"roc_{period}"] = ta.ROC(dataframe, timeperiod=period)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        roc = dataframe[f"roc_{self.buy_roc_period.value}"]
        macd, signal = dataframe["macd"], dataframe["macdsignal"]
        active = dataframe["volume"] > 0
        dataframe.loc[active & (macd > signal) & (macd.shift(1) <= signal.shift(1))
                      & (roc > self.buy_roc_min.value),
                      ["enter_long", "enter_tag"]] = (1, "momentum_up")
        if self.can_short:
            dataframe.loc[active & (macd < signal) & (macd.shift(1) >= signal.shift(1))
                          & (roc < -self.buy_roc_min.value),
                          ["enter_short", "enter_tag"]] = (1, "momentum_down")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        macd, signal = dataframe["macd"], dataframe["macdsignal"]
        dataframe.loc[macd < signal, ["exit_long", "exit_tag"]] = (1, "macd_flip")
        dataframe.loc[macd > signal, ["exit_short", "exit_tag"]] = (1, "macd_flip")
        return dataframe
