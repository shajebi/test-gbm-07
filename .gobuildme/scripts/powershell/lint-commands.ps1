# Purpose : Workflow contract linter for GoBuildMe command templates.
# Why     : Prevents shipping malformed or structurally incomplete command files
#           that would silently break the agent's workflow surface.
# How     : Scans templates/commands/*.md (or a specified path) and enforces:
#           - Valid YAML frontmatter with required `description` field
#           - Presence of "Output Style Requirements" section
#           - No orphaned TODO/FIXME/PLACEHOLDER markers
#           - Required MANDATORY/BLOCKING/CRITICAL guardrail keywords for
#             gates that involve commits, pushes, or task-completion checks
#           - Reasonable file-size bounds (warn if >2000 lines)
# Exit    : 0 = no blocking violations; 1 = one or more violations found.
#
# Usage:
#   .\lint-commands.ps1 [-TemplatesDir <path>] [-File <path>] [-Json] [-WarnOnly]

param(
    [string]$TemplatesDir = "",
    [string]$File         = "",
    [switch]$Json,
    [switch]$WarnOnly
)

$ErrorActionPreference = "Stop"

$TotalFiles      = 0
$TotalViolations = 0
$TotalWarnings   = 0
$FileResults     = @()
$GlobalFail      = $false

# ── Auto-detect templates/commands directory ─────────────────────────────────
if ([string]::IsNullOrEmpty($TemplatesDir) -and [string]::IsNullOrEmpty($File)) {
    foreach ($candidate in @(
        ".gobuildme\templates\commands",
        "templates\commands"
    )) {
        if (Test-Path $candidate) {
            $TemplatesDir = $candidate
            break
        }
    }
    # Walk up searching for .gobuildme
    if ([string]::IsNullOrEmpty($TemplatesDir)) {
        $SearchDir = (Get-Location).Path
        while ($SearchDir -ne [System.IO.Path]::GetPathRoot($SearchDir)) {
            $Candidate = Join-Path $SearchDir ".gobuildme\templates\commands"
            if (Test-Path $Candidate) {
                $TemplatesDir = $Candidate
                break
            }
            $SearchDir = Split-Path $SearchDir -Parent
        }
    }
}

if ([string]::IsNullOrEmpty($File) -and [string]::IsNullOrEmpty($TemplatesDir)) {
    Write-Host "❌ Cannot find templates/commands directory. Specify with -TemplatesDir or run from a GoBuildMe project." -ForegroundColor Red
    exit 1
}

if (-not [string]::IsNullOrEmpty($File) -and -not (Test-Path $File)) {
    Write-Host "❌ File not found: $File" -ForegroundColor Red
    exit 1
}

# ── Lint a single file ────────────────────────────────────────────────────────
function Lint-File($FilePath) {
    $fname       = Split-Path $FilePath -Leaf
    $violations  = 0
    $warnings    = 0
    $violMsgs    = @()
    $warnMsgs    = @()
    $content     = Get-Content $FilePath -Raw -ErrorAction SilentlyContinue
    $lines       = @(Get-Content $FilePath -ErrorAction SilentlyContinue)
    $lineCount   = $lines.Count

    # Rule 1: YAML frontmatter at line 1
    if ($lines.Count -eq 0 -or $lines[0] -ne "---") {
        $violations++
        $violMsgs += "missing_frontmatter: File must begin with YAML frontmatter (---)"
    } else {
        # Rule 2: frontmatter must have 'description' field
        $frontEnd = 1
        for ($i = 1; $i -lt [Math]::Min($lines.Count, 30); $i++) {
            if ($lines[$i] -eq "---") { $frontEnd = $i; break }
        }
        $frontBlock = $lines[0..$frontEnd] -join "`n"

        if ($frontBlock -notmatch '(?m)^description:') {
            $violations++
            $violMsgs += "missing_description: Frontmatter must include a 'description' field"
        } else {
            $descLine = ($lines[0..$frontEnd] | Where-Object { $_ -match '^description:' } | Select-Object -First 1)
            $descValue = ($descLine -replace '^description:\s*', '').Trim().Trim('"')
            if ([string]::IsNullOrWhiteSpace($descValue)) {
                $violations++
                $violMsgs += "empty_description: 'description' field must not be empty"
            }
        }
    }

    # Rule 4: Output Style Requirements section must exist
    if ($content -notmatch '## Output Style Requirements') {
        $violations++
        $violMsgs += "missing_output_style: Missing '## Output Style Requirements' section"
    }

    # Rule 5: No orphaned placeholder markers (outside code blocks)
    # Strip fenced code blocks
    $stripped = [regex]::Replace($content, '(?s)```.*?```', '')
    $placeholderCount = ([regex]::Matches($stripped, '\b(TODO|FIXME|PLACEHOLDER)\b')).Count
    if ($placeholderCount -gt 0) {
        $warnings++
        $warnMsgs += "placeholder_markers: $placeholderCount TODO/FIXME/PLACEHOLDER marker(s) found outside code blocks"
    }

    # Rule 6: Commands with commit/push operations must have guardrail keyword
    $hasGateOp    = $content -match '(git commit|git push|guard-protected-branch|ready-to-push)'
    $hasGuardrail = $content -match '\b(MANDATORY|BLOCKING|CRITICAL)\b'
    if ($hasGateOp -and -not $hasGuardrail) {
        $warnings++
        $warnMsgs += "missing_guardrail: File contains commit/push operations but no MANDATORY/BLOCKING/CRITICAL guardrail keyword"
    }

    # Rule 7: File size advisory
    if ($lineCount -gt 2000) {
        $warnings++
        $warnMsgs += "excessive_length: File is $lineCount lines (recommended max: 2000)"
    }

    # Rule 8: Next Steps section for workflow commands
    $isWorkflow = $fname -notmatch '^_' -and $fname -notin @('help.md','setup.md','preflight.md')
    if ($isWorkflow) {
        if ($content -notmatch '(Next Steps|→ `/gbm\.)') {
            $warnings++
            $warnMsgs += "missing_next_steps: Workflow command missing 'Next Steps' guidance"
        }
    }

    # ── Output ────────────────────────────────────────────────────────────────
    $script:TotalFiles++
    $script:TotalViolations += $violations
    $script:TotalWarnings   += $warnings

    $fileStatus = "PASS"
    if ($violations -gt 0) { $fileStatus = "FAIL" }
    elseif ($warnings -gt 0) { $fileStatus = "WARN" }

    if (-not $Json) {
        if ($fileStatus -eq "FAIL") {
            Write-Host "  ❌ FAIL  $fname ($violations violation(s), $warnings warning(s))" -ForegroundColor Red
            foreach ($m in $violMsgs) { Write-Host "       $m" -ForegroundColor Red }
            foreach ($m in $warnMsgs) { Write-Host "       ⚠️  $m" -ForegroundColor Yellow }
        } elseif ($fileStatus -eq "WARN") {
            Write-Host "  ⚠️  WARN  $fname ($warnings warning(s))" -ForegroundColor Yellow
            foreach ($m in $warnMsgs) { Write-Host "       $m" -ForegroundColor Yellow }
        } else {
            Write-Host "  ✅ PASS  $fname" -ForegroundColor Green
        }
    }

    $script:FileResults += [PSCustomObject]@{
        file              = $fname
        status            = $fileStatus
        violations        = $violations
        warnings          = $warnings
        violation_details = $violMsgs
        warning_details   = $warnMsgs
    }

    return $violations
}

