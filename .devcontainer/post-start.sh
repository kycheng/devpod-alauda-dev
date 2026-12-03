#!/bin/bash
# Runs on every container start. Must return quickly: devpod waits for it, so
# everything slow is detached from this process and its stdio.
set -uo pipefail

export PATH="/workspaces/.local/bin:/workspaces/bin:$PATH"
export CLAUDE_CONFIG_DIR=${CLAUDE_CONFIG_DIR:-/workspaces/.claude}
LOG_DIR=$CLAUDE_CONFIG_DIR/logs
LOG=$LOG_DIR/post-start.log

background() {
  echo "=== post-start $(date -u +%FT%TZ) ==="

  # Restore before updating, so a slow download never delays the sessions.
  local hours
  hours=$(sed -n 's/^\(export \)\{0,1\}RESTORE_ACTIVE_HOURS=["'\'']\{0,1\}\([0-9]*\).*/\2/p' \
    "$CLAUDE_CONFIG_DIR/devpod.env" 2>/dev/null | tail -1)
  hours=${hours:-72}
  if [ "$hours" -eq 0 ]; then
    echo "session restore disabled (RESTORE_ACTIVE_HOURS=0)"
  elif [ ! -f "$CLAUDE_CONFIG_DIR/channels/discord/bindings.json" ]; then
    echo "no bindings.json, nothing to restore"
  elif command -v restore-sessions >/dev/null; then
    restore-sessions --active-within "$hours"
    echo "restore-sessions exit=$?"
  else
    echo "restore-sessions not installed, skipping"
  fi

  timeout 1800 bash -c 'set -o pipefail; export HOME=/workspaces; curl -fsSL --max-time 60 https://claude.ai/install.sh | bash'
  echo "claude update exit=$?"
}

if [ "${1:-}" = --background ]; then
  background
  exit 0
fi

mkdir -p "$LOG_DIR"
# Keep the log bounded; it lives on the small /workspaces volume.
if [ -f "$LOG" ]; then
  tail -n 500 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

setsid nohup code-server --bind-addr 0.0.0.0:8443 --auth none \
  </dev/null >/tmp/code-server.log 2>&1 &
setsid nohup bash "$0" --background </dev/null >>"$LOG" 2>&1 &
exit 0
