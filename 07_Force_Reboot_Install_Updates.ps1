# TechConsoleForcePatch: 1.0.0
# Changes v2.3.1 (2026-10-27): retry manual background-update closeout;
# recover service configuration; explicit -Force defers failed pre-reboot
# closeout to startup without suppressing the single verified-thawed reboot.
# =====================================================================
# ScriptName: 07_Force_Reboot_Install_Updates.ps1
# ScriptVersion: 2.3.6
# Deep Freeze: check live status, and protection drivers.
# Changes: Record later boot and hotfix evidence for the latest Windows update run.
# LastUpdated: 2026-12-15
# ChangeLog: v2.3.1 makes -Force one reboot for existing pending work followed by
#            one verification-only startup check. No update scans/downloads,
#            installation passes, retry window, or follow-up reboots.
#            Script 09 closes background update activity before/after reboot.
#            Ordinary scheduled reboots now require Sunday window and thawed state.
# Previous: v2.1.3 permits execution and forced reboot only on local Sunday.
#            Missed weekday runs exit before state/flag changes, regardless of
#            Deep Freeze state. Shutdown countdown must also finish on Sunday.
# Previous: v2.1.1 safely resets an abandoned non-startup reboot cycle after a configurable age,
#            while preserving startup-resume protection against consuming an unverified reboot stage.
#            v2.1.0 adds late-Sunday maintenance closeout/final-verification modes, never reboots a clean
#            system, and requires proof that the prior reboot occurred before consuming another reboot stage.
#            v2.0.6 permits an empty pending-reboot flag collection and treats a clean flag evaluation as a normal state.
#            v2.0.5 adds -StartupResume support. Startup-triggered executions exit immediately when no reboot cycle is active.
#            v2.0.4 extends the cycle to a maximum of three reboots, then performs a final no-more-reboots verification pass.
#            Adds structured persistent-reboot cause telemetry including likely source and affected file/change details.
#            v2.0.3 adds Maintenance.Framework v2.4 staged text logging and publishes the completed log before script exit/reboot.
#            Previous telemetry, reboot verification, boot/uptime, update status, and safe reboot-flag handling remain intact.
# =====================================================================

[CmdletBinding()]
param(
    [ValidateRange(0,86400)]
    [int]$RebootDelaySeconds = 30,
    [ValidateRange(0,900)]
    [int]$StartupSettlingSeconds = 120,
    [ValidateRange(1,1440)]
    [int]$AbandonedCycleMinutes = 10,
    [string]$LogDirectory = 'C:\Logs',
    [string]$StateDirectory = 'C:\ProgramData\MISMaintenance\State',
    [string]$StateFileName = '07_Force_Reboot_Install_Updates_State.json',
    # Manual thawed repair: preserve pending work and verify after reboot.
    [switch]$Force,
    [switch]$ManualResume,
    [switch]$AllowUnsafeRebootFlagCleanup,
    [switch]$StartupResume,
    [switch]$MaintenanceCloseout,
    [switch]$WindowsServicingOnly,
    [switch]$FinalVerification
)

$ErrorActionPreference = 'Stop'

$script:RunStart         = Get-Date
$script:ScriptName       = '07_Force_Reboot_Install_Updates.ps1'
$script:ScriptVersion    = '2.3.6'
$script:RunId            = [guid]::NewGuid().ToString()
$script:Domain           = if ($env:USERDNSDOMAIN) { $env:USERDNSDOMAIN } else { $env:USERDOMAIN }
$script:TelemetryPath    = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestJsonPath   = Join-Path $LogDirectory '07_Force_Reboot_Install_Updates.latest.json'
$script:TextLogPath      = $null
$script:PublishedLogPath = $null
$script:LogSession       = $null
$script:LogPublished     = $false
$script:ExitCode         = 0
$script:BootSnapshot     = $null
$script:UpdateSnapshot   = $null
$script:LoggedOnUsers    = @()
$script:RebootVerified   = $false
$script:PreviousBootTime = $null
$script:StateRecovered   = $false
$script:AbandonedCycleRecovered = $false
$script:AbandonedCycleAgeMinutes = $null
$script:ComputerName     = $env:COMPUTERNAME
$script:StateFilePath    = Join-Path $StateDirectory $StateFileName
$script:YamlLogPath      = $null
$script:OverallResult    = 'Unknown'
$script:FailureMessage   = $null
$script:CurrentFlags     = @()
$script:RebootCauseDetails = @()
$script:PersistentAfterThirdReboot = $false
$script:FinalVerificationAfterThirdReboot = $false
$script:ClearResults     = @()
$script:ActionHistory    = @()
$script:CurrentStage     = 0
$script:RebootIssued     = $false
$script:RebootReason     = $null
$script:MutexName        = 'Global\MIS_07_Force_Reboot_Install_Updates'
$script:Mutex            = $null
$script:MutexAcquired    = $false
$script:InvocationMode   = if ($Force -or $ManualResume) {
    'ManualForce'
}
elseif ($StartupResume) {
    'StartupResume'
}
elseif ($FinalVerification) {
    'FinalVerification'
}
elseif ($MaintenanceCloseout) {
    'MaintenanceCloseout'
}
else {
    'ScheduledMaintenance'
}

$modeSwitchCount = [int][bool]$StartupResume + [int][bool]$MaintenanceCloseout + [int][bool]$FinalVerification
if ($modeSwitchCount -gt 1) {
    throw 'StartupResume, MaintenanceCloseout, and FinalVerification are mutually exclusive.'
}

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 07 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

