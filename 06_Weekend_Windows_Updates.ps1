# TechConsoleForcePatch: 1.0.0
# =====================================================================
# ScriptName: 06_Weekend_Windows_Updates.ps1
# ScriptVersion: 2.3.8
# Deep Freeze: check live status, and protection drivers.
# LastUpdated: 2026-12-18
# Changes: v2.3.8 verifies Deep Freeze before work, preserves managed policies
#          during optional cache reset, fixes installer-busy matching, and
#          reports incomplete scans, update results and restart outcomes.
# Previous: v2.3.7 verified module repair and structured failure diagnostics.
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
#          Neither -Force nor -NoReboot bypasses a frozen or unknown state.
#          -ResetWUComponentsFirst requires idle servicing and no pending reboot.
#          Exit 0 = completed (inspect remaining updates), 1 = preflight failed,
#          2 = execution/verification failed, 3 = update failures, 4 = local
#          reporting failure, 3010 = restart required, requested or deferred.
#          A restart uses a separate intent event followed by one execution result.
# =====================================================================

[CmdletBinding()]
param(
    [switch]$ResetWUComponentsFirst = $false,
    [ValidateRange(30,3600)][int]$InstallerWaitSeconds = 600,
    [ValidateRange(0,3)][int]$InstallerBusyRetryCount = 2,
    [switch]$AllowReboot,
    [switch]$NoReboot,
    [ValidateRange(30,3600)][int]$RebootDelaySeconds = 60,
    [ValidateRange(1,2147483647)][int]$OperationTimeoutSeconds = 1800,
    [string]$LogFolder = "$env:SystemDrive\Logs",
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
if ($AllowReboot -and $NoReboot) { throw '-AllowReboot and -NoReboot cannot be combined.' }

$script:ScriptName       = '06_Weekend_Windows_Updates.ps1'
$script:ScriptVersion    = '2.3.8'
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
$script:FreezeState      = 'Unchecked'
$script:FreezeNote       = $null
$script:InstallComplete  = $false
$script:ReportingErrors  = @()
$script:TextWriteFailed  = $false
$script:QueuedScan       = ($env:COMPTON_SCAN414 -match '^[0-9a-f]{32}$')
$script:RebootOutcome    = 'NotRequested'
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
    PolicyPreserved = $true
    StagedPaths = @()
    ResetErrors = @()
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

# Normalize generic .NET collections for Windows PowerShell 5.1.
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
    catch {
        if (-not $script:TextWriteFailed) {
            $script:TextWriteFailed = $true
            Write-Warning "Unable to append to the staged text log. $($_.Exception.Message)"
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

    # JSON strings are valid YAML scalars, including paths, quotes and controls.
    if ($null -eq $Value) { return 'null' }
    return (ConvertTo-Json -InputObject $Value -Compress -Depth 3 -ErrorAction Stop)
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
    $reasons = @()
    $unavailable = @()
    foreach ($check in @(
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; Reason='ComponentBasedServicing' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Reason='WindowsUpdate' }
    )) {
        try {
            if (Test-Path -LiteralPath $check.Path -ErrorAction Stop) { $reasons += $check.Reason }
        } catch { $unavailable += $check.Reason }
    }
    try {
        $key = Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -ErrorAction Stop
        foreach ($name in 'PendingFileRenameOperations','PendingFileRenameOperations2') {
            $pending = @($key.GetValue($name) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
            if ($pending.Count) { $reasons += $name }
        }
    } catch { $unavailable += 'SessionManager' }
    try {
        $path = 'HKLM:\SOFTWARE\Microsoft\Updates'
        if (Test-Path -LiteralPath $path -ErrorAction Stop) {
            $key = Get-Item -LiteralPath $path -ErrorAction Stop
            if ([int]$key.GetValue('UpdateExeVolatile',0) -ne 0) { $reasons += 'UpdateExeVolatile' }
        }
    } catch { $unavailable += 'UpdateExeVolatile' }

    # The optional module check must not autoload a module after a failed preflight.
    if ($script:WUModulePath -and (Get-Command -Name Get-WURebootStatus -Module PSWindowsUpdate -ListImported -ErrorAction SilentlyContinue)) {
        try {
            $answer = Get-WURebootStatus -Silent -ErrorAction Stop
            if ($answer -is [bool] -and $answer) { $reasons += 'PSWindowsUpdate' }
        } catch { Write-Log "Optional module restart check failed. $($_.Exception.Message)" 'WARN' }
    }
    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo -ErrorAction Stop
        $required = $sysInfo.RebootRequired
        if ($required -isnot [bool]) { throw 'No valid restart flag.' }
        if ($required) { $reasons += 'Microsoft.Update.SystemInfo' }
    } catch { $unavailable += 'Microsoft.Update.SystemInfo' }

    if ($unavailable.Count) { Write-Log ("Restart checks unavailable: " + ($unavailable -join ', ')) 'WARN' }
    return [pscustomobject]@{
        Required = $(if ($reasons.Count) { $true } elseif ($unavailable.Count) { $null } else { $false })
        Reasons = [string[]]$reasons
        AssessmentComplete = ($unavailable.Count -eq 0)
        UnavailableChecks = [string[]]$unavailable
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
        'Deep Freeze Frozen\b|DFC=1\)' {'Frozen';break}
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
    $root = [IO.Path]::GetFullPath("$env:ProgramFiles\WindowsPowerShell\Modules\PSWindowsUpdate")
    $m = Get-Module -ListAvailable -Name PSWindowsUpdate | Where-Object {
        $_.ModuleBase -eq $root -or (Split-Path -Parent $_.ModuleBase) -eq $root
    } | Sort-Object Version -Descending | Select-Object -First 1
    if(!$m){throw 'Machine-wide PSWindowsUpdate manifest unavailable'}
    $manifest=Join-Path $m.ModuleBase 'PSWindowsUpdate.psd1'
    $dll=Join-Path $m.ModuleBase 'PSWindowsUpdate.dll'
    if(!(Test-Path -LiteralPath $dll -PathType Leaf)){throw 'PSWindowsUpdate.dll unavailable'}
    $null=Test-ModuleManifest -Path $manifest -ErrorAction Stop
    Import-Module -Name $manifest -Global -Force -ErrorAction Stop
    foreach($name in 'Get-WindowsUpdate','Install-WindowsUpdate'){
        $cmd=Get-Command $name -Module PSWindowsUpdate -ListImported -ErrorAction Stop | Select-Object -First 1
        if(!$cmd -or $cmd.Module.ModuleBase -ne $m.ModuleBase){throw "Missing PSWindowsUpdate command $name"}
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
    Assert-UpdateWorkAllowed
    [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $script:WURepair='NuGetValidation'
    if(!(Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue | Where-Object { [version]$_.Version -ge [version]'2.8.5.201' })){
        Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope AllUsers -ForceBootstrap -Force -Confirm:$false -ErrorAction Stop | Out-Null
    }
    Import-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -ErrorAction Stop | Out-Null
    $script:WURepair='Installing'
    Assert-UpdateWorkAllowed
    Install-Module -Repository PSGallery -Name PSWindowsUpdate -RequiredVersion 2.2.1.5 -Scope AllUsers -Force -Confirm:$false -ErrorAction Stop
    $script:WURepair='Revalidating'
    Import-LabVerifiedWU
    if ([version]$script:ModuleVersion -ne [version]'2.2.1.5') { throw 'PSWindowsUpdate repair could not verify the requested version.' }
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

    # WUA supplies numeric KBArticleIDs. PSWindowsUpdate typically prefixes "KB".
    $kbNumbers = @([regex]::Matches([string]$kb,'(?i)(?<![\w.])(?:KB\s*)?(\d{4,10})(?![\w.])') |
        ForEach-Object { 'KB' + $_.Groups[1].Value } | Sort-Object -Unique)
    if (-not $kbNumbers.Count) {
        $kbNumbers = @([regex]::Matches([string]$title,'(?i)\bKB(\d{4,10})\b') |
            ForEach-Object { 'KB' + $_.Groups[1].Value } | Sort-Object -Unique)
    }
    $kb = if ($kbNumbers.Count) { $kbNumbers -join ', ' }
    $id = $null
    try { $id = [string]$Item.Identity.UpdateID } catch {}
    if (-not $id) { $id = Get-FirstPropertyValue -Names @('UpdateId') }
    $guid = [guid]::Empty
    if ([guid]::TryParse([string]$id,[ref]$guid) -and $guid -ne [guid]::Empty) {
        $id = $guid.ToString('D')
    } else { $id = $null }

    if ([string]::IsNullOrWhiteSpace($title) -and [string]::IsNullOrWhiteSpace($kb)) {
        return $null
    }

    return [pscustomobject]@{
        Severity = $(try { [string]$Item.MsrcSeverity } catch { $null })
        UpdateId = $id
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

    Assert-UpdateWorkAllowed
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
                if ($env:COMPTON_SCAN414 -notmatch '^[0-9a-f]{32}$' -or $attempt414 -ge 2 -or
                    ($cause -isnot [TimeoutException] -and $hr -notin '80072EE2','80072EE7','80072EFD','80072EFE','8024402C','8024401C')) {throw}
                $pause=$delays[$attempt414]
                $future=(Get-Date).AddSeconds($pause)
                if ($future.DayOfWeek -ne 'Sunday' -or $future.TimeOfDay -ge [timespan]'20:45:00'){throw}
                Write-Log "SCAN_RETRY414 $Phase $hr waiting $pause seconds" 'WARN'
                Start-Sleep -Seconds $pause
                $now414=Get-Date
                Assert-UpdateWorkAllowed
                try {
                    $path414=Join-Path ([Environment]::GetFolderPath('ProgramFiles')) ('ComptonMaintenanceQueue\'+$now414.ToString('yyyy-MM-dd')+'\'+$env:COMPTON_SCAN414+'.retry')
                    [IO.File]::AppendAllText($path414,($Phase+' '+$hr+' '+[datetime]::UtcNow.ToString('o')+[Environment]::NewLine))
                }catch{Write-Log 'Retry reporting unavailable' 'WARN'}
            }
        }
        if ([int]$search.ResultCode -ne 2) { throw "Microsoft Update scan result: $($search.ResultCode)" }
        if ($null -eq $search.Updates -or $null -eq $search.Updates.Count) {
            throw "Microsoft Update returned no collection for the $Phase scan."
        }
        $expected = [int]$search.Updates.Count
        if ($expected -lt 0) { throw "Invalid update count in the $Phase scan." }
        for ($i = 0; $i -lt $expected; $i++) {
            $item = $search.Updates.Item($i)
            $converted = Convert-WUItem -Item $item -Phase $Phase
            if (-not $converted) { throw "Incomplete $Phase scan. Cannot identify update at position $i." }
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

        Write-Log "Available updates found during $Phase scan: $($items.Count)" 'INFO'
    }
    catch {
        Write-Log "The $Phase update scan failed: $($_.Exception.Message)" 'ERROR'
        throw
    }

    return (ConvertTo-NormalArray -InputObject $items)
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
    Assert-UpdateWorkAllowed
    if (Test-WindowsInstallerBusy) { throw 'The Windows Installer is busy. Reset deferred.' }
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

function Reset-WUComponentsSafe {
    if (-not $ResetWUComponentsFirst) { throw 'Update reset was not requested.' }
    Write-Log 'Preparing a guarded component reset. Managed update policies will remain in place.' 'INFO'
    if (-not [Environment]::Is64BitProcess -or $env:SystemRoot -ine 'C:\Windows') {
        throw 'Update reset requires native 64-bit PowerShell and the expected Windows path.'
    }
    $services = @('wuauserv','bits','msiserver','cryptsvc')
    $paths = @('C:\Windows\SoftwareDistribution','C:\Windows\System32\catroot2')
    $before = [ordered]@{}
    $after = [ordered]@{}
    $touched = @()
    $staged = @()
    $errorsFound = @()
    $committed = $false
    $phase = 'Preflight'
    $result = $script:ResetResult
    $suffix = '.reset-' + [guid]::NewGuid().ToString('N')
    try {
        $reboot = Get-PendingRebootState
        if ($true -ne $reboot.AssessmentComplete -or $false -ne $reboot.Required) {
            throw 'Reset deferred because a reboot is pending or the restart checks are incomplete.'
        }
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\PackagesPending' -ErrorAction Stop) {
            throw 'Pending servicing packages prevent a cache reset.'
        }
        Assert-UpdateResetSafe
        $phase = 'Services'
        foreach ($svc in $services) {
            $state = Get-ServiceStateSafe -Name $svc
            if (-not $state.Exists -or $state.Status -notin @('Running','Stopped')) { throw "Cannot establish initial state for $svc. $($state.Error)" }
            if ($state.Status -eq 'Running' -and $state.StartType -notin @('Automatic','Manual')) {
                throw "Unable to safely restore $svc with start type $($state.StartType)."
            }
            $before[$svc] = $state.Status
        }
        foreach ($svc in $services) {
            if ($before[$svc] -eq 'Running') {
                # Track before the request in case the transition succeeds after a timeout.
                $touched = @($svc) + $touched
                Set-RepairServiceState -Name $svc -DesiredStatus Stopped
                $result.ServicesStopped += $svc
            }
        }
        Assert-UpdateResetSafe -RequireStopped $services
        $phase = 'Folders'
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
            $result.StagedPaths += $newPath
            if (-not (Test-Path -LiteralPath $newPath -PathType Container -ErrorAction Stop)) {
                throw "Unable to verify staging for $path."
            }
        }
        Assert-UpdateResetSafe -RequireStopped $services
        foreach ($path in $paths) {
            if (Test-Path -LiteralPath $path -ErrorAction Stop) { throw "Cache path reappeared during reset. $path" }
        }
        $committed = $true
    }
    catch {
        $errorsFound += $_.Exception.Message
        if ($phase -eq 'Services') { $result.ServiceFailures += $_.Exception.Message }
        if ($phase -eq 'Folders') { $result.FolderFailures += $_.Exception.Message }
    }
    finally {
        if (-not $committed) {
            foreach ($path in $staged) {
                try { Move-RepairCache -From ($path + $suffix) -To $path }
                catch {
                    $errorsFound += "Rollback failed for $path$suffix. $($_.Exception.Message)"
                    $result.FolderFailures += $errorsFound[-1]
                }
            }
        }
        foreach ($svc in $touched) {
            try {
                Set-RepairServiceState -Name $svc -DesiredStatus Running
                $result.ServicesStarted += $svc
            }
            catch {
                $errorsFound += "Cannot restore $svc. $($_.Exception.Message)"
                $result.ServiceFailures += $errorsFound[-1]
            }
        }
        foreach ($svc in $before.Keys) {
            $after[$svc] = (Get-ServiceStateSafe -Name $svc).Status
            if ($after[$svc] -ne $before[$svc]) {
                $errorsFound += "$svc was $($before[$svc]) and is now $($after[$svc])."
                $result.ServiceFailures += $errorsFound[-1]
            }
        }
    }
    # Only purge detached folders from this run after restoring services.
    if ($committed -and -not $errorsFound.Count) {
        foreach ($path in $staged) {
            $retired = $path + $suffix
            try {
                Assert-UpdateWorkAllowed
                $null = Assert-PlainDirectoryTree -Path $retired
                Remove-CheckedDirectoryTree -Path $retired
                if (Test-Path -LiteralPath $retired -ErrorAction Stop) { throw 'Folder still present.' }
                $result.FoldersCleared += $path
            }
            catch {
                $errorsFound += "Review retained cache $retired. $($_.Exception.Message)"
                $result.FolderFailures += $errorsFound[-1]
            }
        }
    }
    $result['ServicesBefore'] = $before
    $result['ServicesAfter'] = $after
    $result['CacheRotationCommitted'] = $committed
    $result.ResetErrors = $errorsFound
    if ($errorsFound.Count) { throw ($errorsFound -join ' | ') }
    $result.Completed = $true
    Write-Log 'Update component reset completed. Service states verified.' 'OK'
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

    Assert-UpdateWorkAllowed
    $decision = Set-Lab26Decision
    $script:Wave26.Allowed = $decision.Allow
    Write-Log "26H2 rollout: bucket=$($decision.Bucket), eligible percent=$($decision.Percent), decision=$($decision.Reason)." 'INFO'
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $match26 = '(?i)\bKB5121794\b|^Windows 11,? (?:version )?26H2\b|feature update.*26H2|enablement package.*26H2|26H2.*enablement package'
    $featureKB = 'KB5121794'
    $isRetry = ($OnlyKB.Count -gt 0)
    if ($isRetry -and @($OnlyKB | Where-Object { $_ -notmatch '^KB\d+$' }).Count) {
        throw 'Refusing an installer retry without an exact KB number.'
    }
    $featureRetry = ($isRetry -and $OnlyKB -contains $featureKB)
    $requestTarget = $decision.Allow -and ($featureRetry -or (-not $isRetry -and $script:Wave26.OfferedBefore))
    if ($requestTarget) {
        $targetArgs = @{ MicrosoftUpdate=$true; AcceptAll=$true; IgnoreReboot=$true; Verbose=$true }
        if ($featureRetry -or @($script:UpdatesBefore | Where-Object { $_.KB -match '\bKB5121794\b' }).Count) {
            $targetArgs.KBArticleID = @($featureKB)
        } else { $targetArgs.Title = $match26 }
        Write-Log 'Requesting the offered 26H2 update in its approved wave.' 'INFO'
        Invoke-WindowsUpdateJob -Options $targetArgs -Timer $timer -Feature
    }

    # Never repeat the feature request in the general pass, even after a failure.
    $options = @{
        MicrosoftUpdate=$true; AcceptAll=$true; IgnoreReboot=$true; Verbose=$true
        NotKBArticleID=@($featureKB); NotTitle=$match26
    }
    if ($isRetry) {
        $options.KBArticleID = @($OnlyKB | Where-Object { $_ -ne $featureKB })
        if (-not $options.KBArticleID.Count) { return }
    }
    if ($requestTarget) { Wait-WindowsInstallerAvailable }
    Invoke-WindowsUpdateJob -Options $options -Timer $timer
}

function Invoke-WindowsUpdateJob {
    param([hashtable]$Options,[Diagnostics.Stopwatch]$Timer,[switch]$Feature)
    Assert-UpdateWorkAllowed
    if ($Feature) {
        $live = Set-Lab26Decision
        $script:Wave26.Allowed = $live.Allow
        if (-not $live.Allow) {
            Write-Log '26H2 eligibility changed before launch. Feature installation deferred.' 'WARN'
            return
        }
    }
    if ($Timer.Elapsed.TotalSeconds -ge $OperationTimeoutSeconds) { throw 'Installation time budget expired before job launch.' }
    $job = $null
    $jobErrors = @()
    $results = @()
    $jobReason = $null
    $jobState = 'Unknown'
    $timedOut = $false
    $first = $script:UpdateEntries.Count
    try {
        $job = Start-Job -ArgumentList $script:WUModulePath,$Options,([bool]$Feature),$script:QueuedScan -ErrorAction Stop -ScriptBlock {
            param([string]$VerifiedPath,[hashtable]$InstallOptions,[bool]$FeaturePass,[bool]$Queued)
            $ErrorActionPreference = 'Stop'
            Import-Module -Name $VerifiedPath -Force -ErrorAction Stop
            if ($FeaturePass -or $Queued) {
                $now = Get-Date
                if ($now.DayOfWeek -ne 'Sunday' -or $now.TimeOfDay -lt [timespan]'01:00:00' -or
                    $now.TimeOfDay -ge [timespan]'20:45:00') { throw 'The installation window closed during job startup.' }
            }
            # Leave the error stream separate so a failed call cannot appear as a successful job.
            Install-WindowsUpdate @InstallOptions -ErrorAction Stop 3>&1 4>&1
        }
        if ($Feature) { $script:Wave26.TargetRequested = $true }
        $nextHeartbeat = $Timer.Elapsed.TotalSeconds + 60
        while ($job.State -in @('NotStarted','Running')) {
            $left = $OperationTimeoutSeconds - $Timer.Elapsed.TotalSeconds
            if ($left -le 0) {
                $timedOut = $true
                Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
                break
            }
            $seconds = [int][math]::Ceiling([math]::Min(5.0,[double]$left))
            Wait-Job -Job $job -Timeout $seconds -ErrorAction Stop | Out-Null
            if ($Timer.Elapsed.TotalSeconds -ge $nextHeartbeat) {
                Write-Log "Windows Update job state $($job.State) after $([int]$Timer.Elapsed.TotalSeconds) seconds." 'INFO'
                $nextHeartbeat = $Timer.Elapsed.TotalSeconds + 60
            }
        }
        $jobState = [string]$job.State
        if ($job.ChildJobs.Count) { $jobReason = $job.ChildJobs[0].JobStateInfo.Reason }
        $results = @(Receive-Job -Job $job -ErrorAction SilentlyContinue -ErrorVariable jobErrors)
    }
    finally {
        if ($job) {
            if ($job.State -notin 'Completed','Failed','Stopped') { Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null }
            Remove-Job -Job $job -Force -ErrorAction SilentlyContinue | Out-Null
        }
    }
    foreach ($item in $results) {
        if ($null -eq $item) { continue }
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
            $level = switch (Get-UpdateResultClass $converted) {
                'Failed'    { 'WARNING' }
                'Installed' { 'SUCCESS' }
                default     { 'INFO' }
            }

            Write-Log ("Windows Update result: KB={0} | Title={1} | Status={2} | Result={3} | Size={4} | Category={5}" -f `
                $kb, $title, $status, $result, $size, $category) $level
        }
    }

    if ($timedOut) {
        throw "Install-WindowsUpdate exceeded $OperationTimeoutSeconds seconds. Verify servicing state before retrying."
    }
    if ($jobState -ne 'Completed' -or $jobErrors.Count) {
        $why = if ($jobReason) { $jobReason.Message } elseif ($jobErrors.Count) { [string]$jobErrors[0] } else { 'No error details.' }
        throw "Update job ended with state $jobState. $why"
    }
    $count = $script:UpdateEntries.Count - $first
    if ($count -eq 0 -and ($Feature -or $Options.KBArticleID)) {
        Write-Log 'The requested update returned no identifiable update records. Check the verification scan.' 'WARN'
    } else {
        Write-Log "Update job returned $count identifiable result records." 'INFO'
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
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while (Test-WindowsInstallerBusy) {
        $left = $InstallerWaitSeconds - $timer.Elapsed.TotalSeconds
        if ($left -le 0) {
            throw "Windows Installer remained busy for $InstallerWaitSeconds seconds. No installer was stopped."
        }
        $pause = [int][math]::Ceiling([math]::Min(10.0,[double]$left))
        Write-Log "Windows Installer is busy. Checking again in $pause seconds." 'INFO'
        Start-Sleep -Seconds $pause
    }
}

function Get-InstallerBusyKB {
    param([string]$Path,[datetime]$Start,[datetime]$End,[object[]]$Failures)
    $guidPattern = '[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}'
    $kbIds = @{}
    $busyIds = @{}
    $minTime = $Start.AddTicks(-($Start.Ticks % [timespan]::TicksPerSecond))
    # Correlate only within this attempt. Do not retry a KB based on a nearby error.
    foreach ($line in [IO.File]::ReadLines($Path)) {
        if ($line -notmatch '^\s*(\d{4}/\d{2}/\d{2} \d{2}:\d{2}:\d{2})\b') { continue }
        $stamp = [datetime]::MinValue
        if (-not [datetime]::TryParseExact($Matches[1],'yyyy/MM/dd HH:mm:ss',[Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::None,[ref]$stamp)) { continue }
        if ($stamp -lt $minTime -or $stamp -gt $End) { continue }
        if ($line -match ("(?i)\bUpdateId\s*[:=]\s*\{?(" + $guidPattern + ')\b')) {
            $id = $Matches[1]
            foreach ($hit in [regex]::Matches($line,'(?i)\bKB\d+\b')) {
                $kb = $hit.Value
                if (-not $kbIds.ContainsKey($kb)) { $kbIds[$kb] = $id }
                elseif ($kbIds[$kb] -ne $id) { $kbIds[$kb] = $null }
            }
        }
        if ($line -match '(?i)\b(?:unmapped result|error code|hresult)\s*[:=]\s*(?:0x(?:0*652|80070652)|1618)\b') {
            $ids = @([regex]::Matches($line,("(?i)\b" + $guidPattern + '\b')) | ForEach-Object { $_.Value } | Sort-Object -Unique)
            if ($ids.Count -eq 1) { $busyIds[$ids[0]] = $true }
        }
    }
    foreach ($failure in $Failures) {
        $kb = [string]$failure.KB
        if ($kb -notmatch '^KB\d+$') { continue }
        $id = [string]$failure.UpdateId
        if (-not $id) { $id = $kbIds[$kb] }
        if ($id -and $busyIds[$id] -and (-not $kbIds.ContainsKey($kb) -or $kbIds[$kb] -eq $id)) { $kb }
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
        $attemptRows = @($script:UpdateEntries | Select-Object -Skip $firstEntry)
        $aliases = Get-UpdateAliases -Rows (@($script:UpdatesBefore) + $attemptRows)
        $terminal = @{}
        foreach ($row in $attemptRows) {
            if ((Get-UpdateResultClass $row) -in 'Failed','Installed') {
                $terminal[(Get-UpdateIdentityKey $row $aliases)] = $row
            }
        }
        $failed = @($terminal.Values | Where-Object { (Get-UpdateResultClass $_) -eq 'Failed' })
        if (-not $failed.Count) { break }

        $diagnostic = Join-Path $LogFolder ("06-WU-Diagnostic-{0}-Attempt{1}.log" -f $script:RunId,($attempt + 1))
        try {
            Get-WindowsUpdateLog -LogPath $diagnostic -ErrorAction Stop | Out-Null
            if ($attempt -ge $InstallerBusyRetryCount) { break }
            $retryKB = @(Get-InstallerBusyKB -Path $diagnostic -Start $attemptStart -End $attemptEnd -Failures $failed |
                Sort-Object -Unique)
        }
        catch {
            Write-Log "Failure diagnostics unavailable. No unconfirmed retry. $($_.Exception.Message)" 'WARN'
            break
        }
        # KBArticleID selects the entire KB. Refuse to broaden a retry to a
        # second update that happens to use the same article number.
        $retryKB = @(foreach ($kb in $retryKB) {
            $known = @{}
            foreach ($item in (@($script:UpdatesBefore) + $attemptRows)) {
                if (([string]$item.KB -split ',\s*') -contains $kb) {
                    $known[(Get-UpdateIdentityKey $item $aliases)] = $true
                }
            }
            if ($known.Count -eq 1) { $kb }
            else { Write-Log "Skipping ambiguous installer retry for $kb." 'WARN' }
        })
        if (-not $retryKB.Count) { break }
        $onlyKB = $retryKB
        Write-Log ("INSTALLER_BUSY|KB={0}|NativeCode=1618|Retry={1}/{2}|Diagnostic={3}" -f ($onlyKB -join ','),($attempt + 1),$InstallerBusyRetryCount,$diagnostic) 'WARN'
        Start-Sleep -Seconds 15
    }
}

function Get-UpdateResultClass {
    param($Update)
    # Transitional states such as Accepted and Downloaded are not installation results.
    $states = @(([string]$Update.Result).Trim(),([string]$Update.Status).Trim())
    foreach ($value in $states) {
        if ($value -match '(?i)fail|error|abort|cancel|unsuccessful|^0x[89A-F][0-9A-F]{7}$') { return 'Failed' }
    }
    if ($states -match '^(?:Not\s*Installed|Uninstalled|Skipped|Deferred|Rejected|Not\s*Started)$') { return 'Deferred' }
    if ($states -match '^(?:Installed|Succeeded|Success|Successful|Successfully Installed)(?:\s*[\(\-,:]?\s*Reboot\s*Required\)?)?$') { return 'Installed' }
    return 'Unconfirmed'
}

function Get-UpdateIdentityKey {
    param([Parameter(Mandatory)][object]$Update, [hashtable]$Aliases)
    if ($Update.UpdateId) { return ('ID:' + ([string]$Update.UpdateId).Trim().ToUpperInvariant()) }
    $title = ([string]$Update.Title).Trim().ToUpperInvariant()
    $kb = ([string]$Update.KB).Trim().ToUpperInvariant()
    if ($Aliases) {
        if ($title -and $Aliases.ContainsKey("TITLE:$title")) {
            if ($Aliases["TITLE:$title"]) { return $Aliases["TITLE:$title"] }
            return "TITLE:$title"
        }
        if ($kb -and $Aliases["KB:$kb"]) { return $Aliases["KB:$kb"] }
    }
    if ($title) { return "TITLE:$title" }
    return "KB:$kb"
}

function Get-UpdateAliases {
    param([object[]]$Rows)
    # The job can lose nested COM identities in transit. Only infer unambiguous IDs.
    $aliases = @{}
    foreach ($row in $Rows) {
        if (-not $row.UpdateId) { continue }
        $id = Get-UpdateIdentityKey $row
        foreach ($label in @('TITLE:' + ([string]$row.Title).Trim().ToUpperInvariant()
                              'KB:' + ([string]$row.KB).Trim().ToUpperInvariant())) {
            if ($label.EndsWith(':')) { continue }
            if (-not $aliases.ContainsKey($label)) { $aliases[$label] = $id }
            elseif ($aliases[$label] -ne $id) { $aliases[$label] = $null }
        }
    }
    return $aliases
}
function Convert-UpdateForTelemetry {
    param(
        [Parameter(Mandatory)][object]$Update,
        [string]$Classification
    )

    return [pscustomobject]@{
        UpdateId       = $Update.UpdateId
        Severity       = $Update.Severity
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
    $all = @($script:UpdateEntries | Where-Object { $_.Phase -eq 'Install' })
    $aliases = Get-UpdateAliases -Rows (@($script:UpdatesBefore) + $all + @($script:UpdatesAfter))
    $beforeMap = [ordered]@{}
    $afterMap = [ordered]@{}
    $candidateMap = [ordered]@{}
    $terminal = [ordered]@{}
    $offered = @{}
    foreach ($row in $script:UpdatesBefore) {
        $key = Get-UpdateIdentityKey $row $aliases
        $beforeMap[$key] = $row
        $offered[$key] = $true
    }
    foreach ($row in $script:UpdatesAfter) { $afterMap[(Get-UpdateIdentityKey $row $aliases)] = $row }
    foreach ($row in $all) {
        $key = Get-UpdateIdentityKey $row $aliases
        $candidateMap[$key] = $row
        $offered[$key] = $true
        if ((Get-UpdateResultClass $row) -in 'Failed','Installed') { $terminal[$key] = $row }
    }
    $before = @($beforeMap.Values)
    $after = @($afterMap.Values)
    $installCandidates = @($candidateMap.Values)
    $scanAvailableBefore = $before.Count
    $effectiveAvailableBefore = $offered.Count
    $installed = @($terminal.Values | Where-Object { (Get-UpdateResultClass $_) -eq 'Installed' })
    $failed = @($terminal.Values | Where-Object { (Get-UpdateResultClass $_) -eq 'Failed' })
    $unconfirmed = @(foreach ($key in $candidateMap.Keys) {
        if (-not $terminal.Contains($key) -and (Get-UpdateResultClass $candidateMap[$key]) -eq 'Unconfirmed') {
            $candidateMap[$key]
        }
    })
    $skippedOrDeferred = @(foreach ($key in $beforeMap.Keys) {
        if ($afterMap.Contains($key) -and -not $terminal.Contains($key)) { $beforeMap[$key] }
    })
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
        Unconfirmed                  = $unconfirmed.Count
        UnconfirmedUpdates           = @($unconfirmed | ForEach-Object { Convert-UpdateForTelemetry $_ 'Unconfirmed' })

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
            @('before_scan_complete',$script:P4BeforeOK),
            @('install_pass_complete',$script:InstallComplete),
            @('after_scan_complete',$script:P4AfterOK),
            @('deep_freeze_state',$script:FreezeState),
            @('reboot_outcome',$script:RebootOutcome),
            @('updates_available_before',$(if ($script:P4BeforeOK) { $summary.AvailableBefore })),
            @('updates_installed',$summary.Installed),
            @('updates_failed',$summary.Failed),
            @('updates_unconfirmed',$summary.Unconfirmed),
            @('updates_remaining_after',$(if ($script:P4AfterOK) { $summary.RemainingAfter })),
            @('updates_skipped_or_deferred',$(if ($script:P4AfterOK) { $summary.SkippedOrDeferred }))
        )) {
            $lines.Add("$($pair[0]): $(ConvertTo-YamlSafeValue $pair[1])") | Out-Null
        }

        if ($summary.InstalledKBs.Count) {
            $lines.Add('installed_kbs:') | Out-Null
            foreach ($kb in $summary.InstalledKBs) { $lines.Add("  - $(ConvertTo-YamlSafeValue $kb)") | Out-Null }
        } else { $lines.Add('installed_kbs: []') | Out-Null }

        if ($script:RebootAfter.Reasons.Count) {
            $lines.Add('reboot_reasons_after:') | Out-Null
            foreach ($reason in $script:RebootAfter.Reasons) { $lines.Add("  - $(ConvertTo-YamlSafeValue $reason)") | Out-Null }
        } else { $lines.Add('reboot_reasons_after: []') | Out-Null }

        $updates = @($script:UpdatesBefore) + $script:UpdateEntries.ToArray() + @($script:UpdatesAfter)
        if ($updates.Count) { $lines.Add('updates:') } else { $lines.Add('updates: []') }
        foreach ($entry in $updates) {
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
        Add-ReportingError "YAML log failed. $($_.Exception.Message)"
    }
}

function Add-ReportingError {
    param([string]$Message)
    $script:ReportingErrors += $Message
    if ($script:ExitCode -in 0,3010) {
        $script:ExitCode = 4
        $script:OverallResult = 'ReportingFailed'
        $script:FailureMessage = $Message
    }
    Write-Warning $Message
}

function Save-UpdateSnapshot {
    param($Event)
    $path = $script:LatestJsonPath
    $tmp = $path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    try {
        $json = ConvertTo-Json -InputObject $Event -Depth 12 -ErrorAction Stop
        [IO.File]::WriteAllText($tmp,$json,[Text.UTF8Encoding]::new($true))
        if ([IO.File]::Exists($path)) {
            [IO.File]::Replace($tmp,$path,[System.Management.Automation.Language.NullString]::Value)
        } else { [IO.File]::Move($tmp,$path) }
    }
    finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

function Write-Telemetry {
    param([switch]$Intent)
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
            DeepFreezeState = $script:FreezeState
            DeepFreezeDetail = $script:FreezeNote
            InstallPassComplete = $script:InstallComplete
            RebootOutcome = $script:RebootOutcome
            ReportingErrors = @($script:ReportingErrors)
            PendingRebootChecksBefore = $script:RebootBefore
            PendingRebootChecksAfter = $script:RebootAfter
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
            UpdatesAvailableBefore = $(if ($script:P4BeforeOK) { $summary.AvailableBefore })
            UpdatesAvailableBeforeScan = $(if ($script:P4BeforeOK) { $summary.AvailableBeforeScan })
            InstallCandidatesDetected = $summary.InstallCandidatesDetected
            UpdatesInstalled = $summary.Installed
            UpdatesFailed = $summary.Failed
            UpdatesRemainingAfter = $(if ($script:P4AfterOK) { $summary.RemainingAfter })
            UpdatesSkippedOrDeferred = $(if ($script:P4AfterOK) { $summary.SkippedOrDeferred })
            UpdatesUnconfirmed = $summary.Unconfirmed
            UnconfirmedUpdates = $summary.UnconfirmedUpdates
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
            UpdateResults = $script:UpdateEntries.ToArray()
            P4Schema = 4
            P4BeforeComplete = $script:P4BeforeOK
            P4AfterComplete = $script:P4AfterOK
            AvailableUpdatesBefore = @($script:UpdatesBefore)
            RemainingUpdatesAfter = @($script:UpdatesAfter)
        }

        $saved = $false
        try { Save-UpdateSnapshot $event; $saved = $true }
        catch {
            Add-ReportingError "Latest JSON failed. $($_.Exception.Message)"
            $event.Status = $script:OverallResult
            $event.ExitCode = $script:ExitCode
            $event.FailureMessage = $script:FailureMessage
            $event.ReportingErrors = @($script:ReportingErrors)
        }

        # Protect the one-execution-per-run contract used by the Endpoint Console.
        # An intent carries no second copy of the install counts.
        if ($Intent -and $script:ReportingErrors.Count) { return }
        $record = $event
        if ($Intent) {
            $record = [ordered]@{
                EventType='maintenance.reboot_intent'
                ComputerName=$script:ComputerName
                ScriptName=$script:ScriptName
                ScriptVersion=$script:ScriptVersion
                RunId=$script:RunId
                Timestamp=$event.Timestamp
                Status='RebootPlanned'
                PendingRebootAfter=$true
                RebootDelaySeconds=$RebootDelaySeconds
            }
        }
        try {
            $compact = ConvertTo-Json -InputObject $record -Depth 12 -Compress -ErrorAction Stop
            $written = Write-MaintenanceTelemetryLine -Path $script:TelemetryPath -JsonLine $compact -ErrorAction Stop
            if (($written -is [bool] -and -not $written) -or ($false -eq $written.Success)) { throw 'Framework reported a write failure.' }
        }
        catch {
            Add-ReportingError "NDJSON write failed. $($_.Exception.Message)"
            if ($saved) {
                $event.Status = $script:OverallResult
                $event.ExitCode = $script:ExitCode
                $event.FailureMessage = $script:FailureMessage
                $event.ReportingErrors = @($script:ReportingErrors)
                try { Save-UpdateSnapshot $event }
                catch { Add-ReportingError "Snapshot error update failed. $($_.Exception.Message)" }
            }
        }
    }
    catch { Add-ReportingError "JSON telemetry failed. $($_.Exception.Message)" }
}

function Complete-Run {
    param([Parameter(Mandatory)][string]$Status,[Parameter(Mandatory)][int]$Code)
    $script:OverallResult = $Status
    $script:ExitCode = $Code
    if ($script:TextWriteFailed) { Add-ReportingError 'One or more staged text log writes failed.' }

    if ($script:LogSession) {
        # Never append again once this file has been handed to the publisher.
        $level = if ($script:ExitCode -in 0,3010) { 'OK' } else { 'ERROR' }
        Write-Log ("Update pass completed. Status={0} ExitCode={1} Warnings={2} Errors={3} Restart={4}. See the latest JSON for the final result." -f
            $script:OverallResult,$script:ExitCode,$script:WarningCount,$script:ErrorCount,$script:RebootOutcome) $level
        if ($script:TextWriteFailed -and -not $script:ReportingErrors.Count) { Add-ReportingError 'Final text log write failed.' }
        try {
            $published = Publish-MaintenanceLog -LogSession $script:LogSession -ErrorAction Stop
            if ($true -ne $published.Published) { throw "Staged file retained at $($script:RuntimeLogPath)" }
            Write-Host "Published completed script 06 text log for Elastic: $script:PublishedLogPath" -ForegroundColor Green
        }
        catch { Add-ReportingError "Text log publication failed. $($_.Exception.Message)" }
        $script:RuntimeLogPath = $null
    }
    if ($script:YamlLogPath) { Write-YamlLog }
    if ($script:RebootRequested -and -not $script:ReportingErrors.Count) {
        Write-Telemetry -Intent
        if (-not $script:ReportingErrors.Count) { return }
    }
    if ($script:RebootRequested) {
        $script:RebootRequested = $false
        $script:RebootOutcome = 'DeferredReportingFailure'
        Write-Warning 'Automatic restart held because the run could not be recorded. Check local logs before restarting.'
    }
    Write-Telemetry
    if ($script:ReportingErrors.Count -and $script:YamlLogPath) { Write-YamlLog }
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
    $script:FreezeState = Get-CCFreeze41
    if ($script:FreezeState -notin 'Thawed','NotInstalled') {
        throw "Deep Freeze $($script:FreezeState) ($script:FreezeNote). Update activity is blocked."
    }
}

function Assert-UpdateWorkAllowed {
    # Reboot permission and update permission are independent.
    Assert-Lab26Thawed
    if ($script:QueuedScan) {
        $now = Get-Date
        if ($now.DayOfWeek -ne 'Sunday' -or $now.TimeOfDay -lt [timespan]'01:00:00' -or
            $now.TimeOfDay -ge [timespan]'20:45:00') { throw 'Scheduled Windows Update window is closed.' }
        $policy = Get-MaintenancePolicy -Path 'C:\Scripts\Maintenance.Policy.json' -ErrorAction Stop
        $check = Test-MaintenanceWindow -ScriptName $script:ScriptName -Policy $policy
        if ($true -ne $check.Allowed) { throw 'Maintenance policy does not permit this queued pass.' }
    }
}

function Request-UpdateRestart {
    # Called after publication. Only the native command's result confirms scheduling.
    $script:WUStage = 'Reboot'
    try {
        Assert-UpdateRebootThawed
        if (-not (Test-UpdateRebootAllowed)) {
            $script:RebootRequested = $false
            $script:RebootOutcome = 'DeferredOutsideMaintenance'
            if ($script:ExitCode -ne 3) { $script:OverallResult = 'RebootDeferredOutsideMaintenance' }
            Write-Warning 'Maintenance reboot cutoff reached during publication. Restart deferred.'
            return
        }
        & "$env:WINDIR\System32\shutdown.exe" /r /f /t $RebootDelaySeconds /c 'Windows Update installation completed. Restart to finish applying pending updates.' | Out-Null
        $script:ShutdownExitCode = $LASTEXITCODE
        if ($null -eq $script:ShutdownExitCode -or $script:ShutdownExitCode -ne 0) {
            throw "shutdown.exe returned exit code $($script:ShutdownExitCode)."
        }
        $script:RebootInitiated = $true
        $script:RebootOutcome = 'Scheduled'
        Write-Host "Restart scheduled in $RebootDelaySeconds seconds. Keep the computer thawed until updates finish."
    }
    catch {
        $script:WUError = Get-LabWUFailure $_
        $script:FailureMessage = $_.Exception.Message
        $script:OverallResult = 'RebootRequestFailed'
        $script:RebootOutcome = 'Failed'
        $script:ExitCode = 2
        $script:ErrorCount++
        Write-Warning "Restart was not scheduled. $script:FailureMessage"
    }
}

# Main
if (-not (Test-IsAdministrator) -or -not [Environment]::Is64BitProcess) {
    Write-Error 'Run Script 06 with 64-bit Windows PowerShell as Administrator or SYSTEM.' -ErrorAction Continue
    exit 1
}
try {
    $script:WUStage = 'Framework'
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)
    if ($currentFrameworkVersion -lt [version]'2.4.0') {
        throw "Script 06 requires Maintenance.Framework.psm1 version 2.4.0 or newer. Found $currentFrameworkVersion."
    }
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogFolder -ErrorAction Stop
    $script:WUStage = 'Logging'
    Initialize-Logging
}
catch {
    $script:WUError = Get-LabWUFailure $_
    $script:FailureMessage = $_.Exception.Message
    $script:ErrorCount++
    $script:OverallResult = 'Failed'
    $script:ExitCode = 1
    Write-Error "Script 06 preflight failed. $script:FailureMessage" -ErrorAction Continue
    # The local snapshot is independent of the shared NDJSON writer.
    Write-Telemetry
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
    Assert-UpdateWorkAllowed
    Write-Log "Deep Freeze state verified: $script:FreezeState ($script:FreezeNote)." 'INFO'
    Ensure-PSWindowsUpdate
    $script:WUStage = 'BeforeScan'
    $script:LastUpdateBefore = Get-LastSuccessfulUpdate
    $script:RebootBefore = Get-PendingRebootState
    if ($ResetWUComponentsFirst) {
        $script:WUStage = 'Reset'
        Reset-WUComponentsSafe
        Import-LabVerifiedWU
    }

    # Scan only after any requested reset. Use a fresh baseline for targeting.
    $script:WUStage = 'BeforeScan'
    $script:UpdatesBefore = @(Get-AvailableUpdateSnapshot -Phase 'Before')
    $script:P4BeforeOK = $true
    $script:Wave26.OfferedBefore = (@($script:UpdatesBefore | Where-Object { Test-Lab26Offer $_ }).Count -gt 0)
    $script:WUStage = 'Install'
    Install-AvailableWindowsUpdates
    $script:InstallComplete = $true

    $script:BuildAfter = Get-WindowsBuildSnapshot
    $script:LastUpdateAfter = Get-LastSuccessfulUpdate
    $script:WUStage='AfterScan'
    $script:UpdatesAfter = @(Get-AvailableUpdateSnapshot -Phase 'After')
    $script:P4AfterOK=$true
    $script:RebootAfter = Get-PendingRebootState

    $script:WUStage='Summary'
    $summary = Get-UpdateSummary

    if ($summary.AvailableBeforeScan -lt $summary.AvailableBefore) {
        Write-Log ("Pre-scan count {0}. The combined list contains {1} unique offers including install candidates." -f
            $summary.AvailableBeforeScan,$summary.AvailableBefore) 'WARN'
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

    if ($summary.Unconfirmed -gt 0) {
        Write-Log "$($summary.Unconfirmed) update(s) have no final installation result. See UnconfirmedUpdates." 'WARN'
    }
    if ($summary.Failed -gt 0) {
        $status = 'CompletedWithUpdateFailures'
        $code = 3
    }
    elseif ($null -eq $script:RebootAfter.Required) {
        throw 'The restart requirement could not be determined. Review the pending reboot checks.'
    }
    elseif ($script:RebootAfter.Required) {
        # Script 15 must stop closeout even when other updates remain or a coordinator owns the restart.
        $status = 'SuccessRebootRequired'
        $code = 3010
    }
    elseif ($summary.RemainingAfter -gt 0) {
        $status = 'CompletedWithRemainingUpdates'
        $code = 0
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
            $script:WUStage = 'RebootCheck'
            Assert-UpdateRebootThawed
            $script:RebootRequested = $true
            $script:RebootOutcome = 'Planned'
            Write-Log "A restart will be requested with a $RebootDelaySeconds second delay after recording the pass. Keep this computer thawed." 'INFO'
        }
        else {
            $script:RebootOutcome = if ($NoReboot) { 'DeferredByNoReboot' } else { 'DeferredOutsideMaintenance' }
            Write-Log "Restart required and deferred. Reason: $script:RebootOutcome." 'INFO'
        }
    }

}
catch {
    $script:WUError = Get-LabWUFailure $_
    $script:FailureMessage = $_.Exception.Message
    $script:RebootRequested = $false
    Write-Log "Script failed during $($script:WUStage). $script:FailureMessage" 'ERROR'
    if ($script:WUStage -in 'Install','AfterScan','Summary','RebootCheck' -and $script:FreezeState -in 'Thawed','NotInstalled') {
        if (-not $script:BuildAfter) { $script:BuildAfter = Get-WindowsBuildSnapshot }
        if (-not $script:LastUpdateAfter) { $script:LastUpdateAfter = Get-LastSuccessfulUpdate }
        if (-not $script:RebootAfter) { $script:RebootAfter = Get-PendingRebootState }
    }
    $status = 'Failed'
    $code = 2
}

Complete-Run -Status $status -Code $code
if ($script:RebootRequested -and -not $script:ReportingErrors.Count) {
    Request-UpdateRestart
    Write-YamlLog
    Write-Telemetry
}
exit $script:ExitCode
