# Changelog

## 0.1.0 (first release)

- 13 checks: hibernation file, Windows.old, update downloads, Delivery Optimization, temp files, 17 app caches, crash dumps, restore point space, component store, Recycle Bin, old downloads, WSL/Docker disks, and where the space went.
- Free space measured before and after cleaning.
- `fix -Yes` never empties the Recycle Bin, removes Windows.old or shrinks restore points unless named with `-Only`.
- Skips links (no double counting, no loops), files in use and open apps.
- Undo for the two settings (hibernation file size, restore point space).
