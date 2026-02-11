# FORGE → AutoForge Integration Guide

## What This Does

Adds a persistent governance and observability layer to AutoForge:

- **Risk-tiered command blocking** (safe/elevated/critical) on top of AutoForge's binary allowlist
- **Intent drift detection** — alerts when agents modify files outside approved scope
- **Skill activation tracking** — see which Claude Code skills actually fired
- **Durable event persistence** — events survive restarts (JSONL, not just WebSocket)
- **Routing decision visibility** — see what the orchestrator chose and why
- **Fork lifecycle tracking** — when agents spawn and complete
- **Session archival** — historical view across builds

All rendered in a React panel that fits AutoForge's existing neobrutalism UI.

## Architecture

```
AutoForge's existing pipeline:
  Claude Code → stdout → regex parsing → WebSocket → React UI
                                   ↑
FORGE bridge taps here:            │
  stdout → ForgeBridge.process_line() → .forge/logs/*.jsonl
                                              ↓
                              FastAPI /api/forge/* ← SSE → React ForgePanel
```

AutoForge's existing observability is **additive** — we don't replace 
OrchestratorTracker or AgentTracker. We tap the same stdout stream and 
persist events they don't capture.

## Files to Add (4 files)

```
autoforge/
├── server/
│   ├── routers/
│   │   └── forge_router.py          ← NEW: /api/forge/* endpoints
│   └── services/
│       └── forge_bridge.py          ← NEW: stdout → JSONL bridge
└── ui/
    └── src/
        └── components/
            └── ForgeGovernancePanel.tsx  ← NEW: React panel
```

## Files to Modify (3 files, minimal diffs)

### 1. `server/routers/__init__.py`

Add the import:

```python
# existing imports...
from .forge_router import router as forge_router
```

### 2. `server/main.py`

Add the router include (after the other `app.include_router` calls):

```python
app.include_router(forge_router)
```

### 3. `server/websocket.py`

This is the most important change. In the `project_websocket()` function,
wire the ForgeBridge into the existing callback chain.

Find this section (around line 790):

```python
    agent_manager = get_manager(project_name, project_dir, ROOT_DIR)
    agent_tracker = AgentTracker()
    orchestrator_tracker = OrchestratorTracker()
```

Add after it:

```python
    # FORGE: Persistent event bridge
    from .services.forge_bridge import ForgeBridge
    forge_bridge = ForgeBridge(project_dir)
```

Then find the `on_output` callback definition and wrap it:

```python
    # ORIGINAL on_output stays exactly the same
    async def on_output(line: str):
        # ... existing code ...

    # FORGE: Add bridge processing after the original callback
    _original_on_output = on_output
    
    async def on_output(line: str):
        await _original_on_output(line)
        await forge_bridge.process_line(line)
```

And in the `on_status_change` callback, add session end tracking:

```python
    async def on_status_change(status: str):
        try:
            await websocket.send_json({
                "type": "agent_status",
                "status": status,
            })
            if status in ("stopped", "crashed"):
                await agent_tracker.reset()
                await orchestrator_tracker.reset()
                forge_bridge.on_session_end()  # ← ADD THIS LINE
        except Exception:
            pass
```

### 4. React UI Integration

In whichever layout component renders the project view (likely `App.tsx` 
or a project detail page), import and render the panel:

```tsx
import { ForgeGovernancePanel } from './components/ForgeGovernancePanel'

// In your JSX, add it as a sidebar section or tab:
<ForgeGovernancePanel />
```

The panel is self-contained — it fetches from `/api/forge/*` and connects
its own SSE stream. It uses Tailwind classes compatible with AutoForge's
existing dark theme.

## Adding Claude Code Hooks (Optional, for full governance)

The ForgeBridge captures events from AutoForge's stdout parsing. For
**full governance** (risk tier enforcement, intent drift from Claude Code
hooks), also install the .forge/hooks/ from the forge-surveillance skill:

```bash
# From within your AutoForge project directory
mkdir -p .forge/hooks .forge/logs .forge/state

# Copy hooks from forge-surveillance
cp /path/to/forge-surveillance/hooks/*.sh .forge/hooks/
chmod +x .forge/hooks/*.sh

# Install into Claude Code's global hooks
.forge/scripts/install-hooks.sh
```

This gives you the pre-tool-gate (risk tier enforcement) and
post-tool-log (intent drift detection) on top of AutoForge's
existing security.py allowlist.

## How It Fits AutoForge's Existing Systems

| AutoForge Has | FORGE Adds |
|---------------|-----------|
| `security.py` allowlist (binary: allow/block) | Risk-tiered blocking (safe/elevated/critical) |
| `OrchestratorTracker` (regex → WebSocket) | JSONL persistence + routing decision logging |
| `AgentTracker` (mascot names, states) | Skill activation tracking + fork lifecycle |
| WebSocket ephemeral events | Durable event streams surviving restarts |
| Kanban board (features.db) | Governance feed (blocks, drift, tier changes) |
| N8N webhook (progress only) | Full event stream SSE (all event types) |

## Testing

After applying the changes:

```bash
# Start AutoForge
autoforge

# Create or continue a project
# The .forge/ directory will auto-create in the project dir

# Check the FORGE endpoints
curl http://localhost:8888/api/forge/state
curl http://localhost:8888/api/forge/summary
curl http://localhost:8888/api/forge/events?limit=10

# Watch the SSE stream
curl -N http://localhost:8888/api/forge/events/stream

# Change risk tier
curl -X POST http://localhost:8888/api/forge/risk-tier \
  -H 'Content-Type: application/json' \
  -d '{"tier": "elevated"}'
```

## License Note

AutoForge is AGPL-3.0. Any modifications you distribute must also be
AGPL-3.0. The FORGE integration files are intended for personal use
within your fork. If you publish a fork with these changes, the AGPL
license applies.
