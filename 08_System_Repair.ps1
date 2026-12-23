# TechConsoleForcePatch: 1.0.0
# =====================================================================
# ScriptName: 08_System_Repair.ps1
# ScriptVersion: 4.14.11
# Deep Freeze: check live status, and protection drivers.
# LastUpdated: 2026-12-22
# ComponentRepairMode: OnlineOnly
# WeeklyDiskMode: SundaySpotFix
# Changes: v4.14.11 adds guarded Adobe cleanup policy and installer health.
# Previous: v4.14.10 rechecks the Sunday window for each scheduled volume operation.
#          Record initial detection and verified outcome. Persistent problems need review.
# Previous: v4.14.9 ends Windows component repair after online verification.
#          Persistent corruption is reported for technician review.
# Previous: v4.14.8 separates retired-cache cleanup from live Windows Update reset.
#          Preserves initial service states, verifies repair evidence, guards
#          automatic reboots and reports failed local telemetry writes (exit 4).
#          Windows.old removal now requires -AllowWindowsOldCleanup.
# Previous: v4.14.7 gates cleanmgr on live Sunday readings and records follow-up capacity.
# Previous: v4.14.6 adds guarded PNRP key-access permission detection/repair,
#          ACL backup/rollback, Deep Freeze gating and structured telemetry.
#          Repair requires -AutoRepairOnDetection; disabled services are untouched.
# Previous: v4.14.0 adds >75% utilization findings and single-pass pre-cleanup disk diagnostics.
# Previous: v4.13.0 adds read-only shell handler/server validation, thumbnail
#          and preview inventories, and Explorer fault-module correlation.
#          Machine registry scope and unavailable/truncated checks are explicit.
#          No handler deletion, permission edits or Explorer restarts.
# Previous: v4.12.0 adds crash-dump readiness, retained memory-test evidence,
#          and phase-aware update-service configuration/change reporting.
#          New checks are observation-only; no tests, reboots or services changed.
# Previous: v4.11.0 adds observation-only performance, power, hardware, device,
#          boot/startup and reboot initiator diagnostics before repair and cleanup.
#          Compatible with Windows PowerShell 5.1; structured results include
#          partial/unavailable states. No new automatic repair actions.
# Previous: v4.10.0 separates disk repair from AutoRepairOnDetection.
#          Disk repairs require AllowDiskRepair; offline repair also requires
#          AllowOfflineDiskRepair. Deep Freeze systems must report Thawed and
#          ConfirmThawedMaintenanceWindow must be supplied for disk operations.
#          Frozen/unknown states defer disk operations and script-owned reboot.
#          The thawed-window switch is an administrator confirmation, not control
#          of the external Deep Freeze schedule. Existing boot repair is not cleared.
# Previous: v4.6.4 records reparse-point/security cleanup exclusions as intentional
#          safety skips instead of TempCleanup warnings and keeps a healthy RPC
#          root-cause assessment out of the warning/notes collection.
# Previous: v4.6.3 permits exact SYSTEM-profile cache targets and treats empty
# event-log queries as informational.
# Previous: v4.6.2 establishes Script 08 as the sole owner of maintenance-log
#          consolidation and adds size-based rotation for Maintenance-Telemetry.ndjson.
#          Rotated NDJSON files join the normal weekly archive/retention workflow;
#          current *.latest.json dashboard files are preserved.
#          v4.6.1 fixes maintenance-log retention so .log files are included and
#          LastWriteTime is used, prunes expired files already under C:\Logs\Old Logs,
#          permits guarded removal of C:\HP_Bios_Config, and cleans the contents of
#          C:\Temp while preserving the C:\Temp directory.
#          v4.6.0 uses the shared Maintenance.Copilot module for opt-in Copilot
#          removal and removes an accidentally appended older copy of this script.
#          v4.5.5 moves Script 08 staging out of C:\Temp so TempCleanup cannot delete the active runtime log.
#          Uses C:\ProgramData\Compton\Maintenance-Logs\Staging for the active log, then publishes the completed immutable log to C:\Logs.
#          v4.5.4 converts the active text log to Maintenance.Framework staged logging so Elastic only sees the completed immutable log.
#          Archives legacy/current Script 08 text logs before each run and publishes the completed timestamped log at finalization.
#          v4.5.3 adds mapping-safe Elastic repair summaries, distinguishes pre-existing vs newly-created reboot requirements,
#          reports DISM detection/remediation state explicitly, and fixes PowerShell 5.1 Disk Cleanup job cancellation.
#          v4.5.2 adds 14-day retention cleanup for C:\Logs\DeepFreeze JSON event files.
# Previous: v4.3.0 adds Elastic-compatible execution and repair telemetry, before/after health snapshots, detailed reboot reasons, repair-result extraction, safe finalization on all exit paths, and corrects status messaging and exit handling.
# Previous: v4.2 fixes Windows PowerShell 5.1 generic-list Count warnings in RPC and Explorer diagnostics.
# Previous: v4.1 prevents service-stop hangs by placing the stop request under its own timeout; if a service remains running after the service-state timeout, the script force-terminates its backing process when requested.
# Previous: v4.0 changes safety defaults to prevent automatic repairs, disables HP driver remediation by default, and removes Windows.old/System.sav cleanup targets while investigating boot/SSD issues.
# Previous: v3.9 adds Tier 3 HP Image Assistant driver-only remediation that runs only when CBS/SFC driver corruption is detected after DISM/SFC repair.
# Previous: v3.8 adds SFC/CBS corruption extraction and a DISM+SFC repair workflow with grep-friendly CBS/SFC markers.
# Previous: v3.7 adds explicit RPC root-cause classification output and ties EventLogSummary RPC errors to the RPC diagnostics assessment.
# Previous: v3.6 adds RPC diagnostics to separate local client/service failures from remote endpoint/network RPC failures, with grep-friendly RPC_* markers.
# Previous: v3.5 adds Explorer hang/crash diagnostics, shell extension inventory, network path checks, Explorer cache cleanup, Search service restart, and grep-friendly Explorer instability markers.
# Previous: v3.4 adds grep-friendly SSD/NVMe health logging, flags wear greater than 50%, improves Repair-Volume scan parsing, and verifies the volume again after SpotFix before considering offline repair.
# Previous: v3.3 deletes C:\HP_Bios_Config during temp cleanup and attempts Repair-Volume -SpotFix first when disk corruption is detected to avoid scheduling a reboot when possible.
# Previous: v3.2 adds native SSD/NVMe health checks, SMART failure prediction reporting, reliability counter logging, and optional smartctl reporting when available.
# Previous: v3.1 removes the storage optimization block and related SSD-detection helper.
# Previous: v3.0 rebuilds SoftwareDistribution.bak* cleanup with resumable state tracking, capped parallel deletion, timeout-safe jobs, and orphan job cleanup for Task Scheduler windows.
# Previous: v2.9 adds capped parallel SoftwareDistribution.bak* deletion, a cleanup time budget, robocopy mirror cleanup per folder, and safer Task Scheduler overlap protection.
# Previous: v2.8 adds guarded SoftwareDistribution deletion with timeout-protected robocopy/rmdir fallbacks and immediate YAML log writes before cleanup steps.
# Previous: v2.7 adds Action1 Agent validation and silent MSI installation from \\SERVER\DeploymentShare when C:\Windows\Action1\action1_agent.exe is missing.
# Previous: v2.6 replaces SoftwareDistribution cleanup with robocopy empty-folder mirror cleanup for the active folder and SoftwareDistribution.bak* folders.
# =====================================================================

[CmdletBinding()]
param(
    [ValidateRange(1,99)][int]$DiskWarningPercent = 75,
    [ValidateRange(10,3600)][int]$DiskDiagnosticTimeoutSeconds = 300,
    [ValidateRange(2,30)][int]$PerformanceSampleSeconds = 10,
    [ValidateRange(1,30)][int]$DiagnosticDaysBack = 7,
    [switch]$AutoRepairOnDetection = $false,
    [switch]$AllowWmiRepair = $true,
    [switch]$AllowNetworkReset = $false,
    [switch]$AllowWindowsUpdateReset = $false,
    # General automatic repair does not authorize filesystem repairs.
    [switch]$AllowDiskRepair = $false,
    [switch]$AllowOfflineDiskRepair = $false,
    # Confirm a thawed window through repair reboots and post-reboot verification.
    [switch]$ConfirmThawedMaintenanceWindow = $false,
    [switch]$AllowFirewallReset = $false,
    [switch]$AllowIconCacheRebuild = $false,
    [switch]$AllowExplorerHealthRepair = $true,
    [switch]$AllowSearchServiceRestart = $true,
    [switch]$AllowHpDriverRepairFromCbs = $false,
    [string]$HpImageAssistantSourcePath = '\\SERVER\DeploymentShare\HPImageAssistant',
    [string]$HpImageAssistantLocalPath = 'C:\ProgramData\SystemRepair\HPImageAssistant',
    [switch]$AllowCopilotRemoval = $false,
    [switch]$AggressiveCleanup = $false,
    [switch]$ClearEventLogs = $false,
    [switch]$AutoRebootIfNeeded = $false,
    [ValidateRange(0,315360000)][int]$AutoRebootDelaySeconds = 60,
    [int]$MaxParallelSoftwareDistributionDeletes = 2,
    [int]$SoftwareDistributionCleanupTimeLimitMinutes = 40,
    [int]$SoftwareDistributionFolderJobTimeoutMinutes = 15,
    [string]$SoftwareDistributionCleanupStatePath = 'C:\ProgramData\SystemRepair\SoftwareDistributionCleanupState.json',
    [string]$LogDirectory = 'C:\Logs',
    [switch]$Force,
    # Preserve the previous operating system unless removal is explicitly requested.
    [switch]$AllowWindowsOldCleanup,
    # Leave empty to report a missing agent without launching any installer.
    [string]$Action1InstallerPath = "",
    # Supplied by the locked Sunday launcher. No change to manual repair defaults.
    [ValidatePattern('^\d{4}-\d{2}-\d{2}$')][string]$SundayRepairDate
)

$ErrorActionPreference = 'Stop'

$script:ScriptName = '08_System_Repair.ps1'
$script:ScriptVersion = '4.14.11'
$script:RunId = [guid]::NewGuid().Guid
$script:TelemetryNdjsonPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestTelemetryPath = Join-Path $LogDirectory '08_System_Repair.latest.json'
$script:LegacyTextLogPath = Join-Path $LogDirectory '08_System_Repair.log'
$script:DedicatedStagingRoot = 'C:\ProgramData\Compton\Maintenance-Logs\Staging'
$script:LogSession = $null
$script:TextLogPath = $null
$script:PublishedTextLogPath = $null
$script:LogPublished = $false
$script:TelemetryWritten = $false
$script:FinalExitCode = 0
$script:FinalStatus = 'Running'
$script:FailureMessage = $null
$script:ObservationDiagnostics = [ordered]@{}
$script:InstallerPolicyResult="NotRun"
$script:InstallerCacheObservation=$null
$script:PendingRebootBefore = $null
$script:PendingRebootAfter = $null
$script:DiskSpaceBefore = $null
$script:DiskSpaceAfter = $null
$script:RebootInitiated = $false

$script:RunStart = Get-Date
$script:ComputerName = $env:COMPUTERNAME
$script:TimestampForFile = $script:RunStart.ToString('yyyy-MM-dd_HH-mm-ss')
$script:BaseFileName = "{0}-SystemRepair-{1}" -f $script:ComputerName, $script:TimestampForFile
$script:YamlLogPath = Join-Path $LogDirectory ($script:BaseFileName + '.yaml')

$script:Summary = [ordered]@{
    ComputerName                 = $script:ComputerName
    StartTime                    = $script:RunStart
    EndTime                      = $null
    StepsSucceeded               = 0
    StepsFailed                  = 0
    Warnings                     = 0
    RebootRequired               = $false
    PendingRebootDetected        = $null
    PendingRebootReasonsBefore   = New-Object System.Collections.Generic.List[string]
    PendingRebootReasonsAfter    = New-Object System.Collections.Generic.List[string]
    DiskCorruptionSuspected      = $null
    DiskScanStatus               = 'NotRun'
    InitialDiskScanStatus        = 'NotRun'
    SpotFixAttempted             = $false
    DiskRepairReviewRequired     = $false
    DiskMaintenanceDeferred      = $false
    DeepFreezeDiskState          = 'NotChecked' 
    DismCorruptionDetected       = $null
    SfcIntegrityViolations       = $null
    SfcRepairAttempted           = $false
    SfcRepairSucceeded           = $false
    CbsCorruptFileCount          = 0
    CbsCorruptionExtractPath     = $null
    CbsDriverCorruptionDetected  = $false
    CbsDriverCorruptionRemaining = $false
    CbsCorruptDriverFiles        = New-Object System.Collections.Generic.List[string]
    HpDriverRepairAttempted      = $false
    HpDriverRepairSucceeded      = $false
    HpImageAssistantPath         = $null
    WmiRepositoryInconsistent    = $null
    StorageHealthWarnings        = 0
    StorageFailurePredicted      = $false
    StorageWearOver50Detected     = $false
    ExplorerHangCount             = 0
    ExplorerCrashCount            = 0
    ExplorerInstabilityDetected   = $false
    NonMicrosoftShellExtensionCount = 0
    BrokenNetworkPathCount        = 0
    RpcClientSideIssueDetected    = $false
    RpcRemoteSideIssueDetected    = $false
    RpcDiagnosticsStatus          = 'NotRun'
    RepairVolumeSpotFixSucceeded = $false
    RepairsAttempted             = New-Object System.Collections.Generic.List[string]
    Notes                        = New-Object System.Collections.Generic.List[string]
}

$script:DetailedResults = New-Object System.Collections.Generic.List[object]

$script:SfcState = 'Unknown'
$script:WmiState = 'Unknown'
$script:StorageChecked = $false
$script:TelemetryFailures = New-Object System.Collections.Generic.List[string]
$script:FinalRebootCheckComplete = $false
$script:OnlineRepairPending = $false
$script:RestoreVerified = $false
# Phase 4.10. Observation only. Never schedule a repair from this function.
$script:Steps412=New-Object System.Collections.ArrayList
$script:Policy412='No deferral recorded'
$script:Dism412='Unknown'
$script:Initial412='Unknown'
$script:Post412='Unverified'
$script:Capacity4173=[ordered]@{Status='Not reached';Reason='No capacity decision';BeforeGB=$null;AfterGB=$null;Used=$null;AfterUsed=$null;Freeze='Unchecked'}
$script:Attempt412=$false
function Get-ScanResult412 {
    if ($script:Summary.DiskScanStatus -in @('CorruptionDetected','NoCorruptionReported')) { return [bool]$script:Summary.DiskCorruptionSuspected }
    return $null
}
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

function Ensure-LogDirectory {
    if (-not (Test-Path -LiteralPath $LogDirectory)) {
        New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
    }
}

function ConvertTo-YamlScalar {
    param(
        [Parameter(Mandatory)][AllowNull()]$Value
    )

    if ($null -eq $Value) {
        return 'null'
    }

    if ($Value -is [bool]) {
        return $Value.ToString().ToLowerInvariant()
    }

    if ($Value -is [datetime]) {
        return "'" + $Value.ToString('yyyy-MM-dd HH:mm:ss') + "'"
    }

    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        return [string]$Value
    }

    $text = [string]$Value
    $text = $text -replace "'", "''"
    # A single-line scalar keeps multiline native error messages valid in the YAML.
    $text = $text -replace '[\r\n]+',' '
    return "'" + $text + "'"
}

function Add-DetailedResult {
    param(
        [Parameter(Mandatory)][string]$Step,
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][string]$Message,
        [AllowNull()]$Data = $null
    )

    $script:DetailedResults.Add([PSCustomObject]@{
        Timestamp = Get-Date
        Step      = $Step
        Status    = $Status
        Message   = $Message
        Data      = $Data
    }) | Out-Null
}


function Initialize-SystemRepairLogging {
    Ensure-LogDirectory

    # Archive any legacy fixed-name log and prior timestamped Script 08 logs.
    # Maintenance.Framework places archived files under C:\Logs\Old Logs.
    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -AdditionalPatterns @(
            '08_System_Repair.log',
            '*-08_System_Repair-*.log'
        ) | Out-Null

    if (-not (Test-Path -LiteralPath $script:DedicatedStagingRoot -PathType Container)) {
        New-Item -Path $script:DedicatedStagingRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogDirectory `
        -StagingRoot $script:DedicatedStagingRoot `
        -ComputerName $script:ComputerName `
        -Timestamp $script:RunStart

    $script:TextLogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedTextLogPath = [string]$script:LogSession.PublishedPath

    $utf8 = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllLines(
        $script:TextLogPath,
        @(
            "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Script 08 staged runtime log initialized.",
            "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Run ID: $($script:RunId)",
            "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Completed log publish path: $($script:PublishedTextLogPath)"
        ),
        $utf8
    )
}

function Publish-SystemRepairLog {
    if ($script:LogPublished -or $null -eq $script:LogSession) {
        return
    }

    try {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession
        $script:LogPublished = [bool]$publishResult.Published

        if ($publishResult.Published) {
            Write-Host ("Published completed script 08 text log for Elastic: {0}" -f $script:PublishedTextLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 08 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
    catch {
        Write-Warning "Failed to publish completed Script 08 text log: $($_.Exception.Message)"
    }
}

function Write-YamlLog {
    try {
        Ensure-LogDirectory

        $lines = New-Object System.Collections.Generic.List[string]

        $lines.Add('run:') | Out-Null
        $lines.Add("  computer_name: $(ConvertTo-YamlScalar $script:ComputerName)") | Out-Null
        $lines.Add("  start_time: $(ConvertTo-YamlScalar $script:Summary.StartTime)") | Out-Null
        $lines.Add("  end_time: $(ConvertTo-YamlScalar $script:Summary.EndTime)") | Out-Null
        $lines.Add("  yaml_log_path: $(ConvertTo-YamlScalar $script:YamlLogPath)") | Out-Null
        $lines.Add("  text_log_path: $(ConvertTo-YamlScalar $script:TextLogPath)") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('settings:') | Out-Null
        $lines.Add("  auto_repair_on_detection: $(ConvertTo-YamlScalar $AutoRepairOnDetection)") | Out-Null
        $lines.Add("  allow_wmi_repair: $(ConvertTo-YamlScalar $AllowWmiRepair)") | Out-Null
        $lines.Add("  allow_network_reset: $(ConvertTo-YamlScalar $AllowNetworkReset)") | Out-Null
        $lines.Add("  allow_windows_old_cleanup: $(ConvertTo-YamlScalar $AllowWindowsOldCleanup)") | Out-Null
        $lines.Add("  allow_windows_update_reset: $(ConvertTo-YamlScalar $AllowWindowsUpdateReset)") | Out-Null
        $lines.Add("  allow_disk_repair: $(ConvertTo-YamlScalar $AllowDiskRepair)") | Out-Null
        $lines.Add("  confirm_thawed_maintenance_window: $(ConvertTo-YamlScalar $ConfirmThawedMaintenanceWindow)") | Out-Null
        $lines.Add("  allow_offline_disk_repair: $(ConvertTo-YamlScalar $AllowOfflineDiskRepair)") | Out-Null
        $lines.Add("  allow_firewall_reset: $(ConvertTo-YamlScalar $AllowFirewallReset)") | Out-Null
        $lines.Add("  allow_icon_cache_rebuild: $(ConvertTo-YamlScalar $AllowIconCacheRebuild)") | Out-Null
        $lines.Add("  allow_explorer_health_repair: $(ConvertTo-YamlScalar $AllowExplorerHealthRepair)") | Out-Null
        $lines.Add("  allow_search_service_restart: $(ConvertTo-YamlScalar $AllowSearchServiceRestart)") | Out-Null
        $lines.Add("  allow_hp_driver_repair_from_cbs: $(ConvertTo-YamlScalar $AllowHpDriverRepairFromCbs)") | Out-Null
        $lines.Add("  hp_image_assistant_source_path: $(ConvertTo-YamlScalar $HpImageAssistantSourcePath)") | Out-Null
        $lines.Add("  hp_image_assistant_local_path: $(ConvertTo-YamlScalar $HpImageAssistantLocalPath)") | Out-Null
        $lines.Add("  allow_copilot_removal: $(ConvertTo-YamlScalar $AllowCopilotRemoval)") | Out-Null
        $lines.Add("  aggressive_cleanup: $(ConvertTo-YamlScalar $AggressiveCleanup)") | Out-Null
        $lines.Add("  clear_event_logs: $(ConvertTo-YamlScalar $ClearEventLogs)") | Out-Null
        $lines.Add("  auto_reboot_if_needed: $(ConvertTo-YamlScalar $AutoRebootIfNeeded)") | Out-Null
        $lines.Add("  auto_reboot_delay_seconds: $(ConvertTo-YamlScalar $AutoRebootDelaySeconds)") | Out-Null
        $lines.Add("  max_parallel_softwaredistribution_deletes: $(ConvertTo-YamlScalar $MaxParallelSoftwareDistributionDeletes)") | Out-Null
        $lines.Add("  softwaredistribution_cleanup_time_limit_minutes: $(ConvertTo-YamlScalar $SoftwareDistributionCleanupTimeLimitMinutes)") | Out-Null
        $lines.Add("  softwaredistribution_folder_job_timeout_minutes: $(ConvertTo-YamlScalar $SoftwareDistributionFolderJobTimeoutMinutes)") | Out-Null
        $lines.Add("  softwaredistribution_cleanup_state_path: $(ConvertTo-YamlScalar $SoftwareDistributionCleanupStatePath)") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('summary:') | Out-Null
        $lines.Add("  steps_succeeded: $(ConvertTo-YamlScalar $script:Summary.StepsSucceeded)") | Out-Null
        $lines.Add("  steps_failed: $(ConvertTo-YamlScalar $script:Summary.StepsFailed)") | Out-Null
        $lines.Add("  warnings: $(ConvertTo-YamlScalar $script:Summary.Warnings)") | Out-Null
        $lines.Add("  reboot_required: $(ConvertTo-YamlScalar $script:Summary.RebootRequired)") | Out-Null
        $lines.Add("  pending_reboot_detected: $(ConvertTo-YamlScalar $script:Summary.PendingRebootDetected)") | Out-Null
        $lines.Add("  initial_disk_scan_status: $(ConvertTo-YamlScalar $script:Summary.InitialDiskScanStatus)") | Out-Null
        $lines.Add("  spotfix_attempted: $(ConvertTo-YamlScalar $script:Summary.SpotFixAttempted)") | Out-Null
        $lines.Add("  disk_repair_review_required: $(ConvertTo-YamlScalar $script:Summary.DiskRepairReviewRequired)") | Out-Null
        $lines.Add("  disk_scan_status: $(ConvertTo-YamlScalar $script:Summary.DiskScanStatus)") | Out-Null
        $lines.Add("  disk_maintenance_deferred: $(ConvertTo-YamlScalar $script:Summary.DiskMaintenanceDeferred)") | Out-Null
        $lines.Add("  deep_freeze_disk_state: $(ConvertTo-YamlScalar $script:Summary.DeepFreezeDiskState)") | Out-Null
        $lines.Add("  disk_corruption_suspected: $(ConvertTo-YamlScalar (Get-ScanResult412))") | Out-Null
        $lines.Add("  dism_corruption_detected: $(ConvertTo-YamlScalar $script:Summary.DismCorruptionDetected)") | Out-Null
        $lines.Add("  dism_assessment: $(ConvertTo-YamlScalar $script:Dism412)") | Out-Null
        $lines.Add("  sfc_assessment: $(ConvertTo-YamlScalar $script:SfcState)") | Out-Null
        $lines.Add("  wmi_assessment: $(ConvertTo-YamlScalar $script:WmiState)") | Out-Null
        $lines.Add("  sfc_integrity_violations: $(ConvertTo-YamlScalar $script:Summary.SfcIntegrityViolations)") | Out-Null
        $lines.Add("  sfc_repair_attempted: $(ConvertTo-YamlScalar $script:Summary.SfcRepairAttempted)") | Out-Null
        $lines.Add("  sfc_repair_succeeded: $(ConvertTo-YamlScalar $script:Summary.SfcRepairSucceeded)") | Out-Null
        $lines.Add("  cbs_corrupt_file_count: $(ConvertTo-YamlScalar $script:Summary.CbsCorruptFileCount)") | Out-Null
        $lines.Add("  cbs_corruption_extract_path: $(ConvertTo-YamlScalar $script:Summary.CbsCorruptionExtractPath)") | Out-Null
        $lines.Add("  cbs_driver_corruption_detected: $(ConvertTo-YamlScalar $script:Summary.CbsDriverCorruptionDetected)") | Out-Null
        $lines.Add("  cbs_driver_corruption_remaining: $(ConvertTo-YamlScalar $script:Summary.CbsDriverCorruptionRemaining)") | Out-Null
        $lines.Add("  cbs_corrupt_driver_files: $(ConvertTo-YamlScalar (($script:Summary.CbsCorruptDriverFiles | Select-Object -Unique) -join ','))") | Out-Null
        $lines.Add("  hp_driver_repair_attempted: $(ConvertTo-YamlScalar $script:Summary.HpDriverRepairAttempted)") | Out-Null
        $lines.Add("  hp_driver_repair_succeeded: $(ConvertTo-YamlScalar $script:Summary.HpDriverRepairSucceeded)") | Out-Null
        $lines.Add("  hp_image_assistant_path: $(ConvertTo-YamlScalar $script:Summary.HpImageAssistantPath)") | Out-Null
        $lines.Add("  wmi_repository_inconsistent: $(ConvertTo-YamlScalar $script:Summary.WmiRepositoryInconsistent)") | Out-Null
        $lines.Add("  storage_health_warnings: $(ConvertTo-YamlScalar $script:Summary.StorageHealthWarnings)") | Out-Null
        $lines.Add("  storage_failure_predicted: $(ConvertTo-YamlScalar $script:Summary.StorageFailurePredicted)") | Out-Null
        $lines.Add("  storage_wear_over_50_detected: $(ConvertTo-YamlScalar $script:Summary.StorageWearOver50Detected)") | Out-Null
        $lines.Add("  explorer_hang_count: $(ConvertTo-YamlScalar $script:Summary.ExplorerHangCount)") | Out-Null
        $lines.Add("  explorer_crash_count: $(ConvertTo-YamlScalar $script:Summary.ExplorerCrashCount)") | Out-Null
        $lines.Add("  explorer_instability_detected: $(ConvertTo-YamlScalar $script:Summary.ExplorerInstabilityDetected)") | Out-Null
        $lines.Add("  non_microsoft_shell_extension_count: $(ConvertTo-YamlScalar $script:Summary.NonMicrosoftShellExtensionCount)") | Out-Null
        $lines.Add("  broken_network_path_count: $(ConvertTo-YamlScalar $script:Summary.BrokenNetworkPathCount)") | Out-Null
        $lines.Add("  rpc_client_side_issue_detected: $(ConvertTo-YamlScalar $script:Summary.RpcClientSideIssueDetected)") | Out-Null
        $lines.Add("  rpc_remote_side_issue_detected: $(ConvertTo-YamlScalar $script:Summary.RpcRemoteSideIssueDetected)") | Out-Null
        $lines.Add("  rpc_diagnostics_status: $(ConvertTo-YamlScalar $script:Summary.RpcDiagnosticsStatus)") | Out-Null
        $lines.Add("  repair_volume_spotfix_succeeded: $(ConvertTo-YamlScalar $script:Summary.RepairVolumeSpotFixSucceeded)") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('repairs_attempted:') | Out-Null
        if ($script:Summary.RepairsAttempted.Count -gt 0) {
            foreach ($repair in $script:Summary.RepairsAttempted) {
                $lines.Add("  - $(ConvertTo-YamlScalar $repair)") | Out-Null
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }
        $lines.Add('') | Out-Null

        $lines.Add('notes:') | Out-Null
        if ($script:Summary.Notes.Count -gt 0) {
            foreach ($note in $script:Summary.Notes) {
                $lines.Add("  - $(ConvertTo-YamlScalar $note)") | Out-Null
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }
        $lines.Add('') | Out-Null

        $lines.Add('detailed_results:') | Out-Null
        if ($script:DetailedResults.Count -gt 0) {
            foreach ($entry in $script:DetailedResults) {
                $lines.Add('  -') | Out-Null
                $lines.Add("    timestamp: $(ConvertTo-YamlScalar $entry.Timestamp)") | Out-Null
                $lines.Add("    step: $(ConvertTo-YamlScalar $entry.Step)") | Out-Null
                $lines.Add("    status: $(ConvertTo-YamlScalar $entry.Status)") | Out-Null
                $lines.Add("    message: $(ConvertTo-YamlScalar $entry.Message)") | Out-Null

                if ($null -eq $entry.Data) {
                    $lines.Add('    data: null') | Out-Null
                }
                elseif ($entry.Data -is [System.Collections.IDictionary]) {
                    $lines.Add('    data:') | Out-Null
                    foreach ($key in $entry.Data.Keys) {
                        $value = $entry.Data[$key]
                        if ($value -is [System.Collections.IDictionary] -or $value -is [array]) {
                            $value = ConvertTo-Json -InputObject $value -Depth 6 -Compress
                        }
                        $lines.Add("      $key`: $(ConvertTo-YamlScalar $value)") | Out-Null
                    }
                }
                else {
                    $lines.Add("    data: $(ConvertTo-YamlScalar $entry.Data)") | Out-Null
                }
            }
        }
        else {
            $lines.Add('  []') | Out-Null
        }

        Set-Content -LiteralPath $script:YamlLogPath -Value $lines -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write YAML log: $($_.Exception.Message)"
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

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }

    try {
        Ensure-LogDirectory
        Add-Content -LiteralPath $script:TextLogPath -Value $line -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write text log '$($script:TextLogPath)': $($_.Exception.Message)"
    }
}

function Add-Note {
    param([string]$Message)
    $script:Summary.Notes.Add($Message) | Out-Null
}

function Add-RepairAttempt {
    param([string]$Message)
    $script:Summary.RepairsAttempted.Add($Message) | Out-Null
}

function Complete-Step {
    param([string]$Name)
    $script:Summary.StepsSucceeded++
    Write-Log "$Name completed." 'OK'
    Add-DetailedResult -Step $Name -Status 'Succeeded' -Message "$Name completed successfully."
}

function Fail-Step {
    param(
        [string]$Name,
        [string]$Reason
    )
    $script:Summary.StepsFailed++
    Write-Log "$Name failed: $Reason" 'ERROR'
    Add-Note "$Name failed: $Reason"
    Add-DetailedResult -Step $Name -Status 'Failed' -Message $Reason
}

function Warn-Step {
    param(
        [string]$Name,
        [string]$Reason
    )
    $script:Summary.Warnings++
    Write-Log "$Name warning: $Reason" 'WARN'
    Add-Note "$Name warning: $Reason"
    Add-DetailedResult -Step $Name -Status 'Warning' -Message $Reason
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


function Set-ClassicContextMenuForHive {
    param(
        [Parameter(Mandatory)][string]$RootKey
    )

    $basePath = Join-Path $RootKey 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
    $inprocPath = Join-Path $basePath 'InprocServer32'

    if (-not (Test-Path -LiteralPath $basePath)) {
        New-Item -Path $basePath -Force | Out-Null
    }

    if (-not (Test-Path -LiteralPath $inprocPath)) {
        New-Item -Path $inprocPath -Force | Out-Null
    }

    New-ItemProperty -Path $inprocPath -Name '(default)' -Value '' -PropertyType String -Force | Out-Null
    Write-Log "Classic context menu registry value set for hive: $RootKey" 'OK'
    Add-DetailedResult -Step 'ClassicContextMenuRegistry' -Status 'Info' -Message "Classic context menu registry value set." -Data @{
        RootKey = $RootKey
        RegistryPath = $inprocPath
    }
}

function Enable-ClassicContextMenuAllUsers {
    Write-Log 'Applying classic Windows 10-style context menu for all users...' 'INFO'

    Set-ClassicContextMenuForHive -RootKey 'Registry::HKEY_CURRENT_USER'

    $userSids = Get-ChildItem Registry::HKEY_USERS |
        Where-Object {
            $_.PSChildName -match '^S-1-5-21-' -and
            $_.PSChildName -notmatch '_Classes$'
        } |
        Select-Object -ExpandProperty PSChildName

    foreach ($sid in $userSids) {
        Set-ClassicContextMenuForHive -RootKey "Registry::HKEY_USERS\$sid"
    }

    $defaultHiveName = 'HKU\DefaultTemp'
    $defaultHivePsPath = 'Registry::HKEY_USERS\DefaultTemp'
    $defaultUserNtUserDat = 'C:\Users\Default\NTUSER.DAT'

    if (Test-Path -LiteralPath $defaultUserNtUserDat) {
        $hiveLoaded = $false

        try {
            $loadResult = & reg.exe load $defaultHiveName $defaultUserNtUserDat
            if ($LASTEXITCODE -ne 0) {
                throw "Failed to load Default User hive: $($loadResult -join ' ')"
            }

            $hiveLoaded = $true
            Start-Sleep -Milliseconds 750

            Set-ClassicContextMenuForHive -RootKey $defaultHivePsPath

            Start-Sleep -Milliseconds 750
            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
            Start-Sleep -Milliseconds 750
        }
        catch {
            Write-Log "Failed to update Default User profile: $($_.Exception.Message)" 'ERROR'
            Add-DetailedResult -Step 'ClassicContextMenuDefaultUser' -Status 'Failed' -Message $_.Exception.Message
        }
        finally {
            if ($hiveLoaded) {
                $unloaded = $false

                foreach ($attempt in 1..5) {
                    $unloadResult = & reg.exe unload $defaultHiveName
                    if ($LASTEXITCODE -eq 0) {
                        $unloaded = $true
                        Write-Log 'Applied classic context menu to Default User profile.' 'OK'
                        Add-DetailedResult -Step 'ClassicContextMenuDefaultUser' -Status 'Succeeded' -Message 'Applied classic context menu to Default User profile.'
                        break
                    }

                    Start-Sleep -Seconds 1
                    [System.GC]::Collect()
                    [System.GC]::WaitForPendingFinalizers()
                }

                if (-not $unloaded) {
                    Write-Log 'Classic context menu was written to Default User profile, but unloading the hive failed. A reboot may be required before the hive is released.' 'WARN'
                    Add-DetailedResult -Step 'ClassicContextMenuDefaultUser' -Status 'Warning' -Message 'Classic context menu was written to Default User profile, but unloading the hive failed. A reboot may be required before the hive is released.'
                }
            }
        }
    }
    else {
        Write-Log 'Default User NTUSER.DAT not found; future new users were not updated.' 'WARN'
        Add-DetailedResult -Step 'ClassicContextMenuDefaultUser' -Status 'Warning' -Message 'Default User NTUSER.DAT not found; future new users were not updated.'
    }

    Write-Log 'Classic context menu registry changes applied. Users may need to sign out and back in.' 'INFO'
    Add-DetailedResult -Step 'ClassicContextMenuAllUsers' -Status 'Info' -Message 'Classic context menu registry changes applied for current, loaded, and default user profiles.'
}

function Invoke-Safely {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$ScriptBlock,
        [switch]$WarnOnly
    )

    $firstDetail = $script:DetailedResults.Count
    $failuresBefore = $script:Summary.StepsFailed
    $warningsBefore = $script:Summary.Warnings
    try {
        $observe412=$Name -in @('DiskUsageInventory','RepairVolumeScan')
        $pre412=$null
        if ($observe412) {try {$pre412=Get-CCFilesystem410} catch {}}
        $begin412=[datetime]::UtcNow.ToString('o')
        $done412=$false
        try {
            & $ScriptBlock | Out-Null
            $done412=$true
        } finally {
            $end412=[datetime]::UtcNow.ToString('o')
            $after412=$null
            if ($observe412) {try {$after412=Get-CCFilesystem410} catch {}}
            $null=$script:Steps412.Add(@{Before=$pre412;After=$after412;Name=$Name;Start=$begin412;End=$end412;Returned=$done412})
        }
        $skipped = $false
        $warning = $null
        $failure = $null
        for ($i = $firstDetail; $i -lt $script:DetailedResults.Count; $i++) {
            $entry = $script:DetailedResults[$i]
            if ($entry.Status -eq 'Failed') { $failure = $entry.Message }
            if ($entry.Status -eq 'Warning') { $warning = $entry.Message }
            if ($entry.Step -eq $Name -and $entry.Status -in @('Skipped','Deferred','SkippedSafety')) { $skipped = $true }
        }
        if ($failure -and $script:Summary.StepsFailed -eq $failuresBefore) {
            if ($WarnOnly) { $warning = $failure } else { Fail-Step -Name $Name -Reason $failure }
        }
        if ($script:Summary.StepsFailed -gt $failuresBefore) { return $false }
        if ($warning -and $script:Summary.Warnings -eq $warningsBefore) {
            Warn-Step -Name $Name -Reason $warning
        }
        if ($script:Summary.Warnings -gt $warningsBefore) {
            if (-not $warning) { Add-DetailedResult -Step $Name -Status 'Warning' -Message 'Completed with warnings. Review the step details.' }
            return $false
        }
        if ($skipped) { return $false }
        Complete-Step -Name $Name
        return $true
    }
    catch {
        if ($WarnOnly) {
            Warn-Step -Name $Name -Reason $_.Exception.Message
        }
        else {
            Fail-Step -Name $Name -Reason $_.Exception.Message
        }
        return $false
    }
}

function Ensure-Action1Agent {
    [CmdletBinding()]
    param(
        [string]$AgentPath = 'C:\Windows\Action1\action1_agent.exe',
        [string]$InstallerPath = $Action1InstallerPath
    )

    Write-Log 'Checking for Action1 Agent...' 'INFO'

    if (Test-Path -LiteralPath $AgentPath -PathType Leaf) {
        Write-Log 'Action1 Agent already exists. Skipping installation.' 'OK'
        Add-DetailedResult -Step 'Action1Agent' -Status 'Skipped' -Message 'Action1 Agent already installed.' -Data @{
            AgentPath = $AgentPath
        }
        return
    }

    if ([string]::IsNullOrWhiteSpace($InstallerPath)) {
        Warn-Step -Name 'Action1AgentValidation' -Reason 'Action1 is absent. No Action1InstallerPath configured. Installation skipped.'
        return
    }
    if ($InstallerPath -notmatch '^(?:[A-Za-z]:\\|\\\\[^\\]+\\[^\\]+\\)[^"\r\n]+\.msi$') {
        throw 'Action1InstallerPath must be an absolute MSI file path.'
    }
    Write-Log "Action1 Agent not found at $AgentPath. Preparing silent install..." 'WARN'

    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) {
        throw "Action1 Agent installer not found: $InstallerPath"
    }

    $arguments = "/i `"$InstallerPath`" /quiet /qn /norestart"
    Write-Log "Running Action1 Agent installer from $InstallerPath" 'INFO'

    $process = Start-Process -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList $arguments -Wait -PassThru -ErrorAction Stop
    if ($null -eq $process.ExitCode) { throw 'Action1 MSI returned no exit code.' }
    $exitCode = [int]$process.ExitCode

    Add-DetailedResult -Step 'Action1AgentInstall' -Status 'Info' -Message 'Action1 Agent installer finished.' -Data @{
        InstallerPath = $InstallerPath
        AgentPath     = $AgentPath
        ExitCode      = $exitCode
    }

    if ($exitCode -eq 3010 -or $exitCode -eq 1641) {
        $script:Summary.RebootRequired = $true
        Write-Log "Action1 Agent installer returned exit code $exitCode. Reboot required." 'WARN'
    }
    elseif ($exitCode -ne 0) {
        throw "Action1 Agent MSI install failed with exit code $exitCode"
    }

    Start-Sleep -Seconds 3

    if (Test-Path -LiteralPath $AgentPath -PathType Leaf) {
        Write-Log 'Action1 Agent installed successfully.' 'OK'
        Add-DetailedResult -Step 'Action1Agent' -Status 'Succeeded' -Message 'Action1 Agent detected after installation.' -Data @{
            AgentPath = $AgentPath
        }
    }
    else {
        throw 'Action1 Agent installer completed, but C:\Windows\Action1\action1_agent.exe was not detected afterward.'
    }
}

function Get-PendingRebootState {
    $result = [ordered]@{
        CBServicing_RebootPending         = $false
        WindowsUpdate_RebootRequired      = $false
        SessionManager_PendingFileRename  = $false
        SessionManager_PendingFileRename2 = $false
        UpdateExeVolatile                 = $false
        PackagesPending                   = $false
        WUAU_RebootRequired_COM           = $false
        AnyPendingReboot                  = $false
    }

    $cbsRebootPending = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $wuRebootRequired = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $packagesPending  = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending'
    $sessionMgr       = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
    $updateExe        = 'HKLM:\SOFTWARE\Microsoft\Updates'

    $readErrors = @()
    foreach ($probe in @(
        @{ Name='CBServicing_RebootPending'; Path=$cbsRebootPending }
        @{ Name='WindowsUpdate_RebootRequired'; Path=$wuRebootRequired }
        @{ Name='PackagesPending'; Path=$packagesPending }
    )) {
        try { $result[$probe.Name] = Test-Path -LiteralPath $probe.Path -ErrorAction Stop }
        catch { $readErrors += $probe.Name }
    }
    try {
        $key = Get-Item -LiteralPath $sessionMgr -ErrorAction Stop
        $result.SessionManager_PendingFileRename = [bool]$key.GetValue('PendingFileRenameOperations')
        $result.SessionManager_PendingFileRename2 = [bool]$key.GetValue('PendingFileRenameOperations2')
    } catch { $readErrors += 'SessionManager' }
    try {
        if (Test-Path -LiteralPath $updateExe -ErrorAction Stop) {
            $key = Get-Item -LiteralPath $updateExe -ErrorAction Stop
            $result.UpdateExeVolatile = ([int]$key.GetValue('UpdateExeVolatile',0) -ne 0)
        }
    } catch { $readErrors += 'UpdateExeVolatile' }
    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo -ErrorAction Stop
        $value = $sysInfo.RebootRequired
        if ($null -eq $value) { throw 'Missing restart state.' }
        $result.WUAU_RebootRequired_COM = [bool]$value
    } catch { $readErrors += 'MicrosoftUpdateSystemInfo' }

    $hasEvidence = $result.Values -contains $true
    $result.AnyPendingReboot = if ($hasEvidence) { $true } elseif ($readErrors.Count) { $null } else { $false }
    $result['AssessmentComplete'] = $readErrors.Count -eq 0
    $result['UnavailableChecks'] = [string[]]$readErrors
    Add-DetailedResult -Step 'PendingRebootCheckData' -Status 'Info' -Message 'Collected pending reboot state.' -Data $result
    [PSCustomObject]$result
}


function Invoke-DismCommand {
    param([string[]]$Arguments)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "$env:SystemRoot\System32\dism.exe"
    $psi.Arguments = $Arguments -join ' '
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        if (-not $proc.Start()) { throw "Failed to start $($psi.FileName)." }
        $stdoutRead = $proc.StandardOutput.ReadToEndAsync()
        $stderrRead = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $stdout = $stdoutRead.GetAwaiter().GetResult().Replace([string][char]0,'')
        $stderr = $stderrRead.GetAwaiter().GetResult().Replace([string][char]0,'')
        $nativeExit = $proc.ExitCode
    }
    finally { $proc.Dispose() }

    if (-not [string]::IsNullOrWhiteSpace($stdout)) {
        $stdout -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'INFO' }
    }

    if (-not [string]::IsNullOrWhiteSpace($stderr)) {
        $stderr -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'WARN' }
    }

    Add-DetailedResult -Step 'DISM' -Status 'Info' -Message ("Executed DISM: " + ($Arguments -join ' ')) -Data @{
        ExitCode = $nativeExit
    }

    return [PSCustomObject]@{
        ExitCode = $nativeExit
        StdOut   = $stdout
        StdErr   = $stderr
    }
}

function Invoke-SfcCommand {
    param([string]$Arguments)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = "$env:SystemRoot\System32\sfc.exe"
    $psi.Arguments = $Arguments
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        if (-not $proc.Start()) { throw "Failed to start $($psi.FileName)." }
        $stdoutRead = $proc.StandardOutput.ReadToEndAsync()
        $stderrRead = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $stdout = $stdoutRead.GetAwaiter().GetResult().Replace([string][char]0,'')
        $stderr = $stderrRead.GetAwaiter().GetResult().Replace([string][char]0,'')
        $nativeExit = $proc.ExitCode
    }
    finally { $proc.Dispose() }

    if (-not [string]::IsNullOrWhiteSpace($stdout)) {
        $stdout -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'INFO' }
    }

    if (-not [string]::IsNullOrWhiteSpace($stderr)) {
        $stderr -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'WARN' }
    }

    Add-DetailedResult -Step 'SFC' -Status 'Info' -Message ("Executed SFC: " + $Arguments) -Data @{
        ExitCode = $nativeExit
    }

    return [PSCustomObject]@{
        ExitCode = $nativeExit
        StdOut   = $stdout
        StdErr   = $stderr
    }
}



function Get-StorageSmartFailurePrediction {
    [CmdletBinding()]
    param()

    try {
        Get-CimInstance -Namespace 'root\wmi' -ClassName 'MSStorageDriver_FailurePredictStatus' -ErrorAction Stop |
            Select-Object InstanceName, PredictFailure, Reason
    }
    catch {
        Write-Log "SMART failure prediction status is not available through root\wmi on this system: $($_.Exception.Message)" 'WARN'
        Add-DetailedResult -Step 'StorageSmartFailurePrediction' -Status 'Warning' -Message 'SMART failure prediction status is not available through root\wmi.' -Data @{
            Error = $_.Exception.Message
        }
        @()
    }
}

function Get-StorageReliabilitySnapshot {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$PhysicalDisk
    )

    try {
        $counter = $PhysicalDisk | Get-StorageReliabilityCounter -ErrorAction Stop
        if ($null -eq $counter) {
            return $null
        }

        [PSCustomObject]@{
            Temperature          = $counter.Temperature
            Wear                 = $counter.Wear
            PowerOnHours         = $counter.PowerOnHours
            ReadErrorsTotal      = $counter.ReadErrorsTotal
            WriteErrorsTotal     = $counter.WriteErrorsTotal
            MediaErrors          = $counter.MediaErrors
            LoadUnloadCycleCount = $counter.LoadUnloadCycleCount
        }
    }
    catch {
        Write-Log "Reliability counters are not available for $($PhysicalDisk.FriendlyName): $($_.Exception.Message)" 'WARN'
        [PSCustomObject]@{
            Temperature          = $null
            Wear                 = $null
            PowerOnHours         = $null
            ReadErrorsTotal      = $null
            WriteErrorsTotal     = $null
            MediaErrors          = $null
            LoadUnloadCycleCount = $null
            Error                = $_.Exception.Message
        }
    }
}

function Invoke-SmartCtlOptionalReport {
    [CmdletBinding()]
    param()

    $smartCtl = Get-Command -Name 'smartctl.exe' -ErrorAction SilentlyContinue
    if (-not $smartCtl) {
        Add-DetailedResult -Step 'SmartCtlOptionalReport' -Status 'Skipped' -Message 'smartctl.exe is not installed or not in PATH. Native Windows storage checks were used.'
        return
    }

    Write-Log "smartctl.exe detected at $($smartCtl.Source). Capturing optional SMART summary." 'INFO'

    try {
        $scanOutput = & $smartCtl.Source --scan 2>&1
        Add-DetailedResult -Step 'SmartCtlScan' -Status 'Info' -Message 'smartctl scan output captured.' -Data @{
            SmartCtlPath = $smartCtl.Source
            ScanOutput   = ($scanOutput -join ' | ')
        }

        foreach ($line in @($scanOutput)) {
            if ($line -match '^(?<device>\S+)\s') {
                $device = $Matches.device
                $healthOutput = & $smartCtl.Source -H $device 2>&1
                Add-DetailedResult -Step 'SmartCtlHealth' -Status 'Info' -Message "smartctl health output captured for $device." -Data @{
                    Device = $device
                    Output = ($healthOutput -join ' | ')
                }
            }
        }
    }
    catch {
        Write-Log "smartctl optional report failed: $($_.Exception.Message)" 'WARN'
        Add-DetailedResult -Step 'SmartCtlOptionalReport' -Status 'Warning' -Message 'smartctl optional report failed.' -Data @{
            Error = $_.Exception.Message
        }
    }
}

function Invoke-StorageHealthCheck {
    [CmdletBinding()]
    param()

    Write-Log 'Checking SSD/NVMe/M.2 health with native Windows storage APIs...' 'INFO'

    $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop)
    if ($physicalDisks.Count -eq 0) {
        throw 'No physical disks were returned by Get-PhysicalDisk.'
    }

    $diskSummaries = New-Object System.Collections.Generic.List[object]
    $warningMessages = New-Object System.Collections.Generic.List[string]

    foreach ($disk in $physicalDisks) {
        $reliability = Get-StorageReliabilitySnapshot -PhysicalDisk $disk
        $mediaType = [string]$disk.MediaType
        $busType = if ($disk.PSObject.Properties.Name -contains 'BusType') { [string]$disk.BusType } else { 'Unknown' }
        $isSolidState = ($mediaType -match 'SSD|SCM') -or ($busType -match 'NVMe')

        $summary = [ordered]@{
            FriendlyName          = [string]$disk.FriendlyName
            SerialNumber          = [string]$disk.SerialNumber
            MediaType             = $mediaType
            BusType               = $busType
            HealthStatus          = [string]$disk.HealthStatus
            OperationalStatus     = (@($disk.OperationalStatus) -join ', ')
            SizeGB                = [math]::Round(([double]$disk.Size / 1GB), 2)
            IsSolidStateOrNVMe    = [bool]$isSolidState
            Temperature           = $reliability.Temperature
            Wear                  = $reliability.Wear
            PowerOnHours          = $reliability.PowerOnHours
            ReadErrorsTotal       = $reliability.ReadErrorsTotal
            WriteErrorsTotal      = $reliability.WriteErrorsTotal
            MediaErrors           = $reliability.MediaErrors
            LoadUnloadCycleCount  = $reliability.LoadUnloadCycleCount
        }

        $diskSummaries.Add([PSCustomObject]$summary) | Out-Null

        Write-Log ("Drive: {0} | Media: {1} | Bus: {2} | Health: {3} | Operational: {4} | Temp: {5}C | Wear: {6}% | PowerOnHours: {7}" -f $summary.FriendlyName, $summary.MediaType, $summary.BusType, $summary.HealthStatus, $summary.OperationalStatus, $summary.Temperature, $summary.Wear, $summary.PowerOnHours) 'INFO'
        Write-Log ("STORAGE_HEALTH_DATA|Computer={0}|Drive={1}|Serial={2}|Media={3}|Bus={4}|Health={5}|Operational={6}|SizeGB={7}|TemperatureC={8}|WearPercent={9}|PowerOnHours={10}|MediaErrors={11}|ReadErrorsTotal={12}|WriteErrorsTotal={13}" -f $script:ComputerName, $summary.FriendlyName, $summary.SerialNumber, $summary.MediaType, $summary.BusType, $summary.HealthStatus, $summary.OperationalStatus, $summary.SizeGB, $summary.Temperature, $summary.Wear, $summary.PowerOnHours, $summary.MediaErrors, $summary.ReadErrorsTotal, $summary.WriteErrorsTotal) 'INFO'

        if ($summary.HealthStatus -and $summary.HealthStatus -notin @('Healthy','Unknown')) {
            $warningMessages.Add("$($summary.FriendlyName) reports HealthStatus $($summary.HealthStatus).") | Out-Null
        }

        if ($summary.OperationalStatus -and $summary.OperationalStatus -notmatch 'OK|Unknown') {
            $warningMessages.Add("$($summary.FriendlyName) reports OperationalStatus $($summary.OperationalStatus).") | Out-Null
        }

        if ($null -ne $summary.Temperature -and [int]$summary.Temperature -ge 70) {
            $warningMessages.Add("$($summary.FriendlyName) temperature is $($summary.Temperature)C.") | Out-Null
        }

        if ($null -ne $summary.Wear -and [int]$summary.Wear -gt 50) {
            $script:Summary.StorageWearOver50Detected = $true
            Write-Log ("STORAGE_WEAR_GT_50|Computer={0}|Drive={1}|Serial={2}|Media={3}|Bus={4}|WearPercent={5}|Health={6}|Operational={7}" -f $script:ComputerName, $summary.FriendlyName, $summary.SerialNumber, $summary.MediaType, $summary.BusType, $summary.Wear, $summary.HealthStatus, $summary.OperationalStatus) 'WARN'
            $warningMessages.Add("$($summary.FriendlyName) wear is $($summary.Wear) percent, which is greater than the 50 percent review threshold. Review vendor interpretation and plan replacement if appropriate.") | Out-Null
        }
        elseif ($null -ne $summary.Wear -and [int]$summary.Wear -ge 80) {
            $warningMessages.Add("$($summary.FriendlyName) wear is $($summary.Wear) percent. Review vendor interpretation and plan replacement if appropriate.") | Out-Null
        }

        if (($null -ne $summary.MediaErrors -and [int64]$summary.MediaErrors -gt 0) -or
            ($null -ne $summary.ReadErrorsTotal -and [int64]$summary.ReadErrorsTotal -gt 0) -or
            ($null -ne $summary.WriteErrorsTotal -and [int64]$summary.WriteErrorsTotal -gt 0)) {
            $warningMessages.Add("$($summary.FriendlyName) reports storage reliability errors. MediaErrors=$($summary.MediaErrors), ReadErrors=$($summary.ReadErrorsTotal), WriteErrors=$($summary.WriteErrorsTotal).") | Out-Null
        }
    }

    $smartPredictions = @(Get-StorageSmartFailurePrediction)
    foreach ($prediction in $smartPredictions) {
        Write-Log ("SMART PredictFailure: {0} | Reason: {1} | Instance: {2}" -f $prediction.PredictFailure, $prediction.Reason, $prediction.InstanceName) 'INFO'
        if ([bool]$prediction.PredictFailure) {
            $script:Summary.StorageFailurePredicted = $true
            $warningMessages.Add("SMART predicts a possible storage failure for instance $($prediction.InstanceName). Reason=$($prediction.Reason).") | Out-Null
        }
    }

    if ($warningMessages.Count -gt 0) {
        $script:Summary.StorageHealthWarnings += $warningMessages.Count
        $script:Summary.Warnings += $warningMessages.Count
        foreach ($warning in $warningMessages) {
            Write-Log $warning 'WARN'
            Add-Note "Storage health warning: $warning"
        }
    }
    else {
        Write-Log 'No SSD/NVMe health warnings detected by native Windows storage checks.' 'OK'
    }

    Add-DetailedResult -Step 'StorageHealthCheck' -Status 'Info' -Message 'SSD/NVMe/M.2 health check completed.' -Data @{
        DiskSummaryJson       = (($diskSummaries | ConvertTo-Json -Depth 5 -Compress) -replace "'", "''")
        SmartPredictionJson   = (($smartPredictions | ConvertTo-Json -Depth 5 -Compress) -replace "'", "''")
        WarningCount          = $warningMessages.Count
        Warnings              = ($warningMessages -join ' | ')
    }

    $unreported = @($diskSummaries | Where-Object { -not $_.HealthStatus -or $_.HealthStatus -eq 'Unknown' })
    $script:StorageChecked = ($unreported.Count -eq 0)
    if ($unreported.Count) { Warn-Step -Name 'StorageHealthCheck' -Reason 'At least one physical disk did not report health.' }
    Invoke-SmartCtlOptionalReport
}

function Get-DiskSpaceInfo {
    param([string]$Path)

    try {
        $driveRoot = Split-Path -Path $Path -Qualifier
        if ([string]::IsNullOrWhiteSpace($driveRoot)) {
            $driveRoot = $env:SystemDrive + '\'
        }

        $drive = [System.IO.DriveInfo]::new($driveRoot)
        return @{
            FreeSpace  = [int64]$drive.AvailableFreeSpace
            TotalSize  = [int64]$drive.TotalSize
            UsedSpace  = [int64]($drive.TotalSize - $drive.AvailableFreeSpace)
        }
    }
    catch {
        return $null
    }
}

function Test-SafeCleanupPath {
    param([string]$Path)

    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $false
    }

    # Canonicalize before comparison; do not accept relative or wildcard paths.
    if ($Path -notmatch '^[A-Za-z]:\\' -or $Path -match '[*?/]|\\\.{1,2}(\\|$)|[ .](\\|$)') { return $false }
    try { $normalized = [System.IO.Path]::GetFullPath($Path).TrimEnd('\') }
    catch { return $false }
    if ($Path.TrimEnd('\') -ine $normalized) { return $false }

    # Scheduled maintenance runs as SYSTEM. Its LocalAppData lives below
    # System32, which stays blocked except for these exact cache roots.
    $systemCacheRoots = @(
        'C:\Windows\System32\config\systemprofile\AppData\Local',
        'C:\Windows\SysWOW64\config\systemprofile\AppData\Local'
    )
    $systemCacheLeaves = @(
        'Temp', 'Microsoft\Windows\INetCache', 'Microsoft\Windows\WebCache',
        'CrashDumps', 'Microsoft\Windows\DeliveryOptimization\Cache',
        'D3DSCache', 'NVIDIA\DXCache', 'NVIDIA\GLCache'
    )
    foreach ($root in $systemCacheRoots) {
        foreach ($leaf in $systemCacheLeaves) {
            if ($normalized -ieq ($root + '\' + $leaf)) { return $true }
        }
    }

    $blockedPaths = @(
        'C:\Windows\System32',
        'C:\Windows\SysWOW64',
        'C:\Program Files',
        'C:\Program Files (x86)',
        'C:\Windows\explorer.exe',
        'C:\Windows\System32\drivers'
    )

    foreach ($blocked in $blockedPaths) {
        if ($normalized -ieq $blocked -or $normalized -like ($blocked + '\*')) {
            return $false
        }
    }

    $allowedPaths = @(
        'C:\HP_Bios_Config', 'C:\Windows\Temp', 'C:\Temp', 'C:\SWSetup',
        'C:\Lab Update Scripts', 'C:\ProgramData\Win11UpgradeStage',
        'C:\Windows\Prefetch', 'C:\ProgramData\Microsoft\Windows\WER\ReportQueue'
    )
    if ($normalized -in $allowedPaths) { return $true }
    if ($env:LOCALAPPDATA -match '^[A-Za-z]:\\Users\\[^\\]+\\AppData\\Local$') {
        foreach ($leaf in $systemCacheLeaves) {
            if ($normalized -ieq ($env:LOCALAPPDATA + '\' + $leaf)) { return $true }
        }
    }
    return $false
}

function Remove-FolderContents {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Description,
        [switch]$ContentsOnly
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @{
            Success    = $true
            SpaceFreed = [int64]0
            ItemCount  = 0
            Message    = 'Path does not exist'
        }
    }

    # Reject junctions/symlinks in the target or its ancestors before cleanup.
    try {
        $probe = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        while ($null -ne $probe) {
            if (($probe.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
                return @{ Success = $false; SpaceFreed = [int64]0; ItemCount = 0; Message = 'Cleanup path traverses a reparse point' }
            }
            $probe = $probe.Parent
        }
    }
    catch {
        return @{ Success = $false; SpaceFreed = [int64]0; ItemCount = 0; Message = $_.Exception.Message }
    }

    if (-not (Test-SafeCleanupPath -Path $Path)) {
        return @{
            Success    = $false
            SpaceFreed = [int64]0
            ItemCount  = 0
            Message    = 'Path blocked for security'
        }
    }

    try {
        $linkedChild = Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction Stop |
            Where-Object { ($_.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0 } |
            Select-Object -First 1
        if ($null -ne $linkedChild) {
            return @{ Success = $false; SpaceFreed = [int64]0; ItemCount = 0; Message = 'Cleanup target contains a reparse point' }
        }

        $items = if ($ContentsOnly) {
            @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
        }
        else {
            @(Get-ChildItem -LiteralPath $Path -Recurse -Force -File -ErrorAction Stop)
        }

        $itemCount = $items.Count
        [int64]$sizeBefore = 0

        if ($itemCount -gt 0) {
            $files = if ($ContentsOnly) {
                $items | Where-Object { -not $_.PSIsContainer }
            }
            else {
                $items
            }

            if ($files.Count -gt 0) {
                $sizeSum = ($files | Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum
                if ($null -ne $sizeSum) {
                    $sizeBefore = [int64]$sizeSum
                }
            }
        }

        if ($itemCount -eq 0) {
            return @{
                Success    = $true
                SpaceFreed = [int64]0
                ItemCount  = 0
                Message    = 'Folder is empty'
            }
        }

        if ($ContentsOnly) {
            $failed = 0
            foreach ($child in $items) {
                try {
                    if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Blocked a reparse point.' }
                    Remove-Item -LiteralPath $child.FullName -Recurse -Force -ErrorAction Stop
                }
                catch {
                    $failed++
                    Write-Log "Could not remove $($child.FullName): $($_.Exception.Message)" 'WARN'
                }
            }
            if ($failed) { throw "$failed item(s) could not be removed. Partial cleanup excluded from the estimated savings." }
        }
        else {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            if (Test-Path -LiteralPath $Path -ErrorAction Stop) { throw 'Cleanup left the target in place.' }
        }

        return @{
            Success    = $true
            SpaceFreed = $sizeBefore
            ItemCount  = $itemCount
            Message    = 'Successfully cleaned'
        }
    }
    catch {
        return @{
            Success    = $false
            SpaceFreed = [int64]0
            ItemCount  = 0
            Message    = $_.Exception.Message
        }
    }
}




function Get-FolderSizeBytesSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    try {
        if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) {
            return [int64]0
        }

        $sum = (Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue |
            Where-Object { -not $_.PSIsContainer } |
            Measure-Object -Property Length -Sum -ErrorAction SilentlyContinue).Sum

        if ($null -eq $sum) { return [int64]0 }
        return [int64]$sum
    }
    catch {
        Write-Log "Unable to calculate size for ${Path}: $($_.Exception.Message)" 'WARN'
        return [int64]0
    }
}

function Test-UpdateBackupPath {
    param([string]$Path)
    # Only direct children, with an optional counter or timestamp suffix.
    return $Path -match '\AC:\\(?:Windows\\)?SoftwareDistribution\.bak(?:[._-]?[0-9]+(?:[._-][0-9]+)*)?\z'
}

function Assert-PlainDirectoryTree {
    param([Parameter(Mandatory)][string]$Path)
    $root = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (-not $root.PSIsContainer) { throw "Expected a folder at $Path." }
    for ($dir=$root; $null -ne $dir; $dir=$dir.Parent) {
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked linked path $Path." }
    }
    $queue = New-Object System.Collections.Stack
    $queue.Push($root)
    [long]$bytes = 0
    [long]$count = 0
    while ($queue.Count) {
        $dir = $queue.Pop()
        $dir.Refresh()
        if (-not $dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Folder changed at $dir." }
        foreach ($entry in $dir.EnumerateFileSystemInfos()) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked link $($entry.FullName)." }
            if ($entry -is [IO.DirectoryInfo]) { $queue.Push($entry) }
            else { $count++; $bytes += $entry.Length }
        }
    }
    return [pscustomobject]@{Files=$count; Bytes=$bytes}
}

function Remove-CheckedDirectoryTree {
    param([Parameter(Mandatory)][string]$Path)
    # Remove only individual files and empty directories. Never descend through links.
    $dir = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (-not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unsafe folder $Path." }
    foreach ($entry in $dir.EnumerateFileSystemInfos()) {
        if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked link $($entry.FullName)." }
        if ($entry -is [IO.DirectoryInfo]) { Remove-CheckedDirectoryTree -Path $entry.FullName }
        else { $entry.Delete() }
    }
    $dir.Delete($false)
}

function Remove-SoftwareDistributionBakFolders {
    [CmdletBinding()]
    param(
        [int]$MaxParallelDeletes = $MaxParallelSoftwareDistributionDeletes,
        [int]$CleanupTimeLimitMinutes = $SoftwareDistributionCleanupTimeLimitMinutes,
        [int]$FolderJobTimeoutMinutes = $SoftwareDistributionFolderJobTimeoutMinutes,
        [string]$StatePath = $SoftwareDistributionCleanupStatePath
    )

    Write-Log 'Cleaning SoftwareDistribution.bak* folders with v3.0 resumable capped parallel cleanup.' 'INFO'

    if ($MaxParallelDeletes -lt 1) { $MaxParallelDeletes = 1 }
    if ($MaxParallelDeletes -gt 4) {
        Write-Log "MaxParallelDeletes was set to $MaxParallelDeletes. Capping at 4 to avoid disk thrashing." 'WARN'
        $MaxParallelDeletes = 4
    }
    if ($CleanupTimeLimitMinutes -lt 5) {
        Write-Log "CleanupTimeLimitMinutes was set to $CleanupTimeLimitMinutes. Raising to 5 minutes." 'WARN'
        $CleanupTimeLimitMinutes = 5
    }
    if ($FolderJobTimeoutMinutes -lt 3) {
        Write-Log "FolderJobTimeoutMinutes was set to $FolderJobTimeoutMinutes. Raising to 3 minutes." 'WARN'
        $FolderJobTimeoutMinutes = 3
    }

    $cleanupStart = Get-Date
    $deadline = $cleanupStart.AddMinutes($CleanupTimeLimitMinutes)
    $jobTimeoutSeconds = [int]($FolderJobTimeoutMinutes * 60)

    $stateDirectory = Split-Path -Path $StatePath -Parent
    if (-not [string]::IsNullOrWhiteSpace($stateDirectory) -and -not (Test-Path -LiteralPath $stateDirectory)) {
        New-Item -Path $stateDirectory -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
    }

    function New-SoftwareDistributionCleanupState {
        return [PSCustomObject]@{
            Version = 3
            ComputerName = $env:COMPUTERNAME
            LastUpdated = (Get-Date).ToString('o')
            Pending = @()
            Completed = @()
            Failed = @()
            Deferred = @()
        }
    }

    function Read-SoftwareDistributionCleanupState {
        param([string]$Path)
        try {
            if (Test-Path -LiteralPath $Path) {
                $raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
                if (-not [string]::IsNullOrWhiteSpace($raw)) {
                    $loaded = $raw | ConvertFrom-Json -ErrorAction Stop
                    if ($null -ne $loaded) { return $loaded }
                }
            }
        }
        catch {
            Write-Log "Could not read SoftwareDistribution cleanup state file. A new state file will be created. Error: $($_.Exception.Message)" 'WARN'
        }
        return New-SoftwareDistributionCleanupState
    }

    function Save-SoftwareDistributionCleanupState {
        param(
            [Parameter(Mandatory = $true)]$State,
            [Parameter(Mandatory = $true)][string]$Path
        )
        try {
            $State.LastUpdated = (Get-Date).ToString('o')
            $State | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Path -Encoding UTF8 -Force
        }
        catch {
            Warn-Step -Name 'SoftwareDistributionParallelCleanup' -Reason "Could not save the backup cleanup queue. $($_.Exception.Message)"
        }
    }

    function Get-StateArray {
        param($Value)
        if ($null -eq $Value) { return @() }
        return @($Value)
    }

    function Add-StatePathUnique {
        param(
            [Parameter(Mandatory = $true)]$State,
            [Parameter(Mandatory = $true)][string]$PropertyName,
            [Parameter(Mandatory = $true)][string]$Path
        )
        $existing = @(Get-StateArray $State.$PropertyName | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($existing -notcontains $Path) { $existing += $Path }
        $State.$PropertyName = @($existing | Sort-Object -Unique)
    }

    function Remove-StatePath {
        param(
            [Parameter(Mandatory = $true)]$State,
            [Parameter(Mandatory = $true)][string]$PropertyName,
            [Parameter(Mandatory = $true)][string]$Path
        )
        $State.$PropertyName = @(Get-StateArray $State.$PropertyName | Where-Object { [string]$_ -ne $Path })
    }

    $state = Read-SoftwareDistributionCleanupState -Path $StatePath
    $basePaths = @('C:\Windows', 'C:\')
    $discoveredTargets = @()

    foreach ($basePath in $basePaths) {
        try {
            if (Test-Path -LiteralPath $basePath) {
                $discoveredTargets += @(
                    Get-ChildItem -LiteralPath $basePath -Directory -Force -Filter 'SoftwareDistribution.bak*' -ErrorAction Stop |
                        Where-Object { (Test-UpdateBackupPath -Path $_.FullName) -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } |
                        Select-Object -ExpandProperty FullName
                )
            }
        }
        catch {
            Warn-Step -Name 'SoftwareDistributionParallelCleanup' -Reason "Could not enumerate $basePath. $($_.Exception.Message)"
        }
    }

    $pendingFromState = @(Get-StateArray $state.Pending)
    $deferredFromState = @(Get-StateArray $state.Deferred)
    $candidateTargets = @($discoveredTargets + $pendingFromState + $deferredFromState |
        Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
        Sort-Object -Unique)

    $targets = @()
    foreach ($candidate in $candidateTargets) {
        # Persisted state is only a queue hint. It cannot authorize a new path.
        if ($candidate -isnot [string] -or -not (Test-UpdateBackupPath -Path $candidate)) {
            Warn-Step -Name 'SoftwareDistributionParallelCleanup' -Reason 'Rejected an invalid saved backup target.'
            continue
        }
        if ($discoveredTargets -contains $candidate) {
            $targets += $candidate
        }
        elseif (Test-Path -LiteralPath $candidate -ErrorAction Stop) {
            Warn-Step -Name 'SoftwareDistributionParallelCleanup' -Reason 'Rejected a queue entry that was not independently discovered as a regular backup directory.'
            continue
        }
        else {
            Remove-StatePath -State $state -PropertyName 'Pending' -Path $candidate
            Remove-StatePath -State $state -PropertyName 'Deferred' -Path $candidate
            Add-StatePathUnique -State $state -PropertyName 'Completed' -Path $candidate
        }
    }
    $targets = @($targets | Sort-Object -Unique)

    $state.Pending = @($targets)
    $state.Deferred = @()
    Save-SoftwareDistributionCleanupState -State $state -Path $StatePath

    if ($targets.Count -eq 0) {
        Write-Log 'No SoftwareDistribution.bak* folders were found or all tracked folders were already removed.' 'INFO'
        Add-DetailedResult -Step 'SoftwareDistributionParallelCleanup' -Status 'Success' -Message 'No SoftwareDistribution.bak* folders found.' -Data @{ StatePath = $StatePath }
        Write-YamlLog
        return [PSCustomObject]@{
            Success         = $true
            SpaceFreed      = [int64]0
            SpaceFreedBytes = [int64]0
            SpaceFreedMB    = [double]0
            SpaceFreedGB    = [double]0
            ItemCount       = 0
            DeletedCount    = 0
            FailedCount     = 0
            TimedOutCount   = 0
            DeferredCount   = 0
            Message         = 'No SoftwareDistribution.bak* folders found'
        }
    }

    Write-Log "Found/tracked $($targets.Count) SoftwareDistribution.bak* folder(s). Max parallel deletes: $MaxParallelDeletes. Cleanup budget: $CleanupTimeLimitMinutes minute(s). Per-folder job timeout: $FolderJobTimeoutMinutes minute(s)." 'WARN'
    Add-DetailedResult -Step 'SoftwareDistributionParallelCleanup' -Status 'Started' -Message 'Starting v3.0 resumable capped parallel SoftwareDistribution.bak* cleanup.' -Data @{
        TargetCount = $targets.Count
        MaxParallelDeletes = $MaxParallelDeletes
        CleanupTimeLimitMinutes = $CleanupTimeLimitMinutes
        FolderJobTimeoutMinutes = $FolderJobTimeoutMinutes
        StatePath = $StatePath
        Deadline = $deadline
    }
    Write-YamlLog

    [int64]$totalFreedBytes = 0
    [int]$deletedCount = 0
    [int]$failedCount = 0
    [int]$timedOutCount = 0
    [int]$deferredCount = 0
    [int]$totalItems = 0
    $failureMessages = @()
    $script:SDv3TotalFreedBytes = [int64]0
    $script:SDv3DeletedCount = 0
    $script:SDv3FailedCount = 0
    $script:SDv3TimedOutCount = 0
    $script:SDv3DeferredCount = 0
    $script:SDv3TotalItems = 0
    $script:SDv3FailureMessages = @()
    $jobs = @()
    $jobPathById = @{}
    $jobStartedById = @{}
    $queue = New-Object System.Collections.Queue
    foreach ($target in $targets) { [void]$queue.Enqueue($target) }

    # This job has its own runspace. Include the vetted functions as literal source.
    # No state-file or user-supplied string is compiled or passed to a command shell.
    $jobScript = {
        param([string]$TargetPath)
        $ErrorActionPreference = 'Stop'
        function Test-UpdateBackupPath {
            param([string]$Path)
            # Only direct children, with an optional counter or timestamp suffix.
            return $Path -match '\AC:\\(?:Windows\\)?SoftwareDistribution\.bak(?:[._-]?[0-9]+(?:[._-][0-9]+)*)?\z'
        }

        function Assert-PlainDirectoryTree {
            param([Parameter(Mandatory)][string]$Path)
            $root = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
            if (-not $root.PSIsContainer) { throw "Expected a folder at $Path." }
            for ($dir=$root; $null -ne $dir; $dir=$dir.Parent) {
                if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked linked path $Path." }
            }
            $queue = New-Object System.Collections.Stack
            $queue.Push($root)
            [long]$bytes = 0
            [long]$count = 0
            while ($queue.Count) {
                $dir = $queue.Pop()
                $dir.Refresh()
                if (-not $dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Folder changed at $dir." }
                foreach ($entry in $dir.EnumerateFileSystemInfos()) {
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked link $($entry.FullName)." }
                    if ($entry -is [IO.DirectoryInfo]) { $queue.Push($entry) }
                    else { $count++; $bytes += $entry.Length }
                }
            }
            return [pscustomobject]@{Files=$count; Bytes=$bytes}
        }

        function Remove-CheckedDirectoryTree {
            param([Parameter(Mandatory)][string]$Path)
            # Remove only individual files and empty directories. Never descend through links.
            $dir = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
            if (-not $dir.PSIsContainer -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Unsafe folder $Path." }
            foreach ($entry in $dir.EnumerateFileSystemInfos()) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Blocked link $($entry.FullName)." }
                if ($entry -is [IO.DirectoryInfo]) { Remove-CheckedDirectoryTree -Path $entry.FullName }
                else { $entry.Delete() }
            }
            $dir.Delete($false)
        }


        $result = [ordered]@{
            Path = $TargetPath
            Deleted = $false
            TimedOut = $false
            RobocopyTimedOut = $false
            RmdirTimedOut = $false
            RobocopyExitCode = $null
            SizeBytesBefore = [int64]0
            SizeMBBefore = [double]0
            SizeGBBefore = [double]0
            ItemCountBefore = 0
            Message = ''
            Started = (Get-Date).ToString('o')
            Finished = $null
        }

        try {
            if (-not (Test-UpdateBackupPath -Path $TargetPath)) { throw 'Unapproved backup path.' }
            if (Test-Path -LiteralPath $TargetPath -ErrorAction Stop) {
                $size = Assert-PlainDirectoryTree -Path $TargetPath
                $result.SizeBytesBefore = $size.Bytes
                $result.ItemCountBefore = $size.Files
                $result.SizeMBBefore = [math]::Round($size.Bytes / 1MB, 2)
                $result.SizeGBBefore = [math]::Round($size.Bytes / 1GB, 3)
                Remove-CheckedDirectoryTree -Path $TargetPath
            }
            $result.Deleted = -not (Test-Path -LiteralPath $TargetPath -ErrorAction Stop)
            if (-not $result.Deleted) { throw 'Backup directory still present.' }
            $result.Message = 'Backup directory absent after cleanup.'
        }
        catch { $result.Message = $_.Exception.Message }
        finally { $result.Finished = (Get-Date).ToString('o') }

        return [PSCustomObject]$result
    }

    function Receive-FinishedSdCleanupJobs {
        param([switch]$Force)

        $finishedJobs = @()
        foreach ($job in @($jobs)) {
            if ($Force -or $job.State -ne 'Running') { $finishedJobs += $job }
        }

        foreach ($job in $finishedJobs) {
            $targetPath = ''
            if ($jobPathById.ContainsKey($job.Id)) { $targetPath = [string]$jobPathById[$job.Id] }
            try {
                if ($job.State -eq 'Running' -and $Force) {
                    Stop-Job -Job $job -ErrorAction SilentlyContinue
                    $script:SDv3TimedOutCount++
                    $script:SDv3DeferredCount++
                    if (-not [string]::IsNullOrWhiteSpace($targetPath)) {
                        Add-StatePathUnique -State $state -PropertyName 'Deferred' -Path $targetPath
                        Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $targetPath
                        Write-Log "Stopped SoftwareDistribution cleanup job due to cleanup window ending: $targetPath" 'WARN'
                    }
                    continue
                }

                $jobResults = @(Receive-Job -Job $job -ErrorAction SilentlyContinue)
                if ($jobResults.Count -eq 0 -and -not [string]::IsNullOrWhiteSpace($targetPath)) {
                    $script:SDv3FailedCount++
                    $script:SDv3FailureMessages += "No result returned for $targetPath"
                    Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $targetPath
                    Write-Log "SoftwareDistribution cleanup job returned no result: $targetPath" 'WARN'
                    continue
                }

                foreach ($jobResult in $jobResults) {
                    if ($null -eq $jobResult) { continue }
                    $path = [string]$jobResult.Path
                    if ([string]::IsNullOrWhiteSpace($path)) { $path = $targetPath }

                    if ($jobResult.Deleted) {
                        $script:SDv3DeletedCount++
                        $script:SDv3TotalFreedBytes += [int64]$jobResult.SizeBytesBefore
                        $script:SDv3TotalItems += [int]$jobResult.ItemCountBefore
                        Remove-StatePath -State $state -PropertyName 'Pending' -Path $path
                        Remove-StatePath -State $state -PropertyName 'Deferred' -Path $path
                        Add-StatePathUnique -State $state -PropertyName 'Completed' -Path $path
                        Write-Log "Deleted SoftwareDistribution backup folder: $path" 'OK'
                    }
                    else {
                        if ($jobResult.TimedOut -or $jobResult.RobocopyTimedOut -or $jobResult.RmdirTimedOut) { $script:SDv3TimedOutCount++ }
                        $script:SDv3FailedCount++
                        $script:SDv3FailureMessages += "Failed to delete ${path}: $($jobResult.Message)"
                        Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $path
                        Write-Log "SoftwareDistribution backup folder remains and will be retried: $path | $($jobResult.Message)" 'WARN'
                    }

                    $statusText = 'Warning'
                    if ($jobResult.Deleted) { $statusText = 'Success' }
                    Add-DetailedResult -Step 'SoftwareDistributionParallelCleanup' -Status $statusText -Message $jobResult.Message -Data @{
                        Path = $path
                        Deleted = $jobResult.Deleted
                        TimedOut = $jobResult.TimedOut
                        RobocopyExitCode = $jobResult.RobocopyExitCode
                        RobocopyTimedOut = $jobResult.RobocopyTimedOut
                        RmdirTimedOut = $jobResult.RmdirTimedOut
                        StatePath = $StatePath
                    }
                    Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
                    Write-YamlLog
                }
            }
            catch {
                $script:SDv3FailedCount++
                $script:SDv3FailureMessages += "Failed to receive delete job result for ${targetPath}: $($_.Exception.Message)"
                if (-not [string]::IsNullOrWhiteSpace($targetPath)) { Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $targetPath }
                Write-Log "Failed to receive SoftwareDistribution delete job result: $($_.Exception.Message)" 'WARN'
            }
            finally {
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                $jobPathById.Remove($job.Id)
                $jobStartedById.Remove($job.Id)
            }
        }

        $remainingJobs = @()
        foreach ($job in @($jobs)) {
            if ($finishedJobs -notcontains $job) { $remainingJobs += $job }
        }
        $script:__SdCleanupRemainingJobs = $remainingJobs
    }

    try {
        while ($true) {
            Receive-FinishedSdCleanupJobs
            $jobs = @($script:__SdCleanupRemainingJobs)

            $now = Get-Date
            foreach ($job in @($jobs)) {
                if ($jobStartedById.ContainsKey($job.Id)) {
                    $ageSeconds = ($now - [datetime]$jobStartedById[$job.Id]).TotalSeconds
                    if ($ageSeconds -gt $jobTimeoutSeconds) {
                        $targetPath = [string]$jobPathById[$job.Id]
                        Stop-Job -Job $job -ErrorAction SilentlyContinue
                        Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                        $jobs = @($jobs | Where-Object { $_.Id -ne $job.Id })
                        $jobPathById.Remove($job.Id)
                        $jobStartedById.Remove($job.Id)
                        $script:SDv3TimedOutCount++
                        $script:SDv3DeferredCount++
                        Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $targetPath
                        Add-StatePathUnique -State $state -PropertyName 'Deferred' -Path $targetPath
                        Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
                        Write-Log "SoftwareDistribution delete job exceeded $FolderJobTimeoutMinutes minute timeout and was stopped: $targetPath" 'WARN'
                    }
                }
            }

            if ((Get-Date) -ge $deadline) {
                while ($queue.Count -gt 0) {
                    $deferredPath = [string]$queue.Dequeue()
                    if (Test-Path -LiteralPath $deferredPath) {
                        $script:SDv3DeferredCount++
                        Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $deferredPath
                        Add-StatePathUnique -State $state -PropertyName 'Deferred' -Path $deferredPath
                    }
                }

                foreach ($job in @($jobs)) {
                    $runningPath = ''
                    if ($jobPathById.ContainsKey($job.Id)) { $runningPath = [string]$jobPathById[$job.Id] }
                    if (-not [string]::IsNullOrWhiteSpace($runningPath)) {
                        $script:SDv3DeferredCount++
                        Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $runningPath
                        Add-StatePathUnique -State $state -PropertyName 'Deferred' -Path $runningPath
                    }
                    Stop-Job -Job $job -ErrorAction SilentlyContinue
                    Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                }
                $jobs = @()
                Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
                Write-Log "SoftwareDistribution cleanup time budget reached. Deferred folders will resume next run. Deferred count this run: $($script:SDv3DeferredCount)" 'WARN'
                break
            }

            $runningCount = @($jobs | Where-Object { $_.State -eq 'Running' }).Count
            while ($queue.Count -gt 0 -and $runningCount -lt $MaxParallelDeletes) {
                $target = [string]$queue.Dequeue()
                if (-not (Test-Path -LiteralPath $target)) {
                    Remove-StatePath -State $state -PropertyName 'Pending' -Path $target
                    Add-StatePathUnique -State $state -PropertyName 'Completed' -Path $target
                    Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
                    Write-Log "SoftwareDistribution.bak* folder no longer exists: $target" 'INFO'
                    continue
                }

                Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $target
                Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
                Write-Log "Starting v3.0 timeout-safe delete job for: $target" 'INFO'
                Add-DetailedResult -Step 'SoftwareDistributionParallelCleanup' -Status 'Queued' -Message 'Started timeout-safe resumable delete job.' -Data @{ Path = $target; StatePath = $StatePath }
                Write-YamlLog

                $jobName = 'SDCleanup_' + ([guid]::NewGuid().ToString('N'))
                $newJob = Start-Job -Name $jobName -ScriptBlock $jobScript -ArgumentList $target
                $jobs += $newJob
                $jobPathById[$newJob.Id] = $target
                $jobStartedById[$newJob.Id] = Get-Date
                $runningCount = @($jobs | Where-Object { $_.State -eq 'Running' }).Count
            }

            $runningCount = @($jobs | Where-Object { $_.State -eq 'Running' }).Count
            if ($queue.Count -eq 0 -and $runningCount -eq 0) { break }
            Start-Sleep -Seconds 2
        }

        Receive-FinishedSdCleanupJobs -Force
        $jobs = @($script:__SdCleanupRemainingJobs)
    }
    finally {
        foreach ($job in @($jobs)) {
            try {
                $targetPath = ''
                if ($jobPathById.ContainsKey($job.Id)) { $targetPath = [string]$jobPathById[$job.Id] }
                if ($job.State -eq 'Running') { Stop-Job -Job $job -ErrorAction SilentlyContinue }
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
                if (-not [string]::IsNullOrWhiteSpace($targetPath)) {
                    Add-StatePathUnique -State $state -PropertyName 'Pending' -Path $targetPath
                    Add-StatePathUnique -State $state -PropertyName 'Deferred' -Path $targetPath
                }
            }
            catch { }
        }
        Remove-Variable -Name __SdCleanupRemainingJobs -Scope Script -ErrorAction SilentlyContinue
        Save-SoftwareDistributionCleanupState -State $state -Path $StatePath
    }

    $remainingPending = @(Get-StateArray $state.Pending | Where-Object { Test-Path -LiteralPath ([string]$_) })
    $state.Pending = @($remainingPending | Sort-Object -Unique)
    Save-SoftwareDistributionCleanupState -State $state -Path $StatePath

    $totalFreedBytes = [int64]$script:SDv3TotalFreedBytes
    $deletedCount = [int]$script:SDv3DeletedCount
    $failedCount = [int]$script:SDv3FailedCount
    $timedOutCount = [int]$script:SDv3TimedOutCount
    $deferredCount = [int]$script:SDv3DeferredCount
    $totalItems = [int]$script:SDv3TotalItems
    $failureMessages = @($script:SDv3FailureMessages)
    $freedMB = [math]::Round(([double]$totalFreedBytes / 1MB), 2)
    $freedGB = [math]::Round(([double]$totalFreedBytes / 1GB), 3)
    if ($state.Pending.Count -gt 0 -and $deferredCount -eq 0) { $deferredCount = $state.Pending.Count }
    $success = ($failedCount -eq 0 -and $state.Pending.Count -eq 0)

    if ($success) {
        Write-Log "SoftwareDistribution.bak* v3.0 parallel cleanup completed. Deleted folders: $deletedCount. Remaining pending: 0." 'OK'
    }
    else {
        Write-Log "SoftwareDistribution.bak* v3.0 cleanup completed with retryable items. Deleted: $deletedCount. Failed attempts: $failedCount. Timed out: $timedOutCount. Pending for next run: $($state.Pending.Count)." 'WARN'
    }

    $finalStatus = 'Warning'
    if ($success) { $finalStatus = 'Success' }
    Add-DetailedResult -Step 'SoftwareDistributionParallelCleanup' -Status $finalStatus -Message 'SoftwareDistribution.bak* v3.0 resumable parallel cleanup finished.' -Data @{
        DeletedCount = $deletedCount
        FailedCount = $failedCount
        TimedOutCount = $timedOutCount
        DeferredCount = $deferredCount
        PendingCount = $state.Pending.Count
        SpaceFreedMB = $freedMB
        SpaceFreedGB = $freedGB
        StatePath = $StatePath
    }
    Write-YamlLog

    $message = 'SoftwareDistribution.bak* v3.0 parallel cleanup completed'
    if (-not $success) {
        $message = (($failureMessages + @("PendingCount=$($state.Pending.Count)", "TimedOutCount=$timedOutCount", "StatePath=$StatePath")) -join '; ')
    }

    return [PSCustomObject]@{
        Success         = $success
        SpaceFreed      = $totalFreedBytes
        SpaceFreedBytes = $totalFreedBytes
        SpaceFreedMB    = $freedMB
        SpaceFreedGB    = $freedGB
        ItemCount       = $totalItems
        DeletedCount    = $deletedCount
        FailedCount     = $failedCount
        TimedOutCount   = $timedOutCount
        DeferredCount   = $deferredCount
        PendingCount    = $state.Pending.Count
        StatePath       = $StatePath
        Message         = $message
    }
}

function Invoke-WindowsCleanup {
    param([int]$TimeoutSec = 300)

    try {
        $cleanmgrPath = Join-Path $env:SystemRoot 'System32\cleanmgr.exe'
        if (-not (Test-Path -LiteralPath $cleanmgrPath)) {
            throw 'Windows Disk Cleanup utility not found.'
        }

        Write-Log "Starting Windows Disk Cleanup (timeout: ${TimeoutSec}s)..." 'INFO'

        $job = Start-Job -ScriptBlock {
            $cleaner = Start-Process -FilePath "$env:SystemRoot\System32\cleanmgr.exe" -ArgumentList '/SAGERUN:1','/VERYLOWDISK' -NoNewWindow -Wait -PassThru -ErrorAction Stop
            try { [pscustomobject]@{ ExitCode = $cleaner.ExitCode } }
            finally { $cleaner.Dispose() }
        }

        $result = Wait-Job -Job $job -Timeout $TimeoutSec

        if ($null -eq $result -or $job.State -eq 'Running') {
            Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
            Remove-Job -Job $job -Force | Out-Null
            throw "Disk Cleanup timed out after $TimeoutSec seconds."
        }

        try { $proc = Receive-Job -Job $job -ErrorAction Stop }
        finally { Remove-Job -Job $job -Force -ErrorAction SilentlyContinue }
        if ($null -eq $proc.ExitCode -or $proc.ExitCode -ne 0) { throw "Disk Cleanup exit code $($proc.ExitCode)." }

        return @{
            Success  = $true
            ExitCode = $proc.ExitCode
        }
    }
    catch {
        return @{
            Success = $false
            Error   = $_.Exception.Message
        }
    }
}


function Get-DirectorySizeBytes {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
            return [int64]0
        }

        $sum = (
            Get-ChildItem -LiteralPath $Path -File -Recurse -Force -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum
        ).Sum

        if ($null -eq $sum) { return [int64]0 }
        return [int64]$sum
    }
    catch {
        Write-Log -Level WARNING -Message "Unable to calculate directory size for $Path : $($_.Exception.Message)"
        return [int64]0
    }
}

function Convert-BytesToReadableSize {
    [CmdletBinding()]
    param([Parameter(Mandatory)][int64]$Bytes)

    if ($Bytes -ge 1TB) { return ('{0:N2} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
    return "$Bytes bytes"
}

function Get-LargestChildDirectories {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RootPath,
        [ValidateRange(1,100)][int]$Top = 20
    )

    if (-not (Test-Path -LiteralPath $RootPath -PathType Container)) {
        return @()
    }

    $rows = foreach ($directory in @(
        Get-ChildItem -LiteralPath $RootPath -Directory -Force -ErrorAction SilentlyContinue
    )) {
        $sizeBytes = Get-DirectorySizeBytes -Path $directory.FullName

        [pscustomobject]@{
            RootPath      = $RootPath
            Directory     = $directory.FullName
            SizeBytes     = $sizeBytes
            SizeReadable  = Convert-BytesToReadableSize -Bytes $sizeBytes
            LastWriteTime = $directory.LastWriteTime
        }
    }

    return @(
        $rows |
        Sort-Object SizeBytes -Descending |
        Select-Object -First $Top
    )
}

function Get-DiskUsageDiagnostic {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$DeviceId,
        [ValidateRange(10,3600)][int]$TimeoutSeconds = 300,
        [ValidateRange(1,100)][int]$Top = 10,
        [long]$VolumeSizeBytes = 0,
        [long]$VolumeFreeBytes = 0,
        [int]$WarningThresholdPercent = 75
    )
    # Single traversal, no junction following, no permission changes or cleanup.
    $started = [datetime]::UtcNow
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $root = $DeviceId.TrimEnd('\') + '\'
    $sizes = @{}
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($root)
    $files = New-Object 'System.Collections.Generic.List[object]'
    $errors = New-Object 'System.Collections.Generic.List[string]'
    $skips = New-Object 'System.Collections.Generic.List[string]'
    [long]$fileCount = 0
    [long]$errorCount = 0
    [long]$skipCount = 0
    $truncated = $false
    while ($pending.Count -gt 0) {
        if ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds -or $sizes.Count -ge 200000) { $truncated = $true; break }
        $path = $pending.Pop()
        $sizes[$path] = [long]0
        # Stream one directory instead of materializing the whole volume in memory.
        Get-ChildItem -LiteralPath $path -Force -ErrorAction Continue 2>&1 | ForEach-Object {
            if ($_ -is [System.Management.Automation.ErrorRecord]) {
                $errorCount++
                if ($errors.Count -lt 30) { $errors.Add($_.ToString()) }
            }
            elseif ($timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $truncated = $true }
            elseif (($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                $skipCount++
                if ($skips.Count -lt 30) { $skips.Add($_.FullName) }
            }
            elseif ($_.PSIsContainer) { $pending.Push($_.FullName) }
            else {
                $fileCount++
                $sizes[$path] += [long]$_.Length
                $files.Add([pscustomobject]@{Path=$_.FullName;Bytes=[long]$_.Length;GB=[math]::Round($_.Length/1GB,3)})
                if ($files.Count -ge 1000) {
                    $keep = @($files | Sort-Object Bytes -Descending | Select-Object -First 30)
                    $files.Clear(); $files.AddRange([object[]]$keep)
                }
            }
        }
    }
    # Each parent total includes its descendants. Nested rows must not be added.
    foreach ($path in @($sizes.Keys | Sort-Object Length -Descending)) {
        if ($path -eq $root) { continue }
        $parent = [IO.Directory]::GetParent($path).FullName
        if ($parent.TrimEnd('\') -eq $root.TrimEnd('\')) { $parent = $root }
        if ($sizes.ContainsKey($parent)) { $sizes[$parent] += $sizes[$path] }
    }
    $rows = @(
        foreach ($path in $sizes.Keys) {
            if ($path -eq $root) { continue }
            [pscustomobject]@{Path=$path;Bytes=$sizes[$path];GB=[math]::Round($sizes[$path]/1GB,3)}
        }
    ) | Sort-Object Bytes -Descending
    $topLevel = @($rows | Where-Object { [IO.Directory]::GetParent($_.Path).FullName.TrimEnd('\') -eq $root.TrimEnd('\') } | Select-Object -First $Top)
    $breakdown = @(
        foreach ($name in @('Windows','ProgramData','Users','Program Files','Program Files (x86)')) {
            $branch = Join-Path $root $name
            $rows | Where-Object { [IO.Directory]::GetParent($_.Path).FullName.TrimEnd('\') -eq $branch.TrimEnd('\') } | Select-Object -First $Top
        }
    )
    $rootFiles = @()
    try {
        $rootFiles = @(Get-ChildItem -LiteralPath $root -Force -File -ErrorAction Stop |
            Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0 } |
            Sort-Object Length -Descending | Select-Object -First 20 |
            ForEach-Object { [pscustomobject]@{Path=$_.FullName;Bytes=[long]$_.Length;GB=[math]::Round($_.Length/1GB,3)} })
    } catch { $errorCount++; if ($errors.Count -lt 30) { $errors.Add($_.ToString()) } }
    $shadow = @()
    $shadowStatus = 'Collected'
    $shadowError = $null
    try {
        $volume = Get-CimInstance Win32_Volume -Filter "DriveLetter='$DeviceId'" -OperationTimeoutSec 15 -ErrorAction Stop
        if ($null -eq $volume) { throw 'Volume identity unavailable for shadow-storage correlation.' }
        $shadow = @(Get-CimInstance Win32_ShadowStorage -OperationTimeoutSec 15 -ErrorAction Stop |
            Where-Object { $_.Volume.DeviceID -eq $volume.DeviceID -or $_.DiffVolume.DeviceID -eq $volume.DeviceID } |
            ForEach-Object { [pscustomobject]@{SourceVolume=[string]$_.Volume.DeviceID;StorageVolume=[string]$_.DiffVolume.DeviceID;UsedBytes=$_.UsedSpace;AllocatedBytes=$_.AllocatedSpace;MaximumBytes=$_.MaxSpace} })
    } catch { $shadowStatus = 'Unavailable'; $shadowError = $_.Exception.Message }
    $timer.Stop()
    $status = if ($truncated) { 'Truncated' } elseif ($errorCount -gt 0 -or $skipCount -gt 0 -or $shadowStatus -eq 'Unavailable') { 'Partial' } else { 'Completed' }
    return [pscustomobject]@{
        SchemaVersion=1; ComputerName=$env:COMPUTERNAME; RunId=$script:RunId; SourceScript=$script:ScriptName
        Drive=$DeviceId; SizeBytes=$VolumeSizeBytes; FreeBytes=$VolumeFreeBytes
        UsedPercent=$(if ($VolumeSizeBytes -gt 0) { 100.0 * ($VolumeSizeBytes - $VolumeFreeBytes) / $VolumeSizeBytes } else { $null })
        WarningThresholdPercent=$WarningThresholdPercent
        ThresholdExceeded=[bool]($VolumeSizeBytes -gt 0 -and (100.0 * ($VolumeSizeBytes - $VolumeFreeBytes) / $VolumeSizeBytes) -gt $WarningThresholdPercent)
        CollectedUtc=$started.ToString('o'); CompletedUtc=[datetime]::UtcNow.ToString('o')
        Status=$status; TimeoutSeconds=$TimeoutSeconds; DurationSeconds=[math]::Round($timer.Elapsed.TotalSeconds,2)
        Truncated=$truncated; FilesScanned=$fileCount; DirectoriesScanned=$sizes.Count; DirectoriesPending=$pending.Count
        ScannedLogicalBytes=$(if ($sizes.ContainsKey($root)) { $sizes[$root] } else { 0 })
        EnumerationErrorCount=$errorCount; EnumerationErrorSamples=[string[]]$errors.ToArray()
        SkippedReparsePointCount=$skipCount; SkippedReparsePointSamples=[string[]]$skips.ToArray()
        TopLevelDirectories=[object[]]$topLevel; LargestDirectories=[object[]]@($rows | Select-Object -First $Top)
        DirectoryBreakdown=[object[]]$breakdown
        LargestFiles=[object[]]@($files | Sort-Object Bytes -Descending | Select-Object -First 30)
        RootFiles=[object[]]$rootFiles; ShadowStorageStatus=$shadowStatus; ShadowStorageError=$shadowError; ShadowStorage=[object[]]$shadow
        MeasurementNotes='Logical file lengths, not allocated bytes. Hard links may be counted multiple times; compressed/sparse files differ. Protected files, skipped reparse points and NTFS metadata may leave usage unaccounted for. Nested directory rows overlap. Timeout is cooperative between entries; individual filesystem operations may take longer.'
    }
}

function Save-DiskUsageDiagnostic {
    param([Parameter(Mandatory)]$Diagnostic)
    $safeDrive = $Diagnostic.Drive.Replace(':','')
    $prefix = [IO.Path]::GetFileNameWithoutExtension($script:ScriptName)
    $target = Join-Path $LogDirectory ("{0}.DiskUsage.{1}.latest.json" -f $prefix,$safeDrive)
    $temporary = $target + '.' + $script:RunId + '.tmp'
    try {
        $json = $Diagnostic | ConvertTo-Json -Depth 8
        [IO.File]::WriteAllText($temporary,$json,(New-Object Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $temporary -Destination $target -Force -ErrorAction Stop
        return $target
    } finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue } }
}

function Invoke-DiskUsageInventory {
    [CmdletBinding()]
    param([ValidateRange(1,100)][int]$TopDirectories = 10)
    foreach ($drive in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction Stop)) {
        if ([double]$drive.Size -le 0) { continue }
        $usedPercent = 100.0 * ([double]$drive.Size - [double]$drive.FreeSpace) / [double]$drive.Size
        $exceeded = $usedPercent -gt $DiskWarningPercent
        # Preserve routine system-drive inventory; diagnose other fixed drives when over threshold.
        if ($drive.DeviceID -ne $env:SystemDrive -and -not $exceeded) { continue }
        $data = [ordered]@{
            Drive=[string]$drive.DeviceID; SizeBytes=[long]$drive.Size; FreeBytes=[long]$drive.FreeSpace
            UsedPercent=[math]::Round($usedPercent,4); WarningThresholdPercent=$DiskWarningPercent
            ThresholdExceeded=[bool]$exceeded; Phase='BeforeCleanup'; Diagnostic=$null; DiagnosticPath=$null; DiagnosticError=$null
        }
        try {
            $data.Diagnostic = Get-DiskUsageDiagnostic -DeviceId $drive.DeviceID -TimeoutSeconds $DiskDiagnosticTimeoutSeconds -Top $TopDirectories -VolumeSizeBytes $drive.Size -VolumeFreeBytes $drive.FreeSpace -WarningThresholdPercent $DiskWarningPercent
            $data.DiagnosticPath = Save-DiskUsageDiagnostic -Diagnostic $data.Diagnostic
            foreach ($row in $data.Diagnostic.TopLevelDirectories) {
                Write-Log ("DISK_USAGE_DIRECTORY|Drive={0}|GB={1}|Path={2}" -f $drive.DeviceID,$row.GB,$row.Path) 'INFO'
            }
        } catch { $data.DiagnosticError = $_.Exception.Message }
        $status = if ($exceeded -or $data.DiagnosticError) { 'Warning' } else { 'Info' }
        Add-DetailedResult -Step ('DiskUsageInventory:' + $drive.DeviceID) -Status $status -Message 'Pre-cleanup disk usage evidence captured; inspect diagnostic status for limitations.' -Data $data
        Write-Log ("DISK_USAGE_DIAGNOSTIC|Drive={0}|UsedPercent={1}|ThresholdPercent={2}|ThresholdExceeded={3}|Report={4}|Error={5}" -f $drive.DeviceID,$data.UsedPercent,$DiskWarningPercent,$exceeded,$data.DiagnosticPath,$data.DiagnosticError) $(if ($exceeded -or $data.DiagnosticError) { 'WARN' } else { 'INFO' })
    }
}

function Remove-ExpiredDeepFreezeLogs {
    [CmdletBinding()]
    param(
        [string]$Path = 'C:\Logs\DeepFreeze',
        [ValidateRange(1,3650)]
        [int]$RetentionDays = 14
    )

    $result = [ordered]@{
        Path            = $Path
        RetentionDays   = $RetentionDays
        FilesExamined   = 0
        FilesDeleted    = 0
        FilesFailed     = 0
        SpaceFreedBytes = [int64]0
        Cutoff          = (Get-Date).AddDays(-$RetentionDays)
        Message         = ''
    }

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        $result.Message = 'Deep Freeze log directory does not exist; nothing to clean.'
        Write-Log $result.Message 'INFO'
        Add-DetailedResult -Step 'DeepFreezeLogRetention' -Status 'Info' -Message $result.Message -Data @{
            Path          = $Path
            RetentionDays = $RetentionDays
            FilesDeleted  = 0
            SpaceFreedMB  = 0
        }
        return [pscustomobject]$result
    }

    $expiredFiles = @(
        Get-ChildItem `
            -LiteralPath $Path `
            -File `
            -Filter '*.json' `
            -ErrorAction SilentlyContinue |
        Where-Object {
            $_.LastWriteTime -lt $result.Cutoff
        }
    )

    $result.FilesExamined = $expiredFiles.Count

    if ($expiredFiles.Count -eq 0) {
        $result.Message = "No Deep Freeze JSON event files older than $RetentionDays days were found."
        Write-Log $result.Message 'INFO'
        Add-DetailedResult -Step 'DeepFreezeLogRetention' -Status 'Success' -Message $result.Message -Data @{
            Path          = $Path
            RetentionDays = $RetentionDays
            FilesDeleted  = 0
            SpaceFreedMB  = 0
        }
        return [pscustomobject]$result
    }

    Write-Log ("Deep Freeze retention cleanup found {0} JSON event file(s) older than {1} days in {2}." -f `
        $expiredFiles.Count, $RetentionDays, $Path) 'INFO'

    foreach ($file in $expiredFiles) {
        try {
            $length = [int64]$file.Length
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop

            $result.FilesDeleted++
            $result.SpaceFreedBytes += $length
        }
        catch {
            $result.FilesFailed++
            Write-Log ("Unable to delete expired Deep Freeze event file '{0}': {1}" -f `
                $file.FullName, $_.Exception.Message) 'WARN'
        }
    }

    $spaceFreedMB = [math]::Round(([double]$result.SpaceFreedBytes / 1MB), 3)

    $result.Message = (
        "Deep Freeze log retention completed. Deleted={0}; Failed={1}; RetentionDays={2}; SpaceFreedMB={3}." -f
        $result.FilesDeleted,
        $result.FilesFailed,
        $RetentionDays,
        $spaceFreedMB
    )

    Write-Log $result.Message $(if ($result.FilesFailed -gt 0) { 'WARN' } else { 'OK' })

    Add-DetailedResult `
        -Step 'DeepFreezeLogRetention' `
        -Status $(if ($result.FilesFailed -gt 0) { 'Warning' } else { 'Success' }) `
        -Message $result.Message `
        -Data @{
            Path            = $Path
            RetentionDays   = $RetentionDays
            Cutoff          = $result.Cutoff.ToString('o')
            FilesExamined   = $result.FilesExamined
            FilesDeleted    = $result.FilesDeleted
            FilesFailed     = $result.FilesFailed
            SpaceFreedBytes = $result.SpaceFreedBytes
            SpaceFreedMB    = $spaceFreedMB
        }

    return [pscustomobject]$result
}

function Get-Capacity4173 {
    $d=Get-DiskSpaceInfo -Path 'C:'
    if (!$d -or $null -eq $d.FreeSpace -or $d.TotalSize -le 0 -or $d.FreeSpace -lt 0 -or $d.FreeSpace -gt $d.TotalSize) { throw 'Capacity unavailable' }
    [pscustomobject]@{FreeGB=[math]::Round($d.FreeSpace/1GB,3);Used=[math]::Round(100*(1-$d.FreeSpace/$d.TotalSize),2);Low=($d.FreeSpace -lt 25GB -or $d.FreeSpace -le 0.15*$d.TotalSize)}
}
function Invoke-Capacity4173 {
    $r=$script:Capacity4173
    $r.Status='Deferred'
    try {
        $r.Reason='Requires Sunday launcher, automatic maintenance and C:'
        if (!$AutoRepairOnDetection -or $Force -or $env:SystemDrive -ne 'C:' -or !$env:COMPTON_MAINTENANCE_CORRELATION_ID -or (Get-Date).DayOfWeek -ne 'Sunday') {return}
        $r.Reason='Capacity unavailable'
        $before=Get-Capacity4173
        $r.BeforeGB=$before.FreeGB
        $r.Used=$before.Used
        if (!$before.Low) {$r.Status='Not needed';$r.Reason='At least 25 GB free and under 85% used';return}
        $r.Reason='Pending restart or restart status unavailable'
        if ($false -ne (Get-PendingRebootState).AnyPendingReboot) {return}
        $r.Reason='Volume needs review or status unavailable'
        $v=Get-CCFilesystem410
        if ($v.State -ne 'Clear' -or $false -ne $v.Dirty) {return}
        $r.Reason='Protection status unconfirmed or frozen'
        $r.Freeze=(Get-SystemRepairDeepFreezeState).State
        if ($r.Freeze -notin @('Thawed','NotInstalled')) {return}
        $r.Reason='Sunday maintenance window unavailable or closed'
        $policy4173=Get-MaintenancePolicy -Path 'C:\Scripts\Maintenance.Policy.json' -ErrorAction Stop
        $win=Test-MaintenanceWindow -ScriptName '08_System_Repair.ps1' -Policy $policy4173
        if ($true -ne $win.Allowed -or (Get-Date).DayOfWeek -ne 'Sunday') {return}
        $r.Status='Unverified'
        $r.Reason='Cleanup result unavailable'
        $result=Invoke-WindowsCleanup -TimeoutSec 300
        if (!$result.Success -or $null -eq $result.ExitCode -or $result.ExitCode -ne 0) {
            $r.Status='Check log'
            $r.Reason='Disk Cleanup failed, timed out or returned no verified exit code'
            Warn-Step -Name 'TempCleanup' -Reason $r.Reason
            return
        }
        $r.Reason='Post-cleanup reading unavailable'
        $after=Get-Capacity4173
        $r.AfterGB=$after.FreeGB
        $r.AfterUsed=$after.Used
        if ($after.Low) {$r.Status='Still low';$r.Reason='Review the largest directories in Script 08'}
        else {$r.Status='Within target';$r.Reason='Immediate follow-up reading met both targets'}
    } catch { Warn-Step -Name 'TempCleanup' -Reason ("Capacity check stopped. " + $r.Reason + ". " + $_.Exception.Message) }
    finally {Write-Log ('CAPACITY4173|'+($r | ConvertTo-Json -Compress)) 'INFO'}
}

function Invoke-TempCleanup {
    [int64]$totalSpaceFreed = 0
    $cleanupResults = New-Object System.Collections.Generic.List[object]
    $initialSpace = Get-DiskSpaceInfo -Path $env:SystemDrive

    Write-Log 'Cleaning temporary files and caches...' 'INFO'

    $deepFreezeCleanup = Remove-ExpiredDeepFreezeLogs -Path 'C:\Logs\DeepFreeze' -RetentionDays 14
    if ($deepFreezeCleanup -and $deepFreezeCleanup.SpaceFreedBytes -gt 0) {
        $totalSpaceFreed += [int64]$deepFreezeCleanup.SpaceFreedBytes
    }

    $cleanupResults.Add([PSCustomObject]@{
        Path        = 'C:\Logs\DeepFreeze'
        Description = 'Deep Freeze JSON Event Logs Older Than 14 Days'
        ItemCount   = if ($deepFreezeCleanup) { [int]$deepFreezeCleanup.FilesDeleted } else { 0 }
        SpaceFreed  = if ($deepFreezeCleanup) { [int64]$deepFreezeCleanup.SpaceFreedBytes } else { [int64]0 }
        Status      = if ($deepFreezeCleanup -and $deepFreezeCleanup.FilesFailed -gt 0) { 'Warning' } else { 'Success' }
        Message     = if ($deepFreezeCleanup) { $deepFreezeCleanup.Message } else { 'Deep Freeze retention cleanup returned no result.' }
    }) | Out-Null

    Invoke-Capacity4173
    $cleanupResults.Add([PSCustomObject]@{Path='cleanmgr.exe';Description='Windows Disk Cleanup';ItemCount=0;SpaceFreed=0;Status=$script:Capacity4173.Status;Message=$script:Capacity4173.Reason}) | Out-Null

    $cleanupTargets = New-Object System.Collections.Generic.List[object]

    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\Lab Update Scripts'; Description = 'Lab Update Scripts'; ContentsOnly = $false })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\ProgramData\Win11UpgradeStage'; Description = 'Windows 11 Upgrade Staging'; ContentsOnly = $false })
    # Remove HP SoftPaq/HPIA extraction staging after maintenance.
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\SWSetup'; Description = 'HP Software Setup'; ContentsOnly = $false })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\HP_Bios_Config'; Description = 'HP BIOS Config Staging'; ContentsOnly = $false })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\Temp'; Description = 'System Temp Contents'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\Windows\Temp'; Description = 'Windows Temp'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = $env:TEMP; Description = 'User Temp'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\Temp"; Description = 'Local Temp'; ContentsOnly = $true })
    # The explicit Windows Update reset owns the live update cache.
    # Retain CBS evidence for the SFC workflow and subsequent diagnosis.
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\Windows\Prefetch'; Description = 'Windows Prefetch'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\INetCache"; Description = 'Internet Cache'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\WebCache"; Description = 'Web Cache'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = 'C:\ProgramData\Microsoft\Windows\WER\ReportQueue'; Description = 'Error Report Queue'; ContentsOnly = $true })
    [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\CrashDumps"; Description = 'Crash Dumps'; ContentsOnly = $true })

    if ($AggressiveCleanup) {
        [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\D3DSCache"; Description = 'Direct3D Shader Cache'; ContentsOnly = $true })
        [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\NVIDIA\DXCache"; Description = 'NVIDIA DX Cache'; ContentsOnly = $true })
        [void]$cleanupTargets.Add([PSCustomObject]@{ Path = "$env:LOCALAPPDATA\NVIDIA\GLCache"; Description = 'NVIDIA GL Cache'; ContentsOnly = $true })
    }

    foreach ($target in ($cleanupTargets | Sort-Object -Property Path -Unique)) {
        if ($null -eq $target -or [string]::IsNullOrWhiteSpace($target.Path)) {
            Write-Log 'Skipping cleanup target because the path is blank.' 'WARN'
            continue
        }

        Write-Log "Cleaning $($target.Description) at $($target.Path)" 'INFO'
        $result = Remove-FolderContents -Path $target.Path -Description $target.Description -ContentsOnly:([bool]$target.ContentsOnly)

        if ($result.Success) {
            if ($result.SpaceFreed -gt 0) {
                $totalSpaceFreed += [int64]$result.SpaceFreed
                $sizeText = if ($result.SpaceFreed -ge 1GB) {
                    '{0} GB' -f [math]::Round($result.SpaceFreed / 1GB, 2)
                }
                else {
                    '{0} MB' -f [math]::Round($result.SpaceFreed / 1MB, 1)
                }
                Write-Log "Cleaned $($target.Description): $sizeText freed across $($result.ItemCount) item(s)." 'OK'
            }
            else {
                Write-Log "$($target.Description): $($result.Message)" 'INFO'
            }

            $cleanupResults.Add([PSCustomObject]@{
                Path        = $target.Path
                Description = $target.Description
                ItemCount   = $result.ItemCount
                SpaceFreed  = [int64]$result.SpaceFreed
                Status      = 'Success'
                Message     = $result.Message
            }) | Out-Null
        }
        else {
            $isIntentionalSafetySkip = [string]$result.Message -match '(?i)reparse point|blocked for security'
            if ($isIntentionalSafetySkip) {
                Write-Log "$($target.Description) skipped by cleanup safety policy: $($result.Message)" 'INFO'
            }
            else {
                Warn-Step -Name 'TempCleanup' -Reason "$($target.Description) failed: $($result.Message)"
            }
            $cleanupResults.Add([PSCustomObject]@{
                Path        = $target.Path
                Description = $target.Description
                ItemCount   = 0
                SpaceFreed  = [int64]0
                Status      = if ($isIntentionalSafetySkip) { 'SkippedSafety' } else { 'Failed' }
                Message     = $result.Message
            }) | Out-Null
        }
    }

    Write-Log 'Cleaning SoftwareDistribution backup folders at C:\Windows and C:\ root backup variants' 'INFO'
    $sdBackupResult = Remove-SoftwareDistributionBakFolders
    if ($sdBackupResult.Success) {
        if ($sdBackupResult.SpaceFreed -gt 0) {
            $totalSpaceFreed += [int64]$sdBackupResult.SpaceFreed
            Write-Log "Cleaned SoftwareDistribution Backup Folders: $($sdBackupResult.SpaceFreedGB) GB ($($sdBackupResult.SpaceFreedMB) MB) freed across $($sdBackupResult.ItemCount) item(s)." 'OK'
        }
        else {
            Write-Log "SoftwareDistribution Backup Folders: $($sdBackupResult.Message)" 'INFO'
        }

        $cleanupResults.Add([PSCustomObject]@{
            Path        = 'C:\Windows and C:\ SoftwareDistribution backup variants'
            Description = 'SoftwareDistribution Backup Folders'
            ItemCount   = $sdBackupResult.ItemCount
            SpaceFreed  = [int64]$sdBackupResult.SpaceFreed
            Status      = 'Success'
            Message     = $sdBackupResult.Message
        }) | Out-Null
    }
    else {
        Warn-Step -Name 'TempCleanup' -Reason "SoftwareDistribution Backup Folders failed: $($sdBackupResult.Message)"
        $cleanupResults.Add([PSCustomObject]@{
            Path        = 'C:\Windows and C:\ SoftwareDistribution backup variants'
            Description = 'SoftwareDistribution Backup Folders'
            ItemCount   = $sdBackupResult.ItemCount
            SpaceFreed  = [int64]0
            Status      = 'Warning'
            Message     = $sdBackupResult.Message
        }) | Out-Null
    }

    $finalSpace = Get-DiskSpaceInfo -Path $env:SystemDrive
    $actualFreed = [int64]0
    if ($initialSpace -and $finalSpace) {
        $actualFreed = [int64]($finalSpace.FreeSpace - $initialSpace.FreeSpace)
    }

    Add-DetailedResult -Step 'TempCleanup' -Status 'Info' -Message 'Enhanced temporary file cleanup completed.' -Data @{
        EstimatedSpaceFreedMB = [math]::Round($totalSpaceFreed / 1MB, 2)
        ActualSpaceFreedMB    = [math]::Round($actualFreed / 1MB, 2)
        TargetsProcessed      = $cleanupResults.Count
        ResultsJson           = ($cleanupResults | ForEach-Object {
            [ordered]@{
                Path         = $_.Path
                Description  = $_.Description
                ItemCount    = $_.ItemCount
                SpaceFreedMB = [math]::Round(([double]$_.SpaceFreed) / 1MB, 2)
                Status       = $_.Status
                Message      = $_.Message
            }
        } | ConvertTo-Json -Compress)
    }
}

function Test-RepairVolumeScanIndicatesCorruption {
    [CmdletBinding()]
    param(
        [AllowNull()]$ScanResult
    )

    if ($null -eq $ScanResult) { return $null }
    $resultText = ($ScanResult | Out-String).Trim()
    if ($resultText -match '^(?:NoErrorsFound|No errors found|No problems found|No corruption detected)\.?$') { return $false }
    if ($resultText -match '^(?:SpotFixNeeded|FullRepairNeeded|Spot Fix Needed|Full Repair Needed|Corruption detected|Errors found|File system errors detected)\.?$') { return $true }
    # ScanNeeded requests diagnosis, not permission to repair.
    return $null
}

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
function Get-SystemRepairDeepFreezeState {
    $state=Get-CCFreeze41

    [pscustomobject]@{Installed=($state -ne 'NotInstalled');State=$state;DfcPath=$script:Dfc421;ExitCode=$script:Exit421;Reason=$script:FreezeNote}
}

function Invoke-PnrpKeyAccessRepair {
    # Bounded repair for the failure confirmed on DEMO-873. No key deletion,
    # startup-type change, reboot, service dependency restart or ACL reset.
    $data = [ordered]@{
        Outcome='NotChecked'; ServiceName='PNRPsvc'; ExitCodeBefore=$null
        ExitCodeAfter=$null; EventRecordId=$null; EventTime=$null
        DeepFreezeState='NotChecked'; MissingCreateFiles=$false
        MissingCreatorOwner=$false; BackupPath=$null; Rollback='NotNeeded'
    }
    $folder = Join-Path $env:ProgramData 'Microsoft\Crypto\RSA\MachineKeys'
    $originalSddl = $null
    $mutationAttempted = $false
    try {
        $service = Get-CimInstance Win32_Service -Filter "Name='PNRPsvc'" -ErrorAction Stop
        if ($null -eq $service) { $data.Outcome='NotInstalled'; return }
        $data.ExitCodeBefore = [string]$service.ExitCode
        if ($service.StartMode -eq 'Disabled') { $data.Outcome='SkippedDisabled'; return }
        if ($service.State -eq 'Running') { $data.Outcome='Healthy'; return }
        if ($service.State -ne 'Stopped' -or [string]$service.ExitCode -ne '2153972227') {
            $data.Outcome='SkippedDifferentFailure'; return
        }
        if ($service.StartName -notin @('NT AUTHORITY\LocalService','NT AUTHORITY\LOCAL SERVICE')) {
            $data.Outcome='SkippedDifferentAccount'; return
        }

        # Event XML avoids reliance on a localized rendered error message.
        $eventErrors = @()
        $events = @(Get-WinEvent -FilterHashtable @{
            LogName='System'; ProviderName='Service Control Manager'; Id=7023
            StartTime=(Get-Date).AddDays(-$DiagnosticDaysBack)
        } -ErrorAction SilentlyContinue -ErrorVariable eventErrors)
        foreach ($eventError in $eventErrors) {
            if ($eventError.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') {
                throw "Cannot validate recent PNRP events: $eventError"
            }
        }
        $matchingEvent = $events | Where-Object {
            [xml]$xml = $_.ToXml()
            $values = @($xml.Event.EventData.Data | ForEach-Object { $_.InnerText })
            $values -contains [string]$service.DisplayName -or
                $values -contains 'PNRPsvc' -or
                [string]$xml.Event.EventData.Binary -eq '50004E00520050007300760063000000'
        } | Select-Object -First 1
        if ($null -eq $matchingEvent) { $data.Outcome='SkippedNoRecentEvent'; return }
        $data.EventRecordId = [string]$matchingEvent.RecordId
        $data.EventTime = $matchingEvent.TimeCreated.ToUniversalTime().ToString('o')

        $acl = Get-Acl -LiteralPath $folder -ErrorAction Stop
        $rules = @($acl.GetAccessRules($true,$true,[System.Security.Principal.SecurityIdentifier]))
        # Do not override intentional deny rules or attempt to reconstruct custom ACLs.
        if (@($rules | Where-Object { $_.AccessControlType -eq 'Deny' }).Count -gt 0) {
            $data.Outcome='SkippedDenyRule'; return
        }
        $create = [System.Security.AccessControl.FileSystemRights]::CreateFiles
        $full = [System.Security.AccessControl.FileSystemRights]::FullControl
        $oi = [System.Security.AccessControl.InheritanceFlags]::ObjectInherit
        $io = [System.Security.AccessControl.PropagationFlags]::InheritOnly
        $np = [System.Security.AccessControl.PropagationFlags]::NoPropagateInherit
        $createRights = 0
        $creatorRights = 0
        foreach ($rule in $rules) {
            $sid = $rule.IdentityReference.Value
            if ($rule.AccessControlType -ne 'Allow') { continue }
            if ($sid -in @('S-1-5-19','S-1-1-0','S-1-5-11') -and
                ($rule.PropagationFlags -band $io) -eq 0) {
                $createRights = $createRights -bor [int]$rule.FileSystemRights
            }
            if ($sid -eq 'S-1-3-0' -and ($rule.InheritanceFlags -band $oi) -ne 0 -and
                ($rule.PropagationFlags -band $np) -eq 0) {
                $creatorRights = $creatorRights -bor [int]$rule.FileSystemRights
            }
        }
        $data.MissingCreateFiles = (($createRights -band [int]$create) -ne [int]$create)
        $data.MissingCreatorOwner = (($creatorRights -band [int]$full) -ne [int]$full)
        if (-not $data.MissingCreateFiles -and -not $data.MissingCreatorOwner) {
            $data.Outcome='SkippedPermissionsAlreadyPresent'; return
        }
        if (-not $AutoRepairOnDetection) { $data.Outcome='DetectedRepairDisabled'; return }
        $freeze = Get-SystemRepairDeepFreezeState
        $data.DeepFreezeState = [string]$freeze.State
        if ($freeze.State -notin @('NotInstalled','Thawed')) {
            $data.Outcome='DeferredDeepFreeze'; return
        }

        # Check again immediately before writing in case another action started/disabled it.
        $service = Get-CimInstance Win32_Service -Filter "Name='PNRPsvc'" -ErrorAction Stop
        if ($service.State -ne 'Stopped' -or $service.StartMode -eq 'Disabled' -or
            [string]$service.ExitCode -ne '2153972227') {
            $data.Outcome='SkippedServiceChanged'; return
        }
        $originalSddl = $acl.GetSecurityDescriptorSddlForm(
            [System.Security.AccessControl.AccessControlSections]::Access)
        # Keep ACL backups outside routine C:\Logs retention cleanup.
        $backupDirectory = Join-Path $env:ProgramData 'Compton\SystemRepair\PermissionBackups'
        New-Item -ItemType Directory -Path $backupDirectory -Force -ErrorAction Stop | Out-Null
        $data.BackupPath = Join-Path $backupDirectory ("MachineKeys-PNRP-{0}.json" -f $script:RunId)
        [ordered]@{
            ComputerName=$env:COMPUTERNAME; TimestampUtc=[datetime]::UtcNow.ToString('o')
            Path=$folder; DaclSddl=$originalSddl; RunId=$script:RunId
        } | ConvertTo-Json | Set-Content -LiteralPath $data.BackupPath -Encoding UTF8 -ErrorAction Stop
        if ($data.MissingCreateFiles) {
            $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                [System.Security.Principal.SecurityIdentifier]::new('S-1-5-19'),$create,
                [System.Security.AccessControl.InheritanceFlags]::None,
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }
        if ($data.MissingCreatorOwner) {
            # Files only. Existing files with unprotected DACLs may also inherit
            # owner access; protected file DACLs are never reset by this repair.
            $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                [System.Security.Principal.SecurityIdentifier]::new('S-1-3-0'),$full,$oi,$io,
                [System.Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($rule)
        }
        Add-RepairAttempt 'PNRP MachineKeys key-access permissions repair'
        $mutationAttempted = $true
        Set-Acl -LiteralPath $folder -AclObject $acl -ErrorAction Stop
        # One bounded start request; WaitForStatus verifies the resulting state.
        $controller = Get-Service -Name PNRPsvc -ErrorAction Stop
        try {
            $controller.Start()
            $controller.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running,
                [timespan]::FromSeconds(30))
        }
        finally { $controller.Dispose() }
        $after = Get-CimInstance Win32_Service -Filter "Name='PNRPsvc'" -ErrorAction Stop
        $data.ExitCodeAfter = [string]$after.ExitCode
        if ($after.State -ne 'Running' -or [string]$after.ExitCode -ne '0') {
            throw "PNRP verification failed: State=$($after.State); ExitCode=$($after.ExitCode)"
        }
        $data.Outcome='Repaired'
    }
    catch {
        $data.Outcome='Failed'
        $data['Error'] = $_.Exception.Message
        if ($mutationAttempted -and $originalSddl) {
            try {
                $restore = Get-Acl -LiteralPath $folder -ErrorAction Stop
                $restore.SetSecurityDescriptorSddlForm($originalSddl,
                    [System.Security.AccessControl.AccessControlSections]::Access)
                Set-Acl -LiteralPath $folder -AclObject $restore -ErrorAction Stop
                $data.Rollback='FolderDaclRestored'
                # Rollback does not delete generated keys or reset protected child ACLs.
            }
            catch { $data.Rollback='Failed'; $data['RollbackError']=$_.Exception.Message }
        }
        Fail-Step -Name 'PnrpKeyAccessRepair' -Reason $data.Error
    }
    finally {
        $unresolved = $data.Outcome -notin @('Healthy','NotInstalled','SkippedDisabled','Repaired','SkippedDifferentFailure')
        $level = if ($data.Outcome -eq 'Failed') { 'ERROR' } elseif ($unresolved) { 'WARN' } else { 'INFO' }
        if ($unresolved -and $data.Outcome -ne 'Failed') {
            Warn-Step -Name 'PnrpKeyAccessRepair' -Reason $data.Outcome
        }
        Write-Log ("PNRP_KEY_ACCESS|" + ($data | ConvertTo-Json -Compress)) $level
        Add-DetailedResult -Step 'PnrpKeyAccessRepair:Outcome' -Status $data.Outcome `
            -Message "PNRP key-access check: $($data.Outcome)" -Data $data
    }
}


# Installer health. No package execution, hash pass, or per-file telemetry here.
function Get-CCCacheTier([long]$Bytes) {
    if ($Bytes -ge 50GB) { return 'Severe' }
    if ($Bytes -ge 20GB) { return 'Critical' }
    if ($Bytes -ge 10GB) { return 'Warning' }
    return 'Normal'
}
function Get-CCInstallerHealth {
    $r=[ordered]@{ObservedUtc=[datetime]::UtcNow.ToString('o');Bytes=0L;GiB=0.0;MspBytes=0L;MspCount=0;MsiCount=0
        Scan='Complete';Tier='Unknown';Events='Complete';Days=30;AdobeFailures=0;SourceErrors=0;AdobeSourceErrors=0
        CoreCabErrors=0;AdobeX64='Unknown';PatchCleanFlag='Unknown';Review=$false}
    $watch=[Diagnostics.Stopwatch]::StartNew()
    try {
        $root=[IO.DirectoryInfo]::new((Join-Path $env:SystemRoot 'Installer'))
        if (!$root.Exists -or ($root.Parent.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'Missing or redirected root'}
        $todo=[Collections.Generic.Stack[IO.DirectoryInfo]]::new()
        $todo.Push($root)
        $n=0
        while ($todo.Count) {
            if ($watch.Elapsed.TotalSeconds -gt 6) {throw 'Scan limit'}
            $d=$todo.Pop()
            try {
                $d.Refresh()
                if (!$d.Exists -or ($d.Attributes -band [IO.FileAttributes]::ReparsePoint)) { $r.Scan='Partial';continue }
                foreach ($f in $d.EnumerateFileSystemInfos()) {
                    $n++
                    if ($n -gt 60000 -or $watch.Elapsed.TotalSeconds -gt 6) { $todo.Clear(); $r.Scan='Partial'; break }
                    if ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) { $r.Scan='Partial';continue }
                    if ($f.Attributes -band [IO.FileAttributes]::Directory) { $todo.Push($f);continue }
                    $r.Bytes+=$f.Length
                    if ($f.Extension -eq '.msp') { $r.MspBytes+=$f.Length; $r.MspCount++ }
                    if ($f.Extension -eq '.msi') { $r.MsiCount++ }
                }
            } catch { $r.Scan='Partial' }
        }
    } catch { $r.Scan='Partial' }
    $r.GiB=[math]::Round($r.Bytes/1GB,3)
    $r.Tier=Get-CCCacheTier $r.Bytes
    if ($r.Scan -ne 'Complete' -and $r.Tier -eq 'Normal') { $r.Tier='Unknown' }
    try {
        $q=@{LogName='Application';ProviderName='MsiInstaller';Id=1036,11311;StartTime=(Get-Date).AddDays(-30)}
        $evs=@(Get-WinEvent -FilterHashtable $q -MaxEvents 600 -ErrorAction Stop)
        if ($evs.Count -eq 600) { $r.Events='Capped' }
        foreach ($e in $evs) {
            $v=$e.Properties
            if ($e.Id -eq 11311) {
                $r.SourceErrors++
                $s=($v | ForEach-Object { [string]$_.Value }) -join ' '
                if ($s -match '\bAdobe (Acrobat|Reader)\b') {
                    $r.AdobeSourceErrors++
                    if ($s -match '\bCore\.cab\b') { $r.CoreCabErrors++ }
                }
            } elseif ($v.Count -lt 5) { $r.Events='Partial' }
            elseif ([string]$v[0].Value -match '^Adobe (Acrobat|Reader)\b') {
                $status=0
                if (![int]::TryParse([string]$v[4].Value,[ref]$status)) { $r.Events='Partial' }
                elseif ($status -notin 0,1641,3010) { $r.AdobeFailures++ }
            }
        }
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { $r.Events='Unavailable' }
    }
    try {
        if (![Environment]::Is64BitProcess) { throw 'Native x64 required' }
        $uninstall='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
        $found=@(Get-ChildItem -LiteralPath $uninstall -ErrorAction Stop | Where-Object {
            $_.PSChildName -match '^\{AC76BA86-[0-9A-F]{4}-(FFFF|FF00)-7760-BC15014EA700\}$' -and
            [string]$_.GetValue('DisplayName','') -match '^Adobe (Acrobat|Reader)\b'
        })
        $r.AdobeX64=if ($found.Count) {'Installed'} else {'NoMatch'}
        $path='HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown'
        if (Test-Path -LiteralPath $path -ErrorAction Stop) {
            $key=Get-Item -LiteralPath $path -ErrorAction Stop
            $r.PatchCleanFlag=if ($key.GetValueNames() -notcontains 'PatchCleanFlag') {'Absent'}
                elseif ($key.GetValueKind('PatchCleanFlag') -eq 'DWord' -and $key.GetValue('PatchCleanFlag') -eq 1) {'Enabled'}
                else {'ExplicitOther'}
        } else { $r.PatchCleanFlag='Absent' }
    } catch { $r.PatchCleanFlag='Unknown' }
    $r.Review=($r.Tier -ne 'Normal' -or $r.SourceErrors -gt 0 -or $r.AdobeFailures -ge 3 -or $r.Events -ne 'Complete' -or $r.Scan -ne 'Complete')
    [pscustomobject]$r
}

function Test-CCInstallerWindow {
    try {
        if (!$AutoRepairOnDetection -or $Force -or !$env:COMPTON_MAINTENANCE_CORRELATION_ID) {return $false}
        $now=Get-Date
        if ($now.DayOfWeek -ne 'Sunday' -or ($SundayRepairDate -and $SundayRepairDate -ne $now.ToString('yyyy-MM-dd'))) {return $false}
        $policy=Get-MaintenancePolicy -Path 'C:\Scripts\Maintenance.Policy.json' -ErrorAction Stop
        $rule=@($policy.Scripts | Where-Object Name -eq '08_System_Repair.ps1')
        if ($rule.Count -ne 1 -or $rule[0].Window.Enforce -isnot [bool] -or !$rule[0].Window.Enforce -or 'Sunday' -notin $rule[0].Window.Days) {return $false}
        $check=Test-MaintenanceWindow -ScriptName '08_System_Repair.ps1' -Policy $policy -ErrorAction Stop
        return ($check.Allowed -is [bool] -and $check.Allowed)
    } catch {return $false}
}
function Set-CCAdobePatchCleanup {
    # The vendor performs cleanup on a subsequent update. Never unlink installer files.
    $sub='SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown'
    $base=[Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,[Microsoft.Win32.RegistryView]::Registry64)
    $key=$null
    try {
        $key=$base.CreateSubKey($sub)
        if ($key.GetValueNames() -contains 'PatchCleanFlag') { return 'ExistingPolicyPreserved' }
        $key.SetValue('PatchCleanFlag',1,[Microsoft.Win32.RegistryValueKind]::DWord)
        if ($key.GetValueKind('PatchCleanFlag') -ne 'DWord' -or $key.GetValue('PatchCleanFlag') -ne 1) { throw 'Adobe policy read-back failed.' }
        return 'EnabledAwaitingAdobeUpdate'
    } finally { if ($key) {$key.Dispose()};$base.Dispose() }
}
function Get-CCAdobeCleanupDecision($Report) {
    if ($Report.AdobeX64 -ne 'Installed') { return 'NoSupportedRegistration' }
    if ($Report.AdobeFailures -lt 3 -and !$Report.AdobeSourceErrors -and $Report.MspBytes -lt 10GB) {return 'NoTrigger'}
    if ($Report.PatchCleanFlag -eq 'Enabled') {return 'AlreadyEnabled'}
    if ($Report.PatchCleanFlag -ne 'Absent') {return 'ExistingOrUnknownPolicy'}
    if (!(Test-CCInstallerWindow)) {return 'OutsideScheduledWindow'}
    if (!(Test-IsAdministrator) -or ![Environment]::Is64BitProcess) {return 'WrongContext'}
    $pending=Get-PendingRebootState
    if ($pending.AssessmentComplete -ne $true -or $pending.AnyPendingReboot -ne $false) {return 'RebootOrUnknown'}
    if (@(Get-Process -ErrorAction Stop | Where-Object { $_.ProcessName -in 'msiexec','Acrobat','AcroRd32','AdobeARM','RemoteUpdateManager','CPInstCU' }).Count) {return 'Busy'}
    if ((Get-SystemRepairDeepFreezeState).State -notin 'Thawed','NotInstalled') {return 'ProtectedOrUnknown'}
    if (!(Test-CCInstallerWindow)) {return 'OutsideScheduledWindow'}
    return Set-CCAdobePatchCleanup
}
function Invoke-CCInstallerMaintenance {
    $script:InstallerPolicyResult='CheckFailed'
    $script:InstallerCacheObservation=Get-CCInstallerHealth
    $r=$script:InstallerCacheObservation
    $script:InstallerPolicyResult=Get-CCAdobeCleanupDecision $r
    $line="INSTALLER_CACHE|Tier=$($r.Tier)|GiB=$($r.GiB)|MSPs=$($r.MspCount)|AdobeFailures=$($r.AdobeFailures)|Source1311=$($r.SourceErrors)|CoreCab=$($r.CoreCabErrors)|Policy=$script:InstallerPolicyResult"
    Write-Log $line 'INFO'
    if ($r.Review) {
        Warn-Step -Name 'InstallerCache' -Reason "$line. Verify the installation source for 1311 and compare the next inventory after Adobe servicing. No direct cache removal."
    }
}

function Test-SundayDiskWindow {
    # Check the calendar and the current policy in the child, including verification.
    # A queue ticket issued earlier does not extend the authorized window.
    try {
        if ($Force -or !$AutoRepairOnDetection -or !$AllowDiskRepair -or !$ConfirmThawedMaintenanceWindow -or
            $AllowOfflineDiskRepair -or $AutoRebootIfNeeded) { return $false }
        $livePolicy = Get-MaintenancePolicy -Path 'C:\Scripts\Maintenance.Policy.json' -ErrorAction Stop
        $rule = @($livePolicy.Scripts | Where-Object { $_.Name -eq '08_System_Repair.ps1' })
        if ($rule.Count -ne 1 -or $rule[0].Window.Enforce -isnot [bool] -or !$rule[0].Window.Enforce -or 'Sunday' -notin $rule[0].Window.Days) { return $false }
        $window = Test-MaintenanceWindow -ScriptName '08_System_Repair.ps1' -Policy $livePolicy -ErrorAction Stop
        $now = Get-Date
        return ($window.Allowed -is [bool] -and $window.Allowed -and $now.DayOfWeek -eq 'Sunday' -and
            $now.ToString('yyyy-MM-dd') -eq $SundayRepairDate -and $now.TimeOfDay -ge [timespan]'06:15:00' -and
            $now.TimeOfDay -lt [timespan]'20:45:00')
    } catch { return $false }
}

function Test-SystemRepairDiskOperationAllowed {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateSet('Scan','SpotFix','OfflineScanAndFix')][string]$Operation)
    # Never cache state: check immediately before every scan or repair.
    try { $state = Get-SystemRepairDeepFreezeState }
    catch { $state = [pscustomobject]@{State='Unknown';Reason='Deep Freeze state detection failed.'} }
    if ($null -eq $state -or [string]::IsNullOrWhiteSpace([string]$state.State)) {
        $state = [pscustomobject]@{State='Unknown';Reason='Deep Freeze state detection returned no state.'}
    }
    $script:Summary.DeepFreezeDiskState = [string]$state.State
    $reason = $null
    if ($SundayRepairDate -and ($Operation -eq 'OfflineScanAndFix' -or !(Test-SundayDiskWindow))) {
        $reason = 'Sunday operation not authorized. Check the queue date, live Script 08 policy and maintenance window. Full offline repair is disabled.'
    }
    elseif ($Operation -ne 'Scan' -and -not $AllowDiskRepair) {
        $reason = 'AllowDiskRepair is disabled; AutoRepairOnDetection alone does not permit filesystem repair.'
    }
    elseif ($Operation -eq 'OfflineScanAndFix' -and -not $AllowOfflineDiskRepair) {
        $reason = 'AllowOfflineDiskRepair is disabled.'
    }
    elseif ($state.State -notin @('NotInstalled','Thawed')) {
        $reason = "Deep Freeze state is $($state.State); disk maintenance requires a verified Thawed state or reliable absence of Deep Freeze. $($state.Reason)"
    }
    elseif ($state.State -eq 'Thawed' -and -not $ConfirmThawedMaintenanceWindow) {
        $reason = 'ConfirmThawedMaintenanceWindow is required: keep the machine thawed through disk maintenance, repair reboots and post-reboot verification.'
    }
    if ($reason) {
        $script:Summary.DiskMaintenanceDeferred = $true
        $script:Policy412=$reason
        if ($Operation -eq 'Scan') { $script:Summary.DiskScanStatus = 'Deferred' }
        Write-Log "DISK_MAINTENANCE_DEFERRED|Operation=$Operation|DeepFreezeState=$($state.State)|Reason=$reason" 'WARN'
        Warn-Step -Name "DiskGuard-$Operation" -Reason $reason
        Add-DetailedResult -Step "DiskGuard-$Operation" -Status 'Skipped' -Message $reason -Data @{
            Operation=$Operation;DeepFreezeState=[string]$state.State
            AllowDiskRepair=[bool]$AllowDiskRepair
            AllowOfflineDiskRepair=[bool]$AllowOfflineDiskRepair
            ThawedWindowConfirmed=[bool]$ConfirmThawedMaintenanceWindow
        }
        return $false
    }
    Write-Log "DISK_MAINTENANCE_ALLOWED|Operation=$Operation|DeepFreezeState=$($state.State)|DiskRepairOptIn=$([bool]$AllowDiskRepair)|ThawedWindowConfirmed=$([bool]$ConfirmThawedMaintenanceWindow)" 'INFO'
    return $true
}

function Invoke-RepairVolumeScan {
    [CmdletBinding()]
    param(
        [string]$StepName = 'RepairVolumeScan',
        [switch]$UpdateSummary = $true
    )

    if (-not (Test-SystemRepairDiskOperationAllowed -Operation Scan)) { return $null }
    $script:Summary.DiskScanStatus = 'Started'
    $systemDrive = $env:SystemDrive.TrimEnd(':')
    Write-Log "Running Repair-Volume scan on $($env:SystemDrive)" 'INFO'
    $script:Summary.DiskCorruptionSuspected = $null
    try { $result = Repair-Volume -DriveLetter $systemDrive -Scan -ErrorAction Stop }
    catch { $script:Summary.DiskScanStatus = 'Failed'; throw }
    $resultText = ($result | Out-String).Trim()
    $corruptionDetected = Test-RepairVolumeScanIndicatesCorruption -ScanResult $result
    if ($null -eq $corruptionDetected) {
        $script:Summary.DiskScanStatus = 'Unknown'
        throw "Repair-Volume did not give a definitive result. Output=[$resultText]"
    }
    Write-Log "Repair-Volume scan result for $($env:SystemDrive): $resultText" 'INFO'
    if ($corruptionDetected) {
        if ($UpdateSummary) {
            $script:Summary.DiskCorruptionSuspected = $true
        }
        Warn-Step -Name $StepName -Reason 'A filesystem repair indication was reported by Repair-Volume.'
    }
    else {
        if ($UpdateSummary) {
            $script:Summary.DiskCorruptionSuspected = $false
        }
        Write-Log "Repair-Volume scan did not report actionable file system corruption on $($env:SystemDrive)." 'OK'
    }

    $script:Summary.DiskScanStatus = if ($corruptionDetected) { 'CorruptionDetected' } else { 'NoCorruptionReported' }
    Add-DetailedResult -Step $StepName -Status 'Info' -Message 'Repair-Volume scan completed.' -Data @{
        Output             = $resultText
        CorruptionDetected = $corruptionDetected
    }

    return [PSCustomObject]@{
        CorruptionDetected = $corruptionDetected
        Output             = $resultText
    }
}

function Invoke-RepairVolumeSpotFix {
    if (-not (Test-SystemRepairDiskOperationAllowed -Operation SpotFix)) { return $false }
    $systemDrive = $env:SystemDrive.TrimEnd(':')
    Write-Log "Attempting a brief-offline spot fix on $($env:SystemDrive) with Repair-Volume -SpotFix." 'WARN'

    try {
        $script:FsSpotAttempt410=$true
        $script:Summary.SpotFixAttempted=$true
        Repair-Volume -DriveLetter $systemDrive -SpotFix -ErrorAction Stop | Out-Null
        Add-RepairAttempt 'Repair-Volume -SpotFix'
        Add-DetailedResult -Step 'RepairVolumeSpotFix' -Status 'Info' -Message 'SpotFix returned. A fresh scan must verify the result.'
        Write-Log 'SpotFix returned. Starting verification.' 'INFO'
        return $true
    }
    catch {
        $script:Summary.RepairVolumeSpotFixSucceeded = $false
        Warn-Step -Name 'RepairVolumeSpotFix' -Reason "Repair-Volume -SpotFix could not complete: $($_.Exception.Message)"
        Add-DetailedResult -Step 'RepairVolumeSpotFix' -Status 'Warning' -Message 'Repair-Volume -SpotFix could not complete.' -Data @{
            Error = $_.Exception.Message
        }
        throw
    }
}

function Invoke-RepairVolumeOfflineFix {
    if (-not (Test-SystemRepairDiskOperationAllowed -Operation OfflineScanAndFix)) { return }
    $systemDrive = $env:SystemDrive.TrimEnd(':')
    Write-Log "Running offline disk repair on $($env:SystemDrive)" 'WARN'
    Repair-Volume -DriveLetter $systemDrive -OfflineScanAndFix -ErrorAction Stop | Out-Null
    $script:Summary.RebootRequired = $true
    Add-RepairAttempt 'Repair-Volume -OfflineScanAndFix'
    Add-DetailedResult -Step 'OfflineDiskRepair' -Status 'Info' -Message 'Offline disk repair was started.'
}

function Invoke-DismDetection {
    $script:Dism412 = 'Unknown'
    $script:Summary.DismCorruptionDetected = $null
    Write-Log 'Running DISM CheckHealth and ScanHealth.' 'INFO'
    $check = Invoke-DismCommand -Arguments @('/Online','/English','/Cleanup-Image','/CheckHealth')
    $scan = Invoke-DismCommand -Arguments @('/Online','/English','/Cleanup-Image','/ScanHealth')
    if ($null -eq $check.ExitCode -or $null -eq $scan.ExitCode -or $check.ExitCode -ne 0 -or $scan.ExitCode -ne 0) {
        throw "DISM assessment unavailable. CheckHealth=$($check.ExitCode), ScanHealth=$($scan.ExitCode)."
    }
    # A clean quick check cannot override a later full scan reporting corruption.
    $text = ([string]$scan.StdOut) -replace '\x00',''
    $clear = $text -match 'No component store corruption (?:was )?detected'
    $positive = ($text -replace 'No component store corruption (?:was )?detected','') -match 'component store is repairable(?!\s*:\s*No)|component store cannot be repaired|component store corruption (?:was )?detected'
    if ($clear -eq $positive) { throw 'DISM ScanHealth returned ambiguous or unrecognized output.' }
    $script:Summary.DismCorruptionDetected = $positive
    if ($positive) {
        $script:Dism412 = 'Detected'
        Warn-Step -Name 'DISMDetection' -Reason 'The full DISM scan detected component store corruption.'
    } else {
        $script:Dism412 = 'Clear'
        Write-Log 'DISM ScanHealth reported no corruption.' 'OK'
    }
}

function Invoke-OnlineRestore {
    # Both the DISM and SFC paths can request RestoreHealth. Run it once per pass.
    if ($script:RestoreVerified -or $script:OnlineRepairPending) { return }
    if ($script:Attempt412) { throw 'A previous DISM restore failed. No second attempt in this run.' }
    $script:Attempt412 = $true
    Add-RepairAttempt 'DISM RestoreHealth'
    $repair = Invoke-DismCommand -Arguments @('/Online','/Cleanup-Image','/RestoreHealth')
    if ($repair.ExitCode -eq 3010) {
        $script:Summary.RebootRequired = $true
        $script:OnlineRepairPending = $true
        Warn-Step -Name 'DISMRepair' -Reason 'DISM requires a reboot before further repairs and verification.'
        return
    }
    if ($null -eq $repair.ExitCode -or $repair.ExitCode -ne 0) { throw "DISM RestoreHealth exit $($repair.ExitCode)." }
    $script:RestoreVerified = $true
}

function Invoke-DismRepair {
    Invoke-OnlineRestore
    if ($script:OnlineRepairPending) { return }
    Add-RepairAttempt 'DISM StartComponentCleanup'
    $cleanup = Invoke-DismCommand -Arguments @('/Online','/Cleanup-Image','/StartComponentCleanup')
    if ($cleanup.ExitCode -eq 3010) {
        $script:Summary.RebootRequired = $true
        $script:OnlineRepairPending = $true
        Warn-Step -Name 'DISMRepair' -Reason 'DISM cleanup requires restart before further verification.'
        return
    }
    if ($null -eq $cleanup.ExitCode -or $cleanup.ExitCode -ne 0) { throw "DISM StartComponentCleanup exit $($cleanup.ExitCode)." }
}

function Get-SfcVerificationState {
    param($Result)
    $text = (($Result.StdOut,$Result.StdErr) -join ' ') -replace '\x00',''
    $text = $text -replace '\s+',' '
    if ($null -eq $Result.ExitCode -or $Result.ExitCode -notin @(0,1) -or
        $text -match 'could not perform|could not start|repair pending|cannot perform') { return 'Unknown' }
    $clear = $text -match 'did not find any integrity violations'
    $positive = $text -match 'found integrity violations|found corrupt files'
    if ($clear -eq $positive) { return 'Unknown' }
    if ($positive) { return 'Detected' }
    if ($Result.ExitCode -eq 0) { return 'Clear' }
    return 'Unknown'
}

function Invoke-SfcDetection {
    $script:SfcState = 'Unknown'
    $script:Summary.SfcIntegrityViolations = $null
    $result = Invoke-SfcCommand -Arguments '/verifyonly'
    $script:SfcState = Get-SfcVerificationState -Result $result
    if ($script:SfcState -eq 'Unknown') { throw "SFC verification inconclusive. Exit=$($result.ExitCode)." }
    $script:Summary.SfcIntegrityViolations = $script:SfcState -eq 'Detected'
    if ($script:Summary.SfcIntegrityViolations) {
        Warn-Step -Name 'SFCDetection' -Reason 'SFC reported integrity violations.'
    } else {
        Write-Log 'SFC reported no integrity violations.' 'OK'
    }
}

function Invoke-ComponentVerification {
    # Attempt both checks even if one fails. Never use stale pre-repair flags.
    $issues = @()
    $script:Dism412 = 'Unknown'
    $script:SfcState = 'Unknown'
    $script:Summary.DismCorruptionDetected = $null
    $script:Summary.SfcIntegrityViolations = $null
    try { Invoke-DismDetection } catch { $issues += $_.Exception.Message }
    $script:Post412 = $script:Dism412
    try { Invoke-SfcDetection } catch { $issues += $_.Exception.Message }
    if ($script:Summary.SfcRepairAttempted) {
        $script:Summary.SfcRepairSucceeded = ($script:SfcState -eq 'Clear')
        if ($script:Summary.SfcRepairSucceeded) { $script:Summary.CbsDriverCorruptionRemaining = $false }
    }
    if ($issues.Count -or $script:Dism412 -notin @('Clear','Detected') -or $script:SfcState -notin @('Clear','Detected')) {
        throw "Incomplete post-repair verification. $($issues -join ' | ')"
    }
}

function Export-CbsCorruptionDetails {
    param(
        [int]$TailLines = 20000
    )

    $script:Summary.CbsDriverCorruptionDetected = $false
    $script:Summary.CbsCorruptDriverFiles.Clear()
    $script:Summary.CbsCorruptFileCount = 0
    $cbsPath = Join-Path $env:SystemRoot 'Logs\CBS\CBS.log'
    $extractPath = Join-Path $LogDirectory ($script:BaseFileName + '-CBS-SFC-CorruptionExtract.txt')

    if (-not (Test-Path -LiteralPath $cbsPath)) {
        Write-Log "CBS_CORRUPTION_EXTRACT|Status=MissingCBSLog|Path=$cbsPath" 'WARN'
        Add-DetailedResult -Step 'CBSCorruptionExtract' -Status 'Warning' -Message 'CBS.log was not found.' -Data @{ Path = $cbsPath }
        return @()
    }

    try {
        $lines = @(Get-Content -LiteralPath $cbsPath -Tail $TailLines -ErrorAction Stop)
        $matchingLines = @($lines | Where-Object {
            $_ -match '\[SR\]' -or
            $_ -match 'Corrupt file:' -or
            $_ -match 'Cannot repair member file' -or
            $_ -match 'Repairing corrupted file' -or
            $_ -match 'Repaired file' -or
            $_ -match 'could not reproject corrupted file' -or
            $_ -match 'Hash mismatch' -or
            $_ -match 'CSI.*corrupt'
        })

        if ($matchingLines.Count -gt 0) {
            $header = @(
                "# CBS/SFC corruption extract",
                "# Computer: $($script:ComputerName)",
                "# Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
                "# Source: $cbsPath",
                "# TailLinesAnalyzed: $TailLines",
                ""
            )
            Ensure-LogDirectory
            $header + $matchingLines | Set-Content -LiteralPath $extractPath -Encoding UTF8 -Force
            $script:Summary.CbsCorruptionExtractPath = $extractPath

            $corruptFileLines = @($matchingLines | Where-Object { $_ -match 'Corrupt file:|Cannot repair member file|Hash mismatch|could not reproject corrupted file' })
            $script:Summary.CbsCorruptFileCount = $corruptFileLines.Count

            Write-Log "CBS_CORRUPTION_EXTRACT|Status=Created|Path=$extractPath|MatchingLines=$($matchingLines.Count)|CorruptFileLines=$($corruptFileLines.Count)" 'WARN'

            foreach ($line in ($corruptFileLines | Select-Object -First 25)) {
                $safeLine = ([string]$line) -replace '\s+', ' '
                Write-Log "CBS_CORRUPTION_DETAIL|$safeLine" 'WARN'
            }

            $driverCorruptionLines = @($corruptFileLines | Where-Object { $_ -match '\\System32\\drivers\\|\.sys' })
            if ($driverCorruptionLines.Count -gt 0) {
                $script:Summary.CbsDriverCorruptionDetected = $true
                foreach ($driverLine in $driverCorruptionLines) {
                    $driverMatches = [regex]::Matches([string]$driverLine, '(?i)[A-Za-z0-9_.-]+\.sys')
                    foreach ($driverMatch in $driverMatches) {
                        $driverName = $driverMatch.Value
                        if (-not [string]::IsNullOrWhiteSpace($driverName) -and -not $script:Summary.CbsCorruptDriverFiles.Contains($driverName)) {
                            $script:Summary.CbsCorruptDriverFiles.Add($driverName) | Out-Null
                        }
                    }
                }
                $driverList = (($script:Summary.CbsCorruptDriverFiles | Select-Object -Unique) -join ',')
                Write-Log "CBS_DRIVER_CORRUPTION_DETECTED|Drivers=$driverList|Action=DISM_SFC_FIRST_THEN_HPIA_DRIVER_ONLY_IF_STILL_CORRUPT" 'WARN'
                Add-Note 'CBS corruption references driver files. If DISM/SFC does not clear it, HP Image Assistant driver-only remediation can be run.'
            }

            Add-DetailedResult -Step 'CBSCorruptionExtract' -Status 'Warning' -Message 'CBS/SFC corruption details were extracted.' -Data @{
                SourcePath = $cbsPath
                ExtractPath = $extractPath
                MatchingLines = $matchingLines.Count
                CorruptFileLines = $corruptFileLines.Count
            }
        }
        else {
            Write-Log "CBS_CORRUPTION_EXTRACT|Status=NoMatchingCorruptionLines|Path=$cbsPath|TailLines=$TailLines" 'INFO'
            Add-DetailedResult -Step 'CBSCorruptionExtract' -Status 'Info' -Message 'No CBS/SFC corruption detail lines found in recent CBS.log tail.' -Data @{
                SourcePath = $cbsPath
                TailLines = $TailLines
            }
        }

        return $matchingLines
    }
    catch {
        Write-Log "CBS_CORRUPTION_EXTRACT|Status=Failed|Error=$($_.Exception.Message)" 'WARN'
        Add-DetailedResult -Step 'CBSCorruptionExtract' -Status 'Warning' -Message 'Failed to extract CBS/SFC corruption details.' -Data @{ Error = $_.Exception.Message }
        return @()
    }
}

function Invoke-SystemFileRepairWorkflow {
    Write-Log 'SFC_CBS_REPAIR_WORKFLOW|Status=Starting|Actions=ExtractCBS,DISMRestoreHealth,SFCScannow,VerifyOnly' 'WARN'
    $script:Summary.SfcRepairAttempted = $true

    Export-CbsCorruptionDetails | Out-Null

    try {
        Invoke-OnlineRestore
        if ($script:OnlineRepairPending) { return }

        Write-Log 'SFC_CBS_REPAIR_WORKFLOW|Step=SFCScannow|Status=Starting' 'WARN'
        Add-RepairAttempt 'SFC /SCANNOW for CBS corruption'
        $sfcRepair = Invoke-SfcCommand -Arguments '/scannow'
        if ($null -eq $sfcRepair.ExitCode -or $sfcRepair.ExitCode -notin 0,1) {
            throw "SFC /SCANNOW exited with code $($sfcRepair.ExitCode)"
        }
        Write-Log "SFC /SCANNOW returned $($sfcRepair.ExitCode). Verifying integrity." 'INFO' 

        Write-Log 'SFC_CBS_REPAIR_WORKFLOW|Step=VerifyOnlyAfterRepair|Status=Starting' 'INFO'
        $verify = Invoke-SfcCommand -Arguments '/verifyonly'
        $script:SfcState = Get-SfcVerificationState -Result $verify
        if ($script:SfcState -eq 'Clear') {
            $script:Summary.SfcIntegrityViolations = $false
            $script:Summary.SfcRepairSucceeded = $true
            $script:Summary.CbsDriverCorruptionRemaining = $false
            Write-Log 'SFC_REPAIR_RESULT|Status=CleanAfterRepair|IntegrityViolations=False' 'OK'
        }
        elseif ($script:SfcState -eq 'Detected') {
            $script:Summary.SfcIntegrityViolations = $true
            $script:Summary.SfcRepairSucceeded = $false
            Warn-Step -Name 'SfcCbsRepairWorkflow' -Reason 'Verification still reports integrity violations after SFC.'
            Export-CbsCorruptionDetails | Out-Null
            $script:Summary.CbsDriverCorruptionRemaining = [bool]$script:Summary.CbsDriverCorruptionDetected
        }
        else {
            $script:Summary.SfcRepairSucceeded = $false
            $script:Summary.SfcIntegrityViolations = $null
            throw "SFC verification inconclusive after repair. Exit=$($verify.ExitCode)."
        }

        Add-DetailedResult -Step 'SfcCbsRepairWorkflow' -Status 'Info' -Message 'SFC/CBS repair workflow completed.' -Data @{
            SfcRepairSucceeded = $script:Summary.SfcRepairSucceeded
            SfcIntegrityViolations = $script:Summary.SfcIntegrityViolations
            CbsCorruptFileCount = $script:Summary.CbsCorruptFileCount
            CbsCorruptionExtractPath = $script:Summary.CbsCorruptionExtractPath
        }
    }
    catch {
        $script:Summary.SfcRepairSucceeded = $false
        Write-Log "SFC_REPAIR_RESULT|Status=Failed|Error=$($_.Exception.Message)" 'ERROR'
        throw
    }
}

function Test-IsHpSystem {
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $manufacturer = [string]$cs.Manufacturer
        if ($manufacturer -match '(?i)\bHP\b|Hewlett-Packard|Hewlett Packard') {
            Write-Log "HP_PLATFORM_DETECTED|Manufacturer=$(Convert-ExplorerSafeString $manufacturer)|Model=$(Convert-ExplorerSafeString $cs.Model)" 'INFO'
            return $true
        }

        Write-Log "HP_PLATFORM_DETECTED|Status=False|Manufacturer=$(Convert-ExplorerSafeString $manufacturer)|Model=$(Convert-ExplorerSafeString $cs.Model)" 'INFO'
        return $false
    }
    catch {
        Write-Log "HP_PLATFORM_DETECTED|Status=Unknown|Error=$($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Find-HpImageAssistantExecutable {
    [CmdletBinding()]
    param()

    $candidatePaths = @(
        'C:\Program Files\HP\HP Image Assistant\HPImageAssistant.exe',
        'C:\Program Files (x86)\HP\HP Image Assistant\HPImageAssistant.exe',
        'C:\ProgramData\Compton\HPImageAssistant\HPImageAssistant.exe',
        (Join-Path $HpImageAssistantLocalPath 'HPImageAssistant.exe')
    )

    foreach ($candidate in $candidatePaths) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) {
            return $candidate
        }
    }

    try {
        $localFound = Get-ChildItem -LiteralPath $HpImageAssistantLocalPath -Filter 'HPImageAssistant.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($localFound) { return $localFound.FullName }
    }
    catch { }

    return $null
}

function Ensure-HpImageAssistantAvailable {
    [CmdletBinding()]
    param()

    $existing = Find-HpImageAssistantExecutable
    if ($existing) {
        $script:Summary.HpImageAssistantPath = $existing
        Write-Log "HPIA_AVAILABLE|Status=AlreadyPresent|Path=$existing" 'OK'
        return $existing
    }

    Write-Log "HPIA_AVAILABLE|Status=NotFound|Action=StageFromShare|Source=$HpImageAssistantSourcePath|Destination=$HpImageAssistantLocalPath" 'WARN'

    if (-not (Test-Path -LiteralPath $HpImageAssistantSourcePath)) {
        throw "HP Image Assistant source path was not found: $HpImageAssistantSourcePath"
    }

    if (-not (Test-Path -LiteralPath $HpImageAssistantLocalPath)) {
        New-Item -Path $HpImageAssistantLocalPath -ItemType Directory -Force | Out-Null
    }

    $sourceExe = $null
    try {
        $sourceExe = Get-ChildItem -LiteralPath $HpImageAssistantSourcePath -Filter 'HPImageAssistant.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    catch { }

    if ($sourceExe) {
        Write-Log "HPIA_STAGE|Mode=CopyExtractedFolder|Source=$($sourceExe.DirectoryName)|Destination=$HpImageAssistantLocalPath" 'INFO'
        foreach ($item in Get-ChildItem -LiteralPath $sourceExe.DirectoryName -Force -ErrorAction Stop) {
            Copy-Item -LiteralPath $item.FullName -Destination $HpImageAssistantLocalPath -Recurse -Force -ErrorAction Stop
        }
        $stagedExe = Find-HpImageAssistantExecutable
        if ($stagedExe) {
            $script:Summary.HpImageAssistantPath = $stagedExe
            Write-Log "HPIA_AVAILABLE|Status=Staged|Path=$stagedExe" 'OK'
            return $stagedExe
        }
    }

    $installer = $null
    try {
        $installer = Get-ChildItem -LiteralPath $HpImageAssistantSourcePath -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '(?i)hp.*image.*assistant|hpia|sp\d+' -and $_.Extension -match '(?i)\.exe|\.msi' } |
            Sort-Object Length -Descending |
            Select-Object -First 1
    }
    catch { }

    if (-not $installer) {
        throw "Could not find HPImageAssistant.exe or an HPIA installer under $HpImageAssistantSourcePath"
    }

    Write-Log "HPIA_STAGE|Mode=Installer|Installer=$($installer.FullName)|Destination=$HpImageAssistantLocalPath" 'INFO'

    if ($installer.Extension -ieq '.msi') {
        $args = "/i `"$($installer.FullName)`" /qn /norestart"
        $proc = Start-Process -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList $args -Wait -PassThru -WindowStyle Hidden
        if ($proc.ExitCode -notin 0,3010,1641) {
            throw "HPIA MSI installer failed with exit code $($proc.ExitCode)"
        }
    }
    else {
        $extractArgs = "/s /e /f `"$HpImageAssistantLocalPath`""
        $proc = Start-Process -FilePath $installer.FullName -ArgumentList $extractArgs -Wait -PassThru -WindowStyle Hidden
        if ($proc.ExitCode -notin 0,1168,3010,1641) {
            throw "HPIA installer/extractor failed with exit code $($proc.ExitCode)"
        }
    }
    if ($proc.ExitCode -in @(3010,1641)) {
        $script:Summary.RebootRequired = $true
        $script:OnlineRepairPending = $true
        Warn-Step -Name 'HpiaDriverRepairFromCbs' -Reason 'HPIA staging requested restart. Recheck after reboot.'
        return
    }
    $afterInstall = Find-HpImageAssistantExecutable
    if (-not $afterInstall) {
        throw "HPImageAssistant.exe was not found after staging/installing HPIA."
    }

    $script:Summary.HpImageAssistantPath = $afterInstall
    Write-Log "HPIA_AVAILABLE|Status=InstalledOrExtracted|Path=$afterInstall" 'OK'
    return $afterInstall
}

function Invoke-HpiaDriverOnlyRepairFromCbs {
    [CmdletBinding()]
    param()

    Write-Log 'TIER3_DRIVER_REMEDIATION|Status=Evaluating|Trigger=CBS_DRIVER_CORRUPTION_REMAINING' 'INFO'

    if (-not $AllowHpDriverRepairFromCbs) {
        Write-Log 'TIER3_DRIVER_REMEDIATION|Status=Skipped|Reason=AllowHpDriverRepairFromCbsDisabled' 'INFO'
        Add-DetailedResult -Step 'HpiaDriverRepairFromCbs' -Status 'Skipped' -Message 'HP driver remediation is disabled by parameter.'
        return
    }

    if (-not $script:Summary.CbsDriverCorruptionDetected) {
        Write-Log 'TIER3_DRIVER_REMEDIATION|Status=Skipped|Reason=NoCBSDriverCorruptionDetected' 'INFO'
        Add-DetailedResult -Step 'HpiaDriverRepairFromCbs' -Status 'Skipped' -Message 'No CBS driver corruption marker was detected.'
        return
    }

    if ($script:Summary.SfcRepairSucceeded -and -not $script:Summary.SfcIntegrityViolations) {
        Write-Log 'TIER3_DRIVER_REMEDIATION|Status=Skipped|Reason=DISMAndSfcClearedIntegrityViolations' 'OK'
        Add-DetailedResult -Step 'HpiaDriverRepairFromCbs' -Status 'Skipped' -Message 'DISM/SFC cleared the issue; HPIA driver remediation not needed.'
        return
    }

    if (-not (Test-IsHpSystem)) {
        Write-Log 'TIER3_DRIVER_REMEDIATION|Status=Skipped|Reason=NotAnHPSystem' 'WARN'
        Add-DetailedResult -Step 'HpiaDriverRepairFromCbs' -Status 'Skipped' -Message 'System manufacturer is not HP/Hewlett-Packard.'
        return
    }

    $script:Summary.HpDriverRepairAttempted = $true
    $driverList = (($script:Summary.CbsCorruptDriverFiles | Select-Object -Unique) -join ',')
    if ([string]::IsNullOrWhiteSpace($driverList)) { $driverList = 'UnknownDriverFilesFromCBS' }

    Write-Log "HPIA_DRIVER_REMEDIATION|Status=Starting|Trigger=CBS_DRIVER_CORRUPTION|Drivers=$driverList|Category=DriversOnly|Excluded=BIOS,Firmware" 'WARN'

    $hpiaExe = Ensure-HpImageAssistantAvailable
    if ($script:OnlineRepairPending) { return }
    if ([string]::IsNullOrWhiteSpace($hpiaExe)) { throw 'No usable HPIA executable was staged.' }
    $hpiaRoot = Join-Path 'C:\ProgramData\SystemRepair' 'HPIA-CBS-DriverRepair'
    $hpiaReportFolder = Join-Path $hpiaRoot 'Reports'
    $hpiaDownloadFolder = Join-Path $hpiaRoot 'SoftPaqs'
    New-Item -Path $hpiaReportFolder -ItemType Directory -Force | Out-Null
    New-Item -Path $hpiaDownloadFolder -ItemType Directory -Force | Out-Null

    $args = @(
        '/Operation:Analyze',
        '/Action:Install',
        '/Selection:All',
        '/Category:Drivers',
        '/Silent',
        "/ReportFolder:`"$hpiaReportFolder`"",
        "/SoftpaqDownloadFolder:`"$hpiaDownloadFolder`""
    )

    Write-Log "HPIA_DRIVER_REMEDIATION|Command=$hpiaExe $($args -join ' ')" 'INFO'

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $hpiaExe
    $psi.Arguments = $args -join ' '
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        if (-not $proc.Start()) { throw 'HPIA process failed to start.' }
        $outRead = $proc.StandardOutput.ReadToEndAsync()
        $errRead = $proc.StandardError.ReadToEndAsync()
        $proc.WaitForExit()
        $stdout = $outRead.GetAwaiter().GetResult()
        $stderr = $errRead.GetAwaiter().GetResult()
        $hpiaExitCode = $proc.ExitCode
    } finally { $proc.Dispose() }

    if (-not [string]::IsNullOrWhiteSpace($stdout)) {
        $stdout -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 80 | ForEach-Object { Write-Log "HPIA_STDOUT|$($_.Trim())" 'INFO' }
    }
    if (-not [string]::IsNullOrWhiteSpace($stderr)) {
        $stderr -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 80 | ForEach-Object { Write-Log "HPIA_STDERR|$($_.Trim())" 'WARN' }
    }

    $reportFiles = @()
    try { $reportFiles = @(Get-ChildItem -LiteralPath $hpiaReportFolder -File -Recurse -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName) } catch { }

    if ($hpiaExitCode -in 0,256,3010,3020,4096) {
        if ($hpiaExitCode -in 3010,3020) { $script:Summary.RebootRequired = $true; $script:OnlineRepairPending = $true }
        $script:Summary.HpDriverRepairSucceeded = $true
        Add-RepairAttempt 'HP Image Assistant driver-only remediation for CBS driver corruption'
        Write-Log "HPIA_DRIVER_REMEDIATION|Status=Completed|ExitCode=$($hpiaExitCode)|ReportFolder=$hpiaReportFolder|SoftpaqDownloadFolder=$hpiaDownloadFolder|RebootRequired=$($script:Summary.RebootRequired)" 'OK'
    }
    else {
        $script:Summary.HpDriverRepairSucceeded = $false
        Write-Log "HPIA_DRIVER_REMEDIATION|Status=Failed|ExitCode=$($hpiaExitCode)|ReportFolder=$hpiaReportFolder|SoftpaqDownloadFolder=$hpiaDownloadFolder" 'ERROR'
    }

    if ($script:Summary.HpDriverRepairSucceeded -and -not $script:OnlineRepairPending) {
        Write-Log 'HPIA_DRIVER_REMEDIATION|Step=PostHpiaSfcVerify|Status=Starting' 'INFO'
        try {
            $postHpiaVerify = Invoke-SfcCommand -Arguments '/verifyonly'
            $script:SfcState = Get-SfcVerificationState -Result $postHpiaVerify
            if ($script:SfcState -eq 'Clear') {
                $script:Summary.SfcIntegrityViolations = $false
                $script:Summary.CbsDriverCorruptionRemaining = $false
                Write-Log 'HPIA_DRIVER_REMEDIATION|Step=PostHpiaSfcVerify|Status=CleanAfterDriverRepair|IntegrityViolations=False' 'OK'
            }
            elseif ($script:SfcState -eq 'Detected') {
                $script:Summary.SfcIntegrityViolations = $true
                $script:Summary.CbsDriverCorruptionRemaining = $true
                Write-Log 'HPIA_DRIVER_REMEDIATION|Step=PostHpiaSfcVerify|Status=StillCorruptAfterDriverRepair|IntegrityViolations=True|NextStep=Review CBS extract with a technician' 'WARN'
                Export-CbsCorruptionDetails | Out-Null
            }
            else {
                throw 'Unable to verify SFC after HP driver remediation.'
            }
        }
        catch {
            $script:SfcState = 'Unknown'
            $script:Summary.SfcIntegrityViolations = $null
            throw
        }
    }

    Add-DetailedResult -Step 'HpiaDriverRepairFromCbs' -Status 'Info' -Message 'HPIA driver-only remediation attempted because CBS driver corruption was detected.' -Data @{
        ExitCode = $hpiaExitCode
        HpiaPath = $hpiaExe
        ReportFolder = $hpiaReportFolder
        SoftpaqDownloadFolder = $hpiaDownloadFolder
        DriverFilesFromCbs = $driverList
        ReportFiles = ($reportFiles -join ';')
        PostRepairSfcIntegrityViolations = $script:Summary.SfcIntegrityViolations
    }

    if (-not $script:Summary.HpDriverRepairSucceeded) {
        throw "HPIA driver-only remediation failed with exit code $($hpiaExitCode)"
    }
}

function Invoke-WmiCheck {
    $script:WmiState = 'Unknown'
    $script:Summary.WmiRepositoryInconsistent = $null
    Write-Log "Checking WMI repository consistency..." 'INFO'
    $output = & "$env:SystemRoot\System32\wbem\winmgmt.exe" /verifyrepository 2>&1
    $verifyCode = $LASTEXITCODE
    $text = ($output | Out-String).Trim()

    if ($text) {
        $text -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'INFO' }
    }

    Add-DetailedResult -Step 'WmiRepositoryCheck' -Status 'Info' -Message 'WMI verify completed.' -Data @{
        Output = $text
    }

    if ($text -match '\brepository is inconsistent\b') {
        $script:WmiState = 'Detected'
        $script:Summary.WmiRepositoryInconsistent = $true
        Warn-Step -Name 'WmiRepositoryCheck' -Reason 'WMI repository reported as inconsistent.'
    } elseif ($verifyCode -eq 0 -and $text -match '\brepository is consistent\b') {
        $script:WmiState = 'Clear'
        $script:Summary.WmiRepositoryInconsistent = $false
    } else { throw "Unable to verify the WMI repository. Exit=$verifyCode." }
}

function Invoke-WmiRepair {
    Write-Log "Repairing WMI repository..." 'WARN'
    $output = & "$env:SystemRoot\System32\wbem\winmgmt.exe" /salvagerepository 2>&1
    $salvageCode = $LASTEXITCODE
    if ($salvageCode -ne 0) { throw "WMI salvage failed with exit code $salvageCode." }
    $text = ($output | Out-String).Trim()

    if ($text) {
        $text -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'INFO' }
    }

    Add-RepairAttempt 'winmgmt /salvagerepository'
    Add-DetailedResult -Step 'WmiRepair' -Status 'Info' -Message 'WMI salvage completed.' -Data @{
        Output = $text
    }
    Invoke-WmiCheck
    if ($script:WmiState -ne 'Clear') { throw 'WMI verification after salvage was not clean.' }
}

function Invoke-NetworkReset {
    Write-Log "Flushing DNS cache..." 'INFO'
    & "$env:SystemRoot\System32\ipconfig.exe" /flushdns | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "ipconfig /flushdns failed with exit code $LASTEXITCODE." }

    Write-Log "Resetting Winsock..." 'WARN'
    & "$env:SystemRoot\System32\netsh.exe" winsock reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "netsh winsock reset failed with exit code $LASTEXITCODE." }

    Write-Log "Resetting TCP/IP stack..." 'WARN'
    & "$env:SystemRoot\System32\netsh.exe" int ip reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "netsh int ip reset failed with exit code $LASTEXITCODE." }

    $script:Summary.RebootRequired = $true
    Add-RepairAttempt 'Winsock/TCPIP reset'
    Add-DetailedResult -Step 'NetworkReset' -Status 'Info' -Message 'Network reset completed.'
}

function Invoke-DnsFlushOnly {
    Write-Log "Flushing DNS cache..." 'INFO'
    & "$env:SystemRoot\System32\ipconfig.exe" /flushdns | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "ipconfig /flushdns failed with exit code $LASTEXITCODE." }
    Add-DetailedResult -Step 'DnsFlush' -Status 'Info' -Message 'DNS cache flushed.'
}


function Convert-RpcSafeString {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return '' }
    return ([string]$Value) -replace "[`r`n|]+", ' '
}

function Get-RpcRootCauseAssessment {
    param(
        [Parameter(Mandatory)][bool]$LocalProblem,
        [Parameter(Mandatory)][bool]$RemoteProblem,
        [Parameter(Mandatory)][int]$ServiceProblemCount,
        [Parameter(Mandatory)][bool]$LocalEndpointMapperReachable,
        [Parameter(Mandatory)][bool]$LocalEventLogRead,
        [Parameter(Mandatory)][bool]$LocalWmiQuery,
        [Parameter(Mandatory)][int]$RemoteProblemCount
    )

    if ($LocalProblem) {
        if (-not $LocalEndpointMapperReachable) {
            return 'LOCAL_CLIENT_OR_LOCAL_RPC_SERVICE_PROBLEM: Local RPC endpoint mapper port 135 is not reachable on 127.0.0.1. Check RpcSs/RpcEptMapper/DcomLaunch services and local firewall/security software.'
        }
        if ($ServiceProblemCount -gt 0) {
            return "LOCAL_CLIENT_OR_LOCAL_SERVICE_PROBLEM: One or more required local services are missing/stopped/unhealthy. ServiceProblemCount=$ServiceProblemCount."
        }
        if (-not $LocalEventLogRead -and $LocalWmiQuery) {
            return 'LOCAL_EVENTLOG_ACCESS_PROBLEM: Local RPC/WMI basics are healthy, but local Event Log access failed. Check Windows Event Log service, event log corruption, permissions, or local security policy.'
        }
        if (-not $LocalWmiQuery) {
            return 'LOCAL_WMI_OR_CIM_PROBLEM: Local WMI/CIM query failed. Check Winmgmt service and WMI repository health.'
        }
        return 'LOCAL_CLIENT_SIDE_PROBLEM: Local RPC-related validation failed. Review RPC_LOCAL_* markers above.'
    }

    if ($RemoteProblem) {
        return "REMOTE_ENDPOINT_OR_NETWORK_PROBLEM: Local RPC checks passed, but one or more target systems did not answer DNS/RPC port 135. RemoteProblemCount=$RemoteProblemCount. Check DNS, routing/VLANs, remote firewall, remote RPC services, and domain controller reachability."
    }

    return 'NO_RPC_PROBLEM_DETECTED_BY_BASIC_CHECKS: Local RPC services, local endpoint mapper, Event Log access, WMI/CIM, and tested remote endpoint mapper targets passed. If another section still reports RPC unavailable, that specific provider/query may be failing rather than core RPC.'
}

function Test-TcpPortSafe {
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][int]$Port,
        [int]$TimeoutMilliseconds = 2500
    )

    $client = $null
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $async = $client.BeginConnect($ComputerName, $Port, $null, $null)
        $connected = $async.AsyncWaitHandle.WaitOne($TimeoutMilliseconds, $false)
        if (-not $connected) {
            return [PSCustomObject]@{ ComputerName = $ComputerName; Port = $Port; Reachable = $false; Error = 'Timeout' }
        }
        $client.EndConnect($async)
        return [PSCustomObject]@{ ComputerName = $ComputerName; Port = $Port; Reachable = $true; Error = '' }
    }
    catch {
        return [PSCustomObject]@{ ComputerName = $ComputerName; Port = $Port; Reachable = $false; Error = $_.Exception.Message }
    }
    finally {
        if ($client) { $client.Close() }
    }
}

function Invoke-RpcDiagnostics {
    Write-Log 'Running RPC diagnostics to separate local client/service issues from remote RPC endpoint issues...' 'INFO'

    $serviceNames = @('RpcSs', 'RpcEptMapper', 'DcomLaunch', 'EventLog', 'Winmgmt')
    $serviceProblems = New-Object System.Collections.Generic.List[string]
    $serviceResults = New-Object System.Collections.Generic.List[object]

    foreach ($name in $serviceNames) {
        try {
            $svc = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction Stop
            if ($null -eq $svc) {
                $serviceProblems.Add("$name missing") | Out-Null
                Write-Log "RPC_LOCAL_SERVICE|Name=$name|Exists=False|State=Missing|StartMode=Unknown|Status=Problem" 'WARN'
                continue
            }

            $status = if ($svc.State -eq 'Running') { 'OK' } else { 'Problem' }
            if ($status -ne 'OK') { $serviceProblems.Add("$name state $($svc.State)") | Out-Null }

            Write-Log "RPC_LOCAL_SERVICE|Name=$name|Exists=True|State=$(Convert-RpcSafeString $svc.State)|StartMode=$(Convert-RpcSafeString $svc.StartMode)|ProcessId=$($svc.ProcessId)|Status=$status" ($(if ($status -eq 'OK') { 'INFO' } else { 'WARN' }))
            $serviceResults.Add([PSCustomObject]@{ Name=$name; State=$svc.State; StartMode=$svc.StartMode; ProcessId=$svc.ProcessId; Status=$status }) | Out-Null
        }
        catch {
            $serviceProblems.Add("$name query failed") | Out-Null
            Write-Log "RPC_LOCAL_SERVICE|Name=$name|Exists=Unknown|State=Unknown|StartMode=Unknown|Status=Problem|Error=$(Convert-RpcSafeString $_.Exception.Message)" 'WARN'
        }
    }

    $localEndpoint = Test-TcpPortSafe -ComputerName '127.0.0.1' -Port 135
    Write-Log "RPC_ENDPOINT_MAPPER|Target=127.0.0.1|Port=135|Reachable=$($localEndpoint.Reachable)|Error=$(Convert-RpcSafeString $localEndpoint.Error)" ($(if ($localEndpoint.Reachable) { 'INFO' } else { 'WARN' }))

    $eventLogOk = $false
    $eventLogError = ''
    try {
        $null = Get-WinEvent -ListLog System -ErrorAction Stop
        $null = Get-WinEvent -FilterHashtable @{ LogName='System'; StartTime=(Get-Date).AddMinutes(-5) } -MaxEvents 1 -ErrorAction SilentlyContinue
        $eventLogOk = $true
    }
    catch {
        $eventLogError = $_.Exception.Message
    }
    Write-Log "RPC_LOCAL_EVENTLOG_READ|Log=System|Success=$eventLogOk|Error=$(Convert-RpcSafeString $eventLogError)" ($(if ($eventLogOk) { 'INFO' } else { 'WARN' }))

    $cimOk = $false
    $cimError = ''
    try {
        $null = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop | Select-Object -First 1
        $cimOk = $true
    }
    catch {
        $cimError = $_.Exception.Message
    }
    Write-Log "RPC_LOCAL_WMI_QUERY|Class=Win32_OperatingSystem|Success=$cimOk|Error=$(Convert-RpcSafeString $cimError)" ($(if ($cimOk) { 'INFO' } else { 'WARN' }))

    try {
        if (Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue) {
            Get-NetFirewallProfile -ErrorAction SilentlyContinue | ForEach-Object {
                Write-Log "RPC_FIREWALL_PROFILE|Name=$(Convert-RpcSafeString $_.Name)|Enabled=$($_.Enabled)|DefaultInboundAction=$(Convert-RpcSafeString $_.DefaultInboundAction)|DefaultOutboundAction=$(Convert-RpcSafeString $_.DefaultOutboundAction)" 'INFO'
            }
        }
    }
    catch {
        Write-Log "RPC_FIREWALL_PROFILE|Status=UnableToQuery|Error=$(Convert-RpcSafeString $_.Exception.Message)" 'WARN'
    }

    $targets = New-Object System.Collections.Generic.List[string]
    if ($env:LOGONSERVER) {
        $targets.Add(($env:LOGONSERVER -replace '^\\+', '')) | Out-Null
    }

    try {
        $dnsServers = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses } | Where-Object { $_ } | Select-Object -Unique)
        foreach ($dns in $dnsServers) { $targets.Add([string]$dns) | Out-Null }
    }
    catch { }

    $remoteProblems = New-Object System.Collections.Generic.List[object]
    foreach ($target in ($targets | Where-Object { $_ -and $_ -notmatch '^(127\.|::1|localhost$)' } | Select-Object -Unique -First 8)) {
        $dnsOk = $true
        $dnsError = ''
        try { $null = [System.Net.Dns]::GetHostAddresses($target) }
        catch { $dnsOk = $false; $dnsError = $_.Exception.Message }

        $port135 = Test-TcpPortSafe -ComputerName $target -Port 135
        Write-Log "RPC_TARGET_PORT_TEST|Target=$(Convert-RpcSafeString $target)|DnsResolved=$dnsOk|Port=135|Reachable=$($port135.Reachable)|Error=$(Convert-RpcSafeString $(if (-not $dnsOk) { $dnsError } else { $port135.Error }))" ($(if ($dnsOk -and $port135.Reachable) { 'INFO' } else { 'WARN' }))

        if (-not $dnsOk -or -not $port135.Reachable) {
            $remoteProblems.Add([PSCustomObject]@{ Target=$target; DnsResolved=$dnsOk; Port135Reachable=$port135.Reachable; Error=$(if (-not $dnsOk) { $dnsError } else { $port135.Error }) }) | Out-Null
        }
    }

    $localProblem = ($serviceProblems.Count -gt 0 -or -not $localEndpoint.Reachable -or -not $eventLogOk -or -not $cimOk)
    $remoteProblem = (-not $localProblem -and $remoteProblems.Count -gt 0)

    $script:Summary.RpcClientSideIssueDetected = [bool]$localProblem
    $script:Summary.RpcRemoteSideIssueDetected = [bool]$remoteProblem

    $rpcAssessment = Get-RpcRootCauseAssessment -LocalProblem ([bool]$localProblem) -RemoteProblem ([bool]$remoteProblem) -ServiceProblemCount ($serviceProblems.Count) -LocalEndpointMapperReachable ([bool]$localEndpoint.Reachable) -LocalEventLogRead ([bool]$eventLogOk) -LocalWmiQuery ([bool]$cimOk) -RemoteProblemCount ($remoteProblems.Count)

    if ($localProblem) {
        $script:Summary.RpcDiagnosticsStatus = 'LocalClientOrLocalServiceIssueSuspected'
        Write-Log "RPC_CLIENT_SIDE_SUSPECTED|ServiceProblems=$($serviceProblems.Count)|LocalEndpointMapperReachable=$($localEndpoint.Reachable)|LocalEventLogRead=$eventLogOk|LocalWmiQuery=$cimOk" 'WARN'
        Add-Note 'RPC diagnostics suggest a local client/service-side issue. Review RPC_LOCAL_SERVICE, RPC_ENDPOINT_MAPPER, RPC_LOCAL_EVENTLOG_READ, and RPC_LOCAL_WMI_QUERY markers.'
    }
    elseif ($remoteProblem) {
        $script:Summary.RpcDiagnosticsStatus = 'RemoteEndpointOrNetworkIssueSuspected'
        Write-Log "RPC_REMOTE_SIDE_OR_NETWORK_SUSPECTED|RemoteProblemCount=$($remoteProblems.Count)|LocalEndpointMapperReachable=$($localEndpoint.Reachable)|LocalEventLogRead=$eventLogOk|LocalWmiQuery=$cimOk" 'WARN'
        Add-Note 'RPC diagnostics suggest local RPC is healthy, but one or more domain/DNS/logon targets did not answer RPC endpoint mapper port 135.'
    }
    else {
        $script:Summary.RpcDiagnosticsStatus = 'NoRpcIssueDetectedByBasicChecks'
        Write-Log "RPC_DIAGNOSTICS_OK|LocalEndpointMapperReachable=$($localEndpoint.Reachable)|LocalEventLogRead=$eventLogOk|LocalWmiQuery=$cimOk|RemoteProblemCount=$($remoteProblems.Count)" 'OK'
    }

    $rpcAssessmentLevel = if ($localProblem -or $remoteProblem) { 'WARN' } else { 'OK' }
    Write-Log "RPC_ROOT_CAUSE_ASSESSMENT|$rpcAssessment" $rpcAssessmentLevel
    Write-Log "RPC_DIAGNOSTICS_SUMMARY|Status=$($script:Summary.RpcDiagnosticsStatus)|ClientSideIssue=$($script:Summary.RpcClientSideIssueDetected)|RemoteOrNetworkIssue=$($script:Summary.RpcRemoteSideIssueDetected)|ServiceProblems=$($serviceProblems.Count)|RemoteProblems=$($remoteProblems.Count)|Assessment=$(Convert-RpcSafeString $rpcAssessment)" ($(if ($localProblem -or $remoteProblem) { 'WARN' } else { 'INFO' }))
    # A healthy assessment is operational evidence, not a warning/note. The
    # problem branches above already add actionable notes when RPC is unhealthy.

    Add-DetailedResult -Step 'RpcDiagnostics' -Status 'Info' -Message 'RPC diagnostics completed.' -Data @{
        Status = $script:Summary.RpcDiagnosticsStatus
        ClientSideIssueDetected = $script:Summary.RpcClientSideIssueDetected
        RemoteSideIssueDetected = $script:Summary.RpcRemoteSideIssueDetected
        ServiceResultsJson = (($serviceResults | ConvertTo-Json -Compress) -replace "'", "''")
        RemoteProblemsJson = (($remoteProblems | ConvertTo-Json -Compress) -replace "'", "''")
        LocalEndpointMapperReachable = $localEndpoint.Reachable
        LocalEventLogRead = $eventLogOk
        LocalWmiQuery = $cimOk
        RootCauseAssessment = $rpcAssessment
    }
}



function Convert-ExplorerSafeString {
    param([AllowNull()]$Value)
    if ($null -eq $Value) { return '' }
    return ([string]$Value) -replace '[\r\n\|]+', ' '
}

function Get-ExplorerEventSummary {
    param([int]$DaysBack = 14)

    Write-Log "Collecting Explorer hang/crash events from the last $DaysBack day(s)..." 'INFO'
    $startTime = (Get-Date).AddDays(-1 * [math]::Abs($DaysBack))
    $events = @()

    try {
        $events = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; StartTime = $startTime } -ErrorAction Stop | Where-Object {
            ($_.ProviderName -match 'Application Error|Windows Error Reporting|Application Hang') -and
            ($_.Message -match '(?i)explorer\.exe|File Explorer')
        })
    }
    catch {
        Warn-Step -Name 'ExplorerEventCollection' -Reason "Could not read Application log for Explorer events: $($_.Exception.Message)"
        return @()
    }

    $hangs = @($events | Where-Object { $_.ProviderName -match 'Application Hang' -or $_.Message -match '(?i)AppHang|not responding|stopped interacting' })
    $crashes = @($events | Where-Object { $_.ProviderName -match 'Application Error|Windows Error Reporting' -and $_.Message -match '(?i)faulting application|fault bucket|crash|stopped working' })

    $script:Summary.ExplorerHangCount = @($hangs).Count
    $script:Summary.ExplorerCrashCount = @($crashes).Count

    Write-Log "EXPLORER_HEALTH_EVENTS|Days=$DaysBack|Hangs=$($script:Summary.ExplorerHangCount)|Crashes=$($script:Summary.ExplorerCrashCount)|Total=$(@($events).Count)" 'INFO'

    foreach ($event in ($events | Select-Object -First 25)) {
        $kind = if ($event.ProviderName -match 'Application Hang' -or $event.Message -match '(?i)AppHang|not responding|stopped interacting') { 'HANG' } else { 'CRASH' }
        $faultingModule = ''
        if ($event.Message -match '(?im)Faulting module name:\s*([^,\r\n]+)') { $faultingModule = $Matches[1].Trim() }
        $exceptionCode = ''
        if ($event.Message -match '(?im)Exception code:\s*([^\r\n]+)') { $exceptionCode = $Matches[1].Trim() }
        Write-Log "EXPLORER_${kind}_DETECTED|Time=$($event.TimeCreated)|Provider=$(Convert-ExplorerSafeString $event.ProviderName)|EventId=$($event.Id)|FaultingModule=$(Convert-ExplorerSafeString $faultingModule)|ExceptionCode=$(Convert-ExplorerSafeString $exceptionCode)" 'WARN'
    }

    Add-DetailedResult -Step 'ExplorerEventCollection' -Status 'Info' -Message 'Collected Explorer hang/crash event summary.' -Data @{
        DaysBack = $DaysBack
        HangCount = $script:Summary.ExplorerHangCount
        CrashCount = $script:Summary.ExplorerCrashCount
        TotalExplorerEvents = @($events).Count
    }

    return $events
}

function Get-NonMicrosoftShellExtensionInventory {
    Write-Log 'Collecting non-Microsoft shell extension and context-menu handler inventory...' 'INFO'

    $registryRoots = @(
        'Registry::HKEY_CLASSES_ROOT\*\shellex\ContextMenuHandlers',
        'Registry::HKEY_CLASSES_ROOT\Directory\shellex\ContextMenuHandlers',
        'Registry::HKEY_CLASSES_ROOT\Directory\Background\shellex\ContextMenuHandlers',
        'Registry::HKEY_CLASSES_ROOT\Drive\shellex\ContextMenuHandlers',
        'Registry::HKEY_CLASSES_ROOT\Folder\shellex\ContextMenuHandlers',
        'Registry::HKEY_CLASSES_ROOT\AllFileSystemObjects\shellex\ContextMenuHandlers',
        'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved',
        'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Shell Extensions\Approved'
    )

    $items = New-Object System.Collections.Generic.List[object]

    foreach ($root in $registryRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }

        if ($root -match '\\Approved$') {
            try {
                $props = Get-ItemProperty -LiteralPath $root -ErrorAction Stop
                foreach ($prop in $props.PSObject.Properties | Where-Object { $_.Name -match '^\{' }) {
                    $items.Add([PSCustomObject]@{ RegistryPath = $root; Name = $prop.Value; Clsid = $prop.Name; Source = 'ApprovedShellExtension' }) | Out-Null
                }
            }
            catch {
                Write-Log "Could not enumerate $root : $($_.Exception.Message)" 'WARN'
            }
        }
        else {
            Get-ChildItem -LiteralPath $root -ErrorAction SilentlyContinue | ForEach-Object {
                $defaultValue = ''
                try { $defaultValue = (Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction Stop).'(default)' } catch { }
                if ([string]::IsNullOrWhiteSpace($defaultValue)) { $defaultValue = $_.GetValue('') }
                $items.Add([PSCustomObject]@{ RegistryPath = $_.PSPath; Name = $_.PSChildName; Clsid = [string]$defaultValue; Source = 'ContextMenuHandler' }) | Out-Null
            }
        }
    }

    $nonMicrosoft = @($items | Where-Object {
        $text = "$(Convert-ExplorerSafeString $_.Name) $(Convert-ExplorerSafeString $_.RegistryPath)"
        $text -notmatch '(?i)Microsoft|Windows|Offline Files|Sharing|WorkFolders|FileSyncEx|ModernSharing|EPP|Defender'
    } | Sort-Object Source, Name, Clsid -Unique)

    $script:Summary.NonMicrosoftShellExtensionCount = @($nonMicrosoft).Count
    Write-Log "EXPLORER_SHELL_EXTENSION_SUMMARY|NonMicrosoftCount=$($script:Summary.NonMicrosoftShellExtensionCount)|TotalInventoryCount=$($items.Count)" 'INFO'

    foreach ($entry in ($nonMicrosoft | Select-Object -First 75)) {
        Write-Log "NON_MICROSOFT_SHELL_EXTENSION|Source=$(Convert-ExplorerSafeString $entry.Source)|Name=$(Convert-ExplorerSafeString $entry.Name)|Clsid=$(Convert-ExplorerSafeString $entry.Clsid)|RegistryPath=$(Convert-ExplorerSafeString $entry.RegistryPath)" 'WARN'
    }

    Add-DetailedResult -Step 'ExplorerShellExtensionInventory' -Status 'Info' -Message 'Collected shell extension inventory.' -Data @{
        NonMicrosoftCount = $script:Summary.NonMicrosoftShellExtensionCount
        TotalInventoryCount = $items.Count
        NonMicrosoftJson = (($nonMicrosoft | Select-Object -First 100) | ConvertTo-Json -Compress)
    }

    return $nonMicrosoft
}

function Test-ExplorerNetworkPaths {
    Write-Log 'Checking mapped drives, SMB mappings, and disconnected network paths that can hang Explorer...' 'INFO'

    $problems = New-Object System.Collections.Generic.List[object]

    try {
        $drives = @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | Where-Object { $_.DisplayRoot -match '^\\' })
        foreach ($drive in $drives) {
            $ok = $false
            try { $ok = Test-Path -LiteralPath $drive.DisplayRoot -ErrorAction Stop } catch { $ok = $false }
            if (-not $ok) {
                $problems.Add([PSCustomObject]@{ Type='PSDrive'; Name=$drive.Name; Path=$drive.DisplayRoot; Status='Unreachable' }) | Out-Null
            }
        }
    }
    catch { Write-Log "PSDrive network check failed: $($_.Exception.Message)" 'WARN' }

    try {
        if (Get-Command Get-SmbMapping -ErrorAction SilentlyContinue) {
            $mappings = @(Get-SmbMapping -ErrorAction SilentlyContinue)
            foreach ($map in $mappings) {
                $status = [string]$map.Status
                if ($status -and $status -notmatch '(?i)^OK$|Connected') {
                    $problems.Add([PSCustomObject]@{ Type='SmbMapping'; Name=$map.LocalPath; Path=$map.RemotePath; Status=$status }) | Out-Null
                }
            }
        }
    }
    catch { Write-Log "SMB mapping check failed: $($_.Exception.Message)" 'WARN' }

    try {
        $printers = @(Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue | Where-Object { $_.Network -eq $true -and $_.WorkOffline -eq $true })
        foreach ($printer in $printers) {
            $problems.Add([PSCustomObject]@{ Type='NetworkPrinter'; Name=$printer.Name; Path=$printer.PortName; Status='Offline' }) | Out-Null
        }
    }
    catch { Write-Log "Network printer check failed: $($_.Exception.Message)" 'WARN' }

    $script:Summary.BrokenNetworkPathCount = $problems.Count
    Write-Log "EXPLORER_NETWORK_PATH_SUMMARY|BrokenOrOfflineCount=$($script:Summary.BrokenNetworkPathCount)" 'INFO'

    foreach ($item in $problems) {
        Write-Log "EXPLORER_BROKEN_NETWORK_PATH|Type=$(Convert-ExplorerSafeString $item.Type)|Name=$(Convert-ExplorerSafeString $item.Name)|Path=$(Convert-ExplorerSafeString $item.Path)|Status=$(Convert-ExplorerSafeString $item.Status)" 'WARN'
    }

    Add-DetailedResult -Step 'ExplorerNetworkPathCheck' -Status 'Info' -Message 'Checked mapped drives, SMB mappings, and offline network printers.' -Data @{
        BrokenOrOfflineCount = $script:Summary.BrokenNetworkPathCount
        ProblemsJson = ($problems | ConvertTo-Json -Compress)
    }

    return $problems
}

function Invoke-ExplorerCacheCleanup {
    Write-Log 'Cleaning Explorer thumbnail, icon, and Quick Access caches...' 'WARN'

    $deleted = New-Object System.Collections.Generic.List[string]
    $targets = @(
        @{ Path = "$env:LOCALAPPDATA\IconCache.db"; Pattern = $null },
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"; Pattern = 'thumbcache*.db' },
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"; Pattern = 'iconcache*.db' },
        @{ Path = "$env:APPDATA\Microsoft\Windows\Recent\AutomaticDestinations"; Pattern = '*' },
        @{ Path = "$env:APPDATA\Microsoft\Windows\Recent\CustomDestinations"; Pattern = '*' }
    )

    foreach ($target in $targets) {
        if (-not (Test-Path -LiteralPath $target.Path)) { continue }
        if ($null -eq $target.Pattern) {
            try {
                Remove-Item -LiteralPath $target.Path -Force -ErrorAction Stop
                $deleted.Add($target.Path) | Out-Null
            }
            catch { Write-Log "Could not delete Explorer cache file $($target.Path): $($_.Exception.Message)" 'WARN' }
        }
        else {
            Get-ChildItem -LiteralPath $target.Path -Filter $target.Pattern -Force -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
                    $deleted.Add($_.FullName) | Out-Null
                }
                catch { Write-Log "Could not delete Explorer cache item $($_.FullName): $($_.Exception.Message)" 'WARN' }
            }
        }
    }

    Write-Log "EXPLORER_CACHE_CLEANUP|DeletedCount=$($deleted.Count)" 'INFO'
    Add-RepairAttempt 'Explorer thumbnail/icon/Quick Access cache cleanup'
    Add-DetailedResult -Step 'ExplorerCacheCleanup' -Status 'Info' -Message 'Explorer cache cleanup completed.' -Data @{
        DeletedCount = $deleted.Count
        DeletedItems = ($deleted -join '; ')
    }
}

function Invoke-SearchServiceRestart {
    if (-not $AllowSearchServiceRestart) {
        Write-Log 'Windows Search service restart skipped because AllowSearchServiceRestart is disabled.' 'INFO'
        return
    }

    try {
        $svc = Get-Service -Name WSearch -ErrorAction SilentlyContinue
        if ($null -eq $svc) {
            Write-Log 'Windows Search service was not found on this system.' 'INFO'
            return
        }

        if ($svc.Status -ne 'Running' -or $svc.StartType -eq 'Disabled') {
            Add-DetailedResult -Step 'SearchServiceRestart' -Status 'Skipped' -Message 'Preserved inactive or disabled Windows Search.'
            return
        }
        Restart-Service -Name WSearch -ErrorAction Stop
        if ((Wait-ServiceStateSafe -Name WSearch -DesiredStatus Running -TimeoutSeconds 30).Status -ne 'Running') {
            throw 'Windows Search did not return to Running.'
        }
        Add-RepairAttempt 'Windows Search service restart'
        Add-DetailedResult -Step 'SearchServiceRestart' -Status 'Info' -Message 'Confirmed Windows Search returned to Running.' 
        Write-Log 'EXPLORER_SEARCH_SERVICE_RESTARTED|Service=WSearch' 'INFO'
    }
    catch {
        Warn-Step -Name 'SearchServiceRestart' -Reason $_.Exception.Message
    }
}

function Get-ExplorerRelatedDriverInventory {
    Write-Log 'Collecting GPU and storage controller driver inventory for Explorer hang correlation...' 'INFO'
    $video = @()
    $storage = @()

    try { $video = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue) } catch { }
    try { $storage = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object { $_.DeviceClass -match 'DISPLAY|SCSIAdapter|HDC|System' -and $_.DeviceName -match '(?i)graphics|display|intel|amd|nvidia|storage|nvme|controller|chipset|vmd|raid|sata' }) } catch { }

    foreach ($gpu in $video) {
        Write-Log "EXPLORER_GPU_DRIVER|Name=$(Convert-ExplorerSafeString $gpu.Name)|DriverVersion=$(Convert-ExplorerSafeString $gpu.DriverVersion)|DriverDate=$(Convert-ExplorerSafeString $gpu.DriverDate)|Status=$(Convert-ExplorerSafeString $gpu.Status)" 'INFO'
    }

    foreach ($driver in ($storage | Select-Object -First 50)) {
        Write-Log "EXPLORER_RELATED_DRIVER|Device=$(Convert-ExplorerSafeString $driver.DeviceName)|Class=$(Convert-ExplorerSafeString $driver.DeviceClass)|Provider=$(Convert-ExplorerSafeString $driver.DriverProviderName)|Version=$(Convert-ExplorerSafeString $driver.DriverVersion)|Date=$(Convert-ExplorerSafeString $driver.DriverDate)" 'INFO'
    }

    Add-DetailedResult -Step 'ExplorerRelatedDriverInventory' -Status 'Info' -Message 'Collected GPU/storage driver inventory.' -Data @{
        VideoControllerCount = @($video).Count
        RelatedDriverCount = @($storage).Count
    }
}

function Invoke-ExplorerHealthDiagnostics {
    Write-Log 'Starting Explorer health diagnostics and safe repairs...' 'INFO'

    $events = @(Get-ExplorerEventSummary -DaysBack 14)
    $shellExtensions = @(Get-NonMicrosoftShellExtensionInventory)
    $networkProblems = @(Test-ExplorerNetworkPaths)
    Get-ExplorerRelatedDriverInventory

    if ($script:Summary.ExplorerHangCount -ge 3 -or $script:Summary.ExplorerCrashCount -ge 3 -or @($networkProblems).Count -gt 0) {
        $script:Summary.ExplorerInstabilityDetected = $true
        Write-Log "EXPLORER_INSTABILITY_DETECTED|Hangs=$($script:Summary.ExplorerHangCount)|Crashes=$($script:Summary.ExplorerCrashCount)|BrokenNetworkPaths=$($script:Summary.BrokenNetworkPathCount)|NonMicrosoftShellExtensions=$($script:Summary.NonMicrosoftShellExtensionCount)" 'WARN'
        Add-Note "Explorer instability detected. Review EXPLORER_* log markers, non-Microsoft shell extensions, broken network paths, GPU/storage drivers, and user profile-specific cache/index issues."
    }
    else {
        Write-Log 'No repeated Explorer instability pattern detected from recent Application log events.' 'OK'
    }

    if ($AutoRepairOnDetection -and $AllowExplorerHealthRepair -and $script:Summary.ExplorerInstabilityDetected -and
        (Get-SystemRepairDeepFreezeState).State -in @('Thawed','NotInstalled')) {
        Invoke-ExplorerCacheCleanup
        Invoke-SearchServiceRestart
    }
    else {
        Write-Log 'Explorer repairs skipped. Requires an observed problem, automatic repair permission and a writable maintenance state.' 'INFO'
    }

    Add-DetailedResult -Step 'ExplorerHealthDiagnostics' -Status 'Info' -Message 'Explorer health diagnostics completed.' -Data @{
        EventsAnalyzed = @($events).Count
        NonMicrosoftShellExtensionCount = @($shellExtensions).Count
        BrokenNetworkPathCount = @($networkProblems).Count
        RepairsAllowed = [bool]($AllowExplorerHealthRepair -and $AutoRepairOnDetection)
    }
}

function Invoke-IconCacheRebuild {
    Write-Log "Rebuilding icon and thumbnail caches..." 'WARN'

    $session = [Diagnostics.Process]::GetCurrentProcess().SessionId
    if ($session -eq 0 -or -not [Environment]::UserInteractive) {
        Warn-Step -Name 'IconCacheRebuild' -Reason 'Icon cache rebuild requires the affected interactive session.'
        return
    }
    $shells = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session -and $_.Path -ieq "$env:SystemRoot\explorer.exe" })
    if (-not $shells.Count) { throw 'No matching shell found in the current session.' }
    try {
        foreach ($shell in $shells) {
            if (-not $shell.HasExited) { Stop-Process -InputObject $shell -Force -ErrorAction Stop }
        }
        Start-Sleep -Seconds 2

        $explorerCachePath = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
        $deletedFiles = New-Object System.Collections.Generic.List[string]

        $singleFileTargets = @(
            "$env:LOCALAPPDATA\IconCache.db"
        )

        foreach ($path in $singleFileTargets) {
            if (Test-Path -LiteralPath $path) {
                try {
                    Remove-Item -LiteralPath $path -Force -ErrorAction Stop
                    $deletedFiles.Add((Split-Path -Leaf $path)) | Out-Null
                }
                catch {
                    Warn-Step -Name IconCacheRebuild -Reason "Failed to delete cache file $path : $($_.Exception.Message)"
                }
            }
        }

        if (Test-Path -LiteralPath $explorerCachePath) {
            $patterns = @(
                'iconcache*',
                'thumbcache_*.db',
                'thumbcache_idx.db'
            )

            foreach ($pattern in $patterns) {
                Get-ChildItem -LiteralPath $explorerCachePath -Filter $pattern -Force -ErrorAction SilentlyContinue | ForEach-Object {
                    try {
                        Remove-Item -LiteralPath $_.FullName -Force -ErrorAction Stop
                        $deletedFiles.Add($_.Name) | Out-Null
                    }
                    catch {
                        Warn-Step -Name IconCacheRebuild -Reason "Failed to delete cache file $($_.FullName): $($_.Exception.Message)"
                    }
                }
            }
        }

    }
    finally {
        $running = @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $session })
        if (-not $running.Count) { Start-Process -FilePath "$env:SystemRoot\explorer.exe" -ErrorAction Stop }
    }
    Add-RepairAttempt 'Icon and thumbnail cache rebuild'
    Add-DetailedResult -Step 'IconCacheRebuild' -Status 'Info' -Message 'Icon and thumbnail cache rebuild completed.' -Data @{
        DeletedFiles = ($deletedFiles -join '; ')
    }
}


function Invoke-FirewallReset {
    Write-Log "Resetting Windows Firewall to defaults..." 'WARN'
    & "$env:SystemRoot\System32\netsh.exe" advfirewall reset | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "netsh advfirewall reset failed with exit code $LASTEXITCODE." }
    Add-RepairAttempt 'Firewall reset'
    Add-DetailedResult -Step 'FirewallReset' -Status 'Info' -Message 'Firewall reset completed.'
}

function Get-ServiceStateSafe {
    param(
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $svc = Get-Service -Name $Name -ErrorAction Stop
        return [PSCustomObject]@{
            Name        = $svc.Name
            DisplayName = $svc.DisplayName
            Status      = [string]$svc.Status
            StartType   = [string]$svc.StartType
            Exists      = $true
            Error       = $null
        }
    }
    catch {
        return [PSCustomObject]@{
            Name        = $Name
            DisplayName = $null
            Status      = 'Unavailable'
            Exists      = $false
            Error       = $_.Exception.Message
        }
    }
}

function Wait-ServiceStateSafe {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][ValidateSet('Running','Stopped')][string]$DesiredStatus,
        [int]$TimeoutSeconds = 30
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    do {
        $state = Get-ServiceStateSafe -Name $Name
        if (-not $state.Exists) {
            return $state
        }

        if ($state.Status -eq $DesiredStatus) {
            return $state
        }

        Start-Sleep -Seconds 1
    } while ((Get-Date) -lt $deadline)

    return Get-ServiceStateSafe -Name $Name
}

function Set-RepairServiceState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [ValidateSet('Stopped','Running')][string]$DesiredStatus
    )
    $current = Get-ServiceStateSafe -Name $Name
    if (-not $current.Exists) { throw "Cannot read $Name. $($current.Error)" }
    if ($current.Status -eq $DesiredStatus) { return }
    if ($DesiredStatus -eq 'Running' -and $current.Status -eq 'StopPending') {
        $current = Wait-ServiceStateSafe -Name $Name -DesiredStatus Stopped -TimeoutSeconds 45
    }
    if ($current.Status -eq 'StartPending' -and $DesiredStatus -eq 'Running') {
        $current = Wait-ServiceStateSafe -Name $Name -DesiredStatus Running -TimeoutSeconds 45
        if ($current.Status -eq 'Running') { return }
    }
    if ($current.Status -notin @('Stopped','Running')) { throw "$Name is $($current.Status)." }
    if ($current.Status -eq $DesiredStatus) { return }
    $verb = if ($DesiredStatus -eq 'Stopped') { 'stop' } else { 'start' }
    # Request a normal transition. Only the sc.exe we started has a timeout.
    $client = Start-Process -FilePath "$env:SystemRoot\System32\sc.exe" -ArgumentList @($verb,$Name) -WindowStyle Hidden -PassThru -ErrorAction Stop
    try {
        $null = $client.Handle
        if (-not $client.WaitForExit(15000)) {
            if (-not $client.HasExited) { $client.Kill() }
            throw "Timed out requesting $verb for $Name."
        }
        $client.Refresh()
        $code = $client.ExitCode
        if ($null -eq $code -or ($code -ne 0 -and
            -not ($verb -eq 'start' -and $code -eq 1056) -and
            -not ($verb -eq 'stop' -and $code -eq 1062))) {
            throw "sc.exe $verb $Name returned $code."
        }
    } finally { $client.Dispose() }
    $result = Wait-ServiceStateSafe -Name $Name -DesiredStatus $DesiredStatus -TimeoutSeconds 45
    if (-not $result.Exists -or $result.Status -ne $DesiredStatus) {
        throw "Expected $Name to be $DesiredStatus. Observed $($result.Status)."
    }
}

function Assert-UpdateResetSafe {
    param([string[]]$RequireStopped)
    $freeze = Get-SystemRepairDeepFreezeState
    if ($freeze.State -notin @('Thawed','NotInstalled')) { throw "Update reset blocked. Deep Freeze state is $($freeze.State)." }
    $busy = @(Get-Process -ErrorAction Stop | Where-Object {
        $_.ProcessName -in @('TiWorker','dism','DismHost','msiexec','MoUsoCoreWorker','SetupHost','WUSA','sfc')
    })
    if ($busy.Count) { throw "Servicing processes still present. Retry later. $($busy.ProcessName -join ', ')" }
    foreach ($svc in $RequireStopped) {
        $observed = Get-ServiceStateSafe -Name $svc
        if (-not $observed.Exists -or $observed.Status -ne 'Stopped') {
            throw "Update cache left in place. Cannot confirm $svc stopped."
        }
    }
}

function Move-RepairCache {
    param([string]$From,[string]$To)
    # Same-volume directory rename. Directory.Move will never replace an existing destination.
    $paths = $ExecutionContext.SessionState.Path
    [IO.Directory]::Move($paths.GetUnresolvedProviderPathFromPSPath($From), $paths.GetUnresolvedProviderPathFromPSPath($To))
}

function Invoke-WindowsUpdateComponentReset {
    if (-not $AllowWindowsUpdateReset) { throw 'Windows Update reset is disabled.' }
    if (-not [Environment]::Is64BitProcess -or $env:SystemRoot -ine 'C:\Windows') {
        throw 'Update reset requires native 64-bit PowerShell and the expected Windows path.'
    }
    $services = @('usosvc','WaaSMedicSvc','DoSvc','bits','wuauserv','msiserver','cryptsvc')
    $paths = @('C:\Windows\SoftwareDistribution','C:\Windows\System32\catroot2')
    $before = [ordered]@{}
    $after = [ordered]@{}
    $touched = @()
    $staged = @()
    $errorsFound = @()
    $committed = $false
    $suffix = '.reset-' + [guid]::NewGuid().ToString('N')
    try {
        $reboot = Get-PendingRebootState
        if ($true -ne $reboot.AssessmentComplete -or $false -ne $reboot.AnyPendingReboot -or $script:Summary.RebootRequired) {
            throw 'Reset deferred because a reboot is pending or the restart checks are incomplete.'
        }
        Assert-UpdateResetSafe
        foreach ($svc in $services) {
            $state = Get-ServiceStateSafe -Name $svc
            if (-not $state.Exists -or $state.Status -notin @('Running','Stopped')) { throw "Cannot establish initial state for $svc. $($state.Error)" }
            if ($state.Status -eq 'Running' -and $state.StartType -notin @('Automatic','Manual')) {
                throw "Unable to safely restore $svc with start type $($state.StartType)."
            }
            $before[$svc] = $state.Status
        }
        Add-RepairAttempt 'Windows Update component reset'
        foreach ($svc in $services) {
            if ($before[$svc] -eq 'Running') {
                # Track before the request in case the transition succeeds after a timeout.
                $touched = @($svc) + $touched
                Set-RepairServiceState -Name $svc -DesiredStatus Stopped
            }
        }
        Assert-UpdateResetSafe -RequireStopped $services
        foreach ($path in $paths) {
            if (Test-Path -LiteralPath $path -ErrorAction Stop) {
                $null = Assert-PlainDirectoryTree -Path $path
            }
        }
        # Rename both caches before deleting anything. If staging fails, undo earlier moves.
        foreach ($path in $paths) {
            if (-not (Test-Path -LiteralPath $path -ErrorAction Stop)) { continue }
            Assert-UpdateResetSafe -RequireStopped $services
            $newPath = $path + $suffix
            Move-RepairCache -From $path -To $newPath
            $staged = @($path) + $staged
            if (-not (Test-Path -LiteralPath $newPath -PathType Container -ErrorAction Stop)) {
                throw "Unable to verify staging for $path."
            }
        }
        Assert-UpdateResetSafe -RequireStopped $services
        foreach ($path in $paths) {
            if (Test-Path -LiteralPath $path -ErrorAction Stop) { throw "Cache path reappeared during reset. $path" }
        }
        $committed = $true
        if ($staged.Count) { $script:Summary.RebootRequired = $true }
    }
    catch { $errorsFound += $_.Exception.Message }
    finally {
        if (-not $committed) {
            foreach ($path in $staged) {
                try { Move-RepairCache -From ($path + $suffix) -To $path }
                catch { $errorsFound += "Rollback failed for $path$suffix. $($_.Exception.Message)" }
            }
        }
        foreach ($svc in $touched) {
            try { Set-RepairServiceState -Name $svc -DesiredStatus Running }
            catch { $errorsFound += "Cannot restore $svc. $($_.Exception.Message)" }
        }
        foreach ($svc in $before.Keys) {
            $after[$svc] = (Get-ServiceStateSafe -Name $svc).Status
            if ($after[$svc] -ne $before[$svc]) { $errorsFound += "$svc was $($before[$svc]) and is now $($after[$svc])." }
        }
    }
    # Only purge detached folders from this run after restoring services.
    if ($committed -and -not $errorsFound.Count) {
        foreach ($path in $staged) {
            $retired = $path + $suffix
            try {
                $null = Assert-PlainDirectoryTree -Path $retired
                Remove-CheckedDirectoryTree -Path $retired
                if (Test-Path -LiteralPath $retired -ErrorAction Stop) { throw 'Folder still present.' }
            }
            catch { $errorsFound += "Review retained cache $retired. $($_.Exception.Message)" }
        }
    }
    Add-DetailedResult -Step 'WindowsUpdateComponentReset' -Status 'Info' -Message 'Update reset checks and restoration results.' -Data @{
        Before=$before; After=$after; StagedPaths=@($staged | ForEach-Object { $_ + $suffix })
        Committed=$committed; Errors=$errorsFound
    }
    if ($errorsFound.Count) { throw ($errorsFound -join ' | ') }
}

function Invoke-ScheduledTaskHealthCheck {
    Write-Log "Checking scheduled task health..." 'INFO'

    $badTasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
        $_.State -eq 'Unknown' -or $_.TaskPath -eq $null
    }

    $taskNames = @()

    if ($badTasks) {
        foreach ($task in $badTasks) {
            $name = "$($task.TaskPath)$($task.TaskName)"
            $taskNames += $name
            Warn-Step -Name 'ScheduledTaskCheck' -Reason "Task may need review: $name"
        }
    }

    Add-DetailedResult -Step 'ScheduledTaskHealthCheck' -Status 'Info' -Message 'Scheduled task health check completed.' -Data @{
        SuspectTaskCount = $taskNames.Count
        SuspectTasks     = ($taskNames -join '; ')
    }
}

# Additional observation-only diagnostics. No repairs, policy edits or benchmarks.
function Get-SystemRepairEventData {
    param($Event)
    $data = @{}
    $xml = [xml]$Event.ToXml()
    foreach ($item in @($xml.Event.EventData.Data)) {
        if ($item.Name) { $data[[string]$item.Name] = [string]$item.'#text' }
    }
    return $data
}

function Get-SystemRepairDiagnosticEvents {
    param([string]$LogName = 'System', [string]$ProviderName, [int[]]$Ids, [int]$Limit = 100)
    $filter = @{ LogName=$LogName; StartTime=(Get-Date).AddDays(-$DiagnosticDaysBack) }
    if ($ProviderName) { $filter.ProviderName = $ProviderName }
    if ($Ids) { $filter.Id = $Ids }
    try {
        $events = @(Get-WinEvent -FilterHashtable $filter -MaxEvents $Limit -ErrorAction Stop)
        [pscustomobject]@{ Status='Collected'; Limit=$Limit; PossiblyTruncated=($events.Count -eq $Limit); Events=$events; Error=$null }
    } catch {
        $state = if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { 'NoEvents' } else { 'Unavailable' }
        [pscustomobject]@{ Status=$state; Limit=$Limit; PossiblyTruncated=$false; Events=@(); Error=if ($state -eq 'Unavailable') { $_.Exception.Message } else { $null } }
    }
}

function Add-SystemRepairDiagnostic {
    param([string]$Name, [scriptblock]$Collect)
    try {
        $data = & $Collect
        $script:ObservationDiagnostics[$Name] = [ordered]@{ Status='Collected'; Data=$data; Error=$null }
        Add-DetailedResult -Step $Name -Status 'Info' -Message 'Observation-only diagnostics collected; measurements are not automatic repair triggers.' -Data $data
    } catch {
        $script:ObservationDiagnostics[$Name] = [ordered]@{ Status='Unavailable'; Data=$null; Error=$_.Exception.Message }
        Add-DetailedResult -Step $Name -Status 'Warning' -Message ('Diagnostics unavailable: ' + $_.Exception.Message)
        Write-Log "$Name unavailable: $($_.Exception.Message)" 'WARN'
    }
}

function Invoke-SystemRepairObservationDiagnostics {
    $script:ObservationDiagnostics = [ordered]@{
        CollectedAt=(Get-Date).ToUniversalTime().ToString('o')
        Context='Before maintenance repairs and cleanup; a short sample cannot establish sustained slowness.'
        DaysBack=$DiagnosticDaysBack
    }
    Add-SystemRepairDiagnostic -Name 'PerformanceSample' -Collect {
        # Independent counter paths permit partial results, including localized hosts.
        $paths = @('\Processor(_Total)\% Processor Time','\Processor(_Total)\% DPC Time','\Processor(_Total)\% Interrupt Time',
            '\Processor Information(_Total)\% Processor Performance','\System\Processor Queue Length',
            '\Memory\Available MBytes','\Memory\Pages/sec','\Memory\% Committed Bytes In Use',
            '\PhysicalDisk(_Total)\Avg. Disk sec/Read','\PhysicalDisk(_Total)\Avg. Disk sec/Write','\PhysicalDisk(_Total)\Avg. Disk Queue Length',
            '\Process(*)\% Processor Time','\Process(*)\ID Process')
        $counterErrors = @()
        $sets = @(Get-Counter -Counter $paths -SampleInterval 1 -MaxSamples $PerformanceSampleSeconds -ErrorAction SilentlyContinue -ErrorVariable counterErrors)
        $good = @($sets | ForEach-Object { $_.CounterSamples } | Where-Object { $_.Status -eq 0 })
        $metrics = @($good | Where-Object { $_.Path -notmatch '\\process\(' } | Group-Object Path | ForEach-Object {
            $m = $_.Group | Measure-Object CookedValue -Average -Minimum -Maximum
            [pscustomobject]@{ Counter=$_.Name; SampleCount=$_.Count; Average=[math]::Round($m.Average,4); Minimum=[math]::Round($m.Minimum,4); Maximum=[math]::Round($m.Maximum,4) }
        })
        $logical = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).NumberOfLogicalProcessors
        if ($logical -lt 1) { throw 'Logical processor count unavailable.' }
        $cpu = @($good | Where-Object { $_.Path -match '\\process\(' -and $_.Path -match '% processor time$' -and $_.InstanceName -notin @('_total','idle') } | Group-Object InstanceName | ForEach-Object {
            [pscustomobject]@{ Instance=$_.Name; MachineCpuPercent=[math]::Round((($_.Group | Measure-Object CookedValue -Average).Average / $logical),2) }
        } | Sort-Object MachineCpuPercent -Descending | Select-Object -First 10)
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $memory = @(Get-Process -ErrorAction Stop | Group-Object ProcessName | ForEach-Object {
            [pscustomobject]@{ Process=$_.Name; Count=$_.Count; PrivateMB=[math]::Round(($_.Group | Measure-Object PrivateMemorySize64 -Sum).Sum/1MB,2) }
        } | Sort-Object PrivateMB -Descending | Select-Object -First 10)
        $pages = @(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop | Select-Object Name,AllocatedBaseSize,CurrentUsage,PeakUsage)
        [ordered]@{ CounterStatus=if ($good.Count -eq 0) { 'Unavailable' } elseif ($counterErrors.Count -gt 0) { 'Partial' } else { 'Collected' }
            CounterErrors=@($counterErrors | Select-Object -First 5 | ForEach-Object { $_.Exception.Message }); SampleSeconds=$PerformanceSampleSeconds
            Metrics=$metrics; TopCpuInstances=$cpu; TopPrivateMemory=$memory; AvailableMemoryMB=[math]::Round($os.FreePhysicalMemory/1024,2); PageFiles=$pages
            Note='English performance counter names may be unavailable on localized Windows. Process instance names may be reused; CPU ranking is advisory. Disk values are seconds, not milliseconds.' }
    }
    Add-SystemRepairDiagnostic -Name 'PowerDiagnostics' -Collect {
        $scheme = @(powercfg.exe /getactivescheme 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "powercfg failed: $($scheme -join ' ')" }
        $limits = @(powercfg.exe /query SCHEME_CURRENT SUB_PROCESSOR 2>&1)
        $limitExit = $LASTEXITCODE
        $cpu = @(Get-CimInstance Win32_Processor -ErrorAction Stop | Select-Object Name,MaxClockSpeed,CurrentClockSpeed,NumberOfCores,NumberOfLogicalProcessors)
        $throttle = Get-SystemRepairDiagnosticEvents -ProviderName 'Microsoft-Windows-Kernel-Processor-Power' -Ids @(37)
        [ordered]@{ ActiveScheme=($scheme -join "`n"); ProcessorSettings=($limits -join "`n"); ProcessorSettingsExitCode=$limitExit; Processors=$cpu
            FirmwareThrottleQuery=$throttle.Status; FirmwareThrottleEvents=@($throttle.Events | Select-Object TimeCreated,Id,RecordId)
            Note='Idle downclocking is normal. Clock snapshots and power settings alone do not establish throttling.' }
    }
    Add-SystemRepairDiagnostic -Name 'HardwareEventDiagnostics' -Collect {
        $rows = @(); $queries = @()
        foreach ($provider in @('disk','storahci','stornvme','Ntfs','volmgr','Microsoft-Windows-WHEA-Logger','Microsoft-Windows-Resource-Exhaustion-Detector')) {
            $q = Get-SystemRepairDiagnosticEvents -ProviderName $provider -Limit 100
            $queries += [pscustomobject]@{ Provider=$provider; Status=$q.Status; PossiblyTruncated=$q.PossiblyTruncated; Error=$q.Error }
            $rows += @($q.Events | Where-Object { $_.Level -in @(1,2,3) } | Group-Object Id | ForEach-Object {
                [pscustomobject]@{ Provider=$provider; EventId=$_.Group[0].Id; Count=$_.Count; LatestTime=$_.Group[0].TimeCreated; Example=$_.Group[0].Message }
            })
        }
        [ordered]@{ Queries=$queries; Groups=$rows; Note='Counts reflect the bounded retrieved records; correlation is not proof of failed hardware.' }
    }
    Add-SystemRepairDiagnostic -Name 'DeviceProblemDiagnostics' -Collect {
        $devices = @(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop | Where-Object { $_.Present -ne $false })
        $drivers = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop)
        $rows = @($devices | Select-Object -First 100 | ForEach-Object {
            $device = $_; $driver = $drivers | Where-Object { $_.DeviceID -eq $device.PNPDeviceID } | Select-Object -First 1
            [pscustomobject]@{ Name=$device.Name; DeviceId=$device.PNPDeviceID; ProblemCode=$device.ConfigManagerErrorCode
                Assessment=if ($device.ConfigManagerErrorCode -eq 22) { 'Disabled; may be intentional' } else { 'Review device status; not necessarily a missing driver' }
                DriverVersion=$driver.DriverVersion; DriverDate=$driver.DriverDate; DriverProvider=$driver.DriverProviderName }
        })
        [ordered]@{ ProblemDeviceCount=$devices.Count; PossiblyTruncated=($devices.Count -gt 100); Devices=$rows }
    }
    Add-SystemRepairDiagnostic -Name 'BootStartupDiagnostics' -Collect {
        $boot = Get-SystemRepairDiagnosticEvents -LogName 'Microsoft-Windows-Diagnostics-Performance/Operational' -Ids @(100) -Limit 10
        $durations = @($boot.Events | ForEach-Object {
            $fields = Get-SystemRepairEventData $_
            [pscustomobject]@{ Time=$_.TimeCreated; BootTimeMilliseconds=$fields['BootTime']; MainPathBootMilliseconds=$fields['MainPathBootTime']; PostBootMilliseconds=$fields['BootPostBootTime'] }
        })
        $services = Get-SystemRepairDiagnosticEvents -ProviderName 'Service Control Manager' -Ids @(7000,7009,7011,7022,7023,7024,7026,7031,7034) -Limit 100
        $rows = @($services.Events | Group-Object Id | ForEach-Object { [pscustomobject]@{ EventId=$_.Group[0].Id; Count=$_.Count; LatestTime=$_.Group[0].TimeCreated; Example=$_.Group[0].Message } })
        $startup = @(Get-CimInstance Win32_StartupCommand -ErrorAction Stop | Select-Object -First 100 Name,Location,User)
        [ordered]@{ BootQueryStatus=$boot.Status; BootQueryError=$boot.Error; BootDurations=$durations; ServiceQueryStatus=$services.Status
            ServiceEventsPossiblyTruncated=$services.PossiblyTruncated; ServiceFailures=$rows; StartupEntries=$startup
            Note='Startup entries reflect the execution account visibility. No fixed boot-time rule classifies service timeouts as harmless or deletes services. Startup command lines are omitted to avoid exposing credentials.' }
    }
}

function Get-SystemRepairRegistryDefault {
    param([string]$Path)
    try {
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        [pscustomobject]@{ Status='Collected'; Value=[string]$key.GetValue(''); Error=$null }
    } catch {
        [pscustomobject]@{ Status=if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { 'NotFound' } else { 'Unavailable' }; Value=$null; Error=$_.Exception.Message }
    }
}

function Resolve-SystemRepairShellHandler {
    param([string]$RegistrationPath,[string]$ClassesRoot,[string]$Kind,[string]$CLSIDOverride)
    $registration = Get-SystemRepairRegistryDefault -Path $RegistrationPath
    $clsid = if ($CLSIDOverride) { $CLSIDOverride } else { $registration.Value }
    if ([string]::IsNullOrWhiteSpace($clsid)) { $clsid = ($RegistrationPath -split '[\\/]')[-1] }
    $status='ReviewRegistration'; $dll=$null; $signer=$null
    if ($registration.Status -eq 'Unavailable') { $status='Unavailable' }
    elseif ($clsid -match '^\{[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\}$') {
        $server = Get-SystemRepairRegistryDefault -Path ($ClassesRoot+'\CLSID\'+$clsid+'\InprocServer32')
        if ($server.Status -eq 'Unavailable') { $status='Unavailable' }
        elseif ($server.Status -eq 'NotFound') { $status='NoInProcessServerInThisView' }
        elseif ([string]::IsNullOrWhiteSpace($server.Value)) { $status='EmptyInProcessServer_Review' }
        else {
            $dll=[Environment]::ExpandEnvironmentVariables($server.Value).Trim().Trim('"')
            # Do not probe network paths or guess relative DLL search resolution.
            if ($dll -notmatch '^[A-Za-z]:\\') { $status='NonLocalOrRelativePath_NotProbed' }
            else {
                try {
                    $file=Get-Item -LiteralPath $dll -ErrorAction Stop
                    if ($file.PSIsContainer) { $status='ServerPathIsDirectory_Review' }
                    else {
                        $status='ServerFilePresent'
                        try { $signature=Get-AuthenticodeSignature -LiteralPath $dll -ErrorAction Stop; $signer=$signature.SignerCertificate.Subject } catch {}
                    }
                } catch { $status=if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { 'ServerFileMissing_Review' } else { 'ServerFileUnavailable' } }
            }
        }
    }
    [pscustomobject]@{ Kind=$Kind; RegistrationPath=$RegistrationPath; ClassesRoot=$ClassesRoot; CLSID=$clsid; ServerFile=$dll; Status=$status; Signer=$signer }
}

function Invoke-SystemRepairShellRegistrationDiagnostics {
    Add-SystemRepairDiagnostic -Name 'ShellRegistrationDiagnostics' -Collect {
        $handlers=@();$queries=@();$limit=250
        foreach ($root in @('Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes','Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Classes')) {
            foreach ($kind in @('*','Directory','Directory\Background','Drive','Folder','AllFilesystemObjects')) {
                $path=$root+'\'+$kind+'\shellex\ContextMenuHandlers'
                try {
                    $keys=@(Get-ChildItem -LiteralPath $path -ErrorAction Stop | Select-Object -First ($limit+1))
                    $queries += [pscustomobject]@{ Path=$path; Status='Collected'; PossiblyTruncated=($keys.Count -gt $limit) }
                    foreach ($key in @($keys | Select-Object -First $limit)) {
                        $handlers += Resolve-SystemRepairShellHandler -RegistrationPath $key.PSPath -ClassesRoot $root -Kind 'ContextMenu'
                    }
                } catch { $queries += [pscustomobject]@{ Path=$path; Status=if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { 'NotFound' } else { 'Unavailable' }; PossiblyTruncated=$false } }
            }
            $preview=$root+'\..\Microsoft\Windows\CurrentVersion\PreviewHandlers'
            # PreviewHandlers is outside Classes; use the corresponding registry view.
            $preview=if ($root -match 'WOW6432Node') { 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\PreviewHandlers' } else { 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\PreviewHandlers' }
            try {
                $key=Get-Item -LiteralPath $preview -ErrorAction Stop
                $names=@($key.GetValueNames() | Select-Object -First ($limit+1))
                foreach ($id in @($names | Select-Object -First $limit)) {
                    # CLSID itself can be used to resolve a server; no description required.
                    $handlers += Resolve-SystemRepairShellHandler -RegistrationPath ($root+'\CLSID\'+$id) -ClassesRoot $root -Kind 'Preview' -CLSIDOverride $id
                }
                $queries += [pscustomobject]@{ Path=$preview; Status='Collected'; PossiblyTruncated=($names.Count -gt $limit) }
            } catch { $queries += [pscustomobject]@{ Path=$preview; Status=if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { 'NotFound' } else { 'Unavailable' }; PossiblyTruncated=$false } }
            try {
                $extensions=@(Get-ChildItem -LiteralPath $root -ErrorAction Stop | Where-Object { $_.PSChildName -like '.*' } | Select-Object -First 1001)
                foreach ($extension in @($extensions | Select-Object -First 1000)) {
                    foreach ($category in @('{e357fccd-a995-4576-b01f-234630154e96}','{8895b1c6-b41f-4c1c-a562-0d564250836f}')) {
                        $path=$extension.PSPath+'\shellex\'+$category
                        $registration=Get-SystemRepairRegistryDefault -Path $path
                        if ($registration.Status -eq 'Collected') {
                            $handlers += Resolve-SystemRepairShellHandler -RegistrationPath $path -ClassesRoot $root -Kind $(if ($category -eq '{e357fccd-a995-4576-b01f-234630154e96}') { 'Thumbnail' } else { 'PreviewAssociation' })
                        } elseif ($registration.Status -eq 'Unavailable') { $queries += [pscustomobject]@{ Path=$path; Status='Unavailable'; PossiblyTruncated=$false } }
                    }
                }
                $queries += [pscustomobject]@{ Path=$root+' [file-extension associations]'; Status='Collected'; PossiblyTruncated=($extensions.Count -gt 1000) }
            } catch { $queries += [pscustomobject]@{ Path=$root+' [file-extension associations]'; Status='Unavailable'; PossiblyTruncated=$false } }
        }
        $crashes=Get-SystemRepairDiagnosticEvents -LogName 'Application' -ProviderName 'Application Error' -Ids @(1000) -Limit 200
        $correlations=@($crashes.Events | ForEach-Object {
            $data=Get-SystemRepairEventData $_
            if ($data['AppName'] -ieq 'explorer.exe') {
                $module=$data['ModuleName'];$modulePath=$data['ModulePath']
                $matches=@($handlers | Where-Object { $_.ServerFile -and (($modulePath -and $_.ServerFile -ieq $modulePath) -or ($module -and (Split-Path $_.ServerFile -Leaf) -ieq $module)) } | Select-Object -First 20 RegistrationPath,CLSID,ServerFile,Kind)
                [pscustomobject]@{ Time=$_.TimeCreated; RecordId=$_.RecordId; FaultingModule=$module; FaultingModulePath=$modulePath; ExceptionCode=$data['ExceptionCode']; CandidateHandlers=$matches }
            }
        })
        [ordered]@{ Scope='Machine registrations, native and WOW6432Node views; user overrides and ProgID/SystemFileAssociations registrations are not exhaustively covered.'
            Queries=$queries; Handlers=$handlers; CrashQueryStatus=$crashes.Status; CrashQueryError=$crashes.Error; CrashQueryPossiblyTruncated=$crashes.PossiblyTruncated
            ExplorerCrashCorrelations=$correlations; Note='Missing in-process servers may use another COM activation method. Empty CLSID descriptions are valid. Matching module filenames are candidates, not proof of causation. No registrations deleted, permissions changed, or Explorer processes stopped.' }
    }
}

function Invoke-SystemRepairReadinessDiagnostics {
    Add-SystemRepairDiagnostic -Name 'CrashDumpReadiness' -Collect {
        $key = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl' -ErrorAction Stop
        $dumpType = $key.CrashDumpEnabled
        $labels = @{0='Disabled';1='Complete';2='Kernel';3='Small';7='Automatic';10='Active'}
        $label = if ($null -eq $dumpType) { 'NotExplicitlyConfigured' } elseif ($labels.ContainsKey([int]$dumpType)) { $labels[[int]$dumpType] } else { 'UnknownValue' }
        $files = @(); $queries = @()
        $targets = @([Environment]::ExpandEnvironmentVariables([string]$key.DumpFile))
        if ($key.MinidumpDir) { $targets += [Environment]::ExpandEnvironmentVariables([string]$key.MinidumpDir) }
        foreach ($target in @($targets | Where-Object { $_ } | Select-Object -Unique)) {
            try {
                $item = Get-Item -LiteralPath $target -ErrorAction Stop
                if ($item.PSIsContainer) {
                    $files += @(Get-ChildItem -LiteralPath $target -Filter '*.dmp' -File -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 10 FullName,Length,LastWriteTime)
                } else { $files += $item | Select-Object FullName,Length,LastWriteTime }
                $queries += [pscustomobject]@{ Path=$target; Status='Collected'; Error=$null }
            } catch {
                $missing = $_.CategoryInfo.Category -eq 'ObjectNotFound'
                $queries += [pscustomobject]@{ Path=$target; Status=if ($missing) { 'NotFound' } else { 'Unavailable' }; Error=if ($missing) { $null } else { $_.Exception.Message } }
            }
        }
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $pagefiles = @(Get-CimInstance Win32_PageFileUsage -ErrorAction Stop | Select-Object Name,AllocatedBaseSize,CurrentUsage,PeakUsage)
        [ordered]@{ CrashDumpEnabled=$dumpType; DumpType=$label; AutoReboot=$key.AutoReboot; LogEvent=$key.LogEvent
            DumpFile=[string]$key.DumpFile; MinidumpDirectory=[string]$key.MinidumpDir; DedicatedDumpFile=[string]$key.DedicatedDumpFile
            AutomaticManagedPagefile=$cs.AutomaticManagedPagefile; Pagefiles=$pagefiles; DumpPathQueries=$queries; ExistingDumpFiles=$files
            Assessment=if ($dumpType -eq 0 -and $null -ne $dumpType) { 'Crash dumps disabled; review for reboot investigation' } else { 'Configuration recorded; dump creation not verified' }
            Note='Configuration alone cannot guarantee a dump. Dump files are not opened, copied or deleted; pending processing and frozen rollback can affect evidence retention.' }
    }
    Add-SystemRepairDiagnostic -Name 'MemoryDiagnosticHistory' -Collect {
        $history = Get-SystemRepairDiagnosticEvents -ProviderName 'Microsoft-Windows-MemoryDiagnostics-Results' -Limit 20
        $scheduler = Get-SystemRepairDiagnosticEvents -ProviderName 'Microsoft-Windows-MemoryDiagnostics-Schedule' -Limit 20
        # Query only: never change bootsequence or launch mdsched.
        $bootOutput = @(bcdedit.exe /enum '{bootmgr}' 2>&1)
        $bootExit = $LASTEXITCODE
        $pending = if ($bootExit -eq 0) { [bool](($bootOutput -join "`n") -match '(?i)\{memdiag\}') } else { $null }
        [ordered]@{ ResultQueryStatus=$history.Status; ResultQueryError=$history.Error; Results=@($history.Events | Select-Object TimeCreated,Id,RecordId,Message)
            ResultsPossiblyTruncated=$history.PossiblyTruncated; ScheduleQueryStatus=$scheduler.Status; ScheduleQueryError=$scheduler.Error
            ScheduleEvents=@($scheduler.Events | Select-Object TimeCreated,Id,RecordId,Message)
            BootQueryStatus=if ($bootExit -eq 0) { 'Collected' } else { 'Unavailable' }; BootQueryExitCode=$bootExit; MemoryDiagnosticBootEntryReferenced=$pending
            Note='A boot manager reference is evidence to review, not proof a test will run. No results means no retained test evidence, not a passed RAM test. No test scheduled and no boot configuration changed.' }
    }
    Add-SystemRepairDiagnostic -Name 'UpdateServiceConfiguration' -Collect {
        $rows = @()
        # Expectations are for the post-09 frozen closeout, not the thawed update window.
        foreach ($name in @('wuauserv','UsoSvc','BITS','WaaSMedicSvc')) {
            try {
                $service = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction Stop
                if (-not $service) {
                    $rows += [pscustomobject]@{ Name=$name; QueryStatus='NotInstalled'; StartMode=$null; State=$null; ExpectedAfterCloseout=if ($name -eq 'WaaSMedicSvc') { 'ReportOnly' } else { 'Disabled' }; Comparison='NotApplicable'; Error=$null }
                    continue
                }
                $comparison = if ($name -eq 'WaaSMedicSvc') { 'ReportOnly' } elseif ($service.StartMode -eq 'Disabled') { 'MatchesCloseoutExpectation' } else { 'EnabledForUpdatesOrDiffersFromCloseout' }
                $rows += [pscustomobject]@{ Name=$name; QueryStatus='Collected'; StartMode=$service.StartMode; State=$service.State
                    ExpectedAfterCloseout=if ($name -eq 'WaaSMedicSvc') { 'ReportOnly' } else { 'Disabled' }; Comparison=$comparison; Error=$null }
            } catch {
                $rows += [pscustomobject]@{ Name=$name; QueryStatus='Unavailable'; StartMode=$null; State=$null; ExpectedAfterCloseout=if ($name -eq 'WaaSMedicSvc') { 'ReportOnly' } else { 'Disabled' }; Comparison='Unknown'; Error=$_.Exception.Message }
            }
        }
        $changes = Get-SystemRepairDiagnosticEvents -ProviderName 'Service Control Manager' -Ids @(7040) -Limit 500
        $relevant = @($changes.Events | ForEach-Object {
            $d = Get-SystemRepairEventData $_
            if ($d['param4'] -in @('wuauserv','UsoSvc','BITS','WaaSMedicSvc')) {
                [pscustomobject]@{ Time=$_.TimeCreated; RecordId=$_.RecordId; Service=$d['param4']; PreviousStartType=$d['param2']; NewStartType=$d['param3'] }
            }
        })
        $freeze = Get-SystemRepairDeepFreezeState
        [ordered]@{ DeepFreezeState=$freeze.State; Services=$rows; StartupChangeQueryStatus=$changes.Status; StartupChangeError=$changes.Error
            StartupChangeQueryPossiblyTruncated=$changes.PossiblyTruncated; RecentStartupChanges=$relevant
            Note='08 normally runs before 09 disables services. Enabled services during thawed maintenance are expected and are not an automatic fault. Comparison is against the post-09 closeout only. 7040 records the change, not the API caller. No service settings changed.' }
    }
}

function Invoke-SystemRepairRebootInvestigation {
    Add-SystemRepairDiagnostic -Name 'RebootInvestigation' -Collect {
        $q = Get-SystemRepairDiagnosticEvents -ProviderName 'User32' -Ids @(1074) -Limit 100
        $requests = @($q.Events | ForEach-Object {
            $d = Get-SystemRepairEventData $_
            [pscustomobject]@{ Time=$_.TimeCreated; RecordId=$_.RecordId; InitiatingProcess=$d['param1']; Computer=$d['param2']; Reason=$d['param3']; ReasonCode=$d['param4']; ShutdownType=$d['param5']; Account=$d['param7'] }
        })
        $unplanned = Get-SystemRepairDiagnosticEvents -Ids @(41,6008,1001) -Limit 100
        $crashes = @($unplanned.Events | Where-Object { ($_.Id -eq 41 -and $_.ProviderName -eq 'Microsoft-Windows-Kernel-Power') -or ($_.Id -eq 6008 -and $_.ProviderName -eq 'EventLog') -or ($_.Id -eq 1001 -and $_.ProviderName -in @('Microsoft-Windows-WER-SystemErrorReporting','BugCheck')) } | Select-Object TimeCreated,Id,ProviderName,RecordId,Message)
        [ordered]@{ PlannedRequestQueryStatus=$q.Status; PlannedRequestError=$q.Error; PlannedRequests=$requests; PlannedRequestsPossiblyTruncated=$q.PossiblyTruncated
            UnplannedQueryStatus=$unplanned.Status; UnplannedQueryError=$unplanned.Error; UnplannedEvents=$crashes; UnplannedEventsPossiblyTruncated=$unplanned.PossiblyTruncated
            Note='1074 identifies the requesting process, not necessarily its original trigger. 41/6008 do not establish root cause and can be recorded at the following boot. Missing records do not prove no reboot occurred; frozen rollback or retention can remove evidence. No events are cleared.' }
    }
}

function Invoke-EventLogSummary {
    Write-Log "Collecting recent system health events..." 'INFO'

    try {
        $recentUnexpected = Get-WinEvent -FilterHashtable @{
            LogName = 'System'
            Id      = 41, 6008
            StartTime = (Get-Date).AddDays(-7)
        } -ErrorAction Stop

        $count = @($recentUnexpected).Count

        Add-DetailedResult -Step 'EventLogSummary' -Status 'Info' -Message 'Collected recent unexpected shutdown events.' -Data @{
            UnexpectedShutdownCount = $count
        }

        if ($recentUnexpected) {
            Warn-Step -Name 'EventLogSummary' -Reason "Recent unexpected shutdown events found: $count"
        }
    }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
            Write-Log 'No unexpected shutdown events found in the last seven days.' 'INFO'
            Add-DetailedResult -Step 'EventLogSummary' -Status 'Info' -Message 'No recent unexpected shutdown events.' -Data @{
                UnexpectedShutdownCount = 0
            }
            return
        }

        $eventLogError = $_.Exception.Message
        Warn-Step -Name 'EventLogSummary' -Reason $eventLogError

        if ($eventLogError -match 'RPC server is unavailable|0x800706BA|1722') {
            $rpcStatus = if ($script:Summary.RpcDiagnosticsStatus) { $script:Summary.RpcDiagnosticsStatus } else { 'RpcDiagnosticsNotRunOrNoStatusAvailable' }
            $clientSide = if ($null -ne $script:Summary.RpcClientSideIssueDetected) { $script:Summary.RpcClientSideIssueDetected } else { $false }
            $remoteSide = if ($null -ne $script:Summary.RpcRemoteSideIssueDetected) { $script:Summary.RpcRemoteSideIssueDetected } else { $false }

            $classification = if ($clientSide) {
                'LOCAL_CLIENT_OR_LOCAL_SERVICE_PROBLEM'
            }
            elseif ($remoteSide) {
                'REMOTE_ENDPOINT_OR_NETWORK_PROBLEM'
            }
            elseif ($rpcStatus -eq 'NoRpcIssueDetectedByBasicChecks') {
                'EVENTLOG_PROVIDER_OR_QUERY_SPECIFIC_PROBLEM'
            }
            else {
                'UNCLASSIFIED_RPC_FAILURE_REVIEW_RPC_DIAGNOSTICS'
            }

            Write-Log "RPC_EVENTLOGSUMMARY_CLASSIFICATION|Classification=$classification|RpcDiagnosticsStatus=$rpcStatus|ClientSideIssue=$clientSide|RemoteOrNetworkIssue=$remoteSide|OriginalError=$(Convert-RpcSafeString $eventLogError)" 'WARN'
            Add-Note "EventLogSummary hit RPC unavailable. Classification: $classification. RPC diagnostics status: $rpcStatus."
        }
    }
}

function Invoke-EventLogClear {
    Write-Log "Clearing classic event logs..." 'WARN'
    wevtutil el | ForEach-Object {
        try {
            wevtutil cl $_ 2>$null
        }
        catch {
        }
    }
    Add-RepairAttempt 'Event log clear'
    Add-DetailedResult -Step 'EventLogClear' -Status 'Info' -Message 'Event log clear attempted.'
}

function Invoke-DiskSpaceCheck {
    $drive = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
    if ($drive) {
        $freeGB = [math]::Round($drive.FreeSpace / 1GB, 2)
        $sizeGB = [math]::Round($drive.Size / 1GB, 2)
        Write-Log "System drive free space: $freeGB GB of $sizeGB GB" 'INFO'

        $usedPercent = if ([double]$drive.Size -gt 0) { 100.0 * ([double]$drive.Size - [double]$drive.FreeSpace) / [double]$drive.Size } else { $null }
        $exceeded = $null -ne $usedPercent -and $usedPercent -gt $DiskWarningPercent
        Add-DetailedResult -Step 'DiskSpaceCheck' -Status 'Info' -Message 'Disk space checked.' -Data @{
            FreeGB  = $freeGB
            TotalGB = $sizeGB
            UsedPercent = $usedPercent
            WarningThresholdPercent = $DiskWarningPercent
            ThresholdExceeded = [bool]$exceeded
        }

        if ($exceeded) {
            Warn-Step -Name 'DiskSpaceCheck' -Reason ("DISK_USAGE_THRESHOLD|Drive={0}|UsedPercent={1:N2}|ThresholdPercent={2}|ThresholdExceeded=True" -f $drive.DeviceID,$usedPercent,$DiskWarningPercent)
        }
        if ($freeGB -lt 10) {
            Warn-Step -Name 'DiskSpaceCheck' -Reason "Low free space on system drive: $freeGB GB"
        }
    }
}

function Invoke-DefenderStatusCheck {
    try {
        $status = Get-MpComputerStatus -ErrorAction Stop
        Write-Log "Defender Antivirus Enabled: $($status.AntivirusEnabled)" 'INFO'
        Write-Log "Defender RealTime Protection Enabled: $($status.RealTimeProtectionEnabled)" 'INFO'

        Add-DetailedResult -Step 'DefenderStatusCheck' -Status 'Info' -Message 'Defender status checked.' -Data @{
            AntivirusEnabled          = $status.AntivirusEnabled
            RealTimeProtectionEnabled = $status.RealTimeProtectionEnabled
        }
    }
    catch {
        Warn-Step -Name 'DefenderStatusCheck' -Reason $_.Exception.Message
    }
}

function Invoke-RebootIfNeeded {
    param(
        [int]$DelaySeconds = 60
    )

    $comment = 'Restarting after automated system repair operations.'

    $args = @(
        '/r'
        '/t', $DelaySeconds.ToString()
        '/d', 'p:2:17'
        '/c', "`"$comment`""
        '/f'
    )

    Write-Log "Issuing reboot command: shutdown.exe $($args -join ' ')" 'WARN'
    & "$env:SystemRoot\System32\shutdown.exe" @args

    if ($LASTEXITCODE -ne 0) {
        throw "shutdown.exe returned exit code $LASTEXITCODE"
    }

    $script:RebootInitiated = $true
    Add-DetailedResult -Step 'AutoReboot' -Status 'Info' -Message 'Automatic reboot command issued.' -Data @{
        DelaySeconds = $DelaySeconds
    }
}

function Show-Summary {
    $script:Summary.EndTime = Get-Date

    Write-Log "---------------- Summary ----------------" 'INFO'
    Write-Log "Computer Name: $($script:Summary.ComputerName)" 'INFO'
    Write-Log "Start Time: $($script:Summary.StartTime)" 'INFO'
    Write-Log "End Time:   $($script:Summary.EndTime)" 'INFO'
    Write-Log "YAML Log:   $($script:YamlLogPath)" 'INFO'
    Write-Log "Succeeded:  $($script:Summary.StepsSucceeded)" 'INFO'
    Write-Log "Failed:     $($script:Summary.StepsFailed)" 'INFO'
    Write-Log "Warnings:   $($script:Summary.Warnings)" 'INFO'
    Write-Log "Pending Reboot Detected: $($script:Summary.PendingRebootDetected)" 'INFO'
    Write-Log "Reboot Required: $($script:Summary.RebootRequired)" 'INFO'
    Write-Log "Disk assessment: $($script:Summary.DiskScanStatus)" 'INFO'
    Write-Log "DISM assessment: $script:Dism412" 'INFO'
    Write-Log "SFC assessment: $script:SfcState" 'INFO' 
    Write-Log "SFC Repair Attempted: $($script:Summary.SfcRepairAttempted)" 'INFO'
    Write-Log "SFC Repair Succeeded: $($script:Summary.SfcRepairSucceeded)" 'INFO'
    Write-Log "CBS Corrupt File Count: $($script:Summary.CbsCorruptFileCount)" 'INFO'
    Write-Log "CBS Corruption Extract: $($script:Summary.CbsCorruptionExtractPath)" 'INFO'
    Write-Log "CBS Driver Corruption Detected: $($script:Summary.CbsDriverCorruptionDetected)" 'INFO'
    Write-Log "CBS Driver Corruption Remaining: $($script:Summary.CbsDriverCorruptionRemaining)" 'INFO'
    Write-Log "CBS Corrupt Driver Files: $((($script:Summary.CbsCorruptDriverFiles | Select-Object -Unique) -join ','))" 'INFO'
    Write-Log "HPIA Driver Repair Attempted: $($script:Summary.HpDriverRepairAttempted)" 'INFO'
    Write-Log "HPIA Driver Repair Succeeded: $($script:Summary.HpDriverRepairSucceeded)" 'INFO'
    Write-Log "HPIA Path: $($script:Summary.HpImageAssistantPath)" 'INFO'
    Write-Log "WMI assessment: $script:WmiState" 'INFO' 
    Write-Log "Storage Health Warnings: $($script:Summary.StorageHealthWarnings)" 'INFO'
    Write-Log "Storage Failure Predicted: $($script:Summary.StorageFailurePredicted)" 'INFO'
    Write-Log "Storage Wear Over 50 Percent Detected: $($script:Summary.StorageWearOver50Detected)" 'INFO'
    Write-Log "Explorer Hang Count: $($script:Summary.ExplorerHangCount)" 'INFO'
    Write-Log "Explorer Crash Count: $($script:Summary.ExplorerCrashCount)" 'INFO'
    Write-Log "Explorer Instability Detected: $($script:Summary.ExplorerInstabilityDetected)" 'INFO'
    Write-Log "Non-Microsoft Shell Extension Count: $($script:Summary.NonMicrosoftShellExtensionCount)" 'INFO'
    Write-Log "Broken Network Path Count: $($script:Summary.BrokenNetworkPathCount)" 'INFO'
    Write-Log "RPC Client-Side Issue Detected: $($script:Summary.RpcClientSideIssueDetected)" 'INFO'
    Write-Log "RPC Remote/Network Issue Detected: $($script:Summary.RpcRemoteSideIssueDetected)" 'INFO'
    Write-Log "RPC Diagnostics Status: $($script:Summary.RpcDiagnosticsStatus)" 'INFO'
    Write-Log "RPC Classification Hint: Review RPC_ROOT_CAUSE_ASSESSMENT and RPC_EVENTLOGSUMMARY_CLASSIFICATION markers above for local-vs-remote determination." 'INFO'

    if ($script:Summary.RepairsAttempted.Count -gt 0) {
        Write-Log "Repairs Attempted:" 'INFO'
        foreach ($repair in $script:Summary.RepairsAttempted) {
            Write-Log " - $repair" 'INFO'
        }
    }

    if ($script:Summary.Notes.Count -gt 0) {
        Write-Log "Notes:" 'INFO'
        foreach ($note in $script:Summary.Notes) {
            Write-Log " - $note" 'INFO'
        }
    }
}



function Invoke-RollbackRetentionCleanup {
    [CmdletBinding()]
    param(
        [string]$RollbackRoot = 'C:\Scripts\Rollback',
        [ValidateRange(1,365)]
        [int]$RetentionDays = 7
    )

    Write-Log "Checking updater rollback folders in $RollbackRoot for items older than $RetentionDays day(s)..." 'INFO'

    if (-not (Test-Path -LiteralPath $RollbackRoot -PathType Container)) {
        Write-Log "Rollback directory does not exist: $RollbackRoot" 'INFO'
        Add-DetailedResult -Step 'RollbackRetentionCleanup' -Status 'Info' -Message 'Rollback directory does not exist.' -Data @{
            RollbackRoot  = $RollbackRoot
            RetentionDays = $RetentionDays
            DeletedCount  = 0
            FailedCount   = 0
        }
        return
    }

    $cutoff = (Get-Date).AddDays(-$RetentionDays)

    $oldFolders = @(
        Get-ChildItem -LiteralPath $RollbackRoot -Directory -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff } |
        Sort-Object LastWriteTime
    )

    $deleted = @()
    $failed  = @()

    if ($oldFolders.Count -eq 0) {
        Write-Log "No rollback folders older than $RetentionDays day(s) were found." 'INFO'
    }

    foreach ($folder in $oldFolders) {
        try {
            $folderPath = $folder.FullName

            # Safety: only direct children of C:\Scripts\Rollback may be removed.
            if ($folder.Parent.FullName.TrimEnd('\') -ine $RollbackRoot.TrimEnd('\')) {
                throw "Safety check blocked rollback cleanup outside the expected root: $folderPath"
            }

            Write-Log "Checking rollback folder older than $RetentionDays day(s): $folderPath | LastWriteTime=$($folder.LastWriteTime)" 'INFO'
            $null = Assert-PlainDirectoryTree -Path $folderPath
            Remove-CheckedDirectoryTree -Path $folderPath

            if (Test-Path -LiteralPath $folderPath) {
                throw 'Folder still exists after deletion attempt.'
            }

            $deleted += $folderPath
            Write-Log "Deleted expired rollback folder: $folderPath" 'OK'
        }
        catch {
            $message = "Failed to delete rollback folder $($folder.FullName): $($_.Exception.Message)"
            $failed += $message
            Write-Log $message 'WARN'
        }
    }

    Add-DetailedResult -Step 'RollbackRetentionCleanup' -Status $(if ($failed.Count -gt 0) { 'Warning' } else { 'Info' }) -Message 'Rollback retention cleanup completed.' -Data @{
        RollbackRoot   = $RollbackRoot
        RetentionDays  = $RetentionDays
        Cutoff         = $cutoff
        Candidates     = $oldFolders.Count
        DeletedCount   = $deleted.Count
        FailedCount    = $failed.Count
        DeletedFolders = ($deleted -join '; ')
        Errors         = ($failed -join '; ')
    }

    if ($failed.Count -eq 0) {
        Write-Log "Rollback retention cleanup completed successfully. Deleted: $($deleted.Count)." 'OK'
    }
}

function Remove-WindowsOldFolder {
    [CmdletBinding()]
    param(
        [string]$Path = 'C:\Windows.old'
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Log "$Path does not exist. No Windows.old cleanup required." 'INFO'
        Add-DetailedResult -Step 'WindowsOldCleanup' -Status 'Info' -Message 'Windows.old does not exist.' -Data @{
            Path    = $Path
            Deleted = $false
            Existed = $false
        }
        return
    }

    if (-not $AllowWindowsOldCleanup) {
        Add-DetailedResult -Step 'WindowsOldCleanup' -Status 'Skipped' -Message 'Windows.old retained for rollback. Explicit cleanup permission is required.'
        Write-Log 'Retaining Windows.old for rollback.' 'INFO'
        return
    }
    if ($Path -ine 'C:\Windows.old' -or $script:Summary.StepsFailed -or $script:Summary.RebootRequired -or
        $script:Summary.DismCorruptionDetected -or $script:Summary.SfcIntegrityViolations) {
        throw 'Windows.old retained due to an unsafe path, repair or restart state.'
    }
    $restart = Get-PendingRebootState
    if ($true -ne $restart.AssessmentComplete -or $false -ne $restart.AnyPendingReboot) { throw 'Windows.old retained pending restart verification.' }
    Assert-UpdateResetSafe
    $null = Assert-PlainDirectoryTree -Path $Path
    Write-Log "Preparing explicitly requested cleanup of $Path." 'INFO' 

    $sizeBefore = Get-FolderSizeBytesSafe -Path $Path
    $errors = @()

    try {
        # Windows.old can contain TrustedInstaller-owned content. Take ownership
        # and grant SYSTEM full control before using the native directory remover.
        $takeownOutput = & "$env:SystemRoot\System32\takeown.exe" /F $Path /A /R /D Y 2>&1
        if ($LASTEXITCODE -ne 0) {
            $errors += "takeown exit code $LASTEXITCODE"
            Write-Log "takeown returned exit code $LASTEXITCODE while preparing Windows.old cleanup." 'WARN'
        }

        $icaclsOutput = & "$env:SystemRoot\System32\icacls.exe" $Path /grant '*S-1-5-18:(OI)(CI)F' /T /C /Q 2>&1
        if ($LASTEXITCODE -ne 0) {
            $errors += "icacls exit code $LASTEXITCODE"
            Write-Log "icacls returned exit code $LASTEXITCODE while preparing Windows.old cleanup." 'WARN'
        }

        if ($errors.Count) { throw ($errors -join ' | ') }
        & "$env:SystemRoot\System32\attrib.exe" -R -S -H "$Path\*" /S /D 2>&1 | Out-Null

        # rd.exe is significantly more reliable than Remove-Item for very large
        # Windows.old trees and long legacy paths.
        $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'
        & $cmd /d /c "rd /s /q `"$Path`"" 2>&1 | Out-Null

        if (Test-Path -LiteralPath $Path) {
            # Final PowerShell fallback.
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
        }

        $deleted = -not (Test-Path -LiteralPath $Path)

        if ($deleted) {
            Write-Log "Windows.old was deleted successfully: $Path" 'OK'
            Add-DetailedResult -Step 'WindowsOldCleanup' -Status 'Info' -Message 'Windows.old deleted successfully.' -Data @{
                Path             = $Path
                Existed          = $true
                Deleted          = $true
                SizeBeforeBytes  = $sizeBefore
                PreparationNotes = ($errors -join '; ')
            }
        }
        else {
            $message = "Windows.old still exists after forced cleanup attempts: $Path"
            Write-Log $message 'WARN'
            Add-DetailedResult -Step 'WindowsOldCleanup' -Status 'Warning' -Message $message -Data @{
                Path             = $Path
                Existed          = $true
                Deleted          = $false
                SizeBeforeBytes  = $sizeBefore
                PreparationNotes = ($errors -join '; ')
            }
        }
    }
    catch {
        $message = "Windows.old cleanup failed: $($_.Exception.Message)"
        Write-Log $message 'WARN'
        Add-DetailedResult -Step 'WindowsOldCleanup' -Status 'Warning' -Message $message -Data @{
            Path            = $Path
            Existed         = $true
            Deleted         = $false
            SizeBeforeBytes = $sizeBefore
        }
    }
}


function Invoke-MaintenanceTelemetryRotation {
    [CmdletBinding()]
    param(
        [string]$TelemetryPath = 'C:\Logs\Maintenance-Telemetry.ndjson',
        [ValidateRange(5,1024)][int]$MaximumSizeMB = 25
    )

    if (-not (Test-Path -LiteralPath $TelemetryPath -PathType Leaf)) {
        Write-Log "Maintenance telemetry file does not exist yet; rotation is not required: $TelemetryPath" 'INFO'
        return
    }

    $telemetryItem = Get-Item -LiteralPath $TelemetryPath -Force -ErrorAction Stop
    $maximumBytes = [int64]$MaximumSizeMB * 1MB
    if ($telemetryItem.Length -lt $maximumBytes) {
        Write-Log ("Maintenance telemetry rotation is not required. SizeMB={0}; MaximumSizeMB={1}." -f `
            [math]::Round($telemetryItem.Length / 1MB, 2), $MaximumSizeMB) 'INFO'
        return
    }

    $rotationName = '{0}-Maintenance-Telemetry-{1}.ndjson' -f `
        $script:ComputerName, (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')
    $rotationPath = Join-Path (Split-Path -Parent $TelemetryPath) $rotationName

    try {
        # Never overwrite a previous rotation or truncate a concurrent writer's new file.
        [IO.File]::Move($TelemetryPath,$rotationPath)
        $file = [IO.File]::Open($TelemetryPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
        $file.Dispose()
        Write-Log "Rotated maintenance telemetry to $rotationPath because it reached the ${MaximumSizeMB}MB limit." 'OK'
        Add-DetailedResult -Step 'MaintenanceTelemetryRotation' -Status 'Success' -Message 'Maintenance telemetry was rotated.' -Data @{
            MaximumSizeMB = $MaximumSizeMB
            RotatedPath   = $rotationPath
            RotatedBytes  = $telemetryItem.Length
        }
    }
    catch {
        Write-Log "Maintenance telemetry rotation was deferred because the file could not be moved safely: $($_.Exception.Message)" 'WARN'
        Add-DetailedResult -Step 'MaintenanceTelemetryRotation' -Status 'Warning' -Message $_.Exception.Message -Data @{
            MaximumSizeMB = $MaximumSizeMB
            TelemetryPath = $TelemetryPath
        }
    }
}

function Invoke-LogArchiveRetention {
    [CmdletBinding()]
    param(
        [string]$LogDirectory = 'C:\Logs',
        [string]$ComputerName = $env:COMPUTERNAME
    )

    Write-Log "Starting Sunday-based log archive and retention processing in $LogDirectory" 'INFO'

    if (-not (Test-Path -LiteralPath $LogDirectory)) {
        Write-Log "Log directory does not exist: $LogDirectory" 'WARN'
        Add-DetailedResult -Step 'LogArchiveRetention' -Status 'Warning' -Message "Log directory not found: $LogDirectory"
        return
    }

    $now = Get-Date
    $thisSunday = $now.Date.AddDays(-[int]$now.DayOfWeek)
    $previousSunday = $thisSunday.AddDays(-7)
    $twoSundaysAgo = $thisSunday.AddDays(-14)

    Write-Log "This Sunday: $thisSunday" 'INFO'
    Write-Log "Previous Sunday: $previousSunday" 'INFO'
    Write-Log "Two Sundays Ago: $twoSundaysAgo" 'INFO'

    # Rotated NDJSON files are archived like other completed logs. The active
    # Maintenance-Telemetry.ndjson file is explicitly excluded below.
    $extensions = @('.log', '.yaml', '.yml', '.txt', '.ndjson')

    $allLooseLogs = Get-ChildItem -LiteralPath $LogDirectory -File -Force -ErrorAction SilentlyContinue |
        Where-Object {
            $extensions -contains $_.Extension.ToLowerInvariant() -and
            $_.FullName -ne $script:YamlLogPath -and
            $_.FullName -ne $script:PublishedTextLogPath -and
            $_.FullName -ne $script:TelemetryNdjsonPath
        }

    $logsToArchive = $allLooseLogs | Where-Object {
        $_.LastWriteTime -ge $previousSunday -and $_.LastWriteTime -lt $thisSunday
    } | Sort-Object LastWriteTime, Name

    $archiveDateText = $previousSunday.ToString('yyyy-MM-dd')
    $zipPath = Join-Path $LogDirectory ("{0}-logs-{1}.zip" -f $ComputerName, $archiveDateText)

    $archiveSummary = [ordered]@{
        ThisSunday                 = $thisSunday
        PreviousSunday             = $previousSunday
        TwoSundaysAgo              = $twoSundaysAgo
        LooseLogsFound             = @($allLooseLogs).Count
        LogsSelectedForArchive     = @($logsToArchive).Count
        ArchiveCreated             = $false
        ArchivePath                = $null
        DeletedOriginalFiles       = @()
        DeletedOldLooseLogs        = @()
        DeletedExpiredOldLogs      = @()
        DeletedExpiredZipFiles     = @()
        Errors                     = @()
    }

    if (@($logsToArchive).Count -gt 0) {
        Write-Log "Preparing archive for previous Sunday week: $zipPath" 'INFO'

        try {
            if (Test-Path -LiteralPath $zipPath) {
                Write-Log "Existing archive found for that Sunday. Removing and recreating: $zipPath" 'WARN'
                Remove-Item -LiteralPath $zipPath -Force -ErrorAction Stop
            }

            Compress-Archive -Path ($logsToArchive.FullName) -DestinationPath $zipPath -CompressionLevel Optimal -Force -ErrorAction Stop

            if (-not (Test-Path -LiteralPath $zipPath)) {
                throw 'ZIP file was not created.'
            }

            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $zip = [System.IO.Compression.ZipFile]::OpenRead($zipPath)

            try {
                $zipEntries = @($zip.Entries)
                if ($zipEntries.Count -lt 1) {
                    throw 'ZIP file was created but contains no entries.'
                }

                if ($zipEntries.Count -lt @($logsToArchive).Count) {
                    throw "ZIP file entry count ($($zipEntries.Count)) is less than expected source file count ($(@($logsToArchive).Count))."
                }
            }
            finally {
                $zip.Dispose()
            }

            $archiveSummary.ArchiveCreated = $true
            $archiveSummary.ArchivePath = $zipPath
            Write-Log "Archive created successfully: $zipPath" 'OK'

            foreach ($file in $logsToArchive) {
                try {
                    Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                    $archiveSummary.DeletedOriginalFiles += $file.FullName
                    Write-Log "Deleted archived source log: $($file.FullName)" 'OK'
                }
                catch {
                    $msg = "Failed to delete archived source file $($file.FullName): $($_.Exception.Message)"
                    $archiveSummary.Errors += $msg
                    Write-Log $msg 'WARN'
                }
            }
        }
        catch {
            $msg = "Archive creation/validation failed: $($_.Exception.Message)"
            $archiveSummary.Errors += $msg
            Write-Log $msg 'ERROR'
        }
    }
    else {
        Write-Log 'No loose log files were found for the previous Sunday-to-Saturday period.' 'INFO'
    }

    $remainingLooseLogs = Get-ChildItem -LiteralPath $LogDirectory -File -Force -ErrorAction SilentlyContinue |
        Where-Object {
            $extensions -contains $_.Extension.ToLowerInvariant() -and
            $_.FullName -ne $script:YamlLogPath -and
            $_.FullName -ne $script:PublishedTextLogPath -and
            $_.FullName -ne $script:TelemetryNdjsonPath
        }

    $oldLooseLogsToDelete = $remainingLooseLogs | Where-Object {
        $_.LastWriteTime -lt $twoSundaysAgo
    }

    foreach ($file in $oldLooseLogsToDelete) {
        try {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            $archiveSummary.DeletedOldLooseLogs += $file.FullName
            Write-Log "Deleted loose log older than two Sundays: $($file.FullName)" 'OK'
        }
        catch {
            $msg = "Failed to delete old loose log $($file.FullName): $($_.Exception.Message)"
            $archiveSummary.Errors += $msg
            Write-Log $msg 'WARN'
        }
    }

    $oldLogsDirectory = Join-Path $LogDirectory 'Old Logs'
    $expiredOldLogs = @()
    if (Test-Path -LiteralPath $oldLogsDirectory -PathType Container) {
        $expiredOldLogs = @(Get-ChildItem -LiteralPath $oldLogsDirectory -File -Force -ErrorAction SilentlyContinue |
            Where-Object {
                $extensions -contains $_.Extension.ToLowerInvariant() -and
                $_.LastWriteTime -lt $twoSundaysAgo
            })
    }

    foreach ($file in $expiredOldLogs) {
        try {
            Remove-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
            $archiveSummary.DeletedExpiredOldLogs += $file.FullName
            Write-Log "Deleted expired archived log from Old Logs: $($file.FullName)" 'OK'
        }
        catch {
            $msg = "Failed to delete expired archived log $($file.FullName): $($_.Exception.Message)"
            $archiveSummary.Errors += $msg
            Write-Log $msg 'WARN'
        }
    }

    $zipFilesToDelete = Get-ChildItem -LiteralPath $LogDirectory -File -Filter '*.zip' -Force -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Name -like "$ComputerName-logs-*.zip" -and
            $_.LastWriteTime -lt $twoSundaysAgo
        }

    foreach ($zipFile in $zipFilesToDelete) {
        try {
            Remove-Item -LiteralPath $zipFile.FullName -Force -ErrorAction Stop
            $archiveSummary.DeletedExpiredZipFiles += $zipFile.FullName
            Write-Log "Deleted ZIP archive older than two Sundays: $($zipFile.FullName)" 'OK'
        }
        catch {
            $msg = "Failed to delete expired ZIP $($zipFile.FullName): $($_.Exception.Message)"
            $archiveSummary.Errors += $msg
            Write-Log $msg 'WARN'
        }
    }

    Add-DetailedResult -Step 'LogArchiveRetention' -Status 'Info' -Message 'Sunday-based log archive and retention processing completed.' -Data @{
        ThisSunday                  = $archiveSummary.ThisSunday
        PreviousSunday              = $archiveSummary.PreviousSunday
        TwoSundaysAgo               = $archiveSummary.TwoSundaysAgo
        LooseLogsFound              = $archiveSummary.LooseLogsFound
        LogsSelectedForArchive      = $archiveSummary.LogsSelectedForArchive
        ArchiveCreated              = $archiveSummary.ArchiveCreated
        ArchivePath                 = $archiveSummary.ArchivePath
        DeletedOriginalFilesCount   = @($archiveSummary.DeletedOriginalFiles).Count
        DeletedOldLooseLogsCount    = @($archiveSummary.DeletedOldLooseLogs).Count
        DeletedExpiredOldLogsCount  = @($archiveSummary.DeletedExpiredOldLogs).Count
        DeletedExpiredZipFilesCount = @($archiveSummary.DeletedExpiredZipFiles).Count
        ErrorsCount                 = @($archiveSummary.Errors).Count
        DeletedOriginalFiles        = ($archiveSummary.DeletedOriginalFiles -join '; ')
        DeletedOldLooseLogs         = ($archiveSummary.DeletedOldLooseLogs -join '; ')
        DeletedExpiredOldLogs       = ($archiveSummary.DeletedExpiredOldLogs -join '; ')
        DeletedExpiredZipFiles      = ($archiveSummary.DeletedExpiredZipFiles -join '; ')
        Errors                      = ($archiveSummary.Errors -join '; ')
    }

    if (@($archiveSummary.Errors).Count -gt 0) {
        Warn-Step -Name 'LogArchiveRetention' -Reason ("Completed with errors: " + ($archiveSummary.Errors -join ' | '))
    }
    else {
        Write-Log 'Sunday-based log archive and retention processing completed successfully.' 'OK'
    }
}


function Get-PendingRebootReasons {
    param([AllowNull()]$State)

    $reasons = New-Object System.Collections.Generic.List[string]
    if ($null -eq $State) { return @() }

    $map = [ordered]@{
        CBServicing_RebootPending         = 'ComponentBasedServicing'
        WindowsUpdate_RebootRequired      = 'WindowsUpdate'
        SessionManager_PendingFileRename  = 'PendingFileRenameOperations'
        SessionManager_PendingFileRename2 = 'PendingFileRenameOperations2'
        UpdateExeVolatile                 = 'UpdateExeVolatile'
        PackagesPending                   = 'PackagesPending'
        WUAU_RebootRequired_COM           = 'MicrosoftUpdateSystemInfo'
    }

    foreach ($entry in $map.GetEnumerator()) {
        try {
            if ([bool]$State.($entry.Key)) { $reasons.Add([string]$entry.Value) | Out-Null }
        }
        catch {}
    }
    return @($reasons)
}

function Get-SystemDriveTelemetry {
    try {
        $drive = Get-DiskSpaceInfo -Path ($env:SystemDrive + '\')
        if ($null -eq $drive) { return $null }
        return [PSCustomObject]@{
            FreeGB  = [math]::Round(([double]$drive.FreeSpace / 1GB), 2)
            UsedGB  = [math]::Round(([double]$drive.UsedSpace / 1GB), 2)
            TotalGB = [math]::Round(([double]$drive.TotalSize / 1GB), 2)
            FreePercent = if ([double]$drive.TotalSize -gt 0) { [math]::Round((100 * [double]$drive.FreeSpace / [double]$drive.TotalSize), 2) } else { $null }
        }
    }
    catch { return $null }
}

function Get-WindowsBuildTelemetry {
    try {
        $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
        return [PSCustomObject]@{
            ProductName    = [string]$cv.ProductName
            EditionId      = [string]$cv.EditionID
            DisplayVersion = [string]$cv.DisplayVersion
            ReleaseId      = [string]$cv.ReleaseId
            CurrentBuild   = [string]$cv.CurrentBuild
            UBR            = if ($null -ne $cv.UBR) { [int]$cv.UBR } else { $null }
            Build          = if ($null -ne $cv.UBR) { '{0}.{1}' -f $cv.CurrentBuild, $cv.UBR } else { [string]$cv.CurrentBuild }
        }
    }
    catch { return $null }
}

function Get-StepTelemetry {
    param([Parameter(Mandatory)][string]$StepPattern)

    $matches = @($script:DetailedResults | Where-Object { $_.Step -like $StepPattern })
    return @($matches | ForEach-Object {
        [PSCustomObject]@{
            Timestamp = $_.Timestamp
            Step      = $_.Step
            Status    = $_.Status
            Message   = $_.Message
            Data      = $_.Data
        }
    })
}


function Get-StepSummaryTelemetry {
    param([Parameter(Mandatory)][string]$StepPattern)

    [object[]]$matches = @(
        $script:DetailedResults |
        Where-Object { $_.Step -like $StepPattern }
    )

    return @(
        foreach ($item in $matches) {
            $timestampIso = $null
            try {
                if ($item.Timestamp -is [datetime]) {
                    $timestampIso = ([datetime]$item.Timestamp).ToUniversalTime().ToString('o')
                }
                elseif ($null -ne $item.Timestamp) {
                    $timestampIso = [string]$item.Timestamp
                }
            }
            catch { $timestampIso = $null }

            $dataJson = $null
            if ($null -ne $item.Data) {
                try { $dataJson = $item.Data | ConvertTo-Json -Depth 6 -Compress }
                catch {
                    try { $dataJson = [string]$item.Data } catch { $dataJson = $null }
                }
            }

            [pscustomobject]@{
                Timestamp = $timestampIso
                Step      = [string]$item.Step
                Status    = [string]$item.Status
                Message   = [string]$item.Message
                DataJson  = $dataJson
            }
        }
    )
}

function New-SystemRepairTelemetryEvent {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode,
        [AllowNull()][string]$FailureMessage
    )

    $end = Get-Date
    $domain = $null
    try { $domain = ([System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()).Name } catch { $domain = $env:USERDNSDOMAIN }

    [string[]]$repairs = @($script:Summary.RepairsAttempted | Select-Object -Unique | ForEach-Object { [string]$_ })
    [string[]]$notes = @($script:Summary.Notes | ForEach-Object { [string]$_ })

    [object[]]$allStepSummaries = @(Get-StepSummaryTelemetry -StepPattern '*')
    [object[]]$failedSteps = @($allStepSummaries | Where-Object { $_.Status -eq 'Failed' })
    [object[]]$warningSteps = @($allStepSummaries | Where-Object { $_.Status -eq 'Warning' })
    [string[]]$failedStepNames = @($failedSteps | ForEach-Object { $_.Step } | Where-Object { $_ } | Select-Object -Unique)
    [string[]]$warningStepNames = @($warningSteps | ForEach-Object { $_.Step } | Where-Object { $_ } | Select-Object -Unique)

    $freeBefore = if ($null -ne $script:DiskSpaceBefore) { $script:DiskSpaceBefore.FreeGB } else { $null }
    $freeAfter = if ($null -ne $script:DiskSpaceAfter) { $script:DiskSpaceAfter.FreeGB } else { $null }
    $reclaimed = if ($null -ne $freeBefore -and $null -ne $freeAfter) { [math]::Round(([double]$freeAfter - [double]$freeBefore), 2) } else { $null }

    $pendingBefore = $script:PendingRebootBefore.AnyPendingReboot
    $pendingAfter = $script:PendingRebootAfter.AnyPendingReboot

    [string[]]$reasonsBefore = @($script:Summary.PendingRebootReasonsBefore | ForEach-Object { [string]$_ } | Select-Object -Unique)
    [string[]]$reasonsAfter  = @($script:Summary.PendingRebootReasonsAfter | ForEach-Object { [string]$_ } | Select-Object -Unique)
    [string[]]$newRebootReasons = @($reasonsAfter | Where-Object { $_ -notin $reasonsBefore })

    $effectiveRebootRequired = if ($script:Summary.RebootRequired) { $true } else { $pendingAfter }
    $newRebootRequirementDetected = if ($script:PendingRebootBefore.AssessmentComplete -and $script:PendingRebootAfter.AssessmentComplete) {
        [bool]((-not $pendingBefore -and $pendingAfter) -or $newRebootReasons.Count -gt 0)
    } else { $null }

    $dismRepairAttempted = [bool]$script:Attempt412
    $dismRepairStatus = if ($script:OnlineRepairPending) { 'PendingReboot' }
    elseif ($script:Dism412 -eq 'Unknown') { 'Unverified' }
    elseif ($script:Dism412 -eq 'Clear' -and $dismRepairAttempted) { 'VerifiedClearAfterAttempt' }
    elseif ($script:Dism412 -eq 'Clear') {
        'NoCorruptionDetected' 
    }
    elseif ($dismRepairAttempted) {
        'RepairAttempted'
    }
    elseif (-not $AutoRepairOnDetection) {
        'DetectedNotRepaired_AutoRepairDisabled'
    }
    else {
        'DetectedNotRepaired'
    }

    [string[]]$healthIssues = @()
    if ($script:Dism412 -eq 'Unknown') { $healthIssues += 'DISM assessment unavailable' }
    if ($script:SfcState -eq 'Unknown') { $healthIssues += 'SFC assessment unavailable' }
    if ($script:WmiState -eq 'Unknown') { $healthIssues += 'WMI assessment unavailable' }
    if (-not $script:StorageChecked) { $healthIssues += 'Storage assessment unavailable' }
    if ($script:Summary.DismCorruptionDetected) { $healthIssues += 'DISM component store corruption detected' }
    if ($script:Summary.SfcIntegrityViolations) { $healthIssues += 'SFC integrity violations detected' }
    if ($script:Summary.DiskMaintenanceDeferred) { $healthIssues += 'Disk maintenance deferred; see disk scan status and Deep Freeze state' }
    if ($script:Summary.DiskCorruptionSuspected) { $healthIssues += 'Disk corruption suspected' }
    if ($script:Summary.DiskRepairReviewRequired) { $healthIssues += 'DiskRepairReview - technician review required' }
    if ($script:Summary.WmiRepositoryInconsistent) { $healthIssues += 'WMI repository inconsistent' }
    if ($script:Summary.StorageFailurePredicted) { $healthIssues += 'Storage failure predicted' }
    if ($script:Summary.StorageHealthWarnings -gt 0) { $healthIssues += 'Storage health warning detected' }
    if ($script:Summary.ExplorerInstabilityDetected) { $healthIssues += 'Explorer instability detected' }
    if ($script:Summary.RpcClientSideIssueDetected) { $healthIssues += 'RPC client-side issue detected' }
    if ($script:Summary.RpcRemoteSideIssueDetected) { $healthIssues += 'RPC remote-side issue detected' }
    if ($pendingAfter) { $healthIssues += 'Pending reboot remains after system repair' }

    $storageHealthy = [bool](
        -not $script:Summary.StorageFailurePredicted -and
        $script:Summary.StorageHealthWarnings -eq 0 -and
        -not $script:Summary.StorageWearOver50Detected
    )
    if (-not $script:StorageChecked) { $storageHealthy = $null }
    $wmiHealthy = if ($script:WmiState -eq 'Unknown') { $null } else { $script:WmiState -eq 'Clear' }
    $windowsBuild = Get-WindowsBuildTelemetry

    [PSCustomObject][ordered]@{
        '@timestamp' = $end.ToUniversalTime().ToString('o')
        event = [ordered]@{
            kind     = 'event'
            category = @('host','configuration')
            type     = @('info')
            action   = 'system-repair'
            outcome  = if ($ExitCode -eq 0 -or $ExitCode -eq 3010) { 'success' } else { 'failure' }
            duration = [int64](($end - $script:RunStart).TotalMilliseconds * 1000000)
        }
        maintenance = [ordered]@{
            execution = [ordered]@{
                RunId           = $script:RunId
                ComputerName    = $script:ComputerName
                Domain          = $domain
                ScriptName      = $script:ScriptName
                ScriptVersion   = $script:ScriptVersion
                Status          = $Status
                ExitCode        = $ExitCode
                StartTime       = $script:RunStart.ToUniversalTime().ToString('o')
                EndTime         = $end.ToUniversalTime().ToString('o')
                DurationSeconds = [math]::Round(($end - $script:RunStart).TotalSeconds, 2)
                ErrorCount      = [int]$script:Summary.StepsFailed
                WarningCount    = [int]$script:Summary.Warnings
                FailureMessage  = $FailureMessage
                TextLogPath     = if (-not [string]::IsNullOrWhiteSpace($script:PublishedTextLogPath)) {
                    $script:PublishedTextLogPath
                }
                else {
                    $script:TextLogPath
                }
            }
            observation_diagnostics = $script:ObservationDiagnostics
            system_repair = [ordered]@{
                AutoRepairOnDetection = [bool]$AutoRepairOnDetection

                RepairSummary = [ordered]@{
                    RepairsAttemptedCount = [int]$repairs.Count
                    RepairsAttempted      = $repairs
                    StepsSucceeded        = [int]$script:Summary.StepsSucceeded
                    StepsFailed           = [int]$script:Summary.StepsFailed
                    FailedStepCount       = [int]$failedStepNames.Count
                    FailedStepNames       = $failedStepNames
                    WarningStepCount      = [int]$warningStepNames.Count
                    WarningStepNames      = $warningStepNames
                }

                RebootSummary = [ordered]@{
                    PendingBefore                = $pendingBefore
                    PendingAfter                 = $pendingAfter
                    FinalCheckComplete           = [bool]$script:FinalRebootCheckComplete
                    UnavailableChecks            = @($script:PendingRebootAfter.UnavailableChecks | Where-Object { $_ })
                    PreExistingPendingReboot     = $pendingBefore
                    EffectiveRebootRequired      = $effectiveRebootRequired
                    NewRebootRequirementDetected = $newRebootRequirementDetected
                    ReasonsBefore                = $reasonsBefore
                    ReasonsAfter                 = $reasonsAfter
                    NewReasonsAfter              = $newRebootReasons
                    RebootInitiated              = [bool]$script:RebootInitiated
                }

                HealthSummary = [ordered]@{
                    HealthIssueCount            = [int]$healthIssues.Count
                    HealthIssues                = $healthIssues
                    DismAssessment              = $script:Dism412
                    SfcAssessment               = $script:SfcState
                    WmiAssessment               = $script:WmiState
                    DismCorruptionDetected      = $script:Summary.DismCorruptionDetected
                    DismRepairAttempted         = $dismRepairAttempted
                    DismRepairStatus            = $dismRepairStatus
                    SfcIntegrityViolations      = $script:Summary.SfcIntegrityViolations
                    SfcRepairAttempted          = [bool]$script:Summary.SfcRepairAttempted
                    SfcRepairSucceeded          = [bool]$script:Summary.SfcRepairSucceeded
                    InstallerCache = $script:InstallerCacheObservation
                    AdobePatchCleanup = $script:InstallerPolicyResult
                    SundayRepairDate            = if ($SundayRepairDate) { [string]$SundayRepairDate } else { $null }
                    InitialDiskScanStatus       = [string]$script:Summary.InitialDiskScanStatus
                    SpotFixAttempted            = [bool]$script:Summary.SpotFixAttempted
                    DiskRepairReviewRequired    = [bool]$script:Summary.DiskRepairReviewRequired
                    DiskScanStatus              = [string]$script:Summary.DiskScanStatus
                    DiskMaintenanceDeferred     = [bool]$script:Summary.DiskMaintenanceDeferred
                    DeepFreezeDiskState         = [string]$script:Summary.DeepFreezeDiskState
                    AllowDiskRepair             = [bool]$AllowDiskRepair
                    ThawedMaintenanceWindowConfirmed = [bool]$ConfirmThawedMaintenanceWindow
                    DiskCorruptionSuspected     = (Get-ScanResult412)
                    WmiHealthy                  = $wmiHealthy
                    StorageHealthy              = $storageHealthy
                    ExplorerInstabilityDetected = [bool]$script:Summary.ExplorerInstabilityDetected
                    RpcClientSideIssueDetected  = [bool]$script:Summary.RpcClientSideIssueDetected
                    RpcRemoteSideIssueDetected  = [bool]$script:Summary.RpcRemoteSideIssueDetected
                }

                StepsSucceeded        = [int]$script:Summary.StepsSucceeded
                StepsFailed           = [int]$script:Summary.StepsFailed
                PendingRebootBefore   = $pendingBefore
                PendingRebootReasonsBefore = $reasonsBefore
                PendingRebootAfter    = $pendingAfter
                PendingRebootReasonsAfter = $reasonsAfter
                RebootRequired        = $effectiveRebootRequired
                RebootInitiated       = [bool]$script:RebootInitiated
                DiskCorruptionSuspected = (Get-ScanResult412)
                RepairVolumeSpotFixSucceeded = [bool]$script:Summary.RepairVolumeSpotFixSucceeded
                DismCorruptionDetected = $script:Summary.DismCorruptionDetected
                SfcIntegrityViolations = $script:Summary.SfcIntegrityViolations
                SfcRepairAttempted     = [bool]$script:Summary.SfcRepairAttempted
                SfcRepairSucceeded     = [bool]$script:Summary.SfcRepairSucceeded
                CbsCorruptFileCount    = [int]$script:Summary.CbsCorruptFileCount
                CbsDriverCorruptionDetected = [bool]$script:Summary.CbsDriverCorruptionDetected
                CbsDriverCorruptionRemaining = [bool]$script:Summary.CbsDriverCorruptionRemaining
                CbsCorruptDriverFileNames = @($script:Summary.CbsCorruptDriverFiles | ForEach-Object { [string]$_ } | Select-Object -Unique)
                HpDriverRepairAttempted = [bool]$script:Summary.HpDriverRepairAttempted
                HpDriverRepairSucceeded = [bool]$script:Summary.HpDriverRepairSucceeded
                WmiRepositoryInconsistent = $script:Summary.WmiRepositoryInconsistent
                StorageHealthWarnings = [int]$script:Summary.StorageHealthWarnings
                StorageFailurePredictionDetected = [bool]$script:Summary.StorageFailurePredicted
                StorageWearOver50Detected = [bool]$script:Summary.StorageWearOver50Detected
                ExplorerHangCount = [int]$script:Summary.ExplorerHangCount
                ExplorerCrashCount = [int]$script:Summary.ExplorerCrashCount
                ExplorerInstabilityDetected = [bool]$script:Summary.ExplorerInstabilityDetected
                NonMicrosoftShellExtensionCount = [int]$script:Summary.NonMicrosoftShellExtensionCount
                BrokenNetworkPathCount = [int]$script:Summary.BrokenNetworkPathCount
                RpcClientSideIssueDetected = [bool]$script:Summary.RpcClientSideIssueDetected
                RpcRemoteSideIssueDetected = [bool]$script:Summary.RpcRemoteSideIssueDetected
                RpcDiagnosticsStatus = [string]$script:Summary.RpcDiagnosticsStatus
                DiskSpaceBefore = $script:DiskSpaceBefore
                DiskSpaceAfter  = $script:DiskSpaceAfter
                SpaceReclaimedGB = $reclaimed
                WindowsBuildInfo = [ordered]@{
                    ProductName    = [string]$windowsBuild.ProductName
                    EditionId      = [string]$windowsBuild.EditionId
                    DisplayVersion = [string]$windowsBuild.DisplayVersion
                    CurrentBuild   = [string]$windowsBuild.CurrentBuild
                    UBR            = $windowsBuild.UBR
                    FullBuild      = [string]$windowsBuild.Build
                }
                DismStepResults = @(Get-StepSummaryTelemetry -StepPattern 'DISM*')
                SfcStepResults = @(Get-StepSummaryTelemetry -StepPattern 'SFC*')
                RepairVolumeStepResults = @(Get-StepSummaryTelemetry -StepPattern 'RepairVolume*')
                DiskUsageStepResults = @(Get-StepSummaryTelemetry -StepPattern 'DiskUsageInventory:*')
                StorageStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Storage*')
                WmiStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Wmi*')
                WindowsUpdateResetStepResults = @(Get-StepSummaryTelemetry -StepPattern 'WindowsUpdate*')
                ExplorerStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Explorer*')
                RpcStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Rpc*')
                PnrpStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Pnrp*')
                DefenderStepResults = @(Get-StepSummaryTelemetry -StepPattern 'Defender*')
                Notes = $notes
            }
        }
    }
}

function Complete-RepairStatus {
    $script:FinalRebootCheckComplete = $false
    $script:Summary.PendingRebootDetected = $null
    $script:PendingRebootAfter = $null
    $null = Invoke-Safely -Name 'PendingRebootFinalCheck' -ScriptBlock {
        $script:PendingRebootAfter = Get-PendingRebootState
        $script:Summary.PendingRebootDetected = $script:PendingRebootAfter.AnyPendingReboot
        foreach ($reason in @(Get-PendingRebootReasons -State $script:PendingRebootAfter)) {
            $script:Summary.PendingRebootReasonsAfter.Add($reason)
        }
        if ($true -ne $script:PendingRebootAfter.AssessmentComplete -or
            $script:Summary.PendingRebootDetected -isnot [bool]) {
            throw "Final reboot status incomplete. Automatic reboot withheld. $($script:PendingRebootAfter.UnavailableChecks -join ', ')"
        }
        $script:FinalRebootCheckComplete = $true
    } -WarnOnly

    if ($script:Summary.StepsFailed -gt 0) {
        $script:FinalStatus = 'Failed'
        $script:FinalExitCode = 2
        if (-not $script:FailureMessage) {
            $script:FailureMessage = @($script:DetailedResults | Where-Object { $_.Status -eq 'Failed' } |
                ForEach-Object { "$($_.Step) - $($_.Message)" } | Select-Object -Unique -First 5) -join ' | '
        }
        return
    }
    if ($script:Summary.RebootRequired -or $script:Summary.PendingRebootDetected) {
        $script:FinalStatus = 'SuccessRebootRequired'
        $script:FinalExitCode = 3010
        if ($AutoRebootIfNeeded -and $script:FinalRebootCheckComplete) {
            $protection = Get-SystemRepairDeepFreezeState
            if ($protection.State -eq 'NotInstalled' -or ($protection.State -eq 'Thawed' -and $ConfirmThawedMaintenanceWindow)) {
                Invoke-RebootIfNeeded -DelaySeconds $AutoRebootDelaySeconds
                if (-not $script:RebootInitiated) { throw 'Restart request was not confirmed.' }
                $script:FinalStatus = 'SuccessRebootInitiated'
            } else {
                Warn-Step -Name 'DeepFreezeRebootGuard' -Reason "Automatic reboot withheld. Deep Freeze state=$($protection.State)."
            }
        }
        return
    }
    $script:FinalStatus = if ($script:Summary.Warnings -gt 0) { 'SuccessWithWarnings' } else { 'Success' }
    $script:FinalExitCode = 0
}

function Set-TelemetryFailureStatus {
    param($Event)
    if (-not $script:TelemetryFailures.Count) { return }
    $message = 'Local telemetry incomplete. ' + ($script:TelemetryFailures -join ', ')
    if ($script:FinalExitCode -eq 0) {
        $script:FinalExitCode = 4
        $script:FinalStatus = 'TelemetryFailure'
        $script:FailureMessage = $message
    }
    if ($null -ne $Event) {
        $Event.maintenance.execution.Status = $script:FinalStatus
        $Event.maintenance.execution.ExitCode = $script:FinalExitCode
        $Event.maintenance.execution.FailureMessage = $script:FailureMessage
        $Event.maintenance.execution['TelemetryFailures'] = $script:TelemetryFailures.ToArray()
        if ($script:FinalExitCode -eq 4) { $Event.event.outcome = 'failure' }
    }
}

function Save-RepairSnapshot {
    param([Parameter(Mandatory)]$Event)
    $temp = $script:LatestTelemetryPath + '.' + $script:RunId + '.tmp'
    try {
        $json = ConvertTo-Json -InputObject $Event -Depth 12 -ErrorAction Stop
        [IO.File]::WriteAllText($temp, $json + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($script:LatestTelemetryPath)) {
            [IO.File]::Replace($temp,$script:LatestTelemetryPath,[System.Management.Automation.Language.NullString]::Value)
        } else {
            [IO.File]::Move($temp,$script:LatestTelemetryPath)
        }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Write-SystemRepairTelemetry {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode,
        [AllowNull()][string]$FailureMessage
    )

    if ($script:TelemetryWritten) { return }

    try {
        Ensure-LogDirectory
        $event = New-SystemRepairTelemetryEvent -Status $Status -ExitCode $ExitCode -FailureMessage $FailureMessage

        try {
            $sr = $event.maintenance.system_repair
            Write-Log ("Elastic system-repair summary: HealthIssues={0}; RepairsAttempted={1}; FailedSteps={2}; PendingRebootAfter={3}; RebootRequired={4}; SpaceReclaimedGB={5}" -f `
                $sr.HealthSummary.HealthIssueCount,
                $sr.RepairSummary.RepairsAttemptedCount,
                $sr.RepairSummary.FailedStepCount,
                $sr.RebootSummary.PendingAfter,
                $sr.RebootSummary.EffectiveRebootRequired,
                $sr.SpaceReclaimedGB) 'INFO'
        }
        catch { }
        try {
            $fs=Get-CCFilesystem410
            if (Get-Variable FsSpotAttempt410 -Scope Script -ValueOnly -ErrorAction SilentlyContinue) {
                $fs.Repair=if ($script:Summary.RepairVolumeSpotFixSucceeded) {'SpotFix verified by fresh scan'} else {'SpotFix failed or unverified'}
            }
            $fs['Trace412']=@{Steps=$script:Steps412.ToArray();Scan=$script:Summary.DiskScanStatus;Reason=$script:Policy412;Initial=$script:Initial412;Attempt=$script:Attempt412;Post=$script:Post412;Capacity4173=$script:Capacity4173}
            $side=[ordered]@{'@timestamp'=$fs.Utc;ComputerName=$env:COMPUTERNAME;EventType='endpoint.filesystem';RunId=$script:RunId;ScriptName=$script:ScriptName;ScriptVersion=$script:ScriptVersion;StartTime=$script:RunStart.ToUniversalTime().ToString('o');EndTime=$fs.Utc;Filesystem410=($fs|ConvertTo-Json -Depth 7 -Compress)}
            Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjsonPath -JsonLine ($side | ConvertTo-Json -Depth 6 -Compress)
        } catch {
            $script:TelemetryFailures.Add('Filesystem NDJSON')
            Write-Log "Filesystem telemetry failed. $($_.Exception.Message)" 'WARN'
        }

        Set-TelemetryFailureStatus -Event $event
        $saved = $false
        try { Save-RepairSnapshot -Event $event; $saved = $true }
        catch {
            $script:TelemetryFailures.Add('Latest JSON')
            Set-TelemetryFailureStatus -Event $event
            Write-Log "Latest snapshot failed. $($_.Exception.Message)" 'ERROR'
        }
        try {
            $compact = ConvertTo-Json -InputObject $event -Depth 12 -Compress -ErrorAction Stop
            Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjsonPath -JsonLine $compact
            $script:TelemetryWritten = $true
        }
        catch {
            $script:TelemetryFailures.Add('Execution NDJSON')
            Set-TelemetryFailureStatus -Event $event
            Write-Log "Execution NDJSON failed. $($_.Exception.Message)" 'ERROR'
            if ($saved) {
                try { Save-RepairSnapshot -Event $event }
                catch { Write-Log "Snapshot status refresh failed. $($_.Exception.Message)" 'ERROR' }
            }
        }
        if (-not $script:TelemetryFailures.Count) {
            Write-Log "Local telemetry written to $script:TelemetryNdjsonPath and $script:LatestTelemetryPath." 'OK'
        }
    }
    catch {
        $script:TelemetryFailures.Add('Execution telemetry')
        Set-TelemetryFailureStatus
        Write-Log "Telemetry generation failed. $($_.Exception.Message)" 'ERROR'
    }
}

# Copilot remediation is available only through the shared module when requested.
function Invoke-CopilotDisableAndRemoval {
    $copilotResult = Invoke-ComprehensiveCopilotRemoval `
        -Logger { param($Message,$Level) Write-Log $Message $Level }

    if ($copilotResult.RebootRequired) {
        $script:Summary.RebootRequired = $true
    }
    Add-RepairAttempt 'Microsoft Copilot disable and removal'
    Add-DetailedResult -Step 'CopilotDisableAndRemoval' `
        -Status $(if ($copilotResult.Failures -gt 0) { 'Warning' } else { 'Info' }) `
        -Message "Shared Microsoft Copilot removal completed with status $($copilotResult.Status)." `
        -Data @{
            ModuleVersion = $copilotResult.ModuleVersion
            Status = $copilotResult.Status
            InstalledPackagesRemoved = $copilotResult.InstalledPackagesRemoved
            ProvisionedPackagesRemoved = $copilotResult.ProvisionedPackagesRemoved
            ProcessesStopped = $copilotResult.ProcessesStopped
            TasksDisabled = $copilotResult.TasksDisabled
            UserHivesUpdated = $copilotResult.UserHivesUpdated
            OfflineUserHivesUpdated = $copilotResult.OfflineUserHivesUpdated
            ShortcutsRemoved = $copilotResult.ShortcutsRemoved
            Failures = $copilotResult.Failures
        }
}

function Invoke-DetectedComponentRepairs {
    $needsDism = $script:Dism412 -eq 'Detected'
    $needsSfc = $script:SfcState -eq 'Detected'
    if (-not ($needsDism -or $needsSfc)) { return }
    if ($script:Dism412 -eq 'Unknown' -or $script:SfcState -eq 'Unknown') {
        Warn-Step -Name 'ComponentRepair' -Reason 'Both initial assessments must complete before automatic component repair.'
        return
    }
    if ((Get-SystemRepairDeepFreezeState).State -notin @('Thawed','NotInstalled')) {
        Warn-Step -Name 'ComponentRepair' -Reason 'Cannot confirm a writable Deep Freeze state.'
        return
    }
    $priorFailures = $script:Summary.StepsFailed
    if ($needsDism) { $null = Invoke-Safely -Name 'DISMRepair' -ScriptBlock { Invoke-DismRepair } }
    if ($needsSfc -and -not $script:OnlineRepairPending -and $script:Summary.StepsFailed -eq $priorFailures) {
        $null = Invoke-Safely -Name 'SfcCbsRepairWorkflow' -ScriptBlock { Invoke-SystemFileRepairWorkflow }
        if ($AllowHpDriverRepairFromCbs -and $script:Summary.CbsDriverCorruptionRemaining -and
            $script:SfcState -eq 'Detected' -and $script:Summary.StepsFailed -eq $priorFailures -and -not $script:OnlineRepairPending) {
            $null = Invoke-Safely -Name 'Tier3HpiaDriverRemediationFromCbs' -ScriptBlock { Invoke-HpiaDriverOnlyRepairFromCbs }
        }
    }
    if ($script:OnlineRepairPending) {
        $script:Post412 = 'PendingReboot'
        Add-DetailedResult -Step 'ComponentStorePostRepairVerification' -Status 'Deferred' -Message 'Repeat verification after the requested restart.'
        return
    }
    $null = Invoke-Safely -Name 'ComponentStorePostRepairVerification' -ScriptBlock { Invoke-ComponentVerification }
    if ($script:Summary.StepsFailed -gt $priorFailures -or $script:Dism412 -eq 'Unknown' -or $script:SfcState -eq 'Unknown') {
        Write-Log 'Component repair or verification failed. Review the DISM and SFC results.' 'WARN'
        return
    }
    if ($script:Dism412 -eq 'Clear' -and $script:SfcState -eq 'Clear') {
        Write-Log 'COMPONENT_STORE_POST_REPAIR_VERIFY|Status=Clean' 'OK'
        return
    }
    Warn-Step -Name 'ComponentRepairReview' -Reason "Corruption remains after online repair (DISM=$script:Dism412, SFC=$script:SfcState). Review the DISM and CBS logs."
    return
}

function Invoke-DetectedDiskRepairs {
    if (-not $AllowDiskRepair -or (Get-ScanResult412) -ne $true) { return }
    $script:RepairVolumeSpotFixResult = $false
    $script:RepairVolumePostSpotFixScan = $null
    $null = Invoke-Safely -Name 'RepairVolumeSpotFix' -ScriptBlock {
        $script:RepairVolumeSpotFixResult = Invoke-RepairVolumeSpotFix
    }
    if ($true -ne $script:RepairVolumeSpotFixResult) { return }
    $script:Summary.RepairVolumeSpotFixSucceeded = $false
    $null = Invoke-Safely -Name 'RepairVolumePostSpotFixScan' -ScriptBlock {
        $script:RepairVolumePostSpotFixScan = Invoke-RepairVolumeScan -StepName 'RepairVolumePostSpotFixScan' -UpdateSummary
    }
    $fresh = $script:RepairVolumePostSpotFixScan
    if ($null -eq $fresh -or $null -eq $fresh.CorruptionDetected -or $null -eq (Get-ScanResult412)) {
        Warn-Step -Name 'RepairVolumePostSpotFixScan' -Reason 'No definitive result. Offline repair withheld.'
        return
    }
    if ($false -eq $fresh.CorruptionDetected -and $false -eq (Get-ScanResult412)) {
        $script:Summary.RepairVolumeSpotFixSucceeded = $true
        Write-Log 'Verified clean filesystem after SpotFix.' 'OK'
    } elseif ($true -eq $fresh.CorruptionDetected -and $true -eq (Get-ScanResult412) -and !$SundayRepairDate -and $AllowOfflineDiskRepair) {
        $null = Invoke-Safely -Name 'OfflineDiskRepair' -ScriptBlock { Invoke-RepairVolumeOfflineFix }
    } else {
        Add-DetailedResult -Step 'OfflineDiskRepair' -Status 'Skipped' -Message 'Review the post-repair evidence and offline repair permission.'
    }
}

function Invoke-SystemVolumeAssessment {
    Invoke-Safely -Name 'RepairVolumeScan' -ScriptBlock { Invoke-RepairVolumeScan } -WarnOnly | Out-Null
    $script:Summary.InitialDiskScanStatus = $script:Summary.DiskScanStatus
    if (!$SundayRepairDate) { return }
    # Use the fresh result immediately, once. A dirty bit, historical event, or
    # ScanNeeded result alone never authorizes a repair.
    if ($true -eq (Get-ScanResult412) -and $AutoRepairOnDetection -and $AllowDiskRepair) {
        Invoke-DetectedDiskRepairs
    }
    $initial = $script:Summary.InitialDiskScanStatus
    if ($initial -eq 'CorruptionDetected' -and !$script:Summary.RepairVolumeSpotFixSucceeded) {
        $reason = if (!$script:Summary.SpotFixAttempted) { 'Repair deferred after corruption was detected.' }
            elseif ($script:Summary.DiskScanStatus -eq 'CorruptionDetected' -and $true -eq $script:RepairVolumeSpotFixResult) { 'Corruption persists after SpotFix.' }
            else { 'SpotFix failed or a clean follow-up scan could not be confirmed.' }
        $script:Summary.DiskRepairReviewRequired = $true
        Warn-Step -Name 'DiskRepairReview' -Reason "$reason Technician review required. No automatic offline repair."
    } elseif ($initial -in @('Unknown','Failed','Started')) {
        $script:Summary.DiskRepairReviewRequired = $true
        Warn-Step -Name 'DiskRepairReview' -Reason 'Initial scan failed or was inconclusive. No repair attempted. Review the volume.'
    }
    Write-Log "SUNDAY_DISK_RESULT|Initial=$initial|Attempted=$($script:Summary.SpotFixAttempted)|Final=$($script:Summary.DiskScanStatus)|Verified=$($script:Summary.RepairVolumeSpotFixSucceeded)|Deferred=$($script:Summary.DiskMaintenanceDeferred)|Review=$($script:Summary.DiskRepairReviewRequired)" 'INFO'
}

# Verify the execution context before importing machine-wide modules or doing work.
try {
    if (-not (Test-IsAdministrator)) { throw 'Run Script 08 as Administrator or SYSTEM.' }
    if (-not [Environment]::Is64BitProcess) { throw 'Run Script 08 with 64-bit Windows PowerShell.' }
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
    if ($AllowCopilotRemoval) {
        Import-Module -Name 'C:\Scripts\Maintenance.Copilot.psm1' -Force -DisableNameChecking -ErrorAction Stop
    }
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory -ErrorAction Stop
}
catch {
    $script:FailureMessage = $_.Exception.Message
    $script:FinalStatus = 'Failed'
    $script:FinalExitCode = 1
    $script:Summary.StepsFailed = 1
    Write-Error -Message "Script 08 preflight failed. $script:FailureMessage" -ErrorAction Continue
    try {
        Ensure-LogDirectory
        Add-DetailedResult -Step 'Preflight' -Status 'Failed' -Message $script:FailureMessage
        $record = New-SystemRepairTelemetryEvent -Status 'Failed' -ExitCode 1 -FailureMessage $script:FailureMessage
        Save-RepairSnapshot -Event $record
        if (Get-Command -Name Write-MaintenanceTelemetryLine -CommandType Function -ErrorAction SilentlyContinue) {
            Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjsonPath -JsonLine ($record | ConvertTo-Json -Depth 12 -Compress)
        }
    } catch { Write-Warning "Preflight telemetry unavailable. $($_.Exception.Message)" }
    exit 1
}

# Initialize the active runtime log in the staging directory before any
# execution-path logging occurs. The staging path is outside all TempCleanup targets.
# Elastic only receives it after publication.
try {
    Initialize-SystemRepairLogging
}
catch {
    Write-Warning "Unable to initialize staged Script 08 logging: $($_.Exception.Message)"
    # Last-resort fallback also stays under ProgramData so Script 08 cleanup
    # cannot remove its own active log.
    $script:LogSession = $null
    $script:PublishedTextLogPath = $null
    $fallbackRoot = 'C:\ProgramData\Compton\Maintenance-Logs\Fallback'
    try {
        if (-not (Test-Path -LiteralPath $fallbackRoot)) {
            $null = New-Item -Path $fallbackRoot -ItemType Directory -Force -ErrorAction Stop
        }
        $script:TextLogPath = Join-Path $fallbackRoot ("{0}-08_System_Repair-Fallback-{1}.log" -f $script:ComputerName, $script:TimestampForFile)
        $null = New-Item -ItemType File -Path $script:TextLogPath -Force -ErrorAction Stop
        Warn-Step -Name 'LogStaging' -Reason 'Standard log initialization failed. Using the fallback text log.'
    } catch {
        $script:FailureMessage = "Unable to initialize either text log. $($_.Exception.Message)"
        $script:FinalStatus = 'Failed'
        $script:FinalExitCode = 1
        $script:Summary.StepsFailed++
        Write-Error -Message $script:FailureMessage -ErrorAction Continue
        Write-SystemRepairTelemetry -Status Failed -ExitCode 1 -FailureMessage $script:FailureMessage
        exit 1
    }
}


try {
    Ensure-LogDirectory
    $script:DiskSpaceBefore = Get-SystemDriveTelemetry
    if ($AutoRebootIfNeeded) {
        $rebootProtection = Get-SystemRepairDeepFreezeState
        if ($rebootProtection.State -notin @('NotInstalled','Thawed') -or
            ($rebootProtection.State -eq 'Thawed' -and -not $ConfirmThawedMaintenanceWindow)) {
            $AutoRebootIfNeeded = $false
            Warn-Step -Name 'DeepFreezeRebootGuard' -Reason "Script-owned automatic reboot deferred: DeepFreezeState=$($rebootProtection.State); confirmed thawed window required."
        }
    }
    Write-Log 'Initializing automated system health and repair script...' 'INFO'
    Write-Log "DISK_REPAIR_POLICY|AllowDiskRepair=$([bool]$AllowDiskRepair)|AllowOfflineDiskRepair=$([bool]$AllowOfflineDiskRepair)|ThawedWindowConfirmed=$([bool]$ConfirmThawedMaintenanceWindow)|ExternalFreezeScheduleControlled=False" 'INFO'
    if ($ConfirmThawedMaintenanceWindow) {
        Write-Log 'Administrator confirmed that the computer will remain thawed through disk maintenance, any repair reboots, and post-reboot verification. This script does not change the Deep Freeze freeze schedule or clear pre-existing boot repairs.' 'INFO'
    }
    Write-Log "Starting $($script:ScriptName) version $($script:ScriptVersion)." 'INFO'
    Write-Log "Active staged text log path: $($script:TextLogPath)" 'INFO'
    Write-Log "Dedicated staging root: $($script:DedicatedStagingRoot)" 'INFO'
    Write-Log "Completed text log publish path: $($script:PublishedTextLogPath)" 'INFO'
    if ($AutoRepairOnDetection) {
        Write-Log 'Detection-first mode is enabled. Approved repairs will run only when corresponding problems are detected.' 'INFO'
    }
    else {
        Write-Log 'Automatic repair is off. Routine cleanup, DNS flush, Action1 validation and independently requested operations still run.' 'INFO'
    }
    Write-Log "Detailed YAML log will be written to $($script:YamlLogPath)" 'INFO'

    Invoke-Safely -Name 'ObservationDiagnostics' -ScriptBlock { Invoke-SystemRepairObservationDiagnostics } -WarnOnly | Out-Null
    Invoke-Safely -Name 'ShellRegistrationDiagnostics' -ScriptBlock { Invoke-SystemRepairShellRegistrationDiagnostics } -WarnOnly | Out-Null
    Invoke-Safely -Name 'ReadinessDiagnostics' -ScriptBlock { Invoke-SystemRepairReadinessDiagnostics } -WarnOnly | Out-Null
    Invoke-Safely -Name 'RebootInvestigation' -ScriptBlock { Invoke-SystemRepairRebootInvestigation } -WarnOnly | Out-Null

    Invoke-Safely -Name 'Action1AgentValidation' -ScriptBlock { Ensure-Action1Agent } -WarnOnly | Out-Null
    Invoke-Safely -Name 'InstallerCache' -ScriptBlock { Invoke-CCInstallerMaintenance } -WarnOnly | Out-Null
    Invoke-Safely -Name 'DiskSpaceCheck' -ScriptBlock { Invoke-DiskSpaceCheck } -WarnOnly | Out-Null
    Invoke-Safely -Name 'DiskUsageInventory' -ScriptBlock { Invoke-DiskUsageInventory -TopDirectories 10 } -WarnOnly | Out-Null
    Invoke-Safely -Name 'StorageHealthCheck' -ScriptBlock { Invoke-StorageHealthCheck } -WarnOnly | Out-Null

    Invoke-Safely -Name 'PendingRebootCheck' -ScriptBlock {
        $script:PendingRebootBefore = Get-PendingRebootState
        if (-not $script:PendingRebootBefore.AssessmentComplete) {
            Warn-Step -Name 'PendingRebootCheck' -Reason "Incomplete initial reboot checks. $($script:PendingRebootBefore.UnavailableChecks -join ', ')"
        }
        foreach ($reason in @(Get-PendingRebootReasons -State $script:PendingRebootBefore)) {
            $script:Summary.PendingRebootReasonsBefore.Add($reason) | Out-Null
        }
        $script:PendingRebootBefore | Format-List | Out-String | ForEach-Object {
            $_.TrimEnd() -split "`r?`n" | Where-Object { $_.Trim() } | ForEach-Object { Write-Log $_ 'INFO' }
        }
        if ($script:PendingRebootBefore.AnyPendingReboot) { Warn-Step -Name 'PendingRebootCheck' -Reason 'A pending reboot was detected before maintenance began.' }
    } -WarnOnly | Out-Null

    Invoke-SystemVolumeAssessment
    Invoke-Safely -Name 'DISMDetection' -ScriptBlock { Invoke-DismDetection; $script:Initial412=$script:Dism412 } -WarnOnly | Out-Null
    Invoke-Safely -Name 'SFCDetection' -ScriptBlock { Invoke-SfcDetection } -WarnOnly | Out-Null
    Invoke-Safely -Name 'WmiRepositoryCheck' -ScriptBlock { Invoke-WmiCheck } -WarnOnly | Out-Null
    Invoke-Safely -Name 'DnsFlush' -ScriptBlock { Invoke-DnsFlushOnly } -WarnOnly | Out-Null
    Invoke-Safely -Name 'TempCleanup' -ScriptBlock { Invoke-TempCleanup } -WarnOnly | Out-Null
    Invoke-Safely -Name 'ScheduledTaskHealthCheck' -ScriptBlock { Invoke-ScheduledTaskHealthCheck } -WarnOnly | Out-Null
    Invoke-Safely -Name 'RpcDiagnostics' -ScriptBlock { Invoke-RpcDiagnostics } -WarnOnly | Out-Null
    Invoke-Safely -Name 'EventLogSummary' -ScriptBlock { Invoke-EventLogSummary } -WarnOnly | Out-Null
    Invoke-Safely -Name 'PnrpKeyAccessCheck' -ScriptBlock { Invoke-PnrpKeyAccessRepair } -WarnOnly | Out-Null
    Invoke-Safely -Name 'ExplorerHealthDiagnostics' -ScriptBlock { Invoke-ExplorerHealthDiagnostics } -WarnOnly | Out-Null
    Invoke-Safely -Name 'DefenderStatusCheck' -ScriptBlock { Invoke-DefenderStatusCheck } -WarnOnly | Out-Null

    if ($AutoRepairOnDetection) {
        Invoke-DetectedComponentRepairs
        if ($script:Summary.WmiRepositoryInconsistent -and $AllowWmiRepair) {
            $null = Invoke-Safely -Name 'WMIRepair' -ScriptBlock {
                if ((Get-SystemRepairDeepFreezeState).State -notin @('Thawed','NotInstalled')) { throw 'WMI repair blocked by protection state.' }
                Invoke-WmiRepair
            }
        }
        # The scheduled assessment already performed its single repair decision.
        if (!$SundayRepairDate) { Invoke-DetectedDiskRepairs }
    }

    if ($script:Summary.DiskCorruptionSuspected -and -not $AllowDiskRepair) {
        Test-SystemRepairDiskOperationAllowed -Operation SpotFix | Out-Null
    }

    if ($AllowNetworkReset) { Invoke-Safely -Name 'NetworkReset' -ScriptBlock { Invoke-NetworkReset } | Out-Null }
    if ($AllowIconCacheRebuild) { Invoke-Safely -Name 'IconCacheRebuild' -ScriptBlock { Invoke-IconCacheRebuild } | Out-Null }
    if ($AllowCopilotRemoval) { Invoke-Safely -Name 'CopilotDisableAndRemoval' -ScriptBlock { Invoke-CopilotDisableAndRemoval } -WarnOnly | Out-Null }
    if ($AllowFirewallReset) { Invoke-Safely -Name 'FirewallReset' -ScriptBlock { Invoke-FirewallReset } | Out-Null }
    if ($AllowWindowsUpdateReset) { Invoke-Safely -Name 'WindowsUpdateComponentReset' -ScriptBlock { Invoke-WindowsUpdateComponentReset } | Out-Null }
    if ($ClearEventLogs) { Invoke-Safely -Name 'EventLogClear' -ScriptBlock { Invoke-EventLogClear } -WarnOnly | Out-Null }

    Invoke-Safely -Name 'RollbackRetentionCleanup' -ScriptBlock { Invoke-RollbackRetentionCleanup -RollbackRoot 'C:\Scripts\Rollback' -RetentionDays 7 } -WarnOnly | Out-Null
    Invoke-Safely -Name 'WindowsOldCleanup' -ScriptBlock { Remove-WindowsOldFolder -Path 'C:\Windows.old' } -WarnOnly | Out-Null
    Invoke-Safely -Name 'MaintenanceTelemetryRotation' -ScriptBlock { Invoke-MaintenanceTelemetryRotation -TelemetryPath $script:TelemetryNdjsonPath -MaximumSizeMB 25 } -WarnOnly | Out-Null
    Invoke-Safely -Name 'LogArchiveRetention' -ScriptBlock { Invoke-LogArchiveRetention -LogDirectory $LogDirectory } -WarnOnly | Out-Null

    $script:DiskSpaceAfter = Get-SystemDriveTelemetry
    Complete-RepairStatus
    Show-Summary
    Write-YamlLog
}
catch {
    $script:FailureMessage = $_.Exception.Message
    $script:FinalStatus = 'Failed'
    $script:FinalExitCode = 2
    try { Fail-Step -Name 'UnhandledException' -Reason $script:FailureMessage } catch {}
    try { Show-Summary } catch {}
    try { Write-YamlLog } catch {}
}
finally {
    if ($null -eq $script:DiskSpaceAfter) { $script:DiskSpaceAfter = Get-SystemDriveTelemetry }

    # Telemetry is generated before text-log publication so all telemetry-related
    # status messages are still written to the staging log.
    Write-SystemRepairTelemetry -Status $script:FinalStatus -ExitCode $script:FinalExitCode -FailureMessage $script:FailureMessage

    # This must be the final append to the active text log. Once published into
    # C:\Logs, Elastic may open the immutable completed file immediately.
    try {
        Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
            $script:ScriptName,
            $script:FinalStatus,
            $script:FinalExitCode,
            $script:Summary.Warnings,
            $script:Summary.StepsFailed) $(if ($script:FinalExitCode -eq 0 -or $script:FinalExitCode -eq 3010) { 'SUCCESS' } else { 'ERROR' })
    }
    catch {}

    Publish-SystemRepairLog
}

exit $script:FinalExitCode
