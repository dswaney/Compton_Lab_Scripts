# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
#requires -RunAsAdministrator
# ScriptName:    Register-Tasks_SYSTEM.ps1
# ScriptVersion: 4.16.6
# WeeklyDiskMode: SundaySpotFix
# Changes: Opt Sunday 06:15 into verified SpotFix using the fixed launcher action.
# LastUpdated:   2026-12-22
# Write sampling 4.18.6 - disabled in this reference
<#
.SYNOPSIS
    Reconciles Compton College managed scheduled tasks under SYSTEM.

.DESCRIPTION
    Creates missing tasks and updates only tasks whose managed properties differ.
    Leaves unrelated and Microsoft tasks untouched. Writes structured task
    reconciliation telemetry for Elastic.

.NOTES
    ScriptName:    Register-Tasks_SYSTEM.ps1
    ScriptVersion: 4.16.6
    Change: Replaces seven standalone weekly tasks with combined script 04, removes
            tasks that reference retired scripts, and refactors Sunday timing.
    LastUpdated:   2026-12-22
    Changes:       v4.16.6 authorizes SpotFix for Sunday queue slot 0615 only.
                   v4.16.5 keeps the Sunday 06:15 repair slot with -AutoRepairOnDetection only.
                   v4.16.4 checks all four Monday tasks and narrows cleanup.
                   v4.14.0 adds a staggered Monday-Saturday reporting task and -InventoryReportingOnly.
                   v4.13.0 merges the production timetable and fixed closeout actions.
                   Use full registration to preserve the complete Sunday queue.
    Changes:       v4.11.0 registers launcher actions by fixed ActionId and rejects
                   any script/argument combination outside the launcher allowlist.
                   v4.10.0 runs script 08 with -AllowCopilotRemoval after the
                   application and Windows Update stages so Copilot packages
                   restored during maintenance are removed before inventory.
                   v4.9.0 replaces the script 16 startup trigger with a Monday
                   7:00 AM weekly trigger and enables StartWhenAvailable so a
                   computer runs the check after a missed scheduled start.
                   Script 16 runs directly and publishes an explicit
                   Installed=false state for computers without Deep Freeze so
                   the latest-state dashboard can exclude them accurately.
    Changes:       v4.8.0 removes the standalone script 12 task because System
                   Restore is now the first section of consolidated script 04.
                   Script 04 runs before script 03 so the restore point remains
                   a pre-maintenance checkpoint. The remaining weekly tasks are
                   renumbered and superseded task names are removed.
    Changes:       v4.7.0 confirms only consolidated script 04 is scheduled for
                   the retired application/configuration sections. Retired
                   filenames remain only in cleanup safeguards that remove stale tasks.
    Changes:       v4.6.0 adds the combined weekly lab maintenance task and cleans up retired tasks.
    Changes:       v4.5.0 adds the weekly Stellarium Location Services task.
    Changes:       v4.4.0 adds weekly browser-homepage and Honorlock policy tasks.
    Changes:       v4.3.1 uses Maintenance.Framework v2.4 staged text logging and removes generic-list ToArray telemetry conversions.
    Designed for:  Windows PowerShell 5.1
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ScriptsRoot = 'C:\Scripts',
    [string]$TaskPath = '\',
    [string]$LogDirectory = 'C:\Logs',
    [switch]$WritePilotSample,
    [switch]$WritePilotOnly,
    [switch]$VerificationOnly,
    [switch]$SundayWifiReconnect,
    [switch]$SystemRepairOnly = $false,
    [switch]$InventoryReportingOnly = $false
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$modeCount=0
foreach ($mode in @($WritePilotSample,$WritePilotOnly,$SundayWifiReconnect,$VerificationOnly,$SystemRepairOnly,$InventoryReportingOnly)) {
    if ($mode) { $modeCount++ }
}
if ($modeCount -gt 1) {throw 'Select one registration or runtime mode per invocation.'}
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

