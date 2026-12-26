# C:\Windows.old after a big Windows upgrade.
Register-SwCheck @{
    Id       = 'previous-windows'
    Name     = 'Remove the previous Windows installation (Windows.old)'
    AskFirst = $true
    Impact   = 'Big'
    Kind     = 'OneWay'
    Why      = 'After a big Windows upgrade, the old Windows is kept in C:\Windows.old for 10 days so you can go back. It is often 10 to 30 GB. Windows removes it by itself after a while, but not always.'
    Tradeoff = 'You can no longer go back to the previous Windows version. Check that your files and apps work first.'
    Test     = {
        param($Facts)
        $o = $Facts.WindowsOld
        if (-not $o) { return New-SwResult -Status NotApplicable -Summary 'There is no previous Windows installation.' }
        $age = 999
        if ($o.Created) { $age = [int]($Facts.Now - $o.Created).TotalDays }
        if ($age -lt 10) {
            return New-SwResult -Status Advice -Summary ('Windows.old uses {0}. You upgraded {1} day(s) ago and can still go back, so it is kept for now.' -f (Format-SwSize $o.Size), $age)
        }
        return New-SwResult -Status Recommended -Summary ('Windows.old, from {0} day(s) ago, uses {1}.' -f $age, (Format-SwSize $o.Size))
    }
    Apply    = {
        param($Facts, $Selected)
        Invoke-SwRemovePreviousWindows
        return [pscustomobject]@{ Freed = $Facts.WindowsOld.Size }
    }
}
