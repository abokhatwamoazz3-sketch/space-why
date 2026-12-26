# Profiles.ps1
# Builds a made-up C: drive and user folder in a temp folder. Files are sparse
# (they report their size but use almost no real disk), so a "20 GB"
# Windows.old costs nothing.

function New-SwFile {
    param([string]$Path, [int64]$Size, [int]$AgeDays = 0)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $fs = [IO.File]::Create($Path)
    $fs.Close()
    # NTFS does not make files sparse by itself, so a 20 GB test file would
    # really take 20 GB. Mark it sparse first (Linux file systems already are).
    if ([IO.Path]::DirectorySeparatorChar -eq '\') { & fsutil.exe sparse setflag $Path | Out-Null }
    $fs = [IO.File]::Open($Path, 'Open', 'Write')
    try { $fs.SetLength($Size) } finally { $fs.Close() }
    if ($AgeDays -gt 0) { [IO.File]::SetLastWriteTime($Path, (Get-Date).AddDays(-$AgeDays)) }
}

function New-SwTree {
    param([Parameter(Mandatory)][string]$Name)
    $root = Join-Path ([IO.Path]::GetTempPath()) ('sw-tree-' + [guid]::NewGuid().ToString('N'))
    Reset-SwFake -Root $root
    $p = Get-SwPaths
    New-Item -ItemType Directory -Path $p.Windows -Force | Out-Null
    New-Item -ItemType Directory -Path $p.Downloads -Force | Out-Null
    switch ($Name) {
        'clean' {
            New-SwFile (Join-Path $p.SystemDrive 'pagefile.sys') 4GB
            New-SwFile (Join-Path $p.SystemDrive 'hiberfil.sys') ([int64](16GB * 0.2))
            $script:Fake.HiberType = 1
            New-SwFile (Join-Path $p.UserProfile 'Documents/thesis.docx') 2MB
        }
        'full-drive' {
            New-SwFile (Join-Path $p.SystemDrive 'pagefile.sys') 8GB
            New-SwFile (Join-Path $p.SystemDrive 'hiberfil.sys') ([int64](16GB * 0.4))
            New-SwFile (Join-Path $p.Windows 'SoftwareDistribution/Download/abc123/windows-update.cab') 1536MB
            New-SwFile (Join-Path $p.Windows 'Temp/old-installer.tmp') 300MB 10
            New-SwFile (Join-Path $p.Windows 'Temp/in-use-today.tmp') 10MB
            New-SwFile (Join-Path $p.Windows 'MEMORY.DMP') 3GB 20
            New-SwFile (Join-Path $p.Windows 'LiveKernelReports/WATCHDOG/watchdog.dmp') 500MB 20
            New-SwFile (Join-Path $p.Windows 'Minidump/121826-0001-01.dmp') 1MB 8
            New-SwFile (Join-Path $p.Windows 'ServiceProfiles/NetworkService/AppData/Local/Microsoft/Windows/DeliveryOptimization/Cache/piece1') 900MB 5
            New-SwFile (Join-Path $p.SystemDrive 'Windows.old/Windows/System32/old.dll') 20GB 60
            New-SwFile (Join-Path $p.Temp 'setup-leftovers/big.msi') 1200MB 30
            New-SwFile (Join-Path $p.Temp 'today.log') 1MB
            New-SwFile (Join-Path $p.LocalAppData 'Google/Chrome/User Data/Default/Cache/Cache_Data/data_1') 800MB
            New-SwFile (Join-Path $p.LocalAppData 'Google/Chrome/User Data/Profile 1/Cache/Cache_Data/data_1') 400MB
            New-SwFile (Join-Path $p.LocalAppData 'Google/Chrome/User Data/Default/Code Cache/js/index') 100MB
            New-SwFile (Join-Path $p.LocalAppData 'Google/Chrome/User Data/Default/Bookmarks') 1MB
            New-SwFile (Join-Path $p.AppData 'discord/Cache/Cache_Data/f_000001') 500MB
            New-SwFile (Join-Path $p.LocalAppData 'NVIDIA/DXCache/shader.bin') 300MB
            New-SwFile (Join-Path $p.UserProfile '.nuget/packages/example.lib/1.0.0/lib.dll') 2GB
            New-SwFile (Join-Path $p.Downloads 'linux-distro.iso') 4GB 90
            New-SwFile (Join-Path $p.Downloads 'old-game-setup.exe') 700MB 200
            New-SwFile (Join-Path $p.Downloads 'yesterday.zip') 200MB 1
            New-SwFile (Join-Path $p.LocalAppData 'Packages/ExampleLinux.Distro_abc/LocalState/ext4.vhdx') 12GB 3
            New-SwFile (Join-Path $p.UserProfile 'Videos/holiday.mp4') 6GB 100
            $script:Fake.RecycleBin = [int64]2GB
            $script:Fake.Shadow = [pscustomobject]@{ Used = [int64]30GB; Max = [int64]40GB; Allocated = [int64]31GB }
        }
        default { throw "Unknown tree $Name" }
    }
    return $root
}

function Remove-SwTree { param([string]$Root); if ($Root -and (Test-Path -LiteralPath $Root)) { Remove-Item -LiteralPath $Root -Recurse -Force } }
