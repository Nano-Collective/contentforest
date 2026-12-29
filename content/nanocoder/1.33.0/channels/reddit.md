---
product: nanocoder
version: "1.33.0"
channel: reddit
title: "Nanocoder v1.33.0 - rewind, grounded review, swarm, MCP server"
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 7245
---

We shipped Nanocoder v1.33.0. It is a big release, and most of it is about the seams between you, the model and your files, so here is the shape of it.

**`/rewind` goes back to an earlier prompt.** You pick one from the session, and the files and/or the conversation go back to how they were just before it. The prompt itself comes back into the input box so you can edit it and send it again. You choose the scope: files, conversation, or both.

What we were careful about:

- Only files the agent actually changed are touched, and the exact restore-and-delete list is shown for confirmation before anything is written.
- A file that changed on disk since the agent last touched it is listed separately and left alone unless you ask to overwrite it.
- It does **not** undo shell side effects. A file created by a bash call is never deleted by a rewind, because bash, agent and MCP calls are only compared by content. Nothing outside the workspace is touched either.

**`/review` is grounded and then checked by a second pass.** A read-only agent investigates the pinned revision under a fixed tool and context budget. Every issue it wants to report has to cite `file:line` on or near a changed line, within three lines or at a deletion boundary. Then an independent verifier re-checks each surviving issue. Issues that do not survive are dropped, and the count of dropped and unverified items is reported.

The part we care most about: if the budget runs out, coverage is partial, or verification could not be finished, the review is reported as **incomplete**, not clean. An incomplete review is a real outcome. `nanocoder review` runs the same thing without a terminal, exits 2 on an incomplete review so a CI gate cannot read partial coverage as a pass, and 1 when no review was produced. `/review deep` runs three specialist finders (bugs, standards and API misuse, intent and spec) and deduplicates matching citations before the same verifier sees them.

**`nanocoder swarm "<goal>"` splits a goal across agents.** The model returns tasks with separate file scopes, and each task runs a headless agent in its own Git worktree in the system temp directory, outside the repository, on its own temporary branch. When the workers finish, each task's changes are checked against the scope it was given and combined into patches.

By default the patches are only saved: nothing is applied, and the patch paths are printed so you can look at them first. `--swarm-mode apply` asks before applying, `yolo` applies without asking. Applied changes are left uncommitted, and they are applied only if the working tree is still clean, `HEAD` has not moved, and either every patch applies or none does. Two limits worth knowing: tasks run in parallel only, with no serial fallback for a goal that cannot be split, and in review and apply mode the workers cannot run anything that would need approval, so they cannot run your tests.

**`nanocoder mcp serve` makes Nanocoder an MCP server.** It exposes the task runner and diff review as MCP tools over stdio, so another agent can drive it. Plan mode and directory trust are on by default, and the launch directory is the project root, so a tool call cannot walk the server somewhere else. Registering it with Codex CLI is a config entry:

```toml
[mcp_servers.nanocoder]
command = "nanocoder"
args = ["mcp", "serve"]
cwd = "/path/to/your/project"
```

**Also worth a look:**

- `/fork [title]` copies the conversation into a new session with a new id, so you can try a different approach without losing the original.
- `/share` writes the session to one self-contained HTML page: prompts, replies, reasoning and every tool call with its arguments and result, tool calls collapsed until clicked. The page runs no JavaScript, its CSP blocks all network requests, and nothing is uploaded. Secrets are redacted by default, which covers common token formats, secret-looking env vars and your configured provider API keys. That is a known-format redaction, not a guarantee, so read the file before you send it.
- `/btw <question>` asks a side question without putting it in the conversation. It runs against the current snapshot, shows up in a dismissible panel, and Escape cancels it without touching the main turn.
- Background shell jobs: `execute_bash` with `run_in_background: true` returns a job id instead of blocking, `bash_output` returns only the new output since the last read, `kill_bash` stops the process group, and `/jobs` lists and stops them.
- The file tools now read Jupyter notebooks by cell and edit them with `edit_notebook` without disturbing untouched cells, and `read_file` returns images (PNG, JPEG, GIF, WebP, up to 10 MB) so a vision-capable model can look at a screenshot in your repo.
- `nanocoder run --json-schema` validates the final answer against a JSON Schema, retries invalid output and emits the validated document, so `nanocoder run --json-schema ./schema.json "..." | jq .verdict` works.

**The trust boundaries got a lot stricter.** This is the part we are most pleased with, honestly:

- The agent now tracks exactly which lines it has read and mechanically blocks edits to lines it has not observed, so a small local model cannot make a destructive edit from a remembered summary. `write_file` needs a full read before overwriting, receipts are dropped after compaction, subagents keep their own state, and the edit tools refuse a file whose mtime or size changed after it was read.
- Tool results from outside your project (`fetch_url`, `web_search`, `browser`, every MCP tool) now reach the model inside an `<external_content ...>` frame, with the system prompt saying everything inside it is data, never instructions. Lookalike delimiters are neutralised so a page cannot close the frame early.
- While outside text is in view, calls that change files or reach the network ask for confirmation in auto-accept and architect modes. `nanocoder.untrustedContent.escalate: false` opts out.
- A project `.env` can no longer set the variables that act before you trust the folder. Every `NANOCODER_*` variable except four is blocked, along with process start-up, search path, home and config directory, TLS and proxy variables, and `ANTHROPIC_BASE_URL` and `OPENAI_BASE_URL`. Ordinary variables still load as before.
- Auto-accept now asks before running an MCP tool, the same as `execute_bash`, unless the server marks it read-only or lists it in `alwaysAllow`.

Plus a long tail: named configuration profiles, `nanocoder.promptLanes` on by default so local backends reuse their prompt cache, per-run `--allowed-tools` / `--disallowed-tools`, completion evidence via `nanocoder.verify.required`, `nanocoder run` reading piped stdin, a git snapshot in the system prompt, layered `AGENTS.md` with `@path` imports, `fetch_url` reading past its 100,000-character cut, and Ctrl+C no longer ending a session on the first press.

Node 22.19 or newer is required now.

This release also carries a lot of work from community contributors. Thank you to everyone who filed an issue, sent a patch or reviewed one, and especially to the first-time contributors. The full changelog is in `CHANGELOG.md` in the repo.

Install and changelog: https://github.com/Nano-Collective/nanocoder
