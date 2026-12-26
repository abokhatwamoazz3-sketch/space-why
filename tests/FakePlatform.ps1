# FakePlatform.ps1
# space-why's file functions are plain .NET, so the tests run them for real on
# a made-up drive built in a temp folder (tests/Profiles.ps1). Only the
# Windows-only parts (powercfg, registry, CIM, services, Disk Cleanup, DISM,
# vssadmin, the Recycle Bin) are faked here.

function Reset-SwFake {
    param([Parameter(Mandatory)][string]$Root, [hashtable]$Options = @{})
    $script:Fake = @{
        Root = $Root
        Admin = $true
        Calls = New-Object System.Collections.ArrayList
        HiberType = 2
        Memory = [int64]16GB
        RecycleBin = [int64]0
        Running = @()
        Shadow = $null
        WindowsOldCreated = (Get-Date).AddDays(-40)
        DriveSize = [int64]256GB
        HasBattery = $false
    }
    foreach ($k in $Options.Keys) { $script:Fake[$k] = $Options[$k] }
}

function Test-SwAdmin { return [bool]$script:Fake.Admin }

function Get-SwPaths {
    $r = $script:Fake.Root
    $u = Join-Path $r 'Users/example'
    return [pscustomobject]@{
        SystemDrive = (Join-Path $r 'C')
        Windows = (Join-Path $r 'C/Windows')
        UserProfile = $u
        LocalAppData = (Join-Path $u 'AppData/Local')
        AppData = (Join-Path $u 'AppData/Roaming')
        Temp = (Join-Path $u 'AppData/Local/Temp')
        ProgramData = (Join-Path $r 'C/ProgramData')
        Downloads = (Join-Path $u 'Downloads')
    }
}

function Get-SwDrive {
    param([string]$Drive)
    $used = (Measure-SwFolder -Path $script:Fake.Root).Size + $script:Fake.RecycleBin
    return [pscustomobject]@{ Name = 'C:\'; Size = $script:Fake.DriveSize; Free = $script:Fake.DriveSize - $used }
}

function Test-SwHasBattery { return [bool]$script:Fake.HasBattery }
function Get-SwMemoryBytes { return $script:Fake.Memory }
function Get-SwFolderTime { param([string]$Path); return $script:Fake.WindowsOldCreated }

function Get-SwRegValue {
    param([string]$Path, [string]$Name)
    if ($Name -eq 'HiberFileType' -and $null -ne $script:Fake.HiberType) { return [pscustomobject]@{ Exists = $true; Value = $script:Fake.HiberType } }
    return [pscustomobject]@{ Exists = $false; Value = $null }
}

function Invoke-SwPowercfg {
    param([string[]]$Arguments)
    [void]$script:Fake.Calls.Add('powercfg ' + ($Arguments -join ' '))
    if ($Arguments[0] -eq '/hibernate' -and $Arguments[1] -eq '/type') {
        $hib = Join-Path (Get-SwPaths).SystemDrive 'hiberfil.sys'
        $fs = [IO.File]::Open($hib, 'Open')
        try {
            if ($Arguments[2] -eq 'reduced') { $fs.SetLength([int64]($script:Fake.Memory * 0.2)); $script:Fake.HiberType = 1 }
            else { $fs.SetLength([int64]($script:Fake.Memory * 0.4)); $script:Fake.HiberType = 2 }
        } finally { $fs.Close() }
    }
}

function Get-SwRecycleBinSize { param([string]$Drive); return $script:Fake.RecycleBin }
function Clear-SwRecycleBin { param([string]$Drive); [void]$script:Fake.Calls.Add('empty recycle bin'); $script:Fake.RecycleBin = 0 }
function Clear-SwDeliveryOptimization {
    [void]$script:Fake.Calls.Add('clear delivery optimization')
    [void](Remove-SwFolderContents -Path (Join-Path (Get-SwPaths).Windows 'ServiceProfiles/NetworkService/AppData/Local/Microsoft/Windows/DeliveryOptimization/Cache'))
}
function Invoke-SwComponentCleanup { [void]$script:Fake.Calls.Add('dism component cleanup'); return 0 }
function Invoke-SwRemovePreviousWindows {
    [void]$script:Fake.Calls.Add('cleanmgr previous installations')
    [IO.Directory]::Delete((Join-Path (Get-SwPaths).SystemDrive 'Windows.old'), $true)
}
function Get-SwShadowStorage { param([string]$Drive); return $script:Fake.Shadow }
function Set-SwShadowStorageMax {
    param([string]$Drive, [int64]$Bytes)
    [void]$script:Fake.Calls.Add("shadow max $Bytes")
    $s = $script:Fake.Shadow
    $script:Fake.Shadow = [pscustomobject]@{ Used = [math]::Min($s.Used, $Bytes); Max = $Bytes; Allocated = $s.Allocated }
}
function Stop-SwService { param([string]$Name); [void]$script:Fake.Calls.Add("stop $Name") }
function Start-SwService { param([string]$Name); [void]$script:Fake.Calls.Add("start $Name") }
function Get-SwRunningProcesses { return @($script:Fake.Running) }
