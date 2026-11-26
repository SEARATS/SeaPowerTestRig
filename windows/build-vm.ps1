# Builds the R.A.T.S. Test Rig VM: a Hyper-V Windows 11 VM for testing Sea Power mods away from your own game.
#   powershell -ExecutionPolicy Bypass -File windows\build-vm.ps1 -Iso <Windows 11 ISO>
# Needs Windows Pro/Enterprise/Education with Hyper-V on, and your user in "Hyper-V Administrators" (or an admin window).
# Makes: <Root>\<Name> (VM + disk), an answer-file DVD, the VM account's password (encrypted for your Windows user only),
# the network rules. Starts the unattended Windows install and returns; wait-ready.ps1 tells when Windows is up.
param(
    [Parameter(Mandatory)][string]$Iso,
    [string]$Name = 'RatsTestRig',
    [string]$Root = (Join-Path $HOME 'RatsTestRig'),
    [int]$Cores = 6,
    # strings: "-File" hands "10GB" over as text, which a [long] parameter refuses
    [string]$Memory = '12GB',
    [string]$Disk = '150GB',
    [string]$Switch = 'Default Switch',
    # off by default: the VM reaches the internet only, not your home network or this PC
    [switch]$AllowLan
)
$ErrorActionPreference = 'Stop'
function ConvertTo-Bytes([string]$size) {
    if ($size -notmatch '^\s*(\d+)\s*(GB|MB)?\s*$') { throw "size not understood: $size (write it like 12GB)" }
    $n = [long]$Matches[1]
    if ($Matches[2] -eq 'MB') { $n * 1MB } elseif ($Matches[2] -eq 'GB') { $n * 1GB } else { $n }
}
# new names: the [string] parameters would turn the numbers back into text
$memBytes = ConvertTo-Bytes $Memory; $diskBytes = ConvertTo-Bytes $Disk
if (-not (Get-Command New-VM -ErrorAction SilentlyContinue)) {
    throw "Hyper-V is not on. In an admin PowerShell: Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All, then restart."
}
if (-not (Test-Path $Iso)) { throw "ISO not found: $Iso" }
if (Get-VM -Name $Name -ErrorAction SilentlyContinue) { throw "VM $Name already exists" }

$vmDir = Join-Path $Root $Name
New-Item -ItemType Directory -Force $vmDir | Out-Null

# The VM's own account: random password, never printed. DPAPI keeps it readable for this Windows user only;
# the other scripts use it for PowerShell Direct, which needs no network path into the VM.
$chars = [char[]]'abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
$bytes = New-Object byte[] 24
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$pw = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
New-Object pscredential('tester', (ConvertTo-SecureString $pw -AsPlainText -Force)) |
    Export-Clixml (Join-Path $Root "$Name-credential.xml")

# Answer file with this PC's time zone and keyboard, so the VM feels like the host
$xml = (Get-Content (Join-Path $PSScriptRoot 'autounattend.xml') -Raw).
    Replace('@@PASSWORD@@', $pw).
    Replace('@@TIMEZONE@@', (Get-TimeZone).Id).
    Replace('@@INPUTLOCALE@@', (Get-Culture).Name)
$pw = $null
$stage = Join-Path $env:TEMP ("rig-unattend-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $stage | Out-Null
Set-Content (Join-Path $stage 'autounattend.xml') $xml -Encoding UTF8
$xml = $null

# Answer-file DVD through Windows' own IMAPI2, so no extra tool is needed
$answerIso = Join-Path $vmDir 'unattend.iso'
$fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
$fsi.FileSystemsToCreate = 3   # ISO9660 + Joliet
$fsi.VolumeName = 'UNATTEND'
$fsi.Root.AddTree($stage, $false)
$stream = $fsi.CreateResultImage().ImageStream
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Runtime.InteropServices; using System.Runtime.InteropServices.ComTypes;
public static class IsoWriter {
    public static void Write(object comStream, string path) {
        IStream s = (IStream)comStream; byte[] buf = new byte[1 << 20]; IntPtr read = Marshal.AllocHGlobal(4);
        try { using (FileStream f = File.Create(path)) { while (true) { s.Read(buf, buf.Length, read); int n = Marshal.ReadInt32(read); if (n == 0) break; f.Write(buf, 0, n); } } }
        finally { Marshal.FreeHGlobal(read); }
    }
}
'@
[IsoWriter]::Write($stream, $answerIso)
Remove-Item $stage -Recurse -Force

$vhd = Join-Path $vmDir "$Name.vhdx"
New-VM -Name $Name -Generation 2 -MemoryStartupBytes $memBytes -Path $Root -NewVHDPath $vhd -NewVHDSizeBytes $diskBytes -SwitchName $Switch | Out-Null
# Checkpoints off: GPU sharing does not allow them; clean-copy.ps1 keeps a clean disk instead
Set-VM -Name $Name -ProcessorCount $Cores -StaticMemory -AutomaticCheckpointsEnabled $false -CheckpointType Disabled `
    -AutomaticStartAction Nothing -AutomaticStopAction ShutDown -Notes 'R.A.T.S. Test Rig: Sea Power test VM. Keep no secrets in it.'
Set-VMKeyProtector -VMName $Name -NewLocalKeyProtector
Enable-VMTPM -VMName $Name                                    # Windows 11 wants a TPM
# copying files in goes through PowerShell Direct; the guest service stays off so nothing of the host is shared by itself
Disable-VMIntegrationService -VMName $Name -Name 'Guest Service Interface' -ErrorAction SilentlyContinue
Add-VMDvdDrive -VMName $Name -Path $Iso
Add-VMDvdDrive -VMName $Name -Path $answerIso
$dvd = Get-VMDvdDrive -VMName $Name | Where-Object Path -eq $Iso
Set-VMFirmware -VMName $Name -FirstBootDevice $dvd -EnableSecureBoot On

if (-not $AllowLan) { & (Join-Path $PSScriptRoot 'network-rules.ps1') -Name $Name | Out-Null }

Start-VM -Name $Name
# The Windows DVD waits for "Press any key to boot from CD or DVD": press Enter through Hyper-V for the first seconds
$vmObj = Get-CimInstance -Namespace root\virtualization\v2 -ClassName Msvm_ComputerSystem -Filter "ElementName='$Name'"
$kbd = Get-CimAssociatedInstance -InputObject $vmObj -ResultClassName Msvm_Keyboard
1..12 | ForEach-Object { Invoke-CimMethod -InputObject $kbd -MethodName TypeKey -Arguments @{ keyCode = [uint32]13 } | Out-Null; Start-Sleep -Milliseconds 700 }
"VM $Name created and started. Windows installs by itself (15-45 min, restarts on its own)."
"Next: powershell -ExecutionPolicy Bypass -File windows\wait-ready.ps1 -Minutes 60"
