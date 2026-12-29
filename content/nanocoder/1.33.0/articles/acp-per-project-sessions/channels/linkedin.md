---
product: nanocoder
version: "1.33.0"
channel: linkedin
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 1927
---

An ACP server is one process. Your editor opens a chat per repository, and every one of those chats talks to that same process. Until v1.33.0, the process had one opinion about everything: the config it loaded at startup, the MCP servers it connected, the custom commands and skills it offered. A chat opened in another repository got that repository's working directory and its `AGENTS.md`, but it ran under the launch folder's permissions and connected to the launch folder's MCP servers.

Now each ACP session binds to its own folder. It reads that project's `agents.config.json` layered over your global config, so `alwaysAllow`, `disabledTools`, hooks, sandbox and firewall settings come from the project. It gets that project's custom tools, commands, skills and `.mcp.json` servers. It starts on that project's provider, not the one the process launched with. And a `cd` inside one session's bash moves that session only.

The mechanism underneath is an `AsyncLocalStorage` session context: config loading asks the active session for its root, and per-folder configs are cached by canonical path so symlinked paths still resolve to the same launch-folder config. Tool and command setup is separate, because those are constructed objects with their own state. A per-folder `ToolManager` is built once and shared by that folder's sessions.

Two things are worth knowing before you rely on it. A folder other than the launch one has to be trusted on its own, and the client gets JSON-RPC error `-32003` with the folder and its trust status when it is not. And the first session in a new folder waits up to 10 seconds for that folder's MCP servers, then opens without them and picks them up on the next turn if they connect later.

Deep dive on the isolation model: https://github.com/Nano-Collective/nanocoder

Built by the Nano Collective - a community collective building AI tooling not for profit, but for the community.
