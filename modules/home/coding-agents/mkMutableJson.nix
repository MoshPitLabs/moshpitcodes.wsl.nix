{ pkgs, lib }:
path: settings:
let
  defaults = pkgs.writeText "agent-defaults.json" (builtins.toJSON settings);
in
# Let Home Manager retire old home.file links before creating regular files.
lib.hm.dag.entryAfter [ "linkGeneration" ] ''
  run ${pkgs.python3}/bin/python3 ${./mutable-json.py} ${lib.escapeShellArg path} ${defaults}
''
