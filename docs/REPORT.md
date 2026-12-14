# b4 → Godot dig (game-focused port)

**Date:** 2026-09-14 (America/New_York)  
**Ticket context:** Memnar #450 — dig into b4 for a game-focused Godot port  
**Clones:** `/workspace/b4`, `/workspace/b4-gd` (shallow), plus sparse `/workspace/j-talks` for the noted B4vm scene  
**Box Godot:** `/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64` → `4.7.2.stable.official`

---

## 1. What is in `b4/web/` (live “Memory Browser”)

Live site title matches: **“b4 - Memory Browser”** (canvas + REPL) at https://b4vm.org/ (fetch of the live URL returned 422 from this environment’s fetch provider; local tree is the source of truth).

### Structure

```
web/
  index.html          # shell UI: REPL | 320×200 canvas | bottom tabs
  package.json        # vite + TS; depends on @tangentstorm/b4 (../js)
  vite.config.ts      # aliases ../js/*.mts in development
  src/
    main.ts           # boot: share VM between <b4-repl> and mem-browser; initVG
    b4-gm.mts         # “gm” game opcode ($A0) + 30fps loop
    b4-canvas.ts      # <b4-canvas> HTMLCanvasElement wrapper
    b4-sprites.ts     # sprite sheet + map store (localStorage)
    b4-palette.ts     # 256-color palette (PICO-8 base 16)
    b4-palette-editor.ts
    b4-grid-editor.ts # sprite editor + map editor (mode=sprite|map)
    b4-snippets.ts    # CodeMirror snippet runner → vm.b4i
    b4-help.ts        # in-app opcode / gm reference
    b4-mem-browser.ts # local copy / wrapper (also uses @tangentstorm/b4/mem-browser)
    cm6-lang-b4.mts   # CodeMirror b4a language
```

**Boot path:** `index.html` → `/src/main.ts` → loads `@tangentstorm/b4/repl` (creates VM) → `browser.setVM(vm)` → `initVG(vm)` registers `gm` and wires play/pause.

**VM lives in** `/workspace/b4/js/` (`b4.mts`, `b4-repl.mts`, `b4-mem-browser.mts`, …), not inside `web/`. Web is a Vite front-end on top of that package.

### Pico-8-like graphics model (yes — intentionally)

| Asset | Spec | Storage |
|-------|------|---------|
| **Sprites** | 256 sprites × **16×16** pixels, 1 byte/pixel (palette index). Color **0 = transparent**. | `localStorage['b4-sprites']` base64 of 65536 bytes |
| **Map** | **64×64** tile grid; each cell = sprite index (0 = empty) | `localStorage['b4-map']` base64 of 4096 bytes |
| **Palette** | **256** colors, AARRGGBB; default first 16 = **PICO-8**; 16–31 grayscale; 32–255 hue ramps | `localStorage['b4-palette']` JSON number[] |
| **Screen** | Fixed **320×200** canvas, `image-rendering: pixelated` | DOM `<b4-canvas>` |

Editors (`b4-grid-editor`) give pencil/box/line/circle/fill for sprites, tile placement for maps, hex import/export of sprites (2 hex chars per pixel, blank-line-separated sprites) — same spirit as PICO-8’s sprite/map/palette tabs.

### Game / graphics architecture (`b4-gm.mts`)

Custom opcode **`gm` at `0xA0`**, invoked as `lb 'X gm` (char command on stack):

| Cmd | Meaning |
|-----|---------|
| `f` | set fill color |
| `X` | clear screen |
| `b` | draw box `(x y w h --)` |
| `c` | draw circle `(cx cy r --)` |
| `s` | draw sprite `(si x y --)` |
| `F` | draw sprite flipped H |
| `v` | invert screen |
| `g` | map get `(x y -- tile)` |
| `M` | draw map region `(mx my sx sy w h --)` |
| `m` | push mouse x,y |
| `p` / `P` | start / stop 30fps loop |

**Frame loop:** writes registers **`T`** (tick), **`W`** (packed mouse), **`Q`** (key bitmask: L/R/U/D + gamepad) then `imrun` of **`U`** (update) and **`R`** (render). Bootstrap: define `:I` / `:U` / `:R`, then `^I 'p gm`.

