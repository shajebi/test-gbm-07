# Purpose : Cross-repo readiness preflight gate for workspace/monorepo projects.
# Why     : Before specify/plan on cross-repo epics, ensures all repos are
#           mapped, architecture docs are in place, and slice registries are
#           internally consistent.
# How     : Reads manifest mode, discovers repo paths, validates architecture
#           presence per repo, and checks slice-registry.yaml integrity for
#           any active epic in the workspace root.
# Exit    : 0 = ready; 1 = not ready (blocking issues found).
#
# Usage:
#   .\check-workspace-readiness.ps1 [-Epic <slug>] [-Json] [-WarnOnly] [-Mode <mode>]
#
# Parameters:
#   -Epic <slug>   Limit slice registry check to a specific epic
#   -Json          Emit machine-readable JSON summary to stdout
#   -WarnOnly      Treat all findings as warnings (non-blocking)
#   -Mode <mode>   Workflow mode: full|lite|quickfix (auto-detect if omitted)

param(
    [string]$Epic = "",
    [switch]$Json,
    [switch]$WarnOnly,
    [string]$Mode = ""
)

$ErrorActionPreference = "Stop"

. "$PSScriptRoot/common.ps1"

$Fail         = $false
$IssueList    = @()
$WarnList     = @()
$ReposChecked = 0

# Auto-detect workflow mode if not provided
$WorkflowMode = $Mode
if ([string]::IsNullOrEmpty($WorkflowMode)) {
    $featureModeScript = Join-Path $PSScriptRoot "get-feature-mode.ps1"
    if (Test-Path $featureModeScript) {
        try { $WorkflowMode = & $featureModeScript 2>$null } catch { $WorkflowMode = "full" }
    } else {
        $WorkflowMode = "full"
    }
}
if ([string]::IsNullOrEmpty($WorkflowMode)) { $WorkflowMode = "full" }

# Quickfix mode: all workspace readiness checks are advisory-only (WarnOnly=true)
# Lite mode: CRITICAL checks (Write-Issue) still block; MEDIUM/LOW (Write-Warn) are advisory
# Full mode: all checks enforced (default)
if ($WorkflowMode -eq "quickfix") { $WarnOnly = $true }
# Lite mode: do NOT set WarnOnly — Write-Issue (CRITICAL) still blocks.
# MEDIUM/LOW checks already use Write-Warn which is advisory by default.

function Write-Pass($msg) { if (-not $Json) { Write-Host "  ✅ $msg" -ForegroundColor Green } }
function Write-Warn($msg) {
    if (-not $Json) { Write-Host "  ⚠️  $msg" -ForegroundColor Yellow }
    $script:WarnList += $msg
}
function Write-Issue($msg) {
    if (-not $Json) { Write-Host "  ❌ $msg" -ForegroundColor Red }
    $script:IssueList += $msg
    if (-not $WarnOnly) { $script:Fail = $true }
}

# ── Step 1: Detect mode ───────────────────────────────────────────────────────
$GbmRoot = Get-GoBuildMeRoot

if ([string]::IsNullOrEmpty($GbmRoot)) {
    $msg = "GoBuildMe root not found — run 'gobuildme init' first"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"mode`":`"unknown`",`"issues`":[`"$msg`"],`"warnings`":[]}"
    } else {
        Write-Host "❌ $msg" -ForegroundColor Red
    }
    exit 1
}

$ManifestPath = Join-Path $GbmRoot ".gobuildme" "manifest.json"
if (-not (Test-Path $ManifestPath)) {
    $msg = "manifest.json not found at $ManifestPath — run 'gobuildme init' first"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"mode`":`"unknown`",`"issues`":[`"$msg`"],`"warnings`":[]}"
    } else {
        Write-Host "❌ $msg" -ForegroundColor Red
    }
    exit 1
}

$WorkspaceMode = Get-Mode

