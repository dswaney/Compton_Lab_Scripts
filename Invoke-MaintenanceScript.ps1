# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
#requires -RunAsAdministrator
# =====================================================================
# ScriptName:    Invoke-MaintenanceScript.ps1
# ScriptVersion: 2.3.13
# LastUpdated:   2026-12-22
# ComponentRepairMode: OnlineOnly
# WeeklyDiskMode: SundaySpotFix
# v2.3.13: Only the registered Sunday 0615 queue can opt into disk repair. Script 08 owns SpotFix.
# v2.3.12: Run Script 08 with routine repair on detection and verify compatibility before launch.
# v2.3.11: Preserve failure exits, verify resume actions and close tickets on setup failure.
# v2.3.10: Sunday queue with optional NVMe counters.
# v2.3.5: wait for the scheduled lock while the maintenance window permits.
# Changes:       v2.3.2 aligns runtime version with the fixed-action launcher release.
#                v2.3.1 separates internal correlation state from the validated input parameter.
#                v2.3.0 adds a fixed read-only periodic inventory action with its own policy window.
#                v2.2.0 adds fixed closeout actions, a coordinator mutex, and post-lock window checks.
# Purpose:       Executes only locally allowlisted maintenance actions with
#                fixed script mappings and fixed arguments.
# =====================================================================

<#
.SYNOPSIS
    Secure launcher for approved Compton maintenance actions.

.DESCRIPTION
    Accepts an ActionId rather than a script path. Every ActionId maps locally
    to one fixed script name and a fixed argument list. A guarded legacy
    parameter set temporarily translates only exact C:\Scripts paths and exact
    approved argument combinations; the supplied path is never executed.

    Remediation metadata is separately validated and is passed only to the
    Microsoft Edge Update remediation action. The launcher enforces the target
    script maintenance policy, dependency checks, and the global execution lock.

.NOTES
    Run Register-Tasks_SYSTEM.ps1 after deploying this version so existing
    scheduled tasks are rewritten to use ActionId. Legacy translation exists
    only to prevent a failed reconciliation from disabling an existing task.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory, ParameterSetName = 'Action')]
    [ValidateSet(
        'UpdateScripts',
        'EnableWindowsUpdateServices',
        'RemoveUserProfiles',
        'SundayLabApplicationMaintenance',
        'WeekendAppsUpdate',
        'VendorDriverUpdate',
        'WindowsUpdatePass',
        'ForceRebootInstallUpdates',
        'DisableWindowsUpdateServices',
        'SystemRepairWeekly',
        'EndpointHealthInventory',
        'EndpointHealthInventoryPeriodic',
        'SyncSystemTime',
        'MicrosoftEdgeUpdateRepair',
        'SundayUpdateCloseoutPass',
        'SundayUpdateCloseoutVerify'
    )]
    [string]$ActionId,

    [Parameter(Mandatory, ParameterSetName = 'Legacy')]
    [string]$TargetScript,

    [Parameter(ParameterSetName = 'Legacy')]
    [string]$TargetArguments = '',

    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$')]
    [string]$CorrelationId,

    [ValidatePattern('^[A-Fa-f0-9]{64}$')]
    [string]$FindingFingerprint,

    [ValidateRange(1, 5)]
    [int]$AttemptNumber = 1
,
    [switch]$Force,
    [Parameter(ParameterSetName='Action')][switch]$SundaySpotFix,
    [Parameter(ParameterSetName='Action')][ValidatePattern('^[0-9]{4}$')][string]$QueueSlot,
    [Parameter(Mandatory,ParameterSetName='Resume')][switch]$QueueResume,
    [string]$QueueTaskPath='\'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$script:ScriptName = 'Invoke-MaintenanceScript.ps1'
$script:ScriptVersion = '2.3.13'
$script:Root = 'C:\Scripts'
$script:LogRoot = 'C:\Logs'
$script:RunId = [guid]::NewGuid().Guid
$script:StartTime = Get-Date
$script:ExitCode = 3
$script:Status = 'CriticalFailure'
$script:FailureMessage = $null
$script:Lock = $null
$script:LogSession = $null
$script:WorkingLogPath = $null
$script:PublishedLogPath = $null
$script:TargetScriptName = $null
$script:RunCorrelationId = $null
$script:LegacyInvocation = [bool]($PSCmdlet.ParameterSetName -eq 'Legacy')

