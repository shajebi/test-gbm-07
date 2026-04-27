#!/usr/bin/env pwsh
# Purpose : Deterministic structural validation of early-phase SDD artifacts.
# Why     : Late-phase gates (ready-to-push.ps1) exist, but early phases (request,
#           specify, plan, tasks, analyze) rely on behavioral enforcement only. This script
#           fills that gap with regex + section parsing — no LLM calls.
# How     : Accepts -Phase and -FeatureDir, loads plan_quality_gate from
#           manifest via common.ps1, then runs phase-specific validators that emit
#           ERROR/WARNING/INFO lines and exit 0/1/2.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [ValidateSet("request", "specify", "plan", "tasks", "analyze")]
    [string]$Phase,

    [Parameter(Mandatory = $false)]
    [string]$FeatureDir,

    [switch]$Help
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Help
# ---------------------------------------------------------------------------
if ($Help -or (-not $Phase -and -not $FeatureDir)) {
    Write-Output @"
Usage: validate-early-artifacts.ps1 -Phase <request|specify|plan|tasks|analyze> -FeatureDir <path>

Deterministic structural validation of early-phase SDD artifacts.

PARAMETERS:
  -Phase <phase>       Phase to validate: request, specify, plan, tasks, analyze
  -FeatureDir <path>   Path to the feature directory containing artifacts

GATE CONTROL:
  Reads plan_quality_gate from config.yaml workflow_enforcement section, with legacy manifest fallback.
    off   - skip all checks
    warn  - emit warnings (exit 2 if any)
    block - emit errors (exit 1 if any)

EXIT CODES:
  0  All checks passed
  1  Block-level failures found
  2  Warnings only (no block-level failures)
"@
    exit 0
}

# ---------------------------------------------------------------------------
# Source common helpers
# ---------------------------------------------------------------------------
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$CommonPs1 = Join-Path $ScriptDir "common.ps1"
if (Test-Path $CommonPs1) {
    . $CommonPs1
}

# ---------------------------------------------------------------------------
# Validate required arguments
# ---------------------------------------------------------------------------
if (-not $Phase) {
    Write-Output "ERROR: -Phase is required (request|specify|plan|tasks|analyze)"
    exit 1
}

if (-not $FeatureDir) {
    Write-Output "ERROR: -FeatureDir is required."
    exit 1
}

if (-not (Test-Path $FeatureDir -PathType Container)) {
    Write-Output "ERROR: Feature directory not found: $FeatureDir"
    exit 1
}

# ---------------------------------------------------------------------------
# Read gate mode from config.yaml (off / warn / block), with legacy manifest fallback.
# ---------------------------------------------------------------------------
$GateMode = "warn"
if (Get-Command Read-WorkflowEnforcementValue -ErrorAction SilentlyContinue) {
    try {
        $GateMode = Read-WorkflowEnforcementValue -Key "plan_quality_gate" -DefaultValue "warn"
    } catch {
        $GateMode = "warn"
    }
}

if ($GateMode -eq "off") {
    Write-Output "INFO: plan_quality_gate is off - skipping early-artifact validation."
    exit 0
}

# ---------------------------------------------------------------------------
# Counters and output helpers
# ---------------------------------------------------------------------------
$script:ErrorCount = 0
$script:WarningCount = 0

function Emit {
    param(
        [string]$Severity,
        [string]$Message
    )
    if ($GateMode -eq "block" -and $Severity -eq "WARNING") {
        $Severity = "ERROR"
    }
    Write-Output "${Severity}: ${Message}"
    switch ($Severity) {
        "ERROR"   { $script:ErrorCount++ }
        "WARNING" { $script:WarningCount++ }
    }
}

# ---------------------------------------------------------------------------
# Shared: Placeholder detector
# ---------------------------------------------------------------------------
function Check-Placeholders {
    param([string]$FilePath)

    $baseName = Split-Path -Leaf $FilePath
    if (-not (Test-Path $FilePath)) {
        Emit "WARNING" "$baseName not found at $FilePath"
        return
    }

    $content = Get-Content $FilePath -Encoding UTF8
    $count = 0
    foreach ($line in $content) {
        if ($line -match '\bTBD\b|\bTODO\b|\[PLACEHOLDER\]|\bFIXME\b') {
            $count++
        }
    }

    if ($count -gt 0) {
        Emit "WARNING" "$baseName contains $count placeholder(s) (TBD/TODO/PLACEHOLDER/FIXME)"
    } else {
        Write-Output "INFO: $baseName - no placeholders found"
    }
}

function Invoke-EarlyArtifactSections {
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )

    $helperPath = $null
    foreach ($candidateHelper in @(
        (Join-Path $ScriptDir "..\early-artifact-sections.py"),
        (Join-Path $ScriptDir "..\..\early-artifact-sections.py")
    )) {
        $resolvedHelper = Resolve-Path $candidateHelper -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($resolvedHelper) {
            $helperPath = $resolvedHelper.Path
            break
        }
    }
    if (-not $helperPath -or -not (Test-Path $helperPath -PathType Leaf)) {
        return @()
    }
    return @(Invoke-GoBuildMePython $helperPath @Arguments 2>$null)
}

