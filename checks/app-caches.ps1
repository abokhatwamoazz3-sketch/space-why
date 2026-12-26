# Browser, chat, music, graphics and developer caches that rebuild themselves.
Register-SwCheck @{
    Id       = 'app-caches'
    Name     = 'Clear app caches that rebuild themselves'
    Impact   = 'Medium'
    Kind     = 'OneWay'
    Why      = 'Browsers, Discord, Spotify, Teams, graphics drivers and developer tools keep caches that can grow to many gigabytes. They are copies of things that can be downloaded or rebuilt, never your data: no passwords, history, bookmarks or settings are touched.'
    Tradeoff = 'Websites, games and builds load a bit slower the first time, while the cache fills again. Apps that are open are skipped.'
    Test     = {
        param($Facts)
        $big = @($Facts.AppCaches | Where-Object { $_.Size -ge 100MB })
        $total = [int64]0
        foreach ($c in $big) { $total += $c.Size }
        if ($big.Count -eq 0) { return New-SwResult -Status Ok -Summary 'App caches are small.' }
        $items = @()
        foreach ($c in $big) {
            $note = Format-SwSize $c.Size
            if ($c.Process) { $note += ('; close {0} first' -f $c.Name) }
            $items += New-SwItem -Key $c.Name -Label $c.Name -Detail $note -Suggested $c.Suggested -Data $c
        }
        $status = 'Optional'
        if ($total -ge 2GB) { $status = 'Recommended' }
        return New-SwResult -Status $status -Summary ('App caches use {0}.' -f (Format-SwSize $total)) -Items $items
    }
    Apply    = {
        param($Facts, $Selected)
        $running = @(Get-SwRunningProcesses)
        $freed = [int64]0
        $skipped = @()
        foreach ($i in $Selected) {
            $c = $i.Data
            if ($c.Process -and $running -contains $c.Process.ToLower()) { $skipped += $c.Name; continue }
            foreach ($folder in $c.Folders) { $freed += Remove-SwFolderContents -Path $folder }
        }
        if ($skipped.Count) { Write-Warning ('Skipped because they are open: {0}. Close them and run this again.' -f ($skipped -join ', ')) }
        return [pscustomobject]@{ Freed = $freed; Skipped = $skipped }
    }
}
