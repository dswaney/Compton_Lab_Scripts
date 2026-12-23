# TechConsoleForcePatch: 1.0.0
# Changes v2.3.6 (2026-12-03): Replace upgrade --all with per-ID passes that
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
# ScriptVersion: 2.3.6
# LastUpdated: 2026-12-03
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
    # Legacy timeout parameters retained for caller compatibility; shared task budget governs waits.
    [ValidateRange(5,120)][int]$WingetPreflightTimeoutSeconds = 20,
    [ValidateRange(10,600)][int]$WingetQueryTimeoutSeconds = 120,
    [ValidateRange(1,120)][int]$WingetUpgradeTimeoutMinutes = 45,
    [switch]$IncludeUnknown = $true,
    [switch]$IncludePinned = $false,

    [switch]$AttemptMSStore = $false,
    [switch]$UpdateOffice = $true,
    [int]$OfficeWaitMinutes = 30,
    [string]$LogPath = "$env:SystemDrive\Logs\03_Weekend_Apps_Update.log"
,
    [switch]$Force
)

# Packages deliberately deferred from unattended targeted retries.
# App Installer contains WinGet itself and can fail when attempting to update
# the servicing component that is currently executing the maintenance run.
$SpecialHandlingPackageIds = @(
    'Microsoft.AppInstaller'
)

$ErrorActionPreference = 'Stop'

$ScriptVersion = '2.3.6'
$ScriptName = '03_Weekend_Apps_Update.ps1'
$ComputerName = $env:COMPUTERNAME
$ExecutionStart = Get-Date
$script:EffectiveExecutionMode = 'Manual'
$script:TaskDeadline = $null
$script:TaskTimeLimit = $null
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
$script:WingetArchiveSettings = [ordered]@{ Status='NotRun' }
$ApplicationResults = New-Object System.Collections.Generic.List[object]
$TelemetryDirectory = Join-Path $env:SystemDrive 'Logs'
$TelemetryNdjsonPath = Join-Path $TelemetryDirectory 'Maintenance-Telemetry.ndjson'
$TelemetryLatestPath = Join-Path $TelemetryDirectory '03_Weekend_Apps_Update.latest.json'
$ApplicationInventoryPath = Join-Path $TelemetryDirectory '03_Weekend_Apps_Update.app-inventory.latest.json'

$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -ErrorAction Stop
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

    try {
        $logDir = Split-Path -Path $LogPath -Parent
        if (-not [string]::IsNullOrWhiteSpace($logDir) -and -not (Test-Path -Path $logDir)) {
            New-Item -Path $logDir -ItemType Directory -Force | Out-Null
        }
        Add-Content -Path $LogPath -Value $line -Encoding UTF8
    }
    catch {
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

# Only registered Microsoft packages in WindowsApps qualify.
function Get-WingetCandidates {
    Get-TechWingetCandidates
}

$script:TechSourceChecks = @{}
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
    $task = Get-ScheduledTask -TaskName $ScheduledTaskName -ErrorAction SilentlyContinue
    $system = [Security.Principal.WindowsIdentity]::GetCurrent().IsSystem
    $scheduled = ($ExecutionMode -eq 'Scheduled') -or (
        $ExecutionMode -eq 'Auto' -and $system -and $null -ne $task -and $task.State -eq 'Running')
    if (-not $scheduled) {
        Write-Log 'Execution mode: Manual. Process and output waits have no time limit.' 'INFO'
        return
    }
    if ($null -eq $task) { throw "Cannot resolve scheduled task '$ScheduledTaskName'; refusing an unbounded scheduled run." }
    $script:EffectiveExecutionMode = 'Scheduled'
    $limit = [Xml.XmlConvert]::ToTimeSpan([string]$task.Settings.ExecutionTimeLimit)
    $script:TaskTimeLimit = $limit.ToString()
    if ($limit -eq [timespan]::Zero) {
        Write-Log 'Scheduled task has no execution time limit; process waits are unlimited.' 'INFO'
        return
    }
    $info = Get-ScheduledTaskInfo -TaskName $ScheduledTaskName -ErrorAction Stop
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
    param([string]$Path,[string[]]$Arguments,[int]$TimeoutSeconds)
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = New-Object System.Diagnostics.ProcessStartInfo
    $p.StartInfo.FileName=$Path
    $p.StartInfo.Arguments=(@($Arguments | ForEach-Object { ConvertTo-WingetNativeArgument $_ }) -join ' ')
    $p.StartInfo.UseShellExecute=$false; $p.StartInfo.CreateNoWindow=$true
    $p.StartInfo.RedirectStandardOutput=$true; $p.StartInfo.RedirectStandardError=$true
    try {
        if (-not $p.Start()) { throw 'Process did not start.' }
        $stdout=$p.StandardOutput.ReadToEndAsync(); $stderr=$p.StandardError.ReadToEndAsync()
        $waitBudget = Get-ApplicationRemainingSeconds
        if ($waitBudget -eq 0) { $p.WaitForExit(); $exited = $true }
        else { $exited = $p.WaitForExit($waitBudget * 1000) }
        if (-not $exited) {
            try { $p.Kill() } catch {}
            $null=$p.WaitForExit(5000)
            return [pscustomobject]@{ Status='TimedOut'; ExitCode=$null; RawOutput=@(); Error='WinGet time limit exceeded. Child installers may still be running; inspect before retrying.' }
        }
        # Installer children can retain inherited pipe handles after winget exits.
        $outputBudget = Get-ApplicationRemainingSeconds
        if ($outputBudget -eq 0) {
            $stdout.Wait(); $stderr.Wait(); $streamsComplete = $true
        }
        else {
            $streamsComplete = $stdout.Wait($outputBudget * 1000)
            if ($streamsComplete) { $streamsComplete = $stderr.Wait((Get-ApplicationRemainingSeconds) * 1000) }
        }
        if (-not $streamsComplete) {
            return [pscustomobject]@{ Status='OutputTimedOut'; ExitCode=$p.ExitCode; RawOutput=@(); Error='WinGet output streams did not close; inspect child installers before retrying.' }
        }
        [pscustomobject]@{ Status='Completed'; ExitCode=$p.ExitCode; RawOutput=@(($stdout.Result+"`n"+$stderr.Result) -split "`r?`n"); Error=$null }
    } catch {
        [pscustomobject]@{ Status='LaunchFailed'; ExitCode=$null; RawOutput=@(); Error=$_.Exception.Message }
    } finally { $p.Dispose() }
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

# Runs winget with the supplied arguments, captures output, logs it, and returns a structured result object.
function Invoke-Winget {
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,
        [switch]$IgnoreExitCode
    )

    if ($script:WingetExecutionBlocked) { throw "WinGet execution blocked: $script:WingetBlockReason" }
    $wingetPath = Get-WingetPath
    if (-not $wingetPath) {
        throw "winget.exe was not found on this system."
    }

    # Each upgrade must name an approved source. Verify its identity before its first use.
    $index = [array]::IndexOf($Arguments,'--source')
    if ($Arguments[0] -eq 'source') {
        if (($Arguments -join ' ') -ne 'source update --name winget') { throw 'Unexpected source operation.' }
        $approvedSource = 'winget'
    } elseif ($index -ge 0 -and ($index + 1) -lt $Arguments.Count) {
        $approvedSource = $Arguments[$index+1]
    } else { throw 'WinGet operation has no approved source.' }
    if ($approvedSource -notin @('winget','msstore')) { throw 'Unexpected WinGet source.' }
    if ($script:TechSourceChecks[$approvedSource] -ne $wingetPath) {
        Assert-TechWingetSource $wingetPath $approvedSource
        $script:TechSourceChecks[$approvedSource] = $wingetPath
    }
    $display = $Arguments -join ' '
    Write-Log "Running: winget $display" 'INFO'

    $timeout = Get-ApplicationRemainingSeconds
    $processResult = Invoke-WingetNativeProcess -Path $wingetPath -Arguments $Arguments -TimeoutSeconds $timeout
    $script:WingetInvocations.Add([pscustomobject]@{ Arguments=$display; Status=$processResult.Status; ExitCode=$processResult.ExitCode; TimeoutSeconds=$timeout; Error=$processResult.Error }) | Out-Null
    if ($processResult.Status -ne 'Completed') {
        $script:WingetExecutionBlocked = $true
        $script:WingetBlockReason = "$($processResult.Status): $($processResult.Error)"
        throw "WinGet $($processResult.Status): $($processResult.Error)"
    }
    $rawOutput = $processResult.RawOutput
    $exitCode = $processResult.ExitCode
    $cleanOutput = Get-CleanWingetOutput -RawOutput @($rawOutput)

    foreach ($line in $cleanOutput) {
        Write-Log $line 'INFO'
    }

    if (-not $IgnoreExitCode -and $exitCode -ne 0) {
        throw "winget exited with code $exitCode while running: $display"
    }

    return [PSCustomObject]@{
        ExitCode  = $exitCode
        RawOutput = @($rawOutput)
        Output    = @($cleanOutput)
    }
}

