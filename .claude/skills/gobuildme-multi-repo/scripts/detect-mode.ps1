#!/usr/bin/env pwsh
# Purpose : Detect GoBuildMe deployment mode and resolve root paths.
# Why     : Provides a standalone, reusable entry point for determining whether
#           the current project uses single, monorepo, or workspace mode.
# How     : Sources common.ps1 if available, otherwise implements detection inline.
#           Returns a hashtable with Mode, GBMRoot, and WorkspaceRoot.
#
# Usage:
#   . detect-mode.ps1
#   $result = Detect-GoBuildMeMode
#   Write-Host "Mode: $($result.Mode)"
#   Write-Host "GoBuildMe Root: $($result.GBMRoot)"
#   Write-Host "Workspace Root: $($result.WorkspaceRoot)"
#
# Environment variable overrides:
#   GOBUILDME_MODE           - Force deployment mode
#   GOBUILDME_TARGET_ROOT    - Override GoBuildMe root
#   GOBUILDME_WORKSPACE_ROOT - Override workspace root

# =============================================================================
# ATTEMPT TO SOURCE COMMON.PS1
# =============================================================================

$script:_DetectModeSourcedCommon = $false

function _TrySourceCommon {
    # Strategy 1: Walk up from CWD to find .gobuildme/scripts/powershell/common.ps1
    $dir = Get-Location | Select-Object -ExpandProperty Path
    while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        $commonPath = Join-Path $dir ".gobuildme/scripts/powershell/common.ps1"
        if (Test-Path $commonPath -PathType Leaf) {
            . $commonPath
            $script:_DetectModeSourcedCommon = $true
            return
        }
        $dir = Split-Path $dir -Parent
    }

    # Strategy 2: Relative to this script (if running from gobuildme repo)
    $scriptDir = Split-Path -Parent $MyInvocation.ScriptName
    $repoCommon = Join-Path $scriptDir "../../../scripts/.archive/powershell/common.ps1"
    if (Test-Path $repoCommon -PathType Leaf) {
        . (Resolve-Path $repoCommon).Path
        $script:_DetectModeSourcedCommon = $true
    }
}

_TrySourceCommon

# =============================================================================
# INLINE IMPLEMENTATION (used when common.ps1 is not available)
# =============================================================================
# These functions mirror the logic in scripts/.archive/powershell/common.ps1 and
# src/gobuildme_cli/core/roots.py.
# =============================================================================

