# WinSxS: older versions of Windows components kept after updates.
Register-SwCheck @{
    Id       = 'component-store'
    Name     = 'Clean up old Windows component versions (WinSxS)'
    AskFirst = $true
    Impact   = 'Small'
    Kind     = 'OneWay'
    Why      = 'Each update keeps the old version of the files it replaced, in C:\Windows\WinSxS, so it can be uninstalled. Microsoft''s own clean-up (DISM StartComponentCleanup) removes old versions that are no longer needed. It often frees 1 to 5 GB on a PC that has not done it in a while.'
    Tradeoff = 'Updates that are already installed can no longer be uninstalled. Takes several minutes.'
    Test     = {
        param($Facts)
        return New-SwResult -Status Optional -Summary 'Windows can remove old component versions it no longer needs.'
    }
    Apply    = {
        param($Facts, $Selected)
        $code = Invoke-SwComponentCleanup
        if ($code -ne 0) { Write-Warning ("DISM ended with code {0}; see C:\Windows\Logs\DISM\dism.log" -f $code) }
        return [pscustomobject]@{ Freed = [int64]0; ExitCode = $code }
    }
}
