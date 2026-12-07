# Changelog

## 0.1.0 (unreleased)

- Windows: Hyper-V VM built unattended by script, internet only, GPU sharing for any NVIDIA, AMD or Intel card.
- Windows: Steam and the Visual C++ runtime installed in the VM by script; dev tools with `-Dev`.
- Windows rigs reset using a differencing VHDX and the saved tester credential. Full retirement removes the VM, its disks, baselines and host credentials.
- Windows: `vm-desktop.ps1` runs a command on the VM's desktop.
- Windows: `setup.ps1` does the whole rig in one command and checks Hyper-V, rights and graphics card first.
- Ubuntu Hyper-V rigs now reset with a differencing VHDX. Full retirement includes saved baselines and credentials.
- Linux: `rig.sh` sets and removes the Steam launch option itself while Steam is closed.
- Linux: `rig.sh` installs, checks and undoes BepInEx (hash checked) and Keel's starter file under Proton.
- Test checklist and report format for testers.
- Windows: game driver for the VM (`windows/driver`: start, version question, screenshots, input, test mission); finds the game through Steam, any screen size.
- `docs/agent-testing.md`: the whole test round step by step, for people and AI agents.
- Linux: run in a Linux VM (Ubuntu 24.04, Proton): install, status, restore and a game start with Keel work.
- Linux: `restore` with Steam open now says to empty the launch option (it said to set it); the Steam check no longer matches other programs' command lines; a by-hand BepInEx's `changelog.txt` goes too.
- Linux: texts say Keel, not R.A.T.S. Keel; docs warn that a screensaver stalls the game's start.
