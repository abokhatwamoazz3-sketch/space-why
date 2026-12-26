# Space allowed for restore points (Volume Shadow Copies).
Register-SwCheck @{
    Id       = 'restore-points'
    Name     = 'Limit the space for restore points'
    AskFirst = $true
    Impact   = 'Medium'
    Why      = 'Restore points can use up to the limit Windows sets for them, sometimes 10% or more of the drive. A limit of about 5% (at least 5 GB) still keeps several restore points.'
    Tradeoff = 'The oldest restore points are deleted to fit the new limit, and fewer are kept from now on. Undo puts the old limit back, but cannot bring deleted restore points back.'
    Test     = {
        param($Facts)
        $s = $Facts.Shadow
        if (-not $s -or -not $Facts.Drive) { return New-SwResult -Status NotApplicable -Summary 'System Restore is off or cannot be read without administrator rights.' }
        $target = [int64][math]::Max(5GB, $Facts.Drive.Size * 0.05)
        if ($s.Used -le $target + 1GB) { return New-SwResult -Status Ok -Summary ('Restore points use {0}.' -f (Format-SwSize $s.Used)) }
        return New-SwResult -Status Optional -Summary ('Restore points use {0}. A limit of {1} would free about {2}.' -f (Format-SwSize $s.Used), (Format-SwSize $target), (Format-SwSize ($s.Used - $target)))
    }
    Apply    = {
        param($Facts, $Selected)
        $target = [int64][math]::Max(5GB, $Facts.Drive.Size * 0.05)
        Set-SwShadowStorageMax -Drive $Facts.Paths.SystemDrive -Bytes $target
        return [pscustomobject]@{ Max = $Facts.Shadow.Max; Freed = [int64]($Facts.Shadow.Used - $target) }
    }
    Undo     = {
        param($U)
        Set-SwShadowStorageMax -Drive (Get-SwPaths).SystemDrive -Bytes ([int64]$U.Max)
    }
}
