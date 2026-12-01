#Requires -Version 5.1
param(
    [string]$Destination,
    [string]$DiskUrl,
    [switch]$Console,
    [switch]$Headless,
    [switch]$RemoveArchives
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'DmitriiIsupov/StalkerGammaCoop'
$Branch = 'main'
$script:YandexPublicUrl = $null
$FullZipName = 'GAMMA-Zone-Full.zip'
$DiskUrlConfig = Join-Path $env:LOCALAPPDATA 'GAMMAZone\diskurl.txt'
$GitHubRaw = "https://raw.githubusercontent.com/$Repo/$Branch/files"
$GitHubZip = "https://github.com/$Repo/raw/$Branch/files/GAMMA-Zone-Update.zip"
$RepoRoot = if ((Split-Path -Leaf $PSScriptRoot) -eq 'files') { Split-Path $PSScriptRoot } else { $PSScriptRoot }
$RequiredGameBytes = [long]96636764160

function Test-InstallCancelled {
    return [bool]($global:GammaSync -and $global:GammaSync.Cancel)
}

function Assert-NotCancelled {
    if (Test-InstallCancelled) { throw 'GAMMA_CANCELLED' }
}

function Stop-TrackedInstallProcesses {
    if (-not $global:GammaSync) { return }
    foreach ($name in @('CurlPid', 'InstallPid')) {
        $procId = $global:GammaSync[$name]
        if ($procId) {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
        }
    }
}

function Undo-SessionDownload {
    Stop-TrackedInstallProcesses
    Start-Sleep -Milliseconds 800
    if (-not $global:GammaSync) { return }
    $zip = $global:GammaSync.ZipPath
    $startLen = 0L
    if ($null -ne $global:GammaSync.ZipStartLength) { $startLen = [long]$global:GammaSync.ZipStartLength }
    $existed = [bool]$global:GammaSync.ZipExisted
    if ($zip -and (Test-Path -LiteralPath $zip -PathType Leaf)) {
        $tries = 0
        while ($tries -lt 8) {
            try {
                if (-not $existed -or $startLen -le 0) {
                    Remove-Item -LiteralPath $zip -Force
                }
                else {
                    $fs = [IO.File]::Open($zip, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
                    try { $fs.SetLength($startLen) } finally { $fs.Close() }
                }
                break
            }
            catch {
                $tries++
                Start-Sleep -Milliseconds 400
            }
        }
        if ((-not $existed -or $startLen -le 0) -and (Test-Path -LiteralPath $zip)) {
            Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
        }
    }
    if ($global:GammaSync.CreatedWorkDir -and $global:GammaSync.WorkDir -and (Test-Path -LiteralPath $global:GammaSync.WorkDir)) {
        Remove-Item -LiteralPath $global:GammaSync.WorkDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Format-Eta([double]$Seconds) {
    if ($Seconds -lt 0 -or $Seconds -gt 86400 * 7) { return 'считаю время...' }
    $Seconds = [math]::Max(0, $Seconds)
    if ($Seconds -lt 90) { return ('{0:N0} сек' -f $Seconds) }
    if ($Seconds -lt 3600) { return ('{0:N0} мин' -f ($Seconds / 60)) }
    $h = [math]::Floor($Seconds / 3600)
    $m = [math]::Floor(($Seconds % 3600) / 60)
    return "${h} ч ${m} мин"
}

function Update-Ui {
    param(
        [int]$Percent = -1,
        [string]$Status,
        [string]$Log,
        [ValidateSet('Blocks', 'Marquee')]
        [string]$BarStyle = 'Blocks'
    )
    if ($global:GammaSync) {
        if ($Percent -ge 0) { $global:GammaSync.Percent = $Percent }
        if ($Status) { $global:GammaSync.Status = $Status }
        $global:GammaSync.BarStyle = $BarStyle
        if ($Log) {
            [void]$global:GammaSync.Logs.Add((Get-Date -Format 'HH:mm:ss') + '  ' + $Log)
        }
        return
    }
    if (-not $script:Ui) {
        if ($Status) { Write-Host $Status }
        if ($Log) { Write-Host $Log }
        return
    }
    $ui = $script:Ui
    $act = {
        if ($BarStyle -eq 'Marquee') {
            $ui.Bar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
        }
        else {
            $ui.Bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            if ($Percent -ge 0) { $ui.Bar.Value = [Math]::Min(100, [Math]::Max(0, $Percent)) }
        }
        if ($Status) { $ui.Status.Text = $Status }
        if ($Log) {
            $ui.Log.AppendText((Get-Date -Format 'HH:mm:ss') + '  ' + $Log + [Environment]::NewLine)
            $ui.Log.SelectionStart = $ui.Log.Text.Length
            $ui.Log.ScrollToCaret()
        }
        [System.Windows.Forms.Application]::DoEvents()
    }
    if ($ui.Form.InvokeRequired) {
        [void]$ui.Form.Invoke($act)
    }
    else {
        & $act
    }
}

function Test-GameInstalled([string]$Path) {
    return (Test-Path -LiteralPath (Join-Path $Path 'Play-GAMMA-Zone.cmd') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path $Path 'Anomaly\fsgame.ltx') -PathType Leaf)
}

function ConvertTo-DiskPublicUrl([string]$Url) {
    if ([string]::IsNullOrWhiteSpace($Url)) { return $null }
    $Url = $Url.Trim().Trim('"').Trim("'")
    if ($Url -match 'https://(?:disk\.yandex\.[a-z.]+|yadi\.sk)/d/[A-Za-z0-9_-]+') {
        return $Matches[0]
    }
    throw 'Вставьте публичную ссылку Яндекс Диска вида https://disk.yandex.ru/d/XXXX'
}

function Get-SavedDiskUrl {
    if (Test-Path -LiteralPath $DiskUrlConfig -PathType Leaf) {
        $saved = (Get-Content -LiteralPath $DiskUrlConfig -Raw).Trim()
        if ($saved) {
            try { return ConvertTo-DiskPublicUrl $saved } catch { return $null }
        }
    }
    return $null
}

function Save-DiskUrl([string]$Url) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $DiskUrlConfig))
    Set-Content -LiteralPath $DiskUrlConfig -Value $Url -Encoding ASCII
}

