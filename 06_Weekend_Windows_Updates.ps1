# TechConsoleForcePatch: 1.0.0
# =====================================================================
# ScriptName: 06_Weekend_Windows_Updates.ps1
# ScriptVersion: 2.3.7
# Deep Freeze: check live status, and protection drivers.
# LastUpdated: 2026-12-15
# Changes: verified module repair and structured failure diagnostics.
# Previous: v2.3.1 targets offered KB5121794 and logs wave decisions and outcomes.
# Previous: v2.2.0 gates 26H2 offers by hostname and Sunday rollout wave.
# Previous: v2.1.14 waits for MSI availability, retries confirmed installer-busy
#          failures, uses direct Microsoft Update snapshots, and retains diagnostics.
# Previous: v2.1.13 clarifies direct automatic restart ownership after installation.
#          Script 15 no longer suppresses this restart.
#          v2.1.12 automatically reboots when required during Sunday 01:00-20:45
#          local maintenance; -NoReboot lets coordinators retain reboot control.
#          v2.1.11 adds explicit -AllowReboot on any day, with thawed-state
#          checks, native exit-code validation, and telemetry before restart.
#          -AllowReboot explicitly permits a manual reboot outside the window.
#          v2.1.10 suppresses unusable COM-backed Category values so telemetry
#           records a real category when available, otherwise null.
#           v2.1.9 normalizes PSWindowsUpdate COM-backed KB/category properties and
#           derives the pre-update count from unique install candidates when the
#           pre-scan reports zero even though Install-WindowsUpdate finds updates.
#          v2.1.8 adds Elastic-ready Windows Update result telemetry including
#          installed, failed, remaining, and skipped/deferred update details.
#          v2.1.7 uses Maintenance.Framework v2.4 staged text logging.
# Purpose: Installs Microsoft/Windows updates using PSWindowsUpdate,
#          records detailed YAML and Elastic-compatible JSON telemetry,
#          validates update compliance before and after installation,
#          and optionally reboots after the completed update pass.
# Usage:   .\06_Weekend_Windows_Updates.ps1 -AllowReboot
#          Default: automatic required restart Sunday 01:00-20:45 local time.
#          -AllowReboot permits a manual restart on any day. -NoReboot suppresses it.
#          This script performs one update pass; it does not resume itself.
#          Keep Deep Freeze thawed through installation and restart.
# =====================================================================

[CmdletBinding()]
param(
    [switch]$ResetWUComponentsFirst = $false,
    [ValidateRange(30,3600)][int]$InstallerWaitSeconds = 600,
    [ValidateRange(0,3)][int]$InstallerBusyRetryCount = 2,
    [switch]$AllowReboot,
    [switch]$NoReboot,
    [ValidateRange(30,3600)][int]$RebootDelaySeconds = 60,
    [int]$OperationTimeoutSeconds = 1800,
    [string]$LogFolder = "$env:SystemDrive\Logs"
,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
if ($AllowReboot -and $NoReboot) { throw '-AllowReboot and -NoReboot cannot be combined.' }

$script:ScriptName       = '06_Weekend_Windows_Updates.ps1'
$script:ScriptVersion    = '2.3.7'
$script:RunId            = [guid]::NewGuid().Guid
$script:RunStart         = Get-Date
$script:ComputerName     = $env:COMPUTERNAME
$script:Domain           = $env:USERDOMAIN
$script:YamlLogPath      = $null
$script:RuntimeLogPath   = $null
$script:PublishedLogPath = $null
$script:LogSession       = $null
$script:TelemetryPath    = Join-Path $LogFolder 'Maintenance-Telemetry.ndjson'
$script:LatestJsonPath   = Join-Path $LogFolder '06_Weekend_Windows_Updates.latest.json'
$script:ActionHistory    = New-Object System.Collections.Generic.List[object]
$script:RawUpdateLines   = New-Object System.Collections.Generic.List[string]
$script:UpdateEntries    = New-Object System.Collections.Generic.List[object]
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:OverallResult    = 'Initializing'
$script:ExitCode         = 0
$script:FailureMessage   = $null
$script:RebootInitiated  = $false
$script:RebootRequested = $false
$script:ShutdownExitCode = $null
$requestReboot = $false
$script:RebootBefore     = $null
$script:RebootAfter      = $null
$script:ModuleVersion    = $null
$script:BuildBefore      = $null
$script:BuildAfter       = $null
$script:LastUpdateBefore = $null
$script:LastUpdateAfter  = $null
$script:Wave26 = [ordered]@{
    Cap=100; Bucket=$null; ScheduledPercent=$null; SourceBuildEligible=$null
    InWave=$null; InWindow=$null; Allowed=$false; Decision='NotEvaluated'
    OfferedBefore=$null; TargetRequested=$false; Outcome='NotAttempted'
    ObservedLocal=$null
}
$script:UpdatesBefore    = @()
$script:UpdatesAfter     = @()
$script:ResetResult      = [ordered]@{
    Requested = [bool]$ResetWUComponentsFirst
    Completed = $false
    ServicesStopped = @()
    ServicesStarted = @()
    ServiceFailures = @()
    FoldersCleared = @()
    FolderFailures = @()
    RegistryKeysRemoved = @()
    RegistryFailures = @()
}

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogFolder

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 06 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}


# Normalizes either a PowerShell array or a generic .NET collection into a
# plain PowerShell Object[] for Windows PowerShell 5.1 compatibility.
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

function ConvertTo-NormalArray {
    [CmdletBinding()]
    param(
        [AllowNull()]
        $InputObject
    )

    if ($null -eq $InputObject) {
        return @()
    }

    return @(
        $InputObject | ForEach-Object { $_ }
    )
}

function Ensure-Folder {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-ImmediateRuntimeLog {
    param([Parameter(Mandatory)][string]$Line)
    try {
        if ($script:RuntimeLogPath) {
            $activeLogDirectory = Split-Path -Parent $script:RuntimeLogPath
            Ensure-Folder -Path $activeLogDirectory
            Add-Content -LiteralPath $script:RuntimeLogPath -Value $Line -Encoding UTF8
        }
    }
    catch {}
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
    if ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }

    $script:ActionHistory.Add([pscustomobject]@{
        Time = $timestamp
        Level = $normalizedLevel
        Message = $Message
    }) | Out-Null

    Write-ImmediateRuntimeLog -Line $line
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

function ConvertTo-YamlSafeValue {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $Value.ToString().ToLowerInvariant() }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        return [string]$Value
    }

    $text = [string]$Value
    $text = $text -replace "`r", ' '
    $text = $text -replace "`n", ' '
    $text = $text -replace '"', '\"'
    return '"' + $text + '"'
}

