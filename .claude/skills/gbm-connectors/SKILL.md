---
name: gbm-connectors
description: >
  Provider-aware connector discovery, auth probing, and routing for external
  systems (GitHub, Atlassian, ClickUp, Linear, Slack, Google Workspace). Used by
  /gbm.request for classification/preflight and by /gbm.specify,
  /gbm.lite.request, and /gbm.lite.plan for connector selection, retry, and
  access-blocker diagnosis. Analysis-only: the calling command owns persistence.
user-invocable: true
estimated_token_cost: 1800
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
  - WebFetch
---

## GoBuildMe Context

> **Role**: Shared reference-routing and local-tool-capability skill.
> Centralizes provider classification, local connector discovery, auth probing,
> and retry/fallback rules so command templates do not each invent their own
> behavior.

**Path resolution (workspace-aware):**
- Use preflight-resolved variables when available: `GBM_ROOT`, `FEATURE_DIR`, `CONSTITUTION_PATH`, `SKILLS_DIR`, `WORKSPACE_ROOT`.
- Fall back to nearest `.gobuildme/` only when preflight variables are unavailable.

Load before executing (skip silently if not found):

| Resource | Path |
|----------|------|
| Feature request | `$FEATURE_DIR/request.md` |
| Feature spec | `$FEATURE_DIR/spec.md` |
| Existing reference notes | `$FEATURE_DIR/docs/references/*.md` |
| Dev environment runbook | `$GBM_ROOT/.gobuildme/runbooks/dev-environment.md` |
| Manifest | `$GBM_ROOT/.gobuildme/manifest.json` |

---

## Skill: Reference Resolution

Purpose: classify references, inspect what tools are actually available in the local environment, then resolve or explain blockers with provider-aware behavior.

### Operating modes

- **Classification / Preflight mode**:
  - Used by `/gbm.request`
  - Classify each reference by provider
  - Inspect local connector availability/auth
  - Surface likely blockers early
  - Do **not** fetch non-local references or create note files

- **Resolution mode**:
  - Used by `/gbm.specify`, `/gbm.lite.request`, `/gbm.lite.plan`
  - Perform connector selection, fetch/retry, and blocker diagnosis
  - Return normalized facts + attempts + outcome to the caller
  - Do **not** create, update, or delete files directly; the caller persists notes