# ── Run lint ──────────────────────────────────────────────────────────────────
if (-not [string]::IsNullOrEmpty($File)) {
    if (-not $Json) { Write-Host "Linting $File ..." }
    $v = Lint-File $File
    if ($v -gt 0) { $GlobalFail = $true }
} else {
    if (-not $Json) { Write-Host "Linting command templates in $TemplatesDir ..." }
    Get-ChildItem -Path $TemplatesDir -Filter "*.md" -File -ErrorAction SilentlyContinue | ForEach-Object {
        $v = Lint-File $_.FullName
        if ($v -gt 0) { $GlobalFail = $true }
    }
}

# ── Summary ───────────────────────────────────────────────────────────────────
$OverallStatus = "PASS"
if ($GlobalFail -and -not $WarnOnly)          { $OverallStatus = "FAIL" }
elseif ($TotalViolations -gt 0 -and $WarnOnly) { $OverallStatus = "WARN" }
elseif ($TotalWarnings -gt 0)                  { $OverallStatus = "WARN" }

if ($Json) {
    $ToJsonArr = {
        param($arr)
        if ($arr.Count -eq 0) { return "[]" }
        "[" + (($arr | ForEach-Object { "`"" + ($_ -replace '"', '\"') + "`"" }) -join ",") + "]"
    }

    $filesJson = "["
    $filesJson += ($FileResults | ForEach-Object {
        $vd = & $ToJsonArr $_.violation_details
        $wd = & $ToJsonArr $_.warning_details
        "{`"file`":`"$($_.file)`",`"status`":`"$($_.status)`",`"violations`":$($_.violations),`"warnings`":$($_.warnings),`"violation_details`":$vd,`"warning_details`":$wd}"
    }) -join ","
    $filesJson += "]"

    Write-Output "{`"status`":`"$OverallStatus`",`"files_checked`":$TotalFiles,`"total_violations`":$TotalViolations,`"total_warnings`":$TotalWarnings,`"files`":$filesJson}"
} else {
    Write-Host ""
    Write-Host "Command Lint Summary:"
    Write-Host "  Files checked : $TotalFiles"
    Write-Host "  Violations    : $TotalViolations (blocking)"
    Write-Host "  Warnings      : $TotalWarnings (advisory)"
    Write-Host ""

    if ($OverallStatus -eq "FAIL") {
        Write-Host "❌ Lint failed — fix violations before packaging or pushing" -ForegroundColor Red
        Write-Host "   Run with -WarnOnly to treat violations as warnings in CI" -ForegroundColor Red
    } elseif ($OverallStatus -eq "WARN") {
        Write-Host "⚠️  Lint passed with warnings — review advisories above" -ForegroundColor Yellow
    } else {
        Write-Host "✅ All command templates pass lint" -ForegroundColor Green
    }
}

exit ([int]($GlobalFail -and -not $WarnOnly))
