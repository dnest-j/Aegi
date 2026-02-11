#!/bin/bash
# .forge/scripts/install-hooks.sh
#
# Installs all FORGE hooks into Claude Code's settings.json
# This wires the meta-orchestrator, governance, and surveillance
# dashboard together through Claude Code's hook system.
#
# What it does:
#   1. Creates .forge/logs/ directory for all event streams
#   2. Creates .forge/state/ for runtime state
#   3. Installs global hooks into ~/.claude/settings.json
#   4. Validates the surveillance server can read our logs
#
# Run once per project:
#   chmod +x .forge/scripts/install-hooks.sh
#   .forge/scripts/install-hooks.sh

set -e

FORGE_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SETTINGS="$HOME/.claude/settings.json"

echo "╔══════════════════════════════════════════════╗"
echo "║  FORGE Hook Installer                        ║"
echo "║  Wiring: Orchestrator → Hooks → Dashboard    ║"
echo "╚══════════════════════════════════════════════╝"
echo ""

# ── Step 1: Create directories ──────────────────────────────
echo "→ Creating .forge directories..."
mkdir -p "$FORGE_ROOT/logs"
mkdir -p "$FORGE_ROOT/state"

# Initialize state files
echo '{"risk_tier":"safe","active_skills":[],"fork_count":0}' > "$FORGE_ROOT/state/runtime.json"
echo "  ✓ .forge/logs/ (event streams)"
echo "  ✓ .forge/state/ (runtime state)"

# ── Step 2: Make all hooks executable ────────────────────────
echo ""
echo "→ Making hooks executable..."
chmod +x "$FORGE_ROOT/hooks/"*.sh 2>/dev/null || true
echo "  ✓ All hooks in .forge/hooks/"

# ── Step 3: Install into Claude Code settings.json ───────────
echo ""
echo "→ Installing hooks into $SETTINGS..."

if [ ! -f "$SETTINGS" ]; then
  echo '{}' > "$SETTINGS"
  echo "  Created fresh settings.json"
fi

# Use Python to safely merge hooks into existing settings
python3 << 'PYEOF'
import json
import os

settings_path = os.path.expanduser("~/.claude/settings.json")
forge_root = os.environ.get("FORGE_ROOT", ".forge")

with open(settings_path, 'r') as f:
    settings = json.load(f)

# Ensure hooks structure exists
if 'hooks' not in settings:
    settings['hooks'] = {}

# Define FORGE hooks to install
forge_hooks = {
    "PreToolUse": [
        {
            "matcher": "Bash",
            "hooks": [{
                "type": "command",
                "command": f"{forge_root}/hooks/pre-tool-gate.sh"
            }]
        }
    ],
    "PostToolUse": [
        {
            "matcher": "Write|Edit|MultiEdit",
            "hooks": [{
                "type": "command",
                "command": f"{forge_root}/hooks/post-tool-log.sh"
            }]
        },
        {
            "matcher": "Bash",
            "hooks": [{
                "type": "command",
                "command": f"{forge_root}/hooks/post-tool-log.sh"
            }]
        }
    ],
    "Stop": [
        {
            "hooks": [{
                "type": "command",
                "command": f"{forge_root}/hooks/session-end.sh"
            }]
        }
    ]
}

# Merge: append FORGE hooks, don't overwrite existing
for event_type, hook_list in forge_hooks.items():
    if event_type not in settings['hooks']:
        settings['hooks'][event_type] = []
    
    # Remove any existing FORGE hooks (identified by path)
    existing = [h for h in settings['hooks'][event_type] 
                if not any(forge_root in str(hh.get('command','')) 
                          for hh in h.get('hooks', []))]
    
    settings['hooks'][event_type] = existing + hook_list

with open(settings_path, 'w') as f:
    json.dump(settings, f, indent=2)

print(f"  ✓ PreToolUse: Bash gate (risk tier enforcement)")
print(f"  ✓ PostToolUse: Write/Edit/Bash logging")
print(f"  ✓ Stop: Session summary emission")
PYEOF

# ── Step 4: Create symlink for surveillance dashboard ────────
echo ""
echo "→ Creating surveillance bridge..."

# The surveillance dashboard watches ~/.claude/teams/ and ~/.claude/tasks/
# We add a symlink so it can also discover .forge/logs/
SURV_WATCH="$HOME/.claude/forge-logs"
if [ -L "$SURV_WATCH" ]; then
  rm "$SURV_WATCH"
fi
ln -sf "$FORGE_ROOT/logs" "$SURV_WATCH"
echo "  ✓ Symlinked .forge/logs/ → ~/.claude/forge-logs/"

# ── Step 5: Verify ──────────────────────────────────────────
echo ""
echo "→ Verifying installation..."

ERRORS=0

# Check hooks exist
for hook in pre-tool-gate.sh post-tool-log.sh session-end.sh emit-orchestrator-event.sh; do
  if [ -x "$FORGE_ROOT/hooks/$hook" ]; then
    echo "  ✓ $hook"
  else
    echo "  ✗ $hook MISSING or not executable"
    ERRORS=$((ERRORS + 1))
  fi
done

# Check settings.json has our hooks
if python3 -c "
import json
with open('$SETTINGS') as f:
    s = json.load(f)
assert 'PreToolUse' in s.get('hooks',{})
assert 'PostToolUse' in s.get('hooks',{})
assert 'Stop' in s.get('hooks',{})
" 2>/dev/null; then
  echo "  ✓ settings.json hooks installed"
else
  echo "  ✗ settings.json hooks FAILED"
  ERRORS=$((ERRORS + 1))
fi

echo ""
if [ $ERRORS -eq 0 ]; then
  echo "═══════════════════════════════════════════════"
  echo "  FORGE hooks installed successfully!"
  echo ""
  echo "  Event streams → .forge/logs/"
  echo "  Runtime state → .forge/state/"
  echo "  Dashboard     → http://localhost:3847"
  echo ""
  echo "  Start the surveillance dashboard:"
  echo "  cd ~/.claude/skills/agent-surveillance && node scripts/server.js &"
  echo "═══════════════════════════════════════════════"
else
  echo "  ⚠ Installation completed with $ERRORS errors"
  echo "  Run again after fixing missing files"
fi
