{ pkgs, lib, ... }:
let
  mcpServers = import ./mcp-servers.nix;
  mcpStdioServers = import ./mcp-stdio-servers.nix;
  otel = import ./otel.nix;
  mkOtelPlugin = import ./mk-otel-plugin.nix;

  kilo = pkgs.writeShellScriptBin "kilo" ''
    exec ${pkgs.nodejs}/bin/npx -y @kilocode/cli "$@"
  '';
in
{
  home = {
    packages = [ kilo ];
    file = {
      ".config/kilo/.gitkeep".text = "";
      ".config/kilo/plugins/otel.js".text = mkOtelPlugin {
        inherit (otel) endpoint hostName;
        serviceName = "kilo-code";
      };
      ".config/kilo/kilo.json".text = builtins.toJSON {
        plugin = [ "./plugins/otel.js" ];
        mcp =
          lib.mapAttrs (_: server: {
            type = "remote";
            inherit (server) url;
            enabled = true;
          }) mcpServers
          // lib.mapAttrs (_: server: {
            type = "local";
            command = [ server.command ] ++ server.args;
            enabled = true;
          }) mcpStdioServers;
      };
    };
  };

  programs.zsh.shellAliases = {
    kilo-doppler = "doppler run -- kilo";
  };
}
