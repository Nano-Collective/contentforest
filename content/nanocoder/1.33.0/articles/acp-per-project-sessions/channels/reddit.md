---
product: nanocoder
version: "1.33.0"
channel: reddit
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 4320
---

We just shipped per-project session isolation for ACP in Nanocoder v1.33.0, and it is the kind of change that is more interesting for what it stopped doing than for what it added.

## The thing that was wrong

An ACP server is one long-lived process. Your editor starts it once and then opens a chat per repository. Every chat talks to the same process.

Until now, the process loaded its configuration once, at startup, from the folder it was launched in. So the launch folder's `agents.config.json` decided the `alwaysAllow` list, the `disabledTools` list, the hooks, the sandbox and firewall settings. The launch folder's `.mcp.json` decided the MCP servers. The launch folder's custom tools, commands and skills were the ones on offer.

A chat opened in a different repository still got that repository's working directory, its relative paths, its `AGENTS.md`, its bash. But the settings were the launch folder's. Which produced exactly the failure people hit:

- Project A has an MCP server, project B does not. The chat in B can still call A's server.
- Project A disables a tool in `agents.config.json`. The chat in B still has that tool.
- Project A's config names a provider and model. The chat in A runs on whatever the process launched with.

The nastiest version of this was a mismatch rather than a plain bug. A session's `AGENTS.md` already followed its own folder, because instruction files are resolved from the session's project root. So the model was being told to follow project B's rules while running under project A's permissions. Rules right, settings wrong.

## What changed

Each ACP session now binds to its own folder. It reads that project's `agents.config.json` layered over your global config. It gets that project's custom tools, commands, skills and `.mcp.json` MCP servers. It starts on that project's provider, if the project configures one. A `cd` inside one session's bash moves that session only.

Underneath it is an `AsyncLocalStorage` session context. Config loading asks the active session for its root, so per-folder configs are cached by canonical path (symlinks resolved, so `/var/folders/...` and `/private/var/folders/...` still land on the same launch-folder config). Two sessions in different folders can run concurrently and keep their own settings.

Tools, commands, skills and MCP servers are not config values though, they are constructed objects with their own state, so they get their own construction: a per-folder `ToolManager` and `CustomCommandLoader`, built once per folder and shared by that folder's sessions.

## Two rough edges worth knowing about

**Trust.** A folder other than the launch one has to be trusted on its own. `session/new`, `session/load` and `session/resume` fail with JSON-RPC error `-32003` and `data["nanocoder/trustRequired"]` carrying the folder and its trust status, so a client can run the trust flow and retry. This is stricter than before, and deliberately so: `agents.config.json` can carry hooks and plugins, so reading another folder's is a code-execution surface now. The client can do the trust over the same connection with `_nanocoder/trust/status`, `_nanocoder/trust/grant` and `_nanocoder/trust/revoke`.

**MCP startup.** An MCP server that never answers takes about a minute to fail, and a client will have given up on `session/new` well before that. So the first session in a folder waits up to 10 seconds for that folder's MCP servers. If they are not up by then the session opens without them, the servers keep connecting in the background, and their tools join the prompt from the next turn after they are ready.

Also worth flagging: `session/resume` ignores the client's `cwd`. It puts the session back where it was saved.

## A smaller thing that made this possible

Choosing a model in the editor before a session exists used to mean opening one, so every click in the model picker created a session. There is now `_nanocoder/models/list`, which takes a `cwd` and returns the providers that folder configures, what a session there would start on, and that provider's models. It opens nothing and saves nothing.

If you want the details, the repo has the implementation, the changelog and the tests: https://github.com/Nano-Collective/nanocoder

Happy to answer questions about the design or about the trust model.
