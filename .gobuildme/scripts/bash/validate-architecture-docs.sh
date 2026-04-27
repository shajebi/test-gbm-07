#!/usr/bin/env bash
# Purpose : Validate that architecture documentation exists and contains actual analysis.
# Why     : Ensures architecture docs are comprehensive and not just raw data or stubs.
# How     : Checks for file existence, structure (## headings), content quality, and minimum length.
set -euo pipefail

repo_root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$repo_root"

# Source common functions for get_architecture_dirs() and get_grounding_context_path()
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/common.sh"

# Strict mode detection: --ci flag > CI env var > protected branch
# In strict mode, citation/diagram checks are errors (not warnings)
strict=false
for arg in "$@"; do
    if [[ "$arg" == "--ci" ]]; then
        strict=true
        break
    fi
done
if [[ "$strict" == false ]] && [[ -n "${CI:-}" ]]; then
    strict=true
fi
if [[ "$strict" == false ]]; then
    current_branch_name=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
    if echo "$current_branch_name" | grep -qE '^(main|master|develop|dev|staging|production|prod)$'; then
        strict=true
    fi
fi

errors=0
warnings=0

# Color codes for output
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_error() {
    echo -e "${RED}ERROR: $1${NC}" >&2
    errors=$((errors+1))
}

log_warning() {
    echo -e "${YELLOW}WARNING: $1${NC}" >&2
    warnings=$((warnings+1))
}

log_info() {
    echo -e "${GREEN}✓ $1${NC}"
}

log_check() {
    echo -e "${BLUE}→ $1${NC}"
}

gobuildme_cmd=()
resolved_python="$(resolve_gobuildme_python_cmd || true)"
if [[ -n "$resolved_python" ]]; then
    gobuildme_cmd=("$resolved_python" -m gobuildme_cli)
fi

# Check if codebase exists (has code files outside .gobuildme)
# Uses shared has_source_files() from common.sh for single source of truth
has_codebase=false
if has_source_files "$repo_root"; then
    has_codebase=true
fi

if [ "$has_codebase" = false ]; then
    log_info "New/empty project detected - skipping global architecture validation"
    log_info "Architecture documentation not required for projects without existing code"
    exit 0
fi

log_check "Existing codebase detected - validating architecture documentation..."

# Get architecture directories (monorepo/workspace support)
# NOTE: Bash 3.2 compatible - use while read instead of mapfile
arch_dirs=()
while IFS= read -r dir; do
    arch_dirs+=("$dir")
done < <(get_architecture_dirs)

