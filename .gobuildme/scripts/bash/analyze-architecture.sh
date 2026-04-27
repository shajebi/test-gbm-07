#!/usr/bin/env bash
# Purpose : Collect raw architectural data for AI Agent analysis
# Why     : Supports `/specify` phase by gathering structured data that AI Agents
#           can analyze to generate comprehensive architectural insights
# How     : Collects facts about project structure, technology stack, patterns,
#           and integrations in structured format for AI Agent consumption
set -euo pipefail

SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

# Global exclusion directories for grep operations
EXCLUDE_DIRS="--exclude-dir=.git --exclude-dir=.venv --exclude-dir=node_modules --exclude-dir=.gobuildme --exclude-dir=dist --exclude-dir=build --exclude-dir=vendor --exclude-dir=__pycache__"

# =============================================================================
# Existing Data Collection Functions
# =============================================================================

# Collect raw project structure data
collect_project_structure() {
    echo "## Project Structure Data" >> "$OUTFILE"
    echo '```json' >> "$OUTFILE"
    echo '{' >> "$OUTFILE"
    echo '  "directories": [' >> "$OUTFILE"
    find . -maxdepth 3 -type d \
        -not -path './.git*' -not -path './.venv*' -not -path './node_modules*' \
        -not -path './.gobuildme*' | sed 's|^./||' | sed 's/^/    "/' | sed 's/$/"/' | sed '$!s/$/,/' >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"
    echo '  "config_files": [' >> "$OUTFILE"
    (ls -1 composer.json package.json requirements.txt pyproject.toml go.mod Cargo.toml pom.xml build.gradle .env artisan manage.py 2>/dev/null | sed 's/^/    "/' | sed 's/$/"/' | sed '$!s/$/,/' || echo '    ""') >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"
    echo '  "framework_indicators": [' >> "$OUTFILE"
    local indicators=""
    [ -f "artisan" ] && indicators="$indicators\"laravel\","
    [ -f "manage.py" ] && indicators="$indicators\"django\","
    [ -f "package.json" ] && grep -q "express" package.json 2>/dev/null && indicators="$indicators\"express\","
    [ -f "package.json" ] && grep -q "react" package.json 2>/dev/null && indicators="$indicators\"react\","
    [ -f "package.json" ] && grep -q "vue" package.json 2>/dev/null && indicators="$indicators\"vue\","
    [ -f "pom.xml" ] && grep -q "spring" pom.xml 2>/dev/null && indicators="$indicators\"spring\","
    [ -f "go.mod" ] && indicators="$indicators\"go\","
    [ -f "Dockerfile" ] && indicators="$indicators\"docker\","
    [ -f "docker-compose.yml" ] && indicators="$indicators\"docker-compose\","
    [ -d "k8s" ] && indicators="$indicators\"kubernetes\","
    echo "    ${indicators%,}" >> "$OUTFILE"
    echo '  ]' >> "$OUTFILE"
    echo '}' >> "$OUTFILE"
    echo '```' >> "$OUTFILE"
}

