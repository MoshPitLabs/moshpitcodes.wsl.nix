{ config, pkgs, ... }:
{
  boot.supportedFilesystems = [ "cifs" ];
  environment.systemPackages = [ pkgs.cifs-utils ];
  systemd.tmpfiles.rules = [ "d /mnt/ugreen-nas 0755 root root -" ];

  sops = {
    secrets = {
      "samba/username" = { };
      "samba/password" = { };
      "samba/domain" = { };
    };

    templates."samba-credentials" = {
      mode = "0400";
      content = ''
        username=${config.sops.placeholder."samba/username"}
        password=${config.sops.placeholder."samba/password"}
        domain=${config.sops.placeholder."samba/domain"}
      '';
    };
  };
}
