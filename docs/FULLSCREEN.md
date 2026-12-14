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

Hints on screen: `F fullscreen · F5 reload`.

## Behavior

1. **Sidebar hide** — `%Right` (palette / sprites / map) `visible = false` while FS is on. Left column + `CanvasRect` expand (`SIZE_EXPAND_FILL`, stretch keep-aspect, `TEXTURE_FILTER_NEAREST`).
2. **Web (HTML5)** — via Godot 4 `JavaScriptBridge.eval`:
   - Enter: `document.getElementById('canvas').requestFullscreen()` (fallback `document.documentElement`)
   - Exit: `document.exitFullscreen()` when `document.fullscreenElement` is set
   - If the user leaves browser FS with Esc (browser handles it first), `_process` notices `fullscreenElement === null` and also restores the sidebar.
3. **Native (desktop)** — also sets `DisplayServer` window mode FULLSCREEN / WINDOWED. Headless / `--proof` never touches window or JS FS.

## Files

- `scenes/Main.gd` — `_toggle_play_fullscreen`, `_set_play_fullscreen`, `_js_set_fullscreen`, keys F / F11 / Esc
- `scenes/Main.tscn` — `TitleRow` + `FullscreenBtn`, updated Title/Hint, `%Right` unique name, canvas expand flags

## Out of scope

- Not OS-level “only” browser F11 detection without our API call
- No custom HTML shell; uses default Godot `#canvas`
- Code editor UI is separate (`CODE-EDITOR-PLAN.md`)
