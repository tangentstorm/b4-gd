extends SceneTree
## Headless proof for the show-code toggle in play mode (b4-gd #9).
##
## Run (once per fresh checkout: godot --headless --path . --import):
##   godot --headless --path . --script res://tools/test_play_code.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL".
## Exit code 0 on PASS. No network, no files written.
##
## Option (after --):  shots=<dir>   save PNGs of the play screen (needs a
##                                   display, for example xvfb-run; not with --headless)

const MainScene := preload("res://scenes/Main.tscn")

const VIEW := Vector2(960, 640)
const TOOLS := ["%PaletteEditor", "%SpriteEditor", "%MapEditor"]

var _checks := 0
var _fail := 0
var _shots_dir := ""
var main: Control


func _check(cond: bool, msg: String) -> bool:
	_checks += 1
	if cond:
		print("ok: ", msg)
	else:
		print("FAIL: ", msg)
		_fail += 1
	return cond


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


## True when the control is shown and its whole rectangle is in the viewport.
func _on_screen(c: Control) -> bool:
	var r := c.get_global_rect()
	return c.is_visible_in_tree() and r.size.x > 0 and r.size.y > 0 \
		and Rect2(Vector2.ZERO, VIEW).encloses(r)


## Send a key press to Main the same way as an unhandled key event.
func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	main._unhandled_input(ev)


