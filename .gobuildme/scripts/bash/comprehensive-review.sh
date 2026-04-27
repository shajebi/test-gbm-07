#!/usr/bin/env bash
# Purpose : Provide `/review` with an end-to-end quality gate across the project.
# Why     : Aggregates architecture, code quality, tests, security, CI/CD, and
#           documentation checks into a single actionable report.
# How     : Invokes supporting scripts, tallies category scores, and prints a
#           human-friendly summary with pass/warn/fail indicators.
set -euo pipefail

# comprehensive-review.sh - End-to-end project review
# Performs systematic checks across all project aspects

script_dir="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/common.sh"

# Initialize review tracking
overall_score=0
total_categories=7

# Category scores and details (using pattern: category_score_<name>=value)
architecture_score=0
architecture_details=""
code_quality_score=0
code_quality_details=""
testing_score=0
testing_details=""
security_score=0
security_details=""
cicd_score=0
cicd_details=""
documentation_score=0
documentation_details=""
ai_slop_score=0
ai_slop_details=""

# Color codes for status
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# Status indicators
PASS="🟢"
WARN="🟡"
FAIL="🔴"

log_header() {
    echo -e "\n${BOLD}${BLUE}========================================${NC}"
    echo -e "${BOLD}${BLUE} $1${NC}"
    echo -e "${BOLD}${BLUE}========================================${NC}\n"
}

log_category() {
    echo -e "\n${BOLD}## $1${NC}\n"
}

log_status() {
    local status=$1
    local message=$2
    case $status in
        "PASS") echo -e "${PASS} ${GREEN}$message${NC}" ;;
        "WARN") echo -e "${WARN} ${YELLOW}$message${NC}" ;;
        "FAIL") echo -e "${FAIL} ${RED}$message${NC}" ;;
        *) echo -e "$message" ;;
    esac
}

resolve_ai_slop_gate_mode() {
    local mode="warn"
    local git_root manifest_path constitution_path
    git_root="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
    manifest_path="$git_root/.gobuildme/manifest.json"
    constitution_path=$(get_constitution_path 2>/dev/null || echo "$git_root/.gobuildme/policies/constitution.md")

    if type read_workflow_enforcement_value >/dev/null 2>&1; then
        mode="$(read_workflow_enforcement_value "ai_slop_gate_mode" "" 2>/dev/null || echo "")"
    fi

    if [[ -z "$mode" && -f "$manifest_path" ]]; then
        mode="$(python3 -c '
import json,sys
try:
    d=json.load(open(sys.argv[1],"r",encoding="utf-8"))
    wf=d.get("workflow_enforcement",{}) if isinstance(d,dict) else {}
    print(str(wf.get("ai_slop_gate_mode","")).strip().lower())
except Exception:
    print("")
' "$manifest_path" 2>/dev/null || echo "")"
    fi

    if [[ -z "$mode" ]] && [[ -f "$constitution_path" ]]; then
        mode="$(grep -E '^[[:space:]]*ai_slop_gate_mode:' "$constitution_path" 2>/dev/null | sed 's/.*ai_slop_gate_mode:[[:space:]]*//' | sed 's/#.*$//' | tr -d ' ' | sed -E "s/^[\"']?//; s/[\"']?$//" || echo "")"
    fi

    case "$mode" in
        off|warn|strict) echo "$mode" ;;
        *) echo "warn" ;;
    esac
}

# Category scoring: 2=pass, 1=warning, 0=fail
score_category() {
    local category=$1
    local score=$2
    local details=$3

    case $category in
        "architecture")
            architecture_score=$score
            architecture_details="$details"
            ;;
        "code_quality")
            code_quality_score=$score
            code_quality_details="$details"
            ;;
        "testing")
            testing_score=$score
            testing_details="$details"
            ;;
        "security")
            security_score=$score
            security_details="$details"
            ;;
        "cicd")
            cicd_score=$score
            cicd_details="$details"
            ;;
        "documentation")
            documentation_score=$score
            documentation_details="$details"
            ;;
        "ai_slop")
            ai_slop_score=$score
            ai_slop_details="$details"
            ;;
    esac

    overall_score=$((overall_score + score))
}

