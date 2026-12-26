# Contributing to space-why

The goal: **explain every big thing on the drive, and only ever delete what can be rebuilt.**

## Adding an app cache

Add one line to `$script:SwAppCaches` in `src/Scan.ps1`:

```powershell
@{ Name = 'Example App'; Root = 'LocalAppData'; Paths = @('Example\Cache'); Process = 'example'; Suggested = $true }
```

- `Root` is `LocalAppData`, `AppData` or `UserProfile`. A `*` in a path matches every sub-folder (for browser profiles).
- `Process` is the app's process name: the cache is skipped while it runs.
- Only add folders the app **rebuilds by itself**. Never settings, logins, saved games, history or anything the user made. Link the app's documentation or explain how you checked.
- `Suggested = $false` for caches that are slow to rebuild (package caches, game shader caches).

## How the code is laid out

```
spacewhy.ps1         entry point: menu and commands (scan, fix, undo)
src/Platform.ps1     everything that touches Windows; file code is plain .NET
src/Scan.ps1         where things are, app cache list, measuring
src/Core.ps1         check registry, undo journal, engine
src/Ui.ps1           output, choosing, before/after free space
checks/*.ps1         one file per check
tests/               runner, fakes for Windows-only parts, a made-up drive builder, tests
```

The tests build a made-up drive in a temp folder with sparse files (a "20 GB" folder costs nothing) and run the real measuring and deleting code on it. Only powercfg, the registry, CIM, services, Disk Cleanup, DISM, vssadmin and the Recycle Bin are faked.

## Running the tests

```bash
pwsh -File tests/Run-Tests.ps1                     # PowerShell 7 on Windows, macOS or Linux
pwsh -File tests/Run-Tests.ps1 -Filter cache
```

```powershell
powershell -ExecutionPolicy Bypass -File tests\Run-Tests.ps1    # Windows PowerShell 5.1
```

## Style

- Windows PowerShell 5.1 compatible and plain ASCII; the lint tests check this.
- Delete with `Remove-SwFolderContents` (skips links and files in use), never `Remove-Item -Recurse`.
- Plain words for anything the user reads; always say what they give up.
