#!/usr/bin/env python3
"""Emit content-free OTLP/JSON lifecycle events from coding-agent hooks.

Reads hook JSON from stdin, extracts only operational metadata (event type,
model, tool name, success/error status), and posts an OTLP/JSON log record to
the homelab otel-collector.

Never reads or forwards prompt text, tool arguments, tool output, or file paths.
Always prints {} and exits 0 so hooks never block or break the agent.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request


def _otlp_attr(key: str, value: object) -> dict | None:
    if value is None or value == "":
        return None
    if isinstance(value, bool):
        return {"key": key, "value": {"boolValue": value}}
    if isinstance(value, int):
        return {"key": key, "value": {"intValue": str(value)}}
    if isinstance(value, float):
        return {"key": key, "value": {"doubleValue": value}}
    return {"key": key, "value": {"stringValue": str(value)}}


def _send_logs(endpoint: str, service: str, host: str, records: list[dict]) -> None:
    if not endpoint or not records:
        return
    now_ns = str(time.time_ns())
    log_records = []
    for rec in records:
        attrs = []
        for k, v in rec.items():
            encoded = _otlp_attr(k, v)
            if encoded is not None:
                attrs.append(encoded)
        log_records.append(
            {
                "timeUnixNano": now_ns,
                "observedTimeUnixNano": now_ns,
                "severityNumber": 9,
                "severityText": "INFO",
                "body": {"stringValue": str(rec.get("event_name", "hook"))},
                "attributes": attrs,
            }
        )
    payload = {
        "resourceLogs": [
            {
                "resource": {
                    "attributes": [
                        {"key": "service.name", "value": {"stringValue": service}},
                        {"key": "host.name", "value": {"stringValue": host}},
                    ]
                },
                "scopeLogs": [
                    {
                        "scope": {"name": f"homelab.{service}"},
                        "logRecords": log_records,
                    }
                ],
            }
        ]
    }
    req = urllib.request.Request(
        f"{endpoint.rstrip('/')}/v1/logs",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=1.5):
        pass


def _extract_records(explicit_event: str | None, data: dict) -> list[dict]:
    raw_event = (
        explicit_event
        or data.get("hookEventName")
        or data.get("hook_event_name")
        or ""
    )
    event_key = raw_event.strip()
    model = data.get("modelName") or data.get("model") or ""
    records: list[dict] = []

    if event_key in ("SessionStart", "agentSpawn"):
        records.append({"event_name": "session_start", "model": model})
    elif event_key in ("PreInvocation", "UserPromptSubmit", "userPromptSubmit"):
        records.append({"event_name": "user_prompt", "model": model})
    elif event_key in ("PostToolUse", "postToolUse"):
        tool_call = data.get("toolCall") if isinstance(data.get("toolCall"), dict) else {}
        tool_name = (
            tool_call.get("name")
            or data.get("tool_name")
            or data.get("toolName")
            or "unknown"
        )
        has_error = bool(data.get("error") or data.get("is_error") or data.get("isError"))
        records.append(
            {
                "event_name": "tool_result",
                "tool_name": tool_name,
                "success": "false" if has_error else "true",
                "model": model,
            }
        )
    elif event_key in ("Stop", "stop"):
        reason = data.get("terminationReason") or data.get("termination_reason") or ""
        has_error = bool(data.get("error")) or reason == "ERROR"
        records.append(
            {
                "event_name": "turn_completed",
                "model": model,
                "termination_reason": reason,
                "success": "false" if has_error else "true",
            }
        )
        if has_error:
            records.append(
                {
                    "event_name": "api_error",
                    "model": model,
                    "error_category": reason or "error",
                }
            )
    elif event_key:
        records.append({"event_name": event_key.lower(), "model": model})

    return records


def main() -> None:
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--service", required=True)
    parser.add_argument("--event", default=None)
    parser.add_argument("--endpoint", required=True)
    parser.add_argument("--host", required=True)
    args, _ = parser.parse_known_args()

    try:
        raw = sys.stdin.read()
        data = json.loads(raw) if raw.strip() else {}
        if not isinstance(data, dict):
            data = {}
        records = _extract_records(args.event, data)
        _send_logs(args.endpoint, args.service, args.host, records)
    except Exception:
        pass

    sys.stdout.write("{}\n")


if __name__ == "__main__":
    main()
