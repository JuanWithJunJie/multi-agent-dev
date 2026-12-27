[CmdletBinding()]
param(
    [string]$StateDir,
    [string]$MigrateFrom,
    [switch]$IncludeSecrets,
    [switch]$SkipRuntimeSetup,
    [switch]$CheckOnly,
    [switch]$SkipSkill,
    [switch]$SkipPathUpdate
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path $PSScriptRoot).Path

function Find-Tool([string[]]$Names) {
    foreach ($name in $Names) {
        $candidate = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $candidate) { return $candidate }
    }
    return $null
}

function Require-Tool([string[]]$Names, [string]$Label) {
    $tool = Find-Tool $Names
    if ($null -eq $tool) { throw "缺少 $Label。请先安装后重试。" }
    return $tool
}

function Invoke-Checked([string]$Executable, [string[]]$Arguments) {
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Executable 执行失败，退出码 $LASTEXITCODE。"
    }
}

function Invoke-Python([string[]]$Arguments) {
    $allArguments = @($script:PythonPrefix) + @($Arguments)
    & $script:PythonExecutable @allArguments
    if ($LASTEXITCODE -ne 0) {
        throw "Python 命令执行失败，退出码 $LASTEXITCODE。"
    }
}

if ([string]::IsNullOrWhiteSpace($StateDir)) {
    $stateBase = if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $HOME } else { $env:LOCALAPPDATA }
    $StateDir = Join-Path $stateBase "multi-agent-dev"
}
if (-not [System.IO.Path]::IsPathRooted($StateDir)) {
    $StateDir = Join-Path (Get-Location).Path $StateDir
}
$StateDir = [System.IO.Path]::GetFullPath($StateDir)

$git = Require-Tool @("git.exe", "git") "Git"
$pythonCommand = Find-Tool @("py.exe", "python.exe", "python")
if ($null -eq $pythonCommand) { throw "缺少 Python 3.11+。请先安装 Python 并勾选 Add Python to PATH。" }

$script:PythonExecutable = $pythonCommand.Source
$script:PythonPrefix = @()
if ($pythonCommand.Name -ieq "py.exe") { $script:PythonPrefix = @("-3") }

$versionOutput = (& $script:PythonExecutable @($script:PythonPrefix) -c "import sys; print('%s.%s' % sys.version_info[:2])" | Select-Object -Last 1).ToString().Trim()
$versionParts = $versionOutput -split "\."
if ($versionParts.Count -lt 2 -or [int]$versionParts[0] -lt 3 -or ([int]$versionParts[0] -eq 3 -and [int]$versionParts[1] -lt 11)) {
    throw "Python 3.11 或更高版本是必需的，当前版本为 $versionOutput。"
}

$node = Find-Tool @("node.exe", "node")
$npm = Find-Tool @("npm.cmd", "npm.exe", "npm")
if ($null -eq $node -or $null -eq $npm) {
    if (-not $CheckOnly -and -not $SkipRuntimeSetup) {
        throw "缺少 Node.js/npm。请先安装 Node.js 20 或更高版本，或使用 -SkipRuntimeSetup。"
    }
    Write-Warning "没有检测到 Node.js/npm。跳过 Broco 和 Pi 的运行时安装。"
}

$codex = Find-Tool @("codex.exe", "codex")
$agy = Find-Tool @("agy.exe", "agy")
if ($null -eq $codex) { Write-Warning "没有检测到 codex。安装完成后请单独安装并登录 Codex。" }
if ($null -eq $agy) { Write-Warning "没有检测到 agy。安装完成后请单独安装并登录 agy。" }

Write-Host "依赖检查通过"
Write-Host "Git $($git.Source)"
Write-Host "Python $versionOutput"
if ($null -ne $node) { Write-Host "Node $($node.Source)" }
if ($null -ne $npm) { Write-Host "npm $($npm.Source)" }

if ($CheckOnly) {
    exit 0
}

New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
$env:MADC_STATE = $StateDir
$env:MB_STATE = $StateDir
$env:BROCO_HOME = Join-Path $StateDir "broco"
$env:PI_CODING_AGENT_DIR = Join-Path $StateDir "pi"
$env:PI_OFFLINE = "1"

$venvDir = Join-Path $RepoRoot ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"
if (-not (Test-Path -LiteralPath $venvPython -PathType Leaf)) {
    Invoke-Python @("-m", "venv", $venvDir)
}
if (-not (Test-Path -LiteralPath $venvPython -PathType Leaf)) {
    throw "虚拟环境创建失败，未找到 $venvPython。"
}
Invoke-Checked $venvPython @("-m", "pip", "install", "--disable-pip-version-check", "--no-deps", "-e", $RepoRoot)