# Sunday queue v1. One protected directory per local Sunday, one state record per slot.
function ConvertTo-ObservationUtc {
    param($Value)
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ([string]::IsNullOrWhiteSpace([string]$Value)) { throw 'Missing timestamp.' }
    return [datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeLocal).UtcDateTime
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

function Get-LauncherOutcome([string]$Id,[int]$Code) {
    switch ($Code) {
        0 {return 'Success'}
        1 {
            # Preserve the legacy warning convention only for targets outside the reviewed numbered runbooks.
            if ($Id -in 'UpdateScripts','MicrosoftEdgeUpdateRepair') {return 'SuccessWithWarnings'}
            return 'Failed'
        }
        20 {return 'Blocked'}
        3010 {return 'RebootRequired'}
        default {return 'Failed'}
    }
}
function Get-OutcomeLevel([string]$Outcome) {
    if ($Outcome -in 'SuccessWithWarnings','Blocked','DeferredLockBusy','OutsideMaintenanceWindow') {return 'WARN'}
    if ($Outcome -in 'Success','RebootRequired') {return 'OK'}
    return 'ERROR'
}

function Get-ComptonQueuePlan {
    return [ordered]@{
        '0115'=@{Action='UpdateScripts';Name='01. Check for Updated Scripts'}
        '0120'=@{Action='EnableWindowsUpdateServices';Name='02. Enable Windows Update Services'}
        '0130'=@{Action='RemoveUserProfiles';Name='03. Remove User Profiles Weekly'}
        '0200'=@{Action='WeekendAppsUpdate';Name='04. Weekend Apps Update'}
        '0245'=@{Action='SundayLabApplicationMaintenance';Name='05. Sunday Lab Application Maintenance'}
        '0300'=@{Action='VendorDriverUpdate';Name='06. Weekend HP Drivers Update'}
        '0400'=@{Action='WindowsUpdatePass';Name='07. Weekend Windows Updates - 1st Pass'}
        '0500'=@{Action='ForceRebootInstallUpdates';Name='08. Force Reboot Install Updates'}
        '0530'=@{Action='WindowsUpdatePass';Name='09. Weekend Windows Updates - 2nd Pass'}
        '0605'=@{Action='ForceRebootInstallUpdates';Name='11. Force Reboot Install Updates 2'}
        '0615'=@{Action='SystemRepairWeekly';Name='12. System Repair'}
        '0700'=@{Action='ForceRebootInstallUpdates';Name='13. Force Reboot Install Updates 3'}
        '0800'=@{Action='EndpointHealthInventory';Name='14. Endpoint Health Inventory'}
        '1800'=@{Action='SundayUpdateCloseoutPass';Name='15. Sunday Update Closeout - 1st Pass'}
        '1900'=@{Action='SundayUpdateCloseoutPass';Name='15. Sunday Update Closeout - 2nd Pass'}
        '2000'=@{Action='SundayUpdateCloseoutPass';Name='15. Sunday Update Closeout - 3rd Pass'}
        '2030'=@{Action='SundayUpdateCloseoutVerify';Name='10. Disable Windows Update Services'}
    }
}
# Per-run observations only. Never persist device identifiers to the task ledger.
$script:WritePair4183=$null
function Read-NvmeJson4183([string]$Exe,[string]$Args4183,[int]$TimeoutMs) {
    if($TimeoutMs -lt 100){throw 'SMART time budget reached'}
    $proc=New-Object Diagnostics.Process
    try {
        $proc.StartInfo.FileName=$Exe
        $proc.StartInfo.Arguments=$Args4183
        $proc.StartInfo.UseShellExecute=$false
        $proc.StartInfo.CreateNoWindow=$true
        $proc.StartInfo.RedirectStandardOutput=$true
        $proc.StartInfo.RedirectStandardError=$true
        [void]$proc.Start()
        $out=$proc.StandardOutput.ReadToEndAsync()
        $err=$proc.StandardError.ReadToEndAsync()
        if(-not $proc.WaitForExit($TimeoutMs)){try{$proc.Kill()}catch{};throw 'SMART timeout'}
        if(-not $out.Wait(250)){throw 'Incomplete output'}
        return ($out.Result | ConvertFrom-Json -ErrorAction Stop)
    } finally {$proc.Dispose()}
}
function Get-NvmeWrite4183 {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $drives=@()
    $status='No NVMe data'
    try {
        $exe=@(foreach($f in 'ProgramFiles','ProgramFilesX86'){
            $dir=[Environment]::GetFolderPath($f)
            if($dir){$path=Join-Path $dir 'smartmontools\bin\smartctl.exe';if(Test-Path -LiteralPath $path -PathType Leaf){$path}}
        }) | Select-Object -First 1
        if(!$exe){throw 'smartctl unavailable'}
        $scan=Read-NvmeJson4183 $exe '--scan-open -j' 1800
        foreach($dev in @($scan.devices | Where-Object {$_.type -eq 'nvme'} | Select-Object -First 8)){
            if($dev.name -cnotmatch '^/dev/(sd[a-z]+|pd[0-9]+|nvme[0-9]+(n[0-9]+)?)$'){continue}
            $doc=Read-NvmeJson4183 $exe ('-a -j -d nvme '+$dev.name) (4000-$timer.ElapsedMilliseconds)
            $serial=([string]$doc.serial_number).ToUpperInvariant() -replace '[^A-Z0-9]',''
            if($serial.Length -lt 5 -or $serial -match '^(UNKNOWN|DEFAULTSTRING|SERIALNUMBER|NOTAVAILABLE|UNSPECIFIED|123456789|TOBEFILLEDBYOEM|(.)\2+)$'){continue}
            $units=$doc.nvme_smart_health_information_log.data_units_written
            if([string]$units -notmatch '^\d{1,18}$'){continue}
            $sha=[Security.Cryptography.SHA256]::Create()
            try{$key=([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($env:COMPUTERNAME.ToUpperInvariant()+'|'+$serial)))).Replace('-','').Substring(0,24).ToLowerInvariant()}finally{$sha.Dispose()}
            $drives+=@([pscustomobject]@{Key=$key;Units=[long]$units;Utc=[datetime]::UtcNow.ToString('o')})
            $status='Read'
        }
    } catch {$status=if($drives.Count){'Partial'}else{'SMART unavailable or timed out'}}
    [pscustomobject]@{Status=$status;Drives=$drives}
}
function Send-QueueObservation413($row) {
    try {
        if (!(Get-Command Write-MaintenanceTelemetry -ErrorAction SilentlyContinue)){
            Import-Module 'C:\Scripts\Maintenance.Framework.psm1' -DisableNameChecking -ErrorAction Stop
        }
        $payload=$row | ConvertTo-Json -Depth 4 -Compress
        if($script:WritePair4183 -and $row.RunId -eq $script:RunId -and $row.State -in 'Completed','Warning','RestartReported','Failed'){
            try{
                $copy=$row.PSObject.Copy()
                $copy | Add-Member NoteProperty Write4183 $script:WritePair4183 -Force
                $payload=$copy | ConvertTo-Json -Depth 8 -Compress -ErrorAction Stop
            }catch{Write-Warning 'Write sample unavailable. Sending original queue record.'}
        }
        $stamp=[datetime]::UtcNow.ToString('o')
        $event=[pscustomobject]@{
            '@timestamp'=$stamp;EventType='maintenance.queue';ComputerName=$env:COMPUTERNAME
            ScriptName='Invoke-MaintenanceScript.ps1';ScriptVersion=$script:ScriptVersion;SchemaVersion='2.0'
            Status=$row.State;ActionId=$row.Action;SundaySlot=$row.Slot;Queue413=$payload
            RunId=$script:RunId;StartTime=$row.CreatedUtc;EndTime=$stamp
        }
        if(Get-Command Write-MaintenanceTelemetryLine -ErrorAction SilentlyContinue){
            Write-CheckedTelemetryLine -Path 'C:\Logs\Maintenance-Telemetry.ndjson' -JsonLine ($event | ConvertTo-Json -Depth 5 -Compress) | Out-Null
        }else{Write-MaintenanceTelemetry -Record $event | Out-Null}
    } catch {Write-Warning ('Queue telemetry unavailable: '+$_.Exception.Message)}
}
function Wait-ComptonDependency414($check) {
    if (!$script:Ticket -or $check.Passed) {return $check}
    $ticket=$script:Ticket
    if (!$ticket.PSObject.Properties['Retry414']) {$ticket | Add-Member NoteProperty Retry414 @()}
    while (!$check.Passed -and @($ticket.Retry414).Count -lt 3) {
        $failed=@($check.Results | Where-Object {$_.Required -and !$_.Passed})
        if (!$failed.Count) {break}
        $other=@($failed | Where-Object {
            [string]$_.Type -notmatch '^(Internet|Connectivity|Network|Dns|NetworkShare|Share|Tcp|TcpPort|Ping|Url|Http|Https|InternetAccess|NetworkConnectivity)$' -and [string]$_.Value -notmatch '^(\\\\|https?://)'
        })
        if ($other.Count) {break}
        $seconds=@(30,60,120)[@($ticket.Retry414).Count]
        if (!(Test-ComptonQueueDay)) {break}
        $ticket.Retry414=@($ticket.Retry414)+@([datetime]::UtcNow.ToString('o'))
        Save-ComptonTicket $ticket Pending "Network dependency unavailable. Recheck in $seconds seconds" -UpdatePending
        Start-Sleep -Seconds $seconds
        $currentPolicy=Get-MaintenancePolicy -Path $policyPath -ErrorAction Stop
        $allowed=Test-MaintenanceWindow -ScriptName $windowPolicyName -Policy $currentPolicy
        if (!$allowed.Allowed -or !(Test-ComptonQueueDay)) {
            $script:Status='OutsideMaintenanceWindow'
            $script:ExitCode=20
            throw [System.OperationCanceledException]::new('Maintenance window closed during dependency recovery')
        }
        $check=Test-MaintenanceDependencies -ScriptName $script:TargetScriptName -Policy $currentPolicy -ErrorAction Stop
    }
    return $check
}

