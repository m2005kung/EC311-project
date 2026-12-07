# Host Scripts

Python scripts that run on the computer connected to the board. They need Python 3.9 or newer and nothing else (pyserial is included in `host/lib`). On Windows, type `py` in place of `python3`.

| Script | What it does |
|---|---|
| `fetch_prices.py` | Downloads one-second prices for one or more trading days and saves them as CSV files |
| `replay.py` | Sends a downloaded day to the board over the USB cable, one second at a time |
| `make_font.py` | Makes `src/font_5x7.mem`, the screen font |

## Downloading Price Data

The data comes from **Alpaca**, a broker with a free market-data API. It does not give the indexes themselves, so we use three ETFs that follow them:

| Board index | Ticker | Follows |
|---|---|---|
| 0 | SPY | S&P 500 (about ÷ 10) |
| 1 | QQQ | NASDAQ-100 |
| 2 | DIA | Dow Jones (about ÷ 100) |

### 1. Get API keys (one time)

Sign up at [alpaca.markets](https://alpaca.markets) (free, no funding needed). Switch to **Paper Trading**, then **API Keys > Generate New Keys**. Copy the Key and the Secret; Alpaca shows the secret only once. Live-account keys do not work.

### 2. Save the keys

Make `host/.env` (see `host/.env.example`):

```
APCA_API_KEY_ID=PKXXXXXXXXXXXXXXXX
APCA_API_SECRET_KEY=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
```

`.gitignore` blocks `host/.env`, so the keys stay off GitHub. Environment variables with the same names also work.

### 3. Run the script

From the top folder of the repo:

```sh
python3 host/fetch_prices.py 2025-04-07                  # one day
python3 host/fetch_prices.py 2025-04-07 2025-04-11       # Monday to Friday
```

It skips weekends, holidays, and days already downloaded (`--force` downloads again; `--help` lists all options). It takes a few minutes for each day, because SPY can have millions of trades a day and the free plan limits the request rate.

### The output file

One file for each day, `host/data/YYYY-MM-DD.csv`:

```
time_et,spy_cents,qqq_cents,dia_cents
09:30:00,50512,42188,38455
09:30:01,50514,42190,38455
```

- One row for each second from 09:30:00 to 15:59:59 New York time (23,400 rows).
- Prices are whole cents, the same as the UART packets. `50512` means $505.12.
- Each row has the last trade in that second. A second with no trade repeats the previous price.
- Trades that should not set the price (late reports, average-price trades) and bad prints (more than 1% from the recent median) are ignored.

Do not commit the CSV files or share API keys. The data license is for personal use, so each person downloads their own copy.

## Sending Data to the Board

Each second, `replay.py` sends a time-sync packet (so the board's clock shows the data's time) and one price packet for each index. The packet format is in [docs/architecture.md](../docs/architecture.md#uart-packet-format).

Program the board, leave the USB cable plugged in, and find the port:

```sh
python3 host/replay.py --list-ports
```

The board shows two ports; the UART is usually the second (Mac: `/dev/cu.usbserial-...1`, Windows: `COM3`/`COM4`, Linux: `/dev/ttyUSB1`). Then:

```sh
python3 host/replay.py 2025-06-12 --port /dev/cu.usbserial-XXXXXXXX1
```

| Option | What it does |
|---|---|
| `--start 09:29:50` | Start at this time. Before 09:30:00 only the clock is sent, so you can show the countdown and then the open. |
| `--stop 10:00:00` | Stop at this time (default: the end of the day). |
| `--speed 10` | Play 10 seconds of data each real second (at most 411). |
| `--leverage 4` | Send a made-up 4x QQQ in place of QQQ: it starts at QQQ's first price and moves 4 times as much. The screen still says QQQ. |
| `--ticker SPY` | Which index `--leverage` changes: SPY, QQQ, or DIA (default QQQ). |
| `--dry-run` | Print the packets in hex instead of sending them. No board needed. |
| `--out feed.bin` | Write the bytes to a file (for a simulation testbench). |

Press Ctrl+C to stop; the board keeps the last prices. Leave SW13 (demo clock) off during a replay. LED 4 turns on if a packet arrives damaged.

## Problems

| Message | Fix |
|---|---|
| `No Alpaca API keys found` | Make `host/.env`, or check the variable names. |
| `Alpaca refused the request (401/403)` | The keys are wrong or are live-account keys. |
| `too recent` | The free plan needs data at least 15 minutes old. Wait, or pick an older day. |
| `retrying in N s` | Rate limit or network problem. The script tries again. |
