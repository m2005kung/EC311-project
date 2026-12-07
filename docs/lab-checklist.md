# Lab Checklist: Build, Program, and Replay Data

Steps to run the market display on the Nexys A7 from a Windows lab computer. This version has the clock, the market status, the VGA screen with a price chart, the 7-segment clock, the price feed, keyboard chart selection, and paper trading.

Time: about 20 minutes, most of it waiting for the build.

## Before You Go

- [ ] **Bring the price data.** The CSV files are not on GitHub. Copy `host/data/2025-06-12.csv` (or another day) to a USB stick, cloud drive, or email. Another way is to download it in the lab (step 4) with your Alpaca keys.
- [ ] Bring: the Nexys A7, its USB cable, and a VGA cable. Some lab monitors need a VGA cable or adapter.

## 1. Get the Code (2 min)

On GitHub, open the repo, switch to the **`matthew`** branch, then **Code > Download ZIP**. Unzip it somewhere with a short path and **no spaces**, for example `C:\EC311-project`.

If the lab PC has git:

```
git clone -b matthew https://github.com/m2005kung/EC311-project.git C:\EC311-project
```

## 2. Build and Program (10 min)

The board needs one file: the bitstream `build/top.bit`. Only Vivado can make it from the source files (`src/*.v`, all the `src/*.mem` files, and `constraints/nexys_a7.xdc`). Pick one way:

**A. Lab 3 way (zip).** On the Mac, run `make package`. It makes `build/ec311-dashboard.zip` in the Lab 3 layout (`DesignSources/`, `SimSources/`, `constraints/`, `README.txt`, plus `host/replay.py` and one day of data). Unzip it on the lab PC and follow **How to Use** in its `README.txt`: make an RTL project for `xc7a100tcsg324-1`, add `DesignSources/` (including all the `.mem` files) and `constraints/nexys_a7.xdc`, then Generate Bitstream and Program Device.

**B. Double-click.** Turn the board on and plug in the USB cable. In File Explorer, open the repo's `vivado` folder and double-click **`build_and_program.bat`**. It builds `build/top.bit` (5-10 min), asks you to press a key, then programs the board.

**C. Vivado window.** Double-click **`vivado\open_in_vivado.bat`**. It makes the project and opens it in Vivado. Then click **Generate Bitstream** (left panel, bottom). When it finishes, click **Open Hardware Manager > Open Target > Auto Connect > Program Device**, and pick `build/vivado/ec311_dashboard.runs/impl_1/top.bit`.

**D. Tcl Console.** In Vivado's Tcl Console (forward slashes in the path):
```
cd C:/EC311-project
source vivado/build.tcl
source vivado/program.tcl
```

If the `.bat` files say Vivado was not found, use A, C, or D.

If the build prints **Timing: FAILED**, still try the bitstream. It will probably work. Save `build/timing.txt` so we can look at it later.

The board forgets the design when it loses power. After a power-off, program it again (`source vivado/program.tcl`, or Program Device in the Hardware Manager). You don't need to rebuild.

**Copy `build/top.bit` to a USB stick or cloud drive.** With it, you can program the board again later without building.

## 3. Check the Board Without Data

Right after programming, before you send any data:

| Where | What you should see |
|---|---|
| 7-segment display | `09.29.50`, counting up each second |
| Screen | `WALL STREET TRADING CLOCK`, `NEW YORK 09:29:50 MON`, `MARKET: OPENS SOON`, and three placeholder prices ($6,000.00, $20,000.00, $45,000.00) |
| After 10 seconds | `MARKET: OPEN` in green, LED 0 on, `CLOSES IN 06:29:59` counting down |
| CPU RESET button | The clock goes back to 09:29:50 |
| SW14 on | The 7-segment display shows the countdown instead of the clock |
| SW13 on | The clock runs 60 times faster (only without the data feed) |
| ← / → keys, or BTNC (with data) | The chart's time range: 1m, 5m, 30m, 1h, 5h, 1D |
| SW1-SW0, or keys 1 / 2 / 3 (with data) | The chart switches between SPY, QQQ, and DIA. Use a plain wired USB keyboard in the USB HOST port; keyboards with built-in hubs, wireless dongles, and many gaming keyboards don't work there. |

If all of this works, the clock, the market status, the VGA output, and the 7-segment display work on the hardware.

## 4. Replay Price Data (5 min)

The UART uses the same USB cable. Leave it plugged in.

1. Open a **Command Prompt** in the repo folder. Check for Python:
   ```
   cd C:\EC311-project
   py --version
   ```
   If `py` is not found, try `python --version`. Use whichever works in place of `py` below.
2. Install pyserial (one time, no admin needed):
   ```
   py -m pip install --user pyserial
   ```
3. Put the CSV in `host\data\`, for example `C:\EC311-project\host\data\2025-06-12.csv`.

   To download it here instead, make `host\.env` with your keys (see `host/README.md`), then run `py host\fetch_prices.py 2025-06-12`. This takes about 3 minutes.
4. Find the board's port:
   ```
   py host\replay.py --list-ports
   ```
   It is a **COM** port, usually listed as "USB Serial Port". The board shows two; if the first doesn't work, try the other.
5. Start the replay:
   ```
   py host\replay.py 2025-06-12 --port COM4 --start 09:29:50
   ```
   Use your COM number. Press **Ctrl+C** to stop.

What you should see:
- The clock jumps to `09:29:50 THU` (June 12, 2025 was a Thursday).
- At 09:30:00 the market opens, and the prices change to about **SPY $600.06, QQQ $530.90, DIA $428.18**. After that they change about every second.
- LED 4 stays **off**. LED 4 on means packets are arriving damaged.
- The command prompt prints the same prices the board shows.

To play faster, add `--speed 10` (10 seconds of data each second). Leave SW13 off during a replay.

## If Something Goes Wrong

| Problem | Try this |
|---|---|
| `build.tcl` cannot find files | The `cd` path is wrong. Use forward slashes and check that `vivado/build.tcl` is inside that folder. |
| Monitor says "no signal" | Check the VGA cable and the monitor's input source. Program the board again. |
| Monitor has a signal but the screen is black | A `.mem` file did not load. Check that the four `v11_*.mem` files are in Design Sources. The build script adds them automatically. |
| `--list-ports` shows nothing | Check the cable and the power switch. Unplug the cable and plug it back in. |
| "Could not open COM4" | Another program is using the port (a serial monitor, or a second `replay.py`). Close it. |
| Prices do not change and LED 0 is off | The board thinks the market is closed. Start with `--start 09:30:00` or later. |
| Prices do not change and LED 4 is on | Damaged packets. Make sure the port is the board's UART and nothing else is using it. |
| No Python on the lab PC | Ask whether you can install it. Or copy `build/top.bit` to your Mac, plug the board into the Mac, and program it with openFPGALoader (`brew install openfpgaloader`; find the board name with `openFPGALoader --list-boards`). Then run `replay.py` on the Mac. |

## What This Version Has

The clock, the price feed, and the screen with a chart of one index. It also has paper trading: set the dollar amount minus one on SW11-SW2, raise SW15 to buy or SW12 to sell the index on the chart. The account starts at $10,000.00. The chart has a 16-column moving average. Strategies are not in this version.
