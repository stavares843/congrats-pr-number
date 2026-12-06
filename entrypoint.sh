#!/usr/bin/env bash
# Posts a congrats comment on the pull request when its number matches.
# Inputs come from env vars: INPUT_NUMBERS, INPUT_EVERY, INPUT_MESSAGE, GH_TOKEN.
set -euo pipefail

fail() {
  echo "::error::$*"
  exit 1
}

set_output() {
  echo "matched=$1" >> "${GITHUB_OUTPUT:-/dev/null}"
}

# Validate inputs first so a bad config shows up on every run, not only on PR 10000.
message="${INPUT_MESSAGE:-}"
[[ -n "${message//[[:space:]]/}" ]] || fail "'message' is empty."

numbers=()
IFS=',' read -ra raw <<< "${INPUT_NUMBERS:-}"
for n in "${raw[@]}"; do
  n="${n//[[:space:]]/}"
  [[ -z "$n" ]] && continue
  [[ "$n" =~ ^[0-9]{1,15}$ ]] || fail "Invalid value '$n' in 'numbers'. Use a comma separated list like 1000,10000."
  numbers+=("$n")
done

every="${INPUT_EVERY:-}"
every="${every//[[:space:]]/}"
if [[ -n "$every" && ! "$every" =~ ^[1-9][0-9]{0,14}$ ]]; then
  fail "Invalid 'every' value '$every'. Use a positive whole number or leave it empty."
fi

[[ -f "${GITHUB_EVENT_PATH:-}" ]] || fail "GITHUB_EVENT_PATH is not set or missing."
pr="$(jq -r '.pull_request.number // empty' "$GITHUB_EVENT_PATH")"
author="$(jq -r '.pull_request.user.login // empty' "$GITHUB_EVENT_PATH")"
[[ -n "$pr" ]] || fail "No pull request in this '${GITHUB_EVENT_NAME:-unknown}' event. Run this on pull_request_target or pull_request."
[[ "$pr" =~ ^[0-9]+$ ]] || fail "Unexpected PR number '$pr'."

matched=false
for n in "${numbers[@]+"${numbers[@]}"}"; do
  if (( 10#$n == 10#$pr )); then matched=true; fi
done
if [[ -n "$every" ]] && (( 10#$pr % 10#$every == 0 )); then matched=true; fi

if [[ "$matched" != true ]]; then
  echo "PR #$pr does not match numbers '${INPUT_NUMBERS:-}' or every '${every:-off}'. Skipping."
  set_output false
  exit 0
fi

body="${message//"{number}"/"$pr"}"
body="${body//"{author}"/"$author"}"

echo "PR #$pr matched. Posting comment."
if ! gh api --method POST "repos/$GITHUB_REPOSITORY/issues/$pr/comments" -f body="$body" --silent; then
  fail "Could not comment on PR #$pr. Check that the job has 'permissions: pull-requests: write' and 'issues: write'."
fi
set_output true
echo "Done."
