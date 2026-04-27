#!/usr/bin/env pwsh
# persona-lint.ps1 — thin PowerShell wrapper around the shared concept-aware evaluator.

param(
  [string]$Repo = (Get-Location).Path,
  [string]$Feature = "",
  [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir

. (Join-Path $ScriptDir "common.ps1")

$argsList = @((Join-Path $RootDir "persona-lint.py"), "--repo", $Repo)
if ($Feature) { $argsList += @("--feature", $Feature) }
if ($Json) { $argsList += "--json" }

try {
  Invoke-GoBuildMePython @argsList
  exit $LASTEXITCODE
} catch {
  $python = $null
  if (Get-Command python3 -ErrorAction SilentlyContinue) {
    $python = "python3"
  } elseif (Get-Command python -ErrorAction SilentlyContinue) {
    $python = "python"
  }

  if (-not $python) {
    Write-Host '[persona-lint] Python interpreter not found; skipping.'
    exit 0
  }

  $srcDir = Join-Path (Split-Path -Parent $RootDir) "src"
  $existingPythonPath = $env:PYTHONPATH
  if (Test-Path $srcDir) {
    if ($existingPythonPath) {
      $env:PYTHONPATH = "$srcDir$([IO.Path]::PathSeparator)$existingPythonPath"
    } else {
      $env:PYTHONPATH = $srcDir
    }
  }

  & $python @argsList
  $exitCode = $LASTEXITCODE
  if ($existingPythonPath) {
    $env:PYTHONPATH = $existingPythonPath
  } elseif (Test-Path Env:PYTHONPATH) {
    Remove-Item Env:PYTHONPATH
  }
  exit $exitCode
}
