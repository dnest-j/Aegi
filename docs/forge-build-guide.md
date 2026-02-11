# FORGE Build Guide: From Research to Implementation

> **Purpose**: Single document synthesizing all research, specs, code, and decisions from this project. Hand this to Cursor with the AutoForge fork and start building.
>
> **Date**: February 11, 2026  
> **Status**: Ready to build

---

## 1. What FORGE Is (30-Second Version)

FORGE is a **governance and observability layer** grafted onto **AutoForge** (Leon van Zyl's autonomous coding platform). AutoForge already handles the hard part — spawning Claude agents that build apps autonomously across sessions. What it lacks is the ability to *watch what agents do*, *enforce safety boundaries*, and *persist events* for learning.

FORGE adds three things AutoForge doesn't have:
1. **Persistent event streams** (JSONL files that survive restarts, vs ephemeral WebSocket messages)
2. **Tiered governance** (risk tiers: safe/elevated/critical, vs binary allow/block)
3. **Intent drift detection** (agents stay within approved scope, vs no scope enforcement)

The long-term vision: FORGE becomes the platform that orchestrates Design OS + agent workflows + visual validation into a unified "spec-to-shipped-code" pipeline. But **Phase 1 is the surveillance layer on AutoForge**.

---

## 2. Foundation: AutoForge Architecture

**Repo**: https://github.com/AutoForgeAI/autoforge  
**License**: AGPL-3.0 (modifications must stay AGPL if distributed)  
**Stack**: Python 3.11+ (FastAPI backend), React 18 + TypeScript (UI), SQLite (feature tracking), WebSocket (real-time)

### How AutoForge Works

```
User writes app spec → Initializer Agent reads spec, creates features in SQLite
                      → Coding Agent picks features one by one, implements, marks passing
                      → Sessions auto-continue (3s delay between), progress persists via DB + git
```

**Two-Agent Pattern**:
- `Initializer Agent` — reads spec, generates feature test cases into `features.db`
- `Coding Agent` — picks next pending feature, implements it, marks passing

**Key Files**:
| File | Purpose |
|------|---------|
| `agent.py` | Agent session logic |
| `client.py` | Claude SDK client config |
| `security.py` | Bash command allowlist (binary allow/block) |
| `parallel_orchestrator.py` | Multi-agent coordination |
| `server/main.py` | FastAPI REST API |
| `server/websocket.py` | WebSocket handler — **FORGE taps this** |
| `server/services/` | Business logic |
| `server/routers/` | API route handlers — **FORGE adds a router here** |
| `mcp_server/feature_mcp.py` | MCP tools for feature management |
| `api/database.py` | SQLAlchemy models (Feature table) |
| `ui/src/` | React frontend |

**Existing Observability** (what FORGE enhances):
- `OrchestratorTracker` — regex parses stdout for agent spawn/complete events
- `AgentTracker` — assigns mascot names, tracks states (spawning/coding/testing/complete)
- WebSocket broadcasts per-project (`/ws/projects/{project_name}`)
- Message types: `progress`, `agent_status`, `log`, `feature_update`

**What's Missing** (what FORGE provides):
- Events vanish on disconnect (no persistence)
- `security.py` is binary allow/block (no risk tiers)
- No concept of intent locking or drift detection
- No skill activation tracking
- No session archival

---

## 3. What's Already Built

Four output packages exist from prior sessions. All are in `/mnt/user-data/outputs/`:

### 3a. `forge-surveillance/` — Claude Code Hooks System
Shell-based hooks for Claude Code's native hook system. These work standalone (no AutoForge needed).

| File | Purpose |
|------|---------|
| `SKILL.md` | Meta-orchestrator skill definition |
| `hooks/pre-tool-gate.sh` | Risk-tier enforcement before tool execution |
| `hooks/post-tool-log.sh` | Log tool results after execution |
| `hooks/emit-orchestrator-event.sh` | Emit routing/planning events |
| `hooks/log-routing-decision.sh` | Log which agent/skill was selected and why |
| `hooks/track-skill-activation.sh` | Log skill invocations |
| `hooks/track-fork.sh` | Track agent fork lifecycle |
| `hooks/session-end.sh` | Archive session data |
| `hooks/set-risk-tier.sh` | Change active risk tier |
| `scripts/install-hooks.sh` | Installer for Claude Code integration |
| `scripts/surveillance-bridge.js` | Node.js bridge: reads JSONL → emits to dashboard |
| `scripts/dashboard-inject.js` | Injects governance panel into web UI |

### 3b. `meta-orchestrator-2.1/` — Enhanced Meta-Orchestrator Skill
English translation of German meta-orchestrator with Claude Code 2.1 governance features.

| File | Purpose |
|------|---------|
| `SKILL.md` | Full orchestrator skill with routing logic |
| `SETUP.md` | Installation instructions |
| `hooks/check-intent-drift.sh` | Detect when agent deviates from locked intent |
| `hooks/emit-finding.sh` | Emit diagnostic findings |
| `hooks/log-changes.sh` | Track file modifications |
| `hooks/validate-risk-tier.sh` | Enforce tier-appropriate permissions |
| `scripts/discover_resources.py` | Auto-discover available skills/tools |
| `references/routing-patterns.md` | Decision patterns for skill routing |
| `references/agent-teams-guide.md` | Multi-agent coordination patterns |

### 3c. `autoforge-forge-integration/` — **THE MAIN BUILD TARGET**
Production-ready code to integrate FORGE into AutoForge. This is what you build first.

| File | Purpose |
|------|---------|
| `INTEGRATION_GUIDE.md` | Step-by-step installation into AutoForge fork |
| `server/routers/forge_router.py` | FastAPI router: `/api/forge/*` endpoints |
| `server/services/forge_bridge.py` | Event bridge: stdout → JSONL persistence |
| `ui/src/components/ForgeGovernancePanel.tsx` | React governance panel |
| `hooks/` | Claude Code hooks (from forge-surveillance) |

---

## 4. Build Order

### Phase 1: Fork and Integrate (Day 1-2)

**Step 1**: Fork AutoForge
```bash
git clone https://github.com/AutoForgeAI/autoforge.git
cd autoforge
git checkout -b forge-integration
```

**Step 2**: Copy FORGE files into the fork
```
autoforge/
├── server/
│   ├── routers/
│   │   └── forge_router.py      ← NEW (from autoforge-forge-integration)
│   └── services/
│       └── forge_bridge.py      ← NEW (from autoforge-forge-integration)
├── ui/src/components/
│   └── ForgeGovernancePanel.tsx  ← NEW (from autoforge-forge-integration)
```

**Step 3**: Wire it up (minimal changes to existing files)

In `server/routers/__init__.py`:
```python
from .forge_router import router as forge_router
```

In `server/main.py`:
```python
app.include_router(forge_router)
```

In `server/websocket.py` (after OrchestratorTracker creation):
```python
from server.services.forge_bridge import ForgeBridge

forge_bridge = ForgeBridge(project_name=project_name)

# Wrap the existing on_output callback
_original_on_output = on_output
async def on_output_with_forge(line: str):
    await _original_on_output(line)
    await forge_bridge.process_line(line)

# Use wrapped callback for subprocess
```

In React UI layout (wherever the main content renders):
```tsx
import { ForgeGovernancePanel } from './components/ForgeGovernancePanel';
// Add <ForgeGovernancePanel /> to your layout
```

**Step 4**: Test
```bash
# Start AutoForge
./start_ui.sh

# Test FORGE endpoints
curl http://localhost:8888/api/forge/state
curl http://localhost:8888/api/forge/summary
curl -N http://localhost:8888/api/forge/events/stream  # SSE stream
curl -X POST http://localhost:8888/api/forge/risk-tier -d '{"tier":"elevated"}'
```

### Phase 2: Risk Tier Enforcement (Day 3-4)

Replace AutoForge's binary `security.py` with tiered governance.

**Current** (`security.py`):
```python
ALLOWED_COMMANDS = {"ls", "cat", "head", "tail", "npm", "node", "git", ...}
# Binary: allowed or blocked
```

**FORGE replacement** (in `forge_router.py` / `forge_bridge.py`):
```
SAFE tier:      read-only commands (ls, cat, grep, git log)
ELEVATED tier:  file modifications, npm install, git commit
CRITICAL tier:  database migrations, env changes, deploy commands
```

The `forge_router.py` already has the `POST /api/forge/risk-tier` endpoint. What needs building:
1. Modify `security.py` to read current risk tier from `.forge/state.json`
2. Map commands to risk levels
3. Block commands above current tier (instead of binary allow/block)

### Phase 3: INTENT.lock and Drift Detection (Day 5-7)

This is the FORGE v0.2 governance layer. Implementation:

1. After spec approval, hash the spec content → write `INTENT.lock`
2. Before each agent action, compare current spec hash to locked hash
3. If drift detected (>10% content change), escalate instead of continuing

**Key files to create**:
```
autoforge/
├── governance/
│   ├── intent.py          # INTENT.lock creation and validation
│   ├── drift_detector.py  # Embedding-based similarity checking
│   ├── risk_tiers.py      # Tier definitions and command mapping
│   └── escalation.py      # Structured escalation when gates fail
```

### Phase 4: Governance UI Panel (Day 8-10)

The `ForgeGovernancePanel.tsx` component is already built. Enhancements:
- Wire real-time SSE to live event feed
- Add risk tier toggle (clickable badge)
- Add governance tab filtering (blocks, drift, tier changes)
- Add fork lifecycle visualization

---

## 5. API Reference (forge_router.py)

All endpoints are prefixed with `/api/forge/`:

| Method | Path | Purpose |
|--------|------|---------|
| GET | `/events` | Last 200 events (all types) |
| GET | `/events/stream` | SSE stream of new events |
| GET | `/skills` | Skill activation log |
| GET | `/routing` | Routing decision log |
| GET | `/governance` | Governance events (blocks, drift, tiers) |
| GET | `/forks` | Fork lifecycle events |
| GET | `/state` | Current runtime state |
| GET | `/summary` | Session summary stats |
| POST | `/risk-tier` | Change active risk tier (body: `{"tier": "safe\|elevated\|critical"}`) |
| POST | `/emit` | Emit custom event (body: `{"type": "...", "data": {...}}`) |

**Event format** (JSONL):
```json
{
  "timestamp": "2026-02-11T04:30:00Z",
  "type": "fork_spawned",
  "session_id": "abc123",
  "data": {
    "agent_name": "Pixel",
    "feature_id": "feat-042",
    "risk_tier": "safe"
  }
}
```

---

## 6. Event Bridge Architecture (forge_bridge.py)

The bridge taps AutoForge's existing stdout stream — the same source `OrchestratorTracker` uses.

**Regex patterns it watches for**:
| Pattern | Maps to Event |
|---------|--------------|
| `Spawning initializer` | `session_started` |
| `Spawning coding agent` / `Spawning testing agent` | `fork_spawned` |
| `coding agent.*completed` / `testing agent.*completed` | `fork_completed` |
| `All features completed` | `session_ended` |
| `Max capacity` / `Waiting for slot` | `routing_decision` |
| `Blocked command` | `tool_blocked` |
| `Tool:.*\|.*Write\|.*Edit` | `file_modified` |
| `Tool:.*\|.*Bash` | `bash_executed` |

**Persistence**: Events write to `.forge/logs/` as JSONL files:
- `events.jsonl` — unified stream (all events)
- `skills.jsonl` — skill activations only
- `routing.jsonl` — routing decisions only
- `governance.jsonl` — blocks, drift, tier changes
- `forks.jsonl` — agent lifecycle events

---

## 7. Superpowers Integration Pattern

From analyzing [obra/superpowers](https://github.com/obra/superpowers) (49k stars):

**Key takeaway for FORGE**: Skills are markdown files loaded lazily via Claude Code's `Skill` tool, bootstrapped by a SessionStart hook that injects the `using-superpowers` skill into every session context.

**What to steal**:
1. **SessionStart hook injection** — Use `hooks/session-start.sh` to inject FORGE governance context at Claude Code session boot
2. **Lazy skill loading** — Don't stuff all governance rules into context upfront; load relevant policies on demand via Skill tool
3. **Description trap avoidance** — Skill descriptions should be trigger-only ("when to use"), never workflow summaries (Claude shortcuts the summary and skips the full skill body)
4. **Mandatory enforcement language** — Superpowers uses aggressive "you MUST use this skill" phrasing because polite suggestions get ignored

**FORGE session-start hook pattern**:
```bash
#!/usr/bin/env bash
# Inject FORGE governance context at session start
FORGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")/.." && pwd)"
RISK_TIER=$(cat "$FORGE_DIR/.forge/state.json" 2>/dev/null | jq -r '.risk_tier // "safe"')
cat <<EOF
{
  "hookSpecificOutput": {
    "hookEventName": "SessionStart",
    "additionalContext": "FORGE GOVERNANCE ACTIVE. Risk tier: ${RISK_TIER}. All file modifications are logged. Intent drift detection enabled."
  }
}
EOF
```

---

## 8. Key Design Decisions

These emerged from research across sessions:

| Decision | Rationale |
|----------|-----------|
| **AutoForge as foundation** (not Auto-Claude or Dan's framework) | Simplest Python architecture, MIT-friendlier patterns, existing FastAPI/React UI |
| **JSONL persistence** (not SQLite for events) | Append-only, no schema migrations, easy to tail/stream, survives crashes |
| **Additive integration** (no core AutoForge modifications) | New router + bridge service + React component. Existing code untouched. |
| **Risk tiers over binary security** | `security.py` is too coarse. SAFE/ELEVATED/CRITICAL enables graduated autonomy. |
| **INTENT.lock before execution** | Persistence without governance is dangerous. Agents optimizing the wrong thing harder is worse than agents that stop. |
| **SSE for event streaming** (not WebSocket) | AutoForge already uses WebSocket for its own events. SSE avoids protocol collision and is simpler for read-only streams. |

---

## 9. Project Knowledge Files (Specs)

These are in the Claude Project and contain the full specifications:

| File | Contents |
|------|----------|
| `forge-v0_1-specification.md` | Original FORGE spec: vision, architecture, workflows, slash commands, Python code, React dashboard, timeline |
| `forge-v0_2-specification.md` | Governance layer: INTENT.lock, RISK_POLICY.yaml, hard gates, drift detection, escalation |
| `forge-v0_3-chat-rag-specification.md` | Chat interface with RAG and artifacts |
| `FORGE_.02 Integration Analysis for Auto-Claude` | How v0.2 maps onto Auto-Claude's codebase (also applicable to AutoForge) |
| `ac-architecture-exploration.md` | Auto-Claude deep dive |
| `forge-merge-plan.md` | Strategy for merging all frameworks |

---

## 10. What To Give Cursor

When you open Cursor on the AutoForge fork:

**CLAUDE.md** (put in repo root):
```markdown
# FORGE Integration

This is a fork of AutoForge with FORGE governance and observability.

## Architecture
- FORGE adds `/api/forge/*` endpoints via `server/routers/forge_router.py`
- Event bridge in `server/services/forge_bridge.py` taps stdout → JSONL
- React panel in `ui/src/components/ForgeGovernancePanel.tsx`
- Governance rules in `governance/` directory

## Build Priority
1. Integration: Wire forge_router and forge_bridge into existing AutoForge
2. Risk tiers: Replace binary security.py with tiered governance
3. Intent lock: Add INTENT.lock creation after spec approval
4. Drift detection: Compare spec hash before each agent action

## Principles
- Additive only: never modify AutoForge core files
- JSONL for events: append-only, no migrations
- SSE for streaming: separate from AutoForge's WebSocket
- Persistence without governance is dangerous
```

**Context files to include**:
1. This build guide (`FORGE-BUILD-GUIDE.md`)
2. The three integration files (router, bridge, panel)
3. `INTEGRATION_GUIDE.md` from the outputs
4. `forge-v0_2-specification.md` from project knowledge

That gives Cursor everything it needs to start building without re-deriving any of the architecture decisions.

---

## 11. Success Criteria

You'll know Phase 1 is working when:
- AutoForge starts normally with FORGE integrated
- `/api/forge/state` returns current risk tier
- `/api/forge/events/stream` shows live events as agents work
- `.forge/logs/events.jsonl` persists after AutoForge restart
- `ForgeGovernancePanel` renders in the UI with real-time feed
- Changing risk tier via POST actually affects which commands are allowed

Phase 2 (governance) is working when:
- Spec approval creates `INTENT.lock`
- Agent modifying spec triggers drift detection
- Escalation file created when drift exceeds threshold
- Risk tier blocks dangerous commands at SAFE level
- Event log shows full audit trail of governance decisions
