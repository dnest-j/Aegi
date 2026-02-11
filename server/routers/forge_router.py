"""
FORGE Governance Router
========================
Adds /api/forge/* endpoints to AutoForge's FastAPI server.
Reads .forge/logs/ JSONL event streams and exposes them as REST + SSE.

INSTALLATION:
    1. Copy this file to autoforge/server/routers/forge_router.py
    2. Add to server/routers/__init__.py:
         from .forge_router import router as forge_router
    3. Add to server/main.py (with the other router includes):
         app.include_router(forge_router)

ENDPOINTS:
    GET  /api/forge/events          → Last 200 events (all types)
    GET  /api/forge/events/stream   → SSE stream of new events
    GET  /api/forge/skills          → Skill activation log
    GET  /api/forge/routing         → Routing decision log
    GET  /api/forge/governance      → Governance events (blocks, drift, tiers)
    GET  /api/forge/forks           → Fork lifecycle events
    GET  /api/forge/state           → Current runtime state
    GET  /api/forge/summary         → Session summary stats
    POST /api/forge/risk-tier       → Change the active risk tier
    POST /api/forge/emit            → Emit a custom event (for UI triggers)
"""

import asyncio
import json
import logging
import os
from datetime import datetime, timezone
from pathlib import Path
from typing import AsyncGenerator, Optional

from fastapi import APIRouter, Query, Request
from fastapi.responses import StreamingResponse
from pydantic import BaseModel

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/api/forge", tags=["forge"])


# ── Configuration ────────────────────────────────────────────────────────────

def _get_forge_logs_dir(project_dir: Optional[Path] = None) -> Path:
    """
    Locate the .forge/logs/ directory.
    
    Search order:
      1. Project-specific: <project_dir>/.forge/logs/
      2. Symlink: ~/.claude/forge-logs/
      3. Fallback: ~/.forge/logs/
    """
    if project_dir:
        candidate = project_dir / ".forge" / "logs"
        if candidate.exists():
            return candidate

    symlink = Path.home() / ".claude" / "forge-logs"
    if symlink.exists():
        return symlink

    fallback = Path.home() / ".forge" / "logs"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


def _get_forge_state_dir(project_dir: Optional[Path] = None) -> Path:
    """Locate the .forge/state/ directory."""
    if project_dir:
        candidate = project_dir / ".forge" / "state"
        if candidate.exists():
            return candidate
    fallback = Path.home() / ".forge" / "state"
    fallback.mkdir(parents=True, exist_ok=True)
    return fallback


# ── JSONL Reader ─────────────────────────────────────────────────────────────

def read_jsonl(logs_dir: Path, filename: str, limit: int = 200) -> list[dict]:
    """Read last N lines from a JSONL file."""
    filepath = logs_dir / filename
    if not filepath.exists():
        return []

    try:
        lines = filepath.read_text().strip().split("\n")
        events = []
        for line in lines[-limit:]:
            line = line.strip()
            if not line:
                continue
            try:
                events.append(json.loads(line))
            except json.JSONDecodeError:
                pass
        return events
    except Exception as e:
        logger.warning(f"Failed to read {filepath}: {e}")
        return []


def read_state(state_dir: Path) -> dict:
    """Read current runtime state."""
    state_file = state_dir / "runtime.json"
    try:
        if state_file.exists():
            return json.loads(state_file.read_text())
    except Exception:
        pass
    return {"risk_tier": "safe", "active_skills": [], "fork_count": 0}


def write_state(state_dir: Path, state: dict):
    """Write runtime state."""
    state_file = state_dir / "runtime.json"
    state_file.write_text(json.dumps(state, indent=2))


def emit_event(logs_dir: Path, event_type: str, data: dict, 
               session_id: str = "default", risk_tier: str = "safe"):
    """Write a structured event to the JSONL logs."""
    logs_dir.mkdir(parents=True, exist_ok=True)

    timestamp = datetime.now(timezone.utc).isoformat()
    event = {
        "timestamp": timestamp,
        "type": event_type,
        "session_id": session_id,
        "risk_tier": risk_tier,
        "data": data,
    }
    event_json = json.dumps(event)

    # Write to unified stream
    with open(logs_dir / "events.jsonl", "a") as f:
        f.write(event_json + "\n")

    # Write to type-specific stream
    type_map = {
        "skill_": "skills.jsonl",
        "routing_": "routing.jsonl",
        "tool_": "governance.jsonl",
        "intent_": "governance.jsonl",
        "risk_": "governance.jsonl",
        "gate_": "governance.jsonl",
        "fork_": "forks.jsonl",
        "session_": "sessions.jsonl",
        "bash_": "tools.jsonl",
        "file_": "tools.jsonl",
    }
    for prefix, target_file in type_map.items():
        if event_type.startswith(prefix):
            with open(logs_dir / target_file, "a") as f:
                f.write(event_json + "\n")
            break

    return event


# ── Pydantic Models ──────────────────────────────────────────────────────────

