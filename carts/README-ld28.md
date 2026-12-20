# ld28.b4

Ludum Dare 28 live map-editor, ported from CoffeeScript + d3 to b4 (see [b4-gd#6](https://github.com/tangentstorm/b4-gd/issues/6)).
All the game logic, the tool bar and the drawing are b4 code in the `__code__` section. The Godot host only gives the mouse (register `W`) and the frame tick (`T`), and runs `:U` and `:R`.

## Run

The main scene (`scenes/Main.tscn`) runs gm canvas carts:

```bash
godot --path . -- cart=ld28
```

Or start with no arguments and select `ld28` in the `Cart:` picker.
The b4 source is in the code tab. Edit it and press Run to assemble the edited buffer.

## Use

- Click a color in the tool bar below the grid to select a tool: empty, wall, door, hero, baddie, gold.
  A white frame marks the tool.
- Click or drag on the 24x16 grid to paint with the tool. The hero tool moves the one hero.
- The hero falls one cell every other frame until a wall or the bottom row stops it.

## Memory and registers

- Room: 384 bytes (one tile per cell) at `$4000`, far above the code.
- `A` hero cell, `B` tool, `C` mouse button of the last frame (a tool is picked only on a new press).

## Not in this port

- Levels in `localStorage` (load / save / new). Use Save .b4 to keep the cart; the room is RAM only.

## Test

```bash
godot --headless --path . --script res://tools/test_ld28.gd
```
