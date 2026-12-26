# WSL and Docker virtual disks only grow; they never give space back by themselves.
Register-SwCheck @{
    Id     = 'virtual-disks'
    Name   = 'WSL and Docker virtual disks'
    Impact = 'Medium'
    Kind   = 'Advice'
    Why    = 'WSL (Linux on Windows) and Docker keep their files in a virtual disk (.vhdx). It grows as you add files, but does not shrink when you delete them inside Linux or Docker.'
    Test   = {
        param($Facts)
        $disks = @($Facts.VirtualDisks)
        if ($disks.Count -eq 0) { return New-SwResult -Status NotApplicable -Summary 'No WSL or Docker virtual disks.' }
        $total = [int64]0
        $details = @()
        foreach ($d in $disks) { $total += $d.Size; $details += ('{0}  {1}' -f (Format-SwSize $d.Size), $d.Path.Replace($Facts.Paths.UserProfile, '%USERPROFILE%')) }
        $details += 'To shrink one: delete what you do not need inside Linux or Docker (docker system prune), run "wsl --shutdown", then compact the .vhdx (Optimize-VHD, or diskpart "compact vdisk").'
        $details += 'With WSL 2.0 or newer, "wsl --manage <distro> --set-sparse true" lets the disk give space back by itself.'
        return New-SwResult -Status Advice -Summary ('Virtual disks for WSL or Docker use {0}.' -f (Format-SwSize $total)) -Details $details
    }
}
