@echo off
setlocal
set "psbin=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if exist "%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe" set "psbin=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
set "script=%~dp0GAMMA-Zone-Setup.ps1"
if not exist "%script%" (
  echo Скачиваю GAMMA-Zone-Setup.ps1 с GitHub...
  "%psbin%" -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/DmitriiIsupov/StalkerGammaCoop/main/GAMMA-Zone-Setup.ps1' -OutFile ($env:TEMP + '\GAMMA-Zone-Setup.ps1')"
  if errorlevel 1 (
    echo Не удалось скачать установщик.
    pause
    exit /b 1
  )
  set "script=%TEMP%\GAMMA-Zone-Setup.ps1"
)
"%psbin%" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%script%" %*
set "rc=%ERRORLEVEL%"
pause
exit /b %rc%
