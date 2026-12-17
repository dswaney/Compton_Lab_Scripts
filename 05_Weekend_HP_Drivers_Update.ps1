# TechConsoleForcePatch: 1.0.0
# ScriptName: 05_Weekend_HP_Drivers_Update.ps1
# ScriptVersion: 3.4.14
# LastUpdated: 2026-12-11
# Purpose: Weekend vendor driver update script with clean HP + Dell support,
#          HP-only HPCMSL maintenance after vendor detection,
#          YAML logging, colored output,
#          share/Internet fallback deployment for HPIA, .NET Desktop Runtime, and DCU,
#          section headers, progress display, structured per-driver results,
#          idempotent disabling of HP BIOS network/Internet firmware updates,
#          Dell wired Wake-on-LAN BIOS and Ethernet-adapter verification,
#          and staged per-run text logs that are published to C:\Logs only after completion,
#          with automatic archival of prior script 05 logs.
# ChangeLog: v3.4.13 verifies BIOS administrator password state and reports it in Elastic.
# ChangeLog: v3.4.12 also checks structured HPIA reports for recommended Realtek HD Audio extensions.
# ChangeLog: v3.4.11 records BIOS reference and Dell BIOS scan evidence.
# ChangeLog: v3.4.10 identifies extracted HP reference XML by content.
# ChangeLog: v3.4.9 uses the HP platform list and exact-release CAB for releases rejected by CMSL.
# ChangeLog: v3.4.8 handles older CMSL release validation during HP reference collection.
# ChangeLog: v3.4.7 records model-specific HP and Windows Update driver evidence.
# ChangeLog: v3.4.6 removes MSI-installed Dell Command Update from HP systems.
# ChangeLog: v3.4.5 applies HP Wake-on-LAN/S5 and Dell shared BIOS settings.
#            v3.3.1 supports both combined and separate HP BIOS scheduled-power-on
#            time fields, including HP ProOne models that expose writable integer
#            settings named BIOS Power-On Hour and BIOS Power-On Minute.
#            v3.3.2 safely removes the orphaned HP SFU service/driver package from
#            Dell systems before Dell Command Update runs.
#            v3.4.0 expands Dell-only cleanup to remove orphaned HP management and
#            support applications, services, tasks, and inactive component drivers
#            while preserving printer/scanner and active peripheral support.
#            v3.4.1 hardens optional-property access, fixes Windows PowerShell 5.1
#            collection conversion in Dell Wake-on-LAN, and correctly handles the
#            Dell Command Update report as a directory containing an XML report.
#            v3.4.2 prevents collision with PowerShell's automatic $Matches variable
#            and preserves array semantics when a Dell report contains one update.
#            v3.4.3 fixes HP BCU AV scheduled-power-on configuration formatting by
#            indenting option/integer values and validating the generated REPSET file.

[CmdletBinding()]
param([string]$WorkingRoot = 'C:\Temp\DriverUpdates',
    [string]$YamlLogFolder = 'C:\Logs',
    [switch]$IncludeSoftware,
    [switch]$IncludeBIOS,
    [switch]$All,
    [switch]$SkipAvAutoPowerOn,
    [string]$HpBiosConfigShare = '\\SERVER\DeploymentShare\HP_Bios_Config',
    [string]$DellCommandConfigureShare = '\\SERVER\DeploymentShare\Dell\Command Configure',
    [string]$HpiaSourceFolder = '\\SERVER\DeploymentShare\HPImageAssistant',
    [string]$HpiaInstallerSharePath = '\\SERVER\DeploymentShare\HPImageAssistant.exe',
    [string]$HpiaInternetLandingPage = 'https://ftp.ext.hp.com/pub/caps-softpaq/cmit/HPIA.html',
    [string]$LocalHpiaFolder = 'C:\ProgramData\Example\HPImageAssistant',
    [string]$DellCommandUpdateSharePath = '\\SERVER\DeploymentShare\Dell-Command-Update-Windows-Universal-Application.exe',
    [string]$DotNetDesktopRuntimeSharePath = '\\SERVER\DeploymentShare\windowsdesktop-runtime-8.0.25-win-x64.exe',
    [string]$DotNetDesktopRuntimeInternetUrl = 'https://aka.ms/dotnet/8.0/windowsdesktop-runtime-win-x64.exe',
    [string]$DellCommandUpdateWingetId = 'Dell.CommandUpdate.Universal'
,
    [switch]$Force,
    [string]$DellBiosSettingsScript = '\\SERVER\DeploymentShare\Set-Dell-BIOS-Settings.ps1'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -----------------------------
# Script metadata
# -----------------------------
$script:ScriptName        = '05_Weekend_HP_Drivers_Update.ps1'
$script:ScriptVersion     = '3.4.14'
$script:StartTime         = Get-Date
$script:RunFailures       = New-Object System.Collections.Generic.List[string]
$script:InstalledList     = New-Object System.Collections.Generic.List[string]
$script:SkippedList       = New-Object System.Collections.Generic.List[string]
$script:YamlActionLines   = New-Object System.Collections.Generic.List[string]
$script:DriverResults     = New-Object System.Collections.Generic.List[object]
$script:FailedInstallDetails = New-Object System.Collections.Generic.List[object]
$script:DriverComparison = $null
$script:BiosAdminPassword = [ordered]@{
    Before='Unknown'; State='Unknown'; IsSet=$null; Result='NotChecked'; CheckedUtc=$null
}
$script:DetectedVendor    = $null
$script:YamlPath          = $null
$script:ComputerName      = $env:COMPUTERNAME
$script:InstallAllUpdates  = [bool]$All
$script:InstallBiosFirmware = ([bool]$IncludeBIOS -or [bool]$All)
$script:RunId              = [guid]::NewGuid().Guid
$script:WarningCount       = 0
$script:ErrorCount         = 0
$script:HardwareInventory  = $null
$script:DeviceHealth       = @()
$script:StorageInventory   = @()
$script:VendorUtilities    = $null
$script:BaselineChanges    = @()
$script:PreviousBaseline   = $null
$script:BaselineFolder     = 'C:\ProgramData\Example\Telemetry'
$script:BaselinePath       = Join-Path $script:BaselineFolder '05_Hardware_Baseline.json'
$script:TelemetryNdjson    = Join-Path $YamlLogFolder 'Maintenance-Telemetry.ndjson'
$script:LatestTelemetry    = Join-Path $YamlLogFolder '05_Weekend_HP_Drivers_Update.latest.json'
$script:OldLogsFolder       = Join-Path $YamlLogFolder 'Old Logs'
$script:RunTimestamp        = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$script:TextLogPath         = Join-Path $YamlLogFolder ("{0}-05_Weekend_HP_Drivers_Update-{1}.log" -f $script:ComputerName, $script:RunTimestamp)
$script:TextLogStagingRoot  = 'C:\Temp\Example-Script05-Logs'
$script:WorkingTextLogPath  = Join-Path $script:TextLogStagingRoot ([System.IO.Path]::GetFileName($script:TextLogPath))
$script:DriverInventoryBefore = @()
$script:DriverInventoryAfter  = @()
$script:DriverChanges         = @()
$script:HPIAListExitCode      = $null
$script:HPIAInstallExitCode   = $null
$script:DellConfigureExitCode = $null
$script:DellScanExitCode      = $null
$script:DellApplyExitCode     = $null
$script:AvAutoPowerOn = [pscustomobject]@{ Status = 'NotRun'; Time = '00:00'; Days = 'Sunday,Monday,Tuesday,Wednesday,Thursday,Friday'; Vendor = $null; Message = $null }
$script:HpNetworkBiosUpdate = [pscustomobject]@{
    Status      = 'NotRun'
    SettingName = $null
    Before      = $null
    After       = $null
    Message     = $null
}
$script:DellWakeOnLan = [pscustomobject]@{
    Status               = 'NotRun'
    BiosOption           = $null
    BiosBefore           = $null
    BiosAfter            = $null
    BiosCompliant        = $null
    EthernetAdapterCount = 0
    AdapterResults       = @()
    Message              = $null
}
$script:DellHpCleanup = [pscustomobject]@{
    Status            = 'NotRun'
    ApplicationsRemoved = @()
    AppxPackagesRemoved = @()
    ServicesRemoved     = @()
    TasksRemoved        = @()
    DriverPackagesRemoved = @()
    DriverPackagesSkipped = @()
    BackupRoot         = $null
    RebootRequired    = $false
    Message           = $null
}

# -----------------------------
# Logging helpers
# -----------------------------
# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot 'C:\Logs'

function Move-PreviousScriptLogs {
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $YamlLogFolder -PathType Container)) {
        New-Item -Path $YamlLogFolder -ItemType Directory -Force | Out-Null
    }

    if (-not (Test-Path -LiteralPath $script:OldLogsFolder -PathType Container)) {
        New-Item -Path $script:OldLogsFolder -ItemType Directory -Force | Out-Null
    }

    # Archive only files owned by script 05. Do not touch shared maintenance
    # telemetry such as Maintenance-Telemetry.ndjson.
    $patterns = @(
        '*-05_Weekend_HP_Drivers_Update-*.log',
        '05_Weekend_HP_Drivers_Update.log',
        '*-05_Weekend_Vendor_Drivers_Update-*.yml',
        '05_Weekend_HP_Drivers_Update.latest.json'
    )

    $files = foreach ($pattern in $patterns) {
        Get-ChildItem -LiteralPath $YamlLogFolder -File -Filter $pattern -ErrorAction SilentlyContinue
    }

    $files = @(
        $files |
        Where-Object {
            $_.FullName -ne $script:TextLogPath -and
            $_.DirectoryName -eq $YamlLogFolder
        } |
        Sort-Object FullName -Unique
    )

    foreach ($file in $files) {
        $destination = Join-Path $script:OldLogsFolder $file.Name

        if (Test-Path -LiteralPath $destination) {
            $base = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
            $ext  = [System.IO.Path]::GetExtension($file.Name)
            $destination = Join-Path $script:OldLogsFolder ("{0}_{1}{2}" -f $base, (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), $ext)
        }

        try {
            Move-Item -LiteralPath $file.FullName -Destination $destination -Force -ErrorAction Stop
            Write-Host ("Archived previous script 05 log: {0} -> {1}" -f $file.FullName, $destination) -ForegroundColor DarkGray
        }
        catch {
            # A legacy fixed-name log may still be held open by Elastic Agent.
            # Do not fail the maintenance run; the new run uses a unique file and
            # therefore no longer depends on that locked file.
            Write-Warning ("Could not archive previous script 05 log '{0}': {1}" -f $file.FullName, $_.Exception.Message)
        }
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

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "{0} [{1}] [{2}] {3}" -f $timestamp, $script:ComputerName, $normalizedLevel, $Message

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }

    try {
        if (-not (Test-Path -LiteralPath $script:TextLogStagingRoot -PathType Container)) {
            New-Item -Path $script:TextLogStagingRoot -ItemType Directory -Force | Out-Null
        }

        Add-Content -LiteralPath $script:WorkingTextLogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        Write-Warning ("Failed to write staging text log '{0}': {1}" -f $script:WorkingTextLogPath, $_.Exception.Message)
    }
}

function Publish-CompletedTextLog {
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $script:WorkingTextLogPath -PathType Leaf)) {
        Write-Warning ("Completed script 05 staging log was not found: {0}" -f $script:WorkingTextLogPath)
        return
    }

    if (-not (Test-Path -LiteralPath $YamlLogFolder -PathType Container)) {
        New-Item -Path $YamlLogFolder -ItemType Directory -Force | Out-Null
    }

    try {
        # The completed log enters C:\Logs only once it is immutable. Elastic can
        # then harvest it without competing with PowerShell for an append handle.
        Move-Item `
            -LiteralPath $script:WorkingTextLogPath `
            -Destination $script:TextLogPath `
            -Force `
            -ErrorAction Stop

        Write-Host ("Published completed script 05 text log for Elastic: {0}" -f $script:TextLogPath) -ForegroundColor Green
    }
    catch {
        Write-Warning ("Unable to publish completed script 05 text log to '{0}': {1}" -f $script:TextLogPath, $_.Exception.Message)
    }
}

function Write-Section {
    param([Parameter(Mandatory)][string]$Title)

    $border = ('=' * 72)
    Write-Host ''
    Write-Host $border -ForegroundColor Magenta
    Write-Host ("  {0}" -f $Title) -ForegroundColor Magenta
    Write-Host $border -ForegroundColor Magenta
    Add-YamlAction ("Section: {0}" -f $Title)
}

function Add-RunFailure {
    param([Parameter(Mandatory)][string]$Message)
    $script:RunFailures.Add($Message) | Out-Null
    Write-Log $Message 'WARN'
}

function Add-DriverResult {
    param(
        [Parameter(Mandatory)][string]$Vendor,
        [Parameter(Mandatory)][string]$Name,
        [string]$Id,
        [string]$Category,
        [ValidateSet('Detected','Installed','Downloaded','Skipped','Failed','Blocked')][string]$Status,
        [string]$Message = '',
        [string]$SourceReport = '',
        [string]$RawSummary = '',
        [string]$CurrentVersion = '',
        [string]$AvailableVersion = '',
        [string]$UpdateKind = 'Driver',
        [bool]$InstallAttempted = $false
    )

    $script:DriverResults.Add([pscustomobject][ordered]@{
        Vendor           = $Vendor
        Name             = $Name
        Id               = $Id
        Category         = $Category
        UpdateKind       = $UpdateKind
        CurrentVersion   = $CurrentVersion
        AvailableVersion = $AvailableVersion
        Status           = $Status
        InstallAttempted = $InstallAttempted
        Message          = $Message
        SourceReport     = $SourceReport
        RawSummary       = $RawSummary
    }) | Out-Null
}

function ConvertTo-YamlSafeString {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) { return 'null' }

    $text = [string]$Value
    $text = $text -replace "`r", ''
    $text = $text -replace "`n", ' '
    $text = $text -replace "'", "''"
    return "'$text'"
}

function Initialize-YamlLog {
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][string]$YamlPath
    )

    $script:YamlPath = $YamlPath
    $script:YamlActionLines.Clear()

    Add-YamlAction 'Script initialized.'
    Add-YamlAction ("Working root: {0}" -f $WorkingRoot)
    Add-YamlAction ("Computer: {0}" -f $ComputerName)
}

function Add-YamlAction {
    param([Parameter(Mandatory)][string]$Text)
    $script:YamlActionLines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $Text))) | Out-Null
}

function Save-YamlLog {
    param(
        [Parameter(Mandatory)][string]$Status
    )

    if ([string]::IsNullOrWhiteSpace($script:YamlPath)) {
        return
    }

    $endTime = Get-Date
    $duration = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 0)

    $lines = New-Object System.Collections.Generic.List[string]

    $lines.Add('script:') | Out-Null
    $lines.Add(("  name: {0}" -f (ConvertTo-YamlSafeString $script:ScriptName))) | Out-Null
    $lines.Add(("  version: {0}" -f (ConvertTo-YamlSafeString $script:ScriptVersion))) | Out-Null
    $lines.Add(("  computer: {0}" -f (ConvertTo-YamlSafeString $script:ComputerName))) | Out-Null
    $lines.Add(("  started: {0}" -f (ConvertTo-YamlSafeString ($script:StartTime.ToString('s'))))) | Out-Null
    $lines.Add(("  ended: {0}" -f (ConvertTo-YamlSafeString ($endTime.ToString('s'))))) | Out-Null
    $lines.Add(("  duration_seconds: {0}" -f $duration)) | Out-Null

    $lines.Add('run:') | Out-Null
    $lines.Add(("  status: {0}" -f (ConvertTo-YamlSafeString $Status))) | Out-Null
    $lines.Add(("  vendor: {0}" -f (ConvertTo-YamlSafeString $script:DetectedVendor))) | Out-Null

    $lines.Add('  actions:') | Out-Null
    if ($script:YamlActionLines.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($line in $script:YamlActionLines) {
            $lines.Add($line) | Out-Null
        }
    }

    $lines.Add('  installed:') | Out-Null
    if ($script:InstalledList.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:InstalledList) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('  skipped:') | Out-Null
    if ($script:SkippedList.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:SkippedList) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('  failures:') | Out-Null
    if ($script:RunFailures.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:RunFailures) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('drivers:') | Out-Null
    if ($script:DriverResults.Count -eq 0) {
        $lines.Add('  []') | Out-Null
    }
    else {
        foreach ($driver in $script:DriverResults) {
            $lines.Add('  -') | Out-Null
            $lines.Add(("    vendor: {0}" -f (ConvertTo-YamlSafeString $driver.Vendor))) | Out-Null
            $lines.Add(("    name: {0}" -f (ConvertTo-YamlSafeString $driver.Name))) | Out-Null
            $lines.Add(("    id: {0}" -f (ConvertTo-YamlSafeString $driver.Id))) | Out-Null
            $lines.Add(("    category: {0}" -f (ConvertTo-YamlSafeString $driver.Category))) | Out-Null
            $lines.Add(("    update_kind: {0}" -f (ConvertTo-YamlSafeString $driver.UpdateKind))) | Out-Null
            $lines.Add(("    current_version: {0}" -f (ConvertTo-YamlSafeString $driver.CurrentVersion))) | Out-Null
            $lines.Add(("    available_version: {0}" -f (ConvertTo-YamlSafeString $driver.AvailableVersion))) | Out-Null
            $lines.Add(("    status: {0}" -f (ConvertTo-YamlSafeString $driver.Status))) | Out-Null
            $lines.Add(("    install_attempted: {0}" -f $driver.InstallAttempted.ToString().ToLowerInvariant())) | Out-Null
            $lines.Add(("    message: {0}" -f (ConvertTo-YamlSafeString $driver.Message))) | Out-Null
            $lines.Add(("    source_report: {0}" -f (ConvertTo-YamlSafeString $driver.SourceReport))) | Out-Null
            $lines.Add(("    raw_summary: {0}" -f (ConvertTo-YamlSafeString $driver.RawSummary))) | Out-Null
        }
    }

    Set-Content -LiteralPath $script:YamlPath -Value $lines -Encoding UTF8
    Write-Host ("YAML log written successfully: {0}" -f $script:YamlPath) -ForegroundColor Green
}

