#!/usr/bin/env pwsh
# Purpose : Share reusable PowerShell helpers across GoBuildMe scripts.
# Why     : Centralizes repo discovery, branch logic, and utility output for consistency.
# How     : Exposes functions to resolve feature paths, check tooling, and emit status.

# =============================================================================
# MONOREPO/WORKSPACE ROOT RESOLUTION
# =============================================================================
# These functions support three deployment models:
#   - SINGLE REPO: Traditional single-project setup (default)
#   - MONOREPO: Single git repo with multiple apps/modules
#   - WORKSPACE: Multiple git repos under a common workspace directory
#
# Key environment variables:
#   - GOBUILDME_TARGET_ROOT: Override nearest .gobuildme/ (for feature artifacts)
#   - GOBUILDME_WORKSPACE_ROOT: Override workspace root (for constitution, globals)
#   - GOBUILDME_MODE: Force deployment mode ("single", "monorepo", "workspace")
#   - GOBUILDME_SCOPE: Force epic scope in automation ("cross", "local")
# =============================================================================

# Read a simple first-level YAML section value without external dependencies.
function Read-ConfigYamlSectionValue {
    param(
        [string]$ConfigPath,
        [string]$Section,
        [string]$Key
    )

    if (-not (Test-Path $ConfigPath -PathType Leaf)) { return "" }
    try {
        $inSection = $false
        foreach ($line in Get-Content -Path $ConfigPath -Encoding UTF8) {
            if ($line -match ("^" + [regex]::Escape($Section) + ":\s*$")) {
                $inSection = $true
                continue
            }
            if ($inSection -and $line -match "^[^\s#][^:]*:") {
                $inSection = $false
            }
            if ($inSection -and $line -match ("^\s+" + [regex]::Escape($Key) + ":\s*(.*)$")) {
                return $matches[1].Trim().Trim('"').Trim("'")
            }
        }
    } catch {}
    return ""
}

# Read mode from config.yaml, falling back to manifest.json without external dependencies.
# Uses regex for portable JSON parsing.
#
# LIMITATIONS (best-effort parsing):
# - Only handles standard JSON formatting (no comments, no trailing commas)
# - Expects "mode" key at top level
# - On parse failure, returns empty string (treated as "single" mode)
# - Does NOT validate JSON syntax - only extracts "mode" value
function Read-ManifestMode {
    param([string]$ManifestPath)

    $configPath = Join-Path (Split-Path $ManifestPath -Parent) "config.yaml"
    $configMode = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "project" -Key "mode"
    if ($configMode -in @("single", "monorepo", "workspace")) {
        return $configMode
    }

    if (Test-Path $ManifestPath -PathType Leaf) {
        try {
            $content = Get-Content -Path $ManifestPath -Raw -ErrorAction Stop
            # Try structured JSON parsing first to get top-level "mode" only,
            # avoiding per-file permission entries like "mode": "644" in files[]
            try {
                $json = $content | ConvertFrom-Json -ErrorAction Stop
                if ($json.PSObject.Properties.Name -contains 'mode') {
                    return $json.mode
                }
                # JSON parsed but no top-level "mode" key - return empty
                return ""
            } catch {
                # JSON parsing failed - fall back to regex with restricted values
            }
            # Fallback: regex restricted to known deployment modes only
            if ($content -match '"mode"\s*:\s*"(single|monorepo|workspace)"') {
                return $matches[1]
            }
        } catch {
            # Ignore read errors - treat as "single" mode
        }
    }
    # Returns empty string if file doesn't exist or parsing fails
    # Caller should treat empty as "single" mode
    return ""
}

function Read-BootstrapState {
    param([string]$ManifestPath)

    $configPath = Join-Path (Split-Path $ManifestPath -Parent) "config.yaml"
    $configState = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "project" -Key "bootstrap_state"
    if ($configState) { return $configState }

    if (Test-Path $ManifestPath -PathType Leaf) {
        try {
            $content = Get-Content -Path $ManifestPath -Raw -ErrorAction Stop
            if ($content -match '"bootstrap_state"\s*:\s*"([^"]+)"') {
                return $matches[1]
            }
        } catch {}
    }
    return ""
}

function Read-WorkspaceAnchorLocator {
    param([string]$ManifestPath)

    if (Test-Path $ManifestPath -PathType Leaf) {
        try {
            $content = Get-Content -Path $ManifestPath -Raw -ErrorAction Stop
            if ($content -match '"anchor_locator"\s*:\s*"([^"]+)"') {
                return $matches[1]
            }
        } catch {}
    }
    return ""
}

function Read-BootstrapResolutionValue {
    param(
        [string]$BootstrapRoot,
        [string]$Field
    )

    $path = Join-Path $BootstrapRoot ".gobuildme/bootstrap-resolution.json"
    if (Test-Path $path -PathType Leaf) {
        try {
            $content = Get-Content -Path $path -Raw -ErrorAction Stop
            if ($content -match ('"' + [regex]::Escape($Field) + '"\s*:\s*"([^"]+)"')) {
                return $matches[1]
            }
        } catch {}
    }
    return ""
}

function Read-SetupGateMode {
    param([string]$ManifestPath)

    $configPath = Join-Path (Split-Path $ManifestPath -Parent) "config.yaml"
    $configValue = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "workflow_enforcement" -Key "setup_gate_mode"
    if ($configValue) { return $configValue.ToLower().Trim() }

    if (Test-Path $ManifestPath -PathType Leaf) {
        try {
            $payload = Get-Content -Path $ManifestPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($payload.workflow_enforcement -and $payload.workflow_enforcement.setup_gate_mode) {
                return "$($payload.workflow_enforcement.setup_gate_mode)".ToLower().Trim()
            }
        } catch {}
    }
    return "block"
}

function Get-BootstrapStatus {
    param([string]$GoBuildMeRoot)

    $readinessPath = Join-Path $GoBuildMeRoot ".gobuildme/validation/project-readiness.json"
    $markerPath = Join-Path $GoBuildMeRoot ".gobuildme/config/setup.done"

    if (Test-Path $readinessPath -PathType Leaf) {
        try {
            $payload = Get-Content -Path $readinessPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $status = "$($payload.status)".ToLower().Trim()
            if ($status -in @("clean_pass", "pass_with_warnings")) { return "complete" }
            if ($status -eq "blocked") { return "incomplete" }
        } catch {}
    }

    if (Test-Path $markerPath -PathType Leaf) {
        try {
            $payload = Get-Content -Path $markerPath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($payload.PSObject.Properties.Name -contains "bootstrap_complete" -and -not [bool]$payload.bootstrap_complete) {
                return "incomplete"
            }
        } catch {
            return "complete"
        }
        return "complete"
    }

    return "missing"
}

function Get-NearestGoBuildMeRoot {
    param([string]$StartPath = "")

    $dir = if ($StartPath) { $StartPath } else { Get-Location | Select-Object -ExpandProperty Path }
    while ($dir -and $dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        if (Test-Path (Join-Path $dir ".gobuildme") -PathType Container) {
            return $dir
        }
        $dir = Split-Path $dir -Parent
    }
    return $null
}

function Resolve-WorkspaceAnchorLocator {
    param(
        [string]$RepoRoot,
        [string]$Locator
    )

    if (-not $Locator) { return $null }
    try {
        $candidate = if ([System.IO.Path]::IsPathRooted($Locator)) {
            $Locator
        } else {
            [System.IO.Path]::GetFullPath((Join-Path $RepoRoot $Locator))
        }
    } catch {
        return $null
    }
    if (Test-Path (Join-Path $candidate ".gobuildme/manifest.json") -PathType Leaf) {
        return $candidate
    }
    return $null
}

# Internal helper to check workspace mode without recursion.
# Used by Get-GoBuildMeRoot to determine fallback behavior.
# Returns the outermost workspace/monorepo root within the active explicit
# mode boundary. An explicit local "single" config stops ancestor
# workspace inheritance.
function Get-WorkspaceRootInternal {
    if ($env:GOBUILDME_WORKSPACE_ROOT) {
        return $env:GOBUILDME_WORKSPACE_ROOT
    }

    $localRoot = Get-NearestGoBuildMeRoot
    if ($localRoot) {
        $resolvedRoot = Read-BootstrapResolutionValue -BootstrapRoot $localRoot -Field "resolved_root"
        if ($resolvedRoot) {
            return $resolvedRoot
        }

        $anchorLocator = Read-WorkspaceAnchorLocator -ManifestPath (Join-Path $localRoot ".gobuildme/manifest.json")
        $anchorRoot = Resolve-WorkspaceAnchorLocator -RepoRoot $localRoot -Locator $anchorLocator
        if ($anchorRoot) {
            return $anchorRoot
        }
    }

    $candidate = $null
    $dir = Get-Location | Select-Object -ExpandProperty Path
    while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        $gobuildmeDir = Join-Path $dir ".gobuildme"
        if (Test-Path $gobuildmeDir -PathType Container) {
            $manifest = Join-Path $gobuildmeDir "manifest.json"
            $mode = Read-ManifestMode -ManifestPath $manifest
            if ($mode -eq "single") {
                break
            }
            if ($mode -eq "workspace" -or $mode -eq "monorepo") {
                $candidate = $dir
                # Continue walking up to find outermost
            }
        }
        $dir = Split-Path $dir -Parent
    }
    return $candidate
}

