<#
.SYNOPSIS
    Removes the four values managed by this repository (both Adobe registry paths).
.DESCRIPTION
    Unassign the Intune Remediations packages FIRST, otherwise they reapply the values.
    Supports -WhatIf.
#>
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$Names = 'bMIPLabelling', 'bMIPExternalAuthAdmin', 'bSilentAuth', 'bSuppressSignOut'

try {
    foreach ($Product in 'Acrobat Reader', 'Adobe Acrobat') {
        $Path = "HKLM:\SOFTWARE\Policies\Adobe\$Product\DC\FeatureLockDown"
        if (-not (Test-Path -LiteralPath $Path)) { continue }
        $Present = (Get-Item -LiteralPath $Path).GetValueNames()
        foreach ($Name in $Names) {
            if ($Present -contains $Name -and $PSCmdlet.ShouldProcess("$Path\$Name", 'Remove value')) {
                Remove-ItemProperty -LiteralPath $Path -Name $Name -Force
            }
        }
    }
    Write-Output 'Rollback completed.'
    exit 0
}
catch {
    Write-Output "Rollback failed: $($_.Exception.Message)"
    exit 1
}
