---
product: nanocoder
version: "1.33.0"
channel: github-discussion
title: "One ACP agent process, many projects: how session isolation works"
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 14181
---

In Nanocoder v1.33.0, an ACP session binds to its own folder. Not just its working directory: its config, its tools, its commands, its skills, its MCP servers and the provider it talks to. One long-lived `nanocoder --acp` process can now serve editor chats in several repositories at once, and their settings do not leak into each other.

This is a deep dive into how that works and what it changed.

## The problem: a process that used to have one opinion

An ACP server is started once by an editor and then serves as many chats as the editor opens. The protocol asks the client to name a `cwd` for each session, and the natural expectation is that the agent works in that directory. Until v1.33.0, that was only half true.

The agent process loaded its configuration once, at startup, from the directory it was launched in. The launch folder's `agents.config.json` decided the `alwaysAllow` list, the `disabledTools` list, the lifecycle hooks, the sandbox and firewall settings, the auto-commit behaviour, the compaction and retry limits, the system prompt, the tune settings and the list of providers. The launch folder's `.mcp.json` decided the MCP servers. The launch folder's custom tools, custom commands and skills were the ones on offer.

A session opened in a different repository got that repository's working directory, its relative paths, its bash, its `AGENTS.md` and its file-tool boundary. It did not get the repository's settings. Its `alwaysAllow` came from wherever the editor happened to have been started. Its MCP servers were the launch folder's, connected to the wrong project. Its custom commands were the launch folder's.

The result was a specific and unpleasant failure mode. Open two projects in the same editor, one of which has an MCP server the other does not, and the chat in the project without the server can still call it. One project disables a tool in `agents.config.json`; the chat in the other project still has it. The two chats are nominally separate threads, but they are not separate environments.

The trust-boundary work elsewhere in v1.33.0 made this worse before it made it better. If `agents.config.json` is a code-execution surface, then reading the wrong folder's is a real problem, not a cosmetic one.

## The fix, in two parts

There are two separate mechanisms here, and it is worth keeping them apart, because they solve different problems.

### 1. Per-session config resolution

The first part changes where configuration is read from.

Nanocoder now has a session context (`source/services/session-context.ts`), built on Node's `AsyncLocalStorage`. A session context holds the session's project root, the session's working directory after a bash `cd`, the session id and a per-session value map. Every request and every turn for a session runs inside its context.

Config loading asks that context first. `getConfigRoot()` returns the active session's folder, falling back to the process working directory when there is no session (the TUI, `nanocoder run`, `--plain`, the daemon, all of which are one session per process). `getAppConfig()` returns the launch folder's config when there is no active session, and the session folder's config when there is.

The launch folder keeps a single cached config object. Other folders get their own, cached by canonical root in a `sessionRootConfigs` map. The canonicalisation resolves symlinks, because on macOS a client may name the launch directory as `/var/folders/...` while the process sees `/private/var/folders/...`, and that session should still share the launch folder's config rather than load a second copy of it.

The layering is the same layering the CLI uses. A session in its own folder reads that folder's `agents.config.json` layered over your global config, so `alwaysAllow`, `disabledTools`, lifecycle hooks, formatters, `sandbox`, `firewall`, `autoCommit`, auto-compact and retry settings, `systemPrompt`, tune and the provider list all come from the session's own project. A session in the launch folder is unchanged.

Because the context is per-async-call rather than per-process, two sessions in different folders can run concurrently and keep their own settings. There is a test for exactly that in `source/config/session-root-config.spec.ts`: two reads in different folders, interleaved with a delay, return different `alwaysAllow` lists.

This part also fixes something that was already a bit odd before. A session's `AGENTS.md` already followed its own folder, because the instruction files are resolved from the session's project root. So the project rules were right while the settings were wrong, which is the worst combination: the model was told to follow one project's rules while running under another project's permissions. Now both come from the same place.

### 2. Per-folder tool and command setup

The second part is about what the session can actually do.

Tools, custom commands, skills and MCP servers are not config values. They are constructed objects with their own state, so they need their own construction.

