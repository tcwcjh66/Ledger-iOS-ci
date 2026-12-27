# Ledger · 云端 macOS 验收自动流水线（Windows 本机即可触发）
# 流程：读取 GitHub 令牌 -> 私有仓库临时转 public（规避私有仓库 Actions 计费限制）-> 触发 workflow_dispatch
#       -> 轮询到完成 -> 下载最新 IPA artifact -> 解压到输出目录 -> 无论成败恢复 private。
# 用法：pwsh -File Tools/Run-CloudAcceptance.ps1 -OutDir "C:\Users\16428\Doubao\chats\2026-12-28\new-chat"
param(
    [string]$Repo = 'tcwcjh66/Ledger-iOS',
    [string]$Workflow = 'ios-acceptance.yml',
    [string]$Branch = 'master',
    [string]$OutDir = '',
    [string]$TokenFile = (Join-Path $env:TEMP 'gh_token.txt'),
    [int]$PollSeconds = 25,
    [int]$TimeoutMinutes = 140
)

$ErrorActionPreference = 'Stop'
if (-not $OutDir) { $OutDir = Get-Location }
$headers = @{
    Authorization          = "Bearer $((Get-Content -LiteralPath $TokenFile -Raw).Trim())"
    'User-Agent'           = 'LedgerBuild'
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}
$api = "https://api.github.com"

function Invoke-GHApi {
    param([string]$Method = 'GET', [string]$Path, [object]$Body = $null, [string]$OutFile = '')
    $uri = if ($Path.StartsWith('http')) { $Path } else { "$api$Path" }
    $req = @{ Method = $Method; Uri = $uri; Headers = $headers }
    if ($null -ne $Body) {
        $req.Body = ($Body | ConvertTo-Json -Depth 5)
        $req.ContentType = 'application/json'
    }
    if ($OutFile) { $req.OutFile = $OutFile; return Invoke-WebRequest @req }
    return Invoke-RestMethod @req
}

$info = Invoke-GHApi -Path "/repos/$Repo"
$wasPrivate = [bool]$info.private
Write-Host "Repo $Repo private=$wasPrivate branch=$Branch"

try {
    if ($wasPrivate) {
        Invoke-GHApi -Method PATCH -Path "/repos/$Repo" -Body @{ private = $false } | Out-Null
        Write-Host '已临时切换为 public 以运行 macOS Actions（等待 15 秒让计费状态生效）'
        Start-Sleep -Seconds 15
        $probe = Invoke-GHApi -Path "/repos/$Repo"
        if ($probe.private) { throw '仓库仍为 private，Actions 会因计费限制不分配 runner' }
    }

    $before = (Invoke-GHApi -Path "/repos/$Repo/actions/workflows/$Workflow/runs?branch=$Branch&per_page=1").workflow_runs
    $previousId = if ($before) { [long]$before[0].id } else { 0 }

    Invoke-GHApi -Method POST -Path "/repos/$Repo/actions/workflows/$Workflow/dispatches" -Body @{ ref = $Branch } | Out-Null
    Write-Host "已触发 $Workflow @ $Branch，等待新 run 创建…"

    $run = $null
    $deadline = (Get-Date).AddMinutes(3)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 5
        $runs = (Invoke-GHApi -Path "/repos/$Repo/actions/workflows/$Workflow/runs?branch=$Branch&per_page=5").workflow_runs
        $candidate = $runs | Where-Object { [long]$_.id -ne $previousId } | Select-Object -First 1
        if ($candidate) { $run = $candidate; break }
    }
    if (-not $run) { throw '3 分钟内未找到新创建的 workflow run' }
    $runId = [long]$run.id
    Write-Host "Run #$runId 已创建：$($run.html_url)"

    $finishBy = (Get-Date).AddMinutes($TimeoutMinutes)
    $lastStatus = ''
    while ((Get-Date) -lt $finishBy) {
        $cur = Invoke-GHApi -Path "/repos/$Repo/actions/runs/$runId"
        $statusLine = "$($cur.status) / $($cur.conclusion)"
        if ($statusLine -ne $lastStatus) {
            Write-Host ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $statusLine)
            $lastStatus = $statusLine
        }
        if ($cur.status -eq 'completed') {
            if ($cur.conclusion -ne 'success') {
                # 打印失败 job 的末尾日志，便于本机直接定位
                $jobs = (Invoke-GHApi -Path "/repos/$Repo/actions/runs/$runId/jobs").jobs
                foreach ($j in $jobs | Where-Object { $_.conclusion -ne 'success' -and $_.conclusion -ne 'skipped' }) {
                    Write-Host "--- failed job: $($j.name) ($($j.conclusion)) ---"
                    try {
                        $logPath = Join-Path $env:TEMP "ledger_failed_job_$($j.id).log"
                        Invoke-GHApi -Path "/repos/$Repo/actions/jobs/$($j.id)/logs" -OutFile $logPath | Out-Null
                        Get-Content -LiteralPath $logPath -Tail 80 | ForEach-Object { Write-Host $_ }
                    } catch { Write-Host "无法下载 job 日志：$($_.Exception.Message)" }
                }
                throw "Cloud acceptance failed: $($cur.conclusion) ($($cur.html_url))"
            }
            Write-Host "Cloud acceptance PASSED：$($cur.html_url)"
            break
        }
        Start-Sleep -Seconds $PollSeconds
    }
    if ($lastStatus -notmatch '^completed / success') { throw "等待 CI 超时（$TimeoutMinutes 分钟），最后状态：$lastStatus" }

    $artifacts = (Invoke-GHApi -Path "/repos/$Repo/actions/runs/$runId/artifacts").artifacts
    $ipaArtifact = $artifacts | Where-Object { $_.name -like 'Ledger-iOS-v*-unsigned-ipa' } | Select-Object -First 1
    if (-not $ipaArtifact) { throw '成功 run 中未找到 IPA artifact' }
    $zip = Join-Path $env:TEMP "ledger_artifact_$($ipaArtifact.id).zip"
    Invoke-GHApi -Path "/repos/$Repo/actions/artifacts/$($ipaArtifact.id)/zip" -OutFile $zip | Out-Null
    $extract = Join-Path $env:TEMP "ledger_artifact_$($ipaArtifact.id)"
    if (Test-Path -LiteralPath $extract) { Remove-Item -LiteralPath $extract -Recurse -Force }
    Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
    $ipa = Get-ChildItem -LiteralPath $extract -Recurse -Filter '*.ipa' | Select-Object -First 1
    if (-not $ipa) { throw 'artifact 压缩包内没有 .ipa' }
    if (-not (Test-Path -LiteralPath $OutDir)) { New-Item -ItemType Directory -Path $OutDir -Force | Out-Null }
    $dst = Join-Path $OutDir $ipa.Name
    Copy-Item -LiteralPath $ipa.FullName -Destination $dst -Force
    $sha = (Get-FileHash -LiteralPath $dst -Algorithm SHA256).Hash.ToLower()
    Write-Host "IPA 已下载：$dst"
    Write-Host "SIZE=$([math]::Round((Get-Item -LiteralPath $dst).Length / 1MB, 2))MB SHA256=$sha"
    return $dst
} finally {
    if ($wasPrivate) {
        try {
            Invoke-GHApi -Method PATCH -Path "/repos/$Repo" -Body @{ private = $true } | Out-Null
            Write-Host '已恢复仓库为 private'
        } catch {
            Write-Warning "恢复 private 失败，请手动检查：$($_.Exception.Message)"
        }
    }
}