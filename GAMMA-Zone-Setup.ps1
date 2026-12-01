#Requires -Version 5.1
param(
    [string]$Destination
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'DmitriiIsupov/StalkerGammaCoop'
$Branch = 'main'
$YandexPublicUrl = 'https://disk.yandex.ru/d/zY9iXrgvRHAsQA'
$FullZipName = 'GAMMA-Zone-Full.zip'
$GitHubRaw = "https://raw.githubusercontent.com/$Repo/$Branch"
$GitHubZip = "https://github.com/$Repo/raw/$Branch/GAMMA-Zone-Update.zip"

function Write-Step([string]$Message) {
    Write-Host ''
    Write-Host $Message -ForegroundColor Cyan
}

function Test-GameInstalled([string]$Path) {
    return (Test-Path -LiteralPath (Join-Path $Path 'Play-GAMMA-Zone.cmd') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path $Path 'Anomaly\fsgame.ltx') -PathType Leaf)
}

function Get-YandexFullFile {
    $key = [uri]::EscapeDataString($YandexPublicUrl)
    $meta = Invoke-RestMethod "https://cloud-api.yandex.net/v1/disk/public/resources?public_key=$key&limit=100"
    $file = @($meta._embedded.items) | Where-Object { $_.type -eq 'file' -and $_.name -eq $FullZipName } | Select-Object -First 1
    if (-not $file) { throw "На Яндекс Диске не найден $FullZipName." }
    return $file
}

function Get-YandexDownloadHref([string]$DiskPath) {
    $key = [uri]::EscapeDataString($YandexPublicUrl)
    $path = [uri]::EscapeDataString($DiskPath)
    $dl = Invoke-RestMethod "https://cloud-api.yandex.net/v1/disk/public/resources/download?public_key=$key&path=$path"
    if (-not $dl.href) { throw 'Яндекс Диск не выдал ссылку на скачивание.' }
    return $dl.href
}

function Find-LocalFullZip([long]$ExpectedSize) {
    $candidates = @(
        (Join-Path $PSScriptRoot $FullZipName)
        (Join-Path $env:USERPROFILE "Downloads\$FullZipName")
    )
    foreach ($path in $candidates) {
        if ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).Length -eq $ExpectedSize) {
            Write-Host "Нашёл готовый архив: $path"
            return $path
        }
    }
    return $null
}

function Invoke-ResumeDownload([string]$OutFile, [string]$DiskPath, [long]$ExpectedSize) {
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if (-not $curl) { throw 'Не найден curl.exe. Нужна Windows 10 или 11.' }

    $dir = Split-Path -Parent $OutFile
    [void][IO.Directory]::CreateDirectory($dir)

    if ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -eq $ExpectedSize) {
        Write-Host 'Архив уже скачан полностью.'
        return
    }

    Write-Host "Скачиваю $FullZipName ($([math]::Round($ExpectedSize/1GB, 1)) ГБ). Можно закрыть окно и запустить установщик снова — загрузка продолжится."
    $attempt = 0
    while ($true) {
        $attempt++
        if ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -eq $ExpectedSize) { return }
        if ($attempt -gt 30) { throw 'Не удалось докачать полный архив. Запустите установщик ещё раз.' }

        $href = Get-YandexDownloadHref $DiskPath
        $args = @(
            '-L', '--fail', '--http1.1', '-C', '-',
            '--retry', '5', '--retry-delay', '4',
            '--connect-timeout', '30',
            '-o', $OutFile,
            $href
        )
        $proc = Start-Process -FilePath $curl.Source -ArgumentList $args -Wait -NoNewWindow -PassThru
        if ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -eq $ExpectedSize) { return }
        if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 33 -or $proc.ExitCode -eq 18) {
            Start-Sleep -Seconds 3
            continue
        }
        Write-Host "Пауза, повтор с новой ссылкой Яндекса (код curl $($proc.ExitCode))..." -ForegroundColor Yellow
        Start-Sleep -Seconds 5
    }
}

function Expand-FullZip([string]$ZipPath, [string]$TargetDir) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [void][IO.Directory]::CreateDirectory($TargetDir)
    Write-Host "Распаковываю комплект в $TargetDir"
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $zip.Entries) {
            $relative = $entry.FullName -replace '/', '\'
            if ([string]::IsNullOrWhiteSpace($relative)) { continue }
            $dest = Join-Path $TargetDir $relative
            if ($entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')) {
                [void][IO.Directory]::CreateDirectory($dest)
                continue
            }
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $dest))
            if ((Test-Path -LiteralPath $dest -PathType Leaf) -and (Get-Item -LiteralPath $dest).Length -eq $entry.Length) {
                continue
            }
            Write-Host "  $($entry.FullName)"
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
        }
    }
    finally {
        $zip.Dispose()
    }
}

function Install-LatestPatch([string]$GameDir) {
    Write-Step 'Ставлю свежий патч с GitHub...'
    $versionUrl = "$GitHubRaw/VERSION"
    $remoteVersion = (Invoke-WebRequest -Uri $versionUrl -UseBasicParsing).Content.Trim()
    $tempZip = Join-Path $env:TEMP 'GAMMA-Zone-Update.zip'
    Invoke-WebRequest -Uri $GitHubZip -OutFile $tempZip -UseBasicParsing
    Expand-Archive -LiteralPath $tempZip -DestinationPath $GameDir -Force
    Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue
    Set-Content -LiteralPath (Join-Path $GameDir 'VERSION') -Value $remoteVersion -Encoding ASCII

    foreach ($name in @('Update-GAMMA-Zone.ps1', 'Update-GAMMA-Zone.cmd', 'GAMMA-Zone-Setup.ps1', 'GAMMA-Zone-Setup.cmd')) {
        $url = "$GitHubRaw/$name"
        $out = Join-Path $GameDir $name
        try {
            Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing
        }
        catch {
            $local = Join-Path $PSScriptRoot $name
            if (Test-Path -LiteralPath $local -PathType Leaf) {
                Copy-Item -LiteralPath $local -Destination $out -Force
            }
        }
    }
    Write-Host "Патч $remoteVersion установлен."
}

