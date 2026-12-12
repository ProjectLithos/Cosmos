@echo off

echo [COSMOS] Calling BAT: %~nx0
cd /d "%~dp0" || exit /b 1
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\ShowCosmosInvocation.ps1" -Caller "QuickRun.bat"
if errorlevel 1 exit /b 1

powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\RunCosmosFast.ps1"

exit /b %ERRORLEVEL%