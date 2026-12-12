# ANTHROPIC_API_KEY / OPENROUTER_API_KEY are injected by coding-agents/default.nix.
{ pkgs, lib, ... }:
let
  mkMutableJson = import ./mkMutableJson.nix { inherit pkgs lib; };
  mcpServers = import ./mcp-servers.nix;
  mcpStdioServers = import ./mcp-stdio-servers.nix;
  otel = import ./otel.nix;
  mkOtelPlugin = import ./mk-otel-plugin.nix;

  opencode = pkgs.writeShellScriptBin "opencode" ''
    exec ${pkgs.nodejs}/bin/npx -y @opencode/cli@2 "$@"
  '';
in
{
  home = {
    packages = [ opencode ];

    activation.mergeOpenCodeSettings = mkMutableJson ".config/opencode/opencode.json" {
      "$schema" = "https://opencode.ai/config.json";
      model = "openrouter/openai/gpt-5.2";
      update = "disable";
      watcher.ignore = [
        ".opencode/logs/**"
        ".opencode/data/**"
      ];

      # opencode speaks streamable HTTP natively and handles the OAuth dance
      # itself (dynamic client registration), so no credentials belong here.
      mcp.servers =
        lib.mapAttrs (_: server: {
          type = "remote";
          inherit (server) url;
          disabled = false;
        }) mcpServers
        // lib.mapAttrs (_: server: {
          type = "local";
          command = [ server.command ] ++ server.args;
          disabled = false;
        }) mcpStdioServers;
    };

    file = {
      ".config/opencode/.gitkeep".text = "";
      ".config/opencode/agents/.gitkeep".text = "";
      ".config/opencode/commands/.gitkeep".text = "";
      ".config/opencode/modes/.gitkeep".text = "";
      ".config/opencode/plugins/.gitkeep".text = "";
      ".config/opencode/plugins/otel.js".text = mkOtelPlugin {
        inherit (otel) endpoint hostName;
        serviceName = "opencode";
      };
      ".config/opencode/skills/.gitkeep".text = "";
      ".config/opencode/themes/.gitkeep".text = "";
      ".config/opencode/tools/.gitkeep".text = "";
    };
  };
}
