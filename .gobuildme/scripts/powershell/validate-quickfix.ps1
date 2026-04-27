<#
.SYNOPSIS
    Validate quickfix changes against limits and patterns.

.DESCRIPTION
    Ensures quickfix stays trivial; gives advisory notes if exceeded.
    Uses git diff to check file count, line count, new files, and patterns.

    Exit codes:
    - 0: Valid or advisory (proceed with commit)
    - 2: Security change detected (HARD BLOCK - requires full workflow)
    - 3: Not a git repository (skipped, proceed with caution)

    Note: Only BLOCK:security exits non-zero. All ADVISORY cases exit 0.

.PARAMETER Base
    Base reference for git diff (default: HEAD)

.EXAMPLE
    .\validate-quickfix.ps1
    .\validate-quickfix.ps1 -Base "main"
#>

param(
    [string]$Base = "HEAD"
)

$ErrorActionPreference = "Stop"

# Quickfix soft limits (advisory only)
$MAX_FILES = 2
$MAX_LINES = 50
$MAX_NEW_FILES = 0

# Advisory file patterns (note but proceed)
$ADVISORY_DEPS = @("package.json", "package-lock.json", "requirements.txt", "Pipfile", "Pipfile.lock", "go.mod", "go.sum", "Cargo.toml", "Cargo.lock", "pom.xml", "build.gradle", "composer.json", "composer.lock", "Gemfile", "Gemfile.lock")
$ADVISORY_SCHEMA = @("migrations/", "*.sql", "schema.*", "*.prisma", "*.migration.*")
$ADVISORY_API = @("openapi.yaml", "openapi.yml", "openapi.json", "swagger.yaml", "swagger.yml", "swagger.json", "*.proto", "routes/")
$ADVISORY_CONFIG = @(".env*", "config/", "settings.*", "*.config.js", "*.config.ts")

# Security patterns - HARD BLOCK (directory-scoped only, no wildcards to avoid false positives)
# Note: Only matches directories like auth/, security/, etc. - not filenames containing "auth"
# All patterns must end with / to be treated as directory patterns by Test-Pattern
$BLOCK_SECURITY = @("auth/", "security/", "middleware/auth/", "middleware/security/", "acl/", "rbac/", "permissions/")

# Track advisory notes
$advisories = @()

# Check if we're in a git repo
$isGitRepo = git rev-parse --is-inside-work-tree 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Output "SKIPPED:no_git"
    exit 3
}

# Get changed files
$changedFiles = git diff --name-only $Base 2>$null
if ($LASTEXITCODE -ne 0 -or -not $changedFiles) {
    $changedFiles = git diff --cached --name-only 2>$null
}

# Check for untracked files early (before early exit)
$untrackedOutput = git status --porcelain 2>$null
$untrackedFiles = ($untrackedOutput -split "`n" | Where-Object { $_ -match "^\?\?" }).Count

# If no tracked changes AND no untracked files, nothing to validate
if (-not $changedFiles -and $untrackedFiles -eq 0) {
    Write-Output "VALID:no_changes"
    exit 0
}

# If only untracked files exist (no tracked changes), note but proceed
if (-not $changedFiles -and $untrackedFiles -gt 0) {
    if ($untrackedFiles -gt $MAX_NEW_FILES) {
        Write-Output "ADVISORY:new_files:$untrackedFiles>$MAX_NEW_FILES"
        Write-Warning "📄 Note: $untrackedFiles new files exceeds quickfix limit ($MAX_NEW_FILES). Consider /gbm.lite.request for future similar changes."
    }
    Write-Output "VALID:no_tracked_changes,untracked=$untrackedFiles"
    exit 0
}

$changedFilesList = $changedFiles -split "`n" | Where-Object { $_ }
$fileCount = $changedFilesList.Count

# Count lines changed
$lineStats = git diff --stat $Base 2>$null | Select-Object -Last 1
if (-not $lineStats) {
    $lineStats = git diff --cached --stat 2>$null | Select-Object -Last 1
}

$insertions = 0
$deletions = 0
# Handle both singular and plural forms (insertion/insertions, deletion/deletions)
if ($lineStats -match "(\d+) insertions?") { $insertions = [int]$Matches[1] }
if ($lineStats -match "(\d+) deletions?") { $deletions = [int]$Matches[1] }
$totalLines = $insertions + $deletions

# Count new files (staged adds + untracked files)
# Note: $untrackedFiles already counted earlier for early exit check
$statusOutput = git diff --name-status $Base 2>$null
if (-not $statusOutput) {
    $statusOutput = git diff --cached --name-status 2>$null
}
$newFilesStaged = ($statusOutput -split "`n" | Where-Object { $_ -match "^A\s" }).Count
$newFiles = $newFilesStaged + $untrackedFiles

