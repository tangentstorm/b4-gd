# b4-gd Hello Cart — HOWTO

**Date:** 2026-09-14 (America/New_York)  
**Godot:** 4.7.2 at `/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64`  
**Project:** `/workspace/b4-gd`  
**Proof PNG:** `/workspace/b4-godot-dig/hello-frame.png`  
**Preview:** `/workspace/b4-godot-dig/hello-window.png`

## Run (GUI)

```bash
export DISPLAY=:4   # box X display
/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 --path /workspace/b4-gd
```

- Arrow keys / WASD move the player sprite (Forth `:U` reads `Q`).
- F5 reloads `res://carts/hello.b4`.
- Right panel: palette swatches, sprite sheet + pencil, map pencil (LMB place / RMB erase).

## Run (headless proof → PNG)

```bash
/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
  --path /workspace/b4-gd --headless -- --proof
# writes /workspace/b4-godot-dig/hello-frame.png
```

## CLI smoke test (must stay green)

```bash
printf '%s\n' '%C' '1 2 ad' '?d' '%q' \
  | /workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
      --path /workspace/b4-gd --headless --script res://cli.gd
# → ds: [3]
```

## Cart format (`.b4` — single file, PICO-8 spirit)

| Section | Contents |
|---------|----------|
| `__code__` | Minimal b4i: `:I` / `:U` / `:R` asm bodies ending `;`, then `^I 'p gm` |
| `__gfx__` | Sprite sheet hex — 256×16×16, **32 hex chars/row**, sprites separated by blank lines |
| `__map__` | 64×64 tile indices, 128 hex chars/row (2 chars = 1 sprite index) |
| `__palette__` | Up to 256 lines of `RRGGBB`; first 16 = PICO-8 |

Sample: `b4-gd/carts/hello.b4`  
Loader: `game/Cart.gd` + `game/B4Asm.gd`.

## `gm` contract (web `b4-gm.mts`, opcode **0xA0**)

Host-side graphics (not VM VRAM). Command char on stack.

| Cmd | Stack | Effect |
|-----|-------|--------|
| `f` | color | set fill color |
| `X` | — | clear screen |
| `b` | x y w h | fill box |
| `c` | cx cy r | fill circle |
| `s` | si x y | draw sprite |
| `F` | si x y | draw sprite flipped H |
| `v` | — | invert screen |
| `g` | x y → tile | map get |
| `M` | mx my sx sy w h | draw map region |
| `m` | → x y | mouse |
| `p` / `P` | — | start / stop 30fps loop |

**Frame loop:** write `T`, `W`, `Q` then `imrun U` then `imrun R`.  
**Bootstrap:** `:I` / `:U` / `:R`, then `^I 'p gm`.

## Layout

```
b4-gd/
  B4VM.gd           # 64K RAM, add_op, register ops, imrun
  cli.gd
  game/             # B4Gm, B4Canvas, stores, Cart, B4Asm
  editors/          # sprite / map / palette (pencil)
  scenes/Main.tscn
  carts/hello.b4
```

## Stubbed / gaps vs web Memory Browser

- No full b4i/BIOS dictionary — cart assembler is a subset.
- No CodeMirror REPL / snippets.
- Editors: pencil only (no box/line/circle/fill).
- No cart save UI yet (`B4Cart.serialize` exists).
- No gamepad → `Q`.
- Core opcode *bytes* still follow b4-gd enum (RV/WV); **gm=0xA0** + Forth contract match web.
- DISPLAY window capture flaky under llvmpipe; `--proof` canvas PNG is authoritative.

## Verified

- Forth `:I`/`:U`/`:R` assembled; `'p gm` starts loop; `T` ticks; `Q` moves `X`.
- Headless proof PNG non-black (map + player on PICO-8 dark-blue clear).
- `cli.gd`: `1 2 ad` → `ds: [3]`.
