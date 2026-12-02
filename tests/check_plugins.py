#!/usr/bin/env python3
"""Hermetic checks for harness plugin manifests. No simulator."""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = "ios-sim-driver"
VERSION = "0.1.0"
REPO = "https://github.com/saman-mb/samans-useful-skills-library"
DESC = "Drive a booted iOS Simulator without taking the Mac pointer or keyboard."

failures = []


def fail(message):
    failures.append(message)


def load(rel):
    path = ROOT / rel
    try:
        return json.loads(path.read_text())
    except Exception as exc:
        fail(f"{rel}: {exc}")
        return None


def only(obj, allowed, label):
    extra = sorted(set(obj) - set(allowed))
    if extra:
        fail(f"{label}: unknown keys {extra}")


def require(obj, keys, label):
    missing = [key for key in keys if key not in obj]
    if missing:
        fail(f"{label}: missing {missing}")


def skill_dir(rel):
    path = (ROOT / rel).resolve()
    if not str(path).startswith(str(ROOT.resolve())):
        fail(f"{rel} escapes the repo")
        return
    if ".." in Path(rel).parts:
        fail(f"{rel} contains ..")
    skill = path / "SKILL.md" if path.name != "skills" else path / PLUGIN / "SKILL.md"
    if path.name == "skills":
        skill = path / PLUGIN / "SKILL.md"
    elif path.name == PLUGIN:
        skill = path / "SKILL.md"
    else:
        skill = path / "SKILL.md"
    if not skill.is_file():
        fail(f"{rel} does not contain {PLUGIN}/SKILL.md")


def contained(rel):
    """A './'-prefixed path, inside the repo, with no parent traversal."""
    if not isinstance(rel, str) or not rel.startswith("./") or ".." in Path(rel).parts:
        fail(f"path must start with ./ and stay inside the repo: {rel!r}")
        return None
    path = (ROOT / rel).resolve()
    if not str(path).startswith(str(ROOT.resolve())):
        fail(f"{rel} escapes the repo")
        return None
    return path


