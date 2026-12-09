# Run inside a newly provisioned or migrating single-adapter Windows rig.
param([Parameter(Mandatory)][ipaddress]$Address, [Parameter(Mandatory)][ipaddress]$Gateway, [Parameter(Mandatory)][string]$Dns)
$ErrorActionPreference = 'Stop'
$nics = @(Get-NetAdapter | Where-Object HardwareInterface)
if ($nics.Count -ne 1) { throw 'Expected one hardware network adapter inside the Windows guest.' }
$index = $nics[0].ifIndex
$servers = @($Dns.Split(',') | ForEach-Object { ([ipaddress]::Parse($_)).IPAddressToString })
Set-NetIPInterface -InterfaceIndex $index -AddressFamily IPv4 -Dhcp Disabled
Get-NetRoute -InterfaceIndex $index -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
    Where-Object NextHop -ne $Gateway.IPAddressToString | Remove-NetRoute -Confirm:$false
Get-NetIPAddress -InterfaceIndex $index -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -ne $Address.IPAddressToString -or $_.PrefixLength -ne 24 } | Remove-NetIPAddress -Confirm:$false
if (!(Get-NetIPAddress -InterfaceIndex $index -IPAddress $Address.IPAddressToString -ErrorAction SilentlyContinue)) {
    $null = New-NetIPAddress -InterfaceIndex $index -IPAddress $Address.IPAddressToString -PrefixLength 24
}
if (!(Get-NetRoute -InterfaceIndex $index -DestinationPrefix '0.0.0.0/0' -NextHop $Gateway.IPAddressToString -ErrorAction SilentlyContinue)) {
    $null = New-NetRoute -InterfaceIndex $index -DestinationPrefix '0.0.0.0/0' -NextHop $Gateway.IPAddressToString
}
Set-DnsClientServerAddress -InterfaceIndex $index -ServerAddresses $servers
