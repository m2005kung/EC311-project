# Architecture

How the Verilog modules connect: the New York clock, the UART price feed, the VGA dashboard with a price chart and change since the open, and paper trading from the USB keyboard or the switches.

## Block Diagram

```
                 ┌──────────┐   ┌───────────────┐   ┌─────────────┐
 uart_rx_in ────►│ uart_rx  ├──►│ packet_parser ├──►│ price_store ├─┬── prices ──────────────────┐
 (from host/)    └──────────┘   └──────┬────────┘   └──────▲──────┘ │                            │
                                       │ time sync         │        └─► day_change ── change ────┤
                                       ▼                   │ freeze (closed)                     │
                 ┌──────────┐   ┌──────────┐   ┌───────────┴───┐                                 │
                 │ tick_gen ├──►│  clock   ├──►│ market_status ├──── state, countdown ───────────┤
                 └──────────┘   └──────────┘   └───────────────┘                                 │
                                                                                                 │
 USB keyboard ──► keyboard ───┬─ keys 1/2/3 ─┐                                                   │
 SW1-0 ─────► trade_controls ─┼──────────────┴─► selected index ─┬─► chart_history ─► chart_view ┤ price line
 SW11-2, SW15, SW12 ──────────┤                                  │                               │
                              └─► order_entry ─► buy / sell / $ ─┴─► portfolio ──── account ─────┤
                                  (typed B/S, $, Enter;                                          │
                                   switch orders pass through)                                   ▼
             ┌──────────┐  x, y                                               ┌─────────────────────┐
             │ vga_sync ├────────────────────────────────────────────────────►│    v11_dashboard    │──► VGA pins
             └──────────┘                                                     │ (boxes + live text) │   (price line on top)
                                                                              └─────────────────────┘
 clock / countdown ──► bin_to_bcd ──► seven_seg ──► 7-segment display
```

## Modules

