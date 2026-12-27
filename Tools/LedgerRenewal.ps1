param(
    [switch]$RegisterTask,
    [switch]$Install,
    [switch]$DownloadLatest,
    [switch]$VerifyOnly,
    [string]$IpaPath = '',
    [switch]$Quiet
)

# Ledger · 免费 Apple ID 7 天签名续期管家
# 用法：
#   powershell -ExecutionPolicy Bypass -File Tools\LedgerRenewal.ps1            # 查看剩余天数并提醒
#   powershell -ExecutionPolicy Bypass -File Tools\LedgerRenewal.ps1 -Install   # 一键签名并覆盖安装最新 IPA
#   powershell -ExecutionPolicy Bypass -File Tools\LedgerRenewal.ps1 -RegisterTask  # 注册每天 10:00 自动提醒
#   powershell -ExecutionPolicy Bypass -File Tools\LedgerRenewal.ps1 -VerifyOnly    # 一键校验最新 IPA 完整性并写入续期记录
#   powershell -ExecutionPolicy Bypass -File Tools\LedgerRenewal.ps1 -Install -IpaPath <ipa>  # 校验后调用 Sideloadly 重签

$ErrorActionPreference = 'Stop'
$script:RepoRoot = Split-Path -Parent $PSScriptRoot
$script:ChatRoot = Split-Path -Parent $script:RepoRoot
$script:DbPath = Join-Path $env:LOCALAPPDATA 'Sideloadly\installations.db'
$script:SideloadlyExe = Join-Path $env:LOCALAPPDATA 'Sideloadly\sideloadly.exe'
$script:TaskName = 'Ledger 签名续期提醒'
$script:HistoryDir = Join-Path $env:LOCALAPPDATA 'LedgerRenewal'
$script:HistoryFile = Join-Path $script:HistoryDir 'history.jsonl'

