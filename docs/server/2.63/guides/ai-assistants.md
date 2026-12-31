# AI assistants

There are two ways to use AI with PennyPusher, both off until someone turns them on:

- **AI chat**, inside the app, with an AI service or local model that the environment's owner connects.
- **Outside assistants** (MCP): people connect their own assistant (Claude, or any client that speaks the Model Context
  Protocol) to one environment with an access token.

This page covers what a server operator turns on; how to use them is in the app's own guides.

## AI chat

### What it needs
- **The background worker.** The worker calls the AI service, so it needs Redis and outgoing HTTPS (or a route to your
  local model). Chat uses at most `CELERY_CONCURRENCY` minus one process, and at least one. With one process, as in the
  lite profile, a scheduled job can start up to 5 minutes late while the chat is answering.
- **A server admin** turns it on under Settings, Server, AI chat, sets how many messages a person may send per day, and
  approves the addresses of services other than Claude and OpenAI.
- **The environment's owner** allows AI chat and adds an AI connection with their own API key. The provider bills that
  account, so set a spending limit there too.
- **Each person** agrees to what is sent before they first use a connection.

### Addresses of other services
Any service with OpenAI-style Chat Completions and tool calling works. For Ollama on the same machine as Docker, that is
usually `http://host.docker.internal:11434/v1`. The server makes these requests, so approve only addresses you trust:

- `http` is accepted only for a private network or this machine.
- Link-local addresses and cloud metadata services are always refused, and redirects are not followed.
- Removing an address stops its use before the next request.

### What is kept
Conversations are encrypted, private to the person, and deleted 30 days after their last message. API keys are
encrypted and never shown again. A PennyPusher backup holds both conversations and keys **unencrypted**, for as long as
you keep it, so store backups somewhere private. The server's log says when an
answer ran and how it ended, never what was said.

## Outside assistants (MCP)

### Turning it on
1. In the setup wizard (Sign-in), switch on **AI assistant access** and choose the maximum lifetime of a
   token (at most 365 days; tokens always expire). It is off by default.
2. The environment's owner allows **Outside assistants** in the app. Turning it off blocks existing tokens too.
3. People agree once to how outside assistants use their data, then create tokens in the app, each for one environment,
   read only or read and write, with limits. Withdrawing that consent pauses all of their tokens.

### The endpoint
- `POST /api/mcp`, JSON-RPC over HTTP (stateless). Send `Authorization: Api-Key <token>`.
- Access tokens work on this endpoint only; the rest of the API rejects them.
- Every request with a token is written to the environment's audit log, marked with the token's prefix; changes are
  shown as "via AI · (token name)".

### For people using it
The in-app guides cover creating a token, the limits, pausing AI changes and undoing them. The assistant gets its
instructions, the glossary, how the money works and the workflows from the MCP server, and the same guides can be
downloaded as a Claude Agent Skill from `GET /api/v2/ai/skill`.
