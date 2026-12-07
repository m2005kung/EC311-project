#!/usr/bin/env python3
"""Replay a day of prices to the FPGA over the USB-UART.

Reads a CSV made by fetch_prices.py and sends packets each second
(see "UART Packet Format" in docs/architecture.md):

    1. a time-sync packet (hh, mm, ss, weekday), so the board's clock
       follows the data
    2. one price packet for each index (0 = SPY, 1 = QQQ, 2 = DIA)

Usage:
    python3 host/replay.py --list-ports                       # find the board
    python3 host/replay.py 2025-06-12 --port /dev/cu.usbserial-XXXX1
    python3 host/replay.py 2025-06-12 --port COM4 --speed 10 --start 09:29:50
    python3 host/replay.py 2025-06-12 --dry-run --stop 09:30:03   # print, no board
    python3 host/replay.py 2025-06-12 --port COM4 --leverage 4     # made-up 4x QQQ

A date means host/data/<date>.csv; a path to a CSV also works.
Needs Python 3.9 or newer. pyserial is included in host/lib.
"""

import argparse
import csv
import sys
import time
from datetime import date, datetime, timedelta
from pathlib import Path

HOST_DIR = Path(__file__).resolve().parent
DATA_DIR = HOST_DIR / "data"

# pyserial comes with the project in host/lib, so nothing has to be installed
for wheel in (HOST_DIR / "lib").glob("pyserial-*.whl"):
    sys.path.append(str(wheel))

START_BYTE = 0xA5
TYPE_TIME = 0x10
BAUD = 115_200
PACKETS_PER_SECOND = 4                                  # 1 time sync + 3 prices
MAX_SPEED = BAUD // (PACKETS_PER_SECOND * 7 * 10)       # 10 bits per byte (8N1) -> 411


# ---------------------------------------------------------------- packets

def packet(pkt_type: int, payload: bytes) -> bytes:
    """7-byte packet: A5, type, 4 payload bytes, XOR checksum of bytes 1-5."""
    assert len(payload) == 4
    body = bytes([pkt_type]) + payload
    checksum = 0
    for b in body:
        checksum ^= b
    return bytes([START_BYTE]) + body + bytes([checksum])


def time_packet(t: datetime) -> bytes:
    return packet(TYPE_TIME, bytes([t.hour, t.minute, t.second, t.weekday()]))


def price_packet(index: int, cents: int) -> bytes:
    if not 0 <= cents < 2 ** 32:
        raise ValueError(f"price {cents} does not fit in 32 bits")
    return packet(index, cents.to_bytes(4, "big"))


# ---------------------------------------------------------------- input

def find_csv(arg: str) -> Path:
    path = Path(arg)
    if not path.suffix:                                 # a date: look in host/data/
        path = DATA_DIR / f"{arg}.csv"
    if not path.exists():
        sys.exit(f"{path} not found. Download it first: python3 host/fetch_prices.py {arg}")
    return path


def load_day(path: Path):
    """Return (session date, {datetime: [cents, cents, cents]}, column names)."""
    try:
        day = date.fromisoformat(path.stem)
    except ValueError:
        sys.exit(f"The file name must be the date, like 2025-06-12.csv (got {path.name}).")
    with path.open(newline="") as f:
        reader = csv.reader(f)
        header = next(reader)
        if header[0] != "time_et" or len(header) < 4:
            sys.exit(f"{path.name} does not look like a fetch_prices.py file.")
        names = [h.removesuffix("_cents").upper() for h in header[1:4]]
        rows = {}
        for line in reader:
            t = datetime.combine(day, datetime.strptime(line[0], "%H:%M:%S").time())
            rows[t] = [int(x) for x in line[1:4]]
    return day, rows, names


def leverage_prices(rows, index: int, factor: float):
    """Turn one column into a made-up leveraged fund. It starts at the day's
    first price and moves `factor` times as much: a 1% rise becomes 4% at 4x.
    The price never goes below 1 cent."""
    times = sorted(rows)
    opening = rows[times[0]][index]
    for t in times:
        cents = rows[t][index]
        rows[t][index] = max(1, round(opening + factor * (cents - opening)))


def parse_hms(day: date, text: str) -> datetime:
    return datetime.combine(day, datetime.strptime(text, "%H:%M:%S").time())


# ---------------------------------------------------------------- output

class DryRun:
    """Prints each packet in hex instead of sending it."""
    def write(self, data: bytes):
        print("  " + " ".join(f"{b:02X}" for b in data))

    def close(self):
        pass


class SerialOut:
    """The board's serial port. If the cable is unplugged, it waits for the
    board to come back and keeps going (the next second resyncs the clock)."""
    def __init__(self, port: str):
        try:
            import serial
        except ImportError:
            sys.exit("pyserial is not installed. Run: pip install pyserial")
        self.serial = serial
        self.port = port
        try:
            self.conn = serial.Serial(port, BAUD, timeout=1)
        except serial.SerialException as err:
            sys.exit(f"Could not open {port}: {err}\nRun with --list-ports to see the ports.")

    def write(self, data: bytes):
        try:
            self.conn.write(data)
        except (self.serial.SerialException, OSError):
            print("\nLost the board (cable unplugged?). Waiting for it to come back...", flush=True)
            try:
                self.conn.close()
            except (self.serial.SerialException, OSError):
                pass
            while True:
                time.sleep(1)
                try:
                    self.conn = self.serial.Serial(self.port, BAUD, timeout=1)
                    break
                except (self.serial.SerialException, OSError):
                    continue
            print("Board is back. Continuing.", flush=True)
            self.conn.write(data)

    def close(self):
        try:
            self.conn.close()
        except (self.serial.SerialException, OSError):
            pass