# Enables modern TLS defaults and raises the connection limit to reduce network-related package source issues.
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

# Classic context-menu configuration was moved to 02_Remove_User_Profiles.ps1.


# Returns the installed version for one package after remediation.
# This is used to record a real "after" version instead of assuming the target version installed.
function Get-InstalledPackageVersion {
    param(
        [Parameter(Mandatory)][string]$Id,
        [string]$Source = 'winget'
    )

    try {
        $args = @('list', '--id', $Id, '--exact', '--disable-interactivity')
        if (-not [string]::IsNullOrWhiteSpace($Source)) {
            $args += @('--source', $Source)
        }

        $result = Invoke-Winget -Arguments $args -IgnoreExitCode
        if ($result.ExitCode -ne 0) { return $null }

        $lines = @($result.Output)
        $header = $null
        $headerIndex = -1

        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ([string]$lines[$i] -match '^Name\s+Id\s+Version(?:\s+Available)?(?:\s+Source)?$') {
                $header = [string]$lines[$i]
                $headerIndex = $i
                break
            }
        }

        if ($null -eq $header -or $headerIndex -lt 0) { return $null }

        $idIndex = $header.IndexOf('Id')
        $versionIndex = $header.IndexOf('Version', $idIndex + 2)
        $availableIndex = $header.IndexOf('Available', $versionIndex + 7)
        $sourceIndex = $header.IndexOf('Source', $versionIndex + 7)

        foreach ($line in $lines[($headerIndex + 1)..($lines.Count - 1)]) {
            $raw = [string]$line
            if ([string]::IsNullOrWhiteSpace($raw) -or $raw.Trim() -match '^-{3,}') { continue }
            if ($raw.Length -le $versionIndex) { continue }

            try {
                $rowId = $raw.Substring($idIndex, $versionIndex - $idIndex).Trim()
                if ($rowId -ne $Id) { continue }

                $endIndex = $raw.Length
                if ($availableIndex -gt $versionIndex) { $endIndex = $availableIndex }
                elseif ($sourceIndex -gt $versionIndex) { $endIndex = $sourceIndex }

                return $raw.Substring($versionIndex, $endIndex - $versionIndex).Trim()
            }
            catch { }
        }
    }
    catch { }

    return $null
}

# Collects all upgradeable packages including pinned packages. Comparing this
# inventory to the normal inventory lets us identify upgrades that WinGet hides
# because they are pinned when -IncludePinned is not enabled.
function Get-UpgradeInventoryIncludingPinned {
    param([string]$Source = 'winget')

    $args = @('upgrade', '--source', $Source, '--include-pinned')
    if ($IncludeUnknown) { $args += '--include-unknown' }

    return (Invoke-Winget -Arguments $args -IgnoreExitCode)
}

# Refreshes winget package sources before inventory collection and upgrades are attempted.
function Update-WingetSources {
    Initialize-WingetPreflight

    Write-Log "Refreshing WinGet sources..." 'INFO'
    $null = Invoke-Winget -Arguments @('source', 'update', '--name', 'winget') -IgnoreExitCode
    Write-Log "WinGet source refresh completed." 'OK'
}

# Retrieves the current list of upgradeable packages from a specific winget source.
function Get-UpgradeInventory {
    param([string]$Source = 'winget')

    $args = @('upgrade', '--source', $Source)
    if ($IncludeUnknown) { $args += '--include-unknown' }
    if ($IncludePinned)  { $args += '--include-pinned' }

    return (Invoke-Winget -Arguments $args -IgnoreExitCode)
}