function Set-YandexPublicUrl([string]$Url) {
    $script:YandexPublicUrl = ConvertTo-DiskPublicUrl $Url
    Save-DiskUrl $script:YandexPublicUrl
}

function Get-YandexFullFile {
    if (-not $script:YandexPublicUrl) { throw 'Не указана ссылка на Яндекс Диск.' }
    $key = [uri]::EscapeDataString($script:YandexPublicUrl)
    $meta = Invoke-RestMethod "https://cloud-api.yandex.net/v1/disk/public/resources?public_key=$key&limit=100"
    $file = @($meta._embedded.items) | Where-Object { $_.type -eq 'file' -and $_.name -eq $FullZipName } | Select-Object -First 1
    if (-not $file) { throw "На Яндекс Диске не найден $FullZipName." }
    return $file
}

function Get-YandexDownloadHref([string]$DiskPath) {
    if (-not $script:YandexPublicUrl) { throw 'Не указана ссылка на Яндекс Диск.' }
    $key = [uri]::EscapeDataString($script:YandexPublicUrl)
    $path = [uri]::EscapeDataString($DiskPath)
    $dl = Invoke-RestMethod "https://cloud-api.yandex.net/v1/disk/public/resources/download?public_key=$key&path=$path"
    if (-not $dl.href) { throw 'Яндекс Диск не выдал ссылку на скачивание.' }
    return $dl.href
}

function Find-LocalFullZip([long]$ExpectedSize, [string]$ParentDir) {
    $candidates = @(
        (Join-Path $PSScriptRoot $FullZipName)
        (Join-Path $RepoRoot $FullZipName)
        (Join-Path $env:USERPROFILE "Downloads\$FullZipName")
        (Join-Path $ParentDir $FullZipName)
    )
    foreach ($path in $candidates) {
        if ((Test-Path -LiteralPath $path -PathType Leaf) -and (Get-Item -LiteralPath $path).Length -eq $ExpectedSize) {
            Update-Ui -Log "Нашёл готовый архив: $path"
            return $path
        }
    }
    return $null
}

function Invoke-ResumeDownload([string]$OutFile, [string]$DiskPath, [long]$ExpectedSize) {
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if (-not $curl) { throw 'Не найден curl.exe. Нужна Windows 10 или 11.' }

    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $OutFile))
    if ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -eq $ExpectedSize) {
        Update-Ui -Percent 15 -Status 'Архив уже скачан' -Log 'Полный архив уже на диске.'
        return
    }

    $gb = [math]::Round($ExpectedSize / 1GB, 1)
    Update-Ui -Percent 1 -Status "Загрузка $FullZipName ($gb ГБ)" -Log 'Можно закрыть установщик и запустить снова — загрузка продолжится.'
    $attempt = 0
    $speedStart = Get-Date
    $speedStartBytes = 0L
    if (Test-Path -LiteralPath $OutFile -PathType Leaf) { $speedStartBytes = (Get-Item -LiteralPath $OutFile).Length }
    while ($true) {
        $attempt++
        $have = 0L
        if (Test-Path -LiteralPath $OutFile -PathType Leaf) { $have = (Get-Item -LiteralPath $OutFile).Length }
        if ($have -eq $ExpectedSize) { return }
        if ($attempt -gt 30) { throw 'Не удалось докачать полный архив. Запустите установщик ещё раз.' }

        Assert-NotCancelled
        Update-Ui -Status 'Получаю ссылку Яндекс Диска...' -Log 'Окно может подождать пару секунд — это нормально.'
        $href = Get-YandexDownloadHref $DiskPath
        $argList = @(
            '-L', '--fail', '--http1.1', '-C', '-',
            '--retry', '5', '--retry-delay', '4',
            '--connect-timeout', '30',
            '-o', $OutFile,
            $href
        )
        $proc = Start-Process -FilePath $curl.Source -ArgumentList $argList -PassThru -WindowStyle Hidden
        if ($global:GammaSync) { $global:GammaSync.CurlPid = $proc.Id }
        while (-not $proc.HasExited) {
            if (Test-InstallCancelled) {
                Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
                throw 'GAMMA_CANCELLED'
            }
            Start-Sleep -Milliseconds 500
            if (Test-Path -LiteralPath $OutFile -PathType Leaf) { $have = (Get-Item -LiteralPath $OutFile).Length }
            $pct = 1 + [int](($have / $ExpectedSize) * 34)
            $elapsed = ((Get-Date) - $speedStart).TotalSeconds
            $gained = [double]($have - $speedStartBytes)
            $etaPart = 'считаю время...'
            $speedPart = ''
            if ($elapsed -ge 4 -and $gained -gt 1MB) {
                $bps = $gained / $elapsed
                $speedPart = '  {0:N1} МБ/с' -f ($bps / 1MB)
                $remain = [double]($ExpectedSize - $have)
                if ($bps -gt 0) { $etaPart = 'осталось ~' + (Format-Eta ($remain / $bps)) }
            }
            $status = "Загрузка {0:N1} из {1:N1} ГБ{2}  {3}" -f ($have / 1GB), ($ExpectedSize / 1GB), $speedPart, $etaPart
            Update-Ui -Percent $pct -Status $status
        }
        if ((Test-Path -LiteralPath $OutFile -PathType Leaf) -and (Get-Item -LiteralPath $OutFile).Length -eq $ExpectedSize) {
            Update-Ui -Percent 35 -Status 'Архив скачан' -Log 'Полный архив загружен.'
            return
        }
        if ($proc.ExitCode -eq 0 -or $proc.ExitCode -eq 33 -or $proc.ExitCode -eq 18) {
            Start-Sleep -Seconds 2
            continue
        }
        Update-Ui -Log "Повтор загрузки, код curl $($proc.ExitCode)"
        Start-Sleep -Seconds 4
    }
}