function Initialize-Logging {
    Ensure-Folder -Path $LogFolder

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogFolder `
        -AdditionalPatterns @(
            '06_Weekend_Windows_Updates.log',
            '*-06_Weekend_Windows_Updates-*.log'
        ) | Out-Null

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogFolder `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $script:ComputerName `
        -Timestamp $script:RunStart

    $script:RuntimeLogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath

    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $base = "$($script:ComputerName)-WindowsUpdates-$stamp"
    $script:YamlLogPath = Join-Path $LogFolder "$base.yaml"

    Set-Content -LiteralPath $script:RuntimeLogPath -Encoding UTF8 -Value @(
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Runtime log initialized in staging.",
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Run ID: $($script:RunId)",
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Completed log publish path: $($script:PublishedLogPath)"
    )
}

function Get-WindowsBuildSnapshot {
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        return [pscustomobject]@{
            Caption = $os.Caption
            Version = $os.Version
            BuildNumber = $os.BuildNumber
            UBR = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name UBR -ErrorAction SilentlyContinue).UBR
            DisplayVersion = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name DisplayVersion -ErrorAction SilentlyContinue).DisplayVersion
        }
    }
    catch {
        Write-Log "Unable to collect Windows build information: $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Get-LastSuccessfulUpdate {
    try {
        $hotfix = Get-HotFix -ErrorAction Stop |
            Where-Object { $_.InstalledOn } |
            Sort-Object InstalledOn -Descending |
            Select-Object -First 1

        if ($hotfix) {
            return [pscustomobject]@{
                KB = $hotfix.HotFixID
                InstalledOn = $hotfix.InstalledOn
                Description = $hotfix.Description
            }
        }
    }
    catch {
        Write-Log "Unable to determine the latest installed hotfix: $($_.Exception.Message)" 'WARN'
    }
    return $null
}

function Get-PendingRebootState {
    $reasons = New-Object System.Collections.Generic.List[string]

    $checks = @(
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; Reason='ComponentBasedServicing' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Reason='WindowsUpdate' },
        @{ Path='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'; Name='PendingFileRenameOperations'; Reason='PendingFileRenameOperations' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Updates'; Name='UpdateExeVolatile'; Reason='UpdateExeVolatile' }
    )

    foreach ($check in $checks) {
        try {
            if ($check.ContainsKey('Name')) {
                $value = (Get-ItemProperty -LiteralPath $check.Path -Name $check.Name -ErrorAction SilentlyContinue).($check.Name)
                if ($null -ne $value -and "$value" -ne '' -and "$value" -ne '0') {
                    $reasons.Add($check.Reason) | Out-Null
                }
            }
            elseif (Test-Path -LiteralPath $check.Path) {
                $reasons.Add($check.Reason) | Out-Null
            }
        }
        catch {}
    }

    try {
        if (Get-Command -Name Get-WURebootStatus -ErrorAction SilentlyContinue) {
            if ([bool](Get-WURebootStatus -Silent -ErrorAction SilentlyContinue)) {
                $reasons.Add('PSWindowsUpdate') | Out-Null
            }
        }
    }
    catch {}

    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo
        if ([bool]$sysInfo.RebootRequired) {
            $reasons.Add('Microsoft.Update.SystemInfo') | Out-Null
        }
    }
    catch {}

    $unique = @($reasons | Sort-Object -Unique)
    return [pscustomobject]@{
        Required = ($unique.Count -gt 0)
        Reasons = $unique
    }
}


$script:WUStage='Startup'
$script:WURepair='NotNeeded'
$script:WUError=$null
$script:WUModulePath=$null
$script:WUInitialError=$null
function Get-LabWUFailure($Record) {
    $msg=$Record.Exception.Message
    $class=switch -Regex ($msg) {
        'DFC=1\)' {'Frozen';break}
        'DFC is unavailable' {'DfcMissing';break}
        'Deep Freeze|DFC=' {'FreezeCheckUnknown';break}
        'NuGet' {'NuGet';break}
        'expected range' {'RangeException';break}
        default {$script:WUStage}
    }
    $inner=if($Record.Exception.InnerException){$Record.Exception.InnerException.Message}
    [ordered]@{Stage=$script:WUStage;Kind=$class;Command=[string]$Record.InvocationInfo.MyCommand
      Line=$Record.InvocationInfo.ScriptLineNumber;ExceptionType=$Record.Exception.GetType().FullName
      HResult=('0x{0:X8}' -f $Record.Exception.HResult);InnerMessage=$inner
      ErrorId=$Record.FullyQualifiedErrorId;Stack=[string]$Record.ScriptStackTrace}
}
function Import-LabVerifiedWU {
    $m=Get-Module -ListAvailable -Name PSWindowsUpdate | Where-Object { $_.ModuleBase -like "$env:ProgramFiles\WindowsPowerShell\Modules\PSWindowsUpdate\*" } | Sort-Object Version -Descending | Select-Object -First 1
    if(!$m){throw 'Machine-wide PSWindowsUpdate manifest unavailable'}
    $manifest=Join-Path $m.ModuleBase 'PSWindowsUpdate.psd1'
    $dll=Join-Path $m.ModuleBase 'PSWindowsUpdate.dll'
    if(!(Test-Path -LiteralPath $dll -PathType Leaf)){throw 'PSWindowsUpdate.dll unavailable'}
    $null=Test-ModuleManifest -Path $manifest -ErrorAction Stop
    Import-Module -Name $manifest -Global -Force -ErrorAction Stop
    foreach($name in 'Get-WindowsUpdate','Install-WindowsUpdate'){
        $cmd=Get-Command $name -Module PSWindowsUpdate -ErrorAction Stop | Select-Object -First 1
        if(!$cmd){throw "Missing PSWindowsUpdate command $name"}
    }
    $script:WUModulePath=$manifest
    $script:ModuleVersion=$m.Version.ToString()
}
function Ensure-PSWindowsUpdate {
    $script:WUStage='ModuleValidation'
    try { Import-LabVerifiedWU; return } catch { $script:WUInitialError=$_.Exception.Message;Write-Log $script:WUInitialError 'WARN' }
    $script:WURepair='CheckingDefender'
    $log='Microsoft-Windows-Windows Defender/Operational'
    $null=Get-WinEvent -ListLog $log -ErrorAction Stop
    try {
        $hits=@(Get-WinEvent -FilterHashtable @{LogName=$log;Id=1116,1117,1121,1123;StartTime=(Get-Date).AddDays(-7)} -ErrorAction Stop | Where-Object { $_.Message -match 'PSWindowsUpdate' -or $_.ToXml() -match 'PSWindowsUpdate' })
    } catch { if($_.FullyQualifiedErrorId -notlike 'NoMatchingEventsFound*'){throw};$hits=@() }
    if($hits.Count){$script:WURepair='SecurityReview';throw 'Recent Defender event references PSWindowsUpdate. Review before repair.'}
    $script:WUStage='ModuleRepair'
    $script:WURepair='ValidatingSource'
    $repo=Get-PSRepository -Name PSGallery -ErrorAction Stop
    if($repo.SourceLocation.TrimEnd('/') -ne 'https://www.powershellgallery.com/api/v2'){throw 'Unexpected PSGallery source'}
    $last=Get-Module -Name PSWindowsUpdate -ListAvailable | Sort-Object Version -Descending | Select-Object -First 1
    if($last -and $last.Version -gt [version]'2.2.1.5'){throw 'Newer PSWindowsUpdate detected. Automatic downgrade refused.'}
    [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $script:WURepair='NuGetValidation'
    if(!(Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue | Where-Object { [version]$_.Version -ge [version]'2.8.5.201' })){
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope AllUsers -ForceBootstrap -Force -Confirm:$false -ErrorAction Stop | Out-Null
    }
    Import-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction Stop | Out-Null
    $script:WURepair='Installing'
    Install-Module -Repository PSGallery -Name PSWindowsUpdate -RequiredVersion 2.2.1.5 -Scope AllUsers -Force -Confirm:$false -ErrorAction Stop
    $script:WURepair='Revalidating'
    Import-LabVerifiedWU
    $script:WURepair='Verified'
}
function Convert-WUItem {
    param(
        [Parameter(Mandatory)][object]$Item,
        [string]$Phase
    )

    $props = $Item.PSObject.Properties.Name

    function Convert-WUValueToText {
        param(
            [object]$Value,
            [ValidateSet('Generic','KB','Category')]
            [string]$Kind = 'Generic'
        )

        if ($null -eq $Value) { return $null }

        # Normal scalar values.
        if ($Value -is [string] -or $Value.GetType().IsPrimitive -or $Value -is [decimal]) {
            $s = [string]$Value
            if ($s -eq 'System.__ComObject') { return $null }
            if ([string]::IsNullOrWhiteSpace($s)) { return $null }
            return $s.Trim()
        }

        # PSWindowsUpdate frequently exposes KBArticleIDs and Categories through
        # COM collections. Enumerate them instead of stringifying the COM wrapper.
        $parts = New-Object System.Collections.Generic.List[string]

        try {
            foreach ($entry in $Value) {
                if ($null -eq $entry) { continue }

                $candidate = $null

                if ($Kind -eq 'Category') {
                    try {
                        if ($entry.PSObject.Properties.Name -contains 'Name') {
                            $candidate = [string]$entry.Name
                        }
                    }
                    catch { }
                }

                if ([string]::IsNullOrWhiteSpace($candidate)) {
                    try { $candidate = [string]$entry } catch { $candidate = $null }
                }

                if (
                    -not [string]::IsNullOrWhiteSpace($candidate) -and
                    $candidate -notmatch 'System\.__ComObject'
                ) {
                    $parts.Add($candidate.Trim()) | Out-Null
                }
            }
        }
        catch { }

        if ($parts.Count -gt 0) {
            return (($parts | Select-Object -Unique) -join ', ')
        }

        # Some COM values expose a Name directly instead of being enumerable.
        if ($Kind -eq 'Category') {
            try {
                if ($Value.PSObject.Properties.Name -contains 'Name') {
                    $name = [string]$Value.Name
                    if (
                        -not [string]::IsNullOrWhiteSpace($name) -and
                        $name -notmatch 'System\.__ComObject'
                    ) {
                        return $name.Trim()
                    }
                }
            }
            catch { }
        }

        # Never allow the COM wrapper type name into Elastic telemetry.
        try {
            $fallback = [string]$Value
            if (
                -not [string]::IsNullOrWhiteSpace($fallback) -and
                $fallback -notmatch 'System\.__ComObject'
            ) {
                return $fallback.Trim()
            }
        }
        catch { }

        return $null
    }

    function Get-FirstPropertyValue {
        param(
            [string[]]$Names,
            [ValidateSet('Generic','KB','Category')]
            [string]$Kind = 'Generic'
        )

        foreach ($name in $Names) {
            if ($props -contains $name -and $null -ne $Item.$name) {
                $value = Convert-WUValueToText -Value $Item.$name -Kind $Kind
                if (-not [string]::IsNullOrWhiteSpace($value)) {
                    return $value
                }
            }
        }

        return $null
    }

    $title = Get-FirstPropertyValue -Names @('Title','KBArticleTitle')
    $kb = Get-FirstPropertyValue -Names @('KB','KBArticleIDs','KBArticleID') -Kind 'KB'
    $size = Get-FirstPropertyValue -Names @('Size','MaxDownloadSize')
    $status = Get-FirstPropertyValue -Names @('Status','Result','UpdateState')
    $result = Get-FirstPropertyValue -Names @('Result','Status','HResult')
    $category = Get-FirstPropertyValue -Names @('Categories','Category','CategoryNames') -Kind 'Category'

    # Defensive cleanup for cases where a COM collection stringifies into multiple
    # wrapper names such as "System.__ComObject System.__ComObject".
    if (
        -not [string]::IsNullOrWhiteSpace($category) -and
        $category -match 'System\.__ComObject'
    ) {
        $category = $null
    }

    # If a KB-style property is still just a non-KB artifact, discard it.
    if (
        -not [string]::IsNullOrWhiteSpace($kb) -and
        $kb -notmatch '(?i)\bKB\d+\b'
    ) {
        $kb = $null
    }

    if ([string]::IsNullOrWhiteSpace($title) -and [string]::IsNullOrWhiteSpace($kb)) {
        return $null
    }

    return [pscustomobject]@{
        Severity = $(try { [string]$Item.MsrcSeverity } catch { $null })
        UpdateId = $(try { [string]$Item.Identity.UpdateID } catch { $null })
        Phase = $Phase
        Title = $title
        KB = $kb
        Size = $size
        Category = $category
        Status = $status
        Result = $result
        Source = 'MicrosoftUpdate'
    }
}

$script:P4BeforeOK=$false
$script:P4AfterOK=$false
function Get-AvailableUpdateSnapshot {
    param([Parameter(Mandatory)][string]$Phase)

    Write-Log "Scanning for available updates ($Phase)..." 'INFO'
    $items = @()

    try {
        # Use the same Microsoft Update service as the install pass. Read the
        # COM collection directly: do not depend on PSWindowsUpdate pipeline output.
        $session = New-Object -ComObject Microsoft.Update.Session
        $searcher = $session.CreateUpdateSearcher()
        $searcher.ServerSelection = 3
        $searcher.ServiceID = '7971f918-a847-4430-9279-4a52d1efe18d'
        $delays=@(30,60)
        for($attempt414=0;;$attempt414++){
            try {
                $search = $searcher.Search('IsInstalled=0 and IsHidden=0')
                break
            } catch {
                $cause=$_.Exception.GetBaseException()
                $hr=$cause.HResult.ToString('X8')
                if ($env:EXAMPLE_SCAN414 -notmatch '^[0-9a-f]{32}$' -or $attempt414 -ge 2 -or
                    ($cause -isnot [TimeoutException] -and $hr -notin '80072EE2','80072EE7','80072EFD','80072EFE','8024402C','8024401C')) {throw}
                $pause=$delays[$attempt414]
                $future=(Get-Date).AddSeconds($pause)
                if ($future.DayOfWeek -ne 'Sunday' -or $future.TimeOfDay -ge [timespan]'20:45:00'){throw}
                Write-Log "SCAN_RETRY414 $Phase $hr waiting $pause seconds" 'WARN'
                Start-Sleep -Seconds $pause
                $now414=Get-Date
                if ($now414.DayOfWeek -ne 'Sunday' -or $now414.TimeOfDay -ge [timespan]'20:45:00'){throw}
                $policy414=Get-MaintenancePolicy -Path 'C:\Scripts\Maintenance.Policy.json' -ErrorAction Stop
                if (!(Test-MaintenanceWindow -ScriptName '06_Weekend_Windows_Updates.ps1' -Policy $policy414).Allowed){throw}
                try {
                    $path414=Join-Path ([Environment]::GetFolderPath('ProgramFiles')) ('ExampleMaintenanceQueue\'+$now414.ToString('yyyy-MM-dd')+'\'+$env:EXAMPLE_SCAN414+'.retry')
                    [IO.File]::AppendAllText($path414,($Phase+' '+$hr+' '+[datetime]::UtcNow.ToString('o')+[Environment]::NewLine))
                }catch{Write-Log 'Retry reporting unavailable' 'WARN'}
            }
        }
        if ([int]$search.ResultCode -ne 2) { throw "Microsoft Update scan result: $($search.ResultCode)" }
        $results = @(for ($i = 0; $i -lt $search.Updates.Count; $i++) { $search.Updates.Item($i) })
        foreach ($item in $results) {
            $converted = Convert-WUItem -Item $item -Phase $Phase
            if ($converted) {
                try {
                    $kind=switch ([int]$item.Type) {1 {'Software'} 2 {'Driver'} default {'Unknown'}}
                    $converted | Add-Member -Force -NotePropertyName P4Kind -NotePropertyValue $kind
                    if ($kind -eq 'Driver') {
                        $converted | Add-Member -Force -NotePropertyName P4DriverModel -NotePropertyValue ([string]$item.DriverModel)
                        $converted | Add-Member -Force -NotePropertyName P4DriverDate -NotePropertyValue (([datetime]$item.DriverVerDate).ToString('yyyy-MM-dd'))
                    }
                } catch {}
                $items += $converted
            }
        }

        Write-Log "Available updates found during $Phase scan: $($items.Count)" 'INFO'
    }
    catch {
        Write-Log "The $Phase update scan failed: $($_.Exception.Message)" 'ERROR'
        throw
    }

    return (ConvertTo-NormalArray -InputObject $items)
}

function Reset-WUComponentsSafe {
    Write-Log 'Resetting Windows Update components...' 'INFO'
    $services = @('wuauserv','bits','cryptsvc','msiserver')

    foreach ($serviceName in $services) {
        try {
            $service = Get-Service -Name $serviceName -ErrorAction Stop
            if ($service.Status -ne 'Stopped') {
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
            }
            $script:ResetResult.ServicesStopped += $serviceName
        }
        catch {
            $script:ResetResult.ServiceFailures += "Stop ${serviceName}: $($_.Exception.Message)"
            Write-Log "Failed to stop ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }

    Start-Sleep -Seconds 3

    $registryKeys = @(
        'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UpdatePolicy',
        'HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Update'
    )

    foreach ($key in $registryKeys) {
        try {
            $psPath = 'Registry::' + $key
            if (Test-Path -LiteralPath $psPath) {
                & reg.exe delete $key /f | Out-Null
                if ($LASTEXITCODE -eq 0) {
                    $script:ResetResult.RegistryKeysRemoved += $key
                }
                else {
                    throw "reg.exe returned $LASTEXITCODE"
                }
            }
        }
        catch {
            $script:ResetResult.RegistryFailures += "${key}: $($_.Exception.Message)"
            Write-Log "Failed to remove registry key ${key}: $($_.Exception.Message)" 'WARN'
        }
    }

    foreach ($folder in @("$env:SystemRoot\SoftwareDistribution","$env:SystemRoot\System32\catroot2")) {
        try {
            if (Test-Path -LiteralPath $folder) {
                Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction Stop
                $script:ResetResult.FoldersCleared += $folder
            }
        }
        catch {
            $script:ResetResult.FolderFailures += "${folder}: $($_.Exception.Message)"
            Write-Log "Failed to clear ${folder}: $($_.Exception.Message)" 'WARN'
        }
    }

    foreach ($serviceName in $services) {
        try {
            Start-Service -Name $serviceName -ErrorAction Stop
            $script:ResetResult.ServicesStarted += $serviceName
        }
        catch {
            $script:ResetResult.ServiceFailures += "Start ${serviceName}: $($_.Exception.Message)"
            Write-Log "Failed to start ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }

    $script:ResetResult.Completed = ($script:ResetResult.ServiceFailures.Count -eq 0)
    Write-Log 'Windows Update component reset completed.' 'OK'
}

# Set this to 0 on the deployment copy to pause new 26H2 installations.
# A value between 1 and 100 caps cumulative eligibility at that percentage.
$script:Rollout26H2Cap = 100

function Get-26H2RolloutDecision {
    param([string]$ComputerName, [datetime]$Now, $Build)
    $start = [datetime]::new(2026,12,6)
    $thresholds = @(1,5,15,30,45,60,80,100)
    $days = ($Now.Date - $start).Days
    $threshold = 0
    if ($days -ge 0) {
        $week = [int][math]::Min(7,[math]::Floor($days / 7))
        $threshold = [math]::Min($script:Rollout26H2Cap,$thresholds[$week])
    }
    $bucket = 101
    if (-not [string]::IsNullOrWhiteSpace($ComputerName)) {
        $sha = [Security.Cryptography.SHA256]::Create()
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes($ComputerName.Trim().ToUpperInvariant())
            $hash = $sha.ComputeHash($bytes)
            $bucket = 1 + ((256 * [int]$hash[0] + [int]$hash[1]) % 100)
        } finally { $sha.Dispose() }
    }
    $window = $Now.DayOfWeek -eq 'Sunday' -and $Now.TimeOfDay -ge [timespan]'01:00:00' -and $Now.TimeOfDay -lt [timespan]'20:45:00'
    $source = $Build.Caption -match 'Windows 11' -and $Build.BuildNumber -in @('26100','26200')
    $reason=if ($Build.BuildNumber -eq '26300') {'Already26H2'}
        elseif (!$source) {'OtherSourceBuild'}
        elseif ($bucket -gt $threshold) {'DeferredByWave'}
        elseif (!$window) {'OutsideSundayWindow'}
        else {'Selected'}
    [pscustomobject]@{ Bucket=$bucket; Percent=$threshold; Allow=($reason -eq 'Selected')
        Source=$source; Window=$window; Reason=$reason }
}

function Test-Lab26Offer {
    param($Row)
    if (!$Row) { return $false }
    return ([string]$Row.KB -match '(?i)\b(?:KB)?5121794\b' -or
        [string]$Row.Title -match '(?i)\bKB5121794\b|^Windows 11,? (?:version )?26H2\b|feature update.*26H2|enablement package.*26H2|26H2.*enablement package')
}

function Set-Lab26Decision {
    $now=Get-Date
    $d=Get-26H2RolloutDecision -ComputerName $script:ComputerName -Now $now -Build $script:BuildBefore
    $w=$script:Wave26
    $w.ObservedLocal=$now.ToString('o')
    $w.Cap=$script:Rollout26H2Cap
    $w.Bucket=$d.Bucket
    $w.ScheduledPercent=$d.Percent
    $w.SourceBuildEligible=$d.Source
    $w.InWave=($d.Source -and $d.Bucket -le $d.Percent)
    $w.InWindow=$d.Window
    $w.Decision=$d.Reason
    return $d
}

function Assert-Lab26Thawed {
    try { Assert-UpdateRebootThawed }
    catch {
        $script:Wave26.Decision='ThawCheckFailed'
        $script:Wave26.Allowed=$false
        throw
    }
}

function Invoke-WindowsUpdateInstallPass {
    param([string[]]$OnlyKB = @())
    Write-Log 'Starting Windows Update installation job...' 'INFO'

    $decision=Set-Lab26Decision
    if ($decision.Allow) { Assert-Lab26Thawed }
    $script:Wave26.Allowed=$decision.Allow
    $target=($decision.Allow -and !$OnlyKB.Count -and $script:Wave26.OfferedBefore)
    if ($target) {
        $script:Wave26.TargetRequested=$true
        Write-Log '26H2: requesting applicable 26H2 enablement update through Microsoft Update.' 'INFO'
    }
    Write-Log "26H2 rollout: bucket=$($decision.Bucket); eligible percent=$($decision.Percent); allow feature offer=$($decision.Allow)." 'INFO'
    $byKB=(@($script:UpdatesBefore | Where-Object { $_.KB -match '\b(?:KB)?5121794\b' }).Count -gt 0)
    $job = Start-Job -ArgumentList $OnlyKB,$decision.Allow,$target,$byKB,$script:WUModulePath -ScriptBlock {
        param([string[]]$OnlyKB, [bool]$Allow26H2, [bool]$TargetKB, [bool]$UseKB,[string]$VerifiedPath)
        $ErrorActionPreference = 'Stop'
        Import-Module -Name $VerifiedPath -Force -ErrorAction Stop
        $arguments = @{MicrosoftUpdate=$true;AcceptAll=$true;IgnoreReboot=$true;Verbose=$true}
        if ($OnlyKB.Count -gt 0) { $arguments.KBArticleID = $OnlyKB }
        if ($Allow26H2 -and $TargetKB) {
            try {
                $match26='(?i)\bKB5121794\b|^Windows 11,? (?:version )?26H2\b|feature update.*26H2|enablement package.*26H2|26H2.*enablement package'
                $targetArgs=@{MicrosoftUpdate=$true;AcceptAll=$true;IgnoreReboot=$true;Verbose=$true}
                if ($UseKB) { $targetArgs.KBArticleID='KB5121794' }
                else { $targetArgs.Title=$match26 }
                Install-WindowsUpdate @targetArgs -ErrorAction Stop *>&1
                if ($UseKB) { $arguments.NotKBArticleID='KB5121794' }
                else { $arguments.NotTitle=$match26 }
            } catch {
                Write-Warning "Targeted 26H2 request failed: $($_.Exception.Message). Continuing normal scan." 3>&1
            }
        }
        if (-not $Allow26H2) {
            $arguments.NotKBArticleID = 'KB5121794'
            $arguments.NotTitle = '(?i)(?:^Windows 11,? (?:version )?26H2(?:\s|$|[,(])|feature update.*26H2|enablement package.*26H2|26H2.*enablement package|KB5121794)'
        }
        Install-WindowsUpdate @arguments *>&1
    }

    $poll = 5
    $heartbeat = 60
    $elapsed = 0
    $completed = $false

    while (-not $completed -and $elapsed -lt $OperationTimeoutSeconds) {
        $state = (Get-Job -Id $job.Id).State
        if ($state -in @('Completed','Failed','Stopped')) {
            $completed = $true
            break
        }

        Start-Sleep -Seconds $poll
        $elapsed += $poll

        if (($elapsed % $heartbeat) -eq 0) {
            Write-Log "Windows Update job is still running after $elapsed seconds. State: $state" 'INFO'
        }
    }

    if (-not $completed) {
        Write-Log "Windows Update exceeded the timeout of $OperationTimeoutSeconds seconds." 'ERROR'
        Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
        Remove-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
        throw "Install-WindowsUpdate exceeded timeout of $OperationTimeoutSeconds seconds."
    }

    $jobState = $job.State
    $jobReason = $job.ChildJobs[0].JobStateInfo.Reason
    $results = @(Receive-Job -Job $job -ErrorAction SilentlyContinue)
    Remove-Job -Job $job -ErrorAction SilentlyContinue | Out-Null

    foreach ($item in $results) {
        $line = [string]$item
        if (-not [string]::IsNullOrWhiteSpace($line)) {
            $script:RawUpdateLines.Add($line) | Out-Null
            Write-ImmediateRuntimeLog -Line $line
        }

        $converted = Convert-WUItem -Item $item -Phase 'Install'
        if ($converted) {
            $script:UpdateEntries.Add($converted) | Out-Null

            $kb = if ([string]::IsNullOrWhiteSpace([string]$converted.KB)) { 'No KB listed' } else { [string]$converted.KB }
            $title = if ([string]::IsNullOrWhiteSpace([string]$converted.Title)) { 'Untitled update' } else { [string]$converted.Title }
            $status = if ([string]::IsNullOrWhiteSpace([string]$converted.Status)) { 'Unknown' } else { [string]$converted.Status }
            $result = if ([string]::IsNullOrWhiteSpace([string]$converted.Result)) { 'Unknown' } else { [string]$converted.Result }
            $size = if ([string]::IsNullOrWhiteSpace([string]$converted.Size)) { 'Unknown' } else { [string]$converted.Size }
            $category = if ([string]::IsNullOrWhiteSpace([string]$converted.Category)) { 'Unknown' } else { [string]$converted.Category }
            $level = if ($result -match 'Failed|Error' -or $status -match 'Failed|Error') { 'ERROR' } `
                elseif ($result -match 'Installed|Succeeded|Success' -or $status -match 'Installed|Succeeded|Success') { 'SUCCESS' } `
                else { 'INFO' }

            Write-Log ("Windows Update result: KB={0} | Title={1} | Status={2} | Result={3} | Size={4} | Category={5}" -f `
                $kb, $title, $status, $result, $size, $category) $level
        }
    }

    if ($jobState -eq 'Failed') {
        $message = if ($jobReason) { $jobReason.Message } else { 'The update job failed without a detailed reason.' }
        throw $message
    }

    if ($results.Count -eq 0) {
        Write-Log 'Install-WindowsUpdate returned no update objects.' 'WARN'
    }
    else {
        Write-Log "Windows Update job returned $($results.Count) output objects; installation status is reported separately." 'INFO'
    }
}



