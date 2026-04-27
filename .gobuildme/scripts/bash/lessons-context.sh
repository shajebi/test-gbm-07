#!/usr/bin/env bash
# Purpose : Locate lessons-learned.md, parse Active Lessons entries, output JSON.
# Why     : Provides context data for /gbm.lessons command (view/add/promote/archive).
# How     : Resolves paths via common.sh helpers, parses table with python3,
#           outputs JSON with entries, counts, and paths.
#
# Usage:
#   lessons-context.sh          # Returns JSON with lessons context

set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Helper: pipe lines to python3 for JSON-safe array encoding
json_array() {
  python3 -c 'import json,sys; print(json.dumps([l.rstrip("\n") for l in sys.stdin if l.strip()], ensure_ascii=True))'
}

# Helper: JSON-escape a string value
json_escape() {
  python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "$1"
}

# Get GBM root and workspace root
GBM_ROOT=$(get_gobuildme_root)
WORKSPACE_ROOT=$(get_workspace_root)
BRANCH=$(get_current_branch)

# Resolve lessons file (existing file found by get_lessons_learned_path)
LESSONS_FILE=$(get_lessons_learned_path || true)

# Resolve grounding context path
GROUNDING_PATH=$(get_grounding_context_path || true)

# Determine lessons_target_path — first architecture dir with fallback
LESSONS_TARGET=""
while IFS= read -r dir; do
  LESSONS_TARGET="$dir/lessons-learned.md"
  break  # first architecture dir
done < <(get_architecture_dirs)
# Fallback if no architecture dirs exist
if [ -z "$LESSONS_TARGET" ]; then
  LESSONS_TARGET="$GBM_ROOT/.gobuildme/docs/technical/architecture/lessons-learned.md"
fi

# Resolve template_path with dual-path fallback
if [ -f "$GBM_ROOT/.gobuildme/templates/lessons-learned-template.md" ]; then
  TEMPLATE_PATH="$GBM_ROOT/.gobuildme/templates/lessons-learned-template.md"
elif [ -f "$GBM_ROOT/templates/lessons-learned-template.md" ]; then
  TEMPLATE_PATH="$GBM_ROOT/templates/lessons-learned-template.md"
else
  TEMPLATE_PATH=""
fi

# Resolve grounding_context_template_path with dual-path fallback
if [ -f "$GBM_ROOT/.gobuildme/templates/grounding-context-template.md" ]; then
  GC_TEMPLATE_PATH="$GBM_ROOT/.gobuildme/templates/grounding-context-template.md"
elif [ -f "$GBM_ROOT/templates/grounding-context-template.md" ]; then
  GC_TEMPLATE_PATH="$GBM_ROOT/templates/grounding-context-template.md"
else
  GC_TEMPLATE_PATH=""
fi

# Parse entries from Active Lessons section
if [ -z "$LESSONS_FILE" ] || [ ! -f "$LESSONS_FILE" ]; then
  ENTRIES_JSON="[]"
  ACTIVE_HEADER=""
  COUNT_TOTAL=0
  COUNT_PROMOTED=0
  COUNT_PENDING=0
else
  PARSED=$(python3 -c "
import json, re, sys
lines = open(sys.argv[1]).readlines()
in_active = False
rows = []
in_comment = False
active_header = ''
for line in lines:
    stripped = line.strip()
    if stripped.startswith('## Active Lessons'):
        active_header = line.rstrip('\n')
        in_active = True
        continue
    if in_active and stripped.startswith('## '):
        break
    if not in_active:
        continue
    if '<!--' in stripped:
        in_comment = True
    if in_comment:
        if '-->' in stripped:
            in_comment = False
        continue
    if stripped.startswith('|') and not stripped.startswith('|---') and not stripped.startswith('| Date'):
        cols = [c.strip() for c in stripped.split('|')[1:-1]]
        if len(cols) >= 10 and cols[0]:
            rows.append({'date':cols[0],'feature':cols[1],'phase':cols[2],'type':cols[3],
                'what':cols[4],'impact':cols[5],'evidence':cols[6],'recommendation':cols[7],
                'promote':cols[8],'status':cols[9]})

# Compute counts with normalization
total = len(rows)
promoted = 0
pending = 0
for r in rows:
    status_norm = ' '.join(r.get('status','').lower().split())
    promote_norm = ' '.join(r.get('promote','').lower().split())
    if 'promoted' in status_norm:
        promoted += 1
    elif promote_norm == 'yes':
        pending += 1

print(json.dumps({
    'entries': rows,
    'active_header': active_header,
    'total': total,
    'promoted': promoted,
    'pending': pending
}))
" "$LESSONS_FILE" 2>/dev/null || echo '{"entries":[],"active_header":"","total":0,"promoted":0,"pending":0}')

  ENTRIES_JSON=$(python3 -c "import json,sys; print(json.dumps(json.load(sys.stdin).get('entries', [])))" <<< "$PARSED")
  ACTIVE_HEADER=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('active_header',''))" <<< "$PARSED")
  COUNT_TOTAL=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('total',0))" <<< "$PARSED")
  COUNT_PROMOTED=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('promoted',0))" <<< "$PARSED")
  COUNT_PENDING=$(python3 -c "import json,sys; print(json.load(sys.stdin).get('pending',0))" <<< "$PARSED")
