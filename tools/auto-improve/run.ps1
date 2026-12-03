# Runs unattended game-improver sessions (.claude/agents/game-improver.md).
#
# Keeps its own git worktree (default G:\TDef-auto) on the `auto-improve`
# branch, so it never touches your working copy or main. Each session: bring
# the branch up to date with origin/main, run the agent headless with a spend
# cap, and keep the transcript under the worktree's production/auto-improve/runs/.
#
# With -Until (e.g. 12:00) it keeps starting new sessions, one improvement
# each, until that time of day; without it, it does a single session.
#
# Per session, in production/auto-improve/runs/:
#   <stamp>.jsonl  live event stream (every tool call and result as it happens)
#   <stamp>.err    anything the CLI printed to stderr
# and one line per session in runner.log: start, end, exit code, files.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tools\auto-improve\run.ps1
#   ... -Until 12:00 -BudgetUsd 15 -Model opus
#   ... -Prompt "Plan only: pick the item and describe it, change nothing."
# Schedule: tools\auto-improve\register-task.ps1

param(
    [string]$Repo = "G:\TDef",
    [string]$Worktree = "G:\TDef-auto",
    [string]$Branch = "auto-improve",
    [double]$BudgetUsd = 15,
    [string]$Model = "opus",
    [string]$Godot = "C:\Users\Shaukan\Desktop\Godot_v4.6.2-stable_win64.exe",
    [string]$Prompt = "Do one improvement run now, following your instructions.",
    # Time of day (HH:mm) to stop starting new sessions; empty = one session.
    [string]$Until = "",
    # A session is not started with less than this many minutes left.
    [int]$MinMinutesLeft = 30
)

$ErrorActionPreference = "Stop"

$runs = Join-Path $Worktree "production\auto-improve\runs"
$runnerLog = Join-Path $runs "runner.log"

function Write-RunnerLog([string]$line) {
    New-Item -ItemType Directory -Force -Path $runs | Out-Null
    $stamped = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $line"
    Add-Content -Path $runnerLog -Value $stamped -Encoding UTF8
    Write-Host $stamped
}

function Sync-Worktree {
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
}

# Runs one agent session. Start-Process sends stdout/stderr straight to files:
# PowerShell redirection of a native command's stderr under
# $ErrorActionPreference = "Stop" turns the first stderr line into a
# terminating error and kills the run (what ended the 2026-12-02 02:00 run).
function Invoke-Session {
    $stamp = Get-Date -Format "yyyy-MM-dd_HHmm"
    $out = Join-Path $runs "$stamp.jsonl"
    $err = Join-Path $runs "$stamp.err"
    $claude = (Get-Command claude).Source
    $quotedPrompt = '"' + ($Prompt -replace '"', '\"') + '"'
    $cliArgs = @(
        "-p", $quotedPrompt,
        "--agent", "game-improver",
        "--model", $Model,
        "--permission-mode", "auto",
        "--max-budget-usd", "$BudgetUsd",
        "--output-format", "stream-json",
        "--verbose"
    )
    Write-RunnerLog "start  $stamp  (budget `$$BudgetUsd, model $Model)"
    $env:GODOT = $Godot
    $proc = Start-Process -FilePath $claude -ArgumentList $cliArgs `
        -WorkingDirectory $Worktree -NoNewWindow -Wait -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError $err
    $code = $proc.ExitCode
    if ((Test-Path $err) -and (Get-Item $err).Length -eq 0) { Remove-Item $err }
    Write-RunnerLog "end    $stamp  exit $code  transcript $out"
    return $code
}

function Get-MinutesLeft {
    if (-not $Until) { return [double]::PositiveInfinity }
    $deadline = [datetime]::ParseExact($Until, "HH:mm", $null)
    return ($deadline - (Get-Date)).TotalMinutes
}

# One runner at a time.
$lock = Join-Path $env:TEMP "tdef-auto-improve.lock"
# The lock holds the runner's PID. A killed runner never reaches its finally
# block, so its lock stays behind: only a live PID counts as "another run".
if (Test-Path $lock) {
    $holder = 0
    [int]::TryParse((Get-Content $lock -Raw).Trim(), [ref]$holder) | Out-Null
    if ($holder -and (Get-Process -Id $holder -ErrorAction SilentlyContinue)) {
        Write-RunnerLog "skip   another run (PID $holder) holds $lock"
        exit 0
    }
    Write-RunnerLog "note   removed stale lock from PID $holder"
}
Set-Content -Path $lock -Value $PID

try {
    $session = 0
    $failures = 0
    # Check the window before every session, the first one too: a task that
    # Windows starts late (PC was off at the start time) must not run outside it.
    while ((Get-MinutesLeft) -ge $MinMinutesLeft) {
        try {
            Sync-Worktree
        } catch {
            Write-RunnerLog "abort  sync failed: $($_.Exception.Message)"
            break
        }
        $session++
        try {
            $code = Invoke-Session
        } catch {
            Write-RunnerLog "abort  session $session could not start: $($_.Exception.Message)"
            break
        }
        # A crashing CLI would otherwise loop straight back in; stop after two failures in a row.
        if ($code -ne 0) { $failures++ } else { $failures = 0 }
        if ($failures -ge 2) { Write-RunnerLog "abort  two failed sessions in a row"; break }
        if (-not $Until) { break }   # no window: one session only
    }
    Write-RunnerLog "done   $session session(s)"
} finally {
    Remove-Item $lock -ErrorAction SilentlyContinue
}
