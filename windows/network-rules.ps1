# Network rules of the Test Rig VM, set on its adapter from the host (the guest cannot change them):
# internet yes; this PC and your home network no. Run again after any change to the VM's adapter.
param([string]$Name = 'RatsTestRig', [switch]$AllowHostSsh)
$ErrorActionPreference = 'Stop'
$nic = Get-VMNetworkAdapter -VMName $Name
if ($AllowHostSsh -and $nic.SwitchName -ne 'Default Switch') {
    throw 'Host SSH requires the IPv4 gateway of the Default Switch.'
}
$gatewayIp = '172.16.0.0/12'
if ($nic.SwitchName -eq 'Default Switch') {
    $gateway = @(Get-NetIPAddress -InterfaceAlias "vEthernet ($($nic.SwitchName))" -AddressFamily IPv4 |
        Where-Object { $_.AddressState -eq 'Preferred' -and $_.IPAddress -notlike '169.254.*' })
    if ($gateway.Count -ne 1) { throw 'Could not identify the IPv4 gateway for the Hyper-V Default Switch.' }
    $gatewayIp = $gateway[0].IPAddress
}
Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic | Remove-VMNetworkAdapterExtendedAcl

# every private, link-local and carrier range: the host (Default Switch gateway), your router, every PC at home
$private = '10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16', '169.254.0.0/16', '100.64.0.0/10'
$w = 10
foreach ($net in $private) {
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress $net -Weight $w
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Inbound -RemoteIPAddress $net -Weight $w
    $w++
}
# Allow DHCP and DNS to the Default Switch gateway. Custom switches retain the private 172.x exception.
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress $gatewayIp -Protocol UDP -RemotePort 53 -Weight 100 -Stateful $true
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress $gatewayIp -Protocol TCP -RemotePort 53 -Weight 101 -Stateful $true
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Outbound -RemoteIPAddress $gatewayIp -Protocol UDP -LocalPort 68 -RemotePort 67 -Weight 102
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Inbound -RemoteIPAddress $gatewayIp -Protocol UDP -LocalPort 68 -RemotePort 67 -Weight 103
if ($AllowHostSsh) {
    Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Allow -Direction Inbound -RemoteIPAddress $gatewayIp -Protocol TCP -LocalPort 22 -Weight 110 -Stateful $true
}
# IPv6: off for this adapter's local ranges (the Default Switch hands out none that route, block the rest)
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress 'fc00::/7' -Weight 20
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Outbound -RemoteIPAddress 'fe80::/10' -Weight 21
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Inbound -RemoteIPAddress 'fc00::/7' -Weight 20
Add-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic -Action Deny -Direction Inbound -RemoteIPAddress 'fe80::/10' -Weight 21

Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic | Sort-Object Weight | Format-Table Direction, Action, RemoteIPAddress, Protocol, RemotePort, LocalPort, Weight -AutoSize
