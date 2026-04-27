# ============================================================================
# gbm-execution-plan.ps1 - Task execution plan management
# ============================================================================
#
# PURPOSE:
#   Wrapper script for the taskgraph.py module that generates and queries
#   execution plans from tasks.md. Execution plans organize tasks into
#   dependency-ordered batches for parallel execution.
#
# USAGE:
#   .\gbm-execution-plan.ps1 generate -Feature <name> [-Mode <mode>] [-Json]
#   .\gbm-execution-plan.ps1 next-batch -Feature <name> [-Json]
#   .\gbm-execution-plan.ps1 status -Feature <name> [-Json]
#
# SUBCOMMANDS:
#   generate    Generate execution plan from tasks.md
#   next-batch  Get the next incomplete batch of tasks
#   status      Show batch completion status
#
# OPTIONS:
#   -Feature <name>   Feature name (required)
#   -Mode <mode>      Execution mode: full, lite, quickfix (default: full)
#   -Json             Output in JSON format instead of formatted text
#   -Help             Show this help message
#
# EXAMPLES:
#   .\gbm-execution-plan.ps1 generate -Feature user-auth
#   .\gbm-execution-plan.ps1 generate -Feature user-auth -Mode lite -Json
#   .\gbm-execution-plan.ps1 next-batch -Feature user-auth -Json
#   .\gbm-execution-plan.ps1 status -Feature user-auth
#
# DEPENDENCIES:
#   - Python 3.11+ with gobuildme_cli.harness.taskgraph module
#   - common.ps1 (sourced for Get-GoBuildMeRoot, Get-FeatureDir)
#
# ============================================================================

param(
    [Parameter(Position=0)]
    [string]$Command,

    [Parameter()]
    [string]$Feature,

    [Parameter()]
    [ValidateSet("full", "lite", "quickfix")]
    [string]$Mode = "full",

    [Parameter()]
    [switch]$Json,

    [Parameter()]
    [Alias("h")]
    [switch]$Help
)

$ErrorActionPreference = "Stop"

# Source common functions
. "$PSScriptRoot\common.ps1"

# ============================================================================
# Help & Usage
# ============================================================================

function Write-Usage {
    Write-Host "gbm-execution-plan.ps1 - Task execution plan management"
    Write-Host ""
    Write-Host "Usage:"
    Write-Host "  .\gbm-execution-plan.ps1 generate -Feature <name> [-Mode <mode>] [-Json]"
    Write-Host "  .\gbm-execution-plan.ps1 next-batch -Feature <name> [-Json]"
    Write-Host "  .\gbm-execution-plan.ps1 status -Feature <name> [-Json]"
    Write-Host ""
    Write-Host "Subcommands:"
    Write-Host "  generate    Generate execution plan from tasks.md"
    Write-Host "  next-batch  Get the next incomplete batch of tasks"
    Write-Host "  status      Show batch completion status"
    Write-Host ""
    Write-Host "Options:"
    Write-Host "  -Feature <name>   Feature name (required)"
    Write-Host "  -Mode <mode>      Execution mode: full, lite, quickfix (default: full)"
    Write-Host "  -Json             Output in JSON format instead of formatted text"
    Write-Host "  -Help             Show this help message"
    Write-Host ""
    Write-Host "Examples:"
    Write-Host "  .\gbm-execution-plan.ps1 generate -Feature user-auth"
    Write-Host "  .\gbm-execution-plan.ps1 generate -Feature user-auth -Mode lite -Json"
    Write-Host "  .\gbm-execution-plan.ps1 next-batch -Feature user-auth -Json"
    Write-Host "  .\gbm-execution-plan.ps1 status -Feature user-auth"
}

# ============================================================================
# Handle help and empty invocation
# ============================================================================

if ($Help -or -not $Command -or $Command -in @("-h", "--help", "help")) {
    Write-Usage
    exit 0
}

# ============================================================================
# Validate subcommand
# ============================================================================

$validCommands = @("generate", "next-batch", "status")
if ($Command -notin $validCommands) {
    Write-Host "ERROR: Unknown subcommand: $Command" -ForegroundColor Red
    Write-Host ""
    Write-Usage
    exit 1
}

# ============================================================================
# Validate required --feature flag
# ============================================================================

if (-not $Feature) {
    Write-Host "ERROR: -Feature is required" -ForegroundColor Red
    Write-Host ""
    Write-Usage
    exit 1
}

# ============================================================================
# Resolve feature directory
# ============================================================================

$env:FEATURE_NAME = $Feature

try {
    $featureDir = Get-FeatureDir -FeatureName $Feature
} catch {
    Write-Host "ERROR: Could not resolve feature directory for '$Feature'" -ForegroundColor Red
    exit 1
}

if (-not $featureDir) {
    Write-Host "ERROR: Could not resolve feature directory for '$Feature'" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $featureDir -PathType Container)) {
    Write-Host "ERROR: Feature directory does not exist: $featureDir" -ForegroundColor Red
    Write-Host "       Run /gbm.request first to create the feature."
    exit 1
}

# Check tasks.md exists
$tasksFile = Join-Path $featureDir "tasks.md"
if (-not (Test-Path $tasksFile -PathType Leaf)) {
    Write-Host "ERROR: tasks.md not found at: $tasksFile" -ForegroundColor Red
    Write-Host "       Run /gbm.tasks first to generate the task list."
    exit 1
}

# ============================================================================
# Subcommand Dispatch
# ============================================================================

