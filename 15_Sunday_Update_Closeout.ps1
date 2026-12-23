# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
#requires -RunAsAdministrator
# ScriptVersion: 1.1.13
# LastUpdated: 2026-12-21
# Closeout requires live service evidence and a clear filesystem.
# -VerifyOnly is the final operational pass. It can service Secure Boot, run 07 or run 09.
# -SecureBootAuditOnly reads Secure Boot status and publishes a report without repair.
# Changes: v1.1.7 uses unique per-run logs and retries temporary log sharing violations.
# Previous: Manual -Force bypasses the closeout calendar gate; thaw/servicing/Secure Boot safeguards remain.
# Previous: Bounded servicing assessment replaces process-presence-only closeout block.
# Idle workers require stable CPU/I/O, stable CBS log and a successful finalized CBS session.
# No servicing processes are terminated; unknown/busy states defer closeout.
[CmdletBinding()]
param([string]$ScriptsRoot='C:\Scripts',[switch]$VerifyOnly,[string]$LogDirectory='C:\Logs',[switch]$SecureBootOnly,[switch]$SecureBootAuditOnly,[switch]$SecureBootStartup,[switch]$Force)
$ErrorActionPreference='Stop'
New-Item -Path $LogDirectory -ItemType Directory -Force|Out-Null
$logRunId=[guid]::NewGuid().ToString('N')
$start=Get-Date;$result=[ordered]@{ScriptName='15_Sunday_Update_Closeout.ps1';RunId=$logRunId;VerifyOnly=[bool]$VerifyOnly;ComputerName=$env:COMPUTERNAME;ScriptVersion='1.1.13';StartTime=$start.ToString('o');Status='Running';ReadyToFreeze=$false;RemainingUpdates=$null;RebootRequired=$null;FailureMessage=$null;FreezeScheduleControlled=$false;ForceRequested=[bool]$Force}
$log=Join-Path $LogDirectory ($env:COMPUTERNAME+'-15_Sunday_Update_Closeout-'+$start.ToString('yyyyMMdd-HHmmss')+'-'+$PID+'-'+$logRunId+'.log')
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

# Read back the same service scope used by Script 09 with its default arguments.
function Get-CloseoutServiceEvidence {
    $services = @(Get-CimInstance -ClassName Win32_Service -OperationTimeoutSec 15 -ErrorAction Stop)
    foreach ($name in 'wuauserv','BITS','UsoSvc','WaaSMedicSvc','DoSvc','uhssvc') {
        $rows = @($services | Where-Object { $_.Name -eq $name })
        $state = 'Missing'
        $mode = $null
        $ok = $false
        if ($rows.Count -eq 1) {
            $state = [string]$rows[0].State
            $mode = [string]$rows[0].StartMode
            $ok = $state -eq 'Stopped' -and ($mode -eq 'Disabled' -or
                ($name -eq 'DoSvc' -and $mode -in 'Auto','Manual'))
        } elseif ($rows.Count -eq 0 -and $name -eq 'uhssvc') {
            $state = 'OptionalAbsent'
            $ok = $true
        } elseif ($rows.Count -gt 1) { $state = 'Ambiguous' }
        [pscustomobject]@{Name=$name;State=$state;StartMode=$mode;Verified=$ok}
    }
}

