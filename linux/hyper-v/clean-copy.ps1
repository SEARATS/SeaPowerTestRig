<#
.SYNOPSIS
Preview, save or restore an offline Linux rig disk and password, or retire the rig.
.DESCRIPTION
Run as the Windows user who built the rig. Omit -Yes to preview. Shut down Ubuntu
before applying an operation. Restore uses the latest complete save for this VM ID.
.EXAMPLE
.\linux\hyper-v\clean-copy.ps1 -Name RatsLinuxRig -Save -Yes
.EXAMPLE
.\linux\hyper-v\clean-copy.ps1 -Name RatsLinuxRig -Restore -Yes
.EXAMPLE
.\linux\hyper-v\clean-copy.ps1 -Name RatsLinuxRig -Remove
#>
[CmdletBinding(DefaultParameterSetName='Restore')]
param(
    [ValidatePattern('^[a-zA-Z0-9][a-zA-Z0-9_-]{0,62}$')][string]$Name = 'RatsLinuxRig',
    [string]$Root,
    [Parameter(ParameterSetName='Save',Mandatory)][switch]$Save,
    [Parameter(ParameterSetName='Restore')][switch]$Restore,
    [Parameter(ParameterSetName='Remove',Mandatory)][switch]$Remove,
    [guid]$VMId,
    [switch]$Yes
)
$ErrorActionPreference = 'Stop'

