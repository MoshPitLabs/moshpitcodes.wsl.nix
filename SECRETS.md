# WSL secrets

The flake reads public host settings from [settings.json](hosts/wsl/settings.json).
Credentials live in [secrets/wsl.yaml](secrets/wsl.yaml), encrypted for the age
recipient in [.sops.yaml](.sops.yaml). Builds and CI need only the ciphertext.
Activation needs the matching private key.

## Recovery

Back up `/var/lib/sops-nix/key.txt` in a secure location outside WSL before
unregistering or reinstalling the distro. Keep a copy that can be retrieved
without mounting the NAS. Never put the private key in the checkout.

On a replacement machine, restore the original key before the first switch.
For a fresh clone, run these commands from the repository root with the
backup path adjusted to your secure source.

```bash
sudo install -d -m 0700 /var/lib/sops-nix
sudo install -o root -g root -m 0600 /path/to/backup/key.txt /var/lib/sops-nix/key.txt
nix develop
SOPS_AGE_KEY_CMD='sudo cat /var/lib/sops-nix/key.txt' sops decrypt secrets/wsl.yaml >/dev/null
just rebuild
```

Generating a new key cannot recover existing ciphertext. A separate installation
with a new recipient needs its own encrypted file and matching creation rule.

## Editing

Run `just secrets` from the checkout. It uses the flake’s pinned SOPS even
before activation. The editor runs as your user. SOPS
uses sudo to read the root-owned age key. Save, review the encrypted diff,
and run `just rebuild`. Open a fresh shell and restart T3 when convenient
to pick up changed keys. Restarting T3 disconnects active clients.

Keep these YAML fields, including empty strings for unused API keys.

| Field | Consumer |
| --- | --- |
| `samba.username`, `samba.password`, `samba.domain` | Root-only CIFS credential template |
| `gitEmail` | User-owned Git config include |
| `apiKeys.anthropic` | `ANTHROPIC_API_KEY` |
| `apiKeys.openai` | `OPENAI_API_KEY` |
| `apiKeys.openrouter` | `OPENROUTER_API_KEY` |

Use single-line credentials and a plain Git email address. Shells and T3
preserve existing nonempty environment variables. Empty keys leave native
agent authentication available. SSH, GPG and GitHub CLI restoration still
use the NAS paths in the host settings.

## Migration from the local file

The old ignored `secrets.nix` is no longer read. Retain it only until the
new deployment and key backup have been verified. Earlier Nix generations,
the old Samba credential file under `/root/.secrets` and earlier backups
can retain plaintext. Rotate previously embedded credentials after migration.
