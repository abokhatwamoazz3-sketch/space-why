# Ui.ps1
# Everything that prints or asks. Kept apart from Core so the engine can be tested.

function Write-SwLine { param([string]$Text = '', [string]$Color = 'Gray'); Write-Host $Text -ForegroundColor $Color }

function Write-SwWrapped {
    param([string]$Text, [string]$Indent = '      ', [string]$Color = 'Gray', [int]$Width = 92)
    $line = $Indent
    foreach ($w in ($Text -split '\s+')) {
        if ($line.Length + $w.Length + 1 -gt $Width -and $line.Trim()) { Write-SwLine $line $Color; $line = $Indent }
        if ($line.Trim()) { $line += ' ' }
        $line += $w
    }
    if ($line.Trim()) { Write-SwLine $line $Color }
}

function Get-SwStatusColor {
    param([string]$Status)
    switch ($Status) { 'Problem' { 'Red' } 'Recommended' { 'Yellow' } 'Optional' { 'Cyan' } 'Advice' { 'Magenta' } 'Ok' { 'Green' } 'Error' { 'Red' } default { 'DarkGray' } }
}

function Show-SwFacts {
    param([Parameter(Mandatory)]$Facts)
    Write-SwLine ''
    Write-SwLine ("space-why {0}" -f $script:SwVersion) Cyan
    if ($Facts.Drive) {
        $used = $Facts.Drive.Size - $Facts.Drive.Free
        $pct = 0
        if ($Facts.Drive.Size -gt 0) { $pct = [int](100 * $used / $Facts.Drive.Size) }
        $color = 'Gray'
        if ($Facts.Drive.Free -lt 10GB -or $pct -ge 90) { $color = 'Yellow' }
        Write-SwLine ("  {0} {1} free of {2} ({3}% used)" -f $Facts.Drive.Name, (Format-SwSize $Facts.Drive.Free), (Format-SwSize $Facts.Drive.Size), $pct) $color
    }
    if (-not $Facts.IsAdmin) { Write-SwLine '  Not running as administrator: some places cannot be measured or cleaned.' Yellow }
}

function Show-SwScan {
    param([Parameter(Mandatory)][object[]]$Results)
    $n = 0
    $numbered = @()
    foreach ($r in $Results) {
        $s = $r.Result.Status
        if ($s -eq 'NotApplicable') { continue }
        Write-SwLine ''
        $tag = $s.ToUpper()
        if ($s -eq 'Problem') { $tag = 'FOUND' }
        if ($s -eq 'Recommended' -or $s -eq 'Optional') {
            $n++
            $numbered += $r
            Write-SwLine ("{0,2}. [{1}] {2}" -f $n, $tag, $r.Check.Name) (Get-SwStatusColor $s)
        } else {
            Write-SwLine ("    [{0}] {1}" -f $tag, $r.Check.Name) (Get-SwStatusColor $s)
        }
        Write-SwWrapped $r.Result.Summary
        foreach ($d in $r.Result.Details) {
            $c = 'DarkGray'
            if ($d -like 'To do:*') { $c = 'Gray' }
            Write-SwWrapped ('- ' + $d) '      ' $c
        }
        if ($s -eq 'Recommended' -or $s -eq 'Optional') {
            Write-SwWrapped ('Why: ' + $r.Check.Why) '      ' 'DarkGray'
            if ($r.Check.Tradeoff) { Write-SwWrapped ('You give up: ' + $r.Check.Tradeoff) '      ' 'DarkGray' }
            foreach ($i in $r.Result.Items) {
                $mark = ' '
                if ($i.Suggested) { $mark = '*' }
                $extra = ''
                if ($i.Detail) { $extra = '  (' + $i.Detail + ')' }
                Write-SwLine ("        {0} {1}{2}" -f $mark, $i.Label, $extra) DarkGray
            }
        }
    }
    $na = @($Results | Where-Object { $_.Result.Status -eq 'NotApplicable' }).Count
    if ($na) { Write-SwLine ''; Write-SwLine ("    {0} check(s) do not apply to this PC." -f $na) DarkGray }
    return $numbered
}

