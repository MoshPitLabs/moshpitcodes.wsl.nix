# Installation Guide

> [!CAUTION]
> Customizing system configurations may lead to unforeseen effects and potentially
> disrupt your system's standard operations. You **must** examine the configuration
> details and adjust them to your requirements before proceeding.

## Prerequisites

- Windows 10/11 with WSL2 enabled
- Basic familiarity with the command line

## 1. Install NixOS-WSL

Install the NixOS-WSL distribution into WSL. The upstream project ships a
prebuilt tarball import; see the
[NixOS-WSL README](https://github.com/nix-community/NixOS-WSL) for the current
commands. In short:

```powershell
# In an elevated PowerShell (Windows)
wsl --install --from-file nixos.wsl
wsl -d NixOS
```

This imports a NixOS rootfs into WSL2 and boots it once with a default
configuration.

## 2. Clone the Repository

From inside the running NixOS-WSL instance:

```bash
nix-shell -p git --run "git clone https://github.com/MoshPitLabs/moshpitcodes.wsl.nix ~/Code/MoshPitLabs/moshpitcodes.wsl.nix"
cd ~/Code/MoshPitLabs/moshpitcodes.wsl.nix
```

## 3. Configure Secrets

Review `hosts/wsl/settings.json` for the username, NAS and backup paths.
Restore the age key using [the secrets guide](../SECRETS.md) before activation.
The private key must be accessible independently of the NAS.

## 4. Apply the Configuration

Run from the repository root.

```bash
sudo nixos-rebuild switch --flake .#wsl
# or, once available:
just rebuild      # via the repo justfile
rebuild           # zsh alias
```

## 5. (Re)start the WSL instance

After the first successful rebuild, restart the distro so the new
`/etc/wsl.conf` and systemd settings take effect:

```powershell
wsl --terminate NixOS
wsl -d NixOS
```

## Next Steps

- [Configuration Guide](configuration.md) - Customize your WSL setup
- [Development Shells](development-shells.md) - Set up dev environments
