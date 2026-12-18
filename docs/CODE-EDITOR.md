# Code editor v1 — buffer edit + Run

**Date:** 2026-09-15 (America/New_York)  
**Project:** `/workspace/b4-gd`  
**Plan:** `CODE-EDITOR-PLAN.md`

## What it is

Smallest useful `__code__` editor: a `TextEdit` on the **Code** tab of the right panel bound to an **in-memory** buffer seeded from `cart.code_text` on load.

- **Run (F5)** or **[Run (F5)]** button: `vm.clear()` → `gm.stop()` → keep live gfx/map/palette stores → assemble/run the **buffer** (`cart.code_text = buffer; cart.run_code(vm)`).
- Run does **not** reload from disk and does **not** save to file (web = buffer-only). **Save .b4** makes the file: see `CARTS.md`.
- Pencil editors (palette / sprites / map) unchanged and stay authoritative for assets.
- Status line shows `U/R/I/anim` on success, or `asm error (line N): …` on first assembler error (VM cleared again so it is not left half-booted).

## Layout (b4-gd #8)

The design size of this scene is 960×640. The project viewport is 1280×720 (the TermGrid scenes need it), so `Main.gd` sets `content_scale_size` to 960×640 in `_ready`. The old right column stacked palette, sprites, map and code (about 1000px), so the code editor was below the fold. The right column is now a `TabContainer` (`%Right`) with the tabs **Palette / Sprites / Map / Code**. The 320×200 play canvas stays on the left at 640×400.

The **Code** tab is full-height and has, from top to bottom:

- **Run (F5)**
- the `__code__` `TextEdit` (it gets the focus when the tab opens)
- a status line (`%CodeStatus`), updated each frame:
  - line 1: `loaded <path>`, `run buffer`, or `asm error (line N): <message>`
  - line 2: `U=… R=… I=… anim=…`
  - line 3: `stack(<depth>): <top 8 cells, hex, top last>`
  - then `no asm warnings`, or `asm warnings: N` and one `line N: <message>` for each warning (20 at most)

The left column keeps a short one-line status (`%StatusLabel`): result, `U/R/I/anim`, and `warnings=N`.

## Test

```
godot --headless --path . --import      # once per fresh checkout
godot --headless --path . --script res://tools/test_code_tab.gd
```

It prints `ok:` / `FAIL:` lines, then `proof: PASS` or `proof: FAIL` (exit code 0 on PASS). With a display, `-- shots=<dir>` saves one PNG for each tab.

## Controls

| Input | Action |
|-------|--------|
| Edit in **Code (__code__)** | Changes the buffer only |
| **Run (F5)** / **F5** | Assemble + boot from buffer |
| **F / F11** | Fullscreen — **ignored while the code TextEdit has focus** |

## Caveats

- **`;` ends IMM word definitions** in `B4Asm`. Breaking `;` before the boot tail `^I 'p gm` will fail assemble or skip `gm` start. UI hint reminds this.
- While the `TextEdit` (or another text control) has the focus, the game gets neutral keys, so typed letters and arrow keys do not move the giraffe. The animation continues. A click on the play canvas, or a change to another tab, gives the keys back to the game.
- Assembler **warnings** (e.g. `tm` on a VM with no terminal device) do not stop the run. An unknown token is a hard error, and the status line shows its line. `B4Asm.warnings()` returns them with their source line, and the Code tab status line shows them. Only hard `_err` / `push_error` paths stop the run.
- No REPL or multi-file in v1. Save / download and the cart picker came later: see `CARTS.md`.
- Syntax highlighting came later (b4-gd #11): `editors/B4Highlighter.gd` colors labels, macros, opcodes, registers, numbers, chars and comments. See `DRAW-TOOLS.md`.

## Files

- `scenes/Main.gd` / `Main.tscn` — UI + `_reboot_from_buffer`
- `game/B4Asm.gd` — `run()` returns first error string (or `""`); `warnings()` / `error_line()` describe the last run
- `tools/test_code_tab.gd` — headless test of the tabs and the Code tab
- `game/Cart.gd` — `run_code()` returns that string