# Phase 4.10. Observation only. Never schedule a repair from this function.
function Get-CCFilesystem410 {
    param([switch]$History)
    $s=[ordered]@{Utc=[datetime]::UtcNow.ToString('o'); State='Unknown'; Reason='C: unavailable'; Dirty=$null; Boot='Unknown'; Repair='No attempt recorded'}
    try {
        $vol=Get-CimInstance -ClassName Win32_Volume -Filter "DriveLetter='C:'" -OperationTimeoutSec 10 -ErrorAction Stop
        if ($null -ne $vol.DirtyBitSet) { $s.Dirty=[bool]$vol.DirtyBitSet }
    } catch {}
    $health='Unknown'; $op='Unknown'
    try {
        $v=Get-Volume -DriveLetter C -ErrorAction Stop
        $health=[string]$v.HealthStatus
        $op=($v.OperationalStatus -join ', ')
    } catch {}
    try {
        $boot=(Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name BootExecute -ErrorAction Stop).BootExecute
        if ($boot) {
            $s.Boot='No explicit C: check seen'
            if (@($boot | Where-Object {$_ -match '\bautochk\b.*\bC:' -and $_ -notmatch '/k:'}).Count) { $s.Boot='Explicit C: autochk entry' }
        }
    } catch {}
    $s.Reason="C: $health / $op"
    if ($op -match 'Spot\s*Fix|Full\s*Repair|Repair\s*Needed' -or $health -eq 'Unhealthy') { $s.State='Attention' }
    elseif ($s.Dirty -eq $true -or $health -eq 'Warning' -or $op -match 'Scan\s*Needed' -or $s.Boot -like 'Explicit*') { $s.State='Review' }
    elseif ($s.Dirty -eq $false -and $health -eq 'Healthy' -and $op -eq 'OK') { $s.State='Clear' }
    if ($s.Dirty -eq $true) { $s.Reason+=' / dirty' }
    elseif ($null -eq $s.Dirty) { $s.Reason+=' / dirty bit unavailable' }
    if ($History) {
        $s['Collected']=$false
        try {
            $xpath="*[System[(Provider[@Name='Ntfs'] or Provider[@Name='Microsoft-Windows-Ntfs']) and (EventID=55 or EventID=98) and (Level=1 or Level=2 or Level=3) and TimeCreated[timediff(@SystemTime) <= 1209600000]]]"
            $hits=@(Get-WinEvent -LogName System -FilterXPath $xpath -MaxEvents 65 -ErrorAction Stop)
            $s['Limited']=($hits.Count -gt 64)
            $s['Events']=@(foreach ($e in ($hits | Select-Object -First 64)) {
                $m=[string]$e.Message
                $hint=''
                if ($m -match '\bvolume\s+([a-z]:)') { $hint='Volume '+$Matches[1] }
                if ($m -match 'spot\s*fix') { $hint+=' Spot Fix' }
                if ($m -match '\\Windows\\WinSxS\\Temp\\InFlight') { $hint+=' \Windows\WinSxS\Temp\InFlight' }
                [ordered]@{Id=$e.Id;Utc=$e.TimeCreated.ToUniversalTime().ToString('o');Hint=$hint;Level=$e.Level}
            })
            $s.Collected=$true
        } catch { if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound') { $s.Collected=$true } }
    }
    return $s
}

function Ensure-Folder {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Initialize-Paths {
    Ensure-Folder -Path $LogDirectory
    Ensure-Folder -Path $StateDirectory

    $script:TelemetryPath  = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
    $script:LatestJsonPath = Join-Path $LogDirectory '07_Force_Reboot_Install_Updates.latest.json'

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -AdditionalPatterns @(
            '07_Force_Reboot_Install_Updates.log',
            '*-07_Force_Reboot_Install_Updates-*.log'
        ) | Out-Null

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $script:ComputerName `
        -Timestamp $script:RunStart

    $script:TextLogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath

    $timestamp = $script:RunStart.ToString('yyyy-MM-dd_HH-mm-ss')
    $baseName = "$($script:ComputerName)-ForceRebootInstallUpdates-$timestamp"
    $script:YamlLogPath = Join-Path $LogDirectory ($baseName + '.yaml')
}

function Initialize-SingleInstanceLock {
    try {
        $createdNew = $false
        $script:Mutex = New-Object System.Threading.Mutex($false, $script:MutexName, [ref]$createdNew)

        if (-not $script:Mutex.WaitOne(0)) {
            Write-Status 'Another instance of Script 07 is already running. Exiting to prevent state-file corruption.' 'WARN'
            $script:OverallResult = 'SkippedAlreadyRunning'
            $script:ExitCode = 0
            Write-YamlLog
            Complete-TextLogPublication -Reason 'Skipped because another instance is running'
            exit 0
        }

        $script:MutexAcquired = $true
        Write-Status 'Single-instance lock acquired.' 'INFO'
    }
    catch {
        Write-Status "Failed to acquire single-instance lock: $($_.Exception.Message)" 'ERROR'
        throw
    }
}

function Release-SingleInstanceLock {
    try {
        if ($script:MutexAcquired -and $null -ne $script:Mutex) {
            [void]$script:Mutex.ReleaseMutex()
            $script:MutexAcquired = $false
            Write-Status 'Single-instance lock released.' 'INFO'
        }
    }
    catch {
        Write-Warning "Failed to release single-instance lock: $($_.Exception.Message)"
    }
    finally {
        if ($null -ne $script:Mutex) {
            $script:Mutex.Dispose()
            $script:Mutex = $null
        }
    }
}

function Confirm-FileWriteToDisk {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    $stream = $null
    try {
        $stream = [System.IO.File]::Open($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::Read)
        $stream.Flush($true)
    }
    catch {
        Write-Status "Unable to force-flush file to disk [$Path]: $($_.Exception.Message)" 'WARN'
    }
    finally {
        if ($null -ne $stream) {
            $stream.Dispose()
        }
    }
}

if (($Force -or $ManualResume) -and ($StartupResume -or $MaintenanceCloseout -or $FinalVerification -or $WindowsServicingOnly)) {
    throw 'Manual repair cannot be combined with StartupResume, MaintenanceCloseout, FinalVerification, or WindowsServicingOnly.'
}

function Confirm-StateWriteBeforeReboot {
    try {
        Confirm-FileWriteToDisk -Path $script:StateFilePath
        if ($script:YamlLogPath) {
            Confirm-FileWriteToDisk -Path $script:YamlLogPath
        }
        if ($script:TelemetryPath) {
            Confirm-FileWriteToDisk -Path $script:TelemetryPath
        }
        if ($script:LatestJsonPath) {
            Confirm-FileWriteToDisk -Path $script:LatestJsonPath
        }
        if ($script:TextLogPath) {
            Confirm-FileWriteToDisk -Path $script:TextLogPath
        }
        Start-Sleep -Seconds 3
        Write-Status 'State and YAML log writes confirmed before reboot.' 'INFO'
    }
    catch {
        Write-Status "Pre-reboot write confirmation failed: $($_.Exception.Message)" 'WARN'
    }
}


function Get-UpdateBootEvidence {
    try {
        $os=Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $boot=$os.LastBootUpTime.ToUniversalTime()
        $data=[ordered]@{BootUtc=$boot.ToString('o');State='NoRecentRun';AfterRun=$null;RunId=$null;MatchedKBs=@();UnconfirmedKBs=@();PendingNow=$null}
        try { $data.PendingNow=[bool](New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired } catch {}
        $file='C:\Logs\06_Weekend_Windows_Updates.latest.json'
        if(!(Test-Path -LiteralPath $file)){return $data}
        $r=Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
        $t=[datetimeoffset]::Parse($r.EndTime).UtcDateTime
        if($r.ComputerName -ne $env:COMPUTERNAME -or $t -lt [datetime]::UtcNow.AddDays(-7) -or $t -gt [datetime]::UtcNow){return $data}
        $data.RunId=[string]$r.RunId
        $data.AfterRun=($boot -gt $t)
        $data['RebootInitiated']=$r.RebootInitiated
        $data['RunEndUtc']=$t.ToString('o')
        $data.State='NoLaterBoot'
        if($data.AfterRun){
            $data.State='LaterBoot'
            $want=@([regex]::Matches(($r.InstalledKBs -join ' '),'(?i)\b(?:KB)?(\d{6,8})\b') | ForEach-Object { 'KB'+$_.Groups[1].Value } | Sort-Object -Unique)
            if($want.Count){
                $data.State='HotfixQueryUnavailable'
                $have=@(Get-HotFix -ErrorAction Stop | Select-Object -ExpandProperty HotFixID)
                $data.MatchedKBs=@($want | Where-Object { $_ -in $have })
                $data.UnconfirmedKBs=@($want | Where-Object { $_ -notin $have })
                $data.State=if($data.UnconfirmedKBs.Count){'IncompleteHotfixEvidence'}else{'AllListedHotfixesObserved'}
            }
        }
        return $data
    } catch { return [ordered]@{State='Unavailable';Reason=$_.Exception.Message} }
}

function Write-Status {
    param(
        [Parameter(Mandatory)]
        [string]$Message,

        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')]
        [string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }

    try {
        $activeTextLogDirectory = Split-Path -Parent $script:TextLogPath
        Ensure-Folder -Path $activeTextLogDirectory
        Add-Content -LiteralPath $script:TextLogPath -Value $line -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write text log '$($script:TextLogPath)': $($_.Exception.Message)"
    }

    $script:ActionHistory += [PSCustomObject]@{
        Time    = $timestamp
        Level   = $normalizedLevel
        Message = $Message
    }
}

function Complete-TextLogPublication {
    [CmdletBinding()]
    param(
        [string]$Reason = 'Script completion'
    )

    if ($script:LogPublished -or $null -eq $script:LogSession) {
        return
    }

    # This is intentionally the final text-log append. Do not call Write-Status
    # after this point because Elastic may open the published file immediately.
    Write-Status ("Finalizing text log before exit. Reason={0}; Result={1}; ExitCode={2}" -f `
        $Reason,
        $script:OverallResult,
        $script:ExitCode) 'INFO'

    Confirm-FileWriteToDisk -Path $script:TextLogPath
    $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

    if ($publishResult.Published) {
        $script:LogPublished = $true
        Write-Host ("Published completed script 07 text log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
    }
    else {
        Write-Warning ("Script 07 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
    }
}

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}


function Get-BootSnapshot {
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $boot = [datetime]$os.LastBootUpTime
        return [PSCustomObject]@{
            LastBootTime  = $boot.ToString('o')
            UptimeSeconds = [math]::Round(((Get-Date) - $boot).TotalSeconds, 0)
            UptimeDays    = [math]::Round(((Get-Date) - $boot).TotalDays, 2)
        }
    }
    catch {
        Write-Status "Unable to collect boot information: $($_.Exception.Message)" 'WARN'
        return [PSCustomObject]@{ LastBootTime = $null; UptimeSeconds = $null; UptimeDays = $null }
    }
}

function Get-LoggedOnUserSnapshot {
    $results = New-Object System.Collections.Generic.List[object]
    try {
        $explorers = @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" -ErrorAction SilentlyContinue)
        foreach ($process in $explorers) {
            try {
                $owner = Invoke-CimMethod -InputObject $process -MethodName GetOwner -ErrorAction Stop
                if ($owner.ReturnValue -eq 0 -and $owner.User) {
                    $name = if ($owner.Domain) { "$($owner.Domain)\$($owner.User)" } else { $owner.User }
                    if (-not ($results | Where-Object { $_.UserName -eq $name })) {
                        $results.Add([PSCustomObject]@{ UserName = $name; SessionProcessId = [int]$process.ProcessId }) | Out-Null
                    }
                }
            }
            catch { }
        }
    }
    catch {
        Write-Status "Unable to enumerate interactive users: $($_.Exception.Message)" 'WARN'
    }
    return @($results | ForEach-Object { $_ })
}

function Get-WindowsUpdateSnapshot {
    $result = [ordered]@{
        WindowsEdition          = $null
        DisplayVersion          = $null
        CurrentBuild            = $null
        UBR                     = $null
        BuildString             = $null
        LatestInstalledHotFix   = $null
        LatestHotFixInstalledOn = $null
        RecentUpdateEventCount  = 0
        RecentUpdateFailures    = @()
    }

    try {
        $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        $result.WindowsEdition = $cv.ProductName
        $result.DisplayVersion = $cv.DisplayVersion
        $result.CurrentBuild = $cv.CurrentBuildNumber
        $result.UBR = $cv.UBR
        if ($cv.CurrentBuildNumber) {
            $result.BuildString = if ($null -ne $cv.UBR) { "$($cv.CurrentBuildNumber).$($cv.UBR)" } else { [string]$cv.CurrentBuildNumber }
        }
    }
    catch {
        Write-Status "Unable to read Windows build information: $($_.Exception.Message)" 'WARN'
    }

    try {
        $latest = Get-HotFix -ErrorAction Stop | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 1
        if ($latest) {
            $result.LatestInstalledHotFix = $latest.HotFixID
            $result.LatestHotFixInstalledOn = ([datetime]$latest.InstalledOn).ToString('o')
        }
    }
    catch {
        Write-Status "Unable to read latest installed hotfix: $($_.Exception.Message)" 'WARN'
    }

    try {
        $start = (Get-Date).AddDays(-7)
        $events = @(Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-WindowsUpdateClient/Operational'; StartTime=$start } -ErrorAction SilentlyContinue)
        $result.RecentUpdateEventCount = $events.Count
        $failures = @($events | Where-Object { $_.LevelDisplayName -eq 'Error' } | Select-Object -First 20)
        $result.RecentUpdateFailures = @($failures | ForEach-Object {
            [PSCustomObject]@{
                TimeCreated = if ($_.TimeCreated) { $_.TimeCreated.ToString('o') } else { $null }
                Id          = $_.Id
                Message     = $_.Message
            }
        })
    }
    catch {
        Write-Status "Unable to read recent Windows Update events: $($_.Exception.Message)" 'WARN'
    }

    return [PSCustomObject]$result
}

function Get-ExecutionStatus {
    if ($script:OverallResult -eq 'Failed') { return 'Failed' }
    if ($script:RebootIssued) { return 'SuccessRebootInitiated' }
    if ($script:OverallResult -match 'Persistent') { return 'SuccessWithWarnings' }
    if (@($script:ActionHistory | Where-Object Level -eq 'ERROR').Count -gt 0) { return 'Failed' }
    if (@($script:ActionHistory | Where-Object Level -eq 'WARNING').Count -gt 0) { return 'SuccessWithWarnings' }
    return 'Success'
}

function Write-ExecutionTelemetry {
    try {
        $runEnd = Get-Date
        $warnings = @($script:ActionHistory | Where-Object Level -eq 'WARNING').Count
        $errors = @($script:ActionHistory | Where-Object Level -eq 'ERROR').Count
        $status = Get-ExecutionStatus
        $flags = @($script:CurrentFlags)
        $clear = @($script:ClearResults)
        $causeDetails = @($script:RebootCauseDetails)
        $previousUpdateContext = Get-PreviousWindowsUpdateContext

        $event = [ordered]@{
            EventType                   = 'maintenance.execution'
            Filesystem410 = (Get-CCFilesystem410 | ConvertTo-Json -Compress)
            ComputerName                = $script:ComputerName
            Domain                      = $script:Domain
            ScriptName                  = $script:ScriptName
            ScriptVersion               = $script:ScriptVersion
            RunId                       = $script:RunId
            Status                      = $status
            ExitCode                    = $script:ExitCode
            StartTime                   = $script:RunStart.ToString('o')
            EndTime                     = $runEnd.ToString('o')
            DurationSeconds             = [math]::Round(($runEnd - $script:RunStart).TotalSeconds, 2)
            WarningCount                = $warnings
            ErrorCount                  = $errors
            Timestamp                   = $runEnd.ToUniversalTime().ToString('o')
            Stage                       = $script:CurrentStage
            OverallResult               = $script:OverallResult
            FailureMessage              = $script:FailureMessage
        UpdateBootEvidence = (Get-UpdateBootEvidence)
            RebootIssued                = $script:RebootIssued
            RebootReason                = $script:RebootReason
            RebootDelaySeconds          = $RebootDelaySeconds
            RebootVerified              = $script:RebootVerified
            PreviousBootTime            = $script:PreviousBootTime
            CurrentBoot                 = $script:BootSnapshot
            LoggedOnUsers               = @($script:LoggedOnUsers)
            LoggedOnUserCount           = @($script:LoggedOnUsers).Count
            PendingReboot                = ($flags.Count -gt 0)
            PendingRebootReasonCount     = $flags.Count
            PendingRebootReasons        = @($flags | Select-Object -Property @('Name','Type','Path','ValueName','Details'))
            RebootCauseDetails           = $causeDetails
            FinalVerificationAfterThirdReboot = [bool]$script:FinalVerificationAfterThirdReboot
            PersistentAfterThirdReboot   = [bool]$script:PersistentAfterThirdReboot
            PreviousWindowsUpdateContext = $previousUpdateContext
            StartupResumeInvocation      = [bool]$StartupResume
            UnsafeFlagCleanupEnabled     = [bool]$AllowUnsafeRebootFlagCleanup
            ManualRepairReport           = $(if ($Force -or $ManualResume) { Join-Path $LogDirectory '07_ManualUpdateRepair.latest.json' } else { $null })
            ClearActionCount             = $clear.Count
            ClearActions                 = $clear
            WindowsUpdate                = $script:UpdateSnapshot
            StateFilePath                = $script:StateFilePath
            StateRecovered               = $script:StateRecovered
            AbandonedCycleRecovered      = $script:AbandonedCycleRecovered
            AbandonedCycleAgeMinutes     = $script:AbandonedCycleAgeMinutes
            AbandonedCycleThresholdMinutes = $AbandonedCycleMinutes
            TextLogPath                  = $script:PublishedLogPath
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 14 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryPath -JsonLine $jsonCompact
        $event | ConvertTo-Json -Depth 14 | Set-Content -LiteralPath $script:LatestJsonPath -Encoding UTF8 -Force
        Confirm-FileWriteToDisk -Path $script:TelemetryPath
        Confirm-FileWriteToDisk -Path $script:LatestJsonPath
    }
    catch {
        Write-Warning "Failed to write execution telemetry: $($_.Exception.Message)"
    }
}

function ConvertTo-YamlScalar {
    param(
        [AllowNull()]$Value
    )

    if ($null -eq $Value) {
        return 'null'
    }

    if ($Value -is [bool]) {
        return $Value.ToString().ToLowerInvariant()
    }

    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        return [string]$Value
    }

    if ($Value -is [datetime]) {
        return "'" + $Value.ToString('yyyy-MM-dd HH:mm:ss') + "'"
    }

    $text = [string]$Value
    $text = $text -replace "`r", ' '
    $text = $text -replace "`n", ' '
    $text = $text -replace "'", "''"
    return "'" + $text + "'"
}

function New-FlagRecord {
    param(
        [string]$Name,
        [string]$Type,
        [string]$Path,
        [string]$ValueName,
        [string]$Details
    )

    [PSCustomObject]@{
        Name      = $Name
        Type      = $Type
        Path      = $Path
        ValueName = $ValueName
        Details   = $Details
    }
}

function New-ClearResult {
    param(
        [string]$Name,
        [string]$Path,
        [string]$Action,
        [string]$Status,
        [string]$Message
    )

    [PSCustomObject]@{
        Name    = $Name
        Path    = $Path
        Action  = $Action
        Status  = $Status
        Message = $Message
    }
}

function Test-RegistryKeyExists {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    try {
        Test-Path -LiteralPath $Path
    }
    catch {
        $false
    }
}

function Get-RegistryValueSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name
    )

    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        $item.$Name
    }
    catch {
        $null
    }
}


