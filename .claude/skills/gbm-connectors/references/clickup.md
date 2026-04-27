# ClickUp Reference

Load this file only when resolving ClickUp-backed references or when the local ClickUp connector path is unclear.

## Connector Choice

- Prefer ClickUp MCP when it is available and authenticated.
- Otherwise prefer a configured local CLI path such as `cu` or `clickup`.
- Otherwise fall back to direct API access if a valid ClickUp personal token is available.

## What To Ask Before Creating ClickUp Tasks

Start with the minimum routing details:

- workspace/team
- target list
- task title/source content

Then ask for optional or conditional routing:

- status
- assignee
- priority
- due date
- custom task type or template when the workspace uses them

If the user only knows a space, folder, or board/view, resolve that to the actual target list before creating tasks. Do not guess the list when multiple candidates may exist.

## Auth Notes

- ClickUp personal API tokens begin with `pk_`.
- Direct API access uses the `Authorization` header.
- Personal tokens are intended for individual/testing use and do not expire.
- OAuth is the correct path for shared integrations and user-authorized workspace access.
- ClickUp MCP uses OAuth-based authentication; do not assume a personal token is sufficient for MCP access.

## API Surface Notes

- Task-oriented APIs are documented primarily under ClickUp API v2.
- Task creation is list-scoped; the create-task API path is keyed by `list_id`.
- Docs APIs are exposed separately; do not assume task endpoints cover Docs access.
- If you need exact endpoint syntax, inspect the official API reference or the local CLI help before guessing.
- The public API docs explicitly call out that the platform is mid-transition: most public endpoints are still documented as v2, while some newer endpoints are exposed as v3.

## MCP Notes

- ClickUp MCP is in public beta.
- It is available across ClickUp plans.
- It wraps the existing ClickUp API, so it inherits the same rate limits.
- It supports task, list, folder, and docs access, along with search and comments-related workflows.
- Deletion tools are intentionally excluded for safety.
- Claude Code is explicitly listed as a supported MCP client.
- For Claude Code setup, ClickUp documents this command:
  `claude mcp add --transport http clickup https://mcp.clickup.com/mcp`
- After connecting the server in Claude Code, the documented flow is to run `/mcp` and complete OAuth auth there.

## Supported MCP Actions

ClickUp's MCP documentation highlights these categories as supported:

- Workspace-wide search across tasks, lists, folders, and docs
- Task creation and task detail retrieval
- Workflow orchestration across assignees, priorities, and due dates
- Comment and collaboration workflows
- Time tracking and timer operations
- Report generation from tasks and docs

## CLI Notes

- The community `clickup-cli` project exposes a `cu` command intended for terminal and agent workflows.
- If `cu` is installed, inspect `cu --help` first and prefer machine-readable output modes when available.
- Treat the CLI as a local convenience path, not an official substitute for MCP or the official API docs.

## What To Record In Reference Notes

- Whether the operation was creation only or creation plus list/view placement
- Which workspace and list were targeted
- Whether MCP, CLI, or direct API was chosen and why
- Whether OAuth or personal-token auth was required
- Whether the target was a task/list/doc surface
- Any rate-limit, auth, or unsupported-operation blocker
- The exact next step for the user if access is still blocked
