# Rad's V11 VGA appearance branch

> **How it is used on `matthew` (Nov 13):** `v11_dashboard` is the only screen. It shows live data: clock, all four market states, prices, the chart of the selected index (the price line from `chart_view`, one column per minute), the account cards and holdings from Dylan's `portfolio`, and an order line (quantity and last result) next to Buy / Sell. The sample bars (`v11_bars.mem`) and the serial-terminal keyboard (`v11_keyboard.v`) are not used and were removed. The toolbar tabs pick the chart's time range (1m, 5m, 30m, 1h, 5h, 1D) with the left / right arrow keys or BTNC. The focus outline and trade pop-up are not used. Fixed: the hidden LIVE tags, the cut-off DIA holdings row, and OPENS SOON / CLOSING showing as CLOSED. The notes below describe Rad's original branch.

This is the full team repository with an **experimental V11 visual renderer** added. It is not a validated Vivado bitstream. Keep this work on a separate Git branch until hardware testing is complete.

## What's new

- `src/v11_dashboard.v`: VGA renderer using a 640x480 indexed-color ROM from the approved HTML V11 design, dynamically overlaying time, three UART prices, a chart, toolbar selections, portfolio placeholder cards, and a visual trade modal.
- `src/v11_keyboard.v`: optional keyboard-like navigation using ANSI escape sequences from a **serial terminal** on the existing USB-UART input; not a USB HID keyboard.
- `src/v11_frame.mem`, `src/v11_bars.mem`, `src/v11_font_{sm,md,lg}.mem`: initialized ROMs for static page, historical sample chart bars, and font sprites.
- `testbenches/v11_keyboard_tb.v`: basic input-state test.
- `docs/design/V11_HTML_reference.html`, `docs/design/V11_HTML_reference.png`: exact visual design reference.
- `src/top.v`: now instantiates `v11_dashboard`; old VGA modules and old testbenches remain unmodified and in the project for reference. Price store still accepts existing Python UART packet types. Reset display prices changed *only at this top-level instance* to SPY $600.06, QQQ $530.90, DIA $428.18 for the demo.
- `vivado/create_project.tcl`: includes **all** `src/*.mem` ROMs. `constraints/nexys_a7.xdc`: removed timing exceptions targeting the old, now uninstantiated VGA renderer.

## Current visual behavior

- 640x480 palette-indexed static background sampled from the approved V11 HTML dashboard.
- Clock and market countdown update live from the existing clock/market modules.
- Stock prices update from actual UART price packets while the market is open; before packets arrive, safe demo starting values appear. The `LIVE` label appears after a valid price update.
- Chart: 165 thin green/red blocks or white step-connected line, with 3 instruments and 5 viewing windows. **The chart histories are currently precomputed example data**, and are not yet filled from UART tick data; the true live prices appear in numeric fields.
- Portfolio summary and holdings are **visual placeholders** ($10,000 cash, $0 invested). Buy/Sell modal is a **visual prototype only**; Enter closes it and never changes positions or sends orders.
- Right sidebar stays visible. Controls are rendered visually and a focus outline shows keyboard selection when enabled.

## Controls on Nexys A7

**Normal price-feed mode (SW15 OFF)**: the original UART price/time packets work, SW1:0 selects SPY/QQQ/DIA, SW2 selects line (1) or candles (0). The time range is 1D by default. SW13 fast clock, SW14 seven-segment countdown unchanged.

**Keyboard UI mode (SW15 ON)**: the board's existing UART input is treated as a **serial terminal**, not market-price packets. Open a serial terminal at 115200, 8N1 on the board's USB-UART port. Arrow keys (ESC [ A/B/C/D) move focus; Enter activates selection or opens/closes the trade modal. In modal, type digits (0-9), Backspace deletes digits, H or D switches Shares/Dollars, Esc then any non-[ character closes (or press Enter). This mode deliberately pauses price packet parsing, so do not expect simultaneous keyboard and price streaming over the single serial input. A genuine USB-HID keyboard will need an additional keyboard controller later.

### Build instructions

1. Open Vivado 2024.1 on a Windows/Linux machine.
2. In the Tcl console: `cd C:/path/to/EC311-project-main` then `source vivado/create_project.tcl`.
3. Ensure **all six .mem files** are in Design Sources and have been included as memory initialization files.
4. Run **Synthesis**, examine LUT/BRAM utilization and timing. The frame ROM alone is 307200x8 (~2.46 Mbits), intended for the Nexys A7-100T, but actual fitter success has not been confirmed.
5. Run Implementation and Generate Bitstream; connect the VGA monitor.
6. For UART live values, leave SW15 OFF and use existing `host/replay.py` after time-sync.

A standalone `make sim TB=v11_keyboard_tb` can test navigation if Icarus Verilog is installed. Existing team tests are included but may require minor adjustments to check visual output rather than the retired layout. No actual Vivado/iverilog test has been run in the authoring environment.

## Important limitations to resolve before merge

- Vivado synthesis/implementation/board timing **not yet tested**. Bitmap block-ROM and pixel text graphics may need optimization in Vivado. No bitstream is included.
- Framebuffer is an 8-bit palette approximation, not pixel-perfect HTML anti-aliasing; the overlay text uses FPGA bitmap fonts.
- Historical chart is an example graph, not true intraday packet history. Existing `chart_history.v` is retained for later integration.
- No executed trades, real share accounting, or USB HID keyboard driver yet.
- Existing UART receiver is shared between feed and serial control using SW15; cannot simultaneously read both.
