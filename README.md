# devpod-go-1.24

DevPod configuration for Go 1.24 development environment.

## What's included

- Go 1.24 base image (`build-harbor.alauda.cn/devcontainers/go:1.24`)
- Claude Code CLI
- Codex CLI
- kubectl
- tmux
- Go proxy configured for Alauda internal repos

Codex is installed automatically in the background by `postStartCommand`,
separately from the other tools in `post-create.sh`. The installer persists
the CLI under `/workspaces/.local` and uses `/workspaces/.codex` for
configuration and authentication.

## Usage

Use this repo as a DevPod workspace source:

```bash
devpod up github.com/kycheng/devpod-go-1.24
```

If installation fails, check `/tmp/install-codex.log`. To retry inside a
running DevPod:

```bash
bash .devcontainer/install-codex.sh
```

The script is not called from `post-create.sh`. That script still installs
Claude Code, tmux, kubectl, and code-server. The Codex installer runs on each
start and skips downloading when the existing CLI can start its daemon.
