#!/usr/bin/env python3
"""Live tok/s visualizer for oMLX.

  omlx-tps watch [--model ID] [--interval 1]
      Rolling sparkline of instantaneous tok/s from the server's own counters.
      Works while any client (UI, pi, gateway) generates.

  omlx-tps run "prompt" [--model ID] [--max-tokens N]
      Streams one request and draws tok/s live, then prints the exact rate.

No dependencies. Reads base URL + API key from ~/.omlx/settings.json.
"""
import argparse
import json
import os
import sys
import time
import urllib.request

SPARK = "▁▂▃▄▅▆▇█"


def settings():
    path = os.path.expanduser("~/.omlx/settings.json")
    with open(path) as f:
        d = json.load(f)
    port = d.get("server", {}).get("port") or 8000
    key = d.get("auth", {}).get("api_key", "")
    return f"http://127.0.0.1:{port}", key


def get(base, key, path):
    req = urllib.request.Request(base + path, headers={"Authorization": f"Bearer {key}"})
    with urllib.request.urlopen(req, timeout=10) as r:
        return json.load(r)


def spark(values, width=40):
    if not values:
        return ""
    values = values[-width:]
    lo = min(values)
    hi = max(values)
    if hi <= lo:
        return SPARK[0] * len(values)
    out = []
    for v in values:
        i = int((v - lo) / (hi - lo) * (len(SPARK) - 1))
        out.append(SPARK[i])
    return "".join(out)


def watch(base, key, model, interval):
    prev_t = time.time()
    prev_tokens = None
    rates = []
    print("watching oMLX — Ctrl-C to stop\n")
    try:
        while True:
            s = get(base, key, "/admin/api/stats?scope=session" + (f"&model={model}" if model else ""))
            now = time.time()
            total = s.get("total_completion_tokens") or 0
            if prev_tokens is None:
                prev_tokens = total
                rate = 0.0
            else:
                rate = max(0.0, (total - prev_tokens) / max(now - prev_t, 1e-6))
                prev_tokens = total
            prev_t = now
            if rate > 0:
                rates.append(rate)
            line = (
                f"  {rate:6.1f} tok/s   "
                f"avg {s.get('avg_generation_tps', 0):5.1f}   "
                f"prefill {s.get('avg_prefill_tps', 0):6.0f}   "
                f"{total:>8} tok   {spark(rates)}"
            )
            sys.stdout.write("\r" + line[:200].ljust(200))
            sys.stdout.flush()
            time.sleep(interval)
    except KeyboardInterrupt:
        print("\n")


def run(base, key, model, prompt, max_tokens):
    body = json.dumps(
        {
            "model": model,
            "messages": [{"role": "user", "content": prompt}],
            "max_tokens": max_tokens,
            "temperature": 0,
            "stream": True,
            "stream_options": {"include_usage": True},
        }
    ).encode()
    req = urllib.request.Request(
        base + "/v1/chat/completions",
        data=body,
        headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"},
    )
    start = time.time()
    first = None
    chunks = 0
    chars = 0
    rates = []
    last_t = start
    last_n = 0
    usage = {}
    with urllib.request.urlopen(req, timeout=600) as r:
        for raw in r:
            line = raw.decode("utf-8", "ignore").strip()
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                break
            try:
                ev = json.loads(data)
            except json.JSONDecodeError:
                continue
            if ev.get("usage"):
                usage = ev["usage"]
            choices = ev.get("choices") or []
            if not choices:
                continue
            delta = choices[0].get("delta") or {}
            text = delta.get("content") or delta.get("reasoning_content") or ""
            if text:
                if first is None:
                    first = time.time()
                chunks += 1
                chars += len(text)
                now = time.time()
                if now - last_t >= 0.25:
                    est = chars / 4.0
                    rate = (est - last_n) / (now - last_t)
                    rates.append(rate)
                    last_t, last_n = now, est
                    sys.stdout.write(f"\r  ~{rate:5.1f} tok/s   {int(est)} tok")
                    sys.stdout.flush()
    elapsed = time.time() - (first or start)
    exact = usage.get("generation_tokens_per_second")
    print("\r" + " " * 40 + "\r", end="")
    print(f"  {spark(rates, 50)}")
    if exact:
        print(f"  {exact:.1f} tok/s  ·  {usage.get('completion_tokens')} tokens  ·  "
              f"ttft {usage.get('time_to_first_token', 0):.2f}s")
    else:
        print(f"  {chunks / elapsed:.1f} chunks/s  ·  {elapsed:.1f}s")


def main():
    base, key = settings()
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    w = sub.add_parser("watch")
    w.add_argument("--model", default="")
    w.add_argument("--interval", type=float, default=1.0)
    r = sub.add_parser("run")
    r.add_argument("prompt")
    r.add_argument("--model", default="GLM-5.3-Flash-oQ4e-mtp")
    r.add_argument("--max-tokens", type=int, default=400)
    a = ap.parse_args()
    if a.cmd == "watch":
        watch(base, key, a.model, a.interval)
    else:
        run(base, key, a.model, a.prompt, a.max_tokens)


if __name__ == "__main__":
    main()
