# claude-plugin-actions

![Version](https://img.shields.io/github/v/release/jedwards1230/claude-plugin-actions?style=flat-square&color=blue)
![CI](https://img.shields.io/github/actions/workflow/status/jedwards1230/claude-plugin-actions/ci.yml?branch=main&style=flat-square&label=ci)
![License](https://img.shields.io/github/license/jedwards1230/claude-plugin-actions?style=flat-square)

Reusable GitHub Actions workflows and actions for [Claude Code plugin marketplaces](https://code.claude.com/docs/en/plugin-marketplaces).

## Workflows

### `check-plugin-versions.yml`

Validates plugin marketplace hygiene on every push and pull request:

- `plugin.json` `version` is bumped whenever files under `plugins/<name>/` change
- `marketplace.json` `metadata.version` is bumped when the catalog changes
- No `version` field on marketplace plugin entries (silently ignored per the [plugins reference](https://code.claude.com/docs/en/plugins-reference#version-resolution-and-release-channels); `plugin.json` is the source of truth)
- Posts a PR comment summarizing added / removed / updated plugins

The check logic lives in [`scripts/check-plugin-versions.sh`](scripts/check-plugin-versions.sh). The reusable workflow checks out the script at its own commit, so the ref you pin covers both, and the run fails if it can't.

#### Inputs

| Input | Description | Default |
|-------|-------------|---------|
| `marketplace-path` | Path to `marketplace.json` relative to repo root | `.claude-plugin/marketplace.json` |
| `plugins-dir` | Directory containing plugin subdirectories (matches `metadata.pluginRoot`) | `plugins` |
| `base-ref` | Git ref to compare against. Name a branch as `origin/<branch>`; a ref that does not exist fails the check | PR base SHA, or `HEAD~1` on push |
| `post-pr-comment` | Post a PR comment summarizing plugin changes | `true` |

#### Consumer usage

Drop this in `.github/workflows/check-plugin-versions.yml` in your marketplace repo:

```yaml
name: Plugin Version Check

on:
  push:
    branches: [main]
    paths: ['plugins/**', '.claude-plugin/marketplace.json']
  pull_request:
    types: [opened, synchronize]
    paths: ['plugins/**', '.claude-plugin/marketplace.json']

permissions:
  contents: read
  pull-requests: write

jobs:
  check:
    uses: jedwards1230/claude-plugin-actions/.github/workflows/check-plugin-versions.yml@v0
    secrets: inherit
```

That's it — no local script copy needed.

#### Local pre-push validation

To run the same checks locally before pushing:

```bash
git clone https://github.com/jedwards1230/claude-plugin-actions /tmp/claude-plugin-actions
bash /tmp/claude-plugin-actions/scripts/check-plugin-versions.sh origin/main
```

## Actions

### `check-skill-evals`

Fails when a plugin skill has no trigger evals. It reads files only and never runs a model. For every `plugins/<name>/skills/<skill>/SKILL.md`, the plugin's `evals/` (the layout [`claude plugin eval`](https://code.claude.com/docs/en/plugins-reference) reads) must hold:

- at least one case that expects the skill to load
- at least one near-miss case that expects it not to load

A case is a directory with a `prompt.md` and `graders/*.md`. Its grader decides which kind it is, not its name:

```yaml
type: tool_used
tool: Skill
input_match: '"skill"\s*:\s*"(?:[\w-]+:)?my-skill"' # must match this skill, not any skill
max: 0 # near-miss only
```

`case.yaml` files are not read. Run it as a step after checkout; `plugins-dir` is the only input (default `plugins`):

```yaml
- uses: actions/checkout@v7
- uses: jedwards1230/claude-plugin-actions/check-skill-evals@v0
```

To run it locally, clone as above and run `python3 /tmp/claude-plugin-actions/scripts/check-skill-evals.py` from the marketplace repo root.

## Version pinning

| Approach | Ref | Update behavior |
|----------|-----|-----------------|
| Latest stable | `@v0` | Moving major tag, gets new features and fixes |
| Pinned minor | `@v0.1` | Gets patch fixes only |
| Pinned patch | `@v0.1.0` | Exact version, no auto-updates |
| Latest unstable | `@main` | Bleeding edge |

Moving tags (`v0`, `v0.1`) are fast-forwarded automatically by the release workflow on every release.

## Tested against

Real-world consumers of this workflow:

- [`jedwards1230/my-wiki`](https://github.com/jedwards1230/my-wiki)
- a private marketplace repo

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for prerequisites, the lint/smoke-test workflow, and the PR & release process.

## License

MIT — see [LICENSE](LICENSE).
