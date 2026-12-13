{
  hostSettings,
  lib,
  ...
}:
let
  sshKeys = hostSettings.sshKeys or { };
in
{
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings."github.com" = {
      HostName = "github.com";
      User = "git";
      # Noninteractive clients may not inherit SSH_AUTH_SOCK. %i is the local UID.
      IdentityAgent = "/run/user/%i/ssh-agent";
      IdentityFile = "~/.ssh/id_ed25519_github";
      IdentitiesOnly = "yes";
    };
    settings."*" = {
      AddKeysToAgent = "yes";
      ServerAliveInterval = 60;
      ServerAliveCountMax = 3;
    };
  };

  services.ssh-agent.enable = true;

  home.activation.copySSHKeys = lib.mkIf (sshKeys ? sourceDir && sshKeys ? keys) (
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      (
        set -e
        sourceDir=${lib.escapeShellArg sshKeys.sourceDir}
        dest="$HOME/.ssh"
        if [[ -n "''${DRY_RUN:-}" || ! -d "$sourceDir" || -L "$sourceDir" || -L "$dest" ]]; then
          exit 0
        fi

        umask 077
        install -d -m 0700 -- "$dest"
        for key in ${lib.escapeShellArgs sshKeys.keys}; do
          # Bootstrap whole pairs only. Even a dangling link reserves the name.
          if [[ -z "$key" || "$key" == */* ||
                -e "$dest/$key" || -L "$dest/$key" ||
                -e "$dest/$key.pub" || -L "$dest/$key.pub" ]]; then
            continue
          fi
          if [[ ! -f "$sourceDir/$key" || -L "$sourceDir/$key" ||
                ! -f "$sourceDir/$key.pub" || -L "$sourceDir/$key.pub" ]]; then
            continue
          fi

          # Set modes before publishing. ln -T never replaces a concurrent creation.
          stage=$(mktemp -d "$dest/.bootstrap.XXXXXXXX")
          trap 'rm -rf -- "$stage"' EXIT
          install -m 0600 -- "$sourceDir/$key" "$stage/private"
          install -m 0644 -- "$sourceDir/$key.pub" "$stage/public"
          ln -T -- "$stage/private" "$dest/$key"
          ln -T -- "$stage/public" "$dest/$key.pub"
          rm -rf -- "$stage"
          trap - EXIT
        done
      )
    ''
  );
}