`source/acp/acp-folder-tools.ts` does the work. It builds a fresh `ToolManager` and a `CustomCommandLoader` for the folder, runs the skill pipeline against it (which loads the folder's custom tools, its subagents, its skill bundles and their members), and then connects the folder's MCP servers from its `.mcp.json` alongside your global ones.

There is one wrinkle, and it is about time. An MCP server that never answers takes about a minute to fail. A client may well have given up on `session/new` well before that. So the first session to open in a folder waits up to 10 seconds for that folder's MCP servers. If they are not up by then, the session opens without them, the servers keep connecting in the background, and their tools join the prompt from the next turn after they are ready. The session is marked stale so the prompt is rebuilt when they land.

The setup happens once per folder, not once per session. Every session in the same folder shares that folder's `ToolManager`, its commands and its connected MCP servers. The launch folder's setup still happens once at startup, as before.

The tools are disconnected when the agent exits, and when a folder's trust is revoked.

### 3. Where the session starts

A session in another project does not necessarily start on the provider the process started on.

The launch provider is usually right for the launch folder. It is often wrong for another project: the project may configure a different provider, or may not configure the launch provider at all, in which case the launch provider's endpoint or key is not what that project wants.

So a session in a folder other than the launch folder resolves its own start: the provider the agent would have picked if it had been started in that folder (your last-used provider, if that project configures it, otherwise its first one), with the last-used model for that provider when it is still on offer. If the folder configures the launch provider in exactly the same way, the process default is kept, because nothing would change. If none of the folder's providers can be reached, the session stays on the current provider rather than opening broken.

Two things follow from this that are worth stating plainly. First, the provider a session runs on belongs to that session, not to the process. Changing the provider in one chat does not move another, and a turn that is already running finishes on the model it started with. Second, a project that has no reachable provider of its own is not silently served by the launch provider's credentials. It stays on the process default and says so in the log.

### 4. Asking before opening the session

Choosing a model in the editor before the session exists used to require opening one, which created a session per click.

`_nanocoder/models/list` takes a `cwd` and returns the providers configured for that folder, what a new session there would start on, and the models of that provider. It opens no session, saves nothing, and does not change the last-used provider or model. With a `provider` argument it returns that provider's models instead, which may ask the provider over the network.

`session/new` also reads `_meta["nanocoder/startWith"]` as `{provider?, model?}`. It applies to that session only: later sessions still start on the last-used model. A choice Nanocoder cannot use is logged and skipped, and the response's config options show what is actually in effect, so a client never has to guess.

### 5. Trust per folder

A folder other than the launch one has to be trusted on its own. `session/new`, `session/load` and `session/resume` for such a folder fail with JSON-RPC error code `-32003` and `data["nanocoder/trustRequired"]` carrying the folder and its trust status, so a client can run the trust flow and retry. The folder's config, hooks, plugins, MCP servers and `.env` are not loaded before that.

This matters more than it used to. Before this release, opening a session in another folder mostly meant inheriting the launch folder's settings, which was wrong but did not execute that other folder's code. Now it does, so the trust prompt sits on the path where it belongs.

## What a session actually owns

Putting the pieces together, a session in Nanocoder v1.33.0 owns:

- Its **working directory**: relative paths, `execute_bash`, the git tools and the file-tool containment boundary. A `cd` in one session's bash moves that session only.
- Its **config**: `alwaysAllow`, `disabledTools`, lifecycle hooks, formatters, `sandbox`, `firewall`, `autoCommit`, auto-compact, retry and turn limits, `systemPrompt`, tune and the provider list, from its own `agents.config.json` layered over your global config.
- Its **tools**: the built-ins, plus its own project's custom tools, its own project's skills and skill bundles, and its own project's MCP servers from its `.mcp.json` alongside your global ones.
- Its **commands**: the custom commands of its own project.
- Its **provider and model**: its own, with the last-used model for that provider when it is on offer.
- Its **instructions**: the project `AGENTS.md` and nested ones discovered from its own files, with the nested layer kept per session.
- Its **hooks**: `session-start`, `user-prompt-submit` and `session-end` now fire for ACP sessions, as they already did for the TUI and `run`. Each editor chat is a session. `session-start` output reaches that chat's first prompt in a `<hook-context>` block, and a `user-prompt-submit` hook that exits non-zero blocks the prompt before any model call and shows its reason.

Some of that was already true before v1.33.0. The point of the release is that it is now true consistently, which is what makes the earlier parts safe to rely on.

## The parts that are shared, deliberately

Not everything is per-folder, and it is worth being clear about what stays shared so nobody assumes more isolation than there is.

- **Your global config** is global. A session's project config layers over it, so a global `alwaysAllow` still applies in every project.
- **A folder's tool setup is shared by that folder's sessions.** Two chats in the same repository share one `ToolManager` and one set of MCP connections. That is a performance decision, not a leak: they are the same project, so they should see the same tools.
- **Your last-used model is a preference, not a per-folder value.** A session in another folder starts on the last-used provider *if that project configures it*, otherwise on its first configured provider. The picker lists the providers that folder actually has.
- **Editor-provided MCP servers are per session.** The servers the client sends with `session/new` exist for that session and its subagents only, and `session/close` disconnects them.
- **The launch folder's config object is shared by reference.** A session in the launch folder gets the same object, not a copy, so it is genuinely the launch folder's settings and not a snapshot of them.

## What it costs

Session isolation is not free, and the release notes are honest about the parts that cost something.

Opening the first session in a new folder does the work of loading that folder's skills, tools and commands, and waits up to 10 seconds for its MCP servers. It is a per-folder cost, paid once, and later sessions in that folder start against a warm setup.

A session in another folder also has to be trusted on its own, which means the client has to handle the `-32003` error and drive the trust flow. The client can do this without leaving the connection: `_nanocoder/trust/status`, `_nanocoder/trust/grant` and `_nanocoder/trust/revoke` are all exposed, and they take an absolute `cwd` and load nothing the folder defines. A client that prefers the CLI can use `nanocoder trust --status`, `nanocoder trust --grant <fingerprint>` and `nanocoder trust --revoke` instead.

And `session/resume` ignores the client's `cwd`: it puts the session back in the directory it was saved with. A resumed session goes where it came from, not where the client asks.

## Testing it

The behaviour is covered in the repository rather than asserted here. `source/config/session-root-config.spec.ts` covers a session reading its own folder's config, the launch folder staying unchanged outside a session context, a session in the launch folder sharing its config however the folder is spelled (including through a symlink), concurrent sessions in different folders keeping their own settings, and a config reload dropping the session folders with it. `source/acp/acp-folder-tools.spec.ts` covers the MCP wait: a server that never answers does not hold the session open, and a folder with no MCP servers has nothing left connecting.

## Where to read more

The ACP documentation covers the session contract, the extension methods, the trust flow and the setup for Zed, Xcode, JetBrains IDEs, Neovim and Emacs. The full changelog is in `CHANGELOG.md`.

Repo, issues and the full changelog: https://github.com/Nano-Collective/nanocoder

Built by the [Nano Collective](https://nanocollective.org) - a community collective building AI tooling not for profit, but for the community.
