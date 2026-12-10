# devpod-alauda-dev

DevPod configuration for Alauda-style development.

The repo is intentionally free of internal hostnames and credentials — those come from `$ACP_DEFAULT_USER`, `$ACP_DEFAULT_PASS`, etc., sourced at shell startup from `/workspaces/.claude/devpod.env` (gitignored, per-user).

## On every container start (`.devcontainer/post-start.sh`)

Starts code-server, then in the background restores Discord-bound sessions (`restore-sessions --active-within 72`) and updates Claude Code. Nothing here blocks startup. Logs: `/workspaces/.claude/logs/post-start.log`. Set `RESTORE_ACTIVE_HOURS=0` in `/workspaces/.claude/devpod.env` to turn the restore off, or to another number to change the window.

## What's auto-installed (via `.devcontainer/post-create.sh`)

| Component | Path | Notes |
|---|---|---|
| Go 1.26.4 | `/usr/local/go` | Tarball install, SHA256-pinned. Replaces base image's Go 1.24 since the upstream image registry only publishes `:1.24`. |
| Claude Code | `/workspaces/.local/bin/claude` | Persistent across rebuilds via `/workspaces`. |
| kubectl | `/workspaces/.local/bin/kubectl` | Latest stable from `dl.k8s.io`. |
| code-server | `/workspaces/.local/bin/code-server` | Persistent standalone install; launched on port 8443 by `post-start.sh`. |
| tmux | system apt | Convenience. |
| zellij 0.44.3 | `/workspaces/bin/zellij` | Plus user config seeded from `.devcontainer/files/zellij/config.kdl` (never overwritten). |
| claude-discord-multisession | `/workspaces/claude-discord-multisession` | Cloned from upstream `github.com/danielfbm/claude-discord-multisession`, with local patches from `.devcontainer/files/claude-discord-multisession.patch` applied. |
| acp-kubeconfig-sync | `/workspaces/.local/bin/acp-kubeconfig-sync` | ACP login + per-cluster kubeconfig sync (`acp-kubeconfig-sync https://<host>/ --out-dir /workspaces/.kube/configs`). |

## Shell helpers

Appended to `/workspaces/.bashrc` between `# --- BEGIN devpod-alauda-dev managed` / `# --- END` markers. Edits inside that block are overwritten on the next post-create run; edit outside freely.

| Helper | What it does |
|---|---|
| `mac <cmd>` | Run `<cmd>` on the user's local machine via the reverse SSH tunnel `ssh mac` (alias must be set up in `~/.ssh/config`). |
| `cc` | Shortcut for `/workspaces/.local/bin/claude`. |

## Configuring secrets / internal addresses

Two per-user, per-environment things stay out of the repo:

### 1. `/workspaces/.claude/devpod.env`

The post-create script seeds this from `.devcontainer/files/devpod.env.example` if it's absent. Open it and fill in the values for your environment:

```sh
# Default credentials for acp-kubeconfig-sync
export ACP_DEFAULT_USER=<user>
export ACP_DEFAULT_PASS=<pass>
```

After editing, `source /workspaces/.claude/devpod.env` (or open a new shell) and run `acp-kubeconfig-sync https://<host>/ --dry-run` once to verify.

### 2. Other out-of-band files

| Path | Purpose |
|---|---|
| `/workspaces/.claude/edge.kubeconfig` | Long-lived Bearer token for an "edge" ACP. Format described in CLAUDE.md template. |
| `/workspaces/.claude/credentials.env` | Jira / Sonar / WeChat creds (sourced by bashrc). |
| `/workspaces/.claude/channels/discord/.env` | `DISCORD_BOT_TOKEN=...` for the discord multi-session plugin. Run `/discord:configure` inside a Claude Code session after dropping this in. |
| `/workspaces/.claude/env.alauda` | Jira/GitLab tokens; `~/.env.alauda` is linked to it on every post-create run. Copy it from the Mac the first time. |
| `/workspaces/.claude/gh/` | `gh` config dir (`~/.config/gh` links here), so `gh auth login` survives rebuilds. First time: `ssh mac '/opt/homebrew/bin/gh auth token' \| gh auth login --with-token`. |
| `/workspaces/.netrc` → `/workspaces/.claude/git-credentials` | HTTPS git tokens. Each `machine` in the netrc gets a `store` credential helper for its host, so pushes keep working when the devpod credential agent is gone. The store file is seeded from the netrc once; update both when a token rotates. |
| `/workspaces/.claude/glab-cli/` | `glab` config dir (`~/.config/glab-cli` links here). First time: `glab auth login --hostname <gitlab-host> --stdin`. |

