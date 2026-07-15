#Requires -RunAsAdministrator

[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$WorkingDirectory,

    [Parameter(Mandatory)]
    [string]$CabPath
)

#
# Optional Packages
# https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe-add-packages--optional-components-reference
#

$PackageLanguagePath = 'en-us'

$PackageRoot = 'C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Windows Preinstallation Environment\amd64\WinPE_OCs'

$PackageList = @(
    'WinPE-WMI',
    "$PackageLanguagePath\WinPE-WMI_$PackageLanguagePath",
    'WinPE-NetFx',
    "$PackageLanguagePath\WinPE-NetFx_$PackageLanguagePath",
    'WinPE-Scripting',
    "$PackageLanguagePath\WinPE-Scripting_$PackageLanguagePath",
    'WinPE-PowerShell',
    "$PackageLanguagePath\WinPE-PowerShell_$PackageLanguagePath",
    'WinPE-StorageWMI',
    "$PackageLanguagePath\WinPE-StorageWMI_$PackageLanguagePath",
    'WinPE-DismCmdlets',
    "$PackageLanguagePath\WinPE-DismCmdlets_$PackageLanguagePath",
    'WinPE-FMAPI',
    'WinPE-HTA',
    "$PackageLanguagePath\WinPE-HTA_$PackageLanguagePath",
    'WinPE-GamingPeripherals',
    'WinPE-PPPoE',
    "$PackageLanguagePath\WinPE-PPPoE_$PackageLanguagePath",
    'WinPE-Dot3Svc',
    "$PackageLanguagePath\WinPE-Dot3Svc_$PackageLanguagePath",
    'WinPE-WinReCfg',
    "$PackageLanguagePath\WinPE-WinReCfg_$PackageLanguagePath",
    'WinPE-SecureStartup',
    "$PackageLanguagePath\WinPE-SecureStartup_$PackageLanguagePath",
    'WinPE-PlatformId',
    'WinPE-EnhancedStorage',
    "$PackageLanguagePath\WinPE-EnhancedStorage_$PackageLanguagePath"
)

# Script-scoped paths initialized by Initialize-WinPEContext
$script:MountPath = $null
$script:DriverPath = $null
$script:WimLogPath = $null
$script:DriverLogPath = $null
$script:PackageLogPath = $null
$script:TranscriptLogPath = $null


function Initialize-WinPEContext {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$WorkingDirectory
    )

    $script:MountPath = Join-Path $WorkingDirectory 'mount'
    $script:DriverPath = Join-Path $WorkingDirectory 'Drivers'

    $script:WimLogPath = Join-Path $WorkingDirectory 'Wim-Operations.log'
    $script:DriverLogPath = Join-Path $WorkingDirectory 'Drivers.log'
    $script:PackageLogPath = Join-Path $WorkingDirectory 'Packages.log'
    $Timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:TranscriptLogPath = Join-Path $WorkingDirectory ("Workflow-Transcript-$Timestamp.log")
}


function Test-WinPEPreflight {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$WorkingDirectory,

        [Parameter(Mandatory)]
        [string]$CabPath,

        [Parameter(Mandatory)]
        [string]$PackageRoot
    )

    $BootWimPath = Join-Path $WorkingDirectory 'media\sources\boot.wim'
    $MissingItems = @()

    if (-not (Test-Path -Path $WorkingDirectory -PathType Container)) {
        $MissingItems += "Working directory missing: $WorkingDirectory"
    }

    if (-not (Test-Path -Path $BootWimPath -PathType Leaf)) {
        $MissingItems += "boot.wim missing: $BootWimPath"
    }

    if (-not (Test-Path -Path $CabPath -PathType Leaf)) {
        $MissingItems += "CAB file missing: $CabPath"
    }

    if (-not (Test-Path -Path $PackageRoot -PathType Container)) {
        $MissingItems += "Package root missing: $PackageRoot"
    }

    if ($MissingItems.Count -gt 0) {
        throw ("Preflight failed:`n - " + ($MissingItems -join "`n - "))
    }

    Write-Host 'Preflight checks passed.' -ForegroundColor Green
}


