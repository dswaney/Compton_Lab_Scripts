# ============================================================================
# ScriptVersion: 1.0.1
# DateUpdated: 2026-12-21
# ============================================================================

#requires -Version 5.1
[CmdletBinding()]
param(
 [string]$StatusRoot='\\primary.example.invalid\ExampleStatus',
 [string]$OutputPath='C:\Logs\Fleet-Maintenance-Status.html',
 [int]$WarningDays=3,[int]$CriticalDays=7
)
Set-StrictMode -Version 2.0
$ErrorActionPreference='Stop'
if ($WarningDays -lt 1 -or $CriticalDays -le $WarningDays) { throw 'Use positive thresholds with CriticalDays greater than WarningDays.' }
if ([IO.Path]::GetExtension($OutputPath) -notin '.html','.htm') { throw 'OutputPath must name an HTML file. The CSV is generated alongside it.' }
$now=Get-Date
function ConvertTo-ObservationUtc {
    param($Value)
    if ($Value -is [datetimeoffset]) { return $Value.UtcDateTime }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    if ([string]::IsNullOrWhiteSpace([string]$Value)) { throw 'Missing timestamp.' }
    return [datetimeoffset]::Parse([string]$Value,[Globalization.CultureInfo]::InvariantCulture,[Globalization.DateTimeStyles]::AssumeLocal).UtcDateTime
}

function Get-OptionalField($Item,[string]$Name) {
    $p=$Item.PSObject.Properties[$Name]
    if ($null -ne $p) { return $p.Value }
}
function Save-FleetFile([string]$Path,[string[]]$Lines) {
    $temp=$Path+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::WriteAllLines($temp,$Lines,(New-Object Text.UTF8Encoding($true)))
        if ([IO.File]::Exists($Path)) {
            [IO.File]::Replace($temp,$Path,[System.Management.Automation.Language.NullString]::Value)
        } else { [IO.File]::Move($temp,$Path) }
    } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
}

# One row per input file, even when the file cannot be parsed. Check-in age and job status are independent.
$files=@(Get-ChildItem -LiteralPath $StatusRoot -Filter '*.json' -File -ErrorAction Stop)
$rows=@(foreach ($file in $files) {
    $row=[ordered]@{
        ComputerName=$null;LastCheckIn=$null;AgeDays=$null;StaleStatus='Invalid'
        ScriptName=$null;Status=$null;ExitCode=$null;FrameworkVersion=$null
        PolicyVersion=$null;CorrelationId=$null;SourceFile=$file.Name;Issue=$null
    }
    try {
        $r=Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $r -or $r -is [array] -or $r.ComputerName -isnot [string] -or [string]::IsNullOrWhiteSpace($r.ComputerName)) {
            throw 'Missing computer identity.'
        }
        $row.ComputerName=$r.ComputerName
        foreach ($key in 'ScriptName','Status','ExitCode','FrameworkVersion','PolicyVersion','CorrelationId') {
            $row[$key]=Get-OptionalField $r $key
        }
        $utc=ConvertTo-ObservationUtc $r.LastCheckIn
        $row.LastCheckIn=$utc.ToLocalTime()
        $age=($now.ToUniversalTime()-$utc).TotalDays
        if ($utc -gt $now.ToUniversalTime().AddMinutes(5)) { $row.Issue='Check-in time is in the future.' }
        else {
            $row.AgeDays=[math]::Round([math]::Max(0.0,$age),1)
            $row.StaleStatus=if($age -ge $CriticalDays){'Critical'}elseif($age -ge $WarningDays){'Warning'}else{'Current'}
            if (!$row.Status -or !$row.ScriptName -or $null -eq $row.ExitCode) {
                $row.Issue='Incomplete job details. Check the source file.'
            }
        }
    } catch {
        # Do not include raw parser exceptions. The input may contain private data.
        $row.Issue='Unreadable JSON, missing computer name or invalid LastCheckIn.'
    }
    if ($row.Issue) { Write-Warning "$($file.Name) - $($row.Issue)" }
    [pscustomobject]$row
})
$rank=@{Invalid=0;Critical=1;Warning=2;Current=3}
$rows=@($rows | Sort-Object @{Expression={$rank[$_.StaleStatus]}},ComputerName,SourceFile)
$count=@($rows | Where-Object { $_.Issue }).Count
$style='<style>body{font:15px Segoe UI,Arial;color:#182f43;margin:32px}table{border-collapse:collapse;width:100%}th,td{border:1px solid #d2dae1;padding:7px;text-align:left}th{background:#143656;color:white}.Invalid{background:#ffe6cf}.Critical{background:#f8d7da}.Warning{background:#fff3cd}</style>'
$intro="<h1>Compton Maintenance Fleet Status</h1><p>Generated $($now.ToString('yyyy-MM-dd HH:mm:ss zzz')). $($rows.Count) files. $count need review.</p><p>Warning at $WarningDays days. Critical at $CriticalDays days. Current describes check-in age only.</p>"
if (!$rows.Count) { $intro+='<p><strong>No JSON files found. Fleet health is unknown.</strong></p>'; Write-Warning 'No JSON files found.' }
$html=$rows | ConvertTo-Html -Title 'Compton Maintenance Fleet Status' -Head $style -PreContent $intro
$html=$html -replace '<tr>((?:<td>[^<]*</td>){3}<td>(Critical|Warning|Invalid|Current)</td>)','<tr class="$2">$1'
# Prevent source text from being evaluated as a spreadsheet formula when opened by a technician.
$csvRows=foreach ($row in $rows) {
    $copy=$row.PSObject.Copy()
    foreach ($property in $copy.PSObject.Properties) {
        if ($property.Value -is [string] -and $property.Value -match '^[\s\x00-\x1f]*[=+@-]') { $property.Value="'"+$property.Value }
    }
    $copy
}
$csv=if ($rows.Count) { $csvRows | ConvertTo-Csv -NoTypeInformation } else {
    '"ComputerName","LastCheckIn","AgeDays","StaleStatus","ScriptName","Status","ExitCode","FrameworkVersion","PolicyVersion","CorrelationId","SourceFile","Issue"'
}
$path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
Save-FleetFile -Path ([IO.Path]::ChangeExtension($path,'.csv')) -Lines $csv
Save-FleetFile -Path $path -Lines $html
$rows
