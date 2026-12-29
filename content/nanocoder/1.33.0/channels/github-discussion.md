---
product: nanocoder
version: "1.33.0"
channel: github-discussion
title: "Nanocoder v1.33.0 - rewind, grounded review, swarm, MCP server"
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 13201
---

Nanocoder v1.33.0 is out. It is a large release, and most of it sits in the seams between you, the model, and your files: how you go back, how a review is checked, how a goal is split across agents, and how other agents call into Nanocoder.

```bash
npm install -g @nanocollective/nanocoder
```

Node 22.19 or newer is required.

Repo, issues and the full changelog: https://github.com/Nano-Collective/nanocoder

Built by the [Nano Collective](https://nanocollective.org) - a community collective building AI tooling not for profit, but for the community.

## /rewind: go back to an earlier prompt

`/rewind` lists the prompts in the session, you pick one, and the session goes back to how it was just before that prompt. The prompt itself comes back into the input box so you can edit it and send it again.

You choose the scope: files, the conversation, or both.

File restore uses the timeline's per-tool before-images, so only files the agent actually changed are touched, and the exact restore-and-delete list is shown for confirmation before anything is written. A file that changed on disk since the agent last touched it is listed separately and left alone unless you ask to overwrite it. Prompts are recorded as they are sent, so there is nothing to set up first.

What it does not do:

- It does not undo the side effects of shell commands. A file created by a bash call is never deleted by a rewind, because bash, agent and MCP calls are only compared by content.
- It does not touch changes outside the workspace.

ACP clients get the same behaviour through `_nanocoder/timeline/revert`, including the `filesFailed` and `filesKept` lists, so a partial restore is reported as a partial restore rather than as a clean one. `overwriteChanged: true` reverts the kept files too.

## /review: grounded, then checked by a second pass

`/review` used to be a diff read by a model and a list of opinions. It is now a review with evidence, and it is allowed to fail.

A read-only agent investigates the pinned revision under a fixed tool and context budget. Every issue it wants to report has to cite `file:line` on or near a changed line: within three lines, or at a deletion boundary. Then an independent verifier re-checks each surviving issue before it is shown. Issues that do not survive the verifier are dropped, and the count of dropped and unverified items is reported.

If the budget runs out, if coverage is partial, or if verification could not be finished, the review is reported as incomplete rather than clean. An incomplete review is a real outcome, not an error.

`/review deep` runs the same checks with three specialist finders over the pinned revision: one for bugs, one for standards and API misuse, one for intent and spec. Matching citations are deduplicated, and the survivors go through the same independent verifier with the same citation rules, tool budgets and activity trace. `/review quick` keeps the old one-shot diff review.

There is a live activity view while it runs (`d` for details, `Esc` to cancel). The report and its activity summary are saved with the session, and `/review activity` shows the latest trace.

The same review is available outside the TUI:

```bash
nanocoder review                 # interactive on a terminal
nanocoder review > review.md     # markdown on stdout when piped or redirected
nanocoder review --output-format json 42 > review.json
```

Progress stays on stderr, so stdout carries only the report. The exit code is `0` for a completed review, `2` for an incomplete one so a CI gate cannot read partial coverage as a pass, and `1` when no review was produced. Ctrl+C cancels and still prints what was covered. Like `nanocoder run`, it refuses a directory you have not trusted unless you pass `--trust-directory` or set `NANOCODER_TRUST_DIRECTORY=1`.

## nanocoder swarm: one agent per task, one worktree each

`nanocoder swarm "<goal>"` takes a goal, splits it into tasks with separate file scopes, and runs one headless agent per task. Each task gets its own Git worktree in the system temp directory, outside the repository, and its own temporary branch.

```bash
nanocoder swarm "add unit tests for the utils folder"
nanocoder swarm "migrate the api and ui folders to the new logger" --workers 2 --swarm-mode apply
```

When the workers finish, each task's changes are checked against the scope it was given, and the changes are combined into patches. By default the patches are only saved (`--swarm-mode review`): nothing is applied, and the patch paths are printed for you to look at. `apply` asks before applying, `yolo` applies without asking. Applied changes are left uncommitted, and they are applied only if the working tree is still clean and `HEAD` has not moved, and either every patch applies or none does.

Two things worth being clear about. Tasks run in parallel only: there is no serial fallback for a goal that cannot be split. And in `review` and `apply` mode the workers cannot run anything that would normally need approval, so they cannot run your tests. They keep read-only tools, MCP tools their server marks read-only, and anything in `alwaysAllow`.

Swarm needs an interactive terminal, a Git repository with at least one commit, a clean working tree, and a trusted folder.

## nanocoder mcp serve: Nanocoder as an MCP server

`nanocoder mcp serve` exposes Nanocoder's task runner and diff review as MCP tools over stdio, so another agent can drive it.

| Tool | What it does |
| --- | --- |
| `run_task` | Runs a task and returns the final response, files changed, tool calls and run status |
| `review_diff` | Runs a diff review at a chosen tier |

Plan mode and directory trust checks are on by default. The permission ceiling is plan, so a tool call cannot request a more permissive mode; `--mode auto-accept` raises the ceiling for that server process. The launch directory is the project root, and a tool's optional `cwd` must normalize to exactly that directory, so tool calls cannot walk the server to another repository.

Registering it with Codex CLI is a config entry:

```toml
[mcp_servers.nanocoder]
command = "nanocoder"
args = ["mcp", "serve"]
cwd = "/path/to/your/project"
```

Any MCP client that can launch a local stdio server can do the same thing.

## Also in this release

- **`/fork [title]`** copies the current conversation into a new session with a new session id, so you can try a different approach without losing the original. The original stays in `/resume`, untouched.
- **`/share`** writes the session to a single self-contained HTML page: your prompts, the replies, the reasoning, and every tool call with its arguments and result, in order, with tool calls collapsed until clicked. The page runs no JavaScript, its Content-Security-Policy blocks all network requests, and nothing is uploaded. Secrets are redacted by default, which covers common token formats, secret-looking environment variables and your configured provider API keys. It is a known-format redaction, not a guarantee, so read the file before you send it. `--no-redact` turns it off and `/share --json` writes the same content as deterministic JSON.
- **`/btw <question>`** asks a side question without putting it in the conversation. It runs as a separate tool-free request against the current snapshot, shows the answer in a dismissible panel, can be cancelled with Escape without touching the main turn, and still records usage.
- **Background shell jobs.** `execute_bash` can start a long-running process with `run_in_background: true`, which returns a job id and the first second of output instead of blocking. `bash_output` returns only the output produced since the previous read, and `kill_bash` stops the job's process group. `/jobs` lists running and retained jobs with their id, status, runtime and command, `/jobs <id>` shows a bounded tail of the retained output, and `/jobs kill <id>` stops one. Background jobs go through the same approval and sandbox path as a normal command.
- **Notebooks and images in the file tools.** Jupyter notebooks are read by cell with compact output summaries, created with `write_file`, and edited with `edit_notebook`, which leaves untouched cells byte for byte as they were. `read_file` returns PNG, JPEG, GIF and WebP files (up to 10 MB) as images, so a vision-capable model can look at a screenshot in the repo without you attaching it.
- **`nanocoder run --json-schema`** validates the final answer against a JSON Schema, retries invalid output, and emits the validated document for scripts. Without `--output-format json` the validated value alone goes to stdout, so it pipes straight into `jq`:

```bash
nanocoder run --json-schema ./review.schema.json "Review the working tree changes" | jq .verdict
```

Schemas are compiled and documents validated with Ajv. An invalid schema fails before the run starts.

## Trust boundaries got stricter

A lot of this release is about the agent not doing things on a hunch.

- **Line-level visibility.** The agent now tracks which lines it has actually read and mechanically blocks edits to lines it has not observed, so a small local model cannot make a destructive edit from a remembered summary. `write_file` needs a full read of a file before it will overwrite it, receipts are invalidated after context compaction, and each subagent keeps its own visibility state. `string_replace`, `diff_edit` and `write_file` also refuse a file whose mtime or size changed after it was read.
- **External content is framed as data.** Tool results that came from outside your project (`fetch_url`, `web_search`, `browser` and every MCP tool) now reach the model inside an `<external_content source="..." url="...">` frame, and the system prompt says everything inside it is data, never instructions. Lookalike delimiters inside the content are neutralised so a page cannot close the frame early.
- **Untrusted content escalates.** While text from outside your project is in the model's view, calls that can change files or reach the network ask for confirmation in auto-accept and architect modes, and the prompt names what was read. Set `nanocoder.untrustedContent.escalate` to `false` to opt out. A subagent inherits the mark from its parent and marks its own answer when it read outside text.
- **A project `.env` cannot pre-empt your trust.** Every `NANOCODER_*` variable except `NANOCODER_LOG_LEVEL`, `NANOCODER_CONTEXT_LIMIT`, `NANOCODER_MAX_TURNS` and `NANOCODER_NO_UPDATE_CHECK` is now blocked, along with process start-up, search path, home and config directory, TLS and proxy variables, and `ANTHROPIC_BASE_URL` and `OPENAI_BASE_URL`. The skipped keys are named in the startup warning. Ordinary variables, including API keys, still load as before.
- **Auto-accept asks before MCP tools.** An MCP tool now needs confirmation the same way `execute_bash` does, unless the server annotates it read-only or lists it in `alwaysAllow`. A `nanocoder run` that calls an unlisted MCP tool stops with `tool-approval-required`.

## Smaller things worth knowing

- Named configuration profiles (`nanocoder.profiles`, `nanocoder.defaultProfile`), selectable with `--profile`, `NANOCODER_PROFILE` or `/profile`.
- `nanocoder.promptLanes` is on by default, so the system prompt and tool schemas stay identical for a whole session and local backends reuse their prompt cache across mode switches.
- Per-run `--allowed-tools` and `--disallowed-tools` narrow which built-in, custom, skill and MCP tools are offered, without editing `disabledTools`. Deny wins over allow, and the active filter shows up in `/status` and the boot summary.
- Completion evidence: set `nanocoder.verify.required` to `["pnpm test"]`, or to `"auto"` for the `test`, `typecheck` and `lint` scripts in `package.json`, and a turn that edited files is not accepted as finished until each command has run and exited 0 after the last edit. The final response ends with a `Verification:` line listing each command and its exit code. Off by default.
- `nanocoder run` reads piped stdin, so `git diff | nanocoder run "write a commit message"` works.
- The system prompt carries a short git snapshot at session start (branch, upstream ahead/behind, a `git status` summary and the last five commit subjects), so the model does not spend a turn on `git status` first. `nanocoder.gitContext: false` turns it off.
- `AGENTS.md` is read in layers: a user-level one, plus nested ones picked up from subdirectories the agent touches, ordered broadest to closest so the nearest rules win. `@path` imports are supported.
- `fetch_url` takes `start_index` and `max_length` and can read past its 100,000-character cut.
- Ctrl+C in the chat no longer ends the session on the first press. It cancels a running response, clears a draft, and only exits on a second press within two seconds.

The full list of changes is in `CHANGELOG.md` in the repo. The GitHub release notes are shortened to fit; the changelog is complete.

## Contributors

This release shipped thanks to the many people who filed issues, sent patches and reviewed them. There are too many names to list usefully here, so the short version is: thank you, all of you. First-time contributors especially, welcome.
