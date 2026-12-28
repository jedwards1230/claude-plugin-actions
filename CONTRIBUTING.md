# Contributing to claude-plugin-actions

This repo ships a reusable GitHub Actions workflow for Claude Code plugin marketplace version hygiene and an action that requires skill evals, each with its script. All changes go through the workflow below.

## Prerequisites

- [shellcheck](https://www.shellcheck.net/) (v0.9+) — to lint shell scripts locally
- [jq](https://jqlang.org/) — used by the version check and its smoke test
- `python3` — runs the skill evals check (stdlib only)

## Build, test & lint

```bash
# Lint the scripts (mirrors the Shellcheck CI job)
shellcheck scripts/*.sh

# Run the checks against throwaway repos (the Script smoke test CI job)
./scripts/smoke-test.sh
./scripts/smoke-test-skill-evals.sh
```

When you change a rule in `check-plugin-versions.sh` or `check-skill-evals.py`, add or update its case in `smoke-test.sh` or `smoke-test-skill-evals.sh`. Each case asserts the exact exit code and message.

CI also calls `check-plugin-versions.yml` itself, with custom paths and PR comments off, against the fixture in `tests/marketplace/`. It uses the workflow file and script from your PR. It covers a passing check only, because a rejected one would turn the CI run red. The call also runs inside this repo, so if you change how the workflow checks out its script, try it from another repo: pin a caller to your commit on a temporary branch and check that its log shows `Script commit:` with that SHA.

## Documentation

Keep documentation current as part of the change, not as a follow-up — update the README and any affected docs in the same PR.

## Before you open a PR

- Make sure all CI checks pass locally first — run shellcheck and the smoke test before pushing.

## Branching & commits

- Branch off `main`; never commit directly to `main`.
- Use [Conventional Commits](https://www.conventionalcommits.org/) prefixes (`feat:`, `fix:`, `docs:`, `chore:`, `refactor:`, `test:`, …).
- Sign your commits where possible (`git commit -S`).
- Keep each PR focused; delete dead code rather than commenting it out.

## Pull requests

- Open the PR against `main`.
- Every PR runs CI. Resolve **all** review threads before the PR is merged.
- An automated code review runs on each PR; address and resolve its threads like any other review.
- A PR can be merged once CI is green and all review threads are resolved.

## Releases

Releases are triggered by a `semver:patch`, `semver:minor`, or `semver:major` label on the merged PR. The self-contained workflow (`.github/workflows/release.yml`) increments the latest `vX.Y.Z` tag, creates an immutable version tag, fast-forwards moving tags (`v0`, `v0.1`) so pinned consumers stay current, and publishes a GitHub Release with a changelog. Manual dispatch is available with explicit `bump_type` and `dry_run` inputs.
