# Purpose : Validate command↔skill bindings against installed skills for current mode/persona.
# Why     : Prevents full/strict-lite delivery when required skill surfaces are missing or stale.
# How     : Parses templates/commands/help.md binding table, resolves effective requirement
#           for mode/persona, then checks skills/ presence (repo root only).
#
# Usage:
#   .\check-command-skill-drift.ps1 [-ProjectRoot <path>] [-FeatureDir <path>] [-Mode <full|lite|quickfix>] [-Persona <id>] [-Json] [-WarnOnly]
#
# Exit:
#   0 - no blocking drift (PASS/WARN)
#   1 - blocking drift (missing required skills)

param(
    [string]$ProjectRoot = (Get-Location).Path,
    [string]$FeatureDir = "",
    [string]$Mode = "",
    [string]$Persona = "",
    [switch]$Json,
    [switch]$WarnOnly
)

$ErrorActionPreference = "Stop"

$CommonPath = Join-Path $PSScriptRoot "common.ps1"
if (Test-Path $CommonPath) { . $CommonPath }

function Resolve-Mode {
    param([string]$Root, [string]$FeaturePath, [string]$Explicit)
    if ($Explicit -in @("full", "lite", "quickfix")) {
        return $Explicit
    }
    if ($FeaturePath -and -not [System.IO.Path]::IsPathRooted($FeaturePath)) {
        $FeaturePath = Join-Path $Root $FeaturePath
    }
    $modeScript = Join-Path $Root ".gobuildme/scripts/powershell/get-feature-mode.ps1"
    if ($FeaturePath -and (Test-Path $modeScript)) {
        try {
            $detected = (& $modeScript -FeatureDir $FeaturePath 2>$null)
            if ($detected -in @("full", "lite", "quickfix")) {
                return $detected
            }
        } catch {}
    }
    return "full"
}

function Resolve-Persona {
    param([string]$Root, [string]$FeaturePath, [string]$Explicit)
    if ($Explicit) { return $Explicit }

    if ($FeaturePath -and -not [System.IO.Path]::IsPathRooted($FeaturePath)) {
        $FeaturePath = Join-Path $Root $FeaturePath
    }

    $featurePersonaPath = if ($FeaturePath) { Join-Path $FeaturePath "persona.yaml" } else { $null }
    if ($featurePersonaPath -and (Test-Path $featurePersonaPath)) {
        $content = Get-Content $featurePersonaPath -Raw -ErrorAction SilentlyContinue
        if ($content -match '(?m)^\s*(feature_persona|persona|driver_persona|default_persona)\s*:\s*["'']?([A-Za-z0-9_-]+)["'']?\s*$') {
            return $Matches[2]
        }
    }

    $configPath = Join-Path $Root ".gobuildme/config.yaml"
    if (Test-Path $configPath) {
        $content = Get-Content $configPath -Raw -ErrorAction SilentlyContinue
        if ($content -match '(?ms)^personas:\s*(?:\r?\n\s+[^\r\n]*)*?\r?\n\s+default_persona\s*:\s*["'']?([A-Za-z0-9_-]+)["'']?\s*$') {
            return $Matches[1]
        }
    }
    $defaultPersonaPath = Join-Path $Root ".gobuildme/config/personas.yaml"
    if (Test-Path $defaultPersonaPath) {
        $content = Get-Content $defaultPersonaPath -Raw -ErrorAction SilentlyContinue
        if ($content -match '(?m)^\s*default_persona\s*:\s*["'']?([A-Za-z0-9_-]+)["'']?\s*$') {
            return $Matches[1]
        }
    }
    return ""
}

function Parse-PolicyMap {
    param([string]$Raw, [hashtable]$Default)
    if (-not $Raw) {
        return @{} + $Default
    }
    $out = @{}
    foreach ($segment in ($Raw -split ",")) {
        if ($segment -notmatch "=") { continue }
        $kv = $segment -split "=", 2
        $key = $kv[0].Trim().ToLowerInvariant()
        $val = $kv[1].Trim().ToLowerInvariant()
        if ($val -in @("off", "recommended", "required")) {
            $out[$key] = $val
        }
    }
    if ($out.Count -eq 0) {
        return @{} + $Default
    }
    return $out
}

