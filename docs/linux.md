# R.A.T.S. Test Rig on Linux

Sea Power is a Windows game; on Linux it runs through Steam's Proton. `linux/rig.sh` adds BepInEx and R.A.T.S. Keel to it and takes them out again.

## Before you start

- Steam (native or Flatpak) with Sea Power installed; Proton picked in Steam if Sea Power does not start by itself.
- Start the game once without mods, so you know it runs.
- Subscribe to [R.A.T.S. Keel](https://steamcommunity.com/sharedfiles/filedetails/?id=3835527459), start the game, switch Keel on in Mods, close the game.
- `curl`, `sha256sum` and one of `unzip`, `bsdtar` or `python3` (most distros have them).

## Steps

1. `chmod +x linux/rig.sh`
2. `./linux/rig.sh status`: finds the game and Keel in every Steam library.
3. `./linux/rig.sh install`:
   - downloads BepInEx 5.4.23.2 from its GitHub release and checks it against the same pinned hash as KeelSetup.exe;
   - copies Keel's starter file into `BepInEx/plugins`.
4. Steam > Sea Power > Properties > Launch Options: `WINEDLLOVERRIDES="winhttp=n,b" %command%`
   - without it Proton never loads BepInEx; Steam keeps this setting itself, the script cannot set it while Steam runs.
5. Start the game, restart once (Keel puts its takeover in place at the first start).
6. Ctrl+Shift+K shows Keel's report; `./linux/rig.sh status` counts error lines in the log.

## Undo

- `./linux/rig.sh restore`: Keel's files out, BepInEx moved aside to `BepInEx.rig-off-<date>` (not deleted), the files the zip added next to the game removed.
- Remove the launch option in Steam.

## Keeping tests apart from your own game

A VM with a real graphics card on Linux needs a second card passed through (VFIO); most testers will not have one. Lighter ways:

| Way | How |
|---|---|
| Restore after testing | `rig.sh restore`; your own mods' settings stay in the moved folder |
| A second Linux user | its own Steam, own game files, own Proton prefix; only the drive is shared |

## Known

- Keel's Mods menu *Restart* starts the game without the launch option on Linux: start it from Steam instead ([Keel issue 4](https://github.com/struckl/SeaPowerKeel/issues/4)).
- One player ran Keel this way on 2026-11-10; this script has been checked offline, a tester run on Linux is still open.
