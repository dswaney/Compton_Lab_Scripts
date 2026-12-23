#requires -Version 5.1
#requires -RunAsAdministrator
# ScriptName: Show-RecoveryNotice.ps1
# ScriptVersion: 1.5.5
# LastUpdated: 2026-12-21
# Startup-only display helper. Never runs repairs, changes DFC state, or reboots.
[CmdletBinding()]
param([string]$ConfigPath=(Join-Path $PSScriptRoot 'RecoveryNotice.config.json'))
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2.0
$incident=$null
$noticeResult=$null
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
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush() }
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

function Write-NoticeReport {
    param([string]$Status,[string]$Message,[string]$Severity='Info')
    $event=[ordered]@{
        '@timestamp'=[datetime]::UtcNow.ToString('o');EventType='endpoint.reboot_recovery.notice'
        ComputerName=$env:COMPUTERNAME;ScriptName='Show-RecoveryNotice.ps1';ScriptVersion='1.5.5'
        RunId=[guid]::NewGuid().ToString();IncidentId=$incident;Status=$Status;Severity=$Severity
        Message=$Message;DisplayResult=$noticeResult
    }
    try {
        $root=Join-Path $env:SystemDrive 'Logs'
        New-Item -Path $root -ItemType Directory -Force | Out-Null
        $json=$event | ConvertTo-Json -Depth 6 -Compress
        try {Write-JsonAtomically -Path (Join-Path $root 'RecoveryNotice.latest.json') -Json $json}
        catch {Write-Warning 'Notice snapshot unavailable. Attempting the telemetry stream separately.'}
        # Display first; framework loading and telemetry publication come AFTER it.
        $framework=Join-Path $env:SystemDrive 'Scripts\Maintenance.Framework.psm1'
        if (Test-Path -LiteralPath $framework -PathType Leaf) {
            Import-Module -Name $framework -Force -DisableNameChecking -ErrorAction Stop
            Write-CheckedTelemetryLine -Path (Join-Path $root 'Maintenance-Telemetry.ndjson') -JsonLine $json
        } else { Write-Warning 'Maintenance framework unavailable. Check the local notice snapshot.' }
    }
    catch {Write-Warning ('Notice diagnostic publication failed: '+$_.Exception.Message)}
    Write-Host ($Status+': '+$Message)
}
function Test-NoticeReceipt($Receipt,[datetime]$NowUtc=[datetime]::UtcNow) {
    if ($Receipt.SchemaVersion -ne 1 -or $Receipt.ComputerName -ne $env:COMPUTERNAME) {throw 'Recovery receipt identity is invalid.'}
    $id=[guid]::Parse([string]$Receipt.IncidentId)
    if ($id -eq [guid]::Empty) {throw 'Receipt has no incident identity.'}
    if ($Receipt.Phase -in 'Detected','Completed','FreezeRequested','NeedsAttention') {return $false}
    if ($Receipt.Phase -notin 'ThawRequested','AfterThaw','UpdatingScripts','AwaitingEvaluation','ClosingServices','ForceRequested') {throw 'Unknown recovery phase.'}
    $time=ConvertTo-ObservationUtc $Receipt.StartedUtc
    if ($time -gt $NowUtc.AddMinutes(5) -or $time -lt $NowUtc.AddMinutes(-60)) {throw 'Recovery receipt is outside the active recovery window.'}
    return $true
}

