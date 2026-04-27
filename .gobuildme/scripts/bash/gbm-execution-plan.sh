#!/usr/bin/env bash
# ============================================================================
# gbm-execution-plan.sh - Task execution plan management
# ============================================================================
#
# PURPOSE:
#   Wrapper script for the taskgraph.py module that generates and queries
#   execution plans from tasks.md. Execution plans organize tasks into
#   dependency-ordered batches for parallel execution.
#
# USAGE:
#   gbm-execution-plan.sh generate --feature <name> [--mode <mode>] [--json]
#   gbm-execution-plan.sh next-batch --feature <name> [--json]
#   gbm-execution-plan.sh status --feature <name> [--json]
#
# SUBCOMMANDS:
#   generate    Generate execution plan from tasks.md
#   next-batch  Get the next incomplete batch of tasks
#   status      Show batch completion status
#
# OPTIONS:
#   --feature <name>   Feature name (required)
#   --mode <mode>      Execution mode: full, lite, quickfix (default: full)
#   --json             Output in JSON format instead of formatted text
#   -h, --help         Show this help message
#
# EXAMPLES:
#   gbm-execution-plan.sh generate --feature user-auth
#   gbm-execution-plan.sh generate --feature user-auth --mode lite --json
#   gbm-execution-plan.sh next-batch --feature user-auth --json
#   gbm-execution-plan.sh status --feature user-auth
#
# DEPENDENCIES:
#   - Python 3.11+ with gobuildme_cli.harness.taskgraph module
#   - common.sh (sourced for get_gobuildme_root, get_feature_dir)
#
# ============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "${SCRIPT_DIR}/common.sh"

# ============================================================================
# Help & Usage
# ============================================================================

print_usage() {
    cat <<'EOF'
gbm-execution-plan.sh - Task execution plan management

Usage:
  gbm-execution-plan.sh generate --feature <name> [--mode <mode>] [--json]
  gbm-execution-plan.sh next-batch --feature <name> [--json]
  gbm-execution-plan.sh status --feature <name> [--json]

Subcommands:
  generate    Generate execution plan from tasks.md
  next-batch  Get the next incomplete batch of tasks
  status      Show batch completion status

Options:
  --feature <name>   Feature name (required)
  --mode <mode>      Execution mode: full, lite, quickfix (default: full)
  --json             Output in JSON format instead of formatted text
  -h, --help         Show this help message

Examples:
  gbm-execution-plan.sh generate --feature user-auth
  gbm-execution-plan.sh generate --feature user-auth --mode lite --json
  gbm-execution-plan.sh next-batch --feature user-auth --json
  gbm-execution-plan.sh status --feature user-auth
EOF
}

# ============================================================================
# Argument Parsing
# ============================================================================

COMMAND=""
FEATURE=""
MODE="full"
JSON_OUTPUT=false

# Must have at least one argument (the subcommand)
if [ $# -lt 1 ]; then
    print_usage
    exit 1
fi

# First positional argument is the subcommand
COMMAND="$1"
shift

# Handle help at subcommand level
case "$COMMAND" in
    -h|--help|help)
        print_usage
        exit 0
        ;;
    generate|next-batch|status)
        # Valid subcommand, continue parsing
        ;;
    *)
        echo "ERROR: Unknown subcommand: $COMMAND" >&2
        echo "" >&2
        print_usage
        exit 1
        ;;
esac

# Parse remaining flags
while [ $# -gt 0 ]; do
    case "$1" in
        --feature)
            if [ $# -lt 2 ]; then
                echo "ERROR: --feature requires a value" >&2
                exit 1
            fi
            FEATURE="$2"
            shift 2
            ;;
        --mode)
            if [ $# -lt 2 ]; then
                echo "ERROR: --mode requires a value" >&2
                exit 1
            fi
            MODE="$2"
            shift 2
            ;;
        --json)
            JSON_OUTPUT=true
            shift
            ;;
        -h|--help)
            print_usage
            exit 0
            ;;
        *)
            echo "ERROR: Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

# ============================================================================
# Validation
# ============================================================================

# Validate required --feature flag
if [ -z "$FEATURE" ]; then
    echo "ERROR: --feature is required" >&2
    echo "" >&2
    print_usage
    exit 1
fi

# Validate --mode value
case "$MODE" in
    full|lite|quickfix)
        # Valid mode
        ;;
    *)
        echo "ERROR: Invalid mode: $MODE (must be full, lite, or quickfix)" >&2
        exit 1
        ;;
esac

# Resolve feature directory
# Export FEATURE_NAME so get_feature_dir can use it as fallback
export FEATURE_NAME="$FEATURE"
FEATURE_DIR=$(get_feature_dir "$FEATURE") || {
    echo "ERROR: Could not resolve feature directory for '$FEATURE'" >&2
    exit 1
}

# Check feature directory exists
if [ ! -d "$FEATURE_DIR" ]; then
    echo "ERROR: Feature directory does not exist: $FEATURE_DIR" >&2
    echo "       Run /gbm.request first to create the feature." >&2
    exit 1
fi

# Check tasks.md exists
TASKS_FILE="$FEATURE_DIR/tasks.md"
if [ ! -f "$TASKS_FILE" ]; then
    echo "ERROR: tasks.md not found at: $TASKS_FILE" >&2
    echo "       Run /gbm.tasks first to generate the task list." >&2
    exit 1
fi

# ============================================================================
# Subcommand Dispatch
# ============================================================================

case "$COMMAND" in
    generate)
        invoke_gobuildme_python -c "
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan
from dataclasses import asdict
import json, sys

tasks_file = '$TASKS_FILE'
mode = '$MODE'
json_output = $( [ "$JSON_OUTPUT" = true ] && echo 'True' || echo 'False' )

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$FEATURE', mode=mode)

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
            print(f'Batch {i} (Phase {batch.phase}: {batch.phase_name}) [{\"parallel\" if batch.is_parallel else \"sequential\"}]:')
            for tid in batch.task_ids:
                task = tasks.get(tid)
                if task:
                    marker = '[x]' if task.is_complete else '[ ]'
                    print(f'  {marker} {tid}: {task.description[:60]}...' if len(task.description) > 60 else f'  {marker} {tid}: {task.description}')
            print()
except Exception as e:
    print(f'ERROR: {e}', file=sys.stderr)
    sys.exit(1)
"
        ;;
    next-batch)
        invoke_gobuildme_python -c "
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan, get_next_batch
from dataclasses import asdict
import json, sys

tasks_file = '$TASKS_FILE'
mode = '$MODE'
json_output = $( [ "$JSON_OUTPUT" = true ] && echo 'True' || echo 'False' )

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$FEATURE', mode=mode)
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
                deps_str = f' (depends on: {\", \".join(task.depends_on)})' if task.depends_on else ''
                print(f'  - {tid}: {task.description}{deps_str}')
        print()
except Exception as e:
    print(f'ERROR: {e}', file=sys.stderr)
    sys.exit(1)
"
        ;;
    status)
        invoke_gobuildme_python -c "
from gobuildme_cli.harness.taskgraph import parse_tasks, generate_execution_plan, get_batch_status
import json, sys

tasks_file = '$TASKS_FILE'
mode = '$MODE'
json_output = $( [ "$JSON_OUTPUT" = true ] && echo 'True' || echo 'False' )

try:
    with open(tasks_file, 'r', encoding='utf-8') as f:
        content = f.read()

    tasks = parse_tasks(content)
    plan = generate_execution_plan(tasks, feature='$FEATURE', mode=mode)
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
"
        ;;
esac
