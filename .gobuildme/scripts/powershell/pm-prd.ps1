# pm-prd.ps1 - Create PRD workspace from validated discovery
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$FeatureName
)

$ErrorActionPreference = "Stop"

# Source common utilities
. "$PSScriptRoot\common.ps1"

# =============================================================================
# PM PRD Creation
# =============================================================================

function Main {
    param([string]$Feature)

    Write-LogInfo "Setting up PM PRD workspace..."

    $repoRoot = Get-RepoRoot
    $specDir = Get-FeatureDir -RepoRoot $repoRoot -FeatureName $Feature
    $prdFile = Join-Path $specDir "docs\references\PRD.md"
    New-Item -ItemType Directory -Path (Split-Path -Parent $prdFile) -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $specDir "validation") -Force | Out-Null

    Write-LogSuccess "Created PRD workspace: $specDir"

    # Check prerequisites
    Test-Prerequisites -Feature $Feature

    # Create PRD template
    New-PRDTemplate -File $prdFile -Feature $Feature

    # Create PRD metadata + canonical provenance
    New-PRDMetadata -Dir $specDir -Feature $Feature
    New-PRDProvenance -Dir $specDir

    Write-LogInfo ""
    Write-LogSuccess "✅ PM PRD workspace initialized!"
    Write-LogInfo ""
    Write-LogInfo "Feature: $Feature"
    Write-LogInfo "PRD File: $prdFile"
    Write-LogInfo ""
    Write-LogInfo "Next: Follow the /gbm.pm.prd command to:"
    Write-LogInfo "  1. Complete PRD based on validated discovery"
    Write-LogInfo "  2. Include evidence from interviews and research"
    Write-LogInfo "  3. Define success metrics with baselines"
    Write-LogInfo "  4. Review with stakeholders"
}

function Test-Prerequisites {
    param([string]$Feature)

    Write-LogInfo "Checking prerequisites..."

    $repoRoot = Get-RepoRoot
    $baseDir = Get-FeatureDir -RepoRoot $repoRoot -FeatureName $Feature

    if (-not (Test-Path "$baseDir\validation-report.md")) {
        Write-LogWarning "Warning: No /gbm.pm.validate-problem report found"
        Write-LogInfo "  Recommended: Run /gbm.pm.validate-problem first"
    } else {
        Write-LogSuccess "  ✓ Validation report exists"
    }

    if (-not (Test-Path "$baseDir\interviews")) {
        Write-LogWarning "Warning: No interview data found"
    } else {
        Write-LogSuccess "  ✓ Interview data exists"
    }

    if (-not (Test-Path "$baseDir\research")) {
        Write-LogWarning "Warning: No research data found"
    } else {
        Write-LogSuccess "  ✓ Research data exists"
    }

    Write-LogInfo "Prerequisite check complete"
}

function New-PRDTemplate {
    param(
        [string]$File,
        [string]$Feature
    )

    # Copy template from repository
    $templateFile = ".gobuildme\templates\pm-prd-template.md"

    if (-not (Test-Path $templateFile)) {
        Write-LogError "PRD template not found: $templateFile"
        exit 1
    }

    New-Item -ItemType Directory -Path (Split-Path -Parent $File) -Force | Out-Null
    Copy-Item -Path $templateFile -Destination $File -Force
    Write-LogSuccess "Created: docs/references/PRD.md (from template)"
}

function New-PRDMetadata {
    param(
        [string]$Dir,
        [string]$Feature
    )

    $file = Join-Path $Dir "prd-metadata.json"

    $metadata = @{
        feature = $Feature
        created_at = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
        command = "/gbm.pm.prd"
        phase = "definition"
        status = "draft"
        version = "1.0"
        artifacts = @{
            prd = "docs/references/PRD.md"
            provenance = "validation/prd-provenance.json"
        }
        next_steps = @(
            "Complete PRD sections",
            "Stakeholder review",
            "/gbm.pm.stories"
        )
    }

    $metadata | ConvertTo-Json -Depth 10 | Set-Content -Path $file
    Write-LogSuccess "Created: prd-metadata.json"
}

function New-PRDProvenance {
    param([string]$Dir)

    $file = Join-Path $Dir "validation\prd-provenance.json"
    $supersedesSource = $null
    if (Test-Path $file) {
        try {
            $existing = Get-Content $file -Raw | ConvertFrom-Json -ErrorAction Stop
            if ($existing.prd_source -eq "request") {
                $supersedesSource = "request"
            }
        } catch {
            $supersedesSource = $null
        }
    }

    $provenance = @{
        prd_source = "pm_workflow"
        prd_depth = "comprehensive"
        prd_path = "docs/references/PRD.md"
        produced_by = "/gbm.pm.prd"
        timestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    }
    if ($supersedesSource) {
        $provenance.supersedes_source = $supersedesSource
    }

    $provenance | ConvertTo-Json -Depth 10 | Set-Content -Path $file
    Write-LogSuccess "Created: validation/prd-provenance.json"
}

# =============================================================================
# Execute
# =============================================================================

Main -Feature $FeatureName
