# Scan.ps1
# Knows where Windows and common apps keep space, and measures it once.

function Format-SwSize {
    param([int64]$Bytes)
    if ($Bytes -ge 1GB) { return ('{0:0.0} GB' -f ($Bytes / 1GB)).Replace(',', '.') }
    if ($Bytes -ge 1MB) { return ('{0:0} MB' -f ($Bytes / 1MB)) }
    if ($Bytes -ge 1KB) { return ('{0:0} KB' -f ($Bytes / 1KB)) }
    return ('{0} bytes' -f $Bytes)
}

# Caches that apps rebuild by themselves. Root is a property of Get-SwPaths;
# a * in a path matches every sub-folder (browser profiles).
$script:SwAppCaches = @(
    @{ Name = 'Google Chrome'; Root = 'LocalAppData'; Paths = @('Google\Chrome\User Data\*\Cache', 'Google\Chrome\User Data\*\Code Cache', 'Google\Chrome\User Data\*\GPUCache'); Process = 'chrome'; Suggested = $true }
    @{ Name = 'Microsoft Edge'; Root = 'LocalAppData'; Paths = @('Microsoft\Edge\User Data\*\Cache', 'Microsoft\Edge\User Data\*\Code Cache', 'Microsoft\Edge\User Data\*\GPUCache'); Process = 'msedge'; Suggested = $true }
    @{ Name = 'Brave'; Root = 'LocalAppData'; Paths = @('BraveSoftware\Brave-Browser\User Data\*\Cache', 'BraveSoftware\Brave-Browser\User Data\*\Code Cache'); Process = 'brave'; Suggested = $true }
    @{ Name = 'Firefox'; Root = 'LocalAppData'; Paths = @('Mozilla\Firefox\Profiles\*\cache2'); Process = 'firefox'; Suggested = $true }
    @{ Name = 'Discord'; Root = 'AppData'; Paths = @('discord\Cache', 'discord\Code Cache', 'discord\GPUCache'); Process = 'discord'; Suggested = $true }
    @{ Name = 'Spotify'; Root = 'LocalAppData'; Paths = @('Spotify\Storage', 'Spotify\Data'); Process = 'spotify'; Suggested = $true }
    @{ Name = 'Slack'; Root = 'AppData'; Paths = @('Slack\Cache', 'Slack\Code Cache', 'Slack\Service Worker\CacheStorage'); Process = 'slack'; Suggested = $true }
    @{ Name = 'Microsoft Teams (classic)'; Root = 'AppData'; Paths = @('Microsoft\Teams\Cache', 'Microsoft\Teams\Service Worker\CacheStorage', 'Microsoft\Teams\Code Cache'); Process = 'teams'; Suggested = $true }
    @{ Name = 'Visual Studio Code'; Root = 'AppData'; Paths = @('Code\Cache', 'Code\CachedData', 'Code\Code Cache'); Process = 'code'; Suggested = $true }
    @{ Name = 'NVIDIA shader cache'; Root = 'LocalAppData'; Paths = @('NVIDIA\DXCache', 'NVIDIA\GLCache', '..\LocalLow\NVIDIA\PerDriverVersion\DXCache'); Process = ''; Suggested = $true }
    @{ Name = 'AMD shader cache'; Root = 'LocalAppData'; Paths = @('AMD\DxCache', 'AMD\GLCache', 'AMD\DxcCache', 'AMD\VkCache'); Process = ''; Suggested = $true }
    @{ Name = 'DirectX shader cache'; Root = 'LocalAppData'; Paths = @('D3DSCache'); Process = ''; Suggested = $true }
    @{ Name = 'npm package cache'; Root = 'LocalAppData'; Paths = @('npm-cache'); Process = ''; Suggested = $true }
    @{ Name = 'pip package cache'; Root = 'LocalAppData'; Paths = @('pip\Cache'); Process = ''; Suggested = $true }
    @{ Name = 'Yarn package cache'; Root = 'LocalAppData'; Paths = @('Yarn\Cache'); Process = ''; Suggested = $true }
    @{ Name = 'NuGet packages (re-downloaded on next build)'; Root = 'UserProfile'; Paths = @('.nuget\packages'); Process = ''; Suggested = $false }
    @{ Name = 'Gradle caches (re-downloaded on next build)'; Root = 'UserProfile'; Paths = @('.gradle\caches'); Process = 'java'; Suggested = $false }
)

function Resolve-SwCachePaths {
    # Expands one "*" segment into the existing sub-folders.
    param([Parameter(Mandatory)][string]$Base, [Parameter(Mandatory)][string]$Relative)
    $parts = $Relative -split '\\'
    $current = @($Base)
    foreach ($p in $parts) {
        $next = @()
        foreach ($c in $current) {
            if ($p -eq '*') { $next += @(Get-SwChildFolders -Path $c) }
            elseif ($p -eq '..') { $next += (Split-Path -Parent $c) }
            else { $next += (Join-Path $c $p) }
        }
        $current = $next
    }
    return @($current | Where-Object { Test-SwFolder -Path $_ })
}

