# Runs the real file code against a made-up drive in a temp folder.

function Use-SwTree {
    param([string]$Name)
    $script:CurrentTree = New-SwTree -Name $Name
    return (Get-SwFacts)
}
function Get-SwTestResult { param($Facts, [string]$Id); return @(Invoke-SwChecks -Facts $Facts -Only @($Id))[0].Result }
function Get-SwFreeNow { return (Get-SwDrive -Drive 'C:').Free }

It 'every check is complete and has a unique id' {
    Assert-True (@(Get-SwChecks).Count -ge 12)
    foreach ($c in Get-SwChecks) { Assert-True ($c.Why.Length -gt 40) "$($c.Id) needs a real Why" }
}

It 'measures folders, skips young files when asked, and formats sizes' {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('sw-m-' + [guid]::NewGuid().ToString('N'))
    try {
        New-SwFile (Join-Path $root 'a/old.bin') 3MB 10
        New-SwFile (Join-Path $root 'a/b/new.bin') 1MB
        Assert-Equal (4MB) (Measure-SwFolder -Path $root).Size
        Assert-Equal (3MB) (Measure-SwFolder -Path $root -OlderThanDays 2).Size
        Assert-Equal 0 (Measure-SwFolder -Path (Join-Path $root 'missing')).Size
        Assert-Equal '1.5 GB' (Format-SwSize 1536MB)
        Assert-Equal '300 MB' (Format-SwSize 300MB)
    } finally { Remove-SwTree $root }
}

It 'deleting folder contents keeps the folder and young files' {
    $root = Join-Path ([IO.Path]::GetTempPath()) ('sw-d-' + [guid]::NewGuid().ToString('N'))
    try {
        New-SwFile (Join-Path $root 'x/old.bin') 5MB 10
        New-SwFile (Join-Path $root 'new.bin') 1MB
        $freed = Remove-SwFolderContents -Path $root -OlderThanDays 2
        Assert-Equal (5MB) $freed
        Assert-True (Test-Path -LiteralPath (Join-Path $root 'new.bin'))
        Assert-True (-not (Test-Path -LiteralPath (Join-Path $root 'x'))) 'Empty sub-folder should go'
        Assert-True (Test-Path -LiteralPath $root)
    } finally { Remove-SwTree $root }
}