# 1. Architecture & Structure Review
review_architecture() {
    log_category "1. Architecture & Structure"
    local score=2
    local details=""

    # Run architecture analysis only when a baseline is actually required.
    if [[ -x "$script_dir/analyze-architecture.sh" ]] && architecture_baseline_required "$repo_root"; then
        log_status "INFO" "Analyzing architecture..."
        if "$script_dir/analyze-architecture.sh" >/dev/null 2>&1; then
            details+="✓ Architecture analysis completed\n"
        else
            details+="⚠ Architecture analysis had issues\n"
            score=1
        fi
    else
        details+="✓ Architecture analysis deferred for greenfield repo without source/manifests\n"
    fi

    # Run codebase scan
    if [[ -x "$script_dir/scan-codebase.sh" ]]; then
        log_status "INFO" "Scanning codebase structure..."
        local scan_output
        scan_output=$("$script_dir/scan-codebase.sh" 2>&1 || true)
        if [[ $? -eq 0 ]]; then
            details+="✓ Codebase scan successful\n"
        else
            details+="⚠ Codebase scan encountered issues\n"
            score=1
        fi
    fi

    # Validate architecture boundaries
    if [[ -x "$script_dir/validate-architecture.sh" ]]; then
        log_status "INFO" "Validating architecture boundaries..."
        if "$script_dir/validate-architecture.sh" >/dev/null 2>&1; then
            details+="✓ Architecture boundaries valid\n"
            log_status "PASS" "Architecture validation passed"
        else
            details+="✗ Architecture boundary violations detected\n"
            log_status "FAIL" "Architecture validation failed"
            score=0
        fi
    else
        details+="- Architecture validation script not found\n"
    fi

    # Validate constitutional compliance
    if [[ -x "$script_dir/validate-constitution.sh" ]]; then
        log_status "INFO" "Validating constitutional compliance..."
        if "$script_dir/validate-constitution.sh" >/dev/null 2>&1; then
            details+="✓ Constitutional compliance validated\n"
            log_status "PASS" "Constitutional validation passed"
        else
            details+="✗ Constitutional violations detected\n"
            log_status "FAIL" "Constitutional validation failed"
            score=0
        fi
    else
        details+="- Constitutional validation script not found"
        score=1
    fi

    score_category "architecture" $score "$details"
}

# 2. Code Quality & Conventions Review
review_code_quality() {
    log_category "2. Code Quality & Conventions"
    local score=2
    local details=""

    # Validate conventions
    if [[ -x "$script_dir/validate-conventions.sh" ]]; then
        log_status "INFO" "Validating code conventions..."
        if "$script_dir/validate-conventions.sh" >/dev/null 2>&1; then
            details+="✓ Code conventions validated\n"
            log_status "PASS" "Code conventions check passed"
        else
            details+="✗ Code convention violations found\n"
            log_status "FAIL" "Code conventions check failed"
            score=0
        fi
    else
        details+="- Convention validation script not found\n"
        score=1
    fi

    # Run linting
    if [[ -x "$script_dir/run-lint.sh" ]]; then
        log_status "INFO" "Running linting checks..."
        local lint_output
        lint_output=$("$script_dir/run-lint.sh" 2>&1 || true)
        if [[ $? -eq 0 ]]; then
            details+="✓ Linting passed\n"
            log_status "PASS" "Linting check passed"
        else
            local error_count
            error_count=$(echo "$lint_output" | grep -c "error\|Error\|ERROR" || true)
            if [[ $error_count -gt 0 ]]; then
                details+="✗ $error_count linting errors found\n"
                log_status "FAIL" "Linting failed with $error_count errors"
                score=0
            else
                details+="⚠ Linting warnings present\n"
                log_status "WARN" "Linting passed with warnings"
                score=1
            fi
        fi
    else
        details+="- Linting script not found\n"
        score=1
    fi

    # Type checking
    if [[ -x "$script_dir/run-type-check.sh" ]]; then
        log_status "INFO" "Running type checks..."
        if "$script_dir/run-type-check.sh" >/dev/null 2>&1; then
            details+="✓ Type checking passed\n"
            log_status "PASS" "Type checking passed"
        else
            details+="✗ Type checking errors found\n"
            log_status "FAIL" "Type checking failed"
            score=0
        fi
    else
        details+="- Type checking script not found\n"
        score=1
    fi

    score_category "code_quality" $score "$details"
}

