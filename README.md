# DismMakePE

A focused PowerShell workflow for customizing WinPE `boot.wim` with:
- offline driver injection from a vendor CAB
- a predefined set of WinPE optional components
- transcript and DISM log output for troubleshooting

This repository contains only automation code. It does not include Microsoft binaries, WinPE images, ADK files, or third-party driver packages.

## What This Script Does

`DismMakePE.ps1` performs this sequence:
1. Preflight checks for working folder, `boot.wim`, CAB source, and WinPE package root
2. Cleanup of stale mounted images
3. Mount of `media\sources\boot.wim`
4. CAB extraction into a local `Drivers` folder
5. Offline driver injection (`Add-WindowsDriver`)
6. WinPE optional component injection (`Add-WindowsPackage`)
7. Commit and dismount of the image

## Required Inputs

The script requires two mandatory parameters:
- `-WorkingDirectory` (path that already contains `media\sources\boot.wim`)
- `-CabPath` (path to driver CAB file)

Example:

```powershell
.\DismMakePE.ps1 -WorkingDirectory "C:\WinPE_amd64" -CabPath "C:\Drivers\VendorPack.cab"
```

## Prerequisites

- Windows with administrative PowerShell session
- Windows ADK + WinPE add-on installed
- DISM PowerShell modules/cmdlets available
- Valid WinPE workspace with `boot.wim` present
- Driver CAB that expands to at least one `.inf`

## Output And Logs

The script writes logs to the working directory:
- `Wim-Operations.log`
- `Drivers.log`
- `Packages.log`
- `Expand.log`
- `Workflow-Transcript-<timestamp>.log`

It also prints a step-by-step success/failure summary and compares extracted INF count vs added INF count.

## Optional Components Included By Default

The script currently targets WinPE optional components from this ADK location:
`C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Windows Preinstallation Environment\amd64\WinPE_OCs`

Current package set includes:
- WinPE-WMI
- WinPE-NetFx
- WinPE-Scripting
- WinPE-PowerShell
- WinPE-StorageWMI
- WinPE-DismCmdlets
- WinPE-FMAPI
- WinPE-HTA
- WinPE-GamingPeripherals
- WinPE-PPPoE
- WinPE-Dot3Svc
- WinPE-WinReCfg
- WinPE-SecureStartup
- WinPE-PlatformId
- WinPE-EnhancedStorage

(With matching `en-us` language cab entries where defined in the script.)

## Licensing Notes

- The code in this repository is licensed under the MIT License (see `LICENSE`).
- Microsoft WinPE, ADK components, and related binaries are not covered by this repository license.
- You are responsible for complying with Microsoft's licensing terms and any third-party driver redistribution terms.

## Safety Notes

- Run only in a disposable/test WinPE workspace first.
- Keep backups of original images before modifying production boot media.
- Use elevated PowerShell (`Run as Administrator`) as required by DISM operations.