function ConvertFrom-SwNumberList {
    # "1,3 5-7" -> 1,3,5,6,7
    param([string]$Text, [int]$Max)
    $out = @()
    foreach ($part in ($Text -split '[,\s]+')) {
        if ($part -match '^(\d+)-(\d+)$') { $a = [int]$Matches[1]; $b = [int]$Matches[2]; for ($i = $a; $i -le $b; $i++) { $out += $i } }
        elseif ($part -match '^\d+$') { $out += [int]$part }
    }
    return @($out | Where-Object { $_ -ge 1 -and $_ -le $Max } | Select-Object -Unique)
}

function Get-SwAutoSelection {
    # What "fix -Yes" applies: Recommended changes (plus Optional with
    # -IncludeOptional), each with its suggested items.
    # Deleting caches is the point of this tool, so -Yes includes one-way
    # clean-ups, except the ones marked AskFirst (Recycle Bin, Windows.old,
    # restore points), which run only when named with -Only.
    param([Parameter(Mandatory)][object[]]$Results, [switch]$IncludeOptional, [string[]]$Only)
    $out = @()
    foreach ($r in $Results) {
        if ($r.Check.Kind -eq 'Advice') { continue }
        if ($r.Check.AskFirst -and -not ($Only -and $Only -contains $r.Check.Id)) { continue }
        $ok = $r.Result.Status -eq 'Recommended' -or ($IncludeOptional -and $r.Result.Status -eq 'Optional')
        if (-not $ok) { continue }
        $items = @($r.Result.Items | Where-Object { $_.Suggested })
        if ($r.Result.Items.Count -gt 0 -and $items.Count -eq 0) { continue }
        $out += [pscustomobject]@{ Entry = $r; Items = $items }
    }
    return $out
}

function Read-SwItemChoice {
    param([Parameter(Mandatory)]$Entry)
    $items = @($Entry.Result.Items)
    if ($items.Count -eq 0) { return @() }
    Write-SwLine ("  {0}:" -f $Entry.Check.Name) Cyan
    for ($i = 0; $i -lt $items.Count; $i++) {
        $mark = ' '
        if ($items[$i].Suggested) { $mark = '*' }
        $extra = ''
        if ($items[$i].Detail) { $extra = '  (' + $items[$i].Detail + ')' }
        Write-SwLine ("    {0,2}. {1} {2}{3}" -f ($i + 1), $mark, $items[$i].Label, $extra)
    }
    $a = Read-Host '  Which ones? Enter for the ones marked *, numbers like 1,3, A for all, N for none'
    if (-not $a.Trim()) { return @($items | Where-Object { $_.Suggested }) }
    if ($a -match '^\s*[aA]') { return $items }
    if ($a -match '^\s*[nN]') { return @() }
    return @(ConvertFrom-SwNumberList -Text $a -Max $items.Count | ForEach-Object { $items[$_ - 1] })
}

function Invoke-SwApplyPlan {
    param([Parameter(Mandatory)]$Facts, [Parameter(Mandatory)][object[]]$Plan)
    $applied = 0
    $freed = [int64]0
    $driveBefore = $null
    try { $driveBefore = Get-SwDrive -Drive $Facts.Paths.SystemDrive } catch { }
    foreach ($p in $Plan) {
        $c = $p.Entry.Check
        if ($p.Entry.Result.Items.Count -gt 0 -and @($p.Items).Count -eq 0) { continue }
        try {
            $entry = Invoke-SwApply -Check $c -Facts $Facts -Selected @($p.Items)
            $got = [int64]0
            if ($entry -and $entry.OneWay -and $entry.Result -and $null -ne $entry.Result.Freed) { $got = [int64]$entry.Result.Freed }
            elseif ($entry -and $entry.UndoData -and $null -ne $entry.UndoData.Freed) { $got = [int64]$entry.UndoData.Freed }
            $freed += $got
            $note = ''
            if ($got -gt 0) { $note = ' (about ' + (Format-SwSize $got) + ')' }
            if ($entry) { $applied++; Write-SwLine ("  done   {0}{1}" -f $c.Name, $note) Green }
            else { Write-SwLine ("  skip   {0} (nothing to change)" -f $c.Name) DarkGray }
        } catch {
            Write-SwLine ("  failed {0}: {1}" -f $c.Name, $_.Exception.Message) Red
        }
    }
    Write-SwLine ''
    if ($applied -gt 0) {
        $after = $null
        try { $after = Get-SwDrive -Drive $Facts.Paths.SystemDrive } catch { }
        if ($driveBefore -and $after) {
            Write-SwLine ("Free space: {0} before, {1} now ({2} more)." -f (Format-SwSize $driveBefore.Free), (Format-SwSize $after.Free), (Format-SwSize ([math]::Max([int64]0, [int64]($after.Free - $driveBefore.Free))))) Cyan
        } else {
            Write-SwLine ("About {0} freed." -f (Format-SwSize $freed)) Cyan
        }
        Write-SwLine 'Deleted files cannot be put back. The two settings fixes (hibernation, restore point space) can be undone with: undo' DarkGray
    }
    return $applied
}