if ($WorkspaceMode -ne "workspace" -and $WorkspaceMode -ne "monorepo") {
    $effectiveMode = if ([string]::IsNullOrEmpty($WorkspaceMode)) { "single" } else { $WorkspaceMode }
    if ($Json) {
        Write-Output "{`"status`":`"PASS`",`"mode`":`"$effectiveMode`",`"issues`":[],`"warnings`":[`"workspace readiness check not applicable in $effectiveMode mode`"]}"
    } else {
        Write-Host "ℹ️  Workspace readiness check skipped — mode is '$effectiveMode' (only applies to workspace/monorepo)"
    }
    exit 0
}

if (-not $Json) { Write-Host "Checking workspace readiness (mode=$WorkspaceMode) ..." }

# ── Step 2: Verify repo mapping ────────────────────────────────────────────────
$WorkspaceRoot   = Get-WorkspaceRoot
$WorkspaceConfig = ""
foreach ($candidate in @(
    (Join-Path $WorkspaceRoot ".gobuildme" "workspace.yaml"),
    (Join-Path $WorkspaceRoot ".gobuildme" "workspace-manifest.json"),
    (Join-Path $WorkspaceRoot "workspace.yaml")
)) {
    if (Test-Path $candidate) {
        $WorkspaceConfig = $candidate
        break
    }
}

if (-not [string]::IsNullOrEmpty($WorkspaceConfig)) {
    Write-Pass "Workspace config found: $WorkspaceConfig"
} elseif ($WorkspaceMode -eq "workspace") {
    Write-Warn "No workspace.yaml found — repo mapping is implicit. Consider creating .gobuildme/workspace.yaml to declare repos explicitly."
} else {
    Write-Warn "No workspace.yaml found — module mapping is implicit for monorepo."
}

# ── Step 3: Check per-repo architecture docs ──────────────────────────────────
# Recursive repo scanning (up to depth 3, matching Python WorkspaceScanner._walk())
$CheckDirs = @($WorkspaceRoot)

function Find-ManagedRepos {
    param([string]$Root, [int]$CurrentDepth = 1, [int]$MaxDepth = 3)
    if ($CurrentDepth -gt $MaxDepth) { return }

    Get-ChildItem -Path $Root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        # Skip symlinks
        if ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) { return }
        # Skip hidden dirs
        if ($_.Name.StartsWith('.')) { return }

        if (Test-Path (Join-Path $_.FullName ".gobuildme")) {
            $resolved = $_.FullName
            $wsResolved = (Resolve-Path $WorkspaceRoot -ErrorAction SilentlyContinue).Path
            if ($resolved -ne $wsResolved) {
                $script:CheckDirs += $resolved
            }
        }
        # Recurse deeper
        Find-ManagedRepos -Root $_.FullName -CurrentDepth ($CurrentDepth + 1) -MaxDepth $MaxDepth
    }
}

Find-ManagedRepos -Root $WorkspaceRoot

$ReposWithoutArch = 0
foreach ($repoDir in $CheckDirs) {
    $ReposChecked++
    $repoName = Split-Path $repoDir -Leaf

    $archFound = $false
    foreach ($archPath in @(
        (Join-Path $repoDir ".gobuildme" "docs" "technical" "architecture"),
        (Join-Path $repoDir ".gobuildme" "docs" "architecture")
    )) {
        if (Test-Path $archPath) {
            $mdFiles = @(Get-ChildItem -Path $archPath -Filter "*.md" -File -ErrorAction SilentlyContinue)
            if ($mdFiles.Count -gt 0) {
                $archFound = $true
                break
            }
        }
    }

    if ($archFound) {
        Write-Pass "Architecture docs found: $repoName"
        # Advisory: check for grounding context or system analysis
        $groundingFound = $false
        foreach ($archPath in @(
            (Join-Path $repoDir ".gobuildme" "docs" "technical" "architecture"),
            (Join-Path $repoDir ".gobuildme" "docs" "architecture")
        )) {
            if ((Test-Path (Join-Path $archPath "grounding-context.md")) -or
                (Test-Path (Join-Path $archPath "system-analysis.md"))) {
                $groundingFound = $true
                break
            }
        }
        if (-not $groundingFound) {
            Write-Warn "Architecture docs present in $repoName but no grounding-context.md or system-analysis.md found — run /gbm.architecture for full baseline"
        }
    } else {
        $ReposWithoutArch++
        Write-Warn "No architecture docs in $repoName — run /gbm.architecture to document before starting cross-repo work"
    }
}

if ($ReposChecked -eq 0) {
    Write-Warn "No managed repos found under $WorkspaceRoot — workspace may not be initialized"
}

# ── Step 3b: Architecture freshness advisory ──────────────────────────────────
$FreshnessScript = Join-Path $PSScriptRoot "check-architecture-freshness.ps1"
if (Test-Path $FreshnessScript) {
    foreach ($repoDir in $CheckDirs) {
        if (-not (Test-Path $repoDir)) { continue }
        $repoName = Split-Path $repoDir -Leaf
        # Only check repos that have architecture docs
        $hasArch = $false
        foreach ($archPath in @(
            (Join-Path $repoDir ".gobuildme" "docs" "technical" "architecture"),
            (Join-Path $repoDir ".gobuildme" "docs" "architecture")
        )) {
            if (Test-Path $archPath) {
                $mdFiles = @(Get-ChildItem -Path $archPath -Filter "*.md" -File -ErrorAction SilentlyContinue)
                if ($mdFiles.Count -gt 0) { $hasArch = $true; break }
            }
        }
        if ($hasArch) {
            try {
                $origLoc = Get-Location
                Set-Location $repoDir
                $freshnessOut = & $FreshnessScript -Json 2>$null
                Set-Location $origLoc
                if ($LASTEXITCODE -eq 1) {
                    Write-Warn "Architecture docs in $repoName may be stale — consider running /gbm.architecture to refresh"
                } elseif ($freshnessOut -match '"status":"UNKNOWN"') {
                    Write-Warn "Architecture freshness unknown for $repoName — could not determine staleness"
                }
            } catch {
                # Freshness check failed — skip silently (older installs)
            }
        }
    }
}

# ── Step 4: Slice registry integrity ─────────────────────────────────────────
function Check-Registry($epicSlug) {
    $registry = Join-Path $WorkspaceRoot ".gobuildme" "specs" "epics" $epicSlug "slice-registry.yaml"

    if (-not (Test-Path $registry)) {
        Write-Issue "Slice registry missing for epic '$epicSlug': expected $registry"
        return
    }

    $content = Get-Content $registry -Raw

    # Count in_progress slices
    $inProgressMatches = [regex]::Matches($content, 'status:\s*in_progress')
    $inProgressCount   = $inProgressMatches.Count

    if ($inProgressCount -gt 1) {
        Write-Issue "Epic '$epicSlug': $inProgressCount slices marked 'in_progress' simultaneously — only one slice should be active at a time"
    } else {
        Write-Pass "Slice registry valid: $epicSlug ($inProgressCount slice(s) in progress)"
    }

    # Advisory: check that declared slices have directories
    # Canonical field is 'slice_name:', fallback to legacy 'name:'
    $sliceNameMatches = [regex]::Matches($content, 'slice_name:\s*[''"]?(\S+)[''"]?')
    $nameMatches = [regex]::Matches($content, '(?<!slice_)name:\s*[''"]?(\S+)[''"]?')
    $usedLegacyName = $false

    # Build slice name list: prefer slice_name: entries, fallback to name:
    $sliceNames = @()
    foreach ($m in $sliceNameMatches) {
        $val = $m.Groups[1].Value.Trim("'`"")
        if (-not [string]::IsNullOrWhiteSpace($val)) { $sliceNames += $val }
    }
    if ($sliceNames.Count -eq 0) {
        foreach ($m in $nameMatches) {
            $val = $m.Groups[1].Value.Trim("'`"")
            if (-not [string]::IsNullOrWhiteSpace($val)) {
                $sliceNames += $val
                $usedLegacyName = $true
            }
        }
    }
    if ($usedLegacyName) {
        Write-Warn "Slice registry for epic '$epicSlug' uses deprecated 'name:' field — migrate to 'slice_name:'"
    }

    foreach ($sliceName in $sliceNames) {
        if ([string]::IsNullOrWhiteSpace($sliceName)) { continue }

        $sliceFound = $false
        foreach ($searchRoot in $CheckDirs) {
            $slicePath = Join-Path $searchRoot ".gobuildme" "specs" "epics" $epicSlug $sliceName
            if (Test-Path $slicePath) {
                $sliceFound = $true
                break
            }
        }
        if (-not $sliceFound) {
            Write-Warn "Slice '$sliceName' in epic '$epicSlug' declared but no directory found — slice may not have started yet"
        }
    }
}

