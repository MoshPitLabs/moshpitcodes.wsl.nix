# Configuration Guide

This guide covers the WSL-specific parts of the `moshpitcodes.wsl.nix`
configuration and how to customize it.

## Layout

```
flake.nix            # inputs, host settings and WSL system
hosts/wsl/           # single WSL host (hostname + stateVersion + optional NAS modules)
modules/core/        # system-level: nix, wsl, system (locale/tz), user, tailscale,
                     # docker, nas-mount/samba, and a minimal root bootstrap package set
modules/home/        # Home Manager: shell, zsh, editor, agents, theme, and ALL
                     # user-facing packages (dev.nix, packages.nix, language-servers.nix)
overlays/            # local package overlays (terraform, cpplint,
                     # switch-to-configuration)
justfile             # repo tasks: rebuild / test / build / update / fmt / lint / check
secrets/wsl.yaml     # encrypted SOPS data
```

## Package ownership

`modules/core/packages.nix` deliberately contains only a small root-usable
bootstrap set (git, vim, curl, ...). Every user-facing tool lives exactly once
in home-manager:

- `modules/home/dev.nix` — dev/DevOps toolchain (go, rust via rustup, k8s, terraform, ...)
- `modules/home/packages.nix` — general CLI tools and terminal extras
- `modules/home/language-servers.nix` — LSP servers, formatters, linters per language

To add or remove a tool, touch the one matching file above.

## Theme (`modules/home/theme.nix`)

The Everforest palette is defined once and exposed to all home modules as the
`palette` module argument. btop, fzf, lazygit, and nvim consume it — switching
themes means editing this single file.

## WSL integration (`modules/core/wsl.nix`)

WSL networking is self-contained here: it sets `wslConf.network.generateHosts`
and `generateResolvConf` so the WSL-managed `/etc/hosts` and `/etc/resolv.conf`
are used. The upstream `network.nix` (NetworkManager + custom nameservers) is
**intentionally excluded** because it conflicts with this WSL networking model.

Other WSL settings (interop, systemd, `useWindowsDriver`) are configured via the
`nixos-wsl` flake input's `nixosModules.default`. Tune them in
`hosts/wsl/default.nix` or `modules/core/wsl.nix`.

## Tailscale & T3 Code HTTPS (`modules/core/tailscale.nix`)

`services.tailscale` runs natively inside WSL with `--operator=<username>` and
`permitCertUid` set so the user-level T3 Code service can publish itself over
Tailscale Serve HTTPS (`T3CODE_TAILSCALE_SERVE=true` in `~/.t3/service.env` and
`--tailscale-serve` on the fallback `t3.service`).

Authentication remains interactive: after the first rebuild, enable **MagicDNS**
and **HTTPS Certificates** in the Tailscale admin console (`DNS` settings), sign
in with `sudo tailscale up --operator="$USER"` (or run
`sudo systemctl start tailscaled-set.service` after `sudo tailscale login`), and
restart the T3 service (`t3 service restart` / `t3-restart`).

## System polish (`modules/core/system.nix`)

Portable system settings ported from upstream, minus anything already owned by
`nix.nix`, `flake.nix` (`allowUnfree`), or `hosts/wsl/default.nix`
(`stateVersion`):

- `time.timeZone` (default `Europe/Berlin`)
- `i18n.defaultLocale` + `extraLocaleSettings` (default `en_US.UTF-8`)
- `console.keyMap` (default `de`)

Adjust these to your locale in `modules/core/system.nix`.

## Shell (`modules/home/zsh/`)

A full zsh setup with FZF-Tab, history settings, completion init, and
WSL-specific fixes (mouse-tracking guard under `WSL_DISTRO_NAME`, GPG_TTY,
SSH key auto-load). `direnv` and `zoxide` live here too.

Notable aliases (repo-aware for this WSL repo):

- `cdnix` - `cd ~/Code/MoshPitLabs/moshpitcodes.wsl.nix`
- `ns` changes to the checkout and rebuilds. `rebuild` uses the current directory.
- `winhome` - `cd /mnt/c/Users`