function Expand-FullZip([string]$ZipPath, [string]$TargetDir) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [void][IO.Directory]::CreateDirectory($TargetDir)
    Update-Ui -Percent 36 -Status 'Распаковка комплекта' -Log "Распаковываю в $TargetDir"
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        $total = 0L
        foreach ($e in $zip.Entries) { $total += $e.Length }
        if ($total -lt 1) { $total = 1 }
        $done = 0L
        foreach ($entry in $zip.Entries) {
            Assert-NotCancelled
            $relative = $entry.FullName -replace '/', '\'
            if ([string]::IsNullOrWhiteSpace($relative)) { continue }
            $dest = Join-Path $TargetDir $relative
            if ($entry.FullName.EndsWith('/') -or $entry.FullName.EndsWith('\')) {
                [void][IO.Directory]::CreateDirectory($dest)
                continue
            }
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $dest))
            if ((Test-Path -LiteralPath $dest -PathType Leaf) -and (Get-Item -LiteralPath $dest).Length -eq $entry.Length) {
                $done += $entry.Length
                continue
            }
            Update-Ui -Status "Распаковка $($entry.Name)" -Log $entry.FullName
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $dest, $true)
            $done += $entry.Length
            $pct = 36 + [int](($done / $total) * 24)
            Update-Ui -Percent $pct -Status "Распаковка $($entry.Name)"
        }
    }
    finally {
        $zip.Dispose()
    }
}

