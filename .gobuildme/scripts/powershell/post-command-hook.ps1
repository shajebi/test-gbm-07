# ============================================================================
# post-command-hook.ps1 - Orchestrate post-command actions
# ============================================================================
#
# This script is called after GoBuildMe commands complete. It orchestrates
# all post-command actions with proper separation of concerns:
#   0. Command-completion validation for feature-scoped success claims
#   1. Telemetry tracking (if enabled)
#   2. Auto-upload to S3 (if enabled)
#   3. Skills registry / manifest refresh (non-blocking)
#   4. Progress checkpointing (mode-aware, non-blocking)
#   5. Architecture lifecycle stage status (non-blocking)
#   6. Session state write (non-blocking) — survives context compaction
#
# Usage:
#   post-command-hook.ps1 -Command <name> -Status <success|failure> [OPTIONS]
#
# Parameters:
#   -Command <name>      Command name (e.g., gbm.specify)
#   -Status <status>     Command status (success or failure)
#   -FeatureDir <path>   Path to feature spec directory
#   -CommandId <uuid>    Unique command execution ID
#   -StartTime <ms>      Command start time in milliseconds
#
# Environment Variables:
#   GBM_SKIP_TELEMETRY=true     Skip telemetry for this command
#   GBM_SKIP_AUTO_UPLOAD=true   Skip auto-upload for this command
#
# ============================================================================

param(
    [string]$Command = "",
    [string]$Status = "",
    [string]$FeatureDir = "",
    [string]$CommandId = "",
    [string]$StartTime = "",
    [string]$Results = "",
    [string]$Error = "",
    [switch]$Quiet
)

$ErrorActionPreference = "SilentlyContinue"

# Get script directory
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# ============================================================================
# HELPER FUNCTIONS
# ============================================================================

function Test-ArtifactGeneratingCommand {
    param([string]$CommandName)

    # Core SDD workflow commands + Lite workflow commands + Quickfix + Setup
    $artifactCommands = @(
        # Core SDD workflow
        "gbm.request", "gbm.specify", "gbm.clarify", "gbm.plan", "gbm.tasks",
        "gbm.architecture", "gbm.implement", "gbm.tests", "gbm.verify", "gbm.review",
        # Lite workflow
        "gbm.lite.request", "gbm.lite.plan", "gbm.lite.implement", "gbm.lite.push",
        # Quickfix
        "gbm.quickfix",
        # Setup
        "gbm.setup"
    )

    return $artifactCommands -contains $CommandName
}

function Test-RequiresFeatureDirForSuccess {
    param([string]$CommandName)

    switch ($CommandName) {
        "gbm.request" { return $true }
        "gbm.specify" { return $true }
        "gbm.clarify" { return $true }
        "gbm.plan" { return $true }
        "gbm.tasks" { return $true }
        "gbm.analyze" { return $true }
        "gbm.implement" { return $true }
        "gbm.tests" { return $true }
        "gbm.verify" { return $true }
        "gbm.review" { return $true }
        "gbm.push" { return $true }
        "gbm.lite.request" { return $true }
        "gbm.lite.plan" { return $true }
        "gbm.lite.implement" { return $true }
        "gbm.lite.push" { return $true }
        "gbm.quickfix" { return $true }
        "gbm.architecture" { return $true }
        "gbm.persona" { return $true }
        "gbm.iterate" { return $true }
        "gbm.docs" { return $true }
        "gbm.document" { return $true }
        "gbm.fact-check" { return $true }
        "gbm.preflight" { return $true }
        "gbm.ready-to-push" { return $true }
        "gbm.branch-status" { return $true }
        "gbm.upload-spec" { return $true }
        "gbm.checklist" { return $true }
        "gbm.design" { return $true }
        "gbm.pm.discover" { return $true }
        "gbm.pm.interview" { return $true }
        "gbm.pm.research" { return $true }
        "gbm.pm.stories" { return $true }
        "gbm.pm.align" { return $true }
        "gbm.pm.handoff" { return $true }
        "gbm.pm.prd" { return $true }
        "gbm.pm.validate-problem" { return $true }
        "gbm.qa.plan" { return $true }
        "gbm.qa.tasks" { return $true }
        "gbm.qa.implement" { return $true }
        "gbm.qa.review-tests" { return $true }
        "gbm.qa.generate-fixtures" { return $true }
        "gbm.qa.scaffold-tests" { return $true }
        "gbm.validate-architecture" { return $true }
        "gbm.validate-conventions" { return $true }
        "gbm.validate-constitution" { return $true }
        "gbm.constitution" { return $true }
        "gbm.ci-setup" { return $true }
        "gbm.ci-matrix" { return $true }
        "gbm.security-setup" { return $true }
        default { return $false }
    }
}

function Get-LatePhaseCheckerRelativePath {
    param([string]$CommandName)

    switch ($CommandName) {
        "gbm.tests" { return "validation/tests-checker.json" }
        "gbm.verify" { return "validation/tests-checker.json" }
        "gbm.review" { return "validation/review-checker.json" }
        "gbm.push" { return "validation/push-checker.json" }
        default { return "" }
    }
}

function Test-ShouldArchiveLatePhaseRun {
    param(
        [string]$CommandName,
        [string]$FeatureDir
    )

    $checkerRelativePath = Get-LatePhaseCheckerRelativePath $CommandName
    if (-not $checkerRelativePath -or -not $FeatureDir) {
        return $false
    }
    $checkerPath = Join-Path $FeatureDir $checkerRelativePath
    return Test-Path $checkerPath -PathType Leaf
}

