# Big files in Downloads that have not changed in a month. Advice only: they are yours.
Register-SwCheck @{
    Id     = 'old-downloads'
    Name   = 'Big old files in Downloads'
    Impact = 'Medium'
    Kind   = 'Advice'
    Why    = 'Installers, ISO images, videos and ZIP files pile up in Downloads. They are your files, so this tool never deletes them; it only shows the biggest ones that have not changed in over a month.'
    Test   = {
        param($Facts)
        $files = @($Facts.OldDownloads)
        if ($files.Count -eq 0) { return New-SwResult -Status Ok -Summary 'No big old files in Downloads.' }
        $total = [int64]0
        $details = @()
        foreach ($f in $files) {
            $total += $f.Size
            $details += ('{0}  {1}  ({2:yyyy-MM-dd})' -f (Format-SwSize $f.Size), [IO.Path]::GetFileName($f.Path), $f.Time)
        }
        $details += 'Installers (.exe, .msi) and disk images (.iso) are usually safe to delete once the program is installed.'
        return New-SwResult -Status Advice -Summary ('{0} big file(s) in Downloads, not changed for over a month, use {1}.' -f $files.Count, (Format-SwSize $total)) -Details $details
    }
}
