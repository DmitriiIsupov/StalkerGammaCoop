@echo off
setlocal
set "psbin=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "psbin=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
set "here=%~dp0"
set "root=%~dp0.."
set "script=%here%GAMMA-Zone-Setup.ps1"
if /i "%~1"=="/console" goto console
if exist "%root%\GAMMA-Zone-Setup.exe" (
  start "" "%root%\GAMMA-Zone-Setup.exe"
  exit /b 0
)
if exist "%here%GAMMA-Zone-Setup.exe" (
  start "" "%here%GAMMA-Zone-Setup.exe"
  exit /b 0
)
if not exist "%script%" (
  echo Скачиваю GAMMA-Zone-Setup.ps1 с GitHub...
  "%psbin%" -STA -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/DmitriiIsupov/StalkerGammaCoop/main/files/GAMMA-Zone-Setup.ps1' -OutFile ($env:TEMP + '\GAMMA-Zone-Setup.ps1')"
  if errorlevel 1 (
    echo Не удалось скачать установщик.
    pause
    exit /b 1
  )
  set "script=%TEMP%\GAMMA-Zone-Setup.ps1"
)
start "" "%psbin%" -STA -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "%script%"
exit /b 0

:console
if not exist "%script%" set "script=%TEMP%\GAMMA-Zone-Setup.ps1"
"%psbin%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%script%" -Console %*
set "rc=%ERRORLEVEL%"
pause
exit /b %rc%