function Install-LatestPatch([string]$GameDir) {
    Update-Ui -Percent 92 -Status 'Патч с GitHub' -Log 'Скачиваю GAMMA-Zone-Update.zip'
    $remoteVersion = (Invoke-WebRequest -Uri "$GitHubRaw/VERSION" -UseBasicParsing).Content.Trim()
    $tempZip = Join-Path $env:TEMP 'GAMMA-Zone-Update.zip'
    Invoke-WebRequest -Uri $GitHubZip -OutFile $tempZip -UseBasicParsing
    Expand-Archive -LiteralPath $tempZip -DestinationPath $GameDir -Force
    Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue
    Set-Content -LiteralPath (Join-Path $GameDir 'VERSION') -Value $remoteVersion -Encoding ASCII

    $filesDir = Join-Path $GameDir 'files'
    [void][IO.Directory]::CreateDirectory($filesDir)
    foreach ($name in @(
            'Update-GAMMA-Zone.ps1', 'Update-GAMMA-Zone.cmd',
            'GAMMA-Zone-Setup.ps1', 'GAMMA-Zone-Setup.cmd',
            'GAMMA-Zone-Launcher.ps1', 'GAMMA-Zone-Launcher.cmd'
        )) {
        $url = "$GitHubRaw/$name"
        $out = Join-Path $filesDir $name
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
    foreach ($exe in @('GAMMA-Zone-Setup.exe', 'GAMMA-Zone-Launcher.exe')) {
        $exeSrc = Join-Path $RepoRoot $exe
        if (-not (Test-Path -LiteralPath $exeSrc)) { $exeSrc = Join-Path $PSScriptRoot $exe }
        if (Test-Path -LiteralPath $exeSrc -PathType Leaf) {
            Copy-Item -LiteralPath $exeSrc -Destination (Join-Path $GameDir $exe) -Force
        }
    }
    $launcher = Join-Path $GameDir 'GAMMA-Zone-Launcher.exe'
    if (-not (Test-Path -LiteralPath $launcher)) { $launcher = Join-Path $GameDir 'GAMMA-Zone-Launcher.cmd' }
    if (Test-Path -LiteralPath $launcher) {
        try {
            $desktop = [Environment]::GetFolderPath('DesktopDirectory')
            $link = Join-Path $desktop 'GAMMA Zone.lnk'
            $shell = New-Object -ComObject WScript.Shell
            $shortcut = $shell.CreateShortcut($link)
            $shortcut.TargetPath = $launcher
            $shortcut.WorkingDirectory = $GameDir
            $icon = Join-Path $GameDir 'Anomaly\bin\AnomalyDX11.exe'
            if (Test-Path -LiteralPath $icon) { $shortcut.IconLocation = "$icon,0" }
            $shortcut.Description = 'S.T.A.L.K.E.R. GAMMA Zone'
            $shortcut.Save()
        }
        catch { }
    }
    Update-Ui -Percent 98 -Status "Патч $remoteVersion" -Log "Установлен патч $remoteVersion"
}

function Invoke-GammaZoneInstall {
    param(
        [string]$Destination,
        [bool]$RemoveArchives,
        [string]$DiskUrl
    )

    if (-not [Environment]::Is64BitOperatingSystem -or [Environment]::OSVersion.Version.Major -lt 10) {
        throw 'Нужна 64-битная Windows 10 или 11.'
    }

    $Destination = [IO.Path]::GetFullPath($Destination.Trim().Trim('"')).TrimEnd([char]92)
    if ($Destination -notmatch '^[A-Za-z]:\\[A-Za-z0-9_.-]+(?:\\[A-Za-z0-9_.-]+)*$') {
        throw 'Для MO2 нужен короткий путь латиницей без пробелов, например C:\Games\GAMMAZone.'
    }

    if (Test-GameInstalled $Destination) {
        Update-Ui -Percent 10 -Status 'Игра уже установлена' -Log "Найдена установка: $Destination"
        Install-LatestPatch $Destination
        Update-Ui -Percent 100 -Status 'Готово' -Log "Запуск: $Destination\Play-GAMMA-Zone.cmd"
        return @{ Path = $Destination; UpdatedOnly = $true }
    }

    if ([string]::IsNullOrWhiteSpace($DiskUrl)) { $DiskUrl = Get-SavedDiskUrl }
    if ([string]::IsNullOrWhiteSpace($DiskUrl)) {
        throw 'Для первой установки вставьте ссылку на Яндекс Диск, которую вам дали отдельно. В репозитории её нет.'
    }
    Set-YandexPublicUrl $DiskUrl

    Update-Ui -Percent 1 -Status 'Связь с Яндекс Диском' -Log 'Получаю данные полного архива'
    $remote = Get-YandexFullFile
    $expectedSize = [long]$remote.size
    $diskPath = $remote.path
    $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($Destination))
    if (-not $drive.IsReady) { throw "Диск $([IO.Path]::GetPathRoot($Destination)) недоступен." }

    $parent = Split-Path -Parent $Destination
    [void][IO.Directory]::CreateDirectory($parent)
    $workDir = Join-Path $parent 'GAMMA-Zone-Full'
    $zipPath = Find-LocalFullZip $expectedSize $parent
    if (-not $zipPath) {
        $zipPath = Join-Path $parent $FullZipName
        if ($global:GammaSync) {
            $global:GammaSync.ZipPath = $zipPath
            $global:GammaSync.ZipExisted = [bool](Test-Path -LiteralPath $zipPath -PathType Leaf)
            $global:GammaSync.ZipStartLength = 0L
            if ($global:GammaSync.ZipExisted) {
                $global:GammaSync.ZipStartLength = (Get-Item -LiteralPath $zipPath).Length
            }
        }
        Assert-NotCancelled
        Invoke-ResumeDownload -OutFile $zipPath -DiskPath $diskPath -ExpectedSize $expectedSize
        Assert-NotCancelled
    }
    else {
        Update-Ui -Percent 35 -Status 'Архив найден локально'
    }

    $bundleScript = Join-Path $workDir 'Data\Install-Game.ps1'
    $base7z = Join-Path $workDir 'Data\GAMMA-Base.7z'
    if (-not ((Test-Path -LiteralPath $bundleScript) -and (Test-Path -LiteralPath $base7z))) {
        if ($global:GammaSync) {
            $global:GammaSync.WorkDir = $workDir
            $global:GammaSync.CreatedWorkDir = -not (Test-Path -LiteralPath $workDir -PathType Container)
        }
        Assert-NotCancelled
        Expand-FullZip -ZipPath $zipPath -TargetDir $workDir
    }

    if (-not (Test-Path -LiteralPath $bundleScript)) {
        throw 'После распаковки не найден Data\Install-Game.ps1. Архив повреждён.'
    }

    Update-Ui -Percent 62 -BarStyle Marquee -Status 'Установка игры' -Log 'Штатный установщик распаковывает GAMMA. На HDD это может занять много времени.'
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $install = Start-Process -FilePath $ps -ArgumentList @(
        '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', $bundleScript,
        '-Destination', $Destination
    ) -PassThru -WindowStyle Hidden
    if ($global:GammaSync) { $global:GammaSync.InstallPid = $install.Id }
    while (-not $install.HasExited) {
        if (Test-InstallCancelled) {
            Stop-Process -Id $install.Id -Force -ErrorAction SilentlyContinue
            throw 'GAMMA_CANCELLED'
        }
        Start-Sleep -Milliseconds 400
        Update-Ui -BarStyle Marquee -Status 'Установка игры (распаковка GAMMA)'
    }
    if ($install.ExitCode -ne 0) {
        throw "Штатный установщик завершился с кодом $($install.ExitCode)."
    }
    if (-not (Test-GameInstalled $Destination)) {
        throw "Установка не завершилась: нет $Destination\Play-GAMMA-Zone.cmd."
    }

    Install-LatestPatch $Destination

    if ($RemoveArchives) {
        Update-Ui -Status 'Очистка' -Log 'Удаляю временные файлы установки'
        if ((Test-Path -LiteralPath $zipPath) -and ((Split-Path -Parent $zipPath) -eq $parent)) {
            Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
        }
        if ((Test-Path -LiteralPath $workDir) -and $workDir -ne $Destination) {
            Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Update-Ui -Percent 100 -BarStyle Blocks -Status 'Готово' -Log "Запуск: $Destination\Play-GAMMA-Zone.cmd"
    return @{ Path = $Destination; UpdatedOnly = $false }
}

function Show-GammaZoneGui {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'GAMMA Zone — установщик'
    $form.Size = New-Object System.Drawing.Size(640, 610)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.BackColor = [System.Drawing.Color]::FromArgb(28, 30, 26)
    $form.ForeColor = [System.Drawing.Color]::FromArgb(232, 228, 214)
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

    $header = New-Object System.Windows.Forms.Panel
    $header.Location = New-Object System.Drawing.Point(0, 0)
    $header.Size = New-Object System.Drawing.Size(640, 78)
    $header.BackColor = [System.Drawing.Color]::FromArgb(46, 52, 36)

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'S.T.A.L.K.E.R. GAMMA Zone'
    $title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
    $title.ForeColor = [System.Drawing.Color]::FromArgb(214, 186, 92)
    $title.Location = New-Object System.Drawing.Point(20, 12)
    $title.AutoSize = $true

    $subtitle = New-Object System.Windows.Forms.Label
    $subtitle.Text = 'Ссылку на Диск вставляете сами. Патчи — с GitHub'
    $subtitle.Location = New-Object System.Drawing.Point(22, 46)
    $subtitle.AutoSize = $true
    $subtitle.ForeColor = [System.Drawing.Color]::FromArgb(196, 196, 180)

    $lblDisk = New-Object System.Windows.Forms.Label
    $lblDisk.Text = 'Ссылка на Яндекс Диск — вставьте сюда (её дают отдельно, не из GitHub):'
    $lblDisk.Location = New-Object System.Drawing.Point(22, 90)
    $lblDisk.AutoSize = $true
    $lblDisk.ForeColor = [System.Drawing.Color]::FromArgb(214, 186, 92)

    $txtDisk = New-Object System.Windows.Forms.TextBox
    $txtDisk.Location = New-Object System.Drawing.Point(24, 112)
    $txtDisk.Size = New-Object System.Drawing.Size(580, 26)
    $txtDisk.Text = $(if ($DiskUrl) { $DiskUrl } elseif (Get-SavedDiskUrl) { Get-SavedDiskUrl } else { '' })
    $txtDisk.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 16)
    $txtDisk.ForeColor = [System.Drawing.Color]::FromArgb(232, 228, 214)
    $txtDisk.BorderStyle = 'FixedSingle'

    $lblPath = New-Object System.Windows.Forms.Label
    $lblPath.Text = 'Папка установки (латиница, без пробелов):'
    $lblPath.Location = New-Object System.Drawing.Point(22, 146)
    $lblPath.AutoSize = $true

    $txtPath = New-Object System.Windows.Forms.TextBox
    $txtPath.Location = New-Object System.Drawing.Point(24, 168)
    $txtPath.Size = New-Object System.Drawing.Size(470, 26)
    $txtPath.Text = $(if ($Destination) { $Destination } else { 'C:\Games\GAMMAZone' })
    $txtPath.BackColor = [System.Drawing.Color]::FromArgb(18, 18, 16)
    $txtPath.ForeColor = [System.Drawing.Color]::FromArgb(232, 228, 214)
    $txtPath.BorderStyle = 'FixedSingle'

    $btnBrowse = New-Object System.Windows.Forms.Button
    $btnBrowse.Text = 'Обзор...'
    $btnBrowse.Location = New-Object System.Drawing.Point(504, 166)
    $btnBrowse.Size = New-Object System.Drawing.Size(100, 28)
    $btnBrowse.FlatStyle = 'Flat'
    $btnBrowse.BackColor = [System.Drawing.Color]::FromArgb(62, 68, 48)
    $btnBrowse.ForeColor = $form.ForeColor

    $lblSpace = New-Object System.Windows.Forms.Label
    $lblSpace.Location = New-Object System.Drawing.Point(24, 200)
    $lblSpace.Size = New-Object System.Drawing.Size(580, 20)
    $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(168, 196, 140)

    $chkClean = New-Object System.Windows.Forms.CheckBox
    $chkClean.Text = 'Удалить скачанный архив после установки'
    $chkClean.Location = New-Object System.Drawing.Point(24, 226)
    $chkClean.Size = New-Object System.Drawing.Size(400, 22)
    $chkClean.Checked = $true
    $chkClean.ForeColor = $form.ForeColor

    $chkLaunch = New-Object System.Windows.Forms.CheckBox
    $chkLaunch.Text = 'Запустить игру, когда всё будет готово'
    $chkLaunch.Location = New-Object System.Drawing.Point(24, 250)
    $chkLaunch.Size = New-Object System.Drawing.Size(400, 22)
    $chkLaunch.Checked = $false
    $chkLaunch.ForeColor = $form.ForeColor

    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Location = New-Object System.Drawing.Point(24, 282)
    $bar.Size = New-Object System.Drawing.Size(580, 22)
    $bar.Minimum = 0
    $bar.Maximum = 100

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Text = 'Вставьте ссылку на Диск, укажите папку и нажмите «Установить»'
    $lblStatus.Location = New-Object System.Drawing.Point(24, 310)
    $lblStatus.Size = New-Object System.Drawing.Size(580, 36)

    $log = New-Object System.Windows.Forms.TextBox
    $log.Multiline = $true
    $log.ReadOnly = $true
    $log.ScrollBars = 'Vertical'
    $log.Location = New-Object System.Drawing.Point(24, 350)
    $log.Size = New-Object System.Drawing.Size(580, 136)
    $log.BackColor = [System.Drawing.Color]::FromArgb(14, 14, 12)
    $log.ForeColor = [System.Drawing.Color]::FromArgb(196, 210, 164)
    $log.BorderStyle = 'FixedSingle'
    $log.Font = New-Object System.Drawing.Font('Consolas', 8.5)

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = 'Отмена'
    $btnCancel.Location = New-Object System.Drawing.Point(164, 502)
    $btnCancel.Size = New-Object System.Drawing.Size(140, 36)
    $btnCancel.FlatStyle = 'Flat'
    $btnCancel.BackColor = [System.Drawing.Color]::FromArgb(90, 48, 42)
    $btnCancel.ForeColor = $form.ForeColor
    $btnCancel.Enabled = $false

    $btnInstall = New-Object System.Windows.Forms.Button
    $btnInstall.Text = 'Установить'
    $btnInstall.Location = New-Object System.Drawing.Point(314, 502)
    $btnInstall.Size = New-Object System.Drawing.Size(140, 36)
    $btnInstall.FlatStyle = 'Flat'
    $btnInstall.BackColor = [System.Drawing.Color]::FromArgb(214, 186, 92)
    $btnInstall.ForeColor = [System.Drawing.Color]::FromArgb(28, 30, 26)
    $btnInstall.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)

    $btnClose = New-Object System.Windows.Forms.Button
    $btnClose.Text = 'Закрыть'
    $btnClose.Location = New-Object System.Drawing.Point(464, 502)
    $btnClose.Size = New-Object System.Drawing.Size(140, 36)
    $btnClose.FlatStyle = 'Flat'
    $btnClose.BackColor = [System.Drawing.Color]::FromArgb(62, 68, 48)
    $btnClose.ForeColor = $form.ForeColor
    $form.CancelButton = $btnClose

    $header.Controls.AddRange(@($title, $subtitle))
    $form.Controls.AddRange(@($header, $lblDisk, $txtDisk, $lblPath, $txtPath, $btnBrowse, $lblSpace, $chkClean, $chkLaunch, $bar, $lblStatus, $log, $btnCancel, $btnInstall, $btnClose))

    $script:Ui = @{
        Form   = $form
        Bar    = $bar
        Status = $lblStatus
        Log    = $log
    }

    function Refresh-PathInfo {
        $p = $txtPath.Text.Trim().Trim('"')
        if ($p -notmatch '^[A-Za-z]:\\') {
            $lblSpace.Text = 'Укажите путь вида C:\Games\GAMMAZone'
            $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(220, 140, 90)
            $btnInstall.Text = 'Установить'
            return
        }
        if ($p -notmatch '^[A-Za-z]:\\[A-Za-z0-9_.-]+(?:\\[A-Za-z0-9_.-]+)*$') {
            $lblSpace.Text = 'Путь должен быть латиницей, без пробелов и кириллицы'
            $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(220, 140, 90)
            return
        }
        try {
            $root = [IO.Path]::GetPathRoot($p)
            $drive = [IO.DriveInfo]::new($root)
            $free = [math]::Round($drive.AvailableFreeSpace / 1GB, 1)
            if (Test-GameInstalled $p) {
                $lblSpace.Text = "Игра уже найдена. Свободно на ${root}: $free ГБ. Будет установлено только обновление."
                $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(168, 196, 140)
                $btnInstall.Text = 'Обновить'
            }
            else {
                $lblSpace.Text = "Свободно на ${root}: $free ГБ. Для полной установки желательно 90+ ГБ и ссылка на Диск."
                $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(168, 196, 140)
                $btnInstall.Text = 'Установить'
                $txtDisk.Enabled = $true
            }
        }
        catch {
            $lblSpace.Text = 'Не удалось прочитать диск'
            $lblSpace.ForeColor = [System.Drawing.Color]::FromArgb(220, 140, 90)
        }
    }

    $txtPath.Add_TextChanged({ Refresh-PathInfo })
    $btnBrowse.Add_Click({
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = 'Папка, в которой появится GAMMAZone'
            if ($dlg.ShowDialog() -eq 'OK') {
                $chosen = $dlg.SelectedPath
                if ([IO.Path]::GetFileName($chosen) -ne 'GAMMAZone') {
                    $chosen = Join-Path $chosen 'GAMMAZone'
                }
                $txtPath.Text = $chosen
            }
        })
    $btnClose.Add_Click({ $form.Close() })

    $progressTimer = New-Object System.Windows.Forms.Timer
    $progressTimer.Interval = 400
    $script:InstallSync = $null
    $script:InstallHandle = $null
    $script:InstallPS = $null
    $script:WantLaunch = $false

    $progressTimer.Add_Tick({
            $s = $script:InstallSync
            if (-not $s) { return }
            try {
                if ($s.BarStyle -eq 'Marquee') {
                    $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
                }
                else {
                    $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
                    $bar.Value = [Math]::Min(100, [Math]::Max(0, [int]$s.Percent))
                }
                if ($s.Status) { $lblStatus.Text = $s.Status }
                while ($s.Logs.Count -gt 0) {
                    $line = $s.Logs[0]
                    $s.Logs.RemoveAt(0)
                    $log.AppendText($line + [Environment]::NewLine)
                    $log.SelectionStart = $log.Text.Length
                    $log.ScrollToCaret()
                }
            }
            catch { }
            if (-not $s.Done) { return }
            $progressTimer.Stop()
            $btnInstall.Enabled = $true
            $btnBrowse.Enabled = $true
            $btnCancel.Enabled = $false
            $txtPath.Enabled = $true
            Refresh-PathInfo
            if ($s.Cancelled) {
                $lblStatus.Text = 'Загрузка отменена. То, что скачалось в этой сессии, удалено.'
                $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
                $bar.Value = 0
            }
            elseif ($s.Error) {
                $lblStatus.Text = 'Ошибка'
                $log.AppendText((Get-Date -Format 'HH:mm:ss') + '  ' + $s.Error + [Environment]::NewLine)
                [System.Windows.Forms.MessageBox]::Show($s.Error, 'GAMMA Zone', 'OK', 'Error') | Out-Null
            }
            elseif ($s.Result) {
                $msg = if ($s.Result.UpdatedOnly) { 'Патч установлен.' } else { 'Установка завершена.' }
                [System.Windows.Forms.MessageBox]::Show("$msg`n$($s.Result.Path)\Play-GAMMA-Zone.cmd", 'GAMMA Zone', 'OK', 'Information') | Out-Null
                if ($script:WantLaunch) {
                    $launch = Join-Path $s.Result.Path 'GAMMA-Zone-Launcher.exe'
                    if (-not (Test-Path -LiteralPath $launch)) {
                        $launch = Join-Path $s.Result.Path 'Play-GAMMA-Zone.cmd'
                    }
                    Start-Process -FilePath $launch -WorkingDirectory $s.Result.Path
                }
            }
            $script:InstallSync = $null
        })

    $btnInstall.Add_Click({
            if ($script:InstallSync) { return }
            $btnInstall.Enabled = $false
            $btnBrowse.Enabled = $false
            $txtPath.Enabled = $false
            $txtDisk.Enabled = $false
            $script:WantLaunch = $chkLaunch.Checked
            $logs = [System.Collections.ArrayList]::Synchronized((New-Object System.Collections.ArrayList))
            $sync = [hashtable]::Synchronized(@{
                    Percent         = 1
                    Status          = 'Подключаюсь к Яндекс Диску...'
                    BarStyle        = 'Marquee'
                    Logs            = $logs
                    Done            = $false
                    Error           = $null
                    Result          = $null
                    Cancel          = $false
                    Cancelled       = $false
                    CurlPid         = $null
                    InstallPid      = $null
                    ZipPath         = $null
                    ZipExisted      = $false
                    ZipStartLength  = 0L
                    WorkDir         = $null
                    CreatedWorkDir  = $false
                })
            $script:InstallSync = $sync
            $btnCancel.Enabled = $true
            [void]$logs.Add((Get-Date -Format 'HH:mm:ss') + '  Установка запущена в фоне, окно не должно зависать.')
            $progressTimer.Start()

            $rs = [runspacefactory]::CreateRunspace()
            $rs.Open()
            $rs.SessionStateProxy.SetVariable('GammaSync', $sync)
            $worker = [PowerShell]::Create()
            $worker.Runspace = $rs
            $scriptFile = $PSCommandPath
            $dest = $txtPath.Text
            $url = $txtDisk.Text
            $clean = [bool]$chkClean.Checked
            [void]$worker.AddScript({
                    param($scriptFile, $dest, $url, $clean)
                    $global:GammaSync = $GammaSync
                    $ErrorActionPreference = 'Stop'
                    try {
                        if ($clean) {
                            & $scriptFile -Headless -Destination $dest -DiskUrl $url -RemoveArchives
                        }
                        else {
                            & $scriptFile -Headless -Destination $dest -DiskUrl $url
                        }
                    }
                    catch {
                        if ($_.Exception.Message -eq 'GAMMA_CANCELLED' -or $GammaSync.Cancel) {
                            $GammaSync.Cancelled = $true
                        }
                        else {
                            $GammaSync.Error = $_.Exception.Message
                        }
                    }
                    finally {
                        $GammaSync.Done = $true
                    }
                }).AddArgument($scriptFile).AddArgument($dest).AddArgument($url).AddArgument($clean)
            $script:InstallPS = $worker
            $script:InstallHandle = $worker.BeginInvoke()
        })

    $btnCancel.Add_Click({
            if (-not $script:InstallSync -or $script:InstallSync.Done) { return }
            $script:InstallSync.Cancel = $true
            $script:InstallSync.Status = 'Отмена, удаляю недокачанное...'
            $pid1 = $script:InstallSync.CurlPid
            $pid2 = $script:InstallSync.InstallPid
            if ($pid1) { Stop-Process -Id $pid1 -Force -ErrorAction SilentlyContinue }
            if ($pid2) { Stop-Process -Id $pid2 -Force -ErrorAction SilentlyContinue }
            $btnCancel.Enabled = $false
        })

    $form.Add_FormClosing({
            if ($script:InstallSync -and -not $script:InstallSync.Done) {
                $script:InstallSync.Cancel = $true
                $pid1 = $script:InstallSync.CurlPid
                $pid2 = $script:InstallSync.InstallPid
                if ($pid1) { Stop-Process -Id $pid1 -Force -ErrorAction SilentlyContinue }
                if ($pid2) { Stop-Process -Id $pid2 -Force -ErrorAction SilentlyContinue }
            }
        })

    $form.Add_Shown({ Refresh-PathInfo })
    [void]$form.ShowDialog()
}

