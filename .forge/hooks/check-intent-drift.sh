#!/bin/bash
# .forge/hooks/check-intent-drift.sh
# Post-tool hook: Checks if file modifications drift from approved intent
# Used by: Governed pipeline pattern (Pattern D)
#
# Exit codes:
#   0 = no drift detected
#   2 = significant drift — block and escalate
#
# Reads structured JSON from stdin (Claude Code 2.1 hook protocol)

set -e

INPUT=$(cat)

# Extract what was written
FILE_PATH=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_input',{}).get('file_path', d.get('tool_input',{}).get('path','')))" 2>/dev/null || echo "")

# Check if INTENT.lock exists
INTENT_LOCK=".forge/INTENT.lock"
if [ ! -f "$INTENT_LOCK" ]; then
  # No intent lock — can't check drift, allow but warn
  echo "[WARN] No INTENT.lock found. Drift detection skipped." >&2
  exit 0
fi

# Read allowed file patterns from INTENT.lock
ALLOWED_PATHS=$(python3 -c "
import json, sys
try:
    with open('$INTENT_LOCK') as f:
        lock = json.load(f)
    for p in lock.get('allowed_paths', []):
        print(p)
except:
    pass
" 2>/dev/null)

# If no allowed paths defined, allow everything (permissive mode)
if [ -z "$ALLOWED_PATHS" ]; then
  exit 0
fi

# Check if the modified file is within allowed paths
DRIFT_DETECTED=true
while IFS= read -r allowed; do
  if echo "$FILE_PATH" | grep -q "$allowed"; then
    DRIFT_DETECTED=false
    break
  fi
done <<< "$ALLOWED_PATHS"

if [ "$DRIFT_DETECTED" = true ]; then
  echo "[DRIFT] File '$FILE_PATH' is outside approved intent scope." >&2
  echo "Intent drift detected: '$FILE_PATH' not in INTENT.lock allowed_paths. Escalating."
  
  # Log the drift event
  mkdir -p .forge/logs
  echo "{\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"type\":\"intent_drift\",\"file\":\"$FILE_PATH\",\"action\":\"blocked\"}" >> .forge/logs/governance.jsonl
  
  exit 2
fi

# No drift
exit 0
