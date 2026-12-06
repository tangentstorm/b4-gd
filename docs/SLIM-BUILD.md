# Memnar #571 — Slimmer Godot 4.7.2 web build (b4-gd giraffe cart)

**Date:** 2026-09-15 (America/New_York)  
**Status:** Report only — **no deploy**, live `https://b4vm.org/godot/` untouched.  
**No custom wasm this run** (would need emsdk + Godot 4.7.2 source + multi-hour SCons).

| | |
|--|--|
| Project | `/workspace/b4-gd` |
| Current export | `/workspace/b4-godot-dig/web-export/` |
| Editor | `/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64` (`4.7.2.stable.official.ed1daf0bf`) |
| Templates | `~/.local/share/godot/export_templates/4.7.2.stable/` (`web_nothreads_release.zip`) |
| Preset | Web, **NON-threaded** (`variant/thread_support=false`) |
| Renderer | `gl_compatibility` (project.godot) |

---

## TLDR

| Question | Answer |
|----------|--------|
| Feasible? | **Yes for load-time win without rebuilding the engine.** Custom slim wasm is also feasible later, but not this run. |
| Before → after (gzip) | **KEY download ~39.9 MB → ~10.2 MB gzip** (wasm alone **39.51 → 10.05 MB**). Brotli q11: wasm **7.10 MB**, KEY **~7.21 MB**. |
| Top recommendation | **(A) nginx compression first** — live serves **uncompressed** wasm today (`Content-Length: 39514754`, no `Content-Encoding`). That is the win Michal felt. Then optional (D) custom template when you can spare a build afternoon. |

---

## 1. Precise sizes (current `web-export/`)

Measured on this box 2026-09-15. Gzip = Python `gzip.compress(level=9)` (≈ nginx `gzip_comp_level 9` / precompressed `.gz`). Brotli = `brotli` Python. Wasm **q11 = 7,095,787 bytes in ~81 s** this run (earlier attempt died mid-measure). Intermediate q4/q5/q6 also recorded.

### Per-file

| File | Raw (bytes) | Raw | gzip-9 | brotli | Notes |
|------|------------:|-----|-------:|-------:|-------|
| `index.wasm` | 39,514,754 | 39.51 MB | **10,054,758 (10.05 MB)** | **7,095,787 (7.10 MB) q11**; also q5=8.30 / q6=8.18 | Dominates everything |
| `index.js` | 279,815 | 0.28 MB | 68,471 | 59,854 (q11) | |
| `index.pck` | 70,840 | 0.07 MB | 53,546 | 52,423 (q11) | Game pack — **tiny vs wasm** |
| `index.html` | 5,435 | — | 2,181 | 1,703 (q11) | |
| `index.audio.worklet.js` | 7,298 | — | 2,194 | 1,820 (q11) | Present even though SFX unwired |
| `index.audio.position.worklet.js` | 2,973 | — | 1,161 | 895 (q11) | |
| `index.png` | 21,443 | — | 19,328 | 19,366 (q11) | Splash; already compressed |
| `index.icon.png` | 5,771 | — | 5,794 | 5,775 (q11) | Negligible |
| `index.apple-touch-icon.png` | 11,974 | — | 11,997 | 11,978 (q11) | Negligible |
| **KEY** (wasm+js+pck+html+worklets) | **39,881,115** | **39.88 MB** | **10,182,311 (~10.18 MB)** | **7,212,482 (~7.21 MB)** (wasm@q11 + rest@q11) | What browsers actually need to boot |
| **ALL files** | **39,920,303** | **39.92 MB** | **10,219,430 (~10.22 MB)** | **7,249,601 (~7.25 MB)** (all @ q11) | |

Gzip level sensitivity (wasm only): gzip-6 = **10.11 MB**, gzip-9 = **10.05 MB** — almost identical. Nginx default level 6 is fine.

Brotli wasm band: q4 = 9.08 MB, q5 = 8.30 MB, q6 = 8.18 MB, **q11 = 7.10 MB (7,095,787 bytes, ~81 s)**.

### Live site (verified)

```
GET https://b4vm.org/godot/index.wasm
Accept-Encoding: gzip, br
→ 200 application/wasm
→ Content-Length: 39514754
→ (no Content-Encoding)
```

**Compression is not on.** Users download the full ~39.5 MB wasm. Same for `index.js`.

---

## 2. Official custom-template path (Godot 4.7)

