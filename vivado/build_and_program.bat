@echo off
setlocal
rem Run from the repo folder, wherever this file was double-clicked from
cd /d "%~dp0.."
if not exist build mkdir build

rem Find Vivado: first on the PATH, then in the usual install folders
set "VIVADO="
where vivado.bat >nul 2>&1 && set "VIVADO=vivado.bat"
if not defined VIVADO for /d %%V in ("C:\Xilinx\Vivado\*") do if exist "%%V\bin\vivado.bat" set "VIVADO=%%V\bin\vivado.bat"
if not defined VIVADO for /d %%V in ("C:\AMDDesignTools\*") do if exist "%%V\Vivado\bin\vivado.bat" set "VIVADO=%%V\Vivado\bin\vivado.bat"
if not defined VIVADO (
    echo Vivado was not found. Open Vivado and use the Tcl Console instead:
    echo     cd %CD:\=/%
    echo     source vivado/build.tcl
    pause
    exit /b 1
)
echo Using %VIVADO%

echo.
echo Building the bitstream. This takes 5 to 10 minutes...
call "%VIVADO%" -mode batch -nojournal -log build\build.log -source vivado\build.tcl
if not exist build\top.bit (
    echo Build failed. See build\build.log
    pause
    exit /b 1
)

echo.
echo Programming the board. Turn it on and plug in the USB cable.
pause
call "%VIVADO%" -mode batch -nojournal -log build\program.log -source vivado\program.tcl
echo.
echo Done. The 7-segment display should count up from 09.29.50.
pause