function Get-RebootCauseDetails {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [array]$Flags
    )

    $results = New-Object System.Collections.Generic.List[object]

    foreach ($flag in @($Flags)) {
        $likelySource = 'Unknown'
        $affectedItems = @()
        $explanation = [string]$flag.Details

        switch ([string]$flag.Name) {
            'WindowsUpdateRebootRequired' {
                $likelySource = 'Windows Update'
                $explanation = 'Windows Update explicitly reports that a reboot is required to finish update processing.'
            }
            'WindowsUpdatePostRebootReporting' {
                $likelySource = 'Windows Update'
                $explanation = 'Windows Update has post-reboot reporting work pending.'
            }
            'CBSRebootPending' {
                $likelySource = 'Component Based Servicing'
                $explanation = 'Windows servicing (CBS) reports a component/package change that has not completed across a reboot.'
            }
            'CBSRebootInProgress' {
                $likelySource = 'Component Based Servicing'
                $explanation = 'Windows servicing reports a reboot transaction still in progress.'
            }
            'CBSPackagesPending' {
                $likelySource = 'Component Based Servicing'
                $explanation = 'One or more Windows component packages remain pending.'
            }
            'UpdateExeVolatile' {
                $likelySource = 'Windows Installer / Update installer'
                $explanation = "UpdateExeVolatile remains non-zero. $($flag.Details)"
            }
            { $_ -in @('PendingFileRenameOperations','PendingFileRenameOperations2') } {
                $likelySource = 'Pending file replacement/deletion'

                # PendingFileRenameOperations is typically a sequence of source/destination
                # paths. Preserve the exact paths as evidence and infer the subsystem.
                $rawParts = @(
                    ([string]$flag.Details -split '\s+\|\s+') |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
                )

                $affectedItems = @($rawParts)

                $joined = ($rawParts -join ' ')
                if ($joined -match '(?i)\\AppPatch\\|AcPluginDlls') {
                    $likelySource = 'Windows Application Compatibility / AppPatch'
                    $explanation = 'Windows application-compatibility files are queued for rename/deletion at reboot.'
                }
                elseif ($joined -match '(?i)\\DriverStore\\|\\System32\\drivers\\') {
                    $likelySource = 'Driver installation/update'
                    $explanation = 'Driver files are queued for replacement/deletion at reboot.'
                }
                elseif ($joined -match '(?i)\\WinSxS\\|\\servicing\\') {
                    $likelySource = 'Windows Component Servicing'
                    $explanation = 'Windows servicing files are queued for replacement/deletion at reboot.'
                }
                elseif ($joined -match '(?i)\\Program Files\\Elastic\\|Elastic\\Agent') {
                    $likelySource = 'Elastic Agent'
                    $explanation = 'Elastic Agent files are queued for replacement/deletion at reboot.'
                }
                elseif ($joined -match '(?i)\.msi\b|\\Installer\\|\\Temp\\') {
                    $likelySource = 'Application installer'
                    $explanation = 'An application installer left file replacement/deletion operations pending.'
                }
                else {
                    $explanation = 'Windows has file rename/delete operations queued for the next reboot. AffectedItems contains the raw file paths.'
                }
            }
        }

        $results.Add([pscustomobject]@{
            FlagName       = [string]$flag.Name
            FlagType       = [string]$flag.Type
            RegistryPath   = [string]$flag.Path
            RegistryValue  = [string]$flag.ValueName
            LikelySource   = $likelySource
            Explanation    = $explanation
            AffectedItems  = @($affectedItems)
            RawDetails     = [string]$flag.Details
        }) | Out-Null
    }

    return @($results | ForEach-Object { $_ })
}

