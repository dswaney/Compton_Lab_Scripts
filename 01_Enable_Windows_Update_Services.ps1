# TechConsoleForcePatch: 1.0.0
# =====================================================================
# ScriptName: 01_Enable_Windows_Update_Services.ps1
# ScriptVersion: 2.8.13
# LastUpdated: 2026-12-18
# Purpose: Restore Windows Update services, tasks, policy settings,
#          and check the Windows Event Log service;
#          verify required services are running, retry startup failures
#          up to 4 total attempts, and force a reboot if critical
#          services still refuse to start.
# Changes:  v2.8.13 verifies restored controls, distinguishes lookup errors and checks reboot and telemetry results.
#           v2.8.12 checks the sc.exe config exit code before reporting startup configuration success.
#           v2.8.10 configures EventLog Automatic/restart recovery, starts it if stopped,
#           and publishes bounded service/crash diagnostics through existing Elastic NDJSON.
#           v2.8.9 adds -ManualUpdateRepair: skip script refresh, task registration,
#           and Secure Boot coordination; leave reboot decisions to script 07.
#           v2.8.8 restores the optional Microsoft Update Health service.
#           v2.8.6 verifies Medic native exit codes and restores SIH healing tasks.
#           v2.8.5 aligns updater-task validation and repair with the 01:00 Sunday master schedule.
#           v2.8.4 guarantees structured failure telemetry for bootstrap/framework/privilege/runtime failures.
#           Adds FailureStage and FailureMessage fields and ensures service-recovery reboot failures pass through finally.
#           v2.8.3 uses Maintenance.Framework v2.4 staged text logging so Elastic only sees the completed immutable log.
# Fix:      Removed StartWhenAvailable from task creation and added direct
# =====================================================================

[CmdletBinding()]
param([switch]$ManualUpdateRepair,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$script:ScriptName       = '01_Enable_Windows_Update_Services.ps1'
$script:ScriptVersion    = '2.8.13'
$script:ExecutionStart   = Get-Date
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:ExitCode         = 0
$script:FinalStatus      = 'Running'
$script:RebootInitiated  = $false
$script:RebootReason     = $null
$script:TaskReconcileStatus = 'NotRun'
$script:ServiceNames     = @('wuauserv','bits','dosvc','UsoSvc','WaaSMedicSvc','CryptSvc','msiserver','uhssvc')
$script:ServiceStateBefore = @()
$script:ServiceStateAfter  = @()
$script:PolicyConflictsBefore = @()
$script:TelemetryDirectory = 'C:\Logs'
$script:NdjsonPath = Join-Path $script:TelemetryDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestJsonPath = Join-Path $script:TelemetryDirectory '01_Enable_Windows_Update_Services.latest.json'
$script:LogPath = $null
$script:PublishedLogPath = $null
$script:LogSession = $null
$script:FailureStage = $null
$script:FailureMessage = $null
$script:BootstrapExitCode = $null
$script:EventLogDiagnosticRunId = [guid]::NewGuid().ToString()
$script:EventLogHealth = [ordered]@{
    Attempted=$false; Healthy=$false; RecoveryConfigurationApplied=$false; StartAttempted=$false
    RecoveryResetSeconds=86400; RecoveryRestartDelaysSeconds=@(60,120,300); RecoveryNonCrashFailures=$true
    Before=$null; After=$null; NativeBefore=@(); NativeAfter=@(); ConfigurationResults=@(); StartResults=@()
    RepairErrors=@(); CollectionErrors=@(); CollectionNotes=@(); EvidenceCount=0
    SystemDriveFreeBytes=$null; SystemDriveSizeBytes=$null; LogDirectorySddl=$null; ServiceDll=$null
}



# Load the shared framework from the same directory as this script.
# ============================================================================
# BOOTSTRAP THE LATEST 00 UPDATER BEFORE IMPORTING MAINTENANCE.FRAMEWORK
# ============================================================================
# Older lab computers may have an incomplete updater or may not yet have
# Maintenance.Framework.psm1. Refresh and run 00 first so C:\Scripts is
# synchronized before script 01 depends on any shared maintenance components.


$script:RestoreChecked=$false
$script:RestoreFailures=@()
$script:RestoreServiceFailures=@()
$script:RestorePolicyResults=@()
$script:UpdateTaskResults=@()
$script:HealthOptionalAbsent=$false
$script:HealthExpectedMode=$null
$script:DeliveryStarted=$false
$script:CoordinatorRebootRequested=$false

function Write-EarlyFailureTelemetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FailureStage,
        [Parameter(Mandatory)][string]$FailureMessage,
        [int]$ExitCode = 1
    )

    try {
        if (-not (Test-Path -LiteralPath $script:TelemetryDirectory -PathType Container)) {
            New-Item -Path $script:TelemetryDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }

        $end = Get-Date
        $duration = [math]::Round(($end - $script:ExecutionStart).TotalSeconds, 3)
        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try { $domain = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Domain } catch { $domain = $null }
        }

        # Keep the same top-level schema already used by Script 01 so the existing
        # compton-maintenance-json pipeline and mappings can ingest the failure.
        $event = [ordered]@{
            EventType                = 'maintenance.execution'
            ComputerName             = $env:COMPUTERNAME
            Domain                   = $domain
            ScriptName               = $script:ScriptName
            ScriptVersion            = $script:ScriptVersion
            Status                   = 'Failed'
            ExitCode                 = $ExitCode
            StartTime                = $script:ExecutionStart.ToString('o')
            EndTime                  = $end.ToString('o')
            DurationSeconds          = $duration
            ErrorCount               = 1
            WarningCount             = $script:WarningCount
            Timestamp                = (Get-Date).ToUniversalTime().ToString('o')
            FailureStage             = $FailureStage
            FailureMessage           = $FailureMessage
            RebootInitiated          = $false
            RebootReason             = $null
            TaskReconciliationStatus = 'NotRun'
            PolicyConflictDetected   = $false
            ServicesChecked          = 0
            ServicesRepairedCount    = 0
            ApprovedServiceState     = $false
            TextLogPath              = $null
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 8 -Compress
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $line = $jsonCompact + [Environment]::NewLine

        # Retry because Elastic/file readers can briefly hold the telemetry file.
        $written = $false
        $lastError = $null
        for ($attempt = 1; $attempt -le 10; $attempt++) {
            try {
                [System.IO.File]::AppendAllText($script:NdjsonPath, $line, $utf8NoBom)
                $written = $true
                break
            }
            catch {
                $lastError = $_.Exception.Message
                Start-Sleep -Milliseconds 250
            }
        }

        if (-not $written) {
            throw "Unable to append early failure telemetry after 10 attempts: $lastError"
        }

        try {
            [System.IO.File]::WriteAllText(
                $script:LatestJsonPath,
                ($event | ConvertTo-Json -Depth 8),
                $utf8NoBom
            )
        }
        catch {
            Write-Host "Early failure latest.json write failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }

        Write-Host ("Early failure telemetry written. Stage={0}; ExitCode={1}" -f $FailureStage, $ExitCode) -ForegroundColor Yellow
    }
    catch {
        Write-Host "CRITICAL: Early failure telemetry could not be written: $($_.Exception.Message)" -ForegroundColor Red
    }
}


