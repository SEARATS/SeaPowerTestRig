# Changelog

## v1.0.2 - 2026-12-08

- Windows and Ubuntu Hyper-V rigs now use a dedicated internal switch, Windows NAT, and persistent guest addresses. Setup tries `172.26.200.0/24` first and checks host routes for conflicts. Both guests can start directly from Hyper-V Manager without a launcher or scheduled network refresh. [Network setup and migration](docs/hyper-v-network.md)
- Existing Default Switch rigs can migrate without a rebuild. Migration removes each rig's v1.0.1 scheduled task, which could open a terminal window every minute. Ubuntu SSH uses the guest's reserved address.

[Tested configurations and results for v1.0.2](tests/results/v1.0.2.md)

## v1.0.1 - 2026-12-08

- Restricted Windows and Ubuntu Hyper-V rigs now refresh their DHCP and DNS rules when the Default Switch gateway changes. Ubuntu also refreshes its host SSH rule. Existing rigs can enroll without a rebuild. [Windows instructions](docs/windows.md#day-to-day) · [Ubuntu instructions](docs/linux-vm.md#day-to-day)
- The Ubuntu SSH helper checks the Default Switch DHCP lease against the VM adapter's MAC address when Windows retains several neighbor entries. This also helps the Steam readiness check and audio launcher connect to the current guest.

[Tested configurations and results for v1.0.1](tests/results/v1.0.1.md)

## v1.0.0 - 2026-12-08

### Windows and Ubuntu Hyper-V rigs

- GPU partitioning on Windows client hosts is experimental for both Windows and Ubuntu guests.
- `windows/setup.ps1` checks Hyper-V, permissions and GPU compatibility, then provisions a Windows 11 Pro guest with Steam and the Visual C++ runtime. GPU sharing requires a partitionable GPU and a compatible host driver. Use `windows/install-guest.ps1 -Dev` for optional development tools.
- `linux/hyper-v/build-vm.ps1` provisions an Ubuntu 26.04.1 Desktop guest with GPU sharing, Steam and GE-Proton. The guest prepares the Sea Power Proton profile and caches a checksum-verified BepInEx archive before Steam sign-in.
- Both rigs restrict private-network traffic by default. The Ubuntu guest allows SSH from the host gateway.
- Both rigs can save the guest disk and matching tester credential, then reset to that baseline with a fresh differencing VHDX. Full retirement removes the VM, its disks, saved baselines and host credentials.

### Existing Linux Steam installations

- `linux/rig.sh` installs checksum-verified BepInEx and Keel's starter under Proton, reports their status, and can restore the installation. It sets or removes Sea Power's launch option while Steam is closed.
- Steam detection ignores unrelated command lines. If Steam is open during restore, the script explains how to clear the launch option manually. Restore also removes the `changelog.txt` from a manual BepInEx install.
- The Linux guide uses the Workshop name **Keel** and documents a screen lock or screensaver that can stall startup.

### Testing tools and guides

- The Windows game driver finds Sea Power through Steam, handles the version prompt, captures screenshots, sends input and opens a test mission across screen sizes. `windows/vm-desktop.ps1` runs commands on the guest desktop. [Testing guide for people and AI agents](docs/agent-testing.md)
- All three setups share a mission checklist and report format. [Test checklist](docs/testing.md)

[Tested configurations and results for v1.0.0](tests/results/v1.0.0.md)