# Collect technology stack indicators
collect_technology_indicators() {
    echo >> "$OUTFILE"
    echo "## Technology Stack Indicators" >> "$OUTFILE"
    echo '```json' >> "$OUTFILE"
    echo '{' >> "$OUTFILE"

    # Language detection
    echo '  "languages": {' >> "$OUTFILE"
    local php_files=$(find . -name "*.php" -not -path './.git*' -not -path './vendor*' -not -path './.gobuildme*' | wc -l)
    local js_files=$(find . -name "*.js" -o -name "*.ts" -not -path './.git*' -not -path './node_modules*' -not -path './.gobuildme*' | wc -l)
    local py_files=$(find . -name "*.py" -not -path './.git*' -not -path './.venv*' -not -path './.gobuildme*' | wc -l)
    local java_files=$(find . -name "*.java" -not -path './.git*' -not -path './target*' -not -path './.gobuildme*' | wc -l)
    local go_files=$(find . -name "*.go" -not -path './.git*' -not -path './.gobuildme*' | wc -l)

    [ $php_files -gt 0 ] && echo "    \"php\": $php_files," >> "$OUTFILE"
    [ $js_files -gt 0 ] && echo "    \"javascript\": $js_files," >> "$OUTFILE"
    [ $py_files -gt 0 ] && echo "    \"python\": $py_files," >> "$OUTFILE"
    [ $java_files -gt 0 ] && echo "    \"java\": $java_files," >> "$OUTFILE"
    [ $go_files -gt 0 ] && echo "    \"go\": $go_files," >> "$OUTFILE"
    echo '    "total": 0' >> "$OUTFILE"
    echo '  },' >> "$OUTFILE"

    # Database indicators
    echo '  "database_indicators": [' >> "$OUTFILE"
    local db_indicators=""
    grep -r "mysql\|MySQL" --include="*.env*" --include="*.yml" --include="*.yaml" . >/dev/null 2>&1 && db_indicators="$db_indicators\"mysql\","
    grep -r "postgresql\|postgres" --include="*.env*" --include="*.yml" --include="*.yaml" . >/dev/null 2>&1 && db_indicators="$db_indicators\"postgresql\","
    grep -r "mongodb\|mongo" --include="*.env*" --include="*.yml" --include="*.yaml" . >/dev/null 2>&1 && db_indicators="$db_indicators\"mongodb\","
    grep -r "redis\|Redis" --include="*.env*" --include="*.yml" --include="*.yaml" . >/dev/null 2>&1 && db_indicators="$db_indicators\"redis\","
    grep -r "sqlite\|SQLite" --include="*.env*" --include="*.yml" --include="*.yaml" . >/dev/null 2>&1 && db_indicators="$db_indicators\"sqlite\","
    echo "    ${db_indicators%,}" >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"

    # Infrastructure indicators
    echo '  "infrastructure_indicators": [' >> "$OUTFILE"
    local infra_indicators=""
    [ -f "Dockerfile" ] && infra_indicators="$infra_indicators\"docker\","
    [ -f "docker-compose.yml" ] && infra_indicators="$infra_indicators\"docker-compose\","
    [ -d "k8s" ] && infra_indicators="$infra_indicators\"kubernetes\","
    grep -r "aws\|AWS" --include="*.env*" --include="*.yml" --include="*.tf" . >/dev/null 2>&1 && infra_indicators="$infra_indicators\"aws\","
    grep -r "gcp\|google-cloud" --include="*.env*" --include="*.yml" --include="*.tf" . >/dev/null 2>&1 && infra_indicators="$infra_indicators\"gcp\","
    grep -r "azure\|Azure" --include="*.env*" --include="*.yml" --include="*.tf" . >/dev/null 2>&1 && infra_indicators="$infra_indicators\"azure\","
    echo "    ${infra_indicators%,}" >> "$OUTFILE"
    echo '  ]' >> "$OUTFILE"
    echo '}' >> "$OUTFILE"
    echo '```' >> "$OUTFILE"
}

# Collect architectural pattern indicators
collect_architectural_patterns() {
    echo >> "$OUTFILE"
    echo "## Architectural Pattern Indicators" >> "$OUTFILE"
    echo '```json' >> "$OUTFILE"
    echo '{' >> "$OUTFILE"

    # MVC pattern indicators
    echo '  "mvc_indicators": {' >> "$OUTFILE"
    echo "    \"models_dir\": $([ -d "models" ] || [ -d "app/Models" ] && echo "true" || echo "false")," >> "$OUTFILE"
    echo "    \"views_dir\": $([ -d "views" ] || [ -d "resources/views" ] || [ -d "templates" ] && echo "true" || echo "false")," >> "$OUTFILE"
    echo "    \"controllers_dir\": $([ -d "controllers" ] || [ -d "app/Http/Controllers" ] || [ -d "app/Controllers" ] && echo "true" || echo "false")" >> "$OUTFILE"
    echo '  },' >> "$OUTFILE"

    # Microservices indicators
    echo '  "microservices_indicators": {' >> "$OUTFILE"
    echo "    \"docker_compose\": $([ -f "docker-compose.yml" ] && echo "true" || echo "false")," >> "$OUTFILE"
    echo "    \"dockerfile\": $([ -f "Dockerfile" ] && echo "true" || echo "false")," >> "$OUTFILE"
    echo "    \"kubernetes\": $([ -d "k8s" ] || [ -f "kubernetes.yml" ] && echo "true" || echo "false")," >> "$OUTFILE"
    echo "    \"services_dir\": $([ -d "services" ] || [ -d "microservices" ] && echo "true" || echo "false")" >> "$OUTFILE"
    echo '  },' >> "$OUTFILE"

    # API patterns
    echo '  "api_patterns": [' >> "$OUTFILE"
    local api_patterns=""
    grep -r "/api/v[0-9]" . >/dev/null 2>&1 && api_patterns="$api_patterns\"versioned_api\","
    grep -r "graphql\|GraphQL" . >/dev/null 2>&1 && api_patterns="$api_patterns\"graphql\","
    grep -r "Route::\|@app.route\|app\.\(get\|post\)" . >/dev/null 2>&1 && api_patterns="$api_patterns\"rest_api\","
    echo "    ${api_patterns%,}" >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"

    # Event-driven patterns
    echo '  "event_driven_indicators": [' >> "$OUTFILE"
    local event_patterns=""
    grep -r "event\|Event" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && event_patterns="$event_patterns\"events\","
    grep -r "listener\|Listener" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && event_patterns="$event_patterns\"listeners\","
    grep -r "queue\|Queue" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && event_patterns="$event_patterns\"queues\","
    grep -r "observer\|Observer" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && event_patterns="$event_patterns\"observers\","
    echo "    ${event_patterns%,}" >> "$OUTFILE"
    echo '  ]' >> "$OUTFILE"
    echo '}' >> "$OUTFILE"
    echo '```' >> "$OUTFILE"
}

