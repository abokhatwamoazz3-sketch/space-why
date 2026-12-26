<#
.SYNOPSIS
  space-why: shows what is filling the C: drive, in plain words, and frees
  the space that is safe to free.

.EXAMPLE
  .\spacewhy.ps1             # menu
  .\spacewhy.ps1 scan        # where the space went (changes nothing)
  .\spacewhy.ps1 fix         # choose what to clean
  .\spacewhy.ps1 fix -Yes    # clean every Recommended item (never the Recycle Bin, Windows.old or restore points)
  .\spacewhy.ps1 fix -Yes -Only recycle-bin,previous-windows
  .\spacewhy.ps1 undo        # put the two settings back (hibernation file, restore point space)
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][ValidateSet('menu', 'scan', 'fix', 'undo', 'help')][string]$Command = 'menu',
    [string[]]$Only,
    [switch]$Yes,
    [switch]$IncludeOptional,
    [switch]$All,
    [switch]$NoElevate,
    [switch]$PauseAtEnd,
    [string]$DataDir
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'src\Platform.ps1')
. (Join-Path $PSScriptRoot 'src\Scan.ps1')
. (Join-Path $PSScriptRoot 'src\Core.ps1')
. (Join-Path $PSScriptRoot 'src\Ui.ps1')
foreach ($checkFile in Get-SwCheckFiles (Join-Path $PSScriptRoot 'checks')) { . $checkFile }
if ($DataDir) { $script:SwDataDir = $DataDir }

if ($Command -eq 'help') { Get-Help $PSCommandPath -Detailed; return }

# Windows' own folders (update cache, Windows.old, restore points) need administrator rights.
if (-not $NoElevate -and -not (Test-SwAdmin)) {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $PSCommandPath), $Command, '-PauseAtEnd')
    foreach ($p in 'Yes', 'IncludeOptional', 'All') { if ((Get-Variable $p -ValueOnly)) { $argList += "-$p" } }
    if ($Only) { $argList += '-Only'; $argList += ($Only -join ',') }
    if ($DataDir) { $argList += '-DataDir'; $argList += ('"{0}"' -f $DataDir) }
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argList | Out-Null
        Write-Host 'Continuing in the administrator window.'
        return
    } catch {
        Write-Host 'Administrator rights were not given; measuring only your own folders.' -ForegroundColor Yellow
    }
}

$logDir = Join-Path (Get-SwDataDir) 'logs'
if (-not (Test-Path -LiteralPath $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
try { Start-Transcript -Path (Join-Path $logDir ((Get-Date).ToString('yyyyMMdd-HHmmss') + "-$Command.log")) | Out-Null } catch { }

try {
    function Get-FactsOnce {
        if (-not $script:factsCache) { Write-Host 'Measuring the drive (this can take a minute)...' -ForegroundColor DarkGray; $script:factsCache = Get-SwFacts }
        return $script:factsCache
    }
    function Show-Scan { $f = Get-FactsOnce; Show-SwFacts $f; [void](Show-SwScan -Results (Invoke-SwChecks -Facts $f -Only $Only)) }
    switch ($Command) {
        'scan' { Show-Scan; Write-SwLine ''; Write-SwLine 'Nothing was changed. Run "fix" to choose what to clean.' Cyan }
        'fix' { [void](Invoke-SwFixCommand -Facts (Get-FactsOnce) -Yes:$Yes -IncludeOptional:$IncludeOptional -Only $Only) }
        'undo' { [void](Invoke-SwUndoCommand -All:$All -Yes:$Yes) }
        'menu' {
            while ($true) {
                Write-SwLine ''
                Write-SwLine 'space-why' Cyan
                Write-SwLine '  1. Scan: where the space went (changes nothing)'
                Write-SwLine '  2. Clean: choose what to free'
                Write-SwLine '  3. Undo: put settings back'
                Write-SwLine '  Q. Quit'
                $c = Read-Host 'Choose'
                switch -Regex ($c) {
                    '^\s*1' { Show-Scan }
                    '^\s*2' { [void](Invoke-SwFixCommand -Facts (Get-FactsOnce)); $script:factsCache = $null }
                    '^\s*3' { [void](Invoke-SwUndoCommand); $script:factsCache = $null }
                    '^\s*[qQ]' { return }
                }
            }
        }
    }
} finally {
    try { Stop-Transcript | Out-Null } catch { }
    if ($PauseAtEnd) { Read-Host 'Press Enter to close' | Out-Null }
}
