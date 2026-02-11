#!/usr/bin/env python3
"""
Skill Discovery Script for Meta-Orchestrator
Scans for installed skills, plugins, and MCP configurations.
"""

import os
import json
import re
import sys
from pathlib import Path


def find_skills(base_paths=None):
    """Find all SKILL.md files and extract name + description."""
    if base_paths is None:
        base_paths = [
            os.path.expanduser("~/.claude/skills"),
            ".claude/skills",
            "/mnt/skills/user",
            "/mnt/skills/public",
            "/mnt/skills/examples",
        ]
    
    skills = []
    for base in base_paths:
        base = Path(base)
        if not base.exists():
            continue
        for skill_md in base.rglob("SKILL.md"):
            content = skill_md.read_text(encoding="utf-8", errors="ignore")
            # Extract YAML frontmatter
            match = re.match(r'^---\s*\n(.*?)\n---', content, re.DOTALL)
            if match:
                frontmatter = match.group(1)
                name_match = re.search(r'^name:\s*(.+)$', frontmatter, re.MULTILINE)
                desc_match = re.search(r'^description:\s*(.+)$', frontmatter, re.MULTILINE | re.DOTALL)
                name = name_match.group(1).strip() if name_match else skill_md.parent.name
                # Handle multi-line descriptions
                desc = ""
                if desc_match:
                    desc_text = desc_match.group(1).strip()
                    # Stop at next YAML key
                    desc_lines = []
                    for line in desc_text.split('\n'):
                        if re.match(r'^[a-z]+:', line) and not line.startswith(' '):
                            break
                        desc_lines.append(line)
                    desc = ' '.join(desc_lines).strip()
                
                skills.append({
                    "name": name,
                    "description": desc[:200] + "..." if len(desc) > 200 else desc,
                    "path": str(skill_md),
                    "category": _categorize_path(str(skill_md)),
                })
    return skills


def find_plugins(base_paths=None):
    """Find all Claude plugins via plugin.json."""
    if base_paths is None:
        base_paths = [
            os.path.expanduser("~/.claude/plugins"),
            ".",
        ]
    
    plugins = []
    for base in base_paths:
        base = Path(base)
        if not base.exists():
            continue
        for pj in base.rglob("plugin.json"):
            if ".claude-plugin" in str(pj):
                try:
                    data = json.loads(pj.read_text())
                    plugins.append({
                        "name": data.get("name", pj.parent.parent.name),
                        "description": data.get("description", ""),
                        "path": str(pj.parent.parent),
                    })
                except (json.JSONDecodeError, IOError):
                    pass
    return plugins


def find_mcps(config_paths=None):
    """Find MCP server configurations."""
    if config_paths is None:
        config_paths = [
            os.path.expanduser("~/.claude/mcp.json"),
            ".mcp.json",
            "mcp.json",
        ]
    
    mcps = []
    for cp in config_paths:
        cp = Path(cp)
        if not cp.exists():
            continue
        try:
            data = json.loads(cp.read_text())
            servers = data.get("mcpServers", data.get("servers", {}))
            for name, config in servers.items():
                mcps.append({
                    "name": name,
                    "url": config.get("url", ""),
                    "type": config.get("type", "unknown"),
                })
        except (json.JSONDecodeError, IOError):
            pass
    return mcps


def _categorize_path(path: str) -> str:
    if "/user/" in path:
        return "user"
    elif "/public/" in path:
        return "system"
    elif "/examples/" in path:
        return "example"
    return "project"


def print_registry():
    """Print full registry of available resources."""
    print("=" * 60)
    print("META-ORCHESTRATOR: SKILL REGISTRY")
    print("=" * 60)
    
    skills = find_skills()
    print(f"\n📦 SKILLS ({len(skills)} found)")
    print("-" * 40)
    for s in skills:
        print(f"  [{s['category']}] {s['name']}")
        print(f"    → {s['description'][:100]}...")
        print()
    
    plugins = find_plugins()
    print(f"\n🔌 PLUGINS ({len(plugins)} found)")
    print("-" * 40)
    for p in plugins:
        print(f"  {p['name']}: {p['description'][:80]}")
    
    mcps = find_mcps()
    print(f"\n🌐 MCP SERVERS ({len(mcps)} found)")
    print("-" * 40)
    for m in mcps:
        print(f"  {m['name']}: {m['url'][:60]}")
    
    print(f"\n{'=' * 60}")
    print(f"TOTAL: {len(skills)} Skills, {len(plugins)} Plugins, {len(mcps)} MCPs")
    print(f"{'=' * 60}")


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--json":
        result = {
            "skills": find_skills(),
            "plugins": find_plugins(),
            "mcps": find_mcps(),
        }
        print(json.dumps(result, indent=2, ensure_ascii=False))
    else:
        print_registry()