# Helper function to check patterns
function Test-Pattern {
    param([string]$Pattern, [string[]]$Files)

    foreach ($file in $Files) {
        if ($Pattern.EndsWith("/")) {
            # Directory pattern - match at start OR after any directory separator
            # Handles src/auth/, pkg/routes/, etc.
            $dirName = $Pattern.TrimEnd("/")
            $regex = "(^|/)$([regex]::Escape($dirName))/"
            if ($file -match $regex) { return $file }
        } elseif ($Pattern.Contains("*")) {
            # Wildcard pattern
            $regex = [regex]::Escape($Pattern).Replace("\*", ".*")
            if ($file -match $regex) { return $file }
        } else {
            # Exact match - match at end of path (basename) or as full path
            $regex = "(^|/)$([regex]::Escape($Pattern))$"
            if ($file -match $regex) { return $file }
        }
    }
    return $null
}

# Check for security changes - HARD BLOCK (only blocking case)
foreach ($pattern in $BLOCK_SECURITY) {
    $match = Test-Pattern -Pattern $pattern -Files $changedFilesList
    if ($match) {
        Write-Output "BLOCK:security:$match"
        Write-Warning "🔒 Security/auth changes require FULL workflow"
        Write-Warning "   → /gbm.request"
        exit 2
    }
}

# Check for dependency changes - ADVISORY (note but proceed)
foreach ($pattern in $ADVISORY_DEPS) {
    $match = Test-Pattern -Pattern $pattern -Files $changedFilesList
    if ($match) {
        Write-Output "ADVISORY:dependencies:$match"
        Write-Warning "📦 Note: Dependency changes detected. Consider /gbm.lite.request for future similar changes."
        $advisories += "deps"
        break
    }
}

# Check for schema changes - ADVISORY (note but proceed)
foreach ($pattern in $ADVISORY_SCHEMA) {
    $match = Test-Pattern -Pattern $pattern -Files $changedFilesList
    if ($match) {
        Write-Output "ADVISORY:schema:$match"
        Write-Warning "🗄️ Note: Schema changes detected. Consider /gbm.lite.request for future similar changes."
        $advisories += "schema"
        break
    }
}

# Check for API contract changes - ADVISORY (note but proceed)
foreach ($pattern in $ADVISORY_API) {
    $match = Test-Pattern -Pattern $pattern -Files $changedFilesList
    if ($match) {
        Write-Output "ADVISORY:api_contracts:$match"
        Write-Warning "📡 Note: API contract changes detected. Consider /gbm.lite.request for future similar changes."
        $advisories += "api"
        break
    }
}

# Check for config changes - ADVISORY (note but proceed)
foreach ($pattern in $ADVISORY_CONFIG) {
    $match = Test-Pattern -Pattern $pattern -Files $changedFilesList
    if ($match) {
        Write-Output "ADVISORY:config:$match"
        Write-Warning "⚙️ Note: Config file changes detected. Proceeding with quickfix."
        $advisories += "config"
        break
    }
}

# Check file count limit - ADVISORY (note but proceed)
if ($fileCount -gt $MAX_FILES) {
    Write-Output "ADVISORY:files:${fileCount}>${MAX_FILES}"
    Write-Warning "📁 Note: $fileCount files exceeds quickfix limit ($MAX_FILES). Consider /gbm.lite.request for future similar changes."
    $advisories += "files"
}

# Check line count limit - ADVISORY (note but proceed)
if ($totalLines -gt $MAX_LINES) {
    Write-Output "ADVISORY:lines:${totalLines}>${MAX_LINES}"
    Write-Warning "📏 Note: $totalLines lines exceeds quickfix limit ($MAX_LINES). Consider /gbm.lite.request for future similar changes."
    $advisories += "lines"
}

# Check new file limit - ADVISORY (note but proceed)
if ($newFiles -gt $MAX_NEW_FILES) {
    Write-Output "ADVISORY:new_files:${newFiles}>${MAX_NEW_FILES}"
    Write-Warning "📄 Note: $newFiles new files exceeds quickfix limit ($MAX_NEW_FILES). Consider /gbm.lite.request for future similar changes."
    $advisories += "new_files"
}

