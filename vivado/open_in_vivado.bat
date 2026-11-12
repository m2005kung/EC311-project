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

echo Making the project...
call "%VIVADO%" -mode batch -nojournal -log build\create.log -source vivado\create_project.tcl
if not exist build\vivado\ec311_dashboard.xpr (
    echo Could not make the project. See build\create.log
    pause
    exit /b 1
)
start "" "%VIVADO%" build\vivado\ec311_dashboard.xpr
