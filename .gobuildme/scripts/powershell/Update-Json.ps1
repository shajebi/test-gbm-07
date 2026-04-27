<#
.SYNOPSIS
    Generic JSON field update helper for atomic JSON updates.

.DESCRIPTION
    Performs atomic JSON field updates to eliminate AI agent infinite retry loops.
    Supports setting fields, appending to arrays, and initializing new files.

.PARAMETER Path
    Path to the JSON file to update.

.PARAMETER Set
    Field=value pairs to set. Supports nested paths: "parent.child=value" or "array[0].field=value"

.PARAMETER Append
    Array=item pairs to append. Adds item to the specified array field.

.PARAMETER AppendJson
    Array={...} pairs to append. Parses the value as JSON before appending.

.PARAMETER Init
    Initialize a new file if it doesn't exist.

.PARAMETER NoTimestamp
    Skip auto-updating the updated_at field.

.EXAMPLE
    ./Update-Json.ps1 -Path scope.json -Set "scope_source=plan"
    ./Update-Json.ps1 -Path matrix.json -Set "proof_items[0].passes=true"
    ./Update-Json.ps1 -Path scope.json -Append "allowed_files=newfile.py"
    ./Update-Json.ps1 -Path matrix.json -AppendJson 'proof_items={"id":"AC-1","passes":false}'
    ./Update-Json.ps1 -Path new.json -Init -Set "feature=test"

.NOTES
    Exit codes:
      0   Success
      1   General error (invalid JSON, write failure)
      2   Invalid arguments
#>

param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Path,

    [Parameter()]
    [string[]]$Set = @(),

    [Parameter()]
    [string[]]$Append = @(),

    [Parameter()]
    [string[]]$AppendJson = @(),

    [switch]$Init,
    [switch]$NoTimestamp
)

$ErrorActionPreference = "Stop"

function Convert-ToTypedJsonValue {
    param(
        [string]$Value
    )

    switch -Regex ($Value) {
        '^null$' { return $null }
        '^true$' { return $true }
        '^false$' { return $false }
        '^-?\d+$' { return [int]$Value }
        '^-?\d+\.\d+$' { return [double]$Value }
        default { return $Value }
    }
}

function Remove-StaleJsonTempFiles {
    param(
        [string]$TargetPath,
        [int]$CurrentPid
    )

    $parent = Split-Path -Parent $TargetPath
    if (-not $parent) {
        $parent = "."
    }

    $leaf = Split-Path -Leaf $TargetPath
    $prefix = "$leaf.tmp."

    Get-ChildItem -Path $parent -File -Filter "$leaf.tmp.*" -ErrorAction SilentlyContinue | ForEach-Object {
        $name = $_.Name
        if (-not $name.StartsWith($prefix)) {
            return
        }

        $suffix = $name.Substring($prefix.Length)
        $pid = 0
        if (-not [int]::TryParse($suffix, [ref]$pid)) {
            Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
            return
        }

        if ($pid -eq $CurrentPid) {
            return
        }

        if (Get-Process -Id $pid -ErrorAction SilentlyContinue) {
            return
        }

        Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue
    }
}

# Validate arguments
if ($Set.Count -eq 0 -and $Append.Count -eq 0 -and $AppendJson.Count -eq 0) {
    Write-Error "At least one -Set, -Append, or -AppendJson required"
    exit 2
}

# Initialize file if needed
if (-not (Test-Path $Path -PathType Leaf)) {
    if ($Init) {
        "{}" | Set-Content -Path $Path -Encoding UTF8
    } else {
        Write-Error "File not found: $Path (use -Init to create)"
        exit 1
    }
}

# Load and validate JSON
try {
    $content = Get-Content -Path $Path -Raw -Encoding UTF8
    $data = $content | ConvertFrom-Json -AsHashtable
} catch {
    Write-Error "Invalid JSON in $Path"
    exit 1
}

# Helper: Set nested value using dot/bracket notation
function Set-NestedValue {
    param(
        [hashtable]$Object,
        [string]$FieldPath,
        $Value
    )

    # Parse path into parts (handles "field", "parent.child", "array[0].field")
    $parts = [System.Collections.ArrayList]@()
    $pattern = '([^\.\[\]]+)|\[(\d+)\]'
    $matches = [regex]::Matches($FieldPath, $pattern)
    foreach ($m in $matches) {
        if ($m.Groups[1].Success) {
            [void]$parts.Add($m.Groups[1].Value)
        } elseif ($m.Groups[2].Success) {
            [void]$parts.Add([int]$m.Groups[2].Value)
        }
    }

    # Navigate to parent, creating objects as needed
    $current = $Object
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $part = $parts[$i]
        $nextPart = $parts[$i + 1]

        if ($part -is [int]) {
            # Array index access
            while ($current.Count -le $part) {
                if ($nextPart -is [int]) {
                    $current.Add(@())
                } else {
                    $current.Add(@{})
                }
            }
            $current = $current[$part]
        } else {
            # Object key access
            if (-not $current.ContainsKey($part)) {
                if ($nextPart -is [int]) {
                    $current[$part] = [System.Collections.ArrayList]@()
                } else {
                    $current[$part] = @{}
                }
            }
            $current = $current[$part]
        }
    }

    # Set the final value
    $finalKey = $parts[-1]

    $typedValue = Convert-ToTypedJsonValue -Value $Value

    if ($finalKey -is [int]) {
        while ($current.Count -le $finalKey) {
            $current.Add($null)
        }
        $current[$finalKey] = $typedValue
    } else {
        $current[$finalKey] = $typedValue
    }
}

