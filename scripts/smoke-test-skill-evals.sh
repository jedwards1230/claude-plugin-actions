#!/usr/bin/env bash
#
# smoke-test-skill-evals.sh
#
# Runs check-skill-evals.py against a throwaway plugin and asserts the exact
# exit code and message of each case.
#
# Usage: ./scripts/smoke-test-skill-evals.sh

set -euo pipefail

SCRIPT="$(cd "$(dirname "$0")" && pwd)/check-skill-evals.py"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

FAILURES=0

# Write an eval case. Arguments: $1 = case, $2 = skill in input_match, rest = extra grader lines
add_case() {
    local dir="plugins/foo/evals/$1" skill="$2"
    shift 2
    mkdir -p "$dir/graders"
    printf -- '---\ndescription: "x"\n---\n\nDo the thing.\n' > "$dir/prompt.md"
    {
        printf -- '---\ntype: tool_used\ntool: Skill\n'
        printf 'input_match: '\''"skill"\\s*:\\s*"(?:[\\w-]+:)?%s"'\''\n' "$skill"
        [[ $# -eq 0 ]] || printf '%s\n' "$@"
        printf -- '---\n'
    } > "$dir/graders/grader.md"
}

# Start a fresh plugin "foo" with skill "bar", one case that expects it and one near-miss
new_plugin() {
    cd "$(mktemp -d "$TMP/repo.XXXXXX")"
    mkdir -p plugins/foo/skills/bar plugins/foo/.claude-plugin
    echo '{"name": "foo", "version": "0.1.0"}' > plugins/foo/.claude-plugin/plugin.json
    printf -- '---\nname: bar\ndescription: x\n---\nBody\n' > plugins/foo/skills/bar/SKILL.md
    add_case loads bar
    add_case near-miss bar "arm: both" "min: 0" "max: 0"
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

NO_FIRE="foo:bar is missing a case that expects the skill to load in"
NO_MISS="foo:bar is missing a near-miss case"

new_plugin
expect "accepts a covered skill" 0 "1 skill(s) checked, 0 without"

rm -r plugins/foo/evals/loads
expect "rejects a skill with no case that expects it" 1 "$NO_FIRE"

new_plugin
rm -r plugins/foo/evals/near-miss
expect "rejects a skill with no near-miss" 1 "$NO_MISS"

rm -r plugins/foo/evals
expect "rejects a skill with no evals" 1 "to load and a near-miss case"

new_plugin
rm -r plugins/foo/evals/near-miss
add_case near-miss-by-name-only bar
expect "ignores a near-miss name without max: 0" 1 "$NO_MISS"

new_plugin
rm -r plugins/foo/evals/loads
add_case asserts-nothing bar "min: 0"
expect "ignores a grader that allows zero calls" 1 "$NO_FIRE"

new_plugin
rm -r plugins/foo/evals/loads
add_case other-skill bar-two
add_case any-skill '[\w-]+'
expect "ignores graders for another skill or any skill" 1 "$NO_FIRE"

new_plugin
: > plugins/foo/evals/loads/prompt.md
expect "ignores a case with no prompt" 1 "$NO_FIRE"

new_plugin
echo "Do the thing." > plugins/foo/evals/loads/prompt.md
expect "accepts a prompt with no frontmatter" 0 "ok: foo:bar"

new_plugin
add_case loads '(bar'
expect "ignores an invalid input_match" 1 "$NO_FIRE"

new_plugin
mkdir -p plugins/foo/skills/baz
cp plugins/foo/skills/bar/SKILL.md plugins/foo/skills/baz/SKILL.md
sed -i.bak 's/^name: bar/name: baz/' plugins/foo/skills/baz/SKILL.md
expect "names the uncovered skill of two" 1 "foo:baz is missing"

new_plugin
mv plugins/foo/skills/bar plugins/foo/skills/bar-dir
expect "accepts the frontmatter name when the directory differs" 0 "ok: foo:bar-dir"

rm -r plugins/foo/skills plugins/foo/evals
expect "accepts a plugin with no skills" 0 "0 skill(s) checked"

mv plugins extensions
expect "accepts a custom plugins dir" 0 "0 skill(s) checked" extensions
expect "reports a missing plugins dir as 2" 2 "No plugins found in 'plugins'"
expect "reports an empty plugins dir as 2" 2 "No plugins found in ''" ""
expect "reports a plugins dir one level off as 2" 2 "No plugins found in 'extensions/foo'" extensions/foo

if [[ "$FAILURES" -gt 0 ]]; then
    echo "${FAILURES} case(s) failed"
    exit 1
fi
echo "All cases passed"
