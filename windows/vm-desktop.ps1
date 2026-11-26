# Runs a command on the Test Rig VM's signed-in desktop (a scheduled task in the interactive session), waits and prints
# what it wrote. For things that need the desktop: Steam, the game.
#   powershell -ExecutionPolicy Bypass -File windowsm-desktop.ps1 -Command "winget --version" [-TimeoutMin 20]
param([Parameter(Mandatory)][string]$Command, [string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [int]$TimeoutMin = 20)
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
Invoke-Command -VMName $Name -Credential $cred -ArgumentList $Command, $TimeoutMin -ScriptBlock {
    param($Command, $TimeoutMin)
    $dir = 'C:\rig-run'; New-Item -ItemType Directory -Force $dir | Out-Null
    $id = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $script = "$dir\$id.ps1"; $out = "$dir\$id.out"; $done = "$dir\$id.done"
    Set-Content $script -Encoding UTF8 -Value @"
`$ErrorActionPreference = 'Continue'
& { $Command } *> '$out'
"exit `$LASTEXITCODE" | Set-Content '$done'
"@
    $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
    $principal = New-ScheduledTaskPrincipal -UserId 'tester' -LogonType Interactive -RunLevel Highest
    Register-ScheduledTask -TaskName "run-$id" -Action $action -Principal $principal -Force | Out-Null
    Start-ScheduledTask -TaskName "run-$id"
    $until = (Get-Date).AddMinutes($TimeoutMin)
    while (-not (Test-Path $done) -and (Get-Date) -lt $until) { Start-Sleep -Seconds 2 }
    Unregister-ScheduledTask -TaskName "run-$id" -Confirm:$false
    if (Test-Path $out) { Get-Content $out -Raw }
    if (Test-Path $done) { Get-Content $done } else { "TIMEOUT after $TimeoutMin min" }
    Remove-Item $script, $out, $done -Force -ErrorAction SilentlyContinue
} | Out-String -Width 220