It 'a tidy drive has nothing recommended' {
    $f = Use-SwTree 'clean'
    try {
        $bad = @(Invoke-SwChecks -Facts $f | Where-Object { 'Problem', 'Recommended', 'Error' -contains $_.Result.Status })
        Assert-Equal 0 $bad.Count (($bad | ForEach-Object { $_.Check.Id + ': ' + $_.Result.Summary }) -join '; ')
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'finds every big space user on a full drive' {
    $f = Use-SwTree 'full-drive'
    try {
        foreach ($id in 'hibernation-file', 'update-cache', 'temp-files', 'app-caches', 'crash-dump-files', 'previous-windows') {
            Assert-Equal 'Recommended' (Get-SwTestResult $f $id).Status $id
        }
        Assert-True ((Get-SwTestResult $f 'update-cache').Summary -match '1\.5 GB')
        Assert-True ((Get-SwTestResult $f 'temp-files').Summary -match '1\.5 GB') (Get-SwTestResult $f 'temp-files').Summary
        Assert-True ((Get-SwTestResult $f 'crash-dump-files').Summary -match '3\.5 GB')
        Assert-True ((Get-SwTestResult $f 'previous-windows').Summary -match '20\.0 GB')
        Assert-Equal 'Optional' (Get-SwTestResult $f 'restore-points').Status
        Assert-Equal 'Optional' (Get-SwTestResult $f 'recycle-bin').Status
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'app caches: finds every browser profile, keeps bookmarks, and skips open apps' {
    $f = Use-SwTree 'full-drive'
    try {
        $r = Get-SwTestResult $f 'app-caches'
        $chrome = @($r.Items | Where-Object { $_.Key -eq 'Google Chrome' })[0]
        Assert-Equal (1300MB) $chrome.Data.Size 'Two profiles plus Code Cache'
        $nuget = @($r.Items | Where-Object { $_.Key -like 'NuGet*' })[0]
        Assert-True (-not $nuget.Suggested) 'Package caches are offered, not pre-selected'
        $script:Fake.Running = @('discord')
        $entry = Invoke-SwApply -Check (Get-SwCheck 'app-caches') -Facts $f -Selected @($r.Items | Where-Object { $_.Suggested }) 3>$null
        Assert-Equal (1600MB) $entry.Result.Freed 'Chrome 1300 + NVIDIA 300, Discord skipped'
        Assert-True (Test-Path -LiteralPath (Join-Path $f.Paths.LocalAppData 'Google/Chrome/User Data/Default/Bookmarks'))
        Assert-True (Test-Path -LiteralPath (Join-Path $f.Paths.AppData 'discord/Cache/Cache_Data/f_000001'))
        Assert-True ($entry.Result.Skipped -contains 'Discord')
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'the update cache is cleaned with Windows Update stopped and started again' {
    $f = Use-SwTree 'full-drive'
    try {
        $before = Get-SwFreeNow
        $e = Invoke-SwApply -Check (Get-SwCheck 'update-cache') -Facts $f
        Assert-Equal (1536MB) $e.Result.Freed
        Assert-Equal (1536MB) ((Get-SwFreeNow) - $before)
        Assert-Equal 'stop wuauserv;stop bits;start bits;start wuauserv' (@($script:Fake.Calls) -join ';')
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'crash dump clean-up keeps the small minidumps' {
    $f = Use-SwTree 'full-drive'
    try {
        $e = Invoke-SwApply -Check (Get-SwCheck 'crash-dump-files') -Facts $f
        Assert-Equal (3GB + 500MB) $e.Result.Freed
        Assert-True (Test-Path -LiteralPath (Join-Path $f.Paths.Windows 'Minidump/121826-0001-01.dmp'))
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'a fresh Windows.old is kept while you can still go back' {
    $root = New-SwTree -Name 'full-drive'
    try {
        $script:Fake.WindowsOldCreated = (Get-Date).AddDays(-3)
        $r = Get-SwTestResult (Get-SwFacts) 'previous-windows'
        Assert-Equal 'Advice' $r.Status
        Assert-True ($r.Summary -match 'can still go back')
    } finally { Remove-SwTree $root }
}

It 'shrinks the hibernation file and undo makes it full again' {
    $f = Use-SwTree 'full-drive'
    try {
        $r = Get-SwTestResult $f 'hibernation-file'
        Assert-True ($r.Summary -match '6\.4 GB.*3\.2 GB') $r.Summary
        $before = Get-SwFreeNow
        $entry = Invoke-SwApply -Check (Get-SwCheck 'hibernation-file') -Facts $f
        Assert-True (((Get-SwFreeNow) - $before) -gt 3GB)
        Assert-Equal 'Ok' (Get-SwTestResult (Get-SwFacts) 'hibernation-file').Status
        Invoke-SwUndoEntry -Entry $entry
        Assert-Equal 2 $script:Fake.HiberType
        Assert-Equal $before (Get-SwFreeNow)
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'on a laptop, the hibernation file is only optional' {
    $root = New-SwTree -Name 'full-drive'
    try {
        $script:Fake.HasBattery = $true
        $r = Get-SwTestResult (Get-SwFacts) 'hibernation-file'
        Assert-Equal 'Optional' $r.Status
        Assert-True ($r.Summary -match 'battery in a bag')
    } finally { Remove-SwTree $root }
}

It 'restore point limit can be undone' {
    $f = Use-SwTree 'full-drive'
    try {
        $entry = Invoke-SwApply -Check (Get-SwCheck 'restore-points') -Facts $f
        Assert-Equal ([int64](256GB * 0.05)) $script:Fake.Shadow.Max
        Invoke-SwUndoEntry -Entry $entry
        Assert-Equal (40GB) $script:Fake.Shadow.Max
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'fix -Yes cleans the recommended items but never the Recycle Bin, Windows.old or restore points' {
    $f = Use-SwTree 'full-drive'
    try {
        $before = Get-SwFreeNow
        $plan = @(Get-SwAutoSelection -Results @(Invoke-SwChecks -Facts $f))
        $ids = @($plan | ForEach-Object { $_.Entry.Check.Id })
        Assert-True ($ids -notcontains 'recycle-bin' -and $ids -notcontains 'previous-windows' -and $ids -notcontains 'restore-points') ($ids -join ',')
        [void](Invoke-SwApplyPlan -Facts $f -Plan $plan 6>$null 3>$null)
        $gained = (Get-SwFreeNow) - $before
        Assert-True ($gained -gt 9GB) ('Only freed ' + (Format-SwSize $gained))
        Assert-Equal (2GB) $script:Fake.RecycleBin
        Assert-True (Test-Path -LiteralPath (Join-Path $f.Paths.SystemDrive 'Windows.old'))
        Assert-True (Test-Path -LiteralPath (Join-Path $f.Paths.Downloads 'linux-distro.iso')) 'Personal files are never touched'
        $plan2 = @(Get-SwAutoSelection -Results @(Invoke-SwChecks -Facts $f -Only @('previous-windows')) -Only @('previous-windows'))
        Assert-Equal 1 $plan2.Count 'Named with -Only, it runs'
    } finally { Remove-SwTree $script:CurrentTree }
}

It 'lists big old downloads and WSL disks, but only as advice' {
    $f = Use-SwTree 'full-drive'
    try {
        $d = Get-SwTestResult $f 'old-downloads'
        Assert-Equal 'Advice' $d.Status
        Assert-True ($d.Summary -match '^2 big file') $d.Summary
        Assert-True ($d.Details[0] -match 'linux-distro\.iso')
        $v = Get-SwTestResult $f 'virtual-disks'
        Assert-True ($v.Summary -match '12\.0 GB')
        Assert-True ($v.Details[0] -match '%USERPROFILE%') 'Hides the user name'
        $w = Get-SwTestResult $f 'where-it-went'
        Assert-True (($w.Details -join ' ') -match 'Videos')
    } finally { Remove-SwTree $script:CurrentTree }
}
