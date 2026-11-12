# Architecture

How the Verilog modules connect. The module list follows the plan in [project-overview.md](project-overview.md).

## Block Diagram

```
                 ┌──────────┐   ┌───────────────┐   ┌─────────────┐
 uart_rx_in ────►│ uart_rx  ├──►│ packet_parser ├──►│ price_store ├──── prices ───┐
 (from host/)    └──────────┘   └──────┬────────┘   └──────▲──────┘               │
                                       │ time sync         │ freeze (closed)      │
                                       ▼                   │                      │
                 ┌──────────┐   ┌──────────┐   ┌───────────┴───┐                  │
                 │ tick_gen ├──►│  clock   ├──►│ market_status ├─ state, countdown┤
                 └──────────┘   └──────────┘   └───────────────┘                  │
                                                                                  │
 buttons ──► debounce ──┐                                                         │
 switches ──────────────┼──►┌─────────┐ buy/sell ┌───────────┐  ┌─────────────────▼─┐
                        │   │ ui_ctrl ├─────────►│ portfolio ├─►│  portfolio_value  │
                        │   └────▲────┘          └───────────┘  └─────────┬─────────┘
                        │        │ auto buy/sell                          │
                        │   ┌────┴─────┐                                  │
                        │   │ strategy │ (stretch goal)                   │
                        │   └──────────┘                                  │
                        │                                                 ▼
                        │   ┌──────────┐  x, y  ┌──────────┐ col,row ┌───────────────┐
                        │   │ vga_sync ├───────►│ vga_text │◄───────►│ screen_layout │
                        │   └──────────┘        │+font_rom │  char   └───────────────┘
                        │                       └────┬─────┘
                        │                            ▼
                        │                        VGA pins
                        │
                        └──► top: bin_to_bcd ──► seven_seg ──► 7-segment display
```

## Modules

| Module | File | Kind | Job |
|---|---|---|---|
| `top` | `src/top.v` | wiring | Connects every module to the board pins |
| `tick_gen` | `src/tick_gen.v` | sequential | 1 Hz tick (and the 60 Hz demo tick) |
| `debounce` | `src/debounce.v` | sequential | Clean button level and one-cycle press pulse |
| `clock` | `src/clock.v` | sequential | Eastern time and day of the week; host can set it |
| `market_status` | `src/market_status.v` | combinational | CLOSED / OPENS SOON / OPEN / CLOSING, and the countdown |
| `uart_rx` | `src/uart_rx.v` | sequential | Receives bytes from the host (8N1, 115200 baud) |
| `packet_parser` | `src/packet_parser.v` | sequential | Bytes to price and time packets; checks the checksum |
| `price_store` | `src/price_store.v` | sequential | Latest price of each index; frozen while closed |
| `ui_ctrl` | `src/ui_ctrl.v` | sequential | Index select, quantity presets, manual or auto trades |
| `portfolio` | `src/portfolio.v` | sequential | Cash, holdings, trade validation |
| `portfolio_value` | `src/portfolio_value.v` | combinational | Total value, profit/loss in dollars and percent |
| `strategy` | `src/strategy.v` | sequential | Stretch goal: moving-average crossover trades |
| `bin_to_bcd` | `src/bin_to_bcd.v` | combinational | Binary to decimal digits, for the displays |
| `seven_seg` | `src/seven_seg.v` | sequential | Drives the 8-digit 7-segment display |
| `vga_sync` | `src/vga_sync.v` | sequential | 640x480 at 60 Hz timing |
| `vga_text` | `src/vga_text.v` | sequential | 80 x 30 text grid to pixels |
| `font_rom` | `src/font_rom.v` | memory | 8 x 16 pixel character bitmaps |
| `screen_layout` | `src/screen_layout.v` | combinational | Which character goes in each screen cell |
| `chart_history` | `src/chart_history.v` | sequential | Per-minute close, MA16, Bollinger bands, and 5-minute candles for each index (block RAM) |
| `chart_view` | `src/chart_view.v` | sequential | Draws the chart of the selected index on top of the text |
| `isqrt` | `src/isqrt.v` | sequential | Square root, 32 clocks (standard deviation) |
| `udiv` | `src/udiv.v` | sequential | Divider, 32 clocks (chart scale) |

Each module has a testbench `testbenches/<module>_tb.v`. The testbenches check the behavior in the module's header comment. They fail until the module is done.

## Shared Conventions

- **Clock and reset:** one 100 MHz clock (`clk`). `rst` is synchronous and active high. `top` makes it from the active-low CPU RESET button.
- **Money:** whole cents, unsigned 32 bits (for example, $6,000.00 is `600000`). `pnl` is signed.
- **Index numbers:** 0 = S&P 500, 1 = NASDAQ, 2 = Dow Jones.
- **Flattened buses:** `prices_flat[32*i +: 32]` is the price of index `i`. `holdings_flat[16*i +: 16]` is the number of units of index `i`.
- **Pulses:** button presses, trade requests, and new data are one-clock-cycle pulses.
- **Starting cash:** $100,000.00 (`START_CASH` in `portfolio` and `portfolio_value`; keep the two the same). The overview's example of $100 cannot buy one unit of any index.

## UART Packet Format

The host script in `host/` sends 7-byte packets at 115200 baud, 8N1.

| Byte | Value |
|---|---|
| 0 | `0xA5` (start marker) |
| 1 | Type: `0x00`, `0x01`, `0x02` = price of index 0, 1, 2; `0x10` = time sync |
| 2 to 5 | Payload, most significant byte first. Price: 32-bit cents. Time sync: hh, mm, ss, weekday (0 = Monday). |
| 6 | Checksum: XOR of bytes 1 to 5 |

Example: NASDAQ at $20,000.00 (2,000,000 cents = `0x001E8480`) is `A5 01 00 1E 84 80 1B`.

The board drops a packet with a bad checksum, turns on LED 4, and waits for the next `0xA5`.

## Board Controls (Nexys A7)

| Control | Job |
|---|---|
| BTNL / BTNR | Previous / next index |
| BTNU | Buy |
| BTND | Sell |
| BTNC | Not used yet |
| SW1-SW0 | Quantity: 1, 5, 10, or 25 units |
| SW2 | Sell all units of the selected index |
| SW3 | Chart: MA16 line (yellow) |
| SW4 | Chart: Bollinger bands (magenta) |
| SW5 | Chart: 5-minute candles instead of the price line |
| SW6 | Strategy for automatic trading: 0 MA cross, 1 Bollinger |
| SW13 | Demo mode: the clock runs 60 times faster |
| SW14 | 7-segment display shows the countdown, not the clock |
| SW15 | Automatic trading (stretch goal) |
| CPU RESET | Reset |

| LED | Meaning |
|---|---|
| LD0 | Market open |
| LD2-LD1 | Market state (0 closed, 1 opens soon, 2 open, 3 closing) |
| LD3 | Last trade was rejected |
| LD4 | Last packet had an error |
| LD15 | Automatic trading on |
