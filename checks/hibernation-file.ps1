# hiberfil.sys: often the biggest single file on C:.
Register-SwCheck @{
    Id       = 'hibernation-file'
    Name     = 'Shrink the hibernation file'
    Impact   = 'Big'
    Why      = 'hiberfil.sys holds what is in memory when the PC hibernates or uses Fast Startup. At full size it is about 40% of your memory (6 GB on a 16 GB PC). The "reduced" size is about half that and still keeps Fast Startup; only full hibernation stops working.'
    Tradeoff = 'Hibernate is no longer offered (Sleep and Fast Startup still work). On a laptop that drains in sleep, keep full hibernation instead.'
    Test     = {
        param($Facts)
        $h = $Facts.HiberFile
        if (-not $h) { return New-SwResult -Status NotApplicable -Summary 'Hibernation is off; there is no hibernation file.' }
        $reduced = $false
        if ($Facts.HiberType.Exists) { $reduced = ([int]$Facts.HiberType.Value -eq 1) }
        elseif ($Facts.MemoryBytes -gt 0) { $reduced = ($h.Size -lt ($Facts.MemoryBytes * 0.3)) }
        if ($reduced) { return New-SwResult -Status Ok -Summary ('The hibernation file is already the reduced size ({0}).' -f (Format-SwSize $h.Size)) }
        $save = [int64]($h.Size / 2)
        $status = 'Optional'
        if ($h.Size -ge 4GB -and -not $Facts.HasBattery) { $status = 'Recommended' }
        $summary = 'hiberfil.sys uses {0}. Reducing it frees about {1}.' -f (Format-SwSize $h.Size), (Format-SwSize $save)
        if ($Facts.HasBattery) { $summary += ' On a laptop, full hibernation protects the battery in a bag, so only do this if you never hibernate.' }
        return New-SwResult -Status $status -Summary $summary
    }
    Apply    = {
        param($Facts, $Selected)
        $prev = 2
        if ($Facts.HiberType.Exists) { $prev = [int]$Facts.HiberType.Value }
        Invoke-SwPowercfg -Arguments @('/hibernate', '/type', 'reduced')
        return [pscustomobject]@{ Type = $prev }
    }
    Undo     = {
        param($U)
        $t = 'full'
        if ([int]$U.Type -eq 1) { $t = 'reduced' }
        Invoke-SwPowercfg -Arguments @('/hibernate', '/type', $t)
    }
}