- **Setup / Auth-check mode** (interactive):
  - Used by `/gbm.setup` (optional connector readiness step) or invoked standalone
  - **Phase 1: Probe** — comprehensive three-layer scan across all providers:
    1. **CLI tools**: `command -v` + auth-status check for each tool
    2. **MCP servers**: inspect `.mcp.json`, `.claude/settings.json`, `claude_desktop_config.json` for configured endpoints
    3. **Environment tokens**: check presence of provider-specific env vars (report presence only, **never log values**)
  - Synthesize per-provider status: `authenticated` | `partially_configured` | `not_configured` | `token_expired` | `missing_scopes`

  - **Phase 2: Report** — display the readiness table showing all providers and their status.

  - **Phase 3: Interactive setup** — for each `not_configured` or `partially_configured` provider, **ask the user** if they want to configure it now. Use `AskUserQuestion` with a multiSelect:

    > "The following providers are not fully configured. Which would you like to set up now?"
    > Options: [list of unconfigured providers] + "Skip — I'll set them up later"

    For each provider the user selects, walk them through the **fastest path to authentication**:

    **GitHub** (if `gh` not installed or not authed):
    1. If `gh` installed: suggest `! gh auth login` (user runs in terminal)
    2. If `gh` not installed: suggest `! brew install gh && gh auth login` (macOS) or link to https://cli.github.com
    3. Verify: run `gh auth status` and confirm

    **Jira / Confluence** (Atlassian):
    1. **Fastest**: "Run `! claude mcp add atlassian` to add the Atlassian MCP plugin, then `/mcp` to authenticate"
    2. **Token path**: Ask user for their Atlassian email and suggest: "Generate an API token at https://id.atlassian.com/manage-profile/security/api-tokens — then set `JIRA_EMAIL` and `JIRA_API_TOKEN` in your shell profile"
    3. Ask: "What is your Atlassian site URL?" (e.g., `yourcompany.atlassian.net`) — needed for direct API fallback
    4. Verify: test `curl -s -o /dev/null -w "%{http_code}" -u "$JIRA_EMAIL:$JIRA_API_TOKEN" https://<site>.atlassian.net/rest/api/3/myself`

    **Linear**:
    1. **Fastest**: suggest `! claude mcp add --transport http linear-server https://mcp.linear.app/mcp` then `/mcp` to complete OAuth
    2. **Token path**: "Generate a personal API key at Linear Settings → API — then set `LINEAR_API_KEY` in your shell profile"
    3. Verify: test `curl -s -o /dev/null -w "%{http_code}" -H "Authorization: $LINEAR_API_KEY" https://api.linear.app/graphql -d '{"query":"{ viewer { id } }"}'`

    **ClickUp**:
    1. **Fastest**: suggest `! claude mcp add --transport http clickup https://mcp.clickup.com/mcp` then `/mcp` to complete OAuth
    2. **Token path**: "Generate a personal token in ClickUp Settings → Apps — then set `CLICKUP_API_TOKEN` in your shell profile (starts with `pk_`)"
    3. Verify: test `curl -s -o /dev/null -w "%{http_code}" -H "Authorization: $CLICKUP_API_TOKEN" https://api.clickup.com/api/v2/user`

    **Slack**:
    1. **Fastest**: suggest enabling Slack MCP plugin: `! claude mcp add slack` or enable `slack@claude-plugins-official` in settings
    2. **Token path**: "Create a Slack app at https://api.slack.com/apps, add bot scopes (`channels:history`, `search:read`, `chat:write`), install to workspace, copy Bot User OAuth Token (`xoxb-...`) — set `SLACK_BOT_TOKEN` in your shell profile. For search, you also need a User Token (`xoxp-...`) — set `SLACK_USER_TOKEN`."
    3. Verify: test `curl -s -o /dev/null -w "%{http_code}" -H "Authorization: Bearer $SLACK_BOT_TOKEN" https://slack.com/api/auth.test`

    **Google Workspace**:
    1. **Fastest**: "Install Google Workspace MCP extension from https://github.com/taylorwilsdon/google_workspace_mcp/releases — double-click the `.dxt` file"
    2. **OAuth path**: "Create OAuth credentials in Google Cloud Console → APIs & Services → Credentials. Set `GOOGLE_OAUTH_CLIENT_ID` and `GOOGLE_OAUTH_CLIENT_SECRET` in your shell profile."
    3. **Service account path**: "Create a service account in Google Cloud Console, download the JSON key, set `GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json`"
    4. Verify: varies by product — suggest a test API call after setup

    After each provider setup, **re-probe that provider** to confirm the status changed to `authenticated`. If it didn't, explain what's still missing.

  - **Phase 4: Summary** — re-display the readiness table with updated statuses. Report how many providers are now authenticated vs. before.

  **Provider matrix**:

  | Provider | CLI tools | MCP endpoint | Env tokens |
  |----------|-----------|-------------|------------|
  | GitHub | `gh` | — | `GITHUB_TOKEN`, `GH_TOKEN` |
  | Jira | `jira` | Atlassian MCP | `JIRA_API_TOKEN`, `ATLASSIAN_API_TOKEN` |
  | Confluence | `atlassian` | Atlassian MCP | `CONFLUENCE_API_TOKEN`, `ATLASSIAN_API_TOKEN` |
  | Linear | `linear`, `linctl` | `mcp.linear.app` | `LINEAR_API_KEY` |
  | ClickUp | `clickup` | `mcp.clickup.com` | `CLICKUP_API_TOKEN` |
  | Slack | `slackcli`, `slack` | Slack MCP | `SLACK_BOT_TOKEN`, `SLACK_USER_TOKEN` |
  | Google Docs | `gws` | Google Workspace MCP | `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` |
  | Google Sheets | `gws` | Google Workspace MCP | `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` |
  | Google Drive | `gws` | Google Workspace MCP | `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` |
  | Gmail | `gws` | Google Workspace MCP | `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` |
  | Google Calendar | `gws` | Google Workspace MCP | `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` |

  **Diagnostic hints** (show for each non-available provider in Phase 2 report):

  | Status | Provider | Hint |
  |--------|----------|------|
  | `partially_configured` | GitHub | `gh` found but not authed → "Run: `! gh auth login`" |
  | `unavailable` | GitHub | No `gh` or token → "Install gh: `! brew install gh && gh auth login`" |
  | `partially_configured` | Jira | Token set but missing `JIRA_EMAIL` or `JIRA_SITE_URL` → "Set: `JIRA_SITE_URL=https://yourcompany.atlassian.net`" |
  | `unavailable` | Jira | Nothing configured → "Set `JIRA_API_TOKEN` (from https://id.atlassian.com/manage-profile/security/api-tokens), `JIRA_EMAIL`, and `JIRA_SITE_URL`" |
  | `unavailable` | Linear | → "Set `LINEAR_API_KEY`, or: `! claude mcp add --transport http linear-server https://mcp.linear.app/mcp`" |
  | `unavailable` | ClickUp | → "Set `CLICKUP_API_TOKEN`, or: `! claude mcp add --transport http clickup https://mcp.clickup.com/mcp`" |
  | `unavailable` | Slack (Bot) | → "Set `SLACK_BOT_TOKEN` (from https://api.slack.com/apps → Bot User OAuth Token)" |
  | `unavailable` | Slack (User) | → "Set `SLACK_USER_TOKEN` (xoxp- token, needed for `search.messages`)" |
  | `partially_configured` | Google Workspace | `gws` found but not authed → "Run: `! gws auth setup`" |
  | `unavailable` | Google Workspace | → "Install gws, or set `GOOGLE_APPLICATION_CREDENTIALS`" |

  These hints MUST be shown in the Phase 2 report — do not just display the table and move on. The user needs to know what's wrong and what to do.

  **Rules**:
  - Never ask the user to paste raw tokens into the chat — always direct them to set env vars or use MCP OAuth
  - Suggest `! <command>` syntax so the user can run commands in the same terminal session
  - Re-probe after each setup attempt to give immediate feedback
  - Do **not** modify configuration files directly — the user makes all changes

