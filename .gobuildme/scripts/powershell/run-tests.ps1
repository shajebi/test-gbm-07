#!/usr/bin/env pwsh
# Purpose : Execute language-aware tests from PowerShell.
# Why     : Provides `/tests` parity for Windows shells without invoking bash.
# How     : Detects active ecosystems, runs best-known test commands, and emits summary objects.

[CmdletBinding()]
param(
  [switch]$Json,
  [int]$Threshold
)
$ErrorActionPreference = 'Stop'
$commonScript = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $commonScript) {
  . $commonScript
}

$repoRoot = $null
try {
  $gitRoot = git rev-parse --show-toplevel 2>$null
  if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace("$gitRoot")) {
    $repoRoot = "$gitRoot".Trim()
  }
} catch {
  $repoRoot = $null
}
if ([string]::IsNullOrWhiteSpace($repoRoot)) {
  $repoRoot = (Get-Location).Path
}
Set-Location -LiteralPath $repoRoot

# Capture detected stacks and command outcomes for reporting.
$detected = @()
$results = @()
$overallExit = 0

function Add-Result {
  param([string]$name,[string]$command,[int]$exit)
  $script:results += [ordered]@{ name=$name; command=$command; exit_code=$exit }
}

function Resolve-PythonCmd {
  if (Test-Path ".venv/Scripts/python.exe") { return ".venv/Scripts/python.exe" }
  if (Test-Path ".venv/bin/python") { return ".venv/bin/python" }
  $py3 = Get-Command python3 -ErrorAction SilentlyContinue
  if ($py3) { return $py3.Source }
  $py = Get-Command python -ErrorAction SilentlyContinue
  if ($py) { return $py.Source }
  return $null
}

# Detect
$hasPy = (Test-Path pyproject.toml) -or (Test-Path pytest.ini) -or (Test-Path setup.py) -or (Test-Path tox.ini) -or (Test-Path conftest.py) -or (Test-Path requirements.txt) -or (Test-Path requirements-dev.txt)
if (-not $hasPy -and (Test-Path tests)) {
  $hasPy = @(Get-ChildItem tests -Recurse -Include *.py,conftest.py -File -ErrorAction SilentlyContinue).Count -gt 0
}
$hasNode = Test-Path package.json
$hasGo = Test-Path go.mod
$hasRust = Test-Path Cargo.toml
$hasMaven = Test-Path pom.xml
$hasGradle = (Test-Path build.gradle) -or (Test-Path build.gradle.kts) -or (Test-Path gradlew)

if ($hasPy) { $detected += 'python-pytest' }
if ($hasNode) { $detected += 'node' }
if ($hasGo) { $detected += 'go' }
if ($hasRust) { $detected += 'rust' }
if ($hasMaven) { $detected += 'maven' }
if ($hasGradle) { $detected += 'gradle' }

# Run a command if available and record the exit code.
function Try-Run {
  param([string]$name, [string[]]$cmd)
  $cmdStr = ($cmd -join ' ')
  try {
    if ($Json) {
      $stdoutPath = [System.IO.Path]::GetTempFileName()
      $stderrPath = [System.IO.Path]::GetTempFileName()
      try {
        if ($cmd.Length -gt 1) {
          & $cmd[0] @($cmd[1..($cmd.Length - 1)]) 1>$stdoutPath 2>$stderrPath
        } else {
          & $cmd[0] 1>$stdoutPath 2>$stderrPath
        }
        $exitCode = $LASTEXITCODE
      } finally {
        Remove-Item $stdoutPath, $stderrPath -Force -ErrorAction SilentlyContinue
      }
    } elseif ($cmd.Length -gt 1) {
      & $cmd[0] @($cmd[1..($cmd.Length - 1)]) 2>$null
      $exitCode = $LASTEXITCODE
    } else {
      & $cmd[0] 2>$null
      $exitCode = $LASTEXITCODE
    }
    Add-Result $name $cmdStr $exitCode
    if ($exitCode -ne 0 -and $exitCode -ne 127 -and $script:overallExit -eq 0) {
      $script:overallExit = $exitCode
    }
    return $exitCode
  } catch {
    Add-Result $name $cmdStr 127
    return 127
  }
}

