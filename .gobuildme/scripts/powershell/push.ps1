#!/usr/bin/env pwsh
# Purpose : Automate the `/push` step for PowerShell workflows.
# Why     : Ensures Windows developers run the same preflight gating before creating PRs.
# How     : Validates git state, pushes the branch, crafts a PR body, and calls `gh pr create`.

param(
  [string]$Base = 'main',
  [switch]$Draft,
  [string]$Labels = '',
  [string]$Reviewers = '',
  [string]$TeamReviewers = '',
  [string]$Title = '',
  [string]$BodyFile = '',
  [switch]$NoVerify,
  [switch]$Lite,
  [Alias('NoCommit')]
  [switch]$Preview
)
$ErrorActionPreference = 'Stop'

# Load shared helpers for repo/feature resolution.
. "$PSScriptRoot/common.ps1"
$repoRoot = Get-RepoRoot
Set-Location $repoRoot
$paths = Get-FeaturePathsEnv

function Get-ProgressStorageMode {
  param([string]$RepoRootPath)
  $configPath = Join-Path $RepoRootPath ".gobuildme/config.yaml"
  $configValue = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "harness" -Key "progress_storage"
  if ($configValue -in @("ref", "delivery_branch")) { return $configValue }
  $manifestPath = Join-Path $RepoRootPath ".gobuildme/manifest.json"
  if (-not (Test-Path $manifestPath)) { return "ref" }
  try {
    $manifest = Get-Content $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $value = "$($manifest.harness.progress_storage)".ToLower().Trim()
    if ($value -in @("ref", "delivery_branch")) { return $value }
  } catch {}
  return "ref"
}

function Resolve-WorkflowMode {
  param([string]$FeatureDir)
  $modeScript = Join-Path $repoRoot ".gobuildme/scripts/powershell/get-feature-mode.ps1"
  if ($FeatureDir -and (Test-Path $modeScript)) {
    try {
      $detected = & $modeScript -FeatureDir $FeatureDir 2>$null
      if ($detected -in @("full", "lite", "quickfix")) { return $detected }
    } catch {}
  }
  return "full"
}

if ($Preview) { Write-Host "▶ Push preview mode — gates will run but no commit or push will occur." -ForegroundColor Cyan }

if (-not (git rev-parse --is-inside-work-tree 2>$null)) { throw 'Not inside a git repository.' }
$branch = Get-CurrentBranch
if (-not (Test-FeatureBranch -Branch $branch -HasGit $true)) { throw "Current branch '$branch' is not a feature branch." }
$dirty = git status --porcelain
if ($dirty) { throw 'Working tree is not clean. Commit or stash changes.' }
if (-not (git remote get-url origin 2>$null)) { throw "Remote 'origin' not configured." }
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw "GitHub CLI 'gh' is required: https://cli.github.com/" }
if (-not (gh auth status 2>$null)) { throw "'gh' is not authenticated. Run: gh auth login" }

$workflowMode = if ($Lite) { "lite" } else { Resolve-WorkflowMode -FeatureDir $paths.FEATURE_DIR }