function Get-PreviousWindowsUpdateContext {
    $path = Join-Path $LogDirectory '06_Weekend_Windows_Updates.latest.json'

    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        return $null
    }

    try {
        $obj = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop

        return [pscustomobject]@{
            ScriptVersion            = $obj.ScriptVersion
            RunId                    = $obj.RunId
            Status                   = $obj.Status
            EndTime                  = $obj.EndTime
            UpdatesInstalled         = $obj.UpdatesInstalled
            InstalledKBs             = @($obj.InstalledKBs)
            InstalledUpdates         = @($obj.InstalledUpdates | ForEach-Object {
                [pscustomobject]@{
                    Title = $_.Title
                    KB = $_.KB
                    Result = $_.Result
                    Classification = $_.Classification
                }
            })
            PendingRebootAfter       = $obj.PendingRebootAfter
            PendingRebootReasonsAfter = @($obj.PendingRebootReasonsAfter)
        }
    }
    catch {
        Write-Status "Unable to read Script 06 latest update context: $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Get-WindowsServicingRebootFlags {
    $flags=@(Get-PendingRebootFlags | Where-Object { $_.Name -match '^(WindowsUpdateRebootRequired|CBSRebootPending|CBSRebootInProgress|CBSPackagesPending)$' })
    $info=New-Object -ComObject Microsoft.Update.SystemInfo
    if($info.RebootRequired -and !$flags.Count){$flags+=New-FlagRecord -Name 'WindowsUpdateSystemInfo' -Type 'RegistryKey' -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired' -ValueName '' -Details 'Microsoft.Update.SystemInfo reports servicing reboot required.'}
    return $flags
}

function Get-PendingRebootFlags {
    $flags = @()

    $wuRebootRequired = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    if (Test-RegistryKeyExists -Path $wuRebootRequired) {
        $flags += New-FlagRecord -Name 'WindowsUpdateRebootRequired' -Type 'RegistryKey' -Path $wuRebootRequired -ValueName '' -Details 'Windows Update indicates a reboot is required.'
    }

    $wuPostRebootReporting = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\PostRebootReporting'
    if (Test-RegistryKeyExists -Path $wuPostRebootReporting) {
        $flags += New-FlagRecord -Name 'WindowsUpdatePostRebootReporting' -Type 'RegistryKey' -Path $wuPostRebootReporting -ValueName '' -Details 'Windows Update post-reboot reporting flag is present.'
    }

    $cbsRebootPending = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    if (Test-RegistryKeyExists -Path $cbsRebootPending) {
        $flags += New-FlagRecord -Name 'CBSRebootPending' -Type 'RegistryKey' -Path $cbsRebootPending -ValueName '' -Details 'Component Based Servicing reports RebootPending.'
    }

    $cbsRebootInProgress = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootInProgress'
    if (Test-RegistryKeyExists -Path $cbsRebootInProgress) {
        $flags += New-FlagRecord -Name 'CBSRebootInProgress' -Type 'RegistryKey' -Path $cbsRebootInProgress -ValueName '' -Details 'Component Based Servicing reports RebootInProgress.'
    }

    $cbsPackagesPending = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending'
    if (Test-RegistryKeyExists -Path $cbsPackagesPending) {
        $flags += New-FlagRecord -Name 'CBSPackagesPending' -Type 'RegistryKey' -Path $cbsPackagesPending -ValueName '' -Details 'Component Based Servicing reports PackagesPending.'
    }

    $sessionManagerPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'

    $pendingFileRenameOperations = Get-RegistryValueSafe -Path $sessionManagerPath -Name 'PendingFileRenameOperations'
    if ($null -ne $pendingFileRenameOperations) {
        $details = if ($pendingFileRenameOperations -is [System.Array]) {
            ($pendingFileRenameOperations | ForEach-Object { [string]$_ }) -join ' | '
        }
        else {
            [string]$pendingFileRenameOperations
        }

        $flags += New-FlagRecord -Name 'PendingFileRenameOperations' -Type 'RegistryValue' -Path $sessionManagerPath -ValueName 'PendingFileRenameOperations' -Details $details
    }

    $pendingFileRenameOperations2 = Get-RegistryValueSafe -Path $sessionManagerPath -Name 'PendingFileRenameOperations2'
    if ($null -ne $pendingFileRenameOperations2) {
        $details = if ($pendingFileRenameOperations2 -is [System.Array]) {
            ($pendingFileRenameOperations2 | ForEach-Object { [string]$_ }) -join ' | '
        }
        else {
            [string]$pendingFileRenameOperations2
        }

        $flags += New-FlagRecord -Name 'PendingFileRenameOperations2' -Type 'RegistryValue' -Path $sessionManagerPath -ValueName 'PendingFileRenameOperations2' -Details $details
    }

    $updatesPath = 'HKLM:\SOFTWARE\Microsoft\Updates'
    $updateExeVolatile = Get-RegistryValueSafe -Path $updatesPath -Name 'UpdateExeVolatile'
    if ($null -ne $updateExeVolatile) {
        try {
            if ([int]$updateExeVolatile -ne 0) {
                $flags += New-FlagRecord -Name 'UpdateExeVolatile' -Type 'RegistryValue' -Path $updatesPath -ValueName 'UpdateExeVolatile' -Details "Value is $updateExeVolatile"
            }
        }
        catch {
            $flags += New-FlagRecord -Name 'UpdateExeVolatile' -Type 'RegistryValue' -Path $updatesPath -ValueName 'UpdateExeVolatile' -Details "Non-integer value detected: $updateExeVolatile"
        }
    }

    $script:CurrentFlags = @($flags)
    if ($flags.Count -gt 0) {
        $script:RebootCauseDetails = @(Get-RebootCauseDetails -Flags $flags)
    }
    else {
        $script:RebootCauseDetails = @()
        Write-Status 'No pending-reboot flags were detected.' 'INFO'
    }
    return @($flags)
}

function New-DefaultState {
    [PSCustomObject]@{
        Stage     = 0
        FirstSeen = $null
        LastRun      = $null
        LastBootTime = $null
        LastFlags    = @()
    }
}

function ConvertTo-StateObject {
    param(
        [Parameter(Mandatory)]
        $InputObject
    )

    $stage = 0
    try {
        $stage = [int]($InputObject.Stage)
    }
    catch {
        $stage = 0
    }

    if ($stage -lt 0 -or $stage -gt 3) {
        $stage = 0
    }

    [PSCustomObject]@{
        Stage     = $stage
        FirstSeen = $InputObject.FirstSeen
        LastRun      = $InputObject.LastRun
        LastBootTime = $InputObject.LastBootTime
        LastFlags    = @($InputObject.LastFlags)
    }
}

function Backup-BadStateFile {
    param(
        [string]$Reason
    )

    try {
        if (Test-Path -LiteralPath $script:StateFilePath) {
            $backupPath = "$($script:StateFilePath).bad-$((Get-Date).ToString('yyyyMMdd-HHmmss'))"
            Copy-Item -LiteralPath $script:StateFilePath -Destination $backupPath -Force -ErrorAction Stop
            Write-Status "Backed up unreadable reboot state file to: $backupPath" 'WARN'
        }
    }
    catch {
        Write-Status "Could not back up unreadable reboot state file. $($_.Exception.Message)" 'WARN'
    }

    Write-Status "State file reset reason: $Reason" 'WARN'
}

function Test-RebootCycleActive {
    if (-not (Test-Path -LiteralPath $script:StateFilePath -PathType Leaf)) {
        return $false
    }

    try {
        $state = Get-Content -LiteralPath $script:StateFilePath -Raw -Encoding UTF8 -ErrorAction Stop |
            ConvertFrom-Json -ErrorAction Stop

        $stage = [int]$state.Stage
        return ($stage -ge 1 -and $stage -le 3)
    }
    catch {
        # A corrupt state file must not cause a normal startup task to begin
        # a brand-new reboot cycle. The scheduled Sunday run can handle recovery.
        return $false
    }
}

function Get-State {
    if (-not (Test-Path -LiteralPath $script:StateFilePath)) {
        return New-DefaultState
    }

    try {
        $raw = Get-Content -LiteralPath $script:StateFilePath -Raw -Encoding UTF8 -ErrorAction Stop

        if ([string]::IsNullOrWhiteSpace($raw)) {
            Backup-BadStateFile -Reason 'State file was empty.'
            return New-DefaultState
        }

        $trimmed = $raw.Trim()

        try {
            $obj = $trimmed | ConvertFrom-Json -ErrorAction Stop
            return (ConvertTo-StateObject -InputObject $obj)
        }
        catch {
            # Recovery path: some systems have produced a state file missing the opening brace,
            # for example: \"Stage\": 1, ... }. Wrap it and retry instead of forcing a false first pass.
            if (($trimmed -notmatch '^\s*\{') -and ($trimmed -match '\"Stage\"\s*:') -and ($trimmed -match '\}\s*$')) {
                try {
                    $repairedJson = '{' + $trimmed
                    $obj = $repairedJson | ConvertFrom-Json -ErrorAction Stop
                    $script:StateRecovered = $true
                    Write-Status 'State file was missing the opening JSON brace. Repaired in memory and continuing staged reboot logic.' 'WARN'
                    Save-State -Stage ([int]$obj.Stage) -FirstSeen $obj.FirstSeen -LastRun $obj.LastRun -LastBootTime $obj.LastBootTime -LastFlags @($obj.LastFlags)
                    return (ConvertTo-StateObject -InputObject $obj)
                }
                catch {
                    Backup-BadStateFile -Reason "Automatic JSON brace repair failed. $($_.Exception.Message)"
                    return New-DefaultState
                }
            }

            Backup-BadStateFile -Reason "State file unreadable. $($_.Exception.Message)"
            return New-DefaultState
        }
    }
    catch {
        Backup-BadStateFile -Reason "State file could not be read. $($_.Exception.Message)"
        return New-DefaultState
    }
}

function Save-State {
    param(
        [int]$Stage,
        $FirstSeen,
        $LastRun,
        $LastBootTime,
        $LastFlags
    )

    Ensure-Folder -Path $StateDirectory

    $state = [PSCustomObject]@{
        Stage     = $Stage
        FirstSeen = if ($null -ne $FirstSeen) { [string]$FirstSeen } else { $null }
        LastRun      = if ($null -ne $LastRun) { [string]$LastRun } else { $null }
        LastBootTime = if ($null -ne $LastBootTime) { [string]$LastBootTime } else { $null }
        LastFlags    = @($LastFlags)
    }

    $json = $state | ConvertTo-Json -Depth 12
    if ([string]::IsNullOrWhiteSpace($json) -or $json.TrimStart()[0] -ne '{') {
        throw 'Generated state JSON did not begin with an opening brace. Refusing to write invalid state file.'
    }

    $unique = [guid]::NewGuid().ToString('N')
    $tempPath = Join-Path $StateDirectory ("$StateFileName.$unique.tmp")

    try {
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $fileStream = [System.IO.File]::Open($tempPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try {
            $writer = New-Object System.IO.StreamWriter($fileStream, $utf8NoBom)
            try {
                $writer.Write($json)
                $writer.Flush()
                $fileStream.Flush($true)
            }
            finally {
                $writer.Dispose()
            }
        }
        finally {
            $fileStream.Dispose()
        }

        # Validate the temp file before replacing the active state file.
        $validated = (Get-Content -LiteralPath $tempPath -Raw -Encoding UTF8 -ErrorAction Stop) | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $validated -or $null -eq $validated.Stage) {
            throw 'Temporary state file validation failed because required Stage property was missing.'
        }

        if (Test-Path -LiteralPath $script:StateFilePath) {
            Copy-Item -LiteralPath $script:StateFilePath -Destination "$($script:StateFilePath).prev" -Force -ErrorAction SilentlyContinue
        }

        Move-Item -LiteralPath $tempPath -Destination $script:StateFilePath -Force -ErrorAction Stop
        Confirm-FileWriteToDisk -Path $script:StateFilePath
        Write-Status "Saved reboot state tracking at stage $Stage." 'INFO'
    }
    catch {
        Write-Status "Failed to save reboot state file safely. Error: $($_.Exception.Message)" 'ERROR'
        try {
            if (Test-Path -LiteralPath $tempPath) {
                Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
            }
        }
        catch { }
        throw
    }
}

function Reset-State {
    try {
        if (Test-Path -LiteralPath $script:StateFilePath) {
            Remove-Item -LiteralPath $script:StateFilePath -Force -ErrorAction Stop
            Write-Status "Reset reboot state tracking." 'OK'
        }
    }
    catch {
        Write-Status "Failed to remove state file: $($_.Exception.Message)" 'WARN'
    }
}

function Remove-RegistryKeySafe {
    param(
        [string]$Name,
        [string]$Path
    )

    try {
        if (Test-Path -LiteralPath $Path) {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            $script:ClearResults += New-ClearResult -Name $Name -Path $Path -Action 'RemoveKey' -Status 'Succeeded' -Message 'Registry key removed.'
            Write-Status "Removed key for [$Name]: $Path" 'OK'
        }
        else {
            $script:ClearResults += New-ClearResult -Name $Name -Path $Path -Action 'RemoveKey' -Status 'Skipped' -Message 'Registry key not present.'
            Write-Status "Key already absent for [$Name]: $Path" 'INFO'
        }
    }
    catch {
        $script:ClearResults += New-ClearResult -Name $Name -Path $Path -Action 'RemoveKey' -Status 'Failed' -Message $_.Exception.Message
        Write-Status "Failed removing key for [$Name]: $($_.Exception.Message)" 'ERROR'
    }
}

function Remove-RegistryValueSafe {
    param(
        [string]$Name,
        [string]$Path,
        [string]$ValueName
    )

    try {
        if (Test-Path -LiteralPath $Path) {
            $currentValue = Get-RegistryValueSafe -Path $Path -Name $ValueName
            if ($null -ne $currentValue) {
                Remove-ItemProperty -LiteralPath $Path -Name $ValueName -ErrorAction Stop
                $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'RemoveValue' -Status 'Succeeded' -Message 'Registry value removed.'
                Write-Status "Removed value for [$Name]: $Path\$ValueName" 'OK'
            }
            else {
                $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'RemoveValue' -Status 'Skipped' -Message 'Registry value not present.'
                Write-Status "Value already absent for [$Name]: $Path\$ValueName" 'INFO'
            }
        }
        else {
            $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'RemoveValue' -Status 'Skipped' -Message 'Registry path not present.'
            Write-Status "Path absent for [$Name]: $Path" 'INFO'
        }
    }
    catch {
        $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'RemoveValue' -Status 'Failed' -Message $_.Exception.Message
        Write-Status "Failed removing value for [$Name]: $($_.Exception.Message)" 'ERROR'
    }
}

function Set-RegistryValueSafe {
    param(
        [string]$Name,
        [string]$Path,
        [string]$ValueName,
        $Value,
        [string]$Type
    )

    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }

        New-ItemProperty -LiteralPath $Path -Name $ValueName -PropertyType $Type -Value $Value -Force | Out-Null
        $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'SetValue' -Status 'Succeeded' -Message "Set to $Value."
        Write-Status "Set [$Name] value: $Path\$ValueName = $Value" 'OK'
    }
    catch {
        $script:ClearResults += New-ClearResult -Name $Name -Path "$Path\$ValueName" -Action 'SetValue' -Status 'Failed' -Message $_.Exception.Message
        Write-Status "Failed setting value for [$Name]: $($_.Exception.Message)" 'ERROR'
    }
}

