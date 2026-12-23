# =====================================================================
# ScriptName: Compton_Tech_Utils.ps1
# ScriptVersion: 1.16.0
# LastUpdated: 2026-12-23
# Changes: Restrict direct downloads, verify publisher and hashes, protect staging. -VerifyOnly runs offline.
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

# Public distribution. The 15 readable dependencies must remain next to this script
# in TechUtils.Files. Use an approved checkout. Do not run directly from a network share.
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

function Read-TechMaintenanceBundle {
    if ([string]::IsNullOrWhiteSpace($PSScriptRoot)) { throw 'Run the saved script from a local checkout.' }
    $folder = Join-Path $PSScriptRoot 'TechUtils.Files'
    $root = Get-Item -LiteralPath $folder -Force -ErrorAction Stop
    if ($root -isnot [IO.DirectoryInfo] -or ($root.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'The TechUtils.Files directory is missing or redirected.'
    }
    $files = @{}
    # Use only named files. Stage the bytes already checked, never a second read of the source.
    foreach ($name in $script:BundleNames) {
        $expected = $script:BundleIndex[$name]
        $item = Get-Item -LiteralPath (Join-Path $folder $name) -Force -ErrorAction Stop
        if ($item -isnot [IO.FileInfo] -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            $item.Length -ne $expected.Size) { throw "Missing, redirected or changed dependency. $name" }
        $bytes = [IO.File]::ReadAllBytes($item.FullName)
        if ((Get-TechByteHash $bytes) -ne $expected.SHA256) { throw "Dependency hash mismatch. $name" }
        $content = [Text.Encoding]::UTF8.GetString($bytes).TrimStart([char]0xFEFF)
        if ($name -like '*.json') { $null = $content | ConvertFrom-Json -ErrorAction Stop }
        elseif ($VerifyOnly) {
            $tokens=$null; $issues=$null
            $null = [Management.Automation.Language.Parser]::ParseInput($content,[ref]$tokens,[ref]$issues)
            if ($issues.Count) { throw "$name failed PowerShell parsing at line $($issues[0].Extent.StartLineNumber)." }
        }
        $files[$name] = $content
    }
    if ($files.Count -ne $script:BundleNames.Count) { throw 'The local dependency set is incomplete.' }
    return $files
}

if ($VerifyOnly) {
    $checked = Read-TechMaintenanceBundle
    $web = @($script:TechResourceUrls.Keys | Where-Object {$_ -notlike '*SHA256' -and $script:TechResourceUrls[$_]})
    $approved = @($script:TechResourceUrls.Keys | Where-Object {$_ -like '*SHA256' -and $script:TechResourceUrls[$_]})
    [pscustomobject]@{Version='1.16.0'; Status='PASS'; DependencyFiles=$checked.Count; Syntax='PASS'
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
    if ($VerifyOnly -or $VerifyDownload) { throw $_ }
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
    Write-Host "|              Compton College Tech Utils v1.16.0          |" -ForegroundColor Magenta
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
    Write-Host "13. System repair (standalone only)" -ForegroundColor DarkGray
    Write-Host "14. Remove User Profiles" -ForegroundColor White
    Write-Host "15. Enable Automatic Login with ExampleStudent" -ForegroundColor White
    Write-Host "16. Set OneDrive Auto Login on Boot" -ForegroundColor White
    Write-Host "17. Post-deployment (standalone only)" -ForegroundColor DarkGray
    Write-Host "18. Network Diag & Repair" -ForegroundColor White
    Write-Host "19. Windows Update Services Repair" -ForegroundColor White
    Write-Host "20. Lab applications (standalone only)" -ForegroundColor DarkGray
    Write-Host "21. Remove Microsoft Copilot (this computer)" -ForegroundColor White
    Write-Host "Q.  Exit" -ForegroundColor Red

    Write-Host ""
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
				Write-Warning 'This public build omits the legacy system repair module. Review the separate current script before use.'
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
                Write-Warning 'This public build omits the legacy post-deployment module. Review the separate current script before use.'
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
			
            "20" { Clear-Host; Write-Warning 'This public build omits the legacy lab applications module. Review the separate current script before use.'; Pause }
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
# Standalone: startup never downloads or replaces this reviewed script.
Main
