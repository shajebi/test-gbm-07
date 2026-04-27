# Purpose : Validate that generated command surfaces match the configured agent's capability class.
# Why     : Prevents broken installs where an agent's command directory is missing, empty,
#           or incompatible with the declared delivery mode.
# How     : Reads config.yaml for agent + delivery_mode, looks up capability class,
#           then checks that expected artifacts exist (or fail fast for unsupported combos).
# Exit    : 0 = all checks passed; 1 = one or more checks failed.
#
# Usage:
#   .\check-tool-capabilities.ps1 [-ProjectRoot <path>] [-Json]
#
# Parameters:
#   -ProjectRoot <path>  Root of the target project (default: CWD)
#   -Json                Emit machine-readable JSON summary to stdout

param(
    [string]$ProjectRoot = (Get-Location).Path,
    [switch]$Json
)

$ErrorActionPreference = "Stop"

$CommonPath = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $CommonPath) { . $CommonPath }

$ConfigPath = Join-Path $ProjectRoot ".gobuildme" "config.yaml"
$ManifestPath = Join-Path $ProjectRoot ".gobuildme" "manifest.json"
$Fail = $false
$Warnings = @()
$Errors = @()
$Agent = ""
$DeliveryMode = "commands"
$Capability = ""

# ── Capability registry ───────────────────────────────────────────────────────
# Each entry: agent -> @{ Capability; CommandDir; Format }
$CapabilityRegistry = @{
    "auggie"       = @{ Capability = "adapter"; CommandDir = ".augment/commands/";   Format = "md" }
    "claude"       = @{ Capability = "adapter"; CommandDir = ".claude/commands/";    Format = "md" }
    "codex"        = @{ Capability = "adapter"; CommandDir = ".codex/prompts/";      Format = "md" }
    "copilot"      = @{ Capability = "adapter"; CommandDir = ".github/prompts/";     Format = "md" }
    "cursor"       = @{ Capability = "adapter"; CommandDir = ".cursor/commands/";    Format = "md" }
    "cursor-agent" = @{ Capability = "adapter"; CommandDir = ".cursor/commands/";    Format = "md" }
    "gemini"       = @{ Capability = "adapter"; CommandDir = ".gemini/commands/";    Format = "toml" }
    "kilocode"     = @{ Capability = "adapter"; CommandDir = ".kilocode/workflows/"; Format = "md" }
    "opencode"     = @{ Capability = "adapter"; CommandDir = ".opencode/command/";   Format = "md" }
    "q"            = @{ Capability = "adapter"; CommandDir = ".amazonq/prompts/";    Format = "md" }
    "qwen"         = @{ Capability = "adapter"; CommandDir = ".qwen/commands/";      Format = "toml" }
    "roo"          = @{ Capability = "adapter"; CommandDir = ".roo/commands/";       Format = "md" }
    "windsurf"     = @{ Capability = "adapter"; CommandDir = ".windsurf/workflows/"; Format = "md" }
}

# ── Step 1: Read config ───────────────────────────────────────────────────────
if ((-not (Test-Path $ConfigPath)) -and (-not (Test-Path $ManifestPath))) {
    $msg = "config.yaml/manifest.json not found under $ProjectRoot/.gobuildme — run 'gobuildme init' first"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"agent`":`"`",`"capability`":`"`",`"errors`":[`"$msg`"],`"warnings`":[]}"
    } else {
        Write-Host "  ❌ $msg" -ForegroundColor Red
        Write-Host "❌ Tool capability check FAILED" -ForegroundColor Red
    }
    exit 1
}

try {
    if (Get-Command Read-ConfigYamlSectionValue -ErrorAction SilentlyContinue) {
        $Agent = Read-ConfigYamlSectionValue -ConfigPath $ConfigPath -Section "agent" -Key "id"
        $DeliveryModeFromConfig = Read-ConfigYamlSectionValue -ConfigPath $ConfigPath -Section "agent" -Key "delivery_mode"
        if (-not [string]::IsNullOrEmpty($DeliveryModeFromConfig)) {
            $DeliveryMode = $DeliveryModeFromConfig
        }
    }
    if ([string]::IsNullOrEmpty($Agent) -and (Test-Path $ManifestPath)) {
        $Manifest = Get-Content $ManifestPath -Raw | ConvertFrom-Json
        $Agent = $Manifest.agent
        if ($Manifest.PSObject.Properties.Name -contains "delivery_mode") {
            $DeliveryMode = $Manifest.delivery_mode
        }
    }
} catch {
    $msg = "Failed to parse config.yaml/manifest.json: $_"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"agent`":`"`",`"capability`":`"`",`"errors`":[`"$msg`"],`"warnings`":[]}"
    } else {
        Write-Host "  ❌ $msg" -ForegroundColor Red
        Write-Host "❌ Tool capability check FAILED" -ForegroundColor Red
    }
    exit 1
}

