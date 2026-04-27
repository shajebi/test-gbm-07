#!/usr/bin/env pwsh
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [AllowEmptyString()]
    [string]$Arguments = ""
)

$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir = Split-Path -Parent $ScriptDir

. (Join-Path $ScriptDir "common.ps1")

try {
    $null = Resolve-GoBuildMePythonCmd
    Invoke-GoBuildMePython (Join-Path $RootDir "build-telemetry-parameters.py") $Arguments
    exit 0
} catch {
    $python = $null
    if (Get-Command python3 -ErrorAction SilentlyContinue) {
        $python = "python3"
    } elseif (Get-Command python -ErrorAction SilentlyContinue) {
        $python = "python"
    }

    if (-not $python) {
        Write-Error "Python interpreter not found for telemetry parameter serialization"
        exit 1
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

    & $python (Join-Path $RootDir "build-telemetry-parameters.py") $Arguments
    $exitCode = $LASTEXITCODE
    if ($existingPythonPath) {
        $env:PYTHONPATH = $existingPythonPath
    } elseif (Test-Path Env:PYTHONPATH) {
        Remove-Item Env:PYTHONPATH
    }
    exit $exitCode
}