function Test-WindowsInstallerBusy {
    $mutex = $null
    $owned = $false
    try {
        try { $mutex = [Threading.Mutex]::OpenExisting('Global\_MSIExecute') }
        catch [Threading.WaitHandleCannotBeOpenedException] { return $false }
        try { $owned = $mutex.WaitOne(0) }
        catch [Threading.AbandonedMutexException] { $owned = $true }
        return (-not $owned)
    }
    finally {
        if ($owned -and $mutex) { $mutex.ReleaseMutex() }
        if ($mutex) { $mutex.Dispose() }
    }
}

function Wait-WindowsInstallerAvailable {
    $deadline = (Get-Date).AddSeconds($InstallerWaitSeconds)
    while (Test-WindowsInstallerBusy) {
        if ((Get-Date) -ge $deadline) {
            throw "Windows Installer remained busy for $InstallerWaitSeconds seconds; no installer was stopped."
        }
        Write-Log 'Windows Installer is busy; waiting 10 seconds before checking again.' 'INFO'
        Start-Sleep -Seconds 10
    }
}

function Install-AvailableWindowsUpdates {
    $onlyKB = @()
    for ($attempt = 0; $attempt -le $InstallerBusyRetryCount; $attempt++) {
        Wait-WindowsInstallerAvailable
        $attemptStart = Get-Date
        $firstEntry = $script:UpdateEntries.Count
        Invoke-WindowsUpdateInstallPass -OnlyKB $onlyKB
        $attemptEnd = Get-Date
        $failed = @($script:UpdateEntries | Select-Object -Skip $firstEntry |
            Where-Object { $_.Result -match 'Failed|Error' -or $_.Status -match 'Failed|Error' })
        if ($failed.Count -eq 0) { break }

        # PSWindowsUpdate may expose only "Failed", hiding native MSI 1618.
        # Retain WU diagnostics and correlate the native error with this attempt
        # and the exact update ID discovered beside the failed KB title.
        $diagnostic = Join-Path $LogFolder ("06-WU-Diagnostic-{0}-Attempt{1}.log" -f $script:RunId,($attempt + 1))
        $retryKB = @()
        try {
            Get-WindowsUpdateLog -LogPath $diagnostic -ErrorAction Stop | Out-Null
            $lines = @(Get-Content -LiteralPath $diagnostic | Where-Object {
                if ($_ -match '^(d{4}/d{2}/d{2} d{2}:d{2}:d{2})') {
                    $time = [datetime]::ParseExact($Matches[1],'yyyy/MM/dd HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture)
                    $time -ge $attemptStart.AddSeconds(-1) -and $time -le $attemptEnd
                }
            })
            foreach ($failure in $failed) {
                if ([string]::IsNullOrWhiteSpace($failure.KB)) { continue }
                $ids = @($lines | Where-Object { $_ -match [regex]::Escape($failure.KB) } |
                    ForEach-Object {
                        if ($_ -match '(?i)UpdateIds*=s*([0-9a-f-]{36})') { $Matches[1] }
                    } | Select-Object -Unique)
                foreach ($id in $ids) {
                    $busy = @($lines | Where-Object {
                        $_ -match [regex]::Escape($id) -and
                        $_ -match '(?i)(?:unmapped result|error code)s*=s*0x0*652'
                    })
                    if ($busy.Count -gt 0) {
                        $retryKB += [string]$failure.KB
                        Write-Log "INSTALLER_BUSY|KB=$($failure.KB)|NativeCode=1618|Attempt=$($attempt + 1)|Diagnostic=$diagnostic" 'WARN'
                        break
                    }
                }
            }
        }
        catch { Write-Log "Failure diagnostics unavailable; no unconfirmed retry: $($_.Exception.Message)" 'WARN' }
        $retryKB = @($retryKB | Select-Object -Unique)
        if ($retryKB.Count -eq 0 -or $attempt -ge $InstallerBusyRetryCount) { break }
        $onlyKB = $retryKB
        Write-Log ("Retrying installer-busy updates only: {0}. Retry {1}/{2}." -f ($onlyKB -join ','),($attempt + 1),$InstallerBusyRetryCount) 'WARN'
        Start-Sleep -Seconds 15
    }
}

function Get-UpdateIdentityKey {
    param([Parameter(Mandatory)][object]$Update)

    $kb = [string]$Update.KB
    $title = [string]$Update.Title

    if (-not [string]::IsNullOrWhiteSpace($kb)) {
        return ('KB:' + $kb.Trim().ToUpperInvariant())
    }

    return ('TITLE:' + $title.Trim().ToUpperInvariant())
}

function Convert-UpdateForTelemetry {
    param(
        [Parameter(Mandatory)][object]$Update,
        [string]$Classification
    )

    return [pscustomobject]@{
        Title          = $Update.Title
        KB             = $Update.KB
        Category       = $Update.Category
        Size           = $Update.Size
        Status         = $Update.Status
        Result         = $Update.Result
        Source         = $Update.Source
        Classification = $Classification
    }
}

function Get-UpdateSummary {
    [object[]]$installEntries = @(
        foreach ($entry in $script:UpdateEntries) {
            if ($entry.Phase -eq 'Install') { $entry }
        }
    )

    $terminal = @{}
    foreach ($entry in $installEntries) {
        if ($entry.Result -match 'Installed|Succeeded|Success|Failed|Error' -or
            $entry.Status -match 'Installed|Succeeded|Success|Failed|Error') {
            $terminal[(Get-UpdateIdentityKey -Update $entry)] = $entry
        }
    }
    $installEntries = @($terminal.Values)

    [object[]]$installed = @(
        foreach ($entry in $installEntries) {
            if (
                $entry.Result -match 'Installed|Succeeded|Success' -or
                $entry.Status -match 'Installed|Succeeded|Success'
            ) {
                $entry
            }
        }
    )

    [object[]]$failed = @(
        foreach ($entry in $installEntries) {
            if (
                $entry.Result -match 'Failed|Error' -or
                $entry.Status -match 'Failed|Error'
            ) {
                $entry
            }
        }
    )

    [object[]]$before = ConvertTo-NormalArray -InputObject $script:UpdatesBefore
    [object[]]$after = ConvertTo-NormalArray -InputObject $script:UpdatesAfter

    # Install-WindowsUpdate can occasionally discover updates that the immediately
    # preceding Get-WindowsUpdate snapshot did not return. Build a unique candidate
    # set from the install stream so AvailableBefore never incorrectly reports 0
    # when updates were actually accepted/downloaded/installed.
    $installCandidateMap = @{}
    foreach ($entry in $installEntries) {
        $key = Get-UpdateIdentityKey -Update $entry
        if (-not $installCandidateMap.ContainsKey($key)) {
            $installCandidateMap[$key] = $entry
        }
    }
    [object[]]$installCandidates = @(
        foreach ($key in $installCandidateMap.Keys) {
            $installCandidateMap[$key]
        }
    )

    [int]$scanAvailableBefore = $before.Count
    [int]$effectiveAvailableBefore = [math]::Max($scanAvailableBefore, $installCandidates.Count)

    $failedKeys = @{}
    foreach ($entry in $failed) {
        $failedKeys[(Get-UpdateIdentityKey -Update $entry)] = $true
    }

    $afterKeys = @{}
    foreach ($entry in $after) {
        $afterKeys[(Get-UpdateIdentityKey -Update $entry)] = $true
    }

    # "SkippedOrDeferred" means the update was available before installation and
    # is still available afterward without an explicit failed result. This avoids
    # falsely labeling every remaining update as a hard installation failure.
    [object[]]$skippedOrDeferred = @(
        foreach ($entry in $before) {
            $key = Get-UpdateIdentityKey -Update $entry
            if ($afterKeys.ContainsKey($key) -and -not $failedKeys.ContainsKey($key)) {
                $entry
            }
        }
    )

    [object[]]$installedDetails = @(
        foreach ($entry in $installed) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Installed'
        }
    )

    [object[]]$failedDetails = @(
        foreach ($entry in $failed) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Failed'
        }
    )

    [object[]]$remainingDetails = @(
        foreach ($entry in $after) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Remaining'
        }
    )

    [object[]]$skippedDetails = @(
        foreach ($entry in $skippedOrDeferred) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'SkippedOrDeferred'
        }
    )

    $kbs = @(
        $installed |
        ForEach-Object {
            if ($_.KB) { $_.KB -split ',\s*' }
        } |
        Where-Object { $_ -match '(?i)^KB\d+$' } |
        ForEach-Object { $_.ToUpperInvariant() } |
        Sort-Object -Unique
    )

    return [pscustomobject]@{
        AvailableBefore              = $effectiveAvailableBefore
        AvailableBeforeScan          = $scanAvailableBefore
        InstallCandidatesDetected    = $installCandidates.Count
        Installed                    = $installed.Count
        Failed                       = $failed.Count
        RemainingAfter               = $after.Count
        SkippedOrDeferred            = $skippedOrDeferred.Count

        InstalledKBs                 = $kbs
        InstalledUpdates             = $installedDetails
        FailedUpdates                = $failedDetails
        RemainingUpdates             = $remainingDetails
        SkippedOrDeferredUpdates     = $skippedDetails

        FeatureUpdatesDetected       = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Feature update|Windows 11, version|Windows 10, version' } | Sort-Object Title -Unique).Count
        CumulativeUpdatesDetected    = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Cumulative Update' } | Sort-Object Title -Unique).Count
        DefenderUpdatesDetected      = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Defender|Security Intelligence' } | Sort-Object Title -Unique).Count
    }
}

