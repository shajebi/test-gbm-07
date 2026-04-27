#!/usr/bin/env bash
# Purpose : Validate command↔skill bindings against installed skills for current mode/persona.
# Why     : Prevents full/strict-lite delivery when required skill surfaces are missing or stale.
# How     : Parses templates/commands/help.md binding table, resolves effective requirement
#           for mode/persona, then checks skills/ presence (repo root only).
#
# Usage:
#   check-command-skill-drift.sh [--project-root <path>] [--feature-dir <path>] [--mode <full|lite|quickfix>] [--persona <id>] [--json] [--warn-only]
#
# Exit:
#   0 - no blocking drift (PASS/WARN)
#   1 - blocking drift (missing required skills)

set -euo pipefail

PROJECT_ROOT=""
FEATURE_DIR=""
MODE=""
PERSONA=""
JSON_OUTPUT=0
WARN_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --project-root)
      PROJECT_ROOT="${2:-}"
      shift 2
      ;;
    --feature-dir)
      FEATURE_DIR="${2:-}"
      shift 2
      ;;
    --mode)
      MODE="${2:-}"
      shift 2
      ;;
    --persona)
      PERSONA="${2:-}"
      shift 2
      ;;
    --json)
      JSON_OUTPUT=1
      shift
      ;;
    --warn-only)
      WARN_ONLY=1
      shift
      ;;
    *)
      echo "Unknown flag: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "$PROJECT_ROOT" ]]; then
  PROJECT_ROOT="$(pwd)"
fi