# Returns nearest .gobuildme/ from CWD (for feature artifacts, specs).
# NOTE: Does NOT honor GOBUILDME_WORKSPACE_ROOT - only GOBUILDME_TARGET_ROOT.
# This prevents feature artifacts from accidentally being written to workspace root.
#
# FALLBACK BEHAVIOR differs by mode:
# - Monorepo: Falls back to monorepo root (modules share same git repo)
# - Workspace: Returns empty if repo not initialized (repos are separate)
# - Single: Falls back to git root (backward compat)
function Get-GoBuildMeRoot {
    # 1. Honor explicit override (ONLY TARGET_ROOT, not WORKSPACE_ROOT)
    if ($env:GOBUILDME_TARGET_ROOT) {
        return $env:GOBUILDME_TARGET_ROOT
    }

    # 2. Resolve nearest explicit .gobuildme/ root, honoring bootstrap handoff
    $localRoot = Get-NearestGoBuildMeRoot
    if ($localRoot) {
        $resolvedRoot = Read-BootstrapResolutionValue -BootstrapRoot $localRoot -Field "resolved_root"
        if ($resolvedRoot) {
            return $resolvedRoot
        }

        $localManifest = Join-Path $localRoot ".gobuildme/manifest.json"
        $anchorLocator = Read-WorkspaceAnchorLocator -ManifestPath $localManifest
        if ($anchorLocator) {
            return $localRoot
        }

        $localMode = Read-ManifestMode -ManifestPath $localManifest
        $localBootstrap = Read-BootstrapState -ManifestPath $localManifest
        if ($localMode -or $localBootstrap) {
            return $localRoot
        }
    }

    # 3. Check mode to determine fallback behavior
    $workspaceRoot = Get-WorkspaceRootInternal
    if ($workspaceRoot) {
        $manifest = Join-Path $workspaceRoot ".gobuildme/manifest.json"
        $mode = Read-ManifestMode -ManifestPath $manifest

        # MONOREPO mode: Fall back to monorepo root (modules share same repo)
        if ($mode -eq "monorepo") {
            return $workspaceRoot
        }

        if ($localRoot) {
            return $localRoot
        }
        return $null
    }

    if ($localRoot) {
        return $localRoot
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

# Detect multiple candidate .gobuildme/ roots in the ancestor chain.
# Emits disambiguation warnings when >1 root is found and no explicit
# workspace/monorepo mode is declared. Silent when GOBUILDME_TARGET_ROOT is set.
#
# Usage: Invoke-RootAmbiguityWarning  (call after Get-GoBuildMeRoot to surface early)
function Invoke-RootAmbiguityWarning {
    # Explicit override suppresses ambiguity warning — user has been deliberate.
    if ($env:GOBUILDME_TARGET_ROOT -or $env:GOBUILDME_WORKSPACE_ROOT) { return }

    $dir = Get-Location | Select-Object -ExpandProperty Path
    $stopDir = Get-GitRoot
    $candidates = [System.Collections.Generic.List[string]]::new()

    while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        $manifestPath = Join-Path $dir ".gobuildme/manifest.json"
        if (Test-Path $manifestPath -PathType Leaf) {
            $candidates.Add($dir)
            $mode = Read-ManifestMode -ManifestPath $manifestPath
            if ($mode -eq "single") {
                break
            }
        }
        if ($stopDir -and $dir -eq $stopDir) {
            break
        }
        $dir = Split-Path $dir -Parent
    }

    if ($candidates.Count -le 1) { return }

    # Check whether the outermost candidate has explicit workspace/monorepo mode.
    $outermost = $candidates[$candidates.Count - 1]
    $outerManifest = Join-Path $outermost ".gobuildme/manifest.json"
    $outerMode = Read-ManifestMode -ManifestPath $outerManifest
    if ($outerMode -eq "workspace" -or $outerMode -eq "monorepo") { return }

    # Multiple roots without an explicit workspace declaration — warn.
    $others = $candidates | Select-Object -Skip 1
    Write-Warning "Root ambiguity: $($candidates.Count) candidate .gobuildme/ roots found."
    Write-Warning "  Selected: $($candidates[0]) (nearest)"
    Write-Warning "  Others:   $($others -join ', ')"
    Write-Warning "  Set GOBUILDME_TARGET_ROOT or GOBUILDME_WORKSPACE_ROOT to suppress this warning."
}

# Returns workspace/monorepo root (for constitution, global settings).
# REQUIRES explicit mode: workspace or monorepo in config.yaml.
# No config/legacy manifest = not a workspace root (falls back to nearest .gobuildme/).
# An explicit local "single" config stops ancestor workspace inheritance.
function Get-WorkspaceRoot {
    # 1. Honor explicit override (highest priority)
    if ($env:GOBUILDME_WORKSPACE_ROOT) {
        return $env:GOBUILDME_WORKSPACE_ROOT
    }

    $workspaceCandidate = Get-WorkspaceRootInternal
    if ($workspaceCandidate) {
        return $workspaceCandidate
    }

    return Get-GoBuildMeRoot
}

# Returns deployment mode: "single" | "monorepo" | "workspace".
# Walks upward within the active explicit-mode boundary. An explicit local
# "single" config prevents ancestor workspace inheritance.
function Get-DeploymentMode {
    # Check env override first
    if ($env:GOBUILDME_MODE) {
        return $env:GOBUILDME_MODE
    }

    $localRoot = Get-NearestGoBuildMeRoot
    if ($localRoot) {
        $resolvedMode = Read-BootstrapResolutionValue -BootstrapRoot $localRoot -Field "resolved_mode"
        if ($resolvedMode) {
            return $resolvedMode
        }

        $localManifest = Join-Path $localRoot ".gobuildme/manifest.json"
        $anchorLocator = Read-WorkspaceAnchorLocator -ManifestPath $localManifest
        if ($anchorLocator) {
            return "workspace"
        }

        $localMode = Read-ManifestMode -ManifestPath $localManifest
        if ($localMode -eq "single") {
            return "single"
        }
    }

    # Walk up to find outermost .gobuildme/ with mode in config.yaml (legacy manifest fallback)
    $dir = Get-Location | Select-Object -ExpandProperty Path
    $foundMode = "single"  # Default if no manifest found

    while ($dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        $gobuildmeDir = Join-Path $dir ".gobuildme"
        if (Test-Path $gobuildmeDir -PathType Container) {
            $manifest = Join-Path $gobuildmeDir "manifest.json"
            $mode = Read-ManifestMode -ManifestPath $manifest
            if ($mode -eq "single") {
                break
            }
            if ($mode) {
                $foundMode = $mode
                # Continue walking up to find outermost (don't break)
            }
        }
        $dir = Split-Path $dir -Parent
    }

    return $foundMode
}

function Test-CompatiblePythonCandidate {
    param([string]$PythonPath)

    if (-not $PythonPath) { return $false }
    & $PythonPath -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" *>$null
    return ($LASTEXITCODE -eq 0)
}

function Resolve-RepoSrcPath {
    foreach ($candidateSrc in @(
        (Join-Path $PSScriptRoot "..\..\..\src"),
        (Join-Path $PSScriptRoot "..\..\src")
    )) {
        $resolvedSrc = Resolve-Path $candidateSrc -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($resolvedSrc) {
            return $resolvedSrc.Path
        }
    }
    return $null
}

function Resolve-PythonCmd {
    $repoSrc = Resolve-RepoSrcPath
    $previousPythonPath = $env:PYTHONPATH

    foreach ($candidate in @($env:GBM_PYTHON_CMD, $env:PYTHON_CMD, "python3.11", "python3", "python")) {
        if (-not $candidate) { continue }
        try {
            $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
            if (-not $cmd) { continue }

            if ($repoSrc) {
                if ($previousPythonPath) {
                    $env:PYTHONPATH = "$repoSrc$([IO.Path]::PathSeparator)$previousPythonPath"
                } else {
                    $env:PYTHONPATH = $repoSrc
                }
                & $cmd.Source -c "import gobuildme_cli" *>$null
                if ($LASTEXITCODE -eq 0) {
                    return $cmd.Source
                }
            }
            if ((Test-CompatiblePythonCandidate -PythonPath $cmd.Source)) {
                & $cmd.Source -c "import gobuildme_cli" *>$null
                if ($LASTEXITCODE -eq 0) {
                    return $cmd.Source
                }
            }
        } catch {
        } finally {
            if ($null -eq $previousPythonPath) {
                Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
            } else {
                $env:PYTHONPATH = $previousPythonPath
            }
        }
    }
    return $null
}

function Invoke-GoBuildMePython {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )

    $pythonCmd = Resolve-PythonCmd
    if (-not $pythonCmd) {
        $global:LASTEXITCODE = 1
        return
    }

    $repoSrc = Resolve-RepoSrcPath
    $previousPythonPath = $env:PYTHONPATH

    try {
        if ($repoSrc) {
            if ($previousPythonPath) {
                $env:PYTHONPATH = "$repoSrc$([IO.Path]::PathSeparator)$previousPythonPath"
            } else {
                $env:PYTHONPATH = $repoSrc
            }
        }
        & $pythonCmd @Arguments
    } finally {
        if ($null -eq $previousPythonPath) {
            Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
        } else {
            $env:PYTHONPATH = $previousPythonPath
        }
    }
}