def main():
    front = (ROOT / "skills" / PLUGIN / "SKILL.md").read_text()
    match = re.match(r"---\n(.*?)\n---", front, re.S)
    if not match or f"name: {PLUGIN}" not in match.group(1) or "description:" not in match.group(1):
        fail("SKILL.md frontmatter name must be ios-sim-driver and include a description")

    claude = load(".claude-plugin/plugin.json")
    if claude:
        require(claude, ["name", "description", "version", "skills"], "claude plugin")
        if claude.get("name") != PLUGIN or claude.get("version") != VERSION:
            fail("claude plugin name/version drifted")
        expected_skills = ["./skills/ios-sim-driver", "./skills/ios-qa-loop"]
        if claude.get("skills") != expected_skills:
            fail("claude skills path drifted")
        for rel in expected_skills:
            skill_dir(rel[2:])
        qa_front = (ROOT / "skills" / "ios-qa-loop" / "SKILL.md").read_text()
        qa_match = re.match(r"---\n(.*?)\n---", qa_front, re.S)
        if not qa_match or "name: ios-qa-loop" not in qa_match.group(1):
            fail("ios-qa-loop SKILL.md frontmatter name drifted")

    claude_market = load(".claude-plugin/marketplace.json")
    if claude_market:
        require(claude_market, ["name", "owner", "plugins"], "claude marketplace")
        if claude_market.get("name") != "samans-useful-skills-library":
            fail("claude marketplace name drifted")
        entry = claude_market["plugins"][0]
        if entry.get("name") != PLUGIN or entry.get("source") != "./":
            fail("claude marketplace entry drifted")

    agent = load("plugin.json")
    if agent:
        only(
            agent,
            ["$schema", "name", "version", "description", "author", "homepage", "repository", "license", "keywords", "extensions"],
            "agent plugin",
        )
        require(agent, ["$schema", "name", "version", "description"], "agent plugin")
        if agent.get("$schema") != "https://agent-plugins.org/schemas/1.0.0/plugin.schema.json":
            fail("agent plugin $schema is not the 1.0.0 manifest")
        if agent.get("name") != PLUGIN or agent.get("version") != VERSION:
            fail("agent plugin name/version drifted")
        if agent.get("description") != DESC:
            fail("agent plugin description drifted")
        only(agent.get("author") or {}, ["name", "email", "url"], "agent author")

    cursor = load(".cursor-plugin/plugin.json")
    if cursor:
        only(
            cursor,
            [
                "name", "displayName", "description", "version", "minClientVersions", "author",
                "publisher", "homepage", "repository", "license", "logo", "keywords", "category",
                "tags", "commands", "agents", "skills", "rules", "hooks", "variables", "mcpServers",
            ],
            "cursor plugin",
        )
        require(cursor, ["name", "displayName", "version", "description", "logo"], "cursor plugin")
        if cursor.get("name") != PLUGIN or cursor.get("version") != VERSION:
            fail("cursor plugin name/version drifted")
        if cursor.get("displayName", "").lower().startswith(("cursor", "antigravity", "claude", "gemini")):
            fail("cursor displayName uses another product as a prefix")
        if "skills" in cursor:
            fail("cursor plugin should use default skills/ discovery")
        logo = ROOT / cursor.get("logo", "")
        if not logo.is_file():
            fail("cursor logo is missing")
        only(cursor.get("author") or {}, ["name", "email"], "cursor author")

    cursor_market = load(".cursor-plugin/marketplace.json")
    if cursor_market:
        only(cursor_market, ["name", "owner", "metadata", "plugins"], "cursor marketplace")
        require(cursor_market, ["name", "owner", "plugins"], "cursor marketplace")
        only(cursor_market.get("owner") or {}, ["name", "email"], "cursor owner")
        if cursor_market.get("name") != "samans-useful-skills-library":
            fail("cursor marketplace name drifted")
        if len(cursor_market.get("plugins") or []) != 1:
            fail("cursor marketplace should list one plugin")
        entry = cursor_market["plugins"][0]
        only(entry, ["name", "source", "description", "minClientVersions"], "cursor marketplace plugin")
        require(entry, ["name", "source"], "cursor marketplace plugin")
        if entry.get("name") != PLUGIN or entry.get("source") != ".":
            fail("cursor marketplace source must be '.' so the repo root plugin resolves")
        plugin_json = (ROOT / entry["source"] / ".cursor-plugin" / "plugin.json").resolve()
        if not plugin_json.is_file():
            fail("cursor marketplace source does not contain .cursor-plugin/plugin.json")

    codex = load(".codex-plugin/plugin.json")
    if codex:
        only(
            codex,
            ["name", "version", "description", "author", "homepage", "repository", "license", "keywords", "skills", "apps", "hooks", "mcpServers", "interface"],
            "codex plugin",
        )
        require(codex, ["name", "version", "description", "skills"], "codex plugin")
        if codex.get("name") != PLUGIN or codex.get("version") != VERSION:
            fail("codex plugin name/version drifted")
        if codex.get("skills") != "./skills/":
            fail("codex skills path must be ./skills/")
        skill_root = contained(codex["skills"])
        if skill_root and not (skill_root / PLUGIN / "SKILL.md").is_file():
            fail("codex skills path has no ios-sim-driver skill")
        interface = codex.get("interface") or {}
        only(
            interface,
            [
                "displayName", "shortDescription", "longDescription", "developerName", "category",
                "capabilities", "websiteURL", "privacyPolicyURL", "termsOfServiceURL", "defaultPrompt",
                "brandColor", "composerIcon", "logo", "logoDark", "screenshots",
            ],
            "codex interface",
        )
        if not str(interface.get("logo", "")).startswith("./"):
            fail("codex interface logo must be a ./ path")
        logo = contained(interface.get("logo", ""))
        if logo and not logo.is_file():
            fail("codex logo is missing")

    codex_market = load(".agents/plugins/marketplace.json")
    if codex_market:
        only(codex_market, ["name", "interface", "plugins"], "codex marketplace")
        require(codex_market, ["name", "plugins"], "codex marketplace")
        if codex_market.get("name") != "samans-useful-skills-library":
            fail("codex marketplace name drifted")
        if len(codex_market.get("plugins") or []) != 1:
            fail("codex marketplace should list one plugin")
        entry = codex_market["plugins"][0]
        only(entry, ["name", "source", "policy", "category"], "codex marketplace plugin")
        require(entry, ["name", "source", "policy", "category"], "codex marketplace plugin")
        if entry.get("name") != PLUGIN:
            fail("codex marketplace plugin name drifted")
        source = entry.get("source") or {}
        only(source, ["source", "path", "url", "ref", "sha"], "codex source")
        if source.get("source") != "local":
            fail("codex marketplace source must be local")
        plugin_root = contained(source.get("path", ""))
        if plugin_root and not (plugin_root / ".codex-plugin" / "plugin.json").is_file():
            fail("codex marketplace path has no .codex-plugin/plugin.json")
        policy = entry.get("policy") or {}
        only(policy, ["installation", "authentication"], "codex policy")
        if policy.get("installation") not in {"AVAILABLE", "INSTALLED_BY_DEFAULT", "NOT_AVAILABLE"}:
            fail("codex installation policy is not a documented value")
        if policy.get("authentication") != "ON_INSTALL":
            fail("codex authentication policy drifted")

    agy = load(".antigravity-plugin/plugin.json")
    if agy:
        only(
            agy,
            [
                "$schema", "name", "displayName", "description", "version", "disabled", "logo",
                "suggestedPrompts", "skills", "author", "homepage", "repository", "license",
                "keywords", "extensions",
            ],
            "antigravity plugin",
        )
        require(agy, ["name", "displayName", "description", "version", "logo", "author", "suggestedPrompts"], "antigravity plugin")
        if agy.get("$schema") != "https://antigravity.google/schemas/v1/plugin.json":
            fail("antigravity $schema drifted")
        if not re.fullmatch(r"[a-z0-9]+(-[a-z0-9]+)*", agy.get("name", "")):
            fail("antigravity name is not kebab-case")
        if agy.get("name") != PLUGIN or agy.get("version") != VERSION:
            fail("antigravity name/version drifted")
        if "skills" in agy:
            fail("antigravity skills field is extra on top of skills/ and should be omitted")
        title = agy.get("displayName", "")
        if title.lower().startswith(("antigravity", "gemini", "claude", "cursor")) or title.lower().endswith("plugin"):
            fail("antigravity displayName uses a forbidden prefix or suffix")
        description = agy.get("description", "")
        if not 80 <= len(description) <= 180:
            fail(f"antigravity description length {len(description)} is outside 80..180")
        prompts = agy.get("suggestedPrompts") or []
        if not 1 <= len(prompts) <= 3 or any(not re.search(r"\S", item) for item in prompts):
            fail("antigravity suggestedPrompts must be 1 to 3 non-empty strings")
        logo = agy.get("logo", "")
        if logo.startswith(("/", "http")) or ".." in Path(logo).parts or not (ROOT / logo).is_file():
            fail("antigravity logo must be a file inside the plugin")
        author = agy.get("author")
        if isinstance(author, dict):
            only(author, ["name", "email", "url"], "antigravity author")
            if author.get("url") and not str(author["url"]).startswith("https://"):
                fail("antigravity author url must be https")
        elif not isinstance(author, str):
            fail("antigravity author must be a string or object")

    if (ROOT / "plugin.json").is_file() and not (ROOT / ".antigravity-plugin" / "plugin.json").is_file():
        fail("root plugin.json needs .antigravity-plugin/plugin.json so Antigravity does not parse the Agent Plugins manifest")

    if failures:
        for message in failures:
            print(f"plugins: {message}", file=sys.stderr)
        return 1
    print("plugins ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
