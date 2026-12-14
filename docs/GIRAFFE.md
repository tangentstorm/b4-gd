# b4-gd Giraffe Cart

**Date:** 2026-09-14 (America/New_York)  
**Project:** `/workspace/b4-gd`  
**Cart:** `/workspace/b4-gd/carts/giraffe.b4`  
**Proof PNG:** `/workspace/b4-godot-dig/giraffe-frame.png`  
**Source:** `giraffe-src/giraffe.b4i` + `sprites.txt` (gist tangentstorm/2486b2612ac911563f20017ee3d47334)

## Run (GUI)

```bash
export DISPLAY=:4
/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path /workspace/b4-gd
```

- Default cart is `res://carts/giraffe.b4`.
- Arrow keys / WASD: left / right / jump (`bL?` / `bR?` / `bU?`).
- F5 reloads the current cart.
- Override: pass user arg `cart=hello` or `cart=giraffe`, or use the cart picker (see `CARTS.md`).

## Run (headless proof → PNG)

```bash
/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
  --path /workspace/b4-gd --headless -- --proof
# writes /workspace/b4-godot-dig/giraffe-frame.png
```

## Cart contents

| Section | Notes |
|---------|--------|
| `__code__` | `giraffe.b4i` plus a trailing `;` so `^I 'p gm` runs in IMM mode |
| `__gfx__` | sprites 0–16 from `sprites.txt` (1/2/3 = stand/walk; **0x10** = ground) |
| `__map__` | platforms using tile `0x10` (row 3 strip + mid/high ledges) |
| `__palette__` | PICO-8 16 colors |

## Assembler / VM extensions (vs hello)

- **B4Asm:** named words (`:abs`, `:draw-map`, `:bL?`, …), calls via `cl`, macros `.i` / `.e` / `.t`, signed hex (`-4`, `$-C0`)
- **B4VM:** `ls` (signed imm byte @ `0x9C`), signed `geti`, `sh` with negative count (right shift)
- **B4Canvas:** `gm f` accepts packed **AARRGGBB** (e.g. `$66000000`) as well as palette indices

## Behaviour

Full update/render loop: gravity, ground (`gm g` tile `0x10`), walk/jump, friction, facing flip, walk-frame toggle. Proof holds right for 30 frames so the giraffe walks along the top platform.

## Gaps

- SFX (`jump.json`) not wired.
- Upstream gist has no `;` before bootstrap — cart adds one (required for IMM `^I 'p gm`).
- Opcode bytes follow b4-gd layout (`ls=0x9C`); not identical to JS `b4.mts` numbering.
