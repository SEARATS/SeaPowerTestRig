# Waits until Windows in the Test Rig VM is installed and signed in (PowerShell Direct answers and the ready file exists).
param([string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [int]$Minutes = 40)
$ErrorActionPreference = 'Stop'
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
Get-VM -Name $Name | Out-Null
$until = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $until) {
    try {
        $r = Invoke-Command -VMName $Name -Credential $cred -ErrorAction Stop -ScriptBlock {
            [pscustomobject]@{ Ready = Test-Path C:\rig-ready.txt; Os = (Get-CimInstance Win32_OperatingSystem).Caption }
        }
        if ($r.Ready) { "READY: $($r.Os)"; exit 0 }
    } catch { $lastError = $_.Exception.Message }
    Start-Sleep -Seconds 20
}
"NOT READY after $Minutes min (VM state: $((Get-VM -Name $Name).State))"
if ($lastError) { "Last PowerShell Direct error: $lastError" }
exit 1
