{ pkgs, lib, ... }:
let
  mkMutableJson = import ./mkMutableJson.nix { inherit pkgs lib; };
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
    activation.mergeKiloSettings = mkMutableJson ".config/kilo/kilo.json" {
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

    file = {
      ".config/kilo/.gitkeep".text = "";
      ".config/kilo/plugins/otel.js".text = mkOtelPlugin {
        inherit (otel) endpoint hostName;
        serviceName = "kilo-code";
      };
    };
  };
}
