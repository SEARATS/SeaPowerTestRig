# Sends guest-setup.ps1 into the Test Rig VM and runs it there: Steam and the Visual C++ runtime (-Dev: git, Python, .NET 8).
#   powershell -ExecutionPolicy Bypass -File windows\install-guest.ps1 [-Dev]
param([string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [switch]$Dev)
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
$s = $null
foreach ($attempt in 1..12) {
    try {
        $s = New-PSSession -VMName $Name -Credential $cred
        break
    } catch {
        if ($attempt -eq 12) { throw }
        Start-Sleep -Seconds 5
    }
}
try {
    Invoke-Command -Session $s { New-Item -ItemType Directory -Force C:\rig-run | Out-Null }
    Copy-Item -ToSession $s -Path (Join-Path $PSScriptRoot 'guest-setup.ps1') -Destination 'C:\rig-run\guest-setup.ps1' -Force
    Invoke-Command -Session $s -ArgumentList $Dev.IsPresent {
        param($dev)
        $guestArgs = @()
        if ($dev) { $guestArgs += '-Dev' }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\rig-run\guest-setup.ps1 @guestArgs
        if ($LASTEXITCODE -ne 0) { throw "Guest setup exited with code $LASTEXITCODE." }
    }
} finally { Remove-PSSession $s }

# Next: VM window open (windows\open-vm.ps1), sign in to Steam there, install Sea Power, then Keel (docs/windows.md).
