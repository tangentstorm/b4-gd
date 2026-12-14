# Fullscreen (#573) — playable canvas FS

**Date:** 2026-09-15 (America/New_York)  
**Project:** `/workspace/b4-gd` (`scenes/Main.gd`, `scenes/Main.tscn`)  
**Live:** https://b4vm.org/godot/ (after cornerbot deploy of `web-export/`)

## Why

Browser **F11** is swallowed by the browser chrome — Godot never sees it on HTML5.  
This feature is **playable fullscreen**: hide the right-hand editor sidebar so the 320×200 canvas can scale up (nearest-neighbor), optionally plus the browser Fullscreen API on web.

## Controls

| Input | Action |
|-------|--------|
| **F** | Toggle playable fullscreen |
| **F11** | Toggle (when Godot receives it; web browsers often eat F11) |
| **Esc** | Exit playable fullscreen |
| **[Fullscreen]** button | Same toggle (title row, next to title) |
| **[Show code]** / **[Hide code]** button | Play mode only (title row): show or hide the code editor |
| **C** | Same show-code toggle, play mode only |
| **F5** / **Run (F5)** | Assemble and run the code buffer (also in play mode) |

F, F11 and C are not taken while the code editor has the focus: they are typed into the buffer. Esc always leaves play mode.

Hints on screen: `F fullscreen · F5 reload`.

## Behavior

1. **Sidebar hide** — `%Right` (palette / sprites / map) `visible = false` while FS is on. Left column + `CanvasRect` expand (`SIZE_EXPAND_FILL`, stretch keep-aspect, `TEXTURE_FILTER_NEAREST`).
2. **Web (HTML5)** — via Godot 4 `JavaScriptBridge.eval`:
   - Enter: `document.getElementById('canvas').requestFullscreen()` (fallback `document.documentElement`)
   - Exit: `document.exitFullscreen()` when `document.fullscreenElement` is set
   - If the user leaves browser FS with Esc (browser handles it first), `_process` notices `fullscreenElement === null` and also restores the sidebar.
3. **Native (desktop)** — also sets `DisplayServer` window mode FULLSCREEN / WINDOWED. Headless / `--proof` never touches window or JS FS.

## Show code in play mode (b4-gd #9)

Play mode hides the whole sidebar, so there was no way to edit `__code__` and run it again while playing. The show-code toggle brings back only the code part:

- **[Show code]** (or **C**) shows `%Right` again with only the Code tab: the Run button, the `TextEdit` and the code status (registers, stack, assembler warnings). The tab bar is hidden, so palette, sprites and map stay hidden. The editor gets the focus.
- The canvas stays on the left and takes all the space that the 312px code column leaves. At 960x640 it is 640x400 or more. The status line is below the canvas in each mode.
- **[Hide code]** (or **C** when the editor does not have the focus) hides the column again and releases the focus, so the keys go back to the game.
- The toggle state is kept when play mode goes off. The next play mode starts with the code shown or hidden as it was. Outside play mode the button is hidden and **C** does nothing.
- Leaving play mode (Esc, F, the button, or leaving browser fullscreen) restores the whole sidebar: the tab bar is back and the tab that was open before is open again.

Test: `godot --headless --path . --script res://tools/test_play_code.gd` (no network).

## Files

- `scenes/Main.gd` — `_toggle_play_fullscreen`, `_set_play_fullscreen`, `_set_show_code`, `_apply_play_layout`, `_js_set_fullscreen`, keys F / F11 / C / Esc
- `scenes/Main.tscn` — `TitleRow` + `FullscreenBtn` + `CodeBtn`, updated Title/Hint, `%Right` unique name, canvas expand flags
- `tools/test_play_code.gd` — headless test for the show-code rules

## Out of scope

- Not OS-level “only” browser F11 detection without our API call
- No custom HTML shell; uses default Godot `#canvas`
- Code editor UI is separate (`CODE-EDITOR-PLAN.md`)