# Collect security and integration indicators
collect_security_integration_indicators() {
    echo >> "$OUTFILE"
    echo "## Security & Integration Indicators" >> "$OUTFILE"
    echo '```json' >> "$OUTFILE"
    echo '{' >> "$OUTFILE"

    # Authentication indicators
    echo '  "authentication_indicators": [' >> "$OUTFILE"
    local auth_indicators=""
    grep -r "jwt\|JWT" --include="*.env*" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && auth_indicators="$auth_indicators\"jwt\","
    grep -r "oauth\|OAuth" --include="*.env*" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && auth_indicators="$auth_indicators\"oauth\","
    grep -r "passport" --include="*.php" --include="*.js" . >/dev/null 2>&1 && auth_indicators="$auth_indicators\"passport\","
    grep -r "session\|Session" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && auth_indicators="$auth_indicators\"session\","
    echo "    ${auth_indicators%,}" >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"

    # Authorization indicators
    echo '  "authorization_indicators": [' >> "$OUTFILE"
    local authz_indicators=""
    grep -r "role\|Role" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && authz_indicators="$authz_indicators\"roles\","
    grep -r "permission\|Permission" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && authz_indicators="$authz_indicators\"permissions\","
    grep -r "policy\|Policy" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && authz_indicators="$authz_indicators\"policies\","
    grep -r "middleware.*auth" --include="*.php" --include="*.py" --include="*.js" . >/dev/null 2>&1 && authz_indicators="$authz_indicators\"middleware\","
    echo "    ${authz_indicators%,}" >> "$OUTFILE"
    echo '  ],' >> "$OUTFILE"

    # External service indicators
    echo '  "external_service_indicators": [' >> "$OUTFILE"
    local external_indicators=""
    grep -r "stripe\|paypal" --include="*.env*" . >/dev/null 2>&1 && external_indicators="$external_indicators\"payment_gateway\","
    grep -r "smtp\|sendgrid\|mailgun" --include="*.env*" . >/dev/null 2>&1 && external_indicators="$external_indicators\"email_service\","
    grep -r "s3\|S3\|aws.*storage" --include="*.env*" . >/dev/null 2>&1 && external_indicators="$external_indicators\"cloud_storage\","
    grep -r "sentry\|bugsnag" --include="*.env*" . >/dev/null 2>&1 && external_indicators="$external_indicators\"error_tracking\","
    grep -r "analytics\|tracking" --include="*.env*" . >/dev/null 2>&1 && external_indicators="$external_indicators\"analytics\","
    echo "    ${external_indicators%,}" >> "$OUTFILE"
    echo '  ]' >> "$OUTFILE"
    echo '}' >> "$OUTFILE"
    echo '```' >> "$OUTFILE"
}

