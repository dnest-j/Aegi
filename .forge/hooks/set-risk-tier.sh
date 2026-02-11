#!/bin/bash
# .forge/hooks/set-risk-tier.sh
#
# Changes the active risk tier for the current session.
# The pre-tool gate reads this to decide what to block.
#
# Usage:
#   .forge/hooks/set-risk-tier.sh safe
#   .forge/hooks/set-risk-tier.sh elevated
#   .forge/hooks/set-risk-tier.sh critical
#
# The meta-orchestrator calls this during Phase 4 (execution planning)
# based on its risk assessment of the pipeline.

set -e

NEW_TIER="${1:-safe}"
FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

# Validate tier
case "$NEW_TIER" in
  safe|elevated|critical) ;;
  *)
    echo "Invalid risk tier: $NEW_TIER (must be safe|elevated|critical)" >&2
    exit 1
    ;;
esac

# Read current tier
OLD_TIER="safe"
if [ -f "$FORGE_ROOT/state/runtime.json" ]; then
  OLD_TIER=$(python3 -c "
import json
with open('$FORGE_ROOT/state/runtime.json') as f:
    print(json.load(f).get('risk_tier', 'safe'))
" 2>/dev/null || echo "safe")
fi

# Update state file
python3 -c "
import json
p = '$FORGE_ROOT/state/runtime.json'
try:
    with open(p) as f:
        s = json.load(f)
except:
    s = {}
s['risk_tier'] = '$NEW_TIER'
with open(p, 'w') as f:
    json.dump(s, f, indent=2)
" 2>/dev/null

# Also set env var for child processes
export FORGE_RISK_TIER="$NEW_TIER"

# Emit event
if [ -x "$EMIT" ]; then
  "$EMIT" "risk_tier_changed" "{\"from\":\"$OLD_TIER\",\"to\":\"$NEW_TIER\"}"
fi

echo "FORGE risk tier: $OLD_TIER → $NEW_TIER" >&2
exit 0