The repo `justfile` provides the same operations outside zsh:
`just rebuild` / `test` / `build` / `update` / `fmt` / `lint` / `check`.

## Editor (nvf)

`modules/home/nvim.nix` enables `nvf` (a Neovim distribution) via the `nvf`
flake input. `vimAlias`/`viAlias` provide `nvim`/`vi`; nvf supplies the neovim
package itself (plain `vim` in `modules/core/packages.nix` is only the root
bootstrap fallback).

Language enablement is synchronized with `modules/home/language-servers.nix`
through the `_module.args.lspLanguages` arg — change a language flag in
`language-servers.nix` and both the LSP servers and the nvf language module
update together.

## Secrets

See [SECRETS.md](../SECRETS.md) for age key recovery and editing credentials.

## Coding agents (`modules/home/coding-agents/`)

Claude Code, Codex, Kilo, Kiro, OpenCode, Pi, Antigravity, agent-browser (Playwright), and
T3 Code (a web GUI over the CLI agents — `t3`, no key of its own).
Shells and the T3 service load nonempty API keys from `/run/secrets/apiKeys`.
Existing environment overrides take precedence. Remove an agent from the
`imports` list of `coding-agents/default.nix`.

### Writable agent settings

Home Manager merges Nix defaults into Claude Code's `~/.claude/settings.json`
and the global JSON files listed below for OpenCode, Kilo, Kiro, Pi and
Antigravity. Agents can save personal settings and servers between rebuilds.
Nix wins for declared keys and arrays, except that Kilo keeps additional
plugins. Kilo's separate `kilo.jsonc` stays untouched.

The first activation records the Nix defaults under
`$XDG_STATE_HOME/home-manager/agent-defaults` (normally in `~/.local/state`).
Later activations use that snapshot to remove retired defaults, including
entire MCP entries for retired servers. Keep personal servers under distinct
names. Invalid JSON stops activation and leaves the affected file intact.

### MCP servers

`coding-agents/mcp-servers.nix` is the single source of truth: plain data, not a
module. Each agent module imports it and renders it into that agent's own
format, so a server is declared once and reaches every agent. No shared MCP
servers are configured by default (`mcp-servers.nix` and `mcp-stdio-servers.nix`
are both empty).

| Agent | Global configuration surface |
| --- | --- |
| Claude Code | `~/.claude/skills/mcp-servers/.mcp.json`, loaded as the personal `mcp-servers` skills-directory plugin |
| Codex | `-c mcp_servers.<name>.url=…` in the wrapper; its mutable `~/.codex/config.toml` stays writable |
| OpenCode (v2) | `~/.config/opencode/opencode.json`, under `mcp.servers` |
| Kilo | `~/.config/kilo/kilo.json`, under `mcp` |
| Kiro | `~/.kiro/settings/mcp.json`, under `mcpServers` |
| Pi | `~/.pi/agent/mcp.json`, under `mcpServers` (built-in MCP support in the current `@earendil-works/pi-coding-agent`) |
| Antigravity CLI | `~/.gemini/config/mcp_config.json`, under `mcpServers` with `serverUrl` |

T3 Code uses the configuration of the underlying CLI agent. `agent-browser` is
an automation tool, not an MCP client, so it needs no server configuration.

Authentication is deliberately **not** declarative. The Nix store is
world-readable, so no token belongs in any file here. When you add a remote
OAuth server, each harness requires a one-time browser-based login with
credentials stored outside these Home Manager files:

```bash
# After adding a server and rebuilding, authenticate the harnesses you use:
codex mcp login <name>
opencode mcp auth <name>
kilo mcp auth <name>
pi mcp login <name>
```

For Claude Code, open `/mcp` inside a session and authenticate the server
provided by the `mcp-servers` plugin (plugin server names are namespaced).
For Kiro, use `/mcp` and its authentication action (`/mcp auth` to retry).
For Antigravity, use `/mcp` and follow the server's authorization prompt.

