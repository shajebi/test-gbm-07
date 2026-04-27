#!/usr/bin/env pwsh
# Purpose : Validate that architecture documentation exists and contains actual analysis.
# Why     : Ensures architecture docs are comprehensive and not just raw data or stubs.
# How     : Checks for file existence, structure (## headings), content quality, and minimum length.

[CmdletBinding()]
param(
    [switch]$CI
)
$ErrorActionPreference = 'Stop'

try { $repoRoot = (git rev-parse --show-toplevel) } catch { $repoRoot = (Get-Location).Path }
Set-Location $repoRoot

# Source common functions for Get-ArchitectureDirs and Get-GroundingContextPath
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
. "$scriptDir/common.ps1"

# Strict mode detection: -CI switch > CI env var > protected branch
$strict = $false
if ($CI) {
    $strict = $true
}
if (-not $strict) {
    $ciEnv = $env:CI
    if ($ciEnv) {
        $strict = $true
    }
}
if (-not $strict) {
    try {
        $branchName = git rev-parse --abbrev-ref HEAD 2>$null
        if ($branchName -match '^(main|master|develop|dev|staging|production|prod)$') {
            $strict = $true
        }
    } catch {}
}

$errors = 0
$warnings = 0

function Log-Error {
    param([string]$Message)
    Write-Host "ERROR: $Message" -ForegroundColor Red
    $script:errors++
}

function Log-Warning {
    param([string]$Message)
    Write-Host "WARNING: $Message" -ForegroundColor Yellow
    $script:warnings++
}

function Log-Info {
    param([string]$Message)
    Write-Host ("✓ " + $Message) -ForegroundColor Green
}

function Log-Check {
    param([string]$Message)
    Write-Host ("→ " + $Message) -ForegroundColor Cyan
}

$script:gobuildmeCommand = @()
$resolvedPython = Resolve-PythonCmd
if ($resolvedPython) {
    $script:gobuildmeCommand = @($resolvedPython, "-m", "gobuildme_cli")
}

# Check if codebase exists (has code files outside .gobuildme)
# Canonical extension list matching common.sh list_source_extensions()
$hasCodebase = $false
$codeExtensions = @("php", "py", "js", "ts", "java", "go", "rb", "cs", "rs", "kt", "swift", "cpp", "c")
foreach ($ext in $codeExtensions) {
    $codeFiles = Get-ChildItem -Recurse -Filter "*.$ext" -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch "\.gobuildme|node_modules|venv|\.venv|vendor|__pycache__|dist|build|\.git" }
    if ($codeFiles) {
        $hasCodebase = $true
        break
    }
}

if (-not $hasCodebase) {
    Log-Info "New/empty project detected - skipping global architecture validation"
    Log-Info "Architecture documentation not required for projects without existing code"
    exit 0
}

Log-Check "Existing codebase detected - validating architecture documentation..."

# Get architecture directories (monorepo/workspace support)
$archDirs = Get-ArchitectureDirs

if ($archDirs.Count -eq 0) {
    Log-Error "No architecture directories found"
    Log-Error "Run '/gbm.architecture' to create architecture documentation"
    exit 1
}

# Required architecture files
$requiredFiles = @(
    "system-analysis.md",
    "technology-stack.md",
    "security-architecture.md",
    "integration-landscape.md"
)

# Optional architecture files (warnings only)
$optionalFiles = @(
    "component-architecture.md",
    "data-architecture.md"
)

# Conditionally required files: required when hasCodebase is true, optional otherwise
$conditionalRequiredFiles = @(
    "flow-diagrams.md",
    "dependency-graph.md"
)

Log-Check "Validating required architecture documentation files..."

