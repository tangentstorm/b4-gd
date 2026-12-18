# Draw tools and code highlighting (b4-gd #11)

Parity work with the Memory Browser (`b4/web/src/b4-grid-editor.ts` and
`cm6-lang-b4.mts`). A REPL is not in this change: the issue asks for it later.

## Draw tools

The Sprites tab and the Map tab have a tool row below the grid:
**Pen, Box, Line, Circle, Fill**. Click a button to select a tool.

| Tool | Action |
|------|--------|
| Pen | Paints the cell under the mouse. A drag paints each cell it passes. |
| Box | Drag from one corner to the other. A filled box is written on release. |
| Line | Drag from one end to the other. A Bresenham line is written on release. |
| Circle | Press on the center, drag out to the radius. A filled circle is written on release. The radius is the rounded distance from the press cell to the release cell. |
| Fill | A press fills each cell that has the value of the pressed cell and touches it (4 ways). |

- While the mouse drags, Box, Line and Circle show a preview. The data does not change until release.
- A drag past the edge of the grid stops at the last cell.
- The sprite editor writes the current color. The map editor writes the brush
  (the sprite picked in the Sprites tab).
- On the map, a right click still clears one cell. Fill works on the cells of
  the view (20x12) only, so it does not change cells that the user does not see.
- The Memory Browser has Circle and Fill for sprites only. Here both editors have all five tools.

The shape rules are in `editors/DrawTools.gd` (`B4DrawTools`), and both editors use them.

## Code highlighting

`editors/B4Highlighter.gd` (`B4Highlighter`, a `SyntaxHighlighter`) is set on the
`__code__` `TextEdit` in `Main.gd`. It uses the token rules of `B4Asm`: a line is
split at spaces, and the first `#` starts a comment to the end of the line.

| Kind | Tokens |
|------|--------|
| label | `:name`, `:R`, `:`, `;` |
| macro | `.i`, `.e`, `.t` and other `.x` macros |
| opcode | the `B4VM` op names (`ad`, `lb`, `rt`, ...) and `c0 c1 c2 n1 c4 gm tm ss ls ..` |
| register | `@A !B +C ^D` and `` `E `` |
| number | `$hex` (also `$-C0`), or bare hex with no lower case letters (`50`, `0D`) |
| char | `'x` |
| comment | `#` to the end of the line |

Calls of words (`abs`, `to-int`) have the plain color.

## Test

```
godot --headless --path . --import      # once per fresh checkout
godot --headless --path . --script res://tools/test_editor_tools.gd
```

It prints `ok:` / `FAIL:` lines, then `proof: PASS` or `proof: FAIL` (exit code 0 on PASS). No network, no files.
