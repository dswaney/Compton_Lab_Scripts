#requires -version 5.1
# ModuleVersion: 1.2.6
# LastUpdated: 2026-12-21
<#
.SYNOPSIS
    Shared Microsoft Copilot removal and disablement for Compton College endpoints.
.DESCRIPTION
    Provides one canonical routine used by post-deployment, profile cleanup,
    and optional system repair. The routine removes installed/provisioned
    Copilot packages, stops Copilot processes, disables Copilot tasks, applies
    machine and user policies, cleans shortcuts, and verifies the result.
.NOTES
    v1.2.6 verifies inventory and hive unload and narrows removal to Microsoft products.
    v1.2.5 skips ExampleAdmin user-hive and profile-shortcut changes while retaining
    machine-wide package removal and verification. Exclusions are logged.
    v1.2.4 recognizes empty-user catalog remnants only after successful
    provisioning and per-profile registration checks, without broadening removal.
    v1.2.3 reads only required uninstall values, avoiding registry-provider casts
    of unrelated values while retaining strict Microsoft Copilot matching.
    v1.2.2 reports exclusively staged Appx remnants separately from installed
    user registrations, avoiding repeated removal and false verification failures.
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

$script:CopilotModuleVersion = '1.2.6'

function Test-CopilotExcludedUserProfile {
    param([string]$Sid, [string]$ProfilePath)

    if (-not [string]::IsNullOrWhiteSpace($Sid)) {
        try {
            $identity = New-Object Security.Principal.SecurityIdentifier($Sid)
            $account = $identity.Translate([Security.Principal.NTAccount]).Value
            if (($account -split '\\')[-1] -ieq 'ExampleAdmin') { return $true }
        } catch { }
        if ([string]::IsNullOrWhiteSpace($ProfilePath)) {
            $entry = Get-ItemProperty -LiteralPath "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$Sid" -ErrorAction SilentlyContinue
            $pathValue = Get-CopilotPropertyValue -InputObject $entry -Name 'ProfileImagePath'
            if ($pathValue) { $ProfilePath = [Environment]::ExpandEnvironmentVariables([string]$pathValue) }
        }
    }
    return (-not [string]::IsNullOrWhiteSpace($ProfilePath) -and
        (Split-Path -Leaf $ProfilePath) -match '^(?i:ExampleAdmin)(?:\..+)?$')
}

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
        & $Logger $Message $Level | Out-Null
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
                Where-Object { $_.Name -match '^(?i:(?:Microsoft[. ]?|MS|M365|Windows[. ]?)?Copilot|MicrosoftOfficeHub|Microsoft[.]MicrosoftOfficeHub)(?:$|[._ -])' }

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

function Test-CopilotPackageStagedOnly {
    param([Parameter(Mandatory)]$Package)

    # Unknown or missing state remains actionable; exclude only proven staged-only entries.
    $users = @(Get-CopilotPropertyValue -InputObject $Package -Name 'PackageUserInformation')
    if ($users.Count -eq 0) { return $false }
    foreach ($user in $users) {
        if ($null -eq $user) { return $false }
        $state = [string](Get-CopilotPropertyValue -InputObject $user -Name 'InstallState')
        if ($state -ne 'Staged') { return $false }
    }
    return $true
}

function Test-CopilotPackageCatalogRemnant {
    param(
        [Parameter(Mandatory)]$Package,
        [scriptblock]$Logger
    )

    # Missing state is not proof of removal. Require an explicit empty collection
    # plus independent, successful provisioning and per-user registration queries.
    $userProperty = $Package.PSObject.Properties['PackageUserInformation']
    if ($null -eq $userProperty -or $null -eq $userProperty.Value) { return $false }
    if (@($userProperty.Value).Count -ne 0) { return $false }
    $name = [string](Get-CopilotPropertyValue -InputObject $Package -Name 'Name')
    $fullName = [string](Get-CopilotPropertyValue -InputObject $Package -Name 'PackageFullName')
    if ([string]::IsNullOrWhiteSpace($name) -or [string]::IsNullOrWhiteSpace($fullName)) { return $false }

    try {
        $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object {
            $_.DisplayName -eq $name -or $_.PackageName -eq $fullName
        })
        if ($provisioned.Count -gt 0) { return $false }
        $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction Stop | Where-Object { -not $_.Special })
        if ($profiles.Count -eq 0) { throw 'No regular user profiles were available for independent verification.' }
        foreach ($profile in $profiles) {
            $sid = [string]$profile.SID
            if ([string]::IsNullOrWhiteSpace($sid)) { throw 'A regular profile did not have a readable SID.' }
            $registered = @(Get-AppxPackage -User $sid -Name $name -ErrorAction Stop)
            if ($registered.Count -gt 0) { return $false }
        }
        Write-CopilotMessage -Logger $Logger -Level INFO -Message ("Confirmed inactive catalog remnant: {0}; empty user metadata; no provisioned package; no registration in {1} checked user profile(s)." -f $fullName,$profiles.Count)
        return $true
    }
    catch {
        Write-CopilotMessage -Logger $Logger -Level WARN -Message ("Cannot classify empty-user package as an inactive remnant: {0}; {1}. It remains actionable/unresolved." -f $fullName,$_.Exception.Message)
        return $false
    }
}

