#!/bin/bash
# .forge/hooks/log-routing-decision.sh
#
# Called by the meta-orchestrator when it completes task analysis
# and makes a routing decision. Logs the full decision context.
#
# Usage:
#   .forge/hooks/log-routing-decision.sh '<json_decision>'
#
# Example JSON:
#   {
#     "task": "Build auth system end-to-end",
#     "complexity": "complex",
#     "pattern": "Pattern A: Sequential Fork",
#     "pipeline": ["architecture-prd", "implementation", "testing", "code-review-security"],
#     "risk_tier": "elevated",
#     "requires_fork": true,
#     "estimated_steps": 4
#   }
#
# The dashboard renders this as a decision timeline card showing
# what the orchestrator chose and why.

set -e

DECISION="${1:-{}}"

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

if [ -x "$EMIT" ]; then
  "$EMIT" "routing_decision" "$DECISION"
fi

exit 0
