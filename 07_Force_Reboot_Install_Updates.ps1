# TechConsoleForcePatch: 1.0.0
# Manual repair uses Script 09 for background update controls. Standalone
# -Force explicitly requests a single restart even without a registry flag.
# For a non-rebooting assessment, use -FinalVerification on this version.
# =====================================================================
# ScriptName: 07_Force_Reboot_Install_Updates.ps1
# ScriptVersion: 2.3.7
# Deep Freeze: check live status, and protection drivers.
# LastUpdated: 2026-12-18
# Changes: v2.3.7 makes -FinalVerification an observation-only check with logs.
#          Reboot intent, accepted requests and observed boots are distinct.
#          A failed or deferred request rolls back its provisional state.
#          Strict boot, restart and manual closeout checks guard freeze readiness.
#          The legacy unsafe cleanup switch reports only. Windows owns its flags.
#          Scheduled restarts remain limited to three within a Sunday cycle.
#          -Force permits one manual restart. -ManualResume verifies only.
#          Script 15 may forward -Force with -WindowsServicingOnly for one
#          pending servicing restart. That mode leaves service closeout to 15.
#          Exit 0 = completed or deferred (check OverallResult), 1 = preflight,
#          2 = unresolved or manual verification failure, 3 = execution error,
#          4 = reporting failure, 3010 = Windows accepted the restart request.
# Previous: v2.3.6 records boot and hotfix evidence for the latest update run.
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
$script:ScriptVersion    = '2.3.7'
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
$script:FreezeState = 'Unchecked'
$script:FreezeNote = $null
$script:RebootPlanned = $false
$script:ShutdownExitCode = $null
$script:ShutdownAttempted = $false
$script:AssessmentComplete = $false
$script:AssessmentErrors = @()
$script:PendingNow = $null
$script:WuaPending = $null
$script:ReportingErrors = @()
$script:LogClosed = $false
$script:NextStage = $null
$script:ServicingScope = [bool]$WindowsServicingOnly
$script:ManualPath = Join-Path $StateDirectory '07_ManualUpdateRepair.json'
$script:ManualReportPath = Join-Path $LogDirectory '07_ManualUpdateRepair.latest.json'
$script:ManualTaskName = 'MIS Script07 Manual Update Verification'
$script:ManualReport = $null
$script:PreviousUpdateContext = $null
$script:UpdateBootEvidence = $null
$script:Filesystem = $null
$script:StateRollback = 'NotNeeded'
$script:InvocationMode   = if ($ManualResume) { 'ManualResume' }
elseif ($Force -and $WindowsServicingOnly) { 'ManualServicingOnly' }
elseif ($Force) { 'ManualForce' }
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

if (($Force -or $ManualResume) -and ($modeSwitchCount -or ($Force -and $ManualResume) -or ($ManualResume -and $WindowsServicingOnly))) {
    throw 'Start manual repair using -Force alone or with -WindowsServicingOnly. -ManualResume is reserved for startup verification.'
}
if ($StateFileName -notmatch '^[a-zA-Z0-9_. -]+\.json$' -or $StateFileName -eq '07_ManualUpdateRepair.json') {
    throw 'StateFileName must be a separate JSON filename within StateDirectory.'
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
    elseif ($s.Dirty -eq $false -and $health -eq 'Healthy' -and $op -eq 'OK' -and $s.Boot -ne 'Unknown') { $s.State='Clear' }
    if ($s.Dirty -eq $true) { $s.Reason+=' / dirty' }
    if ($s.Boot -eq 'Unknown') { $s.Reason+=' / BootExecute unavailable' }
    elseif ($s.Boot -like 'Explicit*') { $s.Reason+=' / explicit C: autochk entry' }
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
    $script:Mutex = [Threading.Mutex]::new($false,$script:MutexName)
    try { $script:MutexAcquired = $script:Mutex.WaitOne(0) }
    catch [Threading.AbandonedMutexException] {
        $script:MutexAcquired = $true
        Write-Warning 'Previous Script 07 exited unexpectedly. Its saved stage will be checked before any action.'
    }
    return $script:MutexAcquired
}

function Release-SingleInstanceLock {
    if ($null -eq $script:Mutex) { return }
    try { if ($script:MutexAcquired) { $script:Mutex.ReleaseMutex() } }
    finally {
        $script:Mutex.Dispose()
        $script:Mutex = $null
        $script:MutexAcquired = $false
    }
}

function Add-ReportingError {
    param([string]$Message)
    $script:ReportingErrors += $Message
    if ($script:ExitCode -in 0,3010) {
        $script:FailureMessage = $Message
        $script:ExitCode = 4
        $script:OverallResult = 'ReportingFailed'
    }
    if ($script:ManualReport -and $script:ManualReport.ReadyForManualFreeze) {
        $script:ManualReport.ReadyForManualFreeze = $false
        $script:ManualReport.Status = 'NeedsAttention'
        $script:ManualReport.FailureMessage = $Message
    }
    Write-Warning $Message
}