# Parses winget inventory text into normal upgrades and packages that require explicit targeting.
function Parse-WingetInventory {
    param([string[]]$Lines)

    $mainPackages = @()
    $explicitPackages = @()
    $mode = 'None'
    $columns = $null
    $headerRecognized = $false

    foreach ($line in $Lines) {
        if ($null -eq $line) { continue }

        $raw = [string]$line
        $trimmed = $raw.Trim()

        if ([string]::IsNullOrWhiteSpace($trimmed)) {
            continue
        }

        if ($trimmed -match 'require explicit targeting for upgrade' -or
            $trimmed -match 'need to be explicitly upgraded') {
            $mode = 'Explicit'
            $columns = $null
            continue
        }

        # WinGet aligns its output as a fixed-width table. Derive the actual
        # column boundaries from the header instead of assuming two spaces
        # separate every field. This handles package/version values whose
        # spacing changes between WinGet releases.
        if ($trimmed -match '^Name\s+Id\s+Version\s+Available(?:\s+Source)?$') {
            $nameIndex = $raw.IndexOf('Name')
            $idIndex = $raw.IndexOf('Id', $nameIndex + 4)
            $versionIndex = $raw.IndexOf('Version', $idIndex + 2)
            $availableIndex = $raw.IndexOf('Available', $versionIndex + 7)
            $sourceIndex = $raw.IndexOf('Source', $availableIndex + 9)

            if ($nameIndex -ge 0 -and $idIndex -gt $nameIndex -and
                $versionIndex -gt $idIndex -and $availableIndex -gt $versionIndex) {

                $headerRecognized = $true
                $columns = [PSCustomObject]@{
                    Name      = $nameIndex
                    Id        = $idIndex
                    Version   = $versionIndex
                    Available = $availableIndex
                    Source    = $sourceIndex
                }

                if ($mode -eq 'None') {
                    $mode = 'Main'
                }
            }

            continue
        }

        if ($trimmed -match '^-{3,}') { continue }
        if ($trimmed -match '^\d+\s+upgrades available\.?$') { continue }

        if ($trimmed -match '^Installing dependencies:$') { continue }
        if ($trimmed -match '^This package requires the following dependencies:$') { continue }
        if ($trimmed -match '^- Packages$') { continue }
        if ($trimmed -match '^\(\d+/\d+\)\s+Found ') { continue }
        if ($trimmed -match '^Found .+ Version .+$') { continue }
        if ($trimmed -match '^This application is licensed to you by its owner\.$') { continue }
        if ($trimmed -match '^Microsoft is not responsible for, nor does it grant any licenses to, third-party packages\.$') { continue }
        if ($trimmed -match '^Downloading ') { continue }
        if ($trimmed -match '^Successfully verified installer hash$') { continue }
        if ($trimmed -match '^Starting package install\.\.\.$') { continue }
        if ($trimmed -match '^Successfully installed$') { continue }
        if ($trimmed -match '^No installed package found matching input criteria\.$') { continue }
        if ($trimmed -match '^A newer version was found, but the install technology is different from the current version installed\..+$') { continue }

        if ($null -eq $columns -or $mode -eq 'None') {
            continue
        }

        # A package row must extend into the Available column.
        if ($raw.Length -le $columns.Available) {
            continue
        }

        try {
            $name = $raw.Substring(
                $columns.Name,
                $columns.Id - $columns.Name
            ).Trim()

            $id = $raw.Substring(
                $columns.Id,
                $columns.Version - $columns.Id
            ).Trim()

            $version = $raw.Substring(
                $columns.Version,
                $columns.Available - $columns.Version
            ).Trim()

            if ($columns.Source -gt $columns.Available -and
                $raw.Length -gt $columns.Source) {

                $available = $raw.Substring(
                    $columns.Available,
                    $columns.Source - $columns.Available
                ).Trim()

                $source = $raw.Substring($columns.Source).Trim()
            }
            else {
                $available = $raw.Substring($columns.Available).Trim()
                $source = ''
            }

            if ([string]::IsNullOrWhiteSpace($name) -or
                [string]::IsNullOrWhiteSpace($id) -or
                [string]::IsNullOrWhiteSpace($version) -or
                [string]::IsNullOrWhiteSpace($available)) {
                continue
            }

            # Guard against non-package status text being interpreted as a row.
            if ($id -notmatch '^[A-Za-z0-9][A-Za-z0-9._+\-]+$') {
                continue
            }

            $obj = [PSCustomObject]@{
                Name      = $name
                Id        = $id
                Version   = $version
                Available = $available
                Source    = $source
            }

            if ($mode -eq 'Explicit') {
                $explicitPackages += $obj
            }
            elseif ($mode -eq 'Main') {
                $mainPackages += $obj
            }
        }
        catch {
            Write-Log "Unable to parse WinGet inventory row: $trimmed" 'WARN'
        }
    }

    return [PSCustomObject]@{
        Main     = $mainPackages
        Explicit = $explicitPackages
        HeaderRecognized = $headerRecognized
    }
}

# Legacy function name retained; never executes upgrade --all or changes pins.
function Invoke-WingetUpgradeAll {
    param([string]$Source = 'winget')
    $inventory = Get-UpgradeInventory -Source $Source
    $parsed = Parse-WingetInventory -Lines $inventory.Output
    Assert-UpgradeInventory -Result $inventory -Parsed $parsed
    $packages = if ($Source -eq 'winget') { @($parsed.Main | Sort-Object Id -Unique) } else { @($parsed.Main + $parsed.Explicit | Sort-Object Id -Unique) }
    foreach ($pkg in $packages) { if (-not $pkg.Source) { $pkg.Source = $Source } }
    $failures = Invoke-PackageSet -Packages $packages -Label "Initial $Source package pass"
    return [pscustomobject]@{ ExitCode=$(if ($failures) { 2 } else { 0 }); Output=@(); RawOutput=@() }
}

