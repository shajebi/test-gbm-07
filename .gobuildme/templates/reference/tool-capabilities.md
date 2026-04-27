# GoBuildMe Tool Command-Surface Capability Model

> Reference for `check-tool-capabilities.sh` / `check-tool-capabilities.ps1`.
> Updated when a new agent or delivery behavior is added.

---

## Capability Classes

| Class | Meaning | Delivery behavior |
|-------|---------|-------------------|
| `adapter` | Command files generated through a registered command adapter | Commands generated into agent directory; skills optional |
| `skills-invocable` | Workflows invoked directly via skill entries — no adapter present | Skills generated/kept as command surface; command files not generated |
| `none` | No GoBuildMe command surface supported | Any command-generation attempt fails with a clear diagnostic |

**Default inference rule**: If no explicit capability override is recorded, presence of a registered adapter implies `adapter`. Absence of adapter + no explicit annotation implies `none`.

---

## Agent Capability Matrix

| Agent | Display Name | Capability | Command Directory | Format | Init status |
|-------|-------------|------------|-------------------|--------|-------------|
| `claude` | Claude Code | `adapter` | `.claude/commands/` | Markdown | enabled |
| `copilot` | GitHub Copilot | `adapter` | `.github/prompts/` | Markdown | enabled |
| `cursor` | Cursor IDE | `adapter` | `.cursor/commands/` | Markdown | enabled |
| `codex` | Codex CLI | `adapter` | `.codex/prompts/` | Markdown | enabled |
| `auggie` | Auggie CLI | `adapter` | `.augment/commands/` | Markdown | enabled |
| `cursor-agent` | Cursor (Deprecated) | `adapter` | `.cursor/commands/` | Markdown | enabled (deprecated) |
| `gemini` | Gemini CLI | `adapter` | `.gemini/commands/` | TOML | disabled (legacy support only) |
| `qwen` | Qwen Code | `adapter` | `.qwen/commands/` | TOML | disabled (legacy support only) |
| `windsurf` | Windsurf | `adapter` | `.windsurf/workflows/` | Markdown | disabled (legacy support only) |
| `kilocode` | Kilo Code | `adapter` | `.kilocode/workflows/` | Markdown | disabled (legacy support only) |
| `roo` | Roo Code | `adapter` | `.roo/commands/` | Markdown | disabled (legacy support only) |
| `opencode` | opencode | `adapter` | `.opencode/command/` | Markdown | disabled (legacy support only) |
| `q` | Amazon Q Developer | `adapter` | `.amazonq/prompts/` | Markdown | disabled (legacy support only) |

> **Note**: All listed agents use the `adapter` capability class. Some are intentionally disabled for new `gobuildme init` flows but remain in capability checks for backward compatibility with existing repos.

---

## Delivery Behavior Matrix

| Delivery mode | `adapter` agent | `skills-invocable` agent | `none` agent |
|---------------|-----------------|--------------------------|--------------|
| `commands` | Generate command files, remove skills | Generate/keep skills as command surface; do NOT remove | Fail with diagnostic: agent has no command surface |
| `skills` | Generate skills, remove command files | Generate/keep skills; no command files | No artifact action; MAY emit compatibility warning |
| `both` *(default)* | Generate commands + skills | Generate/keep skills; no separate command files | No artifact action; MAY emit compatibility warning |

---

## Adding a New Agent

When registering a new agent in `src/gobuildme_cli/__init__.py`:

1. Add entry to `AI_CHOICES` with display name.
2. Determine capability class:
   - Has a registered adapter and generates command files → `adapter`
   - Invokes workflows via skill entries only → `skills-invocable`
   - No GoBuildMe command surface → `none`
3. Update the capability table above.
4. Update `check-tool-capabilities.sh` and `check-tool-capabilities.ps1` (the agent-to-capability lookup block).
5. If capability is `skills-invocable`, add `skillsDir` mapping.
6. If capability is `none`, document why (e.g., IDE-only, external integration, no slash commands).

---

## Validation Rules

`check-tool-capabilities.sh` enforces:

1. **`adapter` agents**: Command directory must exist and contain at least one `gbm.*.md` (or `.toml`) file after `gobuildme init`.
2. **`skills-invocable` agents**: Skills directory must exist; command directory absence is acceptable.
3. **`none` agents**: Any attempt to generate commands should produce a deterministic error (never silently succeed with empty output).
4. **Unsupported combinations**: `delivery=commands` + `none` agent → non-zero exit with actionable diagnostic.

---

## Related

- `scripts/bash/check-tool-capabilities.sh` — CLI validation script
- `scripts/powershell/check-tool-capabilities.ps1` — PowerShell equivalent
- `src/gobuildme_cli/__init__.py` — `AI_CHOICES`, `AGENT_CONFIG`, adapter directories