function Get-InfFiles {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    return @(
        Get-ChildItem -Path $Path -Recurse -Filter *.inf -ErrorAction SilentlyContinue
    )
}


function Write-StepResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Step,

        [Parameter(Mandatory)]
        [bool]$Success
    )

    if ($Success) {
        Write-Host "$Step = Success" -ForegroundColor Green
    }
    else {
        Write-Host "$Step = Failed" -ForegroundColor Red
    }
}


function Write-InfComparison {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [int]$CabInfCount,

        [Parameter(Mandatory)]
        [int]$AddedInfCount
    )

    if ($CabInfCount -eq $AddedInfCount) {
        Write-Host "Cab INFs: $CabInfCount = Added INFs: $AddedInfCount" -ForegroundColor Green
        return
    }

    if ($CabInfCount -gt $AddedInfCount) {
        Write-Host "Cab INFs: $CabInfCount > Added INFs: $AddedInfCount" -ForegroundColor Red
        return
    }

    Write-Host "Cab INFs: $CabInfCount < Added INFs: $AddedInfCount" -ForegroundColor Magenta
}


function Mount-PEWim {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$WorkingDirectory,

        [int]$Index = 1
    )

    $MountParams = @{
        CheckIntegrity = $true
        ImagePath      = Join-Path $WorkingDirectory 'media\sources\boot.wim'
        Index          = $Index
        Path           = $script:MountPath
        LogPath        = $script:WimLogPath
        ErrorAction    = 'Stop'
    }

    try {
        $MountResult = Mount-WindowsImage @MountParams

        Write-Host "Mounted $($MountParams.ImagePath) to $($MountParams.Path) = Success" -ForegroundColor Green

        return [pscustomobject]@{
            Success   = $true
            ImagePath = $MountParams.ImagePath
            MountPath = $MountParams.Path
            LogPath   = $MountParams.LogPath
            Result    = $MountResult
        }
    }
    catch {
        Write-Host "Mounted $($MountParams.ImagePath) to $($MountParams.Path) = Fail" -ForegroundColor Red

        return [pscustomobject]@{
            Success   = $false
            ImagePath = $MountParams.ImagePath
            MountPath = $MountParams.Path
            LogPath   = $MountParams.LogPath
            Exception = $_.Exception.Message
        }
    }
}


function Unmount-Wim {
    [CmdletBinding()]
    param(
        [switch]$Cleanup,
        [switch]$Commit
    )

    if ($Cleanup -and $Commit) {
        throw 'Specify only one mode: -Cleanup or -Commit.'
    }

    if (-not $Cleanup -and -not $Commit) {
        throw 'Specify a mode: -Cleanup or -Commit.'
    }

    $Mounts = @(Get-WindowsImage -Mounted)

    if ($Mounts.Count -eq 0) {
        Write-Host 'No mounted images found.' -ForegroundColor DarkGray
        return
    }

    try {
        foreach ($Mount in $Mounts) {
            $DismountParams = @{
                Path        = $Mount.Path
                LogPath     = $script:WimLogPath
                ErrorAction = 'Stop'
            }

            if ($Commit) {
                $DismountParams.Save = $true
                Write-Host 'Saving WIM and dismounting' -ForegroundColor Green
            }
            else {
                $DismountParams.Discard = $true
                Write-Host 'Clearing old mount points' -ForegroundColor Yellow
            }

            Dismount-WindowsImage @DismountParams
        }
    }
    catch {
        foreach ($Mount in $Mounts) {
            $FallbackDismountParams = @{
                Path        = $Mount.Path
                Discard     = $true
                LogPath     = $script:WimLogPath
                ErrorAction = 'Stop'
            }

            Dismount-WindowsImage @FallbackDismountParams
        }

        Clear-WindowsCorruptMountPoint
        Write-Host "DISM mount cache was corrupt; cleared mount points" -ForegroundColor DarkYellow

        throw
    }
}


