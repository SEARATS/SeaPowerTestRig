# The whole Windows rig in one go: checks, VM, Windows install, graphics card, Steam, then opens the VM's window.
#   powershell -ExecutionPolicy Bypass -File windows\setup.ps1 -Iso C:\path\to\Win11.iso
# Takes about an hour, most of it Windows installing itself; you can use your PC meanwhile.
# Every option of build-vm.ps1 works here too (-Memory, -Disk, -Root, -AllowLan ...), plus -Share for the graphics card.
param(
    [Parameter(Mandatory)][string]$Iso,
    [string]$Name = 'RatsTestRig',
    [string]$Root = (Join-Path $HOME 'RatsTestRig'),
    [string]$Memory = '12GB',
    [string]$Disk = '150GB',
    [double]$Share = 0.25,
    [switch]$AllowLan
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot

function Step([string]$title) { ''; "== $title ==" }

Step 'Checks'
$edition = (Get-CimInstance Win32_OperatingSystem).Caption
if ($edition -match 'Home') { throw "$edition has no Hyper-V: the rig needs Pro, Enterprise or Education" }
if (-not (Get-Command New-VM -ErrorAction SilentlyContinue)) {
    throw "Hyper-V is off. In a PowerShell window opened as administrator:`n  Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All`nthen restart and run this again."
}
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
# by the group's SID: its name is translated on German, French ... Windows
$hvAdmin = [bool](whoami /groups | Select-String 'S-1-5-32-578')
if (-not ($admin -or $hvAdmin)) {
    throw "Your user may not run Hyper-V. In a PowerShell window opened as administrator:`n  Add-LocalGroupMember -SID S-1-5-32-578 -Member `$env:USERNAME`nthen sign out and in, and run this again."
}
if (-not (Get-VMHostPartitionableGpu -ErrorAction SilentlyContinue)) {
    throw 'Hyper-V cannot share this graphics card (no GPU-P): the game would have no 3D in the VM.'
}
'Hyper-V, rights and graphics card: ok'

Step 'Building the VM'
& "$here\build-vm.ps1" -Iso $Iso -Name $Name -Root $Root -Memory $Memory -Disk $Disk -AllowLan:$AllowLan

Step 'Windows installs itself (15-45 min)'
& "$here\wait-ready.ps1" -Name $Name -Root $Root -Minutes 60
if ($LASTEXITCODE -ne 0) { throw 'Windows did not finish. Open the VM (windows\open-vm.ps1) and look; then run the remaining steps by hand (docs/windows.md).' }

Step 'Graphics card'
& "$here\gpu-setup.ps1" -Name $Name -Root $Root -Share $Share
& "$here\wait-ready.ps1" -Name $Name -Root $Root -Minutes 5 | Out-Null

Step 'Steam'
& "$here\install-guest.ps1" -Name $Name -Root $Root

Step 'Done'
& "$here\open-vm.ps1" -Name $Name
'The VM window is open. In it:'
'  1. Steam: sign in (best a second account in your Steam Family), install Sea Power'
'  2. Subscribe to R.A.T.S. Keel on the Workshop, run KeelSetup.exe from its folder'
'  3. Start the game: resolution 1920x1080, Mod Manager > tick Keel > Accept > Restart'
'  4. Shut the VM down and save the clean state: windows\clean-copy.ps1 -Save -Yes'