# Write activity pilot 4.18.6. Never accept remote arguments for the sampling payload.
$pilotHosts4186=@()
$pilotEnabled4186=$false
$pilotTask4186='Compton. SSD Write Pilot 4.18.6'
$pilotMarker4186='Compton write pilot 4.18.6 - 120 seconds every 15 minutes'
function Invoke-WritePilot4186 {
    Set-StrictMode -Off
    $Seconds=120
    $Publish=$true
$ErrorActionPreference='Stop'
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
function Get-Physical4185 {
 try {
  $p=Get-CimInstance Win32_PerfRawData_PerfDisk_PhysicalDisk -Filter "Name='_Total'" -OperationTimeoutSec 5
  if($null -ne $p.DiskWriteBytesPersec){return [decimal]$p.DiskWriteBytesPersec}
 } catch {}
}
function Get-Processes4185 {
 $table=@{}
 foreach($p in Get-CimInstance Win32_Process -Property Name,CreationDate,ProcessId,WriteTransferCount -OperationTimeoutSec 10){
  if($null -eq $p.CreationDate -or $null -eq $p.WriteTransferCount){continue}
  $name=[string]$p.Name
  if($name -notmatch '^[a-zA-Z0-9][a-zA-Z0-9_ .()+-]{0,99}$'){$name='Other image'}
  $table["$($p.ProcessId)|$($p.CreationDate.Ticks)"]=@($name,[decimal]$p.WriteTransferCount,$p.CreationDate.ToUniversalTime())
 }
 return $table
}
if($Publish){Import-Module 'C:\Scripts\Maintenance.Framework.psm1' -DisableNameChecking}
$before=Get-NvmeWrite4183
$d0=Get-Physical4185
$start=[datetime]::UtcNow
$prev=Get-Processes4185
$totals=@{}
$timer=[Diagnostics.Stopwatch]::StartNew()
$polls=0
while($timer.Elapsed.TotalSeconds -lt $Seconds){
 Start-Sleep -Milliseconds ([int][math]::Max(1,[math]::Min(10000,1000*($Seconds-$timer.Elapsed.TotalSeconds))))
 $cur=Get-Processes4185
 foreach($k in $cur.Keys){
  $name,$value,$born=$cur[$k]
  if($prev.ContainsKey($k)){$delta=$value-$prev[$k][1]}
  elseif($born -ge $start){$delta=$value}
  else{continue}
  if($delta -gt 0){if(!$totals.ContainsKey($name)){$totals[$name]=0};$totals[$name]+=$delta}
 }
 $prev=$cur
 $polls++
}
$end=[datetime]::UtcNow
$d1=Get-Physical4185
$after=Get-NvmeWrite4183
$disk=$null
if($null -ne $d0 -and $null -ne $d1 -and $d1 -ge $d0){$disk=$d1-$d0}
$drives=@()
foreach($a in $after.Drives){
 $matchesBefore=@($before.Drives|Where-Object {$_.Key -eq $a.Key})
 if($matchesBefore.Count -eq 1 -and $a.Units -ge $matchesBefore[0].Units){
  $drives+=@([ordered]@{Key=$a.Key;Units=$a.Units-$matchesBefore[0].Units})
 }
}
$top=@($totals.GetEnumerator()|Sort-Object Value -Descending|Select-Object -First 15|ForEach-Object{[pscustomobject]@{Image=$_.Key;Bytes=$_.Value}})
$event=[ordered]@{'@timestamp'=$end.ToString('o');ComputerName=$env:COMPUTERNAME;EventType='endpoint.write.sample';ScriptName='WritePilot4186.ps1';ScriptVersion='4.18.6';RunId=[guid]::NewGuid().Guid;StartTime=$start.ToString('o');EndTime=$end.ToString('o');WriteSample4183=(ConvertTo-Json -InputObject $top -Compress);WriteWindow4185=([ordered]@{Disk=$disk;Drives=$drives;Polls=$polls}|ConvertTo-Json -Compress -Depth 6)}
if($Publish){Write-CheckedTelemetryLine -Path 'C:\Logs\Maintenance-Telemetry.ndjson' -JsonLine ($event|ConvertTo-Json -Compress) -ErrorAction Stop|Out-Null}
[pscustomobject]@{Computer=$env:COMPUTERNAME;EndUTC=$event.EndTime;DiskMB=if($null -ne $disk){[math]::Round($disk/1e6,2)};NVMePairs=$drives.Count;TopIO=($top|Select-Object -First 5|ForEach-Object{"$($_.Image) $([math]::Round($_.Bytes/1e6,1)) MB"}) -join ', ';PublishRequested=[bool]$Publish}
}
function Sync-WritePilot4186 {
    $name=$pilotTask4186
    $existing=@(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop | Where-Object {$_.TaskName -eq $name})
    if($existing.Count -and $existing[0].Description -ne $pilotMarker4186){throw 'Pilot task name already used by an unrelated task.'}
    if(!$pilotEnabled4186 -or (Get-Date) -ge [datetime]::new(2027,3,1)){
        if($existing.Count){Unregister-ScheduledTask -TaskPath '\' -TaskName $name -Confirm:$false -ErrorAction Stop}
        return 'Pilot retired'
    }
    if(!(Test-Path -LiteralPath 'C:\Scripts\Maintenance.Framework.psm1' -PathType Leaf)){throw 'Missing telemetry framework'}
    $exe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Scripts\Register-Tasks_SYSTEM.ps1" -WritePilotSample'
    $xml=@"
<Task version="1.3" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
 <RegistrationInfo><Description>$pilotMarker4186</Description></RegistrationInfo>
 <Triggers><CalendarTrigger>
  <Repetition><Interval>PT15M</Interval><Duration>P1D</Duration><StopAtDurationEnd>false</StopAtDurationEnd></Repetition>
  <StartBoundary>2026-12-01T00:00:00</StartBoundary><EndBoundary>2027-03-01T00:00:00</EndBoundary><Enabled>true</Enabled>
  <ScheduleByDay><DaysInterval>1</DaysInterval></ScheduleByDay>
 </CalendarTrigger></Triggers>
 <Principals><Principal id="System"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal></Principals>
 <Settings><MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
 <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries><StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
 <StartWhenAvailable>true</StartWhenAvailable><RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
 <Enabled>true</Enabled><WakeToRun>false</WakeToRun><ExecutionTimeLimit>PT5M</ExecutionTimeLimit><Priority>7</Priority></Settings>
 <Actions Context="System"><Exec><Command>$exe</Command><Arguments>$arguments</Arguments></Exec></Actions>
</Task>
"@
    function Test-PilotTask4186($task) {
        if(!$task){return $false}
        $a=@($task.Actions);$t=@($task.Triggers)
        return ($a.Count -eq 1 -and $a[0].Execute -eq $exe -and $a[0].Arguments -eq $arguments -and
            $t.Count -eq 1 -and $t[0].Enabled -and $t[0].DaysInterval -eq 1 -and ([datetime]$t[0].EndBoundary) -eq [datetime]::new(2027,3,1) -and
            $t[0].Repetition.Interval -eq 'PT15M' -and $t[0].Repetition.Duration -in 'P1D','PT24H' -and
            $task.Principal.UserId -in 'SYSTEM','S-1-5-18','NT AUTHORITY\SYSTEM' -and
            $task.Settings.Enabled -and $task.Settings.StartWhenAvailable -and !$task.Settings.WakeToRun -and
            $task.Settings.MultipleInstances -eq 'IgnoreNew' -and $task.Settings.ExecutionTimeLimit -eq 'PT5M')
    }
    if($existing.Count -and (Test-PilotTask4186 $existing[0])){return 'Pilot already registered'}
    if($existing.Count -and $existing[0].State -eq 'Running'){throw 'Pilot task busy. Retry registration after completion.'}
    Register-ScheduledTask -TaskPath '\' -TaskName $name -Xml $xml -Force -ErrorAction Stop | Out-Null
    if(!(Test-PilotTask4186 (Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction Stop))){throw 'Verify pilot registration in Task Scheduler.'}
    return 'Pilot registered'
}
if($WritePilotSample -or $WritePilotOnly){
    if($env:COMPUTERNAME -notin $pilotHosts4186){Write-Output 'Outside pilot';return}
    if($WritePilotSample){
        if(!$pilotEnabled4186 -or (Get-Date) -ge [datetime]::new(2027,3,1)){return}
        if($PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Measure and publish a write sample')){Invoke-WritePilot4186}
    }elseif($PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Reconcile write pilot task')){Sync-WritePilot4186}
    return
}

# Standalone startup action. It must work before the share or framework is available.
if ($SundayWifiReconnect) {
    if ((Get-Date).DayOfWeek -ne 'Sunday') { exit 0 }
    if (-not $PSCmdlet.ShouldProcess('EXAMPLE-WIFI', 'Check startup connectivity and reconnect if needed')) { return }
    $wifiLog = Join-Path $LogDirectory 'Sunday-WiFi-Reconnect.log'
    [IO.Directory]::CreateDirectory($LogDirectory) | Out-Null
    function Write-WifiResult([string]$Message) {
        Add-Content -LiteralPath $wifiLog -Value ("{0:s} [{1}] {2}" -f (Get-Date), $env:COMPUTERNAME, $Message)
    }
    Start-Sleep -Seconds 15
    $lastReason = 'No enabled Wi-Fi adapter found.'
    $nextConnect = [datetime]::MinValue
    $deadline = [datetime]::UtcNow.AddMinutes(2)
    do {
        if ((Get-Date).DayOfWeek -ne 'Sunday') { exit 0 }
        try {
            $physical = @(Get-NetAdapter -ErrorAction Stop | Where-Object { $_.HardwareInterface -and -not $_.Virtual })
            $wireless = @($physical | Where-Object {
                $_.InterfaceType -eq 71 -or $_.PhysicalMediaType -match '802[._]11|Wireless LAN' -or
                "$($_.Name) $($_.InterfaceDescription)" -match 'Wi[- ]?Fi|WLAN|Wireless LAN|802[.]11'
            })
            $wirelessIndices = @($wireless | ForEach-Object { $_.ifIndex })
            $wired = $physical | Where-Object {
                $_.Status -eq 'Up' -and $_.ifIndex -notin $wirelessIndices -and
                ($_.InterfaceType -eq 6 -or $_.PhysicalMediaType -eq '802.3')
            } | Select-Object -First 1
            if ($wired) { Write-WifiResult "Ethernet active on $($wired.Name)."; exit 0 }
            $wifi = $wireless | Where-Object { $_.Status -in 'Up','Disconnected' } |
                Sort-Object @{Expression={ $_.Status -eq 'Up' }; Descending=$true}, ifIndex | Select-Object -First 1
            if ($wifi) {
                if ($wifi.Status -eq 'Up') {
                    foreach ($source in '\\primary.example.invalid\ExampleScripts','\\backup.example.invalid\ExampleScripts') {
                        if (Test-Path -LiteralPath $source -ErrorAction SilentlyContinue) {
                            Write-WifiResult "Source accessible: $source ($($wifi.Name))."
                            exit 0
                        }
                    }
                    $lastReason = 'Wireless link up; Labscripts is not yet accessible.'
                }
                if ([datetime]::UtcNow -ge $nextConnect) {
                    Start-Service WlanSvc
                    $reply = & netsh.exe wlan connect name=EXAMPLE-WIFI ssid=EXAMPLE-WIFI "interface=$($wifi.Name)" 2>&1
                    $code = $LASTEXITCODE
                    $lastReason = "EXAMPLE-WIFI request on $($wifi.Name): exit $code. $($reply -join ' ')"
                    Write-WifiResult $lastReason
                    $nextConnect = [datetime]::UtcNow.AddSeconds(45)
                }
            }
        } catch { $lastReason = $_.Exception.Message }
        Start-Sleep -Seconds 5
    } while ([datetime]::UtcNow -lt $deadline)
    Write-WifiResult "Timed out. $lastReason"
    exit 1
}

$script:ScriptName       = 'Register-Tasks_SYSTEM.ps1'
$script:ScriptVersion    = '4.16.6'
$script:RunId            = [guid]::NewGuid().Guid
$script:StartTime        = Get-Date
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:TaskResults      = New-Object System.Collections.Generic.List[object]
$script:RemovedTasks     = New-Object System.Collections.Generic.List[string]
$script:MissingScripts   = New-Object System.Collections.Generic.List[string]
$script:Mutex            = $null
$script:MutexAcquired    = $false

$script:LogPath          = $null
$script:PublishedLogPath = $null
$script:LogSession       = $null
$script:NdjsonPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestPath = Join-Path $LogDirectory 'Register-Tasks_SYSTEM.latest.json'

$WindowsPowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

$verificationPlan=[ordered]@{Windows='03:00';Apps='03:30';Boot='04:00';Publish='04:30'}
function Assert-ScriptParameters([string]$Path,[string[]]$Required) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {throw "Missing task dependency $Path."}
    $tokens=$null;$errors=$null
    $ast=[Management.Automation.Language.Parser]::ParseFile($Path,[ref]$tokens,[ref]$errors)
    if ($errors.Count -or !$ast.ParamBlock) {throw "Invalid script or parameter block in $Path."}
    $params=@($ast.ParamBlock.Parameters | ForEach-Object {$_.Name.VariablePath.UserPath})
    foreach ($key in $Required) {if ($key -notin $params) {throw "Missing parameter -$key in $Path."}}
}
if (!$InventoryReportingOnly -and !$VerificationOnly) {
    if ($SystemRepairOnly) {
        throw 'Use full registration to preserve the Sunday queue for System Repair.'
    }

    # Check the coordinated release before reconciling any tasks.
    $repairScriptPath = Join-Path $ScriptsRoot '08_System_Repair.ps1'
    $repairContent = Get-Content -LiteralPath $repairScriptPath -Raw -ErrorAction Stop
    $launcherSource = Get-Content -LiteralPath (Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1') -Raw -ErrorAction Stop
    $onlineMode = '(?m)^# ComponentRepairMode: OnlineOnly[ \t]*\r?$'
    if ($repairContent -notmatch $onlineMode -or $launcherSource -notmatch $onlineMode) {
        throw 'Deploy the matching online-only Script 08 and launcher before updating tasks.'
    }

    $weeklyDiskMode = '(?m)^# WeeklyDiskMode: SundaySpotFix[ \t]*\r?$'
    if ($repairContent -notmatch $weeklyDiskMode -or $launcherSource -notmatch $weeklyDiskMode) {
        throw 'Deploy the matching SundaySpotFix Script 08 and launcher before registering tasks.'
    }

    # Closeout tasks require matching fixed launcher actions and servicing-only reboot support.
    if ($launcherSource -notmatch 'SundayUpdateCloseoutPass' -or $launcherSource -notmatch 'SundayUpdateCloseoutVerify' -or
        -not (Test-Path -LiteralPath (Join-Path $ScriptsRoot '15_Sunday_Update_Closeout.ps1') -PathType Leaf)) {
        throw 'Deploy the matching launcher, Script 07 servicing-only support, and Script 15 before reconciling closeout tasks.'
    }

    Assert-ScriptParameters (Join-Path $ScriptsRoot '07_Force_Reboot_Install_Updates.ps1') @('WindowsServicingOnly','StartupResume')
    Assert-ScriptParameters (Join-Path $ScriptsRoot '15_Sunday_Update_Closeout.ps1') @('VerifyOnly')
    Assert-ScriptParameters $repairScriptPath @('AutoRepairOnDetection','AllowDiskRepair','ConfirmThawedMaintenanceWindow','SundayRepairDate')
    Assert-ScriptParameters (Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1') @('ActionId','QueueSlot','QueueResume','QueueTaskPath','SundaySpotFix')
    if (!$launcherSource.Contains('function Send-QueueObservation413')) {throw 'Deploy the Sunday queue launcher before registration.'}
}
$inventoryPath=Join-Path $ScriptsRoot '14_Endpoint_Health_Inventory.ps1'
if (!$InventoryReportingOnly) {Assert-ScriptParameters $inventoryPath @('VerifyPhase')}
if (!$VerificationOnly) {
    $reportingLauncherSource = Get-Content -LiteralPath (Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1') -Raw -ErrorAction Stop
    if (!$reportingLauncherSource.Contains('EndpointHealthInventoryPeriodic')) {throw 'Deploy the periodic reporting launcher first.'}
    Assert-ScriptParameters $inventoryPath @('InventoryOnly')
}
$reconcileDescription=if ($VerificationOnly) {'Reconcile the four Monday verification tasks'} elseif ($InventoryReportingOnly) {'Reconcile only the periodic SYSTEM inventory reporting task'} else {'Reconcile all managed SYSTEM maintenance tasks'}
if (-not $PSCmdlet.ShouldProcess($TaskPath, $reconcileDescription)) {
    return
}

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot $ScriptsRoot -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Register-Tasks_SYSTEM.ps1 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        'Register-Tasks_SYSTEM.log',
        '*-Register-Tasks_SYSTEM-*.log'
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
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','ACTION','OK','WARN','ERROR')]
        [string]$Level = 'INFO'
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
    $line = '[{0}] [{1,-6}] {2}' -f $timestamp, $Level, $Message

    switch ($Level) {
        'WARN'  { $script:WarningCount++ }
        'ERROR' { $script:ErrorCount++ }
    }

    try {
        $activeLogDirectory = Split-Path -Parent $script:LogPath
        Ensure-Directory -Path $activeLogDirectory
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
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
    $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Normalize-TaskPath {
    param([Parameter(Mandatory)][string]$Path)

    $normalized = $Path.Trim()
    if ([string]::IsNullOrWhiteSpace($normalized)) { return '\' }
    if (-not $normalized.StartsWith('\')) { $normalized = '\' + $normalized }
    if (-not $normalized.EndsWith('\')) { $normalized += '\' }
    return $normalized
}

function Resolve-LauncherActionId {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [string]$ExtraArguments = ''
    )

    $scriptName = [IO.Path]::GetFileName($ScriptPath)
    $normalizedExtra = ($ExtraArguments -replace '\s+', ' ').Trim()
    $actionId = switch ($scriptName) {
        '00_Update-Scripts-FromShare.ps1'              { 'UpdateScripts' }
        '01_Enable_Windows_Update_Services.ps1'        { 'EnableWindowsUpdateServices' }
        '02_Remove_User_Profiles.ps1'                  { 'RemoveUserProfiles' }
        '03_Weekend_Apps_Update.ps1'                   { 'WeekendAppsUpdate' }
        '04_Sunday_Lab_Application_Maintenance.ps1'    { 'SundayLabApplicationMaintenance' }
        '05_Weekend_HP_Drivers_Update.ps1'             { 'VendorDriverUpdate' }
        '06_Weekend_Windows_Updates.ps1'               { 'WindowsUpdatePass' }
        '07_Force_Reboot_Install_Updates.ps1'          { 'ForceRebootInstallUpdates' }
        '08_System_Repair.ps1'                         { 'SystemRepairWeekly' }
        '09_Disable_Windows_Update_Services.ps1'       { 'DisableWindowsUpdateServices' }
        '10_Sync_System_Time.ps1'                      { 'SyncSystemTime' }
        '14_Endpoint_Health_Inventory.ps1'             { 'EndpointHealthInventory' }
        '15_Sunday_Update_Closeout.ps1'               { if ($normalizedExtra -eq '-VerifyOnly') { 'SundayUpdateCloseoutVerify' } else { 'SundayUpdateCloseoutPass' } }
        default { throw "Script is not present in the launcher allowlist: $scriptName" }
    }

    if ($scriptName -eq '08_System_Repair.ps1') {
        if ($normalizedExtra -ne '-AutoRepairOnDetection -AllowDiskRepair -ConfirmThawedMaintenanceWindow') {
            throw 'SystemRepairWeekly requires the three fixed Sunday detection, disk repair and thawed window switches.'
        }
    }
    elseif ($scriptName -eq '15_Sunday_Update_Closeout.ps1') {
        if ($normalizedExtra -notin @('', '-VerifyOnly')) {
            throw "Sunday closeout accepts only the fixed empty or -VerifyOnly argument set."
        }
    }
    elseif (-not [string]::IsNullOrWhiteSpace($normalizedExtra)) {
        throw "Arguments are not permitted for allowlisted action $actionId. Received: '$normalizedExtra'"
    }

    return $actionId
}

function Get-DesiredActionArguments {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [string]$ExtraArguments = ''
    )

    $launcherPath = Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1'
    $actionId = Resolve-LauncherActionId -ScriptPath $ScriptPath -ExtraArguments $ExtraArguments
    return ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -ActionId "{1}"' -f $launcherPath, $actionId)
}

function Get-TimeText {
    param($DateValue)
    try { return ([datetime]$DateValue).ToString('HH:mm') } catch { return $null }
}

function New-ManagedTaskPrincipal {
    New-ScheduledTaskPrincipal `
        -UserId 'SYSTEM' `
        -LogonType ServiceAccount `
        -RunLevel Highest
}

function New-ManagedTaskSettings {
    param([bool]$StartWhenAvailable = $false)

    $settings = New-ScheduledTaskSettingsSet `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit (New-TimeSpan -Hours 12) `
        -MultipleInstances IgnoreNew `
        -RestartCount 2 `
        -RestartInterval (New-TimeSpan -Minutes 5)

    $startWhenAvailableProperty = $settings.PSObject.Properties['StartWhenAvailable']
    if ($null -ne $startWhenAvailableProperty) {
        $settings.StartWhenAvailable = $StartWhenAvailable
    }
    elseif ($StartWhenAvailable) {
        throw 'This ScheduledTasks module does not expose StartWhenAvailable, which is required for the Deep Freeze weekly task.'
    }

    # On some Windows PowerShell 5.1 / ScheduledTasks module versions,
    # AllowDemandStart exists on the settings object but is not accepted as a
    # New-ScheduledTaskSettingsSet parameter.
    $allowDemandStartProperty = $settings.PSObject.Properties['AllowDemandStart']

    if ($null -ne $allowDemandStartProperty) {
        try {
            $settings.AllowDemandStart = $true
        }
        catch {
            Write-Log -Level WARN -Message "Unable to explicitly enable AllowDemandStart on the settings object: $($_.Exception.Message)"
        }
    }
    else {
        Write-Log -Level WARN -Message 'This ScheduledTasks module does not expose AllowDemandStart on the settings object. Continuing with compatible task settings.'
    }

    return $settings
}

function Read-TaskIndex4155([string]$FolderPath) {
    $map=@{}
    try {
        Get-ScheduledTask -TaskPath $FolderPath -TaskName '*' -ErrorAction Stop | ForEach-Object {
            if ($_.TaskPath -eq $FolderPath) {$map[$_.TaskName]=$_}
        }
    } catch {
        if ($_.FullyQualifiedErrorId -notlike 'CmdletizationQuery_NotFound*') {throw}
    }
    return $map
}
function Test-Manual4155($Task,[string]$ArgsText) {
    if (!$Task -or @(Test-CommonTaskProperties -ExistingTask $Task -ExpectedArguments $ArgsText).Count){return $false}
    if ($Task.Triggers -or $Task.Actions[0].WorkingDirectory -or $Task.Principal.LogonType -ne 'ServiceAccount'){return $false}
    $cfg=$Task.Settings
    return ($cfg.ExecutionTimeLimit -eq 'PT4H' -and !$cfg.WakeToRun -and !$cfg.RunOnlyIfIdle -and !$cfg.RunOnlyIfNetworkAvailable -and !$cfg.Hidden -and $cfg.Priority -eq 7)
}

function Test-CommonTaskProperties {
    param(
        [Parameter(Mandatory)]$ExistingTask,
        [Parameter(Mandatory)][string]$ExpectedArguments,
        [bool]$ExpectedStartWhenAvailable = $false
    )

    $issues = New-Object System.Collections.Generic.List[string]
    if (!$ExistingTask.Settings.Enabled) {[void]$issues.Add('Task disabled.')}
    foreach($tr in $ExistingTask.Triggers) {
        if(!$tr.Enabled){[void]$issues.Add('Disabled trigger.')}
        if($tr.PSObject.Properties['EndBoundary'] -and $tr.EndBoundary){[void]$issues.Add('Unexpected trigger expiration.')}
        if($tr.PSObject.Properties['Repetition'] -and $tr.Repetition -and $tr.Repetition.Interval -and $tr.Repetition.Interval -ne 'PT0S'){
            [void]$issues.Add('Unexpected trigger repetition.')
        }
    }
    $actions = @($ExistingTask.Actions)

    if ($actions.Count -ne 1) {
        [void]$issues.Add("Expected one action; found $($actions.Count).")
    } else {
        $action = $actions[0]
        if ([string]$action.Execute -ine $WindowsPowerShellExe) {
            [void]$issues.Add("Executable differs: $($action.Execute)")
        }
        if ([string]$action.Arguments -cne $ExpectedArguments) {
            [void]$issues.Add("Arguments differ: $($action.Arguments)")
        }
    }

    if ([string]$ExistingTask.Principal.UserId -notmatch '^(SYSTEM|NT AUTHORITY\\SYSTEM|S-1-5-18)$') {
        [void]$issues.Add("Principal differs: $($ExistingTask.Principal.UserId)")
    }
    if ([string]$ExistingTask.Principal.RunLevel -ne 'Highest') {
        [void]$issues.Add("Run level differs: $($ExistingTask.Principal.RunLevel)")
    }
    if ([bool]$ExistingTask.Settings.StartWhenAvailable -ne $ExpectedStartWhenAvailable) {
        [void]$issues.Add("Run-as-soon-as-possible-after-missed-start differs: $($ExistingTask.Settings.StartWhenAvailable)")
    }
    if ($ExistingTask.Settings.PSObject.Properties['AllowDemandStart'] -and !$ExistingTask.Settings.AllowDemandStart) {
        [void]$issues.Add('Run-on-demand is disabled.')
    }
    if ($ExistingTask.Settings.DisallowStartIfOnBatteries) {
        [void]$issues.Add('Task is blocked while on battery power.')
    }
    if ($ExistingTask.Settings.StopIfGoingOnBatteries) {
        [void]$issues.Add('Task stops when switching to battery power.')
    }
    if ([string]$ExistingTask.Settings.MultipleInstances -ne 'IgnoreNew') {
        [void]$issues.Add("Multiple-instance policy differs: $($ExistingTask.Settings.MultipleInstances)")
    }

    return $issues.ToArray()
}

function Test-WeeklyTaskMatches {
    param(
        [Parameter(Mandatory)]$ExistingTask,
        [Parameter(Mandatory)][string]$ExpectedArguments,
        [Parameter(Mandatory)][string]$StartTime,
        [ValidateSet('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday')]
        [string]$DayOfWeek = 'Sunday',
        [bool]$ExpectedStartWhenAvailable = $false
    )

    $issues = New-Object System.Collections.Generic.List[string]
    foreach ($issue in @(Test-CommonTaskProperties -ExistingTask $ExistingTask -ExpectedArguments $ExpectedArguments `
        -ExpectedStartWhenAvailable $ExpectedStartWhenAvailable)) {
        [void]$issues.Add($issue)
    }

    $triggers = @($ExistingTask.Triggers)
    if ($triggers.Count -ne 1) {
        [void]$issues.Add("Expected one weekly trigger; found $($triggers.Count).")
    } else {
        $trigger = $triggers[0]
        if ([string]$trigger.CimClass.CimClassName -notmatch 'Weekly') {
            [void]$issues.Add('Trigger is not weekly.')
        }
        $dayEnumValue = [DayOfWeek]([Enum]::Parse([DayOfWeek], $DayOfWeek, $true))
        $expectedDaysValue = 1 -shl [int]$dayEnumValue
        if ([int]$trigger.DaysOfWeek -ne $expectedDaysValue) {
            [void]$issues.Add("Weekly day differs: $($trigger.DaysOfWeek)")
        }
        if ([int]$trigger.WeeksInterval -ne 1) {
            [void]$issues.Add("Weeks interval differs: $($trigger.WeeksInterval)")
        }
        if ($trigger.PSObject.Properties['RandomDelay'] -and $trigger.RandomDelay -and $trigger.RandomDelay -ne 'PT0S') {
            [void]$issues.Add('Unexpected delay on a fixed weekly trigger.')
        }
        $actualTime = Get-TimeText -DateValue $trigger.StartBoundary
        if ($actualTime -ne $StartTime) {
            [void]$issues.Add("Start time differs: $actualTime")
        }
    }

    return $issues.ToArray()
}

function Test-TimeSyncTaskMatches {
    param(
        [Parameter(Mandatory)]$ExistingTask,
        [Parameter(Mandatory)][string]$ExpectedArguments,
        [Parameter(Mandatory)][string[]]$ExpectedTimes
    )

    $issues = New-Object System.Collections.Generic.List[string]
    foreach ($issue in @(Test-CommonTaskProperties -ExistingTask $ExistingTask -ExpectedArguments $ExpectedArguments)) {
        [void]$issues.Add($issue)
    }

    $triggers = @($ExistingTask.Triggers)
    if ($triggers.Count -ne $ExpectedTimes.Count) {
        [void]$issues.Add("Expected $($ExpectedTimes.Count) daily triggers; found $($triggers.Count).")
    }

    foreach ($trigger in $triggers) {
        if ([string]$trigger.CimClass.CimClassName -notmatch 'Daily') {
            [void]$issues.Add('One or more time-sync triggers are not daily.')
            break
        }
        if ([int]$trigger.DaysInterval -ne 1) { [void]$issues.Add('Time synchronization must run every day.') }
        if ($trigger.PSObject.Properties['RandomDelay'] -and $trigger.RandomDelay -and $trigger.RandomDelay -ne 'PT0S') {
            [void]$issues.Add('Unexpected delay on a time-sync trigger.')
        }
    }

    $actualTimes = @(
        $triggers |
            ForEach-Object { Get-TimeText -DateValue $_.StartBoundary } |
            Where-Object { $_ } |
            Sort-Object
    )
    $wantedTimes = @($ExpectedTimes | Sort-Object)

    if (($actualTimes -join ',') -ne ($wantedTimes -join ',')) {
        [void]$issues.Add("Trigger times differ. Actual: $($actualTimes -join ', ')")
    }

    return $issues.ToArray()
}


function Test-StartupTaskMatches {
    param(
        [Parameter(Mandatory)]$ExistingTask,
        [Parameter(Mandatory)][string]$ExpectedArguments
    )

    $issues = New-Object System.Collections.Generic.List[string]

    foreach ($issue in @(Test-CommonTaskProperties -ExistingTask $ExistingTask -ExpectedArguments $ExpectedArguments)) {
        [void]$issues.Add($issue)
    }

    $triggers = @($ExistingTask.Triggers)

    if ($triggers.Count -ne 1) {
        [void]$issues.Add("Expected one startup trigger; found $($triggers.Count).")
    }
    else {
        $triggerClass = [string]$triggers[0].CimClass.CimClassName
        if ($triggerClass -notmatch '(?i)Boot') {
            [void]$issues.Add("Trigger is not an At startup/Boot trigger. Found: $triggerClass")
        }
    }

    return $issues.ToArray()
}

function Add-TaskResult {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ScriptPath,
        [Parameter(Mandatory)][string]$Schedule,
        [Parameter(Mandatory)][string]$Result,
        [bool]$ScriptExists,
        [string[]]$Issues = @(),
        [string]$ErrorMessage = $null
    )

    $script:TaskResults.Add([pscustomobject]@{
        TaskName      = $Name
        TaskPath      = $TaskPath
        ScriptPath    = $ScriptPath
        ScriptExists  = $ScriptExists
        Schedule      = $Schedule
        Result        = $Result
        Issues        = @($Issues)
        ErrorMessage  = $ErrorMessage
    })
}

function Ensure-WeeklyTask {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ScriptPath,
        [Parameter(Mandatory)][string]$StartTime,
        [string]$ExtraArguments = '',
        [ValidateSet('Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday')]
        [string]$DayOfWeek = 'Sunday',
        [bool]$StartWhenAvailable = $false,
        [switch]$RunScriptDirectly
    )

    $weeklyDisk = [IO.Path]::GetFileName($ScriptPath) -eq '08_System_Repair.ps1'
    if ($weeklyDisk -and ($RunScriptDirectly -or $DayOfWeek -ne 'Sunday' -or $StartTime -ne '06:15' -or $Name -ne '12. System Repair')) {
        throw 'The System Repair disk policy requires Sunday 06:15 through the managed queue.'
    }
    $scriptExists = Test-Path -LiteralPath $ScriptPath -PathType Leaf
    if (-not $scriptExists) {
        $script:MissingScripts.Add($ScriptPath)
        Write-Log -Level 'WARN' -Message "Managed script is currently missing; task will still be reconciled: $ScriptPath"
    }

    if ($RunScriptDirectly) {
        $arguments = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $ScriptPath
        if (-not [string]::IsNullOrWhiteSpace($ExtraArguments)) {
            $arguments += ' ' + $ExtraArguments.Trim()
        }
    }
    else {
        $arguments = Get-DesiredActionArguments -ScriptPath $ScriptPath -ExtraArguments $ExtraArguments
    }

    if (!$RunScriptDirectly -and $DayOfWeek -eq 'Sunday') {
        $arguments += ' -QueueSlot '+$StartTime.Replace(':','')
        if ($weeklyDisk) { $arguments += ' -SundaySpotFix' }
        if ($TaskPath -ne '\') { $arguments += ' -QueueTaskPath "'+$TaskPath.TrimEnd('\')+'"' }
    }
    $scheduleText = '{0} {1}' -f $DayOfWeek,$StartTime
    if ($StartWhenAvailable) {
        $scheduleText += ' (run after a missed start)'
    }

    $existing = $script:root4155[$Name]
    $issues = @()

    if ($existing) {
        $issues = @(Test-WeeklyTaskMatches -ExistingTask $existing -ExpectedArguments $arguments `
            -StartTime $StartTime -DayOfWeek $DayOfWeek -ExpectedStartWhenAvailable $StartWhenAvailable)
        if ($issues.Count -eq 0) {
            Write-Log -Level 'OK' -Message "Task is already correct: $TaskPath$Name"
            Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule $scheduleText `
                -Result 'Current' -ScriptExists $scriptExists
            return
        }

        Write-Log -Level 'ACTION' -Message "Task requires an update: $TaskPath$Name"
        foreach ($issue in $issues) { Write-Log -Level 'WARN' -Message " - $issue" }
    } else {
        Write-Log -Level 'ACTION' -Message "Task is missing and will be created: $TaskPath$Name"
    }

    try {
        $action = New-ScheduledTaskAction -Execute $WindowsPowerShellExe -Argument $arguments
        $startAt = [datetime]::Today.Add([timespan]::Parse($StartTime))
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $DayOfWeek -WeeksInterval 1 -At $startAt

        Register-ScheduledTask `
            -TaskName $Name `
            -TaskPath $TaskPath `
            -Action $action `
            -Trigger $trigger `
            -Principal (New-ManagedTaskPrincipal) `
            -Settings (New-ManagedTaskSettings -StartWhenAvailable $StartWhenAvailable) `
            -Force `
            -ErrorAction Stop | Out-Null

        $verified = Get-ScheduledTask -TaskName $Name -TaskPath $TaskPath -ErrorAction Stop
        $verifyIssues = @(Test-WeeklyTaskMatches -ExistingTask $verified -ExpectedArguments $arguments `
            -StartTime $StartTime -DayOfWeek $DayOfWeek -ExpectedStartWhenAvailable $StartWhenAvailable)
        if ($verifyIssues.Count -gt 0) {
            throw "Post-registration verification failed: $($verifyIssues -join '; ')"
        }

        $result = if ($existing) { 'Updated' } else { 'Created' }
        Write-Log -Level 'OK' -Message "Task $result and verified: $TaskPath$Name at $scheduleText"
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule $scheduleText `
            -Result $result -ScriptExists $scriptExists -Issues $issues
    } catch {
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule $scheduleText `
            -Result 'Failed' -ScriptExists $scriptExists -Issues $issues -ErrorMessage $_.Exception.Message
        throw
    }
}

function Register-UpdateVerificationTasks {
    foreach($phase in $verificationPlan.Keys) {
        Ensure-WeeklyTask -Name "14V. Monday verification - $phase" -ScriptPath $inventoryPath -ExtraArguments "-VerifyPhase $phase" -StartTime $verificationPlan[$phase] -DayOfWeek Monday -StartWhenAvailable $false -RunScriptDirectly
    }
}
function Confirm-MondayVerificationTasks($Index) {
    foreach ($phase in $verificationPlan.Keys) {
        $name="14V. Monday verification - $phase"
        if (!$Index[$name]) { throw "Missing Monday verification task $name." }
        $expected='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}" -VerifyPhase {1}' -f $inventoryPath,$phase
        $issues=@(Test-WeeklyTaskMatches -ExistingTask $Index[$name] -ExpectedArguments $expected -StartTime $verificationPlan[$phase] -DayOfWeek Monday)
        if ($issues.Count) {throw "Monday verification drift in $name. $($issues -join ' / ')"}
    }
}
function Test-InventoryReportingTaskMatches {
    param($ExistingTask, [string]$ExpectedArguments)
    $issues = New-Object System.Collections.Generic.List[string]
    foreach ($issue in @(Test-CommonTaskProperties -ExistingTask $ExistingTask -ExpectedArguments $ExpectedArguments)) { $issues.Add($issue) }
    if ([bool]$ExistingTask.Settings.WakeToRun) { $issues.Add('WakeToRun must be disabled.') }
    if ([string]$ExistingTask.Settings.ExecutionTimeLimit -ne 'PT20M') { $issues.Add('Expected a 20-minute execution limit.') }
    if ([int]$ExistingTask.Settings.Priority -ne 7) { $issues.Add('Expected below-normal priority 7.') }
    $triggers = @($ExistingTask.Triggers)
    $times = @('00:00','04:00','08:00','12:00','16:00','20:00')
    if ($triggers.Count -ne $times.Count) { $issues.Add('Expected six weekly triggers.') }
    $actualTimes = @()
    foreach ($trigger in $triggers) {
        if ([string]$trigger.CimClass.CimClassName -notmatch 'Weekly' -or [int]$trigger.DaysOfWeek -ne 126 -or [int]$trigger.WeeksInterval -ne 1) {
            $issues.Add('Expected Monday through Saturday weekly triggers only.')
        }
        if ([string]$trigger.RandomDelay -ne 'PT10M') { $issues.Add('Expected a ten-minute random delay.') }
        if (-not $trigger.Enabled) { $issues.Add('A trigger is disabled.') }
        $actualTimes += Get-TimeText -DateValue $trigger.StartBoundary
    }
    if ((($actualTimes | Sort-Object) -join ',') -ne ($times -join ',')) { $issues.Add('Trigger times differ.') }
    return $issues.ToArray()
}

function Ensure-InventoryReportingTask {
    $name = '14A. Endpoint Health Refresh Every 4 Hours'
    $scriptPath = Join-Path $ScriptsRoot '14_Endpoint_Health_Inventory.ps1'
    $arguments = '-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "{0}" -ActionId "EndpointHealthInventoryPeriodic"' -f (Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1')
    $existing = $script:root4155[$Name]
    $issues = @()
    if ($existing) {
        $issues = @(Test-InventoryReportingTaskMatches -ExistingTask $existing -ExpectedArguments $arguments)
        if ($issues.Count -eq 0) {
            Add-TaskResult -Name $name -ScriptPath $scriptPath -Schedule 'Monday-Saturday every 4 hours; random delay 0-10 minutes' -Result Current -ScriptExists $true
            return
        }
    }
    $action = New-ScheduledTaskAction -Execute $WindowsPowerShellExe -Argument $arguments
    $triggers = @('00:00','04:00','08:00','12:00','16:00','20:00') | ForEach-Object {
        New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday,Saturday -WeeksInterval 1 `
            -At ([datetime]::Today.Add([timespan]::Parse($_))) -RandomDelay (New-TimeSpan -Minutes 10)
    }
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
        -ExecutionTimeLimit (New-TimeSpan -Minutes 20) -MultipleInstances IgnoreNew -Priority 7
    $settings.StartWhenAvailable = $false
    $settings.WakeToRun = $false
    Register-ScheduledTask -TaskName $name -TaskPath $TaskPath -Action $action -Trigger $triggers `
        -Principal (New-ManagedTaskPrincipal) -Settings $settings -Force -ErrorAction Stop | Out-Null
    $verified = Get-ScheduledTask -TaskName $name -TaskPath $TaskPath -ErrorAction Stop
    $verifyIssues = @(Test-InventoryReportingTaskMatches -ExistingTask $verified -ExpectedArguments $arguments)
    if ($verifyIssues.Count -gt 0) { throw "Periodic inventory task verification failed: $($verifyIssues -join '; ')" }
    Add-TaskResult -Name $name -ScriptPath $scriptPath -Schedule 'Monday-Saturday every 4 hours; random delay 0-10 minutes' `
        -Result $(if ($existing) {'Updated'} else {'Created'}) -ScriptExists $true -Issues $issues
}

function Ensure-TimeSyncTask {
    param(
        [Parameter(Mandatory)][string]$ScriptPath,
        [string]$Name = '00. Sync System Time Every 4 Hours'
    )

    $triggerTimes = @('00:00','04:00','08:00','12:00','16:00','20:00')
    $scriptExists = Test-Path -LiteralPath $ScriptPath -PathType Leaf

    if (-not $scriptExists) {
        $script:MissingScripts.Add($ScriptPath)
        Write-Log -Level 'WARN' -Message "Managed script is currently missing; task will still be reconciled: $ScriptPath"
    }

    $arguments = Get-DesiredActionArguments -ScriptPath $ScriptPath
    $existing = $script:root4155[$Name]
    $issues = @()

    if ($existing) {
        $issues = @(Test-TimeSyncTaskMatches -ExistingTask $existing `
            -ExpectedArguments $arguments -ExpectedTimes $triggerTimes)

        if ($issues.Count -eq 0) {
            Write-Log -Level 'OK' -Message "Task is already correct: $TaskPath$Name"
            Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'Daily every 4 hours' `
                -Result 'Current' -ScriptExists $scriptExists
            return
        }

        Write-Log -Level 'ACTION' -Message "Time-sync task requires an update: $TaskPath$Name"
        foreach ($issue in $issues) { Write-Log -Level 'WARN' -Message " - $issue" }
    } else {
        Write-Log -Level 'ACTION' -Message "Time-sync task is missing and will be created: $TaskPath$Name"
    }

    try {
        $action = New-ScheduledTaskAction -Execute $WindowsPowerShellExe -Argument $arguments
        $triggers = foreach ($timeText in $triggerTimes) {
            $atTime = [datetime]::Today.Add([timespan]::Parse($timeText))
            New-ScheduledTaskTrigger -Daily -At $atTime -DaysInterval 1
        }

        Register-ScheduledTask `
            -TaskName $Name `
            -TaskPath $TaskPath `
            -Action $action `
            -Trigger $triggers `
            -Principal (New-ManagedTaskPrincipal) `
            -Settings (New-ManagedTaskSettings) `
            -Force `
            -ErrorAction Stop | Out-Null

        $verified = Get-ScheduledTask -TaskName $Name -TaskPath $TaskPath -ErrorAction Stop
        $verifyIssues = @(Test-TimeSyncTaskMatches -ExistingTask $verified `
            -ExpectedArguments $arguments -ExpectedTimes $triggerTimes)
        if ($verifyIssues.Count -gt 0) {
            throw "Post-registration verification failed: $($verifyIssues -join '; ')"
        }

        $result = if ($existing) { 'Updated' } else { 'Created' }
        Write-Log -Level 'OK' -Message "Time-sync task $result and verified: $TaskPath$Name"
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'Daily every 4 hours' `
            -Result $result -ScriptExists $scriptExists -Issues $issues
    } catch {
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'Daily every 4 hours' `
            -Result 'Failed' -ScriptExists $scriptExists -Issues $issues -ErrorMessage $_.Exception.Message
        throw
    }
}


function Ensure-StartupTask {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ScriptPath,
        [string]$ExtraArguments = ''
    )

    $scriptExists = Test-Path -LiteralPath $ScriptPath -PathType Leaf
    if (-not $scriptExists) {
        $script:MissingScripts.Add($ScriptPath)
        Write-Log -Level 'WARN' -Message "Managed startup script is currently missing; task will still be reconciled: $ScriptPath"
    }

    # Script 16 is run directly so systems without Deep Freeze can exit silently
    # without Invoke-MaintenanceScript creating separate launcher telemetry.
    $arguments = '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $ScriptPath
    if (-not [string]::IsNullOrWhiteSpace($ExtraArguments)) {
        $arguments = ('{0} {1}' -f $arguments, $ExtraArguments.Trim())
    }

    $existing = $script:root4155[$Name]
    $issues = @()

    if ($existing) {
        $issues = @(Test-StartupTaskMatches -ExistingTask $existing -ExpectedArguments $arguments)
        if ($issues.Count -eq 0) {
            Write-Log -Level 'OK' -Message "Startup task is already correct: $TaskPath$Name"
            Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'At system startup' -Result 'Current' -ScriptExists $scriptExists
            return
        }

        Write-Log -Level 'ACTION' -Message "Startup task requires an update: $TaskPath$Name"
        foreach ($issue in $issues) { Write-Log -Level 'WARN' -Message " - $issue" }
    }
    else {
        Write-Log -Level 'ACTION' -Message "Startup task is missing and will be created: $TaskPath$Name"
    }

    try {
        $action = New-ScheduledTaskAction -Execute $WindowsPowerShellExe -Argument $arguments
        $trigger = New-ScheduledTaskTrigger -AtStartup

        Register-ScheduledTask `
            -TaskName $Name `
            -TaskPath $TaskPath `
            -Action $action `
            -Trigger $trigger `
            -Principal (New-ManagedTaskPrincipal) `
            -Settings (New-ManagedTaskSettings) `
            -Force `
            -ErrorAction Stop | Out-Null

        $verified = Get-ScheduledTask -TaskName $Name -TaskPath $TaskPath -ErrorAction Stop
        $verifyIssues = @(Test-StartupTaskMatches -ExistingTask $verified -ExpectedArguments $arguments)
        if ($verifyIssues.Count -gt 0) {
            throw "Post-registration verification failed: $($verifyIssues -join '; ')"
        }

        $result = if ($existing) { 'Updated' } else { 'Created' }
        Write-Log -Level 'OK' -Message "Startup task $result and verified: $TaskPath$Name"
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'At system startup' -Result $result -ScriptExists $scriptExists -Issues $issues
    }
    catch {
        Add-TaskResult -Name $Name -ScriptPath $ScriptPath -Schedule 'At system startup' -Result 'Failed' -ScriptExists $scriptExists -Issues $issues -ErrorMessage $_.Exception.Message
        throw
    }
}

function Remove-ObsoleteManagedTask {
    param([Parameter(Mandatory)][string]$Name)

    $task = $script:root4155[$Name]
    if (-not $task) { return }

    if (!(Test-ManagedPowerShellTask $task)) {
        Write-Log -Level WARN -Message "Preserved a non-matching task with a retired name. Review $TaskPath$Name."
        return
    }
    Write-Log -Level 'ACTION' -Message "Removing superseded managed task: $TaskPath$Name"
    Unregister-ScheduledTask -TaskName $Name -TaskPath $TaskPath -Confirm:$false -ErrorAction Stop
    $script:root4155.Remove($Name)
    $script:RemovedTasks.Add($Name)
    Write-Log -Level 'OK' -Message "Removed superseded managed task: $TaskPath$Name"
}

function Test-ManagedPowerShellTask($Task) {
    $actions=@($Task.Actions)
    if ($actions.Count -ne 1 -or !$actions[0].PSObject.Properties['Execute'] -or
        $actions[0].Execute -notin @($WindowsPowerShellExe,'powershell.exe') -or !$actions[0].PSObject.Properties['Arguments']) {return $false}
    if (!$Task.Principal -or [string]$Task.Principal.UserId -notin 'SYSTEM','NT AUTHORITY\SYSTEM','S-1-5-18') {return $false}
    $prefix=[regex]::Escape($ScriptsRoot.TrimEnd('\')+'\')
    $text=[string]$actions[0].Arguments
    return ($text -match ('(?i)(?:^|\s)-File\s+"?'+$prefix+'[^\\/:*?"<>|]+\.ps1"?(?:\s|$)') -and
            $text -notmatch '(?i)(?:^|\s)-(Command|EncodedCommand|c|ec|enc)\s')
}

function Remove-TasksReferencingRetiredScripts {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$RetiredScriptNames
    )

    $tasks = @($script:root4155.Values)
    foreach ($task in $tasks) {
        if (!(Test-ManagedPowerShellTask $task)) {continue}
        $arguments=[string]$task.Actions[0].Arguments
        $launcher=[regex]::Escape((Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1'))
        $legacy=$arguments -match ('(?i)(?:^|\s)-File\s+"?'+$launcher+'"?(?:\s|$)')
        $matchedRetiredScript = $null

        foreach ($retiredScriptName in $RetiredScriptNames) {
            $exact=[regex]::Escape((Join-Path $ScriptsRoot $retiredScriptName))
            if ($arguments -match ('(?i)(?:^|\s)-File\s+"?'+$exact+'"?(?:\s|$)') -or
                ($legacy -and $arguments -match ('(?i)(?:^|\s)-TargetScript\s+"?'+$exact+'"?(?:\s|$)'))) {
                $matchedRetiredScript = $retiredScriptName
                break
            }
        }

        if ([string]::IsNullOrWhiteSpace($matchedRetiredScript)) { continue }

        Write-Log -Level 'ACTION' -Message "Removing task that references retired script '$matchedRetiredScript': $($task.TaskPath)$($task.TaskName)"
        Unregister-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -Confirm:$false -ErrorAction Stop
        $script:root4155.Remove($task.TaskName)
        $script:RemovedTasks.Add([string]$task.TaskName)
        Write-Log -Level 'OK' -Message "Removed retired-script task: $($task.TaskPath)$($task.TaskName)"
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

function Write-Telemetry {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode,
        [string]$FailureMessage = $null
    )

    $endTime = Get-Date
    $results = @($script:TaskResults | ForEach-Object { $_ })
    $event = [ordered]@{
        '@timestamp'       = $endTime.ToUniversalTime().ToString('o')
        EventType          = 'maintenance.task_reconciliation'
        SchemaVersion      = '1.0'
        RunId              = $script:RunId
        ComputerName       = $env:COMPUTERNAME
        Domain             = $env:USERDOMAIN
        ScriptName         = $script:ScriptName
        ScriptVersion      = $script:ScriptVersion
        Status             = $Status
        ExitCode           = $ExitCode
        StartTime          = $script:StartTime.ToUniversalTime().ToString('o')
        EndTime            = $endTime.ToUniversalTime().ToString('o')
        DurationSeconds    = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 3)
        WarningCount       = $script:WarningCount
        ErrorCount         = $script:ErrorCount
        FailureMessage     = $FailureMessage
        TextLogPath        = $script:PublishedLogPath
        ScriptsRoot        = $ScriptsRoot
        TaskPath           = $TaskPath
        ExpectedTaskCount  = $results.Count
        CurrentCount       = @($results | Where-Object Result -eq 'Current').Count
        CreatedCount       = @($results | Where-Object Result -eq 'Created').Count
        UpdatedCount       = @($results | Where-Object Result -eq 'Updated').Count
        FailedCount        = @($results | Where-Object Result -eq 'Failed').Count
        MissingScriptCount = @($script:MissingScripts | Select-Object -Unique).Count
        MissingScripts     = @($script:MissingScripts | Select-Object -Unique)
        RemovedObsoleteTasks = @($script:RemovedTasks | ForEach-Object { $_ })
        TaskResults        = $results
    }

    $compact = $event | ConvertTo-Json -Depth 8 -Compress
    $pretty  = $event | ConvertTo-Json -Depth 8

    Write-JsonAtomically -Path $script:LatestPath -Json $pretty
    try {Write-CheckedTelemetryLine -Path $script:NdjsonPath -JsonLine $compact}
    catch {
        $event['TelemetryError']=$_.Exception.Message
        if ($event.ExitCode -eq 0) {$event.Status='TelemetryFailure';$event.ExitCode=3}
        Write-JsonAtomically -Path $script:LatestPath -Json ($event | ConvertTo-Json -Depth 8)
        throw
    }
}

Ensure-Directory -Path $LogDirectory
$TaskPath = Normalize-TaskPath -Path $TaskPath

$exitCode = 0
$status = 'Success'
$failureMessage = $null

Write-Log -Message ("Starting {0} version {1}. RunId={2}" -f $script:ScriptName, $script:ScriptVersion, $script:RunId)
Write-Log -Message ("Active staged text log: {0}" -f $script:LogPath)
Write-Log -Message ("Completed text log publish path: {0}" -f $script:PublishedLogPath)

# Tech Console manual tasks have no triggers and do not replace weekly tasks.
function Register-TechConsoleManualTasks {
    $rows=@'
[{"Script": "00_Update-Scripts-FromShare.ps1", "ActionId": "UpdateScripts"}, {"Script": "01_Enable_Windows_Update_Services.ps1", "ActionId": "EnableWindowsUpdateServices"}, {"Script": "02_Remove_User_Profiles.ps1", "ActionId": "RemoveUserProfiles"}, {"Script": "03_Weekend_Apps_Update.ps1", "ActionId": "WeekendAppsUpdate"}, {"Script": "04_Sunday_Lab_Application_Maintenance.ps1", "ActionId": "SundayLabApplicationMaintenance"}, {"Script": "05_Weekend_HP_Drivers_Update.ps1", "ActionId": "VendorDriverUpdate"}, {"Script": "06_Weekend_Windows_Updates.ps1", "ActionId": "WindowsUpdatePass"}, {"Script": "07_Force_Reboot_Install_Updates.ps1", "ActionId": "ForceRebootInstallUpdates"}, {"Script": "08_System_Repair.ps1", "ActionId": "SystemRepairWeekly"}, {"Script": "10_Sync_System_Time.ps1", "ActionId": "SyncSystemTime"}, {"Script": "14_Endpoint_Health_Inventory.ps1", "ActionId": "EndpointHealthInventory"}, {"Script": "15_Sunday_Update_Closeout.ps1", "ActionId": "SundayUpdateCloseoutPass"}, {"Script": "16_Check_Deep_Freeze_Status.ps1", "ActionId": null}, {"Script": "09_Disable_Windows_Update_Services.ps1", "ActionId": "DisableWindowsUpdateServices"}]
'@ | ConvertFrom-Json
    $service=New-Object -ComObject 'Schedule.Service';$service.Connect()
    $folder=$service.GetFolder('\')
    foreach($part in @('EXAMPLE','TechConsole')) {
        try {$folder=$folder.GetFolder($part)}catch{$folder=$folder.CreateFolder($part)}
    }
    $exe=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $principal=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 4) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $manual4155=Read-TaskIndex4155 '\Compton\TechConsole\'
    $same=0
    $writes=0
    $busy=0
    foreach($row in $rows) {
        $scriptPath=Join-Path $ScriptsRoot $row.Script
        if(-not(Test-Path -LiteralPath $scriptPath)){throw ('Missing manual script: '+$row.Script)}
        $tokens=$null;$errors=$null
        $ast=[Management.Automation.Language.Parser]::ParseFile($scriptPath,[ref]$tokens,[ref]$errors)
        if($errors.Count -or -not @($ast.ParamBlock.Parameters | Where-Object {$_.Name.VariablePath.UserPath -ieq 'Force'}).Count){throw ('Manual task requires Force support: '+$row.Script)}
        if($row.ActionId){
            $target=Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1'
            $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$target+'" -ActionId "'+$row.ActionId+'" -Force'
        } else {
            $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$scriptPath+'" -Force'
        }
        $existing=$manual4155[$row.Script]
        if(Test-Manual4155 $existing $arguments){$same++;continue}
        if($existing -and $existing.State -eq 'Running') {
            Write-Log -Level 'WARN' -Message ('Manual task is running; preserving registration: '+$row.Script)
            $busy++;continue
        }
        $action=New-ScheduledTaskAction -Execute $exe -Argument $arguments
        $task=New-ScheduledTask -Action $action -Principal $principal -Settings $settings -Description 'Tech Console manual Force. No automatic triggers. Calendar override; existing child protections remain.'
        $writes++
        Register-ScheduledTask -TaskPath '\Compton\TechConsole\' -TaskName $row.Script -InputObject $task -Force | Out-Null
        $registered=Get-ScheduledTask -TaskPath '\Compton\TechConsole\' -TaskName $row.Script -ErrorAction Stop
        if (!(Test-Manual4155 $registered $arguments)) { throw "Manual task registration did not verify for $($row.Script)." }
    }
    Write-Log -Level 'OK' -Message "Manual tasks unchanged=$same written=$writes running preserved=$busy"
}

try {
    $createdNew = $false
    $script:Mutex = New-Object Threading.Mutex($true, 'Global\Compton_RegisterTasks_SYSTEM', [ref]$createdNew)
    if (-not $createdNew) {
        $script:MutexAcquired = $script:Mutex.WaitOne(0)
        if (-not $script:MutexAcquired) {
            Write-Log -Level 'WARN' -Message 'Another task-reconciliation instance is already running.'
            $status = 'SkippedAlreadyRunning'
            $exitCode = 0
            return
        }
    } else {
        $script:MutexAcquired = $true
    }

    if (-not (Test-IsAdministrator)) {
        throw 'This script must run as Administrator or SYSTEM.'
    }

    Import-Module ScheduledTasks -ErrorAction Stop
    $clock4155=[Diagnostics.Stopwatch]::StartNew()
    $script:root4155=Read-TaskIndex4155 $TaskPath
    Write-Log "Initial task inventory $($script:root4155.Count) in $($clock4155.ElapsedMilliseconds) ms"
    if ($VerificationOnly) {
        Register-UpdateVerificationTasks
        Confirm-MondayVerificationTasks (Read-TaskIndex4155 $TaskPath)
        Write-Log -Level OK -Message 'Verified all four Monday tasks. No task was started.'
        return
    }
    if ($InventoryReportingOnly) {
        Ensure-InventoryReportingTask
        Write-Log -Level OK -Message 'Only the periodic inventory task was reconciled. No task was started.'
        return
    }

    if (-not (Test-Path -LiteralPath $ScriptsRoot -PathType Container)) {
        Write-Log -Level 'WARN' -Message "Scripts root does not currently exist: $ScriptsRoot"
    }

    Write-Log -Message "Reconciling managed tasks under $TaskPath using scripts from $ScriptsRoot"

    # Production timetable supplied October 15. Script 14 captures the morning
    # state; Script 15 publishes independent evening closeout/readiness evidence.
    $queueLauncher=Join-Path $ScriptsRoot 'Invoke-MaintenanceScript.ps1'
    if (!(Get-Content -LiteralPath $queueLauncher -Raw).Contains('function Send-QueueObservation413')) {throw 'Deploy the queue launcher before registration.'}
    $queueArgs='-QueueResume'
    if ($TaskPath -ne '\') { $queueArgs+=' -QueueTaskPath "'+$TaskPath.TrimEnd('\')+'"' }
    Ensure-StartupTask -Name '09B. Resume Sunday Maintenance Queue' -ScriptPath $queueLauncher -ExtraArguments $queueArgs
    $taskDefinitions = @(
        [pscustomobject]@{ Name='01. Check for Updated Scripts'; Script='00_Update-Scripts-FromShare.ps1'; Time='01:15'; Args='' },
        [pscustomobject]@{ Name='02. Enable Windows Update Services'; Script='01_Enable_Windows_Update_Services.ps1'; Time='01:20'; Args='' },
        [pscustomobject]@{ Name='03. Remove User Profiles Weekly'; Script='02_Remove_User_Profiles.ps1'; Time='01:30'; Args='' },
        [pscustomobject]@{ Name='04. Weekend Apps Update'; Script='03_Weekend_Apps_Update.ps1'; Time='02:00'; Args='' },
        [pscustomobject]@{ Name='05. Sunday Lab Application Maintenance'; Script='04_Sunday_Lab_Application_Maintenance.ps1'; Time='02:45'; Args='' },
        [pscustomobject]@{ Name='06. Weekend HP Drivers Update'; Script='05_Weekend_HP_Drivers_Update.ps1'; Time='03:00'; Args='' },
        [pscustomobject]@{ Name='07. Weekend Windows Updates - 1st Pass'; Script='06_Weekend_Windows_Updates.ps1'; Time='04:00'; Args='' },
        [pscustomobject]@{ Name='08. Force Reboot Install Updates'; Script='07_Force_Reboot_Install_Updates.ps1'; Time='05:00'; Args='' },
        [pscustomobject]@{ Name='09. Weekend Windows Updates - 2nd Pass'; Script='06_Weekend_Windows_Updates.ps1'; Time='05:30'; Args='' },
        [pscustomobject]@{ Name='10. Disable Windows Update Services'; Script='15_Sunday_Update_Closeout.ps1'; Time='20:30'; Args='-VerifyOnly' },
        [pscustomobject]@{ Name='11. Force Reboot Install Updates 2'; Script='07_Force_Reboot_Install_Updates.ps1'; Time='06:05'; Args='' },
        [pscustomobject]@{ Name='12. System Repair'; Script='08_System_Repair.ps1'; Time='06:15'; Args='-AutoRepairOnDetection -AllowDiskRepair -ConfirmThawedMaintenanceWindow' },
        [pscustomobject]@{ Name='13. Force Reboot Install Updates 3'; Script='07_Force_Reboot_Install_Updates.ps1'; Time='07:00'; Args='' },
        [pscustomobject]@{ Name='14. Endpoint Health Inventory'; Script='14_Endpoint_Health_Inventory.ps1'; Time='08:00'; Args='' },
        [pscustomobject]@{ Name='15. Sunday Update Closeout - 1st Pass'; Script='15_Sunday_Update_Closeout.ps1'; Time='18:00'; Args='' },
        [pscustomobject]@{ Name='15. Sunday Update Closeout - 2nd Pass'; Script='15_Sunday_Update_Closeout.ps1'; Time='19:00'; Args='' },
        [pscustomobject]@{ Name='15. Sunday Update Closeout - 3rd Pass'; Script='15_Sunday_Update_Closeout.ps1'; Time='20:00'; Args='' }
    )

    # Cleanup-only list: these files are never registered as desired tasks.
    # Keep this guard so existing PCs lose stale tasks from older deployments.
    $retiredScriptNames = @(
        '11_Install_SharpDriver_And_PaperCut.ps1',
        '12_Enable-SystemRestore-And-Create-RestorePoint.ps1',
        '13_Configure_Autologon_And_Edge.ps1',
        '15_Install_Elastic_Agent.ps1',
        '17_Set_Browser_Homepage.ps1',
        '18_Install_Honorlock_Chrome_Extension.ps1',
        '19_Stellarium_Location_Services.ps1'
    )

    $obsoleteManagedTaskNames = @(
        '01A. Create Weekly System Restore Point',
        '02. Create Weekly System Restore Point',
        '03. Enable Windows Update Services',
        '04. Remove User Profiles Weekly',
        '05. Weekend Apps Update',
        '06. Sunday Lab Application Maintenance',
        '07. Weekend HP Drivers Update',
        '08. Weekend Windows Updates - 1st Pass',
        '09. Force Reboot Install Updates',
        '10. Weekend Windows Updates - 2nd Pass',
        '11. Disable Windows Update Services',
        '12. System Repair',
        '13. Weekly Endpoint Health Inventory',
        '02. Enable Windows Update Services',
        '03. Remove User Profiles Weekly',
        '04. Weekend Apps Update',
        '06. Weekend HP Drivers Update',
        '07. Weekend Windows Updates - 1st Pass',
        '08. Force Reboot Install Updates',
        '09. Weekend Windows Updates - 2nd Pass',
        '10. Disable Windows Update Services',
        '13. Maintain SHARP Driver and PaperCut',
        '15. Configure Autologon and Edge',
        '16. Weekly Endpoint Health Inventory',
        '17. Install Elastic Agent',
        '19. Configure Browser Homepage',
        '20. Install Honorlock Chrome Extension',
        '21. Enable Stellarium Location Services',
        '11. Force Reboot Install Updates 2',
        '14. Force Reboot Install Updates 3',
        '04. Update Edge Silent',
        '05. Update Edge Silent',
        'Update Edge Silent',
        '13. Force Reboot Install Updates 3',
        '14. Maintain SHARP Driver and PaperCut',
        '13. Configure Autologon and Edge',
        '08A. Resume Reboot Verification at Startup',
        '18. Check Deep Freeze Status at Startup',
        '14. Check Deep Freeze Status at Startup',
        '04. Sunday Lab Application Maintenance',
        '11. System Repair',
        '12. Weekly Endpoint Health Inventory',
        '13. Check Deep Freeze Status'
    )

    $rebootResumeStartupTaskName = '09A. Resume Reboot Verification at Startup'
    $deepFreezeWeeklyTaskName = '16. Deep Freeze Audit'
    $desiredTaskNames = @($taskDefinitions.Name) + @(
        '09B. Resume Sunday Maintenance Queue',
        '00. Sync System Time Every 4 Hours',
        $rebootResumeStartupTaskName,
        '00A. Reconnect Sunday Wi-Fi at Startup',
        $deepFreezeWeeklyTaskName,
        '14A. Endpoint Health Refresh Every 4 Hours'
    ) + @($verificationPlan.Keys | ForEach-Object { "14V. Monday verification - $_" })
    Remove-TasksReferencingRetiredScripts -RetiredScriptNames $retiredScriptNames

    foreach ($obsoleteName in $obsoleteManagedTaskNames) {
        if ($obsoleteName -notin $desiredTaskNames) {
            Remove-ObsoleteManagedTask -Name $obsoleteName
        }
    }

    Ensure-InventoryReportingTask
    Register-UpdateVerificationTasks
    Ensure-TimeSyncTask -ScriptPath (Join-Path $ScriptsRoot '10_Sync_System_Time.ps1')

    Ensure-StartupTask `
        -Name $rebootResumeStartupTaskName `
        -ScriptPath (Join-Path $ScriptsRoot '07_Force_Reboot_Install_Updates.ps1') `
        -ExtraArguments '-StartupResume'

    Ensure-StartupTask -Name '00A. Reconnect Sunday Wi-Fi at Startup' -ScriptPath (Join-Path $ScriptsRoot 'Register-Tasks_SYSTEM.ps1') -ExtraArguments '-SundayWifiReconnect'

    # Run script 16 directly so its purpose-built Installed=false event can replace
    # stale prior Deep Freeze state without generic launcher telemetry. The dashboard
    # excludes those records. StartWhenAvailable catches computers that miss Monday.
    Ensure-WeeklyTask `
        -Name $deepFreezeWeeklyTaskName `
        -ScriptPath (Join-Path $ScriptsRoot '16_Check_Deep_Freeze_Status.ps1') `
        -StartTime '07:00' `
        -DayOfWeek 'Monday' `
        -StartWhenAvailable $true `
        -RunScriptDirectly

    foreach ($definition in $taskDefinitions) {
        Ensure-WeeklyTask `
            -Name $definition.Name `
            -ScriptPath (Join-Path $ScriptsRoot $definition.Script) `
            -StartTime $definition.Time `
            -ExtraArguments $definition.Args
    }

    if($TaskPath -eq '\' -and $env:COMPUTERNAME -in $pilotHosts4186){
        try{Write-Log -Level OK -Message (Sync-WritePilot4186)}
        catch{Write-Log -Level WARN -Message ("Write pilot registration failed: "+$_.Exception.Message)}
    }
    Write-Log "Scheduled checks through $($clock4155.ElapsedMilliseconds) ms"
    Register-TechConsoleManualTasks
    Write-Log "Manual checks through $($clock4155.ElapsedMilliseconds) ms"
    $final4155=Read-TaskIndex4155 $TaskPath
    Write-Log "Final inventory through $($clock4155.ElapsedMilliseconds) ms"
    Confirm-MondayVerificationTasks $final4155
    $missingRegisteredTasks = @()
    foreach ($expectedName in $desiredTaskNames) {
        if (-not ($final4155[$expectedName])) {
            $missingRegisteredTasks += $expectedName
        }
    }

    if ($missingRegisteredTasks.Count -gt 0) {
        throw "Managed tasks missing after reconciliation: $($missingRegisteredTasks -join ', ')"
    }

    if ($script:MissingScripts.Count -gt 0) {
        $status = 'SuccessWithWarnings'
        Write-Log -Level 'WARN' -Message ("Reconciliation succeeded, but {0} managed script file(s) are missing." -f
            @($script:MissingScripts | Select-Object -Unique).Count)
    } else {
        Write-Log -Level 'OK' -Message "All $($desiredTaskNames.Count) managed tasks were reconciled and verified."
    }
}
catch {
    $failureMessage = $_.Exception.Message
    $status = 'Failed'
    $exitCode = 2
    Write-Log -Level 'ERROR' -Message "Task reconciliation failed: $failureMessage"
}
finally {
    try {
        Write-Telemetry -Status $status -ExitCode $exitCode -FailureMessage $failureMessage
    }
    catch {
        Write-Log -Level 'ERROR' -Message "Unable to write reconciliation telemetry: $($_.Exception.Message)"
        if ($exitCode -eq 0) {
            $status = 'TelemetryFailure'
            $exitCode = 3
        }
    }

    if ($script:MutexAcquired -and $script:Mutex) {
        try {
            $script:Mutex.ReleaseMutex()
            $script:MutexAcquired = $false
        }
        catch {}
    }

    if ($script:Mutex) {
        try { $script:Mutex.Dispose() } catch {}
        $script:Mutex = $null
    }

    # This is the final append before the completed immutable log enters C:\Logs.
    Write-Log `
        -Level $(if ($exitCode -eq 0) { 'OK' } else { 'ERROR' }) `
        -Message ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
            $script:ScriptName,
            $status,
            $exitCode,
            $script:WarningCount,
            $script:ErrorCount)

    if ($null -ne $script:LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed task-registration log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Register-Tasks_SYSTEM completed log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
    # A return from a scoped mode still runs this block. Preserve telemetry failures.
    if ($exitCode -ne 0) { exit $exitCode }
}

exit $exitCode
