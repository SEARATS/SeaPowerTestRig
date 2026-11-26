# Keeps a clean copy of the Test Rig VM's disk and puts it back (checkpoints do not work with GPU sharing).
#   powershell -ExecutionPolicy Bypass -File windows\clean-copy.ps1 -Save -Yes    make the current disk the clean copy
#   powershell -ExecutionPolicy Bypass -File windows\clean-copy.ps1 -Yes          put the clean copy back
# Save once Steam is signed in and Sea Power + Keel are installed; put it back after testing other authors' mods.
# Without -Yes it only says what it would do.
param([string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [switch]$Save, [switch]$Yes)
$ErrorActionPreference = 'Stop'
$disk = Join-Path $Root "$Name\$Name.vhdx"
$clean = Join-Path $Root "clean\$Name-clean.vhdx"
if (-not $Yes) {
    if ($Save) { "would copy $disk over $clean" } else { "would copy $clean over $disk (everything since the clean copy is lost)" }
    'nothing changed: pass -Yes'; exit 0
}
if ((Get-VM $Name).State -ne 'Off') { Stop-VM $Name -Force }
if ($Save) {
    New-Item -ItemType Directory -Force (Split-Path $clean) | Out-Null
    Copy-Item $disk $clean -Force; 'saved the current disk as the clean copy'
} else {
    if (-not (Test-Path $clean)) { throw "no clean copy at $clean (make one with -Save -Yes)" }
    Copy-Item $clean $disk -Force; 'disk put back to the clean copy'
}
Start-VM $Name
& (Join-Path $PSScriptRoot 'wait-ready.ps1') -Name $Name -Root $Root -Minutes 10
