#!/usr/bin/env python3
"""Print a short accessibility summary for an agent prompt.

Default output is a few lines: screen size, then interactive rows with type,
label, identifier, and normalized center. The raw tree stays on disk.

The summary-first shape follows screen_mapper.py in conorluddy/ios-simulator-skill
(https://github.com/conorluddy/ios-simulator-skill). This script reads the
ios-sim-driver tree JSON. It does not shell out to idb.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path
from typing import Any


INTERACTIVE = (
    "Button",
    "TextField",
    "SecureTextField",
    "TextView",
    "SearchField",
    "Switch",
    "Toggle",
    "Slider",
    "Stepper",
    "Cell",
    "Link",
    "Tab",
    "Picker",
    "MenuItem",
    "Checkbox",
    "RadioButton",
    "ComboBox",
    "PageIndicator",
)


def _limit(name: str, default: int) -> int:
    raw = os.environ.get(name, str(default))
    try:
        value = int(raw)
    except ValueError:
        return default
    return value if value > 0 else default


def _text(value: Any, limit: int) -> str:
    if not isinstance(value, str):
        return ""
    flat = " ".join(value.split())
    if len(flat) <= limit:
        return flat
    return flat[: limit - 1] + "…"


def _flatten(node: Any, out: list[dict[str, Any]]) -> None:
    if isinstance(node, list):
        for item in node:
            _flatten(item, out)
        return
    if not isinstance(node, dict):
        return
    children = node.get("children") or node.get("AXChildren") or []
    element = dict(node)
    element.pop("children", None)
    element.pop("AXChildren", None)
    if any(key in element for key in ("type", "label", "identifier", "AXLabel", "AXUniqueId", "role")):
        out.append(element)
    if isinstance(children, list):
        _flatten(children, out)


def _elements(payload: Any) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    screen = {"w": 0, "h": 0}
    if isinstance(payload, dict) and isinstance(payload.get("elements"), list):
        raw_screen = payload.get("screen")
        if isinstance(raw_screen, dict):
            screen = {"w": raw_screen.get("w", 0), "h": raw_screen.get("h", 0)}
        return screen, [item for item in payload["elements"] if isinstance(item, dict)]
    nodes: list[dict[str, Any]] = []
    _flatten(payload, nodes)
    return screen, nodes


def _field(element: dict[str, Any], *names: str) -> str:
    for name in names:
        value = element.get(name)
        if isinstance(value, str) and value:
            return value
    return ""


def _center(element: dict[str, Any], screen: dict[str, Any]) -> tuple[float, float] | None:
    if isinstance(element.get("nx"), (int, float)) and isinstance(element.get("ny"), (int, float)):
        nx = float(element["nx"])
        ny = float(element["ny"])
        nw = float(element["nw"]) if isinstance(element.get("nw"), (int, float)) else 0.0
        nh = float(element["nh"]) if isinstance(element.get("nh"), (int, float)) else 0.0
        return (nx + nw / 2.0, ny + nh / 2.0)
    frame = element.get("frame")
    if not isinstance(frame, dict):
        return None
    width = screen.get("w")
    height = screen.get("h")
    if not isinstance(width, (int, float)) or not isinstance(height, (int, float)) or width <= 0 or height <= 0:
        return None
    x = frame.get("x", frame.get("X"))
    y = frame.get("y", frame.get("Y"))
    w = frame.get("w", frame.get("width", frame.get("Width")))
    h = frame.get("h", frame.get("height", frame.get("Height")))
    if not all(isinstance(item, (int, float)) for item in (x, y, w, h)):
        return None
    return ((float(x) + float(w) / 2.0) / float(width), (float(y) + float(h) / 2.0) / float(height))


def _keep(element: dict[str, Any]) -> bool:
    if element.get("hittable") is False or element.get("enabled") is False:
        return False
    kind = _field(element, "type", "role", "elementType")
    identifier = _field(element, "identifier", "AXUniqueId", "id")
    label = _field(element, "label", "AXLabel", "name")
    if "StaticText" in kind:
        return False
    if not identifier and not label:
        return False
    if identifier:
        return True
    return any(token in kind for token in INTERACTIVE)


def compact(payload: Any, *, limit: int, label_max: int) -> dict[str, Any]:
    screen, elements = _elements(payload)
    rows = []
    for element in elements:
        if not _keep(element):
            continue
        center = _center(element, screen)
        rows.append(
            {
                "type": _field(element, "type", "role", "elementType") or "Element",
                "label": _text(_field(element, "label", "AXLabel", "name"), label_max),
                "id": _text(_field(element, "identifier", "AXUniqueId", "id"), label_max),
                "center": None if center is None else [round(center[0], 2), round(center[1], 2)],
            }
        )
    rows.sort(key=lambda row: ((row["center"] or [0, 0])[1], (row["center"] or [0, 0])[0]))
    return {"screen": screen, "total": len(rows), "shown": rows[:limit]}


def format_text(summary: dict[str, Any]) -> str:
    screen = summary["screen"]
    shown = summary["shown"]
    lines = [
        f"screen {screen.get('w', 0)}x{screen.get('h', 0)}",
        f"showing {len(shown)} of {summary['total']} interactive",
    ]
    for row in shown:
        label = row["label"] or row["id"] or "?"
        ident = f" id={row['id']}" if row["id"] else ""
        center = ""
        if row["center"] is not None:
            center = f" center={row['center'][0]:.2f},{row['center'][1]:.2f}"
        lines.append(f"{row['type']} \"{label}\"{ident}{center}")
    hidden = summary["total"] - len(shown)
    if hidden:
        lines.append(f"… {hidden} more")
    return "\n".join(lines) + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compact an iOS accessibility tree.")
    parser.add_argument("path", nargs="?", help="Tree JSON file. Omit to read stdin.")
    parser.add_argument("--json", action="store_true", help="Print compact JSON instead of lines")
    parser.add_argument("--raw", action="store_true", help="Print the input unchanged")
    args = parser.parse_args(argv)
    raw = sys.stdin.read() if args.path is None else Path(args.path).read_text(encoding="utf-8")
    if args.raw:
        sys.stdout.write(raw if raw.endswith("\n") or raw == "" else raw + "\n")
        return 0
    try:
        payload = json.loads(raw) if raw.strip() else {"screen": {"w": 0, "h": 0}, "elements": []}
    except json.JSONDecodeError as exc:
        print(f"compact_tree: {exc}", file=sys.stderr)
        return 2
    summary = compact(payload, limit=_limit("IOS_QA_MAX_ELEMENTS", 25), label_max=_limit("IOS_QA_LABEL_MAX", 80))
    if args.json:
        json.dump(
            {
                "screen": summary["screen"],
                "total": summary["total"],
                "shown": len(summary["shown"]),
                "elements": summary["shown"],
            },
            sys.stdout,
            indent=2,
        )
        sys.stdout.write("\n")
    else:
        sys.stdout.write(format_text(summary))
    return 0


if __name__ == "__main__":
    sys.exit(main())