function Expand-Cab {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$CabPath,

        [Parameter(Mandatory)]
        [string]$WorkingDirectory
    )

    $ExpandLogPath = Join-Path $WorkingDirectory 'Expand.log'

    $RemoveItemParams = @{
        Path        = $script:DriverPath
        Recurse     = $true
        Force       = $true
        ErrorAction = 'SilentlyContinue'
    }

    Remove-Item @RemoveItemParams

    $NewItemParams = @{
        Path     = $script:DriverPath
        ItemType = 'Directory'
        Force    = $true
    }

    New-Item @NewItemParams | Out-Null

    Write-Host "Expanding CAB path: $CabPath" -ForegroundColor Cyan

    expand.exe $CabPath -F:* $script:DriverPath *> $ExpandLogPath

    if ($LASTEXITCODE -ne 0) {
        return [pscustomobject]@{
            Success  = $false
            ExitCode = $LASTEXITCODE
            CabPath  = $CabPath
            Path     = $script:DriverPath
            LogPath  = $ExpandLogPath
            Message  = 'expand.exe failed'
        }
    }

    $InfFiles = Get-InfFiles -Path $script:DriverPath

    if ($InfFiles.Count -eq 0) {
        return [pscustomobject]@{
            Success       = $false
            ExitCode      = 2
            CabPath       = $CabPath
            Path          = $script:DriverPath
            LogPath       = $ExpandLogPath
            InfFilesFound = 0
            Message       = 'No INF files were found after extraction'
        }
    }

    return [pscustomobject]@{
        Success       = $true
        ExitCode      = 0
        CabPath       = $CabPath
        Path          = $script:DriverPath
        LogPath       = $ExpandLogPath
        InfFilesFound = $InfFiles.Count
        Message       = 'Expansion completed successfully'
    }
}


function Add-OfflineDrivers {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$DriverPath,

        [Parameter(Mandatory)]
        [string]$ImagePath,

        [Parameter(Mandatory)]
        [string]$WorkingDirectory
    )

    $AddDriversParams = @{
        Path             = $ImagePath
        Driver           = $DriverPath
        Recurse          = $true
        ScratchDirectory = $WorkingDirectory
        LogPath          = $script:DriverLogPath
        LogLevel         = 'Debug'
        ErrorAction      = 'Stop'
    }

    $InfFiles = Get-InfFiles -Path $DriverPath

    try {
        Write-Host 'Adding drivers...' -ForegroundColor Cyan

        $DismDrivers = @(Add-WindowsDriver @AddDriversParams)

        return [pscustomobject]@{
            Success       = $true
            ImagePath     = $ImagePath
            DriverPath    = $DriverPath
            LogPath       = $script:DriverLogPath
            InfFilesFound = $InfFiles.Count
            DriverCount   = $DismDrivers.Count
            Drivers       = $DismDrivers
        }
    }
    catch {
        return [pscustomobject]@{
            Success       = $false
            ImagePath     = $ImagePath
            DriverPath    = $DriverPath
            LogPath       = $script:DriverLogPath
            InfFilesFound = $InfFiles.Count
            DriverCount   = 0
            Drivers       = @()
            Exception     = $_.Exception.Message
        }
    }
}


