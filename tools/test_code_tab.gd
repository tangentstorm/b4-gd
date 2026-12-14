extends SceneTree
## Headless proof for the tabbed right column and the Code tab (b4-gd #8).
##
## Run (once per fresh checkout: godot --headless --path . --import):
##   godot --headless --path . --script res://tools/test_code_tab.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL".
## Exit code 0 on PASS. No network, no files written.
##
## Option (after --):  shots=<dir>   save one PNG per tab (needs a display,
##                                   for example xvfb-run; not with --headless)

const MainScene := preload("res://scenes/Main.tscn")
const B4VMScript := preload("res://B4VM.gd")
const B4AsmScript := preload("res://game/B4Asm.gd")

const VIEW := Vector2(960, 640)
const TABS := ["Palette", "Sprites", "Map", "Code"]

var _checks := 0
var _fail := 0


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


func _test_asm_warnings() -> void:
	var vm = B4VMScript.new()
	# `tm` and `ex` are known ops, but this VM has no device for them: each
	# one is a warning, not a hard error.
	var err: String = B4AsmScript.run(vm, "# comment\ntm\n01 02\n\nex")
	_check(err == "", "asm: an op that cannot run is not a hard error (got '%s')" % err)
	var w: PackedStringArray = B4AsmScript.warnings()
	_check(w.size() == 2, "asm: 2 warnings collected (got %d)" % w.size())
	_check(w.size() == 2 and w[0] == "line 2: B4Asm: run_op failed for 'tm'",
		"asm: warning 1 names line 2 and the token")
	_check(w.size() == 2 and w[1] == "line 5: B4Asm: run_op failed for 'ex'",
		"asm: warning 2 names line 5 and the token")
	_check(B4AsmScript.error_line() == 0, "asm: error_line is 0 without an error")
	# An unknown token is a hard error (main made it one). It keeps its line.
	vm.clear()
	err = B4AsmScript.run(vm, "01\nzzz\n02")
	_check(err == "B4Asm: unknown token 'zzz'" and B4AsmScript.error_line() == 2,
		"asm: unknown token is a hard error with its line (got '%s' line %d)" % [err, B4AsmScript.error_line()])
	vm.clear()
	err = B4AsmScript.run(vm, "01\n02")
	_check(err == "" and B4AsmScript.warnings().is_empty(),
		"asm: a new run clears the old warnings")
	vm.clear()
	err = B4AsmScript.run(vm, "01\n\n:R .t rt ;")
	_check(err != "" and B4AsmScript.error_line() == 3,
		"asm: hard error keeps its line (got '%s' line %d)" % [err, B4AsmScript.error_line()])
	vm.free()


