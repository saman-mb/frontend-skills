# Compact accessibility tree

The loop reads the UI tree as a short summary. The raw tree is large enough to crowd a prompt, and a full screenshot is large in a different way. The default output is a few lines: screen size, then one line per interactive control with type, label, identifier, and normalized center.

That summary-first shape is the idea in `screen_mapper.py` from [conorluddy/ios-simulator-skill](https://github.com/conorluddy/ios-simulator-skill). Their mapper turns an `idb` tree into a handful of lines so an agent can see a screen without spending the prompt on the raw hierarchy. `scripts/compact_tree.py` does the same job for the JSON `ios-sim-driver` prints from `tree`. It does not shell out to `idb`.

```sh
# from the ios-sim-driver skill, piped into this skill
scripts/sim_driver.sh tree | python3 /path/to/ios-qa-loop/scripts/compact_tree.py

# or a saved tree
python3 /path/to/ios-qa-loop/scripts/compact_tree.py tree.json
```

Default line:

```
screen 393x852
showing 1 of 1 interactive
Button "Continue" id=continue center=0.50,0.80
```

`center` is the middle of the element in the same 0...1 space `ios-sim-driver` uses for taps. Prefer `tap-id` with the `id` or the label. Use the center only when the control has no identifier.

| Flag or variable | Effect |
| --- | --- |
| (default) | Lines, capped |
| `--json` | The same rows as JSON |
| `--raw` | The input, unchanged. Use this only when the summary hid a control you must name |
| `IOS_QA_MAX_ELEMENTS` | Rows in the default output. Default 25 |
| `IOS_QA_LABEL_MAX` | Characters kept from a label or identifier. Default 80 |

Rows are controls that are hittable and enabled, and that have an identifier or an interactive type (button, text field, switch, cell, link, and the same family). `StaticText` is omitted, including a static label whose only handle is an identifier. The driver still has the full tree if you run `tree` again and pass `--raw`. Same input, same lines: rows sort by vertical center, then horizontal center.