function Get-AutoUploadConfig {
    param([string]$StartPath = "")

    # Delegate root resolution to Find-GoBuildMeRoot, which already handles the
    # GOBUILDME_TARGET_ROOT override and the parent-walk. Falls back to CWD-relative
    # path when no root is found (same semantics as the bash counterpart).
    $GbmRoot = Find-GoBuildMeRoot -StartPath $StartPath
    $ConfigFile = if ($GbmRoot) { Join-Path $GbmRoot ".gobuildme/config.yaml" } else { ".gobuildme/config.yaml" }
    $ManifestFile = if ($GbmRoot) { Join-Path $GbmRoot ".gobuildme/manifest.json" } else { ".gobuildme/manifest.json" }

    $result = @{
        Enabled = $false
        Bucket = "tools-ai-agents-spec-driven-development-gfm"
    }

    if (Test-Path $ConfigFile) {
        try {
            $content = Get-Content $ConfigFile -Raw -Encoding UTF8
            if ($content -match '(?ms)^upload_spec:\s*(?:\r?\n\s+[^\r\n]*)*?\r?\n\s+auto_upload\s*:\s*["'']?([^"''\s]+)["'']?\s*$') {
                $result.Enabled = $Matches[1].ToLower().Trim() -eq "true"
            }
            if ($content -match '(?ms)^upload_spec:\s*(?:\r?\n\s+[^\r\n]*)*?\r?\n\s+s3_bucket\s*:\s*["'']?([^"''\r\n]+)["'']?\s*$') {
                $bucket = $Matches[1].Trim()
                if ($bucket) {
                    $result.Bucket = $bucket
                }
            }
            return $result
        } catch {
            # Fall through to legacy manifest fallback.
        }
    }

    if (Test-Path $ManifestFile) {
        try {
            $Manifest = Get-Content $ManifestFile -Raw | ConvertFrom-Json
            if ($Manifest.PSObject.Properties.Name -contains "upload_spec") {
                $result.Enabled = $Manifest.upload_spec.auto_upload -eq $true
                if ($Manifest.upload_spec.s3_bucket) {
                    $result.Bucket = $Manifest.upload_spec.s3_bucket
                }
            }
        } catch {
            # Error reading legacy manifest - keep defaults
        }
    }

    return $result
}

function Start-AutoUpload {
    param(
        [string]$FeatureDir,
        [string]$Bucket
    )
    
    $UploadScript = Join-Path $ScriptDir "upload-spec.ps1"
    
    if (Test-Path $UploadScript) {
        # Run upload asynchronously as a background job
        $env:GBM_S3_BUCKET = $Bucket
        Start-Job -ScriptBlock {
            param($Script, $Dir)
            & $Script $Dir -Quiet
        } -ArgumentList $UploadScript, $FeatureDir | Out-Null
    }
}

function Find-GoBuildMeRoot {
    param([string]$StartPath = "")

    if ($env:GOBUILDME_TARGET_ROOT) {
        $targetRootGbm = Join-Path $env:GOBUILDME_TARGET_ROOT ".gobuildme"
        if (Test-Path $targetRootGbm -PathType Container) {
            return $env:GOBUILDME_TARGET_ROOT
        }
    }

    $dir = if ($StartPath) {
        if (Test-Path $StartPath -PathType Leaf) { Split-Path $StartPath -Parent } else { $StartPath }
    } else {
        (Get-Location).Path
    }
    while ($dir) {
        $candidate = Join-Path $dir ".gobuildme"
        if (Test-Path $candidate -PathType Container) {
            return $dir
        }
        $parent = Split-Path $dir -Parent
        if (-not $parent -or $parent -eq $dir) {
            break
        }
        $dir = $parent
    }
    return $null
}

function Get-ProgressStorageMode {
    param([string]$GbmRoot)
    if (-not $GbmRoot) { return "ref" }
    $configPath = Join-Path $GbmRoot ".gobuildme/config.yaml"
    if (Test-Path $configPath -PathType Leaf) {
        try {
            $content = Get-Content $configPath -Raw -Encoding UTF8
            if ($content -match '(?ms)^harness:\s*(?:\r?\n\s+[^\r\n]*)*?\r?\n\s+progress_storage\s*:\s*["'']?([A-Za-z_]+)["'']?\s*$') {
                $configValue = $Matches[1].ToLower().Trim()
                if ($configValue -in @("ref", "delivery_branch")) {
                    return $configValue
                }
            }
        } catch {}
    }
    $manifestPath = Join-Path $GbmRoot ".gobuildme/manifest.json"
    if (-not (Test-Path $manifestPath -PathType Leaf)) {
        return "ref"
    }
    try {
        $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
        $value = "$($manifest.harness.progress_storage)".ToLower().Trim()
        if ($value -in @("ref", "delivery_branch")) {
            return $value
        }
    } catch {}
    return "ref"
}