function Try-RunTest {
  param([string]$name, [string[]]$cmd)
  Try-Run $name $cmd | Out-Null
}

function Read-ManifestTestRunnerContract {
  $manifestPath = Join-Path $repoRoot ".gobuildme/manifest.json"
  if (-not (Test-Path $manifestPath -PathType Leaf)) { return $null }

  try {
    $manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    if (-not $manifest.test_runner) { return $null }

    $runner = if ($manifest.test_runner.runner) { "$($manifest.test_runner.runner)" } else { "configured" }
    $command = @($manifest.test_runner.command)
    if ($command.Count -eq 0) { return $null }

    return [ordered]@{
      Runner = $runner
      Command = @($command | ForEach-Object { "$_" })
    }
  } catch {
    return $null
  }
}

function Try-ConfiguredRunner {
  $payload = Invoke-TestRunnerContract -Kind "full"
  if ($payload -and [int]$payload.ExitCode -ne 3 -and [int]$payload.ExitCode -ne 4) {
    $data = $payload.Json | ConvertFrom-Json -ErrorAction Stop
    $runnerName = if ($data.runner) { "$($data.runner)" } else { "configured" }
    $cmdStr = if ($data.command) { ($data.command -join ' ') } else { "" }
    Add-Result "configured-$runnerName" $cmdStr ([int]$payload.ExitCode)
    if ($payload.ExitCode -ne 0 -and $script:overallExit -eq 0) {
      $script:overallExit = [int]$payload.ExitCode
    }
    return [int]$payload.ExitCode
  }

  $contract = Read-ManifestTestRunnerContract
  if (-not $contract) { return $null }
  return (Try-Run "configured-$($contract.Runner)" @($contract.Command))
}

$configuredExit = Try-ConfiguredRunner
if ($null -ne $configuredExit) {
  $obj = [ordered]@{ detected = @("configured-$((($results | Select-Object -First 1).name) -replace '^configured-','')"); results = $results }
  if ($Json) { $obj | ConvertTo-Json -Depth 5 } else { $obj }
  exit $overallExit
}

if ($hasPy) {
  $pythonCmd = Resolve-PythonCmd
  if ($pythonCmd) {
    & $pythonCmd -m pytest --version 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) {
      & $pythonCmd -c 'import pytest_cov' 2>$null | Out-Null
      if ($LASTEXITCODE -eq 0) {
        Try-RunTest 'pytest' @($pythonCmd,'-m','pytest','--maxfail=1','--disable-warnings','--cov','--cov-report=term-missing')
      } else {
        Try-RunTest 'pytest' @($pythonCmd,'-m','pytest','--maxfail=1','--disable-warnings','-q')
      }
    } else {
      Add-Result 'pytest' 'python -m pytest' 127
    }
  } else {
    Add-Result 'pytest' 'python -m pytest' 127
  }
}
if ($hasNode) {
  if (Get-Command pnpm -ErrorAction SilentlyContinue) { Try-RunTest 'node-pnpm' @('pnpm','test','--silent') }
  if (Get-Command yarn -ErrorAction SilentlyContinue) { Try-RunTest 'node-yarn' @('yarn','test','--silent') }
  if (Get-Command npm -ErrorAction SilentlyContinue)  { Try-RunTest 'node-npm'  @('npm','test','--silent') }
}
if ($hasGo) { Try-RunTest 'go' @('go','test','./...') }
if ($hasRust) { Try-RunTest 'rust' @('cargo','test','--all','--quiet') }
if ($hasMaven) { Try-RunTest 'maven' @('mvn','-q','-DskipITs=false','test') }
if ($hasGradle) {
  if (Test-Path ./gradlew) { Try-RunTest 'gradle' @('./gradlew','test','--console=plain') } else { Try-RunTest 'gradle' @('gradle','test','--console=plain') }
}

$obj = [ordered]@{ detected = $detected; results = $results }
if ($Json) { $obj | ConvertTo-Json -Depth 5 } else { $obj }
exit $overallExit