function Get-CopilotDesktopRegistrations {
    [CmdletBinding()]
    param()

    $uninstallRoots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall'
    )

    # Get-ItemProperty reads every value, including unrelated malformed values.
    # RegistryKey.GetValue reads only the fields needed for identification and uninstall.
    $registrations = foreach ($root in $uninstallRoots) {
        if (-not (Test-Path -LiteralPath $root)) { continue }
        foreach ($key in @(Get-ChildItem -LiteralPath $root -ErrorAction Stop)) {
            try {
                $displayName = [string]$key.GetValue('DisplayName', '')
                if ($displayName -notmatch '^(?i:Microsoft Copilot|Copilot)$') { continue }
                $publisher = [string]$key.GetValue('Publisher', '')
                if ($publisher -notmatch '^(?i:Microsoft Corporation|Microsoft)$') { continue }
                [pscustomobject]@{
                    PSPath = [string]$key.PSPath
                    DisplayName = $displayName
                    Publisher = $publisher
                    DisplayVersion = [string]$key.GetValue('DisplayVersion', '')
                    QuietUninstallString = [string]$key.GetValue('QuietUninstallString', '')
                    UninstallString = [string]$key.GetValue('UninstallString', '')
                }
            }
            catch {
                # An unreadable required field must not become a false clean result.
                throw ("Unable to read Copilot detection/uninstall values at '{0}': {1}" -f $key.Name, $_.Exception.Message)
            }
            finally {
                $key.Close()
            }
        }
    }
    return @($registrations | Sort-Object PSPath -Unique)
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
            if ($parsed.FilePath -notmatch '^[A-Za-z]:\\') { throw 'Only a local Copilot uninstaller is allowed.' }
            $signature = Get-AuthenticodeSignature -LiteralPath $parsed.FilePath -ErrorAction Stop
            if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch '(^|,\s*)O=Microsoft Corporation(,|$)') {
                throw 'Microsoft signature could not be verified on the registered uninstaller.'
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
            $process = $null
            try {
                $process = Start-Process -FilePath $parsed.FilePath -ArgumentList $arguments -WindowStyle Hidden -PassThru -ErrorAction Stop
                if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
                    try { $process.Kill() } catch {}
                    throw ("Microsoft Copilot uninstall timed out after {0} seconds." -f $TimeoutSeconds)
                }
    
                $exitCode = [int]$process.ExitCode
            } finally { if ($null -ne $process) { $process.Dispose() } }
            $Result.DesktopUninstallExitCodes += $exitCode
            if ($exitCode -in @(1641,3010)) { $Result.RebootRequired = $true }

            $registrationRemoved = $false
            for ($attempt = 0; $attempt -lt 15; $attempt++) {
                if (@(Get-CopilotDesktopRegistrations | Where-Object { $_.PSPath -eq $registration.PSPath }).Count -eq 0) {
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
                $parents = @($copilotRoot,(Split-Path -Parent $copilotRoot))
                foreach ($folder in $parents) {
                    if ((Get-Item -LiteralPath $folder -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint) {
                        throw 'Refusing redirected Copilot directory cleanup.'
                    }
                }
                if (Get-ChildItem -LiteralPath $copilotRoot -Recurse -Force -ErrorAction Stop |
                    Where-Object { $_.Attributes -band [IO.FileAttributes]::ReparsePoint } | Select-Object -First 1) {
                    throw 'Refusing orphan cleanup with a reparse point.'
                }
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

function Dismount-CopilotProfile {
    param([Parameter(Mandatory)][string]$MountName)
    for ($attempt=1; $attempt -le 3; $attempt++) {
        [gc]::Collect()
        [gc]::WaitForPendingFinalizers()
        & reg.exe unload "HKU\$MountName" 2>&1 | Out-Null
        if ($LASTEXITCODE -eq 0) { return }
        if ($attempt -lt 3) { Start-Sleep -Milliseconds 500 }
    }
    throw "Registry hive HKU\$MountName is still mounted. Check open handles before signing in."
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
        RemainingStagedPackages      = 0
        StagedPackageNames            = @()
        RemainingCatalogRemnants     = 0
        CatalogRemnantNames          = @()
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
        'Microsoft.Copilot*', 'Microsoft.MicrosoftCopilot*', 'Microsoft.Windows.Copilot*', 'Microsoft.Microsoft365Copilot*',
        'Microsoft.Windows.Ai.Copilot.Provider',
        'Microsoft.MicrosoftOfficeHub'
    )

    Write-CopilotMessage -Logger $Logger -Message "Starting comprehensive Microsoft Copilot removal (module $($script:CopilotModuleVersion))."
    try {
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

        foreach ($process in @(Get-Process -ErrorAction Stop | Where-Object { $_.ProcessName -match '^(?:MS|M365|Microsoft[. ]?|Windows[. ]?)?Copilot(?:[.](?:App|Host))?$' })) {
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

        foreach ($task in @(Get-ScheduledTask -ErrorAction Stop | Where-Object {
            $_.TaskName -match '^(?:MS|M365|Microsoft[. ]?|Windows[. ]?)?Copilot(?:$|[._ -]|Update)' -or
            $_.TaskPath -match '^\\Microsoft\\(?:Windows\\)?Copilot\\'
        })) {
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

        $loadedUserSids = @(Get-ChildItem Registry::HKEY_USERS -ErrorAction Stop |
            Where-Object { $_.PSChildName -match '^S-1-5-21-(?:\d+-){3}\d+$' } |
            Select-Object -ExpandProperty PSChildName)
        foreach ($sid in $loadedUserSids) {
            if (Test-CopilotExcludedUserProfile -Sid $sid) {
                Write-CopilotMessage -Logger $Logger -Level INFO -Message "Skipping excluded ExampleAdmin loaded user hive: $sid."
                continue
            }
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
            $profileEntries = @(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\*' -ErrorAction Stop |
                Where-Object { $_.PSChildName -match '^S-1-5-21-(?:\d+-){3}\d+$' })
            foreach ($profile in $profileEntries) {
                $sid = [string]$profile.PSChildName
                if ($sid -in $loadedUserSids) { continue }
                $profilePath = [Environment]::ExpandEnvironmentVariables([string]$profile.ProfileImagePath)
                if (Test-CopilotExcludedUserProfile -Sid $sid -ProfilePath $profilePath) {
                    Write-CopilotMessage -Logger $Logger -Level INFO -Message "Skipping excluded ExampleAdmin offline user hive without mounting: $profilePath."
                    continue
                }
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
                    }
                    finally {
                        Dismount-CopilotProfile -MountName $mountName
                    }
                    $result.OfflineUserHivesUpdated++
                }
                catch {
                    $result.Failures++
                    Write-CopilotMessage -Logger $Logger -Message "Failed applying Copilot policies to offline profile ${profilePath}: $($_.Exception.Message)" -Level WARN
                }
            }

            $defaultHive = Join-Path $env:SystemDrive 'Users\Default\NTUSER.DAT'
            if (Test-Path -LiteralPath $defaultHive -PathType Leaf) {
                $mountName = 'ComptonCopilotDefault_' + [guid]::NewGuid().ToString('N')
                try {
                    if ($PSCmdlet.ShouldProcess($defaultHive,'Apply Copilot policies to Default User')) {
                        & reg.exe load "HKU\$mountName" $defaultHive 2>&1 | Out-Null
                        if ($LASTEXITCODE -ne 0) { throw "reg.exe load returned $LASTEXITCODE" }
                        try {
                            Set-CopilotUserPolicies -HiveRoot "Registry::HKEY_USERS\$mountName"
                            Disable-CopilotStartupEntriesForHive -HiveRoot "Registry::HKEY_USERS\$mountName" -Result $result -Logger $Logger
                        }
                        finally {
                            Dismount-CopilotProfile -MountName $mountName
                        }
                        $result.OfflineUserHivesUpdated++
                    }
                }
                catch {
                    $result.Failures++
                    Write-CopilotMessage -Logger $Logger -Message "Failed applying Copilot policies to Default User: $($_.Exception.Message)" -Level WARN
                }
            }
        }

        $installed = @(Get-AppxPackage -AllUsers -ErrorAction Stop | Where-Object {
            $name = [string]$_.Name; $fullName = [string]$_.PackageFullName
            @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
        } | Sort-Object PackageFullName -Unique)
        $result.InstalledPackagesFound = $installed.Count
        foreach ($package in $installed) {
            if (Test-CopilotPackageStagedOnly -Package $package) {
                Write-CopilotMessage -Logger $Logger -Message ("Staged-only Copilot package has no installed user registration; skipping repeat removal: {0}" -f $package.PackageFullName)
                continue
            }
            if (Test-CopilotPackageCatalogRemnant -Package $package -Logger $Logger) {
                Write-CopilotMessage -Logger $Logger -Message ("Skipping repeat removal of independently verified inactive catalog remnant: {0}" -f $package.PackageFullName)
                continue
            }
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

        $provisioned = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object {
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
            if ($profile.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if (Test-CopilotExcludedUserProfile -ProfilePath $profile.FullName) {
                Write-CopilotMessage -Logger $Logger -Level INFO -Message "Skipping excluded ExampleAdmin profile shortcuts: $($profile.FullName)."
                continue
            }
            $shortcutRoots += Join-Path $profile.FullName 'Desktop'
            $shortcutRoots += Join-Path $profile.FullName 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs'
        }
        foreach ($root in $shortcutRoots | Select-Object -Unique) {
            if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
            foreach ($shortcut in @(Get-ChildItem -LiteralPath $root -Recurse -Force -File -ErrorAction SilentlyContinue |
                Where-Object { $_.BaseName -match '^(?:(?:Microsoft |Windows |Microsoft 365 |M365 |MS)?Copilot(?: \(.*\))?|Microsoft 365 \(Copilot\))$' -and $_.Extension -in @('.lnk','.url') })) {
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
                if ($PSCmdlet.ShouldProcess("Explorer [$($explorer.Id)]",'Restart Explorer')) {
                    try { Stop-Process -Id $explorer.Id -Force -ErrorAction Stop }
                    catch { $result.Failures++; Write-CopilotMessage -Logger $Logger -Message 'Explorer restart failed.' -Level WARN }
                }
            }
        }

        $remainingPackages = @(Get-AppxPackage -AllUsers -ErrorAction Stop | Where-Object {
            $name = [string]$_.Name; $fullName = [string]$_.PackageFullName
            @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
        })
        $stagedPackages = @($remainingPackages | Where-Object { Test-CopilotPackageStagedOnly -Package $_ })
        $result.RemainingStagedPackages = $stagedPackages.Count
        $result.StagedPackageNames = @($stagedPackages | ForEach-Object { [string]$_.PackageFullName })
        $result.RemainingInstalledPackages = 0
        foreach ($package in $remainingPackages) {
            $stagedOnly = Test-CopilotPackageStagedOnly -Package $package
            $catalogRemnant = $false
            if (-not $stagedOnly) {
                $catalogRemnant = Test-CopilotPackageCatalogRemnant -Package $package -Logger $Logger
            }
            if ($catalogRemnant) {
                $result.RemainingCatalogRemnants++
                $result.CatalogRemnantNames += [string]$package.PackageFullName
            }
            elseif (-not $stagedOnly) {
                $result.RemainingInstalledPackages++
            }
            $inactive = ($stagedOnly -or $catalogRemnant)
            Write-CopilotMessage -Logger $Logger -Level $(if ($inactive) { 'INFO' } else { 'ERROR' }) -Message ("Copilot package verification: {0}; StagedOnly={1}; CatalogRemnant={2}; UserStates={3}" -f $package.PackageFullName,$stagedOnly,$catalogRemnant,([string]$package.PackageUserInformation))
        }
        $result.RemainingProvisionedPackages = @(Get-AppxProvisionedPackage -Online -ErrorAction Stop | Where-Object {
            $name = [string]$_.DisplayName; $fullName = [string]$_.PackageName
            @($packagePatterns | Where-Object { $name -like $_ -or $fullName -like $_ }).Count -gt 0
        }).Count
        $result.RemainingDesktopApplications = @(Get-CopilotDesktopRegistrations).Count
    } catch {
        $result.Failures++
        $result.Status = 'FailedVerification'
        Write-CopilotMessage -Logger $Logger -Message ("Copilot inspection incomplete. " + $_.Exception.Message) -Level ERROR
        return [pscustomobject]$result
    }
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
    elseif ($result.RemainingCatalogRemnants -gt 0) {
        $result.Status = 'InactivePackageRemnantsOnly'
    }
    elseif ($result.RemainingStagedPackages -gt 0) {
        $result.Status = 'StagedRemnantsOnly'
    }
    else {
        $result.Status = 'RemovedOrNotPresent'
    }

    $level = if ($result.Failures -gt 0) { 'ERROR' } else { 'OK' }
    Write-CopilotMessage -Logger $Logger -Level $level -Message ("Copilot removal completed. Status={0}; DesktopRemoved={1}; InstalledRemoved={2}; ProvisionedRemoved={3}; StartupEntriesDisabled={4}; UserHives={5}; OfflineHives={6}; Failures={7}; CatalogRemnants={8}" -f $result.Status,$result.DesktopApplicationsRemoved,$result.InstalledPackagesRemoved,$result.ProvisionedPackagesRemoved,$result.StartupEntriesDisabled,$result.UserHivesUpdated,$result.OfflineUserHivesUpdated,$result.Failures,$result.RemainingCatalogRemnants)
    return [pscustomobject]$result
}

Export-ModuleMember -Function 'Invoke-ComprehensiveCopilotRemoval'
