# Wall Street Trading Clock and Hardware Paper-Trading Terminal
**Team Name: Clocked**  
Caleb Stevens, Dylan Sharma, Lincoln Chan, Matthew Kung, Radomir Bryzgalov  

A real-time FPGA market terminal and paper-trading engine featuring live UART market data streaming, multi-timeframe price charting, and a custom 640x480 VGA dashboard rendered entirely in Verilog without a soft-core processor. The Nexys A7 ingests historical SPY, QQQ, and DIA price ticks from a Python host to track NYSE market hours, dynamically scale intraday charts, and execute fractional-share buy/sell orders via physical switches and a USB keyboard. Validated through automated Icarus Verilog testbenches and Vivado hardware synthesis, the system delivers low-latency visual telemetry alongside a live 7-segment market countdown.  

Slides: [EC311_Project_Presentation.pptx](EC311_Project_Presentation.pptx)
## Demo Video

Video: [EC311 Final Project Demo Video](https://drive.google.com/file/d/19m3cHTbshDvC4g2m9t8CZBzYsmJi0vHN/view?usp=sharing)

## How to Run

You need a Nexys A7-100T, Vivado, and Python 3.9 or newer. Put the repo in a path with no spaces, for example `C:\EC311-project`.

1. In the Vivado Tcl Console: `cd C:/EC311-project`, then `source vivado/build.tcl`. This makes `build/top.bit`. (Or double-click `vivado\build_and_program.bat`, which does steps 1 and 2.)
2. Turn on the board, then `source vivado/program.tcl`. The board forgets the design at power-off; program it again, no rebuild needed.
3. Send prices: `py host\replay.py 2025-06-12 --port COM4 --start 09:29:50`. `py host\replay.py --list-ports` finds the port. To download price data and see all the options, read [host/README.md](host/README.md).

After programming, the clock shows 09:29:50 and the market opens 10 seconds later (LED 0 on). With the replay running, prices change about every second.

To make the project by hand: part `xc7a100tcsg324-1`, add every file in `src/` (including `font_5x7.mem`) as design sources and `constraints/nexys_a7.xdc` as the constraint. The top module is `top`.

To run the testbenches with Icarus Verilog: `make test` (all) or `make sim TB=clock_tb` (one).

| Control | Action |
|---|---|
| Keys 1 / 2 / 3, or SW1–0 | Select SPY, QQQ, or DIA for the chart and for orders |
| B or S, amount, Enter | Type a buy or sell order in whole dollars (Backspace deletes, Esc cancels) |
| SW11–2, then SW15 / SW12 | Order amount in dollars minus one, then raise to buy / sell |
| ← / → keys, or BTNC | Chart time range: 1m, 5m, 30m, 1h, 5h, 1D |
| SW13 | Demo clock (60x speed, without the data feed) |
| SW14 | 7-segment shows the countdown in place of the clock |
| CPU RESET | Restart the clock and the $10,000.00 account |

### Troubleshooting

| Problem | Try this |
|---|---|
| `build.tcl` cannot find files | The `cd` path is wrong. Use forward slashes. |
| `.bat` says Vivado was not found | Use the Tcl Console. |
| Monitor says "no signal" | Check the VGA cable and the monitor's input. Program the board again. |
| Screen has a signal but no text | `src/font_5x7.mem` did not load. Check that it is in Design Sources. |
| "Could not open COM4" | Another program is using the port. Close it. The board shows two COM ports; try the other one. |
| Prices do not change, LED 0 off | The board thinks the market is closed. Use `--start 09:30:00` or later. |
| Prices do not change, LED 4 on | Damaged packets. Check that the port is the board's UART. |
| Keyboard does nothing | Use a plain wired keyboard in the USB HOST port. Keyboards with hubs or wireless dongles don't work. |

## Code Structure

```
.
├── README.md
├── EC311_Project_Presentation.pptx
├── src/            all Verilog design code
├── testbenches/    all Verilog testbenches (<module>_tb.v)
├── constraints/    nexys_a7.xdc
├── host/           Python: download price data, replay it to the board
├── vivado/         scripts to build and program the board
└── docs/           block diagram, screen mockup
```

Block diagram and UART packet format: [docs/architecture.md](docs/architecture.md)

| Module | What it does |
|---|---|
| `top` | Connects every module to the board pins |
| `tick_gen` | 1 Hz tick (and the 60 Hz demo tick) |
| `clock` | Eastern time and day of the week |
| `market_status` | Market state and the countdown to the open or close |
| `uart_rx` | Receives bytes from the host computer |
| `packet_parser` | Turns bytes into price and time packets |
| `price_store` | Latest price of each index; frozen while the market is closed |
| `day_change` | Each index's change since the open |
| `chart_history` | Each minute's close (whole day) and each second's price (last 34 minutes) |
| `chart_view` | Draws the price line for the chosen time range and a 16-column moving average |
| `udiv` | Divider (chart scale and percent change) |
| `keyboard` | USB keyboard input |
| `order_entry` | Typed orders: B or S, dollar amount, Enter |
| `trade_controls` | Debounced trading switches |
| `portfolio` | Paper-trading account: cash, shares, total value, order checks |
| `v11_dashboard` | Draws the screen (Radomir's V11 design): boxes, lines, 5x7 text, prices, chart, account |
| `bin_to_bcd` | Binary to decimal digits |
| `seven_seg` | 7-segment display driver |
| `vga_sync` | 640x480 VGA timing |

The screen mockup is in [docs/design/](docs/design/). Folder and Verilog style rules: [CONTRIBUTING.md](CONTRIBUTING.md). No material from the course YouTube page was used.


## AI Use:

We mainly worked with Codex and Claude Code through our personal terminals. We provided access to our local files of the project and to our GitHub repo. AI would help with clean merging, matching modules, modifying individual code to align with the rest of the modules when we were working separately on our branches. 
We had access to Chat-GPT Astra 6.2 (High), Claude Fable 5.2 and Claude Opus 5.5. Astra 6.2 High and Fable 5.2 were used for original code generation and complex tasks, and then for smaller changes later on we used Astra 6.0 or Opus 5.5. 

We also used an AI note-taking tool to summarize team meetings, compare the code implementation with our understanding of it, and identify areas that required further development or modification.


## Development Challenges and Lessons Learned
During development, we came across several problems that required us to better understand how the FPGA works and make changes to the generated code.

- We found that data packets sent from Python to the FPGA could get corrupted due to missing or incorrectly received bytes. To address this, we used a checksum to detect and discard corrupted packets.
- We found that some multiplication operations were too complex to complete within one clock cycle. We separated these calculations into multiple stages to meet the timing requirements of the FPGA.
- We realized that storing every second of price data for all three stocks would take up a large amount of FPGA memory. Instead, we stored data by the minute for the entire day and by the second for shorter time ranges.
- We found that calculating chart positions while displaying them could cause timing issues. We used the time between visible VGA frames to perform these calculations before displaying the next frame.