function Get-FeatureSlugFromRequest {
    param(
        [string]$Description,
        [string]$Fallback = "feature",
        [int]$MaxLength = 63
    )

    $sanitized = ($Description.ToLowerInvariant() -replace 'https?://\S+', ' ' -replace '[^a-z0-9-]', ' ')
    $stopwords = @(
        '', 'a', 'an', 'and', 'all', 'as', 'at', 'by', 'do', 'epic', 'exercise', 'feature', 'for', 'from', 'github',
        'https', 'http', 'in', 'into', 'of', 'on', 'or', 'practice', 'prod', 'replay', 'repo', 'repos', 'sandbox',
        'subticket', 'subtickets', 'task', 'tasks', 'the', 'this', 'ticket', 'tickets', 'to', 'via', 'with'
    )
    $selected = [System.Collections.Generic.List[string]]::new()
    foreach ($token in ($sanitized -split '\s+')) {
        if ([string]::IsNullOrWhiteSpace($token)) { continue }
        if ($stopwords -contains $token) { continue }
        $selected.Add($token)
        if ($selected.Count -ge 4) { break }
    }

    $candidate = if ($selected.Count -gt 0) { Normalize-Slug -Input ($selected -join '-') } else { Normalize-Slug -Input $Fallback }
    if ($candidate.Length -gt $MaxLength) {
        $candidate = $candidate.Substring(0, $MaxLength)
    }
    $candidate = $candidate.TrimEnd('-', '_')
    if ([string]::IsNullOrWhiteSpace($candidate)) {
        return "feature"
    }
    return $candidate
}

function Ensure-DefaultTargetingArtifacts {
    param(
        [string]$FeatureDir,
        [string]$ProjectRoot,
        [string]$FeatureSlug,
        [string]$DeploymentMode
    )

    if (-not $FeatureDir -or -not $ProjectRoot -or -not $FeatureSlug -or -not $DeploymentMode) {
        return
    }
    $pythonCmd = Resolve-PythonCmd
    if (-not $pythonCmd) {
        return
    }

    $pythonCode = @"
from pathlib import Path
from gobuildme_cli.core.targeting import ensure_default_targeting

ensure_default_targeting(
    feature_dir=Path(r'''$FeatureDir'''),
    project_root=Path(r'''$ProjectRoot'''),
    feature_slug=r'''$FeatureSlug''',
    deployment_mode=r'''$DeploymentMode''',
)
"@
    try {
        $previousPythonPath = $env:PYTHONPATH
        $repoSrc = Resolve-RepoSrcPath
        if ($repoSrc) {
            if ($previousPythonPath) {
                $env:PYTHONPATH = "$repoSrc$([IO.Path]::PathSeparator)$previousPythonPath"
            } else {
                $env:PYTHONPATH = $repoSrc
            }
        }
        & $pythonCmd -c $pythonCode *> $null
    } catch {}
    finally {
        if ($null -eq $previousPythonPath) {
            Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
        } else {
            $env:PYTHONPATH = $previousPythonPath
        }
    }
}

# Backward-compatible alias used by older command scripts.
# Keep this wrapper until all call sites are migrated to Get-DeploymentMode.
function Get-Mode {
    return Get-DeploymentMode
}

# Check if currently inside a git repository.
function Test-InGitRepo {
    try {
        git rev-parse --show-toplevel 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

# Check if CWD is at workspace root.
# NOTE: Does NOT use Get-GoBuildMeRoot - only compares CWD with workspace root.
#
# POLICY: Git repos at workspace root ARE SUPPORTED (meta/infra repos).
# Detection is based on project mode, NOT git presence.
function Test-AtWorkspaceRoot {
    $workspaceRoot = Get-WorkspaceRoot
    $mode = Get-DeploymentMode
    $currentPath = Get-Location | Select-Object -ExpandProperty Path
    # At workspace root if:
    # 1. CWD equals workspace root path, AND
    # 2. Mode is explicitly "workspace" (not monorepo or single)
    return ($workspaceRoot -eq $currentPath) -and ($mode -eq "workspace")
}

# Check if CWD is at monorepo root.
function Test-AtMonorepoRoot {
    $workspaceRoot = Get-WorkspaceRoot
    $mode = Get-DeploymentMode
    $currentPath = Get-Location | Select-Object -ExpandProperty Path
    return ($workspaceRoot -eq $currentPath) -and ($mode -eq "monorepo")
}

# Check if repo has its own .gobuildme/ initialized.
function Test-RepoHasGoBuildMe {
    try {
        $repoRoot = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0 -and $repoRoot) {
            $gobuildmeDir = Join-Path $repoRoot ".gobuildme"
            return (Test-Path $gobuildmeDir -PathType Container)
        }
    } catch {
        # Git command failed
    }
    return $false
}

# Require repo to have .gobuildme/ - throws error if not.
# Use this in feature commands that need repo-level initialization.
function Assert-RepoGoBuildMe {
    if (-not (Test-RepoHasGoBuildMe)) {
        $repoRoot = $null
        try {
            $repoRoot = git rev-parse --show-toplevel 2>$null
        } catch {}
        $workspaceRoot = Get-WorkspaceRoot

        Write-Error "ERROR: This repository has not been initialized with GoBuildMe."
        Write-Error "       Run 'gobuildme init .' in this repo first, or use workspace root for cross-repo epics."
        if ($workspaceRoot) {
            Write-Error "       Workspace root: $workspaceRoot"
        }
        throw "Repository not initialized"
    }
}

# Require workspace root to be valid - throws error if not resolvable.
# Use this for commands that need workspace root (constitution, persona registry).
function Assert-WorkspaceRoot {
    $workspaceRoot = Get-WorkspaceRoot
    if (-not $workspaceRoot) {
        Write-Error "ERROR: Cannot determine workspace root."
        Write-Error "       Either:"
        Write-Error "       1. Run 'gobuildme init . --workspace' to create a workspace, or"
        Write-Error "       2. Run 'gobuildme init .' in a repo to create a single-repo setup, or"
        Write-Error "       3. Set GOBUILDME_WORKSPACE_ROOT environment variable"
        throw "Cannot determine workspace root"
    }

    # Verify .gobuildme/ exists
    $gobuildmeDir = Join-Path $workspaceRoot ".gobuildme"
    if (-not (Test-Path $gobuildmeDir -PathType Container)) {
        Write-Error "ERROR: GoBuildMe not initialized at $workspaceRoot"
        Write-Error "       Run 'gobuildme init .' first."
        throw "GoBuildMe not initialized"
    }

    # Only require manifest for workspace/monorepo mode
    # Single-repo mode works without manifest (backward compat)
    $mode = Get-DeploymentMode
    if ($mode -eq "workspace" -or $mode -eq "monorepo") {
        $manifest = Join-Path $gobuildmeDir "manifest.json"
        if (-not (Test-Path $manifest -PathType Leaf)) {
            Write-Error "ERROR: Workspace manifest missing at $manifest"
            Write-Error "       Run 'gobuildme init . --workspace' to initialize properly."
            throw "Workspace manifest missing"
        }
    }

    return $workspaceRoot
}

# Require to be inside a git repo - throws error if not.
# Use this for commands with git side effects (commit, push, PR).
function Assert-GitRepo {
    if (-not (Test-InGitRepo)) {
        Write-Error "ERROR: Not inside a git repository."
        Write-Error "       cd into a repo directory to run git operations."
        throw "Not inside a git repository"
    }
}

# Returns git root (ONLY for git operations).
# Returns null if not in a git repo.
function Get-GitRoot {
    try {
        $result = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0) {
            return $result
        }
    } catch {
        # Git command failed
    }
    return $null
}

# Returns constitution path (policies/ first, memory/ fallback).
# Single-repo/monorepo: policies/ → memory/ at root.
# Workspace: repo-local first (effective constitution already merges
# workspace shared layers). Falls back to workspace root if repo has none.
function Get-ConstitutionPath {
    $gbmRoot = try { Get-GoBuildMeRoot } catch { $null }
    $wsRoot = try { Get-WorkspaceRoot } catch { $null }

    $isWorkspace = $wsRoot -and $gbmRoot -and ($wsRoot -ne $gbmRoot)

    if ($isWorkspace) {
        # Workspace mode: repo-local first
        foreach ($subdir in @('policies', 'memory')) {
            $p = Join-Path $gbmRoot ".gobuildme/$subdir/constitution.md"
            if (Test-Path $p) { return $p }
        }
        # Fallback to workspace root if repo has no constitution
        foreach ($subdir in @('policies', 'memory')) {
            $p = Join-Path $wsRoot ".gobuildme/$subdir/constitution.md"
            if (Test-Path $p) { return $p }
        }
    } else {
        # Single-repo / monorepo: check policies/ then memory/ at root
        $root = if ($gbmRoot) { $gbmRoot } else { $wsRoot }
        if ($root) {
            foreach ($subdir in @('policies', 'memory')) {
                $p = Join-Path $root ".gobuildme/$subdir/constitution.md"
                if (Test-Path $p) { return $p }
            }
        }
    }

    # Final fallback
    if ($wsRoot) {
        $legacyPath = Join-Path $wsRoot ".gobuildme/memory/constitution.md"
        if (Test-Path $legacyPath) { return $legacyPath }
    }

    return $null
}

