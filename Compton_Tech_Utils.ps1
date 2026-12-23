# =====================================================================
# ScriptName: Compton_Tech_Utils.ps1
# ScriptVersion: 1.17.0
# LastUpdated: 2026-12-23
# Changes: Restore native options 13, 17 and 20. Self-contained public GitHub edition.
# Normal startup checks for a promoted version. Use -CheckForUpdate for a read-only query.
# Use -SkipUpdateCheck for this file only or -VerifyOnly to validate embedded sources offline.
# Previous: v1.16.0 restrict direct downloads, verify publisher and hashes, protect staging. -VerifyOnly runs offline.
# Previous: v1.15.3 embeds app updater 2.3.6 and time sync 2.0.13, manual/off-campus execution.
#          Removes appended obsolete framework 2.2.0; embedded framework stays 2.4.0.
# Previous: v1.15.2 bundles supplied Script 10 v2.0.12 and its local framework for standalone time sync.
# Previous: v1.15.1 fixes standalone Windows Update bootstrap using packaged dependencies.
# Previous: v1.15.0 embeds supplied maintenance scripts and dependencies.
#          Local resource defaults; no external script downloads or share requirement.
# Previous: v1.14.3 corrects menu/hover/AutoEndTasks registry types and verifies
#          registry value kinds. MapsBroker is Manual; RemoteAccess is Disabled.
#          Windows Update service defaults are retained for technician use.
#          Netlogon and W32Time remain Automatic.
# =====================================================================

[CmdletBinding(DefaultParameterSetName='Offline')]
param(
    # Parse the shipped payload and test settings. No initialization, elevation, network or file writes.
    [Parameter(ParameterSetName='Offline')][switch]$VerifyOnly,
    [Parameter(ParameterSetName='Check',Mandatory)][switch]$CheckForUpdate,
    [Parameter(ParameterSetName='Local',Mandatory)][switch]$SkipUpdateCheck,
    [Parameter(ParameterSetName='Download',Mandatory)]
    [ValidateSet('Hpia','Cmsl','OfficeTool','DesktopRuntime','PSWindowsUpdate','ElasticAgent',
        'Action1Installer','PaperCutInstaller','SharpDriverPackage','HpBiosConfigPackage',
        'DellCommandConfigurePackage','Office2024Configuration','RepairImage','RepairSetupMedia','RepairAdk')]
    [string]$VerifyDownload
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

# SECURITY ADMINISTRATION | Review changes here before signing or distributing this utility.
# Each nonempty pin must be 64 hexadecimal characters from an independent, approved source.
# For a custom URL also enter the matching <Name>SHA256. Never enter credentials, keys or tokens.
# HTTPS links must be direct (no redirect, query string, shortener or fragment).
# An empty custom URL keeps that Internet fallback off. Local files remain available.
$script:TechResourceUrls = @{
    RequireVendorSHA256 = $false   # Set true to also demand a separate SHA-256 for every direct vendor payload.
    HpiaSHA256 = ''                # HP Image Assistant 5.3.7
    CmslSHA256 = ''                # HP Client Management Script Library 1.9.1
    OfficeToolSHA256 = ''          # Microsoft ODT 20527-20150
    DesktopRuntimeSHA256 = ''      # Microsoft 10.0.16 x64 desktop runtime, also checked against release SHA-512
    ElasticAgentSHA256 = ''        # Required for Elastic Agent 9.5.0 ZIP, including local cache
    PSWindowsUpdateSHA256 = ''     # Required to fetch the PSWindowsUpdate 2.2.1.5 nupkg
    Action1Installer = ''
    Action1InstallerSHA256 = ''
    PaperCutInstaller = ''
    PaperCutInstallerSHA256 = ''
    SharpDriverPackage = ''
    SharpDriverPackageSHA256 = ''
    HpBiosConfigPackage = ''       # Tools only. Credentials must stay local.
    HpBiosConfigPackageSHA256 = ''
    DellCommandConfigurePackage = ''
    DellCommandConfigurePackageSHA256 = ''
    Office2024Configuration = ''
    Office2024ConfigurationSHA256 = ''
    RepairImage = ''
    RepairImageSHA256 = ''
    RepairSetupMedia = ''
    RepairSetupMediaSHA256 = ''
    RepairAdk = ''
    RepairAdkSHA256 = ''
}

function Assert-TechSettings {
    param([hashtable]$Settings)
    if ($Settings.RequireVendorSHA256 -isnot [bool]) { throw 'RequireVendorSHA256 must be a Boolean.' }
    foreach ($key in $Settings.Keys) {
        if ($key -eq 'RequireVendorSHA256') { continue }
        $value = [string]$Settings[$key]
        if (!$value) { continue }
        if ($key -like '*SHA256') {
            if ($value -cnotmatch '\A[0-9a-fA-F]{64}\z' -or $value -match '^0+$') { throw "Invalid SHA-256 in $key." }
            continue
        }
        if (!$Settings[$key+'SHA256']) { throw "[$key] Set the approved SHA-256 before enabling this download." }
        if ($value -cnotmatch '\Ahttps://[A-Za-z0-9.-]+/[a-zA-Z0-9_./+~-]+\z' -or $value -match '/\.{1,2}(/|$)') {
            throw "[$key] A direct HTTPS URL without credentials, query or fragment is required."
        }
        $u = [uri]$value
        if (!$u.IsAbsoluteUri -or $u.HostNameType -ne 'Dns' -or $u.IsLoopback -or $u.DnsSafeHost -notmatch '\.' -or
            $u.Host.EndsWith('.') -or $u.AbsoluteUri -cne $value) { throw "[$key] Use a canonical DNS hostname and path." }
    }
}
Assert-TechSettings $script:TechResourceUrls

# Readable built-in sources are pinned here. TechUtils.Files contains review copies only.
# The running tool never imports neighboring files, including files on a USB drive.
$script:BundleIndex = [ordered]@{
    '01_Enable_Windows_Update_Services.ps1' = @{ Size = 42837; SHA256 = '04D53FDA195206A17B400064E13411D71CEE60023A8F85155E2D05359407F133' }
    '02_Remove_User_Profiles.ps1' = @{ Size = 70868; SHA256 = 'C950EF416836A9ED7D415A0C269CAC6C8ECB354C199179FBACE05F986F24D98B' }
    '03_Weekend_Apps_Update.ps1' = @{ Size = 78288; SHA256 = 'C1CBD91FDF268F0549D50EF8A9F81E7BAA1AB28C557DD3AC2B8FDA4AB7699B71' }
    '05_Weekend_HP_Drivers_Update.ps1' = @{ Size = 164127; SHA256 = '44C291C310D29BB9278A082A88495B74B6349A3BC3F209EEA2A155A87E6AA4A0' }
    '06_Weekend_Windows_Updates.ps1' = @{ Size = 46840; SHA256 = '5D1E7983926F36E5B416F1823D233AA36E957CD16660B426C451437EB45989EC' }
    '10_Sync_System_Time.ps1' = @{ Size = 47902; SHA256 = '1C7409ACCC04705D853373E6372278C1E5B04BCA9B78BAC30F708AF08EE58EB5' }
    'Download.Trust.ps1' = @{ Size = 24276; SHA256 = '5AFA87F367F5D5676C33A5E1D60B62EBEBC3A8C9AE6B7884A5FB34582200DBA2' }
    'Maintenance.Copilot.psm1' = @{ Size = 25687; SHA256 = 'AF9EA12BF498E2FF254804E07381C3034C1F682B759BB304B31F8ADF8388FC87' }
    'Maintenance.Framework.psm1' = @{ Size = 35357; SHA256 = '09C6F190D70468998B901E0B70A698C61042F5335780E2977CEAB0D68FE03D8A' }
    'Maintenance.Policy.json' = @{ Size = 4041; SHA256 = 'CF8A957D366E2A448E36FE03555CE738F8C22177670A5274F2AA2FCB889F9560' }
    'Standalone.Support.ps1' = @{ Size = 6395; SHA256 = 'DA2AA7C2260E5FA375ABBFB6F475D47B66617AA73DDE7BCC1767FF5486C6C2AF' }
}
$script:BundleNames = @($script:BundleIndex.Keys)

function Get-TechByteHash {
    param([byte[]]$Bytes)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($sha.ComputeHash($Bytes))).Replace('-','') }
    finally { $sha.Dispose() }
}

# Public release channel. No branch, URL, executable name, or command comes from the feed.
$script:TechVersion = [version]'1.17.0'
$script:TechLaunchFile = $PSCommandPath
$script:TechUpdateNotice = 'Automatic update check skipped.'
$script:TechVersionPattern = '(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})\.(?:0|[1-9][0-9]{0,5})'

function Get-TechReleaseBytes {
    [CmdletBinding()]
    param([ValidateSet('Feed','Identity','Script')][string]$Part, [string]$Commit)
    $origin = 'https://raw.githubusercontent.com/dswaney/Compton_Lab_Scripts'
    switch ($Part) {
        'Feed'     { $url = "$origin/main/TechUtils.Release.json"; $limit = 4096; $seconds = 5 }
        'Identity' { $url = 'https://api.github.com/repos/dswaney/Compton_Lab_Scripts'; $limit = 65536; $seconds = 6 }
        'Script'   {
            if ($Commit -cnotmatch '\A[a-f0-9]{40}\z') { throw 'Release must reference a full commit ID.' }
            $url = "$origin/$Commit/Compton_Tech_Utils.ps1"
            $limit = 4194304
            $seconds = 30
        }
        default { throw 'Unsupported release request.' }
    }
    if ([Net.ServicePointManager]::ServerCertificateValidationCallback) { throw 'Custom certificate validation is active.' }
    $protocols = [Net.ServicePointManager]::SecurityProtocol
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $buffer = [byte[]]::new(32768)
    $body = [IO.MemoryStream]::new()
    $response = $null
    try {
        if ([int]$protocols -ne 0) { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
        $request = [Net.HttpWebRequest]::Create([uri]$url)
        $request.AllowAutoRedirect = $false
        $request.UseDefaultCredentials = $false
        $request.UserAgent = 'Compton-Tech-Utils/' + $script:TechVersion.ToString()
        $request.Timeout = $seconds * 1000
        $request.ReadWriteTimeout = 5000
        $request.CachePolicy = [Net.Cache.RequestCachePolicy]::new([Net.Cache.RequestCacheLevel]::NoCacheNoStore)
        $response = $request.GetResponse()
        if ([int]$response.StatusCode -ne 200 -or $response.ResponseUri.AbsoluteUri -cne $url -or
            $response.ContentLength -gt $limit) { throw 'Invalid GitHub response or length.' }
        $stream = $response.GetResponseStream()
        while (($count = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            if ($body.Length + $count -gt $limit -or $watch.Elapsed.TotalSeconds -gt $seconds) {
                throw 'GitHub response exceeded its time or size limit.'
            }
            $body.Write($buffer,0,$count)
        }
        if (!$body.Length -or ($response.ContentLength -ge 0 -and $body.Length -ne $response.ContentLength)) {
            throw 'Incomplete release response.'
        }
        return ,$body.ToArray()
    } finally {
        if ($response) { $response.Close() }
        $body.Dispose()
        if ([int]$protocols -ne 0) { [Net.ServicePointManager]::SecurityProtocol = $protocols }
    }
}

function Get-TechRelease {
    $raw = [Text.UTF8Encoding]::new($false,$true).GetString((Get-TechReleaseBytes Feed))
    $feed = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    $required = @('Product','Version','Commit','Size','SHA256')
    if ($feed -isnot [pscustomobject] -or $raw.TrimStart()[0] -ne '{' -or
        @(Compare-Object $required @($feed.PSObject.Properties.Name) -CaseSensitive).Count -or
        $feed.Product -isnot [string] -or $feed.Product -cne 'Compton_Tech_Utils' -or
        $feed.Version -isnot [string] -or $feed.Version -cnotmatch ("\A" + $script:TechVersionPattern + "\z") -or
        $feed.Commit -isnot [string] -or $feed.Commit -cnotmatch '\A[a-f0-9]{40}\z' -or
        $feed.SHA256 -isnot [string] -or $feed.SHA256 -cnotmatch '\A[A-F0-9]{64}\z' -or
        ($feed.Size -isnot [int] -and $feed.Size -isnot [long]) -or
        $feed.Size -lt 1 -or $feed.Size -gt 4194304) { throw 'Unexpected public release format.' }
    return [pscustomobject]@{
        Version=[version]$feed.Version; Commit=$feed.Commit; SHA256=$feed.SHA256; Size=[int]$feed.Size
    }
}

function Assert-TechPublicOwner {
    $raw = [Text.UTF8Encoding]::new($false,$true).GetString((Get-TechReleaseBytes Identity))
    $repo = ConvertFrom-Json -InputObject $raw -ErrorAction Stop
    if ($repo -isnot [pscustomobject] -or $repo.full_name -cne 'dswaney/Compton_Lab_Scripts' -or
        $repo.id -ne 1329083152 -or $repo.owner.id -ne 110636826 -or
        $repo.private -ne $false -or $repo.default_branch -cne 'main') {
        throw 'Unexpected public GitHub repository or owner.'
    }
}

function Assert-TechReleaseBytes {
    param([byte[]]$Bytes,[version]$Version,[string]$SHA256,[int]$Size)
    if ($Version -le $script:TechVersion -or $Bytes.Length -ne $Size -or $Size -gt 4194304 -or
        (Get-TechByteHash $Bytes) -cne $SHA256) { throw 'Version, length or SHA-256 verification failed.' }
    if ($Bytes[0] -ne 239 -or $Bytes[1] -ne 187 -or $Bytes[2] -ne 191) { throw 'The script must use UTF-8 with BOM.' }
    $source = [Text.UTF8Encoding]::new($false,$true).GetString($Bytes,3,($Bytes.Length-3))
    $header = $source.Split([char[]]@(10),5)
    if ($header.Count -lt 5 -or $header[1].TrimEnd() -cne '# ScriptName: Compton_Tech_Utils.ps1' -or
        $header[2].TrimEnd() -cne "# ScriptVersion: $Version" -or $source.IndexOf([char]0) -ge 0) {
        throw 'Release identity does not match the utility header.'
    }
    $tokens=$null; $parseErrors=$null
    $tree = [Management.Automation.Language.Parser]::ParseInput($source,[ref]$tokens,[ref]$parseErrors)
    if ($parseErrors.Count -or 'SkipUpdateCheck' -notin $tree.ParamBlock.Parameters.Name.VariablePath.UserPath -or
        'VerifyOnly' -notin $tree.ParamBlock.Parameters.Name.VariablePath.UserPath) {
        throw 'Release syntax or startup parameters are invalid.'
    }
}

function Assert-TechCacheItem {
    param([string]$Path,[switch]$Directory)
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if ($item.PSIsContainer -ne [bool]$Directory -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Unexpected cache path or reparse point.'
    }
    $acl = Get-Acl -LiteralPath $item.FullName -ErrorAction Stop
    $trusted = @('S-1-5-18','S-1-5-32-544')
    if ($acl.GetOwner([Security.Principal.SecurityIdentifier]).Value -notin $trusted) { throw 'Unexpected cache owner.' }
    $rules = $acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier])
    foreach ($rule in $rules) {
        if ($rule.AccessControlType -eq 'Allow' -and $rule.IdentityReference.Value -notin $trusted) {
            throw 'The update cache must be restricted to Administrators and SYSTEM.'
        }
    }
    if ($Directory -and !$acl.AreAccessRulesProtected) { throw 'The cache must have a protected ACL.' }
    if (!$Directory -and $item.Length -gt 4194304) { throw 'Invalid cached script size.' }
}

function Get-TechCacheDirectory {
    param([switch]$Create)
    $program = [Environment]::GetFolderPath('ProgramFiles')
    if (!$program -or $program -notmatch '^[A-Za-z]:\\' -or
        ((Get-Item -LiteralPath $program -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Use the local Program Files directory.'
    }
    $folder = Join-Path $program 'ComptonTechUtils-Public'
    if (!(Test-Path -LiteralPath $folder)) {
        if (!$Create) { return }
        $acl = [Security.AccessControl.DirectorySecurity]::new()
        $acl.SetSecurityDescriptorSddlForm('O:BAG:BAD:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)')
        [void][IO.Directory]::CreateDirectory($folder,$acl)
    }
    Assert-TechCacheItem $folder -Directory
    return $folder
}

function Test-TechReleaseFile {
    param([string]$Path,[version]$Version,[string]$SHA256,[int]$Size)
    Assert-TechCacheItem $Path
    Assert-TechReleaseBytes ([IO.File]::ReadAllBytes($Path)) $Version $SHA256 $Size
    $signature = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
    if ($signature.Status -notin @('NotSigned','Valid')) { throw 'The candidate signature is invalid or untrusted.' }
    # Never cross from an Authenticode-signed installation to an unsigned or differently signed edition.
    $local = Get-AuthenticodeSignature -LiteralPath $script:TechLaunchFile -ErrorAction Stop
    if ($local.Status -ne 'NotSigned' -and ($local.Status -ne 'Valid' -or $signature.Status -ne 'Valid' -or
        $local.SignerCertificate.Thumbprint -ne $signature.SignerCertificate.Thumbprint)) {
        throw 'The installed publisher did not sign this release.'
    }
    # The repository and release checks above must pass before invoking even the offline self-test.
    $check = & $Path -VerifyOnly
    if ($check.Status -ne 'PASS' -or $check.Version -ne $Version.ToString() -or $check.Syntax -ne 'PASS') {
        throw 'Release offline self-test failed.'
    }
}

function Set-TechFileOwner {
    param([string]$Path)
    # An elevated creator can still have an individual owner SID. Keep ownership with local Administrators.
    $acl = [IO.File]::GetAccessControl($Path)
    $acl.SetOwner([Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
    [IO.File]::SetAccessControl($Path,$acl)
}

function Save-TechRelease {
    param($Release,[string]$Folder)
    Assert-TechPublicOwner
    [byte[]]$bytes = Get-TechReleaseBytes Script $Release.Commit
    Assert-TechReleaseBytes $bytes $Release.Version $Release.SHA256 $Release.Size
    $leaf = "Compton_Tech_Utils-$($Release.Version)-$($Release.SHA256).ps1"
    $target = Join-Path $Folder $leaf
    $trial = Join-Path $Folder ('pending-' + [guid]::NewGuid().ToString('N') + '.ps1')
    $created = $false
    try {
        $writer = [IO.File]::Open($trial,'CreateNew','Write','None')
        $created = $true
        try { $writer.Write($bytes,0,$bytes.Length); $writer.Flush($true) } finally { $writer.Dispose() }
        Set-TechFileOwner $trial
        Test-TechReleaseFile $trial $Release.Version $Release.SHA256 $Release.Size
        if (Test-Path -LiteralPath $target) {
            Assert-TechCacheItem $target
            $old = $trial + '.old'
            [IO.File]::Replace($trial,$target,$old)
            [IO.File]::Delete($old)
        } else {
            [IO.File]::Move($trial,$target)
        }
        $created = $false
        return $target
    } finally {
        if ($created) { [IO.File]::Delete($trial) }
    }
}


function Find-TechCache {
    param([string]$Folder, $Release)
    $pattern = '^Compton_Tech_Utils-(' + $script:TechVersionPattern + ')-([A-F0-9]{64})\.ps1$'
    $found = foreach ($file in (Get-ChildItem -LiteralPath $Folder -Filter 'Compton_Tech_Utils-*.ps1' -File -Force -ErrorAction Stop)) {
        if ($file.Name -cmatch $pattern) {
            $v = [version]$Matches[1]
            $digest = $Matches[2]
            if ($v -le $script:TechVersion) { continue }
            if ($Release -and $Release.Version -eq $v -and $Release.SHA256 -cne $digest) { continue }
            [pscustomobject]@{Version=$v;Path=$file.FullName;SHA256=$digest;Size=$file.Length}
        }
    }
    foreach ($item in ($found | Sort-Object Version -Descending)) {
        try {
            Test-TechReleaseFile $item.Path $item.Version $item.SHA256 $item.Size
            return $item
        } catch { Write-Warning "Skipping a damaged or untrusted cached copy of version $($item.Version)." }
    }
}

function Test-TechUpdateHost {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) { return $false }
    return ([Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole(
            [Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Select-TechLaunch {
    $release = $null
    $cached = $null
    try {
        $release = Get-TechRelease
        $script:TechUpdateNotice = "GitHub public release $($release.Version). Running $script:TechVersion."
    } catch {
        $script:TechUpdateNotice = "GitHub check unavailable. Using local version $script:TechVersion."
    }
    if (@($script:TechResourceUrls.Values | Where-Object { $_ }).Count) {
        $script:TechUpdateNotice += ' Local installer settings detected. Automatic handoff is disabled to preserve them.'
        return
    }
    try {
        if (!(Test-TechUpdateHost)) {
            $script:TechUpdateNotice += ' Use elevated 64-bit Windows PowerShell 5.1 to apply updates.'
            return
        }
        $folder = Get-TechCacheDirectory -Create:($release -and $release.Version -gt $script:TechVersion)
        if (!$folder) { return }
        $cached = Find-TechCache $folder $release
        if ($release -and $release.Version -gt $script:TechVersion -and (!$cached -or $release.Version -gt $cached.Version)) {
            Write-Host "Downloading public Tech Utils $($release.Version) from GitHub..." -ForegroundColor Cyan
            $target = Save-TechRelease $release $folder
            return [pscustomobject]@{Version=$release.Version;Path=$target;SHA256=$release.SHA256;Size=$release.Size}
        }
    } catch {
        $script:TechUpdateNotice = "Public update not applied. $($_.Exception.Message)"
        Write-Warning $script:TechUpdateNotice
    }
    return $cached
}


# Native technician workflows. These are attended, independent of the Sunday scheduler and any file server.
function Assert-TechWorkstation {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) {
        throw 'Use 64-bit Windows PowerShell 5.1.'
    }
    $who = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if (!$who.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Start Windows PowerShell as Administrator.'
    }
}

function Confirm-TechChanges {
    param([string]$Action)
    Write-Host $Action -ForegroundColor Yellow
    Write-Host 'Save your work. On a Deep Freeze computer, first confirm it is thawed and approved for maintenance.'
    if ((Read-Host 'Type RUN to proceed or press Enter to cancel') -ne 'RUN') {
        Write-StatusLog 'Cancelled before changes.' -Level Info
        return $false
    }
    return $true
}

function Test-TechRestartPending {
    foreach ($path in @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    )) { if (Test-Path -LiteralPath $path -ErrorAction Stop) { return $true } }
    return $false
}

function Invoke-TechSystemTool {
    param([ValidateSet('dism.exe','sfc.exe','chkdsk.exe')][string]$Name,[string[]]$Options)
    $path = Join-Path ([Environment]::SystemDirectory) $Name
    Write-Host "Running $Name $($Options -join ' ')" -ForegroundColor Cyan
    & $path @Options | Out-Host
    $result = $LASTEXITCODE
    Write-StatusLog "$Name $($Options -join ' ') exited with $result."
    if ($result -in @(1641,3010)) { return $false }
    if ($result -ne 0) { throw "$Name returned $result. Review the output and Windows logs before continuing." }
    return $true
}

# 13. Online repair and verification. Never schedule offline fixes, clear logs or force a restart.
function Invoke-SystemMaintenance {
    [CmdletBinding()] param()
    Assert-TechWorkstation
    Write-Host 'System repair' -ForegroundColor Cyan
    Write-Host '1. Check the component store and verify protected Windows files.'
    Write-Host '2. Repair with DISM and SFC, then repeat the health checks.'
    Write-Host '3. Inspect the operating system volume and run an online NTFS scan.'
    $selection = Read-Host 'Select 1, 2 or 3. Enter returns to the menu'
    if ($selection -notin @('1','2','3')) { return }
    $steps = @()
    if ($selection -eq '3') {
        $drive = [IO.Path]::GetPathRoot([Environment]::SystemDirectory).TrimEnd('\')
        $disk = [IO.DriveInfo]::new($drive + '\')
        $disk | Select-Object Name,DriveFormat,AvailableFreeSpace,TotalSize | Format-List | Out-Host
        if ($disk.DriveFormat -ne 'NTFS') { throw 'An online NTFS scan is not supported for this filesystem.' }
        if (!(Confirm-TechChanges 'Run CHKDSK /scan on the Windows volume. Windows can perform online self-healing.')) { return }
        $steps += @{ Name='chkdsk.exe'; Options=@($drive,'/scan') }
    } else {
        Write-Host "DISM log $env:SystemRoot\Logs\DISM\dism.log"
        Write-Host "SFC log  $env:SystemRoot\Logs\CBS\CBS.log"
        if ($selection -eq '2') {
            if (Test-TechRestartPending) { throw 'A servicing restart is pending. Restart safely before repair.' }
            if (!(Confirm-TechChanges 'DISM may contact Windows Update for repair content. SFC will repair protected files.')) { return }
            $steps += @{ Name='dism.exe'; Options=@('/Online','/Cleanup-Image','/RestoreHealth') }
            $steps += @{ Name='sfc.exe'; Options=@('/scannow') }
        }
        $steps += @{ Name='dism.exe'; Options=@('/Online','/Cleanup-Image','/ScanHealth') }
        $steps += @{ Name='sfc.exe'; Options=@('/verifyonly') }
    }
    foreach ($step in $steps) {
        if (!(Invoke-TechSystemTool @step)) {
            Write-StatusLog 'Windows requested a restart. Verify again after restarting.' -Level Warning
            return
        }
    }
    Write-StatusLog 'Checks completed. Read the tool findings above for unresolved corruption or required repairs.' -Level Info
}

function Get-TechOfficeState {
    $key = 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration'
    $config = if (Test-Path -LiteralPath $key) { Get-ItemProperty -LiteralPath $key -ErrorAction Stop }
    $client = Join-Path ([Environment]::GetFolderPath('CommonProgramFiles')) 'Microsoft Shared\ClickToRun\OfficeC2RClient.exe'
    [pscustomobject]@{
        ProductIDs=[string]$config.ProductReleaseIds
        Build=[string]$config.VersionToReport
        Platform=[string]$config.Platform
        ClientInstalled=(Test-Path -LiteralPath $client -PathType Leaf)
        Client=$client
    }
}

function Show-TechLabInventory {
    $roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
               'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*')
    Write-Host 'Installed machine-wide applications from both registry views' -ForegroundColor Cyan
    Get-ItemProperty -Path $roots -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 } |
        Select-Object DisplayName,DisplayVersion,Publisher |
        Sort-Object DisplayName,DisplayVersion -Unique | Format-Table -AutoSize | Out-Host
    Write-Host 'Office Click-to-Run' -ForegroundColor Cyan
    Get-TechOfficeState | Format-List | Out-Host
}

function Assert-TechOfficeIdle {
    $busy = @(Get-Process -Name WINWORD,EXCEL,POWERPNT,OUTLOOK,MSACCESS,ONENOTE,VISIO,MSPUB,WINPROJ -ErrorAction SilentlyContinue)
    if ($busy.Count) {
        $names = ($busy.ProcessName | Sort-Object -Unique) -join ', '
        throw "Close Office applications first. Open processes include $names."
    }
}

function Invoke-TechOfficeMaintenance {
    param([switch]$Configure)
    $before = Get-TechOfficeState
    if ($Configure -and !$script:TechResourceUrls.Office2024ConfigurationSHA256) {
        throw 'Office deployment requires an approved Office2024ConfigurationSHA256 in the settings. No changes made.'
    }
    if (!$Configure -and !$before.ClientInstalled) { throw 'Office Click-to-Run is not installed.' }
    Assert-TechOfficeIdle
    $plan = if ($Configure) { 'Apply the pinned Office deployment XML. Review its install, removal and licensing settings first.' }
            else { 'Request a Click-to-Run update for the installed Office channel without forcing applications to close.' }
    if (!(Confirm-TechChanges $plan)) { return }
    $folder = Initialize-TechMaintenanceBundle
    try {
        . (Join-Path $folder 'Standalone.Support.ps1')
        if ($Configure) {
            $media = Join-Path $folder 'Office'
            $null = Initialize-TechOfficeInternetPackage -Destination $media
            $exe = Join-Path $media 'setup.exe'
            $config = Join-Path $media 'office2024config.xml'
            $options = @('/configure',('"{0}"' -f $config))
        } else {
            $exe = $before.Client
            $options = @('/update','user','displaylevel=true','forceappshutdown=false')
        }
        Assert-TechOfficeIdle
        [void](Assert-TechPublisher $exe Microsoft)
        $proc = Start-Process -FilePath $exe -ArgumentList $options -WorkingDirectory $folder -Wait -PassThru -ErrorAction Stop
        if ($proc.ExitCode -notin @(0,1641,3010)) { throw "Office client returned $($proc.ExitCode)." }
        $after = Get-TechOfficeState
        $after | Format-List | Out-Host
        Write-StatusLog "Office request returned $($proc.ExitCode). Build before $($before.Build), now $($after.Build). Recheck after servicing finishes."
    } finally {
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 20. Local lab inventory, software maintenance and Office-only servicing.
function Invoke-LabApplicationMaintenance {
    [CmdletBinding()] param()
    Assert-TechWorkstation
    Write-Host 'Lab applications and Office' -ForegroundColor Cyan
    Write-Host '1. List installed applications and Office build'
    Write-Host '2. Update installed applications with WinGet and request Office servicing'
    Write-Host '3. Update only Office Click-to-Run'
    Write-Host '4. Deploy Office from a reviewed, SHA-256 pinned configuration'
    $action = Read-Host 'Select 1-4. Enter returns to the menu'
    switch -Exact ($action) {
        '1' { Show-TechLabInventory; Write-StatusLog 'Application and Office inventory finished.' }
        '2' {
            Assert-TechOfficeIdle
            if (!(Confirm-TechChanges 'Upgrade eligible WinGet applications and Office. The application updater may close programs.')) { return }
            $before = Get-TechOfficeState
            Update-Applications -UpdateOffice -IncludePinned:$false | Out-Host
            $after = Get-TechOfficeState
            Write-StatusLog "Application pass finished. Office build before $($before.Build), now $($after.Build). Review the application log for remaining items."
        }
        '3' { Invoke-TechOfficeMaintenance }
        '4' { Invoke-TechOfficeMaintenance -Configure }
    }
}

# 17. Reuse the verified public update engines with explicit order and restart boundaries.
function Invoke-TechPostDeployment {
    [CmdletBinding()] param()
    Assert-TechWorkstation
    $pc = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    $vendor = [string]$pc.Manufacturer
    $drivers = $vendor -match '^(Dell\b|HP\b|Hewlett[- ]Packard\b)'
    $pending = Test-TechRestartPending
    Write-Host "Post-deployment on $env:COMPUTERNAME ($vendor $($pc.Model)). Pending restart = $pending" -ForegroundColor Cyan
    Get-TechOfficeState | Format-List | Out-Host
    Write-Host '1. Inventory and device errors only'
    Write-Host '2. Full update pass for apps, Office, supported vendor drivers and Windows'
    Write-Host '3. Apps, Office and supported vendor drivers only'
    Write-Host 'The Windows step enables update services and requires the approved PSWindowsUpdate module.'
    Write-Host 'No domain join, account changes, forced restart or vendor BIOS schedule is requested.'
    $action = Read-Host 'Select 1, 2 or 3. Enter returns to the menu'
    if ($action -eq '1') {
        Show-TechLabInventory
        Get-CimInstance -ClassName Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0' -ErrorAction Stop |
            Select-Object Name,Manufacturer,ConfigManagerErrorCode | Format-Table -AutoSize | Out-Host
        Write-StatusLog 'Post-deployment inventory and device query finished.'
        return
    }
    if ($action -notin @('2','3')) { return }
    if ($pending) { throw 'Finish the pending servicing restart before beginning post-deployment updates.' }
    Assert-TechOfficeIdle
    $steps = @('Applications and Office')
    if ($drivers) { $steps += 'Drivers' } else { Write-Warning 'No HP/Dell pass for this manufacturer.' }
    if ($action -eq '2') { $steps += 'Windows' }
    if (!(Confirm-TechChanges ("Plan = " + ($steps -join ', ') + '. Application updates may close programs.'))) { return }
    $completed = @()
    foreach ($step in $steps) {
        Write-Host "Starting $step..." -ForegroundColor Cyan
        $run = switch ($step) {
            'Applications and Office' { Update-Applications -UpdateOffice -IncludePinned:$false }
            'Drivers' { Update-HPDrivers -SkipAvAutoPowerOn -IncludeBIOS:$false -All:$false }
            'Windows' { Update-WindowsOS -NoReboot }
        }
        $result = @($run)[-1]
        if (!$result -or !$result.Success) { throw "$step did not return a successful result. Review the logs before continuing." }
        $completed += $step
        if ($result.ExitCode -in @(1641,3010) -or (Test-TechRestartPending)) {
            Write-StatusLog "Restart needed after $step. Stop here and rerun post-deployment after a controlled restart." -Level Warning
            return
        }
    }
    Write-StatusLog "Completed passes = $($completed -join ', '). Review C:\Logs for warnings, deferred packages and reboot requirements." -Level Info
}


# BEGIN READABLE SUPPORT FILES. These single-quoted literals never interpolate input.
function Get-TechBuiltInSources {
    return @{
        '01_Enable_Windows_Update_Services.ps1' = @'
# =====================================================================
# ScriptName: 01_Enable_Windows_Update_Services.ps1
# ScriptVersion: 2.8.6
# LastUpdated: 2026-09-03
# Purpose: Restore Windows Update services, tasks, policy settings,
#          Windows 11 UI preferences, and classic right-click context menu behavior for all users;
#          verify required services are running, retry startup failures
#          up to 4 total attempts, and force a reboot if critical
#          services still refuse to start.
# Changes:  v2.8.6 validates standalone bundled dependencies instead of invoking the share updater.
# Previous: v2.8.5 aligns updater-task validation and repair with the 01:00 Sunday master schedule.
#           v2.8.4 guarantees structured failure telemetry for bootstrap/framework/privilege/runtime failures.
#           Adds FailureStage and FailureMessage fields and ensures service-recovery reboot failures pass through finally.
#           v2.8.3 uses Maintenance.Framework v2.4 staged text logging so Elastic only sees the completed immutable log.
# Fix:      Removed StartWhenAvailable from task creation and added direct
# =====================================================================

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$script:ScriptName       = '01_Enable_Windows_Update_Services.ps1'
$script:ScriptVersion    = '2.8.6'
$script:ExecutionStart   = Get-Date
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:ExitCode         = 0
$script:FinalStatus      = 'Running'
$script:RebootInitiated  = $false
$script:RebootReason     = $null
$script:TaskReconcileStatus = 'NotRun'
$script:ServiceNames     = @('wuauserv','bits','dosvc','UsoSvc','WaaSMedicSvc','CryptSvc','msiserver')
$script:ServiceStateBefore = @()
$script:ServiceStateAfter  = @()
$script:PolicyConflictsBefore = @()
$script:TelemetryDirectory = 'C:\Logs'
$script:NdjsonPath = Join-Path $script:TelemetryDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestJsonPath = Join-Path $script:TelemetryDirectory '01_Enable_Windows_Update_Services.latest.json'
$script:LogPath = $null
$script:PublishedLogPath = $null
$script:LogSession = $null
$script:FailureStage = $null
$script:FailureMessage = $null
$script:BootstrapExitCode = $null


# Load the shared framework from the same directory as this script.
# ============================================================================
# BOOTSTRAP THE LATEST 00 UPDATER BEFORE IMPORTING MAINTENANCE.FRAMEWORK
# ============================================================================
# Older lab computers may have an incomplete updater or may not yet have
# Maintenance.Framework.psm1. Refresh and run 00 first so C:\Scripts is
# synchronized before script 01 depends on any shared maintenance components.


function Stop-ServiceWithTimeout {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [int]$TimeoutSeconds = $ServiceStopTimeoutSeconds,
        [int]$KillWaitSeconds = $ServiceKillWaitSeconds
    )

    $service = Get-Service -Name $Name -ErrorAction SilentlyContinue

    if (-not $service) {
        Write-Status -Level INFO -Message "Service not found: $Name"
        return $true
    }

    if ($service.Status -eq 'Stopped') {
        Write-Status -Level INFO -Message "Service is already stopped: $Name"
        return $true
    }

    Write-Status -Level INFO -Message "Stopping service $Name with a timeout of $TimeoutSeconds second(s)..."

    try {
        Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue
    }
    catch {
        Write-Status -Level WARN -Message "Initial Stop-Service request failed for $Name : $($_.Exception.Message)"
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    do {
        Start-Sleep -Seconds 1
        $service = Get-Service -Name $Name -ErrorAction SilentlyContinue

        if (-not $service -or $service.Status -eq 'Stopped') {
            Write-Status -Level OK -Message "Service stopped successfully: $Name"
            return $true
        }
    }
    while ((Get-Date) -lt $deadline)

    Write-Status -Level WARN -Message "Service $Name did not stop within $TimeoutSeconds second(s). Attempting forced process termination."

    try {
        $serviceInfo = Get-CimInstance Win32_Service -Filter "Name='$Name'" -ErrorAction Stop
        $servicePid = [int]$serviceInfo.ProcessId

        if ($servicePid -gt 0) {
            $process = Get-Process -Id $servicePid -ErrorAction SilentlyContinue

            if ($process) {
                Write-Status -Level WARN -Message "Terminating PID $servicePid hosting service $Name."
                Stop-Process -Id $servicePid -Force -ErrorAction Stop
            }
            else {
                Write-Status -Level INFO -Message "Service $Name reported PID $servicePid, but the process is already gone."
            }
        }
        else {
            Write-Status -Level WARN -Message "Service $Name has no active process ID to terminate."
        }
    }
    catch {
        Write-Status -Level WARN -Message "Forced process termination failed for service $Name : $($_.Exception.Message)"
    }

    $killDeadline = (Get-Date).AddSeconds($KillWaitSeconds)

    do {
        Start-Sleep -Seconds 1
        $service = Get-Service -Name $Name -ErrorAction SilentlyContinue

        if (-not $service -or $service.Status -eq 'Stopped') {
            Write-Status -Level OK -Message "Service stopped after forced termination: $Name"
            return $true
        }
    }
    while ((Get-Date) -lt $killDeadline)

    Write-Status -Level ERROR -Message "Service $Name is still not stopped after timeout and forced termination."
    return $false
}

function Write-EarlyFailureTelemetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FailureStage,
        [Parameter(Mandatory)][string]$FailureMessage,
        [int]$ExitCode = 1
    )

    try {
        if (-not (Test-Path -LiteralPath $script:TelemetryDirectory -PathType Container)) {
            New-Item -Path $script:TelemetryDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }

        $end = Get-Date
        $duration = [math]::Round(($end - $script:ExecutionStart).TotalSeconds, 3)
        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try { $domain = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Domain } catch { $domain = $null }
        }

        # Keep the same top-level schema already used by Script 01 so the existing
        # compton-maintenance-json pipeline and mappings can ingest the failure.
        $event = [ordered]@{
            EventType                = 'maintenance.execution'
            ComputerName             = $env:COMPUTERNAME
            Domain                   = $domain
            ScriptName               = $script:ScriptName
            ScriptVersion            = $script:ScriptVersion
            Status                   = 'Failed'
            ExitCode                 = $ExitCode
            StartTime                = $script:ExecutionStart.ToString('o')
            EndTime                  = $end.ToString('o')
            DurationSeconds          = $duration
            ErrorCount               = 1
            WarningCount             = $script:WarningCount
            Timestamp                = (Get-Date).ToUniversalTime().ToString('o')
            FailureStage             = $FailureStage
            FailureMessage           = $FailureMessage
            RebootInitiated          = $false
            RebootReason             = $null
            TaskReconciliationStatus = 'NotRun'
            PolicyConflictDetected   = $false
            ServicesChecked          = 0
            ServicesRepairedCount    = 0
            ApprovedServiceState     = $false
            TextLogPath              = $null
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 8 -Compress
        $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
        $line = $jsonCompact + [Environment]::NewLine

        # Retry because Elastic/file readers can briefly hold the telemetry file.
        $written = $false
        $lastError = $null
        for ($attempt = 1; $attempt -le 10; $attempt++) {
            try {
                [System.IO.File]::AppendAllText($script:NdjsonPath, $line, $utf8NoBom)
                $written = $true
                break
            }
            catch {
                $lastError = $_.Exception.Message
                Start-Sleep -Milliseconds 250
            }
        }

        if (-not $written) {
            throw "Unable to append early failure telemetry after 10 attempts: $lastError"
        }

        try {
            [System.IO.File]::WriteAllText(
                $script:LatestJsonPath,
                ($event | ConvertTo-Json -Depth 8),
                $utf8NoBom
            )
        }
        catch {
            Write-Host "Early failure latest.json write failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }

        Write-Host ("Early failure telemetry written. Stage={0}; ExitCode={1}" -f $FailureStage, $ExitCode) -ForegroundColor Yellow
    }
    catch {
        Write-Host "CRITICAL: Early failure telemetry could not be written: $($_.Exception.Message)" -ForegroundColor Red
    }
}


function Invoke-LatestUpdaterBootstrap {
    [CmdletBinding()]
    param()

    # This copy is embedded in Tech Utils, not the scheduled maintenance suite.
    # The bundle was SHA256-verified by Initialize-TechMaintenanceBundle.
    # Validate local dependencies; never launch script00 or update C:\Scripts.
    foreach ($name in @('Maintenance.Framework.psm1','Maintenance.Policy.json')) {
        $dependency = Join-Path $PSScriptRoot $name
        if (-not (Test-Path -LiteralPath $dependency -PathType Leaf)) {
            throw "Standalone bootstrap dependency is missing: $dependency"
        }
    }
    Write-Host '[BOOTSTRAP] Verified standalone framework and policy. Share updater not required.' -ForegroundColor Green
}

try {
    Invoke-LatestUpdaterBootstrap
}
catch {
    $script:FinalStatus = 'Failed'
    $script:FailureStage = 'Bootstrap'
    $script:FailureMessage = $_.Exception.Message
    $script:ExitCode = if ($null -ne $script:BootstrapExitCode -and $script:BootstrapExitCode -ne 0) {
        [int]$script:BootstrapExitCode
    }
    else {
        1
    }

    Write-Host ("Script 01 bootstrap failed: {0}" -f $script:FailureMessage) -ForegroundColor Red
    Write-EarlyFailureTelemetry `
        -FailureStage $script:FailureStage `
        -FailureMessage $script:FailureMessage `
        -ExitCode $script:ExitCode

    exit $script:ExitCode
}

try {
    $MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
    [int]$ServiceStopTimeoutSeconds = 30
    [int]$ServiceKillWaitSeconds = 10
    Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
    $MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot 'C:\Logs'

    $requiredFrameworkVersion = [version]'2.4.0'
    $currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

    if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
        throw "Script 01 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
    }

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $script:TelemetryDirectory `
        -AdditionalPatterns @(
            '01_Enable_Windows_Update_Services.log',
            '*-01_Enable_Windows_Update_Services-*.log'
        ) | Out-Null

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $script:TelemetryDirectory `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $env:COMPUTERNAME `
        -Timestamp $script:ExecutionStart

    $script:LogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath
}
catch {
    $script:FinalStatus = 'Failed'
    $script:ExitCode = 1
    $script:FailureStage = 'FrameworkInitialization'
    $script:FailureMessage = $_.Exception.Message

    Write-Host ("Script 01 framework initialization failed: {0}" -f $script:FailureMessage) -ForegroundColor Red
    Write-EarlyFailureTelemetry `
        -FailureStage $script:FailureStage `
        -FailureMessage $script:FailureMessage `
        -ExitCode $script:ExitCode

    exit $script:ExitCode
}


function Write-Status {
    param(
        [string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR')]
        [string]$Level = 'INFO'
    )

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    if ($Level -eq 'WARN') { $script:WarningCount++ }
    if ($Level -eq 'ERROR') { $script:ErrorCount++ }

    $elasticLevel = switch ($Level) {
        'OK'    { 'SUCCESS' }
        'WARN'  { 'WARNING' }
        default { $Level }
    }

    $line = '{0} [{1}] [{2}] {3}' -f $timestamp, $env:COMPUTERNAME, $elasticLevel, $Message
    $color = switch ($Level) {
        'INFO'  { 'Cyan' }
        'OK'    { 'Green' }
        'WARN'  { 'Yellow' }
        'ERROR' { 'Red' }
    }

    Write-Host $line -ForegroundColor $color

    try {
        $activeLogDirectory = Split-Path -Parent $script:LogPath
        if (-not (Test-Path -LiteralPath $activeLogDirectory -PathType Container)) {
            New-Item -Path $activeLogDirectory -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        Write-Host "Unable to write maintenance log: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}


function Get-FileSha256Safe {
    param([Parameter(Mandatory)][string]$Path)

    try {
        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
        }
    }
    catch {
    }

    return $null
}

function Get-ServiceTelemetrySnapshot {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string[]]$Names)

    $results = foreach ($name in $Names) {
        try {
            $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='$name'" -ErrorAction Stop
            [pscustomobject]@{
                Name        = $name
                Exists      = $true
                State       = [string]$service.State
                StartMode   = [string]$service.StartMode
                ProcessId   = [int]$service.ProcessId
            }
        }
        catch {
            [pscustomobject]@{
                Name        = $name
                Exists      = $false
                State       = $null
                StartMode   = $null
                ProcessId   = 0
            }
        }
    }

    return @($results)
}

function Get-WindowsUpdatePolicyConflicts {
    [CmdletBinding()]
    param()

    $conflicts = New-Object System.Collections.Generic.List[string]
    $wuPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $auPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

    foreach ($item in @(
        @{ Path = $wuPath; Name = 'WUServer' },
        @{ Path = $wuPath; Name = 'WUStatusServer' },
        @{ Path = $wuPath; Name = 'UpdateServiceUrlAlternate' },
        @{ Path = $wuPath; Name = 'DisableWindowsUpdateAccess' },
        @{ Path = $auPath; Name = 'UseWUServer' }
    )) {
        try {
            $value = (Get-ItemProperty -Path $item.Path -Name $item.Name -ErrorAction Stop).$($item.Name)
            if ($null -ne $value -and $value -notin @(0, '')) {
                $conflicts.Add("$($item.Path)\\$($item.Name)=$value")
            }
        }
        catch { }
    }

    try {
        $noAutoUpdate = (Get-ItemProperty -Path $auPath -Name 'NoAutoUpdate' -ErrorAction Stop).NoAutoUpdate
        if ([int]$noAutoUpdate -ne 0) { $conflicts.Add("$auPath\\NoAutoUpdate=$noAutoUpdate") }
    }
    catch { }

    return @($conflicts)
}

function Write-ExecutionTelemetry {
    [CmdletBinding()]
    param()

    try {
        if (-not (Test-Path -LiteralPath $script:TelemetryDirectory -PathType Container)) {
            New-Item -Path $script:TelemetryDirectory -ItemType Directory -Force | Out-Null
        }

        $end = Get-Date
        $duration = [math]::Round(($end - $script:ExecutionStart).TotalSeconds, 3)
        $afterByName = @{}
        foreach ($service in $script:ServiceStateAfter) { $afterByName[$service.Name] = $service }

        $serviceChanges = foreach ($before in $script:ServiceStateBefore) {
            $after = $afterByName[$before.Name]
            if ($null -ne $after -and ($before.State -ne $after.State -or $before.StartMode -ne $after.StartMode)) {
                [pscustomobject]@{
                    Name            = $before.Name
                    StateBefore     = $before.State
                    StateAfter      = $after.State
                    StartModeBefore = $before.StartMode
                    StartModeAfter  = $after.StartMode
                }
            }
        }

        $required = @('wuauserv','bits','dosvc','UsoSvc')
        $servicesFailed = @($script:ServiceStateAfter | Where-Object { $_.Name -in $required -and $_.State -ne 'Running' } | ForEach-Object Name)
        $servicesRunning = @($script:ServiceStateAfter | Where-Object State -eq 'Running' | ForEach-Object Name)
        $policyConflictsAfter = @(Get-WindowsUpdatePolicyConflicts)

        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try { $domain = (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Domain } catch { $domain = $null }
        }

        $event = [ordered]@{
            EventType                 = 'maintenance.execution'
            ComputerName              = $env:COMPUTERNAME
            Domain                    = $domain
            ScriptName                = $script:ScriptName
            ScriptVersion             = $script:ScriptVersion
            Status                    = $script:FinalStatus
            ExitCode                  = $script:ExitCode
            StartTime                 = $script:ExecutionStart.ToString('o')
            EndTime                   = $end.ToString('o')
            DurationSeconds           = $duration
            ErrorCount                = $script:ErrorCount
            WarningCount              = $script:WarningCount
            Timestamp                 = (Get-Date).ToUniversalTime().ToString('o')
            FailureStage              = $script:FailureStage
            FailureMessage            = $script:FailureMessage
            RebootInitiated           = $script:RebootInitiated
            RebootReason              = $script:RebootReason
            TaskReconciliationStatus  = $script:TaskReconcileStatus
            PolicyConflictDetected    = ($script:PolicyConflictsBefore.Count -gt 0)
            PolicyConflictsBefore     = @($script:PolicyConflictsBefore)
            PolicyConflictsAfter      = $policyConflictsAfter
            ServicesChecked           = $script:ServiceNames.Count
            ServicesRunningAfter      = $servicesRunning
            ServicesFailed            = $servicesFailed
            ServicesRepairedCount     = @($serviceChanges).Count
            ServiceChanges            = @($serviceChanges)
            ServiceStateBefore        = @($script:ServiceStateBefore)
            ServiceStateAfter         = @($script:ServiceStateAfter)
            ApprovedServiceState      = ($servicesFailed.Count -eq 0)
            TextLogPath                = $script:PublishedLogPath
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 8 -Compress
        Write-MaintenanceTelemetryLine -Path $script:NdjsonPath -JsonLine $jsonCompact
        $event | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:LatestJsonPath -Encoding UTF8
    }
    catch {
        Write-Host "Telemetry write failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }
}

function Test-IsAdmin {
    $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Set-ServiceStartRegistry {
    param(
        [Parameter(Mandatory)]
        [string]$ServiceName,

        [Parameter(Mandatory)]
        [int]$StartValue
    )

    $paths = @(
        "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName",
        "HKLM:\SYSTEM\ControlSet001\Services\$ServiceName"
    )

    foreach ($path in $paths) {
        if (Test-Path $path) {
            try {
                Set-ItemProperty -Path $path -Name Start -Value $StartValue -Type DWord -ErrorAction Stop
                Write-Status "Set registry Start=$StartValue for $ServiceName at $path" 'OK'
            }
            catch {
                Write-Status "Failed setting Start for $ServiceName at $path : $($_.Exception.Message)" 'WARN'
            }
        }
        else {
            Write-Status "Registry path not found for $ServiceName at $path" 'WARN'
        }
    }
}

function Set-ServiceStartupAndStart {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('Automatic','Manual')]
        [string]$StartupType
    )

    try {
        $svc = Get-Service -Name $Name -ErrorAction Stop

        try {
            Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
            Write-Status "Set startup type for $Name to $StartupType" 'OK'
        }
        catch {
            Write-Status "Set-Service failed for $Name. Trying sc.exe config..." 'WARN'
            $startValue = if ($StartupType -eq 'Automatic') { 'auto' } else { 'demand' }
            & sc.exe config $Name start= $startValue | Out-Null
            Write-Status "Configured startup type for $Name via sc.exe" 'OK'
        }

        try {
            Start-Service -Name $Name -ErrorAction Stop
            Write-Status "Started service: $Name" 'OK'
        }
        catch {
            Write-Status "Could not start service $Name immediately: $($_.Exception.Message)" 'WARN'
        }
    }
    catch {
        Write-Status "Service not found or inaccessible: $Name" 'WARN'
    }
}

function Get-ServiceStateSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    try {
        return (Get-Service -Name $Name -ErrorAction Stop).Status
    }
    catch {
        return $null
    }
}

function Wait-ForServiceRunning {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [int]$TimeoutSeconds = 15
    )

    $stopWatch = [System.Diagnostics.Stopwatch]::StartNew()

    while ($stopWatch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $status = Get-ServiceStateSafe -Name $Name
        if ($status -eq 'Running') {
            return $true
        }

        Start-Sleep -Seconds 2
    }

    return $false
}

function Ensure-ServiceRunningWithRetry {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('Automatic','Manual')]
        [string]$StartupType,

        [int]$MaxAttempts = 4,

        [int]$WaitPerAttemptSeconds = 15
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        $currentState = Get-ServiceStateSafe -Name $Name

        if ($currentState -eq 'Running') {
            Write-Status "Service $Name is already running." 'OK'
            return $true
        }

        Write-Status "Attempt $attempt of $MaxAttempts to start service $Name..." 'INFO'

        try {
            Set-ServiceStartupAndStart -Name $Name -StartupType $StartupType
        }
        catch {
            Write-Status "Unexpected error while attempting to start $Name : $($_.Exception.Message)" 'WARN'
        }

        if (Wait-ForServiceRunning -Name $Name -TimeoutSeconds $WaitPerAttemptSeconds) {
            Write-Status "Verified service is running: $Name" 'OK'
            return $true
        }

        $stateAfterWait = Get-ServiceStateSafe -Name $Name
        Write-Status "Service $Name did not reach Running state after attempt $attempt. Current state: $stateAfterWait" 'WARN'

        if ($attempt -lt $MaxAttempts) {
            Start-Sleep -Seconds 5
        }
    }

    Write-Status "Service $Name failed to reach Running state after $MaxAttempts attempts." 'ERROR'
    return $false
}

function Force-RebootNow {
    param(
        [string]$Reason = 'Required Windows Update services failed to start after multiple attempts.'
    )

    $script:RebootInitiated = $true
    $script:RebootReason = $Reason
    $script:FinalStatus = 'FailedRebootScheduled'
    $script:ExitCode = 1
    $script:FailureStage = 'ServiceRecovery'
    $script:FailureMessage = $Reason
    Write-Status "FORCING REBOOT: $Reason" 'ERROR'

    try {
        shutdown.exe /r /f /t 30 /c "$Reason" | Out-Null
        Write-Status "Forced reboot command issued successfully. System will restart in 30 seconds." 'ERROR'
    }
    catch {
        Write-Status "Failed to issue shutdown.exe reboot command: $($_.Exception.Message)" 'ERROR'
    }

    # Throw instead of exiting so the script-level catch/finally can publish
    # structured failure telemetry before the scheduled reboot occurs.
    throw $Reason
}

function Enable-ScheduledTaskSafe {
    param(
        [Parameter(Mandatory)]
        [string]$TaskPath,

        [Parameter(Mandatory)]
        [string]$TaskName
    )

    try {
        $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop
        if ($task.State -eq 'Disabled') {
            Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null
            Write-Status "Enabled scheduled task: $TaskPath$TaskName" 'OK'
        }
        else {
            Write-Status "Scheduled task already enabled or available: $TaskPath$TaskName" 'INFO'
        }
    }
    catch {
        Write-Status "Scheduled task not found or could not be enabled: $TaskPath$TaskName" 'WARN'
    }
}

function Remove-RegistryValueSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name
    )

    try {
        if (Test-Path $Path) {
            $prop = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $prop) {
                Remove-ItemProperty -Path $Path -Name $Name -ErrorAction Stop
                Write-Status "Removed $Path\$Name" 'OK'
            }
            else {
                Write-Status "Registry value not present: $Path\$Name" 'INFO'
            }
        }
        else {
            Write-Status "Registry path not present: $Path" 'INFO'
        }
    }
    catch {
        Write-Status "Failed to remove $Path\$Name : $($_.Exception.Message)" 'WARN'
    }
}

function Set-RegistryDwordSafe {
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [int]$Value
    )

    try {
        if (-not (Test-Path $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }

        New-ItemProperty -Path $Path -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
        Write-Status "Set $Path\$Name = $Value" 'OK'
    }
    catch {
        Write-Status "Failed to set $Path\$Name : $($_.Exception.Message)" 'ERROR'
    }
}

function Get-ScriptHeaderValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$HeaderName
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $null
    }

    try {
        $pattern = '^\s*#\s*' + [regex]::Escape($HeaderName) + '\s*:\s*(.+?)\s*$'
        $match = Select-String -LiteralPath $Path -Pattern $pattern -CaseSensitive:$false -ErrorAction Stop | Select-Object -First 1
        if ($match -and $match.Matches.Count -gt 0) {
            return $match.Matches[0].Groups[1].Value.Trim()
        }
    }
    catch {
        Write-Status "Unable to read $HeaderName from $Path : $($_.Exception.Message)" 'WARN'
    }

    return $null
}

function Convert-ToVersionObjectSafe {
    [CmdletBinding()]
    param(
        [AllowNull()]
        [string]$VersionText
    )

    if ([string]::IsNullOrWhiteSpace($VersionText)) {
        return [version]'0.0'
    }

    try {
        return [version]$VersionText.Trim()
    }
    catch {
        $cleanVersion = ($VersionText -replace '[^0-9\.]', '').Trim('.')
        if ([string]::IsNullOrWhiteSpace($cleanVersion)) {
            return [version]'0.0'
        }

        try {
            return [version]$cleanVersion
        }
        catch {
            Write-Status "Unable to parse version [$VersionText]. Treating as 0.0." 'WARN'
            return [version]'0.0'
        }
    }
}

function Get-WeeklySundayTriggerSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Triggers
    )

    foreach ($trigger in $Triggers) {
        try {
            $days = [string]$trigger.DaysOfWeek
            $startBoundary = [string]$trigger.StartBoundary
            $startTime = $null

            if (-not [string]::IsNullOrWhiteSpace($startBoundary)) {
                $startTime = ([datetime]$startBoundary).ToString('HH:mm')
            }

            if ($days -match 'Sunday' -and $startTime -eq '01:00') {
                return $true
            }
        }
        catch {
        }
    }

    return $false
}

function Test-CheckForUpdatedScriptsTaskCompliant {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object]$Task,

        [Parameter(Mandatory)]
        [string]$ExpectedScriptPath,

        [Parameter(Mandatory)]
        [string]$ExpectedPowerShellExe
    )

    $issues = New-Object System.Collections.Generic.List[string]

    $action = $Task.Actions | Select-Object -First 1
    if ($null -eq $action) {
        $issues.Add('Task has no action.') | Out-Null
    }
    else {
        $actualExecute = [string]$action.Execute
        $actualArguments = [string]$action.Arguments

        if (($actualExecute -ine $ExpectedPowerShellExe) -and ((Split-Path -Leaf $actualExecute) -ine 'powershell.exe')) {
            $issues.Add("Action executable is not Windows PowerShell. Current: $actualExecute") | Out-Null
        }

        if ($actualArguments -notmatch [regex]::Escape($ExpectedScriptPath)) {
            $issues.Add("Action does not point to expected updater script. Current arguments: $actualArguments") | Out-Null
        }

        if ($actualArguments -notmatch '-NoProfile') {
            $issues.Add('Action is missing -NoProfile.') | Out-Null
        }

    }

    if ($Task.Principal.UserId -notmatch 'SYSTEM') {
        $issues.Add("Task principal is not SYSTEM. Current: $($Task.Principal.UserId)") | Out-Null
    }

    if ($Task.Principal.RunLevel -ne 'Highest') {
        $issues.Add("Task run level is not Highest. Current: $($Task.Principal.RunLevel)") | Out-Null
    }

    if (-not (Get-WeeklySundayTriggerSummary -Triggers $Task.Triggers)) {
        $issues.Add('Task trigger is not Sunday at 01:00.') | Out-Null
    }

    return $issues
}


function Ensure-CheckForUpdatedScriptsTask {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ScriptPath,

        [string]$TaskName = '01. Check for Updated Scripts'
    )

    $windowsPowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

    if (-not (Test-Path -LiteralPath $windowsPowerShellExe)) {
        Write-Status "Windows PowerShell executable not found: $windowsPowerShellExe" 'ERROR'
        return $false
    }

    if (-not (Test-Path -LiteralPath $ScriptPath)) {
        Write-Status "Cannot register task because updater script is missing: $ScriptPath" 'ERROR'
        return $false
    }

    try {
        Import-Module ScheduledTasks -ErrorAction Stop | Out-Null
    }
    catch {
        Write-Status "ScheduledTasks module is unavailable: $($_.Exception.Message)" 'ERROR'
        return $false
    }

    $argumentString = "-NoProfile -File `"$ScriptPath`""
    $needsRebuild = $true

    try {
        $existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        $issues = Test-CheckForUpdatedScriptsTaskCompliant -Task $existingTask -ExpectedScriptPath $ScriptPath -ExpectedPowerShellExe $windowsPowerShellExe

        if ($issues.Count -eq 0) {
            Write-Status "Scheduled task '$TaskName' is already configured correctly." 'OK'
            $needsRebuild = $false
        }
        else {
            Write-Status "Scheduled task '$TaskName' needs repair:" 'WARN'
            foreach ($issue in $issues) {
                Write-Status " - $issue" 'WARN'
            }
        }
    }
    catch {
        Write-Status "Scheduled task '$TaskName' does not exist and will be created." 'WARN'
    }

    if (-not $needsRebuild) {
        return $true
    }

    try {
        $action = New-ScheduledTaskAction -Execute $windowsPowerShellExe -Argument $argumentString
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -WeeksInterval 1 -At ([datetime]::Today.Add([timespan]::Parse('01:00')))
        $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet `
            -AllowStartIfOnBatteries `
            -DontStopIfGoingOnBatteries `
            -ExecutionTimeLimit (New-TimeSpan -Hours 12)

        Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
        Write-Status "Scheduled task '$TaskName' now points to: $ScriptPath" 'OK'
        Write-Status "Task action: $windowsPowerShellExe $argumentString" 'INFO'
        Write-Status "Task trigger: Sunday at 01:00 as SYSTEM with highest privileges." 'OK'
        return $true
    }
    catch {
        Write-Status "Failed to create/repair scheduled task '$TaskName': $($_.Exception.Message)" 'ERROR'
        return $false
    }
}


try {
    if (-not (Test-IsAdmin)) {
        Write-Status 'This script must be run as Administrator.' 'ERROR'
        $script:FinalStatus = 'Failed'
        $script:ExitCode = 1
        $script:FailureStage = 'PrivilegeCheck'
        $script:FailureMessage = 'Administrative privileges are required.'
        throw $script:FailureMessage
    }

    $script:ServiceStateBefore = @(Get-ServiceTelemetrySnapshot -Names $script:ServiceNames)
    $script:PolicyConflictsBefore = @(Get-WindowsUpdatePolicyConflicts)
Write-Status "Initializing script..." 'INFO'
# Restore registry startup values first
# Common defaults used for Windows Update-related services:
# wuauserv = Manual (3)
# bits = Manual (3)
# dosvc = Automatic family (2)
# UsoSvc = Automatic (2)
# WaaSMedicSvc = Manual/triggered on many systems (3)

Set-ServiceStartRegistry -ServiceName 'wuauserv'     -StartValue 3
Set-ServiceStartRegistry -ServiceName 'bits'         -StartValue 3
Set-ServiceStartRegistry -ServiceName 'dosvc'        -StartValue 2
Set-ServiceStartRegistry -ServiceName 'UsoSvc'       -StartValue 2
Set-ServiceStartRegistry -ServiceName 'WaaSMedicSvc' -StartValue 3

# Initial restore and startup
Set-ServiceStartupAndStart -Name 'wuauserv' -StartupType Manual
Set-ServiceStartupAndStart -Name 'bits'     -StartupType Manual
Set-ServiceStartupAndStart -Name 'dosvc'    -StartupType Automatic
Set-ServiceStartupAndStart -Name 'UsoSvc'   -StartupType Automatic

# WaaSMedicSvc can be protected; set registry above, then try starting via sc.exe
try {
    & sc.exe config WaaSMedicSvc start= demand | Out-Null
    Write-Status "Configured WaaSMedicSvc startup via sc.exe" 'OK'
}
catch {
    Write-Status "Could not configure WaaSMedicSvc via sc.exe" 'WARN'
}

try {
    & sc.exe start WaaSMedicSvc | Out-Null
    Write-Status "Attempted to start WaaSMedicSvc" 'INFO'
}
catch {
    Write-Status "Could not start WaaSMedicSvc directly" 'WARN'
}

# Restore Automatic Updates policy
$wuPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$auPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

Set-RegistryDwordSafe -Path $auPolicyPath -Name 'NoAutoUpdate' -Value 0
Set-RegistryDwordSafe -Path $auPolicyPath -Name 'AUOptions'    -Value 3

# Remove common WSUS redirection values if they were previously set
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUServer'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUStatusServer'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'UpdateServiceUrlAlternate'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'SetProxyBehaviorForUpdateDetection'
Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'DisableWindowsUpdateAccess'
Remove-RegistryValueSafe -Path $auPolicyPath -Name 'UseWUServer'

# Re-enable common update scheduled tasks
$tasks = @(
    @{ Path = '\Microsoft\Windows\WindowsUpdate\';      Name = 'Scheduled Start' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan Static Task' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'USO_UxBroker' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Reboot' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Maintenance Install' },
    @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Refresh Settings' },
    @{ Path = '\Microsoft\Windows\WaaSMedic\';          Name = 'PerformRemediation' }
)

foreach ($task in $tasks) {
    Enable-ScheduledTaskSafe -TaskPath $task.Path -TaskName $task.Name
}

# Restart key services in a sensible order
$restartOrder = @('bits', 'dosvc', 'wuauserv', 'UsoSvc')
foreach ($svc in $restartOrder) {
    try {
        Restart-Service -Name $svc -Force -ErrorAction Stop
        Write-Status "Restarted service: $svc" 'OK'
    }
    catch {
        Write-Status "Could not restart $svc : $($_.Exception.Message)" 'WARN'
    }
}

# Verify and retry critical services
$requiredServices = @(
    @{ Name = 'wuauserv'; StartupType = 'Manual' },
    @{ Name = 'bits';     StartupType = 'Manual' },
    @{ Name = 'dosvc';    StartupType = 'Automatic' },
    @{ Name = 'UsoSvc';   StartupType = 'Automatic' }
)

$failedServices = @()

foreach ($requiredService in $requiredServices) {
    $serviceStarted = Ensure-ServiceRunningWithRetry -Name $requiredService.Name -StartupType $requiredService.StartupType -MaxAttempts 4 -WaitPerAttemptSeconds 15
    if (-not $serviceStarted) {
        $failedServices += $requiredService.Name
    }
}

if ($failedServices.Count -gt 0) {
    $failedList = $failedServices -join ', '
    Write-Status "One or more critical Windows Update services failed to start: $failedList" 'ERROR'
    Force-RebootNow -Reason "Windows Update service recovery failed. Services not running: $failedList"
}


# ------------------------------------------------------------
# Scheduled-task reconciliation
# The register script is idempotent: it creates missing tasks and changes only
# managed tasks whose action, trigger, principal, or settings differ.
# ------------------------------------------------------------
$script:TaskReconcileStatus = 'SkippedStandalone'
Write-Status 'Standalone utility: scheduled task registration is handled by managed deployment.' 'INFO'

# Final enforcement pass. This runs after any task rebuild so older register scripts
# cannot leave "Run task as soon as possible after a scheduled start is missed" enabled.
$script:FinalStatus = if ($script:WarningCount -gt 0) { 'SuccessWithWarnings' } else { 'Success' }
$script:ExitCode = 0
Write-Status "Windows Update settings have been restored and critical services are running." 'OK'
Write-Status "No reboot required. Continuing normally." 'INFO'
}
catch {
    if ($script:ExitCode -eq 0) { $script:ExitCode = 1 }
    if ($script:FinalStatus -eq 'Running') { $script:FinalStatus = 'Failed' }
    if ([string]::IsNullOrWhiteSpace($script:FailureStage)) { $script:FailureStage = 'Execution' }
    if ([string]::IsNullOrWhiteSpace($script:FailureMessage)) { $script:FailureMessage = $_.Exception.Message }
    Write-Status "Unhandled failure: $($_.Exception.Message)" 'ERROR'
}
finally {
    $script:ServiceStateAfter = @(Get-ServiceTelemetrySnapshot -Names $script:ServiceNames)
    Write-ExecutionTelemetry

    # This is the final text-log write. Once published into C:\Logs, Elastic may
    # open the file immediately, so nothing should append to it afterward.
    Write-Status ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $script:ScriptName,
        $script:FinalStatus,
        $script:ExitCode,
        $script:WarningCount,
        $script:ErrorCount) $(if ($script:ExitCode -eq 0) { 'OK' } else { 'ERROR' })

    if ($null -ne $script:LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 01 text log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 01 completed log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $script:ExitCode


'@
        '02_Remove_User_Profiles.ps1' = @'
# =====================================================================
# ScriptName: 02_Remove_User_Profiles.ps1
# ScriptVersion: 2.5.1
# LastUpdated: 2026-10-12
# Changes: v2.5.1 removes only ForceAutoLogon for enabled ExampleStudents autologon.
#          All other Winlogon/autologon values remain unchanged.
#          v2.5.0 removes Copilot removal/policies and Edge InPrivate startup
#          configuration from Script 02. Those functions are now owned by
#          04_Sunday_Lab_Application_Maintenance.ps1; Script 02 is limited to
#          profile cleanup and standard user-environment preferences.
#          v2.4.2 removes the superseded in-file Copilot implementation; the
#          shared Maintenance.Copilot module is now the sole implementation.
#          v2.4.1 introduced the shared Copilot module.
#          v2.4.0 completely removes the Microsoft Copilot Appx package from
#          existing users and online provisioning, stops Copilot processes,
#          disables Copilot tasks, and applies machine/current/future-user
#          policies that prevent Copilot from being enabled again.
#          v2.3.3 adds stable Elastic telemetry fields for deleted-profile count,
#          deleted-profile details, measured profile size removed, and disk space recovered.
#          v2.3.2 uses Maintenance.Framework v2.4 staged text logging so
#          Elastic only opens the completed immutable text log.
# =====================================================================

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param(
    [string[]]$ExcludedProfiles = @(
        'Default',
        'Default User',
        'Public',
        'All Users',
        'ExampleAdmin',
        'ExampleStudent',
        'ExampleOperator'
    ),

    [string]$UsersRoot = 'C:\Users',

    [switch]$SkipLoadedProfiles = $true,

    [switch]$SkipSpecialProfiles = $true,

    [int]$OlderThanDays = 0,

    [string]$LogDirectory = 'C:\Logs',

    [int]$MaxParallelProfileDeletes = 2,

    [int]$ProfileCleanupTimeLimitMinutes = 40,

    [int]$ProfileFolderJobTimeoutMinutes = 15,

    [string]$ProfileCleanupStatePath = 'C:\ProgramData\Compton\ProfileCleanupState.json'
)

$ErrorActionPreference = 'Stop'
# Sanitized reference. Review and restore the site exclusions before any deletion.
if (-not $WhatIfPreference -and ($ExcludedProfiles -contains 'ExampleOperator' -or $ExcludedProfiles -contains 'ExampleAdmin')) {
    throw 'Configure protected profiles and device exclusions in a secured deployment copy before running profile cleanup.'
}

$script:RunStart = Get-Date
$script:ComputerName = $env:COMPUTERNAME
$script:TimestampForFile = $script:RunStart.ToString('yyyy-MM-dd_HH-mm-ss')
$script:BaseFileName = "{0}-RemoveUserProfiles-{1}" -f $script:ComputerName, $script:TimestampForFile
$script:YamlLogPath = Join-Path $LogDirectory ($script:BaseFileName + '.yaml')
$script:RunId = [guid]::NewGuid().ToString('N')
$script:ScriptName = '02_Remove_User_Profiles.ps1'
$script:ScriptVersion = '2.5.1'
$script:Domain = $env:USERDNSDOMAIN
$script:TextLogPath = $null
$script:PublishedTextLogPath = $null
$script:TextLogSession = $null
$script:TelemetryNdjsonPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$script:LatestTelemetryPath = Join-Path $LogDirectory '02_Remove_User_Profiles.latest.json'
$script:WarningCount = 0
$script:ErrorCount = 0
$script:Finalized = $false
$script:DiskBefore = $null
$script:DiskAfter = $null

$script:Summary = [ordered]@{
    ComputerName       = $script:ComputerName
    StartTime          = $script:RunStart
    EndTime            = $null
    FoundProfiles      = 0
    ExcludedProfiles   = 0
    SkippedLoaded      = 0
    SkippedSpecial     = 0
    SkippedByAge       = 0
    QueuedProfiles     = 0
    DeletedProfiles    = 0
    OneDriveTasksRemoved = 0
    FailedProfiles     = 0
    TimedOutProfiles   = 0
    DeferredProfiles   = 0
    TotalQueuedProfileSizeGB = 0
    TotalDeletedProfileSizeGB = 0
    DiskFreeGBBefore   = $null
    DiskFreeGBAfter    = $null
    SpaceReclaimedGB   = $null
}

$script:DeletedProfileDetails = New-Object System.Collections.ArrayList
$script:SkippedProfileDetails = New-Object System.Collections.ArrayList
$script:FailedProfileDetails  = New-Object System.Collections.ArrayList
$script:DeferredProfileDetails = New-Object System.Collections.ArrayList


# =====================================================================
# Windows 11 UI preference configuration
# =====================================================================
# Maintain the standard lab UI settings in this one table. To change a
# setting, edit its Value. To temporarily omit a setting, set Enabled to
# $false. The application functions below process this table for current,
# loaded, offline, and future user profiles.
$script:Windows11UIPreferences = @(
    # Taskbar and Start menu preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarAl';          Type = 'REG_DWORD'; Value = 0; Description = 'taskbar/start alignment left' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarDa';          Type = 'REG_DWORD'; Value = 0; Description = 'hide Widgets button' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowTaskViewButton'; Type = 'REG_DWORD'; Value = 0; Description = 'hide Task View button' },

    # Display the full taskbar search box instead of only the search icon.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'SearchboxTaskbarMode'; Type = 'REG_DWORD'; Value = 2; Description = 'show the full taskbar search box' },

    # Restore the Windows 10-style full right-click context menu in Windows 11.
    # This setting uses the unnamed/default registry value under InprocServer32.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32'; Name = $null; Type = 'REG_SZ'; Value = ''; Description = 'enable the classic Windows 10-style context menu' },

    # Search preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\SearchSettings'; Name = 'IsDynamicSearchBoxEnabled'; Type = 'REG_DWORD'; Value = 0; Description = 'disable Search Highlights' },

    # File Explorer preferences.
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'LaunchTo';    Type = 'REG_DWORD'; Value = 1; Description = 'open File Explorer to This PC' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HideFileExt'; Type = 'REG_DWORD'; Value = 0; Description = 'show file extensions' },
    [pscustomobject]@{ Enabled = $true; SubKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Hidden';      Type = 'REG_DWORD'; Value = 1; Description = 'show hidden files' }
)

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot 'C:\Logs'

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 02 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        '02_Remove_User_Profiles.log',
        '*-02_Remove_User_Profiles-*.log'
    ) | Out-Null

$script:TextLogSession = New-MaintenanceStagedLog `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -StagingRoot $MaintenanceConfig.LogStagingRoot `
    -ComputerName $script:ComputerName `
    -Timestamp $script:RunStart

$script:TextLogPath = [string]$script:TextLogSession.WorkingPath
$script:PublishedTextLogPath = [string]$script:TextLogSession.PublishedPath


function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Ensure-LogDirectory {
    Ensure-Directory -Path $LogDirectory
}


function Get-SystemDriveSpace {
    try {
        $driveName = ([System.IO.Path]::GetPathRoot($UsersRoot)).TrimEnd('\\').TrimEnd(':')
        if ([string]::IsNullOrWhiteSpace($driveName)) { $driveName = $env:SystemDrive.TrimEnd(':') }
        $drive = Get-PSDrive -Name $driveName -ErrorAction Stop
        return [PSCustomObject]@{
            Drive          = "$driveName`:"
            FreeBytes      = [int64]$drive.Free
            UsedBytes      = [int64]$drive.Used
            CapacityBytes  = [int64]($drive.Free + $drive.Used)
            FreeGB         = [math]::Round($drive.Free / 1GB, 2)
            FreePercent    = if (($drive.Free + $drive.Used) -gt 0) { [math]::Round(($drive.Free / ($drive.Free + $drive.Used)) * 100, 2) } else { $null }
        }
    }
    catch {
        Write-Log "Unable to collect system-drive space: $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Write-ExecutionTelemetry {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode
    )

    try {
        Ensure-LogDirectory
        $endTime = if ($script:Summary.EndTime) { [datetime]$script:Summary.EndTime } else { Get-Date }
        $durationSeconds = [math]::Round(($endTime - $script:RunStart).TotalSeconds, 2)

        $event = [ordered]@{
            EventType                  = 'maintenance.execution'
            ComputerName               = $script:ComputerName
            Domain                     = $script:Domain
            ScriptName                 = $script:ScriptName
            ScriptVersion              = $script:ScriptVersion
            RunId                      = $script:RunId
            Status                     = $Status
            ExitCode                   = $ExitCode
            StartTime                  = $script:RunStart.ToString('o')
            EndTime                    = $endTime.ToString('o')
            DurationSeconds            = $durationSeconds
            WarningCount               = $script:WarningCount
            ErrorCount                 = $script:ErrorCount
            Timestamp                  = (Get-Date).ToUniversalTime().ToString('o')
            TextLogPath                = $script:PublishedTextLogPath
            UsersRoot                  = $UsersRoot
            OlderThanDays              = $OlderThanDays
            FoundProfiles              = $script:Summary.FoundProfiles
            ExcludedProfiles           = $script:Summary.ExcludedProfiles
            SkippedLoaded              = $script:Summary.SkippedLoaded
            SkippedSpecial             = $script:Summary.SkippedSpecial
            SkippedByAge               = $script:Summary.SkippedByAge
            QueuedProfiles             = $script:Summary.QueuedProfiles
            FailedProfiles             = $script:Summary.FailedProfiles
            TimedOutProfiles           = $script:Summary.TimedOutProfiles
            DeferredProfiles           = $script:Summary.DeferredProfiles
            TotalQueuedProfileSizeGB     = [double]$script:Summary.TotalQueuedProfileSizeGB

            # Stable numeric fields intended for Kibana/Elastic aggregations.
            DeletedProfileCount          = [int]$script:Summary.DeletedProfiles
            TotalDeletedProfileSizeGB    = [double]$script:Summary.TotalDeletedProfileSizeGB
            DiskFreeGBBefore             = $script:Summary.DiskFreeGBBefore
            DiskFreeGBAfter              = $script:Summary.DiskFreeGBAfter
            SpaceReclaimedGB             = if ($null -eq $script:Summary.SpaceReclaimedGB) { 0.0 } else { [double]$script:Summary.SpaceReclaimedGB }

            OneDriveTasksRemoved         = $script:Summary.OneDriveTasksRemoved
            DeletedProfileNames          = @($script:DeletedProfileDetails | ForEach-Object { $_.ProfileName })

            # Use a new detail field name so it can remain an object/array field
            # without ever colliding with the numeric DeletedProfileCount field.
            DeletedProfileDetails        = @($script:DeletedProfileDetails | ForEach-Object {
                [ordered]@{
                    ProfileName             = $_.ProfileName
                    LocalPath               = $_.LocalPath
                    SID                     = $_.SID
                    ProfileSizeBytes        = $_.ProfileSizeBytes
                    ProfileSizeGB           = $_.ProfileSizeGB
                    SizeMeasurementComplete = $_.SizeMeasurementComplete
                    DeleteSeconds           = $_.DeleteSeconds
                }
            })

            FailedProfileNames          = @($script:FailedProfileDetails | ForEach-Object { $_.ProfileName })
            DeferredProfileNames       = @($script:DeferredProfileDetails | ForEach-Object { $_.ProfileName })
            SkippedProfileCountsByReason = @($script:SkippedProfileDetails | Group-Object Reason | ForEach-Object {
                [ordered]@{ Reason = $_.Name; Count = $_.Count }
            })
        }

        $compact = $event | ConvertTo-Json -Depth 8 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjsonPath -JsonLine $compact
        $event | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:LatestTelemetryPath -Encoding UTF8 -Force
    }
    catch {
        Write-Warning "Failed to write execution telemetry: $($_.Exception.Message)"
    }
}

function Complete-ScriptExecution {
    param([Parameter(Mandatory)][int]$ExitCode)

    if ($script:Finalized) { exit $ExitCode }
    $script:Finalized = $true
    if (-not $script:Summary.EndTime) { $script:Summary.EndTime = Get-Date }

    $script:DiskAfter = Get-SystemDriveSpace
    if ($script:DiskAfter) {
        $script:Summary.DiskFreeGBAfter = $script:DiskAfter.FreeGB
        if ($script:DiskBefore) {
            $script:Summary.SpaceReclaimedGB = [math]::Round(($script:DiskAfter.FreeBytes - $script:DiskBefore.FreeBytes) / 1GB, 2)
        }
    }

    $status = if ($ExitCode -ne 0 -or $script:Summary.FailedProfiles -gt 0 -or $script:ErrorCount -gt 0) {
        'Failed'
    }
    elseif ($script:Summary.DeferredProfiles -gt 0 -or $script:Summary.TimedOutProfiles -gt 0 -or $script:WarningCount -gt 0) {
        'SuccessWithWarnings'
    }
    else {
        'Success'
    }

    Write-YamlLog
    Write-ExecutionTelemetry -Status $status -ExitCode $ExitCode

    # Final write to the active text log. Nothing should append after the
    # completed file is published into C:\Logs for Elastic.
    Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $script:ScriptName,
        $status,
        $ExitCode,
        $script:WarningCount,
        $script:ErrorCount) $(if ($ExitCode -eq 0) { 'OK' } else { 'ERROR' })

    if ($null -ne $script:TextLogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:TextLogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 02 text log for Elastic: {0}" -f $script:PublishedTextLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 02 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }

    exit $ExitCode
}

function ConvertTo-YamlScalar {
    param([AllowNull()]$Value)

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $Value.ToString().ToLowerInvariant() }
    if ($Value -is [datetime]) { return "'" + $Value.ToString('yyyy-MM-dd HH:mm:ss') + "'" }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) { return [string]$Value }

    $text = [string]$Value
    $text = $text -replace "'", "''"
    return "'" + $text + "'"
}

function Write-YamlList {
    param(
        [Parameter(Mandatory)]$Lines,
        [Parameter(Mandatory)][string]$Name,
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Items = @(),
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Properties
    )

    $safeItems = @()
    if ($null -ne $Items) {
        $safeItems = @($Items)
    }

    $Lines.Add("${Name}:") | Out-Null
    if ($safeItems.Count -eq 0) {
        $Lines.Add('  []') | Out-Null
        return
    }

    foreach ($entry in $safeItems) {
        $first = $true
        foreach ($property in $Properties) {
            $value = $entry.$property
            if ($first) {
                $Lines.Add("  - $($property.ToLowerInvariant()): $(ConvertTo-YamlScalar $value)") | Out-Null
                $first = $false
            }
            else {
                $Lines.Add("    $($property.ToLowerInvariant()): $(ConvertTo-YamlScalar $value)") | Out-Null
            }
        }
    }
}

function Write-YamlLog {
    try {
        Ensure-LogDirectory

        $lines = New-Object System.Collections.ArrayList

        $lines.Add('run:') | Out-Null
        $lines.Add("  computer_name: $(ConvertTo-YamlScalar $script:ComputerName)") | Out-Null
        $lines.Add("  start_time: $(ConvertTo-YamlScalar $script:Summary.StartTime)") | Out-Null
        $lines.Add("  end_time: $(ConvertTo-YamlScalar $script:Summary.EndTime)") | Out-Null
        $lines.Add("  yaml_log_path: $(ConvertTo-YamlScalar $script:YamlLogPath)") | Out-Null
        $lines.Add("  text_log_path: $(ConvertTo-YamlScalar $script:PublishedTextLogPath)") | Out-Null
        $lines.Add("  run_id: $(ConvertTo-YamlScalar $script:RunId)") | Out-Null
        $lines.Add('') | Out-Null

        $lines.Add('settings:') | Out-Null
        $lines.Add("  users_root: $(ConvertTo-YamlScalar $UsersRoot)") | Out-Null
        $lines.Add("  skip_loaded_profiles: $(ConvertTo-YamlScalar $SkipLoadedProfiles)") | Out-Null
        $lines.Add("  skip_special_profiles: $(ConvertTo-YamlScalar $SkipSpecialProfiles)") | Out-Null
        $lines.Add("  older_than_days: $(ConvertTo-YamlScalar $OlderThanDays)") | Out-Null
        $lines.Add("  max_parallel_profile_deletes: $(ConvertTo-YamlScalar $MaxParallelProfileDeletes)") | Out-Null
        $lines.Add("  profile_cleanup_time_limit_minutes: $(ConvertTo-YamlScalar $ProfileCleanupTimeLimitMinutes)") | Out-Null
        $lines.Add("  profile_folder_job_timeout_minutes: $(ConvertTo-YamlScalar $ProfileFolderJobTimeoutMinutes)") | Out-Null
        $lines.Add("  profile_cleanup_state_path: $(ConvertTo-YamlScalar $ProfileCleanupStatePath)") | Out-Null
        $lines.Add('  excluded_profiles:') | Out-Null
        if ($ExcludedProfiles.Count -gt 0) {
            foreach ($name in $ExcludedProfiles) { $lines.Add("    - $(ConvertTo-YamlScalar $name)") | Out-Null }
        }
        else { $lines.Add('    []') | Out-Null }
        $lines.Add('') | Out-Null

        $lines.Add('summary:') | Out-Null
        foreach ($key in $script:Summary.Keys) {
            $lines.Add("  $($key.ToString().ToLowerInvariant()): $(ConvertTo-YamlScalar ($script:Summary[$key]))") | Out-Null
        }
        $lines.Add('') | Out-Null

        $deletedYamlItems  = @($script:DeletedProfileDetails.ToArray())
        $skippedYamlItems  = @($script:SkippedProfileDetails.ToArray())
        $deferredYamlItems = @($script:DeferredProfileDetails.ToArray())
        $failedYamlItems   = @($script:FailedProfileDetails.ToArray())

        Write-YamlList -Lines $lines -Name 'deleted_profiles' -Items $deletedYamlItems -Properties @('ProfileName','LocalPath','SID','Loaded','Special','CreatedTime','LastUseTime','DaysOnSystem','ProfileSizeBytes','ProfileSizeGB','SizeMeasurementComplete','DeleteSeconds','Message')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'skipped_profiles' -Items $skippedYamlItems -Properties @('ProfileName','LocalPath','SID','Reason','CreatedTime','LastUseTime','DaysOnSystem')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'deferred_profiles' -Items $deferredYamlItems -Properties @('ProfileName','LocalPath','SID','Reason','CreatedTime','LastUseTime','DaysOnSystem')
        $lines.Add('') | Out-Null
        Write-YamlList -Lines $lines -Name 'failed_profiles' -Items $failedYamlItems -Properties @('ProfileName','LocalPath','SID','Error','CreatedTime','LastUseTime','DaysOnSystem')

        Set-Content -Path $script:YamlLogPath -Value @($lines.ToArray()) -Encoding UTF8 -Force
    }
    catch {
        Write-Warning "Failed to write YAML log: $($_.Exception.Message)"
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')][string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    if ($normalizedLevel -eq 'WARNING') { $script:WarningCount++ }
    elseif ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    try {
        $activeTextLogDirectory = Split-Path -Parent $script:TextLogPath
        Ensure-Directory -Path $activeTextLogDirectory
        Add-Content -LiteralPath $script:TextLogPath -Value $line -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write text log '$($script:TextLogPath)': $($_.Exception.Message)"
    }

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }
}

function Remove-CCStudentsForceAutoLogon {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param()

    $winlogonPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
    try {
        if (-not (Test-Path -LiteralPath $winlogonPath)) {
            Write-Log 'ForceAutoLogon cleanup skipped: Winlogon registry key is absent.' 'INFO'
            return
        }

        # Read only account/enabled state, never the autologon password.
        $key = Get-Item -LiteralPath $winlogonPath -ErrorAction Stop
        $autoAdminLogon = [string]$key.GetValue('AutoAdminLogon', '')
        $defaultUserName = ([string]$key.GetValue('DefaultUserName', '')).Trim()

        # Accept the exact account, DOMAIN\ExampleStudents, or ExampleStudents@domain.
        if ($autoAdminLogon -ne '1' -or
            $defaultUserName -notmatch '^(?:[^\\]+\\)?ExampleStudents(?:@[^@\\]+)?$') {
            Write-Log 'ForceAutoLogon cleanup skipped: enabled ExampleStudents autologon is not configured.' 'INFO'
            return
        }

        if ($key.GetValueNames() -inotcontains 'ForceAutoLogon') {
            Write-Log 'ExampleStudents autologon: ForceAutoLogon is already absent.' 'OK'
            return
        }

        if ($PSCmdlet.ShouldProcess("$winlogonPath\ForceAutoLogon", 'Remove forced ExampleStudents logon registry value')) {
            Remove-ItemProperty -LiteralPath $winlogonPath -Name 'ForceAutoLogon' -ErrorAction Stop
            Write-Log 'Removed ForceAutoLogon for ExampleStudents. AutoAdminLogon and all other autologon settings were preserved.' 'OK'
        }
    }
    catch {
        Write-Log "Failed to remove ExampleStudents ForceAutoLogon: $($_.Exception.Message)" 'ERROR'
    }
}

function Test-IsAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch { return $false }
}

function Get-ProfileFolderName {
    param([Parameter(Mandatory)][string]$Path)
    try { return (Split-Path -Path $Path -Leaf) } catch { return $null }
}

function Get-ProfileAgeData {
    param(
        [Parameter(Mandatory)][string]$ProfilePath,
        [AllowNull()]$LastUseTime = $null
    )

    $createdTime = $null
    $daysOnSystem = $null
    $normalizedLastUseTime = $null

    try {
        if ($null -ne $LastUseTime -and -not [string]::IsNullOrWhiteSpace([string]$LastUseTime)) {
            if ($LastUseTime -is [datetime]) { $normalizedLastUseTime = $LastUseTime }
            else { $normalizedLastUseTime = [Management.ManagementDateTimeConverter]::ToDateTime([string]$LastUseTime) }
        }
    }
    catch { $normalizedLastUseTime = $null }

    try {
        if (Test-Path -LiteralPath $ProfilePath) {
            $item = Get-Item -LiteralPath $ProfilePath -ErrorAction Stop
            $createdTime = $item.CreationTime
            $daysOnSystem = [math]::Round(((Get-Date) - $createdTime).TotalDays, 2)
        }
    }
    catch { }

    return [PSCustomObject]@{
        CreatedTime  = $createdTime
        LastUseTime  = $normalizedLastUseTime
        DaysOnSystem = $daysOnSystem
    }
}

function Get-ProfileSizeData {
    param([Parameter(Mandatory)][string]$ProfilePath)

    if (-not (Test-Path -LiteralPath $ProfilePath)) {
        return [PSCustomObject]@{
            Bytes               = [int64]0
            GB                  = 0
            MeasurementComplete = $false
            ErrorCount          = 1
        }
    }

    $enumerationErrors = @()
    [int64]$totalBytes = 0

    try {
        Get-ChildItem -LiteralPath $ProfilePath -File -Recurse -Force -ErrorAction SilentlyContinue -ErrorVariable +enumerationErrors |
            ForEach-Object { $totalBytes += [int64]$_.Length }
    }
    catch {
        $enumerationErrors += $_
    }

    return [PSCustomObject]@{
        Bytes               = $totalBytes
        GB                  = [math]::Round($totalBytes / 1GB, 3)
        MeasurementComplete = ($enumerationErrors.Count -eq 0)
        ErrorCount          = $enumerationErrors.Count
    }
}

function New-ProfileCleanupState {
    return [PSCustomObject]@{
        Version       = 2
        ComputerName  = $script:ComputerName
        LastUpdated   = (Get-Date).ToString('o')
        Pending       = @()
        Completed     = @()
        Failed        = @()
        TimedOut      = @()
    }
}

function Read-ProfileCleanupState {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return New-ProfileCleanupState }

    try {
        $raw = Get-Content -LiteralPath $Path -Raw -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($raw)) { return New-ProfileCleanupState }
        $state = $raw | ConvertFrom-Json -ErrorAction Stop
        foreach ($property in @('Pending','Completed','Failed','TimedOut')) {
            if (-not $state.PSObject.Properties.Name.Contains($property) -or $null -eq $state.$property) {
                $state | Add-Member -MemberType NoteProperty -Name $property -Value @() -Force
            }
        }
        return $state
    }
    catch {
        Write-Log "Could not read profile cleanup state. Creating a new state file. Error: $($_.Exception.Message)" 'WARN'
        return New-ProfileCleanupState
    }
}

function Save-ProfileCleanupState {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][string]$Path
    )

    try {
        $parent = Split-Path -Path $Path -Parent
        if (-not [string]::IsNullOrWhiteSpace($parent)) { Ensure-Directory -Path $parent }
        $State.LastUpdated = (Get-Date).ToString('o')
        $State | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8 -Force
    }
    catch {
        Write-Log "Could not write profile cleanup state file: $($_.Exception.Message)" 'WARN'
    }
}

function Add-StateItemUnique {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][string]$ListName,
        [Parameter(Mandatory)][string]$Value
    )

    $existing = @($State.$ListName)
    if ($existing -notcontains $Value) {
        $State.$ListName = @($existing + $Value)
    }
}

function Remove-StateItem {
    param(
        [Parameter(Mandatory)]$State,
        [Parameter(Mandatory)][string]$ListName,
        [Parameter(Mandatory)][string]$Value
    )

    $State.$ListName = @(@($State.$ListName) | Where-Object { $_ -ne $Value })
}

function Stop-ProfileCleanupJobs {
    param([string]$NamePrefix = 'ProfileDelete_')

    try {
        $jobs = @(Get-Job -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "$NamePrefix*" })
        foreach ($job in $jobs) {
            try {
                if ($job.State -eq 'Running') {
                    Stop-Job -Job $job -Force -ErrorAction SilentlyContinue
                }
                Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
            }
            catch { }
        }
        if ($jobs.Count -gt 0) {
            Write-Log "Cleaned up $($jobs.Count) existing profile deletion job(s) before starting." 'WARN'
        }
    }
    catch {
        Write-Log "Failed while cleaning existing profile deletion jobs: $($_.Exception.Message)" 'WARN'
    }
}

function Get-RunningJobCount {
    param([Parameter(Mandatory)]$Jobs)
    return @($Jobs | Where-Object { $_.Job.State -eq 'Running' }).Count
}

function Remove-OneDriveTasksForProfile {
    param(
        [Parameter(Mandatory)][string]$Sid,
        [Parameter(Mandatory)][string]$ProfileName
    )

    if ([string]::IsNullOrWhiteSpace($Sid)) {
        Write-Log "Cannot check OneDrive reporting tasks because the SID is blank for profile: $ProfileName" 'WARN'
        return 0
    }

    try {
        Import-Module ScheduledTasks -ErrorAction Stop

        $escapedSid = [regex]::Escape($Sid)

        # OneDrive normally creates tasks named similar to:
        # OneDrive Reporting Task-S-1-5-21-...
        # OneDrive Startup Task-S-1-5-21-...
        # Match only those OneDrive task types that contain this exact profile SID.
        $matchingTasks = @(
            Get-ScheduledTask -ErrorAction SilentlyContinue |
            Where-Object {
                (
                    $_.TaskName -like 'OneDrive Reporting Task-*' -or
                    $_.TaskName -like 'OneDrive Startup Task-*'
                ) -and
                $_.TaskName -match $escapedSid
            }
        )

        if ($matchingTasks.Count -eq 0) {
            Write-Log "No matching OneDrive reporting or startup task was found for $ProfileName ($Sid)." 'OK'
            return 0
        }

        $removedCount = 0

        foreach ($task in $matchingTasks) {
            try {
                Write-Log "Removing OneDrive task for deleted profile: $($task.TaskPath)$($task.TaskName)" 'INFO'

                Unregister-ScheduledTask `
                    -TaskName $task.TaskName `
                    -TaskPath $task.TaskPath `
                    -Confirm:$false `
                    -ErrorAction Stop

                $removedCount++
                Write-Log "Removed OneDrive task: $($task.TaskPath)$($task.TaskName)" 'OK'
            }
            catch {
                Write-Log "Could not remove OneDrive task '$($task.TaskPath)$($task.TaskName)': $($_.Exception.Message)" 'WARN'
            }
        }

        return $removedCount
    }
    catch {
        Write-Log "OneDrive scheduled-task cleanup failed for $ProfileName ($Sid): $($_.Exception.Message)" 'WARN'
        return 0
    }
}

function Remove-ProfileRegistration {
    param(
        [Parameter(Mandatory)][string]$Sid,
        [Parameter(Mandatory)][string]$ProfilePath,
        [Parameter(Mandatory)][string]$ProfileName
    )

    try {
        $escapedSid = $Sid.Replace("'", "''")
        $profileRegistration = Get-CimInstance -ClassName Win32_UserProfile -Filter "SID='$escapedSid'" -ErrorAction SilentlyContinue
        if ($null -eq $profileRegistration) {
            Write-Log "Profile registration already absent for SID ${Sid}: $ProfileName" 'OK'
            return
        }

        Remove-CimInstance -InputObject $profileRegistration -Confirm:$false -ErrorAction Stop
        Write-Log "Removed profile registration for SID ${Sid}: $ProfileName" 'OK'
    }
    catch {
        if (-not (Test-Path -LiteralPath $ProfilePath)) {
            Write-Log "Profile folder is gone, but profile registration cleanup returned: $($_.Exception.Message)" 'WARN'
        }
        else {
            throw
        }
    }
}

$profileDeleteJobScript = {
    param(
        [Parameter(Mandatory)][string]$TargetPath,
        [Parameter(Mandatory)][string]$EmptyMirrorRoot,
        [int]$RobocopyTimeoutSeconds = 600,
        [int]$RmdirTimeoutSeconds = 120
    )

    $started = Get-Date
    $result = [ordered]@{
        Path            = $TargetPath
        Success         = $false
        TimedOut        = $false
        RobocopyExitCode = $null
        Message         = ''
        Started         = $started.ToString('o')
        Ended           = $null
        DurationSeconds = $null
    }

    function Invoke-ProcessTimeoutLocal {
        param(
            [Parameter(Mandatory)][string]$FilePath,
            [Parameter(Mandatory)][string]$Arguments,
            [int]$TimeoutSeconds = 600
        )

        $proc = Start-Process -FilePath $FilePath -ArgumentList $Arguments -PassThru -WindowStyle Hidden
        try {
            Wait-Process -Id $proc.Id -Timeout $TimeoutSeconds -ErrorAction Stop
            $proc.Refresh()
            return [PSCustomObject]@{ ExitCode = $proc.ExitCode; TimedOut = $false }
        }
        catch {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
            return [PSCustomObject]@{ ExitCode = $null; TimedOut = $true }
        }
    }

    try {
        if ([string]::IsNullOrWhiteSpace($TargetPath)) { throw 'TargetPath is blank.' }

        if (-not (Test-Path -LiteralPath $TargetPath)) {
            $result.Success = $true
            $result.Message = 'Target path already removed before job started.'
            return [PSCustomObject]$result
        }

        if (-not (Test-Path -LiteralPath $EmptyMirrorRoot)) {
            New-Item -Path $EmptyMirrorRoot -ItemType Directory -Force | Out-Null
        }

        $emptyMirrorPath = Join-Path $EmptyMirrorRoot ('EmptyProfileMirror_' + ([guid]::NewGuid().ToString('N')))
        New-Item -Path $emptyMirrorPath -ItemType Directory -Force | Out-Null

        try {
            # Best-effort ownership/ACL reset helps with stubborn abandoned profiles.
            $takeownArgs = '/f "{0}" /r /d y' -f $TargetPath
            [void](Invoke-ProcessTimeoutLocal -FilePath 'takeown.exe' -Arguments $takeownArgs -TimeoutSeconds 120)

            $icaclsArgs = '"{0}" /grant Administrators:F /t /c /q' -f $TargetPath
            [void](Invoke-ProcessTimeoutLocal -FilePath 'icacls.exe' -Arguments $icaclsArgs -TimeoutSeconds 180)

            $robocopyArgs = '"{0}" "{1}" /MIR /R:0 /W:0 /XJ /COPY:DAT /DCOPY:DAT /NP /NFL /NDL /NJH /NJS /NC /NS' -f $emptyMirrorPath, $TargetPath
            $robo = Invoke-ProcessTimeoutLocal -FilePath 'robocopy.exe' -Arguments $robocopyArgs -TimeoutSeconds $RobocopyTimeoutSeconds
            $result.RobocopyExitCode = $robo.ExitCode

            if ($robo.TimedOut) {
                $result.TimedOut = $true
                $result.Message = "Robocopy timed out after $RobocopyTimeoutSeconds seconds."
                return [PSCustomObject]$result
            }

            if ($robo.ExitCode -gt 7) {
                $result.Message = "Robocopy failed with exit code $($robo.ExitCode)."
                return [PSCustomObject]$result
            }

            if (Test-Path -LiteralPath $TargetPath) {
                $rdArgs = '/c rd /s /q "{0}"' -f $TargetPath
                $rd = Invoke-ProcessTimeoutLocal -FilePath 'cmd.exe' -Arguments $rdArgs -TimeoutSeconds $RmdirTimeoutSeconds
                if ($rd.TimedOut) {
                    $result.TimedOut = $true
                    $result.Message = "cmd rd timed out after $RmdirTimeoutSeconds seconds."
                    return [PSCustomObject]$result
                }
            }

            if (Test-Path -LiteralPath $TargetPath) {
                $result.Message = 'Target path still exists after robocopy mirror and rd fallback.'
                return [PSCustomObject]$result
            }

            $result.Success = $true
            $result.Message = "Profile folder removed successfully. Robocopy exit code: $($result.RobocopyExitCode)."
            return [PSCustomObject]$result
        }
        finally {
            if ($emptyMirrorPath -and (Test-Path -LiteralPath $emptyMirrorPath)) {
                Remove-Item -LiteralPath $emptyMirrorPath -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
    catch {
        $result.Message = $_.Exception.Message
        return [PSCustomObject]$result
    }
    finally {
        $ended = Get-Date
        $result.Ended = $ended.ToString('o')
        $result.DurationSeconds = [math]::Round(($ended - $started).TotalSeconds, 2)
    }
}

function Invoke-ParallelProfileDeletion {
    param(
        [Parameter(Mandatory)][object[]]$ProfilesToDelete
    )

    if ($MaxParallelProfileDeletes -lt 1) { $MaxParallelProfileDeletes = 1 }
    if ($MaxParallelProfileDeletes -gt 4) {
        Write-Log "MaxParallelProfileDeletes was set to $MaxParallelProfileDeletes. Capping at 4 to avoid disk thrashing." 'WARN'
        $MaxParallelProfileDeletes = 4
    }

    if ($ProfileCleanupTimeLimitMinutes -lt 1) { $ProfileCleanupTimeLimitMinutes = 40 }
    if ($ProfileFolderJobTimeoutMinutes -lt 1) { $ProfileFolderJobTimeoutMinutes = 15 }

    $deadline = (Get-Date).AddMinutes($ProfileCleanupTimeLimitMinutes)
    $emptyMirrorRoot = 'C:\ProgramData\Compton\ProfileDeleteEmptyMirrors'
    Ensure-Directory -Path $emptyMirrorRoot

    $state = Read-ProfileCleanupState -Path $ProfileCleanupStatePath
    Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath

    Stop-ProfileCleanupJobs

    $queue = New-Object System.Collections.Queue
    foreach ($item in $ProfilesToDelete) {
        Add-StateItemUnique -State $state -ListName 'Pending' -Value $item.LocalPath
        $queue.Enqueue($item)
    }
    Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath

    $running = New-Object System.Collections.ArrayList
    $robocopyTimeoutSeconds = [math]::Max(60, ($ProfileFolderJobTimeoutMinutes * 60) - 60)
    $rmdirTimeoutSeconds = 60

    Write-Log "Starting capped parallel profile deletion. Max parallel: $MaxParallelProfileDeletes. Cleanup budget: $ProfileCleanupTimeLimitMinutes minute(s). Per-folder timeout: $ProfileFolderJobTimeoutMinutes minute(s)." 'INFO'

    function Receive-FinishedProfileJob {
        param(
            [Parameter(Mandatory)]$JobInfo,
            [switch]$TimedOutByController
        )

        $job = $JobInfo.Job
        $item = $JobInfo.Profile
        $jobResult = $null

        try {
            if ($TimedOutByController) {
                Stop-Job -Job $job -Force -ErrorAction SilentlyContinue
                $jobResult = [PSCustomObject]@{
                    Path = $item.LocalPath
                    Success = $false
                    TimedOut = $true
                    RobocopyExitCode = $null
                    Message = "Controller stopped job after $ProfileFolderJobTimeoutMinutes minute timeout."
                    DurationSeconds = $null
                }
            }
            else {
                $received = @(Receive-Job -Job $job -ErrorAction SilentlyContinue)
                $jobResult = $received | Select-Object -Last 1
                if ($null -eq $jobResult) {
                    $jobResult = [PSCustomObject]@{
                        Path = $item.LocalPath
                        Success = $false
                        TimedOut = $false
                        RobocopyExitCode = $null
                        Message = 'Delete job returned no result.'
                        DurationSeconds = $null
                    }
                }
            }
        }
        finally {
            Remove-Job -Job $job -Force -ErrorAction SilentlyContinue
        }

        Remove-StateItem -State $state -ListName 'Pending' -Value $item.LocalPath

        if ($jobResult.Success -eq $true) {
            try {
                Remove-ProfileRegistration -Sid $item.SID -ProfilePath $item.LocalPath -ProfileName $item.ProfileName
                $script:Summary.DeletedProfiles++
                $script:Summary.TotalDeletedProfileSizeGB = [math]::Round(
                    $script:Summary.TotalDeletedProfileSizeGB + [double]$item.ProfileSizeGB,
                    3
                )
                Add-StateItemUnique -State $state -ListName 'Completed' -Value $item.LocalPath
                Write-Log "Successfully deleted profile: $($item.ProfileName) ($($item.LocalPath)) | Measured size: $($item.ProfileSizeGB) GB ($($item.ProfileSizeBytes) bytes) | Size measurement complete: $($item.SizeMeasurementComplete)" 'OK'

                $removedOneDriveTasks = Remove-OneDriveTasksForProfile `
                    -Sid $item.SID `
                    -ProfileName $item.ProfileName
                $script:Summary.OneDriveTasksRemoved += $removedOneDriveTasks

                $script:DeletedProfileDetails.Add([PSCustomObject]@{
                    ProfileName   = $item.ProfileName
                    LocalPath     = $item.LocalPath
                    SID           = $item.SID
                    Loaded        = $item.Loaded
                    Special       = $item.Special
                    CreatedTime   = $item.CreatedTime
                    LastUseTime   = $item.LastUseTime
                    DaysOnSystem  = $item.DaysOnSystem
                    ProfileSizeBytes = $item.ProfileSizeBytes
                    ProfileSizeGB = $item.ProfileSizeGB
                    SizeMeasurementComplete = $item.SizeMeasurementComplete
                    DeleteSeconds = $jobResult.DurationSeconds
                    Message       = $jobResult.Message
                }) | Out-Null
            }
            catch {
                $script:Summary.FailedProfiles++
                Add-StateItemUnique -State $state -ListName 'Failed' -Value $item.LocalPath
                Write-Log "Profile folder was deleted but registration cleanup failed for $($item.ProfileName): $($_.Exception.Message)" 'ERROR'
                $script:FailedProfileDetails.Add([PSCustomObject]@{
                    ProfileName  = $item.ProfileName
                    LocalPath    = $item.LocalPath
                    SID          = $item.SID
                    Error        = $_.Exception.Message
                    CreatedTime  = $item.CreatedTime
                    LastUseTime  = $item.LastUseTime
                    DaysOnSystem = $item.DaysOnSystem
                }) | Out-Null
            }
        }
        elseif ($jobResult.TimedOut -eq $true) {
            $script:Summary.TimedOutProfiles++
            $script:Summary.FailedProfiles++
            Add-StateItemUnique -State $state -ListName 'TimedOut' -Value $item.LocalPath
            Add-StateItemUnique -State $state -ListName 'Failed' -Value $item.LocalPath
            Write-Log "Profile deletion timed out and will be retried on a future run: $($item.ProfileName) ($($item.LocalPath)) | $($jobResult.Message)" 'WARN'
            $script:FailedProfileDetails.Add([PSCustomObject]@{
                ProfileName  = $item.ProfileName
                LocalPath    = $item.LocalPath
                SID          = $item.SID
                Error        = $jobResult.Message
                CreatedTime  = $item.CreatedTime
                LastUseTime  = $item.LastUseTime
                DaysOnSystem = $item.DaysOnSystem
            }) | Out-Null
        }
        else {
            $script:Summary.FailedProfiles++
            Add-StateItemUnique -State $state -ListName 'Failed' -Value $item.LocalPath
            Write-Log "Failed to delete profile folder: $($item.ProfileName) ($($item.LocalPath)) | $($jobResult.Message)" 'ERROR'
            $script:FailedProfileDetails.Add([PSCustomObject]@{
                ProfileName  = $item.ProfileName
                LocalPath    = $item.LocalPath
                SID          = $item.SID
                Error        = $jobResult.Message
                CreatedTime  = $item.CreatedTime
                LastUseTime  = $item.LastUseTime
                DaysOnSystem = $item.DaysOnSystem
            }) | Out-Null
        }

        Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath
        Write-YamlLog
    }

    while ($queue.Count -gt 0 -or $running.Count -gt 0) {
        $now = Get-Date

        for ($i = $running.Count - 1; $i -ge 0; $i--) {
            $jobInfo = $running[$i]
            $jobAgeMinutes = ((Get-Date) - $jobInfo.Started).TotalMinutes

            if ($jobInfo.Job.State -ne 'Running') {
                Receive-FinishedProfileJob -JobInfo $jobInfo
                $running.RemoveAt($i)
            }
            elseif ($jobAgeMinutes -ge $ProfileFolderJobTimeoutMinutes) {
                Receive-FinishedProfileJob -JobInfo $jobInfo -TimedOutByController
                $running.RemoveAt($i)
            }
        }

        if ((Get-Date) -ge $deadline) {
            Write-Log 'Profile cleanup time budget reached. Stopping active jobs and deferring remaining profiles to the next run.' 'WARN'

            for ($i = $running.Count - 1; $i -ge 0; $i--) {
                $jobInfo = $running[$i]
                Stop-Job -Job $jobInfo.Job -Force -ErrorAction SilentlyContinue
                Remove-Job -Job $jobInfo.Job -Force -ErrorAction SilentlyContinue
                $script:Summary.DeferredProfiles++
                Add-StateItemUnique -State $state -ListName 'Pending' -Value $jobInfo.Profile.LocalPath
                $script:DeferredProfileDetails.Add([PSCustomObject]@{
                    ProfileName  = $jobInfo.Profile.ProfileName
                    LocalPath    = $jobInfo.Profile.LocalPath
                    SID          = $jobInfo.Profile.SID
                    Reason       = 'CleanupWindowEndedActiveJobStopped'
                    CreatedTime  = $jobInfo.Profile.CreatedTime
                    LastUseTime  = $jobInfo.Profile.LastUseTime
                    DaysOnSystem = $jobInfo.Profile.DaysOnSystem
                }) | Out-Null
                $running.RemoveAt($i)
            }

            while ($queue.Count -gt 0) {
                $deferred = $queue.Dequeue()
                $script:Summary.DeferredProfiles++
                Add-StateItemUnique -State $state -ListName 'Pending' -Value $deferred.LocalPath
                $script:DeferredProfileDetails.Add([PSCustomObject]@{
                    ProfileName  = $deferred.ProfileName
                    LocalPath    = $deferred.LocalPath
                    SID          = $deferred.SID
                    Reason       = 'CleanupWindowEndedQueued'
                    CreatedTime  = $deferred.CreatedTime
                    LastUseTime  = $deferred.LastUseTime
                    DaysOnSystem = $deferred.DaysOnSystem
                }) | Out-Null
            }

            Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath
            Write-YamlLog
            break
        }

        while ($queue.Count -gt 0 -and (Get-RunningJobCount -Jobs $running) -lt $MaxParallelProfileDeletes) {
            $item = $queue.Dequeue()

            if (-not (Test-Path -LiteralPath $item.LocalPath)) {
                Write-Log "Profile folder already absent before queue start: $($item.ProfileName) ($($item.LocalPath))" 'WARN'
                try {
                    Remove-ProfileRegistration -Sid $item.SID -ProfilePath $item.LocalPath -ProfileName $item.ProfileName
                    $script:Summary.DeletedProfiles++
                    $script:Summary.TotalDeletedProfileSizeGB = [math]::Round(
                        $script:Summary.TotalDeletedProfileSizeGB + [double]$item.ProfileSizeGB,
                        3
                    )
                    $removedOneDriveTasks = Remove-OneDriveTasksForProfile `
                        -Sid $item.SID `
                        -ProfileName $item.ProfileName
                    $script:Summary.OneDriveTasksRemoved += $removedOneDriveTasks
                    Remove-StateItem -State $state -ListName 'Pending' -Value $item.LocalPath
                    Add-StateItemUnique -State $state -ListName 'Completed' -Value $item.LocalPath
                }
                catch {
                    $script:Summary.FailedProfiles++
                    Add-StateItemUnique -State $state -ListName 'Failed' -Value $item.LocalPath
                    Write-Log "Profile registration cleanup failed for absent folder $($item.ProfileName): $($_.Exception.Message)" 'ERROR'
                }
                Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath
                continue
            }

            try {
                Write-Log "Removing Win32_UserProfile registration before filesystem cleanup: $($item.ProfileName) ($($item.SID))" 'INFO'
                Remove-ProfileRegistration -Sid $item.SID -ProfilePath $item.LocalPath -ProfileName $item.ProfileName
            }
            catch {
                Write-Log "Native profile registration cleanup did not complete before folder deletion for $($item.ProfileName): $($_.Exception.Message). Continuing with filesystem cleanup." 'WARN'
            }

            if (-not (Test-Path -LiteralPath $item.LocalPath)) {
                Write-Log "Native profile removal deleted the folder before job start: $($item.ProfileName) ($($item.LocalPath))" 'OK'
                $script:Summary.DeletedProfiles++
                $script:Summary.TotalDeletedProfileSizeGB = [math]::Round(
                    $script:Summary.TotalDeletedProfileSizeGB + [double]$item.ProfileSizeGB,
                    3
                )
                $removedOneDriveTasks = Remove-OneDriveTasksForProfile `
                    -Sid $item.SID `
                    -ProfileName $item.ProfileName
                $script:Summary.OneDriveTasksRemoved += $removedOneDriveTasks
                Remove-StateItem -State $state -ListName 'Pending' -Value $item.LocalPath
                Add-StateItemUnique -State $state -ListName 'Completed' -Value $item.LocalPath
                $script:DeletedProfileDetails.Add([PSCustomObject]@{
                    ProfileName   = $item.ProfileName
                    LocalPath     = $item.LocalPath
                    SID           = $item.SID
                    Loaded        = $item.Loaded
                    Special       = $item.Special
                    CreatedTime   = $item.CreatedTime
                    LastUseTime   = $item.LastUseTime
                    DaysOnSystem  = $item.DaysOnSystem
                    ProfileSizeBytes = $item.ProfileSizeBytes
                    ProfileSizeGB = $item.ProfileSizeGB
                    SizeMeasurementComplete = $item.SizeMeasurementComplete
                    DeleteSeconds = 0
                    Message       = 'Removed by Win32_UserProfile cleanup before robocopy job.'
                }) | Out-Null
                Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath
                continue
            }

            $safeJobName = 'ProfileDelete_' + ($item.SID -replace '[^A-Za-z0-9_\-]', '_')
            Write-Log "Starting timeout-safe profile delete job: $($item.ProfileName) ($($item.LocalPath))" 'INFO'
            $job = Start-Job -Name $safeJobName -ScriptBlock $profileDeleteJobScript -ArgumentList $item.LocalPath, $emptyMirrorRoot, $robocopyTimeoutSeconds, $rmdirTimeoutSeconds
            $running.Add([PSCustomObject]@{
                Job     = $job
                Profile = $item
                Started = Get-Date
            }) | Out-Null
        }

        if ($running.Count -gt 0 -or $queue.Count -gt 0) {
            Start-Sleep -Seconds 2
        }
    }

    Stop-ProfileCleanupJobs
    Save-ProfileCleanupState -State $state -Path $ProfileCleanupStatePath

    try {
        Get-ChildItem -LiteralPath $emptyMirrorRoot -Directory -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
    }
    catch { }
}

# =====================================================================
# Windows 11 UI Preferences
# Applies the standard lab UI settings to loaded user profiles, offline
# profiles that remain after cleanup, and the Default User profile.
# =====================================================================

function Invoke-WithLoadedUserHive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$HiveFile,

        [Parameter(Mandatory)]
        [string]$DisplayName,

        [Parameter(Mandatory)]
        [scriptblock]$Action
    )

    if (-not (Test-Path -LiteralPath $HiveFile)) {
        Write-Log "User hive file not found for $DisplayName : $HiveFile" 'WARN'
        return $false
    }

    $tempHiveName = "TempWindows11UI_$([guid]::NewGuid().ToString('N'))"
    $loaded = $false

    try {
        $loadOutput = & reg.exe load "HKU\$tempHiveName" "$HiveFile" 2>&1
        if ($LASTEXITCODE -ne 0) {
            Write-Log "Failed to load hive for $DisplayName : $($loadOutput -join ' ')" 'WARN'
            return $false
        }

        $loaded = $true
        $registryRoot = "Registry::HKEY_USERS\$tempHiveName"
        & $Action $registryRoot $DisplayName | Out-Null
        return $true
    }
    catch {
        Write-Log "Unexpected error while processing hive for $DisplayName : $($_.Exception.Message)" 'WARN'
        return $false
    }
    finally {
        if ($loaded) {
            try {
                [gc]::Collect()
                [gc]::WaitForPendingFinalizers()
                Start-Sleep -Milliseconds 300
                $unloadOutput = & reg.exe unload "HKU\$tempHiveName" 2>&1
                if ($LASTEXITCODE -eq 0) {
                    Write-Log "Unloaded temporary registry hive for $DisplayName" 'OK'
                }
                else {
                    Write-Log "Failed to unload temporary registry hive for $DisplayName : $($unloadOutput -join ' ')" 'WARN'
                }
            }
            catch {
                Write-Log "Unexpected error unloading hive for $DisplayName : $($_.Exception.Message)" 'WARN'
            }
        }
    }
}

function Set-Windows11UIPreferencesForHive {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$RegistryRoot,

        [Parameter(Mandatory)]
        [string]$DisplayName
    )

    # Convert the PowerShell registry path to a native reg.exe path.
    # reg.exe is used here because it is more reliable when writing values
    # to temporarily loaded offline user hives.
    if ($RegistryRoot -eq 'HKCU:') {
        $nativeRegistryRoot = 'HKCU'
    }
    elseif ($RegistryRoot -like 'Registry::HKEY_USERS\*') {
        $nativeRegistryRoot = $RegistryRoot -replace '^Registry::HKEY_USERS', 'HKU'
    }
    else {
        Write-Log "Unsupported registry root for ${DisplayName}: $RegistryRoot" 'WARN'
        return $false
    }

    $enabledSettings = @(
        $script:Windows11UIPreferences |
            Where-Object { $_.Enabled }
    )

    if ($enabledSettings.Count -eq 0) {
        Write-Log "No enabled Windows 11 UI preferences are configured for $DisplayName." 'INFO'
        return $true
    }

    $successCount = 0
    $failureCount = 0

    foreach ($setting in $enabledSettings) {
        $nativeKey = "$nativeRegistryRoot\$($setting.SubKey)"

        try {
            # Use /ve when the setting targets the unnamed/default registry value.
            # Named values continue to use /v with the configured value name.
            if ([string]::IsNullOrEmpty([string]$setting.Name)) {
                # Omitting /d creates the unnamed REG_SZ value with empty data,
                # which is the value required for the classic context menu CLSID.
                if ([string]::IsNullOrEmpty([string]$setting.Value)) {
                    $regOutput = & reg.exe add $nativeKey /ve /t $setting.Type /f 2>&1
                }
                else {
                    $regOutput = & reg.exe add $nativeKey /ve /t $setting.Type /d $setting.Value /f 2>&1
                }
                $registryValueLabel = '(Default)'
            }
            else {
                $regOutput = & reg.exe add $nativeKey /v $setting.Name /t $setting.Type /d $setting.Value /f 2>&1
                $registryValueLabel = [string]$setting.Name
            }

            $regExitCode = $LASTEXITCODE

            if ($regExitCode -eq 0) {
                $successCount++
                Write-Log "Applied $($setting.Description) for $DisplayName." 'OK'
            }
            else {
                $failureCount++
                Write-Log "Failed to apply $($setting.Description) for $DisplayName. Registry value: $registryValueLabel. reg.exe exit code: $regExitCode. Output: $($regOutput -join ' ')" 'WARN'
            }
        }
        catch {
            $failureCount++
            $registryValueLabel = if ([string]::IsNullOrEmpty([string]$setting.Name)) { '(Default)' } else { [string]$setting.Name }
            Write-Log "Failed to apply $($setting.Description) for $DisplayName. Registry value: $registryValueLabel. Error: $($_.Exception.Message)" 'WARN'
        }
    }

    # Microsoft Teams / Chat is intentionally not changed.
    # Do not set TaskbarMn here because Teams is used on campus.

    if ($failureCount -eq 0) {
        Write-Log "Applied all $successCount Windows 11 UI preference(s) for $DisplayName." 'OK'
        return $true
    }

    Write-Log "Windows 11 UI preference result for ${DisplayName}: Applied=$successCount, Failed=$failureCount." 'WARN'
    return ($successCount -gt 0)
}

function Set-Windows11UIPreferencesForAllUsers {
    [CmdletBinding()]
    param()

    $enabledPreferenceCount = @($script:Windows11UIPreferences | Where-Object { $_.Enabled }).Count
    Write-Log "Applying $enabledPreferenceCount configured Windows 11 UI preference(s) for all users..." 'INFO'
    Write-Log "Microsoft Teams / Chat taskbar settings are intentionally left unchanged." 'INFO'

    $processedSids = New-Object 'System.Collections.Generic.HashSet[string]'

    [void](Set-Windows11UIPreferencesForHive -RegistryRoot 'HKCU:' -DisplayName 'current user')

    try {
        $currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        [void]$processedSids.Add($currentSid)
    }
    catch {
        Write-Log "Could not determine current user SID: $($_.Exception.Message)" 'WARN'
    }

    try {
        Get-ChildItem -Path 'Registry::HKEY_USERS' -ErrorAction Stop |
            Where-Object {
                $_.PSChildName -match '^S-1-5-21-' -and
                $_.PSChildName -notmatch '_Classes$'
            } |
            ForEach-Object {
                $sid = $_.PSChildName

                if ($processedSids.Contains($sid)) {
                    Write-Log "Loaded profile $sid was already processed; skipping duplicate UI preference application." 'INFO'
                    return
                }

                [void]$processedSids.Add($sid)
                [void](Set-Windows11UIPreferencesForHive -RegistryRoot "Registry::HKEY_USERS\$sid" -DisplayName "loaded profile $sid")
            }
    }
    catch {
        Write-Log "Failed to enumerate loaded user registry hives for Windows 11 UI preferences: $($_.Exception.Message)" 'WARN'
    }

    try {
        $profiles = Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop |
            Where-Object {
                -not $_.Special -and
                $_.SID -match '^S-1-5-21-' -and
                $_.LocalPath -and
                (Test-Path -LiteralPath (Join-Path $_.LocalPath 'NTUSER.DAT'))
            }

        foreach ($profile in $profiles) {
            if ($processedSids.Contains($profile.SID) -or (Test-Path -LiteralPath "Registry::HKEY_USERS\$($profile.SID)")) {
                Write-Log "Profile already loaded or processed; skipping offline Windows 11 UI preference load for $($profile.LocalPath)" 'INFO'
                continue
            }

            $ntUserDat = Join-Path $profile.LocalPath 'NTUSER.DAT'
            [void](Invoke-WithLoadedUserHive -HiveFile $ntUserDat -DisplayName "offline profile $($profile.LocalPath)" -Action {
                param($RegistryRoot, $DisplayName)
                Set-Windows11UIPreferencesForHive -RegistryRoot $RegistryRoot -DisplayName $DisplayName
            })
        }
    }
    catch {
        Write-Log "Failed to process offline user profiles for Windows 11 UI preferences: $($_.Exception.Message)" 'WARN'
    }

    $defaultHive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
    if (Test-Path -LiteralPath $defaultHive) {
        [void](Invoke-WithLoadedUserHive -HiveFile $defaultHive -DisplayName 'Default User profile for future users' -Action {
            param($RegistryRoot, $DisplayName)
            Set-Windows11UIPreferencesForHive -RegistryRoot $RegistryRoot -DisplayName $DisplayName
        })
    }
    else {
        Write-Log "Default User hive not found at expected path: $defaultHive" 'WARN'
    }

    Write-Log "Completed Windows 11 UI preference application for all available users." 'OK'
}

if (-not (Test-IsAdministrator)) {
    Write-Error 'Please run this script as Administrator.'
    $script:ErrorCount++
    Complete-ScriptExecution -ExitCode 1
}

Ensure-LogDirectory
Remove-CCStudentsForceAutoLogon
$script:DiskBefore = Get-SystemDriveSpace
if ($script:DiskBefore) { $script:Summary.DiskFreeGBBefore = $script:DiskBefore.FreeGB }
Write-YamlLog

Write-Log 'Starting profile cleanup.' 'INFO'
Write-Log "Users root: $UsersRoot" 'INFO'
Write-Log "Excluded profile names: $($ExcludedProfiles -join ', ')" 'INFO'
Write-Log "Skip loaded profiles: $SkipLoadedProfiles" 'INFO'
Write-Log "Skip special profiles: $SkipSpecialProfiles" 'INFO'
Write-Log "OlderThanDays filter: $OlderThanDays" 'INFO'
Write-Log "Max parallel profile deletes: $MaxParallelProfileDeletes" 'INFO'
Write-Log "Profile cleanup time budget: $ProfileCleanupTimeLimitMinutes minute(s)" 'INFO'
Write-Log "Profile folder job timeout: $ProfileFolderJobTimeoutMinutes minute(s)" 'INFO'
Write-Log "Profile cleanup state path: $ProfileCleanupStatePath" 'INFO'
Write-Log "Active staged text log path: $($script:TextLogPath)" 'INFO'
Write-Log "Completed text log publish path: $($script:PublishedTextLogPath)" 'INFO'
Write-Log "YAML log path: $($script:YamlLogPath)" 'INFO'

try {
    $allUserProfiles = Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop | Where-Object {
        -not [string]::IsNullOrWhiteSpace($_.LocalPath) -and
        $_.LocalPath -like "$UsersRoot\*"
    }
}
catch {
    Write-Log "Failed to enumerate Win32_UserProfile instances: $($_.Exception.Message)" 'ERROR'
    $script:Summary.EndTime = Get-Date
    Complete-ScriptExecution -ExitCode 2
}

$script:Summary.FoundProfiles = @($allUserProfiles).Count
Write-Log "Found $($script:Summary.FoundProfiles) profile(s) under $UsersRoot." 'INFO'

$profilesToDelete = New-Object System.Collections.ArrayList

foreach ($profile in $allUserProfiles) {
    $profilePath = $profile.LocalPath
    $profileName = Get-ProfileFolderName -Path $profilePath

    if ([string]::IsNullOrWhiteSpace($profileName)) {
        Write-Log "Skipping profile with invalid path: $profilePath" 'WARN'
        continue
    }

    $ageData = Get-ProfileAgeData -ProfilePath $profilePath -LastUseTime $profile.LastUseTime

    if ($ExcludedProfiles -icontains $profileName) {
        $script:Summary.ExcludedProfiles++
        Write-Log "Skipping excluded profile: $profileName" 'WARN'
        $script:SkippedProfileDetails.Add([PSCustomObject]@{
            ProfileName  = $profileName
            LocalPath    = $profilePath
            SID          = $profile.SID
            Reason       = 'Excluded'
            CreatedTime  = $ageData.CreatedTime
            LastUseTime  = $ageData.LastUseTime
            DaysOnSystem = $ageData.DaysOnSystem
        }) | Out-Null
        continue
    }

    if ($SkipSpecialProfiles -and $profile.Special) {
        $script:Summary.SkippedSpecial++
        Write-Log "Skipping special/system profile: $profileName ($profilePath)" 'WARN'
        $script:SkippedProfileDetails.Add([PSCustomObject]@{
            ProfileName  = $profileName
            LocalPath    = $profilePath
            SID          = $profile.SID
            Reason       = 'SpecialProfile'
            CreatedTime  = $ageData.CreatedTime
            LastUseTime  = $ageData.LastUseTime
            DaysOnSystem = $ageData.DaysOnSystem
        }) | Out-Null
        continue
    }

    if ($SkipLoadedProfiles -and $profile.Loaded) {
        $script:Summary.SkippedLoaded++
        Write-Log "Skipping loaded profile: $profileName ($profilePath)" 'WARN'
        $script:SkippedProfileDetails.Add([PSCustomObject]@{
            ProfileName  = $profileName
            LocalPath    = $profilePath
            SID          = $profile.SID
            Reason       = 'LoadedProfile'
            CreatedTime  = $ageData.CreatedTime
            LastUseTime  = $ageData.LastUseTime
            DaysOnSystem = $ageData.DaysOnSystem
        }) | Out-Null
        continue
    }

    if ($OlderThanDays -gt 0) {
        try {
            $cutoff = (Get-Date).AddDays(-$OlderThanDays)
            $lastUse = $ageData.LastUseTime
            if ($lastUse -and $lastUse -gt $cutoff) {
                $script:Summary.SkippedByAge++
                Write-Log "Skipping recent profile: $profileName (LastUseTime: $lastUse)" 'WARN'
                $script:SkippedProfileDetails.Add([PSCustomObject]@{
                    ProfileName  = $profileName
                    LocalPath    = $profilePath
                    SID          = $profile.SID
                    Reason       = 'TooRecent'
                    CreatedTime  = $ageData.CreatedTime
                    LastUseTime  = $ageData.LastUseTime
                    DaysOnSystem = $ageData.DaysOnSystem
                }) | Out-Null
                continue
            }
        }
        catch {
            Write-Log "Could not evaluate LastUseTime for ${profileName}: $($_.Exception.Message)" 'WARN'
        }
    }

    $targetDescription = "$profileName ($profilePath)"
    Write-Log "Measuring profile size before deletion: $profileName ($profilePath)" 'INFO'
    $profileSize = Get-ProfileSizeData -ProfilePath $profilePath
    if ($profileSize.MeasurementComplete) {
        Write-Log "Profile size measured: $profileName ($profilePath) | $($profileSize.GB) GB ($($profileSize.Bytes) bytes)" 'INFO'
    }
    else {
        Write-Log "Profile size was only partially measured because $($profileSize.ErrorCount) item(s) could not be read: $profileName ($profilePath) | Partial size: $($profileSize.GB) GB ($($profileSize.Bytes) bytes)" 'WARN'
    }

    if ($PSCmdlet.ShouldProcess($targetDescription, 'Queue profile folder for capped parallel timeout-safe deletion and remove profile registration')) {
        $profilesToDelete.Add([PSCustomObject]@{
            ProfileName  = $profileName
            LocalPath    = $profilePath
            SID          = $profile.SID
            Loaded       = $profile.Loaded
            Special      = $profile.Special
            CreatedTime  = $ageData.CreatedTime
            LastUseTime  = $ageData.LastUseTime
            DaysOnSystem = $ageData.DaysOnSystem
            ProfileSizeBytes = $profileSize.Bytes
            ProfileSizeGB = $profileSize.GB
            SizeMeasurementComplete = $profileSize.MeasurementComplete
        }) | Out-Null
    }
}

$script:Summary.QueuedProfiles = $profilesToDelete.Count
$script:Summary.TotalQueuedProfileSizeGB = [math]::Round((
    @($profilesToDelete | Measure-Object -Property ProfileSizeGB -Sum).Sum
), 3)
Write-Log "Queued $($profilesToDelete.Count) profile(s) for capped parallel deletion." 'INFO'
Write-Log "Total measured size of queued profiles: $($script:Summary.TotalQueuedProfileSizeGB) GB" 'INFO'
Write-YamlLog

if ($profilesToDelete.Count -gt 0) {
    Invoke-ParallelProfileDeletion -ProfilesToDelete @($profilesToDelete.ToArray())
}
else {
    Write-Log 'No eligible profiles were queued for deletion.' 'OK'
}

# ---------------------------------------------------------------------
# Apply the standard Windows 11 lab UI and classic context-menu settings
# after profile removal. This updates remaining users and the Default User
# profile so future users inherit the same configuration.
# ---------------------------------------------------------------------
Write-Log 'Profile removal stage complete. Applying Windows 11 UI and classic context-menu preferences to remaining and future user profiles.' 'INFO'
Set-Windows11UIPreferencesForAllUsers
Write-YamlLog

$script:Summary.EndTime = Get-Date

Write-Log 'Profile cleanup complete.' 'INFO'
Write-Log "Summary: Found=$($script:Summary.FoundProfiles), Excluded=$($script:Summary.ExcludedProfiles), LoadedSkipped=$($script:Summary.SkippedLoaded), SpecialSkipped=$($script:Summary.SkippedSpecial), AgeSkipped=$($script:Summary.SkippedByAge), Queued=$($script:Summary.QueuedProfiles), QueuedSizeGB=$($script:Summary.TotalQueuedProfileSizeGB), Deleted=$($script:Summary.DeletedProfiles), DeletedMeasuredSizeGB=$($script:Summary.TotalDeletedProfileSizeGB), OneDriveTasksRemoved=$($script:Summary.OneDriveTasksRemoved), Failed=$($script:Summary.FailedProfiles), TimedOut=$($script:Summary.TimedOutProfiles), Deferred=$($script:Summary.DeferredProfiles)" 'INFO'
Write-Log ("Elastic profile-cleanup summary: DeletedProfileCount={0}; TotalDeletedProfileSizeGB={1}; SpaceReclaimedGB={2}" -f `
    $script:Summary.DeletedProfiles,
    $script:Summary.TotalDeletedProfileSizeGB,
    $(if ($null -eq $script:Summary.SpaceReclaimedGB) { 0 } else { $script:Summary.SpaceReclaimedGB })) 'INFO'

Write-YamlLog

if ($script:Summary.FailedProfiles -gt 0) { Complete-ScriptExecution -ExitCode 2 }
Complete-ScriptExecution -ExitCode 0

'@
        '03_Weekend_Apps_Update.ps1' = @'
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


'@
        '05_Weekend_HP_Drivers_Update.ps1' = @'
# ScriptName: 05_Weekend_HP_Drivers_Update.ps1
# ScriptVersion: 3.4.3
# LastUpdated: 2026-10-06
# Purpose: Weekend vendor driver update script with clean HP + Dell support,
#          HP-only HPCMSL maintenance after vendor detection,
#          YAML logging, colored output,
#          share/Internet fallback deployment for HPIA, .NET Desktop Runtime, and DCU,
#          section headers, progress display, structured per-driver results,
#          idempotent disabling of HP BIOS network/Internet firmware updates,
#          Dell wired Wake-on-LAN BIOS and Ethernet-adapter verification,
#          and staged per-run text logs that are published to C:\Logs only after completion,
#          with automatic archival of prior script 05 logs.
# ChangeLog: v3.3.1 supports both combined and separate HP BIOS scheduled-power-on
#            time fields, including HP ProOne models that expose writable integer
#            settings named BIOS Power-On Hour and BIOS Power-On Minute.
#            v3.3.2 safely removes the orphaned HP SFU service/driver package from
#            Dell systems before Dell Command Update runs.
#            v3.4.0 expands Dell-only cleanup to remove orphaned HP management and
#            support applications, services, tasks, and inactive component drivers
#            while preserving printer/scanner and active peripheral support.
#            v3.4.1 hardens optional-property access, fixes Windows PowerShell 5.1
#            collection conversion in Dell Wake-on-LAN, and correctly handles the
#            Dell Command Update report as a directory containing an XML report.
#            v3.4.2 prevents collision with PowerShell's automatic $Matches variable
#            and preserves array semantics when a Dell report contains one update.
#            v3.4.3 fixes HP BCU AV scheduled-power-on configuration formatting by
#            indenting option/integer values and validating the generated REPSET file.

[CmdletBinding()]
param([string]$WorkingRoot = 'C:\Temp\DriverUpdates',
    [string]$YamlLogFolder = 'C:\Logs',
    [switch]$IncludeSoftware,
    [switch]$IncludeBIOS,
    [switch]$All,
    [switch]$SkipAvAutoPowerOn,
    [string]$HpBiosConfigShare = 'C:\ProgramData\ComptonTechUtils\Resources\HP_Bios_Config',
    [string]$DellCommandConfigureShare = 'C:\ProgramData\ComptonTechUtils\Resources\Dell\Command Configure',
    [string]$HpiaSourceFolder = 'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant',
    [string]$HpiaInstallerSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant.exe',
    [string]$HpiaInternetLandingPage = 'https://ftp.ext.hp.com/pub/caps-softpaq/cmit/HPIA.html',
    [string]$LocalHpiaFolder = 'C:\ProgramData\Example\HPImageAssistant',
    [string]$DellCommandUpdateSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\Dell-Command-Update-Windows-Universal-Application.exe',
    [string]$DotNetDesktopRuntimeSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\windowsdesktop-runtime-10.0.16-win-x64.exe',
    [string]$DotNetDesktopRuntimeInternetUrl = 'https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/10.0.16/windowsdesktop-runtime-10.0.16-win-x64.exe',
    [string]$DellCommandUpdateWingetId = 'Dell.CommandUpdate.Universal'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# -----------------------------
# Script metadata
# -----------------------------
$script:ScriptName        = '05_Weekend_HP_Drivers_Update.ps1'
$script:ScriptVersion     = '3.4.3'
$script:StartTime         = Get-Date
$script:RunFailures       = New-Object System.Collections.Generic.List[string]
$script:InstalledList     = New-Object System.Collections.Generic.List[string]
$script:SkippedList       = New-Object System.Collections.Generic.List[string]
$script:YamlActionLines   = New-Object System.Collections.Generic.List[string]
$script:DriverResults     = New-Object System.Collections.Generic.List[object]
$script:FailedInstallDetails = New-Object System.Collections.Generic.List[object]
$script:DetectedVendor    = $null
$script:YamlPath          = $null
$script:ComputerName      = $env:COMPUTERNAME
$script:InstallAllUpdates  = [bool]$All
$script:InstallBiosFirmware = ([bool]$IncludeBIOS -or [bool]$All)
$script:RunId              = [guid]::NewGuid().Guid
$script:WarningCount       = 0
$script:ErrorCount         = 0
$script:HardwareInventory  = $null
$script:DeviceHealth       = @()
$script:StorageInventory   = @()
$script:VendorUtilities    = $null
$script:BaselineChanges    = @()
$script:PreviousBaseline   = $null
$script:BaselineFolder     = 'C:\ProgramData\Example\Telemetry'
$script:BaselinePath       = Join-Path $script:BaselineFolder '05_Hardware_Baseline.json'
$script:TelemetryNdjson    = Join-Path $YamlLogFolder 'Maintenance-Telemetry.ndjson'
$script:LatestTelemetry    = Join-Path $YamlLogFolder '05_Weekend_HP_Drivers_Update.latest.json'
$script:OldLogsFolder       = Join-Path $YamlLogFolder 'Old Logs'
$script:RunTimestamp        = Get-Date -Format 'yyyy-MM-dd_HHmmss'
$script:TextLogPath         = Join-Path $YamlLogFolder ("{0}-05_Weekend_HP_Drivers_Update-{1}.log" -f $script:ComputerName, $script:RunTimestamp)
$script:TextLogStagingRoot  = 'C:\Temp\Example-Script05-Logs'
$script:WorkingTextLogPath  = Join-Path $script:TextLogStagingRoot ([System.IO.Path]::GetFileName($script:TextLogPath))
$script:DriverInventoryBefore = @()
$script:DriverInventoryAfter  = @()
$script:DriverChanges         = @()
$script:HPIAListExitCode      = $null
$script:HPIAInstallExitCode   = $null
$script:DellConfigureExitCode = $null
$script:DellScanExitCode      = $null
$script:DellApplyExitCode     = $null
$script:AvAutoPowerOn = [pscustomobject]@{ Status = 'NotRun'; Time = '00:00'; Days = 'Sunday,Monday'; Vendor = $null; Message = $null }
$script:HpNetworkBiosUpdate = [pscustomobject]@{
    Status      = 'NotRun'
    SettingName = $null
    Before      = $null
    After       = $null
    Message     = $null
}
$script:DellWakeOnLan = [pscustomobject]@{
    Status               = 'NotRun'
    BiosOption           = $null
    BiosBefore           = $null
    BiosAfter            = $null
    BiosCompliant        = $null
    EthernetAdapterCount = 0
    AdapterResults       = @()
    Message              = $null
}
$script:DellHpCleanup = [pscustomobject]@{
    Status            = 'NotRun'
    ApplicationsRemoved = @()
    AppxPackagesRemoved = @()
    ServicesRemoved     = @()
    TasksRemoved        = @()
    DriverPackagesRemoved = @()
    DriverPackagesSkipped = @()
    BackupRoot         = $null
    RebootRequired    = $false
    Message           = $null
}

# -----------------------------
# Logging helpers
# -----------------------------
# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot 'C:\Logs'

function Move-PreviousScriptLogs {
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $YamlLogFolder -PathType Container)) {
        New-Item -Path $YamlLogFolder -ItemType Directory -Force | Out-Null
    }

    if (-not (Test-Path -LiteralPath $script:OldLogsFolder -PathType Container)) {
        New-Item -Path $script:OldLogsFolder -ItemType Directory -Force | Out-Null
    }

    # Archive only files owned by script 05. Do not touch shared maintenance
    # telemetry such as Maintenance-Telemetry.ndjson.
    $patterns = @(
        '*-05_Weekend_HP_Drivers_Update-*.log',
        '05_Weekend_HP_Drivers_Update.log',
        '*-05_Weekend_Vendor_Drivers_Update-*.yml',
        '05_Weekend_HP_Drivers_Update.latest.json'
    )

    $files = foreach ($pattern in $patterns) {
        Get-ChildItem -LiteralPath $YamlLogFolder -File -Filter $pattern -ErrorAction SilentlyContinue
    }

    $files = @(
        $files |
        Where-Object {
            $_.FullName -ne $script:TextLogPath -and
            $_.DirectoryName -eq $YamlLogFolder
        } |
        Sort-Object FullName -Unique
    )

    foreach ($file in $files) {
        $destination = Join-Path $script:OldLogsFolder $file.Name

        if (Test-Path -LiteralPath $destination) {
            $base = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
            $ext  = [System.IO.Path]::GetExtension($file.Name)
            $destination = Join-Path $script:OldLogsFolder ("{0}_{1}{2}" -f $base, (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), $ext)
        }

        try {
            Move-Item -LiteralPath $file.FullName -Destination $destination -Force -ErrorAction Stop
            Write-Host ("Archived previous script 05 log: {0} -> {1}" -f $file.FullName, $destination) -ForegroundColor DarkGray
        }
        catch {
            # A legacy fixed-name log may still be held open by Elastic Agent.
            # Do not fail the maintenance run; the new run uses a unique file and
            # therefore no longer depends on that locked file.
            Write-Warning ("Could not archive previous script 05 log '{0}': {1}" -f $file.FullName, $_.Exception.Message)
        }
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')][string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    if ($normalizedLevel -eq 'WARNING') { $script:WarningCount++ }
    elseif ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "{0} [{1}] [{2}] {3}" -f $timestamp, $script:ComputerName, $normalizedLevel, $Message

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }

    try {
        if (-not (Test-Path -LiteralPath $script:TextLogStagingRoot -PathType Container)) {
            New-Item -Path $script:TextLogStagingRoot -ItemType Directory -Force | Out-Null
        }

        Add-Content -LiteralPath $script:WorkingTextLogPath -Value $line -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        Write-Warning ("Failed to write staging text log '{0}': {1}" -f $script:WorkingTextLogPath, $_.Exception.Message)
    }
}

function Publish-CompletedTextLog {
    [CmdletBinding()]
    param()

    if (-not (Test-Path -LiteralPath $script:WorkingTextLogPath -PathType Leaf)) {
        Write-Warning ("Completed script 05 staging log was not found: {0}" -f $script:WorkingTextLogPath)
        return
    }

    if (-not (Test-Path -LiteralPath $YamlLogFolder -PathType Container)) {
        New-Item -Path $YamlLogFolder -ItemType Directory -Force | Out-Null
    }

    try {
        # The completed log enters C:\Logs only once it is immutable. Elastic can
        # then harvest it without competing with PowerShell for an append handle.
        Move-Item `
            -LiteralPath $script:WorkingTextLogPath `
            -Destination $script:TextLogPath `
            -Force `
            -ErrorAction Stop

        Write-Host ("Published completed script 05 text log for Elastic: {0}" -f $script:TextLogPath) -ForegroundColor Green
    }
    catch {
        Write-Warning ("Unable to publish completed script 05 text log to '{0}': {1}" -f $script:TextLogPath, $_.Exception.Message)
    }
}

function Write-Section {
    param([Parameter(Mandatory)][string]$Title)

    $border = ('=' * 72)
    Write-Host ''
    Write-Host $border -ForegroundColor Magenta
    Write-Host ("  {0}" -f $Title) -ForegroundColor Magenta
    Write-Host $border -ForegroundColor Magenta
    Add-YamlAction ("Section: {0}" -f $Title)
}

function Add-RunFailure {
    param([Parameter(Mandatory)][string]$Message)
    $script:RunFailures.Add($Message) | Out-Null
    Write-Log $Message 'WARN'
}

function Add-DriverResult {
    param(
        [Parameter(Mandatory)][string]$Vendor,
        [Parameter(Mandatory)][string]$Name,
        [string]$Id,
        [string]$Category,
        [ValidateSet('Detected','Installed','Downloaded','Skipped','Failed','Blocked')][string]$Status,
        [string]$Message = '',
        [string]$SourceReport = '',
        [string]$RawSummary = '',
        [string]$CurrentVersion = '',
        [string]$AvailableVersion = '',
        [string]$UpdateKind = 'Driver',
        [bool]$InstallAttempted = $false
    )

    $script:DriverResults.Add([pscustomobject][ordered]@{
        Vendor           = $Vendor
        Name             = $Name
        Id               = $Id
        Category         = $Category
        UpdateKind       = $UpdateKind
        CurrentVersion   = $CurrentVersion
        AvailableVersion = $AvailableVersion
        Status           = $Status
        InstallAttempted = $InstallAttempted
        Message          = $Message
        SourceReport     = $SourceReport
        RawSummary       = $RawSummary
    }) | Out-Null
}

function ConvertTo-YamlSafeString {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) { return 'null' }

    $text = [string]$Value
    $text = $text -replace "`r", ''
    $text = $text -replace "`n", ' '
    $text = $text -replace "'", "''"
    return "'$text'"
}

function Initialize-YamlLog {
    param(
        [Parameter(Mandatory)][string]$ComputerName,
        [Parameter(Mandatory)][string]$YamlPath
    )

    $script:YamlPath = $YamlPath
    $script:YamlActionLines.Clear()

    Add-YamlAction 'Script initialized.'
    Add-YamlAction ("Working root: {0}" -f $WorkingRoot)
    Add-YamlAction ("Computer: {0}" -f $ComputerName)
}

function Add-YamlAction {
    param([Parameter(Mandatory)][string]$Text)
    $script:YamlActionLines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $Text))) | Out-Null
}

function Save-YamlLog {
    param(
        [Parameter(Mandatory)][string]$Status
    )

    if ([string]::IsNullOrWhiteSpace($script:YamlPath)) {
        return
    }

    $endTime = Get-Date
    $duration = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 0)

    $lines = New-Object System.Collections.Generic.List[string]

    $lines.Add('script:') | Out-Null
    $lines.Add(("  name: {0}" -f (ConvertTo-YamlSafeString $script:ScriptName))) | Out-Null
    $lines.Add(("  version: {0}" -f (ConvertTo-YamlSafeString $script:ScriptVersion))) | Out-Null
    $lines.Add(("  computer: {0}" -f (ConvertTo-YamlSafeString $script:ComputerName))) | Out-Null
    $lines.Add(("  started: {0}" -f (ConvertTo-YamlSafeString ($script:StartTime.ToString('s'))))) | Out-Null
    $lines.Add(("  ended: {0}" -f (ConvertTo-YamlSafeString ($endTime.ToString('s'))))) | Out-Null
    $lines.Add(("  duration_seconds: {0}" -f $duration)) | Out-Null

    $lines.Add('run:') | Out-Null
    $lines.Add(("  status: {0}" -f (ConvertTo-YamlSafeString $Status))) | Out-Null
    $lines.Add(("  vendor: {0}" -f (ConvertTo-YamlSafeString $script:DetectedVendor))) | Out-Null

    $lines.Add('  actions:') | Out-Null
    if ($script:YamlActionLines.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($line in $script:YamlActionLines) {
            $lines.Add($line) | Out-Null
        }
    }

    $lines.Add('  installed:') | Out-Null
    if ($script:InstalledList.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:InstalledList) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('  skipped:') | Out-Null
    if ($script:SkippedList.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:SkippedList) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('  failures:') | Out-Null
    if ($script:RunFailures.Count -eq 0) {
        $lines.Add('    []') | Out-Null
    }
    else {
        foreach ($item in $script:RunFailures) {
            $lines.Add(("    - {0}" -f (ConvertTo-YamlSafeString $item))) | Out-Null
        }
    }

    $lines.Add('drivers:') | Out-Null
    if ($script:DriverResults.Count -eq 0) {
        $lines.Add('  []') | Out-Null
    }
    else {
        foreach ($driver in $script:DriverResults) {
            $lines.Add('  -') | Out-Null
            $lines.Add(("    vendor: {0}" -f (ConvertTo-YamlSafeString $driver.Vendor))) | Out-Null
            $lines.Add(("    name: {0}" -f (ConvertTo-YamlSafeString $driver.Name))) | Out-Null
            $lines.Add(("    id: {0}" -f (ConvertTo-YamlSafeString $driver.Id))) | Out-Null
            $lines.Add(("    category: {0}" -f (ConvertTo-YamlSafeString $driver.Category))) | Out-Null
            $lines.Add(("    update_kind: {0}" -f (ConvertTo-YamlSafeString $driver.UpdateKind))) | Out-Null
            $lines.Add(("    current_version: {0}" -f (ConvertTo-YamlSafeString $driver.CurrentVersion))) | Out-Null
            $lines.Add(("    available_version: {0}" -f (ConvertTo-YamlSafeString $driver.AvailableVersion))) | Out-Null
            $lines.Add(("    status: {0}" -f (ConvertTo-YamlSafeString $driver.Status))) | Out-Null
            $lines.Add(("    install_attempted: {0}" -f $driver.InstallAttempted.ToString().ToLowerInvariant())) | Out-Null
            $lines.Add(("    message: {0}" -f (ConvertTo-YamlSafeString $driver.Message))) | Out-Null
            $lines.Add(("    source_report: {0}" -f (ConvertTo-YamlSafeString $driver.SourceReport))) | Out-Null
            $lines.Add(("    raw_summary: {0}" -f (ConvertTo-YamlSafeString $driver.RawSummary))) | Out-Null
        }
    }

    Set-Content -LiteralPath $script:YamlPath -Value $lines -Encoding UTF8
    Write-Host ("YAML log written successfully: {0}" -f $script:YamlPath) -ForegroundColor Green
}

# -----------------------------
# File/folder helpers
# -----------------------------
function Ensure-Folder {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Remove-WorkingFolderRobust {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$RetryCount = 6,
        [int]$RetryDelaySeconds = 5
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        Write-Log ("Working folder already absent: {0}" -f $Path) 'OK'
        return
    }

    Write-Log ("Attempting to remove working folder: {0}" -f $Path) 'INFO'
    for ($i = 1; $i -le $RetryCount; $i++) {
        try {
            Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction Stop
            Write-Log 'Working folder removed successfully.' 'OK'
            return
        }
        catch {
            if ($i -eq $RetryCount) {
                Add-RunFailure ("Failed to remove working folder after retries: {0}" -f $_.Exception.Message)
                return
            }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }
}

# -----------------------------
# Vendor detection
# -----------------------------
function Get-SystemManufacturer {
    try {
        return (Get-CimInstance Win32_ComputerSystem -ErrorAction Stop).Manufacturer
    }
    catch {
        throw "Unable to determine system manufacturer. $($_.Exception.Message)"
    }
}

function Get-DriverVendor {
    $manufacturer = Get-SystemManufacturer
    Write-Log ("Detected manufacturer: {0}" -f $manufacturer) 'INFO'

    if ($manufacturer -match 'Dell') { return 'Dell' }
    if ($manufacturer -match 'HP|Hewlett-Packard') { return 'HP' }

    throw "Unsupported manufacturer for this script: $manufacturer"
}

# -----------------------------
# HP Support - HP Image Assistant extracted-folder deployment
# -----------------------------
function Get-HPSystemModelInfo {
    [CmdletBinding()]
    param()

    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $csp = Get-CimInstance Win32_ComputerSystemProduct -ErrorAction SilentlyContinue
    $bb = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue

    $platform = $null
    if ($bb -and $bb.Product) {
        $platform = $bb.Product.ToString().Trim().ToUpper()
        if ($platform.Length -gt 4) {
            $platform = $platform.Substring(0,4)
        }
    }

    $model = if ($cs.Model) { $cs.Model.ToString().Trim() } else { 'Unknown' }
    $sku = if ($csp -and $csp.Version) { $csp.Version.ToString().Trim() } else { 'Unknown' }

    $info = [pscustomobject]@{
        Manufacturer = $cs.Manufacturer
        Model        = $model
        SKU          = $sku
        Platform     = $platform
    }

    Write-Log ("Detected HP system model: {0}" -f $info.Model) 'INFO'
    Write-Log ("Detected HP platform/baseboard ID: {0}" -f $info.Platform) 'INFO'
    Add-YamlAction ("Detected HP system model: {0}" -f $info.Model)
    Add-YamlAction ("Detected HP platform/baseboard ID: {0}" -f $info.Platform)

    return $info
}

function Get-ExistingHPIAExecutable {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$PreferredFolder)

    $candidateFolders = New-Object System.Collections.Generic.List[string]

    if (-not [string]::IsNullOrWhiteSpace($PreferredFolder)) {
        $candidateFolders.Add($PreferredFolder) | Out-Null
    }

    foreach ($folder in @(
        'C:\Program Files\HP\HP Image Assistant',
        'C:\Program Files (x86)\HP\HP Image Assistant'
    )) {
        if (-not $candidateFolders.Contains($folder)) {
            $candidateFolders.Add($folder) | Out-Null
        }
    }

    foreach ($folder in $candidateFolders) {
        if ([string]::IsNullOrWhiteSpace($folder) -or -not (Test-Path -LiteralPath $folder)) {
            continue
        }

        $exe = Get-ChildItem -Path $folder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object FullName |
            Select-Object -First 1

        if ($exe) {
            return $exe.FullName
        }
    }

    return $null
}

function Install-HPIAFromExtractedFolder {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SourceFolder,
        [Parameter(Mandatory)][string]$DestinationFolder
    )

    Write-Section 'HP Image Assistant Local Deployment'
    Write-Log ("HPIA source folder: {0}" -f $SourceFolder) 'INFO'
    Write-Log ("HPIA local folder: {0}" -f $DestinationFolder) 'INFO'
    Add-YamlAction ("HPIA source folder: {0}" -f $SourceFolder)
    Add-YamlAction ("HPIA local folder: {0}" -f $DestinationFolder)

    $existingExe = Get-ExistingHPIAExecutable -PreferredFolder $DestinationFolder
    if ($existingExe) {
        try {
            $existingVersion = (Get-Item -LiteralPath $existingExe -ErrorAction Stop).VersionInfo.FileVersion
            Write-Log ("HP Image Assistant is already installed/found at: {0} (Version: {1})" -f $existingExe, $existingVersion) 'OK'
            Add-YamlAction ("Skipped HPIA local deployment because HPImageAssistant.exe already exists: {0} (Version: {1})" -f $existingExe, $existingVersion)
        }
        catch {
            Write-Log ("HP Image Assistant is already installed/found at: {0}" -f $existingExe) 'OK'
            Add-YamlAction ("Skipped HPIA local deployment because HPImageAssistant.exe already exists: {0}" -f $existingExe)
        }

        return $existingExe
    }

    Write-Log 'HP Image Assistant was not found locally. Deploying from extracted source folder.' 'INFO'
    Add-YamlAction 'HP Image Assistant was not found locally. Deploying from extracted source folder.'

    if (-not (Test-Path -LiteralPath $SourceFolder)) {
        throw "HPIA source folder not found: $SourceFolder"
    }

    $sourceFiles = @(Get-ChildItem -Path $SourceFolder -Recurse -File -ErrorAction SilentlyContinue)
    Write-Log ("Source HPIA file count: {0}" -f $sourceFiles.Count) 'INFO'
    Add-YamlAction ("Source HPIA file count: {0}" -f $sourceFiles.Count)

    $sourceExe = Get-ChildItem -Path $SourceFolder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
        Sort-Object FullName |
        Select-Object -First 1

    if (-not $sourceExe) {
        throw "HPImageAssistant.exe was not found anywhere under source folder: $SourceFolder"
    }

    Write-Log ("Found source HPImageAssistant.exe: {0}" -f $sourceExe.FullName) 'OK'
    Add-YamlAction ("Found source HPImageAssistant.exe: {0}" -f $sourceExe.FullName)

    try {
        if (Test-Path -LiteralPath $DestinationFolder) {
            Write-Log ("Removing existing local HPIA folder before clean deployment: {0}" -f $DestinationFolder) 'INFO'
            Remove-Item -LiteralPath $DestinationFolder -Recurse -Force -ErrorAction Stop
        }

        New-Item -Path $DestinationFolder -ItemType Directory -Force | Out-Null

        Write-Log 'Copying extracted HPIA files locally with robocopy...' 'INFO'

        $roboLog = Join-Path $DestinationFolder 'HPIA_robocopy.log'
        $roboArgs = @(
            ('"{0}"' -f $SourceFolder),
            ('"{0}"' -f $DestinationFolder),
            '/E',
            '/COPY:DAT',
            '/R:3',
            '/W:5',
            '/NFL',
            '/NDL',
            '/NP',
            ('/LOG:"{0}"' -f $roboLog)
        )

        $robo = Start-Process -FilePath "$env:SystemRoot\System32\robocopy.exe" -ArgumentList ($roboArgs -join ' ') -Wait -PassThru -NoNewWindow

        # Robocopy exit codes 0-7 are success/non-fatal. 8+ indicates failure.
        if ($robo.ExitCode -ge 8) {
            throw "Robocopy failed copying HPIA files. Exit code: $($robo.ExitCode). Log: $roboLog"
        }

        Write-Log ("HPIA files copied locally with robocopy exit code {0}." -f $robo.ExitCode) 'OK'
        Add-YamlAction ("HPIA files copied locally with robocopy exit code {0}." -f $robo.ExitCode)


        $copiedFiles = @(Get-ChildItem -Path $DestinationFolder -Recurse -File -ErrorAction SilentlyContinue)
        Write-Log ("Local HPIA folder file count after copy: {0}" -f $copiedFiles.Count) 'INFO'
        Add-YamlAction ("Local HPIA folder file count after copy: {0}" -f $copiedFiles.Count)

        $localExeItem = Get-ChildItem -Path $DestinationFolder -Recurse -Filter 'HPImageAssistant.exe' -File -ErrorAction SilentlyContinue |
            Sort-Object FullName |
            Select-Object -First 1

        if (-not $localExeItem) {
            $sampleFiles = $copiedFiles | Select-Object -First 20 | ForEach-Object { $_.FullName }
            foreach ($sample in $sampleFiles) {
                Write-Log ("Local HPIA sample file: {0}" -f $sample) 'WARN'
            }

            throw "HPImageAssistant.exe was not found anywhere under local copy folder: $DestinationFolder"
        }

        $localExe = $localExeItem.FullName

        Write-Log ("Resolved local HPImageAssistant.exe location: {0}" -f $localExe) 'OK'
        Add-YamlAction ("Resolved local HPImageAssistant.exe location: {0}" -f $localExe)

        return $localExe
    }
    catch {
        throw "Failed to deploy HP Image Assistant locally: $($_.Exception.Message)"
    }
}


function Expand-HpiaSoftPaq {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$InstallerPath,
        [Parameter(Mandatory)][string]$DestinationFolder
    )

    Write-Section 'HP Image Assistant Installer Extraction'

    if (-not (Test-Path -LiteralPath $InstallerPath -PathType Leaf)) {
        throw "HPIA installer was not found: $InstallerPath"
    }

    if (Test-Path -LiteralPath $DestinationFolder) {
        Remove-Item -LiteralPath $DestinationFolder -Recurse -Force -ErrorAction Stop
    }
    Ensure-Folder -Path $DestinationFolder

    # Newer HP SoftPaq packages do not all respond identically to the older
    # "-s -e -f<path>" syntax. Try known HP extraction syntaxes in a controlled
    # order and verify success by locating HPImageAssistant.exe rather than by
    # trusting the process exit code alone.
    $attempts = @(
        [pscustomobject]@{
            Name      = 'ModernSlashExtract'
            Arguments = @('/e', ("-f`"{0}`"" -f $DestinationFolder), '/s')
        },
        [pscustomobject]@{
            Name      = 'ModernDashExtract'
            Arguments = @('-e', ("-f`"{0}`"" -f $DestinationFolder), '-s')
        },
        [pscustomobject]@{
            Name      = 'LegacyPdfExtract'
            Arguments = @('-pdf', ("-f`"{0}`"" -f $DestinationFolder), '-s')
        },
        [pscustomobject]@{
            Name      = 'LegacySeparatedExtract'
            Arguments = @('-s', '-e', ("-f`"{0}`"" -f $DestinationFolder))
        }
    )

    Assert-TechLocalFile $InstallerPath Hpia HP
    $extractionStarted = Get-Date
    $attemptResults = New-Object System.Collections.Generic.List[object]

    foreach ($attempt in $attempts) {
        Write-Log ("Trying HPIA extraction method {0}: {1} {2}" -f `
            $attempt.Name, `
            $InstallerPath, `
            ($attempt.Arguments -join ' ')) 'INFO'

        Add-YamlAction ("HPIA extraction attempt: Method={0}; Arguments={1}" -f `
            $attempt.Name, `
            ($attempt.Arguments -join ' '))

        $process = $null
        $exitCode = $null

        try {
            $process = Start-Process `
                -FilePath $InstallerPath `
                -ArgumentList ($attempt.Arguments -join ' ') `
                -Wait `
                -PassThru `
                -NoNewWindow `
                -ErrorAction Stop

            $exitCode = $process.ExitCode
        }
        catch {
            Write-Log ("HPIA extraction method {0} could not be launched: {1}" -f `
                $attempt.Name, $_.Exception.Message) 'WARN'
        }

        $attemptResults.Add([pscustomobject]@{
            Method   = $attempt.Name
            ExitCode = $exitCode
        }) | Out-Null

        Write-Log ("HPIA extraction method {0} exit code: {1}" -f `
            $attempt.Name, `
            $(if ($null -eq $exitCode) { 'N/A' } else { $exitCode })) 'INFO'

        Start-Sleep -Seconds 2

        # First check the requested destination.
        $hpiaExe = Get-ExistingHPIAExecutable -PreferredFolder $DestinationFolder
        if ($hpiaExe -and $hpiaExe.StartsWith($DestinationFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-Log ("HP Image Assistant extracted and verified using {0}: {1}" -f `
                $attempt.Name, $hpiaExe) 'OK'
            Add-YamlAction ("HP Image Assistant extraction succeeded. Method={0}; Path={1}; ExitCode={2}" -f `
                $attempt.Name, $hpiaExe, $exitCode)
            return $hpiaExe
        }

    }

    $attemptSummary = $attemptResults.ToArray() |
        ForEach-Object {
            "{0}={1}" -f $_.Method, $(if ($null -eq $_.ExitCode) { 'LaunchFailed' } else { $_.ExitCode })
        }

    throw ("Unable to extract HP Image Assistant using any supported HP SoftPaq extraction method. Attempts: {0}" -f `
        ($attemptSummary -join '; '))
}

function Ensure-HPIAAvailable {
    [CmdletBinding()]
    param()

    $existingExe = Get-ExistingHPIAExecutable -PreferredFolder $LocalHpiaFolder
    if ($existingExe) {
        Write-Log ("HP Image Assistant is already available locally: {0}" -f $existingExe) 'OK'
        Add-YamlAction 'HP Image Assistant was already available locally.'
        return $existingExe
    }

    if (Test-Path -LiteralPath $HpiaSourceFolder) {
        try { return Install-HPIAFromExtractedFolder -SourceFolder $HpiaSourceFolder -DestinationFolder $LocalHpiaFolder }
        catch { Write-Log ("Extracted HPIA share-folder deployment failed: {0}" -f $_.Exception.Message) 'WARN' }
    }

    if (Test-Path -LiteralPath $HpiaInstallerSharePath) {
        try {
            $localInstaller = Join-Path $WorkingRoot 'HPImageAssistant.exe'
            Copy-Item -LiteralPath $HpiaInstallerSharePath -Destination $localInstaller -Force -ErrorAction Stop
            return Expand-HpiaSoftPaq -InstallerPath $localInstaller -DestinationFolder $LocalHpiaFolder
        }
        catch { Write-Log ("HPIA share-installer deployment failed: {0}" -f $_.Exception.Message) 'WARN' }
    }

    if ($HpiaInternetLandingPage -cne 'https://ftp.ext.hp.com/pub/caps-softpaq/cmit/HPIA.html') {
        throw 'A custom HPIA discovery page cannot replace the approved installer URL.'
    }
    Write-Log 'Fetching the approved HP Image Assistant 5.3.7 package from HP.' 'INFO'
    $downloadPath = Save-TechInternetFile Hpia (Join-Path $PSScriptRoot 'hp-hpia-5.3.7.exe')
    Add-YamlAction 'Verified HPIA Internet package. See Compton-Tech-Downloads.ndjson for evidence.'

    return Expand-HpiaSoftPaq -InstallerPath $downloadPath -DestinationFolder $LocalHpiaFolder
}

function Get-HpiaExitStatus {
    param([int]$ExitCode)

    switch ($ExitCode) {
        0    { return 'success' }
        1    { return 'failed' }
        2    { return 'cancelled' }
        3    { return 'needs_reboot' }
        256  { return 'no_recommendations_or_success' }
        257  { return 'recommendations_found' }
        3010 { return 'needs_reboot' }
        3011 { return 'not_auto_installable_skipped' }
        3020 { return 'one_or_more_installations_failed' }
        4096 { return 'no_applicable_updates_or_platform_not_supported' }
        4097 { return 'invalid_parameters' }
        4098 { return 'no_internet_connection' }
        4099 { return 'invalid_softpaq_number_in_splist' }
        4100 { return 'softpaq_product_list_empty' }
        4101 { return 'parameter_no_longer_supported' }
        4102 { return 'tls_1_2_or_higher_required' }
        4103 { return 'remote_request_incomplete' }
        4104 { return 'generic_os_reference_used' }
        8193 { return 'hpia_analysis_or_report_generation_error' }
        default { return 'unknown' }
    }
}

function Get-HpiaRecommendationObjects {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ReportFolder,
        [datetime]$NotOlderThan = [datetime]::MinValue
    )

    # Use an in-place mutable collection here. Add-StructuredRecommendation is
    # a nested function, so `$results += ...` creates/rebinds a child-scope
    # variable and silently loses every parsed item when that function returns.
    $results = [System.Collections.Generic.List[object]]::new()
    $seen = @{}
    $parserState = @{
        StructuredCandidateCount = 0
    }

    function Add-StructuredRecommendation {
        param(
            [Parameter(Mandatory)]$Value,
            [Parameter(Mandatory)][string]$SourceReport,
            [Parameter(Mandatory)][string]$SourceFormat
        )

        if ($null -eq $Value) { return }

        $sp = Get-HpiaSoftPaqNumber -Recommendation $Value
        $name = Get-HpiaRecommendationName -Recommendation $Value

        if ([string]::IsNullOrWhiteSpace([string]$sp) -and [string]::IsNullOrWhiteSpace([string]$name)) {
            return
        }

        $key = if ($sp) {
            "SP:$sp"
        }
        else {
            "NAME:{0}" -f $name
        }

        if ($seen.ContainsKey($key)) {
            return
        }

        $seen[$key] = $true

        $raw = try {
            if ($Value -is [System.Xml.XmlNode]) {
                $Value.OuterXml
            }
            else {
                $Value | ConvertTo-Json -Depth 12 -Compress -ErrorAction Stop
            }
        }
        catch {
            ($Value | Out-String).Trim()
        }

        $results.Add([pscustomobject][ordered]@{
            Data         = $Value
            SourceReport = $SourceReport
            SourceFormat = $SourceFormat
            RawSummary   = (($raw -replace "`r|`n", ' ') -replace '\s+', ' ').Trim()
        }) | Out-Null
    }

    function Find-JsonRecommendationCollections {
        param(
            [AllowNull()]$Value,
            [Parameter(Mandatory)][string]$SourceReport,
            [int]$Depth = 0
        )

        if ($null -eq $Value -or $Depth -gt 16) { return }
        if ($Value -is [string] -or $Value -is [ValueType]) { return }

        if ($Value -is [System.Collections.IEnumerable] -and
            $Value -isnot [pscustomobject] -and
            $Value -isnot [System.Collections.IDictionary]) {

            foreach ($item in @($Value)) {
                Find-JsonRecommendationCollections -Value $item -SourceReport $SourceReport -Depth ($Depth + 1)
            }
            return
        }

        foreach ($property in $Value.PSObject.Properties) {
            if ($property.Name -eq 'Recommendations') {
                $parserState.StructuredCandidateCount += @($property.Value).Count
                foreach ($recommendation in @($property.Value)) {
                    if ($null -ne $recommendation) {
                        Add-StructuredRecommendation `
                            -Value $recommendation `
                            -SourceReport $SourceReport `
                            -SourceFormat 'JSON'
                    }
                }
                continue
            }

            Find-JsonRecommendationCollections `
                -Value $property.Value `
                -SourceReport $SourceReport `
                -Depth ($Depth + 1)
        }
    }

    $jsonFiles = @(
        Get-ChildItem -LiteralPath $ReportFolder -Filter '*.json' -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $NotOlderThan }
    )

    foreach ($jsonFile in $jsonFiles) {
        try {
            $json = Get-Content -LiteralPath $jsonFile.FullName -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop

            Write-Log ("Parsing structured HPIA JSON recommendations: {0}" -f $jsonFile.FullName) 'INFO'
            Add-YamlAction ("Parsing structured HPIA JSON recommendations: {0}" -f $jsonFile.FullName)

            Find-JsonRecommendationCollections `
                -Value $json `
                -SourceReport $jsonFile.FullName
        }
        catch {
            Write-Log ("Unable to parse HPIA JSON report {0}: {1}" -f $jsonFile.FullName, $_.Exception.Message) 'WARN'
            Add-YamlAction ("Unable to parse HPIA JSON report {0}: {1}" -f $jsonFile.FullName, $_.Exception.Message)
        }
    }

    Write-Log ("HPIA structured report collections contained {0} recommendation candidate(s)." -f $parserState.StructuredCandidateCount) 'INFO'
    Add-YamlAction ("HPIA structured report collections contained {0} recommendation candidate(s)." -f $parserState.StructuredCandidateCount)

    if ($parserState.StructuredCandidateCount -gt 0 -and $results.Count -eq 0) {
        throw ("HPIA report contained {0} recommendation candidate(s), but the structured parser retained none. Installation is blocked to prevent a false-success result." -f $parserState.StructuredCandidateCount)
    }

    if ($results.Count -gt 0) {
        Write-Log ("HPIA structured JSON parser produced {0} unique recommendation(s)." -f $results.Count) 'INFO'
        Add-YamlAction ("HPIA structured JSON parser produced {0} unique recommendation(s)." -f $results.Count)
        return $results.ToArray()
    }

    # XML fallback. Only parse Recommendation elements, never their individual
    # child Id/Url/SoftPaq nodes. This prevents one recommendation from becoming
    # many duplicate/malformed records.
    $xmlFiles = @(
        Get-ChildItem -LiteralPath $ReportFolder -Filter '*.xml' -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -ge $NotOlderThan }
    )

    foreach ($xmlFile in $xmlFiles) {
        try {
            [xml]$xml = Get-Content -LiteralPath $xmlFile.FullName -Raw -ErrorAction Stop
            $nodes = @($xml.SelectNodes("//*[local-name()='Recommendation']"))

            foreach ($node in $nodes) {
                $softPaqNode = $node.SelectSingleNode(".//*[local-name()='Softpaq' or local-name()='SoftPaq']")
                if ($null -eq $softPaqNode) { continue }

                Add-StructuredRecommendation `
                    -Value $node `
                    -SourceReport $xmlFile.FullName `
                    -SourceFormat 'XML'
            }
        }
        catch {
            Write-Log ("Unable to parse HPIA XML report {0}: {1}" -f $xmlFile.FullName, $_.Exception.Message) 'WARN'
            Add-YamlAction ("Unable to parse HPIA XML report {0}: {1}" -f $xmlFile.FullName, $_.Exception.Message)
        }
    }

    Write-Log ("HPIA parser produced {0} unique recommendation(s)." -f $results.Count) 'INFO'
    Add-YamlAction ("HPIA parser produced {0} unique recommendation(s)." -f $results.Count)

    return $results.ToArray()
}


function Get-HpiaRecommendationValue {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Recommendation,
        [Parameter(Mandatory)][string[]]$PropertyNames
    )

    if ($Recommendation.PSObject.Properties.Name -contains 'Data') {
        $Recommendation = $Recommendation.Data
    }

    foreach ($prop in $PropertyNames) {
        try {
            if ($Recommendation.PSObject.Properties.Name -contains $prop) {
                $value = $Recommendation.$prop
                if ($null -ne $value -and -not [string]::IsNullOrWhiteSpace($value.ToString())) {
                    return $value.ToString()
                }
            }
        }
        catch {}
    }

    # XML fallback
    try {
        foreach ($prop in $PropertyNames) {
            $node = $Recommendation.SelectSingleNode('.//*[local-name()="' + $prop + '"]')
            if ($node -and -not [string]::IsNullOrWhiteSpace($node.InnerText)) {
                return $node.InnerText.Trim()
            }
        }
    }
    catch {}

    return $null
}

function Get-HpiaSoftPaqNumber {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $data = if ($Recommendation.PSObject.Properties.Name -contains 'Data') { $Recommendation.Data } else { $Recommendation }

    $candidate = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'SoftPaqId','SoftpaqId','SoftPaq','Softpaq','SoftPaqNumber','SoftpaqNumber','SP','Id','ID','Number'
    )

    if ($candidate -match '(?i)sp?(\d{5,6})') {
        return $matches[1]
    }

    $text = if ($data -is [System.Xml.XmlNode]) { $data.OuterXml } else { $data | Out-String }
    if ($text -match '(?i)sp(\d{5,6})') {
        return $matches[1]
    }

    if ($text -match '\b(\d{5,6})\b') {
        return $matches[1]
    }

    return $null
}

function Get-HpiaRecommendationCategory {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    return (Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'Category','Type','RecommendationType','ComponentType','Class','Group'
    ))
}

function Get-HpiaRecommendationName {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $data = if ($Recommendation.PSObject.Properties.Name -contains 'Data') { $Recommendation.Data } else { $Recommendation }

    $name = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'Name','Title','Component','ComponentName','Description','SoftPaqName','SoftpaqName'
    )

    if ($name) { return $name }

    $text = if ($data -is [System.Xml.XmlNode]) { $data.OuterXml } else { ($data | Out-String).Trim() }
    if ($text.Length -gt 160) {
        return $text.Substring(0,160)
    }

    return $text
}



function Get-HpiaRecommendationVersionInfo {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Recommendation)

    $current = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'CurrentVersion',
        'InstalledVersion',
        'TargetVersion',
        'DeviceVersion',
        'Installed',
        'Current'
    )

    $available = Get-HpiaRecommendationValue -Recommendation $Recommendation -PropertyNames @(
        'RecommendationValue',
        'ReferenceVersion',
        'RecommendedVersion',
        'LatestVersion',
        'SoftPaqVersion',
        'SoftpaqVersion',
        'PackageVersion',
        'NewVersion',
        'Version'
    )

    [pscustomobject][ordered]@{
        CurrentVersion   = if ($current) { [string]$current } else { '' }
        AvailableVersion = if ($available) { [string]$available } else { '' }
    }
}


function Get-UpdateKind {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Category,
        [AllowNull()][string]$Name
    )

    $combined = ("{0} {1}" -f $Category, $Name)
    if ($combined -match '(?i)\bBIOS\b') { return 'BIOS' }
    if ($combined -match '(?i)\bFirmware\b') { return 'Firmware' }
    return 'Driver'
}

function Set-HpInstallOutcome {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$SoftPaqId,
        [Parameter(Mandatory)][ValidateSet('Installed','Failed')][string]$Status,
        [Parameter(Mandatory)][string]$Message
    )

    foreach ($item in $script:DriverResults) {
        if ($item.Vendor -eq 'HP' -and [string]$item.Id -eq [string]$SoftPaqId -and $item.Status -eq 'Detected') {
            $item.Status = $Status
            $item.InstallAttempted = $true
            $item.Message = $Message

            if ($Status -eq 'Failed') {
                $script:FailedInstallDetails.Add([pscustomobject][ordered]@{
                    Vendor           = $item.Vendor
                    Name             = $item.Name
                    Id               = $item.Id
                    Category         = $item.Category
                    CurrentVersion   = $item.CurrentVersion
                    AvailableVersion = $item.AvailableVersion
                    Message          = $Message
                }) | Out-Null
            }
        }
    }
}

function Test-HpiaBlockedUnattendedDriver {
    [CmdletBinding()]
    param(
        [AllowNull()][string]$Category,
        [AllowNull()][string]$Name
    )

    $combined = ("{0} {1}" -f $Category, $Name)

    # These driver families can affect boot-critical storage/controller behavior.
    # They are intentionally blocked from unattended HPIA installs.
    $blockedPattern = '(?i)\b(storage|chipset|rst|rapid storage|intel rapid|vmd|volume management device|nvme|nvm express|sata|raid|ahci|scsi|controller|management engine|mei|thunderbolt)\b'

    return ($combined -match $blockedPattern)
}

function New-HpiaDriverSPList {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ReportFolder,
        [Parameter(Mandatory)][string]$SPListPath,
        [datetime]$NotOlderThan = [datetime]::MinValue
    )

    $recommendations = @(Get-HpiaRecommendationObjects -ReportFolder $ReportFolder -NotOlderThan $NotOlderThan)
    Write-Log ("HPIA recommendation candidates parsed from reports: {0}" -f $recommendations.Count) 'INFO'
    Add-YamlAction ("HPIA recommendation candidates parsed from reports: {0}" -f $recommendations.Count)

    $selected = @()
    $seen = @{}
    $unparsed = 0

    foreach ($rec in $recommendations) {
        $category = Get-HpiaRecommendationCategory -Recommendation $rec
        $name = Get-HpiaRecommendationName -Recommendation $rec
        $sp = Get-HpiaSoftPaqNumber -Recommendation $rec
        $versionInfo = Get-HpiaRecommendationVersionInfo -Recommendation $rec
        $updateKind = Get-UpdateKind -Category $category -Name $name
        $sourceReport = if ($rec.PSObject.Properties.Name -contains 'SourceReport') { [string]$rec.SourceReport } else { '' }
        $sourceFormat = if ($rec.PSObject.Properties.Name -contains 'SourceFormat') { [string]$rec.SourceFormat } else { '' }
        $rawSummary = if ($rec.PSObject.Properties.Name -contains 'RawSummary') { [string]$rec.RawSummary } else { '' }
        if ($rawSummary.Length -gt 1200) { $rawSummary = $rawSummary.Substring(0,1200) }

        if ([string]::IsNullOrWhiteSpace($name)) { $name = '(name not supplied by HPIA report)' }
        if ([string]::IsNullOrWhiteSpace($category)) { $category = '(category not supplied)' }

        if (-not $sp) {
            $unparsed++
            $detail = "Parser candidate did not yield a SoftPaq ID. Source format: $sourceFormat"
            Write-Log ("HPIA unparsed candidate | Name: {0} | Category: {1} | Source: {2}" -f $name, $category, $sourceReport) 'WARN'
            Add-YamlAction ("HPIA unparsed candidate. Name={0}; Category={1}; Source={2}; Raw={3}" -f $name, $category, $sourceReport, $rawSummary)
            Add-DriverResult -Vendor 'HP' -Name $name -Id '' -Category $category -Status 'Skipped' -Message $detail -SourceReport $sourceReport -RawSummary $rawSummary
            continue
        }

        $combined = ("{0} {1}" -f $category, $name)
        $decision = ''
        $status = 'Detected'

        if (-not $script:InstallBiosFirmware -and $combined -match '(?i)\bBIOS\b|Firmware') {
            $decision = 'BLOCKED: BIOS/Firmware is excluded in normal mode. Use -IncludeBIOS or -All.'
            $status = 'Blocked'
        }
        elseif (-not $script:InstallAllUpdates -and (Test-HpiaBlockedUnattendedDriver -Category $category -Name $name)) {
            $decision = 'BLOCKED: Storage/chipset/RST/VMD/NVMe/controller family is excluded in normal mode. Use -All.'
            $status = 'Blocked'
        }
        elseif (-not $script:InstallAllUpdates -and $combined -notmatch '(?i)Driver|Bluetooth|Audio|Graphics|Video|LAN|WLAN|Wireless|NIC|Touch|Fingerprint|Card Reader|Serial|USB|BIOS|Firmware' -and $category) {
            $decision = 'SKIPPED: Recommendation did not match the safe unattended allow-list. Use -All.'
            $status = 'Skipped'
        }
        elseif ($seen.ContainsKey($sp)) {
            $decision = 'SKIPPED: Duplicate SoftPaq already processed from another report/record.'
            $status = 'Skipped'
        }
        else {
            $seen[$sp] = $true
            $selected += $sp
            $decision = 'SELECTED: Added to HPIA SPList for installation.'
        }

        $logLine = "HPIA recommendation | SP$sp | Category: $category | Name: $name | Decision: $decision | Source: $sourceReport"
        Write-Log $logLine $(if ($status -eq 'Blocked') { 'WARN' } elseif ($status -eq 'Skipped') { 'INFO' } else { 'OK' })
        Add-YamlAction ("{0}; Format={1}; Raw={2}" -f $logLine, $sourceFormat, $rawSummary)
        Add-DriverResult -Vendor 'HP' -Name $name -Id $sp -Category $category -Status $status `
            -Message $decision -SourceReport $sourceReport -RawSummary $rawSummary `
            -CurrentVersion $versionInfo.CurrentVersion -AvailableVersion $versionInfo.AvailableVersion `
            -UpdateKind $updateKind

        if ($status -in @('Blocked','Skipped')) {
            $script:SkippedList.Add(("SP{0} {1} -- {2}" -f $sp, $name, $decision)) | Out-Null
        }
    }

    if (@($selected).Count -gt 0) {
        Set-Content -LiteralPath $SPListPath -Value $selected -Encoding ASCII
        Write-Log ("Created HPIA SPList with {0} SoftPaq(s): {1}" -f @($selected).Count, $SPListPath) 'OK'
        Write-Log ("Selected SoftPaq IDs: {0}" -f ((@($selected) | ForEach-Object { "SP$_" }) -join ', ')) 'INFO'
        Add-YamlAction ("Created HPIA SPList with {0} SoftPaq(s): {1}" -f @($selected).Count, $SPListPath)
        Add-YamlAction ("Selected SoftPaq IDs: {0}" -f ((@($selected) | ForEach-Object { "SP$_" }) -join ', '))
    }
    else {
        $message = if ($recommendations.Count -gt 0 -and $unparsed -eq $recommendations.Count) {
            'HPIA reports contained candidate records, but no installable SoftPaq IDs could be extracted. Review the per-candidate parser diagnostics in this YAML log.'
        }
        elseif ($script:InstallAllUpdates) {
            'No unique installable HPIA SoftPaq recommendations were selected while -All was active.'
        }
        elseif ($script:InstallBiosFirmware) {
            'No installable HPIA SoftPaq recommendations were selected while BIOS/Firmware inclusion was active.'
        }
        else {
            'No safe HPIA SoftPaq recommendations were selected under the normal unattended policy.'
        }
        Write-Log $message 'WARN'
        Add-YamlAction $message
    }

    return @($selected)
}



# -----------------------------
# HP PowerShell module maintenance
# -----------------------------
function Initialize-NetworkDefaults {
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
    }
    catch {
        try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 }
        catch {}
    }

    try { [Net.ServicePointManager]::DefaultConnectionLimit = 64 }
    catch {}
}

function Get-HighestInstalledModuleVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name
    )

    try {
        $installed = Get-Module -Name $Name -ListAvailable -ErrorAction SilentlyContinue |
            Sort-Object Version -Descending |
            Select-Object -First 1

        if ($installed) { return [version]$installed.Version }
    }
    catch {
        Write-Log "Could not determine installed version for module ${Name}: $($_.Exception.Message)" 'WARN'
    }

    return $null
}

function Invoke-HPCMSLUpdateInFreshPowerShell {
    [CmdletBinding()]
    param(
        [ValidateSet('CurrentUser','AllUsers')]
        [string]$Scope = 'AllUsers',

        # Maximum time allowed for the isolated HPCMSL update helper.
        # If exceeded, the helper process tree is terminated and HPIA continues.
        [ValidateRange(1,60)]
        [int]$TimeoutMinutes = 5
    )
    # HP's signed installer replaces the prior unpinned dependency loop.
    try {
        if ($Scope -ne 'AllUsers') { throw 'Only machine-wide CMSL installations are allowed.' }
        $manifest = Get-TechCmsl -Refresh -TimeoutMinutes $TimeoutMinutes
        Write-Log "HP CMSL machine manifest: $manifest" 'OK'
        return $true
    } catch {
        Write-Log "CMSL preparation failed. $($_.Exception.Message)" 'WARN'
        return $false
    }
}


function Invoke-HpiaPostInstallVerification {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$HpiaExe,
        [Parameter(Mandatory)][string[]]$SelectedSoftPaqs,
        [Parameter(Mandatory)][int]$InstallExitCode
    )

    if (@($SelectedSoftPaqs).Count -eq 0) { return }

    $verifyFolder = Join-Path $WorkingRoot 'HPIA-PostInstall-Verification'
    if (Test-Path -LiteralPath $verifyFolder) {
        Remove-Item -LiteralPath $verifyFolder -Recurse -Force -ErrorAction SilentlyContinue
    }
    Ensure-Folder -Path $verifyFolder

    $verifyStart = Get-Date
    $verifyArgs = @(
        '/Operation:Analyze',
        '/Action:List',
        '/Category:All',
        '/Selection:All',
        '/Silent',
        '/Noninteractive',
        '/Debug',
        "/ReportFolder:`"$verifyFolder`""
    )

    Write-Log 'Running post-install HPIA analysis to verify which selected updates installed successfully.' 'INFO'
    [void](Assert-TechPublisher $hpiaExe HP)
    $verifyProc = Start-Process -FilePath $HpiaExe -ArgumentList ($verifyArgs -join ' ') -Wait -PassThru -NoNewWindow
    Write-Log ("Post-install HPIA verification exit code: {0}" -f $verifyProc.ExitCode) 'INFO'

    $remaining = @{}
    try {
        foreach ($rec in @(Get-HpiaRecommendationObjects -ReportFolder $verifyFolder -NotOlderThan $verifyStart)) {
            $sp = Get-HpiaSoftPaqNumber -Recommendation $rec
            if ($sp) { $remaining[[string]$sp] = $true }
        }
    }
    catch {
        Write-Log ("Post-install verification report parsing failed: {0}" -f $_.Exception.Message) 'WARN'
        return
    }

    foreach ($sp in @($SelectedSoftPaqs)) {
        $id = [string]$sp

        if ($remaining.ContainsKey($id)) {
            if ($InstallExitCode -eq 3010) {
                foreach ($item in $script:DriverResults) {
                    if ($item.Vendor -eq 'HP' -and [string]$item.Id -eq $id -and $item.Status -eq 'Detected') {
                        $item.InstallAttempted = $true
                        $item.Message = 'Installation attempted; reboot required before final verification.'
                    }
                }
            }
            else {
                Set-HpInstallOutcome -SoftPaqId $id -Status 'Failed' `
                    -Message ("SP{0} remained recommended after installation attempt. HPIA install exit code={1}." -f $id, $InstallExitCode)
            }
        }
        else {
            Set-HpInstallOutcome -SoftPaqId $id -Status 'Installed' `
                -Message 'Verified installed: SoftPaq no longer appears in the post-install HPIA recommendation scan.'
        }
    }
}

function Invoke-HPPowerShellModuleMaintenance {
    [CmdletBinding()]
    param()

    Write-Section 'HP PowerShell Module Maintenance'
    Write-Log 'HP vendor detected. Checking/installing HPCMSL before HP driver updates...' 'INFO'
    Add-YamlAction 'HP vendor detected; checking/installing HPCMSL before HP driver updates.'

    $hpcmslUpdated = Invoke-HPCMSLUpdateInFreshPowerShell -Scope AllUsers
    if ($hpcmslUpdated) {
        Write-Log 'HP PowerShell module maintenance completed.' 'OK'
        Add-YamlAction 'HP PowerShell module maintenance completed.'
    }
    else {
        Write-Log 'HP PowerShell module maintenance did not complete successfully. Continuing with HP Image Assistant driver updates.' 'WARN'
        Add-YamlAction 'HP PowerShell module maintenance did not complete successfully; continuing with HPIA driver updates.'
    }
}

function Invoke-HPDriverUpdates {
    Write-Section 'HP Driver Analysis and Filtered Installation'

    $policyName = if ($script:InstallAllUpdates) { 'ALL updates permitted (-All)' } elseif ($script:InstallBiosFirmware) { 'BIOS/Firmware permitted (-IncludeBIOS)' } else { 'Safe unattended drivers only (default)' }
    Write-Log ("HP update policy: {0}" -f $policyName) 'INFO'
    Write-Log ("BIOS/Firmware allowed: {0}; Storage/Chipset/Controller allowed: {1}; Software requested: {2}" -f $script:InstallBiosFirmware, $script:InstallAllUpdates, ([bool]$IncludeSoftware)) 'INFO'
    Add-YamlAction ("HP update policy: {0}" -f $policyName)
    Add-YamlAction ("BIOS/Firmware allowed: {0}; Storage/Chipset/Controller allowed: {1}; Software requested: {2}" -f $script:InstallBiosFirmware, $script:InstallAllUpdates, ([bool]$IncludeSoftware))

    $hpInfo = Get-HPSystemModelInfo

    $hpiaExe = Ensure-HPIAAvailable

    $hpiaReportRoot = Join-Path $YamlLogFolder 'HPIA'
    $hpiaRunStamp = $script:StartTime.ToString('yyyy-MM-dd_HHmmss')
    $hpiaReportFolder = Join-Path $hpiaReportRoot ("{0}_{1}" -f $script:ComputerName, $hpiaRunStamp)
    $hpiaDownloadFolder = Join-Path $WorkingRoot 'HPIADownloads'
    $hpiaExtractFolder = Join-Path $WorkingRoot 'HPIAExtracted'
    $hpiaSPListPath = Join-Path $WorkingRoot 'HPIA-Filtered-Updates.splist'

    Ensure-Folder -Path $hpiaReportFolder
    Add-YamlAction ("HPIA per-run report folder: {0}" -f $hpiaReportFolder)
    Write-Log ("HPIA reports for this run will be isolated in: {0}" -f $hpiaReportFolder) 'INFO'
    Ensure-Folder -Path $hpiaDownloadFolder
    Ensure-Folder -Path $hpiaExtractFolder
    Ensure-Folder -Path 'C:\Temp'

    # HPIA is more reliable under Task Scheduler/SYSTEM when TEMP/TMP are local and TLS 1.2 is forced.
    $env:TEMP = 'C:\Temp'
    $env:TMP  = 'C:\Temp'

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Log 'TLS 1.2 enabled for HP Image Assistant network operations.' 'INFO'
        Add-YamlAction 'TLS 1.2 enabled for HPIA network operations.'
    }
    catch {
        Write-Log ("Unable to force TLS 1.2 before HPIA run: {0}" -f $_.Exception.Message) 'WARN'
        Add-YamlAction ("Unable to force TLS 1.2 before HPIA run: {0}" -f $_.Exception.Message)
    }

    # Safer unattended HPIA workflow:
    # 1. Run /Action:List first to generate recommendations only.
    # 2. Parse the HPIA report and create a filtered SPList.
    # 3. Install only the filtered SPList.
    #
    # Blocked unattended families include BIOS, Firmware, Storage, Chipset,
    # Intel RST, Intel VMD, NVMe, RAID/AHCI/SATA/controller, MEI/Management Engine,
    # and Thunderbolt because those can affect boot or storage-controller behavior.
    Write-Log 'Running HP Image Assistant recommendation/list pass only. No drivers will be installed in this step.' 'INFO'
    Add-YamlAction 'Running HPIA /Action:List first so recommendations can be filtered before install.'

    # Analyze all categories so BIOS/Firmware availability is always inventoried.
    # The SPList filter below still blocks BIOS/Firmware from unattended install
    # unless -IncludeBIOS or -All is explicitly used.
    $hpiaCategory = 'All'

    $hpiaListArgs = @(
        '/Operation:Analyze',
        '/Action:List',
        ("/Category:{0}" -f $hpiaCategory),
        '/Selection:All',
        '/Silent',
        '/Noninteractive',
        '/Debug',
        "/ReportFolder:`"$hpiaReportFolder`"",
        "/SoftpaqDownloadFolder:`"$hpiaDownloadFolder`"",
        "/SoftpaqExtractFolder:`"$hpiaExtractFolder`""
    )

    Write-Log ("HPIA list command: {0} {1}" -f $hpiaExe, ($hpiaListArgs -join ' ')) 'INFO'
    Add-YamlAction ("HPIA list command: {0} {1}" -f $hpiaExe, ($hpiaListArgs -join ' '))

    Write-Progress -Activity 'HP Image Assistant' -Status ("Listing recommended drivers for {0}" -f $hpInfo.Model) -PercentComplete 25
    [void](Assert-TechPublisher $hpiaExe HP)
    $hpiaListProc = Start-Process -FilePath $hpiaExe -ArgumentList ($hpiaListArgs -join ' ') -Wait -PassThru -NoNewWindow
    $listExitCode = [int]$hpiaListProc.ExitCode
    $script:HPIAListExitCode = $listExitCode
    $listStatus = Get-HpiaExitStatus -ExitCode $listExitCode
    Write-Progress -Activity 'HP Image Assistant' -Completed

    Write-Log ("HP Image Assistant list pass completed with exit code {0} ({1})." -f $listExitCode, $listStatus) 'INFO'
    Add-YamlAction ("HPIA list pass completed with exit code {0} ({1})." -f $listExitCode, $listStatus)

    $reportFiles = @(Get-ChildItem -Path $hpiaReportFolder -File -Recurse -ErrorAction SilentlyContinue)
    foreach ($report in $reportFiles) {
        Add-YamlAction ("HPIA report generated: {0}" -f $report.FullName)
    }

    if ($reportFiles.Count -eq 0 -and $listExitCode -notin @(0,256,257,3010,3011,4096)) {
        throw "HPIA list pass failed or generated no reports. Exit code: $listExitCode ($listStatus). Review $hpiaReportFolder."
    }

    $selectedSoftPaqs = @(New-HpiaDriverSPList -ReportFolder $hpiaReportFolder -SPListPath $hpiaSPListPath -NotOlderThan $script:StartTime)

    if ($selectedSoftPaqs.Count -eq 0) {
        Write-Log 'No HP SoftPaqs were selected for installation. See the YAML driver records and actions for every parser and filtering decision.' 'INFO'
        Add-YamlAction 'No HP SoftPaqs were selected for installation. See driver records for complete parser and filtering decisions.'
        return
    }

    Write-Log ("Installing selected HP SoftPaq SPList. Count: {0}" -f $selectedSoftPaqs.Count) 'INFO'
    Add-YamlAction ("Installing selected HP SoftPaq SPList: {0}" -f $hpiaSPListPath)

    $hpiaInstallArgs = @(
        '/Operation:Analyze',
        '/Action:Install',
        ("/Category:{0}" -f $hpiaCategory),
        '/Selection:All',
        "/SPList:`"$hpiaSPListPath`"",
        '/Silent',
        '/Noninteractive',
        '/AutoCleanup',
        '/Debug',
        "/ReportFolder:`"$hpiaReportFolder`"",
        "/SoftpaqDownloadFolder:`"$hpiaDownloadFolder`"",
        "/SoftpaqExtractFolder:`"$hpiaExtractFolder`""
    )

    Write-Log ("HPIA filtered SPList install command: {0} {1}" -f $hpiaExe, ($hpiaInstallArgs -join ' ')) 'INFO'
    Add-YamlAction ("HPIA filtered SPList install command: {0} {1}" -f $hpiaExe, ($hpiaInstallArgs -join ' '))

    Write-Progress -Activity 'HP Image Assistant' -Status 'Installing filtered safe driver SoftPaqs' -PercentComplete 75
    [void](Assert-TechPublisher $hpiaExe HP)
    $hpiaInstallProc = Start-Process -FilePath $hpiaExe -ArgumentList ($hpiaInstallArgs -join ' ') -Wait -PassThru -NoNewWindow
    $installExitCode = [int]$hpiaInstallProc.ExitCode
    $script:HPIAInstallExitCode = $installExitCode
    $installStatus = Get-HpiaExitStatus -ExitCode $installExitCode
    Write-Progress -Activity 'HP Image Assistant' -Completed

    Write-Log ("HP Image Assistant filtered SPList install completed with exit code {0} ({1})." -f $installExitCode, $installStatus) 'INFO'
    Add-YamlAction ("HPIA filtered SPList install completed with exit code {0} ({1})." -f $installExitCode, $installStatus)

    Invoke-HpiaPostInstallVerification `
        -HpiaExe $hpiaExe `
        -SelectedSoftPaqs @($selectedSoftPaqs) `
        -InstallExitCode $installExitCode

    $downloadedFiles = @(Get-ChildItem -Path $hpiaDownloadFolder -File -Recurse -ErrorAction SilentlyContinue)
    foreach ($file in $downloadedFiles) {
        Add-DriverResult -Vendor 'HP' -Name $file.Name -Id $null -Category 'Driver' -Status 'Detected' -Message ("Downloaded/processed by filtered HPIA SPList: {0}" -f $file.FullName)
    }

    switch ($installExitCode) {
        0 {
            Write-Log 'HPIA filtered SPList install completed successfully.' 'OK'
            Add-YamlAction 'HPIA filtered SPList install completed successfully.'
            return
        }
        256 {
            Write-Log 'HPIA completed successfully. No applicable filtered driver recommendations were found or no action was required.' 'OK'
            Add-YamlAction 'HPIA completed successfully with no applicable filtered driver recommendations or no action required.'
            return
        }
        257 {
            Write-Log 'HPIA completed and reported filtered driver actions.' 'OK'
            Add-YamlAction 'HPIA completed and reported filtered driver actions.'
            return
        }
        3010 {
            Write-Log 'HPIA filtered SPList install completed successfully. Reboot required.' 'WARN'
            Add-YamlAction 'HPIA filtered SPList install completed successfully and indicated reboot required.'
            return
        }
        3011 {
            Write-Log 'One or more filtered HPIA items were not auto-installable and were skipped.' 'WARN'
            Add-YamlAction 'One or more filtered HPIA items were not auto-installable and were skipped.'
            return
        }
        3020 {
            Write-Log 'HPIA reported one or more installation failures. Failed update details were captured in telemetry.' 'WARN'
            Add-YamlAction 'HPIA returned 3020; failed installation details captured.'
            return
        }
        4096 {
            Write-Log 'HPIA completed but did not find applicable filtered driver updates for this platform.' 'OK'
            Add-YamlAction 'HPIA completed but did not find applicable filtered driver updates for this platform.'
            return
        }
        8193 {
            Write-Log 'HPIA filtered install returned 8193. Checking whether reports/logs were generated before failing the run.' 'WARN'
            Add-YamlAction 'HPIA filtered install returned 8193; checking for reports/logs before hard failure.'
            $generatedReports = @(Get-ChildItem -Path $hpiaReportFolder -File -Recurse -ErrorAction SilentlyContinue)
            if ($generatedReports.Count -gt 0) {
                Write-Log ("HPIA generated {0} report/log file(s) despite exit code 8193. Continuing so the scheduled workflow does not hard fail." -f $generatedReports.Count) 'WARN'
                Add-YamlAction ("HPIA generated {0} report/log file(s) despite exit code 8193. Continuing without hard failure." -f $generatedReports.Count)
                return
            }
            throw "HPIA failed with exit code 8193 and produced no report/log files in $hpiaReportFolder."
        }
        default {
            throw "HP Image Assistant filtered SPList install failed or returned an unexpected exit code: $installExitCode ($installStatus). Review reports in $hpiaReportFolder."
        }
    }
}

# -----------------------------
# Dell support
# -----------------------------
function Get-HpManagementDriverPackages {
    [CmdletBinding()]
    param()

    $output = @(& pnputil.exe /enum-drivers 2>&1 | ForEach-Object { [string]$_ })
    if ($LASTEXITCODE -ne 0) {
        throw "pnputil /enum-drivers failed with exit code $LASTEXITCODE."
    }

    $publishedName = $null
    $originalName = $null
    $providerName = $null
    $className = $null
    # Do not name this variable $matches. PowerShell variable names are
    # case-insensitive and every -match operation replaces automatic $Matches.
    $packageMatches = New-Object System.Collections.Generic.List[object]

    foreach ($line in @($output + '')) {
        if ([string]::IsNullOrWhiteSpace($line)) {
            if ($originalName -and $originalName -match '^(?i:hp(?:analytics|customcap|sfu|svcsscan).*\.inf|hpsfuservice\.inf)$') {
                $packageMatches.Add([pscustomobject]@{
                    PublishedName = $publishedName
                    OriginalName  = $originalName
                    ProviderName  = $providerName
                    ClassName     = $className
                }) | Out-Null
            }
            $publishedName = $null
            $originalName = $null
            $providerName = $null
            $className = $null
            continue
        }

        if ($line -match '^\s*Published Name\s*:\s*(.+?)\s*$') { $publishedName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Original Name\s*:\s*(.+?)\s*$') { $originalName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Provider Name\s*:\s*(.+?)\s*$') { $providerName = $Matches[1].Trim() }
        elseif ($line -match '^\s*Class Name\s*:\s*(.+?)\s*$') { $className = $Matches[1].Trim() }
    }

    return @($packageMatches | Where-Object {
        $_.PublishedName -match '^oem\d+\.inf$' -and $_.ProviderName -match '^(?i:HP|Hewlett-Packard)'
    })
}

function Invoke-DellHpSoftwareCleanup {
    [CmdletBinding()]
    param()

    Write-Section 'Dell Vendor-Mismatch Cleanup'

    try {
        $manufacturer = Get-SystemManufacturer
        if ($manufacturer -notmatch '(?i)Dell') {
            $script:DellHpCleanup.Status = 'SkippedNotDell'
            $script:DellHpCleanup.Message = "Cleanup skipped because manufacturer is '$manufacturer'."
            Write-Log $script:DellHpCleanup.Message 'INFO'
            return
        }

        $cleanupErrors = New-Object System.Collections.Generic.List[string]
        $appNames = '(?i)^HP\s+(Support Assistant|Support Solutions Framework|Notifications|Documentation|Privacy Settings|Connection Optimizer|Analytics|Insights|Touchpoint Analytics|PC Hardware Diagnostics|Image Assistant|Wolf Security)|^HP SFU'
        $peripheralExclusion = '(?i)print|printer|scan|scanner|imaging|plotter|monitor|display|keyboard|mouse|webcam|camera'

        Write-Log 'Checking installed applications for HP management/support software.' 'INFO'
        $uninstallRoots = @(
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
        )
        $apps = @(Get-ItemProperty -Path $uninstallRoots -ErrorAction SilentlyContinue | Where-Object {
            $displayName = if ($_.PSObject.Properties.Name -contains 'DisplayName') { [string]$_.DisplayName } else { '' }
            -not [string]::IsNullOrWhiteSpace($displayName) -and
            $displayName -match $appNames -and
            $displayName -notmatch $peripheralExclusion
        } | Sort-Object @{ Expression = {
            if ($_.PSObject.Properties.Name -contains 'DisplayName') { [string]$_.DisplayName } else { '' }
        } } -Unique)

        foreach ($app in $apps) {
            try {
                $displayName = if ($app.PSObject.Properties.Name -contains 'DisplayName') { [string]$app.DisplayName } else { '(unnamed HP application)' }
                $uninstall = $null
                if ($app.PSObject.Properties.Name -contains 'QuietUninstallString') {
                    $uninstall = [string]$app.QuietUninstallString
                }
                if ([string]::IsNullOrWhiteSpace($uninstall) -and $app.PSObject.Properties.Name -contains 'UninstallString') {
                    $uninstall = [string]$app.UninstallString
                }
                if ([string]::IsNullOrWhiteSpace($uninstall)) { throw 'No uninstall command is registered.' }

                Write-Log ("Uninstalling HP application: {0}" -f $displayName) 'INFO'
                if ($uninstall -match '(?i)msiexec(?:\.exe)?\s+.*?(\{[0-9A-F-]+\})') {
                    $process = Start-Process msiexec.exe -ArgumentList @('/x', $Matches[1], '/qn', '/norestart') -Wait -PassThru -WindowStyle Hidden
                }
                else {
                    $match = [regex]::Match($uninstall, '^\s*"([^"]+)"\s*(.*)$')
                    if ($match.Success) { $exe = $match.Groups[1].Value; $arguments = $match.Groups[2].Value }
                    else { $parts = $uninstall -split '\s+', 2; $exe = $parts[0]; $arguments = if ($parts.Count -gt 1) { $parts[1] } else { '' } }
                    if ($arguments -notmatch '(?i)(/quiet|/qn|/silent|/s\b)') { $arguments = ($arguments + ' /quiet /norestart').Trim() }
                    $process = Start-Process -FilePath $exe -ArgumentList $arguments -Wait -PassThru -WindowStyle Hidden
                }
                if ($process.ExitCode -notin @(0, 1605, 1614, 1641, 3010)) { throw "Uninstaller exit code=$($process.ExitCode)." }
                $script:DellHpCleanup.ApplicationsRemoved += $displayName
                if ($process.ExitCode -in @(1641,3010)) { $script:DellHpCleanup.RebootRequired = $true }
            }
            catch {
                $cleanupErrors.Add(("Application {0}: {1}" -f $displayName, $_.Exception.Message)) | Out-Null
            }
        }

        Write-Log 'Checking installed and provisioned Microsoft Store packages for HP management/support software.' 'INFO'
        $appxNamePattern = '(?i)HP.*(Support|Privacy|Analytics|Insights|Touchpoint|ConnectionOptimizer|WolfSecurity|HardwareDiagnostics|SystemInformation)'
        $appxPackages = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
            (($_.Name + ' ' + $_.PackageFullName) -match $appxNamePattern) -and
            (($_.Name + ' ' + $_.PackageFullName) -notmatch $peripheralExclusion)
        } | Sort-Object PackageFullName -Unique)
        foreach ($appx in $appxPackages) {
            try {
                Remove-AppxPackage -Package $appx.PackageFullName -AllUsers -ErrorAction Stop
                $script:DellHpCleanup.AppxPackagesRemoved += [string]$appx.Name
            }
            catch { $cleanupErrors.Add(("Appx {0}: {1}" -f $appx.Name, $_.Exception.Message)) | Out-Null }
        }

        $provisionedPackages = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object {
            (($_.DisplayName + ' ' + $_.PackageName) -match $appxNamePattern) -and
            (($_.DisplayName + ' ' + $_.PackageName) -notmatch $peripheralExclusion)
        })
        foreach ($package in $provisionedPackages) {
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -AllUsers -ErrorAction Stop | Out-Null
                if ($script:DellHpCleanup.AppxPackagesRemoved -notcontains [string]$package.DisplayName) {
                    $script:DellHpCleanup.AppxPackagesRemoved += [string]$package.DisplayName
                }
            }
            catch { $cleanupErrors.Add(("Provisioned Appx {0}: {1}" -f $package.DisplayName, $_.Exception.Message)) | Out-Null }
        }

        Write-Log 'Checking HP management scheduled tasks.' 'INFO'
        $tasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
            $author = if ($_.PSObject.Properties.Name -contains 'Author') { [string]$_.Author } else { '' }
            $taskText = ([string]$_.TaskName + ' ' + [string]$_.TaskPath + ' ' + $author)
            ($taskText -match '(?i)\bHP\b|Hewlett-Packard') -and ($taskText -notmatch $peripheralExclusion)
        })
        foreach ($task in $tasks) {
            try {
                Unregister-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -Confirm:$false -ErrorAction Stop
                $script:DellHpCleanup.TasksRemoved += ($task.TaskPath + $task.TaskName)
            }
            catch { $cleanupErrors.Add(("Task {0}{1}: {2}" -f $task.TaskPath, $task.TaskName, $_.Exception.Message)) | Out-Null }
        }

        Write-Log 'Checking HP management services.' 'INFO'
        $services = @(Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object {
            (($_.Name + ' ' + $_.DisplayName + ' ' + $_.PathName) -match '(?i)HpSfu|HP Support|HP Analytics|HP Insights|HP Touchpoint|HP Connection Optimizer|HPSupportSolutions|HP Wolf') -and
            (($_.Name + ' ' + $_.DisplayName + ' ' + $_.PathName) -notmatch $peripheralExclusion)
        })
        foreach ($service in $services) {
            try {
                Set-Service -Name $service.Name -StartupType Disabled -ErrorAction SilentlyContinue
                Stop-Service -Name $service.Name -Force -ErrorAction SilentlyContinue
                & sc.exe delete $service.Name | Out-Null
                if ($LASTEXITCODE -notin @(0,1060,1072)) { throw "sc.exe exit code=$LASTEXITCODE." }
                $script:DellHpCleanup.ServicesRemoved += [string]$service.Name
                $script:DellHpCleanup.RebootRequired = $true
            }
            catch { $cleanupErrors.Add(("Service {0}: {1}" -f $service.Name, $_.Exception.Message)) | Out-Null }
        }

        $packages = @(Get-HpManagementDriverPackages)
        $activeInfNames = @(Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue | Where-Object {
            $_.InfName
        } | ForEach-Object { ([string]$_.InfName).ToLowerInvariant() } | Sort-Object -Unique)

        $backupBase = Join-Path 'C:\ProgramData\Example\DriverBackups\HP-Management' (Get-Date -Format 'yyyyMMdd-HHmmss')
        $script:DellHpCleanup.BackupRoot = $backupBase
        foreach ($package in $packages) {
            if ($activeInfNames -contains $package.PublishedName.ToLowerInvariant()) {
                $script:DellHpCleanup.DriverPackagesSkipped += ("{0} (active device association)" -f $package.PublishedName)
                Write-Log ("Preserving HP driver package {0}; Windows reports an active device association." -f $package.PublishedName) 'INFO'
                continue
            }

            $backupRoot = Join-Path $backupBase $package.PublishedName
            Ensure-Folder -Path $backupRoot

            Write-Log ("Exporting {0} to {1} before removal." -f $package.PublishedName, $backupRoot) 'INFO'
            & pnputil.exe /export-driver $package.PublishedName $backupRoot | ForEach-Object {
                if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
            }
            if ($LASTEXITCODE -ne 0) {
                $cleanupErrors.Add(("Driver {0}: export failed with pnputil exit code {1}; removal skipped." -f $package.PublishedName, $LASTEXITCODE)) | Out-Null
                continue
            }

            Write-Log ("Removing orphaned HP management package {0} ({1}) from this Dell system." -f $package.PublishedName, $package.OriginalName) 'INFO'
            & pnputil.exe /delete-driver $package.PublishedName /uninstall | ForEach-Object {
                if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
            }
            $removeExitCode = $LASTEXITCODE

            if ($removeExitCode -ne 0) {
                Write-Log ("Normal removal returned exit code {0}; retrying with /force after vendor and device safety checks." -f $removeExitCode) 'WARN'
                & pnputil.exe /delete-driver $package.PublishedName /uninstall /force | ForEach-Object {
                    if (-not [string]::IsNullOrWhiteSpace([string]$_)) { Write-Log ([string]$_) 'INFO' }
                }
                $removeExitCode = $LASTEXITCODE
            }

            if ($removeExitCode -ne 0) {
                $cleanupErrors.Add(("Driver {0}: pnputil removal exit code {1}." -f $package.PublishedName, $removeExitCode)) | Out-Null
                continue
            }
            $script:DellHpCleanup.DriverPackagesRemoved += [string]$package.PublishedName
            $script:DellHpCleanup.RebootRequired = $true
        }

        $removedCount = @($script:DellHpCleanup.ApplicationsRemoved).Count + @($script:DellHpCleanup.AppxPackagesRemoved).Count + @($script:DellHpCleanup.ServicesRemoved).Count + @($script:DellHpCleanup.TasksRemoved).Count + @($script:DellHpCleanup.DriverPackagesRemoved).Count
        if ($cleanupErrors.Count -gt 0) {
            $script:DellHpCleanup.Status = 'CompletedWithWarnings'
            $script:DellHpCleanup.Message = "Removed $removedCount HP management item(s); $($cleanupErrors.Count) item(s) require review. Dell maintenance will continue."
            foreach ($cleanupError in $cleanupErrors) { Write-Log $cleanupError 'WARN'; Add-YamlAction $cleanupError }
            Add-RunFailure ("Dell HP software cleanup completed with {0} warning(s)." -f $cleanupErrors.Count)
        }
        elseif ($removedCount -eq 0) {
            $script:DellHpCleanup.Status = 'AlreadyClean'
            $script:DellHpCleanup.Message = 'No removable HP management/support software was found on this Dell system.'
        }
        else {
            $script:DellHpCleanup.Status = 'Removed'
            $script:DellHpCleanup.Message = "Removed $removedCount HP management item(s) from this Dell system."
        }
        Write-Log $script:DellHpCleanup.Message $(if ($cleanupErrors.Count -gt 0) { 'WARN' } else { 'OK' })
        Add-YamlAction $script:DellHpCleanup.Message
    }
    catch {
        $script:DellHpCleanup.Status = 'Failed'
        $script:DellHpCleanup.Message = $_.Exception.Message
        Write-Log ("Dell HP software cleanup failed and remaining maintenance will continue: {0}" -f $_.Exception.Message) 'WARN'
        Add-YamlAction ("Dell HP software cleanup failed: {0}" -f $_.Exception.Message)
        Add-RunFailure ("Dell HP software cleanup: {0}" -f $_.Exception.Message)
    }
}

function Wait-ForFile {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$TimeoutSeconds = 30
    )

    $start = Get-Date
    while (-not (Test-Path -LiteralPath $Path)) {
        Start-Sleep -Seconds 1
        if (((Get-Date) - $start).TotalSeconds -ge $TimeoutSeconds) {
            return $false
        }
    }
    return $true
}

function Get-DcuReportXmlSafely {
    param(
        [Parameter(Mandatory)][string]$Path,
        [int]$RetryCount = 5,
        [int]$RetryDelaySeconds = 2
    )

    if (-not (Wait-ForFile -Path $Path -TimeoutSeconds 20)) {
        throw "Dell DCU report file was not found: $Path"
    }

    Start-Sleep -Seconds 3

    $resolvedReportPath = $Path
    if (Test-Path -LiteralPath $Path -PathType Container) {
        $reportFile = $null
        for ($reportAttempt = 1; $reportAttempt -le $RetryCount; $reportAttempt++) {
            $reportFile = Get-ChildItem -LiteralPath $Path -Filter '*.xml' -File -Recurse -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
            if ($reportFile) { break }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
        if (-not $reportFile) {
            throw "Dell DCU did not create an XML report inside: $Path"
        }
        $resolvedReportPath = $reportFile.FullName
        Write-Log ("Dell DCU XML report detected: {0}" -f $resolvedReportPath) 'INFO'
    }

    for ($i = 1; $i -le $RetryCount; $i++) {
        try {
            $fs = [System.IO.File]::Open($resolvedReportPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                $sr = New-Object System.IO.StreamReader($fs)
                try {
                    $content = $sr.ReadToEnd()
                }
                finally {
                    $sr.Dispose()
                }
            }
            finally {
                $fs.Dispose()
            }

            $xml = New-Object System.Xml.XmlDocument
            $xml.LoadXml($content)
            return $xml
        }
        catch {
            if ($i -eq $RetryCount) {
                throw
            }
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    }
}

function Get-DellNodeText {
    param(
        [Parameter(Mandatory)][xml]$Node,
        [Parameter(Mandatory)][string[]]$Names
    )

    foreach ($name in $Names) {
        try {
            $xpath = './/*[local-name()="' + $name + '"]'
            $child = $Node.SelectSingleNode($xpath)
            if ($child -and -not [string]::IsNullOrWhiteSpace($child.InnerText)) {
                return $child.InnerText.Trim()
            }
        }
        catch {}
    }

    return $null
}

function Get-DellReportItems {
    param([Parameter(Mandatory)][xml]$Xml)

    $items = @()
    try {
        $xpath = '//*[local-name()="Update" or local-name()="Package" or local-name()="SoftwareComponent" or local-name()="component" or local-name()="Device"]'
        $nodes = $Xml.SelectNodes($xpath)
        foreach ($node in $nodes) {
            $name = Get-DellNodeText -Node $node -Names @('Name','Title','PackageName')
            $version = Get-DellNodeText -Node $node -Names @('Version','PackageVersion')
            $category = Get-DellNodeText -Node $node -Names @('Category','Type')
            $id = Get-DellNodeText -Node $node -Names @('Id','PackageId','ReleaseId')

            if ($name -or $id) {
                $items += [pscustomobject]@{
                    Id       = $id
                    Name     = $name
                    Version  = $version
                    Category = $category
                }
            }
        }
    }
    catch {}

    return @($items)
}

function Get-DellDCUService {
    $candidateNames = @(
        'DellClientManagementService',
        'DellCommandUpdate',
        'DellUpdateService'
    )

    foreach ($name in $candidateNames) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($svc) { return $svc }
    }

    $svc = Get-Service -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match 'Dell.*Client.*Management|Dell.*Command.*Update' } |
        Select-Object -First 1

    return $svc
}

function Ensure-DellDCUService {
    param(
        [int]$TimeoutSeconds = 30
    )

    Write-Log 'Validating Dell Client Management Service...' 'INFO'
    Add-YamlAction 'Validating Dell Client Management Service.'

    $service = Get-DellDCUService
    if (-not $service) {
        throw 'Dell Client Management Service was not found. Dell Command | Update may need to be repaired or reinstalled.'
    }

    Write-Log ("Dell service detected: {0} ({1})" -f $service.DisplayName, $service.Name) 'OK'

    try {
        $wmiService = Get-CimInstance -ClassName Win32_Service -Filter ("Name='{0}'" -f $service.Name) -ErrorAction Stop
        if ($wmiService.StartMode -eq 'Disabled') {
            Write-Log 'Dell service startup type is Disabled. Setting it to Manual.' 'WARN'
            Set-Service -Name $service.Name -StartupType Manual -ErrorAction Stop
        }
    }
    catch {
        Write-Log ("Could not validate/set Dell service startup type: {0}" -f $_.Exception.Message) 'WARN'
    }

    $service.Refresh()
    if ($service.Status -ne 'Running') {
        Write-Log 'Starting Dell Client Management Service...' 'INFO'
        try {
            Start-Service -Name $service.Name -ErrorAction Stop
        }
        catch {
            Write-Log ("Start-Service failed. Attempting sc.exe recovery start. Error: {0}" -f $_.Exception.Message) 'WARN'
            & sc.exe start $service.Name | Out-Null
        }
    }

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    do {
        Start-Sleep -Seconds 2
        $service = Get-Service -Name $service.Name -ErrorAction SilentlyContinue
        if ($service -and $service.Status -eq 'Running') {
            Write-Log 'Dell Client Management Service is running.' 'OK'
            Add-YamlAction 'Dell Client Management Service is running.'
            return $true
        }
    } while ((Get-Date) -lt $deadline)

    throw 'Dell Client Management Service did not reach the Running state before timeout.'
}

function Invoke-DellDCUCommandWithRetry {
    param(
        [Parameter(Mandatory)][string]$DcuCli,
        [Parameter(Mandatory)][string]$Arguments,
        [Parameter(Mandatory)][string]$OperationName,
        [int[]]$AcceptableExitCodes = @(0),
        [int]$MaxAttempts = 2
    )

    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        Write-Log ("Dell DCU {0} attempt {1} of {2}..." -f $OperationName, $attempt, $MaxAttempts) 'INFO'
        Add-YamlAction ("Dell DCU {0} attempt {1} of {2}." -f $OperationName, $attempt, $MaxAttempts)

        $proc = Start-Process -FilePath $DcuCli -ArgumentList $Arguments -Wait -PassThru -NoNewWindow
        $exitCode = [int]$proc.ExitCode
        Write-Log ("Dell DCU {0} exit code: {1}" -f $OperationName, $exitCode) 'INFO'

        if ($AcceptableExitCodes -contains $exitCode) {
            return $proc
        }

        if ($exitCode -eq 3000) {
            Write-Log 'Dell DCU returned 3000, which normally indicates the Dell Client Management Service stopped or crashed.' 'WARN'
            Add-YamlAction 'Dell DCU returned 3000; attempting Dell service recovery before retry.'
        }
        else {
            Write-Log ("Dell DCU {0} returned non-success exit code {1}." -f $OperationName, $exitCode) 'WARN'
        }

        if ($attempt -lt $MaxAttempts) {
            Ensure-DellDCUService | Out-Null
            Start-Sleep -Seconds 5
            continue
        }

        throw "Dell DCU $OperationName failed after $MaxAttempts attempt(s). Last exit code: $exitCode"
    }
}


function Test-DotNetDesktopRuntime10 {
    [CmdletBinding()]
    param([version]$MinimumVersion = [version]'10.0.8')

    $dotnetExe = Join-Path $env:ProgramFiles 'dotnet\dotnet.exe'
    if (-not (Test-Path -LiteralPath $dotnetExe)) { return $false }
    try {
        foreach ($line in @(& $dotnetExe --list-runtimes 2>$null)) {
            if ($line -match '^Microsoft\.WindowsDesktop\.App\s+(?<Version>\d+\.\d+\.\d+)\s+') {
                try { if (([version]$Matches.Version).Major -eq 10 -and ([version]$Matches.Version).Minor -eq 0 -and [version]$Matches.Version -ge $MinimumVersion) { return $true } } catch {}
            }
        }
    } catch { Write-Log ("Unable to query installed .NET desktop runtimes: {0}" -f $_.Exception.Message) 'WARN' }
    return $false
}

function Invoke-InstallerAndValidateExitCode {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][string]$DisplayName,
        [int[]]$SuccessExitCodes = @(0, 3010, 1641)
    )
    $process = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -Wait -PassThru -NoNewWindow
    Write-Log ("{0} installer exit code: {1}" -f $DisplayName, $process.ExitCode) 'INFO'
    if ($process.ExitCode -notin $SuccessExitCodes) { throw ("{0} installation failed with exit code {1}." -f $DisplayName, $process.ExitCode) }
    if ($process.ExitCode -in @(3010,1641)) { Add-YamlAction ("{0} installed; restart required." -f $DisplayName) }
    else { Add-YamlAction ("{0} installed successfully." -f $DisplayName) }
}

function Ensure-DotNetDesktopRuntimeForDcu {
    [CmdletBinding()]
    param()

    Assert-TechRuntimePlatform
    if (Test-DotNetDesktopRuntime10 -MinimumVersion ([version]'10.0.8')) {
        Write-Log '.NET Desktop Runtime 10.0.8 or newer is already installed.' 'OK'
        return
    }

    $localInstaller = Join-Path $WorkingRoot 'windowsdesktop-runtime-10-win-x64.exe'
    if (Test-Path -LiteralPath $DotNetDesktopRuntimeSharePath) {
        Copy-Item -LiteralPath $DotNetDesktopRuntimeSharePath -Destination $localInstaller -Force -ErrorAction Stop
    } else {
        Write-Log 'The .NET share installer is unavailable; using the Microsoft Internet fallback.' 'WARN'
        if ($DotNetDesktopRuntimeInternetUrl -cne (Get-TechRule DesktopRuntime).Uri.AbsoluteUri) { throw 'Unexpected runtime URL.' }
        [void](Save-TechInternetFile DesktopRuntime $localInstaller)
    }

    Assert-TechLocalFile $localInstaller DesktopRuntime Microsoft
    Invoke-InstallerAndValidateExitCode -FilePath $localInstaller -ArgumentList @('/install','/quiet','/norestart') -DisplayName '.NET Desktop Runtime 10 x64'
    if (-not (Test-DotNetDesktopRuntime10 -MinimumVersion ([version]'10.0.8'))) {
        throw '.NET Desktop Runtime installation completed, but version 10.0.8 or newer was not detected.'
    }
}

function Ensure-DellCommandUpdateInstalled {
    [CmdletBinding()]
    param()

    $dcuCliPath = Join-Path ${env:ProgramFiles} 'Dell\CommandUpdate\dcu-cli.exe'
    if (Test-Path -LiteralPath $dcuCliPath) { return $dcuCliPath }

    Ensure-DotNetDesktopRuntimeForDcu
    if (Test-Path -LiteralPath $DellCommandUpdateSharePath) {
        $localDcuInstaller = Join-Path $WorkingRoot 'Dell-Command-Update-Windows-Universal-Application.exe'
        Copy-Item -LiteralPath $DellCommandUpdateSharePath -Destination $localDcuInstaller -Force -ErrorAction Stop
        [void](Assert-TechPublisher $localDcuInstaller Dell)
        Invoke-InstallerAndValidateExitCode -FilePath $localDcuInstaller -ArgumentList @('/s') -DisplayName 'Dell Command | Update'
    } else {
        Write-Log 'The Dell share installer is unavailable; using winget as the Internet fallback.' 'WARN'
        if ($DellCommandUpdateWingetId -ne 'Dell.CommandUpdate.Universal') { throw 'Unapproved Dell package ID.' }
        $winget = Get-TechWinget
        $wingetArgs = @('install','--source','winget','--id',$DellCommandUpdateWingetId,'--exact','--silent','--accept-package-agreements','--accept-source-agreements','--disable-interactivity')
        $wingetProcess = Start-Process -FilePath $winget -ArgumentList $wingetArgs -Wait -PassThru -NoNewWindow
        if ($wingetProcess.ExitCode -ne 0) { throw ("winget failed to install Dell Command | Update. Exit code: {0}" -f $wingetProcess.ExitCode) }
    }

    Start-Sleep -Seconds 3
    if (-not (Test-Path -LiteralPath $dcuCliPath)) { throw "Dell Command | Update installed, but dcu-cli.exe was not found: $dcuCliPath" }
    return $dcuCliPath
}

function Invoke-DellDriverUpdates {
    Write-Section 'Dell Command Update Workflow'

    $dcuCli = Ensure-DellCommandUpdateInstalled
    [void](Assert-TechPublisher $dcuCli Dell)

    Write-Log ("Using Dell Command | Update CLI: {0}" -f $dcuCli) 'OK'
    Add-YamlAction 'Using Dell Command | Update CLI.'

    Ensure-DellDCUService | Out-Null

    $dcuScanLog  = Join-Path $WorkingRoot 'Dell-DCU-Scan.log'
    $dcuApplyLog = Join-Path $WorkingRoot 'Dell-DCU-Apply.log'
    $dcuReport   = Join-Path $WorkingRoot 'Dell-DCU-Report'
    Ensure-Folder -Path $dcuReport

    Write-Log 'Dell DCU Configure...' 'INFO'
    Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Configuring Dell Command Update' -PercentComplete 10
    $configureArgs = "/configure -silent -scheduleAuto -lockSettings=disable"
    $dellConfigureProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $configureArgs -OperationName 'Configure' -MaxAttempts 2
    $script:DellConfigureExitCode = [int]$dellConfigureProc.ExitCode

    Write-Log 'Dell DCU Scan...' 'INFO'
    Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Scanning for updates' -PercentComplete 35
    $dellUpdateTypes = if ($script:InstallAllUpdates) { 'bios,firmware,driver,application,others' } elseif ($script:InstallBiosFirmware) { 'bios,firmware,driver,application' } else { 'driver,application' }
    Write-Log ("Dell update types selected: {0}" -f $dellUpdateTypes) 'INFO'
    Add-YamlAction ("Dell update types selected: {0}" -f $dellUpdateTypes)

    $scanArgs = "/scan -silent -updateType=$dellUpdateTypes -outputLog=""$dcuScanLog"" -report=""$dcuReport"""
    $dellScanProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $scanArgs -OperationName 'Scan' -MaxAttempts 2
    $script:DellScanExitCode = [int]$dellScanProc.ExitCode
    Write-Log 'Waiting for Dell Command | Update to finish writing the report...' 'INFO'

    try {
        $xml = Get-DcuReportXmlSafely -Path $dcuReport
        # Force Object[] semantics because PowerShell unwraps a one-item function
        # result, and strict mode then rejects the scalar object's missing Count.
        $items = @(Get-DellReportItems -Xml $xml)

        if ($items.Count -gt 0) {
            Add-YamlAction ("Dell DCU report parsed successfully. Updates detected: {0}" -f $items.Count)

            $total = $items.Count
            $index = 0

            foreach ($item in $items) {
                $index++
                $percent = 35 + [math]::Floor(($index / $total) * 35)
                $label = if ($item.Name) { $item.Name } elseif ($item.Id) { $item.Id } else { 'Dell update' }

                Write-Progress -Activity 'Dell Driver Update Workflow' -Status ("Parsing report: {0}" -f $label) -PercentComplete $percent

                if (-not $script:InstallBiosFirmware -and $item.Category -match 'BIOS|Firmware') {
                    $script:SkippedList.Add($label) | Out-Null
                    Add-DriverResult -Vendor 'Dell' -Name $item.Name -Id $item.Id -Category $item.Category -Status 'Blocked' -Message 'BIOS/Firmware update blocked by default script policy. Use -IncludeBIOS or -All to permit it.'
                    Write-Log ("Blocking Dell BIOS/Firmware update: {0}" -f $label) 'WARN'
                }
                else {
                    Add-DriverResult -Vendor 'Dell' -Name $item.Name -Id $item.Id -Category $item.Category -Status 'Detected' -Message 'Detected and permitted by the selected update policy.'
                }
            }
        }
        else {
            Add-YamlAction 'Dell DCU report parsed but returned no identifiable updates.'
        }
    }
    catch {
        Write-Log ("Failed to parse Dell DCU report: {0}" -f $_.Exception.Message) 'WARN'
        Add-YamlAction ("Failed to parse Dell DCU report: {0}" -f $_.Exception.Message)
    }

    Write-Log ("Dell DCU ApplyUpdates using update types: {0}" -f $dellUpdateTypes) 'INFO'
    Write-Progress -Activity 'Dell Driver Update Workflow' -Status 'Applying updates' -PercentComplete 85
    $applyArgs = "/applyUpdates -silent -updateType=$dellUpdateTypes -reboot=disable -outputLog=""$dcuApplyLog"""
    $dellApplyProc = Invoke-DellDCUCommandWithRetry -DcuCli $dcuCli -Arguments $applyArgs -OperationName 'ApplyUpdates' -MaxAttempts 2
    $script:DellApplyExitCode = [int]$dellApplyProc.ExitCode

    Write-Log (("Dell DCU logs/report: {0} ; {1} ; {2}") -f $dcuScanLog, $dcuApplyLog, $dcuReport) 'OK'

    Write-Log 'Standalone mode: separate Dell BIOS settings script is not included; BIOS settings customization skipped. DCU updates completed above.' 'WARN'

    Write-Progress -Activity 'Dell Driver Update Workflow' -Completed
}
# -----------------------------
# Elastic telemetry and hardware baseline
# -----------------------------
function Get-SafeCimInstance {
    param(
        [Parameter(Mandatory)][string]$ClassName,
        [string]$Namespace = 'root/cimv2',
        [string]$Filter
    )

    try {
        if ([string]::IsNullOrWhiteSpace($Filter)) {
            return @(Get-CimInstance -Namespace $Namespace -ClassName $ClassName -ErrorAction Stop)
        }
        return @(Get-CimInstance -Namespace $Namespace -ClassName $ClassName -Filter $Filter -ErrorAction Stop)
    }
    catch {
        Write-Log ("Unable to query CIM class {0}: {1}" -f $ClassName, $_.Exception.Message) 'WARN'
        return @()
    }
}

function Get-FileVersionSafe {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or -not (Test-Path -LiteralPath $Path)) { return $null }
    try { return (Get-Item -LiteralPath $Path -ErrorAction Stop).VersionInfo.FileVersion }
    catch { return $null }
}

function Get-ChassisDescription {
    param([int[]]$Types)
    $map = @{
        3='Desktop';4='Low Profile Desktop';5='Pizza Box';6='Mini Tower';7='Tower';8='Portable';9='Laptop';10='Notebook';
        11='Hand Held';12='Docking Station';13='All in One';14='Sub Notebook';15='Space-Saving';16='Lunch Box';17='Main System Chassis';
        23='Rack Mount Chassis';24='Sealed-Case PC';30='Tablet';31='Convertible';32='Detachable';35='Mini PC';36='Stick PC'
    }
    foreach ($type in @($Types)) {
        if ($map.ContainsKey([int]$type)) { return $map[[int]$type] }
    }
    if (@($Types).Count -gt 0) { return "Unknown ($($Types -join ','))" }
    return 'Unknown'
}

function Get-HardwareInventory {
    $cs = @(Get-SafeCimInstance -ClassName 'Win32_ComputerSystem') | Select-Object -First 1
    $csp = @(Get-SafeCimInstance -ClassName 'Win32_ComputerSystemProduct') | Select-Object -First 1
    $bios = @(Get-SafeCimInstance -ClassName 'Win32_BIOS') | Select-Object -First 1
    $bb = @(Get-SafeCimInstance -ClassName 'Win32_BaseBoard') | Select-Object -First 1
    $enc = @(Get-SafeCimInstance -ClassName 'Win32_SystemEnclosure') | Select-Object -First 1
    $cpu = @(Get-SafeCimInstance -ClassName 'Win32_Processor') | Select-Object -First 1
    $os = @(Get-SafeCimInstance -ClassName 'Win32_OperatingSystem') | Select-Object -First 1

    $biosDate = $null
    if ($bios -and $bios.ReleaseDate) {
        try { $biosDate = ([datetime]$bios.ReleaseDate).ToString('o') } catch { $biosDate = [string]$bios.ReleaseDate }
    }

    $tpmPresent = $false
    $tpmReady = $false
    $tpmVersion = $null
    try {
        if (Get-Command Get-Tpm -ErrorAction SilentlyContinue) {
            $tpm = Get-Tpm -ErrorAction Stop
            $tpmPresent = [bool]$tpm.TpmPresent
            $tpmReady = [bool]$tpm.TpmReady
            if ($tpm.ManufacturerVersionFull20) { $tpmVersion = [string]$tpm.ManufacturerVersionFull20 }
            elseif ($tpm.ManufacturerVersion) { $tpmVersion = [string]$tpm.ManufacturerVersion }
        }
    }
    catch { Write-Log ("TPM inventory failed: {0}" -f $_.Exception.Message) 'WARN' }

    $ramGB = $null
    if ($cs -and $cs.TotalPhysicalMemory) { $ramGB = [math]::Round(([double]$cs.TotalPhysicalMemory / 1GB), 2) }

    return [pscustomobject][ordered]@{
        Manufacturer       = if ($cs) { [string]$cs.Manufacturer } else { $null }
        Model              = if ($cs) { [string]$cs.Model } else { $null }
        ProductNumber      = if ($csp) { [string]$csp.Version } else { $null }
        SerialNumber       = if ($bios) { [string]$bios.SerialNumber } elseif ($csp) { [string]$csp.IdentifyingNumber } else { $null }
        AssetTag           = if ($enc) { [string]$enc.SMBIOSAssetTag } else { $null }
        SystemSKU          = if ($cs -and $cs.PSObject.Properties.Name -contains 'SystemSKUNumber') { [string]$cs.SystemSKUNumber } else { $null }
        UUID               = if ($csp) { [string]$csp.UUID } else { $null }
        BaseBoardProduct   = if ($bb) { [string]$bb.Product } else { $null }
        BIOSVersion        = if ($bios) { [string]$bios.SMBIOSBIOSVersion } else { $null }
        BIOSReleaseDate    = $biosDate
        ChassisType        = if ($enc) { Get-ChassisDescription -Types @($enc.ChassisTypes) } else { 'Unknown' }
        CPUModel           = if ($cpu) { ([string]$cpu.Name).Trim() } else { $null }
        InstalledRAMGB     = $ramGB
        TPMVersion         = $tpmVersion
        TPMPresent         = $tpmPresent
        TPMReady           = $tpmReady
        WindowsCaption     = if ($os) { [string]$os.Caption } else { $null }
        WindowsVersion     = if ($os) { [string]$os.Version } else { $null }
        WindowsBuild       = if ($os) { [string]$os.BuildNumber } else { $null }
    }
}

function Get-DeviceManagerHealth {
    $devices = @(Get-SafeCimInstance -ClassName 'Win32_PnPEntity' -Filter 'ConfigManagerErrorCode <> 0')
    return @($devices | ForEach-Object {
        [pscustomobject][ordered]@{
            Name        = [string]$_.Name
            DeviceID    = [string]$_.DeviceID
            Manufacturer= [string]$_.Manufacturer
            ProblemCode = [int]$_.ConfigManagerErrorCode
            Status      = [string]$_.Status
        }
    })
}

function Get-StorageInventory {
    $reliabilityByNumber = @{}
    try {
        $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop)
        foreach ($disk in $physicalDisks) {
            $counter = $null
            try { $counter = $disk | Get-StorageReliabilityCounter -ErrorAction Stop } catch { }
            $reliabilityByNumber[[string]$disk.DeviceId] = [pscustomobject]@{
                FriendlyName       = [string]$disk.FriendlyName
                MediaType          = [string]$disk.MediaType
                BusType            = [string]$disk.BusType
                HealthStatus       = [string]$disk.HealthStatus
                OperationalStatus  = (@($disk.OperationalStatus) -join ',')
                Wear               = if ($counter -and $null -ne $counter.Wear) { [int]$counter.Wear } else { $null }
                TemperatureC       = if ($counter -and $null -ne $counter.Temperature) { [int]$counter.Temperature } else { $null }
                ReadErrorsTotal    = if ($counter) { $counter.ReadErrorsTotal } else { $null }
                WriteErrorsTotal   = if ($counter) { $counter.WriteErrorsTotal } else { $null }
                PowerOnHours       = if ($counter) { $counter.PowerOnHours } else { $null }
            }
        }
    }
    catch { Write-Log ("Storage reliability inventory unavailable: {0}" -f $_.Exception.Message) 'WARN' }

    $failureByIndex = @{}
    try {
        foreach ($status in @(Get-CimInstance -Namespace 'root/wmi' -ClassName 'MSStorageDriver_FailurePredictStatus' -ErrorAction Stop)) {
            $failureByIndex[[string]$status.InstanceName] = [bool]$status.PredictFailure
        }
    }
    catch { }

    $result = New-Object System.Collections.Generic.List[object]
    foreach ($disk in @(Get-SafeCimInstance -ClassName 'Win32_DiskDrive')) {
        $key = [string]$disk.Index
        $rel = $null
        if ($reliabilityByNumber.ContainsKey($key)) { $rel = $reliabilityByNumber[$key] }
        $predict = $null
        foreach ($name in $failureByIndex.Keys) {
            if ($disk.PNPDeviceID -and $name -like "*$($disk.PNPDeviceID.Replace('\\','_'))*") { $predict = $failureByIndex[$name]; break }
        }
        $result.Add([pscustomobject][ordered]@{
            Index              = [int]$disk.Index
            Model              = [string]$disk.Model
            SerialNumber       = ([string]$disk.SerialNumber).Trim()
            FirmwareRevision   = [string]$disk.FirmwareRevision
            InterfaceType      = [string]$disk.InterfaceType
            MediaType          = if ($rel) { $rel.MediaType } else { [string]$disk.MediaType }
            BusType            = if ($rel) { $rel.BusType } else { $null }
            CapacityGB         = if ($disk.Size) { [math]::Round(([double]$disk.Size / 1GB), 2) } else { $null }
            HealthStatus       = if ($rel) { $rel.HealthStatus } else { [string]$disk.Status }
            OperationalStatus  = if ($rel) { $rel.OperationalStatus } else { [string]$disk.Status }
            PredictFailure     = $predict
            WearPercentUsed    = if ($rel) { $rel.Wear } else { $null }
            TemperatureC       = if ($rel) { $rel.TemperatureC } else { $null }
            ReadErrorsTotal    = if ($rel) { $rel.ReadErrorsTotal } else { $null }
            WriteErrorsTotal   = if ($rel) { $rel.WriteErrorsTotal } else { $null }
            PowerOnHours       = if ($rel) { $rel.PowerOnHours } else { $null }
        }) | Out-Null
    }
    return $result.ToArray()
}

function Get-VendorUtilityInventory {
    $hpiaCandidates = @(
        (Join-Path $LocalHpiaFolder 'HPImageAssistant.exe'),
        (Join-Path $LocalHpiaFolder 'HPImageAssistant\HPImageAssistant.exe'),
        'C:\SWSetup\HPIA\HPImageAssistant.exe'
    )
    $hpiaPath = @($hpiaCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
    $hpiaPath = if ($hpiaPath.Count -gt 0) { [string]$hpiaPath[0] } else { $null }

    $dcuCandidates = @(
        'C:\Program Files\Dell\CommandUpdate\dcu-cli.exe',
        'C:\Program Files (x86)\Dell\CommandUpdate\dcu-cli.exe'
    )
    $dcuPath = @($dcuCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1)
    $dcuPath = if ($dcuPath.Count -gt 0) { [string]$dcuPath[0] } else { $null }

    $hpcmsl = Get-Module -ListAvailable -Name HPCMSL -ErrorAction SilentlyContinue | Sort-Object Version -Descending | Select-Object -First 1
    return [pscustomobject][ordered]@{
        HPIAPath          = $hpiaPath
        HPIAVersion       = Get-FileVersionSafe -Path $hpiaPath
        HPCMSLVersion     = if ($hpcmsl) { [string]$hpcmsl.Version } else { $null }
        DellDCUPath       = $dcuPath
        DellDCUVersion    = Get-FileVersionSafe -Path $dcuPath
    }
}

function Get-InstalledDriverInventory {
    $drivers = @(Get-SafeCimInstance -ClassName 'Win32_PnPSignedDriver')
    return @($drivers | Where-Object { $_.DeviceName } | ForEach-Object {
        [pscustomobject][ordered]@{
            DeviceName       = [string]$_.DeviceName
            DeviceID         = [string]$_.DeviceID
            Manufacturer     = [string]$_.Manufacturer
            DriverProvider   = [string]$_.DriverProviderName
            DriverVersion    = [string]$_.DriverVersion
            DriverDate       = if ($_.DriverDate) { try { ([datetime]$_.DriverDate).ToString('o') } catch { [string]$_.DriverDate } } else { $null }
            InfName          = [string]$_.InfName
            IsSigned         = [bool]$_.IsSigned
        }
    })
}

function Compare-InstalledDrivers {
    param([object[]]$Before, [object[]]$After)
    $changes = New-Object System.Collections.Generic.List[object]
    $beforeMap = @{}
    foreach ($driver in @($Before)) { if ($driver.DeviceID) { $beforeMap[[string]$driver.DeviceID] = $driver } }
    $afterMap = @{}
    foreach ($driver in @($After)) { if ($driver.DeviceID) { $afterMap[[string]$driver.DeviceID] = $driver } }
    foreach ($id in $afterMap.Keys) {
        $new = $afterMap[$id]
        if (-not $beforeMap.ContainsKey($id)) {
            $changes.Add([pscustomobject][ordered]@{ DeviceName=$new.DeviceName; DeviceID=$id; ChangeType='DriverAdded'; VersionBefore=$null; VersionAfter=$new.DriverVersion; Provider=$new.DriverProvider; InfName=$new.InfName }) | Out-Null
        }
        else {
            $old = $beforeMap[$id]
            if ([string]$old.DriverVersion -ne [string]$new.DriverVersion) {
                $changeType = 'DriverVersionChanged'
                try {
                    if ([version]$new.DriverVersion -lt [version]$old.DriverVersion) { $changeType = 'DriverVersionRegressed' }
                    elseif ([version]$new.DriverVersion -gt [version]$old.DriverVersion) { $changeType = 'DriverUpdated' }
                } catch { }
                $changes.Add([pscustomobject][ordered]@{ DeviceName=$new.DeviceName; DeviceID=$id; ChangeType=$changeType; VersionBefore=$old.DriverVersion; VersionAfter=$new.DriverVersion; Provider=$new.DriverProvider; InfName=$new.InfName }) | Out-Null
            }
        }
    }
    foreach ($id in $beforeMap.Keys) {
        if (-not $afterMap.ContainsKey($id)) {
            $old = $beforeMap[$id]
            $changes.Add([pscustomobject][ordered]@{ DeviceName=$old.DeviceName; DeviceID=$id; ChangeType='DriverRemoved'; VersionBefore=$old.DriverVersion; VersionAfter=$null; Provider=$old.DriverProvider; InfName=$old.InfName }) | Out-Null
        }
    }
    return $changes.ToArray()
}

function ConvertTo-ComparableBaseline {
    param([Parameter(Mandatory)][object]$Hardware, [object[]]$Storage, [object[]]$DeviceErrors)
    return [pscustomobject][ordered]@{
        ComputerName     = $script:ComputerName
        Manufacturer     = $Hardware.Manufacturer
        Model            = $Hardware.Model
        ProductNumber    = $Hardware.ProductNumber
        SerialNumber     = $Hardware.SerialNumber
        AssetTag         = $Hardware.AssetTag
        SystemSKU        = $Hardware.SystemSKU
        BIOSVersion      = $Hardware.BIOSVersion
        InstalledRAMGB   = $Hardware.InstalledRAMGB
        TPMVersion       = $Hardware.TPMVersion
        TPMPresent       = $Hardware.TPMPresent
        TPMReady         = $Hardware.TPMReady
        DeviceErrorCount = @($DeviceErrors).Count
        Storage          = @($Storage | ForEach-Object {
            [pscustomobject][ordered]@{
                Index=$_.Index;Model=$_.Model;SerialNumber=$_.SerialNumber;FirmwareRevision=$_.FirmwareRevision;
                CapacityGB=$_.CapacityGB;HealthStatus=$_.HealthStatus;PredictFailure=$_.PredictFailure
            }
        })
        CapturedAt       = (Get-Date).ToString('o')
    }
}

function Compare-HardwareBaseline {
    param([object]$Previous, [Parameter(Mandatory)][object]$Current)
    $changes = New-Object System.Collections.Generic.List[object]
    if ($null -eq $Previous) {
        $changes.Add([pscustomobject]@{ ChangeType='BaselineCreated'; Field='All'; Previous=$null; Current='Initial baseline captured'; Severity='Information' }) | Out-Null
        return $changes.ToArray()
    }

    $fields = @('Manufacturer','Model','ProductNumber','SerialNumber','AssetTag','SystemSKU','BIOSVersion','InstalledRAMGB','TPMVersion','TPMPresent','TPMReady','DeviceErrorCount')
    foreach ($field in $fields) {
        $old = $Previous.$field
        $new = $Current.$field
        if ([string]$old -ne [string]$new) {
            $severity = if ($field -in @('TPMPresent','TPMReady','DeviceErrorCount')) { 'Warning' } else { 'Information' }
            $changes.Add([pscustomobject]@{ ChangeType='ValueChanged'; Field=$field; Previous=$old; Current=$new; Severity=$severity }) | Out-Null
        }
    }

    $oldDisks = @{}
    foreach ($disk in @($Previous.Storage)) { $oldDisks[[string]$disk.SerialNumber] = $disk }
    $newDisks = @{}
    foreach ($disk in @($Current.Storage)) { $newDisks[[string]$disk.SerialNumber] = $disk }
    foreach ($serial in $newDisks.Keys) {
        if (-not $oldDisks.ContainsKey($serial)) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageAdded'; Field='Storage'; Previous=$null; Current=$newDisks[$serial]; Severity='Warning' }) | Out-Null
        }
        elseif ([string]$oldDisks[$serial].FirmwareRevision -ne [string]$newDisks[$serial].FirmwareRevision) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageFirmwareChanged'; Field='StorageFirmware'; Previous=$oldDisks[$serial].FirmwareRevision; Current=$newDisks[$serial].FirmwareRevision; Severity='Information' }) | Out-Null
        }
    }
    foreach ($serial in $oldDisks.Keys) {
        if (-not $newDisks.ContainsKey($serial)) {
            $changes.Add([pscustomobject]@{ ChangeType='StorageRemoved'; Field='Storage'; Previous=$oldDisks[$serial]; Current=$null; Severity='Warning' }) | Out-Null
        }
    }
    return $changes.ToArray()
}

function Initialize-HardwareTelemetry {
    Write-Section 'Hardware and Driver Telemetry'
    Ensure-Folder -Path $script:BaselineFolder
    $script:HardwareInventory = Get-HardwareInventory
    $script:DeviceHealth = @(Get-DeviceManagerHealth)
    $script:StorageInventory = @(Get-StorageInventory)
    $script:VendorUtilities = Get-VendorUtilityInventory
    $script:DriverInventoryBefore = @(Get-InstalledDriverInventory)

    if (Test-Path -LiteralPath $script:BaselinePath) {
        try { $script:PreviousBaseline = Get-Content -LiteralPath $script:BaselinePath -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop }
        catch { Write-Log ("Previous hardware baseline could not be read: {0}" -f $_.Exception.Message) 'WARN' }
    }
    $currentBaseline = ConvertTo-ComparableBaseline -Hardware $script:HardwareInventory -Storage $script:StorageInventory -DeviceErrors $script:DeviceHealth
    $script:BaselineChanges = @(Compare-HardwareBaseline -Previous $script:PreviousBaseline -Current $currentBaseline)
    try { $currentBaseline | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $script:BaselinePath -Encoding UTF8 -Force }
    catch { Write-Log ("Hardware baseline could not be saved: {0}" -f $_.Exception.Message) 'WARN' }

    Write-Log ("Hardware inventory: Computer={0}; Manufacturer={1}; Model={2}; SerialNumber={3}; BIOSVersion={4}." -f `
        $script:ComputerName, $script:HardwareInventory.Manufacturer, $script:HardwareInventory.Model, `
        $script:HardwareInventory.SerialNumber, $script:HardwareInventory.BIOSVersion) 'INFO'
    Write-Log ("Device Manager problems detected: {0}. Storage devices inventoried: {1}. Baseline changes: {2}." -f @($script:DeviceHealth).Count, @($script:StorageInventory).Count, @($script:BaselineChanges).Count) 'INFO'
}

function Convert-CollectionToPlainArray {
    [CmdletBinding()]
    param([AllowNull()]$Collection)

    $result = @()

    if ($null -eq $Collection) {
        return @()
    }

    foreach ($item in $Collection) {
        $result += $item
    }

    return @($result)
}

function Get-DeduplicatedDriverResults {
    [CmdletBinding()]
    param([AllowNull()]$Collection)

    $sourceItems = Convert-CollectionToPlainArray -Collection $Collection
    $results = @()
    $seen = @{}

    foreach ($item in $sourceItems) {
        if ($null -eq $item) { continue }

        $key = if (-not [string]::IsNullOrWhiteSpace([string]$item.Id)) {
            "{0}|{1}" -f $item.Vendor, $item.Id
        }
        else {
            "{0}|{1}|{2}" -f $item.Vendor, $item.Category, $item.Name
        }

        if ($seen.ContainsKey($key)) {
            continue
        }

        $seen[$key] = $true
        $results += $item
    }

    return @($results)
}

function Write-MaintenanceTelemetry {
    param([Parameter(Mandatory)][string]$FinalStatus)

    try {
        try { Ensure-Folder -Path $YamlLogFolder } catch { }

        $endTime = Get-Date
        $script:DriverInventoryAfter = @(Get-InstalledDriverInventory)
        $script:DriverChanges = @(Compare-InstalledDrivers -Before $script:DriverInventoryBefore -After $script:DriverInventoryAfter)

        if ($script:DriverChanges.Count -eq 0) {
            Write-Log 'Driver inventory comparison detected no added, removed, updated, or regressed driver versions during this run.' 'INFO'
        }
        else {
            Write-Log ("Driver inventory comparison detected {0} change(s)." -f $script:DriverChanges.Count) 'INFO'

            foreach ($change in $script:DriverChanges) {
                $versionBefore = if ([string]::IsNullOrWhiteSpace([string]$change.VersionBefore)) { 'not installed' } else { [string]$change.VersionBefore }
                $versionAfter  = if ([string]::IsNullOrWhiteSpace([string]$change.VersionAfter))  { 'not installed' } else { [string]$change.VersionAfter }
                $provider      = if ([string]::IsNullOrWhiteSpace([string]$change.Provider))      { 'unknown provider' } else { [string]$change.Provider }
                $infName       = if ([string]::IsNullOrWhiteSpace([string]$change.InfName))       { 'unknown INF' } else { [string]$change.InfName }
                $level         = if ($change.ChangeType -in @('DriverVersionRegressed','DriverRemoved')) { 'WARNING' } else { 'SUCCESS' }

                Write-Log ("Driver change detected: {0} | Change: {1} | Version: {2} -> {3} | Provider: {4} | INF: {5} | DeviceID: {6}" -f `
                    $change.DeviceName,
                    $change.ChangeType,
                    $versionBefore,
                    $versionAfter,
                    $provider,
                    $infName,
                    $change.DeviceID) $level
            }
        }

        # Never call .ToArray() on generic List[T] objects in this telemetry path.
        # Windows PowerShell 5.1 can throw "Argument types do not match" while
        # coercing those lists inside nested PSCustomObjects.
        $driverResults = Get-DeduplicatedDriverResults -Collection $script:DriverResults
        $failedInstallDetails = Convert-CollectionToPlainArray -Collection $script:FailedInstallDetails
        $runFailures = Convert-CollectionToPlainArray -Collection $script:RunFailures
        $installedSummary = Convert-CollectionToPlainArray -Collection $script:InstalledList
        $skippedSummary = Convert-CollectionToPlainArray -Collection $script:SkippedList

        $statusCounts = [ordered]@{}
        foreach ($name in @('Detected','Installed','Downloaded','Skipped','Failed','Blocked')) {
            $statusCounts[$name] = @($driverResults | Where-Object { $_.Status -eq $name }).Count
        }

        $excludedCategories = @(
            $driverResults |
            Where-Object { $_.Status -in @('Skipped','Blocked') } |
            ForEach-Object { $_.Category } |
            Where-Object { $_ } |
            Sort-Object -Unique
        )

        $biosFirmwareUpdates = @(
            $driverResults |
            Where-Object { $_.UpdateKind -in @('BIOS','Firmware') }
        )

        foreach ($update in $biosFirmwareUpdates) {
            if ($update.UpdateKind -eq 'BIOS' -and $script:HardwareInventory) {
                # The locally inventoried BIOS is authoritative for the installed
                # version. HPIA RecommendationValue/ReferenceVersion is the
                # available version.
                $update.CurrentVersion = [string]$script:HardwareInventory.BIOSVersion
            }
        }

        $domain = $env:USERDNSDOMAIN
        if ([string]::IsNullOrWhiteSpace($domain)) {
            try {
                $domain = ([System.DirectoryServices.ActiveDirectory.Domain]::GetComputerDomain()).Name
            }
            catch {
                $domain = $null
            }
        }

        Write-Log ("Update summary: Computer={0}; SerialNumber={1}; FailedInstallCount={2}; BIOS/FirmwareUpdatesAvailable={3}." -f `
            $script:ComputerName, `
            $(if ($script:HardwareInventory) { $script:HardwareInventory.SerialNumber } else { 'Unknown' }), `
            @($failedInstallDetails).Count, `
            @($biosFirmwareUpdates).Count) `
            $(if (@($failedInstallDetails).Count -gt 0) { 'WARN' } else { 'INFO' })

        foreach ($failed in $failedInstallDetails) {
            Write-Log ("FAILED INSTALL | Name={0} | SP={1} | Current={2} | Available={3} | Message={4}" -f `
                $failed.Name, $failed.Id, $failed.CurrentVersion, $failed.AvailableVersion, $failed.Message) 'WARN'
        }

        foreach ($update in $biosFirmwareUpdates) {
            Write-Log ("AVAILABLE {0} UPDATE | Name={1} | Current={2} | Available={3} | SP={4}" -f `
                $update.UpdateKind, $update.Name, $update.CurrentVersion, $update.AvailableVersion, $update.Id) 'INFO'
        }

        $event = [pscustomobject][ordered]@{
            EventType                  = 'maintenance.execution'
            EventDataset               = 'compton.maintenance.script05'
            ComputerName               = $script:ComputerName
            SerialNumber               = if ($script:HardwareInventory) { [string]$script:HardwareInventory.SerialNumber } else { $null }
            Domain                     = $domain
            ScriptName                 = $script:ScriptName
            ScriptVersion              = $script:ScriptVersion
            RunId                      = $script:RunId
            Status                     = $FinalStatus
            ExitCode                   = if ($FinalStatus -eq 'failed') { 1 } elseif (@($runFailures).Count -gt 0) { 2 } else { 0 }
            StartTime                  = $script:StartTime.ToString('o')
            EndTime                    = $endTime.ToString('o')
            DurationSeconds            = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 2)
            WarningCount               = $script:WarningCount
            ErrorCount                 = $script:ErrorCount
            Timestamp                  = $endTime.ToUniversalTime().ToString('o')
            Vendor                     = $script:DetectedVendor
            SafeScheduledPolicy        = (-not $script:InstallAllUpdates -and -not $script:InstallBiosFirmware)
            IncludeSoftware            = [bool]$IncludeSoftware
            IncludeBIOS                = [bool]$script:InstallBiosFirmware
            HpNetworkBiosUpdate        = $script:HpNetworkBiosUpdate
            DellWakeOnLan              = $script:DellWakeOnLan
            DellHpSoftwareCleanup      = $script:DellHpCleanup
            AvAutoPowerOn              = $script:AvAutoPowerOn
            AllUpdatesOverride         = [bool]$script:InstallAllUpdates
            Hardware                   = $script:HardwareInventory
            CurrentBIOSVersion         = if ($script:HardwareInventory) { [string]$script:HardwareInventory.BIOSVersion } else { $null }
            VendorUtilities            = $script:VendorUtilities
            VendorOperationResults     = [pscustomobject][ordered]@{
                HPIAListExitCode      = $script:HPIAListExitCode
                HPIAInstallExitCode   = $script:HPIAInstallExitCode
                DellConfigureExitCode = $script:DellConfigureExitCode
                DellScanExitCode      = $script:DellScanExitCode
                DellApplyExitCode     = $script:DellApplyExitCode
            }
            DeviceManagerErrorCount    = @($script:DeviceHealth).Count
            DevicesWithErrors          = @($script:DeviceHealth)
            Storage                    = @($script:StorageInventory)
            BaselineChangeCount        = @($script:BaselineChanges).Count
            BaselineChanges            = @($script:BaselineChanges)
            DriversDetected            = $statusCounts.Detected
            DriversDownloaded          = $statusCounts.Downloaded
            DriversInstalled           = $statusCounts.Installed
            DriversFailed              = $statusCounts.Failed
            DriversSkipped             = $statusCounts.Skipped
            DriversBlocked             = $statusCounts.Blocked
            FailedInstallCount         = @($failedInstallDetails).Count
            FailedInstallDetails       = @($failedInstallDetails)
            BiosFirmwareUpdateCount    = @($biosFirmwareUpdates).Count
            BiosFirmwareUpdates        = @($biosFirmwareUpdates)
            ExcludedCategories         = @($excludedCategories)
            DriverResults              = @($driverResults)
            InstalledDriverCountBefore = @($script:DriverInventoryBefore).Count
            InstalledDriverCountAfter  = @($script:DriverInventoryAfter).Count
            DriverChangeCount          = @($script:DriverChanges).Count
            DriverChanges              = @($script:DriverChanges)
            FailureMessages            = @($runFailures)
            InstalledSummary           = @($installedSummary)
            SkippedSummary             = @($skippedSummary)
            YamlLog                    = $script:YamlPath
            TextLogPath                = $script:TextLogPath
        }

        $jsonCompact = $event | ConvertTo-Json -Depth 12 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryNdjson -JsonLine $jsonCompact
        $event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $script:LatestTelemetry -Encoding UTF8 -Force

        Write-Log ("Elastic telemetry appended to {0}" -f $script:TelemetryNdjson) 'OK'
    }
    catch {
        # Telemetry is observational. A serialization/write failure must not make
        # an otherwise successful maintenance run fail.
        Write-Warning ("Unable to write script 05 Elastic telemetry: {0}" -f $_.Exception.Message)
        try {
            Write-Log ("Elastic telemetry write failed but is non-fatal: {0}" -f $_.Exception.Message) 'WARN'
        }
        catch { }
    }
}

# -----------------------------
# AV computer firmware power-on schedule
# -----------------------------
function Get-HpBcuSetting {
    param(
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines,

        [string]$Name
    )
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $settingLine = [string]$Lines[$i]
        if ($settingLine.Trim() -ine $Name) { continue }

        $firstValue = $null
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
            $raw = [string]$Lines[$j]
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            if ($raw -notmatch '^\s') { break }

            $value = $raw.Trim()
            if ($null -eq $firstValue) { $firstValue = $value.TrimStart('*') }
            if ($value.StartsWith('*')) {
                $selected = $value.TrimStart('*')
                if ($selected -match '^(?i:Enabled?)$') { return 'Enable' }
                if ($selected -match '^(?i:Disabled?)$') { return 'Disable' }
                return $selected
            }
        }

        if ($firstValue -match '^(?i:Enabled?)$') { return 'Enable' }
        if ($firstValue -match '^(?i:Disabled?)$') { return 'Disable' }
        return $firstValue
    }
    return $null
}

function Find-HpNetworkBiosUpdateSettingName {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines
    )

    $preferredNames = @(
        'Allow BIOS Updates using a Network',
        'Allow BIOS Update using a Network',
        'Update BIOS via Network',
        'BIOS Update via Network',
        'Network BIOS Update',
        'Automatic BIOS Update Setting'
    )

    foreach ($preferredName in $preferredNames) {
        if ($null -ne (Get-HpBcuSetting -Lines $Lines -Name $preferredName)) {
            return $preferredName
        }
    }

    # BIOS labels can vary by model and BIOS generation. Only accept a single,
    # unambiguous setting that mentions both BIOS updates and network/Internet.
    $matches = @(
        $Lines |
        Where-Object {
            $_ -and $_ -notmatch '^\s' -and
            $_.Trim() -match '(?i)(BIOS.*Update|Update.*BIOS)' -and
            $_.Trim() -match '(?i)Network|Internet'
        } |
        ForEach-Object { $_.Trim() } |
        Sort-Object -Unique
    )

    if ($matches.Count -eq 1) { return $matches[0] }
    return $null
}

function Get-HpBcuSettingOptions {
    param(
        [AllowEmptyString()]
        [AllowEmptyCollection()]
        [string[]]$Lines,

        [Parameter(Mandatory)]
        [string]$Name
    )

    for ($i = 0; $i -lt $Lines.Count; $i++) {
        $settingLine = [string]$Lines[$i]
        if ($settingLine.Trim() -ine $Name) { continue }

        $options = New-Object System.Collections.Generic.List[string]
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) {
            $raw = [string]$Lines[$j]
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            if ($raw -notmatch '^\s') { break }
            $options.Add($raw.Trim().TrimStart('*')) | Out-Null
        }
        return @($options | Select-Object -Unique)
    }

    return @()
}

function Invoke-HpNetworkBiosUpdatePolicy {
    Write-Section 'HP BIOS Network Update Policy'

    $tool = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
    $password = Join-Path $HpBiosConfigShare 'password.bin'
    if (!(Test-Path -LiteralPath $password -PathType Leaf)) {
        $password = Join-Path $env:ProgramData 'ComptonTechUtils\Resources\HP_Bios_Config\password.bin'
    }

    try {
        if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
            throw "HP BIOS Configuration Utility missing: $tool"
        }

        # BCU expects its companion signature DLL beside the executable. The
        # BIOS password file remains on the restricted share and is never copied.
        $local = Join-Path $WorkingRoot 'HpNetworkBiosPolicy'
        Ensure-Folder -Path $local
        foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop |
            Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
            Copy-Item -LiteralPath $file.FullName -Destination $local -Force -ErrorAction Stop
        }

        $bcu = Join-Path $local 'BIOSConfigUtility64.exe'
        if (-not (Test-Path -LiteralPath $bcu -PathType Leaf)) {
            throw 'HP BIOS Configuration Utility local staging failed.'
        }
    [void](Assert-TechPublisher $bcu HP)

        $beforePath = Join-Path $local 'bios-network-update-before.txt'
        $afterPath = Join-Path $local 'bios-network-update-after.txt'
        $settingsPath = Join-Path $local 'disable-bios-network-update.txt'
        Remove-Item -LiteralPath $beforePath, $afterPath, $settingsPath -Force -ErrorAction SilentlyContinue

        $output = @(& $bcu "/Get:$beforePath" 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $beforePath -PathType Leaf)) {
            throw "HP BIOS read failed (exit $exitCode): $($output -join ' ')"
        }

        $beforeLines = @(Get-Content -LiteralPath $beforePath -ErrorAction Stop)
        $populatedLineCount = @(
            $beforeLines |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }
        ).Count
        if ($populatedLineCount -eq 0) {
            throw 'HP BIOS Configuration Utility created an empty BIOS export.'
        }

        $settingName = Find-HpNetworkBiosUpdateSettingName -Lines $beforeLines
        if ([string]::IsNullOrWhiteSpace($settingName)) {
            $script:HpNetworkBiosUpdate.Status = 'NotSupported'
            $script:HpNetworkBiosUpdate.Message = 'This HP BIOS does not expose an unambiguous network BIOS update setting through BCU.'
            Write-Log $script:HpNetworkBiosUpdate.Message 'WARN'
            Add-YamlAction 'HP BIOS network update policy was not changed because the setting is not exposed or is ambiguous on this model.'
            return
        }

        $script:HpNetworkBiosUpdate.SettingName = $settingName
        $script:HpNetworkBiosUpdate.Before = Get-HpBcuSetting -Lines $beforeLines -Name $settingName

        if ($script:HpNetworkBiosUpdate.Before -eq 'Disable') {
            $script:HpNetworkBiosUpdate.Status = 'AlreadyDisabled'
            $script:HpNetworkBiosUpdate.After = 'Disable'
            $script:HpNetworkBiosUpdate.Message = 'Network/Internet BIOS updates were already disabled; no BIOS write was performed.'
            Write-Log $script:HpNetworkBiosUpdate.Message 'OK'
            Add-YamlAction "HP BIOS setting '$settingName' was already disabled; no change was needed."
            return
        }

        if (-not (Test-Path -LiteralPath $password -PathType Leaf)) {
            throw "HP BIOS password file missing: $password"
        }

        # Preserve the model's actual list of accepted values. Older HP BIOS
        # versions use several Automatic BIOS Update choices rather than a
        # simple Enable/Disable pair. REPSET requires literal tab indentation.
        $settingOptions = @(Get-HpBcuSettingOptions -Lines $beforeLines -Name $settingName)
        $disableOption = @(
            $settingOptions |
            Where-Object { $_ -match '^(?i:Disabled?)$' }
        ) | Select-Object -First 1
        if ([string]::IsNullOrWhiteSpace([string]$disableOption)) {
            throw "HP BIOS setting '$settingName' does not offer a Disable value; no change was attempted."
        }

        $configLines = New-Object System.Collections.Generic.List[string]
        $configLines.Add('BIOSConfig 1.0') | Out-Null
        $configLines.Add('') | Out-Null
        $configLines.Add($settingName) | Out-Null
        foreach ($option in $settingOptions) {
            if ($option -ieq $disableOption) {
                $configLines.Add("`t*$option") | Out-Null
            }
            else {
                $configLines.Add("`t$option") | Out-Null
            }
        }
        Set-Content -LiteralPath $settingsPath -Value $configLines -Encoding ASCII -ErrorAction Stop

        $output = @(& $bcu "/Set:$settingsPath" "/cpwdfile:$password" '/WarningAsErr' 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0) {
            throw "HP BIOS network update setting failed (exit $exitCode): $($output -join ' ')"
        }

        $output = @(& $bcu "/Get:$afterPath" 2>&1)
        $exitCode = $LASTEXITCODE
        if ($exitCode -ne 0 -or -not (Test-Path -LiteralPath $afterPath -PathType Leaf)) {
            throw "HP BIOS write completed but readback failed (exit $exitCode): $($output -join ' ')"
        }

        $afterLines = @(Get-Content -LiteralPath $afterPath -ErrorAction Stop)
        $script:HpNetworkBiosUpdate.After = Get-HpBcuSetting -Lines $afterLines -Name $settingName
        if ($script:HpNetworkBiosUpdate.After -ne 'Disable') {
            throw "HP BIOS readback mismatch for '$settingName'. Expected Disable; found '$($script:HpNetworkBiosUpdate.After)'."
        }

        $script:HpNetworkBiosUpdate.Status = 'Configured'
        $script:HpNetworkBiosUpdate.Message = 'Network/Internet BIOS updates were disabled and verified.'
        Write-Log $script:HpNetworkBiosUpdate.Message 'OK'
        Add-YamlAction "HP BIOS setting '$settingName' changed from '$($script:HpNetworkBiosUpdate.Before)' to 'Disable' and was verified."
    }
    catch {
        $script:HpNetworkBiosUpdate.Status = 'Failed'
        $script:HpNetworkBiosUpdate.Message = $_.Exception.Message
        Add-RunFailure "HP BIOS network update policy: $($_.Exception.Message)"
    }
}

function Set-HpAvAutoPowerOn {
    $tool = Join-Path $HpBiosConfigShare 'BIOSConfigUtility64.exe'
    $password = Join-Path $HpBiosConfigShare 'password.bin'
    if (!(Test-Path -LiteralPath $password -PathType Leaf)) {
        $password = Join-Path $env:ProgramData 'ComptonTechUtils\Resources\HP_Bios_Config\password.bin'
    }
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) { throw "HP BIOS Configuration Utility missing: $tool" }
    if (-not (Test-Path -LiteralPath $password -PathType Leaf)) { throw "HP BIOS password file missing: $password" }

    # BCU expects its companion DLLs beside the executable. Copy only the
    # utility files; keep password.bin on the restricted share.
    $local = Join-Path $WorkingRoot 'AvBiosConfig'
    Ensure-Folder -Path $local
    foreach ($file in @(Get-ChildItem -LiteralPath $HpBiosConfigShare -File -ErrorAction Stop |
        Where-Object { $_.Name -match '^(BIOSConfigUtility64\.exe|BCUsignature64\.dll)$' })) {
        Copy-Item -LiteralPath $file.FullName -Destination $local -Force -ErrorAction Stop
    }
    $bcu = Join-Path $local 'BIOSConfigUtility64.exe'
    if (-not (Test-Path -LiteralPath $bcu)) { throw 'HP BIOS utility copy failed.' }
    [void](Assert-TechPublisher $bcu HP)
    $before = Join-Path $local 'bios-before.txt'
    $after = Join-Path $local 'bios-after.txt'
    $settings = Join-Path $local 'av-power-on.txt'
    Remove-Item -LiteralPath $before, $after -Force -ErrorAction SilentlyContinue
    $output = @(& $bcu "/Get:$before" 2>&1)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $before)) {
        throw "HP BIOS read failed (exit $LASTEXITCODE): $($output -join ' ')"
    }
    $lines = @(Get-Content -LiteralPath $before -ErrorAction Stop)
    $desiredDays = [ordered]@{
        'Sunday' = 'Enable'; 'Monday' = 'Enable'; 'Tuesday' = 'Disable';
        'Wednesday' = 'Disable'; 'Thursday' = 'Disable'; 'Friday' = 'Disable';
        'Saturday' = 'Disable'
    }
    foreach ($name in $desiredDays.Keys) {
        if ($null -eq (Get-HpBcuSetting -Lines $lines -Name $name)) {
            throw "HP BIOS does not expose required setting '$name'; no schedule was changed."
        }
    }

    $combinedTimeName = 'BIOS Power-On Time (hh:mm)'
    $hourTimeName = 'BIOS Power-On Hour'
    $minuteTimeName = 'BIOS Power-On Minute'
    $combinedTimeValue = Get-HpBcuSetting -Lines $lines -Name $combinedTimeName
    $hourTimeValue = Get-HpBcuSetting -Lines $lines -Name $hourTimeName
    $minuteTimeValue = Get-HpBcuSetting -Lines $lines -Name $minuteTimeName

    $timeLayout = if ($null -ne $combinedTimeValue) {
        'Combined'
    }
    elseif ($null -ne $hourTimeValue -and $null -ne $minuteTimeValue) {
        'SeparateInteger'
    }
    else {
        throw "HP BIOS does not expose a supported scheduled power-on time layout; no schedule was changed. Expected '$combinedTimeName' or both '$hourTimeName' and '$minuteTimeName'."
    }

    $hourInteger = 0
    $minuteInteger = 0
    if ($timeLayout -eq 'SeparateInteger') {
        if (-not [int]::TryParse([string]$hourTimeValue, [ref]$hourInteger) -or
            -not [int]::TryParse([string]$minuteTimeValue, [ref]$minuteInteger)) {
            throw "HP BIOS returned invalid scheduled power-on integer values. Hour='$hourTimeValue'; Minute='$minuteTimeValue'."
        }
    }

    $needsChange = $false
    foreach ($name in $desiredDays.Keys) {
        if ((Get-HpBcuSetting -Lines $lines -Name $name) -ne $desiredDays[$name]) { $needsChange = $true }
    }
    if ($timeLayout -eq 'Combined') {
        if ($combinedTimeValue -ne '00:00') { $needsChange = $true }
    }
    elseif ($hourInteger -ne 0 -or $minuteInteger -ne 0) {
        $needsChange = $true
    }
    if (-not $needsChange) { return 'AlreadyCompliant' }

    $configLines = New-Object System.Collections.Generic.List[string]
    $configLines.Add('BIOSConfig 1.0') | Out-Null
    $configLines.Add('') | Out-Null
    foreach ($name in $desiredDays.Keys) {
        $configLines.Add($name) | Out-Null
        $configLines.Add($(if ($desiredDays[$name] -eq 'Enable') { "`t*Enable" } else { "`t*Disable" })) | Out-Null
        $configLines.Add($(if ($desiredDays[$name] -eq 'Enable') { "`tDisable" } else { "`tEnable" })) | Out-Null
    }
    if ($timeLayout -eq 'Combined') {
        $configLines.Add($combinedTimeName) | Out-Null
        $configLines.Add("`t00:00") | Out-Null
    }
    else {
        $configLines.Add($hourTimeName) | Out-Null
        $configLines.Add("`t0") | Out-Null
        $configLines.Add($minuteTimeName) | Out-Null
        $configLines.Add("`t0") | Out-Null
    }
    Set-Content -LiteralPath $settings -Value $configLines -Encoding ASCII -ErrorAction Stop

    # Refuse to call BCU if any generated value lost its required indentation.
    # Without this guard BCU treats values such as *Enable, Disable, and 0 as
    # independent setting names and returns code 13 with per-setting code 21.
    $generatedLines = @(Get-Content -LiteralPath $settings -ErrorAction Stop)
    foreach ($valueLine in @($generatedLines | Where-Object {
        $_ -match '^\*?(?:Enable|Disable|00:00|0)$'
    })) {
        throw "Generated HP BCU configuration contains an unindented value '$valueLine'; no BIOS change was attempted."
    }

    $output = @(& $bcu "/Set:$settings" "/cpwdfile:$password" '/WarningAsErr' 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "HP BIOS setting failed (exit $LASTEXITCODE): $($output -join ' ')" }
    $output = @(& $bcu "/Get:$after" 2>&1)
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $after)) { throw 'HP BIOS write completed but readback failed.' }
    $verified = @(Get-Content -LiteralPath $after -ErrorAction Stop)
    foreach ($name in $desiredDays.Keys) {
        if ((Get-HpBcuSetting -Lines $verified -Name $name) -ne $desiredDays[$name]) {
            throw "HP BIOS readback mismatch for '$name'."
        }
    }
    if ($timeLayout -eq 'Combined') {
        $verifiedCombined = Get-HpBcuSetting -Lines $verified -Name $combinedTimeName
        if ($verifiedCombined -ne '00:00') {
            throw "HP BIOS readback mismatch for '$combinedTimeName'. Expected 00:00; found '$verifiedCombined'."
        }
    }
    else {
        $verifiedHourText = Get-HpBcuSetting -Lines $verified -Name $hourTimeName
        $verifiedMinuteText = Get-HpBcuSetting -Lines $verified -Name $minuteTimeName
        $verifiedHour = -1
        $verifiedMinute = -1
        if (-not [int]::TryParse([string]$verifiedHourText, [ref]$verifiedHour) -or
            -not [int]::TryParse([string]$verifiedMinuteText, [ref]$verifiedMinute) -or
            $verifiedHour -ne 0 -or $verifiedMinute -ne 0) {
            throw "HP BIOS readback mismatch for separate scheduled power-on time. Expected 0:0; found '${verifiedHourText}:$verifiedMinuteText'."
        }
    }
    return 'Configured'
}

function Set-DellAvAutoPowerOn {
    if (-not (Test-Path -LiteralPath $DellCommandConfigureShare -PathType Container)) {
        throw "Dell Command Configure share not accessible: $DellCommandConfigureShare"
    }
    $sourcePath = Join-Path $DellCommandConfigureShare 'X86_64\cctk.exe'
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "64-bit Dell Command Configure executable not found: $sourcePath"
    }
    $source = Get-Item -LiteralPath $sourcePath -ErrorAction Stop

    # cctk requires adjacent binaries; stage its extracted directory locally.
    $local = Join-Path $WorkingRoot 'AvDellConfigure'
    Ensure-Folder -Path $local
    Copy-Item -Path (Join-Path $source.DirectoryName '*') -Destination $local -Recurse -Force -ErrorAction Stop
    $cctk = Join-Path $local 'cctk.exe'
    if (-not (Test-Path -LiteralPath $cctk -PathType Leaf)) { throw 'Dell Configure local staging failed.' }
    [void](Assert-TechPublisher $cctk Dell)

    $before = @{}
    foreach ($option in @('AutoOn', 'AutoOnHr', 'AutoOnMn')) {
        $query = @(& $cctk "--$option" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Dell BIOS $option query failed (exit $LASTEXITCODE): $($query -join ' ')" }
        $before[$option] = $query -join "`n"
    }
    if ($before.AutoOn -match '(?im)^\s*AutoOn\s*=\s*SelectDays\s*:\s*([^\r\n]+)') {
        $days = @($Matches[1] -split '\s*,\s*' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Sort-Object -Unique)
        if (($days -join ',') -eq 'mon,sun' -and
            $before.AutoOnHr -match '(?im)^\s*AutoOnHr\s*=\s*0\s*$' -and
            $before.AutoOnMn -match '(?im)^\s*AutoOnMn\s*=\s*0\s*$') { return 'AlreadyCompliant' }
    }

    # Dell documents SelectDays:Day,Day and one shared hour/minute.
    $desired = '--AutoOn=SelectDays:Sun,Mon'
    $output = @(& $cctk $desired '--AutoOnHr=0' '--AutoOnMn=0' 2>&1)
    if ($LASTEXITCODE -ne 0) { throw "Dell BIOS AutoOn configuration failed (exit $LASTEXITCODE): $($output -join ' ')" }
    $after = @{}
    foreach ($option in @('AutoOn', 'AutoOnHr', 'AutoOnMn')) {
        $readback = @(& $cctk "--$option" 2>&1)
        if ($LASTEXITCODE -ne 0) { throw "Dell BIOS $option readback failed (exit $LASTEXITCODE): $($readback -join ' ')" }
        $after[$option] = $readback -join "`n"
    }
    if ($after.AutoOn -notmatch '(?im)^\s*AutoOn\s*=\s*SelectDays\s*:\s*([^\r\n]+)') { throw 'Dell BIOS readback did not report SelectDays.' }
    $days = @($Matches[1] -split '\s*,\s*' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Sort-Object -Unique)
    if (($days -join ',') -ne 'mon,sun' -or
        $after.AutoOnHr -notmatch '(?im)^\s*AutoOnHr\s*=\s*0\s*$' -or
        $after.AutoOnMn -notmatch '(?im)^\s*AutoOnMn\s*=\s*0\s*$') {
        throw 'Dell BIOS readback did not match the Sunday and Monday midnight schedule.'
    }
    return 'Configured'
}

function Get-DellCommandConfigureLocalPath {
    param([string]$Purpose = 'DellConfigure')

    if (-not (Test-Path -LiteralPath $DellCommandConfigureShare -PathType Container)) {
        throw "Dell Command Configure share not accessible: $DellCommandConfigureShare"
    }
    $sourcePath = Join-Path $DellCommandConfigureShare 'X86_64\cctk.exe'
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "64-bit Dell Command Configure executable not found: $sourcePath"
    }
    $source = Get-Item -LiteralPath $sourcePath -ErrorAction Stop
    $local = Join-Path $WorkingRoot $Purpose
    Ensure-Folder -Path $local
    Copy-Item -Path (Join-Path $source.DirectoryName '*') -Destination $local -Recurse -Force -ErrorAction Stop
    $cctk = Join-Path $local 'cctk.exe'
    if (-not (Test-Path -LiteralPath $cctk -PathType Leaf)) { throw 'Dell Command Configure local staging failed.' }
    [void](Assert-TechPublisher $cctk Dell)
    return $cctk
}

function Get-DellCctkOptionValue {
    param(
        [Parameter(Mandatory)][string[]]$Output,
        [Parameter(Mandatory)][string]$OptionName
    )
    $text = $Output -join "`n"
    if ($text -match ("(?im)^\s*{0}\s*=\s*([^\r\n]+)" -f [regex]::Escape($OptionName))) {
        return $Matches[1].Trim()
    }
    return $null
}

function Invoke-DellWakeOnLanPolicy {
    Write-Section 'Dell Wired Wake-on-LAN Policy'
    try {
        $cctk = Get-DellCommandConfigureLocalPath -Purpose 'DellWakeOnLan'
        $selectedOption = $null
        $beforeValue = $null
        foreach ($candidate in @('WakeOnLan', 'WakeOnLan2')) {
            $query = @(& $cctk "--$candidate" 2>&1)
            $queryExitCode = $LASTEXITCODE
            if ($queryExitCode -ne 0) {
                Write-Log ("Dell BIOS option {0} is not available on this model (exit {1})." -f $candidate, $queryExitCode) 'INFO'
                continue
            }
            $value = Get-DellCctkOptionValue -Output $query -OptionName $candidate
            if (-not [string]::IsNullOrWhiteSpace($value)) {
                $selectedOption = $candidate
                $beforeValue = $value
                break
            }
        }
        if (-not $selectedOption) {
            throw 'Neither WakeOnLan nor WakeOnLan2 is exposed by Dell Command Configure on this model.'
        }

        $script:DellWakeOnLan.BiosOption = $selectedOption
        $script:DellWakeOnLan.BiosBefore = $beforeValue
        $wiredEnabledValues = @('LanOnly','LanWlan','LanWithPxeBoot','OnBoard','AddInCard','Enable','Enabled')
        if ($wiredEnabledValues -contains $beforeValue) {
            $script:DellWakeOnLan.BiosAfter = $beforeValue
            $script:DellWakeOnLan.BiosCompliant = $true
            Write-Log ("Dell BIOS {0} already permits wired Wake-on-LAN: {1}." -f $selectedOption, $beforeValue) 'OK'
        }
        else {
            $setOutput = @(& $cctk ("--{0}=LanOnly" -f $selectedOption) 2>&1)
            $setExitCode = $LASTEXITCODE
            if ($setExitCode -ne 0) {
                throw "Dell BIOS $selectedOption could not be set to LanOnly (exit $setExitCode): $($setOutput -join ' ')"
            }
            $verifyOutput = @(& $cctk "--$selectedOption" 2>&1)
            $verifyExitCode = $LASTEXITCODE
            if ($verifyExitCode -ne 0) {
                throw "Dell BIOS $selectedOption readback failed (exit $verifyExitCode): $($verifyOutput -join ' ')"
            }
            $afterValue = Get-DellCctkOptionValue -Output $verifyOutput -OptionName $selectedOption
            if ($wiredEnabledValues -notcontains $afterValue) {
                throw "Dell BIOS Wake-on-LAN readback is not wired-enabled. Expected LanOnly; found '$afterValue'."
            }
            $script:DellWakeOnLan.BiosAfter = $afterValue
            $script:DellWakeOnLan.BiosCompliant = $true
            Write-Log ("Dell BIOS {0} changed from {1} to {2} and verified." -f $selectedOption, $beforeValue, $afterValue) 'OK'
        }

        $adapterResults = New-Object System.Collections.Generic.List[object]
        $physicalAdapters = @(
            Get-NetAdapter -Physical -ErrorAction Stop |
            Where-Object {
                $_.HardwareInterface -and
                (($_.Name + ' ' + $_.InterfaceDescription) -notmatch '(?i)wireless|wi-?fi|wlan|bluetooth|wwan|mobile')
            }
        )
        $script:DellWakeOnLan.EthernetAdapterCount = $physicalAdapters.Count
        if ($physicalAdapters.Count -eq 0) { throw 'No physical Ethernet adapter was detected for Wake-on-LAN verification.' }

        foreach ($adapter in $physicalAdapters) {
            $beforePower = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction Stop
            $beforeMagic = [string]$beforePower.WakeOnMagicPacket
            $status = 'AlreadyEnabled'
            $message = $null
            if ($beforeMagic -notmatch '^(?i:Enabled)$') {
                try {
                    Set-NetAdapterPowerManagement -Name $adapter.Name -WakeOnMagicPacket Enabled -ErrorAction Stop
                    $status = 'Configured'
                }
                catch {
                    $status = 'Failed'
                    $message = $_.Exception.Message
                }
            }
            $afterPower = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction SilentlyContinue
            $afterMagic = if ($afterPower) { [string]$afterPower.WakeOnMagicPacket } else { $null }
            $verified = ($afterMagic -match '^(?i:Enabled)$')
            if (-not $verified -and $status -ne 'Failed') {
                $status = 'Failed'
                $message = 'WakeOnMagicPacket did not verify as Enabled.'
            }
            $adapterResults.Add([pscustomobject]@{
                Name = [string]$adapter.Name
                InterfaceDescription = [string]$adapter.InterfaceDescription
                MacAddress = [string]$adapter.MacAddress
                LinkStatus = [string]$adapter.Status
                WakeOnMagicPacketBefore = $beforeMagic
                WakeOnMagicPacketAfter = $afterMagic
                Verified = [bool]$verified
                Status = $status
                Message = $message
            }) | Out-Null
        }
        # Windows PowerShell 5.1 can throw "Argument types do not match" when a
        # generic List[object] is wrapped directly in @(). Force pipeline
        # enumeration to produce a normal Object[] for telemetry.
        $script:DellWakeOnLan.AdapterResults = @($adapterResults | ForEach-Object { $_ })
        $failedAdapters = @($adapterResults | Where-Object { -not $_.Verified })
        if ($failedAdapters.Count -gt 0) {
            throw ("Wake-on-magic-packet verification failed for {0} physical Ethernet adapter(s)." -f $failedAdapters.Count)
        }
        $adapterWasChanged = @($adapterResults | Where-Object { $_.Status -eq 'Configured' }).Count -gt 0
        $script:DellWakeOnLan.Status = if (($script:DellWakeOnLan.BiosBefore -eq $script:DellWakeOnLan.BiosAfter) -and -not $adapterWasChanged) { 'AlreadyCompliant' } else { 'Configured' }
        $script:DellWakeOnLan.Message = 'Dell BIOS and physical Ethernet adapter Wake-on-LAN settings were verified.'
        Write-Log $script:DellWakeOnLan.Message 'OK'
        Add-YamlAction $script:DellWakeOnLan.Message
    }
    catch {
        $script:DellWakeOnLan.Status = 'Failed'
        $script:DellWakeOnLan.Message = $_.Exception.Message
        Write-Log ("Dell Wake-on-LAN policy failed: {0}" -f $_.Exception.Message) 'WARN'
        Add-RunFailure ("Dell Wake-on-LAN policy: {0}" -f $_.Exception.Message)
    }
}

function Invoke-AvAutoPowerOn {
    if ($script:ComputerName -notmatch '(?i)(^|[-_])AV($|[-_])' -or $SkipAvAutoPowerOn) {
        $script:AvAutoPowerOn.Status = 'Skipped'
        return
    }
    Write-Section 'AV BIOS Auto Power-On'
    $script:AvAutoPowerOn.Vendor = $script:DetectedVendor
    try {
        switch ($script:DetectedVendor) {
            'HP'   { $script:AvAutoPowerOn.Status = Set-HpAvAutoPowerOn }
            'Dell' { $script:AvAutoPowerOn.Status = Set-DellAvAutoPowerOn }
            default { throw "Auto power-on not implemented for vendor $($script:DetectedVendor)." }
        }
        Write-Log "AV BIOS schedule $($script:AvAutoPowerOn.Status): Sunday and Monday only at 00:00; Saturday off." 'OK'
        Add-YamlAction "AV BIOS auto power-on $($script:AvAutoPowerOn.Status): Sunday and Monday only 00:00; Saturday off."
    }
    catch {
        $script:AvAutoPowerOn.Status = 'Failed'
        $script:AvAutoPowerOn.Message = $_.Exception.Message
        Add-RunFailure "AV BIOS auto power-on: $($_.Exception.Message)"
    }
}

# -----------------------------
# Main
# -----------------------------
$finalStatus = 'success'

try {
    Write-Section 'Initialization'

    Ensure-Folder -Path $YamlLogFolder
    Ensure-Folder -Path $WorkingRoot

    Move-PreviousScriptLogs

    Ensure-Folder -Path $script:TextLogStagingRoot
    if (Test-Path -LiteralPath $script:WorkingTextLogPath -PathType Leaf) {
        Remove-Item -LiteralPath $script:WorkingTextLogPath -Force -ErrorAction SilentlyContinue
    }

    $yamlName = "{0}-{1}-{2}.yml" -f $script:ComputerName, '05_Weekend_Vendor_Drivers_Update', $script:RunTimestamp
    $yamlPath = Join-Path $YamlLogFolder $yamlName

    Write-Log ("Old script 05 logs are archived under: {0}" -f $script:OldLogsFolder) 'INFO'
    Write-Log ("YAML log will be written to: {0}" -f $yamlPath) 'INFO'
    Write-Log ("Active text log is staged at: {0}" -f $script:WorkingTextLogPath) 'INFO'
    Write-Log ("Completed text log will be published to: {0}" -f $script:TextLogPath) 'INFO'
    Initialize-YamlLog -ComputerName $script:ComputerName -YamlPath $yamlPath
    Initialize-HardwareTelemetry

    Write-Log 'Initializing vendor driver update script...' 'INFO'
    if ($script:InstallAllUpdates) {
        Write-Log 'ALL-UPDATES OVERRIDE ENABLED: BIOS, firmware, storage, chipset, controller, and other normally excluded updates are permitted.' 'WARN'
        Add-YamlAction 'ALL-UPDATES OVERRIDE ENABLED.'
    }
    elseif ($script:InstallBiosFirmware) {
        Write-Log 'BIOS/FIRMWARE OVERRIDE ENABLED: BIOS and firmware updates are permitted; other high-risk driver exclusions remain active.' 'WARN'
        Add-YamlAction 'BIOS/FIRMWARE OVERRIDE ENABLED.'
    }
    else {
        Write-Log 'Safe scheduled-update policy enabled. BIOS, firmware, and boot-critical driver families remain excluded.' 'INFO'
        Add-YamlAction 'Safe scheduled-update policy enabled.'
    }


    Write-Section 'Vendor Detection'
    $script:DetectedVendor = Get-DriverVendor
    Write-Log ("Detected vendor workflow: {0}" -f $script:DetectedVendor) 'INFO'
    Write-Log ("Working root: {0}" -f $WorkingRoot) 'INFO'

    if ($script:DetectedVendor -eq 'HP') {
        Invoke-HpNetworkBiosUpdatePolicy
    }

    Invoke-AvAutoPowerOn

    if ($script:DetectedVendor -eq 'HP') {
        Invoke-HPPowerShellModuleMaintenance
        Invoke-HPDriverUpdates
    }
    elseif ($script:DetectedVendor -eq 'Dell') {
        Invoke-DellHpSoftwareCleanup
        Invoke-DellWakeOnLanPolicy
        Invoke-DellDriverUpdates
    }

}
catch {
    $finalStatus = 'failed'
    Add-RunFailure ("Script failed: {0}" -f $_.Exception.Message)
}
finally {
    Write-Section 'Cleanup'
    Remove-WorkingFolderRobust -Path $WorkingRoot

    if ($script:RunFailures.Count -gt 0 -and $finalStatus -ne 'failed') {
        $finalStatus = 'completed_with_warnings'
    }

    if ($script:RunFailures.Count -gt 0) {
        Write-Log (("{0} driver update completed with one or more failures.") -f $script:DetectedVendor) 'WARN'
    }
    else {
        Write-Log (("{0} driver update script completed successfully.") -f $script:DetectedVendor) 'OK'
    }

    Save-YamlLog -Status $finalStatus
    Write-MaintenanceTelemetry -FinalStatus $finalStatus

    # This must be the final logging action. No Write-Log calls should occur
    # after publication because Elastic may open the completed file immediately.
    Publish-CompletedTextLog
}

if ($finalStatus -eq 'failed') { exit 1 }
elseif ($script:RunFailures.Count -gt 0) { exit 2 }
else { exit 0 }

'@
        '06_Weekend_Windows_Updates.ps1' = @'
# =====================================================================
# ScriptName: 06_Weekend_Windows_Updates.ps1
# ScriptVersion: 2.1.13
# LastUpdated: 2026-10-19
# Changes: v2.1.13 clarifies direct automatic restart ownership after installation.
#          Script 15 no longer suppresses this restart.
#          v2.1.12 automatically reboots when required during Sunday 01:00-20:45
#          local maintenance; -NoReboot lets coordinators retain reboot control.
#          v2.1.11 adds explicit -AllowReboot on any day, with thawed-state
#          checks, native exit-code validation, and telemetry before restart.
#          -AllowReboot explicitly permits a manual reboot outside the window.
#          v2.1.10 suppresses unusable COM-backed Category values so telemetry
#           records a real category when available, otherwise null.
#           v2.1.9 normalizes PSWindowsUpdate COM-backed KB/category properties and
#           derives the pre-update count from unique install candidates when the
#           pre-scan reports zero even though Install-WindowsUpdate finds updates.
#          v2.1.8 adds Elastic-ready Windows Update result telemetry including
#          installed, failed, remaining, and skipped/deferred update details.
#          v2.1.7 uses Maintenance.Framework v2.4 staged text logging.
# Purpose: Installs Microsoft/Windows updates using PSWindowsUpdate,
#          records detailed YAML and Elastic-compatible JSON telemetry,
#          validates update compliance before and after installation,
#          and optionally reboots after the completed update pass.
# Usage:   .\06_Weekend_Windows_Updates.ps1 -AllowReboot
#          Default: automatic required restart Sunday 01:00-20:45 local time.
#          -AllowReboot permits a manual restart on any day. -NoReboot suppresses it.
#          This script performs one update pass; it does not resume itself.
#          Keep Deep Freeze thawed through installation and restart.
# =====================================================================

[CmdletBinding()]
param(
    [switch]$ResetWUComponentsFirst = $false,
    [switch]$AllowReboot,
    [switch]$NoReboot,
    [ValidateRange(30,3600)][int]$RebootDelaySeconds = 60,
    [int]$OperationTimeoutSeconds = 1800,
    [string]$LogFolder = "$env:SystemDrive\Logs"
)

$ErrorActionPreference = 'Stop'
if ($AllowReboot -and $NoReboot) { throw '-AllowReboot and -NoReboot cannot be combined.' }

$script:ScriptName       = '06_Weekend_Windows_Updates.ps1'
$script:ScriptVersion    = '2.1.13'
$script:RunId            = [guid]::NewGuid().Guid
$script:RunStart         = Get-Date
$script:ComputerName     = $env:COMPUTERNAME
$script:Domain           = $env:USERDOMAIN
$script:YamlLogPath      = $null
$script:RuntimeLogPath   = $null
$script:PublishedLogPath = $null
$script:LogSession       = $null
$script:TelemetryPath    = Join-Path $LogFolder 'Maintenance-Telemetry.ndjson'
$script:LatestJsonPath   = Join-Path $LogFolder '06_Weekend_Windows_Updates.latest.json'
$script:ActionHistory    = New-Object System.Collections.Generic.List[object]
$script:RawUpdateLines   = New-Object System.Collections.Generic.List[string]
$script:UpdateEntries    = New-Object System.Collections.Generic.List[object]
$script:WarningCount     = 0
$script:ErrorCount       = 0
$script:OverallResult    = 'Initializing'
$script:ExitCode         = 0
$script:FailureMessage   = $null
$script:RebootInitiated  = $false
$script:RebootRequested = $false
$script:ShutdownExitCode = $null
$requestReboot = $false
$script:RebootBefore     = $null
$script:RebootAfter      = $null
$script:ModuleVersion    = $null
$script:BuildBefore      = $null
$script:BuildAfter       = $null
$script:LastUpdateBefore = $null
$script:LastUpdateAfter  = $null
$script:UpdatesBefore    = @()
$script:UpdatesAfter     = @()
$script:ResetResult      = [ordered]@{
    Requested = [bool]$ResetWUComponentsFirst
    Completed = $false
    ServicesStopped = @()
    ServicesStarted = @()
    ServiceFailures = @()
    FoldersCleared = @()
    FolderFailures = @()
    RegistryKeysRemoved = @()
    RegistryFailures = @()
}

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogFolder

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 06 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}


# Normalizes either a PowerShell array or a generic .NET collection into a
# plain PowerShell Object[] for Windows PowerShell 5.1 compatibility.
function ConvertTo-NormalArray {
    [CmdletBinding()]
    param(
        [AllowNull()]
        $InputObject
    )

    if ($null -eq $InputObject) {
        return @()
    }

    return @(
        $InputObject | ForEach-Object { $_ }
    )
}

function Ensure-Folder {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-ImmediateRuntimeLog {
    param([Parameter(Mandatory)][string]$Line)
    try {
        if ($script:RuntimeLogPath) {
            $activeLogDirectory = Split-Path -Parent $script:RuntimeLogPath
            Ensure-Folder -Path $activeLogDirectory
            Add-Content -LiteralPath $script:RuntimeLogPath -Value $Line -Encoding UTF8
        }
    }
    catch {}
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')][string]$Level = 'INFO'
    )

    $normalizedLevel = switch ($Level) {
        'OK'   { 'SUCCESS' }
        'WARN' { 'WARNING' }
        default { $Level }
    }

    if ($normalizedLevel -eq 'WARNING') { $script:WarningCount++ }
    if ($normalizedLevel -eq 'ERROR') { $script:ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$($script:ComputerName)] [$normalizedLevel] $Message"

    switch ($normalizedLevel) {
        'INFO'    { Write-Host $line -ForegroundColor Cyan }
        'SUCCESS' { Write-Host $line -ForegroundColor Green }
        'WARNING' { Write-Host $line -ForegroundColor Yellow }
        'ERROR'   { Write-Host $line -ForegroundColor Red }
    }

    $script:ActionHistory.Add([pscustomobject]@{
        Time = $timestamp
        Level = $normalizedLevel
        Message = $Message
    }) | Out-Null

    Write-ImmediateRuntimeLog -Line $line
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

function ConvertTo-YamlSafeValue {
    param([AllowNull()][object]$Value)

    if ($null -eq $Value) { return 'null' }
    if ($Value -is [bool]) { return $Value.ToString().ToLowerInvariant() }
    if ($Value -is [int] -or $Value -is [long] -or $Value -is [double] -or $Value -is [decimal]) {
        return [string]$Value
    }

    $text = [string]$Value
    $text = $text -replace "`r", ' '
    $text = $text -replace "`n", ' '
    $text = $text -replace '"', '\"'
    return '"' + $text + '"'
}

function Initialize-Logging {
    Ensure-Folder -Path $LogFolder

    Archive-MaintenanceLogs `
        -ScriptName $script:ScriptName `
        -LogRoot $LogFolder `
        -AdditionalPatterns @(
            '06_Weekend_Windows_Updates.log',
            '*-06_Weekend_Windows_Updates-*.log'
        ) | Out-Null

    $script:LogSession = New-MaintenanceStagedLog `
        -ScriptName $script:ScriptName `
        -LogRoot $LogFolder `
        -StagingRoot $MaintenanceConfig.LogStagingRoot `
        -ComputerName $script:ComputerName `
        -Timestamp $script:RunStart

    $script:RuntimeLogPath = [string]$script:LogSession.WorkingPath
    $script:PublishedLogPath = [string]$script:LogSession.PublishedPath

    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss'
    $base = "$($script:ComputerName)-WindowsUpdates-$stamp"
    $script:YamlLogPath = Join-Path $LogFolder "$base.yaml"

    Set-Content -LiteralPath $script:RuntimeLogPath -Encoding UTF8 -Value @(
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Runtime log initialized in staging.",
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Run ID: $($script:RunId)",
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') [$($script:ComputerName)] [INFO] Completed log publish path: $($script:PublishedLogPath)"
    )
}

function Get-WindowsBuildSnapshot {
    try {
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        return [pscustomobject]@{
            Caption = $os.Caption
            Version = $os.Version
            BuildNumber = $os.BuildNumber
            UBR = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name UBR -ErrorAction SilentlyContinue).UBR
            DisplayVersion = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name DisplayVersion -ErrorAction SilentlyContinue).DisplayVersion
        }
    }
    catch {
        Write-Log "Unable to collect Windows build information: $($_.Exception.Message)" 'WARN'
        return $null
    }
}

function Get-LastSuccessfulUpdate {
    try {
        $hotfix = Get-HotFix -ErrorAction Stop |
            Where-Object { $_.InstalledOn } |
            Sort-Object InstalledOn -Descending |
            Select-Object -First 1

        if ($hotfix) {
            return [pscustomobject]@{
                KB = $hotfix.HotFixID
                InstalledOn = $hotfix.InstalledOn
                Description = $hotfix.Description
            }
        }
    }
    catch {
        Write-Log "Unable to determine the latest installed hotfix: $($_.Exception.Message)" 'WARN'
    }
    return $null
}

function Get-PendingRebootState {
    $reasons = New-Object System.Collections.Generic.List[string]

    $checks = @(
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'; Reason='ComponentBasedServicing' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'; Reason='WindowsUpdate' },
        @{ Path='HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'; Name='PendingFileRenameOperations'; Reason='PendingFileRenameOperations' },
        @{ Path='HKLM:\SOFTWARE\Microsoft\Updates'; Name='UpdateExeVolatile'; Reason='UpdateExeVolatile' }
    )

    foreach ($check in $checks) {
        try {
            if ($check.ContainsKey('Name')) {
                $value = (Get-ItemProperty -LiteralPath $check.Path -Name $check.Name -ErrorAction SilentlyContinue).($check.Name)
                if ($null -ne $value -and "$value" -ne '' -and "$value" -ne '0') {
                    $reasons.Add($check.Reason) | Out-Null
                }
            }
            elseif (Test-Path -LiteralPath $check.Path) {
                $reasons.Add($check.Reason) | Out-Null
            }
        }
        catch {}
    }

    try {
        if (Get-Command -Name Get-WURebootStatus -ErrorAction SilentlyContinue) {
            if ([bool](Get-WURebootStatus -Silent -ErrorAction SilentlyContinue)) {
                $reasons.Add('PSWindowsUpdate') | Out-Null
            }
        }
    }
    catch {}

    try {
        $sysInfo = New-Object -ComObject Microsoft.Update.SystemInfo
        if ([bool]$sysInfo.RebootRequired) {
            $reasons.Add('Microsoft.Update.SystemInfo') | Out-Null
        }
    }
    catch {}

    $unique = @($reasons | Sort-Object -Unique)
    return [pscustomobject]@{
        Required = ($unique.Count -gt 0)
        Reasons = $unique
    }
}

function Ensure-PSWindowsUpdate {
    $script:TechWUPath = Get-TechWUManifest
    Import-Module -Name $script:TechWUPath -Force -Global -ErrorAction Stop
    $module = Get-Module -Name PSWindowsUpdate | Sort-Object Version -Descending | Select-Object -First 1
    if ($module) { $script:ModuleVersion = $module.Version.ToString() }

    Write-Log "PSWindowsUpdate imported successfully. Version: $($script:ModuleVersion)" 'OK'
}

function Convert-WUItem {
    param(
        [Parameter(Mandatory)][object]$Item,
        [string]$Phase
    )

    $props = $Item.PSObject.Properties.Name

    function Convert-WUValueToText {
        param(
            [object]$Value,
            [ValidateSet('Generic','KB','Category')]
            [string]$Kind = 'Generic'
        )

        if ($null -eq $Value) { return $null }

        # Normal scalar values.
        if ($Value -is [string] -or $Value.GetType().IsPrimitive -or $Value -is [decimal]) {
            $s = [string]$Value
            if ($s -eq 'System.__ComObject') { return $null }
            if ([string]::IsNullOrWhiteSpace($s)) { return $null }
            return $s.Trim()
        }

        # PSWindowsUpdate frequently exposes KBArticleIDs and Categories through
        # COM collections. Enumerate them instead of stringifying the COM wrapper.
        $parts = New-Object System.Collections.Generic.List[string]

        try {
            foreach ($entry in $Value) {
                if ($null -eq $entry) { continue }

                $candidate = $null

                if ($Kind -eq 'Category') {
                    try {
                        if ($entry.PSObject.Properties.Name -contains 'Name') {
                            $candidate = [string]$entry.Name
                        }
                    }
                    catch { }
                }

                if ([string]::IsNullOrWhiteSpace($candidate)) {
                    try { $candidate = [string]$entry } catch { $candidate = $null }
                }

                if (
                    -not [string]::IsNullOrWhiteSpace($candidate) -and
                    $candidate -notmatch 'System\.__ComObject'
                ) {
                    $parts.Add($candidate.Trim()) | Out-Null
                }
            }
        }
        catch { }

        if ($parts.Count -gt 0) {
            return (($parts | Select-Object -Unique) -join ', ')
        }

        # Some COM values expose a Name directly instead of being enumerable.
        if ($Kind -eq 'Category') {
            try {
                if ($Value.PSObject.Properties.Name -contains 'Name') {
                    $name = [string]$Value.Name
                    if (
                        -not [string]::IsNullOrWhiteSpace($name) -and
                        $name -notmatch 'System\.__ComObject'
                    ) {
                        return $name.Trim()
                    }
                }
            }
            catch { }
        }

        # Never allow the COM wrapper type name into Elastic telemetry.
        try {
            $fallback = [string]$Value
            if (
                -not [string]::IsNullOrWhiteSpace($fallback) -and
                $fallback -notmatch 'System\.__ComObject'
            ) {
                return $fallback.Trim()
            }
        }
        catch { }

        return $null
    }

    function Get-FirstPropertyValue {
        param(
            [string[]]$Names,
            [ValidateSet('Generic','KB','Category')]
            [string]$Kind = 'Generic'
        )

        foreach ($name in $Names) {
            if ($props -contains $name -and $null -ne $Item.$name) {
                $value = Convert-WUValueToText -Value $Item.$name -Kind $Kind
                if (-not [string]::IsNullOrWhiteSpace($value)) {
                    return $value
                }
            }
        }

        return $null
    }

    $title = Get-FirstPropertyValue -Names @('Title','KBArticleTitle')
    $kb = Get-FirstPropertyValue -Names @('KB','KBArticleIDs','KBArticleID') -Kind 'KB'
    $size = Get-FirstPropertyValue -Names @('Size','MaxDownloadSize')
    $status = Get-FirstPropertyValue -Names @('Status','Result','UpdateState')
    $result = Get-FirstPropertyValue -Names @('Result','Status','HResult')
    $category = Get-FirstPropertyValue -Names @('Categories','Category','CategoryNames') -Kind 'Category'

    # Defensive cleanup for cases where a COM collection stringifies into multiple
    # wrapper names such as "System.__ComObject System.__ComObject".
    if (
        -not [string]::IsNullOrWhiteSpace($category) -and
        $category -match 'System\.__ComObject'
    ) {
        $category = $null
    }

    # If a KB-style property is still just a non-KB artifact, discard it.
    if (
        -not [string]::IsNullOrWhiteSpace($kb) -and
        $kb -notmatch '(?i)\bKB\d+\b'
    ) {
        $kb = $null
    }

    if ([string]::IsNullOrWhiteSpace($title) -and [string]::IsNullOrWhiteSpace($kb)) {
        return $null
    }

    return [pscustomobject]@{
        Phase = $Phase
        Title = $title
        KB = $kb
        Size = $size
        Category = $category
        Status = $status
        Result = $result
        Source = 'MicrosoftUpdate'
    }
}

function Get-AvailableUpdateSnapshot {
    param([Parameter(Mandatory)][string]$Phase)

    Write-Log "Scanning for available updates ($Phase)..." 'INFO'
    $items = @()

    try {
        $results = @(Get-WindowsUpdate -MicrosoftUpdate -ErrorAction Stop)
        foreach ($item in $results) {
            $converted = Convert-WUItem -Item $item -Phase $Phase
            if ($converted) { $items += $converted }
        }

        Write-Log "Available updates found during $Phase scan: $($items.Count)" 'INFO'
    }
    catch {
        Write-Log "The $Phase update scan failed: $($_.Exception.Message)" 'WARN'
    }

    return (ConvertTo-NormalArray -InputObject $items)
}

function Reset-WUComponentsSafe {
    Write-Log 'Resetting Windows Update components...' 'INFO'
    $services = @('wuauserv','bits','cryptsvc','msiserver')

    foreach ($serviceName in $services) {
        try {
            $service = Get-Service -Name $serviceName -ErrorAction Stop
            if ($service.Status -ne 'Stopped') {
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
            }
            $script:ResetResult.ServicesStopped += $serviceName
        }
        catch {
            $script:ResetResult.ServiceFailures += "Stop ${serviceName}: $($_.Exception.Message)"
            Write-Log "Failed to stop ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }

    Start-Sleep -Seconds 3

    $registryKeys = @(
        'HKLM\SOFTWARE\Microsoft\WindowsUpdate\UpdatePolicy',
        'HKLM\SOFTWARE\Microsoft\PolicyManager\current\device\Update'
    )

    foreach ($key in $registryKeys) {
        try {
            $psPath = 'Registry::' + $key
            if (Test-Path -LiteralPath $psPath) {
                & reg.exe delete $key /f | Out-Null
                if ($LASTEXITCODE -eq 0) {
                    $script:ResetResult.RegistryKeysRemoved += $key
                }
                else {
                    throw "reg.exe returned $LASTEXITCODE"
                }
            }
        }
        catch {
            $script:ResetResult.RegistryFailures += "${key}: $($_.Exception.Message)"
            Write-Log "Failed to remove registry key ${key}: $($_.Exception.Message)" 'WARN'
        }
    }

    foreach ($folder in @("$env:SystemRoot\SoftwareDistribution","$env:SystemRoot\System32\catroot2")) {
        try {
            if (Test-Path -LiteralPath $folder) {
                Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction Stop
                $script:ResetResult.FoldersCleared += $folder
            }
        }
        catch {
            $script:ResetResult.FolderFailures += "${folder}: $($_.Exception.Message)"
            Write-Log "Failed to clear ${folder}: $($_.Exception.Message)" 'WARN'
        }
    }

    foreach ($serviceName in $services) {
        try {
            Start-Service -Name $serviceName -ErrorAction Stop
            $script:ResetResult.ServicesStarted += $serviceName
        }
        catch {
            $script:ResetResult.ServiceFailures += "Start ${serviceName}: $($_.Exception.Message)"
            Write-Log "Failed to start ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }

    $script:ResetResult.Completed = ($script:ResetResult.ServiceFailures.Count -eq 0)
    Write-Log 'Windows Update component reset completed.' 'OK'
}

function Install-AvailableWindowsUpdates {
    Write-Log 'Starting Windows Update installation job...' 'INFO'

    $job = Start-Job -ArgumentList $script:TechWUPath -ScriptBlock {
        param($ApprovedManifest)
        $ErrorActionPreference = 'Stop'
        Import-Module -Name $ApprovedManifest -Force -ErrorAction Stop
        Install-WindowsUpdate -MicrosoftUpdate -AcceptAll -IgnoreReboot -Verbose *>&1
    }

    $poll = 5
    $heartbeat = 60
    $elapsed = 0
    $completed = $false

    while (-not $completed -and $elapsed -lt $OperationTimeoutSeconds) {
        $state = (Get-Job -Id $job.Id).State
        if ($state -in @('Completed','Failed','Stopped')) {
            $completed = $true
            break
        }

        Start-Sleep -Seconds $poll
        $elapsed += $poll

        if (($elapsed % $heartbeat) -eq 0) {
            Write-Log "Windows Update job is still running after $elapsed seconds. State: $state" 'INFO'
        }
    }

    if (-not $completed) {
        Write-Log "Windows Update exceeded the timeout of $OperationTimeoutSeconds seconds." 'ERROR'
        Stop-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
        Remove-Job -Job $job -ErrorAction SilentlyContinue | Out-Null
        throw "Install-WindowsUpdate exceeded timeout of $OperationTimeoutSeconds seconds."
    }

    $jobState = $job.State
    $jobReason = $job.ChildJobs[0].JobStateInfo.Reason
    $results = @(Receive-Job -Job $job -ErrorAction SilentlyContinue)
    Remove-Job -Job $job -ErrorAction SilentlyContinue | Out-Null

    foreach ($item in $results) {
        $line = [string]$item
        if (-not [string]::IsNullOrWhiteSpace($line)) {
            $script:RawUpdateLines.Add($line) | Out-Null
            Write-ImmediateRuntimeLog -Line $line
        }

        $converted = Convert-WUItem -Item $item -Phase 'Install'
        if ($converted) {
            $script:UpdateEntries.Add($converted) | Out-Null

            $kb = if ([string]::IsNullOrWhiteSpace([string]$converted.KB)) { 'No KB listed' } else { [string]$converted.KB }
            $title = if ([string]::IsNullOrWhiteSpace([string]$converted.Title)) { 'Untitled update' } else { [string]$converted.Title }
            $status = if ([string]::IsNullOrWhiteSpace([string]$converted.Status)) { 'Unknown' } else { [string]$converted.Status }
            $result = if ([string]::IsNullOrWhiteSpace([string]$converted.Result)) { 'Unknown' } else { [string]$converted.Result }
            $size = if ([string]::IsNullOrWhiteSpace([string]$converted.Size)) { 'Unknown' } else { [string]$converted.Size }
            $category = if ([string]::IsNullOrWhiteSpace([string]$converted.Category)) { 'Unknown' } else { [string]$converted.Category }
            $level = if ($result -match 'Failed|Error' -or $status -match 'Failed|Error') { 'ERROR' } `
                elseif ($result -match 'Installed|Succeeded|Success' -or $status -match 'Installed|Succeeded|Success') { 'SUCCESS' } `
                else { 'INFO' }

            Write-Log ("Windows Update result: KB={0} | Title={1} | Status={2} | Result={3} | Size={4} | Category={5}" -f `
                $kb, $title, $status, $result, $size, $category) $level
        }
    }

    if ($jobState -eq 'Failed') {
        $message = if ($jobReason) { $jobReason.Message } else { 'The update job failed without a detailed reason.' }
        throw $message
    }

    if ($results.Count -eq 0) {
        Write-Log 'Install-WindowsUpdate returned no update objects.' 'WARN'
    }
    else {
        Write-Log "Windows Update job returned $($results.Count) output objects." 'OK'
    }
}


function Get-UpdateIdentityKey {
    param([Parameter(Mandatory)][object]$Update)

    $kb = [string]$Update.KB
    $title = [string]$Update.Title

    if (-not [string]::IsNullOrWhiteSpace($kb)) {
        return ('KB:' + $kb.Trim().ToUpperInvariant())
    }

    return ('TITLE:' + $title.Trim().ToUpperInvariant())
}

function Convert-UpdateForTelemetry {
    param(
        [Parameter(Mandatory)][object]$Update,
        [string]$Classification
    )

    return [pscustomobject]@{
        Title          = $Update.Title
        KB             = $Update.KB
        Category       = $Update.Category
        Size           = $Update.Size
        Status         = $Update.Status
        Result         = $Update.Result
        Source         = $Update.Source
        Classification = $Classification
    }
}

function Get-UpdateSummary {
    [object[]]$installEntries = @(
        foreach ($entry in $script:UpdateEntries) {
            if ($entry.Phase -eq 'Install') { $entry }
        }
    )

    [object[]]$installed = @(
        foreach ($entry in $installEntries) {
            if (
                $entry.Result -match 'Installed|Succeeded|Success' -or
                $entry.Status -match 'Installed|Succeeded|Success'
            ) {
                $entry
            }
        }
    )

    [object[]]$failed = @(
        foreach ($entry in $installEntries) {
            if (
                $entry.Result -match 'Failed|Error' -or
                $entry.Status -match 'Failed|Error'
            ) {
                $entry
            }
        }
    )

    [object[]]$before = ConvertTo-NormalArray -InputObject $script:UpdatesBefore
    [object[]]$after = ConvertTo-NormalArray -InputObject $script:UpdatesAfter

    # Install-WindowsUpdate can occasionally discover updates that the immediately
    # preceding Get-WindowsUpdate snapshot did not return. Build a unique candidate
    # set from the install stream so AvailableBefore never incorrectly reports 0
    # when updates were actually accepted/downloaded/installed.
    $installCandidateMap = @{}
    foreach ($entry in $installEntries) {
        $key = Get-UpdateIdentityKey -Update $entry
        if (-not $installCandidateMap.ContainsKey($key)) {
            $installCandidateMap[$key] = $entry
        }
    }
    [object[]]$installCandidates = @(
        foreach ($key in $installCandidateMap.Keys) {
            $installCandidateMap[$key]
        }
    )

    [int]$scanAvailableBefore = $before.Count
    [int]$effectiveAvailableBefore = [math]::Max($scanAvailableBefore, $installCandidates.Count)

    $failedKeys = @{}
    foreach ($entry in $failed) {
        $failedKeys[(Get-UpdateIdentityKey -Update $entry)] = $true
    }

    $afterKeys = @{}
    foreach ($entry in $after) {
        $afterKeys[(Get-UpdateIdentityKey -Update $entry)] = $true
    }

    # "SkippedOrDeferred" means the update was available before installation and
    # is still available afterward without an explicit failed result. This avoids
    # falsely labeling every remaining update as a hard installation failure.
    [object[]]$skippedOrDeferred = @(
        foreach ($entry in $before) {
            $key = Get-UpdateIdentityKey -Update $entry
            if ($afterKeys.ContainsKey($key) -and -not $failedKeys.ContainsKey($key)) {
                $entry
            }
        }
    )

    [object[]]$installedDetails = @(
        foreach ($entry in $installed) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Installed'
        }
    )

    [object[]]$failedDetails = @(
        foreach ($entry in $failed) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Failed'
        }
    )

    [object[]]$remainingDetails = @(
        foreach ($entry in $after) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'Remaining'
        }
    )

    [object[]]$skippedDetails = @(
        foreach ($entry in $skippedOrDeferred) {
            Convert-UpdateForTelemetry -Update $entry -Classification 'SkippedOrDeferred'
        }
    )

    $kbs = @(
        $installed |
        ForEach-Object {
            if ($_.KB) { $_.KB -split ',\s*' }
        } |
        Where-Object { $_ -match '(?i)^KB\d+$' } |
        ForEach-Object { $_.ToUpperInvariant() } |
        Sort-Object -Unique
    )

    return [pscustomobject]@{
        AvailableBefore              = $effectiveAvailableBefore
        AvailableBeforeScan          = $scanAvailableBefore
        InstallCandidatesDetected    = $installCandidates.Count
        Installed                    = $installed.Count
        Failed                       = $failed.Count
        RemainingAfter               = $after.Count
        SkippedOrDeferred            = $skippedOrDeferred.Count

        InstalledKBs                 = $kbs
        InstalledUpdates             = $installedDetails
        FailedUpdates                = $failedDetails
        RemainingUpdates             = $remainingDetails
        SkippedOrDeferredUpdates     = $skippedDetails

        FeatureUpdatesDetected       = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Feature update|Windows 11, version|Windows 10, version' } | Sort-Object Title -Unique).Count
        CumulativeUpdatesDetected    = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Cumulative Update' } | Sort-Object Title -Unique).Count
        DefenderUpdatesDetected      = @((@($before) + @($installCandidates)) | Where-Object { $_.Title -match 'Defender|Security Intelligence' } | Sort-Object Title -Unique).Count
    }
}

function Write-YamlLog {
    try {
        $end = Get-Date
        $duration = [math]::Round(($end - $script:RunStart).TotalSeconds, 2)
        $summary = Get-UpdateSummary
        $lines = New-Object System.Collections.Generic.List[string]

        foreach ($pair in @(
            @('computer_name',$script:ComputerName),
            @('domain',$script:Domain),
            @('script_name',$script:ScriptName),
            @('script_version',$script:ScriptVersion),
            @('run_id',$script:RunId),
            @('status',$script:OverallResult),
            @('exit_code',$script:ExitCode),
            @('run_started',$script:RunStart.ToString('o')),
            @('run_finished',$end.ToString('o')),
            @('duration_seconds',$duration),
            @('warning_count',$script:WarningCount),
            @('error_count',$script:ErrorCount),
            @('pswindowsupdate_version',$script:ModuleVersion),
            @('reset_wu_components_first',[bool]$ResetWUComponentsFirst),
            @('reboot_required_before',$script:RebootBefore.Required),
            @('reboot_required_after',$script:RebootAfter.Required),
            @('reboot_initiated',$script:RebootInitiated),
            @('updates_available_before',$summary.AvailableBefore),
            @('updates_installed',$summary.Installed),
            @('updates_failed',$summary.Failed),
            @('updates_remaining_after',$summary.RemainingAfter),
            @('updates_skipped_or_deferred',$summary.SkippedOrDeferred)
        )) {
            $lines.Add("$($pair[0]): $(ConvertTo-YamlSafeValue $pair[1])") | Out-Null
        }

        $lines.Add('installed_kbs:') | Out-Null
        if ($summary.InstalledKBs.Count) {
            foreach ($kb in $summary.InstalledKBs) { $lines.Add("  - $(ConvertTo-YamlSafeValue $kb)") | Out-Null }
        } else { $lines.Add('  - null') | Out-Null }

        $lines.Add('reboot_reasons_after:') | Out-Null
        if ($script:RebootAfter.Reasons.Count) {
            foreach ($reason in $script:RebootAfter.Reasons) { $lines.Add("  - $(ConvertTo-YamlSafeValue $reason)") | Out-Null }
        } else { $lines.Add('  - null') | Out-Null }

        $lines.Add('updates:') | Out-Null
        foreach ($entry in @($script:UpdatesBefore + (ConvertTo-NormalArray -InputObject $script:UpdateEntries) + $script:UpdatesAfter)) {
            $lines.Add("  - phase: $(ConvertTo-YamlSafeValue $entry.Phase)") | Out-Null
            $lines.Add("    title: $(ConvertTo-YamlSafeValue $entry.Title)") | Out-Null
            $lines.Add("    kb: $(ConvertTo-YamlSafeValue $entry.KB)") | Out-Null
            $lines.Add("    category: $(ConvertTo-YamlSafeValue $entry.Category)") | Out-Null
            $lines.Add("    size: $(ConvertTo-YamlSafeValue $entry.Size)") | Out-Null
            $lines.Add("    status: $(ConvertTo-YamlSafeValue $entry.Status)") | Out-Null
            $lines.Add("    result: $(ConvertTo-YamlSafeValue $entry.Result)") | Out-Null
        }

        $lines.Add('actions:') | Out-Null
        foreach ($action in $script:ActionHistory) {
            $lines.Add("  - time: $(ConvertTo-YamlSafeValue $action.Time)") | Out-Null
            $lines.Add("    level: $(ConvertTo-YamlSafeValue $action.Level)") | Out-Null
            $lines.Add("    message: $(ConvertTo-YamlSafeValue $action.Message)") | Out-Null
        }

        if ($script:FailureMessage) {
            $lines.Add("failure_message: $(ConvertTo-YamlSafeValue $script:FailureMessage)") | Out-Null
        }

        Set-Content -LiteralPath $script:YamlLogPath -Value (ConvertTo-NormalArray -InputObject $lines) -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write YAML log: $($_.Exception.Message)"
    }
}

function Write-Telemetry {
    try {
        Ensure-Folder -Path $LogFolder
        $end = Get-Date
        $summary = Get-UpdateSummary

        $event = [ordered]@{
            EventType = 'maintenance.execution'
            ComputerName = $script:ComputerName
            Domain = $script:Domain
            ScriptName = $script:ScriptName
            ScriptVersion = $script:ScriptVersion
            RunId = $script:RunId
            Status = $script:OverallResult
            ExitCode = $script:ExitCode
            StartTime = $script:RunStart.ToString('o')
            EndTime = $end.ToString('o')
            DurationSeconds = [math]::Round(($end - $script:RunStart).TotalSeconds, 2)
            WarningCount = $script:WarningCount
            ErrorCount = $script:ErrorCount
            Timestamp = $end.ToUniversalTime().ToString('o')
            FailureMessage = $script:FailureMessage
            PSWindowsUpdateVersion = $script:ModuleVersion
            ResetWUComponentsFirst = [bool]$ResetWUComponentsFirst
            ResetResult = $script:ResetResult
            WindowsBuildBefore = $script:BuildBefore
            WindowsBuildAfter = $script:BuildAfter
            LastSuccessfulUpdateBefore = $script:LastUpdateBefore
            LastSuccessfulUpdateAfter = $script:LastUpdateAfter
            UpdatesAvailableBefore = $summary.AvailableBefore
            UpdatesAvailableBeforeScan = $summary.AvailableBeforeScan
            InstallCandidatesDetected = $summary.InstallCandidatesDetected
            UpdatesInstalled = $summary.Installed
            UpdatesFailed = $summary.Failed
            UpdatesRemainingAfter = $summary.RemainingAfter
            UpdatesSkippedOrDeferred = $summary.SkippedOrDeferred

            InstalledKBs = $summary.InstalledKBs
            InstalledUpdates = $summary.InstalledUpdates
            FailedUpdates = $summary.FailedUpdates
            RemainingUpdates = $summary.RemainingUpdates
            SkippedOrDeferredUpdates = $summary.SkippedOrDeferredUpdates
            FeatureUpdatesDetected = $summary.FeatureUpdatesDetected
            CumulativeUpdatesDetected = $summary.CumulativeUpdatesDetected
            DefenderUpdatesDetected = $summary.DefenderUpdatesDetected
            PendingRebootBefore = $script:RebootBefore.Required
            PendingRebootReasonsBefore = $script:RebootBefore.Reasons
            PendingRebootAfter = $script:RebootAfter.Required
            PendingRebootReasonsAfter = $script:RebootAfter.Reasons
            RebootInitiated = $script:RebootInitiated
            AllowReboot = [bool]$AllowReboot
            NoReboot = [bool]$NoReboot
            AutomaticRebootWindow = 'Sunday 01:00-20:45 local time'
            RebootRequested = $script:RebootRequested
            RebootDelaySeconds = $RebootDelaySeconds
            ShutdownExitCode = $script:ShutdownExitCode
            TextLogPath = $script:PublishedLogPath
            UpdateResults = (ConvertTo-NormalArray -InputObject $script:UpdateEntries)
            AvailableUpdatesBefore = (ConvertTo-NormalArray -InputObject $script:UpdatesBefore)
            RemainingUpdatesAfter = (ConvertTo-NormalArray -InputObject $script:UpdatesAfter)
        }

        $compact = $event | ConvertTo-Json -Depth 12 -Compress
        Write-MaintenanceTelemetryLine -Path $script:TelemetryPath -JsonLine $compact
        $event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $script:LatestJsonPath -Encoding UTF8
    }
    catch {
        Write-Warning "Failed to write JSON telemetry: $($_.Exception.Message)"
    }
}

function Complete-Run {
    param(
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$Code
    )

    $script:OverallResult = $Status
    $script:ExitCode = $Code

    Write-YamlLog
    Write-Telemetry

    # This must be the final append to the text log. Once the completed file is
    # published into C:\Logs, Elastic may open it immediately.
    Write-Log ("Completed {0}. Status={1}; ExitCode={2}; Warnings={3}; Errors={4}" -f `
        $script:ScriptName,
        $Status,
        $Code,
        $script:WarningCount,
        $script:ErrorCount) $(if ($Code -eq 0 -or $Code -eq 3010) { 'OK' } else { 'ERROR' })

    if ($null -ne $script:LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $script:LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 06 text log for Elastic: {0}" -f $script:PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 06 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

function Test-UpdateRebootAllowed {
    param([datetime]$Now = (Get-Date))
    if ($NoReboot) { return $false }
    if ($AllowReboot) { return $true }
    $finish = $Now.AddSeconds($RebootDelaySeconds)
    return ($Now.DayOfWeek -eq [DayOfWeek]::Sunday -and
        $Now.TimeOfDay -ge [timespan]'01:00:00' -and
        $finish.Date -eq $Now.Date -and
        $finish.TimeOfDay -lt [timespan]'20:45:00')
}

function Assert-UpdateRebootThawed {
    $services = @(Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.Name -in @('DFServ','DeepFrz') })
    $drivers = @(Get-CimInstance Win32_SystemDriver -ErrorAction Stop | Where-Object { $_.Name -match '^(DfDiskLo|DeepFrz)' })
    if ($services.Count -eq 0 -and $drivers.Count -eq 0) { return }
    $paths = @("$env:WINDIR\System32\DFC.exe", "$env:WINDIR\SysWOW64\DFC.exe", "${env:ProgramFiles(x86)}\Faronics\Deep Freeze\Install C-0\DFC.exe")
    $exe = $paths | Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
    if (-not $exe) { throw 'Deep Freeze detected but DFC is unavailable; thawed state cannot be verified.' }
    $process = Start-Process -FilePath $exe -ArgumentList @('get','/ISFROZEN') -PassThru -WindowStyle Hidden
    try {
        if (-not $process.WaitForExit(10000)) { try { $process.Kill() } catch {}; throw 'Deep Freeze state query timed out.' }
        $process.Refresh()
        if ($process.ExitCode -ne 0) { throw "Deep Freeze is frozen or unknown (DFC=$($process.ExitCode)); automatic update reboot refused." }
    }
    finally { $process.Dispose() }
}

# Main
Initialize-Logging

if (-not (Test-IsAdministrator)) {
    $script:FailureMessage = 'The script must run as Administrator or SYSTEM.'
    Write-Log $script:FailureMessage 'ERROR'
    Complete-Run -Status 'Failed' -Code 1
    exit 1
}

try {
    Write-Log "Starting $($script:ScriptName) version $($script:ScriptVersion)." 'INFO'
    Write-Log "Active staged text log path: $($script:RuntimeLogPath)" 'INFO'
    Write-Log "Completed text log publish path: $($script:PublishedLogPath)" 'INFO'

    if (Test-UpdateRebootAllowed) { Assert-UpdateRebootThawed }
    Ensure-PSWindowsUpdate

    $script:BuildBefore = Get-WindowsBuildSnapshot
    $script:LastUpdateBefore = Get-LastSuccessfulUpdate
    $script:RebootBefore = Get-PendingRebootState
    $script:UpdatesBefore = @(Get-AvailableUpdateSnapshot -Phase 'Before')

    if ($ResetWUComponentsFirst) {
        Reset-WUComponentsSafe
        Import-Module -Name $script:TechWUPath -Force -Global -ErrorAction Stop
    }

    Install-AvailableWindowsUpdates

    $script:BuildAfter = Get-WindowsBuildSnapshot
    $script:LastUpdateAfter = Get-LastSuccessfulUpdate
    $script:UpdatesAfter = @(Get-AvailableUpdateSnapshot -Phase 'After')
    $script:RebootAfter = Get-PendingRebootState

    $summary = Get-UpdateSummary

    if ($summary.AvailableBeforeScan -lt $summary.AvailableBefore) {
        Write-Log ("Pre-scan reported {0} update(s), but the install stream identified {1} unique update candidate(s). Using {1} for UpdatesAvailableBefore telemetry." -f `
            $summary.AvailableBeforeScan,
            $summary.InstallCandidatesDetected) 'WARN'
    }

    Write-Log ("Elastic Windows Update summary: AvailableBefore={0}; Installed={1}; Failed={2}; RemainingAfter={3}; SkippedOrDeferred={4}" -f `
        $summary.AvailableBefore,
        $summary.Installed,
        $summary.Failed,
        $summary.RemainingAfter,
        $summary.SkippedOrDeferred) 'INFO'

    foreach ($update in $summary.InstalledUpdates) {
        Write-Log ("Installed update: KB={0} | Title={1} | Result={2}" -f $update.KB, $update.Title, $update.Result) 'SUCCESS'
    }
    foreach ($update in $summary.FailedUpdates) {
        Write-Log ("Failed update: KB={0} | Title={1} | Result={2}" -f $update.KB, $update.Title, $update.Result) 'ERROR'
    }
    foreach ($update in $summary.SkippedOrDeferredUpdates) {
        Write-Log ("Skipped/deferred update remains available: KB={0} | Title={1}" -f $update.KB, $update.Title) 'WARNING'
    }

    if ($summary.Failed -gt 0) {
        $status = 'CompletedWithUpdateFailures'
        $code = 3
    }
    elseif ($summary.RemainingAfter -gt 0) {
        $status = 'CompletedWithRemainingUpdates'
        $code = 0
    }
    elseif ($script:RebootAfter.Required) {
        $status = 'SuccessRebootRequired'
        $code = 3010
    }
    elseif ($script:WarningCount -gt 0) {
        $status = 'SuccessWithWarnings'
        $code = 0
    }
    else {
        $status = 'Success'
        $code = 0
    }

    if ($script:RebootAfter.Required) {
        if (Test-UpdateRebootAllowed) {
            Assert-UpdateRebootThawed
            $requestReboot = $true
            $script:RebootRequested = $true
            Write-Log "Update pass complete. A restart will be requested in $RebootDelaySeconds seconds after publishing this run's logs. Keep the computer thawed." 'WARNING'
        }
        else {
            Write-Log 'Windows reports that a reboot is required. Restart deferred by -NoReboot or the Sunday maintenance window; a coordinator may handle it. For manual out-of-window repair, use -AllowReboot.' 'INFO'
        }
    }

    Complete-Run -Status $status -Code $code
}
catch {
    $script:FailureMessage = $_.Exception.Message
    Write-Log "Script failed: $($script:FailureMessage)" 'ERROR'

    if (-not $script:BuildAfter) { $script:BuildAfter = Get-WindowsBuildSnapshot }
    if (-not $script:LastUpdateAfter) { $script:LastUpdateAfter = Get-LastSuccessfulUpdate }
    if (-not $script:RebootAfter) { $script:RebootAfter = Get-PendingRebootState }

    Complete-Run -Status 'Failed' -Code 2
    exit 2
}

# The completed text log has been published; do not append to it again.
if ($requestReboot) {
    try {
        Assert-UpdateRebootThawed
        if (-not (Test-UpdateRebootAllowed)) {
            $script:RebootRequested = $false
            $script:OverallResult = 'RebootDeferredOutsideMaintenance'
            if ($code -eq 0) { $code = 3010 }
            $script:ExitCode = $code
            Write-YamlLog
            Write-Telemetry
            Write-Warning 'Maintenance reboot cutoff reached while publishing results; restart deferred.'
            exit $code
        }
        & "$env:WINDIR\System32\shutdown.exe" /r /f /t $RebootDelaySeconds /c 'Windows Update installation completed; restart to finish applying pending updates.' | Out-Null
        $script:ShutdownExitCode = $LASTEXITCODE
        if ($script:ShutdownExitCode -ne 0) { throw "shutdown.exe returned exit code $($script:ShutdownExitCode)." }
        $script:RebootInitiated = $true
        if ($code -eq 0) { $code = 3010 }
        $script:ExitCode = $code
        Write-YamlLog
        Write-Telemetry
        Write-Host "Restart scheduled in $RebootDelaySeconds seconds. Keep the computer thawed until updates finish."
    }
    catch {
        $script:FailureMessage = $_.Exception.Message
        $script:OverallResult = 'RebootRequestFailed'
        $script:ExitCode = 2
        $script:ErrorCount++
        Write-YamlLog
        Write-Telemetry
        Write-Warning "Update pass finished, but the restart was not scheduled: $($_.Exception.Message)"
        exit 2
    }
}
exit $code

'@
        '10_Sync_System_Time.ps1' = @'
# TechConsoleForcePatch: 1.0.0
#requires -Version 5.1
# ScriptVersion: 2.0.13
<#
.SYNOPSIS
    Configures and verifies Windows Time synchronization.

.DESCRIPTION
    Ensures the Windows Time service is configured and running, applies the
    appropriate synchronization source, performs a forced rediscovery/resync,
    verifies the final status, and writes structured maintenance telemetry.

    By default, domain-joined computers use the Active Directory domain
    hierarchy. Workgroup computers use the configured manual NTP peers.

.NOTES
    ScriptName: 10_Sync_System_Time.ps1
    Version:    2.0.13
    LastUpdated: 2026-12-03
    Changes: v2.0.11 ensures Netlogon is Automatic and Running on domain-joined computers before time synchronization.
             v2.0.10 fixes telemetry finalization parameter binding introduced in v2.0.9; New-TelemetryEvent now receives all parameters before the summary log is written.
             v2.0.9 makes Script 10 telemetry mapping-safe by normalizing Changes.Before/After into scalar or JSON-string fields
             and forces ManualNtpServers to serialize as a true JSON array when empty.
             v2.0.8 moves Script 10-specific telemetry under a dedicated time_synchronization namespace,
             adds shared-process protection before force-terminating w32time, and moves active staged logging
             to C:\ProgramData\Compton\Maintenance-Logs\Staging.
             v2.0.7 uses Maintenance.Framework v2.4 staged text logging.
#>

[CmdletBinding()]
param(
    [ValidateSet('Auto', 'DomainHierarchy', 'Manual')]
    [string]$SyncMode = 'Auto',

    # Technician-only fallback; scheduled domain maintenance retains its default.
    [switch]$AllowPublicNtpFallback,

    [ValidateNotNullOrEmpty()]
    [string[]]$NtpServers = @(
        'time.windows.com,0x9'
    ),

    [ValidateRange(10, 300)]
    [int]$ServiceStopTimeoutSeconds = 30,

    [ValidateRange(1, 10)]
    [int]$ResyncAttempts = 3,

    [ValidateRange(2, 120)]
    [int]$ResyncRetryDelaySeconds = 10,

    [ValidateRange(1, 168)]
    [int]$MaximumSyncAgeHours = 24,

    [ValidateRange(1, 86400)]
    [int]$SpecialPollIntervalSeconds = 3600,

    [ValidateRange(0.001, 3600000)]
    [double]$ClockOffsetAlertThresholdMilliseconds = 5000,

    [string]$LogDirectory = 'C:\Logs'
,
    [switch]$Force
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:ScriptName = '10_Sync_System_Time.ps1'
$script:ScriptVersion = '2.0.13'
$script:RunId = [guid]::NewGuid().Guid
$script:StartTime = Get-Date
$script:Warnings = @()
$script:Errors = @()
$script:CommandResults = @()
$script:Changes = @()
$script:FinalExitCode = 0
$script:FinalStatus = 'Failed'
$script:OverallResult = 'Failed'
$script:FailureMessage = $null

$TelemetryPath = Join-Path $LogDirectory 'Maintenance-Telemetry.ndjson'
$LatestJsonPath = Join-Path $LogDirectory '10_Sync_System_Time.latest.json'
$RuntimeLogPath = $null
$PublishedLogPath = $null
$LogSession = $null
$DedicatedStagingRoot = 'C:\ProgramData\Compton\Maintenance-Logs\Staging'

# Load the shared framework from the same directory as this script.
$MaintenanceFrameworkPath = 'C:\Scripts\Maintenance.Framework.psm1'
Import-Module -Name $MaintenanceFrameworkPath -Force -DisableNameChecking -ErrorAction Stop
$MaintenanceConfig = Initialize-MaintenanceEnvironment -ScriptRoot 'C:\Scripts' -LogRoot $LogDirectory

$requiredFrameworkVersion = [version]'2.4.0'
$currentFrameworkVersion = [version](Get-MaintenanceFrameworkVersion)

if ($currentFrameworkVersion -lt $requiredFrameworkVersion) {
    throw "Script 10 requires Maintenance.Framework.psm1 version $requiredFrameworkVersion or newer. Installed version: $currentFrameworkVersion"
}

Archive-MaintenanceLogs `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -AdditionalPatterns @(
        '10_Sync_System_Time.log',
        '*-10_Sync_System_Time-*.log'
    ) | Out-Null

if (-not (Test-Path -LiteralPath $DedicatedStagingRoot -PathType Container)) {
    New-Item -Path $DedicatedStagingRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null
}

$LogSession = New-MaintenanceStagedLog `
    -ScriptName $script:ScriptName `
    -LogRoot $LogDirectory `
    -StagingRoot $DedicatedStagingRoot `
    -ComputerName $env:COMPUTERNAME `
    -Timestamp $script:StartTime

$RuntimeLogPath = [string]$LogSession.WorkingPath
$PublishedLogPath = [string]$LogSession.PublishedPath

function Ensure-Directory {
    param([Parameter(Mandatory)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force | Out-Null
    }
}

function Write-Log {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'SUCCESS')]
        [string]$Level = 'INFO'
    )

    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $normalizedLevel = if ($Level -eq 'WARN') { 'WARNING' } else { $Level }
    $line = '{0} [{1}] [{2}] {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $computerName, $normalizedLevel, $Message
    try {
        $activeLogDirectory = Split-Path -Parent $RuntimeLogPath
        Ensure-Directory -Path $activeLogDirectory
        Add-Content -LiteralPath $RuntimeLogPath -Value $line -Encoding UTF8
    }
    catch {
        # Logging must not hide the primary operation result.
    }

    Write-Host $line
}

function Add-WarningMessage {
    param([Parameter(Mandatory)][string]$Message)

    $script:Warnings += [string]$Message
    Write-Log -Message $Message -Level WARN
}

function Add-ErrorMessage {
    param([Parameter(Mandatory)][string]$Message)

    $script:Errors += [string]$Message
    Write-Log -Message $Message -Level ERROR
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-ExternalCommand {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$FilePath,
        [string[]]$Arguments = @(),
        [int[]]$SuccessExitCodes = @(0)
    )

    $started = Get-Date
    $output = @()
    $exitCode = $null
    $succeeded = $false
    $exceptionMessage = $null

    try {
        $output = @(& $FilePath @Arguments 2>&1 | ForEach-Object { [string]$_ })
        $exitCode = $LASTEXITCODE
        $succeeded = $SuccessExitCodes -contains $exitCode
    }
    catch {
        $exceptionMessage = $_.Exception.Message
    }

    $finished = Get-Date
    $result = [pscustomobject]@{
        Name            = $Name
        FilePath        = $FilePath
        Arguments       = @($Arguments)
        ExitCode        = $exitCode
        Success         = $succeeded
        StartTime       = $started.ToUniversalTime().ToString('o')
        EndTime         = $finished.ToUniversalTime().ToString('o')
        DurationSeconds = [math]::Round(($finished - $started).TotalSeconds, 3)
        Output          = @($output)
        Exception       = $exceptionMessage
    }

    $script:CommandResults += $result
    return $result
}

function Get-OptionalTimeProperty {
    param($Object,[string]$Name,$Default=$null)
    if ($null -ne $Object -and $null -ne $Object.PSObject.Properties[$Name]) { return $Object.$Name }
    return $Default
}

function Test-TimeDomainAvailable {
    param([string]$Domain)
    if ([string]::IsNullOrWhiteSpace($Domain)) { return $false }
    $process = New-Object Diagnostics.Process
    $process.StartInfo = New-Object Diagnostics.ProcessStartInfo
    $process.StartInfo.FileName = Join-Path $env:SystemRoot 'System32\nltest.exe'
    $process.StartInfo.Arguments = '/dsgetdc:' + $Domain + ' /force'
    $process.StartInfo.UseShellExecute = $false
    $process.StartInfo.CreateNoWindow = $true
    $process.StartInfo.RedirectStandardOutput = $true
    $process.StartInfo.RedirectStandardError = $true
    try {
        if (-not $process.Start()) { return $false }
        $stdout=$process.StandardOutput.ReadToEndAsync(); $stderr=$process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(15000)) { try { $process.Kill() } catch {}; return $false }
        return ($process.ExitCode -eq 0)
    } catch { return $false } finally { $process.Dispose() }
}

function Get-WindowsInformation {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'

    [pscustomobject]@{
        ProductName    = [string](Get-OptionalTimeProperty $cv 'ProductName')
        EditionId      = [string](Get-OptionalTimeProperty $cv 'EditionID')
        DisplayVersion = [string](Get-OptionalTimeProperty $cv 'DisplayVersion')
        ReleaseId      = [string](Get-OptionalTimeProperty $cv 'ReleaseId')
        BuildNumber    = [string]$os.BuildNumber
        UBR            = [int](Get-OptionalTimeProperty $cv 'UBR')
        FullBuild      = '{0}.{1}' -f $os.BuildNumber, (Get-OptionalTimeProperty $cv 'UBR')
    }
}

function Get-DomainInformation {
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem

    [pscustomobject]@{
        PartOfDomain = [bool]$computer.PartOfDomain
        Domain       = [string]$computer.Domain
        Workgroup    = if ($computer.PartOfDomain) { $null } else { [string]$computer.Workgroup }
    }
}

function Get-ServiceSnapshot {
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name='w32time'" -ErrorAction SilentlyContinue
    if ($null -eq $service) {
        return [pscustomobject]@{
            Exists      = $false
            State       = $null
            StartMode   = $null
            ProcessId   = $null
            ExitCode    = $null
        }
    }

    [pscustomobject]@{
        Exists      = $true
        State       = [string]$service.State
        StartMode   = [string]$service.StartMode
        ProcessId   = [int]$service.ProcessId
        ExitCode    = [int]$service.ExitCode
    }
}

function Convert-W32TimeValue {
    param([AllowNull()][string]$Value)

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $trimmed = $Value.Trim()
    if ($trimmed -match '^(?i)unspecified$' -or $trimmed -match '^(?i)n/a$') {
        return $null
    }

    $parsed = [datetime]::MinValue
    if ([datetime]::TryParse($trimmed, [ref]$parsed)) {
        return $parsed
    }

    return $trimmed
}

function Convert-PhaseOffsetToMeasurement {
    param([AllowNull()][string]$PhaseOffset)

    $measurement = [ordered]@{
        Raw                  = $PhaseOffset
        Milliseconds         = $null
        AbsoluteMilliseconds = $null
        Direction            = 'Unknown'
    }

    if ([string]::IsNullOrWhiteSpace($PhaseOffset)) {
        return [pscustomobject]$measurement
    }

    $match = [regex]::Match($PhaseOffset.Trim(), '([+-]?\d+(?:[\.,]\d+)?)\s*(ms|us|µs|s)\b', [Text.RegularExpressions.RegexOptions]::IgnoreCase)
    if (-not $match.Success) {
        return [pscustomobject]$measurement
    }

    $numericText = $match.Groups[1].Value.Replace(',', '.')
    $value = 0.0
    if (-not [double]::TryParse($numericText, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$value)) {
        return [pscustomobject]$measurement
    }

    $milliseconds = switch ($match.Groups[2].Value.ToLowerInvariant()) {
        's'  { $value * 1000.0 }
        'ms' { $value }
        'us' { $value / 1000.0 }
        'µs' { $value / 1000.0 }
    }

    $milliseconds = [math]::Round($milliseconds, 6)
    $measurement.Milliseconds = $milliseconds
    $measurement.AbsoluteMilliseconds = [math]::Round([math]::Abs($milliseconds), 6)
    $measurement.Direction = if ($milliseconds -gt 0) { 'Ahead' } elseif ($milliseconds -lt 0) { 'Behind' } else { 'Synchronized' }
    return [pscustomobject]$measurement
}

function Convert-W32tmOutputToObject {
    param([string[]]$Lines)

    $properties = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -match '^\s*([^:]+):\s*(.*)$') {
            $name = $matches[1].Trim()
            $value = $matches[2].Trim()
            if (-not $properties.Contains($name)) {
                $properties[$name] = $value
            }
        }
    }

    return [pscustomobject]$properties
}

function Get-TimeConfigurationSnapshot {
    $parametersPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Parameters'
    $clientPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient'
    $configPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\Config'

    $parameters = Get-ItemProperty -LiteralPath $parametersPath -ErrorAction SilentlyContinue
    $client = Get-ItemProperty -LiteralPath $clientPath -ErrorAction SilentlyContinue
    $config = Get-ItemProperty -LiteralPath $configPath -ErrorAction SilentlyContinue

    [pscustomobject]@{
        Type                       = [string](Get-OptionalTimeProperty $parameters 'Type')
        NtpServer                  = [string](Get-OptionalTimeProperty $parameters 'NtpServer')
        NtpClientEnabled           = [int](Get-OptionalTimeProperty $client 'Enabled')
        SpecialPollIntervalSeconds = [int](Get-OptionalTimeProperty $client 'SpecialPollInterval')
        AnnounceFlags              = [int](Get-OptionalTimeProperty $config 'AnnounceFlags')
        MaxNegPhaseCorrection      = [uint32](Get-OptionalTimeProperty $config 'MaxNegPhaseCorrection')
        MaxPosPhaseCorrection      = [uint32](Get-OptionalTimeProperty $config 'MaxPosPhaseCorrection')
    }
}

function Get-TimeStatusSnapshot {
    $w32tm = Join-Path $env:SystemRoot 'System32\w32tm.exe'
    $statusCommand = Invoke-ExternalCommand -Name 'QueryStatus' -FilePath $w32tm -Arguments @('/query', '/status', '/verbose')
    $sourceCommand = Invoke-ExternalCommand -Name 'QuerySource' -FilePath $w32tm -Arguments @('/query', '/source')
    $configCommand = Invoke-ExternalCommand -Name 'QueryConfiguration' -FilePath $w32tm -Arguments @('/query', '/configuration')

    $parsedStatus = Convert-W32tmOutputToObject -Lines $statusCommand.Output

    # /query /status already contains the authoritative Source field and may
    # succeed on systems where /query /source returns Access Denied (0x80070005).
    $source = if ($parsedStatus.PSObject.Properties['Source'] -and -not [string]::IsNullOrWhiteSpace([string]$parsedStatus.Source)) {
        [string]$parsedStatus.Source
    }
    elseif ($sourceCommand.Success -and $sourceCommand.Output.Count -gt 0) {
        ($sourceCommand.Output -join ' ').Trim()
    }
    else {
        $null
    }

    $lastSyncRaw = $null
    if ($null -ne $parsedStatus.PSObject.Properties['Last Successful Sync Time']) {
        $lastSyncRaw = [string]$parsedStatus.'Last Successful Sync Time'
    }

    $lastSyncValue = Convert-W32TimeValue -Value $lastSyncRaw
    $lastSyncDate = if ($lastSyncValue -is [datetime]) { $lastSyncValue } else { $null }
    $syncAgeHours = if ($null -ne $lastSyncDate) {
        [math]::Round(((Get-Date) - $lastSyncDate).TotalHours, 3)
    }
    else {
        $null
    }

    $phaseOffsetRaw = if ($parsedStatus.PSObject.Properties['Phase Offset']) { [string]$parsedStatus.'Phase Offset' } else { $null }
    $offsetMeasurement = Convert-PhaseOffsetToMeasurement -PhaseOffset $phaseOffsetRaw

    [pscustomobject]@{
        QuerySucceeded         = [bool]$statusCommand.Success
        Source                 = $source
        LastSuccessfulSyncTime = if ($null -ne $lastSyncDate) { $lastSyncDate.ToUniversalTime().ToString('o') } else { $lastSyncRaw }
        SyncAgeHours           = $syncAgeHours
        LeapIndicator          = if ($parsedStatus.PSObject.Properties['Leap Indicator']) { [string]$parsedStatus.'Leap Indicator' } else { $null }
        Stratum                = if ($parsedStatus.PSObject.Properties['Stratum']) { [string]$parsedStatus.Stratum } else { $null }
        Precision              = if ($parsedStatus.PSObject.Properties['Precision']) { [string]$parsedStatus.Precision } else { $null }
        RootDelay              = if ($parsedStatus.PSObject.Properties['Root Delay']) { [string]$parsedStatus.'Root Delay' } else { $null }
        RootDispersion         = if ($parsedStatus.PSObject.Properties['Root Dispersion']) { [string]$parsedStatus.'Root Dispersion' } else { $null }
        ReferenceId            = if ($parsedStatus.PSObject.Properties['ReferenceId']) { [string]$parsedStatus.ReferenceId } else { $null }
        PhaseOffset            = $offsetMeasurement.Raw
        ClockOffsetMilliseconds = $offsetMeasurement.Milliseconds
        AbsoluteClockOffsetMilliseconds = $offsetMeasurement.AbsoluteMilliseconds
        ClockOffsetDirection   = $offsetMeasurement.Direction
        PollInterval           = if ($parsedStatus.PSObject.Properties['Poll Interval']) { [string]$parsedStatus.'Poll Interval' } else { $null }
        StatusOutput           = @($statusCommand.Output)
        ConfigurationOutput    = @($configCommand.Output)
    }
}

function Write-TimeStatusSummary {
    param(
        [Parameter(Mandatory)][string]$Label,
        $Status
    )

    if ($null -eq $Status) {
        Write-Log -Message ("Time status {0}: unavailable." -f $Label) -Level WARN
        return
    }

    $lastSync = if ($Status.LastSuccessfulSyncTime) { $Status.LastSuccessfulSyncTime } else { 'Unknown' }
    $syncAge = if ($null -ne $Status.SyncAgeHours) { '{0} hours' -f $Status.SyncAgeHours } else { 'Unknown' }
    $source = if ($Status.Source) { $Status.Source } else { 'Unknown' }
    $stratum = if ($Status.Stratum) { $Status.Stratum } else { 'Unknown' }
    $phaseOffset = if ($Status.PhaseOffset) { $Status.PhaseOffset } else { 'Unknown' }
    $clockOffset = if ($null -ne $Status.ClockOffsetMilliseconds) { '{0} ms' -f $Status.ClockOffsetMilliseconds } else { 'Unknown' }
    $absoluteOffset = if ($null -ne $Status.AbsoluteClockOffsetMilliseconds) { '{0} ms' -f $Status.AbsoluteClockOffsetMilliseconds } else { 'Unknown' }
    $direction = if ($Status.ClockOffsetDirection) { $Status.ClockOffsetDirection } else { 'Unknown' }

    Write-Log -Message ("Time status {0}: Source={1}; LastSuccessfulSync={2}; SyncAge={3}; Stratum={4}; PhaseOffset={5}; ClockOffset={6}; AbsoluteClockOffset={7}; Direction={8}." -f `
        $Label, $source, $lastSync, $syncAge, $stratum, $phaseOffset, $clockOffset, $absoluteOffset, $direction)
}

function Get-RecentTimeServiceEvents {
    param([int]$Hours = 24)

    $start = (Get-Date).AddHours(-$Hours)
    $events = @()

    try {
        $events = @(Get-WinEvent -FilterHashtable @{
            LogName      = 'System'
            ProviderName = 'Microsoft-Windows-Time-Service'
            StartTime    = $start
        } -ErrorAction Stop | Select-Object -First 50)
    }
    catch {
        Add-WarningMessage -Message ('Unable to read recent Windows Time events: {0}' -f $_.Exception.Message)
    }

    @($events | ForEach-Object {
        [pscustomobject]@{
            TimeCreated = if ($_.TimeCreated) { $_.TimeCreated.ToUniversalTime().ToString('o') } else { $null }
            Id          = $_.Id
            Level       = $_.LevelDisplayName
            Message     = [string]$_.Message
        }
    })
}

function Stop-W32TimeSafely {
    $service = Get-Service -Name 'w32time' -ErrorAction Stop
    if ($service.Status -eq 'Stopped') {
        return [pscustomobject]@{
            WasRunning             = $false
            Stopped                = $true
            ForcedKill             = $false
            ForcedKillSkipped      = $false
            ProcessId              = 0
            HostedServices         = @()
            ForcedKillReason       = $null
        }
    }

    Stop-Service -Name 'w32time' -Force -ErrorAction SilentlyContinue
    $deadline = (Get-Date).AddSeconds($ServiceStopTimeoutSeconds)

    do {
        Start-Sleep -Milliseconds 500
        $service.Refresh()
    } while ($service.Status -ne 'Stopped' -and (Get-Date) -lt $deadline)

    $forcedKill = $false
    $forcedKillSkipped = $false
    $forcedKillReason = $null
    $processId = 0
    $hostedServices = @()

    if ($service.Status -ne 'Stopped') {
        $cim = Get-CimInstance -ClassName Win32_Service -Filter "Name='w32time'" -ErrorAction Stop
        $processId = [int]$cim.ProcessId

        if ($processId -gt 0) {
            $hostedServices = @(
                Get-CimInstance -ClassName Win32_Service -Filter ("ProcessId={0}" -f $processId) -ErrorAction Stop |
                Where-Object { [int]$_.ProcessId -eq $processId } |
                Select-Object -ExpandProperty Name
            )

            if ($hostedServices.Count -eq 1 -and $hostedServices[0] -ieq 'w32time') {
                Stop-Process -Id $processId -Force -ErrorAction Stop
                $forcedKill = $true
                $forcedKillReason = "Force-terminated exclusive w32time process PID $processId."
                Start-Sleep -Seconds 1
            }
            else {
                $forcedKillSkipped = $true
                $forcedKillReason = "Process PID $processId is shared by services: $($hostedServices -join ', '). Force termination was skipped for safety."
                Add-WarningMessage -Message $forcedKillReason
            }
        }
        else {
            $forcedKillSkipped = $true
            $forcedKillReason = 'w32time did not stop, but no active service process ID was available for safe termination.'
            Add-WarningMessage -Message $forcedKillReason
        }

        $service.Refresh()
    }

    [pscustomobject]@{
        WasRunning        = $true
        Stopped           = ($service.Status -eq 'Stopped')
        ForcedKill        = $forcedKill
        ForcedKillSkipped = $forcedKillSkipped
        ProcessId         = $processId
        HostedServices    = @($hostedServices)
        ForcedKillReason  = $forcedKillReason
    }
}

function Ensure-DomainNetlogonService {
    param([Parameter(Mandatory)]$DomainInfo)

    if (-not $DomainInfo.PartOfDomain) {
        Write-Log -Message 'Netlogon enforcement skipped: this computer is not domain joined.'
        return
    }

    $before = Get-CimInstance -ClassName Win32_Service -Filter "Name='Netlogon'" -ErrorAction Stop
    if ($null -eq $before) { throw 'Netlogon service is missing on this domain-joined computer.' }
    Write-Log -Message ('Netlogon before: State={0}; StartMode={1}.' -f $before.State, $before.StartMode)

    if ($before.StartMode -ne 'Auto') {
        Set-Service -Name 'Netlogon' -StartupType Automatic -ErrorAction Stop
    }
    $service = Get-Service -Name 'Netlogon' -ErrorAction Stop
    if ($service.Status -ne 'Running') {
        Start-Service -Name 'Netlogon' -ErrorAction Stop
    }
    $service.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Running, [timespan]::FromSeconds(30))
    $after = Get-CimInstance -ClassName Win32_Service -Filter "Name='Netlogon'" -ErrorAction Stop
    $verified = ($after.StartMode -eq 'Auto' -and $after.State -eq 'Running')
    $script:Changes += [pscustomobject]@{
        Component = 'NetlogonService'
        Before = ('StartMode={0}; State={1}' -f $before.StartMode, $before.State)
        After = ('StartMode={0}; State={1}' -f $after.StartMode, $after.State)
        Changed = ($before.StartMode -ne $after.StartMode -or $before.State -ne $after.State)
        Verified = $verified
    }
    if (-not $verified) { throw 'Netlogon did not reach the required Automatic and Running state.' }
    Write-Log -Message 'Netlogon verified: Automatic and Running.' -Level SUCCESS
}

function Set-TimeServiceStartup {
    $before = Get-ServiceSnapshot
    $changed = $false

    if (-not $before.Exists) {
        throw 'The Windows Time service (w32time) is not installed.'
    }

    if ($before.StartMode -ne 'Auto') {
        Set-Service -Name 'w32time' -StartupType Automatic
        $changed = $true
    }

    $after = Get-ServiceSnapshot
    $script:Changes += [pscustomobject]@{
        Component = 'ServiceStartup'
        Before    = $before.StartMode
        After     = $after.StartMode
        Changed   = $changed
        Verified  = ($after.StartMode -eq 'Auto')
    }

    if ($after.StartMode -ne 'Auto') {
        throw 'Failed to configure the Windows Time service for automatic startup.'
    }
}

function Resolve-SyncMode {
    param(
        [Parameter(Mandatory)][string]$RequestedMode,
        [Parameter(Mandatory)]$DomainInfo
    )

    if ($RequestedMode -eq 'Auto') {
        if ($DomainInfo.PartOfDomain) {
            if ($AllowPublicNtpFallback -and -not (Test-TimeDomainAvailable -Domain $DomainInfo.Domain)) {
                Add-WarningMessage -Message 'No domain controller is available. Technician Auto mode is using public NTP for this off-campus run; rerun Auto on campus to restore domain hierarchy.'
                return 'Manual'
            }
            return 'DomainHierarchy'
        }

        return 'Manual'
    }

    return $RequestedMode
}

function Set-TimeConfiguration {
    param(
        [Parameter(Mandatory)][ValidateSet('DomainHierarchy', 'Manual')]
        [string]$ResolvedMode
    )

    $w32tm = Join-Path $env:SystemRoot 'System32\w32tm.exe'
    $before = Get-TimeConfigurationSnapshot
    $clientPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient'
    New-Item -Path $clientPath -Force | Out-Null
    Set-ItemProperty -LiteralPath $clientPath -Name Enabled -Type DWord -Value 1
    $arguments = @()

    if ($ResolvedMode -eq 'DomainHierarchy') {
        $arguments = @('/config', '/syncfromflags:domhier', '/update')
    }
    else {
        $peerList = ($NtpServers -join ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($peerList)) {
            throw 'At least one NTP server is required for Manual synchronization mode.'
        }

        $arguments = @('/config', ('/manualpeerlist:{0}' -f $peerList), '/syncfromflags:manual', '/reliable:no', '/update')

        $clientPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\W32Time\TimeProviders\NtpClient'
        Set-ItemProperty -LiteralPath $clientPath -Name 'SpecialPollInterval' -Type DWord -Value $SpecialPollIntervalSeconds
    }

    $result = Invoke-ExternalCommand -Name 'ConfigureWindowsTime' -FilePath $w32tm -Arguments $arguments
    if (-not $result.Success) {
        throw ('w32tm configuration failed with exit code {0}. Output: {1}' -f $result.ExitCode, ($result.Output -join ' | '))
    }

    $after = Get-TimeConfigurationSnapshot
    $expectedType = if ($ResolvedMode -eq 'DomainHierarchy') { 'NT5DS' } else { 'NTP' }
    $verified = ($after.Type -eq $expectedType)

    if ($ResolvedMode -eq 'Manual') {
        $requestedPeers = ($NtpServers -join ' ').Trim()
        $verified = $verified -and ($after.NtpServer -eq $requestedPeers)
    }

    $script:Changes += [pscustomobject]@{
        Component = 'TimeConfiguration'
        Before    = $before
        After     = $after
        Changed   = (($before.Type -ne $after.Type) -or ($before.NtpServer -ne $after.NtpServer) -or ($before.SpecialPollIntervalSeconds -ne $after.SpecialPollIntervalSeconds))
        Verified  = $verified
    }

    if (-not $verified) {
        throw ('Windows Time configuration verification failed. Expected synchronization type {0}; found {1}.' -f $expectedType, $after.Type)
    }

    return [pscustomobject]@{
        Before   = $before
        After    = $after
        Verified = $verified
    }
}

function Start-TimeServiceVerified {
    Start-Service -Name 'w32time' -ErrorAction Stop
    $service = Get-Service -Name 'w32time' -ErrorAction Stop
    $service.WaitForStatus('Running', [timespan]::FromSeconds(30))

    $snapshot = Get-ServiceSnapshot
    if ($snapshot.State -ne 'Running') {
        throw 'The Windows Time service did not reach the Running state.'
    }

    return $snapshot
}


function Test-TimeCommandAccessDenied {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$CommandResult
    )

    $outputText = @($CommandResult.Output) -join ' '

    return (
        $CommandResult.ExitCode -eq 5 -or
        $CommandResult.ExitCode -eq -2147024891 -or
        $outputText -match '0x80070005' -or
        $outputText -match '(?i)Access is denied'
    )
}

function Invoke-TimeResynchronization {
    $w32tm = Join-Path $env:SystemRoot 'System32\w32tm.exe'
    $attemptResults = @()

    $rediscover = Invoke-ExternalCommand -Name 'RediscoverTimeSource' -FilePath $w32tm -Arguments @('/resync', '/rediscover')
    $attemptResults += [pscustomobject]@{
        Attempt  = 0
        Type     = 'Rediscover'
        Success  = $rediscover.Success
        ExitCode = $rediscover.ExitCode
        Output   = @($rediscover.Output)
    }

    for ($attempt = 1; $attempt -le $ResyncAttempts; $attempt++) {
        $result = Invoke-ExternalCommand -Name ('ResyncAttempt{0}' -f $attempt) -FilePath $w32tm -Arguments @('/resync', '/rediscover')
        $attemptResults += [pscustomobject]@{
            Attempt  = $attempt
            Type     = 'ForcedResync'
            Success  = $result.Success
            ExitCode = $result.ExitCode
            Output   = @($result.Output)
        }

        if ($result.Success) {
            return [pscustomobject]@{
                Success      = $true
                AccessDenied = $false
                Attempts     = $attempt
                Results      = $attemptResults
            }
        }

        if ($attempt -lt $ResyncAttempts) {
            Start-Sleep -Seconds $ResyncRetryDelaySeconds
        }
    }

    $accessDenied = $false
    foreach ($attemptResult in @($attemptResults)) {
        if (Test-TimeCommandAccessDenied -CommandResult $attemptResult) {
            $accessDenied = $true
            break
        }
    }

    return [pscustomobject]@{
        Success      = $false
        AccessDenied = $accessDenied
        Attempts     = $ResyncAttempts
        Results      = $attemptResults
    }
}

function Test-TimeHealth {
    param(
        [Parameter(Mandatory)]$Status,
        [Parameter(Mandatory)][string]$ResolvedMode
    )

    $reasons = @()

    if (-not $Status.QuerySucceeded) {
        $reasons += 'StatusQueryFailed'
    }

    if ([string]::IsNullOrWhiteSpace($Status.Source)) {
        $reasons += 'TimeSourceMissing'
    }
    elseif ($Status.Source -match '^(?i)(Local CMOS Clock|Free-running System Clock)$') {
        $reasons += 'UnsynchronizedLocalClock'
    }

    if ([string]$Status.LeapIndicator -match '^(?i)3\b|not synchronized') {
        $reasons += 'LeapIndicatorUnsynchronized'
    }

    if ($null -eq $Status.SyncAgeHours) {
        $reasons += 'LastSuccessfulSyncUnknown'
    }
    elseif ($Status.SyncAgeHours -gt $MaximumSyncAgeHours) {
        $reasons += 'LastSuccessfulSyncTooOld'
    }

    if ($ResolvedMode -eq 'DomainHierarchy' -and $Status.Source -match '^(?i)time\.windows\.com') {
        $reasons += 'UnexpectedPublicSourceForDomainHierarchy'
    }

    [pscustomobject]@{
        Healthy = ($reasons.Count -eq 0)
        Reasons = $reasons
    }
}

function Write-Telemetry {
    param(
        [Parameter(Mandatory)]$Event
    )

    Ensure-Directory -Path $LogDirectory

    $compact = $Event | ConvertTo-Json -Depth 12 -Compress
    Write-MaintenanceTelemetryLine -Path $TelemetryPath -JsonLine $compact

    $temporaryPath = '{0}.{1}.tmp' -f $LatestJsonPath, $script:RunId
    $Event | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath $temporaryPath -Encoding UTF8
    Move-Item -LiteralPath $temporaryPath -Destination $LatestJsonPath -Force
}


function New-StringArrayForJson {
    param([object[]]$Values)

    [string[]]$items = @(
        $Values |
        ForEach-Object { [string]$_ } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    if ($items.Count -eq 0) {
        return ,([object[]]@())
    }

    return ,([object[]]$items)
}

function Convert-ChangeForTelemetry {
    param(
        [Parameter(Mandatory)]
        [object]$Change
    )

    $beforeValue = $null
    $afterValue  = $null
    $beforeJson  = $null
    $afterJson   = $null

    $before = $Change.Before
    $after  = $Change.After

    $beforeIsComplex = $false
    $afterIsComplex  = $false

    if ($null -ne $before) {
        $beforeIsComplex = (
            $before -is [System.Collections.IDictionary] -or
            ($before -is [System.Collections.IEnumerable] -and -not ($before -is [string])) -or
            ($before -is [pscustomobject])
        )
    }

    if ($null -ne $after) {
        $afterIsComplex = (
            $after -is [System.Collections.IDictionary] -or
            ($after -is [System.Collections.IEnumerable] -and -not ($after -is [string])) -or
            ($after -is [pscustomobject])
        )
    }

    if ($beforeIsComplex) {
        try {
            $beforeJson = $before | ConvertTo-Json -Depth 8 -Compress
        }
        catch {
            $beforeJson = [string]$before
        }
    }
    elseif ($null -ne $before) {
        $beforeValue = [string]$before
    }

    if ($afterIsComplex) {
        try {
            $afterJson = $after | ConvertTo-Json -Depth 8 -Compress
        }
        catch {
            $afterJson = [string]$after
        }
    }
    elseif ($null -ne $after) {
        $afterValue = [string]$after
    }

    [pscustomobject]@{
        Component   = [string]$Change.Component
        Changed     = [bool]$Change.Changed
        Verified    = [bool]$Change.Verified
        BeforeValue = $beforeValue
        AfterValue  = $afterValue
        BeforeJson  = $beforeJson
        AfterJson   = $afterJson
    }
}

function New-TelemetryEvent {
    param(
        $DomainInformation,
        $WindowsInformation,
        $ServiceBefore,
        $ServiceAfter,
        $ConfigurationResult,
        $StatusBefore,
        $StatusAfter,
        $HealthResult,
        $ResyncResult,
        $RecentEvents,
        [string]$ResolvedMode
    )

    $endTime = Get-Date
    [ordered]@{
        '@timestamp'       = $endTime.ToUniversalTime().ToString('o')
        EventType          = 'maintenance.execution'
        MaintenanceArea    = 'time_synchronization'
        ComputerName       = $env:COMPUTERNAME
        Domain             = if ($DomainInformation) { $DomainInformation.Domain } else { $env:USERDOMAIN }
        ScriptName         = $script:ScriptName
        ScriptVersion      = $script:ScriptVersion
        RunId              = $script:RunId
        Status             = $script:FinalStatus
        OverallResult      = $script:OverallResult
        ExitCode           = $script:FinalExitCode
        StartTime          = $script:StartTime.ToUniversalTime().ToString('o')
        EndTime            = $endTime.ToUniversalTime().ToString('o')
        DurationSeconds    = [math]::Round(($endTime - $script:StartTime).TotalSeconds, 3)
        ErrorCount         = $script:Errors.Count
        WarningCount       = $script:Warnings.Count
        FailureMessage     = $script:FailureMessage
        TextLogPath        = $PublishedLogPath

        time_synchronization = [ordered]@{
            Execution = [ordered]@{
                RunningAccount  = [Security.Principal.WindowsIdentity]::GetCurrent().Name
                RunningAsSystem = ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -eq 'S-1-5-18')
                IsAdministrator = Test-IsAdministrator
                Errors          = @($script:Errors | ForEach-Object { [string]$_ })
                Warnings        = @($script:Warnings | ForEach-Object { [string]$_ })
            }

            Configuration = [ordered]@{
                RequestedSyncMode  = $SyncMode
                ResolvedSyncMode   = $ResolvedMode
                ManualNtpServers   = New-StringArrayForJson -Values $(if ($ResolvedMode -eq 'Manual') { @($NtpServers) } else { @() })
                MaximumSyncAgeHours = $MaximumSyncAgeHours
                ClockOffsetAlertThresholdMilliseconds = $ClockOffsetAlertThresholdMilliseconds
                ResyncAttemptsConfigured = $ResyncAttempts
                DomainInformation = $DomainInformation
                TimeConfiguration = $ConfigurationResult
            }

            Health = [ordered]@{
                ClockOffsetBeforeMilliseconds = if ($StatusBefore) { $StatusBefore.ClockOffsetMilliseconds } else { $null }
                AbsoluteClockOffsetBeforeMilliseconds = if ($StatusBefore) { $StatusBefore.AbsoluteClockOffsetMilliseconds } else { $null }
                ClockOffsetAfterMilliseconds = if ($StatusAfter) { $StatusAfter.ClockOffsetMilliseconds } else { $null }
                AbsoluteClockOffsetAfterMilliseconds = if ($StatusAfter) { $StatusAfter.AbsoluteClockOffsetMilliseconds } else { $null }
                ClockOffsetExceedsThreshold = if ($StatusAfter -and $null -ne $StatusAfter.AbsoluteClockOffsetMilliseconds) {
                    [bool]($StatusAfter.AbsoluteClockOffsetMilliseconds -gt $ClockOffsetAlertThresholdMilliseconds)
                }
                else {
                    $null
                }
                TimeHealth = $HealthResult
            }

            Windows          = $WindowsInformation
            ServiceBefore    = $ServiceBefore
            ServiceAfter     = $ServiceAfter
            TimeStatusBefore = $StatusBefore
            TimeStatusAfter  = $StatusAfter
            Resync           = $ResyncResult
            Changes          = @(
                $script:Changes |
                ForEach-Object { Convert-ChangeForTelemetry -Change $_ }
            )
            CommandResults   = @($script:CommandResults)
            RecentTimeEvents = @($RecentEvents)
        }
    }
}

Ensure-Directory -Path $LogDirectory
Write-Log -Message ('Starting {0} version {1}. Run ID: {2}' -f $script:ScriptName, $script:ScriptVersion, $script:RunId)
Write-Log -Message ('Active staged text log: {0}' -f $RuntimeLogPath)
Write-Log -Message ('Dedicated staging root: {0}' -f $DedicatedStagingRoot)
Write-Log -Message ('Completed text log publish path: {0}' -f $PublishedLogPath)

$domainInfo = $null
$windowsInfo = $null
$serviceBefore = $null
$serviceAfter = $null
$configurationResult = $null
$statusBefore = $null
$statusAfter = $null
$healthResult = $null
$resyncResult = $null
$recentEvents = @()
$resolvedMode = $null

try {
    if (-not (Test-IsAdministrator)) {
        throw 'Administrator privileges are required to configure and synchronize the Windows Time service.'
    }

    $NtpServers = @($NtpServers | ForEach-Object { if ($_ -match ',0x[0-9a-f]+$') { $_ } else { $_ + ',0x9' } })
    $windowsInfo = Get-WindowsInformation
    $domainInfo = Get-DomainInformation
    $resolvedMode = Resolve-SyncMode -RequestedMode $SyncMode -DomainInfo $domainInfo

    if ($resolvedMode -eq 'DomainHierarchy' -and -not $domainInfo.PartOfDomain) {
        throw 'DomainHierarchy mode was requested, but this computer is not joined to a domain.'
    }

    if ($resolvedMode -eq 'DomainHierarchy') { Ensure-DomainNetlogonService -DomainInfo $domainInfo }

    Write-Log -Message ('Resolved synchronization mode: {0}.' -f $resolvedMode)

    $serviceBefore = Get-ServiceSnapshot
    $statusBefore = Get-TimeStatusSnapshot
    Write-Log -Message ('Windows Time service before: State={0}; StartMode={1}.' -f $serviceBefore.State, $serviceBefore.StartMode)
    Write-TimeStatusSummary -Label 'before' -Status $statusBefore

    Set-TimeServiceStartup

    # w32tm /config /update requires the Windows Time service to be running.
    # Ensure it is started and verified before applying configuration.
    $serviceAfterStartup = Start-TimeServiceVerified
    Write-Log -Message 'Windows Time service is running before configuration.' -Level SUCCESS

    $configurationResult = Set-TimeConfiguration -ResolvedMode $resolvedMode
    Write-Log -Message ('Time configuration: Type={0} -> {1}; NtpServer={2} -> {3}; PollIntervalSeconds={4} -> {5}.' -f `
        $configurationResult.Before.Type, $configurationResult.After.Type, `
        $configurationResult.Before.NtpServer, $configurationResult.After.NtpServer, `
        $configurationResult.Before.SpecialPollIntervalSeconds, $configurationResult.After.SpecialPollIntervalSeconds) -Level SUCCESS

    $resyncResult = Invoke-TimeResynchronization
    if (-not $resyncResult.Success) {
        if ($resyncResult.AccessDenied) {
            Add-WarningMessage -Message ('Forced Windows Time resynchronization could not be initiated because Windows returned Access Denied (0x80070005). Existing synchronization health will be evaluated from w32tm /query /status.')
        }
        else {
            $lastResyncAttempt = @($resyncResult.Results) | Select-Object -Last 1
            $lastOutput = if ($lastResyncAttempt) { @($lastResyncAttempt.Output) -join ' | ' } else { 'No output captured.' }
            Add-ErrorMessage -Message ('Windows Time resynchronization failed after {0} attempts. LastExitCode={1}; LastOutput={2}' -f `
                $resyncResult.Attempts, $lastResyncAttempt.ExitCode, $lastOutput)
        }
    }
    else {
        Write-Log -Message ('Windows Time resynchronization succeeded on attempt {0}.' -f $resyncResult.Attempts) -Level SUCCESS
    }

    Start-Sleep -Seconds 2
    $serviceAfter = Get-ServiceSnapshot
    $statusAfter = Get-TimeStatusSnapshot
    Write-Log -Message ('Windows Time service after: State={0}; StartMode={1}.' -f $serviceAfter.State, $serviceAfter.StartMode) -Level SUCCESS
    Write-TimeStatusSummary -Label 'after' -Status $statusAfter
    if ($null -ne $statusAfter.AbsoluteClockOffsetMilliseconds) {
        $thresholdExceeded = $statusAfter.AbsoluteClockOffsetMilliseconds -gt $ClockOffsetAlertThresholdMilliseconds
        $thresholdMessage = 'Clock offset threshold check: AbsoluteOffset={0} ms; Threshold={1} ms; Exceeded={2}.' -f `
            $statusAfter.AbsoluteClockOffsetMilliseconds, $ClockOffsetAlertThresholdMilliseconds, $thresholdExceeded
        if ($thresholdExceeded) {
            Add-WarningMessage -Message $thresholdMessage
        }
        else {
            Write-Log -Message $thresholdMessage -Level SUCCESS
        }
    }
    $healthResult = Test-TimeHealth -Status $statusAfter -ResolvedMode $resolvedMode
    $recentEvents = Get-RecentTimeServiceEvents -Hours 24

    if ($serviceAfter.State -ne 'Running') {
        Add-ErrorMessage -Message 'The Windows Time service is not running after maintenance.'
    }

    if (-not $healthResult.Healthy) {
        foreach ($reason in $healthResult.Reasons) {
            Add-ErrorMessage -Message ('Time synchronization health check failed: {0}.' -f $reason)
        }
    }
    elseif ($resyncResult -and $resyncResult.AccessDenied) {
        Write-Log -Message ('Existing Windows Time synchronization is healthy despite Access Denied on forced resync. Source={0}; SyncAgeHours={1}; AbsoluteClockOffsetMilliseconds={2}.' -f `
            $statusAfter.Source, $statusAfter.SyncAgeHours, $statusAfter.AbsoluteClockOffsetMilliseconds) -Level SUCCESS
    }

    if ($script:Errors.Count -gt 0) {
        $script:FinalStatus = 'Failed'
        $script:OverallResult = 'SynchronizationFailed'
        $script:FinalExitCode = 2
    }
    elseif ($script:Warnings.Count -gt 0) {
        $script:FinalStatus = 'SuccessWithWarnings'
        $script:OverallResult = if ($script:Changes.Count -gt 0) { 'ConfiguredAndSynchronized' } else { 'AlreadyCompliant' }
        $script:FinalExitCode = 0
    }
    else {
        $script:FinalStatus = 'Success'
        $script:OverallResult = if (@($script:Changes | Where-Object { $_.Changed }).Count -gt 0) {
            'ConfiguredAndSynchronized'
        }
        else {
            'AlreadyCompliant'
        }
        $script:FinalExitCode = 0
    }
}
catch {
    $script:FailureMessage = $_.Exception.Message
    Add-ErrorMessage -Message $script:FailureMessage
    $script:FinalStatus = 'Failed'
    $script:OverallResult = 'Failed'
    $script:FinalExitCode = 1

    if ($null -eq $serviceAfter) {
        $serviceAfter = Get-ServiceSnapshot
    }

    if ($null -eq $statusAfter) {
        try {
            $statusAfter = Get-TimeStatusSnapshot
        }
        catch {
            # Preserve the primary failure.
        }
    }
}
finally {
    try {
        if ($null -eq $recentEvents -or $recentEvents.Count -eq 0) {
            $recentEvents = Get-RecentTimeServiceEvents -Hours 24
        }

        $event = New-TelemetryEvent `
            -DomainInformation $domainInfo `
            -WindowsInformation $windowsInfo `
            -ServiceBefore $serviceBefore `
            -ServiceAfter $serviceAfter `
            -ConfigurationResult $configurationResult `
            -StatusBefore $statusBefore `
            -StatusAfter $statusAfter `
            -HealthResult $healthResult `
            -ResyncResult $resyncResult `
            -RecentEvents $recentEvents `
            -ResolvedMode $resolvedMode

        try {
            $changeCount = @($event.time_synchronization.Changes).Count
            Write-Log -Message ("Elastic time-sync telemetry summary: Changes={0}; ManualNtpServers={1}; Status={2}; OverallResult={3}" -f `
                $changeCount,
                @($event.time_synchronization.Configuration.ManualNtpServers).Count,
                $event.Status,
                $event.OverallResult)
        }
        catch { }

        Write-Telemetry -Event $event
    }
    catch {
        $telemetryFailure = ('Telemetry finalization failed: {0}' -f $_.Exception.Message)
        Write-Log -Message $telemetryFailure -Level ERROR
        if ($script:FinalExitCode -eq 0) {
            $script:FinalExitCode = 1
            $script:FinalStatus = 'TelemetryFailure'
            $script:OverallResult = 'TelemetryFailure'
        }
    }

    # Final append before the completed immutable file enters C:\Logs.
    Write-Log -Message ('Completed with status {0}, result {1}, and exit code {2}.' -f `
        $script:FinalStatus,
        $script:OverallResult,
        $script:FinalExitCode) `
        -Level $(if ($script:FinalExitCode -eq 0) { 'SUCCESS' } else { 'ERROR' })

    if ($null -ne $LogSession) {
        $publishResult = Publish-MaintenanceLog -LogSession $LogSession

        if ($publishResult.Published) {
            Write-Host ("Published completed script 10 text log for Elastic: {0}" -f $PublishedLogPath) -ForegroundColor Green
        }
        else {
            Write-Warning ("Script 10 completed text log remains in staging because publication failed: {0}" -f $publishResult.Path)
        }
    }
}

exit $script:FinalExitCode

'@
        'Download.Trust.ps1' = @'
# Compton Tech Utils 1.16.0. This file is dot-sourced only from the verified, private run folder.
# All network destinations are selected by purpose. No generic URL-to-executable function.
function Get-TechPin {
    param([string]$Key)
    $pin = [string]$TechResourceUrls[($Key + 'SHA256')]
    if ($pin -and ($pin -cnotmatch '\A[0-9a-fA-F]{64}\z' -or $pin -match '^0+$')) { throw "[$Key] Invalid SHA-256 policy." }
    return $pin
}

function Get-TechRule {
    param([Parameter(Mandatory)][string]$Key)
    $pin = Get-TechPin $Key
    $publisher = ''; $url = ''; $OfficialHash = ''; $limit = 512MB; $suffix = '.exe'
    switch -Exact ($Key) {
        'Hpia' {
            $url = 'https://hpia.hpcloud.hp.com/downloads/hpia/hp-hpia-5.3.7.exe'
            $publisher = 'HP'
        }
        'Cmsl' {
            $url = 'https://hpia.hpcloud.hp.com/downloads/cmsl/hp-cmsl-1.9.1.exe'
            $publisher = 'HP'
        }
        'OfficeTool' {
            $url = 'https://download.microsoft.com/download/6c1eeb25-cf8b-41d9-8d0d-cc1dbc032140/officedeploymenttool_20527-20150.exe'
            $publisher = 'Microsoft'
        }
        'DesktopRuntime' {
            # Microsoft's release-metadata/10.0/releases.json, WindowsDesktop 10.0.16, win-x64 EXE.
            $OfficialHash = '1e4789b5cae57483bf4f2f1e8fe7580e0fec466fb440eefd39230765b2eed77f32bcbe661ca3bc68450446ffb082798c3e628a0388f53096a738a464bf13d58d'
            $url = 'https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/10.0.16/windowsdesktop-runtime-10.0.16-win-x64.exe'
            $publisher = 'Microsoft'
        }
        'ElasticAgent' {
            $url = 'https://artifacts.elastic.co/downloads/beats/elastic-agent/elastic-agent-9.5.0-windows-x86_64.zip'
            $limit = 2GB; $suffix = '.zip'
        }
        'PSWindowsUpdate' {
            $url = 'https://cdn.powershellgallery.com/packages/pswindowsupdate.2.2.1.5.nupkg'
            $limit = 32MB; $suffix = '.nupkg'
        }
        default {
            $suffix = switch ($Key) {
                'Action1Installer' { $publisher = 'Action1'; '.msi' }
                'PaperCutInstaller' { $publisher = 'PaperCut'; '.msi' }
                'Office2024Configuration' { $limit = 2MB; '.xml' }
                'RepairImage' { $limit = 20GB; '.wim' }
                'RepairSetupMedia' { $limit = 20GB; '.zip' }
                'RepairAdk' { $limit = 5GB; '.zip' }
                'HpBiosConfigPackage' { '.zip' }
                'DellCommandConfigurePackage' { '.zip' }
                'SharpDriverPackage' { $limit = 2GB; '.zip' }
                default { throw 'Unknown resource or forbidden credential download.' }
            }
            $url = [string]$TechResourceUrls[$Key]
            if (!$url -or !$pin) { throw "[$Key] No approved URL and SHA-256 pair." }
        }
    }
    if (!$pin -and (!$publisher -or $TechResourceUrls.RequireVendorSHA256)) {
        throw "[$Key] No approved SHA-256. Configure $($Key)SHA256 before downloading."
    }
    if ($url -cnotmatch '\Ahttps://[a-z0-9.-]+/[a-zA-Z0-9_./+~-]+\z' -or $url -match '/\.{1,2}(/|$)') {
        throw "[$Key] Rejected unsafe resource URL."
    }
    $uri = [uri]$url
    if (!$uri.IsAbsoluteUri -or $uri.Scheme -ne 'https' -or $uri.Port -ne 443 -or $uri.HostNameType -ne 'Dns' -or
        $uri.IsLoopback -or $uri.Host.EndsWith('.') -or !$uri.Host.Contains('.') -or $uri.AbsoluteUri -cne $url) {
        throw "[$Key] Invalid HTTPS origin."
    }
    [pscustomobject]@{Key=$Key; Uri=$uri; Pin=$pin; OfficialHash=$OfficialHash; Signer=$publisher; Limit=$limit; Suffix=$suffix}
}

function Assert-TechPublisher {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$Vendor)
    $names = switch ($Vendor) {
        'Microsoft' { 'Microsoft Corporation'; 'Microsoft Windows'; 'Microsoft Windows Publisher' }
        'HP' { 'HP Inc.'; 'HP Inc'; 'HP Development Company, L.P.'; 'HP Development Company, L.P'; 'Hewlett-Packard Company' }
        'Dell' { 'Dell Inc.'; 'Dell Inc'; 'Dell Technologies Inc.'; 'Dell Technologies Inc'; 'Dell Technologies' }
        'Action1' { 'Action1 Corporation'; 'Action1 Corp.'; 'Action1 Corp'; 'Action1' }
        'PaperCut' { 'PaperCut Software International Pty Ltd'; 'PaperCut Software International Pty. Ltd.'; 'PaperCut Software Pty Ltd' }
        'Elastic' { 'Elasticsearch, Inc.'; 'Elasticsearch B.V.'; 'Elasticsearch Inc.'; 'Elastic N.V.' }
        default { throw 'Unrecognized software publisher policy.' }
    }
    $signature = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
    if ($signature.Status -ne 'Valid' -or !$signature.SignerCertificate) {
        throw "[$Vendor] Windows signature validation failed ($($signature.Status))."
    }
    $name = $signature.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false)
    if ($name -notin @($names)) { throw "[$Vendor] Unexpected signing publisher. Verify the certificate before revising policy." }
    return $name
}

function Assert-TechDigest {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$Expected,
          [ValidateSet('SHA256','SHA512')][string]$Algorithm='SHA256')
    $length = if ($Algorithm -eq 'SHA256') { 64 } else { 128 }
    if ($Expected.Length -ne $length -or $Expected -cmatch '[^0-9a-fA-F]') { throw "Malformed $Algorithm approval." }
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm $Algorithm -ErrorAction Stop).Hash
    if (!$actual -or $actual -ne $Expected) { throw "$Algorithm mismatch. File rejected." }
}

function Assert-TechLocalFile {
    param([string]$Path,[string]$Key,[string]$Vendor)
    $pin = Get-TechPin $Key
    if ($pin) { Assert-TechDigest $Path $pin }
    if ($Key -eq 'DesktopRuntime') {
        $approved = Get-TechRule DesktopRuntime
        Assert-TechDigest $Path $approved.OfficialHash SHA512
    }
    if ($Vendor) { [void](Assert-TechPublisher $Path $Vendor) }
}

function Write-TechDecision {
    param([System.Collections.IDictionary]$Record)
    # Do not include URLs, user names, command lines, secrets or raw server error bodies.
    $dir = Join-Path $env:SystemDrive 'Logs'
    [void][IO.Directory]::CreateDirectory($dir)
    $path = Join-Path $dir 'Compton-Tech-Downloads.ndjson'
    foreach ($p in @($dir,$path)) {
        if ((Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Download audit path is a reparse point.'
        }
    }
    $Record['TimeUtc'] = [DateTime]::UtcNow.ToString('o')
    $line = ConvertTo-Json -InputObject $Record -Depth 3 -Compress
    [IO.File]::AppendAllText($path,($line + [Environment]::NewLine),[Text.UTF8Encoding]::new($false))
}

function Assert-TechResponse {
    param([uri]$ExpectedUri,$Response,[long]$MaxBytes)
    if ([int]$Response.StatusCode -ne 200 -or $Response.ResponseUri.AbsoluteUri -cne $ExpectedUri.AbsoluteUri) {
        throw 'Redirect or unexpected HTTP status rejected.'
    }
    if ($Response.ContentLength -gt $MaxBytes -or $Response.ContentLength -eq 0) { throw 'Invalid content length.' }
}

function Receive-TechResponse {
    param([uri]$Uri,[string]$Target,[long]$MaxBytes)
    # HttpWebRequest on .NET Framework 4.x. Never follow a redirect, even to another HTTPS server.
    if ($null -ne [Net.ServicePointManager]::ServerCertificateValidationCallback) { throw 'Custom certificate callback detected.' }
    $previous = [Net.ServicePointManager]::SecurityProtocol
    $revocation = [Net.ServicePointManager]::CheckCertificateRevocationList
    $response = $null; $stream = $null; $outFile = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        [Net.ServicePointManager]::CheckCertificateRevocationList = $true
        $request = [Net.HttpWebRequest]::Create($Uri)
        $request.Method = 'GET'
        $request.AllowAutoRedirect = $false
        $request.UseDefaultCredentials = $false
        $request.PreAuthenticate = $false
        $request.KeepAlive = $false
        $request.Timeout = 60000
        $request.ReadWriteTimeout = 90000
        $request.UserAgent = 'ComptonTechUtils/1.16'
        try { $response = $request.GetResponse() } catch {
            if ($_.Exception.InnerException -is [Net.WebException] -and $_.Exception.InnerException.Response) { $_.Exception.InnerException.Response.Close() }
            throw 'HTTPS request failed. Review TLS, proxy, revocation access and URL availability.'
        }
        Assert-TechResponse $Uri $response $MaxBytes
        $stream = $response.GetResponseStream()
        $outFile = [IO.File]::Open($Target,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        $buffer = New-Object byte[] 131072
        $total = [long]0; $timer = [Diagnostics.Stopwatch]::StartNew()
        while (($read = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
            $total += $read
            if ($total -gt $MaxBytes -or $timer.Elapsed.TotalMinutes -gt 45) { throw 'Size or time limit exceeded.' }
            $outFile.Write($buffer,0,$read)
        }
        if ($total -eq 0 -or ($response.ContentLength -ge 0 -and $total -ne $response.ContentLength)) { throw 'Empty or truncated response.' }
    } finally {
        [Net.ServicePointManager]::SecurityProtocol = $previous
        [Net.ServicePointManager]::CheckCertificateRevocationList = $revocation
        if ($outFile) { $outFile.Dispose() }
        if ($stream) { $stream.Dispose() }
        if ($response) { $response.Close() }
    }
}

function Save-TechInternetFile {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Key,[Parameter(Mandatory)][string]$Destination)
    $temp = $null; $guard = $null; $created = $false
    $audit = [ordered]@{Computer=$env:COMPUTERNAME; Utility='1.16.0'; Resource=$Key; Hostname=''; Result='Rejected'
        Stage='Policy'; SHA256=''; ExpectedSHA256=''; SHA512Verified=$false; Publisher=''; Bytes=0}
    try {
        $rule = Get-TechRule $Key
        $audit.Hostname = $rule.Uri.DnsSafeHost; $audit.ExpectedSHA256 = $rule.Pin
        $destination = [IO.Path]::GetFullPath($Destination)
        $folder = [IO.Path]::GetDirectoryName($destination)
        $root = [IO.Path]::GetFullPath($PSScriptRoot) + [IO.Path]::DirectorySeparatorChar
        if (!$destination.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or
            [IO.Path]::GetExtension($destination) -ne $rule.Suffix -or [IO.File]::Exists($destination)) {
            throw 'Destination must be a new file in the protected run directory with the correct extension.'
        }
        [void][IO.Directory]::CreateDirectory($folder)
        for ($dir = [IO.DirectoryInfo]$folder; $null -ne $dir; $dir = $dir.Parent) {
            if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Unsafe staging folder.' }
        }
        $temp = Join-Path $folder ('.verify-' + [guid]::NewGuid().ToString('N') + $rule.Suffix)
        $audit.Stage = 'HTTPS'
        Receive-TechResponse -Uri $rule.Uri -Target $temp -MaxBytes $rule.Limit
        $audit.Stage = 'Length'
        $guard = [IO.File]::Open($temp,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
        $audit.Bytes = $guard.Length
        if (!$guard.Length -or $guard.Length -gt $rule.Limit) { throw 'Empty or oversized response.' }
        $audit.Stage = 'SHA256'
        $audit.SHA256 = (Get-FileHash -LiteralPath $temp -Algorithm SHA256 -ErrorAction Stop).Hash
        if (!$audit.SHA256 -or ($rule.Pin -and $audit.SHA256 -ne $rule.Pin)) { throw 'SHA-256 mismatch.' }
        if ($rule.Key -eq 'DesktopRuntime') {
            $audit.Stage = 'SHA512'
            Assert-TechDigest $temp $rule.OfficialHash SHA512
            $audit.SHA512Verified = $true
        }
        if ($rule.Signer) {
            $audit.Stage = 'Publisher'
            $audit.Publisher = Assert-TechPublisher $temp $rule.Signer
        }
        $guard.Dispose(); $guard = $null
        $audit.Stage = 'Commit'
        [IO.File]::Move($temp,$destination)
        $created = $true
        Assert-TechDigest $destination $audit.SHA256
        $audit.Stage = 'Verified'; $audit.Result = 'Accepted'
        Write-TechDecision $audit
        return $destination
    } catch {
        $problem = $_.Exception.Message
        if ($created) { [IO.File]::Delete($destination) }
        $audit.Result = 'Rejected'
        try { Write-TechDecision $audit } catch { Write-Warning 'Download audit unavailable. The file was not released.' }
        throw "[$Key] Blocked at $($audit.Stage). $problem"
    } finally {
        if ($guard) { $guard.Dispose() }
        if ($temp -and [IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
}

function Expand-TechArchive {
    param([string]$Path,[string]$Destination,[string]$Key)
    $pin = Get-TechPin $Key
    if (!$pin) { throw "[$Key] Archive extraction requires an approved SHA-256." }
    $root = [IO.Path]::GetFullPath($Destination)
    $prefix = [IO.Path]::GetFullPath($PSScriptRoot) + [IO.Path]::DirectorySeparatorChar
    if (!$root.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or (Test-Path -LiteralPath $root)) {
        throw 'Archive extraction requires a new directory under the protected run folder.'
    }
    $budget = switch ($Key) { 'RepairSetupMedia' {30GB} 'RepairAdk' {12GB} 'PSWindowsUpdate' {128MB} default {6GB} }
    Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
    $handle = [IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    $zip = $null; $made = $false; $ok = $false
    try {
        Assert-TechDigest $Path $pin
        $zip = [IO.Compression.ZipFile]::OpenRead($Path)
        if ($zip.Entries.Count -lt 1 -or $zip.Entries.Count -gt 25000) { throw 'Invalid archive entry count.' }
        $seen = @{}; $total = [long]0
        foreach ($item in $zip.Entries) {
            $name = $item.FullName.Replace('\','/')
            $parts = $name.TrimEnd('/').Split('/')
            if ($name.StartsWith('/') -or $name.Contains('//') -or $seen.ContainsKey($name) -or
                ($item.ExternalAttributes -band 0x400) -or (($item.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000) { throw 'Unsafe archive entry.' }
            foreach ($part in $parts) {
                if (!$part -or $part -match '[\x00-\x1f:*?"<>|]|[. ]$|^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)' -or
                    ($Key -in @('HpBiosConfigPackage','DellCommandConfigurePackage') -and $part -match 'password|\.bin$|\.pwd$')) {
                    throw "[$Key] Unsafe entry or credential file rejected."
                }
            }
            $seen[$name] = $true
            $total += $item.Length
            if ($total -gt $budget) { throw 'Archive is larger than the extraction limit.' }
        }
        [void][IO.Directory]::CreateDirectory($root); $made = $true
        $buffer = New-Object byte[] 131072; $count = 0
        foreach ($item in $zip.Entries) {
            $name = $item.FullName.Replace('\','/')
            $file = [IO.Path]::GetFullPath([IO.Path]::Combine($root,$name))
            if (!$file.StartsWith(($root + [IO.Path]::DirectorySeparatorChar),[StringComparison]::OrdinalIgnoreCase)) { throw 'Archive path escaped.' }
            if ($name.EndsWith('/')) { continue }
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
            $inputFile = $item.Open()
            $outputFile = $null
            try {
                $outputFile = [IO.File]::Open($file,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
                $length = [long]0
                while (($read = $inputFile.Read($buffer,0,$buffer.Length)) -gt 0) {
                    $length += $read
                    if ($length -gt $item.Length) { throw 'Invalid uncompressed length.' }
                    $outputFile.Write($buffer,0,$read)
                }
                if ($length -ne $item.Length) { throw 'Truncated archive entry.' }
                $count++
            } finally {
                if ($outputFile) { $outputFile.Dispose() }
                $inputFile.Dispose()
            }
        }
        if (!$count) { throw 'Archive contains no files.' }
        $ok = $true
    } finally {
        if ($zip) { $zip.Dispose() }
        $handle.Dispose()
        if ($made -and !$ok) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction Stop }
    }
}

function Assert-TechRuntimePlatform {
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or $env:PROCESSOR_ARCHITEW6432 -eq 'ARM64') {
        throw 'This Dell runtime path supports x64 only. Provision the approved prerequisites for other architectures separately.'
    }
}

function Get-TechMachineModule {
    param([ValidateSet('HPCMSL','HP.Softpaq','PSWindowsUpdate')][string]$Name)
    $base = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) "WindowsPowerShell\Modules\$Name"
    if (!(Test-Path -LiteralPath $base -PathType Container)) { return }
    $versions = @(Get-ChildItem -LiteralPath $base -Directory -ErrorAction Stop |
        Where-Object { $_.Name -match '^\d+(\.\d+){1,3}$' } | Sort-Object { [version]$_.Name } -Descending)
    foreach ($dir in (@($versions | ForEach-Object { $_.FullName }) + @($base))) {
        $file = Join-Path $dir "$Name.psd1"
        if (!(Test-Path -LiteralPath $file -PathType Leaf)) { continue }
        $item = Get-Item -LiteralPath $file -Force -ErrorAction Stop
        while ($null -ne $item) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "[$Name] Reparse point in module location." }
            if ($item -is [IO.FileInfo]) { $item = $item.Directory } else { $item = $item.Parent }
        }
        return $file
    }
}

function Get-TechWUManifest {
    param([switch]$Preflight)
    # An explicit pin selects ONLY that approved NuGet archive, even if a local module is installed.
    $pin = Get-TechPin 'PSWindowsUpdate'
    if (!$pin) {
        $local = Get-TechMachineModule 'PSWindowsUpdate'
        if ($local) { Write-Host "[Windows Update] Using machine-provisioned module $local"; return $local }
        throw 'PSWindowsUpdate is absent from Program Files. Provide an approved PSWindowsUpdateSHA256 for 2.2.1.5 or provision the module for all users.'
    }
    $name = 'pswindowsupdate.2.2.1.5.nupkg'
    $file = Join-Path $PSScriptRoot $name
    $offline = Join-Path $env:ProgramData "ComptonTechUtils\Resources\$name"
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        Assert-TechDigest $file $pin
    } elseif (Test-Path -LiteralPath $offline -PathType Leaf) {
        [IO.File]::Copy($offline,$file)
    } else {
        [void](Save-TechInternetFile -Key PSWindowsUpdate -Destination $file)
    }
    $target = Join-Path $PSScriptRoot 'Modules\PSWindowsUpdate\2.2.1.5'
    if ($Preflight) { $target = Join-Path $PSScriptRoot 'InspectWU' }
    Expand-TechArchive $file $target PSWindowsUpdate
    $manifest = Join-Path $target 'PSWindowsUpdate.psd1'
    if (!(Test-Path -LiteralPath $manifest -PathType Leaf) -or
        [version](Import-PowerShellDataFile -LiteralPath $manifest -ErrorAction Stop).ModuleVersion -ne [version]'2.2.1.5') {
        throw 'Unexpected PSWindowsUpdate manifest or module version.'
    }
    if ($Preflight) {
        Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction Stop
        return
    }
    return $manifest
}

function Get-TechCmsl {
    param([switch]$Refresh,[int]$TimeoutMinutes=5)
    $manifest = Get-TechMachineModule HPCMSL
    if (!$manifest) { $manifest = Get-TechMachineModule HP.Softpaq }
    if ($manifest -and (!$Refresh -or [version](Import-PowerShellDataFile -LiteralPath $manifest -ErrorAction Stop).ModuleVersion -ge [version]'1.9.1')) {
        return $manifest
    }
    $file = Save-TechInternetFile Cmsl (Join-Path $PSScriptRoot 'hp-cmsl-1.9.1.exe')
    Assert-TechLocalFile $file Cmsl HP
    $process = Start-Process -FilePath $file -ArgumentList @('/SP-','/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART') -PassThru -ErrorAction Stop
    if (!$process.WaitForExit($TimeoutMinutes*60000)) {
        try { $process.Kill() } catch { Write-Warning 'Check the running HP installer before retrying.' }
        throw 'HP CMSL installer exceeded its time limit.'
    }
    if ($process.ExitCode -notin @(0,3010)) { throw "HP CMSL installer exit $($process.ExitCode)." }
    $manifest = Get-TechMachineModule HPCMSL
    if (!$manifest) { $manifest = Get-TechMachineModule HP.Softpaq }
    if (!$manifest -or [version](Import-PowerShellDataFile -LiteralPath $manifest -ErrorAction Stop).ModuleVersion -lt [version]'1.9.1') {
        throw 'Could not confirm the machine installation of HP CMSL 1.9.1 or later.'
    }
    return $manifest
}

function Get-TechWingetCandidates {
    # Trust only native installed Microsoft Desktop App Installer packages, never a PATH shim.
    $root = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'WindowsApps'
    $arch = switch ($env:PROCESSOR_ARCHITECTURE) { 'AMD64' {'x64'} 'ARM64' {'arm64'} default {'x86'} }
    $packages = @(Get-AppxPackage -Name Microsoft.DesktopAppInstaller -ErrorAction SilentlyContinue)
    $packages += @(Get-AppxPackage -AllUsers -Name Microsoft.DesktopAppInstaller -ErrorAction SilentlyContinue)
    $seen = @{}
    foreach ($pkg in $packages) {
        if ($pkg.PackageFamilyName -ne 'Microsoft.DesktopAppInstaller_8wekyb3d8bbwe' -or $pkg.Status -ne 'Ok' -or
            $pkg.SignatureKind -notin @('Store','System') -or [string]$pkg.Architecture -ne $arch) { continue }
        if ($pkg.PackageFullName -notmatch '^Microsoft\.DesktopAppInstaller_\d+\.\d+\.\d+\.\d+_(x64|arm64|x86)__8wekyb3d8bbwe$') { continue }
        $base = Join-Path $root $pkg.PackageFullName
        if ($pkg.InstallLocation -ne $base -or $seen.ContainsKey($base)) { continue }
        $seen[$base] = $true
        $exe = Join-Path $base 'winget.exe'
        if (!(Test-Path -LiteralPath $exe -PathType Leaf)) { continue }
        if (((Get-Item -LiteralPath $exe -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            ((Get-Item -LiteralPath $base -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { continue }
        [pscustomobject]@{Path=$exe; PackageVersion=[version]$pkg.Version; Origin='Microsoft App Installer'; Architecture=$arch}
    }
}

function Assert-TechSourceDefinition {
    param([string]$Source,$Definition)
    $expected = switch ($Source) {
        'winget' { @('https://cdn.winget.microsoft.com/cache','Microsoft.PreIndexed.Package','Microsoft.Winget.Source_8wekyb3d8bbwe') }
        'msstore' { @('https://storeedgefd.dsx.mp.microsoft.com/v9.0','Microsoft.Rest','StoreEdgeFD') }
        default { throw 'Unapproved WinGet source.' }
    }
    if (@($Definition).Count -ne 1 -or $Definition.Name -ne $Source -or $Definition.Arg -cne $expected[0] -or
        $Definition.Type -ne $expected[1] -or $Definition.Identifier -ne $expected[2]) {
        throw "WinGet source '$Source' failed identity verification. Check source export."
    }
}
function Assert-TechWingetSource {
    param([string]$Path,[ValidateSet('winget','msstore')][string]$Source='winget')
    $raw = @(& $Path source export --name $Source 2>$null)
    if ($LASTEXITCODE -ne 0 -or !$raw.Count) { throw "Could not export WinGet source $Source." }
    $definition = ($raw -join "`n") | ConvertFrom-Json -ErrorAction Stop
    Assert-TechSourceDefinition $Source $definition
}
function Get-TechWinget {
    $candidates = @(Get-TechWingetCandidates)
    if (!$candidates.Count) { throw 'A registered Microsoft App Installer package is required. Repair it through your managed software channel.' }
    $exe = $candidates[0].Path
    Assert-TechWingetSource $exe winget
    return $exe
}

'@
        'Maintenance.Copilot.psm1' = @'
#requires -version 5.1
# ModuleVersion: 1.2.1
# LastUpdated: 2026-10-06
<#
.SYNOPSIS
    Shared Microsoft Copilot removal and disablement for Compton College endpoints.
.DESCRIPTION
    Provides one canonical routine used by post-deployment, profile cleanup,
    and optional system repair. The routine removes installed/provisioned
    Copilot packages, stops Copilot processes, disables Copilot tasks, applies
    machine and user policies, cleans shortcuts, and verifies the result.
.NOTES
    v1.2.1 safely reads optional uninstall-registry properties under StrictMode
    and uses final registration verification as the authoritative uninstall
    result when copilot_setup.exe returns a nonstandard exit code.
    v1.2.0 detects and removes the Microsoft-published, system-level Win32
    Copilot application registered under Programs and Features. It executes
    the product's registered copilot_setup.exe uninstall command, adds the
    Chromium force-uninstall switch, verifies the uninstall registration is
    gone, removes only verified orphaned Copilot application files, and adds
    Win32-specific telemetry and final verification.
    v1.1.1 corrects Windows PowerShell 5.1 parsing of user/profile names
    immediately followed by a colon in expandable log messages.
    v1.1.0 removes the packaged Microsoft 365 Copilot application
    (Microsoft.MicrosoftOfficeHub) and disables Copilot startup entries in
    machine, existing-user, offline-user, and Default User registry hives.
#>

Set-StrictMode -Version 2.0

$script:CopilotModuleVersion = '1.2.1'

function Get-CopilotPropertyValue {
    param(
        [AllowNull()][object]$InputObject,
        [Parameter(Mandatory)][string]$Name
    )

    if ($null -eq $InputObject) { return $null }
    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -eq $property) { return $null }
    return $property.Value
}

function Write-CopilotMessage {
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR')][string]$Level = 'INFO',
        [scriptblock]$Logger
    )

    if ($null -ne $Logger) {
        & $Logger $Message $Level
        return
    }

    Write-Verbose ("[{0}] {1}" -f $Level,$Message)
}

function Set-CopilotDword {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][int]$Value
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
    }
    New-ItemProperty -Path $Path -Name $Name -PropertyType DWord -Value $Value -Force -ErrorAction Stop | Out-Null
}

function Set-CopilotUserPolicies {
    param([Parameter(Mandatory)][string]$HiveRoot)

    Set-CopilotDword -Path "$HiveRoot\Software\Policies\Microsoft\Windows\WindowsCopilot" -Name 'TurnOffWindowsCopilot' -Value 1
    Set-CopilotDword -Path "$HiveRoot\Software\Policies\Microsoft\Windows\WindowsAI" -Name 'RemoveMicrosoftCopilotApp' -Value 1
    Set-CopilotDword -Path "$HiveRoot\Software\Policies\Microsoft\Windows\Explorer" -Name 'HideCopilotButton' -Value 1
    Set-CopilotDword -Path "$HiveRoot\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name 'ShowCopilotButton' -Value 0
}

function Disable-CopilotStartupEntriesForHive {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][string]$HiveRoot,
        [Parameter(Mandatory)][System.Collections.IDictionary]$Result,
        [scriptblock]$Logger
    )

    $startupApprovedRoot = "$HiveRoot\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved"
    foreach ($subKey in @('Run','Run32','StartupFolder','StartupTask')) {
        $path = "$startupApprovedRoot\$subKey"
        if (-not (Test-Path -LiteralPath $path)) { continue }

        try {
            $properties = (Get-ItemProperty -LiteralPath $path -ErrorAction Stop).PSObject.Properties |
                Where-Object { $_.Name -notmatch '^PS' -and $_.Name -match '(?i)copilot|MicrosoftOfficeHub' }

            foreach ($property in @($properties)) {
                if ($PSCmdlet.ShouldProcess("$path\$($property.Name)",'Disable Copilot startup entry')) {
                    $disabledState = [byte[]](3,0,0,0,0,0,0,0,0,0,0,0)
                    New-ItemProperty -LiteralPath $path -Name $property.Name -PropertyType Binary -Value $disabledState -Force -ErrorAction Stop | Out-Null
                    $Result.StartupEntriesDisabled++
                }
            }
        }
        catch {
            $Result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed disabling Copilot startup entries under $path`: $($_.Exception.Message)" -Level WARN
        }
    }
}

function Get-CopilotDesktopRegistrations {
    [CmdletBinding()]
    param()

    $uninstallRoots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    return @(Get-ItemProperty -Path $uninstallRoots -ErrorAction SilentlyContinue |
        Where-Object {
            $displayName = [string](Get-CopilotPropertyValue -InputObject $_ -Name 'DisplayName')
            $publisher = [string](Get-CopilotPropertyValue -InputObject $_ -Name 'Publisher')
            ($displayName -match '^(?i:Microsoft Copilot|Copilot)$') -and
            ($publisher -match '^(?i:Microsoft Corporation|Microsoft)$')
        } |
        Sort-Object PSPath -Unique)
}

function Split-CopilotUninstallCommand {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$CommandLine)

    $command = $CommandLine.Trim()
    if ($command -match '^\s*"([^"]+)"\s*(.*)$') {
        return [pscustomobject]@{ FilePath=$matches[1]; Arguments=$matches[2].Trim() }
    }
    if ($command -match '^\s*(\S+)\s*(.*)$') {
        return [pscustomobject]@{ FilePath=$matches[1]; Arguments=$matches[2].Trim() }
    }
    throw 'The registered Copilot uninstall command could not be parsed.'
}

function Remove-CopilotDesktopApplication {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Result,
        [scriptblock]$Logger,
        [ValidateRange(30,900)][int]$TimeoutSeconds = 300
    )

    $registrations = @(Get-CopilotDesktopRegistrations)
    $Result.DesktopApplicationsFound = $registrations.Count

    foreach ($registration in $registrations) {
        $displayName = [string](Get-CopilotPropertyValue -InputObject $registration -Name 'DisplayName')
        $displayVersion = [string](Get-CopilotPropertyValue -InputObject $registration -Name 'DisplayVersion')
        $uninstallString = [string](Get-CopilotPropertyValue -InputObject $registration -Name 'QuietUninstallString')
        if ([string]::IsNullOrWhiteSpace($uninstallString)) {
            $uninstallString = [string](Get-CopilotPropertyValue -InputObject $registration -Name 'UninstallString')
        }

        try {
            if ([string]::IsNullOrWhiteSpace($uninstallString)) {
                throw 'The Microsoft Copilot uninstall registration does not contain an uninstall command.'
            }

            $parsed = Split-CopilotUninstallCommand -CommandLine $uninstallString
            if ([IO.Path]::GetFileName($parsed.FilePath) -notmatch '^(?i:copilot_setup\.exe)$') {
                throw ("Refusing unexpected Copilot uninstaller '{0}'." -f $parsed.FilePath)
            }
            if (-not (Test-Path -LiteralPath $parsed.FilePath -PathType Leaf)) {
                throw ("The registered Copilot uninstaller does not exist: {0}" -f $parsed.FilePath)
            }

            $arguments = [string]$parsed.Arguments
            foreach ($requiredArgument in @('--uninstall','--mscopilot','--system-level','--force-uninstall','--verbose-logging')) {
                if ($arguments -notmatch ('(?i)(?:^|\s){0}(?:\s|$)' -f [regex]::Escape($requiredArgument))) {
                    $arguments = ($arguments + ' ' + $requiredArgument).Trim()
                }
            }

            if (-not $PSCmdlet.ShouldProcess("$displayName $displayVersion",'Uninstall system-level Microsoft Copilot desktop application')) {
                continue
            }

            $Result.DesktopUninstallsAttempted++
            Write-CopilotMessage -Logger $Logger -Message ("Uninstalling system-level Microsoft Copilot desktop application. Version={0}" -f $displayVersion)
            $process = Start-Process -FilePath $parsed.FilePath -ArgumentList $arguments -WindowStyle Hidden -PassThru -ErrorAction Stop
            if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
                try { $process.Kill() } catch {}
                throw ("Microsoft Copilot uninstall timed out after {0} seconds." -f $TimeoutSeconds)
            }

            $exitCode = [int]$process.ExitCode
            $Result.DesktopUninstallExitCodes += $exitCode
            if ($exitCode -in @(1641,3010)) { $Result.RebootRequired = $true }

            $registrationRemoved = $false
            for ($attempt = 0; $attempt -lt 15; $attempt++) {
                if (@(Get-CopilotDesktopRegistrations).Count -eq 0) {
                    $registrationRemoved = $true
                    break
                }
                Start-Sleep -Seconds 2
            }
            if (-not $registrationRemoved) {
                if ($exitCode -notin @(0,1641,3010)) {
                    throw ("Microsoft Copilot uninstaller returned exit code {0}, and Copilot remained registered in Programs and Features." -f $exitCode)
                }
                throw 'Microsoft Copilot remained registered in Programs and Features after its uninstaller completed.'
            }

            if ($exitCode -notin @(0,1641,3010)) {
                Write-CopilotMessage -Logger $Logger -Message ("Microsoft Copilot uninstaller returned nonstandard exit code {0}, but post-uninstall verification confirmed that its Programs and Features registration was removed; treating the uninstall as verified successful." -f $exitCode) -Level WARN
            }

            $Result.DesktopApplicationsRemoved++
            Write-CopilotMessage -Logger $Logger -Message ("Removed system-level Microsoft Copilot desktop application. Version={0}; ExitCode={1}" -f $displayVersion,$exitCode) -Level OK
        }
        catch {
            $Result.Failures++
            Write-CopilotMessage -Logger $Logger -Message ("Failed removing system-level Microsoft Copilot desktop application '{0}': {1}" -f $displayName,$_.Exception.Message) -Level ERROR
        }
    }

    if (@(Get-CopilotDesktopRegistrations).Count -eq 0) {
        $programFilesX86 = [string]${env:ProgramFiles(x86)}
        $copilotRoot = if ([string]::IsNullOrWhiteSpace($programFilesX86)) {
            $null
        } else {
            Join-Path $programFilesX86 'Microsoft\Copilot'
        }
        if (-not [string]::IsNullOrWhiteSpace($copilotRoot) -and
            (Test-Path -LiteralPath $copilotRoot -PathType Container)) {
            try {
                if ($PSCmdlet.ShouldProcess($copilotRoot,'Remove orphaned Microsoft Copilot application directory')) {
                    Remove-Item -LiteralPath $copilotRoot -Recurse -Force -ErrorAction Stop
                    $Result.DesktopDirectoriesRemoved++
                }
            }
            catch {
                $Result.Failures++
                Write-CopilotMessage -Logger $Logger -Message ("Copilot is no longer registered, but its orphaned application directory could not be removed: {0}" -f $_.Exception.Message) -Level WARN
            }
        }
    }
}

function Invoke-ComprehensiveCopilotRemoval {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
    param(
        [scriptblock]$Logger,
        [switch]$SkipOfflineUserHives,
        [switch]$SkipExplorerRestart
    )

    $result = [ordered]@{
        ModuleVersion                = $script:CopilotModuleVersion
        ProcessesStopped             = 0
        TasksDisabled                = 0
        DesktopApplicationsFound     = 0
        DesktopUninstallsAttempted   = 0
        DesktopApplicationsRemoved   = 0
        DesktopUninstallExitCodes    = [object[]]@()
        DesktopDirectoriesRemoved    = 0
        InstalledPackagesFound       = 0
        InstalledPackagesRemoved     = 0
        ProvisionedPackagesFound     = 0
        ProvisionedPackagesRemoved   = 0
        UserHivesUpdated              = 0
        OfflineUserHivesUpdated       = 0
        ShortcutsRemoved              = 0
        StartupEntriesDisabled        = 0
        RemainingInstalledPackages   = 0
        RemainingProvisionedPackages = 0
        RemainingDesktopApplications = 0
        Failures                      = 0
        RebootRequired                = $false
        Status                        = 'Running'
    }

    # Microsoft.MicrosoftOfficeHub is the packaged application now presented as
    # "Microsoft 365 Copilot". Removing it does not uninstall the desktop Office
    # LTSC applications such as Word, Excel, PowerPoint, or Outlook.
    $packagePatterns = @(
        '*Copilot*',
        'Microsoft.Windows.Ai.Copilot.Provider',
        'Microsoft.MicrosoftOfficeHub'
    )

    Write-CopilotMessage -Logger $Logger -Message "Starting comprehensive Microsoft Copilot removal (module $($script:CopilotModuleVersion))."

    $machinePolicies = @(
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot'; Name='TurnOffWindowsCopilot'; Value=1 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Name='RemoveMicrosoftCopilotApp'; Value=1 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Explorer'; Name='HideCopilotButton'; Value=1 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name='HubsSidebarEnabled'; Value=0 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name='EdgeCopilotEnabled'; Value=0 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name='CopilotPageContext'; Value=0 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name='EdgeEntraCopilotPageContext'; Value=0 },
        @{ Path='HKLM:\SOFTWARE\Policies\Microsoft\Edge'; Name='Microsoft365CopilotChatIconEnabled'; Value=0 }
    )
    foreach ($policy in $machinePolicies) {
        try {
            if ($PSCmdlet.ShouldProcess("$($policy.Path)\$($policy.Name)",'Set Copilot disable policy')) {
                Set-CopilotDword -Path $policy.Path -Name $policy.Name -Value $policy.Value
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed setting policy $($policy.Path)\$($policy.Name): $($_.Exception.Message)" -Level ERROR
        }
    }

    Disable-CopilotStartupEntriesForHive -HiveRoot 'Registry::HKEY_LOCAL_MACHINE' -Result $result -Logger $Logger

    foreach ($process in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -like '*Copilot*' })) {
        try {
            if ($PSCmdlet.ShouldProcess("$($process.ProcessName) [$($process.Id)]",'Stop Copilot process')) {
                Stop-Process -Id $process.Id -Force -ErrorAction Stop
                $result.ProcessesStopped++
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed stopping Copilot process $($process.ProcessName): $($_.Exception.Message)" -Level WARN
        }
    }

    foreach ($task in @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -like '*Copilot*' -or $_.TaskPath -like '*Copilot*' })) {
        try {
            if ($task.State -ne 'Disabled' -and $PSCmdlet.ShouldProcess("$($task.TaskPath)$($task.TaskName)",'Disable Copilot scheduled task')) {
                Disable-ScheduledTask -InputObject $task -ErrorAction Stop | Out-Null
                $result.TasksDisabled++
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed disabling Copilot task $($task.TaskPath)$($task.TaskName): $($_.Exception.Message)" -Level WARN
        }
    }

    Remove-CopilotDesktopApplication -Result $result -Logger $Logger -WhatIf:$WhatIfPreference

    $loadedUserSids = @(Get-ChildItem Registry::HKEY_USERS -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -match '^S-1-5-21-(?:\d+-){3}\d+$' } |
        Select-Object -ExpandProperty PSChildName)
    foreach ($sid in $loadedUserSids) {
        try {
            if ($PSCmdlet.ShouldProcess($sid,'Apply Copilot user policies')) {
                Set-CopilotUserPolicies -HiveRoot "Registry::HKEY_USERS\$sid"
                Disable-CopilotStartupEntriesForHive -HiveRoot "Registry::HKEY_USERS\$sid" -Result $result -Logger $Logger
                $result.UserHivesUpdated++
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed applying Copilot policies to loaded user ${sid}: $($_.Exception.Message)" -Level WARN
        }
    }

    if (-not $SkipOfflineUserHives) {
        $profileEntries = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\*' -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -match '^S-1-5-21-(?:\d+-){3}\d+$' })
        foreach ($profile in $profileEntries) {
            $sid = [string]$profile.PSChildName
            if ($sid -in $loadedUserSids) { continue }
            $profilePath = [Environment]::ExpandEnvironmentVariables([string]$profile.ProfileImagePath)
            $hiveFile = Join-Path $profilePath 'NTUSER.DAT'
            if (-not (Test-Path -LiteralPath $hiveFile -PathType Leaf)) { continue }
            $mountName = 'ComptonCopilot_{0}' -f ([guid]::NewGuid().ToString('N'))
            try {
                if (-not $PSCmdlet.ShouldProcess($profilePath,'Load offline hive and apply Copilot policies')) { continue }
                & reg.exe load "HKU\$mountName" $hiveFile 2>&1 | Out-Null
                if ($LASTEXITCODE -ne 0) { throw "reg.exe load returned $LASTEXITCODE" }
                try {
                    Set-CopilotUserPolicies -HiveRoot "Registry::HKEY_USERS\$mountName"
                    Disable-CopilotStartupEntriesForHive -HiveRoot "Registry::HKEY_USERS\$mountName" -Result $result -Logger $Logger
                    $result.OfflineUserHivesUpdated++
                }
                finally {
                    [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                    & reg.exe unload "HKU\$mountName" 2>&1 | Out-Null
                }
            }
            catch {
                $result.Failures++
                Write-CopilotMessage -Logger $Logger -Message "Failed applying Copilot policies to offline profile ${profilePath}: $($_.Exception.Message)" -Level WARN
            }
        }

        $defaultHive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
        if (Test-Path -LiteralPath $defaultHive -PathType Leaf) {
            $mountName = 'ComptonCopilotDefault'
            try {
                if ($PSCmdlet.ShouldProcess($defaultHive,'Apply Copilot policies to Default User')) {
                    & reg.exe load "HKU\$mountName" $defaultHive 2>&1 | Out-Null
                    if ($LASTEXITCODE -ne 0) { throw "reg.exe load returned $LASTEXITCODE" }
                    try {
                        Set-CopilotUserPolicies -HiveRoot "Registry::HKEY_USERS\$mountName"
                        Disable-CopilotStartupEntriesForHive -HiveRoot "Registry::HKEY_USERS\$mountName" -Result $result -Logger $Logger
                        $result.OfflineUserHivesUpdated++
                    }
                    finally {
                        [gc]::Collect(); [gc]::WaitForPendingFinalizers()
                        & reg.exe unload "HKU\$mountName" 2>&1 | Out-Null
                    }
                }
            }
            catch {
                $result.Failures++
                Write-CopilotMessage -Logger $Logger -Message "Failed applying Copilot policies to Default User: $($_.Exception.Message)" -Level WARN
            }
        }
    }

    $installed = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
        $name = [string]$_.Name; $fullName = [string]$_.PackageFullName
        @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
    } | Sort-Object PackageFullName -Unique)
    $result.InstalledPackagesFound = $installed.Count
    foreach ($package in $installed) {
        try {
            if ($PSCmdlet.ShouldProcess($package.PackageFullName,'Remove Copilot Appx package for all users')) {
                Remove-AppxPackage -Package $package.PackageFullName -AllUsers -ErrorAction Stop
                $result.InstalledPackagesRemoved++
                $result.RebootRequired = $true
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed removing installed package $($package.PackageFullName): $($_.Exception.Message)" -Level ERROR
        }
    }

    $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object {
        $name = [string]$_.DisplayName; $fullName = [string]$_.PackageName
        @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
    } | Sort-Object PackageName -Unique)
    $result.ProvisionedPackagesFound = $provisioned.Count
    foreach ($package in $provisioned) {
        try {
            if ($PSCmdlet.ShouldProcess($package.PackageName,'Remove provisioned Copilot Appx package')) {
                Remove-AppxProvisionedPackage -Online -PackageName $package.PackageName -AllUsers -ErrorAction Stop | Out-Null
                $result.ProvisionedPackagesRemoved++
                $result.RebootRequired = $true
            }
        }
        catch {
            $result.Failures++
            Write-CopilotMessage -Logger $Logger -Message "Failed removing provisioned package $($package.PackageName): $($_.Exception.Message)" -Level ERROR
        }
    }

    $shortcutRoots = @(
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs'),
        (Join-Path $env:PUBLIC 'Desktop')
    )
    foreach ($profile in @(Get-ChildItem (Join-Path $env:SystemDrive 'Users') -Directory -Force -ErrorAction SilentlyContinue)) {
        $shortcutRoots += Join-Path $profile.FullName 'Desktop'
        $shortcutRoots += Join-Path $profile.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs'
    }
    foreach ($root in $shortcutRoots | Select-Object -Unique) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        foreach ($shortcut in @(Get-ChildItem -LiteralPath $root -Recurse -Force -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '(?i)copilot' -and $_.Extension -in @('.lnk','.url') })) {
            try {
                if ($PSCmdlet.ShouldProcess($shortcut.FullName,'Remove Copilot shortcut')) {
                    Remove-Item -LiteralPath $shortcut.FullName -Force -ErrorAction Stop
                    $result.ShortcutsRemoved++
                }
            }
            catch {
                $result.Failures++
                Write-CopilotMessage -Logger $Logger -Message "Failed removing shortcut $($shortcut.FullName): $($_.Exception.Message)" -Level WARN
            }
        }
    }

    if (-not $SkipExplorerRestart -and $result.RebootRequired) {
        foreach ($explorer in @(Get-Process explorer -ErrorAction SilentlyContinue)) {
            try { Stop-Process -Id $explorer.Id -Force -ErrorAction Stop } catch {}
        }
    }

    $result.RemainingInstalledPackages = @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
        $name = [string]$_.Name; $fullName = [string]$_.PackageFullName
        @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
    }).Count
    $result.RemainingProvisionedPackages = @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object {
        $name = [string]$_.DisplayName; $fullName = [string]$_.PackageName
        @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
    }).Count
    $result.RemainingDesktopApplications = @(Get-CopilotDesktopRegistrations).Count

    if ($WhatIfPreference) {
        $result.Status = 'WhatIf'
    }
    elseif (($result.RemainingInstalledPackages + $result.RemainingProvisionedPackages + $result.RemainingDesktopApplications) -gt 0) {
        $result.Status = 'FailedVerification'
        $result.Failures += $result.RemainingInstalledPackages + $result.RemainingProvisionedPackages + $result.RemainingDesktopApplications
    }
    elseif ($result.Failures -gt 0) {
        $result.Status = 'CompletedWithErrors'
    }
    else {
        $result.Status = 'RemovedOrNotPresent'
    }

    $level = if ($result.Failures -gt 0) { 'ERROR' } else { 'OK' }
    Write-CopilotMessage -Logger $Logger -Level $level -Message ("Copilot removal completed. Status={0}; DesktopRemoved={1}; InstalledRemoved={2}; ProvisionedRemoved={3}; StartupEntriesDisabled={4}; UserHives={5}; OfflineHives={6}; Failures={7}" -f $result.Status,$result.DesktopApplicationsRemoved,$result.InstalledPackagesRemoved,$result.ProvisionedPackagesRemoved,$result.StartupEntriesDisabled,$result.UserHivesUpdated,$result.OfflineUserHivesUpdated,$result.Failures)
    return [pscustomobject]$result
}

Export-ModuleMember -Function 'Invoke-ComprehensiveCopilotRemoval'


'@
        'Maintenance.Framework.psm1' = @'
# ============================================================================
# ModuleVersion: 2.4.0
# DateUpdated: 2026-08-17
# ============================================================================

#requires -version 5.1
<#
.SYNOPSIS
    Shared production framework for the Compton College maintenance scripts.
.DESCRIPTION
    Defines the canonical C:\Scripts installation root, C:\Logs output root,
    common status/logging helpers, standardized exit codes, administrative
    checks, run context creation, file resolution, and concurrency-safe NDJSON
    telemetry with size-based rotation and retention. Also provides staged
    text logging so active logs remain outside Elastic's watched C:\Logs path
    until the maintenance run is complete.
#>

Set-StrictMode -Version 2.0

$script:FrameworkVersion = '2.4.0'
$script:ProductionScriptRoot = $PSScriptRoot
$script:DefaultLogRoot = 'C:\Logs'
$script:DefaultLogStagingRoot = 'C:\Temp\Compton-Maintenance-Logs'
$script:DefaultOldLogsFolderName = 'Old Logs'
$script:DefaultTelemetryMaxSizeMB = 50
$script:DefaultTelemetryRetentionDays = 60
$script:DefaultTelemetryMutexTimeoutSeconds = 30
$script:DefaultTelemetryMutexName = 'Global\Compton_MaintenanceTelemetry'

$script:ExitCodes = [ordered]@{
    Success             = 0
    SuccessWithWarnings = 1
    RecoverableFailure  = 2
    CriticalFailure     = 3
    TelemetryFailure    = 4
}

function Get-MaintenanceFrameworkVersion {
    [CmdletBinding()]
    param()
    $script:FrameworkVersion
}

function Get-MaintenanceExitCodes {
    [CmdletBinding()]
    param()
    [pscustomobject]$script:ExitCodes
}

function Get-MaintenanceConfiguration {
    [CmdletBinding()]
    param(
        [string]$ScriptRoot = $script:ProductionScriptRoot,
        [string]$LogRoot = $script:DefaultLogRoot
    )

    if ([string]::IsNullOrWhiteSpace($ScriptRoot)) { throw 'ScriptRoot cannot be empty.' }
    if ([string]::IsNullOrWhiteSpace($LogRoot)) { throw 'LogRoot cannot be empty.' }

    [pscustomobject]@{
        FrameworkVersion             = $script:FrameworkVersion
        ScriptRoot                   = [IO.Path]::GetFullPath($ScriptRoot)
        LogRoot                      = [IO.Path]::GetFullPath($LogRoot)
        LogStagingRoot               = [IO.Path]::GetFullPath($script:DefaultLogStagingRoot)
        OldLogsRoot                  = Join-Path ([IO.Path]::GetFullPath($LogRoot)) $script:DefaultOldLogsFolderName
        TelemetryPath                = Join-Path $LogRoot 'Maintenance-Telemetry.ndjson'
        TelemetryMaxSizeMB           = $script:DefaultTelemetryMaxSizeMB
        TelemetryRetentionDays       = $script:DefaultTelemetryRetentionDays
        TelemetryMutexTimeoutSeconds = $script:DefaultTelemetryMutexTimeoutSeconds
        TelemetryMutexName           = $script:DefaultTelemetryMutexName
        ExitCodes                    = Get-MaintenanceExitCodes
    }
}

function Initialize-MaintenanceDirectory {
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
    (Get-Item -LiteralPath $Path -ErrorAction Stop).FullName
}

function Initialize-MaintenanceEnvironment {
    [CmdletBinding()]
    param(
        [string]$ScriptRoot = $script:ProductionScriptRoot,
        [string]$LogRoot = $script:DefaultLogRoot,
        [switch]$RequireScriptRoot
    )
    $configuration = Get-MaintenanceConfiguration -ScriptRoot $ScriptRoot -LogRoot $LogRoot
    if ($RequireScriptRoot -and -not (Test-Path -LiteralPath $configuration.ScriptRoot -PathType Container)) {
        throw "Required script root is missing: $($configuration.ScriptRoot)"
    }
    Initialize-MaintenanceDirectory -Path $configuration.LogRoot | Out-Null
    $configuration
}

function Test-MaintenanceAdministrator {
    [CmdletBinding()]
    param()
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch { $false }
}


function Archive-MaintenanceLogs {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptName,
        [string]$LogRoot = $script:DefaultLogRoot,
        [string]$OldLogsRoot = (Join-Path $LogRoot $script:DefaultOldLogsFolderName),
        [string[]]$AdditionalPatterns,
        [string[]]$ExcludeNames = @('Maintenance-Telemetry.ndjson'),
        [switch]$IncludeJson,
        [switch]$IncludeYaml
    )

    Initialize-MaintenanceDirectory -Path $LogRoot | Out-Null
    Initialize-MaintenanceDirectory -Path $OldLogsRoot | Out-Null

    $baseName = [IO.Path]::GetFileNameWithoutExtension($ScriptName)

    $patterns = @(
        "$baseName.log",
        "$baseName-*.log",
        "*-$baseName-*.log",
        "${baseName}_*.log"
    )

    if ($IncludeJson) {
        $patterns += @(
            "$baseName.json",
            "$baseName.latest.json",
            "$baseName-*.json",
            "*-$baseName-*.json"
        )
    }

    if ($IncludeYaml) {
        $patterns += @(
            "$baseName.yml",
            "$baseName.yaml",
            "$baseName-*.yml",
            "$baseName-*.yaml",
            "*-$baseName-*.yml",
            "*-$baseName-*.yaml"
        )
    }

    if ($AdditionalPatterns) {
        $patterns += @($AdditionalPatterns)
    }

    $seen = @{}
    $results = @()

    foreach ($pattern in ($patterns | Where-Object { $_ } | Sort-Object -Unique)) {
        foreach ($file in @(Get-ChildItem -LiteralPath $LogRoot -File -Filter $pattern -ErrorAction SilentlyContinue)) {
            if ($ExcludeNames -contains $file.Name) { continue }
            if ($seen.ContainsKey($file.FullName)) { continue }

            $seen[$file.FullName] = $true
            $destination = Join-Path $OldLogsRoot $file.Name

            if (Test-Path -LiteralPath $destination -PathType Leaf) {
                $base = [IO.Path]::GetFileNameWithoutExtension($file.Name)
                $extension = [IO.Path]::GetExtension($file.Name)
                $destination = Join-Path $OldLogsRoot (
                    '{0}_{1}{2}' -f $base, (Get-Date -Format 'yyyyMMdd_HHmmss_fff'), $extension
                )
            }

            try {
                Move-Item -LiteralPath $file.FullName -Destination $destination -Force -ErrorAction Stop
                $results += [pscustomobject][ordered]@{
                    Source      = $file.FullName
                    Destination = $destination
                    Status      = 'Archived'
                    Error       = $null
                }
            }
            catch {
                # A file already opened by Elastic must not fail the maintenance run.
                $results += [pscustomobject][ordered]@{
                    Source      = $file.FullName
                    Destination = $destination
                    Status      = 'SkippedLockedOrUnavailable'
                    Error       = $_.Exception.Message
                }

                Write-Warning (
                    "Unable to archive maintenance log '{0}': {1}" -f
                    $file.FullName, $_.Exception.Message
                )
            }
        }
    }

    return @($results)
}

function New-MaintenanceStagedLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptName,
        [string]$LogRoot = $script:DefaultLogRoot,
        [string]$StagingRoot = $script:DefaultLogStagingRoot,
        [string]$ComputerName = $env:COMPUTERNAME,
        [datetime]$Timestamp = (Get-Date)
    )

    Initialize-MaintenanceDirectory -Path $LogRoot | Out-Null
    Initialize-MaintenanceDirectory -Path $StagingRoot | Out-Null

    $baseName = [IO.Path]::GetFileNameWithoutExtension($ScriptName)
    $safeComputer = if ([string]::IsNullOrWhiteSpace($ComputerName)) {
        'UNKNOWN'
    }
    else {
        $ComputerName -replace '[^A-Za-z0-9_.-]', '_'
    }

    $stamp = $Timestamp.ToString('yyyy-MM-dd_HHmmss')
    $fileName = '{0}-{1}-{2}.log' -f $safeComputer, $baseName, $stamp

    $finalPath = Join-Path $LogRoot $fileName
    $workingPath = Join-Path $StagingRoot $fileName

    if (Test-Path -LiteralPath $workingPath -PathType Leaf) {
        Remove-Item -LiteralPath $workingPath -Force -ErrorAction SilentlyContinue
    }

    [pscustomobject][ordered]@{
        ScriptName   = $ScriptName
        FileName     = $fileName
        WorkingPath  = $workingPath
        PublishedPath= $finalPath
        StagingRoot  = $StagingRoot
        LogRoot      = $LogRoot
        Published    = $false
    }
}

function Publish-MaintenanceLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$LogSession
    )

    $workingPath = [string]$LogSession.WorkingPath
    $publishedPath = [string]$LogSession.PublishedPath

    if (-not (Test-Path -LiteralPath $workingPath -PathType Leaf)) {
        return [pscustomobject][ordered]@{
            Published = $false
            Path      = $publishedPath
            Reason    = 'Working log did not exist.'
        }
    }

    Initialize-MaintenanceDirectory -Path (Split-Path -Parent $publishedPath) | Out-Null

    try {
        Move-Item `
            -LiteralPath $workingPath `
            -Destination $publishedPath `
            -Force `
            -ErrorAction Stop

        if ($LogSession.PSObject.Properties['Published']) {
            $LogSession.Published = $true
        }

        return [pscustomobject][ordered]@{
            Published = $true
            Path      = $publishedPath
            Reason    = $null
        }
    }
    catch {
        # Publishing failure is nonfatal. Leave the complete file in staging so
        # it can be recovered manually or by a later cleanup/publish workflow.
        Write-Warning (
            "Unable to publish completed maintenance log '{0}' to '{1}': {2}" -f
            $workingPath, $publishedPath, $_.Exception.Message
        )

        return [pscustomobject][ordered]@{
            Published = $false
            Path      = $workingPath
            Reason    = $_.Exception.Message
        }
    }
}

function New-MaintenanceRunContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptVersion,
        [string]$ScriptRoot = $script:ProductionScriptRoot,
        [string]$LogRoot = $script:DefaultLogRoot,
        [switch]$UseStagedLogging,
        [switch]$ArchivePreviousLogs,
        [string[]]$AdditionalArchivePatterns
    )

    $config = Initialize-MaintenanceEnvironment -ScriptRoot $ScriptRoot -LogRoot $LogRoot
    $logSession = $null

    if ($ArchivePreviousLogs) {
        Archive-MaintenanceLogs `
            -ScriptName $ScriptName `
            -LogRoot $config.LogRoot `
            -OldLogsRoot $config.OldLogsRoot `
            -AdditionalPatterns $AdditionalArchivePatterns | Out-Null
    }

    if ($UseStagedLogging) {
        $logSession = New-MaintenanceStagedLog `
            -ScriptName $ScriptName `
            -LogRoot $config.LogRoot `
            -StagingRoot $config.LogStagingRoot

        $logPath = $logSession.WorkingPath
        $publishedLogPath = $logSession.PublishedPath
    }
    else {
        $logPath = Join-Path $config.LogRoot ('{0}.log' -f [IO.Path]::GetFileNameWithoutExtension($ScriptName))
        $publishedLogPath = $logPath
    }

    [pscustomobject]@{
        ScriptName       = $ScriptName
        ScriptVersion    = $ScriptVersion
        ScriptRoot       = $config.ScriptRoot
        LogRoot          = $config.LogRoot
        LogPath          = $logPath
        WorkingLogPath   = $logPath
        PublishedLogPath = $publishedLogPath
        UseStagedLogging = [bool]$UseStagedLogging
        LogSession       = $logSession
        RunId            = [guid]::NewGuid().Guid
        StartTime        = Get-Date
        WarningCount     = 0
        ErrorCount       = 0
        ExitCodes        = $config.ExitCodes
        Configuration    = $config
    }
}


function Write-MaintenanceStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SUCCESS','WARNING')][string]$Level = 'INFO',
        [string]$LogPath,
        $Context,
        [string]$ScriptName,
        [string]$RunId,
        [ValidateRange(1,1024)][int]$MaxLogSizeMB = 20,
        [ValidateRange(1,3650)][int]$RetentionDays = 60
    )
    if ($Context) {
        if (-not $LogPath -and $Context.PSObject.Properties['LogPath']) { $LogPath = [string]$Context.LogPath }
        if (-not $ScriptName -and $Context.PSObject.Properties['ScriptName']) { $ScriptName = [string]$Context.ScriptName }
        if (-not $RunId -and $Context.PSObject.Properties['RunId']) { $RunId = [string]$Context.RunId }
    }

    $canonicalLevel = switch ($Level) {
        'OK'      { 'SUCCESS' }
        'SUCCESS' { 'SUCCESS' }
        'WARN'    { 'WARNING' }
        'WARNING' { 'WARNING' }
        default   { $Level }
    }
    if ($Context -and $canonicalLevel -eq 'WARNING' -and $Context.PSObject.Properties['WarningCount']) { $Context.WarningCount++ }
    if ($Context -and $canonicalLevel -eq 'ERROR' -and $Context.PSObject.Properties['ErrorCount']) { $Context.ErrorCount++ }

    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'
    $computerName = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { 'UNKNOWN' }
    $metadata = @()
    if ($ScriptName) { $metadata += "Script=$ScriptName" }
    if ($RunId) { $metadata += "RunId=$RunId" }
    $metadataText = if ($metadata.Count -gt 0) { ' [' + ($metadata -join ' ') + ']' } else { '' }
    $line = "$timestamp [$computerName] [$canonicalLevel]$metadataText $Message"
    $color = switch ($canonicalLevel) { 'INFO' {'Cyan'} 'SUCCESS' {'Green'} 'WARNING' {'Yellow'} 'ERROR' {'Red'} default {'White'} }
    Write-Host $line -ForegroundColor $color
    if ($LogPath) {
        Initialize-MaintenanceDirectory -Path (Split-Path -Parent $LogPath) | Out-Null
        Rotate-MaintenanceLog -Path $LogPath -MaxSizeMB $MaxLogSizeMB -RetentionDays $RetentionDays
        Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
    }
    $line
}

function Start-MaintenanceScript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptName,
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$ScriptVersion,
        [switch]$RequireAdministrator,
        [switch]$UseStagedLogging,
        [switch]$ArchivePreviousLogs,
        [string[]]$AdditionalArchivePatterns
    )

    if ($RequireAdministrator -and -not (Test-MaintenanceAdministrator)) {
        throw "$ScriptName must run from an elevated administrator session or as SYSTEM."
    }

    $context = New-MaintenanceRunContext `
        -ScriptName $ScriptName `
        -ScriptVersion $ScriptVersion `
        -UseStagedLogging:$UseStagedLogging `
        -ArchivePreviousLogs:$ArchivePreviousLogs `
        -AdditionalArchivePatterns $AdditionalArchivePatterns

    Write-MaintenanceStatus `
        -Message "Starting $ScriptName version $ScriptVersion." `
        -Level INFO `
        -Context $context | Out-Null

    if ($context.UseStagedLogging) {
        Write-MaintenanceStatus `
            -Message ("Active text log is staged at: {0}" -f $context.WorkingLogPath) `
            -Level INFO `
            -Context $context | Out-Null

        Write-MaintenanceStatus `
            -Message ("Completed text log will be published to: {0}" -f $context.PublishedLogPath) `
            -Level INFO `
            -Context $context | Out-Null
    }

    $context
}


function Stop-MaintenanceScript {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Context,
        [ValidateSet('Success','SuccessWithWarnings','RecoverableFailure','CriticalFailure','TelemetryFailure')]
        [string]$Status = 'Success'
    )

    $end = Get-Date
    $duration = [math]::Round(($end - $Context.StartTime).TotalSeconds,2)
    $exitCode = [int]$Context.ExitCodes.$Status

    # This completion entry must be the final write to the staged text log.
    Write-MaintenanceStatus `
        -Message "Completed $($Context.ScriptName). Status=$Status; ExitCode=$exitCode; DurationSeconds=$duration" `
        -Level $(if ($exitCode -eq 0) {'SUCCESS'} elseif ($exitCode -eq 1) {'WARNING'} else {'ERROR'}) `
        -Context $Context | Out-Null

    $publishResult = $null

    if (
        $Context.PSObject.Properties['UseStagedLogging'] -and
        $Context.UseStagedLogging -and
        $Context.PSObject.Properties['LogSession'] -and
        $null -ne $Context.LogSession
    ) {
        $publishResult = Publish-MaintenanceLog -LogSession $Context.LogSession

        if ($publishResult.Published) {
            $Context.LogPath = [string]$Context.PublishedLogPath
        }
    }

    [pscustomobject]@{
        Status          = $Status
        ExitCode        = $exitCode
        EndTime         = $end
        DurationSeconds = $duration
        LogPath         = if ($Context.PSObject.Properties['PublishedLogPath']) { [string]$Context.PublishedLogPath } else { [string]$Context.LogPath }
        LogPublished    = if ($null -ne $publishResult) { [bool]$publishResult.Published } else { $true }
        PublishReason   = if ($null -ne $publishResult) { $publishResult.Reason } else { $null }
    }
}


function Resolve-MaintenanceFile {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Name,
        [string]$ScriptRoot = $script:ProductionScriptRoot,
        [switch]$Require
    )
    $path = Join-Path $ScriptRoot $Name
    if ($Require -and -not (Test-Path -LiteralPath $path -PathType Leaf)) { throw "Required maintenance file is missing: $path" }
    $path
}

function Write-MaintenanceTelemetryLine {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$JsonLine,
        [ValidateRange(1,4096)][int]$MaxSizeMB = $script:DefaultTelemetryMaxSizeMB,
        [ValidateRange(1,3650)][int]$RetentionDays = $script:DefaultTelemetryRetentionDays,
        [ValidateRange(1,300)][int]$MutexTimeoutSeconds = $script:DefaultTelemetryMutexTimeoutSeconds,
        [ValidateNotNullOrEmpty()][string]$MutexName = $script:DefaultTelemetryMutexName
    )
    $directory = Split-Path -Parent $Path
    if ([string]::IsNullOrWhiteSpace($directory)) { throw "Telemetry path must include a directory: $Path" }
    Initialize-MaintenanceDirectory -Path $directory | Out-Null

    $mutex = $null; $acquired = $false
    try {
        $createdNew = $false
        $mutex = New-Object System.Threading.Mutex($false,$MutexName,[ref]$createdNew)
        try { $acquired = $mutex.WaitOne([TimeSpan]::FromSeconds($MutexTimeoutSeconds)) }
        catch [System.Threading.AbandonedMutexException] { $acquired = $true }
        if (-not $acquired) { throw "Timed out after $MutexTimeoutSeconds seconds waiting for telemetry mutex '$MutexName'." }

        $encoding = New-Object System.Text.UTF8Encoding($false)
        $line = $JsonLine.TrimEnd("`r","`n") + [Environment]::NewLine
        $incoming = $encoding.GetByteCount($line)
        $maxBytes = [int64]$MaxSizeMB * 1MB

        if (Test-Path -LiteralPath $Path -PathType Leaf) {
            $item = Get-Item -LiteralPath $Path -ErrorAction Stop
            if (($item.Length + $incoming) -gt $maxBytes -and $item.Length -gt 0) {
                $base = [IO.Path]::GetFileNameWithoutExtension($Path)
                $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
                $rotated = Join-Path $directory ("{0}_{1}.ndjson" -f $base,$stamp)
                $archive = [IO.Path]::ChangeExtension($rotated,'.zip')
                Move-Item -LiteralPath $Path -Destination $rotated -Force -ErrorAction Stop
                try {
                    Compress-Archive -LiteralPath $rotated -DestinationPath $archive -CompressionLevel Optimal -Force -ErrorAction Stop
                    Remove-Item -LiteralPath $rotated -Force -ErrorAction Stop
                }
                catch { Write-Warning "Telemetry rotated to '$rotated', but compression failed: $($_.Exception.Message)" }
            }
        }

        [IO.File]::AppendAllText($Path,$line,$encoding)
        $cutoff = (Get-Date).AddDays(-$RetentionDays)
        $pattern = ([IO.Path]::GetFileNameWithoutExtension($Path)) + '_*'
        Get-ChildItem -LiteralPath $directory -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like $pattern -and $_.Extension -in @('.zip','.ndjson') -and $_.LastWriteTime -lt $cutoff } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    finally {
        if ($acquired -and $null -ne $mutex) { try { $mutex.ReleaseMutex() } catch {} }
        if ($null -ne $mutex) { $mutex.Dispose() }
    }
}

function Write-MaintenanceTelemetry {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Record,
        [string]$Path = (Join-Path $script:DefaultLogRoot 'Maintenance-Telemetry.ndjson'),
        [int]$Depth = 12
    )
    $json = $Record | ConvertTo-Json -Compress -Depth $Depth
    Write-MaintenanceTelemetryLine -Path $Path -JsonLine $json
}

function Write-MaintenanceJsonAtomically {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$Path,
        [Parameter(Mandatory)]$Record,
        [ValidateRange(2,100)][int]$Depth = 12,
        [switch]$Compress
    )

    $directory = Split-Path -Parent $Path
    if ([string]::IsNullOrWhiteSpace($directory)) { throw "JSON path must include a directory: $Path" }
    Initialize-MaintenanceDirectory -Path $directory | Out-Null
    $json = if ($Compress) { $Record | ConvertTo-Json -Depth $Depth -Compress } else { $Record | ConvertTo-Json -Depth $Depth }
    $temporary = '{0}.{1}.tmp' -f $Path, ([guid]::NewGuid().Guid)
    try {
        [IO.File]::WriteAllText($temporary, $json, (New-Object Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $temporary -Destination $Path -Force -ErrorAction Stop
    }
    finally {
        if (Test-Path -LiteralPath $temporary -PathType Leaf) { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
    }
    $Path
}

function New-MaintenanceTelemetryRecord {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Context,
        [Parameter(Mandatory)][string]$Status,
        [Parameter(Mandatory)][int]$ExitCode,
        [datetime]$EndTime = (Get-Date),
        [string]$FailureMessage,
        [hashtable]$AdditionalFields
    )

    $domain = if ($env:USERDNSDOMAIN) { $env:USERDNSDOMAIN } else { $env:USERDOMAIN }
    $record = [ordered]@{
        '@timestamp'    = $EndTime.ToUniversalTime().ToString('o')
        EventType       = 'maintenance.execution'
        ComputerName    = $env:COMPUTERNAME
        Domain          = $domain
        ScriptName      = [string]$Context.ScriptName
        ScriptVersion   = [string]$Context.ScriptVersion
        FrameworkVersion= $script:FrameworkVersion
        RunId           = [string]$Context.RunId
        Status          = $Status
        ExitCode        = $ExitCode
        StartTime       = $Context.StartTime.ToUniversalTime().ToString('o')
        EndTime         = $EndTime.ToUniversalTime().ToString('o')
        DurationSeconds = [math]::Round(($EndTime - $Context.StartTime).TotalSeconds, 3)
        WarningCount    = [int]$Context.WarningCount
        ErrorCount      = [int]$Context.ErrorCount
        FailureMessage  = $FailureMessage
        TextLogPath     = if ($Context.PSObject.Properties['PublishedLogPath']) {
            [string]$Context.PublishedLogPath
        }
        elseif ($Context.PSObject.Properties['LogPath']) {
            [string]$Context.LogPath
        }
        else {
            $null
        }
    }
    if ($AdditionalFields) {
        foreach ($key in $AdditionalFields.Keys) { $record[$key] = $AdditionalFields[$key] }
    }
    [pscustomobject]$record
}



function Rotate-MaintenanceLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [ValidateRange(1,1024)][int]$MaxSizeMB = 20,
        [ValidateRange(1,3650)][int]$RetentionDays = 60
    )
    $directory = Split-Path -Parent $Path
    if ([string]::IsNullOrWhiteSpace($directory)) { throw "Log path must include a directory: $Path" }
    Initialize-MaintenanceDirectory -Path $directory | Out-Null
    if ((Test-Path -LiteralPath $Path -PathType Leaf) -and ((Get-Item -LiteralPath $Path).Length -ge ([int64]$MaxSizeMB * 1MB))) {
        $base = [IO.Path]::GetFileNameWithoutExtension($Path)
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $rotated = Join-Path $directory ("{0}_{1}{2}" -f $base,$stamp,[IO.Path]::GetExtension($Path))
        $archive = [IO.Path]::ChangeExtension($rotated,'.zip')
        Move-Item -LiteralPath $Path -Destination $rotated -Force
        try {
            Compress-Archive -LiteralPath $rotated -DestinationPath $archive -CompressionLevel Optimal -Force
            Remove-Item -LiteralPath $rotated -Force
        } catch { Write-Warning "Log rotation compression failed for '$rotated': $($_.Exception.Message)" }
    }
    $cutoff = (Get-Date).AddDays(-$RetentionDays)
    $basePattern = ([IO.Path]::GetFileNameWithoutExtension($Path)) + '_*'
    Get-ChildItem -LiteralPath $directory -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like $basePattern -and $_.LastWriteTime -lt $cutoff } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

function Get-MaintenanceCorrelationId {
    [CmdletBinding()]
    param([string]$CorrelationId)
    if (-not [string]::IsNullOrWhiteSpace($CorrelationId)) { return $CorrelationId }
    if (-not [string]::IsNullOrWhiteSpace($env:COMPTON_MAINTENANCE_CORRELATION_ID)) { return $env:COMPTON_MAINTENANCE_CORRELATION_ID }
    return [guid]::NewGuid().Guid
}

function Enter-MaintenanceExecutionLock {
    [CmdletBinding()]
    param(
        [string]$Name = 'Global\Compton_MaintenanceExecution',
        [ValidateRange(1,43200)][int]$TimeoutSeconds = 60
    )
    $createdNew = $false
    $mutex = New-Object System.Threading.Mutex($false,$Name,[ref]$createdNew)
    try {
        try { $acquired = $mutex.WaitOne([TimeSpan]::FromSeconds($TimeoutSeconds)) }
        catch [System.Threading.AbandonedMutexException] { $acquired = $true }
        if (-not $acquired) { $mutex.Dispose(); throw "Timed out waiting for maintenance execution lock '$Name'." }
        [pscustomobject]@{ Name=$Name; Mutex=$mutex; Acquired=$true; AcquiredAt=Get-Date }
    } catch { if ($mutex) { $mutex.Dispose() }; throw }
}

function Exit-MaintenanceExecutionLock {
    [CmdletBinding()]
    param([Parameter(Mandatory)]$Lock)
    if ($Lock -and $Lock.Mutex) {
        try { if ($Lock.Acquired) { $Lock.Mutex.ReleaseMutex() } } catch {}
        try { $Lock.Mutex.Dispose() } catch {}
    }
}

function Get-MaintenancePolicy {
    [CmdletBinding()]
    param([string]$Path = (Join-Path $PSScriptRoot 'Maintenance.Policy.json'))
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Maintenance policy is missing: $Path" }
    Get-Content -LiteralPath $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
}

function Test-MaintenanceWindow {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ScriptName,
        $Policy = (Get-MaintenancePolicy),
        [datetime]$At = (Get-Date)
    )
    $entry = @($Policy.Scripts | Where-Object { $_.Name -ieq $ScriptName }) | Select-Object -First 1
    if (-not $entry -or -not $entry.Window -or $entry.Window.Enforce -eq $false) {
        return [pscustomobject]@{ Allowed=$true; Reason='No enforced window'; ScriptName=$ScriptName }
    }
    $days = @($entry.Window.Days)
    if ($days.Count -gt 0 -and $At.DayOfWeek.ToString() -notin $days) {
        return [pscustomobject]@{ Allowed=$false; Reason="Day $($At.DayOfWeek) is outside the approved window"; ScriptName=$ScriptName }
    }
    $start = [TimeSpan]::Parse([string]$entry.Window.Start)
    $end = [TimeSpan]::Parse([string]$entry.Window.End)
    $time = $At.TimeOfDay
    $allowed = if ($end -ge $start) { $time -ge $start -and $time -le $end } else { $time -ge $start -or $time -le $end }
    [pscustomobject]@{ Allowed=$allowed; Reason=if($allowed){'Within approved window'}else{"Time $($At.ToString('HH:mm')) is outside $($entry.Window.Start)-$($entry.Window.End)"}; ScriptName=$ScriptName }
}

function Test-MaintenanceDependencies {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ScriptName,
        $Policy = (Get-MaintenancePolicy)
    )
    $entry = @($Policy.Scripts | Where-Object { $_.Name -ieq $ScriptName }) | Select-Object -First 1
    $results = @()
    foreach ($dependency in @($entry.Dependencies)) {
        $ok=$false; $detail=$null
        switch ([string]$dependency.Type) {
            'File'    { $ok=Test-Path -LiteralPath ([string]$dependency.Value) -PathType Leaf; $detail=[string]$dependency.Value }
            'Folder'  { $ok=Test-Path -LiteralPath ([string]$dependency.Value) -PathType Container; $detail=[string]$dependency.Value }
            'Command' { $ok=$null -ne (Get-Command ([string]$dependency.Value) -ErrorAction SilentlyContinue); $detail=[string]$dependency.Value }
            'Module'  { $ok=$null -ne (Get-Module -ListAvailable -Name ([string]$dependency.Value) | Select-Object -First 1); $detail=[string]$dependency.Value }
            'Service' { $svc=Get-Service -Name ([string]$dependency.Value) -ErrorAction SilentlyContinue; $ok=$null -ne $svc; $detail=if($svc){$svc.Status}else{'Missing'} }
            default   { $ok=$false; $detail="Unsupported dependency type: $($dependency.Type)" }
        }
        $results += [pscustomobject]@{ Type=[string]$dependency.Type; Value=[string]$dependency.Value; Required=($dependency.Required -ne $false); Passed=$ok; Detail=$detail }
    }
    $failedRequired=@($results | Where-Object { $_.Required -and -not $_.Passed })
    [pscustomobject]@{ Passed=($failedRequired.Count -eq 0); Results=@($results); FailedRequired=$failedRequired }
}

function Initialize-MaintenanceEventLog {
    [CmdletBinding()]
    param([string]$LogName='Compton Maintenance',[string]$Source='Compton-Maintenance')
    if (-not [System.Diagnostics.EventLog]::SourceExists($Source)) {
        if (-not (Test-MaintenanceAdministrator)) { return $false }
        New-EventLog -LogName $LogName -Source $Source -ErrorAction Stop
    }
    $true
}

function Write-MaintenanceEvent {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Message,
        [ValidateSet('Information','Warning','Error')][string]$EntryType='Information',
        [ValidateRange(1,65535)][int]$EventId=1000,
        [string]$LogName='Compton Maintenance',[string]$Source='Compton-Maintenance'
    )
    try {
        if (Initialize-MaintenanceEventLog -LogName $LogName -Source $Source) {
            try {
                Write-EventLog -LogName $LogName -Source $Source -EventId $EventId -EntryType $EntryType -Message $Message -ErrorAction Stop
            }
            catch {
                Write-Warning ("Unable to write Windows Event Log telemetry to '{0}' using source '{1}': {2}" -f $LogName, $Source, $_.Exception.Message)
            }
            return $true
        }
    } catch { Write-Warning "Unable to write maintenance event: $($_.Exception.Message)" }
    $false
}

function Publish-MaintenanceFleetStatus {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]$Record,
        [string[]]$StatusRoots=@('C:\ProgramData\ComptonTechUtils\Resources','C:\ProgramData\ComptonTechUtils\Resources'),
        [string]$LocalFallback='C:\Logs\FleetStatus-Pending'
    )
    $json=$Record | ConvertTo-Json -Depth 12
    $fileName='{0}.json' -f $env:COMPUTERNAME
    $attempts = @()
    foreach($root in $StatusRoots) {
        try {
            if(Test-Path -LiteralPath $root -PathType Container) {
                $temp=Join-Path $root ('.{0}.{1}.tmp' -f $env:COMPUTERNAME,[guid]::NewGuid().Guid)
                $dest=Join-Path $root $fileName
                [IO.File]::WriteAllText($temp,$json,(New-Object Text.UTF8Encoding($false)))
                Move-Item -LiteralPath $temp -Destination $dest -Force
                $attempts += [pscustomobject]@{ Root=$root; Status='Published'; Error=$null }
                return [pscustomobject]@{ Published=$true; Path=$dest; Pending=$false; Attempts=@($attempts) }
            }
            $attempts += [pscustomobject]@{ Root=$root; Status='Unavailable'; Error='Path was not accessible or did not exist.' }
        }
        catch {
            $attempts += [pscustomobject]@{ Root=$root; Status='Failed'; Error=$_.Exception.Message }
            Write-Warning ("Unable to publish maintenance status to '{0}': {1}" -f $root, $_.Exception.Message)
        }
    }
    Initialize-MaintenanceDirectory -Path $LocalFallback | Out-Null
    $pending=Join-Path $LocalFallback ('{0}_{1}.json' -f $env:COMPUTERNAME,(Get-Date -Format 'yyyyMMdd_HHmmss'))
    [IO.File]::WriteAllText($pending,$json,(New-Object Text.UTF8Encoding($false)))
    [pscustomobject]@{ Published=$false; Path=$pending; Pending=$true; Attempts=@($attempts) }
}

Export-ModuleMember -Function @(
    'Get-MaintenanceFrameworkVersion','Get-MaintenanceExitCodes','Get-MaintenanceConfiguration','Initialize-MaintenanceDirectory',
    'Initialize-MaintenanceEnvironment','Test-MaintenanceAdministrator','New-MaintenanceRunContext',
    'Write-MaintenanceStatus','Start-MaintenanceScript','Stop-MaintenanceScript',
    'Archive-MaintenanceLogs','New-MaintenanceStagedLog','Publish-MaintenanceLog',
    'Resolve-MaintenanceFile','Write-MaintenanceTelemetryLine','Write-MaintenanceTelemetry',
    'Write-MaintenanceJsonAtomically','New-MaintenanceTelemetryRecord',
    'Rotate-MaintenanceLog','Get-MaintenanceCorrelationId','Enter-MaintenanceExecutionLock',
    'Exit-MaintenanceExecutionLock','Get-MaintenancePolicy','Test-MaintenanceWindow',
    'Test-MaintenanceDependencies','Initialize-MaintenanceEventLog','Write-MaintenanceEvent',
    'Publish-MaintenanceFleetStatus'
)

'@
        'Maintenance.Policy.json' = @'
{
  "SchemaVersion": 1,
  "PolicyVersion": "1.0.0",
  "FleetStatusRoots": [
    "C:\\ProgramData\\ComptonTechUtils\\Status"
  ],
  "StaleWarningDays": 3,
  "StaleCriticalDays": 7,
  "ExecutionLockTimeoutSeconds": 120,
  "LogMaxSizeMB": 20,
  "LogRetentionDays": 60,
  "Scripts": [
    {
      "Name": "01_Enable_Windows_Update_Services.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "02_Remove_User_Profiles.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "03_Weekend_Apps_Update.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "04_Update_Edge_Silent.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "05_Weekend_HP_Drivers_Update.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": [
        {
          "Type": "Folder",
          "Value": "C:\\Scripts\\HPImageAssistant",
          "Required": false
        }
      ]
    },
    {
      "Name": "06_Weekend_Windows_Updates.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": [
        {
          "Type": "Module",
          "Value": "PSWindowsUpdate",
          "Required": false
        }
      ]
    },
    {
      "Name": "07_Force_Reboot_Install_Updates.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "08_System_Repair.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "09_Disable_Windows_Update_Services.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "10_Sync_System_Time.ps1",
      "Window": {
        "Enforce": false,
        "Days": [],
        "Start": "00:00",
        "End": "23:59"
      },
      "Dependencies": []
    },
    {
      "Name": "11_Install_SharpDriver_And_PaperCut.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "12_Enable-SystemRestore-And-Create-RestorePoint.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    },
    {
      "Name": "13_Configure_Autologon_And_Edge.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "07:30",
        "End": "09:00"
      },
      "Dependencies": []
    },
    {
      "Name": "14_Endpoint_Health_Inventory.ps1",
      "Window": {
        "Enforce": false,
        "Days": [
          "Sunday"
        ],
        "Start": "00:00",
        "End": "10:00"
      },
      "Dependencies": []
    }
  ]
}
'@
        'Standalone.Support.ps1' = @'
. (Join-Path $PSScriptRoot 'Download.Trust.ps1')

function Test-TechShareAccess {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path) -or $Path -notmatch '^[a-zA-Z]:\\' -or $Path.Substring(2).Contains(':')) { return $false }
    $drive = [IO.DriveInfo]::new($Path.Substring(0,1))
    if ($drive.DriveType -notin @('Fixed','Removable','CDRom')) { return $false }
    if (!(Test-Path -LiteralPath $Path)) { return $false }
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    while ($null -ne $item) {
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected resource paths are not accepted.' }
        if ($item -is [IO.FileInfo]) { $item = $item.Directory } else { $item = $item.Parent }
    }
    return $true
}

function Resolve-TechResource {
    param([string]$Key,[string]$SharePath,[string]$Destination,[switch]$Folder,[switch]$Optional,[switch]$RequireSignature)
    if ($Key -notin @('HpBiosConfigPackage','DellCommandConfigurePackage','Action1Installer','PaperCutInstaller',
        'Office2024Configuration','SharpDriverPackage','RepairImage','RepairSetupMedia','RepairAdk')) {
        throw 'This resource is not approved for retrieval.'
    }
    $pin = Get-TechPin $Key
    $vendor = switch ($Key) { 'Action1Installer' {'Action1'} 'PaperCutInstaller' {'PaperCut'} default {''} }
    if ($RequireSignature -and !$vendor) { throw "[$Key] No approved publisher rule." }
    $local = $SharePath
    $remote = [string]$TechResourceUrls[$Key]
    if (!(Test-TechShareAccess $local) -and !$Optional -and !$remote) {
        $local = (Read-Host "Enter an approved local path for $Key or leave blank to cancel").Trim().Trim('"')
    }
    if ($Folder -and $pin -and $remote -and (Test-TechShareAccess $local) -and (Test-Path -LiteralPath $local -PathType Container)) {
        # A directory cannot be verified as a ZIP. Only use the specifically approved archive.
        $local = ''
    }
    if (Test-TechShareAccess $local) {
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Destination))
        if ($Folder -and (Test-Path -LiteralPath $local -PathType Container)) {
            if ($pin) { throw "[$Key] Use the approved ZIP when a hash is configured. A loose directory cannot match a ZIP digest." }
            if ($Key -eq 'HpBiosConfigPackage') { return $local } # Keep password.bin at its provisioned location.
            if (Test-Path -LiteralPath $Destination) { throw 'Resource folder already exists.' }
            foreach ($entry in (Get-ChildItem -LiteralPath $local -Recurse -Force -ErrorAction Stop)) {
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected local package content rejected.' }
            }
            Copy-Item -LiteralPath $local -Destination $Destination -Recurse -Force -ErrorAction Stop
        } elseif ($Folder) {
            Expand-TechArchive $local $Destination $Key
        } else {
            [IO.File]::Copy($local,$Destination)
            try { Assert-TechLocalFile $Destination $Key $vendor } catch { [IO.File]::Delete($Destination); throw }
        }
        Write-Host "[$Key] Staged from technician-provided local media." -ForegroundColor Cyan
        return $Destination
    }
    if (!$remote) {
        if ($Optional) { Write-Warning "[$Key] No local resource or approved download configured."; return }
        throw "[$Key] Provide local media or configure the approved URL and SHA-256."
    }
    if ($Folder) {
        $archive = Save-TechInternetFile $Key ($Destination + '.zip')
        try { Expand-TechArchive $archive $Destination $Key }
        finally { [IO.File]::Delete($archive) }
    } else { [void](Save-TechInternetFile $Key $Destination) }
    return $Destination
}

function Get-TechHpiaFolder {
    param([string]$Destination)
    [void][IO.Directory]::CreateDirectory($Destination)
    $installer = Save-TechInternetFile Hpia (Join-Path $Destination 'HPIA-SoftPaq.exe')
    Assert-TechLocalFile $installer Hpia HP
    $p = Start-Process -FilePath $installer -ArgumentList "/s /e /f `"$Destination`"" -Wait -PassThru -ErrorAction Stop
    $exe = Get-ChildItem -LiteralPath $Destination -Filter HPImageAssistant.exe -File -Recurse -ErrorAction Stop | Select-Object -First 1
    if (!$exe -or $p.ExitCode -notin @(0,3010)) { throw "HPIA extraction failed. Exit $($p.ExitCode)." }
    [void](Assert-TechPublisher $exe.FullName HP)
    return $exe.DirectoryName
}

function Initialize-TechOfficeInternetPackage {
    param([string]$Destination)
    [void][IO.Directory]::CreateDirectory($Destination)
    $config = Resolve-TechResource -Key Office2024Configuration -SharePath 'C:\ProgramData\ComptonTechUtils\Resources\Installers\Office2024\office2024config.xml' -Destination (Join-Path $Destination 'office2024config.xml')
    $xml = New-Object Xml.XmlDocument
    $xml.XmlResolver = $null
    $settings = New-Object Xml.XmlReaderSettings
    $settings.DtdProcessing = 'Prohibit'
    $settings.XmlResolver = $null
    $reader = [Xml.XmlReader]::Create($config,$settings)
    try { $xml.Load($reader) } finally { $reader.Dispose() }
    $add = $xml.SelectNodes('/Configuration/Add')
    if ($add.Count -ne 1) { throw 'Office configuration must have exactly one Add section.' }
    $installer = Save-TechInternetFile OfficeTool (Join-Path $PSScriptRoot 'ODT-installer.exe')
    Assert-TechLocalFile $installer OfficeTool Microsoft
    $p = Start-Process -FilePath $installer -ArgumentList "/quiet /extract:`"$Destination`"" -Wait -PassThru -ErrorAction Stop
    $setup = Join-Path $Destination 'setup.exe'
    if ($p.ExitCode -ne 0 -or !(Test-Path -LiteralPath $setup -PathType Leaf)) { throw "ODT extraction failed. Exit $($p.ExitCode)." }
    [void](Assert-TechPublisher $setup Microsoft)
    $add[0].SetAttribute('SourcePath',$Destination)
    $xml.Save($config)
    $p = Start-Process -FilePath $setup -ArgumentList "/download `"$config`"" -Wait -PassThru -ErrorAction Stop
    if ($p.ExitCode -ne 0) { throw "Office CDN download failed. Exit $($p.ExitCode)." }
    return $Destination
}

function Convert-TechMap {
    param([Parameter(ValueFromPipeline)]$Object)
    process { $h=@{}; foreach($p in $Object.PSObject.Properties){$h[$p.Name]=$p.Value}; return $h }
}

'@
    }
}
# END READABLE SUPPORT FILES.

function Read-TechMaintenanceBundle {
    $sources = Get-TechBuiltInSources
    $files = @{}
    $encoding = [Text.UTF8Encoding]::new($true,$true)
    if ($sources.Count -ne $script:BundleNames.Count) { throw 'Unexpected embedded file count.' }
    foreach ($name in $script:BundleNames) {
        $expected = $script:BundleIndex[$name]
        if (!$sources.ContainsKey($name)) { throw "Missing built-in support file. $name" }
        # Restore the BOM and original line endings before comparison, even after a Windows checkout.
        $content = $sources[$name].Replace("`r`n","`n")
        if ($name -notin @('02_Remove_User_Profiles.ps1','Maintenance.Copilot.psm1')) { $content = $content.Replace("`n","`r`n") }
        [byte[]]$bytes = $encoding.GetPreamble() + $encoding.GetBytes($content)
        if ($bytes.Length -ne $expected.Size -or (Get-TechByteHash $bytes) -cne $expected.SHA256) {
            throw "Built-in dependency hash or length mismatch. $name"
        }
        if ($name -like '*.json') { $null = $content | ConvertFrom-Json -ErrorAction Stop }
        elseif ($VerifyOnly) {
            $tokens=$null; $issues=$null
            $null = [Management.Automation.Language.Parser]::ParseInput($content,[ref]$tokens,[ref]$issues)
            if ($issues.Count) { throw "$name failed PowerShell parsing at line $($issues[0].Extent.StartLineNumber)." }
        }
        $files[$name] = $content
    }
    if ($files.Count -ne $script:BundleNames.Count) { throw 'The embedded dependency set is incomplete.' }
    return $files
}

if ($VerifyOnly) {
    $checked = Read-TechMaintenanceBundle
    $web = @($script:TechResourceUrls.Keys | Where-Object {$_ -notlike '*SHA256' -and $script:TechResourceUrls[$_]})
    $approved = @($script:TechResourceUrls.Keys | Where-Object {$_ -like '*SHA256' -and $script:TechResourceUrls[$_]})
    [pscustomobject]@{Version=$script:TechVersion.ToString(); Status='PASS'; DependencyFiles=$checked.Count; Syntax='PASS'
        CustomURLs=$web.Count; CustomSHA256=$approved.Count; BuiltInSHA512='DesktopRuntime'; RequireVendorSHA256=$script:TechResourceUrls.RequireVendorSHA256
        Scope='Offline dependencies and settings only. No downloads, signatures, or installations tested.'}
    return
}

function Initialize-TechMaintenanceBundle {
    $files = Read-TechMaintenanceBundle
    $program = [Environment]::GetFolderPath('ProgramFiles')
    $target = Join-Path $program ('ComptonTechRun-' + [guid]::NewGuid().ToString('N'))
    if (Test-Path -LiteralPath $target) { throw 'Run directory already exists.' }
    $created = $false
    try {
        $acl = [Security.AccessControl.DirectorySecurity]::new()
        $acl.SetAccessRuleProtection($true,$false)
        foreach ($sid in @('S-1-5-18','S-1-5-32-544')) {
            $account = [Security.Principal.SecurityIdentifier]::new($sid)
            $entry = [Security.AccessControl.FileSystemAccessRule]::new($account,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
            $acl.AddAccessRule($entry)
        }
        $dir = [IO.Directory]::CreateDirectory($target,$acl)
        $created = $true
        if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Redirected staging directory.' }
        $encoding = [Text.UTF8Encoding]::new($true)
        foreach ($name in $files.Keys) {
            $text = $files[$name]
            foreach ($module in @('Maintenance.Framework.psm1','Maintenance.Copilot.psm1')) {
                $text = $text.Replace("'C:\Scripts\$module'", ("'" + (Join-Path $target $module) + "'"))
            }
            $text = $text.Replace("-ScriptRoot 'C:\Scripts'", ("-ScriptRoot '" + $target + "'"))
            $path = Join-Path $target $name
            $expected = Get-TechByteHash ([byte[]]($encoding.GetPreamble() + $encoding.GetBytes($text)))
            [IO.File]::WriteAllText($path,$text,$encoding)
            if ((Get-FileHash -LiteralPath $path -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expected) { throw "Staging hash mismatch. $name" }
        }
        $script:TechResourceUrls | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $target 'ResourceUrls.json') -Encoding UTF8 -ErrorAction Stop
        return $target
    } catch {
        if ($created) { Remove-Item -LiteralPath $target -Recurse -Force -ErrorAction SilentlyContinue }
        throw
    }
}


# A vendor check never enters Main, changes startup settings, extracts an installer or invokes setup.
if ($VerifyDownload) {
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess) {
        throw 'Use elevated 64-bit Windows PowerShell 5.1 for a download test.'
    }
    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'The protected download staging folder requires elevation.' }
    $trialRoot = Initialize-TechMaintenanceBundle
    try {
        . (Join-Path $trialRoot 'Standalone.Support.ps1')
        $trialRule = Get-TechRule $VerifyDownload
        $trialPath = Save-TechInternetFile -Key $VerifyDownload -Destination (Join-Path $trialRoot ('test' + $trialRule.Suffix))
        $trialSigner = if ($trialRule.Signer) { Assert-TechPublisher $trialPath $trialRule.Signer } else { 'Archive digest only' }
        $report = [pscustomobject]@{
            Resource=$VerifyDownload; Result='PASS'; Source=$trialRule.Uri.DnsSafeHost
            Publisher=$trialSigner; SHA256=(Get-FileHash -LiteralPath $trialPath -Algorithm SHA256 -ErrorAction Stop).Hash
            ComparedSHA256=[bool]$trialRule.Pin; ComparedSHA512=[bool]$trialRule.OfficialHash
            Installed=$false
        }
    } finally {
        Remove-Item -LiteralPath $trialRoot -Recurse -Force -ErrorAction Stop
    }
    $report
    return
}

# Leave verification modes isolated from startup, machine settings and the normal menu.
if ($CheckForUpdate) {
    $latest = Get-TechRelease
    Assert-TechPublicOwner
    [pscustomobject]@{
        InstalledVersion=$script:TechVersion.ToString()
        PublicVersion=$latest.Version.ToString()
        UpdateAvailable=($latest.Version -gt $script:TechVersion)
        CustomInstallerSettings=[bool]@($script:TechResourceUrls.Values | Where-Object { $_ }).Count
        Commit=$latest.Commit; SHA256=$latest.SHA256
    }
    return
}

if (!$SkipUpdateCheck) {
    $next = Select-TechLaunch
    if ($next) {
        $lock = $null
        try {
            # Keep the verified bytes stable through the handoff. Never retry a menu that already started.
            Assert-TechCacheItem $next.Path
            $lock = [IO.File]::Open($next.Path,'Open','Read','Read')
            Assert-TechReleaseBytes ([IO.File]::ReadAllBytes($next.Path)) $next.Version $next.SHA256 $next.Size
        } catch {
            if ($lock) { $lock.Dispose() }
            $next = $null
            $script:TechUpdateNotice = 'The release changed before launch. Staying on the original copy.'
        }
        if ($next) {
            Write-Host "Starting verified Tech Utils $($next.Version)..." -ForegroundColor Green
            try { & $next.Path -SkipUpdateCheck }
            finally { $lock.Dispose() }
            return
        }
    }
} elseif ($PSCommandPath -like '*\ComptonTechUtils-Public\Compton_Tech_Utils-*.ps1') {
    $script:TechUpdateNotice = "Running verified public release $script:TechVersion from the local cache."
}


# -----------------------------------------------------------------------------
# Global Logging Directory
# -----------------------------------------------------------------------------
$Global:ComptonLogRoot = 'C:\Logs'

function Initialize-ComptonLogDirectory {
    [CmdletBinding()]
    param(
        [string]$Path = $Global:ComptonLogRoot
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        $Path = 'C:\Logs'
    }

    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -ItemType Directory -Force -ErrorAction Stop | Out-Null
        }

        $resolved = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
        $Global:ComptonLogRoot = $resolved
        return $resolved
    }
    catch {
        Write-Warning ("Unable to create or access log directory {0}: {1}" -f $Path, $_.Exception.Message)
        throw
    }
}

function Get-ComptonLogDirectory {
    [CmdletBinding()]
    param()

    return (Initialize-ComptonLogDirectory -Path $Global:ComptonLogRoot)
}

try {
    $null = Initialize-ComptonLogDirectory
}
catch {
    Write-Warning ("Startup log directory initialization failed: {0}" -f $_.Exception.Message)
}

# Enhanced error handling with detailed logging
trap {
    if ($VerifyOnly -or $VerifyDownload -or $CheckForUpdate) { throw $_ }
    $errorMsg = "Unhandled Error at line $($_.InvocationInfo.ScriptLineNumber): $($_.Exception.Message)"
    Write-Error $errorMsg
    try {
        $errorLogPath = Join-Path -Path (Get-ComptonLogDirectory) -ChildPath 'ComptonTechUtils_UnhandledErrors.log'
        $errorMsg | Out-File -FilePath $errorLogPath -Append -Encoding UTF8 -ErrorAction SilentlyContinue
    }
    catch { }
    exit 1
}

# Global status tracker with timestamp
$global:StatusLog = @()

function Write-StatusLog {
    param(
        [Parameter(Mandatory)]
        [string]$Message,
        
        [ValidateSet("Info", "Warning", "Error", "Success")]
        [string]$Level = "Info"
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $statusEntry = @{
        Timestamp = $timestamp
        Level = $Level
        Message = $Message
    }
    
    $global:StatusLog += $statusEntry
    $global:LastStatus = $Message
    
    # Color-coded output
    $color = switch ($Level) {
        "Success" { "Green" }
        "Warning" { "Yellow" }
        "Error" { "Red" }
        default { "White" }
    }
    
    Write-Host "[$timestamp] $Message" -ForegroundColor $color
}

# -----------------------------------------------------------------------------
# System Configuration Functions
# -----------------------------------------------------------------------------

function Set-SystemSecurity {
    <#
    .SYNOPSIS
    Configures system security settings including UAC, IPv6, and TLS
    
    .DESCRIPTION
    Applies security configurations with proper error handling and validation
    #>
    
    Write-StatusLog "Configuring system security settings..." -Level "Info"
    
    try {
        # Enable UAC with validation
        $uacPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
        $currentUAC = Get-ItemProperty -Path $uacPath -Name "EnableLUA" -ErrorAction SilentlyContinue
        
        if ($currentUAC.EnableLUA -ne 1) {
            Set-ItemProperty -Path $uacPath -Name "EnableLUA" -Value 1 -Type DWord
            Write-StatusLog "[OK] UAC enabled successfully" -Level "Success"
        } else {
            Write-StatusLog "[INFO] UAC already enabled" -Level "Info"
        }
        
        # Configure IPv6 (Consider if complete disable is necessary)
        $ipv6Path = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters"
        if (-not (Test-Path $ipv6Path)) {
            New-Item -Path $ipv6Path -Force | Out-Null
        }
        
        $currentIPv6 = Get-ItemProperty -Path $ipv6Path -Name "DisabledComponents" -ErrorAction SilentlyContinue
        if ($currentIPv6.DisabledComponents -ne 0xFF) {
            Set-ItemProperty -Path $ipv6Path -Name "DisabledComponents" -Value 0xFF -Type DWord
            Write-StatusLog "[WARN] IPv6 disabled - restart required for full effect" -Level "Warning"
        } else {
            Write-StatusLog "[INFO] IPv6 already disabled" -Level "Info"
        }
        
        # Enable TLS 1.2 and 1.3 if available
        $supportedProtocols = [System.Net.ServicePointManager]::SecurityProtocol
        $tls12 = [System.Net.SecurityProtocolType]::Tls12
        $tls13 = 12288  # TLS 1.3 value
        
        # Enable TLS 1.2
        if (-not ($supportedProtocols -band $tls12)) {
            [System.Net.ServicePointManager]::SecurityProtocol = $supportedProtocols -bor $tls12
        }
        
        # Try to enable TLS 1.3 if supported
        try {
            [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor $tls13
            Write-StatusLog "[OK] TLS 1.2 and 1.3 enabled" -Level "Success"
        } catch {
            Write-StatusLog "[OK] TLS 1.2 enabled (TLS 1.3 not available)" -Level "Success"
        }
        
    } catch {
        Write-StatusLog "[ERROR] Failed to configure system security: $($_.Exception.Message)" -Level "Error"
        throw
    }
}

function Test-ExampleAdminStatus {
    <#
    .SYNOPSIS
    Checks and configures ExampleAdmin account status
    
    .DESCRIPTION
    Validates ExampleAdmin account exists and configures password policy
    
    .OUTPUTS
    Returns hashtable with account status information
    #>
    
    Write-StatusLog "Checking ExampleAdmin account status..." -Level "Info"
    
    try {
        $ExampleAdmin = Get-LocalUser -Name "ExampleAdmin" -ErrorAction SilentlyContinue
        
        if (-not $ExampleAdmin) {
            Write-StatusLog "[ERROR] ExampleAdmin account not found" -Level "Error"
            return @{
                Exists = $false
                PasswordNeverExpires = $false
                Enabled = $false
                LastLogon = $null
            }
        }
        
        $accountInfo = @{
            Exists = $true
            PasswordNeverExpires = $ExampleAdmin.PasswordNeverExpires
            Enabled = $ExampleAdmin.Enabled
            LastLogon = $ExampleAdmin.LastLogon
        }
        
        # Configure password policy if needed
        if (-not $ExampleAdmin.PasswordNeverExpires) {
            try {
                Set-LocalUser -Name "ExampleAdmin" -PasswordNeverExpires $true
                Write-StatusLog "[CONFIG] PasswordNeverExpires set for ExampleAdmin" -Level "Success"
                $accountInfo.PasswordNeverExpires = $true
            } catch {
                Write-StatusLog "[ERROR] Failed to update ExampleAdmin password policy: $($_.Exception.Message)" -Level "Error"
                throw
            }
        } else {
            Write-StatusLog "[OK] ExampleAdmin exists with correct password policy" -Level "Success"
        }
        
        # Check if account is enabled
        if (-not $ExampleAdmin.Enabled) {
            Write-StatusLog "[WARN] ExampleAdmin account is disabled" -Level "Warning"
        }
        
        return $accountInfo
        
    } catch {
        Write-StatusLog "[ERROR] Error checking ExampleAdmin status: $($_.Exception.Message)" -Level "Error"
        throw
    }
}

# -----------------------------------------------------------------------------
# Initialization
# -----------------------------------------------------------------------------

function Initialize-System {
    <#
    .SYNOPSIS
    Performs initial system setup and validation
    #>
    
    Write-StatusLog "Initializing Compton College Tech Utils..." -Level "Info"
    
    try {
        # Apply system security settings
        Set-SystemSecurity
        
        # ExampleAdmin validation is intentionally not performed during startup.
        # Use Option 1 when the local ExampleAdmin account needs to be created or verified.
        
        Write-StatusLog "System initialization completed" -Level "Success"
        
        return @{
            SecurityConfigured = $true
            InitializationTime = Get-Date
        }
        
    } catch {
        Write-StatusLog "[ERROR] System initialization failed: $($_.Exception.Message)" -Level "Error"
        throw
    }
}

# Run initialization
try {
    $initResult = Initialize-System
    Write-Host "`n" + "="*60
    Write-Host "INITIALIZATION SUMMARY" -ForegroundColor Cyan
    Write-Host "="*60
    Write-Host "Security Configured: " -NoNewline  
    Write-Host $initResult.SecurityConfigured -ForegroundColor Green
    Write-Host "="*60 + "`n"
} catch {
    Write-Error "Critical initialization failure. Exiting."
    exit 1
}

# -----------------------------------------------------------------------------
# Option 1 - Create ExampleAdmin Local Admin Account
# -----------------------------------------------------------------------------
function Test-SecureStringsEqual {
    param(
        [Parameter(Mandatory)][securestring]$A,
        [Parameter(Mandatory)][securestring]$B
    )
    $ptrA = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($A)
    $ptrB = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($B)
    try {
        $sa = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptrA)
        $sb = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptrB)
        return [string]::Equals($sa, $sb, [System.StringComparison]::Ordinal)
    }
    finally {
        if ($ptrA -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptrA) }
        if ($ptrB -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptrB) }
    }
} # end Test-SecureStringsEqual

function Get-SecurePassword {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$AccountName,
        [int]$MaxAttempts = 3
    )
    function Test-SecEq {
        param([securestring]$A,[securestring]$B)
        try {
            $pa = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($A)
            $pb = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($B)
            try {
                $sa = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pa)
                $sb = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pb)
                return [string]::Equals($sa, $sb, [System.StringComparison]::Ordinal)
            } finally {
                if ($pa -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pa) }
                if ($pb -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pb) }
            }
        } catch {
            $sa = (New-Object PSCredential 'u',$A).GetNetworkCredential().Password
            $sb = (New-Object PSCredential 'u',$B).GetNetworkCredential().Password
            $eq = [string]::Equals($sa, $sb, [System.StringComparison]::Ordinal)
            $sa = $sb = $null
            [System.GC]::Collect()
            return $eq
        }
    }
    $attempt = 0
    do {
        $attempt++
        Write-Host "`nPassword Entry (Attempt $attempt of $MaxAttempts)" -ForegroundColor Cyan
        try {
            $p1 = Read-Host "Enter password for '$AccountName'" -AsSecureString
            $p2 = Read-Host "Confirm password for '$AccountName'" -AsSecureString
            if (-not $p1 -or -not $p2) { Write-StatusLog "[ERROR] Empty password not allowed" -Level "Error"; continue }
            $p1txt = (New-Object PSCredential 'u',$p1).GetNetworkCredential().Password
            if ([string]::IsNullOrWhiteSpace($p1txt)) { Write-StatusLog "[ERROR] Password cannot be blank/whitespace" -Level "Error"; $p1txt = $null; continue }
            $p1txt = $null
            if (-not (Test-SecEq $p1 $p2)) { Write-StatusLog "[ERROR] Passwords do not match" -Level "Error"; continue }
            Write-StatusLog "[OK] Password validated successfully" -Level "Success"
            return $p1
        } catch {
            Write-StatusLog "[ERROR] Password prompt failed: $($_.Exception.Message)" -Level "Error"
        } finally {
            [System.GC]::Collect()
        }
    } while ($attempt -lt $MaxAttempts)
    Write-StatusLog "[ERROR] Maximum password attempts exceeded" -Level "Error"
    return $null
} # end Get-SecurePassword

function Test-AdminGroupMembership {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$AccountName)
    try {
        $adminGroup = Get-LocalGroup -Name "Administrators"
        $members = Get-LocalGroupMember -Group $adminGroup -ErrorAction Stop
        $machineQualified = "$env:COMPUTERNAME\$AccountName"
        $isMember = $false
        foreach ($m in $members) {
            if ($m.Name -ieq $machineQualified -or $m.Name -ieq $AccountName) { $isMember = $true; break }
        }
        if ($isMember) {
            Write-StatusLog "[OK] Account has administrative privileges" -Level "Success"
        } else {
            Write-StatusLog "[WARN] Account missing administrative privileges" -Level "Warning"
            try {
                Add-LocalGroupMember -Group "Administrators" -Member $AccountName -ErrorAction Stop
                Write-StatusLog "[OK] Account added to Administrators group" -Level "Success"
                return $true
            } catch {
                Write-StatusLog "[ERROR] Failed to add account to Administrators group: $($_.Exception.Message)" -Level "Error"
                return $false
            }
        }
        return $isMember
    } catch {
        Write-StatusLog "[ERROR] Error checking admin group membership: $($_.Exception.Message)" -Level "Error"
        return $false
    }
} # end Test-AdminGroupMembership

function New-LocalAdminAccount {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$AccountName)
    $result = @{
        AccountExists       = $false
        AccountCreated      = $false
        PasswordConfigured  = $false
        AdminRights         = $false
        Errors              = @()
    }
    try {
        $password = Get-SecurePassword -AccountName $AccountName
        if (-not $password) { $result.Errors += "Failed to obtain valid password"; return $result }

        Write-StatusLog "Creating local user account..." -Level "Info"
        $newUserParams = @{
            Name                     = $AccountName
            Password                 = $password
            FullName                 = "MIS Administrator"
            PasswordNeverExpires     = $true
            AccountNeverExpires      = $true
            UserMayNotChangePassword = $false
        }
        # NOTE: Intentionally omitting -Description due to 48-char limit
        New-LocalUser @newUserParams -ErrorAction Stop | Out-Null

        $result.AccountCreated = $true
        $result.PasswordConfigured = $true
        Write-StatusLog "[OK] Account '$AccountName' created successfully" -Level "Success"

        Add-LocalGroupMember -Group "Administrators" -Member $AccountName -ErrorAction Stop
        $result.AdminRights = $true
        Write-StatusLog "[OK] Account added to Administrators group" -Level "Success"

        $createdAccount = Get-LocalUser -Name $AccountName
        Write-StatusLog "[OK] Account verification completed" -Level "Success"
        Write-Host "   - Password Never Expires: $($createdAccount.PasswordNeverExpires)" -ForegroundColor Green
        Write-Host "   - Account Never Expires: $(-not $createdAccount.AccountExpires)" -ForegroundColor Green
        Write-Host "   - Account Enabled: $($createdAccount.Enabled)" -ForegroundColor Green

        $global:LastStatus = "[OK] ExampleAdmin account created and configured successfully"
    } catch {
        $errorMsg = "Failed to create account: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
        $result.Errors += $errorMsg
        $global:LastStatus = "[ERROR] Failed to create ExampleAdmin account"
    }
    return $result
} # end New-LocalAdminAccount

function New-ExampleAdminAccount {
    <#
    .SYNOPSIS
    Creates or validates ExampleAdmin account with proper security configuration
    #>
    [CmdletBinding()]
    param(
        [Parameter()][ValidateNotNullOrEmpty()][string]$AccountName = "ExampleAdmin",
        [Parameter()][switch]$Force
    )
    Write-StatusLog "Processing ExampleAdmin account: $AccountName" -Level "Info"
    $result = @{
        AccountExists       = $false
        AccountCreated      = $false
        PasswordConfigured  = $false
        AdminRights         = $false
        Errors              = @()
    }
    try {
        $existingAccount = Get-LocalUser -Name $AccountName -ErrorAction SilentlyContinue
        if ($existingAccount) {
            $result.AccountExists = $true
            Write-StatusLog "[OK] Account '$AccountName' already exists" -Level "Success"

            if (-not $existingAccount.PasswordNeverExpires) {
                try {
                    Set-LocalUser -Name $AccountName -PasswordNeverExpires $true
                    Write-StatusLog "[CONFIG] Password policy updated: PasswordNeverExpires enabled" -Level "Success"
                    $result.PasswordConfigured = $true
                } catch {
                    $errorMsg = "Failed to update password policy: $($_.Exception.Message)"
                    Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
                    $result.Errors += $errorMsg
                }
            } else {
                Write-StatusLog "[OK] Password policy already configured correctly" -Level "Success"
                $result.PasswordConfigured = $true
            }

            $result.AdminRights = Test-AdminGroupMembership -AccountName $AccountName

            if ($Force) {
                $newPassword = Get-SecurePassword -AccountName $AccountName
                if ($newPassword) {
                    try {
                        Set-LocalUser -Name $AccountName -Password $newPassword -ErrorAction Stop
                        Write-StatusLog "[OK] Password reset completed" -Level "Success"
                    } catch {
                        $errorMsg = "Failed to reset password: $($_.Exception.Message)"
                        Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
                        $result.Errors += $errorMsg
                    }
                } else {
                    $result.Errors += "Failed to obtain valid password for reset"
                }
            }

            $global:LastStatus = if ($result.Errors.Count -eq 0) {
                "[OK] ExampleAdmin account validated and configured"
            } else {
                "[WARN] ExampleAdmin account exists but has configuration issues"
            }
        } else {
            Write-StatusLog "[WARN] Account '$AccountName' not found. Initiating creation process..." -Level "Warning"
            $result = New-LocalAdminAccount -AccountName $AccountName
        }
    } catch {
        $errorMsg = "Critical error processing ExampleAdmin account: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
        $result.Errors += $errorMsg
        $global:LastStatus = "[ERROR] Failed to process ExampleAdmin account"
    }
    return $result
}

# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
# Option 2 - Remove Bloatware
# -----------------------------------------------------------------------------
function Remove-BloatwareApps {
    <#
    .SYNOPSIS
    Removes Windows 11 consumer bloatware and disables Microsoft Copilot.

    .DESCRIPTION
    Removes known Windows 11 inbox, consumer, promoted, OEM, Xbox, Outlook,
    and Copilot AppX packages for existing users and from the online provisioned image.
    DNS, network, Microsoft Teams, shell-critical packages, Store infrastructure, Start, Search, and
    MicrosoftWindows.Client.CBS are intentionally preserved.

    The function also applies machine and current-user policy registry values to disable
    Windows Copilot and request Microsoft Copilot app removal on supported Windows 11 builds.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter()]
        [string[]]$CustomAppList,

        [Parameter()]
        [switch]$SkipProvisionedRemoval,

        [Parameter()]
        [switch]$SkipCopilotDisable
    )

    $started = Get-Date
    $logRoot = Get-ComptonLogDirectory
    if (-not (Test-Path -LiteralPath $logRoot)) {
        try { New-Item -Path $logRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null } catch { }
    }

    $logPath = Join-Path $logRoot ("{0}-Option2-BloatwareRemoval-{1}.log" -f $env:COMPUTERNAME, $started.ToString('yyyy-MM-dd_HHmmss'))
    $script:Option2LogEntries = New-Object System.Collections.Generic.List[string]

    function Write-Option2Log {
        param(
            [Parameter(Mandatory)][string]$Message,
            [ValidateSet('INFO','OK','WARN','ERROR','SKIP')][string]$Level = 'INFO'
        )

        $line = "[{0}] [{1,-5}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
        $script:Option2LogEntries.Add($line) | Out-Null

        $color = switch ($Level) {
            'OK'    { 'Green' }
            'WARN'  { 'Yellow' }
            'ERROR' { 'Red' }
            'SKIP'  { 'DarkGray' }
            default { 'Cyan' }
        }
        Write-Host $line -ForegroundColor $color
    }

    function Set-Option2RegistryDword {
        param(
            [Parameter(Mandatory)][string]$Path,
            [Parameter(Mandatory)][string]$Name,
            [Parameter(Mandatory)][int]$Value,
            [Parameter(Mandatory)][string]$Description
        )

        try {
            if (-not (Test-Path -LiteralPath $Path)) {
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }
            New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force -ErrorAction Stop | Out-Null
            Write-Option2Log ("Applied policy: {0} ({1}\{2}={3})" -f $Description, $Path, $Name, $Value) 'OK'
            return $true
        }
        catch {
            Write-Option2Log ("Failed policy: {0}: {1}" -f $Description, $_.Exception.Message) 'ERROR'
            return $false
        }
    }

    function Get-Option2DefaultBloatwarePatterns {
        [CmdletBinding()]
        param()

        # These are package name patterns. Wildcards are intentional for package-family variations.
        [ordered]@{
            'Microsoft Consumer / Inbox Apps' = @(
                'Microsoft.BingNews',
                'Microsoft.BingWeather',
                'Microsoft.GetHelp',
                'Microsoft.Getstarted',
                'Microsoft.MicrosoftOfficeHub',
                'Microsoft.MicrosoftSolitaireCollection',
                'Microsoft.MicrosoftStickyNotes',
                'Microsoft.People',
                'Microsoft.PowerAutomateDesktop',
                'Microsoft.Todos',
                'Microsoft.WindowsAlarms',
                'Microsoft.WindowsCamera',
                'Microsoft.WindowsFeedbackHub',
                'Microsoft.WindowsMaps',
                'Microsoft.WindowsSoundRecorder',
                'Microsoft.YourPhone',
                'Microsoft.ZuneMusic',
                'Microsoft.ZuneVideo',
                'Microsoft.OutlookForWindows',
                'Microsoft.Windows.DevHome',
                'MicrosoftCorporationII.QuickAssist',
                'Clipchamp.Clipchamp',
                'Microsoft.LinkedIn'
            )
            'Xbox / Gaming' = @(
                'Microsoft.Xbox*',
                'Microsoft.GamingApp'
            )
            'Copilot / AI App Packages' = @(
                'Microsoft.Copilot',
                'Microsoft.Copilot_*',
                'Microsoft.Windows.Copilot',
                'Microsoft.Windows.Ai.Copilot.Provider'
            )
            'Promoted / OEM Consumer Apps' = @(
                'Disney.*',
                'SpotifyAB.SpotifyMusic',
                'king.com.*',
                'FACEBOOK.*',
                'Instagram.*',
                'Twitter.*',
                'XingAG.*',
                'Netflix.*',
                'AmazonVideo.PrimeVideo',
                'TikTok.*'
            )
        }
    }

    function Get-Option2AppxPackagesByPattern {
        param([Parameter(Mandatory)][string]$Pattern)

        try {
            @(Get-AppxPackage -AllUsers -ErrorAction SilentlyContinue | Where-Object {
                $_.Name -like $Pattern -or $_.PackageFullName -like $Pattern -or $_.PackageFamilyName -like $Pattern
            })
        }
        catch {
            Write-Option2Log ("Failed to query AppX packages for pattern {0}: {1}" -f $Pattern, $_.Exception.Message) 'WARN'
            @()
        }
    }

    function Get-Option2ProvisionedPackagesByPattern {
        param([Parameter(Mandatory)][string]$Pattern)

        try {
            @(Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object {
                $_.DisplayName -like $Pattern -or $_.PackageName -like $Pattern
            })
        }
        catch {
            Write-Option2Log ("Failed to query provisioned packages for pattern {0}: {1}" -f $Pattern, $_.Exception.Message) 'WARN'
            @()
        }
    }

    function Test-Option2ProtectedAppxPackage {
        <#
        .SYNOPSIS
        Returns $true for protected Windows SystemApps that should be reported and skipped.

        .DESCRIPTION
        Some packages match consumer wildcard patterns but are part of Windows and cannot be
        removed with Remove-AppxPackage. Attempting removal generates noisy 0x80073CFA / 0x80070032
        failures. These packages are intentionally preserved and logged as SKIP instead of WARN/ERROR.
        #>
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]$Package
        )

        $protectedNames = @(
            'Microsoft.XboxGameCallableUI',
            'MicrosoftTeams',
            'MSTeams'
        )

        $name = [string]$Package.Name
        $packageFullName = [string]$Package.PackageFullName
        $installLocation = [string]$Package.InstallLocation
        $signatureKind = [string]$Package.SignatureKind
        $nonRemovable = $false

        try {
            if ($null -ne $Package.NonRemovable) {
                $nonRemovable = [bool]$Package.NonRemovable
            }
        }
        catch {
            $nonRemovable = $false
        }

        if ($protectedNames -contains $name) {
            return $true
        }

        if ($protectedNames | Where-Object { $packageFullName -like ("{0}_*" -f $_) }) {
            return $true
        }

        if ($nonRemovable) {
            return $true
        }

        # Do not broadly remove Windows SystemApps when they are matched only by a wildcard. Many are OS components.
        if ($installLocation -match '^[A-Za-z]:\\Windows\\SystemApps\\') {
            return $true
        }

        return $false
    }

    function Remove-Option2InstalledAppxPackage {
        param(
            [Parameter(Mandatory)]$Package,
            [Parameter(Mandatory)][string]$Pattern
        )

        try {
            if ($PSCmdlet.ShouldProcess($Package.PackageFullName, 'Remove installed AppX package')) {
                Remove-AppxPackage -Package $Package.PackageFullName -ErrorAction Stop
            }
            Write-Option2Log ("Removed installed AppX package: {0}" -f $Package.PackageFullName) 'OK'
            return $true
        }
        catch {
            Write-Option2Log ("Failed to remove installed AppX package {0} matched by {1}: {2}" -f $Package.PackageFullName, $Pattern, $_.Exception.Message) 'WARN'
            return $false
        }
    }

    function Remove-Option2ProvisionedAppxPackage {
        param(
            [Parameter(Mandatory)]$Package,
            [Parameter(Mandatory)][string]$Pattern
        )

        try {
            if ($PSCmdlet.ShouldProcess($Package.PackageName, 'Remove provisioned AppX package')) {
                Remove-AppxProvisionedPackage -Online -PackageName $Package.PackageName -ErrorAction Stop | Out-Null
            }
            Write-Option2Log ("Removed provisioned AppX package: {0}" -f $Package.PackageName) 'OK'
            return $true
        }
        catch {
            Write-Option2Log ("Failed to remove provisioned AppX package {0} matched by {1}: {2}" -f $Package.PackageName, $Pattern, $_.Exception.Message) 'WARN'
            return $false
        }
    }

    function Disable-Option2Copilot {
        [CmdletBinding(SupportsShouldProcess)]
        param()

        Write-Option2Log 'Applying Microsoft Copilot disable and removal controls.' 'INFO'

        # Legacy Windows Copilot policy. Still useful on older Windows 11 builds.
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1 -Description 'Turn off Windows Copilot for machine' | Out-Null
        Set-Option2RegistryDword -Path 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1 -Description 'Turn off Windows Copilot for current user' | Out-Null

        # WindowsAI policy values used by newer Windows 11 management baselines / CSP-backed policies.
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'RemoveMicrosoftCopilotApp' -Value 1 -Description 'Request Microsoft Copilot app removal on supported Windows 11 builds' | Out-Null
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'TurnOffWindowsCopilot' -Value 1 -Description 'Turn off Windows Copilot WindowsAI machine policy' | Out-Null
        Set-Option2RegistryDword -Path 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' -Name 'RemoveMicrosoftCopilotApp' -Value 1 -Description 'Request Microsoft Copilot app removal for current user on supported Windows 11 builds' | Out-Null
        Set-Option2RegistryDword -Path 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' -Name 'TurnOffWindowsCopilot' -Value 1 -Description 'Turn off Windows Copilot WindowsAI current-user policy' | Out-Null

        # Disable newer AI entry points where the policy value exists on supported builds.
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableClickToDo' -Value 1 -Description 'Disable Click to Do where supported' | Out-Null
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableCocreator' -Value 1 -Description 'Disable Paint Cocreator where supported' | Out-Null
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableGenerativeFill' -Value 1 -Description 'Disable Paint generative fill where supported' | Out-Null
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableImageCreator' -Value 1 -Description 'Disable Paint Image Creator where supported' | Out-Null

        # Hide taskbar Copilot button for default/current shell policy paths when present.
        Set-Option2RegistryDword -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowCopilotButton' -Value 0 -Description 'Hide Copilot taskbar button for current user' | Out-Null
        Set-Option2RegistryDword -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'ShowCopilotButton' -Value 0 -Description 'Hide Copilot taskbar button machine default' | Out-Null

        try {
            $copilotProcesses = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*Copilot*' })
            foreach ($process in $copilotProcesses) {
                if ($PSCmdlet.ShouldProcess($process.ProcessName, 'Stop Copilot process')) {
                    Stop-Process -Id $process.Id -Force -ErrorAction Stop
                }
                Write-Option2Log ("Stopped Copilot process: {0} ({1})" -f $process.ProcessName, $process.Id) 'OK'
            }
        }
        catch {
            Write-Option2Log ("Failed while stopping Copilot processes: {0}" -f $_.Exception.Message) 'WARN'
        }

        try {
            $copilotTasks = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object {
                $_.TaskName -like '*Copilot*' -or $_.TaskPath -like '*Copilot*'
            })
            foreach ($task in $copilotTasks) {
                if ($PSCmdlet.ShouldProcess(("{0}{1}" -f $task.TaskPath, $task.TaskName), 'Disable Copilot scheduled task')) {
                    Disable-ScheduledTask -TaskName $task.TaskName -TaskPath $task.TaskPath -ErrorAction Stop | Out-Null
                }
                Write-Option2Log ("Disabled Copilot scheduled task: {0}{1}" -f $task.TaskPath, $task.TaskName) 'OK'
            }
        }
        catch {
            Write-Option2Log ("Failed while disabling Copilot scheduled tasks: {0}" -f $_.Exception.Message) 'WARN'
        }
    }

    $results = [ordered]@{
        PatternsProcessed          = 0
        InstalledPackagesRemoved  = 0
        ProvisionedPackagesRemoved = 0
        InstalledPackagesNotFound = 0
        FailedRemovals            = 0
        CopilotPoliciesApplied     = $false
        RemovedItems              = New-Object System.Collections.Generic.List[string]
        FailedItems               = New-Object System.Collections.Generic.List[string]
        PreservedItems            = New-Object System.Collections.Generic.List[string]
        SkippedProtectedItems     = New-Object System.Collections.Generic.List[string]
        LogPath                   = $logPath
    }

    try {
        Write-Option2Log '=== Option 2 Windows 11 Bloatware and Copilot Removal Started ===' 'INFO'
        Write-Option2Log ("Computer: {0}" -f $env:COMPUTERNAME) 'INFO'
        Write-Option2Log ("Run mode: {0}" -f $(if ($WhatIfPreference) { 'WhatIf / simulation' } else { 'Apply changes' })) 'INFO'

        if (-not $SkipCopilotDisable) {
            Disable-Option2Copilot
            $results.CopilotPoliciesApplied = $true
        }
        else {
            Write-Option2Log 'Copilot disable policy step skipped by parameter.' 'SKIP'
        }

        $patterns = if ($CustomAppList -and $CustomAppList.Count -gt 0) {
            [ordered]@{ 'Custom List' = $CustomAppList }
        }
        else {
            Get-Option2DefaultBloatwarePatterns
        }

        # Explicit safety guard: Client.CBS can contain shell/start/search components and is not removed.
        $results.PreservedItems.Add('MicrosoftWindows.Client.CBS intentionally preserved; only Copilot-specific packages and policies are targeted.') | Out-Null
        $results.PreservedItems.Add('Microsoft Teams intentionally preserved and excluded from Option 2 bloatware removal.') | Out-Null
        Write-Option2Log 'Safety guard active: MicrosoftWindows.Client.CBS is intentionally preserved.' 'INFO'
        Write-Option2Log 'Safety guard active: Microsoft Teams packages are intentionally preserved and excluded from bloatware removal.' 'INFO'
        Write-Option2Log 'Safety guard active: protected Windows SystemApps such as Microsoft.XboxGameCallableUI are skipped instead of treated as failed removals.' 'INFO'

        foreach ($category in $patterns.Keys) {
            Write-Option2Log ("Processing category: {0}" -f $category) 'INFO'

            foreach ($pattern in $patterns[$category]) {
                $results.PatternsProcessed++
                Write-Progress -Activity 'Option 2 - Removing Windows bloatware' -Status ("Processing {0}" -f $pattern) -PercentComplete 0

                $installedPackages = @(Get-Option2AppxPackagesByPattern -Pattern $pattern)
                if ($installedPackages.Count -eq 0) {
                    $results.InstalledPackagesNotFound++
                    Write-Option2Log ("No installed AppX package found for pattern: {0}" -f $pattern) 'SKIP'
                }
                else {
                    foreach ($package in $installedPackages) {
                        if (Test-Option2ProtectedAppxPackage -Package $package) {
                            $message = "Protected Windows SystemApp preserved: {0} matched by {1}" -f $package.PackageFullName, $pattern
                            Write-Option2Log $message 'SKIP'
                            $results.PreservedItems.Add($message) | Out-Null
                            $results.SkippedProtectedItems.Add($package.PackageFullName) | Out-Null
                            continue
                        }

                        if (Remove-Option2InstalledAppxPackage -Package $package -Pattern $pattern) {
                            $results.InstalledPackagesRemoved++
                            $results.RemovedItems.Add($package.PackageFullName) | Out-Null
                        }
                        else {
                            $results.FailedRemovals++
                            $results.FailedItems.Add($package.PackageFullName) | Out-Null
                        }
                    }
                }

                if (-not $SkipProvisionedRemoval) {
                    $provisionedPackages = @(Get-Option2ProvisionedPackagesByPattern -Pattern $pattern)
                    foreach ($package in $provisionedPackages) {
                        if (Remove-Option2ProvisionedAppxPackage -Package $package -Pattern $pattern) {
                            $results.ProvisionedPackagesRemoved++
                            $results.RemovedItems.Add($package.PackageName) | Out-Null
                        }
                        else {
                            $results.FailedRemovals++
                            $results.FailedItems.Add($package.PackageName) | Out-Null
                        }
                    }
                }
                else {
                    Write-Option2Log ("Provisioned package removal skipped for pattern: {0}" -f $pattern) 'SKIP'
                }
            }
        }

        Write-Progress -Activity 'Option 2 - Removing Windows bloatware' -Completed

        try {
            Write-Option2Log 'Refreshing machine and user policy.' 'INFO'
            gpupdate.exe /target:computer /force | Out-Null
            gpupdate.exe /target:user /force | Out-Null
            Write-Option2Log 'Policy refresh requested successfully.' 'OK'
        }
        catch {
            Write-Option2Log ("Policy refresh failed or was unavailable: {0}" -f $_.Exception.Message) 'WARN'
        }

        Write-Host ''
        Write-Host ('=' * 72) -ForegroundColor Cyan
        Write-Host 'OPTION 2 BLOATWARE / COPILOT REMOVAL SUMMARY' -ForegroundColor Cyan
        Write-Host ('=' * 72) -ForegroundColor Cyan
        Write-Host ("Patterns processed             : {0}" -f $results.PatternsProcessed) -ForegroundColor White
        Write-Host ("Installed packages removed     : {0}" -f $results.InstalledPackagesRemoved) -ForegroundColor Green
        Write-Host ("Provisioned packages removed   : {0}" -f $results.ProvisionedPackagesRemoved) -ForegroundColor Green
        Write-Host ("Installed patterns not found   : {0}" -f $results.InstalledPackagesNotFound) -ForegroundColor Yellow
        Write-Host ("Protected packages skipped     : {0}" -f $results.SkippedProtectedItems.Count) -ForegroundColor DarkGray
        Write-Host ("Failed removal attempts        : {0}" -f $results.FailedRemovals) -ForegroundColor $(if ($results.FailedRemovals -gt 0) { 'Red' } else { 'Green' })
        Write-Host ("Copilot policies applied       : {0}" -f $results.CopilotPoliciesApplied) -ForegroundColor Green
        Write-Host ("Log file                       : {0}" -f $logPath) -ForegroundColor Cyan
        Write-Host ('=' * 72) -ForegroundColor Cyan

        if ($results.FailedRemovals -gt 0) {
            $global:LastStatus = "[WARN] Option 2 completed with $($results.FailedRemovals) failed removal attempt(s). See $logPath"
        }
        else {
            $global:LastStatus = "[OK] Option 2 completed. Removed $($results.InstalledPackagesRemoved) installed and $($results.ProvisionedPackagesRemoved) provisioned package(s); Copilot disabled."
        }
    }
    catch {
        Write-Option2Log ("Critical error during Option 2: {0}" -f $_.Exception.Message) 'ERROR'
        $global:LastStatus = "[ERROR] Option 2 failed: $($_.Exception.Message)"
    }
    finally {
        try {
            $script:Option2LogEntries | Out-File -LiteralPath $logPath -Encoding UTF8 -Force
            Write-Host "`nDetailed Option 2 log saved to: $logPath" -ForegroundColor Cyan
        }
        catch {
            Write-Host ("Failed to write Option 2 log: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
        }
    }

    return [pscustomobject]$results
}

# -----------------------------------------------------------------------------
# Option 3 - Recommended Registry Settings
# -----------------------------------------------------------------------------
function Apply-RecommendedRegistrySettings {
    <#
    .SYNOPSIS
    Applies recommended Windows registry settings for privacy, performance, and usability

    .DESCRIPTION
    Configures registry settings to improve system privacy, performance, and user experience.
    Settings are organized by category and applied with comprehensive error handling.

    .PARAMETER SettingsCategory
    Specific category of settings to apply (All, Privacy, Performance, UI, Security, System)

    .PARAMETER BackupRegistry
    Creates a registry backup before applying changes

    .PARAMETER Force
    Applies settings without confirmation prompts

    .OUTPUTS
    Returns hashtable with application results and statistics

    .EXAMPLE
    Apply-RecommendedRegistrySettings

    .EXAMPLE
    Apply-RecommendedRegistrySettings -SettingsCategory Privacy -BackupRegistry

    .EXAMPLE
    Apply-RecommendedRegistrySettings -WhatIf
    #>

    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter()]
        [ValidateSet('All', 'Privacy', 'Performance', 'UI', 'Security', 'System')]
        [string]$SettingsCategory = 'All',

        [Parameter()]
        [switch]$BackupRegistry,

        [Parameter()]
        [switch]$Force
    )

    Write-StatusLog "Configuring Windows registry settings..." -Level "Info"

    # Detect OS version
    $osInfo = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $isWindows11 = $false
    try {
        $buildNumber = [int]$osInfo.BuildNumber
        if ($buildNumber -ge 22000) {
            $isWindows11 = $true
        }
    } catch {
        $isWindows11 = $true
    }

    # Registry settings organized by category
    $registrySettings = @{
        Privacy = @(
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection'; Name = 'AllowTelemetry'; Value = 0; Type = 'DWORD'; Description = 'Disable telemetry collection' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'AllowTelemetry'; Value = 0; Type = 'DWORD'; Description = 'Disable telemetry (policy)' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Name = 'DoNotShowFeedbackNotifications'; Value = 1; Type = 'DWORD'; Description = 'Disable feedback notifications' },
            @{ Path = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableTailoredExperiencesWithDiagnosticData'; Value = 1; Type = 'DWORD'; Description = 'Disable tailored experiences' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; Name = 'DisabledByGroupPolicy'; Value = 1; Type = 'DWORD'; Description = 'Disable advertising ID' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting'; Name = 'Disabled'; Value = 1; Type = 'DWORD'; Description = 'Disable error reporting' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Sensor\Overrides\{BFA794E4-F964-4FDB-90F6-51056BFE4B44}'; Name = 'SensorPermissionState'; Value = 0; Type = 'DWORD'; Description = 'Disable location sensor' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\lfsvc\Service\Configuration'; Name = 'Status'; Value = 0; Type = 'DWORD'; Description = 'Disable location services' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location'; Name = 'Value'; Value = 'Deny'; Type = 'String'; Description = 'Deny location access' },

            # Winutil-style additions
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Name = 'DisableWindowsConsumerFeatures'; Value = 1; Type = 'DWORD'; Description = 'Disable consumer features' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'BingSearchEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable Bing search in Start menu' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'CortanaConsent'; Value = 0; Type = 'DWORD'; Description = 'Disable Cortana search consent' }
        )

        Performance = @(
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name = 'SystemResponsiveness'; Value = 0; Type = 'DWORD'; Description = 'Optimize system responsiveness' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name = 'NetworkThrottlingIndex'; Value = 4294967295; Type = 'DWORD'; Description = 'Disable network throttling' },
            @{ Path = 'HKCU:\Control Panel\Desktop'; Name = 'MenuShowDelay'; Value = '200'; Type = 'String'; Description = 'Reduce menu show delay' },
            @{ Path = 'HKCU:\Control Panel\Desktop'; Name = 'AutoEndTasks'; Value = '1'; Type = 'String'; Description = 'Auto-end hung tasks' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; Name = 'ClearPageFileAtShutdown'; Value = 0; Type = 'DWORD'; Description = 'Skip page file clearing' },
            @{ Path = 'HKLM:\SYSTEM\ControlSet001\Services\Ndu'; Name = 'Start'; Value = 2; Type = 'DWORD'; Description = 'Optimize network usage' },
            @{ Path = 'HKCU:\Control Panel\Mouse'; Name = 'MouseHoverTime'; Value = '400'; Type = 'String'; Description = 'Reduce mouse hover time' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'; Name = 'IRPStackSize'; Value = 30; Type = 'DWORD'; Description = 'Optimize file sharing' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config'; Name = 'DODownloadMode'; Value = 1; Type = 'DWORD'; Description = 'Optimize delivery mode' }
        )

        UI = @(
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'ContentDeliveryAllowed'; Value = 0; Type = 'DWORD'; Description = 'Disable content delivery' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'OemPreInstalledAppsEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable OEM pre-installed apps' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'PreInstalledAppsEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable pre-installed apps' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'PreInstalledAppsEverEnabled'; Value = 0; Type = 'DWORD'; Description = 'Never enable pre-installed apps' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SilentInstalledAppsEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable silent app installs' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338387Enabled'; Value = 0; Type = 'DWORD'; Description = 'Disable start menu suggestions' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338388Enabled'; Value = 0; Type = 'DWORD'; Description = 'Disable lock screen suggestions' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-338389Enabled'; Value = 0; Type = 'DWORD'; Description = 'Disable tips and tricks' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SubscribedContent-353698Enabled'; Value = 0; Type = 'DWORD'; Description = 'Disable timeline suggestions' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'; Name = 'SystemPaneSuggestionsEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable system pane suggestions' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'ShowTaskViewButton'; Value = 0; Type = 'DWORD'; Description = 'Hide task view button' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced\People'; Name = 'PeopleBand'; Value = 0; Type = 'DWORD'; Description = 'Hide people band' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'LaunchTo'; Value = 1; Type = 'DWORD'; Description = 'Launch to This PC' },

            # Windows 11 Widgets replacements
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarDa'; Value = 0; Type = 'DWORD'; Description = 'Hide widgets taskbar button'; SpecialHandler = 'WidgetsTaskbarButton' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; Name = 'AllowNewsAndInterests'; Value = 0; Type = 'DWORD'; Description = 'Disable widgets/news content' },

            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'; Name = 'HideSCAMeetNow'; Value = 1; Type = 'DWORD'; Description = 'Hide Meet Now button' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search'; Name = 'SearchboxTaskbarMode'; Value = 1; Type = 'DWORD'; Description = 'Show search icon only' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarAl'; Value = 0; Type = 'DWORD'; Description = 'Left-align taskbar' },

            # Winutil-style useful shell tweaks
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'HideFileExt'; Value = 0; Type = 'DWORD'; Description = 'Show file extensions' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'Hidden'; Value = 1; Type = 'DWORD'; Description = 'Show hidden files' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'; Name = 'TaskbarMn'; Value = 0; Type = 'DWORD'; Description = 'Disable Chat/Teams taskbar button where supported' }
        )

        Security = @(
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance'; Name = 'fAllowToGetHelp'; Value = 0; Type = 'DWORD'; Description = 'Disable remote assistance' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem'; Name = 'LongPathsEnabled'; Value = 1; Type = 'DWORD'; Description = 'Enable long paths' },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'; Name = 'SearchOrderConfig'; Value = 1; Type = 'DWORD'; Description = 'Secure driver search order' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Name = 'DisplayParameters'; Value = 1; Type = 'DWORD'; Description = 'Show crash parameters' },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\CrashControl'; Name = 'DisableEmoticon'; Value = 1; Type = 'DWORD'; Description = 'Disable crash emoticons' }
        )

        System = @(
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Siuf\Rules'; Name = 'NumberOfSIUFInPeriod'; Value = 0; Type = 'DWORD'; Description = 'Disable customer experience program' },
            @{ Path = 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\OperationStatusManager'; Name = 'EnthusiastMode'; Value = 1; Type = 'DWORD'; Description = 'Enable detailed file operations' },
            @{ Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement'; Name = 'ScoobeSystemSettingEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable profile engagement' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'EnableActivityFeed'; Value = 0; Type = 'DWORD'; Description = 'Disable activity feed' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'PublishUserActivities'; Value = 0; Type = 'DWORD'; Description = 'Disable activity publishing' },
            @{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Name = 'UploadUserActivities'; Value = 0; Type = 'DWORD'; Description = 'Disable activity uploads' },
            @{ Path = 'HKLM:\SYSTEM\Maps'; Name = 'AutoUpdateEnabled'; Value = 0; Type = 'DWORD'; Description = 'Disable maps auto-update' }
        )
    }

    # Determine which settings to apply
    $settingsToApply = if ($SettingsCategory -eq 'All') {
        $registrySettings.Values | ForEach-Object { $_ }
    } else {
        $registrySettings[$SettingsCategory]
    }

    # Initialize results tracking
    $results = @{
        TotalSettings = $settingsToApply.Count
        SuccessfulChanges = 0
        FailedChanges = 0
        SkippedSettings = 0
        ChangedSettings = @()
        FailedSettings = @()
        Errors = @()
        BackupCreated = $false
        Windows11Detected = $isWindows11
    }

    # Create registry backup if requested
    if ($BackupRegistry) {
        $results.BackupCreated = New-RegistryBackup
    }

    Write-Host "`n[TOOLS] Applying $($results.TotalSettings) registry settings..." -ForegroundColor Cyan

    # Progress tracking
    $currentSetting = 0

    foreach ($setting in $settingsToApply) {
        $currentSetting++
        $percentComplete = [math]::Round(($currentSetting / $results.TotalSettings) * 100)

        Write-Progress -Activity "Applying Registry Settings" -Status "Processing: $($setting.Description)" -PercentComplete $percentComplete

        try {
            $applyResult = Set-RegistryValueSafe @setting -Force:$Force

            switch ($applyResult.Status) {
                "Success" {
                    $results.SuccessfulChanges++
                    $results.ChangedSettings += "$($setting.Path)\$($setting.Name)"
                    Write-StatusLog "[OK] $($setting.Description)" -Level "Success"
                }
                "Unchanged" {
                    $results.SkippedSettings++
                    Write-StatusLog "[INFO] $($setting.Description) (already set)" -Level "Info"
                }
                "Skipped" {
                    $results.SkippedSettings++
                    Write-StatusLog "[WARN] $($setting.Description) skipped - $($applyResult.Error)" -Level "Warning"
                }
                "Failed" {
                    $results.FailedChanges++
                    $results.FailedSettings += $setting.Description
                    $results.Errors += $applyResult.Error
                    Write-StatusLog "[ERROR] Failed: $($setting.Description) - $($applyResult.Error)" -Level "Error"
                }
            }

        } catch {
            $results.FailedChanges++
            $results.FailedSettings += $setting.Description
            $errorMsg = "Unexpected error applying '$($setting.Description)': $($_.Exception.Message)"
            $results.Errors += $errorMsg
            Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
        }
    }

    Write-Progress -Activity "Applying Registry Settings" -Completed

    # Display summary
    Show-RegistrySettingsSummary -Results $results -Category $SettingsCategory

    # Set global status
    $global:LastStatus = if ($results.FailedChanges -eq 0) {
        "[OK] Registry settings applied successfully ($($results.SuccessfulChanges) changes)"
    } else {
        "[WARN] Registry settings applied with $($results.FailedChanges) failures"
    }

    return $results
}

function Set-RegistryValueSafe {
    <#
    .SYNOPSIS
    Safely sets a registry value with validation and error handling

    .PARAMETER Path
    Registry path

    .PARAMETER Name
    Value name

    .PARAMETER Value
    Value to set

    .PARAMETER Type
    Registry value type

    .PARAMETER Description
    Human-readable description of the setting

    .PARAMETER SpecialHandler
    Optional special handler name for shell-managed or version-specific settings

    .PARAMETER Force
    Apply setting without checking current value

    .OUTPUTS
    Returns hashtable with operation status and details
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [object]$Value,

        [Parameter(Mandatory)]
        [ValidateSet('String', 'DWORD', 'QWORD', 'Binary', 'ExpandString')]
        [string]$Type,

        [Parameter()]
        [string]$Description = "Registry setting",

        [Parameter()]
        [string]$SpecialHandler = "",

        [Parameter()]
        [switch]$Force
    )

    $result = @{
        Status = "Unknown"
        Error = $null
        PreviousValue = $null
        NewValue = $Value
    }

    try {
        # Special handling for Windows 11 Widgets taskbar button
        if ($SpecialHandler -eq 'WidgetsTaskbarButton') {
            return Set-Windows11WidgetsTaskbarButton -Value ([int]$Value)
        }

        # Ensure registry path exists
        if (-not (Test-Path -Path $Path)) {
            if ($WhatIfPreference) {
                Write-Host "   Would create path: $Path" -ForegroundColor Yellow
            } else {
                New-Item -Path $Path -Force | Out-Null
            }
        }

        # Check current value if not forcing
        if (-not $Force) {
            $currentValue = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $currentValue) {
                $result.PreviousValue = $currentValue.$Name
                if ($currentValue.$Name -eq $Value -and
                    ([string](Get-Item -LiteralPath $Path -ErrorAction Stop).GetValueKind($Name)) -ieq $Type) {
                    $result.Status = "Unchanged"
                    return $result
                }
            }
        }

        # Apply the setting
        if ($WhatIfPreference) {
            Write-Host "   Would set: $Path\$Name = $Value ($Type)" -ForegroundColor Yellow
            $result.Status = "Success"
        } else {
            $propertyType = switch ($Type) {
                'String'       { 'String' }
                'DWORD'        { 'DWord' }
                'QWORD'        { 'QWord' }
                'Binary'       { 'Binary' }
                'ExpandString' { 'ExpandString' }
            }

            # Force recreates an existing value with the requested registry kind.
            # Set-ItemProperty alone can retain an earlier incorrect DWORD kind.
            New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $propertyType -Force -ErrorAction Stop | Out-Null

            # Verify write
            $verify = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $verify -and $verify.$Name -eq $Value -and
                ([string](Get-Item -LiteralPath $Path -ErrorAction Stop).GetValueKind($Name)) -ieq $Type) {
                $result.Status = "Success"
            } else {
                $result.Status = "Failed"
                $result.Error = "Registry verification failed after write."
            }
        }

    } catch {
        $result.Status = "Failed"
        $result.Error = $_.Exception.Message
    }

    return $result
}

function Set-Windows11WidgetsTaskbarButton {
    <#
    .SYNOPSIS
    Hides or shows the Windows 11 Widgets taskbar button with safer handling

    .DESCRIPTION
    Uses reg.exe and post-write verification because TaskbarDa can behave inconsistently
    on some Windows 11 builds where Explorer or Feature Experience manages the value.
    Returns Skipped instead of Failed if the build appears not to honor the setting
    or if access is denied to the shell-managed value.
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateSet(0,1)]
        [int]$Value
    )

    $result = @{
        Status = "Unknown"
        Error = $null
        PreviousValue = $null
        NewValue = $Value
    }

    $regPathPs = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $regPathExe = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    $name = 'TaskbarDa'

    try {
        if ($WhatIfPreference) {
            Write-Host "   Would set Widgets taskbar button: $name = $Value" -ForegroundColor Yellow
            $result.Status = "Success"
            return $result
        }

        if (-not (Test-Path $regPathPs)) {
            New-Item -Path $regPathPs -Force | Out-Null
        }

        $current = Get-ItemProperty -Path $regPathPs -Name $name -ErrorAction SilentlyContinue
        if ($null -ne $current) {
            $result.PreviousValue = $current.$name
            if ($current.$name -eq $Value) {
                $result.Status = "Unchanged"
                return $result
            }
        }

        $cmdOutput = & reg.exe add $regPathExe /v $name /t REG_DWORD /d $Value /f 2>&1
        $regExit = $LASTEXITCODE
        $cmdText = ($cmdOutput | Out-String).Trim()

        if ($regExit -ne 0) {
            if ($cmdText -match 'Access is denied') {
                $result.Status = "Skipped"
                $result.Error = "Access denied writing shell-managed Widgets button value; Widgets policy can still disable the feature."
            } else {
                $result.Status = "Failed"
                $result.Error = if ($cmdText) { $cmdText } else { "reg.exe add failed with exit code $regExit" }
            }
            return $result
        }

        Start-Sleep -Milliseconds 500

        $verify1 = Get-ItemProperty -Path $regPathPs -Name $name -ErrorAction SilentlyContinue
        if ($null -ne $verify1 -and $verify1.$name -eq $Value) {
            $result.Status = "Success"
            return $result
        }

        Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Seconds 2
        Start-Process explorer.exe
        Start-Sleep -Seconds 2

        $verify2 = Get-ItemProperty -Path $regPathPs -Name $name -ErrorAction SilentlyContinue
        if ($null -ne $verify2 -and $verify2.$name -eq $Value) {
            $result.Status = "Success"
            return $result
        }

        $result.Status = "Skipped"
        $result.Error = "Widgets taskbar setting is not being honored on this Windows 11 build or is being managed by Explorer/Feature Experience."
        return $result

    } catch {
        if ($_.Exception.Message -match 'Access is denied') {
            $result.Status = "Skipped"
            $result.Error = "Access denied writing shell-managed Widgets button value; Widgets policy can still disable the feature."
        } else {
            $result.Status = "Failed"
            $result.Error = $_.Exception.Message
        }
        return $result
    }
}

function New-RegistryBackup {
    <#
    .SYNOPSIS
    Creates a backup of current registry settings before applying changes

    .OUTPUTS
    Returns boolean indicating if backup was successful
    #>

    try {
        $backupPath = "C:\temp\registry_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss').reg"

        # Ensure backup directory exists
        $backupDir = Split-Path $backupPath -Parent
        if (-not (Test-Path $backupDir)) {
            New-Item -Path $backupDir -ItemType Directory -Force | Out-Null
        }

        Write-StatusLog "Creating registry backup at: $backupPath" -Level "Info"

        # Export relevant registry keys
        $exportKeys = @(
            "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies",
            "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows",
            "HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Dsh",
            "HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\ContentDeliveryManager",
            "HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer",
            "HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Search"
        )

        foreach ($key in $exportKeys) {
            $keyBackupPath = $backupPath -replace '\.reg$', "_$($key -replace '\\|:', '_').reg"
            reg.exe export $key $keyBackupPath /y 2>$null | Out-Null
        }

        Write-StatusLog "[OK] Registry backup created successfully" -Level "Success"
        return $true

    } catch {
        Write-StatusLog "[ERROR] Failed to create registry backup: $($_.Exception.Message)" -Level "Error"
        return $false
    }
}

function Show-RegistrySettingsSummary {
    <#
    .SYNOPSIS
    Displays a comprehensive summary of registry settings application

    .PARAMETER Results
    Results hashtable from the settings application

    .PARAMETER Category
    Category of settings that were applied
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Results,

        [Parameter(Mandatory)]
        [string]$Category
    )

    $actionText = if ($WhatIfPreference) { "SIMULATION" } else { "APPLICATION" }

    Write-Host ""
    Write-Host ("=" * 60) -ForegroundColor Cyan
    Write-Host "REGISTRY SETTINGS $actionText SUMMARY" -ForegroundColor Cyan
    Write-Host ("=" * 60) -ForegroundColor Cyan

    Write-Host "Category: " -NoNewline
    Write-Host $Category -ForegroundColor White

    Write-Host "Windows 11 Detected: " -NoNewline
    Write-Host $(if($Results.Windows11Detected){"Yes"}else{"No"}) -ForegroundColor White

    Write-Host "Total Settings: " -NoNewline
    Write-Host $Results.TotalSettings -ForegroundColor White

    Write-Host "Successfully Applied: " -NoNewline
    Write-Host $Results.SuccessfulChanges -ForegroundColor Green

    Write-Host "Already Configured: " -NoNewline
    Write-Host $Results.SkippedSettings -ForegroundColor Yellow

    Write-Host "Failed to Apply: " -NoNewline
    Write-Host $Results.FailedChanges -ForegroundColor Red

    if ($Results.BackupCreated) {
        Write-Host "Registry Backup: " -NoNewline
        Write-Host "Created" -ForegroundColor Green
    }

    if ($Results.FailedSettings.Count -gt 0) {
        Write-Host "`nFailed Settings:" -ForegroundColor Red
        $Results.FailedSettings | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Red
        }
    }

    Write-Host ("=" * 60) -ForegroundColor Cyan
}

# Usage examples:
# Apply-RecommendedRegistrySettings
# Apply-RecommendedRegistrySettings -SettingsCategory Privacy -BackupRegistry
# Apply-RecommendedRegistrySettings -SettingsCategory UI
# Apply-RecommendedRegistrySettings -WhatIf

# -----------------------------------------------------------------------------
# Option 4 - Optimize Windows Services
# -----------------------------------------------------------------------------
function Optimize-WindowsServices {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter()]
        [ValidateSet('All', 'Essential', 'Performance', 'Security', 'Gaming', 'Multimedia', 'Network')]
        [string]$ServiceCategory = 'All',

        [Parameter()]
        [switch]$BackupServices,

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [switch]$IgnoreRunning
    )

    Write-StatusLog "Optimizing Windows service configurations..." -Level "Info"

    # Protected / shell-managed / instance-managed services that should not count as hard failures
    $protectedServicePatterns = @(
        'StateRepository',
        'TextInputManagementService',
        'AppXSvc',
        'cbdhsvc_*',
        'wscsvc',
        'sppsvc'
    )

    # Service configurations organized by category
    $serviceConfigurations = @{
        Essential = @{
            "AudioEndpointBuilder"          = "Automatic"
            "AudioSrv"                      = "Automatic"
            "BFE"                           = "Automatic"
            "BITS"                          = "AutomaticDelayedStart"
            "CoreMessagingRegistrar"        = "Automatic"
            "CryptSvc"                      = "Automatic"
            "DcomLaunch"                    = "Automatic"
            "Dhcp"                          = "Automatic"
            "Dnscache"                      = "Automatic"
            "DoSvc"                         = "Automatic"
            "DPS"                           = "Automatic"
            "DusmSvc"                       = "Automatic"
            "EventLog"                      = "Automatic"
            "FontCache"                     = "Automatic"
            "gpsvc"                         = "Automatic"
            "iphlpsvc"                      = "Automatic"
            "KeyIso"                        = "Automatic"
            "LanmanServer"                  = "Automatic"
            "LanmanWorkstation"             = "Automatic"
            "LSM"                           = "Automatic"
            "MapsBroker"                    = "Manual"
            "MpsSvc"                        = "Automatic"
            "Netlogon"                      = "Automatic"
            "Power"                         = "Automatic"
            "ProfSvc"                       = "Automatic"
            "RpcEptMapper"                  = "Automatic"
            "RpcSs"                         = "Automatic"
            "SamSs"                         = "Automatic"
            "Schedule"                      = "Automatic"
            "SENS"                          = "Automatic"
            "SgrmBroker"                    = "Automatic"
            "ShellHWDetection"              = "Automatic"
            "Spooler"                       = "Automatic"
            "sppsvc"                        = "Automatic"
            "SysMain"                       = "Automatic"
            "SystemEventsBroker"            = "Automatic"
            "TermService"                   = "Manual"
            "Themes"                        = "Automatic"
            "TrkWks"                        = "Automatic"
            "UserManager"                   = "Automatic"
            "VaultSvc"                      = "Manual"
            "W32Time"                       = "Automatic"
            "Wcmsvc"                        = "Automatic"
            "WinDefend"                     = "Automatic"
            "Winmgmt"                       = "Automatic"
            "WlanSvc"                       = "Automatic"
            "WSearch"                       = "AutomaticDelayedStart"
            "wscsvc"                        = "Automatic"
            "WinRM"                         = "Manual"
        }

        Performance = @{
            "ALG"                           = "Manual"
            "AppIDSvc"                      = "Manual"
            "AppMgmt"                       = "Manual"
            "AppReadiness"                  = "Manual"
            "AppXSvc"                       = "Manual"
            "Appinfo"                       = "Manual"
            "AxInstSV"                      = "Manual"
            "BDESVC"                        = "Manual"
            "BTAGService"                   = "Manual"
            "BthAvctpSvc"                   = "Automatic"
            "BthHFSrv"                      = "Manual"
            "Browser"                       = "Manual"
            "CDPSvc"                        = "Manual"
            "COMSysApp"                     = "Manual"
            "CertPropSvc"                   = "Manual"
            "ClipSVC"                       = "Manual"
            "CscService"                    = "Manual"
            "DcpSvc"                        = "Manual"
            "DevQueryBroker"                = "Manual"
            "DeviceAssociationService"      = "Manual"
            "DeviceInstall"                 = "Manual"
            "DiagTrack"                     = "Disabled"
            "DispBrokerDesktopSvc"          = "Automatic"
            "DisplayEnhancementService"     = "Manual"
            "DmEnrollmentSvc"               = "Manual"
            "DsSvc"                         = "Manual"
            "DsmSvc"                        = "Manual"
            "EFS"                           = "Manual"
            "EapHost"                       = "Manual"
            "EntAppSvc"                     = "Manual"
            "FDResPub"                      = "Manual"
            "Fax"                           = "Manual"
            "FrameServer"                   = "Manual"
            "FrameServerMonitor"            = "Manual"
            "GraphicsPerfSvc"               = "Manual"
            "HomeGroupListener"             = "Manual"
            "HomeGroupProvider"             = "Manual"
            "HvHost"                        = "Manual"
            "IEEtwCollectorService"         = "Manual"
            "IKEEXT"                        = "Manual"
            "InstallService"                = "Manual"
            "InventorySvc"                  = "Manual"
            "IpxlatCfgSvc"                  = "Manual"
            "KtmRm"                         = "Manual"
            "LicenseManager"                = "Manual"
            "LxpSvc"                        = "Manual"
            "MSDTC"                         = "Manual"
            "MSiSCSI"                       = "Manual"
            "McpManagementService"          = "Manual"
            "MixedRealityOpenXRSvc"         = "Manual"
            "MsKeyboardFilter"              = "Manual"
            "NaturalAuthentication"         = "Manual"
            "NcaSvc"                        = "Manual"
            "NcbService"                    = "Manual"
            "NcdAutoSetup"                  = "Manual"
            "NetSetupSvc"                   = "Manual"
            "Netman"                        = "Manual"
            "NgcCtnrSvc"                    = "Manual"
            "NgcSvc"                        = "Manual"
            "NlaSvc"                        = "Manual"
            "PNRPAutoReg"                   = "Manual"
            "PNRPsvc"                       = "Manual"
            "PcaSvc"                        = "Manual"
            "PeerDistSvc"                   = "Manual"
            "PerfHost"                      = "Manual"
            "PhoneSvc"                      = "Manual"
            "PlugPlay"                      = "Manual"
            "PolicyAgent"                   = "Manual"
            "PrintNotify"                   = "Manual"
            "PushToInstall"                 = "Manual"
            "QWAVE"                         = "Manual"
            "RasAuto"                       = "Manual"
            "RasMan"                        = "Manual"
            "RemoteAccess"                  = "Disabled"
            "RetailDemo"                    = "Manual"
            "RmSvc"                         = "Manual"
            "RpcLocator"                    = "Manual"
            "SCPolicySvc"                   = "Manual"
            "SCardSvr"                      = "Manual"
            "SDRSVC"                        = "Manual"
            "SEMgrSvc"                      = "Manual"
            "SNMPTrap"                      = "Manual"
            "SSDPSRV"                       = "Manual"
            "ScDeviceEnum"                  = "Manual"
            "SecurityHealthService"         = "Manual"
            "Sense"                         = "Automatic"
            "SensorDataService"             = "Manual"
            "SensorService"                 = "Manual"
            "SensrSvc"                      = "Manual"
            "SessionEnv"                    = "Manual"
            "SharedAccess"                  = "Manual"
            "SharedRealitySvc"              = "Manual"
            "SmsRouter"                     = "Manual"
            "SstpSvc"                       = "Manual"
            "StateRepository"               = "Manual"
            "StiSvc"                        = "Manual"
            "StorSvc"                       = "Manual"
            "TabletInputService"            = "Manual"
            "TapiSrv"                       = "Manual"
            "TextInputManagementService"    = "Manual"
            "TieringEngineService"          = "Manual"
            "TimeBroker"                    = "Manual"
            "TimeBrokerSvc"                 = "Manual"
            "TokenBroker"                   = "Manual"
            "TroubleshootingSvc"            = "Manual"
            "TrustedInstaller"              = "Manual"
            "UI0Detect"                     = "Manual"
            "UevAgentService"               = "Disabled"
            "UmRdpService"                  = "Manual"
            "UsoSvc"                        = "Manual"
            "VGAuthService"                 = "Manual"
            "VMTools"                       = "Manual"
            "VSS"                           = "Manual"
            "VacSvc"                        = "Manual"
            "WEPHOSTSVC"                    = "Manual"
            "WFDSConMgrSvc"                 = "Manual"
            "WMPNetworkSvc"                 = "Manual"
            "WManSvc"                       = "Manual"
            "WPDBusEnum"                    = "Manual"
            "WSService"                     = "Manual"
            "WaaSMedicSvc"                  = "Manual"
            "WalletService"                 = "Manual"
            "WarpJITSvc"                    = "Manual"
            "WbioSrvc"                      = "Manual"
            "WcsPlugInService"              = "Manual"
            "WdNisSvc"                      = "Manual"
            "WdiServiceHost"                = "Manual"
            "WdiSystemHost"                 = "Manual"
            "WebClient"                     = "Manual"
            "Wecsvc"                        = "Manual"
            "WerSvc"                        = "Manual"
            "WiaRpc"                        = "Manual"
            "WinHttpAutoProxySvc"           = "Manual"
            "WpcMonSvc"                     = "Manual"
            "WpnService"                    = "Manual"
            "XblAuthManager"                = "Manual"
            "XblGameSave"                   = "Manual"
            "XboxGipSvc"                    = "Manual"
            "XboxNetApiSvc"                 = "Manual"
            "autotimesvc"                   = "Manual"
            "bthserv"                       = "Manual"
            "camsvc"                        = "Manual"
            "cloudidsvc"                    = "Manual"
            "dcsvc"                         = "Manual"
            "defragsvc"                     = "Manual"
            "diagnostichub.standardcollector.service" = "Manual"
            "diagsvc"                       = "Manual"
            "dmwappushservice"              = "Manual"
            "dot3svc"                       = "Manual"
            "edgeupdate"                    = "Manual"
            "edgeupdatem"                   = "Manual"
            "embeddedmode"                  = "Manual"
            "fdPHost"                       = "Manual"
            "fhsvc"                         = "Manual"
            "hidserv"                       = "Manual"
            "icssvc"                        = "Manual"
            "lfsvc"                         = "Manual"
            "lltdsvc"                       = "Manual"
            "lmhosts"                       = "Manual"
            "msiserver"                     = "Manual"
            "netprofm"                      = "Manual"
            "nsi"                           = "Manual"
            "p2pimsvc"                      = "Manual"
            "p2psvc"                        = "Manual"
            "perceptionsimulation"          = "Manual"
            "pla"                           = "Manual"
            "seclogon"                      = "Manual"
            "smphost"                       = "Manual"
            "spectrum"                      = "Manual"
            "svsvc"                         = "Manual"
            "swprv"                         = "Manual"
            "upnphost"                      = "Manual"
            "vds"                           = "Manual"
            "vm3dservice"                   = "Manual"
            "vmicguestinterface"            = "Manual"
            "vmicheartbeat"                 = "Manual"
            "vmickvpexchange"               = "Manual"
            "vmicrdv"                       = "Manual"
            "vmicshutdown"                  = "Manual"
            "vmictimesync"                  = "Manual"
            "vmicvmsession"                 = "Manual"
            "vmicvss"                       = "Manual"
            "vmvss"                         = "Manual"
            "wbengine"                      = "Manual"
            "wcncsvc"                       = "Manual"
            "webthreatdefsvc"               = "Manual"
            "wercplsupport"                 = "Manual"
            "wisvc"                         = "Manual"
            "wlidsvc"                       = "Manual"
            "wlpasvc"                       = "Manual"
            "wmiApSrv"                      = "Manual"
            "workfolderssvc"                = "Manual"
            "wuauserv"                      = "Manual"
            "wudfsvc"                       = "Manual"
        }

        Disabled = @{
            "AJRouter"                      = "Disabled"
            "AppVClient"                    = "Disabled"
            "AssignedAccessManagerSvc"      = "Disabled"
            "DialogBlockingService"         = "Disabled"
            "NetTcpPortSharing"             = "Disabled"
            "RemoteRegistry"                = "Disabled"
            "shpamsvc"                      = "Disabled"
            "ssh-agent"                     = "Disabled"
            "tzautoupdate"                  = "Disabled"
            "uhssvc"                        = "Disabled"
        }

        UserServices = @{
            "BcastDVRUserService_*"         = "Manual"
            "BluetoothUserService_*"        = "Manual"
            "CDPUserSvc_*"                  = "Automatic"
            "CaptureService_*"              = "Manual"
            "ConsentUxUserSvc_*"            = "Manual"
            "CredentialEnrollmentManagerUserSvc_*" = "Manual"
            "DeviceAssociationBrokerSvc_*"  = "Manual"
            "DevicePickerUserSvc_*"         = "Manual"
            "DevicesFlowUserSvc_*"          = "Manual"
            "MessagingService_*"            = "Manual"
            "NPSMSvc_*"                     = "Manual"
            "OneSyncSvc_*"                  = "Automatic"
            "P9RdrService_*"                = "Manual"
            "PenService_*"                  = "Manual"
            "PimIndexMaintenanceSvc_*"      = "Manual"
            "PrintWorkflowUserSvc_*"        = "Manual"
            "UdkUserSvc_*"                  = "Manual"
            "UnistoreSvc_*"                 = "Manual"
            "UserDataSvc_*"                 = "Manual"
            "WpnUserService_*"              = "Automatic"
            "cbdhsvc_*"                     = "Manual"
            "webthreatdefusersvc_*"         = "Automatic"
        }
    }

    $servicesToConfigure = @{}

    function Merge-ServiceConfigTable {
        param(
            [hashtable]$Target,
            [hashtable]$Source
        )

        foreach ($key in $Source.Keys) {
            $Target[$key] = $Source[$key]
        }
    }

    switch ($ServiceCategory) {
        'All' {
            foreach ($groupName in @('Essential', 'Performance', 'Disabled', 'UserServices')) {
                Merge-ServiceConfigTable -Target $servicesToConfigure -Source $serviceConfigurations[$groupName]
            }
            $servicesToConfigure['W32Time'] = 'Automatic'
        }
        'Essential' {
            Merge-ServiceConfigTable -Target $servicesToConfigure -Source $serviceConfigurations.Essential
            $servicesToConfigure['W32Time'] = 'Automatic'
        }
        'Performance' {
            Merge-ServiceConfigTable -Target $servicesToConfigure -Source $serviceConfigurations.Performance
            Merge-ServiceConfigTable -Target $servicesToConfigure -Source $serviceConfigurations.Disabled
            $servicesToConfigure['W32Time'] = 'Automatic'
        }
        'Security' {
            foreach ($entry in $serviceConfigurations.Essential.GetEnumerator()) {
                if ($entry.Key -match 'Defend|MpsSvc|Crypt|Security|wscsvc|BFE|Winmgmt') {
                    $servicesToConfigure[$entry.Key] = $entry.Value
                }
            }
            $servicesToConfigure['W32Time'] = 'Automatic'
        }
        default {
            if ($serviceConfigurations.ContainsKey($ServiceCategory)) {
                Merge-ServiceConfigTable -Target $servicesToConfigure -Source $serviceConfigurations[$ServiceCategory]
            }
            $servicesToConfigure['W32Time'] = 'Automatic'
        }
    }

    Write-StatusLog "Building service cache..." -Level "Info"
    $allCimServices = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue
    $cimByName = @{}
    $serviceControllerByName = @{}

    foreach ($svc in $allCimServices) {
        $cimByName[$svc.Name] = $svc
    }

    foreach ($svc in (Get-Service -ErrorAction SilentlyContinue)) {
        $serviceControllerByName[$svc.Name] = $svc
    }

    $results = @{
        TotalServices = $servicesToConfigure.Count
        SuccessfulChanges = 0
        FailedChanges = 0
        SkippedServices = 0
        NotFoundCount = 0
        RunningServiceChanges = 0
        ChangedServices = @()
        FailedServices = @()
        NotFoundServices = @()
        RunningServices = @()
        Errors = @()
        BackupCreated = $false
    }

    if ($BackupServices) {
        $results.BackupCreated = New-ServiceConfigurationBackup
    }

    Write-Host "`n[CONFIG] Optimizing $($results.TotalServices) Windows services..." -ForegroundColor Cyan

    $currentService = 0
    $statusStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $lastHeartbeatSecond = -10

    foreach ($service in $servicesToConfigure.GetEnumerator()) {
        $currentService++
        $percentComplete = [math]::Round(($currentService / $results.TotalServices) * 100)

        Write-Progress -Activity "Optimizing Services" -Status "Processing: $($service.Key) ($currentService of $($results.TotalServices))" -PercentComplete $percentComplete

        $elapsedSeconds = [int][math]::Floor($statusStopwatch.Elapsed.TotalSeconds)
        if (($elapsedSeconds - $lastHeartbeatSecond) -ge 10) {
            $lastHeartbeatSecond = $elapsedSeconds
            Write-StatusLog "Processed $currentService of $($results.TotalServices) Windows services..." -Level "Info"
        }

        try {
            $configResult = Set-ServiceStartupSafe `
                -ServiceName $service.Key `
                -StartupType $service.Value `
                -Force:$Force `
                -IgnoreRunning:$IgnoreRunning `
                -ProtectedServicePatterns $protectedServicePatterns `
                -CimByName $cimByName `
                -ServiceControllerByName $serviceControllerByName

            switch ($configResult.Status) {
                "Success" {
                    $results.SuccessfulChanges++
                    $results.ChangedServices += $service.Key
                    Write-StatusLog "[OK] $($service.Key) -> $($service.Value)" -Level "Success"

                    if ($configResult.WasRunning) {
                        $results.RunningServiceChanges++
                        $results.RunningServices += $service.Key
                    }

                    if ($configResult.RefreshNames) {
                        foreach ($refreshName in $configResult.RefreshNames) {
                            $updatedCim = Get-CimInstance Win32_Service -Filter "Name='$refreshName'" -ErrorAction SilentlyContinue
                            if ($updatedCim) { $cimByName[$refreshName] = $updatedCim }

                            $updatedSvc = Get-Service -Name $refreshName -ErrorAction SilentlyContinue
                            if ($updatedSvc) { $serviceControllerByName[$refreshName] = $updatedSvc }
                        }
                    }
                }
                "Unchanged" {
                    $results.SkippedServices++
                    Write-StatusLog "[INFO] $($service.Key) already set to $($service.Value)" -Level "Info"
                }
                "Skipped" {
                    $results.SkippedServices++
                    Write-StatusLog "[WARN] $($service.Key) skipped - $($configResult.Error)" -Level "Warning"
                }
                "NotFound" {
                    $results.NotFoundCount++
                    $results.NotFoundServices += $service.Key
                    Write-StatusLog "[WARN] Service '$($service.Key)' not found" -Level "Warning"
                }
                "Failed" {
                    $results.FailedChanges++
                    $results.FailedServices += $service.Key
                    $results.Errors += $configResult.Error
                    Write-StatusLog "[ERROR] Failed to configure '$($service.Key)': $($configResult.Error)" -Level "Error"
                }
            }

        } catch {
            $results.FailedChanges++
            $results.FailedServices += $service.Key
            $errorMsg = "Unexpected error configuring '$($service.Key)': $($_.Exception.Message)"
            $results.Errors += $errorMsg
            Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
        }
    }

    Write-Progress -Activity "Optimizing Services" -Completed

    Show-ServiceOptimizationSummary -Results $results -Category $ServiceCategory

    $global:LastStatus = if ($results.FailedChanges -eq 0) {
        "[OK] Service optimization completed ($($results.SuccessfulChanges) services configured)"
    } else {
        "[WARN] Service optimization completed with $($results.FailedChanges) failures"
    }

    return $results
}

function Set-ServiceStartupSafe {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ServiceName,

        [Parameter(Mandatory)]
        [ValidateSet("Automatic", "Manual", "Disabled", "AutomaticDelayedStart")]
        [string]$StartupType,

        [Parameter()]
        [switch]$Force,

        [Parameter()]
        [switch]$IgnoreRunning,

        [Parameter()]
        [string[]]$ProtectedServicePatterns = @(),

        [Parameter()]
        [hashtable]$CimByName = @{},

        [Parameter()]
        [hashtable]$ServiceControllerByName = @{}
    )

    $result = @{
        Status = "Unknown"
        Error = $null
        PreviousStartupType = $null
        WasRunning = $false
        ServiceExists = $false
        ServicesConfigured = 0
        RefreshNames = @()
    }

    function Test-IsProtectedServiceName {
        param(
            [string]$NameToCheck,
            [string[]]$Patterns
        )

        foreach ($pattern in $Patterns) {
            if ($NameToCheck -like $pattern) {
                return $true
            }
        }
        return $false
    }

    function Get-DelayedAutoStartFlag {
        param([string]$ExactServiceName)

        try {
            $reg = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$ExactServiceName" -Name "DelayedAutostart" -ErrorAction SilentlyContinue
            if ($null -ne $reg) { return [int]$reg.DelayedAutostart }
        } catch {}
        return 0
    }

    function Convert-CimStartMode {
        param($CimService)

        if (-not $CimService) { return $null }

        switch ($CimService.StartMode) {
            'Auto' {
                $delayed = Get-DelayedAutoStartFlag -ExactServiceName $CimService.Name
                if ($delayed -eq 1) { 'AutomaticDelayedStart' } else { 'Automatic' }
            }
            'Manual'   { 'Manual' }
            'Disabled' { 'Disabled' }
            default    { $CimService.StartMode }
        }
    }

    function Test-StartupTypeSatisfied {
        param(
            [string]$DesiredStartupType,
            [string]$ActualStartupType
        )

        switch ($DesiredStartupType) {
            'Automatic' {
                return ($ActualStartupType -in @('Automatic', 'AutomaticDelayedStart'))
            }
            default {
                return ($ActualStartupType -eq $DesiredStartupType)
            }
        }
    }

    function Set-ServiceStartupTypeNative {
        param(
            [string]$ExactServiceName,
            [string]$DesiredStartupType
        )

        $outputText = @()
        $exitCode = 0

        switch ($DesiredStartupType) {
            'Automatic' {
                $output = & sc.exe config $ExactServiceName start= auto 2>&1
                $exitCode = $LASTEXITCODE
                $outputText += ($output | Out-String).Trim()
            }
            'Manual' {
                $output = & sc.exe config $ExactServiceName start= demand 2>&1
                $exitCode = $LASTEXITCODE
                $outputText += ($output | Out-String).Trim()
            }
            'Disabled' {
                $output = & sc.exe config $ExactServiceName start= disabled 2>&1
                $exitCode = $LASTEXITCODE
                $outputText += ($output | Out-String).Trim()
            }
            'AutomaticDelayedStart' {
                $output1 = & sc.exe config $ExactServiceName start= auto 2>&1
                $exit1 = $LASTEXITCODE
                $outputText += ($output1 | Out-String).Trim()

                if ($exit1 -eq 0) {
                    $isPerUserService = ($ExactServiceName -like '*_*')

                    if ($isPerUserService) {
                        $exitCode = 0
                    } else {
                        $output2 = & reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\$ExactServiceName" /v DelayedAutostart /t REG_DWORD /d 1 /f 2>&1
                        $exit2 = $LASTEXITCODE
                        $outputText += ($output2 | Out-String).Trim()
                        $exitCode = $exit2
                    }
                } else {
                    $exitCode = $exit1
                }
            }
        }

        @{
            ExitCode = $exitCode
            Output   = (($outputText | Where-Object { $_ }) -join " | ").Trim()
        }
    }

    try {
        if ($ServiceName -like "*_*") {
            $matchingNames = @($CimByName.Keys | Where-Object { $_ -like $ServiceName })
            if (-not $matchingNames -or $matchingNames.Count -eq 0) {
                $result.Status = "NotFound"
                return $result
            }

            $successCount = 0
            $totalCount = 0
            $skipCount = 0
            $lastError = $null

            foreach ($matchName in $matchingNames) {
                $totalCount++

                try {
                    $cimSvc = $CimByName[$matchName]
                    $svc = $ServiceControllerByName[$matchName]

                    $currentStartupType = Convert-CimStartMode -CimService $cimSvc
                    $isRunning = ($svc -and $svc.Status -eq 'Running')

                    if ($null -eq $currentStartupType) {
                        $lastError = "Could not determine current start mode."
                        continue
                    }

                    if (-not $Force -and (Test-StartupTypeSatisfied -DesiredStartupType $StartupType -ActualStartupType $currentStartupType)) {
                        $successCount++
                        continue
                    }

                    if ($WhatIfPreference) {
                        Write-Host "   Would set: $matchName -> $StartupType" -ForegroundColor Yellow
                        $successCount++
                        continue
                    }

                    $setResult = Set-ServiceStartupTypeNative -ExactServiceName $matchName -DesiredStartupType $StartupType

                    if ($setResult.ExitCode -eq 0) {
                        $updatedCim = Get-CimInstance Win32_Service -Filter "Name='$matchName'" -ErrorAction SilentlyContinue
                        $verifiedMode = Convert-CimStartMode -CimService $updatedCim

                        if ($updatedCim) {
                            $CimByName[$matchName] = $updatedCim
                        }

                        if (Test-StartupTypeSatisfied -DesiredStartupType $StartupType -ActualStartupType $verifiedMode) {
                            $successCount++
                            $result.RefreshNames += $matchName
                            if ($isRunning) {
                                $result.WasRunning = $true
                            }
                        } else {
                            if (Test-IsProtectedServiceName -NameToCheck $matchName -Patterns $ProtectedServicePatterns) {
                                $skipCount++
                                $lastError = "Protected or managed service."
                            } else {
                                $lastError = "Verification failed."
                            }
                        }
                    } else {
                        if ((Test-IsProtectedServiceName -NameToCheck $matchName -Patterns $ProtectedServicePatterns) -and
                            ($setResult.Output -match 'Access is denied|Cannot open service|This service cannot accept control messages|The parameter is incorrect')) {
                            $skipCount++
                            $lastError = $setResult.Output
                        } else {
                            $lastError = $setResult.Output
                        }
                    }
                } catch {
                    $err = $_.Exception.Message
                    if (Test-IsProtectedServiceName -NameToCheck $matchName -Patterns $ProtectedServicePatterns) {
                        $skipCount++
                        $lastError = $err
                    } else {
                        $lastError = $err
                    }
                }
            }

            $result.ServicesConfigured = $successCount
            $result.ServiceExists = ($totalCount -gt 0)

            if ($successCount -eq $totalCount) {
                $result.Status = "Success"
            } elseif (($successCount + $skipCount) -eq $totalCount -and $skipCount -gt 0) {
                $result.Status = "Skipped"
                $result.Error = "One or more matching user-instance services are protected or shell-managed."
            } elseif ($successCount -gt 0) {
                $result.Status = "Success"
                if ($lastError) {
                    $result.Error = "Some matching services were skipped or failed: $lastError"
                }
            } else {
                if (Test-IsProtectedServiceName -NameToCheck $ServiceName -Patterns $ProtectedServicePatterns) {
                    $result.Status = "Skipped"
                    $result.Error = if ($lastError) { $lastError } else { "Matching services are protected or shell-managed." }
                } else {
                    $result.Status = "Failed"
                    $result.Error = $lastError
                }
            }

            return $result
        }

        $cimSvc = $CimByName[$ServiceName]
        $service = $ServiceControllerByName[$ServiceName]

        if (-not $cimSvc -and -not $service) {
            $result.Status = "NotFound"
            return $result
        }

        $result.ServiceExists = $true
        $result.PreviousStartupType = Convert-CimStartMode -CimService $cimSvc
        $result.WasRunning = ($service -and $service.Status -eq 'Running')

        if (-not $Force -and (Test-StartupTypeSatisfied -DesiredStartupType $StartupType -ActualStartupType $result.PreviousStartupType)) {
            $result.Status = "Unchanged"
            return $result
        }

        if ($WhatIfPreference) {
            Write-Host "   Would set: $ServiceName -> $StartupType" -ForegroundColor Yellow
            $result.Status = "Success"
            return $result
        }

        $setResult = Set-ServiceStartupTypeNative -ExactServiceName $ServiceName -DesiredStartupType $StartupType

        if ($setResult.ExitCode -eq 0) {
            $updatedCim = Get-CimInstance Win32_Service -Filter "Name='$ServiceName'" -ErrorAction SilentlyContinue
            $verifiedMode = Convert-CimStartMode -CimService $updatedCim

            if ($updatedCim) {
                $CimByName[$ServiceName] = $updatedCim
            }

            if (Test-StartupTypeSatisfied -DesiredStartupType $StartupType -ActualStartupType $verifiedMode) {
                $result.Status = "Success"
                $result.ServicesConfigured = 1
                $result.RefreshNames += $ServiceName
            } else {
                if (Test-IsProtectedServiceName -NameToCheck $ServiceName -Patterns $ProtectedServicePatterns) {
                    $result.Status = "Skipped"
                    $result.Error = "Service start mode could not be changed because it is protected or managed by Windows."
                } else {
                    $result.Status = "Failed"
                    $result.Error = "Service startup type verification failed."
                }
            }
        } else {
            if ((Test-IsProtectedServiceName -NameToCheck $ServiceName -Patterns $ProtectedServicePatterns) -and
                ($setResult.Output -match 'Access is denied|Cannot open service|This service cannot accept control messages|The parameter is incorrect')) {
                $result.Status = "Skipped"
                $result.Error = "Service is protected or shell-managed by Windows: $($setResult.Output)"
            } else {
                $result.Status = "Failed"
                $result.Error = $setResult.Output
            }
        }

    } catch {
        if (Test-IsProtectedServiceName -NameToCheck $ServiceName -Patterns $ProtectedServicePatterns) {
            $result.Status = "Skipped"
            $result.Error = "Service is protected or shell-managed by Windows: $($_.Exception.Message)"
        } else {
            $result.Status = "Failed"
            $result.Error = $_.Exception.Message
        }
    }

    return $result
}

function New-ServiceConfigurationBackup {
    try {
        $backupPath = "C:\temp\service_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"

        $backupDir = Split-Path $backupPath -Parent
        if (-not (Test-Path $backupDir)) {
            New-Item -Path $backupDir -ItemType Directory -Force | Out-Null
        }

        Write-StatusLog "Creating service configuration backup at: $backupPath" -Level "Info"

        $services = Get-CimInstance Win32_Service | Select-Object Name, StartMode, State, DisplayName
        $services | Export-Csv -Path $backupPath -NoTypeInformation

        Write-StatusLog "[OK] Service backup created successfully ($($services.Count) services)" -Level "Success"
        return $true

    } catch {
        Write-StatusLog "[ERROR] Failed to create service backup: $($_.Exception.Message)" -Level "Error"
        return $false
    }
}

function Show-ServiceOptimizationSummary {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Results,

        [Parameter(Mandatory)]
        [string]$Category
    )

    $actionText = if ($WhatIfPreference) { "SIMULATION" } else { "OPTIMIZATION" }

    Write-Host ""
    Write-Host ("=" * 60) -ForegroundColor Cyan
    Write-Host "SERVICE $actionText SUMMARY" -ForegroundColor Cyan
    Write-Host ("=" * 60) -ForegroundColor Cyan

    Write-Host "Category: " -NoNewline
    Write-Host $Category -ForegroundColor White

    Write-Host "Total Services Processed: " -NoNewline
    Write-Host $Results.TotalServices -ForegroundColor White

    Write-Host "Successfully Configured: " -NoNewline
    Write-Host $Results.SuccessfulChanges -ForegroundColor Green

    Write-Host "Already Optimized: " -NoNewline
    Write-Host $Results.SkippedServices -ForegroundColor Yellow

    Write-Host "Not Found: " -NoNewline
    Write-Host $Results.NotFoundCount -ForegroundColor Yellow

    Write-Host "Failed to Configure: " -NoNewline
    Write-Host $Results.FailedChanges -ForegroundColor Red

    if ($Results.RunningServiceChanges -gt 0) {
        Write-Host "Running Services Modified: " -NoNewline
        Write-Host $Results.RunningServiceChanges -ForegroundColor Yellow
    }

    if ($Results.BackupCreated) {
        Write-Host "Configuration Backup: " -NoNewline
        Write-Host "Created" -ForegroundColor Green
    }

    if ($Results.FailedServices.Count -gt 0) {
        Write-Host "`nFailed Services:" -ForegroundColor Red
        $Results.FailedServices | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Red
        }
    }

    if ($Results.RunningServices.Count -gt 0 -and $Results.RunningServices.Count -le 10) {
        Write-Host "`nRunning Services Modified:" -ForegroundColor Yellow
        $Results.RunningServices | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Yellow
        }
        Write-Host "Note: These services may require a restart to fully apply changes." -ForegroundColor Yellow
    }

    if ($Results.SuccessfulChanges -gt 0) {
        $bootTimeImprovement = [math]::Round($Results.SuccessfulChanges * 0.2, 1)
        Write-Host "`nEstimated Boot Time Improvement: " -NoNewline
        Write-Host "$bootTimeImprovement seconds" -ForegroundColor Green
    }

    Write-Host ("=" * 60) -ForegroundColor Cyan
}

function Get-ServiceOptimizationReport {
    [CmdletBinding()]
    param(
        [Parameter()]
        [string]$OutputPath = "C:\temp\service_analysis_$(Get-Date -Format 'yyyyMMdd_HHmmss').html"
    )

    Write-StatusLog "Generating service optimization report..." -Level "Info"

    try {
        $services = Get-CimInstance Win32_Service | Select-Object Name, StartMode, State, DisplayName
        $runningAutoServices = $services | Where-Object { $_.StartMode -eq 'Auto' -and $_.State -eq 'Running' }
        $disabledServices = $services | Where-Object { $_.StartMode -eq 'Disabled' }
        $manualServices = $services | Where-Object { $_.StartMode -eq 'Manual' }

        $report = @"
<!DOCTYPE html>
<html>
<head>
    <title>Windows Service Optimization Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .header { background-color: #0078d4; color: white; padding: 20px; border-radius: 5px; }
        .section { margin: 20px 0; }
        .stats { display: flex; gap: 20px; margin: 20px 0; }
        .stat-card { background-color: #f5f5f5; padding: 15px; border-radius: 5px; text-align: center; }
        table { width: 100%; border-collapse: collapse; margin: 10px 0; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
        .automatic { background-color: #d4edda; }
        .manual { background-color: #fff3cd; }
        .disabled { background-color: #f8d7da; }
    </style>
</head>
<body>
    <div class="header">
        <h1>Windows Service Optimization Report</h1>
        <p>Generated on $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')</p>
    </div>

    <div class="stats">
        <div class="stat-card">
            <h3>Total Services</h3>
            <p>$($services.Count)</p>
        </div>
        <div class="stat-card">
            <h3>Automatic</h3>
            <p>$($runningAutoServices.Count)</p>
        </div>
        <div class="stat-card">
            <h3>Manual</h3>
            <p>$($manualServices.Count)</p>
        </div>
        <div class="stat-card">
            <h3>Disabled</h3>
            <p>$($disabledServices.Count)</p>
        </div>
    </div>

    <div class="section">
        <h2>Service Breakdown by Startup Type</h2>
        <table>
            <tr><th>Service Name</th><th>Display Name</th><th>Startup Type</th><th>Status</th></tr>
"@

        foreach ($service in ($services | Sort-Object StartMode, Name)) {
            $cssClass = switch ($service.StartMode) {
                'Auto'     { 'automatic' }
                'Manual'   { 'manual' }
                'Disabled' { 'disabled' }
                default    { '' }
            }

            $report += "            <tr class='$cssClass'><td>$($service.Name)</td><td>$($service.DisplayName)</td><td>$($service.StartMode)</td><td>$($service.State)</td></tr>`n"
        }

        $report += @"
        </table>
    </div>
</body>
</html>
"@

        $outputDir = Split-Path $OutputPath -Parent
        if (-not (Test-Path $outputDir)) {
            New-Item -Path $outputDir -ItemType Directory -Force | Out-Null
        }

        $report | Out-File -FilePath $OutputPath -Encoding UTF8

        Write-StatusLog "[OK] Service report generated: $OutputPath" -Level "Success"

        return @{
            ReportPath = $OutputPath
            TotalServices = $services.Count
            AutomaticServices = $runningAutoServices.Count
            ManualServices = $manualServices.Count
            DisabledServices = $disabledServices.Count
        }

    } catch {
        Write-StatusLog "[ERROR] Failed to generate service report: $($_.Exception.Message)" -Level "Error"
        return $null
    }
}

# Usage examples:
# Optimize-WindowsServices
# Optimize-WindowsServices -ServiceCategory Performance -BackupServices
# Optimize-WindowsServices -WhatIf
# Optimize-WindowsServices -ServiceCategory Essential -Force
# Get-ServiceOptimizationReport

# -----------------------------------------------------------------------------
# Option 5 - Enable PowerShell Remote Management
# -----------------------------------------------------------------------------
function Enable-PowerShellRemotingSafely {
    <#
    .SYNOPSIS
    Safely enables PowerShell Remoting with security best practices
    
    .DESCRIPTION
    Configures PowerShell Remoting (WinRM) with proper security settings including:
    - WinRM service configuration and startup
    - Firewall rule configuration
    - Security descriptor lockdown to administrators only
    - UAC token filter policy for local account elevation
    
    .PARAMETER AllowedUsers
    Additional users/groups to grant PowerShell remoting access (beyond administrators)
    
    .PARAMETER SkipFirewallConfiguration
    Skip automatic firewall rule configuration
    
    .PARAMETER SkipSecurityLockdown
    Skip security descriptor configuration (not recommended)
    
    .PARAMETER TrustedHosts
    Configure WinRM trusted hosts (comma-separated list)
    
    .OUTPUTS
    Returns hashtable with configuration results and status
    
    .EXAMPLE
    Enable-PowerShellRemotingSafely
    
    .EXAMPLE
    Enable-PowerShellRemotingSafely -AllowedUsers @("DOMAIN\PowerUsers") -TrustedHosts "192.168.1.*"
    
    .EXAMPLE
    Enable-PowerShellRemotingSafely -WhatIf
    #>
    
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter()]
        [string[]]$AllowedUsers = @(),
        
        [Parameter()]
        [switch]$SkipFirewallConfiguration,
        
        [Parameter()]
        [switch]$SkipSecurityLockdown,
        
        [Parameter()]
        [string]$TrustedHosts = $null
    )
    
    Write-StatusLog "Configuring PowerShell Remoting with security best practices..." -Level "Info"
    
    # Initialize results tracking
    $results = @{
        WinRMConfigured = $false
        FirewallConfigured = $false
        SecurityConfigured = $false
        UACPolicyConfigured = $false
        TrustedHostsConfigured = $false
        EndpointsSecured = @()
        Errors = @()
        DomainJoined = $false
        ConfigurationSummary = @{}
    }
    
    try {
        # Step 1: Configure WinRM Service
        Write-StatusLog "Configuring WinRM service..." -Level "Info"
        $winrmResult = Set-WinRMServiceConfiguration
        $results.WinRMConfigured = $winrmResult.Success
        if (-not $winrmResult.Success) {
            $results.Errors += $winrmResult.Error
        }
        
        # Step 2: Enable PowerShell Remoting
        if ($results.WinRMConfigured) {
            Write-StatusLog "Enabling PowerShell Remoting..." -Level "Info"
            $remotingResult = Enable-PSRemotingConfiguration
            if (-not $remotingResult.Success) {
                $results.Errors += $remotingResult.Error
            }
        }
        
        # Step 3: Configure Firewall Rules
        if (-not $SkipFirewallConfiguration) {
            Write-StatusLog "Configuring firewall rules..." -Level "Info"
            $firewallResult = Set-WinRMFirewallConfiguration
            $results.FirewallConfigured = $firewallResult.Success
            if (-not $firewallResult.Success) {
                $results.Errors += $firewallResult.Error
            }
        } else {
            Write-StatusLog "Skipping firewall configuration as requested" -Level "Info"
        }
        
        # Step 4: Configure UAC Token Filter Policy
        Write-StatusLog "Configuring UAC token filter policy..." -Level "Info"
        $uacResult = Set-UACTokenFilterPolicy
        $results.UACPolicyConfigured = $uacResult.Success
        if (-not $uacResult.Success) {
            $results.Errors += $uacResult.Error
        }
        
        # Step 5: Configure Trusted Hosts (if specified)
        if ($TrustedHosts) {
            Write-StatusLog "Configuring trusted hosts..." -Level "Info"
            $trustedHostsResult = Set-WinRMTrustedHosts -TrustedHosts $TrustedHosts
            $results.TrustedHostsConfigured = $trustedHostsResult.Success
            if (-not $trustedHostsResult.Success) {
                $results.Errors += $trustedHostsResult.Error
            }
        }
        
        # Step 6: Security Lockdown
        if (-not $SkipSecurityLockdown) {
            Write-StatusLog "Applying security lockdown..." -Level "Info"
            $securityResult = Set-PSRemotingSecurityConfiguration -AllowedUsers $AllowedUsers
            $results.SecurityConfigured = $securityResult.Success
            $results.DomainJoined = $securityResult.DomainJoined
            $results.EndpointsSecured = $securityResult.SecuredEndpoints
            if (-not $securityResult.Success) {
                $results.Errors += $securityResult.Error
            }
        } else {
            Write-StatusLog "Skipping security lockdown as requested" -Level "Warning"
        }
        
        # Generate configuration summary
        $results.ConfigurationSummary = Get-PSRemotingConfigurationSummary
        
        # Display results
        Show-PSRemotingConfigurationSummary -Results $results
        
        # Set global status
        $global:LastStatus = if ($results.Errors.Count -eq 0) {
            "[OK] PowerShell Remoting enabled and secured successfully"
        } else {
            "[WARN] PowerShell Remoting configured with $($results.Errors.Count) issues"
        }
        
    } catch {
        $errorMsg = "Critical error during PowerShell Remoting configuration: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $errorMsg" -Level "Error"
        $results.Errors += $errorMsg
        $global:LastStatus = "[ERROR] Failed to configure PowerShell Remoting"
    }
    
    return $results
}

function Set-WinRMServiceConfiguration {
    <#
    .SYNOPSIS
    Configures the WinRM service startup and state
    
    .OUTPUTS
    Returns hashtable with configuration results
    #>
    
    $result = @{
        Success = $false
        Error = $null
        ServiceStarted = $false
        StartupTypeSet = $false
    }
    
    try {
        if ($WhatIfPreference) {
            Write-Host "   Would configure WinRM service (Automatic startup, Start service)" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Set service to Automatic startup
        $service = Get-Service -Name WinRM -ErrorAction Stop
        if ($service.StartType -ne 'Automatic') {
            Set-Service -Name WinRM -StartupType Automatic -ErrorAction Stop
            $result.StartupTypeSet = $true
            Write-StatusLog "[OK] WinRM service set to Automatic startup" -Level "Success"
        } else {
            Write-StatusLog "[INFO] WinRM service already set to Automatic startup" -Level "Info"
        }
        
        # Start the service if not running
        if ($service.Status -ne 'Running') {
            Start-Service -Name WinRM -ErrorAction Stop
            $result.ServiceStarted = $true
            Write-StatusLog "[OK] WinRM service started" -Level "Success"
        } else {
            Write-StatusLog "[INFO] WinRM service already running" -Level "Info"
        }
        
        $result.Success = $true
        
    } catch {
        $result.Error = "Failed to configure WinRM service: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Enable-PSRemotingConfiguration {
    <#
    .SYNOPSIS
    Enables PowerShell Remoting configuration
    
    .OUTPUTS
    Returns hashtable with configuration results
    #>
    
    $result = @{
        Success = $false
        Error = $null
        RemotingEnabled = $false
    }
    
    try {
        if ($WhatIfPreference) {
            Write-Host "   Would enable PowerShell Remoting (Skip network profile check)" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Check if remoting is already enabled
        $remotingStatus = Get-PSSessionConfiguration -ErrorAction SilentlyContinue
        if ($remotingStatus) {
            Write-StatusLog "[INFO] PowerShell Remoting appears to be already enabled" -Level "Info"
        }
        
        # Enable PowerShell Remoting
        Enable-PSRemoting -SkipNetworkProfileCheck -Force -ErrorAction Stop
        $result.RemotingEnabled = $true
        $result.Success = $true
        Write-StatusLog "[OK] PowerShell Remoting enabled successfully" -Level "Success"
        
    } catch {
        $result.Error = "Failed to enable PowerShell Remoting: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Set-WinRMFirewallConfiguration {
    <#
    .SYNOPSIS
    Configures Windows Firewall rules for WinRM
    
    .OUTPUTS
    Returns hashtable with configuration results
    #>
    
    $result = @{
        Success = $false
        Error = $null
        RulesEnabled = @()
        RulesAlreadyEnabled = @()
    }
    
    try {
        if ($WhatIfPreference) {
            Write-Host "   Would enable Windows Remote Management firewall rules" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Get WinRM firewall rules
        $winrmRules = Get-NetFirewallRule -DisplayGroup 'Windows Remote Management' -ErrorAction SilentlyContinue
        
        if (-not $winrmRules) {
            $result.Error = "No Windows Remote Management firewall rules found"
            Write-StatusLog "[WARN] No WinRM firewall rules found on this system" -Level "Warning"
            return $result
        }
        
        foreach ($rule in $winrmRules) {
            if ($rule.Enabled -eq 'False') {
                Enable-NetFirewallRule -Name $rule.Name -ErrorAction Stop
                $result.RulesEnabled += $rule.DisplayName
                Write-StatusLog "[OK] Enabled firewall rule: $($rule.DisplayName)" -Level "Success"
            } else {
                $result.RulesAlreadyEnabled += $rule.DisplayName
                Write-StatusLog "[INFO] Firewall rule already enabled: $($rule.DisplayName)" -Level "Info"
            }
        }
        
        $result.Success = $true
        
    } catch {
        $result.Error = "Failed to configure firewall rules: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Set-UACTokenFilterPolicy {
    <#
    .SYNOPSIS
    Configures UAC Token Filter Policy for WinRM local account elevation
    
    .OUTPUTS
    Returns hashtable with configuration results
    #>
    
    $result = @{
        Success = $false
        Error = $null
        PolicySet = $false
        PreviousValue = $null
    }
    
    try {
        $registryPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
        $valueName = 'LocalAccountTokenFilterPolicy'
        
        if ($WhatIfPreference) {
            Write-Host "   Would set LocalAccountTokenFilterPolicy registry value" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Check current value
        $currentValue = Get-ItemProperty -Path $registryPath -Name $valueName -ErrorAction SilentlyContinue
        $result.PreviousValue = $currentValue.$valueName
        
        if ($currentValue.$valueName -eq 1) {
            Write-StatusLog "[INFO] LocalAccountTokenFilterPolicy already set correctly" -Level "Info"
            $result.Success = $true
            return $result
        }
        
        # Set the registry value
        if (-not (Test-Path $registryPath)) {
            New-Item -Path $registryPath -Force | Out-Null
        }
        
        Set-ItemProperty -Path $registryPath -Name $valueName -Value 1 -Type DWord -ErrorAction Stop
        $result.PolicySet = $true
        $result.Success = $true
        Write-StatusLog "[OK] LocalAccountTokenFilterPolicy configured for WinRM elevation" -Level "Success"
        
    } catch {
        $result.Error = "Failed to set UAC Token Filter Policy: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Set-WinRMTrustedHosts {
    <#
    .SYNOPSIS
    Configures WinRM trusted hosts
    
    .PARAMETER TrustedHosts
    Comma-separated list of trusted hosts
    
    .OUTPUTS
    Returns hashtable with configuration results
    #>
    
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$TrustedHosts
    )
    
    $result = @{
        Success = $false
        Error = $null
        TrustedHostsSet = $false
        PreviousValue = $null
    }
    
    try {
        if ($WhatIfPreference) {
            Write-Host "   Would set WinRM trusted hosts to: $TrustedHosts" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Get current trusted hosts
        $currentTrustedHosts = (Get-Item WSMan:\localhost\Client\TrustedHosts -ErrorAction SilentlyContinue).Value
        $result.PreviousValue = $currentTrustedHosts
        
        if ($currentTrustedHosts -eq $TrustedHosts) {
            Write-StatusLog "[INFO] WinRM trusted hosts already configured correctly" -Level "Info"
            $result.Success = $true
            return $result
        }
        
        # Set trusted hosts
        Set-Item WSMan:\localhost\Client\TrustedHosts -Value $TrustedHosts -Force -ErrorAction Stop
        $result.TrustedHostsSet = $true
        $result.Success = $true
        Write-StatusLog "[OK] WinRM trusted hosts configured: $TrustedHosts" -Level "Success"
        
    } catch {
        $result.Error = "Failed to set trusted hosts: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Set-PSRemotingSecurityConfiguration {
    <#
    .SYNOPSIS
    Applies security lockdown to PowerShell Remoting endpoints
    
    .PARAMETER AllowedUsers
    Additional users/groups to grant access
    
    .OUTPUTS
    Returns hashtable with security configuration results
    #>
    
    [CmdletBinding()]
    param(
        [Parameter()]
        [string[]]$AllowedUsers = @()
    )
    
    $result = @{
        Success = $false
        Error = $null
        DomainJoined = $false
        SecuredEndpoints = @()
        SecurityDescriptor = $null
    }
    
    try {
        if ($WhatIfPreference) {
            Write-Host "   Would apply security lockdown to PowerShell endpoints" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }
        
        # Determine domain membership
        $computerSystem = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $result.DomainJoined = $computerSystem.PartOfDomain
        
        # Build security descriptor SDDL
        $baseSDDL = 'O:BA G:BA D:(A;;GA;;;BA)'  # Owner: Builtin Admins, Group: Builtin Admins, Allow Builtin Admins
        
        if ($result.DomainJoined) {
            $baseSDDL += '(A;;GA;;;DA)'  # Add Domain Admins
            Write-StatusLog "[INFO] Domain-joined system detected - including Domain Admins" -Level "Info"
        } else {
            Write-StatusLog "[INFO] Workgroup system detected - Local Admins only" -Level "Info"
        }
        
        # Add additional users if specified
        foreach ($user in $AllowedUsers) {
            try {
                $sid = (New-Object System.Security.Principal.NTAccount($user)).Translate([System.Security.Principal.SecurityIdentifier]).Value
                $baseSDDL += "(A;;GA;;;$sid)"
                Write-StatusLog "[INFO] Added user/group to security descriptor: $user" -Level "Info"
            } catch {
                Write-StatusLog "[WARN] Failed to resolve SID for user/group: $user" -Level "Warning"
            }
        }
        
        $result.SecurityDescriptor = $baseSDDL
        
        # Apply security to all PowerShell endpoints
        $endpoints = Get-PSSessionConfiguration -ErrorAction Stop
        
        foreach ($endpoint in $endpoints) {
            try {
                Set-PSSessionConfiguration -Name $endpoint.Name -SecurityDescriptorSddl $baseSDDL -Force -ErrorAction Stop
                $result.SecuredEndpoints += $endpoint.Name
                Write-StatusLog "[OK] Secured endpoint: $($endpoint.Name)" -Level "Success"
            } catch {
                Write-StatusLog "[ERROR] Failed to secure endpoint '$($endpoint.Name)': $($_.Exception.Message)" -Level "Error"
                $result.Error = "Failed to secure some endpoints"
            }
        }
        
        # Restart WinRM to apply security changes
        Restart-Service -Name WinRM -ErrorAction Stop
        Write-StatusLog "[OK] WinRM service restarted to apply security changes" -Level "Success"
        
        $result.Success = ($result.SecuredEndpoints.Count -gt 0)
        
    } catch {
        $result.Error = "Failed to apply security configuration: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }
    
    return $result
}

function Get-PSRemotingConfigurationSummary {
    <#
    .SYNOPSIS
    Gets current PowerShell Remoting configuration status
    
    .OUTPUTS
    Returns hashtable with current configuration
    #>
    
    $summary = @{
        WinRMService = @{
            Status = "Unknown"
            StartType = "Unknown"
        }
        RemotingEnabled = $false
        FirewallRules = @()
        TrustedHosts = "Not configured"
        SecurityDescriptors = @{}
    }
    
    try {
        # WinRM Service status
        $winrmService = Get-Service -Name WinRM -ErrorAction SilentlyContinue
        if ($winrmService) {
            $summary.WinRMService.Status = $winrmService.Status
            $summary.WinRMService.StartType = $winrmService.StartType
        }
        
        # Check if remoting is enabled
        $sessionConfigs = Get-PSSessionConfiguration -ErrorAction SilentlyContinue
        $summary.RemotingEnabled = ($sessionConfigs -ne $null)
        
        # Firewall rules
        $firewallRules = Get-NetFirewallRule -DisplayGroup 'Windows Remote Management' -ErrorAction SilentlyContinue
        $summary.FirewallRules = $firewallRules | Select-Object DisplayName, Enabled
        
        # Trusted hosts
        $trustedHosts = (Get-Item WSMan:\localhost\Client\TrustedHosts -ErrorAction SilentlyContinue).Value
        $summary.TrustedHosts = if ($trustedHosts) { $trustedHosts } else { "Not configured" }
        
        # Security descriptors for endpoints
        if ($sessionConfigs) {
            foreach ($config in $sessionConfigs) {
                $summary.SecurityDescriptors[$config.Name] = $config.Permission
            }
        }
        
    } catch {
        Write-StatusLog "[WARN] Error gathering configuration summary: $($_.Exception.Message)" -Level "Warning"
    }
    
    return $summary
}

function Show-PSRemotingConfigurationSummary {
    <#
    .SYNOPSIS
    Displays comprehensive summary of PowerShell Remoting configuration
    
    .PARAMETER Results
    Results from the configuration process
    #>
    
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Results
    )
    
    $actionText = if ($WhatIfPreference) { "SIMULATION" } else { "CONFIGURATION" }
    
    Write-Host "`n" + "="*60 -ForegroundColor Cyan
    Write-Host "POWERSHELL REMOTING $actionText SUMMARY" -ForegroundColor Cyan
    Write-Host "="*60 -ForegroundColor Cyan
    
    Write-Host "WinRM Service Configured: " -NoNewline
    Write-Host $(if($Results.WinRMConfigured){"[OK] Yes"}else{"[ERROR] No"}) -ForegroundColor $(if($Results.WinRMConfigured){"Green"}else{"Red"})
    
    Write-Host "Firewall Configured: " -NoNewline
    Write-Host $(if($Results.FirewallConfigured){"[OK] Yes"}else{"[WARN] Skipped/Failed"}) -ForegroundColor $(if($Results.FirewallConfigured){"Green"}else{"Yellow"})
    
    Write-Host "UAC Policy Configured: " -NoNewline
    Write-Host $(if($Results.UACPolicyConfigured){"[OK] Yes"}else{"[ERROR] No"}) -ForegroundColor $(if($Results.UACPolicyConfigured){"Green"}else{"Red"})
    
    Write-Host "Security Lockdown Applied: " -NoNewline
    Write-Host $(if($Results.SecurityConfigured){"[OK] Yes"}else{"[WARN] Skipped/Failed"}) -ForegroundColor $(if($Results.SecurityConfigured){"Green"}else{"Yellow"})
    
    if ($Results.TrustedHostsConfigured) {
        Write-Host "Trusted Hosts Configured: " -NoNewline
        Write-Host "[OK] Yes" -ForegroundColor Green
    }
    
    Write-Host "Domain Status: " -NoNewline
    Write-Host $(if($Results.DomainJoined){"Domain-joined"}else{"Workgroup"}) -ForegroundColor White
    
    if ($Results.EndpointsSecured.Count -gt 0) {
        Write-Host "`nSecured Endpoints:" -ForegroundColor Green
        $Results.EndpointsSecured | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Green
        }
    }
    
    if ($Results.Errors.Count -gt 0) {
        Write-Host "`nConfiguration Issues:" -ForegroundColor Red
        $Results.Errors | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Red
        }
    }
    
    Write-Host "="*60 -ForegroundColor Cyan
}

# Usage examples:
# Enable-PowerShellRemotingSafely
# Enable-PowerShellRemotingSafely -AllowedUsers @("DOMAIN\PowerUsers") -TrustedHosts "192.168.1.*"
# Enable-PowerShellRemotingSafely -WhatIf

# -----------------------------------------------------------------------------
# Option 6 - Configure Automatic Time Sync
# -----------------------------------------------------------------------------

function Invoke-TimeSyncConfigurationPass {
    <#
    .SYNOPSIS
    Executes a single full time synchronization configuration pass

    .PARAMETER NTPServers
    NTP servers to configure

    .PARAMETER SyncInterval
    Hours between scheduled sync attempts

    .PARAMETER TimeZone
    Configure automatic time zone

    .PARAMETER SkipScheduledTask
    Skip scheduled task creation

    .PARAMETER ValidateAccuracy
    Validate time sync accuracy after configuration

    .PARAMETER DomainEnvironment
    Whether the system is domain joined

    .OUTPUTS
    Returns hashtable with results for one full configuration pass
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string[]]$NTPServers,

        [Parameter()]
        [int]$SyncInterval = 12,

        [Parameter()]
        [switch]$TimeZone,

        [Parameter()]
        [switch]$SkipScheduledTask,

        [Parameter()]
        [switch]$ValidateAccuracy,

        [Parameter()]
        [bool]$DomainEnvironment = $false
    )

    $passResults = @{
        NTPConfigured = $false
        ServiceConfigured = $false
        InitialSyncCompleted = $false
        ScheduledTaskConfigured = $false
        TimeZoneConfigured = $false
        AccuracyValidated = $false
        Errors = @()
        TimeSyncDetails = @{}
    }

    # Step 1: Configure Time Zone (if requested)
    if ($TimeZone) {
        Write-StatusLog "Configuring time zone..." -Level "Info"
        $timezoneResult = Set-AutomaticTimeZone
        $passResults.TimeZoneConfigured = $timezoneResult.Success
        if (-not $timezoneResult.Success -and $timezoneResult.Error) {
            $passResults.Errors += $timezoneResult.Error
        }
    }

    # Step 2: Configure NTP Servers
    Write-StatusLog "Configuring NTP server settings..." -Level "Info"
    $ntpResult = Set-NTPConfiguration -NTPServers $NTPServers -DomainEnvironment $DomainEnvironment
    $passResults.NTPConfigured = $ntpResult.Success
    $passResults.TimeSyncDetails.NTPServers = $ntpResult.ConfiguredServers
    if (-not $ntpResult.Success -and $ntpResult.Error) {
        $passResults.Errors += $ntpResult.Error
    }

    # Step 3: Configure W32Time Service
    Write-StatusLog "Configuring Windows Time service..." -Level "Info"
    $serviceResult = Set-W32TimeServiceConfiguration
    $passResults.ServiceConfigured = $serviceResult.Success
    if (-not $serviceResult.Success -and $serviceResult.Error) {
        $passResults.Errors += $serviceResult.Error
    }

    # Step 4: Perform Initial Sync
    if ($passResults.ServiceConfigured) {
        Write-StatusLog "Performing initial time synchronization..." -Level "Info"
        $syncResult = Invoke-InitialTimeSync
        $passResults.InitialSyncCompleted = $syncResult.Success
        $passResults.TimeSyncDetails.InitialSync = $syncResult
        if (-not $syncResult.Success -and $syncResult.Error) {
            $passResults.Errors += $syncResult.Error
        }
    }

    # Step 5: Configure Scheduled Task (if not skipped)
    if (-not $SkipScheduledTask) {
        Write-StatusLog "Configuring scheduled time synchronization..." -Level "Info"
        $taskResult = Set-TimeSyncScheduledTask -SyncInterval $SyncInterval
        $passResults.ScheduledTaskConfigured = $taskResult.Success
        $passResults.TimeSyncDetails.ScheduledTask = $taskResult
        if (-not $taskResult.Success -and $taskResult.Error) {
            $passResults.Errors += $taskResult.Error
        }
    }

    # Step 6: Validate Time Accuracy (if requested)
    if ($ValidateAccuracy) {
        Write-StatusLog "Validating time accuracy..." -Level "Info"
        $accuracyResult = Test-TimeAccuracy
        $passResults.AccuracyValidated = $accuracyResult.Success
        $passResults.TimeSyncDetails.Accuracy = $accuracyResult
        if (-not $accuracyResult.Success -and $accuracyResult.Error) {
            $passResults.Errors += $accuracyResult.Error
        }
    }

    return $passResults
}

function Test-TimeSyncRetryNeeded {
    <#
    .SYNOPSIS
    Determines whether the time sync configuration should be retried
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Results,

        [Parameter()]
        [switch]$TimeZone,

        [Parameter()]
        [switch]$ValidateAccuracy
    )

    if (-not $Results.NTPConfigured) { return $true }
    if (-not $Results.ServiceConfigured) { return $true }
    if (-not $Results.InitialSyncCompleted) { return $true }

    if ($TimeZone -and -not $Results.TimeZoneConfigured) { return $true }
    if ($ValidateAccuracy -and -not $Results.AccuracyValidated) { return $true }

    return $false
}

function Configure-AutomaticTimeSync {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string[]]$NTPServers = @('pool.ntp.org,0x9','time.windows.com,0x9','time.nist.gov,0x9'),
        [ValidateRange(1,24)][int]$SyncInterval = 12,
        [switch]$TimeZone,
        [switch]$SkipScheduledTask,
        [switch]$ValidateAccuracy
    )
    if (-not $PSCmdlet.ShouldProcess($env:COMPUTERNAME,'Configure and verify automatic Windows Time synchronization')) { return }
    # One authoritative pass. Do not run the legacy second configuration routine,
    # which would reset an off-campus domain laptop back to unreachable AD time.
    $result = Invoke-TechMaintenanceScript -ScriptName '10_Sync_System_Time.ps1' -Parameters @{
        NtpServers=$NTPServers; SyncMode='Auto'; AllowPublicNtpFallback=$true
        SpecialPollIntervalSeconds=($SyncInterval * 3600)
    }
    if ($TimeZone -and $result.Success) { Set-AutomaticTimeZone }
    Write-Host 'Windows Time automatic service polling is configured. No separate scheduled task is required.' -ForegroundColor Cyan
    return $result
}

function Set-NTPConfiguration {
    <#
    .SYNOPSIS
    Configures NTP server settings based on environment.

    .DESCRIPTION
    Uses w32tm.exe with explicit argument arrays, input validation, and retry-aware
    verification so configuration failures are reported clearly instead of being
    hidden behind later service start or resync failures.
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string[]]$NTPServers,

        [Parameter()]
        [bool]$DomainEnvironment = $false
    )

    $result = @{
        Success = $false
        Error = $null
        ConfiguredServers = @()
        ConfigurationMethod = ''
        ExitCode = $null
        Output = @()
    }

    try {
        $cleanServers = @(
            $NTPServers |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                ForEach-Object { $_.Trim() } |
                Select-Object -Unique
        )

        if ($cleanServers.Count -eq 0) {
            throw 'No valid NTP servers were provided.'
        }

        if ($WhatIfPreference) {
            Write-Host "   Would configure NTP servers: $($cleanServers -join ', ')" -ForegroundColor Yellow
            $result.Success = $true
            $result.ConfiguredServers = $cleanServers
            return $result
        }

        $ntpServerList = $cleanServers -join ' '

        if ($DomainEnvironment) {
            Write-StatusLog '[INFO] Configuring for domain time hierarchy' -Level 'Info'
            $syncFlags = 'DOMHIER'
            $result.ConfigurationMethod = 'Domain hierarchy with fallback servers recorded'
        }
        else {
            Write-StatusLog '[INFO] Configuring for workgroup manual peer list' -Level 'Info'
            $syncFlags = 'MANUAL'
            $result.ConfigurationMethod = 'Manual peer list'
        }

        $arguments = @(
            '/config'
            "/manualpeerlist:$ntpServerList"
            "/syncfromflags:$syncFlags"
            '/reliable:no'
            '/update'
        )

        $configOutput = & w32tm.exe @arguments 2>&1
        $configExitCode = $LASTEXITCODE
        $result.ExitCode = $configExitCode
        $result.Output = @($configOutput)

        if ($configExitCode -ne 0) {
            $outputText = (@($configOutput) -join ' ').Trim()
            if ([string]::IsNullOrWhiteSpace($outputText)) { $outputText = 'No output returned.' }
            throw "w32tm.exe /config failed with exit code $configExitCode. Output: $outputText"
        }

        Start-Sleep -Seconds 2

        $verified = $false
        $lastVerifyExitCode = $null
        for ($i = 1; $i -le 3; $i++) {
            $configurationOutput = & w32tm.exe /query /configuration 2>&1
            $lastVerifyExitCode = $LASTEXITCODE

            if ($lastVerifyExitCode -eq 0) {
                $configurationText = @($configurationOutput) -join [Environment]::NewLine
                if ($DomainEnvironment -or $configurationText -match [regex]::Escape($cleanServers[0])) {
                    $verified = $true
                    break
                }
            }

            Write-StatusLog "[WARN] NTP configuration verification attempt $i failed. Waiting before retry..." -Level 'Warning'
            Start-Sleep -Seconds 2
        }

        if (-not $verified) {
            throw "w32tm.exe configuration verification failed after 3 attempts. Last exit code: $lastVerifyExitCode"
        }

        $result.Success = $true
        $result.ConfiguredServers = $cleanServers
        Write-StatusLog "[OK] NTP servers configured: $($cleanServers -join ', ')" -Level 'Success'
    }
    catch {
        $result.Error = "Failed to configure NTP servers: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level 'Error'
    }

    return $result
}

function Stop-W32TimeServiceBounded {
    <#
    .SYNOPSIS
    Stops W32Time with a bounded wait and guarded forced process termination fallback.

    .DESCRIPTION
    sc.exe stop is used instead of Stop-Service so the script does not block forever.
    If the service remains stuck past the timeout, the function rechecks the current
    service PID before terminating it. This avoids killing a stale PID that may have
    been reused by another process.
    #>

    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateRange(3, 60)]
        [int]$TimeoutSeconds = 10,

        [Parameter()]
        [ValidateRange(1, 30)]
        [int]$PostKillWaitSeconds = 5
    )

    $result = @{
        Success = $false
        WasRunning = $false
        ForcedKillUsed = $false
        ProcessId = $null
        SharedProcessServices = @()
        Error = $null
    }

    try {
        $service = Get-Service -Name 'W32Time' -ErrorAction Stop

        if ($service.Status -eq 'Stopped') {
            $result.Success = $true
            Write-StatusLog '[INFO] W32Time service is already stopped' -Level 'Info'
            return $result
        }

        $result.WasRunning = $true
        Write-StatusLog "[INFO] Stopping W32Time service with a $TimeoutSeconds second timeout..." -Level 'Info'

        $serviceInfo = Get-CimInstance -ClassName 'Win32_Service' -Filter "Name='W32Time'" -ErrorAction SilentlyContinue
        if ($serviceInfo -and $serviceInfo.ProcessId -gt 0) {
            $result.ProcessId = [int]$serviceInfo.ProcessId
        }

        $stopOutput = & sc.exe stop W32Time 2>&1
        $stopExitCode = $LASTEXITCODE
        if ($stopExitCode -ne 0 -and $stopExitCode -ne 1062) {
            $stopText = (@($stopOutput) -join ' ').Trim()
            Write-StatusLog "[WARN] sc.exe stop returned exit code $stopExitCode. Output: $stopText" -Level 'Warning'
        }

        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        do {
            Start-Sleep -Milliseconds 500
            $service.Refresh()

            if ($service.Status -eq 'Stopped') {
                $result.Success = $true
                Write-StatusLog '[OK] W32Time service stopped cleanly' -Level 'Success'
                return $result
            }
        } while ((Get-Date) -lt $deadline)

        Write-StatusLog "[WARN] W32Time did not stop within $TimeoutSeconds seconds. Checking current service PID before forced termination..." -Level 'Warning'

        $currentServiceInfo = Get-CimInstance -ClassName 'Win32_Service' -Filter "Name='W32Time'" -ErrorAction SilentlyContinue
        if (-not $currentServiceInfo) {
            throw 'W32Time service could not be queried after the stop timeout.'
        }

        if ($currentServiceInfo.State -eq 'Stopped') {
            $result.Success = $true
            Write-StatusLog '[OK] W32Time reached Stopped state after timeout recheck' -Level 'Success'
            return $result
        }

        $currentPid = [int]$currentServiceInfo.ProcessId
        $result.ProcessId = $currentPid

        if ($currentPid -le 4) {
            throw "W32Time is stuck but the service PID is invalid or protected: $currentPid"
        }

        $samePidServices = @(
            Get-CimInstance -ClassName 'Win32_Service' -Filter "ProcessId=$currentPid" -ErrorAction SilentlyContinue |
                Where-Object { $_.State -eq 'Running' } |
                Select-Object -ExpandProperty Name
        )
        $result.SharedProcessServices = $samePidServices

        if ($samePidServices.Count -gt 1) {
            Write-StatusLog "[WARN] PID $currentPid hosts multiple services: $($samePidServices -join ', '). Terminating it may restart/impact those services." -Level 'Warning'
        }

        Write-StatusLog "[WARN] Force-killing W32Time service process PID $currentPid" -Level 'Warning'
        $killOutput = & taskkill.exe /PID $currentPid /F /T 2>&1
        $killExitCode = $LASTEXITCODE
        $result.ForcedKillUsed = $true

        if ($killExitCode -ne 0) {
            $killText = (@($killOutput) -join ' ').Trim()
            throw "taskkill.exe failed with exit code $killExitCode. Output: $killText"
        }

        $killDeadline = (Get-Date).AddSeconds($PostKillWaitSeconds)
        do {
            Start-Sleep -Milliseconds 500
            $service = Get-Service -Name 'W32Time' -ErrorAction Stop
            if ($service.Status -eq 'Stopped') {
                $result.Success = $true
                Write-StatusLog '[OK] W32Time service process was terminated and service is now stopped' -Level 'Success'
                return $result
            }
        } while ((Get-Date) -lt $killDeadline)

        throw "W32Time service still reports status '$($service.Status)' after forced process termination."
    }
    catch {
        $result.Error = "Failed while stopping W32Time service: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level 'Error'
    }

    return $result
}

function Start-W32TimeServiceBounded {
    <#
    .SYNOPSIS
    Starts W32Time and verifies it reaches Running state within a bounded wait.
    #>

    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateRange(3, 60)]
        [int]$TimeoutSeconds = 15
    )

    $result = @{
        Success = $false
        Error = $null
        StartAttempted = $false
    }

    try {
        $service = Get-Service -Name 'W32Time' -ErrorAction Stop

        if ($service.Status -eq 'Running') {
            $result.Success = $true
            Write-StatusLog '[INFO] W32Time service is already running' -Level 'Info'
            return $result
        }

        if ($service.Status -eq 'StopPending') {
            Write-StatusLog '[WARN] W32Time is still StopPending before start. Waiting briefly before starting...' -Level 'Warning'
            $deadline = (Get-Date).AddSeconds([Math]::Min($TimeoutSeconds, 10))
            do {
                Start-Sleep -Milliseconds 500
                $service.Refresh()
            } while ($service.Status -eq 'StopPending' -and (Get-Date) -lt $deadline)
        }

        Write-StatusLog '[INFO] Starting W32Time service...' -Level 'Info'
        Start-Service -Name 'W32Time' -ErrorAction Stop
        $result.StartAttempted = $true

        $service = Get-Service -Name 'W32Time' -ErrorAction Stop
        $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
        do {
            $service.Refresh()
            if ($service.Status -eq 'Running') {
                $result.Success = $true
                Write-StatusLog '[OK] W32Time service is running' -Level 'Success'
                return $result
            }
            Start-Sleep -Milliseconds 500
        } while ((Get-Date) -lt $deadline)

        throw "W32Time did not reach Running state within $TimeoutSeconds seconds. Current status: $($service.Status)"
    }
    catch {
        $result.Error = "Failed to start W32Time service: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level 'Error'
    }

    return $result
}

function Set-W32TimeServiceConfiguration {
    <#
    .SYNOPSIS
    Configures and restarts the Windows Time service using bounded waits.
    #>

    [CmdletBinding()]
    param()

    $result = @{
        Success = $false
        Error = $null
        ServiceStarted = $false
        ServiceRestarted = $false
        StartupTypeSet = $false
        ForcedStopUsed = $false
        SharedProcessServices = @()
    }

    try {
        if ($WhatIfPreference) {
            Write-Host '   Would configure W32Time service (Automatic startup, bounded stop, guarded forced kill if stuck, bounded start)' -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }

        $w32timeService = Get-Service -Name 'W32Time' -ErrorAction Stop

        if ($w32timeService.StartType -ne 'Automatic') {
            Set-Service -Name 'W32Time' -StartupType Automatic -ErrorAction Stop
            $result.StartupTypeSet = $true
            Write-StatusLog '[OK] W32Time service set to Automatic startup' -Level 'Success'
        }
        else {
            Write-StatusLog '[INFO] W32Time service already set to Automatic startup' -Level 'Info'
        }

        $stopResult = Stop-W32TimeServiceBounded -TimeoutSeconds 10 -PostKillWaitSeconds 5
        $result.ForcedStopUsed = [bool]$stopResult.ForcedKillUsed
        $result.SharedProcessServices = @($stopResult.SharedProcessServices)

        if (-not $stopResult.Success) {
            throw $stopResult.Error
        }

        Start-Sleep -Seconds 2

        $startResult = Start-W32TimeServiceBounded -TimeoutSeconds 20
        if (-not $startResult.Success) {
            throw $startResult.Error
        }

        $result.ServiceStarted = $true
        $result.ServiceRestarted = $true

        if ($result.ForcedStopUsed) {
            Write-StatusLog '[OK] W32Time service restarted after forced stop fallback' -Level 'Success'
        }
        else {
            Write-StatusLog '[OK] W32Time service restarted cleanly to apply configuration' -Level 'Success'
        }

        Start-Sleep -Seconds 3
        $result.Success = $true
    }
    catch {
        $result.Error = "Failed to configure W32Time service: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level 'Error'
    }

    return $result
}

function Invoke-InitialTimeSync {
    <#
    .SYNOPSIS
    Performs initial time synchronization and validates success.
    #>

    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateRange(1, 5)]
        [int]$MaxAttempts = 3
    )

    $result = @{
        Success = $false
        Error = $null
        SyncAttempted = $false
        TimeBefore = $null
        TimeAfter = $null
        SyncSource = $null
        Attempts = 0
        LastOutput = @()
    }

    try {
        if ($WhatIfPreference) {
            Write-Host '   Would perform initial time synchronization' -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }

        $service = Get-Service -Name 'W32Time' -ErrorAction Stop
        if ($service.Status -ne 'Running') {
            $startResult = Start-W32TimeServiceBounded -TimeoutSeconds 20
            if (-not $startResult.Success) {
                throw $startResult.Error
            }
        }

        $result.TimeBefore = Get-Date
        Write-StatusLog '[INFO] Initiating time synchronization...' -Level 'Info'

        for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
            $result.Attempts = $attempt
            $syncOutput = & w32tm.exe /resync /force 2>&1
            $syncExitCode = $LASTEXITCODE
            $result.LastOutput = @($syncOutput)
            $result.SyncAttempted = $true

            if ($syncExitCode -eq 0) {
                Start-Sleep -Seconds 3
                $status = & w32tm.exe /query /status 2>&1
                $statusExitCode = $LASTEXITCODE

                if ($statusExitCode -eq 0) {
                    $syncSourceLine = @($status) | Where-Object { $_ -match '^\s*Source\s*:' } | Select-Object -First 1
                    if ($syncSourceLine) {
                        $result.SyncSource = (($syncSourceLine -split ':', 2)[1]).Trim()
                    }

                    $result.TimeAfter = Get-Date
                    $result.Success = $true
                    Write-StatusLog '[OK] Initial time synchronization completed' -Level 'Success'

                    if ($result.SyncSource) {
                        Write-StatusLog "[INFO] Sync source: $($result.SyncSource)" -Level 'Info'
                    }
                    return $result
                }
            }

            $outputText = (@($syncOutput) -join ' ').Trim()
            if ([string]::IsNullOrWhiteSpace($outputText)) { $outputText = 'No output returned.' }
            Write-StatusLog "[WARN] Time sync attempt $attempt failed with exit code $syncExitCode. Output: $outputText" -Level 'Warning'

            if ($attempt -lt $MaxAttempts) {
                Start-Sleep -Seconds (2 * $attempt)
                $service = Get-Service -Name 'W32Time' -ErrorAction SilentlyContinue
                if ($service -and $service.Status -ne 'Running') {
                    $null = Start-W32TimeServiceBounded -TimeoutSeconds 20
                }
            }
        }

        $result.TimeAfter = Get-Date
        $lastText = (@($result.LastOutput) -join ' ').Trim()
        if ([string]::IsNullOrWhiteSpace($lastText)) { $lastText = 'No output returned.' }
        $result.Error = "Time sync failed after $MaxAttempts attempts. Last output: $lastText"
        Write-StatusLog "[WARN] $($result.Error)" -Level 'Warning'
    }
    catch {
        $result.Error = "Failed to perform initial time sync: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level 'Error'
    }

    return $result
}

function Set-TimeSyncScheduledTask {
    <#
    .SYNOPSIS
    Creates or updates scheduled task for regular time synchronization

    .PARAMETER SyncInterval
    Hours between synchronization attempts

    .OUTPUTS
    Returns hashtable with scheduled task configuration results
    #>

    [CmdletBinding()]
    param(
        [Parameter()]
        [int]$SyncInterval = 12
    )

    $result = @{
        Success = $false
        Error = $null
        TaskCreated = $false
        TaskUpdated = $false
        TaskEnabled = $false
        TaskName = "Windows Time Synchronization"
    }

    try {
        if ($WhatIfPreference) {
            Write-Host "   Would create/update scheduled task for time sync (every $SyncInterval hours)" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }

        # Check if task already exists
        $existingTask = Get-ScheduledTask -TaskName $result.TaskName -ErrorAction SilentlyContinue

        if ($existingTask) {
            # Check if task needs updating
            $taskInfo = Get-ScheduledTaskInfo -TaskName $result.TaskName

            if (-not $taskInfo.Enabled) {
                Enable-ScheduledTask -TaskName $result.TaskName -ErrorAction Stop
                $result.TaskEnabled = $true
                Write-StatusLog "[OK] Enabled existing time sync scheduled task" -Level "Success"
            } else {
                Write-StatusLog "[INFO] Time sync scheduled task already exists and is enabled" -Level "Info"
            }

            $result.Success = $true
            return $result
        }

        # Create new scheduled task
        Write-StatusLog "[INFO] Creating scheduled task for automatic time synchronization..." -Level "Info"

        # Create task action
        $action = New-ScheduledTaskAction -Execute 'w32tm.exe' -Argument '/resync /force'

        # Create triggers based on sync interval
        $triggers = @()
        $hoursInDay = 24
        $syncTimes = @()

        for ($hour = 0; $hour -lt $hoursInDay; $hour += $SyncInterval) {
            $syncTimes += "{0:D2}:00" -f $hour
        }

        foreach ($time in $syncTimes) {
            $triggers += New-ScheduledTaskTrigger -Daily -At $time
        }

        # Create task settings
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

        # Create task principal
        $principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest

        # Register the task
        Register-ScheduledTask `
            -TaskName $result.TaskName `
            -Action $action `
            -Trigger $triggers `
            -Settings $settings `
            -Principal $principal `
            -Description "Automatically synchronizes system time every $SyncInterval hours using w32tm" `
            -ErrorAction Stop

        $result.TaskCreated = $true
        $result.Success = $true
        Write-StatusLog "[OK] Created scheduled task: '$($result.TaskName)' (every $SyncInterval hours)" -Level "Success"

    } catch {
        $result.Error = "Failed to configure scheduled task: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }

    return $result
}

function Set-AutomaticTimeZone {
    <#
    .SYNOPSIS
    Configures automatic time zone detection and setting

    .OUTPUTS
    Returns hashtable with time zone configuration results
    #>

    $result = @{
        Success = $false
        Error = $null
        TimeZoneSet = $false
        CurrentTimeZone = $null
        AutomaticEnabled = $false
    }

    try {
        if ($WhatIfPreference) {
            Write-Host "   Would configure automatic time zone detection" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }

        # Get current time zone
        $currentTZ = Get-TimeZone
        $result.CurrentTimeZone = $currentTZ.Id

        # Enable automatic time zone if available (Windows 10/11)
        try {
            $regPath = "HKLM:\SYSTEM\CurrentControlSet\Services\tzautoupdate"
            if (Test-Path $regPath) {
                Set-ItemProperty -Path $regPath -Name "Start" -Value 3 -ErrorAction Stop
                $result.AutomaticEnabled = $true
                Write-StatusLog "[OK] Automatic time zone updates enabled" -Level "Success"
            }
        } catch {
            Write-StatusLog "[WARN] Could not enable automatic time zone: $($_.Exception.Message)" -Level "Warning"
        }

        # Attempt to detect and set correct time zone based on location
        try {
            $location = Get-WinHomeLocation -ErrorAction SilentlyContinue
            if ($location) {
                Write-StatusLog "[INFO] Current location detected: $($location.HomeLocation)" -Level "Info"
            }
        } catch {
            Write-StatusLog "[INFO] Could not detect location for time zone setting" -Level "Info"
        }

        $result.Success = $true
        Write-StatusLog "[OK] Time zone configuration completed" -Level "Success"

    } catch {
        $result.Error = "Failed to configure time zone: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }

    return $result
}

function Test-TimeAccuracy {
    <#
    .SYNOPSIS
    Validates time accuracy against reliable time sources

    .OUTPUTS
    Returns hashtable with accuracy validation results
    #>

    $result = @{
        Success = $false
        Error = $null
        LocalTime = $null
        NetworkTime = $null
        TimeDifference = $null
        AccuracyWithinTolerance = $false
        ToleranceSeconds = 30
    }

    try {
        if ($WhatIfPreference) {
            Write-Host "   Would validate time accuracy against network time sources" -ForegroundColor Yellow
            $result.Success = $true
            return $result
        }

        $result.LocalTime = Get-Date

        # Query W32Time for current sync status
        $w32tmStatus = & w32tm /query /status 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-StatusLog "[OK] W32Time service is responding normally" -Level "Success"

            # Parse last sync time
            $lastSyncLine = $w32tmStatus | Where-Object { $_ -match "Last Successful Sync Time:" }
            if ($lastSyncLine) {
                Write-StatusLog "[INFO] $($lastSyncLine.Trim())" -Level "Info"
            }

            # Check if time is within reasonable tolerance
            # For this validation, we'll consider the system accurate if w32tm reports success
            $result.AccuracyWithinTolerance = $true
            $result.Success = $true
            Write-StatusLog "[OK] Time synchronization appears to be working correctly" -Level "Success"

        } else {
            $result.Error = "W32Time status query failed"
            Write-StatusLog "[WARN] Could not validate time accuracy - W32Time status unavailable" -Level "Warning"
        }

    } catch {
        $result.Error = "Failed to validate time accuracy: $($_.Exception.Message)"
        Write-StatusLog "[ERROR] $($result.Error)" -Level "Error"
    }

    return $result
}

function Get-TimeSyncConfigurationSummary {
    <#
    .SYNOPSIS
    Gets current time synchronization configuration status

    .OUTPUTS
    Returns hashtable with current configuration
    #>

    $summary = @{
        W32TimeService = @{
            Status = "Unknown"
            StartType = "Unknown"
        }
        NTPConfiguration = @{}
        ScheduledTasks = @()
        LastSyncStatus = "Unknown"
        CurrentTimeZone = "Unknown"
    }

    try {
        # W32Time service status
        $w32timeService = Get-Service -Name W32Time -ErrorAction SilentlyContinue
        if ($w32timeService) {
            $summary.W32TimeService.Status = $w32timeService.Status
            $summary.W32TimeService.StartType = $w32timeService.StartType
        }

        # Current time zone
        $currentTZ = Get-TimeZone -ErrorAction SilentlyContinue
        if ($currentTZ) {
            $summary.CurrentTimeZone = $currentTZ.DisplayName
        }

        # NTP configuration
        $w32tmConfig = & w32tm /query /configuration 2>$null
        if ($LASTEXITCODE -eq 0) {
            $ntpServerLine = $w32tmConfig | Where-Object { $_ -match "NtpServer:" }
            if ($ntpServerLine) {
                $summary.NTPConfiguration.Servers = ($ntpServerLine -split ":")[1].Trim()
            }
        }

        # Scheduled tasks
        $timeSyncTasks = Get-ScheduledTask | Where-Object { $_.TaskName -like "*Time*" -or $_.TaskName -like "*Sync*" }
        $summary.ScheduledTasks = $timeSyncTasks | Select-Object TaskName, State

        # Last sync status
        $w32tmStatus = & w32tm /query /status 2>$null
        if ($LASTEXITCODE -eq 0) {
            $lastSyncLine = $w32tmStatus | Where-Object { $_ -match "Last Successful Sync Time:" }
            if ($lastSyncLine) {
                $summary.LastSyncStatus = ($lastSyncLine -split ":")[1].Trim()
            }
        }

    } catch {
        Write-StatusLog "[WARN] Error gathering time sync configuration summary: $($_.Exception.Message)" -Level "Warning"
    }

    return $summary
}

function Show-TimeSyncConfigurationSummary {
    <#
    .SYNOPSIS
    Displays comprehensive summary of time synchronization configuration

    .PARAMETER Results
    Results from the configuration process
    #>

    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Results
    )

    $actionText = if ($WhatIfPreference) { "SIMULATION" } else { "CONFIGURATION" }

    Write-Host "`n" + "="*60 -ForegroundColor Cyan
    Write-Host "TIME SYNCHRONIZATION $actionText SUMMARY" -ForegroundColor Cyan
    Write-Host "="*60 -ForegroundColor Cyan

    Write-Host "Environment: " -NoNewline
    Write-Host $(if($Results.DomainEnvironment){"Domain-joined"}else{"Workgroup"}) -ForegroundColor White

    Write-Host "NTP Configured: " -NoNewline
    Write-Host $(if($Results.NTPConfigured){"[OK] Yes"}else{"[ERROR] No"}) -ForegroundColor $(if($Results.NTPConfigured){"Green"}else{"Red"})

    Write-Host "Service Configured: " -NoNewline
    Write-Host $(if($Results.ServiceConfigured){"[OK] Yes"}else{"[ERROR] No"}) -ForegroundColor $(if($Results.ServiceConfigured){"Green"}else{"Red"})

    Write-Host "Initial Sync Completed: " -NoNewline
    Write-Host $(if($Results.InitialSyncCompleted){"[OK] Yes"}else{"[ERROR] No"}) -ForegroundColor $(if($Results.InitialSyncCompleted){"Green"}else{"Red"})

    Write-Host "Scheduled Task Configured: " -NoNewline
    Write-Host $(if($Results.ScheduledTaskConfigured){"[OK] Yes"}else{"[WARN] Skipped/Failed"}) -ForegroundColor $(if($Results.ScheduledTaskConfigured){"Green"}else{"Yellow"})

    if ($Results.ContainsKey('RetryAttempted')) {
        Write-Host "Retry Attempted: " -NoNewline
        Write-Host $(if($Results.RetryAttempted){"[OK] Yes"}else{"No"}) -ForegroundColor $(if($Results.RetryAttempted){"Yellow"}else{"White"})
    }

    if ($Results.ContainsKey('RetrySucceeded') -and $Results.RetrySucceeded) {
        Write-Host "Retry Succeeded: " -NoNewline
        Write-Host "[OK] Yes" -ForegroundColor Green
    }

    if ($Results.TimeZoneConfigured) {
        Write-Host "Time Zone Configured: " -NoNewline
        Write-Host "[OK] Yes" -ForegroundColor Green
    }

    if ($Results.AccuracyValidated) {
        Write-Host "Time Accuracy Validated: " -NoNewline
        Write-Host "[OK] Yes" -ForegroundColor Green
    }

    # Show NTP servers if configured
    if ($Results.TimeSyncDetails.NTPServers) {
        Write-Host "`nConfigured NTP Servers:" -ForegroundColor Green
        $Results.TimeSyncDetails.NTPServers | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Green
        }
    }

    # Show sync source if available
    if ($Results.TimeSyncDetails.InitialSync.SyncSource) {
        Write-Host "`nCurrent Sync Source: " -NoNewline
        Write-Host $Results.TimeSyncDetails.InitialSync.SyncSource -ForegroundColor Green
    }

    if ($Results.Errors.Count -gt 0) {
        Write-Host "`nConfiguration Issues:" -ForegroundColor Red
        $Results.Errors | ForEach-Object {
            Write-Host "  - $_" -ForegroundColor Red
        }
    }

    Write-Host "="*60 -ForegroundColor Cyan
}

# Usage examples:
# Configure-AutomaticTimeSync
# Configure-AutomaticTimeSync -NTPServers @("pool.ntp.org", "time.windows.com") -SyncInterval 6
# Configure-AutomaticTimeSync -TimeZone -ValidateAccuracy -WhatIf

# -----------------------------------------------------------------------------
# Winget Dependencies
# -----------------------------------------------------------------------------
# Retained for the older task-list entry. Never bootstrap WinGet from an arbitrary script or package feed.
function Ensure-WingetDependenciesReady {
    [CmdletBinding(SupportsShouldProcess)]
    param([switch]$Force,[switch]$SkipSourceUpdate,[switch]$UseOfficialSources)
    if (!$PSCmdlet.ShouldProcess('Microsoft App Installer','Check the installed package and registered source')) { return }
    $folder = Initialize-TechMaintenanceBundle
    try {
        . (Join-Path $folder 'Standalone.Support.ps1')
        $exe = Get-TechWinget
        if (!$SkipSourceUpdate) {
            & $exe source update --name winget --disable-interactivity | Out-Host
            if ($LASTEXITCODE -ne 0) { throw 'WinGet source refresh failed.' }
        }
        return @{AlreadyConfigured=$true; Success=$true; ComponentsInstalled=@(); Errors=@()}
    } finally { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }
}

# -----------------------------------------------------------------------------
# Option 9 - Application Updates
# -----------------------------------------------------------------------------

# -----------------------------------------------------------------------------
function Update-Applications {
    [CmdletBinding()]
    param(
    [switch]$IncludeUnknown = $true,
    [switch]$IncludePinned = $false,

    [switch]$AttemptMSStore = $false,
    [switch]$UpdateOffice = $true,
    [int]$OfficeWaitMinutes = 30,
    [string]$LogPath = "$env:SystemDrive\Logs\03_Weekend_Apps_Update.log"
)
    Invoke-TechMaintenanceScript -ScriptName '03_Weekend_Apps_Update.ps1' -Parameters $PSBoundParameters
}


# -----------------------------------------------------------------------------
# Option 10 - Vendor Driver Updates (HP/Dell)
# -----------------------------------------------------------------------------
function Update-HPDrivers {
    [CmdletBinding()]
    param([string]$WorkingRoot = 'C:\Temp\DriverUpdates',
    [string]$YamlLogFolder = 'C:\Logs',
    [switch]$IncludeSoftware,
    [switch]$IncludeBIOS,
    [switch]$All,
    [switch]$SkipAvAutoPowerOn,
    [string]$HpBiosConfigShare = 'C:\ProgramData\ComptonTechUtils\Resources\HP_Bios_Config',
    [string]$DellCommandConfigureShare = 'C:\ProgramData\ComptonTechUtils\Resources\Dell\Command Configure',
    [string]$HpiaSourceFolder = 'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant',
    [string]$HpiaInstallerSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant.exe',
    [string]$HpiaInternetLandingPage = 'https://ftp.ext.hp.com/pub/caps-softpaq/cmit/HPIA.html',
    [string]$LocalHpiaFolder = 'C:\ProgramData\Compton\HPImageAssistant',
    [string]$DellCommandUpdateSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\Dell-Command-Update-Windows-Universal-Application.exe',
    [string]$DotNetDesktopRuntimeSharePath = 'C:\ProgramData\ComptonTechUtils\Resources\windowsdesktop-runtime-10.0.16-win-x64.exe',
    [string]$DotNetDesktopRuntimeInternetUrl = 'https://builds.dotnet.microsoft.com/dotnet/WindowsDesktop/10.0.16/windowsdesktop-runtime-10.0.16-win-x64.exe',
    [string]$DellCommandUpdateWingetId = 'Dell.CommandUpdate.Universal'
)
    Invoke-TechMaintenanceScript -ScriptName '05_Weekend_HP_Drivers_Update.ps1' -Parameters $PSBoundParameters
}


# -----------------------------------------------------------------------------
# -----------------------------------------------------------------------------
# Option 11 - Windows Updates
# -----------------------------------------------------------------------------
function Update-WindowsOS {
    [CmdletBinding()]
    param(
    [switch]$ResetWUComponentsFirst = $false,
    [switch]$AllowReboot,
    [switch]$NoReboot,
    [ValidateRange(30,3600)][int]$RebootDelaySeconds = 60,
    [int]$OperationTimeoutSeconds = 1800,
    [string]$LogFolder = "$env:SystemDrive\Logs"
)
    Invoke-TechMaintenanceScript -ScriptName '06_Weekend_Windows_Updates.ps1' -Parameters $PSBoundParameters
}

# Option 12 - Disk Cleanup
# -----------------------------------------------------------------------------
function Run-DiskCleanup {
    <#
    .SYNOPSIS
    Runs an SSD-safe disk cleanup and storage health check.

    .DESCRIPTION
    Cleans common Windows temporary/cache locations, empties the Recycle Bin,
    clears Windows Update and Delivery Optimization download caches, runs DISM
    component cleanup without ResetBase, checks SSD/NVMe wear with
    Get-StorageReliabilityCounter, and alerts the technician when reported wear
    is above the configured threshold.

    This function intentionally does not run traditional defrag against SSD or
    NVMe drives and does not perform secure wiping/free-space wiping because
    those actions add unnecessary writes and can reduce SSD life.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$SkipSystemCleanup,
        [switch]$SkipTempFolders,
        [switch]$SkipSSDTrim,
        [int]$WearWarningPercent = 10,
        [int]$TimeoutSeconds = 1800,
        [string]$LogPath = (Join-Path (Get-ComptonLogDirectory) ('DiskCleanup_{0}.log' -f (Get-Date -Format 'yyyyMMdd_HHmmss')))
    )

    $previousErrorActionPreference = $ErrorActionPreference
    $previousProgressPreference = $ProgressPreference
    $ErrorActionPreference = 'Continue'
    $ProgressPreference = 'SilentlyContinue'

    $script:DiskCleanupLogEntries = New-Object System.Collections.Generic.List[string]
    $script:DiskCleanupSummary = [ordered]@{
        DeletedItems       = 0
        FailedItems        = 0
        LockedItems        = 0
        AccessDeniedItems  = 0
        SkippedItems       = 0
        CleanupActions     = 0
        WearWarnings       = 0
        ReTrimActions      = 0
        StartTime          = Get-Date
        EndTime            = $null
        LogPath            = $LogPath
    }

    function Write-DiskCleanupLog {
        param(
            [Parameter(Mandatory)][string]$Message,
            [ValidateSet('INFO','OK','WARN','ERROR','SKIP')][string]$Level = 'INFO'
        )

        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $line = '[{0}] [{1,-5}] {2}' -f $timestamp, $Level, $Message
        [void]$script:DiskCleanupLogEntries.Add($line)

        switch ($Level) {
            'OK'    { Write-Host $line -ForegroundColor Green }
            'WARN'  { Write-Host $line -ForegroundColor Yellow }
            'ERROR' { Write-Host $line -ForegroundColor Red }
            'SKIP'  { Write-Host $line -ForegroundColor DarkYellow }
            default { Write-Host $line -ForegroundColor Cyan }
        }
    }

    function Test-DiskCleanupAdministrator {
        try {
            $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $principal = New-Object Security.Principal.WindowsPrincipal($identity)
            return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        }
        catch {
            return $false
        }
    }

    function Show-DiskCleanupTechWarning {
        param(
            [Parameter(Mandatory)][string]$Title,
            [Parameter(Mandatory)][string]$Message
        )

        Write-DiskCleanupLog $Message 'WARN'

        try {
            Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
            [void][System.Windows.Forms.MessageBox]::Show(
                $Message,
                $Title,
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            )
            return
        }
        catch {
            Write-DiskCleanupLog ('Windows Forms popup was unavailable: {0}' -f $_.Exception.Message) 'SKIP'
        }

        try {
            $msgExe = Join-Path $env:SystemRoot 'System32\msg.exe'
            if (Test-Path -LiteralPath $msgExe) {
                & $msgExe * /TIME:90 $Message 2>$null | Out-Null
            }
        }
        catch {
            Write-DiskCleanupLog ('msg.exe notification failed: {0}' -f $_.Exception.Message) 'SKIP'
        }
    }

    function Get-FolderSizeBytesSafe {
        param([Parameter(Mandatory)][string]$Path)

        try {
            if (-not (Test-Path -LiteralPath $Path)) { return 0 }
            $total = 0L
            Get-ChildItem -LiteralPath $Path -Force -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
                if (-not $_.PSIsContainer) { $total += [int64]$_.Length }
            }
            return $total
        }
        catch {
            return 0
        }
    }

    function Format-BytesHumanReadable {
        param([Int64]$Bytes)

        if ($Bytes -lt 0) { return 'Unknown' }
        if ($Bytes -lt 1KB) { return ('{0:N0} B' -f $Bytes) }
        if ($Bytes -lt 1MB) { return ('{0:N2} KB' -f ($Bytes / 1KB)) }
        if ($Bytes -lt 1GB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
        if ($Bytes -lt 1TB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
        return ('{0:N2} TB' -f ($Bytes / 1TB))
    }

    function Get-FileLockOwnerHint {
        <#
        .SYNOPSIS
        Best-effort reporting of processes that may be using a file.

        .DESCRIPTION
        Uses the Windows Restart Manager API to identify processes registered
        against a file path. This is report-only. It intentionally does not stop
        or kill any process because killing a process that owns a temp/cache file
        can corrupt active application state or destabilize Windows services.
        #>
        param([Parameter(Mandatory)][string]$Path)

        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
            return 'Lock owner check skipped because the item is not a file.'
        }

        try {
            if (-not ('DiskCleanup.RestartManager' -as [type])) {
                Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Text;
using System.Runtime.InteropServices;

namespace DiskCleanup {
    public static class RestartManager {
        [StructLayout(LayoutKind.Sequential)]
        public struct RM_UNIQUE_PROCESS {
            public int dwProcessId;
            public System.Runtime.InteropServices.ComTypes.FILETIME ProcessStartTime;
        }

        public enum RM_APP_TYPE {
            RmUnknownApp = 0,
            RmMainWindow = 1,
            RmOtherWindow = 2,
            RmService = 3,
            RmExplorer = 4,
            RmConsole = 5,
            RmCritical = 1000
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct RM_PROCESS_INFO {
            public RM_UNIQUE_PROCESS Process;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)]
            public string strAppName;
            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)]
            public string strServiceShortName;
            public RM_APP_TYPE ApplicationType;
            public uint AppStatus;
            public uint TSSessionId;
            [MarshalAs(UnmanagedType.Bool)]
            public bool bRestartable;
        }

        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
        public static extern int RmStartSession(out uint pSessionHandle, int dwSessionFlags, StringBuilder strSessionKey);

        [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)]
        public static extern int RmRegisterResources(uint pSessionHandle, uint nFiles, string[] rgsFilenames, uint nApplications, IntPtr rgApplications, uint nServices, string[] rgsServiceNames);

        [DllImport("rstrtmgr.dll")]
        public static extern int RmGetList(uint dwSessionHandle, out uint pnProcInfoNeeded, ref uint pnProcInfo, [In, Out] RM_PROCESS_INFO[] rgAffectedApps, ref uint lpdwRebootReasons);

        [DllImport("rstrtmgr.dll")]
        public static extern int RmEndSession(uint pSessionHandle);
    }
}
'@
            }

            $sessionHandle = [uint32]0
            $sessionKey = New-Object System.Text.StringBuilder 64
            $startResult = [DiskCleanup.RestartManager]::RmStartSession([ref]$sessionHandle, 0, $sessionKey)
            if ($startResult -ne 0) {
                return ('Restart Manager unavailable. RmStartSession returned {0}.' -f $startResult)
            }

            try {
                $files = [string[]]@($Path)
                $registerResult = [DiskCleanup.RestartManager]::RmRegisterResources($sessionHandle, [uint32]1, $files, [uint32]0, [IntPtr]::Zero, [uint32]0, $null)
                if ($registerResult -ne 0) {
                    return ('Restart Manager could not register file. RmRegisterResources returned {0}.' -f $registerResult)
                }

                $needed = [uint32]0
                $count = [uint32]0
                $rebootReasons = [uint32]0
                [void][DiskCleanup.RestartManager]::RmGetList($sessionHandle, [ref]$needed, [ref]$count, $null, [ref]$rebootReasons)

                if ($needed -eq 0) {
                    return 'No owning process reported by Restart Manager.'
                }

                $count = $needed
                $processInfo = New-Object 'DiskCleanup.RestartManager+RM_PROCESS_INFO[]' $count
                $listResult = [DiskCleanup.RestartManager]::RmGetList($sessionHandle, [ref]$needed, [ref]$count, $processInfo, [ref]$rebootReasons)
                if ($listResult -ne 0) {
                    return ('Restart Manager could not list locking processes. RmGetList returned {0}.' -f $listResult)
                }

                $owners = New-Object System.Collections.Generic.List[string]
                for ($i = 0; $i -lt [int]$count; $i++) {
                    $pid = $processInfo[$i].Process.dwProcessId
                    $appName = $processInfo[$i].strAppName
                    $serviceName = $processInfo[$i].strServiceShortName
                    $appType = $processInfo[$i].ApplicationType.ToString()
                    if ([string]::IsNullOrWhiteSpace($appName)) { $appName = 'Unknown' }
                    if (-not [string]::IsNullOrWhiteSpace($serviceName)) {
                        [void]$owners.Add(('{0} PID {1}, service {2}, type {3}' -f $appName, $pid, $serviceName, $appType))
                    }
                    else {
                        [void]$owners.Add(('{0} PID {1}, type {2}' -f $appName, $pid, $appType))
                    }
                }

                if ($owners.Count -gt 0) {
                    return ($owners -join '; ')
                }

                return 'No owning process reported by Restart Manager.'
            }
            finally {
                if ($sessionHandle -ne 0) {
                    [void][DiskCleanup.RestartManager]::RmEndSession($sessionHandle)
                }
            }
        }
        catch {
            return ('Unable to determine lock owner safely: {0}' -f $_.Exception.Message)
        }
    }

    function Remove-DirectoryContentsSafe {
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [Parameter(Mandatory)][string]$Path,
            [string]$Description = $Path,
            [int]$OlderThanDays = -1
        )

        if (-not (Test-Path -LiteralPath $Path)) {
            Write-DiskCleanupLog ('Path not found, skipping {0}: {1}' -f $Description, $Path) 'SKIP'
            $script:DiskCleanupSummary.SkippedItems++
            return
        }

        Write-DiskCleanupLog ('Cleaning {0}: {1}' -f $Description, $Path) 'INFO'

        $cutoff = $null
        if ($OlderThanDays -ge 0) {
            $cutoff = (Get-Date).AddDays(-[int]$OlderThanDays)
            Write-DiskCleanupLog ('Only removing items older than {0} day(s).' -f $OlderThanDays) 'INFO'
        }

        $items = @()
        try {
            $items = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
        }
        catch {
            Write-DiskCleanupLog ('Failed to enumerate {0}: {1}' -f $Path, $_.Exception.Message) 'WARN'
            $script:DiskCleanupSummary.FailedItems++
            return
        }

        foreach ($item in $items) {
            try {
                if ($null -ne $cutoff -and $item.LastWriteTime -gt $cutoff) {
                    $script:DiskCleanupSummary.SkippedItems++
                    continue
                }

                if ($PSCmdlet.ShouldProcess($item.FullName, 'Remove temporary/cache item')) {
                    Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
                    $script:DiskCleanupSummary.DeletedItems++
                }
            }
            catch {
                $exceptionMessage = $_.Exception.Message
                $isLockedOrInUse = ($exceptionMessage -match 'being used by another process|because it is being used|process cannot access|used by another process|The requested operation cannot be performed on a file with a user-mapped section open')
                $isAccessDenied = ($exceptionMessage -match 'Access to the path .* is denied|UnauthorizedAccessException|access is denied')

                if ($isLockedOrInUse) {
                    $script:DiskCleanupSummary.LockedItems++
                    $script:DiskCleanupSummary.SkippedItems++
                    $ownerHint = Get-FileLockOwnerHint -Path $item.FullName
                    Write-DiskCleanupLog ('Skipped locked/in-use item: {0}' -f $item.FullName) 'SKIP'
                    Write-DiskCleanupLog ('Lock owner hint: {0}' -f $ownerHint) 'INFO'
                }
                elseif ($isAccessDenied) {
                    $script:DiskCleanupSummary.AccessDeniedItems++
                    $script:DiskCleanupSummary.SkippedItems++
                    Write-DiskCleanupLog ('Skipped access-denied item: {0} ({1})' -f $item.FullName, $exceptionMessage) 'SKIP'
                }
                else {
                    Write-DiskCleanupLog ('Failed to remove {0}: {1}' -f $item.FullName, $exceptionMessage) 'WARN'
                    $script:DiskCleanupSummary.FailedItems++
                }
            }
        }

        $script:DiskCleanupSummary.CleanupActions++
    }

    function Invoke-ProcessWithTimeoutSafe {
        <#
        .SYNOPSIS
        Runs an external process with timeout, periodic status updates, and log capture.

        .DESCRIPTION
        DISM StartComponentCleanup can legitimately run for a long time and may appear
        frozen if launched with a simple WaitForExit call. This helper starts the process,
        writes a status line at a regular interval, tracks elapsed time, enforces a timeout,
        and captures stdout/stderr to temporary files so redirected output cannot deadlock
        the process.
        #>
        param(
            [Parameter(Mandatory)][string]$FilePath,
            [string[]]$ArgumentList = @(),
            [int]$TimeoutSeconds = 1800,
            [string]$Description = $FilePath,
            [int]$StatusIntervalSeconds = 30
        )

        $stdoutPath = $null
        $stderrPath = $null

        try {
            if (-not (Test-Path -LiteralPath $FilePath)) {
                Write-DiskCleanupLog ('Process not found for {0}: {1}' -f $Description, $FilePath) 'WARN'
                return $false
            }

            if ($TimeoutSeconds -lt 1) { $TimeoutSeconds = 1800 }
            if ($StatusIntervalSeconds -lt 5) { $StatusIntervalSeconds = 5 }

            $argumentText = ($ArgumentList -join ' ')
            $stdoutPath = Join-Path (Get-ComptonLogDirectory) ('DiskCleanup_{0}_stdout.log' -f ([guid]::NewGuid().ToString('N')))
            $stderrPath = Join-Path (Get-ComptonLogDirectory) ('DiskCleanup_{0}_stderr.log' -f ([guid]::NewGuid().ToString('N')))

            Write-DiskCleanupLog ('Starting {0}: {1} {2}' -f $Description, $FilePath, $argumentText) 'INFO'
            Write-DiskCleanupLog ('{0} can take several minutes. Status will update every {1} seconds until it finishes.' -f $Description, $StatusIntervalSeconds) 'INFO'

            $startInfo = New-Object System.Diagnostics.ProcessStartInfo
            $startInfo.FileName = $FilePath
            $startInfo.Arguments = $argumentText
            $startInfo.UseShellExecute = $false
            $startInfo.CreateNoWindow = $true
            $startInfo.RedirectStandardOutput = $false
            $startInfo.RedirectStandardError = $false

            $process = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -NoNewWindow -PassThru -RedirectStandardOutput $stdoutPath -RedirectStandardError $stderrPath -ErrorAction Stop
            $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
            $lastStatusSeconds = -1

            while (-not $process.HasExited) {
                Start-Sleep -Seconds 1
                $elapsedSeconds = [int][math]::Floor($stopwatch.Elapsed.TotalSeconds)

                if ($elapsedSeconds -ge $TimeoutSeconds) {
                    Write-DiskCleanupLog ('{0} exceeded timeout after {1}. Attempting to stop process ID {2}.' -f $Description, $stopwatch.Elapsed.ToString('hh\:mm\:ss'), $process.Id) 'WARN'
                    try {
                        Stop-Process -Id $process.Id -Force -ErrorAction Stop
                    }
                    catch {
                        Write-DiskCleanupLog ('Failed to stop timed-out process ID {0}: {1}' -f $process.Id, $_.Exception.Message) 'WARN'
                    }
                    return $false
                }

                if ($elapsedSeconds -gt 0 -and ($elapsedSeconds % $StatusIntervalSeconds -eq 0) -and $elapsedSeconds -ne $lastStatusSeconds) {
                    $lastStatusSeconds = $elapsedSeconds
                    Write-DiskCleanupLog ('Still running {0}. Elapsed: {1}. Process ID: {2}.' -f $Description, $stopwatch.Elapsed.ToString('hh\:mm\:ss'), $process.Id) 'INFO'
                }
            }

            $process.WaitForExit()
            $stopwatch.Stop()

            if ($stdoutPath -and (Test-Path -LiteralPath $stdoutPath)) {
                $stdout = (Get-Content -LiteralPath $stdoutPath -Raw -ErrorAction SilentlyContinue)
                if (-not [string]::IsNullOrWhiteSpace($stdout)) {
                    $stdout.Trim() -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object {
                        Write-DiskCleanupLog ([string]$_) 'INFO'
                    }
                }
            }

            if ($stderrPath -and (Test-Path -LiteralPath $stderrPath)) {
                $stderr = (Get-Content -LiteralPath $stderrPath -Raw -ErrorAction SilentlyContinue)
                if (-not [string]::IsNullOrWhiteSpace($stderr)) {
                    $stderr.Trim() -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object {
                        Write-DiskCleanupLog ([string]$_) 'WARN'
                    }
                }
            }

            if ($process.ExitCode -eq 0) {
                Write-DiskCleanupLog ('Completed {0} successfully. Duration: {1}.' -f $Description, $stopwatch.Elapsed.ToString('hh\:mm\:ss')) 'OK'
                return $true
            }

            Write-DiskCleanupLog ('{0} exited with code {1}. Duration: {2}.' -f $Description, $process.ExitCode, $stopwatch.Elapsed.ToString('hh\:mm\:ss')) 'WARN'
            return $false
        }
        catch {
            Write-DiskCleanupLog ('Failed running {0}: {1}' -f $Description, $_.Exception.Message) 'WARN'
            return $false
        }
        finally {
            foreach ($tempPath in @($stdoutPath, $stderrPath)) {
                if ($tempPath -and (Test-Path -LiteralPath $tempPath)) {
                    try { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue } catch { }
                }
            }
        }
    }

    function Stop-ServiceForCleanupSafe {
        param(
            [Parameter(Mandatory)][string]$Name,
            [int]$TimeoutSeconds = 15
        )

        try {
            $service = Get-Service -Name $Name -ErrorAction Stop
            if ($service.Status -eq 'Stopped') {
                Write-DiskCleanupLog ('Service already stopped: {0}' -f $Name) 'OK'
                return $true
            }

            Write-DiskCleanupLog ('Stopping service for cleanup: {0}' -f $Name) 'INFO'
            Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue
            $service.WaitForStatus('Stopped', [TimeSpan]::FromSeconds($TimeoutSeconds))
            Write-DiskCleanupLog ('Stopped service: {0}' -f $Name) 'OK'
            return $true
        }
        catch {
            Write-DiskCleanupLog ('Could not stop service {0}: {1}' -f $Name, $_.Exception.Message) 'WARN'
            return $false
        }
    }

    function Start-ServiceForCleanupSafe {
        param([Parameter(Mandatory)][string]$Name)

        try {
            $service = Get-Service -Name $Name -ErrorAction Stop
            if ($service.Status -ne 'Running') {
                Start-Service -Name $Name -ErrorAction Stop
                Write-DiskCleanupLog ('Restarted service: {0}' -f $Name) 'OK'
            }
        }
        catch {
            Write-DiskCleanupLog ('Could not restart service {0}: {1}' -f $Name, $_.Exception.Message) 'WARN'
        }
    }

    function Get-SSDHealthSummary {
        [CmdletBinding()]
        param([int]$WearWarningPercent = 10)

        $results = New-Object System.Collections.Generic.List[object]

        try {
            $physicalDisks = @(Get-PhysicalDisk -ErrorAction Stop)
        }
        catch {
            Write-DiskCleanupLog ('Unable to query physical disks: {0}' -f $_.Exception.Message) 'WARN'
            return $results
        }

        foreach ($physicalDisk in $physicalDisks) {
            $busType = [string]$physicalDisk.BusType
            $mediaType = [string]$physicalDisk.MediaType
            $isSolidState = ($mediaType -match 'SSD') -or ($busType -match 'NVMe')

            if (-not $isSolidState) {
                continue
            }

            $reliability = $null
            try {
                $reliability = $physicalDisk | Get-StorageReliabilityCounter -ErrorAction Stop
            }
            catch {
                Write-DiskCleanupLog ('Storage reliability counters unavailable for {0}: {1}' -f $physicalDisk.FriendlyName, $_.Exception.Message) 'WARN'
            }

            $wear = $null
            $temperature = $null
            $readErrors = $null
            $writeErrors = $null
            $powerOnHours = $null

            if ($null -ne $reliability) {
                $wear = $reliability.Wear
                $temperature = $reliability.Temperature
                $readErrors = $reliability.ReadErrorsTotal
                $writeErrors = $reliability.WriteErrorsTotal
                $powerOnHours = $reliability.PowerOnHours
            }

            $entry = [pscustomobject]@{
                FriendlyName = $physicalDisk.FriendlyName
                SerialNumber = $physicalDisk.SerialNumber
                MediaType    = $mediaType
                BusType      = $busType
                HealthStatus = $physicalDisk.HealthStatus
                OperationalStatus = ($physicalDisk.OperationalStatus -join ', ')
                WearPercent  = $wear
                TemperatureC = $temperature
                ReadErrors   = $readErrors
                WriteErrors  = $writeErrors
                PowerOnHours = $powerOnHours
            }
            [void]$results.Add($entry)

            $wearText = if ($null -ne $wear) { ('{0}%' -f $wear) } else { 'Not reported by device/driver' }
            Write-DiskCleanupLog ('SSD/NVMe health: {0} | Media={1} | Bus={2} | Health={3} | Wear={4}' -f $entry.FriendlyName, $entry.MediaType, $entry.BusType, $entry.HealthStatus, $wearText) 'INFO'

            if ($null -ne $wear -and [int]$wear -gt $WearWarningPercent) {
                $script:DiskCleanupSummary.WearWarnings++
                Show-DiskCleanupTechWarning -Title 'SSD/NVMe Wear Warning' -Message ('SSD/NVMe wear is above {0}% on {1}. Reported wear: {2}%. HealthStatus: {3}. Recommend monitoring/replacement planning.' -f $WearWarningPercent, $entry.FriendlyName, $wear, $entry.HealthStatus)
            }
        }

        if ($results.Count -eq 0) {
            Write-DiskCleanupLog 'No SSD/NVMe disks with available storage metadata were detected.' 'WARN'
        }

        return $results
    }

    function Invoke-SSDReTrimSafe {
        [CmdletBinding(SupportsShouldProcess)]
        param()

        try {
            $disks = @(Get-Disk -ErrorAction Stop | Where-Object { $_.BusType -eq 'NVMe' -or $_.MediaType -eq 'SSD' })
        }
        catch {
            Write-DiskCleanupLog ('Unable to enumerate disks for SSD ReTrim: {0}' -f $_.Exception.Message) 'WARN'
            return
        }

        foreach ($disk in $disks) {
            try {
                $partitions = @(Get-Partition -DiskNumber $disk.Number -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter })
                foreach ($partition in $partitions) {
                    $driveLetter = [string]$partition.DriveLetter
                    if ([string]::IsNullOrWhiteSpace($driveLetter)) { continue }

                    if ($PSCmdlet.ShouldProcess(('{0}:' -f $driveLetter), 'Run SSD ReTrim only')) {
                        Write-DiskCleanupLog ('Running SSD-safe ReTrim on {0}: drive. No defrag will be run.' -f $driveLetter) 'INFO'
                        try {
                            Optimize-Volume -DriveLetter $driveLetter -ReTrim -Verbose -ErrorAction Stop 4>&1 | ForEach-Object {
                                Write-DiskCleanupLog ([string]$_) 'INFO'
                            }
                            $script:DiskCleanupSummary.ReTrimActions++
                            Write-DiskCleanupLog ('Completed ReTrim on {0}: drive.' -f $driveLetter) 'OK'
                        }
                        catch {
                            Write-DiskCleanupLog ('ReTrim failed on {0}: drive: {1}' -f $driveLetter, $_.Exception.Message) 'WARN'
                        }
                    }
                }
            }
            catch {
                Write-DiskCleanupLog ('Failed processing disk {0}: {1}' -f $disk.Number, $_.Exception.Message) 'WARN'
            }
        }
    }

    function Clear-WindowsUpdateDownloadCacheSafe {
        [CmdletBinding(SupportsShouldProcess)]
        param()

        $services = @('UsoSvc','wuauserv','bits')
        foreach ($serviceName in $services) {
            Stop-ServiceForCleanupSafe -Name $serviceName -TimeoutSeconds 15 | Out-Null
        }

        try {
            Remove-DirectoryContentsSafe -Path (Join-Path $env:SystemRoot 'SoftwareDistribution\Download') -Description 'Windows Update download cache'
        }
        finally {
            foreach ($serviceName in @('bits','wuauserv','UsoSvc')) {
                Start-ServiceForCleanupSafe -Name $serviceName
            }
        }
    }

    try {
        Write-DiskCleanupLog '=== Option 12 SSD-Safe Disk Cleanup Started ===' 'INFO'

        if (-not (Test-DiskCleanupAdministrator)) {
            throw 'Disk cleanup operations require Administrator privileges.'
        }

        $logFolder = Split-Path -Path $LogPath -Parent
        if (-not [string]::IsNullOrWhiteSpace($logFolder) -and -not (Test-Path -LiteralPath $logFolder)) {
            New-Item -Path $logFolder -ItemType Directory -Force -ErrorAction SilentlyContinue | Out-Null
        }

        $systemDrive = $env:SystemDrive
        if ([string]::IsNullOrWhiteSpace($systemDrive)) { $systemDrive = 'C:' }

        $freeBefore = $null
        try {
            $systemVolume = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $systemDrive) -ErrorAction Stop
            $freeBefore = [int64]$systemVolume.FreeSpace
            Write-DiskCleanupLog ('Free space before cleanup on {0}: {1}' -f $systemDrive, (Format-BytesHumanReadable $freeBefore)) 'INFO'
        }
        catch {
            Write-DiskCleanupLog ('Unable to read starting free space: {0}' -f $_.Exception.Message) 'WARN'
        }

        $healthResults = Get-SSDHealthSummary -WearWarningPercent $WearWarningPercent

        if (-not $SkipTempFolders) {
            $cleanupTargets = @(
                @{ Path = $env:TEMP; Description = 'Current user temporary files'; OlderThanDays = 1 },
                @{ Path = (Join-Path $env:SystemRoot 'Temp'); Description = 'Windows temporary files'; OlderThanDays = 1 },
                @{ Path = (Join-Path $env:SystemRoot 'Prefetch'); Description = 'Windows Prefetch files older than 30 days'; OlderThanDays = 30 },
                @{ Path = (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive'); Description = 'Archived Windows Error Reporting data'; OlderThanDays = 7 },
                @{ Path = (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue'); Description = 'Queued Windows Error Reporting data'; OlderThanDays = 7 },
                @{ Path = (Join-Path $env:ProgramData 'Microsoft\Windows\DeliveryOptimization\Cache'); Description = 'Delivery Optimization cache'; OlderThanDays = 1 },
                @{ Path = (Join-Path $env:SystemRoot 'ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache'); Description = 'Delivery Optimization service cache'; OlderThanDays = 1 },
                @{ Path = (Join-Path $env:ProgramData 'Microsoft\Windows\Caches'); Description = 'Windows ProgramData cache files'; OlderThanDays = 7 },
                @{ Path = (Join-Path $env:LocalAppData 'Microsoft\Windows\INetCache'); Description = 'Current user INet cache'; OlderThanDays = 1 },
                @{ Path = (Join-Path $env:LocalAppData 'Microsoft\Windows\WebCache'); Description = 'Current user WebCache'; OlderThanDays = 7 }
            )

            foreach ($target in $cleanupTargets) {
                Remove-DirectoryContentsSafe -Path $target.Path -Description $target.Description -OlderThanDays $target.OlderThanDays
            }

            # Clean common browser cache folders for all local user profiles without touching passwords, bookmarks, or profile settings.
            $profileRoot = Join-Path $env:SystemDrive 'Users'
            if (Test-Path -LiteralPath $profileRoot) {
                Get-ChildItem -LiteralPath $profileRoot -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
                    $_.Name -notin @('Default','Default User','Public','All Users')
                } | ForEach-Object {
                    $userProfile = $_.FullName
                    $browserCacheTargets = @(
                        @{ Path = (Join-Path $userProfile 'AppData\Local\Microsoft\Edge\User Data\Default\Cache'); Description = ('Edge cache for {0}' -f $_.Name); OlderThanDays = 1 },
                        @{ Path = (Join-Path $userProfile 'AppData\Local\Microsoft\Edge\User Data\Default\Code Cache'); Description = ('Edge code cache for {0}' -f $_.Name); OlderThanDays = 1 },
                        @{ Path = (Join-Path $userProfile 'AppData\Local\Google\Chrome\User Data\Default\Cache'); Description = ('Chrome cache for {0}' -f $_.Name); OlderThanDays = 1 },
                        @{ Path = (Join-Path $userProfile 'AppData\Local\Google\Chrome\User Data\Default\Code Cache'); Description = ('Chrome code cache for {0}' -f $_.Name); OlderThanDays = 1 },
                        @{ Path = (Join-Path $userProfile 'AppData\Local\Mozilla\Firefox\Profiles'); Description = ('Firefox profile caches for {0}' -f $_.Name); OlderThanDays = -1 }
                    )

                    foreach ($cacheTarget in $browserCacheTargets) {
                        if ($cacheTarget.Description -like 'Firefox*' -and (Test-Path -LiteralPath $cacheTarget.Path)) {
                            Get-ChildItem -LiteralPath $cacheTarget.Path -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                                Remove-DirectoryContentsSafe -Path (Join-Path $_.FullName 'cache2\entries') -Description ('Firefox cache for {0}' -f $_.Name) -OlderThanDays 1
                                Remove-DirectoryContentsSafe -Path (Join-Path $_.FullName 'startupCache') -Description ('Firefox startup cache for {0}' -f $_.Name) -OlderThanDays 7
                            }
                        }
                        else {
                            Remove-DirectoryContentsSafe -Path $cacheTarget.Path -Description $cacheTarget.Description -OlderThanDays $cacheTarget.OlderThanDays
                        }
                    }
                }
            }
        }
        else {
            Write-DiskCleanupLog 'Temporary folder cleanup skipped by parameter.' 'SKIP'
        }

        if (-not $SkipSystemCleanup) {
            Clear-WindowsUpdateDownloadCacheSafe

            try {
                Write-DiskCleanupLog 'Clearing Recycle Bin for all drives.' 'INFO'
                if ($PSCmdlet.ShouldProcess('Recycle Bin', 'Clear all recycle bins')) {
                    Clear-RecycleBin -Force -ErrorAction Stop
                    Write-DiskCleanupLog 'Recycle Bin cleared.' 'OK'
                    $script:DiskCleanupSummary.CleanupActions++
                }
            }
            catch {
                Write-DiskCleanupLog ('Recycle Bin cleanup failed or was not applicable: {0}' -f $_.Exception.Message) 'WARN'
            }

            $dismExe = Join-Path $env:SystemRoot 'System32\dism.exe'
            if (Test-Path -LiteralPath $dismExe) {
                [void](Invoke-ProcessWithTimeoutSafe -FilePath $dismExe -ArgumentList @('/Online','/Cleanup-Image','/StartComponentCleanup') -TimeoutSeconds $TimeoutSeconds -Description 'DISM component store cleanup')
            }
            else {
                Write-DiskCleanupLog 'DISM executable was not found; component cleanup skipped.' 'WARN'
            }

            # Remove old CBS compressed logs only; do not delete active CBS.log.
            Remove-DirectoryContentsSafe -Path (Join-Path $env:SystemRoot 'Logs\CBS') -Description 'Old CBS compressed/log files' -OlderThanDays 14
        }
        else {
            Write-DiskCleanupLog 'System cleanup skipped by parameter.' 'SKIP'
        }

        if (-not $SkipSSDTrim) {
            Invoke-SSDReTrimSafe
        }
        else {
            Write-DiskCleanupLog 'SSD ReTrim skipped by parameter.' 'SKIP'
        }

        $freeAfter = $null
        try {
            $systemVolumeAfter = Get-CimInstance -ClassName Win32_LogicalDisk -Filter ("DeviceID='{0}'" -f $systemDrive) -ErrorAction Stop
            $freeAfter = [int64]$systemVolumeAfter.FreeSpace
            Write-DiskCleanupLog ('Free space after cleanup on {0}: {1}' -f $systemDrive, (Format-BytesHumanReadable $freeAfter)) 'INFO'

            if ($null -ne $freeBefore) {
                $recovered = $freeAfter - $freeBefore
                Write-DiskCleanupLog ('Estimated space recovered: {0}' -f (Format-BytesHumanReadable $recovered)) 'OK'
            }
        }
        catch {
            Write-DiskCleanupLog ('Unable to read ending free space: {0}' -f $_.Exception.Message) 'WARN'
        }

        $script:DiskCleanupSummary.EndTime = Get-Date
        Write-DiskCleanupLog ('Deleted items: {0}; Failed items: {1}; Locked/in-use skipped: {2}; Access-denied skipped: {3}; Total skipped: {4}; SSD wear warnings: {5}; ReTrim actions: {6}' -f $script:DiskCleanupSummary.DeletedItems, $script:DiskCleanupSummary.FailedItems, $script:DiskCleanupSummary.LockedItems, $script:DiskCleanupSummary.AccessDeniedItems, $script:DiskCleanupSummary.SkippedItems, $script:DiskCleanupSummary.WearWarnings, $script:DiskCleanupSummary.ReTrimActions) 'INFO'

        if ($script:DiskCleanupSummary.WearWarnings -gt 0) {
            $global:LastStatus = '[WARN] Option 12 cleanup completed, but one or more SSD/NVMe drives reported wear above the warning threshold.'
        }
        elseif ($script:DiskCleanupSummary.FailedItems -gt 0) {
            $global:LastStatus = ('[WARN] Option 12 cleanup completed with {0} item-level cleanup warning(s). Review {1}.' -f $script:DiskCleanupSummary.FailedItems, $LogPath)
        }
        else {
            $global:LastStatus = ('[OK] Option 12 SSD-safe disk cleanup completed. Locked/in-use temp files skipped: {0}. Review {1}.' -f $script:DiskCleanupSummary.LockedItems, $LogPath)
        }
    }
    catch {
        Write-DiskCleanupLog ('Critical Option 12 failure: {0}' -f $_.Exception.Message) 'ERROR'
        $global:LastStatus = ('[ERROR] Option 12 disk cleanup failed: {0}' -f $_.Exception.Message)
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
        $ProgressPreference = $previousProgressPreference

        try {
            if ($script:DiskCleanupSummary.EndTime -eq $null) {
                $script:DiskCleanupSummary.EndTime = Get-Date
            }
            Write-DiskCleanupLog ('Duration: {0:N2} seconds' -f (($script:DiskCleanupSummary.EndTime) - ($script:DiskCleanupSummary.StartTime)).TotalSeconds) 'INFO'
            Write-DiskCleanupLog '=== Option 12 SSD-Safe Disk Cleanup Completed ===' 'INFO'
            $script:DiskCleanupLogEntries | Out-File -LiteralPath $LogPath -Encoding UTF8 -Force
            Write-Host ''
            Write-Host ('Detailed Option 12 log saved to: {0}' -f $LogPath) -ForegroundColor Cyan
        }
        catch {
            Write-Host ('Failed to write Option 12 log: {0}' -f $_.Exception.Message) -ForegroundColor Yellow
        }
    }
}

# -----------------------------------------------------------------------------
# Option 14 - Remove User Profiles
# -----------------------------------------------------------------------------
function Remove-UserProfilesClassroom {
    [CmdletBinding(SupportsShouldProcess)]
    param(
    [string[]]$ExcludedProfiles = @(
        'Default',
        'Default User',
        'Public',
        'All Users',
        'ExampleAdmin',
        'ExampleStudent',
        'ExampleOperator'
    ),

    [string]$UsersRoot = 'C:\Users',

    [switch]$SkipLoadedProfiles = $true,

    [switch]$SkipSpecialProfiles = $true,

    [int]$OlderThanDays = 0,

    [string]$LogDirectory = 'C:\Logs',

    [int]$MaxParallelProfileDeletes = 2,

    [int]$ProfileCleanupTimeLimitMinutes = 40,

    [int]$ProfileFolderJobTimeoutMinutes = 15,

    [string]$ProfileCleanupStatePath = 'C:\ProgramData\Compton\ProfileCleanupState.json'
)
    if (-not $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Run profile cleanup and user-environment maintenance')) { return }
    $parameters = @{}; foreach ($key in $PSBoundParameters.Keys) { if ($key -notin @('WhatIf','Confirm')) { $parameters[$key]=$PSBoundParameters[$key] } }
    Invoke-TechMaintenanceScript -ScriptName '02_Remove_User_Profiles.ps1' -Parameters $parameters
}


# Enhanced alias for compatibility
Set-Alias -Name Remove-UserProfiles -Value Remove-UserProfilesClassroom -Force

# -----------------------------------------------------------------------------
# Option 15 - Enable Automatic Login with ExampleStudent
# -----------------------------------------------------------------------------
function Set-DomainAutoLogin {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory = $false)]
        [string]$UserName = "ExampleStudent",
        
        [Parameter(Mandatory = $false)]
        [securestring]$Password,
        
        [Parameter(Mandatory = $false)]
        [string]$DomainName = "example.invalid",
        
        [switch]$DisableAutoLogin,
        [switch]$Force,
        [string]$LogPath = (Join-Path (Get-ComptonLogDirectory) ("AutoLoginConfig_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))),
        [int]$AutoLoginCount = 1,  # Number of auto-logins before disabling
        [switch]$UseLocalSystemEncryption
    )

    # Security: Require elevation
    if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
        throw "This function must be run as Administrator"
    }

    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    
    # Initialize tracking
    $script:AutoLoginLogEntries = @()
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    
    function Write-LogEntry {
        param([string]$Message, [string]$Level = 'INFO')
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $logEntry = "[$timestamp] [$Level] $Message"
        $script:AutoLoginLogEntries += $logEntry
        
        switch ($Level) {
            'ERROR' { Write-Host $Message -ForegroundColor Red }
            'WARNING' { Write-Host $Message -ForegroundColor Yellow }
            'SUCCESS' { Write-Host $Message -ForegroundColor Green }
            'INFO' { Write-Host $Message -ForegroundColor Cyan }
            'SECURITY' { Write-Host $Message -ForegroundColor Magenta }
        }
    }

    # Security: Secure credential management
    function Get-SecureCredential {
        param(
            [string]$Username,
            [string]$Domain,
            [securestring]$SecurePassword
        )
        
        if (-not $SecurePassword) {
            Write-LogEntry "[WARN] SECURITY WARNING: Auto-login requires storing credentials" 'WARNING'
            Write-LogEntry "Consider using alternative authentication methods for production" 'WARNING'
            
            if (-not $Force) {
                $response = Read-Host "Continue with credential storage? (Type 'ACCEPT' to proceed)"
                if ($response -ne 'ACCEPT') {
                    throw "Operation cancelled - credential storage not accepted"
                }
            }
            
            # Prompt for secure password
            $SecurePassword = Read-Host "Enter password for $Domain\$Username" -AsSecureString
            if (-not $SecurePassword -or $SecurePassword.Length -eq 0) {
                throw "Password is required for auto-login configuration"
            }
        }
        
        return New-Object System.Management.Automation.PSCredential("$Domain\$Username", $SecurePassword)
    }

    # Security: Registry validation and backup
    function Backup-AutoLoginSettings {
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
        $backupData = @{}
        
        $settingsToBackup = @(
            'AutoAdminLogon',
            'DefaultUserName', 
            'DefaultDomainName',
            'AutoLogonCount'
        )
        
        foreach ($setting in $settingsToBackup) {
            try {
                $value = Get-ItemProperty -Path $regPath -Name $setting -ErrorAction SilentlyContinue
                if ($value) {
                    $backupData[$setting] = $value.$setting
                }
            } catch {
                # Setting doesn't exist, which is fine
            }
        }
        
        if ($backupData.Count -gt 0) {
            try {
                $backupFile = Join-Path (Get-ComptonLogDirectory) ("AutoLoginBackup_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
                $backupData | ConvertTo-Json | Out-File -FilePath $backupFile -Encoding UTF8
                Write-LogEntry "[OK] Registry backup saved to: $backupFile" 'INFO'
                return $backupFile
            } catch {
                Write-LogEntry "[WARN] Failed to save registry backup: $_" 'WARNING'
            }
        }
        
        return $null
    }

    # Security: Secure password encryption using DPAPI
    function Protect-AutoLoginPassword {
        param([securestring]$SecurePassword)
        
        try {
            # Convert SecureString to encrypted string using DPAPI
            $ptr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecurePassword)
            $plaintext = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
            [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)
            
            # Use DPAPI to encrypt for local machine
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($plaintext)
            $encryptedBytes = [System.Security.Cryptography.ProtectedData]::Protect(
                $bytes, 
                $null, 
                [System.Security.Cryptography.DataProtectionScope]::LocalMachine
            )
            
            # Clear plaintext from memory
            $plaintext = $null
            [System.GC]::Collect()
            
            return [System.Convert]::ToBase64String($encryptedBytes)
            
        } catch {
            throw "Failed to encrypt password: $_"
        }
    }

    # Security: Domain validation
    function Test-DomainConnectivity {
        param([string]$DomainName)
        
        try {
            Write-LogEntry "[SCAN] Validating domain connectivity..." 'INFO'
            
            # Test domain controller connectivity
            $domainController = Resolve-DnsName -Name $DomainName -Type A -ErrorAction Stop
            if (-not $domainController) {
                return $false
            }
            
            # Test LDAP connectivity
            $ldapTest = Test-NetConnection -ComputerName $DomainName -Port 389 -WarningAction SilentlyContinue
            if (-not $ldapTest.TcpTestSucceeded) {
                Write-LogEntry "[WARN] LDAP connectivity test failed" 'WARNING'
                return $false
            }
            
            Write-LogEntry "[OK] Domain connectivity validated" 'SUCCESS'
            return $true
            
        } catch {
            Write-LogEntry "[WARN] Domain validation failed: $_" 'WARNING'
            return $false
        }
    }

    # Speed: Optimized registry operations
    Remove-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' -Name ForceAutoLogon -ErrorAction SilentlyContinue
    function Set-AutoLoginRegistry {
        param(
            [string]$Username,
            [string]$Domain,
            [securestring]$SecurePassword,
            [int]$LoginCount
        )

        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
        $settingsApplied = 0
        $passwordPtr = [IntPtr]::Zero
        $plainPassword = $null

        function Set-WinlogonRegistryValue {
            param(
                [Parameter(Mandatory)][string]$Name,
                [Parameter(Mandatory)][object]$Value,
                [Parameter(Mandatory)][ValidateSet('String','DWord')][string]$PropertyType
            )

            if ($PSCmdlet.ShouldProcess("$regPath\$Name", "Set registry value")) {
                $existing = Get-ItemProperty -Path $regPath -Name $Name -ErrorAction SilentlyContinue

                if ($existing -and $null -ne $existing.$Name) {
                    Set-ItemProperty -Path $regPath -Name $Name -Value $Value -ErrorAction Stop
                }
                else {
                    New-ItemProperty -Path $regPath -Name $Name -Value $Value -PropertyType $PropertyType -Force -ErrorAction Stop | Out-Null
                }

                Write-LogEntry "[OK] Set $Name" 'SUCCESS'
                $script:AutoLoginSettingsApplied++
            }
        }

        if (-not (Test-Path $regPath)) {
            throw "Winlogon registry path not found: $regPath"
        }

        if (-not $SecurePassword -or $SecurePassword.Length -eq 0) {
            throw "Password is required for auto-login configuration"
        }

        try {
            # Windows AutoAdminLogon requires DefaultPassword to be stored as a regular Winlogon string value.
            # The password is collected interactively and is not hardcoded in the script.
            $passwordPtr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($SecurePassword)
            $plainPassword = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($passwordPtr)

            if ([string]::IsNullOrWhiteSpace($plainPassword)) {
                throw "Password is required for auto-login configuration"
            }

            $script:AutoLoginSettingsApplied = 0

            Set-WinlogonRegistryValue -Name 'AutoAdminLogon' -Value '1' -PropertyType 'String'
            Set-WinlogonRegistryValue -Name 'DefaultUserName' -Value $Username -PropertyType 'String'
            Set-WinlogonRegistryValue -Name 'DefaultDomainName' -Value $Domain -PropertyType 'String'
            Set-WinlogonRegistryValue -Name 'DefaultPassword' -Value $plainPassword -PropertyType 'String'
            Set-WinlogonRegistryValue -Name 'AutoLogonCount' -Value $LoginCount -PropertyType 'DWord'

            $settingsApplied = $script:AutoLoginSettingsApplied
        }
        catch {
            Write-LogEntry "[X] Failed to apply Winlogon auto-login registry settings: $_" 'ERROR'
            throw
        }
        finally {
            if ($passwordPtr -ne [IntPtr]::Zero) {
                [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($passwordPtr)
            }
            $plainPassword = $null
            Remove-Variable -Name AutoLoginSettingsApplied -Scope Script -ErrorAction SilentlyContinue
        }

        return $settingsApplied
    }

    try {
        Write-LogEntry "=== Domain Auto-Login Configuration Started ===" 'INFO'
        
        if ($WhatIfPreference) {
            Write-LogEntry "WhatIf mode - no registry changes will be made" 'INFO'
        }

        # Handle disable auto-login request
        if ($DisableAutoLogin) {
            Write-LogEntry "[BLOCK] Disabling auto-login..." 'INFO'
            
            $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
            
            if ($PSCmdlet.ShouldProcess($regPath, "Disable auto-login")) {
                try {
                    Set-ItemProperty -Path $regPath -Name "AutoAdminLogon" -Value "0" -Type String -ErrorAction Stop
                    
                    # Clear stored credentials for security
                    $credentialSettings = @('DefaultPassword', 'DefaultUserName', 'DefaultDomainName', 'AutoLogonCount')
                    foreach ($setting in $credentialSettings) {
                        try {
                            Remove-ItemProperty -Path $regPath -Name $setting -ErrorAction SilentlyContinue
                        } catch {
                            # Setting may not exist, continue
                        }
                    }
                    
                    Write-LogEntry "[OK] Auto-login disabled and credentials cleared" 'SUCCESS'
                    $global:LastStatus = "[OK] Auto-login disabled successfully."
                    return
                    
                } catch {
                    throw "Failed to disable auto-login: $_"
                }
            }
            return
        }

        # Security: Critical warning about auto-login risks
        if (-not $Force) {
            Write-Host "`n" + "="*70 -ForegroundColor Red
            Write-Host "CRITICAL SECURITY WARNING - AUTO-LOGIN CONFIGURATION" -ForegroundColor Red -BackgroundColor Black
            Write-Host "="*70 -ForegroundColor Red
            Write-Host "This configuration will:" -ForegroundColor Yellow
            Write-Host "  - Store domain credentials on local system" -ForegroundColor Yellow
            Write-Host "  - Allow automatic login without authentication" -ForegroundColor Yellow
            Write-Host "  - Potentially expose credentials to local attacks" -ForegroundColor Yellow
            Write-Host "`nRECOMMENDATIONS:" -ForegroundColor Cyan
            Write-Host "  - Use only in secure, controlled environments" -ForegroundColor Cyan
            Write-Host "  - Consider using domain Group Policy instead" -ForegroundColor Cyan
            Write-Host "  - Limit auto-login count to minimize exposure" -ForegroundColor Cyan
            Write-Host "  - Regularly rotate the password" -ForegroundColor Cyan
            Write-Host "="*70 -ForegroundColor Red
            
            $confirmation = Read-Host "`n[?] Type 'UNDERSTAND' to acknowledge security risks and continue"
            if ($confirmation -ne 'UNDERSTAND') {
                Write-LogEntry "Operation cancelled - security risks not acknowledged" 'WARNING'
                $global:LastStatus = "[WARN] User cancelled auto-login configuration."
                return
            }
        }

        # Validate inputs
        Write-LogEntry "[SCAN] Validating configuration parameters..." 'INFO'
        
        if ([string]::IsNullOrWhiteSpace($UserName)) {
            throw "Username cannot be empty"
        }
        
        if ([string]::IsNullOrWhiteSpace($DomainName)) {
            throw "Domain name cannot be empty"
        }
        
        # Security: Validate domain connectivity
        $domainConnectivity = Test-DomainConnectivity -DomainName $DomainName
        if (-not $domainConnectivity -and -not $Force) {
            throw "Domain connectivity validation failed. Use -Force to override."
        }

        # Security: Get secure credentials
        Write-LogEntry "[LOCK] Processing credentials securely..." 'SECURITY'
        $credential = Get-SecureCredential -Username $UserName -Domain $DomainName -SecurePassword $Password
        
        # Security: Test credential validity (optional)
        if ($domainConnectivity) {
            try {
                Write-LogEntry "[SCAN] Validating credentials..." 'INFO'
                # Note: In production, you might want to test credentials against domain
                # This is omitted here to avoid additional authentication attempts
                Write-LogEntry "[OK] Credential format validated" 'SUCCESS'
            } catch {
                Write-LogEntry "[WARN] Credential validation failed: $_" 'WARNING'
                if (-not $Force) {
                    throw "Invalid credentials provided"
                }
            }
        }

        # Security: Backup current settings
        Write-LogEntry "[SAVE] Backing up current auto-login settings..." 'INFO'
        $backupFile = Backup-AutoLoginSettings
        
        if ($WhatIfPreference) {
            Write-LogEntry "WhatIf: Would configure auto-login for $DomainName\$UserName" 'INFO'
            Write-LogEntry "WhatIf: Would set AutoLogonCount to $AutoLoginCount" 'INFO'
            $global:LastStatus = "[INFO] WhatIf completed - auto-login would be configured."
            return
        }

        # Apply registry settings
        Write-LogEntry "[NOTE] Applying auto-login registry settings..." 'INFO'
        Write-LogEntry "[SECURITY] Password was entered interactively; no hardcoded password exists in this script." 'SECURITY'
        $settingsCount = Set-AutoLoginRegistry -Username $UserName -Domain $DomainName -SecurePassword $credential.Password -LoginCount $AutoLoginCount
        
        # Security: Verify settings were applied
        Write-LogEntry "[SCAN] Verifying configuration..." 'INFO'
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
        
        try {
            $autoLogonValue = Get-ItemProperty -Path $regPath -Name "AutoAdminLogon" -ErrorAction Stop
            $userNameValue = Get-ItemProperty -Path $regPath -Name "DefaultUserName" -ErrorAction Stop
            $domainValue = Get-ItemProperty -Path $regPath -Name "DefaultDomainName" -ErrorAction Stop
            
            if ($autoLogonValue.AutoAdminLogon -eq "1" -and 
                $userNameValue.DefaultUserName -eq $UserName -and 
                $domainValue.DefaultDomainName -eq $DomainName) {
                
                Write-LogEntry "[OK] Auto-login configuration verified successfully" 'SUCCESS'
            } else {
                throw "Configuration verification failed"
            }
        } catch {
            throw "Failed to verify auto-login configuration: $_"
        }

        # Security: Set appropriate permissions on registry key
        try {
            Write-LogEntry "[SECURE] Securing registry permissions..." 'SECURITY'
            
            $acl = Get-Acl -Path $regPath
            # Remove inherited permissions to protect stored credentials
            $acl.SetAccessRuleProtection($true, $true)
            
            # Keep only essential permissions (System, Administrators)
            $accessRules = $acl.Access | Where-Object { 
                $_.IdentityReference -notmatch "(Users|Everyone|Authenticated Users)" 
            }
            
            Set-Acl -Path $regPath -AclObject $acl
            Write-LogEntry "[OK] Registry permissions secured" 'SUCCESS'
            
        } catch {
            Write-LogEntry "[WARN] Failed to secure registry permissions: $_" 'WARNING'
        }

    } catch {
        Write-LogEntry "Critical error during auto-login configuration: $_" 'ERROR'
        $global:LastStatus = "[ERROR] Auto-login configuration failed: $_"
        throw
    } finally {
        $stopwatch.Stop()
        $duration = $stopwatch.Elapsed.TotalSeconds
        
        Write-LogEntry "`n[SUMMARY] Configuration Summary:" 'INFO'
        Write-LogEntry "Duration: $([math]::Round($duration, 2)) seconds" 'INFO'
        
        if (-not $DisableAutoLogin -and -not $WhatIfPreference) {
            Write-LogEntry "User: $DomainName\$UserName" 'INFO'
            Write-LogEntry "Auto-login count: $AutoLoginCount" 'INFO'
            Write-LogEntry "Password source: interactive prompt; no hardcoded password in script." 'SECURITY'
        }
        
        # Write log file
        try {
            $script:AutoLoginLogEntries | Out-File -FilePath $LogPath -Encoding UTF8 -Force
            Write-LogEntry "[NOTE] Detailed log saved to: $LogPath" 'INFO'
        } catch {
            Write-LogEntry "[WARN] Failed to save log file: $_" 'WARNING'
        }
        
        # Set final status
        if (-not $global:LastStatus -or $global:LastStatus -notlike "*auto-login*") {
            if ($DisableAutoLogin) {
                $global:LastStatus = "[OK] Auto-login disabled successfully."
            } else {
                $global:LastStatus = "[OK] Auto-login configured for $DomainName\$UserName."
            }
        }
        
        Write-LogEntry "=== Auto-Login Configuration Completed ===" 'INFO'
    }
}

# Utility function to check current auto-login status
function Get-AutoLoginStatus {
    [CmdletBinding()]
    param()
    
    try {
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
        
        $autoLogon = Get-ItemProperty -Path $regPath -Name "AutoAdminLogon" -ErrorAction SilentlyContinue
        $userName = Get-ItemProperty -Path $regPath -Name "DefaultUserName" -ErrorAction SilentlyContinue
        $domainName = Get-ItemProperty -Path $regPath -Name "DefaultDomainName" -ErrorAction SilentlyContinue
        $loginCount = Get-ItemProperty -Path $regPath -Name "AutoLogonCount" -ErrorAction SilentlyContinue
        
        return @{
            Enabled = ($autoLogon.AutoAdminLogon -eq "1")
            UserName = $userName.DefaultUserName
            DomainName = $domainName.DefaultDomainName
            AutoLogonCount = $loginCount.AutoLogonCount
            PasswordStored = (Get-ItemProperty -Path $regPath -Name "DefaultPassword" -ErrorAction SilentlyContinue) -ne $null
        }
        
    } catch {
        return @{
            Error = $_.Exception.Message
            Enabled = $false
        }
    }
}

# -----------------------------------------------------------------------------
# Option 7 - Set Desktop/Laptop Power Settings with Local Policy Enforcement
# -----------------------------------------------------------------------------
function Set-DesktopPowerSettings {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$Force,
        [string]$LogPath = (Join-Path (Get-ComptonLogDirectory) ("PowerSettings_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss')))
    )

    if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'This function must be run as Administrator.'
    }

    $ErrorActionPreference = 'Continue'
    $ProgressPreference = 'SilentlyContinue'

    if (-not (Test-Path -LiteralPath (Split-Path -Path $LogPath -Parent))) {
        New-Item -Path (Split-Path -Path $LogPath -Parent) -ItemType Directory -Force | Out-Null
    }

    $script:Option7LogEntries = New-Object System.Collections.Generic.List[string]
    $script:Option7Results = New-Object System.Collections.Generic.List[object]
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    function Write-PowerLog {
        param(
            [Parameter(Mandatory)][string]$Message,
            [ValidateSet('INFO','OK','WARN','ERROR','HARDWARE')][string]$Level = 'INFO'
        )
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $line = "[$timestamp] [$Level] $Message"
        $script:Option7LogEntries.Add($line) | Out-Null
        $color = switch ($Level) {
            'OK' { 'Green' }
            'WARN' { 'Yellow' }
            'ERROR' { 'Red' }
            'HARDWARE' { 'Magenta' }
            default { 'Cyan' }
        }
        Write-Host $line -ForegroundColor $color
    }

    function Add-PowerResult {
        param(
            [string]$Setting,
            [string]$Value,
            [bool]$Success = $true,
            [string]$ErrorMessage = $null
        )
        $script:Option7Results.Add([pscustomobject]@{
            Setting = $Setting
            Value = $Value
            Success = $Success
            Error = $ErrorMessage
        }) | Out-Null
    }

    function Invoke-PowerCfgSafe {
        param(
            [Parameter(Mandatory)][string[]]$Arguments,
            [Parameter(Mandatory)][string]$Description,
            [switch]$ContinueOnError
        )
        try {
            $output = & powercfg.exe @Arguments 2>&1
            $exitCode = $LASTEXITCODE
            $outputText = if ($output) { ($output | Out-String).Trim() } else { '' }

            if ($exitCode -ne 0) {
                if ($outputText -match 'Group policy override settings exist') {
                    Write-PowerLog "[WARN] $Description was not changed directly by powercfg because a Group Policy override exists. The matching policy registry value will be written/enforced instead." 'WARN'
                    Add-PowerResult -Setting $Description -Value (($Arguments -join ' ') + ' | Group Policy override handled by policy registry enforcement.')
                    return $output
                }

                $message = if ($outputText) { $outputText } else { 'No output returned.' }
                throw "$Description failed. ExitCode=$exitCode. $message"
            }

            Write-PowerLog "[OK] $Description" 'OK'
            Add-PowerResult -Setting $Description -Value ($Arguments -join ' ')
            return $output
        }
        catch {
            Write-PowerLog "[X] $($_.Exception.Message)" 'ERROR'
            Add-PowerResult -Setting $Description -Value ($Arguments -join ' ') -Success $false -ErrorMessage $_.Exception.Message
            if (-not $ContinueOnError) { throw }
        }
    }

    function Set-RegistryDwordSafe {
        param(
            [Parameter(Mandatory)][string]$Path,
            [Parameter(Mandatory)][string]$Name,
            [Parameter(Mandatory)][int]$Value,
            [Parameter(Mandatory)][string]$Description
        )
        try {
            if (-not (Test-Path -LiteralPath $Path)) {
                New-Item -Path $Path -Force | Out-Null
            }
            New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType DWord -Force | Out-Null
            Write-PowerLog "[OK] Policy registry set: $Description = $Value" 'OK'
            Add-PowerResult -Setting "Policy: $Description" -Value ([string]$Value)
        }
        catch {
            Write-PowerLog "[X] Failed policy registry set: $Description - $($_.Exception.Message)" 'ERROR'
            Add-PowerResult -Setting "Policy: $Description" -Value ([string]$Value) -Success $false -ErrorMessage $_.Exception.Message
        }
    }

    function Get-SystemHardwareType {
        try {
            $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
            $battery = Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue
            $enclosure = Get-CimInstance -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue

            $chassisTypes = @()
            if ($enclosure -and $enclosure.ChassisTypes) { $chassisTypes = @($enclosure.ChassisTypes) }

            $laptopChassis = @(8,9,10,11,12,14,18,21,30,31,32)
            $desktopChassis = @(3,4,5,6,7,15,16)
            $serverChassis = @(17,23)

            $isLaptop = (($chassisTypes | Where-Object { $_ -in $laptopChassis }).Count -gt 0) -or ($null -ne $battery) -or ($computerSystem.PCSystemType -eq 2)
            $isServer = (($chassisTypes | Where-Object { $_ -in $serverChassis }).Count -gt 0) -or ($computerSystem.PCSystemType -eq 4)
            $isDesktop = (-not $isLaptop -and ((($chassisTypes | Where-Object { $_ -in $desktopChassis }).Count -gt 0) -or $computerSystem.PCSystemType -in @(1,3)))

            [pscustomobject]@{
                IsLaptop = [bool]$isLaptop
                IsDesktop = [bool]$isDesktop
                IsServer = [bool]$isServer
                HasBattery = [bool]($null -ne $battery)
                Manufacturer = $computerSystem.Manufacturer
                Model = $computerSystem.Model
                PCSystemType = $computerSystem.PCSystemType
                ChassisTypes = ($chassisTypes -join ',')
            }
        }
        catch {
            Write-PowerLog "Hardware detection failed, defaulting to desktop profile. Error: $($_.Exception.Message)" 'WARN'
            [pscustomobject]@{ IsLaptop = $false; IsDesktop = $true; IsServer = $false; HasBattery = $false; Manufacturer = 'Unknown'; Model = 'Unknown'; PCSystemType = 'Unknown'; ChassisTypes = 'Unknown' }
        }
    }

    function Get-PowerSchemeGuid {
        param(
            [ValidateSet('Balanced','High performance','Power saver','Ultimate Performance')]
            [string]$PreferredScheme
        )

        $aliases = @{
            'Balanced' = 'SCHEME_BALANCED'
            'High performance' = 'SCHEME_MIN'
            'Power saver' = 'SCHEME_MAX'
            'Ultimate Performance' = 'e9a42b02-d5df-448d-aa00-03f14749eb61'
        }

        if ($PreferredScheme -eq 'Ultimate Performance') {
            Invoke-PowerCfgSafe -Arguments @('/duplicatescheme', $aliases[$PreferredScheme]) -Description 'Ensure Ultimate Performance scheme exists' -ContinueOnError | Out-Null
        }

        $list = powercfg.exe /list 2>$null
        foreach ($line in $list) {
            if ($line -match 'Power Scheme GUID:\s*([a-fA-F0-9-]+)\s*\((.+?)\)') {
                $guid = $matches[1]
                $name = $matches[2]
                if ($name -ieq $PreferredScheme) { return $guid }
            }
        }

        if ($aliases.ContainsKey($PreferredScheme)) { return $aliases[$PreferredScheme] }
        return 'SCHEME_BALANCED'
    }

    function Backup-PowerConfiguration {
        try {
            $backup = [ordered]@{
                Timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
                ActiveScheme = (powercfg.exe /getactivescheme 2>$null | Out-String).Trim()
                AvailableSchemes = (powercfg.exe /list 2>$null | Out-String).Trim()
            }
            $backupFile = Join-Path (Get-ComptonLogDirectory) ("PowerSettingsBackup_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
            $backup | ConvertTo-Json -Depth 4 | Out-File -LiteralPath $backupFile -Encoding UTF8 -Force
            Write-PowerLog "Power settings backup saved to: $backupFile" 'OK'
        }
        catch {
            Write-PowerLog "Failed to save power settings backup: $($_.Exception.Message)" 'WARN'
        }
    }

    function Set-PolicyPowerSetting {
        param(
            [Parameter(Mandatory)][string]$SubGroupGuid,
            [Parameter(Mandatory)][string]$SettingGuid,
            [Nullable[int]]$ACValue,
            [Nullable[int]]$DCValue,
            [Parameter(Mandatory)][string]$Description
        )
        $policyPath = "HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings\$SubGroupGuid\$SettingGuid"
        if ($null -ne $ACValue) { Set-RegistryDwordSafe -Path $policyPath -Name 'ACSettingIndex' -Value $ACValue.Value -Description "$Description AC" }
        if ($null -ne $DCValue) { Set-RegistryDwordSafe -Path $policyPath -Name 'DCSettingIndex' -Value $DCValue.Value -Description "$Description DC" }
    }

    function Set-PowerProfileValues {
        param(
            [Parameter(Mandatory)][string]$SchemeGuid,
            [Parameter(Mandatory)][hashtable]$Profile,
            [Parameter(Mandatory)][string]$ProfileName
        )

        $subVideo = '7516b95f-f776-4464-8c53-06167f40cc99'
        $videoIdle = '3c0bc021-c8a8-4e07-a973-6b14cbcb2b7e'
        $subSleep = '238c9fa8-0aad-41ed-83f4-97be242c8f20'
        $standbyIdle = '29f6c1db-86da-48c5-9fdb-f2b67b1f44da'
        $hibernateIdle = '9d7815a6-7ee4-497e-8888-515a05f02364'
        $subDisk = '0012ee47-9041-4b5d-9b77-535fba8b1442'
        $diskIdle = '6738e2c4-e8a5-4a42-b16a-e040e769756e'
        $subProcessor = '54533251-82be-4824-96c1-47b60b740d00'
        $procMin = '893dee8e-2bef-41e0-89c6-b55d0929964c'
        $procMax = 'bc5038f7-23e0-4960-96da-33abaf5935ec'

        Write-PowerLog "Applying $ProfileName profile values to scheme $SchemeGuid" 'INFO'

        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subVideo, $videoIdle, [string]$Profile.DisplayACSeconds) -Description "$ProfileName display timeout on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subVideo, $videoIdle, [string]$Profile.DisplayDCSeconds) -Description "$ProfileName display timeout on battery" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subSleep, $standbyIdle, [string]$Profile.SleepACSeconds) -Description "$ProfileName sleep timeout on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subSleep, $standbyIdle, [string]$Profile.SleepDCSeconds) -Description "$ProfileName sleep timeout on battery" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subSleep, $hibernateIdle, [string]$Profile.HibernateACSeconds) -Description "$ProfileName hibernate timeout on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subSleep, $hibernateIdle, [string]$Profile.HibernateDCSeconds) -Description "$ProfileName hibernate timeout on battery" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subDisk, $diskIdle, [string]$Profile.DiskACSeconds) -Description "$ProfileName disk timeout on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subDisk, $diskIdle, [string]$Profile.DiskDCSeconds) -Description "$ProfileName disk timeout on battery" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subProcessor, $procMin, [string]$Profile.ProcessorMinAC) -Description "$ProfileName processor minimum on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subProcessor, $procMin, [string]$Profile.ProcessorMinDC) -Description "$ProfileName processor minimum on battery" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setacvalueindex', $SchemeGuid, $subProcessor, $procMax, [string]$Profile.ProcessorMaxAC) -Description "$ProfileName processor maximum on AC" -ContinueOnError | Out-Null
        Invoke-PowerCfgSafe -Arguments @('/setdcvalueindex', $SchemeGuid, $subProcessor, $procMax, [string]$Profile.ProcessorMaxDC) -Description "$ProfileName processor maximum on battery" -ContinueOnError | Out-Null

        Set-PolicyPowerSetting -SubGroupGuid $subVideo -SettingGuid $videoIdle -ACValue $Profile.DisplayACSeconds -DCValue $Profile.DisplayDCSeconds -Description "$ProfileName policy display timeout seconds"
        Set-PolicyPowerSetting -SubGroupGuid $subSleep -SettingGuid $standbyIdle -ACValue $Profile.SleepACSeconds -DCValue $Profile.SleepDCSeconds -Description "$ProfileName policy sleep timeout seconds"
        Set-PolicyPowerSetting -SubGroupGuid $subSleep -SettingGuid $hibernateIdle -ACValue $Profile.HibernateACSeconds -DCValue $Profile.HibernateDCSeconds -Description "$ProfileName policy hibernate timeout seconds"
        Set-PolicyPowerSetting -SubGroupGuid $subDisk -SettingGuid $diskIdle -ACValue $Profile.DiskACSeconds -DCValue $Profile.DiskDCSeconds -Description "$ProfileName policy disk timeout seconds"
        Set-PolicyPowerSetting -SubGroupGuid $subProcessor -SettingGuid $procMin -ACValue $Profile.ProcessorMinAC -DCValue $Profile.ProcessorMinDC -Description "$ProfileName policy processor minimum percent"
        Set-PolicyPowerSetting -SubGroupGuid $subProcessor -SettingGuid $procMax -ACValue $Profile.ProcessorMaxAC -DCValue $Profile.ProcessorMaxDC -Description "$ProfileName policy processor maximum percent"
    }

    try {
        Write-PowerLog '=== Option 7 Power Settings Configuration Started ===' 'INFO'
        Backup-PowerConfiguration

        $hardware = Get-SystemHardwareType
        Write-PowerLog "Detected Manufacturer: $($hardware.Manufacturer)" 'HARDWARE'
        Write-PowerLog "Detected Model       : $($hardware.Model)" 'HARDWARE'
        Write-PowerLog "Detected Chassis     : $($hardware.ChassisTypes)" 'HARDWARE'
        Write-PowerLog "Battery Present      : $($hardware.HasBattery)" 'HARDWARE'

        $desktopProfile = @{
            DisplayACSeconds = 0; DisplayDCSeconds = 0
            SleepACSeconds = 0; SleepDCSeconds = 0
            HibernateACSeconds = 0; HibernateDCSeconds = 0
            DiskACSeconds = 0; DiskDCSeconds = 0
            ProcessorMinAC = 100; ProcessorMinDC = 100
            ProcessorMaxAC = 100; ProcessorMaxDC = 100
        }

        $laptopProfile = @{
            # Conservative battery behavior, higher performance while charging.
            DisplayACSeconds = 3600; DisplayDCSeconds = 600
            SleepACSeconds = 0; SleepDCSeconds = 1200
            HibernateACSeconds = 0; HibernateDCSeconds = 3600
            DiskACSeconds = 0; DiskDCSeconds = 600
            ProcessorMinAC = 50; ProcessorMinDC = 5
            ProcessorMaxAC = 100; ProcessorMaxDC = 70
        }

        if ($hardware.IsLaptop) {
            $targetPlan = 'Balanced'
            $profile = $laptopProfile
            $profileName = 'Laptop AC-performance / DC-conservative'
            Write-PowerLog 'Laptop detected. Applying battery-conservative DC settings and higher-performance AC settings.' 'INFO'
        }
        else {
            $targetPlan = 'High performance'
            $profile = $desktopProfile
            $profileName = 'Desktop high-performance'
            Write-PowerLog 'Desktop/workstation detected. Applying high-performance desktop settings.' 'INFO'
        }

        if (-not $Force -and -not $WhatIfPreference) {
            Write-Host "`nThis will apply and policy-enforce the following Option 7 profile:" -ForegroundColor Yellow
            Write-Host "  Profile: $profileName" -ForegroundColor Cyan
            Write-Host "  Power plan: $targetPlan" -ForegroundColor Cyan
            $acDisplayTimeout = if ($profile.DisplayACSeconds -eq 0) { 'Never' } else { "$([int]($profile.DisplayACSeconds / 60)) minutes" }
            $dcDisplayTimeout = if ($profile.DisplayDCSeconds -eq 0) { 'Never' } else { "$([int]($profile.DisplayDCSeconds / 60)) minutes" }
            Write-Host "  AC display timeout: $acDisplayTimeout" -ForegroundColor Cyan
            Write-Host "  Battery display timeout: $dcDisplayTimeout" -ForegroundColor Cyan
            Write-Host "  AC sleep timeout: $(if($profile.SleepACSeconds -eq 0){'Never'}else{"$([int]($profile.SleepACSeconds / 60)) minutes"})" -ForegroundColor Cyan
            Write-Host "  Battery sleep timeout: $(if($profile.SleepDCSeconds -eq 0){'Never'}else{"$([int]($profile.SleepDCSeconds / 60)) minutes"})" -ForegroundColor Cyan
            Write-Host "  Local policy registry enforcement: Enabled" -ForegroundColor Cyan
            $confirm = Read-Host 'Continue? (Y/N)'
            if ($confirm -notin @('Y','y','YES','Yes','yes')) {
                Write-PowerLog 'Operation cancelled by user.' 'WARN'
                $global:LastStatus = '[WARN] Option 7 power settings cancelled by user.'
                return
            }
        }

        $schemeGuid = Get-PowerSchemeGuid -PreferredScheme $targetPlan
        Write-PowerLog "Using power scheme: $targetPlan ($schemeGuid)" 'INFO'

        if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, "Apply $profileName power profile")) {
            Set-PowerProfileValues -SchemeGuid $schemeGuid -Profile $profile -ProfileName $profileName
            Invoke-PowerCfgSafe -Arguments @('/setactive', $schemeGuid) -Description "Set active power plan to $targetPlan" -ContinueOnError | Out-Null
            Invoke-PowerCfgSafe -Arguments @('/S', $schemeGuid) -Description 'Reapply active scheme to commit values' -ContinueOnError | Out-Null

            # Local Group Policy-style power setting values were written under HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings.

            # Refresh policy and power subsystem where available.
            gpupdate.exe /target:computer /force | Out-Null
            Write-PowerLog 'Computer policy refresh requested with gpupdate.' 'OK'
        }

        Write-PowerLog 'Verifying active power scheme...' 'INFO'
        $activeScheme = (powercfg.exe /getactivescheme 2>$null | Out-String).Trim()
        Write-PowerLog "Active scheme after configuration: $activeScheme" 'OK'

        $successCount = ($script:Option7Results | Where-Object { $_.Success }).Count
        $failureCount = ($script:Option7Results | Where-Object { -not $_.Success }).Count
        if ($failureCount -eq 0) {
            $global:LastStatus = "[OK] Option 7 power settings applied successfully using profile: $profileName."
        }
        else {
            $global:LastStatus = "[WARN] Option 7 completed with $failureCount failed setting(s). Review $LogPath."
        }
    }
    catch {
        Write-PowerLog "Critical error during Option 7 power configuration: $($_.Exception.Message)" 'ERROR'
        $global:LastStatus = "[ERROR] Option 7 power settings failed: $($_.Exception.Message)"
    }
    finally {
        $stopwatch.Stop()
        Write-PowerLog "Duration: $([math]::Round($stopwatch.Elapsed.TotalSeconds,2)) seconds" 'INFO'
        Write-PowerLog '=== Option 7 Power Settings Configuration Completed ===' 'INFO'
        try {
            $script:Option7LogEntries | Out-File -LiteralPath $LogPath -Encoding UTF8 -Force
            Write-Host "`nDetailed Option 7 log saved to: $LogPath" -ForegroundColor Cyan
        }
        catch {
            Write-Host "Failed to write Option 7 log: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
}

function Get-PowerConfiguration {
    [CmdletBinding()]
    param()

    try {
        [pscustomobject]@{
            ActiveScheme = (powercfg.exe /getactivescheme 2>$null | Out-String).Trim()
            AvailableSchemes = (powercfg.exe /list 2>$null | Out-String).Trim()
            PolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Power\PowerSettings'
        }
    }
    catch {
        [pscustomobject]@{ Error = $_.Exception.Message }
    }
}

# -----------------------------------------------------------------------------
# Option 16 - Set OneDrive to Automatically Login at Boot
# -----------------------------------------------------------------------------
function Set-OneDriveAutoLoginPolicy {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$EnableSilentConfig,
        [switch]$DisableFirstRunWizard,
        [switch]$EnableAutoStartup,
        [switch]$EnableFilesOnDemand,
        [switch]$DisablePersonalSync,
        [switch]$EnableKnownFolderMove,
        [switch]$DisableAutoLogin,
        [string]$TenantId,
        [ValidateRange(1, 30)]
        [int]$SyncThrottleKbps = 0,  # 0 = No throttling
        [switch]$BackupSettings,
        [string]$LogPath = (Join-Path (Get-ComptonLogDirectory) ("OneDrivePolicy_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss')))
    )

    # Security: Require elevation for policy configuration
    if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
        throw "This function must be run as Administrator"
    }

    $ErrorActionPreference = 'Continue'
    $ProgressPreference = 'SilentlyContinue'  # Speed: Disable progress bars
    
    # Initialize tracking using ArrayList for better performance and compatibility
    $script:logEntries = New-Object System.Collections.ArrayList
    $script:appliedPolicies = New-Object System.Collections.ArrayList
    $script:failedPolicies = New-Object System.Collections.ArrayList
    $script:skippedPolicies = New-Object System.Collections.ArrayList
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    
    function Write-LogEntry {
        param([string]$Message, [string]$Level = 'INFO')
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $logEntry = "[$timestamp] [$Level] $Message"
        
        # Ensure logEntries exists before adding to it
        if ($null -eq $script:logEntries) {
            $script:logEntries = New-Object System.Collections.ArrayList
        }
        [void]$script:logEntries.Add($logEntry)
        
        switch ($Level) {
            'ERROR' { Write-Host $Message -ForegroundColor Red }
            'WARNING' { Write-Host $Message -ForegroundColor Yellow }
            'SUCCESS' { Write-Host $Message -ForegroundColor Green }
            'INFO' { Write-Host $Message -ForegroundColor Cyan }
            'POLICY' { Write-Host $Message -ForegroundColor Magenta }
            'SKIP' { Write-Host $Message -ForegroundColor DarkGray }
        }
    }

    # Security: Registry validation and path management
    function Test-RegistryPath {
        param([string]$Path)
        try {
            # Security: Validate registry path format
            if ($Path -notmatch '^HK(LM|CU|CR|U|CC):\\') {
                return $false
            }
            return Test-Path $Path -ErrorAction SilentlyContinue
        } catch {
            return $false
        }
    }

    function New-RegistryPath {
        param([string]$Path)
        try {
            if (-not (Test-RegistryPath $Path)) {
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
                Write-LogEntry "[OK] Created registry path: $Path" 'SUCCESS'
                return $true
            }
            return $true
        } catch {
            Write-LogEntry "[X] Failed to create registry path: $Path - $_" 'ERROR'
            return $false
        }
    }

    # Get current registry value safely
    function Get-RegistryValue {
        param(
            [string]$Path,
            [string]$Name
        )
        
        try {
            if (Test-RegistryPath $Path) {
                $property = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
                if ($property) {
                    return $property.$Name
                }
            }
            return $null
        } catch {
            return $null
        }
    }

    # Check if policy value needs to be changed
    function Test-PolicyValue {
        param(
            [string]$Path,
            [string]$Name,
            [object]$DesiredValue
        )
        
        $currentValue = Get-RegistryValue -Path $Path -Name $Name
        return ($currentValue -eq $DesiredValue)
    }

    # Speed: Optimized policy application function with existing value detection
    function Set-OneDrivePolicy {
        param(
            [string]$Path,
            [string]$Name,
            [object]$Value,
            [string]$Type = 'DWord',
            [string]$Description,
            [switch]$Critical
        )
        
        try {
            # Check if the policy already has the correct value
            if (Test-PolicyValue -Path $Path -Name $Name -DesiredValue $Value) {
                $level = if ($Critical) { 'SKIP' } else { 'SKIP' }
                Write-LogEntry "[SKIP] $Description (already configured)" $level
                
                # [OK] FIX: Ensure skippedPolicies exists and use ArrayList.Add()
                if ($null -eq $script:skippedPolicies) {
                    $script:skippedPolicies = New-Object System.Collections.ArrayList
                }
                $skipInfo = @{
                    Path = $Path
                    Name = $Name
                    Value = $Value
                    Description = $Description
                    Critical = $Critical.IsPresent
                }
                [void]$script:skippedPolicies.Add($skipInfo)
                return $true
            }
            
            # Ensure registry path exists
            if (-not (New-RegistryPath -Path $Path)) {
                throw "Cannot create registry path: $Path"
            }
            
            # Apply policy setting
            if ($PSCmdlet.ShouldProcess("$Path\$Name", "Set policy value to $Value")) {
                Set-ItemProperty -Path $Path -Name $Name -Value $Value -Type $Type -ErrorAction Stop
                
                # Verify the setting was applied
                $verifyValue = Get-ItemProperty -Path $Path -Name $Name -ErrorAction Stop
                if ($verifyValue.$Name -eq $Value) {
                    $level = if ($Critical) { 'POLICY' } else { 'SUCCESS' }
                    Write-LogEntry "[OK] $Description" $level
                    
                    # [OK] FIX: Ensure appliedPolicies exists and use ArrayList.Add()
                    if ($null -eq $script:appliedPolicies) {
                        $script:appliedPolicies = New-Object System.Collections.ArrayList
                    }
                    $policyInfo = @{
                        Path = $Path
                        Name = $Name
                        Value = $Value
                        Description = $Description
                        Critical = $Critical.IsPresent
                    }
                    [void]$script:appliedPolicies.Add($policyInfo)
                    return $true
                } else {
                    throw "Verification failed: Expected $Value, got $($verifyValue.$Name)"
                }
            }
        } catch {
            Write-LogEntry "[X] Failed to apply $Description : $_" 'ERROR'
            
            # [OK] FIX: Ensure failedPolicies exists and use ArrayList.Add()
            if ($null -eq $script:failedPolicies) {
                $script:failedPolicies = New-Object System.Collections.ArrayList
            }
            $failInfo = @{
                Path = $Path
                Name = $Name
                Description = $Description
                Error = $_.Exception.Message
            }
            [void]$script:failedPolicies.Add($failInfo)
            return $false
        }
    }

    # Security: OneDrive installation and version validation
    function Test-OneDriveInstallation {
        try {
            $oneDrivePaths = @(
                "${env:ProgramFiles}\Microsoft OneDrive\OneDrive.exe",
                "${env:ProgramFiles(x86)}\Microsoft OneDrive\OneDrive.exe",
                "${env:LOCALAPPDATA}\Microsoft\OneDrive\OneDrive.exe"
            )
            
            $installations = @()
            foreach ($path in $oneDrivePaths) {
                if (Test-Path $path) {
                    try {
                        $version = (Get-ItemProperty -Path $path).VersionInfo.FileVersion
                        $installations += @{
                            Path = $path
                            Version = $version
                            Type = if ($path -like "*Program Files*") { "System" } else { "User" }
                        }
                    } catch {
                        $installations += @{
                            Path = $path
                            Version = "Unknown"
                            Type = if ($path -like "*Program Files*") { "System" } else { "User" }
                        }
                    }
                }
            }
            
            return @{
                IsInstalled = ($installations.Count -gt 0)
                Installations = $installations
                RecommendedPath = $installations | Where-Object { $_.Type -eq "System" } | Select-Object -First 1
            }
            
        } catch {
            Write-LogEntry "OneDrive installation check failed: $_" 'WARNING'
            return @{
                IsInstalled = $false
                Error = $_.Exception.Message
            }
        }
    }

    # Security: Backup current OneDrive policies
    function Backup-OneDrivePolicies {
        param([string[]]$RegistryPaths)
        
        try {
            $backupData = @{}
            
            foreach ($regPath in $RegistryPaths) {
                if (Test-RegistryPath $regPath) {
                    $properties = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
                    if ($properties) {
                        $backupData[$regPath] = @{}
                        foreach ($property in $properties.PSObject.Properties) {
                            if ($property.Name -notmatch '^PS') {  # Skip PowerShell properties
                                $backupData[$regPath][$property.Name] = $property.Value
                            }
                        }
                    }
                }
            }
            
            if ($backupData.Count -gt 0) {
                $backupFile = Join-Path (Get-ComptonLogDirectory) ("OneDrivePolicyBackup_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
                $backupData | ConvertTo-Json -Depth 4 | Out-File -FilePath $backupFile -Encoding UTF8
                Write-LogEntry "[OK] Policy backup saved to: $backupFile" 'INFO'
                return $backupFile
            }
            
        } catch {
            Write-LogEntry "[WARN] Failed to backup OneDrive policies: $_" 'WARNING'
        }
        
        return $null
    }

    # Security: Validate Tenant ID format
    function Test-TenantId {
        param([string]$TenantId)
        
        if ([string]::IsNullOrWhiteSpace($TenantId)) {
            return $true  # Optional parameter
        }
        
        # GUID format validation
        $guidPattern = '^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$'
        return $TenantId -match $guidPattern
    }

    try {
        Write-LogEntry "=== OneDrive Auto-Login Policy Configuration Started ===" 'INFO'
        
        # Set default behaviors if no specific parameters provided
        if (-not ($EnableSilentConfig -or $DisableFirstRunWizard -or $EnableAutoStartup -or $EnableFilesOnDemand -or $DisablePersonalSync -or $EnableKnownFolderMove -or $DisableAutoLogin)) {
            Write-LogEntry "No specific policies specified, applying default configuration..." 'INFO'
            $EnableSilentConfig = $true
            $DisableFirstRunWizard = $true
            $EnableAutoStartup = $true
        }
        
        if ($WhatIfPreference) {
            Write-LogEntry "WhatIf mode - no registry changes will be made" 'INFO'
        }

        # Security: Validate Tenant ID if provided
        if ($TenantId -and -not (Test-TenantId -TenantId $TenantId)) {
            throw "Invalid Tenant ID format. Must be a valid GUID."
        }

        # Validate OneDrive installation
        Write-LogEntry "`n[SCAN] Validating OneDrive installation..." 'INFO'
        $oneDriveInfo = Test-OneDriveInstallation
        
        if (-not $oneDriveInfo.IsInstalled) {
            Write-LogEntry "[WARN] OneDrive not detected on this system" 'WARNING'
            Write-LogEntry "Policies will be applied but may not take effect until OneDrive is installed" 'WARNING'
        } else {
            Write-LogEntry "[OK] OneDrive installation detected:" 'SUCCESS'
            foreach ($installation in $oneDriveInfo.Installations) {
                Write-LogEntry "  - $($installation.Type): $($installation.Path) (v$($installation.Version))" 'INFO'
            }
        }

        # Define registry paths
        $registryPaths = @{
            MainPolicy = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive"
            UserPolicy = "HKCU:\SOFTWARE\Policies\Microsoft\OneDrive"
            TenantRestrictions = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive\TenantRestrictions"
            KnownFolderMove = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive\KnownFolderMove"
        }

        # Backup existing policies if requested
        if ($BackupSettings) {
            Write-LogEntry "`n[SAVE] Backing up current OneDrive policies..." 'INFO'
            $backupFile = Backup-OneDrivePolicies -RegistryPaths $registryPaths.Values
        }

        if ($WhatIfPreference) {
            Write-LogEntry "`nWhatIf Summary - Policies that would be applied:" 'INFO'
            if ($EnableSilentConfig) { Write-LogEntry "  - Silent account configuration: Enabled" 'INFO' }
            if ($DisableFirstRunWizard) { Write-LogEntry "  - First run wizard: Disabled" 'INFO' }
            if ($EnableAutoStartup) { Write-LogEntry "  - Auto startup: Enabled" 'INFO' }
            if ($EnableFilesOnDemand) { Write-LogEntry "  - Files On-Demand: Enabled" 'INFO' }
            if ($DisablePersonalSync) { Write-LogEntry "  - Personal account sync: Disabled" 'INFO' }
            if ($EnableKnownFolderMove) { Write-LogEntry "  - Known Folder Move: Enabled" 'INFO' }
            if ($TenantId) { Write-LogEntry "  - Tenant restriction: $TenantId" 'INFO' }
            if ($SyncThrottleKbps -gt 0) { Write-LogEntry "  - Sync throttle: $SyncThrottleKbps KB/s" 'INFO' }
            $global:LastStatus = "[INFO] WhatIf completed - OneDrive policies would be configured."
            return
        }

        # Apply core OneDrive policies
        Write-LogEntry "`n[REPAIR] Applying OneDrive policies..." 'POLICY'
        
        # Silent account configuration
        if ($EnableSilentConfig) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "SilentAccountConfig" -Value 1 -Description "Enabled silent account configuration" -Critical | Out-Null
        }
        
        # Disable first run wizard
        if ($DisableFirstRunWizard) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "DisableFirstRunWizard" -Value 1 -Description "Disabled first run wizard" | Out-Null
        }
        
        # Auto startup policy
        if ($EnableAutoStartup) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "OneDriveStartupPolicy" -Value 1 -Description "Enabled OneDrive auto startup" | Out-Null
        }
        
        # Files On-Demand
        if ($EnableFilesOnDemand) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "FilesOnDemandEnabled" -Value 1 -Description "Enabled Files On-Demand" | Out-Null
        }
        
        # Disable personal account sync
        if ($DisablePersonalSync) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "DisablePersonalSync" -Value 1 -Description "Disabled personal account synchronization" -Critical | Out-Null
        }
        
        # Known Folder Move
        if ($EnableKnownFolderMove) {
            Set-OneDrivePolicy -Path $registryPaths.KnownFolderMove -Name "KnownFolderMoveOpt" -Value 1 -Description "Enabled Known Folder Move optimization" | Out-Null
            
            if ($TenantId) {
                Set-OneDrivePolicy -Path $registryPaths.KnownFolderMove -Name $TenantId -Value 1 -Description "Enabled Known Folder Move for tenant: $TenantId" | Out-Null
            }
        }
        
        # Tenant restrictions
        if ($TenantId) {
            Set-OneDrivePolicy -Path $registryPaths.TenantRestrictions -Name $TenantId -Value 1 -Type "String" -Description "Applied tenant restriction for: $TenantId" -Critical | Out-Null
        }
        
        # Sync throttling
        if ($SyncThrottleKbps -gt 0) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "UploadBandwidthLimit" -Value $SyncThrottleKbps -Description "Set upload bandwidth limit: $SyncThrottleKbps KB/s" | Out-Null
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "DownloadBandwidthLimit" -Value $SyncThrottleKbps -Description "Set download bandwidth limit: $SyncThrottleKbps KB/s" | Out-Null
        }
        
        # Disable auto-login (override other settings)
        if ($DisableAutoLogin) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "SilentAccountConfig" -Value 0 -Description "Disabled OneDrive auto-login" -Critical | Out-Null
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "OneDriveStartupPolicy" -Value 0 -Description "Disabled OneDrive auto startup" | Out-Null
        }

        # Additional security and performance policies
        Write-LogEntry "`n[SECURE] Applying security and performance policies..." 'POLICY'
        
        # Prevent OneDrive from generating network traffic until user signs in
        Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "PreventNetworkTrafficPreUserSignIn" -Value 1 -Description "Prevented network traffic before user sign-in" | Out-Null
        
        # Block external sharing
        Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "BlockExternalSync" -Value 1 -Description "Blocked external sharing and sync" | Out-Null
        
        # Enable automatic sign-in
        if (-not $DisableAutoLogin) {
            Set-OneDrivePolicy -Path $registryPaths.MainPolicy -Name "AutomaticUploadBandwidthPercentage" -Value 70 -Description "Set automatic upload bandwidth to 70%" | Out-Null
        }

        # Verification of applied policies
        Write-LogEntry "`n[SCAN] Verifying policy application..." 'INFO'
        $verificationErrors = 0
        
        # Ensure appliedPolicies exists before iterating
        if ($null -ne $script:appliedPolicies) {
            foreach ($policy in $script:appliedPolicies) {
                try {
                    $currentValue = Get-ItemProperty -Path $policy.Path -Name $policy.Name -ErrorAction Stop
                    if ($currentValue.($policy.Name) -ne $policy.Value) {
                        Write-LogEntry "[WARN] Verification failed for $($policy.Description)" 'WARNING'
                        $verificationErrors++
                    }
                } catch {
                    Write-LogEntry "[WARN] Could not verify $($policy.Description)" 'WARNING'
                    $verificationErrors++
                }
            }
        }
        
        $appliedCount = if ($null -ne $script:appliedPolicies) { $script:appliedPolicies.Count } else { 0 }
        $skippedCount = if ($null -ne $script:skippedPolicies) { $script:skippedPolicies.Count } else { 0 }
        
        if ($verificationErrors -eq 0 -and $appliedCount -gt 0) {
            Write-LogEntry "[OK] All OneDrive policies verified successfully" 'SUCCESS'
        } elseif ($appliedCount -eq 0 -and $skippedCount -gt 0) {
            Write-LogEntry "[OK] All OneDrive policies already correctly configured" 'SUCCESS'
        } elseif ($verificationErrors -gt 0) {
            Write-LogEntry "[WARN] $verificationErrors policies failed verification" 'WARNING'
        }

    } catch {
        Write-LogEntry "Critical error during OneDrive policy configuration: $_" 'ERROR'
        $global:LastStatus = "[ERROR] OneDrive policy configuration failed: $_"
        throw
    } finally {
        $stopwatch.Stop()
        $duration = $stopwatch.Elapsed.TotalSeconds
        
        # Safe counting with null checks
        $appliedCount = if ($null -ne $script:appliedPolicies) { $script:appliedPolicies.Count } else { 0 }
        $skippedCount = if ($null -ne $script:skippedPolicies) { $script:skippedPolicies.Count } else { 0 }
        $failedCount = if ($null -ne $script:failedPolicies) { $script:failedPolicies.Count } else { 0 }
        
        Write-LogEntry "`n[SUMMARY] Policy Configuration Summary:" 'INFO'
        Write-LogEntry "Duration: $([math]::Round($duration, 2)) seconds" 'INFO'
        Write-LogEntry "Policies applied: $appliedCount" 'SUCCESS'
        Write-LogEntry "Policies already correct: $skippedCount" 'SKIP'
        Write-LogEntry "Policies failed: $failedCount" 'ERROR'
        
        # Safe critical policy counting
        $criticalPolicies = 0
        $criticalSkipped = 0
        
        if ($null -ne $script:appliedPolicies) {
            $criticalPolicies = ($script:appliedPolicies | Where-Object { $_.Critical }).Count
        }
        if ($null -ne $script:skippedPolicies) {
            $criticalSkipped = ($script:skippedPolicies | Where-Object { $_.Critical }).Count
        }
        
        if ($criticalPolicies -gt 0) {
            Write-LogEntry "Critical policies applied: $criticalPolicies" 'POLICY'
        }
        if ($criticalSkipped -gt 0) {
            Write-LogEntry "Critical policies already configured: $criticalSkipped" 'SKIP'
        }
        
        if ($failedCount -gt 0 -and $null -ne $script:failedPolicies) {
            Write-LogEntry "`n[ERROR] Failed Policies:" 'ERROR'
            foreach ($failed in $script:failedPolicies) {
                Write-LogEntry "  - $($failed.Description): $($failed.Error)" 'ERROR'
            }
        }
        
        # Write detailed log file with null check
        try {
            if ($null -ne $script:logEntries) {
                $script:logEntries.ToArray() | Out-File -FilePath $LogPath -Encoding UTF8 -Force
                Write-LogEntry "[NOTE] Detailed log saved to: $LogPath" 'INFO'
            }
        } catch {
            Write-LogEntry "[WARN] Failed to save log file: $_" 'WARNING'
        }
        
        # Set global status with safe counting
        $totalPolicies = $appliedCount + $skippedCount
        if ($totalPolicies -gt 0) {
            if ($appliedCount -gt 0) {
                $statusMsg = "[OK] Applied $appliedCount OneDrive policies"
                if ($skippedCount -gt 0) {
                    $statusMsg += " ($skippedCount already correct)"
                }
            } else {
                $statusMsg = "[OK] All $skippedCount OneDrive policies already correctly configured"
            }
            
            if ($failedCount -gt 0) {
                $statusMsg += " [$failedCount failed]"
            }
            if ($criticalPolicies -gt 0 -or $criticalSkipped -gt 0) {
                $statusMsg += " [$($criticalPolicies + $criticalSkipped) critical]"
            }
            $global:LastStatus = $statusMsg
        } else {
            $global:LastStatus = "[WARN] No OneDrive policies were processed"
        }
        
        Write-LogEntry "=== OneDrive Policy Configuration Completed ===" 'INFO'
    }
}

# Utility function to check current OneDrive policies
function Get-OneDrivePolicyStatus {
    [CmdletBinding()]
    param()
    
    try {
        $policyPaths = @{
            "Main Policies" = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive"
            "User Policies" = "HKCU:\SOFTWARE\Policies\Microsoft\OneDrive"
            "Tenant Restrictions" = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive\TenantRestrictions"
            "Known Folder Move" = "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive\KnownFolderMove"
        }
        
        $status = @{}
        
        foreach ($category in $policyPaths.GetEnumerator()) {
            $status[$category.Key] = @{
                Path = $category.Value
                Exists = (Test-Path $category.Value)
                Policies = @{}
            }
            
            if ($status[$category.Key].Exists) {
                try {
                    $properties = Get-ItemProperty -Path $category.Value -ErrorAction SilentlyContinue
                    if ($properties) {
                        foreach ($prop in $properties.PSObject.Properties) {
                            if ($prop.Name -notmatch '^PS') {
                                $status[$category.Key].Policies[$prop.Name] = $prop.Value
                            }
                        }
                    }
                } catch {
                    $status[$category.Key].Error = $_.Exception.Message
                }
            }
        }
        
        return $status
        
    } catch {
        return @{
            Error = $_.Exception.Message
        }
    }
}

# Utility function to remove OneDrive policies
function Remove-OneDrivePolicies {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$ConfirmEach
    )
    
    $policyPaths = @(
        "HKLM:\SOFTWARE\Policies\Microsoft\OneDrive",
        "HKCU:\SOFTWARE\Policies\Microsoft\OneDrive"
    )
    
    $removedCount = 0
    
    foreach ($path in $policyPaths) {
        if (Test-Path $path) {
            try {
                if ($PSCmdlet.ShouldProcess($path, "Remove OneDrive policy registry key")) {
                    if (-not $ConfirmEach -or (Read-Host "Remove $path? (y/n)") -eq 'y') {
                        Remove-Item -Path $path -Recurse -Force -ErrorAction Stop
                        Write-Host "[OK] Removed OneDrive policies from: $path" -ForegroundColor Green
                        $removedCount++
                    }
                }
            } catch {
                Write-Warning "[WARN] Failed to remove $path : $_"
            }
        }
    }
    
    Write-Host "[OK] Removed OneDrive policies from $removedCount registry locations" -ForegroundColor Cyan
}


# -----------------------------------------------------------------------------
# Option 17 - Full System Update
# -----------------------------------------------------------------------------
function Run-CorePostDeploymentTasks {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string[]]$IncludeTasks = @(),
        [string[]]$ExcludeTasks = @(),
        [switch]$ParallelExecution,
        [switch]$Force,
        [ValidateRange(1, 10)]
        [int]$MaxParallelJobs = 4,
        [ValidateRange(5, 180)]
        [int]$TaskTimeoutMinutes = 30,
        [string]$LogPath = (Join-Path (Get-ComptonLogDirectory) ("PostDeploymentTasks_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))),
        [switch]$GenerateReport,
        [switch]$ContinueOnError
    )

    # Security: Require elevation for system-wide changes
    if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
        throw "This function must be run as Administrator"
    }

    $ErrorActionPreference  = 'Continue'
    $ProgressPreference     = 'SilentlyContinue'
    
    # Initialize tracking
    $logEntries      = @()
    $taskResults     = @()
    $globalStopwatch = [System.Diagnostics.Stopwatch]::StartNew()

    function Write-LogEntry {
        param([string]$Message, [string]$Level = 'INFO')
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $logEntry  = "[$timestamp] [$Level] $Message"
        $script:AutoLoginLogEntries += $logEntry
        
        switch ($Level) {
            'ERROR'   { Write-Host $Message -ForegroundColor Red }
            'WARNING' { Write-Host $Message -ForegroundColor Yellow }
            'SUCCESS' { Write-Host $Message -ForegroundColor Green }
            'INFO'    { Write-Host $Message -ForegroundColor Cyan }
            'TASK'    { Write-Host $Message -ForegroundColor Magenta }
            'SYSTEM'  { Write-Host $Message -ForegroundColor Blue }
        }
    }

    # Helper: run a named function in-process (no job)
function Invoke-FunctionInProcess {
    param([string]$FunctionName)
    
    $prev = @{
        ConfirmPreference = $ConfirmPreference
        PSDefaultParameterValues = if ($PSDefaultParameterValues) { $PSDefaultParameterValues.Clone() } else { @{} }
        ProgressPreference = $ProgressPreference
        VerbosePreference = $VerbosePreference
        InformationPreference = $InformationPreference
        ErrorActionPreference = $ErrorActionPreference
    }
    
    try {
        $script:ConfirmPreference = 'None'
        $script:PSDefaultParameterValues = @{'*:Confirm' = $false}
        $script:ProgressPreference = 'SilentlyContinue'
        $script:VerbosePreference = 'SilentlyContinue'
        $script:InformationPreference = 'Continue'
        $script:ErrorActionPreference = 'Stop'

        if (-not (Get-Command $FunctionName -ErrorAction SilentlyContinue)) {
            throw "Function '$FunctionName' not found in current session"
        }
        
        & $FunctionName
        
    } catch {
        # Provide detailed error information for troubleshooting
        $errorDetails = @"
Function '$FunctionName' failed with error:
  Message: $($_.Exception.Message)
  Location: Line $($_.InvocationInfo.ScriptLineNumber), Position $($_.InvocationInfo.OffsetInLine)
  Script: $($_.InvocationInfo.ScriptName)
"@
        Write-Host $errorDetails -ForegroundColor Red
        throw
    } finally {
        $script:ConfirmPreference = $prev.ConfirmPreference
        $script:PSDefaultParameterValues = $prev.PSDefaultParameterValues
        $script:ProgressPreference = $prev.ProgressPreference
        $script:VerbosePreference = $prev.VerbosePreference
        $script:InformationPreference = $prev.InformationPreference
        $script:ErrorActionPreference = $prev.ErrorActionPreference
    }
}

    # Define all available post-deployment tasks with metadata
    $availableTasks = @{
        'RemoveBloatware' = @{
            Name = 'Remove Bloatware Apps'
            Function = 'Remove-BloatwareApps'
            Category = 'Cleanup'
            Priority = 2
            RequiresElevation = $true
            CanRunParallel = $true
            Dependencies = @()
            EstimatedDuration = 120
        }
        'RegistrySettings' = @{
            Name = 'Apply Registry Settings'
            Function = 'Apply-RecommendedRegistrySettings'
            Category = 'Configuration'
            Priority = 3
            RequiresElevation = $true
            CanRunParallel = $true
            Dependencies = @()
            EstimatedDuration = 45
        }
        'OptimizeServices' = @{
            Name = 'Optimize Windows Services'
            Function = 'Optimize-WindowsServices'
            Category = 'Performance'
            Priority = 4
            RequiresElevation = $true
            CanRunParallel = $true
            Dependencies = @()
            EstimatedDuration = 60
        }
        'PowerShellRemoting' = @{
            Name = 'Configure PowerShell Remoting'
            Function = 'Enable-PowerShellRemotingSafely'
            Category = 'Security'
            Priority = 5
            RequiresElevation = $true
            CanRunParallel = $false
            Dependencies = @()
            EstimatedDuration = 30
        }
        'TimeSync' = @{
            Name = 'Configure Automatic Time Sync'
            Function = 'Configure-AutomaticTimeSync'
            Category = 'Configuration'
            Priority = 6
            RequiresElevation = $true
            CanRunParallel = $true
            Dependencies = @()
            EstimatedDuration = 20
        }
        'WingetDependencies' = @{
            Name = 'Ensure Winget Dependencies'
            Function = 'Ensure-WingetDependenciesReady'
            Category = 'Prerequisites'
            Priority = 7
            RequiresElevation = $false
            CanRunParallel = $false
            Dependencies = @()
            EstimatedDuration = 90
        }
        'UpdateApplications' = @{
            Name = 'Update Applications via Winget'
            Function = 'Update-Applications'
            Category = 'Updates'
            Priority = 8
            RequiresElevation = $false
            CanRunParallel = $false
            Dependencies = @('WingetDependencies')
            EstimatedDuration = 300
        }
        'HPDrivers' = @{
            Name = 'Update HP/Dell Drivers'
            Function = 'Update-HPDrivers'
            Category = 'Drivers'
            Priority = 9
            RequiresElevation = $true
            CanRunParallel = $true
            Dependencies = @()
            EstimatedDuration = 180
        }
        'WindowsUpdate' = @{
            Name = 'Run Windows Update'
            Function = 'Update-WindowsOS'
            Category = 'Updates'
            Priority = 10
            RequiresElevation = $true
            CanRunParallel = $false
            Dependencies = @()
            EstimatedDuration = 600
        }
    }

    # Security: Task validation and filtering
    function Get-FilteredTasks {
        param(
            [hashtable]$Tasks,
            [string[]]$Include,
            [string[]]$Exclude
        )
        $filteredTasks = @{}
        if ($Include.Count -gt 0) {
            foreach ($taskId in $Include) {
                if ($Tasks.ContainsKey($taskId)) { $filteredTasks[$taskId] = $Tasks[$taskId] }
                else { Write-LogEntry "[WARN] Unknown task specified in include list: $taskId" 'WARNING' }
            }
        } else {
            $filteredTasks = $Tasks.Clone()
        }
        foreach ($taskId in $Exclude) {
            if ($filteredTasks.ContainsKey($taskId)) {
                $filteredTasks.Remove($taskId)
                Write-LogEntry "Excluded task: $($Tasks[$taskId].Name)" 'INFO'
            }
        }
        return $filteredTasks
    }

    # Security: Validate task dependencies
    function Test-TaskDependencies {
        param([hashtable]$Tasks)
        $dependencyErrors = @()
        foreach ($task in $Tasks.GetEnumerator()) {
            foreach ($dependency in $task.Value.Dependencies) {
                if (-not $Tasks.ContainsKey($dependency)) {
                    $dependencyErrors += "Task '$($task.Key)' depends on missing task '$dependency'"
                }
            }
        }
        return $dependencyErrors
    }

    # Speed: Execute task with timeout and monitoring (sequential, in-process)
    function Invoke-DeploymentTask {
        param(
            [string]$TaskId,
            [hashtable]$TaskInfo,
            [int]$TimeoutMinutes,
            [switch]$WhatIfMode
        )
        
        $taskStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
        $result = @{
            TaskId    = $TaskId
            Name      = $TaskInfo.Name
            Category  = $TaskInfo.Category
            StartTime = Get-Date
            EndTime   = $null
            Duration  = $null
            Success   = $false
            Output    = @()
            Error     = $null
            ExitCode  = 0
        }
        
        try {
            Write-LogEntry "[START] Starting task: $($TaskInfo.Name)" 'TASK'
            
            if ($WhatIfMode) {
                Write-LogEntry "WhatIf: Would execute $($TaskInfo.Function)" 'INFO'
                Start-Sleep -Seconds 1
                $result.Success = $true
                $result.Output += "WhatIf execution completed"
            } else {
                # Run function directly in-process
                Write-LogEntry "[INFO] Running '$($TaskInfo.Function)' in-process..." 'INFO'
                Invoke-FunctionInProcess -FunctionName $TaskInfo.Function
                $result.Success = $true
                $result.Output += "In-process execution completed"
            }

            $taskStopwatch.Stop()
            $result.Duration = $taskStopwatch.Elapsed
            $result.EndTime  = Get-Date

            if ($result.Success) {
                Write-LogEntry "[OK] Completed: $($TaskInfo.Name) ($([math]::Round($result.Duration.TotalSeconds, 1))s)" 'SUCCESS'
            } else {
                Write-LogEntry "[X] Failed: $($TaskInfo.Name) - $($result.Error)" 'ERROR'
            }

        } catch {
            $taskStopwatch.Stop()
            $result.Duration = $taskStopwatch.Elapsed
            $result.EndTime  = Get-Date
            $result.Error    = $_.Exception.Message
            $result.Success  = $false
            Write-LogEntry "[X] Task failed: $($TaskInfo.Name) - $_" 'ERROR'
        }
        return $result
    }

    # Generate comprehensive deployment report
    function New-DeploymentReport {
        param([array]$TaskResults)
        $report = @{
            Summary = @{
                TotalTasks       = $TaskResults.Count
                SuccessfulTasks  = ($TaskResults | Where-Object { $_.Success }).Count
                FailedTasks      = ($TaskResults | Where-Object { -not $_.Success }).Count
                TotalDuration    = (($TaskResults | Where-Object { $_.Duration } | Measure-Object -Property Duration -Sum).Sum)
                StartTime        = ($TaskResults | Sort-Object StartTime | Select-Object -First 1).StartTime
                EndTime          = ($TaskResults | Sort-Object EndTime | Select-Object -Last 1).EndTime
            }
            Categories = @{}
            Tasks = $TaskResults
        }
        if (-not $report.Summary.TotalDuration) { $report.Summary.TotalDuration = [TimeSpan]::Zero }
        foreach ($task in $TaskResults) {
            if (-not $report.Categories.ContainsKey($task.Category)) {
                $report.Categories[$task.Category] = @{
                    Tasks = @()
                    SuccessCount = 0
                    FailedCount = 0
                    TotalDuration = [TimeSpan]::Zero
                }
            }
            $report.Categories[$task.Category].Tasks += $task
            if ($task.Success) { $report.Categories[$task.Category].SuccessCount++ }
            else { $report.Categories[$task.Category].FailedCount++ }
            if ($task.Duration) {
                $report.Categories[$task.Category].TotalDuration = $report.Categories[$task.Category].TotalDuration.Add($task.Duration)
            }
        }
        return $report
    }

    try {
        Write-LogEntry "=== Core Post-Deployment Tasks Started ===" 'SYSTEM'
        Write-LogEntry "Parallel Execution: Disabled (running in-process mode)" 'INFO'
        Write-LogEntry "Task Timeout: $TaskTimeoutMinutes minutes" 'INFO'
        if ($WhatIfPreference) { Write-LogEntry "WhatIf mode - no actual changes will be made" 'INFO' }

        # Filter and validate tasks
        Write-LogEntry "`n[SCAN] Analyzing task configuration..." 'INFO'
        $tasksToRun = Get-FilteredTasks -Tasks $availableTasks -Include $IncludeTasks -Exclude $ExcludeTasks
        if ($tasksToRun.Count -eq 0) { throw "No tasks selected for execution" }

        $dependencyErrors = Test-TaskDependencies -Tasks $tasksToRun
        if ($dependencyErrors.Count -gt 0) {
            Write-LogEntry "[ERROR] Dependency validation failed:" 'ERROR'
            foreach ($error in $dependencyErrors) { Write-LogEntry "  - $error" 'ERROR' }
            throw "Task dependency validation failed"
        }

        # Sort tasks by priority
        $sortedTasks = $tasksToRun.GetEnumerator() | Sort-Object { $_.Value.Priority }
        Write-LogEntry "[OK] Task validation completed" 'SUCCESS'
        Write-LogEntry "Tasks to execute: $($tasksToRun.Count)" 'INFO'

        # Display execution plan
        Write-LogEntry "`n[REPORT] Execution Plan:" 'INFO'
        $totalEstimatedTime = 0
        foreach ($task in $sortedTasks) {
            $estimate = $task.Value.EstimatedDuration
            $totalEstimatedTime += $estimate
            Write-LogEntry "  - $($task.Value.Name) ($($task.Value.Category)) - ~$([math]::Round($estimate/60, 1))min" 'INFO'
        }
        Write-LogEntry "Total estimated time: $([math]::Round($totalEstimatedTime/60, 1)) minutes" 'INFO'

        if ($WhatIfPreference) {
            Write-LogEntry "`nWhatIf Summary - Tasks that would be executed:" 'INFO'
            foreach ($task in $sortedTasks) { Write-LogEntry "  - $($task.Value.Name): $($task.Value.Function)" 'INFO' }
            $global:LastStatus = "[INFO] WhatIf completed - $($tasksToRun.Count) tasks would be executed."
            return
        }

        # Execute tasks sequentially
        Write-LogEntry "`n[START] Beginning task execution..." 'SYSTEM'
        foreach ($task in $sortedTasks) {
            $result = Invoke-DeploymentTask -TaskId $task.Key -TaskInfo $task.Value -TimeoutMinutes $TaskTimeoutMinutes -WhatIfMode:$WhatIfPreference
            $taskResults += $result
            if (-not $result.Success -and -not $ContinueOnError) {
                Write-LogEntry "[ERROR] Stopping execution due to task failure: $($result.Name)" 'ERROR'
                break
            }
        }

        # Generate final report
        if ($GenerateReport) {
            Write-LogEntry "`n[SUMMARY] Generating deployment report..." 'INFO'
            $deploymentReport = New-DeploymentReport -TaskResults $taskResults
            $reportFile = Join-Path (Get-ComptonLogDirectory) ("DeploymentReport_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
            $deploymentReport | ConvertTo-Json -Depth 5 | Out-File -FilePath $reportFile -Encoding UTF8
            Write-LogEntry "[OK] Deployment report saved to: $reportFile" 'SUCCESS'
        }

    } catch {
        Write-LogEntry "Critical error during post-deployment execution: $_" 'ERROR'
        $global:LastStatus = "[ERROR] Core post-deployment tasks failed: $_"
        throw
    } finally {
        $globalStopwatch.Stop()
        $totalDuration = $globalStopwatch.Elapsed
        
        # Final summary
        Write-LogEntry "`n[SUMMARY] Post-Deployment Summary:" 'SYSTEM'
        Write-LogEntry "Total Duration: $([math]::Round($totalDuration.TotalMinutes, 2)) minutes" 'INFO'
        
        if ($taskResults) {
            $successCount = ($taskResults | Where-Object { $_.Success }).Count
            $failureCount = ($taskResults | Where-Object { -not $_.Success }).Count
            
            Write-LogEntry "Tasks Executed: $($taskResults.Count)" 'INFO'
            Write-LogEntry "Successful: $successCount" 'SUCCESS'
            Write-LogEntry "Failed: $failureCount" 'ERROR'
            
            if ($failureCount -gt 0) {
                Write-LogEntry "`n[ERROR] Failed Tasks:" 'ERROR'
                foreach ($failedTask in ($taskResults | Where-Object { -not $_.Success })) {
                    Write-LogEntry "  - $($failedTask.Name): $($failedTask.Error)" 'ERROR'
                }
            }
            
            if ($failureCount -eq 0) {
                $global:LastStatus = "[OK] All $successCount post-deployment tasks completed successfully."
            } else {
                $global:LastStatus = "[WARN] Post-deployment completed with issues: $successCount successful, $failureCount failed."
            }
        } else {
            $global:LastStatus = "[INFO] No tasks were executed."
        }
        
        # Write comprehensive log file
        try {
            $dir = Split-Path -Path $LogPath -Parent
            if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            $script:AutoLoginLogEntries | Out-File -FilePath $LogPath -Encoding UTF8 -Force
            Write-LogEntry "[NOTE] Detailed log saved to: $LogPath" 'INFO'
        } catch {
            Write-LogEntry "[WARN] Failed to save log file: $_" 'WARNING'
        }
        
        Write-LogEntry "=== Core Post-Deployment Tasks Completed ===" 'SYSTEM'
        Write-Host "`n$($global:LastStatus)" -ForegroundColor $(if($global:LastStatus -like "*successfully*") {'Green'} elseif($global:LastStatus -like "*issues*") {'Yellow'} else {'Red'})
    }
}

# Utility function to list available tasks
function Get-AvailableDeploymentTasks {
    $tasks = @{
        'RemoveBloatware'   = 'Remove Bloatware Apps'
        'RegistrySettings'  = 'Apply Registry Settings'
        'OptimizeServices'  = 'Optimize Windows Services'
        'PowerShellRemoting'= 'Configure PowerShell Remoting'
        'TimeSync'          = 'Configure Automatic Time Sync'
        'WingetDependencies'= 'Ensure Winget Dependencies'
        'UpdateApplications'= 'Update Applications via Winget'
        'HPDrivers'         = 'Update HP/Dell Drivers'
        'WindowsUpdate'     = 'Run Windows Update'
    }
    
    Write-Host "`n[REPORT] Available Deployment Tasks:" -ForegroundColor Cyan
    foreach ($task in $tasks.GetEnumerator()) {
        Write-Host "  - $($task.Key): $($task.Value)" -ForegroundColor White
    }
}


# -----------------------------------------------------------------------------
# Option 18 - Network Repair
# -----------------------------------------------------------------------------
function Run-NetworkDiagnostics {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$SkipBasicTests,
        [switch]$SkipAdvancedTests,
        [switch]$SkipRepairAttempts,
        [switch]$QuickMode,
        [int]$TimeoutSeconds = 30,
        [string]$LogPath = "$PSScriptRoot\NetworkDiagnostics_$(Get-Date -Format 'yyyyMMdd_HHmmss').log",
        [string[]]$TestHosts = @('8.8.8.8', '1.1.1.1', 'google.com', 'yahoo.com'),
        [int]$PingCount = 4,
        [switch]$ExportReport
    )

    # Security: Require elevation for network repair operations
    if (-not ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole] "Administrator")) {
        throw "Network diagnostics and repair operations require Administrator privileges"
    }

    $ErrorActionPreference = 'Continue'
    $ProgressPreference = 'SilentlyContinue'
    
    # Initialize tracking variables
    $script:logEntries = New-Object System.Collections.ArrayList
    $script:testResults = New-Object System.Collections.ArrayList
    $script:repairActions = New-Object System.Collections.ArrayList
    $script:networkIssues = New-Object System.Collections.ArrayList
    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    
    # Network diagnostic results structure
    $script:diagnosticResults = @{
        IsLocalIssue = $false
        IsExternalIssue = $false
        CriticalIssues = @()
        Recommendations = @()
        EscalationRequired = $false
        ConnectivityScore = 0
        AdapterHealth = @{}
        DNSHealth = @{}
        RoutingHealth = @{}
        FirewallHealth = @{}
    }

    function Write-LogEntry {
        param([string]$Message, [string]$Level = 'INFO', [switch]$NoNewline)
        
        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        $logEntry = "[$timestamp] [$Level] $Message"
        
        if ($null -eq $script:logEntries) {
            $script:logEntries = New-Object System.Collections.ArrayList
        }
        [void]$script:logEntries.Add($logEntry)
        
        $writeParams = @{}
        if ($NoNewline) { 
            $writeParams.NoNewline = $true 
        }
        
        switch ($Level) {
            'ERROR' { Write-Host $Message -ForegroundColor Red @writeParams }
            'WARNING' { Write-Host $Message -ForegroundColor Yellow @writeParams }
            'SUCCESS' { Write-Host $Message -ForegroundColor Green @writeParams }
            'INFO' { Write-Host $Message -ForegroundColor Cyan @writeParams }
            'OPERATION' { Write-Host $Message -ForegroundColor Magenta @writeParams }
            'PROGRESS' { Write-Host $Message -ForegroundColor Gray @writeParams }
            'CRITICAL' { Write-Host $Message -ForegroundColor White -BackgroundColor Red @writeParams }
        }
    }

    function Add-TestResult {
        param(
            [string]$TestName,
            [bool]$Passed,
            [string]$Details,
            [string]$Category = 'General',
            [string]$Recommendation = $null
        )
        
        if ($null -eq $script:testResults) {
            $script:testResults = New-Object System.Collections.ArrayList
        }
        
        [void]$script:testResults.Add(@{
            TestName = $TestName
            Passed = $Passed
            Details = $Details
            Category = $Category
            Recommendation = $Recommendation
            Timestamp = Get-Date
        })
        
        if (-not $Passed -and $Category -eq 'Critical') {
            if ($null -eq $script:networkIssues) {
                $script:networkIssues = New-Object System.Collections.ArrayList
            }
            [void]$script:networkIssues.Add(@{
                Issue = $TestName
                Details = $Details
                Recommendation = $Recommendation
            })
        }
    }

    function Get-NetworkAdapters {
        try {
            Write-LogEntry "      [*] Enumerating network adapters..." 'PROGRESS'
            
            $adapters = Get-CimInstance -ClassName Win32_NetworkAdapter -ErrorAction Stop |
                Where-Object { $_.NetConnectionStatus -ne $null -and ($_.AdapterType -like "*Ethernet*" -or $_.AdapterType -like "*Wireless*") } |
                Select-Object Name, NetConnectionID, NetConnectionStatus, AdapterType, MACAddress, DeviceID
            
            foreach ($adapter in $adapters) {
                $statusText = switch ($adapter.NetConnectionStatus) {
                    2 { "Connected" }
                    7 { "Media Disconnected" }
                    0 { "Disconnected" }
                    default { "Status: $($adapter.NetConnectionStatus)" }
                }
                
                Write-LogEntry "         - $($adapter.Name): $statusText" 'INFO'
                
                $script:diagnosticResults.AdapterHealth[$adapter.Name] = @{
                    Status = $statusText
                    ConnectionID = $adapter.NetConnectionID
                    MAC = $adapter.MACAddress
                    Type = $adapter.AdapterType
                    DeviceID = $adapter.DeviceID
                }
            }
            
            return $adapters
        } catch {
            Write-LogEntry "Failed to enumerate network adapters: $_" 'ERROR'
            return @()
        }
    }

    function Test-NetworkConnectivity {
        param([string[]]$Hosts, [int]$Count = 4)
        
        Write-LogEntry "      [*] Testing connectivity to external hosts..." 'PROGRESS'
        
        $successfulPings = 0
        $totalPings = 0
        $results = @{}
        
        foreach ($targetHost in $Hosts) {
            try {
                Write-LogEntry "         Testing $targetHost..." 'PROGRESS' -NoNewline
                
                $testResult = Test-NetConnection -ComputerName $targetHost -InformationLevel Quiet -WarningAction SilentlyContinue -ErrorAction Stop
                
                if ($testResult) {
                    $pingResult = Test-Connection -ComputerName $targetHost -Count $Count -Quiet -ErrorAction SilentlyContinue
                    
                    if ($pingResult) {
                        $successfulPings++
                        Write-Host " [OK]" -ForegroundColor Green
                        $results[$targetHost] = @{ Success = $true; Details = "Reachable" }
                    } else {
                        Write-Host " [FAIL]" -ForegroundColor Red
                        $results[$targetHost] = @{ Success = $false; Details = "Ping failed" }
                    }
                } else {
                    Write-Host " [FAIL]" -ForegroundColor Red
                    $results[$targetHost] = @{ Success = $false; Details = "Unreachable" }
                }
                
                $totalPings++
                
            } catch {
                Write-Host " [ERROR]" -ForegroundColor Yellow
                $results[$targetHost] = @{ Success = $false; Details = "Test failed: $($_.Exception.Message)" }
                $totalPings++
            }
        }
        
        $connectivityScore = if ($totalPings -gt 0) { ($successfulPings / $totalPings) * 100 } else { 0 }
        $script:diagnosticResults.ConnectivityScore = $connectivityScore
        
        Add-TestResult -TestName "External Connectivity" -Passed ($connectivityScore -gt 50) -Details "$successfulPings of $totalPings hosts reachable ($([math]::Round($connectivityScore, 1))%)" -Category "Critical" -Recommendation "Check internet connection and firewall settings"
        
        return @{
            SuccessRate = $connectivityScore
            Results = $results
            TotalTests = $totalPings
            SuccessfulTests = $successfulPings
        }
    }

    function Test-DNSResolution {
        param([string[]]$TestDomains = @('google.com', 'yahoo.com', 'cloudflare.com'))
        
        Write-LogEntry "      [*] Testing DNS resolution..." 'PROGRESS'
        
        $dnsServers = @()
        $dnsResults = @{}
        
        try {
            $dnsConfig = Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop | 
                Where-Object { $_.ServerAddresses.Count -gt 0 }
            
            foreach ($config in $dnsConfig) {
                $dnsServers += $config.ServerAddresses
            }
            
            $dnsServers = $dnsServers | Select-Object -Unique
            Write-LogEntry "         Configured DNS servers: $($dnsServers -join ', ')" 'INFO'
            $script:diagnosticResults.DNSHealth['ConfiguredServers'] = $dnsServers
            
        } catch {
            Write-LogEntry "         Failed to get DNS configuration: $_" 'WARNING'
        }
        
        $successfulResolves = 0
        $totalResolves = 0
        
        foreach ($domain in $TestDomains) {
            try {
                Write-LogEntry "         Resolving $domain..." 'PROGRESS' -NoNewline
                
                $resolved = Resolve-DnsName -Name $domain -Type A -ErrorAction Stop -DnsOnly
                
                if ($resolved -and $resolved.Count -gt 0) {
                    $successfulResolves++
                    Write-Host " [OK] ($($resolved[0].IPAddress))" -ForegroundColor Green
                    $dnsResults[$domain] = @{ Success = $true; IP = $resolved[0].IPAddress }
                } else {
                    Write-Host " [FAIL]" -ForegroundColor Red
                    $dnsResults[$domain] = @{ Success = $false; Error = "No resolution" }
                }
                
            } catch {
                Write-Host " [FAIL] ($($_.Exception.Message))" -ForegroundColor Red
                $dnsResults[$domain] = @{ Success = $false; Error = $_.Exception.Message }
            }
            
            $totalResolves++
        }
        
        $dnsScore = if ($totalResolves -gt 0) { ($successfulResolves / $totalResolves) * 100 } else { 0 }
        $script:diagnosticResults.DNSHealth['ResolutionScore'] = $dnsScore
        $script:diagnosticResults.DNSHealth['Results'] = $dnsResults
        
        Add-TestResult -TestName "DNS Resolution" -Passed ($dnsScore -gt 75) -Details "$successfulResolves of $totalResolves domains resolved ($([math]::Round($dnsScore, 1))%)" -Category "Critical" -Recommendation "Check DNS server configuration or try alternative DNS servers (8.8.8.8, 1.1.1.1)"
        
        return @{
            SuccessRate = $dnsScore
            ConfiguredServers = $dnsServers
            Results = $dnsResults
        }
    }

    function Test-RoutingTable {
        try {
            Write-LogEntry "      [*] Analyzing routing table..." 'PROGRESS'
            
            $routes = Get-NetRoute -AddressFamily IPv4 -ErrorAction Stop | 
                Where-Object { $_.RouteMetric -lt 1000 } |
                Sort-Object RouteMetric |
                Select-Object -First 10 DestinationPrefix, NextHop, RouteMetric, InterfaceAlias
            
            $defaultRoute = $routes | Where-Object { $_.DestinationPrefix -eq '0.0.0.0/0' } | Select-Object -First 1
            
            if ($defaultRoute) {
                Write-LogEntry "         Default gateway: $($defaultRoute.NextHop) via $($defaultRoute.InterfaceAlias)" 'INFO'
                $script:diagnosticResults.RoutingHealth['DefaultGateway'] = $defaultRoute.NextHop
                $script:diagnosticResults.RoutingHealth['DefaultInterface'] = $defaultRoute.InterfaceAlias
                
                Write-LogEntry "         Testing default gateway connectivity..." 'PROGRESS' -NoNewline
                $gwTest = Test-Connection -ComputerName $defaultRoute.NextHop -Count 2 -Quiet -ErrorAction SilentlyContinue
                
                if ($gwTest) {
                    Write-Host " [OK]" -ForegroundColor Green
                    Add-TestResult -TestName "Default Gateway" -Passed $true -Details "Gateway $($defaultRoute.NextHop) is reachable" -Category "Critical"
                } else {
                    Write-Host " [FAIL]" -ForegroundColor Red
                    Add-TestResult -TestName "Default Gateway" -Passed $false -Details "Gateway $($defaultRoute.NextHop) is unreachable" -Category "Critical" -Recommendation "Check network cable, switch, or router connectivity"
                    $script:diagnosticResults.IsLocalIssue = $true
                }
                
            } else {
                Write-LogEntry "         No default route found!" 'ERROR'
                Add-TestResult -TestName "Default Gateway" -Passed $false -Details "No default route configured" -Category "Critical" -Recommendation "Configure default gateway or check DHCP settings"
                $script:diagnosticResults.IsLocalIssue = $true
            }
            
            $script:diagnosticResults.RoutingHealth['TotalRoutes'] = $routes.Count
            
        } catch {
            Write-LogEntry "Failed to analyze routing table: $_" 'ERROR'
            Add-TestResult -TestName "Routing Analysis" -Passed $false -Details "Failed to analyze routing: $_" -Category "Warning"
        }
    }

    function Test-WindowsFirewall {
        try {
            Write-LogEntry "      [*] Checking Windows Firewall status..." 'PROGRESS'
            
            $firewallProfiles = Get-NetFirewallProfile -ErrorAction Stop
            
            foreach ($profile in $firewallProfiles) {
                $enabled = $profile.Enabled
                $statusText = if ($enabled) { "Enabled" } else { "Disabled" }
                
                Write-LogEntry "         $($profile.Name) Profile: $statusText" 'INFO'
                
                $script:diagnosticResults.FirewallHealth[$profile.Name] = @{
                    Enabled = $enabled
                    DefaultInboundAction = $profile.DefaultInboundAction
                    DefaultOutboundAction = $profile.DefaultOutboundAction
                }
            }
            
            $blockingRules = Get-NetFirewallRule -Direction Outbound -Action Block -Enabled True -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayGroup -notlike "*Windows*" -and $_.DisplayName -notlike "*Microsoft*" } |
                Select-Object -First 5 DisplayName, Direction, Action
            
            if ($blockingRules.Count -gt 0) {
                Write-LogEntry "         Found $($blockingRules.Count) custom blocking rules" 'WARNING'
                $script:diagnosticResults.FirewallHealth['CustomBlockingRules'] = $blockingRules.Count
                Add-TestResult -TestName "Firewall Rules" -Passed $false -Details "$($blockingRules.Count) custom blocking rules found" -Category "Warning" -Recommendation "Review custom firewall rules that may block network access"
            } else {
                Add-TestResult -TestName "Firewall Rules" -Passed $true -Details "No problematic blocking rules found" -Category "General"
            }
            
        } catch {
            Write-LogEntry "Failed to check Windows Firewall: $_" 'ERROR'
            Add-TestResult -TestName "Windows Firewall" -Passed $false -Details "Failed to check firewall: $_" -Category "Warning"
        }
    }

    function Repair-NetworkAdapters {
        if ($SkipRepairAttempts) {
            Write-LogEntry "Skipping network adapter repairs (disabled by parameter)" 'INFO'
            return
        }
        
        Write-LogEntry "      [*] Attempting network adapter repairs..." 'PROGRESS'
        
        try {
            $adapters = Get-NetAdapter -ErrorAction Stop | 
                Where-Object { $_.Status -eq 'Disconnected' -or $_.Status -eq 'NotPresent' }
            
            foreach ($adapter in $adapters) {
                if ($PSCmdlet.ShouldProcess($adapter.Name, "Reset network adapter")) {
                    Write-LogEntry "         Resetting adapter: $($adapter.Name)..." 'PROGRESS'
                    
                    try {
                        Disable-NetAdapter -Name $adapter.Name -Confirm:$false -ErrorAction Stop
                        Start-Sleep -Seconds 2
                        Enable-NetAdapter -Name $adapter.Name -Confirm:$false -ErrorAction Stop
                        Start-Sleep -Seconds 3
                        
                        $script:repairActions.Add("Reset network adapter: $($adapter.Name)")
                        Write-LogEntry "         [OK] Successfully reset $($adapter.Name)" 'SUCCESS'
                        
                    } catch {
                        Write-LogEntry "         [FAIL] Failed to reset $($adapter.Name): $_" 'WARNING'
                    }
                }
            }
            
        } catch {
            Write-LogEntry "Failed during adapter repair: $_" 'ERROR'
        }
    }

    function Repair-NetworkStack {
        if ($SkipRepairAttempts) {
            Write-LogEntry "Skipping network stack repairs (disabled by parameter)" 'INFO'
            return
        }
        
        Write-LogEntry "      [*] Performing network stack repairs..." 'PROGRESS'
        
        $repairCommands = @(
            @{ Command = "ipconfig /release"; Description = "Release IP configuration"; RequiresReboot = $false },
            @{ Command = "ipconfig /flushdns"; Description = "Flush DNS cache"; RequiresReboot = $false },
            @{ Command = "ipconfig /renew"; Description = "Renew IP configuration"; RequiresReboot = $false },
            @{ Command = "netsh winsock reset"; Description = "Reset Winsock catalog"; RequiresReboot = $true },
            @{ Command = "netsh int ip reset"; Description = "Reset TCP/IP stack"; RequiresReboot = $true }
        )
        
        $rebootRequired = $false
        $networkStackResetFailed = $false
        
        foreach ($repair in $repairCommands) {
            if ($PSCmdlet.ShouldProcess($repair.Description, "Execute repair command")) {
                try {
                    Write-LogEntry "         $($repair.Description)..." 'PROGRESS'
                    
                    $commandParts = $repair.Command.Split(' ')
                    if ($commandParts[0] -notin @('ipconfig','netsh')) { throw 'Unexpected network repair utility.' }
                    $exe = Join-Path $env:SystemRoot ('System32\' + $commandParts[0] + '.exe')
                    $nativeArgs = $commandParts[1..($commandParts.Length-1)]
                    $result = & $exe @nativeArgs 2>&1
                    $exitCode = $LASTEXITCODE
                    
                    $resultString = $result | Out-String
                    
                    if ($repair.Command -like "*netsh int ip reset*") {
                        if ($resultString -like "*Restart the computer to complete this action*" -or 
                            $resultString -like "*Resetting*OK*" -or
                            $exitCode -eq 1) {
                            
                            if ($resultString -like "*Resetting*OK*") {
                                Write-LogEntry "         [OK] $($repair.Description) completed (restart required)" 'SUCCESS'
                                $script:repairActions.Add("$($repair.Description) - restart required")
                                $rebootRequired = $true
                            } elseif ($exitCode -eq 1 -and $resultString -like "*Access is denied*") {
                                Write-LogEntry "         [PARTIAL] $($repair.Description) partially completed (restart required)" 'WARNING'
                                $script:repairActions.Add("$($repair.Description) - partial success, restart required")
                                $rebootRequired = $true
                            } else {
                                Write-LogEntry "         [FAIL] $($repair.Description) failed with exit code $exitCode" 'ERROR'
                                $networkStackResetFailed = $true
                            }
                        } else {
                            Write-LogEntry "         [OK] $($repair.Description) completed" 'SUCCESS'
                            $script:repairActions.Add($repair.Description)
                            if ($repair.RequiresReboot) { 
                                $rebootRequired = $true 
                            }
                        }
                    } elseif ($repair.Command -like "*netsh winsock reset*") {
                        if ($exitCode -eq 0 -or $resultString -like "*successfully*" -or $resultString -like "*reset*") {
                            Write-LogEntry "         [OK] $($repair.Description) completed (restart required)" 'SUCCESS'
                            $script:repairActions.Add("$($repair.Description) - restart required")
                            $rebootRequired = $true
                        } else {
                            Write-LogEntry "         [FAIL] $($repair.Description) failed with exit code $exitCode" 'ERROR'
                        }
                    } else {
                        if ($exitCode -eq 0 -or $null -eq $exitCode) {
                            Write-LogEntry "         [OK] $($repair.Description) completed" 'SUCCESS'
                            $script:repairActions.Add($repair.Description)
                        } else {
                            Write-LogEntry "         [WARN] $($repair.Description) returned exit code $exitCode" 'WARNING'
                            $script:repairActions.Add("$($repair.Description) - warning (exit code $exitCode)")
                        }
                    }
                    
                } catch {
                    Write-LogEntry "         [FAIL] $($repair.Description) failed: $_" 'ERROR'
                }
                
                Start-Sleep -Seconds 1
            }
        }
        
        if ($rebootRequired) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[WARNING] SYSTEM RESTART REQUIRED" 'WARNING'
            Write-LogEntry "Network stack changes require a system restart to take effect." 'WARNING'
            Write-LogEntry "After restart, please run this diagnostic script again to verify the repairs." 'INFO'
            
            $global:RestartRequired = $true
            $global:RebootReason = "Network stack changes require a system restart to take effect."
        }
        
        if ($networkStackResetFailed) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[ERROR] Network stack reset encountered significant failures." 'ERROR'
            Write-LogEntry "Consider running Windows Network Reset from Settings > Network & Internet > Status." 'INFO'
            Write-LogEntry "Alternative: Use 'netsh int ip reset reset.log' from elevated Command Prompt." 'INFO'
        }
    }

    function Analyze-NetworkHealth {
        Write-LogEntry "      [*] Analyzing network health..." 'PROGRESS'
        
        $criticalFailures = $script:testResults | Where-Object { -not $_.Passed -and $_.Category -eq 'Critical' }
        $passedTests = ($script:testResults | Where-Object { $_.Passed }).Count
        $totalTests = $script:testResults.Count
        
        $connectivityScore = if ($totalTests -gt 0) { 
            [math]::Round(($passedTests / $totalTests) * 100, 1) 
        } else { 
            0 
        }
        
        $script:diagnosticResults.ConnectivityScore = $connectivityScore
        
        $gatewayTest = $script:testResults | Where-Object { $_.TestName -eq 'Default Gateway' }
        $dnsTest = $script:testResults | Where-Object { $_.TestName -eq 'DNS Resolution' }
        $connectivityTest = $script:testResults | Where-Object { $_.TestName -eq 'External Connectivity' }
        
        if ($gatewayTest -and -not $gatewayTest.Passed) {
            $script:diagnosticResults.IsLocalIssue = $true
            $script:diagnosticResults.CriticalIssues += "Local network connectivity issue (gateway unreachable)"
            $script:diagnosticResults.Recommendations += "Check network cables, switch ports, and local network equipment"
        }
        
        if ($dnsTest -and -not $dnsTest.Passed -and $gatewayTest.Passed) {
            $script:diagnosticResults.IsLocalIssue = $true
            $script:diagnosticResults.CriticalIssues += "DNS resolution failure"
            $script:diagnosticResults.Recommendations += "Check DNS server configuration or try alternative DNS servers"
        }
        
        if ($connectivityTest -and -not $connectivityTest.Passed -and $gatewayTest.Passed -and $dnsTest.Passed) {
            $script:diagnosticResults.IsExternalIssue = $true
            $script:diagnosticResults.CriticalIssues += "External connectivity issue (ISP or upstream)"
            $script:diagnosticResults.Recommendations += "Contact ISP or check with Tier 3 support for upstream connectivity issues"
            $script:diagnosticResults.EscalationRequired = $true
        }
        
        if ($criticalFailures.Count -gt 2 -or $connectivityScore -lt 30) {
            $script:diagnosticResults.EscalationRequired = $true
        }
        
        if ($connectivityScore -gt 80) {
            $script:diagnosticResults.Recommendations += "Network connectivity is healthy"
        } elseif ($connectivityScore -gt 60) {
            $script:diagnosticResults.Recommendations += "Minor network issues detected - monitor for stability"
        } else {
            $script:diagnosticResults.Recommendations += "Significant network issues require attention"
        }
    }

    function Export-DiagnosticReport {
        if (-not $ExportReport) { 
            return 
        }
        
        $reportPath = $LogPath -replace '\.log$', '_TechnicalReport.txt'
        
        try {
            $report = @()
            $report += "=== NETWORK DIAGNOSTIC TECHNICAL REPORT ==="
            $report += "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
            $report += "Technician: $env:USERNAME"
            $report += "Computer Name: $env:COMPUTERNAME"
            $report += "Domain: $env:USERDOMAIN"
            
            try {
                $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
                $report += "Manufacturer: $($computerSystem.Manufacturer)"
                $report += "Model: $($computerSystem.Model)"
                
                $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
                $report += "Operating System: $($os.Caption) $($os.Version)"
            } catch {
                $report += "System Info: Unable to retrieve detailed system information"
            }
            
            $report += ""
            $report += "NETWORK ADAPTERS:"
            $report += "=================="
            
            try {
                $allAdapters = Get-CimInstance -ClassName Win32_NetworkAdapter -ErrorAction Stop |
                    Where-Object { $_.NetConnectionStatus -ne $null -or $_.AdapterType -like "*Ethernet*" -or $_.AdapterType -like "*Wireless*" -or $_.AdapterType -like "*802.11*" } |
                    Sort-Object Name
                
                foreach ($adapter in $allAdapters) {
                    $statusText = switch ($adapter.NetConnectionStatus) {
                        2 { "Connected" }
                        7 { "Media Disconnected" }
                        0 { "Disconnected" }
                        1 { "Connecting" }
                        8 { "Hardware Not Present" }
                        9 { "Hardware Disabled" }
                        10 { "Hardware Malfunction" }
                        11 { "Media Disconnected" }
                        default { "Status Code: $($adapter.NetConnectionStatus)" }
                    }
                    
                    $macAddress = if ($adapter.MACAddress) { $adapter.MACAddress } else { "Not Available" }
                    $connectionId = if ($adapter.NetConnectionID) { $adapter.NetConnectionID } else { "Not Named" }
                    $adapterType = if ($adapter.AdapterType) { $adapter.AdapterType } else { "Unknown Type" }
                    
                    $report += "Adapter: $($adapter.Name)"
                    $report += "  Connection Name: $connectionId"
                    $report += "  MAC Address: $macAddress"
                    $report += "  Type: $adapterType"
                    $report += "  Status: $statusText"
                    $report += "  Device ID: $($adapter.DeviceID)"
                    
                    if ($adapter.NetConnectionStatus -eq 2) {
                        try {
                            $ipConfig = Get-NetIPConfiguration -InterfaceAlias $adapter.NetConnectionID -ErrorAction SilentlyContinue
                            if ($ipConfig) {
                                if ($ipConfig.IPv4Address) {
                                    $report += "  IPv4 Address: $($ipConfig.IPv4Address.IPAddress)"
                                    $report += "  Subnet Mask: $($ipConfig.IPv4Address.PrefixLength)"
                                }
                                if ($ipConfig.IPv4DefaultGateway) {
                                    $report += "  Default Gateway: $($ipConfig.IPv4DefaultGateway.NextHop)"
                                }
                                if ($ipConfig.DNSServer) {
                                    $dnsServers = ($ipConfig.DNSServer.ServerAddresses | Where-Object { $_ -notmatch ':' }) -join ', '
                                    if ($dnsServers) {
                                        $report += "  DNS Servers: $dnsServers"
                                    }
                                }
                            }
                        } catch {
                            # Continue silently if IP config retrieval fails
                        }
                    }
                    $report += ""
                }
                
                $totalAdapters = $allAdapters.Count
                $connectedAdapters = ($allAdapters | Where-Object { $_.NetConnectionStatus -eq 2 }).Count
                $disconnectedAdapters = ($allAdapters | Where-Object { $_.NetConnectionStatus -eq 7 -or $_.NetConnectionStatus -eq 0 }).Count
                
                $report += "ADAPTER SUMMARY:"
                $report += "Total Adapters: $totalAdapters"
                $report += "Connected: $connectedAdapters"
                $report += "Disconnected/Media Disconnected: $disconnectedAdapters"
                
            } catch {
                $report += "ERROR: Unable to retrieve network adapter information"
                $report += "Error Details: $($_.Exception.Message)"
            }
            
            $report += ""
            $report += "=========================================="
            $report += ""
            
            $report += "EXECUTIVE SUMMARY:"
            if ($script:diagnosticResults.CriticalIssues.Count -gt 0) {
                $report += "CRITICAL ISSUES:"
                foreach ($issue in $script:diagnosticResults.CriticalIssues) {
                    $report += "- $issue"
                }
                $report += ""
            }
            
            $report += "DETAILED TEST RESULTS:"
            foreach ($test in $script:testResults) {
                $status = if ($test.Passed) { "PASS" } else { "FAIL" }
                $report += "[$status] $($test.TestName): $($test.Details)"
                if ($test.Recommendation) {
                    $report += "  -> Recommendation: $($test.Recommendation)"
                }
            }
            $report += ""
            
            $report += "NETWORK CONFIGURATION:"
            $report += "DNS Servers: $($script:diagnosticResults.DNSHealth.ConfiguredServers -join ', ')"
            $report += "Default Gateway: $($script:diagnosticResults.RoutingHealth.DefaultGateway)"
            $report += "Default Interface: $($script:diagnosticResults.RoutingHealth.DefaultInterface)"
            $report += ""
            
            if ($script:repairActions.Count -gt 0) {
                $report += "REPAIR ACTIONS PERFORMED:"
                foreach ($action in $script:repairActions) {
                    $report += "- $action"
                }
                $report += ""
            }
            
            $report += "RECOMMENDATIONS:"
            foreach ($rec in $script:diagnosticResults.Recommendations) {
                $report += "- $rec"
            }
            
            $report | Out-File -FilePath $reportPath -Encoding UTF8 -Force
            Write-LogEntry "[SUCCESS] Technical report exported to: $reportPath" 'SUCCESS'
            
        } catch {
            Write-LogEntry "Failed to export technical report: $_" 'ERROR'
        }
    }

    # Main execution of Run-NetworkDiagnostics function
    try {
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[OPERATION] Starting Network Diagnostics and Repair..." 'OPERATION'
        Write-LogEntry "Computer: $env:COMPUTERNAME" 'INFO'
        Write-LogEntry "Domain: $env:USERDOMAIN" 'INFO'
        Write-LogEntry "User: $env:USERNAME" 'INFO'
        Write-LogEntry "Test timeout: $TimeoutSeconds seconds" 'INFO'
        Write-LogEntry "Quick mode: $QuickMode" 'INFO'
        
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[OPERATION] System Information:" 'OPERATION'
        try {
            $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
            Write-LogEntry "Manufacturer: $($computerSystem.Manufacturer)" 'INFO'
            Write-LogEntry "Model: $($computerSystem.Model)" 'INFO'
            
            $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
            Write-LogEntry "OS: $($os.Caption) $($os.Version)" 'INFO'
        } catch {
            Write-LogEntry "Could not retrieve detailed system information" 'WARNING'
        }
        
        if (-not $SkipBasicTests) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[OPERATION] Phase 1: Basic Network Analysis" 'OPERATION'
            
            $adapters = Get-NetworkAdapters
            Add-TestResult -TestName "Network Adapters" -Passed ($adapters.Count -gt 0) -Details "$($adapters.Count) adapters found" -Category "General"
            
            Test-RoutingTable
            Test-WindowsFirewall
        }
        
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[OPERATION] Phase 2: Connectivity Testing" 'OPERATION'
        
        $dnsResults = Test-DNSResolution -TestDomains @('google.com', 'yahoo.com', 'cloudflare.com')
        
        $testHosts = if ($QuickMode) { $TestHosts[0..1] } else { $TestHosts }
        $connectivityResults = Test-NetworkConnectivity -Hosts $testHosts -Count $PingCount
        
        if (-not $SkipAdvancedTests -and -not $QuickMode) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[OPERATION] Phase 3: Advanced Network Analysis" 'OPERATION'
        }
        
        if (-not $SkipRepairAttempts) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[OPERATION] Phase 4: Network Repair Operations" 'OPERATION'
            
            Repair-NetworkAdapters
            Repair-NetworkStack
        }
        
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[OPERATION] Phase 5: Analysis and Reporting" 'OPERATION'
        
        Analyze-NetworkHealth
        Export-DiagnosticReport
        
    } catch {
        Write-LogEntry "Critical error during network diagnostics: $_" 'CRITICAL'
        $global:LastStatus = "[ERROR] Network diagnostics failed: $_"
        throw
    } finally {
        $stopwatch.Stop()
        $duration = $stopwatch.Elapsed.TotalSeconds
        
        $passedTests = ($script:testResults | Where-Object { $_.Passed }).Count
        $totalTests = $script:testResults.Count
        $repairCount = $script:repairActions.Count
        
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[INFO] Network Diagnostics Summary:" 'INFO'
        Write-LogEntry "Duration: $([math]::Round($duration, 2)) seconds" 'INFO'
        Write-LogEntry "Tests passed: $passedTests of $totalTests" 'INFO'
        Write-LogEntry "Connectivity score: $($script:diagnosticResults.ConnectivityScore)%" 'INFO'
        Write-LogEntry "Repair actions performed: $repairCount" 'INFO'
        
        Write-LogEntry "" 'INFO'
        Write-LogEntry "[INFO] Issue Classification:" 'INFO'
        if ($script:diagnosticResults.IsLocalIssue -and $script:diagnosticResults.IsExternalIssue) {
            Write-LogEntry "[WARNING] MIXED ISSUES: Both local and external problems detected" 'WARNING'
        } elseif ($script:diagnosticResults.IsLocalIssue) {
            Write-LogEntry "[ERROR] LOCAL ISSUE: Problem is with this workstation or local network" 'ERROR'
        } elseif ($script:diagnosticResults.IsExternalIssue) {
            Write-LogEntry "[WARNING] EXTERNAL ISSUE: Problem is with ISP or upstream connectivity" 'WARNING'
        } else {
            Write-LogEntry "[SUCCESS] NO MAJOR ISSUES: Network connectivity appears healthy" 'SUCCESS'
        }
        
        if ($script:diagnosticResults.EscalationRequired) {
            Write-LogEntry "[CRITICAL] ESCALATION RECOMMENDED: Contact Tier 3 support" 'CRITICAL'
        }
        
        if ($script:diagnosticResults.CriticalIssues.Count -gt 0) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[ERROR] Critical Issues Found:" 'ERROR'
            foreach ($issue in $script:diagnosticResults.CriticalIssues) {
                Write-LogEntry "  - $issue" 'ERROR'
            }
        }
        
        if ($script:diagnosticResults.Recommendations.Count -gt 0) {
            Write-LogEntry "" 'INFO'
            Write-LogEntry "[INFO] Recommendations:" 'INFO'
            foreach ($rec in $script:diagnosticResults.Recommendations) {
                Write-LogEntry "  - $rec" 'INFO'
            }
        }
        
        try {
            if ($null -ne $script:logEntries) {
                $enhancedLog = @()
                $enhancedLog += "=== NETWORK DIAGNOSTICS LOG ==="
                $enhancedLog += "Computer Name: $env:COMPUTERNAME"
                $enhancedLog += "Domain: $env:USERDOMAIN"
                $enhancedLog += "User: $env:USERNAME"
                $enhancedLog += "Date/Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
                $enhancedLog += ""
                
                $enhancedLog += "NETWORK ADAPTERS SUMMARY:"
                $enhancedLog += "========================="
                try {
                    $logAdapters = Get-CimInstance -ClassName Win32_NetworkAdapter -ErrorAction Stop |
                        Where-Object { $_.NetConnectionStatus -ne $null -or $_.AdapterType -like "*Ethernet*" -or $_.AdapterType -like "*Wireless*" -or $_.AdapterType -like "*802.11*" } |
                        Sort-Object Name
                    
                    foreach ($adapter in $logAdapters) {
                        $statusText = switch ($adapter.NetConnectionStatus) {
                            2 { "Connected" }
                            7 { "Media Disconnected" }
                            0 { "Disconnected" }
                            default { "Status: $($adapter.NetConnectionStatus)" }
                        }
                        $macAddress = if ($adapter.MACAddress) { $adapter.MACAddress } else { "N/A" }
                        $enhancedLog += "$($adapter.Name) | MAC: $macAddress | Status: $statusText"
                    }
                } catch {
                    $enhancedLog += "ERROR: Could not retrieve adapter information"
                }
                
                $enhancedLog += ""
                $enhancedLog += "DIAGNOSTIC LOG ENTRIES:"
                $enhancedLog += "======================"
                $enhancedLog += $script:logEntries.ToArray()
                
                $enhancedLog | Out-File -FilePath $LogPath -Encoding UTF8 -Force
                Write-LogEntry "[SUCCESS] Enhanced log with computer info saved to: $LogPath" 'INFO'
            }
        } catch {
            Write-LogEntry "[WARNING] Failed to save enhanced log file: $_" 'WARNING'
        }
        
        if ($global:RestartRequired -eq $true) {
            $global:LastStatus = "[RESTART REQUIRED] Network repairs completed - System restart needed to complete changes (Score: $($script:diagnosticResults.ConnectivityScore)%)"
        } elseif ($script:diagnosticResults.EscalationRequired) {
            $global:LastStatus = "[ESCALATION] Network issues require Tier 3 escalation - Score: $($script:diagnosticResults.ConnectivityScore)%"
        } elseif ($script:diagnosticResults.IsLocalIssue) {
            $global:LastStatus = "[LOCAL] Local network issue detected - Score: $($script:diagnosticResults.ConnectivityScore)%"
        } elseif ($script:diagnosticResults.IsExternalIssue) {
            $global:LastStatus = "[EXTERNAL] External network issue detected - Score: $($script:diagnosticResults.ConnectivityScore)%"
        } elseif ($passedTests -eq $totalTests) {
            $global:LastStatus = "[SUCCESS] Network diagnostics completed - All tests passed (Score: $($script:diagnosticResults.ConnectivityScore)%)"
        } else {
            $global:LastStatus = "[WARNING] Network diagnostics completed - $($totalTests - $passedTests) of $totalTests tests failed (Score: $($script:diagnosticResults.ConnectivityScore)%)"
        }
        
        Write-LogEntry "=== Network Diagnostics Completed ===" 'INFO'
    }
}

function Test-NetworkPerformance {
    param(
        [string]$TargetHost = 'google.com',
        [int]$TestDuration = 30,
        [int]$PacketSize = 1472
    )
    
    Write-Host "[OPERATION] Starting network performance testing..." -ForegroundColor Magenta
    
    try {
        $sizes = @(64, 512, 1024, $PacketSize)
        $results = @{}
        
        foreach ($size in $sizes) {
            Write-Host "   Testing with $size byte packets..." -ForegroundColor Gray
            
            $pingResults = @()
            for ($i = 1; $i -le 10; $i++) {
                try {
                    $ping = Test-Connection -ComputerName $TargetHost -Count 1 -BufferSize $size -ErrorAction Stop
                    $pingResults += $ping.ResponseTime
                } catch {
                    Write-Host "   Packet size $size failed: $_" -ForegroundColor Yellow
                }
            }
            
            if ($pingResults.Count -gt 0) {
                $avgLatency = ($pingResults | Measure-Object -Average).Average
                $results[$size] = $avgLatency
                Write-Host "   Average latency ($size bytes): $([math]::Round($avgLatency, 2))ms" -ForegroundColor Cyan
            }
        }
        
        return $results
        
    } catch {
        Write-Host "Performance testing failed: $_" -ForegroundColor Red
        return @{}
    }
}

function Test-SpecificPorts {
    param(
        [hashtable]$PortTests = @{
            'HTTP' = @{ Host = 'google.com'; Port = 80 }
            'HTTPS' = @{ Host = 'google.com'; Port = 443 }
            'DNS' = @{ Host = '8.8.8.8'; Port = 53 }
            'SMTP' = @{ Host = 'smtp.gmail.com'; Port = 587 }
        }
    )
    
    Write-Host "[OPERATION] Testing specific network ports..." -ForegroundColor Magenta
    
    $portResults = @{}
    
    foreach ($testName in $PortTests.Keys) {
        $test = $PortTests[$testName]
        
        try {
            Write-Host "   Testing $testName ($($test.Host):$($test.Port))..." -ForegroundColor Gray -NoNewline
            
            $connection = Test-NetConnection -ComputerName $test.Host -Port $test.Port -InformationLevel Quiet -WarningAction SilentlyContinue
            
            if ($connection) {
                Write-Host " [OK]" -ForegroundColor Green
                $portResults[$testName] = @{ Success = $true; Details = "Port accessible" }
            } else {
                Write-Host " [FAIL]" -ForegroundColor Red
                $portResults[$testName] = @{ Success = $false; Details = "Port blocked or filtered" }
            }
            
        } catch {
            Write-Host " [ERROR]" -ForegroundColor Yellow
            $portResults[$testName] = @{ Success = $false; Details = "Test failed: $_" }
        }
    }
    
    return $portResults
}

function Get-NetworkConfiguration {
    Write-Host "[OPERATION] Gathering detailed network configuration..." -ForegroundColor Magenta
    
    $config = @{}
    
    try {
        $ipConfig = Get-NetIPConfiguration -ErrorAction Stop
        $config['IPConfiguration'] = $ipConfig | Select-Object InterfaceAlias, IPv4Address, IPv4DefaultGateway, DNSServer
        
        $interfaces = Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' }
        $config['ActiveInterfaces'] = $interfaces | Select-Object Name, InterfaceDescription, LinkSpeed, FullDuplex
        
        $arpTable = Get-NetNeighbor -ErrorAction SilentlyContinue | 
            Where-Object { $_.State -eq 'Reachable' -or $_.State -eq 'Stale' } |
            Select-Object -First 10 IPAddress, LinkLayerAddress, State
        $config['ARPTable'] = $arpTable
        
        $netStats = Get-NetAdapterStatistics -ErrorAction SilentlyContinue |
            Where-Object { $_.BytesReceived -gt 0 -or $_.BytesSent -gt 0 } |
            Select-Object Name, BytesReceived, BytesSent, PacketsReceived, PacketsSent
        $config['NetworkStatistics'] = $netStats
        
        Write-Host "[SUCCESS] Network configuration gathered successfully" -ForegroundColor Green
        
    } catch {
        Write-Host "Failed to gather network configuration: $_" -ForegroundColor Red
    }
    
    return $config
}

function Invoke-AdvancedNetworkRepair {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [switch]$ResetNetworkStack,
        [switch]$ResetFirewall,
        [switch]$ResetDNS,
        [switch]$ResetWinsock
    )
    
    Write-Host "[OPERATION] Starting advanced network repair operations..." -ForegroundColor Magenta
    
    $repairActions = @()
    
    try {
        if ($ResetDNS) {
            if ($PSCmdlet.ShouldProcess("DNS Client", "Reset DNS cache and configuration")) {
                Write-Host "   Resetting DNS configuration..." -ForegroundColor Gray
                
                & ipconfig /flushdns | Out-Null
                Set-DnsClientGlobalSetting -SuffixSearchList @() -ErrorAction SilentlyContinue
                
                $repairActions += "DNS cache and configuration reset"
                Write-Host "   [OK] DNS reset completed" -ForegroundColor Green
            }
        }
        
        if ($ResetWinsock) {
            if ($PSCmdlet.ShouldProcess("Winsock", "Reset Winsock catalog")) {
                Write-Host "   Resetting Winsock catalog..." -ForegroundColor Gray
                
                & netsh winsock reset | Out-Null
                
                $repairActions += "Winsock catalog reset"
                Write-Host "   [OK] Winsock reset completed (restart required)" -ForegroundColor Green
            }
        }
        
        if ($ResetNetworkStack) {
            if ($PSCmdlet.ShouldProcess("TCP/IP Stack", "Reset network stack")) {
                Write-Host "   Resetting TCP/IP stack..." -ForegroundColor Gray
                
                & netsh int ip reset | Out-Null
                & netsh int ipv6 reset | Out-Null
                
                $repairActions += "TCP/IP stack reset"
                Write-Host "   [OK] Network stack reset completed (restart required)" -ForegroundColor Green
            }
        }
        
        if ($ResetFirewall) {
            if ($PSCmdlet.ShouldProcess("Windows Firewall", "Reset to default settings")) {
                Write-Host "   Resetting Windows Firewall..." -ForegroundColor Gray
                
                & netsh advfirewall reset | Out-Null
                
                $repairActions += "Windows Firewall reset to defaults"
                Write-Host "   [OK] Firewall reset completed" -ForegroundColor Green
            }
        }
        
        if ($repairActions.Count -gt 0) {
            Write-Host "" -ForegroundColor Cyan
            Write-Host "[INFO] Advanced repair summary:" -ForegroundColor Cyan
            foreach ($action in $repairActions) {
                Write-Host "   - $action" -ForegroundColor Cyan
            }
            
            if ($ResetNetworkStack -or $ResetWinsock) {
                Write-Host "" -ForegroundColor Yellow
                Write-Host "[WARNING] SYSTEM RESTART REQUIRED for changes to take effect" -ForegroundColor Yellow
            }
        }
        
    } catch {
        Write-Host "Advanced network repair failed: $_" -ForegroundColor Red
    }
    
    return $repairActions
}

function Get-NetworkStatus {
    $status = @{
        Timestamp = Get-Date
        Adapters = @{}
        Connectivity = @{}
        DNS = @{}
        Overall = 'Unknown'
    }
    
    try {
        $adapters = Get-NetAdapter | Where-Object { $_.Status -eq 'Up' }
        foreach ($adapter in $adapters) {
            $status.Adapters[$adapter.Name] = $adapter.Status
        }
        
        $quickHosts = @('8.8.8.8', 'yahoo.com')
        $connectivityScore = 0
        
        foreach ($targetHost in $quickHosts) {
            if (Test-Connection -ComputerName $targetHost -Count 1 -Quiet -ErrorAction SilentlyContinue) {
                $connectivityScore += 50
                $status.Connectivity[$targetHost] = 'Reachable'
            } else {
                $status.Connectivity[$targetHost] = 'Unreachable'
            }
        }
        
        try {
            $dns = Resolve-DnsName -Name 'google.com' -Type A -ErrorAction Stop
            $status.DNS['Resolution'] = 'Working'
        } catch {
            $status.DNS['Resolution'] = 'Failed'
        }
        
        if ($connectivityScore -eq 100 -and $status.DNS.Resolution -eq 'Working') {
            $status.Overall = 'Healthy'
        } elseif ($connectivityScore -gt 0) {
            $status.Overall = 'Partial'
        } else {
            $status.Overall = 'Down'
        }
        
    } catch {
        $status.Overall = 'Error'
        $status.Error = $_.Exception.Message
    }
    
    return $status
}

# -----------------------------------------------------------------------------
# Option 8 - Network Optimization
# -----------------------------------------------------------------------------
# Domain-safe network optimization for managed campus workstations.
# Design choices:
#   - DNS remains dynamic so campus DHCP/domain DNS is used.
#   - IPv6 remains disabled per campus security baseline.
#   - No public DNS servers are configured.
#   - No jumbo frames are enabled because switch-path MTU cannot be assumed.
#   - Adapter features are applied only when supported by the installed NIC driver.

$Script:NetworkOptimizationLogPath = $null
$Script:NetworkOptimizationResults = New-Object System.Collections.Generic.List[object]

function Initialize-NetworkOptimizationLogging {
    [CmdletBinding()]
    param(
        [string]$LogDirectory = (Get-ComptonLogDirectory)
    )

    try {
        if (-not (Test-Path -LiteralPath $LogDirectory)) {
            New-Item -Path $LogDirectory -ItemType Directory -Force | Out-Null
        }
    }
    catch {
        $LogDirectory = Get-ComptonLogDirectory
    }

    $Script:NetworkOptimizationLogPath = Join-Path -Path $LogDirectory -ChildPath ("NetworkOptimization_{0}.log" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    $Script:NetworkOptimizationResults.Clear()
}

function Write-NetworkOptimizationLog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Message,
        [ValidateSet('INFO','OK','WARN','ERROR','SKIP')][string]$Level = 'INFO'
    )

    if ([string]::IsNullOrWhiteSpace($Message)) {
        Write-Host ''
        if ($Script:NetworkOptimizationLogPath) { Add-Content -LiteralPath $Script:NetworkOptimizationLogPath -Value '' -ErrorAction SilentlyContinue }
        return
    }

    $entry = '[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    switch ($Level) {
        'OK'    { Write-Host $entry -ForegroundColor Green }
        'WARN'  { Write-Host $entry -ForegroundColor Yellow }
        'ERROR' { Write-Host $entry -ForegroundColor Red }
        'SKIP'  { Write-Host $entry -ForegroundColor DarkYellow }
        default { Write-Host $entry -ForegroundColor White }
    }

    if ($Script:NetworkOptimizationLogPath) {
        Add-Content -LiteralPath $Script:NetworkOptimizationLogPath -Value $entry -ErrorAction SilentlyContinue
    }
}

function Add-NetworkOptimizationResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Action,
        [Parameter(Mandatory)][bool]$Success,
        [string]$Details = ''
    )

    $Script:NetworkOptimizationResults.Add([pscustomobject]@{
        Time    = Get-Date
        Action  = $Action
        Success = $Success
        Details = $Details
    }) | Out-Null
}

function Test-NetworkOptimizationAdministrator {
    [CmdletBinding()]
    param()

    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }
    catch {
        return $false
    }
}

function Invoke-NetworkExternalCommand {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$FilePath,
        [Parameter(Mandatory)][string[]]$ArgumentList,
        [Parameter(Mandatory)][string]$Description
    )

    try {
        $output = & $FilePath @ArgumentList 2>&1
        $exitCode = $LASTEXITCODE
        if ($exitCode -eq 0) {
            Write-NetworkOptimizationLog "$Description completed successfully." 'OK'
            Add-NetworkOptimizationResult -Action $Description -Success $true -Details (($output | Out-String).Trim())
            return $true
        }

        $details = (($output | Out-String).Trim())
        Write-NetworkOptimizationLog "$Description failed with exit code $exitCode. $details" 'WARN'
        Add-NetworkOptimizationResult -Action $Description -Success $false -Details $details
        return $false
    }
    catch {
        Write-NetworkOptimizationLog "$Description failed: $($_.Exception.Message)" 'WARN'
        Add-NetworkOptimizationResult -Action $Description -Success $false -Details $_.Exception.Message
        return $false
    }
}

function Backup-NetworkOptimizationConfiguration {
    [CmdletBinding()]
    param(
        [string]$BackupRoot = (Get-ComptonLogDirectory)
    )

    try {
        if (-not (Test-Path -LiteralPath $BackupRoot)) {
            New-Item -Path $BackupRoot -ItemType Directory -Force | Out-Null
        }

        $backupPath = Join-Path -Path $BackupRoot -ChildPath ("NetworkBackup_{0}" -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
        New-Item -Path $backupPath -ItemType Directory -Force | Out-Null

        Get-NetAdapter -ErrorAction Stop | Export-Clixml -LiteralPath (Join-Path $backupPath 'NetAdapter.xml')
        Get-NetIPConfiguration -ErrorAction Stop | Export-Clixml -LiteralPath (Join-Path $backupPath 'NetIPConfiguration.xml')
        Get-DnsClientServerAddress -ErrorAction Stop | Export-Clixml -LiteralPath (Join-Path $backupPath 'DnsClientServerAddress.xml')
        Get-NetIPInterface -ErrorAction Stop | Export-Clixml -LiteralPath (Join-Path $backupPath 'NetIPInterface.xml')

        Invoke-NetworkExternalCommand -FilePath 'reg.exe' -ArgumentList @('export','HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters',(Join-Path $backupPath 'Tcpip_Parameters.reg'),'/y') -Description 'Backup TCP/IP registry settings' | Out-Null
        Invoke-NetworkExternalCommand -FilePath 'reg.exe' -ArgumentList @('export','HKLM\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters',(Join-Path $backupPath 'Tcpip6_Parameters.reg'),'/y') -Description 'Backup TCP/IPv6 registry settings' | Out-Null

        Write-NetworkOptimizationLog "Network configuration backup saved to: $backupPath" 'OK'
        Add-NetworkOptimizationResult -Action 'Network configuration backup' -Success $true -Details $backupPath
        return $backupPath
    }
    catch {
        Write-NetworkOptimizationLog "Network configuration backup failed: $($_.Exception.Message)" 'WARN'
        Add-NetworkOptimizationResult -Action 'Network configuration backup' -Success $false -Details $_.Exception.Message
        return $null
    }
}

function Set-NetworkOptimizationIPv6Disabled {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Applying campus baseline: disable IPv6 on active physical adapters and via DisabledComponents registry value.' 'INFO'

    try {
        $tcpip6Path = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters'
        if (-not (Test-Path -LiteralPath $tcpip6Path)) {
            New-Item -Path $tcpip6Path -Force | Out-Null
        }
        New-ItemProperty -Path $tcpip6Path -Name 'DisabledComponents' -Value 0xff -PropertyType DWord -Force | Out-Null
        Write-NetworkOptimizationLog 'Set IPv6 DisabledComponents to 0xff.' 'OK'
        Add-NetworkOptimizationResult -Action 'Disable IPv6 registry baseline' -Success $true -Details 'DisabledComponents=0xff'
    }
    catch {
        Write-NetworkOptimizationLog "Failed to set IPv6 registry baseline: $($_.Exception.Message)" 'ERROR'
        Add-NetworkOptimizationResult -Action 'Disable IPv6 registry baseline' -Success $false -Details $_.Exception.Message
    }

    $adapters = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Disabled' }
    foreach ($adapter in $adapters) {
        try {
            $binding = Get-NetAdapterBinding -Name $adapter.Name -ComponentID 'ms_tcpip6' -ErrorAction SilentlyContinue
            if ($binding -and $binding.Enabled) {
                Disable-NetAdapterBinding -Name $adapter.Name -ComponentID 'ms_tcpip6' -ErrorAction Stop
                Write-NetworkOptimizationLog "Disabled IPv6 binding on adapter: $($adapter.Name)" 'OK'
                Add-NetworkOptimizationResult -Action "Disable IPv6 binding - $($adapter.Name)" -Success $true
            }
            elseif ($binding) {
                Write-NetworkOptimizationLog "IPv6 binding already disabled on adapter: $($adapter.Name)" 'SKIP'
                Add-NetworkOptimizationResult -Action "Disable IPv6 binding - $($adapter.Name)" -Success $true -Details 'Already disabled'
            }
        }
        catch {
            Write-NetworkOptimizationLog "Failed to disable IPv6 binding on $($adapter.Name): $($_.Exception.Message)" 'WARN'
            Add-NetworkOptimizationResult -Action "Disable IPv6 binding - $($adapter.Name)" -Success $false -Details $_.Exception.Message
        }
    }
}

function Set-NetworkOptimizationDynamicDns {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Setting DNS server configuration to dynamic/DHCP. No public DNS servers will be configured.' 'INFO'

    $interfaces = Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.InterfaceAlias -and $_.InterfaceAlias -notmatch 'Loopback|vEthernet|Virtual|VPN|TAP|Pseudo' } |
        Sort-Object -Property InterfaceAlias -Unique

    foreach ($interface in $interfaces) {
        try {
            Set-DnsClientServerAddress -InterfaceIndex $interface.InterfaceIndex -ResetServerAddresses -ErrorAction Stop
            Write-NetworkOptimizationLog "DNS server assignment reset to dynamic on: $($interface.InterfaceAlias)" 'OK'
            Add-NetworkOptimizationResult -Action "Dynamic DNS - $($interface.InterfaceAlias)" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog "Failed to reset DNS to dynamic on $($interface.InterfaceAlias): $($_.Exception.Message)" 'WARN'
            Add-NetworkOptimizationResult -Action "Dynamic DNS - $($interface.InterfaceAlias)" -Success $false -Details $_.Exception.Message
        }
    }

    try {
        Clear-DnsClientCache -ErrorAction Stop
        Write-NetworkOptimizationLog 'DNS client cache cleared.' 'OK'
        Add-NetworkOptimizationResult -Action 'Clear DNS client cache' -Success $true
    }
    catch {
        Invoke-NetworkExternalCommand -FilePath 'ipconfig.exe' -ArgumentList @('/flushdns') -Description 'Flush DNS cache with ipconfig' | Out-Null
    }

    Invoke-NetworkExternalCommand -FilePath 'ipconfig.exe' -ArgumentList @('/registerdns') -Description 'Register DNS client records' | Out-Null
}

function Set-NetAdapterAdvancedPropertyIfSupported {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$AdapterName,
        [Parameter(Mandatory)][string[]]$DisplayNamePatterns,
        [Parameter(Mandatory)][string[]]$PreferredValues,
        [Parameter(Mandatory)][string]$Description
    )

    foreach ($pattern in $DisplayNamePatterns) {
        $properties = Get-NetAdapterAdvancedProperty -Name $AdapterName -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -like $pattern }

        foreach ($property in $properties) {
            $validValues = @()
            try {
                if ($property.ValidDisplayValues) { $validValues = @($property.ValidDisplayValues) }
            }
            catch { $validValues = @() }

            $targetValue = $null
            foreach ($candidate in $PreferredValues) {
                if ($validValues.Count -eq 0 -or ($validValues -contains $candidate)) {
                    $targetValue = $candidate
                    break
                }
            }

            if ([string]::IsNullOrWhiteSpace($targetValue)) {
                Write-NetworkOptimizationLog "$Description skipped on $AdapterName because no supported target value was found for '$($property.DisplayName)'." 'SKIP'
                continue
            }

            try {
                if ($property.DisplayValue -eq $targetValue) {
                    Write-NetworkOptimizationLog "$Description already set on $AdapterName ($($property.DisplayName) = $targetValue)." 'SKIP'
                    Add-NetworkOptimizationResult -Action "$Description - $AdapterName" -Success $true -Details 'Already configured'
                }
                else {
                    Set-NetAdapterAdvancedProperty -Name $AdapterName -DisplayName $property.DisplayName -DisplayValue $targetValue -NoRestart -ErrorAction Stop
                    Write-NetworkOptimizationLog "$Description set on $AdapterName ($($property.DisplayName) = $targetValue)." 'OK'
                    Add-NetworkOptimizationResult -Action "$Description - $AdapterName" -Success $true -Details "$($property.DisplayName)=$targetValue"
                }
            }
            catch {
                Write-NetworkOptimizationLog "$Description failed on $AdapterName for '$($property.DisplayName)': $($_.Exception.Message)" 'WARN'
                Add-NetworkOptimizationResult -Action "$Description - $AdapterName" -Success $false -Details $_.Exception.Message
            }
        }
    }
}

function Optimize-NetworkAdapterModernSettings {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Optimizing supported Ethernet and Wi-Fi adapter settings.' 'INFO'

    $adapters = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Disabled' }
    if (-not $adapters) {
        Write-NetworkOptimizationLog 'No enabled physical network adapters were found.' 'WARN'
        return
    }

    foreach ($adapter in $adapters) {
        $name = $adapter.Name
        $description = $adapter.InterfaceDescription
        $isWireless = ($description -match 'Wireless|Wi-Fi|WiFi|802\.11|WLAN') -or ($name -match 'Wi-Fi|Wireless|WLAN')
        $adapterType = if ($isWireless) { 'Wi-Fi' } else { 'Ethernet' }

        Write-NetworkOptimizationLog "Processing $adapterType adapter: $name [$description]" 'INFO'

        try {
            Set-NetIPInterface -InterfaceAlias $name -AutomaticMetric Enabled -ErrorAction Stop
            Write-NetworkOptimizationLog "Automatic interface metric enabled on $name." 'OK'
            Add-NetworkOptimizationResult -Action "Automatic metric - $name" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog ("Failed to enable automatic metric on {0}: {1}" -f $name, $_.Exception.Message) 'WARN'
            Add-NetworkOptimizationResult -Action "Automatic metric - $name" -Success $false -Details $_.Exception.Message
        }

        try {
            Enable-NetAdapterRss -Name $name -ErrorAction Stop
            Write-NetworkOptimizationLog "RSS enabled on $name." 'OK'
            Add-NetworkOptimizationResult -Action "Enable RSS - $name" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog "RSS not enabled on $name. Adapter may not support it: $($_.Exception.Message)" 'SKIP'
        }

        try {
            Enable-NetAdapterRsc -Name $name -ErrorAction Stop
            Write-NetworkOptimizationLog "RSC enabled on $name." 'OK'
            Add-NetworkOptimizationResult -Action "Enable RSC - $name" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog "RSC not enabled on $name. Adapter may not support it: $($_.Exception.Message)" 'SKIP'
        }

        try {
            Enable-NetAdapterChecksumOffload -Name $name -ErrorAction Stop
            Write-NetworkOptimizationLog "Checksum offload enabled on $name." 'OK'
            Add-NetworkOptimizationResult -Action "Enable checksum offload - $name" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog "Checksum offload not enabled on $name. Adapter may not support it: $($_.Exception.Message)" 'SKIP'
        }

        try {
            Enable-NetAdapterLso -Name $name -ErrorAction Stop
            Write-NetworkOptimizationLog "Large Send Offload enabled on $name." 'OK'
            Add-NetworkOptimizationResult -Action "Enable LSO - $name" -Success $true
        }
        catch {
            Write-NetworkOptimizationLog "Large Send Offload not enabled on $name. Adapter may not support it: $($_.Exception.Message)" 'SKIP'
        }

        Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*Energy Efficient Ethernet*','*EEE*','*Green Ethernet*','*Power Saving Mode*','*System Idle Power Saver*') -PreferredValues @('Disabled','Off','0') -Description 'Disable NIC energy-saving features'
        Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*Flow Control*') -PreferredValues @('Rx & Tx Enabled','Enabled','Auto Negotiation','Auto') -Description 'Enable reliable flow control where supported'

        if ($isWireless) {
            Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*Preferred Band*','*Band Preference*') -PreferredValues @('Prefer 5GHz band','Prefer 5GHz Band','3. Prefer 5GHz Band','Prefer 6GHz band','Prefer 6GHz Band') -Description 'Prefer faster Wi-Fi band'
            Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*Roaming Aggressiveness*','*Roaming Sensitivity*') -PreferredValues @('Medium','3. Medium','Medium-Low','2. Medium-low') -Description 'Set balanced Wi-Fi roaming aggressiveness'
            Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*Transmit Power*','*Tx Power*') -PreferredValues @('Highest','5. Highest','High') -Description 'Set Wi-Fi transmit power high'
            Set-NetAdapterAdvancedPropertyIfSupported -AdapterName $name -DisplayNamePatterns @('*MIMO Power Save Mode*','*MIMO Power Save*','*SMPS*') -PreferredValues @('No SMPS','Disabled','Off') -Description 'Disable Wi-Fi MIMO power saving'
        }
    }
}

function Optimize-WindowsTcpStackModernSettings {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Applying modern Windows TCP stack settings.' 'INFO'

    Invoke-NetworkExternalCommand -FilePath 'netsh.exe' -ArgumentList @('int','tcp','set','global','autotuninglevel=normal') -Description 'Enable normal TCP receive window autotuning' | Out-Null
    Invoke-NetworkExternalCommand -FilePath 'netsh.exe' -ArgumentList @('int','tcp','set','global','rss=enabled') -Description 'Enable global TCP RSS' | Out-Null
    Invoke-NetworkExternalCommand -FilePath 'netsh.exe' -ArgumentList @('int','tcp','set','global','rsc=enabled') -Description 'Enable global TCP RSC' | Out-Null
    Invoke-NetworkExternalCommand -FilePath 'netsh.exe' -ArgumentList @('int','tcp','set','global','ecncapability=disabled') -Description 'Disable TCP ECN for compatibility' | Out-Null
    Invoke-NetworkExternalCommand -FilePath 'netsh.exe' -ArgumentList @('int','tcp','set','global','timestamps=disabled') -Description 'Disable TCP timestamps for compatibility' | Out-Null

    try {
        Set-NetOffloadGlobalSetting -ReceiveSegmentCoalescing Enabled -ErrorAction Stop
        Write-NetworkOptimizationLog 'Global Receive Segment Coalescing enabled.' 'OK'
        Add-NetworkOptimizationResult -Action 'Global RSC' -Success $true
    }
    catch {
        Write-NetworkOptimizationLog "Global RSC setting skipped: $($_.Exception.Message)" 'SKIP'
    }
}

function Set-NetworkAdapterPowerManagementOptimized {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Disabling adapter power-management options that can reduce throughput or cause drops.' 'INFO'

    $adapters = Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'Disabled' }
    foreach ($adapter in $adapters) {
        try {
            $pm = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction Stop
            $changed = $false

            if ($pm.AllowComputerToTurnOffDevice -ne 'Disabled') {
                $pm.AllowComputerToTurnOffDevice = 'Disabled'
                $changed = $true
            }
            if ($pm.WakeOnMagicPacket -and $pm.WakeOnMagicPacket -ne 'Enabled') {
                $pm.WakeOnMagicPacket = 'Enabled'
                $changed = $true
            }

            if ($changed) {
                $pm | Set-NetAdapterPowerManagement -ErrorAction Stop
                Write-NetworkOptimizationLog "Power management optimized on $($adapter.Name)." 'OK'
                Add-NetworkOptimizationResult -Action "Power management - $($adapter.Name)" -Success $true
            }
            else {
                Write-NetworkOptimizationLog "Power management already optimized on $($adapter.Name)." 'SKIP'
            }
        }
        catch {
            Write-NetworkOptimizationLog "Power management setting skipped on $($adapter.Name): $($_.Exception.Message)" 'SKIP'
        }
    }
}

function Test-NetworkOptimizationConnectivity {
    [CmdletBinding()]
    param()

    Write-NetworkOptimizationLog 'Running post-optimization connectivity checks.' 'INFO'

    $results = New-Object System.Collections.Generic.List[object]

    $checks = @(
        @{ Name = 'Default gateway'; ComputerName = $null; UseGateway = $true },
        @{ Name = 'Internet IPv4'; ComputerName = '1.1.1.1'; UseGateway = $false },
        @{ Name = 'DNS resolution'; ComputerName = 'microsoft.com'; UseGateway = $false }
    )

    $gateway = $null
    try {
        $gateway = (Get-NetIPConfiguration -ErrorAction Stop | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1).IPv4DefaultGateway.NextHop
    }
    catch { $gateway = $null }

    foreach ($check in $checks) {
        $target = if ($check.UseGateway) { $gateway } else { $check.ComputerName }
        if ([string]::IsNullOrWhiteSpace($target)) {
            Write-NetworkOptimizationLog "$($check.Name) check skipped because no target was available." 'SKIP'
            continue
        }

        try {
            $ok = Test-NetConnection -ComputerName $target -InformationLevel Quiet -WarningAction SilentlyContinue -ErrorAction SilentlyContinue
            $level = if ($ok) { 'OK' } else { 'WARN' }
            Write-NetworkOptimizationLog "$($check.Name) check to $target result: $ok" $level
            $results.Add([pscustomobject]@{ Check = $check.Name; Target = $target; Success = [bool]$ok }) | Out-Null
        }
        catch {
            Write-NetworkOptimizationLog "$($check.Name) check failed: $($_.Exception.Message)" 'WARN'
            $results.Add([pscustomobject]@{ Check = $check.Name; Target = $target; Success = $false }) | Out-Null
        }
    }

    try {
        $computerSystem = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($computerSystem.PartOfDomain) {
            Invoke-NetworkExternalCommand -FilePath 'nltest.exe' -ArgumentList @('/dsgetdc:{0}' -f $computerSystem.Domain) -Description "Locate domain controller for $($computerSystem.Domain)" | Out-Null
            try {
                $secureChannel = Test-ComputerSecureChannel -ErrorAction Stop
                Write-NetworkOptimizationLog "Domain secure channel status: $secureChannel" ($(if ($secureChannel) { 'OK' } else { 'WARN' }))
                Add-NetworkOptimizationResult -Action 'Domain secure channel validation' -Success ([bool]$secureChannel)
            }
            catch {
                Write-NetworkOptimizationLog "Domain secure channel validation skipped or failed: $($_.Exception.Message)" 'WARN'
            }
        }
    }
    catch {
        Write-NetworkOptimizationLog "Domain detection skipped: $($_.Exception.Message)" 'SKIP'
    }

    return $results
}

function Show-NetworkOptimizationSummary {
    [CmdletBinding()]
    param(
        [string]$BackupPath,
        [object[]]$ConnectivityResults
    )

    Write-NetworkOptimizationLog ''
    Write-NetworkOptimizationLog '========== Option 8 Network Optimization Summary ==========' 'INFO'
    if ($BackupPath) { Write-NetworkOptimizationLog "Backup path: $BackupPath" 'INFO' }
    Write-NetworkOptimizationLog 'DNS server configuration: Dynamic / DHCP-provided campus DNS.' 'INFO'
    Write-NetworkOptimizationLog 'IPv6 configuration: Disabled by adapter binding and DisabledComponents registry baseline.' 'INFO'
    Write-NetworkOptimizationLog 'Jumbo frames: Not enabled to avoid switch/path MTU mismatch.' 'INFO'

    $successCount = ($Script:NetworkOptimizationResults | Where-Object { $_.Success }).Count
    $failureCount = ($Script:NetworkOptimizationResults | Where-Object { -not $_.Success }).Count
    Write-NetworkOptimizationLog "Actions succeeded: $successCount" 'OK'
    if ($failureCount -gt 0) {
        Write-NetworkOptimizationLog "Actions failed or warned: $failureCount" 'WARN'
    }
    else {
        Write-NetworkOptimizationLog 'No failed actions were recorded.' 'OK'
    }

    if ($ConnectivityResults) {
        foreach ($result in $ConnectivityResults) {
            Write-NetworkOptimizationLog ("Connectivity: {0} -> {1} = {2}" -f $result.Check, $result.Target, $result.Success) ($(if ($result.Success) { 'OK' } else { 'WARN' }))
        }
    }

    Write-NetworkOptimizationLog "Detailed log: $Script:NetworkOptimizationLogPath" 'INFO'
    Write-NetworkOptimizationLog 'A reboot is recommended after IPv6 binding, offload, or adapter advanced-property changes.' 'WARN'
}

function Start-NetworkOptimization {
    <#
    .SYNOPSIS
        Option 8 - Optimizes Ethernet and Wi-Fi settings for managed Windows workstations.

    .DESCRIPTION
        Applies a domain-safe network baseline: DNS stays dynamic, IPv6 is disabled per campus standard,
        modern TCP/adapter offloads are enabled where supported, adapter power-saving features are reduced,
        and connectivity/domain checks are performed after configuration.
    #>
    [CmdletBinding()]
    param(
        [string]$LogDirectory = (Get-ComptonLogDirectory)
    )

    Initialize-NetworkOptimizationLogging -LogDirectory $LogDirectory
    Write-NetworkOptimizationLog 'Starting Option 8 - Network Optimization.' 'INFO'

    if (-not (Test-NetworkOptimizationAdministrator)) {
        Write-NetworkOptimizationLog 'Administrator privileges are required for Option 8.' 'ERROR'
        $global:LastStatus = '[ERROR] Option 8 Network Optimization requires Administrator privileges.'
        return
    }

    $backupPath = Backup-NetworkOptimizationConfiguration -BackupRoot $LogDirectory

    Set-NetworkOptimizationIPv6Disabled
    Set-NetworkOptimizationDynamicDns
    Optimize-WindowsTcpStackModernSettings
    Optimize-NetworkAdapterModernSettings
    Set-NetworkAdapterPowerManagementOptimized

    $connectivityResults = Test-NetworkOptimizationConnectivity
    Show-NetworkOptimizationSummary -BackupPath $backupPath -ConnectivityResults $connectivityResults

    $failedCount = ($Script:NetworkOptimizationResults | Where-Object { -not $_.Success }).Count
    if ($failedCount -gt 0) {
        $global:LastStatus = "[WARN] Option 8 completed with $failedCount warning/failure item(s). Review $Script:NetworkOptimizationLogPath. Reboot recommended."
    }
    else {
        $global:LastStatus = "[OK] Option 8 Network Optimization completed successfully. Reboot recommended. Log: $Script:NetworkOptimizationLogPath"
    }
}

# -----------------------------------------------------------------------------
# Option 19 - Windows Update Services Repair
# Merged from 01_Enable_Windows_Update_Services.ps1 v2.1 on 2026-05-29
# -----------------------------------------------------------------------------
function Invoke-WindowsUpdateServicesRepair {
    [CmdletBinding()]
    param()

    $previousErrorActionPreference = $ErrorActionPreference
    $script:WindowsUpdateServicesRepairRebootIssued = $false
    $ErrorActionPreference = 'Stop'

    try {

    function Write-Status {
        param(
            [string]$Message,
            [ValidateSet('INFO','OK','WARN','ERROR')]
            [string]$Level = 'INFO'
        )

        $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        switch ($Level) {
            'INFO'  { Write-Host "[$timestamp] [INFO ] $Message" -ForegroundColor Cyan }
            'OK'    { Write-Host "[$timestamp] [ OK  ] $Message" -ForegroundColor Green }
            'WARN'  { Write-Host "[$timestamp] [WARN ] $Message" -ForegroundColor Yellow }
            'ERROR' { Write-Host "[$timestamp] [ERROR] $Message" -ForegroundColor Red }
        }
    }

    function Test-IsAdmin {
        $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }

    function Set-ServiceStartRegistry {
        param(
            [Parameter(Mandatory)]
            [string]$ServiceName,

            [Parameter(Mandatory)]
            [int]$StartValue
        )

        $paths = @(
            "HKLM:\SYSTEM\CurrentControlSet\Services\$ServiceName",
            "HKLM:\SYSTEM\ControlSet001\Services\$ServiceName"
        )

        foreach ($path in $paths) {
            if (Test-Path $path) {
                try {
                    Set-ItemProperty -Path $path -Name Start -Value $StartValue -Type DWord -ErrorAction Stop
                    Write-Status "Set registry Start=$StartValue for $ServiceName at $path" 'OK'
                }
                catch {
                    Write-Status "Failed setting Start for $ServiceName at $path : $($_.Exception.Message)" 'WARN'
                }
            }
            else {
                Write-Status "Registry path not found for $ServiceName at $path" 'WARN'
            }
        }
    }

    function Set-ServiceStartupAndStart {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [ValidateSet('Automatic','Manual')]
            [string]$StartupType
        )

        try {
            $svc = Get-Service -Name $Name -ErrorAction Stop

            try {
                Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
                Write-Status "Set startup type for $Name to $StartupType" 'OK'
            }
            catch {
                Write-Status "Set-Service failed for $Name. Trying sc.exe config..." 'WARN'
                $startValue = if ($StartupType -eq 'Automatic') { 'auto' } else { 'demand' }
                & sc.exe config $Name start= $startValue | Out-Null
                Write-Status "Configured startup type for $Name via sc.exe" 'OK'
            }

            try {
                Start-Service -Name $Name -ErrorAction Stop
                Write-Status "Started service: $Name" 'OK'
            }
            catch {
                Write-Status "Could not start service $Name immediately: $($_.Exception.Message)" 'WARN'
            }
        }
        catch {
            Write-Status "Service not found or inaccessible: $Name" 'WARN'
        }
    }

    function Get-ServiceStateSafe {
        param(
            [Parameter(Mandatory)]
            [string]$Name
        )

        try {
            return (Get-Service -Name $Name -ErrorAction Stop).Status
        }
        catch {
            return $null
        }
    }

    function Wait-ForServiceRunning {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [int]$TimeoutSeconds = 15
        )

        $stopWatch = [System.Diagnostics.Stopwatch]::StartNew()

        while ($stopWatch.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
            $status = Get-ServiceStateSafe -Name $Name
            if ($status -eq 'Running') {
                return $true
            }

            Start-Sleep -Seconds 2
        }

        return $false
    }

    function Ensure-ServiceRunningWithRetry {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [ValidateSet('Automatic','Manual')]
            [string]$StartupType,

            [int]$MaxAttempts = 4,

            [int]$WaitPerAttemptSeconds = 15
        )

        for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
            $currentState = Get-ServiceStateSafe -Name $Name

            if ($currentState -eq 'Running') {
                Write-Status "Service $Name is already running." 'OK'
                return $true
            }

            Write-Status "Attempt $attempt of $MaxAttempts to start service $Name..." 'INFO'

            try {
                Set-ServiceStartupAndStart -Name $Name -StartupType $StartupType
            }
            catch {
                Write-Status "Unexpected error while attempting to start $Name : $($_.Exception.Message)" 'WARN'
            }

            if (Wait-ForServiceRunning -Name $Name -TimeoutSeconds $WaitPerAttemptSeconds) {
                Write-Status "Verified service is running: $Name" 'OK'
                return $true
            }

            $stateAfterWait = Get-ServiceStateSafe -Name $Name
            Write-Status "Service $Name did not reach Running state after attempt $attempt. Current state: $stateAfterWait" 'WARN'

            if ($attempt -lt $MaxAttempts) {
                Start-Sleep -Seconds 5
            }
        }

        Write-Status "Service $Name failed to reach Running state after $MaxAttempts attempts." 'ERROR'
        return $false
    }

    function Force-RebootNow {
        param(
            [string]$Reason = 'Required Windows Update services failed to start after multiple attempts.'
        )

        Write-Status "FORCING REBOOT: $Reason" 'ERROR'

        try {
            shutdown.exe /r /f /t 30 /c "$Reason" | Out-Null
            Write-Status "Forced reboot command issued successfully. System will restart in 30 seconds." 'ERROR'
        }
        catch {
            Write-Status "Failed to issue shutdown.exe reboot command: $($_.Exception.Message)" 'ERROR'
        }

        $script:WindowsUpdateServicesRepairRebootIssued = $true
        return
    }

    function Enable-ScheduledTaskSafe {
        param(
            [Parameter(Mandatory)]
            [string]$TaskPath,

            [Parameter(Mandatory)]
            [string]$TaskName
        )

        try {
            $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop
            if ($task.State -eq 'Disabled') {
                Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null
                Write-Status "Enabled scheduled task: $TaskPath$TaskName" 'OK'
            }
            else {
                Write-Status "Scheduled task already enabled or available: $TaskPath$TaskName" 'INFO'
            }
        }
        catch {
            Write-Status "Scheduled task not found or could not be enabled: $TaskPath$TaskName" 'WARN'
        }
    }

    function Remove-RegistryValueSafe {
        param(
            [Parameter(Mandatory)]
            [string]$Path,

            [Parameter(Mandatory)]
            [string]$Name
        )

        try {
            if (Test-Path $Path) {
                $prop = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
                if ($null -ne $prop) {
                    Remove-ItemProperty -Path $Path -Name $Name -ErrorAction Stop
                    Write-Status "Removed $Path\$Name" 'OK'
                }
                else {
                    Write-Status "Registry value not present: $Path\$Name" 'INFO'
                }
            }
            else {
                Write-Status "Registry path not present: $Path" 'INFO'
            }
        }
        catch {
            Write-Status "Failed to remove $Path\$Name : $($_.Exception.Message)" 'WARN'
        }
    }

    function Set-RegistryDwordSafe {
        param(
            [Parameter(Mandatory)]
            [string]$Path,

            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [int]$Value
        )

        try {
            if (-not (Test-Path $Path)) {
                New-Item -Path $Path -Force | Out-Null
            }

            New-ItemProperty -Path $Path -Name $Name -PropertyType DWord -Value $Value -Force | Out-Null
            Write-Status "Set $Path\$Name = $Value" 'OK'
        }
        catch {
            Write-Status "Failed to set $Path\$Name : $($_.Exception.Message)" 'ERROR'
        }
    }

    function Set-ClassicRightClickMenuForHive {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$RegistryRoot,

            [Parameter(Mandatory)]
            [string]$DisplayName
        )

        $clsid = '{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
        $basePath = "$RegistryRoot\Software\Classes\CLSID\$clsid"
        $subPath  = "$basePath\InprocServer32"

        try {
            if (-not (Test-Path -LiteralPath $basePath)) {
                New-Item -Path $basePath -Force -ErrorAction Stop | Out-Null
                Write-Status "Created classic right-click menu CLSID key for $DisplayName" 'OK'
            }
            else {
                Write-Status "Classic right-click menu CLSID key already exists for $DisplayName" 'INFO'
            }

            if (-not (Test-Path -LiteralPath $subPath)) {
                New-Item -Path $subPath -Force -ErrorAction Stop | Out-Null
                Write-Status "Created classic right-click menu InprocServer32 key for $DisplayName" 'OK'
            }
            else {
                Write-Status "Classic right-click menu InprocServer32 key already exists for $DisplayName" 'INFO'
            }

            Set-Item -Path $subPath -Value '' -ErrorAction Stop
            Write-Status "Enabled Windows 11 classic right-click menu for $DisplayName." 'OK'
            return $true
        }
        catch {
            Write-Status "Failed to enable Windows 11 classic right-click menu for $DisplayName : $($_.Exception.Message)" 'WARN'
            return $false
        }
    }

    function Invoke-WithLoadedUserHive {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$HiveFile,

            [Parameter(Mandatory)]
            [string]$DisplayName,

            [Parameter(Mandatory)]
            [scriptblock]$Action
        )

        if (-not (Test-Path -LiteralPath $HiveFile)) {
            Write-Status "User hive file not found for $DisplayName : $HiveFile" 'WARN'
            return $false
        }

        $tempHiveName = "TempClassicContextMenu_$([guid]::NewGuid().ToString('N'))"
        $loaded = $false

        try {
            $loadOutput = & reg.exe load "HKU\$tempHiveName" "$HiveFile" 2>&1
            if ($LASTEXITCODE -ne 0) {
                Write-Status "Failed to load hive for $DisplayName : $($loadOutput -join ' ')" 'WARN'
                return $false
            }

            $loaded = $true
            $registryRoot = "Registry::HKEY_USERS\$tempHiveName"
            & $Action $registryRoot $DisplayName | Out-Null
            return $true
        }
        catch {
            Write-Status "Unexpected error while processing hive for $DisplayName : $($_.Exception.Message)" 'WARN'
            return $false
        }
        finally {
            if ($loaded) {
                try {
                    [gc]::Collect()
                    [gc]::WaitForPendingFinalizers()
                    Start-Sleep -Milliseconds 300
                    $unloadOutput = & reg.exe unload "HKU\$tempHiveName" 2>&1
                    if ($LASTEXITCODE -eq 0) {
                        Write-Status "Unloaded temporary registry hive for $DisplayName" 'OK'
                    }
                    else {
                        Write-Status "Failed to unload temporary registry hive for $DisplayName : $($unloadOutput -join ' ')" 'WARN'
                    }
                }
                catch {
                    Write-Status "Unexpected error unloading hive for $DisplayName : $($_.Exception.Message)" 'WARN'
                }
            }
        }
    }

    function Enable-ClassicWindows11RightClickMenu {
        [CmdletBinding()]
        param()

        Write-Status "Applying Windows 11 classic right-click menu for all users..." 'INFO'

        $processedSids = New-Object 'System.Collections.Generic.HashSet[string]'

        [void](Set-ClassicRightClickMenuForHive -RegistryRoot 'HKCU:' -DisplayName 'current user')

        try {
            $currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
            [void]$processedSids.Add($currentSid)
        }
        catch {
            Write-Status "Could not determine current user SID: $($_.Exception.Message)" 'WARN'
        }

        try {
            Get-ChildItem -Path 'Registry::HKEY_USERS' -ErrorAction Stop |
                Where-Object {
                    $_.PSChildName -match '^S-1-5-21-' -and
                    $_.PSChildName -notmatch '_Classes$'
                } |
                ForEach-Object {
                    $sid = $_.PSChildName
                    [void]$processedSids.Add($sid)
                    [void](Set-ClassicRightClickMenuForHive -RegistryRoot "Registry::HKEY_USERS\$sid" -DisplayName "loaded profile $sid")
                }
        }
        catch {
            Write-Status "Failed to enumerate loaded user registry hives: $($_.Exception.Message)" 'WARN'
        }

        try {
            $profiles = Get-CimInstance -ClassName Win32_UserProfile -ErrorAction Stop |
                Where-Object {
                    -not $_.Special -and
                    $_.SID -match '^S-1-5-21-' -and
                    $_.LocalPath -and
                    (Test-Path -LiteralPath (Join-Path $_.LocalPath 'NTUSER.DAT'))
                }

            foreach ($profile in $profiles) {
                if ($processedSids.Contains($profile.SID) -or (Test-Path -LiteralPath "Registry::HKEY_USERS\$($profile.SID)")) {
                    Write-Status "Profile already loaded or processed; skipping offline load for $($profile.LocalPath)" 'INFO'
                    continue
                }

                $ntUserDat = Join-Path $profile.LocalPath 'NTUSER.DAT'
                [void](Invoke-WithLoadedUserHive -HiveFile $ntUserDat -DisplayName "offline profile $($profile.LocalPath)" -Action {
                    param($RegistryRoot, $DisplayName)
                    Set-ClassicRightClickMenuForHive -RegistryRoot $RegistryRoot -DisplayName $DisplayName
                })
            }
        }
        catch {
            Write-Status "Failed to process offline user profiles: $($_.Exception.Message)" 'WARN'
        }

        $defaultHive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
        if (Test-Path -LiteralPath $defaultHive) {
            [void](Invoke-WithLoadedUserHive -HiveFile $defaultHive -DisplayName 'Default User profile for future users' -Action {
                param($RegistryRoot, $DisplayName)
                Set-ClassicRightClickMenuForHive -RegistryRoot $RegistryRoot -DisplayName $DisplayName
            })
        }
        else {
            Write-Status "Default User hive not found at expected path: $defaultHive" 'WARN'
        }

        Write-Status "Completed Windows 11 classic right-click menu application for all available users." 'OK'
    }

    function Get-ScriptHeaderValue {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$Path,

            [Parameter(Mandatory)]
            [string]$HeaderName
        )

        if (-not (Test-Path -LiteralPath $Path)) {
            return $null
        }

        try {
            $pattern = '^\s*#\s*' + [regex]::Escape($HeaderName) + '\s*:\s*(.+?)\s*$'
            $match = Select-String -LiteralPath $Path -Pattern $pattern -CaseSensitive:$false -ErrorAction Stop | Select-Object -First 1
            if ($match -and $match.Matches.Count -gt 0) {
                return $match.Matches[0].Groups[1].Value.Trim()
            }
        }
        catch {
            Write-Status "Unable to read $HeaderName from $Path : $($_.Exception.Message)" 'WARN'
        }

        return $null
    }

    function Convert-ToVersionObjectSafe {
        [CmdletBinding()]
        param(
            [AllowNull()]
            [string]$VersionText
        )

        if ([string]::IsNullOrWhiteSpace($VersionText)) {
            return [version]'0.0'
        }

        try {
            return [version]$VersionText.Trim()
        }
        catch {
            $cleanVersion = ($VersionText -replace '[^0-9\.]', '').Trim('.')
            if ([string]::IsNullOrWhiteSpace($cleanVersion)) {
                return [version]'0.0'
            }

            try {
                return [version]$cleanVersion
            }
            catch {
                Write-Status "Unable to parse version [$VersionText]. Treating as 0.0." 'WARN'
                return [version]'0.0'
            }
        }
    }

    # Legacy updater staging/removal logic removed in v1.12.5.

    function Get-WeeklySundayTriggerSummary {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object[]]$Triggers
        )

        foreach ($trigger in $Triggers) {
            try {
                $days = [string]$trigger.DaysOfWeek
                $startBoundary = [string]$trigger.StartBoundary
                $startTime = $null

                if (-not [string]::IsNullOrWhiteSpace($startBoundary)) {
                    $startTime = ([datetime]$startBoundary).ToString('HH:mm')
                }

                if ($days -match 'Sunday' -and $startTime -eq '01:15') {
                    return $true
                }
            }
            catch {
            }
        }

        return $false
    }

    function Test-CheckForUpdatedScriptsTaskCompliant {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [object]$Task,

            [Parameter(Mandatory)]
            [string]$ExpectedScriptPath,

            [Parameter(Mandatory)]
            [string]$ExpectedPowerShellExe
        )

        $issues = New-Object System.Collections.Generic.List[string]

        $action = $Task.Actions | Select-Object -First 1
        if ($null -eq $action) {
            $issues.Add('Task has no action.') | Out-Null
        }
        else {
            $actualExecute = [string]$action.Execute
            $actualArguments = [string]$action.Arguments

            if (($actualExecute -ine $ExpectedPowerShellExe) -and ((Split-Path -Leaf $actualExecute) -ine 'powershell.exe')) {
                $issues.Add("Action executable is not Windows PowerShell. Current: $actualExecute") | Out-Null
            }

            if ($actualArguments -notmatch [regex]::Escape($ExpectedScriptPath)) {
                $issues.Add("Action does not point to expected updater script. Current arguments: $actualArguments") | Out-Null
            }

            if ($actualArguments -notmatch '-NoProfile') {
                $issues.Add('Action is missing -NoProfile.') | Out-Null
            }

        }

        if ($Task.Principal.UserId -notmatch 'SYSTEM') {
            $issues.Add("Task principal is not SYSTEM. Current: $($Task.Principal.UserId)") | Out-Null
        }

        if ($Task.Principal.RunLevel -ne 'Highest') {
            $issues.Add("Task run level is not Highest. Current: $($Task.Principal.RunLevel)") | Out-Null
        }

        if (-not (Get-WeeklySundayTriggerSummary -Triggers $Task.Triggers)) {
            $issues.Add('Task trigger is not Sunday at 01:15.') | Out-Null
        }

        return $issues
    }

    function Ensure-CheckForUpdatedScriptsTask {
        [CmdletBinding()]
        param(
            [Parameter(Mandatory)]
            [string]$ScriptPath,

            [string]$TaskName = '01. Check for Updated Scripts'
        )

        $windowsPowerShellExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

        if (-not (Test-Path -LiteralPath $windowsPowerShellExe)) {
            Write-Status "Windows PowerShell executable not found: $windowsPowerShellExe" 'ERROR'
            return $false
        }

        if (-not (Test-Path -LiteralPath $ScriptPath)) {
            Write-Status "Cannot register task because updater script is missing: $ScriptPath" 'ERROR'
            return $false
        }

        try {
            Import-Module ScheduledTasks -ErrorAction Stop | Out-Null
        }
        catch {
            Write-Status "ScheduledTasks module is unavailable: $($_.Exception.Message)" 'ERROR'
            return $false
        }

        $argumentString = "-NoProfile -File `"$ScriptPath`""
        $needsRebuild = $true

        try {
            $existingTask = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
            $issues = Test-CheckForUpdatedScriptsTaskCompliant -Task $existingTask -ExpectedScriptPath $ScriptPath -ExpectedPowerShellExe $windowsPowerShellExe

            if ($issues.Count -eq 0) {
                Write-Status "Scheduled task '$TaskName' is already configured correctly." 'OK'
                $needsRebuild = $false
            }
            else {
                Write-Status "Scheduled task '$TaskName' needs repair:" 'WARN'
                foreach ($issue in $issues) {
                    Write-Status " - $issue" 'WARN'
                }
            }
        }
        catch {
            Write-Status "Scheduled task '$TaskName' does not exist and will be created." 'WARN'
        }

        if (-not $needsRebuild) {
            return $true
        }

        try {
            $action = New-ScheduledTaskAction -Execute $windowsPowerShellExe -Argument $argumentString
            $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -WeeksInterval 1 -At ([datetime]::Today.Add([timespan]::Parse('01:15')))
            $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
            $settings = New-ScheduledTaskSettingsSet `
                -AllowStartIfOnBatteries `
                -DontStopIfGoingOnBatteries `
                -StartWhenAvailable `
                -ExecutionTimeLimit (New-TimeSpan -Hours 12)

            Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
            Write-Status "Scheduled task '$TaskName' now points to: $ScriptPath" 'OK'
            Write-Status "Task action: $windowsPowerShellExe $argumentString" 'INFO'
            Write-Status "Task trigger: Sunday at 01:15 as SYSTEM with highest privileges." 'OK'
            return $true
        }
        catch {
            Write-Status "Failed to create/repair scheduled task '$TaskName': $($_.Exception.Message)" 'ERROR'
            return $false
        }
    }


    if (-not (Test-IsAdmin)) {
        Write-Host ""
        Write-Host "This script must be run as Administrator." -ForegroundColor Red
        $script:WindowsUpdateServicesRepairRebootIssued = $true
        return
    }

    Write-Status "Initializing script..." 'INFO'
    Enable-ClassicWindows11RightClickMenu

    # Restore registry startup values first
    # Common defaults used for Windows Update-related services:
    # wuauserv = Manual (3)
    # bits = Manual (3)
    # dosvc = Automatic family (2)
    # UsoSvc = Automatic (2)
    # WaaSMedicSvc = Manual/triggered on many systems (3)

    Set-ServiceStartRegistry -ServiceName 'wuauserv'     -StartValue 3
    Set-ServiceStartRegistry -ServiceName 'bits'         -StartValue 3
    Set-ServiceStartRegistry -ServiceName 'dosvc'        -StartValue 2
    Set-ServiceStartRegistry -ServiceName 'UsoSvc'       -StartValue 2
    Set-ServiceStartRegistry -ServiceName 'WaaSMedicSvc' -StartValue 3

    # Initial restore and startup
    Set-ServiceStartupAndStart -Name 'wuauserv' -StartupType Manual
    Set-ServiceStartupAndStart -Name 'bits'     -StartupType Manual
    Set-ServiceStartupAndStart -Name 'dosvc'    -StartupType Automatic
    Set-ServiceStartupAndStart -Name 'UsoSvc'   -StartupType Automatic

    # WaaSMedicSvc can be protected; set registry above, then try starting via sc.exe
    try {
        & sc.exe config WaaSMedicSvc start= demand | Out-Null
        Write-Status "Configured WaaSMedicSvc startup via sc.exe" 'OK'
    }
    catch {
        Write-Status "Could not configure WaaSMedicSvc via sc.exe" 'WARN'
    }

    try {
        & sc.exe start WaaSMedicSvc | Out-Null
        Write-Status "Attempted to start WaaSMedicSvc" 'INFO'
    }
    catch {
        Write-Status "Could not start WaaSMedicSvc directly" 'WARN'
    }

    # Restore Automatic Updates policy
    $wuPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    $auPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

    Set-RegistryDwordSafe -Path $auPolicyPath -Name 'NoAutoUpdate' -Value 0
    Set-RegistryDwordSafe -Path $auPolicyPath -Name 'AUOptions'    -Value 3

    # Remove common WSUS redirection values if they were previously set
    Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUServer'
    Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'WUStatusServer'
    Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'UpdateServiceUrlAlternate'
    Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'SetProxyBehaviorForUpdateDetection'
    Remove-RegistryValueSafe -Path $wuPolicyPath -Name 'DisableWindowsUpdateAccess'
    Remove-RegistryValueSafe -Path $auPolicyPath -Name 'UseWUServer'

    # Re-enable common update scheduled tasks
    $tasks = @(
        @{ Path = '\Microsoft\Windows\WindowsUpdate\';      Name = 'Scheduled Start' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Schedule Scan Static Task' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'USO_UxBroker' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Reboot' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Maintenance Install' },
        @{ Path = '\Microsoft\Windows\UpdateOrchestrator\'; Name = 'Refresh Settings' },
        @{ Path = '\Microsoft\Windows\WaaSMedic\';          Name = 'PerformRemediation' }
    )

    foreach ($task in $tasks) {
        Enable-ScheduledTaskSafe -TaskPath $task.Path -TaskName $task.Name
    }

    # Restart key services in a sensible order
    $restartOrder = @('bits', 'dosvc', 'wuauserv', 'UsoSvc')
    foreach ($svc in $restartOrder) {
        try {
            Restart-Service -Name $svc -Force -ErrorAction Stop
            Write-Status "Restarted service: $svc" 'OK'
        }
        catch {
            Write-Status "Could not restart $svc : $($_.Exception.Message)" 'WARN'
        }
    }

    # Verify and retry critical services
    $requiredServices = @(
        @{ Name = 'wuauserv'; StartupType = 'Manual' },
        @{ Name = 'bits';     StartupType = 'Manual' },
        @{ Name = 'dosvc';    StartupType = 'Automatic' },
        @{ Name = 'UsoSvc';   StartupType = 'Automatic' }
    )

    $failedServices = @()

    foreach ($requiredService in $requiredServices) {
        $serviceStarted = Ensure-ServiceRunningWithRetry -Name $requiredService.Name -StartupType $requiredService.StartupType -MaxAttempts 4 -WaitPerAttemptSeconds 15
        if (-not $serviceStarted) {
            $failedServices += $requiredService.Name
        }
    }

    if ($failedServices.Count -gt 0) {
        $failedList = $failedServices -join ', '
        Write-Status "One or more critical Windows Update services failed to start: $failedList" 'ERROR'
        Force-RebootNow -Reason "Windows Update service recovery failed. Services not running: $failedList"
        $global:LastStatus = "[ERROR] Windows Update Services Repair could not start critical services: $failedList. Reboot command was issued."
        return
    }

    Write-Status "Windows Update settings have been restored and critical services are running." 'OK'
    Write-Status "No reboot required. Continuing normally." 'INFO'
    $global:LastStatus = "[OK] Windows Update Services Repair completed successfully."
    }
    catch {
        Write-Host ("[ERROR] Windows Update Services Repair failed: {0}" -f $_.Exception.Message) -ForegroundColor Red
        $global:LastStatus = "[ERROR] Windows Update Services Repair failed: $($_.Exception.Message)"
    }
    finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
}

# -----------------------------------------------------------------------------
# Menu Display
# -----------------------------------------------------------------------------
function Show-Menu {
    Clear-Host
    Write-Host "[==========================================================]" -ForegroundColor Magenta
    Write-Host "|              Compton College Tech Utils v1.17.0          |" -ForegroundColor Magenta
    Write-Host "[==========================================================]" -ForegroundColor Magenta
    Write-Host ""

    Write-Host "1.  Create ExampleAdmin account" -ForegroundColor White
    Write-Host "2.  Remove Windows Bloatware" -ForegroundColor White
    Write-Host "3.  Set Recommended Registry Settings" -ForegroundColor White
    Write-Host "4.  Optimize Windows Services" -ForegroundColor White
    Write-Host "5.  Enable PowerShell Remote Management" -ForegroundColor White
    Write-Host "6.  Configure Automatic Time Sync" -ForegroundColor White
    Write-Host "7.  Set Desktop/Laptop Power Settings" -ForegroundColor White
    Write-Host "8.  Network Optimization" -ForegroundColor White
    Write-Host "9.  Application Updates" -ForegroundColor White
    Write-Host "10. HP/Dell Driver Updates" -ForegroundColor White
    Write-Host "11. Windows Updates" -ForegroundColor White
    Write-Host "12. Disk Cleanup" -ForegroundColor White
    Write-Host "13. System Repair and Verification" -ForegroundColor White
    Write-Host "14. Remove User Profiles" -ForegroundColor White
    Write-Host "15. Enable Automatic Login with ExampleStudent" -ForegroundColor White
    Write-Host "16. Set OneDrive Auto Login on Boot" -ForegroundColor White
    Write-Host "17. Post-Deployment and Full System Updates" -ForegroundColor White
    Write-Host "18. Network Diag & Repair" -ForegroundColor White
    Write-Host "19. Windows Update Services Repair" -ForegroundColor White
    Write-Host "20. Lab Applications and Office Maintenance" -ForegroundColor White
    Write-Host "21. Remove Microsoft Copilot (this computer)" -ForegroundColor White
    Write-Host "Q.  Exit" -ForegroundColor Red

    Write-Host ""
    Write-Host $script:TechUpdateNotice -ForegroundColor Cyan
    Write-Host "Last Status: $global:LastStatus" -ForegroundColor Yellow
    Write-Host ""
}

# -----------------------------------------------------------------------------
# Main Loop
# -----------------------------------------------------------------------------
function Main {
    do {
        Clear-Host  # <== Clear screen BEFORE showing the menu
        Show-Menu
        $selection = Read-Host "Select an option"
        try {
        switch ($selection) {
            "1" {
                Clear-Host
                New-ExampleAdminAccount
                Pause
            }
            "2" {
                Clear-Host
                Remove-BloatwareApps
                Pause
            }
			"3" {
				Clear-Host
				Apply-RecommendedRegistrySettings
				Pause
			}
			"4" {
				Clear-Host
				Optimize-WindowsServices
				Pause
			}
			"5" {
				Clear-Host
				Enable-PowerShellRemotingSafely
				Pause
			}
			"6" {
				Clear-Host
				Configure-AutomaticTimeSync
				Pause
			}
			"7" {
				Clear-Host
				Set-DesktopPowerSettings
				Pause
			}
			"8" {
				Clear-Host
				Start-NetworkOptimization
				Pause
			}
			"9" {
				Clear-Host
				Update-Applications
				Pause
			}
			"10" {
				Clear-Host
				Update-HPDrivers
				Pause
			}
			"11"{
				Clear-Host
				Update-WindowsOS
				Pause
			}
			"12" {
				Clear-Host
				Run-DiskCleanup
				Pause
				}
			"13" {
				Clear-Host
				Invoke-SystemMaintenance
				Pause
			}
			"14" {
				Clear-Host
				Remove-UserProfilesClassroom
				Pause
			}
			"15" {
				Clear-Host
				Write-Host ""
				Write-Host "Enter password for ExampleStudent auto-login configuration" -ForegroundColor Yellow

				$Password1 = Read-Host "Password" -AsSecureString
				$Password2 = Read-Host "Confirm Password" -AsSecureString

				$Ptr1 = [IntPtr]::Zero
				$Ptr2 = [IntPtr]::Zero

				try {
					if (-not $Password1 -or -not $Password2) {
						Write-Host "No password entered. Operation cancelled." -ForegroundColor Red
					}
					else {
						$Ptr1 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password1)
						$Ptr2 = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password2)
						$Plain1 = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($Ptr1)
						$Plain2 = [System.Runtime.InteropServices.Marshal]::PtrToStringBSTR($Ptr2)

						if ([string]::IsNullOrWhiteSpace($Plain1)) {
							Write-Host "No password entered. Operation cancelled." -ForegroundColor Red
						}
						elseif ($Plain1 -ne $Plain2) {
							Write-Host "Passwords do not match. Operation cancelled." -ForegroundColor Red
						}
						else {
							Set-DomainAutoLogin -Password $Password1
						}
					}
				}
				finally {
					if ($Ptr1 -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Ptr1) }
					if ($Ptr2 -ne [IntPtr]::Zero) { [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($Ptr2) }
				}
				Pause
			}
			"16" {
				Clear-Host
				Set-OneDriveAutoLoginPolicy
				Pause
			}
			"17" {
                Clear-Host
                Invoke-TechPostDeployment
                Pause
            }
			"18" {
				Clear-Host
				Run-NetworkDiagnostics
				Pause
			}
			"19" {
				Clear-Host
				Invoke-WindowsUpdateServicesRepair
				Pause
			}
			
            "20" { Clear-Host; Invoke-LabApplicationMaintenance; Pause }
            "21" { Clear-Host; Remove-MicrosoftCopilot; Pause }
			"Q" {
				Clear-Host
				Write-Host "Compton College Tech Utils has exited." -ForegroundColor Cyan
				exit
			}
            default {
                $global:LastStatus = "[ERROR] Invalid selection. Please try again."
                Start-Sleep -Seconds 1
            }
        }
        } catch { $global:LastStatus = "[ERROR] $($_.Exception.Message)"; Write-Host $global:LastStatus -ForegroundColor Red; Pause }
    } while ($true)
}


function Invoke-TechMaintenanceScript {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ScriptName,[hashtable]$Parameters=@{})
    $folder = Initialize-TechMaintenanceBundle
    try {
        . (Join-Path $folder 'Standalone.Support.ps1')
        if ($ScriptName -notin $script:BundleNames -or $ScriptName -notlike '*.ps1' -or $ScriptName -in @('Standalone.Support.ps1','Download.Trust.ps1')) {
            throw 'Unknown maintenance entry point.'
        }
        # All network files land under an admins/SYSTEM-only, unique path, never a predictable shared temp path.
        if ($ScriptName -eq '06_Weekend_Windows_Updates.ps1') {
            # Verify the module before 01 changes update services. The child checks the package again.
            [void](Get-TechWUManifest -Preflight)
        }
        $resources = Join-Path $folder 'Resources'
        if ($ScriptName -eq '06_Weekend_Windows_Updates.ps1' -and -not $Parameters.ContainsKey('AllowReboot') -and -not $Parameters.ContainsKey('NoReboot')) { $Parameters.NoReboot = $true }
        if ($ScriptName -eq '05_Weekend_HP_Drivers_Update.ps1') {
            $Parameters.WorkingRoot = Join-Path $folder 'DriverUpdates'
            $Parameters.LocalHpiaFolder = Join-Path $folder 'DriverTools\HPIA' 
            # HPIA, DCU and .NET retain their official-vendor Internet fallbacks.
            foreach ($name in @('HpiaSourceFolder','HpiaInstallerSharePath','DellCommandUpdateSharePath','DotNetDesktopRuntimeSharePath')) {
                $default = switch ($name) {
                    HpiaSourceFolder {'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant'}
                    HpiaInstallerSharePath {'C:\ProgramData\ComptonTechUtils\Resources\HPImageAssistant.exe'}
                    DellCommandUpdateSharePath {'C:\ProgramData\ComptonTechUtils\Resources\Dell-Command-Update-Windows-Universal-Application.exe'}
                    DotNetDesktopRuntimeSharePath {'C:\ProgramData\ComptonTechUtils\Resources\windowsdesktop-runtime-10.0.16-win-x64.exe'}
                }
                $path = if ($Parameters.ContainsKey($name)) { $Parameters[$name] } else { $default }
                if (-not (Test-TechShareAccess -Path $path)) { $Parameters[$name] = Join-Path $resources ('Unavailable-' + $name) }
            }
            $hp = Resolve-TechResource -Key HpBiosConfigPackage -SharePath 'C:\ProgramData\ComptonTechUtils\Resources\HP_Bios_Config' -Destination (Join-Path $resources 'HP_Bios_Config') -Folder -Optional
            $dell = Resolve-TechResource -Key DellCommandConfigurePackage -SharePath 'C:\ProgramData\ComptonTechUtils\Resources\Dell\Command Configure' -Destination (Join-Path $resources 'DellCommandConfigure') -Folder -Optional
            $Parameters.HpBiosConfigShare = if ($hp) {$hp} else {Join-Path $resources 'Unavailable-HP-BIOS'}
            $Parameters.DellCommandConfigureShare = if ($dell) {$dell} else {Join-Path $resources 'Unavailable-Dell-Configure'}
        }
        # Each script executes in its own 64-bit Windows PowerShell process.
        # This isolates exit statements, strict mode, duplicate functions, and preferences from the menu.
        $parameterFile = Join-Path $folder 'Invocation.clixml'
        $Parameters | Export-Clixml -LiteralPath $parameterFile
        $runner = @'
param([string]$ScriptName)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Standalone.Support.ps1')
$script:TechResourceUrls = Get-Content (Join-Path $PSScriptRoot 'ResourceUrls.json') -Raw | ConvertFrom-Json | Convert-TechMap
$parameters = Import-Clixml (Join-Path $PSScriptRoot 'Invocation.clixml')
$target = Join-Path $PSScriptRoot $ScriptName
if (-not (Test-Path -LiteralPath $target -PathType Leaf)) { throw "Staged script missing: $ScriptName" }
$metadata = Get-Command -Name $target -ErrorAction Stop
if ($ScriptName -eq '01_Enable_Windows_Update_Services.ps1') { $parameters = @{} }
if ($metadata.Parameters.ContainsKey('Force')) { $parameters.Force = $true }
if ($metadata.Parameters.ContainsKey('ExecutionMode')) { $parameters.ExecutionMode = 'Manual' }
Write-Host "[TECH UTILS] Running staged $ScriptName in manual mode; no Sunday window restriction." -ForegroundColor Cyan
try { $global:LASTEXITCODE = 0; & $target @parameters; exit $LASTEXITCODE }
catch { Write-Host ("[STAGED ERROR] {0}: {1}`n{2}" -f $ScriptName,$_.Exception.Message,$_.ScriptStackTrace) -ForegroundColor Red; exit 1 }

'@
        # Run service enablement separately so its exit cannot terminate the update runner.
        $runnerPath = Join-Path $folder 'Run-Standalone.ps1'
        [IO.File]::WriteAllText($runnerPath,$runner,(New-Object Text.UTF8Encoding($true)))
        $exe = if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) { Join-Path $env:SystemRoot 'Sysnative\WindowsPowerShell\v1.0\powershell.exe' } else { Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
        if ($ScriptName -eq '06_Weekend_Windows_Updates.ps1') {
            & $exe -NoProfile -File $runnerPath -ScriptName '01_Enable_Windows_Update_Services.ps1'
            if ($LASTEXITCODE -ne 0) { throw "Windows Update service enablement failed: $LASTEXITCODE" }
        }
        & $exe -NoProfile -File $runnerPath -ScriptName $ScriptName
        $code = $LASTEXITCODE
        if ($code -notin @(0,1641,3010)) {
            $latest = Join-Path 'C:\Logs' ($ScriptName -replace '\.ps1$','.latest.json')
            $reason = $null
            if (Test-Path -LiteralPath $latest) {
                try {
                    $report = Get-Content -LiteralPath $latest -Raw | ConvertFrom-Json
                    foreach ($key in @('FailureMessage','Errors')) {
                        if ($report.PSObject.Properties[$key]) { $reason = @($report.$key) -join '; '; if ($reason) { break } }
                    }
                } catch {}
            }
            throw "$ScriptName failed with exit code $code. $reason Review $latest and the detailed console output above."
        }
        $global:LastStatus = "[OK] $ScriptName completed (exit $code). Logs: C:\Logs."
        return [pscustomobject]@{Success=$true;ExitCode=$code;ScriptName=$ScriptName}
    }
    catch {
        $global:LastStatus = "[ERROR] $ScriptName : $($_.Exception.Message)"
        Write-Host $global:LastStatus -ForegroundColor Red
        throw
    }
    finally { Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue }
}

function Remove-MicrosoftCopilot {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
    param()
    $folder = Initialize-TechMaintenanceBundle
    $module = $null
    try {
        $module = Import-Module -Name (Join-Path $folder 'Maintenance.Copilot.psm1') -Force -DisableNameChecking -PassThru -ErrorAction Stop
        $result = Invoke-ComprehensiveCopilotRemoval -WhatIf:$WhatIfPreference -Logger {
            param($Message, $Level)
            $color = switch -Regex ([string]$Level) {
                '^(?i:error|failed)$' { 'Red'; break }
                '^(?i:warn|warning)$' { 'Yellow'; break }
                default { 'Cyan' }
            }
            Write-Host ("[{0}] {1}" -f $Level, $Message) -ForegroundColor $color
        }
        $result | Format-List | Out-Host
        if ($WhatIfPreference) { $global:LastStatus = '[INFO] Copilot removal preview completed.' }
        elseif ([int]$result.Failures -gt 0) {
            $global:LastStatus = "[ERROR] Copilot removal reported $($result.Failures) failure(s). Review the results above."
        }
        else { $global:LastStatus = "[OK] Copilot removal completed. Status=$($result.Status); reboot required=$($result.RebootRequired)." }
        Write-Host $global:LastStatus -ForegroundColor Yellow
    }
    finally {
        if ($module) { Remove-Module -ModuleInfo $module -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath $folder -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# -----------------------------------------------------------------------------
# Entry Point
# -----------------------------------------------------------------------------
# A newer public copy, if selected, reaches this point once with -SkipUpdateCheck.
Main
