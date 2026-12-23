# Compton Tech Utils 1.17.3

## Set up a technician copy

Save the public [Compton_Tech_Utils.ps1](../Compton_Tech_Utils.ps1) on a local drive or USB. This file includes the menu and all 11 support files as readable PowerShell and JSON. The [review copies](../TechUtils.Files) are optional. A neighboring file cannot replace an embedded dependency. The utility does not require a campus file share or a GitHub login.

If you have the stock 1.17.0, 1.17.1 or 1.17.2 script, open it normally while online in elevated 64-bit Windows PowerShell 5.1. The automatic updater should launch the new version. Confirm the menu shows 1.17.3 or later. The original file on your drive stays unchanged.

Replace 1.15.3 or 1.16.0 once. The 1.15.3 startup path never called its update function and 1.16.0 shipped without that function. Replacing the copy on a shared USB drive once is enough for everyone who uses that copy.

Use a pilot computer and an elevated 64-bit **Windows PowerShell 5.1** session. Follow local execution policy. From the folder holding the script, run these checks separately.

```powershell
.\Compton_Tech_Utils.ps1 -VerifyOnly
.\Compton_Tech_Utils.ps1 -CheckForUpdate
```

The first command checks all 11 embedded sources and local settings offline. Expect `Status = PASS` and `DependencyFiles = 11`. The second reads the current public release metadata and checks the GitHub repository identity. It does not download the new script or enter the menu. `InstalledVersion` refers to the file you invoked, which may be older than the cached version.

To open the menu with the automatic check, run the following command.

```powershell
.\Compton_Tech_Utils.ps1
```

Use `-SkipUpdateCheck` to open only the file in front of you, including when investigating a release issue. It skips both GitHub and the cache. The normal menu still runs the existing initialization for logging, UAC, IPv6 and TLS. Use the two verification modes above when you only want to check the utility. Review the existing IPv6 configuration before using the full menu on a different network.

## Actions in the public menu

| Option | Tasks in this utility | Operating limits |
| --- | --- | --- |
| **1 · Local administrator** | Create or verify `.\MISAdmin`. The tool checks membership in the local Administrators group by security ID. | Confirm ownership before promoting an existing standard account. The account and password are set to never expire. Existing passwords stay unchanged. |
| **13 · System repair** | Check DISM and SFC results, run DISM RestoreHealth and SFC repair followed by verification, or inspect the Windows volume and start an online NTFS scan. | Review the tool output, DISM log and CBS log. A completed command alone does not prove the issue is fixed. No forced reboot, log clearing, offline disk repair or in-place upgrade. |
| **15 · Local student and automatic sign-in** | Create or verify `.\CC-Student` in the local Users group and set Windows to sign in to that local account on startup. | The account and password are set to never expire. Requires the current password for an existing account. Stops on administrator membership, a disabled account or failed credential validation. No password reset or automatic restart. |
| **17 · Post-deployment** | Inspect installed apps, Office and device errors. Choose the full sequence or skip Windows. The sequence runs app and Office updates, the appropriate HP or Dell driver pass, then optional Windows updates. | Stops at a failed stage or detected restart boundary. Skips the vendor pass on other makes. No requested BIOS change, vendor power schedule, domain join, account creation or forced reboot. |
| **20 · Lab applications and Office** | Inventory machine-wide software in both registry views, upgrade eligible WinGet applications with Office, request an Office-only update or deploy Office using a reviewed configuration. | Close Office first. Office-only servicing checks the Microsoft publisher. Check the build again after servicing. Deployment requires an approved `Office2024ConfigurationSHA256` and matching XML. |

Options 1 and 15 run only when selected. Enter and confirm the password on the workstation for a new account. Press Enter on a blank prompt to cancel. Existing accounts are checked without resetting passwords or enabling disabled accounts. The utility does not rename or delete accounts created by earlier versions. These options do not require a domain connection. Option 14 preserves the two local profile names alongside any technician-supplied exclusions and retains its deployment safeguards.

These are attended workflows. Save open work before entering `RUN` on the update and repair screens. For a Deep Freeze machine, the technician must confirm the machine is thawed and in an approved maintenance window. Option 17 uses the same Windows update engine as option 11. It can enable update services. Follow your normal closeout and refreeze procedure. The public workflows leave out campus credentials, site-specific agents, printer deployment, licensing secrets and other unattended configuration from the separate maintenance scripts.

Internet access and approved vendor resources may still be needed for individual tasks. Windows servicing requires an approved machine-wide PSWindowsUpdate module or the matching configured package pin. WinGet and Office update actions depend on the local products. The Office deployment path uses the Office Deployment Tool, its configured XML and Microsoft downloads. Keep private settings outside the public repository.

## Local account expiration

On each thawed workstation, run **1** for `.\MISAdmin` and **15** for `.\CC-Student`. Each option sets both the account and its password to never expire, including when the account already exists. Updating the utility alone makes no account changes.

- The utility checks the local security ID before adjusting either setting. It skips the write when both are already correct. It leaves machine-wide and domain password policies unchanged.
- If an account's end date has passed, confirm the identity by typing the account name before restoring sign-in eligibility. Disabled accounts stay disabled.
- For an existing student, supply the current password. If the account or password is already expired, the utility corrects expiration before testing sign-in. Those settings may remain corrected even if the password check fails. It does not configure a new automatic sign-in when validation fails.
- Look for `Account never expires. Password never expires.` for each user. If either setting cannot be verified, review the reported error before refreezing. After a student password change, run option 15 again with the new password.