if [[ ${#arch_dirs[@]} -eq 0 ]]; then
    log_error "No architecture directories found"
    log_error "Run '/gbm.architecture' to create architecture documentation"
    exit 1
fi

# Required architecture files
required_files=(
    "system-analysis.md"
    "technology-stack.md"
    "security-architecture.md"
    "integration-landscape.md"
)

# Optional architecture files (warnings only)
optional_files=(
    "component-architecture.md"
    "data-architecture.md"
)

# Conditionally required files: required when has_source_files is true, optional otherwise
# Single deterministic predicate — no --strict flag involved
conditional_required_files=(
    "flow-diagrams.md"
    "dependency-graph.md"
)

log_check "Validating required architecture documentation files..."

validate_file() {
    local file_name=$1
    local arch_dir=$2
    local file_path="$arch_dir/$file_name"
    local required=$3  # "required" or "optional"

    log_check "Checking $file_name..."

    # Check file exists
    if [ ! -f "$file_path" ]; then
        if [ "$required" = "required" ]; then
            log_error "$file_name not found at $file_path"
        else
            log_warning "$file_name not found (optional, but recommended)"
        fi
        return 1
    fi

    # Check file is not empty
    if [ ! -s "$file_path" ]; then
        log_error "$file_name exists but is empty"
        return 1
    fi

    # Check minimum line count (at least 50 lines for comprehensive analysis)
    line_count=$(wc -l < "$file_path")
    if [ "$line_count" -lt 50 ]; then
        log_warning "$file_name has only $line_count lines (expected at least 50 for comprehensive analysis)"
    fi

    # Check for major sections (## headings)
    section_count=$(grep -c "^## " "$file_path" || true)
    if [ "$section_count" -lt 3 ]; then
        log_error "$file_name lacks proper structure (found $section_count major sections, expected at least 3)"
        return 1
    fi

    # Check for placeholder content (case-sensitive: only flags markers like TODO, FIXME, not prose "placeholder")
    if grep -q "TODO\|PLACEHOLDER\|FILL THIS IN\|XXX\|FIXME" "$file_path"; then
        log_warning "$file_name contains placeholder content (TODO/PLACEHOLDER/FIXME markers)"
    fi

    # Check for raw data indicators (shouldn't be present in analysis files)
    if grep -qi "^### Raw Data\|^## Raw Data Collection" "$file_path"; then
        log_error "$file_name appears to contain raw data instead of analysis"
        log_error "This file should contain YOUR architectural analysis, not raw script output"
        return 1
    fi

    # File-specific validation
    case "$file_name" in
        "system-analysis.md")
            # Should contain architectural style/pattern analysis
            if ! grep -qi "architecture\|pattern\|style\|design" "$file_path"; then
                log_warning "$file_name should contain architectural style and pattern analysis"
            fi
            ;;
        "technology-stack.md")
            # Should contain technology decisions and rationale
            if ! grep -qi "framework\|library\|database\|technology" "$file_path"; then
                log_warning "$file_name should document technology stack and decisions"
            fi
            ;;
        "security-architecture.md")
            # Should contain security patterns and mechanisms
            if ! grep -qi "authentication\|authorization\|security\|encryption" "$file_path"; then
                log_warning "$file_name should document security patterns and mechanisms"
            fi
            ;;
        "integration-landscape.md")
            # Should contain integration points and protocols
            if ! grep -qi "integration\|api\|service\|endpoint" "$file_path"; then
                log_warning "$file_name should document integration points and protocols"
            fi
            ;;
    esac

    log_info "$file_name validated successfully ($line_count lines, $section_count sections)"
    return 0
}

# ---------------------------------------------------------------------------
# New validation functions for citation/diagram/module checks
# ---------------------------------------------------------------------------