# 3. Testing & Coverage Review
review_testing() {
    log_category "3. Testing & Coverage"
    local score=2
    local details=""

    # Run tests
    if [[ -x "$script_dir/run-tests.sh" ]]; then
        log_status "INFO" "Running test suite..."
        local test_output
        test_output=$("$script_dir/run-tests.sh" --json 2>&1 || true)
        local test_exit_code=$?

        if [[ $test_exit_code -eq 0 ]]; then
            details+="✓ All tests passed\n"
            log_status "PASS" "Test suite passed"

            # Check for coverage information
            if echo "$test_output" | grep -q "coverage\|Coverage"; then
                local coverage_line
                coverage_line=$(echo "$test_output" | grep -i "coverage" | head -n1 || true)
                details+="✓ Coverage: $coverage_line\n"

                # Extract coverage percentage if possible
                local coverage_pct
                coverage_pct=$(echo "$coverage_line" | grep -oE '[0-9]+%' | head -n1 || true)
                if [[ -n "$coverage_pct" ]]; then
                    local pct_num
                    pct_num=$(echo "$coverage_pct" | tr -d '%')
                    if [[ $pct_num -lt 70 ]]; then
                        details+="⚠ Coverage below 70% threshold\n"
                        log_status "WARN" "Test coverage below recommended threshold"
                        score=1
                    fi
                fi
            else
                details+="- No coverage information available\n"
                score=1
            fi
        else
            local failed_tests
            failed_tests=$(echo "$test_output" | grep -c "FAILED\|failed\|FAIL" || true)
            details+="✗ $failed_tests test(s) failed\n"
            log_status "FAIL" "Test suite failed ($failed_tests failures)"
            score=0
        fi
    else
        details+="- Test script not found\n"
        log_status "WARN" "No test script available"
        score=1
    fi

    score_category "testing" $score "$details"
}

# 4. Security & Compliance Review
review_security() {
    log_category "4. Security & Compliance"
    local score=2
    local details=""

    # Run security scan
    if [[ -x "$script_dir/security-scan.sh" ]]; then
        log_status "INFO" "Running security scan..."
        local security_output
        security_output=$("$script_dir/security-scan.sh" 2>&1 || true)
        if [[ $? -eq 0 ]]; then
            details+="✓ Security scan passed\n"
            log_status "PASS" "Security scan passed"
        else
            local vuln_count
            vuln_count=$(echo "$security_output" | grep -c "vulnerability\|Vulnerability\|VULNERABILITY\|HIGH\|CRITICAL" || true)
            if [[ $vuln_count -gt 0 ]]; then
                details+="✗ $vuln_count security vulnerabilities found\n"
                log_status "FAIL" "Security vulnerabilities detected"
                score=0
            else
                details+="⚠ Security scan completed with warnings\n"
                log_status "WARN" "Security scan passed with warnings"
                score=1
            fi
        fi
    else
        details+="- Security scan script not found\n"
        score=1
    fi

    # Check for sensitive files
    log_status "INFO" "Checking for sensitive data..."
    local sensitive_patterns=("password" "secret" "key" "token" "api_key" "private")
    local sensitive_found=false

    for pattern in "${sensitive_patterns[@]}"; do
        if find . -type f \( -name "*.py" -o -name "*.js" -o -name "*.ts" -o -name "*.go" -o -name "*.java" \) \
           -not -path './.git/*' -not -path './node_modules/*' -not -path './.venv/*' \
           -exec grep -l -i "$pattern" {} \; 2>/dev/null | head -n1 | grep -q .; then
            sensitive_found=true
            break
        fi
    done

    if ! $sensitive_found; then
        details+="✓ No obvious sensitive data in code\n"
    else
        details+="⚠ Potential sensitive data found in code files\n"
        score=1
    fi

    score_category "security" $score "$details"
}

