[CmdletBinding()]
param(
    [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
    [string[]]$Arguments
)

$ErrorActionPreference = "Stop"
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

if ([string]::IsNullOrWhiteSpace($env:MADC_STATE)) {
    $stateBase = if ([string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $HOME } else { $env:LOCALAPPDATA }
    $env:MADC_STATE = Join-Path $stateBase "multi-agent-dev"
}
$State = $env:MADC_STATE
if ([string]::IsNullOrWhiteSpace($env:MB_STATE)) { $env:MB_STATE = $State }
if ([string]::IsNullOrWhiteSpace($env:BROCO_HOME)) { $env:BROCO_HOME = Join-Path $State "broco" }
if ([string]::IsNullOrWhiteSpace($env:PI_CODING_AGENT_DIR)) { $env:PI_CODING_AGENT_DIR = Join-Path $State "pi" }
if ([string]::IsNullOrWhiteSpace($env:PI_OFFLINE)) { $env:PI_OFFLINE = "1" }

$policyPath = Join-Path $State "policy.json"
if ((Test-Path -LiteralPath $policyPath -PathType Leaf) -and [string]::IsNullOrWhiteSpace($env:MADC_POLICY)) {
    $env:MADC_POLICY = $policyPath
}

$toolsBin = Join-Path $State "tools\node_modules\.bin"
$env:PATH = $toolsBin + ";" + $env:PATH

$isSetup = $Arguments.Count -gt 0 -and $Arguments[0] -eq "setup"
if ($isSetup) {
    New-Item -ItemType Directory -Force -Path (Join-Path $State "tools"), $env:PI_CODING_AGENT_DIR | Out-Null
    $npm = Get-Command npm.cmd -ErrorAction SilentlyContinue
    if ($null -eq $npm) { $npm = Get-Command npm -ErrorAction SilentlyContinue }
    if ($null -eq $npm) { throw "找不到 npm。请先安装 Node.js。" }

    $env:npm_config_cache = Join-Path $State "npm-cache"
    & $npm.Source install --prefix (Join-Path $State "tools") --no-audit --no-fund --ignore-scripts --save-exact "@yanauto/broco@1.4.1" "@earendil-works/pi-coding-agent@1.12.0"
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    $broco = Join-Path $toolsBin "broco.cmd"
    if (-not (Test-Path -LiteralPath $broco -PathType Leaf)) {
        $broco = Join-Path $toolsBin "broco"
    }
    if (-not (Test-Path -LiteralPath $broco -PathType Leaf)) { throw "Broco 安装后未找到可执行文件。" }
    & $broco --version
    exit $LASTEXITCODE
}

$python = $null
$pythonPrefix = @()
$venvPython = Join-Path $ProjectRoot ".venv\Scripts\python.exe"
if (Test-Path -LiteralPath $venvPython -PathType Leaf) {
    $python = $venvPython
} else {
    $py = Get-Command py.exe -ErrorAction SilentlyContinue
    if ($null -ne $py) {
        $python = $py.Source
        $pythonPrefix = @("-3")
    } else {
        $pythonCommand = Get-Command python.exe -ErrorAction SilentlyContinue
        if ($null -eq $pythonCommand) { throw "找不到 Python 3.11+。请先运行 install.ps1。" }
        $python = $pythonCommand.Source
    }
}

$dispatch = Join-Path $ProjectRoot "src\multi_agent_dev\dispatch.py"
$invokeArgs = @($pythonPrefix) + @($dispatch) + @($Arguments)
& $python @invokeArgs
exit $LASTEXITCODE