function Validate-File {
    param(
        [string]$FileName,
        [string]$ArchDir,
        [string]$Required  # "required" or "optional"
    )

    $filePath = Join-Path $ArchDir $FileName
    Log-Check "Checking $FileName..."

    # Check file exists
    if (-not (Test-Path $filePath)) {
        if ($Required -eq "required") {
            Log-Error "$FileName not found at $filePath"
        } else {
            Log-Warning "$FileName not found (optional, but recommended)"
        }
        return $false
    }

    # Check file is not empty
    $fileContent = Get-Content $filePath -Raw -ErrorAction SilentlyContinue
    if (-not $fileContent -or $fileContent.Trim().Length -eq 0) {
        Log-Error "$FileName exists but is empty"
        return $false
    }

    # Check minimum line count (at least 50 lines for comprehensive analysis)
    $lineCount = (Get-Content $filePath).Count
    if ($lineCount -lt 50) {
        Log-Warning "$FileName has only $lineCount lines (expected at least 50 for comprehensive analysis)"
    }

    # Check for major sections (## headings)
    $sections = Get-Content $filePath | Where-Object { $_ -match "^## " }
    $sectionCount = ($sections | Measure-Object).Count
    if ($sectionCount -lt 3) {
        Log-Error "$FileName lacks proper structure (found $sectionCount major sections, expected at least 3)"
        return $false
    }

    # Check for placeholder content (case-sensitive: only flags markers like TODO, FIXME, not prose "placeholder")
    if ($fileContent -cmatch "TODO|PLACEHOLDER|FILL THIS IN|XXX|FIXME") {
        Log-Warning "$FileName contains placeholder content (TODO/PLACEHOLDER/FIXME markers)"
    }

    # Check for raw data indicators (shouldn't be present in analysis files)
    if ($fileContent -match "^### Raw Data|^## Raw Data Collection") {
        Log-Error "$FileName appears to contain raw data instead of analysis"
        Log-Error "This file should contain YOUR architectural analysis, not raw script output"
        return $false
    }

    # File-specific validation
    switch ($FileName) {
        "system-analysis.md" {
            # Should contain architectural style/pattern analysis
            if (-not ($fileContent -match "(?i)architecture|pattern|style|design")) {
                Log-Warning "$FileName should contain architectural style and pattern analysis"
            }
        }
        "technology-stack.md" {
            # Should contain technology decisions and rationale
            if (-not ($fileContent -match "(?i)framework|library|database|technology")) {
                Log-Warning "$FileName should document technology stack and decisions"
            }
        }
        "security-architecture.md" {
            # Should contain security patterns and mechanisms
            if (-not ($fileContent -match "(?i)authentication|authorization|security|encryption")) {
                Log-Warning "$FileName should document security patterns and mechanisms"
            }
        }
        "integration-landscape.md" {
            # Should contain integration points and protocols
            if (-not ($fileContent -match "(?i)integration|api|service|endpoint")) {
                Log-Warning "$FileName should document integration points and protocols"
            }
        }
    }

    Log-Info "$FileName validated successfully ($lineCount lines, $sectionCount sections)"
    return $true
}

# ---------------------------------------------------------------------------
# New validation functions for citation/diagram/module checks
# ---------------------------------------------------------------------------