# 5. CI/CD & Deployment Review
review_cicd() {
    log_category "5. CI/CD & Deployment"
    local score=2
    local details=""

    # Check branch status
    if [[ -x "$script_dir/branch-status.sh" ]]; then
        log_status "INFO" "Checking branch status..."
        if "$script_dir/branch-status.sh" >/dev/null 2>&1; then
            details+="✓ Branch status clean\n"
            log_status "PASS" "Branch status check passed"
        else
            details+="⚠ Branch status issues detected\n"
            log_status "WARN" "Branch status check has warnings"
            score=1
        fi
    fi

    # Check CI workflows
    if [[ -d ".github/workflows" ]]; then
        local workflow_count
        workflow_count=$(find .github/workflows -name "*.yml" -o -name "*.yaml" | wc -l)
        if [[ $workflow_count -gt 0 ]]; then
            details+="✓ $workflow_count CI workflow(s) found\n"
            log_status "PASS" "CI workflows present"
        else
            details+="- No CI workflows found\n"
            score=1
        fi
    else
        details+="- No .github/workflows directory\n"
        score=1
    fi

    details+="✓ Deployment/finalize checks are push-owned and evaluated during /gbm.push\n"
    log_status "INFO" "Deployment readiness is evaluated by /gbm.push, not /gbm.review"

    score_category "cicd" $score "$details"
}

