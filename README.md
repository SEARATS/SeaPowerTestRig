# Sea Power: R.A.T.S. Test Rig

Build a Windows or Ubuntu test VM on a Windows Hyper-V host, or add the R.A.T.S. mod setup to an existing Linux Steam installation.

| | |
|---|---|
| Questions | [R.A.T.S. Discord](https://discord.gg/CzuHd4f8Yf): help, ideas, talk; the first place to ask |
| Version | `0.1.0` (unreleased) |
| Game | Sea Power 0.9.3, the current main version; Windows rig built and run with Keel 0.8.0 (2026-11-26), Linux rig run in a Linux VM (2026-11-28) |
| Needs | Windows: Windows 10/11 Pro, Enterprise or Education with Hyper-V, a graphics card Hyper-V can share. Linux: Steam with Proton |
| Also needs | Your own copy of Sea Power on your own Steam account; [Keel](https://steamcommunity.com/sharedfiles/filedetails/?id=3835527459) |
| Bug reports | [R.A.T.S. feedback board](https://hub.sewerlabs.dev/s/keel) |
| Source | R.A.T.S. Source License, see `LICENSE` |

## What you get

- Windows: a Hyper-V Windows 11 VM, installed unattended, with a share of your graphics card (GPU-P).
- Ubuntu Desktop on Hyper-V shares the host GPU and opens Steam in VMConnect. The rig configures Proton for Sea Power and installs BepInEx and the Keel starter on launch after the Workshop download.
- The VM reaches the internet only, not your home network or your PC (`-AllowLan` to change that).
- Steam and the Visual C++ runtime installed in the VM by script; git, Python and .NET 8 with `-Dev`.
- A clean copy of the VM's disk to go back to after testing other authors' mods.
- Linux: `rig.sh` puts BepInEx (official zip, hash checked) and Keel into the game under Proton, checks it, undoes it.
- A short test checklist and report format, so results from different PCs line up ([docs/testing.md](docs/testing.md)).
- A game driver for the VM (`windows\driver\`: start, Ignore the version question, screenshots, clicks, a test mission) and a step-by-step guide that people and AI agents (Claude, Codex) follow: [docs/agent-testing.md](docs/agent-testing.md).

## Install

| Your PC | Steps |
|---|---|
| Windows with a Windows guest | [Windows VM](docs/windows.md) |
| Existing Linux Steam installation | [Linux mod setup](docs/linux.md) |
| Windows with an Ubuntu guest | [Ubuntu Desktop VM, GPU sharing and Steam](docs/linux-vm.md) |

Short Windows version: one command in this folder; it checks Hyper-V and your rights first and says what to fix:

```powershell
powershell -ExecutionPolicy Bypass -File windows\setup.ps1 -Iso C:\path\to\Win11.iso
```

Short Linux version (Steam closed, so the script can set the launch option):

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
