"""Download adjusted daily close prices and save them to data/processed/prices.csv.

Adjusted prices matter: NVIDIA, Amazon and Alphabet split their shares in the period.
Usage:
    python python/download_prices.py
"""

from pathlib import Path

import yfinance as yf

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "data" / "processed" / "prices.csv"
TICKERS = ["AMZN", "MSFT", "GOOGL", "META", "NVDA", "AAPL", "QQQ"]
START = "2018-01-01"


def main() -> None:
    df = yf.download(TICKERS, start=START, auto_adjust=True, progress=False)["Close"]
    long = (
        df.reset_index()
        .melt(id_vars="Date", var_name="ticker", value_name="adj_close")
        .dropna()
        .rename(columns={"Date": "date"})
        .sort_values(["ticker", "date"])
    )
    OUT.parent.mkdir(parents=True, exist_ok=True)
    long.to_csv(OUT, index=False)
    print(f"Saved {len(long):,} rows to {OUT}")
    print(long.groupby("ticker")["date"].agg(["min", "max", "count"]))


if __name__ == "__main__":
    main()