function Clear-PendingRebootFlags {
    if ($WindowsServicingOnly) { throw 'Servicing-only closeout never clears pending reboot flags.' }
    $script:ClearResults = @()
    Write-Status "Attempting to clear persistent reboot flags..." 'WARN'

    Remove-RegistryKeySafe   -Name 'WindowsUpdateRebootRequired'      -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    Remove-RegistryKeySafe   -Name 'WindowsUpdatePostRebootReporting' -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\PostRebootReporting'
    Remove-RegistryKeySafe   -Name 'CBSRebootPending'                 -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    Remove-RegistryKeySafe   -Name 'CBSRebootInProgress'              -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootInProgress'
    Remove-RegistryKeySafe   -Name 'CBSPackagesPending'               -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending'
    Remove-RegistryValueSafe -Name 'PendingFileRenameOperations'      -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ValueName 'PendingFileRenameOperations'
    Remove-RegistryValueSafe -Name 'PendingFileRenameOperations2'     -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ValueName 'PendingFileRenameOperations2'
    Set-RegistryValueSafe    -Name 'UpdateExeVolatile'                -Path 'HKLM:\SOFTWARE\Microsoft\Updates' -ValueName 'UpdateExeVolatile' -Value 0 -Type 'DWord'

    return @($script:ClearResults)
}

function Test-AppPatchPendingRenameFlag {
    param(
        [array]$Flags
    )

    foreach ($flag in @($Flags)) {
        if ($flag.Name -in @('PendingFileRenameOperations','PendingFileRenameOperations2') -and $flag.Details -match '(?i)apppatch\\AcPluginDlls') {
            return $true
        }
    }

    return $false
}

function Stop-UpdateLockingProcessesSafe {
    $lockingProcesses = @(
        'TiWorker',
        'TrustedInstaller',
        'wuauclt',
        'UsoClient'
    )

    foreach ($processName in $lockingProcesses) {
        try {
            $processes = @(Get-Process -Name $processName -ErrorAction SilentlyContinue)
            foreach ($process in $processes) {
                try {
                    Write-Status "Stopping possible update-locking process: $($process.Name) PID $($process.Id)" 'WARN'
                    Stop-Process -Id $process.Id -Force -ErrorAction Stop
                }
                catch {
                    Write-Status "Could not stop process $($process.Name) PID $($process.Id): $($_.Exception.Message)" 'WARN'
                }
            }
        }
        catch {
            Write-Status "Process check failed for [$processName]: $($_.Exception.Message)" 'WARN'
        }
    }
}

function Resolve-PersistentRebootFlags {
    param(
        [array]$InitialFlags
    )

    if (-not $AllowUnsafeRebootFlagCleanup) {
        Write-Status 'Reboot flags remain after three reboot attempts. Registry servicing flags will not be deleted automatically.' 'WARN'
        foreach ($flag in @($InitialFlags)) {
            Write-Status "Persistent flag retained: $($flag.Name) | $($flag.Path) | $($flag.Details)" 'WARN'
        }

        if ($script:PersistentAfterThirdReboot) {
            $script:OverallResult = 'PersistentFlagsAfterThirdReboot'
        }
        else {
            $script:OverallResult = 'PersistentFlagsRemain'
        }
        $script:ExitCode = 2
        Reset-State
        Write-YamlLog
        exit 2
    }

    Write-Status 'Unsafe reboot-flag cleanup was explicitly enabled. Attempting legacy registry cleanup.' 'WARN'

    if (Test-AppPatchPendingRenameFlag -Flags $InitialFlags) {
        Write-Status 'Detected AppPatch/AcPluginDlls PendingFileRenameOperations.' 'WARN'
    }

    Stop-UpdateLockingProcessesSafe
    [void](Clear-PendingRebootFlags)
    Start-Sleep -Seconds 2

    $remainingFlags = @(Get-PendingRebootFlags)
    if ($remainingFlags.Count -gt 0) {
        Write-Status 'Reboot flags are still present after opt-in cleanup.' 'WARN'
        foreach ($flag in $remainingFlags) {
            Write-Status "Remaining flag: $($flag.Name) | $($flag.Path) | $($flag.Details)" 'WARN'
        }
        $script:OverallResult = 'PersistentFlagsRemainAfterCleanup'
        $script:ExitCode = 2
    }
    else {
        Write-Status 'Persistent reboot flags cleared after explicit opt-in cleanup.' 'OK'
        $script:OverallResult = 'PersistentFlagsCleared'
        $script:ExitCode = 0
    }

    Reset-State
    Write-YamlLog
    exit $script:ExitCode
}


