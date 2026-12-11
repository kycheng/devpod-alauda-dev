#!/usr/bin/env bash

set -Eeuo pipefail

if [[ "$(id -u)" -eq 0 ]]; then
  echo "Run this script as the DevPod vscode user, not root." >&2
  exit 1
fi

WORKSPACE_ROOT="${CODEX_INSTALL_ROOT:-/workspaces}"
CODEX_HOME="${CODEX_HOME:-${WORKSPACE_ROOT}/.codex}"
CODEX_BIN="${WORKSPACE_ROOT}/.local/bin/codex"
CODEX_VERSION="${CODEX_VERSION:-0.177.0}"
CODEX_PACKAGE_DIR="${WORKSPACE_ROOT}/.local/share/codex/npm"

export CODEX_HOME

mkdir -p "${CODEX_HOME}" "${WORKSPACE_ROOT}/.local/bin" "${CODEX_PACKAGE_DIR}"

if [[ -x "${CODEX_BIN}" ]] && timeout 15s "${CODEX_BIN}" app-server daemon start >/dev/null 2>&1; then
  echo "Codex is already installed and the daemon starts successfully."
  exit 0
fi

case "$(uname -m)" in
  x86_64) CODEX_PLATFORM="linux-x64"; CODEX_TARGET="x86_64-unknown-linux-musl" ;;
  aarch64|arm64) CODEX_PLATFORM="linux-arm64"; CODEX_TARGET="aarch64-unknown-linux-musl" ;;
  *) echo "Unsupported Codex architecture: $(uname -m)" >&2; exit 1 ;;
esac

echo "Installing the packaged Codex CLI ${CODEX_VERSION} under ${WORKSPACE_ROOT}/.local..."
archive="$(mktemp)"
trap 'rm -f "${archive}"' EXIT
curl -fsSL --retry 3 \
  "https://registry.npmjs.org/@openai/codex/-/codex-${CODEX_VERSION}-${CODEX_PLATFORM}.tgz" \
  -o "${archive}"
tar -xzf "${archive}" --strip-components=1 -C "${CODEX_PACKAGE_DIR}"
ln -sfn "${CODEX_PACKAGE_DIR}/vendor/${CODEX_TARGET}/bin/codex" "${CODEX_BIN}"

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
