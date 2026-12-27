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

$toolsBin = Join-Path $State "tools\node_modules\.bin"
$env:PATH = $toolsBin + ";" + $env:PATH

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

$entry = Join-Path $ProjectRoot "src\multi_agent_dev\multi_agent.py"
$invokeArgs = @($pythonPrefix) + @($entry) + @($Arguments)
& $python @invokeArgs
exit $LASTEXITCODE