function Log([string]$Text){
 $line=(Get-Date -Format s)+' '+$Text
 # Shared append allows log readers; unique names prevent separate runs colliding.
 $bytes=([System.Text.UTF8Encoding]::new($false)).GetBytes($line+[Environment]::NewLine)
 for($attempt=1;$attempt -le 5;$attempt++){
  $stream=$null
  try {
   $stream=[System.IO.File]::Open($log,[System.IO.FileMode]::Append,[System.IO.FileAccess]::Write,[System.IO.FileShare]::ReadWrite)
   $stream.Write($bytes,0,$bytes.Length)
   break
  } catch [System.IO.IOException] {
   if($attempt -eq 5){throw}
   Start-Sleep -Milliseconds 200
  } finally {
   if($null -ne $stream){$stream.Dispose()}
  }
 }
 Write-Host $line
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
function Test-Window {
 $now=Get-Date
 if(!$Force -and ($now.DayOfWeek -ne 'Sunday' -or $now.TimeOfDay -ge [timespan]'20:45:00')){throw 'Outside Sunday closeout window; no update or reboot action permitted.'}
    $df421=Get-CCFreeze41
    if ($df421 -notin 'Thawed','NotInstalled') {throw "Deep Freeze $df421 ($script:FreezeNote)"}

}
function Run-Script([string]$Name,[string[]]$Extra=@()){
 Test-Window
 $path=Join-Path $ScriptsRoot $Name
 if(!(Test-Path -LiteralPath $path)){throw "Missing script: $path"}
 $exe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
 # Forward -Force only when the actual child script declares that parameter.
 # Child scripts retain their own implementation-specific safeguards.
 $childArguments=@($Extra)
 if($Force){
  $tokens=$null;$parseErrors=$null
  $ast=[System.Management.Automation.Language.Parser]::ParseFile($path,[ref]$tokens,[ref]$parseErrors)
  if($parseErrors.Count -gt 0){throw "Child script syntax errors: $Name"}
  $declaresForce=$false
  if($ast.ParamBlock){
   $declaresForce=@($ast.ParamBlock.Parameters | Where-Object {$_.Name.VariablePath.UserPath -ieq 'Force'}).Count -gt 0
  }
  if($declaresForce -and $childArguments -notcontains '-Force'){$childArguments+='-Force'}
  Log ("Manual Force invocation: child={0}; ForceForwarded={1}" -f $Name,$declaresForce)
 }
 $global:LASTEXITCODE=$null
 & $exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $path @childArguments | Out-Host
 $code=$global:LASTEXITCODE
 if ($null -eq $code) {throw "No process exit code for $Name."}
 Log "$Name exit=$code"
 return [int]$code
}
function Servicing-RebootRequired {
 $system=New-Object -ComObject Microsoft.Update.SystemInfo
 if ($null -eq $system.RebootRequired) {throw 'Windows Update reboot status unavailable.'}
 return ([bool]$system.RebootRequired -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'))
}

function Get-CloseoutServicingSample {
 Test-Window
 $session=New-Object -ComObject Microsoft.Update.Session
 $installer=$session.CreateUpdateInstaller()
 if ($null -eq $installer.IsBusy) {throw 'Windows Update installer state is unavailable.'}
 $busy=[bool]$installer.IsBusy
 $reboot=Servicing-RebootRequired
 $workers=@(Get-CimInstance Win32_Process -Filter "Name='TiWorker.exe' OR Name='TrustedInstaller.exe' OR Name='MoUsoCoreWorker.exe'" -OperationTimeoutSec 10 -ErrorAction Stop | ForEach-Object {
  foreach ($field in 'ProcessId','CreationDate','KernelModeTime','UserModeTime','ReadTransferCount','WriteTransferCount','OtherTransferCount') {
   if ($null -eq $_.$field) {throw "Incomplete servicing worker sample. Missing $field."}
  }
  [pscustomobject]@{
   Name=[string]$_.Name;Id=[int]$_.ProcessId
   Created=([datetime]$_.CreationDate).ToUniversalTime().ToString('o')
   CpuTicks=([decimal]$_.KernelModeTime+[decimal]$_.UserModeTime)
   ReadBytes=[decimal]$_.ReadTransferCount;WriteBytes=[decimal]$_.WriteTransferCount
   OtherBytes=[decimal]$_.OtherTransferCount
  }
 })
 $cbsPath=Join-Path $env:WINDIR 'Logs\CBS\CBS.log'
 $cbsError=$null;$stamp=$null;$length=$null;$finalized=$false
 try {
  $item=Get-Item -LiteralPath $cbsPath -ErrorAction Stop
  $stamp=$item.LastWriteTimeUtc.ToString('o');$length=$item.Length
  $tail=@(Get-Content -LiteralPath $cbsPath -Tail 80 -ErrorAction Stop)
  # A finalized session must follow the latest session initialization in this tail.
  $sessionLines=@($tail | Where-Object {$_ -match '(?i)Session:.*(initialized|finalized)'})
  if($sessionLines.Count){
   $finalized=([string]$sessionLines[-1] -match '(?i)finalized\. Reboot required: no, RepairNeeded: no.*0x00000000')
  }
 } catch {$cbsError=$_.Exception.Message}
 [pscustomobject]@{
  CheckedUtc=[datetime]::UtcNow.ToString('o');InstallerBusy=$busy;RebootRequired=$reboot
  Workers=[object[]]$workers;CbsLastWriteUtc=$stamp;CbsLength=$length
  CbsFinalizedSuccessfully=$finalized;CbsQueryError=$cbsError
 }
}
function Wait-CloseoutServicing {
 # Maximum two minutes; three consecutive quiet 15-second intervals required.
 # This is a conservative heuristic, not an exclusive CBS servicing lock.
 $samples=New-Object 'System.Collections.Generic.List[object]'
 $previous=$null;$quiet=0;$ready=$false;$reason='AssessmentTimedOut';$errorText=$null
 $deadline=(Get-Date).AddSeconds(120)
 try {
  while((Get-Date) -lt $deadline){
   $sample=Get-CloseoutServicingSample
   [void]$samples.Add($sample)
   if($sample.RebootRequired){$reason='RebootRequired';break}
   if($sample.InstallerBusy){$quiet=0;$reason='UpdateInstallerBusy'}
   elseif($sample.Workers.Count -eq 0){$ready=$true;$reason='NoServicingWorkers';break}
   else {
    $stable=$null -ne $previous -and -not $previous.InstallerBusy -and
     $sample.Workers.Count -eq $previous.Workers.Count -and
     $null -eq $sample.CbsQueryError -and $null -eq $previous.CbsQueryError -and
     $sample.CbsLastWriteUtc -eq $previous.CbsLastWriteUtc -and
     $sample.CbsLength -eq $previous.CbsLength -and $sample.CbsFinalizedSuccessfully
    if($stable){
     foreach($worker in $sample.Workers){
      $old=@($previous.Workers | Where-Object {$_.Id -eq $worker.Id -and $_.Created -eq $worker.Created})
      if($old.Count -ne 1 -or $old[0].CpuTicks -ne $worker.CpuTicks -or
       $old[0].ReadBytes -ne $worker.ReadBytes -or $old[0].WriteBytes -ne $worker.WriteBytes -or
       $old[0].OtherBytes -ne $worker.OtherBytes){$stable=$false;break}
     }
    }
    if($stable){$quiet++}else{$quiet=0}
    $reason='WorkersPresentActivityOrCompletionUnconfirmed'
    if($quiet -ge 3){$ready=$true;$reason='IdleWorkersAfterFinalizedCbsSession';break}
   }
   Log ("Servicing check: Busy={0}; Workers={1}; QuietIntervals={2}; CBSFinalized={3}" -f $sample.InstallerBusy,($sample.Workers.Name -join ','),$quiet,$sample.CbsFinalizedSuccessfully)
   $previous=$sample
   Start-Sleep -Seconds 15
  }
  Test-Window
 } catch {$ready=$false;$reason='AssessmentFailedOrWindowClosed';$errorText=$_.Exception.Message}
 $assessment=[pscustomobject]@{
  Ready=$ready;Reason=$reason;Error=$errorText;QuietIntervals=$quiet
  Samples=[object[]]$samples.ToArray()
  Limitation='Observational checks do not acquire an exclusive servicing lock.'
 }
 Log ("Servicing assessment: Ready={0}; Reason={1}; Evidence={2}" -f $ready,$reason,($assessment | ConvertTo-Json -Depth 6 -Compress))
 return $assessment
}

# Open explicitly with read/write/delete sharing so Elastic readers can coexist.
# An exclusive external lock still requires retries or a separate durable spool file.
function Write-CloseoutTelemetry {
 param([object]$Event,[string]$Directory)
 $line=($Event|ConvertTo-Json -Depth 12 -Compress)+[Environment]::NewLine
 $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($line)
 $path=Join-Path $Directory 'Maintenance-Telemetry.ndjson'
 for($attempt=0;$attempt -lt 5;$attempt++){
  $stream=$null
  try{
   $stream=[IO.File]::Open($path,[IO.FileMode]::Append,[IO.FileAccess]::Write,([IO.FileShare]::Read -bor [IO.FileShare]::Delete))
   $stream.Write($bytes,0,$bytes.Length);$stream.Flush()
   return 'Appended'
  }catch [IO.IOException]{
   if($attempt -lt 4){Start-Sleep -Milliseconds 250}
  }finally{if($null -ne $stream){$stream.Dispose()}}
 }
 $prefix=if ($Event.EventType -eq 'maintenance.secure_boot') {'SecureBoot'} else {'Closeout'}
 $pending=Join-Path $Directory ($prefix+'-Telemetry-Pending-'+[guid]::NewGuid().ToString('N')+'.ndjson')
 [IO.File]::WriteAllBytes($pending,$bytes)
 Write-Warning ('Shared telemetry file remained locked. Event saved locally to '+$pending+'. This separate file is not guaranteed to be collected by Elastic.')
 return ('Pending: '+$pending)
}

# Secure Boot coordinator. No certificate blobs, TPM clears, PCR changes or DBX revocations.
function Get-SecureBootSnapshot {
 $base='HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'
 $b=Get-ItemProperty -LiteralPath $base -ErrorAction Stop
 $v=Get-ItemProperty -LiteralPath ($base+'\Servicing') -ErrorAction SilentlyContinue
 $recorded=Get-ItemProperty -LiteralPath ($base+'\State') -ErrorAction SilentlyContinue
 $recordedEnabled=$null
 if($null -ne $recorded.UEFISecureBootEnabled){$recordedEnabled=([int]$recorded.UEFISecureBootEnabled -eq 1)}
 $enabled=$null;$firmwareVerified=$false;$firmwareError=$null
 try{$enabled=[bool](Confirm-SecureBootUEFI -ErrorAction Stop);$firmwareVerified=$true}catch{$firmwareError=$_.Exception.Message}
 $errorCode=0;if($null -ne $v.UEFICA2023Error){$errorCode=[long]$v.UEFICA2023Error}
 $mask=0;if($null -ne $b.AvailableUpdates){$mask=[long]$b.AvailableUpdates}
 $registryComplete=($v.UEFICA2023Status -eq 'Updated' -and $errorCode -eq 0 -and $mask -in @(0,0x4000))
 [pscustomobject]@{Enabled=$enabled;FirmwareQueryVerified=$firmwareVerified;FirmwareQueryError=$firmwareError;RegistrySecureBootEnabled=$recordedEnabled;RegistryDeploymentComplete=$registryComplete;Status=[string]$v.UEFICA2023Status;ErrorCode=$errorCode;ErrorEvent=$v.UEFICA2023ErrorEvent;AvailableUpdates=$mask;AvailableUpdatesHex=('0x{0:X}' -f $mask);Capable=$v.WindowsUEFICA2023Capable;Complete=($firmwareVerified -and $enabled -eq $true -and $registryComplete)}
}
function Test-SecureBootPolicyHost($Policy,[string]$List,[string]$Computer) {
 return @($Policy.$List | Where-Object { [string]$_ -ieq $Computer }).Count -gt 0
}
function Assert-SecureBootWindow($Policy,[switch]$NewUpdate) {
 Test-Window # Includes live DFC /ISFROZEN proof.
 if((Get-Date).DayOfWeek -ne 'Sunday'){throw 'Secure Boot certificate remediation remains restricted to Sunday, including manual -Force closeout.'}
 $now=Get-Date
 $cutoff=[timespan]::Parse([string]$Policy.RebootCutoff)
 if($now.AddSeconds(60).Date -ne $now.Date -or $now.AddSeconds(60).TimeOfDay -ge $cutoff -or $now.AddSeconds(60).TimeOfDay -ge [timespan]'20:45:00'){throw 'Secure Boot reboot cutoff reached; manual follow-up required.'}
 if($NewUpdate -and $now.TimeOfDay -ge [timespan]::Parse([string]$Policy.LatestStart)){throw 'Too late to begin a new Secure Boot update this Sunday.'}
}
function Initialize-SecureBootStateDirectory {
 $dir=Join-Path $env:ProgramData 'Compton-SecureBootMaintenance'
 if(Test-Path -LiteralPath $dir){
  $item=Get-Item -LiteralPath $dir -Force
  if($item.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Secure Boot state directory must not be a reparse point.'}
 }else{New-Item -ItemType Directory -Path $dir -Force|Out-Null}
 $acl=New-Object System.Security.AccessControl.DirectorySecurity
 $acl.SetAccessRuleProtection($true,$false)
 $acl.SetOwner((New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')))
 foreach($sid in @('S-1-5-18','S-1-5-32-544')){
  $identity=New-Object System.Security.Principal.SecurityIdentifier($sid)
  $rule=New-Object System.Security.AccessControl.FileSystemAccessRule($identity,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
  $acl.AddAccessRule($rule)
 }
 Set-Acl -LiteralPath $dir -AclObject $acl -ErrorAction Stop
 return $dir
}
function Save-SecureBootState($State,[string]$Path) {
 Write-JsonAtomically -Path $Path -Json ($State | ConvertTo-Json -Depth 8)
}
function Register-SecureBootResumeTask {
 $exe=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
 $path=Join-Path $ScriptsRoot '15_Sunday_Update_Closeout.ps1'
 if($path.Contains('"') -or $ScriptsRoot.Contains('"')){throw 'Invalid scripts path.'}
 $action=New-ScheduledTaskAction -Execute $exe -Argument ('-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$path+'" -ScriptsRoot "'+$ScriptsRoot+'" -SecureBootOnly -SecureBootStartup')
 $trigger=New-ScheduledTaskTrigger -AtStartup;$trigger.Delay='PT2M'
 $deadline=New-ScheduledTaskTrigger -Daily -At '20:15'
 $settings=New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Minutes 10) -MultipleInstances IgnoreNew
 $principal=New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
 Register-ScheduledTask -TaskName 'Compton Secure Boot Update Resume' -Action $action -Trigger @($trigger,$deadline) -Settings $settings -Principal $principal -Force|Out-Null
}
function Remove-SecureBootResumeTask {
 if(Get-ScheduledTask -TaskName 'Compton Secure Boot Update Resume' -ErrorAction SilentlyContinue){Unregister-ScheduledTask -TaskName 'Compton Secure Boot Update Resume' -Confirm:$false -ErrorAction Stop}
}
function Resume-OwnedSecureBootProtection($State,[string]$StatePath) {
 if($State -and $State.OwnsSuspension){
  Resume-BitLocker -MountPoint $env:SystemDrive -ErrorAction Stop|Out-Null
  $volume=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
  if([string]$volume.ProtectionStatus -ne 'On'){throw 'Unable to verify BitLocker protection resumed.'}
  $State.OwnsSuspension=$false
  $State.Phase='ProtectionResumed';$State.ResumeBoot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().Ticks.ToString()
  Save-SecureBootState $State $StatePath
 }
}
function Request-SecureBootReboot($State,$Policy,[string]$StatePath) {
 Assert-SecureBootWindow $Policy
 $boot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().Ticks.ToString()
 if($State.LastRequestedBoot -eq $boot){return 'RebootAlreadyRequested'}
 $max=[int]$Policy.MaximumReboots
 if($max -lt 1 -or $max -gt 3){throw 'MaximumReboots must be between one and three.'}
 if([int]$State.RebootsRequested -ge $max){throw 'Secure Boot reboot budget exhausted; no further automatic reboot.'}
 $State.RebootsRequested=[int]$State.RebootsRequested+1;$State.LastRequestedBoot=$boot
 Save-SecureBootState $State $StatePath
 Assert-SecureBootWindow $Policy
 & "$env:WINDIR\System32\shutdown.exe" /r /t 30 /c 'Compton Sunday Secure Boot certificate maintenance'|Out-Null
 if($LASTEXITCODE -ne 0){throw "Secure Boot reboot request failed: $LASTEXITCODE"}
 return 'RebootRequested'
}
function Invoke-SecureBootMaintenance {
 $report=[ordered]@{EventType='maintenance.secure_boot';ComputerName=$env:COMPUTERNAME;ScriptName='15_Sunday_Update_Closeout.ps1';ScriptVersion='1.1.13';'@timestamp'=(Get-Date).ToUniversalTime().ToString('o');Status='Checking';Ready=$false;Message=$null;Snapshot=$null;BitLockerProtection=$null;DeepFreezeVersion=$null;Phase=$null;RebootsRequested=0;FreezeScheduleControlled=$false}
 $state=$null;$statePath=$null;$held=$false;$mutex=$null
 try{
  if(![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem){throw 'Run the coordinator in native 64-bit Windows PowerShell.'}
  $computer=(Get-CimInstance Win32_ComputerSystem).Name
  $uuid=(Get-CimInstance Win32_ComputerSystemProduct).UUID
  $report.ComputerName=$computer
  $snapshot=Get-SecureBootSnapshot;$report.Snapshot=$snapshot
  $volume=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
  $report.BitLockerProtection=[string]$volume.ProtectionStatus
  $volumeIdentity=[string](Get-CimInstance Win32_Volume -Filter ("DriveLetter='"+$env:SystemDrive+"'") -ErrorAction Stop).DeviceID
  if(!$volumeIdentity){throw 'Unable to establish a stable OS volume identity.'}
  $encrypted=([string]$volume.VolumeStatus -ne 'FullyDecrypted')
  if($encrypted -and [string]$volume.VolumeStatus -ne 'FullyEncrypted'){throw 'Encryption/decryption is in progress; defer Secure Boot servicing.'}
  $dfPath=Join-Path $env:WINDIR 'System32\drivers\DeepFrz.sys'
  $df421=Get-CCFreeze41
  $dfDetected=$df421 -notin 'NotInstalled'
  if(Test-Path -LiteralPath $dfPath){$report.DeepFreezeVersion=((Get-Item -LiteralPath $dfPath).VersionInfo.FileVersion -replace ',\s*','.').Trim()}
  $existing=Join-Path $env:ProgramData 'Compton-SecureBootMaintenance\state.json'
  # Audit mode never takes ownership, changes protection, starts tasks, or writes update flags.
  if($SecureBootAuditOnly){
   if(Test-Path -LiteralPath $existing){$report.Status='Audit_PendingState';$report.Message='An earlier maintenance transaction exists; inspect normal coordinator output.'}
   elseif(!$snapshot.FirmwareQueryVerified){
    if($snapshot.RegistryDeploymentComplete -and $snapshot.RegistrySecureBootEnabled -eq $true){$report.Status='Updated_FirmwareQueryRestricted'}else{$report.Status='FirmwareQueryRestricted'}
    $report.Message='Registry evidence is reported separately. Firmware verification is unavailable: '+$snapshot.FirmwareQueryError+'. Remediation and readiness require a successful firmware query.'
   }
   elseif($snapshot.Complete){$report.Status='AlreadyUpdated';$report.Ready=(!$encrypted -or [string]$volume.ProtectionStatus -eq 'On')}
   else{$report.Status='NeedsUpdate'}
   return $report
  }
  $mutex=New-Object Threading.Mutex($false,'Global\Compton_SecureBootMaintenance')
  try{$held=$mutex.WaitOne(0)}catch [Threading.AbandonedMutexException]{$held=$true}
  if(!$held){throw 'Another Secure Boot coordinator is running.'}
  $stateDir=Initialize-SecureBootStateDirectory;$statePath=Join-Path $stateDir 'state.json'
  if(Test-Path -LiteralPath $statePath){
   if((Get-Item -LiteralPath $statePath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'State file must not be a reparse point.'}
  $candidate=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
  if ($candidate.SchemaVersion -ne 1 -or $candidate.ComputerName -ine $computer -or !$uuid -or $candidate.UUID -ne $uuid -or
      $candidate.VolumeId -ne $volumeIdentity -or $candidate.OwnsSuspension -isnot [bool] -or
      $candidate.Phase -notin 'Updating','ProtectionResumed','Failed' -or
      ($candidate.RebootsRequested -isnot [int] -and $candidate.RebootsRequested -isnot [long]) -or
      $candidate.RebootsRequested -lt 0 -or $candidate.RebootsRequested -gt 3 -or !$candidate.Started -or !$candidate.Policy) {
    throw 'Invalid Secure Boot state or identity. Check protection manually before resuming.'
  }
  $state=$candidate
  }
  if($SecureBootStartup -and !$state){$report.Status='NoActiveTransaction';$report.Ready=($snapshot.Complete -and (!$encrypted -or [string]$volume.ProtectionStatus -eq 'On'));return $report}
  if($state -and $state.Phase -eq 'Failed') { Resume-OwnedSecureBootProtection $state $statePath;throw 'Previous Secure Boot transaction failed; review evidence before removing state.json to permit a new attempt.' }
  # Protection cleanup is allowed outside Sunday, but certificate writes/reboots are not.
  if($state -and ((Get-Date).DayOfWeek -ne 'Sunday' -or (Get-Date).Date -ne [datetime]::Parse($state.Started).Date)){
   Resume-OwnedSecureBootProtection $state $statePath
   $state.Phase='Failed';Save-SecureBootState $state $statePath
   throw 'Maintenance transaction expired; owned suspension was resumed. Manual verification required.'
  }
  if(!$snapshot.FirmwareQueryVerified){throw ('Firmware verification is unavailable; no certificate update permitted: '+$snapshot.FirmwareQueryError)}
  if(!$state -and $snapshot.Complete){
   $report.Status='AlreadyUpdated';$report.Ready=(!$encrypted -or [string]$volume.ProtectionStatus -eq 'On')
   if(!$report.Ready){$report.Message='Certificate deployment completed, but BitLocker was already suspended by another process; left unchanged.'}
   return $report
  }
  $policyPath=Join-Path $ScriptsRoot 'Maintenance.Policy.json'
  $policy=(Get-Content -LiteralPath $policyPath -Raw|ConvertFrom-Json).SecureBootMaintenance
 if(!$policy -or $policy.Enabled -isnot [bool] -or !$policy.Enabled){throw 'Secure Boot remediation is disabled or policy is invalid.'}
 if($state){$policy=$state.Policy}
 if($policy.Enabled -isnot [bool] -or !$policy.Enabled -or !$uuid){throw 'Verified equipment identity and explicit pilot approval are required.'}
  if(!(Test-SecureBootPolicyHost $policy 'PilotComputers' $computer)){throw 'Computer is not enrolled in the Secure Boot remediation pilot.'}
  if($dfDetected -and !(Test-SecureBootPolicyHost $policy 'ThawedThroughVerificationComputers' $computer)){throw 'No confirmation that Deep Freeze will remain thawed through verification.'}
  if($encrypted -and $dfDetected){
   if(!$report.DeepFreezeVersion -or [version]$report.DeepFreezeVersion -lt [version]$policy.MinimumDeepFreezeVersion){throw 'Deep Freeze upgrade required before encrypted certificate remediation (minimum 10.20.220.5844).'}
  }
  Assert-SecureBootWindow $policy -NewUpdate:(!$state)
  if(!$snapshot.Enabled){throw 'Secure Boot is disabled; no automatic firmware setting change is permitted.'}
  if($snapshot.ErrorCode -ne 0){throw ('Secure Boot servicing reports error '+$snapshot.ErrorCode+'; investigate before retrying.')}
  if(!$state){
   if($encrypted){
    if([string]$volume.ProtectionStatus -ne 'On'){throw 'BitLocker is already suspended by another process; no ownership assumed.'}
    if(!(Test-SecureBootPolicyHost $policy 'RecoveryKeyVerifiedComputers' $computer)){throw 'Recovery-key availability has not been confirmed for this computer.'}
    if(!@($volume.KeyProtector|Where-Object KeyProtectorType -eq 'RecoveryPassword').Count){throw 'A recovery-password protector is required; no protector will be created automatically.'}
   }
   $task=Get-ScheduledTask -TaskPath '\Microsoft\Windows\PI\' -TaskName 'Secure-Boot-Update' -ErrorAction Stop
   if($task.State -eq 'Disabled'){throw 'Microsoft Secure-Boot-Update task is disabled.'}
   # Do not overwrite actions controlled by domain/Intune policy or unrelated update bits.
   $base=Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot'
   if($base.AvailableUpdatesPolicy){throw 'Secure Boot deployment is managed by Group Policy/Intune; coordinate that policy instead.'}
   if(($snapshot.AvailableUpdates -band (-bnot 0x5944)) -ne 0){throw 'AvailableUpdates contains other servicing flags; manual review required.'}
   $state=[pscustomobject]@{SchemaVersion=1;ComputerName=$computer;UUID=$uuid;VolumeId=$volumeIdentity;Started=(Get-Date).ToString('o');Phase='Updating';OwnsSuspension=$false;ResumeBoot=$null;RebootsRequested=0;LastRequestedBoot=$null;Policy=$policy}
   Save-SecureBootState $state $statePath
   Register-SecureBootResumeTask
   if($encrypted){
    # Persist intent first so failure between suspend and state write can still be cleaned up.
    $state.OwnsSuspension=$true;Save-SecureBootState $state $statePath
    Assert-SecureBootWindow $policy -NewUpdate
    Suspend-BitLocker -MountPoint $env:SystemDrive -RebootCount 2 -ErrorAction Stop|Out-Null
    if([string](Get-BitLockerVolume -MountPoint $env:SystemDrive).ProtectionStatus -ne 'Off'){throw 'BitLocker suspension could not be verified.'}
   }
   Assert-SecureBootWindow $policy -NewUpdate
   if($snapshot.Status -ne 'InProgress'){
    New-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot' -Name AvailableUpdates -PropertyType DWord -Value 0x5944 -Force -ErrorAction Stop|Out-Null
   }
  }
  $currentBoot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().Ticks.ToString()
  if($state.LastRequestedBoot -eq $currentBoot){$report.Status='RebootAlreadyRequested';return $report}
  if($state.Phase -eq 'ProtectionResumed'){
   $boot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().Ticks.ToString()
   if(!$snapshot.Complete){throw 'Certificate status is no longer complete after resuming protection.'}
   if($encrypted -and [string]$volume.ProtectionStatus -ne 'On'){throw 'BitLocker protection is not on after resume.'}
   if($state.ResumeBoot -eq $boot){$report.Status=Request-SecureBootReboot $state $policy $statePath;return $report}
   try{$recovery=@(Get-WinEvent -FilterHashtable @{LogName='System';ProviderName='Microsoft-Windows-BitLocker-Driver';Id=24658,24705,24652;StartTime=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime} -ErrorAction Stop)}catch{if($_.FullyQualifiedErrorId -match '^NoMatchingEventsFound'){$recovery=@()}else{throw 'Unable to read BitLocker events for the protected verification boot.'}}
   if($recovery.Count){throw 'BitLocker recovery/mismatch events occurred on the verification boot; manual review required.'}
   Remove-SecureBootResumeTask
   Move-Item -LiteralPath $statePath -Destination (Join-Path $stateDir 'last-completed.json') -Force
   $report.Status='Updated_ProtectedBootVerified';$report.Ready=$true
   return $report
  }
  Assert-SecureBootWindow $policy
  Start-ScheduledTask -TaskPath '\Microsoft\Windows\PI\' -TaskName 'Secure-Boot-Update' -ErrorAction Stop
  # Bounded polling; do not reset flags on each pass or claim a task launch is success.
  for($i=0;$i -lt 9;$i++){
   Start-Sleep -Seconds 5
   $snapshot=Get-SecureBootSnapshot;$report.Snapshot=$snapshot
   if($snapshot.Complete -or $snapshot.ErrorCode -ne 0 -or $snapshot.AvailableUpdates -eq 0x4100){break}
  }
  if($snapshot.ErrorCode -ne 0){throw ('Secure Boot update failed with code '+$snapshot.ErrorCode)}
  if($snapshot.Complete){
   Resume-OwnedSecureBootProtection $state $statePath
   # Even unencrypted systems must verify a subsequent boot before closing the transaction.
   if($state.Phase -ne 'ProtectionResumed'){$state.Phase='ProtectionResumed';$state.ResumeBoot=(Get-CimInstance Win32_OperatingSystem).LastBootUpTime.ToUniversalTime().Ticks.ToString();Save-SecureBootState $state $statePath}
   $report.Status=Request-SecureBootReboot $state $policy $statePath
  }elseif($snapshot.AvailableUpdates -eq 0x4100){
   if($encrypted -and [string](Get-BitLockerVolume -MountPoint $env:SystemDrive).ProtectionStatus -ne 'Off'){throw 'Suspension expired before certificate deployment completed; manual review required.'}
   $report.Status=Request-SecureBootReboot $state $policy $statePath
  }else{$report.Status='UpdateInProgress';$report.Message='No reboot was requested: waiting for documented reboot phase or completion. Next Sunday pass will recheck.'}
  return $report
 }catch{
  $report.Ready=$false
  $report.Status='BlockedOrFailed';$report.Message=$_.Exception.Message
  if($state -and $statePath){
   try{Resume-OwnedSecureBootProtection $state $statePath;$state.Phase='Failed';Save-SecureBootState $state $statePath}catch{$report.Message+='; PROTECTION CLEANUP FAILED: '+$_.Exception.Message}
  }
  return $report
 }finally{
  if($state){$report.Phase=$state.Phase;$report.RebootsRequested=$state.RebootsRequested}
  $report['EndTime']=(Get-Date).ToUniversalTime().ToString('o')
  try{
   try{$report['TelemetryDelivery']=Write-CloseoutTelemetry -Event $report -Directory $LogDirectory}catch{$report['TelemetryDelivery']='Failed: '+$_.Exception.Message;Write-Warning ('Telemetry write failed: '+$_.Exception.Message)}
  try{Write-JsonAtomically -Path (Join-Path $LogDirectory 'SecureBoot-Maintenance.latest.json') -Json ($report|ConvertTo-Json -Depth 10)}catch{Write-Warning ('Local report write failed. '+$_.Exception.Message)}
  }finally{if($held){$mutex.ReleaseMutex()};if($mutex){$mutex.Dispose()}}
 }
}
if($SecureBootOnly -or $SecureBootAuditOnly -or $SecureBootStartup){
 $secureBootResult=Invoke-SecureBootMaintenance
 $secureBootResult|ConvertTo-Json -Depth 10|Write-Host
 if($secureBootResult.Ready){exit 0}
 if($secureBootResult.Status -in @('RebootRequested','RebootAlreadyRequested')){exit 3010}
 exit 2
}

try{
 if($Force){Log 'Manual -Force: closeout day/time restriction bypassed; thaw checks remain mandatory. Secure Boot retains its own policy/window safeguards. Child -Force is forwarded only if declared.'}
 Test-Window
 # Early passes install; the final pass performs an independent scan and closeout.
 if(!$VerifyOnly){
  $enable=Run-Script '01_Enable_Windows_Update_Services.ps1'
  $result['EnableServicesExitCode']=$enable
  if($enable -eq 3010){$result.RebootRequired=$true;$result.Status='RebootStillRequired';throw 'Startup maintenance requested a reboot. Update installation deferred.'}
  if($enable -ne 0){throw "Unable to open update services. Script 01 exit $enable."}
  $update=Run-Script '06_Weekend_Windows_Updates.ps1'
  $result['UpdatePassExitCode']=$update
  if($update -notin @(0,3010)){throw "Script 06 exit $update. Review Windows Update telemetry."}
  if($update -eq 3010){$result.RebootRequired=$true;$result.Status='RebootStillRequired';throw 'Script 06 reports a reboot requirement. No duplicate Script 07 restart requested.'}
 }
 Test-Window
 $secureBootResult = Invoke-SecureBootMaintenance
 $result['SecureBoot'] = $secureBootResult
 if ($secureBootResult.Status -in @('RebootRequested','RebootAlreadyRequested')) {
  $result.RebootRequired=$true;$result.Status='RebootStillRequired';throw 'Secure Boot reboot queued. Further update work deferred.'
 }
 Test-Window
 $result.RebootRequired=Servicing-RebootRequired
 if($result.RebootRequired){
  if (!$secureBootResult.Ready -and ($secureBootResult.Phase -or $secureBootResult.Status -eq 'UpdateInProgress')) {
   throw 'Secure Boot transaction requires review. No separate servicing restart requested.'
  }
  Log 'Windows servicing requires a reboot. Requesting a servicing-only restart.'
  $reboot=Run-Script '07_Force_Reboot_Install_Updates.ps1' @('-WindowsServicingOnly')
  $result['ServicingRestartExitCode']=$reboot
  if($reboot -notin @(0,3010)){throw "Script 07 restart check failed with exit $reboot."}
  $result.Status='RebootStillRequired'
 }else{
  $session=New-Object -ComObject Microsoft.Update.Session
  $searcher=$session.CreateUpdateSearcher()
  $scan=$searcher.Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
  if([int]$scan.ResultCode -ne 2){throw "Final update scan was not successful: ResultCode=$($scan.ResultCode)"}
  if ($null -eq $scan.Updates -or $null -eq $scan.Updates.Count) {throw 'Final scan returned no usable collection.'}
  $result.RemainingUpdates=$scan.Updates.Count
  try {
   $result['VisibleScanUtc']=[datetime]::UtcNow.ToString('o')

            $items=@()
            $critical=0; $security=0
            for($i=0;$i -lt $scan.Updates.Count;$i++) {
                $u=$scan.Updates.Item($i)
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

   $result['VisibleSecurityCount']=$security
   $result['VisibleCriticalCount']=$critical
   $result['VisibleMissingItems']=$items
  } catch { $result['VisibleScanError']=$_.Exception.Message }

  Test-Window
  $result.RebootRequired=Servicing-RebootRequired
  $servicing=$null
  if($result.RemainingUpdates -eq 0 -and !$result.RebootRequired){
   $servicing=Wait-CloseoutServicing
   $result['ServicingAssessment']=$servicing
   if($servicing.Samples.Count){$result.RebootRequired=[bool]$servicing.Samples[-1].RebootRequired}
  }
  if($result.RemainingUpdates -gt 0){$result.Status='UpdatesRemaining'}
  elseif($result.RebootRequired){$result.Status='RebootStillRequired'}
  elseif(!$servicing -or !$servicing.Ready){
   $result.Status='ServicingProcessesPresent_Review'
   $result.FailureMessage=if($servicing){$servicing.Reason+'; '+$servicing.Error}else{'Servicing assessment unavailable.'}
  }
  elseif(!$VerifyOnly){$result.Status='UpdatePassVerified_NoPendingReboot'}
  else{
   Test-Window
   if(Servicing-RebootRequired){$result.Status='RebootStillRequired';throw 'Reboot became required before disabling update services.'}
   $finalSession=New-Object -ComObject Microsoft.Update.Session
   $finalBusy=$finalSession.CreateUpdateInstaller().IsBusy
   if($null -eq $finalBusy -or $finalBusy){throw 'Update installer busy or unknown before disabling update services.'}
   $result['DisableServicesAttempted']=$true
   $disable=Run-Script '09_Disable_Windows_Update_Services.ps1'
   $result['DisableServicesExitCode']=$disable
   if ($disable -eq 3010) {
    $result.RebootRequired=$true
    $result.Status='RebootStillRequired'
    throw 'Script 09 reported a reboot requirement. Recheck closeout after restarting.'
   }
   if ($disable -ne 0) {throw "Script 09 closeout failed with exit $disable."}
   Test-Window
   $result.RebootRequired=Servicing-RebootRequired
   $result['ServiceVerification']=@(Get-CloseoutServiceEvidence)
   $wrong=@($result.ServiceVerification | Where-Object { !$_.Verified })
   if ($wrong.Count) {throw ('Update service verification failed for '+($wrong.Name -join ', ')+'.')}
   if($result.RebootRequired){$result.Status='RebootStillRequired'}
   elseif(!$secureBootResult.Ready){throw ('Secure Boot verification incomplete. '+$secureBootResult.Status+' '+$secureBootResult.Message)}
   elseif(!(Get-SecureBootSnapshot).Complete){throw 'Secure Boot completion changed during closeout.'}
   else{
    Test-Window
    $result.Status='ReadyToFreeze'
    $result.ReadyToFreeze=$true
   }
  }
 }
 $fs=Get-CCFilesystem410
 $result['Filesystem410']=($fs | ConvertTo-Json -Compress)
 if ($result.ReadyToFreeze -and $fs.State -ne 'Clear') {
  $result.ReadyToFreeze=$false
  $result.Status='FilesystemReviewRequired'
  $result.FailureMessage="Filesystem $($fs.State). $($fs.Reason). Boot check $($fs.Boot)."
 }
 Log "Status=$($result.Status); ReadyToFreeze=$($result.ReadyToFreeze). External freeze schedule is not controlled."
}catch{
 $result.ReadyToFreeze=$false
 if($result.Status -ne 'RebootStillRequired'){$result.Status='VerificationFailed'}
 $result.FailureMessage=$_.Exception.Message
 try {Log $result.FailureMessage} catch {Write-Warning 'Closeout text log unavailable.'}
}
finally{
 $result['EndTime']=(Get-Date).ToString('o')
 $result['ExitCode']=if($result.ReadyToFreeze -or $result.Status -eq 'UpdatePassVerified_NoPendingReboot'){0}elseif($result.Status -eq 'RebootStillRequired'){3010}else{2}
 $latest=Join-Path $LogDirectory '15_Sunday_Update_Closeout.latest.json'
 $stamp=[datetime]::UtcNow.ToString('o')
 $event=[ordered]@{EventType='maintenance.sunday_update_closeout';Timestamp=$stamp;'@timestamp'=$stamp;ComputerName=$env:COMPUTERNAME;ScriptName=$result.ScriptName;ScriptVersion=$result.ScriptVersion;RunId=$result.RunId;StartTime=$result.StartTime;EndTime=$result.EndTime;Status=$result.Status;ExitCode=$result.ExitCode;Details=$result}
 # Only the local copy can know the delivery result.
 try{$delivery=Write-CloseoutTelemetry -Event $event -Directory $LogDirectory}
 catch{$delivery='Failed. '+$_.Exception.Message;Write-Warning $delivery}
 $result['TelemetryDelivery']=$delivery
 try {Write-JsonAtomically -Path $latest -Json ($result|ConvertTo-Json -Depth 12)}
 catch {
  Write-Warning "Could not publish the latest closeout file. $($_.Exception.Message)"
  if($result.ExitCode -eq 0){$result.ExitCode=2}
 }
}
exit $result.ExitCode