func _run() -> void:
	_test_asm_warnings()

	root.size = Vector2i(VIEW)
	var main = MainScene.instantiate()
	main.auto_proof = false
	root.add_child(main)
	await _frames(3)

	var right: TabContainer = main.get_node("%Right")
	var canvas_rect: Control = main.get_node("%CanvasRect")
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var run_btn: Button = main.get_node("%RunBtn")
	var code_status: RichTextLabel = main.get_node("%CodeStatus")
	var status_label: Label = main.get_node("%StatusLabel")
	var hbox: Control = main.get_node("HBox")
	var editors := {
		"Palette": main.get_node("%PaletteEditor"),
		"Sprites": main.get_node("%SpriteEditor"),
		"Map": main.get_node("%MapEditor"),
		"Code": code_edit,
	}

	# --- rule: tabs Palette / Sprites / Map / Code -------------------------
	_check(not main.proof_mode, "test scene is not in proof mode")
	_check(right is TabContainer, "right column is a TabContainer")
	var titles: Array = []
	for i in range(right.get_tab_count()):
		titles.append(right.get_tab_title(i))
	_check(titles == TABS, "tabs are %s (got %s)" % [str(TABS), str(titles)])

	# --- rule: all of it fits in 960x640 -----------------------------------
	var vp_size := Vector2(root.get_visible_rect().size)
	_check(vp_size == VIEW, "viewport is 960x640 (got %s)" % str(vp_size))
	var min_size := hbox.get_combined_minimum_size()
	_check(min_size.x <= VIEW.x and min_size.y <= VIEW.y,
		"layout minimum size %s fits in 960x640" % str(min_size))

	# --- rule: the 320x200 play canvas stays on the left -------------------
	var cr := canvas_rect.get_global_rect()
	_check(_on_screen(canvas_rect) and cr.size.x >= 640 and cr.size.y >= 400,
		"play canvas is on screen, at least 640x400 (got %s)" % str(cr))
	_check(cr.end.x <= right.get_global_rect().position.x,
		"play canvas is left of the tabs")
	_check(canvas_rect.texture != null and Vector2(canvas_rect.texture.get_size()) == Vector2(320, 200),
		"play canvas texture is 320x200")

	# --- rule: each tab shows its editor fully on screen -------------------
	var shots_dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots_dir = a.substr(6)
	for i in range(TABS.size()):
		right.current_tab = i
		await _frames(2)
		var name: String = TABS[i]
		for other in TABS:
			var c: Control = editors[other]
			if other == name:
				_check(_on_screen(c), "tab %s: its editor is fully on screen %s" % [name, str(c.get_global_rect())])
			else:
				_check(not c.is_visible_in_tree(), "tab %s: %s editor is hidden" % [name, other])
		_check(_on_screen(canvas_rect), "tab %s: play canvas stays on screen" % name)
		if shots_dir != "":
			await _frames(3)
			root.get_texture().get_image().save_png("%s/tab-%d-%s.png" % [shots_dir, i, name.to_lower()])

	# --- rule: Code tab = full-height TextEdit + Run (F5) + status line ----
	# (Code is the current tab now.)
	_check(_on_screen(run_btn) and run_btn.text == "Run (F5)", "Code tab: Run (F5) button is on screen")
	_check(_on_screen(code_status), "Code tab: status line is on screen")
	var er := code_edit.get_global_rect()
	var tab_h: float = right.get_global_rect().size.y
	_check(tab_h >= VIEW.y - 1, "tabs take the full window height (got %s)" % str(tab_h))
	_check(er.size.y >= 400, "Code tab: TextEdit is tall (got %s px of 640)" % str(er.size.y))
	_check(run_btn.get_global_rect().end.y <= er.position.y
		and er.end.y <= code_status.get_global_rect().position.y,
		"Code tab: order is Run row, TextEdit, status line")
	_check(code_edit.has_focus(), "Code tab: the TextEdit gets focus when the tab opens")
	_check(code_edit.editable, "Code tab: the TextEdit is editable")
	_check(code_edit.text == main.cart.code_text and code_edit.text.length() > 0,
		"Code tab: the buffer is seeded from the cart __code__")

	# --- rule: status shows U R I / anim / stack after boot ----------------
	var st: String = code_status.text
	_check(st.begins_with("loaded res://carts/giraffe.b4"), "status: load result first (got '%s')" % st.get_slice("\n", 0))
	var reg_line: String = "U=%d R=%d I=%d anim=%s" % [main.vm._gr("U"), main.vm._gr("R"), main.vm._gr("I"), str(main.gm.animating)]
	_check(st.contains(reg_line), "status: has '%s'" % reg_line)
	_check(main.vm._gr("U") != 0 and main.gm.animating, "giraffe cart booted (U set, anim on)")
	_check(st.contains("stack(%d):" % main.vm.ds.size()), "status: has the stack depth")
	_check(st.contains("no asm warnings"), "status: giraffe cart has no asm warnings")
	_check(status_label.text.contains(reg_line), "left status keeps the short U R I anim line")

	# --- rule: stack cells are shown, and the status follows the VM --------
	main.vm.dput(0x2A)
	main.vm.dput(-1)
	await _frames(2)
	_check(code_status.text.contains("stack(%d):" % main.vm.ds.size()) and code_status.text.contains("2A FFFFFFFF"),
		"status: live stack cells in hex (got '%s')" % code_status.text.get_slice("\n", 2))
	for i in range(12):
		main.vm.dput(i)
	_check(main._stack_text().contains(".. ") and main._stack_text().ends_with("4 5 6 7 8 9 A B"),
		"status: a deep stack shows only the top 8 cells (got '%s')" % main._stack_text())

	# --- rule: assembler warnings are surfaced -----------------------------
	code_edit.text = "# test buffer\n01 02\ntm\n"
	run_btn.pressed.emit()
	await _frames(2)
	st = code_status.text
	_check(st.begins_with("run buffer"), "Run button assembles the buffer (got '%s')" % st.get_slice("\n", 0))
	_check(st.contains("asm warnings: 1") and st.contains("line 3: B4Asm: run_op failed for 'tm'"),
		"status: warning with line and token is shown")
	_check(st.contains("stack(2): 1 2"), "status: stack after run is '1 2' (got '%s')" % st.get_slice("\n", 2))
	_check(status_label.text.contains("warnings=1"), "left status counts the warnings")

	# --- rule: an unknown token is an asm error with its line ---------------
	code_edit.text = "01 02\nbogus-word\n"
	run_btn.pressed.emit()
	await _frames(2)
	st = code_status.text
	_check(st.begins_with("asm error (line 2): B4Asm: unknown token 'bogus-word'"),
		"Run: unknown token is shown as an asm error (got '%s')" % st.get_slice("\n", 0))

	# --- rule: assembler errors are surfaced, VM is cleared ----------------
	code_edit.text = "01\n:R .t rt ;\n"
	var ev := InputEventKey.new()
	ev.keycode = KEY_F5
	ev.pressed = true
	main._unhandled_input(ev)
	await _frames(2)
	st = code_status.text
	_check(st.begins_with("asm error (line 2): B4Asm: hop stack underflow"),
		"F5: asm error with its line is shown (got '%s')" % st.get_slice("\n", 0))
	_check(st.contains("stack(0):") and st.contains("anim=false"), "asm error: VM is cleared, anim is off")
	_check(status_label.text.begins_with("asm error (line 2)"), "left status shows the asm error too")

	# --- rule: a good buffer runs again and clears the old error -----------
	code_edit.text = load_giraffe_code()
	run_btn.pressed.emit()
	await _frames(2)
	st = code_status.text
	_check(st.begins_with("run buffer") and st.contains("no asm warnings") and st.contains("anim=true"),
		"good buffer: status is clean again (got '%s')" % st.replace("\n", " / "))

	# --- rule: play fullscreen still hides the tabs ------------------------
	main.screenshot_mode = true # no window / browser calls in the test
	main._set_play_fullscreen(true)
	await _frames(2)
	_check(not right.visible and _on_screen(canvas_rect), "fullscreen: tabs hidden, canvas on screen")
	main._set_play_fullscreen(false)
	await _frames(2)
	_check(right.visible and _on_screen(code_edit), "fullscreen off: Code tab is back")

	main.queue_free()
	await _frames(2)
	print("checks: %d  failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)


func load_giraffe_code() -> String:
	return load("res://game/Cart.gd").load_file("res://carts/giraffe.b4").code_text
