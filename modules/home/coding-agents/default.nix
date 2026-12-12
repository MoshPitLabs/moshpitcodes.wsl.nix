{
  imports = [
    ./agent-browser.nix
    ./antigravity.nix
    ./claude-code.nix
    ./codex.nix
    ./grok.nix
    ./kilo-code.nix
    ./kiro-code.nix
    ./opencode.nix
    ./pi-mono.nix
    ./t3code.nix
  ];

  # Read optional credentials only at runtime, preserving caller overrides.
  home.sessionVariablesExtra = builtins.readFile ./agent-env.sh;
}
