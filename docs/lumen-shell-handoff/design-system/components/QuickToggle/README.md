A pill toggle: icon, label, one-line state, and an optional menu arrow.

- Provide `label`, `icon`, `subtitle` (the state in words: "oasis", "Off"), `on`, `onToggle`, `menu`, `onMenu`.
- On = `accent` fill with `on-accent` text; off = `tile`. The subtitle always spells out the state, so colour is never the only signal.
- The arrow is its own 40px-wide button behind a `border` divider; it opens that setting's list (networks, devices).
