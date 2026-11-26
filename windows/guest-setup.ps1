# Runs INSIDE the Test Rig VM (install-guest.ps1 sends it): Steam and the Visual C++ runtime from their official hosts,
# plus Python and git with -Dev for mod authors who build inside the VM. No winget: a fresh Windows does not have it ready.
param([switch]$Dev)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12,Tls13'
$dl = 'C:\rig-run\dl'; New-Item -ItemType Directory -Force $dl | Out-Null

function Get-File($url, $name) { $p = Join-Path $dl $name; Invoke-WebRequest -Uri $url -OutFile $p -UseBasicParsing; $p }
function Step($title, [scriptblock]$body) {
    try { & $body; "{0,-14} ok" -f $title } catch { "{0,-14} FAILED: {1}" -f $title, $_.Exception.Message }
}

Step 'Steam' {
    if (-not (Test-Path 'C:\Program Files (x86)\Steam\steam.exe')) {
        $f = Get-File 'https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe' 'SteamSetup.exe'
        Start-Process $f -ArgumentList '/S' -Wait
    }
}
Step 'VC++ runtime' {
    # without it Sea Power's UI library (Noesis.dll) fails to load and the game shows a blank screen
    if (-not (Test-Path (Join-Path $env:WINDIR 'System32/vcruntime140.dll'))) {
        $f = Get-File 'https://aka.ms/vs/17/release/vc_redist.x64.exe' 'vc_redist.x64.exe'
        Start-Process $f -ArgumentList '/install /quiet /norestart' -Wait
    }
}
if ($Dev) {
    Step 'git' {
        if (-not (Test-Path 'C:\Program Files\Git\cmd\git.exe')) {
            $rel = Invoke-RestMethod 'https://api.github.com/repos/git-for-windows/git/releases/latest' -Headers @{ 'User-Agent' = 'rats-test-rig' }
            $a = $rel.assets | Where-Object { $_.name -match '^Git-[\d.]+-64-bit\.exe$' } | Select-Object -First 1
            $f = Get-File $a.browser_download_url $a.name
            Start-Process $f -ArgumentList '/VERYSILENT /NORESTART /NOCANCEL /SP-' -Wait
        }
    }
    Step 'Python' {
        if (-not (Test-Path 'C:\Program Files\Python313\python.exe')) {
            $f = Get-File 'https://www.python.org/ftp/python/3.13.0/python-3.13.0-amd64.exe' 'python.exe'
            Start-Process $f -ArgumentList '/quiet InstallAllUsers=1 PrependPath=1 Include_test=0' -Wait
        }
    }
    Step '.NET 8 SDK' {
        if (-not (Test-Path 'C:\Program Files\dotnet\sdk')) {
            $f = Get-File 'https://aka.ms/dotnet/8.0/dotnet-sdk-win-x64.exe' 'dotnet-sdk.exe'
            Start-Process $f -ArgumentList '/install /quiet /norestart' -Wait
        }
    }
}
# a fresh Windows blocks every script; testers run the rig's helper scripts inside the VM too
# It sets the policy, then throws "overridden by a more specific scope" because this script itself runs with Bypass
try { Set-ExecutionPolicy RemoteSigned -Scope LocalMachine -Force } catch [System.Security.SecurityException] { }
Remove-Item $dl -Recurse -Force -ErrorAction SilentlyContinue
"{0,-14} {1}" -f 'steam.exe', (Test-Path 'C:\Program Files (x86)\Steam\steam.exe')
