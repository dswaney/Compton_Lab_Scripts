# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
# ScriptVersion: 2.0.14
<#
.SYNOPSIS
    Configures and verifies Windows Time synchronization.

.DESCRIPTION
    Ensures the Windows Time service is configured and running, applies the
    appropriate synchronization source, performs a forced rediscovery/resync,
    verifies the final status, and writes structured maintenance telemetry.

    By default, domain-joined computers use the Active Directory domain
    hierarchy. Workgroup computers use the configured manual NTP peers.

    Endpoint scope only. Keep the existing four-hour task and service startup
    requirements. This script does not change Deep Freeze state or Group Policy.
.PARAMETER AuditOnly
    Read local prerequisites and Windows Time evidence. No service changes,
    backups, registry writes, configuration, resync or maintenance reports.
    WhatIf is accepted as a compatibility alias for this preview.
.PARAMETER Force
    Retained for the console launcher. It never overrides policy or audit mode.
.EXAMPLE
    .\10_Sync_System_Time.ps1 -AuditOnly
.EXAMPLE
    .\10_Sync_System_Time.ps1
.NOTES
    ScriptName: 10_Sync_System_Time.ps1
    Version:    2.0.14
    LastUpdated: 2026-12-21
    Exit 0 indicates a completed run, possibly with warnings. Exit 1 indicates
    an execution or reporting failure. Exit 2 indicates failed synchronization
    checks or an audit finding. Review OperationExitCode if reporting also failed.
    Changes: v2.0.14 validates NTP provider data and policy, handles unsigned
             registry values, distinguishes existing clock health from a new sample,
             bounds native commands and records operation and reporting outcomes.
             v2.0.13 repairs missing NtpClient registration values and verifies time convergence.
             v2.0.11 ensures Netlogon is Automatic and Running on domain-joined computers before time synchronization.
             v2.0.10 fixes telemetry finalization parameter binding introduced in v2.0.9; New-TelemetryEvent now receives all parameters before the summary log is written.
             v2.0.9 makes Script 10 telemetry mapping-safe by normalizing Changes.Before/After into scalar or JSON-string fields
             and forces ManualNtpServers to serialize as a true JSON array when empty.
             v2.0.8 moves Script 10-specific telemetry under a dedicated time_synchronization namespace,
             adds shared-process protection before force-terminating w32time, and moves active staged logging
             to C:\ProgramData\Compton\Maintenance-Logs\Staging.
             v2.0.7 uses Maintenance.Framework v2.4 staged text logging.
#>

[CmdletBinding()]
param(
    [ValidateSet('Auto', 'DomainHierarchy', 'Manual')]
    [string]$SyncMode = 'Auto',

    [ValidateNotNullOrEmpty()]
    [string[]]$NtpServers = @(
        'time.windows.com,0x9'
    ),

    [ValidateRange(10, 300)]
    [int]$ServiceStopTimeoutSeconds = 30,

    [ValidateRange(1, 10)]
    [int]$ResyncAttempts = 3,

    [ValidateRange(2, 120)]
    [int]$ResyncRetryDelaySeconds = 10,

    [ValidateRange(1, 168)]
    [int]$MaximumSyncAgeHours = 24,

    [ValidateRange(1, 86400)]
    [int]$SpecialPollIntervalSeconds = 3600,

    [ValidateRange(0.001, 3600000)]
    [double]$ClockOffsetAlertThresholdMilliseconds = 5000,

    [string]$LogDirectory = 'C:\Logs',
    [switch]$Force,
    [Alias('WhatIf')][switch]$AuditOnly
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:ScriptName = '10_Sync_System_Time.ps1'
$script:ScriptVersion = '2.0.14'
$script:RunId = [guid]::NewGuid().Guid
$script:StartTime = Get-Date
$script:Warnings = @()
$script:Errors = @()
$script:CommandResults = @()
$script:Changes = @()
$script:NtpClientRepair = [ordered]@{
    Status='NotChecked'; Missing=@(); Issues=@(); Restored=@(); BackupPath=$null
}
$script:FinalExitCode = 0
$script:FinalStatus = 'Failed'
$script:OverallResult = 'Failed'
$script:FailureMessage = $null

$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$LatestJsonPath = Join-Path $LogDirectory '10_Sync_System_Time.latest.json'
$RuntimeLogPath = $null
$PublishedLogPath = $null
$LogSession = $null
$DedicatedStagingRoot = 'C:\ProgramData\Compton\Maintenance-Logs\Staging'

$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
$script:Elapsed=[Diagnostics.Stopwatch]::StartNew()
$script:ClientKey='HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient'
$script:ProviderDefaults=[ordered]@{
    DllName='%SystemRoot%\System32\w32time.dll'
    InputProvider=1
    EventLogFlags=1
}
$script:W32tm="$env:SystemRoot\System32\w32tm.exe"
$script:InitialConfiguration=$null
$script:FinalConfiguration=$null
$script:FailureStage=$null
$script:FailureLine=$null
$script:Identity=$null
$script:TextPublished=$false
$script:PublishIssue=$null
$script:LogIssue=$null
$script:ReportingProblems=@()
$script:EventQuery='NotRun'

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'SUCCESS')]
        [string]$Level = 'INFO'
    )

    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $normalizedLevel = if ($Level -eq 'WARN') { 'WARNING' } else { $Level }
    $line = '{0} [{1}] [{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $computerName, $normalizedLevel, $Message
    try {
        $activeLogDirectory = Split-Path -Parent $RuntimeLogPath
        Ensure-Directory -Path $activeLogDirectory
        Add-Content -LiteralPath $RuntimeLogPath -Value $line -Encoding UTF8
    }
    catch {
        if (!$script:LogIssue) {
            $script:LogIssue="Staged log append failed. $($_.Exception.Message)"
            Write-Warning $script:LogIssue
        }
    }

    Write-Host $line
}

function Add-WarningMessage {
    param([Parameter(Mandatory)][string]$Message)

    $script:Warnings += [string]$Message
    Write-Log -Message $Message -Level WARN
}

function Add-ErrorMessage {
    param([Parameter(Mandatory)][string]$Message)

    $script:Errors += [string]$Message
    Write-Log -Message $Message -Level ERROR
}

function ConvertTo-TimeNativeArgument {
    param([AllowEmptyString()][string]$Value)
    if ($Value -match '[\r\n\x00"]') { throw 'Unexpected character in Windows Time command argument.' }
    if (!$Value -or $Value -match '\s') { return '"' + ($Value -replace '(\\+)$','$1$1') + '"' }
    return $Value
}

function Invoke-ExternalCommand {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$Arguments = @(),
        [int[]]$SuccessExitCodes = @(0),
        [ValidateRange(1,180)][int]$TimeoutSeconds = 15
    )
    if ($AuditOnly -and ((Split-Path $FilePath -Leaf) -ne 'w32tm.exe' -or
            $Arguments.Count -lt 2 -or $Arguments[0] -ne '/query' -or
            $Arguments[1] -notin '/status','/source','/configuration')) {
        throw 'Only local time queries are allowed during the audit.'
    }
    $started=Get-Date
    $watch=[Diagnostics.Stopwatch]::StartNew()
    $exitCode=$null
    $output=@()
    $exceptionMessage=$null
    $timedOut=$false
    $p=New-Object Diagnostics.Process
    try {
        $p.StartInfo.FileName=$FilePath
        $p.StartInfo.Arguments=(@($Arguments | ForEach-Object { ConvertTo-TimeNativeArgument $_ }) -join ' ')
        $p.StartInfo.UseShellExecute=$false
        $p.StartInfo.CreateNoWindow=$true
        $p.StartInfo.RedirectStandardOutput=$true
        $p.StartInfo.RedirectStandardError=$true
        if (!$p.Start()) { throw "$Name did not start." }
        $stdout=$p.StandardOutput.ReadToEndAsync()
        $stderr=$p.StandardError.ReadToEndAsync()
        if (!$p.WaitForExit($TimeoutSeconds*1000)) {
            $timedOut=$true
            # This is the child CLI process started above, never the service host.
            try { $p.Kill(); $null=$p.WaitForExit(2000) } catch {}
            throw "$Name timed out after $TimeoutSeconds seconds."
        }
        $exitCode=$p.ExitCode
        if (!$stdout.Wait(2000) -or !$stderr.Wait(2000)) {
            $timedOut=$true
            throw "Timed out collecting $Name output."
        }
        $output=@(($stdout.Result+[Environment]::NewLine+$stderr.Result) -split '\r?\n' | Where-Object { $_.Trim().Length })
    } catch { $exceptionMessage=$_.Exception.Message }
    finally { $p.Dispose(); $watch.Stop() }
    $result=[pscustomobject]@{
        Name=$Name; FilePath=$FilePath; Arguments=@($Arguments); ExitCode=$exitCode
        Success=(!$exceptionMessage -and $null -ne $exitCode -and $exitCode -in $SuccessExitCodes)
        StartTime=$started.ToUniversalTime().ToString('o'); EndTime=(Get-Date).ToUniversalTime().ToString('o')
        DurationSeconds=[math]::Round($watch.Elapsed.TotalSeconds,3); TimedOut=$timedOut
        Output=$output; Exception=$exceptionMessage
    }
    $script:CommandResults+=$result
    return $result
}