### Local environment probe

Before resolving a non-local reference, inspect the local environment instead of assuming tools are present:

- Shell portability rule: use shell-agnostic probes where possible, and if you need shell-specific features, run them explicitly under `bash`. Do **not** rely on zsh-only / bash-only parameter-indirection tricks for environment checks.

```bash
command -v gh >/dev/null 2>&1 && gh auth status
command -v gws >/dev/null 2>&1 && gws --help
command -v jira >/dev/null 2>&1 && jira --help
command -v atlassian >/dev/null 2>&1 && atlassian --help
command -v clickup >/dev/null 2>&1 && clickup --help
# Note: do NOT probe `cu` — /usr/bin/cu is the macOS serial communication tool, not ClickUp CLI
command -v linear >/dev/null 2>&1 && linear --help
command -v linctl >/dev/null 2>&1 && linctl --help
command -v slackcli >/dev/null 2>&1 && slackcli --help
command -v slack >/dev/null 2>&1 && slack --help
command -v gws >/dev/null 2>&1 && gws --help
# Google Workspace: also check for GOOGLE_OAUTH_CLIENT_ID or GOOGLE_APPLICATION_CREDENTIALS
test -n "$GOOGLE_OAUTH_CLIENT_ID" && echo "Google OAuth configured"
test -n "$GOOGLE_APPLICATION_CREDENTIALS" && echo "Google service account configured"
```

Record:
- Which tools are installed
- Whether auth appears configured (`gh auth status`, token-backed CLI state, MCP availability if known)
- Any obvious missing-capability blockers

