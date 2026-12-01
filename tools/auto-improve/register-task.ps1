# Registers a Windows scheduled task that runs the game-improver every day.
#
#   powershell -ExecutionPolicy Bypass -File tools\auto-improve\register-task.ps1 -At 03:00
#   Unregister-ScheduledTask -TaskName "TDef auto-improve" -Confirm:$false   # to stop it
#
# Runs as you, only while you're logged on (the agent opens Godot windows for
# live checks), and is skipped if the PC is on battery.

param(
    [string]$At = "03:00",
    [double]$BudgetUsd = 15,
    [string]$TaskName = "TDef auto-improve"
)

$script = Join-Path $PSScriptRoot "run.ps1"
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -BudgetUsd $BudgetUsd"
$trigger = New-ScheduledTaskTrigger -Daily -At $At
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Hours 4)
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Force
Write-Output "Registered '$TaskName' daily at $At (budget `$$BudgetUsd per run)."
