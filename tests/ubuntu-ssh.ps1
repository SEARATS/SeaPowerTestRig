# Exercise the normal SSH address selector without a running VM or an SSH connection.
$ErrorActionPreference = 'Stop'
$helper = Join-Path $PSScriptRoot '..\linux\hyper-v\guest.ps1'
$nic = [pscustomobject]@{ MacAddress='001122334455'; SwitchName='Default Switch'; IPAddresses=@('192.0.2.10') }
$neighbors = @()
$hostsLines = @()
function Get-VMNetworkAdapter { $nic }
function Get-NetNeighbor { $neighbors }
function Select-String($LiteralPath, $Pattern) {
    if ($LiteralPath -ne (Join-Path $env:SystemRoot 'System32\drivers\etc\hosts.ics')) { throw 'Unexpected lease file.' }
    $hostsLines | Microsoft.PowerShell.Utility\Select-String -Pattern $Pattern
}
function Assert-Address($Expected) {
    # The existing results directory stands in for the rig's key directory.
    $info = & $helper -Name results -Root $PSScriptRoot -ConnectionInfo
    if ($info.SshArguments[-1] -ne "tester@$Expected") { throw "Unexpected SSH destination: $($info.SshArguments[-1])" }
}
Assert-Address '192.0.2.10'
$nic.IPAddresses = @()
$neighbors = @(
    [pscustomobject]@{ IPAddress='192.0.2.11'; LinkLayerAddress='00-11-22-33-44-55'; State='Permanent' }
    [pscustomobject]@{ IPAddress='192.0.2.12'; LinkLayerAddress='AA-BB-CC-DD-EE-FF'; State='Reachable' }
)
Assert-Address '192.0.2.11'
$neighbors += [pscustomobject]@{ IPAddress='192.0.2.13'; LinkLayerAddress='00-11-22-33-44-55'; State='Permanent' }
$hostsLines = '192.0.2.11 rats-linux.mshome.net.example','192.0.2.12 rats-linux.mshome.net','192.0.2.13 rats-linux.mshome.net'
Assert-Address '192.0.2.13'
$hostsLines = @()
$neighbors[0].State = 'Reachable'
Assert-Address '192.0.2.11'
$neighbors[0].State = 'Permanent'
try { Assert-Address 'invalid'; throw 'Accepted ambiguous neighbors.' }
catch { if ($_ -notmatch 'Multiple possible addresses') { throw } }
$nic.SwitchName = 'SeaPowerTestRig'
$nic | Add-Member NoteProperty Name 'SeaPowerTestRig 172.26.200.11'
$nic.IPAddresses = @('192.0.2.10')
Assert-Address '172.26.200.11'
'PASS reserved static address, guest-reported IP, unique neighbor, hostname and MAC match, reachable neighbor, and ambiguity.'
