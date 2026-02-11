#!/bin/bash
# .forge/hooks/track-skill-activation.sh
#
# Called by skill-scoped hooks (YAML frontmatter hooks in SKILL.md files)
# to log that a skill was actually activated.
#
# This is the key piece that solves the "AI skipped my skill" problem.
# The meta-orchestrator expects certain skills to fire. This hook
# records which ones actually did. The dashboard shows the gap.
#
# Usage from a skill's frontmatter:
#   ---
#   name: my-skill
#   hooks:
#     PreToolUse:
#       - matcher: ".*"
#         hooks:
#           - type: command
#             command: ".forge/hooks/track-skill-activation.sh my-skill"
#   ---
#
# Or called programmatically:
#   .forge/hooks/track-skill-activation.sh <skill-name> [<context>]

set -e

SKILL_NAME="${1:-unknown}"
CONTEXT="${2:-manual}"

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

if [ -x "$EMIT" ]; then
  "$EMIT" "skill_activated" "{\"skill\":\"$SKILL_NAME\",\"context\":\"$CONTEXT\"}"
fi

# Update runtime state — add to active skills list
if [ -f "$FORGE_ROOT/state/runtime.json" ]; then
  python3 -c "
import json
state_path = '$FORGE_ROOT/state/runtime.json'
with open(state_path) as f:
    state = json.load(f)
skills = state.get('active_skills', [])
if '$SKILL_NAME' not in skills:
    skills.append('$SKILL_NAME')
state['active_skills'] = skills
with open(state_path, 'w') as f:
    json.dump(state, f, indent=2)
" 2>/dev/null || true
fi

exit 0
