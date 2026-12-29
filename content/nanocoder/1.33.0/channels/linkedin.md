---
product: nanocoder
version: "1.33.0"
channel: linkedin
title: "Nanocoder v1.33.0"
generated_at: "2026-12-29T22:55:09.451Z"
model: "MiniMax-M3.1-Flash"
char_count: 2141
---

Nanocoder v1.33.0 is out. It is a big release, and most of it sits in the seams between you, the model and your files.

`/rewind` goes back to an earlier prompt. You pick one, the files and/or the conversation go back to how they were just before it, and the prompt comes back into the input box so you can edit it and send it again. Only files the agent actually changed are touched, and you confirm the restore list before anything is written. It does not undo the side effects of shell commands.

`/review` is grounded now. A read-only agent investigates the pinned revision under a fixed budget, every issue has to cite a file and line near a changed line, and an independent verifier re-checks each one before it is reported. If the budget or the coverage ran out, the review says it is incomplete rather than clean. `nanocoder review` also runs without a terminal, with exit code 2 for an incomplete review so a CI gate cannot read partial coverage as a pass.

`nanocoder swarm "<goal>"` splits a goal into tasks with separate file scopes and runs one headless agent per task, each in its own Git worktree outside the repository. By default it only saves patches for you to look at.

`nanocoder mcp serve` exposes Nanocoder's task runner and diff review as MCP tools over stdio, so another agent can drive it.

Also in this release: `/fork`, `/share` (one self-contained HTML page, no JavaScript, known secret formats redacted by default), `/btw` side questions, background shell jobs with `/jobs`, notebook and image support in the file tools, and `nanocoder run --json-schema` for scripts.

Much of the rest is about trust. The agent now tracks which lines it has read and refuses edits to lines it has not seen. Content from outside your project reaches the model inside a frame that marks it as data. A project `.env` can no longer set the variables that decide how Nanocoder starts.

Node 22.19 or newer is required now. This release also carries a lot of work from community contributors, so thank you to everyone who sent a patch, filed an issue or reviewed one.

Repo and changelog: https://github.com/Nano-Collective/nanocoder