function Test-FileReferences {
    param([string]$ArchDir)

    Log-Check "Validating file references in architecture docs..."
    $refErrors = 0
    $refCount = 0
    $bareCount = 0
    $runtimeWarnings = 0

    # Build file index once for suffix-match lookups (avoids per-reference full-tree scans)
    $fileIndex = Get-ChildItem -Path $script:repoRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]|[\\/]node_modules[\\/]|[\\/]__pycache__[\\/]|[\\/]\.venv[\\/]' } |
        ForEach-Object { $_.FullName }

    $docs = Get-ChildItem -Path $ArchDir -Filter "*.md" -Recurse -ErrorAction SilentlyContinue
    foreach ($doc in $docs) {
        if ($doc.Name -eq "data-collection.md") { continue }
        $content = Get-Content $doc.FullName -Raw -ErrorAction SilentlyContinue
        if (-not $content) { continue }

        # Strip code-fenced blocks (``` ... ```) to only validate prose citations.
        # Tree diagrams and config examples inside code blocks cause false positives.
        $proseLines = @()
        $inCodeBlock = $false
        foreach ($line in $content -split "`n") {
            if ($line -match '^\s*```') {
                $inCodeBlock = -not $inCodeBlock
                continue
            }
            if (-not $inCodeBlock) { $proseLines += $line }
        }
        $proseContent = $proseLines -join "`n"

        # Regex requires word char before dot to prevent false positives like /.go from /.gobuildme/
        $refMatches = [regex]::Matches($proseContent, '[a-zA-Z0-9_/.@-]*[a-zA-Z0-9_]\.(tsx|jsx|json|toml|ya?ml|py|js|ts|go|java|rb|rs|php|ini|md)(:[a-zA-Z0-9_./@-]+)?')
        foreach ($m in $refMatches) {
            $refMatch = $m.Value
            $filePath = $refMatch -replace ':[a-zA-Z0-9_./@-]+$', ''
            if ($filePath -match '^https?://|^[0-9]+\.[0-9]+') { continue }
            # Bare filenames: check repo root, then unique match via file index
            if ($filePath -notmatch '/') {
                $rootPath = Join-Path $script:repoRoot $filePath
                if (Test-Path $rootPath) {
                    $refCount++
                    continue
                }
                # Check file index for unique match
                $matchCount = ($fileIndex | Where-Object { $_ -like "*/$filePath" -or $_ -like "*\$filePath" }).Count
                if ($matchCount -eq 1) {
                    # Uniquely resolvable bare filename — accept but advise full path
                    $refCount++
                    $bareCount++
                    if ($script:strict) {
                        Log-Warning "Bare filename citation in $($doc.Name): $refMatch (resolvable, but use path/to/$filePath for code-as-truth compliance)"
                    }
                    continue
                }
                if ($script:strict) {
                    Log-Error "Bare filename citation in $($doc.Name): $refMatch (use path/to/$filePath for code-as-truth compliance)"
                    $refErrors++
                } else {
                    Log-Warning "Bare filename citation in $($doc.Name): $refMatch (use path/to/$filePath for code-as-truth compliance)"
                }
                $bareCount++
                continue
            }

            $refCount++
            $found = $false
            # Check multiple search paths: repo root, absolute, arch-dir-relative, .gobuildme-relative
            foreach ($base in @($script:repoRoot, $ArchDir, (Join-Path $script:repoRoot ".gobuildme"))) {
                if (Test-Path (Join-Path $base $filePath)) { $found = $true; break }
            }
            if (-not $found -and (Test-Path $filePath)) { $found = $true }
            # Suffix match via pre-built file index (avoids per-ref full-tree scans)
            if (-not $found) {
                $suffixMatch = $fileIndex | Where-Object { $_ -like "*/$filePath" -or $_ -like "*\$filePath" } | Select-Object -First 1
                if ($suffixMatch) { $found = $true }
            }
            # .gobuildme/ paths may reference installation artifacts (target project files)
            if (-not $found -and $filePath -match '^\.gobuildme/') {
                $stripped = $filePath -replace '^\.gobuildme/', ''
                $templatePath = Join-Path $script:repoRoot "templates/$stripped"
                if (Test-Path $templatePath) { $found = $true }
                if (-not $found) {
                    $suffixMatch = $fileIndex | Where-Object { $_ -like "*/$stripped" -or $_ -like "*\$stripped" } | Select-Object -First 1
                    if ($suffixMatch) { $found = $true }
                }
            }

            if (-not $found) {
                # Known .gobuildme/ runtime artifacts (generated by gobuildme init in
                # target projects, not present in source repo). Only specific paths
                # qualify — arbitrary .gobuildme/ refs are still validated normally.
                if ($filePath -match '^\.gobuildme/(manifest\.json|skills-registry\.json|config\.yaml|config/personas\.yaml|policies/constitution\.md|memory/constitution\.md|metadata/|specs/|personas/|scripts/(bash|powershell)/|gobuildme-docs/)') {
                    Log-Warning "Unverifiable runtime artifact in $($doc.Name): $refMatch (not in source repo)"
                    $runtimeWarnings++
                } elseif ($script:strict) {
                    Log-Error "Broken file reference in $($doc.Name): $refMatch (file not found)"
                    $refErrors++
                } else {
                    Log-Warning "Broken file reference in $($doc.Name): $refMatch (file not found)"
                    $refErrors++
                }
            }
        }
    }

    if ($refCount -eq 0 -and $bareCount -eq 0) {
        Log-Info "No file references found to validate"
    } else {
        if ($refErrors -eq 0 -and $runtimeWarnings -eq 0) {
            Log-Info "All $refCount file references validated successfully"
        } elseif ($refErrors -eq 0) {
            Log-Info "$refCount file references validated ($runtimeWarnings runtime artifact warning(s))"
        }
        if ($bareCount -gt 0) {
            Log-Info "$bareCount bare filename citation(s) flagged for code-as-truth compliance"
        }
    }
}