function Get-SectionLines {
    param(
        [string[]]$Lines,
        [string]$HeadingPattern,
        [string]$SourcePath
    )

    if ($SourcePath -and (Test-Path $SourcePath -PathType Leaf)) {
        $output = @(Invoke-EarlyArtifactSections "extract" "--file" $SourcePath "--heading-regex" $HeadingPattern)
        if ($output.Count -eq 0) { return @() }
        return (($output -join "`n") -split "`r?`n")
    }

    $inSection = $false
    $section = @()
    foreach ($rawLine in $Lines) {
        $line = $rawLine.TrimEnd("`r")
        if (-not $inSection) {
            if ($line -match $HeadingPattern) {
                $inSection = $true
            }
            continue
        }
        if ($line -match '^##\s+' -or $line.Trim() -in @('---', '***', '___', '<!-- DEEP APPENDIX END -->')) {
            break
        }
        $section += $rawLine
    }
    return $section
}

function Test-ContainsCookieSessionMechanics {
    param([string]$Text)

    if (-not $Text) { return $false }
    return [regex]::IsMatch(
        $Text,
        'session cookie|cookie[- ]based session|cookie[- ]backed session|sessionmiddleware|cookie dependency|set-cookie|uuid cookie|cookie-dict|session (id|identifier) cookie|cookie (stores|persists).{0,24}session (id|identifier)|session (id|identifier).{0,24}stored in cookie|signed cookie session|cookie session id',
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )
}

