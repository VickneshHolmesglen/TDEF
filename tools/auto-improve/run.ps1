# Runs one unattended game-improver session (.claude/agents/game-improver.md).
#
# Keeps its own git worktree (default G:\TDef-auto) on the `auto-improve`
# branch, so it never touches your working copy or main. Each run: bring the
# branch up to date with origin/main, run the agent headless with a spend
# cap, and keep the transcript under the worktree's production/auto-improve/runs/.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\auto-improve\run.ps1
#   ... -BudgetUsd 10 -Model opus
#   ... -Prompt "Plan only: pick the item and describe it, change nothing."
# Schedule: tools\auto-improve\register-task.ps1

param(
    [string]$Repo = "G:\TDef",
    [string]$Worktree = "G:\TDef-auto",
    [string]$Branch = "auto-improve",
    [double]$BudgetUsd = 15,
    [string]$Model = "opus",
    [string]$Godot = "C:\Users\Shaukan\Desktop\Godot_v4.6.2-stable_win64.exe",
    [string]$Prompt = "Do one improvement run now, following your instructions."
)

$ErrorActionPreference = "Stop"

# One run at a time.
$lock = Join-Path $env:TEMP "tdef-auto-improve.lock"
if (Test-Path $lock) {
    $age = (Get-Date) - (Get-Item $lock).LastWriteTime
    if ($age.TotalHours -lt 6) { Write-Output "Another run holds $lock; exiting."; exit 0 }
}
Set-Content -Path $lock -Value $PID

try {
    git -C $Repo fetch origin --quiet
    if (-not (Test-Path $Worktree)) {
        $exists = git -C $Repo branch --list $Branch
        if ($exists) { git -C $Repo worktree add $Worktree $Branch }
        else { git -C $Repo worktree add -b $Branch $Worktree origin/main }
    }

    # Bring the branch up to date with main; stop rather than resolve conflicts unattended.
    git -C $Worktree fetch origin --quiet
    git -C $Worktree merge --no-edit origin/main
    if ($LASTEXITCODE -ne 0) {
        git -C $Worktree merge --abort
        throw "auto-improve no longer merges cleanly with main; merge or reset the branch by hand."
    }

    $runs = Join-Path $Worktree "production\auto-improve\runs"
    New-Item -ItemType Directory -Force -Path $runs | Out-Null
    $stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
    $out = Join-Path $runs "$stamp.txt"

    $env:GODOT = $Godot
    Push-Location $Worktree
    try {
        claude -p $Prompt `
            --agent game-improver `
            --model $Model `
            --permission-mode auto `
            --max-budget-usd $BudgetUsd `
            *> $out
        Write-Output "Run finished (exit $LASTEXITCODE). Transcript: $out"
    } finally {
        Pop-Location
    }
} finally {
    Remove-Item $lock -ErrorAction SilentlyContinue
}
