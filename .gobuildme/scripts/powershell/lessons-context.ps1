<#
.SYNOPSIS
    Locate lessons-learned.md, parse Active Lessons entries, output JSON.

.DESCRIPTION
    Provides context data for /gbm.lessons command (view/add/promote/archive).
    Resolves paths via common.ps1 helpers, parses table rows from Active Lessons
    section, outputs JSON with entries, counts, and paths.

.EXAMPLE
    .\lessons-context.ps1
#>

$ErrorActionPreference = "Stop"
$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Source common functions
. "$ScriptDir\common.ps1"

# Get GBM root and workspace root
$gbmRoot = Get-GoBuildMeRoot
$workspaceRoot = Get-WorkspaceRoot
$branch = Get-CurrentBranch

# Resolve lessons file (existing file found by Get-LessonsLearnedPath)
$lessonsFile = ""
try {
    $lessonsFile = Get-LessonsLearnedPath
} catch {
    $lessonsFile = ""
}

# Resolve grounding context path
$groundingPath = ""
try {
    $groundingPath = Get-GroundingContextPath
} catch {
    $groundingPath = ""
}

# Determine lessons_target_path — first architecture dir with fallback
$lessonsTarget = ""
try {
    $archDirsArray = @(Get-ArchitectureDirs)
    if ($archDirsArray.Count -gt 0) {
        $lessonsTarget = Join-Path $archDirsArray[0] "lessons-learned.md"
    }
} catch {}
if (-not $lessonsTarget) {
    $lessonsTarget = Join-Path $gbmRoot ".gobuildme/docs/technical/architecture/lessons-learned.md"
}

# Resolve template_path with dual-path fallback
$templatePath = ""
$tp1 = Join-Path $gbmRoot ".gobuildme/templates/lessons-learned-template.md"
$tp2 = Join-Path $gbmRoot "templates/lessons-learned-template.md"
if (Test-Path $tp1) {
    $templatePath = $tp1
} elseif (Test-Path $tp2) {
    $templatePath = $tp2
}

# Resolve grounding_context_template_path with dual-path fallback
$gcTemplatePath = ""
$gtp1 = Join-Path $gbmRoot ".gobuildme/templates/grounding-context-template.md"
$gtp2 = Join-Path $gbmRoot "templates/grounding-context-template.md"
if (Test-Path $gtp1) {
    $gcTemplatePath = $gtp1
} elseif (Test-Path $gtp2) {
    $gcTemplatePath = $gtp2
}

# Parse entries from Active Lessons section
$entries = @()
$activeHeader = ""
$countTotal = 0
$countPromoted = 0
$countPending = 0

if ($lessonsFile -and (Test-Path $lessonsFile)) {
    $lines = Get-Content $lessonsFile -ErrorAction SilentlyContinue
    $inActive = $false
    $inComment = $false

    foreach ($line in $lines) {
        $stripped = $line.Trim()

        if ($stripped -match '^## Active Lessons') {
            $activeHeader = $line.TrimEnd()
            $inActive = $true
            continue
        }
        if ($inActive -and $stripped -match '^## ' -and $stripped -notmatch '^## Active Lessons') {
            break
        }
        if (-not $inActive) { continue }

        if ($stripped -match '<!--') {
            $inComment = $true
        }
        if ($inComment) {
            if ($stripped -match '-->') {
                $inComment = $false
            }
            continue
        }

        if ($stripped.StartsWith('|') -and $stripped -notmatch '^\|---' -and $stripped -notmatch '^\| Date') {
            $cols = @($stripped.Split('|') | Select-Object -Skip 1)
            # Remove last empty element from trailing |
            if ($cols.Count -gt 1 -and $cols[-1].Trim() -eq '') {
                $cols = $cols[0..($cols.Count - 2)]
            }
            $cols = @($cols | ForEach-Object { $_.Trim() })

            if ($cols.Count -ge 10 -and $cols[0]) {
                $entry = [ordered]@{
                    date           = $cols[0]
                    feature        = $cols[1]
                    phase          = $cols[2]
                    type           = $cols[3]
                    what           = $cols[4]
                    impact         = $cols[5]
                    evidence       = $cols[6]
                    recommendation = $cols[7]
                    promote        = $cols[8]
                    status         = $cols[9]
                }
                $entries += $entry
            }
        }
    }

    # Compute counts with normalization
    $countTotal = $entries.Count
    foreach ($e in $entries) {
        $statusNorm = ($e.status -replace '\s+', ' ').Trim().ToLower()
        $promoteNorm = ($e.promote -replace '\s+', ' ').Trim().ToLower()
        if ($statusNorm -match 'promoted') {
            $countPromoted++
        } elseif ($promoteNorm -eq 'yes') {
            $countPending++
        }
    }
}

# Architecture dirs as array
$archDirs = @()
try {
    $archDirs = @(Get-ArchitectureDirs)
} catch {
    $archDirs = @()
}

# Derive feature_slug from branch
$featureSlug = ""
$protectedBranches = @("main", "master", "develop", "dev", "staging", "production", "prod")
$isReleaseBranch = $branch -match '^release/'
if ($protectedBranches -contains $branch -or $isReleaseBranch) {
    $featureSlug = ""
} else {
    if ($branch -match '--') {
        $epic = $branch -replace '--.*', ''
        $slice = $branch -replace '.*--', ''
        $featureSlug = "$epic/$slice"
    } else {
        $featureSlug = $branch
    }
}

# Needs archival check (>50 active entries)
$needsArchival = $countTotal -gt 50

# Skills manifest path
$ManifestPath = Join-Path $gbmRoot ".gobuildme\skills-registry.json"

# Build result
$result = [ordered]@{
    gbm_root                        = $gbmRoot
    workspace_root                  = $workspaceRoot
    branch                          = $branch
    feature_slug                    = $featureSlug
    lessons_file                    = $lessonsFile
    lessons_target_path             = $lessonsTarget
    template_path                   = $templatePath
    grounding_context_path          = $groundingPath
    grounding_context_template_path = $gcTemplatePath
    architecture_dirs               = $archDirs
    entries                         = $entries
    active_header                   = $activeHeader
    counts                          = [ordered]@{
        total             = $countTotal
        promoted          = $countPromoted
        pending_promotion = $countPending
    }
    needs_archival                  = $needsArchival
    SKILLS_MANIFEST_PATH            = $ManifestPath
}

$result | ConvertTo-Json -Compress -Depth 5
