#!/usr/bin/env pwsh
# is-existing-codebase.ps1
# Detects if the current directory has an existing codebase (non-empty project with code files)
# Returns: exit 0 if existing codebase found, exit 1 if new/empty project

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/common.ps1"

$hasCodebase = Test-HasArchitectureRelevantArtifacts -Root "."

if ($hasCodebase) {
    # Existing codebase detected
    exit 0
} else {
    # New/empty project (no code files found)
    exit 1
}