function Get-DevEnvironmentPath {
    $gbmRoot = try { Get-GoBuildMeRoot } catch { $null }
    $wsRoot = try { Get-WorkspaceRoot } catch { $null }

    $isWorkspace = $wsRoot -and $gbmRoot -and ($wsRoot -ne $gbmRoot)

    if ($isWorkspace) {
        $repoPath = Join-Path $gbmRoot ".gobuildme/policies/dev-environment.md"
        if (Test-Path $repoPath) { return $repoPath }

        $workspacePath = Join-Path $wsRoot ".gobuildme/policies/dev-environment.md"
        if (Test-Path $workspacePath) { return $workspacePath }
    } else {
        $root = if ($gbmRoot) { $gbmRoot } else { $wsRoot }
        if ($root) {
            $path = Join-Path $root ".gobuildme/policies/dev-environment.md"
            if (Test-Path $path) { return $path }
        }
    }

    return $null
}

# Returns architecture directories in search order: module → root.
# Guards against empty Get-GoBuildMeRoot results.
function Get-ArchitectureDirs {
    $dirs = @()
    $current = Get-GoBuildMeRoot

    # Guard: If no gobuildme root, return empty (caller should handle)
    if (-not $current) {
        return $dirs
    }

    # 1. Module/repo level (nearest .gobuildme/)
    $moduleArchDir = Join-Path $current ".gobuildme/docs/technical/architecture"
    if (Test-Path $moduleArchDir -PathType Container) {
        $dirs += $moduleArchDir
    }

    # 2. Workspace/monorepo root level (if different)
    $workspaceRoot = Get-WorkspaceRoot
    if ($workspaceRoot -ne $current) {
        $rootArchDir = Join-Path $workspaceRoot ".gobuildme/docs/technical/architecture"
        if (Test-Path $rootArchDir -PathType Container) {
            $dirs += $rootArchDir
        }
    }

    return $dirs
}

# Get grounding context path using Get-ArchitectureDirs for monorepo support.
# Returns first found grounding-context.md (module-level preferred over workspace-level).
# Returns empty string if not found.
#
# Usage: $GROUNDING_CONTEXT = Get-GroundingContextPath
function Get-GroundingContextPath {
    $archDirs = Get-ArchitectureDirs

    foreach ($dir in $archDirs) {
        $groundingPath = Join-Path $dir "grounding-context.md"
        if (Test-Path $groundingPath -PathType Leaf) {
            return $groundingPath
        }
    }

    # Not found - return empty (caller checks)
    return ""
}

# Get lessons learned path using Get-ArchitectureDirs for monorepo support.
# Returns first found lessons-learned.md (module-level preferred over workspace-level).
# Returns empty string if not found.
#
# Usage: $LESSONS_LEARNED = Get-LessonsLearnedPath
function Get-LessonsLearnedPath {
    $archDirs = Get-ArchitectureDirs

    foreach ($dir in $archDirs) {
        $lessonsPath = Join-Path $dir "lessons-learned.md"
        if (Test-Path $lessonsPath -PathType Leaf) {
            return $lessonsPath
        }
    }

    # Not found - return empty (caller checks)
    return ""
}

# Resolve context budget: dependency repos + trimming.
# Reads workspace.repos[].dependencies from config.yaml to find one-hop dependency repos.
# Applies GOBUILDME_CONTEXT_MAX_REPOS cap (default 5).
# Returns hashtable with repos, dependency_repos, total_repos, truncated, dropped_repos.
#
# Usage: $budget = Resolve-ContextBudget -Repos @("repo-a") -WorkspaceRoot "/path/to/ws"
function Resolve-ContextBudget {
    param(
        [string[]]$Repos = @(),
        [string]$WorkspaceRoot = ""
    )
    # Validate: must be a positive integer, fallback to 5
    $maxRepos = 5
    if ($env:GOBUILDME_CONTEXT_MAX_REPOS) {
        $parsed = 0
        if ([int]::TryParse($env:GOBUILDME_CONTEXT_MAX_REPOS, [ref]$parsed) -and $parsed -gt 0) {
            $maxRepos = $parsed
        }
    }

    # Filter empty entries
    $Repos = @($Repos | Where-Object { $_ })

    # Resolve dependency repos from config.yaml, with legacy manifest fallback.
    $depRepos = @()
    $configPath = if ($WorkspaceRoot) { Join-Path $WorkspaceRoot ".gobuildme" "config.yaml" } else { "" }
    $manifestPath = if ($WorkspaceRoot) { Join-Path $WorkspaceRoot ".gobuildme" "manifest.json" } else { "" }
    if (($configPath -and (Test-Path $configPath)) -or ($manifestPath -and (Test-Path $manifestPath))) {
        try {
            $pythonScript = @'
import json, os, sys
try:
    import yaml
except Exception:
    yaml = None
config_path, manifest_path = sys.argv[1], sys.argv[2]
data = {}
if config_path and os.path.isfile(config_path) and yaml is not None:
    with open(config_path, "r", encoding="utf-8") as f:
        loaded = yaml.safe_load(f) or {}
    data = loaded if isinstance(loaded, dict) else {}
elif manifest_path and os.path.isfile(manifest_path):
    with open(manifest_path, "r", encoding="utf-8") as f:
        loaded = json.load(f)
    data = loaded if isinstance(loaded, dict) else {}
workspace = data.get("workspace", {}) if isinstance(data, dict) else {}
repos = workspace.get("repos", []) if isinstance(workspace, dict) else []
print(json.dumps(repos if isinstance(repos, list) else []))
'@
            $wsReposJson = & python3 -c $pythonScript $configPath $manifestPath
            $wsRepos = $wsReposJson | ConvertFrom-Json
            if ($wsRepos) {
                $depMap = @{}
                foreach ($r in $wsRepos) {
                    $rp = $r.relative_path
                    $deps = @()
                    if ($r.PSObject.Properties.Name -contains 'dependencies') {
                        $deps = @($r.dependencies)
                    }
                    if ($rp) { $depMap[$rp] = $deps }
                }
                $seen = [System.Collections.Generic.HashSet[string]]::new()
                foreach ($repo in $Repos) { [void]$seen.Add($repo) }
                foreach ($repo in $Repos) {
                    $deps = $depMap[$repo]
                    if ($deps) {
                        foreach ($dep in $deps) {
                            if (-not $seen.Contains($dep)) {
                                $depRepos += $dep
                                [void]$seen.Add($dep)
                            }
                        }
                    }
                }
            }
        } catch {}
    }

    # Apply budget cap
    $allRepos = @($Repos) + @($depRepos)
    $total = $allRepos.Count
    $truncated = $total -gt $maxRepos
    $dropped = @()
    if ($truncated) {
        $kept = $allRepos[0..($maxRepos - 1)]
        $dropped = $allRepos[$maxRepos..($allRepos.Count - 1)]
        $finalRepos = @($kept | Where-Object { $_ -in $Repos })
        $finalDeps = @($kept | Where-Object { $_ -notin $Repos })
    } else {
        $finalRepos = @($Repos)
        $finalDeps = @($depRepos)
    }

    return [ordered]@{
        repos          = @($finalRepos)
        dependency_repos = @($finalDeps)
        total_repos    = $finalRepos.Count + $finalDeps.Count
        truncated      = $truncated
        dropped_repos  = @($dropped)
    }
}

# Returns the agent-specific skills directory.
# Reads 'agent' from config.yaml; returns ".augment/skills" for Auggie,
# ".claude/skills" for all others (including default when manifest is absent).
# PowerShell equivalent of bash get_skills_dir() in common.sh.
#
# Usage: $SkillsDir = Get-SkillsDir
function Get-SkillsDir {
    $gbmRoot = try { Get-GoBuildMeRoot } catch { "" }
    if (-not $gbmRoot) { return ".claude/skills" }
    $configPath = Join-Path $gbmRoot ".gobuildme\config.yaml"
    $agent = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "agent" -Key "id"
    if ($agent -eq "auggie") { return ".augment/skills" }
    $manifestPath = Join-Path $gbmRoot ".gobuildme\manifest.json"
    if (Test-Path $manifestPath) {
        try {
            $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
            if ($manifest.agent -eq "auggie") { return ".augment/skills" }
        } catch {}
    }
    return ".claude/skills"
}

