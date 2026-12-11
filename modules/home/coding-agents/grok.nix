# xAI Grok Build CLI (grok).
{ pkgs, ... }:
let
  otel = import ./otel.nix;

  # Run through npx like claude and codex: the prebuilt pkgs.grok-build binary
  # self-updates with `npm i -g`, which fails because the global prefix lands in
  # the read-only nodejs store path. npx caches in the writable ~/.npm/_npx.
  #
  # OpenTelemetry -> infra-01 (see otel.nix). Grok ignores
  # OTEL_RESOURCE_ATTRIBUTES, so X-Homelab-Host is sent via
  # OTEL_EXPORTER_OTLP_HEADERS and inserted as host.name by the collector.
  grok = pkgs.writeShellScriptBin "grok" ''
    export GROK_EXTERNAL_OTEL=1
    export OTEL_METRICS_EXPORTER=otlp
    export OTEL_LOGS_EXPORTER=otlp
    export OTEL_EXPORTER_OTLP_PROTOCOL=http/protobuf
    export OTEL_EXPORTER_OTLP_ENDPOINT="${otel.endpoint}"
    export OTEL_EXPORTER_OTLP_HEADERS="X-Homelab-Host=${otel.hostName}"
    export OTEL_METRICS_INCLUDE_SESSION_ID=0
    export OTEL_LOG_USER_PROMPTS=0
    export OTEL_LOG_ASSISTANT_RESPONSES=0
    export OTEL_LOG_TOOL_DETAILS=0
    export OTEL_LOG_TOOL_CONTENT=0
    exec ${pkgs.nodejs}/bin/npx -y @xai-official/grok@latest "$@"
  '';
in
{
  home.packages = [ grok ];

  programs.zsh.shellAliases = {
    grok-doppler = "doppler run -- grok";
  };
}
