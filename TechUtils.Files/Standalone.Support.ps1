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
