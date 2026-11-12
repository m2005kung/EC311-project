# Host Scripts

Python scripts that run on the laptop connected to the board.

| Script | What it does |
|---|---|
| `fetch_prices.py` | Downloads one trading day (or several) of one-second prices and saves them as CSV files |
| `replay.py` | Sends a downloaded day to the board over the USB cable, one second at a time |
| `make_font.py` | Makes `src/font_8x16.mem`, the character shapes on the VGA screen |

## Downloading Price Data

The board shows prices for the S&P 500, NASDAQ, and Dow Jones. We replay a past trading day, one price each second. The data comes from **Alpaca**, a stock broker with a free market-data API.

Alpaca's free plan gives every trade on any past trading day (7+ years back). It does not give the indexes themselves. We use three ETFs that follow them:

| Board index | Ticker | Follows | About |
|---|---|---|---|
| 0 | SPY | S&P 500 | S&P 500 ÷ 10 |
| 1 | QQQ | NASDAQ-100 (not the NASDAQ Composite) | — |
| 2 | DIA | Dow Jones | Dow ÷ 100 |

The ratios change a little over time, so the ETF price is not an exact copy of the index. Label the prices as SPY, QQQ, and DIA on the screen and in the slides.

### 1. Get API keys (one time, about 5 minutes)