# Returns epic scope based on context and environment.
# Used by /gbm.request to determine where to create epic registry.
#
# Returns: "local" | "cross_repo" | "cross_module"
function Get-EpicScope {
    $mode = Get-DeploymentMode

    # 1. Check environment variable override first
    if ($env:GOBUILDME_SCOPE) {
        switch ($env:GOBUILDME_SCOPE) {
            "cross" {
                # Map "cross" to specific mode based on workspace type
                if ($mode -eq "workspace") {
                    return "cross_repo"
                } elseif ($mode -eq "monorepo") {
                    return "cross_module"
                } else {
                    return "local"  # Single repo - cross makes no sense, fallback to local
                }
            }
            "local" {
                return "local"
            }
            default {
                Write-Warning "WARNING: Invalid GOBUILDME_SCOPE='$($env:GOBUILDME_SCOPE)', using default"
            }
        }
    }

    # 2. Deterministic defaults based on location
    if (Test-AtWorkspaceRoot) {
        return "cross_repo"  # Always cross-repo at workspace root
    }

    if (Test-AtMonorepoRoot) {
        # At monorepo root, default to local but could be cross_module
        # (templates may prompt interactively)
        return "local"
    }

    # 3. In repo/module - default to local (templates may prompt interactively)
    return "local"
}

# Populate repo identifiers for slice registry (cross-repo slices ONLY).
# Returns hashtable with repo_slug, repo_git_url, repo_path.
# Throws error if repo is not under workspace root (invalid configuration).
function Get-RepoIdentifiers {
    $repoRoot = $null
    try {
        $repoRoot = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -ne 0) {
            $repoRoot = $null
        }
    } catch {
        # Git command failed
    }
    $workspaceRoot = Get-WorkspaceRoot

    # Normalize paths to handle symlinks
    if ($repoRoot) {
        $repoRoot = (Resolve-Path $repoRoot -ErrorAction SilentlyContinue).Path
    }
    if ($workspaceRoot) {
        $workspaceRoot = (Resolve-Path $workspaceRoot -ErrorAction SilentlyContinue).Path
    }

    # repo_slug: folder name
    $repoSlug = ""
    if ($repoRoot) {
        $repoSlug = Split-Path $repoRoot -Leaf
    }

    # repo_git_url: git remote origin (OPTIONAL - don't block if missing)
    $repoGitUrl = ""
    if (Test-InGitRepo) {
        try {
            $repoGitUrl = git remote get-url origin 2>$null
            if ($LASTEXITCODE -ne 0) {
                $repoGitUrl = ""
            }
        } catch {
            # Note: Empty is OK (detached remotes, local-only repos)
        }
    }

    # repo_path: relative path from workspace root
    # VALIDATION: repo must be under workspace root for cross-repo mode
    $repoPath = ""
    if ($workspaceRoot -and $repoRoot -and ($workspaceRoot -ne $repoRoot)) {
        # Check that repo_root starts with workspace_root (is nested under it)
        if (-not $repoRoot.StartsWith($workspaceRoot)) {
            Write-Error "ERROR: Repository '$repoRoot' is not under workspace '$workspaceRoot'"
            Write-Error "       Cross-repo mode requires all repos to be nested under the workspace directory."
            Write-Error "       Move the repo under the workspace, or use local mode instead."
            throw "Repository not under workspace"
        }
        # Compute relative path
        $repoPath = $repoRoot.Substring($workspaceRoot.Length).TrimStart([System.IO.Path]::DirectorySeparatorChar)
    }

    return @{
        repo_slug = $repoSlug
        repo_git_url = $repoGitUrl
        repo_path = $repoPath
    }
}

# =============================================================================
# LEGACY REPOSITORY CONTEXT HELPERS
# =============================================================================
# These functions are maintained for backward compatibility.
# New code should prefer the monorepo/workspace-aware functions above.
# =============================================================================

# Get repository root, with fallback for non-git repositories.
# NOTE: For monorepo/workspace support, prefer Get-GoBuildMeRoot or Get-GitRoot.
function Get-RepoRoot {
    try {
        $result = git rev-parse --show-toplevel 2>$null
        if ($LASTEXITCODE -eq 0) {
            return $result
        }
    } catch {
        # Git command failed
    }
    
    # Fall back to script location for non-git repos
    return (Resolve-Path (Join-Path $PSScriptRoot "../../..")).Path
}

# Get current branch, with fallback for non-git repositories.
# IMPORTANT: This function should NEVER return "main" as a silent fallback.
# If no branch can be determined, it returns "__NO_BRANCH__" which will trigger
# downstream guards to prevent accidental commits to protected branches.
function Get-CurrentBranch {
    # Protected branch names that should never be returned as fallback
    $ProtectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")

    # First check if SPECIFY_FEATURE environment variable is set
    if ($env:SPECIFY_FEATURE) {
        return $env:SPECIFY_FEATURE
    }

    # Then check git if available
    try {
        $result = git rev-parse --abbrev-ref HEAD 2>$null
        if ($LASTEXITCODE -eq 0) {
            return $result
        }
        $currentBranch = git branch --show-current 2>$null
        if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($currentBranch)) {
            return $currentBranch
        }
    } catch {
        # Git command failed
    }

    # For non-git repos, try to find the latest feature directory
    $repoRoot = Get-RepoRoot
    # Use hidden .gobuildme/specs exclusively
    $specsDir = Join-Path $repoRoot '.gobuildme/specs'

    if (Test-Path $specsDir) {
        $latestFeature = ""
        $latestTime = [DateTime]::MinValue

        Get-ChildItem -Path $specsDir -Directory | ForEach-Object {
            # Skip protected branch names in feature directories
            if ($ProtectedBranches -notcontains $_.Name) {
                $modTime = $_.LastWriteTime
                if ($modTime -gt $latestTime) {
                    $latestTime = $modTime
                    $latestFeature = $_.Name
                }
            }
        }

        if ($latestFeature) {
            return $latestFeature
        }
    }

    # CRITICAL FIX: Do NOT return "main" as fallback - this caused commits to main branch.
    # Return a sentinel value that will fail downstream branch checks.
    Write-Warning "Could not determine feature branch. Set SPECIFY_FEATURE or create a feature branch."
    return "__NO_BRANCH__"
}

function Test-HasGit {
    try {
        git rev-parse --show-toplevel 2>$null | Out-Null
        return ($LASTEXITCODE -eq 0)
    } catch {
        return $false
    }
}

function Test-FeatureBranch {
    param(
        [string]$Branch,
        [bool]$HasGit = $true,
        [switch]$AllowProtectedBranch
    )

    # For non-git repos, we can't enforce branch naming but still provide output
    if (-not $HasGit) {
        Write-Warning "[specify] Warning: Git repository not detected; skipped branch validation"
        return $true
    }

    # Check for sentinel value indicating branch detection failed
    if ($Branch -eq "__NO_BRANCH__") {
        Write-Error "ERROR: Could not determine current branch."
        Write-Error "Please create a feature branch: git checkout -b <feature-name>"
        Write-Error "Or set SPECIFY_FEATURE environment variable to the feature name."
        return $false
    }

    # Check if it's a meaningful feature branch (not main, master, develop, etc.)
    if ($Branch -match '^(main|master|develop|dev|staging|production|prod)$') {
        if ($AllowProtectedBranch) {
            Write-Warning "Protected branch detected ($Branch); continuing because this command allows request/planning work on protected branches."
            Write-Warning "Feature-branch enforcement starts at /gbm.implement; do not switch branches just to satisfy request/plan."
            return $true
        }
        Write-Error "ERROR: Not on a feature branch. Current branch: $Branch"
        Write-Error "Feature branches should be named descriptively, like: feature-name or jira-123-feature-name"
        return $false
    }
    return $true
}

function Get-SpecsRoot {
    param([string]$RepoRoot)
    return (Join-Path $RepoRoot '.gobuildme/specs')
}

# Normalize a slug to kebab-case lowercase.
# Converts underscores/spaces to hyphens, lowercases, preserves -- separator.
# Example: "MyEpic" → "myepic", "FrontEnd_UI" → "frontend-ui", "My Epic" → "my-epic"
function Normalize-Slug {
    param([Alias("Input")][string]$Slug)
    # Step 1: Lowercase
    $result = $Slug.ToLowerInvariant()
    # Step 2: Preserve -- by replacing with placeholder
    $result = $result.Replace('--', '__DOUBLE_DASH__')
    # Step 3: Replace underscores, spaces, and other non-alphanumeric with hyphens
    $result = [regex]::Replace($result, '[^a-z0-9-]', '-')
    # Step 4: Collapse multiple hyphens to single
    $result = [regex]::Replace($result, '-{2,}', '-')
    # Step 5: Restore -- separator
    $result = $result.Replace('__DOUBLE_DASH__', '--')
    # Step 6: Trim leading/trailing hyphens
    $result = $result.Trim('-')
    return $result
}