function Write-YamlLog {
    try {
        $runEnd = Get-Date
        $duration = [math]::Round(($runEnd - $script:RunStart).TotalSeconds, 0)
        $flags = @($script:CurrentFlags)
        $clear = @($script:ClearResults)
        $actions = @($script:ActionHistory)

        $lines = New-Object System.Collections.Generic.List[string]

        $lines.Add("computer_name: $(ConvertTo-YamlScalar $script:ComputerName)") | Out-Null
        $lines.Add("script_name: '07_Force_Reboot_Install_Updates.ps1'") | Out-Null
        $lines.Add("script_version: '$($script:ScriptVersion)'") | Out-Null
        $lines.Add("run_id: $(ConvertTo-YamlScalar $script:RunId)") | Out-Null
        $lines.Add("domain: $(ConvertTo-YamlScalar $script:Domain)") | Out-Null
        $lines.Add("status: $(ConvertTo-YamlScalar (Get-ExecutionStatus))") | Out-Null
        $lines.Add("exit_code: $($script:ExitCode)") | Out-Null
        $lines.Add("run_started: $(ConvertTo-YamlScalar $script:RunStart)") | Out-Null
        $lines.Add("run_finished: $(ConvertTo-YamlScalar $runEnd)") | Out-Null
        $lines.Add("duration_seconds: $duration") | Out-Null
        $lines.Add("stage: $($script:CurrentStage)") | Out-Null
        $lines.Add("reboot_issued: $(ConvertTo-YamlScalar $script:RebootIssued)") | Out-Null
        $lines.Add("reboot_reason: $(ConvertTo-YamlScalar $script:RebootReason)") | Out-Null
        $lines.Add("overall_result: $(ConvertTo-YamlScalar $script:OverallResult)") | Out-Null
        $lines.Add("failure_message: $(ConvertTo-YamlScalar $script:FailureMessage)") | Out-Null
        $lines.Add("final_verification_after_third_reboot: $(ConvertTo-YamlScalar $script:FinalVerificationAfterThirdReboot)") | Out-Null
        $lines.Add("persistent_after_third_reboot: $(ConvertTo-YamlScalar $script:PersistentAfterThirdReboot)") | Out-Null
        $lines.Add("state_recovered: $(ConvertTo-YamlScalar $script:StateRecovered)") | Out-Null
        $lines.Add("abandoned_cycle_recovered: $(ConvertTo-YamlScalar $script:AbandonedCycleRecovered)") | Out-Null
        $lines.Add("abandoned_cycle_age_minutes: $(ConvertTo-YamlScalar $script:AbandonedCycleAgeMinutes)") | Out-Null
        $lines.Add("abandoned_cycle_threshold_minutes: $AbandonedCycleMinutes") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('flags_detected:') | Out-Null
        if ($flags.Count -gt 0) {
            foreach ($flag in $flags) {
                $lines.Add('  -') | Out-Null
                $lines.Add("    name: $(ConvertTo-YamlScalar $flag.Name)") | Out-Null
                $lines.Add("    type: $(ConvertTo-YamlScalar $flag.Type)") | Out-Null
                $lines.Add("    path: $(ConvertTo-YamlScalar $flag.Path)") | Out-Null
                $lines.Add("    value_name: $(ConvertTo-YamlScalar $flag.ValueName)") | Out-Null
                $lines.Add("    details: $(ConvertTo-YamlScalar $flag.Details)") | Out-Null
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }

        $lines.Add('') | Out-Null
        $lines.Add('clear_actions:') | Out-Null
        if ($clear.Count -gt 0) {
            foreach ($item in $clear) {
                $lines.Add('  -') | Out-Null
                $lines.Add("    name: $(ConvertTo-YamlScalar $item.Name)") | Out-Null
                $lines.Add("    path: $(ConvertTo-YamlScalar $item.Path)") | Out-Null
                $lines.Add("    action: $(ConvertTo-YamlScalar $item.Action)") | Out-Null
                $lines.Add("    status: $(ConvertTo-YamlScalar $item.Status)") | Out-Null
                $lines.Add("    message: $(ConvertTo-YamlScalar $item.Message)") | Out-Null
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }

        $lines.Add('') | Out-Null
        $lines.Add('actions:') | Out-Null
        if ($actions.Count -gt 0) {
            foreach ($action in $actions) {
                $lines.Add('  -') | Out-Null
                $lines.Add("    time: $(ConvertTo-YamlScalar $action.Time)") | Out-Null
                $lines.Add("    level: $(ConvertTo-YamlScalar $action.Level)") | Out-Null
                $lines.Add("    message: $(ConvertTo-YamlScalar $action.Message)") | Out-Null
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }

        $yamlTempPath = "$($script:YamlLogPath).tmp"
        Set-Content -LiteralPath $yamlTempPath -Value @($lines | ForEach-Object { $_ }) -Encoding UTF8 -Force
        Move-Item -LiteralPath $yamlTempPath -Destination $script:YamlLogPath -Force
        Confirm-FileWriteToDisk -Path $script:YamlLogPath
        Write-ExecutionTelemetry
    }
    catch {
        Write-Warning "Failed to write YAML log: $($_.Exception.Message)"
    }
}

function Test-SundayRebootAllowed {
    param([datetime]$Now = (Get-Date), [int]$DelaySeconds = 0)
    if ($Force -or $ManualResume) { return $true }
    $finish = $Now.AddSeconds($DelaySeconds)
    return ($Now.DayOfWeek -eq [DayOfWeek]::Sunday -and
        $Now.TimeOfDay -ge [timespan]'01:00:00' -and
        $finish.Date -eq $Now.Date -and $finish.TimeOfDay -lt [timespan]'20:45:00')
}

function Stop-NonSundayExecution {
    $script:OverallResult = 'DeferredOutsideSunday'
    $script:ExitCode = 0
    $script:RebootIssued = $false
    Write-Status 'SUNDAY_REBOOT_GUARD: execution deferred. Ordinary reboots are permitted only Sunday 01:00-20:45 local time, including the shutdown countdown. Use -Force only for an explicit manual override; normal frozen and thawed runs are both protected.' 'WARN'
    Complete-TextLogPublication -Reason 'Sunday-only execution guard'
    exit 0
}

function Invoke-ForcedReboot {
    param(
        [Parameter(Mandatory)]
        [string]$Reason
    )

    if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Stop-NonSundayExecution }

    $script:RebootIssued = $true
    $script:RebootReason = $Reason
    $script:ExitCode = 3010

    Write-Status "Issuing forced reboot in $RebootDelaySeconds seconds. Reason: $Reason" 'WARN'
    Write-YamlLog
    Confirm-StateWriteBeforeReboot

    $arguments = @(
        '/r'
        '/f'
        '/t'
        [string]$RebootDelaySeconds
        '/c'
        $Reason
    )

    if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Stop-NonSundayExecution }
    Assert-RebootTargetThawed
    if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Stop-NonSundayExecution }
    & shutdown.exe @arguments | Out-Null

    if ($LASTEXITCODE -ne 0) {
        throw "shutdown.exe returned exit code $LASTEXITCODE"
    }

    exit 3010
}

# This task resumes only its own bounded transaction; it never inherits -Force.
function Get-CCFreeze41 {
    $script:FreezeNote='DFC unavailable'
    $script:Dfc421=$null
    $script:Exit421=$null
    $found=$false
    try {
        if (![Environment]::Is64BitProcess) {throw 'Use 64-bit Windows PowerShell'}
        $dirs=@("$env:ProgramFiles\Faronics\Deep Freeze","$env:SystemDrive\Program Files (x86)\Faronics\Deep Freeze")
        $files=@("$env:WINDIR\SysWOW64\DFC.exe","$env:WINDIR\System32\DFC.exe") + @($dirs | ForEach-Object {"$_\Install C-0\DFC.exe";"$_\DFC.exe"})
        foreach ($file in $files) {
            if (!(Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop)) {continue}
            $script:Dfc421=$file
            $found=$true
            try {
                $p=Start-Process -FilePath $file -ArgumentList 'get /ISFROZEN' -PassThru -WindowStyle Hidden -ErrorAction Stop
                try {
                    $null=$p.Handle
                    if (!$p.WaitForExit(8000)) {throw 'DFC timed out'}
                    $p.Refresh()
                    $code=$p.ExitCode
                    $script:Exit421=$code
                    if ($null -eq $code) {throw 'No DFC exit code'}
                    $script:FreezeNote="DFC exit $code"
                    if ($code -eq 0) {return 'Thawed'}
                    if ($code -eq 1) {return 'Frozen'}
                } finally {$p.Dispose()}
            } catch {$script:FreezeNote=$_.Exception.Message}
            break
        }
        $full=$false
        $reason='Protection components detected without a usable DFC status'
        $pattern='DeepFrz|DfDisk|FarDisk|DFVol'
        $drivers=@(Get-CimInstance -ClassName Win32_SystemDriver -OperationTimeoutSec 15 -ErrorAction Stop)
        if (!$drivers.Count) {throw 'Driver inventory returned no records'}
        foreach ($driver in $drivers) {
            if ($driver.Name -match "^($pattern)" -or "$($driver.DisplayName) $($driver.PathName)" -match "Deep\s*Freez|$pattern") {
                $full=$true
                $reason="Protection driver $($driver.Name) detected without a usable DFC status"
            }
        }
        foreach ($file in (Get-ChildItem -LiteralPath "$env:WINDIR\System32\drivers" -Filter '*.sys' -ErrorAction Stop)) {
            if ($file.Name -match "^($pattern)") {$full=$true;$reason="Protection driver file $($file.Name) found"}
        }
        foreach ($entry in (Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction Stop)) {
            if ($entry.PSChildName -match "^($pattern)") {$full=$true;$reason="Protection driver registration $($entry.PSChildName) found"}
        }
        foreach ($dir in $dirs) {
            if (Test-Path -LiteralPath "$dir\Install C-0\FrzState2k.exe" -PathType Leaf -ErrorAction Stop) {$full=$true;$reason='FrzState2k.exe present without a usable DFC status'}
        }
        if ($found) {return 'Unknown'}
        if ($full) {$script:FreezeNote=$reason;return 'Unknown'}
        $script:FreezeNote='No DFC or Deep Freeze protection markers detected'
        return 'NotInstalled'
    } catch {$script:FreezeNote=$_.Exception.Message;return 'Unknown'}
}
function Assert-RebootTargetThawed {
    $df421=Get-CCFreeze41
    if ($df421 -notin 'Thawed','NotInstalled') {throw "Deep Freeze $df421 ($script:FreezeNote)"}

}