function Test-ModuleArchitecture {
    param([string]$ArchDir)

    $moduleDir = Join-Path $ArchDir "module-architecture"
    if (-not (Test-Path $moduleDir -PathType Container)) { return }

    Log-Check "Validating module architecture docs..."

    $docs = Get-ChildItem -Path $moduleDir -Filter "*.md" -ErrorAction SilentlyContinue
    foreach ($doc in $docs) {
        $content = Get-Content $doc.FullName -Raw -ErrorAction SilentlyContinue
        if (-not $content) { continue }

        $modulePath = ""
        if ($content -match 'module_path:\s*(.+)') {
            $modulePath = $matches[1].Trim()
        }

        if (-not $modulePath) {
            Log-Error "Module doc $($doc.Name) missing required 'module_path:' metadata"
            continue
        }

        $fullModulePath = Join-Path $script:repoRoot $modulePath
        if (-not (Test-Path $fullModulePath -PathType Container) -and -not (Test-Path $modulePath -PathType Container)) {
            Log-Error "Module doc $($doc.Name) references non-existent directory: $modulePath"
        } else {
            Log-Info "Module doc $($doc.Name) → $modulePath (verified)"
        }
    }
}

function Test-DiagramNodes {
    param([string]$ArchDir)

    Log-Check "Validating Mermaid diagram node references..."
    $nodeErrors = 0
    $nodeCount = 0
    $bareCount = 0

    # Build file index once for suffix-match lookups (avoids per-reference full-tree scans)
    $fileIndex = Get-ChildItem -Path $script:repoRoot -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -notmatch '[\\/]\.git[\\/]|[\\/]node_modules[\\/]|[\\/]__pycache__[\\/]|[\\/]\.venv[\\/]' } |
        ForEach-Object { $_.FullName }

    $docs = Get-ChildItem -Path $ArchDir -Filter "*.md" -Recurse -ErrorAction SilentlyContinue
    foreach ($doc in $docs) {
        $content = Get-Content $doc.FullName -ErrorAction SilentlyContinue
        $inMermaid = $false

        foreach ($line in $content) {
            if ($line -match '```mermaid') { $inMermaid = $true; continue }
            if ($inMermaid -and $line -match '```') { $inMermaid = $false; continue }
            if ($inMermaid) {
                # Regex requires word char before dot to prevent false positives
                $nodeMatches = [regex]::Matches($line, '[a-zA-Z0-9_/.@-]*[a-zA-Z0-9_]\.(tsx|jsx|json|toml|ya?ml|py|js|ts|go|java|rb|rs|php|md)(:[a-zA-Z0-9_./@-]+)?')
                foreach ($m in $nodeMatches) {
                    $nodeRef = $m.Value
                    $filePath = $nodeRef -replace ':[a-zA-Z0-9_./@-]+$', ''
                    if ($filePath -match '^https?://|^[0-9]+\.[0-9]+') { continue }
                    # Bare filenames in diagrams: check repo root, then unique match
                    if ($filePath -notmatch '/') {
                        $rootPath = Join-Path $script:repoRoot $filePath
                        if (Test-Path $rootPath) {
                            $nodeCount++
                            continue
                        }
                        $matchCount = ($fileIndex | Where-Object { $_ -like "*/$filePath" -or $_ -like "*\$filePath" }).Count
                        if ($matchCount -eq 1) {
                            $nodeCount++
                            $bareCount++
                            if ($script:strict) {
                                Log-Warning "Bare filename in diagram node $($doc.Name): $nodeRef (resolvable, but use path/to/$filePath)"
                            }
                            continue
                        }
                        if ($script:strict) {
                            Log-Error "Bare filename in diagram node $($doc.Name): $nodeRef (use path/to/$filePath)"
                            $nodeErrors++
                        } else {
                            Log-Warning "Bare filename in diagram node $($doc.Name): $nodeRef (use path/to/$filePath)"
                        }
                        $bareCount++
                        continue
                    }

                    $nodeCount++
                    $found = $false
                    foreach ($base in @($script:repoRoot, $ArchDir, (Join-Path $script:repoRoot ".gobuildme"))) {
                        if (Test-Path (Join-Path $base $filePath)) { $found = $true; break }
                    }
                    if (-not $found -and (Test-Path $filePath)) { $found = $true }
                    # Suffix match via pre-built file index
                    if (-not $found) {
                        $suffixMatch = $fileIndex | Where-Object { $_ -like "*/$filePath" -or $_ -like "*\$filePath" } | Select-Object -First 1
                        if ($suffixMatch) { $found = $true }
                    }

                    if (-not $found) {
                        # Known runtime artifacts — same allowlist as prose refs
                        if ($filePath -match '^\.gobuildme/(manifest\.json|skills-registry\.json|config\.yaml|config/personas\.yaml|policies/constitution\.md|memory/constitution\.md|metadata/|specs/|personas/|scripts/(bash|powershell)/|gobuildme-docs/)') {
                            Log-Warning "Unverifiable runtime artifact in diagram $($doc.Name): $nodeRef (not in source repo)"
                        } elseif ($script:strict) {
                            Log-Error "Broken diagram node in $($doc.Name): $nodeRef (file not found)"
                            $nodeErrors++
                        } else {
                            Log-Warning "Broken diagram node in $($doc.Name): $nodeRef (file not found)"
                            $nodeErrors++
                        }
                    }
                }
            }
        }
    }

    if ($nodeCount -eq 0 -and $bareCount -eq 0) {
        Log-Info "No diagram node references found to validate"
    } else {
        if ($nodeCount -gt 0 -and $nodeErrors -eq 0) {
            Log-Info "All $nodeCount diagram node references validated successfully"
        }
        if ($bareCount -gt 0) {
            Log-Info "$bareCount bare filename(s) in diagram nodes flagged for compliance"
        }
    }
}

