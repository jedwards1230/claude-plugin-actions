# claude-plugin-actions

@CONTRIBUTING.md

Reusable GitHub Actions workflows for Claude Code plugin marketplaces. Consumers pin a `@v0` (or tighter) ref in their marketplace repos to run version hygiene checks without copying scripts.

## Repository Structure

```
.github/
  workflows/
    check-plugin-versions.yml   # Reusable workflow (consumed via workflow_call)
    ci.yml                      # CI: shellcheck, script smoke test, reusable workflow call
    release.yml                 # Release: semver tagging + moving-tag fast-forward
  dependabot.yml                # Weekly action-version bump PRs
check-skill-evals/action.yml    # Composite action (consumed as a step): every plugin skill needs evals
scripts/
  check-plugin-versions.sh     # Check logic — the consumer contract
  smoke-test.sh                # Accept and reject cases for the check; runs locally and in CI
  check-skill-evals.py         # Logic of the check-skill-evals action; its docstring has the rules
  smoke-test-skill-evals.sh    # Accept and reject cases for check-skill-evals.py
tests/marketplace/             # Fixture marketplace for CI's reusable workflow call
CHANGELOG.md                   # Points to GitHub Releases; versioning policy
```

## What the Check Does

`scripts/check-plugin-versions.sh <base-ref>` validates Claude Code plugin marketplace hygiene:

1. **No `version` on marketplace entries** — `plugin.json` is the sole source of truth; marketplace-side `version` fields are silently ignored by the runtime and fail this check.
2. **`plugin.json` version bumped** — any changed file under `plugins/<name>/` requires a version bump in `plugins/<name>/.claude-plugin/plugin.json`.
3. **`metadata.version` bumped** — `marketplace.json`'s `metadata.version` must be incremented whenever any plugin changes.

The reusable workflow checks out this repo at `job.workflow_sha`, its own commit, so a caller's pin covers the script too. Keep the step that verifies it: with an empty ref, checkout silently uses `main`.

## Running Checks Locally

```bash
# From a marketplace repo root:
git clone https://github.com/jedwards1230/claude-plugin-actions /tmp/cpa
bash /tmp/cpa/scripts/check-plugin-versions.sh origin/main
```

Environment variables (both optional):
- `MARKETPLACE_PATH` — path to `marketplace.json` (default: `.claude-plugin/marketplace.json`)
- `PLUGINS_DIR` — plugin root directory (default: `plugins`)

Exit codes: `0` = pass, `1` = version error, `2` = script error (missing dependency, bad arguments, unknown base ref).

## Consumer Usage

```yaml
jobs:
  check:
    uses: jedwards1230/claude-plugin-actions/.github/workflows/check-plugin-versions.yml@v0
    secrets: inherit
```

Inputs: `marketplace-path`, `plugins-dir`, `base-ref`, `post-pr-comment` (all optional — see README).

## CI Workflow

`ci.yml` runs on every push and PR to `main`:
- **shellcheck** — lints `scripts/` via `ludeeus/action-shellcheck`
- **smoke test** — runs both smoke-test scripts, then the `check-skill-evals` action against `tests/marketplace/`: every reject case must exit exactly 1 with its message
- **reusable workflow** — calls `check-plugin-versions.yml` with custom paths and comments off against `tests/marketplace/`, then checks the job log and steps to confirm the inputs took effect

## Releases

Releases are **opt-in via labels** on merged PRs:
- `semver:patch` / `semver:minor` / `semver:major` — triggers a release
- No label → no release

The release workflow (`release.yml`) computes the next version from the latest `vX.Y.Z` tag, generates a changelog from merged PRs, creates an immutable tag, then fast-forwards moving tags (`v0`, `v0.1`) so pinned consumers stay current.

Manual dispatch is supported with `bump_type` and optional `dry_run` inputs.

## Versioning Policy

| Ref | Behavior |
|-----|----------|
| `@v0` | Moving — latest stable major |
| `@v0.1` | Moving — latest patch in the minor |
| `@v0.1.0` | Immutable pinned release |
| `@main` | Bleeding edge |

## Action Version Pins

Third-party actions are pinned to a full commit SHA with a version comment, and Dependabot bumps them. The [workflow files](.github/workflows/) are the only list of current pins. Keep `check-plugin-versions.yml` SHA-pinned: a caller repo that requires SHA pins rejects it otherwise.
