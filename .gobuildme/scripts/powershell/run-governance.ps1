# Purpose : Thin bridge to the Python governance runner.
# Why     : Shell scripts should delegate gate evaluation to the canonical
#           Python runner instead of reimplementing gate logic in PowerShell.
# How     : Calls `gobuildme governance run` with the appropriate flags
#           and returns its exit code. Falls back gracefully if the CLI
#           is not available.
#
# Usage:
#   pwsh -File scripts/powershell/run-governance.ps1 [-Feature SLUG] [-Gates GATE1,GATE2] [-WorkflowMode MODE] [-Json]
#
# Exit codes:
#   0  — all gates passed (or warn-only failures)
#   1  — at least one blocking gate failed
#   2  — governance CLI not available (caller should fall back to shell logic)

param(
    [string]$Feature = "",
    [string]$Gates = "",
    [string]$WorkflowMode = "",
    [switch]$Json
)

$ErrorActionPreference = "Stop"
$script:CommonPath = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $script:CommonPath -PathType Leaf) {
    . $script:CommonPath
}

# --- Locate the gobuildme CLI ---
$GbmCli = $null
$PythonCmd = $null
if (Get-Command Resolve-PythonCmd -ErrorAction SilentlyContinue) {
    $PythonCmd = Resolve-PythonCmd
}
if ($PythonCmd) {
    $GbmCli = "python"
}

if (-not $GbmCli) {
    Write-Host "INFO: gobuildme CLI not available - governance bridge cannot run." -ForegroundColor Yellow
    exit 2
}

# --- Build arguments ---
$GovArgs = @("governance", "run")

if ($Feature) {
    $GovArgs += @("--feature", $Feature)
}
if ($Gates) {
    $GovArgs += @("--gates", $Gates)
}
if ($WorkflowMode) {
    $GovArgs += @("--workflow-mode", $WorkflowMode)
}
if ($Json) {
    $GovArgs += "--json"
}

# --- Execute ---
if ($GbmCli -eq "python") {
    Invoke-GoBuildMePython -m gobuildme_cli @GovArgs
}

exit $LASTEXITCODE
