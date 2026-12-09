function Register-RigNetworkTask([guid]$VMId, [guid]$AdapterId, [switch]$AllowHostSsh) {
    $worker = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'sync-network-rules.ps1'))
    # Keep the reviewed worker in the task definition so moving or deleting the download is safe.
    # Only GUIDs and a fixed switch enter the invocation. Load modules from Windows itself.
    $command = '$env:PSModulePath = "$PSHOME\Modules"' + "`r`n& {`r`n$worker`r`n} -VMId $VMId -AdapterId $AdapterId"
    if ($AllowHostSsh) { $command += ' -AllowHostSsh' }
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
    $exe = Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    $action = New-ScheduledTaskAction -Execute $exe -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -EncodedCommand $encoded"
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 1)
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 2) `
        -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $user = [Security.Principal.WindowsPrincipal]::new($identity)
    if ($user.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        $hyperV = [Security.Principal.SecurityIdentifier]::new('S-1-5-32-578')
        $level = if ($user.IsInRole($hyperV)) { 'Limited' } else { 'Highest' }
        $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType S4U -RunLevel $level
    } else {
        $principal = New-ScheduledTaskPrincipal -UserId $identity.Name -LogonType Interactive -RunLevel Limited
    }
    Register-ScheduledTask -TaskName "SeaPowerTestRig-Network-$VMId" -Action $action -Trigger $trigger -Settings $settings -Principal $principal -Force |
        Out-Null
}

function Unregister-RigNetworkTask([guid]$VMId) {
    $name = "SeaPowerTestRig-Network-$VMId"
    try { $task = Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction Stop }
    catch {
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { return }
        throw
    }
    Unregister-ScheduledTask -InputObject $task -Confirm:$false -ErrorAction Stop
}