function Show-Notice([string]$Message, [string]$Title = 'Ledger 签名续期管家', [bool]$AskInstall = $false) {
    Add-Type -AssemblyName System.Windows.Forms | Out-Null
    if ($AskInstall) {
        $r = [System.Windows.Forms.MessageBox]::Show($Message, $Title, [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Info)
        return ($r -eq [System.Windows.Forms.DialogResult]::Yes)
    }
    if (-not $Quiet) {
        [System.Windows.Forms.MessageBox]::Show($Message, $Title, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
    }
    return $false
}

function Get-LedgerInstallInfo {
    if (-not (Test-Path -LiteralPath $script:DbPath)) { return $null }
    $helper = Join-Path $PSScriptRoot 'ledger_install_info.py'
    $out = & python $helper $script:DbPath 2>$null
    if (-not $out) { return $null }
    try { return $out | ConvertFrom-Json } catch { return $null }
}

function Get-LatestIpaPath {
    $candidates = @()
    $candidates += Get-ChildItem -LiteralPath $script:ChatRoot -Filter 'Ledger-iOS-v*-unsigned.ipa' -File -ErrorAction SilentlyContinue
    $candidates += Get-ChildItem -LiteralPath (Join-Path $script:RepoRoot 'build') -Filter 'Ledger-iOS-v*-unsigned.ipa' -File -ErrorAction SilentlyContinue
    return ($candidates | Sort-Object LastWriteTime -Descending | Select-Object -First 1)
}

# v7.3：IPA 一键校验（主 App + Share/Widgets + Watch + Watch 表盘小组件），返回版本 / UUID / SHA256
function Test-LedgerIpaPackage([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { throw "IPA 不存在：$Path" }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $fi = Get-Item -LiteralPath $Path
    $zip = [System.IO.Compression.ZipFile]::OpenRead($fi.FullName)
    try { $names = @($zip.Entries | ForEach-Object { $_.FullName }) } finally { $zip.Dispose() }
    $required = @(
        'Payload/XiaoManLedger.app/XiaoManLedger',
        'Payload/XiaoManLedger.app/PlugIns/XiaoManShare.appex/XiaoManShare',
        'Payload/XiaoManLedger.app/PlugIns/XiaoManWidgets.appex/XiaoManWidgets',
        'Payload/XiaoManLedger.app/Watch/LedgerWatch.app/LedgerWatch',
        'Payload/XiaoManLedger.app/Watch/LedgerWatch.app/PlugIns/LedgerWatchWidgets.appex/LedgerWatchWidgets'
    )
    $missing = @($required | Where-Object { $names -notcontains $_ })
    $m = [regex]::Match($fi.Name, 'Ledger-iOS-v(\d+\.\d+\.\d+)-unsigned\.ipa')
    $ver = if ($m.Success) { $m.Groups[1].Value } else { '' }
    $sha = (Get-FileHash -LiteralPath $fi.FullName -Algorithm SHA256).Hash.ToLower()
    return [pscustomobject]@{
        Path = $fi.FullName
        Name = $fi.Name
        Version = $ver
        SizeBytes = $fi.Length
        Sha256 = $sha
        EntryCount = $names.Count
        Missing = $missing
        IsValid = ($missing.Count -eq 0 -and $ver -ne '')
        VerifiedAt = (Get-Date).ToString('o')
    }
}

function Save-RenewalRecord([object]$Meta, [string]$Action, [string]$Note = '') {
    try {
        if (-not (Test-Path -LiteralPath $script:HistoryDir)) { New-Item -ItemType Directory -Path $script:HistoryDir -Force | Out-Null }
        $install = Get-LedgerInstallInfo
        $record = [ordered]@{
            action = $Action
            at = (Get-Date).ToString('o')
            ipa = $Meta.Name
            version = $Meta.Version
            sizeBytes = $Meta.SizeBytes
            sha256 = $Meta.Sha256
            valid = $Meta.IsValid
            missing = @($Meta.Missing)
            installedVersion = if ($install) { $install.version } else { '' }
            installedAt = if ($install) { $install.last_updated } else { '' }
            note = $Note
        }
        Add-Content -LiteralPath $script:HistoryFile -Value ($record | ConvertTo-Json -Compress -Depth 4) -Encoding UTF8
        $latest = Join-Path $script:HistoryDir 'latest_verified.json'
        $record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $latest -Encoding UTF8
    } catch {
        if (-not $Quiet) { Write-Host "写入续期记录失败（不影响安装）：$($_.Exception.Message)" }
    }
}

function Show-RenewalToast([string]$Title, [string]$Message) {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $icon = New-Object System.Windows.Forms.NotifyIcon
        $icon.Icon = [System.Drawing.SystemIcons]::Information
        $icon.BalloonTipTitle = $Title
        $icon.BalloonTipText = $Message
        $icon.Visible = $true
        $icon.ShowBalloonTip(10000)
        Start-Sleep -Seconds 7
        $icon.Dispose()
    } catch {
        Write-Host "$Title：$Message"
    }
}

function Save-LatestIpaFromActions {
    $tokenFile = Join-Path $env:TEMP 'gh_token.txt'
    if (-not (Test-Path -LiteralPath $tokenFile)) {
        Show-Notice "未找到 GitHub 登录令牌，无法自动下载最新 IPA。请先构建或手动把 IPA 放到：`n$script:ChatRoot"
        return $null
    }
    $token = (Get-Content -LiteralPath $tokenFile -Raw).Trim()
    $h = @{ Authorization = "Bearer $token"; 'User-Agent' = 'ledger-renewal'; Accept = 'application/vnd.github+json' }
    try {
        $runs = Invoke-RestMethod -Uri 'https://api.github.com/repos/tcwcjh66/Ledger-iOS/actions/workflows/ios-acceptance.yml/runs?branch=master&status=success&per_page=1' -Headers $h
        $run = $runs.workflow_runs | Select-Object -First 1
        if (-not $run) { throw '还没有成功的云端构建' }
        $arts = (Invoke-RestMethod -Uri "https://api.github.com/repos/tcwcjh66/Ledger-iOS/actions/runs/$($run.id)/artifacts" -Headers $h).artifacts
        $art = $arts | Where-Object { $_.name -eq 'Ledger-iOS-v7.3-unsigned-ipa' } | Select-Object -First 1
        if (-not $art) { $art = $arts | Where-Object { $_.name -like 'Ledger-iOS-v*-unsigned-ipa' } | Select-Object -First 1 }
        if (-not $art) { throw '最新构建里没有 IPA artifact' }
        $zip = Join-Path $env:TEMP 'ledger_renewal_ipa.zip'
        Invoke-WebRequest -Uri "https://api.github.com/repos/tcwcjh66/Ledger-iOS/actions/artifacts/$($art.id)/zip" -Headers $h -OutFile $zip
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $extract = Join-Path $env:TEMP ('ledger_renewal_' + [guid]::NewGuid().ToString('N'))
        [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $extract)
        $ipa = Get-ChildItem -LiteralPath $extract -Recurse -Filter '*.ipa' | Select-Object -First 1
        if (-not $ipa) { throw '压缩包里没有 IPA' }
        $dst = Join-Path $script:ChatRoot 'Ledger-iOS-v7.3.0-unsigned.ipa'
        Copy-Item -LiteralPath $ipa.FullName -Destination $dst -Force
        return (Get-Item -LiteralPath $dst)
    } catch {
        Show-Notice "自动下载最新 IPA 失败：`n$($_.Exception.Message)"
        return $null
    }
}

function Install-LedgerIpa([string]$IpaPath) {
    if (-not $IpaPath -or -not (Test-Path -LiteralPath $IpaPath)) {
        Show-Notice '没有找到可用 IPA，请先构建项目。'
        return $false
    }
    $meta = Test-LedgerIpaPackage $IpaPath
    if (-not $meta.IsValid) {
        Show-Notice ("IPA 校验失败，缺少条目：
" + ($meta.Missing -join "
") + "
请重新下载完整安装包。") 'Ledger 续签校验'
        Save-RenewalRecord $meta 'install-blocked' 'IPA 校验失败'
        return $false
    }
    Write-Host "✓ IPA 校验通过：v$($meta.Version) · $($meta.SizeBytes) 字节 · SHA256 $($meta.Sha256)"
    if (-not (Test-Path -LiteralPath $script:SideloadlyExe)) {
        Show-Notice "没有找到 Sideloadly：$script:SideloadlyExe"
        return $false
    }
    Add-Type -AssemblyName UIAutomationClient
    Add-Type -AssemblyName UIAutomationTypes
    if (-not ('LedgerNativeClick' -as [type])) {
        Add-Type @'
using System; using System.Runtime.InteropServices;
public static class LedgerNativeClick {
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X,int Y);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f,uint dx,uint dy,uint d,UIntPtr e);
    public static void Click(int x,int y){ SetCursorPos(x,y); mouse_event(2,0,0,0,UIntPtr.Zero); mouse_event(4,0,0,0,UIntPtr.Zero); }
}
'@
    }
    $p = Get-Process -Name 'sideloadly' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $p) {
        $p = Start-Process -FilePath $script:SideloadlyExe -PassThru
        Start-Sleep -Seconds 4
        $p = Get-Process -Name 'sideloadly' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    }
    if (-not $p) { Show-Notice 'Sideloadly 窗口没有启动成功。'; return $false }
    $root = [System.Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    $all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    if ($all.Count -lt 2) { Show-Notice 'Sideloadly 界面没有准备好，请手动选择 IPA 安装。'; return $false }
    $all.Item(1).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Seconds 3
    $dlg = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::NameProperty, 'Choose IPA File')))
    if (-not $dlg) { Show-Notice '没有弹出 IPA 选择窗口，请手动选择 IPA。'; return $false }
    $edit = $dlg.FindFirst([System.Windows.Automation.TreeScope]::Descendants, (New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, '1148')))
    $rect = $edit.Current.BoundingRectangle
    [LedgerNativeClick]::Click([int]($rect.X + $rect.Width / 2), [int]($rect.Y + $rect.Height / 2))
    Start-Sleep -Milliseconds 350
    Set-Clipboard -Value (Resolve-Path -LiteralPath $IpaPath).Path
    $wsh = New-Object -ComObject WScript.Shell
    $wsh.SendKeys('^a'); Start-Sleep -Milliseconds 120
    $wsh.SendKeys('^v'); Start-Sleep -Milliseconds 350
    $wsh.SendKeys('{ENTER}'); Start-Sleep -Seconds 4
    $all2 = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $start = $null
    for ($i = 0; $i -lt $all2.Count; $i++) {
        $e = $all2.Item($i)
        if ($e.Current.ControlType -eq [System.Windows.Automation.ControlType]::Button -and $e.Current.Name -eq 'Start') { $start = $e; break }
    }
    if (-not $start) { Show-Notice '没有找到 Sideloadly 的 Start 按钮。'; return $false }
    $start.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $installMeta = Test-LedgerIpaPackage $IpaPath
    Save-RenewalRecord $installMeta 'install-started' "Sideloadly 已点击 Start，7 天后到期"
    Show-Notice "已开始用 Sideloadly 重新签名安装 Ledger。`n请保持数据线和 iPhone 解锁，等 Sideloadly 显示 100% 即完成。" 'Ledger 正在续签'
    return $true
}