function Invoke-ManualUpdateRebootCycle {
    $taskName = 'MIS Script07 Manual Update Verification'
    $manualPath = Join-Path $StateDirectory '07_ManualUpdateRepair.json'
    $reportPath = Join-Path $LogDirectory '07_ManualUpdateRepair.latest.json'
    $manual = $null
    $report = [ordered]@{
        ComputerName=$env:COMPUTERNAME; ScriptVersion=$script:ScriptVersion
        Timestamp=(Get-Date).ToString('o'); Status='Running'; ReadyForManualFreeze=$false
        PendingReboot=$null; RebootReasons=@(); WindowsUpdateRebootRequired=$null
        RebootsRequested=0; UpdatePasses=0; DownloadsRequested=$false
        RebootVerified=$false; FailureMessage=$null
        BackgroundCloseoutStatus='NotRun'; BackgroundCloseoutFailure=$null
        BackgroundCloseoutDeferredUntilStartup=$false
    }
    $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding UTF8
    function Invoke-ManualBackgroundCloseoutPass {
        # Close background downloads/restarts, without scanning/installing new updates.
        $closeout = Join-Path $PSScriptRoot '09_Disable_Windows_Update_Services.ps1'
        if (-not (Test-Path -LiteralPath $closeout -PathType Leaf)) { throw "Missing closeout script: $closeout" }
        $argsText = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $closeout
        $child = Start-Process -FilePath "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $argsText -PassThru -WindowStyle Hidden
        try {
            if (-not $child.WaitForExit(180000)) { try { $child.Kill() } catch {}; throw 'Background update closeout exceeded three minutes; no additional reboot will be requested.' }
            $child.Refresh()
            if ($child.ExitCode -ne 0) { throw "Script 09 closeout failed with exit code $($child.ExitCode); inspect its logs." }
        }
        finally { $child.Dispose() }
        $wrong = @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.Name -in @('wuauserv','BITS','UsoSvc') -and ($_.StartMode -ne 'Disabled' -or $_.State -ne 'Stopped') })
        if ($wrong.Count -gt 0) { throw 'Core background update services are not stopped and disabled; closeout could not be verified.' }
        $rebootTask = Get-ScheduledTask -TaskPath '\Microsoft\Windows\UpdateOrchestrator\' -TaskName 'Reboot' -ErrorAction SilentlyContinue
        if ($null -ne $rebootTask -and $rebootTask.State -ne 'Disabled') { throw 'Update Orchestrator Reboot task remains enabled; closeout could not be verified.' }
    }

    function Close-ManualBackgroundUpdates {
        $lastFailure = $null
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            try {
                Write-Status "Background update closeout attempt $attempt/3." 'INFO'
                Invoke-ManualBackgroundCloseoutPass
                $report.BackgroundCloseoutStatus = 'Verified'
                $report.BackgroundCloseoutFailure = $null
                Write-Status 'Background update closeout verified.' 'OK'
                return
            }
            catch {
                $lastFailure = $_.Exception.Message
                $report.BackgroundCloseoutFailure = $lastFailure
                Write-Status "Closeout attempt $attempt failed: $lastFailure" 'WARN'
                if ($attempt -lt 3) {
                    # Repair only the same three services checked by closeout.
                    # Do not terminate shared service hosts or clear reboot flags.
                    foreach ($name in @('wuauserv','BITS','UsoSvc')) {
                        try {
                            Set-Service -Name $name -StartupType Disabled -ErrorAction Stop
                            Stop-Service -Name $name -Force -ErrorAction Stop
                            $service = Get-Service -Name $name -ErrorAction Stop
                            $service.WaitForStatus([ServiceProcess.ServiceControllerStatus]::Stopped,
                                [timespan]::FromSeconds(20))
                        }
                        catch { Write-Status "Closeout recovery for $name : $($_.Exception.Message)" 'WARN' }
                    }
                    Start-Sleep -Seconds 10
                }
            }
        }
        $report.BackgroundCloseoutStatus = 'Failed'
        throw "Background update closeout failed after three attempts: $lastFailure"
    }

    try {
        if ($Force -and $ManualResume) { throw 'Use -Force to start repair; -ManualResume is internal verification only.' }
        $boot = (Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToString('o')
        Assert-RebootTargetThawed
        if ($ManualResume) {
            # Unregister FIRST: this continuation can never queue another reboot.
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $manualPath)) { $report.Status='NoActiveTransaction'; return }
            $manual = Get-Content -LiteralPath $manualPath -Raw -ErrorAction Stop | ConvertFrom-Json
            if ([int]$manual.SchemaVersion -ne 3) { throw 'Older multi-pass transaction cancelled. Start the new one-reboot repair explicitly with -Force.' }
            if ([datetime]$boot -le [datetime]$manual.LastBoot) { throw 'A newer Windows boot was not verified. No additional reboot requested.' }
            $report.RebootsRequested=1
            $script:RebootVerified=$true
            $report.RebootVerified=$true
            Write-Status 'The one requested reboot occurred. Waiting two minutes, then verifying locally; no downloads, installations, or further reboots will be requested.' 'INFO'
            Start-Sleep -Seconds 120
            Assert-RebootTargetThawed
            Close-ManualBackgroundUpdates
            $flags = @(Get-PendingRebootFlags)
            $wuPending = [bool](New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired
            $report.WindowsUpdateRebootRequired=$wuPending
            $report.PendingReboot=($flags.Count -gt 0 -or $wuPending)
            $report.RebootReasons=@($flags | Select-Object -Property @('Name','Details'))
            if ($report.PendingReboot) {
                throw 'Pending reboot indicators remain after the single reboot. No additional reboot or update pass will run. Review RebootReasons; completion could not be verified.'
            }
            $report['Filesystem410']=Get-CCFilesystem410
            if ($report.Filesystem410.State -in @('Attention','Review')) { throw ('Check filesystem before manual freeze: '+$report.Filesystem410.Reason) }
            $report.Status='ReadyForManualFreeze'
            $report.ReadyForManualFreeze=$true
            $script:OverallResult='ManualRepairReadyForManualFreeze'
            Write-Status 'Single reboot verified: no tracked pending-reboot flags or Windows Update reboot requirement remain. Background update closeout completed. You may manually freeze the computer.' 'OK'
            return
        }

        # An explicit new -Force replaces/cancels the old multi-pass transaction.
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $manualPath -Force -ErrorAction SilentlyContinue
        Reset-State
        if (Test-Path -LiteralPath $script:StateFilePath) { throw 'Old scheduled reboot-cycle state could not be removed.' }
        try { Close-ManualBackgroundUpdates }
        catch {
            # -Force authorizes one reboot even if background service closeout
            # cannot finish before restart. Startup verification remains strict.
            if (-not $Force) { throw }
            $report.BackgroundCloseoutStatus = 'DeferredUntilStartup'
            $report.BackgroundCloseoutDeferredUntilStartup = $true
            $report.BackgroundCloseoutFailure = $_.Exception.Message
            Write-Status ("Pre-reboot closeout could not be verified. Explicit -Force will still request one thaw-verified reboot; startup will retry closeout. Computer is NOT ready to freeze. Details: {0}" -f $_.Exception.Message) 'WARN'
        }
        $flags = @(Get-PendingRebootFlags)
        $wuPending = [bool](New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired
        $report.WindowsUpdateRebootRequired=$wuPending
        $report.PendingReboot=($flags.Count -gt 0 -or $wuPending)
        $report.RebootReasons=@($flags | Select-Object -Property @('Name','Details'))
        $manual = [pscustomobject]@{ SchemaVersion=3; LastBoot=$boot; Started=(Get-Date).ToString('o'); RebootsRequested=1 }
        $manual | ConvertTo-Json | Set-Content -LiteralPath $manualPath -Encoding UTF8 -ErrorAction Stop
        $arguments = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -ManualResume -LogDirectory "{1}" -StateDirectory "{2}"' -f $PSCommandPath,$LogDirectory,$StateDirectory
        $action = New-ScheduledTaskAction -Execute "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument $arguments
        $trigger = New-ScheduledTaskTrigger -AtStartup
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 15) -MultipleInstances IgnoreNew
        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
        $report.Status='RebootRequested'
        $report.RebootsRequested=1
        $script:OverallResult='ManualRepairSingleRebootRequested'
        $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding UTF8
        Write-Status 'Manual repair: requesting exactly one reboot for existing pending work. Startup continuation only verifies and closes background updates; it cannot reboot or install anything.' 'WARN'
        Invoke-ForcedReboot -Reason 'Manual one-reboot repair: finish existing pending updates; verify once after startup.'
    }
    catch {
        $report.Status='NeedsAttention'
        $report.FailureMessage=$_.Exception.Message
        $script:OverallResult='ManualRepairNeedsAttention'
        $script:FailureMessage=$_.Exception.Message
        $script:ExitCode=2
        Write-Status $script:FailureMessage 'ERROR'
    }
    finally {
        if ($report.Status -ne 'RebootRequested') {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $manualPath -Force -ErrorAction SilentlyContinue
        }
        $report.Timestamp=(Get-Date).ToString('o')
        $report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $reportPath -Encoding UTF8
        Write-YamlLog
    }
}

# Main
# The AtStartup task always supplies -StartupResume. It exists only to continue
# an already-active Script 07 reboot sequence. It must never start a new sequence
# during an ordinary workstation boot.
if ($StartupResume -and -not (Test-RebootCycleActive)) {
    Write-Host "Script 07 startup resume: no active reboot cycle. Exiting without action." -ForegroundColor DarkGray
    exit 0
}

Initialize-Paths
if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Stop-NonSundayExecution }
Write-Status "Starting $($script:ScriptName) version $($script:ScriptVersion)." 'INFO'
Write-Status "Invocation mode: $($script:InvocationMode)." 'INFO'
Write-Status "Active staged text log path: $($script:TextLogPath)" 'INFO'
Write-Status "Completed text log publish path: $($script:PublishedLogPath)" 'INFO'
Initialize-SingleInstanceLock
if ($StartupResume -and $StartupSettlingSeconds -gt 0) {
    Write-Status "Waiting $StartupSettlingSeconds seconds after startup so Windows servicing can settle before reboot-flag evaluation." 'INFO'
    Start-Sleep -Seconds $StartupSettlingSeconds
}

