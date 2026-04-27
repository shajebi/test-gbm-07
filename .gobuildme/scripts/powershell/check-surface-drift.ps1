# Purpose : Audit command/skill surfaces for drift against the installed template set.
# Why     : Prevents push with stale, missing, or orphaned command files that break
#           the agent's workflow surface after a partial upgrade or manual deletion.
# How     : Compares expected gbm.* files (derived from .gobuildme/templates/commands/)
#           against actual files in the agent's command directory.  Also checks
#           manifest version against installed GBM version to surface staleness.
# Exit    : 0 = no blocking drift; 1 = blocking drift detected.
#
# Usage:
#   .\check-surface-drift.ps1 [-ProjectRoot <path>] [-Json] [-WarnOnly]
#
# Parameters:
#   -ProjectRoot <path>  Root of the target project (default: CWD)
#   -Json                Emit machine-readable JSON summary to stdout
#   -WarnOnly            Treat all findings as warnings (non-blocking); useful in CI

param(
    [string]$ProjectRoot = (Get-Location).Path,
    [switch]$Json,
    [switch]$WarnOnly
)

$ErrorActionPreference = "Stop"

$CommonPath = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $CommonPath) { . $CommonPath }

$ConfigPath    = Join-Path $ProjectRoot ".gobuildme" "config.yaml"
$ManifestPath  = Join-Path $ProjectRoot ".gobuildme" "manifest.json"
$TemplatesDir  = Join-Path $ProjectRoot ".gobuildme" "templates" "commands"
$Fail          = $false
$MissingFiles  = @()
$OrphanFiles   = @()
$StaleItems    = @()
$Agent         = ""
$ManifestVersion = ""

# ── Capability registry ───────────────────────────────────────────────────────
$CapabilityRegistry = @{
    "auggie"       = @{ CommandDir = ".augment/commands/";   Format = "md" }
    "claude"       = @{ CommandDir = ".claude/commands/";    Format = "md" }
    "codex"        = @{ CommandDir = ".codex/prompts/";      Format = "md" }
    "copilot"      = @{ CommandDir = ".github/prompts/";     Format = "md" }
    "cursor"       = @{ CommandDir = ".cursor/commands/";    Format = "md" }
    "cursor-agent" = @{ CommandDir = ".cursor/commands/";    Format = "md" }
    "gemini"       = @{ CommandDir = ".gemini/commands/";    Format = "toml" }
    "kilocode"     = @{ CommandDir = ".kilocode/workflows/"; Format = "md" }
    "opencode"     = @{ CommandDir = ".opencode/command/";   Format = "md" }
    "q"            = @{ CommandDir = ".amazonq/prompts/";    Format = "md" }
    "qwen"         = @{ CommandDir = ".qwen/commands/";      Format = "toml" }
    "roo"          = @{ CommandDir = ".roo/commands/";       Format = "md" }
    "windsurf"     = @{ CommandDir = ".windsurf/workflows/"; Format = "md" }
}

function Write-Pass($msg)  { if (-not $Json) { Write-Host "  ✅ $msg" -ForegroundColor Green } }
function Write-Warn($msg)  { if (-not $Json) { Write-Host "  ⚠️  $msg" -ForegroundColor Yellow } }
function Write-Err($msg) {
    if (-not $Json) { Write-Host "  ❌ $msg" -ForegroundColor Red }
    if (-not $WarnOnly) { $script:Fail = $true }
}

# ── Step 1: Validate prerequisites ───────────────────────────────────────────
if (-not (Test-Path $ManifestPath)) {
    $msg = "manifest.json not found at $ManifestPath — run 'gobuildme init' first"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"missing`":[],`"orphans`":[],`"stale`":[],`"errors`":[`"$msg`"]}"
    } else {
        Write-Host "❌ $msg" -ForegroundColor Red
    }
    exit 1
}

if (-not (Test-Path $TemplatesDir)) {
    $msg = "templates/commands/ directory not found — installation may be incomplete"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"missing`":[],`"orphans`":[],`"stale`":[],`"errors`":[`"$msg`"]}"
    } else {
        Write-Host "❌ $msg" -ForegroundColor Red
    }
    exit 1
}

# ── Step 2: Read agent and determine command directory ────────────────────────
try {
    if (Get-Command Read-ConfigYamlSectionValue -ErrorAction SilentlyContinue) {
        $Agent = Read-ConfigYamlSectionValue -ConfigPath $ConfigPath -Section "agent" -Key "id"
    }
    if (Test-Path $ManifestPath) {
        $Manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
        if ([string]::IsNullOrEmpty($Agent)) { $Agent = $Manifest.agent }
        $ManifestVersion = $Manifest.version
    }
} catch {
    Write-Err "Failed to parse config.yaml/manifest.json: $_"
    exit 1
}

if ([string]::IsNullOrEmpty($Agent)) {
    Write-Err "Could not read agent from config.yaml or legacy manifest.json"
    exit 1
}

if (-not $CapabilityRegistry.ContainsKey($Agent)) {
    Write-Warn "Agent '$Agent' not in capability registry — skipping drift check"
    if ($Json) {
        Write-Output "{`"status`":`"PASS`",`"missing`":[],`"orphans`":[],`"stale`":[],`"errors`":[],`"warnings`":[`"agent not in registry, drift check skipped`"]}"
    }
    exit 0
}

