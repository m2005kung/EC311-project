#!/usr/bin/env python3
"""Download one-second price data from Alpaca for the trading dashboard.

For each trading day in the date range, this script downloads every trade
for SPY, QQQ, and DIA (ETFs that follow the S&P 500, NASDAQ-100, and Dow),
keeps the last trade price in each second of the regular session, fills
seconds with no trades with the previous price, and writes one CSV file:

    host/data/YYYY-MM-DD.csv

    time_et,spy_cents,qqq_cents,dia_cents
    09:30:00,50512,42188,38455
    09:30:01,50514,42190,38455
    ...

Prices are whole cents, the same format the board's UART packets use.
Column order = index number on the board (0 = S&P 500, 1 = NASDAQ, 2 = Dow).

Usage:
    python3 host/fetch_prices.py 2025-04-07                # one day
    python3 host/fetch_prices.py 2025-04-07 2025-04-11     # a range (weekends and holidays are skipped)

Needs free Alpaca paper-trading API keys. See host/README.md for setup.
Uses only the Python standard library (Python 3.9 or newer).
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import deque
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

HOST_DIR = Path(__file__).resolve().parent
DEFAULT_OUT = HOST_DIR / "data"
DEFAULT_SYMBOLS = ["SPY", "QQQ", "DIA"]  # board index 0, 1, 2

DATA_URL = "https://data.alpaca.markets/v2/stocks/trades"
CALENDAR_URL = "https://paper-api.alpaca.markets/v2/calendar"
PAGE_LIMIT = 10_000       # largest page Alpaca allows
PAGE_DELAY_S = 0.31       # stay under the free plan's 200 requests per minute
FREE_PLAN_DELAY = timedelta(minutes=15)  # free plan: data must be at least 15 min old

# Trade conditions that should not set the "last price" (late reports, average-price
# trades, official open/close re-reports, and similar). Odd lots are kept.
SKIP_CONDITIONS = {"B", "C", "G", "H", "M", "N", "P", "Q", "R", "T",
                   "U", "V", "W", "Z", "4", "7", "9"}


# ---------------------------------------------------------------- time helpers

def _nth_sunday(year: int, month: int, n: int) -> date:
    first = date(year, month, 1)
    return first + timedelta(days=(6 - first.weekday()) % 7 + 7 * (n - 1))


def eastern_utc_offset(day: date) -> timedelta:
    """UTC offset of New York time on this day (US rules since 2007).

    Done by hand so the script needs no time zone database (Windows has none
    by default). Market hours never fall near the 2 a.m. switch.
    """
    dst_start = _nth_sunday(day.year, 3, 2)   # second Sunday in March
    dst_end = _nth_sunday(day.year, 11, 1)    # first Sunday in November
    return timedelta(hours=-4 if dst_start <= day < dst_end else -5)


def eastern_to_utc(day: date, hhmm: str) -> datetime:
    hour, minute = (int(x) for x in hhmm.split(":"))
    local = datetime(day.year, day.month, day.day, hour, minute, tzinfo=timezone.utc)
    return local - eastern_utc_offset(day)


def rfc3339(t: datetime) -> str:
    return t.strftime("%Y-%m-%dT%H:%M:%SZ")


# ---------------------------------------------------------------- Alpaca access

def load_keys() -> dict:
    """Read the API keys from environment variables, or from host/.env."""
    key = os.environ.get("APCA_API_KEY_ID")
    secret = os.environ.get("APCA_API_SECRET_KEY")
    env_file = HOST_DIR / ".env"
    if (not key or not secret) and env_file.exists():
        for line in env_file.read_text().splitlines():
            name, sep, value = line.partition("=")
            if not sep or name.strip().startswith("#"):
                continue
            value = value.strip().strip('"').strip("'")
            if name.strip() == "APCA_API_KEY_ID":
                key = key or value
            elif name.strip() == "APCA_API_SECRET_KEY":
                secret = secret or value
    if not key or not secret:
        sys.exit("No Alpaca API keys found. Set APCA_API_KEY_ID and APCA_API_SECRET_KEY, "
                 "or put them in host/.env. See host/README.md.")
    return {"APCA-API-KEY-ID": key, "APCA-API-SECRET-KEY": secret}


def get_json(url: str, params: dict, headers: dict):
    """GET a JSON response. Retries on rate limits, server errors, and network errors."""
    full_url = url + "?" + urllib.parse.urlencode(params)
    for attempt in range(6):
        request = urllib.request.Request(full_url, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                return json.load(response)
        except urllib.error.HTTPError as err:
            body = err.read().decode(errors="replace")[:300]
            if err.code == 429 or err.code >= 500:
                wait = min(60, 2 ** attempt)
                print(f"\n  Alpaca returned {err.code}; retrying in {wait} s", file=sys.stderr)
                time.sleep(wait)
                continue
            if err.code in (401, 403):
                sys.exit(f"Alpaca refused the request ({err.code}): {body}\n"
                         "Check that the keys are paper-trading keys and are copied correctly.")
            sys.exit(f"Alpaca error {err.code} for {url}: {body}")
        except (urllib.error.URLError, TimeoutError) as err:
            wait = min(60, 2 ** attempt)
            print(f"\n  Network error ({err}); retrying in {wait} s", file=sys.stderr)
            time.sleep(wait)
    sys.exit(f"Gave up on {url} after several tries. Check the internet connection.")


def trading_days(start: date, end: date, headers: dict) -> list:
    """Alpaca's market calendar: one entry per trading day with its open and close (ET)."""
    return get_json(CALENDAR_URL, {"start": start.isoformat(), "end": end.isoformat()}, headers)