function Invoke-SwFixCommand {
    param([Parameter(Mandatory)]$Facts, [switch]$Yes, [switch]$IncludeOptional, [string[]]$Only)
    $results = @(Invoke-SwChecks -Facts $Facts -Only $Only)
    if ($Yes) {
        $plan = @(Get-SwAutoSelection -Results $results -IncludeOptional:$IncludeOptional -Only $Only)
        if ($plan.Count -eq 0) { Write-SwLine 'Nothing recommended to change.' Green; return 0 }
        return Invoke-SwApplyPlan -Facts $Facts -Plan $plan
    }
    Show-SwFacts $Facts
    $numbered = @(Show-SwScan -Results $results)
    $changeable = @($numbered | Where-Object { $_.Check.Kind -ne 'Advice' })
    if ($changeable.Count -eq 0) { Write-SwLine ''; Write-SwLine 'Nothing worth cleaning. The space is used by your own files (see above).' Green; return 0 }
    Write-SwLine ''
    $a = Read-Host 'Which fixes? R = all Recommended, A = all, numbers like 1,3, Enter = none'
    $chosen = @()
    if ($a -match '^\s*[rR]') { $chosen = @($numbered | Where-Object { $_.Result.Status -eq 'Recommended' }) }
    elseif ($a -match '^\s*[aA]') { $chosen = $numbered }
    elseif ($a.Trim()) { $chosen = @(ConvertFrom-SwNumberList -Text $a -Max $numbered.Count | ForEach-Object { $numbered[$_ - 1] }) }
    $chosen = @($chosen | Where-Object { $_.Check.Kind -ne 'Advice' })
    if ($chosen.Count -eq 0) { Write-SwLine 'Nothing changed.'; return 0 }
    $plan = @()
    foreach ($c in $chosen) {
        $items = @()
        if ($c.Result.Items.Count -gt 0) { $items = @(Read-SwItemChoice -Entry $c) }
        $plan += [pscustomobject]@{ Entry = $c; Items = $items }
    }
    $deletes = @($plan | Where-Object { $_.Entry.Check.Kind -eq 'OneWay' } | ForEach-Object { $_.Entry.Check.Name })
    if ($deletes.Count) {
        Write-SwLine ''
        Write-SwLine 'This will delete files for:' Yellow
        foreach ($d in $deletes) { Write-SwLine ('  - ' + $d) Yellow }
        $ok = Read-Host 'Deleted files cannot be put back. Continue? y/N'
        if ($ok -notmatch '^\s*[yY]') { Write-SwLine 'Nothing changed.'; return 0 }
    }
    return Invoke-SwApplyPlan -Facts $Facts -Plan $plan
}

function Invoke-SwUndoCommand {
    param([switch]$All, [switch]$Yes)
    $open = @(Get-SwOpenJournalEntries)
    if ($open.Count -eq 0) { Write-SwLine 'There is nothing to undo.' Green; return 0 }
    $pick = $open
    if (-not $All) {
        for ($i = 0; $i -lt $open.Count; $i++) {
            Write-SwLine ("  {0,2}. {1}  ({2})" -f ($i + 1), $open[$i].Label, ((ConvertFrom-SwJournalTime $open[$i].Time).ToString('yyyy-MM-dd HH:mm')))
        }
        $a = Read-Host 'Undo which? A = all, numbers like 1,2, Enter = none'
        if ($a -match '^\s*[aA]') { $pick = $open }
        elseif ($a.Trim()) { $pick = @(ConvertFrom-SwNumberList -Text $a -Max $open.Count | ForEach-Object { $open[$_ - 1] }) }
        else { return 0 }
    }
    $n = 0
    foreach ($e in $pick) {
        try { Invoke-SwUndoEntry -Entry $e; $n++; Write-SwLine ("  undone {0}" -f $e.Label) Green }
        catch { Write-SwLine ("  failed {0}: {1}" -f $e.Label, $_.Exception.Message) Red }
    }
    return $n
}


