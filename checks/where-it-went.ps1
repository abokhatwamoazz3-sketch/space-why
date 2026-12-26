# The big picture: the largest folders in your user folder and Windows' own files.
Register-SwCheck @{
    Id     = 'where-it-went'
    Name   = 'Where the space went'
    Impact = 'Small'
    Kind   = 'Advice'
    Why    = 'Shows the biggest folders in your user folder and the big files Windows itself needs, so nothing on the drive is a mystery.'
    Test   = {
        param($Facts)
        $details = @()
        foreach ($t in ($Facts.TopFolders | Select-Object -First 8)) {
            $plus = ''
            if (-not $t.Complete) { $plus = '+' }
            $details += ('{0}{1}  {2}' -f (Format-SwSize $t.Size), $plus, $t.Path.Replace($Facts.Paths.UserProfile, '%USERPROFILE%'))
        }
        if ($Facts.PageFile) { $details += ('{0}  pagefile.sys: extra memory on disk. Windows needs it; leave it on "system managed".' -f (Format-SwSize $Facts.PageFile.Size)) }
        if ($Facts.HiberFile) { $details += ('{0}  hiberfil.sys: hibernation and Fast Startup (see "hibernation-file").' -f (Format-SwSize $Facts.HiberFile.Size)) }
        $details += 'About 7 GB is "reserved storage" that Windows keeps free for updates, and does not show as used.'
        $summary = 'Biggest places on the drive.'
        if ($Facts.Drive) { $summary = ('{0} free of {1} on {2}.' -f (Format-SwSize $Facts.Drive.Free), (Format-SwSize $Facts.Drive.Size), $Facts.Drive.Name) }
        return New-SwResult -Status Advice -Summary $summary -Details $details
    }
}
