# Registers a Windows scheduled task that runs the game-improver on the given
# days (-Days, default every day) in a time window: it starts at -At and keeps doing one improvement per
# session until -Until (no new session starts with under 30 minutes left).
#
#   powershell -ExecutionPolicy Bypass -File tools\auto-improve\register-task.ps1 -At 05:00 -Until 12:00
#   powershell -ExecutionPolicy Bypass -File tools\auto-improve\register-task.ps1 -At 00:00 -Until 03:30 -Days Monday,Tuesday,Wednesday,Thursday -TaskName "TDef auto-improve night"
#   Unregister-ScheduledTask -TaskName "TDef auto-improve" -Confirm:$false   # to stop it
#
# Each window is its own task (each passes its own -Until to run.ps1). The
# runner's lock keeps two windows from ever running at the same time.
#
# Runs as you, only while you're logged on (the agent opens Godot windows for
# live checks). Re-running this replaces the existing task.

param(
    [string]$At = "05:00",
    [string]$Until = "12:00",
    [double]$BudgetUsd = 15,
    [string]$TaskName = "TDef auto-improve",
    # Days the window starts on, e.g. Monday,Friday; empty = every day.
    [string[]]$Days = @()
)

$script = Join-Path $PSScriptRoot "run.ps1"
$action = New-ScheduledTaskAction -Execute "powershell.exe" `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$script`" -BudgetUsd $BudgetUsd -Until $Until"
if ($Days.Count -gt 0) {
    $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $Days -At $At
    $when = ($Days -join ", ")
} else {
    $trigger = New-ScheduledTaskTrigger -Daily -At $At
    $when = "daily"
}
# Hard stop one hour after -Until, in case a session overruns the window.
$window = [datetime]::ParseExact($Until, "HH:mm", $null) - [datetime]::ParseExact($At, "HH:mm", $null)
if ($window.TotalMinutes -le 0) { $window = $window.Add([timespan]::FromDays(1)) }
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable `
    -ExecutionTimeLimit ($window + (New-TimeSpan -Hours 1))
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Force
Write-Output "Registered '$TaskName' $when $At-$Until (budget `$$BudgetUsd per session)."
