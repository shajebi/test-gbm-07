"""D32 locale compliance checker — called by validate-locale-compliance.sh.

Arguments:
    sys.argv[1] — path to D32 JSON companion
    sys.argv[2] — repo root (absolute path)
    sys.argv[3] — path to temp file containing changed file list (one per line)

Exit codes:
    0 — all checks passed (or no locale-sensitive changes)
    1 — violations found (printed to stdout, pipe-delimited)
"""

import hashlib
import json
import re
import sys
from fnmatch import fnmatch
from pathlib import Path

locale_json_path = sys.argv[1]
repo_root = Path(sys.argv[2])
changed_files_path = sys.argv[3]

# Read changed files from temp file
changed_files_input = Path(changed_files_path).read_text().strip()

with open(locale_json_path) as f:
    data = json.load(f)

requirements = data.get("requirements", [])
if not requirements:
    sys.exit(0)

locale_sensitive_paths = data.get("locale_sensitive_paths", [])

# Collect all file patterns that are locale-sensitive
trigger_patterns: set[str] = set()
for lsp in locale_sensitive_paths:
    # Handle both mapping {"file_patterns": [...]} and bare string "src/**"
    if isinstance(lsp, dict):
        pats = lsp.get("file_patterns") or lsp.get("pattern") or []
        if isinstance(pats, str):
            pats = [pats]
        for pat in pats:
            if isinstance(pat, str) and pat:
                trigger_patterns.add(pat)
    elif isinstance(lsp, str) and lsp:
        trigger_patterns.add(lsp)
for req in requirements:
    for rf in req.get("resource_files", []):
        trigger_patterns.add(rf)
    for imf in req.get("implementation_files", []):
        trigger_patterns.add(imf)

changed_files = [line.strip() for line in changed_files_input.split("\n") if line.strip()] if changed_files_input else []


def matches_pattern(filepath: str, pattern: str) -> bool:
    """Match a repo-relative filepath against a glob pattern."""
    if "**" in pattern:
        parts = pattern.split("**")
        if len(parts) == 2:
            prefix = parts[0].rstrip("/")
            suffix = parts[1].lstrip("/")
            if filepath.startswith(prefix) and fnmatch(filepath, prefix + "*" + suffix):
                return True
            for match in repo_root.glob(pattern):
                try:
                    if str(match.relative_to(repo_root)) == filepath:
                        return True
                except ValueError:
                    pass
    return fnmatch(filepath, pattern)


# Check if any changed files match locale-sensitive patterns
locale_files_changed = False
for cf in changed_files:
    for pat in trigger_patterns:
        if matches_pattern(cf, pat):
            locale_files_changed = True
            break
    if locale_files_changed:
        break

if not locale_files_changed:
    sys.exit(0)

# Build regex pattern for extracting key values from resource files.
# Matches JSON-style  "key": "value"  or  'key': 'value'  or YAML-style  key: "value"
KEY_VALUE_TMPL = r"""["\']?{escaped_key}["\']?\s*[:=]\s*["\'](.+?)["\']"""


def resolve_files(patterns: list[str]) -> list[Path]:
    result = []
    for pat in patterns:
        for match in repo_root.glob(pat):
            if match.is_file():
                result.append(match)
    return result


violations: list[str] = []

for req in requirements:
    if req.get("enforcement") != "block":
        continue

    req_id = req.get("id", "UNKNOWN")
    locale = req.get("locale", "unknown")
    keys = req.get("keys", [])
    impl_files = req.get("implementation_files", [])
    res_files = req.get("resource_files", [])

    resolved_impl = resolve_files(impl_files)
    resolved_res = resolve_files(res_files)

    for key_entry in keys:
        tkey = key_entry.get("translation_key", "")
        aliases = key_entry.get("aliases") or []
        if not isinstance(aliases, list):
            aliases = []
        aliases = [a for a in aliases if isinstance(a, str) and a]
        expected_hash = key_entry.get("text_hash", "")

        # Check 1: translation_key exists in resource files
        key_found_in_resource = False
        key_value = None
        for rf in resolved_res:
            try:
                content = rf.read_text(encoding="utf-8")
                if tkey in content:
                    key_found_in_resource = True
                    regex = KEY_VALUE_TMPL.format(escaped_key=re.escape(tkey))
                    m = re.search(regex, content)
                    if m:
                        key_value = m.group(1)
                    break
            except (OSError, UnicodeDecodeError):
                continue

        if not key_found_in_resource:
            violations.append(
                "{0}|{1}|CRITICAL|Translation key '{2}' not found in resource files {3}".format(
                    req_id, locale, tkey, res_files
                )
            )
            continue

        # Check 2: content hash matches
        if expected_hash and key_value is not None:
            normalized = " ".join(key_value.lower().split())
            actual_hash = "sha256:" + hashlib.sha256(normalized.encode("utf-8")).hexdigest()
            if actual_hash != expected_hash:
                violations.append(
                    "{0}|{1}|CRITICAL|Content hash mismatch for '{2}': expected {3}..., got {4}...".format(
                        req_id, locale, tkey, expected_hash[:30], actual_hash[:30]
                    )
                )

        # Check 3: translation_key or aliases referenced in implementation files
        key_referenced = False
        search_terms = [tkey] + aliases
        for impl_f in resolved_impl:
            try:
                impl_content = impl_f.read_text(encoding="utf-8")
                for term in search_terms:
                    if term in impl_content:
                        key_referenced = True
                        break
            except (OSError, UnicodeDecodeError):
                continue
            if key_referenced:
                break

        if not key_referenced:
            violations.append(
                "{0}|{1}|CRITICAL|Translation key '{2}' (or aliases {3}) not referenced in implementation files {4}".format(
                    req_id, locale, tkey, aliases, impl_files
                )
            )

if violations:
    for v in violations:
        print(v)
    sys.exit(1)
else:
    sys.exit(0)