# 6. Documentation & Maintenance Review
review_documentation() {
    log_category "6. Documentation & Maintenance"
    local score=2
    local details=""

    # Check for essential documentation
    local essential_docs=("README.md" "CONTRIBUTING.md" "CHANGELOG.md")
    local missing_docs=()

    for doc in "${essential_docs[@]}"; do
        if [[ -f "$doc" ]]; then
            details+="✓ $doc present\n"
        else
            missing_docs+=("$doc")
        fi
    done

    if [[ ${#missing_docs[@]} -eq 0 ]]; then
        log_status "PASS" "Essential documentation present"
    elif [[ ${#missing_docs[@]} -le 1 ]]; then
        details+="⚠ Missing: ${missing_docs[*]}\n"
        log_status "WARN" "Some documentation missing"
        score=1
    else
        details+="✗ Missing: ${missing_docs[*]}\n"
        log_status "FAIL" "Critical documentation missing"
        score=0
    fi

    # Check for code organization documentation
    if [[ -f "docs/ARCHITECTURE.md" ]] || [[ -f "ARCHITECTURE.md" ]]; then
        details+="✓ Architecture documentation found\n"
    else
        details+="- No architecture documentation\n"
        score=1
    fi

    # Check git history health
    local commit_count
    commit_count=$(git rev-list --count HEAD 2>/dev/null || echo "0")
    if [[ $commit_count -gt 1 ]]; then
        details+="✓ $commit_count commits in history\n"
    else
        details+="⚠ Limited git history\n"
        score=1
    fi

    score_category "documentation" $score "$details"
}

# 7. AI Slop & Diff Hygiene Review
#
# Delegates to the Python governance runner for ai_slop_gate_mode evaluation
# when the gobuildme CLI is available.  Falls back to the inline shell
# implementation when the CLI is not installed.
review_ai_slop() {
    log_category "7. AI Slop & Diff Hygiene"
    local score=2
    local details=""
    local mode
    mode="$(resolve_ai_slop_gate_mode)"

    # Attempt delegation to governance runner (canonical evaluator).
    if command -v gobuildme >/dev/null 2>&1; then
        local gov_output gov_exit
        set +e
        gov_output=$(gobuildme governance run --gates ai_slop_gate_mode --workflow-mode "$mode" --json 2>&1)
        gov_exit=$?
        set -e

        if [ -n "$gov_output" ]; then
            local gov_status gov_mode gov_summary gov_blocking
            gov_status=$(printf '%s' "$gov_output" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read().strip())
    r = d.get("results", [{}])[0]
    print(r.get("status", "error"))
except Exception:
    print("error")
' 2>/dev/null || echo "error")
            gov_mode=$(printf '%s' "$gov_output" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read().strip())
    r = d.get("results", [{}])[0]
    print(r.get("mode", "unknown"))
except Exception:
    print("unknown")
' 2>/dev/null || echo "unknown")
            gov_summary=$(printf '%s' "$gov_output" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read().strip())
    r = d.get("results", [{}])[0]
    print(r.get("summary", ""))
except Exception:
    print("")
' 2>/dev/null || echo "")
            gov_blocking=$(printf '%s' "$gov_output" | python3 -c '
import json, sys
try:
    d = json.loads(sys.stdin.read().strip())
    r = d.get("results", [{}])[0]
    print(r.get("blocking", False))
except Exception:
    print("False")
' 2>/dev/null || echo "False")

            details+="mode: $gov_mode (via governance runner)\n"
            details+="$gov_summary\n"

            case "$gov_status" in
                pass|skip)
                    score=2
                    log_status "PASS" "AI-slop gate passed (governance runner)"
                    ;;
                fail)
                    if [ "$gov_blocking" = "True" ]; then
                        score=0
                        log_status "FAIL" "AI-slop gate failed — blocking (governance runner)"
                    else
                        score=1
                        log_status "WARN" "AI-slop gate warnings (governance runner)"
                    fi
                    ;;
                *)
                    score=1
                    log_status "WARN" "AI-slop gate returned status=$gov_status (governance runner)"
                    ;;
            esac

            score_category "ai_slop" "$score" "$details"
            return
        fi
        # If gov_output is empty, fall through to inline implementation.
        details+="⚠ Governance runner produced no output — falling back to inline checks\n"
    fi

    # Inline fallback — used when gobuildme CLI is not available.
    details+="mode: $mode\n"

    if [[ "$mode" == "off" ]]; then
        details+="✓ ai_slop_gate_mode=off (checks skipped)\n"
        log_status "PASS" "AI-slop gate disabled (off)"
        score_category "ai_slop" 2 "$details"
        return
    fi

    if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        details+="⚠ Not a git repository; diff-first checks unavailable\n"
        log_status "WARN" "AI-slop checks skipped (no git repository)"
        score_category "ai_slop" 1 "$details"
        return
    fi

    local default_branch merge_base diff_text
    default_branch="$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')"
    if [[ -n "$default_branch" ]]; then
        merge_base="$(git merge-base "origin/$default_branch" HEAD 2>/dev/null || git merge-base "$default_branch" HEAD 2>/dev/null || echo "")"
    else
        merge_base=""
    fi

    diff_text=""
    if [[ -n "$merge_base" ]]; then
        diff_text+=$'\n'"$(git diff -U0 "$merge_base"..HEAD 2>/dev/null || true)"
    fi
    diff_text+=$'\n'"$(git diff -U0 2>/dev/null || true)"
    diff_text+=$'\n'"$(git diff --cached -U0 2>/dev/null || true)"

    local added_lines
    added_lines="$(printf '%s\n' "$diff_text" | grep -E '^\+[^+]' || true)"
    local added_count
    added_count="$(printf '%s\n' "$added_lines" | sed '/^$/d' | wc -l | tr -d ' ')"

    if [[ "${added_count:-0}" -eq 0 ]]; then
        details+="⚠ No added diff lines detected; diff-first evidence unavailable\n"
        log_status "WARN" "No diff evidence found for AI-slop checks"
        score=1
        if [[ "$mode" == "strict" ]]; then
            score=0
        fi
        score_category "ai_slop" "$score" "$details"
        return
    fi

    local fail_count=0
    local warn_count=0

    # Check 1: anti-stub / placeholder detector (fail)
    local stub_hits
    stub_hits="$(printf '%s\n' "$added_lines" | grep -E -i 'TODO|FIXME|NotImplementedError|placeholder|stub|pass[[:space:]]*($|#)|throw new Error\("TODO"|return[[:space:]]+null[[:space:]]*;' || true)"
    if [[ -n "$stub_hits" ]]; then
        fail_count=$((fail_count + 1))
        details+="✗ Anti-stub detector triggered (placeholder/TODO patterns in added lines)\n"
    else
        details+="✓ Anti-stub detector clean\n"
    fi

    # Check 2: duplication growth detector (warn)
    local dup_count
    dup_count="$(printf '%s\n' "$added_lines" | sed 's/^[+]//' | sed 's/[[:space:]]\+/ /g' | sed 's/^ *//; s/ *$//' | grep -vE '^(#|//|/\*|\*|{|}|;)?$' | awk 'length($0)>=24{print}' | sort | uniq -c | awk '$1>=3{c++} END{print c+0}')"
    if [[ "${dup_count:-0}" -gt 0 ]]; then
        warn_count=$((warn_count + 1))
        details+="⚠ Duplication growth detected (repeated added lines: $dup_count)\n"
    else
        details+="✓ Duplication growth check clean\n"
    fi

    # Check 3: complexity spike heuristic (warn)
    local complexity_tokens
    complexity_tokens="$(printf '%s\n' "$added_lines" | grep -E -c '\b(if|elif|else if|switch|case|for|while|catch)\b' || true)"
    if [[ "${complexity_tokens:-0}" -ge 40 ]] || [[ "${added_count:-0}" -ge 250 ]]; then
        warn_count=$((warn_count + 1))
        details+="⚠ Complexity spike heuristic triggered (added_lines=$added_count, control_tokens=$complexity_tokens)\n"
    else
        details+="✓ Complexity spike heuristic clean\n"
    fi

    # Check 4: diff-first evidence (pass when we had added lines)
    details+="✓ Diff-first evidence present ($added_count added line(s))\n"

    if [[ "$fail_count" -gt 0 ]]; then
        score=0
        log_status "FAIL" "AI-slop check failed (blocking patterns detected)"
    elif [[ "$warn_count" -gt 0 ]]; then
        if [[ "$mode" == "strict" ]]; then
            score=0
            log_status "FAIL" "AI-slop strict mode failed on warning-level findings"
        else
            score=1
            log_status "WARN" "AI-slop warnings detected"
        fi
    else
        score=2
        log_status "PASS" "AI-slop checks passed"
    fi

    score_category "ai_slop" "$score" "$details"
}

# Generate comprehensive report
generate_report() {
    log_header "COMPREHENSIVE PROJECT REVIEW REPORT"

    # Calculate overall health score
    local max_score=$((total_categories * 2))
    local health_percentage=$(( (overall_score * 100) / max_score ))

    echo -e "${BOLD}Overall Project Health: $health_percentage% ($overall_score/$max_score)${NC}\n"

    # Health status
    if [[ $health_percentage -ge 90 ]]; then
        echo -e "${PASS} ${GREEN}${BOLD}EXCELLENT${NC} - Project is in excellent condition"
    elif [[ $health_percentage -ge 75 ]]; then
        echo -e "${WARN} ${YELLOW}${BOLD}GOOD${NC} - Project is in good condition with minor issues"
    elif [[ $health_percentage -ge 60 ]]; then
        echo -e "${WARN} ${YELLOW}${BOLD}FAIR${NC} - Project needs attention in several areas"
    else
        echo -e "${FAIL} ${RED}${BOLD}POOR${NC} - Project has significant issues requiring immediate attention"
    fi

    echo -e "\n${BOLD}Category Breakdown:${NC}\n"

    # Display category results
    local categories=("architecture" "code_quality" "testing" "security" "cicd" "documentation" "ai_slop")
    local category_names=("Architecture & Structure" "Code Quality & Conventions" "Testing & Coverage" "Security & Compliance" "CI/CD & Deployment" "Documentation & Maintenance" "AI Slop & Diff Hygiene")

    for i in "${!categories[@]}"; do
        local cat="${categories[$i]}"
        local name="${category_names[$i]}"
        local score
        local details

        case $cat in
            "architecture")
                score=$architecture_score
                details="$architecture_details"
                ;;
            "code_quality")
                score=$code_quality_score
                details="$code_quality_details"
                ;;
            "testing")
                score=$testing_score
                details="$testing_details"
                ;;
            "security")
                score=$security_score
                details="$security_details"
                ;;
            "cicd")
                score=$cicd_score
                details="$cicd_details"
                ;;
            "documentation")
                score=$documentation_score
                details="$documentation_details"
                ;;
            "ai_slop")
                score=$ai_slop_score
                details="$ai_slop_details"
                ;;
        esac

        echo -e "${BOLD}${name}:${NC}"
        case $score in
            2) echo -e "  ${PASS} ${GREEN}PASS${NC}" ;;
            1) echo -e "  ${WARN} ${YELLOW}WARNING${NC}" ;;
            0) echo -e "  ${FAIL} ${RED}FAIL${NC}" ;;
        esac
        echo -e "$details" | sed 's/^/  /'
        echo
    done

    # Blocking issues
    local blocking_issues=0
    local scores=($architecture_score $code_quality_score $testing_score $security_score $cicd_score $documentation_score $ai_slop_score)
    for score in "${scores[@]}"; do
        if [[ $score -eq 0 ]]; then
            ((blocking_issues++))
        fi
    done

    if [[ $blocking_issues -gt 0 ]]; then
        echo -e "${BOLD}${RED}⚠ BLOCKING ISSUES DETECTED (${blocking_issues})${NC}"
        echo -e "The following categories have critical issues that must be resolved:"

        for i in "${!categories[@]}"; do
            local cat="${categories[$i]}"
            local name="${category_names[$i]}"
            local score

            case $cat in
                "architecture") score=$architecture_score ;;
                "code_quality") score=$code_quality_score ;;
                "testing") score=$testing_score ;;
                "security") score=$security_score ;;
                "cicd") score=$cicd_score ;;
                "documentation") score=$documentation_score ;;
                "ai_slop") score=$ai_slop_score ;;
            esac

            if [[ $score -eq 0 ]]; then
                echo -e "  ${FAIL} ${name}"
            fi
        done
        echo
    fi

    # Recommendations
    echo -e "${BOLD}Next Steps:${NC}"
    if [[ $blocking_issues -gt 0 ]]; then
        echo "1. ${FAIL} Address all blocking issues immediately"
        echo "2. Re-run review after fixes"
        echo "3. Once all issues resolved, run /ready-to-push"
    elif [[ $health_percentage -ge 90 ]]; then
        echo "1. ${PASS} Project ready for deployment"
        echo "2. Consider running /ready-to-push for final validation"
        echo "3. Optional: Run /gbm.preflight for additional verification"
    else
        echo "1. ${WARN} Address warning-level issues in next sprint"
        echo "2. Run /ready-to-push to check deployment readiness"
        echo "3. Consider implementing automated quality gates"
    fi

    echo
    return $blocking_issues
}

# Main execution
main() {
    log_header "Starting Comprehensive Project Review"

    # Run all review categories
    review_architecture
    review_code_quality
    review_testing
    review_security
    review_cicd
    review_documentation
    review_ai_slop

    # Generate final report
    generate_report

    # Exit with appropriate code
    local blocking_issues=$?
    if [[ $blocking_issues -gt 0 ]]; then
        exit 1
    else
        exit 0
    fi
}

# Handle arguments
case "${1:-}" in
    --help|-h)
        echo "Usage: $0 [--help]"
        echo "Performs comprehensive end-to-end project review"
        exit 0
        ;;
    *)
        main "$@"
        ;;
esac
