# Sends guest-setup.ps1 into the Test Rig VM and runs it there: Steam and the Visual C++ runtime (-Dev: git, Python, .NET 8).
#   powershell -ExecutionPolicy Bypass -File windows\install-guest.ps1 [-Dev]
param([string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [switch]$Dev)
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
$s = New-PSSession -VMName $Name -Credential $cred
try {
    Invoke-Command -Session $s { New-Item -ItemType Directory -Force C:\rig-run | Out-Null }
    Copy-Item -ToSession $s -Path (Join-Path $PSScriptRoot 'guest-setup.ps1') -Destination 'C:\rig-run\guest-setup.ps1' -Force
    Invoke-Command -Session $s -ArgumentList $Dev.IsPresent {
        param($dev)
        & powershell -NoProfile -ExecutionPolicy Bypass -File C:\rig-run\guest-setup.ps1 @(if ($dev) { '-Dev' })
    }
} finally { Remove-PSSession $s }
''
'Next: open the VM (windows\open-vm.ps1), sign in to Steam there, install Sea Power, then Keel (docs/windows.md).'