function Test-RetrievalArtifacts {
    param([string]$ArchDir)

    $metaPath = Join-Path $ArchDir ".architecture-meta.yaml"
    $retrievalExpected = $false
    if (Test-Path (Join-Path $ArchDir "architecture-index.json")) {
        $retrievalExpected = $true
    } elseif (Test-Path (Join-Path $ArchDir "dimensions")) {
        $retrievalExpected = $true
    } elseif (Test-Path $metaPath) {
        $metaContent = Get-Content $metaPath -Raw -ErrorAction SilentlyContinue
        if ($metaContent -match '(?m)^\s*-\s*(architecture-index\.json|dimensions/)\s*$') {
            $retrievalExpected = $true
        }
    }

    if (-not $retrievalExpected) {
        Log-Info "Skipping retrieval artifact validation for $ArchDir (artifacts not expected yet)"
        return
    }

    if ($script:gobuildmeCommand.Count -eq 0) {
        Log-Warning "Skipping retrieval artifact validation for $ArchDir (no gobuildme or python entrypoint found)"
        return
    }

    Log-Check "Validating retrieval artifacts in: $ArchDir"

    $cmd = @($script:gobuildmeCommand + @("architecture", "build-retrieval", "--output-dir", $ArchDir, "--validate-only", "--json"))
    if ($script:strict) {
        $cmd += "--strict"
    }

    $output = & $cmd[0] $cmd[1..($cmd.Count - 1)] 2>&1
    $exitCode = $LASTEXITCODE
    $outputText = ($output | Out-String)

    if ($exitCode -ne 0) {
        Log-Error "Retrieval artifact validation failed for $ArchDir"
        if ($outputText) {
            Write-Host $outputText
        }
        return
    }

    if ($outputText -match '"status"\s*:\s*"warning"') {
        Log-Warning "Retrieval artifact validation reported warnings for $ArchDir"
    } else {
        Log-Info "Retrieval artifacts validated successfully"
    }
}

# Validate each architecture directory (module-level, then workspace-level)
# Track seen files to avoid double-counting errors across directories
$seenFiles = @()