# -----------------------------
# File/folder helpers
# -----------------------------
function Ensure-Folder {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Ensure-WorkingFolderPermissions {
    param([Parameter(Mandatory)][string]$Path)

    try {
        & icacls.exe $Path '/grant' '*S-1-1-0:(OI)(CI)F' '/T' '/C' | Out-Null
    }
    catch {
        Write-Log ("Unable to relax working folder permissions on {0}: {1}" -f $Path, $_.Exception.Message) 'WARN'
    }
}

function Remove-WorkingFolderRobust {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$RetryCount = 6,
        [int]$RetryDelaySeconds = 5
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Log ("Working folder already absent: {0}" -f $Path) 'OK'
        return
    }

    Write-Log ("Attempting to remove working folder: {0}" -f $Path) 'INFO'
    for ($i = 1; $i -le $RetryCount; $i++) {
        try {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            Write-Log 'Working folder removed successfully.' 'OK'
            return
        }
        catch {
            if ($i -eq $RetryCount) {
                Add-RunFailure ("Failed to remove working folder after retries: {0}" -f $_.Exception.Message)
                return
            }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }
}

# -----------------------------
# Vendor detection
# -----------------------------
function Expand-HpReferenceXml {
    param([string]$Cab, [string]$RequiredXPath)
    $ErrorActionPreference = 'Stop'
    $out = New-Item -ItemType Directory -Path ($Cab + '.extracted')
    $expandExe = Join-Path $env:SystemRoot 'System32\expand.exe'
    $trace = @(& $expandExe $Cab '-F:*' $out.FullName 2>&1)
    $code = $LASTEXITCODE
    $files = @(Get-ChildItem -LiteralPath $out.FullName -File -Recurse)
    if (!$files.Count) {
        # Some HP downloads expand as a single compressed stream with an explicit destination.
        $dest = Join-Path $out.FullName 'payload.xml'
        $trace += @(& $expandExe $Cab $dest 2>&1)
        $code = $LASTEXITCODE
        $files = @(Get-ChildItem -LiteralPath $out.FullName -File -Recurse)
    }
    $valid = @(foreach ($candidate in $files) {
        $doc = New-Object System.Xml.XmlDocument
        $doc.XmlResolver = $null
        try { $doc.Load($candidate.FullName) } catch { continue }
        if ($doc.SelectSingleNode($RequiredXPath)) { $candidate.FullName }
    })
    if ($valid.Count -ne 1) {
        $names = ($files | ForEach-Object { $_.Name }) -join ', '
        $detail = ($trace | Select-Object -Last 6) -join ' '
        throw "HP archive $([IO.Path]::GetFileName($Cab)): expected one XML containing $RequiredXPath; found $($valid.Count). Extracted files: [$names]. expand.exe exit $code. $detail"
    }
    return $valid[0]
}

function Get-DirectHpReference {
    param([string]$Platform, [string]$Release, [string]$Family, [string]$Cache)
    $ErrorActionPreference = 'Stop'
    if ($Platform -notmatch '^[0-9a-f]{4}$' -or $Release -notmatch '^(\d{4}|\d{2}H[12])$') { throw 'Invalid platform or release.' }
    $base = 'https://hpia.hpcloud.hp.com/ref'
    $platformCab = Join-Path $Cache 'platformList.cab'
    Invoke-WebRequest "$base/platformList.cab" -UseBasicParsing -OutFile $platformCab -TimeoutSec 60
    $listPath = Expand-HpReferenceXml $platformCab '/ImagePal/Platform'
    $list = New-Object System.Xml.XmlDocument
    $list.XmlResolver = $null
    $list.Load($listPath)
    $systems = @($list.SelectNodes('/ImagePal/Platform') | Where-Object { $_.SystemID -eq $Platform })
    if (!$systems.Count) { throw "HP platform list has no entry for $Platform." }
    $osName = if ($Family -eq 'win11') { '11' } else { '10' }
    $rows = @($systems | ForEach-Object { $_.SelectNodes('OS') } | Where-Object {
        [string]$_.OSDescription -match ("Windows\s+" + $osName + "\b")
    })
    $exact = @($rows | Where-Object { $_.OSReleaseIdDisplay -eq $Release })
    if (!$exact.Count) {
        $available = ($rows | ForEach-Object { $_.OSReleaseIdDisplay } | Sort-Object -Unique) -join ', '
        throw "HP platform list has no Windows $osName $Release entry for $Platform. Releases found: $available"
    }
    $pidText = $Platform.ToLowerInvariant()
    $bits = if ([Environment]::Is64BitOperatingSystem) { '64' } else { '32' }
    $stem = ("${pidText}_${bits}_${osName}.0." + $Release.ToLowerInvariant())
    $cab = Join-Path $Cache "$stem.cab"
    Invoke-WebRequest "$base/$pidText/$stem.cab" -UseBasicParsing -OutFile $cab -TimeoutSec 90
    $reference = Expand-HpReferenceXml $cab '/ImagePal/Devices/Device'
    return $reference
}

function Get-DriverComparisonEvidence {
    $e = [ordered]@{
        Computer = $env:COMPUTERNAME
        CheckedUtc = [datetime]::UtcNow.ToString('o')
        Platform = ''
        Release = ''
        HpStatus = 'Not applicable'
        HpRows = @()
        ReferenceBios = ''
        DellBiosCurrent = $false
        WuStatus = 'Unavailable'
        WuRows = @()
    }
    if ($script:DetectedVendor -eq 'HP') {
        $cache = Join-Path $WorkingRoot ('Reference-' + [guid]::NewGuid())
        try {
            $e.Platform = ([string](Get-HPDeviceProductID -ErrorAction Stop)).Trim()
            $os = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
            $e.Release = $os.DisplayVersion
            if ($e.Platform -notmatch '^[0-9A-F]{4}$' -or !$e.Release) { throw 'Missing platform or OS release' }
            $family = if ([int]$os.CurrentBuild -ge 22000) { 'win11' } else { 'win10' }
            New-Item -Path $cache -ItemType Directory -ErrorAction Stop | Out-Null
            $lookup = Get-Command Get-HPSoftpaqList -ErrorAction Stop
            $query = @{ Platform=$e.Platform; Os=$family; CacheDir=$cache; Overwrite='Yes'; ErrorAction='Stop' }
            $allowed = @($lookup.Parameters['OsVer'].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
                ForEach-Object { $_.ValidValues })
            if (!$allowed.Count -or $e.Release -in $allowed) {
                $query.OsVer = $e.Release
            } else {
                Write-Log "Using HP's direct reference for $($e.Platform) / $($e.Release)." 'INFO'
            }
            if ($query.ContainsKey('OsVer')) {
                & $lookup @query | Out-Null
                $refs = @(Get-ChildItem $cache -Recurse -File -Filter '*.xml' | Where-Object {
                    $_.BaseName -match [regex]::Escape($e.Platform) -and $_.BaseName -match [regex]::Escape($e.Release)
                })
            } else {
                $path = Get-DirectHpReference $e.Platform $e.Release $family $cache
                $refs = @(Get-Item -LiteralPath $path -ErrorAction Stop)
            }
            $catalogs = 0
            foreach ($ref in $refs) {
                $xml = New-Object System.Xml.XmlDocument
                $xml.XmlResolver = $null
                $xml.Load($ref.FullName)
                $devices = $xml.SelectNodes('/ImagePal/Devices/Device')
                if (!$devices.Count) { continue }
                $catalogs++
                $biosNode = $xml.SelectSingleNode('/ImagePal/SystemInfo/System/BiosVersion2 | /ImagePal/SystemInfo/System/@BiosVersion2 | /ImagePal/SystemInfo/System/BIOSVersion2')
                if ($biosNode) { $e.ReferenceBios = $biosNode.InnerText.Trim() }
                $e.HpRows = @(foreach ($d in $devices) {
                    $id = ([string]$d.DeviceID).Trim()
                    $version = ([string]$d.DriverVersion).Trim()
                    if ($id -and $version -match '^\d+(\.\d+){1,3}$') {
                        [pscustomobject]@{ Id=$id; Version=$version }
                    }
                })
            }
            if ($catalogs -ne 1 -or !$e.HpRows.Count) { throw "No unique exact-release HP reference with driver versions for $($e.Platform) / $($e.Release)" }
            $e.HpStatus = 'Success'
        } catch {
            $e.HpRows = @()
            $e.HpStatus = $_.Exception.Message
            Write-Log ("HP driver reference unavailable: " + $e.HpStatus) 'WARN'
        }
    }
    if ($script:DetectedVendor -eq 'Dell') {
        if ($script:DellScanExitCode -eq 500) { $e.DellBiosCurrent = $true }
        else {
            try {
                $cli = Join-Path $env:ProgramFiles 'Dell\CommandUpdate\dcu-cli.exe'
                $scan = Start-Process -FilePath $cli -ArgumentList '/scan -silent -updateType=bios' -Wait -PassThru -ErrorAction Stop
                $e.DellBiosCurrent = $scan.ExitCode -eq 500
            } catch { Write-Log ("Dell BIOS comparison unavailable: " + $_.Exception.Message) 'WARN' }
        }
    }
    try {
        $job = Start-Job -ErrorAction Stop -ScriptBlock {
            $ErrorActionPreference = 'Stop'
            $session = New-Object -ComObject Microsoft.Update.Session
            $search = $session.CreateUpdateSearcher()
            $search.Online = $true
            $result = $search.Search("IsInstalled=0 and Type='Driver'")
            if ([int]$result.ResultCode -ne 2) { throw "Search result $($result.ResultCode)" }
            foreach ($u in $result.Updates) {
                if (!$u.DriverHardwareID) { throw 'Offer without a device identifier' }
                [pscustomobject]@{ Id=[string]$u.DriverHardwareID; Title=[string]$u.Title }
            }
        }
        try {
            if (!(Wait-Job $job -Timeout 300)) { throw 'Driver scan timed out after five minutes' }
            $e.WuRows = @(Receive-Job $job -ErrorAction Stop | Select-Object Id,Title)
            if ($job.State -ne 'Completed') { throw 'Driver search did not complete' }
        } finally { Remove-Job $job -Force -ErrorAction SilentlyContinue }
        $e.WuStatus = 'Success'
    } catch {
        $e.WuRows = @()
        $e.WuStatus = $_.Exception.Message
        Write-Log ("Windows Update driver search unavailable: " + $e.WuStatus) 'WARN'
    }
    return [pscustomobject]$e
}

function Get-SystemManufacturer {
    try {
        return (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Manufacturer
    }
    catch {
        throw "Unable to determine system manufacturer. $($_.Exception.Message)"
    }
}

function Get-DriverVendor {
    $manufacturer = Get-SystemManufacturer
    Write-Log ("Detected manufacturer: {0}" -f $manufacturer) 'INFO'

    if ($manufacturer -match 'Dell') { return 'Dell' }
    if ($manufacturer -match 'HP|Hewlett-Packard') { return 'HP' }

    throw "Unsupported manufacturer for this script: $manufacturer"
}

# -----------------------------
# HP Support - HP Image Assistant extracted-folder deployment
# -----------------------------
function Get-HPSystemModelInfo {
    [CmdletBinding()]
    param()

    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $csp = Get-CimInstance Win32_ComputerSystemProduct -ErrorAction SilentlyContinue
    $bb = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue

    $platform = $null
    if ($bb -and $bb.Product) {
        $platform = $bb.Product.ToString().Trim().ToUpper()
        if ($platform.Length -gt 4) {
            $platform = $platform.Substring(0,4)
        }
    }

    $model = if ($cs.Model) { $cs.Model.ToString().Trim() } else { 'Unknown' }
    $sku = if ($csp -and $csp.Version) { $csp.Version.ToString().Trim() } else { 'Unknown' }

    $info = [pscustomobject]@{
        Manufacturer = $cs.Manufacturer
        Model        = $model
        SKU          = $sku
        Platform     = $platform
    }

    Write-Log ("Detected HP system model: {0}" -f $info.Model) 'INFO'
    Write-Log ("Detected HP platform/baseboard ID: {0}" -f $info.Platform) 'INFO'
    Add-YamlAction ("Detected HP system model: {0}" -f $info.Model)
    Add-YamlAction ("Detected HP platform/baseboard ID: {0}" -f $info.Platform)

    return $info
}

function Get-ExistingHPIAExecutable {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$PreferredFolder)

    $candidateFolders = New-Object System.Collections.Generic.List[string]

    if (-not [string]::IsNullOrWhiteSpace($PreferredFolder)) {
        $candidateFolders.Add($PreferredFolder) | Out-Null
    }

    foreach ($folder in @(
        'C:\Program Files\HP\HP Image Assistant',
        'C:\Program Files (x86)\HP\HP Image Assistant',
        'C:\SWSetup\HPImageAssistant',
        'C:\ProgramData\Example\HPImageAssistant'
    )) {
        if (-not $candidateFolders.Contains($folder)) {
            $candidateFolders.Add($folder) | Out-Null
        }
    }

    foreach ($folder in $candidateFolders) {
        if ([string]::IsNullOrWhiteSpace($folder) -or -not (Test-Path -LiteralPath $folder)) {
            continue
        }

        $exe = Get-ChildItem -Path $folder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object FullName |
            Select-Object -First 1

        if ($exe) {
            return $exe.FullName
        }
    }

    return $null
}

function Install-HPIAFromExtractedFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SourceFolder,
        [Parameter(Mandatory)][string]$DestinationFolder
    )

    Write-Section 'HP Image Assistant Local Deployment'
    Write-Log ("HPIA source folder: {0}" -f $SourceFolder) 'INFO'
    Write-Log ("HPIA local folder: {0}" -f $DestinationFolder) 'INFO'
    Add-YamlAction ("HPIA source folder: {0}" -f $SourceFolder)
    Add-YamlAction ("HPIA local folder: {0}" -f $DestinationFolder)

    $existingExe = Get-ExistingHPIAExecutable -PreferredFolder $DestinationFolder
    if ($existingExe) {
        try {
            $existingVersion = (Get-Item -LiteralPath $existingExe -ErrorAction Stop).VersionInfo.FileVersion
            Write-Log ("HP Image Assistant is already installed/found at: {0} (Version: {1})" -f $existingExe, $existingVersion) 'OK'
            Add-YamlAction ("Skipped HPIA local deployment because HPImageAssistant.exe already exists: {0} (Version: {1})" -f $existingExe, $existingVersion)
        }
        catch {
            Write-Log ("HP Image Assistant is already installed/found at: {0}" -f $existingExe) 'OK'
            Add-YamlAction ("Skipped HPIA local deployment because HPImageAssistant.exe already exists: {0}" -f $existingExe)
        }

        return $existingExe
    }

    Write-Log 'HP Image Assistant was not found locally. Deploying from extracted source folder.' 'INFO'
    Add-YamlAction 'HP Image Assistant was not found locally. Deploying from extracted source folder.'

    if (-not (Test-Path -LiteralPath $SourceFolder)) {
        throw "HPIA source folder not found: $SourceFolder"
    }

    $sourceFiles = @(Get-ChildItem -Path $SourceFolder -Recurse -File -ErrorAction SilentlyContinue)
    Write-Log ("Source HPIA file count: {0}" -f $sourceFiles.Count) 'INFO'
    Add-YamlAction ("Source HPIA file count: {0}" -f $sourceFiles.Count)

    $sourceExe = Get-ChildItem -Path $SourceFolder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
        Sort-Object FullName |
        Select-Object -First 1

    if (-not $sourceExe) {
        throw "HPImageAssistant.exe was not found anywhere under source folder: $SourceFolder"
    }

    Write-Log ("Found source HPImageAssistant.exe: {0}" -f $sourceExe.FullName) 'OK'
    Add-YamlAction ("Found source HPImageAssistant.exe: {0}" -f $sourceExe.FullName)

    try {
        if (Test-Path -LiteralPath $DestinationFolder) {
            Write-Log ("Removing existing local HPIA folder before clean deployment: {0}" -f $DestinationFolder) 'INFO'
            Remove-Item -LiteralPath $DestinationFolder -Recurse -Force -ErrorAction Stop
        }

        New-Item -Path $DestinationFolder -ItemType Directory -Force | Out-Null

        Write-Log 'Copying extracted HPIA files locally with robocopy...' 'INFO'

        $roboLog = Join-Path $DestinationFolder 'HPIA_robocopy.log'
        $roboArgs = @(
            ('"{0}"' -f $SourceFolder),
            ('"{0}"' -f $DestinationFolder),
            '/E',
            '/COPY:DAT',
            '/R:3',
            '/W:5',
            '/NFL',
            '/NDL',
            '/NP',
            ('/LOG:"{0}"' -f $roboLog)
        )

        $robo = Start-Process -FilePath "$env:SystemRoot\System32\robocopy.exe" -ArgumentList ($roboArgs -join ' ') -Wait -PassThru -NoNewWindow

        # Robocopy exit codes 0-7 are success/non-fatal. 8+ indicates failure.
        if ($robo.ExitCode -ge 8) {
            throw "Robocopy failed copying HPIA files. Exit code: $($robo.ExitCode). Log: $roboLog"
        }

        Write-Log ("HPIA files copied locally with robocopy exit code {0}." -f $robo.ExitCode) 'OK'
        Add-YamlAction ("HPIA files copied locally with robocopy exit code {0}." -f $robo.ExitCode)

        try {
            Get-ChildItem -Path $DestinationFolder -Recurse -File -ErrorAction SilentlyContinue |
                ForEach-Object { Unblock-File -Path $_.FullName -ErrorAction SilentlyContinue }
        }
        catch {}

        $copiedFiles = @(Get-ChildItem -Path $DestinationFolder -Recurse -File -ErrorAction SilentlyContinue)
        Write-Log ("Local HPIA folder file count after copy: {0}" -f $copiedFiles.Count) 'INFO'
        Add-YamlAction ("Local HPIA folder file count after copy: {0}" -f $copiedFiles.Count)

        $localExeItem = Get-ChildItem -Path $DestinationFolder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object FullName |
            Select-Object -First 1

        if (-not $localExeItem) {
            $sampleFiles = $copiedFiles | Select-Object -First 20 | ForEach-Object { $_.FullName }
            foreach ($sample in $sampleFiles) {
                Write-Log ("Local HPIA sample file: {0}" -f $sample) 'WARN'
            }

            throw "HPImageAssistant.exe was not found anywhere under local copy folder: $DestinationFolder"
        }

        $localExe = $localExeItem.FullName

        Write-Log ("Resolved local HPImageAssistant.exe location: {0}" -f $localExe) 'OK'
        Add-YamlAction ("Resolved local HPImageAssistant.exe location: {0}" -f $localExe)

        return $localExe
    }
    catch {
        throw "Failed to deploy HP Image Assistant locally: $($_.Exception.Message)"
    }
}


function Expand-HpiaSoftPaq {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$InstallerPath,
        [Parameter(Mandatory)][string]$DestinationFolder
    )

    Write-Section 'HP Image Assistant Installer Extraction'

    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) {
        throw "HPIA installer was not found: $InstallerPath"
    }

    if (Test-Path -LiteralPath $DestinationFolder) {
        Remove-Item -LiteralPath $DestinationFolder -Recurse -Force -ErrorAction Stop
    }
    Ensure-Folder -Path $DestinationFolder

    # Newer HP SoftPaq packages do not all respond identically to the older
    # "-s -e -f<path>" syntax. Try known HP extraction syntaxes in a controlled
    # order and verify success by locating HPImageAssistant.exe rather than by
    # trusting the process exit code alone.
    $attempts = @(
        [pscustomobject]@{
            Name      = 'ModernSlashExtract'
            Arguments = @('/e', ("-f{0}" -f $DestinationFolder), '/s')
        },
        [pscustomobject]@{
            Name      = 'ModernDashExtract'
            Arguments = @('-e', ("-f{0}" -f $DestinationFolder), '-s')
        },
        [pscustomobject]@{
            Name      = 'LegacyPdfExtract'
            Arguments = @('-pdf', ("-f{0}" -f $DestinationFolder), '-s')
        },
        [pscustomobject]@{
            Name      = 'LegacySeparatedExtract'
            Arguments = @('-s', '-e', ("-f`"{0}`"" -f $DestinationFolder))
        }
    )

    $extractionStarted = Get-Date
    $attemptResults = New-Object System.Collections.Generic.List[object]

    foreach ($attempt in $attempts) {
        Write-Log ("Trying HPIA extraction method {0}: {1} {2}" -f `
            $attempt.Name, `
            $InstallerPath, `
            ($attempt.Arguments -join ' ')) 'INFO'

        Add-YamlAction ("HPIA extraction attempt: Method={0}; Arguments={1}" -f `
            $attempt.Name, `
            ($attempt.Arguments -join ' '))

        $process = $null
        $exitCode = $null

        try {
            $process = Start-Process `
                -FilePath $InstallerPath `
                -ArgumentList ($attempt.Arguments -join ' ') `
                -Wait `
                -PassThru `
                -NoNewWindow `
                -ErrorAction Stop

            $exitCode = $process.ExitCode
        }
        catch {
            Write-Log ("HPIA extraction method {0} could not be launched: {1}" -f `
                $attempt.Name, $_.Exception.Message) 'WARN'
        }

        $attemptResults.Add([pscustomobject]@{
            Method   = $attempt.Name
            ExitCode = $exitCode
        }) | Out-Null

        Write-Log ("HPIA extraction method {0} exit code: {1}" -f `
            $attempt.Name, `
            $(if ($null -eq $exitCode) { 'N/A' } else { $exitCode })) 'INFO'

        Start-Sleep -Seconds 2

        # First check the requested destination.
        $hpiaExe = Get-ExistingHPIAExecutable -PreferredFolder $DestinationFolder
        if ($hpiaExe -and $hpiaExe.StartsWith($DestinationFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-Log ("HP Image Assistant extracted and verified using {0}: {1}" -f `
                $attempt.Name, $hpiaExe) 'OK'
            Add-YamlAction ("HP Image Assistant extraction succeeded. Method={0}; Path={1}; ExitCode={2}" -f `
                $attempt.Name, $hpiaExe, $exitCode)
            return $hpiaExe
        }

        # Some HP SoftPaq builds ignore -f and extract to C:\SWSetup\SPxxxxx.
        # If that occurs, locate a newly extracted HPIA instance and copy its
        # complete folder into the managed Example destination.
        $recentHpiaExe = Get-ChildItem `
            -Path 'C:\SWSetup' `
            -Filter 'HPImageAssistant.exe' `
            -File `
            -Recurse `
            -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -ge $extractionStarted.AddMinutes(-1) } |
            Sort-Object LastWriteTime -Descending |
            Select-Object -First 1

        if ($recentHpiaExe) {
            $sourceFolder = $recentHpiaExe.Directory.FullName

            Write-Log ("HPIA was extracted by HP to its default folder instead of the requested location: {0}" -f `
                $sourceFolder) 'INFO'

            if (Test-Path -LiteralPath $DestinationFolder) {
                Remove-Item -LiteralPath $DestinationFolder -Recurse -Force -ErrorAction SilentlyContinue
            }

            Ensure-Folder -Path $DestinationFolder

            Copy-Item `
                -Path (Join-Path $sourceFolder '*') `
                -Destination $DestinationFolder `
                -Recurse `
                -Force `
                -ErrorAction Stop

            $hpiaExe = Get-ExistingHPIAExecutable -PreferredFolder $DestinationFolder

            if ($hpiaExe -and $hpiaExe.StartsWith($DestinationFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
                Write-Log ("Copied HP Image Assistant from HP default extraction folder and verified: {0}" -f `
                    $hpiaExe) 'OK'

                Add-YamlAction ("HP Image Assistant extracted to HP default folder and copied locally. Method={0}; Source={1}; Destination={2}; ExitCode={3}" -f `
                    $attempt.Name, $sourceFolder, $DestinationFolder, $exitCode)

                return $hpiaExe
            }
        }
    }

    $attemptSummary = $attemptResults.ToArray() |
        ForEach-Object {
            "{0}={1}" -f $_.Method, $(if ($null -eq $_.ExitCode) { 'LaunchFailed' } else { $_.ExitCode })
        }

    throw ("Unable to extract HP Image Assistant using any supported HP SoftPaq extraction method. Attempts: {0}" -f `
        ($attemptSummary -join '; '))
}

function Get-LatestHpiaSoftPaqUrl {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$LandingPage)

    Write-Log ("Checking HP for the latest HPIA installer: {0}" -f $LandingPage) 'INFO'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $response = Invoke-WebRequest `
        -Uri $LandingPage `
        -UseBasicParsing `
        -TimeoutSec 60 `
        -ErrorAction Stop

    $candidates = New-Object System.Collections.Generic.List[object]

    # Current HP HPIA pages use a versioned HP Cloud download URL similar to:
    # https://hpia.hpcloud.hp.com/downloads/hpia/hp-hpia-5.3.6.exe
    foreach ($link in @($response.Links)) {
        if (-not $link.href) { continue }

        $href = [string]$link.href

        try {
            $uri = [uri]::new([uri]$LandingPage, $href)
        }
        catch {
            continue
        }

        $absolute = $uri.AbsoluteUri

        $cloudMatch = [regex]::Match(
            $absolute,
            '(?i)/downloads/hpia/hp-hpia-(?<version>\d+(?:\.\d+)+)\.exe(?:\?.*)?$'
        )

        if ($cloudMatch.Success) {
            try {
                $version = [version]$cloudMatch.Groups['version'].Value
            }
            catch {
                $version = [version]'0.0'
            }

            $candidates.Add([pscustomobject]@{
                Url       = $absolute
                SortType  = 2
                Version   = $version
                SoftPaq   = 0
                Source    = 'HPCloudVersionedExe'
            }) | Out-Null

            continue
        }

        # Legacy HPIA pages used standard SoftPaq filenames such as sp165759.exe.
        $spMatch = [regex]::Match(
            $absolute,
            '(?i)sp(?<number>\d+)\.exe(?:\?.*)?$'
        )

        if ($spMatch.Success) {
            $candidates.Add([pscustomobject]@{
                Url       = $absolute
                SortType  = 1
                Version   = [version]'0.0'
                SoftPaq   = [int]$spMatch.Groups['number'].Value
                Source    = 'LegacySoftPaqExe'
            }) | Out-Null
        }
    }

    # Some Invoke-WebRequest versions do not populate Links consistently.
    # Scan raw HTML for both current hpcloud HPIA EXE links and legacy SoftPaq EXEs.
    if ($candidates.Count -eq 0) {
        $content = [string]$response.Content

        $cloudMatches = [regex]::Matches(
            $content,
            '(?i)https?://[^"''\s<>]+/downloads/hpia/hp-hpia-(?<version>\d+(?:\.\d+)+)\.exe(?:\?[^"''\s<>]*)?'
        )

        foreach ($match in $cloudMatches) {
            try {
                $version = [version]$match.Groups['version'].Value
            }
            catch {
                $version = [version]'0.0'
            }

            $candidates.Add([pscustomobject]@{
                Url       = $match.Value
                SortType  = 2
                Version   = $version
                SoftPaq   = 0
                Source    = 'HPCloudVersionedExe-RawHtml'
            }) | Out-Null
        }

        $spMatches = [regex]::Matches(
            $content,
            '(?i)href\s*=\s*["''](?<href>[^"'']*sp(?<number>\d+)\.exe(?:\?[^"'']*)?)["'']'
        )

        foreach ($match in $spMatches) {
            try {
                $uri = [uri]::new([uri]$LandingPage, $match.Groups['href'].Value)
                $candidates.Add([pscustomobject]@{
                    Url       = $uri.AbsoluteUri
                    SortType  = 1
                    Version   = [version]'0.0'
                    SoftPaq   = [int]$match.Groups['number'].Value
                    Source    = 'LegacySoftPaqExe-RawHtml'
                }) | Out-Null
            }
            catch {}
        }
    }

    # Last-resort extraction: HP's page may display the SoftPaq number as text
    # while the hyperlink points to a non-SP filename. In that case, prefer any
    # direct HPIA EXE link discovered in raw HTML.
    if ($candidates.Count -eq 0) {
        $content = [string]$response.Content

        $genericExeMatches = [regex]::Matches(
            $content,
            '(?i)https?://(?:hpia\.hpcloud\.hp\.com|ftp(?:\.ext)?\.hp\.com)/[^"''\s<>]+\.exe(?:\?[^"''\s<>]*)?'
        )

        foreach ($match in $genericExeMatches) {
            if ($match.Value -match '(?i)hpia|hp-hpia|sp\d+') {
                $candidates.Add([pscustomobject]@{
                    Url       = $match.Value
                    SortType  = 0
                    Version   = [version]'0.0'
                    SoftPaq   = 0
                    Source    = 'GenericOfficialHPIAExe'
                }) | Out-Null
            }
        }
    }

    if ($candidates.Count -eq 0) {
        throw 'The official HP HPIA page was reachable, but no supported HPIA EXE download URL could be resolved.'
    }

    # Prefer the current versioned hpcloud format, then legacy SoftPaq numbers.
    $latest = $candidates.ToArray() |
        Sort-Object `
            @{ Expression = 'SortType'; Descending = $true }, `
            @{ Expression = 'Version'; Descending = $true }, `
            @{ Expression = 'SoftPaq'; Descending = $true } |
        Select-Object -First 1

    Write-Log ("Resolved HPIA Internet installer: {0} ({1})" -f $latest.Url, $latest.Source) 'OK'
    Add-YamlAction ("Latest HPIA Internet installer resolved from HP: {0}; SourceType={1}" -f $latest.Url, $latest.Source)

    return $latest.Url
}

function Ensure-HPIAAvailable {
    [CmdletBinding()]
    param()

    $existingExe = Get-ExistingHPIAExecutable -PreferredFolder $LocalHpiaFolder
    if ($existingExe) {
        Write-Log ("HP Image Assistant is already available locally: {0}" -f $existingExe) 'OK'
        Add-YamlAction 'HP Image Assistant was already available locally.'
        return $existingExe
    }

    if (Test-Path -LiteralPath $HpiaSourceFolder) {
        try { return Install-HPIAFromExtractedFolder -SourceFolder $HpiaSourceFolder -DestinationFolder $LocalHpiaFolder }
        catch { Write-Log ("Extracted HPIA share-folder deployment failed: {0}" -f $_.Exception.Message) 'WARN' }
    }

    if (Test-Path -LiteralPath $HpiaInstallerSharePath) {
        try {
            $localInstaller = Join-Path $WorkingRoot 'HPImageAssistant.exe'
            Copy-Item -LiteralPath $HpiaInstallerSharePath -Destination $localInstaller -Force -ErrorAction Stop
            return Expand-HpiaSoftPaq -InstallerPath $localInstaller -DestinationFolder $LocalHpiaFolder
        }
        catch { Write-Log ("HPIA share-installer deployment failed: {0}" -f $_.Exception.Message) 'WARN' }
    }

    Write-Log 'Downloading the latest HP Image Assistant SoftPaq from HP...' 'INFO'
    Add-YamlAction 'Falling back to an Internet download of HP Image Assistant.'
    $downloadUrl = Get-LatestHpiaSoftPaqUrl -LandingPage $HpiaInternetLandingPage
    $downloadPath = Join-Path $WorkingRoot 'HPImageAssistant-Internet.exe'

    Write-Log ("Downloading HPIA installer from: {0}" -f $downloadUrl) 'INFO'
    Invoke-WebRequest `
        -Uri $downloadUrl `
        -OutFile $downloadPath `
        -UseBasicParsing `
        -TimeoutSec 300 `
        -ErrorAction Stop

    if (-not (Test-Path -LiteralPath $downloadPath -PathType Leaf)) {
        throw 'The HPIA Internet download completed without creating the expected installer file.'
    }

    $downloadItem = Get-Item -LiteralPath $downloadPath -ErrorAction Stop
    if ($downloadItem.Length -lt 1MB) {
        throw ("The downloaded HPIA installer is unexpectedly small: {0} bytes." -f $downloadItem.Length)
    }

    $downloadHash = (Get-FileHash -LiteralPath $downloadPath -Algorithm SHA256 -ErrorAction Stop).Hash
    Write-Log ("HPIA Internet installer downloaded successfully. Bytes={0}; SHA256={1}" -f $downloadItem.Length, $downloadHash) 'OK'
    Add-YamlAction ("HPIA Internet installer downloaded. Url={0}; Bytes={1}; SHA256={2}" -f $downloadUrl, $downloadItem.Length, $downloadHash)

    return Expand-HpiaSoftPaq -InstallerPath $downloadPath -DestinationFolder $LocalHpiaFolder
}

function Get-HpiaExitStatus {
    param([int]$ExitCode)

    switch ($ExitCode) {
        0    { return 'success' }
        1    { return 'failed' }
        2    { return 'cancelled' }
        3    { return 'needs_reboot' }
        256  { return 'no_recommendations_or_success' }
        257  { return 'recommendations_found' }
        3010 { return 'needs_reboot' }
        3011 { return 'not_auto_installable_skipped' }
        3020 { return 'one_or_more_installations_failed' }
        4096 { return 'no_applicable_updates_or_platform_not_supported' }
        4097 { return 'invalid_parameters' }
        4098 { return 'no_internet_connection' }
        4099 { return 'invalid_softpaq_number_in_splist' }
        4100 { return 'softpaq_product_list_empty' }
        4101 { return 'parameter_no_longer_supported' }
        4102 { return 'tls_1_2_or_higher_required' }
        4103 { return 'remote_request_incomplete' }
        4104 { return 'generic_os_reference_used' }
        8193 { return 'hpia_analysis_or_report_generation_error' }
        default { return 'unknown' }
    }
}

function Get-HpiaRecommendationObjects {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ReportFolder,
        [datetime]$NotOlderThan = [datetime]::MinValue
    )

    # Use an in-place mutable collection here. Add-StructuredRecommendation is
    # a nested function, so `$results += ...` creates/rebinds a child-scope
    # variable and silently loses every parsed item when that function returns.
    $results = [System.Collections.Generic.List[object]]::new()
    $seen = @{}
    $parserState = @{
        StructuredCandidateCount = 0
    }

    function Add-StructuredRecommendation {
        param(
            [Parameter(Mandatory)]$Value,
            [Parameter(Mandatory)][string]$SourceReport,
            [Parameter(Mandatory)][string]$SourceFormat
        )

        if ($null -eq $Value) { return }

        $sp = Get-HpiaSoftPaqNumber -Recommendation $Value
        $name = Get-HpiaRecommendationName -Recommendation $Value

        if ([string]::IsNullOrWhiteSpace([string]$sp) -and [string]::IsNullOrWhiteSpace([string]$name)) {
            return
        }

        $key = if ($sp) {
            "SP:$sp"
        }
        else {
            "NAME:{0}" -f $name
        }

        if ($seen.ContainsKey($key)) {
            return
        }

        $seen[$key] = $true

        $raw = try {
            if ($Value -is [System.Xml.XmlNode]) {
                $Value.OuterXml
            }
            else {
                $Value | ConvertTo-Json -Depth 12 -Compress -ErrorAction Stop
            }
        }
        catch {
            ($Value | Out-String).Trim()
        }

        $results.Add([pscustomobject][ordered]@{
            Data         = $Value
            SourceReport = $SourceReport
            SourceFormat = $SourceFormat
            RawSummary   = (($raw -replace "`r|`n", ' ') -replace '\s+', ' ').Trim()
        }) | Out-Null
    }

    # Some reports nest recommendations by component class. Read only explicitly
    # named Realtek audio entries with their own SoftPaq identity in these groups.
    function Add-NestedAudioRecommendation {
        param($Node, [string]$Report, [int]$Depth = 0)
        if ($null -eq $Node -or $Depth -gt 12 -or $Node -is [string] -or $Node -is [ValueType]) { return }
        if ($Node -is [array]) {
            foreach ($child in $Node) { Add-NestedAudioRecommendation $child $Report ($Depth + 1) }
            return
        }
        $title = Get-HpiaRecommendationValue $Node @('Name','Title','ComponentName','SoftPaqName')
        if ($title -match '^Realtek(?:\(R\))? (?:HD|High Definition) Audio Driver$' -and
            (Get-HpiaSoftPaqNumber -Recommendation $Node)) {
            Add-StructuredRecommendation $Node $Report 'JSON'
            return
        }
        foreach ($prop in $Node.PSObject.Properties) {
            Add-NestedAudioRecommendation $prop.Value $Report ($Depth + 1)
        }
    }

    function Find-JsonRecommendationCollections {
        param(
            [AllowNull()]$Value,
            [Parameter(Mandatory)][string]$SourceReport,
            [int]$Depth = 0
        )

        if ($null -eq $Value -or $Depth -gt 16) { return }
        if ($Value -is [string] -or $Value -is [ValueType]) { return }

        if ($Value -is [System.Collections.IEnumerable] -and
            $Value -isnot [pscustomobject] -and
            $Value -isnot [System.Collections.IDictionary]) {

            foreach ($item in @($Value)) {
                Find-JsonRecommendationCollections -Value $item -SourceReport $SourceReport -Depth ($Depth + 1)
            }
            return
        }

        foreach ($property in $Value.PSObject.Properties) {
            if ($property.Name -eq 'Recommendations') {
                $parserState.StructuredCandidateCount += @($property.Value).Count
                foreach ($recommendation in @($property.Value)) {
                    if ($null -ne $recommendation) {
                        Add-NestedAudioRecommendation $recommendation $SourceReport
                        Add-StructuredRecommendation `
                            -Value $recommendation `
                            -SourceReport $SourceReport `
                            -SourceFormat 'JSON'
                    }
                }
                continue
            }

            Find-JsonRecommendationCollections `
                -Value $property.Value `
                -SourceReport $SourceReport `
                -Depth ($Depth + 1)
        }
    }

    $jsonFiles = @(
        Get-ChildItem -LiteralPath $ReportFolder -Filter '*.json' -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $NotOlderThan }
    )

    foreach ($jsonFile in $jsonFiles) {
        try {
            $json = Get-Content -LiteralPath $jsonFile.FullName -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop

            Write-Log ("Parsing structured HPIA JSON recommendations: {0}" -f $jsonFile.FullName) 'INFO'
            Add-YamlAction ("Parsing structured HPIA JSON recommendations: {0}" -f $jsonFile.FullName)

            Find-JsonRecommendationCollections `
                -Value $json `
                -SourceReport $jsonFile.FullName
        }
        catch {
            Write-Log ("Unable to parse HPIA JSON report {0}: {1}" -f $jsonFile.FullName, $_.Exception.Message) 'WARN'
            Add-YamlAction ("Unable to parse HPIA JSON report {0}: {1}" -f $jsonFile.FullName, $_.Exception.Message)
        }
    }

    Write-Log ("HPIA structured report collections contained {0} recommendation candidate(s)." -f $parserState.StructuredCandidateCount) 'INFO'
    Add-YamlAction ("HPIA structured report collections contained {0} recommendation candidate(s)." -f $parserState.StructuredCandidateCount)

    $hasJsonResults = $results.Count -gt 0
    # XML fallback. Only parse Recommendation elements, never their individual
    # child Id/Url/SoftPaq nodes. This prevents one recommendation from becoming
    # many duplicate/malformed records.
    $xmlFiles = @(
        Get-ChildItem -LiteralPath $ReportFolder -Filter '*.xml' -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $NotOlderThan }
    )

    foreach ($xmlFile in $xmlFiles) {
        try {
            [xml]$xml = Get-Content -LiteralPath $xmlFile.FullName -Raw -ErrorAction Stop
            $nodes = @($xml.SelectNodes("//*[local-name()='Recommendation']"))

            foreach ($node in $nodes) {
                $softPaqNode = $node.SelectSingleNode(".//*[local-name()='Softpaq' or local-name()='SoftPaq']")
                if ($hasJsonResults) {
                    $audioName = Get-HpiaRecommendationName -Recommendation $node
                    if ($audioName -notmatch '^Realtek(?:\(R\))? (?:HD|High Definition) Audio Driver$') { continue }
                }
                if ($null -eq $softPaqNode -and !(Get-HpiaRecommendationValue $node @('SoftPaqId','SoftPaqNumber'))) { continue }

                Add-StructuredRecommendation `
                    -Value $node `
                    -SourceReport $xmlFile.FullName `
                    -SourceFormat 'XML'
            }
        }
        catch {
            Write-Log ("Unable to parse HPIA XML report {0}: {1}" -f $xmlFile.FullName, $_.Exception.Message) 'WARN'
            Add-YamlAction ("Unable to parse HPIA XML report {0}: {1}" -f $xmlFile.FullName, $_.Exception.Message)
        }
    }

    if ($parserState.StructuredCandidateCount -gt 0 -and $results.Count -eq 0) {
        throw ("HPIA report contained {0} recommendation candidate(s), but the structured parser retained none. Installation is blocked to prevent a false-success result." -f $parserState.StructuredCandidateCount)
    }

    Write-Log ("HPIA parser produced {0} unique recommendation(s)." -f $results.Count) 'INFO'
    Add-YamlAction ("HPIA parser produced {0} unique recommendation(s)." -f $results.Count)

    return $results.ToArray()
}