function Get-OptionalField {
    param($Object,[string]$Name)
    if ($null -ne $Object -and $Object.PSObject.Properties[$Name]) { return $Object.PSObject.Properties[$Name].Value }
    return $null
}

function Get-WindowsInformation {
    $os=Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 15 -ErrorAction Stop
    $cv=Read-TimeRegistry 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' @('ProductName','EditionID','DisplayVersion','ReleaseId','UBR')
    [pscustomobject]@{
        ProductName=$cv.ProductName; EditionId=$cv.EditionID; DisplayVersion=$cv.DisplayVersion
        ReleaseId=$cv.ReleaseId; BuildNumber=[string]$os.BuildNumber; UBR=$cv.UBR
        FullBuild=if ($null -ne $cv.UBR) { '{0}.{1}' -f $os.BuildNumber,$cv.UBR } else { [string]$os.BuildNumber }
    }
}

function Get-DomainInformation {
    $computer=Get-CimInstance -ClassName Win32_ComputerSystem -OperationTimeoutSec 15 -ErrorAction Stop
    if ($null -eq $computer -or $null -eq $computer.PartOfDomain -or $null -eq $computer.DomainRole) {
        throw 'Cannot determine domain membership and role. No time configuration attempted.'
    }
    [pscustomobject]@{
        PartOfDomain=[bool]$computer.PartOfDomain; Domain=[string]$computer.Domain
        Workgroup=if (!$computer.PartOfDomain) { $computer.Workgroup } else { $null }
        DomainRole=[int]$computer.DomainRole
    }
}

function Get-TimeExecutionIdentity {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    try {
        $principal=New-Object Security.Principal.WindowsPrincipal($identity)
        [pscustomobject]@{
            Account=$identity.Name; IsSystem=$identity.IsSystem
            IsAdministrator=$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        }
    } finally { $identity.Dispose() }
}

function Get-ServiceSnapshot {
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='w32time'" -OperationTimeoutSec 15 -ErrorAction Stop
    if ($null -eq $service) {
        return [pscustomobject]@{
            Exists      = $false
            State       = $null
            StartMode   = $null
            ProcessId   = $null
            ExitCode    = $null
        }
    }

    [pscustomobject]@{
        Exists      = $true
        State       = [string]$service.State
        StartMode   = [string]$service.StartMode
        ProcessId   = [int]$service.ProcessId
        ExitCode    = [int]$service.ExitCode
    }
}

function Convert-W32TimeValue {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $trimmed = $Value.Trim()
    if ($trimmed -match '^(?i)unspecified$' -or $trimmed -match '^(?i)n/a$') {
        return $null
    }

    # Do not let the date parser invent today's date for a time-only value.
    if ($trimmed -notmatch '\d{1,4}[/.\-]\d{1,2}[/.\-]\d{1,4}' -or $trimmed -notmatch '\d{1,2}:\d{2}') { return $null }
    $parsed = [datetime]::MinValue
    if ([datetime]::TryParse($trimmed, [ref]$parsed)) {
        return $parsed
    }

    return $null
}

function Convert-PhaseOffsetToMeasurement {
    param([AllowNull()][string]$PhaseOffset)

    $measurement = [ordered]@{
        Raw                  = $PhaseOffset
        Milliseconds         = $null
        AbsoluteMilliseconds = $null
        Direction            = 'Unknown'
    }

    if ([string]::IsNullOrWhiteSpace($PhaseOffset)) {
        return [pscustomobject]$measurement
    }

    $match = [regex]::Match($PhaseOffset.Trim(), '^([+-]?\d+(?:[\.,]\d+)?)\s*(ms|us|µs|μs|s)\s*$', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $match.Success) {
        return [pscustomobject]$measurement
    }

    $numericText = $match.Groups[1].Value.Replace(',', '.')
    $value = 0.0
    if (-not [double]::TryParse($numericText, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$value)) {
        return [pscustomobject]$measurement
    }

    if ([double]::IsInfinity($value) -or [double]::IsNaN($value)) { return [pscustomobject]$measurement }
    $unit=$match.Groups[2].Value.ToLowerInvariant().Replace([char]0x03BC,[char]0x00B5)
    $milliseconds = switch ($unit) {
        's'  { $value * 1000.0 }
        'ms' { $value }
        'us' { $value / 1000.0 }
        'µs' { $value / 1000.0 }
    }

    if ($null -eq $milliseconds -or [double]::IsInfinity($milliseconds)) { return [pscustomobject]$measurement }
    $milliseconds = [math]::Round($milliseconds, 6)
    $measurement.Milliseconds = $milliseconds
    $measurement.AbsoluteMilliseconds = [math]::Round([math]::Abs($milliseconds), 6)
    $measurement.Direction = if ($milliseconds -gt 0) { 'Ahead' } elseif ($milliseconds -lt 0) { 'Behind' } else { 'ZeroOffset' }
    return [pscustomobject]$measurement
}

function Convert-W32tmOutputToObject {
    param([string[]]$Lines)

    $properties = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -match '^\s*([^:]+):\s*(.*)$') {
            $name = $matches[1].Trim()
            $value = $matches[2].Trim()
            if (-not $properties.Contains($name)) {
                $properties[$name] = $value
            }
        }
    }

    return [pscustomobject]$properties
}

# Read only the values we need. A Windows DWORD can arrive as signed Int32,
# for example 0xFFFFFFFF is -1. Preserve the original bits without editing it.
function ConvertTo-TimeDword {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [int] -and $Value -lt 0) {
        return [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$Value),0)
    }
    return [uint32]$Value
}

