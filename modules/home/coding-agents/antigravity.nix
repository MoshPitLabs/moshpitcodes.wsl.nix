# Google Antigravity CLI (agy).
{ pkgs, lib, ... }:
let
  mkMutableJson = import ./mkMutableJson.nix { inherit pkgs lib; };
  mcpServers = import ./mcp-servers.nix;
  mcpStdioServers = import ./mcp-stdio-servers.nix;
  otel = import ./otel.nix;

  otelHookCmd =
    event:
    "${pkgs.python3}/bin/python3 ${./otel-hook.py} --service antigravity --event ${event} --endpoint ${otel.endpoint} --host ${otel.hostName}";

  # T3 Code pins the Antigravity ACP runtime at 1.4.1 (ANTIGRAVITY_RELEASE_VERSION).
  # 1.4.2-1.4.4 write skills/system/run-workflow/SKILL.md into every session
  # workspace; 1.4.5 is unreviewed by T3. Bump only when T3's pin moves.
  # Ships agy_acp_server.par and localharness_external in one bin/; keep them together.
  antigravityAcp =
    lib.throwIfNot (pkgs.antigravity-acp.version == "1.4.1")
      "antigravity-acp is ${pkgs.antigravity-acp.version}, expected 1.4.1: T3 Code pins 1.4.1 (ANTIGRAVITY_RELEASE_VERSION); 1.4.2-1.4.4 write skills/system/run-workflow/SKILL.md into every session workspace and 1.4.5 is unreviewed by T3. Bump this guard deliberately only when T3's pin moves."
      pkgs.antigravity-acp;
in
{
  home = {
    packages = [
      pkgs.antigravity-cli
      antigravityAcp
    ];

    activation.mergeAntigravitySettings = mkMutableJson ".gemini/config/mcp_config.json" {
      mcpServers =
        lib.mapAttrs (_: server: {
          serverUrl = server.url;
        }) mcpServers
        // lib.mapAttrs (_: server: { inherit (server) command args; }) mcpStdioServers;
    };

    file = {
      # OpenTelemetry lifecycle hooks -> infra-01 (see otel.nix).
      ".gemini/config/hooks.json".text = builtins.toJSON {
        homelab-otel = {
          SessionStart = [
            {
              type = "command";
              command = otelHookCmd "SessionStart";
              timeout = 5;
            }
          ];
          PreInvocation = [
            {
              type = "command";
              command = otelHookCmd "PreInvocation";
              timeout = 5;
            }
          ];
          PostToolUse = [
            {
              matcher = "*";
              hooks = [
                {
                  type = "command";
                  command = otelHookCmd "PostToolUse";
                  timeout = 5;
                }
              ];
            }
          ];
          Stop = [
            {
              type = "command";
              command = otelHookCmd "Stop";
              timeout = 5;
            }
          ];
        };
      };
    };
  };
}