function Assert-UpgradeInventory {
    param($Result, $Parsed)
    $text = $Result.Output -join "`n"
    if ($Result.ExitCode -eq 0 -and $Parsed.HeaderRecognized -and (@($Parsed.Main).Count + @($Parsed.Explicit).Count) -gt 0) { return }
    if ($text -match '(?im)^\s*(No available upgrade found|No installed package found matching input criteria)\.?\s*$') { return }
    throw "WinGet upgrade inventory unavailable or unrecognized (exit $($Result.ExitCode)); refusing to infer that no updates remain."
}

# Upgrades one package by ID first, then optionally retries by package name if the ID-based attempt fails.
function Invoke-TargetedUpgrade {
    param(
        [Parameter(Mandatory)]$Package,
        [switch]$UseNameFallback
    )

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

    if ($result.ExitCode -eq 0) {
        return $result
    }

    $text = ($result.Output -join "`n")
    if ($text -match 'install technology is different from the current version installed') {
        Write-Log "Package $($Package.Id) cannot be upgraded in-place because Winget reports the installed technology differs from the new package. Manual uninstall/reinstall is required." 'WARN'
        return $result
    }

    if ($UseNameFallback) {
        Write-Log "ID-targeted upgrade failed for $($Package.Id). Trying name fallback for $($Package.Name)." 'WARN'

        $fallbackArgs = @(
            'upgrade',
            '--name', $Package.Name,
            '--exact',
            '--silent',
            '--accept-source-agreements',
            '--accept-package-agreements',
            '--disable-interactivity'
        )

        if ($Package.Version -eq 'Unknown' -or $IncludeUnknown) {
            $fallbackArgs += '--include-unknown'
        }

        $fallbackArgs += @('--source', $targetSource)
        if ($IncludePinned) { $fallbackArgs += '--include-pinned' }

        return (Invoke-Winget -Arguments $fallbackArgs -IgnoreExitCode)
    }

    return $result
}

# Loops through a package collection and performs targeted upgrade attempts while tracking failures.
function Invoke-PackageSet {
    param(
        [object[]]$Packages,
        [string]$Label,
        [switch]$UseNameFallback
    )

    $failures = 0

    if (-not $Packages -or $Packages.Count -eq 0) {
        Write-Log "No packages found for $Label." 'INFO'
        return 0
    }

    foreach ($pkg in $Packages) {
        $packageStart = Get-Date

        if ($pkg.Id -in $SpecialHandlingPackageIds -or $pkg.Name -eq 'App Installer') {
            Write-Log "Special handling: $($pkg.Name) [$($pkg.Id)] is still upgradeable, but unattended self-update is deferred to Microsoft Store/App Installer servicing." 'INFO'

            $script:ApplicationResults.Add([PSCustomObject]@{
                Name            = $pkg.Name
                Id              = $pkg.Id
                VersionBefore   = $pkg.Version
                VersionTarget   = $pkg.Available
                Source          = $pkg.Source
                AttemptType     = $Label
                Status          = 'DeferredSpecialHandling'
                ExitCode        = $null
                DurationSeconds = [math]::Round(((Get-Date) - $packageStart).TotalSeconds, 2)
            }) | Out-Null

            continue
        }

        Write-Log "$($Label): $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'WARN'
        try { $result = Invoke-TargetedUpgrade -Package $pkg -UseNameFallback:$UseNameFallback }
        catch {
            $script:ApplicationResults.Add([pscustomobject]@{
                Name=$pkg.Name; Id=$pkg.Id; VersionBefore=$pkg.Version; VersionTarget=$pkg.Available
                Source=$pkg.Source; AttemptType=$Label; Status='ExecutionFailed'; ExitCode=$null
                Error=$_.Exception.Message; DurationSeconds=[math]::Round(((Get-Date)-$packageStart).TotalSeconds,2)
            }) | Out-Null
            throw
        }
        $status = if ($result.ExitCode -eq 0) { 'Success' } else { 'Failed' }

        if ($result.ExitCode -eq 0) {
            Write-Log "Targeted upgrade completed for $($pkg.Id)." 'OK'
        }
        else {
            Write-Log "Targeted upgrade failed for $($pkg.Id) with exit code $($result.ExitCode)." 'WARN'
            $failures++
        }

        $script:ApplicationResults.Add([PSCustomObject]@{
            Name            = $pkg.Name
            Id              = $pkg.Id
            VersionBefore   = $pkg.Version
            VersionTarget   = $pkg.Available
            Source          = $pkg.Source
            AttemptType     = $Label
            Status          = $status
            ExitCode        = $result.ExitCode
            DurationSeconds = [math]::Round(((Get-Date) - $packageStart).TotalSeconds, 2)
        }) | Out-Null
    }

    return $failures
}

