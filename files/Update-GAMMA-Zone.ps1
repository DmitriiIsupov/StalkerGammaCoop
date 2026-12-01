#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

$Repo = 'DmitriiIsupov/StalkerGammaCoop'
$Branch = 'main'
$VersionUrl = "https://raw.githubusercontent.com/$Repo/$Branch/files/VERSION"
$ZipUrl = "https://github.com/$Repo/raw/$Branch/files/GAMMA-Zone-Update.zip"

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$InstallDir = $here
if (Test-Path -LiteralPath (Join-Path (Split-Path $here) 'Play-GAMMA-Zone.cmd')) {
    $InstallDir = Split-Path $here
}
$LocalVersionFile = Join-Path $InstallDir 'VERSION'
$TempZip = Join-Path $env:TEMP 'GAMMA-Zone-Update.zip'

function Write-Info([string]$Message) {
    Write-Host $Message
}

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    if (-not (Test-Path -LiteralPath (Join-Path $InstallDir 'Play-GAMMA-Zone.cmd'))) {
        Write-Host 'Положите Update-GAMMA-Zone.cmd и Update-GAMMA-Zone.ps1 в папку GAMMAZone рядом с Play-GAMMA-Zone.cmd.' -ForegroundColor Yellow
        exit 1
    }

    Write-Info 'Проверяю версию на GitHub...'
    $remoteVersion = (Invoke-WebRequest -Uri $VersionUrl -UseBasicParsing).Content.Trim()
    if (-not $remoteVersion) {
        throw 'Не удалось прочитать VERSION с GitHub.'
    }

    $localVersion = '0'
    if (Test-Path -LiteralPath $LocalVersionFile) {
        $localVersion = (Get-Content -LiteralPath $LocalVersionFile -Raw).Trim()
    }

    Write-Info "Установлено: $localVersion"
    Write-Info "На GitHub:   $remoteVersion"

    if ($localVersion -eq $remoteVersion) {
        Write-Host 'Обновление не требуется.' -ForegroundColor Green
        exit 0
    }

    Write-Host ''
    Write-Host 'Закройте игру, если она запущена. Через 5 секунд начнётся загрузка обновления.' -ForegroundColor Yellow
    Start-Sleep -Seconds 5

    Write-Info 'Скачиваю GAMMA-Zone-Update.zip...'
    Invoke-WebRequest -Uri $ZipUrl -OutFile $TempZip -UseBasicParsing

    Write-Info 'Распаковываю в папку установки (файлы будут заменены)...'
    Expand-Archive -LiteralPath $TempZip -DestinationPath $InstallDir -Force

    Set-Content -LiteralPath $LocalVersionFile -Value $remoteVersion -Encoding ASCII
    Remove-Item -LiteralPath $TempZip -Force -ErrorAction SilentlyContinue

    Write-Host ''
    Write-Host "Готово. Установлена версия $remoteVersion. Запускайте игру через Play-GAMMA-Zone.cmd." -ForegroundColor Green
}
catch {
    Write-Host ''
    Write-Host "Ошибка обновления: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Скачайте GAMMA-Zone-Update.zip вручную: https://github.com/$Repo"
    exit 1
}