**Summary:** web graphics are **host-side** (JS canvas + localStorage assets), not memory-mapped VRAM inside the VM. The VM only calls out through `gm` / register callbacks. That is the porting boundary for Godot.

---

## 2. Godot repo state (`b4-gd`)

**Location:** https://github.com/tangentstorm/b4-gd → cloned at `/workspace/b4-gd`  
**GitHub description:** “b4 vm in gdscript (godot 4.2)”  
**Actual `project.godot`:** `config/features=PackedStringArray("4.3", "GL Compatibility")`  
**Latest commit:** `0aef1c5` “upgrade to godot 4.3” (2024-10-28) — single-commit repo history on main.

### Files (no scenes, no README in tree)

| File | Role |
|------|------|
| `B4VM.gd` | Core VM: stacks, 1KB RAM, string-dispatch `run_op`, `step`, `dis` |
| `cli.gd` | `SceneTree` headless REPL / debugger (`%s`, `?d`, `:addr …`, ops, registers) |
| `project.godot` | Minimal; **no `run/main_scene`** |
| `icon.svg` | Project icon only |

### What already works

- Core arithmetic / stack / memory / control ops sufficient for `b4-tests.org` via `test-b4-gd` (expects `$GODOT --path ../b4-gd --headless --script cli.gd`).
- Verified on box: `1 2 ad` → data stack `[3]`; hex push works.
- Import under Godot **4.7.2** succeeds (creates `.godot/`, `.uid` files).

### Gaps vs current JS / web game stack

- **No graphics:** no canvas, sprites, map, palette, `gm` opcode, or game loop.
- **Tiny RAM:** `ram.resize(1024)` vs JS `Uint8Array(4096)` (and doc layout expecting BIOS up to `0xFFF` + apps from `0x1000`).
- **No `b4i` / BIOS / dictionary** — CLI only, not the interactive assembler used on the web.
- **No `addOp` / custom op hook** (JS has `addOp` used by `initVG`).
- **No main scene / UI** — cannot “Run Project” without defining one.
- Opcode set is the **modern** b4 set (aligned with tests), but incomplete relative to full JS VM.

### Related: `j-talks` `wip/scenes/B4vm.gd` (relevant, not a drop-in)

- Path: `/workspace/j-talks/wip/scenes/B4vm.gd` (+ `B4CPU.tscn`, `B4Cell.gd`).
- **Different / older opcode enum** (`B4Op` starting at `0x80`, 64KB `mem`, `rs` naming) — **not** the same as `b4-gd/B4VM.gd`.
- `B4CPU.tscn` is Godot **format=2** (3.x-era), references missing `gslib/GsColorGrid.gd` / `GsGrid.gd` and `res://B4vm.gd` (file actually under `wip/scenes/`).
- Useful as **UI inspiration** (color grid + cell grid + step/run/pause over RAM), not as the VM to extend for a port synced with `b4-tests.org`.

Also nearby ecosystem (not cloned for this dig): `pico-games`, `tangentsprites`, `fnarbmlyx` (gamesketchlib / gestalt in Godot).

---

## 3. Godot on the box — commands tried

| Command | Result |
|---------|--------|
| `Godot_v4.7.2… --version` | `4.7.2.stable.official.ed1daf0bf` |
| `--path /workspace/b4-gd --headless --import --quit` | **Exit 0** — scan, reimport `icon.svg`, editor layout DONE |
| `--path … --headless --quit` | **Error:** `Can't run project: no main scene defined` (expected) |
| `--path … --headless --quit-after 1` | Same main-scene error; timeout wrapper exit 124 |
| `printf '%C\n1 2 ad\n?d\n%q\n' \| … --headless --script res://cli.gd` | **Exit 0**, printed `ds: [3]` |
| `DISPLAY` | `:4` present; `Xvfb` / `xvfb-run` available — GUI possible but **not required** for CLI/import |

**Conclusion:** 4.7.2 runs the 4.3-targeted project fine for headless script use. Blocking issues are product gaps (no main scene / no game layer), not engine version.

---

## 4. Concrete port plan (game-focused Godot b4)

