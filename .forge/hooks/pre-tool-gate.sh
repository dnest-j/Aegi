#!/bin/bash
# .forge/hooks/pre-tool-gate.sh
#
# PreToolUse hook for Bash commands.
# Registered globally in ~/.claude/settings.json
#
# What it does:
#   1. Reads the current risk tier from .forge/state/runtime.json
#   2. Checks the command against tier-specific block patterns
#   3. Emits tool_allowed or tool_blocked event
#   4. Blocks dangerous commands by exiting with code 2
#
# Exit codes:
#   0 = allow
#   2 = block (Claude Code will NOT execute the command)
#
# Claude Code 2.1 hook protocol:
#   - Receives JSON on stdin with tool_name, tool_input
#   - stdout message shown to Claude as feedback
#   - stderr shown in terminal

set -e

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

# Read hook input
INPUT=$(cat)

# Extract command from hook payload
COMMAND=$(echo "$INPUT" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    # Claude Code sends tool_input.command for Bash
    cmd = d.get('tool_input', {}).get('command', '')
    print(cmd)
except:
    print('')
" 2>/dev/null || echo "")

# If no command extracted, allow (might be a non-bash tool that matched)
if [ -z "$COMMAND" ]; then
  exit 0
fi

# Read current risk tier
RISK_TIER="${FORGE_RISK_TIER:-safe}"
if [ -f "$FORGE_ROOT/state/runtime.json" ]; then
  FILE_TIER=$(python3 -c "
import json
with open('$FORGE_ROOT/state/runtime.json') as f:
    print(json.load(f).get('risk_tier', 'safe'))
" 2>/dev/null || echo "")
  if [ -n "$FILE_TIER" ]; then
    RISK_TIER="$FILE_TIER"
  fi
fi

# ── Tier-based command filtering ─────────────────────────────
BLOCKED=""

case "$RISK_TIER" in
  safe)
    # SAFE: Read-only. Block all writes, deletes, system commands.
    # Allow: ls, cat, find, grep, git status/log/diff, node --version, etc.
    SAFE_BLOCKED=(
      "rm " "rm -" "rmdir"
      "mv " "cp "
      "sudo " "chmod " "chown "
      "kill " "pkill " "killall"
      "dd " "mkfs" "fdisk"
      "systemctl" "service "
      "docker run" "docker exec"
      "git push" "git merge" "git rebase" "git reset --hard"
      "DROP " "DELETE FROM" "ALTER " "TRUNCATE" "UPDATE " "INSERT "
      "curl.*POST" "curl.*PUT" "curl.*DELETE"
      "npm publish" "npx " "pip install"
      "> " ">> " "tee "
    )
    for pattern in "${SAFE_BLOCKED[@]}"; do
      if echo "$COMMAND" | grep -qi "$pattern"; then
        BLOCKED="$pattern"
        break
      fi
    done
    ;;
    
  elevated)
    # ELEVATED: File writes allowed, system/destructive commands blocked.
    ELEVATED_BLOCKED=(
      "sudo "
      "chmod 777" "chmod -R 777"
      "rm -rf /" "rm -rf ~" "rm -rf \$HOME"
      "dd if=" "mkfs" "fdisk"
      "kill -9" "killall"
      "systemctl" "service "
      "docker run --privileged"
      "git push --force" "git reset --hard HEAD~"
      "DROP DATABASE" "TRUNCATE"
      "npm publish"
      "curl.*-X DELETE.*prod" "curl.*-X DELETE.*production"
    )
    for pattern in "${ELEVATED_BLOCKED[@]}"; do
      if echo "$COMMAND" | grep -qi "$pattern"; then
        BLOCKED="$pattern"
        break
      fi
    done
    ;;
    
  critical)
    # CRITICAL: Almost everything allowed but EVERYTHING is logged.
    # Only block truly catastrophic commands.
    CRITICAL_BLOCKED=(
      "rm -rf /"
      "dd if=/dev/zero of=/dev"
      "mkfs"
      ":(){:|:&};:"
    )
    for pattern in "${CRITICAL_BLOCKED[@]}"; do
      if echo "$COMMAND" | grep -qi "$pattern"; then
        BLOCKED="$pattern"
        break
      fi
    done
    ;;
esac

# ── Emit event and decide ───────────────────────────────────
if [ -n "$BLOCKED" ]; then
  # BLOCKED
  if [ -x "$EMIT" ]; then
    "$EMIT" "tool_blocked" "{\"command\":\"$(echo "$COMMAND" | head -c 200)\",\"pattern\":\"$BLOCKED\",\"risk_tier\":\"$RISK_TIER\"}"
  fi
  
  echo "⛔ FORGE: Command blocked by $RISK_TIER tier (matched: $BLOCKED)"
  echo "Change risk tier: export FORGE_RISK_TIER=elevated"
  exit 2
else
  # ALLOWED
  if [ -x "$EMIT" ]; then
    "$EMIT" "tool_allowed" "{\"command\":\"$(echo "$COMMAND" | head -c 200)\",\"risk_tier\":\"$RISK_TIER\"}"
  fi
  exit 0
fi