# validate_file_references <arch_dir>
# Extract file_path[:symbol] citations from architecture docs, verify file_path exists on disk.
# Severity: strict mode → errors; non-strict → warnings
validate_file_references() {
    local arch_dir="$1"
    local ref_errors=0
    local ref_count=0
    local bare_count=0
    local runtime_warnings=0

    log_check "Validating file references in architecture docs..."

    # Build file index once for suffix-match lookups (avoids per-reference scans).
    # Uses fd (fast) with find fallback. Uses _GOBUILDME_HAS_FD from common.sh.
    local file_index
    file_index=$(mktemp)
    if [[ -n "$_GOBUILDME_HAS_FD" ]]; then
        fd --hidden --no-ignore --type f \
            --exclude .git --exclude node_modules \
            --exclude __pycache__ --exclude .venv \
            . "$repo_root" 2>/dev/null > "$file_index" || true
    else
        find "$repo_root" -type f \
            -not -path "*/.git/*" -not -path "*/node_modules/*" \
            -not -path "*/__pycache__/*" -not -path "*/.venv/*" \
            2>/dev/null > "$file_index" || true
    fi

    # Scan all .md files in the architecture directory and subdirectories
    while IFS= read -r doc; do
        [ -f "$doc" ] || continue
        local doc_name
        doc_name=$(basename "$doc")

        # Skip data-collection.md (raw script output, not authored docs)
        if [[ "$doc_name" == "data-collection.md" ]]; then
            continue
        fi

        # Extract file_path[:symbol] citations using rg (fast) or grep fallback.
        # Regex requires word char before dot to prevent false positives like /.go from /.gobuildme/
        local citation_regex='[a-zA-Z0-9_/.@-]*[a-zA-Z0-9_]\.(tsx|jsx|json|toml|ya?ml|py|js|ts|go|java|rb|rs|php|ini|md)(:[a-zA-Z0-9_./@-]+)?'
        while IFS= read -r ref_match; do
            [ -z "$ref_match" ] && continue
            # Extract file_path portion (before optional colon+symbol)
            local file_path
            file_path=$(echo "$ref_match" | sed 's/:[a-zA-Z0-9_./@-]*$//')

            # Skip if it looks like a URL fragment or version string
            if echo "$file_path" | grep -qE '^https?://|^[0-9]+\.[0-9]+'; then
                continue
            fi

            # Bare filenames without directory separators:
            # 1. Check repo root (e.g., pyproject.toml, Makefile)
            # 2. Check if uniquely resolvable via file index (only one match → valid)
            # 3. Otherwise flag as non-compliant bare filename
            if ! echo "$file_path" | grep -q '/'; then
                if [ -f "$repo_root/$file_path" ]; then
                    # Valid root-level citation (e.g., pyproject.toml, Makefile)
                    ref_count=$((ref_count + 1))
                    continue
                fi
                # Check file index for unique match
                local match_count=0
                if [ -f "$file_index" ]; then
                    match_count=$(grep -cF "/$file_path" "$file_index" 2>/dev/null) || match_count=0
                fi
                if [ "$match_count" -eq 1 ]; then
                    # Uniquely resolvable bare filename — accept but advise full path
                    ref_count=$((ref_count + 1))
                    bare_count=$((bare_count + 1))
                    if [[ "$strict" == true ]]; then
                        log_warning "Bare filename citation in $doc_name: $ref_match (resolvable, but use path/to/$file_path for code-as-truth compliance)"
                    fi
                    continue
                fi
                # Ambiguous or non-existent — flag
                if [[ "$strict" == true ]]; then
                    log_error "Bare filename citation in $doc_name: $ref_match (use path/to/$file_path for code-as-truth compliance)"
                    ref_errors=$((ref_errors + 1))
                else
                    log_warning "Bare filename citation in $doc_name: $ref_match (use path/to/$file_path for code-as-truth compliance)"
                fi
                bare_count=$((bare_count + 1))
                continue
            fi

            ref_count=$((ref_count + 1))

            # Check if file exists in multiple search paths:
            # 1. Relative to repo root (e.g., src/api/routes.py)
            # 2. Absolute path
            # 3. Relative to architecture doc directory (e.g., .architecture-meta.yaml)
            # 4. Under .gobuildme/ from repo root (e.g., policies/constitution.md)
            # 5. Suffix match via pre-built file index (avoids per-ref scans)
            # 6. Installation-artifact paths (.gobuildme/ prefix → check templates/)
            local found=false
            if [ -f "$repo_root/$file_path" ] || [ -f "$file_path" ] \
                || [ -f "$arch_dir/$file_path" ] \
                || [ -f "$repo_root/.gobuildme/$file_path" ]; then
                found=true
            elif grep -qF "/$file_path" "$file_index" 2>/dev/null; then
                found=true
            fi
            # .gobuildme/ paths may reference installation artifacts (files created
            # by `gobuildme init` in target projects, not present in source repo).
            # Check if a corresponding template source exists.
            if [[ "$found" == false ]] && echo "$file_path" | grep -q '^\.gobuildme/'; then
                local stripped
                stripped="${file_path#.gobuildme/}"
                if grep -qF "/$stripped" "$file_index" 2>/dev/null \
                    || [ -f "$repo_root/templates/$stripped" ] \
                    || [ -f "$repo_root/memory/${stripped#memory/}" ]; then
                    found=true
                fi
            fi

            if [[ "$found" == false ]]; then
                # Known .gobuildme/ runtime artifacts (generated by gobuildme init in
                # target projects, not present in source repo). Only specific paths
                # qualify — arbitrary .gobuildme/ refs are still validated normally.
                if echo "$file_path" | grep -qE '^\.gobuildme/(manifest\.json|skills-registry\.json|config\.yaml|config/personas\.yaml|policies/constitution\.md|memory/constitution\.md|metadata/|specs/|personas/|scripts/(bash|powershell)/|gobuildme-docs/)'; then
                    log_warning "Unverifiable runtime artifact in $doc_name: $ref_match (not in source repo)"
                    runtime_warnings=$((runtime_warnings + 1))
                elif [[ "$strict" == true ]]; then
                    log_error "Broken file reference in $doc_name: $ref_match (file not found)"
                    ref_errors=$((ref_errors + 1))
                else
                    log_warning "Broken file reference in $doc_name: $ref_match (file not found)"
                    ref_errors=$((ref_errors + 1))
                fi
            fi
        done < <(
            # Strip code-fenced blocks (``` ... ```) to only validate prose citations.
            # Tree diagrams and config examples inside code blocks cause false positives.
            awk '/^[[:space:]]*```/{skip=!skip;next} !skip{print}' "$doc" \
                | grep -oE "$citation_regex" 2>/dev/null | sort -u
        )
    done < <(find "$arch_dir" -name "*.md" -type f 2>/dev/null)

    rm -f "$file_index"

    if [[ $ref_count -eq 0 ]] && [[ $bare_count -eq 0 ]]; then
        log_info "No file references found to validate"
    else
        if [[ $ref_errors -eq 0 ]] && [[ $runtime_warnings -eq 0 ]]; then
            log_info "All $ref_count file references validated successfully"
        elif [[ $ref_errors -eq 0 ]]; then
            log_info "$ref_count file references validated ($runtime_warnings runtime artifact warning(s))"
        fi
        if [[ $bare_count -gt 0 ]]; then
            log_info "$bare_count bare filename citation(s) flagged for code-as-truth compliance"
        fi
    fi
}

