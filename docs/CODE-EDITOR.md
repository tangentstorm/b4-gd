# Code editor v1 — buffer edit + Run

**Date:** 2026-09-15 (America/New_York)  
**Project:** `/workspace/b4-gd`  
**Plan:** `CODE-EDITOR-PLAN.md`

## What it is

Smallest useful `__code__` editor: a `TextEdit` on the right panel (below palette / sprites / map) bound to an **in-memory** buffer seeded from `cart.code_text` on load.

- **Run (F5)** or **[Run (F5)]** button: `vm.clear()` → `gm.stop()` → keep live gfx/map/palette stores → assemble/run the **buffer** (`cart.code_text = buffer; cart.run_code(vm)`).
- Does **not** reload from disk and does **not** save to file (web = buffer-only).
- Pencil editors (palette / sprites / map) unchanged and stay authoritative for assets.
- Status line shows `U/R/I/anim` on success, or `asm error: …` on first assembler error (VM cleared again so it is not left half-booted).

## Controls

| Input | Action |
|-------|--------|
| Edit in **Code (__code__)** | Changes the buffer only |
| **Run (F5)** / **F5** | Assemble + boot from buffer |
| **F / F11** | Fullscreen — **ignored while the code TextEdit has focus** |

## Caveats

- **`;` ends IMM word definitions** in `B4Asm`. Breaking `;` before the boot tail `^I 'p gm` will fail assemble or skip `gm` start. UI hint reminds this.
- Assembler **warnings** (`push_warning`, e.g. unknown token) are **not** surfaced in the status line — only hard `_err` / `push_error` paths stop the run.
- No syntax highlight, REPL, multi-file, or download/save in v1.

## Files

- `scenes/Main.gd` / `Main.tscn` — UI + `_reboot_from_buffer`
- `game/B4Asm.gd` — `run()` returns first error string (or `""`)
- `game/Cart.gd` — `run_code()` returns that string
