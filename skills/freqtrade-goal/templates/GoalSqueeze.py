# Goal-finder template: volatility squeeze (Bollinger bands inside Keltner channels, then release).
# A starting point for /ft-goal, tuned by hyperopt on a search window and judged on a holdout.
# NOT a profitable strategy by itself. Long and short: shorts only when the config is futures.
from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.strategy import DecimalParameter, IntParameter, IStrategy


class GoalSqueeze(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "1h"
    can_short = False  # set from the config's trading_mode in __init__
    minimal_roi = {"0": 0.12, "720": 0.04, "1440": 0}
    stoploss = -0.06
    startup_candle_count = 200

    buy_kc_mult = DecimalParameter(1.0, 2.5, default=1.5, decimals=1, space="buy")
    buy_lookback = IntParameter(3, 12, default=6, space="buy")

    def __init__(self, config: dict) -> None:
        super().__init__(config)
        self.can_short = config.get("trading_mode", "spot") == "futures"

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None, side: str,
                 **kwargs) -> float:
        # goal_leverage_cap is written into the config by /ft-goal (default 1: no leverage).
        return min(float(self.config.get("goal_leverage_cap", 1.0)), max_leverage)

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe["mid"] = ta.SMA(dataframe["close"], timeperiod=20)
        dataframe["dev"] = ta.STDDEV(dataframe["close"], timeperiod=20)
        dataframe["atr"] = ta.ATR(dataframe, timeperiod=20)
        dataframe["ema_trend"] = ta.EMA(dataframe, timeperiod=50)
        return dataframe

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        bb_width = 2 * dataframe["dev"]
        kc_width = self.buy_kc_mult.value * dataframe["atr"]
        squeeze = bb_width < kc_width
        # Released: no squeeze now, but a squeeze within the previous lookback candles.
        was_squeezed = squeeze.shift(1).rolling(self.buy_lookback.value).max() > 0
        released = ~squeeze & was_squeezed & (dataframe["volume"] > 0)
        dataframe.loc[released & (dataframe["close"] > dataframe["mid"] + dataframe["dev"])
                      & (dataframe["close"] > dataframe["ema_trend"]),
                      ["enter_long", "enter_tag"]] = (1, "release_up")
        if self.can_short:
            dataframe.loc[released & (dataframe["close"] < dataframe["mid"] - dataframe["dev"])
                          & (dataframe["close"] < dataframe["ema_trend"]),
                          ["enter_short", "enter_tag"]] = (1, "release_down")
        return dataframe

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe.loc[dataframe["close"] < dataframe["mid"], ["exit_long", "exit_tag"]] = (1, "back_to_mid")
        dataframe.loc[dataframe["close"] > dataframe["mid"], ["exit_short", "exit_tag"]] = (1, "back_to_mid")
        return dataframe
