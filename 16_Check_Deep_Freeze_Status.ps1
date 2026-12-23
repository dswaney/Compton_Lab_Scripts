# TechConsoleForcePatch: 1.0.0
# ScriptVersion: 1.3.7
# Deep Freeze: check live status, and protection drivers.
#requires -Version 5.1
<#
.SYNOPSIS
    Reads Deep Freeze state and reports observations and publication failures separately.
.NOTES
    Script: 16_Check_Deep_Freeze_Status.ps1
    Version: 1.3.7
    Updated: 2026-12-21
    Changes: 1.3.7 keeps the measured state when a reporting channel fails.
             Verifies computer identity for history and retains incomplete KB evidence.
    Changes: 1.3.0 tracks the first observation of the current state and publishes
             ThawedSinceUtc, ThawedForDays, ThawedForHours, PreviousState, and
             StateChanged fields for an Elastic/Kibana latest-state dashboard.
             Systems without protection publish Installed=false/NotInstalled so a
             latest-state dashboard can remove stale prior records, while its
             Installed=true filter excludes those computers from all totals.
             1.2.2 adds unified Maintenance-Telemetry.ndjson and latest-event telemetry while preserving the existing atomic Deep Freeze JSON events.
             Adds mapping-safe DFC output, explicit overall result/failure stage, and alert fields for Frozen/Thawed/Unknown state.
             1.2.1 adds 14-day cleanup of completed Deep Freeze JSON event files.
             Per-run JSON event files remain atomic and are not converted to staged text logging.
#>
[CmdletBinding()]
param([switch]$Force)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$ScriptName = '16_Check_Deep_Freeze_Status.ps1'
$ScriptVersion = '1.3.7'
$LogDirectory = 'C:\Logs'
$DeepFreezeLogDirectory = Join-Path $LogDirectory 'DeepFreeze'
$DeepFreezeStateDirectory = Join-Path $env:ProgramData 'Compton\DeepFreeze'
$DeepFreezeStatePath = Join-Path $DeepFreezeStateDirectory '16_Check_Deep_Freeze_Status.state.json'
$ComputerName = $env:COMPUTERNAME
$RunId = [guid]::NewGuid().ToString()
$DeepFreezeLogRetentionDays = 14
$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$LatestTelemetryPath = Join-Path $LogDirectory '16_Check_Deep_Freeze_Status.latest.json'
$StartTime = Get-Date
$script:CurrentStage = 'Initialization'
$dfcPath = $null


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

function ConvertTo-ObservationUtc {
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

function Write-CheckedTelemetryLine {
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

function Update-DeepFreezeStateTracking {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Frozen','Thawed','Unknown','NotInstalled')]
        [string]$State,

        [Parameter(Mandatory)]
        [datetime]$ObservedAt
    )

    $previousState = $null
    $previousStateSince = $null

    if (Test-Path -LiteralPath $DeepFreezeStatePath -PathType Leaf) {
        try {
            $prior = Get-Content -LiteralPath $DeepFreezeStatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            if ($prior.ComputerName -ne $ComputerName -or $prior.SchemaVersion -ne '1.0' -or
                $prior.State -notin 'Frozen','Thawed','Unknown','NotInstalled') {throw 'Previous state does not match this computer or schema.'}
            $previousStateSince = ConvertTo-ObservationUtc $prior.StateSinceUtc
            $observed = ConvertTo-ObservationUtc $prior.LastObservedUtc
            if ($previousStateSince -gt $observed -or $observed -gt $ObservedAt.ToUniversalTime()) {throw 'Previous state timestamps are inconsistent.'}
            $previousState = [string]$prior.State
        }
        catch {
            # A damaged tracking file starts a new observation period. The status
            # audit itself must continue and publish the current DFC result.
            Write-Warning 'Ignoring unreadable, foreign or inconsistent Deep Freeze history.'
            $previousState = $null
            $previousStateSince = $null
        }
    }

    $stateChanged = [string]::IsNullOrWhiteSpace($previousState) -or $previousState -ne $State
    $stateSince = $ObservedAt.ToUniversalTime()

    if (-not $stateChanged -and $null -ne $previousStateSince -and $previousStateSince -le $ObservedAt.ToUniversalTime()) {
        $stateSince = $previousStateSince
    }

    $thawedSinceUtc = $null
    $thawedForDays = $null
    $thawedForHours = $null

    if ($State -eq 'Thawed') {
        $thawedSinceUtc = $stateSince.ToString('o')
        $elapsed = $ObservedAt.ToUniversalTime() - $stateSince
        $thawedForDays = [int][math]::Floor([math]::Max(0, $elapsed.TotalDays))
        $thawedForHours = [math]::Round([math]::Max(0, $elapsed.TotalHours), 1)
    }

    if (-not (Test-Path -LiteralPath $DeepFreezeStateDirectory -PathType Container)) {
        New-Item -Path $DeepFreezeStateDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }

    $stateRecord = [ordered]@{
        SchemaVersion  = '1.0'
        ComputerName   = $ComputerName
        State          = $State
        StateSinceUtc  = $stateSince.ToString('o')
        LastObservedUtc = $ObservedAt.ToUniversalTime().ToString('o')
    }
    Write-JsonAtomically -Path $DeepFreezeStatePath -Json ($stateRecord | ConvertTo-Json -Depth 4)

    return [pscustomobject]@{
        PreviousState   = $previousState
        StateChanged    = $stateChanged
        StateSinceUtc   = $stateSince.ToString('o')
        ThawedSinceUtc  = $thawedSinceUtc
        ThawedForDays   = $thawedForDays
        ThawedForHours  = $thawedForHours
    }
}

function Remove-ExpiredDeepFreezeLogs {
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $DeepFreezeLogDirectory -PathType Container)) {
        return
    }

    $cutoff = (Get-Date).AddDays(-$DeepFreezeLogRetentionDays)

    Get-ChildItem -LiteralPath $DeepFreezeLogDirectory -File -Filter '16_DeepFreeze_*.json' -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cutoff } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}


