#!/bin/bash
# .forge/hooks/log-changes.sh
# Post-tool hook: Logs all file modifications for audit trail
# Used by: All forked sub-agents as default governance
#
# This is the lightest governance hook — it doesn't block anything,
# it just records what happened. Every governed skill should include this.

set -e

INPUT=$(cat)

FILE_PATH=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_input',{}).get('file_path', d.get('tool_input',{}).get('path','unknown')))" 2>/dev/null || echo "unknown")
TOOL_NAME=$(echo "$INPUT" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('tool_name','unknown'))" 2>/dev/null || echo "unknown")

mkdir -p .forge/logs
echo "{\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\",\"tool\":\"$TOOL_NAME\",\"file\":\"$FILE_PATH\"}" >> .forge/logs/changes.jsonl

exit 0
