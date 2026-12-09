# One-time migration of an existing rig. Finish with the same VM power state as at entry.
[CmdletBinding()]
param(
    [Parameter(Mandatory,Position=0)][ValidateSet('Windows','Ubuntu')][string]$Guest,
    [string]$Name, [string]$Root
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\rig-network.ps1"
. "$PSScriptRoot\network-task.ps1"
. "$PSScriptRoot\rig-disks.ps1"
$ubuntu = $Guest -eq 'Ubuntu'
$defaultName = if ($ubuntu) { 'RatsLinuxRig' } else { 'RatsTestRig' }
if (!$Name) { $Name = $defaultName }
if ($Name -match '^[ .]|[ .]$|[\[\]]' -or $Name.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
    throw 'Expected a single rig directory name.'
}
if (!$Root) { $Root = Join-Path $env:USERPROFILE $defaultName }

function Set-LegacyGuestNetwork {
    $cred = Import-Clixml -LiteralPath $credPath
    if ($cred -isnot [pscredential] -or $cred.UserName -ne 'tester') { throw 'Expected the saved tester credential for this rig.' }
    if ($ubuntu -and $restricted) { & $policy -Name $Name -AllowHostSsh | Out-Null }
    if ($vm.State -eq 'Off') { Start-VM -VM $vm }
    $ready = $false
    $until = (Get-Date).AddMinutes(3)
    do {
        try {
            if ($ubuntu) { & $ssh -Name $Name -Root $Root -Command 'true' }
            else { Invoke-Command -VMId $vm.Id -Credential $cred -ScriptBlock { $null = Get-NetAdapter } }
            $ready = $true
        } catch {
            if ((Get-Date) -ge $until) { throw }
            Start-Sleep -Seconds 3
        }
    } until ($ready)
    if ($ubuntu) {
        $mac = ($nic.MacAddress -replace '(..)(?!$)','$1:').ToLowerInvariant()
        if ($mac -notmatch '^(?:[a-f0-9]{2}:){5}[a-f0-9]{2}$') { throw 'Unexpected guest adapter MAC.' }
        $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\linux\hyper-v\set-guest-network.sh')).Replace("`r",'')
        $payload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($source))
        $command = "sudo -S -p '' -- bash -c 'printf %s $payload | base64 -d | bash -s -- $address $($network.Gateway) $dns $mac'"
        & $ssh -Name $Name -Root $Root -Command $command -PasswordInput $cred.Password
    } else {
        Invoke-Command -VMId $vm.Id -Credential $cred -FilePath "$PSScriptRoot\..\windows\set-guest-network.ps1" -ArgumentList $address,$network.Gateway,$dns
    }
}

function Move-RigNetwork {
    $vms = @(Get-VM -Name ([WildcardPattern]::Escape($Name)) | Where-Object Name -eq $Name)
    if ($vms.Count -ne 1) { throw "Expected one rig named $Name." }
    $vm = $vms[0]
    $adapters = @(Get-VMNetworkAdapter -VM $vm)
    if ($adapters.Count -ne 1) { throw 'Expected one rig network adapter.' }
    $nic = $adapters[0]
    if ($nic.SwitchName -notin 'Default Switch','SeaPowerTestRig') { throw 'This migration supports the rig Default Switch and an interrupted migration to SeaPowerTestRig.' }
    if ($vm.State -notin 'Off','Running') { throw 'Shut down or resume the rig before migration.' }
    $network = Get-RigNetwork
    $statePath = Get-RigPath (Join-Path (Join-Path $Root $Name) 'network-migration.json')
    $staged = if ([IO.File]::Exists($statePath)) { Read-RigJson $statePath }
    $rules = @(Get-VMNetworkAdapterExtendedAcl -VMNetworkAdapter $nic)
    $restricted = $rules.Count -gt 0
    if ($restricted -and @($rules | Where-Object { $_.Action -eq 'Deny' -and $_.Weight -in 10,11,12,13,14,20,21 }).Count -ne 14) {
        throw 'The adapter has a custom isolation policy. Review its rules before moving it.'
    }
    Unregister-RigNetworkTask $vm.Id
    $policy = Join-Path $PSScriptRoot '..\windows\network-rules.ps1'
    if ($nic.SwitchName -eq 'SeaPowerTestRig' -and !$staged) {
        if ($nic.Name -notlike "SeaPowerTestRig $($network.Base).*") { throw 'Missing guest address reservation on the dedicated switch.' }
        if ($restricted) { & $policy -Name $Name -AllowHostSsh:$ubuntu | Out-Null }
        return
    }
    $ssh = Join-Path $PSScriptRoot '..\linux\hyper-v\guest.ps1'
    $preferred = if ($ubuntu) { 11 } else { 10 }
    $address = Reserve-RigGuestAddress $nic $network $preferred
    $dns = $network.DnsServers -join ','
    $wasRunning = $vm.State -eq 'Running'
    if ($staged) {
        if ($staged.Adapter -ne $nic.Id -or $staged.Address -ne $address -or $staged.Guest -ne $Guest -or $staged.WasRunning -isnot [bool]) {
            throw 'Saved network migration does not match this VM, adapter, and address.'
        }
        $wasRunning = $staged.WasRunning
    }
    try {
        if (!$staged) {
            Set-LegacyGuestNetwork
            # After a shutdown, Ubuntu can already be using its new address on the old switch.
            # Record the completed guest step so a retry can finish through Hyper-V alone.
            Write-RigJson $statePath @{ Adapter=$nic.Id; Address=$address; Guest=$Guest; WasRunning=$wasRunning }
        }
        if ((Get-VM -Id $vm.Id).State -eq 'Running') { Stop-VM -VM $vm -Confirm:$false }
        if ($nic.SwitchName -ne 'SeaPowerTestRig') {
            Connect-VMNetworkAdapter -VMNetworkAdapter $nic -SwitchName 'SeaPowerTestRig'
        }
        if ($restricted) { & $policy -Name $Name -AllowHostSsh:$ubuntu | Out-Null }
        if ($wasRunning) { Start-VM -VM $vm }
        [IO.File]::Delete($statePath)
        "$Name uses $address/24, gateway $($network.Gateway), and DNS $dns."
    } finally {
        if (!$wasRunning -and (Get-VM -Id $vm.Id).State -eq 'Running') { Stop-VM -VM $vm -Confirm:$false }
    }
}

$credPath = if ($ubuntu) { Join-Path (Join-Path $Root $Name) 'tester.xml' } else { Join-Path $Root "$Name-credential.xml" }
# Share the credential lock with disk resets and password changes.
$lockPath = Get-RigPath "$credPath.lock"
$lock = [IO.FileStream]::new($lockPath,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
try { Move-RigNetwork } finally { $lock.Dispose() }
