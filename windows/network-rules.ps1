# Network rules of the Test Rig VM, set on its adapter from the host (the guest cannot change them):
# internet yes; this PC and your home network no. Run again after any change to the VM's adapter.
param([string]$Name = 'RatsTestRig')
$ErrorActionPreference = 'Stop'
$nic = Get-VMNetworkAdapter -VMName $Name
Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic | Remove-VMNetworkAdapterExtendedAcl

# every private, link-local and carrier range: the host (Default Switch gateway), your router, every PC at home
$private = '10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', '100.64.0.0/10'
$w = 10
foreach ($net in $private) {
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress $net -Weight $w
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Inbound -RemoteIPAddress $net -Weight $w
    $w++
}
# the two things the VM needs from the Default Switch gateway: an address (DHCP) and names (DNS)
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress '172.16.0.0/12' -Protocol UDP -RemotePort 53 -Weight 100 -Stateful $true
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress '172.16.0.0/12' -Protocol TCP -RemotePort 53 -Weight 101 -Stateful $true
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress '172.16.0.0/12' -Protocol UDP -RemotePort 67 -Weight 102 -Stateful $true
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Inbound -RemoteIPAddress '172.16.0.0/12' -Protocol UDP -LocalPort 68 -Weight 103
# IPv6: off for this adapter's local ranges (the Default Switch hands out none that route, block the rest)
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress 'fc00::/7' -Weight 20
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress 'fe80::/10' -Weight 21

Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic | Sort-Object Weight | Format-Table Direction, Action, RemoteIPAddress, Protocol, RemotePort, LocalPort, Weight -AutoSize
