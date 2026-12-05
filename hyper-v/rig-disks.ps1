# Host-side disk lifecycle shared by the rig-specific entry points (Windows PowerShell 5.1).
function Get-RigPath([string]$Path) {
    $provider = $null
    $drive = $null
    $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path,[ref]$provider,[ref]$drive)
    if ($provider.Name -ne 'FileSystem') { throw "Expected a filesystem path: $Path" }
    for ($p = $full; $p; $p = [IO.Path]::GetDirectoryName($p)) {
        $item = Get-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw "Linked path: $p" }
    }
    $full
}

function Read-RigJson($Path) {
    Get-Content -LiteralPath (Get-RigPath $Path) -Raw -Encoding UTF8 | ConvertFrom-Json
}

function Write-RigJson($Path,$Record) {
    $temp = Get-RigPath "$Path.tmp"
    [IO.File]::WriteAllText($temp,($Record | ConvertTo-Json -Depth 5))
    if ([IO.File]::Exists($Path)) { [IO.File]::Replace($temp,$Path,[NullString]::Value) }
    else { [IO.File]::Move($temp,$Path) }
}

function Get-RigDrive($VM) {
    $drives = @(Get-VMHardDiskDrive -VM $VM)
    if ($drives.Count -ne 1 -or !$drives[0].Path -or $drives[0].SupportPersistentReservations -or (Get-VMSnapshot -VM $VM)) {
        throw 'Expected one private VHDX and no Hyper-V checkpoints.'
    }
    $drives[0]
}

function Assert-RigOffline($VM,$Path) {
    $current = Get-VM -Id $VM.Id
    if ($current.State -ne 'Off' -or (Get-RigDrive $current).Path -ne $Path -or (Get-VHD -Path $Path).Attached) {
        throw "Shut down $($VM.Name) and verify its disk attachment before continuing."
    }
}

function Assert-RigPrivate($Id,[string[]]$Files) {
    foreach ($other in Get-VM | Where-Object Id -ne $Id) {
        $drives = @(Get-VMHardDiskDrive -VM $other)
        $dvds = @(Get-VMDvdDrive -VM $other)
        foreach ($snap in Get-VMSnapshot -VM $other) {
            $drives += @(Get-VMHardDiskDrive -VMSnapshot $snap)
            $dvds += @(Get-VMDvdDrive -VMSnapshot $snap)
        }
        foreach ($drive in $drives) {
            for ($p = $drive.Path; $p; $p = (Get-VHD -Path $p).ParentPath) {
                if ($Files -contains (Get-RigPath $p)) { throw "$p is also used by $($other.Name)." }
            }
        }
        foreach ($dvd in $dvds) {
            if ($dvd.Path -and $Files -contains (Get-RigPath $dvd.Path)) { throw "$($other.Name) uses $($dvd.Path)." }
        }
    }
}

function Get-RigGenerations($Vault) {
    if (Test-Path -LiteralPath $Vault) {
        Get-ChildItem -LiteralPath $Vault -Directory | Where-Object {
            $_.Name -match '^\d{8}T\d{13}Z$' -and [IO.File]::Exists((Get-RigPath (Join-Path $_.FullName 'manifest.json')))
        } | Sort-Object Name -Descending
    }
}

