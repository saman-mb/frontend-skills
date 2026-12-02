#!/usr/bin/env python3
"""One chat completion against an OpenAI-compatible endpoint.

LM Studio is the default: http://127.0.0.1:1234/v1 . Set IOS_QA_BASE_URL,
IOS_QA_MODEL, and IOS_QA_API_KEY to point anywhere else that speaks the same
HTTP shape. The API key is sent as a bearer token and is not printed.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request


def config() -> dict[str, str]:
    return {
        "base_url": os.environ.get("IOS_QA_BASE_URL", "http://127.0.0.1:1234/v1").rstrip("/"),
        "model": os.environ.get("IOS_QA_MODEL", "local-model"),
        "api_key": os.environ.get("IOS_QA_API_KEY", "lm-studio"),
    }


def complete(messages: list[dict[str, str]], timeout: float) -> str:
    cfg = config()
    body = json.dumps({"model": cfg["model"], "messages": messages}).encode("utf-8")
    request = urllib.request.Request(
        cfg["base_url"] + "/chat/completions",
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {cfg['api_key']}",
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            payload = json.loads(response.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", "replace")[:500]
        raise SystemExit(f"llm_complete: HTTP {exc.code}: {detail}") from exc
    except urllib.error.URLError as exc:
        raise SystemExit(f"llm_complete: {exc.reason}") from exc
    try:
        return payload["choices"][0]["message"]["content"]
    except (KeyError, IndexError, TypeError) as exc:
        raise SystemExit("llm_complete: response has no choices[0].message.content") from exc


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Call an OpenAI-compatible chat endpoint.")
    parser.add_argument("--print-config", action="store_true", help="Print base URL and model. Omit the key.")
    parser.add_argument("--system", default="", help="System message")
    parser.add_argument("--user", default="", help="User message")
    parser.add_argument("--timeout", type=float, default=float(os.environ.get("IOS_QA_LLM_TIMEOUT", "60")))
    args = parser.parse_args(argv)
    cfg = config()
    if args.print_config:
        json.dump(
            {"base_url": cfg["base_url"], "model": cfg["model"], "api_key_set": bool(cfg["api_key"])},
            sys.stdout,
        )
        sys.stdout.write("\n")
        return 0
    if not args.user:
        parser.error("--user is required")
    messages = []
    if args.system:
        messages.append({"role": "system", "content": args.system})
    messages.append({"role": "user", "content": args.user})
    text = complete(messages, args.timeout)
    sys.stdout.write(text)
    if text and not text.endswith("\n"):
        sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
