# congrats-pr-number

Composite GitHub Action that posts a congrats comment on a pull request when its number hits a milestone, like 1000 or 10000.

## Layout

- `action.yml`: composite action, one bash step that runs `entrypoint.sh`.
- `entrypoint.sh`: the logic. Validates inputs, reads the PR number and author from the event file with `jq` and calls the GitHub API with `gh api`.
- `tests/run.sh`: runs `entrypoint.sh` against `tests/events/*.json` with a fake `gh` it writes to a temp dir.
- `.github/workflows/example.yml`: example workflow that uses `stavares843/congrats-pr-number@v1`.

## Test

CI (`.github/workflows/ci.yml`) runs:

```sh
shellcheck entrypoint.sh tests/run.sh
bash tests/run.sh
```

plus actionlint through `raven-actions/actionlint@v2.3.0`, and on pull requests a smoke test of the action with a number that does not match (output `matched` must be `false`).

## Release

Tags `v1.0.0` and `v1` point to the same commit, with a GitHub release for `v1.0.0`. Users pin `@v1`. For a new v1.x.y release, tag it and move `v1` to it.

## Rules

- Inputs reach the script through `env:` only. Never put `${{ }}` inside a `run:` script. The `message is not executed` test checks this.
- Call the GitHub API with `gh api`.
- The example uses `pull_request_target`. The action only reads the PR number and author from the event payload. Never check out or run code from the PR head.
- Workflows use `actions/checkout@v7.0.1`.