function Get-UpdateBootEvidence {
    $data=[ordered]@{BootUtc=$null;State='NoRecentRun';AfterRun=$null;RunId=$null;MatchedKBs=@();UnconfirmedKBs=@();PendingNow=$null}
    try {
        $os=Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 15 -ErrorAction Stop
        $boot=ConvertTo-ObservationUtc $os.LastBootUpTime
        $data.BootUtc=$boot.ToString('o')
        try { $data.PendingNow=[bool](New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired } catch {}
        $file=Join-Path $LogDirectory '06_Weekend_Windows_Updates.latest.json'
        if(!(Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop)){return $data}
        $r=Get-Content -Raw -Encoding UTF8 -LiteralPath $file -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        $t=ConvertTo-ObservationUtc $r.EndTime
        if($r.ComputerName -ne $env:COMPUTERNAME -or $t -lt [datetime]::UtcNow.AddDays(-7) -or $t -gt [datetime]::UtcNow){return $data}
        $data.RunId=[string]$r.RunId
        $data.AfterRun=($boot -gt $t)
        $data['RebootInitiated']=$r.RebootInitiated
        $data['RunEndUtc']=$t.ToString('o')
        $data.State='NoLaterBoot'
        if($data.AfterRun){
            $data.State='LaterBoot'
            $want=@([regex]::Matches(($r.InstalledKBs -join ' '),'(?i)\b(?:KB)?(\d{6,9})\b') | ForEach-Object { 'KB'+$_.Groups[1].Value } | Sort-Object -Unique)
            if($want.Count){
                $data.State='HotfixQueryUnavailable'
                $data.UnconfirmedKBs=$want
                $have=@(Get-HotFix -ErrorAction Stop | Select-Object -ExpandProperty HotFixID)
                $data.MatchedKBs=@($want | Where-Object { $_ -in $have })
                $data.UnconfirmedKBs=@($want | Where-Object { $_ -notin $have })
                $data.State=if($data.UnconfirmedKBs.Count){'IncompleteHotfixEvidence'}else{'AllListedHotfixesObserved'}
            }
        }
        return $data
    } catch {
        if ($data.State -ne 'HotfixQueryUnavailable') { $data.State='Unavailable' }
        $data['Reason']=$_.Exception.Message
        return $data
    }
}

function Write-DeepFreezeLog {
    param(
        [ValidateSet('INFO','WARN','ERROR')][string]$Level,
        [ValidateSet('Frozen','Thawed','Unknown','NotInstalled')][string]$State,
        [string]$Message,
        [bool]$Installed = $true,
        [Nullable[int]]$DfcExitCode = $null,
        [string]$DfcPath = $null,
        [AllowNull()]$DfcOutput = $null,
        [ValidateSet('Frozen','Thawed','NotInstalled','QueryFailed','UnhandledError')][string]$OverallResult = 'QueryFailed',
        [int]$ScriptExitCode = 0,
        [string]$FailureStage = $null
    )

    $issues=New-Object 'System.Collections.Generic.List[string]'
    $eventTime=Get-Date
    $isFrozen=if ($State -eq 'Frozen') {$true} elseif ($State -eq 'Thawed') {$false} else {$null}
    $alertRequired=$State -in 'Thawed','Unknown'
    try { $stateTracking=Update-DeepFreezeStateTracking -State $State -ObservedAt $eventTime }
    catch {
        $issues.Add("State history unavailable. $($_.Exception.Message)")
        $stateTracking=[pscustomobject]@{PreviousState=$null;StateChanged=$null;StateSinceUtc=$null;ThawedSinceUtc=$null;ThawedForDays=$null;ThawedForHours=$null}
    }

    if ($State -eq 'Thawed' -and $stateTracking.ThawedSinceUtc) {
        $Message = '{0} First observed thawed at {1}; Observed duration {2} complete day(s) ({3} total hours).' -f `
            $Message,$stateTracking.ThawedSinceUtc,$stateTracking.ThawedForDays,$stateTracking.ThawedForHours
    }

    # Preserve the original simple per-run Deep Freeze JSON event.
    $record = [ordered]@{
        timestamp             = $eventTime.ToUniversalTime().ToString('o')
        computer_name         = $ComputerName
        script_name           = $ScriptName
        script_version        = $ScriptVersion
        run_id                = $RunId
        log_level             = $Level
        event_type            = 'deep_freeze_status'
        deep_freeze_state     = $State
        deep_freeze_is_frozen = $isFrozen
        deep_freeze_installed = $Installed
        deep_freeze_previous_state = $stateTracking.PreviousState
        deep_freeze_state_changed = $stateTracking.StateChanged
        deep_freeze_state_since_utc = $stateTracking.StateSinceUtc
        deep_freeze_thawed_since_utc = $stateTracking.ThawedSinceUtc
        deep_freeze_thawed_for_days = $stateTracking.ThawedForDays
        deep_freeze_thawed_for_hours = $stateTracking.ThawedForHours
        alert_required        = $alertRequired
        dfc_exit_code         = $DfcExitCode
        dfc_path              = $DfcPath
        message               = $Message
    }

    $timestampForFile = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $safeComputerName = ($ComputerName -replace '[^A-Za-z0-9_.-]', '_')
    $eventFileName = '16_DeepFreeze_{0}_{1}_{2}.json' -f $safeComputerName, $timestampForFile, $RunId
    $eventFilePath = Join-Path $DeepFreezeLogDirectory $eventFileName

    $json = $record | ConvertTo-Json -Compress
    try {
        if (!(Test-Path -LiteralPath $DeepFreezeLogDirectory -PathType Container)) {
            New-Item -Path $DeepFreezeLogDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
        Write-JsonAtomically -Path $eventFilePath -Json $json
    } catch { $issues.Add("Per-run event unavailable. $($_.Exception.Message)"); $eventFilePath=$null }

    # Write one schema-stable event into the common maintenance telemetry stream.
    $status = if ($ScriptExitCode -ne 0) {
        'Failed'
    }
    elseif ($State -eq 'Thawed') {
        'SuccessWithWarnings'
    }
    else {
        'Success'
    }

    $domain = $env:USERDOMAIN
    try {
        $computerSystem = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        if ($computerSystem.Domain) { $domain = [string]$computerSystem.Domain }
    }
    catch { }

    $monday415=Get-CCFilesystem410
    $monday415['Freeze415']=$State
    $monday415['Phase415']='Monday'
    $monday415['Slot4153']='16'
    try{$monday415['BootUtc']=(Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime.ToUniversalTime().ToString('o')}catch{}
    $maintenanceEvent = [ordered]@{
        '@timestamp'    = $eventTime.ToUniversalTime().ToString('o')
        EventType       = 'maintenance.deep_freeze'
        SchemaVersion   = '1.0'
        ComputerName    = $ComputerName
        Domain          = $domain
        ScriptName      = $ScriptName
        ScriptVersion   = $ScriptVersion
        RunId           = $RunId
        Status          = $status
        OverallResult   = $OverallResult
        ExitCode        = $ScriptExitCode
        StartTime       = $StartTime.ToUniversalTime().ToString('o')
        EndTime         = $eventTime.ToUniversalTime().ToString('o')
        DurationSeconds = [math]::Round(($eventTime - $StartTime).TotalSeconds, 3)
        FailureStage    = $FailureStage
        FailureMessage  = if ($ScriptExitCode -ne 0) { $Message } else { $null }

        ObservedFreezeState = $State
        Filesystem410 = ($monday415 | ConvertTo-Json -Compress)
        UpdateBootEvidence = (Get-UpdateBootEvidence)
        DeepFreeze = [ordered]@{
            Installed     = $Installed
            State         = $State
            IsFrozen      = $isFrozen
            PreviousState = $stateTracking.PreviousState
            StateChanged  = $stateTracking.StateChanged
            StateSinceUtc = $stateTracking.StateSinceUtc
            ThawedSinceUtc = $stateTracking.ThawedSinceUtc
            ThawedForDays = $stateTracking.ThawedForDays
            ThawedForHours = $stateTracking.ThawedForHours
            AlertRequired = $alertRequired
            DfcExitCode   = $DfcExitCode
            DfcPath       = $DfcPath
            DfcOutput     = New-StringArrayForJson -InputObject $DfcOutput
            Message       = $Message
        }

        EventFilePath = $eventFilePath
    }

    # A publication error must never write a second, artificial Unknown observation.
    $maintenanceEvent['ObservationStatus']=$status
    $maintenanceEvent['ObservationExitCode']=$ScriptExitCode
    $published=$false
    if ($script:FrameworkFailure) { $issues.Add($script:FrameworkFailure) }
    if ($issues.Count) {
        $maintenanceEvent.Status='Failed'
        $maintenanceEvent.ExitCode=1
        if (!$ScriptExitCode) {$maintenanceEvent.FailureStage='Reporting';$maintenanceEvent.FailureMessage=$issues -join ' / '}
        $maintenanceEvent['ReportingErrors']=$issues.ToArray()
    }
    if (!$script:FrameworkFailure) {
        try {
            Write-CheckedTelemetryLine -Path $TelemetryPath -JsonLine ($maintenanceEvent | ConvertTo-Json -Depth 10 -Compress)
            $published=$true
        } catch { $issues.Add("NDJSON append failed. $($_.Exception.Message)") }
    }
    $maintenanceEvent['TelemetryAppended']=$published
    if ($issues.Count) {
        $maintenanceEvent.Status='Failed'
        $maintenanceEvent.ExitCode=1
        if (!$ScriptExitCode) {$maintenanceEvent.FailureStage='Reporting';$maintenanceEvent.FailureMessage=$issues -join ' / '}
    }
    $maintenanceEvent['ReportingErrors']=$issues.ToArray()
    try { Write-JsonAtomically -Path $LatestTelemetryPath -Json ($maintenanceEvent | ConvertTo-Json -Depth 10) }
    catch { $issues.Add("Latest JSON unavailable. $($_.Exception.Message)") }
    Write-Host ('{0} [{1}] [{2}] [{3}] {4}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'),$ComputerName,$Level,$State,$Message)
    if ($eventFilePath) {Write-Host "Deep Freeze event file $eventFilePath"}
    if ($published) {Write-Host "Appended local maintenance telemetry to $TelemetryPath"}
    foreach ($issue in $issues) {Write-Warning $issue}
    if ($issues.Count) {return 1}
    return $ScriptExitCode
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
                    if (!$p.WaitForExit(8000)) {
                        try { if (!$p.HasExited) { $p.Kill(); [void]$p.WaitForExit(2000) } } catch { Write-Warning 'Timed-out DFC status query could not be stopped.' }
                        throw 'DFC timed out'
                    }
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
$script:FrameworkFailure=$null
$script:CurrentStage='DetectDeepFreeze'
$detected=Get-CCFreeze41
$dfcPath=$script:Dfc421
try {
    Import-Module -Name 'C:\Scripts\Maintenance.Framework.psm1' -Force -DisableNameChecking -ErrorAction Stop
    if ([version](Get-MaintenanceFrameworkVersion) -lt [version]'2.4.0') {throw 'Script 16 requires Maintenance.Framework 2.4.0 or newer.'}
} catch { $script:FrameworkFailure="Framework unavailable. $($_.Exception.Message)" }

try {
    $row=@{State=$detected;DfcPath=$dfcPath;DfcExitCode=$script:Exit421;DfcOutput=@($script:FreezeNote);ScriptExitCode=0}
    switch ($detected) {
        'NotInstalled' {
            $row.Level='INFO';$row.Installed=$false;$row.OverallResult='NotInstalled'
            $row.Message="NotInstalled. $script:FreezeNote"
        }
        'Frozen' {
            $row.Level='INFO';$row.OverallResult='Frozen'
            $row.Message='Deep Freeze is installed and the workstation is Frozen.'
        }
        'Thawed' {
            $row.Level='WARN';$row.OverallResult='Thawed'
            $row.Message='ALERT: Deep Freeze is installed but this workstation is THAWED (unfrozen).'
        }
        default {
            $row.State='Unknown';$row.Level='ERROR';$row.OverallResult='QueryFailed'
            $row.ScriptExitCode=1;$row.FailureStage='DetectDeepFreeze';$row.Message=$script:FreezeNote
        }
    }
    $code=Write-DeepFreezeLog @row
    Remove-ExpiredDeepFreezeLogs
    exit $code
} catch {
    Write-Warning "Deep Freeze observation $detected. Report could not be completed. $($_.Exception.Message)"
    exit 1
}