function Add-NestedArrayValue {
    param(
        [hashtable]$Object,
        [string]$FieldPath,
        $Value
    )

    $parts = [System.Collections.ArrayList]@()
    $pattern = '([^\.\[\]]+)|\[(\d+)\]'
    $matches = [regex]::Matches($FieldPath, $pattern)
    foreach ($m in $matches) {
        if ($m.Groups[1].Success) {
            [void]$parts.Add($m.Groups[1].Value)
        } elseif ($m.Groups[2].Success) {
            [void]$parts.Add([int]$m.Groups[2].Value)
        }
    }

    $current = $Object
    for ($i = 0; $i -lt $parts.Count - 1; $i++) {
        $part = $parts[$i]
        $nextPart = $parts[$i + 1]

        if ($part -is [int]) {
            while ($current.Count -le $part) {
                if ($nextPart -is [int]) {
                    $current.Add([System.Collections.ArrayList]@())
                } else {
                    $current.Add(@{})
                }
            }
            $current = $current[$part]
        } else {
            if (-not $current.ContainsKey($part)) {
                if ($nextPart -is [int]) {
                    $current[$part] = [System.Collections.ArrayList]@()
                } else {
                    $current[$part] = @{}
                }
            }
            $current = $current[$part]
        }
    }

    $finalKey = $parts[-1]
    if ($finalKey -is [int]) {
        while ($current.Count -le $finalKey) {
            $current.Add([System.Collections.ArrayList]@())
        }
        if ($current[$finalKey] -isnot [System.Collections.IList]) {
            $current[$finalKey] = [System.Collections.ArrayList]@($current[$finalKey])
        }
        $target = $current[$finalKey]
    } else {
        if (-not $current.ContainsKey($finalKey)) {
            $current[$finalKey] = [System.Collections.ArrayList]@()
        }
        if ($current[$finalKey] -isnot [System.Collections.IList]) {
            $current[$finalKey] = [System.Collections.ArrayList]@($current[$finalKey])
        }
        $target = $current[$finalKey]
    }

    $jsonValue = $Value | ConvertTo-Json -Depth 20 -Compress
    $exists = $false
    foreach ($item in $target) {
        if (($item | ConvertTo-Json -Depth 20 -Compress) -eq $jsonValue) {
            $exists = $true
            break
        }
    }
    if (-not $exists) {
        [void]$target.Add($Value)
    }
}

# Apply --Set operations
foreach ($setArg in $Set) {
    $eqIndex = $setArg.IndexOf('=')
    if ($eqIndex -lt 1) {
        Write-Error "Invalid -Set format: $setArg (expected field=value)"
        exit 2
    }
    $field = $setArg.Substring(0, $eqIndex)
    $value = $setArg.Substring($eqIndex + 1)
    Set-NestedValue -Object $data -FieldPath $field -Value $value
}

# Apply --Append operations
foreach ($appendArg in $Append) {
    $eqIndex = $appendArg.IndexOf('=')
    if ($eqIndex -lt 1) {
        Write-Error "Invalid -Append format: $appendArg (expected array=item)"
        exit 2
    }
    $field = $appendArg.Substring(0, $eqIndex)
    $value = $appendArg.Substring($eqIndex + 1)
    $typedValue = Convert-ToTypedJsonValue -Value $value

    Add-NestedArrayValue -Object $data -FieldPath $field -Value $typedValue
}

# Apply --AppendJson operations
foreach ($appendArg in $AppendJson) {
    $eqIndex = $appendArg.IndexOf('=')
    if ($eqIndex -lt 1) {
        Write-Error "Invalid -AppendJson format: $appendArg (expected array=json)"
        exit 2
    }
    $field = $appendArg.Substring(0, $eqIndex)
    $value = $appendArg.Substring($eqIndex + 1)
    try {
        $typedValue = $value | ConvertFrom-Json -AsHashtable
    } catch {
        Write-Error "Invalid JSON for -AppendJson $field"
        exit 2
    }
    Add-NestedArrayValue -Object $data -FieldPath $field -Value $typedValue
}

# Update timestamp unless -NoTimestamp
if (-not $NoTimestamp) {
    $data['updated_at'] = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
}

# Write back atomically (write to temp, then move)
$tempFile = "$Path.tmp.$PID"
try {
    Remove-StaleJsonTempFiles -TargetPath $Path -CurrentPid $PID
    $data | ConvertTo-Json -Depth 20 | Set-Content -Path $tempFile -Encoding UTF8
    Move-Item -Path $tempFile -Destination $Path -Force
    Remove-StaleJsonTempFiles -TargetPath $Path -CurrentPid $PID
} catch {
    if (Test-Path $tempFile) {
        Remove-Item $tempFile -Force
    }
    Write-Error "Failed to write $Path: $_"
    exit 1
}

exit 0