class RiskTierUpdate(BaseModel):
    tier: str  # "safe" | "elevated" | "critical"

class EmitEventRequest(BaseModel):
    event_type: str
    data: dict = {}


# ── REST Endpoints ───────────────────────────────────────────────────────────

@router.get("/events")
async def get_events(limit: int = Query(200, ge=1, le=10000)):
    """Get recent events from all streams."""
    logs_dir = _get_forge_logs_dir()
    return read_jsonl(logs_dir, "events.jsonl", limit)


@router.get("/skills")
async def get_skills(limit: int = Query(200, ge=1, le=1000)):
    """Get skill activation events."""
    logs_dir = _get_forge_logs_dir()
    return read_jsonl(logs_dir, "skills.jsonl", limit)


@router.get("/routing")
async def get_routing(limit: int = Query(200, ge=1, le=1000)):
    """Get routing decision events."""
    logs_dir = _get_forge_logs_dir()
    return read_jsonl(logs_dir, "routing.jsonl", limit)


@router.get("/governance")
async def get_governance(limit: int = Query(200, ge=1, le=1000)):
    """Get governance events (blocks, drift, tier changes)."""
    logs_dir = _get_forge_logs_dir()
    return read_jsonl(logs_dir, "governance.jsonl", limit)


@router.get("/forks")
async def get_forks(limit: int = Query(200, ge=1, le=1000)):
    """Get fork lifecycle events."""
    logs_dir = _get_forge_logs_dir()
    return read_jsonl(logs_dir, "forks.jsonl", limit)


@router.get("/state")
async def get_state():
    """Get current runtime state."""
    state_dir = _get_forge_state_dir()
    return read_state(state_dir)


@router.get("/summary")
async def get_summary():
    """Get session summary statistics."""
    logs_dir = _get_forge_logs_dir()
    state_dir = _get_forge_state_dir()

    events = read_jsonl(logs_dir, "events.jsonl", 10000)
    
    # Count by type
    counts: dict[str, int] = {}
    for e in events:
        t = e.get("type", "unknown")
        counts[t] = counts.get(t, 0) + 1

    skills = read_jsonl(logs_dir, "skills.jsonl", 1000)
    unique_skills = list({
        s.get("data", {}).get("skill", "")
        for s in skills if s.get("data", {}).get("skill")
    })

    governance = read_jsonl(logs_dir, "governance.jsonl", 1000)
    blocks = sum(1 for g in governance if g.get("type") == "tool_blocked")
    drifts = sum(1 for g in governance if g.get("type") == "intent_drift")

    return {
        "total_events": len(events),
        "event_counts": counts,
        "unique_skills_activated": unique_skills,
        "tools_blocked": blocks,
        "intent_drift_warnings": drifts,
        "state": read_state(state_dir),
    }


@router.post("/risk-tier")
async def set_risk_tier(update: RiskTierUpdate):
    """Change the active risk tier."""
    if update.tier not in ("safe", "elevated", "critical"):
        return {"error": f"Invalid tier: {update.tier}"}

    state_dir = _get_forge_state_dir()
    logs_dir = _get_forge_logs_dir()

    state = read_state(state_dir)
    old_tier = state.get("risk_tier", "safe")
    state["risk_tier"] = update.tier
    write_state(state_dir, state)

    # Emit the change event
    emit_event(
        logs_dir,
        "risk_tier_changed",
        {"from": old_tier, "to": update.tier},
        risk_tier=update.tier,
    )

    return {"previous": old_tier, "current": update.tier}


@router.post("/emit")
async def emit_custom_event(req: EmitEventRequest):
    """Emit a custom event from the UI or external tooling."""
    logs_dir = _get_forge_logs_dir()
    state_dir = _get_forge_state_dir()
    state = read_state(state_dir)

    event = emit_event(
        logs_dir,
        req.event_type,
        req.data,
        risk_tier=state.get("risk_tier", "safe"),
    )
    return event


# ── SSE Stream ───────────────────────────────────────────────────────────────

@router.get("/events/stream")
async def stream_events():
    """Server-Sent Events stream of new FORGE events."""

    async def event_generator() -> AsyncGenerator[str, None]:
        logs_dir = _get_forge_logs_dir()
        events_file = logs_dir / "events.jsonl"

        # Start from end of file
        last_pos = 0
        if events_file.exists():
            last_pos = events_file.stat().st_size

        while True:
            try:
                if events_file.exists():
                    current_size = events_file.stat().st_size
                    if current_size > last_pos:
                        with open(events_file, "r") as f:
                            f.seek(last_pos)
                            new_data = f.read()
                            last_pos = f.tell()

                        for line in new_data.strip().split("\n"):
                            line = line.strip()
                            if line:
                                yield f"data: {line}\n\n"
                    elif current_size < last_pos:
                        # File was truncated (rotation)
                        last_pos = 0

                await asyncio.sleep(1)
            except asyncio.CancelledError:
                break
            except Exception as e:
                logger.warning(f"SSE stream error: {e}")
                await asyncio.sleep(5)

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
