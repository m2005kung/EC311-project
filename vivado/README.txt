EC311 - Introduction to Logic Design
Final Project: Wall Street Trading Clock and Market Dashboard
Team: Caleb, Dylan, Lincoln, Matthew, Radomir

A New York market clock and price dashboard on the Nexys A7-100T. A
Python script on the computer replays one trading day of SPY, QQQ, and
DIA prices (ETFs that follow the S&P 500, NASDAQ-100, and Dow) to the
board over the USB-UART. The board shows the time, the market status,
the countdown, and the prices on a VGA monitor, and the time on the
7-segment display.

This version has the clock, the market status, the price feed, the
display, and the chart with its overlays. Buying and selling, the
buttons, and the automatic strategies are not done yet.


Submission Contents
-------------------
  README.txt                  This file
  Makefile                    Runs all the testbenches (make test)

  DesignSources/
    top.v                     Top-level module (board pins)
    tick_gen.v                1 Hz tick and the 60 Hz demo tick
    clock.v                   New York time and day of the week
    market_status.v           Market state and countdown
    uart_rx.v                 UART receiver, 115200 baud 8N1
    packet_parser.v           Bytes to price and time-sync packets
    price_store.v             Latest price of each index
    vga_sync.v                640x480 60 Hz VGA timing
    vga_text.v                80 x 30 text grid on the VGA screen
    font_rom.v                Character bitmaps (loads font_8x16.mem)
    font_8x16.mem             The font (made by host/make_font.py)
    screen_layout.v           Which character goes in each screen cell
    chart_history.v           Per-minute prices, candles, MA16, and bands
    chart_view.v              Draws the chart of the selected index
    isqrt.v                   Square root (for the bands)
    udiv.v                    Divider (for the chart scale)
    bin_to_bcd.v              Binary to decimal digits
    seven_seg.v               7-segment display driver
    debounce.v                Button debouncer (not done yet)
    ui_ctrl.v                 Buttons and switches (not done yet)
    portfolio.v               Cash and holdings (not done yet)
    portfolio_value.v         Total value and P/L (not done yet)
    strategy.v                Automatic trading (not done yet)

  SimSources/
    <module>_tb.v             One testbench for each module

  constraints/
    nexys_a7.xdc              Pin assignments and timing for top.v

  host/
    replay.py                 Sends a day of prices to the board
    data/2025-06-12.csv       One trading day, one price per second