function Get-HpiaRecommendationValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Recommendation,
        [Parameter(Mandatory)][string[]]$PropertyNames
    )

    if ($Recommendation.PSObject.Properties.Name -contains 'Data') {
        $Recommendation = $Recommendation.Data
    }

    foreach ($prop in $PropertyNames) {
        try {
            if ($Recommendation.PSObject.Properties.Name -contains $prop) {
                $value = $Recommendation.$prop
                if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace($value.ToString())) {
                    return $value.ToString()
                }
            }
        }
        catch {}
    }

    # XML fallback
    try {
        foreach ($prop in $PropertyNames) {
            $node = $Recommendation.SelectSingleNode('.//*[local-name()="' + $prop + '"]')
            if ($node -and -not [string]::IsNullOrWhiteSpace($node.InnerText)) {
                return $node.InnerText.Trim()
            }
        }
    }
    catch {}

    return $null
}

function Get-HpiaSoftPaqNumber {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $data = if ($Recommendation.PSObject.Properties.Name -contains 'Data') { $Recommendation.Data } else { $Recommendation }

    $candidate = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'SoftPaqId','SoftpaqId','SoftPaq','Softpaq','SoftPaqNumber','SoftpaqNumber','SP','Id','ID','Number'
    )

    if ($candidate -match '(?i)^\s*(?:sp)?(\d{5,6})(?:\.exe)?\s*$') {
        return $matches[1]
    }

    $text = if ($data -is [System.Xml.XmlNode]) { $data.OuterXml } else { $data | Out-String }
    if ($text -match '(?i)sp(\d{5,6})') {
        return $matches[1]
    }

    if ($text -match '\b(\d{5,6})\b') {
        return $matches[1]
    }

    return $null
}

function Get-HpiaRecommendationCategory {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    return (Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'Category','Type','RecommendationType','ComponentType','Class','Group'
    ))
}

function Get-HpiaRecommendationName {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $data = if ($Recommendation.PSObject.Properties.Name -contains 'Data') { $Recommendation.Data } else { $Recommendation }

    $name = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'Name','Title','Component','ComponentName','Description','SoftPaqName','SoftpaqName'
    )

    if ($name) { return $name }

    $text = if ($data -is [System.Xml.XmlNode]) { $data.OuterXml } else { ($data | Out-String).Trim() }
    if ($text.Length -gt 160) {
        return $text.Substring(0,160)
    }

    return $text
}



function Get-HpiaRecommendationVersionInfo {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $current = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'CurrentVersion',
        'InstalledVersion',
        'TargetVersion',
        'DeviceVersion',
        'Installed',
        'Current'
    )

    $available = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'RecommendationValue',
        'ReferenceVersion',
        'RecommendedVersion',
        'LatestVersion',
        'SoftPaqVersion',
        'SoftpaqVersion',
        'PackageVersion',
        'NewVersion',
        'Version'
    )

    [pscustomobject][ordered]@{
        CurrentVersion   = if ($current) { [string]$current } else { '' }
        AvailableVersion = if ($available) { [string]$available } else { '' }
    }
}


function Get-UpdateKind {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Category,
        [AllowNull()][string]$Name
    )

    $combined = ("{0} {1}" -f $Category, $Name)
    if ($combined -match '(?i)\bBIOS\b') { return 'BIOS' }
    if ($combined -match '(?i)\bFirmware\b') { return 'Firmware' }
    return 'Driver'
}

function Set-HpInstallOutcome {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SoftPaqId,
        [Parameter(Mandatory)][ValidateSet('Installed','Failed')][string]$Status,
        [Parameter(Mandatory)][string]$Message
    )

    foreach ($item in $script:DriverResults) {
        if ($item.Vendor -eq 'HP' -and [string]$item.Id -eq [string]$SoftPaqId -and $item.Status -eq 'Detected') {
            $item.Status = $Status
            $item.InstallAttempted = $true
            $item.Message = $Message

            if ($Status -eq 'Failed') {
                $script:FailedInstallDetails.Add([pscustomobject][ordered]@{
                    Vendor           = $item.Vendor
                    Name             = $item.Name
                    Id               = $item.Id
                    Category         = $item.Category
                    CurrentVersion   = $item.CurrentVersion
                    AvailableVersion = $item.AvailableVersion
                    Message          = $Message
                }) | Out-Null
            }
        }
    }
}

function Test-HpiaBlockedUnattendedDriver {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Category,
        [AllowNull()][string]$Name
    )

    $combined = ("{0} {1}" -f $Category, $Name)

    # These driver families can affect boot-critical storage/controller behavior.
    # They are intentionally blocked from unattended HPIA installs.
    $blockedPattern = '(?i)\b(storage|chipset|rst|rapid storage|intel rapid|vmd|volume management device|nvme|nvm express|sata|raid|ahci|scsi|controller|management engine|mei|thunderbolt)\b'

    return ($combined -match $blockedPattern)
}

function New-HpiaDriverSPList {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ReportFolder,
        [Parameter(Mandatory)][string]$SPListPath,
        [datetime]$NotOlderThan = [datetime]::MinValue
    )

    $recommendations = @(Get-HpiaRecommendationObjects -ReportFolder $ReportFolder -NotOlderThan $NotOlderThan)
    Write-Log ("HPIA recommendation candidates parsed from reports: {0}" -f $recommendations.Count) 'INFO'
    Add-YamlAction ("HPIA recommendation candidates parsed from reports: {0}" -f $recommendations.Count)

    $selected = @()
    $seen = @{}
    $unparsed = 0

    foreach ($rec in $recommendations) {
        $category = Get-HpiaRecommendationCategory -Recommendation $rec
        $name = Get-HpiaRecommendationName -Recommendation $rec
        $sp = Get-HpiaSoftPaqNumber -Recommendation $rec
        $versionInfo = Get-HpiaRecommendationVersionInfo -Recommendation $rec
        $updateKind = Get-UpdateKind -Category $category -Name $name
        $sourceReport = if ($rec.PSObject.Properties.Name -contains 'SourceReport') { [string]$rec.SourceReport } else { '' }
        $sourceFormat = if ($rec.PSObject.Properties.Name -contains 'SourceFormat') { [string]$rec.SourceFormat } else { '' }
        $rawSummary = if ($rec.PSObject.Properties.Name -contains 'RawSummary') { [string]$rec.RawSummary } else { '' }
        if ($rawSummary.Length -gt 1200) { $rawSummary = $rawSummary.Substring(0,1200) }

        if ([string]::IsNullOrWhiteSpace($name)) { $name = '(name not supplied by HPIA report)' }
        if ([string]::IsNullOrWhiteSpace($category)) { $category = '(category not supplied)' }

        if (-not $sp) {
            $unparsed++
            $detail = "Parser candidate did not yield a SoftPaq ID. Source format: $sourceFormat"
            Write-Log ("HPIA unparsed candidate | Name: {0} | Category: {1} | Source: {2}" -f $name, $category, $sourceReport) 'WARN'
            Add-YamlAction ("HPIA unparsed candidate. Name={0}; Category={1}; Source={2}; Raw={3}" -f $name, $category, $sourceReport, $rawSummary)
            Add-DriverResult -Vendor 'HP' -Name $name -Id '' -Category $category -Status 'Skipped' -Message $detail -SourceReport $sourceReport -RawSummary $rawSummary
            continue
        }

        $combined = ("{0} {1}" -f $category, $name)
        $decision = ''
        $status = 'Detected'

        if (-not $script:InstallBiosFirmware -and $combined -match '(?i)\bBIOS\b|Firmware') {
            $decision = 'BLOCKED: BIOS/Firmware is excluded in normal mode. Use -IncludeBIOS or -All.'
            $status = 'Blocked'
        }
        elseif (-not $script:InstallAllUpdates -and (Test-HpiaBlockedUnattendedDriver -Category $category -Name $name)) {
            $decision = 'BLOCKED: Storage/chipset/RST/VMD/NVMe/controller family is excluded in normal mode. Use -All.'
            $status = 'Blocked'
        }
        elseif (-not $script:InstallAllUpdates -and $combined -notmatch '(?i)Driver|Bluetooth|Audio|Graphics|Video|LAN|WLAN|Wireless|NIC|Touch|Fingerprint|Card Reader|Serial|USB|BIOS|Firmware' -and $category) {
            $decision = 'SKIPPED: Recommendation did not match the safe unattended allow-list. Use -All.'
            $status = 'Skipped'
        }
        elseif ($seen.ContainsKey($sp)) {
            $decision = 'SKIPPED: Duplicate SoftPaq already processed from another report/record.'
            $status = 'Skipped'
        }
        else {
            $seen[$sp] = $true
            $selected += $sp
            $decision = 'SELECTED: Added to HPIA SPList for installation.'
        }

        $logLine = "HPIA recommendation | SP$sp | Category: $category | Name: $name | Decision: $decision | Source: $sourceReport"
        Write-Log $logLine $(if ($status -eq 'Blocked') { 'WARN' } elseif ($status -eq 'Skipped') { 'INFO' } else { 'OK' })
        Add-YamlAction ("{0}; Format={1}; Raw={2}" -f $logLine, $sourceFormat, $rawSummary)
        Add-DriverResult -Vendor 'HP' -Name $name -Id $sp -Category $category -Status $status `
            -Message $decision -SourceReport $sourceReport -RawSummary $rawSummary `
            -CurrentVersion $versionInfo.CurrentVersion -AvailableVersion $versionInfo.AvailableVersion `
            -UpdateKind $updateKind

        if ($status -in @('Blocked','Skipped')) {
            $script:SkippedList.Add(("SP{0} {1} -- {2}" -f $sp, $name, $decision)) | Out-Null
        }
    }

    if (@($selected).Count -gt 0) {
        Set-Content -LiteralPath $SPListPath -Value $selected -Encoding ASCII
        Write-Log ("Created HPIA SPList with {0} SoftPaq(s): {1}" -f @($selected).Count, $SPListPath) 'OK'
        Write-Log ("Selected SoftPaq IDs: {0}" -f ((@($selected) | ForEach-Object { "SP$_" }) -join ', ')) 'INFO'
        Add-YamlAction ("Created HPIA SPList with {0} SoftPaq(s): {1}" -f @($selected).Count, $SPListPath)
        Add-YamlAction ("Selected SoftPaq IDs: {0}" -f ((@($selected) | ForEach-Object { "SP$_" }) -join ', '))
    }
    else {
        $message = if ($recommendations.Count -gt 0 -and $unparsed -eq $recommendations.Count) {
            'HPIA reports contained candidate records, but no installable SoftPaq IDs could be extracted. Review the per-candidate parser diagnostics in this YAML log.'
        }
        elseif ($script:InstallAllUpdates) {
            'No unique installable HPIA SoftPaq recommendations were selected while -All was active.'
        }
        elseif ($script:InstallBiosFirmware) {
            'No installable HPIA SoftPaq recommendations were selected while BIOS/Firmware inclusion was active.'
        }
        else {
            'No safe HPIA SoftPaq recommendations were selected under the normal unattended policy.'
        }
        Write-Log $message 'WARN'
        Add-YamlAction $message
    }

    return @($selected)
}



# -----------------------------
# HP PowerShell module maintenance
# -----------------------------
function Initialize-NetworkDefaults {
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
    }
    catch {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
        catch {}
    }

    try { [Net.ServicePointManager]::DefaultConnectionLimit = 64 }
    catch {}
}

function Get-HighestInstalledModuleVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $installed = Get-Module -Name $Name -ListAvailable -ErrorAction SilentlyContinue |
            Sort-Object Version -Descending |
            Select-Object -First 1

        if ($installed) { return [version]$installed.Version }
    }
    catch {
        Write-Log "Could not determine installed version for module ${Name}: $($_.Exception.Message)" 'WARN'
    }

    return $null
}

function Invoke-HPCMSLUpdateInFreshPowerShell {
    [CmdletBinding()]
    param(
        [ValidateSet('CurrentUser','AllUsers')]
        [string]$Scope = 'AllUsers',

        # Maximum time allowed for the isolated HPCMSL update helper.
        # If exceeded, the helper process tree is terminated and HPIA continues.
        [ValidateRange(1,60)]
        [int]$TimeoutMinutes = 5
    )

    Write-Log 'Starting isolated HPCMSL install/update using PowerShellGet/PSResourceGet when available...' 'INFO'
    Add-YamlAction 'Starting isolated HPCMSL install/update before HP driver updates.'

    $helperPath = Join-Path $env:TEMP ('HPCMSL_Update_Helper_{0}.ps1' -f ([guid]::NewGuid().ToString('N')))
    $helperLog  = Join-Path $env:TEMP ('HPCMSL_Update_Helper_{0}.log' -f ([guid]::NewGuid().ToString('N')))

    $helperScript = @"
`$ErrorActionPreference = 'Stop'
function HelperLog([string]`$Message) {
    `$line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), `$Message
    Write-Host `$line
    Add-Content -Path '$helperLog' -Value `$line -Encoding UTF8
}

function Get-HighestModuleVersion([string]`$Name) {
    `$m = Get-Module -Name `$Name -ListAvailable -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
    if (`$m) { return [version]`$m.Version }
    return `$null
}

function Get-OnlineModuleVersion([string]`$Name) {
    try {
        `$found = Find-Module -Name `$Name -Repository PSGallery -ErrorAction Stop
        return [version]`$found.Version
    }
    catch {
        HelperLog ('Find-Module failed for {0}: {1}' -f `$Name, `$_.Exception.Message)
        return `$null
    }
}

