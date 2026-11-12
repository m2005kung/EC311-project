# EC311 FPGA Project

**Wall Street Trading Clock and Market Dashboard.** FPGA final project for EC 311 (Introduction to Digital Logic Design), Fall 2026.

## Team Members

| Name | GitHub |
|---|---|
| Caleb | |
| Dylan | [dsharma21](https://github.com/dsharma21) |
| Lincoln | [lincnchn](https://github.com/lincnchn) |
| Matthew | [m2005kung](https://github.com/m2005kung) |
| Radomir | [radomir-bu](https://github.com/radomir-bu) |

## Demo Video

TBD. Add the link here before the final deadline (12/9 midnight). The course posts the video to its YouTube page, so keep it professional and copyright-free.

## Project Overview

A New York market clock and a paper-trading game on the FPGA. The board shows the time, the market status, and prices for the S&P 500, NASDAQ, and Dow Jones. The user buys, sells, or holds with the board controls. The board tracks cash, holdings, portfolio value, and profit or loss as prices change. A Python script on the host computer sends price data to the board over UART.

Full plan, feature list, and open questions: [docs/project-overview.md](docs/project-overview.md)

TBD. Add one example of real-life use (the presentation needs one too).

## How to Run

Step-by-step for the lab (Windows + Vivado): [docs/lab-checklist.md](docs/lab-checklist.md). Short version:

1. In the Vivado Tcl Console: `cd C:/path/to/EC311-project`, then `source vivado/build.tcl`. This makes the project and `build/top.bit`.
2. Turn on the board, then `source vivado/program.tcl`.
3. Send prices: `py host\replay.py 2025-06-12 --port COM4` (see [host/README.md](host/README.md)).

To make the project by hand instead: part `xc7a100tcsg324-1`; add every file in `src/` (including `font_8x16.mem`) as design sources and `constraints/nexys_a7.xdc` as the constraint; the top module is `top`.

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
| `debounce` | Cleans the button inputs |
| `clock` | Eastern time and day of the week |
| `market_status` | Market state and the countdown to the open or close |
| `uart_rx` | Receives bytes from the host computer |
| `packet_parser` | Turns bytes into price and time packets |
| `price_store` | Latest price of each index; frozen while the market is closed |
| `ui_ctrl` | Index select, quantity presets, manual or automatic trades |
| `portfolio` | Cash, holdings, and trade validation |
| `portfolio_value` | Total value and profit/loss |
| `strategy` | Stretch goal: automatic moving-average trades |
| `bin_to_bcd` | Binary to decimal digits for the displays |
| `seven_seg` | 7-segment display driver |
| `vga_sync` | 640x480 VGA timing |
| `vga_text` | Draws the 80 x 30 text grid |
| `font_rom` | Character bitmaps |
| `screen_layout` | What text goes where on the screen |
| `chart_history` | Per-minute prices, 5-minute candles, MA16, and Bollinger bands for each index |
| `chart_view` | Draws the chart of the selected index, with the overlays |
| `isqrt` | Square root (standard deviation for the bands) |
| `udiv` | Divider (chart scale) |

Each module is in `src/<module>.v`, and its testbench is `testbenches/<module>_tb.v`. The constraint file is `constraints/nexys_a7.xdc`.

## Other Notes

- Downloading price data for the demo: [host/README.md](host/README.md)
- Course requirements and deadlines: [docs/requirements.md](docs/requirements.md)
- How the team works in this repo: [CONTRIBUTING.md](CONTRIBUTING.md)
- If the project uses material from the course YouTube page, say so clearly here.
