@echo off
setlocal
rem Sends one day of prices to the board over the USB cable (PROG/UART).
rem Program the board first. Ctrl+C stops it.
cd /d "%~dp0"

set "PY="
where py >nul 2>&1 && set "PY=py"
if not defined PY where python >nul 2>&1 && set "PY=python"
if not defined PY (
    echo Python was not found. Install it from python.org and tick
    echo "Add python.exe to PATH", then run this again.
    pause
    exit /b 1
)

echo Installing pyserial (only the first time)...
%PY% -m pip install --user --quiet pyserial

echo.
%PY% host\replay.py --list-ports
echo.
echo Pick the board's port ("USB Serial Port"). If the first one does
echo nothing, run this again and try the other one.
set /p PORT=COM port (for example COM4): 

%PY% host\replay.py host\data\2025-06-12.csv --port %PORT% --start 09:29:50
pause