# Get feature directory, supporting both standalone and sliced epics.
# For sliced epics (feature_name contains "--"), resolves to specs/epics/<epic>/<slice>/
# For standalone features, resolves to specs/<feature>/
#
# SIGNATURES (backward compatible):
#   Get-FeatureDir                                    # Uses $env:FEATURE_NAME and Get-GoBuildMeRoot
#   Get-FeatureDir -FeatureName "feature-name"        # Uses specified feature name and Get-GoBuildMeRoot
#   Get-FeatureDir -RepoRoot $root -Branch $branch    # LEGACY: Uses specified repo_root (for backward compat)
#
# RETURNS:
#   - Feature directory path (may not exist yet for new features)
#   - $null with error if GoBuildMe not initialized (new signature only)
#   - For epic slices (feature_name contains "--"): returns expected path even if not in registry yet
#
# NOTE: If feature_name contains "--", it's an epic slice (<epic>--<slice> format).
#       The function will look in specs/epics/<epic>/<slice>/.
# CONTRACT: LENIENT — returns the expected path even when the directory doesn't
# exist yet, allowing downstream logic (New-Item) to create it.  This differs from
# the Python implementation (roots.py:get_feature_dir) which uses a STRICT contract
# and returns $null when the directory is absent.
function Get-FeatureDir {
    param(
        [string]$RepoRoot,
        [string]$Branch,
        [string]$FeatureName
    )

    $root = $null
    $resolvedFeatureName = $null
    $specsRoot = $null
    $isLegacySignature = $false

    # Detect signature: RepoRoot+Branch = legacy, FeatureName or nothing = new
    if ($RepoRoot -and $Branch) {
        # LEGACY signature: Get-FeatureDir -RepoRoot $root -Branch $branch
        $root = $RepoRoot
        $resolvedFeatureName = $Branch
        $specsRoot = Get-SpecsRoot -RepoRoot $root
        $isLegacySignature = $true
    } else {
        # NEW signature: Get-FeatureDir [-FeatureName "name"]
        if ($FeatureName) {
            $resolvedFeatureName = $FeatureName
        } elseif ($env:FEATURE_NAME) {
            $resolvedFeatureName = $env:FEATURE_NAME
        } else {
            Write-Error "ERROR: Cannot resolve feature dir - no feature name specified"
            Write-Error "       Provide -FeatureName parameter or set FEATURE_NAME environment variable"
            return $null
        }

        $root = Get-GoBuildMeRoot

        # Guard: require valid gobuildme root with .gobuildme/ directory
        $gobuildmeDir = if ($root) { Join-Path $root ".gobuildme" } else { $null }
        if (-not $root -or -not (Test-Path $gobuildmeDir -PathType Container)) {
            Write-Error "ERROR: Cannot resolve feature dir - GoBuildMe not initialized"
            Write-Error "       Run 'gobuildme init .' to initialize GoBuildMe."
            return $null
        }

        $specsRoot = Join-Path $root ".gobuildme/specs"
    }

    # Step 1: Check flat layout first (existing feature)
    $flatPath = Join-Path $specsRoot $resolvedFeatureName
    if (Test-Path $flatPath -PathType Container) {
        return $flatPath
    }

    # Step 2: Parse feature_name for double-dash (epic/slice separator)
    if ($resolvedFeatureName -like '*--*') {
        $parts = $resolvedFeatureName -split '--', 2
        $epicPart = $parts[0]
        $slicePart = $parts[1]
        $epic = Normalize-Slug -Input $epicPart
        $slice = Normalize-Slug -Input $slicePart

        # Check registry first (canonical source of truth)
        $registry = Join-Path $specsRoot "epics/$epic/slice-registry.yaml"
        if (Test-Path $registry) {
            $registryContent = Get-Content $registry -Raw
            # Verify slice exists in registry (anchored match to avoid substrings)
            if ($registryContent -match "(?m)^\s*slice_name:\s*$slice$") {
                return (Join-Path $specsRoot "epics/$epic/$slice")
            }
        }

        # Fallback to directory check
        $sliceDir = Join-Path $specsRoot "epics/$epic/$slice"
        if (Test-Path $sliceDir -PathType Container) {
            return $sliceDir
        }

        # For epic--slice branches without existing registry:
        # Return the expected path (don't error) - let template show warning
        # This allows /gbm.request to display "orphan slice" warning and let user proceed
        # (Templates handle missing registry gracefully, see request.md step 6)
        return $sliceDir
    }

    # Step 3: Search epics directory for matching slice (slice-name-only case)
    # Skip this if feature_name contains "--" (we already tried explicit epic path above)
    $epicsRoot = Join-Path $specsRoot "epics"
    if (Test-Path $epicsRoot -PathType Container) {
        Get-ChildItem -Path $epicsRoot -Directory | ForEach-Object {
            $epicDir = $_.FullName
            $sliceDir = Join-Path $epicDir $resolvedFeatureName
            if (Test-Path $sliceDir -PathType Container) {
                return $sliceDir
            }
        }
    }

    # Step 4: For simple features (no "--"): return flat path (may need to be created)
    return (Join-Path $specsRoot $resolvedFeatureName)
}

# Get all valid feature directories (standalone + sliced).
# Returns paths to all feature directories for spec enumeration.
#
# USAGE:
#   . common.ps1
#   $repoRoot = Get-RepoRoot
#   foreach ($featureDir in (Get-AllFeatureDirs -RepoRoot $repoRoot)) {
#       Write-Host "Processing: $featureDir"
#   }
#
# RETURNS:
#   - Standalone features: .gobuildme/specs/<feature>/
#   - Sliced features: .gobuildme/specs/epics/<epic>/<slice>/
#
# NOTE: This is infrastructure for progress tracking, telemetry, CI status, etc.
#       If no scripts currently call it, that's intentional - it's available for future use.
function Get-AllFeatureDirs {
    param([string]$RepoRoot)
    $specsRoot = Get-SpecsRoot -RepoRoot $RepoRoot
    $dirs = @()

    # Standalone features: specs/<feature>/
    if (Test-Path $specsRoot) {
        Get-ChildItem -Path $specsRoot -Directory | ForEach-Object {
            # Exclude epics directory (it contains sliced features, not standalone)
            if ($_.Name -ne 'epics') {
                $dirs += $_.FullName
            }
        }
    }

    # Sliced features: specs/epics/<epic>/<slice>/
    $epicsRoot = Join-Path $specsRoot 'epics'
    if (Test-Path $epicsRoot) {
        Get-ChildItem -Path $epicsRoot -Directory | ForEach-Object {
            $epicDir = $_.FullName
            Get-ChildItem -Path $epicDir -Directory | ForEach-Object {
                # Exclude registry file (just in case)
                if ($_.Name -ne 'slice-registry.yaml') {
                    $dirs += $_.FullName
                }
            }
        }
    }

    return $dirs
}

function Get-FeatureSlugFromDirPath {
    param([string]$DirPath)

    try {
        $resolved = [System.IO.Path]::GetFullPath($DirPath)
    } catch {
        return ""
    }

    $parts = $resolved -split '[\\/]'
    $specsIndex = [Array]::IndexOf($parts, "specs")
    if ($specsIndex -lt 0) {
        return ""
    }

    $tail = @()
    if ($specsIndex + 1 -lt $parts.Length) {
        $tail = $parts[($specsIndex + 1)..($parts.Length - 1)]
    }
    if ($tail.Length -ge 3 -and $tail[0] -eq "epics") {
        return "$($tail[1])--$($tail[2])"
    }
    if ($tail.Length -ge 1) {
        return $tail[0]
    }
    return ""
}

function Get-SingleFeatureSlugFromSpecsRoot {
    param([string]$SpecsRoot)

    if (-not $SpecsRoot -or -not (Test-Path $SpecsRoot -PathType Container)) {
        return ""
    }

    $candidates = @()
    Get-ChildItem -Path $SpecsRoot -Directory | Sort-Object Name | ForEach-Object {
        if ($_.Name -eq "epics") {
            Get-ChildItem -Path $_.FullName -Directory | Sort-Object Name | ForEach-Object {
                $epicName = $_.Name
                Get-ChildItem -Path $_.FullName -Directory | Sort-Object Name | ForEach-Object {
                    $candidates += "$epicName--$($_.Name)"
                }
            }
        } else {
            $candidates += $_.Name
        }
    }

    if ($candidates.Count -eq 1) {
        return $candidates[0]
    }
    return ""
}

function Get-ActiveFeatureName {
    if ($env:FEATURE_NAME) {
        return $env:FEATURE_NAME
    }

    $fromPwd = Get-FeatureSlugFromDirPath -DirPath (Get-Location).Path
    if ($fromPwd) {
        return $fromPwd
    }

    $gbmRoot = Get-GoBuildMeRoot
    if (-not $gbmRoot -or -not (Test-Path (Join-Path $gbmRoot ".gobuildme") -PathType Container)) {
        return ""
    }

    $currentBranch = Get-CurrentBranch
    if ($currentBranch) {
        $branchFeatureDir = Get-FeatureDir -FeatureName $currentBranch 2>$null
        if ($branchFeatureDir -and (Test-Path $branchFeatureDir -PathType Container)) {
            return $currentBranch
        }
    }

    $singleFeature = Get-SingleFeatureSlugFromSpecsRoot -SpecsRoot (Join-Path $gbmRoot ".gobuildme/specs")
    if ($singleFeature) {
        return $singleFeature
    }

    if ($currentBranch) {
        return $currentBranch
    }

    return ""
}