function Requirement-Rank {
    param([string]$Level)
    switch ($Level) {
        "required" { return 2 }
        "recommended" { return 1 }
        default { return 0 }
    }
}

function Resolve-Requirement {
    param([hashtable]$ModePolicy, [hashtable]$PersonaPolicy, [string]$ModeName, [string]$PersonaName)
    $modeReq = if ($ModePolicy.ContainsKey($ModeName)) { $ModePolicy[$ModeName] } else { "off" }
    $personaReq = $null
    if ($PersonaName -and $PersonaPolicy.ContainsKey($PersonaName.ToLowerInvariant())) {
        $personaReq = $PersonaPolicy[$PersonaName.ToLowerInvariant()]
    } elseif ($PersonaPolicy.ContainsKey("*")) {
        $personaReq = $PersonaPolicy["*"]
    }
    if (-not $personaReq) {
        return $modeReq
    }
    $rank = [Math]::Max((Requirement-Rank $modeReq), (Requirement-Rank $personaReq))
    switch ($rank) {
        2 { return "required" }
        1 { return "recommended" }
        default { return "off" }
    }
}

$resolvedMode = Resolve-Mode -Root $ProjectRoot -FeaturePath $FeatureDir -Explicit $Mode
$resolvedPersona = Resolve-Persona -Root $ProjectRoot -FeaturePath $FeatureDir -Explicit $Persona

# Check both GoBuildMe source repo layout and installed-project layout.
$helpFile = Join-Path $ProjectRoot "templates/commands/help.md"
if (-not (Test-Path $helpFile)) {
    $helpFile = Join-Path $ProjectRoot ".gobuildme/templates/commands/help.md"
}
if (-not (Test-Path $helpFile)) {
    $payload = @{
        status = "FAIL"
        mode = $resolvedMode
        persona = $resolvedPersona
        missing_required = @()
        missing_recommended = @()
        warnings = @("help.md binding table missing")
        errors = @("templates/commands/help.md not found (checked both repo root and .gobuildme/templates/)")
    }
    if ($Json) { $payload | ConvertTo-Json -Depth 8 }
    else { Write-Host "❌ templates/commands/help.md not found (checked $ProjectRoot/templates/commands/ and $ProjectRoot/.gobuildme/templates/commands/)" -ForegroundColor Red }
    exit 1
}

$text = Get-Content $helpFile -Raw
# Match until the next "---" separator, "#" heading, or EOF.
# Do NOT stop at blank lines — the table may have blank lines within it.
$bindingMatch = [regex]::Match($text, 'Per-command binding:(.*?)(?=\r?\n---|\r?\n#|\Z)', [System.Text.RegularExpressions.RegexOptions]::Singleline)
if (-not $bindingMatch.Success) {
    $payload = @{
        status = "WARN"
        mode = $resolvedMode
        persona = $resolvedPersona
        missing_required = @()
        missing_recommended = @()
        warnings = @("Per-command binding table not found in help.md; skipping strict drift check.")
        errors = @()
    }
    if ($Json) { $payload | ConvertTo-Json -Depth 8 }
    else { Write-Host "⚠️  Per-command binding table not found in templates/commands/help.md; skipping strict drift check." -ForegroundColor Yellow }
    exit 0
}

$missingRequired = @()
$missingRecommended = @()
$warnings = @()

# Resolve agent-native skills directory once (parallels Get-SkillsDir in common.ps1).
$configPath = Join-Path $ProjectRoot ".gobuildme/config.yaml"
$manifestPath = Join-Path $ProjectRoot ".gobuildme/manifest.json"
$agentType = "claude"
if (Get-Command Read-ConfigYamlSectionValue -ErrorAction SilentlyContinue) {
    $configAgent = Read-ConfigYamlSectionValue -ConfigPath $configPath -Section "agent" -Key "id"
    if (-not [string]::IsNullOrEmpty($configAgent)) { $agentType = $configAgent }
}
if (Test-Path $manifestPath) {
    try {
        $legacyAgent = (Get-Content $manifestPath -Raw | ConvertFrom-Json).agent
        if (-not [string]::IsNullOrEmpty($legacyAgent) -and $agentType -eq "claude") { $agentType = $legacyAgent }
    } catch {}
}
$agentSkillsSubdir = if ($agentType -eq "auggie") { ".augment/skills" } else { ".claude/skills" }

