# Platform.ps1
# Every call that touches the real machine goes through a function in this file.
# Tests replace these functions with fakes (tests/FakePlatform.ps1).
# Keep this file ASCII only: Windows PowerShell 5.1 reads scripts as ANSI.

function Test-SwAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-SwNow { return (Get-Date) }

function Get-SwPaths {
    # The folders this tool knows about, for the current user and this Windows.
    $sys = $env:SystemDrive
    if (-not $sys) { $sys = 'C:' }
    return [pscustomobject]@{
        SystemDrive  = $sys
        Windows      = $env:SystemRoot
        UserProfile  = $env:USERPROFILE
        LocalAppData = $env:LOCALAPPDATA
        AppData      = $env:APPDATA
        Temp         = [IO.Path]::GetTempPath().TrimEnd('\')
        ProgramData  = $env:ProgramData
        Downloads    = (Join-Path $env:USERPROFILE 'Downloads')
    }
}

function Get-SwDrive {
    param([Parameter(Mandatory)][string]$Drive)
    $d = New-Object IO.DriveInfo ($Drive.TrimEnd('\') + '\')
    return [pscustomobject]@{ Name = $d.Name; Size = [int64]$d.TotalSize; Free = [int64]$d.AvailableFreeSpace }
}

function Get-SwFileInfo {
    # Size and date of one file, including hidden system files like hiberfil.sys.
    param([Parameter(Mandatory)][string]$Path)
    try {
        $f = New-Object IO.FileInfo $Path
        if (-not $f.Exists) { return $null }
        return [pscustomobject]@{ Path = $Path; Size = [int64]$f.Length; Time = $f.LastWriteTime }
    } catch { return $null }
}

function Test-SwFolder { param([Parameter(Mandatory)][string]$Path); return [IO.Directory]::Exists($Path) }

function Get-SwFolderTime {
    param([Parameter(Mandatory)][string]$Path)
    try { return [IO.Directory]::GetCreationTime($Path) } catch { return $null }
}

function Measure-SwFolder {
    # Total size of a folder. Skips junctions and links (so nothing is counted
    # twice or followed in a loop) and folders it may not read.
    param([Parameter(Mandatory)][string]$Path, [int]$OlderThanDays = 0, [int]$TimeoutSeconds = 60)
    $result = [pscustomobject]@{ Path = $Path; Size = [int64]0; Files = 0; Complete = $true }
    if (-not [IO.Directory]::Exists($Path)) { return $result }
    $cutoff = [datetime]::MaxValue
    if ($OlderThanDays -gt 0) { $cutoff = (Get-Date).AddDays(-$OlderThanDays) }
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $stack = New-Object System.Collections.Stack
    $stack.Push((New-Object IO.DirectoryInfo $Path))
    while ($stack.Count -gt 0) {
        if ($watch.Elapsed.TotalSeconds -gt $TimeoutSeconds) { $result.Complete = $false; break }
        $dir = $stack.Pop()
        try { $entries = $dir.GetFileSystemInfos() } catch { $result.Complete = $false; continue }
        foreach ($e in $entries) {
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($e -is [IO.DirectoryInfo]) { $stack.Push($e) }
            elseif ($e.LastWriteTime -lt $cutoff) { $result.Size += $e.Length; $result.Files++ }
        }
    }
    return $result
}

function Get-SwChildFolders {
    param([Parameter(Mandatory)][string]$Path)
    if (-not [IO.Directory]::Exists($Path)) { return @() }
    $out = @()
    try {
        foreach ($d in (New-Object IO.DirectoryInfo $Path).GetDirectories()) {
            if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $out += $d.FullName
        }
    } catch { }
    return $out
}

function Get-SwBigFiles {
    # The biggest files directly in a folder and below it.
    param([Parameter(Mandatory)][string]$Path, [int]$Count = 10, [int64]$MinSize = 100MB)
    $list = New-Object System.Collections.ArrayList
    if (-not [IO.Directory]::Exists($Path)) { return @() }
    $stack = New-Object System.Collections.Stack
    $stack.Push((New-Object IO.DirectoryInfo $Path))
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        try { $entries = $dir.GetFileSystemInfos() } catch { continue }
        foreach ($e in $entries) {
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($e -is [IO.DirectoryInfo]) { $stack.Push($e) }
            elseif ($e.Length -ge $MinSize) { [void]$list.Add([pscustomobject]@{ Path = $e.FullName; Size = [int64]$e.Length; Time = $e.LastWriteTime }) }
        }
    }
    return @($list | Sort-Object Size -Descending | Select-Object -First $Count)
}

function Find-SwFiles {
    # Files matching a wildcard under a folder (used for WSL and Docker disks).
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Filter, [int]$Depth = 4)
    $out = @()
    if (-not [IO.Directory]::Exists($Path)) { return $out }
    foreach ($f in @(Get-ChildItem -LiteralPath $Path -Filter $Filter -Recurse -Depth $Depth -File -Force -ErrorAction SilentlyContinue)) {
        $out += [pscustomobject]@{ Path = $f.FullName; Size = [int64]$f.Length; Time = $f.LastWriteTime }
    }
    return $out
}

function Remove-SwFolderContents {
    # Deletes the files inside a folder (and empty sub-folders), keeping the
    # folder itself. Files in use are skipped. Returns the bytes freed.
    param([Parameter(Mandatory)][string]$Path, [int]$OlderThanDays = 0)
    if (-not [IO.Directory]::Exists($Path)) { return [int64]0 }
    $cutoff = [datetime]::MaxValue
    if ($OlderThanDays -gt 0) { $cutoff = (Get-Date).AddDays(-$OlderThanDays) }
    $freed = [int64]0
    $dirs = New-Object System.Collections.ArrayList
    $stack = New-Object System.Collections.Stack
    $stack.Push((New-Object IO.DirectoryInfo $Path))
    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        try { $entries = $dir.GetFileSystemInfos() } catch { continue }
        foreach ($e in $entries) {
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            if ($e -is [IO.DirectoryInfo]) { $stack.Push($e); [void]$dirs.Add($e.FullName); continue }
            if ($e.LastWriteTime -ge $cutoff) { continue }
            try {
                $len = $e.Length
                if ($e.Attributes -band [IO.FileAttributes]::ReadOnly) { $e.Attributes = [IO.FileAttributes]::Normal }
                $e.Delete()
                $freed += $len
            } catch { }
        }
    }
    # Remove now-empty folders, deepest first.
    foreach ($d in @($dirs | Sort-Object Length -Descending)) {
        try { if (@([IO.Directory]::GetFileSystemEntries($d)).Count -eq 0) { [IO.Directory]::Delete($d) } } catch { }
    }
    return $freed
}

