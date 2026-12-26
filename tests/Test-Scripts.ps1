<#
.SYNOPSIS
    Tests without Pester.
    Default: simulated registry (nothing is written, runs on any OS).
    -RealRegistry: real HKLM on a disposable Windows machine, as admin. MODIFIES and then removes the four values.
#>
param([switch]$RealRegistry)
$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Shell = (Get-Process -Id $PID).Path
$script:Failed = 0

$Stub = @'
$global:F = $env:FAKE_REG
$global:Reg = @{}
if (Test-Path $F) { (Get-Content $F -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $h=@{}; $_.Value.PSObject.Properties | ForEach-Object { $h[$_.Name]=$_.Value }; $Reg[$_.Name]=$h } }
function global:SaveReg { $Reg | ConvertTo-Json -Depth 5 | Microsoft.PowerShell.Management\Set-Content $F }
function global:Test-Path { param($LiteralPath) $Reg.ContainsKey($LiteralPath) }
function global:New-Item { param($Path,[switch]$Force) $Reg[$Path]=@{}; SaveReg }
function global:New-ItemProperty { param($LiteralPath,$Name,$Value,$PropertyType,[switch]$Force)
  if ($env:FAKE_DENY) { Write-Error 'Access denied'; return }
  $Reg[$LiteralPath][$Name]=[pscustomobject]@{v=$Value;k="$PropertyType"}; SaveReg }
function global:Remove-ItemProperty { param($LiteralPath,$Name,[switch]$Force) $Reg[$LiteralPath].Remove($Name); SaveReg }
function global:Get-Item { param($LiteralPath)
  $o=[pscustomobject]@{d=$Reg[$LiteralPath]}
  $o | Add-Member ScriptMethod GetValue { param($n,$x) if ($this.d.ContainsKey($n)) { $this.d[$n].v } else { $x } }
  $o | Add-Member ScriptMethod GetValueKind { param($n) $this.d[$n].k }
  $o | Add-Member ScriptMethod GetValueNames { @($this.d.Keys) }
  $o }
'@
$Tmp = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
New-Item -ItemType Directory $Tmp | Out-Null
$StubFile = Join-Path $Tmp 'stub.ps1'
Set-Content $StubFile $Stub
$env:FAKE_REG = Join-Path $Tmp 'reg.json'

function Invoke-Script([string]$File) {
    if ($RealRegistry) { $out = & $Shell -NoProfile -ExecutionPolicy Bypass -File $File }
    else { $out = & $Shell -NoProfile -Command ". '$StubFile'; & '$File'; exit `$LASTEXITCODE" }
    [pscustomobject]@{ Code = $LASTEXITCODE; Out = ($out -join ' ') }
}
function Assert([string]$Label, [bool]$Ok, $Detail) {
    if ($Ok) { Write-Output "PASS  $Label" } else { $script:Failed++; Write-Output "FAIL  $Label  [$Detail]" }
}
function Set-Fake([string]$Path, [hashtable]$Values) { @{ $Path = $Values } | ConvertTo-Json -Depth 5 | Set-Content $env:FAKE_REG }

$Rollback = Join-Path $Root 'rollback/Remove-AdobeMip.ps1'
foreach ($Pkg in @(@('adobe-reader', 'Acrobat Reader'), @('adobe-acrobat', 'Adobe Acrobat'))) {
    $Dir = Join-Path $Root "remediations/$($Pkg[0])"
    $D = Join-Path $Dir 'Detect-AdobeMip.ps1'; $R = Join-Path $Dir 'Remediate-AdobeMip.ps1'
    $Reg = "HKLM:\SOFTWARE\Policies\Adobe\$($Pkg[1])\DC\FeatureLockDown"
    $P = $Pkg[0]

    $a = [regex]::Match((Get-Content $D -Raw), '(?s)\$ExpectedValues = .*?\n\}').Value
    $b = [regex]::Match((Get-Content $R -Raw), '(?s)\$ExpectedValues = .*?\n\}').Value
    Assert "$P same expected values in both scripts" ($a -and $a -eq $b) ''

    $x = Invoke-Script $D; Assert "$P detect, key missing -> 1" ($x.Code -eq 1) $x.Out
    $x = Invoke-Script $R; Assert "$P remediate -> 0" ($x.Code -eq 0) $x.Out
    $x = Invoke-Script $D; Assert "$P detect after remediation -> 0" ($x.Code -eq 0) $x.Out
    $x = Invoke-Script $R; Assert "$P remediate twice -> 0" ($x.Code -eq 0) $x.Out

    if (-not $RealRegistry) {
        $good = @{ bMIPLabelling = @{v=1;k='DWord'}; bMIPExternalAuthAdmin = @{v=0;k='DWord'}; bSilentAuth = @{v=1;k='DWord'}; bSuppressSignOut = @{v=1;k='DWord'}; bKeepMe = @{v=7;k='DWord'} }
        $bad = $good.Clone(); $bad.bMIPExternalAuthAdmin = @{v=1;k='DWord'}; Set-Fake $Reg $bad
        $x = Invoke-Script $D; Assert "$P wrong value -> 1" ($x.Code -eq 1 -and $x.Out -match 'bMIPExternalAuthAdmin=1') $x.Out
        $x = Invoke-Script $R
        Assert "$P other Adobe policies preserved" ((Get-Content $env:FAKE_REG -Raw) -match 'bKeepMe') $x.Out
        $bad = $good.Clone(); $bad.bSilentAuth = @{v='1';k='String'}; Set-Fake $Reg $bad
        $x = Invoke-Script $D; Assert "$P wrong type -> 1" ($x.Code -eq 1 -and $x.Out -match 'wrong type') $x.Out
        $bad = $good.Clone(); $bad.Remove('bMIPLabelling'); Set-Fake $Reg $bad
        $x = Invoke-Script $D; Assert "$P missing value -> 1" ($x.Code -eq 1 -and $x.Out -match 'bMIPLabelling missing') $x.Out
        $env:FAKE_DENY = '1'; $x = Invoke-Script $R; $env:FAKE_DENY = $null
        Assert "$P write denied -> 1" ($x.Code -eq 1) $x.Out
        Set-Fake $Reg $good
    }
    $x = Invoke-Script $Rollback; Assert "$P rollback -> 0" ($x.Code -eq 0) $x.Out
    $x = Invoke-Script $D; Assert "$P detect after rollback -> 1" ($x.Code -eq 1) $x.Out
    if (-not $RealRegistry) {
        Assert "$P rollback keeps other policies" ((Get-Content $env:FAKE_REG -Raw) -match 'bKeepMe') ''
        Remove-Item $env:FAKE_REG
    }
}
foreach ($File in Get-ChildItem (Join-Path $Root 'remediations'), (Join-Path $Root 'rollback') -Recurse -Filter *.ps1) {
    $bytes = [IO.File]::ReadAllBytes($File.FullName)
    Assert "ASCII, no BOM: $($File.Directory.Name)/$($File.Name)" (-not ($bytes | Where-Object { $_ -gt 127 })) ''
}
Remove-Item $Tmp -Recurse -Force
if ($script:Failed) { Write-Output "$script:Failed test(s) failed"; exit 1 }
Write-Output 'All tests passed'; exit 0