# Generate final data summary for AI Agent
generate_data_summary() {
    echo >> "$OUTFILE"
    echo "## Data Collection Summary" >> "$OUTFILE"
    echo '```json' >> "$OUTFILE"
    echo '{' >> "$OUTFILE"
    echo '  "collection_metadata": {' >> "$OUTFILE"
    echo >> "$OUTFILE"
    echo "    \"project_root\": \"$(pwd)\"," >> "$OUTFILE"
    echo '    "analysis_version": "3.0",' >> "$OUTFILE"
    echo '    "data_collector": "GoBuildMe Architecture Data Collector"' >> "$OUTFILE"
    echo '  },' >> "$OUTFILE"
    echo '  "ai_agent_instructions": {' >> "$OUTFILE"
    echo '    "purpose": "Generate comprehensive architectural analysis from collected data",' >> "$OUTFILE"
    echo '    "focus": "High-level strategic architectural insights and system design understanding",' >> "$OUTFILE"
    echo '    "output_format": "Executive-level architectural documentation with business context",' >> "$OUTFILE"
    echo '    "analysis_areas": ["architectural_style", "technology_decisions", "component_relationships", "scalability_patterns", "security_architecture", "integration_landscape", "flow_diagrams", "dependency_graph", "module_architecture"]' >> "$OUTFILE"
    echo '  }' >> "$OUTFILE"
    echo '}' >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    echo >> "$OUTFILE"
    echo "---" >> "$OUTFILE"
    echo "**Next Step**: This raw data should be analyzed by an AI Agent to generate comprehensive architectural insights and strategic recommendations." >> "$OUTFILE"
}

# =============================================================================
# New Data Collection Functions (v3.0)
# =============================================================================

# Collect module-to-module import graph
# Cap: first 50 matches per language
collect_import_graph() {
    local MAX_ENTRIES=50
    echo >> "$OUTFILE"
    echo "## Import Graph" >> "$OUTFILE"

    # Python imports
    local py_total=0
    local py_results=""
    py_results=$(grep -rn $EXCLUDE_DIRS --include="*.py" "^from \|^import " . 2>/dev/null || true)
    if [[ -n "$py_results" ]]; then
        py_total=$(echo "$py_results" | wc -l | tr -d ' ')
        echo "### Python Imports" >> "$OUTFILE"
        echo '```' >> "$OUTFILE"
        echo "$py_results" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$py_total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $py_total)" >> "$OUTFILE"
        fi
        echo '```' >> "$OUTFILE"
    fi

    # JavaScript/TypeScript imports
    local js_total=0
    local js_results=""
    js_results=$(grep -rn $EXCLUDE_DIRS --include="*.js" --include="*.ts" --include="*.jsx" --include="*.tsx" "^import \|require(" . 2>/dev/null || true)
    if [[ -n "$js_results" ]]; then
        js_total=$(echo "$js_results" | wc -l | tr -d ' ')
        echo "### JavaScript/TypeScript Imports" >> "$OUTFILE"
        echo '```' >> "$OUTFILE"
        echo "$js_results" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$js_total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $js_total)" >> "$OUTFILE"
        fi
        echo '```' >> "$OUTFILE"
    fi

    # Go imports
    local go_results=""
    go_results=$(grep -rn $EXCLUDE_DIRS --include="*.go" "^import " . 2>/dev/null || true)
    if [[ -n "$go_results" ]]; then
        local go_total
        go_total=$(echo "$go_results" | wc -l | tr -d ' ')
        echo "### Go Imports" >> "$OUTFILE"
        echo '```' >> "$OUTFILE"
        echo "$go_results" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$go_total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $go_total)" >> "$OUTFILE"
        fi
        echo '```' >> "$OUTFILE"
    fi

    # Java imports
    local java_results=""
    java_results=$(grep -rn $EXCLUDE_DIRS --include="*.java" "^import " . 2>/dev/null || true)
    if [[ -n "$java_results" ]]; then
        local java_total
        java_total=$(echo "$java_results" | wc -l | tr -d ' ')
        echo "### Java Imports" >> "$OUTFILE"
        echo '```' >> "$OUTFILE"
        echo "$java_results" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$java_total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $java_total)" >> "$OUTFILE"
        fi
        echo '```' >> "$OUTFILE"
    fi
}

