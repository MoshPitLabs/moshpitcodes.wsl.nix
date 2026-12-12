# Shared OpenCode / Kilo Code OTLP/JSON plugin generator (see otel.nix).
{
  endpoint,
  hostName,
  serviceName,
}:
''
  // Managed by Home Manager (coding-agents) — do not edit.
  // Emits content-free OTLP/JSON operational events from ${serviceName}
  // to the homelab otel-collector. Prompt text, tool arguments, and tool
  // outputs are never sent.

  const ENDPOINT = ${builtins.toJSON endpoint};
  const HOST_NAME = ${builtins.toJSON hostName};
  const SERVICE_NAME = ${builtins.toJSON serviceName};

  const seenUsers = new Set();
  const seenAssistants = new Set();

  function remember(set, id) {
    if (!id || set.has(id)) return false;
    if (set.size > 2000) set.clear();
    set.add(id);
    return true;
  }

  function toAttr(key, value) {
    if (value === undefined || value === null || value === "") return null;
    if (typeof value === "boolean") return { key, value: { boolValue: value } };
    if (typeof value === "number" && Number.isFinite(value)) {
      return Number.isInteger(value)
        ? { key, value: { intValue: String(value) } }
        : { key, value: { doubleValue: value } };
    }
    return { key, value: { stringValue: String(value) } };
  }

  function sendEvent(attrs) {
    if (!ENDPOINT) return;
    const nowNs = String(BigInt(Date.now()) * 1000000n);
    const encoded = Object.entries(attrs)
      .map(([k, v]) => toAttr(k, v))
      .filter(Boolean);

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
              scope: { name: `homelab.''${SERVICE_NAME}` },
              logRecords: [
                {
                  timeUnixNano: nowNs,
                  observedTimeUnixNano: nowNs,
                  severityNumber: 9,
                  severityText: "INFO",
                  body: { stringValue: String(attrs.event_name ?? "event") },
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

  export const OtelPlugin = async () => ({
    event: async ({ event }) => {
      if (!event || typeof event !== "object") return;

      if (event.type === "message.updated") {
        const info = event.properties?.info;
        if (!info) return;

        if (info.role === "user" && remember(seenUsers, info.id)) {
          sendEvent({ event_name: "user_prompt" });
        } else if (
          info.role === "assistant" &&
          info.time?.completed &&
          remember(seenAssistants, info.id)
        ) {
          const tokens = info.tokens ?? {};
          const cache = tokens.cache ?? {};
          const durationMs =
            typeof info.time.created === "number"
              ? Math.max(0, info.time.completed - info.time.created)
              : undefined;

          sendEvent({
            event_name: "api_request",
            model: info.modelID ?? info.model ?? "",
            provider: info.providerID ?? "",
            input_tokens: tokens.input ?? 0,
            output_tokens: tokens.output ?? 0,
            reasoning_tokens: tokens.reasoning ?? 0,
            cache_read_tokens: cache.read ?? 0,
            cache_creation_tokens: cache.write ?? 0,
            cost_usd: typeof info.cost === "number" ? info.cost : 0,
            duration_ms: durationMs,
          });

          if (info.error) {
            sendEvent({
              event_name: "api_error",
              model: info.modelID ?? info.model ?? "",
              provider: info.providerID ?? "",
              error_category: info.error.name ?? "error",
            });
          }
        }
      } else if (event.type === "session.error") {
        sendEvent({
          event_name: "api_error",
          error_category: event.properties?.error?.name ?? "session_error",
        });
      }
    },
    "tool.execute.after": async (input) => {
      sendEvent({
        event_name: "tool_result",
        tool_name: input?.tool ?? "unknown",
        success: "true",
      });
    },
  });

  export default OtelPlugin;
''
