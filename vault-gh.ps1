# 从 gh-bridge 保险库取凭证执行 GitHub 操作。
# 凭证只在本进程内存里出现，绝不打印、绝不写进 .git/config。
param(
    [ValidateSet('status', 'create', 'push', 'runs', 'jobs')]
    [string]$Action = 'status',
    [string]$Repo = 'ios-ci',
    [long]$RunId = 0,
    [string]$Dir = 'H:\新建文件夹 (32)\新建文件夹\ios-ci'
)

$ErrorActionPreference = 'Stop'

. 'H:\新建文件夹 (32)\新建文件夹\gh-bridge\vault-lib.ps1'
$vault = 'H:\工作台\home\.secrets\github\state.bin'
$payload = Read-GhBridgePayload -Path $vault | ConvertFrom-Json
$token = $payload.t
if ($token -notmatch '^(github_pat_|ghp_)') { throw '保险库里的值不是 PAT 格式' }

$h = @{
    Authorization          = "Bearer $token"
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
    'User-Agent'           = 'dsh-vault'
}

$me = Invoke-RestMethod 'https://api.github.com/user' -Headers $h
$owner = $me.login

switch ($Action) {
    'status' {
        "login = $owner"
        try {
            $r = Invoke-RestMethod "https://api.github.com/repos/$owner/$Repo" -Headers $h
            "仓库 = $owner/$Repo  已存在  private=$($r.private)  default=$($r.default_branch)"
        }
        catch { "仓库 $owner/$Repo 不存在（HTTP $($_.Exception.Response.StatusCode.value__)）" }
    }

    'create' {
        try {
            $body = @{ name = $Repo; private = $false; auto_init = $false } | ConvertTo-Json
            $r = Invoke-RestMethod 'https://api.github.com/user/repos' -Headers $h -Method Post -Body $body -ContentType 'application/json'
            "已创建：$($r.full_name)  public=$(-not $r.private)  url=$($r.html_url)"
        }
        catch {
            $code = $_.Exception.Response.StatusCode.value__
            if ($code -eq 422) { "仓库已存在，跳过创建" }
            else { "创建失败 HTTP $code —— 令牌缺少 Administration 权限，请在网页手动建：https://github.com/new" }
        }
    }

    'push' {
        Push-Location $Dir
        try {
            $basic = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("x-access-token:$token"))
            if (-not (Test-Path '.git')) {
                git init -b main | Out-Null
                git config user.email "$owner@users.noreply.github.com"
                git config user.name $owner
                git config core.hooksPath '.git\.no-hooks'
            }
            git add -A
            $msg = "ios simulator ci $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
            git -c core.autocrlf=false commit -m $msg --allow-empty | Out-Null
            git branch -M main
            $remote = "https://github.com/$owner/$Repo.git"
            git remote remove origin 2>$null
            git remote add origin $remote
            git -c "http.extraheader=AUTHORIZATION: basic $basic" push -u origin main --force 2>&1 | ForEach-Object { $_ -replace [regex]::Escape($token), '[REDACTED]' }
            "推送完成：https://github.com/$owner/$Repo"
        }
        finally { Pop-Location }
    }

    'runs' {
        Start-Sleep -Seconds 5
        $r = Invoke-RestMethod "https://api.github.com/repos/$owner/$Repo/actions/runs?per_page=5" -Headers $h
        if ($r.total_count -eq 0) { '还没有运行记录' }
        else {
            $r.workflow_runs | ForEach-Object {
                "[{0}] {1}  {2}  {3}  {4}" -f $_.id, $_.name, $_.status, $_.conclusion, $_.head_sha.Substring(0, 7)
            }
        }
    }

    'jobs' {
        $rid = $RunId
        if (-not $rid) {
            $rr = Invoke-RestMethod "https://api.github.com/repos/$owner/$Repo/actions/runs?per_page=1" -Headers $h
            $rid = $rr.workflow_runs[0].id
        }
        "run = $rid"
        $j = Invoke-RestMethod "https://api.github.com/repos/$owner/$Repo/actions/runs/$rid/jobs" -Headers $h
        foreach ($job in $j.jobs) {
            "job: $($job.name)  status=$($job.status)  conclusion=$($job.conclusion)  runner=$($job.runner_name)"
            foreach ($s in $job.steps) { "   - $($s.number). $($s.name)  => $($s.conclusion)" }
        }
    }
}

# 清理内存
Remove-Variable token -ErrorAction SilentlyContinue
$payload = $null
