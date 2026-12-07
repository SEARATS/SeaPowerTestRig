# GPU sharing (GPU-P) for the Test Rig VM: gives it a slice of this PC's graphics card plus the host's driver files.
#   powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1              first time (the VM is shut down and started)
#   powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1 -DriverOnly  after every graphics driver update on this PC
#   powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1 -CheckOnly   check the host GPU before building a VM
# The VM must carry the SAME driver version as the host, so run -DriverOnly after each host driver update.
param(
    [string]$Name = 'RatsTestRig',
    [string]$Root = (Join-Path $HOME 'RatsTestRig'),
    # share of the card for the VM: you keep using the PC meanwhile. 0.25 ran fine on an RTX 4070 Ti SUPER;
    # 0.10 failed on mission loads, 0.5 crashed the host once. Stay between 0.2 and 0.35.
    [ValidateRange(0.0, 1.0)][double]$Share = 0.25,
    # part of the card's name when the PC has more than one (e.g. 'NVIDIA', 'Radeon')
    [string]$Gpu = '',
    [switch]$DriverOnly,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'

$query = Get-Command Get-VMHostPartitionableGpu, Get-VMPartitionableGpu -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $query) { throw 'This Hyper-V PowerShell module does not provide a GPU partition discovery command.' }
$hostGpus = @(& $query)
if (-not $hostGpus.Count) { throw "Hyper-V lists no partitionable GPU ($($query.Name))." }
$canSelectGpu = (Get-Command Add-VMGpuPartitionAdapter).Parameters.ContainsKey('InstancePath')
if (-not $canSelectGpu -and $hostGpus.Count -gt 1) {
    throw 'This Hyper-V module cannot select a specific GPU with -InstancePath. The rig requires a single partitionable GPU on this host.'
}

$adapter = if (-not $CheckOnly) { Get-VMGpuPartitionAdapter -VMName $Name }
if ($adapter -and $adapter.InstancePath) {
    $hostGpus = @($hostGpus | Where-Object Name -eq $adapter.InstancePath)
    if (-not $hostGpus.Count) { throw "The GPU already assigned to $Name is no longer listed by Hyper-V." }
} elseif ($adapter -and $hostGpus.Count -gt 1) {
    throw "Hyper-V does not report which GPU is assigned to $Name, so the matching driver cannot be selected."
}
if ($DriverOnly -and -not $adapter) { throw "No GPU partition adapter is attached to $Name. Run gpu-setup.ps1 without -DriverOnly first." }

# Hyper-V reports a device interface path; Win32_PnPSignedDriver uses the corresponding PnP instance ID.
$displayDrivers = @(Get-CimInstance Win32_PnPSignedDriver -Filter "DeviceClass='DISPLAY'")
foreach ($candidate in $hostGpus) {
    $deviceId = (($candidate.Name -replace '^\\\\\?\\', '') -split '#', 4)[0..2] -join '\'
    $gpuDrv = $displayDrivers | Where-Object { $_.DeviceID -eq $deviceId -and $_.DeviceName -like "*$Gpu*" } | Select-Object -First 1
    if ($gpuDrv) { break }
}
if (-not $gpuDrv) { throw 'No signed display driver matches the Hyper-V GPU and the optional -Gpu filter.' }
"Host driver: $($gpuDrv.DeviceName) $($gpuDrv.DriverVersion) ($($query.Name))"

# DriverStore packages are copied as a unit. The guest manages its own published INF and WSL driver files.
$files = @(Get-CimInstance Win32_PnPSignedDriverCIMDataFile |
    Where-Object { $_.Antecedent.DeviceID -eq $gpuDrv.DeviceID } | ForEach-Object { $_.Dependent.Name })
$repo = "$env:windir\System32\DriverStore\FileRepository\"
$folders = @($files | Where-Object { $_ -like "$repo*" } |
    ForEach-Object { ($_.Substring($repo.Length) -split '\\')[0] } | Sort-Object -Unique)
if (-not $folders.Count) { throw "The DriverStore package for $($gpuDrv.DeviceName) could not be found." }
if ($CheckOnly) { return }
$loose = @($files | Where-Object {
    $_ -like "$env:windir\System32\*" -or $_ -like "$env:windir\SysWOW64\*"
} | Where-Object { $_ -notlike "$repo*" -and $_ -notlike "$env:windir\System32\lxss\*" })
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")

if (-not $DriverOnly) {
    if ((Get-VM -Name $Name).State -ne 'Off') { Stop-VM -Name $Name -Force }
    if (-not $adapter) {
        $adapterParams = @{ VMName = $Name }
        if ($canSelectGpu) { $adapterParams.InstancePath = $candidate.Name }
        Add-VMGpuPartitionAdapter @adapterParams
    }
    # each value as a part of what the card offers, so the same share works on any card
    $p = @{}
    foreach ($k in 'VRAM', 'Encode', 'Decode', 'Compute') {
        # cards report 0..1000000000 per value, but some say "no limit" (UInt64 max, seen for Encode on an RTX 4070 Ti SUPER)
        $max = [math]::Min([double]$candidate."MaxPartition$k", 1000000000)
        $p["MaxPartition$k"] = [uint64]($max * $Share)
        $p["OptimalPartition$k"] = [uint64]($max * $Share)
        $p["MinPartition$k"] = [uint64]($max * $Share * 0.8)
    }
    Set-VMGpuPartitionAdapter -VMName $Name @p
    Set-VM -Name $Name -GuestControlledCacheTypes $true -LowMemoryMappedIoSpace 1GB -HighMemoryMappedIoSpace 32GB
    Start-VM -Name $Name
}

$s = $null
foreach ($i in 1..40) {
    try {
        $s = New-PSSession -VMName $Name -Credential $cred
        break
    } catch {
        $lastError = $_.Exception.Message
        Start-Sleep -Seconds 5
    }
}
if (-not $s) { throw "PowerShell Direct could not connect to $Name. $lastError" }

try {
    $guestWindows = Invoke-Command -Session $s { $env:windir }
    $guestRepo = [IO.Path]::Combine($guestWindows, 'System32\HostDriverStore\FileRepository')
    Invoke-Command -Session $s { param($path) New-Item -ItemType Directory -Force $path | Out-Null } -ArgumentList $guestRepo
    foreach ($f in $folders) {
        "Copy driver folder $f"
        Copy-Item -ToSession $s -LiteralPath (Join-Path $repo $f) -Destination $guestRepo -Recurse -Force
    }
    foreach ($f in $loose) {
        $destination = [IO.Path]::Combine($guestWindows, $f.Substring($env:windir.Length + 1))
        Invoke-Command -Session $s { param($dir) New-Item -ItemType Directory -Force $dir | Out-Null } -ArgumentList ([IO.Path]::GetDirectoryName($destination))
        Copy-Item -ToSession $s -LiteralPath $f -Destination $destination -Force
    }
    "Copied $($folders.Count) driver folder(s) and $($loose.Count) other file(s)"
} finally {
    Remove-PSSession $s
}
Restart-VM -Name $Name -Force
"VM restarted. Check: powershell -File windows\vm-run.ps1 -Command 'Get-CimInstance Win32_VideoController | Select Name, Status'"