if ($Headless) {
    try {
        $result = Invoke-GammaZoneInstall -Destination $Destination -RemoveArchives $RemoveArchives.IsPresent -DiskUrl $DiskUrl
        if ($global:GammaSync) { $global:GammaSync.Result = $result }
    }
    catch {
        if ($_.Exception.Message -eq 'GAMMA_CANCELLED' -or ($global:GammaSync -and $global:GammaSync.Cancel)) {
            Undo-SessionDownload
            if ($global:GammaSync) {
                $global:GammaSync.Cancelled = $true
                $global:GammaSync.Status = 'Загрузка отменена'
                [void]$global:GammaSync.Logs.Add((Get-Date -Format 'HH:mm:ss') + '  Отменено. Удалено то, что скачалось в этой сессии.')
            }
        }
        else {
            if ($global:GammaSync) { $global:GammaSync.Error = $_.Exception.Message }
            throw
        }
    }
    finally {
        if ($global:GammaSync) { $global:GammaSync.Done = $true }
    }
    return
}

if (-not $Console) {
    $sta = [System.Threading.Thread]::CurrentThread.GetApartmentState()
    if ($sta -ne 'STA') {
        $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $args = @('-STA', '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
        if ($Destination) { $args += @('-Destination', $Destination) }
        if ($DiskUrl) { $args += @('-DiskUrl', $DiskUrl) }
        $p = Start-Process -FilePath $ps -ArgumentList $args -Wait -PassThru
        exit $p.ExitCode
    }
    Show-GammaZoneGui
    exit 0
}

try {
    if ([string]::IsNullOrWhiteSpace($Destination)) {
        $Destination = Read-Host 'Куда установить игру? Enter — C:\Games\GAMMAZone'
        if ([string]::IsNullOrWhiteSpace($Destination)) { $Destination = 'C:\Games\GAMMAZone' }
    }
    if ([string]::IsNullOrWhiteSpace($DiskUrl) -and -not (Test-GameInstalled $Destination)) {
        $hint = Get-SavedDiskUrl
        $prompt = 'Ссылка на Яндекс Диск (её дают отдельно, не из GitHub)'
        if ($hint) { $prompt = "Ссылка на Диск. Enter — сохранённая" }
        $entered = Read-Host $prompt
        if ([string]::IsNullOrWhiteSpace($entered)) { $DiskUrl = $hint } else { $DiskUrl = $entered }
    }
    $result = Invoke-GammaZoneInstall -Destination $Destination -RemoveArchives $true -DiskUrl $DiskUrl
    Write-Host ''
    Write-Host "Готово. $($result.Path)\Play-GAMMA-Zone.cmd" -ForegroundColor Green
}
catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
