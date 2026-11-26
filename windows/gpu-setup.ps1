# GPU sharing (GPU-P) for the Test Rig VM: gives it a slice of this PC's graphics card plus the host's driver files.
#   powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1              first time (the VM is shut down and started)
#   powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1 -DriverOnly  after every graphics driver update on this PC
# The VM must carry the SAME driver version as the host, so run -DriverOnly after each host driver update.
param(
    [string]$Name = 'RatsTestRig',
    [string]$Root = (Join-Path $HOME 'RatsTestRig'),
    # share of the card for the VM: you keep using the PC meanwhile. 0.25 ran fine on an RTX 4070 Ti SUPER;
    # 0.10 failed on mission loads, 0.5 crashed the host once. Stay between 0.2 and 0.35.
    [double]$Share = 0.25,
    # part of the card's name when the PC has more than one (e.g. 'NVIDIA', 'Radeon')
    [string]$Gpu = '',
    [switch]$DriverOnly
)
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")

if (-not $DriverOnly) {
    $host_gpu = Get-VMHostPartitionableGpu | Select-Object -First 1
    if (-not $host_gpu) { throw 'this PC has no graphics card Hyper-V can share (Get-VMHostPartitionableGpu is empty)' }
    if ((Get-VM $Name).State -ne 'Off') { Stop-VM -Name $Name -Force }
    if (-not (Get-VMGpuPartitionAdapter -VMName $Name -ErrorAction SilentlyContinue)) { Add-VMGpuPartitionAdapter -VMName $Name }
    # each value as a part of what the card offers, so the same share works on any card
    $p = @{}
    foreach ($k in 'VRAM', 'Encode', 'Decode', 'Compute') {
        # cards report 0..1000000000 per value, but some say "no limit" (UInt64 max, seen for Encode on an RTX 4070 Ti SUPER)
        $max = [math]::Min([double]$host_gpu."MaxPartition$k", 1000000000)
        $p["MaxPartition$k"] = [long]($max * $Share)
        $p["OptimalPartition$k"] = [long]($max * $Share)
        $p["MinPartition$k"] = [long]($max * $Share * 0.8)
    }
    Set-VMGpuPartitionAdapter -VMName $Name @p
    Set-VM -Name $Name -GuestControlledCacheTypes $true -LowMemoryMappedIoSpace 1GB -HighMemoryMappedIoSpace 32GB
    Start-VM -Name $Name
}

$s = $null
foreach ($i in 1..40) {
    try { $s = New-PSSession -VMName $Name -Credential $cred -ErrorAction Stop; break } catch { Start-Sleep -Seconds 5 }
}
if (-not $s) { throw 'the VM does not answer' }

# the host's display driver: every file it lists. DriverStore files go to the VM's HostDriverStore, the rest to the same path
$skip = 'Microsoft Basic Display Adapter', 'Microsoft Hyper-V Video'
$gpuDrv = Get-CimInstance Win32_PnPSignedDriver |
    Where-Object { $_.DeviceClass -eq 'DISPLAY' -and $_.DeviceName -notin $skip -and $_.DeviceName -like "*$Gpu*" } |
    Select-Object -First 1
if (-not $gpuDrv) { throw 'no graphics driver found on this PC (try -Gpu with part of the card name)' }
"host driver: $($gpuDrv.DeviceName) $($gpuDrv.DriverVersion)"
$files = Get-CimInstance Win32_PnPSignedDriverCIMDataFile | Where-Object { $_.Antecedent.DeviceID -eq $gpuDrv.DeviceID } | ForEach-Object { $_.Dependent.Name }
if (-not $files) { throw 'the driver file list is empty' }

$repo = "$env:windir\System32\DriverStore\FileRepository\"
$folders = $files | Where-Object { $_ -like "$repo*" } | ForEach-Object { ($_.Substring($repo.Length) -split '\\')[0] } | Sort-Object -Unique
Invoke-Command -Session $s { New-Item -ItemType Directory -Force C:\Windows\System32\HostDriverStore\FileRepository | Out-Null }
foreach ($f in $folders) {
    "copy driver folder $f"
    Invoke-Command -Session $s { param($f) Remove-Item "C:\Windows\System32\HostDriverStore\FileRepository\$f" -Recurse -Force -ErrorAction SilentlyContinue } -ArgumentList $f
    Copy-Item -ToSession $s -Path (Join-Path $repo $f) -Destination 'C:\Windows\System32\HostDriverStore\FileRepository\' -Recurse -Force
}
$loose = $files | Where-Object { $_ -notlike "$repo*" }
foreach ($f in $loose) {
    Invoke-Command -Session $s { param($d) New-Item -ItemType Directory -Force $d | Out-Null } -ArgumentList (Split-Path $f)
    Copy-Item -ToSession $s -Path $f -Destination $f -Force
}
"copied $($folders.Count) driver folder(s) and $(@($loose).Count) other file(s)"
Remove-PSSession $s
Restart-VM -Name $Name -Force
"VM restarted. Check: powershell -File windows\vm-run.ps1 -Command 'Get-CimInstance Win32_VideoController | Select Name, Status'"
