#!/usr/bin/env bash
# Runs entrypoint.sh against sample events with a fake `gh`, so no real API calls are made.
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
events="$root/tests/events"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# Fake gh: logs its arguments and exits with FAKE_GH_EXIT (default 0).
mkdir -p "$tmp/bin"
cat > "$tmp/bin/gh" <<'GH'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
exit "${FAKE_GH_EXIT:-0}"
GH
chmod +x "$tmp/bin/gh"

passed=0
failed=0

# run <name> <event file> <expected exit> <expected matched or -> <expected gh args or -> [VAR=value ...]
run() {
  local name="$1" event="$2" want_exit="$3" want_matched="$4" want_gh="$5"
  shift 5
  : > "$tmp/out"
  : > "$tmp/gh.log"
  env -i PATH="$tmp/bin:$PATH" HOME="$HOME" \
    GITHUB_EVENT_PATH="$events/$event" GITHUB_EVENT_NAME=pull_request_target \
    GITHUB_REPOSITORY=owner/repo GITHUB_OUTPUT="$tmp/out" GH_LOG="$tmp/gh.log" GH_TOKEN=fake \
    INPUT_NUMBERS="1000,10000" INPUT_EVERY="" INPUT_MESSAGE="Congrats @{author}, you opened pull request #{number} in this repository! :tada:" \
    "$@" "$root/entrypoint.sh" > "$tmp/log" 2>&1
  local code=$?
  local matched gh_args
  matched="$(sed -n 's/^matched=//p' "$tmp/out")"
  gh_args="$(cat "$tmp/gh.log")"
  local ok=true
  [[ "$code" == "$want_exit" ]] || ok=false
  [[ "$want_matched" == "-" || "$matched" == "$want_matched" ]] || ok=false
  if [[ "$want_gh" == "-" ]]; then
    [[ -z "$gh_args" ]] || ok=false
  else
    [[ "$gh_args" == "$want_gh" ]] || ok=false
  fi
  if [[ "$ok" == true ]]; then
    echo "ok   $name"
    passed=$((passed + 1))
  else
    echo "FAIL $name (exit=$code matched='$matched' gh='$gh_args')"
    sed 's/^/     /' "$tmp/log"
    failed=$((failed + 1))
  fi
}

comments="api --method POST repos/owner/repo/issues"
default_body="Congrats @octocat, you opened pull request"
run "10000 matches default list"   pr-10000.json 0 true  "$comments/10000/comments -f body=$default_body #10000 in this repository! :tada: --silent"
run "1000 matches default list"    pr-1000.json  0 true  "$comments/1000/comments -f body=$default_body #1000 in this repository! :tada: --silent"
run "42 is skipped"                pr-42.json    0 false -
run "custom list with spaces"      pr-42.json    0 true  "$comments/42/comments -f body=$default_body #42 in this repository! :tada: --silent" INPUT_NUMBERS=" 7 , 42 "
run "every 500 matches 1500"       pr-1500.json  0 true  "$comments/1500/comments -f body=$default_body #1500 in this repository! :tada: --silent" INPUT_EVERY=500
run "every 500 skips 42"           pr-42.json    0 false - INPUT_EVERY=500
run "empty numbers, every 21"      pr-42.json    0 true  "$comments/42/comments -f body=$default_body #42 in this repository! :tada: --silent" INPUT_NUMBERS="" INPUT_EVERY=21
run "custom message, placeholders twice" pr-10000.json 0 true "$comments/10000/comments -f body=10000! 10000! thanks octocat --silent" INPUT_MESSAGE="{number}! {number}! thanks {author}"
# shellcheck disable=SC2016 # literal $(...) on purpose: it must not be executed
run "message is not executed"      pr-10000.json 0 true  "$comments/10000/comments -f body=\$(touch pwned) \`id\` --silent" INPUT_MESSAGE='$(touch pwned) `id`'
run "empty message fails"          pr-42.json    1 ""    - INPUT_MESSAGE=" "
run "invalid numbers fails"        pr-42.json    1 ""    - INPUT_NUMBERS="1000,abc"
run "every 0 fails"                pr-42.json    1 ""    - INPUT_EVERY=0
run "non PR event fails"           push.json     1 ""    -
run "API error fails"              pr-10000.json 1 ""    "$comments/10000/comments -f body=$default_body #10000 in this repository! :tada: --silent" FAKE_GH_EXIT=1

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