# Starts a Microsoft Office Click-to-Run update and waits up to the configured timeout for completion.
function Update-OfficeClickToRun {
    param([int]$WaitMinutes = 30)

    $officePath = 'C:\Program Files\Common Files\Microsoft Shared\ClickToRun\OfficeC2RClient.exe'
    if (-not (Test-Path -Path $officePath)) {
        Write-Log "Office Click-to-Run client not found. Skipping Office update." 'INFO'
        return [PSCustomObject]@{ Installed = $false; Attempted = $false; Status = 'NotInstalled'; ExitCode = $null; TimedOut = $false }
    }

    [void](Assert-TechPublisher $officePath Microsoft)
    Write-Log "Starting Office Click-to-Run update..." 'INFO'
    $proc = Start-Process -FilePath $officePath `
                          -ArgumentList '/update', 'USER', 'displaylevel=False', 'forceappshutdown=True' `
                          -PassThru `
                          -WindowStyle Hidden

    $remaining = Get-ApplicationRemainingSeconds
    if ($remaining -eq 0) { $proc.WaitForExit(); $completed = $true }
    else { $completed = $proc.WaitForExit($remaining * 1000) }
    if (-not $completed) {
        Write-Log "Office update process reached the scheduled run deadline." 'WARN'
        return [PSCustomObject]@{ Installed = $true; Attempted = $true; Status = 'TimedOut'; ExitCode = $null; TimedOut = $true }
    }

    $status = if ($proc.ExitCode -eq 0) { 'Success' } else { 'Failed' }
    Write-Log "Office Click-to-Run exited with code $($proc.ExitCode)." $(if ($proc.ExitCode -eq 0) { 'OK' } else { 'WARN' })
    return [PSCustomObject]@{ Installed = $true; Attempted = $true; Status = $status; ExitCode = $proc.ExitCode; TimedOut = $false }
}


# HP PowerShell module maintenance was moved to 05_Weekend_HP_Drivers_Update.ps1.
# This application update script no longer installs or updates HP PowerShell modules.

# Checks whether Windows Update reports that a reboot is pending after software maintenance.
function Test-RebootRequired {
    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo
        return [bool]$sysInfo.RebootRequired
    }
    catch {
        return $false
    }
}

# Removes a defined set of package IDs from a package list so they are not retried unnecessarily.
function Remove-PackagesById {
    param(
        [object[]]$Packages,
        [string[]]$IdsToRemove
    )

    if (-not $Packages) { return @() }
    if (-not $IdsToRemove -or $IdsToRemove.Count -eq 0) { return @($Packages) }

    $idSet = @{}
    foreach ($id in $IdsToRemove) {
        $idSet[$id.ToLowerInvariant()] = $true
    }

    $filtered = @()
    foreach ($pkg in $Packages) {
        if (-not $idSet.ContainsKey($pkg.Id.ToLowerInvariant())) {
            $filtered += $pkg
        }
    }

    return @($filtered)
}


function Get-WingetVersion { return $script:WingetPreflight.Version }

# Read-only inventory of installed desktop applications. A WinGet list match is
# evidence of catalog recognition, not a promise of an available update.
function ConvertFrom-WingetApplicationList {
    param([AllowEmptyCollection()][string[]]$Lines)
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
        # This parser's caller always uses --source winget. The CLI can omit
        # its Source column when all rows have the same selected source.
        $source = 'winget'
        if ($columns.Source -ge 0) {
            $source = if ($raw.Length -gt $columns.Source) { $raw.Substring($columns.Source).Trim() } else { '' }
        }
        if (-not $name -or $source -ne 'winget' -or $id -notmatch '^[A-Za-z0-9][A-Za-z0-9+_.-]*\.[A-Za-z0-9+_.-]+$') { continue }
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
        $rows.Add([pscustomobject]@{Name=$name;Id=$id;Version=$version;Available=$available;Truncated=$truncated;Prefix=$prefix})
    }
    [pscustomobject]@{
        HeaderRecognized = ($null -ne $columns)
        Rows = [object[]]$rows.ToArray()
    }
}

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
    $wingetRows = @()
    $wingetStatus = 'Unavailable'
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
                    $app = Get-ItemProperty -LiteralPath $key.PSPath -ErrorAction Stop
                    $name = ([string]$app.DisplayName -replace '\x00','').Trim()
                    if ([string]::IsNullOrWhiteSpace($name) -or $app.SystemComponent -eq 1 -or
                        [string]$app.ReleaseType -match '^(Update|Hotfix|Security Update)$') { continue }
                    $wingetMatch = Find-WingetApplicationMatch -Name $name -Version ([string]$app.DisplayVersion) -Rows $wingetRows
                    $entries.Add([PSCustomObject]@{
                        Name = $name
                        Version = [string]$app.DisplayVersion
                        Publisher = [string]$app.Publisher
                        RegistryKey = [string]$key.Name
                        WingetId = $wingetMatch.Id
                        WingetAvailableVersion = $wingetMatch.AvailableVersion
                        WingetMatchMethod = $wingetMatch.Method
                        MaintenanceStatus = if ($wingetStatus -ne 'Completed') { 'WinGetInventoryUnavailable' } elseif ($wingetMatch.Method -eq 'ExactName') { 'WinGetNameMatched' } elseif ($wingetMatch.Method -eq 'TruncatedNameAndVersion') { 'WinGetTruncatedNameAndVersionMatched' } else { 'ReviewUpdateMethod' }
                    }) | Out-Null
                }
                catch { $registryStatus = 'Partial'; Write-Log "Unable to inspect registry key $($key.Name): $($_.Exception.Message)" 'WARN' }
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

function Write-TelemetryEvent {
    param(
        [Parameter(Mandatory)][int]$ExitCode,
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Details
    )

    try {
        if (-not (Test-Path $TelemetryDirectory)) {
            New-Item -Path $TelemetryDirectory -ItemType Directory -Force | Out-Null
        }

        $end = Get-Date
        $event = [ordered]@{
            EventType       = 'maintenance.execution'
            RunId           = $RunId
            ComputerName    = $env:COMPUTERNAME
            Domain          = $env:USERDOMAIN
            ScriptName      = $ScriptName
            ScriptVersion   = $ScriptVersion
            TextLogPath     = $PublishedLogPath
            Status          = $Status
            ExitCode        = $ExitCode
            StartTime       = $ExecutionStart.ToString('o')
            EndTime         = $end.ToString('o')
            DurationSeconds = [math]::Round(($end - $ExecutionStart).TotalSeconds, 2)
            WarningCount    = $WarningCount
            ErrorCount      = $ErrorCount
            Timestamp       = $end.ToUniversalTime().ToString('o')
            Details         = $Details
        }

        $compact = $event | ConvertTo-Json -Depth 10 -Compress
        Write-MaintenanceTelemetryLine -Path $TelemetryNdjsonPath -JsonLine $compact
        $event | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $TelemetryLatestPath -Encoding UTF8
    }
    catch {
        try { Write-Log "Unable to write telemetry: $($_.Exception.GetType().FullName): $($_.Exception.Message)" 'ERROR' } catch {}
    }
}

# Main execution starts here: validate elevation, prepare networking, then process application updates.
$finalExitCode = 1
$finalStatus = 'Failed'
$preMain = @()
$preExplicit = @()
$finalMain = @()
$finalExplicit = @()
$effectiveFinalMain = @()
$deferredFinalMain = @()
$pinnedBefore = @()
$pinnedAfter = @()
$updatedPackageDetails = @()
$failedPackageDetails = @()
$bulkExitCode = $null
$sourceRefreshExitCode = $null
$officeResult = [PSCustomObject]@{ Installed = $false; Attempted = $false; Status = 'NotRun'; ExitCode = $null; TimedOut = $false }
$rebootRequiredBefore = Test-RebootRequired
$rebootRequiredAfter = $false
$applicationInventory = $null

try {
    if (-not (Test-IsAdministrator)) {
        throw 'This script must be run as Administrator.'
    }

    Initialize-ApplicationExecutionBudget
    Initialize-NetworkDefaults
    Write-Log "Initializing application update script..." 'INFO'
    Write-Log "Script version: $ScriptVersion | Last updated: 2026-12-03" 'INFO'
    Write-Log "Active staged text log path: $LogPath" 'INFO'
    Write-Log "Completed text log publish path: $PublishedLogPath" 'INFO'

    Initialize-WingetPreflight
    Initialize-SystemWingetArchiveExtractor

    Write-Log "Refreshing WinGet sources..." 'INFO'
    $sourceResult = Invoke-Winget -Arguments @('source', 'update', '--name', 'winget') -IgnoreExitCode
    $sourceRefreshExitCode = $sourceResult.ExitCode
    $script:WingetPreflight.SourceRefreshStatus = if ($sourceRefreshExitCode -eq 0) { 'Ready' } else { 'SourceRefreshFailed' }
    if ($sourceRefreshExitCode -eq 0) { Write-Log "WinGet source refresh completed." 'OK' }
    else { Write-Log "WinGet source refresh completed with exit code $sourceRefreshExitCode." 'WARN' }

    Write-Log "Collecting pre-upgrade inventory..." 'INFO'
    $preInventoryResult = Get-UpgradeInventory -Source 'winget'
    $preParsed = Parse-WingetInventory -Lines $preInventoryResult.Output
    Assert-UpgradeInventory -Result $preInventoryResult -Parsed $preParsed
    $preMain = @($preParsed.Main)
    $preExplicit = @($preParsed.Explicit)

    # Always perform a separate include-pinned inventory for reporting. Packages
    # visible only in this inventory are blocked/deferred by a WinGet pin.
    $prePinnedInventoryResult = Get-UpgradeInventoryIncludingPinned -Source 'winget'
    $prePinnedParsed = Parse-WingetInventory -Lines $prePinnedInventoryResult.Output
    Assert-UpgradeInventory -Result $prePinnedInventoryResult -Parsed $prePinnedParsed
    $normalPreIds = @{}
    foreach ($pkg in @($preMain + $preExplicit)) { $normalPreIds[$pkg.Id.ToLowerInvariant()] = $true }
    $pinnedBefore = @(
        @($prePinnedParsed.Main + $prePinnedParsed.Explicit) |
        Where-Object { -not $normalPreIds.ContainsKey($_.Id.ToLowerInvariant()) }
    )

    Write-Log "Main inventory found $($preMain.Count) upgradeable package(s)." $(if ($preMain.Count -gt 0) { 'OK' } else { 'INFO' })
    Write-Log "Explicit-target inventory found $($preExplicit.Count) package(s)." $(if ($preExplicit.Count -gt 0) { 'WARN' } else { 'INFO' })

    foreach ($pkg in $preExplicit) {
        Write-Log "Pre-scan explicit target: $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'WARN'
    }

    foreach ($pkg in $pinnedBefore) {
        Write-Log "Pinned/deferred upgrade detected: $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'WARN'
    }
    Write-Log "Pinned/deferred upgrade inventory found $($pinnedBefore.Count) package(s)." $(if ($pinnedBefore.Count -gt 0) { 'WARN' } else { 'INFO' })

    $bulkResult = Invoke-WingetUpgradeAll -Source 'winget'
    $bulkExitCode = $bulkResult.ExitCode
    if ($bulkExitCode -ne 0) { Write-Log "Bulk WinGet upgrade returned exit code $bulkExitCode." 'WARN' }

    $explicitFailures = Invoke-PackageSet -Packages $preExplicit -Label 'Explicit target required' -UseNameFallback

    if ($AttemptMSStore) {
        Write-Log "Attempting second pass against msstore source..." 'INFO'
        $storeResult = Invoke-WingetUpgradeAll -Source 'msstore'
        if ($storeResult.ExitCode -ne 0) { Write-Log "Microsoft Store upgrade pass returned exit code $($storeResult.ExitCode)." 'WARN' }
    }

    if ($UpdateOffice) {
        $officeResult = Update-OfficeClickToRun -WaitMinutes $OfficeWaitMinutes
    }

    Write-Log "Collecting post-upgrade inventory..." 'INFO'
    $postInventoryResult = Get-UpgradeInventory -Source 'winget'
    $postParsed = Parse-WingetInventory -Lines $postInventoryResult.Output
    Assert-UpgradeInventory -Result $postInventoryResult -Parsed $postParsed
    $remainingMain = Remove-PackagesById -Packages @($postParsed.Main) -IdsToRemove ($preExplicit.Id)
    $remainingExplicit = @($postParsed.Explicit)

    $retryFailures = 0
    $retryFailures += Invoke-PackageSet -Packages $remainingMain -Label 'Retry remaining package' -UseNameFallback
    $retryFailures += Invoke-PackageSet -Packages $remainingExplicit -Label 'Retry explicit-target package' -UseNameFallback

    Write-Log "Collecting final inventory..." 'INFO'
    $finalInventoryResult = Get-UpgradeInventory -Source 'winget'
    $finalParsed = Parse-WingetInventory -Lines $finalInventoryResult.Output
    Assert-UpgradeInventory -Result $finalInventoryResult -Parsed $finalParsed
    $finalMain = @(Remove-PackagesById -Packages $finalParsed.Main -IdsToRemove ($preExplicit.Id))
    $finalExplicit = @($finalParsed.Explicit)

    $finalPinnedInventoryResult = Get-UpgradeInventoryIncludingPinned -Source 'winget'
    $finalPinnedParsed = Parse-WingetInventory -Lines $finalPinnedInventoryResult.Output
    Assert-UpgradeInventory -Result $finalPinnedInventoryResult -Parsed $finalPinnedParsed
    $script:FinalUpgradeInventoryComplete = $true
    $normalFinalIds = @{}
    foreach ($pkg in @($finalMain + $finalExplicit)) { $normalFinalIds[$pkg.Id.ToLowerInvariant()] = $true }
    $pinnedAfter = @(
        @($finalPinnedParsed.Main + $finalPinnedParsed.Explicit) |
        Where-Object { -not $normalFinalIds.ContainsKey($_.Id.ToLowerInvariant()) }
    )

    $explicitDeferred = @($finalExplicit | Where-Object { $_.Id -in $SpecialHandlingPackageIds })
    $finalMain = @($finalMain + $explicitDeferred)
    $finalExplicit = @($finalExplicit | Where-Object { $_.Id -notin $SpecialHandlingPackageIds })
    $effectiveFinalMain = @($finalMain | Where-Object { $_.Id -notin $SpecialHandlingPackageIds })
    $deferredFinalMain  = @($finalMain | Where-Object { $_.Id -in $SpecialHandlingPackageIds })

    foreach ($pkg in $effectiveFinalMain) {
        Write-Log "Still remaining: $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'WARN'
    }
    foreach ($pkg in $deferredFinalMain) {
        Write-Log "Deferred special-handling package remains: $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'INFO'
    }
    foreach ($pkg in $finalExplicit) {
        Write-Log "Still explicit-target remaining: $($pkg.Name) [$($pkg.Id)] $($pkg.Version) -> $($pkg.Available)" 'WARN'
    }

    if ($effectiveFinalMain.Count -eq 0) { Write-Log "Final actionable remaining main packages: 0" 'OK' }
    else { Write-Log "Final actionable remaining main packages: $($effectiveFinalMain.Count)" 'WARN' }

    if ($deferredFinalMain.Count -gt 0) {
        Write-Log "Deferred special-handling packages: $($deferredFinalMain.Count)" 'INFO'
    }

    if ($finalExplicit.Count -eq 0) { Write-Log "Final remaining explicit-target packages: 0" 'OK' }
    else { Write-Log "Final remaining explicit-target packages: $($finalExplicit.Count)" 'WARN' }

    $rebootRequiredAfter = Test-RebootRequired
    if ($rebootRequiredAfter) {
        Write-Log "A reboot is required after application updates." 'WARN'
        $finalExitCode = 3010
        $finalStatus = 'SuccessRebootRequired'
    }
    elseif ($explicitFailures -eq 0 -and $retryFailures -eq 0 -and $effectiveFinalMain.Count -eq 0 -and $finalExplicit.Count -eq 0) {
        Write-Log "Application update script completed successfully." 'OK'
        $finalExitCode = 0
        $finalStatus = if ($WarningCount -gt 0 -or $deferredFinalMain.Count -gt 0) { 'SuccessWithWarnings' } else { 'Success' }
    }
    else {
        Write-Log "Application update script completed with remaining packages or non-zero package results." 'WARN'
        $finalExitCode = 2
        $finalStatus = 'CompletedWithRemainingUpdates'
    }
}
catch {
    Write-Log "Script failed: $($_.Exception.Message)" 'ERROR'
    $finalExitCode = 1
    $finalStatus = 'Failed'
}
finally {
    try {
        $applicationInventory = Get-ApplicationMaintenanceInventory
        $applicationInventory | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $ApplicationInventoryPath -Encoding UTF8
        $reviewCount = @($applicationInventory.Applications | Where-Object MaintenanceStatus -eq 'ReviewUpdateMethod').Count
        Write-Log "Application inventory: $($applicationInventory.Applications.Count) registry entries; $reviewCount require update-method review. Saved to $ApplicationInventoryPath" 'INFO'
    }
    catch { Write-Log "Application inventory failed: $($_.Exception.Message)" 'WARN' }
    $initialPackages = @($preMain + $preExplicit)
    $remainingPackages = @($finalMain + $finalExplicit)
    $remainingIds = @{}
    foreach ($pkg in $remainingPackages) { $remainingIds[$pkg.Id.ToLowerInvariant()] = $true }

    $resolvedPackages = @()
    foreach ($pkg in $initialPackages) {
        if ($script:FinalUpgradeInventoryComplete -and -not $remainingIds.ContainsKey($pkg.Id.ToLowerInvariant())) {
            $resolvedPackages += [PSCustomObject]@{
                Name          = $pkg.Name
                Id            = $pkg.Id
                VersionBefore = $pkg.Version
                VersionTarget = $pkg.Available
                Source        = $pkg.Source
                Status        = 'NoLongerUpgradeable'
            }
        }
    }


    # Build one stable per-package result for Elastic. A package counts as
    # "updated" only when its installed version can be verified as changed.
    $finalUpgradeableById = @{}
    foreach ($pkg in @($remainingPackages + $pinnedAfter)) {
        $finalUpgradeableById[$pkg.Id.ToLowerInvariant()] = $pkg
    }

    $updatedPackageDetails = @()
    $failedPackageDetails = @()

    foreach ($pkg in $initialPackages) {
        $afterVersion = Get-InstalledPackageVersion -Id $pkg.Id -Source $pkg.Source
        $stillUpgradeable = $finalUpgradeableById.ContainsKey($pkg.Id.ToLowerInvariant())
        $changed = (-not [string]::IsNullOrWhiteSpace($afterVersion)) -and ($afterVersion -ne $pkg.Version)

        if ($script:FinalUpgradeInventoryComplete -and $changed -and -not $stillUpgradeable) {
            $updatedPackageDetails += [PSCustomObject]@{
                Name          = $pkg.Name
                Id            = $pkg.Id
                VersionBefore = $pkg.Version
                VersionAfter  = $afterVersion
                VersionTarget = $pkg.Available
                Source        = $pkg.Source
                Status        = 'Updated'
            }
        }
        elseif ($stillUpgradeable) {
            $remaining = $finalUpgradeableById[$pkg.Id.ToLowerInvariant()]
            $failedPackageDetails += [PSCustomObject]@{
                Name             = $pkg.Name
                Id               = $pkg.Id
                VersionBefore    = $pkg.Version
                VersionAfter     = $afterVersion
                VersionAvailable = $remaining.Available
                Source           = $pkg.Source
                Status           = 'StillUpgradeable'
            }
        }
    }

    $pinnedPackageDetails = @(
        $pinnedAfter | ForEach-Object {
            [PSCustomObject]@{
                Name             = $_.Name
                Id               = $_.Id
                VersionInstalled = $_.Version
                VersionAvailable = $_.Available
                Source           = $_.Source
                Status           = 'PinnedOrDeferred'
            }
        }
    )

    # Include targeted attempts that explicitly failed even when a later inventory
    # could not provide a row. De-duplicate by package ID.
    $failedIds = @{}
    foreach ($item in $failedPackageDetails) { $failedIds[$item.Id.ToLowerInvariant()] = $true }
    foreach ($attempt in ($ApplicationResults | Where-Object { $_.Status -in @('Failed','ExecutionFailed') })) {
        if (-not $failedIds.ContainsKey($attempt.Id.ToLowerInvariant())) {
            $failedPackageDetails += [PSCustomObject]@{
                Name             = $attempt.Name
                Id               = $attempt.Id
                VersionBefore    = $attempt.VersionBefore
                VersionAfter     = Get-InstalledPackageVersion -Id $attempt.Id -Source $attempt.Source
                VersionAvailable = $attempt.VersionTarget
                Source           = $attempt.Source
                Status           = 'UpgradeFailed'
                ExitCode         = $attempt.ExitCode
            }
            $failedIds[$attempt.Id.ToLowerInvariant()] = $true
        }
    }

    $reportedSuccesses = @($ApplicationResults | Where-Object Status -eq 'Success' | Sort-Object Id -Unique)
    $deferredAttempts = @($ApplicationResults | Where-Object Status -eq 'DeferredSpecialHandling' | Sort-Object Id -Unique)
    $knownDeferredIds = @{}
    foreach ($item in $pinnedPackageDetails) { $knownDeferredIds[$item.Id.ToLowerInvariant()] = $true }
    foreach ($item in $deferredAttempts) {
        if (-not $knownDeferredIds.ContainsKey($item.Id.ToLowerInvariant())) {
            $pinnedPackageDetails += [pscustomobject]@{
                Name=$item.Name; Id=$item.Id; VersionInstalled=$item.VersionBefore
                VersionAvailable=$item.VersionTarget; Source=$item.Source; Status='DeferredSpecialHandling'
            }
            $knownDeferredIds[$item.Id.ToLowerInvariant()] = $true
        }
    }
    # App Installer deferred rows belong in deferred reporting, not failed counts.
    $failedPackageDetails = @($failedPackageDetails | Where-Object { $_.Id -notin $SpecialHandlingPackageIds })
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

    $script:FirefoxUpdateState = Get-FirefoxPendingUpdateState
    $details = [ordered]@{
        ExecutionBudget = [pscustomobject]@{
            Mode=$script:EffectiveExecutionMode; TaskName=$ScheduledTaskName
            TaskTimeLimit=$script:TaskTimeLimit; Deadline=$script:TaskDeadline
            LogReserveSeconds=$TaskLogReserveSeconds
        }
        FirefoxUpdateState = $script:FirefoxUpdateState
        WingetPreflight           = $script:WingetPreflight
        WingetArchiveSettings     = $script:WingetArchiveSettings
        WingetInvocations         = [object[]]@(foreach ($invocation in $script:WingetInvocations) { $invocation })
        WingetExecutionBlocked    = $script:WingetExecutionBlocked
        WingetBlockReason         = $script:WingetBlockReason
        UpgradeStrategy           = 'PerPackageWithAppInstallerDeferred'
        FinalUpgradeInventoryComplete = $script:FinalUpgradeInventoryComplete
        AppInstallerServicing     = 'DeferredToSeparateServicing_NoAutomaticUserRegistration'
        InstallerReportedSuccessCount = $reportedSuccesses.Count
        InstallerReportedSuccessfulApplications = [object[]]$reportedSuccesses
        UpdateVerificationStatus  = if ($script:FinalUpgradeInventoryComplete -and -not $script:WingetExecutionBlocked) { 'FinalInventoryAvailable' } else { 'Incomplete' }
        WingetAvailable           = [bool](Get-WingetPath)
        WingetVersion             = if ($script:WingetExecutionBlocked) { $null } else { $(Get-WingetVersion) }
        ApplicationInventoryPath  = if ($applicationInventory) { $ApplicationInventoryPath } else { $null }
        ApplicationInventoryCount = if ($applicationInventory) { $applicationInventory.Applications.Count } else { 0 }
        ApplicationsToReviewCount = if ($applicationInventory) { @($applicationInventory.Applications | Where-Object MaintenanceStatus -eq 'ReviewUpdateMethod').Count } else { 0 }
        ApplicationInventoryRegistryStatus = if ($applicationInventory) { $applicationInventory.RegistryStatus } else { 'Failed' }
        ApplicationInventoryWingetStatus = if ($applicationInventory) { $applicationInventory.WingetListStatus } else { 'Failed' }
        SourceRefreshExitCode     = $sourceRefreshExitCode
        BulkUpgradeExitCode       = $bulkExitCode
        IncludeUnknown            = [bool]$IncludeUnknown
        IncludePinned             = [bool]$IncludePinned
        AttemptMSStore            = [bool]$AttemptMSStore
        UpdateOffice              = [bool]$UpdateOffice
        Office                    = $officeResult
        RebootRequiredBefore      = $rebootRequiredBefore
        RebootRequiredAfter       = $rebootRequiredAfter
        PackagesUpgradeableBefore = $initialPackages.Count
        PackagesResolved          = if ($script:FinalUpgradeInventoryComplete) { $resolvedPackages.Count } else { $null }
        PackagesRemaining         = if ($script:FinalUpgradeInventoryComplete) { $remainingPackages.Count } else { $null }
        ActionablePackagesRemaining = if ($script:FinalUpgradeInventoryComplete) { $effectiveFinalMain.Count + $finalExplicit.Count } else { $null }
        DeferredSpecialPackages  = $deferredFinalMain.Count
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
        RemainingPackages         = @($remainingPackages)
    }

    if ($script:WingetExecutionBlocked) { $finalExitCode = 1; $finalStatus = 'FailedWingetExecutionBlocked' }
    Write-TelemetryEvent -ExitCode $finalExitCode -Status $finalStatus -Details $details

    # Final append before the completed file enters C:\Logs.
    Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $ScriptName,
        $finalStatus,
        $finalExitCode,
        $WarningCount,
        $ErrorCount) $(if ($finalExitCode -eq 0 -or $finalExitCode -eq 3010) { 'OK' } else { 'ERROR' })

    if ($null -ne $TextLogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $TextLogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 03 text log for Elastic: {0}" -f $PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 03 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $finalExitCode