# Escape paths for embedding in Python strings
$tasksFileEscaped = $tasksFile.Replace('\', '\\').Replace("'", "\'")
$jsonFlag = if ($Json) { "True" } else { "False" }

switch ($Command) {
    "generate" {
        $pythonCode = @"
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan
from dataclasses import asdict
import json, sys

tasks_file = '$tasksFileEscaped'
mode = '$Mode'
json_output = $jsonFlag

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$Feature', mode=mode)

    if json_output:
        # Convert dataclass to dict for JSON serialization
        plan_dict = asdict(plan)
        # tasks dict contains TaskNode dataclasses, convert them too
        plan_dict['tasks'] = {tid: asdict(node) for tid, node in plan.tasks.items()}
        print(json.dumps(plan_dict, indent=2, default=str))
    else:
        # Use attribute access for dataclass
        print(f'Execution Plan ({mode} mode)')
        print(f'Total tasks: {plan.total_tasks}')
        print(f'Total batches: {plan.total_batches}')
        print()
        for i, batch in enumerate(plan.batches, 1):
            # Batch is also a dataclass
            print(f'Batch {i} (Phase {batch.phase}: {batch.phase_name}) [{"parallel" if batch.is_parallel else "sequential"}]:')
            for tid in batch.task_ids:
                task = tasks.get(tid)
                if task:
                    marker = '[x]' if task.is_complete else '[ ]'
                    print(f'  {marker} {tid}: {task.description[:60]}...' if len(task.description) > 60 else f'  {marker} {tid}: {task.description}')
            print()
except Exception as e:
    print(f'ERROR: {e}', file=sys.stderr)
    sys.exit(1)
"@
        try {
            $output = Invoke-GoBuildMePython -c $pythonCode 2>&1
            $exitCode = $LASTEXITCODE
            if ($output) { Write-Output $output }
            if ($exitCode -ne 0) { exit $exitCode }
        } catch {
            Write-Host "ERROR: Failed to run taskgraph module: $_" -ForegroundColor Red
            exit 1
        }
    }
    "next-batch" {
        $pythonCode = @"
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan, get_next_batch
from dataclasses import asdict
import json, sys

tasks_file = '$tasksFileEscaped'
mode = '$Mode'
json_output = $jsonFlag

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$Feature', mode=mode)
    batch = get_next_batch(tasks, plan)

    if batch is None:
        if json_output:
            print(json.dumps({'status': 'all_complete', 'message': 'All batches are complete'}, indent=2))
        else:
            print('All batches are complete. No pending tasks.')
        sys.exit(0)

    if json_output:
        print(json.dumps(asdict(batch), indent=2, default=str))
    else:
        # Use attribute access for dataclass
        print(f'Next Batch: #{batch.batch_id} (Phase {batch.phase}: {batch.phase_name})')
        print(f'Parallel: {batch.is_parallel}')
        print(f'Tasks ({len(batch.task_ids)}):')
        print()
        for tid in batch.task_ids:
            task = tasks.get(tid)
            if task:
                deps_str = f' (depends on: {", ".join(task.depends_on)})' if task.depends_on else ''
                print(f'  - {tid}: {task.description}{deps_str}')
        print()
except Exception as e:
    print(f'ERROR: {e}', file=sys.stderr)
    sys.exit(1)
"@
        try {
            $output = Invoke-GoBuildMePython -c $pythonCode 2>&1
            $exitCode = $LASTEXITCODE
            if ($output) { Write-Output $output }
            if ($exitCode -ne 0) { exit $exitCode }
        } catch {
            Write-Host "ERROR: Failed to run taskgraph module: $_" -ForegroundColor Red
            exit 1
        }
    }
    "status" {
        $pythonCode = @"
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan, get_batch_status
import json, sys

tasks_file = '$tasksFileEscaped'
mode = '$Mode'
json_output = $jsonFlag

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$Feature', mode=mode)
    # get_batch_status returns a list of dicts, not a dataclass
    statuses = get_batch_status(tasks, plan)

    if json_output:
        print(json.dumps(statuses, indent=2, default=str))
    else:
        # statuses is list of dicts from get_batch_status
        total_batches = len(statuses)
        completed_batches = sum(1 for s in statuses if s['status'] == 'complete')
        in_progress_batches = sum(1 for s in statuses if s['status'] == 'in_progress')
        pending_batches = sum(1 for s in statuses if s['status'] == 'pending')
        blocked_batches = sum(1 for s in statuses if s['status'] == 'blocked')
        total_tasks = sum(s['tasks_total'] for s in statuses)
        completed_tasks = sum(s['tasks_complete'] for s in statuses)

        pct = int((completed_tasks / total_tasks * 100) if total_tasks > 0 else 0)

        print('Execution Plan Status')
        print('=' * 40)
        print(f'Tasks:   {completed_tasks}/{total_tasks} completed ({pct}%)')
        print(f'Batches: {completed_batches}/{total_batches} completed')
        if in_progress_batches > 0:
            print(f'         {in_progress_batches} in progress')
        if pending_batches > 0:
            print(f'         {pending_batches} pending')
        if blocked_batches > 0:
            print(f'         {blocked_batches} blocked')
        print()

        # Per-batch breakdown
        for bd in statuses:
            batch_id = bd['batch_id']
            batch_status = bd['status']
            batch_total = bd['tasks_total']
            batch_done = bd['tasks_complete']
            print(f'  Batch {batch_id}: {batch_status} ({batch_done}/{batch_total} tasks)')
        print()
except Exception as e:
    print(f'ERROR: {e}', file=sys.stderr)
    sys.exit(1)
"@
        try {
            $output = Invoke-GoBuildMePython -c $pythonCode 2>&1
            $exitCode = $LASTEXITCODE
            if ($output) { Write-Output $output }
            if ($exitCode -ne 0) { exit $exitCode }
        } catch {
            Write-Host "ERROR: Failed to run taskgraph module: $_" -ForegroundColor Red
            exit 1
        }
    }
}
