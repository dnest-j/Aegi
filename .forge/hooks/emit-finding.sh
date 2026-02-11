#!/bin/bash
# .forge/hooks/emit-finding.sh
# Stop hook: Emits structured findings when a forked worker completes
# Used by: Parallel Fork Swarm pattern (Pattern B)
#
# This runs when a forked sub-agent finishes its task.
# It writes a structured finding to a shared log that the
# queen agent reads for synthesis.
#
# The queen pattern works because:
# 1. Each worker forks into isolation (context: fork)
# 2. Each worker's Stop hook emits findings to a shared file
# 3. The queen reads all findings after workers complete
# 4. No worker sees another worker's internal reasoning

set -e

INPUT=$(cat)

# Extract the agent name and result summary
AGENT_NAME=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('agent_name', d.get('skill_name','unknown')))" 2>/dev/null || echo "unknown")
SUMMARY=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('summary','No summary provided'))" 2>/dev/null || echo "No summary")

# Write finding to shared log
mkdir -p .forge/logs
FINDING="{\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"agent\":\"$AGENT_NAME\",\"summary\":\"$SUMMARY\",\"status\":\"complete\"}"
echo "$FINDING" >> .forge/logs/swarm-findings.jsonl

echo "[FINDING] $AGENT_NAME completed. Finding logged." >&2
exit 0