function Get-EndStateSuiteRowCounts {
    param([string[]]$Lines)

    $sectionLines = Get-SectionLines -Lines $Lines -HeadingPattern '^##\s+End-State Verification Plan\b'
    $required = 0
    $optional = 0
    $requiredColumnIndex = -1
    foreach ($line in $sectionLines) {
        if ($line -notmatch '^\|') { continue }
        $parts = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($parts.Count -lt 1) { continue }

        $isSeparator = $true
        foreach ($part in $parts) {
            if ($part -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }
        if ($isSeparator) { continue }

        if ($parts[0].ToLowerInvariant() -eq 'suite id') {
            $requiredColumnIndex = [array]::IndexOf(($parts | ForEach-Object { $_.ToLowerInvariant() }), 'required')
            continue
        }

        if ($requiredColumnIndex -lt 0 -or $requiredColumnIndex -ge $parts.Count) { continue }
        $requiredValue = $parts[$requiredColumnIndex].Trim().ToLowerInvariant()
        if ($requiredValue -match '^(yes|true|required|y|1)$') {
            $required++
        } elseif ($requiredValue -match '^(no|false|optional|n|0)$') {
            $optional++
        }
    }

    return @{
        required = $required
        optional = $optional
    }
}

function Get-SpecEndStateIds {
    param([string]$SpecPath)

    if (-not (Test-Path $SpecPath)) { return @() }
    $specLines = Get-Content $SpecPath -Encoding UTF8
    $sectionLines = Get-SectionLines -Lines $specLines -HeadingPattern '^##\s+End-State Verification Outcomes\b'
    $ids = New-Object System.Collections.Generic.List[string]
    foreach ($line in $sectionLines) {
        if ($line -match '(?i)(EST-[A-Za-z0-9_-]+)') {
            $estId = $Matches[1].ToUpperInvariant()
            if ($line -match '^\s*[-*]\s+' -or $line -match '^\|') {
                $ids.Add($estId)
            }
        }
    }
    return $ids | Sort-Object -Unique
}

function Get-MarkdownListEntryCountFromSection {
    param(
        [string]$FilePath,
        [string]$HeadingPattern
    )

    if (-not (Test-Path $FilePath)) { return 0 }
    $output = @(Invoke-EarlyArtifactSections "count-list" "--file" $FilePath "--heading-regex" $HeadingPattern)
    if ($output.Count -eq 0) { return 0 }
    return [int]($output[0].Trim())
}

function Get-PlanEndStateSuiteIds {
    param([string[]]$Lines)

    $sectionLines = Get-SectionLines -Lines $Lines -HeadingPattern '^##\s+End-State Verification Plan\b'
    $ids = @()
    $suiteColumnIndex = -1
    foreach ($line in $sectionLines) {
        if ($line -notmatch '^\|') { continue }
        $parts = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($parts.Count -lt 1) { continue }

        $isSeparator = $true
        foreach ($part in $parts) {
            if ($part -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }
        if ($isSeparator) { continue }

        if ($parts[0].ToLowerInvariant() -eq 'suite id') {
            $suiteColumnIndex = [array]::IndexOf(($parts | ForEach-Object { $_.ToLowerInvariant() }), 'suite id')
            continue
        }

        if ($suiteColumnIndex -lt 0 -or $suiteColumnIndex -ge $parts.Count) { continue }
        $suiteId = $parts[$suiteColumnIndex].Trim()
        if ($suiteId) {
            $ids += $suiteId
        }
    }
    return $ids | Sort-Object -Unique
}

function Get-RequestOpenQuestionIds {
    param([string]$RequestPath)

    if (-not (Test-Path $RequestPath)) { return @() }
    $lines = Get-Content $RequestPath -Encoding UTF8
    $sectionLines = Get-SectionLines -Lines $lines -HeadingPattern '^##\s+Open Questions(\s*|$)'
    $count = 0
    $ids = @()
    foreach ($line in $sectionLines) {
        if ($line -match '^[\s]*([-*+][\s]+|[0-9]+\.[\s]+).+') {
            $count++
            $ids += ('OQ-{0:D2}' -f $count)
        }
    }
    return $ids
}

function Get-ResolvedOpenQuestionIdsInDecisions {
    param([string]$DecisionsPath)

    if (-not (Test-Path $DecisionsPath)) { return @() }
    return ([regex]::Matches((Get-Content $DecisionsPath -Raw -Encoding UTF8), '(?mi)source_question:\s*(OQ-[0-9]+)') | ForEach-Object { $_.Groups[1].Value }) |
        Sort-Object -Unique
}

function Get-ResolvedOpenQuestionIdsInAssumptions {
    param([string]$SpecPath)

    if (-not (Test-Path $SpecPath)) { return @() }
    $lines = Get-Content $SpecPath -Encoding UTF8
    $sectionLines = Get-SectionLines -Lines $lines -HeadingPattern '^##\s+Assumptions\s*&\s*Unknowns\b'
    $resolutionColumnIndex = -1
    $ids = @()
    foreach ($line in $sectionLines) {
        if ($line -notmatch '^\|') { continue }
        $parts = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($parts.Count -lt 1) { continue }

        $isSeparator = $true
        foreach ($part in $parts) {
            if ($part -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }
        if ($isSeparator) { continue }

        if ($parts[0].ToLowerInvariant() -eq 'id') {
            $resolutionColumnIndex = [array]::IndexOf(($parts | ForEach-Object { $_.ToLowerInvariant() }), 'resolution')
            continue
        }

        if ($resolutionColumnIndex -lt 0 -or $resolutionColumnIndex -ge $parts.Count) { continue }
        if ($parts[$resolutionColumnIndex].Trim() -match '^(?i)pending') { continue }

        foreach ($part in $parts) {
            foreach ($match in [regex]::Matches($part, '(?i)(OQ-[0-9]+)')) {
                $ids += $match.Groups[1].Value.ToUpperInvariant()
            }
        }
    }
    return $ids | Sort-Object -Unique
}

function Get-EndStateSuiteTypeRowCount {
    param(
        [string[]]$Lines,
        [string]$ExpectedType
    )

    $sectionLines = Get-SectionLines -Lines $Lines -HeadingPattern '^##\s+End-State Verification Plan\b'
    $typeColumnIndex = -1
    $count = 0
    foreach ($line in $sectionLines) {
        if ($line -notmatch '^\|') { continue }
        $parts = @($line.Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
        if ($parts.Count -lt 1) { continue }

        $isSeparator = $true
        foreach ($part in $parts) {
            if ($part -notmatch '^:?-{3,}:?$') {
                $isSeparator = $false
                break
            }
        }
        if ($isSeparator) { continue }

        if ($parts[0].ToLowerInvariant() -eq 'suite id') {
            $headers = @($parts | ForEach-Object { $_.ToLowerInvariant() })
            $typeColumnIndex = [array]::IndexOf($headers, 'type')
            if ($typeColumnIndex -lt 0) {
                $typeColumnIndex = [array]::IndexOf($headers, 'suite type')
            }
            continue
        }

        if ($typeColumnIndex -lt 0 -or $typeColumnIndex -ge $parts.Count) { continue }
        if ($parts[$typeColumnIndex].Trim().ToLowerInvariant() -eq $ExpectedType.ToLowerInvariant()) {
            $count++
        }
    }
    return $count
}

function Test-FeatureDeclaresUiSurface {
    param(
        [string]$SpecPath,
        [string]$RequestPath
    )

    $pattern = '(?i)\b(frontend|browser|user interface|html|static files|root url|ux requirements|component architecture|theme toggle|keyboard input)\b'
    if ((Test-Path $SpecPath) -and ((Get-Content $SpecPath -Raw -Encoding UTF8) -match $pattern)) {
        return $true
    }
    if ((Test-Path $RequestPath) -and ((Get-Content $RequestPath -Raw -Encoding UTF8) -match $pattern)) {
        return $true
    }
    return $false
}

# ---------------------------------------------------------------------------
# Phase: request — validate request.md + prospective spec.md
# ---------------------------------------------------------------------------
function Test-RequestHasExplicitNoReferencesNote {
    param([string]$RequestPath)

    if (-not (Test-Path $RequestPath)) { return $false }
    $output = @(Invoke-EarlyArtifactSections "references-field" "--file" $RequestPath "--field" "explicit_none")
    return (($output | Select-Object -First 1).Trim().ToLowerInvariant() -eq "true")
}

function Test-RequestHasProviderBackedReferences {
    param([string]$RequestPath)

    if (-not (Test-Path $RequestPath)) { return $false }
    $output = @(Invoke-EarlyArtifactSections "references-field" "--file" $RequestPath "--field" "provider_backed")
    return (($output | Select-Object -First 1).Trim().ToLowerInvariant() -eq "true")
}

function Get-SkillStatus {
    param(
        [string]$JsonPath,
        [string]$Skill
    )

    if (-not (Test-Path $JsonPath)) { return "" }
    try {
        $payload = Get-Content $JsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        return ""
    }
    foreach ($entry in @($payload.skills)) {
        if ($null -ne $entry -and $entry.skill -eq $Skill) {
            return ([string]$entry.status).Trim().ToLowerInvariant()
        }
    }
    return ""
}

function Validate-Request {
    $request = Join-Path $FeatureDir "request.md"
    $spec = Join-Path $FeatureDir "spec.md"

    if (-not (Test-Path $request)) {
        Emit "ERROR" "request.md not found in $FeatureDir"
        return
    }
    if (-not (Test-Path $spec)) {
        Emit "ERROR" "spec.md not found in $FeatureDir"
        return
    }

    Write-Output "INFO: Validating request.md (phase: request)"

    Check-Placeholders $request
    Check-Placeholders $spec

    $requestText = Get-Content $request -Raw -Encoding UTF8
    $missingSections = @()
    foreach ($pair in @(
        @{ Pattern = '(?mi)^##\s+Summary(\s*|$)'; Label = '## Summary' },
        @{ Pattern = '(?mi)^##\s+Epic\s*&\s*PR Slice\s+\(Incremental Delivery\)(\s*|$)'; Label = '## Epic & PR Slice (Incremental Delivery)' },
        @{ Pattern = '(?mi)^##\s+Goals(\s*|$)'; Label = '## Goals' },
        @{ Pattern = '(?mi)^##\s+Non-Goals(\s*|$)|^##\s+Non-Goals\s*/\s*Out of Scope(\s*|$)'; Label = '## Non-Goals' },
        @{ Pattern = '(?mi)^##\s+Assumptions(\s*|$)'; Label = '## Assumptions' },
        @{ Pattern = '(?mi)^##\s+Open Questions(\s*|$)|^##\s+Open Questions\s+\(to clarify\)(\s*|$)'; Label = '## Open Questions' },
        @{ Pattern = '(?mi)^##\s+References(\s*|$)'; Label = '## References' }
    )) {
        if ($requestText -notmatch $pair.Pattern) {
            $missingSections += $pair.Label
        }
    }
    if ($missingSections.Count -gt 0) {
        Emit "WARNING" "request.md missing required section(s): $($missingSections -join ', ')"
    } else {
        Write-Output "INFO: request.md - all required sections present"
    }

    $referenceSection = Get-SectionLines -Lines (Get-Content $request -Encoding UTF8) -HeadingPattern '^##\s+References(\s*|$)'
    if (-not $referenceSection -or (($referenceSection -join '') -replace '\s', '').Length -eq 0) {
        Emit "WARNING" "request.md must include a non-empty ## References section recording either listed references or an explicit none-provided outcome"
    } else {
        $referenceCount = Get-MarkdownListEntryCountFromSection -FilePath $request -HeadingPattern '^##\s+References(\s*|$)'
        if ($referenceCount -eq 0 -and -not (Test-RequestHasExplicitNoReferencesNote -RequestPath $request)) {
            Emit "WARNING" "request.md ## References must either list concrete references or explicitly state that none were provided"
        }
    }
    if (Test-RequestHasProviderBackedReferences -RequestPath $request) {
        $requestSkills = Join-Path $FeatureDir "validation/request-skills.json"
        $connectorsStatus = Get-SkillStatus -JsonPath $requestSkills -Skill "gbm-connectors"
        if ($connectorsStatus -ne "ran") {
            Emit "WARNING" "request.md includes provider-backed references; validation/request-skills.json must record gbm-connectors status=ran"
        }
    }

    $specText = Get-Content $spec -Raw -Encoding UTF8
    $frontmatter = ""
    $frontmatterMatch = [regex]::Match($specText, '^---\s*\r?\n(.*?)\r?\n---\s*(\r?\n|$)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($frontmatterMatch.Success) {
        $frontmatter = $frontmatterMatch.Groups[1].Value
    }
    $artifactType = ""
    $artifactTypeMatch = [regex]::Match($frontmatter, '^\s*artifact_type:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($artifactTypeMatch.Success) {
        $artifactType = $artifactTypeMatch.Groups[1].Value.ToLower().Trim()
    }
    $workflowMode = ""
    $workflowModeMatch = [regex]::Match($frontmatter, '^\s*workflow_mode:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($workflowModeMatch.Success) {
        $workflowMode = $workflowModeMatch.Groups[1].Value.ToLower().Trim()
    }
    if ($artifactType -ne "spec") {
        Emit "WARNING" "request-phase spec.md must remain a prospective artifact with artifact_type: spec"
    }
    if ($workflowMode -in @("lite", "quickfix")) {
        Emit "WARNING" "request-phase spec.md must not carry workflow_mode: $workflowMode"
    }
    if ($requestText -match '(?mi)^\s*created_timestamp:\s*["'']?\[[^\]]+\]["'']?\s*$') {
        Emit "WARNING" "request.md still contains a placeholder created_timestamp"
    }
    if ($specText -match '(?mi)^\s*created_timestamp:\s*["'']?\[[^\]]+\]["'']?\s*$') {
        Emit "WARNING" "spec.md still contains a placeholder created_timestamp"
    }
}

# ---------------------------------------------------------------------------
# Phase: specify — validate spec.md
# ---------------------------------------------------------------------------
function Validate-Specify {
    $spec = Join-Path $FeatureDir "spec.md"
    $request = Join-Path $FeatureDir "request.md"
    $decisions = Join-Path $FeatureDir "decisions.md"

    if (-not (Test-Path $spec)) {
        Emit "ERROR" "spec.md not found in $FeatureDir"
        return
    }

    Write-Output "INFO: Validating spec.md (phase: specify)"

    # 1. Placeholder detector
    Check-Placeholders $spec

    $content = Get-Content $spec -Encoding UTF8
    $fullText = $content -join "`n"

    # 1b. Lifecycle/frontmatter guardrails
    $frontmatter = ""
    $frontmatterMatch = [regex]::Match($fullText, '^---\s*\r?\n(.*?)\r?\n---\s*(\r?\n|$)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($frontmatterMatch.Success) {
        $frontmatter = $frontmatterMatch.Groups[1].Value
    }
    $artifactType = ""
    $artifactTypeMatch = [regex]::Match($frontmatter, '^\s*artifact_type:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($artifactTypeMatch.Success) {
        $artifactType = $artifactTypeMatch.Groups[1].Value.ToLower().Trim()
    }
    $workflowMode = ""
    $workflowModeMatch = [regex]::Match($frontmatter, '^\s*workflow_mode:\s*["'']?([A-Za-z0-9_.-]+)["'']?\s*$', [System.Text.RegularExpressions.RegexOptions]::Multiline)
    if ($workflowModeMatch.Success) {
        $workflowMode = $workflowModeMatch.Groups[1].Value.ToLower().Trim()
    }
    if ($artifactType -eq "spec") {
        Emit "ERROR" "spec.md is still a prospective request-phase artifact (artifact_type: spec)"
    }
    if ($artifactType -eq "specify" -and $workflowMode -in @("lite", "quickfix")) {
        Emit "ERROR" "spec.md still advertises workflow_mode: $workflowMode after full /gbm.specify"
    }
    if ($fullText -match '(?mi)^\s*created_timestamp:\s*["'']?\[[^\]]+\]["'']?\s*$') {
        Emit "ERROR" "spec.md still contains a placeholder created_timestamp"
    }

    # 2. Required sections
    $missingSections = @()

    if (-not ($fullText -match '(?mi)^## (Requirements|Functional Requirements)$')) {
        $missingSections += "## Requirements"
    }
    if (-not ($fullText -match '(?mi)^## Acceptance Criteria')) {
        $missingSections += "## Acceptance Criteria"
    }
    if (-not ($fullText -match '(?mi)^## (NFRs / SLIs (&|and) SLOs|Non-Functional Requirements)')) {
        $missingSections += "## NFRs / SLIs & SLOs"
    }
    if (-not ($fullText -match '(?mi)^## Non-Goals')) {
        $missingSections += "## Non-Goals"
    }
    if (-not ($fullText -match '(?mi)^## Solution Brainstorm')) {
        $missingSections += "## Solution Brainstorm"
    }
    if (-not ($fullText -match '(?mi)^## End-State Verification Outcomes')) {
        $missingSections += "## End-State Verification Outcomes"
    }

    if ($missingSections.Count -gt 0) {
        Emit "WARNING" "spec.md missing required section(s): $($missingSections -join ', ')"
    } else {
        Write-Output "INFO: spec.md - all required sections present"
    }

    $estCount = ([regex]::Matches($fullText, '(?mi)^[\s]*[-*][\s]+\*{0,2}EST-[A-Za-z0-9_-]+\*{0,2}[\s]*:')).Count
    if ($estCount -eq 0) {
        Emit "WARNING" "spec.md must declare at least one EST-* end-state outcome."
    } else {
        Write-Output "INFO: spec.md - found $estCount end-state outcome(s)"
    }

    $brainstormCount = Get-MarkdownListEntryCountFromSection -FilePath $spec -HeadingPattern '^##\s+Solution Brainstorm(\s*|$)'
    if ($brainstormCount -lt 2) {
        Emit "WARNING" "spec.md should capture at least two brainstormed solution options under ## Solution Brainstorm"
    }

    if (Test-Path $request) {
        $requestReferenceCount = Get-MarkdownListEntryCountFromSection -FilePath $request -HeadingPattern '^##\s+References(\s*|$)'
        if ($requestReferenceCount -gt 0) {
            $referenceDir = Join-Path $FeatureDir "docs/references"
            $referenceArtifactsCount = 0
            if (Test-Path $referenceDir) {
                $referenceArtifactsCount = @(
                    Get-ChildItem -Path $referenceDir -Filter "*.md" -File -Recurse -ErrorAction SilentlyContinue |
                    Where-Object { (Get-Content $_.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue) -match '\S' }
                ).Count
            }
            if ($referenceArtifactsCount -eq 0) {
                Emit "WARNING" "request.md references must be materialized under non-empty docs/references/*.md files before /gbm.specify succeeds"
            } elseif ($referenceArtifactsCount -lt $requestReferenceCount) {
                Emit "WARNING" "request.md references should leave one non-empty docs/references/*.md artifact per listed reference before /gbm.specify succeeds"
            }
        }

        $requestOpenQuestionIds = @(Get-RequestOpenQuestionIds -RequestPath $request)
        if ($requestOpenQuestionIds.Count -gt 0) {
            $resolvedOpenQuestionIds = @(
                (Get-ResolvedOpenQuestionIdsInDecisions -DecisionsPath $decisions) +
                (Get-ResolvedOpenQuestionIdsInAssumptions -SpecPath $spec)
            ) | Sort-Object -Unique
            $unresolvedOpenQuestionIds = @($requestOpenQuestionIds | Where-Object { $_ -notin $resolvedOpenQuestionIds })
            if ($unresolvedOpenQuestionIds.Count -gt 0) {
                Emit "WARNING" ("request.md open questions must carry OQ-XX traceability into phase: specify decisions or non-pending Assumptions & Unknowns rows before /gbm.specify succeeds: " + ($unresolvedOpenQuestionIds -join ", "))
            }
        }
    }

    # 3. AC format lint
    $inAcSection = $false
    $acLintIssues = 0
    foreach ($line in $content) {
        if ($line -match '^## Acceptance Criteria') {
            $inAcSection = $true
            continue
        }
        if ($line -match '^## ' -and $inAcSection) {
            $inAcSection = $false
            continue
        }
        if ($inAcSection) {
            if ($line -match '^\s*-\s+(AC-|Given )') {
                $hasGwt = $line -match '(?i)\bGiven\b.*\bWhen\b.*\bThen\b'
                $hasAssertion = $line -match '(?i)\bshould\b|\bmust\b|\bshall\b|\bverify\b|\bensure\b|\bassert\b|\bexpect\b|\breturn\b|\bproduce\b'
                if (-not $hasGwt -and -not $hasAssertion) {
                    $acLintIssues++
                    $trimmed = $line.TrimStart()
                    if ($trimmed.Length -gt 80) { $trimmed = $trimmed.Substring(0, 80) }
                    Emit "WARNING" "spec.md AC line lacks Given/When/Then or testable assertion: $trimmed"
                }
            }
        }
    }
    if ($acLintIssues -eq 0) {
        Write-Output "INFO: spec.md - all AC lines have testable format"
    }

    # 4. Forbidden state/session over-inference
    $requestText = if (Test-Path $request) { (Get-Content $request -Raw -Encoding UTF8).ToLower() } else { "" }
    $decisionsText = if (Test-Path $decisions) { (Get-Content $decisions -Raw -Encoding UTF8).ToLower() } else { "" }
    $groundingText = "$requestText`n$decisionsText"
    if ((Test-ContainsCookieSessionMechanics $fullText) -and -not (Test-ContainsCookieSessionMechanics $groundingText)) {
        Emit "ERROR" "spec.md introduces cookie-backed session mechanics without grounding in request.md or decisions.md"
    }

    # 4. Persona-specific required sections
    $personaFile = Join-Path $FeatureDir "persona.yaml"
    $persona = ""
    if (Test-Path $personaFile) {
        $personaLine = Get-Content $personaFile -Encoding UTF8 | Where-Object { $_ -match '(default_persona|feature_persona):' } | Select-Object -Last 1
        if ($personaLine) {
            $persona = ($personaLine -replace '.*:\s*', '').Trim('"', "'", ' ')
        }
    }
    if (-not (Test-Path $personaFile)) {
        # Walk up from feature dir to find repo root with canonical config.yaml
        $searchDir = (Get-Item $FeatureDir).FullName
        while ($searchDir -and $searchDir -ne [System.IO.Path]::GetPathRoot($searchDir)) {
            $candidate = Join-Path $searchDir ".gobuildme/config.yaml"
            if (Test-Path $candidate) { $persona = Read-DefaultPersonaValue -Root $searchDir; break }
            $searchDir = Split-Path $searchDir -Parent
        }
    }
    if ($persona) {
            $personaSections = @()
            switch ($persona) {
                "backend_engineer"    { $personaSections = @("## Data Model", "## API Contract") }
                "frontend_engineer"   { $personaSections = @("## Component Architecture", "## UX Requirements") }
                "security_compliance" { $personaSections = @("## Threat Model", "## Security Controls") }
                "sre"                 { $personaSections = @("## SLO") }
            }
            foreach ($s in $personaSections) {
                if (-not ($fullText -match "(?mi)^$([regex]::Escape($s))")) {
                    Emit "WARNING" "spec.md missing persona-recommended section: $s (persona: $persona)"
                }
            }
    }
}

# ---------------------------------------------------------------------------
# Phase: plan — validate plan.md
# ---------------------------------------------------------------------------
function Validate-Plan {
    $plan = Join-Path $FeatureDir "plan.md"
    $research = Join-Path $FeatureDir "research.md"
    $request = Join-Path $FeatureDir "request.md"
    $spec = Join-Path $FeatureDir "spec.md"
    $decisions = Join-Path $FeatureDir "decisions.md"
    $planSkills = Join-Path $FeatureDir "validation/plan-skills.json"

    if (-not (Test-Path $plan)) {
        Emit "ERROR" "plan.md not found in $FeatureDir"
        return
    }

    Write-Output "INFO: Validating plan.md (phase: plan)"

    # 1. Placeholder detector
    Check-Placeholders $plan

    if (-not (Test-Path $research)) {
        Emit "WARNING" "research.md not found in $FeatureDir"
    } else {
        Check-Placeholders $research
        $researchText = Get-Content $research -Raw -Encoding UTF8
        if ($researchText -notmatch '(?mi)^## Evidence Sources$') {
            Emit "WARNING" "research.md missing required section: ## Evidence Sources"
        }

        $receiptStatuses = @{}
        if (Test-Path $planSkills) {
            try {
                $payload = Get-Content $planSkills -Raw -Encoding UTF8 | ConvertFrom-Json
                foreach ($entry in @($payload.skills)) {
                    if ($entry -and $entry.skill) {
                        $receiptStatuses[$entry.skill] = [string]$entry.status
                    }
                }
            } catch {
                $receiptStatuses = @{}
            }
        }

        $codebaseStatus = ([string]($receiptStatuses["gbm-research-codebase"] ?? "")).ToLowerInvariant()
        $externalStatus = ([string]($receiptStatuses["gbm-research"] ?? "")).ToLowerInvariant()
        $memoryStatus = ([string]($receiptStatuses["gbm-agentd-memory"] ?? "")).ToLowerInvariant()

        $localReasoningDisclaimer = "No targeted codebase or external research was required; this document records local design reasoning based on request.md, spec.md, decisions.md, constitution, and loaded context."
        if ($codebaseStatus -eq "not_needed" -and $externalStatus -eq "not_needed" -and $researchText -notmatch [regex]::Escape($localReasoningDisclaimer)) {
            Emit "WARNING" "research.md must explicitly disclose when it records local design reasoning without targeted codebase/external research"
        }

        if ($codebaseStatus -ne "ran" -and $externalStatus -ne "ran" -and $memoryStatus -ne "ran") {
            $grounding = @()
            if (Test-Path $request) { $grounding += (Get-Content $request -Raw -Encoding UTF8) }
            if (Test-Path $spec) { $grounding += (Get-Content $spec -Raw -Encoding UTF8) }
            if (Test-Path $decisions) { $grounding += (Get-Content $decisions -Raw -Encoding UTF8) }
            $groundingText = ($grounding -join "`n").ToLowerInvariant()
            $researchLower = $researchText.ToLowerInvariant()
            if ((Test-ContainsCookieSessionMechanics $researchLower) -and -not (Test-ContainsCookieSessionMechanics $groundingText)) {
                Emit "WARNING" "research.md introduces cookie-backed session mechanics without grounded research or prior source context"
            }
        }
    }

    $content = Get-Content $plan -Encoding UTF8
    # 2. No code bodies: fenced code blocks longer than 10 lines
    $inBlock = $false
    $blockLines = 0
    $codeViolations = 0
    foreach ($line in $content) {
        if ($line -match '^```') {
            if ($inBlock) {
                $inBlock = $false
                if ($blockLines -gt 10) {
                    $codeViolations++
                }
                $blockLines = 0
            } else {
                $inBlock = $true
                $blockLines = 0
            }
        } elseif ($inBlock) {
            $blockLines++
        }
    }

    if ($codeViolations -gt 0) {
        Emit "WARNING" "plan.md contains $codeViolations code block(s) exceeding 10 lines. Replace with signatures or pseudo-code."
    } else {
        Write-Output "INFO: plan.md - no oversized code blocks"
    }

    if ($content -notmatch '(?mi)^## End-State Verification Plan') {
        Emit "WARNING" "plan.md missing required section: ## End-State Verification Plan"
    }
    $suiteCounts = Get-EndStateSuiteRowCounts -Lines $content
    $requiredSuiteRows = $suiteCounts.required
    $optionalSuiteRows = $suiteCounts.optional
    if ($requiredSuiteRows -eq 0) {
        Emit "WARNING" "plan.md End-State Verification Plan must declare at least one Required=Yes suite row."
    } else {
        Write-Output "INFO: plan.md - found $requiredSuiteRows required end-state suite row(s)"
    }
    if ($optionalSuiteRows -gt 0) {
        Emit "WARNING" "plan.md End-State Verification Plan must not declare optional suites; every EST-* outcome must be Required=Yes."
    }
    $specEstIds = Get-SpecEndStateIds -SpecPath $spec
    $specEstCount = $specEstIds.Count
    if ($specEstCount -gt 0 -and $requiredSuiteRows -ne $specEstCount) {
        Emit "WARNING" "plan.md End-State Verification Plan must declare one Required=Yes suite row for every EST-* outcome in spec.md ($requiredSuiteRows planned vs $specEstCount declared)."
    }
    $planSuiteIds = Get-PlanEndStateSuiteIds -Lines $content
    $missingSuiteIds = @($specEstIds | Where-Object { $_ -notin $planSuiteIds })
    if ($missingSuiteIds.Count -gt 0) {
        Emit "WARNING" ("plan.md End-State Verification Plan must declare a suite row for every EST-* outcome in spec.md: " + ($missingSuiteIds -join ", ") + ".")
    }
    $extraSuiteIds = @($planSuiteIds | Where-Object { $_ -notin $specEstIds })
    if ($extraSuiteIds.Count -gt 0) {
        Emit "WARNING" ("plan.md End-State Verification Plan suite IDs must correspond to EST-* outcomes declared in spec.md: " + ($extraSuiteIds -join ", ") + ".")
    }
    $uiE2eRows = Get-EndStateSuiteTypeRowCount -Lines $content -ExpectedType "ui_e2e"
    if ((Test-FeatureDeclaresUiSurface -SpecPath $spec -RequestPath $request) -and $uiE2eRows -eq 0) {
        Emit "WARNING" "plan.md End-State Verification Plan must include at least one ui_e2e suite when the feature declares UI/browser-facing behavior."
    }

    # 4. Clarification staleness: check for unresolved items
    $clarifyFile = Join-Path $FeatureDir "clarifications.md"
    if (Test-Path $clarifyFile) {
        $clarifyContent = Get-Content $clarifyFile -Encoding UTF8 -Raw
        $unresolved = ([regex]::Matches($clarifyContent, '(?i)\bunresolved\b|\bopen\b|\bpending\b|\bTBD\b')).Count
        if ($unresolved -gt 0) {
            Emit "WARNING" "clarifications.md has $unresolved potentially unresolved item(s). Resolve before /gbm.plan."
        } else {
            Write-Output "INFO: clarifications.md - no unresolved items detected"
        }
    }

    # 5. Policy compliance — run deterministic policy validator if available
    if (Get-Command gobuildme -ErrorAction SilentlyContinue) {
        Write-Output "INFO: Running policy compliance check (gobuildme policies validate --stage plan)"
        try {
            $policyJson = & gobuildme policies validate --stage plan --json 2>$null
            $policyExit = $LASTEXITCODE
            if ($policyExit -eq 0) {
                Write-Output "INFO: Policy compliance: COMPLIANT"
            } elseif ($policyExit -eq 1) {
                $verdict = try { ($policyJson | ConvertFrom-Json).verdict } catch { "UNKNOWN" }
                if ($verdict -eq "NON_COMPLIANT") {
                    Emit "ERROR" "Policy compliance: NON_COMPLIANT. Run 'gobuildme policies validate' for details."
                } else {
                    Emit "WARNING" "Policy compliance: $verdict. Run 'gobuildme policies validate' for details."
                }
            } else {
                Write-Output "INFO: Policy compliance check unavailable - skipped"
            }
        } catch {
            Write-Output "INFO: Policy compliance check unavailable - skipped"
        }
    }
}

# ---------------------------------------------------------------------------
# Phase: tasks — validate tasks.md + spec.md (orphan AC detector)
# ---------------------------------------------------------------------------
function Validate-Tasks {
    $tasks = Join-Path $FeatureDir "tasks.md"
    $spec = Join-Path $FeatureDir "spec.md"

    if (-not (Test-Path $tasks)) {
        Emit "ERROR" "tasks.md not found in $FeatureDir"
        return
    }

    Write-Output "INFO: Validating tasks.md (phase: tasks)"

    if (-not (Test-Path $spec)) {
        Emit "WARNING" "spec.md not found - cannot check AC orphans"
        return
    }

    # Extract AC-IDs from spec.md under ## Acceptance Criteria
    $specContent = Get-Content $spec -Encoding UTF8
    $tasksText = Get-Content $tasks -Raw -Encoding UTF8
    $inAcSection = $false
    $acIds = @()

    foreach ($line in $specContent) {
        if ($line -match '^## Acceptance Criteria') {
            $inAcSection = $true
            continue
        }
        if ($line -match '^## ' -and $inAcSection) {
            $inAcSection = $false
            continue
        }
        if ($inAcSection) {
            $matches = [regex]::Matches($line, '(?<![A-Za-z0-9_-])AC-[A-Za-z0-9_-]+(?![A-Za-z0-9_-])')
            foreach ($m in $matches) {
                $acIds += $m.Value
            }
        }
    }

    # Check each AC-ID appears in tasks.md
    $acCount = $acIds.Count
    $orphanCount = 0
    foreach ($acId in $acIds) {
        if ($tasksText -notmatch [regex]::Escape($acId)) {
            $orphanCount++
            Emit "WARNING" "AC orphan: $acId in spec.md not referenced in tasks.md"
        }
    }

    if ($acCount -eq 0) {
        Write-Output "INFO: spec.md - no AC-IDs found to cross-reference"
    } elseif ($orphanCount -eq 0) {
        Write-Output "INFO: tasks.md - all $acCount AC-IDs from spec.md are referenced"
    }
}

# ---------------------------------------------------------------------------
# Phase: analyze — cross-artifact consistency
# ---------------------------------------------------------------------------
function Validate-Analyze {
    $spec = Join-Path $FeatureDir "spec.md"
    $plan = Join-Path $FeatureDir "plan.md"
    $tasks = Join-Path $FeatureDir "tasks.md"

    Write-Output "INFO: Validating cross-artifact consistency (phase: analyze)"

    $missing = @()
    foreach ($artifact in @($spec, $plan, $tasks)) {
        if (-not (Test-Path $artifact)) {
            $missing += (Split-Path -Leaf $artifact)
        }
    }
    if ($missing.Count -gt 0) {
        Emit "WARNING" "Missing artifact(s) for cross-artifact check: $($missing -join ', ')"
        return
    }

    # Count ACs in spec.md
    $specContent = Get-Content $spec -Encoding UTF8
    $inAcSection = $false
    $acCount = 0
    foreach ($line in $specContent) {
        if ($line -match '^## Acceptance Criteria') {
            $inAcSection = $true
            continue
        }
        if ($line -match '^## ' -and $inAcSection) {
            $inAcSection = $false
            continue
        }
        if ($inAcSection) {
            if ($line -match '(?<![A-Za-z0-9_-])AC-[A-Za-z0-9_-]+(?![A-Za-z0-9_-])') {
                $acCount++
            }
        }
    }

    # Count task groups in tasks.md
    $tasksContent = Get-Content $tasks -Encoding UTF8
    $taskGroupCount = 0
    foreach ($line in $tasksContent) {
        if ($line -match '^#{2,3}\s+(Phase|Task|Group|Step)\b') {
            $taskGroupCount++
        }
    }

    # Fallback to checkbox items
    if ($taskGroupCount -eq 0) {
        foreach ($line in $tasksContent) {
            if ($line -match '^\s*-\s*\[[ xX]\]') {
                $taskGroupCount++
            }
        }
    }

    Write-Output "INFO: spec.md AC count: $acCount, tasks.md task group/item count: $taskGroupCount"

    # Warn if significantly mismatched (>50% difference)
    if ($acCount -gt 0 -and $taskGroupCount -gt 0) {
        $larger = [Math]::Max($acCount, $taskGroupCount)
        $smaller = [Math]::Min($acCount, $taskGroupCount)
        $diff = $larger - $smaller
        $threshold = [Math]::Floor($larger / 2)
        if ($diff -gt $threshold) {
            Emit "WARNING" "AC count ($acCount) and task count ($taskGroupCount) differ by >50% - review coverage alignment"
        } else {
            Write-Output "INFO: AC-to-task ratio is within acceptable range"
        }
    } elseif ($acCount -eq 0) {
        Emit "WARNING" "No AC-IDs found in spec.md - cannot assess coverage alignment"
    }
}

# ---------------------------------------------------------------------------
# Dispatch to phase validator
# ---------------------------------------------------------------------------
switch ($Phase) {
    "request"  { Validate-Request }
    "specify"  { Validate-Specify }
    "plan"     { Validate-Plan }
    "tasks"    { Validate-Tasks }
    "analyze"  { Validate-Analyze }
}

# ---------------------------------------------------------------------------
# Summary and exit code
# ---------------------------------------------------------------------------
Write-Output ""
if ($script:ErrorCount -gt 0) {
    Write-Output "RESULT: $($script:ErrorCount) error(s), $($script:WarningCount) warning(s) - validation FAILED"
    exit 1
} elseif ($script:WarningCount -gt 0) {
    Write-Output "RESULT: 0 error(s), $($script:WarningCount) warning(s) - validation passed with warnings"
    exit 2
} else {
    Write-Output "RESULT: All checks passed"
    exit 0
}
