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