$lines = $bindingMatch.Groups[1].Value -split "`n"
foreach ($rawLine in $lines) {
    $line = $rawLine.Trim()
    if (-not $line -or $line.StartsWith("─") -or $line.StartsWith("Command")) { continue }
    if (-not $line.StartsWith("/gbm.")) { continue }
    $parts = $line -split '\s+'
    if ($parts.Count -lt 4) { continue }

    $command = $parts[0]
    $skill = $parts[1]
    $phase = $parts[2]
    $status = $parts[3].ToLowerInvariant()
    $modePolicyRaw = if ($parts.Count -ge 5) { $parts[4] } else { "full=required,lite=required,quickfix=off" }
    $personaPolicyRaw = if ($parts.Count -ge 6) { $parts[5] } else { "*=required" }

    $modePolicy = Parse-PolicyMap -Raw $modePolicyRaw -Default @{ full = "required"; lite = "required"; quickfix = "off" }
    $personaPolicy = Parse-PolicyMap -Raw $personaPolicyRaw -Default @{ "*" = "required" }
    $requirement = Resolve-Requirement -ModePolicy $modePolicy -PersonaPolicy $personaPolicy -ModeName $resolvedMode -PersonaName $resolvedPersona
    if ($requirement -eq "off") { continue }

    # Check both: GoBuildMe source repo canonical dir and agent-native skills dir.
    $skillGlobal = Join-Path $ProjectRoot "skills" $skill "SKILL.md"
    $skillAgent  = Join-Path $ProjectRoot $agentSkillsSubdir $skill "SKILL.md"
    $present = (Test-Path $skillGlobal) -or (Test-Path $skillAgent)
    if ($status -eq "planned") {
        $present = $false
    }

    if (-not $present) {
        $finding = @{
            command = $command
            skill = $skill
            phase = $phase
            status = $status
            requirement = $requirement
            mode = $resolvedMode
            persona = if ($resolvedPersona) { $resolvedPersona } else { "*" }
            expected_paths = @($skillGlobal, $skillAgent)
        }
        if ($requirement -eq "required") {
            $missingRequired += $finding
        } elseif ($requirement -eq "recommended") {
            $missingRecommended += $finding
        }
    }
}

$statusValue = "PASS"
if ($missingRequired.Count -gt 0) { $statusValue = "FAIL" }
elseif ($missingRecommended.Count -gt 0 -or $warnings.Count -gt 0) { $statusValue = "WARN" }

$payload = @{
    status = $statusValue
    mode = $resolvedMode
    persona = $resolvedPersona
    missing_required = $missingRequired
    missing_recommended = $missingRecommended
    warnings = $warnings
    errors = @()
}

if ($Json) {
    $payload | ConvertTo-Json -Depth 12
}

if (-not $Json) {
    Write-Host "Command↔Skill Drift Summary:"
    Write-Host "  Mode               : $resolvedMode"
    Write-Host "  Persona            : $(if ($resolvedPersona) { $resolvedPersona } else { '*' })"
    Write-Host "  Missing required   : $($missingRequired.Count)"
    Write-Host "  Missing recommended: $($missingRecommended.Count)"
    Write-Host ""
}

if ($statusValue -eq "FAIL") {
    if ($WarnOnly) {
        if (-not $Json) { Write-Host "⚠️  Required skill drift found (warn-only mode)." -ForegroundColor Yellow }
        exit 0
    }
    if (-not $Json) { Write-Host "❌ Required command↔skill drift detected. Install or regenerate missing skills." -ForegroundColor Red }
    exit 1
}

if (-not $Json) {
    if ($statusValue -eq "WARN") {
        Write-Host "⚠️  Command↔skill drift warnings detected (non-blocking)." -ForegroundColor Yellow
    } else {
        Write-Host "✅ Command↔skill drift check passed." -ForegroundColor Green
    }
}

exit 0
