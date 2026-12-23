# Public package 3.0.25

**Public edition.** Keep `TechUtils.Files` beside the utility. It verifies 11 dependencies and omits earlier site-specific modules. Menu options 13, 17 and 20 are informational in this edition. The current [system repair](08_System_Repair.ps1), [post-deployment](Post-Deployment.ps1) and [application maintenance](04_Sunday_Lab_Application_Maintenance.ps1) scripts are separate tools. Review their requirements before use. Public and site packages have different hashes.

**Imaging safeguards.** The public post-deployment script stops before making changes unless the operator selects `-ConfirmDeployment` and supplies approved values for `-ScriptsSourcePath`, `-DellCommandUpdateSharePath` and `-DotNetDesktopRuntimeSharePath`. Configure additional paths for each optional feature before enabling it. Optional printer, agent, software, update, firmware, activation and reboot settings default to off. Supply a trusted staging environment and verify both deployment sources before any pilot.

December 23, 2026 · Weekly maintenance source update

The [manifest](DeploymentManifest.json) covers 26 managed files. This snapshot updates 24 PowerShell files and retains both policies. Four standalone tools are listed below. The [Action1 candidate](Candidates/Action1/README.md) is outside the deployment manifest.

## Maintenance changes

| Area | What changed |
| --- | --- |
| Package and scheduling | Script 00 accepts the expected queue slots. The launcher and registrar coordinate Sunday disk checks and four Monday verification tasks. |
| Windows servicing | Scripts 01, 06, 07, 09 and 15 check service state, freeze state, reboot readiness or closeout evidence. The final closeout pass can change the endpoint. |
| Profiles and applications | Script 02 rechecks eligibility before removing a profile. Script 03 keeps separate Adobe channels. Script 04 removes BitLocker provisioning and key backup. |
| Hardware and recovery | Script 05 and the Dell helper target Sunday and Monday at midnight. The watchdog limits idle share checks and backs off on failures. Startup notices and repair display restoration use the updated helpers. |
| Diagnostics | Script 08 verifies online repairs, checks Sunday disk eligibility and handles Adobe cleanup policy. Script 14 collects installer usage and event evidence. Script 10 verifies the NTP provider. Script 16 distinguishes freeze state from reporting failures. |
| Support | Updated the shared framework, Copilot cleanup, Edge servicing, component repair, fleet status, imaging and AD password expiry tools. |

## Version inventory

| File | Scope | Previous | Current |
| --- | --- | --- | --- |
| [00_Update-Scripts-FromShare.ps1](00_Update-Scripts-FromShare.ps1) | Managed | 4.12.7 | 4.12.8 |
| [01_Enable_Windows_Update_Services.ps1](01_Enable_Windows_Update_Services.ps1) | Managed | 2.8.11 | 2.8.13 |
| [02_Remove_User_Profiles.ps1](02_Remove_User_Profiles.ps1) | Managed | 2.5.26 | 2.5.27 |
| [03_Weekend_Apps_Update.ps1](03_Weekend_Apps_Update.ps1) | Managed | 2.3.5 | 2.3.22 |
| [04_Sunday_Lab_Application_Maintenance.ps1](04_Sunday_Lab_Application_Maintenance.ps1) | Managed | 1.19.25 | 1.19.40 |
| [05_Weekend_HP_Drivers_Update.ps1](05_Weekend_HP_Drivers_Update.ps1) | Managed | 3.4.14 | 3.4.15 |
| [06_Weekend_Windows_Updates.ps1](06_Weekend_Windows_Updates.ps1) | Managed | 2.3.7 | 2.3.8 |
| [07_Force_Reboot_Install_Updates.ps1](07_Force_Reboot_Install_Updates.ps1) | Managed | 2.3.6 | 2.3.7 |
| [08_System_Repair.ps1](08_System_Repair.ps1) | Managed | 4.14.7 | 4.14.11 |
| [09_Disable_Windows_Update_Services.ps1](09_Disable_Windows_Update_Services.ps1) | Managed | 2.0.10 | 2.0.12 |
| [10_Sync_System_Time.ps1](10_Sync_System_Time.ps1) | Managed | 2.0.13 | 2.0.14 |
| [14_Endpoint_Health_Inventory.ps1](14_Endpoint_Health_Inventory.ps1) | Managed | 1.15.1 | 1.19.9 |
| [15_Sunday_Update_Closeout.ps1](15_Sunday_Update_Closeout.ps1) | Managed | 1.1.12 | 1.1.13 |
| [16_Check_Deep_Freeze_Status.ps1](16_Check_Deep_Freeze_Status.ps1) | Managed | 1.3.6 | 1.3.7 |
| [Get-MaintenanceFleetStatus.ps1](Get-MaintenanceFleetStatus.ps1) | Managed | 1.0.0 | 1.0.1 |
| [Invoke-MaintenanceScript.ps1](Invoke-MaintenanceScript.ps1) | Managed | 2.3.3 | 2.3.13 |
| [Maintenance.Copilot.psm1](Maintenance.Copilot.psm1) | Managed | 1.2.5 | 1.2.6 |
| [Maintenance.Framework.psm1](Maintenance.Framework.psm1) | Managed | 2.4.0 | 2.4.1 |
| [Register-Tasks_SYSTEM.ps1](Register-Tasks_SYSTEM.ps1) | Managed | 4.14.2 | 4.16.6 |
| [Repair-MicrosoftEdgeUpdate.ps1](Repair-MicrosoftEdgeUpdate.ps1) | Managed | 1.0.1 | 1.0.2 |
| [Repair-Windows-ComponentStore.ps1](Repair-Windows-ComponentStore.ps1) | Managed | 2.2.0 | 2.2.1 |
| [RepairScreen.psm1](RepairScreen.psm1) | Managed | 1.5.3 | 1.5.4 |
| [Show-RecoveryNotice.ps1](Show-RecoveryNotice.ps1) | Managed | 1.5.4 | 1.5.5 |
| [Watch-RebootRecovery.ps1](Watch-RebootRecovery.ps1) | Managed | 1.5.4 | 1.5.10 |
| [03_Weekend_Apps_Update.ps1](Candidates/Action1/03_Weekend_Apps_Update.ps1) | Candidate | Added | 2.3.23 |
| [Check-ADPasswordExpiry.ps1](Check-ADPasswordExpiry.ps1) | Standalone | Unversioned | 1.0.0 |
| [Compton_Tech_Utils.ps1](Compton_Tech_Utils.ps1) | Standalone | 1.15.2 | 1.16.0 |
| [Post-Deployment.ps1](Post-Deployment.ps1) | Standalone | 2.4.1 | 2.4.2 |
| [Set-Dell-BIOS-Settings.ps1](Set-Dell-BIOS-Settings.ps1) | Standalone | 2.4.1 | 2.4.2 |

