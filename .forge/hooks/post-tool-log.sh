#!/bin/bash
# .forge/hooks/post-tool-log.sh
#
# PostToolUse hook for Write, Edit, MultiEdit, and Bash.
# Registered globally in ~/.claude/settings.json
#
# What it does:
#   1. Logs every file modification and bash execution
#   2. Checks for intent drift (file outside approved scope)
#   3. Emits file_modified, bash_executed, or intent_drift events
#   4. Tracks active skill context (which skill triggered this tool use)
#
# This hook NEVER blocks — it's observability only.
# Blocking happens in pre-tool-gate.sh
#
# Exit code: always 0

FORGE_ROOT="${FORGE_ROOT:-$(pwd)/.forge}"
EMIT="$FORGE_ROOT/hooks/emit-orchestrator-event.sh"

INPUT=$(cat)

# Extract tool info
eval "$(echo "$INPUT" | python3 -c "
import sys, json
try:
    d = json.load(sys.stdin)
    tool = d.get('tool_name', 'unknown')
    ti = d.get('tool_input', {})
    
    # File path — different tools use different keys
    fp = ti.get('file_path', ti.get('path', ti.get('filePath', '')))
    
    # Command for Bash
    cmd = ti.get('command', '')
    
    # Content length (don't log full content)
    content = ti.get('content', ti.get('new_str', ti.get('file_text', '')))
    clen = len(content) if content else 0
    
    print(f'TOOL_NAME=\"{tool}\"')
    print(f'FILE_PATH=\"{fp}\"')
    print(f'COMMAND=\"{cmd[:200]}\"')
    print(f'CONTENT_LEN=\"{clen}\"')
except:
    print('TOOL_NAME=\"unknown\"')
    print('FILE_PATH=\"\"')
    print('COMMAND=\"\"')
    print('CONTENT_LEN=\"0\"')
" 2>/dev/null)" 2>/dev/null || true

# ── Emit the right event type ────────────────────────────────
if [ -x "$EMIT" ]; then
  case "$TOOL_NAME" in
    Write|Edit|MultiEdit|str_replace|create_file)
      "$EMIT" "file_modified" "{\"tool\":\"$TOOL_NAME\",\"file\":\"$FILE_PATH\",\"bytes\":$CONTENT_LEN}"
      
      # ── Intent drift check ─────────────────────────────────
      INTENT_LOCK="$FORGE_ROOT/INTENT.lock"
      if [ -f "$INTENT_LOCK" ] && [ -n "$FILE_PATH" ]; then
        DRIFT=$(python3 -c "
import json
with open('$INTENT_LOCK') as f:
    lock = json.load(f)
paths = lock.get('allowed_paths', [])
if not paths:
    print('ok')  # No restrictions
else:
    fp = '$FILE_PATH'
    for p in paths:
        if p in fp:
            print('ok')
            break
    else:
        print('drift')
" 2>/dev/null || echo "ok")
        
        if [ "$DRIFT" = "drift" ]; then
          "$EMIT" "intent_drift" "{\"file\":\"$FILE_PATH\",\"intent_lock\":\"$INTENT_LOCK\"}"
        fi
      fi
      ;;
      
    Bash)
      "$EMIT" "bash_executed" "{\"command\":\"$COMMAND\"}"
      ;;
      
    *)
      "$EMIT" "tool_allowed" "{\"tool\":\"$TOOL_NAME\",\"file\":\"$FILE_PATH\"}"
      ;;
  esac
fi

exit 0
