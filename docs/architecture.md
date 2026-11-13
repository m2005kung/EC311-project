# Architecture

How the Verilog modules connect. This version has the New York clock, the UART price feed, the VGA display with a price chart, a USB keyboard to pick the chart, and paper trading with the switches.

## Block Diagram

```
                 ┌──────────┐   ┌───────────────┐   ┌─────────────┐
 uart_rx_in ────►│ uart_rx  ├──►│ packet_parser ├──►│ price_store ├──── prices ─────┐
 (from host/)    └──────────┘   └──────┬────────┘   └──────▲──────┘                 │
                                       │ time sync         │ freeze (closed)        │
                                       ▼                   │                        │
                 ┌──────────┐   ┌──────────┐   ┌───────────┴───┐                    │
                 │ tick_gen ├──►│  clock   ├──►│ market_status ├─ state, countdown ─┤
                 └──────────┘   └────┬─────┘   └───────────────┘                    │
                                     │ time                                         │
                                     ▼                                              │
                              ┌───────────────┐  closes  ┌────────────┐             │
              prices ────────►│ chart_history ├─────────►│ chart_view │ chart pixels│
                              └───────────────┘          └─────┬──────┘             │
                                                               │                    │
             ┌──────────┐  x, y  ┌──────────┐ col,row ┌────────▼──────┐             │
             │ vga_sync ├───────►│ vga_text │◄───────►│ screen_layout │◄────────────┘
             └──────────┘        │+font_rom │  char   └───────────────┘
                                 └────┬─────┘
                                      ▼
                       VGA pins (chart on top of the text)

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
| `chart_history` | `src/chart_history.v` | sequential | Each minute's close for each index (block RAM), and the day's range |
| `chart_view` | `src/chart_view.v` | sequential | Draws the chart of the selected index on top of the text |
| `udiv` | `src/udiv.v` | sequential | Divider, 32 clocks (chart scale) |
| `keyboard` | `src/keyboard.v` | sequential | USB keyboard (as PS/2): keys 1 / 2 / 3 pick the chart |
| `trade_controls` | `src/trade_controls.v` | sequential | Debounces the switches (20 ms); quantity, one buy or sell pulse per raise |
| `portfolio` | `src/portfolio.v` | sequential | Cash, shares, total value; checks each order (open market, quote, cash, shares) |
| `v11_dashboard` | `src/v11_dashboard.v` | sequential | Rad's V11 screen: 640x480 picture ROM (`v11_frame.mem`), large fonts, live clock and prices; chart and account cards are demo data |
| `bin_to_bcd` | `src/bin_to_bcd.v` | combinational | Binary to decimal digits, for the displays |
| `seven_seg` | `src/seven_seg.v` | sequential | Drives the 8-digit 7-segment display |
| `vga_sync` | `src/vga_sync.v` | sequential | 640x480 at 60 Hz timing |
| `vga_text` | `src/vga_text.v` | sequential | 80 x 30 text grid to pixels |
| `font_rom` | `src/font_rom.v` | memory | 8 x 16 pixel character bitmaps (`src/font_8x16.mem`) |
| `screen_layout` | `src/screen_layout.v` | combinational | Which character goes in each screen cell |

Each module has a testbench `testbenches/<module>_tb.v`. `make test` runs them all.

## Shared Conventions

- **Clock and reset:** one 100 MHz clock (`clk`). `rst` is synchronous and active high. `top` makes it from the active-low CPU RESET button, and the design also resets itself once after programming.
- **Money:** whole cents, unsigned 32 bits (for example, $600.06 is `60006`).
- **Index numbers:** 0 = S&P 500 (SPY), 1 = NASDAQ (QQQ), 2 = Dow Jones (DIA).
- **Flattened bus:** `prices_flat[32*i +: 32]` is the price of index `i`.
- **Pulses:** new data and time syncs are one-clock-cycle pulses.

## The Chart

- One column per minute of the session: 390 columns for 9:30 to 15:59, at x = 80 to 469, y = 200 to 447.
- `chart_history` stores the last price in each minute (the close) for each index in block RAM, and keeps the day's first and last minute and its low and high. If the clock goes back (a new replay), that index starts over.
- `chart_view` works between frames (while y is 480-524): it scales the chart to the day's low and high (with a little room), turns every column's close into a pixel row, and saves the rows in a small table. While the screen is drawn, it only compares the pixel row with that table.
- `top` shows `chart_view`'s color where `chart_on` is 1, and the text everywhere else.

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
| SW11-SW2 | Order quantity minus 1 (all off = 1 share, all on = 1,024) |
| SW15 | Raise to buy (one order per raise) |
| BTNC | Switch the VGA between the main screen and Rad's V11 screen |
| SW12 | Raise to sell (one order per raise) |
| SW13 | Demo mode: the clock runs 60 times faster |
| SW14 | 7-segment display shows the countdown, not the clock |
| CPU RESET | Reset |

| LED | Meaning |
|---|---|
| LD0 | Market open |
| LD2-LD1 | Market state (0 closed, 1 opens soon, 2 open, 3 closing) |
| LD4 | Last packet had an error |