function Invoke-LatestUpdaterBootstrap {
    [CmdletBinding()]
    param()

    $localScriptsRoot = 'C:\Scripts'
    $localUpdaterPath = Join-Path $localScriptsRoot '00_Update-Scripts-FromShare.ps1'

    $sourceRoots = @(
        '\\primary.example.invalid\ExampleScripts'
    )

    $sourceRoot = $null

    foreach ($candidate in $sourceRoots) {
        try {
            if (Test-Path -LiteralPath $candidate -PathType Container -ErrorAction Stop) {
                $sourceRoot = $candidate
                break
            }
        }
        catch {
            # Try the next source.
        }
    }

    if ([string]::IsNullOrWhiteSpace($sourceRoot)) {
        throw ('Updater bootstrap source is unavailable: {0}' -f ($sourceRoots -join ', '))
    }

    $sourceUpdaterPath = Join-Path $sourceRoot '00_Update-Scripts-FromShare.ps1'

    if (-not (Test-Path -LiteralPath $sourceUpdaterPath -PathType Leaf)) {
        throw "Updater bootstrap failed because the source updater does not exist: $sourceUpdaterPath"
    }

    if (-not (Test-Path -LiteralPath $localScriptsRoot -PathType Container)) {
        New-Item -Path $localScriptsRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    # Refuse to replace a working local updater with a syntactically broken source copy.
    $tokens = $null
    $parseErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile(
        $sourceUpdaterPath,
        [ref]$tokens,
        [ref]$parseErrors
    )

    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $summary = @(
            $parseErrors |
            ForEach-Object { "Line $($_.Extent.StartLineNumber): $($_.Message)" }
        ) -join ' | '

        throw "Updater bootstrap source failed PowerShell parser validation. $summary"
    }

    $sourceHash = (Get-FileHash -LiteralPath $sourceUpdaterPath -Algorithm SHA256 -ErrorAction Stop).Hash
    $localHash = $null

    if (Test-Path -LiteralPath $localUpdaterPath -PathType Leaf) {
        try {
            $localHash = (Get-FileHash -LiteralPath $localUpdaterPath -Algorithm SHA256 -ErrorAction Stop).Hash
        }
        catch {
            $localHash = $null
        }
    }

    if ($localHash -ne $sourceHash) {
        Write-Host "[BOOTSTRAP] Updating local 00 updater from $sourceRoot" -ForegroundColor Yellow

        Copy-Item -LiteralPath $sourceUpdaterPath -Destination $localUpdaterPath -Force -ErrorAction Stop
        Unblock-File -LiteralPath $localUpdaterPath -ErrorAction SilentlyContinue

        $copiedHash = (Get-FileHash -LiteralPath $localUpdaterPath -Algorithm SHA256 -ErrorAction Stop).Hash

        if ($copiedHash -ne $sourceHash) {
            throw 'Updater bootstrap copy verification failed: the local 00 updater does not match the source copy.'
        }

        Write-Host '[BOOTSTRAP] Latest 00 updater copied successfully.' -ForegroundColor Green
    }
    else {
        Write-Host '[BOOTSTRAP] Local 00 updater already matches the deployment share.' -ForegroundColor Green
    }

    Write-Host '[BOOTSTRAP] Running 00 updater before continuing script 01...' -ForegroundColor Cyan

    $arguments = @(
        '-NoLogo',
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy', 'Bypass',
        '-File', ('"{0}"' -f $localUpdaterPath)
    )

    $bootstrapProcess = Start-Process `
        -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
        -ArgumentList $arguments `
        -WorkingDirectory $localScriptsRoot `
        -Wait `
        -PassThru `
        -WindowStyle Hidden

    if ($bootstrapProcess.ExitCode -ne 0) {
        $script:BootstrapExitCode = [int]$bootstrapProcess.ExitCode
        throw "Latest 00 updater returned exit code $($bootstrapProcess.ExitCode). Script 01 will stop because C:\Scripts may be incomplete."
    }

    $frameworkPath = Join-Path $localScriptsRoot 'Maintenance.Framework.psm1'
    if (-not (Test-Path -LiteralPath $frameworkPath -PathType Leaf)) {
        throw "00 updater completed but Maintenance.Framework.psm1 is still missing: $frameworkPath"
    }

    Write-Host '[BOOTSTRAP] 00 updater completed and Maintenance.Framework.psm1 is present. Continuing script 01.' -ForegroundColor Green
}

try {
    if (-not $ManualUpdateRepair) { Invoke-LatestUpdaterBootstrap }
}
catch {
    $script:FinalStatus = 'Failed'
    $script:FailureStage = 'Bootstrap'
    $script:FailureMessage = $_.Exception.Message
    $script:ExitCode = if ($null -ne $script:BootstrapExitCode -and $script:BootstrapExitCode -ne 0) {
        [int]$script:BootstrapExitCode
    }
    else {
        1
    }

    Write-Host ("Script 01 bootstrap failed: {0}" -f $script:FailureMessage) -ForegroundColor Red
    Write-EarlyFailureTelemetry `
        -FailureStage $script:FailureStage `
        -FailureMessage $script:FailureMessage `
        -ExitCode $script:ExitCode

    exit $script:ExitCode
}

try {
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot 'C:\Logs'

    $requiredFrameworkVersion = [version]'2.4.0'
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

    if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
        throw "Script 01 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
    }

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $script:TelemetryDirectory `
        -AdditionalPatterns @(
            '01_Enable_Windows_Update_Services.log',
            '*-01_Enable_Windows_Update_Services-*.log'
        ) | Out-Null

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $script:TelemetryDirectory `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $env:COMPUTERNAME `
        -Timestamp $script:ExecutionStart

    $script:LogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath
}
catch {
    $script:FinalStatus = 'Failed'
    $script:ExitCode = 1
    $script:FailureStage = 'FrameworkInitialization'
    $script:FailureMessage = $_.Exception.Message

    Write-Host ("Script 01 framework initialization failed: {0}" -f $script:FailureMessage) -ForegroundColor Red
    Write-EarlyFailureTelemetry `
        -FailureStage $script:FailureStage `
        -FailureMessage $script:FailureMessage `
        -ExitCode $script:ExitCode

    exit $script:ExitCode
}