foreach ($archDir in $archDirs) {
    Log-Check "Validating architecture docs in: $archDir"

    # Validate required files
    foreach ($file in $requiredFiles) {
        # Skip if already validated in previous directory (module-level wins)
        if ($seenFiles -contains $file) {
            continue
        }

        Validate-File -FileName $file -ArchDir $archDir -Required "required" | Out-Null

        # Mark file as seen if it exists (even if validation failed)
        $filePath = Join-Path $archDir $file
        if (Test-Path $filePath) {
            $seenFiles += $file
        }
    }

    # Validate optional files
    foreach ($file in $optionalFiles) {
        # Skip if already validated in previous directory
        if ($seenFiles -contains $file) {
            continue
        }

        Validate-File -FileName $file -ArchDir $archDir -Required "optional" | Out-Null

        # Mark file as seen if it exists
        $filePath = Join-Path $archDir $file
        if (Test-Path $filePath) {
            $seenFiles += $file
        }
    }

    # Check for data-collection.md (should exist but shouldn't be the only file)
    $dataCollectionPath = Join-Path $archDir "data-collection.md"
    if (Test-Path $dataCollectionPath) {
        Log-Info "data-collection.md found (raw data from scripts)"

        # Count actual analysis files (not including data-collection.md)
        $analysisFileCount = 0
        foreach ($file in $requiredFiles) {
            $filePath = Join-Path $archDir $file
            if (Test-Path $filePath) {
                $analysisFileCount++
            }
        }

        if ($analysisFileCount -eq 0) {
            Log-Error "Only data-collection.md found - AI agent must create actual analysis files"
            Log-Error "The shell scripts create data-collection.md with RAW DATA only"
            Log-Error "YOU (AI Agent) must analyze raw data and CREATE comprehensive architecture files"
        }
    }

    # Validate conditionally required files (required when hasCodebase AND meta.yaml lists them)
    # Only required when architecture was generated with templates that produce them.
    # Check: meta.yaml must exist AND list the file in its documents section.
    $metaPath = Join-Path $archDir ".architecture-meta.yaml"
    $metaContent = if (Test-Path $metaPath) { Get-Content $metaPath -Raw -ErrorAction SilentlyContinue } else { "" }

    foreach ($file in $conditionalRequiredFiles) {
        if ($seenFiles -contains $file) { continue }
        $metaListsFile = $hasCodebase -and $metaContent -and ($metaContent -match [regex]::Escape($file))
        if ($metaListsFile) {
            Validate-File -FileName $file -ArchDir $archDir -Required "required" | Out-Null
        } else {
            Validate-File -FileName $file -ArchDir $archDir -Required "optional" | Out-Null
        }
        $filePath = Join-Path $archDir $file
        if (Test-Path $filePath) { $seenFiles += $file }
    }

    # Run citation and diagram validation on this architecture directory
    Test-FileReferences -ArchDir $archDir
    Test-ModuleArchitecture -ArchDir $archDir
    Test-DiagramNodes -ArchDir $archDir
    Test-RetrievalArtifacts -ArchDir $archDir
}

# Validate grounding context
Log-Check "Validating grounding context..."

# Detect workflow mode for appropriate gating
$currentBranch = ""
try { $currentBranch = git rev-parse --abbrev-ref HEAD 2>$null } catch { }
$mode = "full"  # default to full workflow

if ($currentBranch) {
    # Get feature directory from current branch
    try {
        $featureDir = Get-FeatureDir -BranchName $currentBranch -ErrorAction SilentlyContinue
        if ($featureDir) {
            $modeResolver = Join-Path $PSScriptRoot "get-feature-mode.ps1"
            if (Test-Path $modeResolver) {
                $detectedMode = & $modeResolver -FeatureDir $featureDir 2>$null
                if ($detectedMode -in @("full", "lite", "quickfix")) {
                    $mode = $detectedMode
                }
            }
        }
    } catch {
        # Feature dir detection failed - use default full mode
    }
}