If exact syntax is unclear, inspect help first. Do not guess subcommands.

### Provider classification

Classify each reference into one of:
- local file / repo artifact
- GitHub
- Atlassian (Jira / Confluence)
- ClickUp
- Linear
- Slack
- Google Workspace (Docs, Sheets, Drive, Gmail, Calendar, Slides)
- generic URL
- unknown

**GitHub-backed redirects**:
- Treat redirects to `github.com/login`, `github.com/pages/auth`, or GitHub SSO as GitHub-backed even when the original URL uses a custom domain.
- This includes private GitHub Pages and custom-domain handbook sites fronted by GitHub auth.

### Resolution order

Use the provider-aware path instead of generic fetches whenever possible:

1. Local file or repo artifact → read directly
2. GitHub reference or GitHub-backed redirect
   - Run `gh auth status`
   - If the repo/resource can be inferred, use the applicable `gh` path
   - If the URL is a private GitHub Pages/custom-domain site and the backing repo or rendered-page path cannot be inferred, explicitly report that `gh` cannot fetch the rendered page directly and why
3. Jira key / Jira URL / Confluence URL
   - Prefer Atlassian MCP
   - Otherwise use configured Atlassian CLI or token-backed access path
4. ClickUp task / list / doc URL or identifier
   - Prefer ClickUp MCP when available
   - Otherwise use configured ClickUp CLI (`cu`, `clickup`) or token-backed API access path
5. Linear issue / project URL or identifier (`TEAM-123` pattern)
   - Prefer Linear MCP (remote server at `https://mcp.linear.app/mcp`)
   - Otherwise use configured Linear CLI (`linear`, `linctl`) or API key-backed GraphQL access
6. Slack message / channel URL or workspace reference
   - Prefer Slack MCP when available (OAuth-based, auto-configured)
   - Otherwise use configured Slack CLI (`slackcli`) or token-backed Web API access
   - Note: `search.messages` requires a user token (`xoxp-`), not a bot token
7. Google Workspace URL or identifier (Docs, Sheets, Drive, Gmail, Calendar, Slides)
   - Prefer Google Workspace MCP when available (OAuth-based, 12 services, 100+ tools)
   - Otherwise use configured `gws` CLI or direct Google API with OAuth/service account
   - Identify product from URL pattern: `docs.google.com/document/` → Docs, `docs.google.com/spreadsheets/` → Sheets, `drive.google.com/` → Drive, `mail.google.com/` → Gmail, `calendar.google.com/` → Calendar, `docs.google.com/presentation/` → Slides
   - Extract document/file ID from URL path
8. Other `http/https`
   - Use WebFetch

If ClickUp-specific syntax, auth, or connector selection details are needed, read `references/clickup.md`.
If Jira-specific mutation details are needed, read `references/jira.md`.
If Linear-specific routing, auth, or identifier details are needed, read `references/linear.md`.
If Slack-specific search, auth, or rate-limit details are needed, read `references/slack.md`.
If Google Workspace product, auth, or API details are needed, read `references/google-workspace.md`.

### Mutation preflight (optional)

This skill is primarily for reference resolution, but it may also be used as a
provider-aware preflight when the caller intends to **create or update Jira,
ClickUp, Linear, or Slack work items**.

In that case:

1. Determine the provider and intended operation first:
   - create issues/tasks
   - bulk create
   - update existing items
   - place items into a sprint / backlog / board / list
2. If required routing identifiers or auth are missing, **stop and ask for
   them before mutating anything**.
3. Prefer asking for the provider's actual container identifiers over vague
   labels.
4. Prefer MCP/CLI/env-based auth setup over asking the user to paste raw
   secrets into chat.

**Jira mutation prerequisites**:
- Jira site/base URL
- project key
- issue type
- parent epic/key when relevant
- summary/body source
- optional assignee, labels, components
- If the user asks for sprint/backlog/board placement, ask for the sprint or
  board target explicitly; issue creation and board/sprint placement may be
  separate operations

