# Remove the task created by v1.0.1 for this VM. Current builders never register one.
function Unregister-RigNetworkTask([guid]$VMId) {
    $name = "SeaPowerTestRig-Network-$VMId"
    try { $task = Get-ScheduledTask -TaskPath '\' -TaskName $name -ErrorAction Stop }
    catch {
        if ($_.CategoryInfo.Category -eq 'ObjectNotFound') { return }
        throw
    }
    Unregister-ScheduledTask -InputObject $task -Confirm:$false -ErrorAction Stop
}
