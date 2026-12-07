# Lab Checklist: Build, Program, and Replay Data

Steps to run the dashboard on the Nexys A7 from a Windows lab computer. Time: about 20 minutes, most of it waiting for the build.

## Before You Go

- [ ] **Bring the price data.** The CSV files are not on GitHub. Copy `host/data/2025-06-12.csv` (or another day) to a USB stick or cloud drive, or download it in the lab (step 4) with your Alpaca keys.
- [ ] Bring the Nexys A7, its USB cable, a VGA cable, and a plain wired USB keyboard.

## 1. Get the Code

On GitHub, click **Code > Download ZIP** and unzip it to a short path with **no spaces**, for example `C:\EC311-project`. Or:

```
git clone https://github.com/m2005kung/EC311-project.git C:\EC311-project
```

## 2. Build and Program (10 min)

Turn the board on and plug in the USB cable. Pick one way:

- **Double-click:** `vivado\build_and_program.bat`. It builds `build/top.bit`, asks you to press a key, then programs the board.
- **Vivado window:** double-click `vivado\open_in_vivado.bat`, click **Generate Bitstream**, then **Open Hardware Manager > Open Target > Auto Connect > Program Device**.
- **Tcl Console** (forward slashes in the path):
  ```
  cd C:/EC311-project
  source vivado/build.tcl
  source vivado/program.tcl
  ```
- **Lab 3 zip:** on a Mac, `make package` makes `build/ec311-dashboard.zip`. Follow the `README.txt` inside it.

The board forgets the design when it loses power. Program it again with `source vivado/program.tcl`; you don't need to rebuild. Copy `build/top.bit` to a USB stick so you can program the board later without building.

## 3. Check the Board Without Data

| Check | What you should see |
|---|---|
| 7-segment display | `09.29.50`, counting up each second |
| After 10 seconds | The market opens: LED 0 on, the countdown to the 4:00 pm close starts |
| CPU RESET | The clock goes back to 09:29:50 |
| SW14 on | The 7-segment display shows the countdown |
| SW13 on | The clock runs 60 times faster |

## 4. Replay Price Data (5 min)

Leave the USB cable plugged in; the UART uses it. In a **Command Prompt** in the repo folder (use `python` if `py` is not found; pyserial is included in `host\lib`):

1. Put the CSV in `host\data\`. To download it here instead, make `host\.env` with your keys (see [host/README.md](../host/README.md)) and run `py host\fetch_prices.py 2025-06-12` (about 3 minutes).
2. Find the board's port: `py host\replay.py --list-ports`. The board shows two COM ports; if the first doesn't work, try the other.
3. Start the replay: `py host\replay.py 2025-06-12 --port COM4 --start 09:29:50`. Press **Ctrl+C** to stop.

At 09:30:00 the market opens and the prices change about every second. LED 4 stays off (on means damaged packets). Add `--speed 10` to play faster, and leave SW13 off during a replay.

## If Something Goes Wrong

| Problem | Try this |
|---|---|
| `build.tcl` cannot find files | The `cd` path is wrong. Use forward slashes. |
| `.bat` says Vivado was not found | Use the Tcl Console way. |
| Monitor says "no signal" | Check the VGA cable and the monitor's input. Program the board again. |
| Screen has a signal but no text | `src/font_5x7.mem` did not load. Check that it is in Design Sources. |
| "Could not open COM4" | Another program is using the port. Close it. |
| Prices do not change, LED 0 off | The board thinks the market is closed. Use `--start 09:30:00` or later. |
| Prices do not change, LED 4 on | Damaged packets. Check that the port is the board's UART. |
| Keyboard does nothing | Use a plain wired keyboard in the USB HOST port. Keyboards with hubs or wireless dongles don't work. |