Module Hierarchy
----------------
  top
  |-- debounce        (g_debounce[0..4].u_debounce)
  |-- tick_gen        (u_tick_1hz, u_tick_fast)
  |-- clock           (u_clock)
  |-- market_status   (u_market_status)
  |-- uart_rx         (u_uart_rx)
  |-- packet_parser   (u_packet_parser)
  |-- price_store     (u_price_store)
  |-- ui_ctrl         (u_ui_ctrl)
  |-- strategy        (u_strategy)
  |-- portfolio       (u_portfolio)
  |-- portfolio_value (u_portfolio_value)
  |-- vga_sync        (u_vga_sync)
  |-- chart_history   (u_chart_hist)
  |   `-- isqrt       (sq0)
  |-- chart_view      (u_chart_view)
  |   `-- udiv        (dv0)
  |-- screen_layout   (u_screen_layout)
  |   `-- bin_to_bcd  (time, countdown, and price digits)
  |-- vga_text        (u_vga_text)
  |   `-- font_rom    (u_font_rom)
  |-- bin_to_bcd      (u_bcd_h, u_bcd_m, u_bcd_s)
  `-- seven_seg       (u_seven_seg)

Inputs
------
  USB-UART   Price and time packets from host/replay.py
  CPU RESET  Reset (the board also resets itself after programming)
  SW3        Chart: MA16 line (yellow)
  SW4        Chart: Bollinger bands (magenta)
  SW5        Chart: 5-minute candles instead of the price line
  SW6        Strategy shown: 0 MA cross, 1 Bollinger
  SW13       Demo mode: the clock runs 60 times faster
  SW14       7-segment display shows the countdown, not the clock
  Buttons    Not used yet

Outputs
-------
  VGA        Title, New York time, market status, countdown, prices,
             account (cash, buying power, value, P/L), and a chart
             of the selected index with the overlays
  7-seg      HH.MM.SS (or the countdown when SW14 is on)
  LED0       Market open
  LED2-1     Market state (0 closed, 1 opens soon, 2 open, 3 closing)
  LED4       Last packet had an error

Market States
-------------
  Monday to Friday               Saturday and Sunday
  00:00 - 08:29  CLOSED          always CLOSED
  08:30 - 09:29  OPENS SOON
  09:30 - 14:59  OPEN
  15:00 - 15:59  CLOSING
  16:00 - 23:59  CLOSED

How to Use
----------
  Load it in Vivado (Windows lab computer):
  1. Create Project > RTL Project. Part: xc7a100tcsg324-1
     (Nexys A7-100T).
  2. Add Sources > design sources: every file in DesignSources/,
     including font_8x16.mem. Without the .mem file the screen is
     blank.
  3. Add Sources > constraints: constraints/nexys_a7.xdc.
     Optional: add SimSources/ as simulation sources.
  4. Generate Bitstream.
  5. Turn the board on, plug the USB cable into PROG/UART, and plug
     a monitor into the VGA port. Open Hardware Manager > Open Target
     > Auto Connect > Program Device.

  Check it without data:
  6. The 7-seg shows 09.29.50 and counts up. The screen says
     MARKET: OPENS SOON. After 10 s it says OPEN (green) and LED0
     turns on.

  Send prices (same computer, same USB cable):
  7. In a Command Prompt in this folder:
       py -m pip install --user pyserial
       py host\replay.py --list-ports
  8. Use the board's COM port ("USB Serial Port"; if the first one
     does nothing, try the other):
       py host\replay.py host\data\2025-06-12.csv --port COM4 --start 09:29:50
  9. The clock jumps to 09:29:50 THU. At 09:30:00 the prices change
     to about SPY $600.06, QQQ $530.90, DIA $428.18, then change about
     every second. LED4 stays off. Ctrl+C stops it.
     --speed 10 plays 10 seconds of data each second.

Design Notes
------------
- Packets are 7 bytes: A5, type, 4 payload bytes (MSB first), and an
  XOR checksum. Type 0-2 is a price in cents for index 0-2, type 10
  (hex) is a time sync (hh, mm, ss, weekday). A bad packet is dropped
  and LED4 turns on.
- replay.py sends a time sync every second, so the board's clock
  follows the data. A time sync also restarts the 1 Hz tick counter,
  so the board's own tick never runs ahead of the data.
- Prices are whole cents (32 bits). bin_to_bcd turns them into
  decimal digits for the screen.
- price_store ignores new prices while the market is closed, so the
  last price stays on the screen overnight.
- Everything runs on the 100 MHz clock. The 25 MHz pixel rate, the
  1 Hz tick, and the 7-seg refresh use counters, not divided clocks.
- The countdown uses subtraction with borrows instead of division, so
  it stays small and fast.
- The chart has one column per minute (390 columns, 9:30 to 15:59).
  chart_history keeps each minute's close, the MA16 (average of the
  last 16 closes, so dividing is a shift), the Bollinger bands
  (MA16 +/- 2 standard deviations), and 5-minute candles in block RAM.
  Standard deviation = sqrt(16 * sum of squares - sum^2) / 16, done in
  whole numbers so nothing is lost to rounding.
- chart_view works out the pixel rows for all 390 columns between
  frames, scaled to the day's low and high, so drawing a pixel is only
  a compare.

Running the Simulations
-----------------------
  make test        (Icarus Verilog)
