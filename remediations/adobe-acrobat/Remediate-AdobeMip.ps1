<#
.SYNOPSIS
    Intune Remediations - REMEDIATION - Adobe MIP / Microsoft Purview (Adobe Acrobat, and unified 64-bit Reader).
.DESCRIPTION
    Writes the policy values, reads them back, and only then reports success.
    Other values already present in FeatureLockDown are left untouched.
    HKLM\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown
.NOTES
    Context: SYSTEM, 64-bit PowerShell. ASCII only (UTF-8 without BOM).
    Restart Acrobat / Reader to apply the settings.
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
    # Never call New-Item -Force on an existing key: it would erase its values.
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }

    foreach ($Name in $ExpectedValues.Keys) {
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $ExpectedValues[$Name] -PropertyType DWord -Force | Out-Null
    }

    $Key = Get-Item -LiteralPath $Path
    foreach ($Name in $ExpectedValues.Keys) {
        if ($Key.GetValue($Name, $null) -ne $ExpectedValues[$Name]) {
            throw "$Name was not applied."
        }
    }

    Write-Output 'Adobe MIP settings configured successfully.'
    exit 0
}
catch {
    Write-Output "Remediation failed: $($_.Exception.Message)"
    exit 1
}
