# Temporary files more than 2 days old.
Register-SwCheck @{
    Id       = 'temp-files'
    Name     = 'Delete old temporary files'
    Impact   = 'Medium'
    Kind     = 'OneWay'
    Why      = 'Installers and apps leave files in the Temp folders and often never clean them up. Files older than 2 days are not in use; files that are in use are skipped.'
    Tradeoff = 'None in normal use.'
    Test     = {
        param($Facts)
        $s = $Facts.UserTemp.Size + $Facts.WindowsTemp.Size
        if ($s -lt 200MB) { return New-SwResult -Status Ok -Summary ('Old temporary files use {0}.' -f (Format-SwSize $s)) }
        $status = 'Optional'
        if ($s -ge 1GB) { $status = 'Recommended' }
        return New-SwResult -Status $status -Summary ('Temporary files older than 2 days use {0}.' -f (Format-SwSize $s))
    }
    Apply    = {
        param($Facts, $Selected)
        $freed = Remove-SwFolderContents -Path $Facts.Paths.Temp -OlderThanDays 2
        $freed += Remove-SwFolderContents -Path (Join-Path $Facts.Paths.Windows 'Temp') -OlderThanDays 2
        return [pscustomobject]@{ Freed = $freed }
    }
}
