# Apply the selected rig's adapter rules once, and remove its legacy v1.0.1 refresh task.
param([string]$Name = 'RatsTestRig', [switch]$AllowHostSsh, [switch]$DisableAutoRefresh)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\..\hyper-v\network-task.ps1"
$vms = @(Get-VM -Name ([WildcardPattern]::Escape($Name)) | Where-Object Name -eq $Name)
if ($vms.Count -ne 1) { throw "Expected one VM named $Name." }
$vm = $vms[0]
Unregister-RigNetworkTask $vm.Id
if ($DisableAutoRefresh) { return }
$adapters = @(Get-VMNetworkAdapter -VM $vm)
if ($adapters.Count -ne 1) { throw "Expected one network adapter on $Name." }
$nic = $adapters[0]
$target = @{ VMId=$vm.Id; AdapterId=[guid]($nic.Id.Split('\')[-1]); AllowHostSsh=$AllowHostSsh }
& "$PSScriptRoot\..\hyper-v\sync-network-rules.ps1" @target -Configure
Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic | Sort-Object Weight |
    Format-Table Direction, Action, RemoteIPAddress, Protocol, RemotePort, LocalPort, Weight -AutoSize
