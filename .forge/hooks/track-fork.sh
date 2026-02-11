#!/bin/bash
# .forge/hooks/track-fork.sh
#
# Tracks context: fork lifecycle events.
# Called when a skill with context: fork is invoked or completes.
#
# Usage:
#   .forge/hooks/track-fork.sh spawned <skill-name> [<agent-prompt-summary>]
#   .forge/hooks/track-fork.sh completed <skill-name> [<result-summary>]
#   .forge/hooks/track-fork.sh failed <skill-name> [<error>]

set -e

ACTION="${1:-unknown}"
SKILL_NAME="${2:-unknown}"
DETAIL="${3:-}"

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

case "$ACTION" in
  spawned)
    if [ -x "$EMIT" ]; then
      "$EMIT" "fork_spawned" "{\"skill\":\"$SKILL_NAME\",\"agent_prompt\":\"$(echo "$DETAIL" | head -c 200)\"}"
    fi
    
    # Update fork count in runtime state
    if [ -f "$FORGE_ROOT/state/runtime.json" ]; then
      python3 -c "
import json
p = '$FORGE_ROOT/state/runtime.json'
with open(p) as f:
    s = json.load(f)
s['fork_count'] = s.get('fork_count', 0) + 1
s.setdefault('active_forks', []).append('$SKILL_NAME')
with open(p, 'w') as f:
    json.dump(s, f, indent=2)
" 2>/dev/null || true
    fi
    ;;
    
  completed)
    if [ -x "$EMIT" ]; then
      "$EMIT" "fork_completed" "{\"skill\":\"$SKILL_NAME\",\"summary\":\"$(echo "$DETAIL" | head -c 500)\"}"
    fi
    
    # Remove from active forks
    if [ -f "$FORGE_ROOT/state/runtime.json" ]; then
      python3 -c "
import json
p = '$FORGE_ROOT/state/runtime.json'
with open(p) as f:
    s = json.load(f)
forks = s.get('active_forks', [])
if '$SKILL_NAME' in forks:
    forks.remove('$SKILL_NAME')
s['active_forks'] = forks
with open(p, 'w') as f:
    json.dump(s, f, indent=2)
" 2>/dev/null || true
    fi
    ;;
    
  failed)
    if [ -x "$EMIT" ]; then
      "$EMIT" "fork_completed" "{\"skill\":\"$SKILL_NAME\",\"status\":\"failed\",\"error\":\"$(echo "$DETAIL" | head -c 300)\"}"
    fi
    ;;
esac

exit 0
