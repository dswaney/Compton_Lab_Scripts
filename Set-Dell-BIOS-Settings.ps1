#requires -Version 5.1
#requires -RunAsAdministrator
# PowerScheduleContract: SunMonMidnight-v1
# LastUpdated: 2026-12-21
<#
.SYNOPSIS
    Verifies and configures Dell Sunday and Monday midnight BIOS power-on and wired Wake-on-LAN.
.DESCRIPTION
    Version 2.4.2 uses Dell's direct agentless CIM interface. No DellBIOSProvider,
    Visual C++ installer, module replacement or network dependency is required.
    Designed for unattended elevated/SYSTEM Insight execution on each computer.
    -PowerOnOnly limits changes to the two-day schedule. -AuditOnly requests
    inspection only. Scheduled time is 00:00 on the local firmware clock.
    The standard run also checks Wake-on-LAN, deep sleep and configured setup protection.
    Frozen or unknown Deep Freeze status prevents changes.
    Does not prompt, reboot, update firmware, or change BitLocker/Secure Boot settings.
    A BIOS password can be supplied as a SecureString from a trusted local caller.
    Set $SetupPassword below to provision an unset admin password and require it for BIOS Setup.
    Existing admin passwords are retained. An empty field skips password management.
    Exit 0: all desired values verified (or non-Dell skipped); 1: error/incomplete;
    2: audit found differences; 20: another instance is active.
    Reports: C:\Logs\<computer>-Dell-BIOS-Power-WOL-<run>.json/.log,
    and C:\Logs\Set-Dell-BIOS-Settings.latest.json.
    AuditOnly makes no BIOS changes but still writes local reports.
.NOTES
    ScriptVersion: 2.4.2
    Source: https://downloads.dell.com/manuals/common/dell-agentless-client-manageability.pdf
#>
[CmdletBinding()]
param(
    [Alias('WhatIf')][switch]$AuditOnly,
    [switch]$PowerOnOnly,
    [switch]$SkipPowerOn,
    [ValidatePattern('^[0-9a-fA-F-]{36}$')][string]$ParentRunId='',
    [Security.SecureString]$BiosAdminPassword,
    [string]$LogRoot='C:\Logs',
    [string]$StagingLogRoot='C:\Temp\Compton-DellBIOS-Logs'
)
# Blank skips provisioning. Supply firmware secrets only in a secured deployment environment.
$SetupPassword = ''

Set-StrictMode -Version Latest
$ErrorActionPreference='Stop'
$script:RunId=[guid]::NewGuid().ToString('N')
$computer=$env:COMPUTERNAME
$RunTimestamp=(Get-Date -Format 'yyyy-MM-dd_HHmmss_fff')+'-'+$script:RunId.Substring(0,8)
$PublishedLogPath=Join-Path $LogRoot ($computer+'-Dell-BIOS-Power-WOL-'+$RunTimestamp+'.log')
$script:DellBiosLogPath=Join-Path $StagingLogRoot ([IO.Path]::GetFileName($PublishedLogPath))
$script:DellBiosLogLines=New-Object 'System.Collections.Generic.List[string]'
$script:DellBiosLogWarningShown=$false
$script:DellBiosNamespace='root\dcim\sysman\biosattributes'
# Fixed, local firmware policy. The real-time clock belongs to the workstation.
function New-PowerOnRecord {
    param([string]$Vendor)
    return [pscustomobject][ordered]@{
        Status='NotRun'; Vendor=$Vendor; Time='00:00'; Days='Sunday,Monday'
        Clock='LocalBIOS'; Backend=$null; Compliant=$null; Attempted=$false
        BeforeDays=$null; BeforeTime=$null; BeforeMode=$null
        ObservedDays=$null; ObservedTime=$null; ObservedMode=$null
        SundayEnabled=$null; MondayEnabled=$null; CheckedUtc=$null
        Message=$null
    }
}

function New-PowerReading {
    param([string]$Mode,[int]$Hour,[int]$Minute,[System.Collections.IDictionary]$Days)
    if ($Hour -lt 0 -or $Hour -gt 23 -or $Minute -lt 0 -or $Minute -gt 59) { throw 'Invalid BIOS clock values.' }
    $on=@(
        foreach ($day in 'Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday') {
            if (!$Days.Contains($day) -or $Days[$day] -isnot [bool]) { throw "No unambiguous $day BIOS value." }
            if ($Days[$day]) { $day }
        }
    )
    $time='{0:00}:{1:00}' -f $Hour,$Minute
    $names=$on -join ','
    return [pscustomobject]@{
        Mode=$Mode; Time=$time; Days=$names; Sun=$Days.Sunday; Mon=$Days.Monday
        Match=($Mode -eq 'SelectDays' -and $time -eq '00:00' -and $names -eq 'Sunday,Monday')
    }
}