The utility uses [Set-LocalUser](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.localaccounts/set-localuser?view=powershell-5.1) for existing accounts and verifies the account end date separately from the [Win32_UserAccount](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-useraccount) password expiration flag.

## Option 15 on a lab workstation

Use this on an approved shared lab computer. Anyone with physical access can use the student session after startup. Keep its password unique to that purpose. A local administrator can recover an automatic sign-in secret. Other Windows sign-in policies remain in effect.

1. Thaw the pilot computer if it runs Deep Freeze. Open the utility in elevated 64-bit Windows PowerShell 5.1 and select **15**. If another account already has automatic sign-in, confirm `REPLACE` only when you intend to switch it to the local student.
2. For a new account, enter the password twice. For an existing account, enter the current password once. The utility checks Windows interactive logon against the local computer and validates the returned security ID. It does not retry a failed password.
3. The utility writes the credential to the protected Windows LSA secret and removes the legacy plaintext Winlogon password value if present. It targets the computer name and `CC-Student`, clears `AutoLogonCount` and `ForceAutoLogon`, then enables `AutoAdminLogon` and checks the resulting settings. The student is still able to sign out. Option 1 does not configure sign-in.
4. After a successful configuration, restart when safe. In the session that opened automatically, run `whoami.exe`. Confirm the result is `<computername>\cc-student`. Refreeze according to the normal lab procedure after verifying the result. Setup itself never requests a reboot.
5. If setup fails, check the account and the reported Windows error. A newly created account may already exist. A failed protected write triggers restoration of the previous nonsecret settings. A later verification failure attempts to disable automatic sign-in. Review any cleanup warning before restarting. Rerun option 15 when the password changes.

If the sign-in screen remains, review interactive logon rights, password expiry and any required logon banner with the policy administrator. The utility does not remove those policies. Microsoft documents [automatic sign-in restrictions](https://learn.microsoft.com/en-us/troubleshoot/windows-server/user-profiles-and-logon/turn-on-automatic-logon), [protected automatic logon storage](https://learn.microsoft.com/en-us/windows/win32/secauthn/protecting-the-automatic-logon-password) and [the limits of LSA protection](https://learn.microsoft.com/en-us/sysinternals/downloads/autologon).

## How the automatic check works

1. A normal launch checks `TechUtils.Release.json` on `main` at `raw.githubusercontent.com` over HTTPS. The feed is size-limited and may only specify the product, three-part version, full Git commit, file length and SHA-256. HTTP redirects and custom certificate-validation callbacks are rejected.
2. For an update, the tool checks the repository ID, owner ID, name, visibility and branch using `api.github.com`. It retrieves the single script from that exact commit on the fixed public repository. It never takes an execution command or an alternate download URL from the feed.
3. It verifies the length, SHA-256, product name, version, encoding, PowerShell parse and required parameters. It stages the candidate in a restricted directory under `%ProgramFiles%\ComptonTechUtils-Public`. It checks signatures and invokes the offline self-test before promoting the file. An existing valid Authenticode signature requires the same signing certificate on a replacement.
4. The highest verified newer copy starts once with a second check suppressed. The version in the menu identifies the running code. The original USB or local file stays intact. Each computer maintains its own cache. Changes on a frozen volume can disappear at restart.
5. When GitHub is unavailable, a verified newer local cache can still run. Otherwise the original opens. A failed update does not replace the original. The utility checks cache hashes on reuse. An invalid entry is ignored. A modified installer URL, a configured pin or strict publisher hash settings disable automatic handoff so local policy is preserved.

**Trust boundary.** The stock public script is unsigned. SHA-256 checks the bytes against the release metadata. Both come from the same repository. Anyone who can change the release feed and publish code there could supply a new administrator-level script. Restrict GitHub write access, review releases and protect the publishing branch. Where an independent publisher guarantee is required, use an approved signed distribution and signing policy. No execution policy is changed by the updater.

## Publishing a future release

Keep the utility's version header, `$script:TechVersion` and menu heading in sync. Update embedded sources and their pins together. Test `-VerifyOnly` from a folder containing only the new file. Pilot on Windows and commit the reviewed script first. Do not use a branch name as a release pointer.

In a clean local Git checkout at that reviewed commit, the following creates the next feed file. Review the exact file, update the repository checksum list, then commit and publish the feed. The updaters follow promoted versions only. Editing the script alone does not cause a rollout.

```powershell
$path = (Get-Item -LiteralPath .\Compton_Tech_Utils.ps1).FullName
$commit = git rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $commit -cnotmatch '^[a-f0-9]{40}$') { throw 'Check the release commit.' }
$expected = git rev-parse 'HEAD:Compton_Tech_Utils.ps1'
if ($LASTEXITCODE -ne 0) { throw 'The reviewed commit has no utility.' }
$actual = git hash-object --no-filters -- $path
if ($LASTEXITCODE -ne 0 -or $expected -cne $actual) { throw 'File differs from the committed copy.' }
$report = & $path -VerifyOnly
if ($report.Status -ne 'PASS') { throw 'Self-test failed.' }
$feed = [ordered]@{
    Product = 'Compton_Tech_Utils'
    Version = $report.Version
    Commit  = $commit
    Size    = (Get-Item -LiteralPath $path).Length
    SHA256  = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
}
[IO.File]::WriteAllText((Join-Path $PWD 'TechUtils.Release.json'), ($feed | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
```

If a correction is needed, publish a new higher version. Existing verified copies do not automatically downgrade. For a pilot, retain a trusted previous copy and launch it with `-SkipUpdateCheck` if needed.

