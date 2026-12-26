<#
.SYNOPSIS
    Intune Remediations - DETECTION - Adobe MIP / Microsoft Purview (Adobe Acrobat, and unified 64-bit Reader).
.DESCRIPTION
    Checks the policy values under:
    HKLM\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown
    Exit 0 = compliant. Exit 1 = not compliant, Intune runs the remediation.
.NOTES
    Context: SYSTEM, 64-bit PowerShell. ASCII only (UTF-8 without BOM).
#>
$ErrorActionPreference = 'Stop'

$Path = 'HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown'

$ExpectedValues = [ordered]@{
    bMIPLabelling         = 1
    bMIPExternalAuthAdmin = 0
    bSilentAuth           = 1
    bSuppressSignOut      = 1
}

try {
    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Output 'Not compliant: FeatureLockDown key is missing.'
        exit 1
    }

    $Key = Get-Item -LiteralPath $Path
    $Issues = @(
        foreach ($Name in $ExpectedValues.Keys) {
            $Current = $Key.GetValue($Name, $null)
            if ($null -eq $Current) {
                "$Name missing"
            }
            elseif ("$($Key.GetValueKind($Name))" -ne 'DWord') {
                "$Name wrong type ($($Key.GetValueKind($Name)))"
            }
            elseif ($Current -ne $ExpectedValues[$Name]) {
                "$Name=$Current (expected $($ExpectedValues[$Name]))"
            }
        }
    )

    if ($Issues.Count -gt 0) {
        Write-Output "Not compliant: $($Issues -join '; ')"
        exit 1
    }

    Write-Output 'Compliant'
    exit 0
}
catch {
    Write-Output "Detection error: $($_.Exception.Message)"
    exit 1
}
