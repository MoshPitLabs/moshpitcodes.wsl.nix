# CIFS/SMB NAS mount for UGREEN NAS
# The `noauto` + `x-systemd.automount` + `_netdev` + `nofail` options make
# this safe under WSL: it mounts lazily on first access and never blocks boot
# when the network/NAS is unavailable.
# Inert unless hostSettings defines a `nas` block (host + share).
{
  config,
  lib,
  hostSettings,
  ...
}:
{
  fileSystems."/mnt/ugreen-nas" = lib.mkIf (hostSettings ? nas) {
    device = "//${hostSettings.nas.host}/${hostSettings.nas.share}";
    fsType = "cifs";
    options = [
      "credentials=${config.sops.templates."samba-credentials".path}"
      "sec=ntlmssp"
      "uid=1000"
      "gid=100"
      "file_mode=0755"
      "dir_mode=0755"
      "x-systemd.automount"
      "x-systemd.idle-timeout=300"
      "x-systemd.mount-timeout=30"
      "x-systemd.requires=network-online.target"
      "noauto"
      "vers=3.0"
      "cache=strict"
      "nounix"
      "rsize=130048"
      "wsize=130048"
      "_netdev"
      "nofail"
    ];
  };
}
