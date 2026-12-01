@echo off
setlocal
set "psbin=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "psbin=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
set "here=%~dp0"
set "root=%~dp0.."
if exist "%root%\GAMMA-Zone-Launcher.exe" (
  start "" "%root%\GAMMA-Zone-Launcher.exe"
  exit /b 0
)
if exist "%here%GAMMA-Zone-Launcher.exe" (
  start "" "%here%GAMMA-Zone-Launcher.exe"
  exit /b 0
)
set "script=%here%GAMMA-Zone-Launcher.ps1"
if not exist "%script%" (
  "%psbin%" -STA -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/DmitriiIsupov/StalkerGammaCoop/main/files/GAMMA-Zone-Launcher.ps1' -OutFile ($env:TEMP + '\GAMMA-Zone-Launcher.ps1')"
  set "script=%TEMP%\GAMMA-Zone-Launcher.ps1"
)
start "" "%psbin%" -STA -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%script%"
exit /b 0
