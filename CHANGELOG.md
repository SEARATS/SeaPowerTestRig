# Changelog

## 0.1.0 (unreleased)

- Windows: Hyper-V VM built unattended by script, internet only, GPU sharing for any NVIDIA, AMD or Intel card.
- Windows: Steam and the Visual C++ runtime installed in the VM by script; dev tools with `-Dev`.
- Windows: clean copy of the VM's disk, save and put back.
- Windows: `vm-desktop.ps1` runs a command on the VM's desktop.
- Windows: `setup.ps1` does the whole rig in one command and checks Hyper-V, rights and graphics card first.
- Linux: `rig.sh` sets and removes the Steam launch option itself while Steam is closed.
- Linux: `rig.sh` installs, checks and undoes BepInEx (hash checked) and Keel's starter file under Proton.
- Test checklist and report format for testers.