if ($RegisterTask) {
    $scriptPath = $PSCommandPath
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$scriptPath`" -Quiet"
    $trigger = New-ScheduledTaskTrigger -Daily -At 10:00
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
    Register-ScheduledTask -TaskName $script:TaskName -Action $action -Trigger $trigger -Settings $settings -Force | Out-Null
    $shortcutPath = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Ledger 续签管家.lnk'
    $wsh = New-Object -ComObject WScript.Shell
    $sc = $wsh.CreateShortcut($shortcutPath)
    $sc.TargetPath = 'powershell.exe'
    $sc.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""
    $sc.WorkingDirectory = $script:RepoRoot
    $sc.IconLocation = "$env:SystemRoot\System32\imageres.dll,102"
    $sc.Description = 'Ledger 免费签名 7 天续期管家'
    $sc.Save()
    Write-Host "✅ 已注册每日 10:00 续期检查，并创建桌面快捷方式：$shortcutPath"
    return
}

$info = Get-LedgerInstallInfo
$daysLeft = $null
$expiry = $null
if ($info -and $info.last_updated) {
    try {
        $last = [datetimeoffset]::Parse($info.last_updated, [Globalization.CultureInfo]::InvariantCulture).LocalDateTime
        $ttlDays = if ($info.known_ttl) { [double]$info.known_ttl } else { 7 }
        $expiry = $last.AddDays($ttlDays)
        $daysLeft = [math]::Floor(($expiry - (Get-Date)).TotalDays)
    } catch { }
}

if ($DownloadLatest) {
    $ipa = Save-LatestIpaFromActions
    if ($ipa) { Write-Host "✅ 已下载最新 IPA：$($ipa.FullName)" }
}

function Resolve-LedgerIpa {
    if ($IpaPath -and (Test-Path -LiteralPath $IpaPath)) { return (Get-Item -LiteralPath $IpaPath) }
    $p = Get-LatestIpaPath
    if (-not $p) { $p = Save-LatestIpaFromActions }
    return $p
}

if ($VerifyOnly) {
    $ipa = Resolve-LedgerIpa
    if (-not $ipa) { Write-Host '❌ 没有找到 IPA，请先构建或下载。'; exit 1 }
    $meta = Test-LedgerIpaPackage $ipa.FullName
    Save-RenewalRecord $meta 'verify-only' ''
    Write-Host "IPA：$($meta.Name)"
    Write-Host "版本：v$($meta.Version) · 大小：$($meta.SizeBytes) 字节 · 条目：$($meta.EntryCount)"
    Write-Host "SHA256：$($meta.Sha256)"
    Write-Host "校验：$(if ($meta.IsValid) { '✅ 通过（Share / Widgets / Watch / Watch 表盘小组件 完整）' } else { '❌ 缺少 ' + ($meta.Missing -join ', ') })"
    Write-Host "记录：$script:HistoryFile"
    if (-not $meta.IsValid) { exit 1 }
    return
}

if ($Install) {
    $ipa = Resolve-LedgerIpa
    if ($ipa) {
        $ok = Install-LedgerIpa $ipa.FullName
        if (-not $ok) { exit 1 }
    }
    return
}

if (-not $info) {
    $msg = "还没有在 Sideloadly 安装库里找到 Ledger 记录。`n安装过一次后，这里会自动显示剩余签名天数。"
    [void](Show-Notice $msg)
    exit 0
}