function Set-PowerObservation {
    param($Record,$Reading,[switch]$Before)
    if ($Before) {
        $Record.BeforeDays=$Reading.Days
        $Record.BeforeTime=$Reading.Time
        $Record.BeforeMode=$Reading.Mode
        return
    }
    $Record.ObservedDays=$Reading.Days
    $Record.ObservedTime=$Reading.Time
    $Record.ObservedMode=$Reading.Mode
    $Record.SundayEnabled=$Reading.Sun
    $Record.MondayEnabled=$Reading.Mon
    $Record.CheckedUtc=[datetime]::UtcNow.ToString('o')
    $Record.Compliant=$Reading.Match
    if (!$Reading.Match) { $Record.Status='NeedsChanges' }
    elseif ($Record.Attempted) { $Record.Status='Configured' }
    else { $Record.Status='AlreadyCompliant' }
}

function Clear-PowerObservation {
    param($Record)
    foreach ($field in 'ObservedDays','ObservedTime','ObservedMode','SundayEnabled','MondayEnabled','CheckedUtc','Compliant') {
        $Record.$field=$null
    }
    $Record.Status='Unverified'
}

function Get-DellPowerFields {
    # Put the two required days before the deselections. Never leave a zero-day plan.
    return [ordered]@{
        AutoOn='SelectDays'; AutoOnHr='0'; AutoOnMn='0'
        AutoOnSun='Enabled'; AutoOnMon='Enabled'; AutoOnTue='Disabled'
        AutoOnWed='Disabled'; AutoOnThur='Disabled'; AutoOnFri='Disabled'; AutoOnSat='Disabled'
    }
}

function ConvertTo-DellSetting {
    param([string]$Name,[AllowNull()]$Value)
    if ($null -eq $Value) { return '' }
    $word=([string]$Value).Trim()
    if ($Name -in 'AutoOnHr','AutoOnMn' -and $word -match '^\d{1,2}$') { return [string]([int]$word) }
    if ($word -match '^Enabled?$') { return 'Enabled' }
    if ($word -match '^Disabled?$') { return 'Disabled' }
    if ($word -match '^Select\s*Days$') { return 'SelectDays' }
    return $word
}

function Get-DellCimAttributes {
    param([System.Collections.IDictionary]$Wanted)
    $map=@{}
    foreach ($class in 'EnumerationAttribute','IntegerAttribute') {
        $rows=@(Get-CimInstance -Namespace 'root\dcim\sysman\biosattributes' -ClassName $class -OperationTimeoutSec 20 -ErrorAction Stop)
        foreach ($item in $rows) {
            $name=[string]$item.AttributeName
            if ($name -in 'AutoOnThu','AutoOnThurs') { $name='AutoOnThur' }
            if (!$Wanted.Contains($name)) { continue }
            if ($map.ContainsKey($name)) { throw "Ambiguous Dell BIOS attribute $name." }
            $map[$name]=$item
        }
    }
    return $map
}

function Read-DellPower {
    param([hashtable]$Attributes)
    $values=@{}
    $days=[ordered]@{}
    foreach ($name in (Get-DellPowerFields).Keys) {
        if (!$Attributes.ContainsKey($name)) { throw "Missing Dell BIOS attribute $name." }
        $values[$name]=ConvertTo-DellSetting $name $Attributes[$name].CurrentValue
        if (!$values[$name]) { throw "Empty Dell BIOS attribute $name." }
    }
    if ($values.AutoOnHr -notmatch '^\d{1,2}$' -or $values.AutoOnMn -notmatch '^\d{1,2}$') {
        throw 'Invalid Dell AutoOn hour or minute.'
    }
    foreach ($day in 'Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday') {
        $key=if ($day -eq 'Thursday') { 'AutoOnThur' } else { 'AutoOn'+$day.Substring(0,3) }
        if ($values[$key] -notin 'Enabled','Disabled') { throw "Unknown Dell $key selection." }
        $days[$day]=($values[$key] -eq 'Enabled')
    }
    return New-PowerReading $values.AutoOn ([int]$values.AutoOnHr) ([int]$values.AutoOnMn) $days
}

