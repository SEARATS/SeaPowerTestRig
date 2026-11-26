# Sea Power: R.A.T.S. Test Rig

The same Sea Power test setup on every tester's PC: a Windows VM built by script, or one script for Linux, so mod tests stay away from your own game and give results we can compare.

| | |
|---|---|
| Questions | [R.A.T.S. Discord](https://discord.gg/CzuHd4f8Yf): help, ideas, talk; the first place to ask |
| Version | `0.1.0` (unreleased) |
| Game | Sea Power 0.9.3, the current main version; Windows rig built and run with Keel 0.8.0 (2026-11-26), Linux script checked offline |
| Needs | Windows: Windows 10/11 Pro, Enterprise or Education with Hyper-V, a graphics card Hyper-V can share. Linux: Steam with Proton |
| Also needs | Your own copy of Sea Power on your own Steam account; [R.A.T.S. Keel](https://steamcommunity.com/sharedfiles/filedetails/?id=3835527459) |
| Bug reports | [R.A.T.S. feedback board](https://hub.sewerlabs.dev/s/keel) |
| Source | R.A.T.S. Source License, see `LICENSE` |

## What you get

- Windows: a Hyper-V Windows 11 VM, installed unattended, with a share of your graphics card (GPU-P).
- The VM reaches the internet only, not your home network or your PC (`-AllowLan` to change that).
- Steam and the Visual C++ runtime installed in the VM by script; git, Python and .NET 8 with `-Dev`.
- A clean copy of the VM's disk to go back to after testing other authors' mods.
- Linux: `rig.sh` puts BepInEx (official zip, hash checked) and Keel into the game under Proton, checks it, undoes it.
- A short test checklist and report format, so results from different PCs line up ([docs/testing.md](docs/testing.md)).

## Install

| Your PC | Steps |
|---|---|
| Windows | [docs/windows.md](docs/windows.md): about 1 hour, most of it waiting |
| Linux | [docs/linux.md](docs/linux.md): about 5 minutes |

Short Windows version (PowerShell in this folder, your user in "Hyper-V Administrators"):

```powershell
powershell -ExecutionPolicy Bypass -File windows\build-vm.ps1 -Iso C:\path\to\Win11.iso
powershell -ExecutionPolicy Bypass -File windows\wait-ready.ps1 -Minutes 60
powershell -ExecutionPolicy Bypass -File windows\gpu-setup.ps1
powershell -ExecutionPolicy Bypass -File windows\install-guest.ps1
powershell -ExecutionPolicy Bypass -File windows\open-vm.ps1
```

Short Linux version:

```bash
./linux/rig.sh status
./linux/rig.sh install
```

## Keep in mind

- One Sea Power copy plays on one PC at a time: while the VM runs the game on your account, you cannot play it at the same time.
- Windows in the VM runs unactivated (a watermark); Microsoft's terms want a licence for it.
- Keep no secrets in the VM: no password manager, no mail, no personal Steam login you would not want in a test machine.

## Credits and license

- BepInEx (LGPL-2.1) is downloaded from its own GitHub release, never shipped here.
- R.A.T.S. Source License, see `LICENSE`.