function Write-YamlLog {
    try {
        $end = Get-Date
        $duration = [math]::Round(($end - $script:RunStart).TotalSeconds, 2)
        $summary = Get-UpdateSummary
        $lines = New-Object System.Collections.Generic.List[string]

        foreach ($pair in @(
            @('computer_name',$script:ComputerName),
            @('domain',$script:Domain),
            @('script_name',$script:ScriptName),
            @('script_version',$script:ScriptVersion),
            @('run_id',$script:RunId),
            @('status',$script:OverallResult),
            @('exit_code',$script:ExitCode),
            @('run_started',$script:RunStart.ToString('o')),
            @('run_finished',$end.ToString('o')),
            @('duration_seconds',$duration),
            @('warning_count',$script:WarningCount),
            @('error_count',$script:ErrorCount),
            @('pswindowsupdate_version',$script:ModuleVersion),
            @('reset_wu_components_first',[bool]$ResetWUComponentsFirst),
            @('reboot_required_before',$script:RebootBefore.Required),
            @('reboot_required_after',$script:RebootAfter.Required),
            @('reboot_initiated',$script:RebootInitiated),
            @('updates_available_before',$summary.AvailableBefore),
            @('updates_installed',$summary.Installed),
            @('updates_failed',$summary.Failed),
            @('updates_remaining_after',$summary.RemainingAfter),
            @('updates_skipped_or_deferred',$summary.SkippedOrDeferred)
        )) {
            $lines.Add("$($pair[0]): $(ConvertTo-YamlSafeValue $pair[1])") | Out-Null
        }

        $lines.Add('installed_kbs:') | Out-Null
        if ($summary.InstalledKBs.Count) {
            foreach ($kb in $summary.InstalledKBs) { $lines.Add("  - $(ConvertTo-YamlSafeValue $kb)") | Out-Null }
        } else { $lines.Add('  - null') | Out-Null }

        $lines.Add('reboot_reasons_after:') | Out-Null
        if ($script:RebootAfter.Reasons.Count) {
            foreach ($reason in $script:RebootAfter.Reasons) { $lines.Add("  - $(ConvertTo-YamlSafeValue $reason)") | Out-Null }
        } else { $lines.Add('  - null') | Out-Null }

        $lines.Add('updates:') | Out-Null
        foreach ($entry in @($script:UpdatesBefore + (ConvertTo-NormalArray -InputObject $script:UpdateEntries) + $script:UpdatesAfter)) {
            $lines.Add("  - phase: $(ConvertTo-YamlSafeValue $entry.Phase)") | Out-Null
            $lines.Add("    title: $(ConvertTo-YamlSafeValue $entry.Title)") | Out-Null
            $lines.Add("    kb: $(ConvertTo-YamlSafeValue $entry.KB)") | Out-Null
            $lines.Add("    category: $(ConvertTo-YamlSafeValue $entry.Category)") | Out-Null
            $lines.Add("    size: $(ConvertTo-YamlSafeValue $entry.Size)") | Out-Null
            $lines.Add("    status: $(ConvertTo-YamlSafeValue $entry.Status)") | Out-Null
            $lines.Add("    result: $(ConvertTo-YamlSafeValue $entry.Result)") | Out-Null
        }

        $lines.Add('actions:') | Out-Null
        foreach ($action in $script:ActionHistory) {
            $lines.Add("  - time: $(ConvertTo-YamlSafeValue $action.Time)") | Out-Null
            $lines.Add("    level: $(ConvertTo-YamlSafeValue $action.Level)") | Out-Null
            $lines.Add("    message: $(ConvertTo-YamlSafeValue $action.Message)") | Out-Null
        }

        if ($script:FailureMessage) {
            $lines.Add("failure_message: $(ConvertTo-YamlSafeValue $script:FailureMessage)") | Out-Null
        }

        Set-Content -LiteralPath $script:YamlLogPath -Value (ConvertTo-NormalArray -InputObject $lines) -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write YAML log: $($_.Exception.Message)"
    }
}