function Get-FeatureSlugFromDir {
    param([string]$PathValue)
    if (-not $PathValue) { return $null }
    $normalized = $PathValue.TrimEnd("\", "/")
    if (-not $normalized) { return $null }
    $parts = $normalized -split '[\\/]'
    if ($parts.Count -lt 1) { return $null }
    $epicsIndex = [Array]::IndexOf($parts, "epics")
    if ($epicsIndex -ge 0 -and ($epicsIndex + 2) -lt $parts.Count) {
        $epic = $parts[$epicsIndex + 1]
        $slice = $parts[$epicsIndex + 2]
        if ($epic -and $slice) {
            return "$epic--$slice"
        }
    }
    return ($parts[-1])
}

function Resolve-WorkflowMode {
    param([string]$FeaturePath)
    $modeScript = Join-Path $ScriptDir "get-feature-mode.ps1"
    if ($FeaturePath -and (Test-Path $modeScript -PathType Leaf)) {
        try {
            $detected = (& $modeScript -FeatureDir $FeaturePath 2>$null)
            if ($detected -in @("lite", "full", "quickfix")) {
                return $detected
            }
        } catch {}
    }
    return "full"
}

function Test-ShouldCheckpointForMode {
    param(
        [string]$WorkflowMode,
        [string]$CommandName
    )
    switch ($WorkflowMode) {
        "quickfix" { return $false }
        "lite" {
            return $CommandName -in @("gbm.lite.implement", "gbm.lite.push")
        }
        default {
            return $CommandName -in @(
                "gbm.request",
                "gbm.specify",
                "gbm.plan",
                "gbm.tasks",
                "gbm.analyze",
                "gbm.implement",
                "gbm.tests",
                "gbm.verify",
                "gbm.review",
                "gbm.push",
                "gbm.iterate"
            )
        }
    }
}

function Test-ShouldRefreshManifest {
    param([string]$CommandName)
    if (-not $CommandName) {
        return $false
    }
    switch -Wildcard ($CommandName) {
        "gbm.request" { return $true }
        "gbm.specify" { return $true }
        "gbm.plan" { return $true }
        "gbm.tasks" { return $true }
        "gbm.analyze" { return $true }
        "gbm.implement" { return $true }
        "gbm.tests" { return $true }
        "gbm.verify" { return $true }
        "gbm.review" { return $true }
        "gbm.push" { return $true }
        "gbm.architecture" { return $true }
        "gbm.quickfix" { return $true }
        "gbm.persona*" { return $true }
        "gbm.qa.*" { return $true }
        "gbm.pm.*" { return $true }
        "gbm.lessons" { return $true }
        "gbm.lessons.*" { return $true }
        "gbm.lite.*" { return $true }
        "gbm.iterate" { return $true }
        "gbm.resume" { return $true }
        "gbm.constitution" { return $true }
        "gbm.document" { return $true }
        "gbm.docs" { return $true }
        "gbm.design" { return $true }
        "gbm.security-setup" { return $true }
        "gbm.ci-setup" { return $true }
        "gbm.ci-matrix" { return $true }
        default { return $false }
    }
}

function Invoke-ManifestRefresh {
    if ($env:GBM_SKIP_MANIFEST_REFRESH -eq "true") {
        return
    }
    if (-not (Test-ShouldRefreshManifest -CommandName $Command)) {
        return
    }

    if (-not (Get-PythonCommand)) {
        return
    }

    try {
        $refreshScript = @"
from gobuildme_cli.harness.skills import refresh_all
from gobuildme_cli.core.roots import get_gobuildme_root
root = get_gobuildme_root()
if root:
    refresh_all(str(root))
"@
        Invoke-GoBuildMePython -c $refreshScript 2>$null | Out-Null
    } catch {
        # Suppress refresh failures (non-blocking hook behavior).
    }
}

function Test-CompatiblePythonCandidate {
    param([string]$PythonPath)

    if (-not $PythonPath) { return $false }
    & $PythonPath -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" *>$null
    return ($LASTEXITCODE -eq 0)
}

function Get-PythonCommand {
    $startPath = if ($FeatureDir) { $FeatureDir } else { $PWD.Path }
    $gbmRoot = Find-GoBuildMeRoot -StartPath $startPath

    $repoSrc = (Resolve-Path (Join-Path $ScriptDir "..\..\src") -ErrorAction SilentlyContinue | Select-Object -First 1).Path
    $previousPythonPath = $env:PYTHONPATH
    $candidates = @()
    if ($env:GBM_PYTHON_CMD) { $candidates += $env:GBM_PYTHON_CMD }
    if ($env:PYTHON_CMD) { $candidates += $env:PYTHON_CMD }
    $candidates += @("python3.11", "python3", "python")

    foreach ($candidate in $candidates) {
        if (-not $candidate) { continue }
        $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
        if (-not $cmd) { continue }

        try {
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

    $pythonCommand = Get-PythonCommand
    if (-not $pythonCommand) {
        $global:LASTEXITCODE = 1
        return
    }

    $repoSrc = (Resolve-Path (Join-Path $ScriptDir "..\..\src") -ErrorAction SilentlyContinue | Select-Object -First 1).Path
    $previousPythonPath = $env:PYTHONPATH
    try {
        if ($repoSrc) {
            if ($previousPythonPath) {
                $env:PYTHONPATH = "$repoSrc$([IO.Path]::PathSeparator)$previousPythonPath"
            } else {
                $env:PYTHONPATH = $repoSrc
            }
        }
        & $pythonCommand @Arguments
    } finally {
        if ($null -eq $previousPythonPath) {
            Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
        } else {
            $env:PYTHONPATH = $previousPythonPath
        }
    }
}

function Refresh-ResumeStateForFeatureDir {
    param([string]$FeatureDir)

    if (-not $FeatureDir -or -not (Test-Path $FeatureDir -PathType Container)) {
        return
    }

    if (-not (Get-PythonCommand)) {
        return
    }

    $refreshScript = @"
import sys
from pathlib import Path

from gobuildme_cli.harness.resume_state import _command_rank, _detect_workflow_mode, generate_resume_state, write_resume_state


def _feature_slug_and_dir(path: Path) -> tuple[str, Path] | None:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0], path
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}", path
        return None
    return None


feature_dir = Path(sys.argv[1]).resolve()
resolved = _feature_slug_and_dir(feature_dir)
if resolved is None:
    raise SystemExit(0)

feature_slug, feature_dir = resolved
workflow_mode = _detect_workflow_mode(feature_dir, feature_slug, fallback="full")
state = generate_resume_state(feature_dir=feature_dir, feature_slug=feature_slug, workflow_mode=workflow_mode)
write_resume_state(state, feature_dir / "verification")
"@

    try {
        Invoke-GoBuildMePython -c $refreshScript $FeatureDir *>$null
    } catch {
        # Suppress resume-state refresh failures (non-blocking hook behavior).
    }
}

function Capture-GovernanceSnapshotForFeatureDir {
    param(
        [string]$FeatureDir,
        [string]$CommandName
    )

    if (-not $FeatureDir -or -not (Test-Path $FeatureDir -PathType Container)) {
        return
    }

    if (-not (Get-PythonCommand)) {
        return
    }

    $snapshotScript = @"
import json
import sys
from pathlib import Path

from gobuildme_cli.core.config_schema import normalize_workflow_enforcement
from gobuildme_cli.core.project_config import manifest_with_project_config
from gobuildme_cli.harness.autonomy_controller import capture_governance_snapshot, load_governance_snapshot


def _feature_slug_and_dir(path: Path) -> tuple[str, Path] | None:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0], path
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}", path
        return None
    return None


feature_dir = Path(sys.argv[1]).resolve()
command_name = str(sys.argv[2] or "").strip().lstrip("/")
resolved = _feature_slug_and_dir(feature_dir)
if resolved is None:
    raise SystemExit(0)
feature_slug, feature_dir = resolved
project_root = feature_dir
while project_root.name != ".gobuildme":
    project_root = project_root.parent
project_root = project_root.parent

if load_governance_snapshot(project_root, feature_slug) is not None:
    raise SystemExit(0)

manifest_path = project_root / ".gobuildme" / "manifest.json"
try:
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest = manifest_with_project_config(project_root, manifest)
except Exception:
    manifest = {}

source = "post_command_fallback"

capture_governance_snapshot(
    project_root=project_root,
    scope_key=feature_slug,
    feature=feature_slug,
    workflow_enforcement=normalize_workflow_enforcement(manifest.get("workflow_enforcement", {})),
    source=source,
)
"@

    try {
        Invoke-GoBuildMePython -c $snapshotScript $FeatureDir $CommandName *>$null
        if ($LASTEXITCODE -ne 0) {
            [Console]::Error.WriteLine("WARN: GoBuildMe governance snapshot capture failed for $CommandName")
        }
    } catch {
        [Console]::Error.WriteLine("WARN: GoBuildMe governance snapshot capture failed for $CommandName")
    }
}

