# R.A.T.S. Test Rig on Windows

A Hyper-V Windows 11 VM with a share of your graphics card. Built and set up by script; you sign in to Steam yourself.

## Before you start

| Requirement | Details |
|---|---|
| Windows host | Windows 10 or 11 Pro, Enterprise or Education with 64-bit Windows PowerShell 5.1 or higher. |
| System Performance | Minimum host sizing for one rig (planning estimate).<br>**CPU** — 6-core x64 processor in the Core i5-8600K or Ryzen 5 2600X class or faster, with SLAT and hardware virtualization enabled in firmware.<br>**RAM** — 24 GiB installed, budgeting 16 GiB for the Windows guest and 8 GiB for the host and Hyper-V.<br>**GPU** — Hyper-V-partitionable GPU. The guest needs DirectX 11 graphics at GTX 1650 or RX 480 performance with 4 GB of usable VRAM. Budget 16 GB of host VRAM for the default 25% share and verify what the driver exposes.<br>**Disk space** — Budget 175 GiB free on the build drive after downloading the Windows ISO. This allows the default 150 GiB VHDX to grow alongside the VM files. A clean copy needs additional space equal to the VHDX file size when saved. [Hyper-V hardware requirements](https://learn.microsoft.com/en-us/windows-server/virtualization/hyper-v/host-hardware-requirements) · [Sea Power requirements](https://store.steampowered.com/app/1286220/Sea_Power__Naval_Combat_in_the_Missile_Age/) |
| Hyper-V | In an administrator PowerShell window, run `Enable-WindowsOptionalFeature -Online -FeatureName Microsoft-Hyper-V-All`, then restart Windows. |
| Hyper-V permissions | In an administrator PowerShell window, run `Add-LocalGroupMember -SID S-1-5-32-578 -Member $env:USERNAME` to add your account to **Hyper-V Administrators**. Sign out of Windows and back in. You can also run the scripts from an elevated PowerShell window. |
| GPU driver | Install a recent NVIDIA, AMD or Intel display driver that supports GPU partitioning. Setup copies the matching driver files into the guest. |
| VM allocation | The builder defaults to 6 vCPUs, 12 GiB of static RAM and a dynamically growing 150 GiB VHDX. Pass `-Memory 16GB` to `windows\setup.ps1` or `windows\build-vm.ps1` to meet Sea Power's published RAM minimum. Use `-Disk 100GB` for a smaller virtual disk. |
| Installation media | Download an English x64 Windows 11 ISO containing Windows 11 Pro. Choose **Download Windows 11 Disk Image (ISO)** on [Microsoft's download page](https://www.microsoft.com/software-download/windows11). |

## Steps

All from PowerShell in the rig folder. Every script takes `-Name` (default `RatsTestRig`) and `-Root` (default `~\RatsTestRig`).

1. **Build**: `windows\build-vm.ps1 -Iso <path to ISO>`
   - Windows installs by itself, restarts once or twice; 15-45 minutes.
2. **Wait**: `windows\wait-ready.ps1 -Minutes 60` until it says READY.
3. **Graphics**: `windows\gpu-setup.ps1`
   - gives the VM a quarter of the card (`-Share 0.3` for a bit more; stay under 0.35).
   - after **every** graphics driver update on your PC: `windows\gpu-setup.ps1 -DriverOnly`.
4. **Steam**: `windows\install-guest.ps1` (`-Dev` adds git, Python, .NET 8 for building mods inside).
5. **Open the VM**: `windows\open-vm.ps1`
   - if a sign-in box for an "enhanced session" shows, close it: the basic view shows the desktop.
   - in the VM: start Steam, sign in, install Sea Power, subscribe to [Keel](https://steamcommunity.com/sharedfiles/filedetails/?id=3835527459).
   - run `KeelSetup.exe` from Keel's Workshop folder (Keel's [install steps](https://github.com/struckl/SeaPowerKeel/blob/main/docs/install.md)).
   - in the game: resolution to 1920x1080 in Options (the first start comes up at 1024x768), Mod Manager > tick Keel (and every mod you test) > Accept > Restart.
   - new subscriptions must be ticked in the Mod Manager: a line written into `usersettings.ini` by hand is not enough.
6. **Clean copy**: shut the VM down and run `windows\clean-copy.ps1 -Save -Yes`.

## Day to day

| Want | Do |
|---|---|
| Start / stop the VM | `Start-VM RatsTestRig` / `Stop-VM RatsTestRig` (it holds its RAM while it runs) |
| See its screen | `windows\open-vm.ps1` |
| Run a command in it from your PC | `windows\vm-run.ps1 -Command "..."` |
| The same on its desktop (Steam, the game) | `windows\vm-desktop.ps1 -Command "..."` |
| Back to the clean state | `windows\clean-copy.ps1 -Yes` (after other authors' mods, or when something looks wrong) |
| A new clean state (game update) | update in the VM, shut down, `windows\clean-copy.ps1 -Save -Yes` |
| Let it reach your home network | `build-vm.ps1 -AllowLan`, or remove the rules: `Get-VMNetworkAdapterExtendedAcl -VMName RatsTestRig \| Remove-VMNetworkAdapterExtendedAcl` |
| Rules back | `windows\network-rules.ps1` |
| Remove it all | `Stop-VM RatsTestRig -Force; Remove-VM RatsTestRig -Force`, then delete `~\RatsTestRig` |

## Steam account in the VM

- **Best: a second account in your [Steam Family](https://store.steampowered.com/families)**: it shares your copy, your main login stays out of the VM, and your PC's Steam stays signed in.
- Your main account in the VM signs your PC's Steam out, and the other way round ("This account logged in on another computer"); downloads in the VM stop each time.
- Either way, one copy plays on one machine at a time: not on your PC while the VM plays Sea Power.

## When it goes wrong

| Seen | Fix |
|---|---|
| `build-vm.ps1`: "Hyper-V is not on" | see Before you start |
| Access denied on any Hyper-V command | your user is not in "Hyper-V Administrators" yet (sign out and in after adding), or use an admin window. If not added to the group, run in admin Powershell: `Add-LocalGroupMember -SID S-1-5-32-578 -Member $env:USERNAME`, then sign out and in.|
| VM sits at "Press any key to boot from CD" | open it (`open-vm.ps1`) and press a key; then wait as normal |
| Game shows a black or blank window | `gpu-setup.ps1 -DriverOnly`; check the card in the VM: `vm-run.ps1 -Command "Get-CimInstance Win32_VideoController \| Select Name, Status"` |
| "GPU readback failed" message box | seen at 1024x768 while the Encyclopedia loaded; at 1920x1080 a mission ran fine |
| Game crashes on mission load ("code 43") | the share is too small: `gpu-setup.ps1 -Share 0.3` |
| PC freezes when the VM starts | the share is too big: `gpu-setup.ps1 -Share 0.25` or lower |
| `gpu-setup.ps1`: "no graphics card Hyper-V can share" | the card or driver has no GPU-P; the VM still runs, without 3D: not usable for the game |