## Claude Code hooks, skills and tools

`post-create.sh` runs `.devcontainer/files/claude/install.py`, which is safe to re-run. It overwrites its own hooks and tools, keeps skill files edited locally, and merges into `settings.json` without touching other settings.

| Item | Purpose |
|---|---|
| `pr-watch <mr-url>...` | Exits only when one of the given MRs needs attention, so one background run replaces timer polling and per-MR watchers. Merged MRs drop out; default timeout 24h. `--once` prints the status. The host comes from the URL; a Mac `glab` over `ssh` is the fallback. |
| `session-close <key>` | Closes a finished Discord-bound session: checks for unpushed commits and Jira close-out, then (with `--yes`) kills the zellij session, removes the binding (with a backup), the worktree, the scratchpad and the handoff's `## Temp files`, and archives the handoff. Dry run by default. |
| `mac-serve <file-or-dir>... [--name <slug>]` | Copies files to `mac:~/claude-work/serve/<slug>/`, renders `.md` to HTML and serves them on the Mac at `http://127.0.0.1:8765/`, so long docs are read in a browser instead of in chat. `--stop` stops the server. |
| `zellij-type <session> <text>` | Types a line into the Claude pane of a detached zellij session and presses Enter, then prints the pane's screen tail. Used by the Discord manager session to hand a task to a session it just launched; such sessions are not reachable by SendMessage. |
| `discord-reply-guard` (Stop) | Blocks ending a turn while the latest Discord message has no reply. |
| `prod-write-guard` (PreToolUse) | Blocks `kubectl`/`oc`/`helm` writes whose kubeconfig or context name has a `prod` or `prd` segment, in every permission mode, including through `ssh`, `bash -c` and shell heredocs. Use the `!` prefix to run one yourself. It cannot see inside scripts, `$(...)`, loop variables or direct API calls, so it is a guard rail, not a security boundary. |
| `compact-snapshot` (PreCompact, SessionStart) | Saves MR links and recent instructions before compaction and points the session to them afterwards. |
| `skill-usage-log` (PreToolUse) | Records skill use in `/workspaces/.claude/state/skill-usage.jsonl`. |
| `jira-dod` skill | Start-up, MR, acceptance and close-out steps for a ticket. |

It also defaults `autoCompactWindow` to 300000 and `bashOutputMaxChars` to 12000 when unset. Tests: `python3 -m unittest discover -s .devcontainer/files/claude/tests`.

## CLAUDE.md template

`.devcontainer/files/CLAUDE.md.template` is copied to `/workspaces/.claude/CLAUDE.md` only when that file does not already exist. To pull in template updates after first creation, diff the two manually.

## Tests

`.github/workflows/post-create-smoke.yml` runs on every PR touching `.devcontainer/**`. It spins up a container, runs `post-create.sh` cold, asserts the expected components are present, then re-runs to verify idempotency (managed bashrc block stays at exactly one occurrence, CLAUDE.md not overwritten, Go not re-downloaded).

**Container image** is resolved in this order:

1. `workflow_dispatch` input `base_image` — manual override when re-running from the Actions UI.
2. Repo variable `CI_BASE_IMAGE` — set under Settings → Variables → Actions (e.g. to an internal `build-harbor.alauda.cn/devcontainers/go:1.24` tag).
3. Default `mcr.microsoft.com/devcontainers/go:1.24` — public stand-in for the private harbor base.

For a private registry, also set secrets `CI_REGISTRY_USER` / `CI_REGISTRY_PASS` and uncomment the `credentials:` block in the workflow.

Codex is installed separately so a failed Codex download does not make the
DevPod post-create hook fail. The installer persists the CLI under
`/workspaces/.local` and uses `/workspaces/.codex` for configuration and
authentication.

## Usage

```bash
devpod up github.com/kycheng/devpod-alauda-dev
```

Install Codex inside the running DevPod when needed:

```bash
bash .devcontainer/install-codex.sh
```

The script is intentionally not called from `post-create.sh`. This keeps
workspace creation independent from Codex installation and makes the install
step easy to retry.