function Get-SwAppCacheFacts {
    param([Parameter(Mandatory)]$Paths)
    $out = @()
    foreach ($spec in $script:SwAppCaches) {
        $base = $Paths.($spec.Root)
        if (-not $base) { continue }
        $folders = @()
        foreach ($rel in $spec.Paths) { $folders += @(Resolve-SwCachePaths -Base $base -Relative $rel) }
        if ($folders.Count -eq 0) { continue }
        $size = [int64]0
        foreach ($f in $folders) { $size += (Measure-SwFolder -Path $f).Size }
        $out += [pscustomobject]@{ Name = $spec.Name; Folders = $folders; Size = $size; Process = $spec.Process; Suggested = [bool]$spec.Suggested }
    }
    return @($out | Sort-Object Size -Descending)
}

function Get-SwFacts {
    # Measures everything once. Each part fails soft.
    $f = [ordered]@{}
    $p = Get-SwPaths
    $f.Paths = $p
    $f.Now = Get-SwNow
    $f.IsAdmin = $false
    try { $f.IsAdmin = [bool](Test-SwAdmin) } catch { }
    $f.Drive = $null
    try { $f.Drive = Get-SwDrive -Drive $p.SystemDrive } catch { }
    $root = $p.SystemDrive
    if ($root -match '^[A-Za-z]:$') { $root += '\' }
    $f.HiberFile = Get-SwFileInfo -Path (Join-Path $root 'hiberfil.sys')
    $f.PageFile = Get-SwFileInfo -Path (Join-Path $root 'pagefile.sys')
    $f.SwapFile = Get-SwFileInfo -Path (Join-Path $root 'swapfile.sys')
    $f.HasBattery = $false
    try { $f.HasBattery = [bool](Test-SwHasBattery) } catch { }
    $f.MemoryBytes = [int64]0
    try { $f.MemoryBytes = Get-SwMemoryBytes } catch { }
    $f.HiberType = Get-SwRegValue -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HiberFileType'
    $f.WindowsOld = $null
    $old = Join-Path $root 'Windows.old'
    if (Test-SwFolder -Path $old) {
        $f.WindowsOld = [pscustomobject]@{ Path = $old; Size = (Measure-SwFolder -Path $old -TimeoutSeconds 120).Size; Created = (Get-SwFolderTime -Path $old) }
    }
    $f.UpdateCache = Measure-SwFolder -Path (Join-Path $p.Windows 'SoftwareDistribution\Download')
    $f.DeliveryCache = Measure-SwFolder -Path (Join-Path $p.Windows 'ServiceProfiles\NetworkService\AppData\Local\Microsoft\Windows\DeliveryOptimization\Cache')
    $f.UserTemp = Measure-SwFolder -Path $p.Temp -OlderThanDays 2
    $f.WindowsTemp = Measure-SwFolder -Path (Join-Path $p.Windows 'Temp') -OlderThanDays 2
    $f.RecycleBin = [int64]0
    try { $f.RecycleBin = Get-SwRecycleBinSize -Drive $p.SystemDrive } catch { }
    $f.AppCaches = @(Get-SwAppCacheFacts -Paths $p)
    $f.MemoryDump = Get-SwFileInfo -Path (Join-Path $p.Windows 'MEMORY.DMP')
    $f.LiveKernelReports = Measure-SwFolder -Path (Join-Path $p.Windows 'LiveKernelReports')
    $f.Shadow = $null
    try { $f.Shadow = Get-SwShadowStorage -Drive $p.SystemDrive } catch { }
    $f.OldDownloads = @(Get-SwBigFiles -Path $p.Downloads -Count 15 -MinSize 100MB | Where-Object { $_.Time -lt $f.Now.AddDays(-30) })
    $f.VirtualDisks = @()
    foreach ($place in @((Join-Path $p.LocalAppData 'Packages'), (Join-Path $p.LocalAppData 'Docker'), (Join-Path $p.LocalAppData 'wsl'))) {
        $f.VirtualDisks += @(Find-SwFiles -Path $place -Filter '*.vhdx' | Where-Object { $_.Size -ge 1GB })
    }
    $f.TopFolders = @()
    foreach ($dir in @(Get-SwChildFolders -Path $p.UserProfile)) {
        $m = Measure-SwFolder -Path $dir -TimeoutSeconds 30
        if ($m.Size -ge 1GB) { $f.TopFolders += $m }
    }
    $f.TopFolders = @($f.TopFolders | Sort-Object Size -Descending)
    return [pscustomobject]$f
}
