"""Reconcile writable agent settings with the last and current Nix defaults."""

import json
import os
from pathlib import Path
import sys
import tempfile


def read_object(path):
    if path.is_symlink():
        raise ValueError(f"Refusing to replace symlink: {path}")
    if not path.exists():
        return {}
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as error:
        raise ValueError(f"Invalid JSON in {path}: {error}") from error
    if not isinstance(value, dict):
        raise ValueError(f"Expected a JSON object in {path}")
    return value


def write_object(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    data = json.dumps(value, indent=2, allow_nan=False) + "\n"
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        try:
            tmp.write(data.encode("utf-8"))
            tmp.close()
            os.replace(tmp.name, path)
        finally:
            Path(tmp.name).unlink(missing_ok=True)


def merge(current, previous, desired, path=()):
    # Commands, arguments and permission lists must match Nix exactly.
    # Plugin lists also contain independent installations made by the user.
    if path == ("plugin",) and isinstance(current, list):
        plugins = list(desired)
        for item in current:
            if item not in previous and item not in plugins:
                plugins.append(item)
        return plugins
    if not isinstance(desired, dict):
        return desired

    result = dict(current) if isinstance(current, dict) else {}
    old = previous if isinstance(previous, dict) else {}
    for key in old.keys() - desired.keys():
        # A retired server is one unit, including any locally added fields.
        if path in (("mcpServers",), ("mcp", "servers"), ("mcp",)):
            result.pop(key, None)
        elif isinstance(old[key], dict) and isinstance(result.get(key), dict):
            remaining = merge(result[key], old[key], {}, path + (key,))
            if remaining:
                result[key] = remaining
            else:
                result.pop(key)
        elif key == "plugin" and isinstance(result.get(key), list):
            result[key] = merge(result[key], old[key], [], path + (key,))
        else:
            result.pop(key, None)
    for key, value in desired.items():
        result[key] = merge(result.get(key), old.get(key, []), value, path + (key,))
    return result


def main(relative, defaults):
    target = Path.home() / relative
    state = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
    snapshot = state / "home-manager/agent-defaults" / relative
    desired = read_object(Path(defaults))
    previous = read_object(snapshot)
    current = read_object(target)
    result = merge(current, previous, desired)
    if not target.exists() or result != current:
        write_object(target, result)
    # Store only declarative values, never local credentials or preferences.
    if not snapshot.exists() or previous != desired:
        write_object(snapshot, desired)


if __name__ == "__main__":
    main(*sys.argv[1:])