def list_ports():
    try:
        from serial.tools import list_ports as lp
    except ImportError:
        sys.exit("pyserial is not installed. Run: pip install pyserial")
    ports = list(lp.comports())
    if not ports:
        print("No serial ports found. Is the board plugged in and turned on?")
    for p in ports:
        print(f"{p.device:30s} {p.description}")
    print("\nThe Nexys A7 shows two ports for one cable. The UART is usually the second"
          " one (on a Mac, the name that ends in 1 or B).")


# ---------------------------------------------------------------- main

def main():
    parser = argparse.ArgumentParser(description="Replay a CSV of prices to the FPGA.")
    parser.add_argument("day", nargs="?", help="date (YYYY-MM-DD) or path to a CSV")
    parser.add_argument("--port", help="serial port, for example COM4 or /dev/cu.usbserial-XXXX1")
    parser.add_argument("--speed", type=float, default=1.0,
                        help=f"seconds of data each real second (default 1, max {MAX_SPEED})")
    parser.add_argument("--start", help="start time HH:MM:SS (default: first row). "
                                        "Before 09:30:00, only the clock is sent")
    parser.add_argument("--stop", help="stop time HH:MM:SS (default: last row)")
    parser.add_argument("--leverage", type=float, default=1.0,
                        help="send a made-up leveraged fund in place of one index, "
                             "for example 4 for 4x (default 1, no leverage)")
    parser.add_argument("--ticker", default="QQQ", type=str.upper,
                        help="which index --leverage changes (default QQQ)")
    parser.add_argument("--dry-run", action="store_true", help="print the packets, send nothing")
    parser.add_argument("--out", type=Path, help="write the bytes to a file, send nothing")
    parser.add_argument("--list-ports", action="store_true", help="list serial ports and exit")
    args = parser.parse_args()

    if args.list_ports:
        list_ports()
        return
    if not args.day:
        parser.error("give a date or a CSV path")
    if not (args.port or args.dry_run or args.out):
        parser.error("give --port (or --dry-run or --out). Use --list-ports to find the port")
    if not 0 < args.speed <= MAX_SPEED:
        parser.error(f"--speed must be more than 0 and at most {MAX_SPEED} "
                     f"(the UART cannot send faster)")

    day, rows, names = load_day(find_csv(args.day))
    if args.leverage != 1:
        if args.ticker not in names:
            parser.error(f"--ticker must be one of {', '.join(names)}")
        if args.leverage <= 0:
            parser.error("--leverage must be more than 0")
        index = names.index(args.ticker)
        leverage_prices(rows, index, args.leverage)
        names[index] = f"{names[index]} {args.leverage:g}x"
    first, last = min(rows), max(rows)
    start = parse_hms(day, args.start) if args.start else first
    stop = parse_hms(day, args.stop) if args.stop else last
    if stop < start:
        sys.exit("--stop is before --start.")

    if args.dry_run:
        out = DryRun()
    elif args.out:
        out = args.out.open("wb")
    else:
        out = SerialOut(args.port)

    n_seconds = int((stop - start).total_seconds()) + 1
    real_time = not (args.dry_run or args.out)
    print(f"{day} {day.strftime('%a')}: {start:%H:%M:%S} to {stop:%H:%M:%S}, "
          f"{n_seconds:,} seconds of data at {args.speed:g}x"
          + (f" (about {n_seconds / args.speed / 60:.0f} min)" if real_time else ""))

    t0 = time.monotonic()
    try:
        for k in range(n_seconds):
            t = start + timedelta(seconds=k)
            if real_time:                               # wait until this row is due
                wait = t0 + k / args.speed - time.monotonic()
                if wait > 0:
                    time.sleep(wait)
                elif wait < -2:                         # paused (unplugged): don't rush to catch up
                    t0 = time.monotonic() - k / args.speed
            if args.dry_run:
                print(f"{t:%H:%M:%S}")
            out.write(time_packet(t))
            prices = rows.get(t)
            if prices:
                for index, cents in enumerate(prices):
                    out.write(price_packet(index, cents))
            if real_time:
                shown = "  ".join(f"{n} ${c / 100:,.2f}" for n, c in zip(names, prices)) \
                    if prices else "(market closed: clock only)"
                print(f"\r{t:%H:%M:%S}  {shown}   ", end="", flush=True)
    except KeyboardInterrupt:
        print("\nStopped.")
    finally:
        out.close()
    if real_time:
        print()
    if args.out:
        print(f"wrote {args.out}")


if __name__ == "__main__":
    main()
