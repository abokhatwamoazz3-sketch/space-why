Register-SwCheck @{
    Id       = 'recycle-bin'
    Name     = 'Empty the Recycle Bin'
    AskFirst = $true
    Impact   = 'Small'
    Kind     = 'OneWay'
    Why      = 'Deleted files stay in the Recycle Bin, and keep using space, until it is emptied.'
    Tradeoff = 'Files in the Recycle Bin cannot be restored afterwards. Look inside it first.'
    Test     = {
        param($Facts)
        $s = $Facts.RecycleBin
        if ($s -lt 500MB) { return New-SwResult -Status Ok -Summary ('The Recycle Bin uses {0}.' -f (Format-SwSize $s)) }
        return New-SwResult -Status Optional -Summary ('The Recycle Bin holds {0} of deleted files.' -f (Format-SwSize $s))
    }
    Apply    = {
        param($Facts, $Selected)
        Clear-SwRecycleBin -Drive $Facts.Paths.SystemDrive
        return [pscustomobject]@{ Freed = $Facts.RecycleBin }
    }
}