function Write-Status {
    param(
        [string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR')]
        [string]$Level = 'INFO'
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    if ($Level -eq 'WARN') { $script:WarningCount++ }
    if ($Level -eq 'ERROR') { $script:ErrorCount++ }

    $elasticLevel = switch ($Level) {
        'OK'    { 'SUCCESS' }
        'WARN'  { 'WARNING' }
        default { $Level }
    }

    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $env:COMPUTERNAME, $elasticLevel, $Message
    $color = switch ($Level) {
        'INFO'  { 'Cyan' }
        'OK'    { 'Green' }
        'WARN'  { 'Yellow' }
        'ERROR' { 'Red' }
    }

    Write-Host $line -ForegroundColor $color

    try {
        $activeLogDirectory = Split-Path -Parent $script:LogPath
        if (-not (Test-Path -LiteralPath $activeLogDirectory -PathType Container)) {
            New-Item -Path $activeLogDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        Write-Host "Unable to write maintenance log: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}


function Get-FileSha256Safe {
    param([Parameter(Mandatory)][string]$Path)

    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
        }
    }
    catch {
    }

    return $null
}

function Get-ServiceTelemetrySnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Names)

    $results = foreach ($name in $Names) {
        try {
            $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='$name'" -ErrorAction Stop
            if ($null -eq $service) {
                [pscustomobject]@{Name=$name;Exists=$false;State='NotFound';StartMode=$null;ProcessId=0}
                continue
            }
            [pscustomobject]@{
                Name        = $name
                Exists      = $true
                State       = [string]$service.State
                StartMode   = [string]$service.StartMode
                ProcessId   = [int]$service.ProcessId
            }
        }
        catch {
            [pscustomobject]@{
                Name        = $name
                Exists      = $false
                State       = 'QueryFailed'
                QueryError  = $_.Exception.Message
                StartMode   = $null
                ProcessId   = 0
            }
        }
    }

    return @($results)
}

# EventLog is an always-on platform service, not a maintenance-window update service.
function Invoke-EventLogScCommand {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $output = @(& "$env:SystemRoot\System32\sc.exe" @Arguments 2>&1)
    $code = [int]$LASTEXITCODE
    return [pscustomobject]@{ Arguments=($Arguments -join ' '); ExitCode=$code; Output=($output -join [Environment]::NewLine) }
}

function Get-EventLogHealthSnapshot {
    try {
        $svc = Get-CimInstance Win32_Service -Filter "Name='EventLog'" -ErrorAction Stop
        if ($null -eq $svc) { throw 'EventLog service was not returned by WMI/CIM.' }
        return [pscustomobject]@{
            CollectedUtc=[datetime]::UtcNow.ToString('o'); State=[string]$svc.State
            StartMode=[string]$svc.StartMode; ProcessId=[int]$svc.ProcessId
            Win32ExitCode=[long]$svc.ExitCode; ServiceSpecificExitCode=[long]$svc.ServiceSpecificExitCode
            StartName=[string]$svc.StartName; PathName=[string]$svc.PathName; QueryError=$null
        }
    }
    catch {
        return [pscustomobject]@{
            CollectedUtc=[datetime]::UtcNow.ToString('o'); State='Unknown'; StartMode='Unknown'
            ProcessId=0; Win32ExitCode=$null; ServiceSpecificExitCode=$null
            StartName=$null; PathName=$null; QueryError=$_.Exception.Message
        }
    }
}

function Initialize-EventLogRecovery {
    $script:EventLogHealth.Attempted = $true
    $script:EventLogHealth.Before = Get-EventLogHealthSnapshot
    Write-Status ("EventLog before repair: State={0}; Startup={1}; Win32ExitCode={2}; ServiceExitCode={3}" -f $script:EventLogHealth.Before.State,$script:EventLogHealth.Before.StartMode,$script:EventLogHealth.Before.Win32ExitCode,$script:EventLogHealth.Before.ServiceSpecificExitCode) 'INFO'
    foreach ($verb in @('qc','qfailure','qfailureflag','queryex')) {
        try {
            $r=Invoke-EventLogScCommand -Arguments @($verb,'EventLog')
            $script:EventLogHealth.NativeBefore += "sc.exe $($r.Arguments) [ExitCode=$($r.ExitCode)] $($r.Output)"
        } catch { $script:EventLogHealth.CollectionErrors += "Before $verb : $($_.Exception.Message)" }
    }
    try {
        $commands = @(
            @('config','EventLog','start=','auto'),
            @('failure','EventLog','reset=','86400','actions=','restart/60000/restart/120000/restart/300000'),
            @('failureflag','EventLog','1')
        )
        foreach ($arguments in $commands) {
            $r=Invoke-EventLogScCommand -Arguments $arguments
            $script:EventLogHealth.ConfigurationResults += "sc.exe $($r.Arguments) [ExitCode=$($r.ExitCode)] $($r.Output)"
            if ($r.ExitCode -ne 0) { throw "sc.exe $($r.Arguments) failed with exit code $($r.ExitCode): $($r.Output)" }
        }
        $script:EventLogHealth.RecoveryConfigurationApplied=$true
        Write-Status 'EventLog recovery configured: restart after 60/120/300 seconds; failure count resets after 86400 seconds; non-crash error failures included; no reboot action.' 'OK'
    }
    catch {
        $script:EventLogHealth.RepairErrors += $_.Exception.Message
        Write-Status "EventLog recovery configuration failed: $($_.Exception.Message)" 'WARN'
    }
    # A recovery policy does not start a service that was already stopped.
    # Use a bounded start-only pass. Never stop, restart, or kill a running EventLog host.
    for ($attempt=1; $attempt -le 3; $attempt++) {
        $current=Get-EventLogHealthSnapshot
        if ($current.State -eq 'Running') { break }
        $script:EventLogHealth.StartAttempted=$true
        try {
            $r=Invoke-EventLogScCommand -Arguments @('start','EventLog')
            $script:EventLogHealth.StartResults += "Attempt $attempt [ExitCode=$($r.ExitCode)] $($r.Output)"
        } catch { $script:EventLogHealth.RepairErrors += $_.Exception.Message }
        $deadline=(Get-Date).AddSeconds(10)
        do {
            Start-Sleep -Seconds 1
            $current=Get-EventLogHealthSnapshot
            if ($current.State -eq 'Running') { break }
        } while ((Get-Date) -lt $deadline)
    }
    $script:EventLogHealth.After=Get-EventLogHealthSnapshot
    if ($script:EventLogHealth.After.State -ne 'Running' -or $script:EventLogHealth.After.StartMode -ne 'Auto') {
        Write-Status "EventLog remains unhealthy: State=$($script:EventLogHealth.After.State); Startup=$($script:EventLogHealth.After.StartMode). See EventLog health telemetry; no additional reboot requested." 'WARN'
    }
}

function Write-EventLogHealthTelemetry {
    if (-not $script:EventLogHealth.Attempted) { return }
    $script:EventLogHealth.After = Get-EventLogHealthSnapshot
    foreach ($verb in @('qc','qfailure','qfailureflag','queryex')) {
        try {
            $r=Invoke-EventLogScCommand -Arguments @($verb,'EventLog')
            $script:EventLogHealth.NativeAfter += "sc.exe $($r.Arguments) [ExitCode=$($r.ExitCode)] $($r.Output)"
        } catch { $script:EventLogHealth.CollectionErrors += "After $verb : $($_.Exception.Message)" }
    }
    try {
        $volume=Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $env:SystemDrive)
        $script:EventLogHealth.SystemDriveFreeBytes=[long]$volume.FreeSpace
        $script:EventLogHealth.SystemDriveSizeBytes=[long]$volume.Size
        $eventDirectory=Join-Path $env:SystemRoot 'System32\winevt\Logs'
        $script:EventLogHealth.LogDirectorySddl=(Get-Acl -LiteralPath $eventDirectory).Sddl
        $parameters=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\EventLog\Parameters' -ErrorAction Stop
        $script:EventLogHealth.ServiceDll=[string]$parameters.ServiceDll
    } catch { $script:EventLogHealth.CollectionErrors += "Environment evidence: $($_.Exception.Message)" }

    $displayName='Windows Event Log'
    try { $displayName=[string](Get-Service EventLog).DisplayName } catch {}
    $servicePattern='(?i)EventLog|Windows Event Log|wevtsvc|'+[regex]::Escape($displayName)
    $queries=@(
        @{Kind='ServiceControl';Log='System';Provider='Service Control Manager';Ids=@(7000,7001,7009,7011,7022,7023,7024,7031,7032,7034,7036,7040);Pattern=$servicePattern},
        @{Kind='EventLogProvider';Log='System';Provider='Microsoft-Windows-Eventlog';Ids=@();Pattern=''},
        @{Kind='EventLogSecurity';Log='Security';Provider='Microsoft-Windows-Eventlog';Ids=@(1100,1101,1102,1104,1105,1108);Pattern=''},
        @{Kind='HostCrash';Log='Application';Provider='';Ids=@(1000,1001,1002);Pattern='(?i)wevtsvc|svchost\.exe|EventLog'}
    )
    foreach ($query in $queries) {
        $job=$null
        try {
            # Isolate queries in a child process so a broken EventLog/RPC cannot hang script 01.
            $job=Start-Job -ArgumentList $query -ScriptBlock {
                param($q)
                $filter=@{LogName=$q.Log;StartTime=(Get-Date).AddDays(-7)}
                if ($q.Provider) { $filter.ProviderName=$q.Provider }
                if ($q.Ids.Count) { $filter.Id=$q.Ids }
                $errors=@()
                $rows=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 1000 -ErrorAction SilentlyContinue -ErrorVariable errors)
                $queryFailures=@($errors | Where-Object {$_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*'} | ForEach-Object {[string]$_})
                $matches=@($rows | Where-Object {
                    -not $q.Pattern -or ($_.ToXml()+' '+$_.Message) -match $q.Pattern
                })
                $selected=@($matches | Select-Object -First 100 | ForEach-Object {
                    $message=[string]$_.Message
                    if ($message.Length -gt 8000) { $message=$message.Substring(0,8000) }
                    [pscustomobject]@{TimeUtc=$_.TimeCreated.ToUniversalTime().ToString('o');LogName=$_.LogName;Provider=$_.ProviderName;Id=[int]$_.Id;RecordId=[long]$_.RecordId;Level=[int]$_.Level;Message=$message}
                })
                [pscustomobject]@{Events=$selected;Errors=$queryFailures;QueryLimitReached=($rows.Count -ge 1000);MatchLimitReached=($matches.Count -gt 100)}
            }
            if ($null -eq (Wait-Job -Job $job -Timeout 20)) { throw "Event query $($query.Kind) timed out after 20 seconds." }
            if ($job.State -ne 'Completed') { throw "Event query $($query.Kind) ended with job state $($job.State)." }
            $result=Receive-Job -Job $job -ErrorAction Stop
            $script:EventLogHealth.CollectionErrors += @($result.Errors)
            if ($result.QueryLimitReached -or $result.MatchLimitReached) { $script:EventLogHealth.CollectionNotes += "$($query.Kind): limited to newest 1000 source records / 100 matches." }
            foreach ($record in @($result.Events)) {
                $evidence=[ordered]@{
                    '@timestamp'=[datetime]::UtcNow.ToString('o');Timestamp=[datetime]::UtcNow.ToString('o')
                    EventType='maintenance.eventlog_evidence';ComputerName=$env:COMPUTERNAME
                    ScriptName=$script:ScriptName;ScriptVersion=$script:ScriptVersion
                    EventLogDiagnosticRunId=$script:EventLogDiagnosticRunId
                    EventLogEvidenceKind=[string]$query.Kind;EventLogEvidenceTime=[string]$record.TimeUtc
                    EventLogEvidenceChannel=[string]$record.LogName;EventLogEvidenceProvider=[string]$record.Provider
                    EventLogEvidenceId=[int]$record.Id;EventLogEvidenceRecordId=[long]$record.RecordId
                    EventLogEvidenceLevel=[int]$record.Level;EventLogEvidenceMessage=[string]$record.Message
                }
                Write-MaintenanceTelemetryLine -Path $script:NdjsonPath -JsonLine ($evidence | ConvertTo-Json -Depth 5 -Compress)
                $script:EventLogHealth.EvidenceCount++
            }
        }
        catch { $script:EventLogHealth.CollectionErrors += "$($query.Kind): $($_.Exception.Message)" }
        finally {
            if ($null -ne $job) {
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
            }
        }
    }
    $script:EventLogHealth.Healthy=($script:EventLogHealth.After.State -eq 'Running' -and $script:EventLogHealth.After.StartMode -eq 'Auto')
    $status=if (-not $script:EventLogHealth.Healthy) {'Failed'} elseif (-not $script:EventLogHealth.RecoveryConfigurationApplied -or $script:EventLogHealth.CollectionErrors.Count) {'SuccessWithWarnings'} else {'Success'}
    foreach ($errorText in @($script:EventLogHealth.CollectionErrors)) { Write-Status "EventLog diagnostics: $errorText" 'WARN' }
    if (-not $script:EventLogHealth.Healthy) { Write-Status 'EventLog is not Running/Automatic at final verification.' 'WARN' }
    $summary=[ordered]@{
        '@timestamp'=[datetime]::UtcNow.ToString('o');Timestamp=[datetime]::UtcNow.ToString('o')
        EventType='maintenance.eventlog_health';ComputerName=$env:COMPUTERNAME
        ScriptName=$script:ScriptName;ScriptVersion=$script:ScriptVersion;Status=$status
        EventLogDiagnosticRunId=$script:EventLogDiagnosticRunId;EventLogHealth=$script:EventLogHealth
    }
    $json=$summary | ConvertTo-Json -Depth 10 -Compress
    Write-MaintenanceTelemetryLine -Path $script:NdjsonPath -JsonLine $json
    $summary | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath (Join-Path $script:TelemetryDirectory '01_EventLog_Health.latest.json') -Encoding UTF8
    Write-Status "EventLog health: Status=$status; Before=$($script:EventLogHealth.Before.State); After=$($script:EventLogHealth.After.State); RecoveryApplied=$($script:EventLogHealth.RecoveryConfigurationApplied); EvidenceCount=$($script:EventLogHealth.EvidenceCount)" $(if ($status -eq 'Success') {'OK'} else {'WARN'})
}

function Get-WindowsUpdatePolicyConflicts {
    [CmdletBinding()]
    param()

    $conflicts = New-Object System.Collections.Generic.List[string]
    $wuPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $auPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

    foreach ($item in @(
        @{ Path = $wuPath; Name = 'WUServer' },
        @{ Path = $wuPath; Name = 'WUStatusServer' },
        @{ Path = $wuPath; Name = 'UpdateServiceUrlAlternate' },
        @{ Path = $wuPath; Name = 'DisableWindowsUpdateAccess' },
        @{ Path = $auPath; Name = 'UseWUServer' }
    )) {
        try {
            $value = (Get-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction Stop).$($item.Name)
            if ($null -ne $value -and $value -notin @(0, '')) {
                $conflicts.Add("$($item.Path)\\$($item.Name)=$value")
            }
        }
        catch { }
    }

    try {
        $noAutoUpdate = (Get-ItemProperty -Path $auPath -Name 'NoAutoUpdate' -ErrorAction Stop).NoAutoUpdate
        if ([int]$noAutoUpdate -ne 0) { $conflicts.Add("$auPath\\NoAutoUpdate=$noAutoUpdate") }
    }
    catch { }

    return @($conflicts)
}

function Write-ExecutionTelemetry {
    [CmdletBinding()]
    param()

    try {
        if (-not (Test-Path -LiteralPath $script:TelemetryDirectory -PathType Container)) {
            New-Item -Path $script:TelemetryDirectory -ItemType Directory -Force | Out-Null
        }

        $end = Get-Date
        $duration = [math]::Round(($end - $script:ExecutionStart).TotalSeconds, 3)
        $afterByName = @{}
        foreach ($service in $script:ServiceStateAfter) { $afterByName[$service.Name] = $service }

        $serviceChanges = foreach ($before in $script:ServiceStateBefore) {
            $after = $afterByName[$before.Name]
            if ($null -ne $after -and ($before.State -ne $after.State -or $before.StartMode -ne $after.StartMode)) {
                [pscustomobject]@{
                    Name            = $before.Name
                    StateBefore     = $before.State
                    StateAfter      = $after.State
                    StartModeBefore = $before.StartMode
                    StartModeAfter  = $after.StartMode
                }
            }
        }

        $servicesFailed = if ($script:RestoreChecked) { $script:RestoreServiceFailures } else { Get-RestoreServiceFailures $script:ServiceStateAfter }
        $servicesFailed = @($servicesFailed | Where-Object { $_ })
        $servicesRunning = @($script:ServiceStateAfter | Where-Object State -eq 'Running' | ForEach-Object Name)
        $policyConflictsAfter = @(Get-WindowsUpdatePolicyConflicts)

        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try { $domain = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Domain } catch { $domain = $null }
        }

        $event = [ordered]@{
            EventType                 = 'maintenance.execution'
            ComputerName              = $env:COMPUTERNAME
            Domain                    = $domain
            ScriptName                = $script:ScriptName
            ScriptVersion             = $script:ScriptVersion
            Status                    = $script:FinalStatus
            ExitCode                  = $script:ExitCode
            StartTime                 = $script:ExecutionStart.ToString('o')
            EndTime                   = $end.ToString('o')
            DurationSeconds           = $duration
            ErrorCount                = $script:ErrorCount
            WarningCount              = $script:WarningCount
            Timestamp                 = (Get-Date).ToUniversalTime().ToString('o')
            FailureStage              = $script:FailureStage
            FailureMessage            = $script:FailureMessage
            RebootInitiated           = $script:RebootInitiated
            RebootReason              = $script:RebootReason
            TaskReconciliationStatus  = $script:TaskReconcileStatus
            PolicyConflictDetected    = ($script:PolicyConflictsBefore.Count -gt 0)
            PolicyConflictAfterDetected = ($policyConflictsAfter.Count -gt 0)
            PolicyConflictsBefore     = @($script:PolicyConflictsBefore)
            PolicyConflictsAfter      = $policyConflictsAfter
            ServicesChecked           = $script:ServiceNames.Count
            ServicesRunningAfter      = $servicesRunning
            ServicesFailed            = $servicesFailed
            ServicesRepairedCount     = @($serviceChanges).Count
            ServiceChanges            = @($serviceChanges)
            ServiceStateBefore        = @($script:ServiceStateBefore)
            ServiceStateAfter         = @($script:ServiceStateAfter)
            ApprovedServiceState      = ($script:RestoreChecked -and $servicesFailed.Count -eq 0)
            RunId                     = $script:EventLogDiagnosticRunId
            UpdateRestoreChecked      = $script:RestoreChecked
            UpdateRestoreFailures     = $script:RestoreFailures
            UpdateTaskResults         = $script:UpdateTaskResults
            UpdateRegistryResults     = $script:RestorePolicyResults
            CoordinatorRebootRequested = $script:CoordinatorRebootRequested
            EventLogState             = if ($script:EventLogHealth.After) { $script:EventLogHealth.After.State } else { 'NotChecked' }
            EventLogRecoveryApplied   = [bool]$script:EventLogHealth.RecoveryConfigurationApplied
            EventLogDiagnosticRunId   = $script:EventLogDiagnosticRunId
            TextLogPath                = $script:PublishedLogPath
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 8 -Compress
        $writeErrors = @()
        try { Write-MaintenanceTelemetryLine -Path $script:NdjsonPath -JsonLine $jsonCompact }
        catch { $writeErrors += "NDJSON: $($_.Exception.Message)" }
        try { $event | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:LatestJsonPath -Encoding UTF8 -ErrorAction Stop }
        catch { $writeErrors += "Latest JSON: $($_.Exception.Message)" }
        if ($writeErrors.Count) { throw ($writeErrors -join ' / ') }
    }
    catch {
        if ($script:ExitCode -eq 0) {
            $script:ExitCode=4
            $script:FinalStatus='TelemetryFailure'
            $script:FailureStage='ExecutionTelemetry'
            $script:FailureMessage=$_.Exception.Message
        }
        Write-Status "Execution telemetry write failed: $($_.Exception.Message)" 'ERROR'
    }
}

function Test-IsAdmin {
    $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-ServiceStartRegistry {
    param(
        [Parameter(Mandatory)]
        [string]$ServiceName,

        [Parameter(Mandatory)]
        [int]$StartValue
    )

    # Only modify the active configuration. ControlSet001 may be inactive.
    $paths = @("HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName")
    foreach ($path in $paths) {
        if (Test-Path $path) {
            try {
                Set-ItemProperty -Path $path -Name Start -Value $StartValue -Type DWord -ErrorAction Stop
                Write-Status "Set registry Start=$StartValue for $ServiceName at $path" 'OK'
            }
            catch {
                Write-Status "Failed setting Start for $ServiceName at $path : $($_.Exception.Message)" 'WARN'
            }
        }
        else {
            Write-Status "Registry path not found for $ServiceName at $path" 'WARN'
        }
    }
}

function Set-ServiceStartupAndStart {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('Automatic','Manual')]
        [string]$StartupType
    )

    try {
        $svc = Get-Service -Name $Name -ErrorAction Stop

        try {
            Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
            Write-Status "Set startup type for $Name to $StartupType" 'OK'
        }
        catch {
            Write-Status "Set-Service failed for $Name. Trying sc.exe config..." 'WARN'
            $startValue = if ($StartupType -eq 'Automatic') { 'auto' } else { 'demand' }
            $configOutput = & sc.exe config $Name start= $startValue 2>&1
            $configExitCode = $LASTEXITCODE
            if ($configExitCode -eq 0) {
                Write-Status "Configured startup type for $Name via sc.exe" 'OK'
            }
            else {
                Write-Status "sc.exe config failed for $Name (exit $configExitCode): $($configOutput -join ' ')" 'WARN'
            }
        }

        try {
            Start-Service -Name $Name -ErrorAction Stop
            Write-Status "Started service: $Name" 'OK'
        }
        catch {
            Write-Status "Could not start service $Name immediately: $($_.Exception.Message)" 'WARN'
        }
    }
    catch {
        Write-Status "Service not found or inaccessible: $Name" 'WARN'
    }
}

