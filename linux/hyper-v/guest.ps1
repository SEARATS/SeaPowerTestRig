# Run a command as tester in the installed rig, or open its interactive SSH shell.
[CmdletBinding(DefaultParameterSetName = 'Shell')]
param(
    [Parameter(Position=0)][string]$Name = 'RatsLinuxRig',
    [Parameter(Position=1)][string]$Root = (Join-Path $HOME 'RatsLinuxRig'),
    [Parameter(Position=2, ParameterSetName='Shell')][string]$Command,
    [Parameter(Position=3, ParameterSetName='Shell')][securestring[]]$PasswordInput,
    [Parameter(Mandatory, ParameterSetName='Connection')][switch]$ConnectionInfo
)
$ErrorActionPreference = 'Stop'
$nic = Get-VMNetworkAdapter -VMName $Name
$ip = $nic.IPAddresses | Where-Object { $_ -match '^\d+\.' } | Select-Object -First 1
if (!$ip) {
    $mac = $nic.MacAddress -replace '(..)(?!$)','$1-'
    $ip = Get-NetNeighbor -InterfaceAlias "vEthernet ($($nic.SwitchName))" -AddressFamily IPv4 |
        Where-Object { $_.LinkLayerAddress -eq $mac -and $_.State -in 'Reachable','Stale','Delay','Probe','Permanent' } |
        Select-Object -First 1 -ExpandProperty IPAddress
}
if (!$ip) { throw "No guest IPv4 address yet. Check the VMConnect console for $Name." }
$dir = (Get-Item -LiteralPath (Join-Path $Root $Name)).FullName
$argsSsh = @('-i', './tester_key', '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes',
    '-o','ConnectTimeout=8','-o','StrictHostKeyChecking=accept-new','-o',"HostKeyAlias=$Name",
    '-o','UserKnownHostsFile=./known_hosts', "tester@$ip")
if ($ConnectionInfo) {
    return [pscustomobject]@{ Directory = $dir; SshArguments = $argsSsh }
}
if ($Command) { $argsSsh += $Command }
# Relative SSH options keep a build path containing spaces intact on both
# Windows PowerShell 5.1 and PowerShell 7.
Push-Location -LiteralPath $dir
try {
    if ($PSBoundParameters.ContainsKey('PasswordInput')) {
        if (!$Command) { throw 'PasswordInput requires a guest command.' }
        $OutputEncoding = [Text.UTF8Encoding]::new($false, $true)
        $PasswordInput | ForEach-Object { [Net.NetworkCredential]::new('', $_).Password } | & ssh.exe -T @argsSsh
    } else {
        & ssh.exe @argsSsh
    }
    if ($LASTEXITCODE) { throw "Guest SSH exited with code $LASTEXITCODE." }
} finally { Pop-Location }