$AgentInfo     = $CapabilityRegistry[$Agent]
$CommandDirRel = $AgentInfo.CommandDir
$Format        = $AgentInfo.Format
$CommandDir    = Join-Path $ProjectRoot $CommandDirRel

if (-not (Test-Path $CommandDir)) {
    Write-Err "Command directory missing: $CommandDirRel — run 'gobuildme upgrade' to restore command surfaces"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"missing`":[`"(entire command directory)`"],`"orphans`":[],`"stale`":[],`"errors`":[`"command directory $CommandDirRel not found`"]}"
    }
    exit 1
}

# ── Step 3: Build expected file set from templates ────────────────────────────
$Templates = @(Get-ChildItem -Path $TemplatesDir -Filter "*.md" -File -ErrorAction SilentlyContinue)
foreach ($tmpl in $Templates) {
    $base = $tmpl.BaseName
    $expectedFile = if ($base -eq "gbm") {
        if ($Format -eq "toml") { "gbm.toml" } else { "gbm.md" }
    } elseif ($Format -eq "toml") {
        "gbm.$base.toml"
    } else {
        "gbm.$base.md"
    }
    $actualPath = Join-Path $CommandDir $expectedFile

    if (-not (Test-Path $actualPath)) {
        $MissingFiles += $expectedFile
        Write-Err "Missing command file: $CommandDirRel$expectedFile"
    }
}

# ── Step 4: Detect orphan files ───────────────────────────────────────────────
$ActualPattern = if ($Format -eq "toml") { "gbm.*.toml" } else { "gbm.*.md" }
$ActualFiles = @(Get-ChildItem -Path $CommandDir -Filter $ActualPattern -File -ErrorAction SilentlyContinue)
foreach ($af in $ActualFiles) {
    $fname = $af.Name
    $base = if ($fname -eq "gbm.md" -or $fname -eq "gbm.toml") {
        "gbm"
    } elseif ($Format -eq "toml") {
        $fname -replace '^gbm\.', '' -replace '\.toml$', ''
    } else {
        $fname -replace '^gbm\.', '' -replace '\.md$', ''
    }
    $tmplPath = Join-Path $TemplatesDir "$base.md"
    if (-not (Test-Path $tmplPath)) {
        $OrphanFiles += $fname
        Write-Warn "Orphan command file (no template source): $CommandDirRel$fname — may be from an older install; safe to remove"
    }
}

# ── Step 5: Check version staleness ──────────────────────────────────────────
if (-not [string]::IsNullOrEmpty($ManifestVersion)) {
    $CurrentVersion = ""
    try {
        $VersionOutput = & gobuildme --version 2>$null
        if ($VersionOutput -match '(\d+\.\d+\.\d+)') {
            $CurrentVersion = $Matches[1]
        }
    } catch { }

    if (-not [string]::IsNullOrEmpty($CurrentVersion) -and $ManifestVersion -ne $CurrentVersion) {
        $StaleItems += "manifest=$ManifestVersion,cli=$CurrentVersion"
        Write-Warn "Version mismatch: project installed GBM $ManifestVersion but CLI is $CurrentVersion — run 'gobuildme upgrade' to sync command surfaces"
    }
}

# ── Step 6: Summary ───────────────────────────────────────────────────────────
$MissingCount = $MissingFiles.Count
$OrphanCount  = $OrphanFiles.Count
$StaleCount   = $StaleItems.Count

if ($Json) {
    $Status = if ($Fail) { "FAIL" } elseif ($OrphanCount -gt 0 -or $StaleCount -gt 0) { "WARN" } else { "PASS" }

    $ToJson = { param($arr) if ($arr.Count -eq 0) { "[]" } else { "[" + (($arr | ForEach-Object { "`"" + ($_ -replace '"', '\"') + "`"" }) -join ",") + "]" } }
    $MissingJson = & $ToJson $MissingFiles
    $OrphanJson  = & $ToJson $OrphanFiles
    $StaleJson   = & $ToJson $StaleItems

    Write-Output "{`"status`":`"$Status`",`"agent`":`"$Agent`",`"command_dir`":`"$CommandDirRel`",`"missing`":$MissingJson,`"orphans`":$OrphanJson,`"stale`":$StaleJson,`"missing_count`":$MissingCount,`"orphan_count`":$OrphanCount}"
} else {
    Write-Host ""
    Write-Host "Surface Drift Summary:"
    Write-Host "  Agent     : $Agent"
    Write-Host "  Cmd dir   : $CommandDirRel"
    Write-Host "  Missing   : $MissingCount file(s)"
    Write-Host "  Orphans   : $OrphanCount file(s)  (non-blocking, advisory)"
    Write-Host "  Stale ver : $StaleCount warning(s)"
    Write-Host ""

    if ($Fail) {
        Write-Host "❌ Surface drift detected — run 'gobuildme upgrade' to restore missing command files" -ForegroundColor Red
        Write-Host "   Or: 'gobuildme init --force' to regenerate all command surfaces for agent '$Agent'" -ForegroundColor Red
    } elseif ($OrphanCount -gt 0 -or $StaleCount -gt 0) {
        Write-Host "⚠️  Surface drift check passed with warnings (non-blocking)" -ForegroundColor Yellow
    } else {
        Write-Host "✅ No surface drift detected — command surfaces match template set (agent=$Agent)" -ForegroundColor Green
    }
}

exit ([int]$Fail)