## Download checks

`Compton_Tech_Utils.ps1` 1.16.0 restricts direct download sources and checks publisher signatures before using supported installers. It checks the built-in .NET desktop runtime SHA-512 value. Optional SHA-256 pins are unset in this reference. A recorded digest alone cannot establish the publisher. Obtain approved hashes independently before configuring pins.

Keep [TechUtils.Files](TechUtils.Files) next to the main script. The public package exposes each dependency as source. Run the following from the script directory to check all 11 file lengths, SHA-256 digests, JSON and PowerShell syntax offline.

```powershell
powershell.exe -NoProfile -File .\Compton_Tech_Utils.ps1 -VerifyOnly
```

For an authorized Windows pilot, `-VerifyDownload Hpia`, `-VerifyDownload Cmsl`, `-VerifyDownload OfficeTool` and `-VerifyDownload DesktopRuntime` perform network checks without installing the payload. Review the signer and the hash comparisons. The dependency files are specific to the technician tool. Replacing one with the scheduled script of the same name will fail verification. Use the exact checkout bytes.

## Configuration and rollout

- Script 05 uses local examples under `%ProgramFiles%\Example\DriverResources`. Select trusted files for each parameter. Keep credentials and production configuration outside Git. Configure approved network paths, the Wi-Fi profile, identities, domain, fleet trust and firmware settings in an access-controlled staging environment. The script examples use placeholder addresses. Fleet certificate verification is enabled.
- Review the account and device exclusions before using profile cleanup. Live cleanup blocks on default example accounts. Storage sampling for the original pilot machines is disabled in this reference.
- Restore the deployment configuration before regenerating the manifest. Compare all hashes with the approved staging files. Keep the two policy files with the 24 managed PowerShell files. The four standalone tools and the Action1 candidate do not belong in the managed file list.
- Test the launcher, Sunday queue, Monday verification, thaw and refreeze behavior, OEM firmware and Adobe servicing on isolated Windows computers. Confirm actual results in the logs. Keep the previous package, policy, manifest and task definitions together for rollback.

## Checks performed

- PowerShell 7.6.9 parser on the source trees, embedded PowerShell files and heartbeat scripts.
- Offline Tech Utils verification, 83 local checks and rejection of a modified dependency, missing file, redirected path and malformed pin. Synthetic installer health and cleanup decision tests passed.
- SHA-256 checks against the exact repository files and review of the readable dependencies and the heartbeat payload.

These checks do not validate vendor availability, live Windows behavior, deployment-share equivalence or production approval.