if (-not $NoVerify) {
  if ($Lite) {
    $litePreflight = Join-Path $repoRoot '.gobuildme/scripts/powershell/ready-to-push-lite.ps1'
    $litePreflightBash = Join-Path $repoRoot '.gobuildme/scripts/bash/ready-to-push-lite.sh'
    $fullPreflight = Join-Path $repoRoot '.gobuildme/scripts/bash/ready-to-push.sh'

    if ($workflowMode -eq "quickfix") {
      if (Test-Path $litePreflight) {
        Write-Host "Running quickfix preflight: $litePreflight"
        & $litePreflight
        if ($LASTEXITCODE -ne 0) { throw 'Quickfix preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } elseif (Test-Path $litePreflightBash) {
        Write-Host "Running quickfix preflight: $litePreflightBash"
        bash $litePreflightBash
        if ($LASTEXITCODE -ne 0) { throw 'Quickfix preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } elseif (Test-Path $fullPreflight) {
        Write-Warning "ready-to-push-lite not found; falling back to full preflight."
        bash $fullPreflight
        if ($LASTEXITCODE -ne 0) { throw 'Preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } else {
        Write-Warning "No preflight script found; skipping."
      }
      Write-Host "ℹ️  Quickfix mode: comprehensive review remains optional" -ForegroundColor Cyan
    } else {
      if (Test-Path $litePreflight) {
        Write-Host "Running lite preflight: $litePreflight"
        & $litePreflight
        if ($LASTEXITCODE -ne 0) { throw 'Lite preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } elseif (Test-Path $litePreflightBash) {
        Write-Host "Running lite preflight: $litePreflightBash"
        bash $litePreflightBash
        if ($LASTEXITCODE -ne 0) { throw 'Lite preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } elseif (Test-Path $fullPreflight) {
        Write-Warning "ready-to-push-lite not found; falling back to full preflight."
        bash $fullPreflight
        if ($LASTEXITCODE -ne 0) { throw 'Preflight checks failed. Fix issues or pass -NoVerify to override.' }
      } else {
        Write-Warning "No preflight script found; skipping."
      }

      $reviewGate = Join-Path $repoRoot '.gobuildme/scripts/bash/comprehensive-review.sh'
      if (Test-Path $reviewGate) {
        Write-Host "Running review gate: $reviewGate"
        bash $reviewGate | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'Review gate failed. Resolve blocking issues reported by /review before pushing.' }
      } else {
        Write-Warning "Review gate script not found; skipping."
      }
    }
  } else {
    # Full mode: run full preflight + comprehensive review
    $preflight = Join-Path $repoRoot '.gobuildme/scripts/bash/ready-to-push.sh'
    if (Test-Path $preflight) {
      Write-Host "Running preflight: $preflight"
      bash $preflight
      if ($LASTEXITCODE -ne 0) { throw 'Preflight checks failed. Fix issues or pass -NoVerify to override.' }
    } else {
      Write-Warning "Preflight script not found; skipping."
    }

    $reviewGate = Join-Path $repoRoot '.gobuildme/scripts/bash/comprehensive-review.sh'
    if (Test-Path $reviewGate) {
      Write-Host "Running review gate: $reviewGate"
      bash $reviewGate | Out-Null
      if ($LASTEXITCODE -ne 0) { throw 'Review gate failed. Resolve blocking issues reported by /review before pushing.' }
    } else {
      Write-Warning "Review gate script not found; skipping."
    }
  }
}

# Preview mode: print summary and exit without committing or pushing.
# IMPORTANT: must check BEFORE harness finalize-delivery (which creates commits).
if ($Preview) {
  Write-Host ""
  Write-Host "════════════════════════════════════════════════════════" -ForegroundColor Cyan
  Write-Host "  Push Preview — All Gates Passed" -ForegroundColor Cyan
  Write-Host "════════════════════════════════════════════════════════" -ForegroundColor Cyan
  Write-Host "  Branch       : $branch"
  Write-Host "  Base         : $Base"
  Write-Host "  Workflow     : $workflowMode"
  Write-Host "  Preflight    : $(if (-not $NoVerify) { 'ran' } else { 'skipped (-NoVerify)' })"
  Write-Host ""
  Write-Host "  Pending commits that would be pushed:"
  try {
    git rev-parse --abbrev-ref --symbolic-full-name '@{u}' | Out-Null
    git log '@{u}..HEAD' --oneline --no-color
  } catch {
    Write-Host "  (no upstream tracking branch — branch would be pushed for the first time)"
  }
  Write-Host ""
  Write-Host "  No commit or push performed. Remove -Preview to proceed."
  Write-Host "════════════════════════════════════════════════════════" -ForegroundColor Cyan
  exit 0
}

# Ensure harness finalization commit exists for full mode before push.
if ($workflowMode -eq "full") {
  Write-Host "Validating harness finalization state..."
  $harnessWrapper = Join-Path $repoRoot ".gobuildme/scripts/powershell/gbm-harness.ps1"
  if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    & gobuildme harness finalize-delivery $branch --auto-commit --json | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not finalize harness delivery state for '$branch'." }
  } elseif (Test-Path $harnessWrapper) {
    & $harnessWrapper finalize-delivery $branch --auto-commit --json | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Could not finalize harness delivery state for '$branch'." }
  } else {
    Write-Warning "Harness CLI unavailable; cannot auto-finalize harness state."
  }
}

try {
  git rev-parse --abbrev-ref --symbolic-full-name '@{u}' | Out-Null
  git push | Out-Null
} catch {
  Write-Host "Pushing branch '$branch' to origin..."
  git push -u origin $branch | Out-Null
}

# Default retention policy: delete progress refs on push when using ref storage.
$progressStorage = Get-ProgressStorageMode -RepoRootPath $repoRoot
if ($workflowMode -eq "full" -and $progressStorage -eq "ref") {
  $harnessWrapper = Join-Path $repoRoot ".gobuildme/scripts/powershell/gbm-harness.ps1"
  if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    & gobuildme harness progress-prune $branch --delete --json | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to prune progress ref for '$branch' after push." }
  } elseif (Test-Path $harnessWrapper) {
    & $harnessWrapper progress prune $branch --delete --json | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to prune progress ref for '$branch' after push." }
  }
}

# Refresh manifest/skills index post-push (non-blocking).
$harnessWrapper = Join-Path $repoRoot ".gobuildme/scripts/powershell/gbm-harness.ps1"
if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
  & gobuildme harness refresh-manifest --json | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to refresh harness manifest post-push." }
} elseif (Test-Path $harnessWrapper) {
  & $harnessWrapper refresh-manifest --json | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to refresh harness manifest post-push." }
}

if (-not $BodyFile) {
  # Generate a default PR body summarizing key artifacts.
  $request = $paths.REQUEST_FILE
  $spec = $paths.FEATURE_SPEC
  $plan = $paths.IMPL_PLAN
  $tmp = New-TemporaryFile
  "## Summary" | Out-File -FilePath $tmp -Encoding utf8
  if ($request -and (Test-Path $request)) {
    Get-Content $request -TotalCount 40 | ForEach-Object { "> $_" } | Out-File -Append -FilePath $tmp -Encoding utf8
  } elseif ($spec -and (Test-Path $spec)) {
    Get-Content $spec -TotalCount 40 | ForEach-Object { "> $_" } | Out-File -Append -FilePath $tmp -Encoding utf8
  } else {
    "> No ask/spec found; summarize the change here." | Out-File -Append -FilePath $tmp -Encoding utf8
  }
  "`n## Plan Highlights" | Out-File -Append -FilePath $tmp -Encoding utf8
  if ($plan -and (Test-Path $plan)) {
    # Light extract of Technical Context block
    $lines = Get-Content $plan
    $start = ($lines | Select-String '^## Technical Context' | Select-Object -First 1).LineNumber
    if ($start) {
      $rest = $lines[$start-1..($lines.Length-1)]
      foreach ($l in $rest) { if ($l -match '^## ' -and $l -ne '## Technical Context') { break } else { $l | Out-File -Append -FilePath $tmp -Encoding utf8 } }
    }
  }
  "`n## Files`n- request: $request`n- spec: $spec`n- plan: $plan" | Out-File -Append -FilePath $tmp -Encoding utf8
  "`n## Checks`n- Preflight: $([bool](-not $NoVerify) -as [string])" | Out-File -Append -FilePath $tmp -Encoding utf8
  $BodyFile = $tmp
}

if (-not $Title) { $Title = "$branch → $Base" }

$args = @('pr','create','--base', $Base,'--head',$branch,'--title',$Title,'--body-file',$BodyFile)
if ($Draft) { $args += '--draft' }
if ($Labels) { $Labels.Split(',') | Where-Object { $_ } | ForEach-Object { $args += @('--label', $_) } }
if ($Reviewers) { $Reviewers.Split(',') | Where-Object { $_ } | ForEach-Object { $args += @('--reviewer', $_) } }
if ($TeamReviewers) { $TeamReviewers.Split(',') | Where-Object { $_ } | ForEach-Object { $args += @('--team-reviewer', $_) } }

Write-Host "Creating PR: gh $($args -join ' ')"
& gh @args 2>&1 | Tee-Object -Variable prCreateOutput
if ($LASTEXITCODE -ne 0) { throw "Failed to create PR." }
$prText = ($prCreateOutput | ForEach-Object { "$_" }) -join "`n"
$prUrlMatch = [regex]::Matches($prText, 'https://[^\s]+/pull/[0-9]+') | Select-Object -Last 1
$prUrl = if ($prUrlMatch) { $prUrlMatch.Value } else { "" }
$postPushCiStatus = "not_applicable"
$postPushPrReviewStatus = "not_applicable"
$postPushSecurityReviewStatus = "not_applicable"
$postPushComprehensiveReviewStatus = "not_applicable"

if ($prUrl) {
  try {
    $checks = gh pr checks $prUrl --json name,state,conclusion,detailsUrl 2>$null | ConvertFrom-Json
    $checksList = @($checks)
    if ($checksList.Count -eq 0) {
      $postPushCiStatus = "not_applicable"
    } elseif ($checksList | Where-Object { "$($_.conclusion)$($_.state)".ToLower() -match "failure|failed|cancelled|timed_out|action_required" }) {
      $postPushCiStatus = "failed"
    } elseif (($checksList | Where-Object { "$($_.conclusion)$($_.state)".ToLower() -notmatch "success|passed|neutral|skipped" }).Count -eq 0) {
      $postPushCiStatus = "passed"
    } else {
      $postPushCiStatus = "external_blocker"
    }
  } catch {
    $postPushCiStatus = "external_blocker"
  }

  try {
    $view = gh pr view $prUrl --json reviewDecision 2>$null | ConvertFrom-Json
    $reviewDecision = "$($view.reviewDecision)".ToUpper().Trim()
    if ($reviewDecision -eq "CHANGES_REQUESTED") {
      $postPushPrReviewStatus = "failed"
    } elseif ($reviewDecision -eq "APPROVED" -or -not $reviewDecision) {
      $postPushPrReviewStatus = "passed"
    } else {
      $postPushPrReviewStatus = "external_blocker"
    }
  } catch {
    $postPushPrReviewStatus = "external_blocker"
  }
}

if ($paths.FEATURE_DIR) {
  $gbmCliWrapper = Join-Path $repoRoot ".gobuildme/scripts/powershell/gbm-cli.ps1"
  if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
    & gobuildme push run --feature-dir $paths.FEATURE_DIR --pr-url $prUrl `
      --post-push-ci-status $postPushCiStatus `
      --post-push-pr-review-status $postPushPrReviewStatus `
      --post-push-security-review-status $postPushSecurityReviewStatus `
      --post-push-comprehensive-review-status $postPushComprehensiveReviewStatus `
      --json | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to refresh push-checker post-push status." }
  } elseif (Test-Path $gbmCliWrapper) {
    & $gbmCliWrapper push run --feature-dir $paths.FEATURE_DIR --pr-url $prUrl `
      --post-push-ci-status $postPushCiStatus `
      --post-push-pr-review-status $postPushPrReviewStatus `
      --post-push-security-review-status $postPushSecurityReviewStatus `
      --post-push-comprehensive-review-status $postPushComprehensiveReviewStatus `
      --json | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Warning "Failed to refresh push-checker post-push status." }
  }
}

if ($postPushCiStatus -eq "failed") {
  throw "Post-push CI checks are failing for $prUrl. Inspect logs, fix, verify/review, push again."
}
if ($postPushPrReviewStatus -eq "failed") {
  throw "Post-push PR review is blocking for $prUrl. Address requested changes, verify/review, push again."
}

Write-Host "`nNext Steps:" -ForegroundColor Cyan
Write-Host "- Post-push CI status: $postPushCiStatus"
Write-Host "- Post-push PR review status: $postPushPrReviewStatus"
Write-Host "- Optionally run /gbm.preflight for an automated summary."