function Remove-SwFile {
    param([Parameter(Mandatory)][string]$Path)
    $f = New-Object IO.FileInfo $Path
    if (-not $f.Exists) { return [int64]0 }
    $len = $f.Length
    $f.Delete()
    return [int64]$len
}

function Get-SwMemoryBytes {
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
    if ($cs) { return [int64]$cs.TotalPhysicalMemory }
    return [int64]0
}

function Test-SwHasBattery {
    return (@(Get-CimInstance -ClassName Win32_Battery -ErrorAction SilentlyContinue).Count -gt 0)
}

function Get-SwRunningProcesses {
    return @(Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $_.ProcessName.ToLower() } | Select-Object -Unique)
}

function Stop-SwService { param([Parameter(Mandatory)][string]$Name); Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue }
function Start-SwService { param([Parameter(Mandatory)][string]$Name); Start-Service -Name $Name -ErrorAction SilentlyContinue }

# ---------- Hibernation ----------

function Get-SwRegValue {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Name)
    $result = [pscustomobject]@{ Exists = $false; Value = $null }
    if (-not (Test-Path -LiteralPath $Path)) { return $result }
    $key = Get-Item -LiteralPath $Path
    if ($key.GetValueNames() -notcontains $Name) { return $result }
    $result.Exists = $true
    $result.Value = $key.GetValue($Name)
    return $result
}

