#!/usr/bin/env pwsh
# Purpose : PreCompact hook — inject GoBuildMe session state into Claude Code context after compaction.
# Why     : Context compaction resets the window. Injecting session-state.md restores workflow position
#           so the agent knows where it is in the SDD pipeline without a full reload.
# How     : Reads .gobuildme/session-state.md from the nearest GBM root and writes to stdout.
#           Claude Code includes stdout in the compacted context.
#
# Usage (registered in .claude/settings.json):
#   { "type": "command", "command": "pwsh -NonInteractive -File .gobuildme/scripts/powershell/gbm-precompact-hook.ps1" }
#
# Environment Variables:
#   GOBUILDME_TARGET_ROOT   Override nearest .gobuildme/ location

$ErrorActionPreference = 'SilentlyContinue'
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Find-GoBuildMeRoot {
    $override = $env:GOBUILDME_TARGET_ROOT
    if ($override -and (Test-Path (Join-Path $override ".gobuildme") -PathType Container)) {
        return $override
    }
    $dir = $PWD.Path
    while ($dir -and $dir -ne [System.IO.Path]::GetPathRoot($dir)) {
        if (Test-Path (Join-Path $dir ".gobuildme") -PathType Container) {
            return $dir
        }
        $dir = Split-Path $dir -Parent
    }
    return $null
}

function Test-CompatiblePythonCandidate {
    param([string]$PythonPath)

    if (-not $PythonPath) { return $false }
    & $PythonPath -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 11) else 1)" *>$null
    return ($LASTEXITCODE -eq 0)
}

function Get-PythonCommand {
    $gbmRoot = Find-GoBuildMeRoot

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

function Refresh-SessionStateFromRuntime {
    param([string]$GbmRoot)

    if (-not $GbmRoot -or -not (Test-Path (Join-Path $GbmRoot ".gobuildme") -PathType Container)) {
        return
    }

    if (-not (Get-PythonCommand)) {
        return
    }

    $refreshScript = @"
import sys
from pathlib import Path

from gobuildme_cli.harness.action_policy import _detect_feature_context, refresh_resume_state_for_feature
from gobuildme_cli.harness.autonomy_controller import derive_autonomy_decision, render_session_state_markdown

gbm_root = Path(sys.argv[1]).resolve()
cwd = Path(sys.argv[2]).resolve()
session_state_file = gbm_root / ".gobuildme" / "session-state.md"
context = _detect_feature_context(gbm_root, cwd)
if not context.has_feature or context.feature_dir is None:
    raise SystemExit(0)

state = refresh_resume_state_for_feature(context.feature_dir, context.feature_slug, context.workflow_mode)
try:
    feature_dir_rel = str(context.feature_dir.relative_to(gbm_root))
except ValueError:
    feature_dir_rel = str(context.feature_dir)
decision = derive_autonomy_decision(
    feature=context.feature_slug,
    project_root=gbm_root,
    feature_dir=context.feature_dir,
    scope_key=context.feature_slug,
    execution_mode=context.execution_mode,
    state=state,
    for_compaction=True,
)
session_state_file.write_text(
    render_session_state_markdown(
        feature=context.feature_slug,
        feature_dir_relative=feature_dir_rel,
        workflow_mode=context.workflow_mode,
        execution_mode=context.execution_mode,
        last_command=state.last_completed_command.lstrip("/") if state.last_completed_command else "unknown",
        current_stage=state.current_stage,
        phase_outcome=state.phase_outcome or "current",
        decision=decision,
        state=state,
        generated_by="precompact hook",
    ),
    encoding="utf-8",
)
"@

    try {
        Invoke-GoBuildMePython -c $refreshScript $GbmRoot $PWD.Path *>$null
    } catch {
        # Suppress refresh failures (silent precompact behavior).
    }
}

function Test-ActiveGbmSession {
    param([string]$GbmRoot)

    if (-not $GbmRoot -or -not (Test-Path (Join-Path $GbmRoot ".gobuildme") -PathType Container)) {
        return $false
    }

    if (-not (Get-PythonCommand)) {
        return $false
    }

    $probeScript = @"
import sys
from pathlib import Path

from gobuildme_cli.harness.autonomy_controller import load_active_command_state

project_root = Path(sys.argv[1]).resolve()
state = load_active_command_state(project_root)
if state is not None and str(state.command_name or "").strip().startswith("gbm."):
    print("active")
"@

    try {
        $result = (Invoke-GoBuildMePython -c $probeScript $GbmRoot 2>$null | Out-String).Trim()
        return ($result -eq "active")
    } catch {
        return $false
    }
}

$gbmRoot = Find-GoBuildMeRoot
if (-not $gbmRoot) {
    # No GoBuildMe project found; output nothing (silent pass)
    exit 0
}

if (-not (Test-ActiveGbmSession -GbmRoot $gbmRoot)) {
    exit 0
}

$sessionState = Join-Path $gbmRoot ".gobuildme\session-state.md"
Refresh-SessionStateFromRuntime -GbmRoot $gbmRoot
if (-not (Test-Path $sessionState -PathType Leaf)) {
    # No session state yet (first command not run); output nothing
    exit 0
}

# Print the session state to stdout — Claude Code will inject this text
# into the context summary after compaction
Get-Content $sessionState | Write-Output