function Get-FeaturePathsEnv {
    # Use workspace-aware root resolution
    $gbmRoot = Get-GoBuildMeRoot
    $workspaceRoot = Get-WorkspaceRoot
    $repoRoot = Get-RepoRoot
    $currentBranch = Get-CurrentBranch
    $hasGit = Test-HasGit

    # Prefer explicit or feature-owned context before falling back to branch name.
    $featureName = Get-ActiveFeatureName
    $featureDir = $null
    if ($featureName) {
        $featureDir = Get-FeatureDir -FeatureName $featureName
    }

    # Get constitution path (delegates to workspace-aware resolver)
    $constitutionPath = Get-ConstitutionPath

    # Get architecture directories (module → root order)
    $archDirs = Get-ArchitectureDirs
    $archDirsString = if ($archDirs) { $archDirs -join [System.IO.Path]::PathSeparator } else { "" }

    # Get deployment mode for consistency with bash
    $deploymentMode = Get-DeploymentMode

    [PSCustomObject]@{
        # Workspace-aware roots
        WORKSPACE_ROOT    = $workspaceRoot
        GBM_ROOT          = $gbmRoot
        CONSTITUTION_PATH = $constitutionPath
        ARCHITECTURE_DIRS = $archDirsString
        MODE              = $deploymentMode
        # Git context
        REPO_ROOT         = $repoRoot
        CURRENT_BRANCH    = $currentBranch
        FEATURE_NAME      = $featureName
        HAS_GIT           = $hasGit
        # Feature paths (FEATURE_DIR is ABSOLUTE - do not prepend REPO_ROOT)
        FEATURE_DIR       = $featureDir
        FEATURE_SPEC      = if ($featureDir) { Join-Path $featureDir 'spec.md' } else { $null }
        REQUEST_FILE      = if ($featureDir) { Join-Path $featureDir 'request.md' } else { $null }
        IMPL_PLAN         = if ($featureDir) { Join-Path $featureDir 'plan.md' } else { $null }
        TASKS             = if ($featureDir) { Join-Path $featureDir 'tasks.md' } else { $null }
        RESEARCH          = if ($featureDir) { Join-Path $featureDir 'research.md' } else { $null }
        DATA_MODEL        = if ($featureDir) { Join-Path $featureDir 'data-model.md' } else { $null }
        QUICKSTART        = if ($featureDir) { Join-Path $featureDir 'quickstart.md' } else { $null }
        CONTRACTS_DIR     = if ($featureDir) { Join-Path $featureDir 'contracts' } else { $null }
        PRD               = if ($featureDir) { Join-Path $featureDir 'docs/references/PRD.md' } else { $null }
    }
}

function Test-FileExists {
    param([string]$Path, [string]$Description)
    if (Test-Path -Path $Path -PathType Leaf) {
        Write-Output "  ✓ $Description"
        return $true
    } else {
        Write-Output "  ✗ $Description"
        return $false
    }
}

function Test-DirHasFiles {
    param([string]$Path, [string]$Description)
    if ((Test-Path -Path $Path -PathType Container) -and (Get-ChildItem -Path $Path -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer } | Select-Object -First 1)) {
        Write-Output "  ✓ $Description"
        return $true
    } else {
        Write-Output "  ✗ $Description"
        return $false
    }
}

# =============================================================================
# SCOPE VALIDATION HELPERS
# =============================================================================
# These functions support slice scope validation and constitution traceability.
# Used by validate-slice-consistency.ps1 and other validation scripts.
# =============================================================================

<#
.SYNOPSIS
    Gets the base branch for git diff comparison.

.DESCRIPTION
    Priority: constitution config -> origin/HEAD -> "main" fallback

.EXAMPLE
    $baseBranch = Get-BaseBranch
#>
function Get-BaseBranch {
    # 1. Check constitution for explicit config
    $constitutionPath = Get-ConstitutionPath
    if ($constitutionPath -and (Test-Path $constitutionPath)) {
        $content = Get-Content $constitutionPath -Raw -ErrorAction SilentlyContinue
        if ($content -match '<!-- default_branch: (\w+) -->') {
            return $Matches[1]
        }
    }

    # 2. Try origin/HEAD
    $originHead = git symbolic-ref refs/remotes/origin/HEAD 2>$null
    if ($originHead) {
        return ($originHead -replace 'refs/remotes/origin/', '')
    }

    # 3. Fallback
    return "main"
}

<#
.SYNOPSIS
    Normalizes git diff path to scope path format based on registry_mode.

.DESCRIPTION
    Git diff paths are always repo-relative; scope paths vary by mode.
    - local: no change (both repo-relative)
    - cross_module: strip module_path prefix
    - cross_repo: add repo_path prefix

.EXAMPLE
    $normalized = Get-NormalizedPathForScope -File "apps/api/src/handler.py" -Mode "cross_module" -ModulePath "apps/api"
    # Returns: "src/handler.py"
#>
function Get-NormalizedPathForScope {
    param(
        [Parameter(Mandatory=$true)]
        [string]$File,
        [string]$Mode = "local",
        [string]$ModulePath,
        [string]$RepoPath
    )

    switch ($Mode) {
        "local" {
            # No normalization needed - both repo-relative
            return $File
        }
        "cross_module" {
            # Strip module_path prefix from repo-relative git diff path
            if ($ModulePath -and $File.StartsWith("$ModulePath/")) {
                return $File.Substring($ModulePath.Length + 1)
            }
            return $File
        }
        "cross_repo" {
            # Prefix repo_path to repo-relative git diff path
            if ($RepoPath) {
                return "$RepoPath/$File"
            }
            return $File
        }
        default {
            return $File
        }
    }
}

<#
.SYNOPSIS
    Tests if a file path matches allowed scope in scope.json.

.DESCRIPTION
    Checks excludes first (deny takes priority), then allowed_files (exact match),
    then allowed_patterns (glob matching).

.EXAMPLE
    if (Test-FileInScope -File "src/auth/handler.py" -ScopeFile "$FEATURE_DIR/scope.json") {
        Write-Host "File is in scope"
    }
#>
function Test-FileInScope {
    param(
        [Parameter(Mandatory=$true)]
        [string]$File,
        [Parameter(Mandatory=$true)]
        [string]$ScopeFile
    )

    if (-not (Test-Path $ScopeFile)) {
        return $true  # No scope file = everything allowed
    }

    $scope = Get-Content $ScopeFile -Raw | ConvertFrom-Json

    function Test-ScopePatternMatch {
        param(
            [Parameter(Mandatory=$true)]
            [string]$Path,
            [Parameter(Mandatory=$true)]
            [string]$Pattern
        )

        $candidates = [System.Collections.Generic.List[string]]::new()
        $candidates.Add($Pattern)
        if ($Pattern.Contains("**/")) {
            $collapsed = $Pattern.Replace("**/", "")
            if (-not $candidates.Contains($collapsed)) {
                $candidates.Add($collapsed)
            }
        }
        if ($Pattern.Contains("/**")) {
            $collapsed = $Pattern.Replace("/**", "")
            if (-not $candidates.Contains($collapsed)) {
                $candidates.Add($collapsed)
            }
        }

        foreach ($candidate in $candidates) {
            $wildcardCandidates = [System.Collections.Generic.List[string]]::new()
            $wildcardCandidates.Add($candidate)
            $psPattern = $candidate -replace '\*\*', '*'
            if (-not $wildcardCandidates.Contains($psPattern)) {
                $wildcardCandidates.Add($psPattern)
            }

            foreach ($wildcard in $wildcardCandidates) {
                if ($Path -like $wildcard) {
                    return $true
                }
            }
        }

        return $false
    }

    # 1. CHECK EXPLICIT ALLOWED_FILES FIRST
    $allowedFiles = $scope.allowed_files
    if ($allowedFiles -and ($File -in $allowedFiles)) {
        return $true  # Exact match
    }

    # 2. CHECK EXCLUDES
    $excludes = $scope.excludes
    if ($excludes) {
        foreach ($pattern in $excludes) {
            if (Test-ScopePatternMatch -Path $File -Pattern $pattern) {
                return $false  # Explicitly excluded
            }
        }
    }

    # 3. CHECK ALLOWED_PATTERNS (glob matching)
    $allowedPatterns = $scope.allowed_patterns
    if ($allowedPatterns) {
        foreach ($pattern in $allowedPatterns) {
            if (Test-ScopePatternMatch -Path $File -Pattern $pattern) {
                return $true
            }
        }
    }

    # Not in any allowed path/pattern
    return $false
}

<#
.SYNOPSIS
    Gets a value from a JSON file.

.EXAMPLE
    $value = Get-JsonValue -File "scope.json" -Key "scope_precision"
#>
function Get-JsonValue {
    param(
        [Parameter(Mandatory=$true)]
        [string]$File,
        [Parameter(Mandatory=$true)]
        [string]$Key
    )

    if (-not (Test-Path $File)) {
        return $null
    }

    try {
        $json = Get-Content $File -Raw | ConvertFrom-Json
        return $json.$Key
    } catch {
        return $null
    }
}

<#
.SYNOPSIS
    Gets a value from a YAML file.

.DESCRIPTION
    Uses powershell-yaml module if available, otherwise falls back to regex.

.EXAMPLE
    $value = Get-YamlValue -File "slice-registry.yaml" -Key "mode"
#>
function Get-YamlValue {
    param(
        [Parameter(Mandatory=$true)]
        [string]$File,
        [Parameter(Mandatory=$true)]
        [string]$Key
    )

    if (-not (Test-Path $File)) {
        return $null
    }

    # Try powershell-yaml module first
    if (Get-Module -ListAvailable -Name powershell-yaml) {
        try {
            Import-Module powershell-yaml -ErrorAction SilentlyContinue
            $yaml = Get-Content $File -Raw | ConvertFrom-Yaml
            return $yaml.$Key
        } catch { }
    }

    # Fallback: simple regex for top-level keys
    $content = Get-Content $File -Raw
    if ($content -match "(?m)^${Key}:\s*(.+)$") {
        return $Matches[1].Trim().Trim('"').Trim("'")
    }

    return $null
}

