#!/usr/bin/env python3
"""Check that every skill a plugin ships has trigger evals. Runs no model.

For each <plugins-dir>/<plugin>/skills/<skill>/SKILL.md, the plugin's evals/
must hold at least one case that expects the skill to load and at least one
near-miss case that expects it not to. A case is a directory with a non-empty
prompt.md and graders/*.md. Its graders decide which kind it is, not its name:

    type: tool_used
    tool: Skill
    input_match: '"skill"\\s*:\\s*"(?:[\\w-]+:)?my-skill"'   # names the skill
    max: 0                                                 # near-miss only

Usage: check-skill-evals.py [plugins-dir]   (default: plugins)
Exit codes: 0 = pass, 1 = a skill lacks evals, 2 = usage error or no plugins found.
"""

import pathlib
import re
import sys


def read(path):
    """Return a Markdown file's top-level frontmatter scalars and its body."""
    text = path.read_text(encoding="utf-8")
    match = re.match(r"---\n(.*?)\n---[ \t]*(?:\n|$)(.*)", text, re.DOTALL)
    if not match:
        return {}, text.strip()
    fields = {}
    for line in match[1].splitlines():
        key, colon, value = line.partition(":")
        if not colon or not re.fullmatch(r"[\w-]+", key):
            continue
        value = value.strip()
        if value.startswith("'"):
            value = re.match(r"'((?:[^']|'')*)", value)[1].replace("''", "'")
        elif value.startswith('"'):
            value = re.sub(r'\\(["\\/])', r"\1", re.match(r'"((?:[^"\\]|\\.)*)', value)[1])
        else:
            value = re.sub(r"\s+#.*", "", value)
        fields[key] = value
    return fields, match[2].strip()


def names_skill(pattern, names):
    """Whether input_match matches a Skill call for one of names, and not for any skill."""
    def matches(name):
        return re.search(pattern, f'{{"skill":"{name}"}}')
    try:
        return any(map(matches, names)) and not matches("some-other-skill")
    except re.error:
        return False


def has_evals(plugin, skill_md):
    """Return (has a case that expects the skill, has a near-miss case)."""
    skill = {skill_md.parent.name, read(skill_md)[0].get("name", "")} - {""}
    names = skill | {f"{plugin.name}:{name}" for name in skill}
    fires = near_miss = False
    for prompt in plugin.glob("evals/**/prompt.md"):
        if not read(prompt)[1]:
            continue
        for path in prompt.parent.glob("graders/*.md"):
            grader = read(path)[0]
            if grader.get("type") != "tool_used" or grader.get("tool") != "Skill":
                continue
            if not names_skill(grader.get("input_match", ""), names):
                continue
            if grader.get("max") == "0":
                near_miss = True
            elif grader.get("min", "1") != "0":
                fires = True
    return fires, near_miss


def main(args):
    if len(args) > 1:
        print("::error::Usage: check-skill-evals.py [plugins-dir]")
        return 2
    plugins_dir = args[0] if args else "plugins"
    root = pathlib.Path(plugins_dir)
    # A wrong directory has no skills either, so it would pass.
    if not any(root.glob("*/.claude-plugin/plugin.json")):
        print(f"::error::No plugins found in '{plugins_dir}' (<plugin>/.claude-plugin/plugin.json)")
        return 2
    skills = sorted(root.glob("*/skills/*/SKILL.md"))
    failed = 0
    for skill_md in skills:
        plugin = skill_md.parents[2]
        fires, near_miss = has_evals(plugin, skill_md)
        missing = []
        if not fires:
            missing.append("a case that expects the skill to load")
        if not near_miss:
            missing.append("a near-miss case that expects it not to load (max: 0)")
        if missing:
            failed += 1
            print(f"::error file={skill_md}::{plugin.name}:{skill_md.parent.name} is missing "
                  f"{' and '.join(missing)} in {plugin}/evals/")
        else:
            print(f"ok: {plugin.name}:{skill_md.parent.name}")
    print(f"{len(skills)} skill(s) checked, {failed} without the required evals")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
