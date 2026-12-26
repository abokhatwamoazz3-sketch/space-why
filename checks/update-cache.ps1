# Windows Update downloads that are already installed.
Register-SwCheck @{
    Id       = 'update-cache'
    Name     = 'Delete old Windows Update downloads'
    Impact   = 'Medium'
    Kind     = 'OneWay'
    Why      = 'Windows keeps the update files it downloaded in C:\Windows\SoftwareDistribution\Download. After the updates are installed, they are not needed. Windows downloads again anything it still needs.'
    Tradeoff = 'An update that was half-downloaded starts its download again.'
    Test     = {
        param($Facts)
        $s = $Facts.UpdateCache.Size
        if ($s -lt 200MB) { return New-SwResult -Status Ok -Summary ('Update downloads use {0}.' -f (Format-SwSize $s)) }
        $status = 'Optional'
        if ($s -ge 1GB) { $status = 'Recommended' }
        return New-SwResult -Status $status -Summary ('Old Windows Update downloads use {0}.' -f (Format-SwSize $s))
    }
    Apply    = {
        param($Facts, $Selected)
        Stop-SwService -Name 'wuauserv'
        Stop-SwService -Name 'bits'
        try { $freed = Remove-SwFolderContents -Path (Join-Path $Facts.Paths.Windows 'SoftwareDistribution\Download') }
        finally { Start-SwService -Name 'bits'; Start-SwService -Name 'wuauserv' }
        return [pscustomobject]@{ Freed = $freed }
    }
}
