#!/bin/bash
# .forge/hooks/session-end.sh
#
# Stop hook — fires when Claude Code stops/completes.
# Summarizes the session's orchestrator activity and emits session_ended.
#
# The surveillance dashboard uses this to close out the session card
# and show the final summary in history view.

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"
EVENTS_LOG="$FORGE_ROOT/logs/events.jsonl"
SESSION_ID="${FORGE_SESSION_ID:-default}"

if [ ! -f "$EVENTS_LOG" ]; then
  exit 0
fi

# Count events from this session
SUMMARY=$(python3 -c "
import json

events = []
try:
    with open('$EVENTS_LOG') as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                e = json.loads(line)
                if e.get('session_id') == '$SESSION_ID':
                    events.append(e)
            except:
                pass
except:
    pass

# Count by type
counts = {}
for e in events:
    t = e.get('type', 'unknown')
    counts[t] = counts.get(t, 0) + 1

# Specific stats
files_modified = counts.get('file_modified', 0)
tools_blocked = counts.get('tool_blocked', 0)
drift_events = counts.get('intent_drift', 0)
skills_activated = counts.get('skill_activated', 0)
routing_decisions = counts.get('routing_decision', 0)
forks_spawned = counts.get('fork_spawned', 0)
bash_commands = counts.get('bash_executed', 0) + counts.get('tool_allowed', 0)

summary = {
    'total_events': len(events),
    'files_modified': files_modified,
    'bash_commands': bash_commands,
    'tools_blocked': tools_blocked,
    'intent_drift_warnings': drift_events,
    'skills_activated': skills_activated,
    'routing_decisions': routing_decisions,
    'forks_spawned': forks_spawned,
    'event_counts': counts
}

print(json.dumps(summary))
" 2>/dev/null || echo '{"total_events":0}')

if [ -x "$EMIT" ]; then
  "$EMIT" "session_ended" "$SUMMARY"
fi

# Rotate: archive current session events
ARCHIVE_DIR="$FORGE_ROOT/logs/archive"
mkdir -p "$ARCHIVE_DIR"
ARCHIVE_FILE="$ARCHIVE_DIR/session-${SESSION_ID}-$(date +%Y%m%d-%H%M%S).jsonl"

if [ -f "$EVENTS_LOG" ]; then
  # Copy session events to archive
  python3 -c "
import json
with open('$EVENTS_LOG') as f:
    lines = f.readlines()
session_lines = []
other_lines = []
for line in lines:
    try:
        e = json.loads(line.strip())
        if e.get('session_id') == '$SESSION_ID':
            session_lines.append(line)
        else:
            other_lines.append(line)
    except:
        other_lines.append(line)

# Archive session events
with open('$ARCHIVE_FILE', 'w') as f:
    f.writelines(session_lines)

# Keep non-session events in the main log
with open('$EVENTS_LOG', 'w') as f:
    f.writelines(other_lines)
" 2>/dev/null || true
fi

echo "[FORGE] Session $SESSION_ID archived to $ARCHIVE_FILE" >&2
exit 0
