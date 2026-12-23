# TechConsoleForcePatch: 1.0.0
# ScriptVersion: 2.3.22
# LastUpdated: 2026-12-21
#requires -Version 5.1
<#
.SYNOPSIS
    Compton College weekend application maintenance. Run elevated in 64-bit Windows PowerShell.
.DESCRIPTION
    AuditOnly (alias WhatIf) inspects the local machine. AdobeAuditOnly performs separate
    checks of the selected cache manifest and outstanding file size. Neither publishes.
    A normal run validates Deep Freeze before servicing, defers open Adobe/Office apps,
    and uses the n8n cache for x64 Acrobat and Reader. Other supported Adobe apps
    use targeted RUM. WinGet uses exact IDs. A final offer scan and installed-version
    evidence distinguish verified updates, deferred items, failures and unknown outcomes.
    BrowserAuditOnly and BrowserPilot remain separate modes with their own telemetry.
    Force and AdobeThawedConfirmed are compatibility flags and cannot bypass safety checks.
    SkipStoreScan suppresses the general Store update request. AttemptMSStore separately
    opts in to targeted WinGet Store packages. Neither changes machine Store policy.
.NOTES
    Exit 0 completed or frozen deferral. Inspect Status for warnings.
    Exit 1 blocked or failed. Exit 2 outstanding work or review. Exit 4 reporting failed.
    Exit 3010 reboot requested. This script does not initiate a restart.
#>
# Changes v2.3.22: guarded servicing, split Adobe channels, per-source verification,
# bounded process/output waits, one-instance control and reliable report publishing.
# Historical changes below describe earlier versions.
# Changes v2.3.21: Capture WinGet offers and pre-vendor versions. Add locally approved vendor MSI fallback.
# Changes v2.3.13: Add exact inventory publisher to remaining package telemetry.
# Changes v2.3.12 (2026-12-09): Close interactive Adobe applications before running RUM.
# Changes v2.3.11 (2026-12-09): Stage and verify missing Adobe RUM before Adobe maintenance.
# Changes v2.3.10 (2026-12-09): Run Adobe maintenance without manual thaw confirmation.
# Changes v2.3.9 (2026-12-09): Request a Microsoft Store update scan before WinGet preflight.
# Changes v2.3.8 (2026-12-07): Scope version queries to their source; default
# blank sources to winget. Track installer-requested app/PC restarts, avoid
# retrying pending app restarts, and report them separately from failed updates.
# Previous changes v2.3.6 (2026-12-03): Replace upgrade --all with per-ID passes that
# defer App Installer in every source; keep attempt evidence on inventory failure.
# Validate WinGet before updates; distinguish launch failures from timeouts.
# App Installer servicing is separate: this script never registers user packages
# as SYSTEM or changes pins to work around a self-update failure.
# Changes v2.3.5 (2026-11-03): Select tar archive extraction for SYSTEM WinGet
# runs using the settings path reported by winget --info; merge with backup.
# Changes v2.3.2 (2026-11-02): Accept source-filtered WinGet tables without a
# Source column; safely match truncated names by prefix plus installed version;
# deduplicate IDs and report recognized rows and available-version evidence.
# Changes v2.3.1 (2026-10-28): Firefox pending-update reporting; shared scheduled
# task deadline; unlimited manual waits, including name-based installer retries.
# Previous: v2.3.0 adds SYSTEM-aware WinGet preflight, native executable selection,
#          numeric package version ordering, bounded execution and diagnostic telemetry.
#          No user alias/PATH edits or automatic App Installer repairs.
# Previous: v2.2.0 adds application inventory for maintenance planning.
#          v2.1.8 fixes Windows PowerShell 5.1 generic-list array conversion in telemetry.
#          v2.1.7 fixes telemetry parameter binding for ordered dictionaries and
#          routes NDJSON writes through Maintenance.Framework to avoid file-lock issues.
#          v2.1.6 adds Elastic-ready per-application update telemetry: updated count,
#          before/after versions, failures, remaining updates, explicit-target packages,
#          and packages blocked/deferred by WinGet pins.
#          v2.1.5 adds Maintenance.Framework v2.4 staged text logging.

[CmdletBinding()]
param(
    [ValidateSet('Auto','Manual','Scheduled')][string]$ExecutionMode = 'Auto',
    [string]$ScheduledTaskName = '04. Weekend Apps Update',
    [ValidateRange(0,300)][int]$TaskLogReserveSeconds = 60,
    # Scheduled task deadlines can shorten each operation timeout.
    [ValidateRange(5,120)][int]$WingetPreflightTimeoutSeconds = 20,
    [ValidateRange(10,600)][int]$WingetQueryTimeoutSeconds = 120,
    [ValidateRange(1,120)][int]$WingetUpgradeTimeoutMinutes = 45,
    [switch]$BrowserAuditOnly,
    [switch]$BrowserPilot,
    [string]$PilotComputer,
    [switch]$IncludeUnknown = $true,
    [switch]$IncludePinned = $false,

    [switch]$AttemptMSStore = $false,
    [switch]$UpdateAdobe = $true,
    [switch]$AdobeThawedConfirmed, # Accepted for compatibility with older task arguments.
    [switch]$UpdateOffice = $true,
    [ValidateRange(1,180)][int]$OfficeWaitMinutes = 30,
    [string]$LogPath = "$env:SystemDrive\Logs\03_Weekend_Apps_Update.log",
    [Alias('WhatIf')][switch]$AuditOnly,
    [switch]$AdobeAuditOnly,
    [switch]$SkipStoreScan,
    [switch]$Force
)

# Packages deliberately deferred from unattended targeted retries.
# App Installer contains WinGet itself and can fail when attempting to update
# the servicing component that is currently executing the maintenance run.
$SpecialHandlingPackageIds = @(
    'Microsoft.AppInstaller'
    'Microsoft.DesktopAppInstaller'
    '9NBLGGH4NNS1'
)

$ErrorActionPreference = 'Stop'

$ScriptVersion = '2.3.22'
$ScriptName = '03_Weekend_Apps_Update.ps1'
$ComputerName = $env:COMPUTERNAME
$ExecutionStart = Get-Date
$script:EffectiveExecutionMode = 'Manual'
$script:TaskDeadline = $null
$script:TaskTimeLimit = $null
$script:AdobeUpdateState = [ordered]@{ Status='NotRun'; Verification='RequiresPostRebootInventory' }
$script:StoreUpdateScan = [ordered]@{ Status='NotRun'; AttemptUtc=$null; ReturnCode=$null; ErrorMessage=$null }
$script:FirefoxUpdateState = $null
$RunId = [guid]::NewGuid().Guid
$WarningCount = 0
$ErrorCount = 0
$script:WingetSelectedPath = $null
$script:WingetPreflightComplete = $false
$script:WingetPreflight = [ordered]@{ Status='NotRun' }
$script:WingetInvocations = New-Object System.Collections.Generic.List[object]
$script:WingetExecutionBlocked = $false
$script:WingetBlockReason = $null
$script:FinalUpgradeInventoryComplete = $false
$script:PendingApplicationRestarts = @{}
$script:InstallerRebootRequired = $false
$script:WingetArchiveSettings = [ordered]@{ Status='NotRun' }
$ApplicationResults = New-Object System.Collections.Generic.List[object]
$TelemetryDirectory = Join-Path $env:SystemDrive 'Logs'
$TelemetryNdjsonPath = Join-Path $TelemetryDirectory 'Maintenance-Telemetry.ndjson'
$TelemetryLatestPath = Join-Path $TelemetryDirectory '03_Weekend_Apps_Update.latest.json'
$ApplicationInventoryPath = Join-Path $TelemetryDirectory '03_Weekend_Apps_Update.app-inventory.latest.json'


$script:AdobeCacheRoot='\\SERVER\DeploymentShare\Installers\Adobe_Reader'
$script:GateBlocked=$false
$script:CCBusy=$false
$script:CCReboot=$false
$script:BusyReason=$null
$script:InitialFreeze='Unchecked'
$script:InitialFreezeNote=''
$script:FreezeState421='Unchecked'
$script:FreezeNote=''
$script:PendingComputerRestarts=@{}
$script:LatestAttempt=@{}
$script:InstalledRows=@()
$script:ReportingFailure=$null
$script:LogReady=$false
$script:P4Explicit=@()
$script:FullRunStarted=$false
$script:RuntimeError=$null
$script:FailureLine=$null

# All servicing paths pass through this interlock. A read-only local audit never
# loads the framework, contacts the share, launches WinGet, or writes reports.
function Assert-ApplicationWrite {
    param([string]$Operation='application maintenance')
    if ($AuditOnly -or $AdobeAuditOnly -or $BrowserAuditOnly) { throw "Cannot run $Operation in audit mode." }
    if ($script:GateBlocked -or $script:CCBusy -or $script:WingetExecutionBlocked) {
        throw "No additional changes permitted during $Operation."
    }
    if ($script:TaskDeadline) { $null=Get-ApplicationRemainingSeconds }
    $live=Get-CCFreeze41
    $script:FreezeState421=$live
    if ($live -notin 'Thawed','NotInstalled' -or $live -ne $script:InitialFreeze) {
        $script:GateBlocked=$true
        throw "Stopped before $Operation. Deep Freeze changed or is unverified ($live). $script:FreezeNote"
    }
    if ($script:TaskDeadline) { $null=Get-ApplicationRemainingSeconds }
}