function Get-ServiceStateSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    try {
        return (Get-Service -Name $Name -ErrorAction Stop).Status
    }
    catch {
        return $null
    }
}

function Wait-ForServiceRunning {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [int]$TimeoutSeconds = 15
    )

    $stopWatch = [System.Diagnostics.Stopwatch]::StartNew()

    while ($stopWatch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $status = Get-ServiceStateSafe -Name $Name
        if ($status -eq 'Running') {
            return $true
        }

        Start-Sleep -Seconds 2
    }

    return $false
}

function Ensure-ServiceRunningWithRetry {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('Automatic','Manual')]
        [string]$StartupType,

        [int]$MaxAttempts = 4,

        [int]$WaitPerAttemptSeconds = 15
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $currentState = Get-ServiceStateSafe -Name $Name

        if ($currentState -eq 'Running') {
            Write-Status "Service $Name is already running." 'OK'
            return $true
        }

        Write-Status "Attempt $attempt of $MaxAttempts to start service $Name..." 'INFO'

        try {
            Set-ServiceStartupAndStart -Name $Name -StartupType $StartupType
        }
        catch {
            Write-Status "Unexpected error while attempting to start $Name : $($_.Exception.Message)" 'WARN'
        }

        if (Wait-ForServiceRunning -Name $Name -TimeoutSeconds $WaitPerAttemptSeconds) {
            Write-Status "Verified service is running: $Name" 'OK'
            return $true
        }

        $stateAfterWait = Get-ServiceStateSafe -Name $Name
        Write-Status "Service $Name did not reach Running state after attempt $attempt. Current state: $stateAfterWait" 'WARN'

        if ($attempt -lt $MaxAttempts) {
            Start-Sleep -Seconds 5
        }
    }

    Write-Status "Service $Name failed to reach Running state after $MaxAttempts attempts." 'ERROR'
    return $false
}

