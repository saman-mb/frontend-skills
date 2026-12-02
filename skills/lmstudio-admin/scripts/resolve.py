#!/usr/bin/env python3
"""Pick the best LM Studio build of a model for an Apple-Silicon Mac.

Given a loose name ("Qwen3.8-Flash-Next") or a repo id
("Qwen/Qwen3.8-Flash-Next"), print the repo id to download — preferring, in
order: mlx-community MLX 4-bit, lmstudio-community, unsloth GGUF Q4, and
avoiding uncensored / pruned / oversized (bf16/fp16/fp8/q8) / tiny (iq1..q3,
2-bit) builds.

Usage:
  resolve.py "<query>"            # prints the chosen repo id
  resolve.py "<query>" --json     # prints ranked candidates
"""

import json
import re
import sys
import urllib.parse
import urllib.request

PREF = {"mlx-community": 120, "lmstudio-community": 110, "unsloth": 100, "bartowski": 70}
BAD = ["uncensored", "abliterated", "heretic", "erotic", "nsfw", "dealignai"]
SMALL = ["iq1", "iq2", "q2_", "q2-", "2bit", "2-bit", "iq3", "q3_", "q3-", "3bit", "3-bit", "1bit", "1-bit"]
BIG = ["bf16", "fp16", "fp8", "q8_0", "q8-", "8bit", "8-bit", "q6_k", "q6-", "6bit", "6-bit"]
PRUNE = ["reap", "prune", "pruned"]


def get(url):
    with urllib.request.urlopen(url, timeout=25) as r:
        return json.load(r)


def core(name):
    n = name.split("/")[-1]
    # strip only clear quant/build suffixes; keep qualifiers like "Instruct-2507"
    return re.sub(r"(?i)[-_.](gguf|mlx|\d+bit|q\d[._a-z]*|fp\d+|bf16|nvfp4|mxfp4)$", "", n)


def score(m):
    rid = m.get("id", "")
    low = rid.lower()
    owner = rid.split("/")[0]
    tags = [t.lower() for t in (m.get("tags") or [])]
    is_gguf = "gguf" in low or "gguf" in tags
    is_mlx = "mlx" in low or "mlx" in tags
    s = PREF.get(owner, 0)
    s += 30 if is_mlx else 0
    s += 15 if is_gguf else 0
    if "4bit" in low or "4-bit" in low or re.search(r"q4", low):
        s += 30
    for b in BAD:
        if b in low:
            s -= 200
    for b in SMALL:
        if b in low:
            s -= 100
    for b in BIG:
        if b in low:
            s -= 80
    for b in PRUNE:
        if b in low:
            s -= 60
    if m.get("gated"):
        s -= 150
    s += min((m.get("downloads") or 0) // 200000, 15)
    return s, is_mlx, is_gguf


def loadable(rid, info=None):
    if "gguf" in rid.lower() or "mlx" in rid.lower():
        return True
    try:
        info = info or get("https://huggingface.co/api/models/" + rid)
    except Exception:
        return False
    tags = [t.lower() for t in (info.get("tags") or [])]
    return "gguf" in tags or "mlx" in tags


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        print("usage: resolve.py <query>", file=sys.stderr)
        sys.exit(2)
    q = args[0]
    m = re.match(r"https?://huggingface\.co/([^/]+/[^/?#]+)", q)
    if m:
        q = m.group(1)

    # Already a concrete, loadable repo (GGUF/MLX)? Use as-is.
    if "/" in q and " " not in q and loadable(q):
        print(q)
        return

    base = core(q)
    toks = [t for t in re.split(r"[^a-z0-9]+", base.lower()) if t]
    url = "https://huggingface.co/api/models?" + urllib.parse.urlencode({"search": base, "limit": 100})
    try:
        res = get(url)
    except Exception as e:  # noqa: BLE001
        print(f"search failed: {e}", file=sys.stderr)
        sys.exit(1)

    cands = []
    for m in res:
        rid = m.get("id", "")
        low = rid.lower()
        if toks and toks[0] not in low:
            continue
        if not (("gguf" in low) or ("mlx" in low) or rid.split("/")[0] in PREF):
            continue
        s, mlx, gguf = score(m)
        s += 12 * sum(1 for t in toks if t in low)  # specificity: more query tokens matched wins
        cands.append((s, rid, mlx, gguf, m.get("downloads") or 0))

    if not cands:
        print(f"no candidate found for: {q}", file=sys.stderr)
        sys.exit(1)

    cands.sort(key=lambda x: (-x[0], -x[4]))
    if "--json" in sys.argv:
        print(json.dumps(
            [{"repo": r, "score": s, "mlx": m, "gguf": g, "downloads": d} for s, r, m, g, d in cands[:6]],
            indent=2))
    else:
        print(cands[0][1])
        for s, r, _m, _g, _d in cands[1:5]:
            print(f"# alt: {r} (score {s})", file=sys.stderr)


if __name__ == "__main__":
    main()
