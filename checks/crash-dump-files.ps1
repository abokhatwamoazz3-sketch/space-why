# Big crash dump files: MEMORY.DMP and LiveKernelReports.
Register-SwCheck @{
    Id       = 'crash-dump-files'
    Name     = 'Delete big crash dump files'
    Impact   = 'Medium'
    Kind     = 'OneWay'
    Why      = 'After a blue screen, Windows can save all of memory to C:\Windows\MEMORY.DMP, and graphics hangs leave files in LiveKernelReports. Each can be several gigabytes. The small files in C:\Windows\Minidump, which are enough to find the cause of a crash, are kept.'
    Tradeoff = 'A support technician could no longer read the full dump of an old crash.'
    Test     = {
        param($Facts)
        $s = [int64]0
        if ($Facts.MemoryDump) { $s += $Facts.MemoryDump.Size }
        $s += $Facts.LiveKernelReports.Size
        if ($s -lt 200MB) { return New-SwResult -Status Ok -Summary 'No big crash dump files.' }
        $status = 'Optional'
        if ($s -ge 2GB) { $status = 'Recommended' }
        return New-SwResult -Status $status -Summary ('Crash dump files use {0}.' -f (Format-SwSize $s))
    }
    Apply    = {
        param($Facts, $Selected)
        $freed = [int64]0
        if ($Facts.MemoryDump) { $freed += Remove-SwFile -Path $Facts.MemoryDump.Path }
        $freed += Remove-SwFolderContents -Path (Join-Path $Facts.Paths.Windows 'LiveKernelReports')
        return [pscustomobject]@{ Freed = $freed }
    }
}