# Collect API route definitions and HTTP methods
# Cap: first 50 routes
collect_route_definitions() {
    local MAX_ENTRIES=50
    echo >> "$OUTFILE"
    echo "## Route Definitions" >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    local routes=""
    # Python: Flask/FastAPI/Django decorators
    routes=$(grep -rn $EXCLUDE_DIRS --include="*.py" \
        "@app\.\(get\|post\|put\|delete\|patch\|route\)\|@router\.\(get\|post\|put\|delete\|patch\)\|urlpatterns\|path(" \
        . 2>/dev/null || true)

    # JS/TS: Express/Fastify/Koa
    local js_routes=""
    js_routes=$(grep -rn $EXCLUDE_DIRS --include="*.js" --include="*.ts" \
        "app\.\(get\|post\|put\|delete\|patch\)\|router\.\(get\|post\|put\|delete\|patch\)" \
        . 2>/dev/null || true)
    if [[ -n "$js_routes" ]]; then
        routes="${routes}${routes:+
}${js_routes}"
    fi

    # Java: Spring Boot
    local java_routes=""
    java_routes=$(grep -rn $EXCLUDE_DIRS --include="*.java" \
        "@RequestMapping\|@GetMapping\|@PostMapping\|@PutMapping\|@DeleteMapping\|@PatchMapping" \
        . 2>/dev/null || true)
    if [[ -n "$java_routes" ]]; then
        routes="${routes}${routes:+
}${java_routes}"
    fi

    # Go: net/http, gorilla/mux, gin
    local go_routes=""
    go_routes=$(grep -rn $EXCLUDE_DIRS --include="*.go" \
        "HandleFunc\|Handle(\|\.GET(\|\.POST(\|\.PUT(\|\.DELETE(" \
        . 2>/dev/null || true)
    if [[ -n "$go_routes" ]]; then
        routes="${routes}${routes:+
}${go_routes}"
    fi

    if [[ -n "$routes" ]]; then
        local total
        total=$(echo "$routes" | wc -l | tr -d ' ')
        echo "$routes" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $total)" >> "$OUTFILE"
        fi
    else
        echo "No route definitions detected" >> "$OUTFILE"
    fi
    echo '```' >> "$OUTFILE"
}

# Collect class definitions with inheritance/implements
# Cap: first 50 classes
collect_class_hierarchy() {
    local MAX_ENTRIES=50
    echo >> "$OUTFILE"
    echo "## Class Hierarchy" >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    local classes=""
    # Python classes with inheritance
    classes=$(grep -rn $EXCLUDE_DIRS --include="*.py" "^class .*(" . 2>/dev/null || true)

    # JS/TS classes with extends
    local js_classes=""
    js_classes=$(grep -rn $EXCLUDE_DIRS --include="*.js" --include="*.ts" --include="*.jsx" --include="*.tsx" \
        "class .* extends \|class .* implements " . 2>/dev/null || true)
    if [[ -n "$js_classes" ]]; then
        classes="${classes}${classes:+
}${js_classes}"
    fi

    # Java classes
    local java_classes=""
    java_classes=$(grep -rn $EXCLUDE_DIRS --include="*.java" \
        "class .* extends \|class .* implements \|interface .* extends " . 2>/dev/null || true)
    if [[ -n "$java_classes" ]]; then
        classes="${classes}${classes:+
}${java_classes}"
    fi

    # Go struct types
    local go_structs=""
    go_structs=$(grep -rn $EXCLUDE_DIRS --include="*.go" "^type .* struct" . 2>/dev/null || true)
    if [[ -n "$go_structs" ]]; then
        classes="${classes}${classes:+
}${go_structs}"
    fi

    if [[ -n "$classes" ]]; then
        local total
        total=$(echo "$classes" | wc -l | tr -d ' ')
        echo "$classes" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $total)" >> "$OUTFILE"
        fi
    else
        echo "No class hierarchy detected" >> "$OUTFILE"
    fi
    echo '```' >> "$OUTFILE"
}

