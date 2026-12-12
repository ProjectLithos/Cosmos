@echo off
setlocal EnableExtensions
cd /d "C:\OSDev\Cosmos-Git" || exit /b 1
set "COSMOS_REPO_ROOT=%CD%"
echo [COSMOS] Calling BAT: %~nx0
set "COSMOS_UPDATE_ZIP=%USERPROFILE%\Documents\Downloads\Cosmos-0-0-94.zip"
if not exist "%COSMOS_UPDATE_ZIP%" set "COSMOS_UPDATE_ZIP=%USERPROFILE%\Downloads\Cosmos-0-0-94.zip"
if not exist "%COSMOS_UPDATE_ZIP%" (echo ERROR: Cosmos-0-0-94.zip not found in Downloads.& exit /b 1)
echo [COSMOS] Selected ZIP: Cosmos-0-0-94.zip (version 0.0.94)
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Add-Type -AssemblyName System.IO.Compression.FileSystem;$z=[IO.Compression.ZipFile]::OpenRead($env:COSMOS_UPDATE_ZIP);try{$entry=$z.GetEntry('tools/ApplySmpGs94.ps1');if($null -eq $entry){throw 'Missing GS repair script'};$target=Join-Path $env:COSMOS_REPO_ROOT 'tools\ApplySmpGs94.ps1';[IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$target,$true)}finally{$z.Dispose()}"
if errorlevel 1 (echo ERROR: Could not extract GS repair.& exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\ApplySmpGs94.ps1
if errorlevel 1 (echo ERROR: Could not apply GS repair.& exit /b 1)
call UpdateAndRun.bat
exit /b %ERRORLEVEL%