function Get-WingetCandidates {
    # Only consider native App Installer binaries under WindowsApps. A PATH
    # entry can belong to a different account or to an unrelated executable.
    $native=if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    $arch=switch ($native) { 'AMD64' {'x64'} 'ARM64' {'arm64'} 'x86' {'x86'} default {return} }
    $root=if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }
    $apps=Join-Path $root 'WindowsApps'
    $registered=@()
    if (!(Test-WingetSystemIdentity)) {
        try {
            $registered=@(Get-AppxPackage -Name Microsoft.DesktopAppInstaller -ErrorAction Stop |
                Where-Object { $_.InstallLocation } | ForEach-Object { $_.InstallLocation.TrimEnd('\') })
        } catch { $registered=@() }
    }
    $folders=@($registered)+@(Get-ChildItem -LiteralPath $apps -Filter 'Microsoft.DesktopAppInstaller_*' -Directory -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    $found=@{}
    foreach ($folder in $folders) {
        if (!$folder -or (Split-Path -Path $folder -Parent) -ine $apps) { continue }
        if ((Split-Path -Path $folder -Leaf) -notmatch '^Microsoft\.DesktopAppInstaller_(\d+\.\d+\.\d+\.\d+)_(x64|x86|arm64)__8wekyb3d8bbwe$') { continue }
        if ($Matches[2] -ne $arch) { continue }
        try { $v=[version]$Matches[1] } catch { continue }
        $path=Join-Path $folder 'winget.exe'
        if ($found.ContainsKey($path) -or !(Test-Path -LiteralPath $path -PathType Leaf -ErrorAction SilentlyContinue)) { continue }
        $found[$path]=[pscustomobject]@{ Path=$path; PackageVersion=$v; Registered=($folder -in $registered)
            Origin='NativeAppInstaller'; Architecture=$arch }
    }
    $found.Values | Sort-Object Registered,PackageVersion -Descending
}

function Get-UninstallValues {
    param([Parameter(Mandatory)]$Key)
    # Read selected string values only. Avoid converting unrelated malformed
    # binary or integer registry data through the PowerShell property provider.
    $fields=[ordered]@{ PSChildName=$Key.PSChildName }
    foreach ($field in 'DisplayName','DisplayVersion','Publisher','InstallLocation','ReleaseType','SystemComponent','WindowsInstaller') {
        $value=$Key.GetValue($field,$null)
        if ($null -ne $value -and $value -isnot [string] -and $value -isnot [int] -and $value -isnot [long]) {
            throw "Unexpected registry data type for $field."
        }
        $fields[$field]=$value
    }
    [pscustomobject]$fields
}

function Get-UninstallRecord {
    param([Parameter(Mandatory)][string]$Path)
    $key=Get-Item -LiteralPath $Path -ErrorAction Stop
    try { Get-UninstallValues $key } finally { $key.Dispose() }
}

function Get-LocalApplicationAudit {
    $state=Get-CCFreeze41
    $note=$script:FreezeNote
    $candidates=@(Get-WingetCandidates)
    $browsers=@(Get-CCBrowsers41)
    $task=@(Get-ScheduledTask -TaskName $ScheduledTaskName -ErrorAction SilentlyContinue)
    $inventory=Get-ApplicationMaintenanceInventory -RegistryOnly
    $adobe=@($inventory.Applications | Where-Object { $_.Name -match '^Adobe (Acrobat|Reader)' })
    $office=Get-OfficeClientPath
    $framework=Test-Path -LiteralPath 'C:\Scripts\Maintenance.Framework.psm1' -PathType Leaf
    [pscustomobject][ordered]@{
        ComputerName=$ComputerName; ScriptVersion=$ScriptVersion; Mode='LocalAudit'
        DeepFreezeState=$state; DeepFreezeDetail=$note
        FreezeAllowsChanges=($state -in 'Thawed','NotInstalled')
        ScheduledTask=if ($task.Count -eq 1) { [string]$task[0].State } elseif ($task.Count) { 'Ambiguous' } else { 'Unavailable' }
        FrameworkPresent=$framework
        WinGetCandidates=$candidates.Count; PreferredExecutable=($candidates | Select-Object -First 1 -ExpandProperty Path)
        OfficeClient=$office; RegistryStatus=$inventory.RegistryStatus; Applications=$inventory.Applications.Count
        AdobeInstalled=(@($adobe | ForEach-Object { "$($_.Name) $($_.Version)" }) -join ', ')
        InstalledBrowsers=(@($browsers | ForEach-Object { "$($_.Browser) $($_.Version)" }) -join ', ')
        UpdatesRequested=$false; Verification='Local prerequisites only'
    }
}

function Get-OperationTimeout {
    param([int]$LimitSeconds)
    # A zero task remainder denotes a manual run without a shared deadline.
    $remaining=Get-ApplicationRemainingSeconds
    if ($remaining -gt 0 -and ($LimitSeconds -le 0 -or $remaining -lt $LimitSeconds)) { return $remaining }
    return $LimitSeconds
}

function Wait-ApplicationInstaller {
    param([Parameter(Mandatory)]$Process,[int]$Seconds,[string]$Label)
    try {
        $null=$Process.Handle
        $limit=Get-OperationTimeout $Seconds
        if ($limit -gt 0) {
            if (!$Process.WaitForExit($limit * 1000)) { throw "$Label has not exited. Check for an active installer before retrying." }
        } else { $Process.WaitForExit() }
        $Process.Refresh()
        if ($null -eq $Process.ExitCode) { throw "Missing $Label exit code." }
        return [int]$Process.ExitCode
    } catch {
        $script:CCBusy=$true
        $script:BusyReason=$_.Exception.Message
        throw
    } finally { $Process.Dispose() }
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
                    if (!$p.WaitForExit(8000)) {try { $p.Kill() } catch {}; throw 'DFC timed out'}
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
        $pattern='DeepFrz|DfDisk|FarDisk|DFVol|DFServ|Deep\s*Freeze'
        $drivers=@(Get-CimInstance -ClassName Win32_SystemDriver -OperationTimeoutSec 15 -ErrorAction Stop)
        if (!$drivers.Count) {throw 'Driver inventory returned no records'}
        $services=@(Get-CimInstance -ClassName Win32_Service -OperationTimeoutSec 15 -ErrorAction Stop)
        if (!$services.Count) {throw 'Service inventory returned no records'}
        foreach ($driver in ($drivers+$services)) {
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
function Test-CCFreeze421 {
    Assert-ApplicationWrite 'vendor installation'
    return $true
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
function Get-CCVersion41($value) {
    if ([string]$value -match '^\d+(\.\d+){1,3}$') {
        try {return [version](($value.ToString().Split('.')+@('0','0') | Select-Object -First 4) -join '.')} catch {}
    }
}
function Get-CCRelease41($b) {
    $v='';$uri='';$hash='';$signer=''
    $web=@{UseBasicParsing=$true;TimeoutSec=12;ErrorAction='Stop'}
    switch ($b.Browser) {
        {$_ -in 'Firefox','Firefox ESR'} {
            $json=Invoke-RestMethod @web -Uri 'https://product-details.mozilla.org/1.0/firefox_versions.json'
            $tag=if ($b.Browser -eq 'Firefox ESR') {$json.FIREFOX_ESR} else {$json.LATEST_FIREFOX_VERSION}
            if ($tag -notmatch '^\d+\.\d+(?:\.\d+)?(?:esr)?$' -or (($tag -match 'esr$') -ne ($b.Browser -eq 'Firefox ESR'))) {throw 'Channel mismatch'}
            $v=$tag -replace 'esr$',''
            $uri="https://download-installer.cdn.mozilla.net/pub/firefox/releases/$tag/win64/en-US/Firefox%20Setup%20$tag.exe"
            $signer='Mozilla Corporation'
        }
        'Chrome' {
            $json=Invoke-RestMethod @web -Uri 'https://versionhistory.googleapis.com/v1/chrome/platforms/win64/channels/stable/versions/all/releases?pageSize=50'
            $v=$json.releases | Where-Object {$_.serving.startTime -and !$_.serving.endTime -and $_.fraction -eq 1 -and $_.version -match '^\d+\.\d+\.\d+\.\d+$'} | Sort-Object {[version]$_.version} -Descending | Select-Object -First 1 -ExpandProperty version
            $uri='https://dl.google.com/dl/chrome/install/googlechromestandaloneenterprise64.msi'
            $signer='Google LLC'
        }
        'Edge' {
            $data=Invoke-RestMethod @web -Uri 'https://edgeupdates.microsoft.com/api/products?view=enterprise'
            $release=($data | Where-Object Product -eq 'Stable').Releases | Where-Object {$_.Platform -eq 'Windows' -and $_.Architecture -eq 'x64'} | Sort-Object {[version]$_.ProductVersion} -Descending | Select-Object -First 1
            $v=$release.ProductVersion
            $artifact=$release.Artifacts | Where-Object ArtifactName -eq 'msi' | Select-Object -First 1
            if ($artifact.Location -match '^https://[a-z0-9.-]+\.(microsoft\.com|msedge\.net)/' -and $artifact.Hash -match '^[a-f0-9]{64}$') {$uri=$artifact.Location;$hash=$artifact.Hash}
            $signer='Microsoft Corporation'
        }
    }
    if (!(Get-CCVersion41 $v)) {throw 'No valid reference'}
    [pscustomobject]@{Version=$v;Uri=$uri;Hash=$hash;Signer=$signer}
}
function Test-CCWindow41 {
    if ($BrowserPilot) {
        return ($PilotComputer -eq $env:COMPUTERNAME -and $ExecutionMode -ne 'Scheduled' -and (Test-CCFreeze421))
    }
    $now=Get-Date
    if ($script:EffectiveExecutionMode -ne 'Scheduled' -or ![Security.Principal.WindowsIdentity]::GetCurrent().IsSystem -or $now.DayOfWeek -ne 'Sunday' -or $now.Hour -ne 2 -or $now.Minute -ge 40) {return $false}
    if ($script:TaskDeadline -and (Get-ApplicationRemainingSeconds) -lt 300) {return $false}
    return ((Test-CCFreeze421))
}
function Assert-CCReady41($b) {
    if ($script:InstallerRebootRequired -or $script:CCReboot -or $script:CCBusy) { throw 'Earlier installer or restart pending' }
    if ($BrowserPilot) {
        if ($b.Id -ne 'Google.Chrome' -or (Get-Process -Name msiexec -ErrorAction SilentlyContinue)) {throw 'Wrong browser or MSI busy'}
        if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {throw 'Windows restart pending'}
        $task42=Get-ScheduledTask -TaskName $ScheduledTaskName -ErrorAction Stop
        if ($task42.State -contains 'Running') {throw 'Scheduled maintenance running'}
    }
    if (!(Test-CCWindow41)) {throw 'Outside allowed maintenance window or execution context'}
    if (@(Get-Process -Name 'explorer' -ErrorAction SilentlyContinue).Count) {throw 'Interactive desktop present'}
    if ($b.Architecture -ne 'x64' -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {throw 'Review architecture'}
    $process=[IO.Path]::GetFileNameWithoutExtension($b.File)
    if (Get-Process -Name $process -ErrorAction SilentlyContinue) {throw 'Browser running'}
    if ($script:PendingApplicationRestarts.ContainsKey($b.Id)) {throw 'Restart pending'}
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {throw 'System restart pending'}
    if ($b.Browser -like 'Firefox*') {
        if ($b.File -ne "$env:ProgramFiles\Mozilla Firefox\firefox.exe") {throw 'Custom Firefox directory'}
        $keys=Get-Item -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction Stop |
            ForEach-Object { try { Get-UninstallValues $_ } finally { $_.Dispose() } } |
            Where-Object { $_.DisplayName -match '^Mozilla Firefox( ESR)? \(x64 en-US\)$' -and $_.Publisher -eq 'Mozilla' -and
                           $_.InstallLocation -and $_.InstallLocation.TrimEnd('\') -eq (Split-Path $b.File) }
        if (@($keys).Count -ne 1) {throw 'Review Firefox locale'}
        if (Test-Path (Join-Path (Split-Path $b.File) 'distribution\policies.json')) {throw 'Firefox policy file'}
        $policies=@('Mozilla\Firefox')
    } elseif ($b.Browser -eq 'Edge') {$policies=@('Microsoft\EdgeUpdate','Microsoft\Edge')} else {$policies=@('Google\Update','Google\Chrome')}
    foreach ($policy in $policies) {
        foreach ($root in @('HKLM:\SOFTWARE\Policies','HKLM:\SOFTWARE\WOW6432Node\Policies')) {
            $key=Join-Path $root $policy
            if (Test-Path $key -ErrorAction Stop) {
                if ((Get-Item $key -ErrorAction Stop).Property -match 'Update|Target|Channel|Rollback|Pin|Version') {throw 'Update policy present'}
            }
        }
    }
}
function Install-CCBrowser41($b,$release) {
    if (!$release.Uri) {throw 'No verified installer URL'}
    Assert-CCReady41 $b
    $folder=Join-Path $env:ProgramFiles ('ComptonBrowser-'+[guid]::NewGuid())
    $null=New-Item -ItemType Directory -Path $folder -ErrorAction Stop
    $keep=$false
    try {
        $fire=$b.Browser -like 'Firefox*'
        $file=Join-Path $folder $(if ($fire) {'setup.exe'} else {'setup.msi'})
        Invoke-WebRequest -Uri $release.Uri -UseBasicParsing -TimeoutSec 75 -OutFile $file -ErrorAction Stop
        if ($release.Hash -and (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $release.Hash) {throw 'Vendor hash mismatch'}
        $sig=Get-AuthenticodeSignature -FilePath $file
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -ne $release.Signer) {throw 'Unverified installer signature'}
        Assert-CCReady41 $b
        $current=Get-CCBrowsers41 | Where-Object File -eq $b.File
        if ($current.Version -ne $b.Version -or $current.Browser -ne $b.Browser) {throw 'Installation changed during download'}
        if ($fire) {$exe=$file;$params41='/S'} else {
            $exe="$env:WINDIR\System32\msiexec.exe";$params41='/i "'+$file+'" /qn /norestart REBOOT=ReallySuppress'
        }
        $proc=Start-Process -FilePath $exe -ArgumentList $params41 -PassThru -ErrorAction Stop
        try { $code=Wait-ApplicationInstaller $proc 210 'Browser installer' }
        catch { $keep=$true; throw }
        if ($code -in 3010,1641) { $script:CCReboot=$true; $script:InstallerRebootRequired=$true; return 'Vendor requested restart' }
        if ($code -ne 0) { throw "Vendor exit $code" }
        return 'Vendor returned success'
    } finally {if (!$keep) {Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue}}
}
function ConvertFrom-WingetApplicationList {
    param([AllowEmptyCollection()][string[]]$Lines,[string]$SourceName="winget")
    $columns = $null
    $rows = New-Object 'System.Collections.Generic.List[object]'
    foreach ($line in $Lines) {
        $raw = [string]$line
        if ($raw -match '^Name\s+Id\s+Version(?:\s+Available)?(?:\s+Source)?\s*$') {
            $idAt = $raw.IndexOf('Id', 4)
            $versionAt = $raw.IndexOf('Version', $idAt + 2)
            $availableAt = $raw.IndexOf('Available', $versionAt + 7)
            $sourceAt = $raw.IndexOf('Source', $versionAt + 7)
            $columns = @{Id=$idAt;Version=$versionAt;Available=$availableAt;Source=$sourceAt}
            continue
        }
        if (-not $columns -or $raw.Length -le $columns.Version -or $raw.Trim() -match '^-{3,}') { continue }
        $id = $raw.Substring($columns.Id, $columns.Version - $columns.Id).Trim()
        $name = $raw.Substring(0, $columns.Id).Trim().Trim([char]0)
        # Use the selected source when the CLI omits a column. The CLI can omit
        # its Source column when all rows have the same selected source.
        $source = $SourceName
        if ($columns.Source -ge 0) {
            $source = if ($raw.Length -gt $columns.Source) { $raw.Substring($columns.Source).Trim() } else { '' }
        }
        if (-not $name -or $source -ne $SourceName -or $id -notmatch '^[A-Za-z0-9][A-Za-z0-9+_.-]+$' -or $id -match '\.\.\.') { continue }
        $versionEnd = $raw.Length
        foreach ($offset in @($columns.Available, $columns.Source)) {
            if ($offset -gt $columns.Version -and $offset -lt $versionEnd) { $versionEnd = $offset }
        }
        $version = $raw.Substring($columns.Version, $versionEnd - $columns.Version).Trim()
        $available = $null
        if ($columns.Available -ge 0 -and $raw.Length -gt $columns.Available) {
            $availableEnd = if ($columns.Source -gt $columns.Available -and $columns.Source -lt $raw.Length) { $columns.Source } else { $raw.Length }
            $candidate = $raw.Substring($columns.Available, $availableEnd - $columns.Available).Trim()
            if ($candidate) { $available = $candidate }
        }
        $truncated = $name -match '(?:\u2026|\.\.\.)$'
        $prefix = if ($truncated) { $name -replace '(?:\u2026|\.\.\.)$', '' } else { $name }
        $rows.Add([pscustomobject]@{Name=$name;Id=$id;Source=$source;Version=$version;Available=$available;Truncated=$truncated;Prefix=$prefix})
    }
    [pscustomobject]@{
        HeaderRecognized = ($null -ne $columns)
        Rows = [object[]]$rows.ToArray()
    }
}

# Writes color-coded status output to the console and appends the same message to the log file.
function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')]
        [string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    if ($normalizedLevel -eq 'WARNING') { $script:WarningCount++ }
    if ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$ComputerName] [$normalizedLevel] $Message"

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }

    if (!$script:LogReady) { return }
    try { Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8 -ErrorAction Stop }
    catch {
        if (!$script:ReportingFailure) {
            $script:ReportingFailure="Staged logging failed. $($_.Exception.Message)"
            Write-Warning $script:ReportingFailure
        }
    }
}

# Confirms the script is running elevated because package updates and system changes require admin rights.
function Test-IsAdministrator {
    try {
        $identity  = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}

# Only use a native App Installer candidate selected for this run.
function Get-WingetPath {
    if ($script:WingetSelectedPath) { return $script:WingetSelectedPath }
    if ($script:WingetPreflightComplete) { return $null }
    $candidate = Get-WingetCandidates | Select-Object -First 1
    if ($candidate) { return $candidate.Path }
    return $null
}

function ConvertTo-WingetNativeArgument {
    param([AllowEmptyString()][string]$Argument)
    # Windows CommandLineToArgvW quoting; arguments are not sent through a shell.
    if ($Argument -notmatch '[\s"]' -and $Argument.Length -gt 0) { return $Argument }
    return '"' + (($Argument -replace '(\\*)"', '$1$1\"') -replace '(\\+)$', '$1$1') + '"'
}


function Initialize-ApplicationExecutionBudget {
    $system=Test-WingetSystemIdentity
    $scheduled=($ExecutionMode -eq 'Scheduled' -or ($ExecutionMode -eq 'Auto' -and $system))
    if (!$scheduled) { Write-Log 'Manual run. Individual operation limits apply.'; return }
    $script:EffectiveExecutionMode='Scheduled'
    $tasks=@(Get-ScheduledTask -TaskName $ScheduledTaskName -ErrorAction Stop | Where-Object TaskName -eq $ScheduledTaskName)
    if ($tasks.Count -ne 1) { throw "Cannot uniquely resolve scheduled task $ScheduledTaskName." }
    $task=$tasks[0]
    $limit=[Xml.XmlConvert]::ToTimeSpan([string]$task.Settings.ExecutionTimeLimit)
    $script:TaskTimeLimit=$limit.ToString()
    if ($limit -eq [timespan]::Zero) { Write-Log 'Task has no deadline. Individual operation limits apply.'; return }
    $info=Get-ScheduledTaskInfo -InputObject $task -ErrorAction Stop
    $start = $ExecutionStart
    if ($task.State -eq 'Running' -and $info.LastRunTime -le $ExecutionStart -and
        $info.LastRunTime -gt [datetime]'2000-01-01') { $start = $info.LastRunTime }
    $script:TaskDeadline = $start.Add($limit).AddSeconds(-$TaskLogReserveSeconds)
    Write-Log "Scheduled task budget: $limit; operation deadline: $($script:TaskDeadline.ToString('o')); log reserve: $TaskLogReserveSeconds seconds." 'INFO'
}

function Get-ApplicationRemainingSeconds {
    if ($null -eq $script:TaskDeadline) { return 0 }
    $remaining = [math]::Floor(($script:TaskDeadline - (Get-Date)).TotalSeconds)
    if ($remaining -lt 1) { throw 'Scheduled application-update time budget exhausted; preserving remaining time for logs.' }
    return [int]$remaining
}

$script:VendorChecks43=@()
$script:CCBrowserResults=@()
$script:CCBefore=@()
$script:CCTargets=@{}
$script:CCChecks=@()
function Get-CCTarget41($pkg) {
    if ($script:TaskDeadline -and (Get-ApplicationRemainingSeconds) -lt 90) {return}
    if ($script:CCTargets.ContainsKey($pkg)) {return $script:CCTargets[$pkg]}
    $script:CCTargets[$pkg]=$null
    $args41=@('list','--id',$pkg,'--exact','--source','winget','--disable-interactivity','--accept-source-agreements')
    try {
        $q=Invoke-Winget -Arguments $args41 -IgnoreExitCode
        if ($q.ExitCode -ne 0) {return}
        $set=@((ConvertFrom-WingetApplicationList -Lines $q.Output).Rows | Where-Object {$_.Id -eq $pkg})
        if ($set.Count -eq 1) {$script:CCTargets[$pkg]=$set[0];return $set[0]}
    } catch {}
}
function Get-CCAlias41($name,$publisher) {
    if ($publisher -match '^Mozilla($| )' -and $name -match '^Mozilla Firefox( ESR)? \((x64|x86|arm64) [a-z-]+\)$') {
        if ($name -match ' ESR ') {return 'Mozilla.Firefox.ESR'}
        return 'Mozilla.Firefox'
    }
    if ($publisher -match '^Microsoft' -and $name -eq 'Microsoft Edge') {return 'Microsoft.Edge'}
    if ($publisher -match '^Google' -and $name -eq 'Google Chrome') {return 'Google.Chrome'}
    if ($publisher -match '^VideoLAN' -and $name -eq 'VLC media player') {return 'VideoLAN.VLC'}
    if ($publisher -match 'Igor Pavlov' -and $name -match '^7-Zip [0-9.]+ \(x64\)$') {return '7zip.7zip'}
    if ($publisher -match '^Zoom' -and $name -eq 'Zoom Workplace (64-bit)') {return 'Zoom.Zoom'}
    if ($publisher -match '^Dell' -and $name -eq 'Dell Command | Update for Windows Universal') {return 'Dell.CommandUpdate.Universal'}
    if ($publisher -match '^Microsoft' -and $name -eq 'Microsoft OneDrive') {return 'Microsoft.OneDrive'}
    if ($publisher -match '^Adobe' -and $name -match '^Adobe Acrobat Reader .*\(64-bit\)$') {return 'Adobe.Acrobat.Reader.64-bit'}
}
function Get-ApprovedMsi43($id,$path,$hash) {
    if ($hash -notmatch '^[a-fA-F0-9]{64}$' -or (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $hash) {throw 'Unapproved MSI hash'}
    $sig=Get-AuthenticodeSignature -LiteralPath $path
    $signers=@{'VideoLAN.VLC'='^VideoLAN( association)?$';'7zip.7zip'='^Igor Pavlov$';'Zoom.Zoom'='^Zoom (Video Communications|Communications),? Inc\.?$'}
    if (!$signers.ContainsKey($id) -or $sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -notmatch $signers[$id]) {throw 'Unverified vendor signer'}
    $msi=New-Object -ComObject WindowsInstaller.Installer
    $db=$msi.OpenDatabase($path,0)
    if ($db.SummaryInformation(0).Property(7) -notmatch '^x64;') {throw 'Requires x64 MSI'}
    $meta=@{}
    foreach ($key in 'ProductName','ProductVersion','UpgradeCode','ProductCode') {
        $view=$db.OpenView("SELECT Value FROM Property WHERE Property='$key'")
        try {$view.Execute();$meta[$key]=$view.Fetch().StringData(1)} finally {$view.Close()}
    }
    $names=@{'VideoLAN.VLC'='^VLC media player( .*)?$';'7zip.7zip'='^7-Zip( .*)?$';'Zoom.Zoom'='^Zoom( Workplace)?( \(64-bit\))?$'}
    if ($meta.ProductName -notmatch $names[$id] -or $meta.UpgradeCode -notmatch '^\{[0-9A-F-]{36}\}$' -or !(Get-CCVersion41 $meta.ProductVersion)) {throw 'Unexpected MSI product or version'}
    $old=@()
    foreach ($code in $msi.RelatedProducts($meta.UpgradeCode)) {
        $keyPath="HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\$code"
        if (Test-Path -LiteralPath $keyPath -ErrorAction Stop) {
            $old+=Get-UninstallRecord $keyPath
        }
    }
    if ($old.Count -ne 1 -or $old[0].WindowsInstaller -ne 1 -or $old[0].DisplayName -notmatch $names[$id] -or !(Get-CCVersion41 $old[0].DisplayVersion)) {throw 'No unique matching machine MSI'}
    [pscustomobject]@{Id=$id;Before=$old[0].DisplayVersion;Reference=$meta.ProductVersion;ProductCode=$meta.ProductCode;PreviousCode=$old[0].PSChildName;SHA256=$hash}
}
function Assert-Vendor43($id) {
    if (!(Test-CCWindow41) -or $script:CCBusy -or $script:CCReboot -or $script:InstallerRebootRequired -or $script:PendingApplicationRestarts.ContainsKey($id)) {throw 'Window or restart check deferred'}
    $processes=@{'VideoLAN.VLC'=@('vlc');'7zip.7zip'=@('7z','7zG','7zFM');'Zoom.Zoom'=@('Zoom','CptHost','zTscoder')}
    if (Get-Process -Name (@('explorer','msiexec')+$processes[$id]) -ErrorAction SilentlyContinue) {throw 'Active desktop, application or installer'}
    foreach ($reg in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {
        if (Test-Path -LiteralPath $reg -ErrorAction Stop) {throw 'System restart pending'}
    }
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') {throw 'Unsupported architecture'}
}
function Invoke-Vendor43 {
    foreach ($id in 'VideoLAN.VLC','7zip.7zip','Zoom.Zoom') {
        $reg="HKLM:\SOFTWARE\Compton\ApprovedMSI\$id"
        if (!(Test-Path -LiteralPath $reg -ErrorAction Stop)) {continue}
        $rec=[ordered]@{Browser=$id;Id=$id;Before='';After='';Reference='';Attempted=$false;Method='Approved MSI';Reason='';ObservedUtc='';WinGetOffer='';VendorBefore=''}
        try {
            $approval=Get-ItemProperty -LiteralPath $reg -ErrorAction Stop
            if ($approval.Computer -ne $env:COMPUTERNAME) {throw 'Approval is for another computer'}
            $path=Join-Path $env:ProgramFiles "Compton\ApprovedMSI\$id.msi"
            $m=Get-ApprovedMsi43 $id $path $approval.SHA256
            $rec.Before=$m.Before;$rec.After=$m.Before;$rec.Reference=$m.Reference
            if ((Get-CCVersion41 $m.Before) -ge (Get-CCVersion41 $m.Reference)) {throw 'At or above approved version'}
            Assert-Vendor43 $id
            if (@($script:ApplicationResults | Where-Object Id -eq $id).Count) {throw 'WinGet already attempted this application'}
            $pins=Invoke-Winget -Arguments @('pin','list','--disable-interactivity') -IgnoreExitCode
            if ($pins.ExitCode -ne 0 -or !($pins.Output -match 'There are no pins configured')) {throw 'Pins present or unverified'}
            $query=Invoke-Winget -Arguments @('list','--id',$id,'--exact','--source','winget','--disable-interactivity') -IgnoreExitCode
            $rows=@((ConvertFrom-WingetApplicationList -Lines $query.Output).Rows | Where-Object Id -eq $id)
            if ($query.ExitCode -ne 0 -or $rows.Count -ne 1 -or !(Get-CCVersion41 $rows[0].Version) -or (Get-CCVersion41 $rows[0].Version) -ne (Get-CCVersion41 $m.Before)) {throw 'Exact WinGet identity or version unverified'}
            $rec.WinGetOffer=[string]$rows[0].Available
            if ($rec.WinGetOffer) {throw 'WinGet offer present'}
            Assert-Vendor43 $id
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $m.SHA256) {throw 'Installer changed'}
            $rec.Attempted=$true;$rec.VendorBefore=$m.Before;$rec.After=''
            $proc=Start-Process -FilePath "$env:WINDIR\System32\msiexec.exe" -ArgumentList ('/i "'+$path+'" /qn /norestart REBOOT=ReallySuppress') -PassThru -ErrorAction Stop
            $msiCode=Wait-ApplicationInstaller $proc 180 'Approved MSI'
            if ($msiCode -in 3010,1641) { $script:InstallerRebootRequired=$true; $script:CCReboot=$true; throw 'Restart requested' }
            if ($msiCode -ne 0) { throw "MSI exit $msiCode" }
            $verify=Get-ApprovedMsi43 $id $path $approval.SHA256
            $rec.After=$verify.Before
            if ($verify.PreviousCode -ne $m.ProductCode -or (Get-CCVersion41 $rec.After) -ne (Get-CCVersion41 $m.Reference)) {throw 'Installed product unverified'}
            $rec.Reason='Vendor returned success'
        } catch {$rec.Reason=$_.Exception.Message}
        $rec.ObservedUtc=[datetime]::UtcNow.ToString('o')
        $script:VendorChecks43+=[pscustomobject]$rec
        Write-Log "Approved MSI $id $($rec.Before) -> $($rec.After) $($rec.Reason)" $(if ($rec.Attempted -and $rec.Reason -ne 'Vendor returned success') {'WARN'} else {'INFO'})
    }
}

function Invoke-CCBrowser41 {
    $pins=$null
    $script:CCTargets=@{}
    $general=@()
    $listed=$false
    try {
        $all=Invoke-Winget -Arguments @('list','--source','winget','--disable-interactivity','--accept-source-agreements') -IgnoreExitCode
        $parsed41=ConvertFrom-WingetApplicationList -Lines $all.Output
        if ($all.ExitCode -eq 0 -and $parsed41.HeaderRecognized) {$general=@($parsed41.Rows);$listed=$true}
    } catch {}
    $nowApps=@(Get-CCBrowsers41)
    if ($script:CCBusy -or $script:WingetExecutionBlocked -or $script:GateBlocked) { throw 'Servicing blocked during browser review.' }
    foreach ($b in $nowApps) {
        $old=$script:CCBefore | Where-Object Slot -eq $b.Slot | Select-Object -First 1
        $result=[ordered]@{Browser=$b.Browser;Slot=$b.Slot;Architecture=$b.Architecture;Id=$b.Id;Before=[string]$old.Version;After=$b.Version;Reference='';General='Unknown';Targeted='Not needed';Method='No change';Result='Unknown';Reason='';Attempted=$false;ObservedUtc=''}
        try {
            if (!$b.Id -or !$b.Version) {throw 'Unverified channel or executable version'}
            $hit=@($general | Where-Object {$_.Id -eq $b.Id -and $_.Version -eq $b.Version})
            $initial=@($preMain+$preExplicit | Where-Object Id -eq $b.Id)
            $result.WinGetOffer=if ($initial.Count -eq 1) {[string]$initial[0].Available} elseif ($hit.Count -eq 1) {[string]$hit[0].Available} else {''}
            $result.General=if ($hit.Count) {'Detected'} elseif ($listed) {'Missing'} else {'Unknown'}
            if (!$hit.Count) {
                $direct=Get-CCTarget41 $b.Id
                if ($direct -and !$result.WinGetOffer) {$result.WinGetOffer=[string]$direct.Available}
                $result.Targeted=if ($direct -and $direct.Version -eq $b.Version) {'Detected'} else {'Unconfirmed'}
            }
            if ($old.Version -and $b.Version -ne $old.Version) {
                $result.Method=if (@($script:ApplicationResults | Where-Object {$_.Id -eq $b.Id -and $_.ExitCode -eq 0}).Count) {'WinGet'} else {'Version changed'}
            }
            if ($script:TaskDeadline -and (Get-ApplicationRemainingSeconds) -lt 90) {throw 'Insufficient task time'}
            $release=Get-CCRelease41 $b
            $result.Reference=$release.Version
            if ((Get-CCVersion41 $b.Version) -lt (Get-CCVersion41 $release.Version)) {
                if ($BrowserAuditOnly) {throw 'Audit only'}
                if ($script:CCBusy -or $script:CCReboot) {throw 'Earlier installer pending'}
                if (!$old -or @($nowApps | Where-Object Id -eq $b.Id).Count -ne 1) {throw 'Review duplicate or new install'}
                Assert-CCReady41 $b
                if ($null -eq $pins) {$pins=Invoke-Winget -Arguments @('pin','list','--disable-interactivity') -IgnoreExitCode}
                if ($pins.ExitCode -ne 0 -or !($pins.Output -match '^\s*There are no pins configured\.?\s*$')) {throw 'Pins present or unverified'}
                if (@($script:ApplicationResults | Where-Object Id -eq $b.Id).Count) {throw 'WinGet already handled this application'}
                $direct=Get-CCTarget41 $b.Id
                if (!$direct -or $direct.Version -ne $b.Version) {throw 'Exact browser version not confirmed'}
                $result.Targeted='Detected'
                if ($direct.Available -or $result.WinGetOffer) {
                    if (!(Get-CCVersion41 $direct.Available) -or (Get-CCVersion41 $direct.Available) -le (Get-CCVersion41 $b.Version)) {throw 'Unconfirmed WinGet offer'}
                    Assert-CCReady41 $b
                    $result.Attempted=$true
                    $result.Method='Targeted WinGet'
                    $result.WinGetOffer=$direct.Available
                    $null=Invoke-PackageSet -Packages @($direct) -Label 'Targeted browser'
                    $result.Reason='Check installed version after targeted WinGet'
                } else {
                    $result.VendorBefore=$b.Version;$result.Attempted=$true;$result.Method='Vendor fallback'
                    $result.Reason=Install-CCBrowser41 $b $release
                }
            }
        } catch {$result.Reason=$_.Exception.Message}
        $after=Get-CCBrowsers41 | Where-Object Slot -eq $result.Slot | Select-Object -First 1
        $result.After=[string]$after.Version
        $end=Get-CCVersion41 $after.Version;$target=Get-CCVersion41 $result.Reference
        if ($end -and $target -and $after.Browser -eq $result.Browser) {
            $result.Result=if ($end -lt $target) {'Behind'} elseif ($end -gt $target) {'Ahead'} else {'Matches'}
        }
        $result.ObservedUtc=[datetime]::UtcNow.ToString('o')
        $script:CCBrowserResults+=[pscustomobject]$result
        Write-Log ("Browser {0} before={1} after={2} reference={3} result={4} method={5} {6}" -f $result.Browser,$result.Before,$result.After,$target,$result.Result,$result.Method,$result.Reason) $(if ($result.Result -in 'Unknown','Behind') {'WARN'} else {'INFO'})
    }
    $script:CCTargets=@{}
}

function Get-FirefoxPendingUpdateState {
    $markers = @()
    $roots = @(
        (Join-Path $env:ProgramData 'Mozilla-*'),
        (Join-Path $env:ProgramData 'Mozilla'),
        (Join-Path $env:LOCALAPPDATA 'Mozilla')
    )
    foreach ($root in $roots) {
        foreach ($file in @(Get-ChildItem -Path @((Join-Path $root 'updates\*\updates\0\update.status'), (Join-Path $root 'updates\*\0\update.status')) -File -ErrorAction SilentlyContinue)) {
            try {
                $state = (Get-Content -LiteralPath $file.FullName -Raw -ErrorAction Stop).Trim()
                if ($state -match '^(pending|pending-service|applied|applied-service)$') {
                    $markers += [pscustomobject]@{Path=$file.FullName;State=$state;LastWriteTime=$file.LastWriteTime.ToString('o')}
                }
            }
            catch { Write-Log "Could not read Firefox update marker: $($_.Exception.Message)" 'WARN' }
        }
    }
    $markers = @($markers | Sort-Object Path -Unique)
    $running = @(Get-Process -Name firefox -ErrorAction SilentlyContinue).Count -gt 0
    $result = [pscustomobject]@{
        PendingUpdateOrRestartDetected=($markers.Count -gt 0)
        FirefoxRunning=$running
        Status=if ($markers.Count -gt 0) {'PendingUpdateOrRestart'} else {'NoPendingMarkerFound'}
        Markers=$markers
        Scope='Machine update folders and executing user; other user profiles are not scanned'
        BrowserClosedByScript=$false
    }
    if ($markers.Count -gt 0) {
        Write-Log "FIREFOX_PENDING_UPDATE|Markers=$($markers.Count)|FirefoxRunning=$running|Action=RestartFirefoxAndVerify. Markers may be stale; this does not verify the installed version is current." 'WARN'
    }
    else { Write-Log 'Firefox: no pending-update marker found in inspected locations; this is not a latest-version check.' 'INFO' }
    return $result
}

function Invoke-WingetNativeProcess {
    param([string]$Path,[string[]]$Arguments,[int]$TimeoutSeconds,[switch]$Installer)
    $p=New-Object System.Diagnostics.Process
    $p.StartInfo.FileName=$Path
    $p.StartInfo.Arguments=(@($Arguments | ForEach-Object { ConvertTo-WingetNativeArgument $_ }) -join ' ')
    $p.StartInfo.UseShellExecute=$false
    $p.StartInfo.CreateNoWindow=$true
    $p.StartInfo.RedirectStandardOutput=$true
    $p.StartInfo.RedirectStandardError=$true
    $p.StartInfo.StandardOutputEncoding=[Text.Encoding]::UTF8
    $p.StartInfo.StandardErrorEncoding=[Text.Encoding]::UTF8
    $started=$false
    $ended=$false
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $status='DeadlineExpired'
    try {
        $bound=Get-OperationTimeout $TimeoutSeconds
        $status='LaunchFailed'
        if (!$p.Start()) { throw 'Process did not start.' }
        $started=$true
        $status='ExecutionFailed'
        $stdout=$p.StandardOutput.ReadToEndAsync()
        $stderr=$p.StandardError.ReadToEndAsync()
        $status='TimedOut'
        if ($bound -gt 0) {
            $ms=[int][math]::Max(0,([long]$bound*1000-$clock.ElapsedMilliseconds))
            if (!$p.WaitForExit($ms)) { throw 'Process exceeded its allotted time.' }
        } else { $p.WaitForExit() }
        $ended=$true
        $status='OutputTimedOut'
        # A child process can inherit a redirected handle. Use one common
        # deadline for both streams even if the WinGet parent has exited.
        foreach ($reader in @($stdout,$stderr)) {
            $ms=30000
            if ($bound -gt 0) { $ms=[int][math]::Max(0,[math]::Min([long]30000,([long]$bound*1000-$clock.ElapsedMilliseconds))) }
            if (!$reader.Wait($ms)) { throw 'Redirected output remained open. An installer may still be running.' }
        }
        [pscustomobject]@{Status='Completed';ExitCode=$p.ExitCode;RawOutput=@(($stdout.Result+"`n"+$stderr.Result) -split "`r?`n");Error=$null}
    } catch {
        $why=$_.Exception.Message
        if ($started -and !$ended -and !$Installer) {
            try { $p.Kill(); $null=$p.WaitForExit(2000) } catch {}
        }
        if ($started -and $Installer) {
            $script:CCBusy=$true
            $script:BusyReason="Installer state uncertain. $why"
        }
        [pscustomobject]@{Status=$status;ExitCode=$null;RawOutput=@();Error=$why}
    } finally { $clock.Stop(); $p.Dispose() }
}

function Invoke-Winget {
    param([Parameter(Mandatory)][string[]]$Arguments,[switch]$IgnoreExitCode)
    if ($script:WingetExecutionBlocked -or $script:GateBlocked -or $script:CCBusy) {
        throw "WinGet execution blocked. $script:WingetBlockReason $script:BusyReason"
    }
    $path=Get-WingetPath
    if (!$path) { throw 'WinGet executable unavailable.' }
    $isInstaller=$Arguments[0] -eq 'upgrade' -and ('--id' -in $Arguments)
    if ($Arguments[0] -in 'upgrade','source') {
        Assert-ApplicationWrite 'WinGet servicing'
    }
    $limit=if ($isInstaller) { $WingetUpgradeTimeoutMinutes * 60 } else { $WingetQueryTimeoutSeconds }
    $display=$Arguments -join ' '
    Write-Log "Running WinGet $display"
    $timeout=Get-OperationTimeout $limit
    $r=Invoke-WingetNativeProcess -Path $path -Arguments $Arguments -TimeoutSeconds $timeout -Installer:$isInstaller
    $script:WingetInvocations.Add([pscustomobject]@{Path=$path;Arguments=$display;Status=$r.Status;ExitCode=$r.ExitCode;TimeoutSeconds=$timeout;Error=$r.Error})
    # An App Installer replacement can invalidate a working path between calls.
    # Retry only a launch that never started, never a completed or timed-out run.
    if ($r.Status -eq 'LaunchFailed') {
        foreach ($candidate in @(Get-WingetCandidates)) {
            if ($candidate.Path -ieq $path) { continue }
            $probe=Invoke-WingetNativeProcess -Path $candidate.Path -Arguments @('--version') -TimeoutSeconds $WingetPreflightTimeoutSeconds
            $version=($probe.RawOutput -join ' ').Trim()
            if ($probe.Status -ne 'Completed' -or $probe.ExitCode -ne 0 -or $version -notmatch '^v?\d+\.\d+') { continue }
            Assert-ApplicationWrite 'WinGet path refresh'
            $path=$candidate.Path
            $script:WingetSelectedPath=$path
            $script:WingetPreflight.SelectedPath=$path
            $script:WingetPreflight.Version=$version
            Write-Log "WinGet launch failed on the previous path. Retrying once using $path." WARN
            $timeout=Get-OperationTimeout $limit
            $r=Invoke-WingetNativeProcess -Path $path -Arguments $Arguments -TimeoutSeconds $timeout -Installer:$isInstaller
            $script:WingetInvocations.Add([pscustomobject]@{Path=$path;Arguments=$display;Status=$r.Status;ExitCode=$r.ExitCode;TimeoutSeconds=$timeout;Error=$r.Error})
            break
        }
    }
    if ($r.Status -ne 'Completed') {
        $script:WingetExecutionBlocked=$true
        $script:WingetBlockReason="$($r.Status). $($r.Error)"
        throw "WinGet $script:WingetBlockReason"
    }
    $cleanOutput=@(Get-CleanWingetOutput -RawOutput $r.RawOutput)
    foreach ($line in $cleanOutput) { Write-Log $line }
    if (!$IgnoreExitCode -and $r.ExitCode -ne 0) { throw "WinGet exit $($r.ExitCode) for $display" }
    [pscustomobject]@{ExitCode=$r.ExitCode;RawOutput=$r.RawOutput;Output=$cleanOutput}
}

function Get-OfficeClientPath {
    foreach ($base in @($env:ProgramW6432,$env:ProgramFiles,${env:ProgramFiles(x86)}) | Where-Object { $_ } | Select-Object -Unique) {
        $path=Join-Path $base 'Common Files\Microsoft Shared\ClickToRun\OfficeC2RClient.exe'
        if (Test-Path -LiteralPath $path -PathType Leaf) { return $path }
    }
}

function Update-OfficeClickToRun {
    param([int]$WaitMinutes=30)
    $state=[pscustomobject]@{ Installed=$false; Attempted=$false; Status='NotInstalled'; ExitCode=$null; TimedOut=$false; Verification='NotAssessed' }
    $client=Get-OfficeClientPath
    if (!$client) { Write-Log 'Office Click-to-Run client was not found.'; return $state }
    $state.Installed=$true
    if (Get-Process -Name WINWORD,EXCEL,POWERPNT,OUTLOOK,MSACCESS,MSPUB,ONENOTE,VISIO,WINPROJ -ErrorAction SilentlyContinue) {
        $state.Status='DeferredOfficeInUse'
        Write-Log 'Office is open. Update deferred to protect unsaved work.' WARN
        return $state
    }
    Assert-ApplicationWrite 'Office Click-to-Run'
    try {
        $state.Attempted=$true
        $p=Start-Process -FilePath $client -ArgumentList '/update USER displaylevel=False forceappshutdown=False' -PassThru -WindowStyle Hidden -ErrorAction Stop
        $state.ExitCode=Wait-ApplicationInstaller $p ($WaitMinutes * 60) 'Office Click-to-Run'
        if ($state.ExitCode -in 0,3010,1641) {
            $state.Status='RequestAccepted'
            $state.Verification='RequiresVersionReadback'
            if ($state.ExitCode -in 3010,1641) { $script:InstallerRebootRequired=$true }
            Write-Log "Office update client exit $($state.ExitCode). Installed build still requires verification."
        } else {
            $state.Status='Failed'
            Write-Log "Office update client exit $($state.ExitCode)." WARN
        }
    } catch {
        $state.TimedOut=$script:CCBusy
        $state.Status=if ($script:CCBusy) { 'TimedOut' } else { 'Failed' }
        Write-Log "Office update incomplete. $($_.Exception.Message)" WARN
    }
    return $state
}

function Test-AdobePublisher {
    param([string]$Path)
    $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
    if ($sig.Status -ne 'Valid' -or !$sig.SignerCertificate) { return $false }
    $publisher = $sig.SignerCertificate.GetNameInfo(
        [System.Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
    return $publisher -match '^Adobe (Inc\.?|Systems Incorporated)$'
}

# The x64 Reader MSI can use the same display name as Acrobat.
function Get-AdobePatchFamily {
    param([string]$ProductCode)
    if ($ProductCode -match '^\{AC76BA86-[0-9A-F]{4}-(FFFF|FF00)-7760-BC15014EA700\}$') {
        if ($Matches[1] -eq 'FFFF') { return 'Acrobat' }
        return 'ReaderMUI'
    }
    return 'Unsupported'
}

# Positive list only. Never pass raw registry/manifest text to RUM.
function Get-AdobeAppCode {
    param([string]$Name)
    $normalized=($Name -replace '^Adobe[\s.]+','') -replace '\.',' '
    switch -Regex ($normalized) {
        '^After Effects\b' {'AEFT';break}
        '^Animate\b' {'FLPR';break}
        '^Audition\b' {'AUDT';break}
        '^Bridge\b' {'KBRG';break}
        '^Camera Raw\b' {'ACR';break}
        '^Character Animator\b' {'CHAR';break}
        '^Dimension\b' {'ESHR';break}
        '^Dreamweaver\b' {'DRWV';break}
        '^Fresco\b' {'FRSC';break}
        '^Illustrator\b' {'ILST';break}
        '^InCopy\b' {'AICY';break}
        '^InDesign\b' {'IDSN';break}
        '^(Photoshop )?Lightroom Classic\b' {'LTRM';break}
        '^(Photoshop )?Lightroom\b' {'LRCC';break}
        '^Media Encoder\b' {'AME';break}
        '^Photoshop(?! Elements| Express)\b' {'PHSP';break}
        '^Prelude\b' {'PRLD';break}
        '^Premiere Rush\b' {'RUSH';break}
        '^Premiere(?! Elements)\b' {'PPRO';break}
        '^Substance (3D )?Designer\b' {'SBSTD';break}
        '^Substance (3D )?Modeler\b' {'SHPR';break}
        '^Substance (3D )?Painter\b' {'SBSTP';break}
        '^Substance (3D )?Sampler\b' {'SBSTA';break}
        '^Substance (3D )?Stager\b' {'STGR';break}
        '^XD\b' {'SPRK';break}
    }
}

function Get-AdobeMaintenanceTargets {
    $codes=@{}
    $products=@()
    $issues=@()
    foreach ($root in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
                        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')) {
        $native=$root -notmatch 'WOW6432Node'
        if (!(Test-Path -LiteralPath $root -ErrorAction Stop)) {
            if ($native) { throw 'Native uninstall inventory is unavailable.' }
            continue
        }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction Stop)) {
            try {
                $id=$key.PSChildName
                $name=([string]$key.GetValue('DisplayName','')).Trim()
                $family=Get-AdobePatchFamily $id
                if (($family -ne 'Unsupported') -or
                      ($id -match '^\{AC76BA86-' -and $name -match '^Adobe (Acrobat|Reader)\b') -or
                      ($name -match '^Adobe (Acrobat( Reader)?|Reader)(?: (?:Pro|Standard|DC|XI|[0-9]{4}))*?(?: \((?:32|64)-bit\))?$')) {
                    if (!$native) { $family='Unsupported' }
                    $products += [pscustomobject]@{ ProductCode=$id; Path=$key.PSPath; Family=$family
                        Name=$name; Installed=[string]$key.GetValue('DisplayVersion','') }
                } elseif ($name -match '^Adobe ') {
                    foreach ($sap in @(Get-AdobeAppCode $name)) { $codes[$sap]=$true }
                }
            } catch {
                if ($key.PSChildName -match '^\{AC76BA86-') { $issues += "Cannot inspect $($key.PSChildName)" }
            } finally { $key.Dispose() }
        }
    }
    foreach ($base in @($env:ProgramFiles,${env:ProgramFiles(x86)}) | Where-Object { $_ } | Select-Object -Unique) {
        $dir=Join-Path $base 'Adobe'
        if (Test-Path -LiteralPath $dir) {
            foreach ($folder in @(Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue)) {
                foreach ($sap in @(Get-AdobeAppCode $folder.Name)) { $codes[$sap]=$true }
            }
        }
    }
    if ($codes['PHSP'] -or $codes['KBRG'] -or $codes['LTRM']) { $codes['ACR']=$true }
    [pscustomobject]@{ Products=$products; RumCodes=@($codes.Keys | Sort-Object); Errors=$issues }
}

function Get-AdobePatchManifest {
    param([ValidateSet('Acrobat','ReaderMUI')][string]$Family)
    $leaf=if ($Family -eq 'Acrobat') { 'latest.json' } else { 'reader-mui-latest.json' }
    $path=Join-Path $script:AdobeCacheRoot $leaf
    $info=Get-Item -LiteralPath $path -ErrorAction Stop
    if ($info.Length -lt 20 -or $info.Length -gt 65536) { throw "Invalid $leaf length." }
    $m=Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    if ($m -isnot [pscustomobject] -or $m.version -isnot [string] -or $m.version -cnotmatch '\A[0-9]{2}\.[0-9]{3}\.[0-9]{5}\z') {
        throw "Unexpected $leaf version."
    }
    $n=$m.version.Replace('.','')
    $file=if ($Family -eq 'Acrobat') { "AcrobatDCx64Upd$n.msp" } else { "AcroRdrDCx64Upd$($n)_MUI.msp" }
    if ($m.file -isnot [string] -or $m.file -cne $file -or $m.sha256 -isnot [string] -or
        $m.sha256 -notmatch '\A[0-9a-f]{64}\z' -or [string]$m.bytes -notmatch '\A[1-9][0-9]{0,9}\z') {
        throw "Rejected filename, size or SHA-256 in $leaf."
    }
    [pscustomobject]@{ Manifest=$leaf; Version=$m.version; File=$file; Bytes=[long]$m.bytes; Sha256=$m.sha256 }
}

function Get-MspMetadata {
    param([string]$Path)
    if (!('Compton.Apps03.Msi' -as [type])) {
        Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
using System.Text;
namespace Compton.Apps03 {
    public static class Msi {
        [DllImport("msi.dll", CharSet=CharSet.Unicode, ExactSpelling=true)]
        public static extern uint MsiExtractPatchXMLDataW(string path, uint reserved, StringBuilder data, ref uint length);
    }
}
'@ -ErrorAction Stop
    }
    [uint32]$size=0
    $rc=[Compton.Apps03.Msi]::MsiExtractPatchXMLDataW($Path,0,$null,[ref]$size)
    if ($rc -notin 0,234 -or $size -lt 1 -or $size -gt 8388608) { throw "Cannot read MSP applicability information (MSI $rc)." }
    $size++
    $data=New-Object Text.StringBuilder ([int]$size)
    $rc=[Compton.Apps03.Msi]::MsiExtractPatchXMLDataW($Path,0,$data,[ref]$size)
    if ($rc -ne 0) { throw "MSP metadata extraction failed (MSI $rc)." }
    return $data.ToString()
}

function Test-MspTarget {
    param([string]$Metadata,[string]$ProductCode,[version]$Target)
    $doc=New-Object Xml.XmlDocument
    $doc.XmlResolver=$null
    if ($Metadata -match '<!DOCTYPE') { throw 'Unexpected DTD in MSP metadata.' }
    $doc.LoadXml($Metadata)
    foreach ($item in $doc.SelectNodes("//*[local-name()='TargetProduct']")) {
        $code=$item.SelectSingleNode("./*[local-name()='TargetProductCode']")
        $updated=$item.SelectSingleNode("./*[local-name()='UpdatedVersion']")
        if ($code -and $updated -and $code.InnerText.Trim() -ieq $ProductCode -and
            [version]$updated.InnerText.Trim() -eq $Target) { return $true }
    }
    return $false
}

function Get-AdobeRegisteredVersion {
    param($Product)
    $current=Get-UninstallRecord -Path $Product.Path
    if ($current.PSChildName -ine $Product.ProductCode -or !$current.DisplayVersion) { throw 'Product registration changed or is unavailable.' }
    return [version]$current.DisplayVersion
}

function Invoke-SharedAdobePatch {
    param($Product,[switch]$InspectOnly)
    $r=[ordered]@{ Family=$Product.Family; ProductCode=$Product.ProductCode; InstalledVersion=$Product.Installed
        Status='NotRun'; Manifest=$null; File=$null; TargetVersion=$null; VerifiedVersion=$null; ExitCode=$null
        Attempted=$false; HashVerified=$false; SignatureVerified=$false; TargetVerified=$false
        Diagnostic=$null; MsiLog=$null; LogPresent=$false; Error=$null }
    $stage=$null
    try {
        if ($Product.Family -notin 'Acrobat','ReaderMUI') {
            $r.Status='UnsupportedProduct'
            Write-Log "Adobe registration $($Product.ProductCode) has no approved x64 patch mapping." WARN
            return [pscustomobject]$r
        }
        if (!$Product.Installed -or $Product.Installed -notmatch '^\d+\.\d+\.\d+(?:\.\d+)?$') {
            throw 'Cannot verify the installed Adobe version. Skipping this product.'
        }
        $m=Get-AdobePatchManifest $Product.Family
        $r.Manifest=$m.Manifest
        $r.File=$m.File
        $r.TargetVersion=$m.Version
        $target=[version]$m.Version
        if ([version]$Product.Installed -ge $target) {
            $r.Status='AlreadyCurrentOrNewer'
            $r.VerifiedVersion=$Product.Installed
        } elseif ($InspectOnly) {
            if ((Get-Item -LiteralPath (Join-Path $script:AdobeCacheRoot $m.File) -ErrorAction Stop).Length -ne $m.Bytes) { throw 'Published MSP size mismatch.' }
            $r.Status='UpdateOffered'
        } elseif (Get-Process -Name Acrobat,AcroRd32 -ErrorAction SilentlyContinue) {
            $r.Status='DeferredApplicationOpen'
        } else {
            Assert-ApplicationWrite 'Adobe patch staging'
            $source=Join-Path $script:AdobeCacheRoot $m.File
            if ((Get-Item -LiteralPath $source -ErrorAction Stop).Length -ne $m.Bytes) { throw 'Published MSP size mismatch.' }
            $new=Join-Path $env:ProgramFiles ('Compton-AcrobatPatch-'+[guid]::NewGuid().ToString('N'))
            $null=New-Item -ItemType Directory -Path $new -ErrorAction Stop
            $stage=$new
            $local=Join-Path $stage $m.File
            Copy-Item -LiteralPath $source -Destination $local -ErrorAction Stop
            if ((Get-Item -LiteralPath $local).Length -ne $m.Bytes -or (Get-FileHash -LiteralPath $local -Algorithm SHA256).Hash -ine $m.Sha256) {
                throw 'MSP size or SHA-256 mismatch.'
            }
            $r.HashVerified=$true
            $r['VerifiedSHA256']=$m.Sha256
            if (!(Test-AdobePublisher $local)) { throw 'MSP does not have a valid Adobe signature.' }
            $r.SignatureVerified=$true
            if (!(Test-MspTarget (Get-MspMetadata $local) $Product.ProductCode $target)) {
                throw 'MSP product or signed update version does not match this installation.'
            }
            $r.TargetVerified=$true
            $current=Get-AdobeRegisteredVersion $Product
            if ($current -ge $target) {
                $r.Status='AlreadyCurrentOrNewer'
                $r.VerifiedVersion=$current.ToString()
            } elseif (Get-Process -Name Acrobat,AcroRd32 -ErrorAction SilentlyContinue) {
                $r.Status='DeferredApplicationOpen'
            } else {
                $prefix=Join-Path $TelemetryDirectory "AcrobatPatch-$($m.Version)-$($Product.Family)-$([guid]::NewGuid())"
                $r.Diagnostic="$prefix.diagnostic.txt"
                $r.MsiLog="$prefix.log"
                @("Computer $ComputerName", "Run ID $RunId", "Product $($r.ProductCode)", "Installed $current",
                  "Patch $($m.File)", "Target $target", "Verified SHA256 $($m.Sha256)", "Requested MSI log $($r.MsiLog)") |
                    Set-Content -LiteralPath $r.Diagnostic -Encoding UTF8 -ErrorAction Stop
                Assert-ApplicationWrite 'Adobe patch installation'
                $arguments='/p "{0}" /qn /norestart REBOOT=ReallySuppress /L*v "{1}"' -f $local,$r.MsiLog
                $r.Attempted=$true
                $proc=Start-Process -FilePath "$env:SystemRoot\System32\msiexec.exe" -ArgumentList $arguments -PassThru -WindowStyle Hidden -ErrorAction Stop
                $r.ExitCode=Wait-ApplicationInstaller $proc 2700 'Adobe MSP'
                $r.LogPresent=Test-Path -LiteralPath $r.MsiLog -PathType Leaf
                if ($r.ExitCode -in 3010,1641) { $script:InstallerRebootRequired=$true }
                if ($r.ExitCode -eq 1642) { throw 'MSI 1642. Windows Installer found no applicable target.' }
                if ($r.ExitCode -notin 0,3010,1641) { throw "MSI exit $($r.ExitCode)." }
                $r.Status='PendingReboot'
                try { $after=Get-AdobeRegisteredVersion $Product; $r.VerifiedVersion=$after.ToString() }
                catch { if ($r.ExitCode -eq 0) { throw } }
                if ($r.ExitCode -eq 0) {
                    if (!$after -or $after -lt $target) { throw 'Installer exited successfully but the registered version did not reach the target.' }
                    $r.Status='UpdatedVerified'
                }
            }
        }
    } catch {
        $r.Status=if ($script:CCBusy) { 'InstallerStateUnknown' } else { 'Failed' }
        $r.Error=$_.Exception.Message
    } finally {
        if ($r.Diagnostic) {
            try { Add-Content -LiteralPath $r.Diagnostic -Encoding UTF8 -Value @("MSI exit $($r.ExitCode)", "Verbose log present $($r.LogPresent)", "Status $($r.Status)", "Read-back $($r.VerifiedVersion)", "Error $($r.Error)") -ErrorAction Stop }
            catch { Write-Log "Cannot complete patch diagnostic. $($_.Exception.Message)" WARN }
        }
        if ($stage -and !$script:CCBusy) {
            try { Remove-Item -LiteralPath $stage -Force -Recurse -ErrorAction Stop }
            catch { Write-Log "Check local patch staging directory $stage." WARN }
        } elseif ($stage) { Write-Log "Retaining staging directory $stage while installer state is uncertain." WARN }
    }
    $level=if ($r.Status -in 'UpdatedVerified','AlreadyCurrentOrNewer','UpdateOffered','PendingReboot') { 'INFO' } else { 'WARN' }
    Write-Log "Shared $($r.Family) patch $($r.Status) $($r.File) $($r.Error) $($r.Diagnostic)" $level
    [pscustomobject]$r
}

function Invoke-OtherAdobeUpdates {
    param([string[]]$Codes,[switch]$InspectOnly)
    $result=[ordered]@{ Status='NoOtherSupportedProducts'; ProductCodes=@($Codes); ExitCode=$null; Error=$null; Verification='NotAssessed' }
    if (!$Codes.Count) { return [pscustomobject]$result }
    $stage=$null
    try {
        $approved='AEFT,FLPR,AUDT,KBRG,ACR,CHAR,ESHR,DRWV,FRSC,ILST,AICY,IDSN,LRCC,LTRM,AME,PHSP,PRLD,PPRO,RUSH,SBSTD,SHPR,SBSTP,SBSTA,STGR,SPRK'.Split(',')
        foreach ($code in $Codes) { if ($code -cnotin $approved) { throw 'Unexpected Adobe product code.' } }
        $filter='--productVersions='+($Codes -join ',')
        if ($InspectOnly) { $result.Status='Planned'; return [pscustomobject]$result }
        if (Get-Process -Name 'Photoshop','Illustrator','AfterFX','InDesign','InCopy','Adobe Premiere Pro','Lightroom','Bridge','Dreamweaver','Adobe Media Encoder','Animate','Adobe Audition','Character Animator','Adobe XD' -ErrorAction SilentlyContinue) {
            $result.Status='DeferredApplicationOpen'
            Write-Log 'An Adobe desktop application is open. RUM deferred.' WARN
            return [pscustomobject]$result
        }
        Assert-ApplicationWrite 'RUM deployment'
        $source = '\\SERVER\DeploymentShare\Installers\RemoteUpdateManager.exe'
        $relative = 'Common Files\Adobe\OOBE_Enterprise\RemoteUpdateManager\RemoteUpdateManager.exe'
        $paths = @(foreach ($root in @(${env:ProgramFiles(x86)}, $env:ProgramFiles)) {
            if ($root) { Join-Path $root $relative }
        })
        $path = $paths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
        if (!$path) {
            $path = $paths[0]
            $dir = Split-Path -Parent $path
            [void][IO.Directory]::CreateDirectory($dir)
            $stage = Join-Path $dir ("RUM-{0}.exe" -f [guid]::NewGuid())
            Copy-Item -LiteralPath $source -Destination $stage -ErrorAction Stop
            if (!(Test-AdobePublisher $stage)) { throw 'Staged RUM signature is invalid or publisher is not Adobe.' }
            try { [IO.File]::Move($stage,$path) }
            catch [IO.IOException] {
                if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw }
                # Another maintenance run may have published the file first.
            }
            Write-Log "Adobe RUM deployment: verifying $path" 'INFO'
        }
        if (!(Test-AdobePublisher $path)) { throw 'RUM Adobe signature check failed.' }
        Assert-ApplicationWrite 'Targeted RUM installation'
        Write-Log "Running Adobe RUM $filter"
        $out=Invoke-WingetNativeProcess -Path $path -Arguments @($filter) -TimeoutSeconds 3600 -Installer
        foreach ($line in $out.RawOutput) { if ($line) { Write-Log "Adobe RUM $line" } }
        if ($out.Status -ne 'Completed') { throw "RUM $($out.Status). $($out.Error)" }
        $result.ExitCode=$out.ExitCode
        if ($out.ExitCode -eq 0) { $result.Status='Completed'; $result.Verification='RequiresPostRebootInventory' }
        elseif ($out.ExitCode -eq 2) { $result.Status='PartialFailure'; Write-Log 'Adobe RUM returned 2. Check RUM logs for the affected products.' WARN }
        else { throw "RUM exit $($out.ExitCode)." }
    } catch {
        $result.Status='Failed'
        $result.Error=$_.Exception.Message
        Write-Log "Other Adobe updates failed. $($result.Error)" WARN
    } finally {
        if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Force -ErrorAction SilentlyContinue }
    }
    [pscustomobject]$result
}

function Invoke-AdobeEnterpriseUpdates {
    param([switch]$InspectOnly)
    $state=[ordered]@{ Status='Disabled'; SharedPatches=@(); RUM=$null; Errors=@(); Verification='PerProduct'; CacheRoot=$script:AdobeCacheRoot }
    if (!$UpdateAdobe -and !$InspectOnly) { return [pscustomobject]$state }
    try {
        $targets=Get-AdobeMaintenanceTargets
        $state.Errors=$targets.Errors
        foreach ($product in $targets.Products) {
            if ($script:CCBusy -or $script:GateBlocked) { throw 'Further Adobe work blocked.' }
            $state.SharedPatches+=Invoke-SharedAdobePatch $product -InspectOnly:$InspectOnly
        }
        if ($script:CCBusy -or $script:GateBlocked) { throw 'Further Adobe work blocked.' }
        $state.RUM=Invoke-OtherAdobeUpdates -Codes $targets.RumCodes -InspectOnly:$InspectOnly
        $state.Status=if ($state.Errors.Count -or $state.RUM.Status -in 'Failed','PartialFailure' -or
            @($state.SharedPatches | Where-Object { $_.Status -in 'InstallerStateUnknown','Failed','UnsupportedProduct' }).Count) { 'NeedsAttention' }
            elseif ($InspectOnly) { 'Preview' }
            elseif ($state.RUM.Status -eq 'DeferredApplicationOpen' -or @($state.SharedPatches | Where-Object Status -eq 'DeferredApplicationOpen').Count) { 'DeferredApplicationOpen' }
            elseif (!$state.SharedPatches.Count -and !$targets.RumCodes.Count) { 'NoSupportedProducts' }
            else { 'Completed' }
    } catch {
        $state.Status='NeedsAttention'
        $state.Errors+=$_.Exception.Message
        Write-Log "Adobe inventory or servicing incomplete. $($_.Exception.Message)" WARN
    }
    return [pscustomobject]$state
}

function Initialize-WingetPreflight {
    $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
    $candidates=@(Get-WingetCandidates); $attempts=@()
    $script:WingetPreflight=[ordered]@{ Status='ExecutableNotFound'; Identity=$identity.Name; IsSystem=$identity.IsSystem; Is64BitProcess=[Environment]::Is64BitProcess
        SelectedPath=$null; Version=$null; Candidates=$candidates; LaunchAttempts=@(); AppInstallerStatus='NotChecked'; Packages=@(); DeclaredDependencies=@(); SourceRefreshStatus='NotRun' }
    foreach ($candidate in $candidates) {
        $result=Invoke-WingetNativeProcess -Path $candidate.Path -Arguments @('--version') -TimeoutSeconds $WingetPreflightTimeoutSeconds
        $version=($result.RawOutput -join ' ').Trim()
        $attempts += [pscustomobject]@{ Path=$candidate.Path; Status=$result.Status; ExitCode=$result.ExitCode; Output=$version; Error=$result.Error }
        if ($result.Status -eq 'Completed' -and $result.ExitCode -eq 0 -and $version -match '^v?\d+\.\d+') {
            $script:WingetSelectedPath=$candidate.Path; $script:WingetPreflight.SelectedPath=$candidate.Path; $script:WingetPreflight.Version=$version; $script:WingetPreflight.Status='Ready'; break
        }
        $script:WingetPreflight.Status=if ($result.Status -eq 'Completed') { 'VersionCheckFailed' } else { $result.Status }
    }
    $script:WingetPreflight.LaunchAttempts=$attempts
    $script:WingetPreflightComplete=$true
    try {
        $packages=@(Get-AppxPackage -AllUsers -Name Microsoft.DesktopAppInstaller -ErrorAction Stop)
        $script:WingetPreflight.Packages=@($packages | Select-Object Name,Version,Architecture,Status,InstallLocation)
        $script:WingetPreflight.AppInstallerStatus=if ($packages.Count) { 'Collected' } else { 'NotFound' }
        $dependencies=@()
        foreach ($package in $packages) {
            $manifest=Join-Path $package.InstallLocation 'AppxManifest.xml'
            try {
                $xml=[xml](Get-Content -LiteralPath $manifest -Raw -ErrorAction Stop)
                foreach ($dep in @($xml.Package.Dependencies.PackageDependency)) {
                    if ($dep.Name) {
                        $installed=@(Get-AppxPackage -AllUsers -Name ([string]$dep.Name) -ErrorAction Stop)
                        $dependencies += [pscustomobject]@{ AppInstallerVersion=[string]$package.Version; Name=[string]$dep.Name; RequiredMinimumVersion=[string]$dep.MinVersion
                            InstalledVersions=@($installed | ForEach-Object { [string]$_.Version }); Status=if ($installed.Count) { 'PresentForOneOrMoreUsers_VerifyContextAndVersion' } else { 'NotFound' } }
                    }
                }
            } catch { $dependencies += [pscustomobject]@{ AppInstallerVersion=[string]$package.Version; Name='ManifestQuery'; Status='Unavailable'; Error=$_.Exception.Message } }
        }
        $script:WingetPreflight.DeclaredDependencies=$dependencies
    } catch { $script:WingetPreflight.AppInstallerStatus='Unavailable'; $script:WingetPreflight['AppInstallerError']=$_.Exception.Message }
    Write-Log "WinGet preflight: $($script:WingetPreflight.Status); SYSTEM=$($identity.IsSystem); selected=$($script:WingetPreflight.SelectedPath)" 'INFO'
    if ($script:WingetPreflight.Status -ne 'Ready') { throw "WinGet preflight failed: $($script:WingetPreflight.Status). See launch attempts in telemetry." }
}

# Converts JSON-with-comments/trailing-commas without treating URLs/string contents as comments.
function ConvertFrom-WingetJsonC {
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Text)
    $buffer=New-Object Text.StringBuilder
    $quoted=$false;$escaped=$false;$lineComment=$false;$blockComment=$false
    for($i=0;$i -lt $Text.Length;$i++) {
        $c=$Text[$i];$next=if($i+1 -lt $Text.Length){$Text[$i+1]}else{[char]0}
        if($lineComment){if($c -eq "`n" -or $c -eq "`r"){$lineComment=$false;[void]$buffer.Append($c)};continue}
        if($blockComment){if($c -eq '*' -and $next -eq '/'){$blockComment=$false;$i++;[void]$buffer.Append(' ')};continue}
        if($quoted){
            [void]$buffer.Append($c)
            if($escaped){$escaped=$false}elseif($c -eq '\'){$escaped=$true}elseif($c -eq '"'){$quoted=$false}
            continue
        }
        if($c -eq '"'){$quoted=$true;[void]$buffer.Append($c);continue}
        if($c -eq '/' -and $next -eq '/'){$lineComment=$true;$i++;[void]$buffer.Append(' ');continue}
        if($c -eq '/' -and $next -eq '*'){$blockComment=$true;$i++;[void]$buffer.Append(' ');continue}
        [void]$buffer.Append($c)
    }
    if($quoted -or $blockComment){throw 'Unterminated JSON string or comment in SYSTEM WinGet settings; original settings left untouched.'}
    $clean=$buffer.ToString();$buffer=New-Object Text.StringBuilder;$quoted=$false;$escaped=$false
    for($i=0;$i -lt $clean.Length;$i++) {
        $c=$clean[$i]
        if($quoted){[void]$buffer.Append($c);if($escaped){$escaped=$false}elseif($c -eq '\'){$escaped=$true}elseif($c -eq '"'){$quoted=$false};continue}
        if($c -eq '"'){$quoted=$true}
        if($c -eq ','){
            $j=$i+1;while($j -lt $clean.Length -and [char]::IsWhiteSpace($clean[$j])){$j++}
            if($j -lt $clean.Length -and $clean[$j] -in @('}',']')){continue}
        }
        [void]$buffer.Append($c)
    }
    $json=$buffer.ToString().Trim()
    if(-not $json.StartsWith('{') -or -not $json.EndsWith('}')){throw 'SYSTEM WinGet settings must be a JSON object; original settings left untouched.'}
    try{return ($json | ConvertFrom-Json -ErrorAction Stop)}catch{throw 'Could not parse existing SYSTEM WinGet settings; original settings left untouched.'}
}

function Merge-WingetTarSettings {
    param([Parameter(Mandatory)][string]$Text)
    $settings=ConvertFrom-WingetJsonC -Text $Text
    $property=$settings.PSObject.Properties['installBehavior']
    if($property -and $property.Name -cne 'installBehavior'){throw 'Unexpected installBehavior capitalization; original settings left untouched.'}
    if($property -and $null -ne $property.Value -and $property.Value -isnot [pscustomobject]){throw 'Existing installBehavior is not an object; original settings left untouched.'}
    if(-not $property){$settings | Add-Member NoteProperty installBehavior ([pscustomobject]@{})}
    elseif($null -eq $property.Value){$settings.installBehavior=[pscustomobject]@{}}
    $method=$settings.installBehavior.PSObject.Properties['archiveExtractionMethod']
    if($method -and $method.Name -cne 'archiveExtractionMethod'){throw 'Unexpected archiveExtractionMethod capitalization; original settings left untouched.'}
    if($method -and [string]$method.Value -ceq 'tar'){return [pscustomobject]@{Changed=$false;Text=$Text}}
    $settings.installBehavior | Add-Member NoteProperty archiveExtractionMethod 'tar' -Force
    return [pscustomobject]@{Changed=$true;Text=($settings | ConvertTo-Json -Depth 64)}
}

function Resolve-WingetSettingsPath {
    param([Parameter(Mandatory)][AllowEmptyString()][AllowEmptyCollection()][string[]]$InfoLines)
    $candidates=@(foreach($line in $InfoLines){
        if([string]::IsNullOrWhiteSpace($line)){continue}
        $plain=[regex]::Replace($line,([char]27+'\[[0-?]*[ -/]*[@-~]'),'')
        foreach($match in [regex]::Matches($plain,'(?i)(?<![A-Z0-9])(?:[A-Z]:[\\/]|%[A-Z_][A-Z0-9_]*%[\\/]).*?[\\/]settings\.json')){
            $candidate=[Environment]::ExpandEnvironmentVariables($match.Value)
            if($candidate -match '%[^%]+%'){throw 'WinGet settings path contains an unresolved environment variable.'}
            [IO.Path]::GetFullPath($candidate)
        }
    })
    $paths=@($candidates | Select-Object -Unique)
    if($paths.Count -ne 1){throw 'Could not resolve exactly one settings.json path from SYSTEM winget --info; no settings file changed.'}
    return $paths[0]
}

function Set-WingetTarSettingsFile {
    param([Parameter(Mandatory)][string]$Path)
    $encoding=New-Object Text.UTF8Encoding($false,$true)
    $existed=Test-Path -LiteralPath $Path -PathType Leaf
    $before=if($existed){[IO.File]::ReadAllBytes($Path)}else{$null}
    $text=if($existed){[IO.File]::ReadAllText($Path,$encoding)}else{'{}'}
    $merged=Merge-WingetTarSettings -Text $text
    if(-not $merged.Changed){return [pscustomobject]@{Status='AlreadyTar';SettingsPath=$Path;BackupPath=$null;Method='tar'}}
    $parent=Split-Path -Parent $Path
    if(-not(Test-Path -LiteralPath $parent)){New-Item -ItemType Directory -Path $parent -Force | Out-Null}
    $backup=$null
    if($existed){
        $backup=$Path+'.before-compton-tar-'+[datetime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ')+'.bak'
        [IO.File]::WriteAllBytes($backup,$before)
    }
    $temporary=Join-Path $parent ('.compton-tar-'+[guid]::NewGuid().ToString('N')+'.tmp')
    try{
        [IO.File]::WriteAllText($temporary,$merged.Text,$encoding)
        # Recheck concurrent changes before atomically replacing settings.
        if($existed){
            if(-not(Test-Path -LiteralPath $Path -PathType Leaf) -or [Convert]::ToBase64String([IO.File]::ReadAllBytes($Path)) -cne [Convert]::ToBase64String($before)){throw 'SYSTEM WinGet settings changed during preparation; no replacement made.'}
            [IO.File]::Replace($temporary,$Path,[System.Management.Automation.Language.NullString]::Value)
        }else{[IO.File]::Move($temporary,$Path)}
    }finally{if(Test-Path -LiteralPath $temporary){Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue}}
    return [pscustomobject]@{Status='ConfiguredTar';SettingsPath=$Path;BackupPath=$backup;Method='tar'}
}

function Test-WingetSystemIdentity {
    return [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
}

function Get-SystemWingetTarPath {
    if($env:PROCESSOR_ARCHITEW6432){return (Join-Path $env:WINDIR 'Sysnative\tar.exe')}
    return (Join-Path $env:WINDIR 'System32\tar.exe')
}

function Initialize-SystemWingetArchiveExtractor {
    $script:WingetArchiveSettings=[ordered]@{Status='NotRun';Method=$null;SettingsPath=$null;BackupPath=$null;TarPath=$null}
    if(-not(Test-WingetSystemIdentity)){
        $script:WingetArchiveSettings.Status='SkippedNonSystem'
        Write-Log 'WinGet archive settings: non-SYSTEM execution; user settings unchanged.' 'INFO'
        return
    }
    try{
        $tar=Get-SystemWingetTarPath
        $script:WingetArchiveSettings.TarPath=$tar
        if(-not(Test-Path -LiteralPath $tar -PathType Leaf)){throw 'Native Windows tar.exe is missing; SYSTEM WinGet settings unchanged.'}
        $winget=Get-WingetPath
        if(-not $winget){throw 'WinGet executable not found; settings unchanged.'}
        $info=Invoke-WingetNativeProcess -Path $winget -Arguments @('--info','--disable-interactivity') -TimeoutSeconds $WingetPreflightTimeoutSeconds
        if($info.Status -ne 'Completed' -or $info.ExitCode -ne 0){throw 'SYSTEM winget --info failed; settings unchanged.'}
        $path=Resolve-WingetSettingsPath -InfoLines @($info.RawOutput)
        $allowed=@(
            (Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json')
            (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Settings\settings.json')
        )
        if ($path -notin $allowed) {throw 'WinGet settings file is outside the expected SYSTEM profile locations.'}
        Assert-ApplicationWrite 'SYSTEM WinGet settings'
        $result=Set-WingetTarSettingsFile -Path $path
        foreach($key in @('Status','Method','SettingsPath','BackupPath')){$script:WingetArchiveSettings[$key]=$result.$key}
        Write-Log ('SYSTEM WinGet archive extractor: '+$result.Method+'; '+$result.Status+'; settings='+$path) 'INFO'
        if($result.BackupPath){Write-Log ('Previous WinGet settings backed up to: '+$result.BackupPath) 'INFO'}
    }catch{
        $script:WingetArchiveSettings.Status='Failed'
        $script:WingetArchiveSettings['Error']=$_.Exception.Message
        throw
    }
}

# Filters out progress bars, separators, and other noisy winget output that does not help with logging or parsing.
function Test-IsNoiseLine {
    param([string]$Line)

    if ([string]::IsNullOrWhiteSpace($Line)) { return $true }

    $trimmed = $Line.Trim()

    if ($trimmed -match '^[\-/\\|]+$') { return $true }
    if ($trimmed -match 'Γû') { return $true }
    if ($trimmed -match '^\d+%$') { return $true }
    if ($trimmed -match '^\d+(\.\d+)?\s*(KB|MB|GB)\s*/\s*\d+(\.\d+)?\s*(KB|MB|GB)$') { return $true }

    return $false
}

# Normalizes raw winget output into cleaner line-based text so it can be logged and parsed consistently.
function Get-CleanWingetOutput {
    param([object[]]$RawOutput)

    $clean = @()

    foreach ($line in $RawOutput) {
        if ($null -eq $line) { continue }

        $text = [string]$line
        $text = $text -replace '\x1b\[[0-?]*[ -/]*[@-~]', ''
        $text = ($text -split "`r")[-1]
        $text = $text -replace '^\s*[-\\|/]\s+(?=Name\s+Id\s+Version)', ''
        $text = $text.TrimEnd()

        if (Test-IsNoiseLine -Line $text) { continue }

        $clean += $text
    }

    return @($clean)
}

function Initialize-NetworkDefaults {
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
    }
    catch {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        }
        catch {}
    }

    try {
        [Net.ServicePointManager]::DefaultConnectionLimit = 64
    }
    catch {}
}

# Collects all upgradeable packages including pinned packages. Comparing this
# inventory to the normal inventory lets us identify upgrades that WinGet hides
# because they are pinned when -IncludePinned is not enabled.
function Get-UpgradeInventoryIncludingPinned {
    param([string]$Source = 'winget')

    $args = @('upgrade', '--source', $Source, '--disable-interactivity', '--accept-source-agreements', '--include-pinned')
    if ($IncludeUnknown) { $args += '--include-unknown' }

    return (Invoke-Winget -Arguments $args -IgnoreExitCode)
}
# Retrieves the current list of upgradeable packages from a specific winget source.
function Get-UpgradeInventory {
    param([string]$Source = 'winget')

    $args = @('upgrade', '--source', $Source, '--disable-interactivity', '--accept-source-agreements')
    if ($IncludeUnknown) { $args += '--include-unknown' }
    if ($IncludePinned)  { $args += '--include-pinned' }

    return (Invoke-Winget -Arguments $args -IgnoreExitCode)
}

function Invoke-TargetedUpgrade {
    param(
        [Parameter(Mandatory)]$Package
    )

    if ((Get-PackageDisposition $Package) -ne 'Actionable' -or $Package.Id -notmatch '^[A-Za-z0-9][A-Za-z0-9+_.-]+$' -or
        $Package.Source -notin 'winget','msstore') { throw 'WinGet target is outside the approved scope.' }
    $args = @(
        'upgrade',
        '--id', $Package.Id,
        '--exact',
        '--silent',
        '--accept-source-agreements',
        '--accept-package-agreements',
        '--disable-interactivity'
    )

    if ($Package.Version -eq 'Unknown' -or $IncludeUnknown) {
        $args += '--include-unknown'
    }

    $targetSource = if (-not [string]::IsNullOrWhiteSpace($Package.Source)) {
        $Package.Source
    }
    else {
        'winget'
    }
    $args += @('--source', $targetSource)

    if ($IncludePinned) { $args += '--include-pinned' }
    $result = Invoke-Winget -Arguments $args -IgnoreExitCode
    return $result
}

# Read only complete English WinGet tables. Reject ambiguous IDs, unknown
# formats, source errors, missing rows and empty responses without evidence.
function Parse-WingetInventory {
    param([AllowEmptyCollection()][string[]]$Lines,[ValidateSet('winget','msstore')][string]$Source='winget')
    $main=@()
    $explicit=@()
    $ids=@{}
    $special=$false
    $header=$false
    $inTable=$false
    $empty=$false
    $counts=@()
    foreach ($line in $Lines) {
        $raw=[string]$line
        $text=$raw.Trim()
        if (!$text -or $text -match '^-+$') { continue }
        if ($text -match '(require explicit targeting for upgrade|need to be explicitly upgraded|require explicit upgrade)') {
            $special=$true; $inTable=$false; continue
        }
        if ($raw -cmatch '^Name\s+Id\s+Version\s+Available(?:\s+Source)?\s*$') {
            $i=$raw.IndexOf('Id',4)
            $v=$raw.IndexOf('Version',$i+2)
            $a=$raw.IndexOf('Available',$v+7)
            $s=$raw.IndexOf('Source',$a+9)
            $header=$true; $inTable=$true
            continue
        }
        if ($text -match '^(\d+)\s+upgrades? available\.?$') { $counts+=[int]$Matches[1]; $inTable=$false; continue }
        if ($text -match '^(No (available upgrade|applicable update) found|No (installed )?package found matching input criteria|No upgrades available)\.?$') {
            $empty=$true; continue
        }
        if ($text -match '^No newer package versions are available from the configured sources\.?$') { continue }
        if ($text -match '^\d+ package\(s\) .*(version numbers? that cannot be determined|unknown version|pin[s ]|pinned)' -or
            $text -match '^\s*(?:[\u2580-\u259F]+\s*)+(?:\d+[.,]?\d*\s*[KMG]B|\d+%)') { continue }
        if (!$inTable -or $raw.Length -le $a) { throw "Unrecognized WinGet inventory line. $text" }
        $name=$raw.Substring(0,$i).Trim()
        $id=$raw.Substring($i,$v-$i).Trim()
        $before=$raw.Substring($v,$a-$v).Trim()
        $available=$raw.Substring($a).Trim()
        if ($s -gt $a -and $raw.Length -gt $s) {
            $available=$raw.Substring($a,$s-$a).Trim()
            $reported=$raw.Substring($s).Trim()
            if ($reported -and $reported -ne $Source) { throw "Unexpected WinGet source $reported for $id." }
        }
        if (!$name -or !$before -or !$available -or $id -notmatch '^[A-Za-z0-9][A-Za-z0-9._+\-]+$' -or
            $id -match '\.\.\.' -or $ids.ContainsKey($id) -or $raw[$i-1] -ne ' ' -or $raw[$v-1] -ne ' ' -or $raw[$a-1] -ne ' ') {
            throw "Truncated, duplicated or misaligned WinGet row. $text"
        }
        $ids[$id]=$true
        $row=[pscustomobject]@{ Name=$name; Id=$id; Version=$before; Available=$available; Source=$Source }
        if ($special) { $explicit+=$row } else { $main+=$row }
    }
    if ($counts.Count) {
        $sum=($counts | Measure-Object -Sum).Sum
        if ($sum -ne $ids.Count -and !($counts.Count -eq 1 -and $explicit.Count -and $sum -eq $main.Count)) {
            throw "WinGet listed $($ids.Count) rows with declared count $sum."
        }
        if ($sum -eq 0 -and !$ids.Count) { $empty=$true }
    }
    [pscustomobject]@{ Main=$main; Explicit=$explicit; HeaderRecognized=$header; Empty=$empty }
}

function Assert-UpgradeInventory {
    param($Result,$Parsed)
    if ($null -eq $Result.ExitCode -or $null -eq $Parsed) { throw 'Missing WinGet inventory result.' }
    $count=$Parsed.Main.Count+$Parsed.Explicit.Count
    if ($count -and $Parsed.HeaderRecognized -and !$Parsed.Empty -and $Result.ExitCode -eq 0) { return }
    if (!$count -and $Parsed.Empty -and $Result.ExitCode -in 0,-1978335212,-1978335189) { return }
    throw "WinGet inventory incomplete (exit $($Result.ExitCode), $count parsed rows)."
}

function Get-PackageDisposition {
    param($Package)
    $id=[string]$Package.Id
    $name=[string]$Package.Name
    if ($id -in $SpecialHandlingPackageIds -or $name -eq 'App Installer') { return 'DeferredSpecialHandling' }
    if ($id -match '^Adobe\.(?:Acrobat|AcroRdr|Reader)' -or
        $name -match '^(?:(?:Adobe[\s.]+)?(?:Acrobat|AcroRdr)|Adobe[\s.]+Reader)\b') {
        return 'DeferredSharedAdobe'
    }
    if ($name -match '^Adobe\b' -or $id -match '^Adobe\.') {
        # Adobe Store identifiers can be opaque. Keep ambiguous Store offers
        # out of the unattended pass, including truncated Adobe titles.
        if (!$UpdateAdobe -or $Package.Source -eq 'msstore' -or $name -match '(?:\u2026|\.\.\.)$' -or
            (Get-AdobeAppCode $name) -or (Get-AdobeAppCode $id)) { return 'DeferredAdobe' }
    }
    if ($script:PendingApplicationRestarts.ContainsKey($id)) { return 'PendingApplicationRestart' }
    if ($script:PendingComputerRestarts.ContainsKey($id)) { return 'PendingComputerRestart' }
    return 'Actionable'
}

function Get-UpdateOffers {
    param([string]$Source='winget',[switch]$WithPins)
    $result=if ($WithPins) { Get-UpgradeInventoryIncludingPinned -Source $Source } else { Get-UpgradeInventory -Source $Source }
    $parsed=Parse-WingetInventory -Lines $result.Output -Source $Source
    Assert-UpgradeInventory -Result $result -Parsed $parsed
    return $parsed
}

function Get-ApplicationOffers {
    $main=@()
    $explicit=@()
    $pinned=@()
    $sources=@('winget')
    if ($AttemptMSStore) { $sources+='msstore' }
    foreach ($source in $sources) {
        $offers=Get-UpdateOffers -Source $source
        $main+=$offers.Main
        $explicit+=$offers.Explicit
        if (!$IncludePinned -and $source -eq 'winget') {
            $additional=Get-UpdateOffers -Source $source -WithPins
            $normal=@($offers.Main + $offers.Explicit | ForEach-Object { $_.Id })
            $pinned+=@($additional.Main + $additional.Explicit | Where-Object { $_.Id -notin $normal })
        }
    }
    [pscustomobject]@{ Main=$main; Explicit=$explicit; Pinned=$pinned }
}

function Invoke-PackageSet {
    param([object[]]$Packages,[string]$Label,[switch]$Retry)
    $failures=0
    foreach ($pkg in $Packages) {
        $key="$($pkg.Source)|$($pkg.Id)"
        $prior=$script:LatestAttempt[$key]
        # A fresh offer may have appeared during the first pass. Leave new
        # packages, accepted installations and reboot requests for review.
        if ($prior -and (!$Retry -or $prior.Status -ne 'Failed' -or $prior.VersionBefore -ne $pkg.Version -or $prior.VersionTarget -ne $pkg.Available)) { continue }
        if ($Retry -and !$prior) { continue }
        $started=Get-Date
        $record=[pscustomobject]@{Name=$pkg.Name; Id=$pkg.Id; VersionBefore=$pkg.Version; VersionTarget=$pkg.Available
            Source=$pkg.Source; AttemptType=$Label; Status=(Get-PackageDisposition $pkg); ExitCode=$null; Error=$null; DurationSeconds=0.0}
        $script:LatestAttempt[$key]=$record
        $script:ApplicationResults.Add($record)
        if ($record.Status -ne 'Actionable') { Write-Log "$($pkg.Id) $($record.Status)"; continue }
        Write-Log "$Label $($pkg.Id) $($pkg.Version) -> $($pkg.Available)"
        try {
            $result=Invoke-TargetedUpgrade -Package $pkg
            $record.ExitCode=$result.ExitCode
            $installerText=$result.Output -join ' '
            if ($result.ExitCode -in 3010,1641 -or ($result.ExitCode -eq 0 -and $installerText -match 'restart your (?:PC|computer) to (?:finish|complete)')) {
                $script:InstallerRebootRequired=$true
                $record.Status='PendingComputerRestart'
                $script:PendingComputerRestarts[$pkg.Id]=$record
            } elseif ($result.ExitCode -eq 0 -and $installerText -match 'restart (?:the |this |your )?application to complete (?:the )?(?:upgrade|update|installation)') {
                $record.Status='PendingApplicationRestart'
                $script:PendingApplicationRestarts[$pkg.Id]=[pscustomobject]@{Name=$pkg.Name;Id=$pkg.Id;VersionInstalled=$pkg.Version
                    VersionAvailable=$pkg.Available;Source=$pkg.Source;Status=$record.Status;Reason='InstallerRequestedApplicationRestart'}
            } elseif ($result.ExitCode -eq 0) { $record.Status='Success' }
            else {
                $record.Status='Failed'
                Write-Log "WinGet $($pkg.Id) exit $($result.ExitCode)." WARN
                $failures++
            }
        } catch {
            $record.Status='ExecutionFailed'
            $record.Error=$_.Exception.Message
            throw
        } finally { $record.DurationSeconds=[math]::Round(((Get-Date)-$started).TotalSeconds,2) }
    }
    return $failures
}

function Get-InstalledPackageVersion {
    param([string]$Id,[string]$Source)
    $rows=@($script:InstalledRows | Where-Object { $_.Id -ieq $Id -and $_.Source -eq $Source })
    if ($rows.Count -eq 1) { return [string]$rows[0].Version }
    if ($rows.Count -or $script:CCBusy -or $script:GateBlocked -or $script:WingetExecutionBlocked -or !$script:FinalUpgradeInventoryComplete) { return }
    try {
        if ($script:TaskDeadline -and (Get-ApplicationRemainingSeconds) -lt 30) { return }
        $q=Invoke-Winget -Arguments @('list','--id',$Id,'--exact','--source',$Source,'--disable-interactivity') -IgnoreExitCode
        if ($q.ExitCode -ne 0) { return }
        $rows=@((ConvertFrom-WingetApplicationList -Lines $q.Output -SourceName $Source).Rows | Where-Object Id -eq $Id)
        if ($rows.Count -eq 1) { return [string]$rows[0].Version }
    } catch { Write-Log "Version verification unavailable for $Id. $($_.Exception.Message)" WARN }
}

# Compare numeric components including parenthesized builds. Do not infer a
# version increase from a missing row, an unparseable suffix or 'Unknown'.
function Compare-ReleaseNumber {
    param([string]$Left,[string]$Right)
    foreach ($x in $Left,$Right) { if ($x -match '\d{25,}' -or $x -notmatch '^[vV]?\d+(?:\.\d+)*(?:\s*\(\d+\))?$') { return } }
    $a=@([regex]::Matches($Left,'\d+') | ForEach-Object { [decimal]$_.Value })
    $b=@([regex]::Matches($Right,'\d+') | ForEach-Object { [decimal]$_.Value })
    for ($i=0; $i -lt [math]::Max($a.Count,$b.Count); $i++) {
        $lv=if ($i -lt $a.Count) { $a[$i] } else { 0 }
        $rv=if ($i -lt $b.Count) { $b[$i] } else { 0 }
        if ($lv -gt $rv) { return 1 }
        if ($lv -lt $rv) { return -1 }
    }
    return 0
}

# Checks whether Windows Update reports that a reboot is pending after software maintenance.
function Test-RebootRequired {
    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo
        return [bool]$sysInfo.RebootRequired
    }
    catch {
        return $null
    }
}

function Get-WingetVersion { return $script:WingetPreflight.Version }

# Read-only inventory of installed desktop applications. A WinGet list match is
# evidence of catalog recognition, not a promise of an available update.
function Find-WingetApplicationMatch {
    param([string]$Name, [string]$Version, [AllowEmptyCollection()][object[]]$Rows)
    $cleanName = $Name.Trim().Trim([char]0).Trim()
    $matches = @($Rows | Where-Object { -not $_.Truncated -and $_.Name -ieq $cleanName })
    $method = 'ExactName'
    if ($matches.Count -eq 0 -and $Version) {
        $matches = @($Rows | Where-Object {
            $_.Truncated -and $_.Prefix -and $_.Version -eq $Version -and
            $cleanName.StartsWith([string]$_.Prefix, [StringComparison]::OrdinalIgnoreCase)
        })
        $method = 'TruncatedNameAndVersion'
    }
    $ids = @($matches | Select-Object -ExpandProperty Id -Unique)
    $id = if ($ids.Count -eq 1) { $ids[0] } else { $null }
    $available = $null
    if ($id) {
        $versions = @($matches | Where-Object { $_.Id -eq $id -and $_.Version -eq $Version -and $_.Available } | Select-Object -ExpandProperty Available -Unique)
        if ($versions.Count -eq 1) { $available = $versions[0] }
    }
    [pscustomobject]@{
        Id=$id
        AvailableVersion=$available
        Method=$(if ($id) { $method } elseif ($ids.Count -gt 1) { 'Ambiguous' } else { 'NotMatched' })
    }
}

function Get-ApplicationMaintenanceInventory {
    param([switch]$RegistryOnly)
    $wingetRows = @()
    $wingetStatus = 'Unavailable'
    if (!$RegistryOnly) {
        try {
            $result = Invoke-Winget -Arguments @('list', '--source', 'winget', '--disable-interactivity') -IgnoreExitCode
            if ($result.ExitCode -eq 0) {
                $parsedInventory = ConvertFrom-WingetApplicationList -Lines $result.Output
                $wingetRows = @($parsedInventory.Rows)
                $wingetStatus = if (-not $parsedInventory.HeaderRecognized) { 'HeaderNotRecognized' } elseif ($wingetRows.Count -eq 0) { 'NoRecognizedRows' } else { 'Completed' }
            }
            else { $wingetStatus = "ExitCode:$($result.ExitCode)" }
        }
        catch { $wingetStatus = "Error:$($_.Exception.Message)" }
        if ($wingetStatus -eq 'Completed') { $script:InstalledRows=$wingetRows }
    } else { $wingetStatus='NotRequested' }

    $entries = New-Object System.Collections.Generic.List[object]
    $registryStatus = 'Completed'
    $roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
               'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
               'Registry::HKEY_USERS\*\Software\Microsoft\Windows\CurrentVersion\Uninstall\*')
    foreach ($root in $roots) {
        try {
            # Registry reads do not invoke MSI repair (unlike Win32_Product).
            foreach ($key in @(Get-Item -Path $root -ErrorAction Stop)) {
                try {
                    $app=Get-UninstallValues $key
                    $name = ([string]$app.DisplayName -replace '\x00','').Trim()
                    if ([string]::IsNullOrWhiteSpace($name) -or $app.SystemComponent -eq 1 -or
                        [string]$app.ReleaseType -match '^(Update|Hotfix|Security Update)$') { continue }
                    $wingetMatch = Find-WingetApplicationMatch -Name $name -Version ([string]$app.DisplayVersion) -Rows $wingetRows
                    $generalMatch=$wingetMatch.Method
                    $lookup='Not needed'
                    if ($generalMatch -eq 'NotMatched' -and $wingetStatus -eq 'Completed') {
                        $alias41=Get-CCAlias41 $name ([string]$app.Publisher)
                        if ($alias41) {
                            $lookup='Unconfirmed'
                            $found41=Get-CCTarget41 $alias41
                            if ($found41 -and $found41.Version -eq [string]$app.DisplayVersion -and $found41.Version -match '^[0-9]') {
                                $wingetMatch=[pscustomobject]@{Id=$alias41;AvailableVersion=$found41.Available;Method='TargetedExact'}
                                $lookup='Detected'
                            }
                            $script:CCChecks+=[pscustomobject]@{Name=$name;Id=$alias41;Version=[string]$app.DisplayVersion;Targeted=$lookup}
                        }
                    }
                    $entries.Add([PSCustomObject]@{
                        GeneralMatch = $generalMatch
                        TargetedDetection = $lookup
                        Name = $name
                        Version = [string]$app.DisplayVersion
                        Publisher = [string]$app.Publisher
                        RegistryKey = [string]$key.Name
                        WingetId = $wingetMatch.Id
                        WingetAvailableVersion = $wingetMatch.AvailableVersion
                        WingetMatchMethod = $wingetMatch.Method
                        MaintenanceStatus = if ($wingetStatus -ne 'Completed') { 'WinGetInventoryUnavailable' } elseif ($wingetMatch.Method -eq 'TargetedExact') { 'TargetedWinGetMatch' } elseif ($wingetMatch.Method -eq 'ExactName') { 'WinGetNameMatched' } elseif ($wingetMatch.Method -eq 'TruncatedNameAndVersion') { 'WinGetTruncatedNameAndVersionMatched' } else { 'ReviewUpdateMethod' }
                    }) | Out-Null
                }
                catch { $registryStatus = 'Partial'; Write-Log "Unable to inspect registry key $($key.Name): $($_.Exception.Message)" 'WARN' }
                finally { $key.Dispose() }
            }
        }
        catch {
            $registryStatus = 'Partial'
            Write-Log "Unable to enumerate application inventory path ${root}: $($_.Exception.Message)" 'WARN'
        }
    }
    return [PSCustomObject]@{
        RunId = $RunId
        ComputerName = $ComputerName
        CollectedAt = (Get-Date).ToUniversalTime().ToString('o')
        RegistryStatus = $registryStatus
        WingetListStatus = $wingetStatus
        WingetRecognizedRowCount = $wingetRows.Count
        Applications = [object[]]@(foreach ($entry in $entries) { $entry })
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

# Consolidate attempts by source and exact package ID. Preserve the full
# history separately. A missing offer is not proof of a successful update.
function Get-ServicingSummary {
    param([object[]]$Initial,[object[]]$Final,[object[]]$Pinned)
    $updated=@()
    $failed=@()
    $deferred=@()
    $unknown=@()
    $resolved=@()
    $successes=@()
    $original=@{}
    $offers=@{}
    $pins=@{}
    $keys=[ordered]@{}
    foreach ($pkg in $Initial) {
        $key="$($pkg.Source)|$($pkg.Id)"
        $original[$key]=$pkg
        $keys[$key]=$pkg
    }
    foreach ($pkg in $Final) {
        $key="$($pkg.Source)|$($pkg.Id)"
        $offers[$key]=$pkg
        $keys[$key]=$pkg
    }
    foreach ($pkg in $Pinned) {
        $key="$($pkg.Source)|$($pkg.Id)"
        $pins[$key]=$pkg
        $keys[$key]=$pkg
    }
    foreach ($key in $script:LatestAttempt.Keys) {
        $last=$script:LatestAttempt[$key]
        if ($last.Status -eq 'Success') { $successes+=$last }
        if (!$keys.Contains($key)) { $keys[$key]=$last }
    }
    foreach ($key in $keys.Keys) {
        $pkg=$keys[$key]
        $first=$original[$key]
        $last=$script:LatestAttempt[$key]
        $offer=$offers[$key]
        $before=if ($first) { $first.Version } elseif ($last) { $last.VersionBefore } else { $pkg.Version }
        $target=if ($last) { $last.VersionTarget } elseif ($first) { $first.Available } else { $pkg.Available }
        $rec=[pscustomobject]@{ Name=$pkg.Name; Id=$pkg.Id; Source=$pkg.Source; VersionBefore=$before; VersionAfter=$null
            VersionInstalled=$before; VersionTarget=$target; VersionAvailable=$target; Status='Unverified'; Reason='NoConfirmedVersionChange'; ExitCode=$last.ExitCode }
        $route=Get-PackageDisposition $pkg
        if ($pins[$key]) { $route='PinnedOrDeferred' }
        if ($route -ne 'Actionable') {
            $rec.Status=$route
            $rec.Reason=if ($pins[$key]) { 'OnlyInIncludePinnedScan' } else { $route }
            $deferred+=$rec
            continue
        }
        if ($offer) {
            $rec.Status='Remaining'
            $rec.Reason='FinalOffer'
            $rec.VersionAfter=$offer.Version
            $rec.VersionInstalled=$offer.Version
            $rec.VersionAvailable=$offer.Available
            $failed+=$rec
            continue
        }
        if (!$last) { continue }
        if ($script:FinalUpgradeInventoryComplete) {
            $resolved+=[pscustomobject]@{ Name=$pkg.Name; Id=$pkg.Id; Source=$pkg.Source; VersionBefore=$before; VersionTarget=$target; Status='NoLongerUpgradeable' }
            $rec.VersionAfter=Get-InstalledPackageVersion -Id $pkg.Id -Source $pkg.Source
            $rec.VersionInstalled=$rec.VersionAfter
            $delta=Compare-ReleaseNumber $rec.VersionAfter $before
            $reached=Compare-ReleaseNumber $rec.VersionAfter $target
            if ($last.Status -eq 'Success' -and $delta -eq 1 -and $null -ne $reached -and $reached -ge 0) {
                $rec.Status='Updated'
                $rec.Reason='VersionVerified'
                $updated+=$rec
                continue
            }
        } else { $rec.Reason='FinalInventoryIncomplete' }
        if ($last.Status -in 'Failed','ExecutionFailed') {
            $rec.Status=$last.Status
            $rec.Reason='LastAttemptFailed'
            $failed+=$rec
        } else { $unknown+=$rec }
    }
    [pscustomobject]@{ Updated=$updated; Failed=$failed; Deferred=$deferred; Unverified=$unknown; Resolved=$resolved; Successes=$successes }
}

function Assert-ServicingAvailable {
    if ($script:GateBlocked -or $script:CCBusy -or $script:WingetExecutionBlocked) {
        throw "Further application maintenance blocked. $script:FreezeNote $script:BusyReason $script:WingetBlockReason"
    }
    if ($script:TaskDeadline) { $null=Get-ApplicationRemainingSeconds }
}

function Test-StoreScanAllowed {
    # UpdateScanMethod broadcasts to the entire Store catalog. Avoid a general
    # request when a Store package could overlap the Adobe routing policy.
    if ($SkipStoreScan) { $script:StoreUpdateScan.Status='SkippedByOption'; return $false }
    try {
        $managed=@(Get-AppxPackage -AllUsers -Name '*Adobe*' -ErrorAction Stop | Where-Object {
            !$UpdateAdobe -or $_.Name -match 'Acrobat|Reader|AcroRdr' })
        if ($managed.Count) {
            $script:StoreUpdateScan.Status='SkippedAdobeStorePackage'
            Write-Log 'General Store scan skipped to preserve the Adobe servicing policy.'
            return $false
        }
    } catch {
        $script:StoreUpdateScan.Status='SkippedInventoryUnknown'
        $script:StoreUpdateScan.ErrorMessage=$_.Exception.Message
        Write-Log 'Store package inventory unavailable. General Store request skipped.' WARN
        return $false
    }
    return $true
}

# Main execution starts here: validate elevation, prepare networking, then process application updates.
$finalExitCode = 1
$finalStatus = 'Failed'
$script:P4BeforeComplete=$false
$script:P4AfterMain=@()
$preMain = @()
$preExplicit = @()
$finalMain = @()
$finalExplicit = @()
$effectiveFinalMain = @()
$effectiveFinalExplicit = @()
$deferredFinalMain = @()
$pinnedBefore = @()
$pinnedAfter = @()
$updatedPackageDetails = @()
$failedPackageDetails = @()
$bulkExitCode = $null
$sourceRefreshExitCode = $null
$officeResult = [PSCustomObject]@{ Installed = $false; Attempted = $false; Status = 'NotRun'; ExitCode = $null; TimedOut = $false }
$rebootRequiredBefore = $null
$rebootRequiredAfter = $null
$applicationInventory = $null
$reportPackages = @()

$inventorySaved=$false
# Main. Keep read-only modes outside the framework, reports and installer lock.
if (![Environment]::Is64BitProcess -or [Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT) {
    Write-Warning 'Run Script 03 using 64-bit Windows PowerShell on Windows.'
    exit 1
}
if (($AuditOnly -or $AdobeAuditOnly) -and ($BrowserPilot -or $BrowserAuditOnly -or $PilotComputer)) {
    throw 'Choose one audit or pilot mode.'
}
if (($PSBoundParameters.ContainsKey('AuditOnly') -and !$AuditOnly) -or
    ($PSBoundParameters.ContainsKey('AdobeAuditOnly') -and !$AdobeAuditOnly)) { throw 'Omit disabled preview switches.' }
if ($AuditOnly -and $AdobeAuditOnly) { throw 'Choose either local audit or Adobe preview.' }
if ($AuditOnly) {
    $audit=Get-LocalApplicationAudit
    $audit
    if ($audit.DeepFreezeState -eq 'Unknown' -or !$audit.FrameworkPresent -or !$audit.WinGetCandidates -or $audit.RegistryStatus -ne 'Completed') { exit 2 }
    exit 0
}
if ($AdobeAuditOnly) {
    $preview=Invoke-AdobeEnterpriseUpdates -InspectOnly
    [pscustomobject]@{ ComputerName=$ComputerName; ScriptVersion=$ScriptVersion; Mode='AdobePreview'
        DeepFreezeState=(Get-CCFreeze41); CacheRoot=$preview.CacheRoot; Status=$preview.Status
        RumProducts=($preview.RUM.ProductCodes -join ','); Errors=($preview.Errors -join ' | ') } | Format-List | Out-Host
    $preview.SharedPatches | Select-Object ProductCode,Family,InstalledVersion,Manifest,File,TargetVersion,Status,Error | Format-List | Out-Host
    if ($preview.Status -eq 'NeedsAttention') { exit 2 }
    exit 0
}
if (!(Test-IsAdministrator) -and !$BrowserAuditOnly) { throw 'Run Script 03 elevated.' }
$guard=$null
$owned=$false
try {
    $guard=New-Object Threading.Mutex($false,'Global\Compton.03.WeekendApps')
    try { $owned=$guard.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned=$true }
    if (!$owned) { Write-Warning 'Script 03 is already running. Leaving its logs and installation alone.'; exit 2 }
    $script:InitialFreeze=Get-CCFreeze41
    $script:InitialFreezeNote=$script:FreezeNote
    $script:FreezeState421=$script:InitialFreeze
    if (($PSBoundParameters.ContainsKey('BrowserAuditOnly') -and !$BrowserAuditOnly) -or ($PSBoundParameters.ContainsKey('BrowserPilot') -and !$BrowserPilot)) {throw 'Omit disabled browser switches'}
    if ($BrowserAuditOnly -or $BrowserPilot -or $PSBoundParameters.ContainsKey('PilotComputer')) {
        if ($BrowserPilot -and $script:InitialFreeze -notin 'Thawed','NotInstalled') { throw 'Browser pilot requires verified thawed or unprotected state.' }
        if ($BrowserAuditOnly -and $BrowserPilot) {throw 'Choose one browser mode'}
        if (!$BrowserPilot -and $PSBoundParameters.ContainsKey('PilotComputer')) {throw 'PilotComputer requires BrowserPilot'}
        if ($BrowserPilot -and (!$PilotComputer -or $PilotComputer -ne $env:COMPUTERNAME -or $ExecutionMode -eq 'Scheduled')) {throw 'Manual pilot requires the exact local computer name'}
        if ($BrowserPilot -and !([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {throw 'Run pilot elevated'}
        $mode42=if ($BrowserPilot) {'Pilot'} else {'Audit'}
        $script:PendingApplicationRestarts=@{}
        $script:CCBusy=$false
        $script:CCReboot=$false
        $script:TaskDeadline=$null
        $script:WingetSelectedPath=Get-WingetCandidates | Where-Object Origin -eq NativeAppInstaller | Select-Object -First 1 -ExpandProperty Path
        function Invoke-Query42([string[]]$Arguments) {
            if ($script:InitialFreeze -notin 'Thawed','NotInstalled') {throw 'WinGet skipped because Deep Freeze is active or unknown'}
            if (!$script:WingetSelectedPath) {throw 'Native WinGet unavailable'}
            $q=Invoke-WingetNativeProcess -Path $script:WingetSelectedPath -Arguments $Arguments -TimeoutSeconds $WingetQueryTimeoutSeconds
            if ($q.Status -ne 'Completed') {throw "WinGet query $($q.Status)"}
            [pscustomobject]@{Code=$q.ExitCode;Lines=@(Get-CleanWingetOutput $q.RawOutput)}
        }
        function Get-Exact42($b) {
            $q=Invoke-Query42 @('list','--source','winget','--id',$b.Id,'--exact','--disable-interactivity')
            $rows=@((ConvertFrom-WingetApplicationList -Lines $q.Lines).Rows | Where-Object Id -eq $b.Id)
            if ($q.Code -ne 0 -or $rows.Count -ne 1 -or $rows[0].Version -ne $b.Version) {throw 'Exact WinGet identity or version unconfirmed'}
            $rows[0]
        }
        function Invoke-One42($b) {
            $r=[ordered]@{Browser=$b.Browser;Id=$b.Id;Slot=$b.Slot;Architecture=$b.Architecture;Before=$b.Version;After='';Reference='';Targeted='Unconfirmed';WinGetOffer='';Attempted=$false;Method='No change';Reason='';Result='Unknown';ObservedUtc=''}
            try {
                if (!$b.Id -or !(Get-CCVersion41 $b.Version)) {throw 'Unverified version or channel'}
                $release=Get-CCRelease41 $b
                $r.Reference=$release.Version
                $exact=Get-Exact42 $b
                $r.Targeted='Detected'
                $r.WinGetOffer=[string]$exact.Available
                if ((Get-CCVersion41 $b.Version) -lt (Get-CCVersion41 $r.Reference)) {
                    if (!$BrowserPilot) {throw 'Audit only'}
                    if ($b.Id -ne 'Google.Chrome' -or $b.File -ne "$env:ProgramFiles\Google\Chrome\Application\chrome.exe") {throw 'Only standard Chrome x64 supported'}
                    if ($r.WinGetOffer) {throw 'WinGet offer present. Leave for scheduled servicing'}
                    Assert-CCReady41 $b
                    $pins=Invoke-Query42 @('pin','list','--disable-interactivity')
                    if ($pins.Code -ne 0 -or !($pins.Lines -match '^\s*There are no pins configured\.?\s*$')) {throw 'Pins present or unverified'}
                    $r.VendorBefore=$b.Version;$r.Method='Vendor fallback'
                    $r.Attempted=$true
                    $r.Reason=Install-CCBrowser41 $b $release
                }
            } catch {$r.Reason=$_.Exception.Message}
            $after=@(Get-CCBrowsers41 | Where-Object {$_.Slot -eq $b.Slot -and $_.Id -eq $b.Id})
            if ($after.Count -eq 1) {$r.After=$after[0].Version}
            $end=Get-CCVersion41 $r.After
            $target=Get-CCVersion41 $r.Reference
            if ($end -and $target) {$r.Result=if ($end -lt $target) {'Behind'} elseif ($end -gt $target) {'Ahead'} else {'Matches'}}
            $r.ObservedUtc=[datetime]::UtcNow.ToString('o')
            $r.DeepFreezeState=$script:FreezeState421
            $r.DeepFreezeDetail=$script:FreezeNote

            [pscustomobject]$r
        }
        $logRoot='C:\Logs'
        Import-Module 'C:\Scripts\Maintenance.Framework.psm1' -DisableNameChecking -Force -ErrorAction Stop
        $null=Get-Command Write-MaintenanceTelemetryLine -ErrorAction Stop
        $id42=[guid]::NewGuid().ToString()
        $checks=@()
        $issue=''
        try {
            $apps=@(Get-CCBrowsers41)
            if ($BrowserPilot) {
                $apps=@($apps | Where-Object Browser -eq Chrome)
                if ($apps.Count -ne 1) {throw 'Expected exactly one machine Chrome install'}
            }
            if (!$apps.Count) {throw 'No supported machine browser found'}
            $checks=@(foreach ($app in $apps) {Invoke-One42 $app})
        } catch {$issue=$_.Exception.Message}
        $status=if ($issue -or @($checks | Where-Object {$_.Result -notin 'Matches','Ahead' -or $_.Targeted -ne 'Detected' -or ($_.Attempted -and $_.Reason -ne 'Vendor returned success')}).Count) {'Review'} else {'Verified'}
        $end42=Get-Date
        $ev=[ordered]@{EventType='browser.verification';RunId=$id42;ComputerName=$env:COMPUTERNAME;ScriptName=$ScriptName;ScriptVersion=$ScriptVersion;StartTime=$ExecutionStart.ToString('o');EndTime=$end42.ToString('o');Timestamp=$end42.ToUniversalTime().ToString('o');Status=$status;Details=@{BrowserMode=$mode42;BrowserChecks41=$checks;Reason=$issue;RestartRequired=$script:CCReboot}}
        $ev['ExitCode']=if ($script:CCReboot) { 3010 } elseif ($status -eq 'Verified') { 0 } else { 2 }
        Save-InventorySummary -Record $ev -Path (Join-Path $logRoot "Browser42-$mode42.latest.json") -Stream $TelemetryNdjsonPath
        Write-Host "Browser $mode42 $($ev.Status) $id42 $issue"
        $checks
        exit ([int]$ev.ExitCode)
    }
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    Import-Module -Name $MaintenanceFrameworkPath -DisableNameChecking -Force -ErrorAction Stop
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $TelemetryDirectory

    $requiredFrameworkVersion = [version]'2.4.0'
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

    if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
        throw "Script 03 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
    }

    # The legacy -LogPath parameter remains accepted for compatibility, but staged
    # logging now controls the active and final per-run text log locations.
    Archive-MaintenanceLogs `
        -ScriptName $ScriptName `
        -LogRoot $TelemetryDirectory `
        -AdditionalPatterns @(
            '03_Weekend_Apps_Update.log',
            '*-03_Weekend_Apps_Update-*.log'
        ) | Out-Null

    $TextLogSession = New-MaintenanceStagedLog `
        -ScriptName $ScriptName `
        -LogRoot $TelemetryDirectory `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $ComputerName `
        -Timestamp $ExecutionStart

    $LogPath = [string]$TextLogSession.WorkingPath
    $PublishedLogPath = [string]$TextLogSession.PublishedPath
    $script:LogReady=$true
    try {
        Write-Log "Starting $ScriptName version $ScriptVersion (2026-12-21), run $RunId."
        Write-Log "Active staged text log path $LogPath"
        Write-Log "Completed text log publish path $PublishedLogPath"
        Write-Log "Deep Freeze $script:InitialFreeze. $script:FreezeNote"
        if ($script:InitialFreeze -eq 'Frozen') {
            $finalStatus='DeferredFrozen'
            $finalExitCode=0
            Write-Log 'Frozen computer. No update scans, installations or application inventory replacement.'
        } elseif ($script:InitialFreeze -notin 'Thawed','NotInstalled') {
            $script:GateBlocked=$true
            throw "Deep Freeze status unavailable. $script:FreezeNote"
        } else {
            Initialize-ApplicationExecutionBudget
            Assert-ApplicationWrite 'maintenance startup'
            $script:FullRunStarted=$true
            Initialize-NetworkDefaults
            $rebootRequiredBefore=Test-RebootRequired
            try { $script:CCBefore=@(Get-CCBrowsers41) } catch { Write-Log 'Browser inventory incomplete.' WARN }
            $script:AdobeUpdateState=Invoke-AdobeEnterpriseUpdates
            Write-Log "Adobe servicing $($script:AdobeUpdateState.Status)"
            Assert-ServicingAvailable
            if (Test-StoreScanAllowed) {
                Assert-ApplicationWrite 'Microsoft Store scan'
                $script:StoreUpdateScan.AttemptUtc = [datetime]::UtcNow.ToString('o')
                try {
                    $manager = @(Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' `
                        -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' `
                        -OperationTimeoutSec 30 -ErrorAction Stop)
                    if ($manager.Count -ne 1) {
                        throw "Expected one Store app management instance. Found $($manager.Count)."
                    }
                    $response = Invoke-CimMethod -InputObject $manager[0] -MethodName 'UpdateScanMethod' `
                        -OperationTimeoutSec 30 -ErrorAction Stop
                    if ($null -eq $response.ReturnValue) { throw 'Store provider returned no status code.' }
                    $script:StoreUpdateScan.ReturnCode = $response.ReturnValue
                    if ($response.ReturnValue -ne 0) { throw "Store provider returned code $($response.ReturnValue)." }
                    $script:StoreUpdateScan.Status = 'ScanRequested'
                    Write-Log 'Microsoft Store app update scan requested.' 'INFO'
                }
                catch {
                    $script:StoreUpdateScan.Status = 'RequestFailed'
                    $script:StoreUpdateScan.ErrorMessage = $_.Exception.Message
                    Write-Log "Microsoft Store scan request failed: $($_.Exception.Message). Continuing application maintenance." 'WARN'
                }
            }
            Assert-ApplicationWrite 'WinGet preflight'
            Initialize-WingetPreflight
            Initialize-SystemWingetArchiveExtractor
            Write-Log "Refreshing WinGet sources..." 'INFO'
            $sourceResult = Invoke-Winget -Arguments @('source', 'update') -IgnoreExitCode
            $sourceRefreshExitCode = $sourceResult.ExitCode
            $script:WingetPreflight.SourceRefreshStatus = if ($sourceRefreshExitCode -eq 0) { 'Ready' } else { 'SourceRefreshFailed' }
            if ($sourceRefreshExitCode -eq 0) { Write-Log "WinGet source refresh completed." 'OK' }
            else { Write-Log "WinGet source refresh completed with exit code $sourceRefreshExitCode." 'WARN' }
            $initial=Get-ApplicationOffers
            $preMain=$initial.Main
            $preExplicit=$initial.Explicit
            $pinnedBefore=$initial.Pinned
            $script:P4BeforeComplete=$true
            Write-Log "Initial offers $($preMain.Count) regular, $($preExplicit.Count) explicit, $($pinnedBefore.Count) additional with pins."
            $mainFailures=Invoke-PackageSet -Packages $preMain -Label 'Initial package'
            $bulkExitCode=if ($mainFailures) { 1 } else { 0 }
            $null=Invoke-PackageSet -Packages $preExplicit -Label 'Explicit target required'
            if ($UpdateOffice) { $officeResult=Update-OfficeClickToRun -WaitMinutes $OfficeWaitMinutes }
            Assert-ServicingAvailable

            # Retry only definite failures with the same ID, before and target.
            # Do not repeat successful installs while the system catches up.
            if (@($script:LatestAttempt.Values | Where-Object Status -eq 'Failed').Count) {
                foreach ($source in @('winget','msstore')) {
                    if (!@($script:LatestAttempt.Values | Where-Object { $_.Status -eq 'Failed' -and $_.Source -eq $source }).Count) { continue }
                    $post=Get-UpdateOffers -Source $source
                    $null=Invoke-PackageSet -Packages ($post.Main+$post.Explicit) -Label 'Retry remaining package' -Retry
                }
            }
            Assert-ServicingAvailable
            try { Invoke-CCBrowser41 } catch { Write-Log ("Browser check incomplete. "+$_.Exception.Message) WARN }
            Assert-ServicingAvailable
            if ($script:EffectiveExecutionMode -eq 'Scheduled') {
                try { Invoke-Vendor43 } catch { Write-Log ("MSI verification incomplete. "+$_.Exception.Message) WARN }
            }
            Assert-ServicingAvailable
            Write-Log 'Collecting final upgrade inventory.'
            $final=Get-ApplicationOffers
            $finalMain=$final.Main
            $finalExplicit=$final.Explicit
            $pinnedAfter=$final.Pinned
            $script:P4AfterMain=$finalMain
            $script:P4Explicit=$finalExplicit
            $script:FinalUpgradeInventoryComplete=$true
            $rebootRequiredAfter=Test-RebootRequired
            if ($script:InstallerRebootRequired) { $rebootRequiredAfter=$true }
            $finalExitCode=0
            $finalStatus='Success'
        }
    } catch {
        $script:RuntimeError=$_.Exception.Message
        $script:FailureLine=$_.InvocationInfo.ScriptLineNumber
        Write-Log "Application update run stopped. $script:RuntimeError" ERROR
        $finalExitCode=1
        $finalStatus=if ($script:GateBlocked) { 'BlockedDeepFreeze' } elseif ($script:CCBusy) { 'InstallerStateUnknown' } else { 'Failed' }
    }

    if ($script:FullRunStarted -and !$script:GateBlocked -and !$script:CCBusy) {
        try {
            $script:CCTargets=@{}
            $registryOnly=$script:WingetExecutionBlocked -or !$script:FinalUpgradeInventoryComplete
            $applicationInventory=Get-ApplicationMaintenanceInventory -RegistryOnly:$registryOnly
            try {
                Write-JsonAtomically -Path $ApplicationInventoryPath -Json ($applicationInventory | ConvertTo-Json -Depth 8)
                $inventorySaved=$true
            } catch {
                $script:ReportingFailure="Application inventory snapshot failed. $($_.Exception.Message)"
                Write-Log $script:ReportingFailure WARN
            }
            Write-Log "Application inventory $($applicationInventory.Applications.Count) records. WinGet $($applicationInventory.WingetListStatus), registry $($applicationInventory.RegistryStatus)."
            if ($applicationInventory.WingetListStatus -ne 'Completed' -or $applicationInventory.RegistryStatus -ne 'Completed') {
                Write-Log 'Application inventory is incomplete. Review the inventory status fields.' WARN
            }
        } catch { Write-Log "Application inventory failed. $($_.Exception.Message)" WARN }
        try { $script:FirefoxUpdateState=Get-FirefoxPendingUpdateState } catch { Write-Log 'Firefox pending update status unavailable.' WARN }
    }
    if ($script:InstallerRebootRequired) { $rebootRequiredAfter=$true }
    $initialPackages = @($preMain + $preExplicit)
    $remainingPackages = @($finalMain + $finalExplicit)
    # Only enrich the telemetry copy. Leave the WinGet work list intact.
    $reportPackages = $remainingPackages
    try {
        if ($applicationInventory -and $applicationInventory.WingetListStatus -eq 'Completed') {
            $reportPackages = @(foreach ($rp in $remainingPackages) {
                $publishers = @($applicationInventory.Applications | Where-Object {
                    $_.WingetMatchMethod -eq 'ExactName' -and $_.WingetId -and
                    $_.WingetId -eq $rp.Id -and $_.Version -eq $rp.Version -and $_.Publisher
                } | Select-Object -ExpandProperty Publisher -Unique)
                $copy = $rp.PSObject.Copy()
                if ($publishers.Count -eq 1) {
                    Add-Member -InputObject $copy -MemberType NoteProperty -Name Publisher -Value $publishers[0] -Force
                }
                $copy
            })
        }
    } catch { $reportPackages = $remainingPackages }
    $effectiveFinalMain=@($finalMain | Where-Object { (Get-PackageDisposition $_) -eq 'Actionable' })
    $effectiveFinalExplicit=@($finalExplicit | Where-Object { (Get-PackageDisposition $_) -eq 'Actionable' })
    $deferredFinalMain=@($remainingPackages | Where-Object { (Get-PackageDisposition $_) -ne 'Actionable' })
    $outcomes=Get-ServicingSummary -Initial $initialPackages -Final $remainingPackages -Pinned $pinnedAfter
    $updatedPackageDetails=$outcomes.Updated
    $failedPackageDetails=$outcomes.Failed
    $pinnedPackageDetails=$outcomes.Deferred
    $resolvedPackages=$outcomes.Resolved
    $reportedSuccesses=$outcomes.Successes
    if ($script:WingetExecutionBlocked) {
        $finalExitCode=1
        $finalStatus='FailedWingetExecutionBlocked'
        if (!$script:RuntimeError) { $script:RuntimeError=$script:WingetBlockReason }
    } elseif ($finalStatus -eq 'Success') {
        $failedVendor=@($script:VendorChecks43 | Where-Object { $_.Attempted -and $_.Reason -notin 'Vendor returned success','Restart requested' })
        if ($failedPackageDetails.Count -or $script:AdobeUpdateState.Status -eq 'NeedsAttention' -or
            $officeResult.Status -eq 'Failed' -or $failedVendor.Count) {
            $finalExitCode=2
            $finalStatus='CompletedWithRemainingUpdates'
        } elseif ($rebootRequiredAfter -or $script:CCReboot) {
            $finalExitCode=3010
            $finalStatus='SuccessRebootRequired'
        } elseif ($WarningCount -or $outcomes.Unverified.Count -or $pinnedPackageDetails.Count -or !$applicationInventory) {
            $finalStatus='SuccessWithWarnings'
        }
    }
    Write-Log "Installer-reported successful packages: $($reportedSuccesses.Count); final upgrade inventory complete: $script:FinalUpgradeInventoryComplete" 'INFO'

    Write-Log ("Elastic app-update summary (version-verified updates only): Updated={0}; FailedOrRemaining={1}; PinnedOrDeferred={2}" -f `
        $updatedPackageDetails.Count,
        $failedPackageDetails.Count,
        $pinnedPackageDetails.Count) 'INFO'

    # Windows PowerShell 5.1 can throw "Argument types do not match" when
    # @() is applied directly to System.Collections.Generic.List[object].
    # Materialize every telemetry collection as a normal Object[] first.
    [object[]]$applicationResultsTelemetry = @(
        foreach ($item in $ApplicationResults) { $item }
    )
    [object[]]$updatedApplicationsTelemetry = @(
        foreach ($item in $updatedPackageDetails) { $item }
    )
    [object[]]$failedApplicationsTelemetry = @(
        foreach ($item in $failedPackageDetails) { $item }
    )
    [object[]]$pinnedApplicationsTelemetry = @(
        foreach ($item in $pinnedPackageDetails) { $item }
    )

    $details = [ordered]@{
        DeepFreezeState = $script:FreezeState421
        DeepFreezeInitial = $script:InitialFreeze
        DeepFreezeInitialDetail = $script:InitialFreezeNote
        DeepFreezeDetail = $script:FreezeNote
        ServicingBlocked = ($script:GateBlocked -or $script:CCBusy -or $script:WingetExecutionBlocked)
        InstallerStateUnknown = $script:CCBusy
        InstallerDetail = $script:BusyReason
        UpdateAdobe = [bool]$UpdateAdobe
        AdobeSharedUpdatedCount = @($script:AdobeUpdateState.SharedPatches | Where-Object { $_.Status -eq 'UpdatedVerified' }).Count
        AdobeSharedReviewCount = @($script:AdobeUpdateState.SharedPatches | Where-Object { $_.Status -in 'Failed','InstallerStateUnknown','UnsupportedProduct' }).Count
        AppsUnverifiedCount = $outcomes.Unverified.Count
        UnverifiedApplications = $outcomes.Unverified
        ApplicationInventoryPublished = $inventorySaved
        SummaryScope = 'WinGet exact IDs. See AdobeUpdateState, Office, VendorChecks43 and BrowserChecks41 for separate servicing.'
        ExecutionBudget = [pscustomobject]@{
            Mode=$script:EffectiveExecutionMode; TaskName=$ScheduledTaskName
            TaskTimeLimit=$script:TaskTimeLimit; Deadline=$script:TaskDeadline
            LogReserveSeconds=$TaskLogReserveSeconds
        }
        StoreUpdateScan = $script:StoreUpdateScan
        AdobeUpdateState = $script:AdobeUpdateState
        FirefoxUpdateState = $script:FirefoxUpdateState
        WingetPreflight           = $script:WingetPreflight
        WingetArchiveSettings     = $script:WingetArchiveSettings
        WingetInvocations         = [object[]]@(foreach ($invocation in $script:WingetInvocations) { $invocation })
        WingetExecutionBlocked    = $script:WingetExecutionBlocked
        WingetBlockReason         = $script:WingetBlockReason
        InstallerRequestedReboot  = $script:InstallerRebootRequired
        PendingApplicationRestartCount = $script:PendingApplicationRestarts.Count
        PendingApplicationRestarts = [object[]]@($script:PendingApplicationRestarts.Values)
        UpgradeStrategy           = 'PerPackageWithAppInstallerDeferred'
        FinalUpgradeInventoryComplete = $script:FinalUpgradeInventoryComplete
        AppInstallerServicing     = 'DeferredToSeparateServicing_NoAutomaticUserRegistration'
        InstallerReportedSuccessCount = $reportedSuccesses.Count
        InstallerReportedSuccessfulApplications = [object[]]$reportedSuccesses
        UpdateVerificationStatus  = if (!$script:FullRunStarted) { 'NotRun' } elseif ($script:FinalUpgradeInventoryComplete -and !$script:WingetExecutionBlocked) { 'FinalInventoryAvailable' } else { 'Incomplete' }
        WingetAvailable           = [bool]$script:WingetSelectedPath
        WingetVersion             = if ($script:WingetExecutionBlocked) { $null } else { $(Get-WingetVersion) }
        ApplicationInventoryPath  = if ($inventorySaved) { $ApplicationInventoryPath } else { $null }
        ApplicationInventoryCount = if ($applicationInventory) { $applicationInventory.Applications.Count } else { 0 }
        ApplicationsToReviewCount = if ($applicationInventory) { @($applicationInventory.Applications | Where-Object MaintenanceStatus -eq 'ReviewUpdateMethod').Count } else { 0 }
        ApplicationInventoryRegistryStatus = if ($applicationInventory) { $applicationInventory.RegistryStatus } else { 'NotCollected' }
        ApplicationInventoryWingetStatus = if ($applicationInventory) { $applicationInventory.WingetListStatus } else { 'NotCollected' }
        SourceRefreshExitCode     = $sourceRefreshExitCode
        BulkUpgradeExitCode       = $bulkExitCode
        IncludeUnknown            = [bool]$IncludeUnknown
        IncludePinned             = [bool]$IncludePinned
        AttemptMSStore            = [bool]$AttemptMSStore
        UpdateOffice              = [bool]$UpdateOffice
        Office                    = $officeResult
        RebootRequiredBefore      = $rebootRequiredBefore
        RebootRequiredAfter       = $rebootRequiredAfter
        VendorChecks43 = @($script:VendorChecks43)
        BrowserChecks41 = @($script:CCBrowserResults)
        SecondaryChecks41 = @($script:CCChecks)
        P4Schema = 4
        P4BeforeComplete = $script:P4BeforeComplete
        P4Before = @($preMain + $preExplicit | Select-Object Name,Id,Version,Available)
        P4ExplicitBefore = @($preExplicit | Select-Object -ExpandProperty Id)
        P4PinnedBefore = @($pinnedBefore | Select-Object Name,Id,Version,Available)
        P4Explicit = @($script:P4Explicit | Where-Object { $_ } | Select-Object Name,Id,Version,Available)
        P4FinalMain = @($script:P4AfterMain | Select-Object Name,Id,Version,Available)
        P4PinnedAfter = @($pinnedAfter | Select-Object Name,Id,Version,Available)
        P4DeferredIds = @($deferredFinalMain | Select-Object -ExpandProperty Id)
        P4SpecialIds = @($SpecialHandlingPackageIds)
        PackagesUpgradeableBefore = if ($script:P4BeforeComplete) { $initialPackages.Count } else { $null }
        PackagesResolved          = if ($script:FinalUpgradeInventoryComplete) { $resolvedPackages.Count } else { $null }
        PackagesRemaining         = if ($script:FinalUpgradeInventoryComplete) { $remainingPackages.Count } else { $null }
        ActionablePackagesRemaining = if ($script:FinalUpgradeInventoryComplete) { $effectiveFinalMain.Count + $effectiveFinalExplicit.Count } else { $null }
        DeferredSpecialPackages  = @($deferredFinalMain | Where-Object { $_.Id -in $SpecialHandlingPackageIds }).Count
        ExplicitTargetsBefore       = $preExplicit.Count

        # Primary Kibana/Elastic reporting fields.
        AppsUpdatedCount            = [int]$updatedPackageDetails.Count
        AppsFailedOrRemainingCount  = [int]$failedPackageDetails.Count
        AppsPinnedOrDeferredCount   = [int]$pinnedPackageDetails.Count
        UpdatedApplications         = $updatedApplicationsTelemetry
        FailedOrRemainingApplications = $failedApplicationsTelemetry
        PinnedOrDeferredApplications  = $pinnedApplicationsTelemetry

        # Lower-level attempt history retained for troubleshooting.
        ApplicationResults          = $applicationResultsTelemetry
        ResolvedPackages          = @($resolvedPackages)
        RemainingPackages         = @($reportPackages)
    }
    $operationStatus=$finalStatus
    $operationCode=$finalExitCode
    $textPublished=$false
    Write-Log "Completed $ScriptName. Status=$finalStatus ExitCode=$finalExitCode Warnings=$WarningCount Errors=$ErrorCount" $(if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) { 'INFO' } else { 'ERROR' })
    try {
        $publishResult=Publish-MaintenanceLog -LogSession $TextLogSession -ErrorAction Stop
        if (!$publishResult.Published) { throw "Staged log retained at $($publishResult.Path)." }
        $textPublished=$true
        Write-Host "Published script 03 text log $PublishedLogPath" -ForegroundColor Green
    } catch {
        $script:ReportingFailure="Text publication failed. $($_.Exception.Message)"
        Write-Warning $script:ReportingFailure
    }
    $script:LogReady=$false
    if ($script:ReportingFailure) { $finalExitCode=4; $finalStatus='ReportingFailed' }
    $end = Get-Date
    $event = [ordered]@{
        EventType       = 'maintenance.execution'
        RunId           = $RunId
        ComputerName    = $env:COMPUTERNAME
        Domain          = $env:USERDOMAIN
        ScriptName      = $ScriptName
        ScriptVersion   = $ScriptVersion
        TextLogPath     = if ($textPublished) { $PublishedLogPath } else { $LogPath }
        Status          = $finalStatus
        ExitCode        = $finalExitCode
        StartTime       = $ExecutionStart.ToString('o')
        EndTime         = $end.ToString('o')
        DurationSeconds = [math]::Round(($end - $ExecutionStart).TotalSeconds, 2)
        WarningCount    = $WarningCount
        ErrorCount      = $ErrorCount
        Timestamp       = $end.ToUniversalTime().ToString('o')
        Details         = $Details
    }
    $event['FailureMessage']=if ($script:ReportingFailure) { $script:ReportingFailure } else { $script:RuntimeError }
    $event['FailureLine']=$script:FailureLine
    $event['OperationExitCode']=$operationCode
    $event['OperationStatus']=$operationStatus
    $event['TextPublished']=$textPublished
    Save-InventorySummary -Record $event -Path $TelemetryLatestPath -Stream $TelemetryNdjsonPath
    $finalExitCode=[int]$event.ExitCode
    Write-Host "Final script 03 status $($event.Status) (exit $finalExitCode)."
} catch {
    Write-Warning "Script 03 could not initialize or finalize. $($_.Exception.Message) $($_.InvocationInfo.PositionMessage)"
    $finalExitCode=1
} finally {
    if ($owned) { $guard.ReleaseMutex() }
    if ($guard) { $guard.Dispose() }
}
exit $finalExitCode