function Add-WinPEPackages {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ImagePath,

        [Parameter(Mandatory)]
        [string[]]$PackageList,

        [Parameter(Mandatory)]
        [string]$PackageRoot
    )

    $AddedPackages = @()

    try {
        foreach ($Package in $PackageList) {
            $PackageFile = Join-Path $PackageRoot "$Package.cab"

            if (-not (Test-Path $PackageFile)) {
                Write-Host "Package missing: $PackageFile" -ForegroundColor Yellow
                continue
            }

            Write-Host "Adding package: $Package" -ForegroundColor Cyan

            $AddPackageParams = @{
                Path        = $ImagePath
                PackagePath = $PackageFile
                LogPath     = $script:PackageLogPath
                ErrorAction = 'Stop'
            }

            $null = Add-WindowsPackage @AddPackageParams
            $AddedPackages += $Package
        }

        Write-Host 'WinPE packages = Success' -ForegroundColor Green

        return [pscustomobject]@{
            Success      = $true
            ImagePath    = $ImagePath
            PackageCount = $AddedPackages.Count
            Packages     = $AddedPackages
            LogPath      = $script:PackageLogPath
        }
    }
    catch {
        Write-Host 'WinPE packages = Failed' -ForegroundColor Red

        return [pscustomobject]@{
            Success      = $false
            ImagePath    = $ImagePath
            PackageCount = $AddedPackages.Count
            Packages     = $AddedPackages
            LogPath      = $script:PackageLogPath
            Exception    = $_.Exception.Message
        }
    }
}


function Invoke-WinPEWorkflow {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$WorkingDirectory,

        [Parameter(Mandatory)]
        [string]$CabPath
    )

    Initialize-WinPEContext -WorkingDirectory $WorkingDirectory

    $TranscriptStarted = $false

    try {
        Test-WinPEPreflight -WorkingDirectory $WorkingDirectory -CabPath $CabPath -PackageRoot $PackageRoot

        Start-Transcript -Path $script:TranscriptLogPath -ErrorAction Stop | Out-Null
        $TranscriptStarted = $true

        # 0) Clear old mounts first.
        Unmount-Wim -Cleanup

        # 1) Mount boot.wim.
        $MountResult = Mount-PEWim -WorkingDirectory $WorkingDirectory
        if (-not $MountResult.Success) {
            throw "Mount failed: $($MountResult.Exception)"
        }

        # 2) Expand CAB to the working driver folder.
        $ExpandResult = Expand-Cab -CabPath $CabPath -WorkingDirectory $WorkingDirectory
        if (-not $ExpandResult.Success) {
            throw "CAB expansion failed: $($ExpandResult.Message)"
        }

        # 3) Add drivers.
        $DriverResult = Add-OfflineDrivers -DriverPath $ExpandResult.Path -ImagePath $MountResult.MountPath -WorkingDirectory $WorkingDirectory

        # 4) Add WinPE optional packages.
        $PackageResult = Add-WinPEPackages -ImagePath $MountResult.MountPath -PackageList $PackageList -PackageRoot $PackageRoot

        # Output summary.
        Write-StepResult -Step 'Mount-Wim' -Success $MountResult.Success
        Write-StepResult -Step 'Expand-Cab' -Success $ExpandResult.Success
        Write-StepResult -Step 'Add-OfflineDrivers' -Success $DriverResult.Success
        Write-StepResult -Step 'Add-WinPEPackages' -Success $PackageResult.Success
        Write-InfComparison -CabInfCount $ExpandResult.InfFilesFound -AddedInfCount $DriverResult.InfFilesFound

        Write-Host "Packages added: $($PackageResult.PackageCount)" -ForegroundColor Cyan

        # 5) Commit and dismount.
        Unmount-Wim -Commit

        return [pscustomobject]@{
            MountResult   = $MountResult
            ExpandResult  = $ExpandResult
            DriverResult  = $DriverResult
            PackageResult = $PackageResult
            Logs          = [pscustomobject]@{
                WimOperations = $script:WimLogPath
                Driver        = $script:DriverLogPath
                Package       = $script:PackageLogPath
                Transcript    = $script:TranscriptLogPath
            }
        }
    }
    finally {
        if ($TranscriptStarted) {
            Stop-Transcript | Out-Null
        }
    }
}


Invoke-WinPEWorkflow -WorkingDirectory $WorkingDirectory -CabPath $CabPath