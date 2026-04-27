# Slack Reference

Load this file only when resolving Slack-backed references or when the caller intends to search, read, or post Slack messages and the routing details are unclear.

## Connector Choice

- Prefer Slack MCP when it is available and authenticated.
- Otherwise prefer a configured local CLI path such as `slackcli` or `slack`.
- Otherwise fall back to direct Web API access if a valid Slack bot token is available.

## MCP Notes

- Slack provides an official MCP server that auto-configures via OAuth when the plugin loads.
- Auth uses OAuth 2.1 with a browser-based flow — user is prompted to authenticate into the workspace.
- Supported actions: search messages, retrieve messages, send messages, manage canvases, access member info.
- For Claude Code, the Slack MCP server is typically configured via the plugin system or `claude_desktop_config.json`.
- Self-hosted option: add Slack MCP server config with path to server directory and `SLACK_BOT_TOKEN` / `SLACK_TEAM_ID` env vars.

## CLI Notes

- The official Slack CLI (`slack`) is primarily for creating and managing Slack apps (workflow builder, Bolt frameworks), not for message read/write.
- Community CLIs for message interaction:
  - `slackcli` (shaharia-lab): AI-friendly with structured output formats (JSON, table, text), designed for agent integration.
  - `@urugus/slack-cli`: Supports sending messages, replying to threads, scheduling messages, DMs by username.
- If a CLI is installed, inspect its help first and prefer machine-readable output modes when available.
- Treat community CLIs as local convenience paths, not official substitutes for MCP or the Web API.

## What To Ask Before Searching or Posting to Slack

For **search/read** operations:

- workspace (if multiple are configured)
- channel name or ID (or "search all channels" scope)
- search query or time range

For **write/post** operations:

- workspace
- target channel name or ID
- message content or source
- whether this is a reply to an existing thread
- optional: schedule time, emoji reactions

Do not post to channels without explicit user intent.

## API Notes

- Slack exposes a REST-based Web API at `https://slack.com/api/`.
- Key methods for reference resolution:
  - `search.messages` — search across messages (user token required, not bot token)
  - `conversations.history` — fetch message history for a channel
  - `conversations.replies` — fetch thread replies
  - `conversations.info` — get channel metadata
- Rate limits (new apps as of May 2025): `conversations.history` and `conversations.replies` are limited to 1 request/minute with max 15 objects per response for non-Marketplace apps.
- Slack recommends the Real-time Search API (`assistant.search.context`) over `search.messages` for newer integrations.

## Auth Notes

- Bot tokens begin with `xoxb-` and represent an app installed in a workspace.
- User tokens begin with `xoxp-` and represent a user — required for `search.messages`.
- Bot tokens are not tied to a user identity, only to the app.
- Tokens are passed via `Authorization: Bearer <token>` header.
- Required scopes depend on the operation: `channels:history`, `search:read`, `chat:write`, etc.
- Prefer MCP OAuth flow or environment-configured auth over asking users to paste raw tokens.
- If direct API access is the only viable path, ask whether the token is already set in the environment (e.g., `SLACK_BOT_TOKEN`) before asking the user to provide one.

## Identifier Patterns

- Channel IDs follow the pattern `C0123456789` (uppercase C + alphanumeric).
- Message timestamps (ts) follow `1234567890.123456` format — used to identify specific messages and threads.
- Slack URLs follow `https://<workspace>.slack.com/archives/<channel_id>/p<ts_without_dot>`.
- Workspace identifiers are subdomain-based: `<workspace>.slack.com`.

## What To Record In Reference Notes

- Whether the operation was search/read or write/post
- Which workspace and channel were targeted
- Whether MCP, CLI, or direct Web API was chosen and why
- Whether bot token or user token auth was required
- Any rate-limit, scope, or permission blocker
- The exact next step for the user if access is still blocked