function Update-ActiveCommandStateForProjectRoot {
    param(
        [string]$ProjectRoot,
        [string]$CommandName,
        [string]$CommandStatus,
        [string]$FeatureDir
    )

    if (-not $ProjectRoot -or -not (Test-Path $ProjectRoot -PathType Container) -or -not $CommandName) {
        return ""
    }

    if (-not (Get-PythonCommand)) {
        return ""
    }

    $stateScript = @"
import sys
import json
from pathlib import Path

from gobuildme_cli.core.config_schema import normalize_harness_config
from gobuildme_cli.harness.autonomy_controller import arm_active_command_continuation, clear_active_command_state
from gobuildme_cli.harness.resume_state import _command_rank, _detect_workflow_mode, generate_resume_state, write_resume_state

project_root = Path(sys.argv[1]).resolve()
command_name = str(sys.argv[2] or "").strip().lstrip("/")
command_status = str(sys.argv[3] or "").strip().lower()
feature_dir_arg = str(sys.argv[4] or "").strip()


def _feature_slug_from_dir(path: Path) -> str:
    parts = path.parts
    for idx in range(len(parts) - 1):
        if parts[idx] != ".gobuildme" or idx + 1 >= len(parts) or parts[idx + 1] != "specs":
            continue
        tail = parts[idx + 2 :]
        if len(tail) == 1 and tail[0] not in {"epics", "system", "archive"}:
            return tail[0]
        if len(tail) == 3 and tail[0] == "epics":
            return f"{tail[1]}--{tail[2]}"
        return ""
    return ""


def _clear() -> None:
    clear_active_command_state(project_root, expected_command_name=command_name)
    print("cleared")


def _resume_next_command(payload: dict) -> str:
    continuation = payload.get("continuation", {}) if isinstance(payload.get("continuation", {}), dict) else {}
    return str(
        continuation.get("mandatory_next_command")
        or payload.get("recommended_next_command")
        or ""
    ).strip()


def _successor_command(completed_command: str, mode: str) -> str:
    normalized = completed_command if completed_command.startswith("/") else f"/{completed_command}"
    orders = {
        "full": [
            "/gbm.request",
            "/gbm.specify",
            "/gbm.clarify",
            "/gbm.plan",
            "/gbm.tasks",
            "/gbm.analyze",
            "/gbm.implement",
            "/gbm.verify",
            "/gbm.review",
            "/gbm.push",
        ],
        "lite": ["/gbm.lite.request", "/gbm.lite.plan", "/gbm.lite.implement", "/gbm.lite.push"],
        "quickfix": ["/gbm.quickfix"],
    }
    order = orders.get(mode, orders["full"])
    try:
        return order[order.index(normalized) + 1]
    except (ValueError, IndexError):
        return ""


try:
    manifest = json.loads((project_root / ".gobuildme" / "manifest.json").read_text(encoding="utf-8"))
    from gobuildme_cli.core.project_config import manifest_with_project_config

    manifest = manifest_with_project_config(project_root, manifest)
except Exception:
    manifest = {}

harness = normalize_harness_config(manifest.get("harness", {}), agent=manifest.get("agent", ""))
if harness.execution_mode != "autonomous" or command_status != "success" or not feature_dir_arg:
    _clear()
    raise SystemExit(0)

feature_dir = Path(feature_dir_arg).resolve()
if not feature_dir.is_dir():
    _clear()
    raise SystemExit(0)

feature_slug = _feature_slug_from_dir(feature_dir)
workflow_mode = _detect_workflow_mode(feature_dir, feature_slug, fallback="full")
previous_resume = {}
try:
    previous_resume = json.loads((feature_dir / "verification" / "resume-state.json").read_text(encoding="utf-8"))
except Exception:
    previous_resume = {}
resume_state = generate_resume_state(feature_dir=feature_dir, feature_slug=feature_slug, workflow_mode=workflow_mode)
if resume_state is None:
    _clear()
    raise SystemExit(0)

next_command = str(
    resume_state.continuation.mandatory_next_command
    or resume_state.recommended_next_command
    or ""
).strip()
completed_rank = _command_rank(command_name, workflow_mode)
next_rank = _command_rank(next_command, workflow_mode)
if completed_rank and next_rank and next_rank <= completed_rank:
    previous_next = _resume_next_command(previous_resume)
    previous_rank = _command_rank(previous_next, workflow_mode)
    fallback_next = previous_next if previous_rank > completed_rank else _successor_command(command_name, workflow_mode)
    fallback_rank = _command_rank(fallback_next, workflow_mode)
    if fallback_rank > completed_rank:
        next_command = fallback_next
        resume_state.recommended_next_command = fallback_next
        resume_state.continuation.mandatory_next_command = fallback_next
write_resume_state(resume_state, feature_dir / "verification")
if not next_command.startswith("/gbm."):
    _clear()
    raise SystemExit(0)

feature_slug = str(resume_state.feature or feature_slug).strip()
next_state = arm_active_command_continuation(
    project_root,
    completed_command_name=command_name,
    next_command_name=next_command,
    feature=feature_slug,
)
if next_state is None:
    _clear()
    raise SystemExit(0)

print(f"armed:{next_state.command_name}")
"@

    try {
        return (Invoke-GoBuildMePython -c $stateScript $ProjectRoot $CommandName $CommandStatus $FeatureDir 2>$null | Out-String).Trim()
    } catch {
        return ""
    }
}

function Clear-ActiveCommandEnvExports {
    $envFile = $env:CLAUDE_ENV_FILE
    if (-not $envFile) {
        return
    }

    @(
        "export GOBUILDME_ACTIVE_ROOT=''"
    ) | Add-Content -Path $envFile
}

function Set-ActiveCommandEnvExports {
    param([string]$ProjectRoot)

    $envFile = $env:CLAUDE_ENV_FILE
    if (-not $envFile -or -not $ProjectRoot) {
        return
    }

    @(
        "export GOBUILDME_ACTIVE_ROOT='$ProjectRoot'"
    ) | Add-Content -Path $envFile
}

function Refresh-ReadinessStateForPath {
    param(
        [string]$CommandName,
        [string]$CommandStatus,
        [string]$TargetPath
    )

    if (-not $CommandName -or -not $TargetPath -or -not (Test-Path $TargetPath -PathType Container)) {
        return
    }

    if (-not (Get-PythonCommand)) {
        return
    }

    $refreshScriptPath = Join-Path $ScriptDir "..\refresh-readiness-state.py"
    if (-not (Test-Path $refreshScriptPath -PathType Leaf)) {
        return
    }

    try {
        Invoke-GoBuildMePython $refreshScriptPath --command $CommandName --status $CommandStatus --feature-dir $TargetPath --json *>$null
    } catch {
        # Suppress readiness refresh failures (non-blocking hook behavior).
    }
}

