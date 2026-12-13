#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
export HOME="$fixture" PATH="$fixture/bin:$PATH"
mkdir "$HOME/bin"
# Evaluate the module without building packages or contacting a user manager.
nix-instantiate --eval --strict --json --expr '
  let
    module = import ./modules/home/backup-repos.nix {
      host = "test";
      hostSettings.backup.nasBackupPath = builtins.getEnv "HOME" + "/nas";
      lib.mkIf = enabled: value: assert enabled; value;
      pkgs.writeShellScript = name: script: script;
      pkgs.rsync = builtins.getEnv "HOME";
    };
    unit = module.systemd.user.services.backup-repos;
  in assert unit.Unit.StartLimitBurst == 3 && unit.Unit.StartLimitIntervalSec == "1h";
     assert unit.Service.Restart == "on-failure" && unit.Service.RestartSec == "5min";
     assert unit.Service.RestartPreventExitStatus == "78";
     { backup = unit.Service.ExecStart; status = module.programs.zsh.shellAliases.backup-repos-status; }
' > "$HOME/scripts.json"
for script in backup status; do
  jq -er ".$script" "$HOME/scripts.json" > "$HOME/$script"
done
printf '#!/usr/bin/env bash\nexit 0\n' > "$HOME/bin/systemctl"
cat > "$HOME/bin/rsync" <<'STUB'
#!/usr/bin/env bash
touch "$HOME/called"
exit "${SYNC_RESULT:-0}"
STUB
chmod +x "$HOME"/bin/*
stamp="$HOME/.local/state/backup-repos.last-success"
expect_exit() {
  local result=0
  bash "$HOME/backup" > "$HOME/output" || result=$?
  [[ $result == "$1" ]]
}
expect_exit 78
mkdir "$HOME/Code"
expect_exit 75
mkdir "$HOME/nas"
expect_exit 78
[[ ! -e $HOME/nas/test && ! -e $HOME/called && ! -e $stamp ]]
bash "$HOME/status" | grep -F 'No successful backup recorded'
touch "$HOME/nas/.moshpit-backup-target"
expect_exit 0
[[ -e $HOME/called && -f $stamp ]]
touch -d '49 hours ago' "$stamp"
before=$(stat -c %Y "$stamp")
SYNC_RESULT=23 expect_exit 23
[[ $(stat -c %Y "$stamp") == "$before" ]]
grep -F 'Backup stale' "$HOME/output"
bash "$HOME/status" | grep -F 'Backup stale'
expect_exit 0
bash "$HOME/status" | grep -F 'Last successful backup'
