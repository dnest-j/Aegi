"""
FORGE Event Bridge Service
===========================
Bridges AutoForge's in-memory OrchestratorTracker events into 
FORGE's persistent JSONL event streams.

This solves the core problem: AutoForge's observability is ephemeral
(events exist only as WebSocket messages). This service subscribes
to those messages and persists them to .forge/logs/ so they survive
restarts, can be queried historically, and feed the governance layer.

INSTALLATION:
    1. Copy to autoforge/server/services/forge_bridge.py
    2. In server/websocket.py, add the bridge callback after the
       orchestrator_tracker is created:
       
       from .services.forge_bridge import ForgeBridge
       forge_bridge = ForgeBridge(project_dir)
       
       # After the on_output callback, add:
       async def on_output_with_forge(line: str):
           await on_output(line)
           await forge_bridge.process_line(line)
       
       agent_manager.add_output_callback(on_output_with_forge)
"""

import json
import logging
import re
from datetime import datetime, timezone
from pathlib import Path
from typing import Optional

logger = logging.getLogger(__name__)


class ForgeBridge:
    """
    Bridges AutoForge stdout events into FORGE JSONL persistence.
    
    Subscribes to the same stdout stream as OrchestratorTracker,
    but instead of emitting ephemeral WebSocket messages, writes
    durable events to .forge/logs/.
    
    Also adds event types that AutoForge doesn't track:
    - Security hook blocks (from security.py)
    - File modification tracking
    - Risk tier context
    """

    # Patterns that match AutoForge's orchestrator output
    PATTERNS = {
        "init_start": re.compile(r"Running initializer agent"),
        "init_complete": re.compile(r"INITIALIZATION COMPLETE"),
        "feature_start": re.compile(r"Starting feature \d+/\d+: #(\d+) - (.+)"),
        "coding_spawn": re.compile(r"Started coding agent for features? #(\d+)"),
        "testing_spawn": re.compile(r"Started testing agent for feature #(\d+)"),
        "coding_complete": re.compile(r"Features? #(\d+)(?:,\s*#\d+)* (completed|failed)"),
        "testing_complete": re.compile(r"Feature #(\d+) testing (completed|failed)"),
        "all_complete": re.compile(r"All features complete"),
        "capacity": re.compile(r"\[DEBUG\] Spawning loop: (\d+) ready, (\d+) slots"),
        "blocked": re.compile(r"(\d+) blocked by dependencies"),
        # Security.py blocks
        "security_block": re.compile(r"Command blocked by security hook|not in the allowlist"),
        # Tool usage from Claude
        "tool_use": re.compile(r"\[Tool:\s*(\w+)\]"),
    }

    def __init__(self, project_dir: Path):
        self.project_dir = project_dir
        self.logs_dir = project_dir / ".forge" / "logs"
        self.state_dir = project_dir / ".forge" / "state"
        self.logs_dir.mkdir(parents=True, exist_ok=True)
        self.state_dir.mkdir(parents=True, exist_ok=True)

        # Initialize state if not exists
        state_file = self.state_dir / "runtime.json"
        if not state_file.exists():
            state_file.write_text(json.dumps({
                "risk_tier": "safe",
                "active_skills": [],
                "fork_count": 0,
                "active_agents": [],
            }))

        self._session_id = f"autoforge-{datetime.now().strftime('%Y%m%d-%H%M')}"

    def _emit(self, event_type: str, data: dict):
        """Write a structured event to JSONL logs."""
        timestamp = datetime.now(timezone.utc).isoformat()
        
        # Read current risk tier
        risk_tier = "safe"
        state_file = self.state_dir / "runtime.json"
        try:
            if state_file.exists():
                state = json.loads(state_file.read_text())
                risk_tier = state.get("risk_tier", "safe")
        except Exception:
            pass

        event = {
            "timestamp": timestamp,
            "type": event_type,
            "session_id": self._session_id,
            "risk_tier": risk_tier,
            "data": data,
        }
        event_json = json.dumps(event)

        # Unified stream
        with open(self.logs_dir / "events.jsonl", "a") as f:
            f.write(event_json + "\n")

        # Type-specific streams
        if event_type.startswith("skill_"):
            target = "skills.jsonl"
        elif event_type.startswith("routing_"):
            target = "routing.jsonl"
        elif event_type.startswith(("tool_", "intent_", "risk_", "gate_")):
            target = "governance.jsonl"
        elif event_type.startswith("fork_"):
            target = "forks.jsonl"
        elif event_type.startswith("session_"):
            target = "sessions.jsonl"
        elif event_type.startswith(("bash_", "file_")):
            target = "tools.jsonl"
        else:
            target = None

        if target:
            with open(self.logs_dir / target, "a") as f:
                f.write(event_json + "\n")

    def _update_state(self, updates: dict):
        """Merge updates into runtime state."""
        state_file = self.state_dir / "runtime.json"
        try:
            state = json.loads(state_file.read_text()) if state_file.exists() else {}
        except Exception:
            state = {}
        state.update(updates)
        state_file.write_text(json.dumps(state, indent=2))

    async def process_line(self, line: str):
        """
        Process an AutoForge stdout line and emit FORGE events.
        
        Call this from the WebSocket on_output callback to bridge
        AutoForge's ephemeral events into durable JSONL.
        """
        try:
            self._process_line_sync(line)
        except Exception as e:
            logger.warning(f"ForgeBridge error processing line: {e}")

    def _process_line_sync(self, line: str):
        """Synchronous line processing."""

        # ── Initialization events ────────────────────────────
        if self.PATTERNS["init_start"].search(line):
            self._emit("session_started", {
                "phase": "initialization",
                "message": "Running initializer agent",
            })
            self._update_state({"phase": "initializing"})
            return

        if self.PATTERNS["init_complete"].search(line):
            self._emit("routing_decision", {
                "phase": "initialization_complete",
                "message": "Features generated, entering coding phase",
            })
            self._update_state({"phase": "coding"})
            return

        # ── Agent spawn events ───────────────────────────────
        m = self.PATTERNS["coding_spawn"].search(line)
        if m:
            feature_id = int(m.group(1))
            self._emit("fork_spawned", {
                "skill": "coding-agent",
                "feature_id": feature_id,
                "agent_type": "coding",
            })
            return

        m = self.PATTERNS["testing_spawn"].search(line)
        if m:
            feature_id = int(m.group(1))
            self._emit("fork_spawned", {
                "skill": "testing-agent",
                "feature_id": feature_id,
                "agent_type": "testing",
            })
            return

        # ── Agent completion events ──────────────────────────
        m = self.PATTERNS["coding_complete"].search(line)
        if m and "testing" not in line.lower():
            feature_id = int(m.group(1))
            status = m.group(2)
            self._emit("fork_completed", {
                "skill": "coding-agent",
                "feature_id": feature_id,
                "status": status,
            })
            return

        m = self.PATTERNS["testing_complete"].search(line)
        if m:
            feature_id = int(m.group(1))
            status = m.group(2)
            self._emit("fork_completed", {
                "skill": "testing-agent",
                "feature_id": feature_id,
                "status": status,
            })
            return

        # ── Capacity/scheduling events ───────────────────────
        m = self.PATTERNS["capacity"].search(line)
        if m:
            ready = int(m.group(1))
            slots = int(m.group(2))
            self._emit("routing_decision", {
                "pattern": "parallel_orchestrator",
                "ready_features": ready,
                "available_slots": slots,
            })
            return

        m = self.PATTERNS["blocked"].search(line)
        if m:
            blocked_count = int(m.group(1))
            self._emit("routing_decision", {
                "pattern": "dependency_block",
                "blocked_count": blocked_count,
            })
            return

        # ── All complete ─────────────────────────────────────
        if self.PATTERNS["all_complete"].search(line):
            self._emit("session_ended", {
                "message": "All features complete",
                "status": "success",
            })
            self._update_state({"phase": "complete"})
            return

        # ── Security blocks ──────────────────────────────────
        if self.PATTERNS["security_block"].search(line):
            self._emit("tool_blocked", {
                "reason": "security_allowlist",
                "line": line[:200],
            })
            return

        # ── Tool usage tracking ──────────────────────────────
        m = self.PATTERNS["tool_use"].search(line)
        if m:
            tool_name = m.group(1)
            event_type = {
                "Read": "tool_allowed",
                "Write": "file_modified",
                "Edit": "file_modified",
                "NotebookEdit": "file_modified",
                "Bash": "bash_executed",
                "Glob": "tool_allowed",
                "Grep": "tool_allowed",
            }.get(tool_name, "tool_allowed")

            self._emit(event_type, {"tool": tool_name})

    def on_session_end(self):
        """Call when the agent session ends (from status callback)."""
        # Read and summarize
        events = []
        events_file = self.logs_dir / "events.jsonl"
        if events_file.exists():
            for line in events_file.read_text().strip().split("\n"):
                try:
                    e = json.loads(line.strip())
                    if e.get("session_id") == self._session_id:
                        events.append(e)
                except Exception:
                    pass

        counts: dict[str, int] = {}
        for e in events:
            t = e.get("type", "unknown")
            counts[t] = counts.get(t, 0) + 1

        self._emit("session_ended", {
            "total_events": len(events),
            "event_counts": counts,
        })
