#!/usr/bin/env bash
#
# smoke-test.sh
#
# Runs check-plugin-versions.sh against throwaway git repos and asserts the
# exact exit code and message of each case, so a crash (any other code) or a
# usage error (2) can't pass for a rejection (1).
#
# Usage: ./scripts/smoke-test.sh

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/check-plugin-versions.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# Ignore the contributor's git config (commit signing, hooks).
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.com
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.com
export GITHUB_STEP_SUMMARY="$TMP/summary.md"

FAILURES=0

commit() {
    git add -A
    git commit -q -m "$1"
}

# Start a fresh repo with one plugin at the paths the check will be given.
# Arguments: $1 = marketplace path, $2 = plugins dir
new_repo() {
    export MARKETPLACE_PATH="$1" PLUGINS_DIR="$2"
    PLUGIN_JSON="$PLUGINS_DIR/foo/.claude-plugin/plugin.json"
    cd "$(mktemp -d "$TMP/repo.XXXXXX")"
    git init -q
    mkdir -p "$(dirname "$MARKETPLACE_PATH")" "$(dirname "$PLUGIN_JSON")"
    echo '{"metadata": {"version": "1.0.0"}, "plugins": [{"name": "foo"}]}' > "$MARKETPLACE_PATH"
    echo '{"name": "foo", "version": "0.1.0"}' > "$PLUGIN_JSON"
    commit "initial"
}

# Edit a JSON file in place. Arguments: $1 = file, $2 = jq filter
edit() {
    jq "$2" "$1" > "$TMP/edited.json"
    mv "$TMP/edited.json" "$1"
}

# Run the check and compare its exit code and output.
# Arguments: $1 = case name, $2 = exit code, $3 = expected text, rest = script arguments
expect() {
    local name="$1" want="$2" text="$3" got=0 output
    shift 3
    output=$("$SCRIPT" "$@" 2>&1) || got=$?
    if [[ "$got" -eq "$want" && "$output" == *"$text"* ]]; then
        echo "PASS: ${name} (exit ${got})"
    else
        echo "FAIL: ${name}: expected exit ${want} and \"${text}\", got exit ${got}:"
        echo "$output"
        FAILURES=$((FAILURES + 1))
    fi
}

DEFAULT_PATHS=(.claude-plugin/marketplace.json plugins)

new_repo "${DEFAULT_PATHS[@]}"
echo "change" > "$PLUGINS_DIR/foo/README.md"
edit "$MARKETPLACE_PATH" '.metadata.version = "1.0.1"'
commit "plugin changed, plugin.json not bumped"
expect "rejects a missing plugin.json bump" 1 "plugin.json version not bumped for foo" HEAD~1

new_repo "${DEFAULT_PATHS[@]}"
edit "$PLUGIN_JSON" '.version = "0.1.1"'
commit "plugin bumped, metadata.version not bumped"
expect "rejects a missing metadata.version bump" 1 "metadata.version not bumped" HEAD~1

new_repo "${DEFAULT_PATHS[@]}"
edit "$MARKETPLACE_PATH" '.metadata.version = "1.0.1" | .plugins[0].version = "0.1.0"'
commit "version set on a marketplace entry"
expect "rejects a version on a marketplace entry" 1 "must not set 'version': foo" HEAD~1

new_repo "${DEFAULT_PATHS[@]}"
edit "$PLUGIN_JSON" '.version = "0.1.1"'
edit "$MARKETPLACE_PATH" '.metadata.version = "1.0.1"'
commit "both versions bumped"
expect "accepts proper bumps" 0 "plugin.json version bumped: 0.1.0 -> 0.1.1" HEAD~1

echo "unrelated" > README.md
commit "no plugin change"
expect "accepts a commit with no plugin change" 0 "No plugin changes detected" HEAD~1

new_repo catalog/market.json extensions
echo "change" > "$PLUGINS_DIR/foo/README.md"
edit "$MARKETPLACE_PATH" '.metadata.version = "1.0.1"'
commit "plugin changed at custom paths, plugin.json not bumped"
expect "rejects a missing bump at custom paths" 1 "plugin.json version not bumped for foo" HEAD~1

new_repo "${DEFAULT_PATHS[@]}"
expect "reports an unknown base ref as 2" 2 "Base ref 'missing' not found" missing
expect "checks a first commit against the empty tree" 0 "New plugin detected" "$(git hash-object -t tree /dev/null)"

git tag base
git checkout -q --orphan unrelated
echo "change" > "$PLUGINS_DIR/foo/README.md"
edit "$MARKETPLACE_PATH" '.metadata.version = "1.0.1"'
commit "missing bump on a branch with no common history"
expect "rejects a missing bump with no merge base" 1 "plugin.json version not bumped for foo" base

new_repo "${DEFAULT_PATHS[@]}"
git rm -q --cached "$MARKETPLACE_PATH"
git commit -q -m "no marketplace yet"
commit "marketplace added"
expect "accepts a new marketplace file" 0 "metadata.version bumped:  -> 1.0.0" HEAD~1

expect "reports a usage error as 2" 2 "Usage:"

if [[ "$FAILURES" -gt 0 ]]; then
    echo "${FAILURES} case(s) failed"
    exit 1
fi
echo "All cases passed"
