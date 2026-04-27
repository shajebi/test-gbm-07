#!/usr/bin/env pwsh
# fact-check.ps1 - Extract fact-checking context from project
# This script outputs JSON with paths needed for fact-checking workflow

param(
    [switch]$Json,
    [string]$FeatureDir,
    [string]$SourceFile,
    [string]$PersonaId
)

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$ProjectRoot = (Get-Item "$ScriptDir/../..").FullName

# Determine feature directory
$ActualFeatureDir = ""
if ($FeatureDir) {
    $ActualFeatureDir = $FeatureDir
} else {
    $SpecsDir = Join-Path $ProjectRoot ".gobuildme/specs"
    if (Test-Path $SpecsDir) {
        $ActualFeatureDir = Get-ChildItem -Path $SpecsDir -Directory -ErrorAction SilentlyContinue |
                           Sort-Object LastWriteTime -Descending |
                           Select-Object -First 1 -ExpandProperty FullName
        if (-not $ActualFeatureDir) {
            $ActualFeatureDir = ""
        }
    }
}

# Determine source file
$ActualSourceFile = ""
if ($SourceFile) {
    $ActualSourceFile = $SourceFile
} elseif ($ActualFeatureDir) {
    $CommonFiles = @("research.md", "architecture.md", "docs\references\PRD.md", "security-audit.md", "test-plan.md")
    foreach ($file in $CommonFiles) {
        $filePath = Join-Path $ActualFeatureDir $file
        if (Test-Path $filePath) {
            $ActualSourceFile = $filePath
            break
        }
    }
}

# Determine persona ID
$ActualPersonaId = ""
if ($PersonaId) {
    $ActualPersonaId = $PersonaId
} else {
    $ActualPersonaId = Read-DefaultPersonaValue -Root $ProjectRoot
}

# Constitution path: Python first, common.ps1 helper second
$ConstitutionPath = ""
# 1. Try Python (canonical single source of truth)
try {
    . (Join-Path $ScriptDir "common.ps1")
    $pyCode = "from pathlib import Path; from gobuildme_cli.core.roots import get_constitution_path; p = get_constitution_path(Path('$ProjectRoot')); print(p if p else '')"
    $ConstitutionPath = (Invoke-GoBuildMePython -c $pyCode 2>$null | Out-String).Trim()
} catch {}
# 2. Try common.ps1 helper (workspace-aware)
if (-not $ConstitutionPath) {
    try {
        $commonPs1 = Join-Path $ScriptDir "common.ps1"
        if (Test-Path $commonPs1) {
            . $commonPs1
            $ConstitutionPath = Get-ConstitutionPath
        }
    } catch {}
}
# Output
if ($Json) {
    $output = @{
        feature_dir = $ActualFeatureDir
        source_file = $ActualSourceFile
        persona_id = $ActualPersonaId
        constitution_path = $ConstitutionPath
        project_root = $ProjectRoot
    } | ConvertTo-Json -Compress
    Write-Output $output
} else {
    Write-Output "FEATURE_DIR=$ActualFeatureDir"
    Write-Output "SOURCE_FILE=$ActualSourceFile"
    Write-Output "PERSONA_ID=$ActualPersonaId"
    Write-Output "CONSTITUTION_PATH=$ConstitutionPath"
    Write-Output "PROJECT_ROOT=$ProjectRoot"
}