if (-not $SkipPathUpdate) {
    $venvScripts = Join-Path $venvDir "Scripts"
    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
    $pathParts = @()
    if (-not [string]::IsNullOrWhiteSpace($userPath)) {
        $pathParts = @($userPath -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }
    $pathAlreadyPresent = $false
    foreach ($part in $pathParts) {
        if ([StringComparer]::OrdinalIgnoreCase.Equals($part, $venvScripts)) {
            $pathAlreadyPresent = $true
            break
        }
    }
    if (-not $pathAlreadyPresent) {
        [Environment]::SetEnvironmentVariable("Path", (($pathParts + $venvScripts) -join ";"), "User")
        Write-Host "已将虚拟环境加入用户 PATH。重新打开 PowerShell 或 Codex 后生效。"
    }
    $env:PATH = $venvScripts + ";" + $env:PATH
}

if (-not $SkipRuntimeSetup) {
    $madc = Join-Path $RepoRoot "bin\madc.ps1"
    & $madc setup
    if ($LASTEXITCODE -ne 0) { throw "Broco/Pi 安装失败，退出码 $LASTEXITCODE。" }
}

if (-not $SkipSkill) {
    $skillSource = Join-Path $RepoRoot "skills\multi-agent-dev\SKILL.md"
    if (-not (Test-Path -LiteralPath $skillSource -PathType Leaf)) { throw "找不到 Skill 文件 $skillSource。" }
    $skillDestinationDir = Join-Path $HOME ".codex\skills\multi-agent-dev"
    New-Item -ItemType Directory -Force -Path $skillDestinationDir | Out-Null
    Copy-Item -LiteralPath $skillSource -Destination (Join-Path $skillDestinationDir "SKILL.md") -Force
    Write-Host "Skill 已安装到 $skillDestinationDir"
}

if (-not [string]::IsNullOrWhiteSpace($MigrateFrom)) {
    $migrationSource = (Resolve-Path $MigrateFrom).Path
    $migrationRecord = @{
        source = $migrationSource
        migratedAt = [DateTime]::UtcNow.ToString("o")
        includeSecrets = [bool]$IncludeSecrets
        copied = @()
        skippedSecrets = @()
    }

    $policyCandidates = @(
        (Join-Path $migrationSource "policy.json"),
        (Join-Path $migrationSource "examples\policy.json"),
        (Join-Path $migrationSource "config\policy.json")
    )
    foreach ($candidate in $policyCandidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            Copy-Item -LiteralPath $candidate -Destination (Join-Path $StateDir "policy.json") -Force
            $migrationRecord.copied += "policy.json"
            break
        }
    }

    $migrationDir = Join-Path $StateDir "migrated"
    New-Item -ItemType Directory -Force -Path $migrationDir | Out-Null
    foreach ($fileName in @(".env.madc", "config.json", "install.json")) {
        $candidate = Join-Path $migrationSource $fileName
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            Copy-Item -LiteralPath $candidate -Destination (Join-Path $migrationDir $fileName) -Force
            $migrationRecord.copied += "migrated/$fileName"
        }
    }

    $sourceSkill = Join-Path $migrationSource "skills\multi-agent-dev\SKILL.md"
    if (Test-Path -LiteralPath $sourceSkill -PathType Leaf) {
        $skillDestinationDir = Join-Path $HOME ".codex\skills\multi-agent-dev"
        New-Item -ItemType Directory -Force -Path $skillDestinationDir | Out-Null
        Copy-Item -LiteralPath $sourceSkill -Destination (Join-Path $skillDestinationDir "SKILL.md") -Force
        $migrationRecord.copied += "Codex Skill"
    }

    foreach ($secretDir in @("pi", "broco")) {
        $sourceDir = Join-Path $migrationSource $secretDir
        if (Test-Path -LiteralPath $sourceDir -PathType Container) {
            if ($IncludeSecrets) {
                $destinationDir = Join-Path $StateDir $secretDir
                New-Item -ItemType Directory -Force -Path $destinationDir | Out-Null
                Get-ChildItem -LiteralPath $sourceDir -Force | Copy-Item -Destination $destinationDir -Recurse -Force
                $migrationRecord.copied += $secretDir
            } else {
                $migrationRecord.skippedSecrets += $secretDir
                Write-Warning "跳过 $secretDir。它可能包含登录凭据。需要时显式添加 -IncludeSecrets。"
            }
        }
    }

    $migrationPath = Join-Path $StateDir "migration.json"
    $migrationRecord | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $migrationPath -Encoding UTF8
    Write-Host "配置迁移记录已写入 $migrationPath"
}

$installRecord = @{
    repository = $RepoRoot
    state = $StateDir
    installedAt = [DateTime]::UtcNow.ToString("o")
    skill = (Join-Path $HOME ".codex\skills\multi-agent-dev\SKILL.md")
    runtimeSetup = (-not $SkipRuntimeSetup)
}
$installRecord | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $StateDir "install.json") -Encoding UTF8

Write-Host ""
Write-Host "multi-agent-dev Windows 安装完成"
Write-Host "运行帮助"
Write-Host "  .\bin\multi-agent.ps1 --help"
Write-Host "运行离线路由预览"
Write-Host "  .\bin\madc.ps1 demo examples\sqlbot-task.md --gpt 80 --gemini 65"