try {
    if (-not (Test-IsAdministrator)) {
        $script:FailureMessage = 'Administrator privileges are required.'
        $script:OverallResult = 'Failed'
        $script:ExitCode = 1
        Write-Status $script:FailureMessage 'ERROR'
        Write-YamlLog
        exit 1
    }

    if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Stop-NonSundayExecution }
    $script:BootSnapshot = Get-BootSnapshot
    $script:LoggedOnUsers = @(Get-LoggedOnUserSnapshot)
    $script:UpdateSnapshot = Get-WindowsUpdateSnapshot

    if ($Force -or $ManualResume) {
        Invoke-ManualUpdateRebootCycle
        exit $script:ExitCode
    }

    try { Assert-RebootTargetThawed }
    catch {
        $script:OverallResult='DeferredFrozenOrUnknown'
        Write-Status $_.Exception.Message 'WARN'
        Write-YamlLog
        exit 0
    }

    Write-Status "Starting reboot flag evaluation..." 'INFO'

    try {
        $state = Get-State
        $script:PreviousBootTime = $state.LastBootTime
        if ($state.LastBootTime -and $script:BootSnapshot.LastBootTime) {
            try {
                $script:RebootVerified = ([datetime]$script:BootSnapshot.LastBootTime -gt [datetime]$state.LastBootTime)
            }
            catch {
                $script:RebootVerified = $false
            }
        }
        $flags = @($(if ($WindowsServicingOnly) { Get-WindowsServicingRebootFlags } else { Get-PendingRebootFlags }))

        $stage = 0
        try {
            $stage = [int]$state.Stage
        }
        catch {
            $stage = 0
        }

        # A shutdown, interrupted task, or failed reboot request can leave a stage file behind even
        # though no reboot occurred. A normal maintenance invocation may safely abandon that old
        # cycle and evaluate the current flags from stage 0. StartupResume must never do this because
        # it is the guard that proves the reboot actually happened before another stage is consumed.
        if (($stage -gt 0) -and (-not $script:RebootVerified) -and (-not $StartupResume)) {
            $stateAgeMinutes = $null
            $stateTimestampValid = $false

            if ($state.LastRun) {
                try {
                    $stateLastRun = [datetime]::Parse(
                        [string]$state.LastRun,
                        [System.Globalization.CultureInfo]::InvariantCulture,
                        [System.Globalization.DateTimeStyles]::RoundtripKind
                    )
                    $stateAgeMinutes = [math]::Round(((Get-Date) - $stateLastRun).TotalMinutes, 2)
                    $stateTimestampValid = $true
                }
                catch {
                    $stateTimestampValid = $false
                }
            }

            $script:AbandonedCycleAgeMinutes = $stateAgeMinutes
            if ((-not $stateTimestampValid) -or ($stateAgeMinutes -ge $AbandonedCycleMinutes)) {
                $ageText = if ($stateTimestampValid) { "$stateAgeMinutes minute(s)" } else { 'unknown (missing or invalid LastRun)' }
                Write-Status "Recovering abandoned reboot cycle at stage $stage. State age=$ageText; threshold=$AbandonedCycleMinutes minute(s); invocation=$($script:InvocationMode). Current reboot flags will be evaluated as a new cycle." 'WARN'
                Reset-State
                $state = New-DefaultState
                $stage = 0
                $script:PreviousBootTime = $null
                $script:RebootVerified = $false
                $script:StateRecovered = $true
                $script:AbandonedCycleRecovered = $true
            }
        }

        $script:CurrentStage = $stage

        switch ($stage) {
            0 {
                if ($flags.Count -eq 0) {
                    Write-Status 'No pending-reboot flags were detected. No reboot is required.' 'OK'
                    Reset-State
                    $script:OverallResult = if ($FinalVerification) { 'FinalVerificationClean' } else { 'NoRebootRequired' }
                    $script:ExitCode = 0
                    Write-YamlLog
                    exit 0
                }

                Write-Status 'Pending-reboot flags detected on the first pass. Starting a verified reboot cycle.' 'WARN'
                foreach ($flag in $flags) {
                    Write-Status "Flag detected: $($flag.Name) | $($flag.Path) | $($flag.Details)" 'WARN'
                }
                Save-State -Stage 1 -FirstSeen ((Get-Date).ToString('o')) -LastRun ((Get-Date).ToString('o')) -LastBootTime $script:BootSnapshot.LastBootTime -LastFlags $flags
                $script:OverallResult = 'PendingFlagsInitialReboot'
                Invoke-ForcedReboot -Reason 'Pending reboot flags detected during maintenance closeout.'
            }

            1 {
                if (-not $script:RebootVerified) {
                    Write-Status 'The stage-1 reboot has not been verified by a newer Windows boot time. Refusing to consume another reboot stage.' 'ERROR'
                    $script:OverallResult = 'Stage1RebootNotVerified'
                    $script:ExitCode = 2
                    Write-YamlLog
                    exit 2
                }

                if ($flags.Count -gt 0) {
                    Write-Status "Second pass: reboot flags still detected. Issuing second reboot." 'WARN'
                    foreach ($flag in $flags) {
                        Write-Status "Flag detected: $($flag.Name) | $($flag.Path) | $($flag.Details)" 'WARN'
                    }

                    Save-State -Stage 2 -FirstSeen $state.FirstSeen -LastRun ((Get-Date).ToString('o')) -LastBootTime $script:BootSnapshot.LastBootTime -LastFlags $flags
                    $script:OverallResult = 'SecondPassRebootIssued'
                    Invoke-ForcedReboot -Reason 'Reboot flags remain after initial reboot. Issuing second reboot.'
                }
                else {
                    Write-Status "Second pass: no reboot flags detected. Resetting state and exiting normally." 'OK'
                    Reset-State
                    $script:OverallResult = 'SecondPassNoFlags'
                    Write-YamlLog
                    exit 0
                }
            }

            2 {
                if (-not $script:RebootVerified) {
                    Write-Status 'The stage-2 reboot has not been verified by a newer Windows boot time. Refusing to consume another reboot stage.' 'ERROR'
                    $script:OverallResult = 'Stage2RebootNotVerified'
                    $script:ExitCode = 2
                    Write-YamlLog
                    exit 2
                }

                if ($flags.Count -gt 0) {
                    Write-Status "Third pass: reboot flags still detected after two reboots. Issuing the third and final automatic reboot." 'WARN'
                    foreach ($flag in $flags) {
                        Write-Status "Flag before third reboot: $($flag.Name) | $($flag.Path) | $($flag.Details)" 'WARN'
                    }

                    Save-State -Stage 3 -FirstSeen $state.FirstSeen -LastRun ((Get-Date).ToString('o')) -LastBootTime $script:BootSnapshot.LastBootTime -LastFlags $flags
                    $script:OverallResult = 'ThirdRebootIssued'
                    Invoke-ForcedReboot -Reason 'Reboot flags remain after two reboots. Issuing third and final automatic reboot.'
                }
                else {
                    Write-Status "Third pass: no reboot flags detected after two reboots. Resetting state and exiting normally." 'OK'
                    Reset-State
                    $script:OverallResult = 'ThirdPassNoFlags'
                    Write-YamlLog
                    exit 0
                }
            }

            3 {
                # This is the important safety gate before the workstation can be
                # considered ready to re-freeze. No fourth automatic reboot occurs.
                $script:FinalVerificationAfterThirdReboot = $true

                if (-not $script:RebootVerified) {
                    Write-Status 'The stage-3 reboot has not been verified by a newer Windows boot time. Final readiness cannot be confirmed.' 'ERROR'
                    $script:OverallResult = 'Stage3RebootNotVerified'
                    $script:ExitCode = 2
                    Write-YamlLog
                    exit 2
                }

                if ($flags.Count -gt 0) {
                    $script:PersistentAfterThirdReboot = $true
                    Write-Status "FINAL CHECK: reboot flags are still present after the third reboot. System is NOT ready to re-freeze." 'ERROR'

                    foreach ($cause in @($script:RebootCauseDetails)) {
                        Write-Status ("Persistent reboot cause: Flag={0}; LikelySource={1}; Explanation={2}; AffectedItems={3}" -f `
                            $cause.FlagName,
                            $cause.LikelySource,
                            $cause.Explanation,
                            (@($cause.AffectedItems) -join ' | ')) 'ERROR'
                    }

                    $script:OverallResult = 'PersistentFlagsAfterThirdReboot'
                    $script:ExitCode = 2

                    # Preserve the existing opt-in cleanup behavior, but do not
                    # automatically delete servicing state unless explicitly enabled.
                    Resolve-PersistentRebootFlags -InitialFlags $flags
                }
                else {
                    Write-Status "FINAL CHECK: no reboot flags remain after the third reboot. System is safe to proceed to re-freeze." 'OK'
                    $script:PersistentAfterThirdReboot = $false
                    Reset-State
                    $script:OverallResult = 'ThirdRebootVerifiedClean'
                    $script:ExitCode = 0
                    Write-YamlLog
                    exit 0
                }
            }

            default {
                Write-Status "Unexpected state value [$stage]. Resetting state and starting over with forced initial reboot." 'WARN'
                Reset-State
                Save-State -Stage 1 -FirstSeen ((Get-Date).ToString('o')) -LastRun ((Get-Date).ToString('o')) -LastBootTime $script:BootSnapshot.LastBootTime -LastFlags $flags
                $script:CurrentStage = 0
                $script:OverallResult = 'ForcedInitialRebootAfterStateReset'
                Invoke-ForcedReboot -Reason 'State reset occurred. Performing initial forced reboot for update cycle.'
            }
        }
    }
    catch {
        $script:FailureMessage = $_.Exception.Message
        $script:OverallResult = 'Failed'
        $script:ExitCode = 3
        Write-Status "Script failed: $($_.Exception.Message)" 'ERROR'
        Write-YamlLog
        exit 3
    }
}
finally {
    # Release-SingleInstanceLock writes a status entry, so it must happen before
    # the staged log is published into C:\Logs.
    Release-SingleInstanceLock
    Complete-TextLogPublication -Reason 'Script exit or reboot handoff'
}