**ClickUp mutation prerequisites**:
- workspace/team
- target list for task creation
- if the user only knows a space, folder, or board/view, resolve that to the
  backing list before creating tasks
- optional status, assignee, priority, custom task type/template

**Linear mutation prerequisites**:
- team (issues are always team-scoped)
- title
- optional project, cycle, parent issue, assignee, labels, priority, estimate
- if the user wants cycle placement, ask for the target cycle explicitly;
  issue creation and cycle assignment may be separate operations

**Slack mutation prerequisites**:
- workspace (if multiple configured)
- target channel name or ID
- message content or source
- whether this is a new message or a thread reply (requires parent `ts`)
- do not post to channels without explicit user intent

**Auth behavior for mutation flows**:
- Probe local MCP/CLI/env first
- If auth is missing, tell the user which auth path is needed next
- Do not ask for raw tokens in chat unless the user explicitly chooses direct
  token-based setup
- If direct API is the only viable path, ask whether the token is already set
  in the environment before asking the user to provide or configure one

### Connector fallback chain (MANDATORY)

For each provider, try connectors in this exact order. **Do NOT skip to "blocked" after one failure — exhaust the chain.**

1. **MCP tool** — if the provider's MCP tools are loaded in this session, use them
2. **CLI tool** — if `command -v <tool>` succeeds and auth is configured, use it
3. **Direct API via Bash** — if an environment token exists, use `curl` to hit the provider's REST/GraphQL API directly:
   - Jira JQL search (POST — GET is deprecated/410 on many instances): `curl -X POST -u "$JIRA_EMAIL:$JIRA_API_TOKEN" -H "Content-Type: application/json" https://<site>.atlassian.net/rest/api/3/search/jql -d '{"jql":"...","maxResults":10,"fields":["key","summary","status","updated"]}'`
   - Jira issue picker (quick search): `curl -u "$JIRA_EMAIL:$JIRA_API_TOKEN" https://<site>.atlassian.net/rest/api/3/issue/picker?query=<term>`
   - Confluence search: `curl -u "$JIRA_EMAIL:$JIRA_API_TOKEN" https://<site>.atlassian.net/wiki/rest/api/search?cql=...`
   - Confluence page content: `curl -u "$JIRA_EMAIL:$JIRA_API_TOKEN" https://<site>.atlassian.net/wiki/rest/api/content/<pageId>?expand=body.storage`
   - Linear: `curl -H "Authorization: $LINEAR_API_KEY" https://api.linear.app/graphql`
   - Slack: `curl -H "Authorization: Bearer $SLACK_BOT_TOKEN" https://slack.com/api/...`
   - ClickUp: `curl -H "Authorization: $CLICKUP_API_TOKEN" https://api.clickup.com/api/v2/...`
   - GitHub: `gh api ...` or `curl -H "Authorization: Bearer $GITHUB_TOKEN" https://api.github.com/...`
4. **WebFetch** — for generic URLs only (not provider-backed)
5. **Blocked** — only after exhausting steps 1-4. Report what was tried and what's needed next.

**Critical rule**: MCP servers may fail to connect in a given session. This is common and expected. When MCP is unavailable, the agent MUST fall through to CLI or direct API — not skip the provider entirely. A configured env token is sufficient to reach most provider APIs via curl.

### Retry and blocker rules

If the first attempt fails with auth/login/redirect/401/403/access-denied behavior:

1. Infer the provider from the redirect/login host or response
2. Retry once via the next connector in the fallback chain
3. If still blocked after exhausting the chain, explain:
   - what was tried (MCP? CLI? direct API?)
   - what failed at each step
   - whether the relevant tool/auth was available
   - what access/input is needed next

Do not silently stop after one unauthenticated fetch attempt. Do not skip a provider because MCP didn't load.

### Output contract

Return structured text in command response only:
- Reference
- Provider classification
- Local tool/auth state
- Attempts made
- Outcome (`resolved | partially_resolved | blocked | unresolved`)
- Key facts extracted
- Next-step hint

