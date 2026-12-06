# Code editor — plan only (do not implement yet)

**Date:** 2026-09-15 (America/New_York)  
**Memnar:** follow-on to #573  
**Cart format:** `.b4` sections `__code__` / `__gfx__` / `__map__` / `__palette__`  
**Assembler:** `game/B4Asm.gd`  
**Load/run:** `Main._load_and_boot` + **F5**; `B4Cart.load_file` + `cart.run_code(vm)` → `B4Asm.run`

Goal: smallest useful source view/edit for cart `__code__`, not a full IDE.

---

## v0 — half day (view source)

- Add a `TextEdit` (or `CodeEdit` without highlighter) showing `cart.code_text` (`__code__`), **read-only**.
- Optional: show full serialized cart text instead of code-only.
- Placement: tab or panel under/beside existing sprite/map/palette editors — do **not** replace them.
- Refresh contents on cart load / F5.
- **No** assemble-from-buffer; disk cart remains source of truth.

Ship value: inspect Forth while playing; debug without leaving the window.

---

## v1 — recommended ship (edit + Run)

- **Editable** `TextEdit` bound to an in-memory `__code__` buffer (seeded from `cart.code_text`).
- **Run** button (and keep **F5**):
  - Re-assemble from the **buffer**, not from disk.
  - Same reboot path as today: `vm.clear()` → `gm.stop()` → apply existing gfx/map/palette stores → `B4Asm.run(vm, buffer)` (or `cart.code_text = buffer; cart.run_code(vm)`).
- Keep sprite / map / palette pencil editors as they are (live stores).
- Status line: show assemble/boot result (U/R/I/anim) or first assembler error.
- Web: **buffer-only is OK** — no fake “save file” to disk in the browser.

Do **not** pretend this is a full IDE.

---

## Explicitly out of v1

- Syntax highlighting / CodeMirror / external web editor
- Save-to-file / download cart (can be v2; web needs `JavaScriptBridge.download_buffer` or similar)
- Multi-file projects, includes, REPL, BIOS shell
- Editing `__gfx__` / `__map__` / `__palette__` as text (pencils stay authoritative in v1)

---

## Risks

| Risk | Notes |
|------|--------|
| Assembler errors | `B4Asm` uses `push_error` / `push_warning`; surface message in StatusLabel; avoid leaving VM half-booted (clear then assemble; on failure show error and stop gm). |
| IMM `;` | `;` ends IMM word definitions (`B4Asm`); easy to break carts when editing. Hint in UI: care with `;` before `^I 'p gm` boot tail. |
| Web has no disk | Buffer-only Run is the right model; persistence = later export/download. |
| F vs typing | Once TextEdit can focus, **F** / **F11** fullscreen keys must not fire while editor focused (check `has_focus()` / gui focus). |
| Large carts | Fine for giraffe-scale; no virtualized editor needed in v1. |

---

## Recommendation

**Implement v1** after Michal signs this plan.  
Skip shipping v0 alone unless we want a one-hour read-only wedge first; v1 is only modestly more work and matches “edit + F5 from buffer.”

## Non-goals for this plan doc

- No UI implementation in this pass (#573 was fullscreen only).
- No Memory Browser / b4vm.org changes.