# validate_module_architecture <arch_dir>
# For each file in module-architecture/, validate module_path metadata.
# Severity: always errors (regardless of strict/non-strict)
validate_module_architecture() {
    local arch_dir="$1"
    local module_dir="$arch_dir/module-architecture"

    [ -d "$module_dir" ] || return 0

    log_check "Validating module architecture docs..."

    for doc in "$module_dir"/*.md; do
        [ -f "$doc" ] || continue
        local doc_name
        doc_name=$(basename "$doc")

        # Check for module_path metadata (frontmatter or first section)
        local module_path
        module_path=$(grep -m1 'module_path:' "$doc" 2>/dev/null | sed 's/.*module_path:[[:space:]]*//' | sed 's/[[:space:]]*$//' || true)

        if [[ -z "$module_path" ]]; then
            log_error "Module doc $doc_name missing required 'module_path:' metadata"
            continue
        fi

        # Verify module_path exists as a directory
        if [ ! -d "$repo_root/$module_path" ] && [ ! -d "$module_path" ]; then
            log_error "Module doc $doc_name references non-existent directory: $module_path"
        else
            log_info "Module doc $doc_name → $module_path (verified)"
        fi
    done
}

# validate_diagram_nodes <arch_dir>
# Extract Mermaid node labels that look like file_path[:symbol], verify file_path exists.
# Severity: strict mode → errors; non-strict → warnings
validate_diagram_nodes() {
    local arch_dir="$1"
    local node_errors=0
    local node_count=0
    local bare_count=0

    log_check "Validating Mermaid diagram node references..."

    # Build file index once for suffix-match lookups.
    # Uses fd (fast) with find fallback. Uses _GOBUILDME_HAS_FD from common.sh.
    local file_index
    file_index=$(mktemp)
    if [[ -n "$_GOBUILDME_HAS_FD" ]]; then
        fd --hidden --no-ignore --type f \
            --exclude .git --exclude node_modules \
            --exclude __pycache__ --exclude .venv \
            . "$repo_root" 2>/dev/null > "$file_index" || true
    else
        find "$repo_root" -type f \
            -not -path "*/.git/*" -not -path "*/node_modules/*" \
            -not -path "*/__pycache__/*" -not -path "*/.venv/*" \
            2>/dev/null > "$file_index" || true
    fi

    local citation_regex='[a-zA-Z0-9_/.@-]*[a-zA-Z0-9_]\.(tsx|jsx|json|toml|ya?ml|py|js|ts|go|java|rb|rs|php|md)(:[a-zA-Z0-9_./@-]+)?'

    while IFS= read -r doc; do
        [ -f "$doc" ] || continue
        local doc_name
        doc_name=$(basename "$doc")

        # Extract content inside mermaid code blocks
        local in_mermaid=false
        while IFS= read -r line; do
            if echo "$line" | grep -q '```mermaid'; then
                in_mermaid=true
                continue
            fi
            if [[ "$in_mermaid" == true ]] && echo "$line" | grep -q '```'; then
                in_mermaid=false
                continue
            fi
            if [[ "$in_mermaid" == true ]]; then
                # Extract file path references from diagram nodes
                # Regex requires word char before dot to prevent false positives
                while IFS= read -r node_ref; do
                    [ -z "$node_ref" ] && continue
                    local file_path
                    file_path=$(echo "$node_ref" | sed 's/:[a-zA-Z0-9_./@-]*$//')

                    # Skip version strings or URL fragments
                    if echo "$file_path" | grep -qE '^https?://|^[0-9]+\.[0-9]+'; then
                        continue
                    fi

                    # Bare filenames in diagrams: check repo root, then unique match
                    if ! echo "$file_path" | grep -q '/'; then
                        if [ -f "$repo_root/$file_path" ]; then
                            node_count=$((node_count + 1))
                            continue
                        fi
                        local match_count=0
                        if [ -f "$file_index" ]; then
                            match_count=$(grep -cF "/$file_path" "$file_index" 2>/dev/null) || match_count=0
                        fi
                        if [ "$match_count" -eq 1 ]; then
                            node_count=$((node_count + 1))
                            bare_count=$((bare_count + 1))
                            if [[ "$strict" == true ]]; then
                                log_warning "Bare filename in diagram node $doc_name: $node_ref (resolvable, but use path/to/$file_path)"
                            fi
                            continue
                        fi
                        if [[ "$strict" == true ]]; then
                            log_error "Bare filename in diagram node $doc_name: $node_ref (use path/to/$file_path)"
                            node_errors=$((node_errors + 1))
                        else
                            log_warning "Bare filename in diagram node $doc_name: $node_ref (use path/to/$file_path)"
                        fi
                        bare_count=$((bare_count + 1))
                        continue
                    fi

                    node_count=$((node_count + 1))
                    local found=false
                    if [ -f "$repo_root/$file_path" ] || [ -f "$file_path" ] \
                        || [ -f "$arch_dir/$file_path" ] \
                        || [ -f "$repo_root/.gobuildme/$file_path" ]; then
                        found=true
                    elif grep -qF "/$file_path" "$file_index" 2>/dev/null; then
                        found=true
                    fi
                    if [[ "$found" == false ]]; then
                        # Known runtime artifacts — same allowlist as prose refs
                        if echo "$file_path" | grep -qE '^\.gobuildme/(manifest\.json|skills-registry\.json|config\.yaml|config/personas\.yaml|policies/constitution\.md|memory/constitution\.md|metadata/|specs/|personas/|scripts/(bash|powershell)/|gobuildme-docs/)'; then
                            log_warning "Unverifiable runtime artifact in diagram $doc_name: $node_ref (not in source repo)"
                        elif [[ "$strict" == true ]]; then
                            log_error "Broken diagram node in $doc_name: $node_ref (file not found)"
                            node_errors=$((node_errors + 1))
                        else
                            log_warning "Broken diagram node in $doc_name: $node_ref (file not found)"
                            node_errors=$((node_errors + 1))
                        fi
                    fi
                done < <(echo "$line" | grep -oE "$citation_regex" 2>/dev/null | sort -u)
            fi
        done < "$doc"
    done < <(find "$arch_dir" -name "*.md" -type f 2>/dev/null)

    rm -f "$file_index"

    if [[ $node_count -eq 0 ]] && [[ $bare_count -eq 0 ]]; then
        log_info "No diagram node references found to validate"
    else
        if [[ $node_count -gt 0 ]] && [[ $node_errors -eq 0 ]]; then
            log_info "All $node_count diagram node references validated successfully"
        fi
        if [[ $bare_count -gt 0 ]]; then
            log_info "$bare_count bare filename(s) in diagram nodes flagged for compliance"
        fi
    fi
}

