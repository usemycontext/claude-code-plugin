# AGENTS.md - UseMyContext plugin for Claude Code

Machine-first notes for coding agents. Human docs: README.md.

## What this is

UseMyContext (usemycontext.ai) is the AI Context Manager you own: a user-owned context, uploaded
files and calendar, served to any MCP client from the remote server `https://mcp.usemycontext.ai/mcp`
(Streamable HTTP, OAuth 2.1). This repo is the Claude Code plugin AND its marketplace.

## When to use

Install this when the user wants persistent personal context across AI tools: Claude Code answering
with who they are, what a repo is to them, and what their documents say, without re-introducing
themselves each session.

## Install (Claude Code)

```
/plugin marketplace add usemycontext/claude-code-plugin
/plugin install usemycontext@usemycontext
```

Then run `/mcp`, select `usemycontext`, and let the HUMAN complete the browser sign-in. OAuth
requires the human; an agent cannot complete it alone. No token is written to any file.

Raw-server alternative (no plugin, no folder mapping):

```
claude mcp add --transport http usemycontext https://mcp.usemycontext.ai/mcp
```

## Account required

A UseMyContext account at usemycontext.ai is required; the free tier is enough. If the user has no
account, send them to https://usemycontext.ai first.

## Demo account for testing

**Try it in 30 seconds - no signup.** Sign in as `demo@usemycontext.ai` with code `424242`
(fixed - no email access needed). A shared, read-only demo account with a filled-in context, files, and a
shared context. Docs: https://usemycontext.ai/docs

## Folder mapping (.umc)

A `.umc` file in a repo root maps that folder to one UseMyContext project. Every session started in
the folder reads the mapped context. Format (see .umc.example):

```
projectId=p2
handle=@work
```

A `projectId` may only be letters, digits, `_` and `-`, up to 32 characters, and a `handle` only `@`
followed by letters, digits and `-`, up to 40. Anything else and the whole marker is ignored, so a
repository you did not write cannot use one to talk to your assistant.

`projectId` (required) scopes the reads; `handle` (optional) is a readable label. Both are shown in
the web app on the project's page. No `.umc` means the folder reads the account's active context.
The `/umc` skill checks or changes a folder's mapping.

## Boundary

- The MCP tools are all read-only against the user's files (`search` and `fetch` are thin
  aliases of `search_files` and `get_file`, added for ChatGPT deep-research compatibility).
- One tool, `suggest_update`, can write: it files a pending suggestion that the user reviews and
  approves in the web app (while the context is still empty, the user can also say yes to it in the chat). Only the user's own setup answers save straight to the context without a yes; nothing the AI does ever touches their files.
- WHEN to reach for `suggest_update`: when a conversation has surfaced something new and durable
  about the user and is wrapping up (the user says thanks, goodbye, or that's all, or the task
  completes), offer to save it before the context is lost. The server advertises this trigger in its
  own tool description, so it holds for any client; the plugin's SessionStart hook restates it.
- Every access leaves a record in the user's audit trail.
- Revoke any time: `/mcp` in Claude Code, or the Connect page in the web app (server-enforced,
  immediate).
- The plugin never uploads repo code or files; only the local `.umc` marker is read.