if [[ -n "$FEATURE_DIR" ]] && [[ ! "$FEATURE_DIR" = /* ]]; then
  FEATURE_DIR="$PROJECT_ROOT/$FEATURE_DIR"
fi

if [[ -z "$MODE" ]]; then
  MODE="full"
  if [[ -n "$FEATURE_DIR" ]] && [[ -x "$PROJECT_ROOT/.gobuildme/scripts/bash/get-feature-mode.sh" ]]; then
    MODE="$("$PROJECT_ROOT/.gobuildme/scripts/bash/get-feature-mode.sh" --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "full")"
  fi
fi

case "$MODE" in
  full|lite|quickfix) ;;
  *) MODE="full" ;;
esac

if [[ -z "$PERSONA" ]]; then
  if [[ -n "$FEATURE_DIR" ]] && [[ -f "$FEATURE_DIR/persona.yaml" ]]; then
    PERSONA="$(python3 - "$FEATURE_DIR/persona.yaml" <<'PYEOF' 2>/dev/null || echo ""
import sys
p = sys.argv[1]
try:
    text = open(p, "r", encoding="utf-8").read()
except Exception:
    print("")
    raise SystemExit
for key in ("feature_persona", "persona", "driver_persona", "default_persona"):
    for ln in text.splitlines():
        if ":" in ln and ln.strip().startswith(key + ":"):
            v = ln.split(":", 1)[1].strip().strip('"').strip(chr(39))
            print(v)
            raise SystemExit
print("")
PYEOF
)"
  fi
fi

if [[ -z "$PERSONA" ]] && [[ -f "$PROJECT_ROOT/.gobuildme/config.yaml" || -f "$PROJECT_ROOT/.gobuildme/config/personas.yaml" ]]; then
  PERSONA="$(python3 - "$PROJECT_ROOT/.gobuildme/config.yaml" "$PROJECT_ROOT/.gobuildme/config/personas.yaml" <<'PYEOF' 2>/dev/null || echo ""
import sys
for p in sys.argv[1:]:
    try:
        text = open(p, "r", encoding="utf-8").read()
    except Exception:
        continue
    in_personas = False
    for ln in text.splitlines():
        if ln.startswith("personas:"):
            in_personas = True
            continue
        if in_personas and ln and not ln.startswith((" ", "\t", "#")):
            in_personas = False
        stripped = ln.strip()
        if ":" in stripped and (stripped.startswith("default_persona:") and (in_personas or p.endswith("personas.yaml"))):
            v = stripped.split(":", 1)[1].strip().strip('"').strip(chr(39))
            print(v)
            raise SystemExit
print("")
PYEOF
)"
fi

# Check both GoBuildMe source repo layout and installed-project layout.
HELP_FILE="$PROJECT_ROOT/templates/commands/help.md"
if [[ ! -f "$HELP_FILE" ]]; then
  HELP_FILE="$PROJECT_ROOT/.gobuildme/templates/commands/help.md"
fi
if [[ ! -f "$HELP_FILE" ]]; then
  if [[ "$JSON_OUTPUT" -eq 1 ]]; then
    printf '{"status":"FAIL","mode":"%s","persona":"%s","missing_required":[],"missing_recommended":[],"warnings":["help.md binding table missing"],"errors":["templates/commands/help.md not found (checked both repo root and .gobuildme/templates/)"]}\n' "$MODE" "${PERSONA:-}"
  else
    echo "❌ templates/commands/help.md not found (checked $PROJECT_ROOT/templates/commands/ and $PROJECT_ROOT/.gobuildme/templates/commands/)"
  fi
  exit 1
fi

RESULT_JSON="$(python3 - "$HELP_FILE" "$PROJECT_ROOT" "$MODE" "${PERSONA:-}" <<'PYEOF'
import json
import os
import re
import sys
from pathlib import Path

help_file = Path(sys.argv[1])
project_root = Path(sys.argv[2])
mode = (sys.argv[3] or "full").strip().lower()
persona = (sys.argv[4] or "").strip()

# Resolve agent-native skills directory (parallels get_skills_dir() in common.sh).
manifest_path = project_root / ".gobuildme" / "manifest.json"
try:
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    try:
        from gobuildme_cli.core.project_config import manifest_with_project_config
        data = manifest_with_project_config(project_root, data)
    except Exception:
        pass
    agent = data.get("agent", "claude")
except Exception:
    agent = "claude"
agent_skills_dir = project_root / (".augment/skills" if agent == "auggie" else ".claude/skills")

text = help_file.read_text(encoding="utf-8")

# Match from "Per-command binding:" until the next "---" separator, "#" heading, or EOF.
# Do NOT stop at blank lines — the table may have blank lines within it.
binding_match = re.search(r"Per-command binding:(.*?)(?=\n---|\n#|\Z)", text, re.S)
if not binding_match:
    print(json.dumps({
        "status": "WARN",
        "mode": mode,
        "persona": persona,
        "missing_required": [],
        "missing_recommended": [],
        "warnings": ["Per-command binding table not found in help.md; skipping strict drift check."],
        "errors": [],
    }))
    raise SystemExit(0)

severity_rank = {"off": 0, "recommended": 1, "required": 2}
rank_to_level = {v: k for k, v in severity_rank.items()}

def parse_policy(raw: str, default: dict[str, str]) -> dict[str, str]:
    if not raw:
        return dict(default)
    out: dict[str, str] = {}
    for part in raw.split(","):
        part = part.strip()
        if not part or "=" not in part:
            continue
        key, val = part.split("=", 1)
        key = key.strip().lower()
        val = val.strip().lower()
        if val not in severity_rank:
            continue
        out[key] = val
    if not out:
        return dict(default)
    return out

def resolve_requirement(mode_map: dict[str, str], persona_map: dict[str, str], mode_name: str, persona_name: str) -> str:
    mode_req = mode_map.get(mode_name, "off")
    persona_req = None
    if persona_name:
        persona_req = persona_map.get(persona_name.lower())
    if persona_req is None:
        persona_req = persona_map.get("*")
    if persona_req is None:
        return mode_req
    return rank_to_level[max(severity_rank.get(mode_req, 0), severity_rank.get(persona_req, 0))]

rows = []
for line in binding_match.group(1).splitlines():
    line = line.strip()
    if not line or line.startswith("─") or line.lower().startswith("command"):
        continue
    if not line.startswith("/gbm."):
        continue
    parts = line.split()
    if len(parts) < 4:
        continue
    command, skill, phase, status = parts[0], parts[1], parts[2], parts[3].lower()
    mode_policy = parts[4] if len(parts) >= 5 else "full=required,lite=required,quickfix=off"
    persona_policy = parts[5] if len(parts) >= 6 else "*=required"
    rows.append({
        "command": command,
        "skill": skill,
        "phase": phase,
        "status": status,
        "mode_policy": parse_policy(mode_policy, {"full": "required", "lite": "required", "quickfix": "off"}),
        "persona_policy": parse_policy(persona_policy, {"*": "required"}),
    })

missing_required = []
missing_recommended = []
warnings = []
errors = []

for row in rows:
    requirement = resolve_requirement(row["mode_policy"], row["persona_policy"], mode, persona)
    if requirement == "off":
        continue

    skill = row["skill"]
    # Check both: GoBuildMe source repo canonical dir and agent-native skills dir.
    global_skill = project_root / "skills" / skill / "SKILL.md"
    agent_skill = agent_skills_dir / skill / "SKILL.md"
    present = global_skill.exists() or agent_skill.exists()

    if row["status"] == "planned":
        present = False

    finding = {
        "command": row["command"],
        "skill": skill,
        "requirement": requirement,
        "status": row["status"],
        "mode": mode,
        "persona": persona or "*",
        "expected_paths": [str(global_skill), str(agent_skill)],
    }

    if not present:
        if requirement == "required":
            missing_required.append(finding)
        elif requirement == "recommended":
            missing_recommended.append(finding)
    elif row["status"] == "planned":
        warnings.append(f"Skill '{skill}' marked planned but requirement is {requirement} for mode={mode}.")

status = "PASS"
if missing_required:
    status = "FAIL"
elif missing_recommended or warnings:
    status = "WARN"

print(json.dumps({
    "status": status,
    "mode": mode,
    "persona": persona,
    "missing_required": missing_required,
    "missing_recommended": missing_recommended,
    "warnings": warnings,
    "errors": errors,
}))
PYEOF
)"

if [[ "$JSON_OUTPUT" -eq 1 ]]; then
  echo "$RESULT_JSON"
fi

STATUS="$(printf '%s' "$RESULT_JSON" | python3 -c 'import json,sys; print(json.loads(sys.stdin.read()).get("status","FAIL"))' 2>/dev/null || echo "FAIL")"
REQ_COUNT="$(printf '%s' "$RESULT_JSON" | python3 -c 'import json,sys; print(len(json.loads(sys.stdin.read()).get("missing_required",[])))' 2>/dev/null || echo "0")"
REC_COUNT="$(printf '%s' "$RESULT_JSON" | python3 -c 'import json,sys; print(len(json.loads(sys.stdin.read()).get("missing_recommended",[])))' 2>/dev/null || echo "0")"

if [[ "$JSON_OUTPUT" -eq 0 ]]; then
  echo "Command↔Skill Drift Summary:"
  echo "  Mode               : $MODE"
  echo "  Persona            : ${PERSONA:-*}"
  echo "  Missing required   : $REQ_COUNT"
  echo "  Missing recommended: $REC_COUNT"
  echo ""
fi

if [[ "$STATUS" == "FAIL" ]]; then
  if [[ "$WARN_ONLY" -eq 1 ]]; then
    [[ "$JSON_OUTPUT" -eq 0 ]] && echo "⚠️  Required skill drift found (warn-only mode)."
    exit 0
  fi
  [[ "$JSON_OUTPUT" -eq 0 ]] && echo "❌ Required command↔skill drift detected. Install or regenerate missing skills."
  exit 1
fi

if [[ "$STATUS" == "WARN" ]] && [[ "$JSON_OUTPUT" -eq 0 ]]; then
  echo "⚠️  Command↔skill drift warnings detected (non-blocking)."
fi
if [[ "$STATUS" == "PASS" ]] && [[ "$JSON_OUTPUT" -eq 0 ]]; then
  echo "✅ Command↔skill drift check passed."
fi

exit 0
