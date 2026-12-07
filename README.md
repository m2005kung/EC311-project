# EC311 FPGA Project

> **Screen:** the VGA shows Rad's V11 dashboard design with live data: clock, market status, prices, the chart of the selected index with a 16-column moving average, the paper-trading account, and holdings. See [CHANGES_V11.md](CHANGES_V11.md).

**Wall Street Trading Clock and Market Dashboard.** FPGA final project for EC 311 (Introduction to Digital Logic Design), Fall 2026.

## Team Members

| Name | GitHub |
|---|---|
| Caleb | [css-pezn](https://github.com/css-pezn) |
| Dylan | [dsharma21](https://github.com/dsharma21) |
| Lincoln | [lincnchn](https://github.com/lincnchn) |
| Matthew | [m2005kung](https://github.com/m2005kung) |
| Radomir | [radomir-bu](https://github.com/radomir-bu) |

## Demo Video

TBD. Add the link here before the final deadline (12/9 midnight). The course posts the video to its YouTube page, so keep it professional and copyright-free.

## Project Overview

A New York market clock and price dashboard on the FPGA. A Python script on the host computer replays a trading day of SPY, QQQ, and DIA prices (ETFs that follow the S&P 500, NASDAQ-100, and Dow) to the board over UART. The board shows the time, the market status and countdown, the three prices, and a chart of one index on a VGA monitor, and the time on the 7-segment display. The VGA display also shows the paper-trading account (paper trading by Dylan).

Full plan, feature list, and open questions: [docs/project-overview.md](docs/project-overview.md)

TBD. Add one example of real-life use (the presentation needs one too).

## Paper Trading

The account starts with $10,000.00. Set the top-level 64-bit
`INITIAL_CASH_CENTS` parameter to change the starting balance in integer cents.
CPU RESET and power cycling restore that balance and clear all positions.

| Switches | Action |
|---|---|
| Keys 1 / 2 / 3, or SW1–0 | Select SPY, QQQ, or DIA for both the order and the chart (USB keyboard, or switches 00 / 01 / 10 or 11; whichever changed last wins) |
| B or S, amount, Enter | Type a buy or sell order in whole dollars, up to $16,383 (Backspace deletes a digit, Esc cancels) |
| SW11–2 | Set the whole-dollar order amount minus one. All off gives $1, all on gives $1,024 |
| SW15 | Raise to buy |
| ← / → keys, or BTNC | Chart time range: 1m, 5m, 30m, 1h, 5h, 1D (starts on 1D; BTNC steps right) |
| SW12 | Raise to sell |
| SW13 | Demo clock |
| SW14 | Seven-segment countdown display |

Set the stock and dollar amount first and allow about 20 ms for each switch setting
to settle. Lower the action switch before raising it again. Holding it high
submits one order, and raising both action switches together rejects the order.

Orders fill for the selected dollar amount using fractional shares at the latest stored price.
For a $300 order, set SW11–2 to binary `0100101011` (299). The market must be open
and a nonzero UART quote must have been stored for the selected stock since reset.
A zero quote invalidates the previous quote, and the host is responsible for
quote freshness. Prices stay frozen while the market is closed. An order accepted
on the same edge as a quote update uses the previously stored quote.

The board rejects the entire order if a buy exceeds available cash or a sell
exceeds shares owned in the selected stock. Buying Power is available cash.
Total Value adds cash and the current market value of all holdings. The screen
also shows shares held, order dollar amount, and the last order result. This is
paper trading with no brokerage connection, fees, margin, or persistent storage.

Run `make test` with Icarus Verilog to simulate the design. Vivado synthesis,
implementation timing, bitstream generation, and physical-board operation
still require validation.

## How to Run

Step-by-step for the lab (Windows + Vivado): [docs/lab-checklist.md](docs/lab-checklist.md). Short version:

1. In the Vivado Tcl Console: `cd C:/path/to/EC311-project`, then `source vivado/build.tcl`. This makes the project and `build/top.bit`.
2. Turn on the board, then `source vivado/program.tcl`.
3. Send prices: `py host\replay.py 2025-06-12 --port COM4` (see [host/README.md](host/README.md)).

To make the project by hand instead: part `xc7a100tcsg324-1`; add every file in `src/` (including all the `.mem` files) as design sources and `constraints/nexys_a7.xdc` as the constraint; the top module is `top`.

### Which Tool Should I Use?

| | Windows | Mac | Linux |
|---|---|---|---|
| Vivado (build, program the board, simulate) | Yes | **No** | Yes |
| Icarus Verilog (simulate only) | Yes | Yes | Yes |
| `make sim` as written | Not by default (no `make`) | Yes | Yes |

- **Windows or Linux:** use Vivado for everything. The Vivado simulator runs the testbenches, so Icarus is optional.
- **Mac:** use Icarus to write and test Verilog. To build the bitstream and program the board, use Vivado on a Windows or Linux machine (a lab computer, a teammate's laptop, or a virtual machine).

### Simulation with Icarus Verilog (optional)

Mac or Linux:

```sh
brew install icarus-verilog    # one time (Mac); on Linux: sudo apt install iverilog
make test                      # runs every testbench
make sim TB=example_tb         # compiles src/*.v + testbenches/example_tb.v, then runs it
```

Windows (install Icarus from https://bleyer.org/icarus/, then run in PowerShell):

```powershell
iverilog -g2012 -o example_tb.vvp -s example_tb (Get-ChildItem src\*.v).FullName testbenches\example_tb.v
vvp example_tb.vvp
```

## Code Structure

```
.
├── README.md          # this file (required at the top level)
├── <slides>.pptx      # final presentation (required at the top level)
├── src/               # all Verilog design code
├── testbenches/       # all Verilog testbenches
├── constraints/       # all constraint files (.xdc)
├── host/              # scripts that run on the host computer (Python)
├── vivado/            # build.tcl (project + bitstream) and program.tcl
└── docs/              # project overview, course requirements, notes
```

Block diagram, packet format, and board controls: [docs/architecture.md](docs/architecture.md)

| Module | What it does |
|---|---|
| `top` | Connects every module to the board pins |
| `tick_gen` | 1 Hz tick (and the 60 Hz demo tick) |
| `clock` | Eastern time and day of the week |
| `market_status` | Market state and the countdown to the open or close |
| `uart_rx` | Receives bytes from the host computer |
| `packet_parser` | Turns bytes into price and time packets |
| `price_store` | Latest price of each index; frozen while the market is closed |
| `chart_history` | Each minute's close (whole day) and each second's price (last 34 minutes) for each index |
| `chart_view` | Draws the price line of the selected index for the chosen time range, scaled to that window, and a 16-column moving average |
| `udiv` | Divider (chart scale) |
| `keyboard` | USB keyboard: keys 1 / 2 / 3 pick the index, ← / → the time range |
| `trade_controls` | Debounced trading switches: stock, dollar amount, buy and sell |
| `order_entry` | Typed orders: B or S, dollar amount, Enter |
| `portfolio` | Paper-trading account: cash, shares, total value, order checks |
| `v11_dashboard` | The screen (Rad's V11 design): drawn boxes and lines, standard 5x7 text, live clock, prices, account, and holdings |
| `bin_to_bcd` | Binary to decimal digits for the displays |
| `seven_seg` | 7-segment display driver |
| `vga_sync` | 640x480 VGA timing |

Each module is in `src/<module>.v`, and its testbench is `testbenches/<module>_tb.v`. The constraint file is `constraints/nexys_a7.xdc`.

## Other Notes

- Downloading price data for the demo: [host/README.md](host/README.md)
- Course requirements and deadlines: [docs/requirements.md](docs/requirements.md)
- How the team works in this repo: [CONTRIBUTING.md](CONTRIBUTING.md)
- If the project uses material from the course YouTube page, say so clearly here.