function Install-PowerShellGalleryModuleManual {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=`$true)][string]`$Name,
        [string]`$Version,
        [string]`$InstallRoot,
        [hashtable]`$Visited
    )

    if (-not `$Visited) { `$Visited = @{} }
    `$visitKey = ('{0}|{1}' -f `$Name.ToLowerInvariant(), `$Version)
    if (`$Visited.ContainsKey(`$visitKey)) { return }
    `$Visited[`$visitKey] = `$true

    if ([string]::IsNullOrWhiteSpace(`$InstallRoot)) { throw 'InstallRoot is blank.' }
    New-Item -Path `$InstallRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null

    `$tempRoot = Join-Path `$env:TEMP ('PSGalleryManual_{0}_{1}' -f `$Name, ([guid]::NewGuid().ToString('N')))
    New-Item -Path `$tempRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null

    try {
        if ([string]::IsNullOrWhiteSpace(`$Version)) {
            `$packageUrl = 'https://www.powershellgallery.com/api/v2/package/{0}' -f `$Name
        }
        else {
            `$packageUrl = 'https://www.powershellgallery.com/api/v2/package/{0}/{1}' -f `$Name, `$Version
        }

        `$nupkgPath = Join-Path `$tempRoot ('{0}.nupkg' -f `$Name)
        HelperLog ('Manual PSGallery download: {0}' -f `$packageUrl)
        Invoke-WebRequest -Uri `$packageUrl -OutFile `$nupkgPath -UseBasicParsing -TimeoutSec 90 -ErrorAction Stop

        `$extractPath = Join-Path `$tempRoot 'extract'
        New-Item -Path `$extractPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
        [System.IO.Compression.ZipFile]::ExtractToDirectory(`$nupkgPath, `$extractPath)

        `$nuspec = Get-ChildItem -Path `$extractPath -Filter '*.nuspec' -File -ErrorAction Stop | Select-Object -First 1
        if (-not `$nuspec) { throw ('No nuspec found in package {0}.' -f `$Name) }

        [xml]`$nuspecXml = Get-Content -LiteralPath `$nuspec.FullName -Raw
        `$metadata = `$nuspecXml.package.metadata
        `$actualName = [string]`$metadata.id
        `$actualVersion = [string]`$metadata.version
        if ([string]::IsNullOrWhiteSpace(`$actualName)) { `$actualName = `$Name }
        if ([string]::IsNullOrWhiteSpace(`$actualVersion)) { throw ('No version found in nuspec for {0}.' -f `$Name) }

        `$dependencyNodes = @()
        if (`$metadata.dependencies) {
            foreach (`$group in @(`$metadata.dependencies.group)) {
                if (`$group.dependency) { `$dependencyNodes += @(`$group.dependency) }
            }
            if (`$metadata.dependencies.dependency) { `$dependencyNodes += @(`$metadata.dependencies.dependency) }
        }

        foreach (`$dep in `$dependencyNodes) {
            `$depName = [string]`$dep.id
            if ([string]::IsNullOrWhiteSpace(`$depName)) { continue }
            if (`$depName -like 'Microsoft.PowerShell.*') { continue }

            `$depInstalled = Get-HighestModuleVersion -Name `$depName
            if (`$depInstalled) {
                HelperLog ('Dependency already present: {0} {1}' -f `$depName, `$depInstalled)
            }
            else {
                HelperLog ('Installing dependency manually: {0}' -f `$depName)
                Install-PowerShellGalleryModuleManual -Name `$depName -InstallRoot `$InstallRoot -Visited `$Visited
            }
        }

        `$moduleBase = Join-Path `$InstallRoot `$actualName
        `$versionPath = Join-Path `$moduleBase `$actualVersion
        if (Test-Path -LiteralPath `$versionPath) {
            HelperLog ('Module already exists at {0}' -f `$versionPath)
            return
        }

        New-Item -Path `$moduleBase -ItemType Directory -Force -ErrorAction Stop | Out-Null
        New-Item -Path `$versionPath -ItemType Directory -Force -ErrorAction Stop | Out-Null
        HelperLog ('Installing {0} {1} to {2}' -f `$actualName, `$actualVersion, `$versionPath)

        `$skipNames = @('_rels','package','[Content_Types].xml')
        Get-ChildItem -LiteralPath `$extractPath -Force | Where-Object { `$skipNames -notcontains `$_.Name -and `$_.Name -notlike '*.nuspec' } | ForEach-Object {
            Copy-Item -LiteralPath `$_.FullName -Destination `$versionPath -Recurse -Force -ErrorAction Stop
        }
    }
    finally {
        Remove-Item -LiteralPath `$tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

try {
    HelperLog 'Enabling TLS 1.2 for PSGallery.'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    `$installed = Get-HighestModuleVersion -Name 'HPCMSL'
    `$online = Get-OnlineModuleVersion -Name 'HPCMSL'
    if (-not `$online) { throw 'Could not determine latest HPCMSL version from PSGallery.' }

    if (`$installed) { HelperLog ('Installed HPCMSL version: {0}' -f `$installed) }
    else { HelperLog 'HPCMSL is not currently installed.' }
    HelperLog ('Latest PSGallery HPCMSL version: {0}' -f `$online)

    if (`$installed -and `$installed -ge `$online) {
        HelperLog 'HPCMSL is already current. No update needed.'
        exit 0
    }

    `$psResourceWorked = `$false
    try {
        HelperLog 'Installing/updating Microsoft.PowerShell.PSResourceGet.'
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope AllUsers -ErrorAction SilentlyContinue | Out-Null
        Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
        Install-Module -Name Microsoft.PowerShell.PSResourceGet -Repository PSGallery -Scope AllUsers -Force -AllowClobber -SkipPublisherCheck -ErrorAction Stop
        Import-Module Microsoft.PowerShell.PSResourceGet -Force -ErrorAction Stop

        `$installPSResource = Get-Command Install-PSResource -ErrorAction Stop
        HelperLog ('Using Install-PSResource from {0}' -f `$installPSResource.Source)
        Set-PSResourceRepository -Name PSGallery -Trusted -ErrorAction SilentlyContinue
        Install-PSResource -Name HPCMSL -Repository PSGallery -Scope AllUsers -TrustRepository -Reinstall -Quiet -AcceptLicense -ErrorAction Stop
        `$psResourceWorked = `$true
    }
    catch {
        HelperLog ('PSResourceGet install path failed; falling back to manual NuGet extraction. Error: {0}' -f `$_.Exception.Message)
    }

    `$newInstalled = Get-HighestModuleVersion -Name 'HPCMSL'
    if (-not `$psResourceWorked -or -not `$newInstalled -or `$newInstalled -lt `$online) {
        HelperLog 'Starting manual PSGallery NuGet extraction fallback for HPCMSL and HP dependency modules.'
        if ('$Scope' -eq 'AllUsers') { `$installRoot = Join-Path `$env:ProgramFiles 'WindowsPowerShell\Modules' }
        else { `$installRoot = Join-Path `$HOME 'Documents\WindowsPowerShell\Modules' }
        Install-PowerShellGalleryModuleManual -Name 'HPCMSL' -Version ([string]`$online) -InstallRoot `$installRoot -Visited @{}
    }

    `$finalInstalled = Get-HighestModuleVersion -Name 'HPCMSL'
    if (-not `$finalInstalled) { throw 'HPCMSL install completed but no installed HPCMSL module was found.' }

    HelperLog ('HPCMSL version after install/update: {0}' -f `$finalInstalled)
    if (`$finalInstalled -lt `$online) {
        throw ('HPCMSL did not update to the latest available version. Installed: {0}; Online: {1}' -f `$finalInstalled, `$online)
    }

    Import-Module HPCMSL -Force -ErrorAction Stop
    HelperLog 'HPCMSL imported successfully in helper process.'
    exit 0
}
catch {
    HelperLog ('ERROR: {0}' -f `$_.Exception.Message)
    exit 1
}
"@

    try {
        Initialize-NetworkDefaults
        Set-Content -Path $helperPath -Value $helperScript -Encoding UTF8 -Force
        Write-Log "HPCMSL helper script created at $helperPath" 'INFO'

        $args = @('-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $helperPath))

        Write-Log "Launching HPCMSL helper with a $TimeoutMinutes minute timeout." 'INFO'
        Add-YamlAction ("Launching isolated HPCMSL helper with timeout of {0} minute(s)." -f $TimeoutMinutes)

        $process = Start-Process -FilePath powershell.exe -ArgumentList ($args -join ' ') -PassThru -WindowStyle Hidden

        $deadline = (Get-Date).AddMinutes($TimeoutMinutes)
        $lastHelperLine = 0

        while (-not $process.HasExited) {
            # Surface any new helper log lines so the parent console shows
            # exactly which PSGallery/PowerShellGet operation is in progress.
            if (Test-Path -LiteralPath $helperLog) {
                $helperLines = @(Get-Content -LiteralPath $helperLog -ErrorAction SilentlyContinue)
                if ($helperLines.Count -gt $lastHelperLine) {
                    for ($i = $lastHelperLine; $i -lt $helperLines.Count; $i++) {
                        if (-not [string]::IsNullOrWhiteSpace($helperLines[$i])) {
                            Write-Log "HPCMSL helper: $($helperLines[$i])" 'INFO'
                        }
                    }
                    $lastHelperLine = $helperLines.Count
                }
            }

            if ((Get-Date) -ge $deadline) {
                Write-Log "HPCMSL helper exceeded the $TimeoutMinutes minute timeout. Terminating the helper process tree and continuing with HPIA." 'WARN'
                Add-YamlAction ("HPCMSL helper timed out after {0} minute(s); helper process tree terminated and HPIA will continue." -f $TimeoutMinutes)

                try {
                    & "$env:SystemRoot\System32\taskkill.exe" /PID $process.Id /T /F 2>&1 | Out-Null
                }
                catch {
                    try { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue } catch {}
                }

                Start-Sleep -Milliseconds 500
                return $false
            }

            Start-Sleep -Seconds 2
            try { $process.Refresh() } catch {}
        }

        # Flush any helper lines written just before process exit.
        if (Test-Path -LiteralPath $helperLog) {
            $helperLines = @(Get-Content -LiteralPath $helperLog -ErrorAction SilentlyContinue)
            if ($helperLines.Count -gt $lastHelperLine) {
                for ($i = $lastHelperLine; $i -lt $helperLines.Count; $i++) {
                    if (-not [string]::IsNullOrWhiteSpace($helperLines[$i])) {
                        Write-Log "HPCMSL helper: $($helperLines[$i])" 'INFO'
                    }
                }
            }
        }

        if ($process.ExitCode -ne 0) {
            Write-Log "Isolated HPCMSL helper failed with exit code $($process.ExitCode). Continuing with HPIA driver updates." 'WARN'
            Add-YamlAction ("Isolated HPCMSL helper failed with exit code {0}. Continuing with HPIA driver updates." -f $process.ExitCode)
            return $false
        }

        $finalVersion = Get-HighestInstalledModuleVersion -Name 'HPCMSL'
        if ($finalVersion) {
            Write-Log "HPCMSL final installed version after isolated update: $finalVersion" 'OK'
            Add-YamlAction ("HPCMSL final installed version after isolated update: {0}" -f $finalVersion)
        }
        else {
            Write-Log 'HPCMSL helper completed, but this session could not verify the installed HPCMSL version.' 'WARN'
            Add-YamlAction 'HPCMSL helper completed, but installed version could not be verified.'
            return $false
        }

        return $true
    }
    catch {
        Write-Log "Failed to run isolated HPCMSL update helper: $($_.Exception.Message)" 'WARN'
        Add-YamlAction ("Failed to run isolated HPCMSL update helper: {0}" -f $_.Exception.Message)
        return $false
    }
    finally {
        Remove-Item -LiteralPath $helperPath -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $helperLog -Force -ErrorAction SilentlyContinue
    }
}


function Invoke-HpiaPostInstallVerification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$HpiaExe,
        [Parameter(Mandatory)][string[]]$SelectedSoftPaqs,
        [Parameter(Mandatory)][int]$InstallExitCode
    )

    if (@($SelectedSoftPaqs).Count -eq 0) { return }

    $verifyFolder = Join-Path $WorkingRoot 'HPIA-PostInstall-Verification'
    if (Test-Path -LiteralPath $verifyFolder) {
        Remove-Item -LiteralPath $verifyFolder -Recurse -Force -ErrorAction SilentlyContinue
    }
    Ensure-Folder -Path $verifyFolder

    $verifyStart = Get-Date
    $verifyArgs = @(
        '/Operation:Analyze',
        '/Action:List',
        '/Category:All',
        '/Selection:All',
        '/Silent',
        '/Noninteractive',
        '/Debug',
        "/ReportFolder:`"$verifyFolder`""
    )

    Write-Log 'Running post-install HPIA analysis to verify which selected updates installed successfully.' 'INFO'
    $verifyProc = Start-Process -FilePath $HpiaExe -ArgumentList ($verifyArgs -join ' ') -Wait -PassThru -NoNewWindow
    Write-Log ("Post-install HPIA verification exit code: {0}" -f $verifyProc.ExitCode) 'INFO'

    if ($verifyProc.ExitCode -notin @(0,256) -or
        !(Get-ChildItem -LiteralPath $verifyFolder -Recurse -File | Where-Object { $_.Extension -in @('.json','.xml') -and $_.Length -gt 0 })) {
        Write-Log 'HPIA post-install scan did not supply a successful verification report.' 'WARN'
        return
    }
    $remaining = @{}
    try {
        foreach ($rec in @(Get-HpiaRecommendationObjects -ReportFolder $verifyFolder -NotOlderThan $verifyStart)) {
            $sp = Get-HpiaSoftPaqNumber -Recommendation $rec
            if ($sp) { $remaining[[string]$sp] = $true }
        }
    }
    catch {
        Write-Log ("Post-install verification report parsing failed: {0}" -f $_.Exception.Message) 'WARN'
        return
    }

    foreach ($sp in @($SelectedSoftPaqs)) {
        $id = [string]$sp

        if ($remaining.ContainsKey($id)) {
            if ($InstallExitCode -eq 3010) {
                foreach ($item in $script:DriverResults) {
                    if ($item.Vendor -eq 'HP' -and [string]$item.Id -eq $id -and $item.Status -eq 'Detected') {
                        $item.InstallAttempted = $true
                        $item.Message = 'Installation attempted; reboot required before final verification.'
                    }
                }
            }
            else {
                Set-HpInstallOutcome -SoftPaqId $id -Status 'Failed' `
                    -Message ("SP{0} remained recommended after installation attempt. HPIA install exit code={1}." -f $id, $InstallExitCode)
            }
        }
        else {
            Set-HpInstallOutcome -SoftPaqId $id -Status 'Installed' `
                -Message 'Verified installed: SoftPaq no longer appears in the post-install HPIA recommendation scan.'
        }
    }
}

function Invoke-HPPowerShellModuleMaintenance {
    [CmdletBinding()]
    param()

    Write-Section 'HP PowerShell Module Maintenance'
    Write-Log 'HP vendor detected. Checking/installing HPCMSL before HP driver updates...' 'INFO'
    Add-YamlAction 'HP vendor detected; checking/installing HPCMSL before HP driver updates.'

    $hpcmslUpdated = Invoke-HPCMSLUpdateInFreshPowerShell -Scope AllUsers
    if ($hpcmslUpdated) {
        Write-Log 'HP PowerShell module maintenance completed.' 'OK'
        Add-YamlAction 'HP PowerShell module maintenance completed.'
    }
    else {
        Write-Log 'HP PowerShell module maintenance did not complete successfully. Continuing with HP Image Assistant driver updates.' 'WARN'
        Add-YamlAction 'HP PowerShell module maintenance did not complete successfully; continuing with HPIA driver updates.'
    }
}

function Invoke-HPDriverUpdates {
    Write-Section 'HP Driver Analysis and Filtered Installation'

    $policyName = if ($script:InstallAllUpdates) { 'ALL updates permitted (-All)' } elseif ($script:InstallBiosFirmware) { 'BIOS/Firmware permitted (-IncludeBIOS)' } else { 'Safe unattended drivers only (default)' }
    Write-Log ("HP update policy: {0}" -f $policyName) 'INFO'
    Write-Log ("BIOS/Firmware allowed: {0}; Storage/Chipset/Controller allowed: {1}; Software requested: {2}" -f $script:InstallBiosFirmware, $script:InstallAllUpdates, ([bool]$IncludeSoftware)) 'INFO'
    Add-YamlAction ("HP update policy: {0}" -f $policyName)
    Add-YamlAction ("BIOS/Firmware allowed: {0}; Storage/Chipset/Controller allowed: {1}; Software requested: {2}" -f $script:InstallBiosFirmware, $script:InstallAllUpdates, ([bool]$IncludeSoftware))

    $hpInfo = Get-HPSystemModelInfo

    $hpiaExe = Ensure-HPIAAvailable

    $hpiaReportRoot = Join-Path $YamlLogFolder 'HPIA'
    $hpiaRunStamp = $script:StartTime.ToString('yyyy-MM-dd_HHmmss')
    $hpiaReportFolder = Join-Path $hpiaReportRoot ("{0}_{1}" -f $script:ComputerName, $hpiaRunStamp)
    $hpiaDownloadFolder = Join-Path $WorkingRoot 'HPIADownloads'
    $hpiaExtractFolder = Join-Path $WorkingRoot 'HPIAExtracted'
    $hpiaSPListPath = Join-Path $WorkingRoot 'HPIA-Filtered-Updates.splist'

    Ensure-Folder -Path $hpiaReportFolder
    Add-YamlAction ("HPIA per-run report folder: {0}" -f $hpiaReportFolder)
    Write-Log ("HPIA reports for this run will be isolated in: {0}" -f $hpiaReportFolder) 'INFO'
    Ensure-Folder -Path $hpiaDownloadFolder
    Ensure-Folder -Path $hpiaExtractFolder
    Ensure-Folder -Path 'C:\Temp'

    # HPIA is more reliable under Task Scheduler/SYSTEM when TEMP/TMP are local and TLS 1.2 is forced.
    $env:TEMP = 'C:\Temp'
    $env:TMP  = 'C:\Temp'

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Log 'TLS 1.2 enabled for HP Image Assistant network operations.' 'INFO'
        Add-YamlAction 'TLS 1.2 enabled for HPIA network operations.'
    }
    catch {
        Write-Log ("Unable to force TLS 1.2 before HPIA run: {0}" -f $_.Exception.Message) 'WARN'
        Add-YamlAction ("Unable to force TLS 1.2 before HPIA run: {0}" -f $_.Exception.Message)
    }

    # Safer unattended HPIA workflow:
    # 1. Run /Action:List first to generate recommendations only.
    # 2. Parse the HPIA report and create a filtered SPList.
    # 3. Install only the filtered SPList.
    #
    # Blocked unattended families include BIOS, Firmware, Storage, Chipset,
    # Intel RST, Intel VMD, NVMe, RAID/AHCI/SATA/controller, MEI/Management Engine,
    # and Thunderbolt because those can affect boot or storage-controller behavior.
    Write-Log 'Running HP Image Assistant recommendation/list pass only. No drivers will be installed in this step.' 'INFO'
    Add-YamlAction 'Running HPIA /Action:List first so recommendations can be filtered before install.'

    # Analyze all categories so BIOS/Firmware availability is always inventoried.
    # The SPList filter below still blocks BIOS/Firmware from unattended install
    # unless -IncludeBIOS or -All is explicitly used.
    $hpiaCategory = 'All'

    $hpiaListArgs = @(
        '/Operation:Analyze',
        '/Action:List',
        ("/Category:{0}" -f $hpiaCategory),
        '/Selection:All',
        '/Silent',
        '/Noninteractive',
        '/Debug',
        "/ReportFolder:`"$hpiaReportFolder`"",
        "/SoftpaqDownloadFolder:`"$hpiaDownloadFolder`"",
        "/SoftpaqExtractFolder:`"$hpiaExtractFolder`""
    )

    Write-Log ("HPIA list command: {0} {1}" -f $hpiaExe, ($hpiaListArgs -join ' ')) 'INFO'
    Add-YamlAction ("HPIA list command: {0} {1}" -f $hpiaExe, ($hpiaListArgs -join ' '))

    Write-Progress -Activity 'HP Image Assistant' -Status ("Listing recommended drivers for {0}" -f $hpInfo.Model) -PercentComplete 25
    $hpiaListProc = Start-Process -FilePath $hpiaExe -ArgumentList ($hpiaListArgs -join ' ') -Wait -PassThru -NoNewWindow
    $listExitCode = [int]$hpiaListProc.ExitCode
    $script:HPIAListExitCode = $listExitCode
    $listStatus = Get-HpiaExitStatus -ExitCode $listExitCode
    Write-Progress -Activity 'HP Image Assistant' -Completed

    Write-Log ("HP Image Assistant list pass completed with exit code {0} ({1})." -f $listExitCode, $listStatus) 'INFO'
    Add-YamlAction ("HPIA list pass completed with exit code {0} ({1})." -f $listExitCode, $listStatus)

    $reportFiles = @(Get-ChildItem -Path $hpiaReportFolder -File -Recurse -ErrorAction SilentlyContinue)
    foreach ($report in $reportFiles) {
        Add-YamlAction ("HPIA report generated: {0}" -f $report.FullName)
    }

    if ($reportFiles.Count -eq 0 -and $listExitCode -notin @(0,256,257,3010,3011,4096)) {
        throw "HPIA list pass failed or generated no reports. Exit code: $listExitCode ($listStatus). Review $hpiaReportFolder."
    }

    $selectedSoftPaqs = @(New-HpiaDriverSPList -ReportFolder $hpiaReportFolder -SPListPath $hpiaSPListPath -NotOlderThan $script:StartTime)

    if ($selectedSoftPaqs.Count -eq 0) {
        Write-Log 'No HP SoftPaqs were selected for installation. See the YAML driver records and actions for every parser and filtering decision.' 'INFO'
        Add-YamlAction 'No HP SoftPaqs were selected for installation. See driver records for complete parser and filtering decisions.'
        return
    }

    Write-Log ("Installing selected HP SoftPaq SPList. Count: {0}" -f $selectedSoftPaqs.Count) 'INFO'
    Add-YamlAction ("Installing selected HP SoftPaq SPList: {0}" -f $hpiaSPListPath)

    $hpiaInstallArgs = @(
        '/Operation:Analyze',
        '/Action:Install',
        ("/Category:{0}" -f $hpiaCategory),
        '/Selection:All',
        "/SPList:`"$hpiaSPListPath`"",
        '/Silent',
        '/Noninteractive',
        '/AutoCleanup',
        '/Debug',
        "/ReportFolder:`"$hpiaReportFolder`"",
        "/SoftpaqDownloadFolder:`"$hpiaDownloadFolder`"",
        "/SoftpaqExtractFolder:`"$hpiaExtractFolder`""
    )

    Write-Log ("HPIA filtered SPList install command: {0} {1}" -f $hpiaExe, ($hpiaInstallArgs -join ' ')) 'INFO'
    Add-YamlAction ("HPIA filtered SPList install command: {0} {1}" -f $hpiaExe, ($hpiaInstallArgs -join ' '))

    Write-Progress -Activity 'HP Image Assistant' -Status 'Installing filtered safe driver SoftPaqs' -PercentComplete 75
    $hpiaInstallProc = Start-Process -FilePath $hpiaExe -ArgumentList ($hpiaInstallArgs -join ' ') -Wait -PassThru -NoNewWindow
    $installExitCode = [int]$hpiaInstallProc.ExitCode
    $script:HPIAInstallExitCode = $installExitCode
    $installStatus = Get-HpiaExitStatus -ExitCode $installExitCode
    Write-Progress -Activity 'HP Image Assistant' -Completed

    Write-Log ("HP Image Assistant filtered SPList install completed with exit code {0} ({1})." -f $installExitCode, $installStatus) 'INFO'
    Add-YamlAction ("HPIA filtered SPList install completed with exit code {0} ({1})." -f $installExitCode, $installStatus)

    Invoke-HpiaPostInstallVerification `
        -HpiaExe $hpiaExe `
        -SelectedSoftPaqs @($selectedSoftPaqs) `
        -InstallExitCode $installExitCode

    $downloadedFiles = @(Get-ChildItem -Path $hpiaDownloadFolder -File -Recurse -ErrorAction SilentlyContinue)
    foreach ($file in $downloadedFiles) {
        Add-DriverResult -Vendor 'HP' -Name $file.Name -Id $null -Category 'Driver' -Status 'Detected' -Message ("Downloaded/processed by filtered HPIA SPList: {0}" -f $file.FullName)
    }

    switch ($installExitCode) {
        0 {
            Write-Log 'HPIA filtered SPList install completed successfully.' 'OK'
            Add-YamlAction 'HPIA filtered SPList install completed successfully.'
            return
        }
        256 {
            Write-Log 'HPIA completed successfully. No applicable filtered driver recommendations were found or no action was required.' 'OK'
            Add-YamlAction 'HPIA completed successfully with no applicable filtered driver recommendations or no action required.'
            return
        }
        257 {
            Write-Log 'HPIA completed and reported filtered driver actions.' 'OK'
            Add-YamlAction 'HPIA completed and reported filtered driver actions.'
            return
        }
        3010 {
            Write-Log 'HPIA filtered SPList install completed successfully. Reboot required.' 'WARN'
            Add-YamlAction 'HPIA filtered SPList install completed successfully and indicated reboot required.'
            return
        }
        3011 {
            Write-Log 'One or more filtered HPIA items were not auto-installable and were skipped.' 'WARN'
            Add-YamlAction 'One or more filtered HPIA items were not auto-installable and were skipped.'
            return
        }
        3020 {
            Write-Log 'HPIA reported one or more installation failures. Failed update details were captured in telemetry.' 'WARN'
            Add-YamlAction 'HPIA returned 3020; failed installation details captured.'
            return
        }
        4096 {
            Write-Log 'HPIA completed but did not find applicable filtered driver updates for this platform.' 'OK'
            Add-YamlAction 'HPIA completed but did not find applicable filtered driver updates for this platform.'
            return
        }
        8193 {
            Write-Log 'HPIA filtered install returned 8193. Checking whether reports/logs were generated before failing the run.' 'WARN'
            Add-YamlAction 'HPIA filtered install returned 8193; checking for reports/logs before hard failure.'
            $generatedReports = @(Get-ChildItem -Path $hpiaReportFolder -File -Recurse -ErrorAction SilentlyContinue)
            if ($generatedReports.Count -gt 0) {
                Write-Log ("HPIA generated {0} report/log file(s) despite exit code 8193. Continuing so the scheduled workflow does not hard fail." -f $generatedReports.Count) 'WARN'
                Add-YamlAction ("HPIA generated {0} report/log file(s) despite exit code 8193. Continuing without hard failure." -f $generatedReports.Count)
                return
            }
            throw "HPIA failed with exit code 8193 and produced no report/log files in $hpiaReportFolder."
        }
        default {
            throw "HP Image Assistant filtered SPList install failed or returned an unexpected exit code: $installExitCode ($installStatus). Review reports in $hpiaReportFolder."
        }
    }
}

# -----------------------------
# Dell support
# -----------------------------
function Get-HpManagementDriverPackages {
    [CmdletBinding()]
    param()

    $output = @(& pnputil.exe /enum-drivers 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) {
        throw "pnputil /enum-drivers failed with exit code $LASTEXITCODE."
    }

    $publishedName = $null
    $originalName = $null
    $providerName = $null
    $className = $null
    # Do not name this variable $matches. PowerShell variable names are
    # case-insensitive and every -match operation replaces automatic $Matches.
    $packageMatches = New-Object System.Collections.Generic.List[object]

    foreach ($line in @($output + '')) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($originalName -and $originalName -match '^(?i:hp(?:analytics|customcap|sfu|svcsscan).*\.inf|hpsfuservice\.inf)$') {
                $packageMatches.Add([pscustomobject]@{
                    PublishedName = $publishedName
                    OriginalName  = $originalName
                    ProviderName  = $providerName
                    ClassName     = $className
                }) | Out-Null
            }
            $publishedName = $null
            $originalName = $null
            $providerName = $null
            $className = $null
            continue
        }

        if ($line -match '^\s*Published Name\s*:\s*(.+?)\s*$') { $publishedName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Original Name\s*:\s*(.+?)\s*$') { $originalName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Provider Name\s*:\s*(.+?)\s*$') { $providerName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Class Name\s*:\s*(.+?)\s*$') { $className = $Matches[1].Trim() }
    }

    return @($packageMatches | Where-Object {
        $_.PublishedName -match '^oem\d+\.inf$' -and $_.ProviderName -match '^(?i:HP|Hewlett-Packard)'
    })
}

function Invoke-HpDellCommandUpdateCleanup {
    Write-Section 'HP cleanup of Dell Command Update'
    try {
        $root = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
        $wowRoot = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
        $found = $false
        foreach ($view in @($root, $wowRoot)) {
            if (-not (Test-Path -LiteralPath $view -ErrorAction Stop)) { continue }
            foreach ($key in Get-ChildItem -LiteralPath $view -ErrorAction Stop) {
                $name = [string]$key.GetValue('DisplayName')
                if ($name.Trim() -notmatch '^Dell Command\s*\|?\s*Update(?: for Windows Universal)?$') { continue }
                $found = $true
                $code = $key.PSChildName
                if ($key.GetValue('WindowsInstaller') -ne 1 -or $code -notmatch '^\{[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}\}$') {
                    Add-RunFailure "Found $name without a registered MSI product code. Review manually."
                    continue
                }
                Write-Log "Removing $name ($code) from this HP computer." 'INFO'
                $process = Start-Process -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList @('/x', $code, '/qn', '/norestart') -Wait -PassThru -ErrorAction Stop
                if ($process.ExitCode -in @(3010,1641)) {
                    Write-Log "$name uninstall reported a reboot requirement (exit $($process.ExitCode)). Verify after restart." 'WARN'
                    Add-YamlAction "$name uninstall requires reboot."
                }
                elseif ($process.ExitCode -notin @(0,1605,1614) -or (Test-Path -LiteralPath $key.PSPath -ErrorAction Stop)) {
                    Add-RunFailure "$name removal was not verified (MSI exit $($process.ExitCode))."
                }
                else {
                    Write-Log "Verified removal of $name ($code)." 'OK'
                    Add-YamlAction "Verified removal of $name ($code)."
                }
            }
        }
        if (-not $found) { Write-Log 'Dell Command Update is absent from the uninstall registry.' 'INFO' }
    }
    catch {
        Add-RunFailure "Dell Command Update cleanup failed: $($_.Exception.Message)"
    }
}

function Invoke-DellHpSoftwareCleanup {
    [CmdletBinding()]
    param()

    Write-Section 'Dell Vendor-Mismatch Cleanup'

    try {
        $manufacturer = Get-SystemManufacturer
        if ($manufacturer -notmatch '(?i)Dell') {
            $script:DellHpCleanup.Status = 'SkippedNotDell'
            $script:DellHpCleanup.Message = "Cleanup skipped because manufacturer is '$manufacturer'."
            Write-Log $script:DellHpCleanup.Message 'INFO'
            return
        }

        $cleanupErrors = New-Object System.Collections.Generic.List[string]
        $appNames = '(?i)^HP\s+(Support Assistant|Support Solutions Framework|Notifications|Documentation|Privacy Settings|Connection Optimizer|Analytics|Insights|Touchpoint Analytics|PC Hardware Diagnostics|Image Assistant|Wolf Security)|^HP SFU'
        $peripheralExclusion = '(?i)print|printer|scan|scanner|imaging|plotter|monitor|display|keyboard|mouse|webcam|camera'

        Write-Log 'Checking installed applications for HP management/support software.' 'INFO'
        $uninstallRoots = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        )
        $apps = @(Get-ItemProperty -Path $uninstallRoots -ErrorAction SilentlyContinue | Where-Object {
            $displayName = if ($_.PSObject.Properties.Name -contains 'DisplayName') { [string]$_.DisplayName } else { '' }
            -not [string]::IsNullOrWhiteSpace($displayName) -and
            $displayName -match $appNames -and
            $displayName -notmatch $peripheralExclusion
        } | Sort-Object @{ Expression = {
            if ($_.PSObject.Properties.Name -contains 'DisplayName') { [string]$_.DisplayName } else { '' }
        } } -Unique)

        foreach ($app in $apps) {
            try {
                $displayName = if ($app.PSObject.Properties.Name -contains 'DisplayName') { [string]$app.DisplayName } else { '(unnamed HP application)' }
                $uninstall = $null
                if ($app.PSObject.Properties.Name -contains 'QuietUninstallString') {
                    $uninstall = [string]$app.QuietUninstallString
                }
                if ([string]::IsNullOrWhiteSpace($uninstall) -and $app.PSObject.Properties.Name -contains 'UninstallString') {
                    $uninstall = [string]$app.UninstallString
                }
                if ([string]::IsNullOrWhiteSpace($uninstall)) { throw 'No uninstall command is registered.' }

                Write-Log ("Uninstalling HP application: {0}" -f $displayName) 'INFO'
                if ($uninstall -match '(?i)msiexec(?:\.exe)?\s+.*?(\{[0-9A-F-]+\})') {
                    $process = Start-Process msiexec.exe -ArgumentList @('/x', $Matches[1], '/qn', '/norestart') -Wait -PassThru -WindowStyle Hidden
                }
                else {
                    $match = [regex]::Match($uninstall, '^\s*"([^"]+)"\s*(.*)$')
                    if ($match.Success) { $exe = $match.Groups[1].Value; $arguments = $match.Groups[2].Value }
                    else { $parts = $uninstall -split '\s+', 2; $exe = $parts[0]; $arguments = if ($parts.Count -gt 1) { $parts[1] } else { '' } }
                    if ($arguments -notmatch '(?i)(/quiet|/qn|/silent|/s\b)') { $arguments = ($arguments + ' /quiet /norestart').Trim() }
                    $process = Start-Process -FilePath $exe -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
                }
                if ($process.ExitCode -notin @(0, 1605, 1614, 1641, 3010)) { throw "Uninstaller exit code=$($process.ExitCode)." }
                $script:DellHpCleanup.ApplicationsRemoved += $displayName
                if ($process.ExitCode -in @(1641,3010)) { $script:DellHpCleanup.RebootRequired = $true }
            }
            catch {
                $cleanupErrors.Add(("Application {0}: {1}" -f $displayName, $_.Exception.Message)) | Out-Null
            }
        }

        Write-Log 'Checking installed and provisioned Microsoft Store packages for HP management/support software.' 'INFO'
        $appxNamePattern = '(?i)HP.*(Support|Privacy|Analytics|Insights|Touchpoint|ConnectionOptimizer|WolfSecurity|HardwareDiagnostics|SystemInformation)'
        $appxPackages = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
            (($_.Name + ' ' + $_.PackageFullName) -match $appxNamePattern) -and
            (($_.Name + ' ' + $_.PackageFullName) -notmatch $peripheralExclusion)
        } | Sort-Object PackageFullName -Unique)
        foreach ($appx in $appxPackages) {
            try {
                Remove-AppxPackage -Package $appx.PackageFullName -AllUsers -ErrorAction Stop
                $script:DellHpCleanup.AppxPackagesRemoved += [string]$appx.Name
            }
            catch { $cleanupErrors.Add(("Appx {0}: {1}" -f $appx.Name, $_.Exception.Message)) | Out-Null }
        }

        $provisionedPackages = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object {
            (($_.DisplayName + ' ' + $_.PackageName) -match $appxNamePattern) -and
            (($_.DisplayName + ' ' + $_.PackageName) -notmatch $peripheralExclusion)
        })
        foreach ($package in $provisionedPackages) {
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -AllUsers -ErrorAction Stop | Out-Null
                if ($script:DellHpCleanup.AppxPackagesRemoved -notcontains [string]$package.DisplayName) {
                    $script:DellHpCleanup.AppxPackagesRemoved += [string]$package.DisplayName
                }
            }
            catch { $cleanupErrors.Add(("Provisioned Appx {0}: {1}" -f $package.DisplayName, $_.Exception.Message)) | Out-Null }
        }

        Write-Log 'Checking HP management scheduled tasks.' 'INFO'
        $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
            $author = if ($_.PSObject.Properties.Name -contains 'Author') { [string]$_.Author } else { '' }
            $taskText = ([string]$_.TaskName + ' ' + [string]$_.TaskPath + ' ' + $author)
            ($taskText -match '(?i)\bHP\b|Hewlett-Packard') -and ($taskText -notmatch $peripheralExclusion)
        })
        foreach ($task in $tasks) {
            try {
                Unregister-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -Confirm:$false -ErrorAction Stop
                $script:DellHpCleanup.TasksRemoved += ($task.TaskPath + $task.TaskName)
            }
            catch { $cleanupErrors.Add(("Task {0}{1}: {2}" -f $task.TaskPath, $task.TaskName, $_.Exception.Message)) | Out-Null }
        }

        Write-Log 'Checking HP management services.' 'INFO'
        $services = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object {
            (($_.Name + ' ' + $_.DisplayName + ' ' + $_.PathName) -match '(?i)HpSfu|HP Support|HP Analytics|HP Insights|HP Touchpoint|HP Connection Optimizer|HPSupportSolutions|HP Wolf') -and
            (($_.Name + ' ' + $_.DisplayName + ' ' + $_.PathName) -notmatch $peripheralExclusion)
        })
        foreach ($service in $services) {
            try {
                Set-Service -Name $service.Name -StartupType Disabled -ErrorAction SilentlyContinue
                Stop-Service -Name $service.Name -Force -ErrorAction SilentlyContinue
                & sc.exe delete $service.Name | Out-Null
                if ($LASTEXITCODE -notin @(0,1060,1072)) { throw "sc.exe exit code=$LASTEXITCODE." }
                $script:DellHpCleanup.ServicesRemoved += [string]$service.Name
                $script:DellHpCleanup.RebootRequired = $true
            }
            catch { $cleanupErrors.Add(("Service {0}: {1}" -f $service.Name, $_.Exception.Message)) | Out-Null }
        }

        $packages = @(Get-HpManagementDriverPackages)
        $activeInfNames = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object {
            $_.InfName
        } | ForEach-Object { ([string]$_.InfName).ToLowerInvariant() } | Sort-Object -Unique)

        $backupBase = Join-Path 'C:\ProgramData\Example\DriverBackups\HP-Management' (Get-Date -Format 'yyyyMMdd-HHmmss')
        $script:DellHpCleanup.BackupRoot = $backupBase
        foreach ($package in $packages) {
            if ($activeInfNames -contains $package.PublishedName.ToLowerInvariant()) {
                $script:DellHpCleanup.DriverPackagesSkipped += ("{0} (active device association)" -f $package.PublishedName)
                Write-Log ("Preserving HP driver package {0}; Windows reports an active device association." -f $package.PublishedName) 'INFO'
                continue
            }

            $backupRoot = Join-Path $backupBase $package.PublishedName
            Ensure-Folder -Path $backupRoot

            Write-Log ("Exporting {0} to {1} before removal." -f $package.PublishedName, $backupRoot) 'INFO'
            & pnputil.exe /export-driver $package.PublishedName $backupRoot | ForEach-Object {
                if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
            }
            if ($LASTEXITCODE -ne 0) {
                $cleanupErrors.Add(("Driver {0}: export failed with pnputil exit code {1}; removal skipped." -f $package.PublishedName, $LASTEXITCODE)) | Out-Null
                continue
            }

            Write-Log ("Removing orphaned HP management package {0} ({1}) from this Dell system." -f $package.PublishedName, $package.OriginalName) 'INFO'
            & pnputil.exe /delete-driver $package.PublishedName /uninstall | ForEach-Object {
                if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
            }
            $removeExitCode = $LASTEXITCODE

            if ($removeExitCode -ne 0) {
                Write-Log ("Normal removal returned exit code {0}; retrying with /force after vendor and device safety checks." -f $removeExitCode) 'WARN'
                & pnputil.exe /delete-driver $package.PublishedName /uninstall /force | ForEach-Object {
                    if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
                }
                $removeExitCode = $LASTEXITCODE
            }

            if ($removeExitCode -ne 0) {
                $cleanupErrors.Add(("Driver {0}: pnputil removal exit code {1}." -f $package.PublishedName, $removeExitCode)) | Out-Null
                continue
            }
            $script:DellHpCleanup.DriverPackagesRemoved += [string]$package.PublishedName
            $script:DellHpCleanup.RebootRequired = $true
        }

        $removedCount = @($script:DellHpCleanup.ApplicationsRemoved).Count + @($script:DellHpCleanup.AppxPackagesRemoved).Count + @($script:DellHpCleanup.ServicesRemoved).Count + @($script:DellHpCleanup.TasksRemoved).Count + @($script:DellHpCleanup.DriverPackagesRemoved).Count
        if ($cleanupErrors.Count -gt 0) {
            $script:DellHpCleanup.Status = 'CompletedWithWarnings'
            $script:DellHpCleanup.Message = "Removed $removedCount HP management item(s); $($cleanupErrors.Count) item(s) require review. Dell maintenance will continue."
            foreach ($cleanupError in $cleanupErrors) { Write-Log $cleanupError 'WARN'; Add-YamlAction $cleanupError }
            Add-RunFailure ("Dell HP software cleanup completed with {0} warning(s)." -f $cleanupErrors.Count)
        }
        elseif ($removedCount -eq 0) {
            $script:DellHpCleanup.Status = 'AlreadyClean'
            $script:DellHpCleanup.Message = 'No removable HP management/support software was found on this Dell system.'
        }
        else {
            $script:DellHpCleanup.Status = 'Removed'
            $script:DellHpCleanup.Message = "Removed $removedCount HP management item(s) from this Dell system."
        }
        Write-Log $script:DellHpCleanup.Message $(if ($cleanupErrors.Count -gt 0) { 'WARN' } else { 'OK' })
        Add-YamlAction $script:DellHpCleanup.Message
    }
    catch {
        $script:DellHpCleanup.Status = 'Failed'
        $script:DellHpCleanup.Message = $_.Exception.Message
        Write-Log ("Dell HP software cleanup failed and remaining maintenance will continue: {0}" -f $_.Exception.Message) 'WARN'
        Add-YamlAction ("Dell HP software cleanup failed: {0}" -f $_.Exception.Message)
        Add-RunFailure ("Dell HP software cleanup: {0}" -f $_.Exception.Message)
    }
}

function Wait-ForFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$TimeoutSeconds = 30
    )

    $start = Get-Date
    while (-not (Test-Path -LiteralPath $Path)) {
        Start-Sleep -Seconds 1
        if (((Get-Date) - $start).TotalSeconds -ge $TimeoutSeconds) {
            return $false
        }
    }
    return $true
}

function Get-DcuReportXmlSafely {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$RetryCount = 5,
        [int]$RetryDelaySeconds = 2
    )

    if (-not (Wait-ForFile -Path $Path -TimeoutSeconds 20)) {
        throw "Dell DCU report file was not found: $Path"
    }

    Start-Sleep -Seconds 3

    $resolvedReportPath = $Path
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $reportFile = $null
        for ($reportAttempt = 1; $reportAttempt -le $RetryCount; $reportAttempt++) {
            $reportFile = Get-ChildItem -LiteralPath $Path -Filter '*.xml' -File -Recurse -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
            if ($reportFile) { break }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
        if (-not $reportFile) {
            throw "Dell DCU did not create an XML report inside: $Path"
        }
        $resolvedReportPath = $reportFile.FullName
        Write-Log ("Dell DCU XML report detected: {0}" -f $resolvedReportPath) 'INFO'
    }

    for ($i = 1; $i -le $RetryCount; $i++) {
        try {
            $fs = [System.IO.File]::Open($resolvedReportPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                $sr = New-Object System.IO.StreamReader($fs)
                try {
                    $content = $sr.ReadToEnd()
                }
                finally {
                    $sr.Dispose()
                }
            }
            finally {
                $fs.Dispose()
            }

            $xml = New-Object System.Xml.XmlDocument
            $xml.LoadXml($content)
            return $xml
        }
        catch {
            if ($i -eq $RetryCount) {
                throw
            }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }
}

function Get-DellNodeText {
    param(
        [Parameter(Mandatory)][System.Xml.XmlNode]$Node,
        [Parameter(Mandatory)][string[]]$Names
    )

    foreach ($name in $Names) {
        try {
            $xpath = './/*[local-name()="' + $name + '"]'
            $child = @($Node.ChildNodes | Where-Object { $_.LocalName -ieq $name } | Select-Object -First 1)[0]; if (!$child) { $child = $Node.SelectSingleNode($xpath) }
            if ($child -and -not [string]::IsNullOrWhiteSpace($child.InnerText)) {
                return $child.InnerText.Trim()
            }
        }
        catch {}
    }

    return $null
}

# Console driver version evidence v1
function Get-DellReportItems {
    param([Parameter(Mandatory)][xml]$Xml)

    $items = @()
    try {
        $xpath = '//*[local-name()="Update" or local-name()="Package" or local-name()="SoftwareComponent" or local-name()="component" or local-name()="Device"]'
        $nodes = $Xml.SelectNodes("//*[translate(local-name(), 'UPDATE', 'update')='update']"); if (!$nodes.Count) { $nodes = $Xml.SelectNodes($xpath) }
        foreach ($node in $nodes) {
            $name = Get-DellNodeText -Node $node -Names @('Name','Title','PackageName')
            $version = Get-DellNodeText -Node $node -Names @('Version','PackageVersion')
            $category = Get-DellNodeText -Node $node -Names @('Category','Type')
            $id = Get-DellNodeText -Node $node -Names @('Id','PackageId','ReleaseId')

            if ($name -or $id) {
                $items += [pscustomobject]@{
                    Id       = $id
                    Name     = $name
                    Version  = $version
                    CurrentVersion = Get-DellNodeText -Node $node -Names @('InstalledVersion','CurrentVersion')
                    UpdateKind = Get-UpdateKind -Category (Get-DellNodeText -Node $node -Names @('Type','Category')) -Name $name
                    Category = $category
                }
            }
        }
    }
    catch {}

    return @($items)
}

function Get-DellDCUService {
    $candidateNames = @(
        'DellClientManagementService',
        'DellCommandUpdate',
        'DellUpdateService'
    )

    foreach ($name in $candidateNames) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($svc) { return $svc }
    }

    $svc = Get-Service -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match 'Dell.*Client.*Management|Dell.*Command.*Update' } |
        Select-Object -First 1

    return $svc
}

function Ensure-DellDCUService {
    param(
        [int]$TimeoutSeconds = 30
    )

    Write-Log 'Validating Dell Client Management Service...' 'INFO'
    Add-YamlAction 'Validating Dell Client Management Service.'

    $service = Get-DellDCUService
    if (-not $service) {
        throw 'Dell Client Management Service was not found. Dell Command | Update may need to be repaired or reinstalled.'
    }

    Write-Log ("Dell service detected: {0} ({1})" -f $service.DisplayName, $service.Name) 'OK'

    try {
        $wmiService = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $service.Name) -ErrorAction Stop
        if ($wmiService.StartMode -eq 'Disabled') {
            Write-Log 'Dell service startup type is Disabled. Setting it to Manual.' 'WARN'
            Set-Service -Name $service.Name -StartupType Manual -ErrorAction Stop
        }
    }
    catch {
        Write-Log ("Could not validate/set Dell service startup type: {0}" -f $_.Exception.Message) 'WARN'
    }

    $service.Refresh()
    if ($service.Status -ne 'Running') {
        Write-Log 'Starting Dell Client Management Service...' 'INFO'
        try {
            Start-Service -Name $service.Name -ErrorAction Stop
        }
        catch {
            Write-Log ("Start-Service failed. Attempting sc.exe recovery start. Error: {0}" -f $_.Exception.Message) 'WARN'
            & sc.exe start $service.Name | Out-Null
        }
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    do {
        Start-Sleep -Seconds 2
        $service = Get-Service -Name $service.Name -ErrorAction SilentlyContinue
        if ($service -and $service.Status -eq 'Running') {
            Write-Log 'Dell Client Management Service is running.' 'OK'
            Add-YamlAction 'Dell Client Management Service is running.'
            return $true
        }
    } while ((Get-Date) -lt $deadline)

    throw 'Dell Client Management Service did not reach the Running state before timeout.'
}

function Invoke-DellDCUCommandWithRetry {
    param(
        [Parameter(Mandatory)][string]$DcuCli,
        [Parameter(Mandatory)][string]$Arguments,
        [Parameter(Mandatory)][string]$OperationName,
        [int[]]$AcceptableExitCodes = @(0),
        [int]$MaxAttempts = 2
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        Write-Log ("Dell DCU {0} attempt {1} of {2}..." -f $OperationName, $attempt, $MaxAttempts) 'INFO'
        Add-YamlAction ("Dell DCU {0} attempt {1} of {2}." -f $OperationName, $attempt, $MaxAttempts)

        $proc = Start-Process -FilePath $DcuCli -ArgumentList $Arguments -Wait -PassThru -NoNewWindow
        $exitCode = [int]$proc.ExitCode
        Write-Log ("Dell DCU {0} exit code: {1}" -f $OperationName, $exitCode) 'INFO'

        if ($AcceptableExitCodes -contains $exitCode) {
            return $proc
        }

        if ($exitCode -eq 3000) {
            Write-Log 'Dell DCU returned 3000, which normally indicates the Dell Client Management Service stopped or crashed.' 'WARN'
            Add-YamlAction 'Dell DCU returned 3000; attempting Dell service recovery before retry.'
        }
        else {
            Write-Log ("Dell DCU {0} returned non-success exit code {1}." -f $OperationName, $exitCode) 'WARN'
        }

        if ($attempt -lt $MaxAttempts) {
            Ensure-DellDCUService | Out-Null
            Start-Sleep -Seconds 5
            continue
        }

        throw "Dell DCU $OperationName failed after $MaxAttempts attempt(s). Last exit code: $exitCode"
    }
}


function Test-DotNetDesktopRuntime8 {
    [CmdletBinding()]
    param([version]$MinimumVersion = [version]'8.0.25')

    $dotnetExe = Join-Path $env:ProgramFiles 'dotnet\dotnet.exe'
    if (-not (Test-Path -LiteralPath $dotnetExe)) { return $false }
    try {
        foreach ($line in @(& $dotnetExe --list-runtimes 2>$null)) {
            if ($line -match '^Microsoft\.WindowsDesktop\.App\s+(?<Version>\d+\.\d+\.\d+)\s+') {
                try { if ([version]$Matches.Version -ge $MinimumVersion) { return $true } } catch {}
            }
        }
    } catch { Write-Log ("Unable to query installed .NET desktop runtimes: {0}" -f $_.Exception.Message) 'WARN' }
    return $false
}

function Invoke-InstallerAndValidateExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][string]$DisplayName,
        [int[]]$SuccessExitCodes = @(0, 3010, 1641)
    )
    $process = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -Wait -PassThru -NoNewWindow
    Write-Log ("{0} installer exit code: {1}" -f $DisplayName, $process.ExitCode) 'INFO'
    if ($process.ExitCode -notin $SuccessExitCodes) { throw ("{0} installation failed with exit code {1}." -f $DisplayName, $process.ExitCode) }
    if ($process.ExitCode -in @(3010,1641)) { Add-YamlAction ("{0} installed; restart required." -f $DisplayName) }
    else { Add-YamlAction ("{0} installed successfully." -f $DisplayName) }
}

function Save-InternetFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][uri]$Uri,
        [Parameter(Mandatory)][string]$DestinationPath,
        [Parameter(Mandatory)][string]$DisplayName
    )
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    if (Test-Path -LiteralPath $DestinationPath) { Remove-Item -LiteralPath $DestinationPath -Force -ErrorAction SilentlyContinue }
    try { Start-BitsTransfer -Source $Uri.AbsoluteUri -Destination $DestinationPath -ErrorAction Stop }
    catch { Invoke-WebRequest -Uri $Uri.AbsoluteUri -OutFile $DestinationPath -UseBasicParsing -TimeoutSec 300 -ErrorAction Stop }
    if (-not (Test-Path -LiteralPath $DestinationPath) -or (Get-Item -LiteralPath $DestinationPath).Length -lt 1MB) {
        throw ("The downloaded {0} installer is missing or unexpectedly small." -f $DisplayName)
    }
}

function Ensure-DotNetDesktopRuntimeForDcu {
    [CmdletBinding()]
    param()

    if (Test-DotNetDesktopRuntime8 -MinimumVersion ([version]'8.0.25')) {
        Write-Log '.NET Desktop Runtime 8.0.25 or newer is already installed.' 'OK'
        return
    }

    $localInstaller = Join-Path $WorkingRoot 'windowsdesktop-runtime-8-win-x64.exe'
    if (Test-Path -LiteralPath $DotNetDesktopRuntimeSharePath) {
        Copy-Item -LiteralPath $DotNetDesktopRuntimeSharePath -Destination $localInstaller -Force -ErrorAction Stop
    } else {
        Write-Log 'The .NET share installer is unavailable; using the Microsoft Internet fallback.' 'WARN'
        Save-InternetFile -Uri ([uri]$DotNetDesktopRuntimeInternetUrl) -DestinationPath $localInstaller -DisplayName '.NET Desktop Runtime 8 x64'
    }

    Invoke-InstallerAndValidateExitCode -FilePath $localInstaller -ArgumentList @('/install','/quiet','/norestart') -DisplayName '.NET Desktop Runtime 8 x64'
    if (-not (Test-DotNetDesktopRuntime8 -MinimumVersion ([version]'8.0.25'))) {
        throw '.NET Desktop Runtime installation completed, but version 8.0.25 or newer was not detected.'
    }
}

function Ensure-DellCommandUpdateInstalled {
    [CmdletBinding()]
    param()

    $dcuCliPath = Join-Path ${env:ProgramFiles} 'Dell\CommandUpdate\dcu-cli.exe'
    if (Test-Path -LiteralPath $dcuCliPath) { return $dcuCliPath }

    Ensure-DotNetDesktopRuntimeForDcu
    if (Test-Path -LiteralPath $DellCommandUpdateSharePath) {
        $localDcuInstaller = Join-Path $WorkingRoot 'Dell-Command-Update-Windows-Universal-Application.exe'
        Copy-Item -LiteralPath $DellCommandUpdateSharePath -Destination $localDcuInstaller -Force -ErrorAction Stop
        Invoke-InstallerAndValidateExitCode -FilePath $localDcuInstaller -ArgumentList @('/s') -DisplayName 'Dell Command | Update'
    } else {
        Write-Log 'The Dell share installer is unavailable; using winget as the Internet fallback.' 'WARN'
        $winget = Get-Command -Name 'winget.exe' -ErrorAction SilentlyContinue
        if (-not $winget) { throw 'Dell Command | Update is not on the file share and winget.exe is unavailable.' }
        $wingetArgs = @('install','--id',$DellCommandUpdateWingetId,'--exact','--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity')
        $wingetProcess = Start-Process -FilePath $winget.Source -ArgumentList $wingetArgs -Wait -PassThru -NoNewWindow
        if ($wingetProcess.ExitCode -ne 0) { throw ("winget failed to install Dell Command | Update. Exit code: {0}" -f $wingetProcess.ExitCode) }
    }

    Start-Sleep -Seconds 3
    if (-not (Test-Path -LiteralPath $dcuCliPath)) { throw "Dell Command | Update installed, but dcu-cli.exe was not found: $dcuCliPath" }
    return $dcuCliPath
}

function Invoke-DellDriverUpdates {
    Write-Section 'Dell Command Update Workflow'

    $dcuCli = Ensure-DellCommandUpdateInstalled

    Write-Log ("Using Dell Command | Update CLI: {0}" -f $dcuCli) 'OK'
    Add-YamlAction 'Using Dell Command | Update CLI.'

    Ensure-DellDCUService | Out-Null

    $dcuScanLog  = Join-Path $WorkingRoot 'Dell-DCU-Scan.log'
    $dcuApplyLog = Join-Path $WorkingRoot 'Dell-DCU-Apply.log'
    $dcuReport   = Join-Path $WorkingRoot 'Dell-DCU-Report'
    Ensure-Folder -Path $dcuReport

    Write-Log 'Dell DCU Configure...' 'INFO'
    Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Configuring Dell Command Update' -PercentComplete 10
    $configureArgs = "/configure -silent -scheduleAuto -lockSettings=disable"
    $dellConfigureProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $configureArgs -OperationName 'Configure' -MaxAttempts 2
    $script:DellConfigureExitCode = [int]$dellConfigureProc.ExitCode

    Write-Log 'Dell DCU Scan...' 'INFO'
    Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Scanning for updates' -PercentComplete 35
    $dellUpdateTypes = if ($script:InstallAllUpdates) { 'bios,firmware,driver,application,others' } elseif ($script:InstallBiosFirmware) { 'bios,firmware,driver,application' } else { 'driver,application' }
    Write-Log ("Dell update types selected: {0}" -f $dellUpdateTypes) 'INFO'
    Add-YamlAction ("Dell update types selected: {0}" -f $dellUpdateTypes)

    $scanArgs = "/scan -silent -updateType=$( if ($script:InstallAllUpdates) { 'bios,firmware,driver,application,others' } else { 'bios,firmware,driver,application' } ) -outputLog=""$dcuScanLog"" -report=""$dcuReport"""
    $dellScanProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $scanArgs -OperationName 'Scan' -MaxAttempts 2 -AcceptableExitCodes @(0,500)
    $script:DellScanExitCode = [int]$dellScanProc.ExitCode
    if ($script:DellScanExitCode -ne 500) {
        Write-Log 'Waiting for Dell Command | Update to finish writing the report...' 'INFO'

        try {
            $xml = Get-DcuReportXmlSafely -Path $dcuReport
            # Force Object[] semantics because PowerShell unwraps a one-item function
            # result, and strict mode then rejects the scalar object's missing Count.
            $items = @(Get-DellReportItems -Xml $xml)

            if ($items.Count -gt 0) {
                Add-YamlAction ("Dell DCU report parsed successfully. Updates detected: {0}" -f $items.Count)

                $total = $items.Count
                $index = 0

                foreach ($item in $items) {
                    $index++
                    $percent = 35 + [math]::Floor(($index / $total) * 35)
                    $label = if ($item.Name) { $item.Name } elseif ($item.Id) { $item.Id } else { 'Dell update' }

                    Write-Progress -Activity 'Dell Driver Update Workflow' -Status ("Parsing report: {0}" -f $label) -PercentComplete $percent

                    if (-not $script:InstallBiosFirmware -and $item.UpdateKind -in @('BIOS','Firmware')) {
                        $script:SkippedList.Add($label) | Out-Null
                        Add-DriverResult -Vendor 'Dell' -Name $item.Name -Id $item.Id -Category $item.Category -Status 'Blocked' -CurrentVersion $item.CurrentVersion -AvailableVersion $item.Version -UpdateKind $item.UpdateKind -Message 'BIOS/Firmware update blocked by default script policy. Use -IncludeBIOS or -All to permit it.'
                        Write-Log ("Blocking Dell BIOS/Firmware update: {0}" -f $label) 'WARN'
                    }
                    else {
                        Add-DriverResult -Vendor 'Dell' -Name $item.Name -Id $item.Id -Category $item.Category -Status 'Detected' -CurrentVersion $item.CurrentVersion -AvailableVersion $item.Version -UpdateKind $item.UpdateKind -Message 'Detected and permitted by the selected update policy.'
                    }
                }
            }
            else {
                Add-YamlAction 'Dell DCU report parsed but returned no identifiable updates.'
            }
        }
        catch {
            Write-Log ("Failed to parse Dell DCU report: {0}" -f $_.Exception.Message) 'WARN'
            Add-YamlAction ("Failed to parse Dell DCU report: {0}" -f $_.Exception.Message)
        }

        Write-Log ("Dell DCU ApplyUpdates using update types: {0}" -f $dellUpdateTypes) 'INFO'
        Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Applying updates' -PercentComplete 85
        $applyArgs = "/applyUpdates -silent -updateType=$dellUpdateTypes -reboot=disable -outputLog=""$dcuApplyLog"""
        $dellApplyProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $applyArgs -OperationName 'ApplyUpdates' -MaxAttempts 2
        $script:DellApplyExitCode = [int]$dellApplyProc.ExitCode

    }

    Write-Log (("Dell DCU logs/report: {0} ; {1} ; {2}") -f $dcuScanLog, $dcuApplyLog, $dcuReport) 'OK'

    Write-Log 'Running Dell BIOS settings script from the central share...' 'INFO'
    $dellBiosScript='\\SERVER\DeploymentShare\Set-Dell-BIOS-Settings.ps1'
    if (Test-Path -LiteralPath $dellBiosScript) {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $dellBiosScript
        if ($LASTEXITCODE -eq 0) {
            Write-Log 'Dell BIOS settings script completed successfully.' 'OK'
        } else {
            Write-Log ("Dell BIOS settings script exited with code {0}." -f $LASTEXITCODE) 'WARN'
        }
    } else {
        Write-Log ("Dell BIOS settings script not found: {0}" -f $dellBiosScript) 'WARN'
    }

    Write-Progress -Activity 'Dell Driver Update Workflow' -Completed
}
# -----------------------------
# Elastic telemetry and hardware baseline
# -----------------------------
function Get-SafeCimInstance {
    param(
        [Parameter(Mandatory)][string]$ClassName,
        [string]$Namespace = 'root/cimv2',
        [string]$Filter
    )

    try {
        if ([string]::IsNullOrWhiteSpace($Filter)) {
            return @(Get-CimInstance -Namespace $Namespace -ClassName $ClassName -ErrorAction Stop)
        }
        return @(Get-CimInstance -Namespace $Namespace -ClassName $ClassName -Filter $Filter -ErrorAction Stop)
    }
    catch {
        Write-Log ("Unable to query CIM class {0}: {1}" -f $ClassName, $_.Exception.Message) 'WARN'
        return @()
    }
}

function Get-FileVersionSafe {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) { return $null }
    try { return (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.FileVersion }
    catch { return $null }
}

function Get-ChassisDescription {
    param([int[]]$Types)
    $map = @{
        3='Desktop';4='Low Profile Desktop';5='Pizza Box';6='Mini Tower';7='Tower';8='Portable';9='Laptop';10='Notebook';
        11='Hand Held';12='Docking Station';13='All in One';14='Sub Notebook';15='Space-Saving';16='Lunch Box';17='Main System Chassis';
        23='Rack Mount Chassis';24='Sealed-Case PC';30='Tablet';31='Convertible';32='Detachable';35='Mini PC';36='Stick PC'
    }
    foreach ($type in @($Types)) {
        if ($map.ContainsKey([int]$type)) { return $map[[int]$type] }
    }
    if (@($Types).Count -gt 0) { return "Unknown ($($Types -join ','))" }
    return 'Unknown'
}

function Get-HardwareInventory {
    $cs = @(Get-SafeCimInstance -ClassName 'Win32_ComputerSystem') | Select-Object -First 1
    $csp = @(Get-SafeCimInstance -ClassName 'Win32_ComputerSystemProduct') | Select-Object -First 1
    $bios = @(Get-SafeCimInstance -ClassName 'Win32_BIOS') | Select-Object -First 1
    $bb = @(Get-SafeCimInstance -ClassName 'Win32_BaseBoard') | Select-Object -First 1
    $enc = @(Get-SafeCimInstance -ClassName 'Win32_SystemEnclosure') | Select-Object -First 1
    $cpu = @(Get-SafeCimInstance -ClassName 'Win32_Processor') | Select-Object -First 1
    $os = @(Get-SafeCimInstance -ClassName 'Win32_OperatingSystem') | Select-Object -First 1

    $biosDate = $null
    if ($bios -and $bios.ReleaseDate) {
        try { $biosDate = ([datetime]$bios.ReleaseDate).ToString('o') } catch { $biosDate = [string]$bios.ReleaseDate }
    }

    $tpmPresent = $false
    $tpmReady = $false
    $tpmVersion = $null
    try {
        if (Get-Command Get-Tpm -ErrorAction SilentlyContinue) {
            $tpm = Get-Tpm -ErrorAction Stop
            $tpmPresent = [bool]$tpm.TpmPresent
            $tpmReady = [bool]$tpm.TpmReady
            if ($tpm.ManufacturerVersionFull20) { $tpmVersion = [string]$tpm.ManufacturerVersionFull20 }
            elseif ($tpm.ManufacturerVersion) { $tpmVersion = [string]$tpm.ManufacturerVersion }
        }
    }
    catch { Write-Log ("TPM inventory failed: {0}" -f $_.Exception.Message) 'WARN' }

    $ramGB = $null
    if ($cs -and $cs.TotalPhysicalMemory) { $ramGB = [math]::Round(([double]$cs.TotalPhysicalMemory / 1GB), 2) }

    return [pscustomobject][ordered]@{
        Manufacturer       = if ($cs) { [string]$cs.Manufacturer } else { $null }
        Model              = if ($cs) { [string]$cs.Model } else { $null }
        ProductNumber      = if ($csp) { [string]$csp.Version } else { $null }
        SerialNumber       = if ($bios) { [string]$bios.SerialNumber } elseif ($csp) { [string]$csp.IdentifyingNumber } else { $null }
        AssetTag           = if ($enc) { [string]$enc.SMBIOSAssetTag } else { $null }
        SystemSKU          = if ($cs -and $cs.PSObject.Properties.Name -contains 'SystemSKUNumber') { [string]$cs.SystemSKUNumber } else { $null }
        UUID               = if ($csp) { [string]$csp.UUID } else { $null }
        BaseBoardProduct   = if ($bb) { [string]$bb.Product } else { $null }
        BIOSVersion        = if ($bios) { [string]$bios.SMBIOSBIOSVersion } else { $null }
        BIOSReleaseDate    = $biosDate
        ChassisType        = if ($enc) { Get-ChassisDescription -Types @($enc.ChassisTypes) } else { 'Unknown' }
        CPUModel           = if ($cpu) { ([string]$cpu.Name).Trim() } else { $null }
        InstalledRAMGB     = $ramGB
        TPMVersion         = $tpmVersion
        TPMPresent         = $tpmPresent
        TPMReady           = $tpmReady
        WindowsCaption     = if ($os) { [string]$os.Caption } else { $null }
        WindowsVersion     = if ($os) { [string]$os.Version } else { $null }
        WindowsBuild       = if ($os) { [string]$os.BuildNumber } else { $null }
    }
}

function Get-DeviceManagerHealth {
    $devices = @(Get-SafeCimInstance -ClassName 'Win32_PnPEntity' -Filter 'ConfigManagerErrorCode <> 0')
    return @($devices | ForEach-Object {
        [pscustomobject][ordered]@{
            Name        = [string]$_.Name
            DeviceID    = [string]$_.DeviceID
            Manufacturer= [string]$_.Manufacturer
            ProblemCode = [int]$_.ConfigManagerErrorCode
            Status      = [string]$_.Status
        }
    })
}

function Get-StorageInventory {
    $reliabilityByNumber = @{}
    try {
        $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop)
        foreach ($disk in $physicalDisks) {
            $counter = $null
            try { $counter = $disk | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
            $reliabilityByNumber[[string]$disk.DeviceId] = [pscustomobject]@{
                FriendlyName       = [string]$disk.FriendlyName
                MediaType          = [string]$disk.MediaType
                BusType            = [string]$disk.BusType
                HealthStatus       = [string]$disk.HealthStatus
                OperationalStatus  = (@($disk.OperationalStatus) -join ',')
                Wear               = if ($counter -and $null -ne $counter.Wear) { [int]$counter.Wear } else { $null }
                TemperatureC       = if ($counter -and $null -ne $counter.Temperature) { [int]$counter.Temperature } else { $null }
                ReadErrorsTotal    = if ($counter) { $counter.ReadErrorsTotal } else { $null }
                WriteErrorsTotal   = if ($counter) { $counter.WriteErrorsTotal } else { $null }
                PowerOnHours       = if ($counter) { $counter.PowerOnHours } else { $null }
            }
        }
    }
    catch { Write-Log ("Storage reliability inventory unavailable: {0}" -f $_.Exception.Message) 'WARN' }

    $failureByIndex = @{}
    try {
        foreach ($status in @(Get-CimInstance -Namespace 'root/wmi' -ClassName 'MSStorageDriver_FailurePredictStatus' -ErrorAction Stop)) {
            $failureByIndex[[string]$status.InstanceName] = [bool]$status.PredictFailure
        }
    }
    catch { }

    $result = New-Object System.Collections.Generic.List[object]
    foreach ($disk in @(Get-SafeCimInstance -ClassName 'Win32_DiskDrive')) {
        $key = [string]$disk.Index
        $rel = $null
        if ($reliabilityByNumber.ContainsKey($key)) { $rel = $reliabilityByNumber[$key] }
        $predict = $null
        foreach ($name in $failureByIndex.Keys) {
            if ($disk.PNPDeviceID -and $name -like "*$($disk.PNPDeviceID.Replace('\\','_'))*") { $predict = $failureByIndex[$name]; break }
        }
        $result.Add([pscustomobject][ordered]@{
            Index              = [int]$disk.Index
            Model              = [string]$disk.Model
            SerialNumber       = ([string]$disk.SerialNumber).Trim()
            FirmwareRevision   = [string]$disk.FirmwareRevision
            InterfaceType      = [string]$disk.InterfaceType
            MediaType          = if ($rel) { $rel.MediaType } else { [string]$disk.MediaType }
            BusType            = if ($rel) { $rel.BusType } else { $null }
            CapacityGB         = if ($disk.Size) { [math]::Round(([double]$disk.Size / 1GB), 2) } else { $null }
            HealthStatus       = if ($rel) { $rel.HealthStatus } else { [string]$disk.Status }
            OperationalStatus  = if ($rel) { $rel.OperationalStatus } else { [string]$disk.Status }
            PredictFailure     = $predict
            WearPercentUsed    = if ($rel) { $rel.Wear } else { $null }
            TemperatureC       = if ($rel) { $rel.TemperatureC } else { $null }
            ReadErrorsTotal    = if ($rel) { $rel.ReadErrorsTotal } else { $null }
            WriteErrorsTotal   = if ($rel) { $rel.WriteErrorsTotal } else { $null }
            PowerOnHours       = if ($rel) { $rel.PowerOnHours } else { $null }
        }) | Out-Null
    }
    return $result.ToArray()
}

function Get-VendorUtilityInventory {
    $hpiaCandidates = @(
        (Join-Path $LocalHpiaFolder 'HPImageAssistant.exe'),
        (Join-Path $LocalHpiaFolder 'HPImageAssistant\HPImageAssistant.exe'),
        'C:\SWSetup\HPIA\HPImageAssistant.exe'
    )
    $hpiaPath = @($hpiaCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
    $hpiaPath = if ($hpiaPath.Count -gt 0) { [string]$hpiaPath[0] } else { $null }

    $dcuCandidates = @(
        'C:\Program Files\Dell\CommandUpdate\dcu-cli.exe',
        'C:\Program Files (x86)\Dell\CommandUpdate\dcu-cli.exe'
    )
    $dcuPath = @($dcuCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
    $dcuPath = if ($dcuPath.Count -gt 0) { [string]$dcuPath[0] } else { $null }

    $hpcmsl = Get-Module -ListAvailable -Name HPCMSL -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
    return [pscustomobject][ordered]@{
        HPIAPath          = $hpiaPath
        HPIAVersion       = Get-FileVersionSafe -Path $hpiaPath
        HPCMSLVersion     = if ($hpcmsl) { [string]$hpcmsl.Version } else { $null }
        DellDCUPath       = $dcuPath
        DellDCUVersion    = Get-FileVersionSafe -Path $dcuPath
    }
}

function Get-InstalledDriverInventory {
    $drivers = @(Get-SafeCimInstance -ClassName 'Win32_PnPSignedDriver')
    return @($drivers | Where-Object { $_.DeviceName } | ForEach-Object {
        [pscustomobject][ordered]@{
            DeviceName       = [string]$_.DeviceName
            DeviceID         = [string]$_.DeviceID
            Manufacturer     = [string]$_.Manufacturer
            DriverProvider   = [string]$_.DriverProviderName
            DriverVersion    = [string]$_.DriverVersion
            DriverDate       = if ($_.DriverDate) { try { ([datetime]$_.DriverDate).ToString('o') } catch { [string]$_.DriverDate } } else { $null }
            InfName          = [string]$_.InfName
            IsSigned         = [bool]$_.IsSigned
        }
    })
}

function Compare-InstalledDrivers {
    param([object[]]$Before, [object[]]$After)
    $changes = New-Object System.Collections.Generic.List[object]
    $beforeMap = @{}
    foreach ($driver in @($Before)) { if ($driver.DeviceID) { $beforeMap[[string]$driver.DeviceID] = $driver } }
    $afterMap = @{}
    foreach ($driver in @($After)) { if ($driver.DeviceID) { $afterMap[[string]$driver.DeviceID] = $driver } }
    foreach ($id in $afterMap.Keys) {
        $new = $afterMap[$id]
        if (-not $beforeMap.ContainsKey($id)) {
            $changes.Add([pscustomobject][ordered]@{ DeviceName=$new.DeviceName; DeviceID=$id; ChangeType='DriverAdded'; VersionBefore=$null; VersionAfter=$new.DriverVersion; Provider=$new.DriverProvider; InfName=$new.InfName }) | Out-Null
        }
        else {
            $old = $beforeMap[$id]
            if ([string]$old.DriverVersion -ne [string]$new.DriverVersion) {
                $changeType = 'DriverVersionChanged'
                try {
                    if ([version]$new.DriverVersion -lt [version]$old.DriverVersion) { $changeType = 'DriverVersionRegressed' }
                    elseif ([version]$new.DriverVersion -gt [version]$old.DriverVersion) { $changeType = 'DriverUpdated' }
                } catch { }
                $changes.Add([pscustomobject][ordered]@{ DeviceName=$new.DeviceName; DeviceID=$id; ChangeType=$changeType; VersionBefore=$old.DriverVersion; VersionAfter=$new.DriverVersion; Provider=$new.DriverProvider; InfName=$new.InfName }) | Out-Null
            }
        }
    }
    foreach ($id in $beforeMap.Keys) {
        if (-not $afterMap.ContainsKey($id)) {
            $old = $beforeMap[$id]
            $changes.Add([pscustomobject][ordered]@{ DeviceName=$old.DeviceName; DeviceID=$id; ChangeType='DriverRemoved'; VersionBefore=$old.DriverVersion; VersionAfter=$null; Provider=$old.DriverProvider; InfName=$old.InfName }) | Out-Null
        }
    }
    return $changes.ToArray()
}

function ConvertTo-ComparableBaseline {
    param([Parameter(Mandatory)][object]$Hardware, [object[]]$Storage, [object[]]$DeviceErrors)
    return [pscustomobject][ordered]@{
        ComputerName     = $script:ComputerName
        Manufacturer     = $Hardware.Manufacturer
        Model            = $Hardware.Model
        ProductNumber    = $Hardware.ProductNumber
        SerialNumber     = $Hardware.SerialNumber
        AssetTag         = $Hardware.AssetTag
        SystemSKU        = $Hardware.SystemSKU
        BIOSVersion      = $Hardware.BIOSVersion
        InstalledRAMGB   = $Hardware.InstalledRAMGB
        TPMVersion       = $Hardware.TPMVersion
        TPMPresent       = $Hardware.TPMPresent
        TPMReady         = $Hardware.TPMReady
        DeviceErrorCount = @($DeviceErrors).Count
        Storage          = @($Storage | ForEach-Object {
            [pscustomobject][ordered]@{
                Index=$_.Index;Model=$_.Model;SerialNumber=$_.SerialNumber;FirmwareRevision=$_.FirmwareRevision;
                CapacityGB=$_.CapacityGB;HealthStatus=$_.HealthStatus;PredictFailure=$_.PredictFailure
            }
        })
        CapturedAt       = (Get-Date).ToString('o')
    }
}

function Compare-HardwareBaseline {
    param([object]$Previous, [Parameter(Mandatory)][object]$Current)
    $changes = New-Object System.Collections.Generic.List[object]
    if ($null -eq $Previous) {
        $changes.Add([pscustomobject]@{ ChangeType='BaselineCreated'; Field='All'; Previous=$null; Current='Initial baseline captured'; Severity='Information' }) | Out-Null
        return $changes.ToArray()
    }

    $fields = @('Manufacturer','Model','ProductNumber','SerialNumber','AssetTag','SystemSKU','BIOSVersion','InstalledRAMGB','TPMVersion','TPMPresent','TPMReady','DeviceErrorCount')
    foreach ($field in $fields) {
        $old = $Previous.$field
        $new = $Current.$field
        if ([string]$old -ne [string]$new) {
            $severity = if ($field -in @('TPMPresent','TPMReady','DeviceErrorCount')) { 'Warning' } else { 'Information' }
            $changes.Add([pscustomobject]@{ ChangeType='ValueChanged'; Field=$field; Previous=$old; Current=$new; Severity=$severity }) | Out-Null
        }
    }

    $oldDisks = @{}
    foreach ($disk in @($Previous.Storage)) { $oldDisks[[string]$disk.SerialNumber] = $disk }
    $newDisks = @{}
    foreach ($disk in @($Current.Storage)) { $newDisks[[string]$disk.SerialNumber] = $disk }
    foreach ($serial in $newDisks.Keys) {
        if (-not $oldDisks.ContainsKey($serial)) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageAdded'; Field='Storage'; Previous=$null; Current=$newDisks[$serial]; Severity='Warning' }) | Out-Null
        }
        elseif ([string]$oldDisks[$serial].FirmwareRevision -ne [string]$newDisks[$serial].FirmwareRevision) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageFirmwareChanged'; Field='StorageFirmware'; Previous=$oldDisks[$serial].FirmwareRevision; Current=$newDisks[$serial].FirmwareRevision; Severity='Information' }) | Out-Null
        }
    }
    foreach ($serial in $oldDisks.Keys) {
        if (-not $newDisks.ContainsKey($serial)) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageRemoved'; Field='Storage'; Previous=$oldDisks[$serial]; Current=$null; Severity='Warning' }) | Out-Null
        }
    }
    return $changes.ToArray()
}

function Initialize-HardwareTelemetry {
    Write-Section 'Hardware and Driver Telemetry'
    Ensure-Folder -Path $script:BaselineFolder
    $script:HardwareInventory = Get-HardwareInventory
    $script:DeviceHealth = @(Get-DeviceManagerHealth)
    $script:StorageInventory = @(Get-StorageInventory)
    $script:VendorUtilities = Get-VendorUtilityInventory
    $script:DriverInventoryBefore = @(Get-InstalledDriverInventory)

    if (Test-Path -LiteralPath $script:BaselinePath) {
        try { $script:PreviousBaseline = Get-Content -LiteralPath $script:BaselinePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
        catch { Write-Log ("Previous hardware baseline could not be read: {0}" -f $_.Exception.Message) 'WARN' }
    }
    $currentBaseline = ConvertTo-ComparableBaseline -Hardware $script:HardwareInventory -Storage $script:StorageInventory -DeviceErrors $script:DeviceHealth
    $script:BaselineChanges = @(Compare-HardwareBaseline -Previous $script:PreviousBaseline -Current $currentBaseline)
    try { $currentBaseline | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:BaselinePath -Encoding UTF8 -Force }
    catch { Write-Log ("Hardware baseline could not be saved: {0}" -f $_.Exception.Message) 'WARN' }

    Write-Log ("Hardware inventory: Computer={0}; Manufacturer={1}; Model={2}; SerialNumber={3}; BIOSVersion={4}." -f `
        $script:ComputerName, $script:HardwareInventory.Manufacturer, $script:HardwareInventory.Model, `
        $script:HardwareInventory.SerialNumber, $script:HardwareInventory.BIOSVersion) 'INFO'
    Write-Log ("Device Manager problems detected: {0}. Storage devices inventoried: {1}. Baseline changes: {2}." -f @($script:DeviceHealth).Count, @($script:StorageInventory).Count, @($script:BaselineChanges).Count) 'INFO'
}

function Convert-CollectionToPlainArray {
    [CmdletBinding()]
    param([AllowNull()]$Collection)

    $result = @()

    if ($null -eq $Collection) {
        return @()
    }

    foreach ($item in $Collection) {
        $result += $item
    }

    return @($result)
}

function Get-DeduplicatedDriverResults {
    [CmdletBinding()]
    param([AllowNull()]$Collection)

    $sourceItems = Convert-CollectionToPlainArray -Collection $Collection
    $results = @()
    $seen = @{}

    foreach ($item in $sourceItems) {
        if ($null -eq $item) { continue }

        $key = if (-not [string]::IsNullOrWhiteSpace([string]$item.Id)) {
            "{0}|{1}" -f $item.Vendor, $item.Id
        }
        else {
            "{0}|{1}|{2}" -f $item.Vendor, $item.Category, $item.Name
        }

        if ($seen.ContainsKey($key)) {
            continue
        }

        $seen[$key] = $true
        $results += $item
    }

    return @($results)
}

function Write-MaintenanceTelemetry {
    param([Parameter(Mandatory)][string]$FinalStatus)

    try {
        try { Ensure-Folder -Path $YamlLogFolder } catch { }

        $endTime = Get-Date
        $script:DriverInventoryAfter = @(Get-InstalledDriverInventory)
        $script:DriverChanges = @(Compare-InstalledDrivers -Before $script:DriverInventoryBefore -After $script:DriverInventoryAfter)

        if ($script:DriverChanges.Count -eq 0) {
            Write-Log 'Driver inventory comparison detected no added, removed, updated, or regressed driver versions during this run.' 'INFO'
        }
        else {
            Write-Log ("Driver inventory comparison detected {0} change(s)." -f $script:DriverChanges.Count) 'INFO'

            foreach ($change in $script:DriverChanges) {
                $versionBefore = if ([string]::IsNullOrWhiteSpace([string]$change.VersionBefore)) { 'not installed' } else { [string]$change.VersionBefore }
                $versionAfter  = if ([string]::IsNullOrWhiteSpace([string]$change.VersionAfter))  { 'not installed' } else { [string]$change.VersionAfter }
                $provider      = if ([string]::IsNullOrWhiteSpace([string]$change.Provider))      { 'unknown provider' } else { [string]$change.Provider }
                $infName       = if ([string]::IsNullOrWhiteSpace([string]$change.InfName))       { 'unknown INF' } else { [string]$change.InfName }
                $level         = if ($change.ChangeType -in @('DriverVersionRegressed','DriverRemoved')) { 'WARNING' } else { 'SUCCESS' }

                Write-Log ("Driver change detected: {0} | Change: {1} | Version: {2} -> {3} | Provider: {4} | INF: {5} | DeviceID: {6}" -f `
                    $change.DeviceName,
                    $change.ChangeType,
                    $versionBefore,
                    $versionAfter,
                    $provider,
                    $infName,
                    $change.DeviceID) $level
            }
        }

        # Never call .ToArray() on generic List[T] objects in this telemetry path.
        # Windows PowerShell 5.1 can throw "Argument types do not match" while
        # coercing those lists inside nested PSCustomObjects.
        $driverResults = Get-DeduplicatedDriverResults -Collection $script:DriverResults
        $failedInstallDetails = Convert-CollectionToPlainArray -Collection $script:FailedInstallDetails
        $runFailures = Convert-CollectionToPlainArray -Collection $script:RunFailures
        $installedSummary = Convert-CollectionToPlainArray -Collection $script:InstalledList
        $skippedSummary = Convert-CollectionToPlainArray -Collection $script:SkippedList

        $statusCounts = [ordered]@{}
        foreach ($name in @('Detected','Installed','Downloaded','Skipped','Failed','Blocked')) {
            $statusCounts[$name] = @($driverResults | Where-Object { $_.Status -eq $name }).Count
        }

        $excludedCategories = @(
            $driverResults |
            Where-Object { $_.Status -in @('Skipped','Blocked') } |
            ForEach-Object { $_.Category } |
            Where-Object { $_ } |
            Sort-Object -Unique
        )

        $biosFirmwareUpdates = @(
            $driverResults |
            Where-Object { $_.UpdateKind -in @('BIOS','Firmware') }
        )

        foreach ($update in $biosFirmwareUpdates) {
            if ($update.UpdateKind -eq 'BIOS' -and $script:HardwareInventory) {
                # The locally inventoried BIOS is authoritative for the installed
                # version. HPIA RecommendationValue/ReferenceVersion is the
                # available version.
                $update.CurrentVersion = [string]$script:HardwareInventory.BIOSVersion
            }
        }

        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try {
                $domain = ([System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()).Name
            }
            catch {
                $domain = $null
            }
        }

        Write-Log ("Update summary: Computer={0}; SerialNumber={1}; FailedInstallCount={2}; BIOS/FirmwareUpdatesAvailable={3}." -f `
            $script:ComputerName, `
            $(if ($script:HardwareInventory) { $script:HardwareInventory.SerialNumber } else { 'Unknown' }), `
            @($failedInstallDetails).Count, `
            @($biosFirmwareUpdates).Count) `
            $(if (@($failedInstallDetails).Count -gt 0) { 'WARN' } else { 'INFO' })

        foreach ($failed in $failedInstallDetails) {
            Write-Log ("FAILED INSTALL | Name={0} | SP={1} | Current={2} | Available={3} | Message={4}" -f `
                $failed.Name, $failed.Id, $failed.CurrentVersion, $failed.AvailableVersion, $failed.Message) 'WARN'
        }

        foreach ($update in $biosFirmwareUpdates) {
            Write-Log ("AVAILABLE {0} UPDATE | Name={1} | Current={2} | Available={3} | SP={4}" -f `
                $update.UpdateKind, $update.Name, $update.CurrentVersion, $update.AvailableVersion, $update.Id) 'INFO'
        }

        $event = [pscustomobject][ordered]@{
            EventType                  = 'maintenance.execution'
            EventDataset               = 'Example.maintenance.script05'
            ComputerName               = $script:ComputerName
            SerialNumber               = if ($script:HardwareInventory) { [string]$script:HardwareInventory.SerialNumber } else { $null }
            Domain                     = $domain
            ScriptName                 = $script:ScriptName
            ScriptVersion              = $script:ScriptVersion
            RunId                      = $script:RunId
            Status                     = $FinalStatus
            ExitCode                   = if ($FinalStatus -eq 'failed') { 1 } elseif (@($runFailures).Count -gt 0) { 2 } else { 0 }
            StartTime                  = $script:StartTime.ToString('o')
            EndTime                    = $endTime.ToString('o')
            DurationSeconds            = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 2)
            WarningCount               = $script:WarningCount
            ErrorCount                 = $script:ErrorCount
            Timestamp                  = $endTime.ToUniversalTime().ToString('o')
            Vendor                     = $script:DetectedVendor
            SafeScheduledPolicy        = (-not $script:InstallAllUpdates -and -not $script:InstallBiosFirmware)
            IncludeSoftware            = [bool]$IncludeSoftware
            IncludeBIOS                = [bool]$script:InstallBiosFirmware
            HpNetworkBiosUpdate        = $script:HpNetworkBiosUpdate
            BiosAdminPassword          = $script:BiosAdminPassword
            DellWakeOnLan              = $script:DellWakeOnLan
            DellHpSoftwareCleanup      = $script:DellHpCleanup
            AvAutoPowerOn              = $script:AvAutoPowerOn
            AllUpdatesOverride         = [bool]$script:InstallAllUpdates
            Hardware                   = $script:HardwareInventory
            CurrentBIOSVersion         = if ($script:HardwareInventory) { [string]$script:HardwareInventory.BIOSVersion } else { $null }
            VendorUtilities            = $script:VendorUtilities
            DriverComparison = $script:DriverComparison
            VendorOperationResults     = [pscustomobject][ordered]@{
                HPIAListExitCode      = $script:HPIAListExitCode
                HPIAInstallExitCode   = $script:HPIAInstallExitCode
                DellConfigureExitCode = $script:DellConfigureExitCode
                DellScanExitCode      = $script:DellScanExitCode
                DellApplyExitCode     = $script:DellApplyExitCode
            }
            DeviceManagerErrorCount    = @($script:DeviceHealth).Count
            DevicesWithErrors          = @($script:DeviceHealth)
            Storage                    = @($script:StorageInventory)
            BaselineChangeCount        = @($script:BaselineChanges).Count
            BaselineChanges            = @($script:BaselineChanges)
            P4Schema = 4
            P4Scan = [ordered]@{
                HPListCode = $script:HPIAListExitCode
                DellScanCode = $script:DellScanExitCode
                Excluded = @($excludedCategories)
                Records = @($driverResults).Count
                WithTargetVersion = @($driverResults | Where-Object { $_ -and $_.AvailableVersion }).Count
            }
            DriversDetected            = $statusCounts.Detected
            DriversDownloaded          = $statusCounts.Downloaded
            DriversInstalled           = $statusCounts.Installed
            DriversFailed              = $statusCounts.Failed
            DriversSkipped             = $statusCounts.Skipped
            DriversBlocked             = $statusCounts.Blocked
            FailedInstallCount         = @($failedInstallDetails).Count
            FailedInstallDetails       = @($failedInstallDetails)
            BiosFirmwareUpdateCount    = @($biosFirmwareUpdates).Count
            BiosFirmwareUpdates        = @($biosFirmwareUpdates)
            ExcludedCategories         = @($excludedCategories)
            DriverResults              = @($driverResults)
            InstalledDriverCountBefore = @($script:DriverInventoryBefore).Count
            InstalledDriverCountAfter  = @($script:DriverInventoryAfter).Count
            DriverChangeCount          = @($script:DriverChanges).Count
            DriverChanges              = @($script:DriverChanges)
            FailureMessages            = @($runFailures)
            InstalledSummary           = @($installedSummary)
            SkippedSummary             = @($skippedSummary)
            YamlLog                    = $script:YamlPath
            TextLogPath                = $script:TextLogPath
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 12 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjson -JsonLine $jsonCompact
        $event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $script:LatestTelemetry -Encoding UTF8 -Force

        Write-Log ("Elastic telemetry appended to {0}" -f $script:TelemetryNdjson) 'OK'
    }
    catch {
        # Telemetry is observational. A serialization/write failure must not make
        # an otherwise successful maintenance run fail.
        Write-Warning ("Unable to write script 05 Elastic telemetry: {0}" -f $_.Exception.Message)
        try {
            Write-Log ("Elastic telemetry write failed but is non-fatal: {0}" -f $_.Exception.Message) 'WARN'
        }
        catch { }
    }
}

# -----------------------------
# AV computer firmware power-on schedule
# -----------------------------
function Get-HpBcuSetting {
    param(
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines,

        [string]$Name
    )
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $settingLine = [string]$Lines[$i]
        if ($settingLine.Trim() -ine $Name) { continue }

        $firstValue = $null
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
            $raw = [string]$Lines[$j]
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            if ($raw -notmatch '^\s') { break }

            $value = $raw.Trim()
            if ($null -eq $firstValue) { $firstValue = $value.TrimStart('*') }
            if ($value.StartsWith('*')) {
                $selected = $value.TrimStart('*')
                if ($selected -match '^(?i:Enabled?)$') { return 'Enable' }
                if ($selected -match '^(?i:Disabled?)$') { return 'Disable' }
                return $selected
            }
        }

        if ($firstValue -match '^(?i:Enabled?)$') { return 'Enable' }
        if ($firstValue -match '^(?i:Disabled?)$') { return 'Disable' }
        return $firstValue
    }
    return $null
}

function Find-HpNetworkBiosUpdateSettingName {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines
    )

    $preferredNames = @(
        'Allow BIOS Updates using a Network',
        'Allow BIOS Update using a Network',
        'Update BIOS via Network',
        'BIOS Update via Network',
        'Network BIOS Update',
        'Automatic BIOS Update Setting'
    )

    foreach ($preferredName in $preferredNames) {
        if ($null -ne (Get-HpBcuSetting -Lines $Lines -Name $preferredName)) {
            return $preferredName
        }
    }

    # BIOS labels can vary by model and BIOS generation. Only accept a single,
    # unambiguous setting that mentions both BIOS updates and network/Internet.
    $matches = @(
        $Lines |
        Where-Object {
            $_ -and $_ -notmatch '^\s' -and
            $_.Trim() -match '(?i)(BIOS.*Update|Update.*BIOS)' -and
            $_.Trim() -match '(?i)Network|Internet'
        } |
        ForEach-Object { $_.Trim() } |
        Sort-Object -Unique
    )

    if ($matches.Count -eq 1) { return $matches[0] }
    return $null
}

function Get-HpBcuSettingOptions {
    param(
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Name
    )

    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $settingLine = [string]$Lines[$i]
        if ($settingLine.Trim() -ine $Name) { continue }

        $options = New-Object System.Collections.Generic.List[string]
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
            $raw = [string]$Lines[$j]
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            if ($raw -notmatch '^\s') { break }
            $options.Add($raw.Trim().TrimStart('*')) | Out-Null
        }
        return @($options | Select-Object -Unique)
    }

    return @()
}

function Invoke-HpNetworkBiosUpdatePolicy {
    Write-Section 'HP BIOS Network Update Policy'

    $tool = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
    $password = Join-Path $HpBiosConfigShare 'password.bin'

    try {
        if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
            throw "HP BIOS Configuration Utility missing: $tool"
        }

        # BCU expects its companion signature DLL beside the executable. The
        # BIOS password file remains on the restricted share and is never copied.
        $local = Join-Path $WorkingRoot 'HpNetworkBiosPolicy'
        Ensure-Folder -Path $local
        foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop |
            Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
            Copy-Item -LiteralPath $file.FullName -Destination $local -Force -ErrorAction Stop
        }

        $bcu = Join-Path $local 'BIOSConfigUtility64.exe'
        if (-not (Test-Path -LiteralPath $bcu -PathType Leaf)) {
            throw 'HP BIOS Configuration Utility local staging failed.'
        }

        $beforePath = Join-Path $local 'bios-network-update-before.txt'
        $afterPath = Join-Path $local 'bios-network-update-after.txt'
        $settingsPath = Join-Path $local 'disable-bios-network-update.txt'
        Remove-Item -LiteralPath $beforePath, $afterPath, $settingsPath -Force -ErrorAction SilentlyContinue

        $output = @(& $bcu "/Get:$beforePath" 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $beforePath -PathType Leaf)) {
            throw "HP BIOS read failed (exit $exitCode): $($output -join ' ')"
        }

        $beforeLines = @(Get-Content -LiteralPath $beforePath -ErrorAction Stop)
        $populatedLineCount = @(
            $beforeLines |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
        ).Count
        if ($populatedLineCount -eq 0) {
            throw 'HP BIOS Configuration Utility created an empty BIOS export.'
        }

        $settingName = Find-HpNetworkBiosUpdateSettingName -Lines $beforeLines
        if ([string]::IsNullOrWhiteSpace($settingName)) {
            $script:HpNetworkBiosUpdate.Status = 'NotSupported'
            $script:HpNetworkBiosUpdate.Message = 'This HP BIOS does not expose an unambiguous network BIOS update setting through BCU.'
            Write-Log $script:HpNetworkBiosUpdate.Message 'WARN'
            Add-YamlAction 'HP BIOS network update policy was not changed because the setting is not exposed or is ambiguous on this model.'
            return
        }

        $script:HpNetworkBiosUpdate.SettingName = $settingName
        $script:HpNetworkBiosUpdate.Before = Get-HpBcuSetting -Lines $beforeLines -Name $settingName

        if ($script:HpNetworkBiosUpdate.Before -eq 'Disable') {
            $script:HpNetworkBiosUpdate.Status = 'AlreadyDisabled'
            $script:HpNetworkBiosUpdate.After = 'Disable'
            $script:HpNetworkBiosUpdate.Message = 'Network/Internet BIOS updates were already disabled; no BIOS write was performed.'
            Write-Log $script:HpNetworkBiosUpdate.Message 'OK'
            Add-YamlAction "HP BIOS setting '$settingName' was already disabled; no change was needed."
            return
        }

        if (-not (Test-Path -LiteralPath $password -PathType Leaf)) {
            throw "HP BIOS password file missing: $password"
        }

        # Preserve the model's actual list of accepted values. Older HP BIOS
        # versions use several Automatic BIOS Update choices rather than a
        # simple Enable/Disable pair. REPSET requires literal tab indentation.
        $settingOptions = @(Get-HpBcuSettingOptions -Lines $beforeLines -Name $settingName)
        $disableOption = @(
            $settingOptions |
            Where-Object { $_ -match '^(?i:Disabled?)$' }
        ) | Select-Object -First 1
        if ([string]::IsNullOrWhiteSpace([string]$disableOption)) {
            throw "HP BIOS setting '$settingName' does not offer a Disable value; no change was attempted."
        }

        $configLines = New-Object System.Collections.Generic.List[string]
        $configLines.Add('BIOSConfig 1.0') | Out-Null
        $configLines.Add('') | Out-Null
        $configLines.Add($settingName) | Out-Null
        foreach ($option in $settingOptions) {
            if ($option -ieq $disableOption) {
                $configLines.Add("`t*$option") | Out-Null
            }
            else {
                $configLines.Add("`t$option") | Out-Null
            }
        }
        Set-Content -LiteralPath $settingsPath -Value $configLines -Encoding ASCII -ErrorAction Stop

        $output = @(& $bcu "/Set:$settingsPath" "/cpwdfile:$password" '/WarningAsErr' 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) {
            throw "HP BIOS network update setting failed (exit $exitCode): $($output -join ' ')"
        }

        $output = @(& $bcu "/Get:$afterPath" 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $afterPath -PathType Leaf)) {
            throw "HP BIOS write completed but readback failed (exit $exitCode): $($output -join ' ')"
        }

        $afterLines = @(Get-Content -LiteralPath $afterPath -ErrorAction Stop)
        $script:HpNetworkBiosUpdate.After = Get-HpBcuSetting -Lines $afterLines -Name $settingName
        if ($script:HpNetworkBiosUpdate.After -ne 'Disable') {
            throw "HP BIOS readback mismatch for '$settingName'. Expected Disable; found '$($script:HpNetworkBiosUpdate.After)'."
        }

        $script:HpNetworkBiosUpdate.Status = 'Configured'
        $script:HpNetworkBiosUpdate.Message = 'Network/Internet BIOS updates were disabled and verified.'
        Write-Log $script:HpNetworkBiosUpdate.Message 'OK'
        Add-YamlAction "HP BIOS setting '$settingName' changed from '$($script:HpNetworkBiosUpdate.Before)' to 'Disable' and was verified."
    }
    catch {
        $script:HpNetworkBiosUpdate.Status = 'Failed'
        $script:HpNetworkBiosUpdate.Message = $_.Exception.Message
        Add-RunFailure "HP BIOS network update policy: $($_.Exception.Message)"
    }
}

