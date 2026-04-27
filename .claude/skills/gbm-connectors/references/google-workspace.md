# Google Workspace Reference

Load this file only when resolving Google Workspace-backed references or when the caller intends to read, search, or create content across Google Docs, Sheets, Drive, Gmail, Calendar, Slides, Forms, or Chat.

## Connector Choice

- Prefer Google Workspace MCP when it is available and authenticated.
- Otherwise prefer a configured local CLI path such as `gws` or `google-workspace-mcp` CLI.
- Otherwise fall back to direct Google API access if OAuth credentials or service account are configured.

## MCP Notes

- The Google Workspace MCP server supports 12 services with 100+ tools in one unified interface: Gmail, Drive, Docs, Sheets, Calendar, Slides, Forms, Chat, Tasks, Contacts, and Search.
- Auth uses Google Desktop OAuth client — no redirect URIs or port configuration needed.
- OAuth credentials set via environment variables or `client_secret.json` in project root:
  ```
  export GOOGLE_OAUTH_CLIENT_ID="your-id"
  export GOOGLE_OAUTH_CLIENT_SECRET="your-secret"
  ```
- For Claude Desktop: install via `.dxt` extension file from releases, configure in Settings → Extensions → Google Workspace MCP.
- For Claude Code: the server provides a full CLI — no additional configuration needed with desktop OAuth client.
- Community servers: `taylorwilsdon/google_workspace_mcp` (comprehensive), `ngs/google-mcp-server` (Calendar, Drive, Gmail, Sheets, Docs, Slides).

## CLI Notes

- The `gws` CLI and `google-workspace-mcp` CLI provide terminal access to Google Workspace APIs.
- If a CLI is installed, inspect its help first and prefer machine-readable output modes when available.
- Treat community CLIs as local convenience paths, not official substitutes for MCP or the Google APIs.

## What To Ask Before Accessing Google Workspace

For **read/search** operations:

- Which Google product (Docs, Sheets, Drive, Gmail, Calendar, Slides)
- Document/file ID or search query
- Workspace account (if multiple configured)

For **write/create** operations:

- Target product and document/file ID (or create new)
- Content to write or modify
- Sharing/permission requirements
- Do not modify shared documents without explicit user intent

## Per-Product API Details

### Google Docs
- **API**: Google Docs API v1
- **Key operations**: create, get, batchUpdate (insert/delete/format text)
- **Rate limits**: shared quota — 429 on excess, use exponential backoff
- **Identifier**: Document ID (alphanumeric string from URL: `docs.google.com/document/d/<DOCUMENT_ID>/edit`)

### Google Sheets
- **API**: Google Sheets API v4
- **Key operations**: spreadsheets.get, spreadsheets.values.get/update/append, spreadsheets.batchUpdate
- **Rate limits**: 100 requests per 100 seconds per user; requests >180s timeout
- **Constraints**: max 10 million cells per spreadsheet, max 100 concurrent collaborators
- **Identifier**: Spreadsheet ID (from URL: `docs.google.com/spreadsheets/d/<SPREADSHEET_ID>/edit`)

### Google Drive
- **API**: Google Drive API v3
- **Key operations**: files.list, files.get, files.create, files.update, files.export
- **Rate limits**: 12,000 queries per minute per project; per-user limits apply
- **Identifier**: File ID (alphanumeric, from URL: `drive.google.com/file/d/<FILE_ID>/view`)
- **Search**: `files.list` with `q` parameter supports full-text search, MIME type filters, folder scoping

### Gmail
- **API**: Gmail API v1
- **Key operations**: messages.list, messages.get, messages.send, threads.list, threads.get
- **Rate limits**: 250 quota units per user per second; sending limits: 2,000 emails/day, 500 recipients/email
- **Constraints**: max 60 messages received/minute, 86,400/day
- **Identifier**: Message ID (opaque string), Thread ID (opaque string)
- **Search**: `messages.list` with `q` parameter supports Gmail search syntax (from:, to:, subject:, has:attachment, etc.)
- **Scopes**: `gmail.readonly` for read, `gmail.send` for sending, `gmail.modify` for full access

### Google Calendar
- **API**: Google Calendar API v3
- **Key operations**: events.list, events.get, events.insert, events.update, calendarList.list
- **Rate limits**: shared quota per project
- **Identifier**: Event ID (opaque string), Calendar ID (email-like: `primary` or `calendar@group.calendar.google.com`)

### Google Slides
- **API**: Google Slides API v1
- **Key operations**: presentations.get, presentations.create, presentations.batchUpdate
- **Rate limits**: shared quota per project
- **Identifier**: Presentation ID (from URL: `docs.google.com/presentation/d/<PRESENTATION_ID>/edit`)

## Auth Notes

- Google Workspace APIs support OAuth 2.0 (user consent) and service accounts (server-to-server).
- OAuth 2.0 is the standard for user-context access — use for reading personal docs, sending email, etc.
- Service accounts use `GOOGLE_APPLICATION_CREDENTIALS` env var pointing to a JSON key file.
- Required OAuth scopes vary by product:
  - Docs: `https://www.googleapis.com/auth/documents`
  - Sheets: `https://www.googleapis.com/auth/spreadsheets`
  - Drive: `https://www.googleapis.com/auth/drive`
  - Gmail: `https://www.googleapis.com/auth/gmail.readonly` (or `.modify`, `.send`)
  - Calendar: `https://www.googleapis.com/auth/calendar`
- Prefer MCP OAuth flow over asking users to paste credentials.
- If direct API access is the only viable path, ask whether OAuth credentials or a service account key are already configured before asking the user to set them up.

## Identifier Patterns

- **Document IDs**: alphanumeric strings, typically 44 characters (e.g., `1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms`)
- **Google Workspace URLs** follow patterns:
  - Docs: `https://docs.google.com/document/d/<ID>/edit`
  - Sheets: `https://docs.google.com/spreadsheets/d/<ID>/edit`
  - Drive: `https://drive.google.com/file/d/<ID>/view`
  - Slides: `https://docs.google.com/presentation/d/<ID>/edit`
  - Gmail: `https://mail.google.com/mail/u/0/#inbox/<MESSAGE_ID>`
- **Shared/published links** may use `/pub` or `export` endpoints instead of `/edit`.

## What To Record In Reference Notes

- Which Google product was accessed (Docs, Sheets, Drive, Gmail, Calendar, Slides)
- Document/file ID and title
- Whether MCP, CLI, or direct API was chosen and why
- Whether OAuth or service account auth was used
- Any scope, quota, or permission blocker
- The exact next step for the user if access is still blocked
