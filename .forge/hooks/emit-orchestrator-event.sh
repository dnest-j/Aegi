#!/bin/bash
# .forge/hooks/emit-orchestrator-event.sh
#
# Central event emitter for the FORGE observability system.
# All other hooks call this to write structured JSONL events.
#
# The surveillance dashboard reads these via the bridge (see server-patch).
# The meta-orchestrator reads these for decision logging.
#
# Usage:
#   .forge/hooks/emit-orchestrator-event.sh <event_type> <json_payload>
#
# Event types:
#   skill_activated    — A skill was invoked
#   skill_skipped      — Expected skill was NOT invoked (detection)
#   routing_decision   — Meta-orchestrator made a routing choice
#   tool_blocked       — Pre-tool gate blocked a command
#   tool_allowed       — Pre-tool gate allowed a command
#   file_modified      — A file was written/edited
#   bash_executed      — A bash command was run
#   intent_drift       — File modification outside approved scope
#   fork_spawned       — A sub-agent was forked via context: fork
#   fork_completed     — A forked sub-agent returned its summary
#   session_started    — New orchestration session began
#   session_ended      — Session completed with summary
#   risk_tier_changed  — Risk tier was escalated or de-escalated
#   gate_checkpoint    — Human approval gate reached

set -e

EVENT_TYPE="${1:-unknown}"
PAYLOAD="${2:-{}}"

FORGE_ROOT="${FORGE_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
LOG_DIR="$FORGE_ROOT/logs"
mkdir -p "$LOG_DIR"

TIMESTAMP=$(date -u +"%Y-%m-%dT%H:%M:%S.%3NZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%SZ")

# Build the event
EVENT=$(python3 -c "
import json, sys, os

event = {
    'timestamp': '$TIMESTAMP',
    'type': '$EVENT_TYPE',
    'session_id': os.environ.get('FORGE_SESSION_ID', 'default'),
    'risk_tier': os.environ.get('FORGE_RISK_TIER', 'safe'),
}

# Merge payload
try:
    payload = json.loads('''$PAYLOAD''')
    event['data'] = payload
except:
    event['data'] = {'raw': '''$PAYLOAD'''}

print(json.dumps(event))
" 2>/dev/null)

if [ -z "$EVENT" ]; then
  # Fallback if Python fails
  EVENT="{\"timestamp\":\"$TIMESTAMP\",\"type\":\"$EVENT_TYPE\",\"data\":{\"raw\":\"$PAYLOAD\"}}"
fi

# Write to the unified event stream
echo "$EVENT" >> "$LOG_DIR/events.jsonl"

# Also write to type-specific streams for efficient querying
case "$EVENT_TYPE" in
  skill_*)
    echo "$EVENT" >> "$LOG_DIR/skills.jsonl"
    ;;
  routing_*)
    echo "$EVENT" >> "$LOG_DIR/routing.jsonl"
    ;;
  tool_*|bash_*|file_*)
    echo "$EVENT" >> "$LOG_DIR/tools.jsonl"
    ;;
  fork_*)
    echo "$EVENT" >> "$LOG_DIR/forks.jsonl"
    ;;
  intent_*|gate_*|risk_*)
    echo "$EVENT" >> "$LOG_DIR/governance.jsonl"
    ;;
  session_*)
    echo "$EVENT" >> "$LOG_DIR/sessions.jsonl"
    ;;
esac

# Emit to stderr for Claude Code's hook output (visible in terminal)
echo "[FORGE:$EVENT_TYPE] $(echo "$PAYLOAD" | head -c 120)" >&2

exit 0