# Reject junctions and symlinks in managed paths, including their ancestors.
function Get-PlainPath([string]$Path) {
    $provider = $null
    $drive = $null
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
    if ($provider.Name -ne 'FileSystem') { throw "Expected a Windows filesystem path: $Path." }
    for ($p = $full; $p; $p = [IO.Path]::GetDirectoryName($p)) {
        if ((Test-Path -LiteralPath $p) -and
            ((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Expected a direct filesystem path. Found a link at $p."
        }
    }
    $full
}

$vm = Get-VM -Name $Name
if (@($vm).Count -ne 1) { throw "Expected exactly one registered VM named $Name." }
if ($VMId -and $VMId -ne $vm.Id) { throw "VM ID mismatch. Hyper-V reports $($vm.Id) for $Name." }
$id = $vm.Id
$dir = if ($Root) { Get-PlainPath (Join-Path $Root $Name) } else { Get-PlainPath $vm.ConfigurationLocation }
$infoPath = Get-PlainPath (Join-Path $dir 'build-info.json')
$info = $null
$copy = $null
if (Test-Path -LiteralPath $infoPath) { $info = Get-Content -LiteralPath $infoPath -Raw -Encoding UTF8 | ConvertFrom-Json }
if ($info.VMId) {
    if ([guid]$info.VMId -ne $id) { throw "Build directory belongs to a different VM: $dir." }
} elseif ($dir -ne $vm.ConfigurationLocation -or [IO.Path]::GetFileName($dir) -ne $Name) {
    throw 'This older build has no recorded VM ID. Use its registered configuration directory.'
}
$cred = Get-PlainPath (Join-Path $dir 'tester.xml')
$key = Get-PlainPath (Join-Path $dir 'tester_key')
$credential = Import-Clixml -LiteralPath $cred
if (!(Test-Path -LiteralPath $key -PathType Leaf) -or $credential -isnot [pscredential] -or $credential.UserName -cne 'tester') {
    throw "Expected the Linux rig SSH key and tester credential in $dir."
}
$drives = @(Get-VMHardDiskDrive -VM $vm)
if ($drives.Count -ne 1 -or !$drives[0].Path -or (Get-VMSnapshot -VM $vm)) {
    throw 'Clean copy requires one file-backed disk and no Hyper-V checkpoints.'
}
$disk = Get-PlainPath $drives[0].Path
$vhd = Get-VHD -Path $disk
if ($vhd.VhdFormat -ne 'VHDX' -or $vhd.ParentPath -or $drives[0].SupportPersistentReservations) {
    throw "Expected a standalone, unshared VHDX at $disk."
}
$vault = Get-PlainPath (Join-Path (Split-Path $dir -Parent) "clean\$id")
"VM: $Name ($id), $($vm.State)"
"Attached disk: $disk"
"Guest credential: $cred"
"Clean copies: $vault"

if ($Save) {
    $generation = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')
    $copy = Join-Path $vault $generation
    "Save disk and credential to $copy"
} elseif ($Remove) {
    $files = @(
        if ([IO.Path]::GetDirectoryName($disk) -eq $dir) { $disk }
        foreach ($leaf in 'installer.iso','tester.xml','tester_key','tester_key.pub','known_hosts','build-info.json') {
            $path = Get-PlainPath (Join-Path $dir $leaf)
            if (Test-Path -LiteralPath $path -PathType Leaf) { $path }
        }
    )
    if ($info.SourceIso -and $files -contains $info.SourceIso) { throw 'Removal list includes the source ISO.' }
    "Unregister VM $id and delete these rig files:"
    $files
    if ($files -notcontains $disk) { "Retain the attached disk outside the build directory: $disk" }
    if (!$VMId -and $Yes) { throw "Retirement requires -VMId $id from the preview." }
} else {
    if (Test-Path -LiteralPath $vault) {
        $copy = Get-ChildItem -LiteralPath $vault -Directory | Where-Object {
            $_.Name -match '^\d{8}T\d{13}Z$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'manifest.json'))
        } | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
    }
    if (!$copy) { throw "No complete clean copy in $vault. Save one first with -Save -Yes." }
    $copy = Get-PlainPath $copy
    "Restore $copy over the attached disk and credential. Changes since that save will be lost."
}
if (!$Yes) {
    if ($Remove) { "Preview only. Shut down Ubuntu and add -VMId $id -Yes to retire this VM." }
    else { 'Preview only. Shut down Ubuntu and pass -Yes to apply.' }
    return
}

function Assert-OfflineDisk {
    $current = Get-VM -Id $id
    $attached = @(Get-VMHardDiskDrive -VM $current)
    if ($current.Name -ne $Name -or $current.State -ne 'Off' -or $attached.Count -ne 1 -or
        $attached[0].Path -ne $disk -or (Get-VMSnapshot -VM $current) -or (Get-VHD -Path $disk).Attached) {
        throw "Shut down $Name cleanly and verify its registered disk before continuing."
    }
}

# Check other registrations and their checkpoint chains before replacing or
# deleting a disk. A differencing child can depend on an otherwise offline VHDX.
function Assert-PrivateMedia {
    foreach ($other in Get-VM | Where-Object Id -ne $id) {
        $attachments = @(Get-VMHardDiskDrive -VM $other)
        $dvds = @(Get-VMDvdDrive -VM $other)
        foreach ($snap in Get-VMSnapshot -VM $other) {
            $attachments += @(Get-VMHardDiskDrive -VMSnapshot $snap)
            $dvds += @(Get-VMDvdDrive -VMSnapshot $snap)
        }
        foreach ($attachment in $attachments) {
            for ($p = $attachment.Path; $p; $p = (Get-VHD -Path $p).ParentPath) {
                if ((Get-PlainPath $p) -eq $disk -and (!$Remove -or $files -contains $disk)) {
                    throw "VM $($other.Name) also uses $disk."
                }
            }
        }
        if ($Remove -and ($dvds | Where-Object { $files -contains $_.Path })) {
            throw "VM $($other.Name) also uses this rig's installation media."
        }
    }
}

Assert-OfflineDisk
$lock = [IO.FileStream]::new((Get-PlainPath "$cred.lock"), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite,
    [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
try {
    $pending = Get-PlainPath "$cred.pending"
    if (Test-Path -LiteralPath $pending) { throw 'Resolve the pending change with change-guest-password.ps1 -Resume first.' }
    if ($Save) {
        $null = [IO.Directory]::CreateDirectory($vault)
        $null = New-Item -ItemType Directory -Path $copy
        $savedDisk = Join-Path $copy 'disk.vhdx'
        $savedCred = Join-Path $copy 'tester.xml'
        $manifest = Join-Path $copy 'manifest.json'
        try {
            $reader = [IO.File]::Open($disk, 'Open', 'Read', 'Read')
            try { [IO.File]::Copy($disk, $savedDisk) } finally { $reader.Dispose() }
            [IO.File]::Copy($cred, $savedCred)
            'Disk and credential copied. Computing SHA-256 checksums.'
            [ordered]@{
                VMId = $id.ToString()
                DiskId = [string]$vhd.DiskIdentifier
                DiskSHA256 = (Get-FileHash -LiteralPath $savedDisk).Hash
                CredentialSHA256 = (Get-FileHash -LiteralPath $savedCred).Hash
            } | ConvertTo-Json | Set-Content -LiteralPath "$manifest.tmp" -Encoding UTF8
            [IO.File]::Move("$manifest.tmp", $manifest)
        } catch {
            foreach ($file in $savedDisk,$savedCred,"$manifest.tmp") { [IO.File]::Delete($file) }
            [IO.Directory]::Delete($copy)
            throw
        }
        "Saved clean copy: $copy"
    } elseif ($Remove) {
        Assert-PrivateMedia
        Assert-OfflineDisk
        Remove-VM -VM (Get-VM -Id $id) -Force
        foreach ($file in $files) {
            try { [IO.File]::Delete($file) }
            catch { throw "VM $id was unregistered. Deletion stopped at $file. Review the remaining files in $dir. $_" }
        }
    } else {
        $record = Get-Content -LiteralPath (Get-PlainPath (Join-Path $copy 'manifest.json')) -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($record.VMId -ne $id.ToString() -or $record.DiskId -ne [string]$vhd.DiskIdentifier) {
            throw 'The clean copy belongs to a different VM or virtual disk.'
        }
        Assert-PrivateMedia
        $token = [guid]::NewGuid()
        $tempDisk = "$disk.$token.tmp"
        $tempCred = "$cred.$token.tmp"
        try {
            [IO.File]::Copy((Get-PlainPath (Join-Path $copy 'tester.xml')), $tempCred)
            [IO.File]::Copy((Get-PlainPath (Join-Path $copy 'disk.vhdx')), $tempDisk)
            'Verifying SHA-256 checksums before replacing the disk and credential.'
            if ((Get-FileHash -LiteralPath $tempDisk).Hash -ne $record.DiskSHA256 -or
                (Get-FileHash -LiteralPath $tempCred).Hash -ne $record.CredentialSHA256) {
                throw 'Clean-copy checksum mismatch. Restore stopped before replacing the disk.'
            }
            Assert-OfflineDisk
            # The password helper can reconcile .pending if the host loses power
            # between the two atomic replacements.
            [IO.File]::Move($tempCred, $pending)
            try { [IO.File]::Replace($tempDisk, $disk, [NullString]::Value) }
            catch { [IO.File]::Delete($pending); throw }
            [IO.File]::Replace($pending, $cred, [NullString]::Value)
        } finally {
            [IO.File]::Delete($tempCred)
            [IO.File]::Delete($tempDisk)
        }
        "Restored clean copy: $copy"
    }
} finally { $lock.Dispose() }
if ($Remove) {
    foreach ($path in (Join-Path $dir 'Virtual Machines'),(Join-Path $dir 'Snapshots'),$dir) {
        if ([IO.Directory]::Exists((Get-PlainPath $path)) -and !(Get-ChildItem -LiteralPath $path -Force)) {
            [IO.Directory]::Delete($path)
        }
    }
    "Retired $Name ($id)."
    if (Test-Path -LiteralPath $dir) { "Additional files retained in $dir." }
}