function Invoke-SwPowercfg {
    param([Parameter(Mandatory)][string[]]$Arguments)
    $out = & powercfg.exe @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw ("powercfg {0} failed: {1}" -f ($Arguments -join ' '), ($out -join ' ')) }
}

# ---------- Windows clean-up tools ----------

function Get-SwRecycleBinSize {
    param([Parameter(Mandatory)][string]$Drive)
    return (Measure-SwFolder -Path (Join-Path ($Drive.TrimEnd('\') + '\') '$Recycle.Bin')).Size
}

function Clear-SwRecycleBin { param([Parameter(Mandatory)][string]$Drive); Clear-RecycleBin -DriveLetter $Drive.TrimEnd(':\') -Force -ErrorAction SilentlyContinue }

function Clear-SwDeliveryOptimization {
    if (Get-Command Delete-DeliveryOptimizationCache -ErrorAction SilentlyContinue) { Delete-DeliveryOptimizationCache -Force -ErrorAction SilentlyContinue }
}

function Invoke-SwComponentCleanup {
    & dism.exe /Online /Cleanup-Image /StartComponentCleanup
    return $LASTEXITCODE
}

function Invoke-SwRemovePreviousWindows {
    # Uses Disk Cleanup's own "Previous Windows installation(s)" handler: the
    # supported way to remove Windows.old (it holds files plain delete cannot remove).
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VolumeCaches\Previous Installations'
    if (-not (Test-Path -LiteralPath $key)) { throw 'Disk Cleanup on this PC has no "Previous Windows installation(s)" option.' }
    New-ItemProperty -LiteralPath $key -Name 'StateFlags0099' -Value 2 -PropertyType DWord -Force | Out-Null
    try { Start-Process -FilePath 'cleanmgr.exe' -ArgumentList '/sagerun:99' -Wait }
    finally { Remove-ItemProperty -LiteralPath $key -Name 'StateFlags0099' -ErrorAction SilentlyContinue }
}

function Get-SwShadowStorage {
    # Space used and allowed for restore points on the system drive (locale-free, via CIM).
    param([Parameter(Mandatory)][string]$Drive)
    $vol = Get-CimInstance -ClassName Win32_Volume -Filter ("DriveLetter='{0}'" -f $Drive.TrimEnd('\')) -ErrorAction SilentlyContinue
    if (-not $vol) { return $null }
    foreach ($s in @(Get-CimInstance -ClassName Win32_ShadowStorage -ErrorAction SilentlyContinue)) {
        if ([string]$s.Volume -match [regex]::Escape($vol.DeviceID)) {
            return [pscustomobject]@{ Used = [int64]$s.UsedSpace; Max = [int64]$s.MaxSpace; Allocated = [int64]$s.AllocatedSpace }
        }
    }
    return $null
}

function Set-SwShadowStorageMax {
    param([Parameter(Mandatory)][string]$Drive, [Parameter(Mandatory)][int64]$Bytes)
    $d = $Drive.TrimEnd('\')
    $out = & vssadmin.exe resize shadowstorage ("/for={0}" -f $d) ("/on={0}" -f $d) ("/maxsize={0}B" -f $Bytes) 2>&1
    if ($LASTEXITCODE -ne 0) { throw ("vssadmin could not change the restore point space: {0}" -f ($out -join ' ')) }
}

function Get-SwDataDir {
    if ($script:SwDataDir) { return $script:SwDataDir }
    $base = $env:LOCALAPPDATA
    if (-not $base) { $base = [IO.Path]::GetTempPath() }
    return (Join-Path $base 'SpaceWhy')
}