function Invoke-HpWakeOnLanBiosSettings {
    Write-Section 'HP Wake-on-LAN BIOS Settings'
    $local = $null
    try {
        $source = Join-Path $HpBiosConfigShare 'config.txt'
        $password = Join-Path $HpBiosConfigShare 'password.bin'
        $desiredConfig = @(Get-Content -LiteralPath $source -ErrorAction Stop)
        $local = Join-Path $WorkingRoot ('HpWakeOnLan-' + [guid]::NewGuid().ToString('N'))
        New-Item -Path $local -ItemType Directory -Force | Out-Null
        foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop |
            Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
            Copy-Item -LiteralPath $file.FullName -Destination $local -Force -ErrorAction Stop
        }
        $bcu = Join-Path $local 'BIOSConfigUtility64.exe'
        $snapshot = Join-Path $local 'readback.txt'
        $output = @(& $bcu "/Get:$snapshot" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "HP BIOS export failed: $($output -join ' ')" }
        $current = @(Get-Content -LiteralPath $snapshot -ErrorAction Stop)
        $desired = [ordered]@{
            'Wake On LAN' = 'Boot to Hard Drive'
            'S5 Maximum Power Savings' = 'Disable'
        }
        $settings = @('BIOSConfig 1.0')
        $verify = @()
        foreach ($name in $desired.Keys) {
            $value = $desired[$name]
            if ((Get-HpBcuSetting -Lines $desiredConfig -Name $name) -ne $value) {
                throw "Expected '$name' to select '$value' in $source."
            }
            $options = @(Get-HpBcuSettingOptions -Lines $current -Name $name)
            $option = $options | Where-Object {
                $_ -ieq $value -or ($value -eq 'Disable' -and $_ -ieq 'Disabled')
            } | Select-Object -First 1
            if (-not $option) {
                Add-RunFailure "HP BIOS '$name' does not expose '$value' on this model."
                continue
            }
            $verify += $name
            if ((Get-HpBcuSetting -Lines $current -Name $name) -ne $value) {
                $settings += @($name, ("`t*" + $option))
            }
        }
        if ($settings.Count -gt 1) {
            if (-not (Test-Path -LiteralPath $password -PathType Leaf)) {
                throw "HP BIOS password file missing: $password"
            }
            $config = Join-Path $local 'wake-settings.txt'
            Set-Content -LiteralPath $config -Value $settings -Encoding Ascii
            $output = @(& $bcu "/Set:$config" "/cpwdfile:$password" '/WarningAsErr' 2>&1)
            if ($LASTEXITCODE -ne 0) { throw "HP BIOS settings failed: $($output -join ' ')" }
            $snapshot = Join-Path $local 'after.txt'
            $output = @(& $bcu "/Get:$snapshot" 2>&1)
            if ($LASTEXITCODE -ne 0) { throw "HP BIOS readback failed: $($output -join ' ')" }
            $current = @(Get-Content -LiteralPath $snapshot -ErrorAction Stop)
        }
        foreach ($name in $verify) {
            $actual = Get-HpBcuSetting -Lines $current -Name $name
            if ($actual -ne $desired[$name]) { throw "HP BIOS '$name' readback mismatch: '$actual'." }
            Write-Log "HP BIOS verified: $name = $actual." 'OK'
            Add-YamlAction "HP BIOS verified: $name = $actual."
        }
    }
    catch {
        Add-RunFailure "HP Wake-on-LAN BIOS settings: $($_.Exception.Message)"
    }
    finally {
        if ($local -and (Test-Path -LiteralPath $local)) {
            Remove-Item -LiteralPath $local -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-VendorAdminPasswordState {
    param([string]$Vendor)
    if ($Vendor -eq 'HP') {
        $rows = @(Get-CimInstance -Namespace 'root\HP\InstrumentedBIOS' -ClassName HP_BIOSPassword -Filter "Name='Setup Password'" -OperationTimeoutSec 20 -ErrorAction Stop)
        $field = 'IsSet'
    } else {
        $rows = @(Get-CimInstance -Namespace 'root\dcim\sysman\wmisecurity' -ClassName PasswordObject -Filter "NameId='Admin'" -OperationTimeoutSec 20 -ErrorAction Stop)
        $field = 'IsPasswordSet'
    }
    if ($rows.Count -eq 1) {
        switch ([string]$rows[0].$field) {
            { $_ -in @('1','True') } { return 'Set' }
            { $_ -in @('0','False') } { return 'NotSet' }
        }
    }
    return 'Unknown'
}

function Invoke-VendorAdminPasswordCheck {
    param([string]$Vendor)
    $report = $script:BiosAdminPassword
    try { $report.Before = Get-VendorAdminPasswordState $Vendor } catch { $report.Before = 'Unknown' }
    $report.State = $report.Before
    $report.Result = 'AlreadySet'
    try {
        if ($Vendor -eq 'Dell') {
            # The shared settings script independently checks Admin before provisioning.
            Invoke-DellSharedBiosSettings
        } elseif ($report.Before -eq 'NotSet') {
            $tool = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
            $passwordFile = Join-Path $HpBiosConfigShare 'password.bin'
            if (!(Test-Path -LiteralPath $passwordFile -PathType Leaf)) { throw 'HP password file unavailable.' }
            $null = & $tool "/nspwdfile:$passwordFile" 2>&1
            if ($LASTEXITCODE -ne 0) { throw "HP password provisioning returned exit $LASTEXITCODE." }
        }
    } catch {
        Add-RunFailure "BIOS administrator password provisioning did not complete ($Vendor)."
    }
    try { $report.State = Get-VendorAdminPasswordState $Vendor } catch { $report.State = 'Unknown' }
    $report.CheckedUtc = [datetime]::UtcNow.ToString('o')
    switch ($report.State) {
        'Set' {
            $report.IsSet = $true
            if ($report.Before -eq 'NotSet') { $report.Result = 'SetAndVerified' }
            elseif ($report.Before -eq 'Unknown') { $report.Result = 'VerifiedSet' }
        }
        'NotSet' { $report.IsSet = $false; $report.Result = 'Missing'; Add-RunFailure "$Vendor BIOS administrator password is not set." }
        default { $report.Result = 'VerificationUnavailable'; Add-RunFailure "$Vendor BIOS administrator password state could not be verified." }
    }
    $message = "$Vendor BIOS administrator password: Before=$($report.Before), State=$($report.State), Result=$($report.Result)"
    Write-Log $message 'INFO'
    Add-YamlAction $message
}

function Invoke-DellSharedBiosSettings {
    Write-Section 'Dell Shared BIOS Settings'
    try {
        if (-not (Test-Path -LiteralPath $DellBiosSettingsScript -PathType Leaf)) {
            throw "Dell BIOS settings script missing: $DellBiosSettingsScript"
        }
        $powershell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
            $powershell = Join-Path $env:WINDIR 'Sysnative\WindowsPowerShell\v1.0\powershell.exe'
        }
        $output = @(& $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $DellBiosSettingsScript 2>&1)
        $exitCode = $LASTEXITCODE
        foreach ($line in $output) { Write-Log ([string]$line) 'INFO' }
        if ($exitCode -ne 0) { throw "Dell BIOS settings script exited with code $exitCode." }
        Add-YamlAction 'Dell shared BIOS settings script completed successfully.'
    }
    catch {
        Add-RunFailure "Dell shared BIOS settings: $($_.Exception.Message)"
    }
}

function Set-HpAvAutoPowerOn {
    $tool = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
    $password = Join-Path $HpBiosConfigShare 'password.bin'
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) { throw "HP BIOS Configuration Utility missing: $tool" }
    if (-not (Test-Path -LiteralPath $password -PathType Leaf)) { throw "HP BIOS password file missing: $password" }

    # BCU expects its companion DLLs beside the executable. Copy only the
    # utility files; keep password.bin on the restricted share.
    $local = Join-Path $WorkingRoot 'AvBiosConfig'
    Ensure-Folder -Path $local
    foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop |
        Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
        Copy-Item -LiteralPath $file.FullName -Destination $local -Force -ErrorAction Stop
    }
    $bcu = Join-Path $local 'BIOSConfigUtility64.exe'
    if (-not (Test-Path -LiteralPath $bcu)) { throw 'HP BIOS utility copy failed.' }
    $before = Join-Path $local 'bios-before.txt'
    $after = Join-Path $local 'bios-after.txt'
    $settings = Join-Path $local 'av-power-on.txt'
    Remove-Item -LiteralPath $before, $after -Force -ErrorAction SilentlyContinue
    $output = @(& $bcu "/Get:$before" 2>&1)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $before)) {
        throw "HP BIOS read failed (exit $LASTEXITCODE): $($output -join ' ')"
    }
    $lines = @(Get-Content -LiteralPath $before -ErrorAction Stop)
    $desiredDays = [ordered]@{
        'Sunday' = 'Enable'; 'Monday' = 'Enable'; 'Tuesday' = 'Enable';
        'Wednesday' = 'Enable'; 'Thursday' = 'Enable'; 'Friday' = 'Enable';
        'Saturday' = 'Disable'
    }
    foreach ($name in $desiredDays.Keys) {
        if ($null -eq (Get-HpBcuSetting -Lines $lines -Name $name)) {
            throw "HP BIOS does not expose required setting '$name'; no schedule was changed."
        }
    }

    $combinedTimeName = 'BIOS Power-On Time (hh:mm)'
    $hourTimeName = 'BIOS Power-On Hour'
    $minuteTimeName = 'BIOS Power-On Minute'
    $combinedTimeValue = Get-HpBcuSetting -Lines $lines -Name $combinedTimeName
    $hourTimeValue = Get-HpBcuSetting -Lines $lines -Name $hourTimeName
    $minuteTimeValue = Get-HpBcuSetting -Lines $lines -Name $minuteTimeName

    $timeLayout = if ($null -ne $combinedTimeValue) {
        'Combined'
    }
    elseif ($null -ne $hourTimeValue -and $null -ne $minuteTimeValue) {
        'SeparateInteger'
    }
    else {
        throw "HP BIOS does not expose a supported scheduled power-on time layout; no schedule was changed. Expected '$combinedTimeName' or both '$hourTimeName' and '$minuteTimeName'."
    }

    $hourInteger = 0
    $minuteInteger = 0
    if ($timeLayout -eq 'SeparateInteger') {
        if (-not [int]::TryParse([string]$hourTimeValue, [ref]$hourInteger) -or
            -not [int]::TryParse([string]$minuteTimeValue, [ref]$minuteInteger)) {
            throw "HP BIOS returned invalid scheduled power-on integer values. Hour='$hourTimeValue'; Minute='$minuteTimeValue'."
        }
    }

    $needsChange = $false
    foreach ($name in $desiredDays.Keys) {
        if ((Get-HpBcuSetting -Lines $lines -Name $name) -ne $desiredDays[$name]) { $needsChange = $true }
    }
    if ($timeLayout -eq 'Combined') {
        if ($combinedTimeValue -ne '00:00') { $needsChange = $true }
    }
    elseif ($hourInteger -ne 0 -or $minuteInteger -ne 0) {
        $needsChange = $true
    }
    if (-not $needsChange) { return 'AlreadyCompliant' }

    $configLines = New-Object System.Collections.Generic.List[string]
    $configLines.Add('BIOSConfig 1.0') | Out-Null
    $configLines.Add('') | Out-Null
    foreach ($name in $desiredDays.Keys) {
        $configLines.Add($name) | Out-Null
        $configLines.Add($(if ($desiredDays[$name] -eq 'Enable') { "`t*Enable" } else { "`t*Disable" })) | Out-Null
        $configLines.Add($(if ($desiredDays[$name] -eq 'Enable') { "`tDisable" } else { "`tEnable" })) | Out-Null
    }
    if ($timeLayout -eq 'Combined') {
        $configLines.Add($combinedTimeName) | Out-Null
        $configLines.Add("`t00:00") | Out-Null
    }
    else {
        $configLines.Add($hourTimeName) | Out-Null
        $configLines.Add("`t0") | Out-Null
        $configLines.Add($minuteTimeName) | Out-Null
        $configLines.Add("`t0") | Out-Null
    }
    Set-Content -LiteralPath $settings -Value $configLines -Encoding ASCII -ErrorAction Stop

    # Refuse to call BCU if any generated value lost its required indentation.
    # Without this guard BCU treats values such as *Enable, Disable, and 0 as
    # independent setting names and returns code 13 with per-setting code 21.
    $generatedLines = @(Get-Content -LiteralPath $settings -ErrorAction Stop)
    foreach ($valueLine in @($generatedLines | Where-Object {
        $_ -match '^\*?(?:Enable|Disable|00:00|0)$'
    })) {
        throw "Generated HP BCU configuration contains an unindented value '$valueLine'; no BIOS change was attempted."
    }

    $output = @(& $bcu "/Set:$settings" "/cpwdfile:$password" '/WarningAsErr' 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "HP BIOS setting failed (exit $LASTEXITCODE): $($output -join ' ')" }
    $output = @(& $bcu "/Get:$after" 2>&1)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $after)) { throw 'HP BIOS write completed but readback failed.' }
    $verified = @(Get-Content -LiteralPath $after -ErrorAction Stop)
    foreach ($name in $desiredDays.Keys) {
        if ((Get-HpBcuSetting -Lines $verified -Name $name) -ne $desiredDays[$name]) {
            throw "HP BIOS readback mismatch for '$name'."
        }
    }
    if ($timeLayout -eq 'Combined') {
        $verifiedCombined = Get-HpBcuSetting -Lines $verified -Name $combinedTimeName
        if ($verifiedCombined -ne '00:00') {
            throw "HP BIOS readback mismatch for '$combinedTimeName'. Expected 00:00; found '$verifiedCombined'."
        }
    }
    else {
        $verifiedHourText = Get-HpBcuSetting -Lines $verified -Name $hourTimeName
        $verifiedMinuteText = Get-HpBcuSetting -Lines $verified -Name $minuteTimeName
        $verifiedHour = -1
        $verifiedMinute = -1
        if (-not [int]::TryParse([string]$verifiedHourText, [ref]$verifiedHour) -or
            -not [int]::TryParse([string]$verifiedMinuteText, [ref]$verifiedMinute) -or
            $verifiedHour -ne 0 -or $verifiedMinute -ne 0) {
            throw "HP BIOS readback mismatch for separate scheduled power-on time. Expected 0:0; found '${verifiedHourText}:$verifiedMinuteText'."
        }
    }
    return 'Configured'
}

