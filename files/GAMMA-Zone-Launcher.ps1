#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'DmitriiIsupov/StalkerGammaCoop'
$Branch = 'main'
$GitHubRaw = "https://raw.githubusercontent.com/$Repo/$Branch/files"
$GitHubZip = "https://raw.githubusercontent.com/$Repo/$Branch/files/GAMMA-Zone-Update.zip"
$RepoRoot = if ((Split-Path -Leaf $PSScriptRoot) -eq 'files') { Split-Path $PSScriptRoot } else { $PSScriptRoot }
$ConfigDir = Join-Path $env:LOCALAPPDATA 'GAMMAZone'
$ConfigPath = Join-Path $ConfigDir 'gamepath.txt'

function Test-GameInstalled([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Path 'Play-GAMMA-Zone.cmd') -PathType Leaf) -and
           (Test-Path -LiteralPath (Join-Path $Path 'Anomaly\fsgame.ltx') -PathType Leaf)
}

function Save-GamePath([string]$Path) {
    [void][IO.Directory]::CreateDirectory($ConfigDir)
    Set-Content -LiteralPath $ConfigPath -Value $Path -Encoding ASCII
}

function Get-GameRoot {
    $candidates = @()
    if ($PSScriptRoot) {
        $candidates += $PSScriptRoot
        $candidates += (Split-Path $PSScriptRoot)
    }
    if ($RepoRoot) { $candidates += $RepoRoot }
    if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
        $candidates += (Get-Content -LiteralPath $ConfigPath -Raw).Trim()
    }
    $candidates += 'C:\Games\GAMMAZone'
    foreach ($path in $candidates) {
        if (Test-GameInstalled $path) { return $path }
    }
    return $null
}

function Get-LocalVersion([string]$GameDir) {
    $file = Join-Path $GameDir 'VERSION'
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        return (Get-Content -LiteralPath $file -Raw).Trim()
    }
    return '0'
}

function Get-RemoteVersion {
    $bust = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $headers = @{
        'User-Agent'    = 'GAMMA-Zone-Launcher'
        'Cache-Control' = 'no-cache'
        'Pragma'        = 'no-cache'
    }
    $attempts = @(
        @{ Uri = "https://api.github.com/repos/$Repo/contents/files/VERSION?ref=$Branch"; Extra = @{ Accept = 'application/vnd.github.raw' } },
        @{ Uri = "$GitHubRaw/VERSION?t=$bust"; Extra = @{} },
        @{ Uri = "https://github.com/$Repo/raw/$Branch/files/VERSION?t=$bust"; Extra = @{} }
    )
    $last = $null
    foreach ($attempt in $attempts) {
        try {
            $h = @{}
            $headers.GetEnumerator() | ForEach-Object { $h[$_.Key] = $_.Value }
            $attempt.Extra.GetEnumerator() | ForEach-Object { $h[$_.Key] = $_.Value }
            return (Invoke-WebRequest -Uri $attempt.Uri -UseBasicParsing -Headers $h).Content.Trim()
        }
        catch {
            $last = $_
        }
    }
    throw $last.Exception
}

