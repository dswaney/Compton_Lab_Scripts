# TechConsoleForcePatch: 1.0.0
# ScriptVersion: 1.19.9
# Deep Freeze: check live status, and protection drivers.
# LastUpdated: 2026-12-22
#requires -Version 5.1
#requires -RunAsAdministrator
<#
.SYNOPSIS
    Creates full weekly and read-only periodic endpoint health snapshots for Elastic.

.DESCRIPTION
    -InventoryOnly refreshes operational health without changing auditing, WinRM,
    BIOS settings, update services, or software. Static/vendor inventory is reused
    from a serial-bound full-run cache with its original collection timestamps.
    New selected Windows errors are emitted as endpoint.system_error events.

    A requested full run falls back to lightweight reporting if Deep Freeze
    is frozen or uncertain. -Force never bypasses these protections.
    -VerifyPhase runs an independent Windows, Apps, Boot or Publish check.
    A policy deferral leaves counts unknown and is not a passed verification.
    Exit 0 covers completed runs, findings and expected deferrals. Check Status.
    Exit 2 indicates collector failure or incomplete verification. Exit 4
    indicates a reporting failure. Preflight exceptions terminate the script.

    Full inventory (the Sunday scheduled run, or a manual run without -InventoryOnly)
    also emits endpoint.storage.evidence rows for every fixed drive letter, large
    directories/files and Windows Installer package metadata/duplicate groups.
    The storage scan is read-only. Large-object thresholds, row caps, partial scans,
    hash coverage and collection timestamps are included for backend comparisons.
    Periodic -InventoryOnly runs threshold scans only in expanded mode and skips
    the weekly package metadata/hash audit and per-path evidence event stream.

    Collects hardware, operating system, performance, storage, security,
    networking, update, event-log, service, management-agent, and normalized
    managed-software inventory.

    Full runs can configure restricted WinRM and scoped DEMO auditing and
    write a local Autopilot CSV. BitLocker checks collect evidence only.
    Full and refresh runs append endpoint.health with fresh findings.
    Without a usable baseline, a refresh emits endpoint.health.refresh.
    Full runs emit endpoint.software records. Unreadable registry sources
    suppress removals and preserve the previous software baseline.
    Verification phases emit maintenance.update_verification separately.
    Deferred verification returns 0. Missing evidence returns 2.
    The local telemetry file records publication for agent pickup.
    Confirmation of ingestion in Elastic is a separate check.

    The script is fault-tolerant: individual collectors can fail without
    preventing the remaining endpoint snapshot from being written.

    Optional approved BIOS/driver comparisons use C:\Scripts\EndpointHealth.Baseline.json.
    Without that file the script still reports BIOS age and old-driver inventory.
    Example baseline structure:
      {
        "BIOS": [
          { "ModelRegex": "HP EliteDesk 800 G6", "ApprovedVersions": [ "S01 Ver. 02.19.00 / HPQOEM" ] }
        ],
        "Drivers": [
          { "DeviceNameRegex": "Intel.*Ethernet", "DeviceIdRegex": "VEN_8086", "MinimumVersion": "12.19.2.60" }
        ]
      }

.OUTPUTS
    C:\Logs\Maintenance-Telemetry.ndjson
    C:\Logs\14_Endpoint_Health_Inventory.latest.json
    C:\Logs\14_Endpoint_Health_Inventory.StorageEvidence.latest.json
    C:\Logs\<COMPUTERNAME>-14_Endpoint_Health_Inventory-<timestamp>.log
    C:\Logs\14A_Operational_Health.latest.json
    C:\Logs\14_Verify_<phase>.latest.json
    C:\ProgramData\Compton\Autopilot\<COMPUTERNAME>-Autopilot.csv
    C:\ProgramData\Compton\Inventory\SoftwareInventory.latest.json
    C:\ProgramData\Compton\Inventory\BIOSSettings.latest.json
    C:\ProgramData\Compton\Inventory\HPWarranty.latest.json
    C:\ProgramData\Compton\Inventory\DellWarranty.latest.json

.NOTES
    ScriptName:    14_Endpoint_Health_Inventory.ps1
    ScriptVersion: 1.19.9
    Audit scope:   Registry Success / service SetValue auditing applies only to DEMO* hosts.
                   Requires Administrator/SYSTEM and a thawed system for persistence.
                   Elastic System/Security event collection must be configured separately.
    LastUpdated:   2026-12-18
    Changes:       v1.19.9 adds installer health and registered source checks.
    Previous:      v1.19.8 protects frozen systems, checks phase evidence and telemetry
                   writes, and fixes disk, software, event, time and service reporting.
    Previous:      v1.19.2 retains publisher and WinGet match method.
    Previous:      v1.19.1 adds BIOS SoftwareElementState and motherboard Tag.
    Previous:      v1.19.0 measures local event log size and observed history without publishing additional event contents.
    Previous:      v1.18.2 reports MDM enrollment task, MFA and last script 04 decision.
    Previous:      v1.18.1 adds direct NVMe SMART health and trend counters.
    Previous:      v1.18.0 adds Intune and recovery backup evidence with SSD hardware health.
                   v1.17.2 includes installed driver versions and vendor scan packages.
    Previous:      v1.17.0 adds bounded full-run missing-update scans and timestamped script 03 application evidence.
    Previous:      v1.16.2 opens the existing global mutex with minimum rights, grants SYSTEM/admin rights on new locks, and always releases it.
    Previous:      v1.16.1 reads uninstall values via .NET to bypass registry-provider cast failures; preserves baseline on partial inventory.
    Previous:      v1.16.0 adds weekly local accounts, direct admins, non-special SMB shares, loaded-user software, runtimes and scoped portable executable inventory.
    Previous:      v1.15.1 inventories Firefox update-channel evidence for automatic software catalog matching.
    Previous:      v1.15.0 combines v1.13.5 collector/task fixes with seven-day crash diagnostics and publishes crash incidents/checkpoints after normal collection.
    Previous:      v1.13.5 publishes bounded collector exception, source-line and stack evidence in findings and collector telemetry.
    Previous:      v1.13.4 suppresses WinSAT inactivity findings while preserving actual failed executions.
    Previous:      v1.13.3 suppresses expected Sunday/on-demand task inactivity while retaining actual execution failures.
    Previous:      v1.13.2 excludes school-unused AppListBackup tasks from health findings while retaining inventory evidence.
    Previous:      v1.13.0 adds read-only console logon observations and local/share script version and SHA-256 comparison.
    Previous:      v1.12.4 includes pending rename paths, operation types and reboot evidence in finding details; existing warning severity is preserved.
    Previous:      v1.12.1 suppresses historical Sunday-only task findings outside the current run day.
    Previous:      v1.12.0 adds full-inventory per-path storage evidence and Installer package/duplicate telemetry.
    Previous:      v1.11.1 accepts active virtual adapters; inconclusive/no-link inventory is Warning with evidence, not Critical.
    Previous:      v1.11.0 adds >75% disk warnings with fresh bounded usage diagnostics in finding DetailsJson.
    Previous:      v1.10.3 reconciles Office suite inventory with verified Click-to-Run products.
    Previous:      v1.10.2 uses registry-provider-compatible Path for fixed-key audit ACL operations.
                   v1.10.1 queries numeric Registry audit policy with the Windows API.
                   v1.10.0 adds read-only periodic reporting, full-inventory cache,
                   bounded incremental Windows error telemetry and per-script overlap prevention.
                   v1.9.1 adds DEMO-485 update-service registry auditing.
                   v1.9.0 adds Dell TechDirect warranty collection with a serial-bound,
                   persistent local snapshot. HP and Dell now publish the same normalized
                   warranty fields, while Dell API credentials remain outside logs,
                   snapshots, and telemetry.
                   v1.8.5 hardens software-removal tombstones. Snapshot comparison
                   is reset safely when the snapshot belongs to another computer or
                   uses a different inventory policy, preventing false uninstall
                   events. Removed records now include removal time/reason and the
                   previous inventory RunId needed by current-state transforms.
                   v1.8.4 safely reads EventData XML without relying on the optional
                   '#text' adapter property and explicitly separates Edge/Copilot
                   installer crashpad telemetry from genuine application crashes.
                   These reports remain searchable as informational evidence but
                   cannot create automatic repair candidates.
                   v1.8.3 applies the hostname-derived HP warranty lookup stagger only
                   on Sunday fleet runs; manual runs Monday through Saturday skip the
                   delay while retaining the persistent one-time warranty snapshot.
                   v1.8.2 suppresses the expected Set-PSSessionConfiguration restart
                   warnings, performs and verifies one consolidated WinRM restart, and
                   displays collector progress plus HP warranty stagger countdowns so
                   long inventory operations do not appear to be hung.
                   v1.8.1 saves the first successful HP warranty lookup as a persistent
                   local snapshot and skips HP CMSL/WMI/network warranty collection on later
                   runs unless -ForceHPWarrantyRefresh is explicitly supplied. First-time
                   fleet lookups are distributed across a hostname-derived 60-minute window.
                   v1.8.0 inventories supported HP and Dell BIOS settings as normalized
                   name/value rows, redacts password-related values, writes a local BIOS-settings
                   snapshot, and includes the settings and installed BIOS version in Elastic telemetry.
                   v1.7.1 makes scheduled-task action, network-adapter statistics, and driver-baseline
                   collection resilient to optional properties and singleton PowerShell results.
                   v1.7.0 adds policy-driven machine and loaded-user software inventory without
                   Win32_Product, emits one endpoint.software event per tracked package, compares
                   against a protected local snapshot, emits removal tombstones, and expands system,
                   BIOS, baseboard, enclosure, monitor, audio, printer, and optical-drive inventory.
                   v1.6.0 adds HP warranty and entitlement inventory through HPCMSL, prefers HP's
                   30-day local WMI cache, deterministically staggers missing/stale lookups to protect
                   the shared public-IP rate limit, and publishes stable lifecycle fields to Elastic.
                   v1.5.1 makes WinRM configuration idempotent, records which settings required
                   correction, and restarts WinRM once whenever configuration changes are applied.
                   v1.6.1 treats CapabilityAccessManager WAL access-denied results as
                   informational inspection limitations instead of health warnings, and emits
                   repeated-detection USB driver remediation candidates for Device Manager Code 43.
                   v1.6.0 also adds deterministic SHA-256 fingerprints to health findings and
                   remediation candidates, and emits one structured remediation-candidate
                   event per stable Windows failure signature for controlled n8n workflows.
                   v1.5.1 makes WinRM configuration idempotent, records which settings required
                   correction, and restarts WinRM once whenever configuration changes are applied.
                   v1.5.0 configures domain-profile, administrator-only WinRM, saves a local
                   Autopilot hardware-hash CSV with restricted NTFS permissions, classifies
                   Windows Error Reporting event 1001 by EventName, and counts only
                   genuine application-failure types as application crashes, deduplicates repeated WER
                   records by ReportId, and reports Windows component-store failures separately. It also
                   adds structured remediation classifications for future Elastic/n8n orchestration.
                   v1.4.2 safely reads scheduled-task action and network-adapter statistic properties
                   that vary by action type, driver, and Windows build. It also preserves driver-baseline
                   rules as an array when exactly one rule is configured, preventing StrictMode Count errors.
                   v1.4.1 makes the last-Windows-update check resilient when Get-HotFix has no usable
                   InstalledOn value by falling back to successful Windows Update Agent history and then
                   the Windows Update LastSuccessTime registry value. It also records the selected source
                   and update title for Elastic troubleshooting.
                   v1.4.0 adds battery condition and wear, Windows/Office activation, time synchronization,
                   maintenance scheduled-task health, driver age and optional approved-baseline comparison,
                   gateway/DNS/network-adapter diagnostics, disk reliability/SMART detail, bugcheck and
                   unexpected-shutdown evidence, and BIOS age plus optional approved-baseline comparison.
                   v1.3.0 publishes one detailed finding for each actionable Device Manager problem,
                   including the device name/class/instance ID, manufacturer, service, Config Manager
                   problem code and description, PNP status, hardware and compatible IDs, and signed-driver
                   provider/version/date/INF/signer details. Findings retain a searchable scalar value and add
                   DetailsJson for complete drill-down data without changing existing Value* mappings.
                   v1.2.9 improves application crash/hang telemetry by filtering Event IDs 1000/1001/1002
                   by the correct Windows providers, extracting application/module/exception/path/report details,
                   grouping repeated failures by application, and reporting the top offending application in the finding.
                   This prevents unrelated Event ID 1001/1002 providers from being counted as application failures and
                   makes Kibana findings immediately actionable without opening the raw endpoint.health document.
                   v1.2.8 makes Secure Boot detection resilient by using Confirm-SecureBootUEFI first,
                   then falling back to the Windows SecureBoot registry state when the cmdlet returns Access Denied.
                   Telemetry now records the detection method and diagnostic error without creating a false warning
                   when the registry can determine the actual Secure Boot state.
                   v1.2.7 fixes storage manufacturer normalization so generic Windows values such as
                   '(Standard disk drives)' are treated as unknown and vendor is inferred from model/PNP data.
                   v1.2.6 enriches physical storage inventory with explicit manufacturer/brand, model,
                   serial number, firmware, interface/bus, device identifiers, partition style, boot/system flags,
                   and Windows PNP metadata to improve lab inventory and lifecycle reporting.
                   v1.2.5 adds detailed hardware inventory for CPU, GPU, memory modules, and system storage,
                   derives Building/Lab/DeviceIdentifier from the computer name for dashboard controls,
                   and places those location fields on both endpoint.health and endpoint.health.finding events.
                   v1.2.4 refines Device Manager health so benign ProblemCode=0 degraded devices are inventoried but not counted as actionable problems,
                   and returns exit code 0 for SuccessWithWarnings/SuccessWithCriticalFindings so scheduler execution is not falsely marked failed.
                   v1.2.3 stabilizes Elastic telemetry mappings for findings and collections,
                   renames pending-reboot reason telemetry, adds explicit critical-service
                   expectations, and adds a concise Elastic endpoint-health summary.
                   v1.2.2 uses Maintenance.Framework v2.4 staged text logging.
    Designed for:  Windows PowerShell 5.1
#>

[CmdletBinding()]
param(
    [ValidateSet('Windows','Apps','Boot','Publish')][string]$VerifyPhase,
    [switch]$InventoryOnly,

    [string]$InventoryRefreshCachePath = 'C:\ProgramData\Compton\Inventory\HealthRefreshCache.latest.json',

    [string]$ErrorReportingStatePath = 'C:\ProgramData\Compton\Inventory\SystemErrors.checkpoint.json',

    [ValidateRange(10, 2000)]
    [int]$MaxErrorEventsPerSource = 500,

    [ValidateRange(1, 120)]
    [int]$CpuSampleSeconds = 5,

    [ValidateRange(1, 168)]
    [int]$EventLookbackHours = 168,

    [ValidateRange(1, 365)]
    [int]$UpdateLookbackDays = 60,

    [ValidateRange(1, 100)]
    [int]$CpuWarningPercent = 85,

    [ValidateRange(1, 100)]
    [int]$MemoryWarningPercent = 85,

    [ValidateRange(1, 100)]
    [int]$DiskWarningPercent = 75,

    [ValidateRange(10, 3600)]
    [int]$DiskDiagnosticTimeoutSeconds = 300,

    # Full Sunday inventory only; periodic high-usage diagnostics retain their existing budget.
    [ValidateRange(30, 7200)][int]$WeeklyDiskScanTimeoutSeconds = 900,
    [ValidateRange(30, 7200)][int]$InstallerEvidenceTimeoutSeconds = 900,
    [ValidateRange(0.01, 10000)][double]$LargeDirectoryGB = 1,
    [ValidateRange(1, 1048576)][int]$LargeFileMB = 256,
    [ValidateRange(10, 2000)][int]$StorageEvidenceMaxItemsPerKind = 250,
    [ValidateRange(10, 10000)][int]$InstallerEvidenceMaxPackages = 2000,

    [ValidateRange(1, 100)]
    [int]$DiskCriticalPercent = 95,

    [ValidateRange(0.1, 1000)]
    [double]$CapabilityAccessManagerWarningGB = 1,

    [ValidateRange(0.1, 1000)]
    [double]$CapabilityAccessManagerCriticalGB = 10,

    [ValidateRange(1, 10000)]
    [int]$CriticalEventWarningCount = 5,

    [ValidateRange(1, 100)]
    [int]$BatteryWearWarningPercent = 30,

    [ValidateRange(30, 7300)]
    [int]$DriverAgeWarningDays = 1825,

    [ValidateRange(30, 7300)]
    [int]$BiosAgeWarningDays = 1825,

    [ValidateRange(1, 720)]
    [int]$TimeSyncWarningHours = 48,

    [ValidateRange(1, 365)]
    [int]$ScheduledTaskStaleDays = 14,

    [string]$DnsTestName = 'example.invalid',

    [string]$HealthBaselinePath = 'C:\Scripts\EndpointHealth.Baseline.json',

    [string[]]$CriticalServices = @(
        'WinDefend',
        'mpssvc',
        'W32Time',
        'EventLog',
        'Schedule',
        'RpcSs',
        'Dnscache',
        'LanmanWorkstation'
    ),

    [string[]]$ManagementAgentPatterns = @(
        'Action1',
        'Wazuh',
        'Elastic Agent',
        'Microsoft Intune',
        'Tanium',
        'CrowdStrike',
        'SentinelOne',
        'Qualys',
        'Ninja',
        'ConnectWise',
        'Kaseya'
    ),

    [string]$LogDirectory = 'C:\Logs',

    [string]$AutopilotHashDirectory = 'C:\ProgramData\Compton\Autopilot',

    [ValidateRange(1, 365)]
    [int]$HPWarrantyCacheMaxAgeDays = 30,

    [ValidateRange(0, 3600)]
    [int]$HPWarrantyLookupStaggerMaxSeconds = 3600,

    [ValidateRange(1, 730)]
    [int]$HPWarrantyExpirationWarningDays = 90,

    [string[]]$PortableInventoryRoots = @('C:\Tools','C:\PortableApps'),
    [string]$SoftwareInventoryPolicyPath = 'C:\Scripts\SoftwareInventory.Policy.json',

    [string]$SoftwareInventorySnapshotPath = 'C:\ProgramData\Compton\Inventory\SoftwareInventory.latest.json',

    [string]$BiosSettingsSnapshotPath = 'C:\ProgramData\Compton\Inventory\BIOSSettings.latest.json',

    [string]$HPWarrantySnapshotPath = 'C:\ProgramData\Compton\Inventory\HPWarranty.latest.json',

    [switch]$ForceHPWarrantyRefresh,

    [string]$DellWarrantySnapshotPath = 'C:\ProgramData\Compton\Inventory\DellWarranty.latest.json',

    [string]$DellTechDirectClientId = [Environment]::GetEnvironmentVariable('DELL_TECHDIRECT_CLIENT_ID', 'Machine'),

    [string]$DellTechDirectClientSecret = [Environment]::GetEnvironmentVariable('DELL_TECHDIRECT_CLIENT_SECRET', 'Machine'),

    [string]$DellTechDirectTokenUri = 'https://apigtwb2c.us.dell.com/auth/oauth/v2/token',

    [string]$DellTechDirectEntitlementsUri = 'https://apigtwb2c.us.dell.com/PROD/sbil/eapi/v5/asset-entitlements',

    [switch]$ForceDellWarrantyRefresh,

    [switch]$ShowCollectorProgress = $true,

    [string]$HpBiosConfigShare = '\\SERVER\DeploymentShare\HP_Bios_Config',

    [string]$DellCommandConfigureShare = '\\SERVER\DeploymentShare\Dell\Command Configure',

    [switch]$Force
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
if (-not [Environment]::Is64BitProcess) { throw 'Run Script 14 in 64-bit Windows PowerShell to read both registry views.' }
$script:LogWriteFailure=$null
$script:RequestedFull=(-not $InventoryOnly)
$script:FullDeferred=$false

$script:ScriptName       = '14_Endpoint_Health_Inventory.ps1'
$script:ScriptVersion    = '1.19.9'
$script:RegistryInventoryReadIssues = New-Object System.Collections.Generic.List[object]
$script:RunId            = [guid]::NewGuid().Guid
$script:StartTime        = Get-Date

function ConvertTo-InventoryUtc {
    param($Value)
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ([string]::IsNullOrWhiteSpace([string]$Value)) { throw 'Missing timestamp.' }
    return [datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeLocal).UtcDateTime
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

function Write-InventoryLine {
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

function Save-InventorySummary {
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
        Write-InventoryLine -Path $Stream -JsonLine (ConvertTo-Json -InputObject $Record -Depth 16 -Compress)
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

function Get-UpdateAccess {
    param([string]$Freeze,[switch]$Applications)
    if ($Freeze -notin 'Thawed','NotInstalled') {
        return [pscustomobject]@{Allowed=$false;Status=$(if ($Freeze -eq 'Frozen') {'Deferred'} else {'Unknown'});Reason="Deep Freeze state $Freeze. Live query withheld."}
    }
    if (-not $Applications) {
        try {
            $service=Get-CimInstance -ClassName Win32_Service -Filter "Name='wuauserv'" -OperationTimeoutSec 15 -ErrorAction Stop
            if (-not $service -or $service.StartMode -notin 'Auto','Manual','Disabled') { throw 'Could not verify Windows Update startup mode.' }
            if ($service.StartMode -eq 'Disabled') {
                return [pscustomobject]@{Allowed=$false;Status='Deferred';Reason='Windows Update is disabled. Service settings left unchanged.'}
            }
        } catch { return [pscustomobject]@{Allowed=$false;Status='Unknown';Reason=$_.Exception.Message} }
    }
    return [pscustomobject]@{Allowed=$true;Status='Allowed';Reason=$null}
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
        $services=@(Get-CimInstance -ClassName Win32_Service -OperationTimeoutSec 15 -ErrorAction Stop)
        if (-not $services.Count) { throw 'Service inventory returned no records.' }
        foreach ($service in $services) {
            if ($service.Name -in 'DFServ','DeepFrz' -or $service.DisplayName -match 'Deep\s*Freeze') {
                $full=$true
                $reason="Protection service $($service.Name) found without usable DFC status"
            }
        }
        if ($full) {$script:FreezeNote=$reason;return 'Unknown'}
        $script:FreezeNote='No DFC or Deep Freeze protection markers detected'
        return 'NotInstalled'
    } catch {$script:FreezeNote=$_.Exception.Message;return 'Unknown'}
}

function Get-UpdateBootEvidence {
    param([bool]$ReadAgent=$false)
    $data=[ordered]@{BootUtc=$null; State='NoRecentRun'; AfterRun=$null; RunId=$null; MatchedKBs=@(); UnconfirmedKBs=@(); PendingNow=$null}
    try {
        $os=Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 15 -ErrorAction Stop
        $boot=ConvertTo-InventoryUtc $os.LastBootUpTime
        $now=[datetime]::UtcNow
        if ($boot.Year -lt 2000 -or $boot -gt $now) { throw 'OS boot time is invalid.' }
        $data.BootUtc=$boot.ToString('o')
        if ($ReadAgent) {
            try {
                $pending=(New-Object -ComObject Microsoft.Update.SystemInfo -ErrorAction Stop).RebootRequired
                if ($pending -is [bool]) { $data.PendingNow=$pending }
            } catch { $data['PendingReadError']=$_.Exception.Message }
        }
        $file=Join-Path $LogDirectory '06_Weekend_Windows_Updates.latest.json'
        if (!(Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop)) { return $data }
        $r=Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $t=ConvertTo-InventoryUtc $r.EndTime
        if ($r.ComputerName -ne $env:COMPUTERNAME -or $t -lt $now.AddDays(-7) -or $t -gt $now -or
            ($r.PSObject.Properties['ScriptName'] -and $r.ScriptName -ne '06_Weekend_Windows_Updates.ps1')) { return $data }
        if (-not $r.RunId) { throw 'Script 06 report lacks a run ID.' }
        $data.RunId=[string]$r.RunId
        $data.AfterRun=($boot -gt $t)
        $data['RebootInitiated']=$r.RebootInitiated
        $data['RunEndUtc']=$t.ToString('o')
        $data['PendingAfterRun']=$null
        if ($r.PSObject.Properties['PendingRebootAfter'] -and $r.PendingRebootAfter -is [bool]) {
            $data.PendingAfterRun=$r.PendingRebootAfter
        }
        if ($r.PSObject.Properties['Status']) {
            $data['UpdateRunStatus']=[string]$r.Status
            if ($r.Status -in 'Failed','ReportingFailed','Initializing') {
                $data.State='UpdateRunIncomplete'
                return $data
            }
        }
        $data.State='NoLaterBoot'
        if ($data.AfterRun) {
            $data.State='LaterBoot'
            $want=@([regex]::Matches(($r.InstalledKBs -join ' '),'(?i)\b(?:KB)?(\d{6,9})\b') | ForEach-Object { 'KB'+$_.Groups[1].Value } | Sort-Object -Unique)
            if ($want.Count) {
                $data.State='HotfixQueryUnavailable'
                $data.UnconfirmedKBs=$want
                try {
                    $have=@(Get-HotFix -ErrorAction Stop | Select-Object -ExpandProperty HotFixID)
                    $data.MatchedKBs=@($want | Where-Object { $_ -in $have })
                    $data.UnconfirmedKBs=@($want | Where-Object { $_ -notin $have })
                    $data.State=if ($data.UnconfirmedKBs.Count) {'IncompleteHotfixEvidence'} else {'AllListedHotfixesObserved'}
                } catch { $data['Reason']=$_.Exception.Message }
            }
        }
    } catch { $data.State='Unavailable'; $data['Reason']=$_.Exception.Message }
    return $data
}

$script:InventoryWindowsScan = {
    $ErrorActionPreference='Stop'
    $service=Get-CimInstance -ClassName Win32_Service -Filter "Name='wuauserv'" -OperationTimeoutSec 15 -ErrorAction Stop
    if (!$service -or $service.StartMode -notin 'Auto','Manual') { throw 'Windows Update startup mode changed. No search started.' }
    $session=New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID='Compton Endpoint Compliance Inventory'
    $searcher=$session.CreateUpdateSearcher()
    $searcher.Online=$true
    $result=$searcher.Search("(IsInstalled=0 and IsHidden=0 and Type='Software') or (IsInstalled=0 and IsHidden=1 and Type='Software')")
    if ([int]$result.ResultCode -ne 2) { throw "Incomplete WUA search: result code $($result.ResultCode)" }

    $items=@()
    $critical=0; $security=0
    for($i=0;$i -lt $result.Updates.Count;$i++) {
        $u=$result.Updates.Item($i)
        $ids=@(for($j=0;$j -lt $u.Categories.Count;$j++) { [string]$u.Categories.Item($j).CategoryID })
        $c=$ids -contains 'E6CF1350-C01B-414D-A61F-263D14D133B4'
        $sec=$ids -contains '0FA1201D-4330-4FA8-8AE9-B877473B6441'
        if($c){$critical++}
        if($sec){$security++}
        if($c -or $sec){
            $kb=@(for($j=0;$j -lt $u.KBArticleIDs.Count;$j++){[string]$u.KBArticleIDs.Item($j)})
            $items += [pscustomobject]@{Title=[string]$u.Title;KBs=$kb;UpdateId=[string]$u.Identity.UpdateID;Security=$sec;Critical=$c;Hidden=[bool]$u.IsHidden;Severity=[string]$u.MsrcSeverity}
        }
    }
    $info=New-Object -ComObject Microsoft.Update.SystemInfo
    [pscustomobject]@{Status='Completed';CollectedUtc=[datetime]::UtcNow.ToString('o');CriticalMissing=$critical;SecurityMissing=$security;MissingItems=$items;RebootRequired=[bool]$info.RebootRequired;Source='Configured Windows Update source';Error=$null}
}

$script:InventoryAppScan = {
    $ErrorActionPreference='Stop'
    $pkg=Get-AppxPackage -AllUsers -Name Microsoft.DesktopAppInstaller | Where-Object { $_.InstallLocation -and (Test-Path -LiteralPath (Join-Path $_.InstallLocation "winget.exe") -PathType Leaf) } | Sort-Object { [version]$_.Version } -Descending | Select-Object -First 1
    if (!$pkg) { throw 'No installed WinGet executable was found.' }
    $exe=Join-Path $pkg.InstallLocation 'winget.exe'
    $raw=@(& $exe list --upgrade-available --source winget --disable-interactivity 2>&1)
    $rc=$LASTEXITCODE
    $text=$raw -join [Environment]::NewLine
    if($rc -ne 0){throw "WinGet list exit $rc"}
    $matchesFound=[regex]::Matches($text,'(?im)^\s*(\d+)\s+upgrades? available\.?\s*$')
    if($matchesFound.Count -eq 1){$n=[int]$matchesFound[0].Groups[1].Value}
    elseif($text -match '(?im)^\s*No available upgrade found\.?\s*$'){$n=0}
    elseif($text -match '(?im)^\s*Name\s+Id\s+Version\s+Available'){
        $tableRows=@($raw | Where-Object { $_ -match '^.+?\s+\S+\s+\S+\s+\S+\s+winget\s*$' })
        if(!$tableRows.Count){throw 'Could not verify WinGet rows'}
        $n=$tableRows.Count
    }
    else{throw 'WinGet did not provide an unambiguous upgrade count.'}
    [pscustomobject]@{CollectedUtc=[datetime]::UtcNow.ToString('o');Offers=$n;Scope='SYSTEM winget source'}
}


# Use the SAME global name as scheduled runs; never fall back to a per-session lock.
function Open-InventoryMutexHandle {
    param([string]$Name)
    $rights = [Security.AccessControl.MutexRights]::Synchronize -bor [Security.AccessControl.MutexRights]::Modify
    try { return [Threading.Mutex]::OpenExisting($Name,$rights) }
    catch [Threading.WaitHandleCannotBeOpenedException] { }
    # A newly created lock explicitly permits both SYSTEM and elevated local admins.
    $security = New-Object Security.AccessControl.MutexSecurity
    foreach ($sidText in @('S-1-5-18','S-1-5-32-544')) {
        $sid = New-Object Security.Principal.SecurityIdentifier($sidText)
        $rule = New-Object Security.AccessControl.MutexAccessRule($sid,[Security.AccessControl.MutexRights]::FullControl,[Security.AccessControl.AccessControlType]::Allow)
        $security.AddAccessRule($rule)
    }
    $created = $false
    try {
        return New-Object Threading.Mutex($false,$Name,[ref]$created,$security)
    } catch [UnauthorizedAccessException] {
        # Another process may have created it between OpenExisting and creation.
        return [Threading.Mutex]::OpenExisting($Name,$rights)
    }
}

function Enter-InventoryRunLock {
    param([string]$Name='Global\Compton_EndpointHealthInventory')
    $handle = $null
    try {
        $handle = Open-InventoryMutexHandle -Name $Name
        try { $acquired = $handle.WaitOne(0) }
        catch [Threading.AbandonedMutexException] { $acquired = $true }
        if (-not $acquired) {
            $handle.Dispose()
            return [pscustomobject]@{Handle=$null;Acquired=$false}
        }
        return [pscustomobject]@{Handle=$handle;Acquired=$true}
    } catch {
        if ($null -ne $handle) { $handle.Dispose() }
        throw "Cannot open inventory lock '$Name': $($_.Exception.Message). Run in elevated Windows PowerShell. If an older scheduled inventory still owns a restrictive lock, let it finish and retry. Inventory was not started; concurrency protection was not bypassed."
    }
}

function Get-VerificationPhaseStatus {
    param([string]$Phase,[datetime]$AsOf)
    $status='NotObserved'
    $reason='No phase report for this workstation today.'
    $file=Join-Path $LogDirectory "14_Verify_$Phase.latest.json"
    try {
        if (Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop) {
            $prev=Get-Content -LiteralPath $file -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $end=ConvertTo-InventoryUtc $prev.EndTime
            if ($prev.EventType -eq 'maintenance.update_verification' -and $prev.ScriptName -eq $script:ScriptName -and
                $prev.ComputerName -eq $env:COMPUTERNAME -and $prev.Phase -eq $Phase -and $prev.RunId -and
                $end.ToLocalTime().Date -eq $AsOf.ToLocalTime().Date -and $end -le $AsOf.ToUniversalTime()) {
                $status=[string]$prev.Status
                $reason=if ($prev.PSObject.Properties['FailureMessage']) { $prev.FailureMessage } else { $null }
                if ($status -eq 'Completed') {
                    if ($prev.PSObject.Properties['ExitCode'] -and $prev.ExitCode -ne 0) { throw 'Phase returned an error.' }
                    switch ($Phase) {
                        'Windows' {
                            if ($prev.VerificationResult.Status -ne 'Completed' -or $null -eq $prev.VerificationResult.CriticalMissing -or
                                $null -eq $prev.VerificationResult.SecurityMissing) { throw 'Missing Windows update results.' }
                        }
                        'Apps' { if ($null -eq $prev.VerificationResult.Offers) { throw 'Missing application update results.' } }
                        'Boot' { if (-not (Test-BootObservation $prev.BootEvidence)) { throw 'Insufficient boot evidence.' } }
                    }
                }
            }
        }
    } catch { $status='Unknown'; $reason=$_.Exception.Message }
    [pscustomobject]@{Phase=$Phase;Status=$status;Reason=$reason}
}

function Test-BootObservation {
    param($Evidence)
    if (-not $Evidence -or $Evidence.State -notin 'AllListedHotfixesObserved','LaterBoot','NoLaterBoot') { return $false }
    if (-not $Evidence.RunId -or -not $Evidence.BootUtc -or -not $Evidence.RunEndUtc) { return $false }
    if ($Evidence.State -eq 'NoLaterBoot') {
        # A restart may have been deferred even though Script 06 did not initiate one.
        return ($Evidence.RebootInitiated -is [bool] -and !$Evidence.RebootInitiated -and
            $Evidence.PendingAfterRun -is [bool] -and !$Evidence.PendingAfterRun -and
            $false -eq $Evidence.AfterRun -and $true -ne $Evidence.PendingNow)
    }
    return ($true -eq $Evidence.AfterRun)
}

function Invoke-InventoryVerification {
    $v=[ordered]@{
        EventType='maintenance.update_verification';ComputerName=$env:COMPUTERNAME;ScriptName=$script:ScriptName
        ScriptVersion=$script:ScriptVersion;RunId=$script:RunId;Phase=$VerifyPhase;Status='Unknown'
        StartTime=$script:StartTime.ToUniversalTime().ToString('o');ExitCode=2;FailureMessage=$null
    }
    $job=$null
    try {
        if ($VerifyPhase -in 'Windows','Apps') {
            Start-Sleep -Seconds (Get-Random -Minimum 0 -Maximum 181)
            $v['DeepFreezeState']=Get-CCFreeze41
            $access=Get-UpdateAccess -Freeze $v.DeepFreezeState -Applications:($VerifyPhase -eq 'Apps')
            if (-not $access.Allowed) {
                $v.Status=$access.Status
                $v.FailureMessage=$access.Reason
            } else {
                $job=if ($VerifyPhase -eq 'Windows') { Start-Job -ScriptBlock $script:InventoryWindowsScan }
                     else { Start-Job -ScriptBlock $script:InventoryAppScan }
                if (!(Wait-Job -Job $job -Timeout 240)) { throw 'Verification timeout.' }
                $r=@(Receive-Job -Job $job -ErrorAction Stop)
                if ($job.State -ne 'Completed' -or $r.Count -ne 1) { throw 'Incomplete verification.' }
                if ($VerifyPhase -eq 'Windows' -and ($r[0].Status -ne 'Completed' -or $null -eq $r[0].CriticalMissing -or $null -eq $r[0].SecurityMissing)) {
                    throw 'Incomplete Windows verification.'
                }
                if ($VerifyPhase -eq 'Apps' -and $null -eq $r[0].Offers) { throw 'Incomplete application verification.' }
                $v['VerificationResult']=$r[0] | Select-Object -Property * -ExcludeProperty RunspaceId,PSComputerName,PSShowComputerName
                $v.Status='Completed'
            }
        } elseif ($VerifyPhase -eq 'Boot') {
            $v['DeepFreezeState']=Get-CCFreeze41
            $access=Get-UpdateAccess -Freeze $v.DeepFreezeState
            $v['BootEvidence']=Get-UpdateBootEvidence -ReadAgent $access.Allowed
            if (Test-BootObservation $v.BootEvidence) { $v.Status='Completed' }
            else {
                $v.Status='Incomplete'
                $v.FailureMessage="Boot verification incomplete. Evidence state $($v.BootEvidence.State)."
            }
        } else {
            $v['PhaseStatus']=@(foreach ($k in 'Windows','Apps','Boot') { Get-VerificationPhaseStatus -Phase $k -AsOf $script:StartTime })
            $gaps=@($v.PhaseStatus | Where-Object Status -ne 'Completed')
            if (!$gaps.Count) { $v.Status='Completed' }
            else {
                $v.Status=if (@($gaps | Where-Object Status -ne 'Deferred').Count) {'Incomplete'} else {'Deferred'}
                $v.FailureMessage=(@($gaps | ForEach-Object { "$($_.Phase)=$($_.Status)" }) -join ', ')
            }
        }
    } catch { $v.Status='Unknown'; $v.FailureMessage=$_.Exception.Message }
    finally {
        if ($job) { Stop-Job -Job $job -ErrorAction SilentlyContinue; Remove-Job -Job $job -Force -ErrorAction SilentlyContinue }
    }
    $v['EndTime']=[datetime]::UtcNow.ToString('o')
    $v['Timestamp']=$v.EndTime
    if ($v.Status -in 'Completed','Deferred') { $v.ExitCode=0 }
    if ($v.FailureMessage) { Write-Warning $v.FailureMessage }
    Save-InventorySummary -Record $v -Path (Join-Path $LogDirectory "14_Verify_$VerifyPhase.latest.json") -Stream (Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson')
    return [int]$v.ExitCode
}

if ($VerifyPhase) {
    if ($InventoryOnly) { throw 'Use -VerifyPhase or -InventoryOnly separately.' }
    # Boot verification shares the 04:00 slot with 14A. Serialize 14V writers independently.
    $verifyLock=Enter-InventoryRunLock -Name 'Global\Compton_EndpointHealthVerification'
    if (-not $verifyLock.Acquired) { Write-Warning 'Another verification is active.'; exit 2 }
    try {
        Import-Module 'C:\Scripts\Maintenance.Framework.psm1' -Force -DisableNameChecking -ErrorAction Stop
        if ([version](Get-MaintenanceFrameworkVersion) -lt [version]'2.4.0') { throw 'Script 14 requires Maintenance.Framework version 2.4.0 or newer.' }
        $null=Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory
        $phaseExit=Invoke-InventoryVerification
    } finally {
        try { $verifyLock.Handle.ReleaseMutex() } finally { $verifyLock.Handle.Dispose() }
    }
    exit $phaseExit
}


$inventoryLock = Enter-InventoryRunLock
if (-not $inventoryLock.Acquired) {
    Write-Host 'Another endpoint inventory is running; this invocation was skipped.'
    exit 0
}
$script:InventoryMutex = $inventoryLock.Handle
try {
$script:FreezeState14=Get-CCFreeze41
if ($script:RequestedFull -and $script:FreezeState14 -notin 'Thawed','NotInstalled') {
    $InventoryOnly=$true
    $script:FullDeferred=$true
    Write-Warning "Full inventory deferred. Deep Freeze state $script:FreezeState14. Collecting lightweight observations only."
}
if ($InventoryOnly -and -not $PSBoundParameters.ContainsKey('EventLookbackHours')) { $EventLookbackHours = 4 }
if ($InventoryOnly) { $ShowCollectorProgress = $false }
$script:InventoryRefreshCache = $null
$script:InventoryRefreshSections = [ordered]@{}
$script:StorageEvidenceRecords = New-Object 'System.Collections.Generic.List[object]'
$script:PendingSystemErrors = [object[]]@()
$script:PendingErrorReportingState = $null
$script:PendingCrashIncidents = [object[]]@()
$script:PendingCrashCheckpoint = $null
$script:WeeklyOnlyCollectors = @('UpdateServiceRegistryAuditing','RestrictedWinRM','LocalAutopilotHardwareHash',
    'BIOSSettingsInventory','BIOSUpdateEvidence','VendorWarranty','HardwareInventory','DriverCurrency','BiosCurrency','InstalledSoftware','P4Inventory',
    'UpdateCompliance','LocalAccounts','DirectAdministrators','WorkstationShares','AdditionalRegistrySoftware','PortableExecutables','WorkstationInventoryChanges')
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:Findings         = New-Object System.Collections.Generic.List[object]
$script:CollectorResults = New-Object System.Collections.Generic.List[object]

# Explicit health expectations for the default critical services.
# Any custom service supplied through -CriticalServices defaults to RequiredRunning.
$script:CriticalServiceExpectations = @{
    'WinDefend'          = 'RequiredRunning'
    'mpssvc'             = 'RequiredRunning'
    'W32Time'            = 'RequiredRunning'
    'EventLog'           = 'RequiredRunning'
    'Schedule'           = 'RequiredRunning'
    'RpcSs'              = 'RequiredRunning'
    'Dnscache'           = 'RequiredRunning'
    'LanmanWorkstation'  = 'RequiredRunning'
}

$script:NdjsonPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestPath = Join-Path $LogDirectory '14_Endpoint_Health_Inventory.latest.json'
$script:LogPath          = $null
$script:PublishedLogPath = $null
$script:LogSession       = $null

# Use the same local maintenance framework as the other scheduled scripts.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 14 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        '14_Endpoint_Health_Inventory.log',
        '*-14_Endpoint_Health_Inventory-*.log'
    ) | Out-Null

$script:LogSession = New-MaintenanceStagedLog `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -StagingRoot $MaintenanceConfig.LogStagingRoot `
    -ComputerName $env:COMPUTERNAME `
    -Timestamp $script:StartTime

$script:LogPath = [string]$script:LogSession.WorkingPath
$script:PublishedLogPath = [string]$script:LogSession.PublishedPath

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','WARN','ERROR','DEBUG')]
        [string]$Level = 'INFO'
    )

    $timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss.fff')
    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $normalizedLevel = if ($Level -eq 'WARN') { 'WARNING' } else { $Level }
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $computerName, $normalizedLevel, $Message

    try {
        $activeLogDirectory = Split-Path -Parent $script:LogPath
        Ensure-Directory -Path $activeLogDirectory
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
    } catch {
        if (-not $script:LogWriteFailure) { $script:LogWriteFailure=$_.Exception.Message; Write-Warning "Script 14 log write failed. $script:LogWriteFailure" }
        Write-Verbose "Unable to write runtime log. $($_.Exception.Message)"
    }

    switch ($Level) {
        'WARN'  { $script:WarningCount++ }
        'ERROR' { $script:ErrorCount++ }
    }

    Write-Verbose $line
}

function Write-CollectorProgress {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','SUCCESS','WARNING','ERROR')]
        [string]$Level = 'INFO'
    )

    if (-not $ShowCollectorProgress) { return }

    $timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $computerName, $Level, $Message
    $color = switch ($Level) {
        'SUCCESS' { 'Green' }
        'WARNING' { 'Yellow' }
        'ERROR'   { 'Red' }
        default   { 'Cyan' }
    }
    Write-Host $line -ForegroundColor $color
}


function New-StringArrayForJson {
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    [string[]]$items = @(
        $InputObject |
        ForEach-Object { [string]$_ } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function New-ObjectArrayForJson {
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    [object[]]$items = @(
        $InputObject |
        Where-Object { $null -ne $_ } |
        ForEach-Object { $_ }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function Convert-FindingValueForTelemetry {
    [CmdletBinding()]
    param([AllowNull()]$Value)

    $result = [ordered]@{
        ValueType    = 'Null'
        ValueNumber  = $null
        ValueBoolean = $null
        ValueText    = $null
        ValueTexts   = [object[]]@()
        ValueJson    = $null
    }

    if ($null -eq $Value) {
        return [pscustomobject]$result
    }

    if ($Value -is [bool]) {
        $result.ValueType = 'Boolean'
        $result.ValueBoolean = [bool]$Value
        return [pscustomobject]$result
    }

    if (
        $Value -is [byte] -or $Value -is [sbyte] -or
        $Value -is [int16] -or $Value -is [uint16] -or
        $Value -is [int32] -or $Value -is [uint32] -or
        $Value -is [int64] -or $Value -is [uint64] -or
        $Value -is [single] -or $Value -is [double] -or
        $Value -is [decimal]
    ) {
        $result.ValueType = 'Number'
        $result.ValueNumber = [double]$Value
        return [pscustomobject]$result
    }

    if ($Value -is [string] -or $Value -is [char]) {
        $result.ValueType = 'Text'
        $result.ValueText = [string]$Value
        return [pscustomobject]$result
    }

    if ($Value -is [System.Collections.IEnumerable] -and -not ($Value -is [string])) {
        $items = @($Value)
        $allScalarText = $true
        foreach ($item in $items) {
            if ($null -eq $item) { continue }
            if (
                $item -is [System.Collections.IDictionary] -or
                $item -is [pscustomobject] -or
                ($item -is [System.Collections.IEnumerable] -and -not ($item -is [string]))
            ) {
                $allScalarText = $false
                break
            }
        }

        if ($allScalarText) {
            $result.ValueType = 'TextArray'
            $result.ValueTexts = New-StringArrayForJson -InputObject $items
            return [pscustomobject]$result
        }
    }

    $result.ValueType = 'Json'
    try {
        $result.ValueJson = $Value | ConvertTo-Json -Depth 8 -Compress
    }
    catch {
        $result.ValueJson = [string]$Value
    }

    return [pscustomobject]$result
}

function ConvertTo-FingerprintComponent {
    [CmdletBinding()]
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return '<null>' }
    $text = ([string]$Value).Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($text)) { return '<empty>' }
    return (($text -replace '\s+', ' ') -replace '\\', '/').Trim()
}

function New-StableFingerprint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Namespace,
        [AllowEmptyCollection()][object[]]$Components = @()
    )

    $canonicalComponents = New-Object System.Collections.Generic.List[string]
    $canonicalComponents.Add('fingerprint-version=1') | Out-Null
    $canonicalComponents.Add(('namespace={0}' -f (ConvertTo-FingerprintComponent -Value $Namespace))) | Out-Null
    $canonicalComponents.Add(('computer={0}' -f (ConvertTo-FingerprintComponent -Value $env:COMPUTERNAME))) | Out-Null

    foreach ($component in @($Components)) {
        $canonicalComponents.Add((ConvertTo-FingerprintComponent -Value $component)) | Out-Null
    }

    $canonicalText = $canonicalComponents.ToArray() -join '|'
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($canonicalText)
        $hashBytes = $sha256.ComputeHash($bytes)
        return (($hashBytes | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    finally {
        $sha256.Dispose()
    }
}

function Add-Finding {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Healthy','Info','Warning','Critical')]
        [string]$Severity,

        [Parameter(Mandatory)][string]$Category,
        [Parameter(Mandatory)][string]$Check,
        [Parameter(Mandatory)][string]$Message,
        $Value = $null,
        [AllowNull()]$Details = $null,
        [AllowEmptyCollection()][object[]]$FingerprintComponents = @()
    )

    $typedValue = Convert-FindingValueForTelemetry -Value $Value

    $detailsJson = $null
    if ($null -ne $Details) {
        try {
            $detailsJson = $Details | ConvertTo-Json -Depth 8 -Compress
        }
        catch {
            $detailsJson = [string]$Details
        }
    }

    $fingerprint = New-StableFingerprint -Namespace 'endpoint.health.finding' `
        -Components (@($Category, $Check) + @($FingerprintComponents))

    $script:Findings.Add([pscustomobject]@{
        Fingerprint  = $fingerprint
        FingerprintVersion = '1'
        FingerprintAlgorithm = 'SHA256'
        Severity     = $Severity
        Category     = $Category
        Check        = $Check
        Message      = $Message
        ValueType    = $typedValue.ValueType
        ValueNumber  = $typedValue.ValueNumber
        ValueBoolean = $typedValue.ValueBoolean
        ValueText    = $typedValue.ValueText
        ValueTexts   = $typedValue.ValueTexts
        ValueJson    = $typedValue.ValueJson
        Details      = $Details
        DetailsJson  = $detailsJson
    })
}

function Get-CollectorFailureDetails {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$Record
    )
    # Strings only: never serialize the live ErrorRecord, TargetObject, bound
    # parameters or invocation arguments. Bound diagnostic sizes per failure.
    $truncatedFields = New-Object System.Collections.Generic.List[string]
    $limitText = {
        param([string]$Field, [AllowNull()]$Text, [int]$Limit)
        $value = [string]$Text
        if ($value.Length -gt $Limit) {
            $truncatedFields.Add($Field) | Out-Null
            return $value.Substring(0,$Limit) + ' [truncated]'
        }
        return $value
    }
    $invocation = $Record.InvocationInfo
    $exception = $Record.Exception
    $baseException = $exception.GetBaseException()
    $details = [ordered]@{
        CollectorName = $Name
        ScriptName = $script:ScriptName
        ScriptVersion = $script:ScriptVersion
        RunId = $script:RunId
        CollectionMode = if ($InventoryOnly) { 'InventoryOnly' } else { 'Full' }
        ExceptionType = $exception.GetType().FullName
        ExceptionMessage = & $limitText 'ExceptionMessage' $exception.Message 2048
        HResult = '0x{0:X8}' -f $exception.HResult
        BaseExceptionType = $baseException.GetType().FullName
        BaseExceptionMessage = & $limitText 'BaseExceptionMessage' $baseException.Message 2048
        FullyQualifiedErrorId = & $limitText 'FullyQualifiedErrorId' $Record.FullyQualifiedErrorId 1024
        Category = [string]$Record.CategoryInfo.Category
        ScriptPath = if ($invocation) { & $limitText 'ScriptPath' $invocation.ScriptName 1024 } else { $null }
        ScriptLineNumber = if ($invocation) { $invocation.ScriptLineNumber } else { $null }
        OffsetInLine = if ($invocation) { $invocation.OffsetInLine } else { $null }
        SourceLine = if ($invocation) { & $limitText 'SourceLine' $invocation.Line 2048 } else { $null }
        PositionMessage = if ($invocation) { & $limitText 'PositionMessage' $invocation.PositionMessage 2048 } else { $null }
        ScriptStackTrace = & $limitText 'ScriptStackTrace' $Record.ScriptStackTrace 4096
        ExceptionText = & $limitText 'ExceptionText' ($exception.ToString()) 8192
    }
    $details['TruncatedFields'] = [string[]]$truncatedFields.ToArray()
    return [pscustomobject]$details
}


function Invoke-Collector {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$ScriptBlock
    )

    if ($InventoryOnly -and $Name -in $script:WeeklyOnlyCollectors) {
        $cached = Get-ObjectPropertyValueSafe -InputObject $script:InventoryRefreshCache.Sections -Name $Name
        if (!$cached -and $Name -in $script:ExtraCache14) {
            $script:CollectorResults.Add([pscustomobject]@{Name=$Name;Status='NotCollected';StartTime=$null;EndTime=$null;DurationSeconds=0;Error='Awaiting next full run'})
            return $null
        }
        if ($cached) {
            foreach ($finding in @($cached.Findings)) {
                if ($null -eq $finding) { continue }
                $copy = $finding | ConvertTo-Json -Depth 12 | ConvertFrom-Json
                $copy | Add-Member -NotePropertyName SourceObservedAt -NotePropertyValue $cached.CollectedUtc -Force
                $copy | Add-Member -NotePropertyName SourceCollectionMode -NotePropertyValue 'CachedFullInventory' -Force
                $script:Findings.Add($copy)
            }
            $script:CollectorResults.Add([pscustomobject]@{Name=$Name;Status='Cached';StartTime=$cached.CollectedUtc;
                EndTime=$cached.CollectedUtc;DurationSeconds=0;Error=$null})
            return $cached.Data
        }
        $script:CollectorResults.Add([pscustomobject]@{Name=$Name;Status='NotCollected';StartTime=$null;EndTime=$null;DurationSeconds=0;Error='No successful full inventory data for this collector.'})
        if ($script:Incomplete14 -and $Name -ne 'HardwareInventory') { return $null }
        Add-Finding -Severity Warning -Category Collection -Check $Name -Message ("Full inventory data is unavailable for {0}; it was not rechecked during this reporting run." -f $Name)
        return $null
    }
    $findingStart = $script:Findings.Count
    $started = Get-Date
    Write-CollectorProgress -Level 'INFO' -Message ("Starting collector: {0}" -f $Name)
    try {
        $data = & $ScriptBlock
        $durationSeconds = [math]::Round(((Get-Date) - $started).TotalSeconds, 3)
        $result = [pscustomobject]@{
            Name            = $Name
            Status          = 'Success'
            StartTime       = $started.ToUniversalTime().ToString('o')
            EndTime         = (Get-Date).ToUniversalTime().ToString('o')
            DurationSeconds = $durationSeconds
            Error           = $null
        }
        $script:CollectorResults.Add($result)
        if (-not $InventoryOnly -and $Name -in $script:WeeklyOnlyCollectors) {
            $collectorFindings = @()
            for ($i = $findingStart; $i -lt $script:Findings.Count; $i++) { $collectorFindings += $script:Findings[$i] }
            $script:InventoryRefreshSections[$Name] = [ordered]@{Data=$data;Findings=[object[]]$collectorFindings;CollectedUtc=$result.EndTime}
        }
        Write-CollectorProgress -Level 'SUCCESS' -Message ("Completed collector: {0}; DurationSeconds={1}" -f $Name, $durationSeconds)
        return $data
    } catch {
        $failureRecord = $_
        $message = $failureRecord.Exception.Message
        $failureDetails = $null
        try { $failureDetails = Get-CollectorFailureDetails -Name $Name -Record $failureRecord }
        catch {
            # Diagnostic enrichment must never prevent the original failure report.
            $failureDetails = [pscustomobject]@{
                CollectorName=$Name; ExceptionMessage=$message
                DiagnosticCaptureError=$_.Exception.Message
            }
        }
        $durationSeconds = [math]::Round(((Get-Date) - $started).TotalSeconds, 3)
        Write-Log -Level 'ERROR' -Message ("Collector '{0}' failed: {1}" -f $Name, $message)
        Write-CollectorProgress -Level 'ERROR' -Message ("Collector failed: {0}; DurationSeconds={1}; Error={2}" -f $Name, $durationSeconds, $message)
        Write-Log -Level 'ERROR' -Message ('COLLECTOR_FAILURE_DETAILS|' + ($failureDetails | ConvertTo-Json -Depth 4 -Compress))
        Add-Finding -Severity 'Warning' -Category 'Collection' -Check $Name -Message $message -Details $failureDetails
        $script:CollectorResults.Add([pscustomobject]@{
            Name            = $Name
            Status          = 'Failed'
            StartTime       = $started.ToUniversalTime().ToString('o')
            EndTime         = (Get-Date).ToUniversalTime().ToString('o')
            DurationSeconds = $durationSeconds
            Error           = $message
            ErrorDetails    = $failureDetails
        })
        return $null
    }
}

function Convert-CimDate {
    param($Value)
    if (-not $Value) { return $null }

    try {
        if ($Value -is [datetime]) { return $Value }
        return [Management.ManagementDateTimeConverter]::ToDateTime([string]$Value)
    } catch {
        try { return [datetime]$Value } catch { return $null }
    }
}

function Get-RegistryValueSafe {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $item = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
        return $item.$Name
    } catch {
        return $null
    }
}

function Get-ObjectPropertyValueSafe {
    param(
        $InputObject,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $InputObject) { return $null }

    if ($InputObject -is [Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) { return $InputObject[$Name] }
        return $null
    }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }

    return $property.Value
}

function Read-RebootRegistryValue {
    param([string]$Path,[string]$Name,[switch]$OptionalKey)
    $key=$null
    try {
        if ($OptionalKey -and !(Test-Path -LiteralPath $Path -ErrorAction Stop)) { return $null }
        $key=Get-Item -LiteralPath $Path -ErrorAction Stop
        if (!$key) { throw 'Missing registry key.' }
        return $key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    } finally { if ($null -ne $key) { $key.Dispose() } }
}

function Test-PendingReboot {
    $reasons = New-Object System.Collections.Generic.List[string]
    $unreadable=New-Object System.Collections.Generic.List[string]
    $indicators = [ordered]@{}
    $operations = New-Object System.Collections.Generic.List[object]

    $paths = @{
        'ComponentBasedServicing' = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        'WindowsUpdate'           = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
        'PackagesPending'         = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending'
    }

    foreach ($entry in $paths.GetEnumerator()) {
        try { $indicators[$entry.Key]=[bool](Test-Path -LiteralPath $entry.Value -ErrorAction Stop) }
        catch {
            $indicators[$entry.Key]=$null
            $unreadable.Add($entry.Key)
            continue
        }
        if ($indicators[$entry.Key]) {
            $reasons.Add($entry.Key)
        }
    }

    $sessionPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
    foreach ($valueName in @('PendingFileRenameOperations','PendingFileRenameOperations2')) {
        try { $raw=Read-RebootRegistryValue -Path $sessionPath -Name $valueName }
        catch {
            $indicators[$valueName]=$null
            $unreadable.Add($valueName)
            continue
        }
        $items = @($raw)
        $present = @($items | Where-Object { -not [string]::IsNullOrEmpty($_) }).Count -gt 0
        $indicators[$valueName] = $present
        if ($present) { $reasons.Add($valueName) }
        if (-not $present) { continue }
        for ($i=0; $i -lt $items.Count; $i+=2) {
            $source = [string]$items[$i]
            $paired = ($i+1 -lt $items.Count)
            $destination = if ($paired) { [string]$items[$i+1] } else { $null }
            $normalized = $source
            if ($normalized.StartsWith('*1')) { $normalized = $normalized.Substring(2) }
            if ($normalized.StartsWith('\??\')) { $normalized = $normalized.Substring(4) }
            $traceRoot = Join-Path $env:ProgramData 'Microsoft\Windows Defender Advanced Threat Protection\Trace\'
            $segments = @($normalized -split '\\')
            $traceDelete = ($paired -and $source.Length -gt 0 -and $destination -eq '' -and
                $normalized.StartsWith($traceRoot,[StringComparison]::OrdinalIgnoreCase) -and
                $segments -notcontains '..' -and $segments -notcontains '.')
            $operations.Add([pscustomobject]@{
                RegistryValue = $valueName
                Source = $source
                Destination = $destination
                NormalizedSource = $normalized
                Operation = if (-not $paired -or $source.Length -eq 0) { 'UnknownMalformedPair' } elseif ($destination -eq '') { 'Delete' } else { 'RenameOrReplace' }
                Classification = if ($traceDelete) { 'DefenderForEndpointTraceCleanup' } else { 'UnclassifiedPendingFileOperation' }
            })
        }
    }

    try {
        $updateExe=Read-RebootRegistryValue -Path 'HKLM:\SOFTWARE\Microsoft\Updates' -Name 'UpdateExeVolatile' -OptionalKey
        $indicators['UpdateExeVolatile']=($null -ne $updateExe -and [int]$updateExe -ne 0)
        if ($indicators['UpdateExeVolatile']) { $reasons.Add('UpdateExeVolatile') }
    } catch {
        $indicators['UpdateExeVolatile']=$null
        $unreadable.Add('UpdateExeVolatile')
    }
    $indicators['ConfigurationManager'] = $null
    try {
        $sccm = Invoke-CimMethod -Namespace 'root\ccm\ClientSDK' `
            -ClassName 'CCM_ClientUtilities' -MethodName 'DetermineIfRebootPending' `
            -ErrorAction Stop

        $indicators['ConfigurationManager'] = [bool]($sccm.RebootPending -or $sccm.IsHardRebootPending)
        if ($sccm.RebootPending -or $sccm.IsHardRebootPending) {
            $reasons.Add('ConfigurationManager')
        }
    } catch {
        # SCCM client is optional.
    }

    $otherReasons = @($reasons | Where-Object { $_ -notin @('PendingFileRenameOperations','PendingFileRenameOperations2') })
    $traceOnly = (!$unreadable.Count -and $operations.Count -gt 0 -and $otherReasons.Count -eq 0 -and
        @($operations | Where-Object { $_.Classification -ne 'DefenderForEndpointTraceCleanup' }).Count -eq 0)
    [pscustomobject]@{
        CheckedUtc = [datetime]::UtcNow.ToString('o')
        Indicators = [pscustomobject]$indicators
        FileOperations = [object[]]$operations.ToArray()
        DefenderTraceCleanupOnly = $traceOnly
        Interpretation = if ($traceOnly) { 'Only Defender for Endpoint trace deletions were identified. These entries do not identify Windows update installation or system-file replacement. Other reboot indicators are reported separately; classification does not prove no restart is needed.' } else { 'Review reboot indicators and file operations. Pending rename entries alone do not establish that Windows Update requires a restart.' }
        Pending = if ($reasons.Count) { $true } elseif (!$unreadable.Count) { $false } else { $null }
        UnreadableIndicators = $unreadable.ToArray()
        ReasonNames = New-StringArrayForJson -InputObject @($reasons | Select-Object -Unique)
    }
}


function Get-ComputerLocationIdentity {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ComputerName)

    $building = $null
    $lab = $null
    $deviceIdentifier = $null
    $derived = $false

    # Standard lab names such as:
    #   DEMO-233
    #   DEMO-407
    #   DEMO-505
    #
    # The first two hyphen-delimited components define the lab.
    if ($ComputerName -match '^(?<Building>[^-]+)-(?<Room>[^-]+)(?:-(?<Device>.+))?$') {
        $building = [string]$Matches.Building
        $lab = '{0}-{1}' -f $Matches.Building, $Matches.Room
        if ($Matches.ContainsKey('Device') -and -not [string]::IsNullOrWhiteSpace($Matches.Device)) {
            $deviceIdentifier = [string]$Matches.Device
        }
        $derived = $true
    }

    [pscustomobject]@{
        Building         = $building
        Lab              = $lab
        DeviceIdentifier = $deviceIdentifier
        DerivedFromName  = $derived
    }
}

function Convert-ProcessorArchitecture {
    [CmdletBinding()]
    param([AllowNull()]$Architecture)

    switch ([int]$Architecture) {
        0  { 'x86' }
        1  { 'MIPS' }
        2  { 'Alpha' }
        3  { 'PowerPC' }
        5  { 'ARM' }
        6  { 'Itanium' }
        9  { 'x64' }
        12 { 'ARM64' }
        default { if ($null -eq $Architecture) { $null } else { [string]$Architecture } }
    }
}

function Convert-SmbiosMemoryType {
    [CmdletBinding()]
    param([AllowNull()]$MemoryType)

    if ($null -eq $MemoryType) { return $null }

    switch ([int]$MemoryType) {
        18 { 'DDR' }
        19 { 'DDR2' }
        20 { 'DDR2 FB-DIMM' }
        24 { 'DDR3' }
        26 { 'DDR4' }
        27 { 'LPDDR' }
        28 { 'LPDDR2' }
        29 { 'LPDDR3' }
        30 { 'LPDDR4' }
        34 { 'DDR5' }
        35 { 'LPDDR5' }
        default { 'Type{0}' -f [int]$MemoryType }
    }
}

function Get-Sha256TextHash {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Text)

    $algorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
        return (($algorithm.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    finally {
        $algorithm.Dispose()
    }
}

function Test-RegexListMatch {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Value,
        [AllowNull()]$Patterns
    )

    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    foreach ($pattern in @($Patterns)) {
        if ([string]::IsNullOrWhiteSpace([string]$pattern)) { continue }
        if ($Value -match [string]$pattern) { return $true }
    }
    return $false
}

function Get-SoftwareInventoryPolicy {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    if (Test-Path -LiteralPath $Path) {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
        $policy = $raw | ConvertFrom-Json -ErrorAction Stop
        if (-not (Get-ObjectPropertyValueSafe -InputObject $policy -Name 'PolicyVersion')) {
            throw "Software inventory policy '$Path' does not contain PolicyVersion."
        }
        return [pscustomobject]@{
            Policy = $policy
            Source = $Path
            UsedEmbeddedDefault = $false
        }
    }

    Write-Log -Level 'WARN' -Message ("Software inventory policy was not found at '{0}'; using the embedded safe default." -f $Path)
    $policy = [pscustomobject]@{
        SchemaVersion = '1.0'
        PolicyVersion = '1.0.0-embedded'
        TrackAllNonSystemApplications = $true
        IncludePerUserRegistryForLoadedProfiles = $false
        ExcludeSystemComponents = $true
        ExcludeUpdatesAndHotfixes = $true
        IncludeNameRegex = @(
            '(?i)Google Chrome', '(?i)Mozilla Firefox', '(?i)^Microsoft Edge$',
            '(?i)Microsoft (?:365|Office)', '(?i)Office LTSC',
            '(?i)Adobe (?:Acrobat|Reader|Creative Cloud)', '(?i)VLC media player',
            '(?i)Stellarium', '(?i)Zoom', '(?i)Respondus', '(?i)Honorlock',
            '(?i)PaperCut', '(?i)Elastic Agent', '(?i)Action1', '(?i)Deep Freeze'
        )
        IncludePublisherRegex = @()
        ExcludeNameRegex = @(
            '(?i)^(?:Security Update|Update|Hotfix|Service Pack|Language Pack) for Microsoft Windows',
            '(?i)^KB\d+', '(?i)^Microsoft Visual C\+\+ .*Redistributable',
            '(?i)^Microsoft Edge WebView2 Runtime$', '(?i)^Microsoft Update Health Tools$',
            '(?i)^Windows (?:Driver|Software Development Kit|Assessment and Deployment Kit)',
            '(?i)^Microsoft Windows Desktop Runtime',
            '(?i)^Microsoft ASP\.NET Core .*Shared Framework',
            '(?i)^Microsoft \.NET (?:Runtime|Host|Host FX Resolver|Targeting Pack|SDK)'
        )
        ExcludePublisherRegex = @()
        ProductRules = @(
            [pscustomobject]@{ NameRegex = '(?i)Google Chrome'; CanonicalName = 'Google Chrome'; Category = 'Browser' },
            [pscustomobject]@{ NameRegex = '(?i)Mozilla Firefox'; CanonicalName = 'Mozilla Firefox'; Category = 'Browser' },
            [pscustomobject]@{ NameRegex = '(?i)^Microsoft Edge$'; CanonicalName = 'Microsoft Edge'; Category = 'Browser' },
            [pscustomobject]@{ NameRegex = '(?i)Microsoft Visio'; CanonicalName = 'Microsoft Visio'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)Microsoft Project'; CanonicalName = 'Microsoft Project'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)Microsoft 365 Apps'; CanonicalName = 'Microsoft 365 Apps'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)(?:Microsoft Office|Office LTSC).*2024'; CanonicalName = 'Microsoft Office LTSC 2024'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)(?:Microsoft Office|Office LTSC).*2021'; CanonicalName = 'Microsoft Office LTSC 2021'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)(?:Microsoft Office|Office LTSC).*2019'; CanonicalName = 'Microsoft Office 2019'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)(?:Microsoft Office|Office LTSC).*2016'; CanonicalName = 'Microsoft Office 2016'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)(?:Microsoft Office|Office LTSC)'; CanonicalName = 'Microsoft Office'; Category = 'Microsoft Office' },
            [pscustomobject]@{ NameRegex = '(?i)Adobe (?:Acrobat|Reader)'; CanonicalName = 'Adobe Acrobat'; Category = 'Adobe' },
            [pscustomobject]@{ NameRegex = '(?i)Adobe Creative Cloud'; CanonicalName = 'Adobe Creative Cloud'; Category = 'Adobe' },
            [pscustomobject]@{ NameRegex = '(?i)VLC media player'; CanonicalName = 'VLC media player'; Category = 'Media' },
            [pscustomobject]@{ NameRegex = '(?i)Stellarium'; CanonicalName = 'Stellarium'; Category = 'Academic' },
            [pscustomobject]@{ NameRegex = '(?i)Respondus'; CanonicalName = 'Respondus'; Category = 'Academic' },
            [pscustomobject]@{ NameRegex = '(?i)Honorlock'; CanonicalName = 'Honorlock'; Category = 'Academic' },
            [pscustomobject]@{ NameRegex = '(?i)Zoom'; CanonicalName = 'Zoom'; Category = 'Communication' },
            [pscustomobject]@{ NameRegex = '(?i)PaperCut'; CanonicalName = 'PaperCut'; Category = 'Printing' },
            [pscustomobject]@{ NameRegex = '(?i)Elastic Agent'; CanonicalName = 'Elastic Agent'; Category = 'Management Agent' },
            [pscustomobject]@{ NameRegex = '(?i)Action1'; CanonicalName = 'Action1'; Category = 'Management Agent' },
            [pscustomobject]@{ NameRegex = '(?i)Deep Freeze'; CanonicalName = 'Deep Freeze'; Category = 'Endpoint Protection' },
            [pscustomobject]@{ NameRegex = '(?i)(?:CrowdStrike|SentinelOne|Wazuh|Tanium|Qualys)'; CanonicalName = '$0'; Category = 'Security' }
        )
        DefaultCategory = 'Other Third-Party'
    }

    return [pscustomobject]@{
        Policy = $policy
        Source = 'EmbeddedDefault'
        UsedEmbeddedDefault = $true
    }
}

function Convert-SoftwareInstallDate {
    [CmdletBinding()]
    param([AllowNull()]$Value)

    $text = ([string]$Value).Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }

    $parsed = [datetime]::MinValue
    if ($text -match '^\d{8}$' -and
        [datetime]::TryParseExact($text, 'yyyyMMdd', [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None, [ref]$parsed)) {
        return $parsed.ToString('yyyy-MM-dd')
    }
    if ([datetime]::TryParse($text, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::AllowWhiteSpaces, [ref]$parsed)) {
        return $parsed.ToString('yyyy-MM-dd')
    }
    return $text
}

function Get-SoftwareProductClassification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$DisplayName,
        [Parameter(Mandatory)]$Policy
    )

    foreach ($rule in @((Get-ObjectPropertyValueSafe -InputObject $Policy -Name 'ProductRules'))) {
        $nameRegex = [string](Get-ObjectPropertyValueSafe -InputObject $rule -Name 'NameRegex')
        if (-not [string]::IsNullOrWhiteSpace($nameRegex) -and $DisplayName -match $nameRegex) {
            $canonical = [string](Get-ObjectPropertyValueSafe -InputObject $rule -Name 'CanonicalName')
            if ($canonical -eq '$0' -or [string]::IsNullOrWhiteSpace($canonical)) { $canonical = $DisplayName }
            return [pscustomobject]@{
                CanonicalName = $canonical.Trim()
                Category = [string](Get-ObjectPropertyValueSafe -InputObject $rule -Name 'Category')
            }
        }
    }

    $defaultCategory = [string](Get-ObjectPropertyValueSafe -InputObject $Policy -Name 'DefaultCategory')
    if ([string]::IsNullOrWhiteSpace($defaultCategory)) { $defaultCategory = 'Other Third-Party' }
    return [pscustomobject]@{ CanonicalName = $DisplayName.Trim(); Category = $defaultCategory }
}


function Get-ComptonOfficeSuiteEvidence {
    # Read-only, conservative reconciliation of Click-to-Run suite identity.
    $ids = @()
    $configs = @()
    $readFailed = $false
    foreach ($path in @(
        'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Office\ClickToRun\Configuration'
    )) {
        try {
            $config = Get-ItemProperty -LiteralPath $path -ErrorAction Stop
            $property = $config.PSObject.Properties['ProductReleaseIds']
            if ($null -eq $property) { $readFailed = $true; continue }
            $currentIds = @(([string]$property.Value -split '[,;\s]+') |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            $ids += $currentIds
            $configs += [pscustomobject]@{Path=$path;Config=$config;Ids=$currentIds}
        }
        catch {
            if ($_.CategoryInfo.Category -ne [Management.Automation.ErrorCategory]::ObjectNotFound) {
                $readFailed = $true
            }
        }
    }
    $ids = @($ids | Sort-Object -Unique)
    $selected = $null
    $applicationPath = $null
    foreach ($record in $configs) {
        if (@($record.Ids | Where-Object { $_ -match '^(?i)(?:ProPlus|Standard)2024(?:Volume|Retail)$' }).Count -eq 0) { continue }
        $locationProperty = $record.Config.PSObject.Properties['InstallationPath']
        if ($null -eq $locationProperty -or [string]::IsNullOrWhiteSpace([string]$locationProperty.Value)) { continue }
        $root = [string]$locationProperty.Value
        foreach ($relative in @('root\Office16\WINWORD.EXE','Office16\WINWORD.EXE',
                                'root\Office16\EXCEL.EXE','Office16\EXCEL.EXE')) {
            if (Test-Path -LiteralPath (Join-Path $root $relative) -PathType Leaf) {
                $selected = $record; $applicationPath = Join-Path $root $relative; break
            }
        }
        if ($selected) { break }
    }
    $has365 = @($ids | Where-Object { $_ -match '^(?i)(?:O365|M365)' }).Count -gt 0
    $platform = ''
    $version = ''
    $installRoot = ''
    if ($selected) {
        foreach ($field in @('Platform','VersionToReport','InstallationPath')) {
            $property = $selected.Config.PSObject.Properties[$field]
            $value = if ($null -ne $property) { [string]$property.Value } else { '' }
            switch ($field) {
                Platform { $platform = $value.ToLowerInvariant() }
                VersionToReport { $version = $value }
                InstallationPath { $installRoot = $value }
            }
        }
    }
    return [pscustomobject]@{
        ReliableRead = (-not $readFailed -and $configs.Count -gt 0)
        Verified2024Without365 = (-not $readFailed -and $null -ne $selected -and -not $has365)
        ProductReleaseIds = $ids
        Microsoft365Configured = $has365
        Platform = $platform
        Version = $version
        InstallationPath = $installRoot
        ApplicationPath = $applicationPath
        RegistryPath = if ($selected) { $selected.Path } else { $null }
    }
}

function Test-ComptonStale365UninstallEntry {
    param([object]$Entry,[object]$Evidence)
    if (-not $Evidence.Verified2024Without365) { return $false }
    $nameProperty = $Entry.PSObject.Properties['PSChildName']
    $publisherProperty = $Entry.PSObject.Properties['Publisher']
    if ($null -eq $nameProperty -or $null -eq $publisherProperty) { return $false }
    # Only known suite ARP keys: never Visio, Project, Access, language packs,
    # Microsoft 365 desktop hub, or arbitrary names containing "365".
    return ([string]$publisherProperty.Value -eq 'Microsoft Corporation' -and
        [string]$nameProperty.Value -match '^(?i)(?:O365ProPlusRetail|O365BusinessRetail)(?:\s+-\s+[a-z]{2,3}-[a-z]{2,3})?$')
}

function Get-FirefoxChannelEvidence {
    param($Package)
    $result = [ordered]@{ UpdateChannel='unknown'; UpdateChannelSource=$null }
    if ($Package.Name -notmatch '^Mozilla Firefox(?: ESR)?(?:\s|$)' -or $Package.Publisher -ne 'Mozilla') {
        return [pscustomobject]$result
    }
    $roots = @()
    if (-not [string]::IsNullOrWhiteSpace($Package.InstallLocation)) {
        $roots = @($Package.InstallLocation.Trim().Trim('"'))
    } else {
        # Fallback only to the matching architecture and installed version.
        $programRoot = if ($Package.Architecture -eq 'x86') { ${env:ProgramFiles(x86)} } else { $env:ProgramW6432 }
        if (-not $programRoot -and $Package.Architecture -eq 'x64') { $programRoot = $env:ProgramFiles }
        if ($programRoot) {
            $candidate = Join-Path $programRoot 'Mozilla Firefox'
            try {
                $ini = Get-Content -LiteralPath (Join-Path $candidate 'application.ini') -Raw -ErrorAction Stop
                $versionMatch = [regex]::Match($ini, '(?m)^Version\s*=\s*([^\r\n]+)')
                if ($versionMatch.Success -and $versionMatch.Groups[1].Value.Trim() -eq $Package.Version) { $roots = @($candidate) }
            } catch { }
        }
    }
    foreach ($root in $roots) {
        try {
            $path = Join-Path $root 'defaults\pref\channel-prefs.js'
            $text = Get-Content -LiteralPath $path -Raw -ErrorAction Stop
            $matches = [regex]::Matches($text, '(?m)^\s*pref\(\s*["'']app\.update\.channel["'']\s*,\s*["'']([a-zA-Z0-9_-]+)["'']\s*\)\s*;')
            if ($matches.Count -eq 1) {
                $result.UpdateChannel = $matches[0].Groups[1].Value.ToLowerInvariant()
                $result.UpdateChannelSource = $path
            }
        } catch { }
    }
    return [pscustomobject]$result
}

function Get-WorkstationInventoryChanges {
    param($Previous,$Current,[string[]]$Fields,[string]$Collection)
    if ($null -eq $Current) { return [pscustomobject]@{Status='CollectionUnavailable'} }
    if ($null -eq $Previous) { return [pscustomobject]@{Status='Baseline';ObservedUtc=$Current.ObservedUtc} }
    $maps = @(foreach ($snapshot in @($Previous,$Current)) {
        $map=@{}
        foreach ($row in $snapshot.$Collection) {
            $values = @(foreach ($field in $Fields) { [string]$row.$field })
            $key = ConvertTo-Json -InputObject $values -Compress
            $map[$key]=$row
        }
        $map
    })
    [pscustomobject]@{
        Status='Compared';PreviousUtc=$Previous.ObservedUtc;ObservedUtc=$Current.ObservedUtc
        Added=@(foreach ($key in $maps[1].Keys) { if (-not $maps[0].ContainsKey($key)) { $maps[1][$key] } })
        Removed=@(foreach ($key in $maps[0].Keys) { if (-not $maps[1].ContainsKey($key)) { $maps[0][$key] } })
    }
}

function Get-LocalAccountSnapshot {
    $accounts = @(Get-CimInstance Win32_UserAccount -Filter 'LocalAccount=True' -ErrorAction Stop |
        Sort-Object SID | Select-Object Name,SID,Disabled,Lockout)
    [pscustomobject]@{ObservedUtc=[datetime]::UtcNow.ToString('o'); Accounts=$accounts}
}

function Get-DirectAdminSnapshot {
    # The built-in SID works with renamed or localized Administrators groups.
    $members = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop |
        Sort-Object SID | Select-Object Name,@{n='SID';e={$_.SID.Value}},ObjectClass,
            @{n='PrincipalSource';e={[string]$_.PrincipalSource}})
    [pscustomobject]@{ObservedUtc=[datetime]::UtcNow.ToString('o'); Members=$members}
}

function Get-WorkstationShareSnapshot {
    $shares = @(Get-SmbShare -ErrorAction Stop | Where-Object { -not $_.Special } |
        Sort-Object ScopeName,Name | Select-Object Name,Path,ScopeName)
    [pscustomobject]@{ObservedUtc=[datetime]::UtcNow.ToString('o'); Shares=$shares}
}

function Get-AdditionalRegistrySoftware {
    $profiles = @(Get-CimInstance Win32_UserProfile -Filter 'Special=False' -ErrorAction Stop | Sort-Object SID)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $coverage = New-Object 'System.Collections.Generic.List[object]'
    $uninstallPaths = @('Software\Microsoft\Windows\CurrentVersion\Uninstall',
                         'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')
    $sources = @([pscustomobject]@{Sid=$null;Root='Registry::HKEY_LOCAL_MACHINE';Loaded=$true})
    $sources += @(foreach ($profile in $profiles) {
        [pscustomobject]@{Sid=$profile.SID;Root=("Registry::HKEY_USERS\" + $profile.SID);Loaded=$profile.Loaded}
    })
    foreach ($source in $sources) {
        $status = 'Scanned'
        $issues = New-Object 'System.Collections.Generic.List[string]'
        if (-not $source.Loaded) { $status = 'HiveNotLoaded' }
        else {
            foreach ($subkey in $uninstallPaths) {
                $path = Join-Path $source.Root $subkey
                try {
                    if (-not (Test-Path -LiteralPath $path -ErrorAction Stop)) { continue }
                    foreach ($key in Get-ChildItem -LiteralPath $path -ErrorAction Stop) {
                        $name = [string]$key.GetValue('DisplayName')
                        if (-not $name) { continue }
                        $runtime = $name -match '(?i)^Microsoft (Visual C\+\+ .*Redistributable|Edge WebView2 Runtime|Windows Desktop Runtime|ASP\.NET Core .*Shared Framework|\.NET (Runtime|Host|SDK|Targeting Pack))'
                        if (-not $runtime -and -not $source.Sid) { continue }
                        $rows.Add([pscustomobject]@{
                            Category=$(if ($runtime) {'Runtime'} else {'PerUserApplication'})
                            ProfileSid=$source.Sid; RegistryKey=$key.Name; Name=$name
                            Version=[string]$key.GetValue('DisplayVersion'); Publisher=[string]$key.GetValue('Publisher')
                        })
                    }
                } catch { $status='Partial'; $issues.Add($_.Exception.Message) }
            }
        }
        $coverage.Add([pscustomobject]@{ProfileSid=$source.Sid;Root=$source.Root;Status=$status;Errors=$issues.ToArray()})
    }
    [pscustomobject]@{ObservedUtc=[datetime]::UtcNow.ToString('o'); Sources=$coverage.ToArray(); Packages=$rows.ToArray()}
}

function Get-PortableExecutableSnapshot {
    param([string[]]$Roots)
    $rows = New-Object 'System.Collections.Generic.List[object]'
    $coverage = New-Object 'System.Collections.Generic.List[object]'
    foreach ($root in $Roots | Select-Object -Unique) {
        $state='Complete'; $detail=$null; $visited=0; $found=0
        $watch=[Diagnostics.Stopwatch]::StartNew()
        try {
            $first = Get-Item -LiteralPath $root -Force -ErrorAction Stop
            if (-not $first.PSIsContainer -or $first.FullName -notmatch '^[A-Za-z]:\\' -or
                $first.FullName.TrimEnd('\') -eq $first.Root.FullName.TrimEnd('\')) {
                throw 'Specify a local subdirectory.'
            }
            $mappedDrive = New-Object IO.DriveInfo($first.Root.FullName)
            if ($mappedDrive.DriveType -ne [IO.DriveType]::Fixed) { throw 'A fixed local disk is required.' }
            for ($ancestor=$first; $null -ne $ancestor; $ancestor=$ancestor.Parent) {
                if ($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Root traverses a reparse point.' }
            }
            $queue=New-Object 'System.Collections.Generic.Queue[System.IO.DirectoryInfo]'
            $queue.Enqueue($first)
            while ($queue.Count -gt 0 -and $state -eq 'Complete') {
                $directory=$queue.Dequeue()
                foreach ($entry in $directory.EnumerateFileSystemInfos()) {
                    if (++$visited -gt 5000 -or $found -ge 250 -or $watch.Elapsed.TotalSeconds -ge 20) {
                        $state='LimitReached'; break
                    }
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
                    if ($entry -is [IO.DirectoryInfo]) { $queue.Enqueue($entry); continue }
                    if ($entry.Extension -ine '.exe') { continue }
                    $version=$entry.VersionInfo
                    $rows.Add([pscustomobject]@{Path=$entry.FullName;Name=$entry.Name;FileVersion=$version.FileVersion;
                        Product=$version.ProductName;Publisher=$version.CompanyName})
                    $found++
                }
            }
        } catch [System.Management.Automation.ItemNotFoundException] { $state='Missing' }
        catch { $state='Partial'; $detail=$_.Exception.Message }
        $coverage.Add([pscustomobject]@{Root=$root;Status=$state;EntriesVisited=$visited;Executables=$found;Error=$detail})
    }
    [pscustomobject]@{ObservedUtc=[datetime]::UtcNow.ToString('o');Roots=$coverage.ToArray(); Files=$rows.ToArray()}
}

# Read only inventory fields, without Get-ItemProperty's automatic unsigned casts.
# One unreadable value must not discard unrelated fields or all other products.
function Add-RegistryInventoryReadIssue {
    param([string]$Path,[string]$ValueName,[string]$Message)
    $issue = [pscustomobject]@{Path=$Path;ValueName=$ValueName;Error=$Message}
    $script:RegistryInventoryReadIssues.Add($issue) | Out-Null
    Write-Log -Level WARN -Message ("Registry inventory read issue: {0}; Value={1}; Error={2}" -f $Path,$ValueName,$Message)
    Add-Finding -Severity Warning -Category Collection -Check RegistryInventoryRead `
        -Message ("A software registry field could not be read: {0} [{1}]." -f $Path,$ValueName) -Details $issue
}

function Get-SafeUninstallRegistryEntries {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $rootPath = $Path -replace '\\\*$',''
    $root = $null
    try {
        $root = Get-Item -LiteralPath $rootPath -ErrorAction Stop
        $names = @($root.GetSubKeyNames())
        foreach ($name in $names) {
            $key = $null
            try {
                $key = $root.OpenSubKey($name,$false)
                if ($null -eq $key) { throw 'Registry subkey could not be opened.' }
                $values = [ordered]@{}
                $fields = @('DisplayName','DisplayVersion','Publisher','SystemComponent','ReleaseType',
                    'ParentKeyName','InstallDate','InstallLocation','EstimatedSize','HelpLink','URLInfoAbout','WindowsInstaller')
                foreach ($field in $fields) {
                    $value = $null
                    try {
                        $value = $key.GetValue($field,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        if ($value -is [string]) { $value = $value.TrimEnd([char]0) }
                        elseif ($null -ne $value -and $value -isnot [int] -and $value -isnot [long]) {
                            throw "Unexpected inventory field type: $($value.GetType().FullName)"
                        }
                    } catch {
                        Add-RegistryInventoryReadIssue -Path $key.Name -ValueName $field -Message $_.Exception.Message
                        $value = $null
                    }
                    $values[$field] = $value
                }
                $values.PSChildName = $name
                $values.PSPath = 'Microsoft.PowerShell.Core\Registry::' + $key.Name
                [pscustomobject]$values
            } catch {
                Add-RegistryInventoryReadIssue -Path ($rootPath + '\' + $name) -ValueName '(key)' -Message $_.Exception.Message
            } finally { if ($null -ne $key) { $key.Dispose() } }
        }
    } catch {
        # Some systems have no 32-bit or loaded-user uninstall root.
        if ($_.CategoryInfo.Category -ne 'ObjectNotFound' -or $rootPath -match '^Registry::HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\') {
            Add-RegistryInventoryReadIssue -Path $rootPath -ValueName '(root)' -Message $_.Exception.Message
        }
    } finally { if ($null -ne $root) { $root.Dispose() } }
}

function Get-CCBrowsers41 {
    $roots=@($env:ProgramW6432,$env:ProgramFiles,${env:ProgramFiles(x86)}) | Where-Object {$_} | Sort-Object -Unique
    foreach ($root in $roots) {
        foreach ($rel in @('Mozilla Firefox\firefox.exe','Mozilla Firefox ESR\firefox.exe','Google\Chrome\Application\chrome.exe','Microsoft\Edge\Application\msedge.exe')) {
            $path=Join-Path $root $rel
            if (!(Test-Path -LiteralPath $path -PathType Leaf)) {continue}
            $arch='Unknown';$ver='';$dir=Split-Path $path
            $family=if ($rel -like 'Google*') {'Chrome'} elseif ($rel -like 'Microsoft*') {'Edge'} else {'Firefox'}
            $channel=$family
            try {
                $info=[Diagnostics.FileVersionInfo]::GetVersionInfo($path)
                if ($info.ProductVersion -match '^(\d+(?:\.\d+){1,3})(?:esr|\s.*)?$') {$ver=$Matches[1]}
                $reader=[IO.BinaryReader]::new([IO.File]::OpenRead($path))
                try {
                    $reader.BaseStream.Position=60
                    $reader.BaseStream.Position=$reader.ReadInt32()+4
                    $arch=switch ($reader.ReadUInt16()) {34404 {'x64'} 332 {'x86'} 43620 {'ARM64'} default {'Unknown'}}
                } finally {$reader.Dispose()}
            } catch {}
            if ($family -eq 'Firefox') {
                $channel='Firefox unknown'
                try {
                    $pref=Get-Content -LiteralPath (Join-Path $dir 'defaults\pref\channel-prefs.js') -Raw -ErrorAction Stop
                    if ($pref -match '(?m)^\s*pref\("app\.update\.channel",\s*"(release|esr)"\)') {
                        $channel=if ($Matches[1] -eq 'esr') {'Firefox ESR'} else {'Firefox'}
                    }
                } catch {}
            }
            $pkg=switch ($channel) {'Firefox' {'Mozilla.Firefox'} 'Firefox ESR' {'Mozilla.Firefox.ESR'} 'Chrome' {'Google.Chrome'} 'Edge' {'Microsoft.Edge'} default {''}}
            [pscustomobject]@{Browser=$channel;Id=$pkg;Architecture=$arch;Version=$ver;File=$path;Slot=($root.Split('\')[-1]+'\'+$rel)}
        }
    }
}
function Get-CCObservation41 {
    $boot=$null
    try {$boot=(Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToUniversalTime().ToString('o')} catch {}
    [pscustomobject]@{BootUtc=$boot;Freeze=$script:FreezeState14;Items=@(Get-CCBrowsers41 | Select-Object Browser,Id,Architecture,Version,Slot);ObservedUtc=[datetime]::UtcNow.ToString('o')}
}

function Get-P4Inventory {
    param($Inventory)
    $ErrorActionPreference='Stop'
    $state=[ordered]@{Registry='Unavailable';Store='Unavailable';Office='Not observed'}
    $items=New-Object 'System.Collections.Generic.List[object]'
    try {
        if ($null -ne $Inventory) {
            foreach ($p in $Inventory.Snapshot.Packages) {
                if ($null -eq $p -or $p.Scope -ne 'Machine') {continue}
                $code=''
                if ($p.P4Msi -and $p.ProductCode) {$code=[string]$p.ProductCode}
                $items.Add(@('Registry',[string]$p.Name,[string]$p.Version,[string]$p.Publisher,$code,[string]$p.Architecture))
            }
            $state.Registry=if ($Inventory.Summary.Complete) {'Collected'} else {'Partial'}
        }
    } catch {$state.Registry='Partial'}
    try {
        $apps=Get-AppxPackage -AllUsers -PackageTypeFilter Main -ErrorAction Stop | Where-Object { [string]$_.SignatureKind -eq 'Store' } | Sort-Object PackageFullName -Unique
        foreach ($p in $apps) {
            if ($null -eq $p) {continue}
            $items.Add(@('Store',[string]$p.Name,[string]$p.Version,[string]$p.PublisherId,[string]$p.PackageFamilyName,[string]$p.Architecture))
        }
        $state.Store='Collected'
    } catch {$state.Store='Unavailable'}
    try {
        foreach ($key in @('HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Office\ClickToRun\Configuration')) {
            if (!(Test-Path -LiteralPath $key)) {continue}
            $cfg=Get-ItemProperty -LiteralPath $key
            $guid='';$origin='Channel unknown'
            foreach ($field in @('UpdateChannel','CDNBaseUrl')) {
                $prop=$cfg.PSObject.Properties[$field]
                if ($prop -and [string]$prop.Value -match '(?i)(?:^|/)([0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12})/?$') {
                    $guid=$Matches[1].ToLowerInvariant();$origin=$field;break
                }
            }
            $ids=$cfg.PSObject.Properties['ProductReleaseIds'];$ver=$cfg.PSObject.Properties['VersionToReport']
            $label=if ($ids) {[string]$ids.Value} else {'Office Click-to-Run'}
            $version=if ($ver) {[string]$ver.Value} else {''}
            $items.Add(@('Office',$label,$version,'Microsoft',$guid,$origin))
            $state.Office=$origin
        }
    } catch {$state.Office='Unavailable'}
    try {
        $doc=@{Schema=4;State=$state;Items=$items.ToArray();CollectedUtc=[datetime]::UtcNow.ToString('o')}
        $bytes=[Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $doc -Depth 6 -Compress))
        $stream=New-Object IO.MemoryStream
        $zip=[IO.Compression.GzipStream]::new($stream,[IO.Compression.CompressionMode]::Compress,$true)
        try {$zip.Write($bytes,0,$bytes.Length)} finally {$zip.Dispose()}
        $value=[Convert]::ToBase64String($stream.ToArray());$stream.Dispose()
        if ($value.Length -gt 262144) {return 'Oversize'}
        return $value
    } catch {return 'Unavailable'}
}

function Get-InstalledSoftwareInventory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$PolicyPath,
        [Parameter(Mandatory)][string]$SnapshotPath
    )

    $registryIssueStart = $script:RegistryInventoryReadIssues.Count
    $policyResult = Get-SoftwareInventoryPolicy -Path $PolicyPath
    $policy = $policyResult.Policy
    $registrySources = New-Object System.Collections.Generic.List[object]
    $registrySources.Add([pscustomobject]@{
        Path = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
        Architecture = 'x64'; Scope = 'Machine'
    })
    $registrySources.Add([pscustomobject]@{
        Path = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        Architecture = 'x86'; Scope = 'Machine'
    })

    $includePerUser = [bool](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'IncludePerUserRegistryForLoadedProfiles')
    if ($includePerUser) {
        foreach ($hive in @(Get-ChildItem -Path 'Registry::HKEY_USERS' -ErrorAction Stop)) {
            $sid = [string](Get-ObjectPropertyValueSafe -InputObject $hive -Name 'PSChildName')
            if ($sid -notmatch '^S-1-5-21-(?:\d+-){3}\d+$') { continue }
            $registrySources.Add([pscustomobject]@{
                Path = "Registry::HKEY_USERS\$sid\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
                Architecture = 'User'; Scope = $sid
            })
        }
    }

    $officeEvidence = Get-ComptonOfficeSuiteEvidence
    $suppressedOfficeEntries = New-Object System.Collections.Generic.List[string]
    $packageById = @{}
    $observedUserScopes=@{}
    foreach ($source in $registrySources) {
        $entries = @(Get-SafeUninstallRegistryEntries -Path $source.Path)
        if ($source.Scope -ne 'Machine' -and $entries.Count -gt 0) { $observedUserScopes[$source.Scope]=$true }
        if ($source.Scope -eq 'Machine' -and $source.Architecture -eq 'x64' -and !$entries.Count -and
            $script:RegistryInventoryReadIssues.Count -eq $registryIssueStart) {
            Add-RegistryInventoryReadIssue -Path $source.Path -ValueName '(root)' -Message 'Native machine software inventory returned no entries.'
        }
        if ($source.Scope -eq 'Machine' -and $officeEvidence.Verified2024Without365 -and
            $source.Architecture -eq $officeEvidence.Platform) {
            # Keep existing inventory identity/delta rules; synthesize the suite
            # only from configured product IDs plus a present Office application.
            $suite = [pscustomobject]@{
                DisplayName='Microsoft Office LTSC 2024'
                DisplayVersion=$officeEvidence.Version
                Publisher='Microsoft Corporation'
                InstallLocation=$officeEvidence.InstallationPath
                PSChildName='Compton-Verified-Office2024'
                PSPath=$officeEvidence.RegistryPath
            }
            $entries = @($suite) + $entries
        }


        foreach ($entry in $entries) {
            if ($source.Scope -eq 'Machine' -and (Test-ComptonStale365UninstallEntry -Entry $entry -Evidence $officeEvidence)) {
                $suppressedOfficeEntries.Add([string]$entry.PSPath) | Out-Null
                continue
            }

            $displayName = ([string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'DisplayName')).Trim()
            if ([string]::IsNullOrWhiteSpace($displayName)) { continue }

            $publisher = ([string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'Publisher')).Trim()
            $explicitInclude = (Test-RegexListMatch -Value $displayName -Patterns (Get-ObjectPropertyValueSafe -InputObject $policy -Name 'IncludeNameRegex')) -or
                (Test-RegexListMatch -Value $publisher -Patterns (Get-ObjectPropertyValueSafe -InputObject $policy -Name 'IncludePublisherRegex'))

            $systemComponent = 0
            try { $systemComponent = [int](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'SystemComponent') } catch { }
            if ([bool](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'ExcludeSystemComponents') -and
                $systemComponent -eq 1 -and -not $explicitInclude) { continue }

            $releaseType = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'ReleaseType')
            $parentKeyName = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'ParentKeyName')
            if ([bool](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'ExcludeUpdatesAndHotfixes') -and
                -not $explicitInclude -and
                ($releaseType -match '(?i)(?:Update|Hotfix|Security Update|Update Rollup)' -or
                 -not [string]::IsNullOrWhiteSpace($parentKeyName))) { continue }

            $explicitExclude = (Test-RegexListMatch -Value $displayName -Patterns (Get-ObjectPropertyValueSafe -InputObject $policy -Name 'ExcludeNameRegex')) -or
                (Test-RegexListMatch -Value $publisher -Patterns (Get-ObjectPropertyValueSafe -InputObject $policy -Name 'ExcludePublisherRegex'))
            if ($explicitExclude -and -not $explicitInclude) { continue }

            $trackAll = [bool](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'TrackAllNonSystemApplications')
            if (-not $trackAll -and -not $explicitInclude) { continue }

            $classification = Get-SoftwareProductClassification -DisplayName $displayName -Policy $policy
            $scopeType = if ($source.Scope -eq 'Machine') { 'Machine' } else { 'User' }
            $softwareKey = '{0}|{1}|{2}|{3}' -f $classification.CanonicalName.ToLowerInvariant(),
                $publisher.ToLowerInvariant(), $source.Architecture.ToLowerInvariant(), $scopeType.ToLowerInvariant()
            $softwareId = Get-Sha256TextHash -Text $softwareKey
            $registryKeyName = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'PSChildName')
            $estimatedSizeKB = Get-ObjectPropertyValueSafe -InputObject $entry -Name 'EstimatedSize'
            $estimatedSizeMB = $null
            if ($null -ne $estimatedSizeKB) {
                try { $estimatedSizeMB = [math]::Round(([double]$estimatedSizeKB / 1024), 2) } catch { }
            }

            $package = [pscustomobject][ordered]@{
                SoftwareId       = $softwareId
                Present          = $true
                ChangeType       = $null
                RemovalDetectedAt = $null
                RemovalReason     = $null
                PreviousInventoryRunId = $null
                Name             = $displayName
                CanonicalName    = $classification.CanonicalName
                Version          = ([string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'DisplayVersion')).Trim()
                PreviousVersion  = $null
                Publisher        = $publisher
                Category         = $classification.Category
                Architecture     = $source.Architecture
                Scope            = $source.Scope
                ScopeType        = $scopeType
                InstallDate      = Convert-SoftwareInstallDate -Value (Get-ObjectPropertyValueSafe -InputObject $entry -Name 'InstallDate')
                InstallLocation  = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'InstallLocation')
                EstimatedSizeMB  = $estimatedSizeMB
                P4Msi = ([string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'WindowsInstaller') -eq '1')
                ProductCode      = if ($registryKeyName -match '^\{[0-9A-Fa-f-]{36}\}$') { $registryKeyName } else { $null }
                RegistryPath     = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'PSPath')
                HelpLink         = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'HelpLink')
                AboutUrl         = [string](Get-ObjectPropertyValueSafe -InputObject $entry -Name 'URLInfoAbout')
            }

            if ($package.Name -match '^Mozilla Firefox(?: ESR)?(?:\s|$)' -and $package.Publisher -eq 'Mozilla') {
                $channelEvidence = Get-FirefoxChannelEvidence -Package $package
                $package | Add-Member -NotePropertyName UpdateChannel -NotePropertyValue $channelEvidence.UpdateChannel
                $package | Add-Member -NotePropertyName UpdateChannelSource -NotePropertyValue $channelEvidence.UpdateChannelSource
            }

            if (-not $packageById.ContainsKey($softwareId)) {
                $packageById[$softwareId] = $package
            }
            elseif ([string]::IsNullOrWhiteSpace([string]$packageById[$softwareId].Version) -and
                -not [string]::IsNullOrWhiteSpace([string]$package.Version)) {
                $packageById[$softwareId] = $package
            }
        }
    }

    [object[]]$currentPackages = @($packageById.Values | Sort-Object CanonicalName, Architecture, Scope)
    $previousPackages = @()
    $previousRunId = $null
    $previousPolicyVersion = $null
    $previousComputerName = $null
    $comparisonStatus = 'NoPreviousSnapshot'
    $comparisonResetReason = $null
    if (Test-Path -LiteralPath $SnapshotPath) {
        try {
            $previousSnapshot = Get-Content -LiteralPath $SnapshotPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $previousPackages = @($previousSnapshot.Packages | Where-Object { $null -ne $_ })
            if ($previousSnapshot.PSObject.Properties['UnobservedUserPackages']) {
                $previousPackages+=@($previousSnapshot.UnobservedUserPackages | Where-Object { $null -ne $_ })
            }
            $previousRunId = [string](Get-ObjectPropertyValueSafe -InputObject $previousSnapshot -Name 'InventoryRunId')
            $previousPolicyVersion = [string](Get-ObjectPropertyValueSafe -InputObject $previousSnapshot -Name 'PolicyVersion')
            $previousComputerName = [string](Get-ObjectPropertyValueSafe -InputObject $previousSnapshot -Name 'ComputerName')
            $comparisonStatus = 'Comparable'

            if (-not $previousComputerName -or -not $previousRunId -or -not $previousPolicyVersion) {
                $comparisonResetReason='MissingSnapshotIdentity'
            }
            elseif ($previousComputerName -ine [string]$env:COMPUTERNAME) {
                $comparisonResetReason = "SnapshotComputerMismatch:$previousComputerName"
            }
            elseif (-not [string]::IsNullOrWhiteSpace($previousPolicyVersion) -and
                $previousPolicyVersion -ne [string](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'PolicyVersion')) {
                $comparisonResetReason = "PolicyVersionChanged:$previousPolicyVersion"
            }

            if (-not [string]::IsNullOrWhiteSpace($comparisonResetReason)) {
                Write-Log -Level 'WARN' -Message ("Software comparison baseline was reset to prevent false removal events. Reason={0}; PreviousRunId={1}." -f
                    $comparisonResetReason, $previousRunId)
                $previousPackages = @()
                $previousRunId = $null
                $comparisonStatus = 'BaselineReset'
            }
        }
        catch {
            Write-Log -Level 'WARN' -Message ("Previous software inventory snapshot could not be read and will be replaced after this successful run: {0}" -f $_.Exception.Message)
            $previousPackages = @()
            $comparisonStatus = 'PreviousSnapshotUnreadable'
            $comparisonResetReason = 'PreviousSnapshotUnreadable'
        }
    }

    if ($currentPackages.Count -eq 0 -and $previousPackages.Count -gt 0) {
        throw ("Software collection returned zero packages while the previous snapshot contained {0}; snapshot and tombstone generation were stopped." -f $previousPackages.Count)
    }
    if ($currentPackages.Count -eq 0) {
        throw 'No eligible software records were collected. The prior inventory was preserved.'
    }

    $registryComplete = ($script:RegistryInventoryReadIssues.Count -eq $registryIssueStart)
    if (-not $registryComplete) {
        $comparisonStatus = 'IncompleteRegistryRead'
        $comparisonResetReason = 'UnreadableRegistryFields_BaselinePreserved'
        $previousPackages = @()
    }
    $previousById = @{}
    foreach ($previous in $previousPackages) {
        $previousId = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'SoftwareId')
        if (-not [string]::IsNullOrWhiteSpace($previousId)) { $previousById[$previousId] = $previous }
    }

    $collectedAt = (Get-Date).ToUniversalTime().ToString('o')
    $events = New-Object System.Collections.Generic.List[object]
    $installedCount = 0; $updatedCount = 0; $presentCount = 0; $removedCount = 0
    foreach ($package in $currentPackages) {
        if ($comparisonStatus -eq 'Comparable') {
            $package.PreviousInventoryRunId = $previousRunId
        }
        if ($comparisonStatus -in @('BaselineReset','PreviousSnapshotUnreadable','IncompleteRegistryRead')) {
            $package.ChangeType = 'Present'; $presentCount++
        }
        elseif (-not $previousById.ContainsKey($package.SoftwareId)) {
            $package.ChangeType = 'Installed'; $installedCount++
        }
        else {
            $previousVersion = [string](Get-ObjectPropertyValueSafe -InputObject $previousById[$package.SoftwareId] -Name 'Version')
            if ([string]$package.Version -ne $previousVersion) {
                $package.ChangeType = 'Updated'; $package.PreviousVersion = $previousVersion; $updatedCount++
            }
            else { $package.ChangeType = 'Present'; $presentCount++ }
        }
        $events.Add($package)
    }

    $unobservedUserPackages=New-Object 'System.Collections.Generic.List[object]'
    foreach ($previous in $previousPackages) {
        $previousId = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'SoftwareId')
        if ([string]::IsNullOrWhiteSpace($previousId) -or $packageById.ContainsKey($previousId)) { continue }
        $previousScope=[string](Get-ObjectPropertyValueSafe $previous 'Scope')
        if ($previousScope -ne 'Machine' -and -not $observedUserScopes.ContainsKey($previousScope)) {
            # An unloaded user hive supplies no evidence of an uninstall.
            if ($previousScope -and $includePerUser) { $unobservedUserPackages.Add($previous) }
            continue
        }
        $events.Add([pscustomobject][ordered]@{
            SoftwareId = $previousId; Present = $false; ChangeType = 'Removed'
            RemovalDetectedAt = $collectedAt
            RemovalReason = 'MissingFromCompleteCurrentInventory'
            PreviousInventoryRunId = $previousRunId
            Name = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Name')
            CanonicalName = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'CanonicalName')
            Version = $null
            PreviousVersion = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Version')
            Publisher = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Publisher')
            Category = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Category')
            Architecture = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Architecture')
            Scope = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'Scope')
            ScopeType = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'ScopeType')
            InstallDate = Get-ObjectPropertyValueSafe -InputObject $previous -Name 'InstallDate'
            InstallLocation = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'InstallLocation')
            EstimatedSizeMB = Get-ObjectPropertyValueSafe -InputObject $previous -Name 'EstimatedSizeMB'
            ProductCode = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'ProductCode')
            RegistryPath = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'RegistryPath')
            HelpLink = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'HelpLink')
            AboutUrl = [string](Get-ObjectPropertyValueSafe -InputObject $previous -Name 'AboutUrl')
        })
        $removedCount++
    }

    $summary = [pscustomobject][ordered]@{
        PolicyVersion = [string](Get-ObjectPropertyValueSafe -InputObject $policy -Name 'PolicyVersion')
        PolicySource = $policyResult.Source
        UsedEmbeddedDefault = $policyResult.UsedEmbeddedDefault
        SnapshotPath = $SnapshotPath
        PreviousInventoryRunId = $previousRunId
        PreviousPolicyVersion = $previousPolicyVersion
        ComparisonStatus = $comparisonStatus
        ComparisonResetReason = $comparisonResetReason
        OfficeReconciliation = [pscustomobject]@{
            Evidence = $officeEvidence
            SuppressedStaleMicrosoft365RegistryPaths = @($suppressedOfficeEntries.ToArray())
            RegistryModified = $false
        }
        CurrentPackageCount = $currentPackages.Count
        InstalledCount = $installedCount
        UpdatedCount = $updatedCount
        PresentCount = $presentCount
        RemovedCount = $removedCount
        EventCount = $events.Count
        MachineRegistrySourceCount = @($registrySources | Where-Object Scope -eq 'Machine').Count
        LoadedUserRegistrySourceCount = @($registrySources | Where-Object Scope -ne 'Machine').Count
        PerUserRegistryEnabled = $includePerUser
        UnobservedUserPackageCount=$unobservedUserPackages.Count
        Complete = $registryComplete
        RegistryReadIssueCount = $script:RegistryInventoryReadIssues.Count - $registryIssueStart
    }

    [pscustomobject]@{
        Summary = $summary
        Events = New-ObjectArrayForJson -InputObject $events
        Snapshot = [ordered]@{
            SchemaVersion = '1.1'
            ComputerName = $env:COMPUTERNAME
            InventoryRunId = $script:RunId
            CollectedAt = $collectedAt
            PolicyVersion = $summary.PolicyVersion
            Packages = New-ObjectArrayForJson -InputObject $currentPackages
            UnobservedUserPackages=$unobservedUserPackages.ToArray()
        }
    }
}

function Convert-WmiCharacterArray {
    [CmdletBinding()]
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return $null }
    $characters = @($Value | Where-Object { [int]$_ -gt 0 } | ForEach-Object { [char][int]$_ })
    if ($characters.Count -eq 0) { return $null }
    return (-join $characters).Trim()
}

function Get-HardwareInventory {
    [CmdletBinding()]
    param()

    # ----- CPU -----
    $processorRows = @()
    $processors = @(Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue)

    foreach ($processor in $processors) {
        $processorRows += [pscustomobject]@{
            Manufacturer                  = ([string]$processor.Manufacturer).Trim()
            Model                         = ([string]$processor.Name).Trim()
            SocketDesignation             = $processor.SocketDesignation
            ProcessorId                   = $processor.ProcessorId
            Architecture                  = Convert-ProcessorArchitecture -Architecture $processor.Architecture
            AddressWidthBits              = $processor.AddressWidth
            Cores                         = $processor.NumberOfCores
            LogicalProcessors             = $processor.NumberOfLogicalProcessors
            MaxClockMHz                   = $processor.MaxClockSpeed
            CurrentClockMHz               = $processor.CurrentClockSpeed
            L2CacheKB                     = $processor.L2CacheSize
            L3CacheKB                     = $processor.L3CacheSize
            VirtualizationFirmwareEnabled = [bool]$processor.VirtualizationFirmwareEnabled
            VmMonitorModeExtensions       = [bool]$processor.VMMonitorModeExtensions
            SecondLevelAddressTranslation = [bool]$processor.SecondLevelAddressTranslationExtensions
        }
    }

    $totalCores = if ($processorRows.Count -gt 0) {
        [int](($processorRows | Measure-Object -Property Cores -Sum).Sum)
    } else { 0 }

    $totalLogical = if ($processorRows.Count -gt 0) {
        [int](($processorRows | Measure-Object -Property LogicalProcessors -Sum).Sum)
    } else { 0 }

    $cpu = [pscustomobject]@{
        SocketCount        = $processorRows.Count
        TotalCores         = $totalCores
        TotalLogicalProcessors = $totalLogical
        PrimaryManufacturer = if ($processorRows.Count -gt 0) { $processorRows[0].Manufacturer } else { $null }
        PrimaryModel        = if ($processorRows.Count -gt 0) { $processorRows[0].Model } else { $null }
        Processors          = New-ObjectArrayForJson -InputObject $processorRows
    }

    # ----- Physical memory -----
    $memoryRows = @()
    $physicalMemory = @(Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue)
    foreach ($module in $physicalMemory) {
        $smbiosType = Get-ObjectPropertyValueSafe -InputObject $module -Name 'SMBIOSMemoryType'

        $memoryRows += [pscustomobject]@{
            DeviceLocator       = $module.DeviceLocator
            BankLabel           = $module.BankLabel
            CapacityGB          = if ($module.Capacity) { [math]::Round([double]$module.Capacity / 1GB, 2) } else { $null }
            Manufacturer        = ([string]$module.Manufacturer).Trim()
            PartNumber          = ([string]$module.PartNumber).Trim()
            SerialNumber        = ([string]$module.SerialNumber).Trim()
            SpeedMHz            = $module.Speed
            ConfiguredSpeedMHz  = Get-ObjectPropertyValueSafe -InputObject $module -Name 'ConfiguredClockSpeed'
            MemoryType          = Convert-SmbiosMemoryType -MemoryType $smbiosType
            SmbiosMemoryType    = $smbiosType
            FormFactor          = $module.FormFactor
            DataWidthBits       = $module.DataWidth
            TotalWidthBits      = $module.TotalWidth
            ConfiguredVoltageMv = Get-ObjectPropertyValueSafe -InputObject $module -Name 'ConfiguredVoltage'
        }
    }

    $memoryArrays = @(Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction SilentlyContinue)
    $slotCount = 0
    foreach ($array in $memoryArrays) {
        if ($null -ne $array.MemoryDevices) { $slotCount += [int]$array.MemoryDevices }
    }

    $totalInstalledMemoryGB = if ($memoryRows.Count -gt 0) {
        [math]::Round((($memoryRows | Measure-Object -Property CapacityGB -Sum).Sum), 2)
    } else { $null }

    $memory = [pscustomobject]@{
        TotalInstalledGB = $totalInstalledMemoryGB
        SlotCount        = $slotCount
        PopulatedSlots   = $memoryRows.Count
        EmptySlots       = if ($slotCount -ge $memoryRows.Count) { $slotCount - $memoryRows.Count } else { 0 }
        Modules          = New-ObjectArrayForJson -InputObject $memoryRows
    }

    # ----- GPU / display adapters -----
    $gpuRows = @()
    $videoControllers = @(Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue)
    foreach ($gpu in $videoControllers) {
        $driverDate = $null
        if ($gpu.DriverDate) {
            try { $driverDate = (Convert-CimDate $gpu.DriverDate).ToUniversalTime().ToString('o') } catch { }
        }

        $adapterRamBytes = $null
        $adapterRamGB = $null
        if ($null -ne $gpu.AdapterRAM) {
            try {
                $adapterRamBytes = [uint64]$gpu.AdapterRAM
                if ($adapterRamBytes -gt 0) {
                    $adapterRamGB = [math]::Round([double]$adapterRamBytes / 1GB, 2)
                }
            } catch { }
        }

        $gpuRows += [pscustomobject]@{
            Manufacturer             = $gpu.AdapterCompatibility
            Model                    = $gpu.Name
            VideoProcessor           = $gpu.VideoProcessor
            PnpDeviceId              = $gpu.PNPDeviceID
            Status                   = $gpu.Status
            DriverVersion            = $gpu.DriverVersion
            DriverDate               = $driverDate
            AdapterRamBytes          = $adapterRamBytes
            AdapterRamGB             = $adapterRamGB
            CurrentHorizontalPixels  = $gpu.CurrentHorizontalResolution
            CurrentVerticalPixels    = $gpu.CurrentVerticalResolution
            CurrentRefreshRateHz     = $gpu.CurrentRefreshRate
            CurrentBitsPerPixel      = $gpu.CurrentBitsPerPixel
            VideoModeDescription     = $gpu.VideoModeDescription
            InstalledDisplayDrivers  = $gpu.InstalledDisplayDrivers
        }
    }

    $gpu = [pscustomobject]@{
        AdapterCount = $gpuRows.Count
        PrimaryManufacturer = if ($gpuRows.Count -gt 0) { $gpuRows[0].Manufacturer } else { $null }
        PrimaryModel        = if ($gpuRows.Count -gt 0) { $gpuRows[0].Model } else { $null }
        Adapters            = New-ObjectArrayForJson -InputObject $gpuRows
    }

    # ----- Monitors -----
    $monitorRows = @()
    foreach ($monitor in @(Get-CimInstance -Namespace 'root\wmi' -ClassName WmiMonitorID -ErrorAction SilentlyContinue)) {
        $monitorRows += [pscustomobject]@{
            InstanceName       = [string]$monitor.InstanceName
            ManufacturerCode   = Convert-WmiCharacterArray -Value $monitor.ManufacturerName
            Model              = Convert-WmiCharacterArray -Value $monitor.UserFriendlyName
            SerialNumber       = Convert-WmiCharacterArray -Value $monitor.SerialNumberID
            ProductCodeId      = $monitor.ProductCodeID
            ManufactureWeek    = $monitor.WeekOfManufacture
            ManufactureYear    = $monitor.YearOfManufacture
            Active             = [bool]$monitor.Active
        }
    }

    # ----- Audio devices -----
    $audioRows = @()
    foreach ($audio in @(Get-CimInstance Win32_SoundDevice -ErrorAction SilentlyContinue)) {
        $audioRows += [pscustomobject]@{
            Name          = $audio.Name
            Manufacturer  = $audio.Manufacturer
            ProductName   = $audio.ProductName
            PnpDeviceId   = $audio.PNPDeviceID
            Status        = $audio.Status
            StatusInfo    = $audio.StatusInfo
        }
    }

    # ----- Installed printer queues -----
    $printerRows = @()
    foreach ($printer in @(Get-CimInstance Win32_Printer -ErrorAction SilentlyContinue)) {
        $printerRows += [pscustomobject]@{
            Name          = $printer.Name
            DriverName    = $printer.DriverName
            PortName      = $printer.PortName
            DeviceId      = $printer.DeviceID
            Network       = [bool]$printer.Network
            Local         = [bool]$printer.Local
            Shared        = [bool]$printer.Shared
            ShareName     = $printer.ShareName
            Default       = [bool]$printer.Default
            WorkOffline   = [bool]$printer.WorkOffline
            PrinterStatus = $printer.PrinterStatus
        }
    }

    # ----- Optical drives -----
    $opticalRows = @()
    foreach ($drive in @(Get-CimInstance Win32_CDROMDrive -ErrorAction SilentlyContinue)) {
        $opticalRows += [pscustomobject]@{
            Name          = $drive.Name
            Manufacturer  = $drive.Manufacturer
            Drive         = $drive.Drive
            MediaType     = $drive.MediaType
            PnpDeviceId   = $drive.PNPDeviceID
            RevisionLevel = $drive.RevisionLevel
            Status        = $drive.Status
        }
    }

    [pscustomobject]@{
        CPU           = $cpu
        Memory        = $memory
        GPU           = $gpu
        MonitorCount  = $monitorRows.Count
        Monitors      = New-ObjectArrayForJson -InputObject $monitorRows
        AudioDeviceCount = $audioRows.Count
        AudioDevices  = New-ObjectArrayForJson -InputObject $audioRows
        PrinterCount  = $printerRows.Count
        Printers      = New-ObjectArrayForJson -InputObject $printerRows
        OpticalDriveCount = $opticalRows.Count
        OpticalDrives = New-ObjectArrayForJson -InputObject $opticalRows
    }
}

function Get-ComputerIdentity {
    $computer = Get-CimInstance Win32_ComputerSystem
    $bios = Get-CimInstance Win32_BIOS
    $baseboard = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue
    $enclosure = Get-CimInstance Win32_SystemEnclosure -ErrorAction SilentlyContinue
    $product = Get-CimInstance Win32_ComputerSystemProduct -ErrorAction SilentlyContinue
    $location = Get-ComputerLocationIdentity -ComputerName $env:COMPUTERNAME

    [pscustomobject]@{
        ComputerName  = $env:COMPUTERNAME
        Building      = $location.Building
        Lab           = $location.Lab
        DeviceIdentifier = $location.DeviceIdentifier
        LocationDerivedFromName = $location.DerivedFromName
        Domain        = $computer.Domain
        DomainJoined  = [bool]$computer.PartOfDomain
        Manufacturer  = $computer.Manufacturer
        Model         = $computer.Model
        SystemType    = $computer.SystemType
        SystemFamily  = $computer.SystemFamily
        SystemSKU     = $computer.SystemSKUNumber
        SystemUUID    = if ($product) { $product.UUID } else { $null }
        ProductName   = if ($product) { $product.Name } else { $null }
        ProductVersion= if ($product) { $product.Version } else { $null }
        ProductVendor = if ($product) { $product.Vendor } else { $null }
        ProductIdentifyingNumber = if ($product) { $product.IdentifyingNumber } else { $null }
        PCSystemType  = Get-ObjectPropertyValueSafe -InputObject $computer -Name 'PCSystemType'
        PCSystemTypeEx= Get-ObjectPropertyValueSafe -InputObject $computer -Name 'PCSystemTypeEx'
        BootupState   = $computer.BootupState
        HypervisorPresent = [bool](Get-ObjectPropertyValueSafe -InputObject $computer -Name 'HypervisorPresent')
        SerialNumber  = $bios.SerialNumber
        BIOSVersion   = (($bios.SMBIOSBIOSVersion, $bios.Version | Where-Object { $_ }) -join ' / ')
        BIOSDate      = if ($bios.ReleaseDate) { (Convert-CimDate $bios.ReleaseDate).ToUniversalTime().ToString('o') } else { $null }
        Baseboard     = if ($baseboard) { $baseboard.Product } else { $null }
        AssetTag      = if ($enclosure) { $enclosure.SMBIOSAssetTag } else { $null }
        ChassisTypes  = New-ObjectArrayForJson -InputObject $(if ($enclosure) { @($enclosure.ChassisTypes) } else { @() })
        TotalMemoryGB = [math]::Round($computer.TotalPhysicalMemory / 1GB, 2)
        BIOS = [ordered]@{
            Manufacturer = $bios.Manufacturer
            Name = $bios.Name
            Caption = $bios.Caption
            SMBIOSBIOSVersion = $bios.SMBIOSBIOSVersion
            SoftwareElementState = Get-ObjectPropertyValueSafe -InputObject $bios -Name 'SoftwareElementState'
            Version = $bios.Version
            ReleaseDate = if ($bios.ReleaseDate) { (Convert-CimDate $bios.ReleaseDate).ToUniversalTime().ToString('o') } else { $null }
            SerialNumber = $bios.SerialNumber
            SMBIOSMajorVersion = Get-ObjectPropertyValueSafe -InputObject $bios -Name 'SMBIOSMajorVersion'
            SMBIOSMinorVersion = Get-ObjectPropertyValueSafe -InputObject $bios -Name 'SMBIOSMinorVersion'
            EmbeddedControllerMajorVersion = Get-ObjectPropertyValueSafe -InputObject $bios -Name 'EmbeddedControllerMajorVersion'
            EmbeddedControllerMinorVersion = Get-ObjectPropertyValueSafe -InputObject $bios -Name 'EmbeddedControllerMinorVersion'
            Characteristics = New-ObjectArrayForJson -InputObject @($bios.BiosCharacteristics)
        }
        BaseboardDetails = if ($baseboard) {
            [ordered]@{
                Manufacturer = $baseboard.Manufacturer
                Product = $baseboard.Product
                Tag = Get-ObjectPropertyValueSafe -InputObject $baseboard -Name 'Tag'
                Version = $baseboard.Version
                SerialNumber = $baseboard.SerialNumber
                HostingBoard = Get-ObjectPropertyValueSafe -InputObject $baseboard -Name 'HostingBoard'
                HotSwappable = Get-ObjectPropertyValueSafe -InputObject $baseboard -Name 'HotSwappable'
                Removable = Get-ObjectPropertyValueSafe -InputObject $baseboard -Name 'Removable'
                Replaceable = Get-ObjectPropertyValueSafe -InputObject $baseboard -Name 'Replaceable'
            }
        } else { $null }
        EnclosureDetails = if ($enclosure) {
            [ordered]@{
                Manufacturer = $enclosure.Manufacturer
                Model = $enclosure.Model
                SerialNumber = $enclosure.SerialNumber
                SMBIOSAssetTag = $enclosure.SMBIOSAssetTag
                SKU = Get-ObjectPropertyValueSafe -InputObject $enclosure -Name 'SKU'
                ChassisTypes = New-ObjectArrayForJson -InputObject @($enclosure.ChassisTypes)
                SecurityStatus = $enclosure.SecurityStatus
            }
        } else { $null }
    }
}

function Get-OperatingSystemHealth {
    $os = Get-CimInstance Win32_OperatingSystem
    $lastBoot = Convert-CimDate $os.LastBootUpTime
    $now = Get-Date
    $ubr = Get-RegistryValueSafe `
        -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' `
        -Name 'UBR'
    $displayVersion = Get-RegistryValueSafe `
        -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' `
        -Name 'DisplayVersion'
    $editionId = Get-RegistryValueSafe `
        -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' `
        -Name 'EditionID'

    $pending = Test-PendingReboot
    if ($pending.UnreadableIndicators.Count) {
        Add-Finding -Severity Warning -Category Collection -Check RebootAssessment -Message ("Incomplete reboot check. Could not read {0}." -f ($pending.UnreadableIndicators -join ', '))
    }
    if ($pending.Pending) {
        Add-Finding -Severity 'Warning' -Category 'OperatingSystem' `
            -Check 'PendingReboot' -Message ('Pending reboot: {0}' -f ($pending.ReasonNames -join ', ')) `
            -Value $pending.ReasonNames -Details $pending
    } elseif ($false -eq $pending.Pending) {
        Add-Finding -Severity 'Healthy' -Category 'OperatingSystem' `
            -Check 'PendingReboot' -Message 'No pending reboot indicators were found.'
    }

    [pscustomobject]@{
        Caption              = $os.Caption
        Edition              = $editionId
        DisplayVersion       = $displayVersion
        Version              = $os.Version
        BuildNumber          = $os.BuildNumber
        UBR                  = $ubr
        FullBuild            = if ($null -ne $ubr) { '{0}.{1}' -f $os.BuildNumber, $ubr } else { [string]$os.BuildNumber }
        Architecture         = $os.OSArchitecture
        InstallDate          = if ($os.InstallDate) { (Convert-CimDate $os.InstallDate).ToUniversalTime().ToString('o') } else { $null }
        LastBootTime         = if ($lastBoot) { $lastBoot.ToUniversalTime().ToString('o') } else { $null }
        UptimeSeconds        = if ($lastBoot) { [math]::Round(($now - $lastBoot).TotalSeconds, 0) } else { $null }
        UptimeDays           = if ($lastBoot) { [math]::Round(($now - $lastBoot).TotalDays, 2) } else { $null }
        PendingReboot        = $pending.Pending
        PendingRebootReasonNames = $pending.ReasonNames
        PendingRebootDetails  = $pending
    }
}

function Get-PerformanceHealth {
    $os = Get-CimInstance Win32_OperatingSystem
    $cpuSamples = @()

    try {
        $counter = Get-Counter '\Processor(_Total)\% Processor Time' `
            -SampleInterval 1 -MaxSamples $CpuSampleSeconds -ErrorAction Stop
        $cpuSamples = @($counter.CounterSamples | ForEach-Object { [double]$_.CookedValue })
    } catch {
        $processor = Get-CimInstance Win32_Processor
        $cpuSamples = @($processor | ForEach-Object { [double]$_.LoadPercentage })
    }

    $cpuAverage = if ($cpuSamples.Count -gt 0) {
        [math]::Round(($cpuSamples | Measure-Object -Average).Average, 2)
    } else { $null }

    $cpuMaximum = if ($cpuSamples.Count -gt 0) {
        [math]::Round(($cpuSamples | Measure-Object -Maximum).Maximum, 2)
    } else { $null }

    $totalMemoryGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
    $freeMemoryGB  = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
    $usedMemoryGB  = [math]::Round($totalMemoryGB - $freeMemoryGB, 2)
    $memoryPercent = if ($totalMemoryGB -gt 0) {
        [math]::Round(($usedMemoryGB / $totalMemoryGB) * 100, 2)
    } else { $null }

    if ($null -ne $cpuAverage -and $cpuAverage -ge $CpuWarningPercent) {
        Add-Finding -Severity 'Warning' -Category 'Performance' -Check 'CPUUtilization' `
            -Message ("Average CPU utilization is {0}%." -f $cpuAverage) -Value $cpuAverage
    } else {
        Add-Finding -Severity 'Healthy' -Category 'Performance' -Check 'CPUUtilization' `
            -Message ("Average CPU utilization is {0}%." -f $cpuAverage) -Value $cpuAverage
    }

    if ($null -ne $memoryPercent -and $memoryPercent -ge $MemoryWarningPercent) {
        Add-Finding -Severity 'Warning' -Category 'Performance' -Check 'MemoryUtilization' `
            -Message ("Memory utilization is {0}%." -f $memoryPercent) -Value $memoryPercent
    } else {
        Add-Finding -Severity 'Healthy' -Category 'Performance' -Check 'MemoryUtilization' `
            -Message ("Memory utilization is {0}%." -f $memoryPercent) -Value $memoryPercent
    }

    [pscustomobject]@{
        CpuSampleSeconds    = $CpuSampleSeconds
        CpuAveragePercent   = $cpuAverage
        CpuMaximumPercent   = $cpuMaximum
        CpuSamples          = New-ObjectArrayForJson -InputObject $cpuSamples
        MemoryTotalGB       = $totalMemoryGB
        MemoryUsedGB        = $usedMemoryGB
        MemoryFreeGB        = $freeMemoryGB
        MemoryUsedPercent   = $memoryPercent
    }
}


function Get-StorageManufacturerFromModel {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Manufacturer,
        [AllowNull()][string]$Model,
        [AllowNull()][string]$FriendlyName,
        [AllowNull()][string]$PnpDeviceId
    )

    if (-not [string]::IsNullOrWhiteSpace($Manufacturer)) {
        $clean = $Manufacturer.Trim()
        $normalized = ($clean -replace '[()]','').Trim()

        if ($normalized -notmatch '^(Standard disk drives|Standard disk drive|Unknown|Generic)$') {
            return $clean
        }
    }

    $source = ('{0} {1} {2}' -f $Model, $FriendlyName, $PnpDeviceId).Trim()

    $patterns = [ordered]@{
        'Samsung'         = 'SAMSUNG|MZ[VNLQ]|PM9|SM9'
        'SK hynix'        = 'SK HYNIX|SKHYNIX|HFS|HFM'
        'Western Digital' = 'WESTERN DIGITAL|WDC|WD_BLACK|WD BLUE|WD GREEN|SANDISK'
        'Micron'          = 'MICRON|MTFD'
        'KIOXIA'          = 'KIOXIA|TOSHIBA'
        'Intel'           = 'INTEL'
        'Kingston'        = 'KINGSTON'
        'Crucial'         = 'CRUCIAL'
        'Seagate'         = 'SEAGATE|ST[0-9]'
        'Solidigm'        = 'SOLIDIGM'
    }

    foreach ($entry in $patterns.GetEnumerator()) {
        if ($source -match $entry.Value) {
            return $entry.Key
        }
    }

    return $Manufacturer
}

function Get-DiskDriveMetadata {
    [CmdletBinding()]
    param()

    $rows = @()
    foreach ($drive in @(Get-CimInstance Win32_DiskDrive -ErrorAction SilentlyContinue)) {
        $rows += [pscustomobject]@{
            Index            = $drive.Index
            DeviceId         = $drive.DeviceID
            PnpDeviceId      = $drive.PNPDeviceID
            Manufacturer     = $drive.Manufacturer
            Model            = $drive.Model
            SerialNumber     = ([string]$drive.SerialNumber).Trim()
            FirmwareRevision = $drive.FirmwareRevision
            InterfaceType    = $drive.InterfaceType
            MediaType        = $drive.MediaType
            SizeBytes        = $drive.Size
            SizeGB           = if ($drive.Size) { [math]::Round([double]$drive.Size / 1GB, 2) } else { $null }
            Partitions       = $drive.Partitions
            Status           = $drive.Status
        }
    }

    return ,([object[]]$rows)
}

function New-StorageEvidenceRecord {
    param([string]$Kind,[string]$Drive,[string]$Path,[long]$Bytes=0,$Details=$null)
    [pscustomobject]@{
        Kind=$Kind;Drive=$Drive;Path=$Path;CollectedUtc=[datetime]::UtcNow.ToString('o');Bytes=$Bytes;GB=[math]::Round($Bytes/1GB,4)
        FileCount=$null;UsedPercent=$null;PercentOfVolume=$null;ObservationStatus='Collected'
        LastWriteTimeUtc=$null;SHA256=$null;PackageCode=$null;PackageFamilyHint=$null
        RegisteredProductCount=$null;RegistrationFound=$null;Products=[string[]]@();DuplicateCount=$null
        DuplicateLogicalBytes=$null;DetailsJson=$(if ($null -ne $Details) { $Details | ConvertTo-Json -Depth 6 -Compress } else { $null })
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

function Get-CCInstallerFindings {
    $r=Get-CCInstallerHealth
    if ($r.Tier -in 'Warning','Critical','Severe') {
        $severity=if ($r.Tier -eq 'Warning') {'Warning'} else {'Critical'}
        Add-Finding -Severity $severity -Category Storage -Check InstallerCacheSize -Value $r.GiB -Message (
            "Installer cache $($r.Tier) | $($r.GiB) GiB logical | $($r.MspCount) MSP files | scan $($r.Scan). Check update history.")
    }
    if ($r.AdobeFailures -ge 3) {
        Add-Finding -Severity Warning -Category Storage -Check AdobePatchFailures -Value $r.AdobeFailures -Message (
            "$($r.AdobeFailures) Adobe patch failure events in 30 days. Review the updater and installer source.")
    }
    if ($r.SourceErrors) {
        Add-Finding -Severity Warning -Category Storage -Check InstallerSource1311 -Value $r.SourceErrors -Message (
            "Installer 1311 source cabinet errors in 30 days: $($r.SourceErrors). Adobe Core.cab events: $($r.CoreCabErrors). Check the original installation source.")
    }
    if ($r.Scan -ne 'Complete' -or $r.Events -ne 'Complete') {
        Add-Finding -Severity Warning -Category Collection -Check InstallerCacheCoverage -Message (
            "Installer scan $($r.Scan), event query $($r.Events). Counts may be incomplete.")
    }
    return $r
}

function Get-InstallerStorageEvidence {
    # Observation only: no MSI product enumeration that triggers repairs, no deletes.
    $root=Join-Path $env:SystemRoot 'Installer'
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $observed=[datetime]::UtcNow.ToString('o')
    $issues=New-Object 'System.Collections.Generic.List[string]'
    $refs=@{}; $registryComplete=$true; $rootsRead=0
    $views=@([Microsoft.Win32.RegistryView]::Registry32)
    if ([Environment]::Is64BitOperatingSystem) { $views += [Microsoft.Win32.RegistryView]::Registry64 }
    foreach ($view in $views) {
        $hive=$null;$ud=$null
        try {
            $hive=[Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine,$view)
            $base='SOFTWARE\Microsoft\Windows\CurrentVersion\Installer\UserData'
            $ud=$hive.OpenSubKey($base)
            if (-not $ud) { continue }
            $rootsRead++
            foreach ($sid in $ud.GetSubKeyNames()) {
                $owners=@{}
                $products=$hive.OpenSubKey("$base\$sid\Products")
                if ($products) {
                    try {
                        foreach ($id in $products.GetSubKeyNames()) {
                            $ip=$null;$pp=$null
                            try {
                                $ip=$hive.OpenSubKey("$base\$sid\Products\$id\InstallProperties")
                                $name='(Unresolved product)'
                                if ($ip) {
                                    $name=[string]$ip.GetValue('DisplayName',$name)
                                    $local=[string]$ip.GetValue('LocalPackage','')
                                    if ($local) {
                                        $local=[IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($local))
                                        if (-not $refs.ContainsKey($local)) { $refs[$local]=@() }
                                        $refs[$local]+=$name
                                    }
                                }
                                $pp=$hive.OpenSubKey("$base\$sid\Products\$id\Patches")
                                if ($pp) { foreach ($patchId in $pp.GetSubKeyNames()) {
                                    if (-not $owners.ContainsKey($patchId)) { $owners[$patchId]=@() };$owners[$patchId]+=$name
                                } }
                            } finally { if ($ip) { $ip.Dispose() };if ($pp) { $pp.Dispose() } }
                        }
                    } finally { $products.Dispose() }
                }
                $patches=$hive.OpenSubKey("$base\$sid\Patches")
                if ($patches) {
                    try {
                        foreach ($id in $patches.GetSubKeyNames()) {
                            $pk=$hive.OpenSubKey("$base\$sid\Patches\$id")
                            if (-not $pk) { continue }
                            try {
                                $local=[string]$pk.GetValue('LocalPackage','')
                                if ($local) {
                                    $local=[IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($local))
                                    if (-not $refs.ContainsKey($local)) { $refs[$local]=@() }
                                    $refs[$local]+=$(if ($owners.ContainsKey($id)) { $owners[$id] } else { '(Patch registration; product unresolved)' })
                                }
                            } finally { $pk.Dispose() }
                        }
                    } finally { $patches.Dispose() }
                }
            }
        } catch { $registryComplete=$false;$issues.Add($_.Exception.Message) }
        finally { if ($ud) { $ud.Dispose() };if ($hive) { $hive.Dispose() } }
    }
    if ($rootsRead -eq 0) { $registryComplete=$false;$issues.Add('No Installer UserData registry root was available.') }
    $installer=$null;$apiStatus='Collected';$apiCount=0
    try {
        $installer=New-Object -ComObject WindowsInstaller.Installer
        foreach ($patch in $installer.PatchesEx('','S-1-1-0',7,15)) {
            $apiCount++
            $local=[string]$patch.PatchProperty('LocalPackage')
            if ($local) {
                $local=[IO.Path]::GetFullPath($local)
                if (-not $refs.ContainsKey($local)) { $refs[$local]=@() }
                $refs[$local]+=[string]$patch.PatchProperty('DisplayName')
            }
        }
    } catch { $apiStatus='Unavailable';$issues.Add($_.Exception.Message) }
    $enumerationErrors=@();$packages=@();$truncated=$false
    $records=New-Object 'System.Collections.Generic.List[object]'
    try {
        if (-not (Test-Path -LiteralPath $root)) { throw 'Installer directory not found.' }
        $item=Get-Item -LiteralPath $root -Force
        while ($null -ne $item) {
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Installer path contains a reparse point; inspection skipped.' }
            $item=$item.Parent
        }
        $packages=@(Get-ChildItem -LiteralPath $root -Force -File -ErrorAction SilentlyContinue -ErrorVariable enumerationErrors |
            Where-Object { $_.Extension -in @('.msi','.msp') -and ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0 } | Sort-Object Length -Descending)
        foreach ($err in $enumerationErrors) { $issues.Add($err.ToString()) }
        $duplicateSizes=@{}
        foreach ($group in @($packages | Group-Object Length | Where-Object Count -gt 1)) { $duplicateSizes[[string]$group.Name]=$true }
        foreach ($file in $packages) {
            if ($timer.Elapsed.TotalSeconds -ge $InstallerEvidenceTimeoutSeconds -or $records.Count -ge $InstallerEvidenceMaxPackages) { $truncated=$true;break }
            $row=New-StorageEvidenceRecord -Kind 'InstallerPackage' -Drive $env:SystemDrive -Path $file.FullName -Bytes $file.Length
            $row.CollectedUtc=$observed;$row.LastWriteTimeUtc=$file.LastWriteTimeUtc.ToString('o')
            $names=@();if ($refs.ContainsKey($file.FullName)) { $names=@($refs[$file.FullName] | Select-Object -Unique) }
            $row.Products=[string[]]$names;$row.RegisteredProductCount=$names.Count;$row.RegistrationFound=$refs.ContainsKey($file.FullName)
            $summary=$null;$metadataError=$null;$hashError=$null;$hashState='NotNeededUniqueSize'
            try {
                if (-not $installer) { throw 'Windows Installer COM unavailable.' }
                $summary=$installer.GetType().InvokeMember('SummaryInformation',[Reflection.BindingFlags]::GetProperty,$null,$installer,@($file.FullName,0))
                $revision=[string]$summary.GetType().InvokeMember('Property',[Reflection.BindingFlags]::GetProperty,$null,$summary,@(9))
                $code=[regex]::Match($revision,'\{[0-9A-Fa-f-]{36}\}')
                if ($code.Success) { $row.PackageCode=$code.Value }
                if ($file.Extension -eq '.msp' -and $code.Value -match '^\{AC76BA86-') { $row.PackageFamilyHint='AcrobatStylePatchCode_Unverified' }
            } catch { $metadataError=$_.Exception.Message }
            finally { if ($summary) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($summary) } }
            if ($duplicateSizes.ContainsKey([string]$file.Length)) {
                if ($timer.Elapsed.TotalSeconds -ge $InstallerEvidenceTimeoutSeconds) { $hashState='SkippedTimeBudget';$truncated=$true }
                else {
                    try {
                        $row.SHA256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
                        $after=Get-Item -LiteralPath $file.FullName -Force -ErrorAction Stop
                        if ($after.Length -ne $file.Length -or $after.LastWriteTimeUtc -ne $file.LastWriteTimeUtc) { throw 'File changed during hashing.' }
                        $hashState='Hashed'
                    } catch { $row.SHA256=$null;$hashState='Failed';$hashError=$_.Exception.Message }
                }
            }
            if ($metadataError -or $hashError) { $row.ObservationStatus='Partial' }
            $row.DetailsJson=([ordered]@{ObservedUtc=$observed;Extension=$file.Extension;HashStatus=$hashState;HashError=$hashError;MetadataError=$metadataError;ReferenceStatus=$(if ($names.Count) { 'Registered' } else { 'NoReferenceFound_NotProvenOrphan' });RegistryInspectionComplete=$registryComplete;PatchApiStatus=$apiStatus;Scope='Root MSI/MSP packages only; ancillary files/subfolders are covered by directory scan. Identical content and missing references are not authorization to delete.'} | ConvertTo-Json -Compress)
            $records.Add($row)
        }
    } catch { $issues.Add($_.Exception.Message) }
    finally { if ($installer) { [void][Runtime.InteropServices.Marshal]::ReleaseComObject($installer) } }
    $duplicateGroups=0;[long]$duplicateBytes=0
    foreach ($group in @($records | Where-Object { $_.SHA256 } | Group-Object SHA256 | Where-Object Count -gt 1)) {
        $duplicateGroups++;[long]$extra=$group.Group[0].Bytes * ($group.Count-1);$duplicateBytes+=$extra
        foreach ($row in $group.Group) { $row.DuplicateCount=$group.Count;$row.DuplicateLogicalBytes=$extra }
        $row=New-StorageEvidenceRecord -Kind 'InstallerDuplicateGroup' -Drive $env:SystemDrive -Path ('sha256:'+ $group.Name) -Bytes ($group.Group[0].Bytes*$group.Count) -Details @{Paths=[string[]]@($group.Group.Path);NotADeletionRecommendation=$true}
        $row.SHA256=$group.Name;$row.DuplicateCount=$group.Count;$row.DuplicateLogicalBytes=$extra
        $script:StorageEvidenceRecords.Add($row)
    }
    foreach ($row in $records) { $script:StorageEvidenceRecords.Add($row) }
    $seenPackages=@{}
    foreach ($pkg in $packages) { $seenPackages[$pkg.FullName]=$true }
    $missing=0
    foreach ($ref in $refs.Keys) {
        if ([IO.Path]::GetDirectoryName($ref) -eq $root -and [IO.Path]::GetExtension($ref) -in '.msi','.msp' -and !$seenPackages.ContainsKey($ref)) { $missing++ }
    }
    if ($missing) {
        Add-Finding -Severity Warning -Category Storage -Check InstallerRegisteredFilesUnseen -Value $missing -Message "$missing registered package paths were absent from the root scan. Verify cache integrity and read access before servicing."
    }
    $hashed=@($records | Where-Object { $_.SHA256 }).Count
    $partial=@($records | Where-Object ObservationStatus -eq 'Partial').Count
    $status=if ($truncated) { 'Truncated' } elseif ($issues.Count -or -not $registryComplete -or $apiStatus -ne 'Collected' -or $partial) { 'Partial' } else { 'Completed' }
    $summary=[pscustomobject]@{
        Path=$root;CollectedUtc=$observed;Status=$status;Truncated=$truncated;TimeoutSeconds=$InstallerEvidenceTimeoutSeconds
        DurationSeconds=[math]::Round($timer.Elapsed.TotalSeconds,2);PackagesDiscovered=$packages.Count;PackagesReported=$records.Count
        PackageLogicalBytes=[long](($packages | Measure-Object Length -Sum).Sum);PackagesHashed=$hashed
        RegisteredPathsNotObserved=$missing;RegisteredPackagePaths=$refs.Count;RegistryInspectionComplete=$registryComplete;PatchApiStatus=$apiStatus;RegisteredPatchRecords=$apiCount
        DuplicateGroups=$duplicateGroups;DuplicateLogicalBytes=$duplicateBytes;Issues=[string[]]@($issues | Select-Object -First 30)
        HashCoverage='SHA256 computed only for packages sharing a file length, within the time/package limits; unique lengths cannot be exact duplicates in this scan. Hashes recomputed every full run.'
        Notes='Logical sizes may count hard links more than once. Duplicate bytes are evidence, not guaranteed recoverable allocated space or safe-to-delete files. No files changed.'
    }
    $row=New-StorageEvidenceRecord -Kind 'InstallerSummary' -Drive $env:SystemDrive -Path $root -Bytes $summary.PackageLogicalBytes -Details $summary
    $row.CollectedUtc=$observed;$row.ObservationStatus=$status;$row.FileCount=$records.Count;$row.DuplicateCount=$duplicateGroups;$row.DuplicateLogicalBytes=$duplicateBytes
    $script:StorageEvidenceRecords.Add($row)
    return $summary
}

function Get-WeeklyStorageEvidence {
    param($Storage)
    $started=[datetime]::UtcNow.ToString('o')
    if ($Storage) {
        foreach ($scan in @($Storage.DiskUsageDiagnostics)) {
            $drive=New-StorageEvidenceRecord -Kind 'Drive' -Drive $scan.Drive -Path ($scan.Drive+'\') -Bytes ($scan.SizeBytes-$scan.FreeBytes) -Details @{SizeBytes=$scan.SizeBytes;FreeBytes=$scan.FreeBytes;CollectedUtc=$scan.CollectedUtc;FilesScanned=$scan.FilesScanned;DirectoriesScanned=$scan.DirectoriesScanned;ScanStatus=$scan.Status;Truncated=$scan.Truncated;EnumerationErrorCount=$scan.EnumerationErrorCount;SkippedReparsePointCount=$scan.SkippedReparsePointCount;LargeDirectoryCount=$scan.LargeDirectoryCount;LargeFileCount=$scan.LargeFileCount;LargeDirectoriesCapped=$scan.LargeDirectoriesCapped;LargeFilesCapped=$scan.LargeFilesCapped;LargeDirectoryThresholdBytes=$scan.LargeDirectoryThresholdBytes;LargeFileThresholdBytes=$scan.LargeFileThresholdBytes;MeasurementNotes=$scan.MeasurementNotes}
            $drive.CollectedUtc=$scan.CollectedUtc;$drive.UsedPercent=$scan.UsedPercent;$drive.ObservationStatus=$scan.Status;$script:StorageEvidenceRecords.Add($drive)
            $seen=@{}
            foreach ($section in @('TopLevelDirectories','LargestDirectories','DirectoryBreakdown','LargeDirectories')) {
                foreach ($item in @($scan.$section)) {
                    if ($seen.ContainsKey($item.Path)) { continue };$seen[$item.Path]=$true
                    $row=New-StorageEvidenceRecord -Kind 'Directory' -Drive $scan.Drive -Path $item.Path -Bytes $item.Bytes -Details @{Selection=$section;ScanCollectedUtc=$scan.CollectedUtc;IncludesDescendants=$true;ScanStatus=$scan.Status}
                    $row.LastWriteTimeUtc=Get-ObjectPropertyValueSafe -InputObject $item -Name 'LastWriteTimeUtc'
                    $row.CollectedUtc=$scan.CollectedUtc;$row.ObservationStatus=$scan.Status
                    if ($scan.SizeBytes -gt 0) { $row.PercentOfVolume=[math]::Round(100.0*$item.Bytes/$scan.SizeBytes,4) }
                    $script:StorageEvidenceRecords.Add($row)
                }
            }
            $seen=@{}
            foreach ($section in @('LargestFiles','RootFiles','LargeFiles')) {
                foreach ($item in @($scan.$section)) {
                    if ($seen.ContainsKey($item.Path)) { continue };$seen[$item.Path]=$true
                    $row=New-StorageEvidenceRecord -Kind 'File' -Drive $scan.Drive -Path $item.Path -Bytes $item.Bytes -Details @{Selection=$section;ScanCollectedUtc=$scan.CollectedUtc;ScanStatus=$scan.Status}
                    $row.LastWriteTimeUtc=Get-ObjectPropertyValueSafe -InputObject $item -Name 'LastWriteTimeUtc'
                    $row.CollectedUtc=$scan.CollectedUtc;$row.ObservationStatus=$scan.Status
                    $script:StorageEvidenceRecords.Add($row)
                }
            }
        }
    }
    $installer=Get-InstallerStorageEvidence
    $scanIncomplete= -not $Storage
    if ($Storage) { $scanIncomplete=@($Storage.DiskUsageDiagnostics | Where-Object { $_.Status -ne 'Completed' -or $_.LargeDirectoriesCapped -or $_.LargeFilesCapped }).Count -gt 0 }
    $result=[pscustomobject]@{CollectedUtc=$started;CollectionMode='FullInventory';DriveCount=$(if ($Storage) { @($Storage.DiskUsageDiagnostics).Count } else { 0 });EventCount=$script:StorageEvidenceRecords.Count;Installer=$installer;LocalPath=(Join-Path $LogDirectory '14_Endpoint_Health_Inventory.StorageEvidence.latest.json');Status=$(if ($scanIncomplete -and $installer.Status -eq 'Completed') { 'Partial' } else { $installer.Status })}
    $snapshot=[ordered]@{Summary=$result;Records=[object[]]$script:StorageEvidenceRecords.ToArray()}
    Write-JsonAtomically -Path $result.LocalPath -Json ($snapshot | ConvertTo-Json -Depth 10)
    Write-Log -Message ("STORAGE_EVIDENCE|DriveCount={0}|Records={1}|InstallerPackages={2}|InstallerLogicalGB={3:N2}|DuplicateGroups={4}|DuplicateLogicalGB={5:N2}|Status={6}|LocalPath={7}" -f $result.DriveCount,$result.EventCount,$installer.PackagesReported,($installer.PackageLogicalBytes/1GB),$installer.DuplicateGroups,($installer.DuplicateLogicalBytes/1GB),$result.Status,$result.LocalPath)
    return $result
}

function Write-StorageEvidenceTelemetry {
    param([datetime]$EventTime,$Identity)
    $number=0
    foreach ($row in $script:StorageEvidenceRecords) {
        $number++
        $event=[ordered]@{
            '@timestamp'=$EventTime.ToUniversalTime().ToString('o');EventType='endpoint.storage.evidence';SchemaVersion='1.0'
            RunId=$script:RunId;ComputerName=$env:COMPUTERNAME;ScriptName=$script:ScriptName;ScriptVersion=$script:ScriptVersion
            Domain=$(if ($Identity) { $Identity.Domain } else { $env:USERDOMAIN });Building=$(if ($Identity) { $Identity.Building } else { $null })
            Lab=$(if ($Identity) { $Identity.Lab } else { $null });DeviceIdentifier=$(if ($Identity) { $Identity.DeviceIdentifier } else { $null })
            CollectionMode='FullInventory';EvidenceNumber=$number;EvidenceCount=$script:StorageEvidenceRecords.Count
            Fingerprint=(New-StableFingerprint -Namespace 'endpoint.storage.evidence' -Components @($env:COMPUTERNAME,$row.Kind,$row.Path.ToLowerInvariant()))
            Policy=[ordered]@{LargeDirectoryThresholdBytes=[long]($LargeDirectoryGB*1GB);LargeFileThresholdBytes=[long]($LargeFileMB*1MB);MaxLargeItemsPerKind=$StorageEvidenceMaxItemsPerKind;WeeklyDiskScanTimeoutSeconds=$WeeklyDiskScanTimeoutSeconds;InstallerTimeoutSeconds=$InstallerEvidenceTimeoutSeconds;InstallerMaxPackages=$InstallerEvidenceMaxPackages}
            StorageEvidence=$row
        }
        Write-InventoryLine -Path $script:NdjsonPath -JsonLine ($event | ConvertTo-Json -Depth 8 -Compress)
    }
    Write-Log -Message ("Published {0} endpoint.storage.evidence events to maintenance telemetry." -f $number)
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
    $directoryTimes = @{}
    $pending = New-Object 'System.Collections.Generic.Stack[string]'
    $pending.Push($root)
    $largeFiles = New-Object 'System.Collections.Generic.List[object]'
    [long]$largeFileCount = 0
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
            elseif ($_.PSIsContainer) { $directoryTimes[$_.FullName]=$_.LastWriteTimeUtc.ToString('o');$pending.Push($_.FullName) }
            else {
                $fileCount++
                $sizes[$path] += [long]$_.Length
                $fileRow=[pscustomobject]@{Path=$_.FullName;Bytes=[long]$_.Length;GB=[math]::Round($_.Length/1GB,3);LastWriteTimeUtc=$_.LastWriteTimeUtc.ToString('o')}
                $files.Add($fileRow)
                if ($_.Length -ge ($LargeFileMB*1MB)) {
                    $largeFileCount++;$largeFiles.Add($fileRow)
                    if ($largeFiles.Count -ge ($StorageEvidenceMaxItemsPerKind+500)) {
                        $keepLarge=@($largeFiles | Sort-Object Bytes -Descending | Select-Object -First $StorageEvidenceMaxItemsPerKind)
                        $largeFiles.Clear();$largeFiles.AddRange([object[]]$keepLarge)
                    }
                }
                if ($files.Count -ge 1000) {
                    $keep = @($files | Sort-Object Bytes -Descending | Select-Object -First 50)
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
            [pscustomobject]@{Path=$path;Bytes=$sizes[$path];GB=[math]::Round($sizes[$path]/1GB,3);LastWriteTimeUtc=$directoryTimes[$path]}
        }
    ) | Sort-Object Bytes -Descending
    $largeDirectories=@($rows | Where-Object { $_.Bytes -ge ($LargeDirectoryGB*1GB) })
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
            ForEach-Object { [pscustomobject]@{Path=$_.FullName;Bytes=[long]$_.Length;GB=[math]::Round($_.Length/1GB,3);LastWriteTimeUtc=$_.LastWriteTimeUtc.ToString('o')} })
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
        SchemaVersion=2; ComputerName=$env:COMPUTERNAME; RunId=$script:RunId; SourceScript=$script:ScriptName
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
        LargestFiles=[object[]]@($files | Sort-Object Bytes -Descending | Select-Object -First 50)
        LargeDirectories=[object[]]@($largeDirectories | Select-Object -First $StorageEvidenceMaxItemsPerKind)
        LargeFiles=[object[]]@($largeFiles | Sort-Object Bytes -Descending | Select-Object -First $StorageEvidenceMaxItemsPerKind)
        LargeDirectoryThresholdBytes=[long]($LargeDirectoryGB*1GB);LargeFileThresholdBytes=[long]($LargeFileMB*1MB)
        LargeDirectoryCount=$largeDirectories.Count;LargeFileCount=$largeFileCount
        LargeDirectoriesCapped=[bool]($largeDirectories.Count -gt $StorageEvidenceMaxItemsPerKind)
        LargeFilesCapped=[bool]($largeFileCount -gt $StorageEvidenceMaxItemsPerKind)
        RootFiles=[object[]]$rootFiles; ShadowStorageStatus=$shadowStatus; ShadowStorageError=$shadowError; ShadowStorage=[object[]]$shadow
        MeasurementNotes='Logical file lengths, not allocated bytes. Hard links may be counted multiple times; compressed/sparse files differ. Protected files, skipped reparse points and NTFS metadata may leave usage unaccounted for. Nested directory rows overlap. Timeout is cooperative between entries; individual filesystem operations may take longer.'
    }
}

function Save-DiskUsageDiagnostic {
    param([Parameter(Mandatory)]$Diagnostic)
    $safeDrive = $Diagnostic.Drive.Replace(':','')
    $prefix = [IO.Path]::GetFileNameWithoutExtension($script:ScriptName)
    $target = Join-Path $LogDirectory ("{0}.DiskUsage.{1}.latest.json" -f $prefix,$safeDrive)
    Write-JsonAtomically -Path $target -Json (ConvertTo-Json -InputObject $Diagnostic -Depth 8)
    return $target
}

function Get-StorageHardwareEvents {
    $until = [datetime]::UtcNow
    $days14 = if ($script:Light14) { 1 } else { 7 }
    $since = $until.AddDays(-$days14)
    $groups = @(
        @{Name='Disk'; Providers=@('disk'); Ids=@(7,11,51,153,157)},
        @{Name='Controller'; Providers=@('storahci','stornvme','iaStorA','iaStorAC','iaStorAVC','iaStorVD','iaStorV','Microsoft-Windows-StorPort'); Ids=@(129)},
        @{Name='FileSystem'; Providers=@('Ntfs','Microsoft-Windows-Ntfs'); Ids=@(50,55,98,140)},
        @{Name='WHEA'; Providers=@('Microsoft-Windows-WHEA-Logger'); Ids=@(1,17,18,19,20,46,47)}
    )
    $results = @()
    foreach ($group in $groups) {
        $items = @(); $status = 'Collected'; $errorText = $null
        try {
            $providers=(@($group.Providers | ForEach-Object { "Provider[@Name='$_']" }) -join ' or ')
            $ids=(@($group.Ids | ForEach-Object { "EventID=$_" }) -join ' or ')
            $xpath="*[System[($providers) and ($ids) and TimeCreated[@SystemTime >= '$($since.ToString('o'))' and @SystemTime <= '$($until.ToString('o'))']]]"
            $items = @(Get-WinEvent -LogName System -FilterXPath $xpath -MaxEvents 2000 -ErrorAction Stop)
        } catch {
            if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound') { $status='Unavailable'; $errorText=$_.Exception.Message }
        }
        $recent = @(foreach ($event in ($items | Select-Object -First 12)) {
            $text = [string]$event.Message
            if ($text.Length -gt 1800) { $text=$text.Substring(0,1800)+' [truncated]' }
            [pscustomobject]@{Id=$event.Id; Provider=$event.ProviderName; TimeUtc=$event.TimeCreated.ToUniversalTime().ToString('o'); Level=$event.LevelDisplayName; Message=$text}
        })
        $results += [pscustomobject]@{Category=$group.Name; Status=$status; Error=$errorText; Count=$(if ($status -eq 'Collected') {$items.Count} else {$null}); Count24Hours=$(if ($status -eq 'Collected') {@($items | Where-Object {$_.TimeCreated.ToUniversalTime() -ge $until.AddDays(-1)}).Count} else {$null}); Capped=($items.Count -ge 2000); Events=$recent}
    }
    [pscustomobject]@{CollectedUtc=$until.ToString('o'); SinceUtc=$since.ToString('o'); UntilUtc=$until.ToString('o'); LookbackDays=$days14; Scope='System-wide; not attributed to C: or a particular disk. Counts cover retained System log records only.'; Groups=$results}
}

# Compton direct NVMe SMART v1.1.0 - installed smartctl, read-only bounded queries.
function Get-ComptonSmartValue {
    param($Object,[string]$Name)
    if ($null -eq $Object) { return $null }
    $property=$Object.PSObject.Properties[$Name]
    if ($null -ne $property) { return $property.Value }
    return $null
}
function Invoke-ComptonSmartJson {
    param([string]$Executable,[string[]]$Arguments,[int]$Seconds=15)
    # Callers pass only fixed flags and validated device paths. No shell is used.
    $p=New-Object Diagnostics.Process
    $p.StartInfo=New-Object Diagnostics.ProcessStartInfo
    $p.StartInfo.FileName=$Executable; $p.StartInfo.Arguments=$Arguments -join ' '
    $p.StartInfo.UseShellExecute=$false; $p.StartInfo.CreateNoWindow=$true
    $p.StartInfo.RedirectStandardOutput=$true; $p.StartInfo.RedirectStandardError=$true
    try {
        if (-not $p.Start()) { throw 'smartctl did not start.' }
        $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($Seconds*1000)) { try {$p.Kill()} catch {}; throw 'smartctl read-only query timed out.' }
        if (-not $stdout.Wait(2000) -or -not $stderr.Wait(2000)) { throw 'smartctl output streams did not complete.' }
        $document=$stdout.Result | ConvertFrom-Json -ErrorAction Stop
        # Exit status is a bit mask. Health/error-log flags must not discard good observations.
        if ($p.ExitCode -lt 0 -or ($p.ExitCode -band 3) -ne 0) { throw ('smartctl command/device error; exit mask '+$p.ExitCode) }
        [pscustomobject]@{Data=$document; ExitStatus=$p.ExitCode; Partial=(($p.ExitCode -band 4) -ne 0)}
    } finally { $p.Dispose() }
}
function Get-ComptonNvmeMatch {
    param($Document,[object[]]$PhysicalDisks)
    $serial=([string](Get-ComptonSmartValue $Document 'serial_number')).Trim()
    $model=([string](Get-ComptonSmartValue $Document 'model_name')).Trim()
    if ([string]::IsNullOrWhiteSpace($serial) -or [string]::IsNullOrWhiteSpace($model)) { return $null }
    $sameSerial=@($PhysicalDisks | Where-Object { ([string]$_.SerialNumber).Trim() -eq $serial -and ([string]$_.Model).Trim() -eq $model })
    if ($sameSerial.Count -eq 1) { return [pscustomobject]@{Disk=$sameSerial[0]; Method='ManufacturerSerialAndModel'} }
    if ($sameSerial.Count -gt 1) { return $null }
    # Namespace EUI mapping is allowed only for a single namespace, matching model/capacity,
    # and exact EUI or the exact suffix of Windows' 128-bit hex namespace identifier.
    if ((Get-ComptonSmartValue $Document 'nvme_number_of_namespaces') -ne 1) { return $null }
    $namespaces=@(Get-ComptonSmartValue $Document 'nvme_namespaces')
    if ($namespaces.Count -ne 1) { return $null }
    $eui=Get-ComptonSmartValue $namespaces[0] 'eui64'
    $oui=Get-ComptonSmartValue $eui 'oui'; $ext=Get-ComptonSmartValue $eui 'ext_id'
    if ($null -eq $oui -or $null -eq $ext) { return $null }
    if ([decimal]$oui -lt 0 -or [decimal]$oui -gt 16777215 -or [decimal]$ext -lt 0 -or [decimal]$ext -gt 1099511627775) { return $null }
    $key=('{0:X6}{1:X10}' -f [uint64]$oui,[uint64]$ext).ToUpperInvariant()
    if ($key -eq '0000000000000000') { return $null }
    $size=Get-ComptonSmartValue $namespaces[0] 'size'; $bytes=Get-ComptonSmartValue $size 'bytes'
    if ($null -eq $bytes -or [decimal]$bytes -le 0) { return $null }
    $matches=@($PhysicalDisks | Where-Object {
        $windowsSerial=([string]$_.SerialNumber).Trim().TrimEnd('.')
        if ($windowsSerial -notmatch '^[0-9A-Fa-f_]+$') { return $false }
        $normalized=$windowsSerial.Replace('_','').ToUpperInvariant()
        $identity=($normalized.Length -eq 16 -and $normalized -eq $key) -or ($normalized.Length -eq 32 -and $normalized.EndsWith($key))
        $sizeMatches=([math]::Abs(([double]$_.SizeGB * 1073741824)-[double]$bytes) -le 16777216)
        $identity -and $sizeMatches -and ([string]$_.Model).Trim() -eq $model -and [string]$_.BusType -eq 'NVMe'
    })
    if ($matches.Count -eq 1) { return [pscustomobject]@{Disk=$matches[0]; Method='SingleNamespaceEUI64_Model_Capacity'} }
    return $null
}
function Update-ComptonNvmeSmart {
    param([object[]]$PhysicalDisks)
    $candidates=@(foreach ($dir in 'ProgramFiles','ProgramFilesX86') {
        $base=[Environment]::GetFolderPath($dir)
        if ($base) { Join-Path $base 'smartmontools\bin\smartctl.exe' }
    })
    $exe=$candidates | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    $nvmeDisks=@($PhysicalDisks | Where-Object { [string]$_.BusType -eq 'NVMe' })
    foreach ($disk in $nvmeDisks) {
        $disk | Add-Member -NotePropertyName NvmeSmart -NotePropertyValue ([pscustomobject]@{Status=$(if ($exe) {'NotMatched'} else {'SmartctlNotInstalled'}); CollectedUtc=[datetime]::UtcNow.ToString('o')}) -Force
    }
    if (-not $exe -or $nvmeDisks.Count -eq 0) { return }
    $timer=[Diagnostics.Stopwatch]::StartNew(); $reports=@(); $scanFailure=$null
    try {
        $scan=Invoke-ComptonSmartJson -Executable $exe -Arguments @('--scan-open','-j')
        $devices=@(Get-ComptonSmartValue $scan.Data 'devices' | Where-Object { (Get-ComptonSmartValue $_ 'type') -eq 'nvme' })
        foreach ($device in ($devices | Select-Object -First 8)) {
            if ($timer.Elapsed.TotalSeconds -ge 110) { break }
            $name=[string](Get-ComptonSmartValue $device 'name')
            if ($name -notmatch '^/dev/(sd[a-z]+|pd[0-9]+|nvme[0-9]+(?:n[0-9]+)?)$') { continue }
            try {
                $seconds=[math]::Min(15,[math]::Max(1,[math]::Floor(110-$timer.Elapsed.TotalSeconds)))
                $query=Invoke-ComptonSmartJson -Executable $exe -Arguments @('-x','-j','-d','nvme',$name) -Seconds $seconds
                $log=Get-ComptonSmartValue $query.Data 'nvme_smart_health_information_log'
                if ($null -eq $log) { throw 'No NVMe health log in smartctl JSON.' }
                $match=Get-ComptonNvmeMatch -Document $query.Data -PhysicalDisks $nvmeDisks
                if ($null -ne $match) { $reports += [pscustomobject]@{Match=$match; Query=$query; Name=$name} }
            } catch { Write-Log -Level 'WARN' -Message ('NVMe SMART read '+$name+': '+$_.Exception.Message) }
        }
        foreach ($disk in $nvmeDisks) {
            $mapped=@($reports | Where-Object { [object]::ReferenceEquals($_.Match.Disk,$disk) })
            if ($mapped.Count -ne 1) {
                $disk.NvmeSmart.Status=if ($mapped.Count -gt 1) {'AmbiguousDeviceReports'} else {'NoUniqueDeviceReport'}
                continue
            }
            $r=$mapped[0]; $doc=$r.Query.Data; $log=Get-ComptonSmartValue $doc 'nvme_smart_health_information_log'
            $threshold=Get-ComptonSmartValue $doc 'nvme_composite_temperature_threshold'
            $selfTest=Get-ComptonSmartValue $doc 'nvme_self_test_log'
            $lastTest=@(Get-ComptonSmartValue $selfTest 'table') | Select-Object -First 1
            $health=Get-ComptonSmartValue $doc 'smart_status'
            $record=[ordered]@{Status=$(if ($r.Query.Partial) {'ReportedWithCommandErrors'} else {'Reported'}); Source='smartctl NVMe SMART'; CollectedUtc=[datetime]::UtcNow.ToString('o'); Device=$r.Name; ExitStatus=$r.Query.ExitStatus; IdentityMatch=$r.Match.Method; ManufacturerSerial=(Get-ComptonSmartValue $doc 'serial_number'); SmartPassed=(Get-ComptonSmartValue $health 'passed'); LastSelfTest=$lastTest}
            $fields=@{CriticalWarning='critical_warning'; AvailableSparePercent='available_spare'; SpareThresholdPercent='available_spare_threshold'; EnduranceUsedPercent='percentage_used'; TemperatureC='temperature'; PowerOnHours='power_on_hours'; PowerCycles='power_cycles'; UnsafeShutdowns='unsafe_shutdowns'; MediaErrors='media_errors'; ErrorLogEntries='num_err_log_entries'; WarningTemperatureMinutes='warning_temp_time'; CriticalTemperatureMinutes='critical_comp_time'; DataUnitsRead='data_units_read'; DataUnitsWritten='data_units_written'; ControllerBusyMinutes='controller_busy_time'}
            foreach ($name in $fields.Keys) { $record[$name]=Get-ComptonSmartValue $log $fields[$name] }
            $record.WarningTemperatureC=Get-ComptonSmartValue $threshold 'warning'
            $record.CriticalTemperatureC=Get-ComptonSmartValue $threshold 'critical'
            # A Data Unit represents 1000*512 bytes. Decimal math avoids 64-bit overflow.
            foreach ($direction in @('Read','Written')) {
                $units=$record['DataUnits'+$direction]
                $record['Host'+$direction+'TB']=if ($null -ne $units) {[math]::Round(([decimal]$units*512000/1000000000000),3)} else {$null}
            }
            # Preserve Windows metrics and their identity; never relabel media errors as read errors.
            $original=[ordered]@{}
            foreach ($field in @('Wear','TemperatureC','PowerOnHours')) { $original[$field]=Get-ComptonSmartValue $disk $field }
            $disk | Add-Member -NotePropertyName WindowsReliability -NotePropertyValue ([pscustomobject]$original) -Force
            foreach ($pair in @(@('Wear','EnduranceUsedPercent'),@('TemperatureC','TemperatureC'),@('PowerOnHours','PowerOnHours'))) {
                $value=$record[$pair[1]]
                if ($null -ne $value) { $disk | Add-Member -NotePropertyName $pair[0] -NotePropertyValue $value -Force }
            }
            $disk.NvmeSmart=[pscustomobject]$record
            $critical=$record.CriticalWarning; $media=$record.MediaErrors
            if (($null -ne $critical -and [decimal]$critical -ne 0) -or $record.SmartPassed -eq $false -or ($null -ne $media -and [decimal]$media -gt 0)) {
                Add-Finding -Severity 'Critical' -Category 'Storage' -Check 'NvmeSmartHealth' -Message ('NVMe SMART reports a warning, failed assessment, or historical media errors on '+$disk.FriendlyName+'. Review current status and changes.') -Details $disk.NvmeSmart
            }
        }
    } catch {
        $scanFailure=$_.Exception.Message
        foreach ($disk in $nvmeDisks) { $disk.NvmeSmart.Status='ScanFailed'; $disk.NvmeSmart | Add-Member -NotePropertyName Error -NotePropertyValue $scanFailure -Force }
        Write-Log -Level 'WARN' -Message ('NVMe SMART collection unavailable: '+$scanFailure)
    }
}

function Get-SystemVolumePhysicalDisk {
    param([object[]]$PhysicalDisks)
    $result = [ordered]@{Drive=$env:SystemDrive; Status='Unresolved'; DiskNumber=$null; PhysicalSerialNumber=$null; Method=$null; Reason=$null}
    try {
        if ($env:SystemDrive -notmatch '^[A-Za-z]:$') { throw 'Cannot resolve the Windows drive letter.' }
        $osDisks = @(Get-Partition -DriveLetter $env:SystemDrive[0] -ErrorAction Stop | Get-Disk -ErrorAction Stop)
        if ($osDisks.Count -ne 1) { throw 'The Windows volume does not resolve to exactly one OS disk.' }
        $disk=$osDisks[0]; $result.DiskNumber=$disk.Number
        $serial=([string]$disk.SerialNumber).Trim()
        # Never identify a physical drive by array order, model name, or DeviceId alone.
        if ([string]::IsNullOrWhiteSpace($serial)) { throw 'The Windows disk did not report a serial number.' }
        if ([string]$disk.BusType -match 'RAID|Spaces|Virtual|iSCSI') { throw 'The Windows volume is presented through RAID, storage spaces or virtual storage; physical association is not verified.' }
        $matched=@($PhysicalDisks | Where-Object { ([string]$_.SerialNumber).Trim() -eq $serial })
        if ($matched.Count -ne 1) { throw 'No unique serial-number match between the Windows volume and the physical disk inventory.' }
        $result.Status='Matched'; $result.PhysicalSerialNumber=$serial; $result.Method='Get-Partition (Windows volume) -> Get-Disk -> unique physical serial'
    } catch { $result.Reason=$_.Exception.Message }
    [pscustomobject]$result
}

function Add-StorageHardwareObservations {
    param([object[]]$PhysicalDisks)
    $now=[datetime]::UtcNow
    $snapshotPath=Join-Path $LogDirectory '14_StorageHardwareHealth.previous.json'
    $previous=$null
    if (!$PhysicalDisks -or -not $PhysicalDisks.Count) { return }
    try {
        if (Test-Path -LiteralPath $snapshotPath) {
            $candidate=Get-Content -LiteralPath $snapshotPath -Encoding UTF8 -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ((Get-ObjectPropertyValueSafe $candidate 'ComputerName') -eq $env:COMPUTERNAME) { $previous=$candidate }
        }
    } catch { Write-Log -Level WARN -Message 'Prior storage observation unreadable. No deltas calculated.' }
    foreach ($disk in $PhysicalDisks) {
        $disk | Add-Member -NotePropertyName HealthCollectedUtc -NotePropertyValue $now.ToString('o') -Force
        $trend=[ordered]@{Status='NoComparablePriorObservation'; PreviousUtc=$null; ElapsedHours=$null; Deltas=@(); Notes='Two retained local observations, not a lifetime trend or failure prediction. Deep Freeze can roll back the baseline.'}
        $serial=([string]$disk.SerialNumber).Trim()
        if ($previous -and $serial) {
            try {
                $oldRows=@($previous.Disks | Where-Object { ([string]$_.SerialNumber).Trim() -eq $serial -and $_.Model -eq $disk.Model })
                $sameNow=@($PhysicalDisks | Where-Object { ([string]$_.SerialNumber).Trim() -eq $serial })
                $oldTime=ConvertTo-InventoryUtc $previous.CollectedUtc
                if ($oldRows.Count -eq 1 -and $sameNow.Count -eq 1 -and $oldTime -lt $now -and $oldTime -ge $now.AddDays(-45)) {
                    $trend.PreviousUtc=$oldTime.ToString('o'); $trend.ElapsedHours=[math]::Round(($now-$oldTime).TotalHours,2)
                    $deltas=@()
                    foreach ($field in @('Wear','ReadErrorsUncorrected','WriteErrorsUncorrected','ReadErrorsTotal','WriteErrorsTotal')) {
                        if ($field -eq 'Wear') {
                            $oldSmart=Get-ComptonSmartValue $oldRows[0] 'NvmeSmart'
                            $newSmart=Get-ComptonSmartValue $disk 'NvmeSmart'
                            $oldDirect=([string](Get-ComptonSmartValue $oldSmart 'Status') -match '^Reported' -and $null -ne (Get-ComptonSmartValue $oldSmart 'EnduranceUsedPercent'))
                            $newDirect=([string](Get-ComptonSmartValue $newSmart 'Status') -match '^Reported' -and $null -ne (Get-ComptonSmartValue $newSmart 'EnduranceUsedPercent'))
                            if ($oldDirect -ne $newDirect) { continue }
                            if ($oldDirect -and (!$oldSmart.ManufacturerSerial -or $oldSmart.ManufacturerSerial -ne $newSmart.ManufacturerSerial)) { continue }
                        }
                        $before=Get-ObjectPropertyValueSafe -InputObject $oldRows[0] -Name $field
                        $after=Get-ObjectPropertyValueSafe -InputObject $disk -Name $field
                        if ($null -ne $before -and $null -ne $after) {
                            $change=[decimal]$after-[decimal]$before
                            $deltas += [pscustomobject]@{Metric=$field; Delta=$(if ($change -ge 0) {$change} else {$null}); Status=$(if ($change -ge 0) {'Compared'} else {'CounterDecreasedOrReset'})}
                        }
                    }
                    $oldSmart=Get-ComptonSmartValue $oldRows[0] 'NvmeSmart'
                    $newSmart=Get-ComptonSmartValue $disk 'NvmeSmart'
                    if ((Get-ComptonSmartValue $oldSmart 'ManufacturerSerial') -and [string](Get-ComptonSmartValue $oldSmart 'Status') -match '^Reported' -and [string](Get-ComptonSmartValue $newSmart 'Status') -match '^Reported' -and (Get-ComptonSmartValue $oldSmart 'ManufacturerSerial') -eq (Get-ComptonSmartValue $newSmart 'ManufacturerSerial')) {
                        foreach ($metric in @('MediaErrors','ErrorLogEntries','UnsafeShutdowns','DataUnitsWritten')) {
                            $oldValue=Get-ComptonSmartValue $oldSmart $metric; $newValue=Get-ComptonSmartValue $newSmart $metric
                            if ($null -ne $oldValue -and $null -ne $newValue) {
                                $delta=[decimal]$newValue-[decimal]$oldValue
                                $deltas += [pscustomobject]@{Metric=('NVMe'+$metric); Delta=$(if ($delta -ge 0) {$delta} else {$null}); Status=$(if ($delta -ge 0) {'Compared'} else {'CounterDecreasedOrReset'})}
                            }
                        }
                    }
                    $trend.Deltas=$deltas
                    if (@($deltas | Where-Object Status -eq 'Compared').Count) { $trend.Status='Compared' }
                    elseif ($deltas.Count) { $trend.Status='CounterDecreasedOrReset' }
                }
            } catch { $trend.Status='PriorObservationInvalid' }
        }
        $disk | Add-Member -NotePropertyName ReliabilityTrend -NotePropertyValue ([pscustomobject]$trend) -Force
        $disk | Add-Member -NotePropertyName WearInterpretation -NotePropertyValue 'Reported endurance used (%); 100 reaches the estimated endurance limit. Not a prediction of remaining time.' -Force
        $uncorrected=@('ReadErrorsUncorrected','WriteErrorsUncorrected') | Where-Object { $value=Get-ObjectPropertyValueSafe -InputObject $disk -Name $_; $null -ne $value -and [decimal]$value -gt 0 }
        if (@($uncorrected).Count -gt 0) {
            Add-Finding -Severity 'Critical' -Category 'Storage' -Check 'DiskUncorrectedErrors' -Message ("Disk {0} reports lifetime uncorrected errors; inspect current evidence and trend. Historical errors alone do not date a failure." -f $disk.FriendlyName) -Details $disk
        }
    }
    try {
        $snapshot=[ordered]@{ComputerName=$env:COMPUTERNAME;CollectedUtc=$now.ToString('o');Disks=$PhysicalDisks}
        Write-JsonAtomically -Path $snapshotPath -Json ($snapshot | ConvertTo-Json -Depth 8)
    } catch { Write-Log -Level 'WARN' -Message ('Storage trend baseline not saved: '+$_.Exception.Message) }
}

function Get-DiskHealth {
    $volumes = @()
    $diskUsageDiagnostics = New-Object 'System.Collections.Generic.List[object]'
    $diskDriveMetadata = @(Get-DiskDriveMetadata)
    $logicalDisks = Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3'

    foreach ($disk in $logicalDisks) {
        $usageKnown=($null -ne $disk.Size -and $disk.Size -gt 0 -and $null -ne $disk.FreeSpace -and
            $disk.FreeSpace -ge 0 -and $disk.FreeSpace -le $disk.Size)
        if (-not $usageKnown) {
            Add-Finding -Severity Warning -Category Collection -Check DiskCapacity -Message "Space usage unavailable for $($disk.DeviceID)."
            $volumes += [pscustomobject]@{DriveLetter=$disk.DeviceID;VolumeName=$disk.VolumeName;FileSystem=$disk.FileSystem;SizeGB=$null;UsedGB=$null;FreeGB=$null;UsedPercent=$null;Compressed=$null}
            continue
        }
        $used=[double]$disk.Size - [double]$disk.FreeSpace
        $usedPercent=($used / [double]$disk.Size) * 100
        $severity='Healthy'
        if ($usedPercent -ge $DiskCriticalPercent) {
            $severity = 'Critical'
        } elseif ($null -ne $usedPercent -and $usedPercent -gt $DiskWarningPercent) {
            $severity = 'Warning'
        }

        $diskDetails = [ordered]@{
            Drive=[string]$disk.DeviceID; SizeBytes=[long]$disk.Size; FreeBytes=[long]$disk.FreeSpace
            UsedPercent=$usedPercent; WarningThresholdPercent=$DiskWarningPercent; CriticalThresholdPercent=$DiskCriticalPercent
            ThresholdExceeded=[bool]($null -ne $usedPercent -and $usedPercent -gt $DiskWarningPercent)
            Diagnostic=$null; DiagnosticPath=$null; DiagnosticError=$null
        }
        if (!$script:Light14 -and (!$InventoryOnly -or $diskDetails.ThresholdExceeded -or $severity -eq 'Critical')) {
            try {
                $diskDetails.Diagnostic = Get-DiskUsageDiagnostic -DeviceId $disk.DeviceID -TimeoutSeconds $(if ($InventoryOnly) { $DiskDiagnosticTimeoutSeconds } else { $WeeklyDiskScanTimeoutSeconds }) -Top 20 -VolumeSizeBytes $disk.Size -VolumeFreeBytes $disk.FreeSpace -WarningThresholdPercent $DiskWarningPercent
                $diskUsageDiagnostics.Add($diskDetails.Diagnostic)
                $diskDetails.DiagnosticPath = Save-DiskUsageDiagnostic -Diagnostic $diskDetails.Diagnostic
            } catch {
                $diskDetails.DiagnosticError = $_.Exception.Message
                if ($null -eq $diskDetails.Diagnostic) {
                    # Retain an explicit failed-volume record instead of silently omitting it.
                    $failedScan=[pscustomobject]@{Drive=[string]$disk.DeviceID;SizeBytes=[long]$disk.Size;FreeBytes=[long]$disk.FreeSpace;UsedPercent=$usedPercent;CollectedUtc=[datetime]::UtcNow.ToString('o');Status='Failed';Truncated=$false;FilesScanned=0;DirectoriesScanned=0;EnumerationErrorCount=1;SkippedReparsePointCount=0;LargeDirectoryCount=0;LargeFileCount=0;LargeDirectoriesCapped=$false;LargeFilesCapped=$false;LargeDirectoryThresholdBytes=[long]($LargeDirectoryGB*1GB);LargeFileThresholdBytes=[long]($LargeFileMB*1MB);MeasurementNotes=$diskDetails.DiagnosticError;TopLevelDirectories=@();LargestDirectories=@();DirectoryBreakdown=@();LargeDirectories=@();LargestFiles=@();RootFiles=@();LargeFiles=@()}
                    $diskUsageDiagnostics.Add($failedScan)
                }
            }
            Write-Log -Level $(if ($diskDetails.ThresholdExceeded) { 'WARN' } else { 'INFO' }) -Message ("DISK_USAGE_OBSERVATION|Drive={0}|UsedPercent={1:N2}|ThresholdPercent={2}|ThresholdExceeded={3}|Report={4}|Error={5}" -f $disk.DeviceID,$usedPercent,$DiskWarningPercent,$diskDetails.ThresholdExceeded,$diskDetails.DiagnosticPath,$diskDetails.DiagnosticError)
        }

        Add-Finding -Severity $severity -Category 'Storage' `
            -Check ('DiskUtilization:{0}' -f $disk.DeviceID) `
            -Message ("Drive {0} is {1}% used." -f $disk.DeviceID, $usedPercent) `
            -Value $usedPercent -Details ([pscustomobject]$diskDetails)

        $volumes += [pscustomobject]@{
            DriveLetter      = $disk.DeviceID
            VolumeName       = $disk.VolumeName
            FileSystem       = $disk.FileSystem
            SizeGB           = [math]::Round($disk.Size / 1GB, 2)
            UsedGB           = [math]::Round($used / 1GB, 2)
            FreeGB           = [math]::Round($disk.FreeSpace / 1GB, 2)
            UsedPercent      = $usedPercent
            Compressed       = [bool]$disk.Compressed
        }
    }

    $physical = @()
    $physicalCandidates = @()
    if (Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue) { $physicalCandidates = @(Get-PhysicalDisk -ErrorAction SilentlyContinue) }
    if ($physicalCandidates.Count -gt 0) {
        foreach ($pd in $physicalCandidates) {
            $reliability = $null
            $reliabilityError = $null
            try {
                $reliability = Get-StorageReliabilityCounter -PhysicalDisk $pd -ErrorAction Stop
            } catch { $reliabilityError = $_.Exception.Message }

            $healthSeverity = if ($pd.HealthStatus -eq 'Healthy') { 'Healthy' } elseif ([string]$pd.HealthStatus -match 'Unhealthy') { 'Critical' } else { 'Warning' }
            Add-Finding -Severity $healthSeverity -Category 'Storage' `
                -Check ('PhysicalDisk:{0}' -f $pd.FriendlyName) `
                -Message ("Physical disk {0} health is {1}." -f $pd.FriendlyName, $pd.HealthStatus) `
                -Value $pd.HealthStatus

            $matchingWmi=$null
            if (-not [string]::IsNullOrWhiteSpace([string]$pd.SerialNumber)) {
                $matchedRows=@($diskDriveMetadata | Where-Object {
                    ([string]$_.SerialNumber).Trim() -eq ([string]$pd.SerialNumber).Trim()
                })
                if ($matchedRows.Count -eq 1) { $matchingWmi=$matchedRows[0] }
            }

            $pdManufacturer = Get-ObjectPropertyValueSafe -InputObject $pd -Name 'Manufacturer'
            $pdModel = Get-ObjectPropertyValueSafe -InputObject $pd -Name 'Model'
            if ([string]::IsNullOrWhiteSpace([string]$pdModel)) { $pdModel = $pd.FriendlyName }

            $manufacturer = Get-StorageManufacturerFromModel `
                -Manufacturer $(if ($pdManufacturer) { [string]$pdManufacturer } elseif ($matchingWmi) { [string]$matchingWmi.Manufacturer } else { $null }) `
                -Model ([string]$pdModel) `
                -FriendlyName ([string]$pd.FriendlyName) `
                -PnpDeviceId $(if ($matchingWmi) { [string]$matchingWmi.PnpDeviceId } else { $null })

            $diskNumber = Get-ObjectPropertyValueSafe -InputObject $pd -Name 'DeviceId'
            $diskObject = $null
            if ($null -ne $diskNumber -and (Get-Command Get-Disk -ErrorAction SilentlyContinue)) {
                try { $diskObject = Get-Disk -Number ([int]$diskNumber) -ErrorAction Stop } catch { }
            }

            $physical += [pscustomobject]@{
                DiskNumber             = $diskNumber
                DeviceId               = if ($matchingWmi) { $matchingWmi.DeviceId } else { $null }
                PnpDeviceId            = if ($matchingWmi) { $matchingWmi.PnpDeviceId } else { $null }
                FriendlyName           = $pd.FriendlyName
                Manufacturer           = $manufacturer
                RawManufacturer        = if ($pdManufacturer) { [string]$pdManufacturer } elseif ($matchingWmi) { [string]$matchingWmi.Manufacturer } else { $null }
                Model                  = [string]$pdModel
                SerialNumber           = ([string]$pd.SerialNumber).Trim()
                FirmwareVersion        = $pd.FirmwareVersion
                FirmwareRevisionWmi    = if ($matchingWmi) { $matchingWmi.FirmwareRevision } else { $null }
                MediaType              = [string]$pd.MediaType
                BusType                = [string]$pd.BusType
                InterfaceType          = if ($matchingWmi) { $matchingWmi.InterfaceType } else { $null }
                SizeGB                 = [math]::Round([double]$pd.Size / 1GB, 2)
                HealthStatus           = [string]$pd.HealthStatus
                OperationalStatus      = New-StringArrayForJson -InputObject @($pd.OperationalStatus | ForEach-Object { [string]$_ })
                PartitionStyle         = if ($diskObject) { [string]$diskObject.PartitionStyle } else { $null }
                IsBoot                 = if ($diskObject) { [bool]$diskObject.IsBoot } else { $null }
                IsSystem               = if ($diskObject) { [bool]$diskObject.IsSystem } else { $null }
                IsOffline              = if ($diskObject) { [bool]$diskObject.IsOffline } else { $null }
                IsReadOnly             = if ($diskObject) { [bool]$diskObject.IsReadOnly } else { $null }
                NumberOfPartitions     = if ($matchingWmi) { $matchingWmi.Partitions } elseif ($diskObject) { $diskObject.NumberOfPartitions } else { $null }
                ReliabilityStatus      = if ($reliability) { 'Reported' } else { 'Unavailable' }
                ReliabilityError       = $reliabilityError
                ReliabilitySource      = 'Get-StorageReliabilityCounter'
                TemperatureLimitC      = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'TemperatureMax' } else { $null }
                ReadErrorsCorrected    = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'ReadErrorsCorrected' } else { $null }
                ReadErrorsUncorrected  = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'ReadErrorsUncorrected' } else { $null }
                WriteErrorsCorrected   = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'WriteErrorsCorrected' } else { $null }
                WriteErrorsUncorrected = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'WriteErrorsUncorrected' } else { $null }
                ReadLatencyMaxMs       = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'ReadLatencyMax' } else { $null }
                WriteLatencyMaxMs      = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'WriteLatencyMax' } else { $null }
                FlushLatencyMaxMs      = if ($reliability) { Get-ObjectPropertyValueSafe -InputObject $reliability -Name 'FlushLatencyMax' } else { $null }
                Wear                   = if ($reliability) { Get-ObjectPropertyValueSafe $reliability 'Wear' } else { $null }
                TemperatureC           = if ($reliability) { Get-ObjectPropertyValueSafe $reliability 'Temperature' } else { $null }
                ReadErrorsTotal        = if ($reliability) { Get-ObjectPropertyValueSafe $reliability 'ReadErrorsTotal' } else { $null }
                WriteErrorsTotal       = if ($reliability) { Get-ObjectPropertyValueSafe $reliability 'WriteErrorsTotal' } else { $null }
                PowerOnHours           = if ($reliability) { Get-ObjectPropertyValueSafe $reliability 'PowerOnHours' } else { $null }
            }
        }
    } else {
        foreach ($drive in Get-CimInstance Win32_DiskDrive) {
            $manufacturer = Get-StorageManufacturerFromModel `
                -Manufacturer ([string]$drive.Manufacturer) `
                -Model ([string]$drive.Model) `
                -FriendlyName ([string]$drive.Model) `
                -PnpDeviceId ([string]$drive.PNPDeviceID)

            $diskObject = $null
            if ((Get-Command Get-Disk -ErrorAction SilentlyContinue) -and $null -ne $drive.Index) {
                try { $diskObject = Get-Disk -Number ([int]$drive.Index) -ErrorAction Stop } catch { }
            }

            $physical += [pscustomobject]@{
                DiskNumber          = $drive.Index
                DeviceId            = $drive.DeviceID
                PnpDeviceId         = $drive.PNPDeviceID
                FriendlyName        = $drive.Model
                Manufacturer        = $manufacturer
                RawManufacturer     = $drive.Manufacturer
                Model               = $drive.Model
                SerialNumber        = ([string]$drive.SerialNumber).Trim()
                FirmwareVersion     = $drive.FirmwareRevision
                FirmwareRevisionWmi = $drive.FirmwareRevision
                MediaType           = $drive.MediaType
                BusType             = if ($diskObject) { [string]$diskObject.BusType } else { $drive.InterfaceType }
                InterfaceType       = $drive.InterfaceType
                SizeGB              = [math]::Round([double]$drive.Size / 1GB, 2)
                HealthStatus        = if ($drive.Status -eq 'OK') { 'Healthy' } else { $drive.Status }
                OperationalStatus   = New-StringArrayForJson -InputObject @($drive.Status)
                PartitionStyle      = if ($diskObject) { [string]$diskObject.PartitionStyle } else { $null }
                IsBoot              = if ($diskObject) { [bool]$diskObject.IsBoot } else { $null }
                IsSystem            = if ($diskObject) { [bool]$diskObject.IsSystem } else { $null }
                IsOffline           = if ($diskObject) { [bool]$diskObject.IsOffline } else { $null }
                IsReadOnly          = if ($diskObject) { [bool]$diskObject.IsReadOnly } else { $null }
                NumberOfPartitions  = $drive.Partitions
                ReliabilityStatus   = 'Unavailable'
                ReliabilityError    = 'WMI fallback: Windows physical disk reliability counters unavailable.'
                ReliabilitySource   = 'Win32_DiskDrive fallback'
                Wear                = $null
                TemperatureC        = $null
                ReadErrorsTotal     = $null
                WriteErrorsTotal    = $null
                PowerOnHours        = $null
            }
        }
    }

    Update-ComptonNvmeSmart -PhysicalDisks $physical
    if (-not $physical.Count) {
        Add-Finding -Severity Warning -Category Collection -Check PhysicalDiskInventory -Message 'No physical disks were returned. Previous storage observations retained.'
    }
    foreach ($physicalDisk in $physical) {
        $reliabilityProblems = @()
        if ($null -ne $physicalDisk.Wear -and [double]$physicalDisk.Wear -ge 90) { $reliabilityProblems += ('wear={0}%' -f $physicalDisk.Wear) }
        if ($null -ne $physicalDisk.TemperatureC -and [double]$physicalDisk.TemperatureC -ge 60) { $reliabilityProblems += ('temperature={0}C' -f $physicalDisk.TemperatureC) }
        # Total/corrected errors remain inventory data; uncorrected errors are assessed separately.
        
        if ($reliabilityProblems.Count -gt 0) {
            Add-Finding -Severity 'Warning' -Category 'Storage' -Check 'DiskReliability' `
                -Message ("Disk {0} reliability warning: {1}." -f $physicalDisk.FriendlyName,($reliabilityProblems -join '; ')) `
                -Value $physicalDisk.FriendlyName -Details $physicalDisk
        }
    }

    Add-StorageHardwareObservations -PhysicalDisks $physical
    $hardwareEvents = Get-StorageHardwareEvents
    foreach ($group in @($hardwareEvents.Groups)) {
        if ($group.Status -eq 'Collected' -and $group.Count -gt 0) {
            Add-Finding -Severity 'Warning' -Category 'Storage' -Check ('HardwareEvents:'+ $group.Category) -Message ('Recent system-wide '+$group.Category+' evidence; not attributed to an individual drive.') -Value $group.Count -Details $group
        }
    }
    $systemAssociation = Get-SystemVolumePhysicalDisk -PhysicalDisks $physical
    $primaryDisk=$null
    if ($systemAssociation.Status -eq 'Matched') {
        $primaryDisk=$physical | Where-Object { ([string]$_.SerialNumber).Trim() -eq $systemAssociation.PhysicalSerialNumber } | Select-Object -First 1
    }
    $camWal = Get-CapabilityAccessManagerHealth

    [pscustomobject]@{
        HealthCollectedUtc      = [datetime]::UtcNow.ToString('o')
        HardwareHealthVersion   = '1.0.0'
        SystemVolumeAssociation = $systemAssociation
        HardwareEvents          = $hardwareEvents
        DiskUsageDiagnostics    = New-ObjectArrayForJson -InputObject @($diskUsageDiagnostics.ToArray())
        Volumes                 = New-ObjectArrayForJson -InputObject $volumes
        PhysicalDisks           = New-ObjectArrayForJson -InputObject $physical
        PhysicalDiskCount       = $physical.Count
        PrimaryDiskManufacturer = if ($primaryDisk) { $primaryDisk.Manufacturer } else { $null }
        PrimaryDiskModel        = if ($primaryDisk) { $primaryDisk.Model } else { $null }
        PrimaryDiskBusType      = if ($primaryDisk) { $primaryDisk.BusType } else { $null }
        PrimaryDiskSizeGB       = if ($primaryDisk) { $primaryDisk.SizeGB } else { $null }
        CapabilityAccessManager = $camWal
    }
}


function Get-CapabilityAccessManagerHealth {
    $camDirectory = Join-Path $env:ProgramData 'Microsoft\Windows\CapabilityAccessManager'
    $camWalPath = Join-Path $camDirectory 'CapabilityAccessManager.db-wal'

    $result = [ordered]@{
        Path                 = $camWalPath
        Exists               = $false
        SizeBytes            = 0
        SizeMB               = 0
        SizeGB               = 0
        LastWriteTime        = $null
        SystemDrive          = $env:SystemDrive
        SystemDriveSizeGB    = $null
        PercentOfSystemDrive = 0
        WarningThresholdGB   = $CapabilityAccessManagerWarningGB
        CriticalThresholdGB  = $CapabilityAccessManagerCriticalGB
        Status               = 'Healthy'
        InspectionStatus     = 'NotPresent'
        Error                = $null
    }

    try {
        $systemDisk = Get-CimInstance Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $env:SystemDrive) -ErrorAction SilentlyContinue
        if ($systemDisk -and $systemDisk.Size) {
            $result.SystemDriveSizeGB = [math]::Round([double]$systemDisk.Size / 1GB, 2)
        }

        if (Test-Path -LiteralPath $camWalPath -PathType Leaf -ErrorAction Stop) {
            $file = Get-Item -LiteralPath $camWalPath -Force -ErrorAction Stop
            $sizeBytes = [double]$file.Length
            $sizeGB = $sizeBytes / 1GB

            $result.Exists        = $true
            $result.InspectionStatus = 'Inspected'
            $result.SizeBytes     = [int64]$file.Length
            $result.SizeMB        = [math]::Round($sizeBytes / 1MB, 2)
            $result.SizeGB        = [math]::Round($sizeGB, 3)
            $result.LastWriteTime = $file.LastWriteTimeUtc.ToString('o')

            if ($systemDisk -and $systemDisk.Size -gt 0) {
                $result.PercentOfSystemDrive = [math]::Round(($sizeBytes / [double]$systemDisk.Size) * 100, 3)
            }

            if ($sizeGB -ge $CapabilityAccessManagerCriticalGB) {
                $result.Status = 'Critical'
            } elseif ($sizeGB -ge $CapabilityAccessManagerWarningGB) {
                $result.Status = 'Warning'
            }
        }

        $message = if (-not $result.Exists) {
            'CapabilityAccessManager.db-wal was not present.'
        } else {
            'CapabilityAccessManager.db-wal size is {0} GB ({1}% of {2}).' -f `
                $result.SizeGB, $result.PercentOfSystemDrive, $result.SystemDrive
        }

        Add-Finding -Severity $result.Status -Category 'Storage' `
            -Check 'CapabilityAccessManagerDbWal' -Message $message -Value $result.SizeGB

        Write-Log -Level 'INFO' -Message ("CAM WAL check: status={0}; exists={1}; sizeGB={2}; percentOfSystemDrive={3}; path={4}" -f `
            $result.Status, $result.Exists, $result.SizeGB, $result.PercentOfSystemDrive, $camWalPath)
    } catch {
        $result.Error = $_.Exception.Message
        $isAccessDenied = ($_.Exception -is [System.UnauthorizedAccessException]) -or
            ($_.Exception.Message -match '(?i)access (?:is )?denied|unauthorized')

        if ($isAccessDenied) {
            # The WAL can be protected or exclusively held by Capability Access Manager.
            # Lack of metadata access does not establish that it is oversized or unhealthy.
            $result.Status = 'Unknown'
            $result.InspectionStatus = 'AccessDenied'
            Add-Finding -Severity 'Info' -Category 'Storage' `
                -Check 'CapabilityAccessManagerDbWalInspection' `
                -Message 'CapabilityAccessManager.db-wal metadata access was denied; size health is unknown and no storage warning was raised.' `
                -Value 'AccessDenied' -Details ([pscustomobject]$result) `
                -FingerprintComponents @('AccessDenied')
            Write-Log -Level 'INFO' -Message ("CAM WAL metadata access denied; recorded as informational. Path={0}; Error={1}" -f $camWalPath, $_.Exception.Message)
        }
        else {
            $result.Status = 'Warning'
            $result.InspectionStatus = 'Failed'
            Add-Finding -Severity 'Warning' -Category 'Storage' `
                -Check 'CapabilityAccessManagerDbWal' `
                -Message ("CapabilityAccessManager.db-wal could not be inspected: {0}" -f $_.Exception.Message) `
                -Details ([pscustomobject]$result)
            Write-Log -Level 'WARN' -Message ("CAM WAL check failed: {0}" -f $_.Exception.Message)
        }
    }

    [pscustomobject]$result
}

function Get-DeviceProblemDescription {
    [CmdletBinding()]
    param([AllowNull()]$ProblemCode)

    if ($null -eq $ProblemCode) { return 'Problem code unavailable' }

    switch ([int]$ProblemCode) {
        0  { 'Device is working properly' }
        1  { 'Device is not configured correctly' }
        3  { 'Driver may be corrupted or the system may be low on resources' }
        9  { 'Device identification or firmware reported invalid information' }
        10 { 'Device cannot start' }
        12 { 'Device cannot find enough free resources' }
        14 { 'Computer restart is required' }
        16 { 'Windows cannot identify all resources used by this device' }
        18 { 'Drivers must be reinstalled' }
        19 { 'Registry configuration information is incomplete or damaged' }
        21 { 'Windows is removing this device' }
        22 { 'Device is disabled' }
        24 { 'Device is not present, not working properly, or lacks installed drivers' }
        28 { 'Drivers are not installed' }
        29 { 'Device firmware did not provide required resources' }
        31 { 'Device is not working properly because Windows cannot load required drivers' }
        32 { 'Driver service start type is disabled' }
        33 { 'Windows cannot determine required resources' }
        34 { 'Windows cannot determine device settings' }
        35 { 'Computer firmware lacks enough information to configure the device' }
        36 { 'Device is requesting a PCI interrupt but is configured for an ISA interrupt' }
        37 { 'Windows cannot initialize the device driver' }
        38 { 'Windows cannot load the driver because a previous instance remains in memory' }
        39 { 'Windows cannot load the driver because it is missing or corrupted' }
        40 { 'Windows cannot access the device because registry service information is missing or incorrect' }
        41 { 'Windows loaded the driver but cannot find the hardware device' }
        42 { 'Duplicate device is already running' }
        43 { 'Windows stopped the device because it reported problems' }
        44 { 'An application or service shut down the device' }
        45 { 'Device is not currently connected' }
        46 { 'Windows cannot access the device because the operating system is shutting down' }
        47 { 'Device is prepared for safe removal' }
        48 { 'Device software was blocked because it is known to have problems' }
        49 { 'Windows cannot start new hardware because the system hive is too large' }
        50 { 'Windows cannot apply all device properties' }
        51 { 'Device is waiting on another device or set of devices' }
        52 { 'Windows cannot verify the digital signature for the required drivers' }
        53 { 'Device is reserved for use by the Windows kernel debugger' }
        54 { 'Device failed and is undergoing a reset' }
        default { 'Unknown Device Manager problem code' }
    }
}

function Get-DeviceManagerHealth {
    $devices = @()
    $informationalDegraded = @()
    $remediationCandidates = @()

    # CIM supplies manufacturer, service, hardware IDs, and configuration status.
    # Win32_PnPSignedDriver supplies the installed driver package metadata.
    $cimDevices = @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue)
    $signedDrivers = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue)
    $cimByInstanceId = @{}
    $driverByDeviceId = @{}

    foreach ($cimDevice in $cimDevices) {
        $key = [string]$cimDevice.PNPDeviceID
        if (-not [string]::IsNullOrWhiteSpace($key)) { $cimByInstanceId[$key] = $cimDevice }
    }
    foreach ($signedDriver in $signedDrivers) {
        $key = [string]$signedDriver.DeviceID
        if (-not [string]::IsNullOrWhiteSpace($key)) { $driverByDeviceId[$key] = $signedDriver }
    }

    if (Get-Command Get-PnpDevice -ErrorAction SilentlyContinue) {
        $presentDevices = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue)

        foreach ($device in $presentDevices) {
            $problemCode = $null
            try { $problemCode = [int]$device.Problem } catch { $problemCode = $null }

            $instanceId = [string]$device.InstanceId
            $cimDevice = if ($cimByInstanceId.ContainsKey($instanceId)) { $cimByInstanceId[$instanceId] } else { $null }
            $signedDriver = if ($driverByDeviceId.ContainsKey($instanceId)) { $driverByDeviceId[$instanceId] } else { $null }
            $driverDate = if ($signedDriver -and $signedDriver.DriverDate) {
                $parsedDriverDate = Convert-CimDate $signedDriver.DriverDate
                if ($parsedDriverDate) { $parsedDriverDate.ToUniversalTime().ToString('o') } else { $null }
            } else { $null }

            $entry = [pscustomobject][ordered]@{
                FriendlyName        = if ($device.FriendlyName) { [string]$device.FriendlyName } elseif ($cimDevice) { [string]$cimDevice.Name } else { $instanceId }
                Class               = [string]$device.Class
                InstanceId          = $instanceId
                Status              = [string]$device.Status
                Present             = $true
                ProblemCode         = $problemCode
                ProblemDescription  = Get-DeviceProblemDescription -ProblemCode $problemCode
                Manufacturer        = if ($cimDevice) { [string]$cimDevice.Manufacturer } elseif ($signedDriver) { [string]$signedDriver.Manufacturer } else { $null }
                Service             = if ($cimDevice) { [string]$cimDevice.Service } else { $null }
                ErrorDescription    = if ($cimDevice) { [string]$cimDevice.ErrorDescription } else { $null }
                ConfigManagerUserConfig = if ($cimDevice) { [bool]$cimDevice.ConfigManagerUserConfig } else { $null }
                HardwareIds         = New-StringArrayForJson -InputObject $(if ($cimDevice) { $cimDevice.HardwareID } else { @() })
                CompatibleIds       = New-StringArrayForJson -InputObject $(if ($cimDevice) { $cimDevice.CompatibleID } else { @() })
                DriverProvider      = if ($signedDriver) { [string]$signedDriver.DriverProviderName } else { $null }
                DriverVersion       = if ($signedDriver) { [string]$signedDriver.DriverVersion } else { $null }
                DriverDateUtc       = $driverDate
                InfName             = if ($signedDriver) { [string]$signedDriver.InfName } else { $null }
                DriverName          = if ($signedDriver) { [string]$signedDriver.DriverName } else { $null }
                IsSigned            = if ($signedDriver) { [bool]$signedDriver.IsSigned } else { $null }
                Signer              = if ($signedDriver) { [string]$signedDriver.Signer } else { $null }
            }

            if ($null -ne $problemCode -and $problemCode -ne 0) {
                $devices += $entry
            }
            elseif ($device.Status -ne 'OK') {
                $informationalDegraded += $entry
            }
        }
    }
    else {
        foreach ($cimDevice in $cimDevices) {
            $problemCode = $cimDevice.ConfigManagerErrorCode
            $instanceId = [string]$cimDevice.PNPDeviceID
            $signedDriver = if ($driverByDeviceId.ContainsKey($instanceId)) { $driverByDeviceId[$instanceId] } else { $null }
            $driverDate = if ($signedDriver -and $signedDriver.DriverDate) {
                $parsedDriverDate = Convert-CimDate $signedDriver.DriverDate
                if ($parsedDriverDate) { $parsedDriverDate.ToUniversalTime().ToString('o') } else { $null }
            } else { $null }

            $entry = [pscustomobject][ordered]@{
                FriendlyName        = [string]$cimDevice.Name
                Class               = [string]$cimDevice.PNPClass
                InstanceId          = $instanceId
                Status              = [string]$cimDevice.Status
                Present             = Get-ObjectPropertyValueSafe -InputObject $cimDevice -Name 'Present'
                ProblemCode         = $problemCode
                ProblemDescription  = Get-DeviceProblemDescription -ProblemCode $problemCode
                Manufacturer        = [string]$cimDevice.Manufacturer
                Service             = [string]$cimDevice.Service
                ErrorDescription    = [string]$cimDevice.ErrorDescription
                ConfigManagerUserConfig = [bool]$cimDevice.ConfigManagerUserConfig
                HardwareIds         = New-StringArrayForJson -InputObject $cimDevice.HardwareID
                CompatibleIds       = New-StringArrayForJson -InputObject $cimDevice.CompatibleID
                DriverProvider      = if ($signedDriver) { [string]$signedDriver.DriverProviderName } else { $null }
                DriverVersion       = if ($signedDriver) { [string]$signedDriver.DriverVersion } else { $null }
                DriverDateUtc       = $driverDate
                InfName             = if ($signedDriver) { [string]$signedDriver.InfName } else { $null }
                DriverName          = if ($signedDriver) { [string]$signedDriver.DriverName } else { $null }
                IsSigned            = if ($signedDriver) { [bool]$signedDriver.IsSigned } else { $null }
                Signer              = if ($signedDriver) { [string]$signedDriver.Signer } else { $null }
            }

            if ($null -ne $problemCode -and [int]$problemCode -ne 0) {
                $devices += $entry
            }
            elseif ($cimDevice.Status -and $cimDevice.Status -ne 'OK') {
                $informationalDegraded += $entry
            }
        }
    }

    if ($devices.Count -gt 0) {
        foreach ($problemDevice in $devices) {
            $deviceName = if ([string]::IsNullOrWhiteSpace([string]$problemDevice.FriendlyName)) { $problemDevice.InstanceId } else { $problemDevice.FriendlyName }
            $message = 'Device Manager problem: {0} ({1}) has Code {2}: {3}. Driver={4}; Provider={5}; INF={6}.' -f `
                $deviceName,
                $(if ([string]::IsNullOrWhiteSpace([string]$problemDevice.Class)) { 'Unknown class' } else { $problemDevice.Class }),
                $problemDevice.ProblemCode,
                $problemDevice.ProblemDescription,
                $(if ([string]::IsNullOrWhiteSpace([string]$problemDevice.DriverVersion)) { 'Unknown' } else { $problemDevice.DriverVersion }),
                $(if ([string]::IsNullOrWhiteSpace([string]$problemDevice.DriverProvider)) { 'Unknown' } else { $problemDevice.DriverProvider }),
                $(if ([string]::IsNullOrWhiteSpace([string]$problemDevice.InfName)) { 'Unknown' } else { $problemDevice.InfName })

            Add-Finding -Severity 'Warning' -Category 'Hardware' -Check 'DeviceManagerProblem' `
                -Message $message -Value $deviceName -Details $problemDevice `
                -FingerprintComponents @($problemDevice.InstanceId, $problemDevice.ProblemCode)

            if ([int]$problemDevice.ProblemCode -eq 43 -and [string]$problemDevice.Class -match '(?i)^USB$') {
                $observedUtc = (Get-Date).ToUniversalTime().ToString('o')
                $remediationClass = 'UsbDriverRepairCandidate'
                $remediationFingerprint = New-StableFingerprint -Namespace 'endpoint.health.remediation' -Components @(
                    $remediationClass,
                    'DeviceManagerProblem',
                    [string]$problemDevice.InstanceId,
                    [int]$problemDevice.ProblemCode
                )

                $evidence = [pscustomobject][ordered]@{
                    Check                   = 'DeviceManagerProblem'
                    Device                  = $problemDevice
                    RecommendedRepairScript = '05_Weekend_HP_Drivers_Update.ps1'
                    RecommendedActionId     = 'VendorDriverUpdate'
                    RecommendedFirstSteps   = [object[]]@(
                        'Run the approved vendor driver and firmware maintenance workflow after repeated detection.',
                        'Reboot and rerun script 14 to verify whether the same fingerprint remains.',
                        'If it persists, physically inspect or disconnect the USB device and test the port; usb.inf is a Microsoft inbox driver.'
                    )
                }

                $remediationCandidates += [pscustomobject][ordered]@{
                    Fingerprint          = $remediationFingerprint
                    FingerprintVersion   = '1'
                    FingerprintAlgorithm = 'SHA256'
                    RemediationClass     = $remediationClass
                    RemediationEligible  = $true
                    RemediationReason    = 'A present USB device reports Device Manager Code 43; run vendor driver maintenance only after recurrence is confirmed.'
                    OccurrenceCount      = 1
                    DistinctReportCount  = 0
                    FirstSeen            = $observedUtc
                    LastSeen             = $observedUtc
                    Evidence             = $evidence
                }
            }
        }
    }
    else {
        Add-Finding -Severity 'Healthy' -Category 'Hardware' -Check 'DeviceManagerProblems' `
            -Message 'No actionable Device Manager problems were detected.' -Value 0
    }

    if ($informationalDegraded.Count -gt 0) {
        Add-Finding -Severity 'Info' -Category 'Hardware' -Check 'DeviceManagerDegradedNonActionable' `
            -Message ("{0} degraded device(s) reported ProblemCode=0 and were not counted as actionable problems." -f $informationalDegraded.Count) `
            -Value $informationalDegraded.Count -Details $informationalDegraded
    }

    [pscustomobject]@{
        ProblemCount                 = $devices.Count
        Problems                     = New-ObjectArrayForJson -InputObject $devices
        DegradedNonActionableCount   = $informationalDegraded.Count
        DegradedNonActionableDevices = New-ObjectArrayForJson -InputObject $informationalDegraded
        RemediationCandidateCount    = $remediationCandidates.Count
        RemediationCandidates        = New-ObjectArrayForJson -InputObject $remediationCandidates
    }
}

function Get-UacHealth {
    $path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    $config = Get-ItemProperty -LiteralPath $path -Name EnableLUA -ErrorAction Stop
    $raw = $config.EnableLUA
    if ($null -eq $raw -or [string]$raw -notmatch '^[01]$') {
        throw 'UAC EnableLUA is missing or invalid; enabled state could not be verified.'
    }
    $enabled = ([int]$raw -eq 1)
    $details = [pscustomobject]@{
        EnableLUA = [int]$raw
        Enabled = $enabled
        RegistryPath = $path
        CheckedUtc = [datetime]::UtcNow.ToString('o')
        Remediation = 'Enable UAC through the approved policy and restart while thawed. No settings changed by this check.'
    }
    if ($enabled) {
        Add-Finding -Severity 'Healthy' -Category 'Security' -Check 'UAC' -Value $true -Details $details -Message 'User Account Control is enabled (EnableLUA=1).'
    }
    else {
        $message = 'User Account Control is disabled (EnableLUA=0). UAC is required; investigate policy or script changes and restore it, then restart while thawed.'
        Write-Log -Level 'ERROR' -Message $message
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'UAC' -Value $false -Details $details -Message $message
    }
    return $details
}

function Get-DefenderHealth {
    if (-not (Get-Command Get-MpComputerStatus -ErrorAction SilentlyContinue)) {
        Add-Finding -Severity 'Info' -Category 'Security' -Check 'Defender' `
            -Message 'Microsoft Defender cmdlets are unavailable.'
        return [pscustomobject]@{
            Available = $false
            Status    = 'Unavailable'
        }
    }

    $status = Get-MpComputerStatus
    $threats = @()
    if (Get-Command Get-MpThreatDetection -ErrorAction SilentlyContinue) {
        $threats = @(Get-MpThreatDetection -ErrorAction SilentlyContinue |
            Select-Object -First 20 ThreatID, InitialDetectionTime, LastThreatStatusChangeTime, ActionSuccess)
    }

    $healthy = [bool]$status.AntivirusEnabled -and
               [bool]$status.RealTimeProtectionEnabled -and
               -not [bool]$status.ComputerState

    $severity = if ($healthy) { 'Healthy' } else { 'Critical' }
    Add-Finding -Severity $severity -Category 'Security' -Check 'Defender' `
        -Message ("Defender antivirus enabled={0}; real-time protection enabled={1}." -f
            $status.AntivirusEnabled, $status.RealTimeProtectionEnabled)

    [pscustomobject]@{
        Available                         = $true
        AntivirusEnabled                  = [bool]$status.AntivirusEnabled
        AntispywareEnabled                = [bool]$status.AntispywareEnabled
        RealTimeProtectionEnabled         = [bool]$status.RealTimeProtectionEnabled
        BehaviorMonitorEnabled            = [bool]$status.BehaviorMonitorEnabled
        IoavProtectionEnabled             = [bool]$status.IoavProtectionEnabled
        NISEnabled                        = [bool]$status.NISEnabled
        AntivirusSignatureVersion         = $status.AntivirusSignatureVersion
        AntivirusSignatureLastUpdated     = if ($status.AntivirusSignatureLastUpdated) {
            ([datetime]$status.AntivirusSignatureLastUpdated).ToUniversalTime().ToString('o')
        } else { $null }
        QuickScanAge                      = $status.QuickScanAge
        FullScanAge                       = $status.FullScanAge
        RebootRequired                    = [bool]$status.RebootRequired
        IsTamperProtected                 = [bool]$status.IsTamperProtected
        RecentThreatDetections            = New-ObjectArrayForJson -InputObject $threats
        RecentThreatDetectionCount        = $threats.Count
    }
}

function Get-FirewallHealth {
    $profiles = @()
    if (Get-Command Get-NetFirewallProfile -ErrorAction SilentlyContinue) {
        foreach ($profile in Get-NetFirewallProfile) {
            $profiles += [pscustomobject]@{
                Name                   = [string]$profile.Name
                Enabled                = [bool]$profile.Enabled
                DefaultInboundAction   = [string]$profile.DefaultInboundAction
                DefaultOutboundAction  = [string]$profile.DefaultOutboundAction
                NotifyOnListen         = [bool]$profile.NotifyOnListen
                LogAllowed             = [bool]$profile.LogAllowed
                LogBlocked             = [bool]$profile.LogBlocked
                LogFileName            = $profile.LogFileName
            }
        }
    }

    $disabled = @($profiles | Where-Object { -not $_.Enabled })
    if ($profiles.Count -eq 0) {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'Firewall' `
            -Message 'Windows Firewall profile information could not be collected.'
    } elseif ($disabled.Count -gt 0) {
        Add-Finding -Severity 'Critical' -Category 'Security' -Check 'Firewall' `
            -Message ("Disabled firewall profile(s): {0}" -f (($disabled.Name) -join ', ')) `
            -Value $disabled.Name
    } else {
        Add-Finding -Severity 'Healthy' -Category 'Security' -Check 'Firewall' `
            -Message 'All Windows Firewall profiles are enabled.'
    }

    [pscustomobject]@{
        ProfileCount         = $profiles.Count
        DisabledProfileCount = $disabled.Count
        Profiles             = New-ObjectArrayForJson -InputObject $profiles
    }
}

# Read-only checks shared by maintenance and inventory. Never serialize a volume or protector object.
# Read-only evidence. Never used to authorize enrollment, escrow or encryption.
function Get-LabEnrollmentDiagnostics {
    param($Identity)
    $now=[datetime]::UtcNow
    $d=[ordered]@{
        ObservedUtc=$now.ToString('o'); Assessment='Unknown'; EvidenceWindowDays=7
        AutoEnrollMDM=$null; CredentialType=$null; TaskState='Unknown'
        LastAttemptUtc=$null; TaskResult=$null; LastSuccessUtc=$null
        LastFailureUtc=$null; FailureCode=$null; LastAuthErrorUtc=$null
        AuthError=$null; CorrelationId=$null; LastMfaRequiredUtc=$null
        CloudMdmSignalUtc=$null; PossibleManagementMismatch=$false
        ReadIssues=@(); CappedQueries=@()
    }
    try {
        $policy='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\MDM'
        if (Test-Path $policy -ErrorAction Stop) {
            $key=Get-Item $policy -ErrorAction Stop
            $d.AutoEnrollMDM=$key.GetValue('AutoEnrollMDM')
            $d.CredentialType=$key.GetValue('UseAADCredentialType')
        }
    } catch { $d.ReadIssues+='Policy' }
    $attempt=$null
    try {
        $jobs=@(Get-ScheduledTask -TaskPath '\Microsoft\Windows\EnterpriseMgmt\' -ErrorAction Stop |
            Where-Object { $_.Actions | Where-Object {
                $_.Execute -match '(?i)deviceenroller\.exe$' -and $_.Arguments -match '(?i)/AutoEnrollMDM\b'
            } })
        $d.TaskState='NotFound'
        foreach ($job in $jobs) {
            $info=$job | Get-ScheduledTaskInfo -ErrorAction Stop
            if ($info.LastRunTime.Year -lt 2000) {
                if (!$attempt) { $d.TaskState='NeverRun' }
                continue
            }
            $when=$info.LastRunTime.ToUniversalTime()
            if ($attempt -and $when -le $attempt) { continue }
            $attempt=$when
            $d.LastAttemptUtc=$when.ToString('o')
            $d.TaskState=[string]$job.State
            $d.TaskResult='0x{0:X8}' -f ([long]$info.LastTaskResult -band ([long]4294967295))
        }
    } catch { $d.ReadIssues+='Task' }
    $success=$null
    $failure=$null
    $auth=$null
    $mfa=$null
    $cloud=$null
    $queries=[ordered]@{
        Enrollment=@{LogName='Microsoft-Windows-DeviceManagement-Enterprise-Diagnostics-Provider/Admin';Id=@(75,76)}
        Authentication=@{LogName='Microsoft-Windows-AAD/Operational';Id=1098}
        Registration=@{LogName='Microsoft-Windows-User Device Registration/Admin';Id=252}
    }
    foreach ($name in $queries.Keys) {
        $filter=$queries[$name]
        $filter['StartTime']=$now.AddDays(-7)
        $filter['EndTime']=$now
        try {
            $rows=@(Get-WinEvent -FilterHashtable $filter -MaxEvents 128 -ErrorAction Stop)
            if ($rows.Count -eq 128) { $d.CappedQueries+=$name }
            foreach ($row in $rows) {
                $stamp=$row.TimeCreated.ToUniversalTime()
                if ($row.Id -eq 75) {
                    if (!$success) { $success=$stamp; $d.LastSuccessUtc=$stamp.ToString('o') }
                    continue
                }
                $msg=[string]$row.Message
                if (!$msg) { $msg=$row.ToXml() }
                if ($row.Id -eq 76 -and !$failure) {
                    $failure=$stamp
                    $d.LastFailureUtc=$stamp.ToString('o')
                    if ($msg -match '\b0x[89a-f][0-9a-f]{7}\b') { $d.FailureCode=$Matches[0] }
                }
                if ($row.Id -eq 1098 -and $msg -match 'https://enrollment\.manage\.microsoft\.com(?:/|\s|,|$)') {
                    if (!$auth) {
                        $auth=$stamp
                        $d.LastAuthErrorUtc=$stamp.ToString('o')
                        $d.AuthError='Event1098'
                        if ($msg -match 'AADSTS\d{4,10}') { $d.AuthError=$Matches[0] }
                        elseif ($msg -match '0x[89a-f][0-9a-f]{7}') { $d.AuthError=$Matches[0] }
                        if ($msg -match 'Correlation ID(?: \(request\))?:\s*([a-f0-9-]{36})') { $d.CorrelationId=$Matches[1] }
                    }
                    if (!$mfa -and $msg -match '\bAADSTS50076\b') {
                        $mfa=$stamp
                        $d.LastMfaRequiredUtc=$stamp.ToString('o')
                    }
                }
                if ($row.Id -eq 252 -and !$cloud -and $Identity.DeviceId -and
                    $msg -match 'error_deviceprotected_fromupdate_mdmmanaged' -and
                    $msg -match [regex]::Escape([string]$Identity.DeviceId)) {
                    $cloud=$stamp
                    $d.CloudMdmSignalUtc=$stamp.ToString('o')
                }
            }
        } catch {
            if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { $d.ReadIssues+=$name }
        }
    }
    $d.PossibleManagementMismatch=[bool]($cloud -and $Identity.MdmRegistered -eq $false -and $Identity.IntuneCertificateValid -eq $false)
    $taskFailed=$attempt -and $attempt -ge $now.AddDays(-7) -and $attempt -le $now -and
        $d.TaskState -ne 'Running' -and $d.TaskResult -match '^0x[89A-F]'
    if ($Identity.IntuneEnrollment -eq 'LikelyEnrolled') { $d.Assessment='LikelyEnrolled' }
    elseif ($success -and (!$failure -or $success -ge $failure) -and (!$auth -or $success -ge $auth) -and (!$taskFailed -or $success -ge $attempt)) {
        $d.Assessment='ReviewSuccessWithoutLocalConfirmation'
    }
    elseif ($auth -and $mfa -eq $auth -and (!$success -or $auth -gt $success) -and (!$failure -or $auth -ge $failure.AddMinutes(-5))) {
        $d.Assessment='RecentEnrollmentMfaRequired'
    }
    elseif ($auth -and (!$success -or $auth -gt $success) -and (!$failure -or $auth -ge $failure)) { $d.Assessment='RecentEnrollmentAuthError' }
    elseif ($failure -or $taskFailed) { $d.Assessment='RecentEnrollmentFailure' }
    elseif ($Identity.IntuneEnrollment -eq 'NoEvidence') { $d.Assessment='NoLocalEnrollmentEvidence' }
    else { $d.Assessment='ReviewEnrollment' }
    return [pscustomobject]$d
}

function Get-LabEncryptionIdentity {
    $info = [ordered]@{
        DeviceId=$null; EntraJoined=$null; DomainJoined=$null; HybridJoined=$null; DeviceAuthSuccess=$null
        MdmRegistered=$null; IntuneCertificateValid=$null; CertificateExpiresUtc=$null
        IntuneEnrollment='Unknown'; TpmReady=$null; ManagementExtension='Unknown'
    }
    try {
        $lines = @(& "$env:SystemRoot\System32\dsregcmd.exe" /status 2>$null)
        if ($LASTEXITCODE -eq 0) {
            foreach ($line in $lines) {
                if ($line -match '^\s*DeviceId\s*:\s*([0-9a-f-]{36})\s*$') { $info.DeviceId=([guid]$Matches[1]).ToString() }
                if ($line -match '^\s*AzureAdJoined\s*:\s*(YES|NO)\s*$') { $info.EntraJoined = $Matches[1] -eq 'YES' }
                if ($line -match '^\s*DomainJoined\s*:\s*(YES|NO)\s*$') { $info.DomainJoined = $Matches[1] -eq 'YES' }
                if ($line -match '^\s*DeviceAuthStatus\s*:\s*(\S+)') { $info.DeviceAuthSuccess = $Matches[1] -eq 'SUCCESS' }
            }
            if ($null -ne $info.EntraJoined -and $null -ne $info.DomainJoined) {
                $info.HybridJoined = $info.EntraJoined -and $info.DomainJoined
            }
        }
    } catch { $info.DeviceAuthSuccess = $null }
    try {
        if (-not ('Compton.MdmRegistration' -as [type])) {
            Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Compton {
    public static class MdmRegistration {
        [DllImport("mdmregistration.dll", ExactSpelling=true)]
        public static extern int IsDeviceRegisteredWithManagement(out bool registered, uint size, IntPtr user);
    }
}
'@
        }
        $registered = $false
        if ([Compton.MdmRegistration]::IsDeviceRegisteredWithManagement([ref]$registered,0,[IntPtr]::Zero) -eq 0) {
            $info.MdmRegistered = $registered
        }
    } catch { $info.MdmRegistered = $null }
    try {
        $agent = Get-Service -Name IntuneManagementExtension -ErrorAction SilentlyContinue
        $info.ManagementExtension = if ($agent) { [string]$agent.Status } else { 'Absent' }
    } catch { $info.ManagementExtension = 'Unknown' }
    try {
        $now = Get-Date
        $certs = @(Get-ChildItem Cert:\LocalMachine\My -ErrorAction Stop |
            Where-Object { $_.Issuer -match '(?:^|,\s*)CN=Microsoft Intune MDM Device CA(?:,|$)' } |
            Sort-Object NotAfter -Descending)
        $valid = @($certs | Where-Object { $_.HasPrivateKey -and $_.NotBefore -le $now -and $_.NotAfter -gt $now })
        $info.IntuneCertificateValid = $valid.Count -gt 0
        if ($valid.Count) { $info.CertificateExpiresUtc = $valid[0].NotAfter.ToUniversalTime().ToString('o') }
        elseif ($certs.Count) { $info.CertificateExpiresUtc = $certs[0].NotAfter.ToUniversalTime().ToString('o') }
        if ($info.MdmRegistered -and $valid.Count) { $info.IntuneEnrollment='LikelyEnrolled' }
        elseif ($info.MdmRegistered -eq $false -and !$certs.Count -and $info.ManagementExtension -eq 'Absent') {
            $info.IntuneEnrollment='NoEvidence'
        } elseif ($null -ne $info.MdmRegistered) { $info.IntuneEnrollment='Review' }
    } catch { $info.IntuneEnrollment='Unknown' }
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        $info.TpmReady = $tpm.TpmPresent -and $tpm.TpmEnabled -and $tpm.TpmReady -and !$tpm.RestartPending
    } catch { $info.TpmReady=$null }
    return [pscustomobject]$info
}

function Get-LabEncryptionVolume {
    $drive = $env:SystemDrive
    $volumes = @(Get-BitLockerVolume -MountPoint $drive -ErrorAction Stop)
    if ($volumes.Count -ne 1 -or $volumes[0].VolumeType -ne 'OperatingSystem' -or $volumes[0].MountPoint -ne $drive) {
        throw 'Unable to identify the Windows volume.'
    }
    $v = $volumes[0]
    $protectors = @($v.KeyProtector | Where-Object { $null -ne $_ })
    $ids = @($protectors | Where-Object { $_.KeyProtectorType -eq 'RecoveryPassword' } |
        ForEach-Object { ([guid]$_.KeyProtectorId).ToString('B') } | Sort-Object -Unique)
    [pscustomobject]@{
        MountPoint=$drive; VolumeStatus=[string]$v.VolumeStatus; ProtectionStatus=[string]$v.ProtectionStatus
        EncryptionPercentage=[int]$v.EncryptionPercentage; EncryptionMethod=[string]$v.EncryptionMethod
        Types=@($protectors | ForEach-Object { [string]$_.KeyProtectorType })
        RecoveryIds=$ids; RecoveryProtectorPresent=($ids.Count -gt 0)
    }
}

function Get-LabBackupState {
    param($Volume, $DeviceId)
    $state = [ordered]@{Status='Unconfirmed';LastSuccessUtc=$null;LastFailureUtc=$null;LastFailureCode=$null;TenantVerification='NotChecked'}
    if (!$Volume.RecoveryProtectorPresent) { $state.Status='MissingProtector'; return [pscustomobject]$state }
    $failed=0; $newestSuccess=$null; $newestFailure=$null
    $confirmed = 0
    foreach ($id in $Volume.RecoveryIds) {
        $key = "HKLM:\SOFTWARE\Compton\BitLocker\$id"
        if (!(Test-Path -LiteralPath $key -ErrorAction Stop)) { continue }
        $record = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
        if (-not $DeviceId -or (Get-ObjectPropertyValueSafe $record 'DeviceId') -ne $DeviceId) { continue }
        $ok=Get-ObjectPropertyValueSafe $record 'SuccessUtc'
        $bad=Get-ObjectPropertyValueSafe $record 'FailureUtc'
        if ($ok) { $ok=ConvertTo-InventoryUtc $ok }
        if ($bad) { $bad=ConvertTo-InventoryUtc $bad }
        if ($ok -gt [datetime]::UtcNow -or $bad -gt [datetime]::UtcNow) { continue }
        if ($ok -and (!$newestSuccess -or $ok -gt $newestSuccess)) {
            $newestSuccess=$ok
            $state.LastSuccessUtc=$ok.ToString('o')
        }
        if ($bad -and (!$newestFailure -or $bad -gt $newestFailure)) {
            $newestFailure=$bad
            $state.LastFailureUtc=$bad.ToString('o')
            $state.LastFailureCode=Get-ObjectPropertyValueSafe $record 'FailureCode'
        }
        if ($bad -and (!$ok -or $bad -ge $ok)) { $failed++ }
        elseif ($ok) { $confirmed++ }
    }
    if ($failed) { $state.Status='Failed' }
    elseif ($confirmed -gt 0 -and $confirmed -eq $Volume.RecoveryIds.Count) { $state.Status='Succeeded' }
    return [pscustomobject]$state
}

function Get-LabBitLockerInventory {
    $identity = Get-LabEncryptionIdentity
    try { $diag=Get-LabEnrollmentDiagnostics $identity }
    catch { $diag=[pscustomobject]@{Assessment='Unavailable'} }
    $last=$null
    try {
        $prior=Get-Content -LiteralPath (Join-Path $LogDirectory '04_BitLocker.latest.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($prior.ComputerName -eq $env:COMPUTERNAME -and $prior.EventType -eq 'maintenance.bitlocker' -and
            $identity.DeviceId -and $prior.Identity.DeviceId -eq $identity.DeviceId) {
            $last=$prior | Select-Object -Property @('EndTime','ScriptVersion','Status','Stage','ErrorCode','BackupAttempted','DeepFreezeState')
        }
    } catch { $last=$null }
    if ($diag.Assessment -like 'RecentEnrollment*' -or $diag.Assessment -eq 'ReviewSuccessWithoutLocalConfirmation') {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'IntuneEnrollment' -Message ("Enrollment evidence: "+$diag.Assessment)
    }
    if ($diag.Assessment -ne 'Unavailable' -and $diag.PossibleManagementMismatch) {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'MdmRegistration' -Message 'Entra reported MDM management but local registration and valid certificate are absent. Verify tenant record.'
    }
    try {
        $volume = Get-LabEncryptionVolume
        $backup = Get-LabBackupState $volume $identity.DeviceId
    } catch {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'BitLockerManagement' -Message 'Volume or local backup evidence unavailable.'
        return [pscustomobject]@{
            ObservedUtc=[datetime]::UtcNow.ToString('o')
            Identity=$identity; EnrollmentDiagnostics=$diag; LastBitLockerRun=$last
            Backup=[pscustomobject]@{Status='Unknown';TenantVerification='NotChecked'}
        }
    }
    if ($backup.Status -eq 'Failed') {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'EntraRecoveryBackup' -Message 'Windows reported a failed recovery backup for a current protector.'
    }
    if ($volume.VolumeStatus -eq 'FullyEncrypted' -and !$volume.RecoveryProtectorPresent) {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'RecoveryProtector' -Message 'Encrypted Windows volume has no recovery password protector.'
    }
    [pscustomobject]@{
        ObservedUtc=[datetime]::UtcNow.ToString('o')
        Identity=$identity; EnrollmentDiagnostics=$diag; LastBitLockerRun=$last
        Backup=$backup
        RecoveryProtectorPresent=$volume.RecoveryProtectorPresent
        VolumeStatus=$volume.VolumeStatus
        ProtectionStatus=$volume.ProtectionStatus
        EncryptionMethod=$volume.EncryptionMethod
        EncryptionPercentage=$volume.EncryptionPercentage
    }
}

function Get-BitLockerHealth {
    if (-not (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue)) {
        Add-Finding -Severity 'Info' -Category 'Security' -Check 'BitLocker' `
            -Message 'BitLocker cmdlets are unavailable.'
        return [pscustomobject]@{
            Available = $false
            Volumes   = @()
        }
    }

    $volumes = @()
    foreach ($volume in Get-BitLockerVolume -ErrorAction Stop) {
        $volumes += [pscustomobject]@{
            MountPoint          = $volume.MountPoint
            VolumeType          = [string]$volume.VolumeType
            VolumeStatus        = [string]$volume.VolumeStatus
            ProtectionStatus    = [string]$volume.ProtectionStatus
            EncryptionMethod    = [string]$volume.EncryptionMethod
            EncryptionPercentage= $volume.EncryptionPercentage
            AutoUnlockEnabled   = $volume.AutoUnlockEnabled
            LockStatus          = [string]$volume.LockStatus
            KeyProtectorTypes   = New-StringArrayForJson -InputObject @($volume.KeyProtector | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_.KeyProtectorType })
        }
    }

    $osVolume = $volumes | Where-Object { $_.MountPoint -eq $env:SystemDrive } | Select-Object -First 1
    if (!$osVolume -or $osVolume.ProtectionStatus -notin 'On','Off') {
        Add-Finding -Severity Warning -Category Collection -Check BitLocker -Message 'The Windows volume protection state could not be confirmed.'
    } elseif ($osVolume.ProtectionStatus -eq 'On') {
        Add-Finding -Severity 'Healthy' -Category 'Security' -Check 'BitLocker' `
            -Message 'BitLocker protection is enabled on the operating-system volume.'
    } else {
        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'BitLocker' `
            -Message 'BitLocker protection is not enabled on the operating-system volume.'
    }

    [pscustomobject]@{
        Available = $true
        Volumes   = New-ObjectArrayForJson -InputObject $volumes
    }
}

function Get-TpmAndSecureBootHealth {
    $tpm = $null
    if (Get-Command Get-Tpm -ErrorAction SilentlyContinue) {
        $tpmData = Get-Tpm -ErrorAction SilentlyContinue
        if ($tpmData) {
            $tpm = [pscustomobject]@{
                Present               = [bool]$tpmData.TpmPresent
                Ready                 = [bool]$tpmData.TpmReady
                Enabled               = [bool]$tpmData.TpmEnabled
                Activated             = [bool]$tpmData.TpmActivated
                Owned                 = [bool]$tpmData.TpmOwned
                RestartPending        = [bool]$tpmData.RestartPending
                ManufacturerIdTxt     = $tpmData.ManufacturerIdTxt
                ManufacturerVersion   = $tpmData.ManufacturerVersion
                ManagedAuthLevel      = [string]$tpmData.ManagedAuthLevel
            }

            $severity = if ($tpm.Present -and $tpm.Ready) { 'Healthy' } else { 'Warning' }
            Add-Finding -Severity $severity -Category 'Security' -Check 'TPM' `
                -Message ("TPM present={0}; ready={1}." -f $tpm.Present, $tpm.Ready)
        }
    }

    $secureBoot = [pscustomobject]@{
        Supported          = $null
        Enabled            = $null
        DetectionMethod    = $null
        RegistryValue      = $null
        ConfirmCmdletError = $null
        Error              = $null
    }

    # Preferred method: Microsoft's SecureBoot cmdlet. On some Windows 11 systems
    # this can return "Unable to set proper privileges. Access was denied." even
    # when the caller is elevated. If that occurs, fall back to the Windows
    # SecureBoot state maintained under HKLM.
    if (Get-Command Confirm-SecureBootUEFI -ErrorAction SilentlyContinue) {
        try {
            $secureBoot.Enabled = [bool](Confirm-SecureBootUEFI -ErrorAction Stop)
            $secureBoot.Supported = $true
            $secureBoot.DetectionMethod = 'Confirm-SecureBootUEFI'
        }
        catch {
            $secureBoot.ConfirmCmdletError = $_.Exception.Message

            if ($_.Exception.Message -match 'not supported|platform does not support|unsupported') {
                $secureBoot.Supported = $false
                $secureBoot.DetectionMethod = 'Confirm-SecureBootUEFI'
            }
        }
    }

    # Registry fallback. UEFISecureBootEnabled is maintained by Windows and is
    # readable without needing the firmware-variable privilege required by the
    # SecureBoot cmdlet.
    if ($null -eq $secureBoot.Enabled -and $secureBoot.Supported -ne $false) {
        $secureBootStatePath = 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State'

        try {
            if (Test-Path -LiteralPath $secureBootStatePath) {
                $state = Get-ItemProperty -LiteralPath $secureBootStatePath `
                    -Name 'UEFISecureBootEnabled' -ErrorAction Stop

                $rawState = $state.UEFISecureBootEnabled
                if ($null -ne $rawState) {
                    $secureBoot.RegistryValue = [int]$rawState
                    $secureBoot.Enabled = ([int]$rawState -eq 1)
                    $secureBoot.Supported = $true
                    $secureBoot.DetectionMethod = 'Registry'
                }
            }
        }
        catch {
            $secureBoot.Error = $_.Exception.Message
        }
    }

    if ($secureBoot.Supported -eq $true -and $null -ne $secureBoot.Enabled) {
        $severity = if ($secureBoot.Enabled) { 'Healthy' } else { 'Warning' }

        $methodText = if ($secureBoot.DetectionMethod) {
            '; method={0}' -f $secureBoot.DetectionMethod
        } else {
            ''
        }

        Add-Finding -Severity $severity -Category 'Security' -Check 'SecureBoot' `
            -Message ("Secure Boot enabled={0}{1}." -f $secureBoot.Enabled, $methodText)
    }
    elseif ($secureBoot.Supported -eq $false) {
        Add-Finding -Severity 'Info' -Category 'Security' -Check 'SecureBoot' `
            -Message 'Secure Boot is not supported on this system.'
    }
    else {
        $diagnostic = @(
            $secureBoot.ConfirmCmdletError
            $secureBoot.Error
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

        $detail = if ($diagnostic.Count -gt 0) {
            ' Diagnostic: {0}' -f (($diagnostic | Select-Object -Unique) -join ' | ')
        } else {
            ''
        }

        Add-Finding -Severity 'Warning' -Category 'Security' -Check 'SecureBoot' `
            -Message ("Secure Boot state could not be determined.{0}" -f $detail)
    }

    [pscustomobject]@{
        TPM        = $tpm
        SecureBoot = $secureBoot
    }
}

function Get-NetworkHealth {
    $adapters = @()
    $ipConfigs = @()
    $adapterQueryStatus = 'Unavailable'
    $adapterQueryError = $null
    $rawAdapters = @()
    if (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue) {
        try {
            $rawAdapters = @(Get-NetAdapter -IncludeHidden -ErrorAction Stop)
            $adapterQueryStatus = 'Collected'
        } catch { $adapterQueryStatus = 'Failed'; $adapterQueryError = $_.Exception.Message }
    } else { $adapterQueryError = 'Get-NetAdapter is unavailable.' }


    if (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue) {
        foreach ($adapter in $rawAdapters) {
            $adapters += [pscustomobject]@{
                Name              = $adapter.Name
                InterfaceAlias    = $adapter.InterfaceAlias
                InterfaceIndex    = $adapter.ifIndex
                Description       = $adapter.InterfaceDescription
                Status            = [string]$adapter.Status
                LinkSpeed         = [string]$adapter.LinkSpeed
                MacAddress        = $adapter.MacAddress
                MediaType         = [string]$adapter.MediaType
                PhysicalMediaType = [string]$adapter.PhysicalMediaType
                DriverVersion     = $adapter.DriverVersion
                DriverDate        = if ($adapter.DriverDate) { ([datetime]$adapter.DriverDate).ToString('yyyy-MM-dd') } else { $null }
                HardwareInterface = [bool]$adapter.HardwareInterface
            }
        }
    }

    if (Get-Command Get-NetIPConfiguration -ErrorAction SilentlyContinue) {
        foreach ($config in Get-NetIPConfiguration -Detailed -ErrorAction SilentlyContinue) {
            $dnsServers = @()
            try {
                $dnsServers = @((Get-DnsClientServerAddress -InterfaceIndex $config.InterfaceIndex -ErrorAction Stop).ServerAddresses)
            } catch {}

            $ipConfigs += [pscustomobject]@{
                InterfaceAlias = $config.InterfaceAlias
                InterfaceIndex = $config.InterfaceIndex
                NetProfileName = if ($config.NetProfile) { $config.NetProfile.Name } else { $null }
                NetworkCategory= if ($config.NetProfile) { [string]$config.NetProfile.NetworkCategory } else { $null }
                IPv4Addresses  = New-StringArrayForJson -InputObject @($config.IPv4Address | ForEach-Object { $_.IPAddress })
                IPv6Addresses  = New-StringArrayForJson -InputObject @($config.IPv6Address | ForEach-Object { $_.IPAddress })
                IPv4Gateway    = New-StringArrayForJson -InputObject @($config.IPv4DefaultGateway | ForEach-Object {
                    Get-ObjectPropertyValueSafe -InputObject $_ -Name 'NextHop'
                } | Where-Object { $null -ne $_ })
                IPv6Gateway    = New-StringArrayForJson -InputObject @($config.IPv6DefaultGateway | ForEach-Object {
                    Get-ObjectPropertyValueSafe -InputObject $_ -Name 'NextHop'
                } | Where-Object { $null -ne $_ })
                DNSServers     = New-StringArrayForJson -InputObject $dnsServers
                DhcpEnabled    = try {
                    (Get-NetIPInterface -InterfaceIndex $config.InterfaceIndex -AddressFamily IPv4 -ErrorAction Stop).Dhcp -eq 'Enabled'
                } catch { $null }
            }
        }
    }

    $upAdapters = @($adapters | Where-Object { $_.Status -eq 'Up' })
    $upPhysical = @($upAdapters | Where-Object { $_.HardwareInterface })
    $fallbackAdapters = @()
    $fallbackStatus = 'NotNeeded'
    $fallbackError = $null
    if ($upAdapters.Count -eq 0) {
        try {
            $fallbackAdapters = @(Get-CimInstance Win32_NetworkAdapter -Filter 'NetConnectionStatus=2' -OperationTimeoutSec 15 -ErrorAction Stop |
                ForEach-Object { [pscustomobject]@{Name=$_.Name;InterfaceIndex=$_.InterfaceIndex;PhysicalAdapter=$_.PhysicalAdapter;NetConnectionStatus=$_.NetConnectionStatus} })
            $fallbackStatus = 'Collected'
        } catch { $fallbackStatus = 'Failed'; $fallbackError = $_.Exception.Message }
    }
    $details = [pscustomobject]@{
        AdapterQueryStatus=$adapterQueryStatus; AdapterQueryError=$adapterQueryError
        ActiveAdapterCount=$upAdapters.Count; ActivePhysicalAdapterCount=$upPhysical.Count
        Adapters=[object[]]$adapters; IPConfigurations=[object[]]$ipConfigs
        FallbackQueryStatus=$fallbackStatus; FallbackQueryError=$fallbackError; FallbackConnectedAdapters=[object[]]$fallbackAdapters
        AssessmentScope='Adapter link inventory only; does not prove gateway, DNS, internet or Elastic connectivity.'
    }
    if ($upAdapters.Count -gt 0) {
        Add-Finding -Severity 'Healthy' -Category 'Network' -Check 'ActiveAdapter' -Details $details `
            -Message ("{0} active network adapter(s); {1} reported as physical." -f $upAdapters.Count,$upPhysical.Count)
    } elseif ($fallbackAdapters.Count -gt 0) {
        Add-Finding -Severity 'Healthy' -Category 'Network' -Check 'ActiveAdapter' -Details $details `
            -Message 'Connected adapter detected by CIM fallback; primary adapter inventory was unavailable or reported no Up adapters.'
        Add-Finding -Severity 'Info' -Category 'Network' -Check 'AdapterInventoryFallback' -Details $details `
            -Message 'Primary and fallback adapter inventory differed; CIM reported a connected adapter.'
    } else {
        $message = if ($adapterQueryStatus -ne 'Collected' -or $fallbackStatus -eq 'Failed') {
            'Active adapter status could not be confirmed because adapter inventory was unavailable or failed. This does not establish a network outage.'
        } else {
            'No active network adapter was reported at collection time. Verify link state and connectivity; this snapshot alone does not establish an outage.'
        }
        Add-Finding -Severity 'Warning' -Category 'Network' -Check 'ActiveAdapter' -Details $details -Message $message
    }

    [pscustomobject]@{
        Adapters           = New-ObjectArrayForJson -InputObject $adapters
        IPConfigurations   = New-ObjectArrayForJson -InputObject $ipConfigs
        # Preserve the existing physical-count field for dashboard compatibility.
        ActiveAdapterCount = $upPhysical.Count
        ActiveLogicalAdapterCount = $upAdapters.Count
        FallbackConnectedAdapterCount = $fallbackAdapters.Count
        AdapterQueryStatus = $adapterQueryStatus
        AdapterQueryError = $adapterQueryError
    }
}

function Get-EndpointUpdateCompliance {
    # A separate process bounds a slow WUA search. This is a scan only; no updates
    # are installed, services enabled, policies changed, or reboots requested.
    $windows = [pscustomobject]@{ Status='Unknown'; CollectedUtc=$null; CriticalMissing=$null; SecurityMissing=$null; RebootRequired=$null; Source='Configured Windows Update source'; Error=$null }
    $job = $null
    $access = Get-UpdateAccess -Freeze (Get-CCFreeze41)
    if (-not $access.Allowed) {
        $windows.Status=$access.Status
        $windows.Error=$access.Reason
        if ($access.Status -eq 'Unknown') { Add-Finding -Severity Warning -Category Collection -Check UpdateCompliance -Message $access.Reason }
    } else {
        try {
            $job=Start-Job -ScriptBlock $script:InventoryWindowsScan
            if(Wait-Job -Job $job -Timeout 180) {
                $result=@(Receive-Job -Job $job -ErrorAction Stop)
                if($job.State -ne 'Completed' -or $result.Count -ne 1) { throw 'Compliance scan did not return a complete result.' }
                $windows=$result[0]
            } else { throw 'Windows Update compliance scan exceeded 180 seconds.' }
        } catch {
            $failure=$_.Exception.Message
            $windows.Error=$failure
            Add-Finding -Severity Warning -Category Collection -Check UpdateCompliance -Message "Update compliance scan unavailable. $failure"
            Write-Log -Level WARN -Message "Update compliance scan unavailable. $failure"
        }
        finally { if($job) { Stop-Job $job -ErrorAction SilentlyContinue; Remove-Job $job -Force -ErrorAction SilentlyContinue } }
    }
    $apps=[pscustomobject]@{Status='Unknown';CollectedUtc=$null;Items=[object[]]@();Error='No script 03 application inventory available.'}
    try {
        $path=Join-Path $LogDirectory '03_Weekend_Apps_Update.app-inventory.latest.json'
        if(Test-Path -LiteralPath $path) {
            $inventory=Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if([string]$inventory.ComputerName -ne $env:COMPUTERNAME) { throw 'Application inventory belongs to a different computer.' }
            $rows=@(foreach($a in $inventory.Applications) {
                [pscustomobject]@{Name=[string]$a.Name;Id=[string]$a.WingetId;Version=[string]$a.Version;AvailableVersion=[string]$a.WingetAvailableVersion;Publisher=$(if ($a.PSObject.Properties['Publisher']) { [string]$a.Publisher });MatchMethod=$(if ($a.PSObject.Properties['WingetMatchMethod']) { [string]$a.WingetMatchMethod })}
            })
            $apps=[pscustomobject]@{Status=$(if($inventory.WingetListStatus -eq 'Completed'){'Completed'}else{'Unknown'});CollectedUtc=$inventory.CollectedAt;Items=[object[]]$rows;Error=$(if($inventory.WingetListStatus -ne 'Completed'){[string]$inventory.WingetListStatus}else{$null})}
        }
    } catch { $apps.Error=$_.Exception.Message }
    [pscustomobject]@{SchemaVersion=1;Windows=$windows;Applications=$apps}
}


function Get-WindowsUpdateHealth {
    $hotfixes=@()
    try {
        $hotfixes=@(Get-HotFix -ErrorAction Stop | Where-Object {
            try { $_.InstalledOn -and (ConvertTo-InventoryUtc $_.InstalledOn) -le [datetime]::UtcNow } catch { $false }
        } | Sort-Object { ConvertTo-InventoryUtc $_.InstalledOn } -Descending)
    } catch { Write-Log -Level WARN -Message "Hotfix list unavailable. $($_.Exception.Message)" }
    $latest = $hotfixes | Select-Object -First 1
    $recent = @($hotfixes | Where-Object {
        (ConvertTo-InventoryUtc $_.InstalledOn) -ge [datetime]::UtcNow.AddDays(-$UpdateLookbackDays)
    } | Select-Object HotFixID, Description, InstalledBy, InstalledOn)
    $history=@()
    $historyState='InventoryOnly'
    if (-not $InventoryOnly) {
        $access=Get-UpdateAccess -Freeze (Get-CCFreeze41)
        $historyState=$access.Status
    }
    if (-not $InventoryOnly -and $access.Allowed) {
        try {
            $session = New-Object -ComObject Microsoft.Update.Session
            $searcher = $session.CreateUpdateSearcher()
            $count = $searcher.GetTotalHistoryCount()
            if ($count -gt 0) {
                $take = [math]::Min($count, 50)
                $history = @($searcher.QueryHistory(0, $take) | ForEach-Object {
                    [pscustomobject]@{
                        Date       = $_.Date.ToUniversalTime().ToString('o')
                        Title      = $_.Title
                        Operation  = [string]$_.Operation
                        ResultCode = [string]$_.ResultCode
                        HResult    = ('0x{0:X8}' -f ($_.HResult -band 0xffffffffL))
                    }
                })
            }
            $historyState='Collected'
        } catch {
            $historyState='Unavailable'
            Write-Log -Level 'WARN' -Message ("Windows Update history could not be collected: {0}" -f $_.Exception.Message)
        }
    } # InventoryOnly does not instantiate Windows Update Agent or activate update services.

    $latestDate = if ($latest) { ConvertTo-InventoryUtc $latest.InstalledOn } else { $null }
    $latestUpdateSource = if ($latestDate) { 'Get-HotFix' } else { $null }
    $latestUpdateTitle = if ($latest) { [string]$latest.HotFixID } else { $null }

    # Only a completed installation counts. Ignore uninstalls, partial results and future dates.
    if ($history.Count -gt 0) {
        $successfulHistory = @($history | Where-Object {
            $_.Operation -match '^(?:uo)?(?:Installation|1)$' -and
            $_.ResultCode -match '^(?:orc)?(?:Succeeded|2)$' -and
            (ConvertTo-InventoryUtc $_.Date) -le [datetime]::UtcNow
        } | Sort-Object { ConvertTo-InventoryUtc $_.Date } -Descending)
        $latestSuccessfulHistory = $successfulHistory | Select-Object -First 1
        if ($latestSuccessfulHistory -and $latestSuccessfulHistory.Date) {
            try {
                $historyDate=ConvertTo-InventoryUtc $latestSuccessfulHistory.Date
                if (-not $latestDate -or $historyDate -gt $latestDate) {
                    $latestDate=$historyDate
                    $latestUpdateSource='WindowsUpdateHistory'
                    $latestUpdateTitle=[string]$latestSuccessfulHistory.Title
                }
            }
            catch { }
        }
    }

    # Final fallback: Windows records the last successful installation time here.
    if ($null -eq $latestDate) {
        $lastSuccessRaw = Get-RegistryValueSafe `
            -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\Results\Install' `
            -Name 'LastSuccessTime'

        if (-not [string]::IsNullOrWhiteSpace([string]$lastSuccessRaw)) {
            $parsedLastSuccess = [datetimeoffset]::MinValue
            if ([datetimeoffset]::TryParse([string]$lastSuccessRaw, [ref]$parsedLastSuccess) -and $parsedLastSuccess.UtcDateTime -le [datetime]::UtcNow) {
                $latestDate = $parsedLastSuccess.UtcDateTime
                $latestUpdateSource = 'WindowsUpdateRegistry'
                $latestUpdateTitle = 'Last successful Windows Update installation'
            }
        }
    }

    $ageDays = if ($latestDate) { [math]::Round(([datetime]::UtcNow - $latestDate).TotalDays, 1) } else { $null }

    if ($null -eq $latestDate) {
        Add-Finding -Severity 'Warning' -Category 'Updates' -Check 'LastWindowsUpdate' `
            -Message 'No successful Windows update date could be determined from Get-HotFix, Windows Update history, or the Windows Update registry.'
    } elseif ($ageDays -gt $UpdateLookbackDays) {
        Add-Finding -Severity 'Warning' -Category 'Updates' -Check 'LastWindowsUpdate' `
            -Message ("Latest successful Windows update is {0} days old (source={1}; update={2})." -f $ageDays,$latestUpdateSource,$latestUpdateTitle) -Value $ageDays
    } else {
        Add-Finding -Severity 'Healthy' -Category 'Updates' -Check 'LastWindowsUpdate' `
            -Message ("Latest successful Windows update is {0} days old (source={1}; update={2})." -f $ageDays,$latestUpdateSource,$latestUpdateTitle) -Value $ageDays
    }

    [pscustomobject]@{
        LatestSuccessfulUpdate = [pscustomobject]@{
            Source      = $latestUpdateSource
            Title       = $latestUpdateTitle
            Date        = if ($latestDate) { $latestDate.ToUniversalTime().ToString('o') } else { $null }
            AgeDays     = $ageDays
        }
        LatestHotfix = if ($latest) {
            [pscustomobject]@{
                HotFixID=$latest.HotFixID; Description=$latest.Description; InstalledBy=$latest.InstalledBy
                InstalledOn=if ($latest.InstalledOn) {([datetime]$latest.InstalledOn).ToUniversalTime().ToString('o')} else {$null}
            }
        } else {$null}
        RecentHotfixCount = $recent.Count
        RecentHotfixes    = New-ObjectArrayForJson -InputObject $recent
        HistoryStatus     = $historyState
        UpdateHistory     = New-ObjectArrayForJson -InputObject $history
    }
}

function ConvertTo-ApplicationCrashRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [System.Diagnostics.Eventing.Reader.EventRecord]$Event
    )

    $message = if ($Event.Message) { ($Event.Message -replace '\s+', ' ').Trim() } else { '' }
    $eventData = @{}

    try {
        [xml]$xml = $Event.ToXml()
        foreach ($data in @($xml.Event.EventData.Data)) {
            if ($data -and $data.Name) {
                # Depending on the event provider and PowerShell XML adapter,
                # EventData.Data can be exposed as an XmlElement or as a scalar
                # string. Reading '#text' under StrictMode throws when that
                # adapted property is absent, so use InnerText when available
                # and otherwise convert the node itself.
                $dataValue = if ($data -is [System.Xml.XmlElement]) {
                    [string]$data.InnerText
                }
                else {
                    [string]$data
                }
                $eventData[[string]$data.Name] = $dataValue
            }
        }
    }
    catch {
        # Message parsing below is the fallback when EventData is unavailable.
    }

    $getData = {
        param([string[]]$Names)
        foreach ($name in $Names) {
            if ($eventData.ContainsKey($name) -and -not [string]::IsNullOrWhiteSpace([string]$eventData[$name])) {
                return [string]$eventData[$name]
            }
        }
        return $null
    }

    $applicationName    = & $getData @('AppName','ApplicationName','P1')
    $applicationVersion = & $getData @('AppVersion','ApplicationVersion','P2')
    $applicationPath    = & $getData @('AppPath','ApplicationPath')
    $faultingModule     = & $getData @('ModuleName','FaultingModuleName','P4')
    $moduleVersion      = & $getData @('ModuleVersion','FaultingModuleVersion','P5')
    $modulePath         = & $getData @('ModulePath','FaultingModulePath')
    $exceptionCode      = & $getData @('ExceptionCode','P7')
    $faultOffset        = & $getData @('FaultingOffset','FaultOffset','P8')
    $processId          = & $getData @('ProcessId','ProcessID')
    $reportId           = & $getData @('ReportId','ReportID')
    $hangType           = & $getData @('HangType')
    $werEventName       = & $getData @('EventName')
    $werResponse        = & $getData @('Response')
    $werBucket          = & $getData @('Bucket')
    $werBucketType      = & $getData @('BucketType')

    if (-not $applicationName -and $message -match '(?i)Faulting application name:\s*([^,]+)') {
        $applicationName = $matches[1].Trim()
    }
    if (-not $applicationName -and $message -match '(?i)^The program\s+(.+?)\s+version\s+') {
        $applicationName = $matches[1].Trim()
    }
    if (-not $applicationVersion -and $message -match '(?i)Faulting application name:\s*[^,]+,\s*version:\s*([^,]+)') {
        $applicationVersion = $matches[1].Trim()
    }
    if (-not $faultingModule -and $message -match '(?i)Faulting module name:\s*([^,]+)') {
        $faultingModule = $matches[1].Trim()
    }
    if (-not $moduleVersion -and $message -match '(?i)Faulting module name:\s*[^,]+,\s*version:\s*([^,]+)') {
        $moduleVersion = $matches[1].Trim()
    }
    if (-not $exceptionCode -and $message -match '(?i)Exception code:\s*([^\s,]+)') {
        $exceptionCode = $matches[1].Trim()
    }
    if (-not $faultOffset -and $message -match '(?i)Fault offset:\s*([^\s,]+)') {
        $faultOffset = $matches[1].Trim()
    }
    if (-not $processId -and $message -match '(?i)Faulting process id:\s*([^\s,]+)') {
        $processId = $matches[1].Trim()
    }
    if (-not $applicationPath -and $message -match '(?i)Faulting application path:\s*(.+?)\s+Faulting module path:') {
        $applicationPath = $matches[1].Trim()
    }
    if (-not $modulePath -and $message -match '(?i)Faulting module path:\s*(.+?)\s+Report Id:') {
        $modulePath = $matches[1].Trim()
    }
    if (-not $reportId -and $message -match '(?i)Report Id:\s*([^\s,]+)') {
        $reportId = $matches[1].Trim()
    }

    $incidentType = switch ([int]$Event.Id) {
        1000 { 'Crash' }
        1002 { 'Hang' }
        1001 { 'WindowsErrorReporting' }
        default { 'ApplicationFailure' }
    }

    $remediationClass = 'None'
    $remediationEligible = $false
    $remediationReason = $null
    $telemetryClassification = 'ApplicationFailure'

    $isEdgeInstallerTelemetry = (
        [int]$Event.Id -eq 1001 -and
        (
            [string]$werEventName -match '(?i)^crashpad_log$' -or
            [string]$eventData['P3'] -match '(?i)EdgeInstallerError\|msedge|InstallError\|copilot|CopilotUndockedHost' -or
            [string]$message -match '(?i)EdgeInstallerError\|msedge|CopilotUndockedHost_X64|Microsoft\\Copilot\\Application'
        )
    )

    if ($isEdgeInstallerTelemetry) {
        # Edge setup emits WER/crashpad records for installer diagnostics even
        # when setup subsequently returns zero. These are retained as evidence,
        # but are not application crashes and are never automatic repair input.
        $telemetryClassification = 'EdgeOrCopilotInstallerTelemetry'
        $remediationClass = 'PolicyExpectedNoAction'
        $remediationReason = 'Edge/Copilot installer diagnostic telemetry is retained for investigation but is not an application crash.'
    }

    if (-not $isEdgeInstallerTelemetry -and [int]$Event.Id -eq 1001) {
        if ([string]$werEventName -match '^WindowsWcp') {
            $remediationClass = 'WindowsComponentStoreRepair'
            $remediationEligible = $true
            $remediationReason = 'Windows servicing or component-store failure detected.'
        }
        elseif ([string]$applicationName -match '(?i)MicrosoftEdgeUpdate\.exe' -and
                [string]$eventData['P3'] -match '(?i)^OnLogonLaunchError\|') {
            $remediationClass = 'MicrosoftEdgeUpdateRepair'
            $remediationEligible = $true
            $remediationReason = 'Microsoft Edge Update failed to launch a configured target.'
        }
        elseif ([string]$applicationName -match '(?i)MicrosoftEdgeUpdate\.exe' -and
                [string]$eventData['P3'] -match '(?i)^InstallError\|copilot$') {
            $remediationClass = 'PolicyExpectedNoAction'
            $remediationReason = 'Copilot installation failure is expected when Copilot is intentionally blocked.'
        }
        elseif ([string]$werEventName -match '^(?i:APPCRASH|AppHang.*|MoAppCrash|MoBEX|BEX(?:64)?|CLR20r3)$') {
            if ([string]$applicationName -match '(?i)AMD|Radeon') {
                $remediationClass = 'GraphicsDriverRepairCandidate'
                $remediationReason = 'Graphics application failure detected; validate recurrence before reinstalling a driver.'
            }
            else {
                $remediationClass = 'ApplicationRepairCandidate'
                $remediationReason = 'Application failure detected; validate recurrence before automated repair.'
            }
        }
    }
    elseif (-not $isEdgeInstallerTelemetry -and [int]$Event.Id -in 1000,1002) {
        $remediationClass = 'ApplicationRepairCandidate'
        $remediationReason = 'Application crash or hang detected; validate recurrence before automated repair.'
    }

    $problemSignature = [ordered]@{}
    foreach ($signatureName in 'P1','P2','P3','P4','P5','P6','P7','P8','P9','P10') {
        $problemSignature[$signatureName] = if ($eventData.ContainsKey($signatureName)) {
            [string]$eventData[$signatureName]
        }
        else {
            $null
        }
    }

    # Exclude timestamps, record/report IDs, process IDs, file versions, and the
    # rendered message. Those values can change between equivalent occurrences.
    $remediationFingerprint = New-StableFingerprint -Namespace 'endpoint.health.remediation' -Components @(
        $remediationClass,
        [int]$Event.Id,
        [string]$Event.ProviderName,
        $incidentType,
        $werEventName,
        $applicationName,
        $faultingModule,
        $exceptionCode,
        $problemSignature.P1,
        $problemSignature.P3,
        $problemSignature.P4,
        $problemSignature.P7
    )

    [pscustomobject]@{
        Fingerprint      = $remediationFingerprint
        FingerprintVersion = '1'
        FingerprintAlgorithm = 'SHA256'
        TimeCreated       = $Event.TimeCreated.ToUniversalTime().ToString('o')
        RecordId          = [long]$Event.RecordId
        Id                = [int]$Event.Id
        Provider          = [string]$Event.ProviderName
        Level             = [string]$Event.LevelDisplayName
        IncidentType      = $incidentType
        ApplicationName   = $applicationName
        ApplicationVersion= $applicationVersion
        ApplicationPath   = $applicationPath
        FaultingModule    = $faultingModule
        ModuleVersion     = $moduleVersion
        ModulePath        = $modulePath
        ExceptionCode     = $exceptionCode
        FaultOffset       = $faultOffset
        ProcessId         = $processId
        ReportId          = $reportId
        HangType          = $hangType
        WerEventName      = $werEventName
        WerResponse       = $werResponse
        WerBucket         = $werBucket
        WerBucketType     = $werBucketType
        ProblemSignature  = [pscustomobject]$problemSignature
        RemediationClass  = $remediationClass
        RemediationEligible = $remediationEligible
        RemediationReason = $remediationReason
        TelemetryClassification = $telemetryClassification
        Message           = $message
    }
}

function Test-ApplicationWerRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Record
    )

    return [bool]([string]$Record.WerEventName -match
        '^(?i:APPCRASH|AppHang.*|MoAppCrash|MoBEX|BEX(?:64)?|CLR20r3)$')
}

function Get-UniqueWerRecords {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [object[]]$Records = @()
    )

    $groups = @($Records | Group-Object {
        if (-not [string]::IsNullOrWhiteSpace([string]$_.ReportId)) {
            'ReportId:{0}' -f ([string]$_.ReportId).ToLowerInvariant()
        }
        else {
            'RecordId:{0}' -f $_.RecordId
        }
    })

    $uniqueRecords = New-Object System.Collections.Generic.List[object]
    foreach ($group in $groups) {
        $groupRecords = @($group.Group | Sort-Object TimeCreated -Descending)
        if ($groupRecords.Count -eq 0) {
            continue
        }

        $representative = $groupRecords[0]
        $recordIds = @($groupRecords |
            ForEach-Object { $_.RecordId } |
            Where-Object { $null -ne $_ } |
            Sort-Object -Unique)

        $representative | Add-Member -NotePropertyName RawEventCount -NotePropertyValue $groupRecords.Count -Force
        $representative | Add-Member -NotePropertyName RawRecordIds -NotePropertyValue ([object[]]$recordIds) -Force
        $uniqueRecords.Add($representative)
    }

    return [object[]]@($uniqueRecords.ToArray() | Sort-Object TimeCreated -Descending)
}

# Local active EVTX files only. No event text, event XML or account names are emitted here.
function Get-ComptonLogRetention {
    $all=[ordered]@{}
    foreach ($channel in 'Security','System','Application','HardwareEvents') {
        $row=[ordered]@{
            LogName=$channel; ObservedUtc=$null; Status='Unavailable'; ErrorCode=$null
            Enabled=$null; LogMode=$null; IsLogFull=$null; RecordCount=$null
            FileBytes=$null; MaximumBytes=$null; FileMiB=$null; MaximumMiB=$null
            OldestUtc=$null; NewestUtc=$null; OldestAgeDays=$null
            RecordSpanDays=$null; NewestAgeHours=$null; OldestAtLeast7Days=$null
        }
        $all[$channel]=[pscustomobject]$row
        try {
            $meta=Get-WinEvent -ListLog $channel -ErrorAction Stop
            $row.Enabled=$meta.IsEnabled
            if ($null -ne $meta.LogMode) { $row.LogMode=[string]$meta.LogMode }
            $row.IsLogFull=$meta.IsLogFull
            $row.RecordCount=$meta.RecordCount
            $row.FileBytes=$meta.FileSize
            $row.MaximumBytes=$meta.MaximumSizeInBytes
            if ($null -ne $row.FileBytes) { $row.FileMiB=[math]::Round(([double]$row.FileBytes/1048576),3) }
            if ($null -ne $row.MaximumBytes) { $row.MaximumMiB=[math]::Round(([double]$row.MaximumBytes/1048576),3) }
            if ($row.Enabled -eq $false) { $row.Status='Disabled' }
            elseif ($row.RecordCount -eq 0) { $row.Status='Empty' }
            else {
                $row.Status='Partial'
                $first=(Get-WinEvent -LogName $channel -Oldest -MaxEvents 1 -ErrorAction Stop).TimeCreated
                $last=(Get-WinEvent -LogName $channel -MaxEvents 1 -ErrorAction Stop).TimeCreated
                $now=[datetime]::UtcNow
                if ($null -ne $first) { $row.OldestUtc=$first.ToUniversalTime().ToString('o') }
                if ($null -ne $last) { $row.NewestUtc=$last.ToUniversalTime().ToString('o') }
                if ($null -ne $first -and $null -ne $last) {
                    $a=$first.ToUniversalTime()
                    $b=$last.ToUniversalTime()
                    if ($b -lt $a -or $b -gt $now) { $row.Status='CheckClockOrLogReset' }
                    else {
                        $row.OldestAgeDays=[math]::Round(($now-$a).TotalDays,4)
                        $row.RecordSpanDays=[math]::Round(($b-$a).TotalDays,4)
                        $row.NewestAgeHours=[math]::Round(($now-$b).TotalHours,3)
                        $row.OldestAtLeast7Days=($a -le $now.AddDays(-7))
                        if ($null -ne $row.RecordCount -and $null -ne $row.FileBytes -and
                            $null -ne $row.MaximumBytes -and $null -ne $row.IsLogFull -and $row.LogMode) {
                            $row.Status='Collected'
                        }
                    }
                }
            }
        } catch {
            $row.ErrorCode='0x{0:X8}' -f $_.Exception.HResult
            if ($_.Exception -is [System.UnauthorizedAccessException] -or $_.CategoryInfo.Category -eq 'PermissionDenied') {
                $row.Status='AccessDenied'
            } elseif ($_.FullyQualifiedErrorId -like 'NoMatchingLogsFound*') { $row.Status='Missing' }
        }
        $row.ObservedUtc=[datetime]::UtcNow.ToString('o')
        if ($true -eq $row.IsLogFull) {
            Add-Finding -Severity Warning -Category EventLogs -Check "LogFull.$channel" -Message "Windows reports the $channel log is full. Check the log mode and available space on its storage volume."
        }
        if ($channel -ne 'HardwareEvents' -and $row.Status -notin 'Collected','Empty') {
            Add-Finding -Severity Warning -Category Collection -Check "LogRetention.$channel" -Message "Could not verify $channel log retention. Status $($row.Status)."
        }
        $all[$channel]=[pscustomobject]$row
    }
    return [pscustomobject]$all
}

function Get-EventLogHealth {
    $start = (Get-Date).AddHours(-$EventLookbackHours)

    $applicationCrashes = @()
    $applicationWerRecords = @()
    $windowsServicingFailures = @()
    $otherWerReports = @()
    $edgeInstallerTelemetry = @()
    $remediationCandidates = @()
    $rawWerEventCount = 0
    $appState='Collected'
    $incompleteChannels=@()
    try {
        $xpath="*[System[((EventID=1000 and Provider[@Name='Application Error']) or (EventID=1001 and Provider[@Name='Windows Error Reporting']) or (EventID=1002 and Provider[@Name='Application Hang'])) and TimeCreated[@SystemTime >= '$($start.ToUniversalTime().ToString('o'))']]]"
        $candidateEvents=@(Get-WinEvent -LogName Application -FilterXPath $xpath -MaxEvents 301 -ErrorAction Stop)
        if ($candidateEvents.Count -gt 300) {
            $appState='Truncated'
            Add-Finding -Severity Warning -Category Collection -Check ApplicationEventLimit -Message 'Application event analysis covers the 300 newest matching records. Counts may be incomplete.'
        }

        # Event IDs 1000/1001/1002 are reused by other providers. Convert only the
        # standard providers, then classify WER/1001 by EventName. WER creates
        # multiple lifecycle records for one ReportId, so retain one representative.
        $convertedEvents = @($candidateEvents |
            Where-Object {
                ($_.Id -eq 1000 -and $_.ProviderName -eq 'Application Error') -or
                ($_.Id -eq 1002 -and $_.ProviderName -eq 'Application Hang') -or
                ($_.Id -eq 1001 -and $_.ProviderName -eq 'Windows Error Reporting')
            } |
            Sort-Object TimeCreated -Descending |
            Select-Object -First 300 |
            ForEach-Object { ConvertTo-ApplicationCrashRecord -Event $_ })

        $nonWerApplicationEvents = @($convertedEvents | Where-Object { $_.Id -in 1000,1002 })
        $werRecords = @($convertedEvents | Where-Object { $_.Id -eq 1001 })
        $rawWerEventCount = $werRecords.Count

        $applicationWerRecords = @(Get-UniqueWerRecords -Records @(
            $werRecords | Where-Object { Test-ApplicationWerRecord -Record $_ }
        ))
        $windowsServicingFailures = @(Get-UniqueWerRecords -Records @(
            $werRecords | Where-Object { [string]$_.WerEventName -match '^WindowsWcp' }
        ))
        $otherWerReports = @(Get-UniqueWerRecords -Records @(
            $werRecords | Where-Object {
                -not (Test-ApplicationWerRecord -Record $_) -and
                [string]$_.WerEventName -notmatch '^WindowsWcp'
            }
        ))

        $edgeInstallerTelemetry = @($otherWerReports | Where-Object {
            [string]$_.TelemetryClassification -eq 'EdgeOrCopilotInstallerTelemetry'
        })

        $applicationCrashes = @($nonWerApplicationEvents + $applicationWerRecords |
            Sort-Object TimeCreated -Descending)

        $remediationCandidates = @($convertedEvents |
            Where-Object {
                $_.RemediationClass -notin @('None','PolicyExpectedNoAction')
            } |
            Group-Object Fingerprint |
            ForEach-Object {
                $records = @($_.Group | Sort-Object TimeCreated)
                $latestRecord = $records[-1]
                $reportIds = @($records |
                    ForEach-Object { $_.ReportId } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    Sort-Object -Unique)

                [pscustomobject][ordered]@{
                    Fingerprint          = [string]$latestRecord.Fingerprint
                    FingerprintVersion   = [string]$latestRecord.FingerprintVersion
                    FingerprintAlgorithm = [string]$latestRecord.FingerprintAlgorithm
                    RemediationClass     = [string]$latestRecord.RemediationClass
                    RemediationEligible  = [bool]$latestRecord.RemediationEligible
                    RemediationReason    = [string]$latestRecord.RemediationReason
                    OccurrenceCount      = $records.Count
                    DistinctReportCount  = $reportIds.Count
                    FirstSeen            = [string]$records[0].TimeCreated
                    LastSeen             = [string]$latestRecord.TimeCreated
                    Evidence             = $latestRecord
                }
            } |
            Sort-Object LastSeen -Descending)
    }
    catch {
        if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') {
            $appState='Unavailable'
            Write-Log -Level WARN -Message "Application event read failed. $($_.Exception.Message)"
            Add-Finding -Severity Warning -Category Collection -Check ApplicationEvents -Message 'Application crash and servicing history could not be assessed.'
        }
    }

    if ($null -eq $edgeInstallerTelemetry) { $edgeInstallerTelemetry = @() }

    $applicationCrashSummary = @()
    $primaryApplicationCrash = $null

    if ($applicationCrashes.Count -gt 0) {
        $applicationCrashSummary = @($applicationCrashes |
            Group-Object {
                if (-not [string]::IsNullOrWhiteSpace([string]$_.ApplicationName)) {
                    [string]$_.ApplicationName
                }
                else {
                    "Unknown application ({0}/{1})" -f $_.Provider, $_.Id
                }
            } |
            ForEach-Object {
                $events = @($_.Group | Sort-Object TimeCreated)
                $latest = $events[-1]

                $moduleGroups = @($events |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.FaultingModule) } |
                    Group-Object FaultingModule |
                    Sort-Object @{ Expression = 'Count'; Descending = $true }, @{ Expression = 'Name'; Descending = $false })
                $exceptionGroups = @($events |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.ExceptionCode) } |
                    Group-Object ExceptionCode |
                    Sort-Object @{ Expression = 'Count'; Descending = $true }, @{ Expression = 'Name'; Descending = $false })

                [pscustomobject]@{
                    ApplicationName     = [string]$_.Name
                    EventCount          = $events.Count
                    CrashCount          = @($events | Where-Object { $_.IncidentType -eq 'Crash' }).Count
                    HangCount           = @($events | Where-Object { $_.IncidentType -eq 'Hang' }).Count
                    WerCount            = @($events | Where-Object { $_.IncidentType -eq 'WindowsErrorReporting' }).Count
                    FirstSeen           = $events[0].TimeCreated
                    LastSeen            = $latest.TimeCreated
                    LatestApplicationVersion = $latest.ApplicationVersion
                    LatestApplicationPath    = $latest.ApplicationPath
                    TopFaultingModule    = if ($moduleGroups.Count -gt 0) { [string]$moduleGroups[0].Name } else { $null }
                    TopFaultingModuleCount = if ($moduleGroups.Count -gt 0) { [int]$moduleGroups[0].Count } else { 0 }
                    LatestModuleVersion  = $latest.ModuleVersion
                    LatestModulePath     = $latest.ModulePath
                    TopExceptionCode     = if ($exceptionGroups.Count -gt 0) { [string]$exceptionGroups[0].Name } else { $null }
                    TopExceptionCount    = if ($exceptionGroups.Count -gt 0) { [int]$exceptionGroups[0].Count } else { 0 }
                    LatestExceptionCode  = $latest.ExceptionCode
                    LatestEventId        = $latest.Id
                    LatestProvider       = $latest.Provider
                    LatestReportId       = $latest.ReportId
                }
            } |
            Sort-Object @{ Expression = 'EventCount'; Descending = $true }, @{ Expression = 'LastSeen'; Descending = $true })

        if ($applicationCrashSummary.Count -gt 0) {
            $primaryApplicationCrash = $applicationCrashSummary[0]
        }
    }

    $criticalEvents = @()
    foreach ($log in 'System','Application') {
        try {
            $rows = @(Get-WinEvent -FilterHashtable @{
                LogName   = $log
                StartTime = $start
                Level     = 1
            } -MaxEvents 101 -ErrorAction Stop | ForEach-Object {
                [pscustomobject]@{
                    LogName     = $log
                    TimeCreated = $_.TimeCreated.ToUniversalTime().ToString('o')
                    Id          = $_.Id
                    Provider    = $_.ProviderName
                    Message     = ([string]$_.Message -replace '\s+', ' ').Trim()
                }
            })
            if ($rows.Count -gt 100) { $incompleteChannels += "$log (truncated)" }
            $criticalEvents+=@($rows | Select-Object -First 100)
        }
        catch {
            if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') {
                $incompleteChannels += "$log (unavailable)"
                Write-Log -Level 'WARN' -Message ("Critical event query failed for {0}: {1}" -f $log, $_.Exception.Message)
            }
        }
    }

    if ($incompleteChannels.Count) {
        Add-Finding -Severity Warning -Category EventLogs -Check CriticalEvents -Message "Critical event count incomplete. $($incompleteChannels -join ', '). Observed $($criticalEvents.Count)."
    } else {
        $level=if ($criticalEvents.Count -ge $CriticalEventWarningCount) { 'Warning' } else { 'Healthy' }
        Add-Finding -Severity $level -Category EventLogs -Check CriticalEvents -Message "$($criticalEvents.Count) critical events in the last $EventLookbackHours hours." -Value $criticalEvents.Count
    }

    if ($applicationCrashes.Count -gt 0) {
        $detailText = ''
        if ($primaryApplicationCrash) {
            $detailParts = New-Object System.Collections.Generic.List[string]
            $detailParts.Add(("Top application: {0} ({1} event(s))" -f
                $primaryApplicationCrash.ApplicationName, $primaryApplicationCrash.EventCount))

            if ($primaryApplicationCrash.TopFaultingModule) {
                $detailParts.Add(("module: {0}" -f $primaryApplicationCrash.TopFaultingModule))
            }
            if ($primaryApplicationCrash.TopExceptionCode) {
                $detailParts.Add(("exception: {0}" -f $primaryApplicationCrash.TopExceptionCode))
            }
            if ($primaryApplicationCrash.LastSeen) {
                $detailParts.Add(("last: {0}" -f $primaryApplicationCrash.LastSeen))
            }

            $detailText = ' ' + (($detailParts.ToArray()) -join '; ') + '.'
        }

        Add-Finding -Severity 'Warning' -Category 'EventLogs' -Check 'ApplicationCrashes' `
            -Message (("{0} unique genuine application crash/hang event(s) in the last {1} hours.{2}" -f
                $applicationCrashes.Count, $EventLookbackHours, $detailText).Trim()) `
            -Value $applicationCrashes.Count
    }
    elseif ($appState -eq 'Collected') {
        Add-Finding -Severity 'Healthy' -Category 'EventLogs' -Check 'ApplicationCrashes' `
            -Message ("No genuine application crash/hang events in the last {0} hours." -f $EventLookbackHours)
    }

    if ($windowsServicingFailures.Count -gt 0) {
        $primaryServicingFailure = $windowsServicingFailures[0]
        Add-Finding -Severity 'Warning' -Category 'EventLogs' -Check 'WindowsServicingFailures' `
            -Message ("{0} unique Windows servicing/component-store failure report(s) in the last {1} hours. Latest type: {2}; last: {3}." -f
                $windowsServicingFailures.Count,
                $EventLookbackHours,
                $primaryServicingFailure.WerEventName,
                $primaryServicingFailure.TimeCreated) `
            -Value $windowsServicingFailures.Count `
            -Details $windowsServicingFailures
    }
    elseif ($appState -eq 'Collected') {
        Add-Finding -Severity 'Healthy' -Category 'EventLogs' -Check 'WindowsServicingFailures' `
            -Message ("No Windows servicing/component-store failure reports in the last {0} hours." -f $EventLookbackHours)
    }

    if ($otherWerReports.Count -gt 0) {
        Add-Finding -Severity 'Info' -Category 'EventLogs' -Check 'OtherWerReports' `
            -Message ("{0} unique non-application WER report(s) were retained for investigation but do not affect health." -f
                $otherWerReports.Count) `
            -Value $otherWerReports.Count `
            -Details $otherWerReports
    }

    if ($edgeInstallerTelemetry.Count -gt 0) {
        Add-Finding -Severity 'Info' -Category 'EventLogs' -Check 'EdgeInstallerTelemetry' `
            -Message ("{0} Edge/Copilot installer diagnostic report(s) were excluded from application-crash health." -f
                $edgeInstallerTelemetry.Count) `
            -Value $edgeInstallerTelemetry.Count `
            -Details $edgeInstallerTelemetry
    }

    [pscustomobject]@{
        ApplicationReadStatus        = $appState
        IncompleteCriticalChannels   = [string[]]$incompleteChannels
        ObservedCriticalCount        = $criticalEvents.Count
        LookbackHours                = $EventLookbackHours
        ApplicationCrashCount        = if ($appState -eq 'Collected') { $applicationCrashes.Count } else { $null }
        ApplicationCrashes           = New-ObjectArrayForJson -InputObject $applicationCrashes
        ApplicationCrashSummary      = New-ObjectArrayForJson -InputObject $applicationCrashSummary
        PrimaryApplicationCrash      = $primaryApplicationCrash
        ApplicationCrashProviderRule = '1000=Application Error; 1002=Application Hang; 1001=approved application WER EventName only; WER deduplicated by ReportId'
        RawWerEventCount              = if ($appState -eq 'Collected') { $rawWerEventCount } else { $null }
        UniqueWerReportCount          = if ($appState -eq 'Collected') { @($applicationWerRecords).Count + $windowsServicingFailures.Count + $otherWerReports.Count } else { $null }
        WindowsServicingFailureCount  = if ($appState -eq 'Collected') { $windowsServicingFailures.Count } else { $null }
        WindowsServicingFailures      = New-ObjectArrayForJson -InputObject $windowsServicingFailures
        OtherWerReportCount           = if ($appState -eq 'Collected') { $otherWerReports.Count } else { $null }
        OtherWerReports               = New-ObjectArrayForJson -InputObject $otherWerReports
        EdgeInstallerTelemetryCount   = if ($appState -eq 'Collected') { $edgeInstallerTelemetry.Count } else { $null }
        EdgeInstallerTelemetry        = New-ObjectArrayForJson -InputObject $edgeInstallerTelemetry
        RemediationCandidateCount     = $remediationCandidates.Count
        RemediationCandidates         = New-ObjectArrayForJson -InputObject $remediationCandidates
        CriticalEventCount           = if (!$incompleteChannels.Count) { $criticalEvents.Count } else { $null }
        CriticalEvents               = New-ObjectArrayForJson -InputObject $criticalEvents
    }
}

function Get-ServiceHealth {
    $results = @()

    foreach ($serviceName in $CriticalServices) {
        try {
            $service=Get-CimInstance Win32_Service -Filter ("Name='{0}'" -f $serviceName.Replace("'","''")) -OperationTimeoutSec 15 -ErrorAction Stop
        } catch {
            $results += [pscustomobject]@{Name=$serviceName;DisplayName=$null;Exists=$null;State='Unavailable';StartMode=$null;ProcessId=$null;Expectation='Unverified';Healthy=$null}
            Add-Finding -Severity Warning -Category Collection -Check $serviceName -Message "Cannot query service $serviceName. $($_.Exception.Message)"
            continue
        }

        $expectation = if ($script:CriticalServiceExpectations.ContainsKey($serviceName)) {
            [string]$script:CriticalServiceExpectations[$serviceName]
        }
        else {
            'RequiredRunning'
        }

        if (-not $service) {
            $healthy = ($expectation -eq 'Optional')
            $results += [pscustomobject]@{
                Name          = $serviceName
                DisplayName   = $null
                Exists        = $false
                State         = 'NotFound'
                StartMode     = $null
                ProcessId     = $null
                Expectation   = $expectation
                Healthy       = $healthy
            }

            $severity = if ($healthy) { 'Info' } else { 'Critical' }
            Add-Finding -Severity $severity -Category 'Services' -Check $serviceName `
                -Message ("Service {0} is not installed; expectation={1}." -f $serviceName, $expectation)
            continue
        }

        $healthy = switch ($expectation) {
            'RequiredRunning' {
                ($service.State -eq 'Running' -and $service.StartMode -ne 'Disabled')
            }
            'AllowedStoppedManual' {
                (
                    $service.State -eq 'Running' -or
                    ($service.State -eq 'Stopped' -and $service.StartMode -eq 'Manual')
                )
            }
            'Optional' {
                $true
            }
            default {
                ($service.State -eq 'Running')
            }
        }

        $results += [pscustomobject]@{
            Name          = $service.Name
            DisplayName   = $service.DisplayName
            Exists        = $true
            State         = $service.State
            StartMode     = $service.StartMode
            ProcessId     = $service.ProcessId
            Expectation   = $expectation
            Healthy       = $healthy
        }

        $severity = if ($healthy) { 'Healthy' } else { 'Critical' }
        Add-Finding -Severity $severity -Category 'Services' -Check $service.Name `
            -Message ("Service {0}: state={1}, startup={2}, expectation={3}." -f
                $service.Name, $service.State, $service.StartMode, $expectation)
    }

    [pscustomobject]@{
        CheckedCount  = $results.Count
        UnavailableCount= @($results | Where-Object State -eq Unavailable).Count
        UnhealthyCount= @($results | Where-Object { $_.Healthy -eq $false }).Count
        Services      = New-ObjectArrayForJson -InputObject $results
    }
}

function Get-ManagementAgentHealth {
    $registryIssueStart = $script:RegistryInventoryReadIssues.Count
    $serviceInventory = @(Get-CimInstance Win32_Service -OperationTimeoutSec 20 -ErrorAction Stop)
    $processInventory = @(Get-CimInstance Win32_Process -OperationTimeoutSec 20 -ErrorAction Stop)
    $uninstallEntries = @()

    foreach ($path in @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )) {
        $uninstallEntries += @(Get-SafeUninstallRegistryEntries -Path $path |
            Where-Object { Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayName' })
    }

    $agents = @()

    foreach ($pattern in $ManagementAgentPatterns) {
        $escaped = [regex]::Escape($pattern)

        $matchingServices = @($serviceInventory | Where-Object {
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Name') -match $escaped -or
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayName') -match $escaped -or
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'PathName') -match $escaped
        })

        $matchingProcesses = @($processInventory | Where-Object {
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Name') -match $escaped -or
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ExecutablePath') -match $escaped -or
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'CommandLine') -match $escaped
        })

        $matchingProducts = @($uninstallEntries | Where-Object {
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayName') -match $escaped -or
            (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Publisher') -match $escaped
        })

        if ($matchingServices.Count -gt 0 -or $matchingProcesses.Count -gt 0 -or $matchingProducts.Count -gt 0) {
            $services = @($matchingServices | ForEach-Object {
                [pscustomobject]@{
                    Name        = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Name')
                    DisplayName = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayName')
                    State       = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'State')
                    StartMode   = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'StartMode')
                    ProcessId   = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ProcessId')
                }
            })

            $products = @($matchingProducts | ForEach-Object {
                [pscustomobject]@{
                    DisplayName    = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayName')
                    DisplayVersion = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'DisplayVersion')
                    Publisher      = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Publisher')
                    InstallDate    = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'InstallDate')
                }
            })
            $processes = @($matchingProcesses | ForEach-Object {
                [pscustomobject]@{
                    Name           = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Name')
                    ProcessId      = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ProcessId')
                    ExecutablePath = (Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ExecutablePath')
                }
            })

            $serviceHealthy = if ($services.Count -gt 0) {
                @($services | Where-Object { $_.State -eq 'Running' }).Count -gt 0
            } else {
                $processes.Count -gt 0
            }

            $agents += [pscustomobject]@{
                Pattern        = $pattern
                Detected       = $true
                Healthy        = $serviceHealthy
                Services       = New-ObjectArrayForJson -InputObject $services
                Processes      = New-ObjectArrayForJson -InputObject $processes
                InstalledItems = New-ObjectArrayForJson -InputObject $products
            }

            $severity = if ($serviceHealthy) { 'Healthy' } else { 'Warning' }
            Add-Finding -Severity $severity -Category 'ManagementAgents' -Check $pattern `
                -Message ("Management agent '{0}' detected; healthy={1}." -f $pattern, $serviceHealthy)
        }
    }

    if ($agents.Count -eq 0) {
        Add-Finding -Severity 'Warning' -Category 'ManagementAgents' -Check 'AgentDetection' `
            -Message 'No recognized endpoint management or security agent was detected.'
    }

    [pscustomobject]@{
        RegistryReadComplete = ($script:RegistryInventoryReadIssues.Count -eq $registryIssueStart)
        PatternsChecked = New-StringArrayForJson -InputObject $ManagementAgentPatterns
        DetectedCount    = $agents.Count
        Agents           = New-ObjectArrayForJson -InputObject $agents
    }
}


function Get-EdgeHealth {
    $edgePaths = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe')
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Leaf) }

    $edgePath = $edgePaths | Select-Object -First 1
    $version = $null
    $fileDate = $null
    if ($edgePath) {
        $edgeFile = Get-Item -LiteralPath $edgePath
        $version = $edgeFile.VersionInfo.ProductVersion
        $fileDate = $edgeFile.LastWriteTimeUtc.ToString('o')
    }

    $serviceNames = @('edgeupdate','edgeupdatem','MicrosoftEdgeElevationService')
    $services = @()
    foreach ($name in $serviceNames) {
        $svc = Get-CimInstance Win32_Service -Filter ("Name='{0}'" -f $name) -ErrorAction SilentlyContinue
        if ($svc) {
            $services += [pscustomobject]@{
                Name      = $svc.Name
                DisplayName = $svc.DisplayName
                State     = $svc.State
                StartMode = $svc.StartMode
                PathName  = $svc.PathName
            }
        }
    }

    $tasks = @()
    if (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue) {
        $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue |
            Where-Object { $_.TaskName -match 'MicrosoftEdgeUpdate|Microsoft Edge Update' } |
            ForEach-Object {
                $info = Get-ScheduledTaskInfo -TaskName $_.TaskName -TaskPath $_.TaskPath -ErrorAction SilentlyContinue
                [pscustomobject]@{
                    TaskName       = $_.TaskName
                    TaskPath       = $_.TaskPath
                    State          = [string]$_.State
                    LastRunTime    = if ($info -and $info.LastRunTime) { $info.LastRunTime.ToUniversalTime().ToString('o') } else { $null }
                    LastTaskResult = if ($info) { $info.LastTaskResult } else { $null }
                    NextRunTime    = if ($info -and $info.NextRunTime) { $info.NextRunTime.ToUniversalTime().ToString('o') } else { $null }
                }
            })
    }

    $policyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate'
    $policy = [ordered]@{
        Present                      = Test-Path -LiteralPath $policyPath
        UpdateDefault                = Get-RegistryValueSafe -Path $policyPath -Name 'UpdateDefault'
        StableChannelUpdate          = Get-RegistryValueSafe -Path $policyPath -Name 'Update{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
        AutoUpdateCheckPeriodMinutes = Get-RegistryValueSafe -Path $policyPath -Name 'AutoUpdateCheckPeriodMinutes'
        TargetVersionPrefix          = Get-RegistryValueSafe -Path $policyPath -Name 'TargetVersionPrefix{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
        RollbackToTargetVersion      = Get-RegistryValueSafe -Path $policyPath -Name 'RollbackToTargetVersion{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
    }

    $updatesDisabled = ($policy.UpdateDefault -eq 0 -or $policy.StableChannelUpdate -eq 0)
    $updaterPresent = ($services.Count -gt 0 -or $tasks.Count -gt 0)

    if (-not $edgePath) {
        Add-Finding -Severity 'Warning' -Category 'Applications' -Check 'MicrosoftEdge' `
            -Message 'Microsoft Edge executable was not found.'
        $health = 'Warning'
    } elseif ($updatesDisabled) {
        Add-Finding -Severity 'Critical' -Category 'Applications' -Check 'MicrosoftEdgeUpdate' `
            -Message 'Microsoft Edge updates are disabled by policy.'
        $health = 'Critical'
    } elseif (-not $updaterPresent) {
        Add-Finding -Severity 'Warning' -Category 'Applications' -Check 'MicrosoftEdgeUpdate' `
            -Message 'Edge is installed, but no Edge Update service or scheduled task was detected.'
        $health = 'Warning'
    } else {
        Add-Finding -Severity 'Healthy' -Category 'Applications' -Check 'MicrosoftEdgeUpdate' `
            -Message ("Edge {0} is installed and Edge Update servicing is present." -f $version)
        $health = 'Healthy'
    }

    $edgeCrashes = @()
    try {
        $edgeCrashes = @(Get-WinEvent -FilterHashtable @{
            LogName   = 'Application'
            StartTime = (Get-Date).AddHours(-$EventLookbackHours)
            Id        = 1000,1001,1002
        } -ErrorAction Stop | Where-Object {
            $_.Message -match '(?i)msedge\.exe|Microsoft Edge'
        } | Select-Object -First 50 | ForEach-Object {
            [pscustomobject]@{
                TimeCreated = $_.TimeCreated.ToUniversalTime().ToString('o')
                Id          = $_.Id
                Provider    = $_.ProviderName
                Message     = ($_.Message -replace '\s+', ' ').Trim()
            }
        })
    } catch {
        if ($_.Exception.Message -notmatch 'No events were found') {
            Write-Log -Level 'WARN' -Message ("Edge crash event query failed: {0}" -f $_.Exception.Message)
        }
    }

    [pscustomobject]@{
        Installed          = [bool]$edgePath
        Version            = $version
        ExecutablePath     = $edgePath
        ExecutableModified = $fileDate
        Health             = $health
        UpdatesDisabled    = $updatesDisabled
        UpdateServices     = New-ObjectArrayForJson -InputObject $services
        UpdateTasks        = New-ObjectArrayForJson -InputObject $tasks
        UpdatePolicy       = [pscustomobject]$policy
        CrashCount         = $edgeCrashes.Count
        Crashes            = New-ObjectArrayForJson -InputObject $edgeCrashes
    }
}

function Get-OptionalHealthBaseline {
    if (-not (Test-Path -LiteralPath $HealthBaselinePath -PathType Leaf)) { return $null }
    try { return Get-Content -LiteralPath $HealthBaselinePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
    catch {
        Write-Log -Level 'WARN' -Message ("Health baseline could not be read from {0}: {1}" -f $HealthBaselinePath, $_.Exception.Message)
        return $null
    }
}

function Get-BatteryHealth {
    $batteryRows = @()
    $batteries = @(Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue)
    if ($batteries.Count -eq 0) {
        Add-Finding -Severity 'Info' -Category 'Hardware' -Check 'BatteryHealth' -Message 'No battery was detected; this is expected for desktop computers.'
        return [pscustomobject]@{ Present = $false; BatteryCount = 0; Batteries = [object[]]@() }
    }
    $staticRows = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryStaticData -ErrorAction SilentlyContinue)
    $fullRows = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue)
    $cycleRows = @(Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryCycleCount -ErrorAction SilentlyContinue)
    for ($i = 0; $i -lt $batteries.Count; $i++) {
        $battery = $batteries[$i]
        $design = if ($i -lt $staticRows.Count) { [double]$staticRows[$i].DesignedCapacity } else { $null }
        $full = if ($i -lt $fullRows.Count) { [double]$fullRows[$i].FullChargedCapacity } else { $null }
        $wear = if ($design -and $design -gt 0 -and $null -ne $full) { [math]::Round((1 - ($full / $design)) * 100, 2) } else { $null }
        $healthPercent = if ($null -ne $wear) { [math]::Round(100 - $wear, 2) } else { $null }
        $row = [pscustomobject]@{
            Name=$battery.Name; DeviceId=$battery.DeviceID; Status=$battery.Status; Chemistry=$battery.Chemistry
            EstimatedChargeRemainingPercent=$battery.EstimatedChargeRemaining; EstimatedRunTimeMinutes=$battery.EstimatedRunTime
            DesignCapacityMWh=$design; FullChargeCapacityMWh=$full; HealthPercent=$healthPercent; WearPercent=$wear
            CycleCount=if ($i -lt $cycleRows.Count) { $cycleRows[$i].CycleCount } else { $null }
        }
        $batteryRows += $row
        $severity = if ($null -ne $wear -and $wear -ge $BatteryWearWarningPercent) { 'Warning' } else { 'Healthy' }
        Add-Finding -Severity $severity -Category 'Hardware' -Check 'BatteryHealth' `
            -Message ("Battery health={0}%; wear={1}%; warning threshold={2}%." -f $healthPercent,$wear,$BatteryWearWarningPercent) `
            -Value $healthPercent -Details $row
    }
    [pscustomobject]@{ Present=$true; BatteryCount=$batteryRows.Count; Batteries=New-ObjectArrayForJson -InputObject $batteryRows }
}

function Get-ActivationHealth {
    $products = @(Get-CimInstance SoftwareLicensingProduct -ErrorAction SilentlyContinue | Where-Object {
        $_.PartialProductKey -and ($_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' -or $_.Name -match '(?i)Office')
    })
    $windows = @($products | Where-Object { $_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' })
    $office = @($products | Where-Object { $_.Name -match '(?i)Office' })
    $windowsLicensed = @($windows | Where-Object LicenseStatus -eq 1).Count -gt 0
    $officeLicensed = @($office | Where-Object LicenseStatus -eq 1).Count -gt 0
    Add-Finding -Severity $(if ($windowsLicensed) {'Healthy'} else {'Warning'}) -Category 'Licensing' -Check 'WindowsActivation' `
        -Message $(if ($windowsLicensed) {'Windows is activated.'} else {'Windows activation could not be confirmed.'})
    if ($office.Count -gt 0) {
        Add-Finding -Severity $(if ($officeLicensed) {'Healthy'} else {'Warning'}) -Category 'Licensing' -Check 'OfficeActivation' `
            -Message $(if ($officeLicensed) {'An activated Office product was detected.'} else {'Office is installed, but no licensed Office product was detected.'})
    } else {
        Add-Finding -Severity 'Info' -Category 'Licensing' -Check 'OfficeActivation' -Message 'No Office licensing product was detected.'
    }
    $rows = @($products | ForEach-Object { [pscustomobject]@{
        Name=$_.Name; Description=$_.Description; ApplicationId=$_.ApplicationID; LicenseStatus=$_.LicenseStatus
        Licensed=($_.LicenseStatus -eq 1); GracePeriodRemainingMinutes=$_.GracePeriodRemaining; PartialProductKey=$_.PartialProductKey
    }})
    [pscustomobject]@{ WindowsLicensed=$windowsLicensed; OfficeDetected=($office.Count -gt 0); OfficeLicensed=$officeLicensed; Products=New-ObjectArrayForJson -InputObject $rows }
}

function Get-TimeSynchronizationHealth {
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='W32Time'" -ErrorAction Stop
    $source=$null; $statusOutput=@(); $sourceExit=$null; $statusExit=$null
    $exe=Join-Path $env:SystemRoot 'System32\w32tm.exe'
    try {
        $raw=@(& $exe /query /source 2>&1)
        $sourceExit=$LASTEXITCODE
        if ($sourceExit -eq 0) { $source=($raw -join ' ').Trim() }
    } catch { $sourceExit=$null }
    try {
        $statusOutput=@(& $exe /query /status /verbose 2>&1 | ForEach-Object { [string]$_ })
        $statusExit=$LASTEXITCODE
    } catch { $statusExit=$null }
    $lastSync=$null; $lastSuccessfulSyncRaw=$null; $stratum=$null; $leap=$null
    if ($statusExit -eq 0) {
        foreach ($line in $statusOutput) {
            if ($line -match '^\s*Last Successful Sync Time:\s*(.+)$') {
                $lastSuccessfulSyncRaw=$Matches[1].Trim()
                $parsed=[datetime]::MinValue
                if ([datetime]::TryParse($lastSuccessfulSyncRaw,[ref]$parsed)) { $lastSync=$parsed }
            }
            if ($line -match '^\s*Stratum:\s*(\d+)') { $stratum=[int]$Matches[1] }
            if ($line -match '^\s*Leap Indicator:\s*(\d+)') { $leap=[int]$Matches[1] }
        }
    }
    $hours=if ($lastSync) { ((Get-Date).ToUniversalTime()-$lastSync.ToUniversalTime()).TotalHours }
    $ageHours=if ($null -ne $hours) { [math]::Round($hours,2) }
    $state=if (-not $service -or $service.State -ne 'Running') {'ServiceUnavailable'}
        elseif ($sourceExit -ne 0 -or $statusExit -ne 0 -or !$source) {'QueryFailed'}
        elseif ($source -match 'Local CMOS Clock|Free-running|error' -or $leap -eq 3 -or $stratum -eq 0 -or $stratum -ge 16) {'Unsynchronized'}
        elseif ($null -eq $hours -or $null -eq $stratum -or $leap -notin 0,1,2 -or $hours -lt 0) {'Unverified'}
        elseif ($hours -gt $TimeSyncWarningHours) {'Stale'}
        else {'Verified'}
    $result = [pscustomobject]@{
        ServiceState=if ($service) {$service.State} else {$null}; ServiceStartMode=if ($service) {$service.StartMode} else {$null}
        Source=$source; Stratum=$stratum; LastSuccessfulSyncTime=if ($lastSync) {$lastSync.ToUniversalTime().ToString('o')} else {$null}
        LastSuccessfulSyncRaw=$lastSuccessfulSyncRaw; HoursSinceLastSync=$ageHours; WarningThresholdHours=$TimeSyncWarningHours
        Status=$state; LeapIndicator=$leap; SourceExitCode=$sourceExit; StatusExitCode=$statusExit
        RawStatus=New-StringArrayForJson -InputObject $statusOutput
    }
    $level=if ($state -eq 'Verified') {'Healthy'} else {'Warning'}
    Add-Finding -Severity $level -Category 'Time' -Check 'TimeSynchronization' -Message "Windows Time $state. Service=$($result.ServiceState), source=$source, hours since sync=$ageHours." -Details $result
    return $result
}
function Get-MaintenanceScheduledTaskHealth {
    if (-not (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue)) {
        Add-Finding -Severity 'Warning' -Category 'ScheduledTasks' -Check 'MaintenanceTasks' -Message 'ScheduledTasks cmdlets are unavailable.'
        return [pscustomobject]@{ Available=$false; TaskCount=0; UnhealthyCount=0; Tasks=[object[]]@() }
    }
    $rows = @()
    $assessmentTime = Get-Date
    $assessmentDay = $assessmentTime.Date
    $getActionDescription = {
        param($Action)

        if ($null -eq $Action) { return '[Unknown action]' }

        $execute = Get-ObjectPropertyValueSafe -InputObject $Action -Name 'Execute'
        $arguments = Get-ObjectPropertyValueSafe -InputObject $Action -Name 'Arguments'
        if (-not [string]::IsNullOrWhiteSpace([string]$execute)) {
            return ('{0} {1}' -f $execute, $arguments).Trim()
        }

        $classId = Get-ObjectPropertyValueSafe -InputObject $Action -Name 'ClassId'
        if (-not [string]::IsNullOrWhiteSpace([string]$classId)) {
            return ('COM Handler: {0}' -f $classId)
        }

        $actionType = $null
        if ($Action.PSObject.Properties['CimClass'] -and $Action.CimClass) {
            $actionType = Get-ObjectPropertyValueSafe -InputObject $Action.CimClass -Name 'CimClassName'
        }
        if ([string]::IsNullOrWhiteSpace([string]$actionType)) {
            $actionType = $Action.GetType().Name
        }
        return ('[{0}]' -f $actionType)
    }
    $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
        $actionText = (@($_.Actions | ForEach-Object { & $getActionDescription $_ }) -join ' ')
        $_.TaskPath -match '(?i)Compton|Maintenance' -or $_.TaskName -match '(?i)Compton|Maintenance|Endpoint.Health|Lab.Application|Windows.Update|Force.Reboot|Time.Sync|Deep.Freeze' -or $actionText -match '(?i)C:\\Scripts\\'
    })
    foreach ($task in $tasks) {
        $info = Get-ScheduledTaskInfo -TaskName $task.TaskName -TaskPath $task.TaskPath -ErrorAction SilentlyContinue
        $lastRun = if ($info -and $info.LastRunTime -and $info.LastRunTime.Year -gt 1999) {$info.LastRunTime} else {$null}
        $ageDays = if ($lastRun) {[math]::Round(((Get-Date)-$lastRun).TotalDays,2)} else {$null}
        $resultCode = if ($info) {[uint32]$info.LastTaskResult} else {$null}; $enabled = [bool]$task.Settings.Enabled
        $unhealthy = $enabled -and (($null -ne $resultCode -and $resultCode -ne 0 -and $resultCode -ne 267009) -or ($null -eq $lastRun) -or ($ageDays -gt $ScheduledTaskStaleDays))
        # Classify only owned tasks with exclusively Sunday weekly triggers.
        # Mixed/daily/unknown schedules retain the existing health assessment.
        $actionText = (@($task.Actions | ForEach-Object { & $getActionDescription $_ }) -join ' ')
        $ownedTask = $task.TaskPath -match '(?i)Compton' -or $task.TaskName -match '(?i)Compton' -or $actionText -match '(?i)C:\\Scripts\\'
        $triggers = @($task.Triggers | Where-Object { $null -ne $_ })
        $sundayOnly = $ownedTask -and $triggers.Count -gt 0
        foreach ($trigger in $triggers) {
            $triggerClass = Get-ObjectPropertyValueSafe -InputObject $trigger -Name 'CimClass'
            $className = if ($triggerClass) {Get-ObjectPropertyValueSafe -InputObject $triggerClass -Name 'CimClassName'} else {$null}
            $days = Get-ObjectPropertyValueSafe -InputObject $trigger -Name 'DaysOfWeek'
            if ($className -ne 'MSFT_TaskWeeklyTrigger' -or $null -eq $days -or [int]$days -ne 1) {
                $sundayOnly = $false
            }
        }
        $rawUnhealthy = $unhealthy
        $onDemandOnly = $ownedTask -and $triggers.Count -eq 0
        # 0x41301/0x41303 are scheduler statuses, not failed executions.
        $executionFailed = $null -ne $lastRun -and $null -ne $resultCode -and
            $resultCode -notin @(0,267009,267011)
        $suppressed = $false
        $assessmentReason = 'NormalScheduleAssessment'
        if ($sundayOnly) {
            # Fresh weekday runs are assessed regardless of launch source.
            # LastRunTime does not distinguish a manual run from a missed trigger.
            if ($lastRun -and $lastRun.Date -eq $assessmentDay) {
                $assessmentReason = 'SundayTaskRanToday'
            }
            elseif ($assessmentTime.DayOfWeek -eq [DayOfWeek]::Sunday) {
                # Assess missing/stale Sunday work only once a scheduled start is due.
                $dueToday = $false
                foreach ($trigger in $triggers) {
                    $boundary = Get-ObjectPropertyValueSafe -InputObject $trigger -Name 'StartBoundary'
                    if ($boundary) {
                        try {
                            $startTime = [datetime]::Parse([string]$boundary)
                            if ($assessmentTime -ge $assessmentDay.Add($startTime.TimeOfDay) -and $assessmentTime -ge $startTime) {$dueToday=$true}
                        } catch {}
                    }
                }
                if ($dueToday) {$assessmentReason='SundayScheduledStartDue'}
                else {$suppressed=$true; $assessmentReason='SundayScheduledStartNotDue'}
            }
            else {
                $suppressed=$true
                $assessmentReason='HistoricalSundayResultOutsideRunDay'
            }
        }
        # A confirmed failed execution remains actionable on any day.
        # Triggerless owned tasks have no expected run interval; do not age them.
        if ($executionFailed) {
            $suppressed = $false
            $assessmentReason = 'ActualExecutionFailure'
        }
        elseif ($onDemandOnly -and $null -ne $info -and
            $resultCode -in @(0,267009,267011)) {
            $suppressed = $true
            $assessmentReason = 'OnDemandTaskNoScheduledRunExpected'
        }
        # WinSAT benchmarking has no school-required freshness interval.
        # Only suppress inactivity/status results; retain failures and unavailable info.
        if ($task.TaskPath -ieq '\Microsoft\Windows\Maintenance\' -and
            $task.TaskName -ieq 'WinSAT' -and $null -ne $info -and
            $null -ne $resultCode -and $resultCode -in @(0,267009,267011)) {
            $suppressed = $true
            $assessmentReason = 'WinSATInactivityNotMonitored'
        }
        # School-wide exclusion: Windows app-list backup is not used.
        # Preserve raw results for inventory; never change the Windows task itself.
        if ($task.TaskPath -ieq '\Microsoft\Windows\AppListBackup\') {
            $suppressed = $true
            $assessmentReason = 'ExcludedAppListBackupNotUsedAtSchool'
        }
        if ($suppressed) {$unhealthy=$false}
        $row = [pscustomobject]@{
            TaskName=$task.TaskName; TaskPath=$task.TaskPath; State=[string]$task.State; Enabled=$enabled
            LastRunTime=if ($lastRun) {$lastRun.ToUniversalTime().ToString('o')} else {$null}; DaysSinceLastRun=$ageDays
            LastTaskResult=$resultCode; LastTaskResultHex=if ($null -ne $resultCode) {'0x{0:X8}' -f $resultCode} else {$null}
            NextRunTime=if ($info -and $info.NextRunTime -and $info.NextRunTime.Year -gt 1999) {$info.NextRunTime.ToUniversalTime().ToString('o')} else {$null}
            MissedRuns=if ($info) {$info.NumberOfMissedRuns} else {$null}; Unhealthy=$unhealthy
            SundayOnly=$sundayOnly; OnDemandOnly=$onDemandOnly; ExecutionFailed=$executionFailed; FindingSuppressed=$suppressed; AssessmentReason=$assessmentReason; RawUnhealthy=$rawUnhealthy
            Actions=New-StringArrayForJson -InputObject @($task.Actions | ForEach-Object { & $getActionDescription $_ })
        }
        $rows += $row
        if ($unhealthy) {
            Add-Finding -Severity 'Warning' -Category 'ScheduledTasks' -Check 'MaintenanceTask' `
                -Message ("Scheduled task {0}{1} is unhealthy: result={2}; days since run={3}; state={4}." -f $task.TaskPath,$task.TaskName,$row.LastTaskResultHex,$ageDays,$task.State) `
                -Value $task.TaskName -Details $row
        }
    }
    $unhealthyRows = @($rows | Where-Object Unhealthy)
    if ($tasks.Count -eq 0) { Add-Finding -Severity 'Warning' -Category 'ScheduledTasks' -Check 'MaintenanceTasks' -Message 'No Compton maintenance scheduled tasks were detected.' }
    elseif ($unhealthyRows.Count -eq 0) { Add-Finding -Severity 'Healthy' -Category 'ScheduledTasks' -Check 'MaintenanceTasks' -Message ("No currently assessed maintenance task failures; {0} tasks inventoried (historical Sunday results may be suppressed)." -f $tasks.Count) }
    [pscustomobject]@{ Available=$true; TaskCount=$rows.Count; UnhealthyCount=$unhealthyRows.Count; StaleThresholdDays=$ScheduledTaskStaleDays; Tasks=New-ObjectArrayForJson -InputObject $rows }
}

function Get-DriverCurrencyHealth {
    param($Baseline)
    $pnpIds = @{}
    foreach ($dev in @(Get-CimInstance Win32_PnPEntity -Property DeviceID,HardwareID,CompatibleID -ErrorAction SilentlyContinue)) {
        if ($dev.DeviceID) { $pnpIds[$dev.DeviceID] = $dev }
    }
    $cutoff=(Get-Date).AddDays(-$DriverAgeWarningDays); $rows=@(); $oldDrivers=@()
    foreach ($driver in @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue)) {
        $driverDate=Convert-CimDate $driver.DriverDate; $ageDays=if ($driverDate) {[math]::Round(((Get-Date)-$driverDate).TotalDays,0)} else {$null}
        $placeholder=$driver.DriverProviderName -match '(?i)^Microsoft$' -and $driverDate -and $driverDate.Year -le 2006
        $isOld=$driverDate -and $driverDate -lt $cutoff -and -not $placeholder
        $entity = $pnpIds[[string]$driver.DeviceID]
        $hwIds = @(); $compatIds = @()
        if ($entity) { $hwIds = $entity.HardwareID; $compatIds = $entity.CompatibleID }
        $row=[pscustomobject]@{ HardwareIds=@($hwIds | Where-Object { $_ }); CompatibleIds=@($compatIds | Where-Object { $_ }); DeviceName=$driver.DeviceName; DeviceId=$driver.DeviceID; DeviceClass=$driver.DeviceClass; Manufacturer=$driver.Manufacturer
            DriverProvider=$driver.DriverProviderName; DriverVersion=$driver.DriverVersion; DriverDateUtc=if ($driverDate) {$driverDate.ToUniversalTime().ToString('o')} else {$null}
            DriverAgeDays=$ageDays; InfName=$driver.InfName; IsSigned=[bool]$driver.IsSigned; Signer=$driver.Signer; OlderThanThreshold=$isOld }
        $rows+=$row; if ($isOld) {$oldDrivers+=$row}
    }
    $baselineDriverRules = Get-ObjectPropertyValueSafe -InputObject $Baseline -Name 'Drivers'
    $rules = @()
    if ($null -ne $baselineDriverRules) {
        $rules = @($baselineDriverRules | ForEach-Object { $_ })
    }
    $mismatches=@()
    foreach ($rule in $rules) {
        $deviceIdRegex = Get-ObjectPropertyValueSafe -InputObject $rule -Name 'DeviceIdRegex'
        $deviceNameRegex = Get-ObjectPropertyValueSafe -InputObject $rule -Name 'DeviceNameRegex'
        $minimumVersion = Get-ObjectPropertyValueSafe -InputObject $rule -Name 'MinimumVersion'
        foreach ($match in @($rows | Where-Object { ($deviceIdRegex -and $_.DeviceId -match [string]$deviceIdRegex) -or ($deviceNameRegex -and $_.DeviceName -match [string]$deviceNameRegex) })) {
            try { if ($minimumVersion -and [version]$match.DriverVersion -lt [version]$minimumVersion) { $mismatches += [pscustomobject]@{DeviceName=$match.DeviceName;DeviceId=$match.DeviceId;CurrentVersion=$match.DriverVersion;MinimumVersion=[string]$minimumVersion} } } catch { }
        }
    }
    foreach ($mismatch in $mismatches) { Add-Finding -Severity 'Warning' -Category 'Drivers' -Check 'DriverBaseline' -Message ("{0} driver {1} is below approved minimum {2}." -f $mismatch.DeviceName,$mismatch.CurrentVersion,$mismatch.MinimumVersion) -Details $mismatch -FingerprintComponents @($mismatch.DeviceName,$mismatch.DeviceId) }
    if ($mismatches.Count -eq 0) { Add-Finding -Severity 'Healthy' -Category 'Drivers' -Check 'DriverBaseline' -Message ("No approved driver-baseline violations detected; baseline rules={0}." -f $rules.Count) }
    [pscustomobject]@{ DriverCount=$rows.Count; OldDriverCount=$oldDrivers.Count; AgeThresholdDays=$DriverAgeWarningDays
        InstalledDrivers=New-ObjectArrayForJson -InputObject @($rows | Select-Object DeviceName,DeviceId,DeviceClass,DriverProvider,DriverVersion,InfName,HardwareIds,CompatibleIds)
        OldDrivers=New-ObjectArrayForJson -InputObject @($oldDrivers | Sort-Object DriverAgeDays -Descending | Select-Object -First 100)
        BaselineConfigured=($rules.Count -gt 0); BaselineRuleCount=$rules.Count; BaselineMismatchCount=$mismatches.Count; BaselineMismatches=New-ObjectArrayForJson -InputObject $mismatches }
}

function Get-NetworkDiagnosticsHealth {
    $gatewayResults=@()
    foreach ($gateway in @(Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Where-Object NextHop | Select-Object -ExpandProperty NextHop -Unique)) {
        $gatewayResults += [pscustomobject]@{Address=$gateway;Reachable=[bool](Test-Connection -ComputerName $gateway -Count 1 -Quiet -ErrorAction SilentlyContinue)}
    }
    $dnsAddresses=@(); $dnsError=$null
    try {$dnsAddresses=@(Resolve-DnsName -Name $DnsTestName -Type A -DnsOnly -ErrorAction Stop | Where-Object IPAddress | Select-Object -ExpandProperty IPAddress -Unique)} catch {$dnsError=$_.Exception.Message}
    $statistics=@()
    if (Get-Command Get-NetAdapterStatistics -ErrorAction SilentlyContinue) {
        $statistics = @(Get-NetAdapterStatistics -ErrorAction SilentlyContinue | ForEach-Object {
            [pscustomobject]@{
                Name                 = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'Name'
                ReceivedBytes        = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ReceivedBytes'
                SentBytes            = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'SentBytes'
                ReceivedDiscarded    = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ReceivedDiscarded'
                OutboundDiscarded    = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'OutboundDiscarded'
                ReceivedPacketErrors = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'ReceivedPacketErrors'
                OutboundPacketErrors = Get-ObjectPropertyValueSafe -InputObject $_ -Name 'OutboundPacketErrors'
            }
        })
    }
    $gatewayHealthy=$gatewayResults.Count -gt 0 -and @($gatewayResults | Where-Object Reachable).Count -gt 0; $dnsHealthy=$dnsAddresses.Count -gt 0; $healthy=$gatewayHealthy -and $dnsHealthy
    $result=[pscustomobject]@{DnsTestName=$DnsTestName;DnsResolved=$dnsHealthy;DnsAddresses=New-StringArrayForJson -InputObject $dnsAddresses;DnsError=$dnsError
        GatewayReachable=$gatewayHealthy;Gateways=New-ObjectArrayForJson -InputObject $gatewayResults;AdapterStatistics=New-ObjectArrayForJson -InputObject $statistics}
    Add-Finding -Severity $(if ($healthy) {'Healthy'} else {'Warning'}) -Category 'Network' -Check 'NetworkDiagnostics' -Message ("Gateway reachable={0}; DNS resolution for {1}={2}." -f $gatewayHealthy,$DnsTestName,$dnsHealthy) -Details $result
    return $result
}

function ConvertTo-CrashEvidenceRecord {
    param([Parameter(Mandatory)]$Event)
    $data=[ordered]@{}
    try {
        [xml]$xml=$Event.ToXml()
        foreach($node in @($xml.Event.EventData.Data)) {
            if($null -ne $node -and $node.Name){$data[[string]$node.Name]=[string]$node.'#text'}
        }
    } catch {}
    $code=0L
    if($Event.Id -eq 41 -and $data.Contains('BugcheckCode')) {
        try{$code=[long]$data['BugcheckCode']}catch{}
    } elseif($Event.Id -eq 1001 -and $data.Contains('param1')) {
        $match=[regex]::Match([string]$data['param1'],'(?i)0x([0-9a-f]+)')
        if($match.Success){try{$code=[Convert]::ToInt64($match.Groups[1].Value,16)}catch{}}
    }
    $message='';try{$message=([string]$Event.Message -replace '\s+',' ').Trim()}catch{}
    if($message.Length -gt 2048){$message=$message.Substring(0,2048)}
    $hex=if($code -gt 0){'0x{0:X8}' -f $code}else{$null}
    $label=switch($code){239{'CRITICAL_PROCESS_DIED'};340{'UNEXPECTED_STORE_EXCEPTION'};default{$null}}
    [pscustomobject]@{TimeCreated=$Event.TimeCreated.ToUniversalTime().ToString('o');Id=[int]$Event.Id
        Provider=[string]$Event.ProviderName;RecordId=[long]$Event.RecordId;Message=$message
        BugcheckCode=$code;BugcheckHex=$hex;StopName=$label;EventData=$data}
}

function ConvertTo-CrashIncidents {
    param([AllowEmptyCollection()][object[]]$Events=@(),[AllowEmptyCollection()][object[]]$Dumps=@())
    $power=@($Events | Where-Object {$_.Id -eq 41 -and $_.Provider -eq 'Microsoft-Windows-Kernel-Power'})
    $bugchecks=@($Events | Where-Object {$_.Id -eq 1001 -and $_.Provider -eq 'Microsoft-Windows-WER-SystemErrorReporting'})
    $shutdowns=@($Events | Where-Object {$_.Id -eq 6008 -and $_.Provider -eq 'EventLog'})
    $anchors=@($power)
    foreach($entry in $bugchecks){
        $near=@($power | Where-Object {[math]::Abs((([datetimeoffset]$_.TimeCreated)-([datetimeoffset]$entry.TimeCreated)).TotalSeconds) -le 180})
        if(!$near.Count){$anchors+=@($entry)}
    }
    foreach($entry in $shutdowns){
        $near=@($anchors | Where-Object {[math]::Abs((([datetimeoffset]$_.TimeCreated)-([datetimeoffset]$entry.TimeCreated)).TotalSeconds) -le 90})
        if(!$near.Count){$anchors+=@($entry)}
    }
    foreach($anchor in @($anchors | Sort-Object TimeCreated -Descending)){
        $when=[datetimeoffset]$anchor.TimeCreated
        $near=@($Events | Where-Object {[math]::Abs((([datetimeoffset]$_.TimeCreated)-$when).TotalSeconds) -le 180} | Sort-Object TimeCreated)
        $bug=$anchor
        if($bug.BugcheckCode -eq 0){$candidate=@($near | Where-Object {$_.Id -eq 1001 -and $_.BugcheckCode -gt 0} | Select-Object -First 1);if($candidate.Count){$bug=$candidate[0]}}
        $confirmed=($anchor.Id -eq 1001 -or $bug.BugcheckCode -gt 0)
        $failed=@($near | Where-Object {$_.Provider -eq 'volmgr' -and $_.Id -eq 161})
        $matchingDumps=@($Dumps | Where-Object {[math]::Abs((([datetimeoffset]$_.LastWriteTimeUtc)-$when).TotalMinutes) -le 15})
        $fingerprint=New-StableFingerprint -Namespace 'endpoint.crash' -Components @($env:COMPUTERNAME,$anchor.Provider,[string]$anchor.RecordId,$anchor.TimeCreated)
        [pscustomobject]@{Fingerprint=$fingerprint;DetectedAt=$anchor.TimeCreated;TimeMeaning='Event recording time, usually after reboot; see event details for shutdown time'
            ConfirmedCrash=$confirmed;Kind=$(if($confirmed){'Bugcheck'}else{'UnexpectedRestart'})
            Severity=$(if($confirmed -or $failed.Count -gt 0 -or $anchors.Count -ge 2){'Critical'}else{'Warning'})
            BugcheckCode=$bug.BugcheckCode;BugcheckHex=$bug.BugcheckHex;StopName=$bug.StopName
            AnchorRecordId=$anchor.RecordId;DumpCreationFailed=($failed.Count -gt 0)
            DumpEvidenceStatus=$(if($failed.Count){'WriteFailed'}elseif($matchingDumps.Count){'FileNearEventTime_NotDebuggerVerified'}else{'NoMatchingFileObserved'})
            NearbyDumpFiles=[object[]]$matchingDumps;RelatedEvents=[object[]]$near
            Correlation='Related events are within three minutes; proximity does not establish cause'}
    }
}

function Get-CrashDiagnosticsHealth {
    # Independent seven-day window: four-hour refresh must not hide a Sunday crash.
    $end=(Get-Date).ToUniversalTime();$start=$end.AddDays(-7)
    $raw=@()
    try {
        $raw=@(Get-WinEvent -FilterHashtable @{LogName='System';StartTime=$start;EndTime=$end;Id=41,1001,6008,46,161} -MaxEvents 2001 -ErrorAction Stop)
    } catch {if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){throw}}
    $truncated=$raw.Count -gt 2000
    if($truncated){Add-Finding -Severity Warning -Category Collection -Check CrashEventLimit -Message 'Crash event query exceeded 2000 records; seven-day evidence may be incomplete.'}
    $events=@($raw | Select-Object -First 2000 | Where-Object {
        ($_.Id -eq 41 -and $_.ProviderName -eq 'Microsoft-Windows-Kernel-Power') -or
        ($_.Id -eq 1001 -and $_.ProviderName -eq 'Microsoft-Windows-WER-SystemErrorReporting') -or
        ($_.Id -eq 6008 -and $_.ProviderName -eq 'EventLog') -or
        ($_.Id -in @(46,161) -and $_.ProviderName -eq 'volmgr')
    } | ForEach-Object {ConvertTo-CrashEvidenceRecord $_})
    $relatedStatus='Success'
    try {
        $related=@(Get-WinEvent -FilterHashtable @{LogName='System';StartTime=$start;EndTime=$end;Level=1,2,3} -MaxEvents 3001 -ErrorAction Stop)
        if($related.Count -gt 3000){$relatedStatus='Truncated'}
        $events+=@($related | Select-Object -First 3000 | Where-Object {$_.ProviderName -match 'WHEA|^disk$|stornvme|storahci|storport|Ntfs|^Display$'} | ForEach-Object {ConvertTo-CrashEvidenceRecord $_})
    }catch{if($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound'){$relatedStatus='Unavailable';Write-Log -Level WARN -Message ('Crash-related event query failed: '+$_.Exception.Message)}}
    $dumps=@(Get-ChildItem -Path "$env:SystemRoot\Minidump\*.dmp","$env:SystemRoot\MEMORY.DMP","$env:SystemRoot\LiveKernelReports\*\*.dmp" -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 20 | ForEach-Object {
        [pscustomobject]@{Path=$_.FullName;SizeMB=[math]::Round($_.Length/1MB,2);LastWriteTimeUtc=$_.LastWriteTimeUtc.ToString('o')}})
    $incidents=@(ConvertTo-CrashIncidents -Events $events -Dumps $dumps)
    $checkpoint=Join-Path (Split-Path -Parent $ErrorReportingStatePath) 'CrashDiagnostics.checkpoint.json'
    $seen=@{}
    if(Test-Path -LiteralPath $checkpoint){
        try {
            $state=Get-Content -LiteralPath $checkpoint -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
            if($state.SchemaVersion -eq 1 -and $state.ComputerName -ieq $env:COMPUTERNAME){foreach($row in @($state.Seen)){$seen[[string]$row.Fingerprint]=$true}}
        }catch{Write-Log -Level WARN -Message 'Crash checkpoint unreadable; evidence may replay with the same stable fingerprint.'}
    }
    $new=@($incidents | Where-Object {!$seen.ContainsKey($_.Fingerprint)})
    $script:PendingCrashIncidents=[object[]]$new
    $script:PendingCrashCheckpoint=[ordered]@{Path=$checkpoint;State=[ordered]@{SchemaVersion=1;ComputerName=$env:COMPUTERNAME;SavedUtc=$end.ToString('o');Seen=[object[]]@($incidents | Select-Object Fingerprint,DetectedAt)}}
    $critical=@($incidents | Where-Object Severity -eq 'Critical')
    if($incidents.Count){
        $latest=$incidents[0];$severity=if($critical.Count){'Critical'}else{'Warning'}
        $message='{0} crash/unexpected-restart incident(s) in seven days; {1} new. Latest recorded {2}; stop={3} {4}; dump={5}.' -f $incidents.Count,$new.Count,$latest.DetectedAt,$latest.BugcheckHex,$latest.StopName,$latest.DumpEvidenceStatus
        Add-Finding -Severity $severity -Category Reliability -Check UnexpectedShutdowns -Message $message -Value $incidents.Count -Details $latest
    }elseif(-not $truncated){Add-Finding -Severity Healthy -Category Reliability -Check UnexpectedShutdowns -Message 'No crash or unexpected-restart incidents observed in the last seven days.' -Value 0}
    [pscustomobject]@{EventCount=$events.Count;Events=[object[]]$events;DumpFileCount=$dumps.Count;DumpFiles=[object[]]$dumps
        LookbackDays=7;IncidentCount=$incidents.Count;ConfirmedCrashCount=@($incidents | Where-Object ConfirmedCrash).Count
        CriticalIncidentCount=$critical.Count;NewIncidentCount=$new.Count;NewCriticalIncidentCount=@($new | Where-Object Severity -eq 'Critical').Count
        Incidents=[object[]]$incidents;Truncated=$truncated;RelatedEvidenceStatus=$relatedStatus
        Deduplication='Local checkpoint after telemetry append; centrally deduplicate endpoint.crash by ComputerName and Fingerprint. Frozen-state replay is possible.'}
}

function Publish-CrashIncidents {
    foreach($incident in @($script:PendingCrashIncidents)){
        $event=[ordered]@{'@timestamp'=(Get-Date).ToUniversalTime().ToString('o');EventType='endpoint.crash';SchemaVersion='1.0'
            ComputerName=$env:COMPUTERNAME;ScriptName=$script:ScriptName;ScriptVersion=$script:ScriptVersion;RunId=$script:RunId
            Fingerprint=$incident.Fingerprint;FingerprintVersion='1';FingerprintAlgorithm='SHA256'
            Severity=$incident.Severity;ObservedAt=(Get-Date).ToUniversalTime().ToString('o');Crash=$incident}
        Write-InventoryLine -Path $script:NdjsonPath -JsonLine ($event | ConvertTo-Json -Depth 14 -Compress)
    }
    if($null -ne $script:PendingCrashCheckpoint){
        Ensure-Directory -Path (Split-Path -Parent $script:PendingCrashCheckpoint.Path)
        Write-JsonAtomically -Path $script:PendingCrashCheckpoint.Path -Json ($script:PendingCrashCheckpoint.State | ConvertTo-Json -Depth 8)
    }
}

function Get-BiosCurrencyHealth {
    param($Identity,$Baseline)
    $releaseDate=if ($Identity -and $Identity.BIOSDate) {[datetime]$Identity.BIOSDate} else {$null}; $ageDays=if ($releaseDate) {[math]::Round(((Get-Date)-$releaseDate).TotalDays,0)} else {$null}
    $baselineBiosRules = Get-ObjectPropertyValueSafe -InputObject $Baseline -Name 'BIOS'
    $approved=@(); if ($baselineBiosRules) {foreach ($rule in @($baselineBiosRules)) {
        $modelRegex = Get-ObjectPropertyValueSafe -InputObject $rule -Name 'ModelRegex'
        $approvedRuleVersions = Get-ObjectPropertyValueSafe -InputObject $rule -Name 'ApprovedVersions'
        if ($modelRegex -and $Identity.Model -match [string]$modelRegex) {$approved+=@($approvedRuleVersions)}
    }}
    $configured=$approved.Count -gt 0; $compliant=if ($configured) {$approved -contains [string]$Identity.BIOSVersion} else {$null}
    $result=[pscustomobject]@{Manufacturer=$Identity.Manufacturer;Model=$Identity.Model;CurrentVersion=$Identity.BIOSVersion;ReleaseDateUtc=$Identity.BIOSDate;AgeDays=$ageDays
        AgeWarningThresholdDays=$BiosAgeWarningDays;BaselineConfigured=$configured;ApprovedVersions=New-StringArrayForJson -InputObject $approved;BaselineCompliant=$compliant}
    if ($configured -and -not $compliant) {Add-Finding -Severity 'Warning' -Category 'Firmware' -Check 'BIOSBaseline' -Message ("BIOS {0} is not approved for model {1}." -f $Identity.BIOSVersion,$Identity.Model) -Details $result}
    elseif ($null -ne $ageDays -and $ageDays -gt $BiosAgeWarningDays) {Add-Finding -Severity 'Warning' -Category 'Firmware' -Check 'BIOSAge' -Message ("BIOS release is {0} days old; threshold is {1} days." -f $ageDays,$BiosAgeWarningDays) -Value $ageDays -Details $result}
    else {Add-Finding -Severity 'Healthy' -Category 'Firmware' -Check 'BIOSCurrency' -Message ("BIOS age is {0} days; approved baseline configured={1}." -f $ageDays,$configured) -Details $result}
    return $result
}

function Get-HealthSummary {
    $healthy  = @($script:Findings | ForEach-Object { $_ } | Where-Object Severity -eq 'Healthy').Count
    $info     = @($script:Findings | ForEach-Object { $_ } | Where-Object Severity -eq 'Info').Count
    $warnings = @($script:Findings | ForEach-Object { $_ } | Where-Object Severity -eq 'Warning').Count
    $critical = @($script:Findings | ForEach-Object { $_ } | Where-Object Severity -eq 'Critical').Count

    $status = if ($critical -gt 0) {
        'Critical'
    } elseif ($warnings -gt 0) {
        'Warning'
    } else {
        'Healthy'
    }

    [pscustomobject]@{
        Status        = $status
        HealthyCount  = $healthy
        InfoCount     = $info
        WarningCount  = $warnings
        CriticalCount = $critical
        Findings      = New-ObjectArrayForJson -InputObject $script:Findings
    }
}

function Write-HealthSnapshotSummary {
    param(
        $OperatingSystem,
        $Performance,
        $Storage,
        $DeviceManager,
        $Defender,
        $Firewall,
        $EventLogs,
        $Services,
        $Agents,
        $Edge,
        [Parameter(Mandatory)]$Summary
    )

    Write-Log -Message ("Health summary: Status={0}; Healthy={1}; Info={2}; Warning={3}; Critical={4}." -f `
        $Summary.Status, $Summary.HealthyCount, $Summary.InfoCount, $Summary.WarningCount, $Summary.CriticalCount)

    if ($OperatingSystem) {
        Write-Log -Message ("Operating system: Build={0}; UptimeDays={1}; PendingReboot={2}; Reasons={3}." -f `
            $OperatingSystem.FullBuild, $OperatingSystem.UptimeDays, $OperatingSystem.PendingReboot, `
            (@($OperatingSystem.PendingRebootReasonNames) -join ','))
    }
    if ($Performance) {
        Write-Log -Message ("Performance: CpuAverage={0}%; CpuMaximum={1}%; MemoryUsed={2}% ({3}/{4} GB)." -f `
            $Performance.CpuAveragePercent, $Performance.CpuMaximumPercent, $Performance.MemoryUsedPercent, `
            $Performance.MemoryUsedGB, $Performance.MemoryTotalGB)
    }
    if ($Storage) {
        foreach ($volume in @($Storage.Volumes)) {
            Write-Log -Message ("Volume: Drive={0}; Used={1}% ({2} GB); Free={3} GB; Size={4} GB; FileSystem={5}." -f `
                $volume.DriveLetter, $volume.UsedPercent, $volume.UsedGB, $volume.FreeGB, $volume.SizeGB, $volume.FileSystem)
        }
        if ($Storage.CapabilityAccessManager) {
            $cam = $Storage.CapabilityAccessManager
            Write-Log -Message ("CapabilityAccessManager.db-wal: Status={0}; Exists={1}; SizeGB={2}; PercentOfSystemDrive={3}; WarningGB={4}; CriticalGB={5}." -f `
                $cam.Status, $cam.Exists, $cam.SizeGB, $cam.PercentOfSystemDrive, $cam.WarningThresholdGB, $cam.CriticalThresholdGB)
        }
    }

    Write-Log -Message ("Operational counts: DeviceProblems={0}; DisabledFirewallProfiles={1}; CriticalEvents={2}; ApplicationCrashes={3}; WindowsServicingFailures={4}; UnhealthyServices={5}; ManagementAgents={6}; EdgeHealth={7}; EdgeVersion={8}." -f `
        $(if ($DeviceManager) { $DeviceManager.ProblemCount } else { $null }), `
        $(if ($Firewall) { $Firewall.DisabledProfileCount } else { $null }), `
        $(if ($EventLogs) { $EventLogs.CriticalEventCount } else { $null }), `
        $(if ($EventLogs) { $EventLogs.ApplicationCrashCount } else { $null }), `
        $(if ($EventLogs) { $EventLogs.WindowsServicingFailureCount } else { $null }), `
        $(if ($Services) { $Services.UnhealthyCount } else { $null }), `
        $(if ($Agents) { $Agents.DetectedCount } else { $null }), `
        $(if ($Edge) { $Edge.Health } else { $null }), `
        $(if ($Edge) { $Edge.Version } else { $null }))

    if ($Defender -and $Defender.Available) {
        Write-Log -Message ("Defender: Available={0}; AntivirusEnabled={1}; RealTimeProtection={2}; SignatureVersion={3}; SignatureUpdated={4}; ThreatDetections={5}." -f `
            $Defender.Available, $Defender.AntivirusEnabled, $Defender.RealTimeProtectionEnabled, `
            $Defender.AntivirusSignatureVersion, $Defender.AntivirusSignatureLastUpdated, $Defender.RecentThreatDetectionCount)
    }
    elseif ($Defender) {
        Write-Log -Level 'WARN' -Message 'Defender: status information is unavailable on this endpoint.'
    }

    foreach ($finding in @($Summary.Findings | Where-Object { $_.Severity -in @('Warning','Critical') })) {
        $level = if ($finding.Severity -eq 'Critical') { 'ERROR' } else { 'WARN' }
        Write-Log -Level $level -Message ("Health finding: Severity={0}; Category={1}; Check={2}; Message={3}" -f `
            $finding.Severity, $finding.Category, $finding.Check, $finding.Message)
    }
}

function Test-BiosSettingSensitive {
    param([string]$Name)
    return ([string]$Name -match '(?i)password|passwd|pwd|passphrase|credential|recovery.?key|psid|certificate|private\s*key|secure\s*key')
}

function ConvertFrom-HpBcuExport {
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Lines)

    $settings = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $name = [string]$Lines[$i]
        if ([string]::IsNullOrWhiteSpace($name) -or $name -match '^(?:\s|#|;)' -or $name.Trim() -eq 'BIOSConfig 1.0') { continue }

        $values = New-Object System.Collections.Generic.List[string]
        $selected = $null
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
            $raw = [string]$Lines[$j]
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            if ($raw -notmatch '^\s') { break }
            $value = $raw.Trim()
            if ($value.StartsWith('*')) {
                $selected = $value.TrimStart('*')
                $value = $selected
            }
            if (-not [string]::IsNullOrWhiteSpace($value)) { $values.Add($value) | Out-Null }
        }

        if ($null -eq $selected -and $values.Count -gt 0) { $selected = $values[0] }
        $sensitive = Test-BiosSettingSensitive -Name $name.Trim()
        $settings.Add([pscustomobject][ordered]@{
            Name          = $name.Trim()
            CurrentValue  = if ($sensitive -and $null -ne $selected) { '[REDACTED]' } else { $selected }
            AllowedValues = if ($sensitive) { [object[]]@() } else { New-ObjectArrayForJson -InputObject @($values | Select-Object -Unique) }
            Sensitive     = [bool]$sensitive
        }) | Out-Null
    }
    return @($settings | Sort-Object Name)
}

function ConvertFrom-DellCctkExport {
    param([Parameter(Mandatory)][AllowEmptyString()][string[]]$Lines)

    $settings = New-Object System.Collections.Generic.List[object]
    foreach ($line in $Lines) {
        $text = [string]$line
        if ([string]::IsNullOrWhiteSpace($text) -or $text.TrimStart().StartsWith(';') -or $text.TrimStart().StartsWith('#') -or $text.Trim() -match '^\[.+\]$') { continue }
        if ($text -notmatch '^\s*([^=]+?)\s*=\s*(.*)$') { continue }
        $name = $Matches[1].Trim()
        $value = $Matches[2].Trim()
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        $sensitive = Test-BiosSettingSensitive -Name $name
        $settings.Add([pscustomobject][ordered]@{
            Name          = $name
            CurrentValue  = if ($sensitive -and -not [string]::IsNullOrWhiteSpace($value)) { '[REDACTED]' } else { $value }
            AllowedValues = [object[]]@()
            Sensitive     = [bool]$sensitive
        }) | Out-Null
    }
    return @($settings | Sort-Object Name -Unique)
}

function Get-VendorBiosSettingsInventory {
    param([Parameter(Mandatory)]$Identity)

    $manufacturer = [string](Get-ObjectPropertyValueSafe -InputObject $Identity -Name 'Manufacturer')
    $vendor = if ($manufacturer -match '(?i)Dell') { 'Dell' } elseif ($manufacturer -match '(?i)HP|Hewlett') { 'HP' } else { 'Other' }
    $result = [ordered]@{
        Vendor           = $vendor
        Provider         = $null
        Status           = 'NotApplicable'
        CollectedAtUtc   = (Get-Date).ToUniversalTime().ToString('o')
        BIOSVersion      = [string](Get-ObjectPropertyValueSafe -InputObject $Identity -Name 'BIOSVersion')
        BIOSReleaseDateUtc = [string](Get-ObjectPropertyValueSafe -InputObject $Identity -Name 'BIOSDate')
        SettingsCount    = 0
        Settings         = [object[]]@()
        CollectionError  = $null
        SnapshotPath     = $BiosSettingsSnapshotPath
    }

    $working = Join-Path $env:TEMP ("Compton-BIOS-Inventory-{0}" -f $script:RunId)
    try {
        Ensure-Directory -Path $working
        if ($vendor -eq 'HP') {
            $result.Provider = 'HP BIOS Configuration Utility'
            $bcuSource = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
            if (-not (Test-Path -LiteralPath $bcuSource -PathType Leaf)) { throw "HP BIOS Configuration Utility was not found: $bcuSource" }
            foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop | Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
                Copy-Item -LiteralPath $file.FullName -Destination $working -Force -ErrorAction Stop
            }
            $bcu = Join-Path $working 'BIOSConfigUtility64.exe'
            $export = Join-Path $working 'hp-bios-settings.txt'
            $output = @(& $bcu "/Get:$export" 2>&1)
            $exitCode = $LASTEXITCODE
            if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $export -PathType Leaf)) {
                throw "HP BIOS settings export failed. Utility exit code $exitCode."
            }
            $result.Settings = New-ObjectArrayForJson -InputObject @(ConvertFrom-HpBcuExport -Lines @(Get-Content -LiteralPath $export -ErrorAction Stop))
        }
        elseif ($vendor -eq 'Dell') {
            $result.Provider = 'Dell Command Configure'
            $cctkSource = Join-Path $DellCommandConfigureShare 'X86_64\cctk.exe'
            if (-not (Test-Path -LiteralPath $cctkSource -PathType Leaf)) { throw "Dell Command Configure was not found: $cctkSource" }
            $source = Get-Item -LiteralPath $cctkSource -ErrorAction Stop
            Copy-Item -Path (Join-Path $source.DirectoryName '*') -Destination $working -Recurse -Force -ErrorAction Stop
            $cctk = Join-Path $working 'cctk.exe'
            $export = Join-Path $working 'dell-bios-settings.ini'
            $output = @(& $cctk ("--outfile={0}" -f $export) 2>&1)
            $exitCode = $LASTEXITCODE
            if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $export -PathType Leaf)) {
                throw "Dell BIOS settings export failed. Utility exit code $exitCode."
            }
            $result.Settings = New-ObjectArrayForJson -InputObject @(ConvertFrom-DellCctkExport -Lines @(Get-Content -LiteralPath $export -ErrorAction Stop))
        }

        if ($vendor -in @('HP','Dell')) {
            $result.SettingsCount = @($result.Settings).Count
            $result.Status = if ($result.SettingsCount -gt 0) { 'Collected' } else { 'NoSettingsReturned' }
            if ($result.SettingsCount -eq 0) { throw "$vendor BIOS utility completed without returning any settings." }
        }
    }
    catch {
        $result.Status = 'CollectionFailed'
        $result.CollectionError = $_.Exception.Message
        Add-Finding -Severity 'Info' -Category 'Firmware' -Check 'BIOSSettingsInventory' `
            -Message ("{0} BIOS settings could not be inventoried: {1}" -f $vendor, $_.Exception.Message) -Details ([pscustomobject]$result)
    }
    finally {
        Remove-Item -LiteralPath $working -Recurse -Force -ErrorAction SilentlyContinue
    }

    $snapshot = [pscustomobject][ordered]@{
        SchemaVersion = '1.0'
        ComputerName  = $env:COMPUTERNAME
        RunId         = $script:RunId
        Inventory     = [pscustomobject]$result
    }
    $snapshotDirectory = Split-Path -Parent $BiosSettingsSnapshotPath
    Ensure-Directory -Path $snapshotDirectory
    if ($result.Status -eq 'Collected') {
        Write-JsonAtomically -Path $BiosSettingsSnapshotPath -Json ($snapshot | ConvertTo-Json -Depth 14)
    }
    return [pscustomobject]$result
}

function Get-VendorBiosUpdateEvidence {
    param(
        [Parameter(Mandatory)]$Identity,
        [string]$Script05LatestPath = (Join-Path $LogDirectory '05_Weekend_HP_Drivers_Update.latest.json')
    )

    $result = [ordered]@{
        SourceAvailable         = $false
        SourcePath              = $Script05LatestPath
        SourceScriptVersion     = $null
        SourceTimestamp         = $null
        CurrentVersion          = [string](Get-ObjectPropertyValueSafe -InputObject $Identity -Name 'BIOSVersion')
        UpdateAvailable         = $null
        AvailableVersionCount   = 0
        AvailableVersions       = [object[]]@()
        UpdatePackages          = [object[]]@()
        CollectionError         = $null
    }

    try {
        if (-not (Test-Path -LiteralPath $Script05LatestPath -PathType Leaf)) { return [pscustomobject]$result }
        $source = Get-Content -LiteralPath $Script05LatestPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $result.SourceScriptVersion = [string](Get-ObjectPropertyValueSafe -InputObject $source -Name 'ScriptVersion')
        $result.SourceTimestamp = [string](Get-ObjectPropertyValueSafe -InputObject $source -Name 'Timestamp')
        $reportHost = Get-ObjectPropertyValueSafe -InputObject $source -Name 'ComputerName'
        if (-not $reportHost -or $reportHost -ine $env:COMPUTERNAME) { throw 'Missing or mismatched vendor report computer.' }
        if (-not $source.PSObject.Properties['BiosFirmwareUpdates'] -or $null -eq $source.BiosFirmwareUpdates) {
            throw 'No BIOS comparison results in Script 05.'
        }
        $result.SourceAvailable=$true
        $result.DriverComparison = Get-ObjectPropertyValueSafe -InputObject $source -Name DriverComparison
        $result.VendorPackages = New-ObjectArrayForJson -InputObject @(
            Get-ObjectPropertyValueSafe -InputObject $source -Name 'DriverResults' |
                ForEach-Object { $_ } | Where-Object { $_ -and $_.Name } |
                Select-Object Vendor,Name,Category,UpdateKind,Id,CurrentVersion,AvailableVersion,Status
        )
        $updates = @(Get-ObjectPropertyValueSafe -InputObject $source -Name 'BiosFirmwareUpdates')
        $biosUpdates = @($updates | Where-Object { [string](Get-ObjectPropertyValueSafe -InputObject $_ -Name 'UpdateKind') -eq 'BIOS' })
        $versions = @($biosUpdates | ForEach-Object { [string](Get-ObjectPropertyValueSafe -InputObject $_ -Name 'AvailableVersion') } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
        $result.UpdatePackages = New-ObjectArrayForJson -InputObject $biosUpdates
        $result.AvailableVersions = New-ObjectArrayForJson -InputObject $versions
        $result.AvailableVersionCount = $versions.Count
        $result.UpdateAvailable = ($biosUpdates.Count -gt 0)
    }
    catch {
        $result.SourceAvailable=$false; $result.UpdateAvailable=$null
        $result.CollectionError = $_.Exception.Message
    }
    return [pscustomobject]$result
}

function Get-SoftwareDeepFreezeInstallationState {
    $state=$script:FreezeState14
    $installed=if ($state -eq 'Unknown') {$null} else {$state -notin 'NotInstalled'}
    [pscustomobject]@{Installed=$installed;DetectionStatus=if ($installed) {'Installed'} elseif ($null -eq $installed) {'Unknown'} else {'NotInstalled'};CheckedUtc=[datetime]::UtcNow.ToString('o');Evidence=@($state,$script:FreezeNote)}
}

function Write-SoftwareInventoryTelemetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Inventory,
        [Parameter(Mandatory)][datetime]$EventTime,
        $Identity
    )

    $deepFreeze = Get-SoftwareDeepFreezeInstallationState
    $eventNumber = 0
    foreach ($software in @($Inventory.Events)) {
        $eventNumber++
        $softwareEvent = [ordered]@{
            '@timestamp' = $EventTime.ToUniversalTime().ToString('o')
            EventType = 'endpoint.software'
            SchemaVersion = '1.2'
            DeepFreeze = $deepFreeze
            RunId = $script:RunId
            InventoryRunId = $script:RunId
            InventoryEventNumber = $eventNumber
            InventoryEventCount = [int]$Inventory.Summary.EventCount

            ComputerName = $env:COMPUTERNAME
            Domain = if ($Identity) { $Identity.Domain } else { $env:USERDOMAIN }
            Building = if ($Identity) { $Identity.Building } else { $null }
            Lab = if ($Identity) { $Identity.Lab } else { $null }
            DeviceIdentifier = if ($Identity) { $Identity.DeviceIdentifier } else { $null }

            ScriptName = $script:ScriptName
            ScriptVersion = $script:ScriptVersion
            TextLogPath = $script:PublishedLogPath
            Inventory = [ordered]@{
                Complete = [bool]$Inventory.Summary.Complete
                PolicyVersion = [string]$Inventory.Summary.PolicyVersion
                PolicySource = [string]$Inventory.Summary.PolicySource
                PreviousInventoryRunId = [string]$Inventory.Summary.PreviousInventoryRunId
                PreviousPolicyVersion = [string]$Inventory.Summary.PreviousPolicyVersion
                ComparisonStatus = [string]$Inventory.Summary.ComparisonStatus
                ComparisonResetReason = [string]$Inventory.Summary.ComparisonResetReason
                CurrentPackageCount = [int]$Inventory.Summary.CurrentPackageCount
            }
            Software = $software
        }

        $jsonCompact = $softwareEvent | ConvertTo-Json -Depth 12 -Compress
        Write-InventoryLine -Path $script:NdjsonPath -JsonLine $jsonCompact
    }

    if (-not $Inventory.Summary.Complete) {
        Write-Log -Level WARN -Message 'Incomplete software coverage. Kept the previous comparison snapshot and suppressed removal events.'
        return
    }
    $snapshotDirectory = Split-Path -Parent $SoftwareInventorySnapshotPath
    Ensure-Directory -Path $snapshotDirectory
    $snapshotJson = $Inventory.Snapshot | ConvertTo-Json -Depth 12
    Write-JsonAtomically -Path $SoftwareInventorySnapshotPath -Json $snapshotJson
}

function Write-HealthFindingTelemetry {
    param(
        [Parameter(Mandatory)]$Finding,
        [Parameter(Mandatory)][int]$FindingNumber,
        [Parameter(Mandatory)][int]$FindingCount,
        [Parameter(Mandatory)][datetime]$EventTime,
        $Identity,
        [Parameter(Mandatory)]$Summary
    )

    $findingEvent = [ordered]@{
        '@timestamp'   = $EventTime.ToUniversalTime().ToString('o')
        EventType      = 'endpoint.health.finding'
        SchemaVersion  = '1.1'
        RunId          = $script:RunId
        Fingerprint    = [string]$Finding.Fingerprint
        FingerprintVersion = [string]$Finding.FingerprintVersion
        FingerprintAlgorithm = [string]$Finding.FingerprintAlgorithm

        ComputerName   = $env:COMPUTERNAME
        Domain         = if ($Identity) { $Identity.Domain } else { $env:USERDOMAIN }
        Building       = if ($Identity) { $Identity.Building } else { $null }
        Lab            = if ($Identity) { $Identity.Lab } else { $null }
        DeviceIdentifier = if ($Identity) { $Identity.DeviceIdentifier } else { $null }

        ScriptName     = $script:ScriptName
        ScriptVersion  = $script:ScriptVersion
        FindingNumber  = $FindingNumber
        FindingCount   = $FindingCount

        Finding = [ordered]@{
            Fingerprint  = [string]$Finding.Fingerprint
            FingerprintVersion = [string]$Finding.FingerprintVersion
            FingerprintAlgorithm = [string]$Finding.FingerprintAlgorithm
            Severity     = [string]$Finding.Severity
            Category     = [string]$Finding.Category
            Check        = [string]$Finding.Check
            Message      = [string]$Finding.Message
            ValueType    = [string]$Finding.ValueType
            ValueNumber  = $Finding.ValueNumber
            ValueBoolean = $Finding.ValueBoolean
            ValueText    = $Finding.ValueText
            ValueTexts   = New-StringArrayForJson -InputObject $Finding.ValueTexts
            ValueJson    = $Finding.ValueJson
            Details      = $Finding.Details
            DetailsJson  = $Finding.DetailsJson
        }

        HealthSummary = [ordered]@{
            Status        = [string]$Summary.Status
            WarningCount  = [int]$Summary.WarningCount
            CriticalCount = [int]$Summary.CriticalCount
        }
    }

    $jsonCompact = $findingEvent | ConvertTo-Json -Depth 12 -Compress
    Write-InventoryLine -Path $script:NdjsonPath -JsonLine $jsonCompact
}

function Initialize-RestrictedWinRM {
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    if (-not $computer.PartOfDomain) { throw 'Device is not joined to Active Directory; WinRM configuration skipped.' }
    $domainProfile = @(Get-NetConnectionProfile -ErrorAction Stop | Where-Object NetworkCategory -eq 'DomainAuthenticated')
    if ($domainProfile.Count -eq 0) { throw 'No authenticated domain network profile; WinRM configuration skipped.' }

    # Resolve the actual domain SID, including renamed AD domains. Built-in
    # Administrators includes delegated local admins; Domain Admins is explicit.
    $domainName = [string]$computer.Domain
    $domainAdmins = (New-Object Security.Principal.NTAccount($domainName, 'Domain Admins')).Translate(
        [Security.Principal.SecurityIdentifier]).Value
    if ($domainAdmins -notmatch '-512$') { throw 'Resolved Domain Admins SID did not end in RID 512.' }
    $sddl = "O:BAG:BAD:P(A;;GA;;;SY)(A;;GA;;;BA)(A;;GA;;;$domainAdmins)"

    $changes = New-Object System.Collections.Generic.List[string]
    $restartRequired = $false
    $winrmRestarted = $false

    # Refuse to expose the listener if the built-in PowerShell endpoints cannot
    # be restricted. WinRM transport alone is not an authorization boundary.
    $winrm = Get-Service -Name WinRM -ErrorAction Stop
    $winrmConfig = Get-CimInstance -ClassName Win32_Service -Filter "Name='WinRM'" -ErrorAction Stop
    $listeners = @(Get-ChildItem -Path 'WSMan:\localhost\Listener' -ErrorAction SilentlyContinue)

    if ($listeners.Count -eq 0) {
        Enable-PSRemoting -Force -ErrorAction Stop | Out-Null
        $changes.Add('Created a WinRM listener and enabled PowerShell remoting.') | Out-Null
        $restartRequired = $true
    }

    if ([string]$winrmConfig.StartMode -ne 'Auto') {
        Set-Service -Name WinRM -StartupType Automatic -ErrorAction Stop
        $changes.Add('Set the WinRM service startup type to Automatic.') | Out-Null
        $restartRequired = $true
    }

    $winrm = Get-Service -Name WinRM -ErrorAction Stop
    if ($winrm.Status -ne 'Running') {
        Start-Service -Name WinRM -ErrorAction Stop
        $changes.Add('Started the WinRM service.') | Out-Null
    }

    $basicAuth = [string](Get-Item -Path 'WSMan:\localhost\Service\Auth\Basic' -ErrorAction Stop).Value
    if ($basicAuth -notmatch '^(?i:false|0)$') {
        Set-Item -Path 'WSMan:\localhost\Service\Auth\Basic' -Value $false -ErrorAction Stop
        $changes.Add('Disabled WinRM Basic authentication.') | Out-Null
        $restartRequired = $true
    }

    $allowUnencrypted = [string](Get-Item -Path 'WSMan:\localhost\Service\AllowUnencrypted' -ErrorAction Stop).Value
    if ($allowUnencrypted -notmatch '^(?i:false|0)$') {
        Set-Item -Path 'WSMan:\localhost\Service\AllowUnencrypted' -Value $false -ErrorAction Stop
        $changes.Add('Disabled unencrypted WinRM traffic.') | Out-Null
        $restartRequired = $true
    }
    $endpoints = @(Get-PSSessionConfiguration -ErrorAction Stop | Where-Object {
        $_.Name -in @('Microsoft.PowerShell', 'Microsoft.PowerShell32', 'Microsoft.PowerShell.Workflow')
    })
    if (-not ($endpoints.Name -contains 'Microsoft.PowerShell')) { throw 'Default Microsoft.PowerShell session endpoint missing.' }
    foreach ($endpoint in $endpoints) {
        if ([string]$endpoint.SecurityDescriptorSddl -ne $sddl) {
            Set-PSSessionConfiguration -Name $endpoint.Name -SecurityDescriptorSddl $sddl `
                -Force -NoServiceRestart -WarningAction SilentlyContinue -ErrorAction Stop | Out-Null
            $changes.Add("Restricted WinRM endpoint '$($endpoint.Name)' to SYSTEM, local Administrators, and Domain Admins.") | Out-Null
            $restartRequired = $true
        }
    }
    foreach ($endpoint in $endpoints) {
        $verified = Get-PSSessionConfiguration -Name $endpoint.Name -ErrorAction Stop
        $verifiedSddl = [string]$verified.SecurityDescriptorSddl
        if ($verifiedSddl -notmatch [regex]::Escape($domainAdmins) -or
            $verifiedSddl -notmatch '\(A;;GA;;;BA\)' -or
            $verifiedSddl -notmatch '\(A;;GA;;;SY\)') {
            throw "WinRM endpoint '$($endpoint.Name)' did not retain the restricted security descriptor."
        }
    }

    # The built-in client WinRM HTTP rule is limited to the authenticated
    # domain profile. Explicitly disable the public-profile rule if present.
    $httpRule = Get-NetFirewallRule -Name 'WINRM-HTTP-In-TCP' -ErrorAction Stop
    if ([string]$httpRule.Enabled -ne 'True' -or [string]$httpRule.Profile -ne 'Domain') {
        Set-NetFirewallRule -Name $httpRule.Name -Enabled True -Profile Domain -ErrorAction Stop
        $changes.Add('Enabled the WinRM HTTP firewall rule for the Domain profile only.') | Out-Null
        $restartRequired = $true
    }

    $publicRule = Get-NetFirewallRule -Name 'WINRM-HTTP-In-TCP-PUBLIC' -ErrorAction SilentlyContinue
    if ($publicRule -and [string]$publicRule.Enabled -ne 'False') {
        Set-NetFirewallRule -Name $publicRule.Name -Enabled False -ErrorAction Stop
        $changes.Add('Disabled the WinRM public-profile firewall rule.') | Out-Null
        $restartRequired = $true
    }

    if ($restartRequired) {
        Write-CollectorProgress -Level 'INFO' -Message 'WinRM configuration changed; restarting the WinRM service once to activate all endpoint changes.'
        Restart-Service -Name WinRM -Force -ErrorAction Stop
        (Get-Service -Name WinRM -ErrorAction Stop).WaitForStatus(
            [System.ServiceProcess.ServiceControllerStatus]::Running,
            [TimeSpan]::FromSeconds(30))
        $winrmRestarted = $true
        $changes.Add('Restarted the WinRM service after applying configuration changes.') | Out-Null
        Write-Log -Level 'INFO' -Message ('WinRM configuration updated: {0}' -f ($changes -join ' '))
    } else {
        Write-Log -Level 'INFO' -Message 'WinRM is already configured correctly; no configuration changes or service restart were required.'
    }

    $effective = Get-NetFirewallRule -Name $httpRule.Name -ErrorAction Stop
    if ([string]$effective.Enabled -ne 'True' -or [string]$effective.Profile -ne 'Domain') {
        throw 'WinRM Domain firewall rule did not verify after configuration.'
    }

    $verifiedBasicAuth = [string](Get-Item -Path 'WSMan:\localhost\Service\Auth\Basic' -ErrorAction Stop).Value
    $verifiedAllowUnencrypted = [string](Get-Item -Path 'WSMan:\localhost\Service\AllowUnencrypted' -ErrorAction Stop).Value
    if ($verifiedBasicAuth -notmatch '^(?i:false|0)$' -or $verifiedAllowUnencrypted -notmatch '^(?i:false|0)$') {
        throw 'WinRM authentication or encryption settings did not verify after configuration.'
    }

    $verifiedService = Get-Service -Name WinRM -ErrorAction Stop
    $verifiedServiceConfig = Get-CimInstance -ClassName Win32_Service -Filter "Name='WinRM'" -ErrorAction Stop
    if ($verifiedService.Status -ne 'Running' -or [string]$verifiedServiceConfig.StartMode -ne 'Auto') {
        throw 'WinRM service state or startup mode did not verify after configuration.'
    }
    return [pscustomobject]@{
        Status = if ($restartRequired) { 'Updated' } else { 'AlreadyConfigured' }
        ConfigurationChanged = [bool]$restartRequired
        WinRMRestarted = [bool]$winrmRestarted
        Changes = New-StringArrayForJson -InputObject $changes
        Domain = $domainName
        ServiceStatus = [string]$verifiedService.Status
        ServiceStartMode = [string]$verifiedServiceConfig.StartMode
        FirewallProfile = 'Domain'
        AllowedPrincipals = 'SYSTEM; BUILTIN\\Administrators; Domain Admins'
        EndpointCount = $endpoints.Count
    }
}

function Save-LocalAutopilotHardwareHash {
    $detail = Get-CimInstance -Namespace 'root/cimv2/mdm/dmmap' -ClassName MDM_DevDetail_Ext01 `
        -Filter "InstanceID='Ext' AND ParentID='./DevDetail'" -ErrorAction Stop |
        Select-Object -First 1
    $hash = [string]$detail.DeviceHardwareData
    if ([string]::IsNullOrWhiteSpace($hash) -or $hash.Length -lt 100 -or
        $hash -notmatch '^[A-Za-z0-9+/=]+$') { throw 'Autopilot hardware hash is missing or malformed.' }
    $null = [Convert]::FromBase64String($hash)
    $serial = [string](Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber
    if ([string]::IsNullOrWhiteSpace($serial)) { throw 'BIOS serial number is missing.' }

    Ensure-Directory -Path $AutopilotHashDirectory
    # Remove all existing allow entries, including explicit entries left by a
    # prior deployment. Only SYSTEM and built-in Administrators retain access.
    $acl = Get-Acl -LiteralPath $AutopilotHashDirectory -ErrorAction Stop
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($rule in @($acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier]))) {
        $acl.RemoveAccessRuleSpecific($rule)
    }
    foreach ($sid in @('S-1-5-18', 'S-1-5-32-544')) {
        $identity = New-Object Security.Principal.SecurityIdentifier($sid)
        $rule = [Security.AccessControl.FileSystemAccessRule]::new(
            $identity,
            [Security.AccessControl.FileSystemRights]::FullControl,
            ([Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [Security.AccessControl.InheritanceFlags]::ObjectInherit),
            [Security.AccessControl.PropagationFlags]::None,
            [Security.AccessControl.AccessControlType]::Allow)
        $acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $AutopilotHashDirectory -AclObject $acl -ErrorAction Stop
    $path = Join-Path $AutopilotHashDirectory ("{0}-Autopilot.csv" -f $env:COMPUTERNAME)
    $temporary = Join-Path $AutopilotHashDirectory ("{0}.tmp" -f ([guid]::NewGuid().ToString('N')))
    try {
        [pscustomobject][ordered]@{
            'Device Serial Number' = $serial
            'Windows Product ID' = ''
            'Hardware Hash' = $hash
            'Group Tag' = ''
            'Assigned User' = ''
        } | Export-Csv -LiteralPath $temporary -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            Remove-Item -LiteralPath $path -Force -ErrorAction Stop
        }
        Move-Item -LiteralPath $temporary -Destination $path -Force -ErrorAction Stop
    }
    finally { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    $csv = @(Import-Csv -LiteralPath $path -ErrorAction Stop)
    if ($csv.Count -ne 1 -or $csv[0].'Device Serial Number' -ne $serial -or
        $csv[0].'Hardware Hash' -ne $hash) { throw 'Autopilot CSV verification failed.' }
    return [pscustomobject]@{ Status = 'Saved'; Path = $path; SerialNumber = $serial; HashLength = $hash.Length }
}

function Convert-HPWarrantyDate {
    [CmdletBinding()]
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return [datetime]$Value }

    $text = ([string]$Value).Trim()
    if ([string]::IsNullOrWhiteSpace($text)) { return $null }

    if ($text -match '^\d{14}\.\d{6}[+-]\d{3}$') {
        try { return [Management.ManagementDateTimeConverter]::ToDateTime($text) } catch { }
    }

    $parsed = [datetime]::MinValue
    if ([datetime]::TryParse($text, [ref]$parsed)) { return $parsed }
    return $null
}

function Get-HPWarrantyHealth {
    [CmdletBinding()]
    param([AllowNull()]$Identity)

    $manufacturer = if ($Identity) { [string]$Identity.Manufacturer } else {
        [string](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).Manufacturer
    }

    $result = [ordered]@{
        Applicable                 = $false
        Provider                   = $null
        Manufacturer               = $manufacturer
        LookupStatus               = 'NotApplicable'
        LookupAttempted            = $false
        LookupDelaySeconds         = 0
        LookupError                = $null
        SnapshotPath               = $HPWarrantySnapshotPath
        SnapshotLoaded             = $false
        SnapshotSavedUtc           = $null
        ClientModuleVersion        = $null
        DataSource                 = $null
        CacheFresh                 = $false
        CacheAgeDays               = $null
        LastCheckedUtc             = $null
        SerialNumber               = $null
        ProductNumber              = $null
        Status                     = $null
        State                      = $null
        StatusCode                 = $null
        StatusDetail               = $null
        Caption                    = $null
        WarrantyType               = $null
        WarrantyTypeDescription    = $null
        WarrantyStartDate          = $null
        WarrantyEndDate            = $null
        WarrantyDaysRemaining      = $null
        HardwareCarePackEndDate    = $null
        SoftwareCarePackEndDate    = $null
        ServiceType                = $null
        OnSite                     = $null
        Countries                  = $null
        ServiceLevelJson           = $null
        DeliverablesJson           = $null
        ActiveEntitlementCount     = 0
        ExpiredEntitlementCount    = 0
        OtherEntitlementCount      = 0
        Entitlements               = [object[]]@()
    }

    if ($manufacturer -notmatch '(?i)^(HP|Hewlett-Packard)') {
        return [pscustomobject]$result
    }

    $result.Applicable = $true
    $result.Provider = 'HP CMSL'
    $namespace = 'root/HP/InstrumentedServices/v1'
    $warranty = $null
    $snapshotLoaded = $false

    if ((-not $ForceHPWarrantyRefresh) -and
        (Test-Path -LiteralPath $HPWarrantySnapshotPath -PathType Leaf)) {
        try {
            $savedWarranty = Get-Content -LiteralPath $HPWarrantySnapshotPath -Raw -Encoding UTF8 -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
            $savedSerial = [string](Get-ObjectPropertyValueSafe -InputObject $savedWarranty -Name 'SerialNumber')
            $currentSerial = if ($Identity) { [string]$Identity.SerialNumber } else { $null }

            if ([string]::IsNullOrWhiteSpace($savedSerial)) {
                throw 'The saved warranty snapshot does not contain a serial number.'
            }
            if ([string]::IsNullOrWhiteSpace($currentSerial) -or
                $savedSerial.Trim() -ne $currentSerial.Trim()) {
                throw ("The saved warranty serial number '{0}' does not match this computer '{1}'." -f
                    $savedSerial, $currentSerial)
            }

            $warranty = $savedWarranty
            $snapshotLoaded = $true
            $result.SnapshotLoaded = $true
            $result.SnapshotSavedUtc = Get-ObjectPropertyValueSafe -InputObject $savedWarranty -Name 'SnapshotSavedUtc'
            $result.LookupStatus = 'LocalSnapshot'
            $result.DataSource = 'Persistent local warranty snapshot'
            $result.CacheFresh = $true
            $result.LastCheckedUtc = Get-ObjectPropertyValueSafe -InputObject $savedWarranty -Name 'LastCheckedUtc'
            Write-Log -Level 'INFO' -Message ("Loaded saved HP warranty snapshot and skipped HP warranty lookup: {0}" -f
                $HPWarrantySnapshotPath)
        }
        catch {
            Write-Log -Level 'WARN' -Message ("Saved HP warranty snapshot could not be used; a new lookup will be attempted. Path={0}; Error={1}" -f
                $HPWarrantySnapshotPath, $_.Exception.Message)
            $warranty = $null
            $snapshotLoaded = $false
        }
    }

    if ($snapshotLoaded) {
        $result.ClientModuleVersion = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'ClientModuleVersion')
    }
    else {
        $availableModule = Get-Module -ListAvailable -Name HPCMSL -ErrorAction SilentlyContinue |
            Sort-Object Version -Descending |
            Select-Object -First 1
        if ($availableModule) { $result.ClientModuleVersion = [string]$availableModule.Version }
    }

    $warrantyRows = @()
    if (-not $snapshotLoaded) {
        try {
            $warrantyRows = @(Get-CimInstance -Namespace $namespace -ClassName HP_Warranty -ErrorAction Stop)
        } catch {
            Write-Log -Level 'INFO' -Message ('No readable HP warranty cache was found: {0}' -f $_.Exception.Message)
        }
        $warranty = $warrantyRows | Select-Object -First 1
    }

    $lastCheck = if ($warranty) {
        Convert-HPWarrantyDate -Value (Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'LastCMSLCheck')
    } else { $null }

    if ($lastCheck) {
        $result.CacheAgeDays = [math]::Round([math]::Max(0, ((Get-Date) - $lastCheck).TotalDays), 2)
        $result.LastCheckedUtc = $lastCheck.ToUniversalTime().ToString('o')
    }

    $cacheFresh = $snapshotLoaded -or ((-not $ForceHPWarrantyRefresh) -and
        $null -ne $warranty -and $null -ne $lastCheck -and
        $result.CacheAgeDays -le $HPWarrantyCacheMaxAgeDays)
    $result.CacheFresh = [bool]$cacheFresh

    if ($snapshotLoaded) {
        # The durable snapshot is the authoritative warranty source after the first
        # successful lookup. Dates are recalculated below without contacting HP.
    }
    elseif ($cacheFresh) {
        $result.LookupStatus = 'CacheFresh'
        $result.DataSource = 'HP WMI cache'
    }
    else {
        $warrantyCommand = Get-Command -Name Get-HPWarrantyInfo -ErrorAction SilentlyContinue
        if (-not $warrantyCommand) {
            try {
                Import-Module -Name HPCMSL -Force -ErrorAction Stop
                $warrantyCommand = Get-Command -Name Get-HPWarrantyInfo -ErrorAction Stop
                $loadedModule = Get-Module -Name HPCMSL | Sort-Object Version -Descending | Select-Object -First 1
                if ($loadedModule) { $result.ClientModuleVersion = [string]$loadedModule.Version }
            }
            catch {
                $result.LookupError = $_.Exception.Message
            }
        }

        if ($warrantyCommand) {
            $result.LookupAttempted = $true

            $isSundayFleetWindow = ((Get-Date).DayOfWeek -eq [DayOfWeek]::Sunday)
            if ($HPWarrantyLookupStaggerMaxSeconds -gt 0 -and $isSundayFleetWindow) {
                $sha256 = [Security.Cryptography.SHA256]::Create()
                try {
                    $nameBytes = [Text.Encoding]::UTF8.GetBytes([string]$env:COMPUTERNAME)
                    $nameHash = $sha256.ComputeHash($nameBytes)
                    $delaySeconds = [int]([BitConverter]::ToUInt32($nameHash, 0) %
                        ([uint32]$HPWarrantyLookupStaggerMaxSeconds + 1))
                }
                finally { $sha256.Dispose() }

                $result.LookupDelaySeconds = $delaySeconds
                if ($delaySeconds -gt 0) {
                    Write-Log -Level 'INFO' -Message ("HP warranty cache is missing or stale; staggering lookup by {0} second(s)." -f $delaySeconds)
                    $delayRemaining = $delaySeconds
                    while ($delayRemaining -gt 0) {
                        Write-CollectorProgress -Level 'INFO' -Message ("HP warranty lookup is intentionally staggered to protect HP's service. RemainingDelaySeconds={0}" -f $delayRemaining)
                        $sleepSeconds = [math]::Min(60, $delayRemaining)
                        Start-Sleep -Seconds $sleepSeconds
                        $delayRemaining -= $sleepSeconds
                    }
                }
            }
            elseif ($HPWarrantyLookupStaggerMaxSeconds -gt 0) {
                $result.LookupDelaySeconds = 0
                Write-Log -Level 'INFO' -Message 'HP warranty lookup stagger skipped because today is not Sunday; treating this as an individual manual run.'
                Write-CollectorProgress -Level 'INFO' -Message 'HP warranty lookup will start immediately because the current day is not Sunday.'
            }

            try {
                Get-HPWarrantyInfo -ErrorAction Stop | Out-Null
                $warrantyRows = @(Get-CimInstance -Namespace $namespace -ClassName HP_Warranty -ErrorAction Stop)
                $warranty = $warrantyRows | Select-Object -First 1
                if (-not $warranty) { throw 'HPCMSL completed without creating an HP_Warranty record.' }

                $lastCheck = Convert-HPWarrantyDate -Value (
                    Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'LastCMSLCheck')
                if ($lastCheck) {
                    $result.CacheAgeDays = [math]::Round([math]::Max(0, ((Get-Date) - $lastCheck).TotalDays), 2)
                    $result.LastCheckedUtc = $lastCheck.ToUniversalTime().ToString('o')
                }
                $result.CacheFresh = $true
                $result.LookupStatus = 'Refreshed'
                $result.DataSource = 'HP CMSL refresh'
                $result.LookupError = $null
            }
            catch {
                $result.LookupError = $_.Exception.Message
                if ($warranty) {
                    $result.LookupStatus = 'RefreshFailedUsingStaleCache'
                    $result.DataSource = 'Stale HP WMI cache'
                }
                else {
                    $result.LookupStatus = 'RefreshFailed'
                }
                Write-Log -Level 'WARN' -Message ('HP warranty refresh failed without stopping endpoint inventory: {0}' -f $result.LookupError)
            }
        }
        elseif ($warranty) {
            $result.LookupStatus = 'ModuleUnavailableUsingStaleCache'
            $result.DataSource = 'Stale HP WMI cache'
            Write-Log -Level 'WARN' -Message ('HPCMSL is unavailable; using stale HP warranty data. {0}' -f $result.LookupError)
        }
        else {
            $result.LookupStatus = 'ModuleUnavailable'
            Write-Log -Level 'WARN' -Message ('HP warranty data was not collected because HPCMSL is unavailable. {0}' -f $result.LookupError)
        }
    }

    if (-not $warranty) {
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'HPWarrantyLookup' `
            -Message ('HP warranty information is unavailable. LookupStatus={0}.' -f $result.LookupStatus) `
            -Value $result.LookupStatus
        return [pscustomobject]$result
    }

    $warrantyStart = Convert-HPWarrantyDate -Value (
        Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'WarrantyStartDate')
    $warrantyEnd = Convert-HPWarrantyDate -Value (
        Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'WarrantyEndDate')
    $hardwareCarePackEnd = Convert-HPWarrantyDate -Value (
        Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'HardwareCarePackEndDate')
    $softwareCarePackEnd = Convert-HPWarrantyDate -Value (
        Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'SoftwareCarePackEndDate')

    $result.SerialNumber = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'SerialNumber')
    $result.ProductNumber = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'ProductNumber')
    $result.Status = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'Status')
    $result.State = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'State')
    $result.StatusCode = Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'StatusCode'
    $result.StatusDetail = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'StatusDetail')
    $result.Caption = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'Caption')
    $result.WarrantyType = Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'WarrantyType'
    $result.WarrantyTypeDescription = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'WarrantyTypeDescription')
    $result.WarrantyStartDate = if ($warrantyStart) { $warrantyStart.ToString('yyyy-MM-dd') } else { $null }
    $result.WarrantyEndDate = if ($warrantyEnd) { $warrantyEnd.ToString('yyyy-MM-dd') } else { $null }
    $result.WarrantyDaysRemaining = if ($warrantyEnd) {
        [int][math]::Floor(($warrantyEnd.Date - (Get-Date).Date).TotalDays)
    } else { $null }
    $result.HardwareCarePackEndDate = if ($hardwareCarePackEnd) { $hardwareCarePackEnd.ToString('yyyy-MM-dd') } else { $null }
    $result.SoftwareCarePackEndDate = if ($softwareCarePackEnd) { $softwareCarePackEnd.ToString('yyyy-MM-dd') } else { $null }
    $result.ServiceType = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'ServiceType')
    $onSiteValue = Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'OnSite'
    $result.OnSite = if ($null -eq $onSiteValue) { $null } else {
        ([string]$onSiteValue -match '^(?i:true|1)$')
    }
    $result.Countries = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'Countries')
    if ($snapshotLoaded) {
        $result.ServiceLevelJson = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'ServiceLevelJson')
        $result.DeliverablesJson = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'DeliverablesJson')
    }
    else {
        $result.ServiceLevelJson = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'ServiceLevel')
        $result.DeliverablesJson = [string](Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'Deliverables')
    }

    if ($snapshotLoaded) {
        $entitlements = @(
            Get-ObjectPropertyValueSafe -InputObject $warranty -Name 'Entitlements' |
                Where-Object { $null -ne $_ }
        )
    }
    else {
        $entitlementRows = @()
        try {
            $entitlementRows = @(Get-CimInstance -Namespace $namespace -ClassName HP_Entitlements -ErrorAction Stop)
        }
        catch {
            Write-Log -Level 'WARN' -Message ('HP warranty summary was collected, but entitlement details could not be read: {0}' -f $_.Exception.Message)
        }

        $entitlements = @(
            foreach ($entitlement in $entitlementRows) {
                $entitlementStart = Convert-HPWarrantyDate -Value (
                    Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'WarrantyStartDate')
                $entitlementEnd = Convert-HPWarrantyDate -Value (
                    Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'WarrantyEndDate')

                [pscustomobject][ordered]@{
                    Status                  = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'Status')
                    StatusCode              = Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'StatusCode'
                    Caption                 = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'Caption')
                    ServiceType             = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'ServiceType')
                    WarrantyType            = Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'WarrantyType'
                    WarrantyTypeDescription = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'WarrantyTypeDescription')
                    WarrantyStartDate       = if ($entitlementStart) { $entitlementStart.ToString('yyyy-MM-dd') } else { $null }
                    WarrantyEndDate         = if ($entitlementEnd) { $entitlementEnd.ToString('yyyy-MM-dd') } else { $null }
                    ServiceLevelJson        = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'ServiceLevel')
                    DeliverablesJson        = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'Deliverables')
                }
            }
        )
    }

    $result.Entitlements = New-ObjectArrayForJson -InputObject $entitlements
    $result.ActiveEntitlementCount = @($entitlements | Where-Object Status -eq 'Active').Count
    $result.ExpiredEntitlementCount = @($entitlements | Where-Object Status -eq 'Expired').Count
    $result.OtherEntitlementCount = $entitlements.Count -
        $result.ActiveEntitlementCount - $result.ExpiredEntitlementCount

    if ((-not $snapshotLoaded) -and $result.LookupStatus -in @('CacheFresh','Refreshed')) {
        try {
            $snapshotDirectory = Split-Path -Parent $HPWarrantySnapshotPath
            Ensure-Directory -Path $snapshotDirectory
            $result.SnapshotSavedUtc = (Get-Date).ToUniversalTime().ToString('o')
            Write-JsonAtomically -Path $HPWarrantySnapshotPath -Json (ConvertTo-Json -InputObject $result -Depth 12)
            Write-Log -Level 'INFO' -Message ("Saved persistent HP warranty snapshot; future runs will skip the HP lookup. Path={0}" -f
                $HPWarrantySnapshotPath)
        }
        catch {
            Write-Log -Level 'WARN' -Message ("HP warranty data was collected but the persistent snapshot could not be saved: {0}" -f
                $_.Exception.Message)
        }
    }
    elseif (-not $snapshotLoaded) {
        Write-Log -Level 'INFO' -Message ("Persistent HP warranty snapshot was not written because the lookup was not successful. LookupStatus={0}" -f
            $result.LookupStatus)
    }

    $findingDetails = [pscustomobject][ordered]@{
        Provider              = $result.Provider
        LookupStatus          = $result.LookupStatus
        Status                = $result.Status
        StatusDetail          = $result.StatusDetail
        WarrantyEndDate       = $result.WarrantyEndDate
        WarrantyDaysRemaining = $result.WarrantyDaysRemaining
        ServiceType           = $result.ServiceType
    }

    if ($result.Status -eq 'Active' -and
        ($null -eq $result.WarrantyDaysRemaining -or
         $result.WarrantyDaysRemaining -gt $HPWarrantyExpirationWarningDays)) {
        Add-Finding -Severity 'Healthy' -Category 'Lifecycle' -Check 'HPWarrantyStatus' `
            -Message ('HP warranty is active through {0}.' -f $result.WarrantyEndDate) `
            -Value $result.Status -Details $findingDetails
    }
    elseif ($result.Status -eq 'Active' -and $result.WarrantyDaysRemaining -ge 0) {
        Add-Finding -Severity 'Warning' -Category 'Lifecycle' -Check 'HPWarrantyExpiring' `
            -Message ('HP warranty expires in {0} day(s) on {1}.' -f $result.WarrantyDaysRemaining, $result.WarrantyEndDate) `
            -Value $result.WarrantyDaysRemaining -Details $findingDetails
    }
    elseif ($result.Status -eq 'Expired' -or
            ($null -ne $result.WarrantyDaysRemaining -and $result.WarrantyDaysRemaining -lt 0)) {
        Add-Finding -Severity 'Warning' -Category 'Lifecycle' -Check 'HPWarrantyExpired' `
            -Message ('HP warranty expired on {0}.' -f $result.WarrantyEndDate) `
            -Value $result.WarrantyDaysRemaining -Details $findingDetails
    }
    else {
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'HPWarrantyStatus' `
            -Message ('HP warranty status is {0}. {1}' -f $result.Status, $result.StatusDetail) `
            -Value $result.Status -Details $findingDetails
    }

    return [pscustomobject]$result
}

function Add-DellWarrantyFinding {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Warranty)

    $findingDetails = [pscustomobject][ordered]@{
        Provider              = $Warranty.Provider
        LookupStatus          = $Warranty.LookupStatus
        Status                = $Warranty.Status
        StatusDetail          = $Warranty.StatusDetail
        WarrantyEndDate       = $Warranty.WarrantyEndDate
        WarrantyDaysRemaining = $Warranty.WarrantyDaysRemaining
        ServiceType           = $Warranty.ServiceType
    }
    if ($Warranty.Status -eq 'Active' -and
        ($null -eq $Warranty.WarrantyDaysRemaining -or
         $Warranty.WarrantyDaysRemaining -gt $HPWarrantyExpirationWarningDays)) {
        Add-Finding -Severity 'Healthy' -Category 'Lifecycle' -Check 'DellWarrantyStatus' `
            -Message ('Dell warranty is active through {0}.' -f $Warranty.WarrantyEndDate) `
            -Value $Warranty.Status -Details $findingDetails
    }
    elseif ($Warranty.Status -eq 'Active' -and $Warranty.WarrantyDaysRemaining -ge 0) {
        Add-Finding -Severity 'Warning' -Category 'Lifecycle' -Check 'DellWarrantyExpiring' `
            -Message ('Dell warranty expires in {0} day(s) on {1}.' -f $Warranty.WarrantyDaysRemaining, $Warranty.WarrantyEndDate) `
            -Value $Warranty.WarrantyDaysRemaining -Details $findingDetails
    }
    elseif ($Warranty.Status -eq 'Expired' -or
            ($null -ne $Warranty.WarrantyDaysRemaining -and $Warranty.WarrantyDaysRemaining -lt 0)) {
        Add-Finding -Severity 'Warning' -Category 'Lifecycle' -Check 'DellWarrantyExpired' `
            -Message ('Dell warranty expired on {0}.' -f $Warranty.WarrantyEndDate) `
            -Value $Warranty.WarrantyDaysRemaining -Details $findingDetails
    }
    else {
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'DellWarrantyStatus' `
            -Message ('Dell warranty status is {0}. {1}' -f $Warranty.Status, $Warranty.StatusDetail) `
            -Value $Warranty.Status -Details $findingDetails
    }
}

function Get-DellWarrantyHealth {
    [CmdletBinding()]
    param([AllowNull()]$Identity)

    $manufacturer = if ($Identity) { [string]$Identity.Manufacturer } else {
        [string](Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop).Manufacturer
    }
    $serialNumber = if ($Identity) { [string]$Identity.SerialNumber } else {
        [string](Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber
    }

    $result = [ordered]@{
        Applicable              = $false
        Provider                = $null
        Manufacturer            = $manufacturer
        LookupStatus            = 'NotApplicable'
        LookupAttempted         = $false
        LookupError             = $null
        SnapshotPath            = $DellWarrantySnapshotPath
        SnapshotLoaded          = $false
        SnapshotSavedUtc        = $null
        DataSource              = $null
        CacheFresh              = $false
        CacheAgeDays            = $null
        LastCheckedUtc          = $null
        SerialNumber            = $serialNumber
        ProductNumber           = $null
        ProductLineDescription  = $null
        ShipDate                = $null
        Status                  = $null
        State                   = $null
        StatusCode              = $null
        StatusDetail            = $null
        Caption                 = $null
        WarrantyType            = $null
        WarrantyTypeDescription = $null
        WarrantyStartDate       = $null
        WarrantyEndDate         = $null
        WarrantyDaysRemaining   = $null
        HardwareCarePackEndDate = $null
        SoftwareCarePackEndDate = $null
        ServiceType             = $null
        OnSite                  = $null
        Countries               = $null
        ServiceLevelJson        = $null
        DeliverablesJson        = $null
        ActiveEntitlementCount  = 0
        ExpiredEntitlementCount = 0
        OtherEntitlementCount   = 0
        Entitlements            = [object[]]@()
    }

    if ($manufacturer -notmatch '(?i)^Dell') {
        return [pscustomobject]$result
    }

    $result.Applicable = $true
    $result.Provider = 'Dell TechDirect'

    if ([string]::IsNullOrWhiteSpace($serialNumber)) {
        $result.LookupStatus = 'SerialNumberUnavailable'
        $result.LookupError = 'The Dell service tag could not be determined.'
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'DellWarrantyLookup' `
            -Message $result.LookupError -Value $result.LookupStatus
        return [pscustomobject]$result
    }
    $serialNumber = $serialNumber.Trim()
    $result.SerialNumber = $serialNumber

    if ((-not $ForceDellWarrantyRefresh) -and
        (Test-Path -LiteralPath $DellWarrantySnapshotPath -PathType Leaf)) {
        try {
            $savedWarranty = Get-Content -LiteralPath $DellWarrantySnapshotPath -Raw -Encoding UTF8 -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
            $savedSerial = [string](Get-ObjectPropertyValueSafe -InputObject $savedWarranty -Name 'SerialNumber')
            if ([string]::IsNullOrWhiteSpace($savedSerial)) {
                throw 'The saved Dell warranty snapshot does not contain a service tag.'
            }
            if ($savedSerial.Trim() -ne $serialNumber) {
                throw ("The saved Dell service tag '{0}' does not match this computer '{1}'." -f
                    $savedSerial, $serialNumber)
            }

            foreach ($property in @($result.Keys)) {
                $savedValue = Get-ObjectPropertyValueSafe -InputObject $savedWarranty -Name $property
                if ($null -ne $savedValue) { $result[$property] = $savedValue }
            }
            $result.Applicable = $true
            $result.Provider = 'Dell TechDirect'
            $result.LookupStatus = 'LocalSnapshot'
            $result.SnapshotLoaded = $true
            $result.CacheFresh = $true
            $result.DataSource = 'Persistent local warranty snapshot'
            $savedEndDate = Convert-HPWarrantyDate -Value $result.WarrantyEndDate
            if ($savedEndDate) {
                $result.WarrantyDaysRemaining = [int][math]::Floor(
                    ($savedEndDate.Date - (Get-Date).Date).TotalDays)
            }
            $savedCheckDate = Convert-HPWarrantyDate -Value $result.LastCheckedUtc
            if ($savedCheckDate) {
                $result.CacheAgeDays = [math]::Round(
                    [math]::Max(0, ((Get-Date) - $savedCheckDate).TotalDays), 2)
            }
            Write-Log -Level 'INFO' -Message ("Loaded saved Dell warranty snapshot and skipped Dell TechDirect lookup: {0}" -f
                $DellWarrantySnapshotPath)
            $cachedResult = [pscustomobject]$result
            Add-DellWarrantyFinding -Warranty $cachedResult
            return $cachedResult
        }
        catch {
            Write-Log -Level 'WARN' -Message ("Saved Dell warranty snapshot could not be used; a new lookup will be attempted. Path={0}; Error={1}" -f
                $DellWarrantySnapshotPath, $_.Exception.Message)
        }
    }

    if ([string]::IsNullOrWhiteSpace($DellTechDirectClientId) -or
        [string]::IsNullOrWhiteSpace($DellTechDirectClientSecret)) {
        $result.LookupStatus = 'CredentialsRequired'
        $result.LookupError = 'Dell TechDirect API credentials are not configured as machine environment variables.'
        Write-Log -Level 'INFO' -Message ('Dell warranty lookup was skipped. Configure machine environment variables DELL_TECHDIRECT_CLIENT_ID and DELL_TECHDIRECT_CLIENT_SECRET, or supply the corresponding script parameters.')
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'DellWarrantyLookup' `
            -Message ('Dell warranty information is unavailable. LookupStatus={0}.' -f $result.LookupStatus) `
            -Value $result.LookupStatus
        return [pscustomobject]$result
    }

    $result.LookupAttempted = $true
    try {
        $tokenResponse = Invoke-RestMethod -Method Post -Uri $DellTechDirectTokenUri `
            -ContentType 'application/x-www-form-urlencoded' -Body @{
                client_id     = $DellTechDirectClientId
                client_secret = $DellTechDirectClientSecret
                grant_type    = 'client_credentials'
            } -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop

        $accessToken = [string](Get-ObjectPropertyValueSafe -InputObject $tokenResponse -Name 'access_token')
        if ([string]::IsNullOrWhiteSpace($accessToken)) {
            throw 'Dell TechDirect authentication succeeded without returning an access token.'
        }

        $requestUri = '{0}?servicetags={1}' -f $DellTechDirectEntitlementsUri,
            [uri]::EscapeDataString($serialNumber)
        $response = Invoke-RestMethod -Method Get -Uri $requestUri -Headers @{
            Authorization = 'Bearer {0}' -f $accessToken
            Accept        = 'application/json'
        } -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop

        $assets = @($response)
        $nestedAssets = Get-ObjectPropertyValueSafe -InputObject $response -Name 'assetEntitlementData'
        if ($null -ne $nestedAssets) { $assets = @($nestedAssets) }
        $asset = @($assets | Where-Object {
            ([string](Get-ObjectPropertyValueSafe -InputObject $_ -Name 'serviceTag')).Trim() -eq $serialNumber
        })
        if ($asset.Count -ne 1) { throw 'Dell TechDirect returned no unique match for this service tag.' }
        $asset=$asset[0]

        $entitlementSource = Get-ObjectPropertyValueSafe -InputObject $asset -Name 'entitlements'
        $entitlementRows = @($entitlementSource | Where-Object { $null -ne $_ })
        $normalizedEntitlements = @(
            foreach ($entitlement in $entitlementRows) {
                $startDate = Convert-HPWarrantyDate -Value (
                    Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'startDate')
                $endDate = Convert-HPWarrantyDate -Value (
                    Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'endDate')
                $serviceLevel = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'serviceLevelDescription')
                $entitlementType = [string](Get-ObjectPropertyValueSafe -InputObject $entitlement -Name 'entitlementType')
                $entitlementStatus = if ($endDate -and $endDate.Date -ge (Get-Date).Date) { 'Active' } else { 'Expired' }

                [pscustomobject][ordered]@{
                    Status                  = $entitlementStatus
                    StatusCode              = $null
                    Caption                 = $serviceLevel
                    ServiceType             = $serviceLevel
                    WarrantyType            = $entitlementType
                    WarrantyTypeDescription = $entitlementType
                    WarrantyStartDate       = if ($startDate) { $startDate.ToString('yyyy-MM-dd') } else { $null }
                    WarrantyEndDate         = if ($endDate) { $endDate.ToString('yyyy-MM-dd') } else { $null }
                    ServiceLevelJson        = $null
                    DeliverablesJson        = $null
                }
            }
        )

        $validStartDates = @($normalizedEntitlements | ForEach-Object {
            Convert-HPWarrantyDate -Value $_.WarrantyStartDate
        } | Where-Object { $null -ne $_ })
        $validEndDates = @($normalizedEntitlements | ForEach-Object {
            Convert-HPWarrantyDate -Value $_.WarrantyEndDate
        } | Where-Object { $null -ne $_ })
        $warrantyStart = $validStartDates | Sort-Object | Select-Object -First 1
        $warrantyEnd = $validEndDates | Sort-Object -Descending | Select-Object -First 1
        $serviceTypes = @($normalizedEntitlements | ForEach-Object { $_.ServiceType } |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Sort-Object -Unique)
        $activeCount = @($normalizedEntitlements | Where-Object Status -eq 'Active').Count
        $expiredCount = @($normalizedEntitlements | Where-Object Status -eq 'Expired').Count

        $result.ProductNumber = [string](Get-ObjectPropertyValueSafe -InputObject $asset -Name 'localChannel')
        $result.ProductLineDescription = [string](Get-ObjectPropertyValueSafe -InputObject $asset -Name 'productLineDescription')
        $shipDate = Convert-HPWarrantyDate -Value (Get-ObjectPropertyValueSafe -InputObject $asset -Name 'shipDate')
        $result.ShipDate = if ($shipDate) { $shipDate.ToString('yyyy-MM-dd') } else { $null }
        $result.Status = if ($activeCount -gt 0) { 'Active' } elseif ($normalizedEntitlements.Count -gt 0) { 'Expired' } else { 'Unknown' }
        $result.State = if ($result.Status -eq 'Active') { 'IW' } elseif ($result.Status -eq 'Expired') { 'OW' } else { $null }
        $result.StatusDetail = if ($result.Status -eq 'Active') { 'Active Dell entitlement' } elseif ($result.Status -eq 'Expired') { 'Dell entitlement expired' } else { 'No dated Dell entitlement returned' }
        $result.Caption = $result.ProductLineDescription
        $result.WarrantyTypeDescription = ($normalizedEntitlements | ForEach-Object { $_.WarrantyTypeDescription } |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | Sort-Object -Unique) -join '; '
        $result.WarrantyStartDate = if ($warrantyStart) { $warrantyStart.ToString('yyyy-MM-dd') } else { $null }
        $result.WarrantyEndDate = if ($warrantyEnd) { $warrantyEnd.ToString('yyyy-MM-dd') } else { $null }
        $result.WarrantyDaysRemaining = if ($warrantyEnd) {
            [int][math]::Floor(($warrantyEnd.Date - (Get-Date).Date).TotalDays)
        } else { $null }
        $result.ServiceType = $serviceTypes -join '; '
        $result.ActiveEntitlementCount = $activeCount
        $result.ExpiredEntitlementCount = $expiredCount
        $result.OtherEntitlementCount = $normalizedEntitlements.Count - $activeCount - $expiredCount
        $result.Entitlements = New-ObjectArrayForJson -InputObject $normalizedEntitlements
        $result.LastCheckedUtc = (Get-Date).ToUniversalTime().ToString('o')
        $result.LookupStatus = 'Refreshed'
        $result.DataSource = 'Dell TechDirect API'
        $result.CacheFresh = $true

        $snapshotDirectory = Split-Path -Parent $DellWarrantySnapshotPath
        Ensure-Directory -Path $snapshotDirectory
        $result.SnapshotSavedUtc = (Get-Date).ToUniversalTime().ToString('o')
        Write-JsonAtomically -Path $DellWarrantySnapshotPath -Json (ConvertTo-Json -InputObject $result -Depth 12)
        Write-Log -Level 'INFO' -Message ("Saved persistent Dell warranty snapshot; future runs will skip Dell TechDirect. Path={0}" -f
            $DellWarrantySnapshotPath)
    }
    catch {
        $result.LookupStatus = 'LookupFailed'
        $result.LookupError = $_.Exception.Message
        Write-Log -Level 'WARN' -Message ('Dell TechDirect warranty lookup failed without stopping endpoint inventory: {0}' -f
            $result.LookupError)
        Add-Finding -Severity 'Info' -Category 'Lifecycle' -Check 'DellWarrantyLookup' `
            -Message ('Dell warranty information is unavailable. LookupStatus={0}.' -f $result.LookupStatus) `
            -Value $result.LookupStatus
        return [pscustomobject]$result
    }

    $completedResult = [pscustomobject]$result
    Add-DellWarrantyFinding -Warranty $completedResult
    return $completedResult
}

function Get-VendorWarrantyHealth {
    [CmdletBinding()]
    param([AllowNull()]$Identity)

    $manufacturer = if ($Identity) { [string]$Identity.Manufacturer } else { '' }
    if ($manufacturer -match '(?i)^(HP|Hewlett-Packard)') {
        return Get-HPWarrantyHealth -Identity $Identity
    }
    if ($manufacturer -match '(?i)^Dell') {
        return Get-DellWarrantyHealth -Identity $Identity
    }

    return [pscustomobject][ordered]@{
        Applicable = $false
        Provider = $null
        Manufacturer = $manufacturer
        LookupStatus = 'NotApplicable'
        Status = $null
        WarrantyStartDate = $null
        WarrantyEndDate = $null
        WarrantyDaysRemaining = $null
        ServiceType = $null
        LastCheckedUtc = $null
    }
}

function Write-RemediationCandidateTelemetry {
    param(
        [Parameter(Mandatory)]$Candidate,
        [Parameter(Mandatory)][int]$CandidateNumber,
        [Parameter(Mandatory)][int]$CandidateCount,
        [Parameter(Mandatory)][datetime]$EventTime,
        $Identity
    )

    $requiresRepeatedDetection = [bool]([string]$Candidate.RemediationClass -match 'DriverRepairCandidate$')
    $candidateEvent = [ordered]@{
        '@timestamp'        = $EventTime.ToUniversalTime().ToString('o')
        EventType           = 'endpoint.health.remediation_candidate'
        SchemaVersion       = '1.0'
        RunId               = $script:RunId
        Fingerprint         = [string]$Candidate.Fingerprint
        FingerprintVersion  = [string]$Candidate.FingerprintVersion
        FingerprintAlgorithm = [string]$Candidate.FingerprintAlgorithm

        ComputerName        = $env:COMPUTERNAME
        Domain              = if ($Identity) { $Identity.Domain } else { $env:USERDOMAIN }
        Building            = if ($Identity) { $Identity.Building } else { $null }
        Lab                 = if ($Identity) { $Identity.Lab } else { $null }
        DeviceIdentifier    = if ($Identity) { $Identity.DeviceIdentifier } else { $null }

        ScriptName          = $script:ScriptName
        ScriptVersion       = $script:ScriptVersion
        CandidateNumber     = $CandidateNumber
        CandidateCount      = $CandidateCount
        RemediationClass    = [string]$Candidate.RemediationClass
        RemediationEligible = [bool]$Candidate.RemediationEligible
        RemediationReason   = [string]$Candidate.RemediationReason
        RequiresRepeatedDetection = $requiresRepeatedDetection
        MinimumDetectionRuns = if ($requiresRepeatedDetection) { 2 } else { 1 }
        OccurrenceCount     = [int]$Candidate.OccurrenceCount
        DistinctReportCount = [int]$Candidate.DistinctReportCount
        FirstSeen           = [string]$Candidate.FirstSeen
        LastSeen            = [string]$Candidate.LastSeen
        Evidence            = $Candidate.Evidence
    }

    $jsonCompact = $candidateEvent | ConvertTo-Json -Depth 14 -Compress
    Write-InventoryLine -Path $script:NdjsonPath -JsonLine $jsonCompact
}

function Get-RegistrySuccessAuditPolicy {
    # Read numeric policy directly; auditpol /r has no numeric column on some builds.
    if (-not ('Compton.Inventory.RegistryAuditPolicyV1' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace Compton.Inventory {
    public static class RegistryAuditPolicyV1 {
        [StructLayout(LayoutKind.Sequential)]
        private struct AuditPolicyInformation {
            public Guid Subcategory;
            public UInt32 Information;
            public Guid Category;
        }
        [DllImport("advapi32.dll", ExactSpelling = true, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.U1)]
        private static extern bool AuditQuerySystemPolicy(
            ref Guid subcategory, UInt32 count, out IntPtr policy);
        [DllImport("advapi32.dll", ExactSpelling = true)]
        private static extern void AuditFree(IntPtr buffer);
        public static UInt32 Read(Guid subcategory) {
            IntPtr buffer = IntPtr.Zero;
            try {
                if (!AuditQuerySystemPolicy(ref subcategory, 1, out buffer)) {
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                }
                if (buffer == IntPtr.Zero) {
                    throw new InvalidOperationException("Audit policy query returned no buffer.");
                }
                AuditPolicyInformation result = (AuditPolicyInformation)
                    Marshal.PtrToStructure(buffer, typeof(AuditPolicyInformation));
                if (result.Subcategory != subcategory) {
                    throw new InvalidOperationException("Audit policy query returned the wrong subcategory.");
                }
                return result.Information;
            }
            finally {
                if (buffer != IntPtr.Zero) AuditFree(buffer);
            }
        }
    }
}
'@ -ErrorAction Stop
    }
    $guid = [guid]'{0CCE921E-69AE-11D9-BED3-505054503030}'
    $setting = [Compton.Inventory.RegistryAuditPolicyV1]::Read($guid)
    return [pscustomobject]@{
        SettingValue = [int]$setting
        SuccessEnabled = (($setting -band 1) -ne 0)
    }
}


function Test-ServiceRegistryAuditRule {
    param([Parameter(Mandatory)]$Acl)
    $rules = @($Acl.GetAuditRules($true, $true, [Security.Principal.SecurityIdentifier]))
    return (@($rules | Where-Object {
        $_.IdentityReference.Value -eq 'S-1-1-0' -and
        ($_.RegistryRights -band [Security.AccessControl.RegistryRights]::SetValue) -ne 0 -and
        ($_.AuditFlags -band [Security.AccessControl.AuditFlags]::Success) -ne 0 -and
        ($_.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) -eq 0
    }).Count -gt 0)
}

function Initialize-UpdateServiceRegistryAuditing {
    # This gate precedes all audit policy and registry mutations.
    $computerName = [string]$env:COMPUTERNAME
    if ($computerName -notlike 'DEMO*') {
        Write-Log -Level 'INFO' -Message "Update service auditing skipped: hostname '$computerName' does not begin with DEMO."
        return [pscustomobject]@{ Status = 'SkippedHostname'; Scope = 'DEMO*'; ComputerName = $computerName; FailedCount = 0; Services = [object[]]@() }
    }

    $result = [ordered]@{
        Status = 'Running'; Scope = 'DEMO*'; ComputerName = $computerName
        AuditPolicySuccessEnabled = $false; AuditPolicyChanged = $false
        AuditPolicyBefore = $null; AuditPolicyAfter = $null
        Services = [object[]]@(); FailedCount = 0
        CollectionRequired = 'Elastic System integration: System 7040 and Security 4657'
    }
    try {
        $beforePolicy = Get-RegistrySuccessAuditPolicy
        $result.AuditPolicyBefore = $beforePolicy.SettingValue
        if (-not $beforePolicy.SuccessEnabled) {
            $auditpol = Join-Path $env:SystemRoot 'System32\auditpol.exe'
            # Preserve the existing Failure setting and all other subcategories.
            $output = @(& $auditpol /set '/subcategory:{0CCE921E-69AE-11D9-BED3-505054503030}' /success:enable 2>&1)
            $nativeExitCode = $LASTEXITCODE
            if ($nativeExitCode -ne 0) { throw "auditpol enable failed ($nativeExitCode): $($output -join ' ')" }
            $result.AuditPolicyChanged = $true
        }
        $afterPolicy = Get-RegistrySuccessAuditPolicy
        $result.AuditPolicyAfter = $afterPolicy.SettingValue
        $result.AuditPolicySuccessEnabled = $afterPolicy.SuccessEnabled
        if (-not $afterPolicy.SuccessEnabled) { throw 'Registry Success auditing did not verify; check domain audit policy.' }
    }
    catch {
        $result.Status = 'FailedPolicy'; $result.FailedCount = 1
        Write-Log -Level 'WARN' -Message "Update service registry audit policy failed: $($_.Exception.Message)"
        Add-Finding -Severity 'Warning' -Category 'Auditing' -Check 'UpdateServiceAuditPolicy' -Message $_.Exception.Message
        return [pscustomobject]$result
    }

    $items = New-Object System.Collections.Generic.List[object]
    $everyone = New-Object Security.Principal.SecurityIdentifier('S-1-1-0')
    foreach ($serviceName in @('wuauserv','WaaSMedicSvc','UsoSvc','uhssvc','BITS','DoSvc')) {
        $path = "HKLM:\SYSTEM\CurrentControlSet\Services\$serviceName"
        $entry = [ordered]@{ Name = $serviceName; Path = $path; Status = 'NotFound'; Changed = $false; Start = $null; Error = $null }
        try {
            if (-not (Test-Path -LiteralPath $path -ErrorAction Stop)) {
                Write-Log -Level 'INFO' -Message "Service audit key not installed; skipped: $serviceName"
                $items.Add([pscustomobject]$entry)
                continue
            }
            # Read the existing security descriptor; add only one non-inherited
            # SetValue/Success audit rule. Preserve ownership, DACL and other SACL entries.
            $acl = Get-Acl -Path $path -Audit -ErrorAction Stop
            $accessSections = [Security.AccessControl.AccessControlSections]::Access -bor [Security.AccessControl.AccessControlSections]::Owner -bor [Security.AccessControl.AccessControlSections]::Group
            $accessBefore = $acl.GetSecurityDescriptorSddlForm($accessSections)
            if (-not (Test-ServiceRegistryAuditRule -Acl $acl)) {
                $rule = New-Object Security.AccessControl.RegistryAuditRule(
                    $everyone,
                    [Security.AccessControl.RegistryRights]::SetValue,
                    [Security.AccessControl.InheritanceFlags]::None,
                    [Security.AccessControl.PropagationFlags]::None,
                    [Security.AccessControl.AuditFlags]::Success)
                $acl.AddAuditRule($rule)
                Set-Acl -Path $path -AclObject $acl -ErrorAction Stop
                $entry.Changed = $true
            }
            $verifiedAcl = Get-Acl -Path $path -Audit -ErrorAction Stop
            if (-not (Test-ServiceRegistryAuditRule -Acl $verifiedAcl)) { throw 'SetValue Success auditing rule did not verify.' }
            if ($verifiedAcl.GetSecurityDescriptorSddlForm($accessSections) -ne $accessBefore) { throw 'Registry ownership/access permissions changed unexpectedly during auditing setup.' }
            $entry.Start = Get-ItemPropertyValue -LiteralPath $path -Name Start -ErrorAction Stop
            $entry.Status = 'Verified'
            Write-Log -Level 'INFO' -Message "Service registry auditing verified: $serviceName; Changed=$($entry.Changed); Start=$($entry.Start)"
        }
        catch {
            $entry.Status = 'Failed'; $entry.Error = $_.Exception.Message
            $result.FailedCount++
            Write-Log -Level 'WARN' -Message "Service registry auditing failed for $serviceName : $($entry.Error)"
            Add-Finding -Severity 'Warning' -Category 'Auditing' -Check 'UpdateServiceRegistryAudit' -Message "Registry auditing failed for $serviceName : $($entry.Error)" -FingerprintComponents @($serviceName)
        }
        $items.Add([pscustomobject]$entry)
    }
    $result.Services = [object[]]@($items | ForEach-Object { $_ })
    $result.Status = if ($result.FailedCount -gt 0) { 'CompletedWithWarnings' } else { 'Verified' }
    return [pscustomobject]$result
}

function Get-ReportingEventFingerprint {
    param([Parameter(Mandatory)]$Event)
    New-StableFingerprint -Namespace 'endpoint.system_error' -Components @(
        [string]$Event.LogName, [string]$Event.ProviderName, [string]$Event.Id,
        [string]$Event.RecordId, $Event.TimeCreated.ToUniversalTime().ToString('o')
    )
}

function Get-SelectedSystemErrors {
    # Read existing logs only. Never enable channels, start update services or scan for updates.
    $queryEnd = (Get-Date).ToUniversalTime()
    $floor = $queryEnd.AddDays(-7)
    $initial = $queryEnd.AddHours(-4)
    $state = $null
    if (Test-Path -LiteralPath $ErrorReportingStatePath) {
        try {
            $candidate = Get-Content -LiteralPath $ErrorReportingStatePath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($candidate.ComputerName -ine $env:COMPUTERNAME -or $candidate.SchemaVersion -ne 1 -or
                !$candidate.Sources -or $candidate.Seen -isnot [array]) { throw 'Invalid event checkpoint.' }
            $state=$candidate
        } catch {
            Write-Log -Level WARN -Message 'Invalid event checkpoint. Using the initial four-hour window.'
            Add-Finding -Severity Warning -Category Collection -Check ErrorReportingCoverage -Message 'Error reporting checkpoint was invalid. Collection restarted from the last four hours.'
        }
    }
    $sources = @(
        @{ Name='UpdateOperational'; Category='WindowsUpdate'; Filter=@{LogName='Microsoft-Windows-WindowsUpdateClient/Operational'; Level=1,2} },
        @{ Name='UpdateSystem'; Category='WindowsUpdate'; Filter=@{LogName='System'; ProviderName='Microsoft-Windows-WindowsUpdateClient'; Level=1,2} },
        @{ Name='Shutdown'; Category='UnexpectedShutdown'; Filter=@{LogName='System'; ProviderName='Microsoft-Windows-Kernel-Power','EventLog','Microsoft-Windows-WER-SystemErrorReporting'; Id=41,6008,1001} },
        @{ Name='Storage'; Category='Storage'; Filter=@{LogName='System'; ProviderName='disk','Ntfs','Microsoft-Windows-Ntfs','storahci','stornvme','storport','Microsoft-Windows-StorPort','volmgr'; Level=1,2,3} },
        @{ Name='Services'; Category='ServiceFailure'; Filter=@{LogName='System'; ProviderName='Service Control Manager'; Id=7000,7001,7009,7011,7022,7023,7024,7031,7034} },
        @{ Name='Applications'; Category='ApplicationCrash'; Filter=@{LogName='Application'; ProviderName='Application Error','Application Hang','Windows Error Reporting'; Id=1000,1001,1002} }
    )
    $seen = @{}
    if ($state) {
        foreach ($item in @($state.Seen)) {
            try { if ([datetimeoffset]$item.Time -ge $floor) { $seen[[string]$item.Fingerprint] = [string]$item.Time } } catch {}
        }
    }
    $pendingSources = [ordered]@{}
    $results = New-Object System.Collections.Generic.List[object]
    $events = New-Object System.Collections.Generic.List[object]
    foreach ($source in $sources) {
        $since = $initial
        if ($state) {
            $old = Get-ObjectPropertyValueSafe -InputObject $state.Sources -Name $source.Name
            if ($old) {
                try { $since = ([datetimeoffset]$old).UtcDateTime } catch {}
            }
        }
        $gap = $since -lt $floor -or $since -gt $queryEnd
        if ($since -lt $floor) { $since = $floor }
        if ($since -gt $queryEnd) { $since = $initial }
        if ($gap) { Add-Finding -Severity Warning -Category Collection -Check ErrorReportingCoverage -Message ("Error history coverage was limited for {0}; checkpoint was outside the seven-day recovery window or ahead of the clock." -f $source.Name) }
        $filter = @{}
        foreach ($key in $source.Filter.Keys) { $filter[$key] = $source.Filter[$key] }
        $filter.StartTime = $since.AddMinutes(-2)
        $filter.EndTime = $queryEnd
        try {
            # XPath provider predicates work even when an optional storage provider is not registered.
            $predicates = New-Object System.Collections.Generic.List[string]
            if ($filter.ContainsKey('ProviderName')) {
                $names = @($filter.ProviderName | ForEach-Object { "Provider[@Name='$_']" })
                $predicates.Add('(' + ($names -join ' or ') + ')')
            }
            if ($filter.ContainsKey('Id')) {
                $ids = @($filter.Id | ForEach-Object { "EventID=$_" })
                $predicates.Add('(' + ($ids -join ' or ') + ')')
            }
            if ($filter.ContainsKey('Level')) {
                $levels = @($filter.Level | ForEach-Object { "Level=$_" })
                $predicates.Add('(' + ($levels -join ' or ') + ')')
            }
            $fromText = $filter.StartTime.ToUniversalTime().ToString('o')
            $toText = $filter.EndTime.ToUniversalTime().ToString('o')
            $predicates.Add("TimeCreated[@SystemTime >= '$fromText' and @SystemTime <= '$toText']")
            $xpath = '*[System[' + ($predicates -join ' and ') + ']]'
            $selected = @(Get-WinEvent -LogName $filter.LogName -FilterXPath $xpath -Oldest -ErrorAction Stop |
                Where-Object { -not $seen.ContainsKey((Get-ReportingEventFingerprint -Event $_)) } |
                Select-Object -First ($MaxErrorEventsPerSource + 1))
        } catch {
            if ($_.FullyQualifiedErrorId -match 'NoMatchingEventsFound' -or $_.Exception.Message -match 'No events were found') {
                $selected = @()
            } else {
                # Leave this source's checkpoint unchanged so a later run can retry.
                $pendingSources[$source.Name] = $since.ToString('o')
                $results.Add([pscustomobject]@{Name=$source.Name;Status='Unavailable';NewEventCount=0;Truncated=$false;Error=$_.Exception.Message})
                Add-Finding -Severity Warning -Category Collection -Check ErrorEventChannel -Message ("Could not read {0}: {1}" -f $source.Filter.LogName,$_.Exception.Message)
                continue
            }
        }
        $truncated = $selected.Count -gt $MaxErrorEventsPerSource
        $batch = @($selected | Select-Object -First $MaxErrorEventsPerSource)
        $newCount = 0
        foreach ($raw in $batch) {
            $fingerprint = Get-ReportingEventFingerprint -Event $raw
            $when = $raw.TimeCreated.ToUniversalTime().ToString('o')
            $seen[$fingerprint] = $when
            $crash = $null
            if ($source.Name -eq 'Applications') {
                # IDs are reused by unrelated providers; use the existing WER classification.
                if (($raw.Id -eq 1000 -and $raw.ProviderName -ne 'Application Error') -or
                    ($raw.Id -eq 1002 -and $raw.ProviderName -ne 'Application Hang') -or
                    ($raw.Id -eq 1001 -and $raw.ProviderName -ne 'Windows Error Reporting')) { continue }
                $crash = ConvertTo-ApplicationCrashRecord -Event $raw
                if ($raw.Id -eq 1001 -and -not (Test-ApplicationWerRecord -Record $crash)) { continue }
            }
            $message = ''
            try { $message = [string]$raw.Message } catch {}
            if ($message.Length -gt 2048) { $message = $message.Substring(0,2048) }
            $events.Add([pscustomobject][ordered]@{
                '@timestamp' = $when
                EventType = 'endpoint.system_error'
                SchemaVersion = '1.0'
                ComputerName = $env:COMPUTERNAME
                ScriptName = $script:ScriptName
                ScriptVersion = $script:ScriptVersion
                RunId = $script:RunId
                Fingerprint = $fingerprint
                FingerprintVersion = '1'
                FingerprintAlgorithm = 'SHA256'
                SystemError = [ordered]@{
                    Category=$source.Category; Channel=[string]$raw.LogName; Provider=[string]$raw.ProviderName
                    EventId=[int]$raw.Id; RecordId=[long]$raw.RecordId; Level=[int]$raw.Level
                    Message=$message; ObservedAt=$queryEnd.ToString('o'); ApplicationCrash=$crash
                }
            })
            $newCount++
        }
        $watermark = if ($truncated -and $batch.Count -gt 0) { $batch[-1].TimeCreated.ToUniversalTime() } else { $queryEnd }
        $pendingSources[$source.Name] = $watermark.ToString('o')
        $results.Add([pscustomobject]@{Name=$source.Name;Status='Success';NewEventCount=$newCount;Truncated=$truncated;Error=$null})
        if ($truncated) { Add-Finding -Severity Warning -Category Collection -Check ErrorEventBacklog -Message ("Error reporting for {0} reached the per-run limit of {1}; remaining events will be retried on the next run." -f $source.Name,$MaxErrorEventsPerSource) }
        if ($newCount -gt 0 -and $source.Category -in @('WindowsUpdate','Storage','ServiceFailure')) {
            Add-Finding -Severity Warning -Category $source.Category -Check NewSystemErrors -Message ("{0} new {1} error event(s) were recorded since the checkpoint." -f $newCount,$source.Category) -Value $newCount
        }
    }
    $seenRows = @($seen.GetEnumerator() | ForEach-Object { [pscustomobject]@{Fingerprint=$_.Key;Time=$_.Value} } | Sort-Object Time -Descending | Select-Object -First 20000)
    $script:PendingErrorReportingState = [ordered]@{
        SchemaVersion=1;ComputerName=$env:COMPUTERNAME;SavedUtc=$queryEnd.ToString('o')
        Sources=$pendingSources;Seen=[object[]]$seenRows
    }
    $script:PendingSystemErrors = [object[]]@($events | ForEach-Object { $_ })
    [pscustomobject]@{NewEventCount=$events.Count;Sources=[object[]]@($results | ForEach-Object { $_ });MaximumRecoveryDays=7;InitialLookbackHours=4;Deduplication='Local checkpoint; use Fingerprint to collapse frozen-state replay centrally'}
}

function Publish-SelectedSystemErrors {
    # At-least-once publishing: checkpoint advances only after every event append succeeds.
    foreach ($errorEvent in @($script:PendingSystemErrors)) {
        Write-InventoryLine -Path $script:NdjsonPath -JsonLine ($errorEvent | ConvertTo-Json -Depth 14 -Compress)
    }
    if ($script:PendingErrorReportingState) {
        Ensure-Directory -Path (Split-Path -Parent $ErrorReportingStatePath)
        Write-JsonAtomically -Path $ErrorReportingStatePath -Json ($script:PendingErrorReportingState | ConvertTo-Json -Depth 8)
    }
}

function Get-RefreshProfile {
    param([bool]$Periodic,[string]$State)
    if (!$Periodic) { return 'Full' }
    if ($State -in 'Thawed','NotInstalled') { return 'Expanded' }
    return 'Lightweight'
}

function Test-InventorySection {
    param([string]$Name,$Data)
    if ($null -eq $Data) { return $false }
    # Fields referenced outside the collector must exist in cached data as well.
    $required=switch ($Name) {
        'HardwareInventory' {
            if (-not $Data.CPU -or -not $Data.Memory -or -not $Data.GPU) { return $false }
            $null=$Data.CPU.PrimaryModel,$Data.CPU.TotalCores,$Data.CPU.TotalLogicalProcessors
            $null=$Data.Memory.TotalInstalledGB,$Data.Memory.PopulatedSlots,$Data.Memory.SlotCount
            $null=$Data.GPU.PrimaryModel,$Data.GPU.AdapterCount
            return $true
        }
        'InstalledSoftware' {
            $s=$Data.Summary
            if (!$s -or $s.Complete -isnot [bool] -or !$s.Complete -or $s.CurrentPackageCount -le 0) { return $false }
            $null=$s.InstalledCount,$s.UpdatedCount,$s.PresentCount,$s.RemovedCount,$s.EventCount,$s.PolicyVersion,$s.PolicySource,$s.ComparisonStatus
            return $true
        }
        'UpdateServiceRegistryAuditing' { 'Status','FailedCount' }
        'VendorWarranty' { 'Applicable','Provider','LookupStatus','Status','WarrantyDaysRemaining' }
        'DriverCurrency' { 'BaselineMismatchCount','OldDriverCount' }
        'BiosCurrency' { 'AgeDays','BaselineCompliant' }
        'BIOSSettingsInventory' { 'Status','SettingsCount' }
        'BIOSUpdateEvidence' { 'UpdateAvailable','AvailableVersions' }
        'BatteryHealth' { 'Present' }
        'DeviceManager' { 'ProblemCount','DegradedNonActionableCount','RemediationCandidates' }
        'TpmAndSecureBoot' { 'TPM','SecureBoot' }
        'Activation' { 'WindowsLicensed','OfficeLicensed' }
        'MaintenanceTasks' { 'UnhealthyCount' }
        'ManagementAgents' { 'DetectedCount' }
        'MicrosoftEdge' { 'Health','Version' }
    }
    foreach ($field in $required) {
        if ($Data -is [Collections.IDictionary]) { if (!$Data.Contains($field)) { return $false } }
        elseif (!$Data.PSObject.Properties[$field]) { return $false }
    }
    return $true
}

function Initialize-InventoryRefreshCache {
    $script:InventoryRefreshCache=$null
    if (-not $InventoryOnly) { return }
    try {
        if (!(Test-Path -LiteralPath $InventoryRefreshCachePath -PathType Leaf -ErrorAction Stop)) { return }
        $cache=Get-Content -LiteralPath $InventoryRefreshCachePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $current=Get-CimInstance -ClassName Win32_BIOS -OperationTimeoutSec 15 -ErrorAction Stop
        if (!$current -or [string]::IsNullOrWhiteSpace([string]$current.SerialNumber) -or $cache.SchemaVersion -ne 1 -or
            $cache.ComputerName -ine $env:COMPUTERNAME -or $cache.SerialNumber -ne ([string]$current.SerialNumber).Trim() -or !$cache.Sections) {
            throw 'Inventory cache identity or schema did not match.'
        }
        $now=[datetime]::UtcNow
        $start=ConvertTo-InventoryUtc $cache.CollectedUtc
        if ($start -gt $now) { throw 'Full inventory timestamp is in the future.' }
        $sections=[ordered]@{}
        foreach ($prop in $cache.Sections.PSObject.Properties) {
            if ($prop.Name -notin $script:WeeklyOnlyCollectors) { continue }
            try {
                $section=$prop.Value
                $when=ConvertTo-InventoryUtc $section.CollectedUtc
                if ($when -gt $now -or $when -lt $start -or !(Test-InventorySection -Name $prop.Name -Data $section.Data)) { throw 'Incomplete or inconsistent section.' }
                foreach ($f in $section.Findings) {
                    if ($null -eq $f -or $f.Severity -notin 'Healthy','Info','Warning','Critical' -or !$f.Category -or !$f.Check -or !$f.Message) { throw 'Invalid cached finding.' }
                }
                $sections[$prop.Name]=$section
            } catch {
                Write-Log -Level WARN -Message "Ignored cached collector $($prop.Name). $($_.Exception.Message)"
            }
        }
        $script:InventoryRefreshCache=[pscustomobject]@{Sections=[pscustomobject]$sections;CollectedUtc=$start.ToString('o')}
    } catch { Write-Log -Level WARN -Message "Cannot validate full inventory cache. $($_.Exception.Message)" }
}

function Save-InventoryRefreshCache {
    param($Identity)
    if ($InventoryOnly) { return }
    if (!$Identity -or [string]::IsNullOrWhiteSpace([string]$Identity.SerialNumber)) {
        Write-Log -Level WARN -Message 'Preserved the prior refresh cache. Device serial unavailable.'
        return
    }
    foreach ($name in 'HardwareInventory','InstalledSoftware') {
        $part=$script:InventoryRefreshSections[$name]
        if (!$part -or !(Test-InventorySection -Name $name -Data $part.Data)) {
            Write-Log -Level WARN -Message "Preserved the prior refresh cache. Full section $name incomplete."
            return
        }
    }
    $cache=[ordered]@{
        SchemaVersion=1;ComputerName=$env:COMPUTERNAME;SerialNumber=([string]$Identity.SerialNumber).Trim()
        CollectedUtc=$script:StartTime.ToUniversalTime().ToString('o');Sections=$script:InventoryRefreshSections
    }
    Ensure-Directory -Path (Split-Path -Parent $InventoryRefreshCachePath)
    Write-JsonAtomically -Path $InventoryRefreshCachePath -Json (ConvertTo-Json -InputObject $cache -Depth 16)
}

Ensure-Directory -Path $LogDirectory
Write-Log -Message ("Starting {0} version {1}. RunId={2}" -f
    $script:ScriptName, $script:ScriptVersion, $script:RunId)
Write-Log -Message ("Active staged text log: {0}" -f $script:LogPath)
Write-Log -Message ("Completed text log publish path: {0}" -f $script:PublishedLogPath)

$script:RefreshProfile = Get-RefreshProfile ([bool]$InventoryOnly) $script:FreezeState14
$script:ExtraCache14 = @('BatteryHealth','DeviceManager','UAC','TpmAndSecureBoot','Activation',
    'MaintenanceTasks','ManagementAgents','MicrosoftEdge','ConsoleScriptInventory')
$script:Light14 = $script:RefreshProfile -eq 'Lightweight'
if (!$InventoryOnly -or $script:Light14) { $script:WeeklyOnlyCollectors += $script:ExtraCache14 }
Initialize-InventoryRefreshCache
$script:Incomplete14 = $false
if ($InventoryOnly) {
    if ($script:FullDeferred) {
        Add-Finding -Severity Warning -Category Collection -Check FullInventoryDeferred -Message "Requested full inventory was deferred. Deep Freeze state $script:FreezeState14."
    }
    $script:LatestPath = Join-Path $LogDirectory '14A_Operational_Health.latest.json'
    if ($script:FreezeState14 -eq 'Unknown') {
        Add-Finding -Severity Warning -Category Collection -Check DeepFreezeState -Message "Deep Freeze status unknown. Using lightweight refresh. $script:FreezeNote"
        Write-Log -Level WARN -Message "Deep Freeze unknown. $script:FreezeNote"
    }
    if (!$script:InventoryRefreshCache) {
        $script:InventoryRefreshCache = [pscustomobject]@{Sections=[pscustomobject]@{};CollectedUtc=$null}
    }
    foreach ($required in 'HardwareInventory','InstalledSoftware') {
        $section = Get-ObjectPropertyValueSafe $script:InventoryRefreshCache.Sections $required
        if (!$section -or !$section.Data -or !$section.CollectedUtc) { $script:Incomplete14=$true }
    }
    if ($script:Incomplete14) {
        $script:InventoryRefreshCache = [pscustomobject]@{Sections=[pscustomobject]@{};CollectedUtc=$null}
        Write-Log -Level WARN -Message 'FullInventoryRequired. Publishing operational health separately until a valid full inventory is available.'
    }
}
Write-Log -Message "Collection profile=$script:RefreshProfile DeepFreeze=$script:FreezeState14 FullDeferred=$script:FullDeferred"
$systemErrors = Invoke-Collector -Name 'SelectedSystemErrors' -ScriptBlock { Get-SelectedSystemErrors }

function Get-ConsoleObservation {
    $result = [ordered]@{ LastSeenUtc=[datetime]::UtcNow.ToString('o'); LastInteractiveUser=$null; LastInteractiveLogonUtc=$null; LogonStatus='Not found in retained Security log'; DeepFreezeState='Unknown' }
    try {
        # Filter in the Event Log service rather than reading all Security events.
        $xpath = "*[System[(EventID=4624)]] and *[EventData[(Data[@Name='LogonType']='2' or Data[@Name='LogonType']='10' or Data[@Name='LogonType']='11') and Data[@Name='TargetUserName']!='SYSTEM' and Data[@Name='TargetUserName']!='ANONYMOUS LOGON']]"
        $events = @(Get-WinEvent -LogName Security -FilterXPath $xpath -MaxEvents 20 -ErrorAction Stop)
        foreach ($item in $events) {
            [xml]$xml = $item.ToXml(); $data = @{}
            foreach ($node in $xml.Event.EventData.Data) { $data[[string]$node.Name] = [string]$node.InnerText }
            $user = [string]$data.TargetUserName
            if ($user -and $user -notmatch '\$$|^(DWM-|UMFD-)') {
                $result.LastInteractiveUser = "$($data.TargetDomainName)\$user"
                $result.LastInteractiveLogonUtc = $item.TimeCreated.ToUniversalTime().ToString('o')
                $result.LogonStatus = 'Security 4624; latest retained interactive logon (types 2, 10, 11)'
                break
            }
        }
    } catch { if ($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*') { $result.LogonStatus = 'Unavailable: ' + $_.Exception.Message } }
    $result.DeepFreezeState = if ($script:FreezeState14 -eq 'NotInstalled') {'N/A'} else {$script:FreezeState14}
    # An installed agent alone cannot establish Frozen or UnFrozen state.
    [pscustomobject]$result
}
function Get-ConsoleDirectorySnapshot {
    param($Storage)
    $scan = @(Get-ObjectPropertyValueSafe $Storage 'DiskUsageDiagnostics' | Where-Object { $null -ne $_ } | Where-Object { $_.Drive -eq 'C:' } | Select-Object -First 1)
    if ($scan.Count -gt 0) { return $scan[0] }
    $prefix = [IO.Path]::GetFileNameWithoutExtension($script:ScriptName)
    $path = Join-Path $LogDirectory ($prefix + '.DiskUsage.C.latest.json')
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $cached = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($cached.ComputerName -eq $env:COMPUTERNAME -and $cached.Drive -eq 'C:') { return $cached }
    }
    return $null
}

function Get-ConsoleScriptInventory {
    $pattern = '(?im)(?:ScriptVersion\s*[:=]\s*[''"'']?|\$script:ScriptVersion\s*=\s*[''"'']|^\s*#\s*(?:Version|Script Version)\s*[:=]\s*)([0-9]+(?:\.[0-9]+){1,3})'
    $local = @{}
    foreach ($file in @(Get-ChildItem -LiteralPath 'C:\Scripts' -File -ErrorAction Stop | Where-Object Extension -in '.ps1','.psm1')) {
        $text = Get-Content -LiteralPath $file.FullName -Raw -ErrorAction Stop
        $version = if ($text -match $pattern) { $Matches[1] } else { $null }
        $local[$file.Name] = @{Version=$version; Hash=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop).Hash}
    }
    $share = @{}; $shareStatus = 'Unavailable'; $job = $null
    try {
        $job = Start-Job -ArgumentList $pattern -ScriptBlock {
            param($pattern)
            $ErrorActionPreference='Stop'
            foreach ($file in @(Get-ChildItem -LiteralPath '\\SERVER\DeploymentShare' -File | Where-Object Extension -in '.ps1','.psm1')) {
                $text = Get-Content -LiteralPath $file.FullName -Raw
                $version = if ($text -match $pattern) { $Matches[1] } else { $null }
                [pscustomobject]@{Name=$file.Name;Version=$version;Hash=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash}
            }
        }
        if (Wait-Job -Job $job -Timeout 30) {
            $rows = @(Receive-Job -Job $job -ErrorAction Stop)
            if ($job.State -ne 'Completed') { throw 'Share scan failed' }
            foreach ($row in $rows) { $share[$row.Name]=$row }
            $shareStatus='Compared'
        } else { $shareStatus='Share comparison timed out after 30 seconds' }
    } catch { $shareStatus='Share unavailable: ' + $_.Exception.Message }
    finally { if ($job) { Stop-Job -Job $job -ErrorAction SilentlyContinue; Remove-Job -Job $job -Force -ErrorAction SilentlyContinue } }
    $items = @(foreach ($name in @(@($local.Keys)+@($share.Keys) | Sort-Object -Unique)) {
        $l=$local[$name]; $r=$share[$name]
        $status=if ($shareStatus -ne 'Compared') { 'Share unavailable' } elseif (-not $l) { 'Missing locally' } elseif (-not $r) { 'Local only' } elseif ($l.Hash -eq $r.Hash) { 'Match' } else { 'Different content' }
        [pscustomobject]@{Name=$name;LocalVersion=$(if($l){$l.Version}else{$null});ShareVersion=$(if($r){$r.Version}else{$null});LocalSHA256=$(if($l){$l.Hash}else{$null});ShareSHA256=$(if($r){$r.Hash}else{$null});Status=$status}
    })
    [pscustomobject]@{ComparedUtc=[datetime]::UtcNow.ToString('o');SharePath='\\SERVER\DeploymentShare';ShareStatus=$shareStatus;Items=[object[]]$items}
}

$updateServiceAuditing = Invoke-Collector -Name 'UpdateServiceRegistryAuditing' -ScriptBlock { Initialize-UpdateServiceRegistryAuditing }
$healthBaseline  = Get-OptionalHealthBaseline
$remoteAccess    = Invoke-Collector -Name 'RestrictedWinRM' -ScriptBlock { Initialize-RestrictedWinRM }
$autopilotHash   = Invoke-Collector -Name 'LocalAutopilotHardwareHash' -ScriptBlock { Save-LocalAutopilotHardwareHash }
$identity        = Invoke-Collector -Name 'ComputerIdentity'       -ScriptBlock { Get-ComputerIdentity }
$biosSettings    = Invoke-Collector -Name 'BIOSSettingsInventory'  -ScriptBlock { Get-VendorBiosSettingsInventory -Identity $identity }
$biosUpdateEvidence = Invoke-Collector -Name 'BIOSUpdateEvidence'  -ScriptBlock { Get-VendorBiosUpdateEvidence -Identity $identity }
$warranty        = Invoke-Collector -Name 'VendorWarranty'         -ScriptBlock { Get-VendorWarrantyHealth -Identity $identity }
$hardware        = Invoke-Collector -Name 'HardwareInventory'      -ScriptBlock { Get-HardwareInventory }
$battery         = Invoke-Collector -Name 'BatteryHealth'          -ScriptBlock { Get-BatteryHealth }
$operatingSystem = Invoke-Collector -Name 'OperatingSystem'       -ScriptBlock { Get-OperatingSystemHealth }
$performance     = Invoke-Collector -Name 'Performance'           -ScriptBlock { Get-PerformanceHealth }
$storage         = Invoke-Collector -Name 'Storage'               -ScriptBlock { Get-DiskHealth }
$installerHealth = Invoke-Collector -Name 'InstallerCacheHealth' -ScriptBlock { Get-CCInstallerFindings }
$storageEvidence = $null
if (-not $InventoryOnly) {
    $storageEvidence = Invoke-Collector -Name 'WeeklyStorageEvidence' -ScriptBlock { Get-WeeklyStorageEvidence -Storage $storage }
}
$deviceManager   = Invoke-Collector -Name 'DeviceManager'         -ScriptBlock { Get-DeviceManagerHealth }
$drivers         = Invoke-Collector -Name 'DriverCurrency'        -ScriptBlock { Get-DriverCurrencyHealth -Baseline $healthBaseline }
$biosCurrency    = Invoke-Collector -Name 'BiosCurrency'          -ScriptBlock { Get-BiosCurrencyHealth -Identity $identity -Baseline $healthBaseline }
$uac             = Invoke-Collector -Name 'UAC'                   -ScriptBlock { Get-UacHealth }
$defender        = Invoke-Collector -Name 'Defender'              -ScriptBlock { Get-DefenderHealth }
$firewall        = Invoke-Collector -Name 'Firewall'              -ScriptBlock { Get-FirewallHealth }
$encryptionEvidence = Invoke-Collector -Name 'BitLockerManagement' -ScriptBlock { Get-LabBitLockerInventory }
$bitLocker       = Invoke-Collector -Name 'BitLocker'             -ScriptBlock { Get-BitLockerHealth }
$tpmSecureBoot   = Invoke-Collector -Name 'TpmAndSecureBoot'      -ScriptBlock { Get-TpmAndSecureBootHealth }
$activation      = Invoke-Collector -Name 'Activation'            -ScriptBlock { Get-ActivationHealth }
$timeSync        = Invoke-Collector -Name 'TimeSynchronization'   -ScriptBlock { Get-TimeSynchronizationHealth }
$network         = Invoke-Collector -Name 'Network'               -ScriptBlock { Get-NetworkHealth }
$networkDiagnostics = Invoke-Collector -Name 'NetworkDiagnostics' -ScriptBlock { Get-NetworkDiagnosticsHealth }
$updates         = Invoke-Collector -Name 'WindowsUpdate'         -ScriptBlock { Get-WindowsUpdateHealth }
$updateCompliance = Invoke-Collector -Name 'UpdateCompliance' -ScriptBlock { Get-EndpointUpdateCompliance }
$logRetention = Invoke-Collector -Name 'EventLogRetention' -ScriptBlock { Get-ComptonLogRetention }
$eventLogs       = Invoke-Collector -Name 'EventLogs'             -ScriptBlock { Get-EventLogHealth }
$crashDiagnostics = Invoke-Collector -Name 'CrashDiagnostics'     -ScriptBlock { Get-CrashDiagnosticsHealth }
$services        = Invoke-Collector -Name 'Services'              -ScriptBlock { Get-ServiceHealth }
$scheduledTasks  = Invoke-Collector -Name 'MaintenanceTasks'      -ScriptBlock { Get-MaintenanceScheduledTaskHealth }
$agents          = Invoke-Collector -Name 'ManagementAgents'      -ScriptBlock { Get-ManagementAgentHealth }
$edge            = Invoke-Collector -Name 'MicrosoftEdge'         -ScriptBlock { Get-EdgeHealth }
$softwareInventory = Invoke-Collector -Name 'InstalledSoftware'   -ScriptBlock {
    Get-InstalledSoftwareInventory -PolicyPath $SoftwareInventoryPolicyPath -SnapshotPath $SoftwareInventorySnapshotPath
}

$localAccounts = Invoke-Collector -Name 'LocalAccounts' -ScriptBlock { Get-LocalAccountSnapshot }
$directAdmins = Invoke-Collector -Name 'DirectAdministrators' -ScriptBlock { Get-DirectAdminSnapshot }
$workstationShares = Invoke-Collector -Name 'WorkstationShares' -ScriptBlock { Get-WorkstationShareSnapshot }
$additionalRegistry = Invoke-Collector -Name 'AdditionalRegistrySoftware' -ScriptBlock { Get-AdditionalRegistrySoftware }
$portableFiles = Invoke-Collector -Name 'PortableExecutables' -ScriptBlock { Get-PortableExecutableSnapshot -Roots $PortableInventoryRoots }
$inventoryChanges = Invoke-Collector -Name 'WorkstationInventoryChanges' -ScriptBlock {
    $previous = $null
    if ($identity -and $identity.SerialNumber -and (Test-Path -LiteralPath $InventoryRefreshCachePath)) {
        $baseline = Get-Content -LiteralPath $InventoryRefreshCachePath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($baseline.ComputerName -eq $env:COMPUTERNAME -and $baseline.SerialNumber -eq ([string]$identity.SerialNumber).Trim()) {
            $previous = $baseline.Sections
        }
    }
    $adminSection = Get-ObjectPropertyValueSafe $previous 'DirectAdministrators'
    $shareSection = Get-ObjectPropertyValueSafe $previous 'WorkstationShares'
    [pscustomobject]@{
        Administrators=Get-WorkstationInventoryChanges (Get-ObjectPropertyValueSafe $adminSection 'Data') $directAdmins @('SID') 'Members'
        Shares=Get-WorkstationInventoryChanges (Get-ObjectPropertyValueSafe $shareSection 'Data') $workstationShares @('ScopeName','Name','Path') 'Shares'
    }
}
$consoleDirectorySnapshot = Invoke-Collector -Name 'ConsoleDirectorySnapshot' -ScriptBlock { Get-ConsoleDirectorySnapshot -Storage $storage }
$consoleObservation = Invoke-Collector -Name 'ConsoleObservation' -ScriptBlock { Get-ConsoleObservation }
$consoleScriptInventory = Invoke-Collector -Name 'ConsoleScriptInventory' -ScriptBlock { Get-ConsoleScriptInventory }

$browserObservation=Invoke-Collector -Name 'BrowserObservation41' -ScriptBlock { Get-CCObservation41 }
$p4Inventory=Invoke-Collector -Name 'P4Inventory' -ScriptBlock {
    $data=Get-P4Inventory -Inventory $softwareInventory
    if ($data -in 'Unavailable','Oversize') { throw "Software catalog evidence could not be exported. $data." }
    return $data
}
if ($storage -and -not @($storage.Volumes | Where-Object { $_.DriveLetter -eq $env:SystemDrive }).Count) {
    Add-Finding -Severity Warning -Category Collection -Check SystemVolume -Message 'The Windows volume was absent from the drive inventory.'
}
$summary = Get-HealthSummary
Write-HealthSnapshotSummary -OperatingSystem $operatingSystem -Performance $performance -Storage $storage `
    -DeviceManager $deviceManager -Defender $defender -Firewall $firewall -EventLogs $eventLogs `
    -Services $services -Agents $agents -Edge $edge -Summary $summary

if ($hardware) {
    Write-Log -Message ("Hardware inventory summary: Building={0}; Lab={1}; CPU={2}; Cores={3}; LogicalProcessors={4}; RAM={5}GB; MemorySlots={6}/{7}; GPU={8}; GPUCount={9}; StorageManufacturer={10}; StorageModel={11}; StorageBus={12}; StorageGB={13}." -f `
        $(if ($identity) { $identity.Building } else { $null }),
        $(if ($identity) { $identity.Lab } else { $null }),
        $hardware.CPU.PrimaryModel,
        $hardware.CPU.TotalCores,
        $hardware.CPU.TotalLogicalProcessors,
        $hardware.Memory.TotalInstalledGB,
        $hardware.Memory.PopulatedSlots,
        $hardware.Memory.SlotCount,
        $hardware.GPU.PrimaryModel,
        $hardware.GPU.AdapterCount,
        $(if ($storage) { $storage.PrimaryDiskManufacturer } else { $null }),
        $(if ($storage) { $storage.PrimaryDiskModel } else { $null }),
        $(if ($storage) { $storage.PrimaryDiskBusType } else { $null }),
        $(if ($storage) { $storage.PrimaryDiskSizeGB } else { $null }))
}

if ($softwareInventory) {
    Write-Log -Message ("Software inventory summary: Current={0}; NewlyDetected={1}; Updated={2}; Unchanged={3}; Removed={4}; Events={5}; Policy={6}; PolicySource={7}; Comparison={8}." -f `
        $softwareInventory.Summary.CurrentPackageCount,
        $softwareInventory.Summary.InstalledCount,
        $softwareInventory.Summary.UpdatedCount,
        $softwareInventory.Summary.PresentCount,
        $softwareInventory.Summary.RemovedCount,
        $softwareInventory.Summary.EventCount,
        $softwareInventory.Summary.PolicyVersion,
        $softwareInventory.Summary.PolicySource,
        $softwareInventory.Summary.ComparisonStatus)
}

$endTime = Get-Date
$failedCollectors = @($script:CollectorResults | ForEach-Object { $_ } | Where-Object Status -eq 'Failed').Count
$systemVolume = if ($storage) {
    $storage.Volumes | Where-Object { $_.DriveLetter -eq $env:SystemDrive } | Select-Object -First 1
} else { $null }
$camWal = if ($storage) { $storage.CapabilityAccessManager } else { $null }

$executionStatus = if ($failedCollectors -gt 0) {
    'SuccessWithWarnings'
} elseif ($summary.Status -eq 'Critical') {
    'SuccessWithCriticalFindings'
} elseif ($summary.Status -eq 'Warning') {
    'SuccessWithWarnings'
} else {
    'Success'
}

$exitCode = if ($failedCollectors -gt 0) {
    2
} else {
    0
}

$remediationCandidates = @(
    $(if ($eventLogs) { @($eventLogs.RemediationCandidates) } else { @() })
    $(if ($deviceManager) { @($deviceManager.RemediationCandidates) } else { @() })
)

$event = [ordered]@{
    '@timestamp' = $endTime.ToUniversalTime().ToString('o')
    EventType    = if ($script:Incomplete14) {'endpoint.health.refresh'} else {'endpoint.health'}
    RefreshProfile = $script:RefreshProfile
    RequestedCollectionMode = if ($script:RequestedFull) { 'Full' } else { 'InventoryOnly' }
    FullInventoryDeferred = $script:FullDeferred
    DeepFreezeDetail = $script:FreezeNote
    DeepFreezeState = $script:FreezeState14
    InventoryBaselineStatus = if ($script:Incomplete14) {'FullInventoryRequired'} elseif ($InventoryOnly) {'Cached'} else {'FullRun'}
    CollectionMode = if ($InventoryOnly) { 'InventoryOnly' } else { 'Full' }
    FullInventoryCollectedUtc = if ($InventoryOnly) { $script:InventoryRefreshCache.CollectedUtc } else { $script:StartTime.ToUniversalTime().ToString('o') }
    SystemErrorReporting = $systemErrors
    SchemaVersion= '1.1'
    RunId        = $script:RunId

    ComputerName = $env:COMPUTERNAME
    Domain       = if ($identity) { $identity.Domain } else { $env:USERDOMAIN }
    Building     = if ($identity) { $identity.Building } else { $null }
    Lab          = if ($identity) { $identity.Lab } else { $null }
    DeviceIdentifier = if ($identity) { $identity.DeviceIdentifier } else { $null }

    ScriptName    = $script:ScriptName
    ScriptVersion = $script:ScriptVersion
    Status        = $executionStatus
    ExitCode      = $exitCode
    StartTime     = $script:StartTime.ToUniversalTime().ToString('o')
    EndTime       = $endTime.ToUniversalTime().ToString('o')
    DurationSeconds = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 3)
    WarningCount  = $script:WarningCount
    ErrorCount    = $script:ErrorCount
    TextLogPath   = $script:PublishedLogPath

    AlertMetrics = [ordered]@{
        CpuAveragePercent = if ($performance) { $performance.CpuAveragePercent } else { $null }
        CpuMaximumPercent = if ($performance) { $performance.CpuMaximumPercent } else { $null }
        MemoryUsedPercent = if ($performance) { $performance.MemoryUsedPercent } else { $null }
        SystemDriveUsedPercent = if ($systemVolume) { $systemVolume.UsedPercent } else { $null }
        SystemDriveFreeGB = if ($systemVolume) { $systemVolume.FreeGB } else { $null }
        CapabilityAccessManagerWalSizeGB = if ($camWal) { $camWal.SizeGB } else { $null }
        CapabilityAccessManagerWalStatus = if ($camWal) { $camWal.Status } else { $null }
        CapabilityAccessManagerWalInspectionStatus = if ($camWal) { $camWal.InspectionStatus } else { $null }
        DeviceManagerProblemCount = if ($deviceManager) { $deviceManager.ProblemCount } else { $null }
        DeviceManagerDegradedNonActionableCount = if ($deviceManager) { $deviceManager.DegradedNonActionableCount } else { $null }
        BatteryPresent = if ($battery) { $battery.Present } else { $null }
        DriverBaselineMismatchCount = if ($drivers) { $drivers.BaselineMismatchCount } else { $null }
        OldDriverCount = if ($drivers) { $drivers.OldDriverCount } else { $null }
        BiosAgeDays = if ($biosCurrency) { $biosCurrency.AgeDays } else { $null }
        BiosBaselineCompliant = if ($biosCurrency) { $biosCurrency.BaselineCompliant } else { $null }
        WarrantyApplicable = if ($warranty) { $warranty.Applicable } else { $null }
        WarrantyProvider = if ($warranty) { $warranty.Provider } else { $null }
        WarrantyLookupStatus = if ($warranty) { $warranty.LookupStatus } else { $null }
        WarrantyStatus = if ($warranty) { $warranty.Status } else { $null }
        WarrantyDaysRemaining = if ($warranty) { $warranty.WarrantyDaysRemaining } else { $null }
        WindowsLicensed = if ($activation) { $activation.WindowsLicensed } else { $null }
        OfficeLicensed = if ($activation) { $activation.OfficeLicensed } else { $null }
        HoursSinceLastTimeSync = if ($timeSync) { $timeSync.HoursSinceLastSync } else { $null }
        GatewayReachable = if ($networkDiagnostics) { $networkDiagnostics.GatewayReachable } else { $null }
        DnsResolved = if ($networkDiagnostics) { $networkDiagnostics.DnsResolved } else { $null }
        UnhealthyMaintenanceTaskCount = if ($scheduledTasks) { $scheduledTasks.UnhealthyCount } else { $null }
        UnexpectedShutdownEventCount = if ($crashDiagnostics) { $crashDiagnostics.IncidentCount } else { $null }
        CriticalEventCount = if ($eventLogs) { $eventLogs.CriticalEventCount } else { $null }
        ApplicationCrashCount = if ($eventLogs) { $eventLogs.ApplicationCrashCount } else { $null }
        WindowsServicingFailureCount = if ($eventLogs) { $eventLogs.WindowsServicingFailureCount } else { $null }
        OtherWerReportCount = if ($eventLogs) { $eventLogs.OtherWerReportCount } else { $null }
        RemediationCandidateCount = $remediationCandidates.Count
        UnhealthyCriticalServiceCount = if ($services) { $services.UnhealthyCount } else { $null }
        UnavailableCriticalServiceCount = if ($services) { $services.UnavailableCount } else { $null }
        DisabledFirewallProfileCount = if ($firewall) { $firewall.DisabledProfileCount } else { $null }
        DefenderRecentThreatDetectionCount = if ($defender -and $defender.Available) { $defender.RecentThreatDetectionCount } else { $null }
        PendingReboot = if ($operatingSystem) { $operatingSystem.PendingReboot } else { $null }
        PendingRebootReasonNames = if ($operatingSystem) {
            New-StringArrayForJson -InputObject $operatingSystem.PendingRebootReasonNames
        } else {
            [object[]]@()
        }
        HealthWarningCount = $summary.WarningCount
        HealthCriticalCount = $summary.CriticalCount
        CollectorFailureCount = $failedCollectors
        InstalledSoftwareCount = if ($softwareInventory) { $softwareInventory.Summary.CurrentPackageCount } else { $null }
        SoftwareInstalledSincePreviousCount = if ($softwareInventory) { $softwareInventory.Summary.InstalledCount } else { $null }
        SoftwareUpdatedSincePreviousCount = if ($softwareInventory) { $softwareInventory.Summary.UpdatedCount } else { $null }
        SoftwareRemovedSincePreviousCount = if ($softwareInventory) { $softwareInventory.Summary.RemovedCount } else { $null }
        UpdateServiceAuditStatus = if ($updateServiceAuditing) { $updateServiceAuditing.Status } elseif ($InventoryOnly) { 'NotCollected' } else { 'CollectorFailed' }
        UpdateServiceAuditFailureCount = if ($updateServiceAuditing) { $updateServiceAuditing.FailedCount } else { $null }
        BIOSSettingsCollectionStatus = if ($biosSettings) { $biosSettings.Status } else { $null }
        BIOSSettingsCount = if ($biosSettings) { $biosSettings.SettingsCount } else { $null }
        BIOSUpdateAvailable = if ($biosUpdateEvidence) { $biosUpdateEvidence.UpdateAvailable } else { $null }
        BIOSAvailableVersions = if ($biosUpdateEvidence) { New-StringArrayForJson -InputObject $biosUpdateEvidence.AvailableVersions } else { [object[]]@() }
    }

    HealthSummary = $summary
    Identity      = $identity
    Hardware      = $hardware
    RemoteAccess  = $remoteAccess
    AutopilotHash = $autopilotHash
    UpdateServiceAuditing = $updateServiceAuditing
    Lifecycle     = [ordered]@{
        Warranty = $warranty
    }
    Battery       = $battery
    Firmware      = [ordered]@{
        BIOSCurrency = $biosCurrency
        BIOSSettings = $biosSettings
        VendorUpdateEvidence = $biosUpdateEvidence
    }
    Drivers       = $drivers
    OperatingSystem = $operatingSystem
    Performance   = $performance
    InstallerCache = $installerHealth
    StorageEvidenceSummary = $storageEvidence
    ConsoleStorage = [ordered]@{ DiskUsageDiagnostic = $consoleDirectorySnapshot }
    WorkstationInventory = [ordered]@{
        ChangesSincePreviousFull=$inventoryChanges; LocalAccounts=$localAccounts; DirectAdministrators=$directAdmins; WorkstationShares=$workstationShares
        AdditionalRegistrySoftware=$additionalRegistry; PortableExecutables=$portableFiles
    }
    ConsoleObservation = $consoleObservation
    ScriptInventory = $consoleScriptInventory
    Storage       = $storage
    DeviceManager = $deviceManager
    Security      = [ordered]@{
        UAC           = $uac
        Defender      = $defender
        Firewall      = $firewall
        BitLocker     = $bitLocker
        BitLockerManagement = $encryptionEvidence
        TPM           = if ($tpmSecureBoot) { $tpmSecureBoot.TPM } else { $null }
        SecureBoot    = if ($tpmSecureBoot) { $tpmSecureBoot.SecureBoot } else { $null }
        Activation    = $activation
    }
    Time          = $timeSync
    Network       = $network
    NetworkDiagnostics = $networkDiagnostics
    BrowserObservation41 = $browserObservation
    P4Inventory = $p4Inventory
    UpdateCompliance = $updateCompliance
    Updates       = $updates
    EventLogRetention = $logRetention
    EventLogs     = $eventLogs
    CrashDiagnostics = $crashDiagnostics
    Services      = $services
    ScheduledTasks = $scheduledTasks
    ManagementAgents = $agents
    Applications   = [ordered]@{
        MicrosoftEdge = $edge
        SoftwareInventory = if ($softwareInventory) { $softwareInventory.Summary } else { $null }
    }
    Collectors    = New-ObjectArrayForJson -InputObject $script:CollectorResults
    Baseline      = [ordered]@{
        Path       = $HealthBaselinePath
        Configured = ($null -ne $healthBaseline)
    }
}

try {
    Write-Log -Message ("Elastic endpoint-health summary: Health={0}; Critical={1}; Warnings={2}; CPU={3}%; Memory={4}%; SystemDrive={5}%; PendingReboot={6}; DeviceProblems={7}; FirewallDisabled={8}; CollectorFailures={9}; FindingEvents={10}; RemediationCandidates={11}" -f `
        $summary.Status,
        $summary.CriticalCount,
        $summary.WarningCount,
        $(if ($performance) { $performance.CpuAveragePercent } else { $null }),
        $(if ($performance) { $performance.MemoryUsedPercent } else { $null }),
        $(if ($systemVolume) { $systemVolume.UsedPercent } else { $null }),
        $(if ($operatingSystem) { $operatingSystem.PendingReboot } else { $null }),
        $(if ($deviceManager) { $deviceManager.ProblemCount } else { $null }),
        $(if ($firewall) { $firewall.DisabledProfileCount } else { $null }),
        $failedCollectors,
        @($summary.Findings | Where-Object { $_.Severity -in @('Warning','Critical') }).Count,
        $remediationCandidates.Count)

    if ($script:Incomplete14) { $event.Status='FullInventoryRequired' }
    if (-not $InventoryOnly) { Write-StorageEvidenceTelemetry -EventTime $endTime -Identity $identity }

    if ($softwareInventory -and -not $InventoryOnly) {
        Write-SoftwareInventoryTelemetry -Inventory $softwareInventory -EventTime $endTime -Identity $identity
        Write-Log -Message "Wrote $($softwareInventory.Summary.EventCount) software records. Complete=$($softwareInventory.Summary.Complete)."
    }

    $actionableFindings = @($summary.Findings | Where-Object { $_.Severity -in @('Warning','Critical') -and -not $_.PSObject.Properties['SourceCollectionMode'] })
    for ($findingIndex = 0; $findingIndex -lt $actionableFindings.Count; $findingIndex++) {
        Write-HealthFindingTelemetry -Finding $actionableFindings[$findingIndex] `
            -FindingNumber ($findingIndex + 1) -FindingCount $actionableFindings.Count `
            -EventTime $endTime -Identity $identity -Summary $summary
    }

    if (-not $InventoryOnly) {
        for ($candidateIndex = 0; $candidateIndex -lt $remediationCandidates.Count; $candidateIndex++) {
            Write-RemediationCandidateTelemetry -Candidate $remediationCandidates[$candidateIndex] `
                -CandidateNumber ($candidateIndex + 1) -CandidateCount $remediationCandidates.Count `
                -EventTime $endTime -Identity $identity
        }
    }
    Publish-SelectedSystemErrors
    Publish-CrashIncidents
    if (-not $InventoryOnly -and $identity) { Save-InventoryRefreshCache -Identity $identity }

    Write-Log -Message ("Endpoint snapshot completed. Health={0}; ExitCode={1}; CollectorsFailed={2}; FindingEvents={3}; RemediationCandidateEvents={4}" -f
        $summary.Status, $exitCode, $failedCollectors, $actionableFindings.Count, $remediationCandidates.Count)
}
catch {
    Write-Log -Level 'ERROR' -Message ("Unable to write endpoint telemetry: {0}" -f $_.Exception.Message)
    $exitCode = 4
    $event['FailureMessage']=$_.Exception.Message
}

# Final append before the completed immutable file enters C:\Logs.
Write-Log -Message ("Finalizing {0}. Health={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
    $script:ScriptName,
    $summary.Status,
    $exitCode,
    $script:WarningCount,
    $script:ErrorCount) `
    -Level $(if ($exitCode -eq 4) { 'ERROR' } elseif ($exitCode -eq 2) { 'WARN' } else { 'INFO' })

# Publish the health summary last so a failed detail stream cannot look successful.
$published=$false
try {
    if ($null -eq $script:LogSession) { throw 'Missing log session.' }
    $publishResult=Publish-MaintenanceLog -LogSession $script:LogSession -ErrorAction Stop
    if ($true -ne $publishResult.Published) { throw "Completed text log remains in staging at $script:LogPath." }
    $published=$true
    Write-Host "Published completed script 14 text log for Elastic: $script:PublishedLogPath" -ForegroundColor Green
} catch {
    $exitCode=4
    $script:LogWriteFailure=$_.Exception.Message
    Write-Warning $script:LogWriteFailure
}
if ($script:LogWriteFailure) { $exitCode=4; $event['TextLogError']=$script:LogWriteFailure }
if ($exitCode -eq 4) { $event.Status='ReportingFailed' }
$event['TextLogPublished']=$published
$event.ExitCode=$exitCode
$event.WarningCount=$script:WarningCount
$event.ErrorCount=$script:ErrorCount
$finished=Get-Date
$event.EndTime=$finished.ToUniversalTime().ToString('o')
$event.DurationSeconds=[math]::Round(($finished-$script:StartTime).TotalSeconds,3)
Save-InventorySummary -Record $event -Path $script:LatestPath -Stream $script:NdjsonPath
$exitCode=[int]$event.ExitCode
exit $exitCode
} finally {
    if ($null -ne $script:InventoryMutex) {
        try { $script:InventoryMutex.ReleaseMutex() } catch { }
        $script:InventoryMutex.Dispose()
        $script:InventoryMutex = $null
    }
}

