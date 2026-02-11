# Aegi — Claude Code Context

## What This Is
Aegi is a fork of AutoForge (autonomous coding agent) with an added **FORGE governance and observability layer**.

## FORGE System
- **Event logging**: All agent actions → `.forge/logs/events.jsonl` (JSONL, append-only)
- **Risk tiers**: `safe` (read-only) → `elevated` (writes allowed) → `critical` (everything logged)
- **Runtime state**: `.forge/state/runtime.json` holds current tier and active skills
- **Hooks**: `.forge/hooks/` contains shell hooks wired into Claude Code's PreToolUse/PostToolUse/Stop
- **API**: `/api/forge/*` endpoints expose events, summaries, and SSE streaming

## Key Architecture
- Backend: FastAPI (`server/main.py`)
- Frontend: React + Tailwind (`ui/src/`)
- Security: `security.py` (allowlist + FORGE tier enforcement)
- Agent orchestration: `server/websocket.py` → `ForgeBridge` taps stdout
- Governance panel: `ui/src/components/ForgeGovernancePanel.tsx`

## Skills
- Meta-orchestrator: `.claude/skills/meta-orchestrator/SKILL.md`
- ALWAYS check the current risk tier before executing destructive operations
- Use `.forge/hooks/set-risk-tier.sh <tier>` to change tiers

## Risk Tier Rules
- **SAFE**: Read-only. No rm, mv, cp, chmod, git push, npm publish, docker run.
- **ELEVATED**: File writes allowed. System/destructive commands blocked.
- **CRITICAL**: Almost everything allowed. All actions logged.