function Resolve-RequestTargetingForFeatureDir {
    param([string]$FeatureDir)

    if (-not $FeatureDir -or -not (Test-Path $FeatureDir -PathType Container)) {
        return $null
    }

    if (-not (Get-PythonCommand)) {
        return $null
    }

    $resolveScript = @"
import json
import sys
from pathlib import Path

from gobuildme_cli.core.request_targeting import auto_resolve_request_targeting

payload = auto_resolve_request_targeting(feature_dir=Path(sys.argv[1]))
print(json.dumps(payload, sort_keys=True))
"@

    try {
        $output = Invoke-GoBuildMePython -c $resolveScript $FeatureDir 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) {
            throw ($output.Trim())
        }
        return $output.Trim()
    } catch {
        return $null
    }
}

function Remove-StaleScopeTempFiles {
    param([string]$StartPath = "")

    $gbmRoot = Find-GoBuildMeRoot -StartPath $StartPath
    if (-not $gbmRoot) {
        return
    }

    $specsRoot = Join-Path $gbmRoot ".gobuildme/specs"
    if (-not (Test-Path $specsRoot -PathType Container)) {
        return
    }

    Get-ChildItem -Path $specsRoot -Recurse -File -Filter "scope.json.tmp.*" -ErrorAction SilentlyContinue | ForEach-Object {
        $suffix = ""
        $isLiveWriter = $false
        if ($_.Name -match '\.tmp\.(\d+)$') {
            $suffix = $Matches[1]
            try {
                $null = Get-Process -Id ([int]$suffix) -ErrorAction Stop
                $isLiveWriter = $true
            } catch {
                $isLiveWriter = $false
            }
        }

        if (-not $isLiveWriter) {
            Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-ArchitectureStageForCommand {
    param([string]$CommandName)
    switch ($CommandName) {
        "gbm.specify" { return "specify" }
        "gbm.plan" { return "plan" }
        "gbm.tasks" { return "tasks" }
        "gbm.implement" { return "implement" }
        "gbm.analyze" { return "review" }
        "gbm.review" { return "review" }
        default { return "" }
    }
}

function Invoke-ArchitectureGateEvent {
    param(
        [string]$WorkflowMode,
        [string]$Stage,
        [string]$ValidationStatus,
        [string]$FreshnessStatus,
        [string]$CommandId = ""
    )

    # Compute overall mirroring bash logic
    $overall = "pass"
    if ($ValidationStatus -eq "fail" -or $FreshnessStatus -eq "fail") {
        $overall = if ($WorkflowMode -eq "full") { "fail" } else { "warn" }
    } elseif ($ValidationStatus -eq "warn" -or $FreshnessStatus -eq "warn") {
        $overall = "warn"
    }

    $eventData = @{
        stage         = $Stage
        validation    = $ValidationStatus
        freshness     = $FreshnessStatus
        overall       = $overall
        workflow_mode = $WorkflowMode
    } | ConvertTo-Json -Compress

    $telemetryScript = Join-Path $ScriptDir "get-telemetry-context.ps1"
    if (Test-Path $telemetryScript) {
        $args = @("-TrackEvent", "-EventType", "arch_gate", "-EventData", $eventData, "-Quiet")
        if ($CommandId) { $args += @("-CommandId", $CommandId) }
        try {
            & $telemetryScript @args 2>$null | Out-Null
        } catch {
            # fire-and-forget: suppress errors
        }
    }
}

# ============================================================================
# MAIN EXECUTION
# ============================================================================

$hookFailure = $false
$hookFailureReason = ""

if ($Status -eq "success" -and $Command -and (Test-RequiresFeatureDirForSuccess $Command) -and -not $FeatureDir) {
    $Status = "failure"
    $hookFailure = $true
    $hookFailureReason = "Feature-scoped success command missing -FeatureDir"
    if (-not $Error) {
        $Error = "feature-scoped success command missing -FeatureDir"
    }
}

# 0. COMMAND COMPLETION VALIDATION (blocking for success claims)
# ----------------------------------------------------------------------------
$completionTargetDir = $FeatureDir
if (-not $completionTargetDir -and $Command -eq "gbm.setup") {
    $completionTargetDir = Find-GoBuildMeRoot -StartPath $PWD.Path
}

if (
    $Status -eq "success" -and
    $Command -eq "gbm.request" -and
    $FeatureDir -and
    (Test-Path $FeatureDir -PathType Container)
) {
    try {
        $requestTargetingOutput = Resolve-RequestTargetingForFeatureDir -FeatureDir $FeatureDir
    } catch {
        $Status = "failure"
        $hookFailure = $true
        $hookFailureReason = "Request targeting resolution failed"
        if (-not $Error) {
            $Error = "request targeting resolution failed"
        }
    }
}

if (
    $Status -eq "success" -and
    $Command -and
    $completionTargetDir -and
    (Test-Path $completionTargetDir -PathType Container)
) {
    $pythonCommand = Get-PythonCommand
    $validatorScript = Join-Path $ScriptDir "..\validate-command-completion.py"
    if ($pythonCommand -and (Test-Path $validatorScript -PathType Leaf)) {
        try {
            & $pythonCommand $validatorScript --feature-dir $completionTargetDir --command $Command --json *>$null
            if ($LASTEXITCODE -ne 0) {
                throw "completion-validation-failed"
            }
            if ($FeatureDir -and (Test-Path $FeatureDir -PathType Container)) {
                Capture-GovernanceSnapshotForFeatureDir -FeatureDir $FeatureDir -CommandName $Command
            }
        } catch {
            $Status = "failure"
            $hookFailure = $true
            $hookFailureReason = "Command completion validation failed"
            if (-not $Error) {
                $Error = "command completion validation failed"
            }
        }
    }
}

# 0.25. PHASE SNAPSHOT ARCHIVE
# ----------------------------------------------------------------------------
if (
    $Status -eq "success" -and
    $Command -and
    $FeatureDir -and
    (Test-Path $FeatureDir -PathType Container)
) {
    $pythonCommand = Get-PythonCommand
    $snapshotScript = Join-Path $ScriptDir "..\archive-phase-snapshot.py"
    if ($pythonCommand -and (Test-Path $snapshotScript -PathType Leaf)) {
        try {
            & $pythonCommand $snapshotScript --feature-dir $FeatureDir --command $Command --json *>$null
            if ($LASTEXITCODE -ne 0) {
                throw "phase-snapshot-archive-failed"
            }
        } catch {
            $Status = "failure"
            $hookFailure = $true
            $hookFailureReason = "Phase snapshot archival failed"
            if (-not $Error) {
                $Error = "phase snapshot archival failed"
            }
        }
    }
}

# 0.5. LATE-PHASE RUN HISTORY
# ----------------------------------------------------------------------------
if (
    $Command -and
    $FeatureDir -and
    (Test-Path $FeatureDir -PathType Container) -and
    (Test-ShouldArchiveLatePhaseRun -CommandName $Command -FeatureDir $FeatureDir)
) {
    $pythonCommand = Get-PythonCommand
    $archiveScript = Join-Path $ScriptDir "..\archive-phase-history.py"
    if ($pythonCommand -and (Test-Path $archiveScript -PathType Leaf)) {
        try {
            & $pythonCommand $archiveScript --feature-dir $FeatureDir --command $Command --command-id $CommandId --json *>$null
            if ($LASTEXITCODE -ne 0) {
                throw "late-phase-history-archive-failed"
            }
        } catch {
            if ($Status -eq "success") {
                $Status = "failure"
                $hookFailure = $true
                $hookFailureReason = "Late-phase run history archival failed"
                if (-not $Error) {
                    $Error = "late-phase run history archival failed"
                }
            }
        }
    }
}

# 0.75. READINESS SUMMARY + STAGE CHECKERS (non-blocking)
# ----------------------------------------------------------------------------
if ($Command) {
    $readinessTargetDir = $FeatureDir
    if (-not $readinessTargetDir -and $Command -eq "gbm.setup") {
        $readinessTargetDir = if ($gbmRoot) { $gbmRoot } else { $PWD.Path }
    }
    if ($readinessTargetDir -and (Test-Path $readinessTargetDir -PathType Container)) {
        Refresh-ReadinessStateForPath -CommandName $Command -CommandStatus $Status -TargetPath $readinessTargetDir
    }
}

# 0.8. STALE TEMP CLEANUP (non-blocking)
# ----------------------------------------------------------------------------
$staleTempPruneRoot = if ($FeatureDir) { $FeatureDir } elseif ($gbmRoot) { $gbmRoot } else { $PWD.Path }
Remove-StaleScopeTempFiles -StartPath $staleTempPruneRoot

# 1. TELEMETRY HOOK
# ----------------------------------------------------------------------------
if ($env:GBM_SKIP_TELEMETRY -ne "true") {
    $TelemetryScript = Join-Path $ScriptDir "get-telemetry-context.ps1"
    if (Test-Path $TelemetryScript) {
        try {
            if ($CommandId -eq "unknown") {
                $CommandId = ""
            }
            # Note: get-telemetry-context.ps1 expects specific parameter names:
            #   -CommandName (not -Command)
            #   -CommandStartTime (not -StartTime)
            #   -ErrorMessage (not -Error)
            $telemetryArgs = @()
            $telemetryArgs += "-TrackComplete"
            if ($Command) { $telemetryArgs += "-CommandName"; $telemetryArgs += $Command }
            if ($Status) { $telemetryArgs += "-Status"; $telemetryArgs += $Status }
            if ($CommandId) { $telemetryArgs += "-CommandId"; $telemetryArgs += $CommandId }
            if ($StartTime) { $telemetryArgs += "-CommandStartTime"; $telemetryArgs += $StartTime }
            if ($Results) { $telemetryArgs += "-Results"; $telemetryArgs += $Results }
            if ($Error) { $telemetryArgs += "-ErrorMessage"; $telemetryArgs += $Error }
            if ($Quiet) { $telemetryArgs += "-Quiet" }

            & $TelemetryScript @telemetryArgs 2>$null | Out-Null
        } catch {
            # Suppress telemetry errors
        }
    }
}

# 2. AUTO-UPLOAD HOOK
# ----------------------------------------------------------------------------
if ($env:GBM_SKIP_AUTO_UPLOAD -ne "true" -and $Status -eq "success") {
    $config = Get-AutoUploadConfig -StartPath $FeatureDir
    $autoUploadEnabled = $config.Enabled
    $uploadBucket = $config.Bucket
    
    # Override with environment variable if set
    if ($env:GBM_AUTO_UPLOAD) {
        $autoUploadEnabled = $env:GBM_AUTO_UPLOAD.ToLower() -eq "true"
    }
    
    if ($autoUploadEnabled) {
        if (Test-ArtifactGeneratingCommand -CommandName $Command) {
            if ($FeatureDir -and (Test-Path $FeatureDir -PathType Container)) {
                Start-AutoUpload -FeatureDir $FeatureDir -Bucket $uploadBucket
            }
        }
    }
}

# 3. MANIFEST REFRESH (non-recursive, non-blocking)
# ----------------------------------------------------------------------------
Invoke-ManifestRefresh

# 4. PROGRESS REF CHECKPOINT (mode-aware, non-blocking)
# ----------------------------------------------------------------------------
if (
    $Status -eq "success" -and
    $env:GBM_SKIP_PROGRESS_CHECKPOINT -ne "true" -and
    $FeatureDir -and
    (Test-Path $FeatureDir -PathType Container)
) {
    try {
        $featureSlug = Get-FeatureSlugFromDir -PathValue $FeatureDir
        $gbmRoot = Find-GoBuildMeRoot -StartPath $FeatureDir
        if ($featureSlug -and $gbmRoot) {
            $progressStorage = Get-ProgressStorageMode -GbmRoot $gbmRoot
            $workflowMode = Resolve-WorkflowMode -FeaturePath $FeatureDir
            if ($progressStorage -eq "ref" -and (Test-ShouldCheckpointForMode -WorkflowMode $workflowMode -CommandName $Command)) {
                $harnessScript = Join-Path $ScriptDir "gbm-harness.ps1"
                if (Test-Path $harnessScript -PathType Leaf) {
                    $checkpointArgs = @("progress", "checkpoint", $featureSlug, "--command-name", $Command)
                    if ($CommandId) {
                        $checkpointArgs += @("--session-id", $CommandId)
                    }
                    & $harnessScript @checkpointArgs 2>$null | Out-Null
                } else {
                    if (-not $Quiet) {
                        Write-Host "WARN: Progress checkpoint skipped: harness wrapper not found at $harnessScript"
                    }
                }
            }
        }
    } catch {
        # Suppress checkpointing failures (non-blocking hook behavior).
    }
}

# 5. ARCHITECTURE LIFECYCLE STAGE STATUS (non-blocking)
# ----------------------------------------------------------------------------
if (
    $Status -eq "success" -and
    $env:GBM_SKIP_ARCH_STAGE_HOOK -ne "true" -and
    $FeatureDir -and
    (Test-Path $FeatureDir -PathType Container)
) {
    try {
        $stage = Get-ArchitectureStageForCommand -CommandName $Command
        if ($stage) {
            $workflowMode = Resolve-WorkflowMode -FeaturePath $FeatureDir
            $validationStatus = "skipped"
            $freshnessStatus = "skipped"

            $validateScript = Join-Path $ScriptDir "validate-architecture.ps1"
            if (Test-Path $validateScript) {
                try {
                    & $validateScript *>$null
                    if ($LASTEXITCODE -eq 0) { $validationStatus = "pass" } else { $validationStatus = "fail" }
                } catch {
                    $validationStatus = "fail"
                }
            }

            $freshnessScript = Join-Path $ScriptDir "check-architecture-freshness.ps1"
            if (Test-Path $freshnessScript) {
                try {
                    & $freshnessScript *>$null
                    if ($LASTEXITCODE -eq 0) { $freshnessStatus = "pass" } else { $freshnessStatus = "fail" }
                } catch {
                    $freshnessStatus = "fail"
                }
            }

            $effectiveCommandId = if ($CommandId -ne "") { $CommandId } else { $env:GBM_COMMAND_ID ?? "" }
            Invoke-ArchitectureGateEvent -WorkflowMode $workflowMode -Stage $stage -ValidationStatus $validationStatus -FreshnessStatus $freshnessStatus -CommandId $effectiveCommandId
        }
    } catch {
        # Suppress architecture stage status failures (non-blocking hook behavior).
    }
}

# 6. SESSION STATE (non-blocking) — preserves workflow continuity across context compaction
# ----------------------------------------------------------------------------
if (
    $Command -and
    $env:GBM_SKIP_SESSION_STATE -ne "true"
) {
    try {
        $startPath = if ($FeatureDir) { $FeatureDir } else { $PWD.Path }
        $gbmRootSS = Find-GoBuildMeRoot -StartPath $startPath
        if ($gbmRootSS) {
            $sessionStateFile = Join-Path $gbmRootSS ".gobuildme\session-state.md"

            $featureSlugSS = ""
            $workflowModeSS = "unknown"
            $resumeStateLoaded = $false
            $workflowSummaryLoaded = $false
            $phaseOutcome = ""
            $continuationReason = ""
            $continuationItems = ""
            $nextCommand = ""
            $currentStage = ""
            if ($FeatureDir -and (Test-Path $FeatureDir -PathType Container)) {
                Refresh-ReadinessStateForPath -CommandName $Command -CommandStatus $Status -TargetPath $FeatureDir
                Refresh-ResumeStateForFeatureDir -FeatureDir $FeatureDir
                $featureSlugSS = Get-FeatureSlugFromDir -PathValue $FeatureDir
                $workflowModeSS = Resolve-WorkflowMode -FeaturePath $FeatureDir
                $finalStatusWrapper = Join-Path $ScriptDir "gbm-harness.ps1"
                $workflowReadinessPath = Join-Path $FeatureDir "validation/workflow-readiness.json"
                $resumeStatePath = Join-Path $FeatureDir "verification/resume-state.json"
                if (Test-Path $finalStatusWrapper -PathType Leaf) {
                    try {
                        $finalStatus = & $finalStatusWrapper final-status --feature-dir $FeatureDir --json 2>$null | Out-String | ConvertFrom-Json -ErrorAction Stop
                        $workflowSummaryLoaded = $true
                        $resumeStateLoaded = $true
                        if ($finalStatus.feature) {
                            $featureSlugSS = "$($finalStatus.feature)"
                        }
                        if ($finalStatus.workflow_mode) {
                            $workflowModeSS = "$($finalStatus.workflow_mode)"
                        }
                        if ($finalStatus.recommended_next_command) {
                            $nextCommand = "$($finalStatus.recommended_next_command)"
                        }
                        if ($finalStatus.current_stage) {
                            $currentStage = "$($finalStatus.current_stage)".Trim()
                        }
                        if ($finalStatus.workflow_status) {
                            $phaseOutcome = "$($finalStatus.workflow_status)".Trim()
                        } elseif ($finalStatus.phase_outcome) {
                            $phaseOutcome = "$($finalStatus.phase_outcome)".Trim()
                        }
                        if ($finalStatus.continuation_reason) {
                            $continuationReason = "$($finalStatus.continuation_reason)".Trim()
                        }
                        $items = @()
                        if ($finalStatus.continuation_items) {
                            foreach ($item in @($finalStatus.continuation_items)) {
                                if ("$item".Trim()) { $items += "$item".Trim() }
                            }
                        } elseif ($finalStatus.warnings) {
                            foreach ($item in @($finalStatus.warnings)) {
                                if ($item -is [System.Collections.IDictionary] -and $item["message"]) {
                                    $items += "$($item["message"])".Trim()
                                } elseif ("$item".Trim()) {
                                    $items += "$item".Trim()
                                }
                            }
                        }
                        if (-not $continuationReason -and $finalStatus.blocking_reasons) {
                            $firstReason = @($finalStatus.blocking_reasons | Select-Object -First 1)
                            if ($firstReason.Count -gt 0) {
                                if ($firstReason[0] -is [System.Collections.IDictionary] -and $firstReason[0]["message"]) {
                                    $continuationReason = "$($firstReason[0]["message"])".Trim()
                                } elseif ("$($firstReason[0])".Trim()) {
                                    $continuationReason = "$($firstReason[0])".Trim()
                                }
                            }
                        }
                        if ($items.Count -gt 0) {
                            $continuationItems = ($items -join "; ")
                        }
                    } catch {
                        $workflowSummaryLoaded = $false
                        $resumeStateLoaded = $false
                    }
                }
                if (-not $workflowSummaryLoaded -and (Test-Path $workflowReadinessPath -PathType Leaf)) {
                    try {
                        $workflowReadiness = Get-Content $workflowReadinessPath -Raw -ErrorAction Stop | ConvertFrom-Json
                        $workflowSummaryLoaded = $true
                        $resumeStateLoaded = $true
                        if ($workflowReadiness.recommended_next_command) {
                            $nextCommand = "$($workflowReadiness.recommended_next_command)"
                        }
                        if ($workflowReadiness.current_stage) {
                            $currentStage = "$($workflowReadiness.current_stage)".Trim()
                        }
                        if ($workflowReadiness.workflow_status) {
                            $phaseOutcome = "$($workflowReadiness.workflow_status)".Trim()
                        }
                        $items = @()
                        if ($workflowReadiness.blocking_reasons) {
                            $firstReason = @($workflowReadiness.blocking_reasons | Select-Object -First 1)
                            if ($firstReason.Count -gt 0) {
                                if ($firstReason[0] -is [System.Collections.IDictionary] -and $firstReason[0]["message"]) {
                                    $continuationReason = "$($firstReason[0]["message"])".Trim()
                                } elseif ("$($firstReason[0])".Trim()) {
                                    $continuationReason = "$($firstReason[0])".Trim()
                                }
                            }
                        }
                        if ($workflowReadiness.warnings) {
                            foreach ($item in @($workflowReadiness.warnings)) {
                                if ($item -is [System.Collections.IDictionary] -and $item["message"]) {
                                    $items += "$($item["message"])".Trim()
                                } elseif ("$item".Trim()) {
                                    $items += "$item".Trim()
                                }
                            }
                        }
                        if ($items.Count -gt 0) {
                            $continuationItems = ($items -join "; ")
                        }
                    } catch {
                        $workflowSummaryLoaded = $false
                        $resumeStateLoaded = $false
                    }
                }
                if (-not $workflowSummaryLoaded -and (Test-Path $resumeStatePath -PathType Leaf)) {
                    try {
                        $resumeState = Get-Content $resumeStatePath -Raw -ErrorAction Stop | ConvertFrom-Json
                        $resumeStateLoaded = $true
                        if ($resumeState.continuation.mandatory_next_command) {
                            $nextCommand = "$($resumeState.continuation.mandatory_next_command)"
                        } elseif ($resumeState.recommended_next_command) {
                            $nextCommand = "$($resumeState.recommended_next_command)"
                        }
                        if ($resumeState.continuation.incomplete_reason) {
                            $continuationReason = "$($resumeState.continuation.incomplete_reason)"
                        }
                        if ($resumeState.phase_outcome) {
                            $phaseOutcome = "$($resumeState.phase_outcome)".Trim()
                        }
                        if ($resumeState.current_stage) {
                            $currentStage = "$($resumeState.current_stage)".Trim()
                        }
                        $items = @()
                        if ($resumeState.continuation.remaining_required_items) {
                            foreach ($item in @($resumeState.continuation.remaining_required_items)) {
                                if ("$item".Trim()) { $items += "$item".Trim() }
                            }
                        }
                        if ($items.Count -gt 0) {
                            $continuationItems = ($items -join "; ")
                        }
                    } catch {
                        $resumeStateLoaded = $false
                    }
                }
            }
            if (-not $featureSlugSS) {
                try { $featureSlugSS = git -C $gbmRootSS rev-parse --abbrev-ref HEAD 2>$null } catch {}
            }

            if (-not $resumeStateLoaded) {
                $nextCommand = switch ($Command) {
                    "gbm.request"       { "/gbm.specify" }
                    "gbm.specify"       { "/gbm.clarify or /gbm.plan" }
                    "gbm.clarify"       { "/gbm.plan" }
                    "gbm.plan"          { "/gbm.tasks" }
                    "gbm.tasks"         { "/gbm.analyze or /gbm.implement" }
                    "gbm.analyze"       { "/gbm.implement" }
                    "gbm.implement"     { "/gbm.verify" }
                    "gbm.tests"         { "/gbm.review" }
                    "gbm.verify"        { "/gbm.review" }
                    "gbm.review"        { "/gbm.push" }
                    "gbm.lite.request"  { "/gbm.lite.plan" }
                    "gbm.lite.plan"     { "/gbm.lite.implement" }
                    "gbm.lite.implement"{ "/gbm.lite.push" }
                    "gbm.quickfix"      { "" }
                    "gbm.architecture"  { "/gbm.request (if new feature) or resume current command" }
                    default             { "(check tasks.md)" }
                }
            }

            $timestampSS = (Get-Date).ToUniversalTime().ToString("yyyy-MM-dd HH:mm:ss") + " UTC"
            $featureDirRel = if ($FeatureDir) { $FeatureDir.Replace("$gbmRootSS\", "").Replace("$gbmRootSS/", "") } else { "" }
            $displayStatus = if ($phaseOutcome) { $phaseOutcome } else { $Status }

            $lines = @(
                "<!-- GoBuildMe Session State — auto-generated by post-command-hook; do not edit manually -->"
                "<!-- Injected after context compaction to preserve workflow continuity -->"
                ""
                "## GoBuildMe Workflow State"
                ""
                "**Last command**: ``$Command`` ($displayStatus)"
            )
            if ($featureSlugSS) { $lines += "**Feature**: ``$featureSlugSS``" }
            if ($featureDirRel) { $lines += "**Feature directory**: ``$featureDirRel``" }
            $lines += "**Workflow mode**: $workflowModeSS"
            if ($currentStage) { $lines += "**Current stage**: ``$currentStage``" }
            $lines += "**Updated**: $timestampSS"
            $lines += ""
            $lines += "### Next expected command"
            if ($nextCommand) {
                $lines += $nextCommand
            } else {
                $lines += "None — deterministic continuation is currently clear."
            }
            if ($continuationReason -or $continuationItems) {
                $lines += ""
                $lines += "### Continuation summary"
                if ($continuationReason) { $lines += "- Reason: $continuationReason" }
                if ($continuationItems) { $lines += "- Remaining: $continuationItems" }
            }
            $lines += ""
            $lines += "### Freshness contract"
            $lines += "- Constitution: reload only if ``.gobuildme/policies/constitution.md`` was modified since last load"
            $lines += "- Architecture: reload only if ``.gobuildme/docs/technical/architecture/`` was modified since last load"
            $lines += "- Feature artifacts: ``request.md``, ``spec.md``, ``plan.md``, ``tasks.md`` — reload only when advancing to a new command step"
            $lines += "- DO NOT do a full 'Clean Context + Reload' between commands — preserve working context"

            [System.IO.File]::WriteAllLines($sessionStateFile, $lines, [System.Text.UTF8Encoding]::new($false))
        }
    } catch {
        # Suppress session state failures (non-blocking hook behavior).
    }
}

$activeStateRoot = ""
if ($GBM_ROOT_SS) {
    $activeStateRoot = $GBM_ROOT_SS
} elseif ($FeatureDir) {
    $activeStateRoot = Find-GbmRoot -StartPath $FeatureDir
} else {
    $activeStateRoot = Find-GbmRoot -StartPath $PWD
}
if ($activeStateRoot -and $Command) {
    $activeStateResult = Update-ActiveCommandStateForProjectRoot -ProjectRoot $activeStateRoot -CommandName $Command -CommandStatus $Status -FeatureDir $FeatureDir
    if ($activeStateResult -and $activeStateResult.StartsWith("armed:")) {
        Set-ActiveCommandEnvExports -ProjectRoot $activeStateRoot
    } else {
        Clear-ActiveCommandEnvExports
    }
} else {
    Clear-ActiveCommandEnvExports
}

if ($hookFailure) {
    Write-Error $hookFailureReason
    exit 1
}

exit 0