1. Sign up at [alpaca.markets](https://alpaca.markets). A free account is enough. You do not need to fund it.
2. In the dashboard, switch to **Paper Trading**.
3. Find **API Keys** on the paper-trading home page and click **Generate New Keys**.
4. Copy the **Key** and the **Secret**. Alpaca shows the secret only one time.

Use paper-trading keys. The script reads the market calendar from the paper-trading server, so live-account keys do not work.

### 2. Save the keys

Make a file named `.env` in the `host/` folder:

```
APCA_API_KEY_ID=PKXXXXXXXXXXXXXXXX
APCA_API_SECRET_KEY=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

`.gitignore` blocks `host/.env`, so the keys stay off GitHub. Do not put keys anywhere else in the repo.

The script can also read the keys from environment variables with the same names, if you prefer those.

### 3. Run the script

From the top folder of the repo. You need Python 3.9 or newer. You do not need to install any packages.

```sh
python3 host/fetch_prices.py 2025-04-07                  # one day
python3 host/fetch_prices.py 2025-04-07 2025-04-11       # Monday to Friday
```

On Windows, type `python` or `py` instead of `python3`.

The script skips weekends and market holidays. It also skips days that are already downloaded. Use `--force` to download a day again. Run `python3 host/fetch_prices.py --help` to see all the options.

**It is slow.** SPY has hundreds of thousands of trades each day, and on a busy day it has millions. Alpaca sends them 10,000 at a time, and the free plan allows 200 requests each minute. Plan on a few minutes for each day, and more for a volatile day. The script shows its progress while it runs.

Example output:

```
2025-04-07 Mon: 09:30-16:00 ET
  SPY: 1,912,345 trades (192 pages)
  SPY: open $489.19  close $504.38  low $481.80  high $523.17  (99% of seconds had a trade)
  ...
  wrote host/data/2025-04-07.csv (23,400 rows)
```

(The numbers above are only an example.)

### 4. The output file

The script writes one file for each day: `host/data/YYYY-MM-DD.csv`.

```
time_et,spy_cents,qqq_cents,dia_cents
09:30:00,50512,42188,38455
09:30:01,50514,42190,38455
...
15:59:59,50433,42201,38390
```

- One row for each second of the regular session, 09:30:00 to 15:59:59 New York time. A full day has 23,400 rows.
- Prices are **whole cents**, the same format the UART packet uses (32-bit cents, see [docs/architecture.md](../docs/architecture.md)). `50512` means $505.12.
- The column order is the board's index order: 0, 1, 2.
- Each row has the price of the last trade in that second. If nothing traded in a second, the row repeats the previous price. Before the first trade of the day, the rows use the first trade's price.

## Sending Data to the Board

`replay.py` reads a CSV from `host/data/` and sends it to the FPGA over the USB cable (the same cable that programs the board). Each second it sends:

1. A **time-sync packet**, so the board's New York clock shows the time of the data.
2. One **price packet** for each index: SPY, QQQ, then DIA.

The packet format is in [docs/architecture.md](../docs/architecture.md#uart-packet-format).

### One-time setup

```sh
pip install pyserial
```

### Find the port

Program the board, leave the USB cable plugged in, then run:

```sh
python3 host/replay.py --list-ports
```

The board shows up as two ports for one cable. The UART is usually the second one:
- **Mac:** `/dev/cu.usbserial-XXXXXXXX1` (of the two names, the one that ends in 1 or B)
- **Windows:** `COM3`, `COM4`, or similar (check Device Manager if you are not sure)
- **Linux:** `/dev/ttyUSB1`

### Run it

```sh
python3 host/replay.py 2025-06-12 --port /dev/cu.usbserial-XXXXXXXX1
```

| Option | What it does |
|---|---|
| `--start 09:29:50` | Start at this time. Before 09:30:00 only the clock is sent, so you can show the countdown and then the open. |
| `--stop 10:00:00` | Stop at this time (default: the end of the day). |
| `--speed 10` | Play 10 seconds of data each real second. The most is 411; the UART cannot send faster. |
| `--dry-run` | Print the packets in hex instead of sending them. No board needed. |
| `--out feed.bin` | Write the bytes to a file (for a simulation testbench). |

Press Ctrl+C to stop. The board keeps the last prices and keeps the clock running.

Notes:
- The board ignores prices while its clock says the market is closed (`price_store` freezes them). The time-sync packets keep the board's clock on the data's time, so this only happens before 09:30:00 or after 16:00:00.
- Leave SW13 (demo mode) off during a replay. Use `--speed` to play faster.
- LED 4 turns on if a packet arrives damaged. It turns off at the next good price.

## Changing the Screen Font

The characters on the VGA screen come from `src/font_8x16.mem`. Do not edit that file by hand. The shapes are drawn as text in `host/make_font.py`:

```python
"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
```

Change or add a drawing, run `python3 host/make_font.py`, and commit both files. In Vivado, add `src/font_8x16.mem` as a design source, or the screen will be blank.

## Choosing Dates

- **Pick an interesting day.** A day with large moves makes a better demo. Early April 2025 had large market moves. Check a chart of the day before you download it.
- **Avoid early-close days.** Some days close at 13:00, such as the day after Thanksgiving and Christmas Eve. The script still downloads them and marks them as an early close, but they have only 12,600 rows.
- **Recent days:** the free plan only gives data at least 15 minutes old. The script skips a day until 15 minutes after its close.

## Rules for the Data

- **Do not commit the CSV files.** `.gitignore` blocks `host/data/*.csv`. The data license is for personal use, so each person downloads their own copy with their own keys. Showing the data in our class demo is fine.
- **Do not share API keys.** Each teammate makes their own.

## How It Works

For each trading day, the script does these steps:

1. Gets the open and close times for the day from Alpaca's market calendar. This handles holidays and early closes.
2. Converts 09:30 New York time to UTC. Alpaca uses UTC, and New York is 4 or 5 hours behind UTC, depending on daylight saving time.
3. Downloads every trade for each ticker in pages of 10,000 from the consolidated feed (`feed=sip`), which has trades from every exchange. Never change this to `feed=iex`: IEX is one exchange with about 2% of the trades.
4. Ignores trades that should not set the current price, such as late reports, average-price trades, and re-reports of the official open or close (`SKIP_CONDITIONS` in the script).
5. Ignores bad prices: any trade more than 1% from the median of the last 25 good trades (`BadPriceFilter` in the script). Example: on 2025-06-12, one share of QQQ was reported at $509.24 while QQQ traded near $533.60. If the price really moves and stays there, the filter accepts the new price after 20 trades in a row.
6. Keeps the last trade price in each second, fills the empty seconds, converts the prices to cents, and writes the CSV.

The script writes to a temporary `.part` file first. If you stop it partway through a day, it leaves no half-written CSV behind.

## Problems

| Message | Fix |
|---|---|
| `No Alpaca API keys found` | Make `host/.env` (step 2), or check the variable names. |
| `Alpaca refused the request (401/403)` | The keys are wrong or are live-account keys. Make paper-trading keys. |
| `too recent` | Wait until 15 minutes after the close, or pick an older day. |
| `No trading days between ...` | All the dates are weekends or holidays. |
| `retrying in N s` | Alpaca rate limit or a network problem. The script waits and tries again. |
