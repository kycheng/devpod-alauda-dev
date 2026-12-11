#!/usr/bin/env bash

set -Eeuo pipefail

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Run this script as the DevPod vscode user, not root." >&2
  exit 1
fi

WORKSPACE_ROOT="${WORKSPACE_ROOT:-/workspaces}"
CLAUDE_CONFIG_DIR="${CLAUDE_CONFIG_DIR:-${WORKSPACE_ROOT}/.claude}"
SESSION_STATE="${CLAUDE_CONFIG_DIR}/devpod-session.json"
WORKSPACE_DIR="${CLAUDE_WORKSPACE_DIR:-$(pwd)}"
CLAUDE_BIN="${WORKSPACE_ROOT}/.local/bin/claude"

export CLAUDE_CONFIG_DIR

if [[ ! -x "${CLAUDE_BIN}" ]]; then
  echo "Claude Code is not installed at ${CLAUDE_BIN}; skipping session restore." >&2
  exit 0
fi

mkdir -p "${CLAUDE_CONFIG_DIR}"

# Keep the original conversation ID across restarts. The background command may
# create a temporary process ID, but --resume must always target this ID.
if [[ -s "${SESSION_STATE}" ]]; then
  SESSION_ID="$(python3 - "${SESSION_STATE}" <<'PY'
import json, sys
try:
    data = json.load(open(sys.argv[1]))
    print(data.get("session_id", ""))
except Exception:
    pass
PY
)"
else
  SESSION_ID=""
fi

if [[ -z "${SESSION_ID}" ]]; then
  SESSION_ID="$(python3 - "${CLAUDE_CONFIG_DIR}/sessions" "${WORKSPACE_DIR}" <<'PY'
import glob, json, os, sys
sessions_dir, workspace = sys.argv[1:]
candidates = []
for path in glob.glob(os.path.join(sessions_dir, "*.json")):
    try:
        data = json.load(open(path))
    except Exception:
        continue
    if data.get("cwd") == workspace and data.get("sessionId") and data.get("kind") != "bg":
        candidates.append((os.path.getmtime(path), data["sessionId"]))
if candidates:
    print(max(candidates)[1])
PY
)"
fi

if [[ -z "${SESSION_ID}" ]]; then
  echo "No previous Claude session found for ${WORKSPACE_DIR}; skipping restore."
  exit 0
fi

# If this exact session is already represented by a live Claude process, do not
# create another copy on repeated post-start hooks.
if python3 - "${SESSION_ID}" <<'PY'
import json, subprocess, sys
sid = sys.argv[1]
try:
    agents = json.loads(subprocess.check_output(["claude", "agents", "--json"], text=True))
except Exception:
    raise SystemExit(1)
for agent in agents:
    if agent.get("sessionId") == sid and agent.get("pid"):
        try:
            if int(agent["pid"]) > 0:
                raise SystemExit(0)
        except (TypeError, ValueError):
            pass
raise SystemExit(1)
PY
then
  echo "Claude session ${SESSION_ID} is already running."
  exit 0
fi

echo "Restoring Claude session ${SESSION_ID} in ${WORKSPACE_DIR}..."
cd "${WORKSPACE_DIR}"
nohup "${CLAUDE_BIN}" --resume "${SESSION_ID}" --bg >"${CLAUDE_CONFIG_DIR}/devpod-session-restore.log" 2>&1 &
printf '{"session_id":"%s","workspace":"%s"}\n' "${SESSION_ID}" "${WORKSPACE_DIR}" >"${SESSION_STATE}"
echo "Claude session restore requested. Use 'claude agents' or 'claude attach' to access it."