function Read-TimeRegistry {
    param([string]$Path,[string[]]$Names)
    $record=[ordered]@{ Present=$false; Kinds=@{} }
    foreach ($field in $Names) { $record[$field]=$null }
    if (!(Test-Path -LiteralPath $Path -ErrorAction Stop)) { return [pscustomobject]$record }
    $key=Get-Item -LiteralPath $Path -ErrorAction Stop
    try {
        $record.Present=$true
        $installed=$key.GetValueNames()
        foreach ($field in $Names) {
            if ($field -notin $installed) { continue }
            $kind=$key.GetValueKind($field).ToString()
            $value=$key.GetValue($field,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($kind -eq 'DWord') { $value=ConvertTo-TimeDword $value }
            elseif ($kind -notin 'String','ExpandString') { throw "Invalid $kind value for $Path\$field." }
            $record[$field]=$value
            $record.Kinds[$field]=$kind
        }
    } finally { $key.Dispose() }
    [pscustomobject]$record
}

function Get-TimeConfigurationSnapshot {
    $base='HKLM:\SYSTEM\CurrentControlSet\Services\W32Time'
    $policy='HKLM:\SOFTWARE\Policies\Microsoft\W32Time'
    $p=Read-TimeRegistry "$base\Parameters" @('Type','NtpServer')
    $c=Read-TimeRegistry $script:ClientKey @('Enabled','DllName','InputProvider','EventLogFlags','SpecialPollInterval')
    $g=Read-TimeRegistry "$base\Config" @('AnnounceFlags','MaxNegPhaseCorrection','MaxPosPhaseCorrection')
    $pp=Read-TimeRegistry "$policy\Parameters" @('Type','NtpServer')
    $pc=Read-TimeRegistry "$policy\TimeProviders\NtpClient" @('Type','NtpServer','Enabled','InputProvider','SpecialPollInterval','DllName','EventLogFlags')
    $overrides=[ordered]@{}
    foreach ($name in 'Type','NtpServer','Enabled','SpecialPollInterval','DllName','InputProvider','EventLogFlags') {
        $a=Get-OptionalField $pp $name
        $b=Get-OptionalField $pc $name
        if ($null -ne $a -and $null -ne $b -and [string]$a -ne [string]$b) { throw "Conflicting Windows Time policies for $name." }
        $overrides[$name]=if ($null -ne $a) { $a } else { $b }
    }
    [pscustomobject]@{
        Type=$p.Type; NtpServer=$p.NtpServer; NtpClientEnabled=$c.Enabled
        SpecialPollIntervalSeconds=$c.SpecialPollInterval
        AnnounceFlags=$g.AnnounceFlags; MaxNegPhaseCorrection=$g.MaxNegPhaseCorrection
        MaxPosPhaseCorrection=$g.MaxPosPhaseCorrection
        ParametersPresent=$p.Present; Client=$c; Policy=[pscustomobject]$overrides
        EffectiveType=if ($null -ne $overrides.Type) { $overrides.Type } else { $p.Type }
        EffectivePeers=if ($null -ne $overrides.NtpServer) { $overrides.NtpServer } else { $p.NtpServer }
        EffectiveInterval=if ($null -ne $overrides.SpecialPollInterval) { $overrides.SpecialPollInterval } else { $c.SpecialPollInterval }
    }
}

function Get-ManualPeerList {
    param([string[]]$Servers)
    $peers=@()
    foreach ($peer in (($Servers -join ' ').Trim() -split '\s+')) {
        if ($peer -notmatch '^[A-Za-z0-9:][A-Za-z0-9.:%_-]*(?:,0x[0-9a-f]{1,8})?$') {
            throw 'Manual synchronization needs valid host or IP entries with optional hexadecimal flags.'
        }
        $peers+=$peer
    }
    if (!$peers.Count) { throw 'No manual time server supplied.' }
    return ($peers -join ' ')
}

function Test-PeerList {
    param([AllowNull()][string]$Current,[string]$Expected)
    return (($Current.Trim() -replace '\s+',' ') -ieq $Expected)
}

function Get-RegistrationPlan {
    param($Snapshot,[string]$Mode)
    $client=$Snapshot.Client
    $policy=$Snapshot.Policy
    $issues=@()
    $missing=@()
    $expected=if ($Mode -eq 'DomainHierarchy') { 'NT5DS' } else { 'NTP' }
    if (!$Snapshot.ParametersPresent) { $issues+='MissingParametersKey' }
    if (!$client.Present) { $issues+='MissingNtpClientKey' }
    if ($null -ne $policy.Type -and $policy.Type -ne $expected) { $issues+='TypeControlledByPolicy' }
    if ($null -ne $policy.Enabled -and [string]$policy.Enabled -ne '1') { $issues+='NtpClientDisabledByPolicy' }
    if ($null -ne $policy.InputProvider -and [string]$policy.InputProvider -ne '1') { $issues+='InputProviderDisabledByPolicy' }
    if ($null -ne $policy.DllName) { $issues+='ProviderPathControlledByPolicy' }
    if ($Mode -eq 'Manual') {
        $desired=Get-ManualPeerList $NtpServers
        if ($null -ne $policy.NtpServer -and !(Test-PeerList $policy.NtpServer $desired)) { $issues+='PeersControlledByPolicy' }
        if ($null -ne $policy.SpecialPollInterval -and $policy.SpecialPollInterval -ne $SpecialPollIntervalSeconds) { $issues+='PollIntervalControlledByPolicy' }
    }
    if ($client.Present) {
        if ($client.Kinds['Enabled'] -ne 'DWord' -or $client.Enabled -ne 1) { $issues+='NtpClientDisabledOrUnverified' }
        foreach ($name in $script:ProviderDefaults.Keys) {
            if (!$client.Kinds.ContainsKey($name)) {
                if ($null -ne $policy.$name) {
                    if ($name -ne 'EventLogFlags') { $issues+="MissingManaged$name" }
                } else { $missing+=$name }
                continue
            }
            if ($name -eq 'DllName') {
                $path=[string]$client.DllName
                if ($client.Kinds[$name] -eq 'ExpandString') { $path=[Environment]::ExpandEnvironmentVariables($path) }
                if ($client.Kinds[$name] -notin 'String','ExpandString' -or $path -ine "$env:SystemRoot\System32\w32time.dll") {
                    $issues+='UnexpectedProviderDll'
                }
            } elseif ($client.Kinds[$name] -ne 'DWord' -or ($name -eq 'InputProvider' -and $client.InputProvider -ne 1)) {
                $issues+="Invalid$name"
            }
        }
    }
    foreach ($file in 'w32time.dll','w32tm.exe') {
        if (!(Test-Path -LiteralPath (Join-Path $env:SystemRoot "System32\$file") -PathType Leaf)) { $issues+="Missing $file" }
    }
    [pscustomobject]@{ Missing=$missing; Issues=$issues; Approved=($issues.Count -eq 0); ExpectedType=$expected }
}

function Test-SyncConfiguration {
    param($Snapshot,[string]$Mode)
    if ($Mode -eq 'DomainHierarchy') { return ($Snapshot.EffectiveType -eq 'NT5DS') }
    $expected=Get-ManualPeerList $NtpServers
    return ($Snapshot.EffectiveType -eq 'NTP' -and (Test-PeerList $Snapshot.EffectivePeers $expected) -and
            $Snapshot.EffectiveInterval -eq $SpecialPollIntervalSeconds)
}

function Get-TimeStatusSnapshot {
    param([switch]$StatusOnly,[int]$TimeoutSeconds=15)
    $query=Invoke-ExternalCommand -Name 'QueryStatus' -FilePath $script:W32tm -Arguments @('/query','/status','/verbose') -TimeoutSeconds $TimeoutSeconds
    $parsed=Convert-W32tmOutputToObject -Lines $query.Output
    $source=Get-OptionalField $parsed 'Source'
    $sourceMethod=if ($source) { 'Status' } else { 'Unavailable' }
    $sourceExit=$null
    if (!$StatusOnly -and !$source) {
        $src=Invoke-ExternalCommand -Name 'QuerySource' -FilePath $script:W32tm -Arguments @('/query','/source')
        $sourceExit=$src.ExitCode
        if ($src.Success -and $src.Output.Count -eq 1) { $source=$src.Output[0].Trim(); $sourceMethod='Source' }
    }
    $raw=Get-OptionalField $parsed 'Last Successful Sync Time'
    $sync=Convert-W32TimeValue $raw
    $lastUtc=$null
    $age=$null
    if ($sync -is [datetime]) {
        $utc=$sync.ToUniversalTime()
        $lastUtc=$utc.ToString('o')
        $age=((Get-Date).ToUniversalTime()-$utc).TotalSeconds
    }
    $offset=Convert-PhaseOffsetToMeasurement (Get-OptionalField $parsed 'Phase Offset')
    $snap=[pscustomobject]@{
        QuerySucceeded=[bool]$query.Success; QueryExitCode=$query.ExitCode; QueryError=$query.Exception
        Source=$source; SourceMethod=$sourceMethod; SourceExitCode=$sourceExit
        LastSuccessfulSyncTime=$lastUtc; LastSuccessfulSyncRaw=$raw; SyncAgeSeconds=$age
        SyncAgeHours=if ($null -ne $age) { [math]::Round($age/3600,6) } else { $null }
        LeapIndicator=Get-OptionalField $parsed 'Leap Indicator'
        Stratum=Get-OptionalField $parsed 'Stratum'
        Precision=Get-OptionalField $parsed 'Precision'
        RootDelay=Get-OptionalField $parsed 'Root Delay'
        RootDispersion=Get-OptionalField $parsed 'Root Dispersion'
        ReferenceId=Get-OptionalField $parsed 'ReferenceId'
        PhaseOffset=$offset.Raw
        ClockOffsetMilliseconds=$offset.Milliseconds
        AbsoluteClockOffsetMilliseconds=$offset.AbsoluteMilliseconds
        ClockOffsetDirection=$offset.Direction
        LastSyncError=Get-OptionalField $parsed 'Last Sync Error'
        PollInterval=Get-OptionalField $parsed 'Poll Interval'
        StatusOutput=@($query.Output); ConfigurationOutput=@()
        ConfigurationQuerySucceeded=$null; ReportedType=$null; ReportedClientEnabled=$null; ReportedInputProvider=$null
        ReportedPeers=$null; ReportedInterval=$null
    }
    if (!$StatusOnly) { Read-ReportedTimeConfiguration $snap }
    return $snap
}

function Read-ReportedTimeConfiguration {
    param($Snapshot)
    $config=Invoke-ExternalCommand -Name 'QueryConfiguration' -FilePath $script:W32tm -Arguments @('/query','/configuration')
    $Snapshot.ConfigurationOutput=@($config.Output)
    $Snapshot.ConfigurationQuerySucceeded=$config.Success
    if (!$config.Success) { return }
    # Provider sections have repeated Enabled and InputProvider fields. Only
    # read fields from NtpClient. Preserve the entire raw query for review.
    $inside=$false
    foreach ($line in $config.Output) {
        $text=$line.Trim()
        if ($text -match '^NtpClient(?:\s*\([^)]*\))?$') { $inside=$true; continue }
        if (!$inside -or !$text) { continue }
        if ($text -notmatch '^[^:]+:') { $inside=$false; continue }
        if ($text -match '^Type:\s*(\S+)') { $Snapshot.ReportedType=$Matches[1] }
        if ($text -match '^Enabled:\s*(\d+)\b') { $Snapshot.ReportedClientEnabled=[int]$Matches[1] }
        if ($text -match '^InputProvider:\s*(\d+)\b') { $Snapshot.ReportedInputProvider=[int]$Matches[1] }
        if ($text -match '^SpecialPollInterval:\s*(\d+)\b') { $Snapshot.ReportedInterval=[long]$Matches[1] }
        if ($text -match '^NtpServer:\s*(.*)$') { $Snapshot.ReportedPeers=($Matches[1] -replace '\s+\([^)]*\)$','').Trim() }
    }
}

function Get-PeerHost {
    param([string]$Peer)
    return (($Peer.Trim() -replace ',0x[0-9a-f]+$','').TrimEnd('.'))
}

function Test-TimeHealth {
    param([Parameter(Mandatory)]$Status,[Parameter(Mandatory)][string]$ResolvedMode)
    $reasons=@()
    if (!$Status.QuerySucceeded) { $reasons+='StatusQueryFailed' }
    if ([string]$Status.Stratum -notmatch '^\s*(\d+)\b') { $reasons+='StratumUnknown' }
    elseif ([int]$Matches[1] -eq 0) { $reasons+='StratumUnspecified' }
    elseif ([int]$Matches[1] -gt 15) { $reasons+='StratumOutOfRange' }
    if ([string]$Status.LeapIndicator -match '^\s*3\b|not synchronized|unsynchronized') { $reasons+='LeapIndicatorUnsynchronized' }
    elseif ([string]$Status.LeapIndicator -notmatch '^\s*[012]\b') { $reasons+='LeapIndicatorUnknown' }
    if ($null -eq $Status.SyncAgeSeconds) { $reasons+='LastSuccessfulSyncUnknown' }
    elseif ($Status.SyncAgeSeconds -lt 0) { $reasons+='LastSuccessfulSyncInFuture' }
    elseif ($Status.SyncAgeSeconds -gt ($MaximumSyncAgeHours*3600)) { $reasons+='LastSuccessfulSyncTooOld' }
    $source=Get-PeerHost $Status.Source
    if (!$source) { $reasons+='TimeSourceMissing' }
    elseif ($source -match '^(Local CMOS Clock|Free[- ]running System Clock|Local Clock|LOCL|Unspecified|Unknown|None)$') {
        $reasons+='UnsynchronizedLocalClock'
    } elseif ($source -match '^((The following )?error|Access is denied|0x[89A-F])') { $reasons+='TimeSourceQueryError' }
    elseif ($ResolvedMode -eq 'DomainHierarchy') {
        if ($source -match '(^|\.)(time\.windows\.com|pool\.ntp\.org|nist\.gov|time\.google\.com|time\.cloudflare\.com)$') {
            $reasons+='UnexpectedPublicSourceForDomainHierarchy'
        }
        if ($source -match '^VM IC Time Synchronization Provider|^Hyper-V Time Synchronization') {
            $reasons+='NonDomainTimeProvider'
        }
    } else {
        $permitted=@((Get-ManualPeerList $NtpServers) -split ' ' | ForEach-Object { Get-PeerHost $_ })
        if ($source -notin $permitted) { $reasons+='UnexpectedManualTimeSource' }
    }
    if ($null -ne $Status.ReportedClientEnabled -and $Status.ReportedClientEnabled -ne 1) { $reasons+='EffectiveNtpClientDisabled' }
    if ($null -ne $Status.ReportedInputProvider -and $Status.ReportedInputProvider -ne 1) { $reasons+='EffectiveInputProviderDisabled' }
    $expected=if ($ResolvedMode -eq 'DomainHierarchy') { 'NT5DS' } else { 'NTP' }
    if ($Status.ReportedType -and $Status.ReportedType -ne $expected) { $reasons+='EffectiveSyncTypeMismatch' }
    if ($ResolvedMode -eq 'Manual') {
        if ($null -ne $Status.ReportedPeers -and !(Test-PeerList $Status.ReportedPeers (Get-ManualPeerList $NtpServers))) {
            $reasons+='EffectivePeerListMismatch'
        }
        if ($null -ne $Status.ReportedInterval -and $Status.ReportedInterval -ne $SpecialPollIntervalSeconds) {
            $reasons+='EffectivePollIntervalMismatch'
        }
    }
    $runtimeKnown=$Status.ConfigurationQuerySucceeded -and $Status.ReportedType -and $null -ne $Status.ReportedClientEnabled
    [pscustomobject]@{ Healthy=($reasons.Count -eq 0); Reasons=$reasons
        RuntimeConfigurationObserved=[bool]$runtimeKnown
        OffsetAvailable=($null -ne $Status.AbsoluteClockOffsetMilliseconds)
        FreshSampleObserved=$null }
}

function Write-TimeStatusSummary {
    param(
        [Parameter(Mandatory)][string]$Label,
        $Status
    )

    if ($null -eq $Status) {
        Write-Log -Message ("Time status {0}: unavailable." -f $Label) -Level WARN
        return
    }

    $lastSync = if ($Status.LastSuccessfulSyncTime) { $Status.LastSuccessfulSyncTime } else { 'Unknown' }
    $syncAge = if ($null -ne $Status.SyncAgeHours) { '{0} hours' -f $Status.SyncAgeHours } else { 'Unknown' }
    $source = if ($Status.Source) { $Status.Source } else { 'Unknown' }
    $stratum = if ($Status.Stratum) { $Status.Stratum } else { 'Unknown' }
    $phaseOffset = if ($Status.PhaseOffset) { $Status.PhaseOffset } else { 'Unknown' }
    $clockOffset = if ($null -ne $Status.ClockOffsetMilliseconds) { '{0} ms' -f $Status.ClockOffsetMilliseconds } else { 'Unknown' }
    $absoluteOffset = if ($null -ne $Status.AbsoluteClockOffsetMilliseconds) { '{0} ms' -f $Status.AbsoluteClockOffsetMilliseconds } else { 'Unknown' }
    $direction = if ($Status.ClockOffsetDirection) { $Status.ClockOffsetDirection } else { 'Unknown' }

    Write-Log -Message ("Time status {0}: Source={1}; LastSuccessfulSync={2}; SyncAge={3}; Stratum={4}; PhaseOffset={5}; ClockOffset={6}; AbsoluteClockOffset={7}; Direction={8}." -f `
        $Label, $source, $lastSync, $syncAge, $stratum, $phaseOffset, $clockOffset, $absoluteOffset, $direction)
}

function Get-RecentTimeServiceEvents {
    param([int]$Hours = 24)

    $start = (Get-Date).AddHours(-$Hours)
    $events = @()

    try {
        $events = @(Get-WinEvent -FilterHashtable @{
            LogName      = 'System'
            ProviderName = 'Microsoft-Windows-Time-Service'
            StartTime    = $start
        } -MaxEvents 50 -ErrorAction Stop)
        $script:EventQuery='Collected'
    }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
            $script:EventQuery='NoEvents'
            return
        }
        $script:EventQuery='Unavailable'
        Add-WarningMessage -Message ('Unable to read recent Windows Time events: {0}' -f $_.Exception.Message)
    }

    @($events | ForEach-Object {
        [pscustomobject]@{
            TimeCreated = if ($_.TimeCreated) { $_.TimeCreated.ToUniversalTime().ToString('o') } else { $null }
            Id          = $_.Id
            Level       = $_.LevelDisplayName
            Message     = [string]$_.Message
        }
    })
}

function Ensure-DomainNetlogonService {
    param([Parameter(Mandatory)]$DomainInfo)

    if (-not $DomainInfo.PartOfDomain) {
        Write-Log -Message 'Netlogon enforcement skipped: this computer is not domain joined.'
        return
    }

    $before = Get-CimInstance -ClassName Win32_Service -Filter "Name='Netlogon'" -OperationTimeoutSec 15 -ErrorAction Stop
    if ($null -eq $before) { throw 'Netlogon service is missing on this domain-joined computer.' }
    Write-Log -Message ('Netlogon before: State={0}; StartMode={1}.' -f $before.State, $before.StartMode)

    if ($before.StartMode -ne 'Auto') {
        Set-Service -Name 'Netlogon' -StartupType Automatic -ErrorAction Stop
    }
    $service = Get-Service -Name 'Netlogon' -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        Start-Service -Name 'Netlogon' -ErrorAction Stop
    }
    $service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [timespan]::FromSeconds(30))
    $after = Get-CimInstance -ClassName Win32_Service -Filter "Name='Netlogon'" -OperationTimeoutSec 15 -ErrorAction Stop
    $verified = ($after.StartMode -eq 'Auto' -and $after.State -eq 'Running')
    $script:Changes += [pscustomobject]@{
        Component = 'NetlogonService'
        Before = ('StartMode={0}; State={1}' -f $before.StartMode, $before.State)
        After = ('StartMode={0}; State={1}' -f $after.StartMode, $after.State)
        Changed = ($before.StartMode -ne $after.StartMode -or $before.State -ne $after.State)
        Verified = $verified
    }
    if (-not $verified) { throw 'Netlogon did not reach the required Automatic and Running state.' }
    Write-Log -Message 'Netlogon verified: Automatic and Running.' -Level SUCCESS
}

function Set-TimeServiceStartup {
    $before = Get-ServiceSnapshot
    $changed = $false

    if (-not $before.Exists) {
        throw 'The Windows Time service (w32time) is not installed.'
    }

    if ($before.StartMode -ne 'Auto') {
        Set-Service -Name 'w32time' -StartupType Automatic
        $changed = $true
    }

    $after = Get-ServiceSnapshot
    $script:Changes += [pscustomobject]@{
        Component = 'ServiceStartup'
        Before    = $before.StartMode
        After     = $after.StartMode
        Changed   = $changed
        Verified  = ($after.StartMode -eq 'Auto')
    }

    if ($after.StartMode -ne 'Auto') {
        throw 'Failed to configure the Windows Time service for automatic startup.'
    }
}

function Resolve-SyncMode {
    param(
        [Parameter(Mandatory)][string]$RequestedMode,
        [Parameter(Mandatory)]$DomainInfo
    )

    if ($RequestedMode -eq 'Auto') {
        if ($DomainInfo.PartOfDomain) {
            return 'DomainHierarchy'
        }

        return 'Manual'
    }

    return $RequestedMode
}

function Save-TimeRegistryBackup {
    if ($AuditOnly) { throw 'Registry backups are disabled during audit.' }
    if ($script:NtpClientRepair.BackupPath) { return }
    $backup=Join-Path $LogDirectory "W32Time-Backup-$($script:RunId).reg"
    if (Test-Path -LiteralPath $backup) { throw 'Unexpected pre-existing Windows Time backup.' }
    $result=Invoke-ExternalCommand -Name 'RegistryBackup' -FilePath (Join-Path $env:SystemRoot 'System32\reg.exe') -Arguments @(
        'export','HKLM\SYSTEM\CurrentControlSet\Services\W32Time',$backup
    ) -TimeoutSeconds 30
    if (!$result.Success -or !(Test-Path -LiteralPath $backup -PathType Leaf)) {
        throw "Windows Time registry export failed. No repair performed. $($result.Exception) $($result.Output -join ' ')"
    }
    $data=Get-Content -LiteralPath $backup -Encoding Unicode -Raw -ErrorAction Stop
    if ($data -notmatch '(?im)^\[HKEY_LOCAL_MACHINE\\SYSTEM\\CurrentControlSet\\Services\\W32Time\\TimeProviders\\NtpClient\]\s*$') {
        throw 'The Windows Time backup is missing the NtpClient section. Repair stopped.'
    }
    $script:NtpClientRepair.BackupPath=$backup
    Write-Log "Verified the NtpClient section in $backup."
}

function Repair-NtpClientRegistration {
    param([string]$Mode)
    if ($AuditOnly) { throw 'Provider repair is disabled during audit.' }
    $report=$script:NtpClientRepair
    $report.Status='Failed'
    $plan=Get-RegistrationPlan (Get-TimeConfigurationSnapshot) $Mode
    $report.Missing=$plan.Missing
    $report.Issues=$plan.Issues
    if (!$plan.Approved) {
        $report.Status='ReviewRequired'
        throw "Windows Time preflight stopped. $($plan.Issues -join ', ')"
    }
    if (!$plan.Missing.Count) { $report.Status='Present'; return }
    Save-TimeRegistryBackup
    foreach ($name in $plan.Missing) {
        $state=Get-TimeConfigurationSnapshot
        $recheck=Get-RegistrationPlan $state $Mode
        if (!$recheck.Approved) { throw "Provider changed during repair. $($recheck.Issues -join ', ')" }
        if ($name -notin $recheck.Missing) { continue }
        $kind=if ($name -eq 'DllName') { 'ExpandString' } else { 'DWord' }
        $expected=$script:ProviderDefaults[$name]
        # Do not use -Force. A concurrent writer's value must survive.
        New-ItemProperty -LiteralPath $script:ClientKey -Name $name -PropertyType $kind -Value $expected -ErrorAction Stop | Out-Null
        $current=Read-TimeRegistry $script:ClientKey @($name)
        $ok=($current.Kinds[$name] -eq $kind -and [string]$current.$name -ieq [string]$expected)
        $script:Changes+=[pscustomobject]@{
            Component="NtpClient.$name"; Before='Missing'; After=$current.$name; Changed=$true; Verified=$ok
        }
        if (!$ok) { throw "NtpClient.$name was written but read-back verification failed. Review $($report.BackupPath)" }
        $report.Restored+=$name
        Write-Log "Restored and verified NtpClient.$name." SUCCESS
    }
    $last=Get-RegistrationPlan (Get-TimeConfigurationSnapshot) $Mode
    if (!$last.Approved -or $last.Missing.Count) { throw 'NtpClient registration remains incomplete.' }
    $report.Status=if ($report.Restored.Count) { 'Repaired' } else { 'Present' }
}

function Set-TimeConfiguration {
    param([Parameter(Mandatory)][ValidateSet('DomainHierarchy','Manual')][string]$ResolvedMode)
    if ($AuditOnly) { throw 'Configuration is disabled during audit.' }
    $before=Get-TimeConfigurationSnapshot
    $plan=Get-RegistrationPlan $before $ResolvedMode
    if (!$plan.Approved -or $plan.Missing.Count) { throw "Configuration or policy changed. $($plan.Issues -join ', ')" }
    $argsList=@('/config')
    $update=$script:NtpClientRepair.Status -eq 'Repaired'
    if ($ResolvedMode -eq 'Manual') {
        $peers=Get-ManualPeerList $NtpServers
        if (!(Test-PeerList $before.EffectivePeers $peers)) {
            $argsList+="/manualpeerlist:$peers"
            $update=$true
        }
        if ($before.EffectiveType -ne 'NTP') { $argsList+='/syncfromflags:manual'; $update=$true }
        if ($before.EffectiveInterval -ne $SpecialPollIntervalSeconds) {
            if ($null -ne $before.Policy.SpecialPollInterval) { throw 'Policy controls the manual polling interval.' }
            if ($before.Client.Kinds.ContainsKey('SpecialPollInterval') -and $before.Client.Kinds['SpecialPollInterval'] -ne 'DWord') {
                throw 'Unexpected SpecialPollInterval registry value type.'
            }
            Save-TimeRegistryBackup
            Set-ItemProperty -LiteralPath $script:ClientKey -Name 'SpecialPollInterval' -Type DWord -Value $SpecialPollIntervalSeconds -ErrorAction Stop
            $check=Read-TimeRegistry $script:ClientKey @('SpecialPollInterval')
            $verified=$check.Kinds['SpecialPollInterval'] -eq 'DWord' -and $check.SpecialPollInterval -eq $SpecialPollIntervalSeconds
            $script:Changes+=[pscustomobject]@{Component='NtpClient.SpecialPollInterval'; Before=$before.SpecialPollIntervalSeconds
                After=$check.SpecialPollInterval; Changed=$true; Verified=$verified}
            if (!$verified) { throw 'Manual polling interval could not be verified.' }
            $update=$true
        }
        if ($argsList.Count -gt 1) { $argsList+='/reliable:no' }
    } elseif ($before.EffectiveType -ne 'NT5DS') {
        $argsList+='/syncfromflags:domhier'
        $update=$true
    }
    if ($update) {
        $argsList+='/update'
        $result=Invoke-ExternalCommand -Name 'ConfigureWindowsTime' -FilePath $script:W32tm -Arguments $argsList -TimeoutSeconds 30
        if (!$result.Success) {
            throw "Windows Time configuration failed. Exit $($result.ExitCode). $($result.Exception) $($result.Output -join ' ')"
        }
    }
    $after=Get-TimeConfigurationSnapshot
    $verifyPlan=Get-RegistrationPlan $after $ResolvedMode
    $verified=($verifyPlan.Approved -and !$verifyPlan.Missing.Count -and (Test-SyncConfiguration $after $ResolvedMode))
    $changed=$before.Type -ne $after.Type -or $before.NtpServer -ne $after.NtpServer
    $script:Changes+=[pscustomobject]@{ Component='TimeConfiguration'; Before=$before; After=$after; Changed=$changed; Verified=$verified }
    if (!$verified) { throw "Time configuration read-back failed for $ResolvedMode. Review the NTP client and policy." }
    [pscustomobject]@{ Before=$before; After=$after; Verified=$verified; UpdateRequested=$update }
}

function Start-TimeServiceVerified {
    $current=Get-ServiceSnapshot
    if (!$current.Exists) { throw 'Windows Time service is missing.' }
    if ($current.State -ne 'Running') {
        $service=Get-Service -Name 'w32time' -ErrorAction Stop
        if ($service.Status -eq 'StopPending') {
            $service.WaitForStatus('Stopped',[timespan]::FromSeconds($ServiceStopTimeoutSeconds))
        }
        if ($service.Status -notin 'Running','StartPending') {
            Start-Service -Name 'w32time' -ErrorAction Stop
        }
        $service.WaitForStatus('Running',[timespan]::FromSeconds(30))
    }
    $after=Get-ServiceSnapshot
    $ok=$after.State -eq 'Running' -and $after.StartMode -eq 'Auto'
    $script:Changes+=[pscustomobject]@{
        Component='TimeServiceState'; Before=$current.State; After=$after.State; Changed=($current.State -ne $after.State); Verified=$ok
    }
    if (!$ok) { throw 'Windows Time did not reach Automatic and Running.' }
    return $after
}

function Test-TimeCommandAccessDenied {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$CommandResult
    )

    $outputText = @($CommandResult.Output) -join ' '

    return (
        $CommandResult.ExitCode -eq 5 -or
        $CommandResult.ExitCode -eq -2147024891 -or
        $outputText -match '0x80070005' -or
        $outputText -match '(?i)Access is denied'
    )
}

function Invoke-TimeResynchronization {
    if ($AuditOnly) { throw 'Resynchronization is disabled during audit.' }
    $history=@()
    $denied=$false
    $accepted=$false
    $sawOtherFailure=$false
    for ($attempt=1; $attempt -le $ResyncAttempts; $attempt++) {
        $flags=@('/resync')
        $operation='Resync'
        if ($attempt -eq 1) { $flags+='/rediscover'; $operation='Rediscover' }
        $r=Invoke-ExternalCommand -Name "ResyncAttempt$attempt" -FilePath $script:W32tm -Arguments $flags -TimeoutSeconds 45
        $noAccess=(!$r.Success -and (Test-TimeCommandAccessDenied $r))
        $history+=[pscustomobject]@{
            Attempt=$attempt; Type=$operation; Success=$r.Success; ExitCode=$r.ExitCode
            Output=$r.Output; AccessDenied=$noAccess; Exception=$r.Exception; TimedOut=$r.TimedOut
        }
        if ($r.Success) { $accepted=$true; break }
        if ($noAccess) { $denied=$true } else { $sawOtherFailure=$true }
        Write-Log "$operation attempt $attempt returned $($r.ExitCode). $($r.Output -join ' ') $($r.Exception)" WARN
        # Rediscovery and plain resync are distinct. Allow one plain attempt
        # after denied rediscovery. Do not repeat a denied plain request.
        if ($r.TimedOut -or $r.Exception -or ($noAccess -and $attempt -gt 1)) { break }
        if ($attempt -lt $ResyncAttempts -and !$noAccess) { Start-Sleep -Seconds $ResyncRetryDelaySeconds }
    }
    [pscustomobject]@{
        Success=$accepted; AccessDenied=($denied -and !$accepted); AnyAccessDenied=$denied
        OtherFailure=$sawOtherFailure; Attempts=$history.Count; Results=$history
        FreshSampleObserved=$false; Observation='Pending'; PollCount=0
    }
}

function Test-NewTimeSample {
    param($Before,$After,[double]$ElapsedSeconds)
    if (!$After.QuerySucceeded -or !$After.LastSuccessfulSyncTime -or $null -eq $After.SyncAgeSeconds -or
        $After.SyncAgeSeconds -lt 0 -or $After.SyncAgeSeconds -gt ($ElapsedSeconds+2)) { return $false }
    # The clock can move backward when corrected. A distinct recent timestamp
    # is stronger evidence than a simple greater-than comparison.
    return (!$Before -or !$Before.QuerySucceeded -or $Before.LastSuccessfulSyncTime -ne $After.LastSuccessfulSyncTime)
}

function Wait-TimeObservation {
    param($Before,$Resync,[string]$Mode,$Timer)
    Start-Sleep -Seconds 2
    $limit=[Diagnostics.Stopwatch]::StartNew()
    for ($poll=0; $poll -le 6; $poll++) {
        $svc=Get-ServiceSnapshot
        if (!$svc.Exists -or $svc.State -ne 'Running') { throw 'Windows Time stopped during synchronization.' }
        $remain=[math]::Max(1,30-[int]$limit.Elapsed.TotalSeconds)
        $sample=Get-TimeStatusSnapshot -StatusOnly -TimeoutSeconds ([math]::Min(12,$remain))
        $Resync.PollCount=$poll+1
        $test=Test-TimeHealth $sample $Mode
        $isNew=Test-NewTimeSample $Before $sample $Timer.Elapsed.TotalSeconds
        if ($test.Healthy -and ($isNew -or !$Resync.Success -or $poll -ge 1)) { break }
        if ($sample.QueryError -or $poll -ge 6 -or $limit.Elapsed.TotalSeconds -ge 29) { break }
        if ($poll -eq 0) { Write-Log 'Waiting for Windows Time to report a usable sample.' }
        $delay=[math]::Min(5000,30000-[int]$limit.ElapsedMilliseconds)
        if ($delay -le 0) { break }
        Start-Sleep -Milliseconds $delay
        if ($limit.Elapsed.TotalSeconds -ge 30) { break }
    }
    $limit.Stop()
    if (!$sample.Source -and $sample.QuerySucceeded) { $sample=Get-TimeStatusSnapshot }
    else { Read-ReportedTimeConfiguration $sample }
    $health=Test-TimeHealth $sample $Mode
    $fresh=$health.Healthy -and (Test-NewTimeSample $Before $sample $Timer.Elapsed.TotalSeconds)
    $health.FreshSampleObserved=$fresh
    $Resync.FreshSampleObserved=$fresh
    $Resync.Observation=if (!$health.Healthy) { 'UnhealthyOrUnverified' } elseif ($fresh) { 'RecentSampleObserved' } else { 'ExistingSampleOnly' }
    [pscustomobject]@{ Status=$sample; Health=$health }
}

function Get-HealthAdvisories {
    param($Status,$Health)
    if (!$Health.RuntimeConfigurationObserved) { 'The running NtpClient configuration could not be fully read. Check the configuration query.' }
    if (!$Health.OffsetAvailable) { 'Clock offset could not be measured.' }
    elseif ($Status.AbsoluteClockOffsetMilliseconds -gt $ClockOffsetAlertThresholdMilliseconds) {
        "Clock offset $($Status.AbsoluteClockOffsetMilliseconds) ms exceeds the $ClockOffsetAlertThresholdMilliseconds ms alert threshold."
    }
    if ($Status.LastSyncError -and $Status.LastSyncError -notmatch '^(?:0|0x0+)\b') { "Last sync error reported by Windows. $($Status.LastSyncError)" }
}

function Invoke-TimeAudit {
    $domain=Get-DomainInformation
    $mode=Resolve-SyncMode $SyncMode $domain
    $snapshot=Get-TimeConfigurationSnapshot
    $plan=Get-RegistrationPlan $snapshot $mode
    $service=Get-ServiceSnapshot
    $reasons=@($plan.Issues)
    if ($domain.DomainRole -ge 4) { $reasons+='DomainControllerOutsideScope' }
    if ($mode -eq 'DomainHierarchy' -and !$domain.PartOfDomain) { $reasons+='DomainMembershipRequired' }
    if ($plan.Missing.Count) { $reasons+='IncompleteNtpClientRegistration' }
    if (!(Test-SyncConfiguration $snapshot $mode)) { $reasons+='ConfigurationMismatch' }
    $netlogon='NotApplicable'
    if ($domain.PartOfDomain) {
        $ns=Get-CimInstance -ClassName Win32_Service -Filter "Name='Netlogon'" -OperationTimeoutSec 15 -ErrorAction Stop
        $netlogon=if ($ns) { "$($ns.StartMode) / $($ns.State)" } else { 'Missing' }
        if (!$ns -or $ns.State -ne 'Running' -or $ns.StartMode -ne 'Auto') { $reasons+='NetlogonRequiresReview' }
    }
    if (!$service.Exists -or $service.State -ne 'Running' -or $service.StartMode -ne 'Auto') { $reasons+='TimeServiceRequiresReview' }
    $status=Get-TimeStatusSnapshot
    $health=Test-TimeHealth $status $mode
    $reasons+=$health.Reasons
    $advisories=@(Get-HealthAdvisories $status $health)
    $framework=Test-Path -LiteralPath $MaintenanceFrameworkPath -PathType Leaf
    if (!$framework) { $advisories+='Required maintenance framework file missing.' }
    [pscustomobject][ordered]@{
        ComputerName=$env:COMPUTERNAME; ScriptVersion=$script:ScriptVersion; Mode='AuditOnly'
        Result=if ($reasons.Count -or $advisories.Count) { 'Review' } else { 'Healthy' }
        Domain=$domain.Domain; ResolvedSyncMode=$mode; Netlogon=$netlogon
        ServiceState=$service.State; ServiceStartMode=$service.StartMode
        LocalType=$snapshot.Type; PolicyType=$snapshot.Policy.Type; ReportedType=$status.ReportedType
        NtpClientEnabled=$snapshot.NtpClientEnabled; PolicyEnabled=$snapshot.Policy.Enabled
        MissingProviderValues=$plan.Missing -join ', '; Source=$status.Source
        Stratum=$status.Stratum; LeapIndicator=$status.LeapIndicator
        LastSuccessfulSyncUtc=$status.LastSuccessfulSyncTime; SyncAgeHours=$status.SyncAgeHours
        OffsetMilliseconds=$status.ClockOffsetMilliseconds; LastSyncError=$status.LastSyncError
        Reasons=$reasons -join ', '; Advisories=$advisories -join ' '
        ChangesRequested=$false; ResyncRequested=$false; ReportsPublished=$false
    }
}

function Write-JsonAtomically {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$Json)
    # Prepare a complete file on the same volume. Do not delete a good snapshot before replacement.
    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $tmp = $file + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Json)
        $stream = [IO.File]::Open($tmp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        if ([IO.File]::ReadAllText($tmp) -cne $Json) { throw "Snapshot read-back failed for $Path." }
        if ([IO.File]::Exists($file)) {
            [IO.File]::Replace($tmp,$file,[System.Management.Automation.Language.NullString]::Value)
        } else { [IO.File]::Move($tmp,$file) }
    } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}

function Write-TimeTelemetryLine {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$JsonLine)
    # Allow a void-returning framework. Explicit failure must reach the caller.
    $responses = @(Write-MaintenanceTelemetryLine -Path $Path -JsonLine $JsonLine -ErrorAction Stop)
    foreach ($response in $responses) {
        if ($null -eq $response) { continue }
        if ($response -is [bool] -and -not $response) { throw 'The maintenance framework rejected the telemetry append.' }
        if ($response -is [Collections.IDictionary]) {
            if ($response.Contains('Success') -and $false -eq $response['Success']) { throw 'Telemetry append failed.' }
        } elseif ($response.PSObject.Properties['Success'] -and $false -eq $response.Success) {
            throw 'Telemetry append failed.'
        }
    }
}

function Set-TimeReportingFailure {
    param($Event,[string]$Problem)
    $script:ReportingProblems+=$Problem
    $Event['ReportingErrors']=@($script:ReportingProblems)
    # Preserve the primary failure and the established Script 10 exit codes.
    if ($Event.OperationExitCode -eq 0) {
        $Event.Status='TelemetryFailure'
        $Event.OverallResult='TelemetryFailure'
        $Event.ExitCode=1
        $Event.FailureMessage=$script:ReportingProblems -join ' | '
    }
    Write-Warning $Problem
}

function Write-Telemetry {
    param([Parameter(Mandatory)]$Event)
    $Event['OperationStatus']=$Event.Status
    $Event['OperationResult']=$Event.OverallResult
    $Event['OperationExitCode']=$Event.ExitCode
    $Event['ReportingErrors']=@()
    $Event['TextPublished']=$script:TextPublished
    $Event['FailureStage']=$script:FailureStage
    $Event['FailureLine']=$script:FailureLine
    if ($script:LogIssue) { Set-TimeReportingFailure $Event $script:LogIssue }
    if (!$script:TextPublished) {
        $Event.TextLogPath=$RuntimeLogPath
        Set-TimeReportingFailure $Event $script:PublishIssue
    }
    $saved=$false
    try {
        Write-JsonAtomically -Path $LatestJsonPath -Json (ConvertTo-Json -InputObject $Event -Depth 16)
        $saved=$true
    } catch {
        Set-TimeReportingFailure $Event "Latest JSON publication failed. $($_.Exception.Message)"
    }
    try {
        Write-TimeTelemetryLine -Path $TelemetryPath -JsonLine (ConvertTo-Json -InputObject $Event -Depth 16 -Compress)
    } catch {
        Set-TimeReportingFailure $Event "Maintenance telemetry append failed. $($_.Exception.Message)"
        if ($saved) {
            try { Write-JsonAtomically -Path $LatestJsonPath -Json (ConvertTo-Json -InputObject $Event -Depth 16) }
            catch { Write-Warning "Cannot record the append failure in the local snapshot. $($_.Exception.Message)" }
        }
    }
    $script:FinalExitCode=[int]$Event.ExitCode
    $script:FinalStatus=$Event.Status
    $script:OverallResult=$Event.OverallResult
}

function New-StringArrayForJson {
    param([object[]]$Values)

    [string[]]$items = @(
        $Values |
        ForEach-Object { [string]$_ } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function Convert-ChangeForTelemetry {
    param(
        [Parameter(Mandatory)]
        [object]$Change
    )

    $beforeValue = $null
    $afterValue  = $null
    $beforeJson  = $null
    $afterJson   = $null

    $before = $Change.Before
    $after  = $Change.After

    $beforeIsComplex = $false
    $afterIsComplex  = $false

    if ($null -ne $before) {
        $beforeIsComplex = (
            $before -is [System.Collections.IDictionary] -or
            ($before -is [System.Collections.IEnumerable] -and -not ($before -is [string])) -or
            ($before -is [pscustomobject])
        )
    }

    if ($null -ne $after) {
        $afterIsComplex = (
            $after -is [System.Collections.IDictionary] -or
            ($after -is [System.Collections.IEnumerable] -and -not ($after -is [string])) -or
            ($after -is [pscustomobject])
        )
    }

    if ($beforeIsComplex) {
        try {
            $beforeJson = $before | ConvertTo-Json -Depth 8 -Compress
        }
        catch {
            $beforeJson = [string]$before
        }
    }
    elseif ($null -ne $before) {
        $beforeValue = [string]$before
    }

    if ($afterIsComplex) {
        try {
            $afterJson = $after | ConvertTo-Json -Depth 8 -Compress
        }
        catch {
            $afterJson = [string]$after
        }
    }
    elseif ($null -ne $after) {
        $afterValue = [string]$after
    }

    [pscustomobject]@{
        Component   = [string]$Change.Component
        Changed     = [bool]$Change.Changed
        Verified    = [bool]$Change.Verified
        BeforeValue = $beforeValue
        AfterValue  = $afterValue
        BeforeJson  = $beforeJson
        AfterJson   = $afterJson
    }
}

function New-TelemetryEvent {
    param(
        $DomainInformation,
        $WindowsInformation,
        $ServiceBefore,
        $ServiceAfter,
        $ConfigurationResult,
        $StatusBefore,
        $StatusAfter,
        $HealthResult,
        $ResyncResult,
        $RecentEvents,
        [string]$ResolvedMode
    )

    $endTime = Get-Date
    [ordered]@{
        '@timestamp'       = $endTime.ToUniversalTime().ToString('o')
        EventType          = 'maintenance.execution'
        MaintenanceArea    = 'time_synchronization'
        ComputerName       = $env:COMPUTERNAME
        Domain             = if ($DomainInformation) { $DomainInformation.Domain } else { $env:USERDOMAIN }
        ScriptName         = $script:ScriptName
        ScriptVersion      = $script:ScriptVersion
        RunId              = $script:RunId
        Status             = $script:FinalStatus
        OverallResult      = $script:OverallResult
        ExitCode           = $script:FinalExitCode
        StartTime          = $script:StartTime.ToUniversalTime().ToString('o')
        EndTime            = $endTime.ToUniversalTime().ToString('o')
        DurationSeconds    = [math]::Round($script:Elapsed.Elapsed.TotalSeconds,3)
        ChangedCount       = @($script:Changes | Where-Object { $_.Changed }).Count
        ErrorCount         = $script:Errors.Count
        WarningCount       = $script:Warnings.Count
        FailureMessage     = $script:FailureMessage
        TextLogPath        = $PublishedLogPath

        time_synchronization = [ordered]@{
            Execution = [ordered]@{
                RunningAccount  = $script:Identity.Account
                RunningAsSystem = $script:Identity.IsSystem
                IsAdministrator = $script:Identity.IsAdministrator
                EventQuery      = $script:EventQuery
                Errors          = @($script:Errors | ForEach-Object { [string]$_ })
                Warnings        = @($script:Warnings | ForEach-Object { [string]$_ })
            }

            NtpClientRepair = $script:NtpClientRepair
            Configuration = [ordered]@{
                RequestedSyncMode  = $SyncMode
                ResolvedSyncMode   = $ResolvedMode
                ManualNtpServers   = New-StringArrayForJson -Values $(if ($ResolvedMode -eq 'Manual') { @($NtpServers) } else { @() })
                MaximumSyncAgeHours = $MaximumSyncAgeHours
                ClockOffsetAlertThresholdMilliseconds = $ClockOffsetAlertThresholdMilliseconds
                ResyncAttemptsConfigured = $ResyncAttempts
                DomainInformation = $DomainInformation
                TimeConfiguration = $ConfigurationResult
                InitialSnapshot = $script:InitialConfiguration
                FinalSnapshot   = $script:FinalConfiguration
            }

            Health = [ordered]@{
                ClockOffsetBeforeMilliseconds = if ($StatusBefore) { $StatusBefore.ClockOffsetMilliseconds } else { $null }
                AbsoluteClockOffsetBeforeMilliseconds = if ($StatusBefore) { $StatusBefore.AbsoluteClockOffsetMilliseconds } else { $null }
                ClockOffsetAfterMilliseconds = if ($StatusAfter) { $StatusAfter.ClockOffsetMilliseconds } else { $null }
                AbsoluteClockOffsetAfterMilliseconds = if ($StatusAfter) { $StatusAfter.AbsoluteClockOffsetMilliseconds } else { $null }
                ClockOffsetExceedsThreshold = if ($StatusAfter -and $null -ne $StatusAfter.AbsoluteClockOffsetMilliseconds) {
                    [bool]($StatusAfter.AbsoluteClockOffsetMilliseconds -gt $ClockOffsetAlertThresholdMilliseconds)
                }
                else {
                    $null
                }
                TimeHealth = $HealthResult
            }

            Windows          = $WindowsInformation
            ServiceBefore    = $ServiceBefore
            ServiceAfter     = $ServiceAfter
            TimeStatusBefore = $StatusBefore
            TimeStatusAfter  = $StatusAfter
            Resync           = $ResyncResult
            Changes          = @(
                $script:Changes |
                ForEach-Object { Convert-ChangeForTelemetry -Change $_ }
            )
            CommandResults   = @($script:CommandResults)
            RecentTimeEvents = @($RecentEvents)
        }
    }
}

# Entry point. Audits run before framework initialization and log rotation.
if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or ![Environment]::Is64BitProcess) {
    Write-Warning 'Use 64-bit Windows PowerShell on the target workstation.'
    exit 1
}
if ($PSBoundParameters.ContainsKey('AuditOnly') -and !$AuditOnly) { throw 'Omit the audit switch to request live maintenance.' }
if ($AuditOnly) {
    try {
        $audit=Invoke-TimeAudit
        $audit
        if ($audit.Result -eq 'Review') { exit 2 }
        exit 0
    } catch { Write-Warning "Time audit failed. $($_.Exception.Message)"; exit 1 }
}
$lock=$null
$ownsLock=$false
try {
    $script:Identity=Get-TimeExecutionIdentity
    if (!$script:Identity.IsAdministrator) { throw 'Run scheduled maintenance under SYSTEM or use an elevated Windows PowerShell window.' }
    $lock=New-Object Threading.Mutex($false,'Global\Compton.10.SyncSystemTime')
    try { $ownsLock=$lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsLock=$true }
    if (!$ownsLock) { Write-Warning 'Script 10 is already running. Its log and time configuration are unchanged.'; exit 1 }

    Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

    $requiredFrameworkVersion = [version]'2.4.0'
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

    if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
        throw "Script 10 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
    }

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -AdditionalPatterns @(
            '10_Sync_System_Time.log',
            '*-10_Sync_System_Time-*.log'
        ) | Out-Null

    if (-not (Test-Path -LiteralPath $DedicatedStagingRoot -PathType Container)) {
        New-Item -Path $DedicatedStagingRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -StagingRoot $DedicatedStagingRoot `
        -ComputerName $env:COMPUTERNAME `
        -Timestamp $script:StartTime

    $RuntimeLogPath = [string]$LogSession.WorkingPath
    $PublishedLogPath = [string]$LogSession.PublishedPath
    Ensure-Directory -Path $LogDirectory
    Write-Log -Message ('Starting {0} version {1}. Run ID: {2}' -f $script:ScriptName, $script:ScriptVersion, $script:RunId)
    Write-Log -Message ('Active staged text log: {0}' -f $RuntimeLogPath)
    Write-Log -Message ('Dedicated staging root: {0}' -f $DedicatedStagingRoot)
    Write-Log -Message ('Completed text log publish path: {0}' -f $PublishedLogPath)

    $domainInfo = $null
    $windowsInfo = $null
    $serviceBefore = $null
    $serviceAfter = $null
    $configurationResult = $null
    $statusBefore = $null
    $statusAfter = $null
    $healthResult = $null
    $resyncResult = $null
    $recentEvents = @()
    $resolvedMode = $null
    $stage='Membership'
    try {
        $domainInfo=Get-DomainInformation
        if ($domainInfo.DomainRole -ge 4) { throw 'Endpoint time maintenance cannot modify domain controllers.' }
        $resolvedMode=Resolve-SyncMode -RequestedMode $SyncMode -DomainInfo $domainInfo
        if ($resolvedMode -eq 'DomainHierarchy' -and !$domainInfo.PartOfDomain) { throw 'DomainHierarchy requires a domain-joined workstation.' }
        if ($resolvedMode -eq 'Manual') { $null=Get-ManualPeerList $NtpServers }
        Write-Log "Resolved synchronization mode $resolvedMode."
        try { $windowsInfo=Get-WindowsInformation } catch { Add-WarningMessage "Optional operating system inventory unavailable. $($_.Exception.Message)" }

        $stage='InitialObservation'
        $serviceBefore=Get-ServiceSnapshot
        $statusBefore=Get-TimeStatusSnapshot
        Write-Log "Windows Time initially $($serviceBefore.State), startup $($serviceBefore.StartMode)."
        Write-TimeStatusSummary -Label 'before' -Status $statusBefore
        if (!$serviceBefore.Exists) { throw 'The Windows Time service is missing.' }
        $stage='ProviderPreflight'
        $script:InitialConfiguration=Get-TimeConfigurationSnapshot
        $preflight=Get-RegistrationPlan $script:InitialConfiguration $resolvedMode
        $script:NtpClientRepair.Missing=$preflight.Missing
        $script:NtpClientRepair.Issues=$preflight.Issues
        if (!$preflight.Approved) {
            $script:NtpClientRepair.Status='ReviewRequired'
            throw "Review required before making changes. $($preflight.Issues -join ', ')"
        }
        $stage='Netlogon'
        Ensure-DomainNetlogonService -DomainInfo $domainInfo
        $stage='NtpClientRegistration'
        Repair-NtpClientRegistration -Mode $resolvedMode
        $stage='TimeService'
        Set-TimeServiceStartup
        $null=Start-TimeServiceVerified
        Write-Log 'Verified Windows Time is Automatic and Running.' SUCCESS

        $stage='Configuration'
        $configurationResult=Set-TimeConfiguration -ResolvedMode $resolvedMode
        Write-Log "Verified configuration type $($configurationResult.After.EffectiveType). Configuration update requested $($configurationResult.UpdateRequested)."
        $stage='Resynchronization'
        $timer=[Diagnostics.Stopwatch]::StartNew()
        $resyncResult=Invoke-TimeResynchronization
        if ($resyncResult.Success) {
            Write-Log "Windows returned success for request $($resyncResult.Attempts). Checking the time source and sync timestamp."
            if ($resyncResult.AnyAccessDenied) { Add-WarningMessage 'Rediscovery was denied. A later plain resync request succeeded.' }
        } elseif ($resyncResult.AccessDenied -and !$resyncResult.OtherFailure) {
            Add-WarningMessage 'Windows denied forced resynchronization (0x80070005). Checking the existing sample without changing permissions.'
        } else {
            $last=$resyncResult.Results[-1]
            Add-ErrorMessage "Resync request failed after $($resyncResult.Attempts) attempts. Exit $($last.ExitCode). $($last.Exception) $($last.Output -join ' ')"
        }
        $stage='FinalObservation'
        $observation=Wait-TimeObservation -Before $statusBefore -Resync $resyncResult -Mode $resolvedMode -Timer $timer
        $timer.Stop()
        $statusAfter=$observation.Status
        $healthResult=$observation.Health
        $serviceAfter=Get-ServiceSnapshot
        if ($serviceAfter.State -ne 'Running' -or $serviceAfter.StartMode -ne 'Auto') { throw 'Final Windows Time state is not Automatic and Running.' }
        $script:FinalConfiguration=Get-TimeConfigurationSnapshot
        $finalPlan=Get-RegistrationPlan $script:FinalConfiguration $resolvedMode
        if (!$finalPlan.Approved -or $finalPlan.Missing.Count -or !(Test-SyncConfiguration $script:FinalConfiguration $resolvedMode)) {
            $healthResult.Healthy=$false
            $healthResult.Reasons+='ConfigurationChangedDuringRun'
            $resyncResult.Observation='ConfigurationChangedDuringRun'
        }
        Write-TimeStatusSummary -Label 'after' -Status $statusAfter
        foreach ($problem in $healthResult.Reasons) { Add-ErrorMessage "Time health check failed. $problem." }
        foreach ($advisory in @(Get-HealthAdvisories $statusAfter $healthResult)) { Add-WarningMessage $advisory }
        if ($healthResult.Healthy -and $resyncResult.Success -and !$resyncResult.FreshSampleObserved) {
            Add-WarningMessage 'A recent existing sample is usable. No new synchronization timestamp was observed after the request.'
        }
        if ($healthResult.Healthy -and $resyncResult.FreshSampleObserved) { Write-Log 'A new, healthy time sample was observed.' SUCCESS }
        if ($script:Errors.Count) {
            $script:FinalStatus='Failed'
            $script:OverallResult='SynchronizationFailed'
            $script:FinalExitCode=2
            $script:FailureMessage=$script:Errors -join ' | '
            $script:FailureStage=if (!$resyncResult.Success -and $resyncResult.OtherFailure) { 'Resynchronization' } else { $stage }
        } else {
            $changed=@($script:Changes | Where-Object { $_.Changed }).Count
            $script:FinalStatus=if ($script:Warnings.Count) { 'SuccessWithWarnings' } else { 'Success' }
            $script:OverallResult=if (!$resyncResult.FreshSampleObserved) { 'ExistingSynchronizationHealthy' }
                elseif ($changed) { 'ConfiguredAndSynchronized' } else { 'AlreadyCompliant' }
            $script:FinalExitCode=0
        }
    } catch {
        $script:FailureStage=$stage
        $script:FailureLine=$_.InvocationInfo.ScriptLineNumber
        $script:FailureMessage=$_.Exception.Message
        $script:FinalStatus='Failed'
        $script:OverallResult='Failed'
        $script:FinalExitCode=1
        Add-ErrorMessage "$stage failed at line $script:FailureLine. $script:FailureMessage"
        if (!$serviceAfter) { try { $serviceAfter=Get-ServiceSnapshot } catch {} }
        if (!$statusAfter) { try { $statusAfter=Get-TimeStatusSnapshot } catch {} }
        if (!$script:FinalConfiguration) { try { $script:FinalConfiguration=Get-TimeConfigurationSnapshot } catch {} }
    }

    # A quiet System log is a valid result. Read events once, even on failure.
    try { $recentEvents=@(Get-RecentTimeServiceEvents -Hours 24) }
    catch { Add-WarningMessage "Time event collection failed. $($_.Exception.Message)" }
    if ($script:Warnings.Count -gt 0 -and $script:FinalStatus -eq 'Success') { $script:FinalStatus='SuccessWithWarnings' }
    $changedCount=@($script:Changes | Where-Object { $_.Changed }).Count
    Write-Log "Windows Time operation $script:OverallResult. Changed components $changedCount. Exit $script:FinalExitCode." $(if ($script:FinalExitCode) { 'ERROR' } else { 'INFO' })
    try {
        $publishResult=Publish-MaintenanceLog -LogSession $LogSession -ErrorAction Stop
        if (!$publishResult.Published) { throw "Staged text log remains at $RuntimeLogPath." }
        $script:TextPublished=$true
        Write-Host "Published completed Script 10 log $PublishedLogPath"
    } catch { $script:PublishIssue="Text log publication failed. $($_.Exception.Message)" }

    $arguments=@{
        DomainInformation=$domainInfo; WindowsInformation=$windowsInfo
        ServiceBefore=$serviceBefore; ServiceAfter=$serviceAfter; ConfigurationResult=$configurationResult
        StatusBefore=$statusBefore; StatusAfter=$statusAfter; HealthResult=$healthResult
        ResyncResult=$resyncResult; RecentEvents=$recentEvents; ResolvedMode=$resolvedMode
    }
    $event=New-TelemetryEvent @arguments
    Write-Telemetry -Event $event
    Write-Host "Script 10 completed with $script:FinalStatus, result $script:OverallResult, exit $script:FinalExitCode."
} catch {
    if ($script:FinalExitCode -eq 0) { $script:FinalExitCode=1 }
    Write-Warning "Script 10 initialization or reporting failed. $($_.Exception.Message) $($_.InvocationInfo.PositionMessage)"
} finally {
    if ($ownsLock) { $lock.ReleaseMutex() }
    if ($lock) { $lock.Dispose() }
}
exit $script:FinalExitCode