| Module | File | Kind | Job |
|---|---|---|---|
| `top` | `src/top.v` | wiring | Connects every module to the board pins |
| `tick_gen` | `src/tick_gen.v` | sequential | 1 Hz tick (and the 60 Hz demo tick) |
| `clock` | `src/clock.v` | sequential | Eastern time and day of the week; host can set it |
| `market_status` | `src/market_status.v` | combinational | CLOSED / OPENS SOON / OPEN / CLOSING, and the countdown |
| `uart_rx` | `src/uart_rx.v` | sequential | Receives bytes from the host (8N1, 115200 baud) |
| `packet_parser` | `src/packet_parser.v` | sequential | Bytes to price and time packets; checks the checksum |
| `price_store` | `src/price_store.v` | sequential | Latest price of each index; frozen while closed |
| `day_change` | `src/day_change.v` | sequential | Saves each index's first price after the open; works out the change since then in cents and percent |
| `chart_history` | `src/chart_history.v` | sequential | Block RAM: each minute's close for the day, and each second's price for the last 2048 seconds (a ring with tags), for each index |
| `chart_view` | `src/chart_view.v` | sequential | Draws the price line for the chosen time range in the V11 chart area, scaled to that window, with a 16-column moving average; makes the five time labels |
| `udiv` | `src/udiv.v` | sequential | Divider, one bit each clock (chart scale, orders, percent change) |
| `keyboard` | `src/keyboard.v` | sequential | USB keyboard (as PS/2): keys 1 / 2 / 3 pick the index, ← / → step the time range |
| `trade_controls` | `src/trade_controls.v` | sequential | Debounces the switches (20 ms); quantity, one buy or sell pulse per raise |
| `order_entry` | `src/order_entry.v` | sequential | Typed orders: B or S, dollar amount, Enter; switch orders pass through it |
| `portfolio` | `src/portfolio.v` | sequential | Cash, shares, total value; checks each order (open market, quote, cash, shares) |
| `v11_dashboard` | `src/v11_dashboard.v` | sequential | The screen (Rad's V11 design): boxes and lines, standard 5x7 text (`font_5x7.mem`), and live values: clock, market status, prices, account cards, holdings, order line |
| `bin_to_bcd` | `src/bin_to_bcd.v` | combinational | Binary to decimal digits, for the displays |
| `seven_seg` | `src/seven_seg.v` | sequential | Drives the 8-digit 7-segment display |
| `vga_sync` | `src/vga_sync.v` | sequential | 640x480 at 60 Hz timing |

Each module has a testbench `testbenches/<module>_tb.v`. `make test` runs them all.

## Shared Conventions

- **Clock and reset:** one 100 MHz clock (`clk`). `rst` is synchronous and active high. `top` makes it from the active-low CPU RESET button, and the design also resets itself once after programming.
- **Money:** whole cents, unsigned 32 bits (for example, $600.06 is `60006`).
- **Index numbers:** 0 = S&P 500 (SPY), 1 = NASDAQ (QQQ), 2 = Dow Jones (DIA).
- **Flattened bus:** `prices_flat[32*i +: 32]` is the price of index `i`.
- **Pulses:** new data and time syncs are one-clock-cycle pulses.

## The Chart

- Six time ranges, picked with the ← / → keys or BTNC:

  | Tab | Window | Data |
  |---|---|---|
  | 1m | last 60 seconds | seconds |
  | 5m | last 300 seconds | seconds |
  | 30m | last 1,800 seconds | seconds |
  | 1h | last 60 minutes | minutes |
  | 5h | last 300 minutes | minutes |
  | 1D | 9:30 to 16:00 | minutes |

  The "last" windows end at the newest price; 1D always starts at 9:30.
- `chart_history` keeps two block-RAM memories for each index: the close of every minute of the day, and the price of every second for the last 2048 seconds. The seconds memory is a ring; each entry keeps a tag (its second divided by 2048), so an old entry is never mistaken for a new one.
- `chart_view` works between frames (while y is 480-524). It goes through the 390 columns twice: pass 1 finds the low and high of the window (so a 1-minute view zooms in on small moves), pass 2 turns each column's price into a pixel row and saves it in a small table. Pass 2 also reads the data at the times of the 15 columns before each column (left of the chart too) and saves the row of their 16-point average, drawn as a thin amber line under the price line. It smooths over 16 columns in every view (16 minutes on 1D). Pass 2 takes about 60 clocks a column, so the prep ends by line 487. Then it works out the five time labels (HH:MM, or HH:MM:SS for the second views). While the screen is drawn, it only compares the pixel row with the table.
- On the V11 screen the chart is x = 20 to 409 and y = 219 to 387. `top` shows `chart_view`'s color where `chart_on` is 1, and the V11 screen everywhere else.

## UART Packet Format

The host script `host/replay.py` sends 7-byte packets at 115200 baud, 8N1.

| Byte | Value |
|---|---|
| 0 | `0xA5` (start marker) |
| 1 | Type: `0x00`, `0x01`, `0x02` = price of index 0, 1, 2; `0x10` = time sync |
| 2 to 5 | Payload, most significant byte first. Price: 32-bit cents. Time sync: hh, mm, ss, weekday (0 = Monday). |
| 6 | Checksum: XOR of bytes 1 to 5 |

Example: SPY at $600.06 (60006 cents = `0x0000EA66`) is `A5 00 00 00 EA 66 8C`.

The board drops a packet with a bad checksum, turns on LED 4, and waits for the next `0xA5`.

## Board Controls (Nexys A7)

| Control | Job |
|---|---|
| Keys 1 / 2 / 3 | Chart SPY / QQQ / DIA (USB keyboard in the USB HOST port) |
| SW1-SW0 | Also pick the chart: 0 SPY, 1 QQQ, 2 or 3 DIA (whichever changed last wins). Trades use the same index. |
| B or S, amount, Enter | Type a buy or sell order in dollars (Esc cancels) |
| SW11-SW2 | Order dollars minus 1 (all off = $1, all on = $1,024) |
| SW15 | Raise to buy (one order per raise) |
| ← / → keys | Chart time range: 1m, 5m, 30m, 1h, 5h, 1D (starts on 1D) |
| BTNC | Next chart time range (backup for the arrow keys) |
| SW12 | Raise to sell (one order per raise) |
| SW13 | Demo mode: the clock runs 60 times faster |
| SW14 | 7-segment display shows the countdown, not the clock |
| CPU RESET | Reset |

| LED | Meaning |
|---|---|
| LD0 | Market open |
| LD2-LD1 | Market state (0 closed, 1 opens soon, 2 open, 3 closing) |
| LD4 | Last packet had an error (off at the next good price) |
| LD15-LD8 | Last keyboard code (to check what the keyboard sends) |