function Write-Telemetry {
    try {
        Ensure-Folder -Path $LogFolder
        $end = Get-Date
        $summary = Get-UpdateSummary

        try {
            $w=$script:Wave26
            $w.Outcome=if (@($summary.FailedUpdates | Where-Object { Test-Lab26Offer $_ }).Count) {'InstallFailed'}
                elseif (@($summary.InstalledUpdates | Where-Object { Test-Lab26Offer $_ }).Count) {'InstallReportedVerifyAfterRestart'}
                elseif (!$w.Allowed) { $w.Decision }
                elseif ($w.OfferedBefore -eq $false) {'NotOfferedAtPreScan'}
                else {'OfferedNoConfirmedInstall'}
        } catch { $script:Wave26.Outcome='Unknown' }
        $event = [ordered]@{
            UpdateDiagnostics=[ordered]@{Stage=$script:WUStage;Repair=$script:WURepair;InitialError=$script:WUInitialError;Failure=$script:WUError}
            Rollout26H2 = $script:Wave26
            EventType = 'maintenance.execution'
            Filesystem410 = (Get-Variable -Name Fs410 -Scope Script -ValueOnly -ErrorAction SilentlyContinue | ConvertTo-Json -Compress)
            ComputerName = $script:ComputerName
            Domain = $script:Domain
            ScriptName = $script:ScriptName
            ScriptVersion = $script:ScriptVersion
            RunId = $script:RunId
            Status = $script:OverallResult
            ExitCode = $script:ExitCode
            StartTime = $script:RunStart.ToString('o')
            EndTime = $end.ToString('o')
            DurationSeconds = [math]::Round(($end - $script:RunStart).TotalSeconds, 2)
            WarningCount = $script:WarningCount
            ErrorCount = $script:ErrorCount
            Timestamp = $end.ToUniversalTime().ToString('o')
            FailureMessage = $script:FailureMessage
            PSWindowsUpdateVersion = $script:ModuleVersion
            ResetWUComponentsFirst = [bool]$ResetWUComponentsFirst
            ResetResult = $script:ResetResult
            WindowsBuildBefore = $script:BuildBefore
            WindowsBuildAfter = $script:BuildAfter
            LastSuccessfulUpdateBefore = $script:LastUpdateBefore
            LastSuccessfulUpdateAfter = $script:LastUpdateAfter
            UpdatesAvailableBefore = $summary.AvailableBefore
            UpdatesAvailableBeforeScan = $summary.AvailableBeforeScan
            InstallCandidatesDetected = $summary.InstallCandidatesDetected
            UpdatesInstalled = $summary.Installed
            UpdatesFailed = $summary.Failed
            UpdatesRemainingAfter = $summary.RemainingAfter
            UpdatesSkippedOrDeferred = $summary.SkippedOrDeferred

            InstalledKBs = $summary.InstalledKBs
            InstalledUpdates = $summary.InstalledUpdates
            FailedUpdates = $summary.FailedUpdates
            RemainingUpdates = $summary.RemainingUpdates
            SkippedOrDeferredUpdates = $summary.SkippedOrDeferredUpdates
            FeatureUpdatesDetected = $summary.FeatureUpdatesDetected
            CumulativeUpdatesDetected = $summary.CumulativeUpdatesDetected
            DefenderUpdatesDetected = $summary.DefenderUpdatesDetected
            PendingRebootBefore = $script:RebootBefore.Required
            PendingRebootReasonsBefore = $script:RebootBefore.Reasons
            PendingRebootAfter = $script:RebootAfter.Required
            PendingRebootReasonsAfter = $script:RebootAfter.Reasons
            RebootInitiated = $script:RebootInitiated
            AllowReboot = [bool]$AllowReboot
            NoReboot = [bool]$NoReboot
            AutomaticRebootWindow = 'Sunday 01:00-20:45 local time'
            RebootRequested = $script:RebootRequested
            RebootDelaySeconds = $RebootDelaySeconds
            ShutdownExitCode = $script:ShutdownExitCode
            TextLogPath = $script:PublishedLogPath
            InstallerWaitSeconds = $InstallerWaitSeconds
            InstallerBusyRetryCount = $InstallerBusyRetryCount
            UpdateResults = (ConvertTo-NormalArray -InputObject $script:UpdateEntries)
            P4Schema = 4
            P4BeforeComplete = $script:P4BeforeOK
            P4AfterComplete = $script:P4AfterOK
            AvailableUpdatesBefore = (ConvertTo-NormalArray -InputObject $script:UpdatesBefore)
            RemainingUpdatesAfter = (ConvertTo-NormalArray -InputObject $script:UpdatesAfter)
        }

        $compact = $event | ConvertTo-Json -Depth 12 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryPath -JsonLine $compact
        $event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $script:LatestJsonPath -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write JSON telemetry: $($_.Exception.Message)"
    }
}

