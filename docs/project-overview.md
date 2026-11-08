# Project Overview: Wall Street Trading Clock and Market Dashboard

## Summary

A New York market clock and a paper-trading game on the FPGA. The board shows the time, the market status, and live prices for three indexes. The user buys, sells, or holds with the board controls. The board tracks cash, holdings, and total portfolio value as prices change.

A Python script on the host computer sends price data to the board over UART. The board shows the results on a VGA screen.

## General Idea

- When the market is closed, count down to the next open (9:30 am Eastern).
- When the market is open, show the price of each index from an outside data source.
- When less than one hour of trading is left, count down to the close (4:00 pm Eastern).
- When the market is closed, show the last price (the overnight price) frozen on screen.
- Give a buy and a sell option for each index.
- Start the user with a fixed amount of cash (for example, $100) and track profit or loss from that amount.

## Required Features

| Feature | Expected behavior |
|---|---|
| New York clock | Shows current Eastern time, updated every second |
| Market countdown | Shows time until opening/closing |
| Market status | OPEN, CLOSED, or OPENS SOON |
| Three markets | Switch between S&P 500, NASDAQ, and Dow Jones |
| Market prices | Update automatically from a data feed |
| Buy | Purchase a selected amount of an asset |
| Sell | Sell some or all of an existing holding |
| Available cash | Decreases when buying, increases when selling |
| Holdings | Tracks how many units of each asset are owned |
| Portfolio value | Cash plus current market value of holdings |
| Profit/loss | Dollar and percentage change from starting capital |
| Fast buy | Preset quantities for quick trades |
| Trade validation | Prevents buying without sufficient cash or overselling |

## Workflow

### Clock

- Run a clock on the FPGA that keeps Eastern time.
- Use it to drive the market status and the countdowns to 9:30 am and 4:00 pm.
- Show it as one part of the display (VGA, and optionally the 7-segment display).

### Market Prices

- Get Dow Jones, S&P 500, and NASDAQ prices with a Python script, and send them to the board over UART.
- Update the shown price at each new data point while the market is open.
- Freeze the overnight price while the market is closed.
- Let the user switch between the indexes.

### Buy / Sell / Hold

- Give a buy and a sell option for each index (three or more).
- Show the total the user has: cash plus each holding times its current price.
- Use the same buy and sell logic for every index. Switching the index only changes which holding it acts on.

## Planned Modules

| Module | Job |
|---|---|
| `clock` | Time of day, market status, countdowns |
| `uart_rx` | Receives price packets from the host |
| `price_store` | Holds the latest price for each index |
| `portfolio` | Cash, holdings, trade validation, portfolio value, profit/loss |
| `vga_*` | Screen output: clock, prices, portfolio |
| `seven_seg` | Optional clock output on the 7-segment display |
| `debounce` | Clean button inputs |
| `strategy` | Stretch goal: automatic buy and sell signals (see below) |
| `host/` Python script | Reads price data and sends it over UART |

## Stretch Goal: Automated Trading

Start this only after the core features work (clock, UART, prices, portfolio, VGA).

**Strategy: moving-average crossover.**

1. Keep two running averages of the price: a short one (for example, the last 8 prices) and a long one (the last 32).
2. When the short average goes above the long average, buy.
3. When the short average goes below the long average, sell.

**Hardware design:**

- Each average is a running sum over a shift register. The window sizes are powers of 2, so the divide is a bit shift.
- Comparators and a small state machine make the buy and sell decisions.
- The `strategy` module sends the same buy and sell pulses as the buttons. The `portfolio` module and its trade validation stay the same.
- A board switch selects manual or automatic mode. The screen shows the last automatic action.

**Demo:** run the strategy and buy-and-hold on the same historical data, and compare the profit or loss of each.

**Testing:** historical data is fixed, so a testbench can check that each trade happens at the expected time.

**Out of scope:** more than one strategy, and machine learning. The prices arrive about one time each second, so present this as a hardware trading strategy, not as high-frequency trading.

## Design Decisions

- **Data source:** replay historical data, not a live feed. A live feed needs a paid broker account, and no live data exists while the market is closed. The target is one price for each second or finer.
- **Display:** VGA output. The 7-segment display can also show the clock.
- **Prices as integers:** the FPGA has no native floating-point math. Send and store each price as a whole number of cents (fixed point).

## Open Questions and Risks

- **Data source:** which free source gives per-second prices? Some free sources give only one price every 30 to 60 seconds.
- **Stream reliability:** a continuous stream from Python can stall or lose sync during a demo. Plan: send fixed-size packets that start with a marker byte, so the receiver can find the next packet after an error. Send at a fixed rate, so the buffer does not overflow.
- **Screen layout:** decide if all the data fits on one screen, or if the views must alternate.
- **Automatic trading:** the stretch goal above defines one rule. Confirm the window sizes after the data rate is known.
- **Scope:** keep most of the work in the Verilog logic, not in the data handling.

## Alternative Considered

**Morse code translator:** the user taps dots and dashes on a button, and the FPGA decodes them to ASCII text. The design used a debouncer, a press timer, a shift register, a lookup table, and a UART transmitter. The team chose the trading dashboard instead.