fi

# Architecture dirs as JSON array
ARCH_DIRS_JSON=$( (get_architecture_dirs || true) | json_array)

# Derive feature_slug from branch
case "$BRANCH" in
  main|master|develop|dev|staging|production|prod|release/*)
    FEATURE_SLUG=""
    ;;
  *)
    if echo "$BRANCH" | grep -q -- '--'; then
      EPIC=$(echo "$BRANCH" | sed 's/--.*//')
      SLICE=$(echo "$BRANCH" | sed 's/.*--//')
      FEATURE_SLUG="${EPIC}/${SLICE}"
    else
      FEATURE_SLUG="$BRANCH"
    fi
    ;;
esac

# Needs archival check (>50 active entries)
NEEDS_ARCHIVAL="false"
if [ "$COUNT_TOTAL" -gt 50 ]; then
  NEEDS_ARCHIVAL="true"
fi

# Skills manifest path
MANIFEST_PATH="${GBM_ROOT}/.gobuildme/skills-registry.json"

# Build JSON output
ESCAPED_GBM_ROOT=$(json_escape "$GBM_ROOT")
ESCAPED_WORKSPACE_ROOT=$(json_escape "$WORKSPACE_ROOT")
ESCAPED_BRANCH=$(json_escape "$BRANCH")
ESCAPED_FEATURE_SLUG=$(json_escape "$FEATURE_SLUG")
ESCAPED_LESSONS_FILE=$(json_escape "${LESSONS_FILE:-}")
ESCAPED_LESSONS_TARGET=$(json_escape "$LESSONS_TARGET")
ESCAPED_TEMPLATE_PATH=$(json_escape "${TEMPLATE_PATH:-}")
ESCAPED_GC_TEMPLATE_PATH=$(json_escape "${GC_TEMPLATE_PATH:-}")
ESCAPED_GROUNDING_PATH=$(json_escape "${GROUNDING_PATH:-}")
ESCAPED_ACTIVE_HEADER=$(json_escape "$ACTIVE_HEADER")
ESCAPED_MANIFEST_PATH=$(json_escape "$MANIFEST_PATH")

printf '{
  "gbm_root":%s,
  "workspace_root":%s,
  "branch":%s,
  "feature_slug":%s,
  "lessons_file":%s,
  "lessons_target_path":%s,
  "template_path":%s,
  "grounding_context_path":%s,
  "grounding_context_template_path":%s,
  "architecture_dirs":%s,
  "entries":%s,
  "active_header":%s,
  "counts":{"total":%d,"promoted":%d,"pending_promotion":%d},
  "needs_archival":%s,
  "SKILLS_MANIFEST_PATH":%s
}\n' \
  "$ESCAPED_GBM_ROOT" \
  "$ESCAPED_WORKSPACE_ROOT" \
  "$ESCAPED_BRANCH" \
  "$ESCAPED_FEATURE_SLUG" \
  "$ESCAPED_LESSONS_FILE" \
  "$ESCAPED_LESSONS_TARGET" \
  "$ESCAPED_TEMPLATE_PATH" \
  "$ESCAPED_GROUNDING_PATH" \
  "$ESCAPED_GC_TEMPLATE_PATH" \
  "$ARCH_DIRS_JSON" \
  "$ENTRIES_JSON" \
  "$ESCAPED_ACTIVE_HEADER" \
  "$COUNT_TOTAL" \
  "$COUNT_PROMOTED" \
  "$COUNT_PENDING" \
  "$NEEDS_ARCHIVAL" \
  "$ESCAPED_MANIFEST_PATH"
