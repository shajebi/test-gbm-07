#!/usr/bin/env pwsh
# Purpose : Deterministic locale compliance validator for D32.
# Why     : Checks translation key existence, content hashes, and wiring
#           against the D32 JSON companion. Reports violations; caller
#           decides gate behavior (block/warn/off).
# Exit codes:
#   0 = all checks passed (or no D32 data / no locale-sensitive changes)
#   1 = violations found
#   2 = inconclusive (e.g., cannot determine merge base)

[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

$repoRoot = git rev-parse --show-toplevel 2>$null
if (-not $repoRoot) { $repoRoot = Get-Location }

# Load common.ps1 for helpers
$commonLoaded = $false
try {
    . "$PSScriptRoot/common.ps1"
    $commonLoaded = $true
} catch { }

# Resolve D32 JSON companion
$localeJson = $null
if ($commonLoaded -and (Get-Command Get-ArchitectureDirs -ErrorAction SilentlyContinue)) {
    $archDirs = @(Get-ArchitectureDirs 2>$null)
    foreach ($archDir in $archDirs) {
        if (-not $archDir) { continue }
        $candidate = Join-Path $archDir "dimensions/32-regional-locale-compliance.json"
        if (Test-Path $candidate) {
            $localeJson = $candidate
            break
        }
    }
}
if (-not $localeJson) {
    $fallback = Join-Path $repoRoot ".gobuildme/docs/technical/architecture/dimensions/32-regional-locale-compliance.json"
    if (Test-Path $fallback) { $localeJson = $fallback }
}

if (-not $localeJson) {
    Write-Host "D32 JSON companion not found - skipping locale compliance validation"
    exit 0
}

# Resolve merge base
$defaultBranch = "main"
if ($commonLoaded -and (Get-Command Get-BaseBranch -ErrorAction SilentlyContinue)) {
    try { $defaultBranch = Get-BaseBranch 2>$null } catch { }
}

$mergeBase = $null
try {
    $mergeBase = git merge-base "origin/$defaultBranch" HEAD 2>$null
} catch { }
if (-not $mergeBase) {
    try { $mergeBase = git merge-base $defaultBranch HEAD 2>$null } catch { }
}
if (-not $mergeBase) {
    Write-Host "INCONCLUSIVE: cannot determine merge base for locale compliance check"
    exit 2
}

# Get changed files
$changedFiles = (git diff --name-only "$mergeBase..HEAD" 2>$null) -split "`n" | Where-Object { $_.Trim() }
if (-not $changedFiles -or $changedFiles.Count -eq 0) {
    Write-Host "No changed files - locale compliance check passed"
    exit 0
}

# Parse D32 JSON
$data = Get-Content $localeJson -Raw | ConvertFrom-Json
$requirements = $data.requirements
if (-not $requirements -or $requirements.Count -eq 0) {
    Write-Host "No authoritative requirements - locale compliance check passed"
    exit 0
}

# Collect locale-sensitive patterns — handles both mapping and bare string entries
$triggerPatterns = @()
foreach ($lsp in $data.locale_sensitive_paths) {
    if ($lsp -is [string]) {
        $triggerPatterns += $lsp
    } elseif ($lsp.file_patterns) {
        $triggerPatterns += @($lsp.file_patterns)
    } elseif ($lsp.pattern) {
        $triggerPatterns += @($lsp.pattern)
    }
}
foreach ($req in $requirements) {
    if ($req.resource_files) { $triggerPatterns += @($req.resource_files) }
    if ($req.implementation_files) { $triggerPatterns += @($req.implementation_files) }
}
$triggerPatterns = @($triggerPatterns | Where-Object { $_ -ne $null -and $_ -ne '' })

# Check if changed files match locale-sensitive patterns
# -like handles * but not ** for recursive; use fnmatch-style: replace ** with *
$localeFilesChanged = $false
foreach ($cf in $changedFiles) {
    foreach ($pat in $triggerPatterns) {
        # PowerShell -like does not support ** — convert to single * for recursive match
        $likePat = $pat -replace '\*\*', '*'
        if ($cf -like $likePat) {
            $localeFilesChanged = $true
            break
        }
    }
    if ($localeFilesChanged) { break }
}

if (-not $localeFilesChanged) {
    Write-Host "No locale-sensitive files changed - locale compliance check passed"
    exit 0
}

# Validate block-level requirements
$violations = @()

foreach ($req in $requirements) {
    if ($req.enforcement -ne "block") { continue }

    $reqId = $req.id
    $locale = $req.locale
    $keys = $req.keys
    $implFiles = $req.implementation_files
    $resFiles = $req.resource_files

    # Resolve repo-relative file patterns (e.g., "src/pages/homepage/it-IT*")
    # Patterns from D32 JSON are repo-relative paths with optional glob wildcards
    function Resolve-Patterns($patterns) {
        $result = @()
        foreach ($pat in $patterns) {
            # Convert repo-relative pattern to absolute and resolve
            $absPat = Join-Path $repoRoot $pat
            # Use Resolve-Path for wildcard expansion (handles * and **)
            try {
                $resolved = Resolve-Path -Path $absPat -ErrorAction SilentlyContinue 2>$null
                if ($resolved) {
                    foreach ($r in $resolved) {
                        $item = Get-Item $r.Path -ErrorAction SilentlyContinue
                        if ($item -and -not $item.PSIsContainer) {
                            $result += $item
                        }
                    }
                }
            } catch { }
            # Also try Get-ChildItem for ** patterns (recursive)
            # e.g., "src/pages/**/it-IT*" → search from "src/pages" with filter "it-IT*"
            if ($pat -match '\*\*') {
                # Split on ** to get the concrete prefix dir and the leaf filter
                $parts = $pat -split '\*\*', 2
                $prefixRel = $parts[0].TrimEnd('/', '\')
                $suffixPart = if ($parts.Length -gt 1) { $parts[1].TrimStart('/', '\') } else { '*' }
                if (-not $suffixPart) { $suffixPart = '*' }
                $searchRoot = if ($prefixRel) { Join-Path $repoRoot $prefixRel } else { $repoRoot }
                if (Test-Path $searchRoot) {
                    $deepMatches = Get-ChildItem -Path $searchRoot -Filter $suffixPart -Recurse -File -ErrorAction SilentlyContinue 2>$null
                    if ($deepMatches) { $result += $deepMatches }
                }
            }
        }
        return $result
    }

    $resolvedRes = Resolve-Patterns $resFiles
    $resolvedImpl = Resolve-Patterns $implFiles

    foreach ($keyEntry in $keys) {
        $tkey = $keyEntry.translation_key
        $aliases = if ($keyEntry.aliases -is [array]) { @($keyEntry.aliases | Where-Object { $_ -ne $null -and $_ -ne '' }) } else { @() }
        $expectedHash = $keyEntry.text_hash

        # Check 1: key exists in resource files
        $keyFound = $false
        $keyValue = $null
        foreach ($rf in $resolvedRes) {
            $content = Get-Content $rf.FullName -Raw -ErrorAction SilentlyContinue
            if ($content -and $content.Contains($tkey)) {
                $keyFound = $true
                # Try to extract value — handles JSON ("key": "value"), YAML (key: "value"), and properties (key=value)
                $escapedKey = [regex]::Escape($tkey)
                $pattern = '["\u0027]?' + $escapedKey + '["\u0027]?\s*[:=]\s*["\u0027](.+?)["\u0027]'
                $m = [regex]::Match($content, $pattern)
                if ($m.Success) { $keyValue = $m.Groups[1].Value }
                break
            }
        }

        if (-not $keyFound) {
            $violations += "$reqId|$locale|CRITICAL|Translation key '$tkey' not found in resource files"
            continue
        }

        # Check 2: content hash
        if ($expectedHash -and $keyValue) {
            $normalized = ($keyValue.ToLower() -replace '\s+', ' ').Trim()
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($normalized)
            $sha = [System.Security.Cryptography.SHA256]::Create()
            $hash = "sha256:" + [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace("-", "").ToLower()
            if ($hash -ne $expectedHash) {
                $violations += "$reqId|$locale|CRITICAL|Content hash mismatch for '$tkey'"
            }
        }

        # Check 3: key or aliases referenced in implementation files
        $keyReferenced = $false
        $searchTerms = @($tkey) + $aliases | Where-Object { $_ -ne $null -and $_ -ne '' }
        foreach ($impl in $resolvedImpl) {
            $implContent = Get-Content $impl.FullName -Raw -ErrorAction SilentlyContinue
            if ($implContent) {
                foreach ($term in $searchTerms) {
                    if ($term -and $implContent.Contains($term)) {
                        $keyReferenced = $true
                        break
                    }
                }
            }
            if ($keyReferenced) { break }
        }

        if (-not $keyReferenced) {
            $violations += "$reqId|$locale|CRITICAL|Translation key '$tkey' not referenced in implementation files"
        }
    }
}

if ($violations.Count -gt 0) {
    Write-Host "Locale compliance violations found:"
    foreach ($v in $violations) {
        Write-Host "  $v"
    }
    exit 1
} else {
    Write-Host "Locale compliance check passed."
    exit 0
}
