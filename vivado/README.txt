EC311 - Introduction to Logic Design
Final Project: Wall Street Trading Clock and Market Dashboard
Team: Caleb, Dylan, Lincoln, Matthew, Radomir

A New York market clock and price dashboard on the Nexys A7-100T. A
Python script on the computer replays one trading day of SPY, QQQ, and
DIA prices (ETFs that follow the S&P 500, NASDAQ-100, and Dow) to the
board over the USB-UART. The board shows the time, the market status,
the countdown, the prices, and a chart of one index on a VGA monitor,
and the time on the 7-segment display.

This version has the clock, the price feed, the chart, keyboard chart
selection, and paper trading with the switches (by Dylan).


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
    chart_history.v           Each minute's closing price, for the chart
    chart_view.v              Draws the chart and its moving average
    udiv.v                    Divider (for the chart scale)
    keyboard.v                USB keyboard: keys 1 2 3 pick the chart
    trade_controls.v          Debounced trading switches (Dylan)
    order_entry.v             Typed orders from the keyboard
    portfolio.v               Paper-trading account (Dylan)
    day_change.v              Change of each index since the open
    v11_dashboard.v           The screen (Rad's V11 design, live data)
    font_5x7.mem              Standard 5x7 characters for the screen
    vga_sync.v                640x480 60 Hz VGA timing
    bin_to_bcd.v              Binary to decimal digits
    seven_seg.v               7-segment display driver

  SimSources/
    <module>_tb.v             One testbench for each module

  constraints/
    nexys_a7.xdc              Pin assignments and timing for top.v

  send_prices.bat             Double-click: sends the prices to the board

  vivado/
    open_in_vivado.bat        Double-click: makes the project and opens it
    build_and_program.bat     Double-click: builds the bitstream and programs
                              the board (5 to 10 minutes)
    create_project.tcl        Makes the Vivado project (used by the .bat files)
    build.tcl                 Makes the project and the bitstream
    program.tcl               Loads build/top.bit onto the board

  host/
    lib/                      pyserial, used by replay.py (nothing to install)
    make_font.py              Makes font_5x7.mem
    replay.py                 Sends a day of prices to the board
    fetch_prices.py           Downloads more days from Alpaca (needs API keys)
    README.md                 How to get Alpaca keys and use fetch_prices.py
    .env.example              Copy to .env and fill in your Alpaca keys
    data/2025-06-12.csv       One trading day, one price per second


Module Hierarchy
----------------
  top
  |-- tick_gen        (u_tick_1hz, u_tick_fast)
  |-- clock           (u_clock)
  |-- market_status   (u_market_status)
  |-- uart_rx         (u_uart_rx)
  |-- packet_parser   (u_packet_parser)
  |-- price_store     (u_price_store)
  |-- trade_controls  (u_trade_controls)
  |-- keyboard        (u_keyboard)
  |-- order_entry     (u_order_entry)
  |-- portfolio       (u_portfolio)
  |-- day_change      (u_day_change)
  |   `-- udiv        (u_div)
  |-- v11_dashboard   (u_v11_dashboard)
  |   `-- bin_to_bcd  (price digits)
  |-- vga_sync        (u_vga_sync)
  |-- chart_history   (u_chart_hist)
  |-- chart_view      (u_chart_view)
  |   `-- udiv        (dv0)
  |-- bin_to_bcd      (u_bcd_h, u_bcd_m, u_bcd_s)
  `-- seven_seg       (u_seven_seg)

Inputs
------
  USB-UART   Price and time packets from host/replay.py
  CPU RESET  Reset (the board also resets itself after programming)
  BTNC       Next chart time range
  Keyboard   Keys 1 / 2 / 3 pick the index (SPY / QQQ / DIA); left / right
             arrows step the chart time range (1m 5m 30m 1h 5h 1D). Plain wired
             USB keyboard in the USB HOST port. Keypad 4 / 6 also step it.
             B or S, the dollar amount, Enter: buy or sell. Esc cancels.
  SW1-0      Also pick the chart: 0 SPY, 1 QQQ, 2 or 3 DIA (last change wins)
  SW11-2     Order dollars minus 1 (all off = $1)
  SW15       Raise to buy the index on the chart
  SW12       Raise to sell it
  SW13       Demo mode: the clock runs 60 times faster
  SW14       7-segment display shows the countdown, not the clock

Outputs
-------
  VGA        Rad's V11 screen: New York time, market status, countdown,
             the three prices and their change since the open, a chart of
             the selected index with price labels, the account, holdings
  7-seg      HH.MM.SS (or the countdown when SW14 is on)
  LED0       Market open
  LED2-1     Market state (0 closed, 1 opens soon, 2 open, 3 closing)
  LED4       Last packet had an error
  LED15-8    Last keyboard code (right arrow 74, left 6B, key 1 16).
             If a key does nothing, this shows what the board got.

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
  Quick way (Windows, with Vivado and Python 3.9 or newer installed):
  a. Unzip this folder somewhere with no spaces in the path,
     for example C:\ec311-dashboard.
  b. Plug the board into PROG/UART and turn it on.
  c. Double-click vivado\build_and_program.bat. It builds the
     bitstream and programs the board (5 to 10 minutes).
     Or double-click vivado\open_in_vivado.bat to open the project
     and click Generate Bitstream yourself.
  d. Double-click send_prices.bat. Type the board's COM port when it
     asks. Then go to step 9 below.

  Load it in Vivado by hand:
  1. Create Project > RTL Project. Part: xc7a100tcsg324-1
     (Nexys A7-100T).
  2. Add Sources > design sources: every file in DesignSources/,
     including font_5x7.mem. Without it the screen has no text.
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
       py host\replay.py --list-ports
  8. Use the board's COM port ("USB Serial Port"; if the first one
     does nothing, try the other):
       py host\replay.py host\data\2025-06-12.csv --port COM4 --start 09:29:50
  9. The clock jumps to 09:29:50 THU. At 09:30:00 the prices change
     to about SPY $600.06, QQQ $530.90, DIA $428.18, then change about
     every second. LED4 stays off. Ctrl+C stops it.
     --speed 10 plays 10 seconds of data each second.
     If the COM port is busy, close the Vivado Hardware Manager.

  More trading days (optional):
  10. Get free Alpaca paper-trading keys (host\README.md, step 1).
      Copy host\.env.example to host\.env and paste the keys in.
  11. py host\fetch_prices.py 2025-06-13
      This makes host\data\2025-06-13.csv. Replay it like step 8.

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
  chart_history keeps each minute's close in block RAM. chart_view
  works out the pixel rows for all 390 columns between frames, scaled
  to the day's low and high, so drawing a pixel is only a compare.

Running the Simulations
-----------------------
  make test        (Icarus Verilog)