Adding a server means one entry in `mcp-servers.nix` and a rebuild — all seven
harnesses consume the shared list (stdio servers go in `mcp-stdio-servers.nix`
instead and reach six agents, not Kiro). Home Manager owns the generated JSON
files; make server changes here, rather than using CLI add/remove commands or UI
config editing on those files. OAuth login remains interactive and writable.
If a target file already exists outside Home Manager, merge its custom entries
into the Nix configuration and move the old file aside before activating;
these new declarations deliberately do not force-overwrite existing files.

## NAS mount (`modules/core/nas-mount.nix`, `modules/core/samba.nix`)

The UGREEN NAS is mounted lazily at `/mnt/ugreen-nas` via CIFS, ported from the
upstream `moshpitcodes.nix` desktop/laptop hosts. The mount uses
`noauto` + `x-systemd.automount` + `_netdev` + `nofail`, so it only mounts on
first access and never blocks WSL boot when the network or NAS is unavailable.
sops-nix renders the root-only credentials file at
`/run/secrets/rendered/samba-credentials`. Set the host and share in
`hosts/wsl/settings.json` and edit the encrypted Samba fields with `just secrets`.

## NAS-dependent modules

- `modules/home/gpg.nix` - copies a backed-up `.gnupg` directory on activation.
  Active only when `hostSettings.gpgDir` is set.
- `modules/home/backup-repos.nix` - daily `~/Code` rsync to a NAS path
  with a systemd user service + timer. Active only when
  `hostSettings.backup.nasBackupPath` is non-empty. The `rsync --delete` run is
  guarded by a safety marker. Verify the NAS is mounted and the target is
  correct before running `touch <nasBackupPath>/.moshpit-backup-target` once.

A missing `~/Code` or marker fails the service with exit 78 and suppresses
automatic retries. An unavailable NAS path exits with 75. Systemd retries
that and other operational failures after five minutes, allowing three
starts per hour including manual starts. The daily timer remains enabled.
After correcting a problem, use `systemctl --user reset-failed backup-repos.service`
to clear the start limit if needed, then run `backup-repos-now`.

`backup-repos-status` and the log at `~/.local/state/backup-repos.log` warn
when no success has been recorded or the last success is at least 48 hours
old. The log checks freshness at the start of each attempt. The status
command checks it on demand, even if the timer stopped. Only a successful
sync updates `~/.local/state/backup-repos.last-success` on the local machine.

Keep the restore and backup settings consistent with the NAS mount in `hosts/wsl/settings.json`.

### Repository recovery

The latest mirror is `<nasBackupPath>/<host>/`. Copy a project into a fresh
directory before inspecting it. For example, with `root` set to the configured
NAS path and `host` set to the machine name used by the module, run

```bash
mkdir "$HOME/recovered-project"
rsync -rlt "$root/$host/project/" "$HOME/recovered-project/"
git -C "$HOME/recovered-project" fsck --full
git -C "$HOME/recovered-project" status
```

Ordinary repositories include the full `.git` directory, unpushed commits,
working edits and untracked files. External Git directories and object stores
outside `~/Code` must be backed up separately. Working-tree exclusions include
`secrets.nix`, `node_modules/`, `target/`, `.direnv/` and `result`. Git history
can still contain committed secrets. Restrict NAS access accordingly and allow
space for Git objects. Checksums require reading both copies on each run.

For a deleted or overwritten file, look under
`<nasBackupPath>/.backup-repos-history/<host>/<UTC timestamp>/` for its path
relative to `~/Code`, such as `project/untracked`. Copy the desired version
into the recovery directory. Each run saves only files displaced from the
mirror. After a successful sync, the newest 14 run directories remain,
including empty runs and any partial runs. These are not full snapshots.

Run `bash tests/backup-repos.sh` from the repository root to exercise a restore
using disposable local directories without activating the service.

## Overlays

`overlays/default.nix` aggregates local package overlays:

- `terraform` — pins an official binary release ahead of nixpkgs; delete once
  nixpkgs catches up
- `cpplint` — skips a broken upstream test suite
- `switch-to-configuration` — WSL DBus fix for `switch-to-configuration-ng`