if (-not $script:_DetectModeSourcedCommon) {

    function Read-ManifestMode {
        param([string]$ManifestPath)
        if (Test-Path $ManifestPath -PathType Leaf) {
            try {
                $content = Get-Content -Path $ManifestPath -Raw -ErrorAction Stop
                if ($content -match '"mode"\s*:\s*"([^"]*)"') {
                    return $matches[1]
                }
            } catch {
                # Ignore read errors - treat as "single" mode
            }
        }
        return ""
    }

    function Get-WorkspaceRootInternal {
        if ($env:GOBUILDME_WORKSPACE_ROOT) {
            return $env:GOBUILDME_WORKSPACE_ROOT
        }
        $dir = Get-Location | Select-Object -ExpandProperty Path
        while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
            $gobuildmeDir = Join-Path $dir ".gobuildme"
            if (Test-Path $gobuildmeDir -PathType Container) {
                $manifest = Join-Path $gobuildmeDir "manifest.json"
                $mode = Read-ManifestMode -ManifestPath $manifest
                if ($mode -eq "workspace" -or $mode -eq "monorepo") {
                    return $dir
                }
            }
            $dir = Split-Path $dir -Parent
        }
        return $null
    }

    function Get-GoBuildMeRoot {
        # 1. Honor explicit override
        if ($env:GOBUILDME_TARGET_ROOT) {
            return $env:GOBUILDME_TARGET_ROOT
        }

        # 2. Walk up from CWD to find nearest .gobuildme/
        $dir = Get-Location | Select-Object -ExpandProperty Path
        while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
            $gobuildmeDir = Join-Path $dir ".gobuildme"
            if (Test-Path $gobuildmeDir -PathType Container) {
                return $dir
            }
            $dir = Split-Path $dir -Parent
        }

        # 3. Check mode to determine fallback behavior
        $workspaceRoot = Get-WorkspaceRootInternal
        if ($workspaceRoot) {
            $manifest = Join-Path $workspaceRoot ".gobuildme/manifest.json"
            $mode = Read-ManifestMode -ManifestPath $manifest

            # MONOREPO mode: Fall back to monorepo root
            if ($mode -eq "monorepo") {
                return $workspaceRoot
            }

            # WORKSPACE mode: Require explicit init
            return $null
        }

        # 4. SINGLE-REPO mode: Fall back to git root (backward compat)
        try {
            $gitRoot = git rev-parse --show-toplevel 2>$null
            if ($LASTEXITCODE -eq 0 -and $gitRoot) {
                return $gitRoot
            }
        } catch {
            # Git command failed
        }

        return $null
    }

    function Get-WorkspaceRoot {
        # 1. Honor explicit override
        if ($env:GOBUILDME_WORKSPACE_ROOT) {
            return $env:GOBUILDME_WORKSPACE_ROOT
        }

        # 2. Find outermost .gobuildme/ with explicit workspace/monorepo mode
        $dir = Get-Location | Select-Object -ExpandProperty Path
        $workspaceCandidate = $null

        while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
            $gobuildmeDir = Join-Path $dir ".gobuildme"
            if (Test-Path $gobuildmeDir -PathType Container) {
                $manifest = Join-Path $gobuildmeDir "manifest.json"
                $mode = Read-ManifestMode -ManifestPath $manifest
                if ($mode -eq "workspace" -or $mode -eq "monorepo") {
                    $workspaceCandidate = $dir
                    # Continue walking up to find outermost
                }
            }
            $dir = Split-Path $dir -Parent
        }

        # 3. Return workspace root if found, else nearest .gobuildme/
        if ($workspaceCandidate) {
            return $workspaceCandidate
        } else {
            return Get-GoBuildMeRoot
        }
    }

    function Get-DeploymentMode {
        # Check env override first
        if ($env:GOBUILDME_MODE) {
            return $env:GOBUILDME_MODE
        }

        # Walk up to find outermost .gobuildme/ with mode in manifest
        $dir = Get-Location | Select-Object -ExpandProperty Path
        $foundMode = "single"

        while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
            $gobuildmeDir = Join-Path $dir ".gobuildme"
            if (Test-Path $gobuildmeDir -PathType Container) {
                $manifest = Join-Path $gobuildmeDir "manifest.json"
                $mode = Read-ManifestMode -ManifestPath $manifest
                if ($mode) {
                    $foundMode = $mode
                    # Continue walking up to find outermost
                }
            }
            $dir = Split-Path $dir -Parent
        }

        return $foundMode
    }

}  # end of inline implementation guard

# =============================================================================
# PUBLIC DETECTION FUNCTION
# =============================================================================

<#
.SYNOPSIS
    Detects the GoBuildMe deployment mode and resolves root paths.

.DESCRIPTION
    Returns a hashtable with Mode, GBMRoot, and WorkspaceRoot based on the
    current working directory and any environment variable overrides.

.OUTPUTS
    Hashtable with keys: Mode, GBMRoot, WorkspaceRoot

.EXAMPLE
    $result = Detect-GoBuildMeMode
    Write-Host "Mode: $($result.Mode)"
    Write-Host "GoBuildMe Root: $($result.GBMRoot)"
    Write-Host "Workspace Root: $($result.WorkspaceRoot)"
#>
function Detect-GoBuildMeMode {
    $mode = Get-DeploymentMode
    $gbmRoot = Get-GoBuildMeRoot
    $workspaceRoot = Get-WorkspaceRoot

    return @{
        Mode          = $mode
        GBMRoot       = $gbmRoot
        WorkspaceRoot = $workspaceRoot
    }
}

# Output for direct invocation (not dot-sourced)
if ($MyInvocation.InvocationName -ne '.') {
    $result = Detect-GoBuildMeMode
    Write-Output "MODE=$($result.Mode)"
    Write-Output "GBM_ROOT=$($result.GBMRoot)"
    Write-Output "WORKSPACE_ROOT=$($result.WorkspaceRoot)"
}