function Set-DellAvAutoPowerOn {
    if (-not (Test-Path -LiteralPath $DellCommandConfigureShare -PathType Container)) {
        throw "Dell Command Configure share not accessible: $DellCommandConfigureShare"
    }
    $sourcePath = Join-Path $DellCommandConfigureShare 'X86_64\cctk.exe'
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "64-bit Dell Command Configure executable not found: $sourcePath"
    }
    $source = Get-Item -LiteralPath $sourcePath -ErrorAction Stop

    # cctk requires adjacent binaries; stage its extracted directory locally.
    $local = Join-Path $WorkingRoot 'AvDellConfigure'
    Ensure-Folder -Path $local
    Copy-Item -Path (Join-Path $source.DirectoryName '*') -Destination $local -Recurse -Force -ErrorAction Stop
    $cctk = Join-Path $local 'cctk.exe'
    if (-not (Test-Path -LiteralPath $cctk -PathType Leaf)) { throw 'Dell Configure local staging failed.' }

    $before = @{}
    foreach ($option in @('AutoOn', 'AutoOnHr', 'AutoOnMn')) {
        $query = @(& $cctk "--$option" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Dell BIOS $option query failed (exit $LASTEXITCODE): $($query -join ' ')" }
        $before[$option] = $query -join "`n"
    }
    if ($before.AutoOn -match '(?im)^\s*AutoOn\s*=\s*SelectDays\s*:\s*([^\r\n]+)') {
        $days = @($Matches[1] -split '\s*,\s*' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Sort-Object -Unique)
        if (($days -join ',') -eq 'fri,mon,sun,thu,tue,wed' -and
            $before.AutoOnHr -match '(?im)^\s*AutoOnHr\s*=\s*0\s*$' -and
            $before.AutoOnMn -match '(?im)^\s*AutoOnMn\s*=\s*0\s*$') { return 'AlreadyCompliant' }
    }

    # Dell documents SelectDays:Day,Day and one shared hour/minute.
    $desired = '--AutoOn=SelectDays:Sun,Mon,Tue,Wed,Thu,Fri'
    $output = @(& $cctk $desired '--AutoOnHr=0' '--AutoOnMn=0' 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Dell BIOS AutoOn configuration failed (exit $LASTEXITCODE): $($output -join ' ')" }
    $after = @{}
    foreach ($option in @('AutoOn', 'AutoOnHr', 'AutoOnMn')) {
        $readback = @(& $cctk "--$option" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Dell BIOS $option readback failed (exit $LASTEXITCODE): $($readback -join ' ')" }
        $after[$option] = $readback -join "`n"
    }
    if ($after.AutoOn -notmatch '(?im)^\s*AutoOn\s*=\s*SelectDays\s*:\s*([^\r\n]+)') { throw 'Dell BIOS readback did not report SelectDays.' }
    $days = @($Matches[1] -split '\s*,\s*' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Sort-Object -Unique)
    if (($days -join ',') -ne 'fri,mon,sun,thu,tue,wed' -or
        $after.AutoOnHr -notmatch '(?im)^\s*AutoOnHr\s*=\s*0\s*$' -or
        $after.AutoOnMn -notmatch '(?im)^\s*AutoOnMn\s*=\s*0\s*$') {
        throw 'Dell BIOS readback did not match the Sunday/weekday midnight schedule.'
    }
    return 'Configured'
}

function Get-DellCommandConfigureLocalPath {
    param([string]$Purpose = 'DellConfigure')

    if (-not (Test-Path -LiteralPath $DellCommandConfigureShare -PathType Container)) {
        throw "Dell Command Configure share not accessible: $DellCommandConfigureShare"
    }
    $sourcePath = Join-Path $DellCommandConfigureShare 'X86_64\cctk.exe'
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "64-bit Dell Command Configure executable not found: $sourcePath"
    }
    $source = Get-Item -LiteralPath $sourcePath -ErrorAction Stop
    $local = Join-Path $WorkingRoot $Purpose
    Ensure-Folder -Path $local
    Copy-Item -Path (Join-Path $source.DirectoryName '*') -Destination $local -Recurse -Force -ErrorAction Stop
    $cctk = Join-Path $local 'cctk.exe'
    if (-not (Test-Path -LiteralPath $cctk -PathType Leaf)) { throw 'Dell Command Configure local staging failed.' }
    return $cctk
}

function Get-DellCctkOptionValue {
    param(
        [Parameter(Mandatory)][string[]]$Output,
        [Parameter(Mandatory)][string]$OptionName
    )
    $text = $Output -join "`n"
    if ($text -match ("(?im)^\s*{0}\s*=\s*([^\r\n]+)" -f [regex]::Escape($OptionName))) {
        return $Matches[1].Trim()
    }
    return $null
}

function Invoke-DellWakeOnLanPolicy {
    Write-Section 'Dell Wired Wake-on-LAN Policy'
    try {
        $cctk = Get-DellCommandConfigureLocalPath -Purpose 'DellWakeOnLan'
        $selectedOption = $null
        $beforeValue = $null
        foreach ($candidate in @('WakeOnLan', 'WakeOnLan2')) {
            $query = @(& $cctk "--$candidate" 2>&1)
            $queryExitCode = $LASTEXITCODE
            if ($queryExitCode -ne 0) {
                Write-Log ("Dell BIOS option {0} is not available on this model (exit {1})." -f $candidate, $queryExitCode) 'INFO'
                continue
            }
            $value = Get-DellCctkOptionValue -Output $query -OptionName $candidate
            if (-not [string]::IsNullOrWhiteSpace($value)) {
                $selectedOption = $candidate
                $beforeValue = $value
                break
            }
        }
        if (-not $selectedOption) {
            throw 'Neither WakeOnLan nor WakeOnLan2 is exposed by Dell Command Configure on this model.'
        }

        $script:DellWakeOnLan.BiosOption = $selectedOption
        $script:DellWakeOnLan.BiosBefore = $beforeValue
        $wiredEnabledValues = @('LanOnly','LanWlan','LanWithPxeBoot','OnBoard','AddInCard','Enable','Enabled')
        if ($wiredEnabledValues -contains $beforeValue) {
            $script:DellWakeOnLan.BiosAfter = $beforeValue
            $script:DellWakeOnLan.BiosCompliant = $true
            Write-Log ("Dell BIOS {0} already permits wired Wake-on-LAN: {1}." -f $selectedOption, $beforeValue) 'OK'
        }
        else {
            $setOutput = @(& $cctk ("--{0}=LanOnly" -f $selectedOption) 2>&1)
            $setExitCode = $LASTEXITCODE
            if ($setExitCode -ne 0) {
                throw "Dell BIOS $selectedOption could not be set to LanOnly (exit $setExitCode): $($setOutput -join ' ')"
            }
            $verifyOutput = @(& $cctk "--$selectedOption" 2>&1)
            $verifyExitCode = $LASTEXITCODE
            if ($verifyExitCode -ne 0) {
                throw "Dell BIOS $selectedOption readback failed (exit $verifyExitCode): $($verifyOutput -join ' ')"
            }
            $afterValue = Get-DellCctkOptionValue -Output $verifyOutput -OptionName $selectedOption
            if ($wiredEnabledValues -notcontains $afterValue) {
                throw "Dell BIOS Wake-on-LAN readback is not wired-enabled. Expected LanOnly; found '$afterValue'."
            }
            $script:DellWakeOnLan.BiosAfter = $afterValue
            $script:DellWakeOnLan.BiosCompliant = $true
            Write-Log ("Dell BIOS {0} changed from {1} to {2} and verified." -f $selectedOption, $beforeValue, $afterValue) 'OK'
        }

        $adapterResults = New-Object System.Collections.Generic.List[object]
        $physicalAdapters = @(
            Get-NetAdapter -Physical -ErrorAction Stop |
            Where-Object {
                $_.HardwareInterface -and
                (($_.Name + ' ' + $_.InterfaceDescription) -notmatch '(?i)wireless|wi-?fi|wlan|bluetooth|wwan|mobile')
            }
        )
        $script:DellWakeOnLan.EthernetAdapterCount = $physicalAdapters.Count
        if ($physicalAdapters.Count -eq 0) { throw 'No physical Ethernet adapter was detected for Wake-on-LAN verification.' }

        foreach ($adapter in $physicalAdapters) {
            $beforePower = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction Stop
            $beforeMagic = [string]$beforePower.WakeOnMagicPacket
            $status = 'AlreadyEnabled'
            $message = $null
            if ($beforeMagic -notmatch '^(?i:Enabled)$') {
                try {
                    Set-NetAdapterPowerManagement -Name $adapter.Name -WakeOnMagicPacket Enabled -ErrorAction Stop
                    $status = 'Configured'
                }
                catch {
                    $status = 'Failed'
                    $message = $_.Exception.Message
                }
            }
            $afterPower = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction SilentlyContinue
            $afterMagic = if ($afterPower) { [string]$afterPower.WakeOnMagicPacket } else { $null }
            $verified = ($afterMagic -match '^(?i:Enabled)$')
            if (-not $verified -and $status -ne 'Failed') {
                $status = 'Failed'
                $message = 'WakeOnMagicPacket did not verify as Enabled.'
            }
            $adapterResults.Add([pscustomobject]@{
                Name = [string]$adapter.Name
                InterfaceDescription = [string]$adapter.InterfaceDescription
                MacAddress = [string]$adapter.MacAddress
                LinkStatus = [string]$adapter.Status
                WakeOnMagicPacketBefore = $beforeMagic
                WakeOnMagicPacketAfter = $afterMagic
                Verified = [bool]$verified
                Status = $status
                Message = $message
            }) | Out-Null
        }
        # Windows PowerShell 5.1 can throw "Argument types do not match" when a
        # generic List[object] is wrapped directly in @(). Force pipeline
        # enumeration to produce a normal Object[] for telemetry.
        $script:DellWakeOnLan.AdapterResults = @($adapterResults | ForEach-Object { $_ })
        $failedAdapters = @($adapterResults | Where-Object { -not $_.Verified })
        if ($failedAdapters.Count -gt 0) {
            throw ("Wake-on-magic-packet verification failed for {0} physical Ethernet adapter(s)." -f $failedAdapters.Count)
        }
        $adapterWasChanged = @($adapterResults | Where-Object { $_.Status -eq 'Configured' }).Count -gt 0
        $script:DellWakeOnLan.Status = if (($script:DellWakeOnLan.BiosBefore -eq $script:DellWakeOnLan.BiosAfter) -and -not $adapterWasChanged) { 'AlreadyCompliant' } else { 'Configured' }
        $script:DellWakeOnLan.Message = 'Dell BIOS and physical Ethernet adapter Wake-on-LAN settings were verified.'
        Write-Log $script:DellWakeOnLan.Message 'OK'
        Add-YamlAction $script:DellWakeOnLan.Message
    }
    catch {
        $script:DellWakeOnLan.Status = 'Failed'
        $script:DellWakeOnLan.Message = $_.Exception.Message
        Write-Log ("Dell Wake-on-LAN policy failed: {0}" -f $_.Exception.Message) 'WARN'
        Add-RunFailure ("Dell Wake-on-LAN policy: {0}" -f $_.Exception.Message)
    }
}

function Invoke-AvAutoPowerOn {
    if ($script:ComputerName -notmatch '(?i)(^|[-_])AV($|[-_])' -or $SkipAvAutoPowerOn) {
        $script:AvAutoPowerOn.Status = 'Skipped'
        return
    }
    Write-Section 'AV BIOS Auto Power-On'
    $script:AvAutoPowerOn.Vendor = $script:DetectedVendor
    try {
        switch ($script:DetectedVendor) {
            'HP'   { $script:AvAutoPowerOn.Status = Set-HpAvAutoPowerOn }
            'Dell' { $script:AvAutoPowerOn.Status = Set-DellAvAutoPowerOn }
            default { throw "Auto power-on not implemented for vendor $($script:DetectedVendor)." }
        }
        Write-Log "AV BIOS schedule $($script:AvAutoPowerOn.Status): Sunday and Monday-Friday at 00:00; Saturday off." 'OK'
        Add-YamlAction "AV BIOS auto power-on $($script:AvAutoPowerOn.Status): Sunday and Monday-Friday 00:00; Saturday off."
    }
    catch {
        $script:AvAutoPowerOn.Status = 'Failed'
        $script:AvAutoPowerOn.Message = $_.Exception.Message
        Add-RunFailure "AV BIOS auto power-on: $($_.Exception.Message)"
    }
}

# -----------------------------
# Main
# -----------------------------
$finalStatus = 'success'

try {
    Write-Section 'Initialization'

    Ensure-Folder -Path $YamlLogFolder
    Ensure-Folder -Path $WorkingRoot
    Ensure-WorkingFolderPermissions -Path $WorkingRoot

    Move-PreviousScriptLogs

    Ensure-Folder -Path $script:TextLogStagingRoot
    if (Test-Path -LiteralPath $script:WorkingTextLogPath -PathType Leaf) {
        Remove-Item -LiteralPath $script:WorkingTextLogPath -Force -ErrorAction SilentlyContinue
    }

    $yamlName = "{0}-{1}-{2}.yml" -f $script:ComputerName, '05_Weekend_Vendor_Drivers_Update', $script:RunTimestamp
    $yamlPath = Join-Path $YamlLogFolder $yamlName

    Write-Log ("Old script 05 logs are archived under: {0}" -f $script:OldLogsFolder) 'INFO'
    Write-Log ("YAML log will be written to: {0}" -f $yamlPath) 'INFO'
    Write-Log ("Active text log is staged at: {0}" -f $script:WorkingTextLogPath) 'INFO'
    Write-Log ("Completed text log will be published to: {0}" -f $script:TextLogPath) 'INFO'
    Initialize-YamlLog -ComputerName $script:ComputerName -YamlPath $yamlPath
    Initialize-HardwareTelemetry

    Write-Log 'Initializing vendor driver update script...' 'INFO'
    if ($script:InstallAllUpdates) {
        Write-Log 'ALL-UPDATES OVERRIDE ENABLED: BIOS, firmware, storage, chipset, controller, and other normally excluded updates are permitted.' 'WARN'
        Add-YamlAction 'ALL-UPDATES OVERRIDE ENABLED.'
    }
    elseif ($script:InstallBiosFirmware) {
        Write-Log 'BIOS/FIRMWARE OVERRIDE ENABLED: BIOS and firmware updates are permitted; other high-risk driver exclusions remain active.' 'WARN'
        Add-YamlAction 'BIOS/FIRMWARE OVERRIDE ENABLED.'
    }
    else {
        Write-Log 'Safe scheduled-update policy enabled. BIOS, firmware, and boot-critical driver families remain excluded.' 'INFO'
        Add-YamlAction 'Safe scheduled-update policy enabled.'
    }


    Write-Section 'Vendor Detection'
    $script:DetectedVendor = Get-DriverVendor
    Write-Log ("Detected vendor workflow: {0}" -f $script:DetectedVendor) 'INFO'
    Write-Log ("Working root: {0}" -f $WorkingRoot) 'INFO'

    if ($script:DetectedVendor -eq 'HP') {
        Invoke-VendorAdminPasswordCheck HP
        Invoke-HpDellCommandUpdateCleanup
        Invoke-HpNetworkBiosUpdatePolicy
        Invoke-HpWakeOnLanBiosSettings
    }
    elseif ($script:DetectedVendor -eq 'Dell') {
        Invoke-VendorAdminPasswordCheck Dell
    }

    Invoke-AvAutoPowerOn

    if ($script:DetectedVendor -eq 'HP') {
        Invoke-HPPowerShellModuleMaintenance
        Invoke-HPDriverUpdates
    }
    elseif ($script:DetectedVendor -eq 'Dell') {
        Invoke-DellHpSoftwareCleanup
        Invoke-DellWakeOnLanPolicy
        Invoke-DellDriverUpdates
    }
    $script:DriverComparison = Get-DriverComparisonEvidence

}
catch {
    $finalStatus = 'failed'
    Add-RunFailure ("Script failed: {0}" -f $_.Exception.Message)
}
finally {
    Write-Section 'Cleanup'
    Remove-WorkingFolderRobust -Path $WorkingRoot

    if ($script:RunFailures.Count -gt 0 -and $finalStatus -ne 'failed') {
        $finalStatus = 'completed_with_warnings'
    }

    if ($script:RunFailures.Count -gt 0) {
        Write-Log (("{0} driver update completed with one or more failures.") -f $script:DetectedVendor) 'WARN'
    }
    else {
        Write-Log (("{0} driver update script completed successfully.") -f $script:DetectedVendor) 'OK'
    }

    Save-YamlLog -Status $finalStatus
    Write-MaintenanceTelemetry -FinalStatus $finalStatus

    # This must be the final logging action. No Write-Log calls should occur
    # after publication because Elastic may open the completed file immediately.
    Publish-CompletedTextLog
}

if ($finalStatus -eq 'failed') { exit 1 }
elseif ($script:RunFailures.Count -gt 0) { exit 2 }
else { exit 0 }
