# Pi coding agent configuration
# Runs @earendil-works/pi-coding-agent (successor to @mariozechner/pi-coding-agent)
# via npx -y so it always resolves the latest release without a network fetch
# at activation time or a separate ~/.npm-global prefix. OPENAI_API_KEY is
# provided by coding-agents/default.nix.
{ pkgs, lib, ... }:
let
  mcpServers = import ./mcp-servers.nix;
  mcpStdioServers = import ./mcp-stdio-servers.nix;
  otel = import ./otel.nix;

  pi = pkgs.writeShellScriptBin "pi" ''
    exec ${pkgs.nodejs}/bin/npx -y @earendil-works/pi-coding-agent@latest "$@"
  '';
in
{
  home = {
    packages = [ pi ];

    sessionVariables = {
      # Skip startup version check for faster launch
      PI_SKIP_VERSION_CHECK = "1";
    };

    # Pi config directory structure
    file = {
      ".pi/agent/.gitkeep".text = "";
      # Current Pi has built-in Streamable HTTP and OAuth support.
      ".pi/agent/mcp.json".text = builtins.toJSON {
        # A `command` implies stdio; `command` is a single executable, `args` its arguments.
        mcpServers =
          mcpServers // lib.mapAttrs (_: server: { inherit (server) command args; }) mcpStdioServers;
      };
      # OpenTelemetry extension -> infra-01 (see otel.nix).
      ".pi/agent/extensions/otel.ts".text = ''
        // Managed by Home Manager (coding-agents) — do not edit.
        // Emits content-free OTLP/JSON operational events from Pi to the homelab
        // otel-collector. Prompt text, tool arguments, and tool outputs are never sent.

        import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

        const ENDPOINT = ${builtins.toJSON otel.endpoint};
        const HOST_NAME = ${builtins.toJSON otel.hostName};
        const SERVICE_NAME = "pi-coding-agent";

        function toAttr(key: string, value: unknown) {
          if (value === undefined || value === null || value === "") return null;
          if (typeof value === "boolean") return { key, value: { boolValue: value } };
          if (typeof value === "number" && Number.isFinite(value)) {
            return Number.isInteger(value)
              ? { key, value: { intValue: String(value) } }
              : { key, value: { doubleValue: value } };
          }
          return { key, value: { stringValue: String(value) } };
        }

        function sendEvent(attrs: Record<string, unknown>): void {
          if (!ENDPOINT) return;
          const nowNs = String(BigInt(Date.now()) * 1_000_000n);
          const encoded = Object.entries(attrs)
            .map(([k, v]) => toAttr(k, v))
            .filter((x): x is NonNullable<typeof x> => x !== null);

          const payload = {
            resourceLogs: [
              {
                resource: {
                  attributes: [
                    { key: "service.name", value: { stringValue: SERVICE_NAME } },
                    { key: "host.name", value: { stringValue: HOST_NAME } },
                  ],
                },
                scopeLogs: [
                  {
                    scope: { name: "homelab.pi" },
                    logRecords: [
                      {
                        timeUnixNano: nowNs,
                        observedTimeUnixNano: nowNs,
                        severityNumber: 9,
                        severityText: "INFO",
                        body: { stringValue: String(attrs.event_name ?? "pi.event") },
                        attributes: encoded,
                      },
                    ],
                  },
                ],
              },
            ],
          };

          fetch(`''${ENDPOINT.replace(/\/+$/, "")}/v1/logs`, {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify(payload),
            signal: AbortSignal.timeout(1500),
          }).catch(() => {});
        }

        export default function (pi: ExtensionAPI) {
          let turnStartMs = 0;

          pi.on("before_agent_start", async (event: any) => {
            if (event?.messageType === "user" || event?.messageType === undefined) {
              sendEvent({ event_name: "user_prompt" });
            }
          });

          pi.on("turn_start", async (event: any) => {
            turnStartMs = typeof event?.timestamp === "number" ? event.timestamp : Date.now();
          });

          pi.on("message_end", async (event: any) => {
            const msg = event?.message;
            if (!msg || msg.role !== "assistant") return;

            const usage = msg.usage ?? {};
            const cost = typeof usage.cost === "object" ? usage.cost?.total : usage.cost;
            const durationMs = turnStartMs > 0 ? Math.max(0, Date.now() - turnStartMs) : undefined;

            sendEvent({
              event_name: "api_request",
              model: msg.model ?? "",
              provider: msg.provider ?? "",
              input_tokens: usage.input ?? usage.inputTokens ?? 0,
              output_tokens: usage.output ?? usage.outputTokens ?? 0,
              cache_read_tokens: usage.cacheRead ?? usage.cacheReadTokens ?? 0,
              cache_creation_tokens: usage.cacheWrite ?? usage.cacheWriteTokens ?? 0,
              cost_usd: typeof cost === "number" ? cost : 0,
              duration_ms: durationMs,
            });

            if (msg.stopReason === "error" || msg.errorMessage) {
              sendEvent({
                event_name: "api_error",
                model: msg.model ?? "",
                provider: msg.provider ?? "",
                error_category: msg.stopReason ?? "error",
              });
            }
          });

          pi.on("tool_execution_end", async (event: any) => {
            sendEvent({
              event_name: "tool_result",
              tool_name: event?.toolName ?? "unknown",
              success: event?.isError ? "false" : "true",
              duration_ms: typeof event?.durationMs === "number" ? event.durationMs : undefined,
            });
          });
        }
      '';
    };
  };

  # Shell aliases
  programs.zsh.shellAliases = {
    pi-setup = ''
      echo "Setting up pi with Doppler..."
      export ANTHROPIC_API_KEY=$(doppler secrets get ANTHROPIC_API_KEY --plain)
      export OPENAI_API_KEY=$(doppler secrets get OPENAI_API_KEY --plain)
      echo "API keys loaded from Doppler"
    '';
    pi-doppler = "doppler run -- pi";
  };
}
