# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
#requires -RunAsAdministrator
# ScriptName:    04_Sunday_Lab_Application_Maintenance.ps1
# ScriptVersion: 1.19.41
# Deep Freeze: check live status, and protection drivers.
# Changes: v1.19.41 sets and verifies non-expiring passwords for an existing local CC-Student only.
# Previous: v1.19.40 removes BitLocker provisioning, key backup and the related management section. Script 14 retains inventory.
# Previous: v1.19.37 narrows application registry reads for Office and embedded PaperCut 1.2.10.
# Previous: v1.19.36 records enrollment failures and MFA evidence separately from encryption decisions.
# Previous: v1.19.35 installs smartmontools on Windows workstations.
# Previous: v1.19.34 manages OS BitLocker and records Entra backup outcomes.
# Previous: v1.19.33 preserves running unmarked heartbeat services and checks local telemetry and ASR events.
# Previous: v1.19.32 suppresses Acrobat and Reader desktop notification toasts.
# Previous: v1.19.31 repairs confirmed Elastic component crashes after a restart.
# Previous: v1.19.30 recognizes GUID-keyed per-machine printer connections.
# Previous: v1.19.29 defers restore-point creation during Audit/Setup/OOBE; child v2.0.10.
# Previous: v1.19.28 strengthens embedded restore service checks and error diagnostics; child v2.0.9.
# Previous: v1.19.27 installs and maintains the endpoint heartbeat service on workstations.
# Previous: v1.19.26 applies and verifies the Elastic VM WinRM firewall rule on managed Windows workstations.
# Previous: v1.19.25 verifies classic registry writes immediately and reports delayed channel readback per log.
# Previous: v1.19.24 triples the four retained Event Log minimum sizes.
# Previous: v1.19.23 replaces the blocking student OneDrive Active Setup with account-specific logon tasks and helper v1.1.0.
# Previous: v1.19.22 configures WinRM for the Tech Console on domain workstations.
# Previous: v1.19.21 removes and verifies absence of ForceAutoLogon; preserves other autologon settings.
# Previous: v1.19.20 adds DEMO-925* to ExampleStudent Chrome Incognito startup targets.
# Previous: v1.19.19 targets Elastic Agent installation by example.invalid domain membership instead of hostname prefixes.
# Previous: v1.19.15 repairs Event Log registry limits even when EventLog RPC is unavailable.
# Previous: v1.19.14 leaves ExampleAdmin startup profile untouched and removes ExampleAdmin logon suppression.
# Previous: v1.19.13 excludes ExampleAdmin from OneDrive startup and contains unexpected section errors.
# Previous: v1.19.12 improves OneDrive silent setup and contains startup hive-unload failures.
# Previous: v1.19.11 disables OneDrive startup for ExampleStudent, including newly created profiles.
# Previous: v1.19.10 keeps PaperCut Print Deploy UI startup enabled for all user profiles.
# Previous: v1.19.9 adds DEMO-137* / ExampleStudent Edge library kiosk logon launcher and startup approval.
# LastUpdated:   2026-12-23
# Changes:       v1.19.8 synchronizes Event Log MaxSize while thawed for Deep Freeze resizing.
# Previous:      v1.19.7 enables OneDrive login startup and Windows-credential sign-in.
# Previous:      v1.19.6 repairs PaperCut initialise.bat startup approvals for all profiles.
# Previous:       v1.19.5 ignores verified stale Microsoft 365 uninstall entries.
# Previous:      v1.19.3 also disables global IPv4 routing and interface forwarding,
#                verifies active/persistent settings, and reports reboot requirements.
# Previous:      v1.19.0 stops and disables RemoteAccess on lab workstations,
#                verifies the result, and publishes remote-access policy telemetry.
<#
.SYNOPSIS
    Runs the Sunday lab application and configuration maintenance in one script.

.DESCRIPTION
    Consolidates the former scripts 11, 12, 13, 15, 17, 18, and 19 and includes
    native Office migration, Office 2024 installation, and activation
    maintenance. Microsoft 365 Apps and supported older perpetual/LTSC suites
    are migrated to Office LTSC 2024.
    The System Restore and Stellarium
    Location Services code is fully bundled in this file; separately deployed
    scripts 12 and 19 are not needed.
    Each embedded section
    runs in its own 64-bit Windows PowerShell process so duplicate function names,
    strict-mode settings, and a section's final exit statement cannot interfere
    with the remaining sections. A failed section is recorded and the runner
    continues with every other enabled section.

    The original per-section text logs, latest-state JSON files, and NDJSON
    telemetry are preserved. This runner also writes its own summary log and JSON.

.NOTES
    ScriptName:    04_Sunday_Lab_Application_Maintenance.ps1
    ScriptVersion: 1.19.41
    LastUpdated:   2026-12-23
    Requires:      64-bit Windows PowerShell 5.1, Administrator or SYSTEM

    Changes:       v1.19.41 checks the local CC-Student password policy on workstations.
                   A missing account is skipped. Changes require a thawed machine
                   or no Deep Freeze. Existing passwords and account end dates
                   are preserved. The result is logged to maintenance telemetry.
                   v1.18.0 replaces managed Edge startup with Chrome Incognito
                   at ExampleStudent sign-in for DEMO-762-*, DEMO-564*, and DEMO-972*.
                   Preserves autologon and allows the guarded Chrome startup entry.
                   v1.17.0 makes Script 04 the sole numbered-script owner of
                   Copilot cleanup and Edge InPrivate startup. Edge InPrivate
                   now has its own enabled runner switch and targeting list;
                   the embedded configuration explicitly leaves autologon off.
                   v1.16.0 sets Google Chrome as the Windows default handler
                   for HTTP, HTTPS, .htm, and .html through the supported
                   default-associations XML policy. The browser section uses
                   Chrome's registered ProgIDs, stores the managed XML locally,
                   verifies the policy, and continues enforcing the Compton
                   College homepage for Chrome, Edge, and Firefox.
                   v1.15.0 extends the final Copilot cleanup telemetry for the
                   Microsoft-published, system-level Win32 Copilot application
                   shown in Programs and Features. The shared module performs
                   the uninstall and Script 04 records found, attempted,
                   removed, remaining, exit-code, and residual-directory data.
                   v1.14.0 adds a final post-maintenance Copilot cleanup section.
                   It imports the centrally managed Maintenance.Copilot module
                   from C:\Scripts (or the lab share as a fallback), removes any
                   Copilot package re-provisioned by Edge Update, reapplies the
                   existing policies, and records structured telemetry.
                   v1.13.0 expands the Task Manager startup allowlist to retain
                   teacher.exe and suppresses the HP Notifications/HP System Tray
                   consumer popup experience. Targeted HP notification processes
                   are stopped and narrowly matching scheduled tasks are disabled;
                   HP drivers, audio services, HPIA, HPCMSL, BIOS tools, and other
                   hardware-support components are not modified.
                   v1.19.5 gates Office changes on DFC-verified Thawed state;
                   Frozen systems are skipped and unknown states block Office
                   remediation. Office telemetry records the query and state.
                   v1.12.1 requires Deep Freeze to be installed before Microsoft
                   365 Apps can be replaced with Office LTSC 2024. Microsoft 365
                   is left unchanged on non-Deep-Freeze systems and the skip is
                   recorded in Office maintenance telemetry.
                   v1.12.0 migrates Microsoft 365 Apps on lab computers to Office
                   LTSC 2024: detected Click-to-Run Microsoft 365 products are
                   removed with targeted Office Deployment Tool XML, Office 2024
                   is installed from the existing share, machine-wide activation
                   is verified, and migration telemetry is recorded.
                   v1.10.0 adds numbered, color-coded section banners before every
                   maintenance function so console output and the combined log
                   clearly identify section boundaries and enabled/skipped state.
                   v1.9.1 disables Adobe account sign-in, Document Cloud, cloud
                   connectors, and first-run online experiences while retaining
                   local PDF viewing, printing, forms, and digital signatures.
                   v1.9.0 enforces Adobe Reader/Acrobat machine policy to suppress
                   Pro trial and paid-feature upsell prompts for every user, with
                   idempotent verification and structured maintenance telemetry.
                   v1.8.4 stages the System Restore payload beginning exactly at
                   [CmdletBinding()], eliminating any hidden/preamble content that
                   Windows PowerShell could interpret before the param block.
                   v1.8.3 strips all invisible leading BOM/zero-width characters
                   and stages embedded scripts as UTF-8 without BOM; it also adds
                   retry-safe shared writes to the browser and Stellarium sections.
                   v1.8.2 attaches embedded section processes to the existing
                   console so their detailed output and errors are visible without
                   opening another PowerShell window.
                   v1.8.1 normalizes embedded source text before staging so a
                   duplicate Unicode BOM cannot prevent the System Restore child
                   script from parsing and publishing verification telemetry.
                   v1.8.0 suppresses Chrome's startup profile picker and legacy
                   forced sign-in behavior, disables the retired Honorlock section
                   because deployment is now owned by GPO, and keeps fleet-wide
                   log consolidation centrally owned by 08_System_Repair.ps1.
                   v1.7.4 makes runner logging tolerant of transient file locks so
                   log collection cannot terminate the maintenance workflow.
                   v1.7.3 corrects the embedded Elastic configuration declarations
                   and propagates Elastic child telemetry into the combined log.
                   v1.7.2 enables the Elastic Agent section for the configured
                   EXAMPLE1, EXAMPLE2, DEMO-611, and DEMO-249 prefixes; restores the production
                   file-server and PaperCut paths
                   that were replaced by public-repository placeholders, reads
                   Script 11 status from maintenance.execution, rejects stale
                   child telemetry, and reports the actual child failure detail
                   for System Restore and printer/PaperCut sections.
                   v1.7.0 enforces a five-item startup-app allowlist for all
                   existing user profiles and the Default User profile. All
                   other discovered Task Manager startup entries are disabled,
                   not deleted, and the result is logged for fleet reporting.
                   v1.6.2 corrects Elastic Agent targeting for StartsWith-based
                   prefix matching and targets every EXAMPLE1, EXAMPLE2, DEMO-611, and
                   DEMO-249 computer without wildcard characters.
                   v1.6.0 expands Chrome lab policy enforcement to suppress the
                   browser sign-in/onboarding experience and default-browser prompt
                   on every computer, and enriches Honorlock telemetry with
                   Building/Lab/DeviceIdentifier and target-pattern information for
                   scalable Kibana deployment dashboards.
                   v1.5.0 replaces all Gzip/Base64 embedded payloads with directly
                   readable plain-text source blocks. Sections are still staged and
                   executed in isolated child PowerShell processes, preserving the
                   existing behavior while making future maintenance much easier.
                   v1.4.2 normalizes SHARP/PaperCut SuccessRebootRequired (3010)
                   from the child section telemetry so a required reboot is not
                   misclassified as a section failure by the parent runner.
                   v1.4.1 fixes Office registry detection under StrictMode, Honorlock
                   ExtensionSettings creation when the value does not yet exist,
                   and the PowerShell 5.1 generic-list summary serialization error.
                   v1.4.0 detects Microsoft 365, Office 2024, and older Office
                   LTSC/perpetual suites. Microsoft 365 is skipped. Supported
                   older Click-to-Run suites are removed with targeted Office
                   Deployment Tool XML; older MSI suites require the supported
                   <RemoveMSI /> element in office2024config.xml. Office 2024 is
                   staged locally, installed, machine-wide activation is
                   verified, dashboard telemetry is written, and staged files
                   are removed in a finally block.
    Changes:       v1.3.0 embeds script 12 as the independently switchable
                   SystemRestore section. It preserves script 12's restore-point
                   verification, retention, staged logging, and telemetry.
                   v1.2.0 confirms the supplied Stellarium Location Services
                   implementation is bundled as the StellariumLocation section,
                   retains prefix targeting and verification, and removes any
                   runtime dependency on a separately deployed numbered script.

    This single file contains plain-text embedded copies of the seven source scripts.
    They are staged to temporary files only so each section can run in an isolated
    64-bit Windows PowerShell process. No compression or Base64 regeneration is
    required when maintaining an embedded section. The Elastic enrollment token remains sensitive; restrict access to the script/share.
#>

[CmdletBinding()]
param(
    # Reinstall Elastic Agent even if an existing installation is healthy.
    [switch]$ForceElasticAgentReinstall,
    [switch]$Force
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# ============================================================================
# EASY-TO-EDIT COMPUTER TARGETING
# ============================================================================
# Use PowerShell wildcard patterns for Chrome Incognito, Honorlock, and Stellarium.
# Examples: 'DEMO-762-*', 'DEMO-611*', or '*' for every computer.
#
# Elastic Agent requires membership in the configured Active Directory domain.
# Hostname prefixes do not restrict Elastic Agent installation.
#
# Add or remove quoted entries in the appropriate list. Keep the @(...)
# structure and separate entries with commas.

# --- ExampleStudent Chrome Incognito startup targets (replaces Edge startup) ----------------------
[string[]]$ChromeIncognitoComputerPatterns = @(
    'DEMO-762-*',
    'DEMO-564*',
    'DEMO-972*',
    'DEMO-925*'
)

# --- Elastic Agent installation targets (former script 15) -----------------
# Requires actual Active Directory domain membership, regardless of hostname.
[string]$ElasticAgentRequiredDomain = 'example.invalid'

# --- Honorlock Chrome extension targets (former script 18) -----------------
# Add one wildcard/prefix per lab that requires Honorlock. The same list is
# passed into the embedded Honorlock section and is also written to telemetry,
# allowing Kibana to show which labs are targeted and which computers verified
# the machine-wide policy. Examples:
#   'DEMO-611*'
#   'DEMO-249*'
#   'DEMO-720*'
# Leave the array empty, @(), ONLY if Honorlock should target every computer.
[string[]]$HonorlockComputerPatterns = @(
    'DEMO-611*',
    'DEMO-249*'
)

# --- Stellarium Windows Location Services targets (former script 19) --------
[string[]]$StellariumComputerPatterns = @(
    'DEMO-611*',
    'DEMO-980*'
)

# --- Library discovery kiosk at ExampleStudent sign-in --------------------------
[string[]]$LibraryKioskComputerPatterns = @('DEMO-137*')
[string]$LibraryKioskAccountName = 'ExampleStudent'
[string]$LibraryKioskEdgePath = 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'
[string]$LibraryKioskUrl = 'https://library.example.invalid/discovery/search?vid=EXAMPLE:EXAMPLE&lang=en'

# --- Windows startup-app allowlist ------------------------------------------
# Only these items are left enabled in Task Manager > Startup apps. Matching
# considers both the startup value/display name and the executable or script
# filename found in its command. Everything else is disabled, not uninstalled.
[string[]]$AllowedStartupApplications = @(
    'LaunchComptonChromeIncognito',
    'LaunchComptonLibraryKiosk',
    'PaperCut Print Deploy UI Controller',
    'pc-print-deploy-client.exe',
    'DWRCST.EXE',
    'initialise.bat',
    'OneDrive.exe',
    'student.exe',
    'teacher.exe',
    'RtkAudUService64.exe',
    'edvrclient.exe'
)

# ============================================================================
# SECTION ENABLE/DISABLE SWITCHES
# ============================================================================
# Set a value to $false to retain the section in this combined file but skip it.
[bool]$RunPrinterAndPaperCut = $true
[bool]$RunRemoteAccessDisable = $true
[bool]$RunSystemRestore     = $true
[bool]$RunChromeIncognito     = $true
[bool]$RunElasticAgent      = $true
[bool]$RunBrowserHomepage   = $true
# Honorlock is deployed by Group Policy. Keep the embedded section available for
# rollback/reference, but do not execute it from Script 04.
[bool]$RunHonorlock         = $false
[bool]$RunStellariumLocation = $true
[bool]$RunOffice2024Maintenance = $true
[bool]$RunStartupAppAllowlist = $true
[bool]$RunLibraryKioskStartup = $true
[bool]$RunAdobeReaderPolicy = $true
[bool]$RunPostMaintenanceCopilotCleanup = $true
[bool]$RunStudentPasswordExpiration = $true

# ============================================================================
# GENERAL SETTINGS
# ============================================================================
[string]$HomepageUrl = 'https://www.example.invalid'
[string]$Office2024SourcePath = '\\SERVER\DeploymentShare\Installers\Office2024'
# Optional local DFC.exe path; installed Windows/Faronics locations are also checked.
[string]$OfficeDeepFreezeCommandPath = 'C:\Scripts\DFC.exe'
[string]$Office2024ConfigurationFile = 'office2024config.xml'
[string]$LogDirectory = 'C:\Logs'
[string]$RunnerScriptName = '04_Sunday_Lab_Application_Maintenance.ps1'
[string]$RunnerVersion = '1.19.41'
[string]$CopilotModuleLocalPath = 'C:\Scripts\Maintenance.Copilot.psm1'
[string]$CopilotModuleSharePath = '\\SERVER\DeploymentShare\Maintenance.Copilot.psm1'
[string]$RunnerLogPath = Join-Path $LogDirectory '04_Sunday_Lab_Application_Maintenance.log'
[string]$RunnerLatestPath = Join-Path $LogDirectory '04_Sunday_Lab_Application_Maintenance.latest.json'
[string]$RunnerTelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
[string]$OfficeMigrationStateDirectory = Join-Path $env:ProgramData 'Compton\Office2024'
[string]$OfficeMigrationStatePath = Join-Path $OfficeMigrationStateDirectory 'MigrationState.json'
$RunnerStartTime = Get-Date
$RunnerRunId = [guid]::NewGuid().Guid

# ============================================================================
# EMBEDDED SECTION SOURCE -- EDIT THESE BLOCKS WHEN MAINTAINING A SECTION
# ============================================================================
$EmbeddedSections = [ordered]@{
    SystemRestore = [ordered]@{
        FileName = 'Embedded_SystemRestore.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
<#
.SYNOPSIS
    Enables System Restore on the Windows client operating-system drive, creates a verified
    restore point, and retains a configurable number of restore points created by this script.

.NOTES
    ScriptName: 12_Enable-SystemRestore-And-Create-RestorePoint.ps1
    ScriptVersion: 2.0.10
    LastUpdated: 2026-08-17
    Changes: v2.0.10 defers restore-point creation during Audit mode, OOBE and Windows Setup.
              Previous: v2.0.9 checks registered service dependencies, preserves primary/fallback errors, and saves failure diagnostics.
              Previous: v2.0.8 normalizes restore-point enumeration to arrays in retention and latest-point logic so a single restore point does not trigger a StrictMode Count-property failure.
              v2.0.7 allows an empty restore-point inventory during pre/post checks, which is valid on systems with no existing restore points.
              v2.0.6 adds Elastic mapping-safe array serialization for services, restore-point inventories, and retention results; normalizes Windows 11 product naming; and adds a concise Elastic restore-point summary.
              v2.0.5 uses Maintenance.Framework v2.4 staged text logging.
    Designed for Windows PowerShell 5.1 on Windows 10/11.
#>

[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string]$RestorePointDescription = 'Compton IT - Weekly Restore Point',

    [ValidateRange(1, 30)]
    [int]$VerificationTimeoutMinutes = 5,

    [ValidateRange(1, 20)]
    [int]$MaxManagedRestorePoints = 2,

    [ValidateRange(30, 3600)]
    [int]$ServiceStartTimeoutSeconds = 60,

    [switch]$SkipRetentionCleanup
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$ScriptName = '12_Enable-SystemRestore-And-Create-RestorePoint.ps1'
$ScriptVersion = '2.0.10'
$RunId = [guid]::NewGuid().Guid
$RunStart = Get-Date
$LogDirectory = 'C:\Logs'
$LogPath = $null
$PublishedLogPath = $null
$LogSession = $null
$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$LatestTelemetryPath = Join-Path $LogDirectory '12_Enable-SystemRestore-And-Create-RestorePoint.latest.json'

$script:WarningCount = 0
$script:ErrorCount = 0
$script:FailureMessage = $null
$script:RestoreDiagnosticsPath = $null
$script:SetupMode = $null
$script:FinalStatus = 'Running'
$script:FinalExitCode = 1
$script:RestoreProtectionEnableAttempted = $false
$script:RestoreProtectionEnabled = $false
$script:RestorePointCreationAttempted = $false
$script:RestorePointVerified = $false
$script:CreatedRestorePoint = $null
$script:RetentionResults = New-Object System.Collections.Generic.List[object]
$script:ServiceResults = New-Object System.Collections.Generic.List[object]
$script:RestorePointsBefore = @()
$script:RestorePointsAfter = @()
$script:FrequencyBefore = $null
$script:FrequencyAfter = $null
$script:FrequencyChanged = $false

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 12 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        '12_Enable-SystemRestore-And-Create-RestorePoint.log',
        '*-12_Enable-SystemRestore-And-Create-RestorePoint-*.log'
    ) | Out-Null

$LogSession = New-MaintenanceStagedLog `
    -ScriptName $ScriptName `
    -LogRoot $LogDirectory `
    -StagingRoot $MaintenanceConfig.LogStagingRoot `
    -ComputerName $env:COMPUTERNAME `
    -Timestamp $RunStart

$LogPath = [string]$LogSession.WorkingPath
$PublishedLogPath = [string]$LogSession.PublishedPath

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
}

function Add-SharedTextLine {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line,
        [int]$MaximumAttempts = 10
    )

    for ($attempt = 1; $attempt -le $MaximumAttempts; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [System.IO.File]::Open(
                $Path,
                [System.IO.FileMode]::Append,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
            $writer.WriteLine($Line)
            $writer.Flush()
            return
        }
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) { throw }
            Start-Sleep -Milliseconds (150 * $attempt)
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERROR')][string]$Level = 'INFO'
    )

    if ($Level -eq 'WARN') { $script:WarningCount++ }
    if ($Level -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $computerName, $normalizedLevel, $Message

    switch ($Level) {
        'OK'    { Write-Host $line -ForegroundColor Green }
        'WARN'  { Write-Host $line -ForegroundColor Yellow }
        'ERROR' { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }

    try {
        $activeLogDirectory = Split-Path -Parent $LogPath
        Ensure-Directory -Path $activeLogDirectory
        Add-SharedTextLine -Path $LogPath -Line $line
    }
    catch {
        Write-Warning ('Unable to write to the log file: {0}' -f $_.Exception.Message)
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

function Invoke-SelfElevation {
    if (Test-IsAdministrator) {
        return
    }

    if (-not $PSCommandPath) {
        throw 'Administrative privileges are required. Open Windows PowerShell as Administrator and run the script again.'
    }

    Write-Host 'Administrative privileges are required. Requesting elevation...' -ForegroundColor Yellow

    $escapedDescription = $RestorePointDescription.Replace('"', '\"')
    $argumentParts = @(
        '-NoProfile'
        '-ExecutionPolicy Bypass'
        ('-File "{0}"' -f $PSCommandPath)
        ('-RestorePointDescription "{0}"' -f $escapedDescription)
        ('-VerificationTimeoutMinutes {0}' -f $VerificationTimeoutMinutes)
        ('-MaxManagedRestorePoints {0}' -f $MaxManagedRestorePoints)
        ('-ServiceStartTimeoutSeconds {0}' -f $ServiceStartTimeoutSeconds)
    )

    if ($SkipRetentionCleanup) {
        $argumentParts += '-SkipRetentionCleanup'
    }

    Start-Process `
        -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
        -ArgumentList ($argumentParts -join ' ') `
        -Verb RunAs | Out-Null

    exit 0
}

function Convert-ToIsoUtc {
    param([AllowNull()]$Date)

    if ($null -eq $Date) { return $null }
    return $Date.ToUniversalTime().ToString('o')
}

function Get-WindowsIdentity {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    $cvPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    $cv = Get-ItemProperty -LiteralPath $cvPath -ErrorAction SilentlyContinue

    $productName = if ($cv) { [string]$cv.ProductName } else { [string]$os.Caption }
    $buildText = [string]$os.BuildNumber
    $buildNumber = 0
    [void][int]::TryParse($buildText, [ref]$buildNumber)

    if ($buildNumber -ge 22000 -and $productName -match '^Windows 10') {
        $productName = $productName -replace '^Windows 10', 'Windows 11'
    }

    [pscustomobject]@{
        ProductName    = $productName
        EditionId      = if ($cv) { [string]$cv.EditionID } else { $null }
        DisplayVersion = if ($cv) { [string]$cv.DisplayVersion } else { $null }
        ReleaseId      = if ($cv) { [string]$cv.ReleaseId } else { $null }
        Build          = $buildText
        UBR            = if ($cv -and $null -ne $cv.UBR) { [int]$cv.UBR } else { $null }
        FullBuild      = if ($cv -and $null -ne $cv.UBR) { '{0}.{1}' -f $buildText, $cv.UBR } else { $buildText }
        ProductType    = [int]$os.ProductType
        SystemDrive    = [string]$os.SystemDrive
    }
}

function Get-OperatingSystemDrive {
    param([Parameter(Mandatory)]$WindowsIdentity)

    if ([string]::IsNullOrWhiteSpace([string]$WindowsIdentity.SystemDrive)) {
        throw 'Unable to determine the Windows operating-system drive.'
    }

    return ('{0}\' -f ([string]$WindowsIdentity.SystemDrive).TrimEnd('\'))
}

function Get-RestorePointCreationFrequency {
    $registryPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $valueName = 'SystemRestorePointCreationFrequency'

    try {
        $value = Get-ItemPropertyValue -LiteralPath $registryPath -Name $valueName -ErrorAction Stop
        return [int]$value
    }
    catch {
        return $null
    }
}

function Set-RestorePointCreationFrequency {
    $registryPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $valueName = 'SystemRestorePointCreationFrequency'

    $script:FrequencyBefore = Get-RestorePointCreationFrequency

    if (-not (Test-Path -LiteralPath $registryPath)) {
        New-Item -Path $registryPath -Force -ErrorAction Stop | Out-Null
    }

    if ($script:FrequencyBefore -ne 0) {
        New-ItemProperty `
            -LiteralPath $registryPath `
            -Name $valueName `
            -PropertyType DWord `
            -Value 0 `
            -Force `
            -ErrorAction Stop | Out-Null

        $script:FrequencyChanged = $true
        Write-Log 'Configured Windows to permit restore-point creation on each scheduled run.' 'OK'
    }
    else {
        Write-Log 'Restore-point creation frequency is already configured for each run.'
    }

    $script:FrequencyAfter = Get-RestorePointCreationFrequency
    if ($script:FrequencyAfter -ne 0) {
        throw 'SystemRestorePointCreationFrequency could not be verified as 0.'
    }
}


function Test-SystemRestorePolicy {
    [CmdletBinding()]
    param()

    $policyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\SystemRestore'
    $disableSr = $null
    $disableConfig = $null

    if (Test-Path -LiteralPath $policyPath) {
        try {
            $policy = Get-ItemProperty -LiteralPath $policyPath -ErrorAction Stop
            if ($null -ne $policy.DisableSR) {
                $disableSr = [int]$policy.DisableSR
            }
            if ($null -ne $policy.DisableConfig) {
                $disableConfig = [int]$policy.DisableConfig
            }
        }
        catch {
            Write-Log ('Unable to read System Restore policy: {0}' -f $_.Exception.Message) 'WARN'
        }
    }

    if ($disableSr -eq 1) {
        throw 'System Restore is disabled by policy (DisableSR=1). Remove or change the policy before restore points can be created.'
    }

    if ($disableConfig -eq 1) {
        Write-Log 'System Restore configuration is restricted by policy (DisableConfig=1), but restore-point creation will still be attempted.' 'WARN'
    }

    Write-Log 'System Restore policy does not explicitly disable restore-point creation.' 'OK'
}

function Enable-SystemRestoreProtection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Drive,
        [ValidateRange(5,120)]
        [int]$InitializationWaitSeconds = 20
    )

    $script:RestoreProtectionEnableAttempted = $true
    Write-Log ('Ensuring System Restore protection is enabled for {0}' -f $Drive) 'INFO'

    # Keep the supported PowerShell cmdlet call.
    Enable-ComputerRestore -Drive $Drive -ErrorAction Stop
    $script:RestoreProtectionEnabled = $true
    Write-Log ('System Restore protection enable command completed for {0}' -f $Drive) 'OK'

    # Call the underlying SystemRestore.Enable() method directly as well so
    # we can capture its return code. Microsoft documents that this method
    # returns before monitoring/filter-driver initialization is complete.
    try {
        $restoreClass = Get-WmiObject `
            -Namespace 'root\default' `
            -List `
            -Class 'SystemRestore' `
            -ErrorAction Stop

        if ($restoreClass) {
            $enableResult = $restoreClass.Enable($Drive)
            $enableCode = [int]$enableResult.ReturnValue

            if ($enableCode -eq 0) {
                Write-Log ('Native SystemRestore.Enable returned success for {0}.' -f $Drive) 'OK'
            }
            else {
                Write-Log ('Native SystemRestore.Enable returned code {0} for {1}.' -f $enableCode, $Drive) 'WARN'
            }
        }
    }
    catch {
        Write-Log ('Unable to obtain native SystemRestore.Enable return code: {0}' -f $_.Exception.Message) 'WARN'
    }

    Write-Log ('Waiting {0} second(s) for System Restore monitoring to initialize...' -f $InitializationWaitSeconds) 'INFO'
    Start-Sleep -Seconds $InitializationWaitSeconds
}

function Get-ServiceSnapshot {
    param([Parameter(Mandatory)][string]$Name)

    $service = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $Name.Replace("'", "''")) -ErrorAction SilentlyContinue
    if (-not $service) {
        return [pscustomobject]@{
            Name      = $Name
            Exists    = $false
            State     = $null
            StartMode = $null
            ProcessId = $null
        }
    }

    [pscustomobject]@{
        Name      = [string]$service.Name
        Exists    = $true
        State     = [string]$service.State
        StartMode = [string]$service.StartMode
        ProcessId = [int]$service.ProcessId
    }
}

function Get-RestoreSetupMode {
    $setup = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\Setup' -ErrorAction Stop
    $flags = [ordered]@{}
    foreach ($name in @('AuditInProgress','SystemSetupInProgress','OOBEInProgress')) {
        $flags[$name] = if ($setup.PSObject.Properties[$name]) { [int]$setup.$name } else { 0 }
    }
    [pscustomobject]@{
        AuditInProgress=$flags.AuditInProgress
        SystemSetupInProgress=$flags.SystemSetupInProgress
        OOBEInProgress=$flags.OOBEInProgress
        DeferRestorePoint=($flags.AuditInProgress -ne 0 -or $flags.SystemSetupInProgress -ne 0 -or $flags.OOBEInProgress -ne 0)
    }
}

function Get-RestoreDependencyDefinitions {
    param([object[]]$Definitions)
    $ordered = New-Object System.Collections.Generic.List[object]
    $visited = @{}
    $explicit = @{}
    foreach ($definition in $Definitions) { $explicit[$definition.Name] = $definition }
    function Add-RestoreDependency {
        param([string]$Name)
        if ($visited.ContainsKey($Name)) { return }
        $visited[$Name] = $true
        $service = Get-Service -Name $Name -ErrorAction SilentlyContinue
        if ($null -ne $service) {
            foreach ($dependency in @($service.ServicesDependedOn)) {
                Add-RestoreDependency -Name $dependency.ServiceName
            }
        }
        if ($explicit.ContainsKey($Name)) { $ordered.Add($explicit[$Name]) | Out-Null }
        else {
            $startup = if ($Name -in @('RpcSs','RpcEptMapper','DcomLaunch','EventSystem','Winmgmt')) { 'Automatic' } else { 'Manual' }
            $ordered.Add([pscustomobject]@{Name=$Name;DesiredStartup=$startup;Required=$true}) | Out-Null
        }
    }
    foreach ($definition in $Definitions) { Add-RestoreDependency $definition.Name }
    return $ordered.ToArray()
}

function Get-RestoreExceptionText {
    param($ErrorRecord)
    $parts = New-Object System.Collections.Generic.List[string]
    $exception = $ErrorRecord.Exception
    while ($null -ne $exception) {
        $parts.Add(('{0}: {1} [0x{2:X8}]' -f $exception.GetType().FullName,$exception.Message,([int64]$exception.HResult -band 0xffffffffL))) | Out-Null
        $exception = $exception.InnerException
    }
    return ($parts.ToArray() -join ' -> ')
}

function Save-RestoreFailureDiagnostics {
    param([string]$PrimaryError,[string]$FallbackError)
    try {
        $related = @('VSS','swprv','srservice','RpcSs','RpcEptMapper','DcomLaunch','EventSystem','SENS','Winmgmt','Schedule','SDRSVC','wbengine')
        $services = @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.Name -in $related -or $_.StartMode -eq 'Disabled' } |
            Select-Object Name,DisplayName,State,StartMode,ExitCode,ServiceSpecificExitCode,PathName)
        $driver = @(Get-CimInstance Win32_SystemDriver -Filter "Name='volsnap'" -ErrorAction SilentlyContinue | Select-Object Name,State,StartMode,Started,Status)
        $providers = @(); $providerError = $null
        try { $providers = @(Get-CimInstance Win32_ShadowProvider -ErrorAction Stop | Select-Object Name,ID,CLSID,Version) }
        catch { $providerError = $_.Exception.Message }
        $events = @()
        foreach ($channel in @('System','Application')) {
            $events += @(Get-WinEvent -FilterHashtable @{LogName=$channel;StartTime=$RunStart.AddMinutes(-2)} -ErrorAction SilentlyContinue |
                Where-Object { $_.ProviderName -match '(?i)VSS|Volsnap|System.?Restore|Service Control Manager|DistributedCOM' -and $_.Level -in @(1,2,3) } |
                Select-Object -First 40 TimeCreated,LogName,ProviderName,Id,LevelDisplayName,Message)
        }
        $report = [ordered]@{
            ComputerName=$env:COMPUTERNAME;RunId=$RunId;CollectedAt=(Get-Date).ToUniversalTime().ToString('o')
            PrimaryError=$PrimaryError;FallbackError=$FallbackError;Services=$services;VolumeShadowDriver=$driver
            ShadowProviders=$providers;ProviderQueryError=$providerError;RecentEvents=$events
            Note='Disabled services outside registered restore dependencies are diagnostic only; no blanket service enabling or driver changes were performed.'
        }
        $script:RestoreDiagnosticsPath = Join-Path $LogDirectory ('{0}-SystemRestore-Diagnostics-{1}.json' -f $env:COMPUTERNAME,$RunId)
        $report | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $script:RestoreDiagnosticsPath -Encoding UTF8
        Write-Log ('System Restore failure diagnostics saved to {0}' -f $script:RestoreDiagnosticsPath) 'WARN'
        foreach ($event in @($events | Select-Object -First 5)) {
            Write-Log ('Related event: {0} {1}: {2}' -f $event.ProviderName,$event.Id,($event.Message -replace '\s+',' ')) 'WARN'
        }
    } catch { Write-Log ('Could not save all restore diagnostics: {0}' -f $_.Exception.Message) 'WARN' }
}

function Initialize-ShadowCopyServices {
    # VSS and swprv are always expected. srservice is checked when present.
    # On some Windows builds the System Restore service is not exposed as a
    # separate service, so absence of srservice is informational rather than fatal.
    $serviceDefinitions = @(
        [pscustomobject]@{ Name = 'VSS';       DesiredStartup = 'Manual'; Required = $true  },
        [pscustomobject]@{ Name = 'swprv';     DesiredStartup = 'Manual'; Required = $true  },
        [pscustomobject]@{ Name = 'srservice'; DesiredStartup = 'Manual'; Required = $false }
    )

    $serviceDefinitions = @(Get-RestoreDependencyDefinitions -Definitions $serviceDefinitions)
    foreach ($definition in $serviceDefinitions) {
        $serviceName = $definition.Name
        $before = Get-ServiceSnapshot -Name $serviceName
        $attempted = $false
        $operationStatus = 'NoChange'
        $message = $null

        if (-not $before.Exists) {
            if ($definition.Required) {
                $operationStatus = 'NotFound'
                $message = 'Required service was not found.'
                Write-Log ('Required service {0} was not found.' -f $serviceName) 'WARN'
            }
            else {
                $operationStatus = 'NotPresentOnBuild'
                $message = 'Optional System Restore service is not present on this Windows build.'
                Write-Log ('Optional service {0} is not present on this Windows build.' -f $serviceName) 'INFO'
            }
        }
        else {
            # A disabled dependency causes Checkpoint-Computer to fail with
            # "the service cannot be started because it is disabled".
            if ($before.StartMode -eq 'Disabled') {
                $attempted = $true
                Write-Log ('Service {0} is disabled. Changing startup type to {1}...' -f $serviceName, $definition.DesiredStartup) 'INFO'

                try {
                    Set-Service -Name $serviceName -StartupType $definition.DesiredStartup -ErrorAction Stop
                    Write-Log ('Startup type for {0} changed to {1}.' -f $serviceName, $definition.DesiredStartup) 'OK'
                }
                catch {
                    # Some protected services reject Set-Service; try sc.exe.
                    $scStart = if ($definition.DesiredStartup -eq 'Manual') { 'demand' } else { 'auto' }
                    $scOutput = & "$env:SystemRoot\System32\sc.exe" config $serviceName start= $scStart 2>&1

                    if ($LASTEXITCODE -ne 0) {
                        $operationStatus = 'Failed'
                        $message = ($scOutput -join ' ')
                        Write-Log ('Unable to change startup type for service {0}: {1}' -f $serviceName, $message) 'WARN'
                    }
                    else {
                        Write-Log ('Startup type for {0} changed through sc.exe.' -f $serviceName) 'OK'
                    }
                }
            }

            $current = Get-ServiceSnapshot -Name $serviceName

            if ($current.State -ne 'Running') {
                $attempted = $true
                Write-Log ('Starting restore-point dependency service {0}...' -f $serviceName) 'INFO'

                try {
                    Start-Service -Name $serviceName -ErrorAction Stop
                    $serviceController = Get-Service -Name $serviceName -ErrorAction Stop
                    $serviceController.WaitForStatus(
                        [System.ServiceProcess.ServiceControllerStatus]::Running,
                        [TimeSpan]::FromSeconds($ServiceStartTimeoutSeconds)
                    )
                    $operationStatus = 'Started'
                    Write-Log ('Service {0} is running.' -f $serviceName) 'OK'
                }
                catch {
                    $operationStatus = 'Failed'
                    $message = $_.Exception.Message
                    Write-Log ('Service {0} could not be started: {1}' -f $serviceName, $message) 'WARN'
                }
            }
            else {
                Write-Log ('Required service {0} is already running.' -f $serviceName) 'INFO'
            }
        }

        $after = Get-ServiceSnapshot -Name $serviceName
        $verified = if (-not $after.Exists -and -not $definition.Required) {
            $true
        }
        else {
            ($after.Exists -and $after.State -eq 'Running')
        }

        [void]$script:ServiceResults.Add([pscustomobject]@{
            Name            = $serviceName
            Required        = [bool]$definition.Required
            Before          = $before
            StartAttempted  = $attempted
            OperationStatus = $operationStatus
            Message         = $message
            After           = $after
            VerifiedRunning = $verified
        })

        $serviceLogLevel = if ($verified) { 'OK' } else { 'WARN' }
        Write-Log ('Restore service state: Name={0}; Required={1}; State={2} -> {3}; StartMode={4} -> {5}; VerifiedRunning={6}; Operation={7}.' -f `
            $serviceName, $definition.Required, $before.State, $after.State, $before.StartMode, $after.StartMode, $verified, $operationStatus) $serviceLogLevel

        if (-not $verified -and $definition.Required) {
            throw ('Required restore-point service {0} could not be verified as running.' -f $serviceName)
        }
    }
}

function Convert-RestorePointTime {
    param([AllowNull()][string]$CreationTime)

    if ([string]::IsNullOrWhiteSpace($CreationTime)) {
        return $null
    }

    try {
        return [Management.ManagementDateTimeConverter]::ToDateTime($CreationTime)
    }
    catch {
        return $null
    }
}

function Convert-RestorePointRecord {
    param([Parameter(Mandatory)]$RestorePoint)

    $created = Convert-RestorePointTime -CreationTime ([string]$RestorePoint.CreationTime)

    [pscustomobject]@{
        SequenceNumber = [uint32]$RestorePoint.SequenceNumber
        Description    = [string]$RestorePoint.Description
        CreationTime   = Convert-ToIsoUtc -Date $created
        RestorePointType = if ($null -ne $RestorePoint.RestorePointType) { [int]$RestorePoint.RestorePointType } else { $null }
        EventType      = if ($null -ne $RestorePoint.EventType) { [int]$RestorePoint.EventType } else { $null }
        Managed        = ([string]$RestorePoint.Description -eq $RestorePointDescription)
    }
}

function Get-AllRestorePoints {
    try {
        [object[]]$points = @(
            Get-ComputerRestorePoint -ErrorAction Stop |
            Sort-Object -Property SequenceNumber -Descending
        )

        return $points
    }
    catch {
        Write-Log ('Unable to enumerate restore points: {0}' -f $_.Exception.Message) 'WARN'
        return @()
    }
}

function Write-RestorePointInventorySummary {
    param(
        [Parameter(Mandatory)][string]$Label,
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$RestorePoints
    )

    $managed = @($RestorePoints | Where-Object { $_.Managed })
    $nonManaged = @($RestorePoints | Where-Object { -not $_.Managed })
    $latest = $RestorePoints | Sort-Object -Property SequenceNumber -Descending | Select-Object -First 1

    Write-Log ('Restore-point inventory {0}: Total={1}; Managed={2}; NonManaged={3}.' -f `
        $Label, $RestorePoints.Count, $managed.Count, $nonManaged.Count)

    if ($latest) {
        Write-Log ('Latest restore point {0}: SequenceNumber={1}; Created={2}; Managed={3}; Description={4}.' -f `
            $Label, $latest.SequenceNumber, $latest.CreationTime, $latest.Managed, $latest.Description)
    }
    else {
        Write-Log ('Latest restore point {0}: none found.' -f $Label) 'INFO'
    }
}

function Get-LatestRestorePoint {
    $points = @(Get-AllRestorePoints)
    if ($points.Count -eq 0) { return $null }
    return $points[0]
}

function Initialize-SystemRestoreNativeApi {
    if ('SystemRestore.NativeMethods' -as [type]) {
        return
    }

    $source = @"
using System;
using System.Runtime.InteropServices;

namespace SystemRestore
{
    public static class NativeMethods
    {
        [DllImport("SrClient.dll", SetLastError = true)]
        public static extern uint SRRemoveRestorePoint(uint restorePointSequenceNumber);
    }
}
"@

    Add-Type -TypeDefinition $source -Language CSharp -ErrorAction Stop
}

function Remove-RestorePointBySequenceNumber {
    param([Parameter(Mandatory)][uint32]$SequenceNumber)

    Initialize-SystemRestoreNativeApi
    $result = [SystemRestore.NativeMethods]::SRRemoveRestorePoint($SequenceNumber)

    if ($result -eq 0) {
        return
    }

    $message = (New-Object ComponentModel.Win32Exception([int]$result)).Message
    throw ('SRRemoveRestorePoint failed for sequence {0}. Win32Result={1}; Message={2}' -f $SequenceNumber, $result, $message)
}

function Remove-ObsoleteManagedRestorePoints {
    param(
        [Parameter(Mandatory)][string]$ManagedDescription,
        [Parameter(Mandatory)][int]$KeepCount
    )

    $all = @(Get-AllRestorePoints)
    $managed = @($all |
        Where-Object { [string]$_.Description -eq $ManagedDescription } |
        Sort-Object -Property SequenceNumber -Descending)

    $toKeep = @($managed | Select-Object -First $KeepCount)
    $toRemove = @($managed | Select-Object -Skip $KeepCount)

    Write-Log (
        'Managed restore-point retention: ManagedTotal={0}; Keeping={1}; Removing={2}; NonManagedPreserved={3}' -f
        $managed.Count,
        $toKeep.Count,
        $toRemove.Count,
        ($all.Count - $managed.Count)
    )

    foreach ($restorePoint in $toRemove) {
        $created = Convert-RestorePointTime -CreationTime ([string]$restorePoint.CreationTime)
        $createdText = if ($created) { $created.ToString('yyyy-MM-dd HH:mm:ss') } else { 'Unknown' }
        $resultStatus = 'Failed'
        $failure = $null

        Write-Log (
            'Deleting obsolete managed restore point: SequenceNumber={0}; Created={1}; Description={2}' -f
            $restorePoint.SequenceNumber,
            $createdText,
            $restorePoint.Description
        )

        try {
            Remove-RestorePointBySequenceNumber -SequenceNumber ([uint32]$restorePoint.SequenceNumber)
            $resultStatus = 'Deleted'
            Write-Log ('Deleted managed restore point sequence {0}.' -f $restorePoint.SequenceNumber) 'OK'
        }
        catch {
            $failure = $_.Exception.Message
            Write-Log ('Unable to delete managed restore point sequence {0}: {1}' -f $restorePoint.SequenceNumber, $failure) 'WARN'
        }

        [void]$script:RetentionResults.Add([pscustomobject]@{
            SequenceNumber = [uint32]$restorePoint.SequenceNumber
            Description    = [string]$restorePoint.Description
            CreationTime   = Convert-ToIsoUtc -Date $created
            Status         = $resultStatus
            Error          = $failure
        })
    }
}


function New-NativeSystemRestorePoint {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Description
    )

    Write-Log ('Attempting native SystemRestore.CreateRestorePoint fallback: {0}' -f $Description) 'INFO'

    $restoreClass = Get-WmiObject `
        -Namespace 'root\default' `
        -List `
        -Class 'SystemRestore' `
        -ErrorAction Stop

    if (-not $restoreClass) {
        throw 'The root\default:SystemRestore WMI class is not available.'
    }

    # EventType 100 = BEGIN_SYSTEM_CHANGE
    # RestorePointType 12 = MODIFY_SETTINGS
    try {
        $result = $restoreClass.CreateRestorePoint(
            $Description,
            12,
            100
        )

        $returnCode = [int]$result.ReturnValue
        Write-Log ('Native SystemRestore.CreateRestorePoint returned code {0}.' -f $returnCode) `
            $(if ($returnCode -eq 0) { 'OK' } else { 'WARN' })

        if ($returnCode -ne 0) {
            throw ('Native SystemRestore.CreateRestorePoint failed with return code {0}.' -f $returnCode)
        }

        return $true
    }
    catch {
        throw
    }
}

function New-VerifiedRestorePoint {
    param(
        [Parameter(Mandatory)][string]$Description,
        [Parameter(Mandatory)][int]$TimeoutMinutes
    )

    $startedAt = Get-Date
    $safeDescription = $Description.Trim()

    if ($safeDescription.Length -gt 256) {
        $safeDescription = $safeDescription.Substring(0, 256)
        Write-Log 'Restore-point description exceeded 256 characters and was truncated.' 'WARN'
    }

    $sequenceNumbersBefore = @(
        Get-AllRestorePoints | ForEach-Object { [uint32]$_.SequenceNumber }
    )

    $script:RestorePointCreationAttempted = $true
    Write-Log ('Creating restore point: {0}' -f $safeDescription)

    $creationSucceeded = $false
    $maxCreationAttempts = 2
    $retryDelaySeconds = 10
    $lastCreationError = $null
    $primaryCreationError = $null
    $fallbackCreationError = $null

    for ($attempt = 1; $attempt -le $maxCreationAttempts; $attempt++) {
        try {
            Write-Log ('Restore-point creation attempt {0} of {1} using Checkpoint-Computer.' -f $attempt, $maxCreationAttempts) 'INFO'

            Checkpoint-Computer `
                -Description $safeDescription `
                -RestorePointType MODIFY_SETTINGS `
                -ErrorAction Stop

            Write-Log 'Checkpoint-Computer completed without error.' 'OK'
            $creationSucceeded = $true
            break
        }
        catch {
            $lastCreationError = Get-RestoreExceptionText $_
            $primaryCreationError = $lastCreationError
            Write-Log ('Checkpoint-Computer attempt {0} failed: {1}' -f $attempt, $lastCreationError) 'WARN'

            $serviceDisabledCondition = (
                $lastCreationError -match 'service cannot be started because it is disabled' -or
                $lastCreationError -match 'does not have enabled devices associated with it' -or
                $lastCreationError -match 'ServiceDisabled' -or
                $lastCreationError -match '0x80070422'
            )

            if (-not $serviceDisabledCondition) {
                throw
            }

            # Try the lower-level WMI interface too. If System Restore is still
            # initializing, it can fail with the same underlying condition.
            try {
                $null = New-NativeSystemRestorePoint -Description $safeDescription
                Write-Log 'Native SystemRestore.CreateRestorePoint completed successfully.' 'OK'
                $creationSucceeded = $true
                break
            }
            catch {
                $fallbackCreationError = Get-RestoreExceptionText $_
                Write-Log ('Native fallback attempt {0} also failed: {1}' -f $attempt, $fallbackCreationError) 'WARN'
            }

            if ($attempt -lt $maxCreationAttempts) {
                Initialize-ShadowCopyServices
                Write-Log ('System Restore may still be initializing. Waiting {0} seconds before retrying...' -f $retryDelaySeconds) 'INFO'
                Start-Sleep -Seconds $retryDelaySeconds
            }
        }
    }

    if (-not $creationSucceeded) {
        Save-RestoreFailureDiagnostics -PrimaryError $primaryCreationError -FallbackError $fallbackCreationError
        throw ('Restore-point creation failed after {0} attempts. Primary error: {1}; Native fallback: {2}; Diagnostics: {3}' -f $maxCreationAttempts, $primaryCreationError, $fallbackCreationError, $script:RestoreDiagnosticsPath)
    }

    $deadline = (Get-Date).AddMinutes($TimeoutMinutes)

    do {
        Start-Sleep -Seconds 5
        $points = @(Get-AllRestorePoints)
        $candidate = $points |
            Where-Object {
                $sequenceNumbersBefore -notcontains [uint32]$_.SequenceNumber -and
                [string]$_.Description -eq $safeDescription
            } |
            Sort-Object -Property SequenceNumber -Descending |
            Select-Object -First 1

        if ($candidate) {
            $creationDate = Convert-RestorePointTime -CreationTime ([string]$candidate.CreationTime)

            if ($creationDate -and $creationDate -ge $startedAt.AddMinutes(-1)) {
                $script:RestorePointVerified = $true
                $script:CreatedRestorePoint = Convert-RestorePointRecord -RestorePoint $candidate

                Write-Log (
                    'Restore point verified: SequenceNumber={0}; Created={1}; Description={2}' -f
                    $candidate.SequenceNumber,
                    $creationDate.ToString('yyyy-MM-dd HH:mm:ss'),
                    $candidate.Description
                ) 'OK'

                return $candidate
            }
        }
    }
    while ((Get-Date) -lt $deadline)

    throw ('The restore point could not be verified within {0} minute(s).' -f $TimeoutMinutes)
}

function Write-JsonAtomically {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Json
    )

    $directory = Split-Path -Parent $Path
    Ensure-Directory -Path $directory

    $temporaryPath = '{0}.{1}.tmp' -f $Path, $RunId
    [System.IO.File]::WriteAllText($temporaryPath, $Json, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temporaryPath -Destination $Path -Force
}


function New-ObjectArrayForJson {
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    [object[]]$items = @(
        $InputObject |
        ForEach-Object { $_ }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function Write-Telemetry {
    param([AllowNull()]$WindowsIdentity)

    try {
        Ensure-Directory -Path $LogDirectory

        $runEnd = Get-Date
        $duration = [math]::Round(($runEnd - $RunStart).TotalSeconds, 3)

        $managedBefore = @($script:RestorePointsBefore | Where-Object { $_.Managed })
        $managedAfter = @($script:RestorePointsAfter | Where-Object { $_.Managed })
        $nonManagedBefore = @($script:RestorePointsBefore | Where-Object { -not $_.Managed })
        $nonManagedAfter = @($script:RestorePointsAfter | Where-Object { -not $_.Managed })

        $event = [ordered]@{
            '@timestamp' = (Get-Date).ToUniversalTime().ToString('o')
            EventType = 'maintenance.system_restore'
            ComputerName = $env:COMPUTERNAME
            Domain = if ($env:USERDNSDOMAIN) { $env:USERDNSDOMAIN } else { $env:USERDOMAIN }
            ScriptName = $ScriptName
            ScriptVersion = $ScriptVersion
            RunId = $RunId
            Status = $script:FinalStatus
            ExitCode = $script:FinalExitCode
            StartTime = Convert-ToIsoUtc -Date $RunStart
            EndTime = Convert-ToIsoUtc -Date $runEnd
            DurationSeconds = $duration
            WarningCount = $script:WarningCount
            ErrorCount = $script:ErrorCount
            FailureMessage = $script:FailureMessage
            FailureDiagnosticsPath = $script:RestoreDiagnosticsPath
            SetupMode = $script:SetupMode
            TextLogPath = $PublishedLogPath
            RunningAccount = [Security.Principal.WindowsIdentity]::GetCurrent().Name
            IsSystem = ([Security.Principal.WindowsIdentity]::GetCurrent().IsSystem)
            Windows = $WindowsIdentity
            RestorePointDescription = $RestorePointDescription
            VerificationTimeoutMinutes = $VerificationTimeoutMinutes
            MaxManagedRestorePoints = $MaxManagedRestorePoints
            SkipRetentionCleanup = [bool]$SkipRetentionCleanup
            RestoreProtection = [ordered]@{
                Drive = if ($WindowsIdentity) { '{0}\' -f ([string]$WindowsIdentity.SystemDrive).TrimEnd('\') } else { $null }
                EnableAttempted = $script:RestoreProtectionEnableAttempted
                EnableCommandSucceeded = $script:RestoreProtectionEnabled
            }
            CreationFrequency = [ordered]@{
                Before = $script:FrequencyBefore
                After = $script:FrequencyAfter
                Changed = $script:FrequencyChanged
                Verified = ($script:FrequencyAfter -eq 0)
            }
            ShadowCopyServices = New-ObjectArrayForJson -InputObject $script:ServiceResults
            RestorePointCreation = [ordered]@{
                Attempted = $script:RestorePointCreationAttempted
                Verified = $script:RestorePointVerified
                CreatedRestorePoint = $script:CreatedRestorePoint
            }
            RestorePointInventory = [ordered]@{
                TotalBefore = $script:RestorePointsBefore.Count
                TotalAfter = $script:RestorePointsAfter.Count
                ManagedBefore = $managedBefore.Count
                ManagedAfter = $managedAfter.Count
                NonManagedBefore = $nonManagedBefore.Count
                NonManagedAfter = $nonManagedAfter.Count
                RestorePointsBefore = New-ObjectArrayForJson -InputObject $script:RestorePointsBefore
                RestorePointsAfter = New-ObjectArrayForJson -InputObject $script:RestorePointsAfter
            }
            Retention = [ordered]@{
                CleanupSkipped = [bool]$SkipRetentionCleanup
                DeletedCount = @($script:RetentionResults | ForEach-Object { $_ } | Where-Object { $_.Status -eq 'Deleted' }).Count
                FailedCount = @($script:RetentionResults | ForEach-Object { $_ } | Where-Object { $_.Status -eq 'Failed' }).Count
                Results = New-ObjectArrayForJson -InputObject $script:RetentionResults
                NonManagedRestorePointsPreserved = $true
            }
        }

        try {
            Write-Log ('Elastic system-restore summary: Status={0}; ProtectionEnabled={1}; RestorePointVerified={2}; TotalBefore={3}; TotalAfter={4}; ManagedBefore={5}; ManagedAfter={6}; RetentionDeleted={7}; RetentionFailed={8}.' -f `
                $event.Status,
                $event.RestoreProtection.EnableCommandSucceeded,
                $event.RestorePointCreation.Verified,
                $event.RestorePointInventory.TotalBefore,
                $event.RestorePointInventory.TotalAfter,
                $event.RestorePointInventory.ManagedBefore,
                $event.RestorePointInventory.ManagedAfter,
                $event.Retention.DeletedCount,
                $event.Retention.FailedCount) 'INFO'
        }
        catch { }

        $prettyJson = $event | ConvertTo-Json -Depth 12
        $compactJson = $event | ConvertTo-Json -Depth 12 -Compress

        Write-JsonAtomically -Path $LatestTelemetryPath -Json $prettyJson
        Write-MaintenanceTelemetryLine -Path $TelemetryPath -JsonLine $compactJson
    }
    catch {
        Write-Warning ('Unable to write telemetry: {0}' -f $_.Exception.Message)
    }
}

$windowsIdentity = $null

try {
    Invoke-SelfElevation
    Ensure-Directory -Path $LogDirectory
    Write-Log ('===== System Restore script v{0} started; RunId={1} =====' -f $ScriptVersion, $RunId)
    Write-Log ('Active staged text log: {0}' -f $LogPath)
    Write-Log ('Completed text log publish path: {0}' -f $PublishedLogPath)

    if (-not (Test-IsAdministrator)) {
        throw 'Administrative privileges are required.'
    }

    $windowsIdentity = Get-WindowsIdentity

    if ($windowsIdentity.ProductType -ne 1) {
        throw 'System Restore checkpoints are supported on Windows client operating systems, not Windows Server.'
    }

    $script:SetupMode = Get-RestoreSetupMode
    if ($script:SetupMode.DeferRestorePoint) {
        $script:FinalStatus = 'SkippedSetupOrAuditMode'
        $script:FinalExitCode = 0
        Write-Log ('Restore-point creation deferred: AuditInProgress={0}; SystemSetupInProgress={1}; OOBEInProgress={2}. No protection/service changes or retention cleanup were performed. Run after deployment/OOBE.' -f `
            $script:SetupMode.AuditInProgress,$script:SetupMode.SystemSetupInProgress,$script:SetupMode.OOBEInProgress) 'INFO'
        exit 0
    }

    $osDrive = Get-OperatingSystemDrive -WindowsIdentity $windowsIdentity
    Write-Log ('Detected operating-system drive: {0}' -f $osDrive)

    $script:RestorePointsBefore = @(
        Get-AllRestorePoints | ForEach-Object { Convert-RestorePointRecord -RestorePoint $_ }
    )
    Write-RestorePointInventorySummary -Label 'before' -RestorePoints $script:RestorePointsBefore

    Test-SystemRestorePolicy
    Initialize-ShadowCopyServices
    Enable-SystemRestoreProtection -Drive $osDrive -InitializationWaitSeconds 20
    Set-RestorePointCreationFrequency

    try {
        $systemRestoreClass = Get-WmiObject -Namespace 'root\default' -List -Class 'SystemRestore' -ErrorAction Stop
        if ($systemRestoreClass) {
            Write-Log 'SystemRestore WMI provider is available.' 'OK'
        }
    }
    catch {
        Write-Log ('SystemRestore WMI provider pre-check failed: {0}' -f $_.Exception.Message) 'WARN'
    }


    [void](New-VerifiedRestorePoint `
        -Description $RestorePointDescription `
        -TimeoutMinutes $VerificationTimeoutMinutes)

    if ($SkipRetentionCleanup) {
        Write-Log 'Managed restore-point retention cleanup was skipped by parameter.' 'WARN'
    }
    else {
        Remove-ObsoleteManagedRestorePoints `
            -ManagedDescription $RestorePointDescription `
            -KeepCount $MaxManagedRestorePoints
    }

    $script:RestorePointsAfter = @(
        Get-AllRestorePoints | ForEach-Object { Convert-RestorePointRecord -RestorePoint $_ }
    )
    Write-RestorePointInventorySummary -Label 'after' -RestorePoints $script:RestorePointsAfter

    $retentionFailures = @($script:RetentionResults | ForEach-Object { $_ } | Where-Object { $_.Status -eq 'Failed' }).Count
    if ($retentionFailures -gt 0 -or $script:WarningCount -gt 0) {
        $script:FinalStatus = 'SuccessWithWarnings'
    }
    else {
        $script:FinalStatus = 'Success'
    }

    $script:FinalExitCode = 0
    Write-Log 'System Restore is enabled and the new restore point was created and verified.' 'OK'
    Write-Log ('===== System Restore script completed with status {0} =====' -f $script:FinalStatus) 'OK'
}
catch {
    $script:FailureMessage = $_.Exception.Message
    $script:FinalStatus = 'Failed'
    $script:FinalExitCode = 1
    Write-Log ('System Restore operation failed: {0}' -f $script:FailureMessage) 'ERROR'
    Write-Log '===== System Restore script completed with errors =====' 'ERROR'
}
finally {
    if ($script:RestorePointsAfter.Count -eq 0) {
        $script:RestorePointsAfter = @(
            Get-AllRestorePoints | ForEach-Object { Convert-RestorePointRecord -RestorePoint $_ }
        )
    }

    if (-not $windowsIdentity) {
        try { $windowsIdentity = Get-WindowsIdentity } catch { $windowsIdentity = $null }
    }

    try {
        Write-Telemetry -WindowsIdentity $windowsIdentity
    }
    catch {
        Write-Log ('Telemetry write failed: {0}' -f $_.Exception.Message) 'ERROR'
        if ($script:FinalExitCode -eq 0) {
            $script:FinalStatus = 'TelemetryFailure'
            $script:FinalExitCode = 4
        }
    }

    # Final append before the completed immutable text log enters C:\Logs.
    Write-Log ('Finalizing {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}' -f `
        $ScriptName,
        $script:FinalStatus,
        $script:FinalExitCode,
        $script:WarningCount,
        $script:ErrorCount) $(if ($script:FinalExitCode -eq 0) { 'OK' } else { 'ERROR' })

    if ($null -ne $LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 12 text log for Elastic: {0}" -f $PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 12 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $script:FinalExitCode
'@
    }
    PrinterAndPaperCut = [ordered]@{
        FileName = '11_Install_SharpDriver_And_PaperCut.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
<#
.SYNOPSIS
    Installs and maintains the SHARP printer driver, PaperCut Print Deploy client,
    and ExampleQueue shared printer connection.

.DESCRIPTION
    Performs idempotent before/after validation of the SHARP driver, PaperCut
    client, and shared printer connection. Driver package deployment is based on
    a deterministic SHA-256 fingerprint. Structured telemetry is written for
    Elastic ingestion while preserving a readable operational log.

.VERSION
    1.2.10

.DATE
    2026-12-15

.CHANGELOG
    1.2.10
    - Read only relevant PaperCut values and report the failing function and line.
    1.2.9
    - Checks the Printer registry value on GUID-keyed machine connections.

    1.2.8
    - Fixes empty process-result telemetry so Processes serializes as [] instead of [null].
    - Corrects Windows 11 product-name reporting on builds 22000+ when the legacy registry ProductName still reports Windows 10.
    - Preserves all v1.2.7 Elastic mapping-safety changes and printer/PaperCut compliance telemetry.

    1.2.7
    - Normalizes reboot-reason collections as true JSON string arrays for stable Elastic mappings.
    - Renames reboot reason fields to ReasonNamesBefore/ReasonNamesAfter to avoid collisions with older generic reboot fields.
    - Normalizes process-result telemetry as a true JSON array when empty.
    - Preserves the existing maintenance.printerDeployment namespace and all v1.2.6 compliance/remediation fields.

    1.2.6
    - Replaced mapping-conflicting ChangedComponents telemetry with stable boolean Changes.Driver/PaperCut/PrinterConnection fields.
    - Preserves all v1.2.5 remediation and before/after telemetry.

    1.2.5
    - Preserves immutable pre-remediation snapshots for SHARP, PaperCut, and printer connection telemetry.
    - Adds explicit remediation Required/Attempted/Succeeded/ExitCode/FailureMessage fields.
    - InstallRequired and InstalledThisRun are calculated from immutable before/after snapshots at telemetry time.

    1.2.4
    - Fixed strict-mode failure when Win32_PrinterDriver does not expose DriverVersion.
    - Printer-driver version collection now safely checks Version/DriverVersion and the actual driver file version.

    1.2.3
    - Added explicit DriverInstallRequired/DriverInstalledThisRun and PaperCutInstallRequired/PaperCutInstalledThisRun telemetry.
    - Added retry/fallback SHARP printer-driver verification after Add-PrinterDriver.
    - Normalized generic-list telemetry collections for Windows PowerShell 5.1.

    1.2.2
    - Added Maintenance.Framework v2.4 staged text logging.
    - Completed text logs are published into C:\Logs only after telemetry finishes.
    - Previous script 11 text logs are archived under C:\Logs\Old Logs.

    1.2.1
    - Added Elastic-friendly computer and normalized severity fields to text logs.
    - Added readable before/after SHARP driver, PaperCut, and printer summaries.
    - Added detailed installed printer-driver version and file metadata.
    - Added PaperCut source-MSI product metadata when the package is available.

    1.2.0
    - Added common maintenance execution telemetry and latest-state JSON.
    - Added before/after compliance verification for driver, PaperCut, and printer.
    - Added external-process timeouts and captured exit codes/durations.
    - Reordered source validation so an unavailable share does not block unrelated
      validation when the corresponding component is already compliant.
    - Added PaperCut post-install verification and MSI product details.
    - Added driver package, printer connection, reboot, and Windows build telemetry.
    - Added meaningful final statuses and exit codes.
    - Added atomic deployment-state writes and damaged-state backup handling.

.NOTES
    Designed for elevated 64-bit Windows PowerShell 5.1 and SYSTEM scheduled tasks.
#>

[CmdletBinding()]
param(
    [ValidateRange(60, 7200)]
    [int]$DriverInstallTimeoutSeconds = 900,

    [ValidateRange(60, 7200)]
    [int]$PaperCutInstallTimeoutSeconds = 900,

    [ValidateRange(1, 120)]
    [int]$PrinterVerificationDelaySeconds = 5
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

# =========================
# Configuration
# =========================
$ScriptName = '11_Install_SharpDriver_And_PaperCut.ps1'
$ScriptVersion = '1.2.10'
$DriverSourcePath = '\\PRINT-SERVER\Printer Drivers\MFP\win\SH_D31_PCL6_PS_2410a_EnglishUS_64bit'
$PrinterDriverName = 'Sharp BP-70C31 PCL6'
$PaperCutMsiPath = '\\PRINT-SERVER\Print Deploy Clients\win\pc-print-deploy-client[192.0.2.44].msi'
$PrinterSharePath = '\\PRINT-SERVER\ExampleQueue'
$LocalDriverStage = 'C:\ProgramData\Compton\Drivers\Sharp'
$StateDirectory = 'C:\ProgramData\Compton\State'
$StatePath = Join-Path $StateDirectory 'SharpDriver-PaperCut-State.json'
$LogDirectory = 'C:\Logs'
$LogPath = $null
$PublishedLogPath = $null
$LogSession = $null
$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$LatestTelemetryPath = Join-Path $LogDirectory '11_Install_SharpDriver_And_PaperCut.latest.json'

$script:RunId = [guid]::NewGuid().Guid
$script:StartTime = Get-Date
$script:WarningCount = 0
$script:ErrorCount = 0
$script:RebootRequired = $false
$script:FailureMessage = $null
$script:ChangedComponents = New-Object System.Collections.Generic.List[string]
$script:ProcessResults = New-Object System.Collections.Generic.List[object]
$script:DriverInstallRequired = $false
$script:DriverInstalledThisRun = $false
$script:PaperCutInstallRequired = $false
$script:PaperCutInstalledThisRun = $false
$script:DriverRemediationAttempted = $false
$script:DriverRemediationSucceeded = $false
$script:DriverRemediationExitCode = $null
$script:DriverRemediationFailureMessage = $null
$script:PaperCutRemediationAttempted = $false
$script:PaperCutRemediationSucceeded = $false
$script:PaperCutRemediationExitCode = $null
$script:PaperCutRemediationFailureMessage = $null



# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 11 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        'Install-SharpDriver-And-PaperCut.log',
        '11_Install_SharpDriver_And_PaperCut.log',
        '*-11_Install_SharpDriver_And_PaperCut-*.log'
    ) | Out-Null

$LogSession = New-MaintenanceStagedLog `
    -ScriptName $ScriptName `
    -LogRoot $LogDirectory `
    -StagingRoot $MaintenanceConfig.LogStagingRoot `
    -ComputerName $env:COMPUTERNAME `
    -Timestamp $script:StartTime

$LogPath = [string]$LogSession.WorkingPath
$PublishedLogPath = [string]$LogSession.PublishedPath

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','ACTION','WARN','ERROR','SUCCESS')][string]$Level = 'INFO'
    )
    if ($Level -eq 'WARN') { $script:WarningCount++ }
    if ($Level -eq 'ERROR') { $script:ErrorCount++ }
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $normalizedLevel = if ($Level -eq 'WARN') { 'WARNING' } else { $Level }
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $computerName, $normalizedLevel, $Message
    $color = switch ($Level) {
        'ACTION' { 'Yellow' }
        'SUCCESS' { 'Green' }
        'WARN' { 'DarkYellow' }
        'ERROR' { 'Red' }
        default { 'White' }
    }
    Write-Host $line -ForegroundColor $color
    try {
        $activeLogDirectory = Split-Path -Parent $LogPath
        if (-not (Test-Path -LiteralPath $activeLogDirectory -PathType Container)) {
            New-Item -Path $activeLogDirectory -ItemType Directory -Force | Out-Null
        }
        Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
    }
    catch { }
}

function Write-Banner {
    $border = '=' * 72
    Write-Host ''
    Write-Host $border -ForegroundColor Cyan
    Write-Host '     SHARP Driver and PaperCut Print Deploy Maintenance' -ForegroundColor Cyan
    Write-Host $border -ForegroundColor Cyan
    Write-Host ''
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-IsSystemAccount {
    try { return ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -eq 'S-1-5-18') }
    catch { return $false }
}

function Get-WindowsInfo {
    try {
        $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop

        $productName = [string]$cv.ProductName
        $currentBuild = [string]$cv.CurrentBuild
        $buildNumber = 0
        [void][int]::TryParse($currentBuild, [ref]$buildNumber)

        # Windows 11 can retain a legacy "Windows 10" ProductName in this registry key.
        # Build 22000 and later are Windows 11 client builds, so normalize the display name.
        if ($buildNumber -ge 22000 -and $productName -match '^Windows 10') {
            $productName = $productName -replace '^Windows 10', 'Windows 11'
        }

        [ordered]@{
            ProductName = $productName
            EditionID = [string]$cv.EditionID
            DisplayVersion = [string]$cv.DisplayVersion
            CurrentBuild = $currentBuild
            UBR = [int]$cv.UBR
            FullBuild = '{0}.{1}' -f $currentBuild, $cv.UBR
        }
    }
    catch { [ordered]@{} }
}

function Get-PendingRebootState {
    $reasons = New-Object System.Collections.Generic.List[string]
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $reasons.Add('ComponentBasedServicing') }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $reasons.Add('WindowsUpdate') }
    try {
        $session = Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction Stop
        if ($session.PendingFileRenameOperations) { $reasons.Add('PendingFileRenameOperations') }
    } catch { }
    [pscustomobject]@{ Pending = ($reasons.Count -gt 0); Reasons = @($reasons) }
}

function Invoke-ExternalProcess {
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [int[]]$SuccessExitCodes = @(0),
        [ValidateRange(1,7200)][int]$TimeoutSeconds = 900,
        [Parameter(Mandatory)][string]$Operation
    )
    Write-Log ("Running {0}: {1} {2}" -f $Operation, $FilePath, ($ArgumentList -join ' ')) 'ACTION'
    $started = Get-Date
    $process = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -PassThru -WindowStyle Hidden
    $completed = $process.WaitForExit($TimeoutSeconds * 1000)
    if (-not $completed) {
        try { $process.Kill() } catch { }
        $duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 2)
        $result = [pscustomobject]@{ Operation=$Operation; FilePath=$FilePath; ExitCode=$null; DurationSeconds=$duration; TimedOut=$true; Succeeded=$false }
        $script:ProcessResults.Add($result)
        throw "$Operation timed out after $TimeoutSeconds seconds."
    }
    $process.Refresh()
    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 2)
    $exitCode = [int]$process.ExitCode
    $succeeded = ($exitCode -in $SuccessExitCodes)
    $result = [pscustomobject]@{ Operation=$Operation; FilePath=$FilePath; ExitCode=$exitCode; DurationSeconds=$duration; TimedOut=$false; Succeeded=$succeeded }
    $script:ProcessResults.Add($result)
    Write-Log ("{0} exit code: {1}; duration: {2}s" -f $Operation, $exitCode, $duration)
    if (-not $succeeded) { throw "$Operation failed with exit code $exitCode." }
    return $exitCode
}

function Get-PrinterInfFiles {
    param([Parameter(Mandatory)][string]$Path)
    $allInfFiles = @(Get-ChildItem -LiteralPath $Path -Filter '*.inf' -File -Recurse -ErrorAction Stop)
    if ($allInfFiles.Count -eq 0) { throw "No INF files were found under: $Path" }
    $printerInfFiles = foreach ($inf in $allInfFiles) {
        $content = Get-Content -LiteralPath $inf.FullName -ErrorAction SilentlyContinue
        if ($content -match '^\s*Class\s*=\s*Printer\s*$') { $inf }
    }
    if (@($printerInfFiles).Count -gt 0) { return @($printerInfFiles) }
    Write-Log 'No INF explicitly declared Class=Printer; all INF files will be staged.' 'WARN'
    return $allInfFiles
}

function Get-DriverPackageFingerprint {
    param([Parameter(Mandatory)][string]$Path)
    $files = @(Get-ChildItem -LiteralPath $Path -File -Recurse -ErrorAction Stop | Sort-Object FullName)
    if ($files.Count -eq 0) { throw "No files were found in the driver source package: $Path" }
    $root = $Path.TrimEnd('\')
    $manifestLines = foreach ($file in $files) {
        $relativePath = $file.FullName.Substring($root.Length).TrimStart('\')
        $hash = Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop
        '{0}|{1}|{2}' -f $relativePath.ToLowerInvariant(), $file.Length, $hash.Hash
    }
    $sha256 = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes(($manifestLines -join "`n"))
        return ([BitConverter]::ToString($sha256.ComputeHash($bytes))).Replace('-','')
    }
    finally { $sha256.Dispose() }
}

function Get-DeploymentState {
    if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) { return $null }
    try { return (Get-Content -LiteralPath $StatePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop) }
    catch {
        $backup = "$StatePath.corrupt.$(Get-Date -Format 'yyyyMMddHHmmss')"
        try { Move-Item -LiteralPath $StatePath -Destination $backup -Force -ErrorAction Stop } catch { }
        Write-Log "Deployment state was invalid and has been backed up: $backup" 'WARN'
        return $null
    }
}

function Save-DeploymentState {
    param([Parameter(Mandatory)][string]$Fingerprint)
    New-Item -Path $StateDirectory -ItemType Directory -Force | Out-Null
    $state = [ordered]@{
        DriverName=$PrinterDriverName
        SourcePath=$DriverSourcePath
        SourceFingerprintSHA256=$Fingerprint
        LastSuccessfulUpdate=(Get-Date).ToUniversalTime().ToString('o')
        ComputerName=$env:COMPUTERNAME
        ScriptVersion=$ScriptVersion
    }
    $temp = "$StatePath.tmp"
    $state | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $temp -Encoding UTF8 -Force
    Move-Item -LiteralPath $temp -Destination $StatePath -Force
}

function Convert-PrinterDriverVersion {
    param($DriverVersion)

    if ($null -eq $DriverVersion) { return $null }
    try {
        $value = [uint64]$DriverVersion
        return '{0}.{1}.{2}.{3}' -f `
            (($value -shr 48) -band 0xFFFF), `
            (($value -shr 32) -band 0xFFFF), `
            (($value -shr 16) -band 0xFFFF), `
            ($value -band 0xFFFF)
    }
    catch { return [string]$DriverVersion }
}

function Get-SafePropertyValue {
    [CmdletBinding()]
    param(
        [AllowNull()]$InputObject,
        [Parameter(Mandatory)][string[]]$PropertyNames
    )

    if ($null -eq $InputObject) {
        return $null
    }

    foreach ($propertyName in $PropertyNames) {
        $property = $InputObject.PSObject.Properties[$propertyName]
        if ($null -ne $property) {
            try {
                $value = $property.Value
                if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace([string]$value)) {
                    return $value
                }
            }
            catch { }
        }
    }

    return $null
}

function Get-InstalledPrinterDriverState {
    [CmdletBinding()]
    param(
        [int]$RetryCount = 1,
        [int]$RetryDelaySeconds = 0
    )

    $driver = $null
    $cimDriver = $null

    for ($attempt = 1; $attempt -le $RetryCount; $attempt++) {
        try {
            $driver = Get-PrinterDriver -Name $PrinterDriverName -ErrorAction SilentlyContinue

            if (-not $driver) {
                # Some SHARP packages register a slightly different display name.
                # Fall back to a constrained BP-70C31/PCL6 match rather than
                # declaring the deployment failed immediately.
                $driver = Get-PrinterDriver -ErrorAction SilentlyContinue |
                    Where-Object {
                        $_.Name -match '(?i)\bBP-70C31\b' -and
                        $_.Name -match '(?i)\bPCL6\b'
                    } |
                    Select-Object -First 1
            }

            $cimDriver = Get-CimInstance -ClassName Win32_PrinterDriver -ErrorAction SilentlyContinue |
                Where-Object {
                    $_.Name -eq $PrinterDriverName -or
                    $_.Name -like "$PrinterDriverName,*" -or
                    ($_.Name -match '(?i)\bBP-70C31\b' -and $_.Name -match '(?i)\bPCL6\b')
                } |
                Select-Object -First 1

            if ($driver -or $cimDriver) {
                break
            }
        }
        catch {
            # Retry below.
        }

        if ($attempt -lt $RetryCount -and $RetryDelaySeconds -gt 0) {
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }

    if (-not $driver -and -not $cimDriver) {
        return [pscustomobject][ordered]@{
            Installed        = $false
            Name             = $PrinterDriverName
            Manufacturer     = $null
            Version          = $null
            DriverVersionRaw = $null
            InfPath          = $null
            DriverPath       = $null
            ConfigFile       = $null
            DataFile         = $null
            MajorVersion     = $null
        }
    }

    $cimDriverPath = Get-SafePropertyValue -InputObject $cimDriver -PropertyNames @('DriverPath')
    $cimVersionRaw = Get-SafePropertyValue -InputObject $cimDriver -PropertyNames @('DriverVersion','Version')
    $driverFileVersion = $null

    if ($cimDriverPath -and (Test-Path -LiteralPath ([string]$cimDriverPath) -PathType Leaf)) {
        try {
            $driverFileVersion = [Diagnostics.FileVersionInfo]::GetVersionInfo([string]$cimDriverPath).FileVersion
        }
        catch { }
    }

    $driverName = Get-SafePropertyValue -InputObject $driver -PropertyNames @('Name')
    $cimName = Get-SafePropertyValue -InputObject $cimDriver -PropertyNames @('Name')
    $manufacturer = Get-SafePropertyValue -InputObject $driver -PropertyNames @('Manufacturer','ProviderName')
    $infPath = Get-SafePropertyValue -InputObject $driver -PropertyNames @('InfPath','InfName')
    $majorVersion = Get-SafePropertyValue -InputObject $driver -PropertyNames @('MajorVersion')
    $configFile = Get-SafePropertyValue -InputObject $cimDriver -PropertyNames @('ConfigFile')
    $dataFile = Get-SafePropertyValue -InputObject $cimDriver -PropertyNames @('DataFile')

    $normalizedVersion = $null
    if ($driverFileVersion) {
        $normalizedVersion = [string]$driverFileVersion
    }
    elseif ($null -ne $cimVersionRaw) {
        # Win32_PrinterDriver commonly exposes Version rather than DriverVersion.
        # If it is a large packed integer, decode it; otherwise retain the string.
        try {
            $numericVersion = [uint64]$cimVersionRaw
            if ($numericVersion -gt 65535) {
                $normalizedVersion = Convert-PrinterDriverVersion -DriverVersion $numericVersion
            }
            else {
                $normalizedVersion = [string]$cimVersionRaw
            }
        }
        catch {
            $normalizedVersion = [string]$cimVersionRaw
        }
    }

    [pscustomobject][ordered]@{
        Installed        = $true
        Name             = if ($driverName) { [string]$driverName } elseif ($cimName) { [string]$cimName } else { $PrinterDriverName }
        Manufacturer     = if ($manufacturer) { [string]$manufacturer } else { $null }
        Version          = $normalizedVersion
        DriverVersionRaw = if ($null -ne $cimVersionRaw) { [string]$cimVersionRaw } else { $null }
        InfPath          = if ($infPath) { [string]$infPath } else { $null }
        DriverPath       = if ($cimDriverPath) { [string]$cimDriverPath } else { $null }
        ConfigFile       = if ($configFile) { [string]$configFile } else { $null }
        DataFile         = if ($dataFile) { [string]$dataFile } else { $null }
        MajorVersion     = $majorVersion
    }
}


function Get-MsiPackageInfo {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $installer = New-Object -ComObject WindowsInstaller.Installer
        $database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
        $properties = [ordered]@{}
        foreach ($propertyName in @('ProductName','ProductVersion','ProductCode','Manufacturer')) {
            $query = "SELECT `Value` FROM `Property` WHERE `Property`='$propertyName'"
            $view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($query))
            $view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null) | Out-Null
            $record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)
            $properties[$propertyName] = if ($record) { [string]$record.StringData(1) } else { $null }
            $view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null) | Out-Null
        }
        return [pscustomobject]$properties
    }
    catch {
        Write-Log "Could not read PaperCut MSI metadata: $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Write-DeploymentStateSummary {
    param(
        [Parameter(Mandatory)][string]$Label,
        $Driver,
        $PaperCut,
        $Printer
    )

    Write-Log ("Driver {0}: Installed={1}; Name={2}; Version={3}; Manufacturer={4}; INF={5}." -f `
        $Label, $Driver.Installed, $Driver.Name, $Driver.Version, $Driver.Manufacturer, $Driver.InfPath)
    Write-Log ("PaperCut {0}: Installed={1}; Name={2}; Version={3}; ProductCode={4}; InstallLocation={5}." -f `
        $Label, $PaperCut.Installed, $PaperCut.DisplayName, $PaperCut.DisplayVersion, $PaperCut.ProductCode, $PaperCut.InstallLocation)
    Write-Log ("Printer connection {0}: Connected={1}; Scope={2}; Share={3}." -f `
        $Label, $Printer.Connected, $Printer.Scope, $Printer.Name)
}

function Get-LabUninstallRecord {
    param([string[]]$Roots, [string]$Pattern, [string[]]$Fields)
    foreach ($root in $Roots) {
        $path = $root.Substring(6, $root.Length - 8)
        $baseKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($path)
        if ($null -eq $baseKey) { continue }
        try {
            foreach ($child in $baseKey.GetSubKeyNames()) {
                $key = $baseKey.OpenSubKey($child)
                if ($null -eq $key) { continue }
                try {
                    $field = 'DisplayName'
                    $name = $key.GetValue($field)
                    if ($null -ne $name -and $name -isnot [string]) {
                        throw 'Invalid display name type'
                    }
                    if ($name -notmatch $Pattern -and $child -notmatch $Pattern) { continue }
                    $row = [ordered]@{ PSChildName=$child; DisplayName=$name }
                    foreach ($field in $Fields) {
                        $value = $key.GetValue($field)
                        if ($value -is [array]) { throw 'Unexpected array' }
                        $row[$field] = $value
                    }
                    [pscustomobject]$row
                }
                catch {
                    throw "Cannot safely inventory HKLM\$path\$child ($field) [$($_.Exception.GetType().Name)]"
                }
                finally { $key.Dispose() }
            }
        }
        finally { $baseKey.Dispose() }
    }
}

function Get-PaperCutProduct {
    $roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
    $product = Get-LabUninstallRecord -Roots $roots -Pattern 'PaperCut.*Print Deploy|Print Deploy Client' -Fields 'DisplayVersion','InstallLocation' | Where-Object {
        $p = $_.PSObject.Properties['DisplayName']
        $null -ne $p -and -not [string]::IsNullOrWhiteSpace([string]$p.Value) -and [string]$p.Value -match 'PaperCut.*Print Deploy|Print Deploy Client'
    } | Select-Object -First 1
    if (-not $product) { return [pscustomobject]@{ Installed=$false; DisplayName=$null; DisplayVersion=$null; ProductCode=$null; InstallLocation=$null } }
    $version = $product.PSObject.Properties['DisplayVersion']
    [pscustomobject]@{
        Installed=$true
        DisplayName=[string]$product.DisplayName
        DisplayVersion=if ($version) { [string]$version.Value } else { $null }
        ProductCode=[string]$product.PSChildName
        InstallLocation=[string]$product.InstallLocation
    }
}

function Test-PerMachinePrinterConnection {
    param([Parameter(Mandatory)][string]$ConnectionPath)
    $connectionsPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Print\Connections'
    if (-not (Test-Path -LiteralPath $connectionsPath)) { return $false }
    $parts = $ConnectionPath.TrimStart('\') -split '\\',2
    if ($parts.Count -ne 2) { return $false }
    $expected = ',,' + $parts[0] + ',' + $parts[1]
    foreach ($key in (Get-ChildItem -LiteralPath $connectionsPath -ErrorAction Stop)) {
        if ($key.PSChildName -ieq $expected -or $key.GetValue('Printer') -ieq $ConnectionPath) {
            return $true
        }
    }
    return $false
}

function Get-PrinterConnectionState {
    param([Parameter(Mandatory)][string]$ConnectionPath)
    if (Test-IsSystemAccount) {
        return [pscustomobject]@{ Scope='PerMachine'; Connected=(Test-PerMachinePrinterConnection -ConnectionPath $ConnectionPath); Name=$ConnectionPath }
    }
    $parts = $ConnectionPath.TrimStart('\') -split '\\',2
    $server = if ($parts.Count -eq 2) { $parts[0] } else { $null }
    $share = if ($parts.Count -eq 2) { $parts[1] } else { $null }
    $existing = Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $ConnectionPath -or ($_.ComputerName -ieq $server -and $_.ShareName -ieq $share) } | Select-Object -First 1
    [pscustomobject]@{ Scope='CurrentUser'; Connected=($null -ne $existing); Name=$ConnectionPath }
}

function Ensure-SharedPrinterConnection {
    param([Parameter(Mandatory)][string]$ConnectionPath)
    $before = Get-PrinterConnectionState -ConnectionPath $ConnectionPath
    if ($before.Connected) {
        Write-Log "Printer connection is already configured: $ConnectionPath" 'SUCCESS'
        return $before
    }
    if (Test-IsSystemAccount) {
        Invoke-ExternalProcess -FilePath "$env:SystemRoot\System32\rundll32.exe" -ArgumentList @('printui.dll,PrintUIEntry','/ga',"/n`"$ConnectionPath`"") -SuccessExitCodes @(0) -TimeoutSeconds 120 -Operation 'Create per-machine printer connection' | Out-Null
    }
    else {
        try { Add-Printer -ConnectionName $ConnectionPath -ErrorAction Stop }
        catch {
            Write-Log "Add-Printer failed; using PrintUIEntry fallback. $($_.Exception.Message)" 'WARN'
            Invoke-ExternalProcess -FilePath "$env:SystemRoot\System32\rundll32.exe" -ArgumentList @('printui.dll,PrintUIEntry','/in',"/n`"$ConnectionPath`"") -SuccessExitCodes @(0) -TimeoutSeconds 120 -Operation 'Create current-user printer connection' | Out-Null
        }
    }
    Start-Sleep -Seconds $PrinterVerificationDelaySeconds
    $after = Get-PrinterConnectionState -ConnectionPath $ConnectionPath
    if (-not $after.Connected) { throw "Printer connection could not be verified: $ConnectionPath" }
    $script:ChangedComponents.Add('PrinterConnection')
    Write-Log "Printer connection created successfully: $ConnectionPath" 'SUCCESS'
    return $after
}

function Copy-TelemetrySnapshot {
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    if ($null -eq $InputObject) {
        return $null
    }

    # JSON round-trip deliberately creates a detached snapshot so later
    # remediation-state changes cannot alter the original "Before" object.
    return ($InputObject | ConvertTo-Json -Depth 10 | ConvertFrom-Json)
}

function Convert-ListToArray {
    [CmdletBinding()]
    param([AllowNull()]$InputObject)

    if ($null -eq $InputObject) {
        return @()
    }

    $result = @()
    foreach ($item in $InputObject) {
        $result += $item
    }

    return @($result)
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
        ForEach-Object { $_ }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function Write-Telemetry {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode,
        [Parameter(Mandatory)]$DriverBefore,
        [Parameter(Mandatory)]$DriverAfter,
        [Parameter(Mandatory)]$PaperCutBefore,
        [Parameter(Mandatory)]$PaperCutAfter,
        [Parameter(Mandatory)]$PrinterBefore,
        [Parameter(Mandatory)]$PrinterAfter,
        $DriverSourceAvailable,
        $PaperCutSourceAvailable,
        $SourceFingerprint,
        $StoredFingerprint,
        $PaperCutSourceMsiInfo,
        [Parameter(Mandatory)]$PendingRebootBefore,
        [Parameter(Mandatory)]$PendingRebootAfter
    )
    $end = Get-Date

    $driverWasMissing = -not [bool]$DriverBefore.Installed
    $driverIsInstalled = [bool]$DriverAfter.Installed
    $paperCutWasMissing = -not [bool]$PaperCutBefore.Installed
    $paperCutIsInstalled = [bool]$PaperCutAfter.Installed

    # Derive these reporting fields from the preserved snapshots instead of
    # trusting mutable run flags.
    $driverInstallRequired = $driverWasMissing
    $driverInstalledThisRun = ($driverWasMissing -and $driverIsInstalled -and $script:DriverRemediationAttempted)
    $paperCutInstallRequired = $paperCutWasMissing
    $paperCutInstalledThisRun = ($paperCutWasMissing -and $paperCutIsInstalled -and $script:PaperCutRemediationAttempted)

    $event = [ordered]@{
        event = [ordered]@{ kind='event'; category=@('configuration','package'); type=@('info'); action='maintenance.execution'; outcome=if ($ExitCode -eq 0 -or $ExitCode -eq 3010) {'success'} else {'failure'} }
        maintenance = [ordered]@{
            execution = [ordered]@{
                ComputerName=$env:COMPUTERNAME
                Domain=$env:USERDOMAIN
                ScriptName=$ScriptName
                ScriptVersion=$ScriptVersion
                RunID=$script:RunId
                Status=$Status
                ExitCode=$ExitCode
                StartTime=$script:StartTime.ToUniversalTime().ToString('o')
                EndTime=$end.ToUniversalTime().ToString('o')
                DurationSeconds=[math]::Round(($end-$script:StartTime).TotalSeconds,2)
                WarningCount=$script:WarningCount
                ErrorCount=$script:ErrorCount
                FailureMessage=$script:FailureMessage
                TextLogPath=$PublishedLogPath
                RunAsSystem=(Test-IsSystemAccount)
                UserName=[Security.Principal.WindowsIdentity]::GetCurrent().Name
            }
            printerDeployment = [ordered]@{
                OverallCompliant=($DriverAfter.Installed -and $PaperCutAfter.Installed -and $PrinterAfter.Connected)
                Changes=[ordered]@{
                Driver=[bool]($script:ChangedComponents -contains 'PrinterDriver')
                PaperCut=[bool]($script:ChangedComponents -contains 'PaperCut')
                PrinterConnection=[bool]($script:ChangedComponents -contains 'PrinterConnection')
            }
                Driver=[ordered]@{
                    Name=$PrinterDriverName
                    InstallRequired=[bool]$driverInstallRequired
                    InstalledThisRun=[bool]$driverInstalledThisRun
                    Before=$DriverBefore
                    After=$DriverAfter
                    Remediation=[ordered]@{
                        Required=[bool]$driverInstallRequired
                        Attempted=[bool]$script:DriverRemediationAttempted
                        Succeeded=[bool]$script:DriverRemediationSucceeded
                        ExitCode=$script:DriverRemediationExitCode
                        FailureMessage=$script:DriverRemediationFailureMessage
                    }
                    SourceAvailable=$DriverSourceAvailable
                    SourcePath=$DriverSourcePath
                    SourceFingerprintSHA256=$SourceFingerprint
                    StoredFingerprintSHA256=$StoredFingerprint
                    StatePath=$StatePath
                }
                PaperCut=[ordered]@{
                    InstallRequired=[bool]$paperCutInstallRequired
                    InstalledThisRun=[bool]$paperCutInstalledThisRun
                    Before=$PaperCutBefore
                    After=$PaperCutAfter
                    Remediation=[ordered]@{
                        Required=[bool]$paperCutInstallRequired
                        Attempted=[bool]$script:PaperCutRemediationAttempted
                        Succeeded=[bool]$script:PaperCutRemediationSucceeded
                        ExitCode=$script:PaperCutRemediationExitCode
                        FailureMessage=$script:PaperCutRemediationFailureMessage
                    }
                    SourceAvailable=$PaperCutSourceAvailable
                    MsiPath=$PaperCutMsiPath
                    SourceMsi=$PaperCutSourceMsiInfo
                }
                PrinterConnection=[ordered]@{ SharePath=$PrinterSharePath; Before=$PrinterBefore; After=$PrinterAfter }
                Processes=if ($script:ProcessResults.Count -gt 0) {
                    [object[]]@($script:ProcessResults.ToArray())
                }
                else {
                    [object[]]@()
                }
                Reboot=[ordered]@{
                    Required=[bool]$script:RebootRequired
                    PendingBefore=[bool]$PendingRebootBefore.Pending
                    ReasonNamesBefore=(New-StringArrayForJson -InputObject $PendingRebootBefore.Reasons)
                    PendingAfter=[bool]$PendingRebootAfter.Pending
                    ReasonNamesAfter=(New-StringArrayForJson -InputObject $PendingRebootAfter.Reasons)
                }
                Windows=(Get-WindowsInfo)
            }
        }
        '@timestamp'=$end.ToUniversalTime().ToString('o')
    }
    New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
    try {
        $pd = $event.maintenance.printerDeployment
        Write-Log ("Elastic printer-deployment summary: OverallCompliant={0}; DriverChanged={1}; PaperCutChanged={2}; PrinterChanged={3}; RebootRequired={4}; RebootReasonsBefore={5}; RebootReasonsAfter={6}" -f `
            $pd.OverallCompliant,
            $pd.Changes.Driver,
            $pd.Changes.PaperCut,
            $pd.Changes.PrinterConnection,
            $pd.Reboot.Required,
            (@($pd.Reboot.ReasonNamesBefore) -join ', '),
            (@($pd.Reboot.ReasonNamesAfter) -join ', ')) 'INFO'
    }
    catch { }

    $compact = $event | ConvertTo-Json -Depth 12 -Compress
    Write-MaintenanceTelemetryLine -Path $TelemetryPath -JsonLine $compact
    $event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $LatestTelemetryPath -Encoding UTF8 -Force
}

# =========================
# Main
# =========================
New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
Write-Banner
Write-Log "Starting $ScriptName version $ScriptVersion."
Write-Log "Text log: $LogPath"

$driverBefore = [pscustomobject]@{ Installed=$false; Name=$PrinterDriverName; Manufacturer=$null; Version=$null; DriverVersionRaw=$null; InfPath=$null; DriverPath=$null; ConfigFile=$null; DataFile=$null; MajorVersion=$null }
$driverAfter = $driverBefore
$paperCutBefore = [pscustomobject]@{ Installed=$false; DisplayName=$null; DisplayVersion=$null; ProductCode=$null; InstallLocation=$null }
$paperCutAfter = $paperCutBefore
$printerBefore = [pscustomobject]@{ Scope='Unknown'; Connected=$false; Name=$PrinterSharePath }
$printerAfter = $printerBefore
$sourceFingerprint = $null
$storedFingerprint = $null
$driverSourceAvailable = $false
$paperCutSourceAvailable = $false
$paperCutSourceMsiInfo = $null
$pendingBefore = Get-PendingRebootState
$pendingAfter = $pendingBefore
$finalStatus = 'Failed'
$finalExitCode = 1

try {
    if (-not (Test-IsAdministrator)) { throw 'This script must be run as an administrator.' }
    if ([string]::IsNullOrWhiteSpace($PrinterDriverName) -or $PrinterDriverName -like 'CHANGE ME*') { throw 'PrinterDriverName is not configured.' }
    Import-Module PrintManagement -ErrorAction Stop

    $driverBefore = Copy-TelemetrySnapshot -InputObject (Get-InstalledPrinterDriverState)
    $paperCutBefore = Copy-TelemetrySnapshot -InputObject (Get-PaperCutProduct)
    $printerBefore = Copy-TelemetrySnapshot -InputObject (Get-PrinterConnectionState -ConnectionPath $PrinterSharePath)
    $driverSourceAvailable = Test-Path -LiteralPath $DriverSourcePath -PathType Container
    $paperCutSourceAvailable = Test-Path -LiteralPath $PaperCutMsiPath -PathType Leaf
    if ($paperCutSourceAvailable) {
        $paperCutSourceMsiInfo = Get-MsiPackageInfo -Path $PaperCutMsiPath
        if ($paperCutSourceMsiInfo) {
            Write-Log ("PaperCut source MSI: Name={0}; Version={1}; ProductCode={2}; Manufacturer={3}." -f `
                $paperCutSourceMsiInfo.ProductName, $paperCutSourceMsiInfo.ProductVersion, `
                $paperCutSourceMsiInfo.ProductCode, $paperCutSourceMsiInfo.Manufacturer)
        }
    }
    Write-DeploymentStateSummary -Label 'before' -Driver $driverBefore -PaperCut $paperCutBefore -Printer $printerBefore

    Write-Log ("Install requirements from pre-check: SharpDriverRequired={0}; PaperCutRequired={1}." -f `
        (-not $driverBefore.Installed),
        (-not $paperCutBefore.Installed)) 'INFO'
    $state = Get-DeploymentState
    if ($state) {
        $prop = $state.PSObject.Properties['SourceFingerprintSHA256']
        if ($prop) { $storedFingerprint = [string]$prop.Value }
    }

    $script:DriverInstallRequired = (-not $driverBefore.Installed)
    $script:PaperCutInstallRequired = (-not $paperCutBefore.Installed)

    $driverUpdateRequired = -not $driverBefore.Installed
    if ($driverSourceAvailable) {
        $sourceFingerprint = Get-DriverPackageFingerprint -Path $DriverSourcePath
        if ([string]::IsNullOrWhiteSpace($storedFingerprint) -or $storedFingerprint -ne $sourceFingerprint) { $driverUpdateRequired = $true }
    }
    elseif ($driverBefore.Installed) {
        Write-Log "Driver source is unavailable; retaining the already installed driver: $DriverSourcePath" 'WARN'
    }
    else { throw "SHARP driver is missing and the source folder is unavailable: $DriverSourcePath" }

    if ($driverUpdateRequired) {
        $script:DriverRemediationAttempted = $true
        if (-not $driverSourceAvailable) {
            $script:DriverRemediationFailureMessage = 'Driver deployment is required but the source package is unavailable.'
            throw $script:DriverRemediationFailureMessage
        }
        if (Test-Path -LiteralPath $LocalDriverStage) { Remove-Item -LiteralPath $LocalDriverStage -Recurse -Force -ErrorAction Stop }
        New-Item -Path $LocalDriverStage -ItemType Directory -Force | Out-Null
        Write-Log "Copying driver package to local staging: $LocalDriverStage" 'ACTION'
        Copy-Item -Path (Join-Path $DriverSourcePath '*') -Destination $LocalDriverStage -Recurse -Force -ErrorAction Stop
        $infFiles = @(Get-PrinterInfFiles -Path $LocalDriverStage)
        foreach ($inf in $infFiles) {
            $code = Invoke-ExternalProcess -FilePath "$env:SystemRoot\System32\pnputil.exe" -ArgumentList @('/add-driver',"`"$($inf.FullName)`"") -SuccessExitCodes @(0,3010) -TimeoutSeconds $DriverInstallTimeoutSeconds -Operation ("Stage driver {0}" -f $inf.Name)
            $script:DriverRemediationExitCode = $code
            if ($code -eq 3010) { $script:RebootRequired = $true }
        }
        Add-PrinterDriver -Name $PrinterDriverName -ErrorAction Stop

        Write-Log "Waiting for the Windows print subsystem to register the SHARP driver before verification."
        $driverAfter = Copy-TelemetrySnapshot -InputObject (Get-InstalledPrinterDriverState -RetryCount 6 -RetryDelaySeconds 2)

        if (-not $driverAfter.Installed) {
            $script:DriverRemediationFailureMessage = "Driver could not be verified after staging and Add-PrinterDriver."
            $availableSharpDrivers = @(
                Get-PrinterDriver -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '(?i)Sharp|BP-70C31' } |
                ForEach-Object { $_.Name }
            )

            $availableText = if ($availableSharpDrivers.Count -gt 0) {
                $availableSharpDrivers -join '; '
            }
            else {
                'No SHARP/BP-70C31 printer drivers were returned by Get-PrinterDriver.'
            }

            throw "Driver was staged and Add-PrinterDriver completed, but the installed driver could not be verified after retries. Expected='$PrinterDriverName'. VisibleSHARPDrivers='$availableText'"
        }

        $script:DriverRemediationSucceeded = $true
        if ($null -eq $script:DriverRemediationExitCode) { $script:DriverRemediationExitCode = 0 }
        Save-DeploymentState -Fingerprint $sourceFingerprint
        $script:ChangedComponents.Add('PrinterDriver')
        if ($script:DriverInstallRequired) {
            $script:DriverInstalledThisRun = $true
        }

        Write-Log ("Printer driver deployed successfully: RequestedName={0}; VerifiedName={1}; Version={2}; INF={3}" -f `
            $PrinterDriverName,
            $driverAfter.Name,
            $driverAfter.Version,
            $driverAfter.InfPath) 'SUCCESS'
    }
    else {
        $driverAfter = $driverBefore
        Write-Log "Printer driver is already compliant: $PrinterDriverName" 'SUCCESS'
    }

    if (-not $paperCutBefore.Installed) {
        $script:PaperCutRemediationAttempted = $true
        if (-not $paperCutSourceAvailable) {
            $script:PaperCutRemediationFailureMessage = "PaperCut is not installed and the MSI is unavailable: $PaperCutMsiPath"
            throw $script:PaperCutRemediationFailureMessage
        }
        $msiLogPath = Join-Path $LogDirectory 'PaperCut-Print-Deploy-MSI.log'
        $code = Invoke-ExternalProcess -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList @('/i',"`"$PaperCutMsiPath`"",'/qn','/norestart','REBOOT=ReallySuppress','/L*v',"`"$msiLogPath`"") -SuccessExitCodes @(0,3010) -TimeoutSeconds $PaperCutInstallTimeoutSeconds -Operation 'Install PaperCut Print Deploy'
        $script:PaperCutRemediationExitCode = $code
        if ($code -eq 3010) { $script:RebootRequired = $true }
        Start-Sleep -Seconds 3
        $paperCutAfter = Copy-TelemetrySnapshot -InputObject (Get-PaperCutProduct)
        if (-not $paperCutAfter.Installed) {
            $script:PaperCutRemediationFailureMessage = 'PaperCut MSI returned success, but the product could not be verified in the uninstall registry.'
            throw $script:PaperCutRemediationFailureMessage
        }
        $script:PaperCutRemediationSucceeded = $true
        $script:ChangedComponents.Add('PaperCut')
        if ($script:PaperCutInstallRequired -and $paperCutAfter.Installed) {
            $script:PaperCutInstalledThisRun = $true
        }
        Write-Log "PaperCut installed successfully: $($paperCutAfter.DisplayName) $($paperCutAfter.DisplayVersion)" 'SUCCESS'
    }
    else {
        $paperCutAfter = $paperCutBefore
        Write-Log "PaperCut is already installed: $($paperCutBefore.DisplayName) $($paperCutBefore.DisplayVersion)" 'SUCCESS'
        if (-not $paperCutSourceAvailable) { Write-Log "PaperCut MSI source is currently unavailable, but the client is already installed: $PaperCutMsiPath" 'WARN' }
    }

    $printerAfter = Copy-TelemetrySnapshot -InputObject (Ensure-SharedPrinterConnection -ConnectionPath $PrinterSharePath)
    if (-not $driverAfter.Installed -or -not $paperCutAfter.Installed -or -not $printerAfter.Connected) { throw 'Final compliance verification failed.' }
    Write-DeploymentStateSummary -Label 'after' -Driver $driverAfter -PaperCut $paperCutAfter -Printer $printerAfter

    Write-Log ("Change summary: DriverChanged={0}; PaperCutChanged={1}; PrinterConnectionChanged={2}." -f `
        ($script:ChangedComponents -contains 'PrinterDriver'),
        ($script:ChangedComponents -contains 'PaperCut'),
        ($script:ChangedComponents -contains 'PrinterConnection')) 'INFO'

    Write-Log ("Remediation summary: Sharp Required={0}, Attempted={1}, Succeeded={2}, InstalledThisRun={3}; PaperCut Required={4}, Attempted={5}, Succeeded={6}, InstalledThisRun={7}." -f `
        (-not [bool]$driverBefore.Installed),
        $script:DriverRemediationAttempted,
        $script:DriverRemediationSucceeded,
        ((-not [bool]$driverBefore.Installed) -and [bool]$driverAfter.Installed -and $script:DriverRemediationAttempted),
        (-not [bool]$paperCutBefore.Installed),
        $script:PaperCutRemediationAttempted,
        $script:PaperCutRemediationSucceeded,
        ((-not [bool]$paperCutBefore.Installed) -and [bool]$paperCutAfter.Installed -and $script:PaperCutRemediationAttempted)) 'INFO'

    $pendingAfter = Get-PendingRebootState
    if ($pendingAfter.Pending) { $script:RebootRequired = $true }
    if ($script:RebootRequired) { $finalStatus='SuccessRebootRequired'; $finalExitCode=3010 }
    elseif ($script:WarningCount -gt 0) { $finalStatus='SuccessWithWarnings'; $finalExitCode=0 }
    elseif ($script:ChangedComponents.Count -eq 0) { $finalStatus='AlreadyCompliant'; $finalExitCode=0 }
    else { $finalStatus='Success'; $finalExitCode=0 }
    Write-Log "Final status: $finalStatus" 'SUCCESS'
}
catch {
    $script:FailureMessage = "$($_.Exception.Message) [line $($_.InvocationInfo.ScriptLineNumber) | $($_.ScriptStackTrace -replace '[\r\n]+',' ')]"

    if ($script:DriverRemediationAttempted -and -not $script:DriverRemediationSucceeded -and [string]::IsNullOrWhiteSpace($script:DriverRemediationFailureMessage)) {
        $script:DriverRemediationFailureMessage = $script:FailureMessage
    }
    if ($script:PaperCutRemediationAttempted -and -not $script:PaperCutRemediationSucceeded -and [string]::IsNullOrWhiteSpace($script:PaperCutRemediationFailureMessage)) {
        $script:PaperCutRemediationFailureMessage = $script:FailureMessage
    }

    Write-Log $script:FailureMessage 'ERROR'
    $finalStatus='Failed'
    $finalExitCode=1
    try { $driverAfter=Copy-TelemetrySnapshot -InputObject (Get-InstalledPrinterDriverState) } catch { }
    try { $paperCutAfter=Copy-TelemetrySnapshot -InputObject (Get-PaperCutProduct) } catch { }
    try { $printerAfter=Copy-TelemetrySnapshot -InputObject (Get-PrinterConnectionState -ConnectionPath $PrinterSharePath) } catch { }
    try { $pendingAfter=Get-PendingRebootState } catch { }
}
finally {
    try {
        Write-Telemetry -Status $finalStatus -ExitCode $finalExitCode -DriverBefore $driverBefore -DriverAfter $driverAfter -PaperCutBefore $paperCutBefore -PaperCutAfter $paperCutAfter -PrinterBefore $printerBefore -PrinterAfter $printerAfter -DriverSourceAvailable $driverSourceAvailable -PaperCutSourceAvailable $paperCutSourceAvailable -SourceFingerprint $sourceFingerprint -StoredFingerprint $storedFingerprint -PaperCutSourceMsiInfo $paperCutSourceMsiInfo -PendingRebootBefore $pendingBefore -PendingRebootAfter $pendingAfter
        Write-Log "Telemetry written to $LatestTelemetryPath"
    }
    catch {
        Write-Log "Telemetry write failed: $($_.Exception.Message)" 'ERROR'
        if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) {
            $finalStatus = 'TelemetryFailure'
            $finalExitCode = 4
        }
    }

    # Final text-log append before the immutable completed file enters C:\Logs.
    Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $ScriptName,
        $finalStatus,
        $finalExitCode,
        $script:WarningCount,
        $script:ErrorCount) $(if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) { 'SUCCESS' } else { 'ERROR' })

    if ($null -ne $LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 11 text log for Elastic: {0}" -f $PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 11 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $finalExitCode
'@
    }
    ElasticAgent = [ordered]@{
        FileName = '15_Install_Elastic_Agent.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
#requires -Version 5.1
#requires -RunAsAdministrator
# ScriptVersion: 2.1.7

<#
.SYNOPSIS
    Installs and enrolls Elastic Agent only on approved domain members using
    the configured Fleet Server and enrollment token.

.DESCRIPTION
    - Requires actual Active Directory domain membership.
    - Defaults to the example.invalid domain, regardless of hostname.
    - Installs Elastic Agent from the internal ZIP package, with automatic official Elastic Internet fallback.
    - Uses the current Fleet Server URL and enrollment token from Install.ps1.
    - Performs a fully unattended Fleet installation with no Y/N prompt.
    - Leaves the Elastic Agent service installed and running under Fleet management.
    - Is safe to run repeatedly; already-installed systems are health-checked and skipped when present.

.NOTES
    Script:  15_Install_Elastic_Agent.ps1
    Version: 2.1.7
    LastUpdated: 2026-12-08
    Changes: v2.1.7 repairs persistent fatal component crashes using a staged replacement.
             v2.1.6 requires domain membership instead of hostname prefixes.
             v2.1.5 adds structured, mapping-safe Elastic Agent deployment telemetry,
             explicit result/failure-stage reporting, package-source/hash/enrollment state,
             existing/final agent health snapshots, and enrollment-token redaction.
             v2.1.4 uses Maintenance.Framework v2.4 staged text logging.
    Requires: Windows PowerShell 5.1, administrative/SYSTEM context
#>

[CmdletBinding()]
param(
    [switch]$ForceReinstall,

    [ValidateNotNullOrEmpty()][string]$RequiredDomain = 'example.invalid'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ScriptVersion = '2.1.7'

# ============================================================================
# CONFIGURATION
# ============================================================================

# Keep this version aligned with the ZIP placed on the deployment share.
[string]$ElasticAgentVersion = '9.5.0'

# Fleet enrollment settings copied from the current Install.ps1.
# NOTE: The enrollment token is sensitive. Restrict read access to this script/share.
[string]$FleetServerUrl = 'https://192.0.2.4:8220'
[string]$EnrollmentToken = ''

# Configure a trusted Fleet certificate and supply enrollment material outside Git.
[bool]$UseInsecureFleetTls = $false

# Preferred and fallback ZIP locations.
[string]$PreferredInstallerPath = "\\SERVER\DeploymentShare\ElasticAgent\elastic-agent-$ElasticAgentVersion-windows-x86_64.zip"
[string]$FallbackInstallerPath = "\\FALLBACK-SERVER\DeploymentShare\ElasticAgent\elastic-agent-$ElasticAgentVersion-windows-x86_64.zip"

# Official Elastic download fallback. Used automatically when both internal shares are unavailable.
[string]$DownloadUri = "https://artifacts.elastic.co/downloads/beats/elastic-agent/elastic-agent-$ElasticAgentVersion-windows-x86_64.zip"

# Optional SHA-512 value from Elastic's matching .sha512 file.
# Leave blank to skip package-hash enforcement.
[string]$ExpectedSHA512 = ''

[string]$ElasticServiceName = 'Elastic Agent'
[string]$InstalledAgentPath = 'C:\Program Files\Elastic\Agent\elastic-agent.exe'
[string]$WorkingRoot        = 'C:\ProgramData\Compton\ElasticAgentInstall'
[string]$LogDirectory       = 'C:\Logs'
[string]$LogPath            = $null
[string]$PublishedLogPath   = $null
$LogSession                 = $null
[int]$MaximumLogSizeMB      = 10
[int]$LogRetentionDays      = 60

[string]$TelemetryPath       = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
[string]$LatestTelemetryPath = Join-Path $LogDirectory '15_Install_Elastic_Agent.latest.json'

$script:StartTime    = Get-Date
$script:WarningCount = 0
$script:ErrorCount   = 0
$script:CurrentStage = 'Initialization'
$script:FailureStage = $null
$script:FailureMessage = $null
$script:DomainApproved = $false
$script:ComputerPartOfDomain = $null
$script:ComputerDomain = $null
$script:ExistingHealth = $null
$script:FinalHealth = $null
$script:PackageSource = $null
$script:PackageHashEnforced = -not [string]::IsNullOrWhiteSpace($ExpectedSHA512)
$script:PackageHashVerified = $false
$script:InstallationAttempted = $false
$script:EnrollmentAttempted = $false
$script:InstallerExitCode = $null
$script:VersionResponse = $null
$script:CrashRepair = $false
$script:ExistingHealthRestartAttempted = $false
$script:ExistingHealthRestored = $false
$script:ReinstallAttempted = $false
$script:OverallResult = 'Unknown'

$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 15 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName '15_Install_Elastic_Agent.ps1' `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        '15_Install_Elastic_Agent.log',
        '*-15_Install_Elastic_Agent-*.log'
    ) | Out-Null

$LogSession = New-MaintenanceStagedLog `
    -ScriptName '15_Install_Elastic_Agent.ps1' `
    -LogRoot $LogDirectory `
    -StagingRoot $MaintenanceConfig.LogStagingRoot `
    -ComputerName $env:COMPUTERNAME `
    -Timestamp (Get-Date)

$LogPath = [string]$LogSession.WorkingPath
$PublishedLogPath = [string]$LogSession.PublishedPath

# ============================================================================
# FUNCTIONS
# ============================================================================

function Initialize-Directory {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Invoke-LogMaintenance {
    [CmdletBinding()]
    param()

    Initialize-Directory -Path $LogDirectory
    # Current and legacy script 15 logs were archived before the staged log was created.
    # Retention of C:\Logs\Old Logs is managed centrally by Maintenance.Framework.
}

function Write-Log {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARNING', 'ERROR', 'SUCCESS')][string]$Level = 'INFO'
    )

    if ($Level -eq 'WARNING') { $script:WarningCount++ }
    elseif ($Level -eq 'ERROR') { $script:ErrorCount++ }

    $line = '{0} [{1}] [{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $env:COMPUTERNAME, $Level, $Message
    $activeLogDirectory = Split-Path -Parent $LogPath
    Initialize-Directory -Path $activeLogDirectory
    Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
    Write-Host $line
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

function Convert-AgentHealthForTelemetry {
    [CmdletBinding()]
    param([AllowNull()]$Health)

    if ($null -eq $Health) {
        return $null
    }

    [ordered]@{
        Installed      = [bool]$Health.Installed
        ServiceRunning = [bool]$Health.ServiceRunning
        ServiceStatus  = $Health.ServiceStatus
        StatusHealthy  = [bool]$Health.StatusHealthy
        Healthy        = [bool]$Health.Healthy
        StatusExitCode = $Health.StatusExitCode
        StatusOutput   = New-StringArrayForJson -InputObject $Health.StatusOutput
        Message        = $Health.Message
    }
}

function Write-JsonAtomically {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Json
    )

    $temporary = '{0}.{1}.tmp' -f $Path, ([guid]::NewGuid().Guid)
    [IO.File]::WriteAllText($temporary, $Json, (New-Object Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temporary -Destination $Path -Force
}

function Write-ElasticAgentTelemetry {
    [CmdletBinding()]
    param([Parameter(Mandatory)][int]$ExitCode)

    $eventTime = Get-Date
    $domain = $env:USERDOMAIN
    try {
        $computerSystem = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        if ($computerSystem.Domain) { $domain = [string]$computerSystem.Domain }
    }
    catch { }

    $status = if ($ExitCode -ne 0) {
        'Failed'
    }
    elseif ($script:OverallResult -eq 'ExistingUnhealthyNeedsInvestigation' -or
            $script:OverallResult -eq 'InstalledButUnhealthy') {
        'SuccessWithWarnings'
    }
    else {
        'Success'
    }

    $event = [ordered]@{
        '@timestamp'   = $eventTime.ToUniversalTime().ToString('o')
        EventType      = 'maintenance.elastic_agent'
        SchemaVersion  = '1.0'
        ComputerName   = $env:COMPUTERNAME
        Domain         = $domain
        ScriptName     = '15_Install_Elastic_Agent.ps1'
        ScriptVersion  = $ScriptVersion
        Status         = $status
        OverallResult  = $script:OverallResult
        ExitCode       = $ExitCode
        StartTime      = $script:StartTime.ToUniversalTime().ToString('o')
        EndTime        = $eventTime.ToUniversalTime().ToString('o')
        DurationSeconds = [math]::Round(($eventTime - $script:StartTime).TotalSeconds, 3)
        WarningCount   = $script:WarningCount
        ErrorCount     = $script:ErrorCount
        FailureStage   = $script:FailureStage
        FailureMessage = $script:FailureMessage
        TextLogPath    = $PublishedLogPath

        Targeting = [ordered]@{
            Approved        = [bool]$script:DomainApproved
            PartOfDomain    = $script:ComputerPartOfDomain
            ComputerDomain  = $script:ComputerDomain
            RequiredDomain  = $RequiredDomain
            Method          = 'ActiveDirectoryDomainMembership'
        }

        ExistingAgent = Convert-AgentHealthForTelemetry -Health $script:ExistingHealth

        Installation = [ordered]@{
            ForceReinstall          = [bool]$ForceReinstall
            Attempted               = [bool]$script:InstallationAttempted
            ReinstallAttempted      = [bool]$script:ReinstallAttempted
            PackageSource           = $script:PackageSource
            PackageVersion          = $ElasticAgentVersion
            PreferredInstallerPath  = $PreferredInstallerPath
            FallbackInstallerPath   = $FallbackInstallerPath
            DownloadUri             = $DownloadUri
            PackageHashEnforced     = [bool]$script:PackageHashEnforced
            PackageHashVerified     = [bool]$script:PackageHashVerified
            FleetServerUrl          = $FleetServerUrl
            UseInsecureFleetTls     = [bool]$UseInsecureFleetTls
            EnrollmentAttempted     = [bool]$script:EnrollmentAttempted
            EnrollmentTokenProvided = -not [string]::IsNullOrWhiteSpace($EnrollmentToken)
            EnrollmentTokenLogged   = $false
            InstallerExitCode       = $script:InstallerExitCode
        }

        Actions = [ordered]@{
            ExistingAgentDetected          = ($null -ne $script:ExistingHealth -and [bool]$script:ExistingHealth.Installed)
            ExistingHealthRestartAttempted = [bool]$script:ExistingHealthRestartAttempted
            ExistingHealthRestored         = [bool]$script:ExistingHealthRestored
            ReinstallAttempted              = [bool]$script:ReinstallAttempted
            EnrollmentAttempted             = [bool]$script:EnrollmentAttempted
        }

        FinalAgent = Convert-AgentHealthForTelemetry -Health $script:FinalHealth
        VersionResponse = $script:VersionResponse
    }

    Write-Log -Message ("Elastic Agent telemetry summary: Status={0}; Result={1}; Targeted={2}; ExistingHealthy={3}; InstallAttempted={4}; PackageSource={5}; FinalHealthy={6}; ExitCode={7}" -f `
        $event.Status,
        $event.OverallResult,
        $event.Targeting.Approved,
        $(if ($event.ExistingAgent) { $event.ExistingAgent.Healthy } else { $null }),
        $event.Installation.Attempted,
        $event.Installation.PackageSource,
        $(if ($event.FinalAgent) { $event.FinalAgent.Healthy } else { $null }),
        $event.ExitCode)

    $compact = $event | ConvertTo-Json -Depth 12 -Compress
    $pretty  = $event | ConvertTo-Json -Depth 12

    Write-MaintenanceTelemetryLine -Path $TelemetryPath -JsonLine $compact
    Write-JsonAtomically -Path $LatestTelemetryPath -Json $pretty
}

function Test-ApprovedComputer {
    [CmdletBinding()]
    param()

    # Query machine membership, not the current user's domain or DNS suffix.
    # A query failure throws and is reported by the existing failure handler.
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    if ($null -eq $computer) { throw 'Unable to determine computer domain membership.' }
    $script:ComputerPartOfDomain = [bool]$computer.PartOfDomain
    $script:ComputerDomain = [string]$computer.Domain
    $script:DomainApproved = $script:ComputerPartOfDomain -and
        [string]::Equals($script:ComputerDomain, $RequiredDomain, [System.StringComparison]::OrdinalIgnoreCase)
    return [bool]$script:DomainApproved
}

function Test-IsAdministrator {
    [CmdletBinding()]
    param()

    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-InstalledElasticAgent {
    [CmdletBinding()]
    param()

    $service = Get-Service -Name $ElasticServiceName -ErrorAction SilentlyContinue
    $exeExists = Test-Path -LiteralPath $InstalledAgentPath -PathType Leaf

    [pscustomobject]@{
        ServiceExists = ($null -ne $service)
        Service       = $service
        ExecutableExists = $exeExists
        IsInstalled   = (($null -ne $service) -and $exeExists)
    }
}


function Test-ElasticComponentCrash {
    param([string[]]$Lines)
    $component = ''
    foreach ($line in $Lines) {
        # Full status uses a tree; only top-level component headers have this indentation.
        if ($line -match '^   \S+\s+([a-zA-Z0-9_./-]+)\s*$') { $component = $Matches[1] }
        if ($component -and $line -match '(?i)status:\s*\(FAILED\).*?(fatal error:|\bpanic:|signal 0xc000001d|segmentation (fault|violation))') {
            return $true
        }
    }
    return $false
}

function Get-ElasticAgentHealth {
    [CmdletBinding()]
    param()

    $installed = Get-InstalledElasticAgent

    if (-not $installed.IsInstalled) {
        return [pscustomobject]@{
            Installed      = $false
            ServiceRunning = $false
            StatusHealthy  = $false
            Healthy        = $false
            ServiceStatus  = $null
            StatusExitCode = $null
            StatusOutput   = New-StringArrayForJson -InputObject @()
            Message        = 'Elastic Agent is not fully installed.'
        }
    }

    $service = Get-Service -Name $ElasticServiceName -ErrorAction SilentlyContinue

    if ($service -and $service.Status -ne 'Running') {
        Write-Log -Level WARNING -Message "Elastic Agent service is installed but currently $($service.Status). Attempting to start it."

        try {
            Set-Service -Name $ElasticServiceName -StartupType Automatic -ErrorAction SilentlyContinue
            Start-Service -Name $ElasticServiceName -ErrorAction Stop
            $service.WaitForStatus('Running', [timespan]::FromSeconds(20))
        }
        catch {
            Write-Log -Level WARNING -Message "Unable to start Elastic Agent service: $($_.Exception.Message)"
        }

        $service = Get-Service -Name $ElasticServiceName -ErrorAction SilentlyContinue
    }

    $serviceRunning = ($service -and $service.Status -eq 'Running')
    $statusOutput = @()
    $statusExitCode = $null
    $statusHealthy = $false

    if (Test-Path -LiteralPath $InstalledAgentPath -PathType Leaf) {
        try {
            $statusOutput = @(& $InstalledAgentPath status --output full 2>&1 | ForEach-Object { [string]$_ })
            $statusExitCode = $LASTEXITCODE
            $joined = ($statusOutput -join "`n")

            $statusHealthy = (
                $statusExitCode -eq 0 -and
                $joined -match '(?im)\bHEALTHY\b' -and
                $joined -notmatch '(?im)\bFAILED\b|\bDEGRADED\b|\bUNHEALTHY\b'
            )
        }
        catch {
            $statusOutput = @($_.Exception.Message)
            $statusExitCode = -1
        }
    }

    $healthy = ($serviceRunning -and $statusHealthy)

    [pscustomobject]@{
        Installed      = $true
        ServiceRunning = $serviceRunning
        StatusHealthy  = $statusHealthy
        Healthy        = $healthy
        ServiceStatus  = if ($service) { [string]$service.Status } else { 'Missing' }
        StatusExitCode = $statusExitCode
        ComponentCrash = Test-ElasticComponentCrash -Lines $statusOutput
        StatusOutput   = New-StringArrayForJson -InputObject @($statusOutput | ForEach-Object { if ($_.Length -gt 450) { $_.Substring(0,450) } else { $_ } })
        Message        = if ($healthy) {
            'Elastic Agent is installed and reporting HEALTHY.'
        }
        elseif (-not $serviceRunning) {
            'Elastic Agent is installed, but its Windows service is not running.'
        }
        else {
            'Elastic Agent service is running, but elastic-agent status is not reporting HEALTHY.'
        }
    }
}

function Wait-ElasticAgentHealth {
    [CmdletBinding()]
    param(
        [ValidateRange(1,20)][int]$Attempts = 8,
        [ValidateRange(1,60)][int]$DelaySeconds = 5
    )

    $lastHealth = $null

    for ($attempt = 1; $attempt -le $Attempts; $attempt++) {
        $lastHealth = Get-ElasticAgentHealth

        if ($lastHealth.Healthy) {
            return $lastHealth
        }

        if ($attempt -lt $Attempts) {
            Write-Log -Message ("Elastic Agent health check {0}/{1} is not yet HEALTHY. ServiceStatus={2}; StatusExitCode={3}. Retrying in {4} seconds." -f `
                $attempt, $Attempts, $lastHealth.ServiceStatus, $lastHealth.StatusExitCode, $DelaySeconds)
            Start-Sleep -Seconds $DelaySeconds
        }
    }

    return $lastHealth
}

function Test-ExistingElasticAgentAndExit {
    [CmdletBinding()]
    param()

    $health = Get-ElasticAgentHealth

    if (-not $health.Installed) {
        return $false
    }

    Write-Log -Message "Existing Elastic Agent detected. ServiceStatus=$($health.ServiceStatus); StatusExitCode=$($health.StatusExitCode)."

    foreach ($line in @($health.StatusOutput | Select-Object -First 15)) {
        if (-not [string]::IsNullOrWhiteSpace($line)) {
            Write-Log -Message "Elastic status: $line"
        }
    }

    if ($health.Healthy) {
        Write-Log -Level SUCCESS -Message 'Elastic Agent is already installed and working properly. No installation action is required.'
        return $true
    }

    Write-Log -Level WARNING -Message $health.Message
    $script:ExistingHealthRestartAttempted = $true
    $restarted = $false

    try {
        Restart-Service -Name $ElasticServiceName -Force -ErrorAction Stop
        (Get-Service -Name $ElasticServiceName -ErrorAction Stop).WaitForStatus('Running', [timespan]::FromSeconds(20))
        $restarted = $true
    }
    catch {
        Write-Log -Level WARNING -Message "Elastic Agent service restart attempt failed: $($_.Exception.Message)"
    }

    $retry = Wait-ElasticAgentHealth -Attempts 6 -DelaySeconds 5

    if ($retry.Healthy) {
        $script:ExistingHealthRestored = $true
        Write-Log -Level SUCCESS -Message 'Elastic Agent was already installed. Health was restored after restarting the service; agent is now working properly.'
        return $true
    }

    if ($restarted -and $health.ComponentCrash -and $retry.Installed -and $retry.ComponentCrash) {
        $script:CrashRepair = $true
        Write-Log -Level WARNING -Message 'Fatal Elastic component crash persisted after restart. Preparing replacement before uninstall.'
        return $false
    }

    Write-Log -Level WARNING -Message 'Elastic Agent is installed but did not verify as healthy after a service restart. Installation will not be duplicated; manual/Fleet investigation is recommended.'
    return $true
}

function Resolve-InstallerPackage {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$DestinationPath)

    $source = $null

    if (Test-Path -LiteralPath $PreferredInstallerPath -PathType Leaf -ErrorAction SilentlyContinue) {
        $source = $PreferredInstallerPath
        Write-Log -Level SUCCESS -Message "Elastic Agent package found at preferred share: $PreferredInstallerPath"
    }
    elseif (Test-Path -LiteralPath ("\\SERVER\DeploymentShare\Installers\elastic-agent-$ElasticAgentVersion-windows-x86_64.zip") -PathType Leaf -ErrorAction SilentlyContinue) {
        $source = "\\SERVER\DeploymentShare\Installers\elastic-agent-$ElasticAgentVersion-windows-x86_64.zip"
    }
    elseif (Test-Path -LiteralPath $FallbackInstallerPath -PathType Leaf -ErrorAction SilentlyContinue) {
        $source = $FallbackInstallerPath
        Write-Log -Level WARNING -Message "Preferred Elastic Agent share was unavailable. Using fallback share: $FallbackInstallerPath"
    }

    if ($null -ne $source) {
        Write-Log -Message "Copying Elastic Agent package from $source"
        Copy-Item -LiteralPath $source -Destination $DestinationPath -Force -ErrorAction Stop

        if (-not (Test-Path -LiteralPath $DestinationPath -PathType Leaf)) {
            throw "Elastic Agent package copy completed without error, but the local ZIP was not created: $DestinationPath"
        }

        return 'Share'
    }

    Write-Log -Level WARNING -Message 'Elastic Agent package was not accessible from either internal share. Falling back to the official Elastic artifact site.'
    Write-Log -Message "Downloading Elastic Agent $ElasticAgentVersion from $DownloadUri"

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

        Invoke-WebRequest `
            -Uri $DownloadUri `
            -OutFile $DestinationPath `
            -UseBasicParsing `
            -ErrorAction Stop

        if (-not (Test-Path -LiteralPath $DestinationPath -PathType Leaf)) {
            throw "Elastic Agent Internet download completed without error, but the ZIP was not created: $DestinationPath"
        }

        $downloadedLength = (Get-Item -LiteralPath $DestinationPath -ErrorAction Stop).Length
        if ($downloadedLength -lt 1MB) {
            throw "Elastic Agent Internet download appears incomplete. Downloaded size: $downloadedLength bytes."
        }

        Write-Log -Level SUCCESS -Message "Elastic Agent package downloaded successfully from the official Elastic artifact site. Size=$downloadedLength bytes."
        return 'Internet'
    }
    catch {
        throw "Elastic Agent package was unavailable from both internal shares and the official Internet download also failed: $($_.Exception.Message)"
    }
}

function Test-PackageHash {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    if ([string]::IsNullOrWhiteSpace($ExpectedSHA512)) {
        Write-Log -Level WARNING -Message 'ExpectedSHA512 is blank; package hash enforcement was skipped.'
        return $false
    }

    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA512).Hash
    if (-not $actual.Equals($ExpectedSHA512.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "Elastic Agent package SHA-512 mismatch. Expected $ExpectedSHA512 but found $actual."
    }

    Write-Log -Message 'Elastic Agent package SHA-512 validation passed.'
    return $true
}

# ============================================================================
# MAIN
# ============================================================================

$exitCode = 1
$installLock = New-Object Threading.Mutex($false,'Global\ComptonElasticAgentInstall')
try { $lockHeld = $installLock.WaitOne(0) }
catch [Threading.AbandonedMutexException] { $lockHeld = $true }
if (!$lockHeld) {
    $installLock.Dispose()
    Write-Warning 'Elastic deployment already running.'
    exit 1
}

try {
    $script:CurrentStage = 'Initialization'
    Invoke-LogMaintenance
    Write-Log -Message "Elastic Agent installation check started. ScriptVersion=$ScriptVersion."

    $script:CurrentStage = 'PrivilegeCheck'
    if (-not (Test-IsAdministrator)) {
        throw 'This script must run as Administrator or SYSTEM.'
    }

    $script:CurrentStage = 'Targeting'
    if (-not (Test-ApprovedComputer)) {
        Write-Log -Message "Computer is not joined to the required domain. RequiredDomain=$RequiredDomain; PartOfDomain=$script:ComputerPartOfDomain; ComputerDomain=$script:ComputerDomain. No changes were made."
        $script:OverallResult = 'NotTargeted'
        $script:FinalHealth = Get-ElasticAgentHealth
        $exitCode = 0
        return
    }

    Write-Log -Message "Computer is joined to the approved Elastic Agent domain: $script:ComputerDomain."

    $script:CurrentStage = 'ExistingAgentCheck'
    $installed = Get-InstalledElasticAgent
    $script:ExistingHealth = Get-ElasticAgentHealth

    if ($installed.IsInstalled -and -not $ForceReinstall) {
        $existingWasHealthy = [bool]$script:ExistingHealth.Healthy

        if (Test-ExistingElasticAgentAndExit) {
            $script:FinalHealth = Get-ElasticAgentHealth

            if ($existingWasHealthy) {
                $script:OverallResult = 'AlreadyHealthy'
            }
            elseif ($script:FinalHealth.Healthy -and $script:ExistingHealthRestored) {
                $script:OverallResult = 'ExistingHealthRestored'
            }
            else {
                $script:OverallResult = 'ExistingUnhealthyNeedsInvestigation'
            }

            $exitCode = 0
            return
        }
    }

    if ($script:CrashRepair) {
        $versionText = (& $InstalledAgentPath version 2>&1 | Out-String)
        if ($LASTEXITCODE -ne 0 -or $versionText -notmatch '\b(\d+\.\d+\.\d+)\b') { throw 'Cannot determine installed agent version for crash repair.' }
        $repairVersion = $Matches[1]
        if ($repairVersion -ne $ElasticAgentVersion) { $ExpectedSHA512 = '' }
        $PreferredInstallerPath = $PreferredInstallerPath.Replace($ElasticAgentVersion,$repairVersion)
        $FallbackInstallerPath = $FallbackInstallerPath.Replace($ElasticAgentVersion,$repairVersion)
        $DownloadUri = $DownloadUri.Replace($ElasticAgentVersion,$repairVersion)
        $ElasticAgentVersion = $repairVersion
        if ([string]::IsNullOrWhiteSpace($EnrollmentToken)) { throw 'No enrollment token configured for recovery.' }
    }

    if (Test-Path -LiteralPath $WorkingRoot) {
        Remove-Item -LiteralPath $WorkingRoot -Recurse -Force
    }
    Initialize-Directory -Path $WorkingRoot

    $zipPath = Join-Path $WorkingRoot "elastic-agent-$ElasticAgentVersion-windows-x86_64.zip"
    $extractRoot = Join-Path $WorkingRoot 'Extracted'

    $script:CurrentStage = 'ResolveInstallerPackage'
    $script:PackageSource = Resolve-InstallerPackage -DestinationPath $zipPath
    Unblock-File -LiteralPath $zipPath -ErrorAction SilentlyContinue

    $script:CurrentStage = 'ValidatePackageHash'
    if ($script:CrashRepair -and [string]::IsNullOrWhiteSpace($ExpectedSHA512)) {
        $digest = (Invoke-WebRequest -Uri "$DownloadUri.sha512" -UseBasicParsing -ErrorAction Stop).Content
        if ($digest -is [byte[]]) { $digest = [Text.Encoding]::ASCII.GetString($digest) }
        if ($digest -notmatch '(?i)^\s*([0-9a-f]{128})(?:\s|$)') { throw 'Official package checksum unavailable.' }
        $ExpectedSHA512 = $Matches[1]
        $script:PackageHashEnforced = $true
    }
    $script:PackageHashVerified = [bool](Test-PackageHash -Path $zipPath)

    $script:CurrentStage = 'ExtractPackage'
    Initialize-Directory -Path $extractRoot
    Expand-Archive -LiteralPath $zipPath -DestinationPath $extractRoot -Force

    $agentExecutable = Get-ChildItem -LiteralPath $extractRoot -Filter 'elastic-agent.exe' -File -Recurse |
        Select-Object -First 1

    if ($null -eq $agentExecutable) {
        throw 'elastic-agent.exe was not found in the extracted package.'
    }

    $agentDirectory = $agentExecutable.Directory.FullName
    Get-ChildItem -LiteralPath $agentDirectory -File -Recurse | Unblock-File -ErrorAction SilentlyContinue

    if ($script:CrashRepair) {
        $check = Get-ElasticAgentHealth
        if ($check.Healthy) {
            $script:FinalHealth = $check
            $script:OverallResult = 'ExistingHealthRestored'
            $exitCode = 0
            return
        }
        if (!$check.Installed -or !$check.ComponentCrash) { throw 'Crash no longer confirmed during repair preflight.' }
        if (($check.StatusOutput -join ' ') -notmatch '(?i)\(HEALTHY\)\s+Connected') { throw 'Fleet connection not confirmed. Existing installation retained.' }
    }

    if (($installed.ServiceExists -or $installed.ExecutableExists) -and ($ForceReinstall -or $script:CrashRepair)) {
        $script:CurrentStage = 'UninstallExistingAgent'
        $script:ReinstallAttempted = $true
        Write-Log -Level WARNING -Message 'Replacement staged. Uninstalling the existing agent.'

        if (Test-Path -LiteralPath $InstalledAgentPath -PathType Leaf) {
            $uninstallProcess = Start-Process -FilePath $InstalledAgentPath `
                -ArgumentList @('uninstall', '--force', '--skip-fleet-audit') `
                -WorkingDirectory $WorkingRoot -Wait -PassThru -WindowStyle Hidden

            if ($uninstallProcess.ExitCode -ne 0) {
                throw "Existing Elastic Agent uninstall returned exit code $($uninstallProcess.ExitCode)."
            }
        }
    }

    $script:CurrentStage = 'InstallAndEnroll'
    $script:InstallationAttempted = $true
    $script:EnrollmentAttempted = $true
    Write-Log -Message "Installing Elastic Agent $ElasticAgentVersion and enrolling with Fleet Server $FleetServerUrl."

    # --non-interactive suppresses installation questions/prompts.
    # --force suppresses configuration-overwrite confirmation. This script only
    # reaches this point on a fresh install or after -ForceReinstall removed the
    # previous installation, avoiding duplicate-agent behavior.
    $installArguments = @(
        'install',
        "--url=$FleetServerUrl",
        "--enrollment-token=$EnrollmentToken",
        '--non-interactive',
        '--force'
    )

    # Quick Start Fleet Server uses a self-signed certificate. Remote agents must
    # use --insecure until Fleet Server is configured with a certificate trusted
    # by the Windows endpoints.
    if ($UseInsecureFleetTls) {
        $installArguments += '--insecure'
        Write-Log -Level WARNING -Message 'Fleet Server TLS certificate verification is disabled for enrollment because UseInsecureFleetTls is enabled.'
    }

    # Capture the Elastic Agent install/enrollment output so a failed deployment
    # records the underlying Elastic error instead of only returning exit code 1.
    $installerStdOut = Join-Path $WorkingRoot 'elastic-agent-install.stdout.log'
    $installerStdErr = Join-Path $WorkingRoot 'elastic-agent-install.stderr.log'

    $installProcess = Start-Process -FilePath $agentExecutable.FullName `
        -ArgumentList $installArguments `
        -WorkingDirectory $agentDirectory `
        -Wait -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput $installerStdOut `
        -RedirectStandardError $installerStdErr

    $script:InstallerExitCode = $installProcess.ExitCode
    $capturedInstallerOutput = @()
    if (Test-Path -LiteralPath $installerStdOut -PathType Leaf) {
        $capturedInstallerOutput += Get-Content -LiteralPath $installerStdOut -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $installerStdErr -PathType Leaf) {
        $capturedInstallerOutput += Get-Content -LiteralPath $installerStdErr -ErrorAction SilentlyContinue
    }

    $script:CurrentStage = 'VerifyInstalledAgent'
    $verification = Wait-ElasticAgentHealth -Attempts 8 -DelaySeconds 5
    $script:FinalHealth = $verification

    if ($installProcess.ExitCode -ne 0 -and -not $verification.Healthy) {
        $capturedInstallerOutput | Select-Object -Last 30 | ForEach-Object {
            if (-not [string]::IsNullOrWhiteSpace($_)) {
                Write-Log -Level ERROR -Message "Elastic Agent: $_"
            }
        }
        throw "Elastic Agent installer returned exit code $($installProcess.ExitCode), and the installed agent did not become HEALTHY during verification."
    }

    $capturedInstallerOutput | Select-Object -Last 10 | ForEach-Object {
        if (-not [string]::IsNullOrWhiteSpace($_)) {
            Write-Log -Message "Elastic Agent: $_"
        }
    }

    if ($installProcess.ExitCode -ne 0 -and $verification.Healthy) {
        Write-Log -Level WARNING -Message ("Elastic Agent installer returned exit code {0}, but the installed service subsequently reported HEALTHY. The installer result was treated as a transient daemon-startup race." -f $installProcess.ExitCode)
    }

    if (-not $verification.Installed) {
        throw 'Elastic Agent installation verification failed.'
    }

    if (-not $verification.Healthy) {
        Write-Log -Level WARNING -Message "Elastic Agent installation completed, but health verification did not report HEALTHY. ServiceStatus=$($verification.ServiceStatus); StatusExitCode=$($verification.StatusExitCode)."
        foreach ($line in @($verification.StatusOutput | Select-Object -First 15)) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                Write-Log -Message "Elastic status: $line"
            }
        }
    }
    else {
        Write-Log -Level SUCCESS -Message 'Elastic Agent installation verified: service is running and elastic-agent status reports HEALTHY.'
    }

    try {
        Set-Service -Name $ElasticServiceName -StartupType Automatic -ErrorAction Stop
        Start-Service -Name $ElasticServiceName -ErrorAction SilentlyContinue
        $serviceState = (Get-Service -Name $ElasticServiceName -ErrorAction Stop).Status
        Write-Log -Message "Elastic Agent service state after installation: $serviceState"
    }
    catch {
        Write-Log -Level WARNING -Message "Elastic Agent installed, but service verification encountered an issue: $($_.Exception.Message)"
    }

    $installedVersion = (& $InstalledAgentPath version 2>$null | Out-String).Trim()
    $script:VersionResponse = $installedVersion
    Write-Log -Level SUCCESS -Message "Elastic Agent installed successfully. Version response: $installedVersion"
    Write-Log -Level SUCCESS -Message 'Fleet enrollment was requested successfully and the Elastic Agent service is left enabled for Fleet management.'

    $script:FinalHealth = Get-ElasticAgentHealth
    if ($script:FinalHealth.Healthy) {
        $script:OverallResult = if ($script:ReinstallAttempted) { 'ReinstalledAndHealthy' } else { 'InstalledAndHealthy' }
    }
    else {
        $script:OverallResult = 'InstalledButUnhealthy'
        if ($script:CrashRepair) { throw 'Reinstalled agent failed final health verification.' }
    }

    $exitCode = 0
}
catch {
    $script:FailureStage = $script:CurrentStage
    $script:FailureMessage = $_.Exception.Message
    $script:OverallResult = 'Failed'
    try {
        $script:FinalHealth = Get-ElasticAgentHealth
    }
    catch { }

    try {
        Write-Log -Level ERROR -Message $_.Exception.Message
    }
    catch {
        Write-Error $_.Exception.Message
    }
    $exitCode = 1
}
finally {
    if (Test-Path -LiteralPath $WorkingRoot -PathType Container) {
        Remove-Item -LiteralPath $WorkingRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    # Emit one structured deployment event for Elastic. The enrollment token itself
    # is never written; telemetry records only whether one was provided.
    try {
        if ($null -eq $script:FinalHealth) {
            $script:FinalHealth = Get-ElasticAgentHealth
        }
        Write-ElasticAgentTelemetry -ExitCode $exitCode
    }
    catch {
        try {
            Write-Log -Level ERROR -Message ("Elastic Agent telemetry finalization failed: {0}" -f $_.Exception.Message)
        }
        catch { }
        if ($exitCode -eq 0) { $exitCode = 4 }
    }

    # Final append before the completed immutable text log enters C:\Logs.
    try {
        Write-Log -Message ("Finalizing 15_Install_Elastic_Agent.ps1. ExitCode={0}" -f $exitCode) `
            -Level $(if ($exitCode -eq 0) { 'SUCCESS' } else { 'ERROR' })
    }
    catch {
        Write-Warning ("Unable to write final script 15 staged log entry: {0}" -f $_.Exception.Message)
    }

    if ($null -ne $LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 15 text log for Elastic: {0}" -f $PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 15 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
    $installLock.ReleaseMutex()
    $installLock.Dispose()
}

exit $exitCode
'@
    }
    BrowserHomepage = [ordered]@{
        FileName = '17_Set_Browser_Homepage.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
# ScriptName: 17_Set_Browser_Homepage.ps1
# ScriptVersion: 1.3.0
# LastUpdated: 2026-08-27
# Changes: v1.3.0 configures Google Chrome as the Windows default handler for
#          HTTP, HTTPS, .htm, and .html through a verified machine-wide
#          default-associations XML policy applied at user sign-in.
#          v1.2.0 suppresses Chrome's startup profile picker and explicitly
#          disables the deprecated ForceBrowserSignin policy for compatibility.
#          v1.1.0 adds machine-wide Chrome onboarding/default-browser suppression
#          for shared lab computers while retaining browser sign-in disablement.
#          v1.0.1 updates the internal script identity, log names, and telemetry
#          dataset after renaming the file from script 19 to script 17.
# Purpose: Configure Firefox, Google Chrome, and Microsoft Edge to use the
#          Compton College website as the machine-wide homepage and startup
#          page. Disable Chrome browser/profile sign-in and sync, suppress Chrome
#          promotional/first-run sign-in content and default-browser prompts, while
#          preserving normal sign-in to websites.

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param(
    [ValidatePattern('^https://')]
    [string]$HomepageUrl = 'https://www.example.invalid',

    [string]$LogFolder = 'C:\Logs'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ScriptName = '17_Set_Browser_Homepage.ps1'
$script:ScriptVersion = '1.3.0'
$script:ComputerName = $env:COMPUTERNAME
$script:StartTime = Get-Date
$script:RunId = [guid]::NewGuid().Guid
$script:ChangedCount = 0
$script:VerifiedCount = 0
$script:Status = 'failed'
$script:ExitCode = 1
$script:LogPath = Join-Path $LogFolder '17_Set_Browser_Homepage.log'
$script:LatestTelemetryPath = Join-Path $LogFolder '17_Set_Browser_Homepage.latest.json'
$script:TelemetryPath = Join-Path $LogFolder 'Maintenance-Telemetry.ndjson'
$script:DefaultAssociationsPath = Join-Path $env:ProgramData 'Compton\Browser\DefaultAppAssociations.xml'
$script:DefaultBrowserConfigured = $false
$script:DefaultBrowserProgIds = $null

function Write-Log {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','SUCCESS','WARNING','ERROR')][string]$Level = 'INFO'
    )

    if (-not (Test-Path -LiteralPath $LogFolder -PathType Container)) {
        New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null
    }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $script:ComputerName, $Level, $Message
    Write-Host $line -ForegroundColor $(switch ($Level) {
        'SUCCESS' { 'Green' }
        'WARNING' { 'Yellow' }
        'ERROR'   { 'Red' }
        default   { 'Cyan' }
    })
    Add-SharedTextLine -Path $script:LogPath -Line $line
}

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'This script must run elevated or as Local System.'
    }

    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Run this script with 64-bit PowerShell so browser policies are written to the correct registry view.'
    }
}

function Set-PolicyValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Browser,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value,
        [Parameter(Mandatory)][ValidateSet('String','DWord')][string]$Type
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force | Out-Null
    }

    $currentValue = $null
    $valueExists = $false
    try {
        $currentValue = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
        $valueExists = $true
    }
    catch [System.Management.Automation.PSArgumentException] {}
    catch [System.Management.Automation.ItemNotFoundException] {}

    $expectedValue = if ($Type -eq 'DWord') { [int]$Value } else { [string]$Value }
    $alreadyCorrect = $valueExists -and ([string]$currentValue -eq [string]$expectedValue)

    if (-not $alreadyCorrect) {
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $expectedValue -PropertyType $Type -Force | Out-Null
        $script:ChangedCount++
        Write-Log ("{0}: Set {1} = {2}." -f $Browser, $Name, $expectedValue) 'INFO'
    }
    else {
        Write-Log ("{0}: {1} is already correctly configured." -f $Browser, $Name) 'INFO'
    }

    $verifiedValue = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
    if ([string]$verifiedValue -ne [string]$expectedValue) {
        throw ("{0}: Verification failed for {1}. Expected '{2}', found '{3}'." -f $Browser, $Name, $expectedValue, $verifiedValue)
    }

    $script:VerifiedCount++
}

function Remove-UnwantedPolicyValues {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Browser,
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string[]]$AllowedNames
    )

    if (-not (Test-Path -LiteralPath $Path)) { return }

    $properties = @(
        (Get-ItemProperty -LiteralPath $Path -ErrorAction Stop).PSObject.Properties |
        Where-Object { $_.Name -notmatch '^PS(Path|ParentPath|ChildName|Drive|Provider)$' }
    )

    foreach ($property in $properties) {
        if ($property.Name -notin $AllowedNames) {
            Remove-ItemProperty -LiteralPath $Path -Name $property.Name -Force -ErrorAction Stop
            $script:ChangedCount++
            Write-Log ("{0}: Removed unwanted startup URL policy entry '{1}'." -f $Browser, $property.Name) 'INFO'
        }
    }
}

function Get-OptionalRegistryValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name
    )

    try {
        return Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
    }
    catch {
        return $null
    }
}

function Get-ChromeDefaultAssociationRegistration {
    [CmdletBinding()]
    param()

    $clientRoots = @(
        'HKLM:\SOFTWARE\Clients\StartMenuInternet',
        'HKLM:\SOFTWARE\WOW6432Node\Clients\StartMenuInternet'
    )

    foreach ($clientRoot in $clientRoots) {
        if (-not (Test-Path -LiteralPath $clientRoot)) { continue }

        foreach ($client in @(Get-ChildItem -LiteralPath $clientRoot -ErrorAction SilentlyContinue)) {
            $capabilitiesPath = Join-Path $client.PSPath 'Capabilities'
            if (-not (Test-Path -LiteralPath $capabilitiesPath)) { continue }

            $applicationName = [string](Get-OptionalRegistryValue -Path $capabilitiesPath -Name 'ApplicationName')
            if ($client.PSChildName -notmatch '(?i)chrome' -and $applicationName -notmatch '(?i)google chrome') {
                continue
            }

            $urlPath = Join-Path $capabilitiesPath 'URLAssociations'
            $filePath = Join-Path $capabilitiesPath 'FileAssociations'
            $httpProgId = [string](Get-OptionalRegistryValue -Path $urlPath -Name 'http')
            $httpsProgId = [string](Get-OptionalRegistryValue -Path $urlPath -Name 'https')
            $htmProgId = [string](Get-OptionalRegistryValue -Path $filePath -Name '.htm')
            $htmlProgId = [string](Get-OptionalRegistryValue -Path $filePath -Name '.html')

            $missingProgIds = @(
                @($httpProgId,$httpsProgId,$htmProgId,$htmlProgId) |
                    Where-Object { [string]::IsNullOrWhiteSpace($_) }
            )
            if ($missingProgIds.Count -gt 0) {
                continue
            }

            return [pscustomobject][ordered]@{
                ApplicationName = if ([string]::IsNullOrWhiteSpace($applicationName)) { 'Google Chrome' } else { $applicationName }
                HttpProgId      = $httpProgId
                HttpsProgId     = $httpsProgId
                HtmProgId       = $htmProgId
                HtmlProgId      = $htmlProgId
                RegistryPath    = $capabilitiesPath
            }
        }
    }

    return $null
}

function Set-ChromeDefaultBrowserPolicy {
    [CmdletBinding()]
    param()

    $registration = Get-ChromeDefaultAssociationRegistration
    if ($null -eq $registration) {
        throw 'Google Chrome is not installed with complete HTTP, HTTPS, .htm, and .html application registrations; Windows default-browser policy cannot be configured safely.'
    }

    $xmlDirectory = Split-Path -Parent $script:DefaultAssociationsPath
    if (-not (Test-Path -LiteralPath $xmlDirectory -PathType Container)) {
        New-Item -Path $xmlDirectory -ItemType Directory -Force | Out-Null
    }

    $applicationName = [Security.SecurityElement]::Escape([string]$registration.ApplicationName)
    $httpProgId = [Security.SecurityElement]::Escape([string]$registration.HttpProgId)
    $httpsProgId = [Security.SecurityElement]::Escape([string]$registration.HttpsProgId)
    $htmProgId = [Security.SecurityElement]::Escape([string]$registration.HtmProgId)
    $htmlProgId = [Security.SecurityElement]::Escape([string]$registration.HtmlProgId)
    $xml = @"
<?xml version="1.0" encoding="UTF-8"?>
<DefaultAssociations Version="1">
  <Association Identifier=".htm" ProgId="$htmProgId" ApplicationName="$applicationName" Suggested="false" />
  <Association Identifier=".html" ProgId="$htmlProgId" ApplicationName="$applicationName" Suggested="false" />
  <Association Identifier="http" ProgId="$httpProgId" ApplicationName="$applicationName" Suggested="false" />
  <Association Identifier="https" ProgId="$httpsProgId" ApplicationName="$applicationName" Suggested="false" />
</DefaultAssociations>
"@

    $existingXml = if (Test-Path -LiteralPath $script:DefaultAssociationsPath -PathType Leaf) {
        [IO.File]::ReadAllText($script:DefaultAssociationsPath)
    }
    else { $null }

    if ($existingXml -cne $xml) {
        [IO.File]::WriteAllText($script:DefaultAssociationsPath, $xml, (New-Object Text.UTF8Encoding($false)))
        $script:ChangedCount++
        Write-Log ("Windows: Wrote Chrome default-browser associations to {0}." -f $script:DefaultAssociationsPath) 'INFO'
    }
    else {
        Write-Log 'Windows: Chrome default-browser associations XML is already current.' 'INFO'
    }

    [xml]$verifiedXml = Get-Content -LiteralPath $script:DefaultAssociationsPath -Raw -ErrorAction Stop
    $verifiedAssociations = @($verifiedXml.DefaultAssociations.Association)
    foreach ($identifier in @('.htm','.html','http','https')) {
        if (@($verifiedAssociations | Where-Object { [string]$_.Identifier -eq $identifier }).Count -ne 1) {
            throw "Default-browser association verification failed for '$identifier'."
        }
    }

    $windowsPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'
    Set-PolicyValue -Browser 'Windows' -Path $windowsPolicyPath -Name 'DefaultAssociationsConfiguration' -Value $script:DefaultAssociationsPath -Type String

    $script:DefaultBrowserConfigured = $true
    $script:DefaultBrowserProgIds = [pscustomobject][ordered]@{
        Http  = [string]$registration.HttpProgId
        Https = [string]$registration.HttpsProgId
        Htm   = [string]$registration.HtmProgId
        Html  = [string]$registration.HtmlProgId
    }
    Write-Log 'Windows: Verified Google Chrome default-browser policy. It will be applied for users at sign-in.' 'SUCCESS'
}

function Add-SharedTextLine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line,
        [int]$MaximumAttempts = 10
    )

    for ($attempt = 1; $attempt -le $MaximumAttempts; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [System.IO.File]::Open(
                $Path,
                [System.IO.FileMode]::Append,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
            $writer.WriteLine($Line)
            $writer.Flush()
            return
        }
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) { throw }
            Start-Sleep -Milliseconds (250 * $attempt)
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }
}

function Write-Telemetry {
    $endTime = Get-Date
    $event = [pscustomobject][ordered]@{
        EventType       = 'maintenance.execution'
        EventDataset    = 'compton.maintenance.script17'
        ComputerName    = $script:ComputerName
        ScriptName      = $script:ScriptName
        ScriptVersion   = $script:ScriptVersion
        RunId           = $script:RunId
        Status          = $script:Status
        ExitCode        = $script:ExitCode
        StartTime       = $script:StartTime.ToString('o')
        EndTime         = $endTime.ToString('o')
        DurationSeconds = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 2)
        Timestamp       = $endTime.ToUniversalTime().ToString('o')
        HomepageUrl     = $HomepageUrl
        ChangedCount    = $script:ChangedCount
        VerifiedCount   = $script:VerifiedCount
        ChromeSignin                 = 'disabled'
        ChromeSync                   = 'disabled'
        ChromeSigninInterception     = 'disabled'
        ChromeProfilePicker          = 'disabled'
        ChromePromotionalTabs        = 'disabled'
        ChromeDefaultBrowserPrompt   = 'disabled'
        ChromePolicyScope            = 'HKLM-AllUsers'
        DefaultBrowser               = 'Google Chrome'
        DefaultBrowserConfigured     = $script:DefaultBrowserConfigured
        DefaultAssociationsPath      = $script:DefaultAssociationsPath
        DefaultBrowserProgIds        = $script:DefaultBrowserProgIds
        DefaultBrowserApplyTiming    = 'UserSignIn'
        LogPath                      = $script:LogPath
    }

    $json = $event | ConvertTo-Json -Depth 5 -Compress
    Add-SharedTextLine -Path $script:TelemetryPath -Line $json
    $event | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:LatestTelemetryPath -Encoding UTF8 -Force
}

try {
    Assert-Administrator
    Write-Log ("Starting browser homepage configuration. Version={0}; Homepage={1}; RunId={2}" -f $script:ScriptVersion, $HomepageUrl, $script:RunId) 'INFO'

    if (-not $PSCmdlet.ShouldProcess($script:ComputerName, "Set Firefox, Chrome, and Edge homepage policies to $HomepageUrl")) {
        $script:Status = 'what_if'
        $script:ExitCode = 0
        return
    }

    # Google Chrome machine policies.
    $chromePath = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    $chromeStartupPath = Join-Path $chromePath 'RestoreOnStartupURLs'
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'HomepageLocation' -Value $HomepageUrl -Type String
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'HomepageIsNewTabPage' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'ShowHomeButton' -Value 1 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'RestoreOnStartup' -Value 4 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromeStartupPath -Name '1' -Value $HomepageUrl -Type String
    Remove-UnwantedPolicyValues -Browser 'Chrome' -Path $chromeStartupPath -AllowedNames @('1')

    # Disable Chrome browser/profile sign-in and sync prompts. This does not
    # block users from signing in to websites in Chrome.
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'BrowserSignin' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'ForceBrowserSignin' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'SyncDisabled' -Value 1 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'SigninInterceptionEnabled' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'ProfilePickerOnStartupAvailability' -Value 1 -Type DWord

    # Suppress Chrome's full-tab onboarding/promotional content (including the
    # sign-in / "stay signed out" first-run experience) and stop Chrome from
    # asking users to make it the Windows default browser.
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'PromotionalTabsEnabled' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Chrome' -Path $chromePath -Name 'DefaultBrowserSettingEnabled' -Value 0 -Type DWord

    # Use the supported Windows default-associations policy rather than writing
    # protected per-user UserChoice hashes. This applies Chrome at user sign-in.
    Set-ChromeDefaultBrowserPolicy

    # Microsoft Edge machine policies.
    $edgePath = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
    $edgeStartupPath = Join-Path $edgePath 'RestoreOnStartupURLs'
    Set-PolicyValue -Browser 'Edge' -Path $edgePath -Name 'HomepageLocation' -Value $HomepageUrl -Type String
    Set-PolicyValue -Browser 'Edge' -Path $edgePath -Name 'HomepageIsNewTabPage' -Value 0 -Type DWord
    Set-PolicyValue -Browser 'Edge' -Path $edgePath -Name 'ShowHomeButton' -Value 1 -Type DWord
    Set-PolicyValue -Browser 'Edge' -Path $edgePath -Name 'RestoreOnStartup' -Value 4 -Type DWord
    Set-PolicyValue -Browser 'Edge' -Path $edgeStartupPath -Name '1' -Value $HomepageUrl -Type String
    Remove-UnwantedPolicyValues -Browser 'Edge' -Path $edgeStartupPath -AllowedNames @('1')

    # Mozilla Firefox machine policies.
    $firefoxHomepagePath = 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\Homepage'
    Set-PolicyValue -Browser 'Firefox' -Path $firefoxHomepagePath -Name 'URL' -Value $HomepageUrl -Type String
    Set-PolicyValue -Browser 'Firefox' -Path $firefoxHomepagePath -Name 'Locked' -Value 1 -Type DWord
    Set-PolicyValue -Browser 'Firefox' -Path $firefoxHomepagePath -Name 'StartPage' -Value 'homepage' -Type String

    $script:Status = 'success'
    $script:ExitCode = 0
    Write-Log ("Browser policies completed successfully. Changed={0}; Verified={1}. Close and reopen each browser to apply the policies." -f $script:ChangedCount, $script:VerifiedCount) 'SUCCESS'
}
catch {
    $script:Status = 'failed'
    $script:ExitCode = 1
    try { Write-Log ("Browser policy configuration failed: {0}" -f $_.Exception.Message) 'ERROR' }
    catch { Write-Error $_.Exception.Message }
}
finally {
    try { Write-Telemetry }
    catch { try { Write-Log ("Telemetry write failed: {0}" -f $_.Exception.Message) 'WARNING' } catch {} }
}

exit $script:ExitCode
'@
    }
    Honorlock = [ordered]@{
        FileName = '18_Install_Honorlock_Chrome_Extension.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
# ScriptName: 18_Install_Honorlock_Chrome_Extension.ps1
# ScriptVersion: 1.2.0
# LastUpdated: 2026-08-27
# Changes: v1.2.0 adds Building/Lab/DeviceIdentifier and target-scope telemetry
#          for scalable Honorlock deployment dashboards as additional labs are added.
#          v1.1.2 updates the internal script identity, log names, and telemetry
#          dataset after renaming the file from script 20 to script 18.
#          v1.1.1 corrects the computer-name pattern array that caused a
#          PowerShell parser error.
# Purpose: Force-install the Honorlock Chrome extension machine-wide through
#          Google Chrome enterprise policy without overwriting other forced
#          extension entries. Deployment can be limited to configured computer
#          name prefixes or wildcard patterns.

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param(
    [string]$LogFolder = 'C:\Logs',

    # Leave empty to target every computer. Examples:
    # @('DEMO-720-*')
    # @('DEMO-720-*','DEMO-762-*','DEMO-564*')
    [string[]]$ComputerNamePatterns = @(
        'DEMO-611*',
        'DEMO-249*'
    )
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:ScriptName = '18_Install_Honorlock_Chrome_Extension.ps1'
$script:ScriptVersion = '1.2.0'
$script:ComputerName = $env:COMPUTERNAME
$script:StartTime = Get-Date
$script:RunId = [guid]::NewGuid().Guid
$script:Status = 'failed'
$script:ExitCode = 1
$script:PolicyChanged = $false
$script:PolicyVerified = $false
$script:PolicyValueName = $null
$script:Targeted = $false
$script:MatchedComputerPattern = $null
$script:OverallResult = 'NotStarted'
$script:Building = $null
$script:Lab = $null
$script:DeviceIdentifier = $null

$script:HonorlockExtensionId = 'hnbmpkmhjackfpkpcbapafmpepgmmddc'
$script:ChromeUpdateUrl = 'https://clients2.google.com/service/update2/crx'
$script:ForceInstallValue = '{0};{1}' -f $script:HonorlockExtensionId, $script:ChromeUpdateUrl
$script:ForceListPath = 'HKLM:\SOFTWARE\Policies\Google\Chrome\ExtensionInstallForcelist'

$script:LogPath = Join-Path $LogFolder '18_Install_Honorlock_Chrome_Extension.log'
$script:LatestTelemetryPath = Join-Path $LogFolder '18_Install_Honorlock_Chrome_Extension.latest.json'
$script:TelemetryPath = Join-Path $LogFolder 'Maintenance-Telemetry.ndjson'

function Write-Log {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','SUCCESS','WARNING','ERROR')][string]$Level = 'INFO'
    )

    if (-not (Test-Path -LiteralPath $LogFolder -PathType Container)) {
        New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null
    }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $script:ComputerName, $Level, $Message
    $color = switch ($Level) {
        'SUCCESS' { 'Green' }
        'WARNING' { 'Yellow' }
        'ERROR'   { 'Red' }
        default   { 'Cyan' }
    }

    Write-Host $line -ForegroundColor $color
    Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
}

function Assert-Administrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'This script must run elevated or as Local System.'
    }

    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Run this script with 64-bit PowerShell so the Chrome policy is written to the correct registry view.'
    }
}

function Get-ComputerLocation {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ComputerName)

    # Common Compton naming pattern:
    #   DEMO-634   -> Building=EXAMPLE1, Lab=DEMO-720, DeviceIdentifier=13
    #   DEMO-922  -> Building=DEMO, Lab=DEMO-611, DeviceIdentifier=015
    # Preserve a useful fallback for names that do not follow that pattern.
    if ($ComputerName -match '^(?<Building>[^-]+)-(?<Room>[^-]+)-(?<Device>.+)$') {
        return [pscustomobject][ordered]@{
            Building         = [string]$Matches.Building
            Lab              = '{0}-{1}' -f $Matches.Building, $Matches.Room
            DeviceIdentifier = [string]$Matches.Device
        }
    }

    return [pscustomobject][ordered]@{
        Building         = $null
        Lab              = $null
        DeviceIdentifier = $ComputerName
    }
}

function Get-MatchedComputerPattern {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowEmptyCollection()][string[]]$Patterns
    )

    $configuredPatterns = @(
        $Patterns | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    # An empty list intentionally targets all computers.
    if ($configuredPatterns.Count -eq 0) {
        return '*'
    }

    foreach ($pattern in $configuredPatterns) {
        if ($Name -like $pattern) {
            return [string]$pattern
        }
    }

    return $null
}

function Get-ForceListProperties {
    if (-not (Test-Path -LiteralPath $script:ForceListPath)) {
        return @()
    }

    return @(
        (Get-ItemProperty -LiteralPath $script:ForceListPath -ErrorAction Stop).PSObject.Properties |
        Where-Object { $_.Name -notmatch '^PS(Path|ParentPath|ChildName|Drive|Provider)$' }
    )
}

function Set-HonorlockForceInstallPolicy {
    if (-not (Test-Path -LiteralPath $script:ForceListPath)) {
        New-Item -Path $script:ForceListPath -Force | Out-Null
        Write-Log ("Created Chrome force-install policy path: {0}" -f $script:ForceListPath) 'INFO'
    }

    $properties = @(Get-ForceListProperties)
    $extensionPattern = '^{0}(;|$)' -f [regex]::Escape($script:HonorlockExtensionId)
    $existingProperty = @(
        $properties | Where-Object { [string]$_.Value -match $extensionPattern }
    ) | Select-Object -First 1

    if ($null -ne $existingProperty) {
        $script:PolicyValueName = [string]$existingProperty.Name
        if ([string]$existingProperty.Value -ne $script:ForceInstallValue) {
            New-ItemProperty -LiteralPath $script:ForceListPath -Name $script:PolicyValueName `
                -Value $script:ForceInstallValue -PropertyType String -Force | Out-Null
            $script:PolicyChanged = $true
            Write-Log ("Updated existing Honorlock force-install entry '{0}'." -f $script:PolicyValueName) 'INFO'
        }
        else {
            Write-Log ("Honorlock is already present in Chrome's force-install policy as entry '{0}'." -f $script:PolicyValueName) 'INFO'
        }
    }
    else {
        $usedNumbers = @(
            $properties |
            Where-Object { $_.Name -match '^\d+$' } |
            ForEach-Object { [int]$_.Name }
        )

        $nextNumber = 1
        while ($usedNumbers -contains $nextNumber) {
            $nextNumber++
        }

        $script:PolicyValueName = [string]$nextNumber
        New-ItemProperty -LiteralPath $script:ForceListPath -Name $script:PolicyValueName `
            -Value $script:ForceInstallValue -PropertyType String -Force | Out-Null
        $script:PolicyChanged = $true
        Write-Log ("Added Honorlock to Chrome's force-install policy as entry '{0}'." -f $script:PolicyValueName) 'INFO'
    }

    $verifiedProperties = @(Get-ForceListProperties)
    $verified = @(
        $verifiedProperties | Where-Object { [string]$_.Value -eq $script:ForceInstallValue }
    )

    if ($verified.Count -lt 1) {
        throw 'Honorlock force-install policy verification failed after the registry update.'
    }

    $script:PolicyVerified = $true
    Write-Log ("Verified Honorlock force-install policy. ExtensionId={0}; Entry={1}" -f $script:HonorlockExtensionId, $script:PolicyValueName) 'SUCCESS'
}

function Add-SharedTextLine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line,
        [int]$MaximumAttempts = 10
    )

    for ($attempt = 1; $attempt -le $MaximumAttempts; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [System.IO.File]::Open(
                $Path,
                [System.IO.FileMode]::Append,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
            $writer.WriteLine($Line)
            $writer.Flush()
            return
        }
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) { throw }
            Start-Sleep -Milliseconds (250 * $attempt)
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }
}

function Write-Telemetry {
    $endTime = Get-Date
    $installState = switch ($script:OverallResult) {
        'PolicyConfigured' { 'Policy configured; Chrome installs/updates the extension at policy refresh or browser startup.' }
        'NotTargeted'      { 'Skipped because the computer name did not match the configured pattern list.' }
        'WhatIf'           { 'WhatIf evaluation only; no policy changes were made.' }
        'Failed'           { 'Policy deployment failed. Review the text log.' }
        default            { 'No completed deployment result was recorded.' }
    }

    $event = [pscustomobject][ordered]@{
        EventType       = 'maintenance.execution'
        EventDataset    = 'compton.maintenance.script18'
        ComputerName    = $script:ComputerName
        Building        = $script:Building
        Lab             = $script:Lab
        DeviceIdentifier = $script:DeviceIdentifier
        ScriptName      = $script:ScriptName
        ScriptVersion   = $script:ScriptVersion
        RunId           = $script:RunId
        Status          = $script:Status
        ExitCode        = $script:ExitCode
        StartTime       = $script:StartTime.ToString('o')
        EndTime         = $endTime.ToString('o')
        DurationSeconds = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 2)
        Timestamp       = $endTime.ToUniversalTime().ToString('o')
        Browser         = 'Google Chrome'
        ExtensionName   = 'Honorlock'
        ExtensionId     = $script:HonorlockExtensionId
        PolicyChanged   = $script:PolicyChanged
        PolicyVerified  = $script:PolicyVerified
        PolicyValueName = $script:PolicyValueName
        ComputerNamePatterns = @($ComputerNamePatterns)
        TargetPatternCount   = @($ComputerNamePatterns | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count
        TargetScope          = if (@($ComputerNamePatterns | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -eq 0) { 'AllComputers' } else { 'ConfiguredPatterns' }
        Targeted        = $script:Targeted
        MatchedPattern  = $script:MatchedComputerPattern
        OverallResult   = $script:OverallResult
        InstallState    = $installState
        LogPath         = $script:LogPath
    }

    $json = $event | ConvertTo-Json -Depth 5 -Compress
    Add-SharedTextLine -Path $script:TelemetryPath -Line $json
    $event | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $script:LatestTelemetryPath -Encoding UTF8 -Force
}

try {
    Write-Log ("Starting Honorlock Chrome extension policy deployment. Version={0}; RunId={1}" -f $script:ScriptVersion, $script:RunId) 'INFO'

    $location = Get-ComputerLocation -ComputerName $script:ComputerName
    $script:Building = $location.Building
    $script:Lab = $location.Lab
    $script:DeviceIdentifier = $location.DeviceIdentifier

    $script:MatchedComputerPattern = Get-MatchedComputerPattern `
        -Name $script:ComputerName `
        -Patterns $ComputerNamePatterns

    if ([string]::IsNullOrWhiteSpace($script:MatchedComputerPattern)) {
        $script:Targeted = $false
        $script:OverallResult = 'NotTargeted'
        $script:Status = 'success'
        $script:ExitCode = 0
        $configuredText = if (@($ComputerNamePatterns).Count -gt 0) {
            @($ComputerNamePatterns) -join ', '
        }
        else {
            '(none)'
        }
        Write-Log ("Computer '{0}' does not match the configured pattern list [{1}]. No changes were made." -f $script:ComputerName, $configuredText) 'INFO'
        return
    }

    $script:Targeted = $true
    Write-Log ("Computer is targeted. Matched pattern: {0}" -f $script:MatchedComputerPattern) 'SUCCESS'
    Assert-Administrator

    if (-not $PSCmdlet.ShouldProcess($script:ComputerName, 'Force-install the Honorlock extension in Google Chrome for all users')) {
        $script:Status = 'what_if'
        $script:ExitCode = 0
        $script:OverallResult = 'WhatIf'
        return
    }

    Set-HonorlockForceInstallPolicy

    $script:Status = 'success'
    $script:ExitCode = 0
    $script:OverallResult = 'PolicyConfigured'
    Write-Log 'Honorlock policy deployment completed. Chrome will install or update the extension when policy refreshes or Chrome next starts.' 'SUCCESS'
}
catch {
    $script:Status = 'failed'
    $script:ExitCode = 1
    $script:OverallResult = 'Failed'
    try { Write-Log ("Honorlock policy deployment failed: {0}" -f $_.Exception.Message) 'ERROR' }
    catch { Write-Error $_.Exception.Message }
}
finally {
    try { Write-Telemetry }
    catch { try { Write-Log ("Telemetry write failed: {0}" -f $_.Exception.Message) 'WARNING' } catch {} }
}

exit $script:ExitCode
'@
    }
    StellariumLocation = [ordered]@{
        FileName = 'Embedded_Stellarium_Location_Services.ps1'
        # Plain-text source is intentionally embedded for maintainability.
        Source = @'
#requires -Version 5.1
#requires -RunAsAdministrator
<#
.SYNOPSIS
    Enables Windows 11 Location Services for Stellarium on approved computers.

.DESCRIPTION
    Runs only when the computer name matches an approved prefix pattern. Clears
    the local policies that disable location and sensors, enables device and
    desktop-application location access, configures the Geolocation Service for
    trigger start, and verifies the resulting registry configuration.

    This script is designed to run as SYSTEM from the Compton College weekly
    maintenance task framework. Machine-level app-location policy is used so
    the setting applies to interactive users rather than the SYSTEM profile.

.NOTES
    ScriptName:    19_Stellarium_Location_Services.ps1
    ScriptVersion: 1.0.0
    LastUpdated:   2026-09-02
    Targets:       DEMO-611* and DEMO-980*
    Designed for:  Windows PowerShell 5.1 / Windows 11
#>

[CmdletBinding()]
param(
    [string[]]$TargetComputerPatterns = @('DEMO-611*', 'DEMO-980*'),
    [string]$LogDirectory = 'C:\Logs'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$ScriptName = '19_Stellarium_Location_Services.ps1'
$ScriptVersion = '1.0.0'
$RunId = [guid]::NewGuid().Guid
$StartTime = Get-Date
$ComputerName = [string]$env:COMPUTERNAME
$LogPath = Join-Path $LogDirectory '19_Stellarium_Location_Services.log'
$LatestPath = Join-Path $LogDirectory '19_Stellarium_Location_Services.latest.json'
$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$Changes = New-Object System.Collections.Generic.List[string]
$WarningCount = 0
$ErrorCount = 0
$Status = 'Success'
$ExitCode = 0
$FailureMessage = $null
$MatchedPattern = $null

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -Force | Out-Null
    }
}

function Add-SharedTextLine {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Line,
        [int]$MaximumAttempts = 10
    )

    for ($attempt = 1; $attempt -le $MaximumAttempts; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [System.IO.File]::Open(
                $Path,
                [System.IO.FileMode]::Append,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            $writer = [System.IO.StreamWriter]::new($stream, [System.Text.UTF8Encoding]::new($false))
            $writer.WriteLine($Line)
            $writer.Flush()
            return
        }
        catch [System.IO.IOException] {
            if ($attempt -ge $MaximumAttempts) { throw }
            Start-Sleep -Milliseconds (150 * $attempt)
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'ACTION', 'OK', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )

    if ($Level -eq 'WARN') { $script:WarningCount++ }
    if ($Level -eq 'ERROR') { $script:ErrorCount++ }

    $line = '{0} [{1}] [{2}] {3}' -f `
        (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $ComputerName, $Level, $Message

    try {
        Ensure-Directory -Path $LogDirectory
        Add-SharedTextLine -Path $LogPath -Line $line
    }
    catch {}

    $color = switch ($Level) {
        'ACTION' { 'Yellow' }
        'OK'     { 'Green' }
        'WARN'   { 'DarkYellow' }
        'ERROR'  { 'Red' }
        default  { 'Cyan' }
    }
    Write-Host $line -ForegroundColor $color
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-RequiredRegistryValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$Value,
        [Parameter(Mandatory)][ValidateSet('DWord', 'String')][string]$PropertyType
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
        [void]$Changes.Add("Created registry key $Path")
    }

    $currentValue = $null
    $valueExists = $false
    try {
        $currentValue = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
        $valueExists = $true
    }
    catch {}

    if (-not $valueExists -or [string]$currentValue -cne [string]$Value) {
        New-ItemProperty `
            -Path $Path `
            -Name $Name `
            -PropertyType $PropertyType `
            -Value $Value `
            -Force | Out-Null

        [void]$Changes.Add("Set $Path\$Name to $Value")
        Write-Log -Level 'ACTION' -Message "Set registry value $Path\$Name to $Value."
    }
    else {
        Write-Log -Message "Registry value is already correct: $Path\$Name"
    }
}

function Test-RegistryValue {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)]$ExpectedValue
    )

    try {
        $actualValue = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
        return ([string]$actualValue -ceq [string]$ExpectedValue)
    }
    catch {
        return $false
    }
}

function Write-ExecutionRecord {
    $endTime = Get-Date
    $record = [ordered]@{
        EventType        = 'maintenance.stellarium_location_services'
        SchemaVersion    = 1
        ComputerName     = $ComputerName
        ScriptName       = $ScriptName
        ScriptVersion    = $ScriptVersion
        RunId            = $RunId
        Status           = $Status
        ExitCode         = $ExitCode
        StartTime        = $StartTime.ToUniversalTime().ToString('o')
        EndTime          = $endTime.ToUniversalTime().ToString('o')
        DurationSeconds  = [math]::Round(($endTime - $StartTime).TotalSeconds, 3)
        TargetPatterns   = @($TargetComputerPatterns)
        MatchedPattern   = $MatchedPattern
        Changes          = @($Changes | ForEach-Object { $_ })
        WarningCount     = $WarningCount
        ErrorCount       = $ErrorCount
        FailureMessage   = $FailureMessage
        Timestamp        = $endTime.ToUniversalTime().ToString('o')
    }

    try {
        Ensure-Directory -Path $LogDirectory
        $record | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $LatestPath -Encoding UTF8 -Force
        Add-SharedTextLine -Path $TelemetryPath -Line ($record | ConvertTo-Json -Depth 6 -Compress)
    }
    catch {
        Write-Log -Level 'WARN' -Message "Unable to write JSON telemetry: $($_.Exception.Message)"
    }
}

Write-Log -Message "Starting $ScriptName version $ScriptVersion. RunId=$RunId"

try {
    if ([string]::IsNullOrWhiteSpace($ComputerName)) {
        throw 'The computer name could not be determined.'
    }

    foreach ($pattern in $TargetComputerPatterns) {
        if (-not [string]::IsNullOrWhiteSpace($pattern) -and $ComputerName -like $pattern) {
            $MatchedPattern = $pattern
            break
        }
    }

    if ($null -eq $MatchedPattern) {
        $Status = 'SkippedNotTargeted'
        Write-Log -Level 'OK' -Message (
            "Computer is not targeted. Configured patterns: {0}. No changes were made." -f
            ($TargetComputerPatterns -join ', ')
        )
    }
    else {
        Write-Log -Message "Computer matched target pattern '$MatchedPattern'."

        if (-not (Test-IsAdministrator)) {
            throw 'This script must run as Administrator or SYSTEM.'
        }

        $locationPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors'
        $appPrivacyPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy'
        $locationConfigPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\lfsvc\Service\Configuration'
        $deviceConsentPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'
        $desktopConsentPath = Join-Path $deviceConsentPath 'NonPackaged'

        # A value of 0 leaves each "Turn off" policy disabled.
        Set-RequiredRegistryValue -Path $locationPolicyPath -Name 'DisableLocation' -Value 0 -PropertyType DWord
        Set-RequiredRegistryValue -Path $locationPolicyPath -Name 'DisableSensors' -Value 0 -PropertyType DWord
        Set-RequiredRegistryValue -Path $locationPolicyPath -Name 'DisableWindowsLocationProvider' -Value 0 -PropertyType DWord

        # Force-allow location for apps so the setting applies to every user,
        # including when this maintenance script runs under SYSTEM.
        Set-RequiredRegistryValue -Path $appPrivacyPolicyPath -Name 'LetAppsAccessLocation' -Value 1 -PropertyType DWord

        # Enable the Windows location master switch and desktop-app consent.
        Set-RequiredRegistryValue -Path $locationConfigPath -Name 'Status' -Value 1 -PropertyType DWord
        Set-RequiredRegistryValue -Path $deviceConsentPath -Name 'Value' -Value 'Allow' -PropertyType String
        Set-RequiredRegistryValue -Path $desktopConsentPath -Name 'Value' -Value 'Allow' -PropertyType String

        $service = Get-Service -Name 'lfsvc' -ErrorAction Stop
        Set-Service -Name 'lfsvc' -StartupType Manual -ErrorAction Stop
        if ($service.Status -ne 'Running') {
            Start-Service -Name 'lfsvc' -ErrorAction Stop
            [void]$Changes.Add('Started the Geolocation Service (lfsvc)')
            Write-Log -Level 'ACTION' -Message 'Started the Geolocation Service (lfsvc).'
        }
        else {
            Write-Log -Message 'The Geolocation Service (lfsvc) is already running.'
        }

        $verificationChecks = @(
            [pscustomobject]@{ Path=$locationPolicyPath; Name='DisableLocation'; Expected=0 },
            [pscustomobject]@{ Path=$locationPolicyPath; Name='DisableSensors'; Expected=0 },
            [pscustomobject]@{ Path=$locationPolicyPath; Name='DisableWindowsLocationProvider'; Expected=0 },
            [pscustomobject]@{ Path=$appPrivacyPolicyPath; Name='LetAppsAccessLocation'; Expected=1 },
            [pscustomobject]@{ Path=$locationConfigPath; Name='Status'; Expected=1 },
            [pscustomobject]@{ Path=$deviceConsentPath; Name='Value'; Expected='Allow' },
            [pscustomobject]@{ Path=$desktopConsentPath; Name='Value'; Expected='Allow' }
        )

        $failedChecks = @(
            foreach ($check in $verificationChecks) {
                if (-not (Test-RegistryValue -Path $check.Path -Name $check.Name -ExpectedValue $check.Expected)) {
                    "$($check.Path)\$($check.Name)"
                }
            }
        )

        if ($failedChecks.Count -gt 0) {
            throw "Location Services verification failed for: $($failedChecks -join ', ')"
        }

        Write-Log -Level 'OK' -Message "Windows Location Services configuration is enabled and verified. Changes=$($Changes.Count)"
    }
}
catch {
    $Status = 'Failed'
    $ExitCode = 2
    $FailureMessage = $_.Exception.Message
    Write-Log -Level 'ERROR' -Message "Unable to enable Windows Location Services: $FailureMessage"
}
finally {
    Write-ExecutionRecord
    Write-Log -Message "Completed. Status=$Status ExitCode=$ExitCode RunId=$RunId"
}

exit $ExitCode
'@
    }
}

function Write-RunnerLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','SUCCESS','WARNING','ERROR')][string]$Level = 'INFO'
    )

    if (-not (Test-Path -LiteralPath $LogDirectory -PathType Container)) {
        New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
    }

    $computer = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $line = '{0} [{1}] [{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $computer, $Level, $Message
    $logWritten = $false
    $lastLogException = $null
    for ($attempt = 1; $attempt -le 10 -and -not $logWritten; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [System.IO.FileStream]::new(
                $RunnerLogPath,
                [System.IO.FileMode]::Append,
                [System.IO.FileAccess]::Write,
                [System.IO.FileShare]::ReadWrite
            )
            $writer = [System.IO.StreamWriter]::new(
                $stream,
                [System.Text.UTF8Encoding]::new($false)
            )
            $writer.WriteLine($line)
            $writer.Flush()
            $logWritten = $true
        }
        catch [System.IO.IOException] {
            $lastLogException = $_.Exception
            if ($attempt -lt 10) { Start-Sleep -Milliseconds 150 }
        }
        catch {
            $lastLogException = $_.Exception
            break
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }

    if (-not $logWritten) {
        $fallbackLogPath = Join-Path $LogDirectory (
            '{0}-04_Sunday_Lab_Application_Maintenance-{1}.log' -f $computer, $RunnerRunId
        )
        try {
            [System.IO.File]::AppendAllText(
                $fallbackLogPath,
                $line + [Environment]::NewLine,
                [System.Text.UTF8Encoding]::new($false)
            )
            Write-Warning "Primary runner log was locked; wrote this entry to $fallbackLogPath"
        }
        catch {
            Write-Warning "Unable to write runner log entry. Primary error: $($lastLogException.Message); fallback error: $($_.Exception.Message)"
        }
    }
    Write-Host $line -ForegroundColor $(switch ($Level) {
        'SUCCESS' { 'Green' }
        'WARNING' { 'Yellow' }
        'ERROR'   { 'Red' }
        default   { 'Cyan' }
    })
}

function Write-RunnerSection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$SectionId,
        [Parameter(Mandatory)][int]$SectionNumber,
        [Parameter(Mandatory)][int]$SectionCount,
        [Parameter(Mandatory)][bool]$Enabled
    )

    $border = '=' * 72
    $state = if ($Enabled) { 'ENABLED' } else { 'DISABLED - SKIPPED' }
    $heading = 'SECTION {0:D2} OF {1:D2} - {2} [{3}]' -f `
        $SectionNumber, $SectionCount, $Title, $state

    Write-Host ''
    Write-Host $border -ForegroundColor Magenta
    Write-Host ("  {0}" -f $heading) -ForegroundColor Magenta
    Write-Host $border -ForegroundColor Magenta

    Write-RunnerLog `
        -Message ("Section boundary: Id={0}; Number={1}/{2}; Name={3}; State={4}" -f `
            $SectionId, $SectionNumber, $SectionCount, $Title, $state) `
        -Level 'INFO'
}

function Test-RunnerAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-ComputerMatchesAnyPattern {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [AllowEmptyCollection()][string[]]$Patterns = @()
    )

    if ($Patterns.Count -eq 0) {
        return $true
    }

    foreach ($pattern in $Patterns) {
        if (-not [string]::IsNullOrWhiteSpace($pattern) -and $ComputerName -like $pattern.Trim()) {
            return $true
        }
    }

    return $false
}

function Set-HonorlockChromeMachinePolicy {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][string[]]$ComputerNamePatterns = @()
    )

    $computerName = [string]$env:COMPUTERNAME
    if (-not (Test-ComputerMatchesAnyPattern -ComputerName $computerName -Patterns $ComputerNamePatterns)) {
        Write-RunnerLog -Message "Honorlock machine policy skipped because $computerName does not match the configured patterns."
        return
    }

    # HKLM Chrome policy applies to every Windows user and every Chrome profile.
    # ExtensionSettings is Chrome's current policy; the legacy force list is
    # retained for compatibility with older managed Chrome installations.
    $extensionId = 'hnbmpkmhjackfpkpcbapafmpepgmmddc'
    $updateUrl = 'https://clients2.google.com/service/update2/crx'
    $forceValue = "$extensionId;$updateUrl"
    $chromePolicyPath = 'HKLM:\SOFTWARE\Policies\Google\Chrome'
    $forceListPath = Join-Path $chromePolicyPath 'ExtensionInstallForcelist'

    New-Item -Path $chromePolicyPath -Force | Out-Null
    New-Item -Path $forceListPath -Force | Out-Null

    $forceListProperties = Get-ItemProperty -LiteralPath $forceListPath
    $matchingForceEntry = @(
        $forceListProperties.PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' -and [string]$_.Value -eq $forceValue }
    )

    if ($matchingForceEntry.Count -eq 0) {
        $usedSlots = @(
            $forceListProperties.PSObject.Properties |
                Where-Object { $_.Name -match '^\d+$' } |
                ForEach-Object { [int]$_.Name }
        )
        $slot = 1
        while ($usedSlots -contains $slot) { $slot++ }
        New-ItemProperty -LiteralPath $forceListPath -Name ([string]$slot) -Value $forceValue -PropertyType String -Force | Out-Null
    }

    $existingChromePolicy = Get-ItemProperty -LiteralPath $chromePolicyPath -ErrorAction SilentlyContinue
    $existingSettingsValue = if ($null -ne $existingChromePolicy) {
        $property = $existingChromePolicy.PSObject.Properties['ExtensionSettings']
        if ($null -ne $property) { $property.Value } else { $null }
    }
    else {
        $null
    }

    $existingSettingsJson = [string]$existingSettingsValue
    if ([string]::IsNullOrWhiteSpace($existingSettingsJson)) {
        $extensionSettings = [pscustomobject]@{}
    }
    else {
        try {
            $extensionSettings = $existingSettingsJson | ConvertFrom-Json -ErrorAction Stop
        }
        catch {
            throw "The existing Chrome ExtensionSettings policy is not valid JSON, so it was not overwritten. $($_.Exception.Message)"
        }
        if ($null -eq $extensionSettings) {
            $extensionSettings = [pscustomobject]@{}
        }
    }

    $honorlockSettings = [pscustomobject][ordered]@{
        installation_mode   = 'force_installed'
        update_url          = $updateUrl
        override_update_url = $true
    }
    $extensionSettings | Add-Member -MemberType NoteProperty -Name $extensionId -Value $honorlockSettings -Force
    $updatedSettingsJson = $extensionSettings | ConvertTo-Json -Depth 20 -Compress
    New-ItemProperty -LiteralPath $chromePolicyPath -Name 'ExtensionSettings' -Value $updatedSettingsJson -PropertyType String -Force | Out-Null

    $verifiedForceList = @(
        (Get-ItemProperty -LiteralPath $forceListPath).PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' -and [string]$_.Value -eq $forceValue }
    ).Count -gt 0
    $verifiedChromePolicy = Get-ItemProperty -LiteralPath $chromePolicyPath -ErrorAction Stop
    $verifiedSettingsJsonProperty = $verifiedChromePolicy.PSObject.Properties['ExtensionSettings']
    if ($null -eq $verifiedSettingsJsonProperty -or [string]::IsNullOrWhiteSpace([string]$verifiedSettingsJsonProperty.Value)) {
        throw 'Honorlock Chrome ExtensionSettings policy was not created.'
    }

    $verifiedSettingsObject = [string]$verifiedSettingsJsonProperty.Value |
        ConvertFrom-Json -ErrorAction Stop
    $verifiedExtensionProperty = $verifiedSettingsObject.PSObject.Properties[$extensionId]
    $verifiedSettings = if ($null -ne $verifiedExtensionProperty) {
        $verifiedExtensionProperty.Value
    }
    else {
        $null
    }

    if (-not $verifiedForceList -or $null -eq $verifiedSettings -or
        [string]$verifiedSettings.installation_mode -ne 'force_installed' -or
        [string]$verifiedSettings.update_url -ne $updateUrl) {
        throw 'Honorlock Chrome machine-policy verification failed.'
    }

    Write-RunnerLog -Message 'Verified Honorlock force-install policy in HKLM for all Windows users and Chrome profiles.' -Level 'SUCCESS'
}

function Write-EmbeddedSectionSource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Payload,
        [Parameter(Mandatory)][string]$Destination
    )

    if ($null -eq $Payload.Source) {
        throw "Embedded plain-text source is missing for $($Payload.FileName)."
    }

    $sourceText = [string]$Payload.Source
    while ($sourceText.Length -gt 0 -and
           ([int][char]$sourceText[0] -in @(0xFEFF, 0x200B, 0x2060))) {
        $sourceText = $sourceText.Substring(1)
    }

    # Windows PowerShell requires an advanced script's attribute/param block to
    # be the first parsed statement. Strip the System Restore help preamble so
    # no hidden Unicode marker can be interpreted as an earlier expression.
    if ([string]$Payload.FileName -eq 'Embedded_SystemRestore.ps1') {
        $parameterBlockStart = $sourceText.IndexOf('[CmdletBinding()]', [System.StringComparison]::Ordinal)
        if ($parameterBlockStart -lt 0) {
            throw 'The embedded System Restore payload does not contain its CmdletBinding parameter block.'
        }
        $sourceText = $sourceText.Substring($parameterBlockStart)
    }

    [System.IO.File]::WriteAllText(
        $Destination,
        $sourceText,
        [System.Text.UTF8Encoding]::new($true)
    )
}

function New-SectionBootstrap {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$SectionId)

    switch ($SectionId) {
        'ElasticAgent' {
            return @'
$settings = $env:COMPTON_SECTION_SETTINGS | ConvertFrom-Json
[string]$requiredDomain = $settings.RequiredDomain
if ([bool]$settings.ForceReinstall) {
    & $env:COMPTON_SECTION_SCRIPT -RequiredDomain $requiredDomain -ForceReinstall
}
else {
    & $env:COMPTON_SECTION_SCRIPT -RequiredDomain $requiredDomain
}
'@
        }
        'BrowserHomepage' {
            return @'
$settings = $env:COMPTON_SECTION_SETTINGS | ConvertFrom-Json
& $env:COMPTON_SECTION_SCRIPT -HomepageUrl ([string]$settings.HomepageUrl)
'@
        }
        'Honorlock' {
            return @'
$settings = $env:COMPTON_SECTION_SETTINGS | ConvertFrom-Json
[string[]]$patterns = @($settings.Patterns | ForEach-Object { [string]$_ })
& $env:COMPTON_SECTION_SCRIPT -ComputerNamePatterns $patterns
'@
        }
        'StellariumLocation' {
            return @'
$settings = $env:COMPTON_SECTION_SETTINGS | ConvertFrom-Json
[string[]]$patterns = @($settings.Patterns | ForEach-Object { [string]$_ })
& $env:COMPTON_SECTION_SCRIPT -TargetComputerPatterns $patterns
'@
        }
        default {
            return '& $env:COMPTON_SECTION_SCRIPT'
        }
    }
}

function Write-RunnerJsonAtomically {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Json
    )

    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $temporaryPath = '{0}.{1}.tmp' -f $Path,([guid]::NewGuid().Guid)
    [IO.File]::WriteAllText($temporaryPath, $Json, (New-Object Text.UTF8Encoding($false)))
    Move-Item -LiteralPath $temporaryPath -Destination $Path -Force -ErrorAction Stop
}

function Write-RunnerTelemetryLine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$JsonLine
    )

    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $lastError = $null
    for ($attempt = 1; $attempt -le 15; $attempt++) {
        $stream = $null
        $writer = $null
        try {
            $stream = [IO.FileStream]::new(
                $Path,
                [IO.FileMode]::Append,
                [IO.FileAccess]::Write,
                [IO.FileShare]::Read
            )
            $writer = [IO.StreamWriter]::new($stream, (New-Object Text.UTF8Encoding($false)))
            $writer.WriteLine($JsonLine)
            $writer.Flush()
            return
        }
        catch {
            $lastError = $_.Exception
            Start-Sleep -Milliseconds 200
        }
        finally {
            if ($null -ne $writer) { $writer.Dispose() }
            elseif ($null -ne $stream) { $stream.Dispose() }
        }
    }

    $lastErrorMessage = if ($null -ne $lastError) { $lastError.Message } else { 'Unknown append error.' }
    throw "Unable to append Office telemetry after 15 attempts: $lastErrorMessage"
}

function Get-SafeObjectPropertyValue {
    [CmdletBinding()]
    param(
        [AllowNull()]$InputObject,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $InputObject) {
        return $null
    }

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }

    return $property.Value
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
        if ($OfficeDeepFreezeCommandPath) {$files+=@($OfficeDeepFreezeCommandPath)}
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
function Get-DeepFreezeInstallationState {
    $state=Get-CCFreeze41
    [pscustomobject]@{Installed=($state -notin 'NotInstalled');Evidence=@($state,$script:FreezeNote)}
}

function Get-LabUninstallRecord {
    param([string[]]$Roots, [string]$Pattern, [string[]]$Fields)
    foreach ($root in $Roots) {
        $path = $root.Substring(6, $root.Length - 8)
        $baseKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey($path)
        if ($null -eq $baseKey) { continue }
        try {
            foreach ($child in $baseKey.GetSubKeyNames()) {
                $key = $baseKey.OpenSubKey($child)
                if ($null -eq $key) { continue }
                try {
                    $field = 'DisplayName'
                    $name = $key.GetValue($field)
                    if ($null -ne $name -and $name -isnot [string]) {
                        throw 'Invalid display name type'
                    }
                    if ($name -notmatch $Pattern -and $child -notmatch $Pattern) { continue }
                    $row = [ordered]@{ PSChildName=$child; DisplayName=$name }
                    foreach ($field in $Fields) {
                        $value = $key.GetValue($field)
                        if ($value -is [array]) { throw 'Unexpected array' }
                        $row[$field] = $value
                    }
                    [pscustomobject]$row
                }
                catch {
                    throw "Cannot safely inventory HKLM\$path\$child ($field) [$($_.Exception.GetType().Name)]"
                }
                finally { $key.Dispose() }
            }
        }
        finally { $baseKey.Dispose() }
    }
}

function Get-OfficeDeepFreezeRuntimeState {
    param([Parameter(Mandatory)][bool]$Installed)
    $state=Get-CCFreeze41

    [pscustomobject]@{State=$state;CheckedUtc=[datetime]::UtcNow.ToString('o');CommandPath=$script:Dfc421;ExitCode=$script:Exit421;Detail=$script:FreezeNote}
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

function Get-OfficeInstallationInventory {
    [CmdletBinding()]
    param()

    $clickToRunPath = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration'
    [string[]]$productReleaseIds = @()

    if (Test-Path -LiteralPath $clickToRunPath) {
        $releaseText = [string](
            Get-ItemPropertyValue -LiteralPath $clickToRunPath -Name 'ProductReleaseIds' -ErrorAction SilentlyContinue
        )
        $productReleaseIds = @(
            $releaseText -split '[,;\s]+' |
                ForEach-Object { $_.Trim() } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                Sort-Object -Unique
        )
    }

    $uninstallPaths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    $uninstallEntries = @(
        Get-LabUninstallRecord -Roots $uninstallPaths -Pattern 'Office|Microsoft\s+365|O365ProPlusRetail|O365BusinessRetail' -Fields 'Publisher','WindowsInstaller','UninstallString'
    )
    $officeEvidence = Get-ComptonOfficeSuiteEvidence
    $stale365Entries = @($uninstallEntries | Where-Object {
        Test-ComptonStale365UninstallEntry -Entry $_ -Evidence $officeEvidence
    })
    if ($stale365Entries.Count -gt 0) {
        Write-RunnerLog -Message ("Ignoring {0} stale Microsoft 365 uninstall entry/entries: Office 2024 product IDs and application files are present and no Microsoft 365 product IDs remain. Registry was not changed." -f $stale365Entries.Count)
    }
    $uninstallEntries = @($uninstallEntries | Where-Object {
        -not (Test-ComptonStale365UninstallEntry -Entry $_ -Evidence $officeEvidence)
    })
    [string[]]$displayNames = @(
        $uninstallEntries |
            ForEach-Object {
                [string](Get-SafeObjectPropertyValue -InputObject $_ -Name 'DisplayName')
            } |
            Where-Object {
                -not [string]::IsNullOrWhiteSpace($_) -and
                $_ -match '(?i)(Microsoft\s+365|Office\s+365|Microsoft Office|Office LTSC|Office Professional|Office Standard)'
            } |
            Sort-Object -Unique
    )

    [string[]]$microsoft365ProductIds = @(
        $productReleaseIds | Where-Object { $_ -match '(?i)^(?:O365|M365)' }
    )
    [string[]]$microsoft365DisplayNames = @(
        $displayNames | Where-Object { $_ -match '(?i)(?:Microsoft\s+365|Office\s+365)' }
    )

    $suiteIdPattern = '(?i)^(?:ProPlus|Standard|Professional|HomeBusiness|HomeStudent|Personal|Office)'
    [string[]]$office2024ProductIds = @(
        $productReleaseIds | Where-Object {
            $_ -match $suiteIdPattern -and $_ -match '2024' -and $_ -notmatch '(?i)^(?:Project|Visio)'
        }
    )
    [string[]]$office2024DisplayNames = @(
        $displayNames | Where-Object {
            $_ -match '(?i)(?:Microsoft Office|Office LTSC|Office Professional|Office Standard).*2024' -and
            $_ -notmatch '(?i)(?:Project|Visio|Language Pack|Proofing)'
        }
    )

    $legacyProductIdPattern = '(?i)(?:2013|2016|2019|2021)'
    $legacyProductIdsWithoutYear = @(
        'ProPlusRetail','ProfessionalRetail','HomeBusinessRetail','HomeStudentRetail',
        'PersonalRetail','ProPlusVolume','StandardVolume'
    )
    [string[]]$olderClickToRunProductIds = @(
        $productReleaseIds | Where-Object {
            ($_ -match $suiteIdPattern -and $_ -match $legacyProductIdPattern) -or
            ($_ -in $legacyProductIdsWithoutYear)
        } | Sort-Object -Unique
    )
    [string[]]$olderDisplayNames = @(
        $displayNames | Where-Object {
            $_ -match '(?i)(?:Microsoft Office|Office LTSC|Office Professional|Office Standard).*(?:2007|2010|2013|2016|2019|2021)' -and
            $_ -notmatch '(?i)(?:Project|Visio|Language Pack|Proofing|Update)'
        }
    )
    [string[]]$olderMsiDisplayNames = @(
        $uninstallEntries | Where-Object {
            $name = [string](Get-SafeObjectPropertyValue -InputObject $_ -Name 'DisplayName')
            $windowsInstallerValue = Get-SafeObjectPropertyValue -InputObject $_ -Name 'WindowsInstaller'
            $uninstallStringValue = [string](Get-SafeObjectPropertyValue -InputObject $_ -Name 'UninstallString')

            $isOlderSuite =
                -not [string]::IsNullOrWhiteSpace($name) -and
                $name -match '(?i)(?:Microsoft Office|Office LTSC|Office Professional|Office Standard).*(?:2007|2010|2013|2016|2019|2021)' -and
                $name -notmatch '(?i)(?:Project|Visio|Language Pack|Proofing|Update)'

            if (-not $isOlderSuite) { return $false }
            $isMsi =
                ([string]$windowsInstallerValue -match '^\s*0*1\s*$') -or
                ($uninstallStringValue -match '(?i)msiexec(?:\.exe)?')

            $isOlderSuite -and $isMsi
        } | ForEach-Object {
            [string](Get-SafeObjectPropertyValue -InputObject $_ -Name 'DisplayName')
        } | Sort-Object -Unique
    )
    $olderUnknownTypeDetected =
        $olderDisplayNames.Count -gt 0 -and
        $olderClickToRunProductIds.Count -eq 0 -and
        $olderMsiDisplayNames.Count -eq 0

    return [pscustomobject][ordered]@{
        OfficeReconciliation       = $officeEvidence
        IgnoredStaleMicrosoft365Names = @($stale365Entries | ForEach-Object { $_.DisplayName })
        ProductReleaseIds          = @($productReleaseIds)
        OfficeDisplayNames         = @($displayNames)
        Microsoft365Detected       = ($microsoft365ProductIds.Count -gt 0 -or $microsoft365DisplayNames.Count -gt 0)
        Microsoft365ProductIds     = @($microsoft365ProductIds)
        Microsoft365DisplayNames   = @($microsoft365DisplayNames)
        Office2024Detected         = ($officeEvidence.Verified2024Without365 -or $office2024ProductIds.Count -gt 0 -or $office2024DisplayNames.Count -gt 0)
        Office2024ProductIds       = @($office2024ProductIds)
        Office2024DisplayNames     = @($office2024DisplayNames)
        OlderOfficeDetected       = ($olderClickToRunProductIds.Count -gt 0 -or $olderDisplayNames.Count -gt 0)
        OlderClickToRunProductIds = @($olderClickToRunProductIds)
        OlderOfficeDisplayNames   = @($olderDisplayNames)
        OlderMsiDisplayNames      = @($olderMsiDisplayNames)
        OlderMsiOrUnknownDetected = ($olderMsiDisplayNames.Count -gt 0 -or $olderUnknownTypeDetected)
    }
}

function Get-OfficeMigrationHistory {
    [CmdletBinding()]
    param()

    $history = [ordered]@{
        SchemaVersion             = '1.0'
        ComputerName              = [string]$env:COMPUTERNAME
        MigratedFromOlderOffice   = $false
        OriginalOlderProducts     = @()
        FirstDetectedOlderUtc     = $null
        LastMigrationAttemptUtc   = $null
        LastMigrationSucceededUtc = $null
        LastFailureStage          = $null
        LastFailureMessage        = $null
    }

    if (Test-Path -LiteralPath $OfficeMigrationStatePath -PathType Leaf) {
        try {
            $saved = Get-Content -LiteralPath $OfficeMigrationStatePath -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
            foreach ($name in @($history.Keys)) {
                $property = $saved.PSObject.Properties[$name]
                if ($null -ne $property) { $history[$name] = $property.Value }
            }
        }
        catch {
            Write-RunnerLog -Message "Office migration history could not be read and will be rebuilt: $($_.Exception.Message)" -Level 'WARNING'
        }
    }

    return $history
}

function Save-OfficeMigrationHistory {
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$History)

    Write-RunnerJsonAtomically `
        -Path $OfficeMigrationStatePath `
        -Json ($History | ConvertTo-Json -Depth 6)
}

function Copy-Office2024InstallerToStage {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SourcePath,
        [Parameter(Mandatory)][string]$DestinationPath
    )

    if (-not (Test-Path -LiteralPath $SourcePath -PathType Container)) {
        throw "Office 2024 installer source is unavailable: $SourcePath"
    }

    New-Item -Path $DestinationPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
    $robocopyPath = Join-Path $env:SystemRoot 'System32\robocopy.exe'
    if (-not (Test-Path -LiteralPath $robocopyPath -PathType Leaf)) {
        throw "Robocopy was not found: $robocopyPath"
    }

    & $robocopyPath $SourcePath $DestinationPath '/E' '/COPY:DAT' '/DCOPY:DAT' '/R:3' '/W:5' '/NFL' '/NDL' '/NJH' '/NJS' '/NP' | Out-Null
    $robocopyExitCode = [int]$LASTEXITCODE
    if ($robocopyExitCode -gt 7) {
        throw "Unable to stage Office 2024 installer files. Robocopy exit code=$robocopyExitCode"
    }

    $setupPath = Join-Path $DestinationPath 'setup.exe'
    $configurationPath = Join-Path $DestinationPath $Office2024ConfigurationFile
    if (-not (Test-Path -LiteralPath $setupPath -PathType Leaf)) {
        throw "The staged Office Deployment Tool was not found: $setupPath"
    }
    if (-not (Test-Path -LiteralPath $configurationPath -PathType Leaf)) {
        throw "The staged Office 2024 configuration file was not found: $configurationPath"
    }

    return [pscustomobject][ordered]@{
        SetupPath        = $setupPath
        ConfigurationPath = $configurationPath
        RobocopyExitCode = $robocopyExitCode
    }
}

function Test-OfficeConfigurationSupportsMsiRemoval {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ConfigurationPath)

    try {
        [xml]$configuration = Get-Content -LiteralPath $ConfigurationPath -Raw -ErrorAction Stop
    }
    catch {
        throw "The Office 2024 configuration file is not valid XML: $ConfigurationPath. $($_.Exception.Message)"
    }

    return ($null -ne $configuration.SelectSingleNode('/Configuration/RemoveMSI'))
}

function New-OfficeProductRemovalConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$ProductIds,
        [Parameter(Mandatory)][string]$Path
    )

    if ($ProductIds.Count -eq 0) {
        throw 'No Click-to-Run Office product IDs were supplied for removal.'
    }

    $productLines = @(
        $ProductIds | Sort-Object -Unique | ForEach-Object {
            $escapedId = [Security.SecurityElement]::Escape([string]$_)
            '    <Product ID="{0}" />' -f $escapedId
        }
    )
    $xml = @(
        '<Configuration>'
        '  <Remove>'
        $productLines
        '  </Remove>'
        '  <Display Level="None" AcceptEULA="TRUE" />'
        '</Configuration>'
    ) -join [Environment]::NewLine

    [IO.File]::WriteAllText($Path, $xml, (New-Object Text.UTF8Encoding($false)))
}

function Invoke-OfficeDeploymentTool {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SetupPath,
        [Parameter(Mandatory)][string]$ConfigurationPath
    )

    $workingDirectory = Split-Path -Parent $SetupPath
    $configurationName = Split-Path -Leaf $ConfigurationPath
    $process = Start-Process `
        -FilePath $SetupPath `
        -ArgumentList @('/configure', $configurationName) `
        -WorkingDirectory $workingDirectory `
        -Wait `
        -PassThru `
        -ErrorAction Stop

    $exitCode = [int]$process.ExitCode
    if ($exitCode -ne 0 -and $exitCode -ne 3010) {
        throw "Office Deployment Tool failed for $configurationName. Exit code=$exitCode"
    }

    return $exitCode
}

function Get-OfficeOsppPath {
    [CmdletBinding()]
    param()

    $programFilesPaths = @(
        [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles),
        [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFilesX86)
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique

    foreach ($programFilesPath in $programFilesPaths) {
        foreach ($relativePath in @(
            'Microsoft Office\root\Office16\OSPP.VBS',
            'Microsoft Office\Office16\OSPP.VBS'
        )) {
            $candidate = Join-Path $programFilesPath $relativePath
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                return $candidate
            }
        }
    }

    return $null
}

function Invoke-OfficeOspp {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$OsppPath,
        [Parameter(Mandatory)][ValidateSet('/dstatusall','/act')][string]$Argument
    )

    $cscriptPath = Join-Path $env:SystemRoot 'System32\cscript.exe'
    $output = & $cscriptPath '//Nologo' $OsppPath $Argument 2>&1 | Out-String
    return [pscustomobject][ordered]@{
        ExitCode = [int]$LASTEXITCODE
        Output   = [string]$output
    }
}

function Get-Office2024LicenseState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$StatusOutput
    )

    $licenseBlocks = @([regex]::Split($StatusOutput, '(?m)^-{20,}\s*$'))
    $office2024Blocks = @(
        $licenseBlocks | Where-Object {
            $_ -match '(?im)^\s*LICENSE (?:NAME|DESCRIPTION):.*(?:Office\s*24|Office\S*2024|Office.*2024)' -and
            $_ -notmatch '(?im)^\s*LICENSE (?:NAME|DESCRIPTION):.*(?:Project|Visio)'
        }
    )
    $licensedBlocks = @(
        $office2024Blocks | Where-Object {
            $_ -match '(?im)^\s*LICENSE STATUS:\s*---LICENSED---\s*$'
        }
    )

    return [pscustomobject][ordered]@{
        LicenseFound = ($office2024Blocks.Count -gt 0)
        IsActivated  = ($licensedBlocks.Count -gt 0)
        LicenseCount = $office2024Blocks.Count
    }
}

function Ensure-Office2024MachineActivation {
    [CmdletBinding()]
    param()

    $osppPath = Get-OfficeOsppPath
    if ([string]::IsNullOrWhiteSpace([string]$osppPath)) {
        throw 'Office 2024 is installed, but OSPP.VBS was not found. This workflow supports volume-licensed Office LTSC 2024.'
    }

    $statusResult = Invoke-OfficeOspp -OsppPath $osppPath -Argument '/dstatusall'
    if ($statusResult.ExitCode -ne 0) {
        throw "Office activation status check failed with exit code $($statusResult.ExitCode)."
    }

    $licenseState = Get-Office2024LicenseState -StatusOutput $statusResult.Output
    if (-not $licenseState.LicenseFound) {
        throw 'Office 2024 is installed, but no Office 2024 volume-license record was returned by OSPP.VBS.'
    }

    if ($licenseState.IsActivated) {
        return [pscustomobject][ordered]@{
            ActivationAttempted = $false
            Activated           = $true
            LicenseCount        = $licenseState.LicenseCount
        }
    }

    Write-RunnerLog -Message 'Office 2024 is not activated. Attempting machine-wide activation for all users.' -Level 'WARNING'
    $activationResult = Invoke-OfficeOspp -OsppPath $osppPath -Argument '/act'
    Start-Sleep -Seconds 5

    $verificationResult = Invoke-OfficeOspp -OsppPath $osppPath -Argument '/dstatusall'
    if ($verificationResult.ExitCode -ne 0) {
        throw "Office activation verification failed with exit code $($verificationResult.ExitCode)."
    }

    $verifiedState = Get-Office2024LicenseState -StatusOutput $verificationResult.Output
    if (-not $verifiedState.IsActivated) {
        $activationError = [regex]::Match(
            [string]$activationResult.Output,
            '(?i)(?:ERROR CODE|error):?\s*(0x[0-9A-F]{8})'
        )
        $errorSuffix = if ($activationError.Success) {
            " Microsoft error code: $($activationError.Groups[1].Value)."
        }
        else {
            " OSPP.VBS exit code: $($activationResult.ExitCode)."
        }
        throw "Office 2024 remained unactivated after the machine-wide activation attempt.$errorSuffix"
    }

    return [pscustomobject][ordered]@{
        ActivationAttempted = $true
        Activated           = $true
        LicenseCount        = $verifiedState.LicenseCount
    }
}

function Invoke-Office2024MaintenanceSection {
    [CmdletBinding()]
    param()

    $sectionStart = Get-Date
    $displayName = 'Office LTSC detection, Office 2024 migration, and activation'
    $exitCode = 0
    $successful = $true
    $skippedNotInstalled = $false
    $skippedMicrosoft365 = $false
    $olderOfficeDetected = $false
    $olderOfficeDetectedThisRun = $false
    $olderOfficeProducts = @()
    $migrationAttempted = $false
    $migrationSucceeded = $false
    $uninstallAttempted = $false
    $uninstallSucceeded = $false
    $installationAttempted = $false
    $installationSucceeded = $false
    $activationAttempted = $false
    $activated = $false
    $office2024Installed = $false
    $microsoft365Detected = $false
    $microsoft365Products = @()
    $microsoft365MigrationAttempted = $false
    $microsoft365MigrationSucceeded = $false
    $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $false
    $skippedDeepFreezeFrozen = $false
    $deepFreezeInstalled = $false
    $deepFreezeEvidence = @()
    $deepFreezeGateApplied = $false
    $deepFreezeCheckPerformed = $false
    $rebootRequired = $false
    $remediationFailure = $false
    $failureStage = $null
    $failureMessage = $null
    $outcome = 'Unknown'
    $localStagePath = Join-Path ([IO.Path]::GetTempPath()) ("Compton\Office2024\{0}" -f $RunnerRunId)
    $localStageRemoved = $false
    $history = Get-OfficeMigrationHistory

    Write-RunnerLog -Message "Starting section: $displayName"

    try {
        $failureStage = 'DetectOffice'
        $inventory = Get-OfficeInstallationInventory
        $microsoft365Detected = [bool]$inventory.Microsoft365Detected
        $combinedMicrosoft365Products = @($inventory.Microsoft365ProductIds) +
            @($inventory.Microsoft365DisplayNames)
        $microsoft365Products = @(
            $combinedMicrosoft365Products |
                Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                Sort-Object -Unique
        )
        $office2024Installed = [bool]$inventory.Office2024Detected
        $olderOfficeDetectedThisRun = [bool]$inventory.OlderOfficeDetected
        $olderOfficeDetected = [bool]$history.MigratedFromOlderOffice -or $olderOfficeDetectedThisRun

        $deepFreezeCheckPerformed = $true
        $deepFreezeState = Get-DeepFreezeInstallationState
        $deepFreezeInstalled = [bool]$deepFreezeState.Installed
        $deepFreezeEvidence = @($deepFreezeState.Evidence)
        if ($deepFreezeInstalled) {
            Write-RunnerLog -Message "Deep Freeze installation detected. Evidence: $($deepFreezeEvidence -join '; ')" -Level 'SUCCESS'
        }
        else {
            Write-RunnerLog -Message 'Deep Freeze is not installed. Microsoft 365 replacement remains unauthorized; existing non-365 Office behavior is retained.' -Level 'WARNING'
        }

        $combinedOlderOfficeProducts = @($inventory.OlderClickToRunProductIds) +
            @($inventory.OlderOfficeDisplayNames) +
            @($history.OriginalOlderProducts)
        $olderOfficeProducts = @(
            $combinedOlderOfficeProducts |
                Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                Sort-Object -Unique
        )

        $failureStage = 'CheckDeepFreezeState'
        $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $deepFreezeInstalled
        Write-RunnerLog -Message ("Office Deep Freeze check: State={0}; DFC={1}; ExitCode={2}; Detail={3}" -f $deepFreezeRuntimeState.State,$deepFreezeRuntimeState.CommandPath,$deepFreezeRuntimeState.ExitCode,$deepFreezeRuntimeState.Detail)
        if (($deepFreezeInstalled -and $deepFreezeRuntimeState.State -eq 'NotInstalled') -or $deepFreezeRuntimeState.State -eq 'Unknown') {
            $deepFreezeGateApplied = $true
            throw "Office changes blocked: Deep Freeze state could not be verified. $($deepFreezeRuntimeState.Detail)"
        }
        if ($deepFreezeRuntimeState.State -eq 'Frozen') {
            $skippedDeepFreezeFrozen = $true
            $deepFreezeGateApplied = $true
            $outcome = 'OfficeMaintenanceSkippedFrozen'
            Write-RunnerLog -Message 'Computer is Frozen. Office removal, installation, and activation were skipped; no migration success is reported.' -Level 'WARNING'
        }
        elseif ($microsoft365Detected -and -not $deepFreezeInstalled) {
            $skippedMicrosoft365 = $true
            $deepFreezeGateApplied = $true
            $outcome = 'Microsoft365SkippedNoDeepFreeze'
            Write-RunnerLog -Message 'Microsoft 365 was detected, but Deep Freeze is not installed. Microsoft 365 was left installed and Office 2024 replacement was skipped.' -Level 'SUCCESS'
        }
        elseif ($microsoft365Detected -or $olderOfficeDetectedThisRun) {
            $migrationAttempted = $true
            $microsoft365MigrationAttempted = $microsoft365Detected

            if ($olderOfficeDetectedThisRun) {
                $history.MigratedFromOlderOffice = $true
                if ([string]::IsNullOrWhiteSpace([string]$history.FirstDetectedOlderUtc)) {
                    $history.FirstDetectedOlderUtc = (Get-Date).ToUniversalTime().ToString('o')
                }
                $history.LastMigrationAttemptUtc = (Get-Date).ToUniversalTime().ToString('o')
                $history.OriginalOlderProducts = @($olderOfficeProducts)
                Save-OfficeMigrationHistory -History $history
            }

            $failureStage = 'StageOffice2024Installer'
            Write-RunnerLog -Message "Staging Office 2024 installation files from $Office2024SourcePath to $localStagePath"
            $stagedInstaller = Copy-Office2024InstallerToStage `
                -SourcePath $Office2024SourcePath `
                -DestinationPath $localStagePath

            if ($deepFreezeRuntimeState.State -in 'Thawed','NotInstalled') {
                $failureStage = 'CheckDeepFreezeState'
                $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $true
                if ($deepFreezeRuntimeState.State -notin 'Thawed','NotInstalled' -or ($deepFreezeInstalled -and $deepFreezeRuntimeState.State -eq 'NotInstalled')) {
                    $deepFreezeGateApplied = $true
                    throw "Office changes blocked: Deep Freeze state is $($deepFreezeRuntimeState.State). $($deepFreezeRuntimeState.Detail)"
                }
            }
            $uninstallAttempted = $true
            if ([bool]$inventory.OlderMsiOrUnknownDetected) {
                $failureStage = 'ValidateOffice2024Configuration'
                if (-not (Test-OfficeConfigurationSupportsMsiRemoval -ConfigurationPath $stagedInstaller.ConfigurationPath)) {
                    throw "An older MSI-based Office suite was detected, but $Office2024ConfigurationFile does not contain <RemoveMSI />. Add that element to the Office 2024 configuration before retrying."
                }
                Write-RunnerLog -Message "Older MSI-based Office was detected. It will be removed by the <RemoveMSI /> element during the Office 2024 installation." -Level 'WARNING'
            }

            $combinedClickToRunProducts = @($inventory.Microsoft365ProductIds) +
                @($inventory.OlderClickToRunProductIds)
            $clickToRunProductsToRemove = @(
                $combinedClickToRunProducts |
                    Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } |
                    Sort-Object -Unique
            )

            if ($microsoft365Detected -and @($inventory.Microsoft365ProductIds).Count -eq 0) {
                throw 'Microsoft 365 was detected by its installed display name, but no Microsoft 365 Click-to-Run ProductReleaseId was available for safe targeted removal.'
            }

            if ($clickToRunProductsToRemove.Count -gt 0) {
                $failureStage = 'UninstallExistingOffice'
                $removalConfigurationPath = Join-Path $localStagePath 'remove-existing-office.xml'
                New-OfficeProductRemovalConfiguration `
                    -ProductIds $clickToRunProductsToRemove `
                    -Path $removalConfigurationPath
                Write-RunnerLog -Message "Removing existing Office Click-to-Run product IDs before Office 2024 installation: $($clickToRunProductsToRemove -join ', ')" -Level 'WARNING'
                $removeExitCode = Invoke-OfficeDeploymentTool `
                    -SetupPath $stagedInstaller.SetupPath `
                    -ConfigurationPath $removalConfigurationPath
                if ($removeExitCode -eq 3010) { $rebootRequired = $true }

                $afterRemoval = Get-OfficeInstallationInventory
                if ($afterRemoval.Microsoft365Detected -and
                    (@($afterRemoval.Microsoft365ProductIds).Count -gt 0 -or
                     -not $afterRemoval.OfficeReconciliation.ReliableRead)) {
                    throw "Microsoft 365 remained detected after the removal command: $(@($afterRemoval.Microsoft365DisplayNames + $afterRemoval.Microsoft365ProductIds) -join ', ')"
                }
                if ($afterRemoval.Microsoft365Detected -and @($afterRemoval.Microsoft365ProductIds).Count -eq 0) {
                    Write-RunnerLog -Message 'Targeted Office removal returned successfully and Microsoft 365 product IDs are absent; uninstall display-name remnants will be rechecked after Office 2024 installation.' -Level 'WARNING'
                }
                if (@($afterRemoval.OlderClickToRunProductIds).Count -gt 0) {
                    throw "Older Office Click-to-Run products remained after the removal command: $(@($afterRemoval.OlderClickToRunProductIds) -join ', ')"
                }
            }

            if ($deepFreezeRuntimeState.State -in 'Thawed','NotInstalled') {
                $failureStage = 'CheckDeepFreezeState'
                $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $true
                if ($deepFreezeRuntimeState.State -notin 'Thawed','NotInstalled' -or ($deepFreezeInstalled -and $deepFreezeRuntimeState.State -eq 'NotInstalled')) {
                    $deepFreezeGateApplied = $true
                    throw "Office changes blocked: Deep Freeze state is $($deepFreezeRuntimeState.State). $($deepFreezeRuntimeState.Detail)"
                }
            }
            $failureStage = 'InstallOffice2024'
            $installationAttempted = $true
            Write-RunnerLog -Message "Installing Office 2024 with: setup.exe /configure $Office2024ConfigurationFile"
            $installExitCode = Invoke-OfficeDeploymentTool `
                -SetupPath $stagedInstaller.SetupPath `
                -ConfigurationPath $stagedInstaller.ConfigurationPath
            if ($installExitCode -eq 3010) { $rebootRequired = $true }

            $afterInstallation = Get-OfficeInstallationInventory
            if (-not $afterInstallation.Office2024Detected) {
                throw 'The Office Deployment Tool completed, but Office 2024 was not detected afterward.'
            }
            if ($afterInstallation.OlderOfficeDetected) {
                throw "Office 2024 was installed, but an older Office suite remained detected: $(@($afterInstallation.OlderOfficeDisplayNames + $afterInstallation.OlderClickToRunProductIds) -join ', ')"
            }
            if ($afterInstallation.Microsoft365Detected) {
                throw "Office 2024 was installed, but Microsoft 365 remained detected: $(@($afterInstallation.Microsoft365DisplayNames + $afterInstallation.Microsoft365ProductIds) -join ', ')"
            }
            $uninstallSucceeded = $true
            $installationSucceeded = $true
            $office2024Installed = $true

            if ($deepFreezeRuntimeState.State -in 'Thawed','NotInstalled') {
                $failureStage = 'CheckDeepFreezeState'
                $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $true
                if ($deepFreezeRuntimeState.State -notin 'Thawed','NotInstalled' -or ($deepFreezeInstalled -and $deepFreezeRuntimeState.State -eq 'NotInstalled')) {
                    $deepFreezeGateApplied = $true
                    throw "Office activation blocked: Deep Freeze state is $($deepFreezeRuntimeState.State). $($deepFreezeRuntimeState.Detail)"
                }
            }
            $failureStage = 'ActivateOffice2024'
            $activation = Ensure-Office2024MachineActivation
            $activationAttempted = [bool]$activation.ActivationAttempted
            $activated = [bool]$activation.Activated
            $migrationSucceeded = $true
            $microsoft365MigrationSucceeded = $microsoft365Detected
            if ($microsoft365Detected -and $olderOfficeDetectedThisRun) {
                $outcome = 'Microsoft365AndOlderOfficeMigrated'
            }
            elseif ($microsoft365Detected) {
                $outcome = 'Microsoft365Migrated'
            }
            else {
                $outcome = 'OlderOfficeMigrated'
            }
            if ($olderOfficeDetectedThisRun) {
                $history.LastMigrationSucceededUtc = (Get-Date).ToUniversalTime().ToString('o')
                $history.LastFailureStage = $null
                $history.LastFailureMessage = $null
                Save-OfficeMigrationHistory -History $history
            }
            Write-RunnerLog -Message 'Existing Microsoft 365/older Office products were removed, Office 2024 was installed, and machine-wide activation was verified.' -Level 'SUCCESS'
        }
        elseif (-not $office2024Installed) {
            $skippedNotInstalled = $true
            $outcome = 'NoApplicableOfficeFound'
            Write-RunnerLog -Message 'No Microsoft 365, Office 2024, or supported older Office LTSC/perpetual suite was detected. No change was made.'
        }
        else {
            if ($deepFreezeRuntimeState.State -in 'Thawed','NotInstalled') {
                $failureStage = 'CheckDeepFreezeState'
                $deepFreezeRuntimeState = Get-OfficeDeepFreezeRuntimeState -Installed $true
                if ($deepFreezeRuntimeState.State -notin 'Thawed','NotInstalled' -or ($deepFreezeInstalled -and $deepFreezeRuntimeState.State -eq 'NotInstalled')) {
                    $deepFreezeGateApplied = $true
                    throw "Office activation blocked: Deep Freeze state is $($deepFreezeRuntimeState.State). $($deepFreezeRuntimeState.Detail)"
                }
            }
            $failureStage = 'ActivateOffice2024'
            $activation = Ensure-Office2024MachineActivation
            $activationAttempted = [bool]$activation.ActivationAttempted
            $activated = [bool]$activation.Activated
            $outcome = 'Office2024Compliant'
            Write-RunnerLog -Message 'Office 2024 is installed and machine-wide activation is verified.' -Level 'SUCCESS'
        }
    }
    catch {
        $exitCode = 1
        $successful = $false
        $remediationFailure = $true
        $failureMessage = "$($_.Exception.Message) [line $($_.InvocationInfo.ScriptLineNumber) | $($_.ScriptStackTrace -replace '[\r\n]+',' ')]"
        $outcome = switch ($failureStage) {
            'CheckDeepFreezeState' { 'OfficeMaintenanceBlockedDeepFreezeState' }
            'ValidateOffice2024Configuration' { 'Office2024ConfigurationInvalid' }
            'UninstallExistingOffice' { 'ExistingOfficeUninstallFailed' }
            'InstallOffice2024'    { 'Office2024InstallationFailed' }
            'ActivateOffice2024'   { 'Office2024ActivationFailed' }
            default                { 'Office2024MaintenanceFailed' }
        }
        $history.LastFailureStage = $failureStage
        $history.LastFailureMessage = $failureMessage
        try { Save-OfficeMigrationHistory -History $history } catch {}
        Write-RunnerLog -Message "Office 2024 maintenance failed during $failureStage`: $failureMessage" -Level 'ERROR'
    }
    finally {
        if (Test-Path -LiteralPath $localStagePath -PathType Container) {
            try {
                Remove-Item -LiteralPath $localStagePath -Recurse -Force -ErrorAction Stop
                $localStageRemoved = -not (Test-Path -LiteralPath $localStagePath)
                Write-RunnerLog -Message "Removed local Office 2024 staging directory: $localStagePath" -Level 'SUCCESS'
            }
            catch {
                $cleanupError = "Unable to remove local Office 2024 staging directory $localStagePath`: $($_.Exception.Message)"
                Write-RunnerLog -Message $cleanupError -Level 'ERROR'
                if ($successful) {
                    $successful = $false
                    $exitCode = 1
                    $remediationFailure = $true
                    $failureStage = 'CleanupOffice2024Stage'
                    $failureMessage = $cleanupError
                    $outcome = 'Office2024CleanupFailed'
                }
            }
        }
        else {
            $localStageRemoved = $true
        }
    }

    if ($successful) { $failureStage = $null }

    $duration = [math]::Round(((Get-Date) - $sectionStart).TotalSeconds, 2)
    $eventTime = Get-Date
    $officeEvent = [ordered]@{
        '@timestamp'    = $eventTime.ToUniversalTime().ToString('o')
        EventType       = 'maintenance.office2024_compliance'
        SchemaVersion   = '1.3'
        ComputerName    = [string]$env:COMPUTERNAME
        ScriptName      = $RunnerScriptName
        ScriptVersion   = $RunnerVersion
        RunId           = $RunnerRunId
        Status          = if ($skippedDeepFreezeFrozen) { 'Skipped' } elseif ($successful) { 'Success' } else { 'Failed' }
        Outcome         = $outcome
        ExitCode        = $exitCode
        StartTime       = $sectionStart.ToUniversalTime().ToString('o')
        EndTime         = $eventTime.ToUniversalTime().ToString('o')
        DurationSeconds = $duration
        FailureStage    = $failureStage
        FailureMessage  = $failureMessage
        Office = [ordered]@{
            Microsoft365Detected       = $microsoft365Detected
            Microsoft365Products       = @($microsoft365Products)
            Microsoft365Skipped        = $skippedMicrosoft365
            Microsoft365MigrationAttempted = $microsoft365MigrationAttempted
            Microsoft365MigrationSucceeded = $microsoft365MigrationSucceeded
            DeepFreezeState             = $deepFreezeRuntimeState.State
            DeepFreezeStateCheckedUtc    = $deepFreezeRuntimeState.CheckedUtc
            DeepFreezeCommandPath       = $deepFreezeRuntimeState.CommandPath
            DeepFreezeQueryExitCode     = $deepFreezeRuntimeState.ExitCode
            DeepFreezeQueryDetail       = $deepFreezeRuntimeState.Detail
            SkippedDeepFreezeFrozen     = $skippedDeepFreezeFrozen
            DeepFreezeInstalled         = $deepFreezeInstalled
            DeepFreezeCheckPerformed    = $deepFreezeCheckPerformed
            DeepFreezeEvidence          = @($deepFreezeEvidence)
            DeepFreezeGateApplied       = $deepFreezeGateApplied
            Office2024Installed        = $office2024Installed
            OlderOfficeDetectedThisRun = $olderOfficeDetectedThisRun
            MigratedFromOlderOffice    = $olderOfficeDetected
            OlderOfficeProducts        = @($olderOfficeProducts)
            MigrationAttempted         = $migrationAttempted
            MigrationSucceeded         = $migrationSucceeded
            UninstallAttempted         = $uninstallAttempted
            UninstallSucceeded         = $uninstallSucceeded
            InstallationAttempted      = $installationAttempted
            InstallationSucceeded      = $installationSucceeded
            ActivationAttempted        = $activationAttempted
            Activated                  = $activated
            ActivationScope            = 'MachineAllUsers'
            RemediationFailure         = $remediationFailure
            LocalStageRemoved          = $localStageRemoved
            SourcePath                 = $Office2024SourcePath
            ConfigurationFile          = $Office2024ConfigurationFile
        }
    }

    try {
        Write-RunnerTelemetryLine `
            -Path $RunnerTelemetryPath `
            -JsonLine ($officeEvent | ConvertTo-Json -Depth 8 -Compress)
        Write-RunnerJsonAtomically `
            -Path (Join-Path $LogDirectory '04_Office2024_Maintenance.latest.json') `
            -Json ($officeEvent | ConvertTo-Json -Depth 8)
    }
    catch {
        Write-RunnerLog -Message "Unable to publish Office 2024 dashboard telemetry: $($_.Exception.Message)" -Level 'ERROR'
        if ($successful) {
            $successful = $false
            $exitCode = 1
            $failureStage = 'PublishOfficeTelemetry'
            $failureMessage = [string]$_.Exception.Message
        }
    }

    Write-RunnerLog `
        -Message "Completed section: $displayName. ExitCode=$exitCode; DurationSeconds=$duration" `
        -Level $(if ($successful) { 'SUCCESS' } else { 'ERROR' })

    return [pscustomobject][ordered]@{
        SectionId           = 'Office2024Maintenance'
        DisplayName         = $displayName
        ExitCode            = $exitCode
        Success             = $successful
        RebootRequired      = $rebootRequired
        DurationSeconds     = $duration
        SkippedNotInstalled = $skippedNotInstalled
        SkippedMicrosoft365 = $skippedMicrosoft365
        Microsoft365MigrationAttempted = $microsoft365MigrationAttempted
        Microsoft365MigrationSucceeded = $microsoft365MigrationSucceeded
        DeepFreezeState = $deepFreezeRuntimeState.State
        SkippedDeepFreezeFrozen = $skippedDeepFreezeFrozen
        DeepFreezeInstalled = $deepFreezeInstalled
        DeepFreezeCheckPerformed = $deepFreezeCheckPerformed
        DeepFreezeGateApplied = $deepFreezeGateApplied
        Office2024Installed = $office2024Installed
        OlderOfficeDetected = $olderOfficeDetected
        MigrationAttempted  = $migrationAttempted
        MigrationSucceeded  = $migrationSucceeded
        InstallationAttempted = $installationAttempted
        InstallationSucceeded = $installationSucceeded
        ActivationAttempted = $activationAttempted
        Activated           = $activated
        Outcome             = $outcome
        FailureStage        = $failureStage
        FailureMessage      = $failureMessage
    }
}

function Get-RunnerPropertyValueSafe {
    [CmdletBinding()]
    param(
        [AllowNull()]$InputObject,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $InputObject) { return $null }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

function Get-ChildSectionTelemetryOutcome {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateSet('SystemRestore','PrinterAndPaperCut','ElasticAgent')][string]$SectionId,
        [Parameter(Mandatory)][string]$LogDirectory,
        [Parameter(Mandatory)][datetime]$NotBefore
    )

    $fileName = switch ($SectionId) {
        'SystemRestore'      { '12_Enable-SystemRestore-And-Create-RestorePoint.latest.json' }
        'PrinterAndPaperCut' { '11_Install_SharpDriver_And_PaperCut.latest.json' }
        'ElasticAgent'       { '15_Install_Elastic_Agent.latest.json' }
    }
    $latestJson = Join-Path $LogDirectory $fileName

    if (-not (Test-Path -LiteralPath $latestJson -PathType Leaf)) {
        return $null
    }

    try {
        $latestItem = Get-Item -LiteralPath $latestJson -ErrorAction Stop
        if ($latestItem.LastWriteTimeUtc -lt $NotBefore.ToUniversalTime().AddSeconds(-2)) {
            Write-RunnerLog -Message "Ignored stale child telemetry for $SectionId`: $latestJson" -Level 'WARNING'
            return $null
        }

        $result = Get-Content -LiteralPath $latestJson -Raw -ErrorAction Stop |
            ConvertFrom-Json -ErrorAction Stop

        if ($SectionId -eq 'PrinterAndPaperCut') {
            $maintenance = Get-RunnerPropertyValueSafe -InputObject $result -Name 'maintenance'
            $execution = Get-RunnerPropertyValueSafe -InputObject $maintenance -Name 'execution'
            $printerDeployment = Get-RunnerPropertyValueSafe -InputObject $maintenance -Name 'printerDeployment'
            $reboot = Get-RunnerPropertyValueSafe -InputObject $printerDeployment -Name 'Reboot'
            $computerName = [string](Get-RunnerPropertyValueSafe -InputObject $execution -Name 'ComputerName')
            $status = [string](Get-RunnerPropertyValueSafe -InputObject $execution -Name 'Status')
            $reportedExitCodeValue = Get-RunnerPropertyValueSafe -InputObject $execution -Name 'ExitCode'
            $failureMessage = [string](Get-RunnerPropertyValueSafe -InputObject $execution -Name 'FailureMessage')
            $rebootRequired = [bool](Get-RunnerPropertyValueSafe -InputObject $reboot -Name 'Required')
        }
        else {
            $computerName = [string](Get-RunnerPropertyValueSafe -InputObject $result -Name 'ComputerName')
            $status = [string](Get-RunnerPropertyValueSafe -InputObject $result -Name 'Status')
            $reportedExitCodeValue = Get-RunnerPropertyValueSafe -InputObject $result -Name 'ExitCode'
            $failureMessage = [string](Get-RunnerPropertyValueSafe -InputObject $result -Name 'FailureMessage')
            $rebootRequired = $false
        }

        if (-not [string]::IsNullOrWhiteSpace($computerName) -and $computerName -ine $env:COMPUTERNAME) {
            Write-RunnerLog -Message "Ignored child telemetry for a different computer. Section=$SectionId; ReportedComputer=$computerName" -Level 'WARNING'
            return $null
        }

        $hasReportedExitCode = ($null -ne $reportedExitCodeValue)
        $reportedExitCode = if ($hasReportedExitCode) { [int]$reportedExitCodeValue } else { $null }
        if ([string]::IsNullOrWhiteSpace($status) -and -not $hasReportedExitCode) {
            throw 'Child telemetry contains neither Status nor ExitCode.'
        }

        return [pscustomobject][ordered]@{
            SectionId = $SectionId
            Path = $latestJson
            Status = $status
            ExitCode = $reportedExitCode
            HasExitCode = $hasReportedExitCode
            RebootRequired = $rebootRequired
            FailureMessage = $failureMessage
        }
    }
    catch {
        Write-RunnerLog -Message "Unable to read current child telemetry for $SectionId`: $($_.Exception.Message)" -Level 'WARNING'
        return $null
    }
}

function Resolve-ChildSectionExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][int]$ProcessExitCode,
        [Parameter(Mandatory)][AllowNull()]$TelemetryOutcome
    )

    if ($null -eq $TelemetryOutcome) { return $ProcessExitCode }

    $status = [string]$TelemetryOutcome.Status
    $reportedExitCode = $TelemetryOutcome.ExitCode
    $hasReportedExitCode = [bool]$TelemetryOutcome.HasExitCode
    $rebootRequired = [bool]$TelemetryOutcome.RebootRequired
    $successfulStatus = ($status -match '^(?:Success|AlreadyCompliant)')

    if (
        $status -eq 'SuccessRebootRequired' -or
        ($hasReportedExitCode -and $reportedExitCode -eq 3010) -or
        ($successfulStatus -and $rebootRequired)
    ) {
        return 3010
    }

    if ($successfulStatus -or ($hasReportedExitCode -and $reportedExitCode -eq 0)) {
        return 0
    }

    if ($hasReportedExitCode -and $reportedExitCode -ne 0) { return [int]$reportedExitCode }
    return $ProcessExitCode
}

function Invoke-MaintenanceSection {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SectionId,
        [Parameter(Mandatory)][string]$DisplayName,
        [Parameter(Mandatory)][string]$StagedScriptPath,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Settings
    )

    $sectionStart = Get-Date
    Write-RunnerLog -Message "Starting section: $DisplayName"

    $previousScriptPath = $env:COMPTON_SECTION_SCRIPT
    $previousSettings = $env:COMPTON_SECTION_SETTINGS
    try {
        if ($SectionId -eq 'Honorlock') {
            Set-HonorlockChromeMachinePolicy -ComputerNamePatterns @($Settings.Patterns)
        }

        $env:COMPTON_SECTION_SCRIPT = $StagedScriptPath
        $env:COMPTON_SECTION_SETTINGS = $Settings | ConvertTo-Json -Depth 5 -Compress
        $bootstrap = New-SectionBootstrap -SectionId $SectionId
        $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))

        $process = Start-Process `
            -FilePath "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
            -ArgumentList @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-EncodedCommand',$encodedCommand) `
            -NoNewWindow `
            -Wait `
            -PassThru

        $exitCode = [int]$process.ExitCode

        if ($SectionId -in @('SystemRestore','PrinterAndPaperCut','ElasticAgent')) {
            $telemetryOutcome = Get-ChildSectionTelemetryOutcome `
                -SectionId $SectionId `
                -LogDirectory $LogDirectory `
                -NotBefore $sectionStart

            $normalizedExitCode = Resolve-ChildSectionExitCode `
                -ProcessExitCode $exitCode `
                -TelemetryOutcome $telemetryOutcome

            if ($normalizedExitCode -ne $exitCode) {
                Write-RunnerLog `
                    -Message "Normalized $SectionId child exit code from $exitCode to $normalizedExitCode based on current child telemetry." `
                    -Level 'INFO'
                $exitCode = $normalizedExitCode
            }

            if ($telemetryOutcome -and
                -not [string]::IsNullOrWhiteSpace([string]$telemetryOutcome.FailureMessage)) {
                Write-RunnerLog `
                    -Message "$DisplayName child detail: $($telemetryOutcome.FailureMessage)" `
                    -Level $(if ($exitCode -eq 0 -or $exitCode -eq 3010) { 'WARNING' } else { 'ERROR' })
            }
        }
    }
    catch {
        $exitCode = 1
        Write-RunnerLog -Message "Section launch failed: $DisplayName. $($_.Exception.Message)" -Level 'ERROR'
    }
    finally {
        $env:COMPTON_SECTION_SCRIPT = $previousScriptPath
        $env:COMPTON_SECTION_SETTINGS = $previousSettings
    }

    $duration = [math]::Round(((Get-Date) - $sectionStart).TotalSeconds, 2)
    $successful = ($exitCode -eq 0 -or $exitCode -eq 3010)
    Write-RunnerLog `
        -Message "Completed section: $DisplayName. ExitCode=$exitCode; DurationSeconds=$duration" `
        -Level $(if ($successful) { 'SUCCESS' } else { 'ERROR' })

    return [pscustomobject][ordered]@{
        SectionId       = $SectionId
        DisplayName     = $DisplayName
        ExitCode        = $exitCode
        Success         = $successful
        RebootRequired  = ($exitCode -eq 3010)
        DurationSeconds = $duration
    }
}

function Invoke-LibraryKioskStartupSection {
    [CmdletBinding()]
    param()

    $started = Get-Date
    $success = $true
    $failure = ''
    $notTargeted = -not (Test-ComputerMatchesAnyPattern -ComputerName $env:COMPUTERNAME -Patterns $LibraryKioskComputerPatterns)
    $launcherPath = ''
    try {
        if ($notTargeted) {
            Write-RunnerLog -Message 'Library kiosk startup: computer is not targeted; no changes made.'
        }
        else {
            if (-not (Test-Path -LiteralPath $LibraryKioskEdgePath -PathType Leaf)) {
                throw "Library kiosk requires Microsoft Edge at $LibraryKioskEdgePath"
            }
            $directory = Join-Path $env:ProgramData 'Compton\LibraryKiosk'
            New-Item -Path $directory -ItemType Directory -Force -ErrorAction Stop | Out-Null
            # The launcher runs as the signed-in user; only administrators/SYSTEM
            # may change it. It is never executed as an elevated logon action.
            $acl = New-Object System.Security.AccessControl.DirectorySecurity
            $acl.SetAccessRuleProtection($true, $false)
            $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
            foreach ($sid in @('S-1-5-18','S-1-5-32-544','S-1-5-32-545')) {
                $rights = if ($sid -eq 'S-1-5-32-545') { 'ReadAndExecute' } else { 'FullControl' }
                $rule = New-Object System.Security.AccessControl.FileSystemAccessRule(
                    (New-Object System.Security.Principal.SecurityIdentifier($sid)),
                    $rights, 'ContainerInherit, ObjectInherit', 'None', 'Allow')
                [void]$acl.AddAccessRule($rule)
            }
            Set-Acl -LiteralPath $directory -AclObject $acl -ErrorAction Stop
            $launcherPath = Join-Path $directory 'Launch-ComptonLibraryKiosk.ps1'
            $configuration = @{
                Patterns=@($LibraryKioskComputerPatterns)
                AccountName=$LibraryKioskAccountName
                EdgePath=$LibraryKioskEdgePath
                Url=$LibraryKioskUrl
            } | ConvertTo-Json -Depth 3 -Compress
            $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($configuration))
            $launcher = @'
#requires -Version 5.1
# ScriptName: Launch-ComptonLibraryKiosk.ps1
# ScriptVersion: 1.0.0
$ErrorActionPreference = 'Stop'
try {
    $config = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__CONFIG__')) | ConvertFrom-Json
    $targeted = $false
    foreach ($pattern in @($config.Patterns)) {
        if ($env:COMPUTERNAME -like $pattern) { $targeted = $true; break }
    }
    if (-not $targeted) { exit 0 }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    if ($identity.IsSystem) { exit 0 }
    $accountName = ($identity.Name -split '\\')[-1]
    if ($accountName -ine [string]$config.AccountName) { exit 0 }
    if (-not (Test-Path -LiteralPath $config.EdgePath -PathType Leaf)) { exit 1 }
    # Pass the complete URL as one argument, including its &lang=en query.
    $arguments = '--kiosk "' + [string]$config.Url + '" --edge-kiosk-type=fullscreen'
    Start-Process -FilePath $config.EdgePath -ArgumentList $arguments -ErrorAction Stop | Out-Null
    exit 0
}
catch {
    Write-Warning ("Library kiosk launch failed: " + $_.Exception.Message)
    exit 1
}
'@
            $launcher = $launcher.Replace('__CONFIG__', $encoded)
            $tokens = $null; $parseErrors = $null
            [void][System.Management.Automation.Language.Parser]::ParseInput($launcher, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors.Count -gt 0) { throw 'Library kiosk launcher failed PowerShell parser validation.' }
            [IO.File]::WriteAllText($launcherPath, $launcher, (New-Object Text.UTF8Encoding($true)))
            # Remove any pre-existing explicit file permissions; inherit the protected folder ACL.
            $fileAcl = New-Object System.Security.AccessControl.FileSecurity
            $fileAcl.SetAccessRuleProtection($false, $false)
            $fileAcl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
            Set-Acl -LiteralPath $launcherPath -AclObject $fileAcl -ErrorAction Stop
            $runKey = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
            $entryName = 'LaunchComptonLibraryKiosk'
            $powershellPath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $command = '"' + $powershellPath + '" -NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $launcherPath + '"'
            New-Item -Path $runKey -Force -ErrorAction Stop | Out-Null
            New-ItemProperty -LiteralPath $runKey -Name $entryName -PropertyType String -Value $command -Force -ErrorAction Stop | Out-Null
            if ((Get-ItemPropertyValue -LiteralPath $runKey -Name $entryName -ErrorAction Stop) -cne $command) {
                throw 'Library kiosk Run entry verification failed.'
            }
            $counts = @{ Enabled=0; Disabled=0; Unchanged=0 }
            Set-StartupApprovedState -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run' -Name $entryName -Enabled $true -Counters $counts -Scope 'Library kiosk'
            Write-RunnerLog -Message "Library kiosk configured for $LibraryKioskAccountName at next sign-in. URL=$LibraryKioskUrl; launcher=$launcherPath. No browser was launched during maintenance." -Level 'SUCCESS'
        }
    }
    catch {
        $success = $false
        $failure = $_.Exception.Message
        Write-RunnerLog -Message "Library kiosk startup configuration failed: $failure" -Level 'ERROR'
    }
    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 2)
    $event = [pscustomobject][ordered]@{
        EventType='maintenance.library_kiosk_startup'; ComputerName=$env:COMPUTERNAME
        ScriptName=$RunnerScriptName; ScriptVersion=$RunnerVersion; RunId=$RunnerRunId
        TimestampUtc=(Get-Date).ToUniversalTime().ToString('o')
        Status=$(if ($notTargeted) {'NotTargeted'} elseif ($success) {'Success'} else {'Failed'})
        TargetAccount=$LibraryKioskAccountName; ComputerPatterns=@($LibraryKioskComputerPatterns)
        Url=$LibraryKioskUrl; EdgePath=$LibraryKioskEdgePath; LauncherPath=$launcherPath
        FailureMessage=$failure; DurationSeconds=$duration
    }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 5 -Compress)
        Write-RunnerJsonAtomically -Path (Join-Path $LogDirectory '04_Library_Kiosk_Startup.latest.json') -Json ($event | ConvertTo-Json -Depth 5)
    }
    catch {
        $success = $false
        Write-RunnerLog -Message "Library kiosk telemetry failed: $($_.Exception.Message)" -Level 'ERROR'
    }
    return [pscustomobject]@{
        SectionId='LibraryKioskStartup'; DisplayName='ExampleStudent library Edge kiosk startup'
        ExitCode=$(if ($success) {0} else {1}); Success=$success
        RebootRequired=$false; DurationSeconds=$duration; FailureMessage=$failure
    }
}

function Test-ElasticWinRMRule {
    param($Rule, [string]$ElasticAddress)

    if (-not $Rule -or $Rule.Enabled -ne 'True' -or $Rule.Profile -ne 'Domain' -or
        $Rule.Direction -ne 'Inbound' -or $Rule.Action -ne 'Allow') { return $false }

    $port = Get-NetFirewallPortFilter -AssociatedNetFirewallRule $Rule -ErrorAction Stop
    $address = Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $Rule -ErrorAction Stop
    $service = Get-NetFirewallServiceFilter -AssociatedNetFirewallRule $Rule -ErrorAction Stop
    $app = Get-NetFirewallApplicationFilter -AssociatedNetFirewallRule $Rule -ErrorAction Stop
    return ($port.Protocol -in @('TCP','6') -and ($port.LocalPort -join ',') -eq '5985' -and
        ($port.RemotePort -join ',') -eq 'Any' -and ($address.LocalAddress -join ',') -eq 'Any' -and
        ($address.RemoteAddress -join ',') -in @($ElasticAddress, "$ElasticAddress/32") -and
        $service.Service -eq 'Any' -and $app.Program -eq 'Any')
}

function Set-ElasticWinRMRule {
    $name = 'Compton-TechConsole-WinRM-Elastic'
    $elasticAddress = '192.0.2.4'
    $settings = @{
        Name=$name; PolicyStore='PersistentStore'; Profile='Domain'; Direction='Inbound'
        Action='Allow'; Enabled='True'; Protocol='TCP'; LocalPort=5985; RemoteAddress=$elasticAddress
        LocalAddress='Any'; RemotePort='Any'; Service='Any'; Program='Any'; ErrorAction='Stop'
    }
    $existing = Get-NetFirewallRule -Name $name -PolicyStore PersistentStore -ErrorAction SilentlyContinue
    if (-not $existing) {
        New-NetFirewallRule @settings -DisplayName 'Compton Tech Console - WinRM from Elastic' | Out-Null
        $change = 'Created'
    } elseif (-not (Test-ElasticWinRMRule $existing $elasticAddress)) {
        Set-NetFirewallRule @settings | Out-Null
        $change = 'Corrected'
    } else {
        $change = 'Already configured'
    }

    $active = Get-NetFirewallRule -Name $name -PolicyStore ActiveStore -ErrorAction SilentlyContinue
    if (-not (Test-ElasticWinRMRule $active $elasticAddress)) {
        throw "$name is missing or differs in ActiveStore. Check the effective Domain firewall policy for TCP 5985 from $elasticAddress."
    }
    $enforcement = $active.EnforcementStatus -join ', '
    if ($enforcement -match 'LocalFirewallRulesDisallowed|FirewallRulesDisallowed') {
        throw "$name is configured locally but blocked by policy ($enforcement)."
    }
    Write-RunnerLog -Message "$change. Verified $name in ActiveStore: Domain, inbound TCP 5985 from $elasticAddress. EnforcementStatus=$enforcement." -Level 'INFO'
}

function Invoke-TechConsoleWinRMSection {
    $ErrorActionPreference = 'Stop'
    $adminNetworks = @('192.0.2.0/24', '198.51.100.0/24')
    $computer = Get-CimInstance Win32_ComputerSystem
    $status = 'Skipped'
    if ($computer.PartOfDomain -and $computer.Domain -eq 'example.invalid' -and
        (Get-CimInstance Win32_OperatingSystem).ProductType -eq 1) {
        $ruleName = 'Compton-TechConsole-WinRM'
        $ruleSettings = @{
            Profile='Domain'; Direction='Inbound'; Action='Allow'; Enabled='True'
            Protocol='TCP'; LocalPort=5985; RemoteAddress=$adminNetworks; Service='WinRM'
        }
        if (Get-NetFirewallRule -PolicyStore PersistentStore -Name $ruleName -ErrorAction SilentlyContinue) {
            Set-NetFirewallRule -PolicyStore PersistentStore -Name $ruleName @ruleSettings | Out-Null
        } else {
            New-NetFirewallRule -PolicyStore PersistentStore -Name $ruleName -DisplayName 'Compton Tech Console WinRM' @ruleSettings | Out-Null
        }
        Set-Service WinRM -StartupType Automatic
        Start-Service WinRM
        $listeners = @(Get-ChildItem WSMan:\localhost\Listener)
        if (-not ($listeners | Where-Object { $_.Keys -contains 'Transport=HTTP' })) {
            New-Item -Path WSMan:\localhost\Listener -Transport HTTP -Address '*' -Force | Out-Null
        }
        Test-WSMan -ComputerName localhost -Port 5985 | Out-Null
        $endpoint = Get-Item WSMan:\localhost\Plugin\Microsoft.PowerShell\Enabled
        if ($endpoint.Value -ne 'true') {
            Enable-PSSessionConfiguration -Name Microsoft.PowerShell -Force -ErrorAction Stop | Out-Null
        }
        $config = Get-PSSessionConfiguration -Name Microsoft.PowerShell
        $descriptor = [System.Security.AccessControl.CommonSecurityDescriptor]::new($false, $false, $config.SecurityDescriptorSddl)
        $admins = [System.Security.Principal.SecurityIdentifier]'S-1-5-32-544'
        $grant = @($descriptor.DiscretionaryAcl | Where-Object {
            $_.SecurityIdentifier -eq $admins -and $_.AceType -eq 'AccessAllowed' -and
            ($_.AccessMask -band 0x30000000)
        })
        if (-not $grant.Count) {
            $descriptor.DiscretionaryAcl.AddAccess('Allow', $admins, 0x20000000, 'None', 'None')
            Set-PSSessionConfiguration -Name Microsoft.PowerShell -SecurityDescriptorSddl ($descriptor.GetSddlForm('All')) -Force | Out-Null
        }
        $status = 'Success'
        Write-RunnerLog -Message "Verified local WinRM on 5985. Configured Domain firewall rule for $($adminNetworks -join ', ')." -Level 'SUCCESS'
    }
    return [pscustomobject]@{
        SectionId='TechConsoleWinRM'; DisplayName='Tech Console WinRM'; ExitCode=0
        Success=$true; Status=$status; RebootRequired=$false
    }
}

function Get-StudentPasswordPolicy {
    [CmdletBinding()]
    param([string]$ExpectedSid)

    # Read the per-user flag. A blank expiration date alone is inconclusive.
    $accounts = @(Get-CimInstance -ClassName Win32_UserAccount `
        -Filter "LocalAccount = TRUE AND Name = 'CC-Student'" `
        -Property Name,SID,LocalAccount,PasswordExpires -OperationTimeoutSec 15 -ErrorAction Stop)
    if ($accounts.Count -eq 0 -and !$ExpectedSid) { return }
    if ($accounts.Count -ne 1) { throw 'Cannot verify exactly one local CC-Student account.' }
    $user = $accounts[0]
    if ($user.Name -ine 'CC-Student' -or $user.LocalAccount -isnot [bool] -or !$user.LocalAccount -or
        $user.SID -notmatch '^S-1-5-21-(?:[0-9]+-){3}[0-9]+$' -or $user.SID -match '-50[0-4]$' -or
        ($ExpectedSid -and $user.SID -ne $ExpectedSid)) {
        throw 'The local CC-Student identity could not be verified.'
    }
    if ($user.PasswordExpires -isnot [bool]) { throw 'Windows did not report the password expiration flag.' }
    return $user
}

function Invoke-StudentPasswordExpirationSection {
    [CmdletBinding()]
    param()

    $start = Get-Date
    $status = 'Failed'
    $failure = ''
    $freeze = 'Unchecked'
    $present = $before = $after = $null
    $attempted = $verified = $false
    try {
        $type = (Get-CimInstance -ClassName Win32_OperatingSystem -Property ProductType -ErrorAction Stop).ProductType
        if ($type -in @(2,3)) { $status = 'SkippedNonWorkstation' }
        elseif ($type -ne 1) { throw 'Could not verify the Windows workstation type.' }
        else {
            $user = Get-StudentPasswordPolicy
            $present = $null -ne $user
            if (!$present) { $status = 'SkippedAccountMissing' }
            elseif (!$user.PasswordExpires) {
                $before = $after = $verified = $true
                $status = 'AlreadyCompliant'
            }
            else {
                $before = $false
                $freeze = Get-CCFreeze41
                if ($freeze -eq 'Frozen') {
                    $status = 'SkippedFrozen'
                    $after = $false
                }
                elseif ($freeze -notin @('Thawed','NotInstalled')) {
                    throw 'Deep Freeze state could not be verified. No account change was attempted.'
                }
                else {
                    # Recheck the local SID after the freeze probe. Do not target a replacement or a domain user.
                    $local = Get-LocalUser -SID $user.SID -ErrorAction Stop
                    if ($local.Name -ine 'CC-Student' -or $local.SID.Value -ne $user.SID -or
                        [string]$local.PrincipalSource -ne 'Local') {
                        throw 'The local CC-Student identity changed or is not a local principal.'
                    }
                    $attempted = $true
                    Set-LocalUser -SID $local.SID -PasswordNeverExpires $true -Confirm:$false -ErrorAction Stop
                    $check = Get-StudentPasswordPolicy -ExpectedSid $user.SID
                    $after = !$check.PasswordExpires
                    if (!$after) { throw 'Windows still reports an expiring password after the update.' }
                    $verified = $true
                    $status = 'Configured'
                }
            }
        }
    }
    catch {
        $failure = $_.Exception.Message
        $status = 'Failed'
    }

    $end = Get-Date
    $result = [pscustomobject][ordered]@{
        SectionId='StudentPasswordExpiration'; DisplayName='Local CC-Student password expiration'
        Status=$status; Success=($status -ne 'Failed'); ExitCode=[int]($status -eq 'Failed')
        RebootRequired=$false; DurationSeconds=[math]::Round(($end - $start).TotalSeconds,2)
        AccountPresent=$present; DeepFreezeState=$freeze; ChangeAttempted=$attempted
        PasswordNeverExpiresBefore=$before; PasswordNeverExpiresAfter=$after
        Verified=$verified; FailureMessage=$failure
    }
    $event = [ordered]@{
        EventType='maintenance.student_password_expiration'; ComputerName=[string]$env:COMPUTERNAME
        ScriptName=$RunnerScriptName; ScriptVersion=$RunnerVersion; RunId=$RunnerRunId
        StartTime=$start.ToUniversalTime().ToString('o'); EndTime=$end.ToUniversalTime().ToString('o')
    }
    foreach ($property in $result.PSObject.Properties) { $event[$property.Name] = $property.Value }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 4 -Compress)
    }
    catch {
        $result.Success = $false
        $result.ExitCode = 1
        $result.Status = 'Failed'
        $result.FailureMessage = ("$failure Student policy telemetry failed. " + $_.Exception.Message).Trim()
    }
    $level = if (!$result.Success) { 'ERROR' } elseif ($verified) { 'SUCCESS' } elseif ($status -eq 'SkippedFrozen') { 'WARNING' } else { 'INFO' }
    Write-RunnerLog -Level $level -Message ("Local CC-Student password policy | Status={0} | PasswordNeverExpires={1} | Verified={2} | {3}" -f $result.Status,$after,$verified,$result.FailureMessage)
    return $result
}

function Invoke-ForceAutoLogonRemovalSection {
    [CmdletBinding()]
    param()

    $timer = [Diagnostics.Stopwatch]::StartNew()
    $path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    # Remove only ForceAutoLogon; retain automatic startup login and its credentials.
    $key = Get-Item -LiteralPath $path -ErrorAction Stop
    if (@($key.GetValueNames()) -contains 'ForceAutoLogon') {
        Remove-ItemProperty -LiteralPath $path -Name 'ForceAutoLogon' -ErrorAction Stop
        Write-RunnerLog -Message 'Removed ForceAutoLogon from Winlogon.' -Level 'SUCCESS'
    }
    else {
        Write-RunnerLog -Message 'ForceAutoLogon is already absent.' -Level 'INFO'
    }
    $key = Get-Item -LiteralPath $path -ErrorAction Stop
    if (@($key.GetValueNames()) -contains 'ForceAutoLogon') {
        throw 'ForceAutoLogon is still present after removal.'
    }
    $timer.Stop()
    return [pscustomobject]@{
        SectionId='ForceAutoLogonRemoval'; DisplayName='Remove forced automatic logon'
        ExitCode=0; Success=$true; Status='Success'; RebootRequired=$false
        DurationSeconds=[math]::Round($timer.Elapsed.TotalSeconds, 2)
    }
}

function Invoke-ChromeIncognitoStartupSection {
    [CmdletBinding()]
    param([string[]]$Patterns)

    $started = Get-Date
    $success = $true
    $notTargeted = -not (Test-ComputerMatchesAnyPattern -ComputerName $env:COMPUTERNAME -Patterns $Patterns)
    $failure = ''
    try {
        if ($notTargeted) {
            Write-RunnerLog -Message 'Chrome Incognito startup: computer is not targeted; startup settings unchanged.'
        }
        else {
            $chromePaths = @(
                (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),
                (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe')
            )
            if (-not @($chromePaths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf }).Count) {
                throw 'Google Chrome is not installed machine-wide. Install Chrome before applying student startup configuration.'
            }

            # The machine Run entry invokes a guarded launcher at user sign-in.
            # Only the exact ExampleStudent account launches a browser; administrator
            # and other user accounts immediately return without opening Chrome.
            $launcherRoot = Join-Path $env:ProgramData 'Compton\BrowserStartup'
            New-Item -Path $launcherRoot -ItemType Directory -Force | Out-Null
            $launcherPath = Join-Path $launcherRoot 'Launch-CCStudent-ChromeIncognito.ps1'
            $launcherLines = @(
                "# ScriptVersion: 1.0.0",
                "if (`$env:USERNAME -ine 'ExampleStudent') { exit 0 }",
                "`$ErrorActionPreference = 'Stop'",
                "`$paths = @(",
                "    (Join-Path `$env:ProgramFiles 'Google\Chrome\Application\chrome.exe'),",
                "    (Join-Path `${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe')",
                ")",
                "`$chrome = `$paths | Where-Object { Test-Path -LiteralPath `$_ -PathType Leaf } | Select-Object -First 1",
                "if (-not `$chrome) { exit 1 }",
                "Start-Process -FilePath `$chrome -ArgumentList '--incognito --new-window --start-maximized https://www.example.invalid'"
            )
            $launcherSource = ($launcherLines -join "`r`n") + "`r`n"
            [IO.File]::WriteAllText($launcherPath, $launcherSource, [Text.UTF8Encoding]::new($true))

            $runPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
            $entryName = 'LaunchComptonChromeIncognito'
            $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            $command = '"{0}" -NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{1}"' -f $psExe, $launcherPath
            New-Item -Path $runPath -Force | Out-Null
            New-ItemProperty -LiteralPath $runPath -Name $entryName -PropertyType String -Value $command -Force | Out-Null
            $verified = Get-ItemPropertyValue -LiteralPath $runPath -Name $entryName -ErrorAction Stop
            if ($verified -cne $command) { throw 'Chrome startup Run value failed verification.' }

            # Remove the exact managed Edge entry, not unrelated Edge policies.
            function Remove-ManagedEdgeRunValue {
                param([string]$HiveRoot)
                $path = "$HiveRoot\Software\Microsoft\Windows\CurrentVersion\Run"
                if (Test-Path -LiteralPath $path) {
                    $key = Get-Item -LiteralPath $path -ErrorAction Stop
                    if ($key.GetValueNames() -icontains 'LaunchComptonEdge') {
                        $key.Close()
                        Remove-ItemProperty -LiteralPath $path -Name 'LaunchComptonEdge' -ErrorAction Stop
                        Write-RunnerLog -Message "Removed deprecated managed Edge startup entry from $HiveRoot."
                    }
                    else { $key.Close() }
                }
            }
            Remove-ManagedEdgeRunValue -HiveRoot 'Registry::HKEY_LOCAL_MACHINE'
            $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { -not $_.Special -and $_.LocalPath })
            foreach ($profile in $profiles) {
                $sid = [string]$profile.SID
                if (Test-Path "Registry::HKEY_USERS\$sid") {
                    Remove-ManagedEdgeRunValue -HiveRoot "Registry::HKEY_USERS\$sid"
                    continue
                }
                $hive = Join-Path $profile.LocalPath 'NTUSER.DAT'
                if (-not (Test-Path -LiteralPath $hive -PathType Leaf)) { continue }
                $mount = 'ComptonChrome_' + [guid]::NewGuid().ToString('N')
                & reg.exe load "HKU\$mount" $hive 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "Unable to load user hive for Edge startup cleanup: $($profile.LocalPath)" }
                try { Remove-ManagedEdgeRunValue -HiveRoot "Registry::HKEY_USERS\$mount" }
                finally {
                    [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                    & reg.exe unload "HKU\$mount" 2>&1 | Out-Null
                    if ($LASTEXITCODE -ne 0) { Write-RunnerLog -Message "Unable to unload temporary user hive $mount." -Level 'ERROR'; $success = $false }
                }
            }

            # The old all-users Chrome shortcut could open a normal browser
            # for every account. Replace its behavior with the guarded launcher.
            $legacyShortcut = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup\Google Chrome.lnk'
            if (Test-Path -LiteralPath $legacyShortcut -PathType Leaf) {
                Remove-Item -LiteralPath $legacyShortcut -Force -ErrorAction Stop
                Write-RunnerLog -Message 'Removed legacy all-users Google Chrome startup shortcut.'
            }
            Write-RunnerLog -Message 'Configured Chrome Incognito at ExampleStudent sign-in: https://www.example.invalid. Autologon settings unchanged.' -Level 'SUCCESS'
        }
    }
    catch {
        $success = $false
        $failure = $_.Exception.Message
        Write-RunnerLog -Message "Chrome Incognito startup configuration failed: $failure" -Level 'ERROR'
    }
    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds,2)
    $event = [pscustomobject][ordered]@{
        EventType='maintenance.chrome_incognito_startup'; ComputerName=$env:COMPUTERNAME
        ScriptName=$RunnerScriptName; ScriptVersion=$RunnerVersion; RunId=$RunnerRunId
        TimestampUtc=(Get-Date).ToUniversalTime().ToString('o')
        Status=$(if ($notTargeted) { 'NotTargeted' } elseif ($success) { 'Success' } else { 'Failed' })
        TargetAccount='ExampleStudent'; Url='https://www.example.invalid'; FailureMessage=$failure
        DurationSeconds=$duration
    }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 5 -Compress)
        Write-RunnerJsonAtomically -Path (Join-Path $LogDirectory '04_Chrome_Incognito_Startup.latest.json') -Json ($event | ConvertTo-Json -Depth 5)
    }
    catch {
        $success = $false
        Write-RunnerLog -Message "Chrome startup telemetry failed: $($_.Exception.Message)" -Level 'ERROR'
    }
    return [pscustomobject]@{
        SectionId='ChromeIncognito'; DisplayName='ExampleStudent Chrome Incognito startup'
        ExitCode=$(if ($success) {0} else {1}); Success=$success
        RebootRequired=$false; DurationSeconds=$duration; FailureMessage=$failure
    }
}

function Get-StartupCommandFileName {
    [CmdletBinding()]
    param([AllowEmptyString()][string]$Command)

    if ([string]::IsNullOrWhiteSpace($Command)) { return '' }

    $expanded = [Environment]::ExpandEnvironmentVariables($Command.Trim())
    if ($expanded -match '^\s*"([^"]+\.(?:exe|bat|cmd|com|ps1|vbs))"') {
        return [IO.Path]::GetFileName($Matches[1])
    }
    if ($expanded -match '^\s*([^\s]+\.(?:exe|bat|cmd|com|ps1|vbs))') {
        return [IO.Path]::GetFileName($Matches[1])
    }
    return ''
}


function Test-PaperCutInitialiseStartup {
    param([string]$Name,[AllowEmptyString()][string]$Command)
    # StartupFolder shortcuts may include .lnk; Run names may be full paths.
    $leaf = [IO.Path]::GetFileName($Name.Trim())
    if ($leaf -imatch '^initialise\.bat(?:\.lnk)?$') { return $true }
    # Handles quoted/unquoted paths and cmd.exe /c wrappers. Do not accept
    # uninitialise.bat or initialise.bat.bak.
    return ($Command -imatch '(?:^|[\\/"\s])initialise\.bat(?=$|["\s])')
}

function Test-StartupItemAllowed {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [AllowEmptyString()][string]$Command,
        [Parameter(Mandatory)][string[]]$AllowList
    )

    # PaperCut login initialization is mandatory even with a caller-supplied allowlist.
    if (Test-PaperCutInitialiseStartup -Name $Name -Command $Command) { return $true }

    $candidates = New-Object System.Collections.Generic.List[string]
    $candidates.Add($Name.Trim()) | Out-Null

    try {
        $nameLeaf = [IO.Path]::GetFileName($Name.Trim())
        if (-not [string]::IsNullOrWhiteSpace($nameLeaf)) { $candidates.Add($nameLeaf) | Out-Null }
    }
    catch { }

    $commandLeaf = Get-StartupCommandFileName -Command $Command
    if (-not [string]::IsNullOrWhiteSpace($commandLeaf)) { $candidates.Add($commandLeaf) | Out-Null }

    foreach ($candidate in $candidates) {
        foreach ($allowed in @($AllowList)) {
            if ($candidate -ieq $allowed) { return $true }
            try {
                if ([IO.Path]::GetFileNameWithoutExtension($candidate) -ieq [IO.Path]::GetFileNameWithoutExtension($allowed)) {
                    return $true
                }
            }
            catch { }
        }
    }
    return $false
}

function Set-StartupApprovedState {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][bool]$Enabled,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Counters,
        [Parameter(Mandatory)][string]$Scope
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
    }

    $desiredByte = if ($Enabled) { [byte]2 } else { [byte]3 }
    $existing = $null
    try { $existing = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop } catch { }

    if ($existing -is [byte[]] -and $existing.Length -gt 0 -and $existing[0] -eq $desiredByte) {
        $Counters.Unchanged++
        return
    }

    $state = [byte[]]($desiredByte,0,0,0,0,0,0,0,0,0,0,0)
    New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType Binary -Value $state -Force -ErrorAction Stop | Out-Null
    $verified = Get-ItemPropertyValue -LiteralPath $Path -Name $Name -ErrorAction Stop
    if ($verified -isnot [byte[]] -or $verified.Length -lt 12 -or $verified[0] -ne $desiredByte) {
        throw "Startup approval verification failed for '$Name' in $Scope."
    }


    if ($Enabled) {
        $Counters.Enabled++
        Write-RunnerLog -Message "Startup allowlist enabled '$Name' for $Scope."
    }
    else {
        $Counters.Disabled++
        Write-RunnerLog -Message "Startup allowlist disabled '$Name' for $Scope."
    }
}

function Get-StartupShortcutTarget {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)

    if ([IO.Path]::GetExtension($Path) -ine '.lnk') { return $Path }
    try {
        $shell = New-Object -ComObject WScript.Shell
        return [string]($shell.CreateShortcut($Path).TargetPath)
    }
    catch { return $Path }
}

function Disable-StudentOneDriveStartupForHive {
    param([string]$HiveRoot, [System.Collections.IDictionary]$Counters, [string]$Scope)
    $base = "$HiveRoot\Software\Microsoft\Windows\CurrentVersion"
    $policy = "$HiveRoot\Software\Policies\Microsoft\OneDrive"
    New-Item -Path $policy -Force -ErrorAction Stop | Out-Null
    New-ItemProperty -LiteralPath $policy -Name EnableAutoStart -PropertyType DWord -Value 0 -Force -ErrorAction Stop | Out-Null
    foreach ($run in @("$base\Run", "$HiveRoot\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run")) {
        if (-not (Test-Path -LiteralPath $run)) { continue }
        $key = Get-Item -LiteralPath $run -ErrorAction Stop
        foreach ($name in @($key.GetValueNames())) {
            $command = [string]$key.GetValue($name)
            if ($name -like '*OneDrive*' -or $command -match '(?i)OneDrive\.exe') {
                Remove-ItemProperty -LiteralPath $run -Name $name -ErrorAction Stop
            }
        }
    }
    foreach ($category in @('Run','Run32','StartupFolder','StartupTask')) {
        $approval = "$base\Explorer\StartupApproved\$category"
        $names = @('OneDrive')
        if (Test-Path -LiteralPath $approval) { $names += @((Get-Item -LiteralPath $approval).GetValueNames() | Where-Object {$_ -like '*OneDrive*'}) }
        foreach ($name in @($names | Select-Object -Unique)) {
            Set-StartupApprovedState -Path $approval -Name $name -Enabled $false -Counters $Counters -Scope $Scope
        }
    }
    Write-RunnerLog -Message "OneDrive startup disabled for excluded profile: $Scope."
}

function Install-StudentOneDriveLogonPolicy {
    $folder = Join-Path $env:ProgramData 'Compton\StudentStartup'
    New-Item -Path $folder -ItemType Directory -Force -ErrorAction Stop | Out-Null
    $acl = New-Object Security.AccessControl.DirectorySecurity
    $acl.SetAccessRuleProtection($true,$false)
    $acl.SetOwner((New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')))
    foreach ($sid in @('S-1-5-18','S-1-5-32-544','S-1-5-32-545')) {
        $rights = if ($sid -eq 'S-1-5-32-545') {'ReadAndExecute'} else {'FullControl'}
        $rule = New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier($sid)),$rights,'ContainerInherit, ObjectInherit','None','Allow')
        [void]$acl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $folder -AclObject $acl -ErrorAction Stop
    $path = Join-Path $folder 'Set-StudentOneDriveStartup.ps1'
    $code = @'
#requires -Version 5.1
# ScriptName: Set-StudentOneDriveStartup.ps1
# ScriptVersion: 1.1.0
# Version history
# 1.1.0 - 2026-11-18
#   Check existing OneDrive startup settings and write only when needed.
#   Add -Account for elevated maintenance of an existing ExampleStudent profile,
#   including when the student is signed out. Skip absent profiles.
#   Without -Account, continue to exit immediately for other users.
# 1.0.2
#   Disable OneDrive automatic startup for the signed-in ExampleStudent account
#   through its OneDrive policy, Run entries, and StartupApproved settings.
[CmdletBinding()]
param(
    # Optional elevated maintenance mode, e.g. EXAMPLE\ExampleStudent
    [string]$Account
)
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$users = [Microsoft.Win32.Registry]::Users
$mount = $null
if (!$Account) {
    if (($identity.Name -split '\\')[-1] -ine 'ExampleStudent') { return }
    $root = [Microsoft.Win32.Registry]::CurrentUser
    $prefix = ''
} else {
    if ($Account -notmatch '^[^\\]+\\ExampleStudent$') { throw 'Specify DOMAIN\ExampleStudent or COMPUTER\ExampleStudent.' }
    $sid = ([Security.Principal.NTAccount]$Account).Translate([Security.Principal.SecurityIdentifier]).Value
    $profileKey = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid"
    if (!(Test-Path -LiteralPath $profileKey)) { return }
    $root = $users
    $prefix = "$sid\"
}

function Set-StudentStartupValue($Path, $Name, $Value, $Kind) {
    $key = $root.OpenSubKey($prefix + $Path)
    try {
        if ($key -and $key.GetValueNames() -contains $Name -and $key.GetValueKind($Name) -eq $Kind) {
            $old = $key.GetValue($Name)
            if ($Kind -eq 'DWord' -and $old -eq 0) { return }
            if ($Kind -eq 'Binary' -and $old.Length -eq 12 -and [BitConverter]::ToUInt32($old, 0) -eq 3) { return }
        }
    } finally { if ($key) { $key.Dispose() } }
    $key = $root.CreateSubKey($prefix + $Path)
    try { $key.SetValue($Name, $Value, $Kind) } finally { $key.Dispose() }
}

try {
    if ($Account -and !(Test-Path -LiteralPath "Registry::HKEY_USERS\$sid")) {
        $dir = (Get-ItemProperty -LiteralPath $profileKey -Name ProfileImagePath).ProfileImagePath
        $hive = Join-Path ([Environment]::ExpandEnvironmentVariables($dir)) 'NTUSER.DAT'
        if (!(Test-Path -LiteralPath $hive -PathType Leaf)) { return }
        $temporary = 'ComptonStudent_' + [guid]::NewGuid().ToString('N')
        & reg.exe load "HKU\$temporary" $hive | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not load the profile hive for $Account." }
        $mount = $temporary
        $prefix = "$mount\"
    }
    Set-StudentStartupValue 'Software\Policies\Microsoft\OneDrive' 'EnableAutoStart' 0 DWord
    foreach ($base in 'Software\Microsoft','Software\WOW6432Node\Microsoft') {
        $path = "$prefix$base\Windows\CurrentVersion\Run"
        $key = $root.OpenSubKey($path)
        if (!$key) { continue }
        try {
            $remove = @($key.GetValueNames() | Where-Object {
                $_ -like '*OneDrive*' -or [string]$key.GetValue($_) -match 'OneDrive\.exe'
            })
        } finally { $key.Dispose() }
        if ($remove.Count) {
            $key = $root.OpenSubKey($path, $true)
            try { foreach ($name in $remove) { $key.DeleteValue($name, $false) } } finally { $key.Dispose() }
        }
    }
    $disabled = [byte[]](3,0,0,0,0,0,0,0,0,0,0,0)
    foreach ($category in 'Run','Run32','StartupFolder','StartupTask') {
        $path = "Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\$category"
        $names = @('OneDrive')
        $key = $root.OpenSubKey($prefix + $path)
        if ($key) {
            try { $names += @($key.GetValueNames() | Where-Object { $_ -like '*OneDrive*' -and $_ -ne 'OneDrive' }) }
            finally { $key.Dispose() }
        }
        foreach ($name in $names) { Set-StudentStartupValue $path $name $disabled Binary }
    }
} finally {
    if ($mount) {
        & reg.exe unload "HKU\$mount" | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Could not unload HKU\$mount." }
    }
}
'@
    $tokens=$null; $errors=$null
    [void][Management.Automation.Language.Parser]::ParseInput($code,[ref]$tokens,[ref]$errors)
    if ($errors.Count -gt 0) {throw 'Student OneDrive logon helper has parser errors.'}
    [IO.File]::WriteAllText($path,$code,(New-Object Text.UTF8Encoding($true)))
    $component = 'HKLM:\SOFTWARE\Microsoft\Active Setup\Installed Components\{2D9F5842-281D-4BCF-9AEC-9A4624CA7341}'
    # A user-specific interactive task also covers a freshly created student profile.
    $computer = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $accounts = @()
    if ($computer.PartOfDomain) { $accounts += "$($computer.Domain)\ExampleStudent" }
    $local = Get-LocalUser -Name 'ExampleStudent' -ErrorAction SilentlyContinue
    if ($local) { $accounts += "$env:COMPUTERNAME\ExampleStudent" }

    $ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $action = New-ScheduledTaskAction -Execute $ps -Argument ('-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $path + '"')
    foreach ($account in $accounts) {
        $sid = ([Security.Principal.NTAccount]$account).Translate([Security.Principal.SecurityIdentifier]).Value
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $sid
        $principal = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive -RunLevel Limited
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
        Register-ScheduledTask -TaskName "Compton. Student OneDrive Startup ($sid)" -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
    }
    if (Test-Path -LiteralPath $component) {
        Remove-Item -LiteralPath $component -Recurse -Force -ErrorAction Stop
    }
    Write-RunnerLog -Message "Retired student OneDrive Active Setup. Installed helper v1.1.0 and configured student logon task(s) for: $($accounts -join ', ')."
}

function Invoke-StartupHiveUnload {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$MountName)

    # Native stderr must not escape a caller's finally block under PowerShell 5.1.
    $ErrorActionPreference = 'Continue'
    try {
        $nativeOutput = @(& reg.exe unload "HKU\$MountName" 2>&1)
        $nativeExitCode = $LASTEXITCODE
        return [pscustomobject]@{
            Success = ($nativeExitCode -eq 0)
            Message = "ExitCode=$nativeExitCode; $($nativeOutput -join ' ')"
        }
    }
    catch {
        return [pscustomobject]@{ Success=$false; Message=[string]$_.Exception.Message }
    }
}

function Set-StartupAllowlistForHive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$HiveRoot,
        [Parameter(Mandatory)][string]$Scope,
        [AllowEmptyString()][string]$ProfilePath,
        [Parameter(Mandatory)][string[]]$AllowList,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Counters,
        [switch]$MachineScope,
        [switch]$PaperCutOnly
    )

    $base = "$HiveRoot\Software\Microsoft\Windows\CurrentVersion"
    $approvedBase = "$base\Explorer\StartupApproved"
    $processed = @{}
    $studentProfile = $false
    if (-not $MachineScope -and -not [string]::IsNullOrWhiteSpace($ProfilePath)) {
        $studentProfile = (Split-Path -Leaf $ProfilePath) -match '^(?i:ExampleStudent|ExampleAdmin)(?:\..+)?$'
        # Resolve the registered SID when possible; profile folders can be renamed.
        foreach ($profile in @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\*' -ErrorAction SilentlyContinue)) {
            if ([Environment]::ExpandEnvironmentVariables([string]$profile.ProfileImagePath) -ine $ProfilePath) { continue }
            try {
                $sid = New-Object Security.Principal.SecurityIdentifier([string]$profile.PSChildName)
                $account = $sid.Translate([Security.Principal.NTAccount]).Value
                $studentProfile = (($account -split '\\')[-1] -in @('ExampleStudent','ExampleAdmin'))
            } catch { }
            break
        }
    }

    # Runs under SYSTEM: edit the actual user hive, never SYSTEM's HKCU.
    # Default User receives these values too, so newly created profiles inherit them.
    if (-not $MachineScope -and -not $PaperCutOnly -and -not $studentProfile) {
        $oneDrivePolicy = "$HiveRoot\Software\Policies\Microsoft\OneDrive"
        New-Item -Path $oneDrivePolicy -Force -ErrorAction Stop | Out-Null
        New-ItemProperty -LiteralPath $oneDrivePolicy -Name 'EnableAutoStart' -PropertyType DWord -Value 1 -Force -ErrorAction Stop | Out-Null
        # Suppress the end-of-setup tutorial; this does not bypass authentication.
        $oneDriveUserSettings = "$HiveRoot\Software\Microsoft\OneDrive"
        New-Item -Path $oneDriveUserSettings -Force -ErrorAction Stop | Out-Null
        New-ItemProperty -LiteralPath $oneDriveUserSettings -Name 'DisableTutorial' -PropertyType DWord -Value 1 -Force -ErrorAction Stop | Out-Null
        # Retry a recorded OneAuth failure only for profiles without a business account.
        # Preserve successful setup markers and all existing account configurations.
        $businessAccounts = @(Get-ChildItem -LiteralPath "$oneDriveUserSettings\Accounts" -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like 'Business*' })
        if ($businessAccounts.Count -eq 0) {
            $settings = Get-ItemProperty -LiteralPath $oneDriveUserSettings -ErrorAction Stop
            if ($null -ne $settings.PSObject.Properties['OneAuthUnrecoverableTimestamp']) {
                Remove-ItemProperty -LiteralPath $oneDriveUserSettings -Name 'OneAuthUnrecoverableTimestamp' -ErrorAction Stop
                Write-RunnerLog -Message "Cleared OneAuth failure timestamp for $Scope; silent setup will be retried at Windows sign-in."
            }
        }
        $oneDriveExe = $null
        foreach ($programRoot in @($env:ProgramW6432, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
            if ([string]::IsNullOrWhiteSpace($programRoot)) { continue }
            $candidate = Join-Path $programRoot 'Microsoft OneDrive\OneDrive.exe'
            if (Test-Path -LiteralPath $candidate -PathType Leaf) { $oneDriveExe = $candidate; break }
        }
        if (-not $oneDriveExe) {
            # Keep the variable unexpanded for future profiles; Windows expands it at login.
            $oneDriveExe = '%LOCALAPPDATA%\Microsoft\OneDrive\OneDrive.exe'
            $profileExe = Join-Path $ProfilePath 'AppData\Local\Microsoft\OneDrive\OneDrive.exe'
            if (-not (Test-Path -LiteralPath $profileExe -PathType Leaf)) {
                Write-RunnerLog -Message "OneDrive executable missing for $Scope. Startup configured, but install OneDrive (preferably per-machine) before login validation." -Level 'WARNING'
            }
        }
        $runPath = "$base\Run"
        New-Item -Path $runPath -Force -ErrorAction Stop | Out-Null
        # Normal launch allows setup/sign-in UI when silent configuration cannot finish.
        $oneDriveCommand = '"{0}"' -f $oneDriveExe
        New-ItemProperty -LiteralPath $runPath -Name 'OneDrive' -PropertyType ExpandString -Value $oneDriveCommand -Force -ErrorAction Stop | Out-Null
        $key = Get-Item -LiteralPath $runPath -ErrorAction Stop
        try { $actual = $key.GetValue('OneDrive', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) }
        finally { $key.Close() }
        if ($actual -cne $oneDriveCommand) { throw "OneDrive startup verification failed for $Scope." }
        if ((Get-ItemPropertyValue -LiteralPath $oneDrivePolicy -Name 'EnableAutoStart' -ErrorAction Stop) -ne 1) { throw "OneDrive autostart policy verification failed for $Scope." }
        Write-RunnerLog -Message "OneDrive login startup configured for $Scope; interactive sign-in remains available."
    }

    $wowBase = "$HiveRoot\Software\WOW6432Node\Microsoft\Windows\CurrentVersion"
    $runMappings = @(
        [pscustomobject]@{ Source="$base\Run"; Approved="$approvedBase\Run" },
        [pscustomobject]@{ Source="$wowBase\Run"; Approved="$approvedBase\Run32" }
    )

    foreach ($mapping in $runMappings) {
        if (-not (Test-Path -LiteralPath $mapping.Source)) { continue }
        $properties = (Get-ItemProperty -LiteralPath $mapping.Source -ErrorAction Stop).PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' }
        foreach ($property in @($properties)) {
            if ($PaperCutOnly -and -not (Test-PaperCutInitialiseStartup -Name $property.Name -Command ([string]$property.Value))) { continue }
            $allowed = Test-StartupItemAllowed -Name $property.Name -Command ([string]$property.Value) -AllowList $AllowList
            if ($studentProfile -and ($property.Name -like '*OneDrive*' -or [string]$property.Value -match '(?i)OneDrive\.exe')) { $allowed = $false }
            Set-StartupApprovedState -Path $mapping.Approved -Name $property.Name -Enabled $allowed -Counters $Counters -Scope $Scope
            $processed[("{0}|{1}" -f $mapping.Approved,$property.Name).ToLowerInvariant()] = $true
        }
    }

    $startupFolder = if ($MachineScope) {
        Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup'
    }
    elseif (-not [string]::IsNullOrWhiteSpace($ProfilePath)) {
        Join-Path $ProfilePath 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup'
    }
    else { '' }

    if (-not [string]::IsNullOrWhiteSpace($startupFolder) -and (Test-Path -LiteralPath $startupFolder -PathType Container)) {
        foreach ($file in @(Get-ChildItem -LiteralPath $startupFolder -File -Force -ErrorAction SilentlyContinue)) {
            $target = Get-StartupShortcutTarget -Path $file.FullName
            if ($PaperCutOnly -and -not (Test-PaperCutInitialiseStartup -Name $file.Name -Command $target)) { continue }
            $allowed = Test-StartupItemAllowed -Name $file.Name -Command $target -AllowList $AllowList
            if ($studentProfile -and ($file.Name -like '*OneDrive*' -or $target -match '(?i)OneDrive\.exe')) { $allowed = $false }
            $approvedPath = "$approvedBase\StartupFolder"
            Set-StartupApprovedState -Path $approvedPath -Name $file.Name -Enabled $allowed -Counters $Counters -Scope $Scope
            $processed[("{0}|{1}" -f $approvedPath,$file.Name).ToLowerInvariant()] = $true
        }
    }

    # Include packaged StartupTask entries and orphaned approval records that
    # Task Manager still displays even when they are not represented by Run.
    foreach ($subKey in @('Run','Run32','StartupFolder','StartupTask')) {
        $approvedPath = "$approvedBase\$subKey"
        if (-not (Test-Path -LiteralPath $approvedPath)) { continue }
        $properties = (Get-ItemProperty -LiteralPath $approvedPath -ErrorAction Stop).PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS' }
        foreach ($property in @($properties)) {
            $identity = ("{0}|{1}" -f $approvedPath,$property.Name).ToLowerInvariant()
            if ($processed.ContainsKey($identity)) { continue }
            if ($PaperCutOnly -and -not (Test-PaperCutInitialiseStartup -Name $property.Name -Command '')) { continue }
            $allowed = Test-StartupItemAllowed -Name $property.Name -Command '' -AllowList $AllowList
            if ($studentProfile -and $property.Name -like '*OneDrive*') { $allowed = $false }
            Set-StartupApprovedState -Path $approvedPath -Name $property.Name -Enabled $allowed -Counters $Counters -Scope $Scope
        }
    }


    if (-not $MachineScope) {
        $machineBase = 'Registry::HKEY_LOCAL_MACHINE\Software'
        foreach ($map in @(
            @{Source="$machineBase\Microsoft\Windows\CurrentVersion\Run";Approval='Run'},
            @{Source="$machineBase\WOW6432Node\Microsoft\Windows\CurrentVersion\Run";Approval='Run32'}
        )) {
            if (-not (Test-Path -LiteralPath $map.Source)) { continue }
            $properties = (Get-ItemProperty -LiteralPath $map.Source -ErrorAction Stop).PSObject.Properties
            foreach ($property in $properties) {
                if ($property.Name -match '^PS') { continue }
                if (Test-PaperCutInitialiseStartup -Name $property.Name -Command ([string]$property.Value)) {
                    Set-StartupApprovedState -Path "$approvedBase\$($map.Approval)" -Name $property.Name -Enabled $true -Counters $Counters -Scope $Scope
                }
            }
        }
        $commonStartup = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Startup'
        foreach ($file in @(Get-ChildItem -LiteralPath $commonStartup -File -Force -ErrorAction SilentlyContinue)) {
            $target = Get-StartupShortcutTarget -Path $file.FullName
            if (Test-PaperCutInitialiseStartup -Name $file.Name -Command $target) {
                Set-StartupApprovedState -Path "$approvedBase\StartupFolder" -Name $file.Name -Enabled $true -Counters $Counters -Scope $Scope
            }
        }
    }

    if ($studentProfile -and -not $PaperCutOnly) {
        Disable-StudentOneDriveStartupForHive -HiveRoot $HiveRoot -Counters $Counters -Scope $Scope
    }
    $Counters.HivesProcessed++
}

function Disable-HpConsumerNotificationLaunchers {
    [CmdletBinding()]
    param()

    $result = [ordered]@{
        ProcessesStopped = 0
        TasksDisabled    = 0
        TasksUnchanged   = 0
        Failures         = 0
        FailureMessages  = (New-Object System.Collections.Generic.List[string])
    }
    $targetPattern = '(?i)(HP\s*Notifications?|HPNotifications|HP\s*System\s*Tray|HPSystemTray|HPSysTray)'

    # These are user-facing notification/tray processes only. Do not match HP
    # audio, driver, BIOS, HPIA, HPCMSL, analytics, or support services broadly.
    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
        $_.ProcessName -match '^(?i:HPNotifications|HPSystemTray|HPSysTray)$'
    })) {
        try {
            Stop-Process -Id $process.Id -Force -ErrorAction Stop
            $result.ProcessesStopped++
            Write-RunnerLog -Message "Stopped HP consumer notification process '$($process.ProcessName)' (PID $($process.Id))."
        }
        catch {
            $result.Failures++
            $message = "Process $($process.ProcessName): $($_.Exception.Message)"
            $result.FailureMessages.Add($message) | Out-Null
            Write-RunnerLog -Message "Unable to stop HP consumer notification process '$($process.ProcessName)': $($_.Exception.Message)" -Level 'ERROR'
        }
    }

    try {
        $tasks = @(Get-ScheduledTask -ErrorAction Stop)
        foreach ($task in $tasks) {
            $taskName = [string]$task.TaskName
            $taskPath = [string]$task.TaskPath
            $actionText = New-Object System.Collections.Generic.List[string]

            $actionsProperty = $task.PSObject.Properties['Actions']
            $taskActions = if ($null -ne $actionsProperty) { @($actionsProperty.Value) } else { @() }
            foreach ($action in $taskActions) {
                foreach ($propertyName in @('Execute','Arguments','WorkingDirectory')) {
                    $property = $action.PSObject.Properties[$propertyName]
                    if ($null -ne $property -and -not [string]::IsNullOrWhiteSpace([string]$property.Value)) {
                        $actionText.Add([string]$property.Value) | Out-Null
                    }
                }
            }

            $identity = "$taskPath$taskName $($actionText -join ' ')"
            if ($identity -notmatch $targetPattern) { continue }

            if ([string]$task.State -eq 'Disabled') {
                $result.TasksUnchanged++
                continue
            }

            try {
                Disable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
                $result.TasksDisabled++
                Write-RunnerLog -Message "Disabled HP consumer notification scheduled task '$taskPath$taskName'."
            }
            catch {
                $result.Failures++
                $message = "Scheduled task ${taskPath}${taskName}: $($_.Exception.Message)"
                $result.FailureMessages.Add($message) | Out-Null
                Write-RunnerLog -Message "Unable to disable HP consumer notification scheduled task '$taskPath$taskName': $($_.Exception.Message)" -Level 'ERROR'
            }
        }
    }
    catch {
        $result.Failures++
        $message = "Scheduled-task discovery: $($_.Exception.Message)"
        $result.FailureMessages.Add($message) | Out-Null
        Write-RunnerLog -Message "Unable to inspect HP consumer notification scheduled tasks: $($_.Exception.Message)" -Level 'ERROR'
    }

    return [pscustomobject]$result
}

function Invoke-StartupAppAllowlistSection {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$AllowList)

    $started = Get-Date
    $counters = [ordered]@{ HivesProcessed=0; Enabled=0; Disabled=0; Unchanged=0; Failures=0 }
    $failureMessages = New-Object System.Collections.Generic.List[string]
    Write-RunnerLog -Message "Starting startup-app allowlist enforcement. Allowed=$($AllowList -join ', ')"

    $hpSuppression = Disable-HpConsumerNotificationLaunchers
    if ($hpSuppression.Failures -gt 0) {
        $counters.Failures += [int]$hpSuppression.Failures
        foreach ($message in @($hpSuppression.FailureMessages)) {
            $failureMessages.Add("HP notification suppression: $message") | Out-Null
        }
    }

    try { Install-StudentOneDriveLogonPolicy }
    catch {
        $counters.Failures++
        $failureMessages.Add("ExampleStudent OneDrive logon policy: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "ExampleStudent OneDrive logon policy failed: $($_.Exception.Message)" -Level 'ERROR'
    }

    # OneDrive startup approval alone does not configure sign-in or create a Run entry.
    try {
        $oneDriveMachinePolicy = 'HKLM:\SOFTWARE\Policies\Microsoft\OneDrive'
        $oneDriveWindowsPolicy = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OneDrive'
        foreach ($path in @($oneDriveMachinePolicy, $oneDriveWindowsPolicy)) {
            New-Item -Path $path -Force -ErrorAction Stop | Out-Null
        }
        foreach ($setting in @(
            @{ Path=$oneDriveMachinePolicy; Name='SilentAccountConfig'; Value=1 },
            @{ Path=$oneDriveMachinePolicy; Name='DisableAutoConfig'; Value=0 },
            @{ Path=$oneDriveMachinePolicy; Name='FilesOnDemandEnabled'; Value=1 },
            @{ Path=$oneDriveWindowsPolicy; Name='DisableFileSyncNGSC'; Value=0 }
        )) {
            New-ItemProperty -LiteralPath $setting.Path -Name $setting.Name -PropertyType DWord -Value $setting.Value -Force -ErrorAction Stop | Out-Null
            if ((Get-ItemPropertyValue -LiteralPath $setting.Path -Name $setting.Name -ErrorAction Stop) -ne $setting.Value) {
                throw "OneDrive policy verification failed: $($setting.Name)"
            }
        }
        Write-RunnerLog -Message 'OneDrive enabled; Windows-credential sign-in requested. Entra/hybrid join and authentication policy determine silent sign-in success. No user sign-in was tested under SYSTEM.'
    }
    catch {
        $counters.Failures++
        $failureMessages.Add("OneDrive machine policies: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "OneDrive machine policy configuration failed: $($_.Exception.Message)" -Level 'ERROR'
    }

    # Prevent Edge Startup Boost and background mode from recreating a browser
    # startup entry after the allowlist has disabled msedge.exe.
    try {
        $edgePolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'
        if (-not (Test-Path -LiteralPath $edgePolicyPath)) {
            New-Item -Path $edgePolicyPath -Force -ErrorAction Stop | Out-Null
        }
        New-ItemProperty -LiteralPath $edgePolicyPath -Name 'StartupBoostEnabled' -PropertyType DWord -Value 0 -Force -ErrorAction Stop | Out-Null
        New-ItemProperty -LiteralPath $edgePolicyPath -Name 'BackgroundModeEnabled' -PropertyType DWord -Value 0 -Force -ErrorAction Stop | Out-Null
    }
    catch {
        $counters.Failures++
        $failureMessages.Add("Microsoft Edge startup policies: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "Unable to enforce Microsoft Edge startup policies: $($_.Exception.Message)" -Level 'ERROR'
    }

    try {
        Set-StartupAllowlistForHive -HiveRoot 'Registry::HKEY_LOCAL_MACHINE' -Scope 'Local Machine' -ProfilePath '' -AllowList $AllowList -Counters $counters -MachineScope
    }
    catch {
        $counters.Failures++
        $failureMessages.Add("Local Machine: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "Startup allowlist failed for Local Machine: $($_.Exception.Message)" -Level 'ERROR'
    }

    $profileEntries = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^S-1-(?:5-21|12-1)-(?:\d+-){3}\d+$' })
    $loadedSids = @(Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^S-1-(?:5-21|12-1)-(?:\d+-){3}\d+$' } |
        Select-Object -ExpandProperty PSChildName)

    foreach ($profile in $profileEntries) {
        $sid = [string]$profile.PSChildName
        $profilePath = [Environment]::ExpandEnvironmentVariables([string]$profile.ProfileImagePath)
        # Do not mount or modify the excluded local maintenance account's hive.
        $skipMaintenanceProfile = (Split-Path -Leaf $profilePath) -match '^(?i:ExampleAdmin)(?:\..+)?$'
        try {
            $profileSid = New-Object Security.Principal.SecurityIdentifier($sid)
            $profileAccount = $profileSid.Translate([Security.Principal.NTAccount]).Value
            if (($profileAccount -split '\\')[-1] -ieq 'ExampleAdmin') { $skipMaintenanceProfile = $true }
        } catch { }
        if ($skipMaintenanceProfile) {
            Write-RunnerLog -Message "Skipping ExampleAdmin startup profile without mounting or changing its hive: $profilePath."
            continue
        }
        if ($sid -in $loadedSids) {
            try {
                Set-StartupAllowlistForHive -HiveRoot "Registry::HKEY_USERS\$sid" -Scope $profilePath -ProfilePath $profilePath -AllowList $AllowList -Counters $counters
            }
            catch {
                $counters.Failures++
                $failureMessages.Add("${profilePath}: $($_.Exception.Message)") | Out-Null
                Write-RunnerLog -Message "Startup allowlist failed for loaded profile $profilePath`: $($_.Exception.Message)" -Level 'ERROR'
            }
            continue
        }

        $hiveFile = Join-Path $profilePath 'NTUSER.DAT'
        if (-not (Test-Path -LiteralPath $hiveFile -PathType Leaf)) { continue }
        $mountName = 'ComptonStartup_{0}' -f ([guid]::NewGuid().ToString('N'))
        $mounted = $false
        try {
            & reg.exe load "HKU\$mountName" $hiveFile 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "reg.exe load returned $LASTEXITCODE" }
            $mounted = $true
            Set-StartupAllowlistForHive -HiveRoot "Registry::HKEY_USERS\$mountName" -Scope $profilePath -ProfilePath $profilePath -AllowList $AllowList -Counters $counters
        }
        catch {
            $counters.Failures++
            $failureMessages.Add("${profilePath}: $($_.Exception.Message)") | Out-Null
            Write-RunnerLog -Message "Startup allowlist failed for offline profile $profilePath`: $($_.Exception.Message)" -Level 'ERROR'
        }
        finally {
            if ($mounted) {
                [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                $unloadResult = Invoke-StartupHiveUnload -MountName $mountName
                if (-not $unloadResult.Success) {
                    $counters.Failures++
                    $failureMessages.Add("Hive unload $mountName`: $($unloadResult.Message)") | Out-Null
                    Write-RunnerLog -Message "Startup hive unload failed for $mountName`: $($unloadResult.Message)" -Level 'ERROR'
                }
            }
        }
    }

    $defaultHive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
    if (Test-Path -LiteralPath $defaultHive -PathType Leaf) {
        $mountName = 'ComptonStartupDefault_{0}' -f ([guid]::NewGuid().ToString('N'))
        $mounted = $false
        try {
            & reg.exe load "HKU\$mountName" $defaultHive 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "reg.exe load returned $LASTEXITCODE" }
            $mounted = $true
            Set-StartupAllowlistForHive -HiveRoot "Registry::HKEY_USERS\$mountName" -Scope 'Default User' -ProfilePath (Split-Path -Parent $defaultHive) -AllowList $AllowList -Counters $counters
        }
        catch {
            $counters.Failures++
            $failureMessages.Add("Default User: $($_.Exception.Message)") | Out-Null
            Write-RunnerLog -Message "Startup allowlist failed for Default User: $($_.Exception.Message)" -Level 'ERROR'
        }
        finally {
            if ($mounted) {
                [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                $unloadResult = Invoke-StartupHiveUnload -MountName $mountName
                if (-not $unloadResult.Success) {
                    $counters.Failures++
                    $failureMessages.Add("Hive unload $mountName`: $($unloadResult.Message)") | Out-Null
                    Write-RunnerLog -Message "Startup hive unload failed for $mountName`: $($unloadResult.Message)" -Level 'ERROR'
                }
            }
        }
    }

    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds,2)
    $success = ($counters.Failures -eq 0)
    $event = [pscustomobject][ordered]@{
        EventType='maintenance.startup_allowlist'; ComputerName=$env:COMPUTERNAME
        ScriptName=$RunnerScriptName; ScriptVersion=$RunnerVersion; RunId=$RunnerRunId
        TimestampUtc=(Get-Date).ToUniversalTime().ToString('o')
        Status=$(if ($success) { 'Compliant' } else { 'CompletedWithErrors' })
        AllowedItems=@($AllowList); HivesProcessed=$counters.HivesProcessed
        ItemsEnabled=$counters.Enabled; ItemsDisabled=$counters.Disabled
        ItemsUnchanged=$counters.Unchanged; FailureCount=$counters.Failures
        HpNotificationProcessesStopped=[int]$hpSuppression.ProcessesStopped
        HpNotificationTasksDisabled=[int]$hpSuppression.TasksDisabled
        HpNotificationTasksUnchanged=[int]$hpSuppression.TasksUnchanged
        Failures=[string[]]$failureMessages; DurationSeconds=$duration
    }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 6 -Compress)
        Write-RunnerJsonAtomically -Path (Join-Path $LogDirectory '04_Startup_App_Allowlist.latest.json') -Json ($event | ConvertTo-Json -Depth 6)
    }
    catch {
        $success = $false
        $counters.Failures++
        Write-RunnerLog -Message "Unable to publish startup allowlist telemetry: $($_.Exception.Message)" -Level 'ERROR'
    }

    Write-RunnerLog -Message "Completed startup-app allowlist enforcement. Hives=$($counters.HivesProcessed); Enabled=$($counters.Enabled); Disabled=$($counters.Disabled); Unchanged=$($counters.Unchanged); Failures=$($counters.Failures)" -Level $(if ($success) { 'SUCCESS' } else { 'ERROR' })
    return [pscustomobject][ordered]@{
        SectionId='StartupAppAllowlist'; DisplayName='Windows startup-app allowlist and HP notification suppression'
        ExitCode=$(if ($success) { 0 } else { 1 }); Success=$success
        RebootRequired=$false; DurationSeconds=$duration
        HivesProcessed=$counters.HivesProcessed; ItemsEnabled=$counters.Enabled
        ItemsDisabled=$counters.Disabled; ItemsUnchanged=$counters.Unchanged
        HpNotificationProcessesStopped=[int]$hpSuppression.ProcessesStopped
        HpNotificationTasksDisabled=[int]$hpSuppression.TasksDisabled
        FailureCount=$counters.Failures
    }
}

function Get-ForwardingPolicyState {
    param($Value,[string]$Store)
    $text=[string]$Value
    if ($text -in @('Disabled','0')) { return 'Disabled' }
    if ($text -in @('Enabled','1')) { return 'Enabled' }
    if ($Store -eq 'PersistentStore' -and ([string]::IsNullOrWhiteSpace($text) -or $text -in @('NotConfigured','2'))) { return 'Inherited' }
    return 'Unknown'
}

function Invoke-RemoteAccessDisableSection {
    [CmdletBinding()]
    param()
    $started = Get-Date
    $status = 'Failed'
    $success = $false
    $beforeStatus = 'Unknown'
    $beforeStartup = 'Unknown'
    $afterStatus = 'Unknown'
    $afterStartup = 'Unknown'
    $changesMade = $false
    $routingBefore = $null
    $routingAfter = $null
    $forwardingChanged = 0
    $rebootRequired = $false
    $failure = ''
    Write-RunnerLog -Message 'Starting lab policy: stop and disable Routing and Remote Access (RemoteAccess).'
    try {
        # Script 04 is for lab workstations; do not apply this service policy to servers.
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        if ([int]$os.ProductType -ne 1) {
            $status = 'SkippedNonWorkstation'
            $success = $true
            Write-RunnerLog -Message 'RemoteAccess policy skipped: this system is not a workstation.' -Level 'WARNING'
        }
        else {
            $service = $null
            try { $service = Get-Service -Name 'RemoteAccess' -ErrorAction Stop }
            catch {
                if ($_.FullyQualifiedErrorId -notlike 'NoServiceFoundForGivenName*') { throw }
            }
            if ($null -eq $service) {
                $status = 'NotInstalled'
                $success = $true
                $afterStatus = 'NotInstalled'
                $afterStartup = 'NotInstalled'
            }
            else {
                $beforeStatus = [string]$service.Status
                $beforeStartup = [string]$service.StartType
                if ($beforeStartup -ne 'Disabled') {
                    Set-Service -Name 'RemoteAccess' -StartupType Disabled -ErrorAction Stop
                    $changesMade = $true
                }
                # ServiceController waits are bounded; no dependent services are force-stopped.
                $service.Refresh()
                if ([string]$service.Status -ne 'Stopped') {
                    if ([string]$service.Status -ne 'StopPending') { $service.Stop() }
                    $service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped,[TimeSpan]::FromSeconds(15))
                    $changesMade = $true
                }
                $verified = Get-Service -Name 'RemoteAccess' -ErrorAction Stop
                $afterStatus = [string]$verified.Status
                $afterStartup = [string]$verified.StartType
                if ($afterStatus -ne 'Stopped' -or $afterStartup -ne 'Disabled') {
                    throw "RemoteAccess verification failed: State=$afterStatus; Startup=$afterStartup"
                }
                $success = $true
                $status = if ($changesMade) { 'Configured' } else { 'AlreadyCompliant' }
            }
            # Apply the routing policy even when the RemoteAccess service is absent.
            $routingPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
            $routingItem = Get-ItemProperty -LiteralPath $routingPath -ErrorAction Stop
            $routingProperty = $routingItem.PSObject.Properties['IPEnableRouter']
            if ($null -ne $routingProperty) { $routingBefore = [int]$routingProperty.Value }
            if ($null -eq $routingBefore -or $routingBefore -ne 0) {
                New-ItemProperty -LiteralPath $routingPath -Name 'IPEnableRouter' -PropertyType DWord -Value 0 -Force -ErrorAction Stop | Out-Null
                $changesMade = $true
                $rebootRequired = $true
            }
            foreach ($store in @('ActiveStore','PersistentStore')) {
                foreach ($interface in @(Get-NetIPInterface -AddressFamily IPv4 -PolicyStore $store -ErrorAction Stop)) {
                    if ((Get-ForwardingPolicyState -Value $interface.Forwarding -Store $store) -eq 'Enabled') {
                        Set-NetIPInterface -InterfaceIndex $interface.InterfaceIndex -AddressFamily IPv4 -PolicyStore $store -Forwarding Disabled -ErrorAction Stop
                        $forwardingChanged++
                        $changesMade = $true
                        $rebootRequired = $true
                    }
                }
                $verifiedInterfaces = @(Get-NetIPInterface -AddressFamily IPv4 -PolicyStore $store -ErrorAction Stop)
                $remaining = @($verifiedInterfaces | Where-Object { (Get-ForwardingPolicyState -Value $_.Forwarding -Store $store) -notin @('Disabled','Inherited') })
                if ($remaining.Count -gt 0) {
                    $details = ($remaining | ForEach-Object { "Index=$($_.InterfaceIndex),Alias=$($_.InterfaceAlias),Forwarding=$($_.Forwarding)" }) -join '; '
                    throw "IPv4 forwarding verification failed in $store for $($remaining.Count) interface(s): $details"
                }
                Write-RunnerLog -Message ("IPv4 forwarding verified: Store=$store; Interfaces=$($verifiedInterfaces.Count); inherited persistent values are permitted only with disabled active forwarding.")
            }
            $activeRemaining = @(Get-NetIPInterface -AddressFamily IPv4 -PolicyStore ActiveStore -ErrorAction Stop | Where-Object { (Get-ForwardingPolicyState -Value $_.Forwarding -Store ActiveStore) -ne 'Disabled' })
            if ($activeRemaining.Count) { throw 'IPv4 active forwarding is not verified disabled after persistent configuration.' }
            $routingAfter = [int](Get-ItemPropertyValue -LiteralPath $routingPath -Name 'IPEnableRouter' -ErrorAction Stop)
            if ($routingAfter -ne 0) { throw "IPEnableRouter verification failed: $routingAfter" }
            $success = $true
            $status = if ($changesMade) { 'Configured' } else { 'AlreadyCompliant' }
            Write-RunnerLog -Message "IP_ROUTING_POLICY|IPEnableRouter=$routingAfter|IPv4Forwarding=Disabled|ChangedInterfaceSettings=$forwardingChanged|RebootRequired=$rebootRequired|VerifyAfterReboot=ipconfig/all" -Level 'SUCCESS'
        }
    }
    catch {
        $success = $false
        $status = 'Failed'
        $failure = $_.Exception.Message
        Write-RunnerLog -Message "RemoteAccess lab policy failed: $failure" -Level 'ERROR'
    }
    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds,2)
    $event = [pscustomobject][ordered]@{
        EventType='maintenance.remote_access_policy';ComputerName=[string]$env:COMPUTERNAME
        ScriptName=$RunnerScriptName;ScriptVersion=$RunnerVersion;RunId=$RunnerRunId
        TimestampUtc=(Get-Date).ToUniversalTime().ToString('o');Status=$status
        ServiceName='RemoteAccess';PreviousState=$beforeStatus;PreviousStartupType=$beforeStartup
        VerifiedState=$afterStatus;VerifiedStartupType=$afterStartup;ChangesMade=[bool]$changesMade
        Success=[bool]$success;FailureMessage=$failure;DurationSeconds=$duration
        IPEnableRouterBefore=$routingBefore;IPEnableRouterVerified=$routingAfter
        IPv4ForwardingSettingsChanged=$forwardingChanged;RebootRequired=[bool]$rebootRequired
    }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 4 -Compress)
        Write-RunnerJsonAtomically -Path (Join-Path $LogDirectory '04_Remote_Access_Policy.latest.json') -Json ($event | ConvertTo-Json -Depth 4)
    }
    catch {
        $success = $false
        $status = 'Failed'
        $failure = "RemoteAccess telemetry publication failed: $($_.Exception.Message)"
        Write-RunnerLog -Message $failure -Level 'ERROR'
    }
    Write-RunnerLog -Message "REMOTE_ACCESS_POLICY|Status=$status|Service=RemoteAccess|State=$afterStatus|Startup=$afterStartup|Success=$success" -Level $(if ($success) { 'SUCCESS' } else { 'ERROR' })
    return [pscustomobject][ordered]@{
        SectionId='RemoteAccessDisable';DisplayName='Disable lab RemoteAccess and IPv4 routing'
        ExitCode=$(if ($success) {0} else {1});Success=$success;Status=$status
        RebootRequired=$rebootRequired;DurationSeconds=$duration;ChangesMade=$changesMade
        FailureMessage=$failure
    }
}

function Invoke-EventLogCapacitySection {
    # Faronics confirmed that the classic MaxSize registry values drive retained
    # Event Log volume growth. DEMO-501 expanded 100 -> 296 MB after a thawed boot.
    $started=Get-Date
    $status='Compliant'; $success=$true; $failure=$null
    $changed=$false; $backup=$null; $freeze='Unknown'
    $rows=New-Object 'System.Collections.Generic.List[object]'
    $volumes=New-Object 'System.Collections.Generic.List[object]'
    try {
        $installation=Get-DeepFreezeInstallationState
        $runtime=Get-OfficeDeepFreezeRuntimeState -Installed ([bool]$installation.Installed)
        $freeze=$runtime.State
        if ($freeze -eq 'NotInstalled') {$status='SkippedNoDeepFreeze'}
        elseif ($freeze -eq 'Frozen') {$status='SkippedFrozen'}
        elseif ($freeze -ne 'Thawed') {throw "Event Log capacity changes blocked: Deep Freeze state is unknown. $($runtime.Detail)"}
        else {
            $minimums=[ordered]@{System=96MB;Application=96MB;Security=576MB;HardwareEvents=60MB}
            # Read the entire plan before changing anything. Preserve larger limits.
            foreach ($name in $minimums.Keys) {
                $effective=$null; $file=$null; $apiAvailable=$false; $apiFailure=$null
                try {
                    $config=New-Object System.Diagnostics.Eventing.Reader.EventLogConfiguration -ArgumentList $name -ErrorAction Stop
                    try {
                        $effective=[long]$config.MaximumSizeInBytes
                        $file=[Environment]::ExpandEnvironmentVariables([string]$config.LogFilePath)
                        $apiAvailable=$true
                    }
                    finally {$config.Dispose()}
                }
                catch {
                    $apiFailure=$_.Exception.Message
                    Write-RunnerLog -Message ("Event Log API unavailable for {0}; using direct registry capacity repair: {1}" -f $name,$apiFailure) -Level 'WARNING'
                    # Preserve a larger configured channel limit without contacting EventLog.
                    $channelPath="HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WINEVT\Channels\$name"
                    if (Test-Path -LiteralPath $channelPath -ErrorAction Stop) {
                        $channel=Get-ItemProperty -LiteralPath $channelPath -ErrorAction Stop
                        $limitProperty=$channel.PSObject.Properties['MaxSize']
                        if ($null -ne $limitProperty) {
                            $effective=[long]$limitProperty.Value
                            if ($effective -lt 0) {throw "Invalid channel MaxSize for $name."}
                        }
                    }
                }
                $path="HKLM:\SYSTEM\CurrentControlSet\Services\EventLog\$name"
                $key=Get-Item -LiteralPath $path -ErrorAction Stop
                try {
                    $old=$key.GetValue('MaxSize',$null)
                    if (-not $file) {$file=[Environment]::ExpandEnvironmentVariables([string]$key.GetValue('File',''))}
                    $kind=if ($null -ne $old) {[string]$key.GetValueKind('MaxSize')} else {'Missing'}
                }
                finally {$key.Close()}
                if ($null -ne $old -and ($kind -ne 'DWord' -or [long]$old -lt 0)) {
                    throw "Unexpected MaxSize registry type/value for $name; review manually."
                }
                if ([string]::IsNullOrWhiteSpace($file)) {throw "Missing Event Log file path for $name; review manually."}
                $target=[long][math]::Max([double]$minimums[$name],[double]$effective)
                if ($null -ne $old) {$target=[long][math]::Max([double]$target,[double]$old)}
                if ($target -gt [int]::MaxValue) {throw "MaxSize for $name exceeds the supported repair range; review manually."}
                [void]$rows.Add([pscustomobject]@{
                    Log=$name;RegistryPath=$path;LogFile=$file;RegistryBeforeBytes=$old
                    EffectiveBeforeBytes=$effective;TargetBytes=$target;RegistryAfterBytes=$old
                    EffectiveAfterBytes=$effective;Changed=$false
                    ApiAvailable=$apiAvailable;ApiFailure=$apiFailure;EffectiveVerificationDeferred=(-not $apiAvailable)
                })
            }
            $needsChange=@($rows | Where-Object {$_.RegistryBeforeBytes -ne $_.TargetBytes -or ($_.ApiAvailable -and $_.EffectiveBeforeBytes -ne $_.TargetBytes)}).Count -gt 0
            if ($needsChange) {
                # Recheck immediately before the first write; no thaw or reboot here.
                $runtime=Get-OfficeDeepFreezeRuntimeState -Installed $true
                if ($runtime.State -ne 'Thawed') {throw 'Deep Freeze is no longer verified thawed; Event Log changes blocked.'}
                $backupFolder=Join-Path $LogDirectory 'EventLogResize'
                New-Item -Path $backupFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
                $backup=Join-Path $backupFolder ("EventLog-BeforeResize-$RunnerRunId.reg")
                & "$env:SystemRoot\System32\reg.exe" export 'HKLM\SYSTEM\CurrentControlSet\Services\EventLog' $backup /y | Out-Null
                $backupExit=$LASTEXITCODE
                if ($backupExit -ne 0 -or -not (Test-Path -LiteralPath $backup -PathType Leaf)) {throw 'Event Log registry backup failed; no settings changed.'}
                foreach ($row in $rows) {
                    if ($row.ApiAvailable -and $row.EffectiveBeforeBytes -ne $row.TargetBytes) {
                        $changed=$true; $row.Changed=$true
                        $config=New-Object System.Diagnostics.Eventing.Reader.EventLogConfiguration -ArgumentList $row.Log
                        try {$config.MaximumSizeInBytes=$row.TargetBytes;$config.SaveChanges()}
                        finally {$config.Dispose()}
                    }
                    if ($row.RegistryBeforeBytes -ne $row.TargetBytes) {
                        $changed=$true; $row.Changed=$true
                        New-ItemProperty -LiteralPath $row.RegistryPath -Name MaxSize -PropertyType DWord -Value ([int]$row.TargetBytes) -Force -ErrorAction Stop | Out-Null
                    }
                    $row.RegistryAfterBytes=[long](Get-ItemProperty -LiteralPath $row.RegistryPath -Name MaxSize -ErrorAction Stop).MaxSize
                    if ($row.RegistryAfterBytes -ne $row.TargetBytes) {throw "Event Log registry size verification failed for $($row.Log)."}
                    if ($row.ApiAvailable) {
                        $config=New-Object System.Diagnostics.Eventing.Reader.EventLogConfiguration -ArgumentList $row.Log
                        try {$row.EffectiveAfterBytes=[long]$config.MaximumSizeInBytes}
                        finally {$config.Dispose()}
                        if ($row.EffectiveAfterBytes -ne $row.TargetBytes) {
                            $row.EffectiveVerificationDeferred=$true
                            Write-RunnerLog -Message ("{0}: registry verified at {1} bytes; channel reports {2}. Verify after a thawed restart and check policy if the mismatch persists." -f $row.Log,$row.RegistryAfterBytes,$row.EffectiveAfterBytes) -Level 'WARNING'
                        }
                    }
                }
                $status='ConfiguredPendingThawedRestart'
            }
            elseif (@($rows | Where-Object {-not $_.ApiAvailable}).Count -gt 0) {
                $status='RegistryCompliantPendingThawedRestart'
            }
        }
    }
    catch {$success=$false;$status='Failed';$failure=$_.Exception.Message}
    # Capture actual backing-volume information; C: free space alone is insufficient
    # when the retained log folder is a separate mount point. Diagnostic only.
    foreach ($folder in @($rows | ForEach-Object {Split-Path -Parent $_.LogFile} | Sort-Object -Unique)) {
        try {
            $text=@(& "$env:SystemRoot\System32\fsutil.exe" volume diskfree $folder 2>&1)
            $code=$LASTEXITCODE
            [void]$volumes.Add([pscustomobject]@{Folder=$folder;QueryExitCode=$code;DiskFreeOutput=($text -join "`n")})
        }
        catch {[void]$volumes.Add([pscustomobject]@{Folder=$folder;QueryExitCode=$null;DiskFreeOutput=$_.Exception.Message})}
    }
    $restartRequired=$changed -or ($status -eq 'RegistryCompliantPendingThawedRestart')
    $serviceState='Unknown'
    try {$serviceState=[string](Get-Service -Name EventLog -ErrorAction Stop).Status} catch {}
    $event=[pscustomobject][ordered]@{
        EventType='maintenance.eventlog_capacity';ComputerName=[string]$env:COMPUTERNAME
        ScriptName=$RunnerScriptName;ScriptVersion=$RunnerVersion;RunId=$RunnerRunId
        TimestampUtc=[datetime]::UtcNow.ToString('o');Status=$status;Success=$success
        DeepFreezeState=$freeze;ChangesMade=$changed;RebootRequired=$restartRequired
        ResizeVerified=$false;ResizeVerification='Compare retained volume capacity after the next thawed restart; configuration alone does not prove growth.'
        EventLogServiceState=$serviceState;RegistryBackup=$backup
        Logs=@($rows.ToArray());Volumes=@($volumes.ToArray());FailureMessage=$failure
    }
    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 7 -Compress)
        Write-RunnerJsonAtomically -Path (Join-Path $LogDirectory '04_EventLog_Capacity.latest.json') -Json ($event | ConvertTo-Json -Depth 7)
    }
    catch {$success=$false;$failure="Event Log capacity telemetry failed: $($_.Exception.Message)";$status='Failed'}
    Write-RunnerLog -Message ("EVENTLOG_CAPACITY|Status=$status|DeepFreeze=$freeze|Changed=$changed|Service=$serviceState|Failure=$failure") -Level $(if (-not $success) {'ERROR'} elseif ($freeze -eq 'Frozen') {'WARNING'} else {'INFO'})
    foreach ($row in $rows) {Write-RunnerLog -Message ("EVENTLOG_LIMIT|Log=$($row.Log)|RegistryBefore=$($row.RegistryBeforeBytes)|EffectiveBefore=$($row.EffectiveBeforeBytes)|Target=$($row.TargetBytes)|RegistryAfter=$($row.RegistryAfterBytes)|EffectiveAfter=$($row.EffectiveAfterBytes)")}
    return [pscustomobject]@{
        SectionId='EventLogCapacity';DisplayName='Deep Freeze retained Event Log capacity configuration'
        ExitCode=$(if (-not $success) {1} elseif ($restartRequired) {3010} else {0})
        Success=$success;Status=$status;RebootRequired=$restartRequired;ChangesMade=$changed
        DurationSeconds=[math]::Round(((Get-Date)-$started).TotalSeconds,2);FailureMessage=$failure
    }
}

function Invoke-AdobeReaderPolicySection {
    [CmdletBinding()]
    param()

    $started = Get-Date
    $displayName = 'Adobe Reader lab-mode policy'
    $featureLockdownPaths = @(
        'HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockDown',
        'HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown',
        'HKLM:\SOFTWARE\WOW6432Node\Policies\Adobe\Acrobat Reader\DC\FeatureLockDown',
        'HKLM:\SOFTWARE\WOW6432Node\Policies\Adobe\Adobe Acrobat\DC\FeatureLockDown'
    )
    $policyDefinitions = @(
        [pscustomobject]@{ SubKey = '';          Name = 'bAcroSuppressUpsell';          Value = 1 },
        [pscustomobject]@{ SubKey = '';          Name = 'bSuppressSignOut';             Value = 1 },
        [pscustomobject]@{ SubKey = '';          Name = 'bToggleFTE';                   Value = 1 },
        [pscustomobject]@{ SubKey = 'cServices'; Name = 'bToggleNotificationToasts';     Value = 1 },
        [pscustomobject]@{ SubKey = 'cServices'; Name = 'bUpdater';                     Value = 0 },
        [pscustomobject]@{ SubKey = 'cServices'; Name = 'bToggleAdobeDocumentServices'; Value = 1 },
        [pscustomobject]@{ SubKey = 'cServices'; Name = 'bToggleDocumentCloud';          Value = 1 },
        [pscustomobject]@{ SubKey = 'cServices'; Name = 'bToggleWebConnectors';          Value = 1 }
    )
    $changesMade = 0
    $verifiedPolicies = New-Object System.Collections.Generic.List[string]
    $failureMessages = New-Object System.Collections.Generic.List[string]

    Write-RunnerLog -Message "Starting section: $displayName"

    foreach ($featureLockdownPath in $featureLockdownPaths) {
        foreach ($definition in $policyDefinitions) {
            $policyPath = if ([string]::IsNullOrWhiteSpace([string]$definition.SubKey)) {
                $featureLockdownPath
            }
            else {
                Join-Path $featureLockdownPath ([string]$definition.SubKey)
            }
            $policyName = [string]$definition.Name
            $desiredValue = [int]$definition.Value

            try {
                if (-not (Test-Path -LiteralPath $policyPath -PathType Container)) {
                    New-Item -Path $policyPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
                    $changesMade++
                }

                $existingItem = Get-ItemProperty -LiteralPath $policyPath -ErrorAction Stop
                $existingProperty = $existingItem.PSObject.Properties[$policyName]
                $existingValue = if ($null -ne $existingProperty) { [int]$existingProperty.Value } else { $null }

                if ($existingValue -ne $desiredValue) {
                    New-ItemProperty `
                        -LiteralPath $policyPath `
                        -Name $policyName `
                        -PropertyType DWord `
                        -Value $desiredValue `
                        -Force `
                        -ErrorAction Stop | Out-Null
                    $changesMade++
                }

                $verifiedItem = Get-ItemProperty -LiteralPath $policyPath -ErrorAction Stop
                $verifiedProperty = $verifiedItem.PSObject.Properties[$policyName]
                if ($null -eq $verifiedProperty -or [int]$verifiedProperty.Value -ne $desiredValue) {
                    throw "Registry verification failed for $policyPath\$policyName."
                }

                $verifiedPolicies.Add("$policyPath\$policyName=$desiredValue") | Out-Null
                Write-RunnerLog -Message "Verified Adobe lab policy: $policyPath\$policyName=$desiredValue" -Level 'SUCCESS'
            }
            catch {
                $failureMessages.Add("$policyPath\${policyName}: $($_.Exception.Message)") | Out-Null
                Write-RunnerLog -Message "Adobe lab policy failed for $policyPath\$policyName`: $($_.Exception.Message)" -Level 'ERROR'
            }
        }
    }

    $expectedPolicyCount = $featureLockdownPaths.Count * $policyDefinitions.Count
    $success = ($failureMessages.Count -eq 0 -and $verifiedPolicies.Count -eq $expectedPolicyCount)
    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 2)
    $status = if (-not $success) {
        'Failed'
    }
    elseif ($changesMade -eq 0) {
        'AlreadyCompliant'
    }
    else {
        'Configured'
    }

    $event = [pscustomobject][ordered]@{
        EventType       = 'maintenance.adobe_reader_policy'
        ComputerName    = [string]$env:COMPUTERNAME
        ScriptName      = $RunnerScriptName
        ScriptVersion   = $RunnerVersion
        RunId           = $RunnerRunId
        TimestampUtc    = (Get-Date).ToUniversalTime().ToString('o')
        Status          = $status
        PolicyMode      = 'LocalOnlyNoAdobeAccount'
        PolicyRoots     = @($featureLockdownPaths | ForEach-Object { [string]$_ })
        ExpectedPolicies = $expectedPolicyCount
        VerifiedPolicies = @($verifiedPolicies | ForEach-Object { [string]$_ })
        ChangesMade     = $changesMade
        FailureCount    = $failureMessages.Count
        Failures        = @($failureMessages | ForEach-Object { [string]$_ })
        DurationSeconds = $duration
    }

    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 6 -Compress)
        Write-RunnerJsonAtomically `
            -Path (Join-Path $LogDirectory '04_Adobe_Reader_Policy.latest.json') `
            -Json ($event | ConvertTo-Json -Depth 6)
    }
    catch {
        $success = $false
        $status = 'Failed'
        $failureMessages.Add("Telemetry: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "Unable to publish Adobe Reader policy telemetry: $($_.Exception.Message)" -Level 'ERROR'
    }

    Write-RunnerLog `
        -Message "Completed section: $displayName. Status=$status; Changes=$changesMade; ExitCode=$(if ($success) { 0 } else { 1 }); DurationSeconds=$duration" `
        -Level $(if ($success) { 'SUCCESS' } else { 'ERROR' })

    return [pscustomobject][ordered]@{
        SectionId       = 'AdobeReaderPolicy'
        DisplayName     = $displayName
        ExitCode        = if ($success) { 0 } else { 1 }
        Success         = $success
        RebootRequired  = $false
        DurationSeconds = $duration
        Status          = $status
        ChangesMade     = $changesMade
        VerifiedPolicies = $verifiedPolicies.Count
        FailureCount    = $failureMessages.Count
    }
}

function Invoke-PostMaintenanceCopilotCleanupSection {
    [CmdletBinding()]
    param()

    $started = Get-Date
    $displayName = 'Post-maintenance Microsoft Copilot cleanup'
    $modulePath = $null
    $cleanupResult = $null
    $failureMessages = New-Object System.Collections.Generic.List[string]
    $success = $false

    Write-RunnerLog -Message "Starting section: $displayName"

    try {
        if (Test-Path -LiteralPath $CopilotModuleLocalPath -PathType Leaf) {
            $modulePath = $CopilotModuleLocalPath
        }
        elseif (Test-Path -LiteralPath $CopilotModuleSharePath -PathType Leaf) {
            $modulePath = $CopilotModuleSharePath
            Write-RunnerLog -Message "Local Copilot module was unavailable; using central copy: $modulePath" -Level 'WARNING'
        }
        else {
            throw "Maintenance.Copilot.psm1 was not found at '$CopilotModuleLocalPath' or '$CopilotModuleSharePath'."
        }

        Import-Module -Name $modulePath -Force -DisableNameChecking -ErrorAction Stop
        $command = Get-Command -Name 'Invoke-ComprehensiveCopilotRemoval' -ErrorAction Stop
        if ($null -eq $command) {
            throw "Invoke-ComprehensiveCopilotRemoval was not exported by $modulePath."
        }

        $cleanupResult = Invoke-ComprehensiveCopilotRemoval -Logger {
            param($Message, $Level)
            $runnerLevel = switch -Regex ([string]$Level) {
                '^(?i:error|failed)$'       { 'ERROR'; break }
                '^(?i:warn|warning)$'      { 'WARNING'; break }
                '^(?i:ok|success)$'        { 'SUCCESS'; break }
                default                    { 'INFO' }
            }
            Write-RunnerLog -Message ([string]$Message) -Level $runnerLevel
        }

        $reportedFailures = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'Failures'
        $failureCount = if ($null -eq $reportedFailures) { 0 } else { [int]$reportedFailures }
        $success = ($failureCount -eq 0)
        if (-not $success) {
            $failureMessages.Add("The Copilot cleanup module reported $failureCount failure(s).") | Out-Null
        }
    }
    catch {
        $failureMessages.Add([string]$_.Exception.Message) | Out-Null
        Write-RunnerLog -Message "Post-maintenance Copilot cleanup failed (non-fatal; continuing): $($_.Exception.Message)" -Level 'WARNING'
    }

    $duration = [math]::Round(((Get-Date) - $started).TotalSeconds, 2)
    $installedFound = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'InstalledPackagesFound'
    $installedRemoved = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'InstalledPackagesRemoved'
    $provisionedFound = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'ProvisionedPackagesFound'
    $provisionedRemoved = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'ProvisionedPackagesRemoved'
    $processesStopped = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'ProcessesStopped'
    $tasksDisabled = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'TasksDisabled'
    $desktopFound = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'DesktopApplicationsFound'
    $desktopAttempted = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'DesktopUninstallsAttempted'
    $desktopRemoved = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'DesktopApplicationsRemoved'
    $desktopRemaining = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'RemainingDesktopApplications'
    $desktopExitCodes = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'DesktopUninstallExitCodes'
    $desktopDirectoriesRemoved = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'DesktopDirectoriesRemoved'
    $moduleStatus = Get-RunnerPropertyValueSafe -InputObject $cleanupResult -Name 'Status'

    $event = [pscustomobject][ordered]@{
        EventType                    = 'maintenance.copilot_cleanup'
        ComputerName                 = [string]$env:COMPUTERNAME
        ScriptName                   = $RunnerScriptName
        ScriptVersion                = $RunnerVersion
        RunId                        = $RunnerRunId
        TimestampUtc                 = (Get-Date).ToUniversalTime().ToString('o')
        Status                       = if ($success) { 'Success' } else { 'Warning' }
        CleanupSucceeded             = $success
        NonFatal                     = $true
        ModuleStatus                 = $moduleStatus
        ModulePath                   = $modulePath
        InstalledPackagesFound       = $installedFound
        InstalledPackagesRemoved     = $installedRemoved
        ProvisionedPackagesFound     = $provisionedFound
        ProvisionedPackagesRemoved   = $provisionedRemoved
        ProcessesStopped             = $processesStopped
        TasksDisabled                = $tasksDisabled
        DesktopApplicationsFound     = $desktopFound
        DesktopUninstallsAttempted   = $desktopAttempted
        DesktopApplicationsRemoved   = $desktopRemoved
        RemainingDesktopApplications = $desktopRemaining
        DesktopUninstallExitCodes    = @($desktopExitCodes)
        DesktopDirectoriesRemoved    = $desktopDirectoriesRemoved
        FailureCount                 = $failureMessages.Count
        Failures                     = @($failureMessages | ForEach-Object { [string]$_ })
        DurationSeconds              = $duration
    }

    try {
        Write-RunnerTelemetryLine -Path $RunnerTelemetryPath -JsonLine ($event | ConvertTo-Json -Depth 6 -Compress)
        Write-RunnerJsonAtomically `
            -Path (Join-Path $LogDirectory '04_Copilot_Cleanup.latest.json') `
            -Json ($event | ConvertTo-Json -Depth 6)
    }
    catch {
        $success = $false
        $failureMessages.Add("Telemetry: $($_.Exception.Message)") | Out-Null
        Write-RunnerLog -Message "Unable to publish Copilot cleanup telemetry (non-fatal): $($_.Exception.Message)" -Level 'WARNING'
    }

    Write-RunnerLog `
        -Message "Completed section: $displayName. DesktopRemoved=$desktopRemoved; InstalledRemoved=$installedRemoved; ProvisionedRemoved=$provisionedRemoved; CleanupSucceeded=$success; ExitCode=0; NonFatal=True; DurationSeconds=$duration" `
        -Level $(if ($success) { 'SUCCESS' } else { 'WARNING' })

    return [pscustomobject][ordered]@{
        SectionId                    = 'PostMaintenanceCopilotCleanup'
        DisplayName                  = $displayName
        ExitCode                     = 0
        CleanupExitCode              = if ($success) { 0 } else { 1 }
        NonFatal                     = $true
        Status                       = if ($success) { 'Success' } else { 'Warning' }
        Success                      = $success
        RebootRequired               = $false
        DurationSeconds              = $duration
        ModuleStatus                 = $moduleStatus
        InstalledPackagesFound       = $installedFound
        InstalledPackagesRemoved     = $installedRemoved
        ProvisionedPackagesFound     = $provisionedFound
        ProvisionedPackagesRemoved   = $provisionedRemoved
        DesktopApplicationsFound     = $desktopFound
        DesktopUninstallsAttempted   = $desktopAttempted
        DesktopApplicationsRemoved   = $desktopRemoved
        RemainingDesktopApplications = $desktopRemaining
        DesktopUninstallExitCodes    = @($desktopExitCodes)
        DesktopDirectoriesRemoved    = $desktopDirectoriesRemoved
        FailureCount                 = $failureMessages.Count
    }
}

function Get-ComptonHeartbeatTime {
    $log = 'C:\Logs\Maintenance-Telemetry.ndjson'
    $now = [datetime]::UtcNow
    $latest = $now.AddMinutes(-10)
    foreach ($line in (Get-Content -LiteralPath $log -Tail 2000 -ErrorAction Stop | Where-Object { $_ -like '*endpoint.heartbeat*' })) {
        try {
            $record = ConvertFrom-Json -InputObject $line -ErrorAction Stop
            if ($record.EventType -ne 'endpoint.heartbeat' -or $record.ComputerName -ne $env:COMPUTERNAME -or $record.Status -ne 'Success') { continue }
            $stamp = ([datetimeoffset]$record.EndTime).UtcDateTime
            if ($stamp -le $now -and $stamp -gt $latest) { $latest = $stamp }
        } catch { continue }
    }
    if ($latest -gt $now.AddMinutes(-10)) { return $latest }
}

function Get-ComptonHeartbeatBlock {
    param([datetime]$Since, [string]$Executable)
    $filter = @{LogName='Microsoft-Windows-Windows Defender/Operational'; Id=1121; StartTime=$Since}
    Get-WinEvent -FilterHashtable $filter -ErrorAction SilentlyContinue |
        Where-Object { $_.Message -like "*$Executable*" -and $_.Message -match '01443614-CD74-433A-B99E-2ECDC07BFC25' } |
        Select-Object -First 1
}

function Install-ComptonHeartbeatService {
    $name = 'ComptonEndpointHeartbeat'
    $root = Join-Path $env:ProgramFiles 'Compton Endpoint Heartbeat'
    $exe = Join-Path $root 'Heartbeat.exe'
    $writer = Join-Path $root 'Send-EndpointHeartbeat.ps1'
    $marker = Join-Path $root 'Deployment-1.0.0.sha256'
    $service = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction Stop
    if ($service -and $service.PathName.Trim('"') -ine $exe) {
        throw "Unexpected service binary path: $($service.PathName)"
    }
    $since = Get-Date
    $unmarked = $false
    $install = -not $service
    $expectedWriter = '5342e31e1997daab1f7c388ef3c932d139dbcb0c64da599b478a868def4ea7c5'
    if ($service) {
        if ($service.StartName -ne 'LocalSystem') { throw 'Unexpected heartbeat service account. Review installation.' }
        if ((Get-FileHash -LiteralPath $writer -ErrorAction Stop).Hash -ne $expectedWriter) { throw 'Heartbeat writer hash mismatch. Review installation.' }
        if (-not (Test-Path -LiteralPath $marker -ErrorAction Stop)) {
            if ($service.State -ne 'Running') { throw 'Unverified heartbeat installation is stopped. Review Defender event 1121 and binary provenance before redeployment.' }
            $unmarked = $true
            Write-RunnerLog -Level WARNING -Message 'HEARTBEAT_UNVERIFIED: Missing deployment marker. Preserving running service without trusting the binary or changing configuration.'
            $block = Get-ComptonHeartbeatBlock -Since $since.AddHours(-24) -Executable $exe
            if ($block) { Write-RunnerLog -Level WARNING -Message "Heartbeat Defender ASR 1121 prevalence rule blocked launch at $($block.TimeCreated)." }
        } elseif ((Get-Content -LiteralPath $marker -Raw -ErrorAction Stop).Trim() -ne (Get-FileHash -LiteralPath $exe -ErrorAction Stop).Hash) {
            throw 'Heartbeat executable hash mismatch. Review installation before restarting.'
        }
    }
    try {
    if ($install) {
        $stage = Join-Path $env:ProgramFiles ('ComptonHeartbeatStage-' + [guid]::NewGuid())
        New-Item $stage -ItemType Directory -ErrorAction Stop | Out-Null
        try {
            $archive = Join-Path $stage 'heartbeat.zip'
            [IO.File]::WriteAllBytes($archive,[Convert]::FromBase64String('UEsDBBQAAAAIAJJmfl2xxGnFtgMAAMAIAAAMABwASGVhcnRiZWF0LmNzVVQJAAMU4g1rFOINa3V4CwABBOgDAAAE6AMAAIVVTXPbNhC961dseAIdm5aaNpOpxp3WtpIoTWyP5Y4PdQ8wuZYwoQAOAFLSOP7v3QX0RUl1cZEALt6+ffuB01O4MNPKGw0DXVRGaQ+fUVr/iNJDL+tm3U7tlB7DaOE8TvutXXap5Fgb51Xudr4Mr3cORmgbleONNTm6Xeu7iUVZ0EG/0yEKaLUswaEssYC8lM5tkfoVllDn0mHnuQO0Kqsa6REYxehyAd+krmV5iw79oEEKynlTwRlonO19E0+ydJj2W0iREcyM/Y62f9jJrdSFmYKNPxE8nolPtSqyK5zxr0izT+g/Sze5MAWKlDxFvPqxVPkmMpHC8yq2KzlFQkyWyVnlZm2b9OFlG8R5SUmAxqiC4lM6YN3WWjCnLQ/p+p41HnNP+poGrVUFxsvXeuTJWjhvKR1//wPSjl0arkSpebGYWRBQLGXjFbVa6hD1E1+NqfZMsqE7l/n3sTW1Lsje2xr3bCKN5d3/52yqEHJgNgq8VkBfSDjxodvtbsUeExkuM0OxGyC3QYGlXBC7mF5K5tyL3jG8623HM1ElgngT3N5L5a81injxCHrsM13bbtB5ebsI2daFWPNarVz6fAJiMM+x8opak4I1Nm3ZtNE2iKGiv5pxdm+Vx4GmUxGuZ9+o7eQYj9cm4ePdokJibjVle4/IhswznB7RpNBe6RopbNTgJwgYeqs0Y1AOai0bqUr5WGIGR6c7WO3dQXE/dI/h55+29X1pZX8ra1G4vbLkmgWXW1V5Ar+RfpJRBz0qysofVXVpptQa2UVtLdFe7niKXCpLdWXs4hgSRj7Z67escr1ki1gjLRXJk1lW+3KqhZod0rFouR7oRlmjp+Q0iwNv47Clyu/JvSI9Zu7GzNCOJliWDw0N4YeK9473Gc4xSYnnyZUhr09cf/RXD3lqytyrhvaDOeY1V86NoeGwgPNFxTP05CNbPyQJvF2J9BaSh4QBvihPANshcnjZXw4DjYjIIykMyx2rC+p1j1cmst/r6DjqBWuWU8Nwyy8FW3Y5g/xnp/A1r6ZhsnCfz7gg40UasNsDiNeqI4Oj0JIfjR3MlRe/tLpx30+I5glEq5e7Kfz4Ed1ng1JWDovsznhZjjA3unDw2xm876Z7QPvQvCKpP1VZ7tJ+hUBKD46vrT58wU8sKc41uHpKiaup/Xp4iGTzdM54JlhA+oYFjdH3XXpkQxxZcoDQaw3MRGM4LC4/bPDmDEiuDaGhbmSpiuuKCpOZvE5J8VyfKT+BnMG4Rtv4B8bCS+dfUEsDBBQAAAAIAItmfl33j+hgoQIAAIgFAAAVABwASW5zdGFsbC1IZWFydGJlYXQucHMxVVQJAAMF4g1rBeINa3V4CwABBOgDAAAE6AMAAH1U0W7aMBR9z1fcUbQEVQmgdpOGtAcGtOtUKGrQNKn0wUsuzFpiZ7YDRV3/fdcO0NCy5slx7j33+JzjnCj8U3KFGsLvqDSXAj5EXe/kefu2FH3dT3MuuDaKGam8E9jVdqNO1PHuBnmaofnCRcrFMmjdewVTLA9aXnOklFT9xFDxVOECFYoE4TP4sZGF7zUFy93rQOaFkWIk0kJyYb4iU+YnMkMlSkpDJd9oP5wy8wuaKFa9qZJLmnHBMyK5a4ddP9QB8AEP+x2ivy+JqIDKFgSHa6l+Oz69eZwoXhg9HzMCRMGIeHSxq4kKnXd9jy8gCAWhBTPUpoIPr7lBxbJq1h611YJHML+UXENjzLUmpWpfG/DkTXAdXhnMtwTderYpEIbkRELCbyC8kIr0+ws3pQknZZZ5zUQnr9VZWysU+GOeKKnlwkST0Wy+Z//xfL46J+vOOmfdT3NC2EqgDVse0yq4W5Y8ve/1iOIlrYJWNJOxUc7tU991tzxDBB89oOc9OFptITO5lNA2TC3RWFbWi0ZblqZXDWtAex+LXrzRdOQoRrXiCZLDCWodpVkGQY3RNK6cuX3hYqKJg51uTWle9+PZ6MfVbHAzHEEoEDo1/W1cKDgK8IEbSGSKcNBg3bBITV1RIUku0YRbYhBObGqr7Ia1hENMoMJkm4EUhosSn+lsgSwHm/w9VAVSTRvIYlMF4CBC/z97jCINX10ZimbXb0E4pERywRyxbaJcetyssVzhkVnbBBz2Ws9qrfY872oHcpv2sfk9KtGQ6yJjG7f11lWFkH4hTG0sFVcc+A3/1M4/pQUdKaYgmbJwl6JfGpkTw6R+GyyNJ8BMoxW6ZtmWyXGASn737bDB7V++hPGeYEE8s4ziDreYvy1ldWPfjAkR+AdQSwMEFAAAAAgAi2Z+XYBXYA5PBAAAUQgAABoAHABTZW5kLUVuZHBvaW50SGVhcnRiZWF0LnBzMVVUCQADBeINawXiDWt1eAsAAQToAwAABOgDAAB9VW1v4kYQ/u5fMUosGUu1G9L2PhBZSsrLHdcE0pgUqQRVjj3AXuxd3+4akkvz3zu75sVcqrOEsHfeZ5559lTi14pJVBD8hVIxweG3sO3MukWWo/6d8YzxZcufO2Uik6I1Uxum09XcHYnPTGuUvhOjDmItWapvRIYHN+fhmeP2pRTyKtV0cCtxgRJ5ipEXa1F6zimMBHDUGyGf4AlfVAf6eaI0S+FqiVzDQshNIjMFeoWAz4xEfAkacyxQyxdYsBxDhy2gFXCh4ZAUvEKsE0mJ5YglBDGmgpOf1kdK9i7hmSgguGGcFVUBZ/SaPNvX9nnbhzdnWJSCjKmeKkfwup2HOJWs1OrhJmFcI0+oinBADUGTe1iqou1BMBAypQY0agZTqOMqnWiqeiT0kNN7nmPmXYD7tUL5QnnqSr0XllKkqFTk8irPHTdbpNFl68RFvu5Mh6Pe8O4hflHT8fTDrw+9QTfEZzz56XuxxuKX873Yh39huqIRBOPHL5hqatIElQ5uE72C4JpR45Lcfrj/gD2dvJQI15gs4I1sY+p7qnfGwYBJpaFt22/So6Y7QM+u2nv+xMWGvyt0kDBTotU1Q6ytrCXjCxGNcLOL0WPJkgsDCBXe1v2wYx2S3rFVOCCnI5pHZFK52B5eyWVVEJAo6hI1/DyMB3fjv/sjb6dwrzBeYZ73nzGtKGl3keQKd9KuRKpkJKa0BWITuVpWeAi7G9CP8z1MMtynHln3e08H/B5ptnwDY72SYgMezRBSUeUZGEVl5KFHSN35mK0Fy+Z7B58I4oTcU6ClUyjXCDzRbG2XSJMj2tMklULVm7VJmA6P0tk7mpKIYN0ns1b7jB7fbwzMPDUhNEyMbpcimOzP6LfDw2SVbAy0j9HQFUVJREMCwli7oT6Q4hvyH6ofyn8DpLkZ6yPtCSswG1ea5m2RdujwHyzPW7TqkCYm+9eds/3B/4N2q7VgnPbUOGw2y28G6DFVCoU2xpvz5ri0C9Eso9I0JTXvdO51OhKbcCIMdxLFesLzHRfXBNdoJmRGe5rNL+tee5fGiBpTlF5kPF1A3yia/Yw85FkpiJbCFRIsHgmzVG+crrBItlwcee3wjA5N9wjmsl4UwxXd8c3t/aR/N7q66dtQNdFZBS8mz0F/6/3TzjmxXdsGMIrNADbEXcWHWTRbVgTHTod24yO9tfxDnX4dZtvXuEpNu8iQ4phx2fKsSldwJXIcPxoAJ4ZNo8vXa7oeYkRO3asbsU9rf9Ijxh9IxG8YWyTVgKoHd5CRr6b4Ys+90exRiHxuaeTPBgSaeDADnUoizKBxH0x219I141jzp706rsXy6N4I9oohz74owenm+Ex/1qxVI4DYlspfo9QTYYUQ9LAkhx8gMEOUBm7bFAjfNFQ42XcCNtLcgrwD70ZMbGTRY/oA20bUDaDIjQL98LubOMOc6IN2qKiI9B8R6IMtGGZAuRkOsSwjwxPnP1BLAQIeAxQAAAAIAJJmfl2xxGnFtgMAAMAIAAAMABgAAAAAAAEAAACkgQAAAABIZWFydGJlYXQuY3NVVAUAAxTiDWt1eAsAAQToAwAABOgDAABQSwECHgMUAAAACACLZn5d94/oYKECAACIBQAAFQAYAAAAAAABAAAApIH8AwAASW5zdGFsbC1IZWFydGJlYXQucHMxVVQFAAMF4g1rdXgLAAEE6AMAAAToAwAAUEsBAh4DFAAAAAgAi2Z+XYBXYA5PBAAAUQgAABoAGAAAAAAAAQAAAKSB7AYAAFNlbmQtRW5kcG9pbnRIZWFydGJlYXQucHMxVVQFAAMF4g1rdXgLAAEE6AMAAAToAwAAUEsFBgAAAAADAAMADQEAAI8LAAAAAA=='))
            $files = Join-Path $stage 'files'
            Expand-Archive -LiteralPath $archive -DestinationPath $files -ErrorAction Stop
            & (Join-Path $files 'Install-Heartbeat.ps1') | Out-Null
        } finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
    } elseif (-not $unmarked) {
        if ($service.StartMode -ne 'Auto') { Set-Service $name -StartupType Automatic -ErrorAction Stop }
        if ($service.State -ne 'Running') { Start-Service $name -ErrorAction Stop }
    }
    } catch {
        $failure = $_
        $block = Get-ComptonHeartbeatBlock -Since $since -Executable $exe
        if ($block) { throw "HEARTBEAT_ASR_BLOCK: Defender 1121 rule 01443614-CD74-433A-B99E-2ECDC07BFC25 at $($block.TimeCreated) blocked $exe. $($failure.Exception.Message)" }
        throw $failure
    }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $verified = Get-CimInstance Win32_Service -Filter "Name='$name'" -ErrorAction Stop
        if ($verified.State -eq 'Running') { break }
        Start-Sleep -Seconds 2
    } while ($timer.Elapsed.TotalSeconds -lt 30)
    if ($verified.State -ne 'Running' -or $verified.StartMode -ne 'Auto') { throw 'Heartbeat service verification failed.' }
    if ($install) {
        if ((Get-FileHash -LiteralPath $writer -ErrorAction Stop).Hash -ne $expectedWriter) { throw 'Installed writer failed verification.' }
        Set-Content -LiteralPath $marker -Value (Get-FileHash -LiteralPath $exe -ErrorAction Stop).Hash -ErrorAction Stop
    }
    $timer.Restart()
    $detail = 'No successful local heartbeat in the last 10 minutes among the last 2000 lines.'
    do {
        try { $stamp = Get-ComptonHeartbeatTime } catch { $stamp = $null; $detail = $_.Exception.Message }
        if ($stamp -and (($service -and $service.State -eq 'Running') -or $stamp -ge $since.ToUniversalTime())) { break }
        $stamp = $null
        Start-Sleep -Seconds 5
    } while ($timer.Elapsed.TotalSeconds -lt 60)
    if ((Get-Service -Name $name -ErrorAction Stop).Status -ne 'Running') { throw 'Heartbeat stopped during verification.' }
    if (-not $stamp) {
        Write-RunnerLog -Level WARNING -Message "HEARTBEAT_TELEMETRY_UNCONFIRMED: $detail"
        return 'Warning'
    }
    Write-RunnerLog -Level INFO -Message "Local heartbeat observed at $($stamp.ToString('o')). Elastic delivery unverified."
    if ($unmarked) { return 'Warning' }
    $legacy = Get-ScheduledTask -TaskPath '\' -TaskName 'Compton. Endpoint Heartbeat' -ErrorAction SilentlyContinue
    if ($legacy -and $legacy.State -ne 'Disabled' -and $legacy.Actions.Count -eq 1 -and
        $legacy.Actions[0].Arguments -like '*C:\Scripts\Send-EndpointHeartbeat.ps1*') {
        $legacy | Disable-ScheduledTask -ErrorAction Stop | Out-Null
    }
    return 'Success'
}

function Install-ComptonSmartTools {
    $paths = @(
        (Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'smartmontools\bin\smartctl.exe')
        (Join-Path ([Environment]::GetFolderPath('ProgramFilesX86')) 'smartmontools\bin\smartctl.exe')
    )
    $existing = $paths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if ($existing) {
        Write-RunnerLog -Level INFO -Message "SMARTTOOLS_PRESENT: $existing"
        return
    }
    $name = 'smartmontools-7.5.win32-setup.exe'
    $expected = '896337FCC253220614CF8CDBD5CF2321C5AA326A37A04160A672A281E6104C70'
    $source = "\\SERVER\DeploymentShare\Installers\smartmontools\$name"
    $folder = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) ('ComptonSmartSetup-' + [guid]::NewGuid().ToString('N'))
    $file = Join-Path $folder $name
    $null = New-Item -Path $folder -ItemType Directory -ErrorAction Stop
    try {
        if (Test-Path -LiteralPath $source -PathType Leaf -ErrorAction SilentlyContinue) {
            Copy-Item -LiteralPath $source -Destination $file -ErrorAction Stop
        } else {
            $url = "https://github.com/smartmontools/smartmontools/releases/download/RELEASE_7_5/$name"
            Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file -TimeoutSec 90 -ErrorAction Stop
        }
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expected) {
            throw 'smartmontools installer SHA256 mismatch. Installation refused.'
        }
        $proc = Start-Process -FilePath $file -ArgumentList '/S' -WorkingDirectory $folder -PassThru -ErrorAction Stop
        if (-not $proc.WaitForExit(180000)) { throw 'Installer still running after 180 seconds. Check endpoint.' }
        if ($proc.ExitCode -ne 0) { throw "Installer exit code $($proc.ExitCode)" }
        $installed = $paths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (-not $installed) { throw 'smartctl.exe missing after setup' }
        Write-RunnerLog -Level INFO -Message "SMARTTOOLS_INSTALLED: $installed"
    } finally {
        Remove-Item -LiteralPath $file -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $folder -Force -ErrorAction SilentlyContinue
    }
}

function Add-SkippedSectionResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][System.Collections.Generic.List[object]]$Results,
        [Parameter(Mandatory)][string]$SectionId,
        [Parameter(Mandatory)][string]$DisplayName
    )

    Write-RunnerLog -Message "Section disabled in runner configuration: $DisplayName" -Level 'WARNING'
    [void]$Results.Add([pscustomobject][ordered]@{
        SectionId       = $SectionId
        DisplayName     = $DisplayName
        ExitCode        = $null
        Success         = $true
        RebootRequired  = $false
        DurationSeconds = 0
        SkippedDisabled = $true
    })
}

$results = New-Object System.Collections.Generic.List[object]
$stagingRoot = Join-Path $env:ProgramData ("Compton\SundayMaintenance\{0}" -f $RunnerRunId)
$finalExitCode = 1
$finalStatus = 'NotStarted'

try {
    if (-not (Test-RunnerAdministrator)) {
        throw 'This script must run as Administrator or SYSTEM.'
    }
    if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
        throw 'Run this script with 64-bit Windows PowerShell.'
    }

    New-Item -Path $stagingRoot -ItemType Directory -Force | Out-Null
    Write-RunnerLog -Message "Starting $RunnerScriptName version $RunnerVersion. RunId=$RunnerRunId"

    foreach ($payloadEntry in $EmbeddedSections.GetEnumerator()) {
        $destination = Join-Path $stagingRoot ([string]$payloadEntry.Value.FileName)
        Write-EmbeddedSectionSource -Payload $payloadEntry.Value -Destination $destination
    }

    $sectionPlan = @(
        [pscustomobject]@{ Id='ElasticWinRMFirewall'; Name='Elastic VM WinRM firewall rule'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='TechConsoleWinRM'; Name='Tech Console WinRM'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='ForceAutoLogonRemoval'; Name='Remove forced automatic logon'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='EventLogCapacity'; Name='Deep Freeze retained Event Log capacity configuration'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='RemoteAccessDisable'; Name='Disable lab RemoteAccess and IPv4 routing'; Enabled=$RunRemoteAccessDisable; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='SystemRestore'; Name='System Restore and verified restore point'; Enabled=$RunSystemRestore; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='PrinterAndPaperCut'; Name='SHARP driver, PaperCut, and printer'; Enabled=$RunPrinterAndPaperCut; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='Office2024Maintenance'; Name='Office LTSC detection, Office 2024 migration, and activation'; Enabled=$RunOffice2024Maintenance; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='ChromeIncognito'; Name='ExampleStudent Chrome Incognito startup'; Enabled=$RunChromeIncognito; Settings=[ordered]@{ Patterns=@($ChromeIncognitoComputerPatterns) } }
        [pscustomobject]@{ Id='ElasticAgent'; Name='Elastic Agent installation'; Enabled=$RunElasticAgent; Settings=[ordered]@{ RequiredDomain=$ElasticAgentRequiredDomain; ForceReinstall=[bool]$ForceElasticAgentReinstall } }
        [pscustomobject]@{ Id='Smartmontools'; Name='Install smartmontools for SSD inventory'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='EndpointHeartbeat'; Name='Endpoint heartbeat service'; Enabled=$true; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='BrowserHomepage'; Name='Browser homepage policies'; Enabled=$RunBrowserHomepage; Settings=[ordered]@{ HomepageUrl=$HomepageUrl } }
        [pscustomobject]@{ Id='AdobeReaderPolicy'; Name='Adobe Reader local-only lab policy'; Enabled=$RunAdobeReaderPolicy; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='Honorlock'; Name='Honorlock Chrome extension'; Enabled=$RunHonorlock; Settings=[ordered]@{ Patterns=@($HonorlockComputerPatterns) } }
        [pscustomobject]@{ Id='StellariumLocation'; Name='Stellarium Location Services'; Enabled=$RunStellariumLocation; Settings=[ordered]@{ Patterns=@($StellariumComputerPatterns) } }
        [pscustomobject]@{ Id='LibraryKioskStartup'; Name='ExampleStudent library Edge kiosk startup'; Enabled=$RunLibraryKioskStartup; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='StartupAppAllowlist'; Name='Windows startup-app allowlist and HP notification suppression'; Enabled=$RunStartupAppAllowlist; Settings=[ordered]@{ AllowedItems=@($AllowedStartupApplications) } }
        [pscustomobject]@{ Id='PostMaintenanceCopilotCleanup'; Name='Post-maintenance Microsoft Copilot cleanup'; Enabled=$RunPostMaintenanceCopilotCleanup; Settings=[ordered]@{} }
        [pscustomobject]@{ Id='StudentPasswordExpiration'; Name='Local CC-Student password expiration'; Enabled=$RunStudentPasswordExpiration; Settings=[ordered]@{} }
    )

    $sectionNumber = 0
    foreach ($section in $sectionPlan) {
        $sectionNumber++
        Write-RunnerSection `
            -Title ([string]$section.Name) `
            -SectionId ([string]$section.Id) `
            -SectionNumber $sectionNumber `
            -SectionCount $sectionPlan.Count `
            -Enabled ([bool]$section.Enabled)

        if (-not [bool]$section.Enabled) {
            Add-SkippedSectionResult -Results $results -SectionId $section.Id -DisplayName $section.Name
            continue
        }

        try {
        if ($section.Id -eq 'ElasticWinRMFirewall') {
            if ((Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).ProductType -ne 1) {
                Add-SkippedSectionResult -Results $results -SectionId $section.Id -DisplayName $section.Name
            } else {
                Set-ElasticWinRMRule
                [void]$results.Add([pscustomobject]@{
                    SectionId=$section.Id; DisplayName=$section.Name; ExitCode=0
                    Success=$true; Status='Success'; RebootRequired=$false
                })
            }
            continue
        }
        if ($section.Id -eq 'Smartmontools') {
            try {
                if ((Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).ProductType -ne 1) {
                    Add-SkippedSectionResult -Results $results -SectionId $section.Id -DisplayName $section.Name
                    continue
                }
                Install-ComptonSmartTools
                [void]$results.Add([pscustomobject]@{
                    SectionId=$section.Id; DisplayName=$section.Name; ExitCode=0
                    Success=$true; Status='Success'; RebootRequired=$false
                })
            } catch {
                Write-RunnerLog -Level WARNING -Message "SMARTTOOLS_WARNING: $($_.Exception.Message)"
                [void]$results.Add([pscustomobject]@{
                    SectionId=$section.Id; DisplayName=$section.Name; ExitCode=0
                    Success=$false; NonFatal=$true; Status='Warning'; RebootRequired=$false
                })
            }
            continue
        }
        if ($section.Id -eq 'EndpointHeartbeat') {
            if ((Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).ProductType -ne 1) {
                Add-SkippedSectionResult -Results $results -SectionId $section.Id -DisplayName $section.Name
            } else {
                $heartbeatStatus = Install-ComptonHeartbeatService
                $heartbeatOK = $heartbeatStatus -eq 'Success'
                [void]$results.Add([pscustomobject]@{
                    SectionId=$section.Id; DisplayName=$section.Name; ExitCode=0
                    Success=$heartbeatOK; NonFatal=(-not $heartbeatOK); Status=$heartbeatStatus; RebootRequired=$false
                })
            }
            continue
        }
        if ($section.Id -eq 'TechConsoleWinRM') {
            [void]$results.Add((Invoke-TechConsoleWinRMSection))
            continue
        }
        if ($section.Id -eq 'StudentPasswordExpiration') {
            [void]$results.Add((Invoke-StudentPasswordExpirationSection))
            continue
        }
        if ($section.Id -eq 'ForceAutoLogonRemoval') {
            [void]$results.Add((Invoke-ForceAutoLogonRemovalSection))
            continue
        }

        if ($section.Id -eq 'EventLogCapacity') {
            [void]$results.Add((Invoke-EventLogCapacitySection))
            continue
        }

        if ($section.Id -eq 'RemoteAccessDisable') {
            [void]$results.Add((Invoke-RemoteAccessDisableSection))
            continue
        }

        if ($section.Id -eq 'Office2024Maintenance') {
            [void]$results.Add((Invoke-Office2024MaintenanceSection))
            continue
        }

        if ($section.Id -eq 'ChromeIncognito') {
            [void]$results.Add((Invoke-ChromeIncognitoStartupSection -Patterns @($section.Settings.Patterns)))
            continue
        }

        if ($section.Id -eq 'LibraryKioskStartup') {
            [void]$results.Add((Invoke-LibraryKioskStartupSection))
            continue
        }

        if ($section.Id -eq 'StartupAppAllowlist') {
            [void]$results.Add((Invoke-StartupAppAllowlistSection -AllowList @($section.Settings.AllowedItems)))
            continue
        }

        if ($section.Id -eq 'AdobeReaderPolicy') {
            [void]$results.Add((Invoke-AdobeReaderPolicySection))
            continue
        }

        if ($section.Id -eq 'PostMaintenanceCopilotCleanup') {
            try {
                [void]$results.Add((Invoke-PostMaintenanceCopilotCleanupSection))
            }
            catch {
                # Also isolate unexpected errors outside the cleanup function's inner try.
                Write-RunnerLog -Message "Copilot section error (non-fatal; continuing): $($_.Exception.Message)" -Level 'WARNING'
                [void]$results.Add([pscustomobject][ordered]@{
                    SectionId='PostMaintenanceCopilotCleanup'; DisplayName=$section.Name
                    ExitCode=0; CleanupExitCode=1; Success=$false; NonFatal=$true
                    Status='Warning'; RebootRequired=$false; DurationSeconds=0
                    FailureCount=1; FailureMessage=$_.Exception.Message
                })
            }
            continue
        }

        $sectionPath = Join-Path $stagingRoot ([string]$EmbeddedSections[$section.Id].FileName)
        $sectionResult = Invoke-MaintenanceSection `
            -SectionId $section.Id `
            -DisplayName $section.Name `
            -StagedScriptPath $sectionPath `
            -Settings $section.Settings
        [void]$results.Add($sectionResult)
        }
        catch {
            $sectionError = $_
            $details = "Section=$($section.Id); Message=$($sectionError.Exception.Message); Line=$($sectionError.InvocationInfo.ScriptLineNumber); Position=$($sectionError.InvocationInfo.PositionMessage); Stack=$($sectionError.ScriptStackTrace)"
            Write-RunnerLog -Message "Section failed; continuing to next section. $details" -Level 'ERROR'
            [void]$results.Add([pscustomobject][ordered]@{
                SectionId=[string]$section.Id; DisplayName=[string]$section.Name
                ExitCode=1; Success=$false; Status='Failed'; RebootRequired=$false
                DurationSeconds=0; FailureMessage=$details
            })
        }
    }

    [object[]]$resultArray = $results.ToArray()
    [object[]]$sectionWarnings = @($resultArray | Where-Object {
        $_.SectionId -in @('PostMaintenanceCopilotCleanup','EndpointHeartbeat','Smartmontools') -and -not $_.Success -and
        [bool](Get-RunnerPropertyValueSafe -InputObject $_ -Name 'NonFatal')
    })
    [object[]]$failedSections = @($resultArray | Where-Object {
        -not $_.Success -and -not ($_.SectionId -in @('PostMaintenanceCopilotCleanup','EndpointHeartbeat','Smartmontools') -and
            [bool](Get-RunnerPropertyValueSafe -InputObject $_ -Name 'NonFatal'))
    })
    $rebootRequired = @($resultArray | Where-Object { $_.RebootRequired }).Count -gt 0

    if ($failedSections.Count -gt 0) {
        $finalExitCode = 1
        $finalStatus = 'Failed'
    }
    elseif ($rebootRequired) {
        $finalExitCode = 3010
        $finalStatus = 'SuccessRebootRequired'
    }
    elseif ($sectionWarnings.Count -gt 0) {
        $finalExitCode = 0
        $finalStatus = 'SuccessWithWarnings'
    }
    else {
        $finalExitCode = 0
        $finalStatus = 'Success'
    }
}
catch {
    $finalStatus = 'RunnerFailed'
    $finalExitCode = 1
    Write-RunnerLog -Message "Combined runner failed: $($_.Exception.Message)" -Level 'ERROR'
}
finally {
    if ($finalStatus -eq 'NotStarted') {
        $finalStatus = 'InterruptedBeforeCompletion'
        $finalExitCode = 1
        Write-RunnerLog -Message 'Runner ended before all sections completed. This can occur when execution is interrupted. Completed section records do not establish success for uncompleted sections.' -Level 'ERROR'
    }
    $runnerEndTime = Get-Date
    $summary = [pscustomobject][ordered]@{
        EventType       = 'maintenance.combined_execution'
        ComputerName    = [string]$env:COMPUTERNAME
        ScriptName      = $RunnerScriptName
        ScriptVersion   = $RunnerVersion
        RunId           = $RunnerRunId
        Status          = $finalStatus
        ExitCode        = $finalExitCode
        StartTime       = $RunnerStartTime.ToUniversalTime().ToString('o')
        EndTime         = $runnerEndTime.ToUniversalTime().ToString('o')
        DurationSeconds = [math]::Round(($runnerEndTime - $RunnerStartTime).TotalSeconds, 2)
        Sections        = $results.ToArray()
        Timestamp       = $runnerEndTime.ToUniversalTime().ToString('o')
    }

    try {
        if (-not (Test-Path -LiteralPath $LogDirectory -PathType Container)) {
            New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
        }
        $summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $RunnerLatestPath -Encoding UTF8 -Force
    }
    catch {
        Write-Warning "Unable to write the combined runner summary: $($_.Exception.Message)"
        if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) { $finalExitCode = 4 }
    }

    if (Test-Path -LiteralPath $stagingRoot -PathType Container) {
        Remove-Item -LiteralPath $stagingRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    try {
        Write-RunnerLog `
            -Message "Completed $RunnerScriptName. Status=$finalStatus; ExitCode=$finalExitCode; Sections=$($results.Count)" `
            -Level $(if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) { 'SUCCESS' } else { 'ERROR' })
    }
    catch {}
}

exit $finalExitCode