function Complete-Run {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$Code
    )

    $script:OverallResult = $Status
    $script:ExitCode = $Code

    Write-YamlLog
    Write-Telemetry

    # This must be the final append to the text log. Once the completed file is
    # published into C:\Logs, Elastic may open it immediately.
    Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $script:ScriptName,
        $Status,
        $Code,
        $script:WarningCount,
        $script:ErrorCount) $(if ($Code -eq 0 -or $Code -eq 3010) { 'OK' } else { 'ERROR' })

    if ($null -ne $script:LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 06 text log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 06 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

function Test-UpdateRebootAllowed {
    param([datetime]$Now = (Get-Date))
    if ($NoReboot) { return $false }
    if ($AllowReboot) { return $true }
    $finish = $Now.AddSeconds($RebootDelaySeconds)
    return ($Now.DayOfWeek -eq [DayOfWeek]::Sunday -and
        $Now.TimeOfDay -ge [timespan]'01:00:00' -and
        $finish.Date -eq $Now.Date -and
        $finish.TimeOfDay -lt [timespan]'20:45:00')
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
function Assert-UpdateRebootThawed {
    $df421=Get-CCFreeze41
    if ($df421 -notin 'Thawed','NotInstalled') {throw "Deep Freeze $df421 ($script:FreezeNote)"}

}

# Main
Initialize-Logging

if (-not (Test-IsAdministrator)) {
    $script:FailureMessage = 'The script must run as Administrator or SYSTEM.'
    Write-Log $script:FailureMessage 'ERROR'
    Complete-Run -Status 'Failed' -Code 1
    exit 1
}

try {
    Write-Log "Starting $($script:ScriptName) version $($script:ScriptVersion)." 'INFO'
    Write-Log "Active staged text log path: $($script:RuntimeLogPath)" 'INFO'
    Write-Log "Completed text log publish path: $($script:PublishedLogPath)" 'INFO'

    $script:WUStage='Preflight'
    $script:Fs410=Get-CCFilesystem410
    Write-Log ("Filesystem preflight: "+$script:Fs410.Reason) 'INFO'
    $script:BuildBefore = Get-WindowsBuildSnapshot
    if ($script:BuildBefore) { $null=Set-Lab26Decision }
    if (Test-UpdateRebootAllowed) { Assert-Lab26Thawed }
    Ensure-PSWindowsUpdate
    $script:WUStage='BeforeScan'
    $script:LastUpdateBefore = Get-LastSuccessfulUpdate
    $script:RebootBefore = Get-PendingRebootState
    $script:UpdatesBefore = @(Get-AvailableUpdateSnapshot -Phase 'Before')
    $script:P4BeforeOK=$true
    $script:Wave26.OfferedBefore=(@($script:UpdatesBefore | Where-Object { Test-Lab26Offer $_ }).Count -gt 0)

    if ($ResetWUComponentsFirst) {
    $script:WUStage='Reset'
        Reset-WUComponentsSafe
        Import-LabVerifiedWU
    }

    $script:WUStage='Install'
    Install-AvailableWindowsUpdates

    $script:BuildAfter = Get-WindowsBuildSnapshot
    $script:LastUpdateAfter = Get-LastSuccessfulUpdate
    $script:WUStage='AfterScan'
    $script:UpdatesAfter = @(Get-AvailableUpdateSnapshot -Phase 'After')
    $script:P4AfterOK=$true
    $script:RebootAfter = Get-PendingRebootState

    $script:WUStage='Summary'
    $summary = Get-UpdateSummary

    if ($summary.AvailableBeforeScan -lt $summary.AvailableBefore) {
        Write-Log ("Pre-scan reported {0} update(s), but the install stream identified {1} unique update candidate(s). Using {1} for UpdatesAvailableBefore telemetry." -f `
            $summary.AvailableBeforeScan,
            $summary.InstallCandidatesDetected) 'WARN'
    }

    Write-Log ("Elastic Windows Update summary: AvailableBefore={0}; Installed={1}; Failed={2}; RemainingAfter={3}; SkippedOrDeferred={4}" -f `
        $summary.AvailableBefore,
        $summary.Installed,
        $summary.Failed,
        $summary.RemainingAfter,
        $summary.SkippedOrDeferred) 'INFO'

    foreach ($update in $summary.InstalledUpdates) {
        Write-Log ("Installed update: KB={0} | Title={1} | Result={2}" -f $update.KB, $update.Title, $update.Result) 'SUCCESS'
    }
    foreach ($update in $summary.FailedUpdates) {
        Write-Log ("Failed update: KB={0} | Title={1} | Result={2}" -f $update.KB, $update.Title, $update.Result) 'ERROR'
    }
    foreach ($update in $summary.SkippedOrDeferredUpdates) {
        Write-Log ("Skipped/deferred update remains available: KB={0} | Title={1}" -f $update.KB, $update.Title) 'WARNING'
    }

    if ($summary.Failed -gt 0) {
        $status = 'CompletedWithUpdateFailures'
        $code = 3
    }
    elseif ($summary.RemainingAfter -gt 0) {
        $status = 'CompletedWithRemainingUpdates'
        $code = 0
    }
    elseif ($script:RebootAfter.Required) {
        $status = 'SuccessRebootRequired'
        $code = 3010
    }
    elseif ($script:WarningCount -gt 0) {
        $status = 'SuccessWithWarnings'
        $code = 0
    }
    else {
        $status = 'Success'
        $code = 0
    }

    if ($script:RebootAfter.Required) {
        if (Test-UpdateRebootAllowed) {
            Assert-UpdateRebootThawed
            $requestReboot = $true
            $script:RebootRequested = $true
            Write-Log "Update pass complete. A restart will be requested in $RebootDelaySeconds seconds after publishing this run's logs. Keep the computer thawed." 'WARNING'
        }
        else {
            Write-Log 'Windows reports that a reboot is required. Restart deferred by -NoReboot or the Sunday maintenance window; a coordinator may handle it. For manual out-of-window repair, use -AllowReboot.' 'INFO'
        }
    }

    Complete-Run -Status $status -Code $code
}
catch {
    $script:WUError=Get-LabWUFailure $_
    $script:FailureMessage = $_.Exception.Message
    Write-Log "Script failed: $($script:FailureMessage)" 'ERROR'

    if (-not $script:BuildAfter) { $script:BuildAfter = Get-WindowsBuildSnapshot }
    if (-not $script:LastUpdateAfter) { $script:LastUpdateAfter = Get-LastSuccessfulUpdate }
    if (-not $script:RebootAfter) { $script:RebootAfter = Get-PendingRebootState }

    Complete-Run -Status 'Failed' -Code 2
    exit 2
}

# The completed text log has been published; do not append to it again.
if ($requestReboot) {
    try {
    $script:WUStage='Reboot'
        Assert-UpdateRebootThawed
        if (-not (Test-UpdateRebootAllowed)) {
            $script:RebootRequested = $false
            $script:OverallResult = 'RebootDeferredOutsideMaintenance'
            if ($code -eq 0) { $code = 3010 }
            $script:ExitCode = $code
            Write-YamlLog
            Write-Telemetry
            Write-Warning 'Maintenance reboot cutoff reached while publishing results; restart deferred.'
            exit $code
        }
        & "$env:WINDIR\System32\shutdown.exe" /r /f /t $RebootDelaySeconds /c 'Windows Update installation completed; restart to finish applying pending updates.' | Out-Null
        $script:ShutdownExitCode = $LASTEXITCODE
        if ($script:ShutdownExitCode -ne 0) { throw "shutdown.exe returned exit code $($script:ShutdownExitCode)." }
        $script:RebootInitiated = $true
        if ($code -eq 0) { $code = 3010 }
        $script:ExitCode = $code
        Write-YamlLog
        Write-Telemetry
        Write-Host "Restart scheduled in $RebootDelaySeconds seconds. Keep the computer thawed until updates finish."
    }
    catch {
        $script:WUError=Get-LabWUFailure $_
    $script:FailureMessage = $_.Exception.Message
        $script:OverallResult = 'RebootRequestFailed'
        $script:ExitCode = 2
        $script:ErrorCount++
        Write-YamlLog
        Write-Telemetry
        Write-Warning "Update pass finished, but the restart was not scheduled: $($_.Exception.Message)"
        exit 2
    }
}
exit $code
