# devpod-go-1.24

DevPod configuration for Go 1.24 development environment.

## What's included

- Go 1.24 base image (`build-harbor.alauda.cn/devcontainers/go:1.24`)
- Claude Code CLI
- kubectl
- tmux
- Go proxy configured for Alauda internal repos

Codex is installed separately so a failed Codex download does not make the
DevPod post-create hook fail. The installer persists the CLI under
`/workspaces/.local` and uses `/workspaces/.codex` for configuration and
authentication.

## Usage

Use this repo as a DevPod workspace source:

```bash
devpod up github.com/kycheng/devpod-go-1.24
```

Install Codex inside the running DevPod when needed:

```bash
bash .devcontainer/install-codex.sh
```

The script is intentionally not called from `post-create.sh`. This keeps
workspace creation independent from Codex installation and makes the install
step easy to retry.