function Force-RebootNow {
    param(
        [string]$Reason = 'Required Windows Update services failed to start after multiple attempts.'
    )

    $script:FailureStage='ServiceRecovery'
    if ($ManualUpdateRepair) { throw $Reason }
    $script:RebootInitiated = $false
    $script:RebootReason = $Reason
    $script:FinalStatus = 'FailedRebootRequest'
    $script:ExitCode = 1
    $script:FailureStage = 'ServiceRecovery'
    $script:FailureMessage = $Reason
    Write-Status "FORCING REBOOT: $Reason" 'ERROR'

    try {
        shutdown.exe /r /f /t 30 /c "$Reason" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "shutdown.exe returned $LASTEXITCODE" }
        $script:RebootInitiated=$true
        $script:FinalStatus='FailedRebootScheduled' 
        Write-Status "Forced reboot command issued successfully. System will restart in 30 seconds." 'ERROR'
    }
    catch {
        $script:FailureMessage = "$Reason Reboot failed: $($_.Exception.Message)"
        Write-Status "Failed to issue shutdown.exe reboot command: $($_.Exception.Message)" 'ERROR'
    }

    # Throw instead of exiting so the script-level catch/finally can publish
    # structured failure telemetry before the scheduled reboot occurs.
    throw $Reason
}

function Get-UpdateTaskState {
    param([string]$TaskPath,[string]$TaskName)
    try {
        $items = @(Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop)
        if ($items.Count -eq 0) { return 'NotFound' }
        if ($items.Count -ne 1 -or $null -eq $items[0].Settings.Enabled) { return 'QueryFailed' }
        if ($items[0].Settings.Enabled -and $items[0].State -ne 'Disabled') { return 'Enabled' }
        return 'Disabled'
    } catch {
        if ($_.FullyQualifiedErrorId -like 'CmdletizationQuery_NotFound*') { return 'NotFound' }
        Write-Status "Cannot inspect $TaskPath$TaskName : $($_.Exception.Message)" 'WARN'
        return 'QueryFailed'
    }
}

function Enable-ScheduledTaskSafe {
    param([string]$TaskPath,[string]$TaskName)
    $before = Get-UpdateTaskState $TaskPath $TaskName
    $record = [pscustomobject]@{Path=$TaskPath;Name=$TaskName;Before=$before;After=$before;Status='Pending'}
    $script:UpdateTaskResults += $record
    if ($before -eq 'Disabled') {
        try { Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null }
        catch { Write-Status "Task enable failed for $TaskPath$TaskName : $($_.Exception.Message)" 'WARN' }
    }
    Write-Status "Task $TaskPath$TaskName initial state=$before. Final verification follows." 'INFO'
}

function Get-RestoreServiceFailures {
    param($Snapshots)
    foreach ($name in @('wuauserv','bits','dosvc','UsoSvc','WaaSMedicSvc','uhssvc')) {
        $matchesForName = @($Snapshots | Where-Object { $_.Name -eq $name })
        if ($matchesForName.Count -ne 1) { $name; continue }
        $svc = $matchesForName[0]
        if ($name -eq 'uhssvc' -and $svc.State -eq 'NotFound' -and $script:HealthOptionalAbsent) { continue }
        $mode = switch ($name) {
            'uhssvc' { $script:HealthExpectedMode }
            'dosvc' { 'Auto' }
            'UsoSvc' { 'Auto' }
            default { 'Manual' }
        }
        if (!$svc.Exists -or !$mode -or $svc.StartMode -ne $mode) { $name; continue }
        if ($name -eq 'WaaSMedicSvc' -or ($name -eq 'uhssvc' -and $mode -eq 'Manual')) {
            if ($svc.State -notin @('Running','Stopped')) { $name }
            continue
        }
        if ($name -eq 'dosvc' -and $svc.State -eq 'Stopped' -and $script:DeliveryStarted) {
            Write-Status 'DoSvc was verified running and is now stopped with Auto startup. No current transfer is inferred.' 'INFO'
            continue
        }
        if ($svc.State -ne 'Running') { $name }
    }
}

