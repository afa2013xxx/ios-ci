# 一键建仓库 + 推代码。用法：
#   .\push.ps1 -Repo ios-ci
# 前置：令牌已存到 C:\dsh-tmp\gh_token.txt
param(
    [string]$Repo = 'ios-ci',
    [string]$TokenFile = 'C:\dsh-tmp\gh_token.txt'
)

$ErrorActionPreference = 'Stop'
if (-not (Test-Path $TokenFile)) { throw "缺少令牌文件：$TokenFile" }
$token = (Get-Content $TokenFile -Raw).Trim()
if ($token -notmatch '^(github_pat_|ghp_)') { throw "令牌格式不对（应以 github_pat_ 或 ghp_ 开头）" }

$h = @{
    Authorization          = "Bearer $token"
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
    'User-Agent'           = 'dsh-push'
}

# 1. 确认身份
$me = Invoke-RestMethod 'https://api.github.com/user' -Headers $h
$owner = $me.login
Write-Host "账号：$owner"

# 2. 建公开仓库（已存在则跳过）
try {
    $body = @{ name = $Repo; private = $false; auto_init = $false } | ConvertTo-Json
    Invoke-RestMethod "https://api.github.com/user/repos" -Headers $h -Method Post -Body $body -ContentType 'application/json' | Out-Null
    Write-Host "已创建公开仓库：$owner/$Repo"
}
catch {
    if ($_.Exception.Response.StatusCode.value__ -eq 422) { Write-Host "仓库已存在，继续推送" }
    else { throw }
}

# 3. 推送
$remote = "https://x-access-token:$token@github.com/$owner/$Repo.git"
if (-not (Test-Path '.git')) {
    git init -b main | Out-Null
    git config user.email "$owner@users.noreply.github.com"
    git config user.name  $owner
}
git add -A
git -c core.autocrlf=false commit -m "ios simulator ci" --allow-empty | Out-Null
git branch -M main
git remote remove origin 2>$null
git remote add origin $remote
git push -u origin main --force

Write-Host ""
Write-Host "完成。打开看构建： https://github.com/$owner/$Repo/actions"
Write-Host "运行完后产物在 Actions 页面底部 Artifacts → simulator-output"
