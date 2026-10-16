Rofi-style launcher with three tabs, opened by swiping up from the centre of the bottom edge.

- **Apps**: every app, most used first, the top match nearest the thumb. Type to filter; the match is a filled `accent` row and typed letters are marked.
- **Run**: a real terminal (`Terminal`): output stacks upwards, the prompt sits at the bottom.
- **Files**: recent files with their folder; type to filter.
- Provide `tab`, `onTab`, `items` (apps `{name, hint?, glyph?}`), `files`, `query`, `onPick(item, tab)`, `user`, `history` (for Run). The tabs are always the bottom row.
