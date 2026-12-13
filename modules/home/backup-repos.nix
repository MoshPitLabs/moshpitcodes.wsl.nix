# Automated NAS backup service for ~/Code
{
  pkgs,
  lib,
  hostSettings,
  host,
  ...
}:
let
  backupPath = hostSettings.backup.nasBackupPath or "";
  hasBackupPath = backupPath != "";
  freshness = ''
    stamp="$HOME/.local/state/backup-repos.last-success"
    if last=$(date -r "$stamp" +%s 2>/dev/null); then
      age=$(( $(date +%s) - last ))
      if (( age >= 48 * 3600 )); then
        log "WARNING: Backup stale. Last success $(date -r "$stamp" -Is)"
      else
        log "Last successful backup: $(date -r "$stamp" -Is)"
      fi
    else
      log "WARNING: No successful backup recorded"
    fi
  '';
  status = pkgs.writeShellScript "backup-repos-status" ''
    log() { echo "$*"; }
    ${freshness}
    exec systemctl --user status backup-repos.service
  '';
in
{
  # Only enable if backup path is configured
  systemd.user.services.backup-repos = lib.mkIf hasBackupPath {
    Unit = {
      Description = "Backup Code repositories to NAS";
      After = [ "default.target" ];
      StartLimitIntervalSec = "1h";
      StartLimitBurst = 3;
    };

    Service = {
      Type = "oneshot";
      ExecStart = pkgs.writeShellScript "backup-repos" ''
        set -euo pipefail
        LOG="$HOME/.local/state/backup-repos.log"
        mkdir -p "$(dirname "$LOG")"

        log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG"; }

        ${freshness}

        SOURCE="$HOME/Code/"
        DEST="${backupPath}/${host}"

        # Pre-flight checks
        if [ ! -d "$SOURCE" ]; then
          log "ERROR: Source directory $SOURCE does not exist"
          exit 78
        fi

        # Check parent directory (the configured backup path)
        if [ ! -d "${backupPath}" ]; then
          log "ERROR: Destination ${backupPath} not available (NAS not mounted?)."
          exit 75
        fi

        # Safety sentinel: refuse the destructive rsync --delete unless the
        # configured backup root has been explicitly marked as a target. Create
        # it once with: touch <nasBackupPath>/.moshpit-backup-target
        if [ ! -f "${backupPath}/.moshpit-backup-target" ]; then
          log "ERROR: safety marker ${backupPath}/.moshpit-backup-target missing. Refusing destructive sync. Create the marker to enable backups."
          exit 78
        fi

        # Create destination subdirectory if needed
        mkdir -p "$DEST"

        # Keep displaced files outside the mirror so --delete cannot reach them.
        history="${backupPath}/.backup-repos-history/${host}"
        mkdir -p "$history"
        version="$history/$(date -u +%Y%m%dT%H%M%S%NZ)"
        mkdir "$version"

        log "Starting backup: $SOURCE -> $DEST"

        ${pkgs.rsync}/bin/rsync -rltv --checksum --delete --backup-dir="$version" \
          --no-perms --no-owner --no-group \
          --chmod=D755,F644 \
          --include='.git/***' \
          --exclude='secrets.nix' \
          --exclude='node_modules/' \
          --exclude='target/' \
          --exclude='.direnv/' \
          --exclude='result' \
          --temp-dir=/tmp \
          "$SOURCE" "$DEST/" 2>&1 | tee -a "$LOG"

        # Only prune our own timestamped directories after a successful sync.
        versions=()
        for dir in "$history"/*; do
          if [[ -d "$dir" && ! -L "$dir" && ''${dir##*/} =~ ^[0-9]{8}T[0-9]{15}Z$ ]]; then
            versions+=("$dir")
          fi
        done
        for ((i = 0; i < ''${#versions[@]} - 14; i++)); do
          rm -rf -- "''${versions[i]}"
        done

        touch "$stamp"
        log "Backup completed successfully"
      '';

      Restart = "on-failure";
      RestartPreventExitStatus = "78"; # EX_CONFIG requires manual correction
      RestartSec = "5min";
    };
  };

  systemd.user.timers.backup-repos = lib.mkIf hasBackupPath {
    Unit.Description = "Daily Code backup timer";

    Timer = {
      OnCalendar = "daily";
      Persistent = true;
      RandomizedDelaySec = "10min";
    };

    Install.WantedBy = [ "timers.target" ];
  };

  # Shell aliases for backup management
  programs.zsh.shellAliases = lib.mkIf hasBackupPath {
    backup-repos-now = "systemctl --user start backup-repos.service";
    backup-repos-status = "${status}";
    backup-repos-logs = "tail -50 ~/.local/state/backup-repos.log";
    backup-repos-timer = "systemctl --user list-timers backup-repos.timer";
  };
}