function Test-SamePath([string]$Left, [string]$Right) {
    if ([string]::IsNullOrWhiteSpace($Left) -or [string]::IsNullOrWhiteSpace($Right)) { return $false }
    try {
        return ([IO.Path]::GetFullPath($Left).TrimEnd('\', '/') -eq [IO.Path]::GetFullPath($Right).TrimEnd('\', '/'))
    }
    catch {
        return $false
    }
}

function Get-ReplaceablePath([string]$Dest) {
    if ($PSCommandPath -and (Test-SamePath $Dest $PSCommandPath)) {
        return "$Dest.new"
    }
    return $Dest
}

function Copy-Unlocked([string]$Src, [string]$Dest) {
    if (-not (Test-Path -LiteralPath $Src -PathType Leaf)) { return }
    if (Test-SamePath $Src $Dest) { return }
    $target = Get-ReplaceablePath $Dest
    try {
        Copy-Item -LiteralPath $Src -Destination $target -Force
    }
    catch {
        if (-not (Test-SamePath $target "$Dest.new")) {
            Copy-Item -LiteralPath $Src -Destination "$Dest.new" -Force -ErrorAction SilentlyContinue
        }
    }
}

function Install-ZonePatch([string]$GameDir) {
    $tempZip = Join-Path $env:TEMP 'GAMMA-Zone-Update.zip'
    $zipUrl = "$GitHubZip" + '?t=' + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    Invoke-WebRequest -Uri $zipUrl -OutFile $tempZip -UseBasicParsing -Headers @{ 'Cache-Control' = 'no-cache'; 'Pragma' = 'no-cache' }
    Expand-Archive -LiteralPath $tempZip -DestinationPath $GameDir -Force
    Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue
    $fromZip = Join-Path $GameDir 'VERSION'
    if (Test-Path -LiteralPath $fromZip -PathType Leaf) {
        $remote = (Get-Content -LiteralPath $fromZip -Raw).Trim()
    }
    else {
        $remote = Get-RemoteVersion
        Set-Content -LiteralPath $fromZip -Value $remote -Encoding ASCII
    }

    $filesDir = Join-Path $GameDir 'files'
    [void][IO.Directory]::CreateDirectory($filesDir)
    foreach ($name in @(
            'Update-GAMMA-Zone.ps1', 'Update-GAMMA-Zone.cmd',
            'GAMMA-Zone-Setup.ps1', 'GAMMA-Zone-Setup.cmd',
            'GAMMA-Zone-Launcher.ps1', 'GAMMA-Zone-Launcher.cmd'
        )) {
        $dest = Join-Path $filesDir $name
        $out = Get-ReplaceablePath $dest
        try {
            Invoke-WebRequest -Uri "$GitHubRaw/$name" -OutFile $out -UseBasicParsing
        }
        catch {
            Copy-Unlocked (Join-Path $PSScriptRoot $name) $dest
        }
    }
    foreach ($exe in @('GAMMA-Zone-Launcher.exe', 'GAMMA-Zone-Setup.exe')) {
        $src = Join-Path $RepoRoot $exe
        if (-not (Test-Path -LiteralPath $src)) { $src = Join-Path $PSScriptRoot $exe }
        Copy-Unlocked $src (Join-Path $GameDir $exe)
    }
    return $remote
}

function Start-ZoneGame([string]$GameDir) {
    $play = Join-Path $GameDir 'Play-GAMMA-Zone.cmd'
    if (-not (Test-Path -LiteralPath $play -PathType Leaf)) {
        throw 'Не найден Play-GAMMA-Zone.cmd'
    }
    Start-Process -FilePath $play -WorkingDirectory $GameDir
}

function Set-LauncherShortcut([string]$GameDir) {
    $target = Join-Path $GameDir 'GAMMA-Zone-Launcher.exe'
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) {
        $target = Join-Path $GameDir 'GAMMA-Zone-Launcher.cmd'
    }
    if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { return }
    try {
        $desktop = [Environment]::GetFolderPath('DesktopDirectory')
        $link = Join-Path $desktop 'GAMMA Zone.lnk'
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($link)
        $shortcut.TargetPath = $target
        $shortcut.WorkingDirectory = $GameDir
        $icon = Join-Path $GameDir 'Anomaly\bin\AnomalyDX11.exe'
        if (Test-Path -LiteralPath $icon) { $shortcut.IconLocation = "$icon,0" }
        $shortcut.Description = 'S.T.A.L.K.E.R. GAMMA Zone'
        $shortcut.Save()
    }
    catch { }
}

function Show-Launcher {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = 'GAMMA Zone'
    $form.Size = New-Object System.Drawing.Size(520, 390)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.BackColor = [System.Drawing.Color]::FromArgb(28, 30, 26)
    $form.ForeColor = [System.Drawing.Color]::FromArgb(232, 228, 214)
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

    $header = New-Object System.Windows.Forms.Panel
    $header.Size = New-Object System.Drawing.Size(520, 78)
    $header.BackColor = [System.Drawing.Color]::FromArgb(46, 52, 36)

    $title = New-Object System.Windows.Forms.Label
    $title.Text = 'S.T.A.L.K.E.R. GAMMA Zone'
    $title.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 16)
    $title.ForeColor = [System.Drawing.Color]::FromArgb(214, 186, 92)
    $title.Location = New-Object System.Drawing.Point(18, 12)
    $title.AutoSize = $true

    $subtitle = New-Object System.Windows.Forms.Label
    $subtitle.Text = 'Лаунчер: обновление и запуск'
    $subtitle.Location = New-Object System.Drawing.Point(20, 46)
    $subtitle.AutoSize = $true
    $subtitle.ForeColor = [System.Drawing.Color]::FromArgb(196, 196, 180)

    $lblPath = New-Object System.Windows.Forms.Label
    $lblPath.Location = New-Object System.Drawing.Point(20, 96)
    $lblPath.Size = New-Object System.Drawing.Size(360, 36)
    $lblPath.Text = 'Игра не найдена'

    $btnBrowse = New-Object System.Windows.Forms.Button
    $btnBrowse.Text = 'Папка...'
    $btnBrowse.Location = New-Object System.Drawing.Point(384, 96)
    $btnBrowse.Size = New-Object System.Drawing.Size(100, 28)
    $btnBrowse.FlatStyle = 'Flat'
    $btnBrowse.BackColor = [System.Drawing.Color]::FromArgb(62, 68, 48)
    $btnBrowse.ForeColor = $form.ForeColor

    $lblVer = New-Object System.Windows.Forms.Label
    $lblVer.Location = New-Object System.Drawing.Point(20, 138)
    $lblVer.Size = New-Object System.Drawing.Size(464, 22)
    $lblVer.Text = 'Версия: —'

    $bar = New-Object System.Windows.Forms.ProgressBar
    $bar.Location = New-Object System.Drawing.Point(20, 166)
    $bar.Size = New-Object System.Drawing.Size(464, 18)

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.Location = New-Object System.Drawing.Point(20, 192)
    $lblStatus.Size = New-Object System.Drawing.Size(464, 40)
    $lblStatus.Text = 'Проверяю обновления...'

    $chkAuto = New-Object System.Windows.Forms.CheckBox
    $chkAuto.Text = 'Ставить патч автоматически перед игрой'
    $chkAuto.Checked = $true
    $chkAuto.Location = New-Object System.Drawing.Point(20, 236)
    $chkAuto.Size = New-Object System.Drawing.Size(360, 22)
    $chkAuto.ForeColor = $form.ForeColor

    $btnPlay = New-Object System.Windows.Forms.Button
    $btnPlay.Text = 'Играть'
    $btnPlay.Location = New-Object System.Drawing.Point(20, 278)
    $btnPlay.Size = New-Object System.Drawing.Size(220, 44)
    $btnPlay.FlatStyle = 'Flat'
    $btnPlay.BackColor = [System.Drawing.Color]::FromArgb(214, 186, 92)
    $btnPlay.ForeColor = [System.Drawing.Color]::FromArgb(28, 30, 26)
    $btnPlay.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 12)
    $btnPlay.Enabled = $false

    $btnUpdate = New-Object System.Windows.Forms.Button
    $btnUpdate.Text = 'Обновить'
    $btnUpdate.Location = New-Object System.Drawing.Point(250, 278)
    $btnUpdate.Size = New-Object System.Drawing.Size(130, 44)
    $btnUpdate.FlatStyle = 'Flat'
    $btnUpdate.BackColor = [System.Drawing.Color]::FromArgb(62, 68, 48)
    $btnUpdate.ForeColor = $form.ForeColor
    $btnUpdate.Enabled = $false

    $btnSetup = New-Object System.Windows.Forms.Button
    $btnSetup.Text = 'Установщик'
    $btnSetup.Location = New-Object System.Drawing.Point(390, 278)
    $btnSetup.Size = New-Object System.Drawing.Size(94, 44)
    $btnSetup.FlatStyle = 'Flat'
    $btnSetup.BackColor = [System.Drawing.Color]::FromArgb(62, 68, 48)
    $btnSetup.ForeColor = $form.ForeColor

    $header.Controls.AddRange(@($title, $subtitle))
    $form.Controls.AddRange(@($header, $lblPath, $btnBrowse, $lblVer, $bar, $lblStatus, $chkAuto, $btnPlay, $btnUpdate, $btnSetup))

    $state = @{
        GameDir        = $null
        Local          = '0'
        Remote         = $null
        UpdateAvailable = $false
        Busy           = $false
    }

    function Set-Status([string]$Text, [int]$Percent = -1) {
        $lblStatus.Text = $Text
        if ($Percent -ge 0) {
            $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $bar.Value = [Math]::Min(100, $Percent)
        }
        [System.Windows.Forms.Application]::DoEvents()
    }

    function Set-GameDir([string]$Path) {
        $state.GameDir = $Path
        if (Test-GameInstalled $Path) {
            Save-GamePath $Path
            $lblPath.Text = $Path
            $state.Local = Get-LocalVersion $Path
            $btnPlay.Enabled = $true
        }
        else {
            $lblPath.Text = 'Игра не найдена. Укажите папку GAMMAZone.'
            $btnPlay.Enabled = $false
        }
        $lblVer.Text = "Установлено: $($state.Local)    GitHub: $(if ($state.Remote) { $state.Remote } else { '—' })"
    }

    function Update-VersionCheck {
        if (-not $state.GameDir) {
            Set-Status 'Сначала укажите папку с игрой.'
            return
        }
        Set-Status 'Проверяю GitHub...' 10
        try {
            $state.Remote = Get-RemoteVersion
            $state.Local = Get-LocalVersion $state.GameDir
            $lblVer.Text = "Установлено: $($state.Local)    GitHub: $($state.Remote)"
            $localN = 0
            $remoteN = 0
            [void][int]::TryParse($state.Local, [ref]$localN)
            [void][int]::TryParse($state.Remote, [ref]$remoteN)
            $state.UpdateAvailable = ($remoteN -gt $localN) -or ($state.Local -ne $state.Remote -and $remoteN -eq 0)
            if ($state.UpdateAvailable) {
                $btnUpdate.Enabled = $true
                Set-Status "Доступен патч $($state.Remote). Нажмите «Обновить» или «Играть»." 40
            }
            else {
                $btnUpdate.Enabled = $false
                Set-Status 'Установлена последняя версия. Можно играть.' 100
            }
        }
        catch {
            $state.UpdateAvailable = $false
            $btnUpdate.Enabled = $false
            Set-Status "Нет сети или GitHub недоступен. Игру всё равно можно запустить.`n$($_.Exception.Message)" 0
        }
    }

    function Invoke-Patch {
        if (-not $state.GameDir) { return $false }
        $state.Busy = $true
        $btnPlay.Enabled = $false
        $btnUpdate.Enabled = $false
        try {
            Set-Status 'Скачиваю патч...' 50
            $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
            [System.Windows.Forms.Application]::DoEvents()
            $ver = Install-ZonePatch $state.GameDir
            Set-LauncherShortcut $state.GameDir
            $state.Local = $ver
            $state.UpdateAvailable = $false
            $lblVer.Text = "Установлено: $($state.Local)    GitHub: $($state.Remote)"
            $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            Set-Status "Патч $ver установлен." 100
            return $true
        }
        catch {
            $bar.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            Set-Status "Ошибка обновления: $($_.Exception.Message)" 0
            [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'GAMMA Zone', 'OK', 'Error') | Out-Null
            return $false
        }
        finally {
            $state.Busy = $false
            $btnPlay.Enabled = [bool]$state.GameDir
            $btnUpdate.Enabled = $state.UpdateAvailable
        }
    }

    $btnBrowse.Add_Click({
            $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
            $dlg.Description = 'Папка GAMMAZone (рядом Play-GAMMA-Zone.cmd)'
            if ($dlg.ShowDialog() -eq 'OK') {
                Set-GameDir $dlg.SelectedPath
                Update-VersionCheck
            }
        })

    $btnUpdate.Add_Click({
            if ($state.Busy) { return }
            [void](Invoke-Patch)
        })

    $btnPlay.Add_Click({
            if ($state.Busy -or -not $state.GameDir) { return }
            if ($chkAuto.Checked -and $state.UpdateAvailable) {
                if (-not (Invoke-Patch)) { return }
            }
            try {
                Start-ZoneGame $state.GameDir
                Set-LauncherShortcut $state.GameDir
                $form.Close()
            }
            catch {
                [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'GAMMA Zone', 'OK', 'Error') | Out-Null
            }
        })

    $btnSetup.Add_Click({
            $setup = Join-Path $RepoRoot 'GAMMA-Zone-Setup.exe'
            if (-not (Test-Path -LiteralPath $setup)) {
                $setup = Join-Path $PSScriptRoot 'GAMMA-Zone-Setup.cmd'
            }
            if (Test-Path -LiteralPath $setup) {
                Start-Process -FilePath $setup -WorkingDirectory $RepoRoot
            }
            else {
                Start-Process 'https://github.com/DmitriiIsupov/StalkerGammaCoop'
            }
        })

    $form.Add_Shown({
            $found = Get-GameRoot
            if ($found) { Set-GameDir $found }
            if ($state.GameDir) { Update-VersionCheck }
            else { Set-Status 'Укажите папку игры или откройте установщик.' }
        })

    [void]$form.ShowDialog()
}

$sta = [System.Threading.Thread]::CurrentThread.GetApartmentState()
if ($sta -ne 'STA') {
    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $p = Start-Process -FilePath $ps -ArgumentList @('-STA', '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath) -Wait -PassThru
    exit $p.ExitCode
}
Show-Launcher
