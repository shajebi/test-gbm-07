# Linear Reference

Load this file only when resolving Linear-backed references or when the caller intends to create or update Linear issues and the routing details are unclear.

## Connector Choice

- Prefer Linear MCP when it is available and authenticated.
- Otherwise prefer a configured local CLI path such as `linear` or `linctl`.
- Otherwise fall back to direct GraphQL API access if a valid Linear API key is available.

## MCP Notes

- Linear hosts a remote MCP server at `https://mcp.linear.app/mcp` — nothing runs locally.
- Auth uses OAuth 2.1 with dynamic client registration (browser-based flow).
- Alternatively, pass a token via `Authorization: Bearer <token>` header.
- For Claude Code setup:
  `claude mcp add --transport http linear-server https://mcp.linear.app/mcp`
- After connecting, run `/mcp` in a Claude Code session to complete OAuth auth.
- Supported actions: find, create, and update issues, projects, and comments.
- Supported clients: Claude Desktop, Cursor, VS Code (Copilot), Windsurf, Zed, and other MCP-compatible apps.

## CLI Notes

- The community `linear-cli` (`@schpet/linear-cli`) provides a scriptable CLI for issues, projects, teams, milestones, initiatives, labels, and auth.
- `linctl` is a Go-based alternative designed for agent workflows.
- `linearis` offers JSON output and smart ID resolution, optimized for LLM agents.
- If a CLI is installed, inspect its help first and prefer machine-readable output modes when available.
- Treat community CLIs as local convenience paths, not official substitutes for MCP or the GraphQL API.

## What To Ask Before Creating Linear Issues

Start with the minimum routing details:

- team (issues are always team-scoped)
- title
- description/source content

Then ask for optional or conditional routing:

- project (for grouping related issues)
- cycle (for sprint-like time-boxed planning)
- parent issue (for sub-issues)
- assignee, labels, priority, due date, estimate
- status (if a specific initial state is needed)

Do not assume a team has only one project or one active cycle.

## API Notes

- Linear exposes a single GraphQL endpoint at `https://api.linear.app/graphql`.
- Issue creation requires `teamId` and `title` at minimum; all other fields are optional.
- Issues are always linked to a single team.
- Issues must have a title and a status — status defaults to the team's default if omitted.
- Rate limits: 1,500 requests/hour per user (API key), 500 requests/hour per user/app (OAuth).

## Auth Notes

- Linear supports personal API keys and OAuth2 access tokens.
- Both are passed via `Authorization: Bearer <token>` header.
- Personal API keys are generated from Linear Settings → API.
- Prefer MCP OAuth flow or environment-configured auth over asking users to paste raw tokens.
- If direct API access is the only viable path, ask whether the token is already set in the environment before asking the user to provide one.

## Identifier Patterns

- Linear issue identifiers follow the pattern `TEAM-123` (e.g., `ENG-456`, `PLAT-789`).
- Linear URLs follow `https://linear.app/<workspace>/issue/<TEAM-123>`.
- Team identifiers are short uppercase keys (e.g., `ENG`, `PLAT`, `FE`).

## What To Record In Reference Notes

- Whether the operation was read-only resolution or creation/update
- Which workspace and team were targeted
- Whether MCP, CLI, or direct GraphQL API was chosen and why
- Whether OAuth or personal API key auth was required
- Any rate-limit, auth, or permission blocker
- The exact next step for the user if access is still blocked
