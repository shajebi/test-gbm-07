# Jira Reference

Load this file only when resolving Jira-backed references or when the caller intends to create or update Jira issues and the routing details are unclear.

## What To Ask Before Creating Jira Issues

Start with the minimum creation identifiers:

- Jira site/base URL
- project key
- issue type
- summary/source content

Then ask for optional or conditional routing:

- parent epic/key when the work should nest under an epic or when creating subtasks
- assignee, labels, components, priority, due date
- whether the issue should just be created in the project backlog or also placed into a sprint/board flow

Do not ask for a board first unless the user explicitly cares about board or sprint placement. In Jira, issue creation is typically project-scoped; board and sprint placement are often separate follow-up actions.

## API Search Notes

- The `GET /rest/api/3/search` (JQL search) endpoint is **deprecated and returns 410** on many Atlassian Cloud instances.
- Use `POST /rest/api/3/search/jql` instead — same JQL syntax, but via POST body: `{"jql": "...", "maxResults": 10, "fields": ["key", "summary", "status", "updated"]}`
- For quick issue lookup by text, use `GET /rest/api/3/issue/picker?query=<term>` — returns matching issues across all projects.
- `GET /rest/api/3/project/search` still works for listing accessible projects.
- `GET /rest/api/3/myself` works for auth verification.

## Field and Screen Notes

- Jira issue creation depends on the fields available on the create screen for the selected project and issue type.
- Required fields can differ by project and issue type.
- If exact required fields are unknown, use the provider-aware path to inspect metadata or CLI help before guessing.
- Subtask creation requires both a subtask issue type and a parent issue key.

## Sprint and Backlog Placement Notes

- Sprint placement is a separate concern from issue creation.
- If the user wants issues added directly to a sprint, ask for the sprint target explicitly.
- If the user wants issues moved to a board backlog, ask for the board target explicitly.
- Do not assume a project has only one relevant board or one active sprint.

## Auth Notes

- Prefer Atlassian MCP when available.
- Otherwise prefer a configured Jira/Atlassian CLI or a preconfigured API path.
- If auth is missing, ask the user to authenticate the chosen connector rather than pasting raw secrets into chat.
- If direct API access is required, first ask whether the needed credentials are already configured in the environment.

## Environment Variables for Direct API Access

For direct API access (when MCP and CLI are unavailable), these env vars are used:

- `JIRA_EMAIL` — Atlassian account email (used as basic auth username)
- `JIRA_API_TOKEN` — Atlassian API token (generated at https://id.atlassian.com/manage-profile/security/api-tokens)
- `JIRA_SITE_URL` (or `ATLASSIAN_SITE_URL`) — Atlassian site base URL (e.g., `https://yourcompany.atlassian.net`). Required for direct API calls to both Jira and Confluence.

All three are needed for the direct API fallback path. Run `gobuildme connectors test --provider jira` to verify.

## What To Record In Reference Notes

- Whether the operation was creation only or creation plus sprint/backlog placement
- Which Jira site/project/issue type were targeted
- Whether epic or subtask parenting was required
- Any create-screen or required-field blocker
- Any auth or permission blocker
- The exact next step needed from the user