function Get-NoticeFreezeCode([string]$Path) {
    $native=New-Object Diagnostics.Process
    try {
        $native.StartInfo.FileName=$Path
        $native.StartInfo.Arguments='get /ISFROZEN'
        $native.StartInfo.UseShellExecute=$false
        $native.StartInfo.CreateNoWindow=$true
        if (-not $native.Start()) {throw 'DFC state query did not start.'}
        if (-not $native.WaitForExit(5000)) {try {$native.Kill()} catch {};throw 'Notice DFC query exceeded five seconds.'}
        $code=$native.ExitCode
        if ($null -eq $code) {throw 'Notice DFC query returned no exit code.'}
    }
    finally {$native.Dispose()}
    return $code
}
try {
    $config=[IO.File]::ReadAllText($ConfigPath) | ConvertFrom-Json
    if ($config.SchemaVersion -ne 1 -or $config.ComputerName -ne $env:COMPUTERNAME) {throw 'Notice configuration identity is invalid.'}
    if ($config.Enabled -isnot [bool]) {throw 'Expected a Boolean notice setting.'}
    if (-not $config.Enabled) {exit 0}
    $stateRoot=[string]$config.PersistentStateRoot
    $stateUri=$null
    if (-not $stateRoot.StartsWith('\\') -or -not [Uri]::TryCreate($stateRoot,[UriKind]::Absolute,[ref]$stateUri)) {throw 'Notice state root must be a valid UNC path.'}
    if (-not $stateUri.IsUnc -or $stateUri.Segments.Count -lt 2) {throw 'Notice state root must include a server and share.'}
    $dfc=[string]$config.DfcPath
    if ($dfc -notmatch '^[a-zA-Z]:\\' -or [IO.Path]::GetFileName($dfc) -ine 'DFC.exe' -or !(Test-Path -LiteralPath $dfc -PathType Leaf)) {throw 'Configured local DFC executable is unavailable.'}
    $code=Get-NoticeFreezeCode $dfc
    if ($code -eq 1) {Write-NoticeReport 'NoticeSkippedFrozen' 'Computer is frozen; no display settings changed.';exit 0}
    if ($code -ne 0) {throw ('Deep Freeze state is unknown: '+$code)}
    $machineFolder=[IO.Path]::Combine($stateRoot,$env:COMPUTERNAME)
    $statePath=[IO.Path]::Combine($machineFolder,'RecoveryState.json')
    # Retry network availability without running detection/collection/maintenance.
    # The task also has a two-minute execution limit for blocked SMB operations.
    $clock=[Diagnostics.Stopwatch]::StartNew()
    $state=$null
    $delays=@(2,4,8,15,16)
    for ($attempt=0; $attempt -le $delays.Count; $attempt++) {
        try {
            # Probe for the file before requesting identity translation or opening receipt contents.
            $entry=Get-Item -LiteralPath $statePath -Force -ErrorAction Stop
            if ($entry.PSIsContainer -or ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint)) {throw 'Invalid receipt path.'}
            break
        } catch [System.Management.Automation.ItemNotFoundException],[IO.FileNotFoundException] {
            if (![IO.Directory]::Exists($machineFolder)) {
                if ($attempt -ge $delays.Count -or $clock.Elapsed.TotalSeconds -ge 45) {throw 'Recovery folder was unavailable during the startup retry window.'}
                $delay=[Math]::Min([double]$delays[$attempt],45.0-$clock.Elapsed.TotalSeconds)
                if ($delay -gt 0) { Start-Sleep -Milliseconds ([int]($delay*1000)) }
                continue
            }
            # A reachable machine folder without a receipt is a normal idle boot.
            Write-NoticeReport 'NoticeNoReceipt' 'No incident receipt. No display changes.'
            exit 0
        } catch [IO.IOException] {
            if ($attempt -ge $delays.Count -or $clock.Elapsed.TotalSeconds -ge 45) {throw 'Recovery share was unavailable during the startup retry window.'}
            $delay=[Math]::Min([double]$delays[$attempt],45.0-$clock.Elapsed.TotalSeconds)
            if ($delay -gt 0) { Start-Sleep -Milliseconds ([int]($delay*1000)) }
        }
    }
    # Do not retry ownership failures or silently classify malformed receipts as absent.
    $accountDomain='EXAMPLE'
    if ($null -ne $config.PSObject.Properties['PersistentStateAccountDomain']) {$accountDomain=[string]$config.PersistentStateAccountDomain}
    $account=New-Object Security.Principal.NTAccount($accountDomain,($env:COMPUTERNAME+'$'))
    $expectedOwner=$account.Translate([Security.Principal.SecurityIdentifier]).Value
    $actualOwner=(Get-Acl -LiteralPath $machineFolder -ErrorAction Stop).GetOwner([Security.Principal.SecurityIdentifier]).Value
    if ($actualOwner -ne $expectedOwner) {throw 'Persistent folder owner mismatch. Notice receipt is not trusted.'}
    $state=[IO.File]::ReadAllText($statePath) | ConvertFrom-Json -ErrorAction Stop
    $active=Test-NoticeReceipt $state
    $incident=([guid]::Parse([string]$state.IncidentId)).ToString()
    if (!$active) {Write-NoticeReport 'NoticeSkippedInactive' ('No active repair display required for phase '+$state.Phase);exit 0}
    $preview=Join-Path $machineFolder 'RepairScreenPreview\Context.json'
    if (Test-Path -LiteralPath $preview -PathType Leaf) {
        $context=[IO.File]::ReadAllText($preview) | ConvertFrom-Json
        if ($context.ComputerName -ne $env:COMPUTERNAME -or $context.Phase -ne 'Restored') {throw 'An unrestored display preview is present.'}
    }
    # The watchdog may have completed or changed incidents while startup waited for the network.
    if ((Get-NoticeFreezeCode $dfc) -ne 0) {throw 'The workstation is no longer confirmed thawed.'}
    $current=[IO.File]::ReadAllText($statePath) | ConvertFrom-Json -ErrorAction Stop
    if (!(Test-NoticeReceipt $current) -or $current.IncidentId -ne $incident) {
        Write-NoticeReport 'NoticeSkippedInactive' 'Receipt changed before display. No notice was applied.'
        exit 0
    }
    Import-Module -Name (Join-Path $PSScriptRoot 'RepairScreen.psm1') -Force -DisableNameChecking
    $noticeResult=Enable-ComptonRepairScreen -IncidentFolder (Join-Path $machineFolder $incident) -IncidentId $incident -ComputerName $env:COMPUTERNAME -Title ([string]$config.Title) -Message ([string]$config.Message)
    if ($noticeResult.Phase -eq 'Restored') {Write-NoticeReport 'NoticeAlreadyRestored' 'Final display restoration already completed; notice was not reapplied.';exit 0}
    Write-NoticeReport 'StartupNoticeConfigured' 'Repair display requested by the dedicated startup task. Windows controls sign-in UI refresh.'
    exit 0
}
catch {
    Write-NoticeReport 'StartupNoticeFailed' $_.Exception.Message 'Warning'
    exit 2
}