## Send a key press through the viewport, so the focused control sees it first.
func _push_key(code: Key, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.unicode = unicode
	ev.pressed = true
	root.push_input(ev)


func _tools_hidden() -> bool:
	for path in TOOLS:
		if (main.get_node(path) as Control).is_visible_in_tree():
			return false
	return true


## True when the right column is the tabbed sidebar of edit mode: shown, with
## the tab bar, the four tabs, and the tab `tab` open.
func _sidebar(tab: int) -> bool:
	var right: TabContainer = main.get_node("%Right")
	if not (right.visible and right.tabs_visible and right.get_tab_count() == 4):
		return false
	return right.current_tab == tab and right.get_current_tab_control().is_visible_in_tree()


func _shot(name: String) -> void:
	if _shots_dir == "":
		return
	await _frames(3)
	root.get_texture().get_image().save_png("%s/%s.png" % [_shots_dir, name])


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots_dir = a.substr(6)

	root.size = Vector2i(VIEW)
	main = MainScene.instantiate()
	main.auto_proof = false
	root.add_child(main)
	main.screenshot_mode = true # no window / browser calls in the test
	await _frames(3)

	var right: TabContainer = main.get_node("%Right")
	var code_tab: Control = main.get_node("%Code")
	var code_status: Control = main.get_node("%CodeStatus")
	var canvas_rect: Control = main.get_node("%CanvasRect")
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var run_btn: Button = main.get_node("%RunBtn")
	var code_btn: Button = main.get_node("%CodeBtn")
	var fs_btn: Button = main.get_node("%FullscreenBtn")
	var status_label: Label = main.get_node("%StatusLabel")
	var title: Label = main.get_node("%Title")
	var hbox: Control = main.get_node("HBox")

	_check(not main.proof_mode, "test scene is not in proof mode")
	_check(Vector2(root.get_visible_rect().size) == VIEW, "viewport is 960x640")

	# --- rule: edit mode is as before; the show-code control is play-mode only
	_check(_sidebar(0), "edit mode: tabbed right column, Palette tab open")
	right.current_tab = 1
	await _frames(2)
	_check(_sidebar(1) and (main.get_node("%SpriteEditor") as Control).is_visible_in_tree(),
		"edit mode: Sprites tab open")
	_check(not code_btn.visible, "edit mode: show-code button is hidden")
	_check(fs_btn.text == "[Fullscreen]", "edit mode: fullscreen button says [Fullscreen]")
	_key(KEY_C)
	await _frames(2)
	_check(not main._show_code and _sidebar(1), "edit mode: C does nothing")
	var edit_canvas := canvas_rect.get_global_rect()

	# --- rule: F keeps the existing play fullscreen (whole sidebar hidden) ---
	_key(KEY_F)
	await _frames(2)
	_check(main._play_fullscreen and not right.visible, "F: play mode on, whole right column hidden")
	_check(fs_btn.text == "[Exit FS]", "play mode: fullscreen button says [Exit FS]")
	var play_canvas := canvas_rect.get_global_rect()
	_check(_on_screen(canvas_rect) and play_canvas.size.x > edit_canvas.size.x,
		"play mode: canvas is wider than in edit mode (%s > %s)" % [str(play_canvas.size.x), str(edit_canvas.size.x)])

	# --- rule: a clear on-screen control for show-code -----------------------
	_check(_on_screen(code_btn) and code_btn.text == "[Show code]",
		"play mode: [Show code] button is on screen")
	_check(title.text.contains("C code"), "play mode: title names the C key")
	await _shot("play-code-hidden")

	# --- rule: the button shows Code editor + Run + status, not the tools ----
	code_btn.pressed.emit()
	await _frames(2)
	_check(main._show_code and right.visible, "[Show code]: right column is back")
	_check(_tools_hidden(), "show-code: palette / sprites / map stay hidden")
	_check(right.get_current_tab_control() == code_tab and not right.tabs_visible,
		"show-code: the Code tab is open and there is no tab bar")
	_check(_on_screen(code_status), "show-code: code status (registers, stack, warnings) is on screen")
	_check(_on_screen(code_edit) and code_edit.editable, "show-code: code editor is fully on screen and editable")
	_check(_on_screen(run_btn), "show-code: Run button is on screen")
	_check(_on_screen(status_label), "show-code: status line is on screen")
	_check(code_btn.text == "[Hide code]" and _on_screen(code_btn), "show-code: button now says [Hide code]")
	_check(code_edit.has_focus(), "show-code: the code editor gets the focus")
	_check(code_edit.get_global_rect().size.y >= 400,
		"show-code: code editor is tall (got %s px of 640)" % str(code_edit.get_global_rect().size.y))

	# --- rule: the canvas stays large while the code is shown ----------------
	var code_canvas := canvas_rect.get_global_rect()
	_check(_on_screen(canvas_rect) and code_canvas.size.x >= 640 and code_canvas.size.y >= 400,
		"show-code: canvas is on screen, at least 640x400 (got %s)" % str(code_canvas))
	_check(code_canvas.end.x <= right.get_global_rect().position.x, "show-code: canvas is left of the code editor")
	var min_size := hbox.get_combined_minimum_size()
	_check(min_size.x <= VIEW.x and min_size.y <= VIEW.y,
		"show-code: layout minimum size %s fits in 960x640" % str(min_size))
	await _shot("play-code-shown")

	# --- rule: do not steal F / F11 / C while the code editor is focused -----
	_key(KEY_F)
	_key(KEY_F11)
	_check(main._play_fullscreen, "code focused: F and F11 do not leave play mode")
	_key(KEY_C)
	_check(main._show_code and right.visible, "code focused: C does not hide the code")

	# The same through the viewport: the editor takes the keys as text.
	code_edit.text = ""
	_push_key(KEY_C, 0x63)
	_push_key(KEY_F, 0x66)
	await _frames(2)
	_check(code_edit.text == "cf", "code focused: c and f are typed into the buffer (got '%s')" % code_edit.text)
	_check(main._play_fullscreen and main._show_code, "code focused: typed c and f change no mode")

	# --- rule: edit and run again in play mode (Run button and F5) -----------
	code_edit.text = "# play mode buffer\n01 02 03\n"
	run_btn.pressed.emit()
	await _frames(2)
	_check(status_label.text.begins_with("run buffer") and main.vm.ds.size() == 3,
		"show-code: Run assembles the edited buffer (status '%s')" % status_label.text)
	_check(main._play_fullscreen and main._show_code, "show-code: Run keeps play mode and the code")
	code_edit.text = "01\n:R .t rt ;\n"
	_key(KEY_F5)
	await _frames(2)
	_check(status_label.text.begins_with("asm error"), "show-code: F5 shows the asm error (status '%s')" % status_label.text)
	code_edit.text = main.cart.load_file("res://carts/giraffe.b4").code_text
	_key(KEY_F5)
	await _frames(2)
	_check(status_label.text.begins_with("run buffer") and main.gm.animating,
		"show-code: F5 runs the good buffer again")

	# --- rule: the button hides the code again, keys go back to the game -----
	code_btn.pressed.emit()
	await _frames(2)
	_check(not main._show_code and not right.visible, "[Hide code]: right column hidden again")
	_check(code_btn.text == "[Show code]" and main._play_fullscreen, "[Hide code]: still play mode, button says [Show code]")
	_check(not main._code_editor_focused(), "[Hide code]: the code editor has no focus")
	_check(canvas_rect.get_global_rect().size.x == play_canvas.size.x, "[Hide code]: canvas is full width again")

	# --- rule: the C key is the same toggle ----------------------------------
	_key(KEY_C)
	await _frames(2)
	_check(main._show_code and _on_screen(code_edit) and _tools_hidden(), "C: shows the code editor in play mode")
	root.gui_release_focus()
	_key(KEY_C)
	await _frames(2)
	_check(not main._show_code and not right.visible, "C (editor not focused): hides the code editor")

	# --- rule: Esc leaves play mode and restores the whole sidebar -----------
	_key(KEY_C)
	await _frames(2)
	_check(code_edit.has_focus(), "C: the code editor has the focus")
	_push_key(KEY_ESCAPE) # through the viewport, with the editor focused
	await _frames(2)
	_check(not main._play_fullscreen and _sidebar(1),
		"Esc: play mode off, the tabbed sidebar is back on the Sprites tab")
	_check(not main._code_editor_focused(), "Esc: the hidden code editor has no focus")
	_check(not code_btn.visible and fs_btn.text == "[Fullscreen]", "Esc: show-code button hidden, [Fullscreen] is back")
	right.current_tab = 3
	await _frames(2)
	_check(_sidebar(3) and _on_screen(code_edit) and code_edit.has_focus(),
		"Esc: the Code tab opens the code editor as before")
	right.current_tab = 2
	await _frames(2)

	# --- rule: the fullscreen button is the same toggle; show-code is kept ---
	root.gui_release_focus()
	fs_btn.pressed.emit()
	await _frames(2)
	_check(main._play_fullscreen and main._show_code and _on_screen(code_edit) and _tools_hidden(),
		"[Fullscreen]: play mode starts with the code as it was left")
	_check(not main._code_editor_focused(), "[Fullscreen]: play mode does not move the focus to the code")
	_key(KEY_F)
	await _frames(2)
	_check(not main._play_fullscreen and _sidebar(2), "F (editor not focused): leaves play mode, Map tab is back")

	# --- rule: leaving browser fullscreen (no JS call) restores the sidebar --
	main._set_play_fullscreen(true)
	main._set_show_code(false)
	await _frames(2)
	_check(not right.visible, "play mode without code: right column hidden")
	main._set_play_fullscreen(false, false)
	await _frames(2)
	_check(_sidebar(2) and not code_btn.visible,
		"browser fullscreen exit: whole sidebar is back")

	main.queue_free()
	await _frames(2)
	print("checks: %d  failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)
