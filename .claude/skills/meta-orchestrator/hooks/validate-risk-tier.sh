#!/bin/bash
# .forge/hooks/validate-risk-tier.sh
# Pre-tool hook: Validates commands against risk tier before execution
# Used by: Skill-scoped hooks in forked sub-agents
#
# Exit codes:
#   0 = allow (command is safe for this risk tier)
#   2 = block (command exceeds risk tier permissions)
#
# Reads structured JSON from stdin (Claude Code 2.1 hook protocol)

set -e

# Read hook input from stdin
INPUT=$(cat)

# Extract the tool name and command
TOOL_NAME=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_name',''))" 2>/dev/null || echo "")
COMMAND=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_input',{}).get('command',''))" 2>/dev/null || echo "")

# Read current risk tier (set by orchestrator before fork)
RISK_TIER="${FORGE_RISK_TIER:-elevated}"

# Define blocked patterns per tier
case "$RISK_TIER" in
  safe)
    # SAFE tier: read-only operations only
    BLOCKED_PATTERNS="rm |rm -|sudo |chmod |chown |mv |cp |dd |mkfs|kill |pkill|systemctl|docker run|git push|git merge|DROP |DELETE |ALTER |TRUNCATE"
    ;;
  elevated)
    # ELEVATED tier: file modifications allowed, system commands blocked
    BLOCKED_PATTERNS="sudo |chmod 777|rm -rf /|dd if=|mkfs|kill -9|systemctl|docker run --privileged|DROP DATABASE|TRUNCATE"
    ;;
  critical)
    # CRITICAL tier: almost everything needs human approval
    # This hook just logs — the gate system handles approval
    echo "[CRITICAL] Command logged for review: $COMMAND" >&2
    exit 0
    ;;
esac

# Check command against blocked patterns
for pattern in $BLOCKED_PATTERNS; do
  if echo "$COMMAND" | grep -qi "$pattern"; then
    echo "[BLOCKED] Risk tier '$RISK_TIER' does not allow: $COMMAND" >&2
    echo "Blocked by .forge/hooks/validate-risk-tier.sh — command matches restricted pattern '$pattern'" 
    exit 2
  fi
done

# Command is allowed
exit 0
