# Waits until Windows in the Test Rig VM is installed and signed in (PowerShell Direct answers and the ready file exists).
param([string]$Name = 'RatsTestRig', [string]$Root = (Join-Path $HOME 'RatsTestRig'), [int]$Minutes = 40)
$cred = Import-Clixml (Join-Path $Root "$Name-credential.xml")
$until = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $until) {
    try {
        $r = Invoke-Command -VMName $Name -Credential $cred -ErrorAction Stop -ScriptBlock {
            [pscustomobject]@{ Ready = Test-Path C:\rig-ready.txt; Os = (Get-CimInstance Win32_OperatingSystem).Caption }
        }
        if ($r.Ready) { "READY: $($r.Os)"; exit 0 }
    } catch { }
    Start-Sleep -Seconds 20
}
"NOT READY after $Minutes min (VM state: $((Get-VM -Name $Name).State))"
exit 1