# Collect entry points (main files, CLI commands, workers)
# Cap: first 30 entries
collect_entry_points() {
    local MAX_ENTRIES=30
    echo >> "$OUTFILE"
    echo "## Entry Points" >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    local entries=""
    # Python: if __name__ == "__main__", @click.command, FastAPI/Flask app instances
    entries=$(grep -rn $EXCLUDE_DIRS --include="*.py" \
        'if __name__.*__main__\|@click\.\(command\|group\)\|app = FastAPI\|app = Flask\|def main(' \
        . 2>/dev/null || true)

    # JS/TS: main entry patterns
    local js_entries=""
    js_entries=$(grep -rn $EXCLUDE_DIRS --include="*.js" --include="*.ts" \
        "app\.listen(\|server\.listen(\|createServer(\|program\.parse(" \
        . 2>/dev/null || true)
    if [[ -n "$js_entries" ]]; then
        entries="${entries}${entries:+
}${js_entries}"
    fi

    # Go: func main()
    local go_entries=""
    go_entries=$(grep -rn $EXCLUDE_DIRS --include="*.go" "^func main()" . 2>/dev/null || true)
    if [[ -n "$go_entries" ]]; then
        entries="${entries}${entries:+
}${go_entries}"
    fi

    # Java: public static void main
    local java_entries=""
    java_entries=$(grep -rn $EXCLUDE_DIRS --include="*.java" "public static void main" . 2>/dev/null || true)
    if [[ -n "$java_entries" ]]; then
        entries="${entries}${entries:+
}${java_entries}"
    fi

    if [[ -n "$entries" ]]; then
        local total
        total=$(echo "$entries" | wc -l | tr -d ' ')
        echo "$entries" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $total)" >> "$OUTFILE"
        fi
    else
        echo "No entry points detected" >> "$OUTFILE"
    fi
    echo '```' >> "$OUTFILE"
}

# Collect state/enum patterns for state machine diagrams
# Cap: first 30 patterns
collect_state_patterns() {
    local MAX_ENTRIES=30
    echo >> "$OUTFILE"
    echo "## State Patterns" >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    local patterns=""
    # Python: Enum classes, Status/State fields
    patterns=$(grep -rn $EXCLUDE_DIRS --include="*.py" \
        "class.*Enum\|class.*Status\|class.*State\|PENDING\|PROCESSING\|COMPLETED\|FAILED\|ACTIVE\|INACTIVE" \
        . 2>/dev/null || true)

    # JS/TS: enum/const status patterns
    local js_patterns=""
    js_patterns=$(grep -rn $EXCLUDE_DIRS --include="*.js" --include="*.ts" \
        "enum.*Status\|enum.*State\|PENDING\|PROCESSING\|COMPLETED\|FAILED" \
        . 2>/dev/null || true)
    if [[ -n "$js_patterns" ]]; then
        patterns="${patterns}${patterns:+
}${js_patterns}"
    fi

    # Java: enum Status/State
    local java_patterns=""
    java_patterns=$(grep -rn $EXCLUDE_DIRS --include="*.java" \
        "enum.*Status\|enum.*State\|PENDING\|PROCESSING\|COMPLETED\|FAILED" \
        . 2>/dev/null || true)
    if [[ -n "$java_patterns" ]]; then
        patterns="${patterns}${patterns:+
}${java_patterns}"
    fi

    # Go: type State/Status
    local go_patterns=""
    go_patterns=$(grep -rn $EXCLUDE_DIRS --include="*.go" \
        "type.*State\|type.*Status\|StatusPending\|StatusCompleted\|StatusFailed" \
        . 2>/dev/null || true)
    if [[ -n "$go_patterns" ]]; then
        patterns="${patterns}${patterns:+
}${go_patterns}"
    fi

    if [[ -n "$patterns" ]]; then
        local total
        total=$(echo "$patterns" | wc -l | tr -d ' ')
        echo "$patterns" | head -n "$MAX_ENTRIES" >> "$OUTFILE"
        if [[ "$total" -gt "$MAX_ENTRIES" ]]; then
            echo "... (truncated, showing first $MAX_ENTRIES of $total)" >> "$OUTFILE"
        fi
    else
        echo "No state patterns detected" >> "$OUTFILE"
    fi
    echo '```' >> "$OUTFILE"
}

