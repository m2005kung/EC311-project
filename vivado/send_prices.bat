@echo off
setlocal
rem Sends one day of prices to the board over the USB cable (PROG/UART).
rem Program the board first. Ctrl+C stops it.
cd /d "%~dp0"
if not exist host\replay.py cd ..

rem Find Python 3.9 or newer. Run each one to be sure it is real: Windows
rem has a fake "python" that only opens the Microsoft Store.
set "PY="
py -3 -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1 && set "PY=py -3"
if not defined PY python -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1 && set "PY=python"
if not defined PY python3 -c "import sys; sys.exit(sys.version_info < (3, 9))" >nul 2>&1 && set "PY=python3"
if defined PY goto found
echo Python 3.9 or newer was not found. Install it from python.org and tick
echo "Add python.exe to PATH", then run this again.
pause
exit /b 1

:found
%PY% host\replay.py --list-ports
echo.
echo Pick the board's port ("USB Serial Port"). If the first one does
echo nothing, run this again and try the other one.
set "PORT="
set /p PORT=COM port (for example COM4): 
if not defined PORT (
    echo No port was typed.
    pause
    exit /b 1
)

%PY% host\replay.py host\data\2025-06-12.csv --port %PORT% --start 09:29:50
pause