If the reference is unresolved, explicitly say whether the blocker is:
- missing local tool
- missing auth
- non-inferable backing resource
- browser-only/private rendered page access
- unknown

## Constraints

- Return in command response only.
- Do not create, update, or delete files as part of this skill.
- Let the calling command own persistence under `$FEATURE_DIR/docs/references/`.
- When invoked in `/gbm.request`, stay in classification/preflight mode only.

---

## When to Use

- **Reference resolution**: When a command encounters a URL, ticket ID, or document reference that needs to be classified by provider and fetched.
- **Preflight/classification**: When `/gbm.request` needs to classify references by provider and surface auth blockers early, without fetching content.
- **Connector setup**: When `/gbm.setup` or the user wants to check which providers are authenticated and configure missing ones interactively.
- **Mutation preflight**: When a command intends to create or update work items in Jira, ClickUp, Linear, or Slack and needs to verify auth and routing identifiers first.
- **Auth diagnosis**: When a fetch attempt fails with 401/403 and the agent needs to determine which connector layer (MCP, CLI, token) is broken.

**Do NOT use when**:
- The reference is a local file or repo artifact (read it directly).
- The question is about codebase patterns (use `gbm-pattern-discovery` instead).
- The question requires web search for external information (use `gbm-research` instead).
- Content has already been resolved and cached in `$FEATURE_DIR/docs/references/`.

## Anti-Rationalization Table

| Rationalization | Why it is wrong | Correct action |
|----------------|-----------------|----------------|
| "I already know this technology" | Training data may be outdated. The project may use a different version. Verify against current docs. | Probe the actual environment. Check tool versions and auth state. |
| "Research takes too long, let's just build" | Building on wrong assumptions takes longer. 10 minutes of research prevents hours of rework. | Resolve references properly. Unresolved context causes downstream errors. |
| "The codebase is simple, no patterns to discover" | Every codebase has patterns. Missing them means reinventing existing solutions. | Classify and resolve. Do not skip providers because setup seems complex. |
| "MCP failed, so this provider is unavailable" | MCP failures are common and expected. CLI and direct API paths exist. | Exhaust the full fallback chain: MCP then CLI then direct API then blocked. |
| "I'll just use WebFetch for everything" | WebFetch cannot authenticate to private provider systems. Provider-aware routing gets better results. | Use the provider-specific connector path first. WebFetch is the generic fallback. |

## Red Flags

Watch for these signs that connector resolution is being shortcut:

- **Fallback chain not exhausted**: Declaring a provider "blocked" after only trying MCP. The chain is MCP then CLI then direct API then blocked.
- **Silent provider skips**: Every skipped provider must have a logged reason. No silent omissions.
- **Raw tokens in chat**: Never ask the user to paste secrets into the conversation. Direct them to env vars or MCP OAuth.
- **Wrong operating mode**: Using resolution mode during `/gbm.request` (should be classification/preflight only) or vice versa.
- **Missing diagnostic hints**: The Phase 2 setup report must include actionable hints for unconfigured providers, not just a status table.
- **WebFetch used for provider URLs**: If a URL belongs to a known provider (Jira, Linear, etc.), the provider-specific path should be tried first.

## Verification / Exit Criteria

The skill is complete when ALL of the following are true:

1. **Every reference has a provider classification** and an outcome (`resolved | partially_resolved | blocked | unresolved`).
2. **Fallback chain was followed** for each provider -- MCP, CLI, direct API attempted in order before declaring blocked.
3. **Blocked references include a clear explanation** of what was tried, what failed, and what access is needed next.
4. **No raw tokens were requested** in chat -- all auth setup directed through env vars, MCP OAuth, or CLI login.
5. **Operating mode matches the caller** -- preflight mode for `/gbm.request`, resolution mode for `/gbm.specify` and lite commands.
6. **Setup mode (if invoked) re-probed** after each provider configuration to confirm status change.
