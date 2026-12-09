# Run in Windows PowerShell on a Hyper-V host. Only the new, diskless VM is modified.
$ErrorActionPreference = 'Stop'
$name = 'RigNetworkTest-' + [guid]::NewGuid().ToString('N')
$worker = Join-Path $PSScriptRoot '..\hyper-v\sync-network-rules.ps1'
$setup = Join-Path $PSScriptRoot '..\windows\network-rules.ps1'
. "$PSScriptRoot\..\hyper-v\network-task.ps1"
$vm = New-VM -Name $name -Generation 2 -NoVHD -SwitchName 'Default Switch'
try {
    $nic = Get-VMNetworkAdapter -VM $vm
    $target = @{ VMId=$vm.Id; AdapterId=[guid]($nic.Id.Split('\')[-1]) }
    $current = '192.0.2.1'
    function Get-NetIPAddress { [pscustomobject]@{ AddressState='Preferred'; IPAddress=$current } }
    function Get-Rules { Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic }
    function Assert-Policy([int]$Count) {
        $rules = @(Get-Rules)
        $exceptions = @($rules | Where-Object Action -eq Allow)
        if ($rules.Count -ne (15 + $Count) -or $exceptions.Count -ne $Count -or
            @($exceptions | Where-Object RemoteIPAddress -ne $current).Count -or
            !($rules | Where-Object { $_.Weight -eq 300 -and $_.RemoteIPAddress -eq '203.0.113.2' })) {
            throw "Unexpected ACLs after refresh to $current."
        }
    }
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -Weight 300 -RemoteIPAddress '203.0.113.2'
    & $worker @target -Configure
    Assert-Policy 4
    $current = '198.51.100.1'
    & $worker @target
    Assert-Policy 4
    & $worker @target -Configure -AllowHostSsh
    Assert-Policy 5

    # A healthy refresh must perform zero writes. Multiple preferred gateways must also leave ACLs intact.
    & {
        function Add-VMNetworkAdapterExtendedAcl { throw 'Unexpected add.' }
        function Remove-VMNetworkAdapterExtendedAcl { throw 'Unexpected removal.' }
        & $worker @target -AllowHostSsh
        function Get-NetIPAddress {
            foreach ($ip in '192.0.2.1','198.51.100.1') { [pscustomobject]@{ AddressState='Preferred'; IPAddress=$ip } }
        }
        try { & $worker @target -AllowHostSsh; throw 'Accepted an ambiguous gateway.' }
        catch { if ($_ -notmatch 'one preferred Default Switch gateway') { throw } }
    }

    $current = '203.0.113.1'
    & {
        function Add-VMNetworkAdapterExtendedAcl { throw 'Simulated interruption after revocation.' }
        try { & $worker @target -AllowHostSsh; throw 'Expected interruption.' }
        catch { if ($_ -notmatch 'Simulated interruption') { throw } }
    }
    if (@(Get-Rules | Where-Object Action -eq Allow).Count) { throw 'Stale exceptions survived revocation.' }
    & $worker @target -AllowHostSsh
    Assert-Policy 5

    # An administrator's different rule at a reserved weight must survive setup and polling.
    Get-Rules | Where-Object Weight -eq 101 | Remove-VMNetworkAdapterExtendedAcl
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Direction Outbound -Weight 101 -Action Deny -RemoteIPAddress '192.0.2.99'
    foreach ($configure in $true,$false) {
        try { & $worker @target -AllowHostSsh -Configure:$configure; throw 'Overwrote a custom rule.' }
        catch { if ($_ -notmatch 'in use by another rule') { throw } }
    }
    if (!(Get-Rules | Where-Object { $_.Weight -eq 101 -and $_.Action -eq 'Deny' })) { throw 'Lost the custom rule.' }

    Get-Rules | Remove-VMNetworkAdapterExtendedAcl
    & $worker @target -AllowHostSsh
    if (Get-Rules) { throw 'Restored a deliberately cleared policy.' }
    & $worker @target -Configure
    $current = '192.0.2.100'
    & $worker -VMId $vm.Id -AdapterId ([guid]::NewGuid())
    Disconnect-VMNetworkAdapter -VMNetworkAdapter $nic
    & $worker @target
    if (Get-Rules | Where-Object RemoteIPAddress -eq $current) { throw 'Changed rules on an unenrolled adapter or switch.' }
    Connect-VMNetworkAdapter -VMNetworkAdapter $nic -SwitchName 'Default Switch'
    & $setup -Name $name | Out-Null
    $taskName = "SeaPowerTestRig-Network-$($vm.Id)"
    $task = Get-ScheduledTask -TaskName $taskName
    if ($task.Triggers.Repetition.Interval -ne 'PT1M') { throw 'Missing one-minute refresh schedule.' }
    & $setup -Name $name -DisableAutoRefresh
    if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) { throw 'Disable left the task registered.' }
    'PASS Windows and Ubuntu rules, gateway change, idempotence, retry, custom ACLs, adapter scope, and enrollment.'
} finally {
    Unregister-RigNetworkTask $vm.Id
    Remove-VM -VM $vm -Force
}