### Reuse from `/web/` (formats & semantics)

1. **Sprite blob:** 65536 bytes, 256×(16×16), index 0 transparent.  
2. **Map blob:** 4096 bytes, 64×64 sprite indices.  
3. **Palette:** 256 × AARRGGBB; ship PICO-8-16 defaults.  
4. **`gm` command set + U/R/I/Q/W/T contract** — keep Forth-side game code portable between web and Godot.  
5. Hex sprite import/export strings if you want shared asset pipelines with the browser editor.

Prefer **file-backed** assets in Godot (`res://assets/sprites.bin`, `map.bin`, `palette.hex`) instead of localStorage; optionally add a tiny importer that accepts the same base64/hex as web.

### Keep / grow from `b4-gd`

1. `B4VM.gd` as the tested core — extend rather than rewrite from j-talks.  
2. `cli.gd` + `test-b4-gd` / `b4-tests.org` as the correctness gate while graphics land.  
3. Bump `config/features` to include `4.7` (or leave 4.3; 4.7.2 already opens it).

### Gaps to fill (priority order)

1. Grow RAM (≥4K, ideally 64K+ to match j-talks/docs).  
2. `add_op` / dispatch table for custom ops (`gm` = `0xA0`).  
3. `B4Canvas` / `ImageTexture` + `TextureRect` or `Sprite2D` at 320×200 (nearest neighbor).  
4. `B4SpriteStore` + palette loaders matching web layouts.  
5. `_process` / timer game loop mirroring `animationFrame` (30 fps): update Q/W/T → run U → run R.  
6. Main scene: canvas + optional minimal REPL or “run cartridge” button.  
7. Later: in-editor sprite/map tools (port grid-editor UX) or just load assets authored in the web IDE.

### First prototype milestone (suggested)

**Goal:** “Hello cart” — load a hard-coded 1–2 sprite + tiny map, draw via `gm`, run a Forth update/render loop for a few seconds headless or with window.

Concrete steps:

1. Add `Main.tscn` with `B4VM` node + `TextureRect` (320×200).  
2. Implement `SpriteStore.gd` + `Palette.gd` (constants matching `b4-sprites.ts` / `b4-palette.ts`).  
3. Port `initVG` drawing cmds to GDScript on the VM (`gm` handler drawing into an `Image`).  
4. Seed sprite #1 with a solid color / simple pattern; map cell (0,0)=1; Forth: clear, `M` or `s`, then `'p gm` with `:R` redraw.  
5. Wire arrows into `Q`; move a sprite with `:U`.  
6. Keep `cli.gd` green on `b4-tests.org`.

**Success criteria for milestone:** headless or DISPLAY run shows non-black frame (or Image saved to PNG); Forth can call `'s gm` / `'M gm`; loop ticks `T`.

### Suggested layout for a game-focused fork

```
b4-gd/   (or new b4-gd-game)
  B4VM.gd          # extend
  cli.gd           # keep for tests
  game/
    B4Gm.gd        # gm opcode + loop
    B4Canvas.gd
    SpriteStore.gd
    Palette.gd
  scenes/Main.tscn
  assets/sprites.bin  map.bin  palette.hex
```

---

## 5. Blockers / watch-outs

- **No main scene** today — project won’t “Run” until one is added.  
- **b4-gd RAM and opcode surface lag JS** — BIOS-sized programs and full `b4i` need more work before “full web parity.”  
- **j-talks B4vm is a fork of an older ISA** — do not merge blindly.  
- **Godot README vs project.godot** mismatch (4.2 vs 4.3); box is 4.7.2 — all fine so far.  
- Live **b4vm.org** not fetchable here (422); use local `web/` for architecture.  
- Import under 4.7.2 dirties tree (`.uid`, rewritten `.import`) — don’t commit unless intentional.

---

## 6. File inventory snapshots

**`web/` (17 files):** Vite app as listed in §1.  
**`b4-gd/` source:** `B4VM.gd`, `cli.gd`, `project.godot`, `icon.svg`(+.import), git metadata.  
**Verified clones:** `git remote` → `https://github.com/tangentstorm/b4.git` and `…/b4-gd.git`.