if ([string]::IsNullOrEmpty($Agent)) {
    $msg = "Could not read agent from config.yaml or legacy manifest.json"
    if ($Json) {
        Write-Output "{`"status`":`"FAIL`",`"agent`":`"`",`"capability`":`"`",`"errors`":[`"$msg`"],`"warnings`":[]}"
    } else {
        Write-Host "  ❌ $msg" -ForegroundColor Red
        Write-Host "❌ Tool capability check FAILED" -ForegroundColor Red
    }
    exit 1
}

# ── Step 2: Lookup capability class ──────────────────────────────────────────
if ($CapabilityRegistry.ContainsKey($Agent)) {
    $AgentInfo = $CapabilityRegistry[$Agent]
    $Capability = $AgentInfo.Capability
    $CommandDir = $AgentInfo.CommandDir
    $Format = $AgentInfo.Format
} else {
    $Capability = "none"
    $CommandDir = ""
    $Format = ""
    $Warnings += "Agent '$Agent' is not in the capability registry. Treating as 'none'."
    $Warnings += "Update templates/reference/tool-capabilities.md and this script when adding new agents."
}

# ── Step 3: Validate delivery mode vs capability class ────────────────────────
if ($Capability -eq "none" -and $DeliveryMode -eq "commands") {
    $Errors += "Agent '$Agent' has capability 'none' — no command surface exists. Cannot use delivery_mode=commands."
    $Errors += "Init-supported agents: claude, codex, copilot, cursor, auggie (legacy adapters may still validate in existing repos)."
    $Fail = $true
}

# ── Step 4: Check artifact existence ─────────────────────────────────────────
if ($Capability -eq "adapter") {
    $TargetDir = Join-Path $ProjectRoot $CommandDir
    if (-not (Test-Path $TargetDir)) {
        $Errors += "Command directory missing: $CommandDir — run 'gobuildme init' to generate command surfaces for '$Agent'"
        $Fail = $true
    } else {
        $Pattern = if ($Format -eq "toml") { "gbm.*.toml" } else { "gbm.*.md" }
        $CmdFiles = @(Get-ChildItem -Path $TargetDir -Filter $Pattern -File -ErrorAction SilentlyContinue)
        $CmdCount = $CmdFiles.Count

        if ($CmdCount -eq 0) {
            $Errors += "Command directory $CommandDir exists but contains no gbm.* command files — run 'gobuildme init' to regenerate"
            $Fail = $true
        } else {
            if (-not $Json) {
                Write-Host "  ✅ Agent '$Agent' (adapter): $CmdCount command file(s) found in $CommandDir" -ForegroundColor Green
            }
        }
    }
} elseif ($Capability -eq "none" -and $DeliveryMode -ne "commands") {
    $Warnings += "Agent '$Agent' has capability 'none' — no command surface will be generated or maintained."
}

# ── Step 5: Emit results ──────────────────────────────────────────────────────
$Status = if ($Fail) { "FAIL" } else { "PASS" }

if ($Json) {
    $ErrJson = if ($Errors.Count -gt 0) {
        "[" + (($Errors | ForEach-Object { "`"" + ($_ -replace '"', '\"') + "`"" }) -join ",") + "]"
    } else { "[]" }
    $WarnJson = if ($Warnings.Count -gt 0) {
        "[" + (($Warnings | ForEach-Object { "`"" + ($_ -replace '"', '\"') + "`"" }) -join ",") + "]"
    } else { "[]" }
    Write-Output "{`"status`":`"$Status`",`"agent`":`"$Agent`",`"capability`":`"$Capability`",`"delivery_mode`":`"$DeliveryMode`",`"errors`":$ErrJson,`"warnings`":$WarnJson}"
} else {
    foreach ($w in $Warnings) {
        Write-Host "  ⚠️  $w" -ForegroundColor Yellow
    }
    foreach ($e in $Errors) {
        Write-Host "  ❌ $e" -ForegroundColor Red
    }
    if (-not $Fail) {
        Write-Host "✅ Tool capability check passed (agent=$Agent, capability=$Capability, delivery=$DeliveryMode)" -ForegroundColor Green
    } else {
        Write-Host "❌ Tool capability check FAILED (agent=$Agent, capability=$Capability, delivery=$DeliveryMode)" -ForegroundColor Red
    }
}

exit ([int]$Fail)