function Get-VendorFreezeState {
    # Query only. Never initiate a thaw, change the schedule or request a restart.
    try {
        $folders=@("$env:ProgramFiles\Faronics\Deep Freeze","$env:SystemDrive\Program Files (x86)\Faronics\Deep Freeze")
        $files=@("$env:WINDIR\SysWOW64\DFC.exe","$env:WINDIR\System32\DFC.exe") + @(
            foreach ($folder in $folders) { "$folder\Install C-0\DFC.exe"; "$folder\DFC.exe" }
        )
        foreach ($file in $files) {
            if (!(Test-Path -LiteralPath $file -PathType Leaf -ErrorAction Stop)) { continue }
            $info=[Diagnostics.ProcessStartInfo]::new()
            $info.FileName=$file
            $info.Arguments='get /ISFROZEN'
            $info.UseShellExecute=$false
            $info.CreateNoWindow=$true
            $proc=[Diagnostics.Process]::Start($info)
            try {
                if (!$proc.WaitForExit(8000)) {
                    try { $proc.Kill() } catch { }
                    throw 'DFC status check timed out.'
                }
                switch ($proc.ExitCode) {
                    0 { return 'Thawed' }
                    1 { return 'Frozen' }
                    default { throw "Unexpected DFC status $($proc.ExitCode)." }
                }
            } finally { $proc.Dispose() }
        }
        # Do not equate a missing command with an unprotected machine.
        $pattern='DeepFrz|DfDisk|FarDisk|DFVol|DFServ|Deep\s*Freeze'
        foreach ($class in 'Win32_SystemDriver','Win32_Service') {
            $list=@(Get-CimInstance -ClassName $class -OperationTimeoutSec 15 -ErrorAction Stop)
            if (!$list.Count) { throw "No results for $class." }
            foreach ($entry in $list) {
                if ("$($entry.Name) $($entry.DisplayName) $($entry.PathName)" -match $pattern) {
                    throw "Deep Freeze component $($entry.Name) is present without DFC."
                }
            }
        }
        foreach ($entry in (Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction Stop)) {
            if ($entry.PSChildName -match $pattern) { throw 'Deep Freeze service registration found without DFC.' }
        }
        foreach ($entry in (Get-ChildItem -LiteralPath "$env:WINDIR\System32\drivers" -Filter '*.sys' -ErrorAction Stop)) {
            if ($entry.Name -match $pattern) { throw 'Deep Freeze driver found without DFC.' }
        }
        foreach ($folder in $folders) {
            if (Test-Path -LiteralPath "$folder\Install C-0\FrzState2k.exe" -ErrorAction Stop) {
                throw 'Deep Freeze installation found without DFC.'
            }
        }
        return 'NotInstalled'
    } catch {
        $script:FreezeNote=$_.Exception.Message
        return 'Unknown'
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


$script:DesiredBiosValues=[ordered]@{}
if (!$SkipPowerOn) { $script:DesiredBiosValues=Get-DellPowerFields }
if (!$PowerOnOnly) {
    $script:DesiredBiosValues['WakeOnLan']='LanOnly'
    $script:DesiredBiosValues['DeepSleepCtrl']='Disabled'
    if ($SetupPassword.Length -gt 0) { $script:DesiredBiosValues['AdminSetupLockout']='Enabled' }
}

function Test-DellAdminPasswordSet {
    $rows = @(Get-CimInstance -Namespace 'root\dcim\sysman\wmisecurity' -ClassName PasswordObject -Filter "NameId='Admin'" -OperationTimeoutSec 20 -ErrorAction Stop)
    if ($rows.Count -ne 1 -or [string]$rows[0].IsPasswordSet -notin @('0','1','False','True')) {
        throw 'Dell BIOS administrator password state is unavailable.'
    }
    return ([string]$rows[0].IsPasswordSet -in '1','True')
}

function Install-DellAdminPassword {
    $interfaces = @(Get-CimInstance -Namespace 'root\dcim\sysman\wmisecurity' -ClassName SecurityInterface -OperationTimeoutSec 20 -ErrorAction Stop)
    if ($interfaces.Count -ne 1) { throw 'Expected exactly one Dell SecurityInterface.' }
    $argsMap = @{ SecType=[uint32]0; SecHndCount=[uint32]0; SecHandle=[byte[]]@()
                  NameId='Admin'; OldPassword=''; NewPassword=$SetupPassword }
    try {
        $reply = Invoke-CimMethod -InputObject $interfaces[0] -MethodName SetNewPassword -Arguments $argsMap -OperationTimeoutSec 20 -ErrorAction Stop
    } catch { throw 'Dell BIOS administrator password creation failed during the CIM call.' }
    if ($null -eq $reply -or !$reply.PSObject.Properties['Status'] -or [string]$reply.Status -ne '0') {
        throw 'Dell did not return a successful password provisioning status.'
    }
    if (!(Test-DellAdminPasswordSet)) { throw 'Dell did not confirm the administrator password was set.' }
}

function Write-Log {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR')]
        [string]$Level = 'INFO'
    )

    $line = '[{0}] [{1,-5}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Host $line
    $script:DellBiosLogLines.Add($line)
    $bytes=(New-Object System.Text.UTF8Encoding($false)).GetBytes($line+[Environment]::NewLine)
    for ($attempt = 1; $attempt -le 5; $attempt++) {
        $stream=$null
        try {
            $stream=[IO.File]::Open($script:DellBiosLogPath,[IO.FileMode]::Append,[IO.FileAccess]::Write,([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
            $stream.Write($bytes,0,$bytes.Length)
            $stream.Flush()
            return
        }
        catch {
            if ($attempt -lt 5) { Start-Sleep -Milliseconds (150 * $attempt) }
        }
        finally { if ($null -ne $stream) { $stream.Dispose() } }
    }

    # Keep the complete log in memory, even if every disk write is unavailable.
    # A fresh staged file avoids a persistent exclusive lock on the previous path.
    try {
        $fallback=Join-Path $StagingLogRoot ('Dell-BIOS-recovered-'+[guid]::NewGuid().ToString('N')+'.log')
        [IO.File]::WriteAllLines($fallback,$script:DellBiosLogLines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
        $script:DellBiosLogPath=$fallback
    }
    catch {
        if (-not $script:DellBiosLogWarningShown) {
            Write-Warning 'Disk logging is unavailable. BIOS processing continues; log messages remain visible in this console.'
            $script:DellBiosLogWarningShown=$true
        }
    }
}

function Publish-CompletedLog {
    [CmdletBinding()]
    param()

    if ($script:DellBiosLogLines.Count -eq 0) { return }
    $completed=$null
    try {
        # Rebuild from memory so failed appends cannot omit earlier messages.
        $completed=Join-Path $StagingLogRoot ('Dell-BIOS-completed-'+[guid]::NewGuid().ToString('N')+'.tmp')
        [IO.File]::WriteAllLines($completed,$script:DellBiosLogLines.ToArray(),(New-Object System.Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $completed -Destination $PublishedLogPath -ErrorAction Stop
        if ($script:DellBiosLogPath -ne $PublishedLogPath) {
            Remove-Item -LiteralPath $script:DellBiosLogPath -Force -ErrorAction SilentlyContinue
        }
        Write-Host ("Published completed Dell BIOS log: {0}" -f $PublishedLogPath)
    }
    catch {
        $script:PublishFailed=$true
        Write-Warning ("Unable to publish completed Dell BIOS log to {0}: {1}" -f $PublishedLogPath, $_.Exception.Message)
        if ($null -ne $completed -and (Test-Path -LiteralPath $completed -PathType Leaf)) {
            Write-Warning ("Complete log retained at: {0}" -f $completed)
        } else {
            Write-Warning ("Staged log path: {0}. Console output remains available." -f $script:DellBiosLogPath)
        }
    }
}

function Get-DellStep {
    param([string]$Name,[string]$Target,[hashtable]$Attributes)
    $step=[pscustomobject]@{Name=$Name; ActualName=$Name; Desired=$Target; Before=$null; After=$null
        Status='Unsupported'; MethodStatus=$null; Error=$null; WriteValue=$Target}
    if (!$Attributes.ContainsKey($Name)) { $step.Error='Attribute is missing.'; return $step }
    $item=$Attributes[$Name]
    $step.ActualName=[string]$item.AttributeName
    if (!$item.PSObject.Properties['CurrentValue']) { $step.Error='Missing current value.'; return $step }
    $step.Before=ConvertTo-DellSetting $Name $item.CurrentValue
    if (!$step.Before) { $step.Error='No current value.'; return $step }
    if ($Name -match '^AutoOn(?:Sun|Mon|Tue|Wed|Thur|Fri|Sat)$' -and $step.Before -notin 'Enabled','Disabled') {
        $step.Error='Invalid day selection.'; return $step
    }
    if ($Name -in 'AutoOnHr','AutoOnMn' -and ($step.Before -notmatch '^\d{1,2}$' -or
        ($Name -eq 'AutoOnHr' -and [int]$step.Before -gt 23) -or [int]$step.Before -gt 59)) {
        $step.Error='Invalid clock value.'; return $step
    }
    if ($step.Before -ieq $Target) { $step.Status='AlreadyCompliant'; return $step }
    if (!$item.PSObject.Properties['ReadOnly'] -or [string]$item.ReadOnly -notin '0','False') {
        $step.Status='ReadOnly'; $step.Error='Not confirmed writable.'; return $step
    }
    if ($Name -in 'AutoOnHr','AutoOnMn') {
        if (!$item.PSObject.Properties['LowerBound'] -or !$item.PSObject.Properties['UpperBound'] -or
            $null -eq $item.LowerBound -or $null -eq $item.UpperBound -or
            [long]$item.LowerBound -gt 0 -or [long]$item.UpperBound -lt 0) {
            $step.Error='Invalid value or midnight outside supported range.'; return $step
        }
    } else {
        if (!$item.PSObject.Properties['PossibleValue']) { $step.Error='No enumeration values.'; return $step }
        $options=@($item.PossibleValue | Where-Object { (ConvertTo-DellSetting $Name $_) -ieq $Target })
        if ($options.Count -ne 1) { $step.Error='Target option is unavailable or ambiguous.'; return $step }
        $step.WriteValue=[string]$options[0]
    }
    $step.Status='NeedsChange'
    return $step
}

function New-DellBiosPlan {
    param([hashtable]$Attributes)
    foreach ($name in $script:DesiredBiosValues.Keys) {
        Get-DellStep -Name $name -Target $script:DesiredBiosValues[$name] -Attributes $Attributes
    }
}

function Set-DellCimAttribute {
    param([object]$Interface,$Step,[byte[]]$PasswordBytes=@())
    $name=$Step.Name
    if (!$script:DesiredBiosValues.Contains($name) -or
        $script:DesiredBiosValues[$name] -ine (ConvertTo-DellSetting $name $Step.WriteValue) -or
        ($Step.ActualName -ine $name -and !($name -eq 'AutoOnThur' -and $Step.ActualName -in 'AutoOnThu','AutoOnThurs'))) {
        throw 'BIOS write outside the approved settings.'
    }
    $sec=[uint32]0
    if ($PasswordBytes.Length) { $sec=[uint32]1 }
    $arguments=@{SecType=$sec; SecHndCount=[uint32]$PasswordBytes.Length; SecHandle=[byte[]]$PasswordBytes
        AttributeName=$Step.ActualName; AttributeValue=$Step.WriteValue}
    try {
        $response=Invoke-CimMethod -InputObject $Interface -MethodName SetAttribute -Arguments $arguments -OperationTimeoutSec 20 -ErrorAction Stop
    } catch { throw "Dell SetAttribute failed for $name. Further BIOS writes stopped." }
    if ($null -eq $response -or !$response.PSObject.Properties['Status'] -or [string]$response.Status -notmatch '^\d+$') {
        throw "No valid Dell SetAttribute status for $name."
    }
    return [int]$response.Status
}

function Invoke-DellPowerConfiguration {
    param([switch]$CheckOnly,[Security.SecureString]$Password)
    $power=New-PowerOnRecord 'Dell'
    $power.Backend='DirectCIM'
    $result=[ordered]@{
        ComputerName=$env:COMPUTERNAME; RunId=$script:RunId; ParentRunId=$ParentRunId; ScriptVersion='2.4.2'
        StartTime=[datetime]::UtcNow.ToString('o'); EndTime=$null; Model=$null; BIOSVersion=$null; Backend='DirectCIM'
        AuditOnly=[bool]$CheckOnly; PowerOnOnly=[bool]$PowerOnOnly; Status='Running'; Compliant=$false
        AdminPasswordState='NotRequested'; SettingsChanged=0; FailureMessage=$null; Settings=@()
        BiosAutoPowerOn=$power; DeepFreezeState='Unchecked'
    }
    [byte[]]$passwordBytes=@()
    $ownsSecure=$false
    $readFinal=$false
    $authDenied=$false
    $schedule=Get-DellPowerFields
    try {
        $system=Get-CimInstance -ClassName Win32_ComputerSystem -OperationTimeoutSec 20 -ErrorAction Stop
        $result.ComputerName=[string]$system.Name
        $result.Model=[string]$system.Model
        if ([string]$system.Manufacturer -notmatch '^Dell\b') { $result.Status='SkippedNonDell'; return $result }
        $result.BIOSVersion=[string](Get-CimInstance -ClassName Win32_BIOS -OperationTimeoutSec 20 -ErrorAction Stop).SMBIOSBIOSVersion
        if ($SkipPowerOn) { $power.Status='Skipped' }
        if (!$CheckOnly) {
            $result.DeepFreezeState=Get-VendorFreezeState
            if ($result.DeepFreezeState -notin 'Thawed','NotInstalled') { throw "Deep Freeze state $($result.DeepFreezeState). No firmware writes permitted." }
        }
        $attributes=Get-DellCimAttributes $script:DesiredBiosValues
        $plan=@(New-DellBiosPlan $attributes)
        $result.Settings=$plan
        $readFinal=$true
        if (!$SkipPowerOn) {
            try { Set-PowerObservation $power (Read-DellPower $attributes) -Before }
            catch { Write-Log "Initial schedule incomplete. $($_.Exception.Message)" WARN }
        }
        foreach ($entry in $plan) {
            Write-Log "$($entry.Name) before=$($entry.Before) desired=$($entry.Desired) status=$($entry.Status)"
        }
        $changes=@($plan | Where-Object Status -eq 'NeedsChange')
        # Unsupported ancillary features must not block Auto On. Conversely, do
        # not edit only part of a schedule when SelectDays is already active.
        $modeStep=@($plan | Where-Object Name -eq 'AutoOn')
        $switching=(!$SkipPowerOn -and $modeStep.Count -eq 1 -and $modeStep[0].Status -eq 'NeedsChange')
        $badSchedule=@($plan | Where-Object { $schedule.Contains($_.Name) -and $_.Status -in 'Unsupported','ReadOnly' })
        # Changing modes may expose missing or locked dependent fields, but it
        # cannot make an invalid clock value or unsupported target safe.
        $invalid=@($badSchedule | Where-Object { $_.Status -ne 'ReadOnly' -and $_.Error -ne 'Attribute is missing.' })
        $blockPower=($invalid.Count -gt 0 -or ($badSchedule.Count -gt 0 -and !$switching))
        if ($blockPower) {
            $power.Message='Unavailable or read-only schedule controls. '+(($badSchedule | ForEach-Object { $_.Name }) -join ', ')
            Write-Log $power.Message WARN
            $changes=@($changes | Where-Object { !$schedule.Contains($_.Name) })
        }
        $adminSet=$null
        if ((!$PowerOnOnly -and $SetupPassword.Length) -or (!$CheckOnly -and $changes.Count)) {
            $adminSet=Test-DellAdminPasswordSet
            $result.AdminPasswordState=if ($adminSet) { 'AlreadySet' } else { 'NotSet' }
        }
        $interface=$null
        if (!$CheckOnly -and $changes.Count) {
            $interfaces=@(Get-CimInstance -Namespace $script:DellBiosNamespace -ClassName BIOSAttributeInterface -OperationTimeoutSec 20 -ErrorAction Stop)
            if ($interfaces.Count -ne 1) { throw 'Expected one Dell BIOSAttributeInterface. Changes blocked.' }
            $interface=$interfaces[0]
        }
        # The schedule-only path never provisions a password or changes setup lockout.
        if (!$PowerOnOnly -and $SetupPassword.Length -gt 0 -and !$adminSet) {
            if ($CheckOnly) { $result.AdminPasswordState='NeedsPassword' }
            else {
                Install-DellAdminPassword
                $adminSet=$true
                $Password=$null
                $result.AdminPasswordState='CreatedAndVerified'
                $attributes=Get-DellCimAttributes $script:DesiredBiosValues
            }
        }
        if (!$CheckOnly -and $changes.Count) {
            if ($adminSet) {
                if (!$Password -and $SetupPassword.Length) {
                    $Password=ConvertTo-SecureString -String $SetupPassword -AsPlainText -Force
                    $ownsSecure=$true
                }
                if (!$Password -or !$Password.Length) { throw 'An existing BIOS administrator password is required.' }
                $pointer=[IntPtr]::Zero
                $plain=$null
                try {
                    $pointer=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)
                    $plain=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
                    $passwordBytes=[Text.Encoding]::UTF8.GetBytes($plain)
                } finally {
                    $plain=$null
                    if ($pointer -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer) }
                }
            }
            foreach ($entry in $plan) {
                $isPower=$schedule.Contains($entry.Name)
                if ($isPower -and $blockPower) { continue }
                # Some Dell models expose day toggles only after selecting SelectDays.
                # Refresh the entire plan before writing any dependent time or day.
                if ($entry.Name -eq 'AutoOnHr') {
                    $unavailable=@(New-DellBiosPlan $attributes | Where-Object {
                        $schedule.Contains($_.Name) -and $_.Status -in 'Unsupported','ReadOnly'
                    })
                    if ($unavailable.Count) {
                        $blockPower=$true
                        $power.Message='Schedule fields unavailable after mode selection. '+(($unavailable | ForEach-Object { $_.Name }) -join ', ')
                        Write-Log $power.Message WARN
                        continue
                    }
                }
                $step=Get-DellStep $entry.Name $entry.Desired $attributes
                $entry.Status=$step.Status
                $entry.Error=$step.Error
                $entry.ActualName=$step.ActualName
                $entry.WriteValue=$step.WriteValue
                if ($step.Status -ne 'NeedsChange') {
                    if ($isPower -and $step.Status -ne 'AlreadyCompliant') {
                        $blockPower=$true
                        $power.Message="Power setting $($step.Name) became unavailable. Further schedule writes stopped."
                        Write-Log $power.Message WARN
                    }
                    continue
                }
                if ($isPower) { $power.Attempted=$true }
                try {
                    $code=Set-DellCimAttribute -Interface $interface -Step $step -PasswordBytes $passwordBytes
                    $entry.MethodStatus=$code
                    if ($code -eq 3) { $authDenied=$true; throw 'Access denied by Dell BIOS. Further writes stopped.' }
                    if ($code -ne 0) { throw "Dell firmware status $code." }
                    $attributes=Get-DellCimAttributes $script:DesiredBiosValues
                    if (!$attributes.ContainsKey($entry.Name)) { throw 'Attribute missing after write.' }
                    $entry.After=ConvertTo-DellSetting $entry.Name $attributes[$entry.Name].CurrentValue
                    if ($entry.After -ine $entry.Desired) { throw 'Firmware readback mismatch.' }
                    $entry.Status='AppliedAndVerified'
                    $result.SettingsChanged++
                    Write-Log "Verified $($entry.Name)=$($entry.After)" OK
                } catch {
                    $entry.Status='Failed'
                    $entry.Error=$_.Exception.Message
                    Write-Log "$($entry.Name) failed. $($entry.Error)" ERROR
                    if ($isPower) { $blockPower=$true; $power.Message=$entry.Error }
                    if ($authDenied -or $null -eq $entry.MethodStatus) { break }
                }
            }
        }
    } catch {
        $result.FailureMessage=$_.Exception.Message
        Write-Log $result.FailureMessage ERROR
    } finally {
        if ($passwordBytes.Length) { [Array]::Clear($passwordBytes,0,$passwordBytes.Length) }
        if ($ownsSecure -and $null -ne $Password) { $Password.Dispose() }
        if ($readFinal) {
            try {
                $final=Get-DellCimAttributes $script:DesiredBiosValues
                foreach ($entry in $result.Settings) {
                    # Do not retain an earlier successful value if final discovery failed.
                    $entry.After=$null
                    if ($final.ContainsKey($entry.Name)) { $entry.After=ConvertTo-DellSetting $entry.Name $final[$entry.Name].CurrentValue }
                    if ($entry.After -ine $entry.Desired -and $entry.Status -in 'AlreadyCompliant','AppliedAndVerified') {
                        $entry.Status='Failed'
                        $entry.Error='Final snapshot differs from expected value.'
                    }
                }
                if (!$SkipPowerOn) {
                    Set-PowerObservation $power (Read-DellPower $final)
                    if (!$power.Compliant -and !$CheckOnly) { $power.Status='Failed' }
                }
                $bad=@($result.Settings | Where-Object { $_.After -ine $_.Desired -or $_.Status -eq 'Failed' })
                $result.Compliant=(!$bad.Count -and $result.AdminPasswordState -ne 'NeedsPassword' -and !$result.FailureMessage)
            } catch {
                if (!$SkipPowerOn) { Clear-PowerObservation $power; $power.Message=$_.Exception.Message }
                if (!$result.FailureMessage) { $result.FailureMessage=$_.Exception.Message }
            }
        }
        if ($result.Status -ne 'SkippedNonDell') {
            if ($result.FailureMessage) { $result.Status='Failed' }
            elseif ($result.Compliant) { $result.Status='Verified' }
            elseif ($CheckOnly) { $result.Status='NeedsChanges' }
            else { $result.Status='Incomplete'; $result.FailureMessage='One or more BIOS settings could not be verified.' }
            if (!$SkipPowerOn) {
                Write-Log "BIOS Auto On $($power.Status). Target Sunday and Monday only at 00:00. Observed days=$($power.ObservedDays) time=$($power.ObservedTime) mode=$($power.ObservedMode)."
            }
        }
        $result.EndTime=[datetime]::UtcNow.ToString('o')
    }
    return $result
}

$mutex=$null
$held=$false
$exitCode=1
$result=$null
$script:PublishFailed=$false
try {
    if ($PowerOnOnly -and $SkipPowerOn) { throw 'Conflicting power schedule switches.' }
    if (![Environment]::Is64BitProcess -and [Environment]::Is64BitOperatingSystem) { throw 'Use native 64-bit Windows PowerShell.' }
    $mutex=[Threading.Mutex]::new($false,'Global\Compton_DellBiosPowerConfiguration')
    try { $held=$mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $held=$true }
    if (!$held) { $exitCode=20; throw 'Another Dell BIOS power configuration process is running.' }
    foreach ($directory in @($LogRoot,$StagingLogRoot)) {
        if (!(Test-Path -LiteralPath $directory -PathType Container)) { New-Item -Path $directory -ItemType Directory -Force | Out-Null }
    }
    Write-Log "Starting Dell BIOS configuration v2.4.2. Direct CIM. Run $script:RunId."
    $result=Invoke-DellPowerConfiguration -CheckOnly:$AuditOnly -Password $BiosAdminPassword
    if ($result.Compliant -or $result.Status -eq 'SkippedNonDell') { $exitCode=0 }
    elseif ($result.Status -eq 'NeedsChanges') { $exitCode=2 }
    $json=$result | ConvertTo-Json -Depth 8
    $latest=if ($PowerOnOnly) { 'Set-Dell-BIOS-Settings.power.latest.json' } else { 'Set-Dell-BIOS-Settings.latest.json' }
    foreach ($destination in @([IO.Path]::ChangeExtension($PublishedLogPath,'.json'),(Join-Path $LogRoot $latest))) {
        try { Write-JsonAtomically -Path $destination -Json $json }
        catch {
            $script:PublishFailed=$true
            Write-Log "Could not save Dell BIOS report $destination." WARN
        }
    }
    $result.Settings | Format-Table Name,Before,Desired,After,Status -AutoSize | Out-Host
    Write-Host "Computer=$($result.ComputerName) Status=$($result.Status) Compliant=$($result.Compliant) Changed=$($result.SettingsChanged)"
} catch { Write-Host "Dell BIOS configuration stopped. $($_.Exception.Message)" -ForegroundColor Red }
finally {
    if ($held) {
        try { Publish-CompletedLog } catch { $script:PublishFailed=$true; Write-Warning 'Dell log publication failed.' }
        $mutex.ReleaseMutex()
    }
    if ($mutex) { $mutex.Dispose() }
}
if ($script:PublishFailed -and $exitCode -eq 0) { $exitCode=1 }
if ($ParentRunId -and $result) {
    $schedule=$result.BiosAutoPowerOn
    $receipt=[ordered]@{
        Policy='SunMonMidnight-v1'; ParentRunId=$ParentRunId; ComputerName=$result.ComputerName
        ScriptVersion=$result.ScriptVersion; PowerOnOnly=$result.PowerOnOnly; Status=$result.Status
        SettingsChanged=$result.SettingsChanged; Attempted=$schedule.Attempted
        BeforeDays=$schedule.BeforeDays; BeforeTime=$schedule.BeforeTime; BeforeMode=$schedule.BeforeMode
    }
    Write-Output ('CC05_RESULT '+($receipt | ConvertTo-Json -Compress))
}
exit $exitCode
