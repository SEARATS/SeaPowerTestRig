# Runs a command inside the Test Rig VM from this PC (PowerShell Direct: no network path needed).
#   powershell -ExecutionPolicy Bypass -File windows\vm-run.ps1 -Command "Get-Process | Select -First 3"
param([Parameter(Mandatory)][string]$Command, [string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'))
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
Invoke-Command -VMName $Name -Credential $cred -ScriptBlock ([scriptblock]::Create($Command)) | Out-String -Width 200
