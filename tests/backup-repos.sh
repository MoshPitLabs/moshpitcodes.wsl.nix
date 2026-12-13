#!/usr/bin/env bash
# Evaluate the service body with a local rsync and a disposable HOME and NAS.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture=$(mktemp -d)
trap 'rm -rf -- "$fixture"' EXIT
export HOME="$fixture/home" GIT_CONFIG_NOSYSTEM=1
export NAS="$fixture/nas" RSYNC_PREFIX
RSYNC_PREFIX=$(dirname "$(dirname "$(command -v rsync)")")
repo="$HOME/Code/project"
mkdir -p "$NAS" "$repo"
nix --extra-experimental-features nix-command eval --raw --impure --expr '
  (import ./modules/home/backup-repos.nix {
    host = "fixture";
    hostSettings.backup.nasBackupPath = builtins.getEnv "NAS";
    lib.mkIf = condition: value: assert condition; value;
    pkgs.rsync = builtins.getEnv "RSYNC_PREFIX";
    pkgs.writeShellScript = _: script: script;
  }).systemd.user.services.backup-repos.Service.ExecStart
' > "$fixture/backup"
backup() { bash "$fixture/backup" >/dev/null; }

git init -q -b main "$repo"
echo first > "$repo/tracked"
git -C "$repo" add tracked
git -C "$repo" -c user.name=Fixture -c user.email=test@example.org commit -qm first
git -C "$repo" branch result
echo second > "$repo/tracked"
git -C "$repo" -c user.name=Fixture -c user.email=test@example.org commit -qam second
head=$(git -C "$repo" rev-parse HEAD)
echo edited > "$repo/tracked"
echo draft > "$repo/untracked"
touch "$repo/secrets.nix"
backup || true
[[ ! -e "$NAS/fixture" && ! -e "$NAS/.backup-repos-history" ]]
touch "$NAS/.moshpit-backup-target"
backup
mv "$HOME/Code" "$fixture/offline"
restored="$fixture/restored"
cp -a "$NAS/fixture/project" "$restored"
git -C "$restored" fsck --full
[[ $(git -C "$restored" rev-parse HEAD) == "$head" ]]
[[ $(git -C "$restored" show result:tracked) == first ]]
[[ $(cat "$restored/tracked") == edited && $(cat "$restored/untracked") == draft ]]
[[ ! -e "$restored/secrets.nix" ]]
mv "$fixture/offline" "$HOME/Code"
rm "$repo/untracked"
echo update > "$repo/tracked"
touch -r "$restored/tracked" "$repo/tracked"
backup
history="$NAS/.backup-repos-history/fixture"
[[ ! -e "$NAS/fixture/project/untracked" ]]
cmp "$restored/untracked" "$history"/*/project/untracked
cmp "$restored/tracked" "$history"/*/project/tracked
cmp "$repo/tracked" "$NAS/fixture/project/tracked"
mkdir "$history/unrelated"
for ((i = 0; i < 14; i++)); do backup; done
versions=("$history"/*Z)
[[ ${#versions[@]} == 14 && -d "$history/unrelated" ]]
! compgen -G "$history/*/project/untracked" >/dev/null || exit 1
