# TechConsoleForcePatch: 1.0.0
# =====================================================================
# ScriptName: 02_Remove_User_Profiles.ps1
# ScriptVersion: 2.5.27
# LastUpdated: 2026-12-18
# Changes: v2.5.27 rechecks eligibility immediately before removal, uses the
#          Windows profile provider exclusively, and verifies the result.
#          Frozen or uncertain Deep Freeze state blocks changes. The Force
#          parameter does not bypass protection. WhatIf is a read-only plan.
#          An age of 0 keeps the existing policy of no minimum age.
#          Added exclusions supplement the built-in list. Loaded and special
#          profiles remain protected regardless of legacy switch values.
# Exit codes: 0 = completed, warnings, frozen deferral or preview
#             1 = preflight or initialization failure
#             2 = operation failed or safety interlock blocked execution
#             4 = reporting failure (see OperationStatus and OperationExitCode)
#requires -Version 5.1
# Previous: v2.5.26 adds PROTECTED to the protected hostname prefixes.
#          PROTECTED and EXEMPT skip all profile deletion (case-insensitive);
#          other preferences still apply.
#          v2.5.1 removes only ForceAutoLogon for enabled ExampleStudents autologon.
#          All other Winlogon/autologon values remain unchanged.
#          v2.5.0 removes Copilot removal/policies and Edge InPrivate startup
#          configuration from Script 02. Those functions are now owned by
#          04_Sunday_Lab_Application_Maintenance.ps1; Script 02 is limited to
#          profile cleanup and standard user-environment preferences.
#          v2.4.2 removes the superseded in-file Copilot implementation; the
#          shared Maintenance.Copilot module is now the sole implementation.
#          v2.4.1 introduced the shared Copilot module.
#          v2.4.0 completely removes the Microsoft Copilot Appx package from
#          existing users and online provisioning, stops Copilot processes,
#          disables Copilot tasks, and applies machine/current/future-user
#          policies that prevent Copilot from being enabled again.
#          v2.3.3 adds stable Elastic telemetry fields for deleted-profile count,
#          deleted-profile details, measured profile size removed, and disk space recovered.
#          v2.3.2 uses Maintenance.Framework v2.4 staged text logging so
#          Elastic only opens the completed immutable text log.
# =====================================================================

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param(
    [string[]]$ExcludedProfiles = @(),

    [string]$UsersRoot = 'C:\Users',

    [switch]$SkipLoadedProfiles = $true,

    [switch]$SkipSpecialProfiles = $true,

    [ValidateRange(0, 365000)]
    [int]$OlderThanDays = 0,

    [string]$LogDirectory = 'C:\Logs',

    [int]$MaxParallelProfileDeletes = 2,

    [int]$ProfileCleanupTimeLimitMinutes = 40,

    [int]$ProfileFolderJobTimeoutMinutes = 15,

    [string]$ProfileCleanupStatePath = 'C:\ProgramData\Compton\ProfileCleanupState.json',
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$protectedNames = @(
    'Default',
    'Default User',
    'Public',
    'All Users',
    'ExampleAdmin',
    'ExampleStudent',
    'ExampleOperator',
    'ExampleStaff',
    'ExampleAV',
    'ExampleStudents'
)
$ExcludedProfiles = @($protectedNames + $ExcludedProfiles | Where-Object { $_ -and $_.Trim() } | ForEach-Object { $_.Trim() } | Select-Object -Unique)
# Sanitized reference. Review and restore the site exclusions before any deletion.
if (-not $WhatIfPreference -and ($ExcludedProfiles -contains 'ExampleOperator' -or $ExcludedProfiles -contains 'ExampleAdmin')) {
    throw 'Configure protected profiles and device exclusions in a secured deployment copy before running profile cleanup.'
}
$SkipLoadedProfiles = $true
$SkipSpecialProfiles = $true
$MaxParallelProfileDeletes = [math]::Min(4,[math]::Max(1,$MaxParallelProfileDeletes))
if ($ProfileCleanupTimeLimitMinutes -lt 1) { $ProfileCleanupTimeLimitMinutes = 40 }
if ($ProfileFolderJobTimeoutMinutes -lt 1) { $ProfileFolderJobTimeoutMinutes = 15 }
$script:Preview = [bool]$WhatIfPreference
$script:ActionGate = $PSCmdlet
$script:ProtectedHost = [bool]($env:COMPUTERNAME -imatch '^(PROTECTED|EXEMPT)')
$script:FreezeState = 'Unchecked'
$script:ProfileFreezeNote = $null
$script:FailureMessage = $null
$script:ReportingFailure = $null
$script:StatusOverride = $null
$script:TextLogPublished = $false
$script:QueuedBytes = [long]0
$script:DeletedBytes = [long]0
$script:RunStart = Get-Date
$script:ComputerName = $env:COMPUTERNAME
$script:TimestampForFile = $script:RunStart.ToString('yyyy-MM-dd_HH-mm-ss')
$script:BaseFileName = "{0}-RemoveUserProfiles-{1}" -f $script:ComputerName, $script:TimestampForFile
$script:YamlLogPath = Join-Path $LogDirectory ($script:BaseFileName + '.yaml')
$script:RunId = [guid]::NewGuid().ToString('N')
$script:ScriptName = '02_Remove_User_Profiles.ps1'
$script:ScriptVersion = '2.5.27'
$script:Domain = $env:USERDNSDOMAIN
$script:TextLogPath = $null
$script:PublishedTextLogPath = $null
$script:TextLogSession = $null
$script:TelemetryNdjsonPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestTelemetryPath = Join-Path $LogDirectory '02_Remove_User_Profiles.latest.json'
$script:WarningCount = 0
$script:ErrorCount = 0
$script:Finalized = $false
$script:DiskBefore = $null
$script:DiskAfter = $null

$script:Summary = [ordered]@{
    ComputerName       = $script:ComputerName
    StartTime          = $script:RunStart
    EndTime            = $null
    FoundProfiles      = 0
    ProtectedHost      = $script:ProtectedHost
    DeepFreezeState    = $script:FreezeState
    EligibleProfiles   = 0
    SkippedUnsafe      = 0
    SkippedChanged     = 0
    UIProfilesUpdated  = 0
    UIProfilesFailed   = 0
    DefaultUIUpdated   = $null
    ExcludedProfiles   = 0
    SkippedLoaded      = 0
    SkippedSpecial     = 0
    SkippedByAge       = 0
    QueuedProfiles     = 0
    DeletedProfiles    = 0
    OneDriveTasksRemoved = 0
    FailedProfiles     = 0
    TimedOutProfiles   = 0
    DeferredProfiles   = 0
    TotalQueuedProfileSizeGB = 0
    TotalDeletedProfileSizeGB = 0
    DiskFreeGBBefore   = $null
    DiskFreeGBAfter    = $null
    SpaceReclaimedGB   = $null
}

$script:DeletedProfileDetails = New-Object System.Collections.ArrayList
$script:SkippedProfileDetails = New-Object System.Collections.ArrayList
$script:FailedProfileDetails  = New-Object System.Collections.ArrayList
$script:DeferredProfileDetails = New-Object System.Collections.ArrayList


# =====================================================================
# Windows 11 UI preference configuration
# =====================================================================
# Maintain the standard lab UI settings in this one table. To change a
# setting, edit its Value. To temporarily omit a setting, set Enabled to
# $false. The application functions below process this table for current,
# loaded, offline, and future user profiles.
$script:Windows11UIPreferences = @(
    # Taskbar and Start menu preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarAl';          Type = 'REG_DWORD'; Value = 0; Description = 'taskbar/start alignment left' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarDa';          Type = 'REG_DWORD'; Value = 0; Description = 'hide Widgets button' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowTaskViewButton'; Type = 'REG_DWORD'; Value = 0; Description = 'hide Task View button' },

    # Display the full taskbar search box instead of only the search icon.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'SearchboxTaskbarMode'; Type = 'REG_DWORD'; Value = 2; Description = 'show the full taskbar search box' },

    # Restore the Windows 10-style full right-click context menu in Windows 11.
    # This setting uses the unnamed/default registry value under InprocServer32.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'; Name = $null; Type = 'REG_SZ'; Value = ''; Description = 'enable the classic Windows 10-style context menu' },

    # Search preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\SearchSettings'; Name = 'IsDynamicSearchBoxEnabled'; Type = 'REG_DWORD'; Value = 0; Description = 'disable Search Highlights' },

    # File Explorer preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'LaunchTo';    Type = 'REG_DWORD'; Value = 1; Description = 'open File Explorer to This PC' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HideFileExt'; Type = 'REG_DWORD'; Value = 0; Description = 'show file extensions' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Hidden';      Type = 'REG_DWORD'; Value = 1; Description = 'show hidden files' }
)

# Called in the controller scope only for a live, elevated run with an acquired lock.
function Initialize-ProfileLogging {
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    Import-Module -Name $MaintenanceFrameworkPath -Scope Local -DisableNameChecking -Force -ErrorAction Stop

    $requiredFrameworkVersion = [version]'2.4.0'
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

    if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
        throw "Script 02 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
    }

    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory
    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -AdditionalPatterns @(
            '02_Remove_User_Profiles.log',
            '*-02_Remove_User_Profiles-*.log'
        ) | Out-Null

    $script:TextLogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $script:ComputerName `
        -Timestamp $script:RunStart

    $script:TextLogPath = [string]$script:TextLogSession.WorkingPath
    $script:PublishedTextLogPath = [string]$script:TextLogSession.PublishedPath
    if (!$script:TextLogPath -or !$script:PublishedTextLogPath) { throw 'The maintenance framework returned no staged log paths.' }
}

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Ensure-LogDirectory {
    Ensure-Directory -Path $LogDirectory
}


function Get-SystemDriveSpace {
    try {
        $driveName = ([System.IO.Path]::GetPathRoot($UsersRoot)).TrimEnd('\\').TrimEnd(':')
        if ([string]::IsNullOrWhiteSpace($driveName)) { $driveName = $env:SystemDrive.TrimEnd(':') }
        $drive = Get-PSDrive -Name $driveName -ErrorAction Stop
        if ($null -eq $drive.Free) { throw "No free-space reading for $driveName." }
        return [PSCustomObject]@{
            Drive          = "$driveName`:"
            FreeBytes      = [int64]$drive.Free
            UsedBytes      = [int64]$drive.Used
            CapacityBytes  = [int64]($drive.Free + $drive.Used)
            FreeGB         = [math]::Round($drive.Free / 1GB, 2)
            FreePercent    = if (($drive.Free + $drive.Used) -gt 0) { [math]::Round(($drive.Free / ($drive.Free + $drive.Used)) * 100, 2) } else { $null }
        }
    }
    catch {
        Write-Log "Unable to collect system-drive space: $($_.Exception.Message)" 'WARN'
        return $null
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

function Write-ProfileLine {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$JsonLine)
    # A void-returning framework is valid. Explicit rejection must stop the associated checkpoint.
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

function Save-ProfileSummary {
    param([Parameter(Mandatory)]$Record,[string]$Path,[string]$Stream)
    # A reporting failure must remain visible locally even if the append fails.
    $saved=$false
    try {
        Write-JsonAtomically -Path $Path -Json (ConvertTo-Json -InputObject $Record -Depth 16)
        $saved=$true
    } catch {
        $Record.Status='ReportingFailed'
        $Record['ExitCode']=4
        $Record['FailureMessage']="Local snapshot failed. $($_.Exception.Message)"
        Write-Warning $Record.FailureMessage
    }
    try {
        Write-ProfileLine -Path $Stream -JsonLine (ConvertTo-Json -InputObject $Record -Depth 16 -Compress)
    } catch {
        $Record.Status='ReportingFailed'
        $Record['ExitCode']=4
        $Record['FailureMessage']="Telemetry append failed. $($_.Exception.Message)"
        Write-Warning $Record.FailureMessage
        if ($saved) {
            try { Write-JsonAtomically -Path $Path -Json (ConvertTo-Json -InputObject $Record -Depth 16) }
            catch { Write-Warning "Could not mark local snapshot failed. $($_.Exception.Message)" }
        }
    }
}

function Write-ExecutionTelemetry {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode
    )

    try {
        Ensure-LogDirectory
        $endTime = if ($script:Summary.EndTime) { [datetime]$script:Summary.EndTime } else { Get-Date }
        $durationSeconds = [math]::Round(($endTime - $script:RunStart).TotalSeconds, 2)

        $event = [ordered]@{
            EventType                  = 'maintenance.execution'
            ComputerName               = $script:ComputerName
            Domain                     = $script:Domain
            ScriptName                 = $script:ScriptName
            ScriptVersion              = $script:ScriptVersion
            RunId                      = $script:RunId
            Status                     = $Status
            ExitCode                   = $ExitCode
            StartTime                  = $script:RunStart.ToString('o')
            EndTime                    = $endTime.ToString('o')
            DurationSeconds            = $durationSeconds
            WarningCount               = $script:WarningCount
            ErrorCount                 = $script:ErrorCount
            Timestamp                  = (Get-Date).ToUniversalTime().ToString('o')
            TextLogPath                = $script:PublishedTextLogPath
            TextLogPublished           = $script:TextLogPublished
            OperationStatus            = $script:OperationStatus
            OperationExitCode          = $script:OperationExitCode
            FailureMessage             = $script:FailureMessage
            ReportingFailure           = $script:ReportingFailure
            DeepFreezeState            = $script:FreezeState
            DeepFreezeDetail           = $script:ProfileFreezeNote
            ProtectedHost              = $script:ProtectedHost
            EligibleProfiles           = $script:Summary.EligibleProfiles
            SkippedUnsafe              = $script:Summary.SkippedUnsafe
            SkippedChanged             = $script:Summary.SkippedChanged
            UIProfilesUpdated          = $script:Summary.UIProfilesUpdated
            UIProfilesFailed           = $script:Summary.UIProfilesFailed
            DefaultUIUpdated           = $script:Summary.DefaultUIUpdated
            UsersRoot                  = $UsersRoot
            OlderThanDays              = $OlderThanDays
            FoundProfiles              = $script:Summary.FoundProfiles
            ExcludedProfiles           = $script:Summary.ExcludedProfiles
            SkippedLoaded              = $script:Summary.SkippedLoaded
            SkippedSpecial             = $script:Summary.SkippedSpecial
            SkippedByAge               = $script:Summary.SkippedByAge
            QueuedProfiles             = $script:Summary.QueuedProfiles
            FailedProfiles             = $script:Summary.FailedProfiles
            TimedOutProfiles           = $script:Summary.TimedOutProfiles
            DeferredProfiles           = $script:Summary.DeferredProfiles
            TotalQueuedProfileSizeGB     = [double]$script:Summary.TotalQueuedProfileSizeGB

            # Stable numeric fields intended for Kibana/Elastic aggregations.
            DeletedProfileCount          = [int]$script:Summary.DeletedProfiles
            TotalDeletedProfileSizeGB    = [double]$script:Summary.TotalDeletedProfileSizeGB
            DiskFreeGBBefore             = $script:Summary.DiskFreeGBBefore
            DiskFreeGBAfter              = $script:Summary.DiskFreeGBAfter
            SpaceReclaimedGB             = if ($null -eq $script:Summary.SpaceReclaimedGB) { $null } else { [double]$script:Summary.SpaceReclaimedGB }

            OneDriveTasksRemoved         = $script:Summary.OneDriveTasksRemoved
            DeletedProfileNames          = @($script:DeletedProfileDetails | ForEach-Object { $_.ProfileName })

            # Use a new detail field name so it can remain an object/array field
            # without ever colliding with the numeric DeletedProfileCount field.
            DeletedProfileDetails        = @($script:DeletedProfileDetails | ForEach-Object {
                [ordered]@{
                    ProfileName             = $_.ProfileName
                    LocalPath               = $_.LocalPath
                    SID                     = $_.SID
                    ProfileSizeBytes        = $_.ProfileSizeBytes
                    ProfileSizeGB           = $_.ProfileSizeGB
                    SizeMeasurementComplete = $_.SizeMeasurementComplete
                    DeleteSeconds           = $_.DeleteSeconds
                }
            })

            FailedProfileNames          = @($script:FailedProfileDetails | ForEach-Object { $_.ProfileName })
            DeferredProfileNames       = @($script:DeferredProfileDetails | ForEach-Object { $_.ProfileName })
            SkippedProfileCountsByReason = @($script:SkippedProfileDetails | Group-Object Reason | ForEach-Object {
                [ordered]@{ Reason = $_.Name; Count = $_.Count }
            })
        }
        Save-ProfileSummary -Record $event -Path $script:LatestTelemetryPath -Stream $script:TelemetryNdjsonPath
        return [int]$event.ExitCode
    } catch {
        Write-Warning "Script 02 telemetry failed. $($_.Exception.Message)"
        return 4
    }
}

