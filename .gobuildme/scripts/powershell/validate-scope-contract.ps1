#!/usr/bin/env pwsh
<#
.SYNOPSIS
    Emits a deterministic per-feature scope-validation result for /gbm.verify.
#>

[CmdletBinding()]
param(
    [string]$Feature,
    [string]$FeatureDir,
    [switch]$Json,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
if ($Json) { $Quiet = $true }

. "$PSScriptRoot/common.ps1"

function Get-FeatureNameFromDir {
    param([Parameter(Mandatory=$true)][string]$Path)

    $resolved = (Resolve-Path $Path).Path
    $parts = $resolved -split [regex]::Escape([IO.Path]::DirectorySeparatorChar)
    $specsIndex = [Array]::IndexOf($parts, 'specs')
    if ($specsIndex -ge 0 -and ($parts.Length -gt ($specsIndex + 3)) -and $parts[$specsIndex + 1] -eq 'epics') {
        return "$($parts[$specsIndex + 2])--$($parts[$specsIndex + 3])"
    }
    return Split-Path $resolved -Leaf
}

if ($FeatureDir) {
    $FeatureDir = (Resolve-Path $FeatureDir).Path
    $Feature = Get-FeatureNameFromDir -Path $FeatureDir
} elseif ($Feature) {
    $FeatureDir = Get-FeatureDir -FeatureName $Feature
} else {
    $Feature = Get-CurrentBranch
    $FeatureDir = Get-FeatureDir -FeatureName $Feature
}

if (-not $FeatureDir -or -not (Test-Path $FeatureDir)) {
    Write-Error "ERROR: Cannot resolve feature directory"
    exit 1
}

$sliceValidator = Join-Path $PSScriptRoot "validate-slice-consistency.ps1"
$raw = & $sliceValidator -Feature $Feature -Json
$payload = $raw | ConvertFrom-Json

$scopePayload = $null
if ($payload.PSObject.Properties.Name -contains 'scope_check') {
    $scopePayload = $payload.scope_check
} elseif ($payload.PSObject.Properties.Name -contains 'scope') {
    $scopePayload = $payload.scope
}

$scopeStatus = if ($scopePayload -and $scopePayload.PSObject.Properties.Name -contains 'status') { [string]$scopePayload.status } else { "" }
$scopePrecision = if ($payload.PSObject.Properties.Name -contains 'scope_precision' -and $payload.scope_precision) {
    [string]$payload.scope_precision
} elseif ($scopePayload -and $scopePayload.PSObject.Properties.Name -contains 'precision' -and $scopePayload.precision) {
    [string]$scopePayload.precision
} else {
    "unknown"
}
$filesChecked = if ($scopePayload -and $scopePayload.PSObject.Properties.Name -contains 'files_checked' -and $scopePayload.files_checked -ne $null) {
    [int]$scopePayload.files_checked
} else {
    0
}
$declaredScopePrecision = ""
$scopePath = Join-Path $FeatureDir "scope.json"
if (Test-Path $scopePath -PathType Leaf) {
    try {
        $declaredScope = Get-Content $scopePath -Raw | ConvertFrom-Json
        if ($declaredScope.scope_precision) {
            $declaredScopePrecision = [string]$declaredScope.scope_precision
        }
    } catch {
        $declaredScopePrecision = ""
    }
}

$status = switch ($scopeStatus) {
    'pass' { 'passed' }
    'fail' { 'failed' }
    default { 'not_applicable' }
}

if ($declaredScopePrecision -eq 'refined') {
    $scopePrecision = 'refined'
    if ($status -eq 'not_applicable') {
        $status = 'failed'
    }
    if ($filesChecked -le 0) {
        $status = 'failed'
        $filesChecked = 0
    }
}

$result = [ordered]@{
    feature = $Feature
    status = $status
    scope_precision = $scopePrecision
    files_checked = $filesChecked
    violations = if ($scopePayload -and $scopePayload.PSObject.Properties.Name -contains 'violations') { @($scopePayload.violations) } else { @() }
}

if ($Json) {
    $result | ConvertTo-Json -Depth 10 -Compress
} elseif (-not $Quiet) {
    Write-Host "Scope contract: $status"
    Write-Host "Files checked: $filesChecked"
}

if ($status -eq 'failed') {
    exit 1
}
