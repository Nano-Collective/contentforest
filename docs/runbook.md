---
title: ContentForest — Runbook
status: live
owner: Will Lamerton
---

# ContentForest — Runbook

Operational reference for the people who actually keep this thing running. If you're here because something broke, jump to **[When something breaks](#when-something-breaks)** at the bottom; it covers the common symptoms.

## Requesting a release pack

Release packs are generated on demand, issue-driven, matching every other content flow (change-request, collective-request, personal-request). There is no cron and no manual workflow dispatch for release generation.

1. Open a **[Request New Release Content](https://github.com/Nano-Collective/contentforest/issues/new?template=release-request.yml)** issue.
2. Fill the form:
   - **Product** — dropdown, auto-synced from `config/products.json` (e.g. `nanocoder`, `nanotune`, `get-md`, `json-up`).
   - **Version** — the release tag without the `v` prefix (e.g. `1.28.0`).
   - **Additional context** (optional) — an angle or emphasis folded into the source material the agent works from.
3. File it. The agent reads the product's GitHub release, generates the full pack (channel posts + any articles) and validates it. The run takes 8–15 minutes typical, longer worst case (`docs/handoff.md` §1 has the cost ceiling).

**No pull request.** A pack that passes validation is pushed straight to `main` by the `land` job (`land-content.yaml`), which first checks the commit only touches `content/` and that the site still builds. The issue gets a comment linking the commit and is closed; the push triggers a Cloudflare Pages rebuild and the pack appears at `/p/<product>/<version>/` on the live site within a few minutes. Every other request flow (change, collective, personal) lands the same way.

A pack that **fails** validation never reaches `main`: it is left on its `release/<product>-<version>-issue-<n>` branch, the issue is labelled `failed-validation` and told where to look. See [Reading a failed attempt](#reading-a-failed-attempt).

**Iterating:** if the first attempt fails, edit the issue body to refine and comment `/retry` on the issue. To adjust a pack that has already landed, file a **Request a content change** issue.

## Calendar planner & weekly X batch

Full reference in [`docs/calendar.md`](./calendar.md); the operational essentials:

- **Weekly X batch** ([`x-daily.yaml`](https://github.com/Nano-Collective/contentforest/actions/workflows/x-daily.yaml), cron `15 0 * * 1`, Monday 00:15 UTC) generates the week's 30-post evergreen X pool (6/day × 5 weekdays) and, if it validates, pushes it straight to `main`. A batch that fails validation turns the run red and stays on its `auto/x-daily-<date>` branch; re-run the workflow to regenerate it. To run for a specific week, **Run workflow** with `date=<that week's Monday>`.
- **Planner** ([`calendar-plan.yaml`](https://github.com/Nano-Collective/contentforest/actions/workflows/calendar-plan.yaml), daily cron `45 0 * * *` + on push to `content/**`) runs `pnpm plan-calendar --commit`, validates every ledger, builds the site, and pushes the ledgers straight to `main`. That triggers a Pages rebuild — the live `/calendar` refreshes within a few minutes — and the discussion publisher (anything due is auto-posted; see `docs/calendar.md`).

**How the automations push to `main`:** `main` requires a pull request for the workflow token, so every automation pushes with the `DISCUSSIONS_TOKEN` PAT via `scripts/ci/land-on-main.sh`. If that token expires, nothing lands — the runs go red at the push step. Rotate the secret and re-run.

**Backfill / force a refresh:** dispatch `calendar-plan.yaml` (**Run workflow**), or locally `pnpm plan-calendar --commit` and commit `content/_calendar/`.

**Weekend/weekday note:** the planner only schedules Monday–Friday. Empty weekend cells and a current-week Monday that's already in the past are expected, not a bug — unposted past items reflow forward onto the next weekday (see `docs/calendar.md` → Reflow).

## Reading a failed attempt

When the validator's hard rules still fail after the orchestrator's per-agent retry budget is exhausted, the attempt is **not** published. It is pushed to its request branch (`release/…`, `change/…`, `collective/…`, `personal/…` or `auto/x-daily-<date>`) so a human can read what the agent produced, and the issue is labelled `failed-validation` / `failed-change` with a link to the branch.

1. Open the branch from the issue comment. `meta.json` (or the `*-request.json` sidecar) records which agent failed (`failed_agent`) and the validator failures as `{file, rule, expected, actual}`.
2. Usually: refine the issue body and comment `/retry` — the branch is discarded and regenerated.
3. To finish it by hand instead: check out the branch, fix the files, run `pnpm validate --pack <product>/<version> --root content`, and open a PR from the branch (or push the fix to `main` if you have bypass rights).

### Validator rule reference

| Rule | What it means | Fix |
| --- | --- | --- |
| `meta-exists` / `meta-parses` | `meta.json` missing or invalid JSON | Re-write `meta.json` to the shape in `prompts/agents/release-channels.md`. |
| `file-exists` | A required channel or article file is missing | Write the file. Check the agent's prompt for the expected paths. |
| `frontmatter-shape` / `frontmatter-product` / `frontmatter-version` | Frontmatter missing fields, or `product` / `version` don't match the pack | Fix the frontmatter to match the pack's product + version. |
| `channel-known` | `frontmatter.channel` not in `config/channels.json` | Use one of `linkedin`, `x`, `github-discussion`, `reddit`. |
| `max-chars` | X post over 280 chars | Trim. |
| `max-words` | LinkedIn / Reddit / GH Discussion over the channel max | Restructure to be more concise; don't truncate mid-thought. |
| `forbidden-term` | Brand-doc forbidden phrase appeared (case-insensitive) | Re-read `_refs/collective/organisation/brand.md`, re-ground the wording. |
| `no-placeholder` | Unresolved `{{TODO}}` / `{{RELEASE_URL}}` / etc. | Replace the placeholder with real content. |
| `link-product-repo` | Body doesn't contain the product repo root URL | Add the repo URL at least once. |
| `link-not-release` | Body contains a `/releases/tag/` or `/releases/download/` URL | Replace with the repo root URL. |
| `articles-cap` | More than 3 articles | Delete the weakest article directory. |
| `article-slug-kebab-case` / `article-slug-matches` / `article-meta-shape` | Article structure issue | Rename the directory (kebab-case) or fix the article's `meta.json`. |

`min-words` shortfalls are hard failures — pad the body until it clears the floor, or lower `min_words` on the channel if the floor is wrong.

## Cleaning up stale state

### Orphan branches

The workflow deletes its own branch once the content lands on `main`, and when a run produces no channel files (system failure). A branch that is still there is a failed attempt; `/retry` replaces it, or delete it by hand:

```bash
gh api -X DELETE repos/Nano-Collective/contentforest/git/refs/heads/release/<product>-<version>-issue-<n>
```

### Abandoned attempts

If an attempt failed and you want to re-run the same `<product>/<version>`, comment `/retry` on the original **Request New Release Content** issue (edit the issue body first if you want to refine the request), or file a fresh one.

### Stale `_local/` or `_test/` content

These directories are gitignored. To wipe them:

```bash
rm -rf content/_local content/_test
```

## When `fetch-refs` fails

`scripts/fetch-refs.ts` pulls from `https://docs.nanocollective.org/llms.txt` and every doc it lists. If the docs site is down or `llms.txt` 404s, the script fails loudly.

- **Verify the docs site:** `curl -I https://docs.nanocollective.org/llms.txt`. If it 404s, the docs site is the problem — file an issue against [`Nano-Collective/docs`](https://github.com/Nano-Collective/docs) and pause generation runs until it's up.
- **Partial outage** (one or two docs 404 but `llms.txt` is up): re-run with `pnpm fetch-refs --allow-partial`. The agent reads whatever made it into `_refs/`; missing brand or product docs may degrade output quality but won't crash the pipeline.

## When `detect-releases` misses a real release

`scripts/detect-releases.ts` diffs the live GitHub releases against `content/<product>/index.json`. It can miss a release if:

- The release was published as a plain git tag without a GitHub Release entry (no `body` to fetch).
- The product's `index.json` was manually bumped without a real generation run.
- GitHub's API is rate-limiting.

**Workaround:** file a **Request New Release Content** issue with the explicit product + version (see [Requesting a release pack](#requesting-a-release-pack)). The orchestrator does the right thing even when the release body is empty (it falls back gracefully).

## Rolling back a bad merge

If a release pack merges and the content reads badly:

1. **Easiest path:** open a follow-up PR that edits the files in place. Cloudflare Pages rebuilds on merge to `main`. No special procedure.
2. **Revert the merge commit:** `git revert <merge-sha>`, push to `main`, Pages rebuilds and the pack disappears from the file viewer.
3. **Surgical:** delete just the offending files (`rm content/<product>/<version>/channels/<file>.md`), commit, push. The file viewer reflects whatever's on disk.

There is no "unpublish" step beyond editing the source. Nothing is posted automatically (planning §14), so a bad pack never reaches an audience until a human copy-pastes it.

## When something breaks

Quick reference for the common symptoms:

| Symptom | First place to look |
| --- | --- |
| Workflow hangs at `attempt 1/N` | Did Nanocoder get a TTY? Check the `script -qfec` invocation in `runNanocoder` (`scripts/generate-content.ts`). Trust prompt? Confirm `--trust-directory` is in the spawn argv. |
| `gh pr create` fails | Org-level **"Allow Actions to create PRs"** toggle on `https://github.com/organizations/Nano-Collective/settings/actions`. |
| Validator reports `file-exists` for files you can see | Path-shape mismatch. Check the agent's prompt for the expected paths and the `expectedFiles` function in `scripts/validate-content.ts`. |
| Cloudflare Pages bot comments on PRs | Pages project has a Git connection. Disconnect or restrict preview branches. |
| `min-words` failure on a thin patch release | Either flesh the body out, or lower `min_words` for that channel in `config/channels.json` / `config/team.json` if the floor is genuinely wrong. |
| TypeScript fails on `_repos/<product>/...` files | `tsconfig.json` exclude list missing — re-add `_repos`, `_refs`, `content/_local`, `content/_test`. |
| Sign-out button missing on the live site | The `iss` field isn't in the get-identity response. Check the Access app's claims config. |
| Sign-out button 404s | The per-app `/cdn-cgi/access/logout` is being served by Pages's 404. The Navbar derives the team-domain logout from `iss` instead — confirm the user actually has an identity (the button is hidden when not). |