# Collect monorepo module information
# Cap: first 20 modules
# Uses get_mode() + get_gobuildme_root() for correct module root discovery
collect_monorepo_modules() {
    local MAX_ENTRIES=20
    local mode
    mode=$(get_mode)

    # Single repos use component-architecture.md, skip module scan
    if [[ "$mode" == "single" ]]; then
        return 0
    fi

    local repo_root
    repo_root=$(get_gobuildme_root) || true

    # Guard: skip if get_gobuildme_root() returns empty
    if [[ -z "$repo_root" ]]; then
        return 0
    fi

    # Guard: check for candidate module containers OR direct-child source files
    local has_candidates=false
    for container in packages apps services modules libs; do
        if [[ -d "$repo_root/$container" ]]; then
            has_candidates=true
            break
        fi
    done

    if [[ "$has_candidates" == "false" ]]; then
        # Check for direct-child source files (uses shared extension list)
        local has_source=false
        for ext in $(list_source_extensions); do
            if find "$repo_root" -maxdepth 1 -type f -name "*.$ext" -print -quit 2>/dev/null | grep -q .; then
                has_source=true
                break
            fi
        done
        if [[ "$has_source" == "false" ]]; then
            return 0
        fi
    fi

    echo >> "$OUTFILE"
    echo "## Monorepo Modules" >> "$OUTFILE"
    echo '```' >> "$OUTFILE"

    local module_count=0
    # Exclusion list for module scanning
    local exclude_pattern="vendor|node_modules|examples|.gobuildme|dist|build|__pycache__|.git"

    # Scan direct children and common package directories (array for space-safe paths)
    local scan_dirs_arr=()
    scan_dirs_arr+=("$repo_root")
    for container in packages apps services modules libs; do
        if [[ -d "$repo_root/$container" ]]; then
            scan_dirs_arr+=("$repo_root/$container")
        fi
    done

    for scan_dir in "${scan_dirs_arr[@]}"; do
        for candidate in "$scan_dir"/*/; do
            [[ -d "$candidate" ]] || continue
            local basename
            basename=$(basename "$candidate")

            # Skip excluded dirs
            if echo "$basename" | grep -qE "$exclude_pattern"; then
                continue
            fi

            # A module must have its own manifest file
            local is_module=false
            for manifest in pyproject.toml package.json go.mod Cargo.toml; do
                if [[ -f "$candidate/$manifest" ]]; then
                    is_module=true
                    break
                fi
            done

            if [[ "$is_module" == "true" ]]; then
                module_count=$((module_count + 1))
                if [[ $module_count -gt $MAX_ENTRIES ]]; then
                    break 2
                fi

                local rel_path="${candidate#$repo_root/}"
                rel_path="${rel_path%/}"
                local file_count
                file_count=$(find "$candidate" -type f -not -path "*/.git/*" -not -path "*/node_modules/*" -not -path "*/__pycache__/*" 2>/dev/null | wc -l | tr -d ' ')

                echo "Module: $basename" >> "$OUTFILE"
                echo "  Path: $rel_path" >> "$OUTFILE"
                echo "  Files: $file_count" >> "$OUTFILE"

                # Extract name from manifest if possible
                if [[ -f "$candidate/package.json" ]]; then
                    local pkg_name
                    pkg_name=$(grep -o '"name"[[:space:]]*:[[:space:]]*"[^"]*"' "$candidate/package.json" 2>/dev/null | head -1 | sed 's/.*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/')
                    if [[ -n "$pkg_name" ]]; then
                        echo "  Package: $pkg_name" >> "$OUTFILE"
                    fi
                elif [[ -f "$candidate/pyproject.toml" ]]; then
                    local proj_name
                    proj_name=$(grep -o 'name = "[^"]*"' "$candidate/pyproject.toml" 2>/dev/null | head -1 | sed 's/name = "\([^"]*\)"/\1/')
                    if [[ -n "$proj_name" ]]; then
                        echo "  Package: $proj_name" >> "$OUTFILE"
                    fi
                fi
                echo "" >> "$OUTFILE"
            fi
        done
    done

    local total_found=$module_count
    if [[ $total_found -gt $MAX_ENTRIES ]]; then
        echo "... (truncated, showing first $MAX_ENTRIES of $total_found)" >> "$OUTFILE"
    fi

    if [[ $module_count -eq 0 ]]; then
        echo "No monorepo modules detected (mode: $mode)" >> "$OUTFILE"
    fi
    echo '```' >> "$OUTFILE"
}

# =============================================================================
# Main function — all executable logic
# =============================================================================

main() {
    # Resolve repository and feature context (workspace-aware)
    if ! eval "$(get_feature_paths)"; then
        echo "Failed to resolve feature paths" >&2
        exit 1
    fi

    # Use GBM_ROOT for architecture docs (workspace-aware)
    # GIT_ROOT for git operations if available
    if [[ -n "$GIT_ROOT" ]]; then
        cd "$GIT_ROOT"
    elif [[ -n "$GBM_ROOT" ]]; then
        cd "$GBM_ROOT"
    fi

    # Determine branch type (architecture works on any branch, including main)
    IS_FEATURE_BRANCH=true
    if [[ "$HAS_GIT" == "true" ]] && [[ "$CURRENT_BRANCH" =~ ^(main|master|develop|dev|staging|production|prod)$ ]]; then
        IS_FEATURE_BRANCH=false
    fi

    # Check if there's existing code (use GIT_ROOT if available, else GBM_ROOT)
    SCAN_ROOT="${GIT_ROOT:-$GBM_ROOT}"
    HAS_EXISTING_CODE=false
    if has_source_files "$SCAN_ROOT"; then
        HAS_EXISTING_CODE=true
    fi

    # Create global architecture directory at GBM_ROOT (not GIT_ROOT) for proper scoping
    GLOBAL_ARCH_DIR="$GBM_ROOT/.gobuildme/docs/technical/architecture"
    mkdir -p "$GLOBAL_ARCH_DIR"

    # Create feature-specific architecture directory only on feature branches
    if [ "$IS_FEATURE_BRANCH" = true ]; then
        mkdir -p "$FEATURE_DIR"
        FEATURE_ARCH_DIR="$FEATURE_DIR/docs/technical/architecture"
        mkdir -p "$FEATURE_ARCH_DIR"
    fi

    # Output file for data collection (global, not feature-specific)
    OUTFILE="$GLOBAL_ARCH_DIR/data-collection.md"

    # Generate structured data for AI Agent analysis
    if [ "$HAS_EXISTING_CODE" = true ]; then
        echo "# Raw Architecture Data Collection (Existing Codebase)" > "$OUTFILE"
        echo >> "$OUTFILE"
        echo "**IMPORTANT**: This is RAW DATA ONLY - AI Agent must create actual architecture documentation" >> "$OUTFILE"
        echo "**Purpose**: Data collection for AI Agent to analyze and generate comprehensive architecture documentation" >> "$OUTFILE"
        echo "**Codebase Status**: Existing code detected - AI Agent should run /architecture command for global analysis" >> "$OUTFILE"
        echo "**AI Action Required**: Create system-analysis.md, component-architecture.md, and other architecture docs" >> "$OUTFILE"
    else
        echo "# Raw Architecture Data Collection (New Project)" > "$OUTFILE"
        echo >> "$OUTFILE"
        echo "**IMPORTANT**: This is RAW DATA ONLY - AI Agent must establish architectural foundation" >> "$OUTFILE"
        echo "**Purpose**: Basic project setup data for AI Agent to plan initial architecture" >> "$OUTFILE"
        echo "**Codebase Status**: New/empty project - AI Agent should use constitutional principles" >> "$OUTFILE"
        echo "**AI Action Required**: Establish architectural foundation based on constitutional constraints" >> "$OUTFILE"
    fi
    echo >> "$OUTFILE"

    # Run data collection for AI Agent analysis
    if [ "$HAS_EXISTING_CODE" = true ]; then
        # Full data collection for existing codebase (4 original + 6 new)
        collect_project_structure
        collect_technology_indicators
        collect_architectural_patterns
        collect_security_integration_indicators
        collect_import_graph
        collect_route_definitions
        collect_class_hierarchy
        collect_entry_points
        collect_state_patterns
        collect_monorepo_modules
        generate_data_summary

        echo "Wrote $OUTFILE (existing codebase data collection)"
        echo "Note: AI Agent must create actual architecture documentation from this data"
    else
        # Minimal data collection for new project
        echo "## Project Setup Information" >> "$OUTFILE"
        echo "- **Project Type**: New/empty project" >> "$OUTFILE"
        echo "- **Architecture Approach**: Establish foundation based on constitutional principles" >> "$OUTFILE"
        echo "- **Global Analysis**: Skipped (no existing code to analyze)" >> "$OUTFILE"
        echo >> "$OUTFILE"

        generate_data_summary

        echo "Wrote $OUTFILE (new project data collection)"
        echo "Note: AI Agent should establish architectural foundation based on constitutional principles"
    fi
}

# Main guard: only execute main() when run directly, not when sourced
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
