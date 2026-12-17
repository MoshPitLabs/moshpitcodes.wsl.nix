# T3 Code - minimal web GUI that drives existing CLI coding agents
# (Codex, Claude Code, OpenCode). It is not itself an agent and has no API key
# of its own; it wraps the agents already provided by this directory, which
# pick up their keys from the environment.
# Runs via npx -y so it always resolves the latest release without a network
# fetch at activation time. `t3` serves a web UI on http://localhost:3773
# (opens fine in the Windows browser under WSL) and exposes it over HTTPS on
# the tailnet via Tailscale Serve (`--tailscale-serve` / `T3CODE_TAILSCALE_SERVE`).
# A systemd user service keeps the server running in the background
# (t3-status / t3-logs / t3-restart), deferring to `t3code.service` when
# installed via `t3 up` / `t3 service install`.
# https://github.com/pingdotgg/t3code
{ lib, pkgs, ... }:
let
  t3 = pkgs.writeShellScriptBin "t3" ''
    ${builtins.readFile ./agent-env.sh}
    exec ${pkgs.nodejs}/bin/npx -y t3@latest "$@"
  '';

  ensureT3ServiceEnv = pkgs.writeShellScript "ensure-t3-service-env" ''
    set -euo pipefail
    env_file="$HOME/.t3/service.env"
    ${pkgs.coreutils}/bin/mkdir -p "$HOME/.t3"
    if [ -f "$env_file" ]; then
      if ${pkgs.gnugrep}/bin/grep -q '^T3CODE_TAILSCALE_SERVE=' "$env_file"; then
        ${pkgs.gnused}/bin/sed -i 's/^T3CODE_TAILSCALE_SERVE=.*/T3CODE_TAILSCALE_SERVE=true/' "$env_file"
      else
        if [ -s "$env_file" ] && [ -n "$(${pkgs.coreutils}/bin/tail -c 1 "$env_file")" ]; then
          printf '\n' >> "$env_file"
        fi
        printf 'T3CODE_TAILSCALE_SERVE=true\n' >> "$env_file"
      fi
    else
      printf 'T3CODE_TAILSCALE_SERVE=true\n' > "$env_file"
    fi
  '';
in
{
  home.packages = [ t3 ];

  # Keep `~/.t3/service.env` writable for `t3 up` while ensuring Tailscale
  # Serve HTTPS stays enabled for the `t3code.service` boot launcher.
  home.activation.t3ServiceEnv = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${ensureT3ServiceEnv}
  '';

  # `serve` is the headless variant of `start`: it never tries to open a browser.
  # systemd user services get a minimal PATH, so list where the agents t3 drives
  # live (claude installs to ~/.local/bin; the rest come from the user profile).
  # Skip starting this fallback unit when `t3 up` / `t3 service install` owns
  # `~/.config/systemd/user/t3code.service`.
  systemd.user.services.t3 = {
    Unit = {
      Description = "T3 Code server";
      After = [ "network-online.target" ];
      ConditionPathExists = "!%h/.config/systemd/user/t3code.service";
    };

    Service = {
      ExecStart = "${t3}/bin/t3 serve --tailscale-serve";
      Environment = "PATH=${
        lib.makeBinPath [
          pkgs.nodejs
          pkgs.git
          pkgs.bash
          pkgs.coreutils
        ]
      }:%h/.local/bin:/etc/profiles/per-user/%u/bin:/run/current-system/sw/bin";
      Restart = "on-failure";
      RestartSec = "10s";
    };

    Install.WantedBy = [ "default.target" ];
  };

  programs.zsh.shellAliases = {
    t3-status = ''systemctl --user status "$([ -f "$HOME/.config/systemd/user/t3code.service" ] && echo t3code.service || echo t3.service)"'';
    t3-logs = ''if [ -f "$HOME/.config/systemd/user/t3code.service" ]; then tail -f "$HOME/.t3/userdata/logs/boot-service.log"; else journalctl --user -u t3.service -f; fi'';
    t3-restart = ''systemctl --user restart "$([ -f "$HOME/.config/systemd/user/t3code.service" ] && echo t3code.service || echo t3.service)"'';
  };
}
