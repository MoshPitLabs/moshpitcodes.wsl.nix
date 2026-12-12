# Repo tasks. Run `just` to list them.

default:
    @just --list

# Switch to the new configuration
rebuild:
    sudo nixos-rebuild switch --flake .#wsl

# Build and activate, but don't add a boot entry
test:
    sudo nixos-rebuild test --flake .#wsl

# Build without activating (result symlink)
build:
    nix build .#nixosConfigurations.wsl.config.system.build.toplevel

# Update all flake inputs
update:
    nix flake update

# Format all Nix files
fmt:
    nix fmt .

# Lint Nix sources (statix + deadnix)
lint:
    statix check .
    deadnix .

# Evaluate all flake outputs
check:
    nix flake check

# Edit the encrypted WSL secrets as your own user
secrets:
    SOPS_AGE_KEY_CMD='sudo cat /var/lib/sops-nix/key.txt' nix run .#sops -- edit secrets/wsl.yaml || test "$?" -eq 200
