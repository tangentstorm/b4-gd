# b4-gd Web Export (HTML5/WASM) — PART 1 handoff

**Date:** 2026-09-15 (America/New_York) — **code editor v1 refresh**  
**Prior:** 2026-09-15 #573 fullscreen; 2026-09-14 initial export  
**Godot:** 4.7.2.stable (`/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64`)  
**Project:** `/workspace/b4-gd`  
**Preset:** `Web` in `/workspace/b4-gd/export_presets.cfg`  
**Export dir (static files):** `/workspace/b4-godot-dig/web-export/`

## What's new in this refresh (code editor v1)

- Editable **Code (__code__)** `TextEdit` + **Run (F5)** — assemble from in-memory buffer (not disk); no save-to-file
- F5 / Run keeps live sprite/map/palette stores; status shows U/R/I/anim or first asm error
- **F / F11** fullscreen skipped while code editor focused (see `FULLSCREEN.md` + `CODE-EDITOR.md`)
- Still includes #573 playable fullscreen (sidebar hide + web Fullscreen API)

## Deploy target (PART 2 — cornerbot)

| Item | Value |
|------|--------|
| Public URL | **https://b4vm.org/godot/** |
| Serve path | `/web/serve/b4vm.org/godot/` |
| Site root `/` | Memory Browser — **do not** overwrite |

Copy the **contents** of `/workspace/b4-godot-dig/web-export/` into `/web/serve/b4vm.org/godot/` so that `index.html` is served at `/godot/` (or `/godot/index.html`).

### Subpath / relative assets

All asset references are **relative** (`index.js`, `index.wasm`, `index.pck`, icons).  
`GODOT_CONFIG.executable` is `"index"` (loads sibling `index.wasm` / `index.pck`).  
This works under `https://b4vm.org/godot/` — **do not rewrite to absolute `/…` paths**.

## Default cart

- Default cart: `res://carts/giraffe.b4` (`Main.gd` `CART_PATH`)
- Pack includes **both** `giraffe.b4` and `hello.b4` (`include_filter="*.b4"`, no exclude)
- Cart picker + **Save .b4** (browser download) are in the UI: see `CARTS.md`

## Threading / headers

**Non-threaded export** (`variant/thread_support=false` → `GODOT_THREADS_ENABLED = false`).

- **No COOP/COEP required** for SharedArrayBuffer
- Static nginx can Just Work with correct MIME types

### MIME types (recommended for nginx)

| Extension | Content-Type |
|-----------|--------------|
| `.wasm` | `application/wasm` |
| `.js` | `application/javascript` or `text/javascript` |
| `.pck` | `application/octet-stream` |
| `.html` | `text/html` |
| `.png` | `image/png` |

Optional: gzip/brotli `index.wasm` and `index.pck` (large).

**Do not** set COOP/COEP unless you switch to a threaded export later.

## File list (`/workspace/b4-godot-dig/web-export/`)

| File | Role | ~Size |
|------|------|-------|
| `index.html` | Shell / boot | 5.4K |
| `index.js` | Engine loader | 274K |
| `index.wasm` | Engine (nothreads release) | 38M |
| `index.pck` | Game pack (giraffe cart) | ~71K |
| `index.png` | Boot splash | 21K |
| `index.icon.png` | Favicon | 5.7K |
| `index.apple-touch-icon.png` | Touch icon | 12K |
| `index.audio.worklet.js` | Audio worklet | 7.2K |
| `index.audio.position.worklet.js` | Audio position worklet | 3.0K |

## Local smoke-test

```bash
cd /workspace/b4-godot-dig/web-export
python3 -m http.server 8765
# open http://127.0.0.1:8765/
```

Python’s `http.server` already serves `.wasm` as `application/wasm`.

### Smoke results (this box)

- Static serve: **OK** — `index.html` / `.wasm` / `.pck` / `.js` 200 with correct MIME (`python3 -m http.server`)
- Pack: `giraffe.b4` and `hello.b4` present (that line was true for the Sep 2026 pack: `hello.b4` absent)
- Config: **`GODOT_THREADS_ENABLED = false`** (single-threaded / no COOP-COEP)
- Browser playtest (Chrome + WebGL2): **OK** (2026-09-14 baseline)
  - Console: `Godot Engine v4.7.2.stable` · `OpenGL ES 3.0 (WebGL 2.0)` · `single-threaded`
  - Console: `loaded res://carts/giraffe.b4 | U=301 R=457 I=280 anim=true`
  - Proof shot: `/workspace/b4-godot-dig/web-export-smoke.png`
- **2026-09-15:** re-exported after #573 fullscreen; headless `--proof` still OK
- **2026-09-15 (later):** re-exported after **code editor v1**; headless `--proof` still OK (`U=301 R=457 I=280 anim=true`)

## Re-export

```bash
# Templates already installed:
#   ~/.local/share/godot/export_templates/4.7.2.stable/
#   (web_*.zip + web_nothreads_*.zip)

/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
  --headless --path /workspace/b4-gd \
  --export-release "Web" /workspace/b4-godot-dig/web-export/index.html
```

## Controls (in-game)

- Arrows / WASD: move · jump (Z/X also jump)
- **F / F11 / [Fullscreen]:** playable fullscreen (sidebar hide + web Fullscreen API); **not while code TextEdit focused**
- **Esc:** exit fullscreen
- **F5 / Run:** assemble + boot from code buffer (not disk)
- Code panel: edit `__code__` buffer (care with `;` before `^I 'p gm`)

## Out of scope (PART 1)

- No push to GitHub required
- No deploy to b4vm.org (cornerbot PART 2)
- Memory Browser / site root unchanged
- Code editor v1 shipped → see `CODE-EDITOR.md` (plan: `CODE-EDITOR-PLAN.md`)
