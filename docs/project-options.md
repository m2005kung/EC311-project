# Project Options

The team is choosing between two ideas. Delete the losing option from this file after the decision, and move the winner into the README overview.

---

## Option A: Market Clock and Trading Dashboard

A New York market clock and a simple paper-trading game on the FPGA. The board shows index prices, and the user buys, sells, or holds with the board controls. The board tracks cash, holdings, and total portfolio value.

### Required Features

| Feature | Expected behavior |
|---|---|
| New York clock | Shows current Eastern time, updated every second |
| Market countdown | Shows time until open (9:30 am) or close (4:00 pm) |
| Market status | OPEN, CLOSED, or OPENS SOON |
| Three markets | Switch between S&P 500, NASDAQ, and Dow Jones |
| Market prices | Update automatically from a data feed |
| Buy | Buy a selected amount of an asset |
| Sell | Sell some or all of a holding |
| Available cash | Goes down on a buy, goes up on a sell |
| Holdings | Number of units owned for each asset |
| Portfolio value | Cash plus market value of holdings |
| Profit/loss | Dollar and percent change from starting capital |
| Fast buy | Preset quantities for quick trades |
| Trade validation | Blocks a buy without enough cash, and blocks overselling |

### Candidate Modules

- `clock` — time of day, market countdown, market status
- `uart_rx` — receives price data from the host
- `price_store` — holds the latest price for each index
- `portfolio` — cash, holdings, trade validation, portfolio value, profit/loss
- `vga_*` — screen output (clock, prices, portfolio)
- `seven_seg` — optional clock output on the 7-segment display
- `debounce` — clean button inputs
- `host/` Python script — reads price data and sends it over UART

### Design Decisions

- **Data source:** use historical data, not a live feed. A live feed needs a paid broker account, and no live data exists while the market is closed. Target resolution is one price for each second or finer.
- **Display:** VGA output. The 7-segment display can show the clock. Decide if all data fits on one screen, or if the views must alternate.

### Open Questions and Risks

- Which free data source gives per-second prices? Some free sources give only one price every 30 to 60 seconds.
- **Decimal prices:** the FPGA has no native floating-point math. Plan: send prices as fixed-point integers (for example, price in cents).
- **Stream reliability:** a continuous stream from Python can stall or lose sync during a demo. Plan: use a fixed-size packet with a start byte, so the receiver can resync. The host sends at a fixed rate, so the buffer does not overflow.
- **Trading logic:** if the design includes an automatic trading algorithm, define the buy and sell rule first. This part is the least defined.
- **Scope:** most of the work must stay in the Verilog logic, not in the data handling.

---

## Option B: Morse Code Translator

The user taps Morse code on a push button. The FPGA decodes the dots and dashes into ASCII characters and shows the text. The course handout lists this idea as an example project.

### Design Steps

1. **Debounce and duration counter.** Clean the button signal. Count how long the button stays down. A short press (for example, under 200 ms) is a dot. A long press is a dash.
2. **Shift register.** Shift each dot (0) or dash (1) into a 4- or 5-bit register, and count the symbols. Example: `A` is `.-`, stored as `01`.
3. **Gap detection.** A medium pause (for example, over 400 ms) ends a character. A long pause (for example, over 1 s) adds a space (`0x20`).
4. **Lookup table.** A combinational `case` statement maps each sequence to ASCII. Examples: `01` (`.-`) to `A` (`0x41`), `1000` (`-...`) to `B` (`0x42`), `1010` (`-.-.`) to `C` (`0x43`).
5. **UART transmitter.** Send each decoded ASCII byte to the host. A serial terminal (for example, PuTTY) shows the text.

### Candidate Modules

- `debounce`
- `press_timer` — measures press and gap durations
- `morse_shift_reg`
- `morse_decoder` — the lookup table
- `uart_tx`
- `vga_*` — optional on-board text display

### Possible Extras

- Show the decoded text on a VGA screen.
- Store and replay the last sentence.
- Type into a document on the host in real time.
- Encode mode: the host sends text, and the board blinks it as Morse code.

---

## Shared Building Blocks

Both options need these modules. Work on them can start before the decision:

- `debounce` — button debouncer
- A UART module (`uart_rx` for Option A, `uart_tx` for Option B)
- A clock divider or tick generator