function Complete-ScriptExecution {
    param([int]$ExitCode)
    if ($script:Preview -or $script:Finalized) { return $ExitCode }
    $script:Finalized=$true
    if ($null -ne $script:DiskBefore) {
        $script:DiskAfter = Get-SystemDriveSpace
        if ($script:DiskAfter) {
            $script:Summary.DiskFreeGBAfter = $script:DiskAfter.FreeGB
            if ($script:DiskBefore) {
                $script:Summary.SpaceReclaimedGB = [math]::Round(($script:DiskAfter.FreeBytes - $script:DiskBefore.FreeBytes) / 1GB, 2)
            }
        }
    }
    $script:Summary.EndTime = Get-Date
    $status = if ($ExitCode -ne 0 -or $script:Summary.FailedProfiles -gt 0 -or $script:ErrorCount -gt 0) {
        'Failed'
    }
    elseif ($script:Summary.DeferredProfiles -gt 0 -or $script:Summary.TimedOutProfiles -gt 0 -or $script:WarningCount -gt 0) {
        'SuccessWithWarnings'
    }
    else {
        'Success'
    }
    if ($script:StatusOverride) { $status=$script:StatusOverride }
    $script:OperationStatus=$status
    $script:OperationExitCode=$ExitCode
    $script:Summary.OperationStatus=$status
    $script:Summary.OperationExitCode=$ExitCode
    Write-Log "Summary: Found=$($script:Summary.FoundProfiles), Excluded=$($script:Summary.ExcludedProfiles), LoadedSkipped=$($script:Summary.SkippedLoaded), SpecialSkipped=$($script:Summary.SkippedSpecial), AgeSkipped=$($script:Summary.SkippedByAge), Queued=$($script:Summary.QueuedProfiles), QueuedSizeGB=$($script:Summary.TotalQueuedProfileSizeGB), Deleted=$($script:Summary.DeletedProfiles), DeletedMeasuredSizeGB=$($script:Summary.TotalDeletedProfileSizeGB), OneDriveTasksRemoved=$($script:Summary.OneDriveTasksRemoved), Failed=$($script:Summary.FailedProfiles), TimedOut=$($script:Summary.TimedOutProfiles), Deferred=$($script:Summary.DeferredProfiles)" 'INFO'
    Write-Log ("Elastic profile-cleanup summary: DeletedProfileCount={0}; TotalDeletedProfileSizeGB={1}; SpaceReclaimedGB={2}" -f `
        $script:Summary.DeletedProfiles,
        $script:Summary.TotalDeletedProfileSizeGB,
        $(if ($null -eq $script:Summary.SpaceReclaimedGB) { "Unknown" } else { $script:Summary.SpaceReclaimedGB })) 'INFO'
    Write-YamlLog
    Write-Log "Script 02 operation result $status. ExitCode=$ExitCode Warnings=$script:WarningCount Errors=$script:ErrorCount."
    try {
        $publishResult=Publish-MaintenanceLog -LogSession $script:TextLogSession -ErrorAction Stop
        if ($publishResult.Published -ne $true) { throw "Staged log remains at $($script:TextLogPath)." }
        $script:TextLogPublished=$true
        Write-Host "Published completed script 02 text log for Elastic at $($script:PublishedTextLogPath)." -ForegroundColor Green
    } catch {
        $script:ReportingFailure="Text log publication failed. $($_.Exception.Message)"
        Write-Warning $script:ReportingFailure
    }
    if ($script:ReportingFailure) { $status='ReportingFailed'; $ExitCode=4 }
    return Write-ExecutionTelemetry -Status $status -ExitCode $ExitCode
}

function ConvertTo-YamlScalar {
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $Value.ToString().ToLowerInvariant() }
    if ($Value -is [datetime]) { return "'" + $Value.ToString('yyyy-MM-dd HH:mm:ss') + "'" }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) { return $Value.ToString([Globalization.CultureInfo]::InvariantCulture) }

    $text = ([string]$Value) -replace '[\x00-\x1f]+', ' '
    $text = $text -replace "'", "''"
    return "'" + $text + "'"
}

function Write-YamlList {
    param(
        [Parameter(Mandatory)]$Lines,
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Items = @(),
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Properties
    )

    $safeItems = @()
    if ($null -ne $Items) {
        $safeItems = @($Items)
    }

    $Lines.Add("${Name}:") | Out-Null
    if ($safeItems.Count -eq 0) {
        $Lines.Add('  []') | Out-Null
        return
    }

    foreach ($entry in $safeItems) {
        $first = $true
        foreach ($property in $Properties) {
            $value = $entry.$property
            if ($first) {
                $Lines.Add("  - $($property.ToLowerInvariant()): $(ConvertTo-YamlScalar $value)") | Out-Null
                $first = $false
            }
            else {
                $Lines.Add("    $($property.ToLowerInvariant()): $(ConvertTo-YamlScalar $value)") | Out-Null
            }
        }
    }
}

function Write-YamlLog {
    if ($script:Preview) { return }
    try {
        Ensure-LogDirectory

        $lines = New-Object System.Collections.ArrayList

        $lines.Add('run:') | Out-Null
        $lines.Add("  computer_name: $(ConvertTo-YamlScalar $script:ComputerName)") | Out-Null
        $lines.Add("  start_time: $(ConvertTo-YamlScalar $script:Summary.StartTime)") | Out-Null
        $lines.Add("  end_time: $(ConvertTo-YamlScalar $script:Summary.EndTime)") | Out-Null
        $lines.Add("  yaml_log_path: $(ConvertTo-YamlScalar $script:YamlLogPath)") | Out-Null
        $lines.Add("  text_log_path: $(ConvertTo-YamlScalar $script:PublishedTextLogPath)") | Out-Null
        $lines.Add("  run_id: $(ConvertTo-YamlScalar $script:RunId)") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('settings:') | Out-Null
        $lines.Add("  users_root: $(ConvertTo-YamlScalar $UsersRoot)") | Out-Null
        $lines.Add("  skip_loaded_profiles: $(ConvertTo-YamlScalar ([bool]$SkipLoadedProfiles))") | Out-Null
        $lines.Add("  skip_special_profiles: $(ConvertTo-YamlScalar ([bool]$SkipSpecialProfiles))") | Out-Null
        $lines.Add("  older_than_days: $(ConvertTo-YamlScalar $OlderThanDays)") | Out-Null
        $lines.Add("  max_parallel_profile_deletes: $(ConvertTo-YamlScalar $MaxParallelProfileDeletes)") | Out-Null
        $lines.Add("  profile_cleanup_time_limit_minutes: $(ConvertTo-YamlScalar $ProfileCleanupTimeLimitMinutes)") | Out-Null
        $lines.Add("  profile_folder_job_timeout_minutes: $(ConvertTo-YamlScalar $ProfileFolderJobTimeoutMinutes)") | Out-Null
        $lines.Add("  profile_cleanup_state_path: $(ConvertTo-YamlScalar $ProfileCleanupStatePath)") | Out-Null
        $lines.Add('  excluded_profiles:') | Out-Null
        if ($ExcludedProfiles.Count -gt 0) {
            foreach ($name in $ExcludedProfiles) { $lines.Add("    - $(ConvertTo-YamlScalar $name)") | Out-Null }
        }
        else { $lines.Add('    []') | Out-Null }
        $lines.Add('') | Out-Null

        $lines.Add('summary:') | Out-Null
        foreach ($key in $script:Summary.Keys) {
            $lines.Add("  $($key.ToString().ToLowerInvariant()): $(ConvertTo-YamlScalar ($script:Summary[$key]))") | Out-Null
        }
        $lines.Add('') | Out-Null

        $deletedYamlItems  = @($script:DeletedProfileDetails.ToArray())
        $skippedYamlItems  = @($script:SkippedProfileDetails.ToArray())
        $deferredYamlItems = @($script:DeferredProfileDetails.ToArray())
        $failedYamlItems   = @($script:FailedProfileDetails.ToArray())

        Write-YamlList -Lines $lines -Name 'deleted_profiles' -Items $deletedYamlItems -Properties @('ProfileName','LocalPath','SID','Loaded','Special','CreatedTime','LastUseTime','DaysOnSystem','ProfileSizeBytes','ProfileSizeGB','SizeMeasurementComplete','DeleteSeconds','Message')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'skipped_profiles' -Items $skippedYamlItems -Properties @('ProfileName','LocalPath','SID','Reason','Detail','CreatedTime','LastUseTime','DaysOnSystem')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'deferred_profiles' -Items $deferredYamlItems -Properties @('ProfileName','LocalPath','SID','Reason','Detail','CreatedTime','LastUseTime','DaysOnSystem')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'failed_profiles' -Items $failedYamlItems -Properties @('ProfileName','LocalPath','SID','Error','CreatedTime','LastUseTime','DaysOnSystem')

        Set-Content -LiteralPath $script:YamlLogPath -Value @($lines.ToArray()) -Encoding UTF8 -Force
    }
    catch {
        $script:ReportingFailure="Failed to write YAML log. $($_.Exception.Message)"
        Write-Warning $script:ReportingFailure
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')][string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    if ($normalizedLevel -eq 'WARNING') { $script:WarningCount++ }
    elseif ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $Message = $Message -replace '[\r\n]+',' '
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    if (!$script:Preview -and $script:TextLogPath) {
        try {
            $activeTextLogDirectory = Split-Path -Parent $script:TextLogPath
            Ensure-Directory -Path $activeTextLogDirectory
            Add-Content -LiteralPath $script:TextLogPath -Value $line -Encoding UTF8
        }
        catch {
            $script:ReportingFailure="Text log write failed. $($_.Exception.Message)"
            Write-Warning $script:ReportingFailure
        }
    }

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }
}

function Remove-CCStudentsForceAutoLogon {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param()

    if ($script:Preview) { return }
    $key=$null
    $winlogonPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    try {
        if (-not (Test-Path -LiteralPath $winlogonPath)) {
            Write-Log 'ForceAutoLogon cleanup skipped: Winlogon registry key is absent.' 'INFO'
            return
        }

        # Read only account/enabled state, never the autologon password.
        $key = Get-Item -LiteralPath $winlogonPath -ErrorAction Stop
        $autoAdminLogon = [string]$key.GetValue('AutoAdminLogon', '')
        $defaultUserName = ([string]$key.GetValue('DefaultUserName', '')).Trim()

        # Accept the exact account, DOMAIN\ExampleStudents, or ExampleStudents@domain.
        if ($autoAdminLogon -ne '1' -or
            $defaultUserName -notmatch '^(?:[^\\]+\\)?ExampleStudents(?:@[^@\\]+)?$') {
            Write-Log 'ForceAutoLogon cleanup skipped: enabled ExampleStudents autologon is not configured.' 'INFO'
            return
        }

        if ($key.GetValueNames() -inotcontains 'ForceAutoLogon') {
            Write-Log 'ExampleStudents autologon: ForceAutoLogon is already absent.' 'OK'
            return
        }

        if ($PSCmdlet.ShouldProcess("$winlogonPath\ForceAutoLogon", 'Remove forced ExampleStudents logon registry value')) {
            Remove-ItemProperty -LiteralPath $winlogonPath -Name 'ForceAutoLogon' -ErrorAction Stop
            Write-Log 'Removed ForceAutoLogon for ExampleStudents. AutoAdminLogon and all other autologon settings were preserved.' 'OK'
        }
    }
    catch {
        Write-Log "Failed to remove ExampleStudents ForceAutoLogon: $($_.Exception.Message)" 'ERROR'
    }
    finally { if ($null -ne $key) { $key.Dispose() } }
}

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch { return $false }
}

# The controller and each job execute this same block. Only an in-memory
# candidate from this run may reach Remove-CimInstance. The state file is a log.
function Invoke-ProfileOperation {
    param(
        [ValidateSet('Freeze','Plan','Delete','Verify','Hive')][string]$Mode,
        $Rules, $Candidate, [datetime]$DeadlineUtc=[datetime]::MaxValue
    )
    $ErrorActionPreference='Stop'
    $profileList='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList'

    function Get-ProfileFreezeState {
        # Query only. Never initiate a thaw, change the schedule or request a restart.
        try {
            $folders=@("$env:ProgramFiles\Faronics\Deep Freeze","$env:SystemDrive\Program Files (x86)\Faronics\Deep Freeze")
            $files=@("$env:WINDIR\SysWOW64\DFC.exe","$env:WINDIR\System32\DFC.exe") + @(
                foreach ($folder in $folders) { "$folder\Install C-0\DFC.exe"; "$folder\DFC.exe" }
            )
            foreach ($file in $files) {
                if (!(Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop)) { continue }
                $info=[Diagnostics.ProcessStartInfo]::new()
                $info.FileName=$file
                $info.Arguments='get /ISFROZEN'
                $info.UseShellExecute=$false
                $info.CreateNoWindow=$true
                $proc=[Diagnostics.Process]::Start($info)
                try {
                    if (!$proc.WaitForExit(8000)) {
                        try { $proc.Kill() } catch { }
                        throw 'DFC status check timed out.'
                    }
                    switch ($proc.ExitCode) {
                        0 { return 'Thawed' }
                        1 { return 'Frozen' }
                        default { throw "Unexpected DFC status $($proc.ExitCode)." }
                    }
                } finally { $proc.Dispose() }
            }
            # Do not equate a missing command with an unprotected machine.
            $pattern='DeepFrz|DfDisk|FarDisk|DFVol|DFServ|Deep\s*Freeze'
            foreach ($class in 'Win32_SystemDriver','Win32_Service') {
                $list=@(Get-CimInstance -ClassName $class -OperationTimeoutSec 15 -ErrorAction Stop)
                if (!$list.Count) { throw "No results for $class." }
                foreach ($entry in $list) {
                    if ("$($entry.Name) $($entry.DisplayName) $($entry.PathName)" -match $pattern) {
                        throw "Deep Freeze component $($entry.Name) is present without DFC."
                    }
                }
            }
            foreach ($entry in (Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction Stop)) {
                if ($entry.PSChildName -match $pattern) { throw 'Deep Freeze service registration found without DFC.' }
            }
            foreach ($entry in (Get-ChildItem -LiteralPath "$env:WINDIR\System32\drivers" -Filter '*.sys' -ErrorAction Stop)) {
                if ($entry.Name -match $pattern) { throw 'Deep Freeze driver found without DFC.' }
            }
            foreach ($folder in $folders) {
                if (Test-Path -LiteralPath "$folder\Install C-0\FrzState2k.exe" -ErrorAction Stop) {
                    throw 'Deep Freeze installation found without DFC.'
                }
            }
            return 'NotInstalled'
        } catch {
            $script:ProfileFreezeNote=$_.Exception.Message
            return 'Unknown'
        }
    }

    function Test-ProfileNameProtected {
        param([string]$Name)
        foreach ($protected in $Rules.Exclusions) {
            if (!$protected) { continue }
            # Windows may append a domain or numeric suffix to a profile directory.
            if ($Name -ieq $protected -or $Name.StartsWith("$protected.",[StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }

    function Test-ValidComponent {
        param([string]$Name)
        return ($Name -and $Name -notmatch '[\x00-\x1f\\/:*?"<>|]' -and $Name -notmatch '[. ]$' -and
            $Name -notmatch '^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)')
    }

    function Get-OrdinaryDirectory {
        param([string]$Path)
        $item=Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if (!$item -or !$item.PSIsContainer -or $item.FullName.TrimEnd('\') -ine $Path.TrimEnd('\') -or
            ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Not a regular local directory at $Path." }
        return $item
    }

    function Assert-ProfileRoot {
        $root=$Rules.Root
        if ($root -notmatch '^[A-Za-z]:\\[^\\]' -or $root -match '[\[\]]') { throw 'UsersRoot must be a literal local subdirectory.' }
        $drive=[IO.DriveInfo]::new($root.Substring(0,3))
        if ($drive.DriveType -ne [IO.DriveType]::Fixed) { throw 'UsersRoot must be on a local fixed drive.' }
        $base=$root.Substring(0,2)
        foreach ($part in $root.Substring(3).Split('\')) {
            if (!(Test-ValidComponent $part)) { throw 'Invalid component in UsersRoot.' }
            $base+="\$part"
            $null=Get-OrdinaryDirectory $base
        }
    }

    function Test-UserSid {
        param([string]$Sid)
        return ($Sid -match '^S-1-(?:5-21|12-1)(?:-\d{1,10}){4}$' -and
            $Sid -notmatch '^S-1-5-21-(?:\d+-){3}(?:500|501|502|503|504)$')
    }

    function Get-ProfileUseTime {
        param($Value)
        if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return $null }
        try {
            if ($Value -is [datetime]) { $date=$Value }
            elseif ($Value -is [datetimeoffset]) { $date=$Value.LocalDateTime }
            else { $date=[Management.ManagementDateTimeConverter]::ToDateTime([string]$Value) }
            if ($date.Year -gt 1601) { return $date }
        } catch { return $null }
    }

    function Get-RegistrationPath {
        param([string]$Sid)
        $key=Get-Item -LiteralPath "$profileList\$Sid" -ErrorAction Stop
        try {
            $raw=$key.GetValue('ProfileImagePath',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($raw -isnot [string] -or !$raw) { throw 'Missing ProfileImagePath.' }
            return [Environment]::ExpandEnvironmentVariables($raw).TrimEnd('\')
        } finally { $key.Dispose() }
    }

    function Get-ProfilePathOwners {
        # A previous profile repair can leave another SID or a .bak key pointing
        # to the same directory even when Win32_UserProfile lists only one user.
        $owners=@{}
        foreach ($key in (Get-ChildItem -LiteralPath $profileList -ErrorAction Stop)) {
            try {
                $name=$key.PSChildName
                $raw=$key.GetValue('ProfileImagePath',$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($null -eq $raw) { continue }
                if ($raw -isnot [string]) { throw "Invalid ProfileImagePath under $name." }
                $path=[Environment]::ExpandEnvironmentVariables($raw).TrimEnd('\')
                if (!$path) { continue }
                if (!$owners.ContainsKey($path)) { $owners[$path]=@() }
                $owners[$path]+=$name
            } finally { $key.Dispose() }
        }
        return $owners
    }

    function Test-ProfileInUse {
        param($Profile)
        $sid=$Profile.SID
        if ($Profile.Loaded -isnot [bool] -or $Profile.Loaded -or $Profile.RefCount -gt 0) { return $true }
        if (Test-Path -LiteralPath "Registry::HKEY_USERS\$sid" -ErrorAction Stop) { return $true }
        return (Test-Path -LiteralPath "Registry::HKEY_USERS\${sid}_Classes" -ErrorAction Stop)
    }

    function Get-ProfileSkipReason {
        param($Profile,$Row,[object[]]$All)
        $sid=$Row.SID
        $path=$Row.LocalPath
        if (!(Test-ValidComponent $Row.ProfileName)) { return 'UnsafePath' }
        if (Test-ProfileNameProtected $Row.ProfileName) { return 'Excluded' }
        if ($Profile.Special -isnot [bool] -or $Profile.Special) { return 'SpecialProfile' }
        if (!(Test-UserSid $sid)) { return 'ProtectedOrInvalidSID' }
        if ($sid -ieq $Rules.CurrentSid) { return 'CurrentUser' }
        if (Test-ProfileInUse $Profile) { return 'LoadedProfile' }
        if (@($All | Where-Object { $_.SID -ieq $sid -or ([string]$_.LocalPath).TrimEnd('\') -ieq $path }).Count -ne 1) {
            return 'AmbiguousRegistration'
        }
        if (Test-Path -LiteralPath "$profileList\$sid.bak" -ErrorAction Stop) { return 'BackupRegistration' }
        if ($owners.ContainsKey($path) -and @($owners[$path] | Where-Object { $_ -ine $sid }).Count) {
            return 'AmbiguousRegistration'
        }
        if ((Get-RegistrationPath $sid) -ine $path) { return 'RegistrationMismatch' }
        if (!(Test-Path -LiteralPath $path -PathType Container -ErrorAction Stop)) { return 'MissingProfileFolder' }
        $folder=Get-OrdinaryDirectory $path
        $Row.CreatedTime=$folder.CreationTime
        $Row.CreatedTicks=$folder.CreationTimeUtc.Ticks
        if ($Row.CreatedTicks -le 0 -or $folder.CreationTimeUtc.Year -le 1601 -or $folder.CreationTimeUtc -gt [datetime]::UtcNow) { return 'UnknownFolderIdentity' }
        $Row.DaysOnSystem=[math]::Round(([datetime]::UtcNow-$folder.CreationTimeUtc).TotalDays,2)
        if ($Rules.OlderThanDays -gt 0) {
            if (!$Row.LastUseTime) { return 'UnknownLastUse' }
            $cutoff=([datetime]$Rules.CutoffUtc).ToUniversalTime()
            if ($Row.LastUseTime.ToUniversalTime() -ge $cutoff -or $folder.CreationTimeUtc -ge $cutoff) { return 'TooRecent' }
        }
        return 'Eligible'
    }

    function Get-ProfileDecision {
        param($Profile,[object[]]$All)
        $path=([string]$Profile.LocalPath).TrimEnd('\')
        $prefix=$Rules.Root+'\'
        if (!$path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) { return }
        $last=Get-ProfileUseTime $Profile.LastUseTime
        $row=[pscustomobject]@{
            ProfileName=$path.Substring($prefix.Length); LocalPath=$path; SID=[string]$Profile.SID
            Loaded=$Profile.Loaded; Special=$Profile.Special; CreatedTime=$null; CreatedTicks=$null
            LastUseTime=$last; DaysOnSystem=$null; Reason='Unverified'; Detail=$null
            LastUseTicks=if ($last) { $last.ToUniversalTime().Ticks } else { $null }
            ProfileSizeBytes=$null; ProfileSizeGB=$null; SizeMeasurementComplete=$false
        }
        try { $row.Reason=Get-ProfileSkipReason $Profile $row $All }
        catch { $row.Reason='Unverified'; $row.Detail=$_.Exception.Message }
        return $row
    }

    function Get-CurrentProfile {
        try {
            $owners=Get-ProfilePathOwners
            $all=@(Get-CimInstance -ClassName Win32_UserProfile -OperationTimeoutSec 30 -ErrorAction Stop)
        } catch { throw [InvalidOperationException]::new("Failed to reread profile registrations. $($_.Exception.Message)") }
        $same=@($all | Where-Object { $_.SID -ieq $Candidate.SID })
        if ($same.Count -ne 1) { throw 'Profile disappeared or the SID was duplicated after enumeration.' }
        $row=Get-ProfileDecision -Profile $same[0] -All $all
        if (!$row -or $row.LocalPath -ine $Candidate.LocalPath -or $row.ProfileName -ine $Candidate.ProfileName) {
            throw 'The SID no longer identifies the approved profile directory.'
        }
        if ($row.Reason -ne 'Eligible') { throw "Profile no longer eligible. $($row.Reason) $($row.Detail)" }
        if ($row.CreatedTicks -ne $Candidate.CreatedTicks -or $row.LastUseTicks -ne $Candidate.LastUseTicks) {
            throw 'Profile creation time or last-use time changed after enumeration.'
        }
        return $same[0]
    }

    function Test-RemovalComplete {
        $sid=[string]$Candidate.SID
        $path=[string]$Candidate.LocalPath
        if (!(Test-UserSid $sid)) { throw 'Invalid SID during verification.' }
        if ((Get-ProfilePathOwners).ContainsKey($path)) { return $false }
        $all=@(Get-CimInstance -ClassName Win32_UserProfile -OperationTimeoutSec 20 -ErrorAction Stop)
        if (@($all | Where-Object { $_.SID -ieq $sid -or ([string]$_.LocalPath).TrimEnd('\') -ieq $path }).Count) { return $false }
        foreach ($location in @($path,"$profileList\$sid","$profileList\$sid.bak","Registry::HKEY_USERS\$sid","Registry::HKEY_USERS\${sid}_Classes")) {
            if (Test-Path -LiteralPath $location -ErrorAction Stop) { return $false }
        }
        return $true
    }

    function Measure-ProfileBytes {
        # Count local file lengths only. Do not follow junctions, symlinks or cloud placeholders.
        param([string]$Path)
        $stack=[Collections.Generic.Stack[string]]::new()
        $stack.Push($Path)
        $bytes=[int64]0
        $complete=$true
        while ($stack.Count) {
            if ([datetime]::UtcNow -ge $DeadlineUtc) { throw 'Size measurement exceeded the job deadline.' }
            try {
                $folder=[IO.DirectoryInfo]::new($stack.Pop())
                if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { $complete=$false; continue }
                foreach ($entry in $folder.EnumerateFileSystemInfos()) {
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                    if ($entry.Attributes -band [IO.FileAttributes]::Directory) { $stack.Push($entry.FullName) }
                    else { $bytes+=$entry.Length }
                }
            } catch { $complete=$false }
        }
        return [pscustomobject]@{Bytes=$bytes; Complete=$complete}
    }

    if ($Mode -eq 'Freeze') { return Get-ProfileFreezeState }
    if ($Mode -eq 'Plan') {
        Assert-ProfileRoot
        $owners=Get-ProfilePathOwners
        $all=@(Get-CimInstance -ClassName Win32_UserProfile -OperationTimeoutSec 30 -ErrorAction Stop)
        foreach ($instance in $all) { Get-ProfileDecision -Profile $instance -All $all }
        return
    }
    if ($Mode -eq 'Verify') { return Test-RemovalComplete }
    if ($Mode -eq 'Hive') {
        # File eligibility for UI settings is independent of deletion exclusions.
        Assert-ProfileRoot
        if ($null -eq $Candidate) { $path=$Rules.Root+'\Default' }
        else {
            $path=([string]$Candidate.LocalPath).TrimEnd('\')
            $sid=[string]$Candidate.SID
            if (!(Test-UserSid $sid) -or $Candidate.Special -isnot [bool] -or $Candidate.Special -or
                $sid -ieq $Rules.CurrentSid -or (Test-ProfileInUse $Candidate)) { return }
            $prefix=$Rules.Root+'\'
            if (!$path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or
                !(Test-ValidComponent $path.Substring($prefix.Length)) -or $path -ieq ($prefix+'Default')) { return }
            if ((Get-RegistrationPath $sid) -ine $path -or (Test-Path -LiteralPath "$profileList\$sid.bak" -ErrorAction Stop)) {
                throw 'Offline profile registration needs review.'
            }
        }
        $null=Get-OrdinaryDirectory $path
        $file=Get-Item -LiteralPath "$path\NTUSER.DAT" -Force -ErrorAction Stop
        if ($file.PSIsContainer -or $file.FullName -ine "$path\NTUSER.DAT" -or
            ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unsafe hive file.' }
        return $file.FullName
    }
    if ($Mode -ne 'Delete') { throw 'An explicit operation is required.' }

    $started=[datetime]::UtcNow
    $DeadlineUtc=$DeadlineUtc.ToUniversalTime()
    $result=[pscustomobject]@{
        SID=$Candidate.SID; LocalPath=$Candidate.LocalPath; Status='Failed'; Message=$null
        ProfileSizeBytes=$null; ProfileSizeGB=$null; SizeMeasurementComplete=$false; DurationSeconds=0
    }
    $attempted=$false
    try {
        if ($Rules.Preview -isnot [bool] -or $Rules.Preview -or $WhatIfPreference -or
            !$Rules.ComputerName -or $Rules.ComputerName -ine $env:COMPUTERNAME -or
            $env:COMPUTERNAME -imatch '^(PROTECTED|EXEMPT)' -or !$Rules.CurrentSid -or
            !$Rules.Exclusions -or $Rules.Freeze -notin 'Thawed','NotInstalled' -or $Candidate.Reason -ne 'Eligible') {
            throw 'Profile removal was not authorized by the current run.'
        }
        if ($started -ge $DeadlineUtc) { throw 'Job deadline already passed.' }
        Assert-ProfileRoot
        $null=Get-CurrentProfile
        $size=Measure-ProfileBytes $Candidate.LocalPath
        $result.ProfileSizeBytes=$size.Bytes
        $result.ProfileSizeGB=[math]::Round($size.Bytes / 1GB,3)
        $result.SizeMeasurementComplete=$size.Complete

        # Recheck after the potentially long size scan. Use the fresh CIM object directly.
        $freeze=Get-ProfileFreezeState
        if ($freeze -ne $Rules.Freeze) { throw "Deep Freeze state changed to $freeze." }
        Assert-ProfileRoot
        $live=Get-CurrentProfile
        $remaining=[int][math]::Floor(($DeadlineUtc-[datetime]::UtcNow).TotalSeconds)
        if ($remaining -lt 2) { throw 'Insufficient time to start removal.' }
        $attempted=$true
        Remove-CimInstance -InputObject $live -OperationTimeoutSec $remaining -Confirm:$false -ErrorAction Stop
        for ($attempt=1; $attempt -le 3; $attempt++) {
            if (Test-RemovalComplete) {
                $result.Status='Deleted'
                $result.Message='Windows removed the profile. Registration, hive and directory absence verified.'
                break
            }
            if ($attempt -lt 3) { Start-Sleep -Milliseconds 400 }
        }
        if ($result.Status -ne 'Deleted') { throw 'The profile registration, hive or folder is still present. Manual review required.' }
    } catch {
        if ([datetime]::UtcNow -ge $DeadlineUtc) { $result.Status='TimedOut' }
        elseif (!$attempted -and $_.Exception -isnot [InvalidOperationException]) { $result.Status='Changed' }
        $result.Message=$_.Exception.Message
    }
    $result.DurationSeconds=[math]::Round(([datetime]::UtcNow-$started).TotalSeconds,2)
    return $result
}

function New-ProfileCleanupState {
    return [PSCustomObject]@{
        Version       = 2
        ComputerName  = $script:ComputerName
        LastUpdated   = (Get-Date).ToString('o')
        Pending       = @()
        Completed     = @()
        Failed        = @()
        TimedOut      = @()
    }
}

function Read-ProfileCleanupState {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return New-ProfileCleanupState }

    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) { return New-ProfileCleanupState }
        $state = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($state.Version -ne 2 -or $state.ComputerName -ine $script:ComputerName) {
            throw 'Cleanup state belongs to another version or computer.'
        }
        foreach ($list in 'Pending','Completed','Failed','TimedOut') {
            if ($state.$list -isnot [array] -or @($state.$list | Where-Object { $_ -isnot [string] }).Count) {
                throw "Invalid $list entry."
            }
        }
        return $state
    }
    catch {
        Write-Log "Could not read profile cleanup state. Creating a new state file. Error: $($_.Exception.Message)" 'WARN'
        return New-ProfileCleanupState
    }
}

function Set-ProfileState {
    param($State,[string]$Path,[ValidateSet('Pending','Completed','Failed','TimedOut','Skipped')][string]$Outcome)
    foreach ($list in 'Pending','Completed','Failed','TimedOut') {
        $State.$list=@($State.$list | Where-Object { $_ -ine $Path })
    }
    if ($Outcome -ne 'Skipped') { $State.$Outcome+=@($Path) }
}

function Save-ProfileCleanupState {
    param($State)
    if ($script:Preview -or $script:ProtectedHost) { return }
    try {
        Ensure-Directory -Path (Split-Path -Path $ProfileCleanupStatePath -Parent)
        $State.LastUpdated=(Get-Date).ToString('o')
        Write-JsonAtomically -Path $ProfileCleanupStatePath -Json ($State | ConvertTo-Json -Depth 8)
    } catch {
        $script:ReportingFailure="Could not save cleanup state. $($_.Exception.Message)"
        throw $script:ReportingFailure
    }
}

function Remove-OneDriveTasksForProfile {
    param($Item,$Rules)
    if ($script:Preview -or $script:ProtectedHost -or $Item.Reason -ne 'Eligible') { return }
    $names=@("OneDrive Reporting Task-$($Item.SID)","OneDrive Startup Task-$($Item.SID)")
    try {
        $tasks=@(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.TaskName -in $names })
        foreach ($task in $tasks) {
            if ((Invoke-ProfileOperation -Mode Freeze) -ne $Rules.Freeze -or
                !(Invoke-ProfileOperation -Mode Verify -Rules $Rules -Candidate $Item)) {
                throw 'The profile or Deep Freeze state changed. Leaving tasks in place.'
            }
            try {
                Unregister-ScheduledTask -InputObject $task -Confirm:$false -ErrorAction Stop | Out-Null
                $script:Summary.OneDriveTasksRemoved++
                Write-Log "Removed OneDrive task $($task.TaskPath)$($task.TaskName)." 'OK'
            } catch { Write-Log "Unable to remove $($task.TaskName). $($_.Exception.Message)" 'WARN' }
        }
    } catch { Write-Log "OneDrive task check for $($Item.ProfileName) stopped. $($_.Exception.Message)" 'WARN' }
}

function Register-ProfileResult {
    param($Item,$Result,$State,$Rules)
    $path=$Item.LocalPath
    $name=$Item.ProfileName
    $message=[string]$Result.Message
    if ($null -ne $Result.ProfileSizeBytes) {
        $Item.ProfileSizeBytes=[long]$Result.ProfileSizeBytes
        $Item.ProfileSizeGB=$Result.ProfileSizeGB
        $Item.SizeMeasurementComplete=$Result.SizeMeasurementComplete
        $script:QueuedBytes+=$Item.ProfileSizeBytes
        $script:Summary.TotalQueuedProfileSizeGB=[math]::Round($script:QueuedBytes / 1GB,3)
        if (!$Item.SizeMeasurementComplete) { Write-Log "Size estimate for $name is partial." 'WARN' }
    }
    if ($Result.Status -eq 'Deleted') {
        try {
            if (!(Invoke-ProfileOperation -Mode Verify -Rules $Rules -Candidate $Item)) {
                throw 'Controller could not confirm profile removal.'
            }
        } catch { $Result.Status='Failed'; $message=$_.Exception.Message }
    }
    switch ($Result.Status) {
        'Deleted' {
            $script:Summary.DeletedProfiles++
            $script:DeletedBytes+=[long]$Item.ProfileSizeBytes
            $script:Summary.TotalDeletedProfileSizeGB=[math]::Round($script:DeletedBytes / 1GB,3)
            $Item | Add-Member -NotePropertyMembers @{DeleteSeconds=$Result.DurationSeconds; Message=$message}
            [void]$script:DeletedProfileDetails.Add($Item)
            Set-ProfileState $State $path Completed
            Write-Log "Verified deletion of $name. Measured $($Item.ProfileSizeGB) GB." 'OK'
            Remove-OneDriveTasksForProfile -Item $Item -Rules $Rules
        }
        'Changed' {
            $Item.Reason='RecheckFailed'
            $Item.Detail=$message
            $script:Summary.SkippedChanged++
            [void]$script:SkippedProfileDetails.Add($Item)
            Set-ProfileState $State $path Skipped
            Write-Log "Skipped $name during recheck. $message" 'WARN'
        }
        'Deferred' {
            $Item.Reason='TimeBudgetExceeded'
            $Item.Detail=$message
            [void]$script:DeferredProfileDetails.Add($Item)
            $script:Summary.DeferredProfiles++
            Write-Log "Deferred $name. $message" 'WARN'
        }
        default {
            $script:Summary.FailedProfiles++
            if ($Result.Status -eq 'TimedOut') {
                $script:Summary.TimedOutProfiles++
                Set-ProfileState $State $path TimedOut
            } else { Set-ProfileState $State $path Failed }
            $Item | Add-Member -NotePropertyName Error -NotePropertyValue $message
            [void]$script:FailedProfileDetails.Add($Item)
            if (!$script:FailureMessage) { $script:FailureMessage="$name - $message" }
            Write-Log "Profile removal unverified for $name. $message" 'ERROR'
        }
    }
}

function Close-ProfileJob {
    param($Job)
    if (!$Job) { return }
    # Never search for or cancel other callers' jobs by a name or wildcard.
    try {
        if ($Job.State -notin 'Completed','Failed','Stopped') {
            Stop-Job -Job $Job -ErrorAction Stop | Out-Null
        }
    } catch { Write-Log "Could not stop owned job $($Job.Id). $($_.Exception.Message)" 'ERROR' }
    try { Remove-Job -Job $Job -Force -ErrorAction Stop | Out-Null }
    catch { Write-Log "Could not release owned job $($Job.Id). $($_.Exception.Message)" 'WARN' }
}

function Invoke-ParallelProfileDeletion {
    param([object[]]$ProfilesToDelete,$Rules,[datetime]$DeadlineUtc)
    if (!$ProfilesToDelete.Count -or $Rules.Preview -or $script:Preview -or $script:ProtectedHost) { return }
    $state=Read-ProfileCleanupState -Path $ProfileCleanupStatePath
    # A previous Pending list cannot authorize a deletion. This plan supersedes it.
    $state.Pending=@()
    $queue=[Collections.Queue]::new()
    foreach ($item in $ProfilesToDelete) {
        Set-ProfileState $state $item.LocalPath Pending
        $queue.Enqueue($item)
    }
    Save-ProfileCleanupState $state
    $running=[Collections.ArrayList]::new()
    $worker=(Get-Command Invoke-ProfileOperation -CommandType Function).ScriptBlock
    try {
        while ($queue.Count -or $running.Count) {
            $dirty=$false
            while ($queue.Count -and $running.Count -lt $MaxParallelProfileDeletes -and [datetime]::UtcNow -lt $DeadlineUtc) {
                $item=$queue.Dequeue()
                $end=[datetime]::UtcNow.AddMinutes($ProfileFolderJobTimeoutMinutes)
                if ($end -gt $DeadlineUtc) { $end=$DeadlineUtc }
                try {
                    $job=Start-Job -Name "ProfileDelete_$($script:RunId)_$([guid]::NewGuid().ToString('N'))" -ScriptBlock $worker -ArgumentList 'Delete',$Rules,$item,$end -ErrorAction Stop
                    if (!$job) { throw 'No job handle returned.' }
                    [void]$running.Add([pscustomobject]@{Job=$job; Item=$item; End=$end})
                } catch {
                    $result=[pscustomobject]@{Status='Failed'; Message="Unable to start job. $($_.Exception.Message)"}
                    Register-ProfileResult $item $result $state $Rules
                    $dirty=$true
                }
            }
            foreach ($slot in $running.ToArray()) {
                $job=$slot.Job
                $item=$slot.Item
                $done=$job.State -in 'Completed','Failed','Stopped'
                if (!$done -and [datetime]::UtcNow -lt $slot.End) { continue }
                try {
                    if (!$done) {
                        $result=[pscustomobject]@{Status='TimedOut'; Message='Job deadline reached. A Windows request may still finish. Verify manually.'}
                    } else {
                        if ($job.State -ne 'Completed') { throw "Job $($job.State). $($job.ChildJobs[0].JobStateInfo.Reason)" }
                        $response=@(Receive-Job -Job $job -ErrorAction Stop)
                        if ($response.Count -ne 1 -or $response[0].SID -ine $item.SID -or
                            $response[0].LocalPath -ine $item.LocalPath -or
                            $response[0].Status -notin 'Deleted','Failed','TimedOut','Changed') {
                            throw 'Missing, ambiguous or mismatched job result.'
                        }
                        $result=$response[0]
                    }
                } catch { $result=[pscustomobject]@{Status='Failed'; Message=$_.Exception.Message} }
                finally {
                    Close-ProfileJob $job
                    [void]$running.Remove($slot)
                }
                Register-ProfileResult $item $result $state $Rules
                $dirty=$true
            }
            while ($queue.Count -and [datetime]::UtcNow -ge $DeadlineUtc) {
                $result=[pscustomobject]@{Status='Deferred'; Message='Cleanup time budget exhausted before dispatch.'}
                Register-ProfileResult ($queue.Dequeue()) $result $state $Rules
                $dirty=$true
            }
            if ($dirty) { Save-ProfileCleanupState $state }
            if ($running.Count) { Start-Sleep -Milliseconds 250 }
        }
    } finally {
        foreach ($slot in $running.ToArray()) { Close-ProfileJob $slot.Job }
    }
}

# =====================================================================
# Windows 11 UI Preferences
# Applies the standard lab UI settings to loaded user profiles, offline
# profiles that remain after cleanup, and the Default User profile.
# =====================================================================

function Invoke-WithLoadedUserHive {
    param([string]$HiveFile,[string]$DisplayName,[scriptblock]$Action)
    if ($script:Preview) { return $false }
    $nativeReg="$env:SystemRoot\System32\reg.exe"
    $tempHiveName="TempWindows11UI_$([guid]::NewGuid().ToString('N'))"
    $loaded=$false
    $ok=$false
    try {
        $loadOutput=& $nativeReg load "HKU\$tempHiveName" $HiveFile 2>&1
        if ($LASTEXITCODE -ne 0) { throw "reg.exe load failed. $($loadOutput -join ' ')" }
        $loaded=$true
        $ok=(& $Action "Registry::HKEY_USERS\$tempHiveName" $DisplayName) -eq $true
    } catch {
        Write-Log "Could not apply settings to $DisplayName. $($_.Exception.Message)" 'WARN'
    } finally {
        if ($loaded) {
            for ($attempt=1; $attempt -le 3; $attempt++) {
                try {
                    $output=& $nativeReg unload "HKU\$tempHiveName" 2>&1
                    if ($LASTEXITCODE -eq 0) { $loaded=$false; break }
                } catch { $output=$_.Exception.Message }
                if ($attempt -lt 3) { Start-Sleep -Milliseconds 350 }
            }
            if ($loaded) {
                Write-Log "Could not unload HKU\$tempHiveName for $DisplayName. $($output -join ' ')" 'ERROR'
                $ok=$false
            }
        }
    }
    return $ok
}

function Set-Windows11UIPreferencesForHive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RegistryRoot,

        [Parameter(Mandatory)]
        [string]$DisplayName
    )

    if ($script:Preview) { return $false }
    # Convert the PowerShell registry path to a native reg.exe path.
    # reg.exe is used here because it is more reliable when writing values
    # to temporarily loaded offline user hives.
    if ($RegistryRoot -eq 'HKCU:') {
        $nativeRegistryRoot = 'HKCU'
    }
    elseif ($RegistryRoot -like 'Registry::HKEY_USERS\*') {
        $nativeRegistryRoot = $RegistryRoot -replace '^Registry::HKEY_USERS', 'HKU'
    }
    else {
        Write-Log "Unsupported registry root for ${DisplayName}: $RegistryRoot" 'WARN'
        return $false
    }

    $enabledSettings = @(
        $script:Windows11UIPreferences |
            Where-Object { $_.Enabled }
    )

    if ($enabledSettings.Count -eq 0) {
        Write-Log "No enabled Windows 11 UI preferences are configured for $DisplayName." 'INFO'
        return $true
    }

    $successCount = 0
    $failureCount = 0

    foreach ($setting in $enabledSettings) {
        $nativeKey = "$nativeRegistryRoot\$($setting.SubKey)"

        try {
            # Use /ve when the setting targets the unnamed/default registry value.
            # Named values continue to use /v with the configured value name.
            if ([string]::IsNullOrEmpty([string]$setting.Name)) {
                # Omitting /d creates the unnamed REG_SZ value with empty data,
                # which is the value required for the classic context menu CLSID.
                if ([string]::IsNullOrEmpty([string]$setting.Value)) {
                    $regOutput = & "$env:SystemRoot\System32\reg.exe" add $nativeKey /ve /t $setting.Type /f 2>&1
                }
                else {
                    $regOutput = & "$env:SystemRoot\System32\reg.exe" add $nativeKey /ve /t $setting.Type /d $setting.Value /f 2>&1
                }
                $registryValueLabel = '(Default)'
            }
            else {
                $regOutput = & "$env:SystemRoot\System32\reg.exe" add $nativeKey /v $setting.Name /t $setting.Type /d $setting.Value /f 2>&1
                $registryValueLabel = [string]$setting.Name
            }

            $regExitCode = $LASTEXITCODE

            if ($regExitCode -eq 0) {
                $successCount++
                Write-Log "Applied $($setting.Description) for $DisplayName." 'OK'
            }
            else {
                $failureCount++
                Write-Log "Failed to apply $($setting.Description) for $DisplayName. Registry value: $registryValueLabel. reg.exe exit code: $regExitCode. Output: $($regOutput -join ' ')" 'WARN'
            }
        }
        catch {
            $failureCount++
            $registryValueLabel = if ([string]::IsNullOrEmpty([string]$setting.Name)) { '(Default)' } else { [string]$setting.Name }
            Write-Log "Failed to apply $($setting.Description) for $DisplayName. Registry value: $registryValueLabel. Error: $($_.Exception.Message)" 'WARN'
        }
    }

    # Microsoft Teams / Chat is intentionally not changed.
    # Do not set TaskbarMn here because Teams is used on campus.

    if ($failureCount -eq 0) {
        Write-Log "Applied all $successCount Windows 11 UI preference(s) for $DisplayName." 'OK'
        return $true
    }

    Write-Log "Windows 11 UI preference result for ${DisplayName}: Applied=$successCount, Failed=$failureCount." 'WARN'
    return $false
}

function Set-Windows11UIPreferencesForAllUsers {
    param($Rules)
    if ($script:Preview) { return }
    Write-Log 'Applying the configured Windows 11 preferences. Teams settings are unchanged.'
    $apply={
        param($RegistryRoot,$DisplayName)
        Set-Windows11UIPreferencesForHive -RegistryRoot $RegistryRoot -DisplayName $DisplayName
    }
    $skip=@($script:FailedProfileDetails)+@($script:DeferredProfileDetails)+@($script:SkippedProfileDetails | Where-Object {
        $_.Reason -notin 'Excluded','LoadedProfile','CurrentUser','TooRecent'
    })
    $skipSids=@($skip | ForEach-Object { $_.SID })
    $skipPaths=@($skip | ForEach-Object { $_.LocalPath })
    $profiles=@(Get-CimInstance -ClassName Win32_UserProfile -OperationTimeoutSec 30 -ErrorAction Stop)
    foreach ($profile in $profiles) {
        $sid=[string]$profile.SID
        $path=([string]$profile.LocalPath).TrimEnd('\')
        if ($sid -notmatch '^S-1-(?:5-21|12-1)(?:-\d{1,10}){4}$' -or
            $profile.Special -isnot [bool] -or $profile.Special -or $sid -in $skipSids -or $path -in $skipPaths -or
            !$path.StartsWith(($Rules.Root+'\'),[StringComparison]::OrdinalIgnoreCase)) { continue }
        if (@($profiles | Where-Object { $_.SID -ieq $sid -or ([string]$_.LocalPath).TrimEnd('\') -ieq $path }).Count -ne 1) {
            Write-Log "Ambiguous UI target at $path. Skipping." 'WARN'
            continue
        }
        try {
            # Use the actual user's mounted hive. HKCU can belong to SYSTEM in scheduled runs.
            $root="Registry::HKEY_USERS\$sid"
            if (Test-Path -LiteralPath $root -ErrorAction Stop) {
                if ($profile.Loaded -ne $true) { throw 'Mounted hive does not match the reported load state.' }
                $success=Set-Windows11UIPreferencesForHive -RegistryRoot $root -DisplayName "loaded profile $path"
            } else {
                $hive=Invoke-ProfileOperation -Mode Hive -Rules $Rules -Candidate $profile
                if (!$hive) { continue }
                $success=Invoke-WithLoadedUserHive -HiveFile $hive -DisplayName "offline profile $path" -Action $apply
            }
            if ($success) { $script:Summary.UIProfilesUpdated++ }
            else { $script:Summary.UIProfilesFailed++ }
        } catch {
            $script:Summary.UIProfilesFailed++
            Write-Log "UI settings skipped for $path. $($_.Exception.Message)" 'WARN'
        }
    }
    try {
        $hive=Invoke-ProfileOperation -Mode Hive -Rules $Rules
        if (!$hive) { throw 'No safe Default hive available.' }
        $script:Summary.DefaultUIUpdated=Invoke-WithLoadedUserHive -HiveFile $hive -DisplayName 'Default User profile for future users' -Action $apply
    } catch {
        $script:Summary.DefaultUIUpdated=$false
        Write-Log "Default User settings skipped. $($_.Exception.Message)" 'WARN'
    }
    Write-Log "UI results. Complete=$($script:Summary.UIProfilesUpdated) Failed=$($script:Summary.UIProfilesFailed) Default=$($script:Summary.DefaultUIUpdated)"
}

function Invoke-ProfileMaintenance {
    param([string]$CurrentSid)
    $deadline=[datetime]::UtcNow.AddMinutes($ProfileCleanupTimeLimitMinutes)
    $script:FreezeState=Invoke-ProfileOperation -Mode Freeze
    $script:Summary.DeepFreezeState=$script:FreezeState
    $rules=[pscustomobject]@{
        Root=$UsersRoot.TrimEnd('\')
        ComputerName=$script:ComputerName
        CurrentSid=$CurrentSid
        Exclusions=[string[]]$ExcludedProfiles
        OlderThanDays=$OlderThanDays
        CutoffUtc=[datetime]::UtcNow.AddDays(-$OlderThanDays)
        Freeze=$script:FreezeState
        Preview=$script:Preview
    }
    Write-Log "Starting $($script:ScriptName) version $($script:ScriptVersion). Run ID $($script:RunId)."
    Write-Log "Deep Freeze state is $($script:FreezeState). $($script:ProfileFreezeNote)"
    Write-Log "Users root $UsersRoot. Excluded names and dotted variants include $($ExcludedProfiles -join ', ')."
    Write-Log "Age threshold in days is $OlderThanDays. Zero permits all otherwise eligible profiles."
    Write-Log "Cleanup budget $ProfileCleanupTimeLimitMinutes minutes. Job budget $ProfileFolderJobTimeoutMinutes minutes. Parallel jobs $MaxParallelProfileDeletes."
    if (!$script:Preview) {
        Write-Log "Active staged text log $($script:TextLogPath). Completed log $($script:PublishedTextLogPath)."
        if ($script:ReportingFailure) { throw $script:ReportingFailure }
        if ($rules.Freeze -eq 'Frozen') {
            $script:StatusOverride='DeferredFrozen'
            Write-Log 'Frozen computer. Deferring profile, task and registry changes.'
            return
        }
        if ($rules.Freeze -notin 'Thawed','NotInstalled') {
            $script:StatusOverride='BlockedUnknownFreezeState'
            throw 'Unable to verify Deep Freeze state. Profile, task and registry changes blocked.'
        }
        $script:DiskBefore=Get-SystemDriveSpace
        if ($script:DiskBefore) { $script:Summary.DiskFreeGBBefore=$script:DiskBefore.FreeGB }
    } else {
        Write-Log 'PREVIEW ONLY. No deletion, task changes, preference changes or maintenance file writes.'
        if ($rules.Freeze -notin 'Thawed','NotInstalled') { Write-Log 'Live changes blocked in this state. Eligibility below is hypothetical.' }
    }

    if ($script:ProtectedHost) {
        Write-Log 'Protected computer prefix (PROTECTED or EXEMPT). Profile deletion and cleanup-state processing skipped.'
    } else {
        $plan=@(Invoke-ProfileOperation -Mode Plan -Rules $rules)
        $script:Summary.FoundProfiles=$plan.Count
        $queue=[Collections.ArrayList]::new()
        foreach ($item in $plan) {
            $level='INFO'
            switch ($item.Reason) {
                'Eligible' {
                    $script:Summary.EligibleProfiles++
                    if ($script:Preview) {
                        Write-Log "PREVIEW eligible for removal under current filters - $($item.LocalPath) [$($item.SID)]"
                    } elseif ($script:ActionGate.ShouldProcess("$($item.LocalPath) [$($item.SID)]",'Remove Windows profile and its exact OneDrive startup and reporting tasks after verification')) {
                        [void]$queue.Add($item)
                    } else {
                        $item.Reason='Declined'
                        [void]$script:SkippedProfileDetails.Add($item)
                    }
                }
                'Excluded'      { $script:Summary.ExcludedProfiles++ }
                'CurrentUser'   { $script:Summary.SkippedLoaded++ }
                'LoadedProfile' { $script:Summary.SkippedLoaded++ }
                'SpecialProfile' { $script:Summary.SkippedSpecial++ }
                'TooRecent'     { $script:Summary.SkippedByAge++ }
                'UnknownLastUse' { $script:Summary.SkippedByAge++; $level='WARN' }
                'ProtectedOrInvalidSID' { $script:Summary.SkippedSpecial++ }
                default         { $script:Summary.SkippedUnsafe++; $level='WARN' }
            }
            if ($item.Reason -notin 'Eligible','Declined') {
                [void]$script:SkippedProfileDetails.Add($item)
                Write-Log "Skipped $($item.LocalPath) - $($item.Reason) $($item.Detail)" $level
            }
        }
        $script:Summary.QueuedProfiles=$queue.Count
        Write-Log "Found $($plan.Count) profiles under $UsersRoot. Eligible=$($script:Summary.EligibleProfiles) Queued=$($queue.Count)."
        if ($queue.Count) {
            Write-YamlLog
            if ($script:ReportingFailure) { throw $script:ReportingFailure }
            Invoke-ParallelProfileDeletion -ProfilesToDelete $queue.ToArray() -Rules $rules -DeadlineUtc $deadline
        }
    }

    if ($script:Preview) {
        Write-Log 'PREVIEW complete. A permitted live run also checks ExampleStudents ForceAutoLogon and applies Windows 11 UI preferences.'
        return
    }
    if ((Invoke-ProfileOperation -Mode Freeze) -ne $rules.Freeze) {
        throw 'Deep Freeze changed or became unverifiable. Remaining registry changes blocked.'
    }
    Remove-CCStudentsForceAutoLogon
    if ($script:ActionGate.ShouldProcess($script:ComputerName,'Apply Windows 11 preferences to remaining and Default user hives')) {
        Set-Windows11UIPreferencesForAllUsers -Rules $rules
    }
}

function Start-ProfileMaintenance {
    $mutex=$null
    $owned=$false
    $ready=$false
    $code=0
    try {
        if (!(Test-IsAdministrator)) { throw 'Run Script 02 as an administrator or SYSTEM.' }
        if (![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) { throw 'Use 64-bit Windows PowerShell.' }
        if (!$script:ComputerName -or [Environment]::MachineName -ine $script:ComputerName) { throw 'Computer identity is unverified.' }
        $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        if (!$sid) { throw 'Current user SID is unavailable.' }
        if (!$script:Preview) {
            $mutex=[Threading.Mutex]::new($false,'Global\Compton_ProfileCleanup_02')
            try { $owned=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned=$true }
            if (!$owned) { throw 'Another profile cleanup is already running.' }
            . Initialize-ProfileLogging
        }
        $ready=$true
        Invoke-ProfileMaintenance -CurrentSid $sid
        if ($script:Summary.FailedProfiles -or $script:ErrorCount) { $code=2 }
    } catch {
        $script:FailureMessage=$_.Exception.Message
        $code=if ($ready) { 2 } else { 1 }
        Write-Log "Script 02 stopped. $($script:FailureMessage)" 'ERROR'
    } finally {
        try {
            if (!$script:Preview -and $ready) { $code=Complete-ScriptExecution -ExitCode $code }
        } catch {
            Write-Warning "Cannot finalize Script 02 reporting. $($_.Exception.Message)"
            $code=4
        } finally {
            if ($owned) { $mutex.ReleaseMutex() }
            if ($mutex) { $mutex.Dispose() }
        }
    }
    return [int]$code
}

$exitCode=Start-ProfileMaintenance
exit $exitCode
