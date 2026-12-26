# space-why

See what is filling your C: drive, in plain words, and free the space that is safe to free.

- **It explains, then cleans.** Every item says what it is, how big it is, why it is safe (or not) to remove, and what you give up.
- **It finds the big hidden ones** that Windows' own Storage settings group vaguely: the hibernation file, Windows.old, old Windows Update downloads, crash dumps, restore points, and app caches that grow to gigabytes (Chrome, Edge, Firefox, Discord, Spotify, Teams, Slack, VS Code, NVIDIA and AMD shader caches, npm, pip).
- **Your own files are never deleted.** Big old downloads and WSL/Docker disks are shown with advice; you decide.
- **Measured before and after.** It shows your free space before and after it cleans.
- **Careful by default.** `fix -Yes` never empties the Recycle Bin, removes Windows.old or shrinks restore points unless you name them. Apps that are open are skipped.

Windows 10 and 11. Runs on the Windows PowerShell that is already on every Windows PC, so there is nothing to install.

> Status: version 0.1. The file measuring and deleting code is tested for real on a made-up drive; the Windows-only parts (powercfg, Disk Cleanup, DISM) are tested with fakes. It has not had many runs on real PCs yet. Please [report what you see](../../issues/new?template=bug_report.md).

## Quick start

1. Download the ZIP (green **Code** button > **Download ZIP**) and extract it.
2. Double-click **Start.bat**. Click **Yes** when Windows asks for administrator rights.
3. Choose **1. Scan** (changes nothing), then **2. Clean**.

From a PowerShell window:

```powershell
powershell -ExecutionPolicy Bypass -File .\spacewhy.ps1 scan                      # where the space went
powershell -ExecutionPolicy Bypass -File .\spacewhy.ps1 fix                       # choose what to clean
powershell -ExecutionPolicy Bypass -File .\spacewhy.ps1 fix -Yes                  # clean everything Recommended
powershell -ExecutionPolicy Bypass -File .\spacewhy.ps1 fix -Yes -Only recycle-bin,previous-windows
powershell -ExecutionPolicy Bypass -File .\spacewhy.ps1 undo                      # put the settings back
```

## What it looks at

| Check | What it is | Clean-up | You give up |
|---|---|---|---|
| `hibernation-file` | `hiberfil.sys`, about 40% of your memory | Reduced size (keeps Fast Startup); undoable | Hibernate. Only Optional on laptops |
| `previous-windows` | `C:\Windows.old` after a Windows upgrade | Disk Cleanup's own "Previous Windows installation" (kept if under 10 days old) | Going back to the old Windows |
| `update-cache` | Downloaded updates already installed | Deleted with Windows Update paused | Nothing |
| `delivery-optimization` | Update pieces shared with other PCs | Windows' own cache clear | Nothing |
| `temp-files` | Temp files older than 2 days | Deleted; files in use are skipped | Nothing |
| `app-caches` | Browser, chat, music, graphics and developer caches | Cache folders emptied; open apps skipped; package caches not pre-selected | A slower first load |
| `crash-dump-files` | `MEMORY.DMP` and `LiveKernelReports` | Deleted; small minidumps kept | Full dumps of old crashes |
| `restore-points` | Space allowed for restore points | Limit set to 5% (at least 5 GB); undoable | Oldest restore points |
| `component-store` | Old component versions in WinSxS | Microsoft's `DISM /StartComponentCleanup` | Uninstalling old updates |
| `recycle-bin` | Deleted files | Emptied, only when you choose it | Restoring those files |
| `old-downloads` | Big files in Downloads untouched for a month | Advice only | - |
| `virtual-disks` | WSL and Docker `.vhdx` files | Advice: how to shrink them | - |
| `where-it-went` | Biggest folders in your user folder, pagefile, reserved storage | Advice only | - |

Never touched: your documents, pictures, videos, downloads, browser passwords, history, bookmarks or settings, the page file, `WinSxS` by hand, `Program Files`, or the Windows Installer cache.

## Where things are kept

Undo journal and logs: `%LOCALAPPDATA%\SpaceWhy`. Nothing is sent anywhere.

## Contributing

Adding a cache is usually one line in [src/Scan.ps1](src/Scan.ps1). See [CONTRIBUTING.md](CONTRIBUTING.md) and [docs/GOOD_FIRST_ISSUES.md](docs/GOOD_FIRST_ISSUES.md).

## License

MIT
