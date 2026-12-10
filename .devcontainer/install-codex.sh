#!/usr/bin/env bash

set -Eeuo pipefail

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Run this script as the DevPod vscode user, not root." >&2
  exit 1
fi

WORKSPACE_ROOT="${CODEX_INSTALL_ROOT:-/workspaces}"
CODEX_HOME="${CODEX_HOME:-${WORKSPACE_ROOT}/.codex}"
CODEX_BIN="${WORKSPACE_ROOT}/.local/bin/codex"
INSTALLER_URL="${CODEX_INSTALLER_URL:-https://chatgpt.com/codex/install.sh}"

export CODEX_HOME

mkdir -p "${CODEX_HOME}" "${WORKSPACE_ROOT}/.local/bin"

if [[ -x "${CODEX_BIN}" ]] && timeout 15s "${CODEX_BIN}" app-server daemon start >/dev/null 2>&1; then
  echo "Codex is already installed and the daemon starts successfully."
  exit 0
fi

installer="$(mktemp)"
trap 'rm -f "${installer}"' EXIT

echo "Downloading the Codex installer..."
curl -fsSL "${INSTALLER_URL}" -o "${installer}"

echo "Installing Codex under ${WORKSPACE_ROOT}/.local..."
HOME="${WORKSPACE_ROOT}" \
  CODEX_INSTALL_DIR="${WORKSPACE_ROOT}/.local/bin" \
  CODEX_NON_INTERACTIVE=1 \
  sh "${installer}"

if [[ ! -x "${CODEX_BIN}" ]]; then
  echo "Codex was not installed at ${CODEX_BIN}" >&2
  exit 1
fi

export PATH="${WORKSPACE_ROOT}/.local/bin:${PATH}"

echo "Installed: $("${CODEX_BIN}" --version)"
if ! timeout 15s "${CODEX_BIN}" app-server daemon start; then
  echo "Codex was installed, but its daemon could not start." >&2
  exit 1
fi
echo "Codex daemon started successfully."
