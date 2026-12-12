{
  imports = [
    ../../modules/core
    ../../modules/core/nas-mount.nix
    ../../modules/core/samba.nix
  ];

  networking.hostName = "nixos-wsl";

  # Share the four WSL CPUs between two concurrent builds.
  nix.settings = {
    max-jobs = 2;
    cores = 2;
  };

  system.stateVersion = "25.05";
}