# =============================================================================
# DIFF-LEVEL SECURITY ADVISORY SCAN (Step 8-sec per quickfix.md template)
# Policy: quickfix_security_gate from constitution (default: warn; never blocks).
# =============================================================================
$securityGateMode = "warn"
# Constitution path: Python first, common.ps1 helper second
$constitutionFile = ""
try {
    . (Join-Path $PSScriptRoot "common.ps1")
    $pyCode = "from pathlib import Path; from gobuildme_cli.core.roots import get_constitution_path; p = get_constitution_path(); print(p if p else '')"
    $constitutionFile = (Invoke-GoBuildMePython -c $pyCode 2>$null | Out-String).Trim()
} catch {}
if (-not $constitutionFile) {
    try {
        $commonPs1 = Join-Path $PSScriptRoot "common.ps1"
        if (Test-Path $commonPs1) { . $commonPs1; $constitutionFile = Get-ConstitutionPath }
    } catch {}
}
if ($constitutionFile -and (Test-Path $constitutionFile)) {
    $constitutionText = Get-Content $constitutionFile -Raw -ErrorAction SilentlyContinue
    if ($constitutionText -match "quickfix_security_gate\s*[:\s]+off") {
        $securityGateMode = "off"
    }
}

$diffSecurityFindings = @()

if ($securityGateMode -ne "off") {
    try {
        $diffContent = git diff $baseRef 2>$null
        if (-not $diffContent) { $diffContent = git diff --cached 2>$null }
    } catch { $diffContent = "" }

    $addedLines = ($diffContent -split "`n") | Where-Object { $_ -match '^\+' -and $_ -notmatch '^\+\+\+' }

    if ($addedLines) {
        $addedText = $addedLines -join "`n"

        # Injection risk — dynamic code execution, shell=True
        $patInj = "eval\s*\(|exec\s*\(|shell" + "=True"
        if ($addedText -imatch $patInj) {
            $diffSecurityFindings += "CRITICAL:injection_risk"
            Write-Host "ADVISORY:diff_security:injection_risk" -ForegroundColor Yellow
            Write-Host "  CRITICAL: Dynamic code execution detected — recommend full workflow (/gbm.request)." -ForegroundColor Yellow
        }

        # Hardcoded secret
        if ($addedText -imatch '(password|secret|token|api_key|apikey|auth_key)\s*=\s*["\x27][^\x27"]{4,}') {
            $diffSecurityFindings += "HIGH:hardcoded_secret"
            Write-Host "ADVISORY:diff_security:hardcoded_secret" -ForegroundColor Yellow
            Write-Host "  HIGH: Potential hardcoded secret detected — use environment variables instead." -ForegroundColor Yellow
        }

        # Auth bypass
        if ($addedText -imatch '(skip_auth|bypass_check|is_admin|ignore_auth)\s*=\s*(true|1|True|TRUE)') {
            $diffSecurityFindings += "HIGH:auth_bypass"
            Write-Host "ADVISORY:diff_security:auth_bypass" -ForegroundColor Yellow
            Write-Host "  HIGH: Auth bypass flag detected — verify this is intentional and test-scoped only." -ForegroundColor Yellow
        }

        # Debug exposure
        if ($addedText -imatch '(debug\s*=\s*(true|True|TRUE|1)|log\s*\(.*password|print\s*\(.*password)') {
            $diffSecurityFindings += "MEDIUM:debug_exposure"
            Write-Host "ADVISORY:diff_security:debug_exposure" -ForegroundColor Yellow
            Write-Host "  MEDIUM: Debug mode or credential in log statement detected." -ForegroundColor Yellow
        }

        # Insecure crypto: deprecated hash functions, unsafe YAML load
        if ($addedText -imatch '(hashlib\.(md5|sha1)\s*\(|MD5\(|SHA1\()' -or $addedText -match 'yaml\.load\s*\([^,)]+\)') {
            $diffSecurityFindings += "MEDIUM:insecure_crypto"
            Write-Host "ADVISORY:diff_security:insecure_crypto" -ForegroundColor Yellow
            Write-Host "  MEDIUM: Deprecated hash or unsafe deserialization detected — use SHA-256+ and yaml.safe_load." -ForegroundColor Yellow
        }
    }

    if ($diffSecurityFindings.Count -eq 0) {
        Write-Output "ADVISORY:diff_security:none"
    } else {
        $advisories += "diff_security"
    }
}

# Get GBM version from manifest for debugging (optional, silent if missing)
$gbmVersion = "unknown"
$manifestPath = ".gobuildme/manifest.json"
if (Test-Path $manifestPath) {
    try {
        $manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json
        if ($manifest.version) { $gbmVersion = $manifest.version }
    } catch { }
}

# All checks passed (or only advisory notes) - exit 0 to proceed
if ($advisories.Count -gt 0) {
    $advisoriesStr = $advisories -join " "
    Write-Output "VALID:files=$fileCount,lines=$totalLines,new=$newFiles,advisories=$advisoriesStr (gbm $gbmVersion)"
} else {
    Write-Output "VALID:files=$fileCount,lines=$totalLines,new=$newFiles (gbm $gbmVersion)"
}
exit 0