function Write-AtomicText {
    param([string]$Path,[string]$Text,[switch]$Json)
    if ([string]::IsNullOrWhiteSpace($Path) -or [string]::IsNullOrWhiteSpace($Text)) {
        throw 'A nonempty path and content are required.'
    }
    $file = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $tmp = $file + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
    try {
        $stream = [IO.File]::Open($tmp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        $content = [IO.File]::ReadAllText($tmp)
        if ($content -cne $Text) { throw "Read-back failed for $Path." }
        if ($Json) { $null = ConvertFrom-Json -InputObject $content -ErrorAction Stop }
        if ([IO.File]::Exists($file)) {
            [IO.File]::Replace($tmp,$file,[System.Management.Automation.Language.NullString]::Value)
        } else { [IO.File]::Move($tmp,$file) }
    } finally {
        if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
    }
}

function Save-JsonRecord {
    param([string]$Path,$Record)
    $text = ConvertTo-Json -InputObject $Record -Depth 14 -ErrorAction Stop
    Write-AtomicText -Path $Path -Text $text -Json
}

function ConvertTo-BootUtc {
    param($Value)
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ([string]::IsNullOrWhiteSpace([string]$Value)) { throw 'A required timestamp is absent.' }
    $instant = [datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeLocal)
    return $instant.UtcDateTime
}

function Get-PreviousWindowsUpdateContext {
    $path = Join-Path $LogDirectory '06_Weekend_Windows_Updates.latest.json'
    try {
        if (-not (Test-Path -LiteralPath $path -PathType Leaf -ErrorAction Stop)) { return $null }
        $obj = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $end = ConvertTo-BootUtc $obj.EndTime
        $now = (Get-Date).ToUniversalTime()
        if ($obj.ComputerName -ne $script:ComputerName -or $end -lt $now.AddDays(-7) -or $end -gt $now -or
            ($obj.ScriptName -and $obj.ScriptName -ne '06_Weekend_Windows_Updates.ps1')) { return $null }
        return [pscustomobject]@{
            ScriptVersion = $obj.ScriptVersion
            RunId = $obj.RunId
            Status = $obj.Status
            EndTime = $end.ToString('o')
            UpdatesInstalled = $obj.UpdatesInstalled
            UpdatesFailed = $obj.UpdatesFailed
            UpdatesRemainingAfter = $obj.UpdatesRemainingAfter
            P4AfterComplete = $obj.P4AfterComplete
            RebootInitiated = $obj.RebootInitiated
            RebootDelaySeconds = $obj.RebootDelaySeconds
            RebootOutcome = $obj.RebootOutcome
            InstalledKBs = @($obj.InstalledKBs | Where-Object { $_ })
            InstalledUpdates = @($obj.InstalledUpdates | Where-Object { $_ } | Select-Object Title,KB,Result,Classification)
            PendingRebootAfter = $obj.PendingRebootAfter
            PendingRebootReasonsAfter = @($obj.PendingRebootReasonsAfter | Where-Object { $_ })
        }
    } catch {
        Write-Status "Latest Script 06 context unavailable. $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Get-UpdateBootEvidence {
    $data = [ordered]@{
        BootUtc=$null; State='NoRecentRun'; AfterRun=$null; RunId=$null
        MatchedKBs=@(); UnconfirmedKBs=@(); PendingNow=$script:WuaPending
    }
    try {
        $boot = ConvertTo-BootUtc $script:BootSnapshot.LastBootTime
        $data.BootUtc = $boot.ToString('o')
        $recent = $script:PreviousUpdateContext
        if (-not $recent) { return $data }
        $utc = ConvertTo-BootUtc $recent.EndTime
        $data.RunId = $recent.RunId
        $data.AfterRun = ($boot -gt $utc)
        $data['RebootInitiated'] = $recent.RebootInitiated
        $data['RunEndUtc'] = $utc.ToString('o')
        $data.State = 'NoLaterBoot'
        if (-not $data.AfterRun) { return $data }
        $data.State = 'LaterBoot'
        $want = @([regex]::Matches(($recent.InstalledKBs -join ' '),'(?i)\b(?:KB)?(\d{6,9})\b') |
            ForEach-Object { 'KB'+$_.Groups[1].Value } | Sort-Object -Unique)
        if ($want.Count) {
            $data.State = 'HotfixQueryUnavailable'
            $data.UnconfirmedKBs = $want
            $have = @(Get-HotFix -ErrorAction Stop | Select-Object -ExpandProperty HotFixID)
            $data.MatchedKBs = @($want | Where-Object { $_ -in $have })
            $data.UnconfirmedKBs = @($want | Where-Object { $_ -notin $have })
            $data.State = if ($data.UnconfirmedKBs.Count) { 'IncompleteHotfixEvidence' } else { 'AllListedHotfixesObserved' }
        }
    } catch {
        if ($data.State -ne 'HotfixQueryUnavailable') { $data.State='Unavailable' }
        $data['Reason'] = $_.Exception.Message
    }
    return $data
}

function Test-Script06RestartPending {
    $recent = $script:PreviousUpdateContext
    if (-not $recent -or $script:UpdateBootEvidence.AfterRun -ne $false) { return $false }
    if ($true -ne $recent.RebootInitiated -and $recent.RebootOutcome -ne 'Planned') { return $false }
    $delay = 0
    if (-not [int]::TryParse([string]$recent.RebootDelaySeconds,[ref]$delay) -or $delay -lt 0 -or $delay -gt 3600) { $delay = 60 }
    # Allow the previous countdown and one minute for Windows to start shutting down.
    $until = (ConvertTo-BootUtc $recent.EndTime).AddSeconds($delay + 60)
    return ((Get-Date).ToUniversalTime() -lt $until)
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

    if ($script:TextLogPath -and -not $script:LogClosed) {
        try { Add-Content -LiteralPath $script:TextLogPath -Value $line -Encoding UTF8 -ErrorAction Stop }
        catch { Add-ReportingError "Staged log write failed. $($_.Exception.Message)" }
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

    if ($script:LogClosed -or $null -eq $script:LogSession) { return }
    Write-Status "Finalizing text log. $Reason. See the structured report for the final outcome." 'INFO'
    $script:LogClosed = $true
    try {
        $published = Publish-MaintenanceLog -LogSession $script:LogSession -ErrorAction Stop
        if ($true -ne $published.Published) { throw "Staged file retained at $script:TextLogPath" }
        $script:LogPublished = $true
        Write-Host "Published completed script 07 text log for Elastic: $script:PublishedLogPath" -ForegroundColor Green
    } catch { Add-ReportingError "Text publication failed. $($_.Exception.Message)" }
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
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -OperationTimeoutSec 15 -ErrorAction Stop
        if (-not $os.LastBootUpTime) { throw 'LastBootUpTime was unavailable.' }
        $boot = [datetime]$os.LastBootUpTime
        if ($boot.Year -lt 2000 -or $boot -gt (Get-Date).AddMinutes(1)) { throw 'Invalid OS boot time.' }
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
        RecentUpdateEventCount  = $null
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
        $events = @(Get-WinEvent -FilterHashtable @{ LogName='Microsoft-Windows-WindowsUpdateClient/Operational'; StartTime=$start } -ErrorAction Stop)
        $result.RecentUpdateEventCount = $events.Count
        $failures = @($events | Where-Object { $_.Level -in 1,2 } | Select-Object -First 20)
        $result.RecentUpdateFailures = @($failures | ForEach-Object {
            [PSCustomObject]@{
                TimeCreated = if ($_.TimeCreated) { $_.TimeCreated.ToString('o') } else { $null }
                Id          = $_.Id
                Message     = $_.Message
            }
        })
    }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { $result.RecentUpdateEventCount = 0 }
        else { Write-Status "Unable to read recent Windows Update events: $($_.Exception.Message)" 'WARN' }
    }

    return [PSCustomObject]$result
}

function Get-ExecutionStatus {
    if ($script:ExitCode -notin 0,3010) { return 'Failed' }
    if ($script:RebootIssued -and $script:ShutdownExitCode -eq 0) { return 'SuccessRebootInitiated' }
    if ($script:RebootPlanned) { return 'RebootPlanned' }
    if ($script:OverallResult -match '^(Deferred|Skipped|NoActive)') { return 'Skipped' }
    if (@($script:ActionHistory | Where-Object Level -eq 'ERROR').Count) { return 'Failed' }
    if (@($script:ActionHistory | Where-Object Level -eq 'WARNING').Count) { return 'SuccessWithWarnings' }
    return 'Success'
}

function Write-ExecutionTelemetry {
    param([switch]$Intent)
    try {
        $runEnd = Get-Date
        $warnings = @($script:ActionHistory | Where-Object Level -eq 'WARNING').Count
        $errors = @($script:ActionHistory | Where-Object Level -eq 'ERROR').Count
        $status = Get-ExecutionStatus
        $flags = @($script:CurrentFlags)
        $clear = @($script:ClearResults)
        $causeDetails = @($script:RebootCauseDetails)
        $previousUpdateContext = $script:PreviousUpdateContext

        $event = [ordered]@{
            EventType                   = 'maintenance.execution'
            Filesystem410                = $(if ($script:Filesystem) { ConvertTo-Json -InputObject $script:Filesystem -Compress -Depth 6 })
            InvocationMode               = $script:InvocationMode
            WindowsServicingOnly         = $script:ServicingScope
            DeepFreezeState              = $script:FreezeState
            DeepFreezeDetail             = $script:FreezeNote
            RebootPlanned                = $script:RebootPlanned
            ShutdownAttempted            = $script:ShutdownAttempted
            ShutdownExitCode             = $script:ShutdownExitCode
            RequestedStage               = $script:NextStage
            StateRollback                = $script:StateRollback
            RebootAssessmentComplete     = $script:AssessmentComplete
            RebootAssessmentErrors       = $script:AssessmentErrors
            WindowsUpdateRebootRequired  = $script:WuaPending
            ReportingErrors              = $script:ReportingErrors
            ManualVerification           = $script:ManualReport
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
            UpdateBootEvidence           = $script:UpdateBootEvidence
            RebootIssued                = $script:RebootIssued
            RebootReason                = $script:RebootReason
            RebootDelaySeconds          = $RebootDelaySeconds
            RebootVerified              = $script:RebootVerified
            PreviousBootTime            = $script:PreviousBootTime
            CurrentBoot                 = $script:BootSnapshot
            LoggedOnUsers               = @($script:LoggedOnUsers)
            LoggedOnUserCount           = @($script:LoggedOnUsers).Count
            PendingReboot                = $script:PendingNow
            PendingRebootReasonCount     = $(if ($script:AssessmentComplete -or $flags.Count) { $flags.Count })
            PendingRebootReasons        = @($flags | Select-Object -Property @('Name','Type','Path','ValueName','Details'))
            RebootCauseDetails           = $causeDetails
            FinalVerificationAfterThirdReboot = [bool]$script:FinalVerificationAfterThirdReboot
            PersistentAfterThirdReboot   = [bool]$script:PersistentAfterThirdReboot
            PreviousWindowsUpdateContext = $previousUpdateContext
            StartupResumeInvocation      = [bool]$StartupResume
            UnsafeFlagCleanupEnabled     = $false
            UnsafeFlagCleanupRequested   = [bool]$AllowUnsafeRebootFlagCleanup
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

        $saved = $false
        try {
            Save-JsonRecord -Path $script:LatestJsonPath -Record $event
            $saved = $true
        } catch {
            Add-ReportingError "Latest JSON write failed. $($_.Exception.Message)"
            $event.Status = Get-ExecutionStatus
            $event.ExitCode = $script:ExitCode
            $event.OverallResult = $script:OverallResult
            $event.FailureMessage = $script:FailureMessage
            $event.ReportingErrors = @($script:ReportingErrors)
        }
        $record = $event
        if ($Intent) {
            if ($script:ReportingErrors.Count) { return }
            $record = [ordered]@{
                EventType='maintenance.reboot_intent'; ComputerName=$script:ComputerName
                ScriptName=$script:ScriptName; ScriptVersion=$script:ScriptVersion
                Timestamp=$event.Timestamp; RunId=$script:RunId; Status='RebootPlanned'
                RebootDelaySeconds=$RebootDelaySeconds; RequestedStage=$script:NextStage
                RebootReason=$script:RebootReason; RebootIssued=$false
            }
        }
        try {
            $jsonCompact = ConvertTo-Json -InputObject $record -Depth 14 -Compress -ErrorAction Stop
            $written = Write-MaintenanceTelemetryLine -Path $script:TelemetryPath -JsonLine $jsonCompact -ErrorAction Stop
            if (($written -is [bool] -and -not $written) -or ($false -eq $written.Success)) { throw 'Framework reported a write failure.' }
        } catch {
            Add-ReportingError "NDJSON write failed. $($_.Exception.Message)"
            if ($saved) {
                $event.Status = Get-ExecutionStatus
                $event.ExitCode = $script:ExitCode
                $event.OverallResult = $script:OverallResult
                $event.FailureMessage = $script:FailureMessage
                $event.ReportingErrors = @($script:ReportingErrors)
                Save-JsonRecord -Path $script:LatestJsonPath -Record $event
            }
        }
    } catch { Add-ReportingError "Execution telemetry failed. $($_.Exception.Message)" }
}

function ConvertTo-YamlScalar {
    param(
        [AllowNull()]$Value
    )

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [datetime]) { $Value = $Value.ToString('o') }
    return (ConvertTo-Json -InputObject $Value -Compress -Depth 5 -ErrorAction Stop)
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

function Test-RegistryKeyExists {
    param([string]$Path)
    try { return (Test-Path -LiteralPath $Path -ErrorAction Stop) }
    catch {
        $script:AssessmentErrors += "Unable to check $Path. $($_.Exception.Message)"
        return $false
    }
}

function Get-RegistryValueSafe {
    param([string]$Path,[string]$Name,[switch]$OptionalKey)
    try {
        if ($OptionalKey -and -not (Test-Path -LiteralPath $Path -ErrorAction Stop)) { return $null }
        $key = Get-Item -LiteralPath $Path -ErrorAction Stop
        if (-not $key) { throw 'Required registry key unavailable.' }
        # A missing value on a readable key is a negative result, not a read failure.
        return $key.GetValue($Name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
    }
    catch {
        $script:AssessmentErrors += "Unable to read $Path\$Name. $($_.Exception.Message)"
        return $null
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
            'WindowsUpdateSystemInfo' {
                $likelySource = 'Windows Update Agent'
                $explanation = 'The Windows Update Agent reports a required restart.'
            }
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

function Get-WindowsServicingRebootFlags {
    return @(Get-PendingRebootFlags -ServicingOnly)
}

function Get-PendingRebootFlags {
    param([switch]$ServicingOnly)
    $script:AssessmentComplete = $false
    $script:AssessmentErrors = @()
    $script:PendingNow = $null
    $script:WuaPending = $null
    $flags = @()
    $wu = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update'
    $cbs = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing'
    $keys = [ordered]@{
        WindowsUpdateRebootRequired = "$wu\RebootRequired"
        CBSRebootPending = "$cbs\RebootPending"
        CBSRebootInProgress = "$cbs\RebootInProgress"
        CBSPackagesPending = "$cbs\PackagesPending"
    }
    if (-not $ServicingOnly) { $keys['WindowsUpdatePostRebootReporting'] = "$wu\PostRebootReporting" }
    foreach ($key in $keys.Keys) {
        if (Test-RegistryKeyExists -Path $keys[$key]) {
            $flags += New-FlagRecord -Name $key -Type 'RegistryKey' -Path $keys[$key] -Details "Registry indicator $key is present."
        }
    }

    if (-not $ServicingOnly) {
        $sm = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
        foreach ($name in 'PendingFileRenameOperations','PendingFileRenameOperations2') {
            $raw = @(Get-RegistryValueSafe -Path $sm -Name $name)
            $paths = @($raw | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            if ($paths.Count) {
                $flags += New-FlagRecord -Name $name -Type 'RegistryValue' -Path $sm -ValueName $name -Details ($paths -join ' | ')
            }
        }
        $updates = 'HKLM:\SOFTWARE\Microsoft\Updates'
        $value = Get-RegistryValueSafe -Path $updates -Name 'UpdateExeVolatile' -OptionalKey
        if ($null -ne $value) {
            $number = 0
            if (-not [int]::TryParse([string]$value,[ref]$number)) {
                $script:AssessmentErrors += 'UpdateExeVolatile is not a valid integer.'
            } elseif ($number -ne 0) {
                $flags += New-FlagRecord -Name 'UpdateExeVolatile' -Type 'RegistryValue' -Path $updates -ValueName 'UpdateExeVolatile' -Details "Value is $number"
            }
        }
    }

    try {
        $info = New-Object -ComObject Microsoft.Update.SystemInfo -ErrorAction Stop
        $pending = $info.RebootRequired
        if ($pending -isnot [bool]) { throw 'No Boolean reboot requirement returned.' }
        $script:WuaPending = $pending
        if ($pending -and -not @($flags | Where-Object Name -eq 'WindowsUpdateRebootRequired').Count) {
            $flags += New-FlagRecord -Name 'WindowsUpdateSystemInfo' -Type 'COM' -Path 'Microsoft.Update.SystemInfo' -ValueName 'RebootRequired' -Details 'Windows Update Agent requires a restart.'
        }
    } catch { $script:AssessmentErrors += "Windows Update Agent restart check failed. $($_.Exception.Message)" }

    $script:AssessmentComplete = ($script:AssessmentErrors.Count -eq 0)
    $script:CurrentFlags = @($flags)
    $script:RebootCauseDetails = @(Get-RebootCauseDetails -Flags $flags)
    if ($script:UpdateBootEvidence) { $script:UpdateBootEvidence.PendingNow = $script:WuaPending }
    if ($flags.Count) { $script:PendingNow = $true }
    elseif ($script:AssessmentComplete) { $script:PendingNow = $false }
    if (-not $script:AssessmentComplete) {
        throw ('Restart assessment incomplete. ' + ($script:AssessmentErrors -join ' | '))
    }
    return $flags
}

function Read-RebootAssessment {
    if ($script:ServicingScope) { $flags = @(Get-WindowsServicingRebootFlags) }
    else { $flags = @(Get-PendingRebootFlags) }
    foreach ($flag in $flags) { Write-Status "Reboot indicator $($flag.Name) | $($flag.Details)" 'INFO' }
    if (-not $flags.Count) { Write-Status 'No pending restart indicators in the selected scope.' 'INFO' }
    return $flags
}

function New-DefaultState {
    [pscustomobject]@{Stage=0; FirstSeen=$null; LastRun=$null; LastBootTime=$null; LastFlags=@(); WindowsServicingOnly=$false; RebootDelaySeconds=0}
}

function ConvertTo-StateObject {
    param($InputObject)
    if ($null -eq $InputObject -or $InputObject -is [array] -or [string]$InputObject.Stage -notmatch '^[0-3]$') {
        throw 'Saved reboot stage is missing or invalid.'
    }
    $stage = [int]$InputObject.Stage
    if ($stage -eq 0) { return New-DefaultState }
    if ($InputObject.ComputerName -and $InputObject.ComputerName -ne $script:ComputerName) { throw 'Reboot state belongs to another computer.' }
    if ($null -ne $InputObject.WindowsServicingOnly -and $InputObject.WindowsServicingOnly -isnot [bool]) { throw 'Invalid saved servicing scope.' }
    $boot = ConvertTo-BootUtc $InputObject.LastBootTime
    $started = ConvertTo-BootUtc $InputObject.FirstSeen
    $last = ConvertTo-BootUtc $InputObject.LastRun
    if ($boot.Year -lt 2000 -or $last -lt $started -or $last -gt (Get-Date).ToUniversalTime().AddMinutes(1) -or $boot -gt $last.AddMinutes(1)) {
        throw 'The saved cycle has inconsistent boot or run times.'
    }
    $delay = [int]$InputObject.RebootDelaySeconds
    if ($delay -lt 0 -or $delay -gt 86400) { throw 'Invalid saved countdown.' }
    [pscustomobject]@{
        Stage=$stage; FirstSeen=$started.ToString('o'); LastRun=$last.ToString('o')
        LastBootTime=$boot.ToString('o'); LastFlags=@($InputObject.LastFlags)
        WindowsServicingOnly=[bool]$InputObject.WindowsServicingOnly
        RebootDelaySeconds=$delay; RequestId=[string]$InputObject.RequestId
    }
}

function Get-State {
    if (-not (Test-Path -LiteralPath $script:StateFilePath -ErrorAction Stop)) { return New-DefaultState }
    $raw = Get-Content -LiteralPath $script:StateFilePath -Raw -Encoding UTF8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($raw)) { throw 'Empty reboot state. Review it before starting a new cycle.' }
    $text = $raw.Trim()
    if ($text -match '^"Stage"\s*:' -and $text.EndsWith('}')) {
        $text = '{' + $text
        $script:StateRecovered = $true
        Write-Status 'Recovered the missing opening brace of the legacy state in memory. Validating all fields.' 'WARN'
    }
    if (-not $text.StartsWith('{')) { throw 'Expected an object in the reboot state file.' }
    try { return ConvertTo-StateObject (ConvertFrom-Json -InputObject $text -ErrorAction Stop) }
    catch { throw "Reboot state cannot be trusted. Original retained. $($_.Exception.Message)" }
}

function Reset-State {
    if ($FinalVerification) { throw 'Final verification cannot change the stored stage.' }
    if (Test-Path -LiteralPath $script:StateFilePath -ErrorAction Stop) {
        Remove-Item -LiteralPath $script:StateFilePath -Force -ErrorAction Stop
        if (Test-Path -LiteralPath $script:StateFilePath -ErrorAction Stop) { throw 'Reboot state could not be removed.' }
        Write-Status 'Closed the completed staged reboot cycle.' 'OK'
    }
}

function Save-State {
    param([ValidateRange(1,3)][int]$Stage,$FirstSeen)
    if ($FinalVerification -or $ManualResume -or $Force) { throw 'This mode cannot advance scheduled state.' }
    $record = [ordered]@{
        Stage=$Stage; FirstSeen=$FirstSeen; LastRun=(Get-Date).ToUniversalTime().ToString('o')
        LastBootTime=$script:BootSnapshot.LastBootTime; LastFlags=@($script:CurrentFlags)
        WindowsServicingOnly=$script:ServicingScope; RebootDelaySeconds=$RebootDelaySeconds
        ComputerName=$script:ComputerName; RequestId=$script:RunId
    }
    $null = ConvertTo-StateObject ([pscustomobject]$record)
    Save-JsonRecord -Path $script:StateFilePath -Record $record
    $check = Get-State
    if ($check.Stage -ne $Stage -or $check.RequestId -ne $script:RunId -or
        (ConvertTo-BootUtc $check.LastBootTime) -ne (ConvertTo-BootUtc $record.LastBootTime)) {
        throw 'The proposed restart stage failed verification.'
    }
}

function Undo-RebootPreparation {
    param([string]$Path,[AllowNull()]$PriorText)
    # Only undo this request. Never discard a newer state record or an accepted restart.
    if ($script:RebootIssued) { return }
    if (-not (Test-Path -LiteralPath $Path -ErrorAction Stop)) {
        if ($PriorText) { throw 'The previous stage was lost during preparation.' }
        return
    }
    $current = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
    if ($current -ceq $PriorText) { return }
    $obj = ConvertFrom-Json -InputObject $current -ErrorAction Stop
    if ($obj.RequestId -ne $script:RunId) { throw 'Reboot state changed independently. Leaving it untouched.' }
    if ($PriorText) { Write-AtomicText -Path $Path -Text $PriorText }
    else { Remove-Item -LiteralPath $Path -Force -ErrorAction Stop }
    $script:StateRollback = 'Restored'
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
        $lines.Add("invocation_mode: $(ConvertTo-YamlScalar $script:InvocationMode)")
        $lines.Add("deep_freeze_state: $(ConvertTo-YamlScalar $script:FreezeState)")
        $lines.Add("pending_reboot: $(ConvertTo-YamlScalar $script:PendingNow)")
        $lines.Add("assessment_complete: $(ConvertTo-YamlScalar $script:AssessmentComplete)")
        $lines.Add("reboot_verified: $(ConvertTo-YamlScalar $script:RebootVerified)")
        $lines.Add("reboot_planned: $(ConvertTo-YamlScalar $script:RebootPlanned)")
        $lines.Add("shutdown_exit_code: $(ConvertTo-YamlScalar $script:ShutdownExitCode)")
        $lines.Add("requested_stage: $(ConvertTo-YamlScalar $script:NextStage)")
        $lines.Add("servicing_only: $(ConvertTo-YamlScalar $script:ServicingScope)")
        $lines.Add("state_rollback: $(ConvertTo-YamlScalar $script:StateRollback)")
        $lines.Add("reporting_errors: $(ConvertTo-YamlScalar $script:ReportingErrors)")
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

        Write-AtomicText -Path $script:YamlLogPath -Text (($lines -join [Environment]::NewLine) + [Environment]::NewLine)
    } catch { Add-ReportingError "YAML write failed. $($_.Exception.Message)" }
}

function Test-SundayRebootAllowed {
    param([datetime]$Now = (Get-Date), [int]$DelaySeconds = 0)
    if ($ManualResume -or $FinalVerification) { return $false }
    if ($Force) { return $true }
    $finish = $Now.AddSeconds($DelaySeconds)
    return ($Now.DayOfWeek -eq [DayOfWeek]::Sunday -and
        $Now.TimeOfDay -ge [timespan]'01:00:00' -and
        $finish.Date -eq $Now.Date -and $finish.TimeOfDay -lt [timespan]'20:45:00')
}

function Set-OutsideWindow {
    $script:OverallResult = 'DeferredOutsideSunday'
    $script:ExitCode = 0
    Write-Status 'Sunday maintenance window closed or the countdown would reach the 20:45 cutoff. No reboot requested.' 'WARN'
}

function Invoke-ForcedReboot {
    param([Parameter(Mandatory)][string]$Reason,[int]$Stage=0,$FirstSeen)
    if ($FinalVerification -or $ManualResume) { throw 'Verification modes cannot request a restart.' }
    if (-not $script:AssessmentComplete -or -not $script:BootSnapshot.LastBootTime) { throw 'A complete assessment and valid boot timestamp are required.' }
    if ((-not $Force -or $script:ServicingScope) -and -not $script:PendingNow) { throw 'There is no pending work in this restart scope.' }
    if (-not $Force -and ($Stage -lt 1 -or $Stage -gt 3)) { throw 'Only scheduled stages 1 through 3 may request a reboot.' }
    if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Set-OutsideWindow; return }
    Assert-RebootTargetThawed
    $path = if ($Force) { $script:ManualPath } else { $script:StateFilePath }
    $prior = $null
    if (Test-Path -LiteralPath $path -ErrorAction Stop) {
        if ($Force) { throw 'Manual verification is already pending. Another restart is blocked.' }
        $prior = Get-Content -LiteralPath $path -Raw -Encoding UTF8 -ErrorAction Stop
    }
    $script:RebootReason = $Reason
    $script:RebootPlanned = $true
    $taskCreated = $false
    try {
        if ($Force) {
            Register-ManualVerification
            $taskCreated = $true
            $script:ManualReport.Status = 'RebootPlanned'
            Save-ManualReport
        } else {
            $script:NextStage = $Stage
            Save-State -Stage $Stage -FirstSeen $FirstSeen
        }
        Write-Status "Preparing a restart with a $RebootDelaySeconds second countdown. $Reason" 'WARN'
        Complete-TextLogPublication -Reason 'Restart preparation. Awaiting Windows acceptance'
        Write-YamlLog
        Write-ExecutionTelemetry -Intent
        if ($script:ReportingErrors.Count) { throw 'Cannot confirm required reports. Restart withheld.' }

        # Recheck after all slow logging, state, scheduling and Deep Freeze calls.
        $saved = Get-Content -LiteralPath $path -Encoding UTF8 -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($saved.RequestId -ne $script:RunId) { throw 'The saved restart request changed before handoff.' }
        if ($Force) {
            if ($saved.SchemaVersion -ne 3 -or (ConvertTo-BootUtc $saved.LastBoot) -ne (ConvertTo-BootUtc $script:BootSnapshot.LastBootTime)) {
                throw 'Manual boot marker could not be verified.'
            }
        } elseif ($saved.Stage -ne $Stage) { throw 'Restart stage changed before handoff.' }

        if (-not $Force -or $script:ServicingScope) {
            # A service may have completed its work while the logs were being saved.
            $null = Read-RebootAssessment
            if (-not $script:PendingNow) {
                $script:OverallResult = 'RebootNoLongerRequired'
                if ($script:ManualReport) {
                    Update-ManualAssessment
                    $script:ManualReport.Status = 'NoServicingRebootRequired'
                }
                Write-Status 'The restart indicators cleared before handoff. Canceling the provisional stage.' 'INFO'
                return
            }
        }
        Assert-RebootTargetThawed
        if (-not (Test-SundayRebootAllowed -DelaySeconds $RebootDelaySeconds)) { Set-OutsideWindow; return }
        $script:ShutdownAttempted = $true
        & "$env:WINDIR\System32\shutdown.exe" /r /f /t $RebootDelaySeconds /c $Reason | Out-Null
        $script:ShutdownExitCode = $LASTEXITCODE
        if ($null -eq $script:ShutdownExitCode -or $script:ShutdownExitCode -ne 0) {
            throw "shutdown.exe returned exit code $($script:ShutdownExitCode)."
        }
        $script:RebootIssued = $true
        $script:ExitCode = 3010
        if ($Force) {
            $script:ManualReport.Status = 'RebootRequested'
            $script:ManualReport.RebootsRequested = 1
            $script:OverallResult = 'ManualRepairSingleRebootRequested'
        } else {
            $script:OverallResult = @('','PendingFlagsInitialReboot','SecondPassRebootIssued','ThirdRebootIssued')[$Stage]
        }
        Write-Status "Windows accepted the restart request. Countdown $RebootDelaySeconds seconds." 'OK'
    }
    finally {
        $script:RebootPlanned = $false
        if (-not $script:RebootIssued) {
            $taskError = $null
            if ($taskCreated) {
                try { Remove-ManualVerificationTask }
                catch { $taskError = $_.Exception.Message }
            }
            try {
                Undo-RebootPreparation -Path $path -PriorText $prior
                if ($taskError) { throw "Verification task cleanup failed. $taskError" }
            }
            catch {
                $script:StateRollback = 'Failed'
                Write-Status "Restart rollback failed. $($_.Exception.Message)" 'ERROR'
                throw
            }
        }
    }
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
        $services = @(Get-CimInstance -ClassName Win32_Service -OperationTimeoutSec 15 -ErrorAction Stop)
        if (-not $services.Count) { throw 'Service inventory returned no records.' }
        foreach ($service in $services) {
            if ($service.Name -in 'DFServ','DeepFrz' -or $service.DisplayName -match 'Deep\s*Freeze') {
                $full=$true
                $reason="Deep Freeze service $($service.Name) found without a usable DFC status"
            }
        }
        if ($found) {return 'Unknown'}
        if ($full) {$script:FreezeNote=$reason;return 'Unknown'}
        $script:FreezeNote='No DFC or Deep Freeze protection markers detected'
        return 'NotInstalled'
    } catch {$script:FreezeNote=$_.Exception.Message;return 'Unknown'}
}
function Assert-RebootTargetThawed {
    $script:FreezeState = Get-CCFreeze41
    if ($script:FreezeState -notin 'Thawed','NotInstalled') {
        throw "Deep Freeze $script:FreezeState ($script:FreezeNote)."
    }
}

function Test-ManualCloseoutControls {
    $inventory = @(Get-CimInstance -ClassName Win32_Service -OperationTimeoutSec 15 -ErrorAction Stop)
    foreach ($name in 'wuauserv','BITS','UsoSvc') {
        $row = @($inventory | Where-Object Name -eq $name)
        if ($row.Count -ne 1 -or $row[0].StartMode -ne 'Disabled' -or $row[0].State -ne 'Stopped') {
            throw "Cannot verify $name as stopped and disabled."
        }
    }
    # Query the whole folder. A missing optional Reboot task is distinct from denied access.
    $tasks = @(Get-ScheduledTask -TaskPath '\Microsoft\Windows\UpdateOrchestrator\' -ErrorAction Stop)
    foreach ($task in $tasks) {
        if ($task.TaskName -eq 'Reboot' -and ($task.State -ne 'Disabled' -or $task.Settings.Enabled -eq $true)) {
            throw 'The Update Orchestrator Reboot task is not confirmed disabled.'
        }
    }
}

function Invoke-ManualBackgroundCloseoutPass {
    $closeout = Join-Path $PSScriptRoot '09_Disable_Windows_Update_Services.ps1'
    if (-not (Test-Path -LiteralPath $closeout -PathType Leaf -ErrorAction Stop)) { throw "Missing Script 09 at $closeout." }
    $argsText = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $closeout
    $child = Start-Process -FilePath "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $argsText -PassThru -WindowStyle Hidden -ErrorAction Stop
    try {
        $null = $child.Handle
        if (-not $child.WaitForExit(180000)) {
            try { if (-not $child.HasExited) { $child.Kill() } } catch { Write-Status 'The Script 09 child process could not be stopped.' 'WARN' }
            if (-not $child.WaitForExit(10000)) {
                $script:CloseoutStillRunning = $true
                throw 'The Script 09 child is still running. Further retries and the restart are blocked.'
            }
            throw 'Script 09 exceeded three minutes.'
        }
        $child.Refresh()
        $exitCode = $child.ExitCode
        if ($null -eq $exitCode -or $exitCode -ne 0) { throw "Script 09 closeout exit code $exitCode. Inspect its log." }
    } finally { $child.Dispose() }
    Test-ManualCloseoutControls
}

function Close-ManualBackgroundUpdates {
    $script:CloseoutStillRunning = $false
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Assert-RebootTargetThawed
        try {
            Write-Status "Script 09 closeout attempt $attempt of 3." 'INFO'
            Invoke-ManualBackgroundCloseoutPass
            $script:ManualReport.BackgroundCloseoutStatus = 'Verified'
            $script:ManualReport.BackgroundCloseoutFailure = $null
            Write-Status 'Background update closeout verified.' 'OK'
            return
        }
        catch {
            $script:ManualReport.BackgroundCloseoutFailure = $_.Exception.Message
            $script:ManualReport.BackgroundCloseoutStatus = 'Failed'
            Write-Status "Closeout attempt $attempt failed. $($_.Exception.Message)" 'WARN'
            if ($script:CloseoutStillRunning -or $attempt -eq 3) { throw }
            # Script 09 owns service controls. Do not force-stop its dependencies here.
            Start-Sleep -Seconds 10
        }
    }
}

function Get-ManualVerificationTask {
    $tasks = @(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop | Where-Object TaskName -eq $script:ManualTaskName)
    if ($tasks.Count -gt 1) { throw 'Ambiguous manual verification task registration.' }
    if ($tasks.Count) {
        $actions = @($tasks[0].Actions)
        if ($actions.Count -ne 1 -or $actions[0].Arguments -notmatch '(?i)(?:^|\s)-ManualResume(?:\s|$)' -or
            $actions[0].Arguments -notmatch '(?i)07_Force_Reboot_Install_Updates(?:\(\d+\))?\.ps1') {
            throw 'Unexpected task action. Existing task left untouched.'
        }
        return $tasks[0]
    }
}

function Remove-ManualVerificationTask {
    if (Get-ManualVerificationTask) {
        Unregister-ScheduledTask -TaskPath '\' -TaskName $script:ManualTaskName -Confirm:$false -ErrorAction Stop
        if (Get-ManualVerificationTask) { throw 'The manual verification task is still registered.' }
    }
}

function Register-ManualVerification {
    if (Get-ManualVerificationTask) { throw 'An earlier manual verification task already exists.' }
    if ($PSCommandPath -match '["\r\n]' -or $LogDirectory -match '["\r\n]' -or $StateDirectory -match '["\r\n]') {
        throw 'Invalid verification task path.'
    }
    $marker = [ordered]@{
        SchemaVersion=3; LastBoot=$script:BootSnapshot.LastBootTime; Started=(Get-Date).ToUniversalTime().ToString('o')
        ComputerName=$script:ComputerName; RequestId=$script:RunId; RebootsRequested=1
        WindowsServicingOnly=$script:ServicingScope
    }
    Save-JsonRecord -Path $script:ManualPath -Record $marker
    $argsText = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -ManualResume -LogDirectory "{1}" -StateDirectory "{2}" -StateFileName "{3}" -StartupSettlingSeconds {4}' -f
        $PSCommandPath,$LogDirectory.TrimEnd('\'),$StateDirectory.TrimEnd('\'),$StateFileName,$StartupSettlingSeconds
    $exe = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
    $action = New-ScheduledTaskAction -Execute $exe -Argument $argsText
    $trigger = New-ScheduledTaskTrigger -AtStartup
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $limit = 15 + [int][Math]::Ceiling($StartupSettlingSeconds / 60.0)
    $settings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes $limit) -MultipleInstances IgnoreNew
    $task = @{
        TaskName=$script:ManualTaskName; TaskPath='\'; Action=$action; Trigger=$trigger
        Principal=$principal; Settings=$settings; ErrorAction='Stop'
    }
    Register-ScheduledTask @task | Out-Null
    try {
        $actual = Get-ManualVerificationTask
        if (-not $actual -or $actual.State -eq 'Disabled' -or $actual.Settings.Enabled -eq $false -or
            $actual.Actions[0].Execute -ne $exe -or $actual.Actions[0].Arguments -cne $argsText) {
            throw 'The one-time verification task was not registered as requested.'
        }
    } catch {
        Remove-ManualVerificationTask
        throw
    }
}

function Save-ManualReport {
    $script:ManualReport.Timestamp = (Get-Date).ToString('o')
    Save-JsonRecord -Path $script:ManualReportPath -Record $script:ManualReport
}

function Update-ManualAssessment {
    $script:ManualReport.PendingReboot = $script:PendingNow
    $script:ManualReport.WindowsUpdateRebootRequired = $script:WuaPending
    $script:ManualReport.RebootReasons = @($script:CurrentFlags | Select-Object Name,Details)
    $script:ManualReport.WindowsServicingOnly = $script:ServicingScope
    $script:ManualReport.AssessmentComplete = $script:AssessmentComplete
    $script:ManualReport.AssessmentErrors = @($script:AssessmentErrors)
}

function Invoke-ManualUpdateRebootCycle {
    $script:CloseoutStillRunning = $false
    $report = [ordered]@{
        ComputerName=$script:ComputerName; ScriptVersion=$script:ScriptVersion; RunId=$script:RunId
        Timestamp=(Get-Date).ToString('o'); Status='Running'; ReadyForManualFreeze=$false
        PendingReboot=$null; RebootReasons=@(); WindowsUpdateRebootRequired=$null
        RebootsRequested=0; UpdatePasses=0; DownloadsRequested=$false
        RebootVerified=$false; FailureMessage=$null; WindowsServicingOnly=$script:ServicingScope
        BackgroundCloseoutStatus='NotRun'; BackgroundCloseoutFailure=$null
        BackgroundCloseoutDeferredUntilStartup=$false; AssessmentComplete=$false; AssessmentErrors=@()
    }
    $script:ManualReport = $report
    Save-ManualReport
    $active = Test-Path -LiteralPath $script:ManualPath -ErrorAction Stop
    if ($ManualResume) {
        if (-not $active) {
            Remove-ManualVerificationTask
            $report.Status = 'NoActiveTransaction'
            $script:OverallResult = 'NoActiveTransaction'
            return
        }
        $manual = Get-Content -LiteralPath $script:ManualPath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($manual.SchemaVersion -ne 3 -or $manual.RebootsRequested -ne 1 -or
            ($manual.ComputerName -and $manual.ComputerName -ne $script:ComputerName) -or
            ($null -ne $manual.WindowsServicingOnly -and $manual.WindowsServicingOnly -isnot [bool])) {
            throw 'Invalid or foreign manual transaction. It cannot authorize a restart or verify readiness.'
        }
        $script:ServicingScope = [bool]$manual.WindowsServicingOnly
        $script:PreviousBootTime = $manual.LastBoot
        $old = ConvertTo-BootUtc $manual.LastBoot
        $started = ConvertTo-BootUtc $manual.Started
        $boot = ConvertTo-BootUtc $script:BootSnapshot.LastBootTime
        if ($old.Year -lt 2000 -or $old -gt $started -or $boot -le $old -or $boot -le $started) {
            throw 'A later boot was not verified. Leaving the startup verification armed. No new reboot requested.'
        }
        $report.RebootsRequested = 1
        $report.RebootVerified = $true
        $script:RebootVerified = $true
        # Consume exactly once, only after a verified boot. No branch here schedules another restart.
        Remove-ManualVerificationTask
        Remove-Item -LiteralPath $script:ManualPath -Force -ErrorAction Stop
        Assert-RebootTargetThawed
        if ($StartupSettlingSeconds -gt 0) {
            Write-Status "Waiting $StartupSettlingSeconds seconds before manual verification." 'INFO'
            Start-Sleep -Seconds $StartupSettlingSeconds
        }
        Assert-RebootTargetThawed
        if ($script:ServicingScope) {
            $report.BackgroundCloseoutStatus = 'OwnedByScript15'
        } else { Close-ManualBackgroundUpdates }
        $null = Read-RebootAssessment
        Update-ManualAssessment
        if ($script:PendingNow) { throw 'Restart indicators remain after the one authorized restart. No further reboot requested.' }
        if ($script:ServicingScope) {
            $report.Status = 'ServicingRestartVerified'
            $script:OverallResult = $report.Status
            Write-Status 'Windows servicing restart verified. Script 15 retains final freeze readiness checks.' 'OK'
            return
        }
        $script:Filesystem = Get-CCFilesystem410
        $report['Filesystem410'] = $script:Filesystem
        if ($script:Filesystem.State -ne 'Clear') { throw "File system needs review before freezing. $($script:Filesystem.Reason)" }
        Test-ManualCloseoutControls
        Assert-RebootTargetThawed
        $report.Status = 'ReadyForManualFreeze'
        $report.ReadyForManualFreeze = $true
        $script:OverallResult = 'ManualRepairReadyForManualFreeze'
        Write-Status 'Later boot, background controls, pending restart checks and file system verified.' 'OK'
        return
    }

    if ($active -or (Get-ManualVerificationTask)) { throw 'A manual verification is already pending. No duplicate restart requested.' }
    if (Test-Script06RestartPending) { throw 'Script 06 already has a restart countdown on this boot.' }
    if (Test-Path -LiteralPath $script:StateFilePath -ErrorAction Stop) {
        $saved = Get-State
        if ($saved.Stage -gt 0) { throw 'A scheduled reboot cycle is still active. Manual repair will not overwrite it.' }
    }
    Assert-RebootTargetThawed
    if ($script:ServicingScope) {
        $report.BackgroundCloseoutStatus = 'OwnedByScript15'
    } else {
        try { Close-ManualBackgroundUpdates }
        catch {
            if ($script:CloseoutStillRunning) { throw }
            Assert-RebootTargetThawed
            $report.BackgroundCloseoutStatus = 'DeferredUntilStartup'
            $report.BackgroundCloseoutDeferredUntilStartup = $true
            $report.BackgroundCloseoutFailure = $_.Exception.Message
            Write-Status 'Manual closeout could not finish before reboot. Startup must verify Script 09 before freeze readiness.' 'WARN'
        }
    }
    $null = Read-RebootAssessment
    Update-ManualAssessment
    if ($script:ServicingScope -and -not $script:PendingNow) {
        $report.Status = 'NoServicingRebootRequired'
        $script:OverallResult = $report.Status
        return
    }
    # Standalone -Force retains the original explicit single-restart behavior.
    Invoke-ForcedReboot -Reason 'Manual one-reboot repair. Verify once on the next Windows boot.'
}

function Set-UnresolvedResult {
    param([string]$Result,[string]$Message)
    $script:OverallResult = $Result
    $script:FailureMessage = $Message
    $script:ExitCode = 2
    Write-Status $Message 'ERROR'
}

function Invoke-ScheduledRebootCycle {
    if (-not $FinalVerification) {
        if (-not (Test-SundayRebootAllowed)) { Set-OutsideWindow; return }
        try { Assert-RebootTargetThawed }
        catch {
            $script:OverallResult = 'DeferredFrozenOrUnknown'
            Write-Status $_.Exception.Message 'WARN'
            return
        }
    } else { $script:FreezeState = Get-CCFreeze41 }
    $state = Get-State
    $stage = $state.Stage
    $script:CurrentStage = $stage
    if ($StartupResume -and $stage -eq 0) {
        $script:OverallResult = 'NoActiveCycle'
        Write-Status 'Startup cannot open a new cycle.' 'INFO'
        return
    }
    if (-not $FinalVerification -and (Test-Path -LiteralPath $script:ManualPath -ErrorAction Stop)) {
        $script:OverallResult = 'DeferredManualVerificationPending'
        Write-Status 'An explicit manual restart is awaiting verification. No scheduled restart will be added.' 'WARN'
        return
    }
    $now = Get-Date
    $first = $now.ToUniversalTime().ToString('o')
    $retryStage = $false
    if ($stage -gt 0) {
        $script:PreviousBootTime = $state.LastBootTime
        $boot = ConvertTo-BootUtc $script:BootSnapshot.LastBootTime
        $prior = ConvertTo-BootUtc $state.LastBootTime
        $last = ConvertTo-BootUtc $state.LastRun
        $first = $state.FirstSeen
        $script:RebootVerified = ($boot -gt $prior -and $boot -gt $last)
        $sameWindow = ($last.ToLocalTime().Date -eq $now.Date)
        if (-not $sameWindow -and -not $FinalVerification) {
            if ($StartupResume) {
                $script:OverallResult = 'DeferredPriorWindow'
                Write-Status 'Startup will not resume a reboot sequence from an earlier maintenance window.' 'WARN'
                return
            }
            # Only a fresh, authorized Sunday pass can open a new maintenance cycle.
            $stage = 0
            $first = $now.ToUniversalTime().ToString('o')
            $script:StateRecovered = $true
            $script:RebootVerified = $false
            $script:CurrentStage = 0
            Write-Status 'A prior maintenance window ended. Evaluating the new scheduled pass from stage zero.' 'WARN'
        } else {
            # A standalone final check covers every indicator unless its caller limits it.
            if (-not $FinalVerification) {
                $script:ServicingScope = [bool]($WindowsServicingOnly -or $state.WindowsServicingOnly)
            }
            if (-not $script:RebootVerified) {
                $age = ($now.ToUniversalTime() - $last).TotalSeconds
                $script:AbandonedCycleAgeMinutes = [math]::Round($age / 60,2)
                $earliest = [math]::Max([double]($AbandonedCycleMinutes * 60),[double]($state.RebootDelaySeconds + 60))
                if ($StartupResume -or $FinalVerification -or $age -lt $earliest -or $boot -ne $prior) {
                    $null = Read-RebootAssessment
                    Set-UnresolvedResult "Stage$($stage)RebootNotVerified" "Stage $stage requires a newer Windows boot. The stage has not advanced."
                    return
                }
                $retryStage = $true
                $script:StateRecovered = $true
                $script:AbandonedCycleRecovered = $true
                Write-Status "The stage $stage countdown expired without a new boot. Only the same stage may be retried." 'WARN'
            }
        }
    }

    $flags = @(Read-RebootAssessment)
    if ($stage -eq 3 -and $script:RebootVerified) {
        $script:FinalVerificationAfterThirdReboot = $true
        $script:PersistentAfterThirdReboot = ($flags.Count -gt 0)
    }
    if ($FinalVerification) {
        if (Test-Path -LiteralPath $script:ManualPath -ErrorAction Stop) {
            Set-UnresolvedResult 'FinalVerificationManualPending' 'Manual restart verification is still outstanding. Its task and state are unchanged.'
        } elseif (Test-Script06RestartPending) {
            Set-UnresolvedResult 'FinalVerificationCountdownPending' 'Script 06 already recorded a restart countdown. Await the next boot.'
        } elseif ($flags.Count) {
            Set-UnresolvedResult 'FinalVerificationPending' 'Restart indicators remain. Verification did not request a restart or change state.'
        } else {
            $script:OverallResult = 'FinalVerificationClean'
            Write-Status 'No reboot required in the assessed scope. Verification made no changes.' 'OK'
        }
        return
    }

    if (Test-Script06RestartPending) {
        $script:OverallResult = 'DeferredScript06Restart'
        Write-Status 'Script 06 already recorded a restart countdown. No duplicate request.' 'WARN'
        return
    }
    if (-not $flags.Count) {
        if ($stage -gt 0 -and $WindowsServicingOnly -and -not $state.WindowsServicingOnly) {
            $script:OverallResult = 'NoServicingRebootRequired'
            Write-Status 'A servicing-only check cannot clear a wider reboot cycle.' 'INFO'
            return
        }
        if (-not (Test-SundayRebootAllowed)) { Set-OutsideWindow; return }
        Assert-RebootTargetThawed
        if (-not (Test-SundayRebootAllowed)) { Set-OutsideWindow; return }
        Reset-State
        $script:OverallResult = @('NoRebootRequired','SecondPassNoFlags','ThirdPassNoFlags','ThirdRebootVerifiedClean')[$stage]
        if ($retryStage) { $script:OverallResult = 'AbandonedCycleNoFlags' }
        return
    }
    if ($script:PersistentAfterThirdReboot) {
        foreach ($cause in $script:RebootCauseDetails) {
            Write-Status "Persistent indicator $($cause.FlagName). $($cause.LikelySource). $($cause.Explanation)" 'WARN'
        }
        # Keep the completed third stage, so another closeout this Sunday cannot reopen it.
        Set-UnresolvedResult 'PersistentFlagsAfterThirdReboot' 'Restart indicators remain after three verified restarts. Flags retained for review. No fourth restart.'
        return
    }
    $next = if ($retryStage) { $stage } else { $stage + 1 }
    Invoke-ForcedReboot -Reason "Pending maintenance restart indicators. Stage $next of 3." -Stage $next -FirstSeen $first
}

function Invoke-RebootEvaluation {
    if (-not ($FinalVerification -or $Force -or $ManualResume) -and -not (Test-SundayRebootAllowed)) {
        Set-OutsideWindow
        return
    }
    if ($StartupResume -and $StartupSettlingSeconds -gt 0) {
        Write-Status "Waiting $StartupSettlingSeconds seconds after startup for servicing to settle." 'INFO'
        Start-Sleep -Seconds $StartupSettlingSeconds
        if (-not (Test-SundayRebootAllowed)) { Set-OutsideWindow; return }
    }
    if ($AllowUnsafeRebootFlagCleanup) {
        Write-Status 'The legacy cleanup switch is diagnostic only. Servicing processes and pending Windows registry entries will be left intact.' 'WARN'
    }
    $script:BootSnapshot = Get-BootSnapshot
    if (-not $script:BootSnapshot.LastBootTime) { throw 'Cannot verify the Windows boot time. No reboot requested.' }
    $script:LoggedOnUsers = @(Get-LoggedOnUserSnapshot)
    $script:UpdateSnapshot = Get-WindowsUpdateSnapshot
    $script:Filesystem = Get-CCFilesystem410
    $script:PreviousUpdateContext = Get-PreviousWindowsUpdateContext
    $script:UpdateBootEvidence = Get-UpdateBootEvidence
    if ($Force -or $ManualResume) { Invoke-ManualUpdateRebootCycle }
    else { Invoke-ScheduledRebootCycle }
}

function Complete-RebootRun {
    if ($script:ManualReport) {
        Update-ManualAssessment
        if ($script:ExitCode -notin 0,3010 -and -not $script:RebootIssued) {
            $script:ManualReport.ReadyForManualFreeze = $false
            $script:ManualReport.Status = 'NeedsAttention'
            $script:ManualReport.FailureMessage = $script:FailureMessage
        }
        try { Save-ManualReport }
        catch { Add-ReportingError "Manual report failed. $($_.Exception.Message)" }
    }
    Complete-TextLogPublication -Reason 'Script 07 completed'
    if ($script:YamlLogPath) { Write-YamlLog }
    Write-ExecutionTelemetry
    if ($script:ReportingErrors.Count) {
        if ($script:ManualReport -and -not $script:RebootIssued) {
            $script:ManualReport.ReadyForManualFreeze = $false
            $script:ManualReport.Status = 'NeedsAttention'
            $script:ManualReport.FailureMessage = $script:FailureMessage
            try { Save-ManualReport }
            catch { Write-Warning 'Manual readiness report could not be updated. Check local reporting failures.' }
        }
        if ($script:YamlLogPath) { Write-YamlLog }
    }
    Write-Host "Script 07 finished. Result=$script:OverallResult ExitCode=$script:ExitCode RebootIssued=$script:RebootIssued"
}

# Main
if (-not (Test-IsAdministrator) -or -not [Environment]::Is64BitProcess) {
    Write-Error 'Run Script 07 in 64-bit Windows PowerShell as Administrator or SYSTEM.' -ErrorAction Continue
    exit 1
}

try {
    # Lock before opening, archiving or writing any run files. A second instance
    # must not overwrite the active owner's latest report or consume its state.
    if (-not (Initialize-SingleInstanceLock)) {
        Write-Warning 'Script 07 is already running. No state, reports or scheduled tasks were changed.'
        exit 0
    }
    if ($StartupResume -and -not (Test-Path -LiteralPath $script:StateFilePath -ErrorAction Stop)) {
        Write-Host 'Startup resume found no active scheduled reboot cycle. No action taken.'
        exit 0
    }

    $initialized = $false
    try {
        $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
        Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
        if ([version](Get-MaintenanceFrameworkVersion) -lt [version]'2.4.0') {
            throw 'Script 07 requires Maintenance.Framework.psm1 version 2.4.0 or newer.'
        }
        $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory -ErrorAction Stop
        Initialize-Paths
        $initialized = $true
        Write-Status "Starting $script:ScriptName version $script:ScriptVersion. Mode=$script:InvocationMode RunId=$script:RunId" 'INFO'
        Write-Status "Completed log destination $script:PublishedLogPath" 'INFO'
        Invoke-RebootEvaluation
    }
    catch {
        $script:FailureMessage = $_.Exception.Message
        if (-not $script:RebootIssued) {
            if ($script:ReportingErrors.Count) { $script:ExitCode = 4; $script:OverallResult = 'ReportingFailed' }
            elseif (-not $initialized) { $script:ExitCode = 1; $script:OverallResult = 'PreflightFailed' }
            elseif ($Force -or $ManualResume) { $script:ExitCode = 2; $script:OverallResult = 'ManualRepairNeedsAttention' }
            elseif ($script:AssessmentErrors.Count) { $script:ExitCode = 2; $script:OverallResult = 'AssessmentIncomplete' }
            else { $script:ExitCode = 3; $script:OverallResult = 'Failed' }
        }
        Write-Status "Script 07 failed. $script:FailureMessage" 'ERROR'
    }
    finally { Complete-RebootRun }
}
catch {
    Write-Error "Script 07 could not complete. $($_.Exception.Message)" -ErrorAction Continue
    if ($script:ExitCode -eq 0) { $script:ExitCode = 3 }
}
finally { Release-SingleInstanceLock }
exit $script:ExitCode
