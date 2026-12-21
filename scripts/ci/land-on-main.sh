#!/usr/bin/env bash

# Lands the commits on HEAD straight onto main — no pull request.
#
# ContentForest's automations (the planner, the weekly X batch, the issue
# request flows, the dropdown syncs) used to open a PR for every change and
# wait for a human to merge it. They now run their checks in the workflow and,
# when those pass, call this to push the result to main directly.
#
# main is protected by a ruleset that requires a pull request, which the
# workflow's own GITHUB_TOKEN cannot bypass. MAIN_PUSH_TOKEN is a PAT that can
# (the same one the discussions publisher stamps content with). Pushing with a
# PAT rather than GITHUB_TOKEN also means the push triggers the downstream
# workflows — the Pages deploy, the planner, the syncs — exactly as merging a
# PR used to.
#
# The caller is responsible for the checks. This only rebases onto the latest
# main and pushes, retrying when another automation lands first.
set -euo pipefail

: "${MAIN_PUSH_TOKEN:?MAIN_PUSH_TOKEN is not set}"

if [ -z "$(git log --oneline origin/main..HEAD)" ]; then
	echo "HEAD has nothing that main lacks — nothing to land"
	exit 0
fi

AUTH=$(printf 'x-access-token:%s' "$MAIN_PUSH_TOKEN" | base64 | tr -d '\n')
echo "::add-mask::$AUTH"

# actions/checkout persists GITHUB_TOKEN as an extra Authorization header.
# The empty value clears it for this one command so the PAT is what is sent.
HEADER="http.https://github.com/.extraheader"

MAX_ATTEMPTS=5
for attempt in $(seq 1 "$MAX_ATTEMPTS"); do
	git fetch --quiet origin "+refs/heads/main:refs/remotes/origin/main"
	# autoStash: a site build can rewrite tracked files such as next-env.d.ts.
	if ! git -c rebase.autoStash=true rebase --quiet origin/main; then
		git rebase --abort || true
		echo "::error::could not rebase onto main — it changed the same files"
		exit 1
	fi
	if git -c "$HEADER=" -c "$HEADER=AUTHORIZATION: basic $AUTH" \
		push --quiet origin "HEAD:refs/heads/main"; then
		echo "landed $(git rev-parse --short HEAD) on main"
		exit 0
	fi
	echo "push attempt ${attempt}/${MAX_ATTEMPTS} was rejected; retrying"
	sleep $((attempt * 3))
done

echo "::error::could not push to main after ${MAX_ATTEMPTS} attempts"
exit 1