function Save-ComptonTicket {
    param($Row,[string]$State,[string]$Note,[switch]$UpdatePending)
    if($State -eq 'Pending' -and !$UpdatePending){$Row | Add-Member NoteProperty OriginBoot $script:BootStamp -Force}
    if($State -eq 'Running'){$Row | Add-Member NoteProperty StartedUtc ([datetime]::UtcNow.ToString('o')) -Force}
    $Row.State=$State
    $Row.Note=$Note
    $Row.UpdatedUtc=[datetime]::UtcNow.ToString('o')
    $path=Join-Path $script:QueueDir ($Row.Slot+'.json')
    $tmp=$path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        $bytes=[Text.Encoding]::UTF8.GetBytes(($Row|ConvertTo-Json -Depth 4 -Compress))
        $stream=[IO.File]::Open($tmp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try {$stream.Write($bytes,0,$bytes.Length);$stream.Flush($true)} finally {$stream.Dispose()}
        if ($State -eq 'Pending' -and !$UpdatePending) {
            try {[IO.File]::Move($tmp,$path)} catch {if (![IO.File]::Exists($path)){throw};return}
        } else {[IO.File]::Replace($tmp,$path,($tmp+'.bak'))}
        Send-QueueObservation413 $Row
    } finally {
        foreach($f in @($tmp,($tmp+'.bak'))){if([IO.File]::Exists($f)){[IO.File]::Delete($f)}}
    }
}
function Read-ComptonTicket([string]$Slot) {
    $path=Join-Path $script:QueueDir ($Slot+'.json')
    if (![IO.File]::Exists($path)){return}
    if (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0) {throw 'Invalid queue file.'}
    $row=[IO.File]::ReadAllText($path)|ConvertFrom-Json -ErrorAction Stop
    if ($row.Slot -ne $Slot -or $row.Action -ne $script:Plan[$Slot].Action -or $row.Date -ne $script:QueueDay -or $row.State -notin 'Pending','Running','Completed','Warning','RestartReported','Failed','Expired','Interrupted','Cancelled') {throw "Invalid queue record $Slot"}
    # JSON readers may materialize a DateTime. Never compare a localized display value to a UTC boot stamp.
    if ($row.Boot) { $row.Boot=(ConvertTo-ObservationUtc $row.Boot).ToString('o') }
    if ($row.State -in 'Running','Interrupted','RestartReported' -and !$row.Boot) { throw "Missing boot identity for $Slot." }
    return $row
}
function New-ComptonTicket([string]$Slot) {
    if (Read-ComptonTicket $Slot){return}
    $new=[pscustomobject]@{Date=$script:QueueDay;Slot=$Slot;Action=$script:Plan[$Slot].Action;State='';Boot='';Note='';UpdatedUtc='';RunId='';CreatedUtc=[datetime]::UtcNow.ToString('o')}
    Save-ComptonTicket $new Pending 'Waiting for earlier slots'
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
function Get-Volume4153 {
    $v=Get-CCFilesystem410
    $v['BootUtc']=$script:BootStamp
    $v['Freeze415']=Get-CCFreeze41
    $v['Disk415']='Unknown'
    try {
        $disk=Get-Partition -DriveLetter C -ErrorAction Stop | Get-Disk -ErrorAction Stop
        if (@($disk).Count -eq 1 -and !$disk.IsReadOnly -and !$disk.IsOffline -and $disk.HealthStatus -eq 'Healthy' -and $disk.OperationalStatus -contains 'Online'){$v.Disk415='Online and healthy'}else{$v.Disk415='Review'}
    } catch {}
    return $v
}
function Write-Volume4153($v,$phase,$slot,$result='No attempt recorded'){
    $v['Slot4153']=$slot
    $v['Phase415']=$phase
    $v['PilotRun415']=$script:RunId
    $v['Repair']=$result
    $event=[ordered]@{'@timestamp'=$v.Utc;EventType='endpoint.filesystem';ComputerName=$env:COMPUTERNAME;ScriptName='4153_Sunday.ps1';ScriptVersion='4.15.3';RunId=$script:RunId;StartTime=$v.Utc;EndTime=$v.Utc;Filesystem410=($v|ConvertTo-Json -Depth 5 -Compress)}
    if(!(Get-Command Write-MaintenanceTelemetryLine -ErrorAction SilentlyContinue)){
        Import-Module 'C:\Scripts\Maintenance.Framework.psm1' -DisableNameChecking -ErrorAction Stop
    }
    Write-CheckedTelemetryLine -Path 'C:\Logs\Maintenance-Telemetry.ndjson' -JsonLine ($event|ConvertTo-Json -Compress) -ErrorAction Stop | Out-Null
}
function Trace-Volume4153($phase,$slot){
    try {Write-Volume4153 (Get-Volume4153) $phase $slot} catch {Write-Warning "Filesystem checkpoint $phase unavailable: $($_.Exception.Message)"}
}
function Get-ComptonHead {
    # Caller holds the exclusive queue file. A Running record can only remain after its process exited.
    foreach ($s in $script:Plan.Keys) {
        $r=Read-ComptonTicket $s
        if (!$r){continue}
        if ($r.State -eq 'Running') {
            Save-ComptonTicket $r Interrupted 'Previous launcher ended without a final result. Review child logs. No automatic replay.'
            if ($r.Boot -eq $script:BootStamp){throw 'Launcher stopped during execution. Review the child before continuing.'}
        }
        if ($r.State -eq 'Interrupted' -and $r.Boot -eq $script:BootStamp){throw 'Same-boot interruption: review before restart.'}
        if ($r.State -in 'Interrupted','RestartReported' -and $r.Boot -and $r.Boot -ne $script:BootStamp -and !$r.PSObject.Properties['PostBoot414']) {
            $volume414='Unknown'
            try {$volume414=(Get-CCFilesystem410).State} catch {}
            $r | Add-Member NoteProperty PostBoot414 $volume414 -Force
            $r | Add-Member NoteProperty OriginalEnd414 $r.UpdatedUtc -Force
            Save-ComptonTicket $r $r.State $r.Note
        }
        if ($r.State -eq 'RestartReported' -and $r.Boot -eq $script:BootStamp) {
            # Exit 3010 can indicate a requirement only. Allow time for standard 30/60 second shutdown requests.
            if (([datetime]::UtcNow-(ConvertTo-ObservationUtc $r.UpdatedUtc)).TotalSeconds -lt 180){return 'Cooldown'}
        }
        if ($r.State -eq 'Pending'){return $s}
    }
    return ''
}
function Open-ComptonGate {
    try {return [IO.File]::Open((Join-Path $script:QueueDir 'worker.lock'),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)}
    catch [IO.IOException] {
        if (($_.Exception.HResult -band 65535) -notin 32,33,11){throw}
        return $null
    }
}
function Get-ComptonScheduledSlot([string]$s) {
    if (!$script:Plan.Contains($s)) {throw 'Unrecognized queue slot.'}
    $task=Get-ScheduledTask -TaskPath $QueueTaskPath -TaskName $script:Plan[$s].Name -ErrorAction Stop
    if (@($task).Count -ne 1 -or @($task.Actions).Count -ne 1){throw 'Unexpected task definition'}
    # Require the exact registration produced by Register-Tasks_SYSTEM, including the folder and SYSTEM identity.
    $exe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $launcher=Join-Path $script:Root 'Invoke-MaintenanceScript.ps1'
    $argsText='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -ActionId "{1}" -QueueSlot {2}' -f $launcher,$script:Plan[$s].Action,$s
    if ($s -eq '0615') { $argsText+=' -SundaySpotFix' }
    if ($QueueTaskPath -ne '\') { $argsText+=' -QueueTaskPath "'+$QueueTaskPath.TrimEnd('\')+'"' }
    if ($task.TaskName -ne $script:Plan[$s].Name -or $task.TaskPath -ne $QueueTaskPath -or
        [string]$task.Principal.UserId -notin 'SYSTEM','NT AUTHORITY\SYSTEM','S-1-5-18' -or
        $task.Principal.RunLevel -ne 'Highest' -or $task.Actions[0].Execute -ne $exe -or
        [string]$task.Actions[0].Arguments -ine $argsText) { throw "Queue task registration mismatch $s" }
    return $task
}
function Test-ComptonQueueDay {
    $current=Get-Date
    return ($current.ToString('yyyy-MM-dd') -eq $script:QueueDay -and $current.TimeOfDay -lt [timespan]'20:45:00')
}
function Initialize-ComptonQueue {
    if (![Security.Principal.WindowsIdentity]::GetCurrent().IsSystem){throw 'Only scheduled SYSTEM actions may use the queue.'}
    $script:Plan=Get-ComptonQueuePlan
    $today=Get-Date
    if ($today.DayOfWeek -ne 'Sunday'){return $false}
    $script:QueueDay=$today.ToString('yyyy-MM-dd')
    if (!(Test-ComptonQueueDay)){return $false}
    $root=Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'ComptonMaintenanceQueue'
    $script:QueueDir=Join-Path $root $script:QueueDay
    foreach ($d in @($root,$script:QueueDir)) {
        if (![IO.Directory]::Exists($d)){
            $acl=New-Object Security.AccessControl.DirectorySecurity
            $acl.SetAccessRuleProtection($true,$false)
            foreach($id in 'S-1-5-18','S-1-5-32-544'){
                $sid=New-Object Security.Principal.SecurityIdentifier($id)
                $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid,'FullControl','ContainerInherit,ObjectInherit','None','Allow')))
            }
            $null=[IO.Directory]::CreateDirectory($d,$acl)
        }
        if (([IO.File]::GetAttributes($d) -band [IO.FileAttributes]::ReparsePoint) -ne 0){throw 'Invalid queue folder'}
        $acl=Get-Acl -LiteralPath $d
        if (!$acl.AreAccessRulesProtected -or $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin 'S-1-5-18','S-1-5-32-544'){throw 'Unsafe queue folder ownership'}
        foreach($rule in $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])){
            if ($rule.IdentityReference.Value -notin 'S-1-5-18','S-1-5-32-544'){throw 'Unexpected queue permissions'}
        }
    }
    $boot=(Get-CimInstance Win32_OperatingSystem -ErrorAction Stop).LastBootUpTime
    $script:BootStamp=$boot.ToUniversalTime().ToString('o')
    if (!$QueueResume){
        if (!$script:Plan.Contains($QueueSlot) -or $script:Plan[$QueueSlot].Action -ne $ActionId -or $Force -or $script:LegacyInvocation){throw 'Unrecognized queue invocation'}
        if ($today.ToString('HHmm') -lt $QueueSlot){throw 'Queue slot is not due yet'}
        New-ComptonTicket $QueueSlot
    }
    # Give existing 09A startup reboot verification priority.
    while ((Test-ComptonQueueDay) -and ((Get-Date)-$boot).TotalSeconds -lt 180){Start-Sleep -Seconds 5}
    while (Test-ComptonQueueDay) {
        $resumeTask=Get-ScheduledTask -TaskPath $QueueTaskPath -TaskName '09A. Resume Reboot Verification at Startup' -ErrorAction Stop
        if ($resumeTask.State -in 'Running','Queued'){Start-Sleep -Seconds 5;continue}
        $gate=Open-ComptonGate
        if ($gate) {
            $retain=$false
            try {
                $head=Get-ComptonHead
                if ($QueueResume) {
                    Trace-Volume4153 Startup 'Boot'
                    if (!$head){return $false}
                    foreach($s in $script:Plan.Keys){
                        $r=Read-ComptonTicket $s
                        if (!$r -or $r.State -ne 'Pending'){continue}
                    if ((Get-Date).ToString('HHmm') -lt $s) {continue}
                    if (!(Test-ComptonQueueDay)) {break}
                    $task=Get-ComptonScheduledSlot $s
                        if ($task.State -eq 'Disabled'){Save-ComptonTicket $r Cancelled 'Task disabled';continue}
                    if ($task.State -notin 'Running','Queued') {
                        if (!$task.Settings.Enabled -or $task.State -ne 'Ready') {throw "Pending queue task $s is not ready."}
                        if (!(Test-ComptonQueueDay)) {break}
                        Start-ScheduledTask -InputObject $task -ErrorAction Stop
                    }
                    }
                    return $false
                }
                $mine=Read-ComptonTicket $QueueSlot
                if (!$mine){throw 'Missing queue ticket'}
                if ($mine.State -ne 'Pending'){return $false}
                if ($head -eq $QueueSlot){
                    $script:Ticket=$mine
                    $script:QueueGate=$gate
                    $retain=$true
                    return $true
                }
            } finally {if (!$retain){$gate.Dispose()}}
        }
        Start-Sleep -Seconds 5
    }
    if(!$QueueResume){
        $gate=Open-ComptonGate
        if($gate){
            try{
                $pending=Read-ComptonTicket $QueueSlot
                if($pending -and $pending.State -eq 'Pending'){Save-ComptonTicket $pending Expired 'Window closed while queued'}
            }finally{$gate.Dispose()}
        }
    }
    return $false
}