$groundingContextPath = Get-GroundingContextPath
if (-not $groundingContextPath) {
    if ($mode -eq "quickfix") {
        # SOFT GATE for quickfix only - strict-lite keeps the full grounding requirement
        Log-Warning "Grounding context not found - patterns/complexity validation limited"
        Log-Info "Consider running /gbm.architecture for better guidance"
        # Early return - skip content validation
        if ($errors -gt 0) {
            Write-Host ""
            Write-Host "================================"
            Write-Host "Architecture Documentation Validation Summary"
            Write-Host "================================"
            Write-Host "Errors: $errors"
            Write-Host "Warnings: $warnings"
            Write-Host ""
            Log-Error "Architecture documentation validation failed ($errors error(s), $warnings warning(s))"
            exit 1
        }
        Write-Host ""
        Write-Host "================================"
        Write-Host "Architecture Documentation Validation Summary"
        Write-Host "================================"
        Write-Host "Errors: $errors"
        Write-Host "Warnings: $warnings"
        Write-Host ""
        Log-Info "Architecture validation passed (quickfix mode - grounding optional)"
        exit 0
    } else {
        # HARD GATE for full and strict-lite workflows - block
        Log-Error "Missing grounding context. Run /gbm.architecture to create grounding-context.md"
    }
} else {
    Log-Info "Grounding context found: $groundingContextPath"

    # Validate required sections exist with HARD enforcement
    $requiredSubstantiveSections = @(
        "Existing Patterns We Must Follow",
        "Design Decisions We Must Respect",
        "Complexity Baselines"
    )

    $optionalSections = @(
        "Non-Patterns",
        "External References"
    )

    $groundingContent = Get-Content $groundingContextPath -Raw

    # Check all required sections exist
    foreach ($section in $requiredSubstantiveSections) {
        if (-not ($groundingContent -match "## .*$section")) {
            Log-Error "Grounding context missing REQUIRED section: $section"
        }
    }

    # Validate content quality for REQUIRED substantive sections
    # These sections MUST have actual content - no None/N/A escape hatch
    foreach ($section in $requiredSubstantiveSections) {
        # Extract section content (lines between this heading and next ## heading)
        $pattern = "(?ms)## .*$section.*?\n(.*?)(?=\n## |\z)"
        if ($groundingContent -match $pattern) {
            $sectionContent = $matches[1].Trim()
            $lineCount = ($sectionContent -split "`n" | Where-Object { $_.Trim() -ne "" }).Count

            # HARD GATE: MUST have substantive content (≥3 non-blank lines)
            if ($lineCount -lt 3) {
                Log-Error "Section '$section' is REQUIRED and must have substantive content (≥3 non-blank lines)"
                Log-Error "This is a HARD GATE - grounding context requires actual patterns/decisions/baselines"
            }
        }
    }

    # Validate optional sections (None/N/A allowed)
    foreach ($section in $optionalSections) {
        if (-not ($groundingContent -match "## .*$section")) {
            # Optional section missing entirely - that's OK
            continue
        }

        # Extract section content
        $pattern = "(?ms)## .*$section.*?\n(.*?)(?=\n## |\z)"
        if ($groundingContent -match $pattern) {
            $sectionContent = $matches[1].Trim()

            # Check for explicit "None/N/A" indicator (acceptable for optional sections)
            if ($sectionContent -match "(?i)none|n/a|not applicable") {
                Log-Info "Section '$section' explicitly marked as None/N/A - acceptable for optional section"
                continue
            }

            # If not marked None, recommend adding content
            $lineCount = ($sectionContent -split "`n" | Where-Object { $_.Trim() -ne "" }).Count
            if ($lineCount -lt 3) {
                Log-Warning "Optional section '$section' is empty - consider adding 'None' or substantive content"
            }
        }
    }

    Log-Info "Grounding context validation passed"
}

# Summary
Write-Host ""
Write-Host "================================"
Write-Host "Architecture Documentation Validation Summary"
Write-Host "================================"
Write-Host "Errors: $errors"
Write-Host "Warnings: $warnings"
Write-Host ""

if ($errors -gt 0) {
    Log-Error "Architecture documentation validation failed ($errors error(s), $warnings warning(s))"
    Write-Host ""
    Write-Host "Required Actions:"
    Write-Host "1. Run '/gbm.architecture' to create or update architecture documentation"
    Write-Host "2. Ensure all required files contain comprehensive analysis (not just raw data)"
    Write-Host "3. Verify each file has proper structure with major sections (## headings)"
    Write-Host "4. Confirm files are comprehensive (at least 50 lines with meaningful content)"
    exit 1
} elseif ($warnings -gt 0) {
    Log-Warning "Architecture documentation validation passed with warnings ($warnings warning(s))"
    Write-Host ""
    Write-Host "Recommendations:"
    Write-Host "- Address warnings to improve documentation quality"
    Write-Host "- Remove placeholder content (TODO/FIXME markers)"
    Write-Host "- Add more detail to files with fewer than 50 lines"
    exit 0
} else {
    Log-Info "Architecture documentation validation passed successfully!"
    Write-Host ""
    Write-Host "All required architecture documentation files exist and contain comprehensive analysis."
    exit 0
}