# ---------------------------------------------------------------- processing

def seconds_from_open(trade_time: str, open_utc: datetime) -> int:
    """'2025-04-07T13:30:05.123456789Z' -> whole seconds after open_utc."""
    t = datetime.fromisoformat(trade_time[:19]).replace(tzinfo=timezone.utc)
    return int((t - open_utc).total_seconds())


class BadPriceFilter:
    """Catches bad prints: a trade far from the recent price that the trade
    conditions do not flag (for example, 1 share reported at $509 while the
    market is at $533). A trade more than MAX_JUMP from the median of the
    last WINDOW good trades is ignored. If RESET_AFTER trades in a row are
    ignored, the price really moved, so the filter starts over from there."""
    WINDOW = 25
    MAX_JUMP = 0.01      # 1%
    RESET_AFTER = 20

    def __init__(self):
        self.recent = deque(maxlen=self.WINDOW)
        self.streak = 0
        self.rejected = 0

    def ok(self, price: float) -> bool:
        if len(self.recent) >= 5:
            median = sorted(self.recent)[len(self.recent) // 2]
            if abs(price - median) > self.MAX_JUMP * median:
                self.streak += 1
                if self.streak < self.RESET_AFTER:
                    self.rejected += 1
                    return False
                self.recent.clear()
        self.streak = 0
        self.recent.append(price)
        return True


def record_trades(prices: list, trades, open_utc: datetime, bad_prices: BadPriceFilter) -> None:
    """Store the last valid trade price in each second [S, S+1) of the session.
    prices has one slot per second; slots with no trade stay None."""
    for trade in trades:
        if SKIP_CONDITIONS.intersection(trade.get("c") or ()):
            continue
        if not bad_prices.ok(trade["p"]):
            continue
        sec = seconds_from_open(trade["t"], open_utc)
        if 0 <= sec < len(prices):
            prices[sec] = trade["p"]  # trades arrive in time order, so the last one wins


def fill_gaps(prices: list) -> list:
    """Carry the last price forward through quiet seconds. Seconds before the
    first trade use the first trade's price. Returns whole cents."""
    first = next((p for p in prices if p is not None), None)
    if first is None:
        raise ValueError("no trades in the session")
    out, last = [], first
    for p in prices:
        if p is not None:
            last = p
        out.append(round(last * 100))
    return out


def fetch_symbol(symbol: str, open_utc: datetime, close_utc: datetime, headers: dict):
    """Stream all trades for one symbol in the session, page by page."""
    n_seconds = int((close_utc - open_utc).total_seconds())
    prices = [None] * n_seconds
    params = {"symbols": symbol, "start": rfc3339(open_utc), "end": rfc3339(close_utc),
              "limit": PAGE_LIMIT, "feed": "sip", "sort": "asc"}
    pages = n_trades = 0
    bad_prices = BadPriceFilter()
    while True:
        page = get_json(DATA_URL, params, headers)
        trades = (page.get("trades") or {}).get(symbol, [])
        n_trades += len(trades)
        pages += 1
        record_trades(prices, trades, open_utc, bad_prices)
        print(f"\r  {symbol}: {n_trades:,} trades ({pages} pages)", end="", file=sys.stderr)
        token = page.get("next_page_token")
        if not token:
            break
        params["page_token"] = token
        time.sleep(PAGE_DELAY_S)
    print(f"  ({bad_prices.rejected} bad prices ignored)" if bad_prices.rejected else "",
          file=sys.stderr)
    return prices


def write_csv(path: Path, open_et: datetime, columns: dict) -> None:
    n_seconds = len(next(iter(columns.values())))
    tmp = path.with_suffix(".csv.part")
    with tmp.open("w", newline="") as f:
        f.write("time_et," + ",".join(f"{s.lower()}_cents" for s in columns) + "\n")
        for sec in range(n_seconds):
            stamp = (open_et + timedelta(seconds=sec)).strftime("%H:%M:%S")
            f.write(stamp + "," + ",".join(str(col[sec]) for col in columns.values()) + "\n")
    tmp.replace(path)  # only a complete file gets the real name


def fetch_day(day_info: dict, symbols: list, out_dir: Path, headers: dict, force: bool) -> bool:
    day = date.fromisoformat(day_info["date"])
    path = out_dir / f"{day.isoformat()}.csv"
    if path.exists() and not force:
        print(f"{day}: {path.name} already exists, skipping (use --force to download again)")
        return True

    open_utc = eastern_to_utc(day, day_info["open"])
    close_utc = eastern_to_utc(day, day_info["close"])
    if datetime.now(timezone.utc) < close_utc + FREE_PLAN_DELAY:
        print(f"{day}: too recent. The free plan only serves data 15 minutes after the close.")
        return False

    note = "" if day_info["close"] == "16:00" else f"  (early close at {day_info['close']} ET)"
    print(f"{day} {day.strftime('%a')}: {day_info['open']}-{day_info['close']} ET{note}")

    columns = {}
    for symbol in symbols:
        raw = fetch_symbol(symbol, open_utc, close_utc, headers)
        traded = sum(p is not None for p in raw)
        try:
            cents = fill_gaps(raw)
        except ValueError:
            print(f"  {symbol}: no trades returned. Is the symbol right? Skipping this day.")
            return False
        print(f"  {symbol}: open ${cents[0] / 100:,.2f}  close ${cents[-1] / 100:,.2f}  "
              f"low ${min(cents) / 100:,.2f}  high ${max(cents) / 100:,.2f}  "
              f"({100 * traded / len(raw):.0f}% of seconds had a trade)")
        columns[symbol] = cents

    open_et = datetime.combine(day, datetime.strptime(day_info["open"], "%H:%M").time())
    write_csv(path, open_et, columns)
    print(f"  wrote {path} ({len(columns[symbols[0]]):,} rows)")
    return True


# ---------------------------------------------------------------- main

def main() -> None:
    parser = argparse.ArgumentParser(
        description="Download one-second SPY/QQQ/DIA prices from Alpaca, one CSV per trading day.")
    parser.add_argument("start", type=date.fromisoformat, help="first day, YYYY-MM-DD")
    parser.add_argument("end", type=date.fromisoformat, nargs="?",
                        help="last day, YYYY-MM-DD (default: same as start)")
    parser.add_argument("--symbols", default=",".join(DEFAULT_SYMBOLS),
                        help="comma-separated tickers, in board index order (default: SPY,QQQ,DIA)")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT,
                        help="output folder (default: host/data)")
    parser.add_argument("--force", action="store_true", help="download again even if the CSV exists")
    args = parser.parse_args()

    end = args.end or args.start
    if end < args.start:
        sys.exit("The end date is before the start date.")
    symbols = [s.strip().upper() for s in args.symbols.split(",") if s.strip()]

    headers = load_keys()
    days = trading_days(args.start, end, headers)
    if not days:
        sys.exit(f"No trading days between {args.start} and {end} (weekends or holidays).")
    print(f"{len(days)} trading day(s). Each day takes a few minutes: SPY alone has "
          f"hundreds of thousands of trades.\n")

    args.out.mkdir(parents=True, exist_ok=True)
    failed = [d["date"] for d in days if not fetch_day(d, symbols, args.out, headers, args.force)]
    if failed:
        sys.exit(f"\nNot written: {', '.join(failed)}")
    print("\nDone.")


if __name__ == "__main__":
    main()