function Invoke-RigBaseline($VM,$Dir,$Credential,$Operation,[switch]$Apply,[string]$LegacyDisk,[switch]$LatestOnly,
                            [scriptblock]$BeforeOffline,[scriptblock]$AfterSwitch) {
    $id = $VM.Id
    $root = Split-Path $Dir -Parent
    $vault = Get-RigPath (Join-Path $root "clean\$id")
    $journal = Get-RigPath (Join-Path $Dir 'disk-switch.json')
    $statePath = Get-RigPath (Join-Path $Dir 'working-disk.json')
    $drive = Get-RigDrive $VM
    $disk = Get-RigPath $drive.Path
    if (!$Apply) {
        "VM $($VM.Name) ($id), $($VM.State). Attached disk: $disk"
        if (Test-Path -LiteralPath $journal) { "Interrupted disk switch: $journal. Repeat its operation with -Yes to recover."; return }
        if ($Operation -eq 'Save') { "Would save a standalone baseline and encrypted credential in $vault and attach a fresh child." }
        else {
            $latest = Get-RigGenerations $vault | Select-Object -First 1
            if ($latest) { "Would discard changes and attach a fresh child of $($latest.FullName)\disk.vhdx with its matching credential." }
            elseif ($LegacyDisk -and [IO.File]::Exists($LegacyDisk)) { "Would restore legacy disk $LegacyDisk. Its save contains no credential." }
            else { throw "No saved baseline for $($VM.Name)." }
        }
        "After verifying the switch, the helper will delete the previous working disk: $disk"
        return
    }
    $lock = [IO.FileStream]::new((Get-RigPath "$Credential.lock"),[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None,4096,[IO.FileOptions]::DeleteOnClose)
    try {
        if (Test-Path -LiteralPath (Get-RigPath "$Credential.pending")) { throw 'Finish the pending password change with change-guest-password.ps1 -Resume.' }
        if ($BeforeOffline) { & $BeforeOffline $VM }
        Assert-RigOffline $VM $disk
        $vhd = Get-VHD -Path $disk
        if ($vhd.VhdFormat -ne 'VHDX') { throw 'Expected a VHDX disk.' }
        if ($disk.StartsWith("$vault\",[StringComparison]::OrdinalIgnoreCase) -or $disk -eq $LegacyDisk) {
            throw 'A saved baseline is attached directly. Restore the working-disk attachment before continuing.'
        }
        $state = if ([IO.File]::Exists($statePath)) { Read-RigJson $statePath }
        $lineage = [string]$vhd.DiskIdentifier
        if ($state) {
            if ($state.VMId -ne [string]$id) { throw 'Working disk record belongs to another VM.' }
            $lineage = $state.Lineage
        }
        $resuming = [IO.File]::Exists($journal)
        if ($resuming) {
            $job = Read-RigJson $journal
            if ($job.VMId -ne [string]$id -or $job.Operation -ne $Operation) { throw "Resume the pending $($job.Operation) for VM $($job.VMId) first." }
        } else {
            if ($state) {
                if ($disk -ne $state.Child -or $vhd.ParentPath -ne $state.Parent) { throw 'Working disk or parent differs from the registered baseline.' }
            } elseif ($vhd.ParentPath) { throw 'Unrecognized differencing disk. Expected the original standalone VHDX.' }
            $gen = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffffffZ')
            if ($Operation -eq 'Restore') {
                $latest = Get-RigGenerations $vault | Select-Object -First 1
                if ($latest) { $gen = $latest.Name }
                elseif ($LegacyDisk -and [IO.File]::Exists($LegacyDisk)) { $gen = 'legacy' }
                else { throw "No saved baseline for $($VM.Name)." }
            }
            $job = [ordered]@{VMId=[string]$id; Operation=$Operation; Generation=$gen; Token=[guid]::NewGuid().ToString()
                Old=$disk; OldDiskId=[string]$vhd.DiskIdentifier; Lineage=$lineage}
            Write-RigJson $journal $job
        }
        if ($job.Generation -notmatch '^\d{8}T\d{13}Z$' -and !($job.Generation -eq 'legacy' -and $LegacyDisk -and $Operation -eq 'Restore')) { throw 'Invalid baseline generation.' }
        $token = [guid]::Parse($job.Token)
        $child = Get-RigPath (Join-Path $Dir "working-$token.vhdx")
        $old = Get-RigPath $job.Old
        if ($disk -ne $old -and $disk -ne $child) { throw 'VM attachment changed during the disk switch.' }
        $folder = Get-RigPath (Join-Path $vault $job.Generation)
        $parent = Get-RigPath (Join-Path $folder 'disk.vhdx')
        $savedCred = Get-RigPath (Join-Path $folder 'tester.xml')
        $manifest = Get-RigPath (Join-Path $folder 'manifest.json')
        if ($job.Generation -eq 'legacy') { $parent = Get-RigPath $LegacyDisk }
        Assert-RigPrivate $id @($old,$child)
        if ($old -eq $parent) { throw 'The writable attachment and the selected clean parent must be separate files.' }
        if ($Operation -eq 'Save' -and ![IO.File]::Exists($manifest)) {
            if ($disk -ne $old) { throw 'Incomplete baseline after attachment switch.' }
            $null = [IO.Directory]::CreateDirectory($folder)
            # A failed conversion may leave a partial output. Only this journal owns the unpublished generation.
            [IO.File]::Delete($parent)
            if ($vhd.ParentPath) { Convert-VHD -Path $disk -DestinationPath $parent -VHDType Dynamic }
            else {
                $reader = [IO.File]::Open($disk,'Open','Read','Read')
                try { [IO.File]::Copy($disk,$parent) } finally { $reader.Dispose() }
            }
            [IO.File]::Copy($Credential,$savedCred,$true)
            Write-RigJson $manifest ([ordered]@{Version=2;VMId=[string]$id;DiskId=$job.Lineage
                DiskSHA256=(Get-FileHash -LiteralPath $parent).Hash;CredentialSHA256=(Get-FileHash -LiteralPath $savedCred).Hash})
        }
        if ($job.Generation -ne 'legacy') {
            $record = Read-RigJson $manifest
            if ($record.VMId -ne [string]$id -or $record.DiskId -ne $job.Lineage -or
                (Get-FileHash -LiteralPath $savedCred).Hash -ne $record.CredentialSHA256) { throw 'Baseline identity or credential checksum mismatch.' }
            if (($Operation -eq 'Restore' -or $resuming) -and (Get-FileHash -LiteralPath $parent).Hash -ne $record.DiskSHA256) { throw 'Baseline disk checksum mismatch.' }
        } elseif ([string](Get-VHD -Path $parent).DiskIdentifier -ne $job.Lineage) { throw 'Legacy clean disk identifier mismatch.' }
        if ($disk -eq $old) {
            if ([string]$vhd.DiskIdentifier -ne $job.OldDiskId) { throw 'Original disk identity changed.' }
            (Get-Item -LiteralPath $parent).IsReadOnly = $true
            if ([IO.File]::Exists($child)) { [IO.File]::Delete($child) }
            New-VHD -Path $child -ParentPath $parent -Differencing | Out-Null
            Assert-RigOffline $VM $old
            Set-VMHardDiskDrive -VMHardDiskDrive $drive -Path $child
        }
        Assert-RigOffline $VM $child
        if ((Get-VHD -Path $child).ParentPath -ne $parent) { throw 'New child has an unexpected parent.' }
        if ($Operation -eq 'Restore' -and $job.Generation -ne 'legacy') {
            $tempCred = Get-RigPath "$Credential.disk-restore"
            [IO.File]::Copy($savedCred,$tempCred,$true)
            [IO.File]::Replace($tempCred,$Credential,[NullString]::Value)
        }
        Write-RigJson $statePath @{VMId=[string]$id;Lineage=$job.Lineage;Child=$child;Parent=$parent}
        if ([IO.File]::Exists($old)) {
            if ($old -eq $parent -or [IO.Path]::GetExtension($old) -ne '.vhdx' -or
                [string](Get-VHD -Path $old).DiskIdentifier -ne $job.OldDiskId) { throw 'Refusing to remove an unexpected old disk.' }
            [IO.File]::Delete($old)
        }
        if ($LatestOnly -and $Operation -eq 'Save') {
            if ($LegacyDisk -and [IO.File]::Exists((Get-RigPath $LegacyDisk)) -and [string](Get-VHD -Path $LegacyDisk).DiskIdentifier -eq $job.Lineage) {
                Assert-RigPrivate $id @($LegacyDisk)
                (Get-Item -LiteralPath $LegacyDisk).IsReadOnly = $false
                [IO.File]::Delete($LegacyDisk)
            }
            foreach ($previous in Get-RigGenerations $vault | Where-Object FullName -ne $folder) {
                $oldManifest = Read-RigJson (Join-Path $previous.FullName 'manifest.json')
                if ($oldManifest.VMId -ne [string]$id) { throw 'Unexpected VM in baseline directory.' }
                $oldParent = Get-RigPath (Join-Path $previous.FullName 'disk.vhdx')
                Assert-RigPrivate $id @($oldParent)
                if ([IO.File]::Exists($oldParent)) { (Get-Item -LiteralPath $oldParent).IsReadOnly = $false }
                foreach ($leaf in 'disk.vhdx','tester.xml','manifest.json') { [IO.File]::Delete((Get-RigPath (Join-Path $previous.FullName $leaf))) }
                [IO.Directory]::Delete($previous.FullName)
            }
        }
        [IO.File]::Delete($journal)
        "$Operation complete. Baseline: $parent. Working disk: $child"
        if ($AfterSwitch) { & $AfterSwitch $VM }
    } catch {
        # Before the switch, a rejected restore (e.g. a bad checksum) leaves the original disk usable.
        # After the switch, keep the journal and the old disk until the matching credential is installed.
        if ($Operation -eq 'Restore' -and $old -and $child -and [IO.File]::Exists($journal) -and
            (Get-RigDrive (Get-VM -Id $id)).Path -eq $old) {
            Assert-RigPrivate $id @($child)
            [IO.File]::Delete($child)
            [IO.File]::Delete($journal)
        }
        throw
    } finally { $lock.Dispose() }
}