$script:QueueGate=$null
$script:Ticket=$null
if ($SundaySpotFix -and ($ActionId -ne 'SystemRepairWeekly' -or $QueueSlot -ne '0615' -or
    $Force -or $script:LegacyInvocation -or $QueueResume)) {
    throw 'SundaySpotFix requires the scheduled SystemRepairWeekly queue slot 0615.'
}
if ($QueueResume -and $Force) {throw 'A queue resume cannot use Force.'}
if (($QueueSlot -or $QueueResume) -and $QueueTaskPath -match '["*?\[\]\r\n]') {throw 'Invalid queue task folder.'}
try {
if ($QueueSlot -or $QueueResume) {
    $QueueTaskPath=$QueueTaskPath.TrimEnd('\')+'\'
    if (!(Initialize-ComptonQueue)) {exit 0}
    $script:StartTime=Get-Date
}
try {
    $frameworkPath = Join-Path $script:Root 'Maintenance.Framework.psm1'
    $policyPath = Join-Path $script:Root 'Maintenance.Policy.json'
    Import-Module -Name $frameworkPath -Force -DisableNameChecking -ErrorAction Stop
    $policy = Get-MaintenancePolicy -Path $policyPath
    $maintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot $script:Root -LogRoot $script:LogRoot
    $script:RunCorrelationId = Get-MaintenanceCorrelationId -CorrelationId $CorrelationId
    $env:COMPTON_MAINTENANCE_CORRELATION_ID = $script:RunCorrelationId
    if (!$policy -or !$maintenanceConfig) {throw 'Missing maintenance policy or environment.'}
} catch {
    if ($script:Ticket) {
        try {
            $script:Ticket.RunId=$script:RunId
            $script:Ticket.Boot=$script:BootStamp
            Save-ComptonTicket $script:Ticket Failed 'Launcher setup failed. Child was not started.'
        } catch { Write-Warning "Queue setup failure could not be recorded. $($_.Exception.Message)" }
    }
    throw
}

# This is the complete execution allowlist. Script names are leaf names only and
# are resolved beneath C:\Scripts. No caller-controlled paths enter this table.
$actionCatalog = @{
    UpdateScripts = [pscustomobject]@{
        ScriptName = '00_Update-Scripts-FromShare.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    EnableWindowsUpdateServices = [pscustomobject]@{
        ScriptName = '01_Enable_Windows_Update_Services.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    RemoveUserProfiles = [pscustomobject]@{
        ScriptName = '02_Remove_User_Profiles.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    SundayLabApplicationMaintenance = [pscustomobject]@{
        ScriptName = '04_Sunday_Lab_Application_Maintenance.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    WeekendAppsUpdate = [pscustomobject]@{
        ScriptName = '03_Weekend_Apps_Update.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    VendorDriverUpdate = [pscustomobject]@{
        ScriptName = '05_Weekend_HP_Drivers_Update.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    WindowsUpdatePass = [pscustomobject]@{
        ScriptName = '06_Weekend_Windows_Updates.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    ForceRebootInstallUpdates = [pscustomobject]@{
        ScriptName = '07_Force_Reboot_Install_Updates.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    DisableWindowsUpdateServices = [pscustomobject]@{
        ScriptName = '09_Disable_Windows_Update_Services.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    SystemRepairWeekly = [pscustomobject]@{
        ScriptName = '08_System_Repair.ps1'
        FixedArguments = [string[]]@('-AutoRepairOnDetection')
        SundayDiskArguments = [string[]]@('-AllowDiskRepair','-ConfirmThawedMaintenanceWindow')
        Kind = 'ScheduledMaintenance'
    }
    EndpointHealthInventory = [pscustomobject]@{
        ScriptName = '14_Endpoint_Health_Inventory.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    EndpointHealthInventoryPeriodic = [pscustomobject]@{
        ScriptName = '14_Endpoint_Health_Inventory.ps1'
        FixedArguments = [string[]]@('-InventoryOnly')
        Kind = 'Reporting'
    }
    SyncSystemTime = [pscustomobject]@{
        ScriptName = '10_Sync_System_Time.ps1'
        FixedArguments = [string[]]@()
        Kind = 'ScheduledMaintenance'
    }
    SundayUpdateCloseoutPass = [pscustomobject]@{
        ScriptName = '15_Sunday_Update_Closeout.ps1'
        FixedArguments = [string[]]@()
        Kind = 'Coordinator'
    }
    SundayUpdateCloseoutVerify = [pscustomobject]@{
        ScriptName = '15_Sunday_Update_Closeout.ps1'
        FixedArguments = [string[]]@('-VerifyOnly')
        Kind = 'Coordinator'
    }
    MicrosoftEdgeUpdateRepair = [pscustomobject]@{
        ScriptName = 'Repair-MicrosoftEdgeUpdate.ps1'
        FixedArguments = [string[]]@()
        Kind = 'Remediation'
    }
}

# Phase 4.10. Observation only. Never schedule a repair from this function.
$script:WaitSeconds413=0.0
$script:Waits412=0
$script:Before412=$null
$script:After412=$null
$script:Granted412=$null
function Get-Checkpoint412 {
    try {
        $o=Get-CCFilesystem410
        try { $o['BootUtc']=(Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 5 -ErrorAction Stop).LastBootUpTime.ToUniversalTime().ToString('o') } catch {}
        return $o
    } catch { return $null }
}
function Assert-OnlineRepairTarget {
    param([Parameter(Mandatory)][string]$Path)

    # Detect incomplete rollouts, including a file replaced while waiting for the lock.
    $content = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($content) -or $content -notmatch '(?m)^# ComponentRepairMode: OnlineOnly[ \t]*\r?$') {
        throw 'SystemRepairWeekly requires the matching online-only Script 08. Deploy all three repair files together.'
    }
    if ($SundaySpotFix -and $content -notmatch '(?m)^# WeeklyDiskMode: SundaySpotFix[ \t]*\r?$') {
        throw 'Scheduled disk repair requires the matching SundaySpotFix Script 08.'
    }
}

function Resolve-LegacyActionId {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SuppliedPath,
        [string]$SuppliedArguments = ''
    )

    if (-not [IO.Path]::IsPathRooted($SuppliedPath)) {
        throw 'Legacy target must be an absolute path beneath C:\Scripts.'
    }

    $resolvedRoot = [IO.Path]::GetFullPath($script:Root).TrimEnd('\')
    $resolvedSuppliedPath = [IO.Path]::GetFullPath($SuppliedPath)
    $suppliedParent = [IO.Path]::GetDirectoryName($resolvedSuppliedPath).TrimEnd('\')
    if ($suppliedParent -ine $resolvedRoot) {
        throw "Legacy target is outside the approved script root: $resolvedSuppliedPath"
    }

    $scriptName = [IO.Path]::GetFileName($resolvedSuppliedPath)
    $normalizedArguments = ($SuppliedArguments -replace '\s+', ' ').Trim()
    $resolvedActionId = switch ($scriptName) {
        '00_Update-Scripts-FromShare.ps1'           { 'UpdateScripts' }
        '01_Enable_Windows_Update_Services.ps1'     { 'EnableWindowsUpdateServices' }
        '02_Remove_User_Profiles.ps1'               { 'RemoveUserProfiles' }
        '03_Weekend_Apps_Update.ps1'                { 'WeekendAppsUpdate' }
        '04_Sunday_Lab_Application_Maintenance.ps1' { 'SundayLabApplicationMaintenance' }
        '05_Weekend_HP_Drivers_Update.ps1'          { 'VendorDriverUpdate' }
        '06_Weekend_Windows_Updates.ps1'            { 'WindowsUpdatePass' }
        '07_Force_Reboot_Install_Updates.ps1'       { 'ForceRebootInstallUpdates' }
        '08_System_Repair.ps1'                      { 'SystemRepairWeekly' }
        '09_Disable_Windows_Update_Services.ps1'    { 'DisableWindowsUpdateServices' }
        '10_Sync_System_Time.ps1'                   { 'SyncSystemTime' }
        '14_Endpoint_Health_Inventory.ps1'          { 'EndpointHealthInventory' }
        '15_Sunday_Update_Closeout.ps1'            { if ($normalizedArguments -eq '-VerifyOnly') { 'SundayUpdateCloseoutVerify' } else { 'SundayUpdateCloseoutPass' } }
        default { throw "Legacy script is not allowlisted: $scriptName" }
    }

    if ($scriptName -eq '08_System_Repair.ps1') {
        if ($normalizedArguments -ne '-AutoRepairOnDetection') {
            throw 'Legacy SystemRepairWeekly requires -AutoRepairOnDetection as the only argument.'
        }
    }
    elseif ($scriptName -eq '15_Sunday_Update_Closeout.ps1') {
        if ($normalizedArguments -notin @('', '-VerifyOnly')) {
            throw 'Legacy closeout arguments must be empty or exactly -VerifyOnly.'
        }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($normalizedArguments)) {
        throw "Legacy arguments are not approved for $scriptName."
    }

    return $resolvedActionId
}

if ($script:LegacyInvocation) {
    $ActionId = Resolve-LegacyActionId -SuppliedPath $TargetScript -SuppliedArguments $TargetArguments
}

function Write-LauncherLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR')][string]$Level = 'INFO'
    )

    $line = '[{0}] [{1}] [{2}] [CorrelationId:{3}] [ActionId:{4}] {5}' -f `
        (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'),
        $env:COMPUTERNAME,
        $Level,
        $script:RunCorrelationId,
        $ActionId,
        $Message

    if ($script:WorkingLogPath) {
        Add-Content -LiteralPath $script:WorkingLogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    }

    $color = switch ($Level) {
        'OK'    { 'Green' }
        'WARN'  { 'Yellow' }
        'ERROR' { 'Red' }
        default { 'Cyan' }
    }
    Write-Host $line -ForegroundColor $color
}

function Get-AllowedAction {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)

    if (-not $actionCatalog.ContainsKey($Id)) {
        throw "ActionId is not allowlisted: $Id"
    }

    $definition = $actionCatalog[$Id]
    $leafName = [IO.Path]::GetFileName([string]$definition.ScriptName)
    if ($leafName -ne [string]$definition.ScriptName) {
        throw "Invalid internal allowlist entry for $Id. ScriptName must be a leaf name."
    }

    return $definition
}

function Get-SundayDiskArguments {
    param([Parameter(Mandatory)]$Definition)
    if (!$SundaySpotFix) { return }
    if ($Force -or $script:LegacyInvocation -or $QueueResume -or $QueueSlot -ne '0615' -or
        $ActionId -ne 'SystemRepairWeekly' -or $Definition.ScriptName -ne '08_System_Repair.ps1' -or
        !$script:Lock -or !$script:QueueGate -or !$script:Ticket -or
        $script:Ticket.State -ne 'Running' -or $script:Ticket.Slot -ne '0615' -or
        $script:Ticket.Action -ne 'SystemRepairWeekly' -or $script:Ticket.Date -ne $script:QueueDay -or
        $script:Ticket.RunId -ne $script:RunId -or $script:Ticket.Boot -ne $script:BootStamp) {
        throw 'Scheduled disk permission rejected. Check the Sunday queue ticket and locks.'
    }
    $now = Get-Date
    if ($now.DayOfWeek -ne 'Sunday' -or $now.TimeOfDay -lt [timespan]'06:15:00' -or
        $now.ToString('yyyy-MM-dd') -ne $script:QueueDay -or !(Test-ComptonQueueDay)) {
        throw 'Scheduled disk permission rejected outside the Sunday slot.'
    }
    # The launcher owns the argument list. No arbitrary task arguments are forwarded.
    if (($Definition.FixedArguments -join ' ') -cne '-AutoRepairOnDetection' -or
        ($Definition.SundayDiskArguments -join ' ') -cne '-AllowDiskRepair -ConfirmThawedMaintenanceWindow') {
        throw 'Unexpected Sunday disk argument list.'
    }
    return @($Definition.SundayDiskArguments) + @('-SundayRepairDate', $script:QueueDay)
}

function Get-ChildArguments {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Definition,
        [Parameter(Mandatory)][string]$TargetPath
    )

    $arguments = New-Object System.Collections.Generic.List[string]
    foreach ($value in @('-NoLogo','-NoProfile','-NonInteractive','-ExecutionPolicy','Bypass','-File',$TargetPath)) {
        $arguments.Add([string]$value) | Out-Null
    }
    foreach ($value in @($Definition.FixedArguments)) {
        $arguments.Add([string]$value) | Out-Null
    }

    if ([string]$Definition.Kind -eq 'Remediation') {
        if ([string]::IsNullOrWhiteSpace($FindingFingerprint)) {
            throw "FindingFingerprint is required for remediation ActionId $ActionId."
        }

        foreach ($value in @(
            '-CorrelationId', $script:RunCorrelationId,
            '-FindingFingerprint', $FindingFingerprint.ToLowerInvariant(),
            '-AttemptNumber', [string]$AttemptNumber
        )) {
            $arguments.Add([string]$value) | Out-Null
        }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($FindingFingerprint)) {
        throw 'FindingFingerprint can be supplied only for an allowlisted remediation action.'
    }

    if ($Force) {
        $forceTokens=$null;$forceErrors=$null
        $forceAst=[Management.Automation.Language.Parser]::ParseFile($TargetPath,[ref]$forceTokens,[ref]$forceErrors)
        if ($forceErrors.Count -or -not @($forceAst.ParamBlock.Parameters | Where-Object {$_.Name.VariablePath.UserPath -ieq 'Force'}).Count) {
            throw 'Manual Force requires the updated target script with an explicit Force parameter.'
        }
        $arguments.Add('-Force') | Out-Null
    }
    return [string[]]$arguments.ToArray()
}

try {
    $definition = Get-AllowedAction -Id $ActionId
    $script:TargetScriptName = [string]$definition.ScriptName
    $targetPath = Join-Path $script:Root $script:TargetScriptName
    $resolvedRoot = [IO.Path]::GetFullPath($script:Root).TrimEnd('\')
    $resolvedTarget = [IO.Path]::GetFullPath($targetPath)
    $expectedParent = [IO.Path]::GetDirectoryName($resolvedTarget).TrimEnd('\')
    if ($expectedParent -ine $resolvedRoot) {
        throw "Resolved target escaped the approved script root: $resolvedTarget"
    }

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName ("Launcher-{0}.ps1" -f $ActionId) `
        -LogRoot $script:LogRoot `
        -StagingRoot $maintenanceConfig.LogStagingRoot `
        -ComputerName $env:COMPUTERNAME `
        -Timestamp $script:StartTime
    $script:WorkingLogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath

    Write-LauncherLog "Starting allowlisted action. RunId=$($script:RunId); Target=$($script:TargetScriptName); Kind=$($definition.Kind)." 'INFO'
    if ($script:LegacyInvocation) {
        Write-LauncherLog 'Accepted a legacy scheduled-task invocation after exact allowlist translation; run Register-Tasks_SYSTEM.ps1 to migrate this task to ActionId.' 'WARN'
    }
    Write-MaintenanceEvent -EventId 1000 -Message ("Starting ActionId={0}; Target={1}; RunId={2}; CorrelationId={3}" -f `
        $ActionId, $script:TargetScriptName, $script:RunId, $script:RunCorrelationId) | Out-Null

    if (-not (Test-Path -LiteralPath $resolvedTarget -PathType Leaf)) {
        throw "Allowlisted target script is missing: $resolvedTarget"
    }

    if ($ActionId -eq 'EndpointHealthInventoryPeriodic') {
        $source = Get-Content -LiteralPath $resolvedTarget -Raw -ErrorAction Stop
        if (-not $source.Contains('[switch]$InventoryOnly')) { throw 'Periodic reporting requires Script 14 v1.10.0 or newer.' }
        if (-not @($policy.Scripts | Where-Object Name -eq 'EndpointHealthInventory.Periodic').Count) {
            throw 'Periodic reporting requires its explicit policy entry.'
        }
    }

    if ($ActionId -eq 'SystemRepairWeekly') {
        Assert-OnlineRepairTarget -Path $resolvedTarget
    }

    if ($Force) { Write-LauncherLog 'Manual Force requested: calendar gates bypassed; dependency checks, execution locks and child-specific protections remain.' 'WARN' }
    $windowPolicyName = if ($ActionId -eq 'EndpointHealthInventoryPeriodic') { 'EndpointHealthInventory.Periodic' } else { $script:TargetScriptName }
    $window = Test-MaintenanceWindow -ScriptName $windowPolicyName -Policy $policy
    if (-not $Force -and -not $window.Allowed) {
        $script:Status = 'OutsideMaintenanceWindow'
        $script:ExitCode = 20
        Write-LauncherLog $window.Reason 'WARN'
        throw [System.OperationCanceledException]::new($window.Reason)
    }

    $dependencies = Test-MaintenanceDependencies -ScriptName $script:TargetScriptName -Policy $policy
    $dependencies=Wait-ComptonDependency414 $dependencies
    foreach ($dependency in @($dependencies.Results)) {
        Write-LauncherLog ("Dependency {0}:{1}; Passed={2}; Required={3}" -f `
            $dependency.Type, $dependency.Value, $dependency.Passed, $dependency.Required) `
            $(if ($dependency.Passed) { 'INFO' } else { 'WARN' })
    }
    if (-not $dependencies.Passed) {
        $script:Status = 'DependencyFailure'
        $script:ExitCode = 2
        throw 'Required dependency validation failed.'
    }

    $childArguments = Get-ChildArguments -Definition $definition -TargetPath $resolvedTarget
    # 2.3.10: the policy interval is a heartbeat for scheduled waits.
    # Script 15 retains its own lock so child actions can use the ordinary lock.
    $lockName = if ($definition.Kind -eq 'Coordinator') {
        'Global\Compton_SundayUpdateCloseout'
    } else { 'Global\Compton_MaintenanceExecution' }
    $canQueue = !$Force -and $definition.Kind -in @('ScheduledMaintenance','Coordinator','Reporting')
    $timer413 = [System.Diagnostics.Stopwatch]::StartNew()
    while ($true) {
        try {
            $script:Lock = Enter-MaintenanceExecutionLock -Name $lockName -TimeoutSeconds ([int]$policy.ExecutionLockTimeoutSeconds) -ErrorAction Stop
            break
        } catch {
            if ($_.Exception.Message -notlike '*Timed out waiting for maintenance execution lock*') { throw }
            $script:Waits412++
            $script:WaitSeconds413 = [math]::Round($timer413.Elapsed.TotalSeconds,1)
            if (!$canQueue) {
                $script:Status='DeferredLockBusy'
                $script:ExitCode=20
                Write-LauncherLog "DeferredLockBusy: $lockName is busy. Target did not start." 'WARN'
                throw [System.OperationCanceledException]::new('DeferredLockBusy: lock busy')
            }
            $policy = Get-MaintenancePolicy -Path $policyPath -ErrorAction Stop
            $window = Test-MaintenanceWindow -ScriptName $windowPolicyName -Policy $policy
            if (!$window.Allowed -or ($script:Ticket -and !(Test-ComptonQueueDay))) {
                $script:Status='OutsideMaintenanceWindow'
                $script:ExitCode=20
                Write-LauncherLog "WAIT_EXPIRED | $($window.Reason) | Target did not start." 'WARN'
                throw [System.OperationCanceledException]::new($window.Reason)
            }
            Write-LauncherLog "WAITING | Lock=$lockName | Seconds=$script:WaitSeconds413 | Target=$script:TargetScriptName" 'INFO'
        }
    }
    $timer413.Stop()
    $script:WaitSeconds413 = [math]::Round($timer413.Elapsed.TotalSeconds,1)
    $script:Granted412=[datetime]::UtcNow.ToString('o')
    Write-LauncherLog "LOCK_ACQUIRED | Lock=$lockName | WaitSeconds=$script:WaitSeconds413 | Target=$script:TargetScriptName" 'INFO'
    if ($canQueue) {
        $policy = Get-MaintenancePolicy -Path $policyPath -ErrorAction Stop
        $window = Test-MaintenanceWindow -ScriptName $windowPolicyName -Policy $policy
        if (!$window.Allowed -or ($script:Ticket -and !(Test-ComptonQueueDay))) {
            $script:Status='OutsideMaintenanceWindow'
            $script:ExitCode=20
            Write-LauncherLog $window.Reason 'WARN'
            throw [System.OperationCanceledException]::new($window.Reason)
        }
        $dependencies = Test-MaintenanceDependencies -ScriptName $script:TargetScriptName -Policy $policy -ErrorAction Stop
        if (!$dependencies.Passed) {
            $script:Status='DependencyFailure'
            $script:ExitCode=2
            throw 'Required dependency validation failed after lock acquisition.'
        }
        if (!(Test-Path -LiteralPath $resolvedTarget -PathType Leaf)) {throw 'Target no longer available after lock acquisition.'}
        if ($ActionId -eq 'SystemRepairWeekly') {
            Assert-OnlineRepairTarget -Path $resolvedTarget
        }
    }
    if ($script:Ticket) {Trace-Volume4153 Before $QueueSlot}
    if ($script:Ticket -or ($ActionId -ne 'EndpointHealthInventoryPeriodic' -and $script:TargetScriptName -match '^(01|03|05|06|07|08|15|16)_' -and !$Force)) { $script:Before412=Get-Checkpoint412 }
    if ($script:Before412 -and $ActionId -eq 'ForceRebootInstallUpdates') {
        try {
            $pre=[ordered]@{'@timestamp'=$script:Before412.Utc;ComputerName=$env:COMPUTERNAME;EventType='endpoint.filesystem';ScriptName=$script:TargetScriptName;RunId=$script:RunId;Filesystem410=($script:Before412 | ConvertTo-Json -Compress)}
            Write-MaintenanceTelemetry -Record $pre
        } catch {Write-LauncherLog 'Pre-reboot checkpoint could not be written.' 'WARN'}
    }
    # A wait for either mutex must not carry execution past the approved window.
    $window = Test-MaintenanceWindow -ScriptName $windowPolicyName -Policy $policy
    if (-not $Force -and -not $window.Allowed) {
        $script:Status = 'OutsideMaintenanceWindow'
        $script:ExitCode = 20
        Write-LauncherLog $window.Reason 'WARN'
        throw [System.OperationCanceledException]::new($window.Reason)
    }

    if ($script:Ticket) {
        if (!(Test-ComptonQueueDay)) {
            $script:Status='OutsideMaintenanceWindow'
            $script:ExitCode=20
            throw [System.OperationCanceledException]::new('Sunday queue closed')
        }
        if($script:Before412){$script:Ticket | Add-Member NoteProperty Before414 $script:Before412.State -Force}
        if($ActionId -eq 'WindowsUpdatePass'){$env:COMPTON_SCAN414=([guid]::NewGuid().ToString('N'))}
        $script:Ticket.RunId=$script:RunId
        $script:Ticket.Boot=$script:BootStamp
        Save-ComptonTicket $script:Ticket Running 'Handed to allowlisted launcher'
    }
    $powerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if ($Force) {
        $liveRoot=Join-Path $env:ProgramData 'Compton\TechConsole\LiveLogs'
        if (-not (Test-Path -LiteralPath $liveRoot)) { New-Item -Path $liveRoot -ItemType Directory -Force | Out-Null }
        $acl=New-Object Security.AccessControl.DirectorySecurity
        $acl.SetAccessRuleProtection($true,$false)
        foreach($sid in @('S-1-5-18','S-1-5-32-544')) {
            $identity=New-Object Security.Principal.SecurityIdentifier($sid)
            $rule=New-Object Security.AccessControl.FileSystemAccessRule($identity,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
            $acl.AddAccessRule($rule)
        }
        Set-Acl -LiteralPath $liveRoot -AclObject $acl -ErrorAction Stop
        Get-ChildItem -LiteralPath $liveRoot -Filter '*-TechConsole-*.log' -File -ErrorAction SilentlyContinue | Where-Object {$_.LastWriteTime -lt (Get-Date).AddDays(-14)} | Remove-Item -Force -ErrorAction SilentlyContinue
        $livePrefix=Join-Path $liveRoot ('{0}-TechConsole-{1}-{2}' -f $env:COMPUTERNAME,$ActionId,$script:RunId)
        $stdout=$livePrefix+'.stdout.log';$stderr=$livePrefix+'.stderr.log'
        Write-LauncherLog ('Live stdout: '+$stdout+'; stderr: '+$stderr) 'INFO'
        # Fixed allowlisted arguments only; -File paths cannot contain quotes.
        $quotedArguments=@($childArguments | ForEach-Object { '"'+([string]$_)+'"' }) -join ' '
        $process=Start-Process -FilePath $powerShellExe -ArgumentList $quotedArguments -RedirectStandardOutput $stdout -RedirectStandardError $stderr -PassThru -WindowStyle Hidden
        try {
            $null=$process.Handle
            $process.WaitForExit()
            $process.Refresh()
            $childCode=$process.ExitCode
            if ($null -eq $childCode) {throw 'Manual child exited without a readable exit code.'}
            $script:ExitCode=[int]$childCode
        }
        finally { $process.Dispose() }
    } else {
        if($script:Ticket){
            try{$script:WritePair4183=[ordered]@{Before=(Get-NvmeWrite4183);After=$null}}catch{$script:WritePair4183=$null}
        }
        if ($SundaySpotFix) {
            $childArguments = @($childArguments) + @(Get-SundayDiskArguments -Definition $definition)
            Write-LauncherLog 'Sunday 0615 disk policy enabled. Script 08 checks the maintenance window and live protection before each operation. Full offline repair disabled.' 'INFO'
        }
        $global:LASTEXITCODE=$null
        & $powerShellExe @childArguments
        $childCode=$global:LASTEXITCODE
        if ($null -eq $childCode) {throw 'Scheduled child exited without a readable exit code.'}
        $script:ExitCode=[int]$childCode
        if($script:WritePair4183){
            try{$script:WritePair4183.After=Get-NvmeWrite4183}catch{Write-Warning 'No final NVMe reading'}
        }
    }
    if ($script:Ticket){
        Trace-Volume4153 After $QueueSlot
    }
    if ($script:Before412) { $script:After412=Get-Checkpoint412 }
    $script:Status=Get-LauncherOutcome -Id $ActionId -Code $script:ExitCode
    if ($script:Status -eq 'Failed') { $script:FailureMessage="$($script:TargetScriptName) returned exit $($script:ExitCode). Review its latest report and log." }

    Write-LauncherLog "Target completed. ExitCode=$($script:ExitCode); Status=$($script:Status)." `
        (Get-OutcomeLevel $script:Status)
}
catch [System.OperationCanceledException] {
    $script:FailureMessage = $_.Exception.Message
    if ($script:Status -eq 'CriticalFailure') {
        $script:Status = 'OutsideMaintenanceWindow'
        $script:ExitCode = 20
    }
}
catch {
    $script:FailureMessage = $_.Exception.Message
    if ($script:Status -eq 'CriticalFailure') {
        $script:Status='Failed'
        if ($script:ExitCode -eq 0) {$script:ExitCode=3}
    }
    try { Write-LauncherLog $script:FailureMessage 'ERROR' } catch {}
}
finally {
    if ($script:Ticket) {
        try {
            $result=if ($script:Status -eq 'OutsideMaintenanceWindow') {'Expired'}
            elseif ($script:Status -eq 'Success') {'Completed'}
            elseif ($script:Status -eq 'SuccessWithWarnings') {'Warning'}
            elseif ($script:Status -eq 'RebootRequired') {'RestartReported'}
            else {'Failed'}
            if ($script:After412){$script:Ticket | Add-Member NoteProperty After414 $script:After412.State -Force}
            if ($ActionId -eq 'WindowsUpdatePass' -and $env:COMPTON_SCAN414 -match '^[0-9a-f]{32}$') {
                try {
                    $retryPath=Join-Path $script:QueueDir ($env:COMPTON_SCAN414+'.retry')
                    if([IO.File]::Exists($retryPath)){
                        $script:Ticket | Add-Member NoteProperty Scan414 @([IO.File]::ReadAllLines($retryPath)) -Force
                    }
                } catch {Write-Warning 'Scan retry history unavailable'}
            }
            Save-ComptonTicket $script:Ticket $result "$($script:Status) exit $($script:ExitCode)"
        } catch { Write-Warning "Queue final record failed: $($_.Exception.Message)" }
    }
    if ($script:Lock) {
        Exit-MaintenanceExecutionLock -Lock $script:Lock
        try { Write-LauncherLog ('Execution lock released: {0}' -f $script:Lock.Name) 'INFO' } catch {}
    }

    $ended = Get-Date
    $record = [pscustomobject][ordered]@{
        '@timestamp'      = $ended.ToUniversalTime().ToString('o')
        EventType         = 'maintenance.launcher'
        SundaySlot        = $QueueSlot
        Checkpoint412     = (@{Before=$script:Before412;After=$script:After412;Granted=$script:Granted412;WaitSeconds=$script:WaitSeconds413;Timeouts=$script:Waits412} | ConvertTo-Json -Depth 5 -Compress)
        SchemaVersion     = '2.0'
        ComputerName      = $env:COMPUTERNAME
        ScriptName        = $script:ScriptName
        ScriptVersion     = $script:ScriptVersion
        ActionId          = $ActionId
        ActionKind        = if ($actionCatalog.ContainsKey($ActionId)) { [string]$actionCatalog[$ActionId].Kind } else { $null }
        TargetScriptName  = $script:TargetScriptName
        FindingFingerprint = if ($FindingFingerprint) { $FindingFingerprint.ToLowerInvariant() } else { $null }
        AttemptNumber     = if ($actionCatalog.ContainsKey($ActionId) -and [string]$actionCatalog[$ActionId].Kind -eq 'Remediation') { $AttemptNumber } else { $null }
        ForceRequested    = [bool]$Force
        LegacyInvocation  = $script:LegacyInvocation
        RunId             = $script:RunId
        CorrelationId     = $script:RunCorrelationId
        Status            = $script:Status
        ExitCode          = $script:ExitCode
        StartTime         = $script:StartTime.ToUniversalTime().ToString('o')
        EndTime           = $ended.ToUniversalTime().ToString('o')
        DurationSeconds   = [math]::Round(($ended - $script:StartTime).TotalSeconds, 3)
        FailureMessage    = $script:FailureMessage
        FrameworkVersion  = (Get-MaintenanceConfiguration).FrameworkVersion
        PolicyVersion     = [string]$policy.PolicyVersion
        TextLogPath       = $script:PublishedLogPath
        LastCheckIn       = $ended.ToUniversalTime().ToString('o')
    }

    try { Write-MaintenanceTelemetry -Record $record -ErrorAction Stop | Out-Null }
    catch { Write-Warning "Launcher telemetry failed. $($_.Exception.Message)" }
    try { Publish-MaintenanceFleetStatus -Record $record -StatusRoots @($policy.FleetStatusRoots) -ErrorAction Stop | Out-Null }
    catch { Write-Warning "Fleet status publication failed. $($_.Exception.Message)" }

    $eventType=if ($script:Status -eq 'Success') {'Information'} elseif ((Get-OutcomeLevel $script:Status) -eq 'ERROR') {'Error'} else {'Warning'}
    $eventId = if ($script:ExitCode -eq 0) { 1001 } elseif ($script:Status -eq 'OutsideMaintenanceWindow') { 1700 } elseif ($script:Status -eq 'DependencyFailure') { 1800 } else { 1900 }
    try {
        Write-MaintenanceEvent -EventId $eventId -EntryType $eventType `
            -Message ("ActionId={0} completed. Target={1}; Status={2}; ExitCode={3}; RunId={4}; CorrelationId={5}; Failure={6}" -f `
                $ActionId, $script:TargetScriptName, $script:Status, $script:ExitCode,
                $script:RunId, $script:RunCorrelationId, $script:FailureMessage) | Out-Null
    }
    catch {}

    if ($script:LogSession) {
        try {
            Write-LauncherLog ("Finalizing launcher. Status={0}; ExitCode={1}." -f $script:Status, $script:ExitCode) `
                (Get-OutcomeLevel $script:Status)
            $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession
            if (-not $publishResult.Published) {
                Write-Warning "Completed launcher log remains in staging: $($publishResult.Path)"
            }
        }
        catch {
            Write-Warning "Failed to publish the completed launcher log: $($_.Exception.Message)"
        }
    }
}

} finally {
    if ($script:QueueGate) {$script:QueueGate.Dispose();$script:QueueGate=$null}
}
exit $script:ExitCode
