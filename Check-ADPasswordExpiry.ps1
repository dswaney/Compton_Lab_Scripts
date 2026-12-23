#requires -Version 5.1
# ScriptName: Check-ADPasswordExpiry.ps1
# ScriptVersion: 1.0.0
# LastUpdated: 2026-12-21
# Read-only RSAT lookup. With no argument, prompt for the account.
[CmdletBinding()]
param([string]$UserName)

try { Import-Module ActiveDirectory -ErrorAction Stop }
catch {
    Write-Host "Cannot load the ActiveDirectory module. Check RSAT and permissions. $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
if (-not $PSBoundParameters.ContainsKey('UserName')) {
    $UserName = Read-Host 'Enter the AD account name or user principal name'
}
if ([string]::IsNullOrWhiteSpace($UserName)) {
    Write-Host 'Enter one account name.' -ForegroundColor Yellow
    exit 1
}
$lookup = $UserName.Trim()
$options = @{
    ResultSetSize = 2
    Properties = @('Enabled','PasswordExpired','PasswordNeverExpires','PasswordLastSet','LockedOut','msDS-UserPasswordExpiryTimeComputed')
    ErrorAction = 'Stop'
}
try {
    # Let the AD filter engine bind the value. Never interpolate user input into expressions.
    if ($lookup.Contains('@')) {
        $users = @(Get-ADUser -Filter { UserPrincipalName -eq $lookup } @options)
    } else {
        $users = @(Get-ADUser -Filter { SamAccountName -eq $lookup } @options)
    }
} catch {
    Write-Host "Active Directory query failed. $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
if ($users.Count -ne 1) {
    if ($users.Count -eq 0) { Write-Host 'No matching account in the queried domain.' -ForegroundColor Yellow }
    else { Write-Host 'Multiple accounts matched. Check the account name and domain.' -ForegroundColor Red }
    exit 1
}
$u = $users[0]
$raw = $u.'msDS-UserPasswordExpiryTimeComputed'
[long]$ticks = 0
$known = [long]::TryParse([string]$raw,[ref]$ticks)
$expiry = $null
if ($known -and $ticks -gt 0 -and $ticks -lt [long]::MaxValue) {
    try { $expiry = [datetime]::FromFileTime($ticks) } catch { $expiry = $null }
}
$color = 'Yellow'
if ($u.PasswordExpired -eq $true) {
    $summary = 'Expired or a password change is required.'; $color = 'Red'
} elseif ($u.PasswordNeverExpires -eq $true) {
    $summary = 'Password never expires is set on this account.'
} elseif ($known -and $ticks -eq 0) {
    $summary = 'No last-set time. Check whether a password change is required at next sign-in.'
} elseif ($known -and $ticks -eq [long]::MaxValue) {
    $summary = 'AD returned no finite expiration date under the effective policy.'
} elseif ($null -eq $expiry) {
    $summary = 'Expiration unknown. Check permissions and the computed AD attribute.'
} elseif ($expiry -le (Get-Date)) {
    $summary = 'The computed expiration date has passed.'; $color = 'Red'
} else {
    $summary = "Password expires $expiry (local time)."; $color = 'Green'
}
Write-Host ""
Write-Host "Results:" -ForegroundColor Cyan
[pscustomobject]@{
    SamAccountName       = $u.SamAccountName
    Enabled              = $u.Enabled
    LockedOut            = $u.LockedOut
    PasswordExpired      = $u.PasswordExpired
    PasswordNeverExpires = $u.PasswordNeverExpires
    PasswordLastSet      = $u.PasswordLastSet
    PasswordExpiryDate   = $expiry
} | Format-List
Write-Host $summary -ForegroundColor $color