$EpicsDir = Join-Path $WorkspaceRoot ".gobuildme" "specs" "epics"
if (Test-Path $EpicsDir) {
    if (-not [string]::IsNullOrEmpty($Epic)) {
        Check-Registry $Epic
    } else {
        Get-ChildItem -Path $EpicsDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            Check-Registry $_.Name
        }
    }
} elseif (-not $Json) {
    Write-Host "  (no epics directory found — slice registry check skipped)"
}

# ── Step 5: Workspace root hygiene ───────────────────────────────────────────
# If workspace root is a git repo, check .gitignore uses allowlist pattern
$wsIsGitRepo = $false
try {
    $gitCheck = git -C $WorkspaceRoot rev-parse --is-inside-work-tree 2>$null
    if ($LASTEXITCODE -eq 0 -and $gitCheck -eq "true") { $wsIsGitRepo = $true }
} catch { }

if ($wsIsGitRepo) {
    $wsGitignore = Join-Path $WorkspaceRoot ".gitignore"
    if (Test-Path $wsGitignore) {
        $content = Get-Content $wsGitignore -ErrorAction SilentlyContinue
        $firstRule = ""
        foreach ($line in $content) {
            $stripped = $line.Trim()
            if ([string]::IsNullOrEmpty($stripped) -or $stripped.StartsWith('#')) { continue }
            $firstRule = $stripped
            break
        }
        if ($firstRule -eq "*") {
            Write-Pass "Workspace root .gitignore uses allowlist pattern"
        } else {
            Write-Warn "Workspace root .gitignore exists but does not use allowlist pattern — consider running 'gobuildme workspace meta-check --fix'"
        }
    } else {
        Write-Warn "Workspace root .gitignore missing — consider running 'gobuildme workspace meta-check --fix'"
    }

    # Constitution hash mismatch detection
    $wsConstitution = Join-Path $WorkspaceRoot ".gobuildme" "memory" "constitution.md"
    if (Test-Path $wsConstitution) {
        $wsConstHash = (Get-FileHash $wsConstitution -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
        foreach ($repoDir in $CheckDirs) {
            if ($repoDir -eq $WorkspaceRoot) { continue }
            if (-not (Test-Path $repoDir)) { continue }
            $repoConstitution = Join-Path $repoDir ".gobuildme" "memory" "constitution.md"
            if (Test-Path $repoConstitution) {
                $repoConstHash = (Get-FileHash $repoConstitution -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
                if ($wsConstHash -and $repoConstHash -and ($repoConstHash -ne $wsConstHash)) {
                    $repoName = Split-Path $repoDir -Leaf
                    Write-Warn "Per-repo constitution at $repoName differs from workspace root (hash mismatch). Workspace constitution takes precedence."
                }
            }
        }
    }
}

# ── Step 6: Summary ───────────────────────────────────────────────────────────
$IssueCount = $IssueList.Count
$WarnCount  = $WarnList.Count

$Status = if ($Fail) { "FAIL" } elseif ($WarnCount -gt 0) { "WARN" } else { "PASS" }

if ($Json) {
    $ToJson = { param($arr) if ($arr.Count -eq 0) { "[]" } else { "[" + (($arr | ForEach-Object { "`"" + ($_ -replace '"', '\"') + "`"" }) -join ",") + "]" } }
    $IssuesJson   = & $ToJson $IssueList
    $WarningsJson = & $ToJson $WarnList

    Write-Output "{`"status`":`"$Status`",`"mode`":`"$WorkspaceMode`",`"workflow_mode`":`"$WorkflowMode`",`"repos_checked`":$ReposChecked,`"issue_count`":$IssueCount,`"warn_count`":$WarnCount,`"issues`":$IssuesJson,`"warnings`":$WarningsJson}"
} else {
    Write-Host ""
    Write-Host "Workspace Readiness Summary:"
    Write-Host "  Mode          : $WorkspaceMode"
    Write-Host "  Repos checked : $ReposChecked"
    Write-Host "  Issues        : $IssueCount (blocking)"
    Write-Host "  Warnings      : $WarnCount (advisory)"
    Write-Host ""

    if ($Fail) {
        Write-Host "❌ Workspace not ready — fix issues above before running cross-repo specify/plan" -ForegroundColor Red
        Write-Host "   Hint: Ensure all repos have architecture docs (/gbm.architecture) and slice registries are consistent" -ForegroundColor Red
    } elseif ($WarnCount -gt 0) {
        Write-Host "⚠️  Workspace ready with advisories — address warnings for best results" -ForegroundColor Yellow
    } else {
        Write-Host "✅ Workspace ready — repo mapping explicit, architecture docs present, slice registries clean" -ForegroundColor Green
    }
}

exit ([int]$Fail)
