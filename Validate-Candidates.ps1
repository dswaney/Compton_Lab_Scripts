[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$failed = $false
foreach ($name in @('03_Weekend_Apps_Update.ps1','14_Endpoint_Health_Inventory.ps1')) {
    $path = Join-Path $PSScriptRoot $name
    $tokens = $null
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
    if (@($parseErrors).Count -gt 0) {
        $failed = $true
        foreach ($item in $parseErrors) { Write-Warning ("{0}:{1}: {2}" -f $name,$item.Extent.StartLineNumber,$item.Message) }
    } else { Write-Host ("Syntax OK: {0}" -f $name) }
}
if ($failed) { throw 'Candidate syntax validation failed. Do not deploy.' }
Write-Host 'Syntax only: validate Adobe, WinGet, telemetry and reboot persistence on the Windows pilot.'