$status = if ($null -eq $daysLeft) {
    "已安装 Ledger $($info.version)，但无法读取安装时间。"
} elseif ($daysLeft -lt 0) {
    "⚠️ Ledger 的免费签名已过期 $([math]::Abs([int]$daysLeft)) 天，需要立刻重新签名安装。"
} elseif ($daysLeft -le 2) {
    "⚠️ Ledger 签名只剩 $([int]$daysLeft) 天（$($expiry.ToString('MM月dd日 HH:mm')) 到期）。`n现在重新签名安装最稳妥，避免记账时突然打不开。"
} else {
    "Ledger 当前签名还剩 $([int]$daysLeft) 天（$($expiry.ToString('MM月dd日 HH:mm')) 到期）。`n到期前 48 小时会再次提醒，也可以随时点下面按钮提前续签。"
}
$message = "$status`n`n点「是」立即重新签名并覆盖安装（保留账本数据）；点「否」仅关闭。"
if ($Quiet -and $daysLeft -gt 2) { exit 0 }
if ($Quiet -and $daysLeft -le 2) {
    # 计划任务静默模式：弹出 Windows 通知中心倒计时提醒，不阻塞后台任务
    Show-RenewalToast 'Ledger 签名即将到期' "$status 请打开桌面「Ledger 续签管家」重新签名。"
    exit 0
}
$wantInstall = Show-Notice $message 'Ledger 签名续期管家' $true
if ($wantInstall) {
    $ipa = Resolve-LedgerIpa
    if ($ipa) { [void](Install-LedgerIpa $ipa.FullName) }
}