Docs (stable 4.7):

- [Compiling for the Web](https://docs.godotengine.org/en/4.7/engine_details/development/compiling/compiling_for_web.html)
- [Optimizing a build for size](https://docs.godotengine.org/en/4.7/engine_details/development/compiling/optimizing_for_size.html)
- [Engine compilation configuration editor](https://docs.godotengine.org/en/4.7/tutorials/editor/using_engine_compilation_configuration_editor.html) → `.gdbuild` / `build_profile=`

### Requirements

- **Emscripten 4.0.0+** (`emcc` on PATH via emsdk)
- Python 3.9+, SCons 4.4+
- Godot source **tag/commit matching 4.7.2** (`ed1daf0bf` / `4.7.2-stable`)
- Prefer **≥12–16 GB RAM** if using `lto=full` (box has ~15 GiB total — borderline; may need `lto=thin` or no LTO)

### Baseline nothreads release (matches current preset)

```bash
# after: git clone + checkout 4.7.2-stable; emsdk activate; source emsdk_env.sh
scons platform=web target=template_release threads=no
# → bin/godot.web.template_release.wasm32.zip
# rename to web_nothreads_release.zip (or point export_presets custom_template/release)
```

Official web templates already use **size** optimization by default. Extra levers from the size doc:

```bash
scons platform=web target=template_release threads=no \
  optimize=size_extra \
  lto=full \
  debug_symbols=no \
  disable_3d=yes \
  disable_physics_2d=yes \
  disable_physics_3d=yes \
  module_text_server_adv_enabled=no \
  module_text_server_fb_enabled=yes \
  javascript_eval=yes \
  build_profile=/path/to/b4-gd.gdbuild
```

Optional `custom.py` / `profile=` to turn off unused `module_*=no` (gltf, openxr, webrtc, multiplayer, ogg/vorbis/mp3 if no audio, etc.).

Install: put zip where export templates expect it, **or** set `custom_template/release=` in `export_presets.cfg` to the built zip/wasm path Godot expects for Web.

Then re-export:

```bash
/workspace/tools/godot/Godot_v4.7.2-stable_linux.x86_64 \
  --headless --path /workspace/b4-gd \
  --export-release "Web" /workspace/b4-godot-dig/web-export-slim/index.html
```

---

## 3. Safe-to-disable vs must-keep (this game)

Scanned: `project.godot`, `export_presets.cfg`, all `*.gd` / `Main.tscn`.

### What the cart actually uses

| Area | Reality |
|------|---------|
| Rendering | 2D only: `Image` → `ImageTexture` → `TextureRect`; `gl_compatibility` |
| Physics | **Forth/VM physics in `B4VM` / `B4Gm`** — **not** Godot PhysicsServer / bodies |
| 3D | **None** |
| Audio / SFX | **Not wired** (worklets still ship from template) |
| Networking | None |
| XR / OpenXR / WebRTC / multiplayer | None |
| GUI | `Control`, `HBox`/`VBox`, `Label`, `Button`, `TextureRect`, **`TextEdit`** (code buffer), custom editor Controls |
| Input | Keyboard (`Input` / `_unhandled_input`) |
| IO | `FileAccess` for `.b4` carts; proof-only `Image.save_png` |
| Web extras | **`JavaScriptBridge.eval`** for playable fullscreen (`FULLSCREEN.md`) |

### Must keep

- `module_gdscript_enabled`
- 2D / canvas / Image / ImageTexture path (core)
- Basic GUI: Control, containers, Label, Button, TextureRect
- **Text server** (Labels + TextEdit): prefer **fallback** (`module_text_server_fb_enabled=yes`, adv=no) — Latin UI only
- **`javascript_eval=yes`** (or keep default) — fullscreen uses JS bridge
- FileAccess / OS / DisplayServer / Input
- PNG **encode** only needed for headless proof/screenshot paths — optional for pure web player

### Safe to disable (high confidence)

| Flag / module | Why safe for giraffe cart |
|---------------|---------------------------|
| `disable_3d=yes` | No 3D nodes/APIs |
| `disable_physics_2d=yes` / `disable_physics_3d=yes` | Physics is in-Forth |
| `module_godot_physics_*`, `module_jolt_*` | Unused |
| `module_gltf`, `fbx`, `csg`, `gridmap`, `meshoptimizer`, `vhacd`, `raycast` | 3D/mesh pipeline unused |
| `module_openxr`, `mobile_vr`, `webxr` | No XR |
| `module_multiplayer`, `enet`, `webrtc`, `websocket`, `upnp`, `mbedtls`, `jsonrpc` | No net |
| `module_ogg`, `vorbis`, `mp3`, `theora`, `interactive_music` | SFX/music not wired |
| `module_navigation_2d/3d` | No nav |
| `module_camera`, `noise`, `regex` (if unused), `zip`, most image codecs beyond what you need | Dead weight |
| Vulkan / openxr build toggles | Web GL compat path |

### Keep or strip carefully

| Item | Note |
|------|------|
| **`disable_advanced_gui=yes`** | Docs disable **TextEdit**, RichTextLabel, Tree, FileDialog, etc. **Current Main.tscn has `TextEdit` (`CodeEdit`).** Safe only for a **player-only** scene that drops the code buffer (and any advanced widgets). Editors themselves are plain `Control` + draw — OK with advanced GUI off. |
| `module_svg` | `icon.svg` at edit time; web export already rasterizes icons — likely dispensable for template |
| `minizip` / zip | Usually leave unless you confirm nothing needs it |
| Audio worklets in export | Harmless bytes; stripping needs template without audio or unused code elimination via build profile |

### Confidence

- **High** on 3D / Godot-physics / net / XR / media modules for *this* cart.  
- **Medium** on aggressive `modules_enabled_by_default=no` allowlists — need a smoke export.  
- **High** that **pck trimming does not move the needle** (see §6).

---

## 4. Before / after table (uncompressed + gzipped)

### A — Compression only (nginx gzip/br on *current* official wasm)

| Bundle | Raw now | After gzip-9 | After brotli (~q5–6) | Confidence |
|--------|--------:|-------------:|---------------------:|------------|
| wasm | 39.51 MB | **10.05 MB** | **7.10 MB (q11)** | **Measured** (gzip/br on disk); live not yet serving it |
| KEY boot set | 39.88 MB | **10.18 MB** | **7.21 MB (q11)** | **Measured** |
| pck | 0.07 MB | 0.05 MB | 0.05 MB | Measured — irrelevant vs wasm |

**Δ load:** ~**30 MB saved** on the wire with gzip alone (~74% wasm reduction).

### B — Player-only scene + compression

| Change | Raw impact | Gzip impact | Confidence |
|--------|------------|-------------|------------|
| Drop editors + TextEdit from pck | Maybe **−5 to −20 KB** pck | Negligible | High — editors+scripts ≪ 70 KB pck; pck is **0.18%** of raw KEY |
| Same official wasm | **Unchanged 39.5 MB** | Still ~10 MB gzip | High |

Player-only is a **UX** win (cleaner play page), **not** a download win.

### C — Custom slim template (estimates, not built this run)

Community / docs ballpark for 2D web with `disable_3d`, fallback text server, modules stripped, `optimize=size_extra`, LTO:

| Stage | Raw wasm (est.) | Gzip (est.) | Confidence |
|-------|----------------:|------------:|------------|
| Official nothreads (now) | 39.5 MB | 10.1 MB | Measured |
| + disable_3d + no physics + fallback text + obvious modules | ~22–28 MB | ~6–8 MB | **Medium** (docs ~15% for 3D alone; blogs report larger cuts with module nuking) |
| + aggressive `.gdbuild` / allowlist (jion-style) | ~15–20 MB? | ~3.5–6 MB? | **Low–medium** — needs real build + smoke test |

**Do not treat blog “3 MB” as a promise** for Godot **4.7.2** without reproducing on this tag.

### D — Combo (compress + later custom)

Best long-term: compress **whatever** wasm you ship. Custom template multiplies with gzip/br (smaller raw → smaller compressed).

---

## 5. Tradeoffs

| Topic | Notes |
|-------|--------|
| **Box build time** | First web template: often **1–3+ hours** (emsdk install + Godot compile + LTO link). This box: 8 vCPU, ~15 GiB RAM, **no emsdk**, **no godot source**, **57 GiB free** — enough disk, RAM tight for `lto=full`. **Stopped here; did not start overnight SCons.** |
| **Future carts** | Same slim template OK if carts stay 2D Image-canvas + Control UI + no Godot physics/audio/net. New features (SFX, TileMap, 3D, TextEdit-in-player) may force template rebuild. |
| **Maintenance** | Pin Godot **4.7.2** source; rebuild on every engine bump; keep `custom_template` paths in `export_presets.cfg`; CI optional. Official templates are zero-maintenance. |
| **Risk** | Over-stripped modules → white screen / missing class at runtime. Always smoke: load giraffe, keyboard, F fullscreen (JS bridge), F5. |
| **Threading** | Stay **nothreads** unless you want COOP/COEP headers on b4vm.org. |

---

## 6. Quick wins **without** custom engine

### 1) nginx gzip / brotli (highest ROI) — **do this first**

Live nginx **1.24** serves raw wasm. Enable e.g.:

```nginx
# Prefer precompressed if you upload .gz / .br next to files:
location /godot/ {
    gzip on;
    gzip_types application/wasm application/javascript text/javascript text/html application/octet-stream;
    gzip_comp_level 6;
    # if ngx_brotli:
    # brotli on; brotli_types application/wasm ...;
    # or brotli_static on; gzip_static on;
}
```

Or pre-generate `index.wasm.gz` / `index.wasm.br` at level 9 / q5–11 and use `gzip_static` / `brotli_static`.

**Expected:** first paint / playable wait drops with **~10 MB** gzip transfer instead of **~39.5 MB**.

### 2) `wasm-opt` (binaryen)

Optional post-process on a **custom** or official wasm. Savings usually **small** vs gzip on already size-optimized official web builds; not a substitute for compression. **Not run** this pass (`wasm-opt` not installed).

### 3) Player-only scene (editors out of pck)

Exclude `editors/*`, hide/remove right sidebar + `TextEdit`, ship play canvas only.

**Say clearly:** `index.pck` is **~71 KB raw / ~54 KB gzip** vs **`index.wasm` ~39.5 MB / ~10 MB gzip**. Removing editors saves **kilobytes**, not megabytes. Still nice for a public “play giraffe” URL; keep full IDE export separately if needed.

### 4) Export / template knobs already mostly set

- `threads=no` — already (smaller + no COOP/COEP).
- Official web template already **`optimize=size`**.
- Further: custom build `optimize=size_extra`, `lto=full`, `debug_symbols=no`.
- `variant/extensions_support=false` — already.

---

## 7. Recommendation

| Option | Verdict |
|--------|---------|
| **(A) nginx compression only** | **Default — ship first.** Measured gzip already cuts ~39 MB → ~10 MB. Live has **zero** encoding today. Minutes of nginx work, huge UX. |
| **(B) player-only + compression** | Optional UX polish; **negligible size** beyond (A). |
| **(C) custom template alone** | Worth it later for another ~30–50%? raw cut; **hours** of setup; maintenance cost. |
| **(D) combo** | End state: compress + slim template. **Sequence: A now → C/D when someone can babysit emsdk/SCons.** |

**Default lean choice: (A).** Do not block on a custom wasm overnight.

---

## Optional slim wasm — what a later run needs

**Not produced:** `/workspace/b4-godot-dig/web-export-slim/` (intentionally skipped).

Checklist for a future agent:

1. Install **emsdk** (Emscripten **≥ 4.0.0**), activate, `emcc -v`.
2. Clone Godot, checkout **`4.7.2-stable`** / `ed1daf0bf`.
3. Disk: source + build artifacts often **10–20+ GB** transient; box has ~57 GB free — OK.
4. Time: plan **wall-clock hours** (especially `lto=full`); use `-j$(nproc)` (=8 here).
5. Suggested first slim flags: `platform=web threads=no disable_3d=yes disable_physics_2d=yes disable_physics_3d=yes module_text_server_adv_enabled=no module_text_server_fb_enabled=yes optimize=size_extra` + module disables from §3; keep `javascript_eval`.
6. Only after TextEdit removed: consider `disable_advanced_gui=yes`.
7. Export to `web-export-slim/`, smoke locally, **then** decide deploy (still not auto-replace live).

---

## Appendix — commands used for sizes

```bash
# raw
stat -c '%n %s' /workspace/b4-godot-dig/web-export/*

# gzip-9 + brotli (venv with brotli)
python3 -c "import gzip; print(len(gzip.compress(open('index.wasm','rb').read(),9)))"
# brotli q5/q6 for wasm; q11 for small files
```

Live probe: `curl -sI -H 'Accept-Encoding: gzip, br' https://b4vm.org/godot/index.wasm`
