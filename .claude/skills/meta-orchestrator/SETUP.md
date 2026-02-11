# Meta-Orchestrator (2.1) — Setup Guide

## What is the Meta-Orchestrator?

An intelligent dispatcher that automatically decides which skills, MCPs, sub-agents, or Agent Teams should be activated for a task. Enhanced for Claude Code 2.1 with runtime-enforced governance via skill-scoped hooks, true process isolation via `context: fork`, and inter-agent signaling via hook emission.

## Requirements

- Claude Code 2.1+ (for skill-scoped hooks and context: fork)
- Python 3.8+ (for discovery script and hook JSON parsing)
- Optional: `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1` for Agent Teams

## Installation

### Claude.ai (Browser/App)
1. Download the skill folder as a ZIP
2. Go to Settings → Capabilities
3. Click "Upload Skill" and select the ZIP
4. Note: `context: fork` and hooks only work in Claude Code — Claude.ai uses sequential mode

### Claude Code
```bash
# Copy to personal skills directory
cp -r meta-orchestrator ~/.claude/skills/

# Or to project directory
cp -r meta-orchestrator .claude/skills/

# Copy hooks to your project's .forge directory
mkdir -p .forge/hooks .forge/logs
cp meta-orchestrator/hooks/*.sh .forge/hooks/
chmod +x .forge/hooks/*.sh

# For Agent Teams (optional, recommended):
# Add to settings.json:
# { "env": { "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1" } }
```

## Included Files

```
meta-orchestrator/
├── SKILL.md                              # Main skill definition (2.1 enhanced)
├── SETUP.md                              # This file
├── demo-prompt.txt                       # Usage examples
├── hooks/                                # Runtime governance hooks
│   ├── validate-risk-tier.sh             # Pre-tool: block dangerous commands
│   ├── check-intent-drift.sh             # Post-tool: detect scope drift
│   ├── emit-finding.sh                   # Stop: worker → queen signaling
│   └── log-changes.sh                    # Post-tool: audit trail
├── references/
│   ├── routing-patterns.md               # Proven routing decisions
│   └── agent-teams-guide.md              # Agent Teams & Sub-Agents reference
└── scripts/
    └── discover_resources.py             # Automatic skill/plugin/MCP discovery
```

## Quick Start

After installation, present complex tasks:

```
"Build a lead-scoring feature end-to-end: DB schema, API, tests, security review."
```

The orchestrator will:
1. Analyze the task and classify complexity
2. Identify required skills and check for fork capability
3. Create an execution plan using the appropriate 2.1 pattern
4. Fork sub-agents with skill-scoped governance hooks
5. Observe progress via hook emissions
6. Synthesize results into an executive summary

## Hook Governance Tiers

| Tier | What hooks enforce | When to use |
|------|-------------------|-------------|
| **Safe** | Read-only operations, no system commands | Research, analysis, reviews |
| **Elevated** | File modifications allowed, system commands blocked | Feature implementation, refactoring |
| **Critical** | Everything logged, human gates required | DB migrations, auth changes, deploys |

Set the tier via environment variable before forking:
```bash
export FORGE_RISK_TIER=elevated
```

## Works Best With

- **Developer Skills**: architecture-prd, implementation, code-review-security, testing, refactoring-performance
- **Document Skills**: docx, pptx, xlsx, pdf
- **MCPs**: Supabase, n8n, Close CRM, Canva, Zapier
- **Agent Teams** (Claude Code): For parallel analysis and code reviews
- **FORGE Governance**: INTENT.lock, risk tiers, hard gates

## Discovery Script (optional)

```bash
# Show all installed skills, plugins, and MCPs:
python3 scripts/discover_resources.py

# As JSON output:
python3 scripts/discover_resources.py --json
```