validate_retrieval_artifacts() {
    local arch_dir="$1"
    local meta_path="$arch_dir/.architecture-meta.yaml"

    local retrieval_expected=false
    if [[ -f "$arch_dir/architecture-index.json" ]] || [[ -d "$arch_dir/dimensions" ]]; then
        retrieval_expected=true
    elif [[ -f "$meta_path" ]]; then
        if grep -qE '^[[:space:]]*-[[:space:]]*(architecture-index\.json|dimensions/)[[:space:]]*$' "$meta_path" 2>/dev/null; then
            retrieval_expected=true
        fi
    fi

    if [[ "$retrieval_expected" == false ]]; then
        log_info "Skipping retrieval artifact validation for $arch_dir (artifacts not expected yet)"
        return 0
    fi

    if [[ ${#gobuildme_cmd[@]} -eq 0 ]]; then
        log_warning "Skipping retrieval artifact validation for $arch_dir (no gobuildme or python entrypoint found)"
        return 0
    fi

    log_check "Validating retrieval artifacts in: $arch_dir"

    local cmd=("${gobuildme_cmd[@]}" architecture build-retrieval --output-dir "$arch_dir" --validate-only --json)
    if [[ "$strict" == true ]]; then
        cmd+=(--strict)
    fi

    set +e
    local retrieval_output
    retrieval_output="$("${cmd[@]}" 2>&1)"
    local retrieval_rc=$?
    set -e

    if [[ $retrieval_rc -ne 0 ]]; then
        log_error "Retrieval artifact validation failed for $arch_dir"
        echo "$retrieval_output" >&2
        return 1
    fi

    if echo "$retrieval_output" | grep -q '"status"[[:space:]]*:[[:space:]]*"warning"'; then
        log_warning "Retrieval artifact validation reported warnings for $arch_dir"
    else
        log_info "Retrieval artifacts validated successfully"
    fi
}

# Validate each architecture directory (module-level, then workspace-level)
# Track seen files to avoid double-counting errors across directories
# NOTE: Using indexed array + string matching for Bash 3.2 compatibility (macOS default)
seen_files=()

for arch_dir in "${arch_dirs[@]}"; do
    log_check "Validating architecture docs in: $arch_dir"

    # Validate required files
    for file in "${required_files[@]}"; do
        # Skip if already validated in previous directory (module-level wins)
        file_already_seen=false
        if [[ ${#seen_files[@]} -gt 0 ]]; then
            for seen_file in "${seen_files[@]}"; do
                if [[ "$seen_file" == "$file" ]]; then
                    file_already_seen=true
                    break
                fi
            done
        fi

        if [[ "$file_already_seen" == true ]]; then
            continue
        fi

        validate_file "$file" "$arch_dir" "required" || true

        # Mark file as seen if it exists (even if validation failed)
        if [[ -f "$arch_dir/$file" ]]; then
            seen_files+=("$file")
        fi
    done

    # Validate optional files
    for file in "${optional_files[@]}"; do
        # Skip if already validated in previous directory
        file_already_seen=false
        if [[ ${#seen_files[@]} -gt 0 ]]; then
            for seen_file in "${seen_files[@]}"; do
                if [[ "$seen_file" == "$file" ]]; then
                    file_already_seen=true
                    break
                fi
            done
        fi

        if [[ "$file_already_seen" == true ]]; then
            continue
        fi

        validate_file "$file" "$arch_dir" "optional" || true

        # Mark file as seen if it exists
        if [[ -f "$arch_dir/$file" ]]; then
            seen_files+=("$file")
        fi
    done

    # Check for data-collection.md (should exist but shouldn't be the only file)
    if [ -f "$arch_dir/data-collection.md" ]; then
        log_info "data-collection.md found (raw data from scripts)"

        # Count actual analysis files (not including data-collection.md)
        analysis_file_count=0
        for file in "${required_files[@]}"; do
            if [ -f "$arch_dir/$file" ]; then
                analysis_file_count=$((analysis_file_count+1))
            fi
        done

        if [ "$analysis_file_count" -eq 0 ]; then
            log_error "Only data-collection.md found - AI agent must create actual analysis files"
            log_error "The shell scripts create data-collection.md with RAW DATA only"
            log_error "YOU (AI Agent) must analyze raw data and CREATE comprehensive architecture files"
        fi
    fi

    # Validate conditionally required files (required when has_source_files AND meta.yaml lists them)
    # Conditional files are only required when architecture was generated with templates
    # that produce them. Check: .architecture-meta.yaml must exist AND list the file
    # in its documents section. Pre-existing architecture (older template versions)
    # won't list these files → treated as optional.
    for file in "${conditional_required_files[@]}"; do
        # Skip if already validated in previous directory
        file_already_seen=false
        if [[ ${#seen_files[@]} -gt 0 ]]; then
            for seen_file in "${seen_files[@]}"; do
                if [[ "$seen_file" == "$file" ]]; then
                    file_already_seen=true
                    break
                fi
            done
        fi

        if [[ "$file_already_seen" == true ]]; then
            continue
        fi

        # Required when: codebase exists AND meta.yaml lists this file (generated by new template)
        meta_lists_file=false
        if [[ "$has_codebase" == true ]] && [[ -f "$arch_dir/.architecture-meta.yaml" ]]; then
            if grep -q "$file" "$arch_dir/.architecture-meta.yaml" 2>/dev/null; then
                meta_lists_file=true
            fi
        fi

        if [[ "$meta_lists_file" == true ]]; then
            validate_file "$file" "$arch_dir" "required" || true
        else
            validate_file "$file" "$arch_dir" "optional" || true
        fi

        if [[ -f "$arch_dir/$file" ]]; then
            seen_files+=("$file")
        fi
    done

    # Run citation and diagram validation on this architecture directory
    validate_file_references "$arch_dir"
    validate_module_architecture "$arch_dir"
    validate_diagram_nodes "$arch_dir"
    validate_retrieval_artifacts "$arch_dir"
done

# Validate grounding context
log_check "Validating grounding context..."

# Detect workflow mode for appropriate gating
CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")
MODE="full"  # default to full workflow

if [[ -n "$CURRENT_BRANCH" ]]; then
    # Get feature directory from current branch
    FEATURE_DIR=$(get_feature_dir "$CURRENT_BRANCH" 2>/dev/null || echo "")
    if [[ -n "$FEATURE_DIR" ]]; then
        if [[ -x "$script_dir/get-feature-mode.sh" ]]; then
            DETECTED_MODE=$("$script_dir/get-feature-mode.sh" --feature-dir "$FEATURE_DIR" 2>/dev/null || echo "")
            case "$DETECTED_MODE" in
                lite|full|quickfix) MODE="$DETECTED_MODE" ;;
            esac
        fi
    fi
fi

GROUNDING_CONTEXT_PATH=$(get_grounding_context_path || true)
if [[ -z "$GROUNDING_CONTEXT_PATH" ]]; then
    if [[ "$MODE" == "quickfix" ]]; then
        # SOFT GATE for quickfix only - strict-lite keeps the full grounding requirement
        log_warning "Grounding context not found - patterns/complexity validation limited"
        log_info "Consider running /gbm.architecture for better guidance"
        # Early return - skip content validation
        if [[ $errors -gt 0 ]]; then
            echo ""
            echo "================================"
            echo "Architecture Documentation Validation Summary"
            echo "================================"
            echo "Errors: $errors"
            echo "Warnings: $warnings"
            echo ""
            log_error "Architecture documentation validation failed ($errors error(s), $warnings warning(s))"
            exit 1
        fi
        echo ""
        echo "================================"
        echo "Architecture Documentation Validation Summary"
        echo "================================"
        echo "Errors: $errors"
        echo "Warnings: $warnings"
        echo ""
        log_info "Architecture validation passed (quickfix mode - grounding optional)"
        exit 0
    else
        # HARD GATE for full and strict-lite workflows - block
        log_error "Missing grounding context. Run /gbm.architecture to create grounding-context.md"
    fi
else
    log_info "Grounding context found: $GROUNDING_CONTEXT_PATH"

    # Validate required sections exist with HARD enforcement
    required_substantive_sections=(
        "Existing Patterns We Must Follow"
        "Design Decisions We Must Respect"
        "Complexity Baselines"
    )

    optional_sections=(
        "Non-Patterns"
        "External References"
    )

    # Check all required sections exist
    for section in "${required_substantive_sections[@]}"; do
        if ! grep -q "## .*${section}" "$GROUNDING_CONTEXT_PATH"; then
            log_error "Grounding context missing REQUIRED section: $section"
        fi
    done

    # Validate content quality for REQUIRED substantive sections
    # These sections MUST have actual content - no None/N/A escape hatch
    for section in "${required_substantive_sections[@]}"; do
        # Extract section content (lines between this heading and next ## heading)
        section_content=$(sed -n "/## .*${section}/,/^## /p" "$GROUNDING_CONTEXT_PATH" | grep -v "^## ")

        # HARD GATE: MUST have substantive content (≥3 non-blank lines)
        line_count=$(echo "$section_content" | grep -c -v "^[[:space:]]*$" || true)
        if [[ $line_count -lt 3 ]]; then
            log_error "Section '$section' is REQUIRED and must have substantive content (≥3 non-blank lines)"
            log_error "This is a HARD GATE - grounding context requires actual patterns/decisions/baselines"
        fi
    done

    # Validate optional sections (None/N/A allowed)
    for section in "${optional_sections[@]}"; do
        if ! grep -q "## .*${section}" "$GROUNDING_CONTEXT_PATH"; then
            # Optional section missing entirely - that's OK
            continue
        fi

        # Extract section content
        section_content=$(sed -n "/## .*${section}/,/^## /p" "$GROUNDING_CONTEXT_PATH" | grep -v "^## ")

        # Check for explicit "None/N/A" indicator (acceptable for optional sections)
        if echo "$section_content" | grep -qi "none\|n/a\|not applicable"; then
            log_info "Section '$section' explicitly marked as None/N/A - acceptable for optional section"
            continue
        fi

        # If not marked None, recommend adding content
        line_count=$(echo "$section_content" | grep -c -v "^[[:space:]]*$" || true)
        if [[ $line_count -lt 3 ]]; then
            log_warning "Optional section '$section' is empty - consider adding 'None' or substantive content"
        fi
    done

    log_info "Grounding context validation passed"
fi

# Summary
echo ""
echo "================================"
echo "Architecture Documentation Validation Summary"
echo "================================"
echo "Errors: $errors"
echo "Warnings: $warnings"
echo ""

if [ $errors -gt 0 ]; then
    log_error "Architecture documentation validation failed ($errors error(s), $warnings warning(s))"
    echo ""
    echo "Required Actions:"
    echo "1. Run '/gbm.architecture' to create or update architecture documentation"
    echo "2. Ensure all required files contain comprehensive analysis (not just raw data)"
    echo "3. Verify each file has proper structure with major sections (## headings)"
    echo "4. Confirm files are comprehensive (at least 50 lines with meaningful content)"
    exit 1
elif [ $warnings -gt 0 ]; then
    log_warning "Architecture documentation validation passed with warnings ($warnings warning(s))"
    echo ""
    echo "Recommendations:"
    echo "- Address warnings to improve documentation quality"
    echo "- Remove placeholder content (TODO/FIXME markers)"
    echo "- Add more detail to files with fewer than 50 lines"
    exit 0
else
    log_info "Architecture documentation validation passed successfully!"
    echo ""
    echo "All required architecture documentation files exist and contain comprehensive analysis."
    exit 0
fi