function Test-RestorePolicyValue {
    param([string]$Path,[string]$Name,$Expected)
    $result = [ordered]@{Name=$Name;Path=$Path;Expected=$Expected;Actual=$null;Status='VerificationFailed'}
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($key.GetValueNames() -contains $Name) {
            if ($null -ne $Expected) {
                $result.Actual = $key.GetValue($Name)
                if ($key.GetValueKind($Name) -eq 'DWord' -and $result.Actual -eq $Expected) { $result.Status='Success' }
            } else { $result.Actual='StillPresent' }
        } elseif ($null -eq $Expected) { $result.Status='Success' }
    } catch {
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound' -and $null -eq $Expected) { $result.Status='Success' }
        else { $result.Status='QueryFailed'; Write-Status "Cannot read $Path\$Name : $($_.Exception.Message)" 'WARN' }
    }
    [pscustomobject]$result
}

function Confirm-UpdateRestoration {
    param($Snapshots,[string]$WUPath,[string]$AUPath)
    $script:RestoreServiceFailures = @(Get-RestoreServiceFailures $Snapshots)
    $script:RestorePolicyResults = @(
        Test-RestorePolicyValue $AUPath NoAutoUpdate 0
        Test-RestorePolicyValue $AUPath AUOptions 3
        Test-RestorePolicyValue $AUPath UseWUServer $null
        foreach ($prop in 'WUServer','WUStatusServer','UpdateServiceUrlAlternate','SetProxyBehaviorForUpdateDetection','DisableWindowsUpdateAccess') {
            Test-RestorePolicyValue $WUPath $prop $null
        }
        Test-RestorePolicyValue 'HKLM:\SYSTEM\CurrentControlSet\Services\WaaSMedicSvc' Start 3
    )
    foreach ($entry in $script:UpdateTaskResults) {
        $entry.After = Get-UpdateTaskState $entry.Path $entry.Name
        $entry.Status = if ($entry.Before -eq 'NotFound' -and $entry.After -eq 'NotFound') { 'NotFound' }
            elseif ($entry.After -eq 'Enabled' -and $entry.Before -ne 'QueryFailed') { 'Success' }
            else { 'VerificationFailed' }
    }
    $script:RestoreFailures = @(
        foreach ($name in $script:RestoreServiceFailures) { "Service $name" }
        foreach ($item in $script:RestorePolicyResults) { if ($item.Status -ne 'Success') { "Registry $($item.Path)\$($item.Name)" } }
        foreach ($item in $script:UpdateTaskResults) { if ($item.Status -eq 'VerificationFailed') { "Task $($item.Path)$($item.Name)" } }
        if ($script:UpdateTaskResults.Count -ne 10) { 'Incomplete task inventory' }
        if ($script:ErrorCount -gt 0) { 'Earlier execution errors' }
    )
    $script:RestoreChecked = $true
    if ($script:RestoreFailures.Count) {
        $script:FailureStage='RestoreVerification'
        $script:FailureMessage='Restoration incomplete: ' + ($script:RestoreFailures -join ', ')
        $script:ExitCode=2
        $script:FinalStatus='CompletedWithFailures'
        Write-Status $script:FailureMessage 'ERROR'
    } else {
        $script:FinalStatus=if ($script:WarningCount) { 'SuccessWithWarnings' } else { 'Success' }
        Write-Status 'Update restoration verified for targeted services, applicable tasks and registry controls.' 'OK'
    }
}


function Remove-RegistryValueSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name
    )

    try {
        if (Test-Path $Path) {
            $prop = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $prop) {
                Remove-ItemProperty -Path $Path -Name $Name -ErrorAction Stop
                Write-Status "Removed $Path\$Name" 'OK'
            }
            else {
                Write-Status "Registry value not present: $Path\$Name" 'INFO'
            }
        }
        else {
            Write-Status "Registry path not present: $Path" 'INFO'
        }
    }
    catch {
        Write-Status "Failed to remove $Path\$Name : $($_.Exception.Message)" 'WARN'
    }
}

function Set-RegistryDwordSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [int]$Value
    )

    try {
        if (-not (Test-Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }

        New-ItemProperty -Path $Path -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
        Write-Status "Set $Path\$Name = $Value" 'OK'
    }
    catch {
        Write-Status "Failed to set $Path\$Name : $($_.Exception.Message)" 'ERROR'
    }
}

function Get-ScriptHeaderValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$HeaderName
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    try {
        $pattern = '^\s*#\s*' + [regex]::Escape($HeaderName) + '\s*:\s*(.+?)\s*$'
        $match = Select-String -LiteralPath $Path -Pattern $pattern -CaseSensitive:$false -ErrorAction Stop | Select-Object -First 1
        if ($match -and $match.Matches.Count -gt 0) {
            return $match.Matches[0].Groups[1].Value.Trim()
        }
    }
    catch {
        Write-Status "Unable to read $HeaderName from $Path : $($_.Exception.Message)" 'WARN'
    }

    return $null
}

function Convert-ToVersionObjectSafe {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [string]$VersionText
    )

    if ([string]::IsNullOrWhiteSpace($VersionText)) {
        return [version]'0.0'
    }

    try {
        return [version]$VersionText.Trim()
    }
    catch {
        $cleanVersion = ($VersionText -replace '[^0-9\.]', '').Trim('.')
        if ([string]::IsNullOrWhiteSpace($cleanVersion)) {
            return [version]'0.0'
        }

        try {
            return [version]$cleanVersion
        }
        catch {
            Write-Status "Unable to parse version [$VersionText]. Treating as 0.0." 'WARN'
            return [version]'0.0'
        }
    }
}

function Get-WeeklySundayTriggerSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Triggers
    )

    foreach ($trigger in $Triggers) {
        try {
            $days = [string]$trigger.DaysOfWeek
            $startBoundary = [string]$trigger.StartBoundary
            $startTime = $null

            if (-not [string]::IsNullOrWhiteSpace($startBoundary)) {
                $startTime = ([datetime]$startBoundary).ToString('HH:mm')
            }

            if ($days -match 'Sunday' -and $startTime -eq '01:00') {
                return $true
            }
        }
        catch {
        }
    }

    return $false
}

function Test-CheckForUpdatedScriptsTaskCompliant {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Task,

        [Parameter(Mandatory)]
        [string]$ExpectedScriptPath,

        [Parameter(Mandatory)]
        [string]$ExpectedPowerShellExe
    )

    $issues = New-Object System.Collections.Generic.List[string]

    $action = $Task.Actions | Select-Object -First 1
    if ($null -eq $action) {
        $issues.Add('Task has no action.') | Out-Null
    }
    else {
        $actualExecute = [string]$action.Execute
        $actualArguments = [string]$action.Arguments

        if (($actualExecute -ine $ExpectedPowerShellExe) -and ((Split-Path -Leaf $actualExecute) -ine 'powershell.exe')) {
            $issues.Add("Action executable is not Windows PowerShell. Current: $actualExecute") | Out-Null
        }

        if ($actualArguments -notmatch [regex]::Escape($ExpectedScriptPath)) {
            $issues.Add("Action does not point to expected updater script. Current arguments: $actualArguments") | Out-Null
        }

        if ($actualArguments -notmatch '-NoProfile') {
            $issues.Add('Action is missing -NoProfile.') | Out-Null
        }

        if ($actualArguments -notmatch '-ExecutionPolicy\s+Bypass') {
            $issues.Add('Action is missing -ExecutionPolicy Bypass.') | Out-Null
        }
    }

    if ($Task.Principal.UserId -notmatch 'SYSTEM') {
        $issues.Add("Task principal is not SYSTEM. Current: $($Task.Principal.UserId)") | Out-Null
    }

    if ($Task.Principal.RunLevel -ne 'Highest') {
        $issues.Add("Task run level is not Highest. Current: $($Task.Principal.RunLevel)") | Out-Null
    }

    if (-not (Get-WeeklySundayTriggerSummary -Triggers $Task.Triggers)) {
        $issues.Add('Task trigger is not Sunday at 01:00.') | Out-Null
    }

    return $issues
}


function Ensure-CheckForUpdatedScriptsTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ScriptPath,

        [string]$TaskName = '01. Check for Updated Scripts'
    )

    $windowsPowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

    if (-not (Test-Path -LiteralPath $windowsPowerShellExe)) {
        Write-Status "Windows PowerShell executable not found: $windowsPowerShellExe" 'ERROR'
        return $false
    }

    if (-not (Test-Path -LiteralPath $ScriptPath)) {
        Write-Status "Cannot register task because updater script is missing: $ScriptPath" 'ERROR'
        return $false
    }

    try {
        Import-Module ScheduledTasks -ErrorAction Stop | Out-Null
    }
    catch {
        Write-Status "ScheduledTasks module is unavailable: $($_.Exception.Message)" 'ERROR'
        return $false
    }

    $argumentString = "-NoProfile -ExecutionPolicy Bypass -File `"$ScriptPath`""
    $needsRebuild = $true

    try {
        $existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        $issues = Test-CheckForUpdatedScriptsTaskCompliant -Task $existingTask -ExpectedScriptPath $ScriptPath -ExpectedPowerShellExe $windowsPowerShellExe

        if ($issues.Count -eq 0) {
            Write-Status "Scheduled task '$TaskName' is already configured correctly." 'OK'
            $needsRebuild = $false
        }
        else {
            Write-Status "Scheduled task '$TaskName' needs repair:" 'WARN'
            foreach ($issue in $issues) {
                Write-Status " - $issue" 'WARN'
            }
        }
    }
    catch {
        Write-Status "Scheduled task '$TaskName' does not exist and will be created." 'WARN'
    }

    if (-not $needsRebuild) {
        return $true
    }

    try {
        $action = New-ScheduledTaskAction -Execute $windowsPowerShellExe -Argument $argumentString
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -WeeksInterval 1 -At ([datetime]::Today.Add([timespan]::Parse('01:00')))
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet `
            -AllowStartIfOnBatteries `
            -DontStopIfGoingOnBatteries `
            -ExecutionTimeLimit (New-TimeSpan -Hours 12)

        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
        Write-Status "Scheduled task '$TaskName' now points to: $ScriptPath" 'OK'
        Write-Status "Task action: $windowsPowerShellExe $argumentString" 'INFO'
        Write-Status "Task trigger: Sunday at 01:00 as SYSTEM with highest privileges." 'OK'
        return $true
    }
    catch {
        Write-Status "Failed to create/repair scheduled task '$TaskName': $($_.Exception.Message)" 'ERROR'
        return $false
    }
}


