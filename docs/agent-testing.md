# Testing Sea Power mods with the rig - for people and for AI agents (Claude, Codex ...)

How a change to a Sea Power mod is tested, from a fresh rig to a written result. Written so an AI agent can follow it step by step
without asking; people can follow it the same way. Each mod's repo adds its own part (its build, offline checks and log lines):
Keel's is `docs/how-to-test.md` in [SEARATS/RatsSeaPowerKeel](https://github.com/SEARATS/RatsSeaPowerKeel).

## Ground rules

- **Never test in the game you play.** Every game test runs in the rig: the Windows VM, or on Linux a second user with
  `linux/rig.sh`. Your own install stays untouched.
- **Rounds, not single changes**: implement everything, run the mod's offline checks until green, write one test plan, run it in
  one game session, write down every finding, fix them all, then the next round. A game start costs about a minute, a mission two more.
- **Count the game starts first.** A plan is written per game start (A, B, C ...), not per feature: everything one running game
  can show is checked in that game. Prepare with the game closed so the start already shows what a row needs.
- **No retry starts**: a row that fails is written down as seen; the fixes come after the whole plan.
- **Agents**: no game start, click or key press on a person's own PC without their OK in that moment. Inside the VM, the person's
  "test on your own" is the OK for the whole plan. Never type a person's passwords or Steam login; they sign in themselves.
- **No secrets in the VM**: no tokens, no SSH keys, no personal mail or Steam login you would not want there.
- **Other authors' mods are untrusted**: test them only in the VM, then put the clean copy back (`windows\clean-copy.ps1 -Yes`).

## 1. Set up the rig (once)

| Step | How |
|---|---|
| Windows VM | `powershell -ExecutionPolicy Bypass -File windows\setup.ps1 -Iso <Win11.iso>`: checks, VM, Windows, graphics card, Steam; about an hour ([windows.md](windows.md)) |
| Dev tools in the VM | `windows\install-guest.ps1 -Dev`: git, Python, .NET 8 |
| Steam in the VM | the person signs in (a second Steam account with Family Sharing keeps their PC's Steam signed in), installs Sea Power, subscribes to Keel |
| Clean copy | `windows\clean-copy.ps1 -Save -Yes` once Steam, the game and Keel are in. Saves the disk and tester credential together |
| Linux | `linux/rig.sh status / install / restore` ([linux.md](linux.md)); best as a second Linux user with its own Steam; screensaver and screen lock off |

From the host PC: `windows\vm-run.ps1 -Command "..."` runs a command in the VM (PowerShell Direct), `windows\vm-desktop.ps1 -Command "..."`
runs it on the signed-in desktop (everything that needs Steam or the game). `windows\open-vm.ps1` shows the VM's screen.

## 2. Before a game start

- The mod's offline checks are green (its repo says which).
- **Test plan**: a table `# / Check / Pass when`, plus *Before* (setup), *After* (put back) and the number of game starts. Every
  change of the round gets a row; each row names a mission that can reach it (a submarine row needs a submarine mission).
  Pass-when texts use the mod's own words. Plans and records stay out of the mod's public repo.
- **Put the build in**, game closed: copy the built files over the mod's Workshop folder in the VM
  (`steamapps\workshop\content\1286220\<item id>`) or its `StreamingAssets` folder; keep a copy of what you replace.
- Only the mods of the test switched on in Mods, plus Keel (and R.A.T.S. Rigging for R.A.T.S. code mods).

## 3. Drive the game (inside the VM)

`windows\driver\` holds the driver; copy it into the VM and run it there (it moves the real mouse):

| Command | Does |
|---|---|
| `game.ps1 start` | starts Sea Power from Steam, takes a picture of the version question and clicks Ignore, waits for the main menu, closes the News window |
| `game.ps1 ignore` | after a start made another way (Keel's Restart): click the version question |
| `game.ps1 mission` | Scenarios > Intro > 01 Red Sea Breakout, past the briefing, paused |
| `game.ps1 leave-mission` / `quit` | back to the main menu without saving / close the game window |
| `g.ps1 shot NAME [X Y W H]` | screenshot to `%TEMP%\sea-power-shots\s_NAME.png` (1920x1080 coordinates) |
| `g.ps1 click X Y` / `key esc` / `type TEXT` | input; refused unless the game is in front |
| `g.ps1 burst NAME N MS -After 'Keel] ...'` | N frames MS apart once a log line shows (animations) |

- The game folder is found through Steam; set `SEAPOWER_DIR` for a copy elsewhere.
- **Watch the log, not the clock**: `<Sea Power>\BepInEx\LogOutput.log` is new at every start; only the file written by this
  start counts. Match each line with its prefix (`Keel] ...`): logged changelogs can contain the same words.

| Log line | Means |
|---|---|
| `Keel] Game message box: <first words>` | a game message box is up now: shoot it, then click it |
| `The game's mod version dialog is shown with Keel's list.` | the version question is up: click Ignore |
| `Start-up load screen done` | the load screen ended; Keel starts mods next |
| `Started N plugin(s) in ... ms` | all code mods started |
| `Mods menu: Restart button and Reload follow-up ready.` | main menu is up and usable |

- Boxes that block a start: the version question (Ignore), a mod's own error box (OK), the News window (X). Look at a shot
  before waiting longer.
- Never click main-menu entries by a fixed position: mods add entries. Find them on a fresh shot. Esc does not leave a menu page:
  click its Back.
- Load missions only from a settled main menu; a load mid-mission or right after start can crash the game.
- The menu positions in the driver are for the 0.9.x menus at 16:9; after a game update check them on a shot first.

## 4. Record and put back

- Results: one row per check, GREEN / RED + what was seen (short, past tense), how many game starts were made.
- Read `BepInEx\Keel-report.txt` (every mod's state, line 1 = game build), `Keel-log.txt` (with times), the error count (lines
  starting `[Error` in `LogOutput.log`; Linux: `rig.sh status`).
- Things only real play reaches (damage, late contacts, campaign ends): write "not run", never claim them.
- A step this file or the plan got wrong is fixed in the same round.
- Put back what you changed (mod list, configs, replaced files) with the game closed: a running game writes its own mod list
  back when it closes. After other authors' mods: `windows\clean-copy.ps1 -Yes`.
- Report in the PR or on the [R.A.T.S. feedback board](https://hub.sewerlabs.dev): rig (Windows VM / Linux), game version, mod
  versions from Keel's report, the table. No screenshots with other people's names in them (Discord overlay, chats).