try {
    if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::OSVersion.Version.Major -lt 10) {
        throw 'Нужна 64-битная Windows 10 или 11.'
    }

    $default = 'C:\Games\GAMMAZone'
    Write-Host 'S.T.A.L.K.E.R. GAMMA Zone — установка и обновление'
    Write-Host 'Полный архив качается с Яндекс Диска, патч — с GitHub.'
    if ([string]::IsNullOrWhiteSpace($Destination)) {
        $Destination = Read-Host "Куда установить игру? Enter — $default"
        if ([string]::IsNullOrWhiteSpace($Destination)) { $Destination = $default }
    }
    $Destination = [IO.Path]::GetFullPath($Destination.Trim().Trim('"')).TrimEnd([char]92)
    if ($Destination -notmatch '^[A-Za-z]:\\[A-Za-z0-9_.-]+(?:\\[A-Za-z0-9_.-]+)*$') {
        throw 'Для MO2 укажите короткий путь латиницей без пробелов, например C:\Games\GAMMAZone.'
    }

    if (Test-GameInstalled $Destination) {
        Write-Host "Игра уже есть: $Destination"
        Write-Host 'Закройте игру, если она запущена.'
        Start-Sleep -Seconds 2
        Install-LatestPatch $Destination
        Write-Host ''
        Write-Host "Готово. Запуск: $Destination\Play-GAMMA-Zone.cmd" -ForegroundColor Green
        exit 0
    }

    Write-Step 'Спрашиваю Яндекс Диск...'
    $remote = Get-YandexFullFile
    $expectedSize = [long]$remote.size
    $diskPath = $remote.path
    $needGb = [math]::Ceiling(($expectedSize + [long]96636764160) / 1GB)
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Destination))
    if (-not $drive.IsReady) { throw "Диск $([IO.Path]::GetPathRoot($Destination)) недоступен." }
    if ($drive.AvailableFreeSpace -lt ($expectedSize + 10GB) -and -not (Find-LocalFullZip $expectedSize)) {
        Write-Warning "На диске мало места. Для полной установки нужно около $needGb ГБ (архив + игра). Продолжаю, но установка может остановиться."
    }

    $parent = Split-Path -Parent $Destination
    [void][IO.Directory]::CreateDirectory($parent)
    $workDir = Join-Path $parent 'GAMMA-Zone-Full'
    $zipPath = Find-LocalFullZip $expectedSize
    if (-not $zipPath) {
        $zipPath = Join-Path $parent $FullZipName
        Write-Step 'Загружаю полный архив...'
        Invoke-ResumeDownload -OutFile $zipPath -DiskPath $diskPath -ExpectedSize $expectedSize
    }

    $bundleScript = Join-Path $workDir 'Data\Install-Game.ps1'
    $base7z = Join-Path $workDir 'Data\GAMMA-Base.7z'
    if (-not ((Test-Path -LiteralPath $bundleScript) -and (Test-Path -LiteralPath $base7z))) {
        Write-Step 'Распаковываю установочный комплект...'
        Expand-FullZip -ZipPath $zipPath -TargetDir $workDir
    }

    if (-not (Test-Path -LiteralPath $bundleScript)) {
        throw 'После распаковки не найден Data\Install-Game.ps1. Архив повреждён или это не GAMMA-Zone-Full.zip.'
    }

    Write-Step 'Запускаю штатный установщик игры...'
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $install = Start-Process -FilePath $ps -ArgumentList @(
        '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', $bundleScript,
        '-Destination', $Destination
    ) -Wait -PassThru -NoNewWindow
    if ($install.ExitCode -ne 0) {
        throw "Штатный установщик завершился с кодом $($install.ExitCode)."
    }
    if (-not (Test-GameInstalled $Destination)) {
        throw "Установка не завершилась: нет $Destination\Play-GAMMA-Zone.cmd."
    }

    Install-LatestPatch $Destination

    Write-Host ''
    $cleanup = Read-Host 'Удалить скачанный zip и распакованный комплект, чтобы освободить место? (Y/n)'
    if ($cleanup -notmatch '^[Nn]') {
        if (Test-Path -LiteralPath $zipPath) {
            if ((Split-Path -Parent $zipPath) -eq $parent -or $zipPath -like '*\GAMMA-Zone-SetupFiles\*') {
                Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
            }
        }
        if ((Test-Path -LiteralPath $workDir) -and $workDir -ne $Destination) {
            Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host ''
    Write-Host "Готово. Запуск: $Destination\Play-GAMMA-Zone.cmd" -ForegroundColor Green
    Write-Host 'Позже для патча запускайте Update-GAMMA-Zone.cmd в папке игры.'
}
catch {
    Write-Host ''
    Write-Host $_.Exception.Message -ForegroundColor Red
    Write-Host "Полный архив: $YandexPublicUrl"
    Write-Host "Репозиторий:  https://github.com/$Repo"
    exit 1
}