try {
    if (-not (Test-IsAdmin)) {
        Write-Status 'This script must be run as Administrator.' 'ERROR'
        $script:FinalStatus = 'Failed'
        $script:ExitCode = 1
        $script:FailureStage = 'PrivilegeCheck'
        $script:FailureMessage = 'Administrative privileges are required.'
        throw $script:FailureMessage
    }

    try { Initialize-EventLogRecovery }
    catch {
        $script:EventLogHealth.RepairErrors += $_.Exception.Message
        Write-Status "EventLog recovery encountered an error: $($_.Exception.Message)" 'WARN'
    }

    $script:ServiceStateBefore = @(Get-ServiceTelemetrySnapshot -Names $script:ServiceNames)
    $script:PolicyConflictsBefore = @(Get-WindowsUpdatePolicyConflicts)
Write-Status "Initializing script..." 'INFO'
# Restore registry startup values first
# Common defaults used for Windows Update-related services:
# wuauserv = Manual (3)
# bits = Manual (3)
# dosvc = Automatic family (2)
# UsoSvc = Automatic (2)
# WaaSMedicSvc = Manual/triggered on many systems (3)

Set-ServiceStartRegistry -ServiceName 'wuauserv'     -StartValue 3
Set-ServiceStartRegistry -ServiceName 'bits'         -StartValue 3
Set-ServiceStartRegistry -ServiceName 'dosvc'        -StartValue 2
Set-ServiceStartRegistry -ServiceName 'UsoSvc'       -StartValue 2
Set-ServiceStartRegistry -ServiceName 'WaaSMedicSvc' -StartValue 3

# Initial restore and startup
Set-ServiceStartupAndStart -Name 'wuauserv' -StartupType Manual
Set-ServiceStartupAndStart -Name 'bits'     -StartupType Manual
Set-ServiceStartupAndStart -Name 'dosvc'    -StartupType Automatic
Set-ServiceStartupAndStart -Name 'UsoSvc'   -StartupType Automatic

# Restore the optional update health service only when installed.
# Script 09 preserves their original startup value before disabling them.
foreach ($repairServiceName in @('uhssvc')) {
    $repairPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$repairServiceName"
    $repairService = @(Get-ServiceTelemetrySnapshot -Names @($repairServiceName))[0]
    if ($repairService.State -eq 'QueryFailed') {
        Write-Status 'Could not query uhssvc. No configuration change attempted.' 'WARN'
        continue
    }
    if ($repairService.State -eq 'NotFound') {
        $script:HealthOptionalAbsent=$true
        Write-Status "Optional update repair service is not installed: $repairServiceName" 'INFO'
        continue
    }
    try {
        $repairKey = Get-Item -LiteralPath $repairPath -ErrorAction Stop
        $restoreStart = 2
        if ($repairKey.GetValueNames() -contains 'MaintenanceOriginalStart') {
            $savedStart = $repairKey.GetValue('MaintenanceOriginalStart')
            if ($savedStart -notin @(2,3)) { throw 'Invalid MaintenanceOriginalStart; refusing to guess the original startup mode.' }
            $restoreStart = [int]$savedStart
        }
        $restoreType = if ($restoreStart -eq 3) { 'Manual' } else { 'Automatic' }
        $script:HealthExpectedMode = if ($restoreStart -eq 3) { 'Manual' } else { 'Auto' }
        Set-ServiceStartRegistry -ServiceName $repairServiceName -StartValue $restoreStart
        Set-ServiceStartupAndStart -Name $repairServiceName -StartupType $restoreType
        $repairAfter = @(Get-ServiceTelemetrySnapshot -Names @($repairServiceName))[0]
        $expectedMode = if ($restoreStart -eq 3) { 'Manual' } else { 'Auto' }
        if ($repairAfter.StartMode -ne $expectedMode) {
            Write-Status "Optional repair service startup restoration did not verify: $repairServiceName; StartMode=$($repairAfter.StartMode)" 'WARN'
        }
        elseif ($restoreStart -eq 2 -and $repairAfter.State -ne 'Running') {
            Write-Status "Optional automatic repair service is not running: $repairServiceName" 'WARN'
        }
        else {
            Write-Status "Optional repair service restored: $repairServiceName; StartMode=$($repairAfter.StartMode); State=$($repairAfter.State)" 'OK'
        }
    }
    catch {
        Write-Status "Could not restore optional repair service $repairServiceName : $($_.Exception.Message)" 'WARN'
    }
}

# Medic is Manual/trigger-start; being stopped while idle is valid.
# Native failures do not throw in Windows PowerShell 5.1: check exit codes.
try {
    $medicConfigOutput = & sc.exe config WaaSMedicSvc start= demand 2>&1
    $medicConfigExitCode = $LASTEXITCODE
    if ($medicConfigExitCode -ne 0) {
        Write-Status "Medic SCM configuration returned $medicConfigExitCode : $($medicConfigOutput -join ' ')" 'WARN'
    }
    $medicPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\WaaSMedicSvc'
    $medicStart = Get-ItemPropertyValue -Path $medicPath -Name Start -ErrorAction Stop
    $medicSnapshot = @(Get-ServiceTelemetrySnapshot -Names @('WaaSMedicSvc'))[0]
    if ($medicStart -eq 3 -and $medicSnapshot.StartMode -eq 'Manual') {
        Write-Status 'Medic Manual startup verified in registry and Service Control Manager.' 'OK'
    }
    else {
        Write-Status "Medic startup not fully verified. Registry Start=$medicStart; SCM StartMode=$($medicSnapshot.StartMode). Check permissions and reboot during maintenance if needed." 'WARN'
    }
    $medicStartOutput = & sc.exe start WaaSMedicSvc 2>&1
    $medicStartExitCode = $LASTEXITCODE
    if ($medicStartExitCode -in @(0, 1056)) {
        Write-Status 'Medic start request succeeded or service was already running.' 'INFO'
    }
    else {
        Write-Status "Medic start request returned $medicStartExitCode : $($medicStartOutput -join ' '). Manual/trigger-start services need not remain running when idle." 'WARN'
    }
}
catch {
    Write-Status "Medic restoration could not be verified: $($_.Exception.Message)" 'WARN'
}

# Restore Automatic Updates policy
$wuPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$auPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

Set-RegistryDwordSafe -Path $auPolicyPath -Name 'NoAutoUpdate' -Value 0
Set-RegistryDwordSafe -Path $auPolicyPath -Name 'AUOptions'    -Value 3

# Remove common WSUS redirection values if they were previously set
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUServer'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUStatusServer'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'UpdateServiceUrlAlternate'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'SetProxyBehaviorForUpdateDetection'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'DisableWindowsUpdateAccess'
Remove-RegistryValueSafe -Path $auPolicyPath -Name 'UseWUServer'

# Re-enable common update scheduled tasks
$tasks = @(
    @{ Path = '\Microsoft\Windows\WindowsUpdate\';      Name = 'Scheduled Start' },
    @{ Path = '\Microsoft\Windows\WindowsUpdate\';      Name = 'sihboot' },
    @{ Path = '\Microsoft\Windows\WindowsUpdate\';      Name = 'sih' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan Static Task' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'USO_UxBroker' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Reboot' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Maintenance Install' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Refresh Settings' },
    @{ Path = '\Microsoft\Windows\WaaSMedic\';          Name = 'PerformRemediation' }
)

foreach ($task in $tasks) {
    Enable-ScheduledTaskSafe -TaskPath $task.Path -TaskName $task.Name
}

# Restart key services in a sensible order
$restartOrder = @('bits', 'dosvc', 'wuauserv', 'UsoSvc')
foreach ($svc in $restartOrder) {
    try {
        Restart-Service -Name $svc -Force -ErrorAction Stop
        Write-Status "Restarted service: $svc" 'OK'
    }
    catch {
        Write-Status "Could not restart $svc : $($_.Exception.Message)" 'WARN'
    }
}

# Verify and retry critical services
$requiredServices = @(
    @{ Name = 'wuauserv'; StartupType = 'Manual' },
    @{ Name = 'bits';     StartupType = 'Manual' },
    @{ Name = 'dosvc';    StartupType = 'Automatic' },
    @{ Name = 'UsoSvc';   StartupType = 'Automatic' }
)

$failedServices = @()

foreach ($requiredService in $requiredServices) {
    $serviceStarted = Ensure-ServiceRunningWithRetry -Name $requiredService.Name -StartupType $requiredService.StartupType -MaxAttempts 4 -WaitPerAttemptSeconds 15
    if ($serviceStarted -and $requiredService.Name -eq 'dosvc') { $script:DeliveryStarted=$true }
    if (-not $serviceStarted) {
        $failedServices += $requiredService.Name
    }
}

if ($failedServices.Count -gt 0) {
    # Never reboot solely because a lookup failed or a required service is absent.
    $retryCheck = @(Get-ServiceTelemetrySnapshot -Names $failedServices)
    if (@($retryCheck | Where-Object { !$_.Exists -or $_.State -notin @('Running','Stopped') }).Count -or $retryCheck.Count -ne $failedServices.Count) {
        $script:FailureStage='ServiceVerification'
        $script:ExitCode=2
        $script:FinalStatus='CompletedWithFailures'
        throw "Unverified required services: $($failedServices -join ', '). Automatic reboot suppressed."
    }
    $failedServices = @($retryCheck | Where-Object State -eq 'Stopped' | ForEach-Object Name)
}
if ($failedServices.Count -gt 0) {
    $failedList = $failedServices -join ', '
    Write-Status "One or more critical Windows Update services failed to start: $failedList" 'ERROR'
    Force-RebootNow -Reason "Windows Update service recovery failed. Services not running: $failedList"
}


# ------------------------------------------------------------
# Scheduled-task reconciliation
# The register script is idempotent: it creates missing tasks and changes only
# managed tasks whose action, trigger, principal, or settings differ.
# ------------------------------------------------------------
if (-not $ManualUpdateRepair) {
$RegisterTasksScript = 'C:\Scripts\Register-Tasks_SYSTEM.ps1'

if (Test-Path -LiteralPath $RegisterTasksScript -PathType Leaf) {
    Write-Status 'Reconciling managed scheduled tasks...' 'INFO'

    try {
        $taskReconcileProcess = Start-Process `
            -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$RegisterTasksScript`"" `
            -Wait `
            -PassThru `
            -WindowStyle Hidden

        if ($taskReconcileProcess.ExitCode -eq 0) {
            $script:TaskReconcileStatus = 'Success'
            Write-Status 'Managed scheduled tasks are current.' 'OK'
        }
        else {
            $script:TaskReconcileStatus = "ExitCode:$($taskReconcileProcess.ExitCode)"
            Write-Status "Task reconciliation exited with code $($taskReconcileProcess.ExitCode)." 'WARN'
        }
    }
    catch {
        $script:TaskReconcileStatus = 'Failed'
        Write-Status "Task reconciliation failed: $($_.Exception.Message)" 'WARN'
    }
}
else {
    $script:TaskReconcileStatus = 'ScriptMissing'
    Write-Status "Task reconciliation script is missing: $RegisterTasksScript" 'WARN'
}

# Secure Boot servicing is coordinated by Script 15, independently of update-service success.
# It enforces Sunday/thawed/pilot/recovery-key/version gates and emits separate telemetry.
$secureBootCoordinator = Join-Path $PSScriptRoot '15_Sunday_Update_Closeout.ps1'
if (Test-Path -LiteralPath $secureBootCoordinator -PathType Leaf) {
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $secureBootCoordinator -ScriptsRoot $PSScriptRoot -SecureBootOnly | Out-Host
    $secureBootCode = $LASTEXITCODE
    if ($secureBootCode -eq 3010) { $script:CoordinatorRebootRequested=$true; $script:ExitCode=3010; Write-Status 'Secure Boot coordinator requested a bounded Sunday reboot. See SecureBoot-Maintenance.latest.json.' 'WARN' }
    elseif ($secureBootCode -ne 0) { Write-Status 'Secure Boot certificate verification/remediation is blocked or incomplete. See SecureBoot-Maintenance.latest.json.' 'WARN' }
} else { Write-Status 'Secure Boot coordinator (Script 15) is missing.' 'WARN' }

}
else {
    $script:TaskReconcileStatus = 'SkippedManualUpdateRepair'
    Write-Status 'Manual repair: script refresh, task reconciliation, and Secure Boot coordination skipped; Script 07 owns reboots.' 'INFO'
}

# Defer success until fresh snapshots are available in finally.
$script:FinalStatus = 'PendingVerification' 

}
catch {
    if ($script:ExitCode -eq 0) { $script:ExitCode = 1 }
    if ($script:FinalStatus -eq 'Running') { $script:FinalStatus = 'Failed' }
    if ([string]::IsNullOrWhiteSpace($script:FailureStage)) { $script:FailureStage = 'Execution' }
    if ([string]::IsNullOrWhiteSpace($script:FailureMessage)) { $script:FailureMessage = $_.Exception.Message }
    Write-Status "Unhandled failure: $($_.Exception.Message)" 'ERROR'
}
finally {
    try { Write-EventLogHealthTelemetry }
    catch { Write-Status "EventLog telemetry publication failed: $($_.Exception.Message)" 'WARN' }
    if ($script:WarningCount -gt 0 -and $script:FinalStatus -eq 'Success') { $script:FinalStatus = 'SuccessWithWarnings' }
    try {
        $script:ServiceStateAfter = @(Get-ServiceTelemetrySnapshot -Names $script:ServiceNames)
        if ($script:FinalStatus -eq 'PendingVerification') {
            Confirm-UpdateRestoration $script:ServiceStateAfter $wuPolicyPath $auPolicyPath
        }
    } catch {
        if ($script:FinalStatus -eq 'PendingVerification') {
            $script:ExitCode=2
            $script:FinalStatus='CompletedWithFailures'
            $script:FailureStage='RestoreVerification'
            $script:FailureMessage=$_.Exception.Message
        }
        Write-Status "Final verification error: $($_.Exception.Message)" 'ERROR'
    }
    Write-ExecutionTelemetry

    # This is the final text-log write. Once published into C:\Logs, Elastic may
    # open the file immediately, so nothing should append to it afterward.
    Write-Status ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $script:ScriptName,
        $script:FinalStatus,
        $script:ExitCode,
        $script:WarningCount,
        $script:ErrorCount) $(if ($script:ExitCode -eq 0) { 'OK' } elseif ($script:ExitCode -eq 3010) { 'INFO' } else { 'ERROR' })

    if ($null -ne $script:LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 01 text log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 01 completed log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $script:ExitCode