<#
.SYNOPSIS
    Parses epic_slug and slice_name from branch name.

.DESCRIPTION
    Branch format: <epic>--<slice> (e.g., "user-auth--backend-api")

.EXAMPLE
    $result = Get-EpicFromBranch -Branch "user-auth--backend-api"
    # Returns: @{ EpicSlug = "user-auth"; SliceName = "backend-api" }
#>
function Get-EpicFromBranch {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Branch
    )

    if ($Branch -like '*--*') {
        $parts = $Branch -split '--', 2
        return @{
            EpicSlug = $parts[0]
            SliceName = $parts[1]
        }
    }

    return $null
}

<#
.SYNOPSIS
    Read a workflow_enforcement value from config.yaml.
.DESCRIPTION
    Reads a key from the workflow_enforcement section of .gobuildme/config.yaml.
    Falls back to legacy manifest values for upgraded projects, then DefaultValue when
    config is missing, the key is absent, or an error occurs.
    Mirrors the bash read_workflow_enforcement_value() function in common.sh.
.PARAMETER Key
    The workflow_enforcement key to read (e.g. "task_completion_gate", "evidence_gate").
.PARAMETER DefaultValue
    Value to return when the key is not found or an error occurs.
.EXAMPLE
    $mode = Read-WorkflowEnforcementValue -Key "task_completion_gate" -DefaultValue "block"
#>
function Read-WorkflowEnforcementValue {
    param(
        [Parameter(Mandatory = $true)][string]$Key,
        [Parameter(Mandatory = $true)][string]$DefaultValue
    )

    $gbmRoot = $null
    try { $gbmRoot = Get-GoBuildMeRoot } catch { $gbmRoot = $null }
    if (-not $gbmRoot) { return $DefaultValue }

    $configPath = Join-Path $gbmRoot ".gobuildme/config.yaml"
    if (Test-Path $configPath -PathType Leaf) {
        $configValue = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "workflow_enforcement" -Key $Key
        if ((-not $configValue) -and $Key -eq "task_completion_gate") {
            $configValue = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "workflow_enforcement" -Key "task_gate_mode"
        }
        if ($configValue) { return "$configValue".ToLower().Trim() }
    }

    $manifestPath = Join-Path $gbmRoot ".gobuildme/manifest.json"
    if (-not (Test-Path $manifestPath)) { return $DefaultValue }

    try {
        $manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $wf = $manifest.workflow_enforcement
        if (-not $wf) { return $DefaultValue }
        $value = $wf.$Key
        if (($null -eq $value -or "$value" -eq "") -and $Key -eq "task_completion_gate") {
            $value = $wf.task_gate_mode
        }
        if ($null -eq $value -or "$value" -eq "") { return $DefaultValue }
        return "$value".ToLower().Trim()
    } catch {
        return $DefaultValue
    }
}

function Read-DefaultPersonaValue {
    param([string]$Root)

    if (-not $Root) { return "" }
    $configPath = Join-Path $Root ".gobuildme/config.yaml"
    $value = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "personas" -Key "default_persona"
    if ($value) { return $value }

    $legacyPath = Join-Path $Root ".gobuildme/config/personas.yaml"
    if (Test-Path $legacyPath -PathType Leaf) {
        try {
            foreach ($line in Get-Content -Path $legacyPath -Encoding UTF8) {
                if ($line -match "^\s*default_persona:\s*(.*)$") {
                    return $matches[1].Trim().Trim('"').Trim("'")
                }
            }
        } catch {}
    }
    return ""
}

function Get-ArchitectureRelevantManifests {
    return @("package.json", "pyproject.toml", "go.mod", "Cargo.toml", "pom.xml", "build.gradle", "build.gradle.kts", "Gemfile", "composer.json", "setup.py", "setup.cfg", "CMakeLists.txt")
}

function Test-HasSourceFiles {
    param([string]$Root = ".")

    $codeExtensions = @('php', 'py', 'js', 'ts', 'java', 'go', 'rb', 'cs', 'rs', 'kt', 'swift', 'cpp', 'c')
    $excludePaths = @('.gobuildme', 'node_modules', 'venv', 'vendor', '.venv', 'build', 'dist', '.git', '.next', '__pycache__')

    foreach ($ext in $codeExtensions) {
        $files = Get-ChildItem -Path $Root -Filter "*.$ext" -Recurse -File -ErrorAction SilentlyContinue |
            Where-Object {
                $filePath = $_.FullName
                foreach ($excludePath in $excludePaths) {
                    if ($filePath -like "*\$excludePath\*" -or $filePath -like "*/$excludePath/*") {
                        return $false
                    }
                }
                return $true
            }
        if ($files) {
            return $true
        }
    }
    return $false
}

function Test-HasArchitectureRelevantArtifacts {
    param([string]$Root = ".")

    foreach ($manifestName in Get-ArchitectureRelevantManifests) {
        if (Test-Path (Join-Path $Root $manifestName) -PathType Leaf) {
            return $true
        }
    }
    return (Test-HasSourceFiles -Root $Root)
}

function Read-ProjectContextValue {
    param(
        [Parameter(Mandatory = $true)][string]$Key,
        [Parameter(Mandatory = $true)][string]$DefaultValue
    )

    $gbmRoot = $null
    try { $gbmRoot = Get-GoBuildMeRoot } catch { $gbmRoot = $null }
    if (-not $gbmRoot) { return $DefaultValue }

    $configPath = Join-Path $gbmRoot ".gobuildme/config.yaml"
    if (Test-Path $configPath -PathType Leaf) {
        try {
            $lines = Get-Content -Path $configPath -Encoding UTF8
            $inProject = $false
            $inContext = $false
            foreach ($line in $lines) {
                if ($line -match "^project:\s*$") {
                    $inProject = $true
                    $inContext = $false
                    continue
                }
                if ($inProject -and $line -match "^[^\s#][^:]*:") {
                    $inProject = $false
                    $inContext = $false
                }
                if ($inProject -and $line -match "^\s+context:\s*$") {
                    $inContext = $true
                    continue
                }
                if ($inContext -and $line -match "^\s+[^:\s][^:]*:" -and $line -notmatch "^\s{4,}") {
                    $inContext = $false
                }
                if ($inContext -and $line -match ("^\s+" + [regex]::Escape($Key) + ":\s*(.*)$")) {
                    $value = $matches[1].Trim().Trim('"').Trim("'")
                    if ($value) { return $value.ToLower().Trim() }
                }
            }
        } catch {}
    }

    $manifestPath = Join-Path $gbmRoot ".gobuildme/manifest.json"
    if (-not (Test-Path $manifestPath)) { return $DefaultValue }

    try {
        $manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        $projectContext = $manifest.project_context
        if (-not $projectContext) { return $DefaultValue }
        $value = $projectContext.$Key
        if ($null -eq $value -or "$value" -eq "") { return $DefaultValue }
        return "$value".ToLower().Trim()
    } catch {
        return $DefaultValue
    }
}

function Test-ArchitectureBaselineRequired {
    param([string]$Root = ".")

    $projectMode = Read-ProjectContextValue -Key "project_mode" -DefaultValue "unknown"
    if ($projectMode -eq "existing") {
        return $true
    }
    return (Test-HasArchitectureRelevantArtifacts -Root $Root)
}

function Invoke-TestRunnerContract {
    param(
        [Parameter(Mandatory = $true)][string]$Kind,
        [string[]]$Paths = @()
    )

    $gbmRoot = $null
    try { $gbmRoot = Get-GoBuildMeRoot } catch { $gbmRoot = $null }
    if (-not $gbmRoot) { return $null }

    $manifestPath = Join-Path $gbmRoot ".gobuildme/manifest.json"
    if (-not (Test-Path $manifestPath)) { return $null }

    $helperPath = $null
    foreach ($candidateHelper in @(
        (Join-Path $PSScriptRoot "..\test-runner-contract.py"),
        (Join-Path $PSScriptRoot "..\..\test-runner-contract.py")
    )) {
        $resolvedHelper = Resolve-Path $candidateHelper -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($resolvedHelper) {
            $helperPath = $resolvedHelper.Path
            break
        }
    }
    if (-not $helperPath -or -not (Test-Path $helperPath)) { return $null }

    $args = @($helperPath, "--manifest", $manifestPath, "--kind", $Kind, "--execute", "--json")
    foreach ($path in $Paths) {
        if (-not [string]::IsNullOrWhiteSpace($path)) {
            $args += @("--path", $path)
        }
    }

    try {
        $output = Invoke-GoBuildMePython -Arguments $args
        $exitCode = $LASTEXITCODE
        if ($output -and ($output | Out-String).Trim()) {
            return @{
                ExitCode = $exitCode
                Json = ($output | Out-String).Trim()
            }
        }
    } catch {
        return $null
    }

    return $null
}
