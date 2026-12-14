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


## Rule: a cart loads the same with LF, CRLF and CR line ends.
func _test_line_ends() -> void:
	var CartScript = load("res://game/Cart.gd")
	var f := FileAccess.open("res://carts/giraffe.b4", FileAccess.READ)
	var lf: String = f.get_as_text().replace("\r\n", "\n")
	var ref := _load_cart_text(CartScript, lf)
	var used := 0
	for i in range(B4SpriteStore.SPRITE_COUNT):
		for b in ref.sprites.get_sprite_data(i):
			if b != 0:
				used += 1
				break
	_check(used >= 5 and not ref.map.is_empty() and not ref.code.is_empty(),
		"line ends: the LF giraffe cart has code, a map and many sprites (%d)" % used)
	_check(ref.err.is_empty() and ref.u != 0 and ref.r != 0, "line ends: the LF cart assembles (U and R set)")
	var variants := {
		"CRLF": lf.replace("\n", "\r\n"),
		"CR": lf.replace("\n", "\r"),
		"mixed": lf.replace("\n\n", "\r\n\r\n"),
		"blank lines with spaces": lf.replace("\n\n", "\n  \t\n"),
	}
	for name in variants:
		var got := _load_cart_text(CartScript, variants[name])
		# the code text keeps the spaces of a blank line; only the line ends change
		_check((got.code == ref.code or name == "blank lines with spaces") and not got.code.contains("\r"),
			"line ends %s: same code text, no CR" % name)
		_check(got.sprites.sprites == ref.sprites.sprites, "line ends %s: same sprites" % name)
		_check(got.map == ref.map, "line ends %s: same map" % name)
		_check(got.pal == ref.pal, "line ends %s: same palette" % name)
		_check(got.err == ref.err and got.u == ref.u and got.r == ref.r, "line ends %s: same assembly (U=%d R=%d)" % [name, got.u, got.r])
	# the importers and the assembler, called directly with CRLF / CR text
	var st := B4SpriteStore.new()
	st.import_all_hex("0102\r\n0304\r\n\r\n0506\r\r\r0708")
	_check(st.get_sprite_data(0)[0] == 1 and st.get_sprite_data(0)[B4SpriteStore.SPRITE_W + 1] == 4
		and st.get_sprite_data(1)[1] == 6 and st.get_sprite_data(2)[0] == 7,
		"line ends: import_all_hex splits sprite blocks at CRLF and CR blank lines")
	var vm = B4VMScript.new()
	_check(B4AsmScript.run(vm, "1 # one\r2 # two\r\nbogus-word") != "" and B4AsmScript.error_line() == 3,
		"line ends: the assembler counts CR and CRLF lines (error line %d)" % B4AsmScript.error_line())


func _load_cart_text(CartScript, text: String) -> Dictionary:
	var cart = CartScript.new()
	cart.parse(text)
	var sprites := B4SpriteStore.new()
	var map_store := B4MapStore.new()
	var palette := B4Palette.new()
	cart.apply_assets(sprites, map_store, palette)
	var vm = B4VMScript.new()
	var err: String = B4AsmScript.run(vm, cart.code_text)
	return {"code": cart.code_text, "sprites": sprites, "map": map_store.export_hex(), "pal": palette.export_hex(),
		"err": err, "u": vm._gr("U"), "r": vm._gr("R")}


func _run() -> void:
	_test_asm_warnings()
	_test_line_ends()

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

	await _test_editors(main, right)
	await _test_keys(main, right)
	await _test_mouse(main)

	main.queue_free()
	await _frames(2)
	print("checks: %d  failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)


func _click(c: Control, pos: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = pos
	c._gui_input(ev)


## Rules for the pencil editors: all that an editor draws is inside the editor
## (so it is on screen), each sheet sprite can be picked, and the map brush is
## the picked sprite.
func _test_editors(main, right: TabContainer) -> void:
	var sprite_ed = main.get_node("%SpriteEditor")
	var map_ed = main.get_node("%MapEditor")
	var pal_ed = main.get_node("%PaletteEditor")
	var eds := {"Palette": pal_ed, "Sprites": sprite_ed, "Map": map_ed}
	for i in range(right.get_tab_count()):
		var name: String = right.get_tab_title(i)
		if not eds.has(name):
			continue
		right.current_tab = i
		await _frames(3)
		var ed: Control = eds[name]
		var cs: Vector2 = ed.content_size()
		_check(_on_screen(ed) and cs.x <= ed.size.x and cs.y <= ed.size.y,
			"tab %s: the drawn content %s fits in the editor %s" % [name, str(cs), str(ed.size)])

	# --- Sprites tab: the sheet wraps, each sprite is inside and can be picked
	right.current_tab = TABS.find("Sprites")
	await _frames(3)
	var bounds := Rect2(Vector2.ZERO, sprite_ed.size)
	_check(sprite_ed.SHEET_COUNT > 0x10, "sheet has the ground tile $10 (count %d)" % sprite_ed.SHEET_COUNT)
	_check(sprite_ed.sheet_cols() < sprite_ed.SHEET_COUNT and sprite_ed.sheet_rows() > 1,
		"sheet wraps at this width (%d cols, %d rows)" % [sprite_ed.sheet_cols(), sprite_ed.sheet_rows()])
	var inside := 0
	var picked := 0
	var seen := {}
	for i in range(sprite_ed.SHEET_COUNT):
		var r: Rect2 = sprite_ed.sheet_rect(i)
		if bounds.encloses(r) and not r.intersects(sprite_ed.editor_rect()):
			inside += 1
		for pos in [r.position, r.get_center(), r.end - Vector2.ONE]:
			sprite_ed.current_sprite = -1
			_click(sprite_ed, pos)
			if sprite_ed.current_sprite == i:
				picked += 1
		seen[r.position] = true
	_check(inside == sprite_ed.SHEET_COUNT, "each sheet sprite is inside the editor (%d of %d)" % [inside, sprite_ed.SHEET_COUNT])
	_check(seen.size() == sprite_ed.SHEET_COUNT, "sheet cells do not overlap")
	_check(picked == 3 * sprite_ed.SHEET_COUNT, "a click on each sheet sprite selects it (%d of %d)" % [picked, 3 * sprite_ed.SHEET_COUNT])
	_check(bounds.encloses(sprite_ed.editor_rect()), "pixel editor is inside the editor control")
	# a click in the gap between two cells, or outside, selects nothing
	sprite_ed.select_sprite(3)
	_click(sprite_ed, sprite_ed.sheet_rect(0).end + Vector2(0.5, -4))
	_click(sprite_ed, Vector2(-5, -5))
	_check(sprite_ed.current_sprite == 3, "a click in a sheet gap or outside keeps the selection")
	# the pencil still works at the moved position
	sprite_ed.select_sprite(31)
	sprite_ed.current_color = 9
	var er: Rect2 = sprite_ed.editor_rect()
	_click(sprite_ed, er.position + Vector2(15.5, 0.5) * sprite_ed.zoom)
	_click(sprite_ed, er.end + Vector2(3, 3))
	_check(main.sprites.get_pixel(31, 15, 0) == 9, "pencil paints the clicked pixel of the selected sprite")
	var painted := 0
	for k in range(256):
		if main.sprites.sprites[31 * 256 + k] != 0:
			painted += 1
	_check(painted == 1, "a click outside the pixel editor paints nothing (painted %d)" % painted)
	# a narrow editor wraps more; a wide one uses one row
	_check(sprite_ed.sheet_cols() == sprite_ed.sheet_cols_for(sprite_ed.size.x), "sheet columns come from the editor width")
	_check(sprite_ed.sheet_cols_for(100) == 2, "narrow editor (100 px): 2 columns")
	_check(sprite_ed.sheet_cols_for(5) == 1 and sprite_ed.sheet_cols_for(0) == 1, "very narrow editor: 1 column")
	_check(sprite_ed.sheet_cols_for(4000) == sprite_ed.SHEET_COUNT, "wide editor: one row")

	# --- Map tab: the brush is the sprite picked in the Sprites tab ---------
	_click(sprite_ed, sprite_ed.sheet_rect(0x10).get_center())
	_check(map_ed.brush == 0x10, "map brush follows the picked sprite (got %d)" % map_ed.brush)
	right.current_tab = TABS.find("Map")
	await _frames(3)
	var cell_pos: Vector2 = Vector2(5.5, 3.5) * map_ed.cell
	main.map_store.set_cell(5, 3, 0)
	_click(map_ed, cell_pos)
	_check(main.map_store.get_cell(5, 3) == 0x10, "map click puts the ground tile $10 (got %d)" % main.map_store.get_cell(5, 3))
	_click(map_ed, cell_pos, MOUSE_BUTTON_RIGHT)
	_check(main.map_store.get_cell(5, 3) == 0, "map right click clears the cell")
	sprite_ed.select_sprite(2)
	_click(map_ed, cell_pos)
	_check(main.map_store.get_cell(5, 3) == 2, "a new pick changes the brush")
	map_ed.set_brush(9999)
	_check(map_ed.brush == 255, "brush is clamped to the sprite count")


func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)


## Rule: keys are game input only while the user does not type text.
func _test_keys(main, right: TabContainer) -> void:
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var canvas_rect: Control = main.get_node("%CanvasRect")
	right.current_tab = TABS.find("Code")
	await _frames(3)
	_check(code_edit.has_focus() and main._typing_text(), "keys: Code tab open means the user types text")
	var cases := {KEY_A: 1, KEY_LEFT: 1, KEY_D: 2, KEY_RIGHT: 2, KEY_W: 4, KEY_UP: 4, KEY_Z: 4, KEY_X: 4, KEY_S: 8, KEY_DOWN: 8}
	var quiet := 0
	var polled := 0
	for k in cases:
		_key(k, true)
		await _frames(2)
		if main.gm.key_bits == 0:
			quiet += 1
		if main._poll_key_bits() == cases[k]:
			polled += 1
		_key(k, false)
		await _frames(2)
	_check(polled == cases.size(), "keys: the test does press the keys (%d of %d polled)" % [polled, cases.size()])
	_check(quiet == cases.size(), "keys: no game input while the code editor has focus (%d of %d)" % [quiet, cases.size()])
	_check(main.gm.animating, "keys: the animation loop still runs while the user types")

	# a click on the play canvas gives the keys back to the game
	_click_signal(canvas_rect)
	await _frames(2)
	_check(not code_edit.has_focus() and not main._typing_text(), "keys: a click on the canvas takes the focus from the editor")
	var live := 0
	for k in cases:
		_key(k, true)
		await _frames(2)
		if main.gm.key_bits == cases[k]:
			live += 1
		_key(k, false)
		await _frames(2)
	_check(live == cases.size(), "keys: game input works when the editor has no focus (%d of %d)" % [live, cases.size()])
	_check(main.gm.key_bits == 0, "keys: released keys are neutral")

	# other tabs have no text control: keys are game input there
	code_edit.grab_focus()
	right.current_tab = TABS.find("Map")
	await _frames(3)
	_key(KEY_A, true)
	await _frames(2)
	_check(not main._typing_text() and main.gm.key_bits == 1, "keys: game input works on the Map tab (the editor is hidden)")
	_key(KEY_A, false)
	await _frames(2)

	# play fullscreen hides the editor: keys are game input
	right.current_tab = TABS.find("Code")
	await _frames(3)
	_check(main._typing_text(), "keys: back on the Code tab the user types again")
	main._set_play_fullscreen(true)
	await _frames(3)
	_key(KEY_D, true)
	await _frames(2)
	_check(not main._typing_text() and main.gm.key_bits == 2, "keys: game input works in play fullscreen")
	_key(KEY_D, false)
	main._set_play_fullscreen(false)
	await _frames(3)


func _mouse_motion(c: Control, pos: Vector2, mask: int = 0) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.button_mask = mask
	c.gui_input.emit(ev)


func _mouse_button(c: Control, pos: Vector2, button: int, pressed: bool, mask: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	ev.button_mask = mask
	c.gui_input.emit(ev)


## Rule: mouse input on the play canvas goes to the game device, in 320x200
## canvas pixels.
func _test_mouse(main) -> void:
	var canvas_rect: Control = main.get_node("%CanvasRect")
	var gm = main.gm
	for mode in ["editor", "fullscreen"]:
		main._set_play_fullscreen(mode == "fullscreen")
		await _frames(3)
		var r: Rect2 = main.canvas_image_rect()
		var box := Rect2(Vector2.ZERO, canvas_rect.size)
		_check(box.grow(0.01).encloses(r) and is_equal_approx(r.size.x / r.size.y, 1.6),
			"mouse %s: the image rect is inside the canvas control with aspect 320:200 (%s in %s)" % [mode, str(r), str(box)])
		_check(is_equal_approx(r.size.x, box.size.x) or is_equal_approx(r.size.y, box.size.y),
			"mouse %s: the image fills the control in one direction" % mode)
		# motion: center, corners, each pixel column and row
		_mouse_motion(canvas_rect, r.get_center())
		_check(gm.mouse_x == 160 and gm.mouse_y == 100, "mouse %s: center is 160,100 (got %d,%d)" % [mode, gm.mouse_x, gm.mouse_y])
		_mouse_motion(canvas_rect, r.position + Vector2(0.1, 0.1))
		_check(gm.mouse_x == 0 and gm.mouse_y == 0, "mouse %s: top left is 0,0" % mode)
		_mouse_motion(canvas_rect, r.end - Vector2(0.1, 0.1))
		_check(gm.mouse_x == 319 and gm.mouse_y == 199, "mouse %s: bottom right is 319,199 (got %d,%d)" % [mode, gm.mouse_x, gm.mouse_y])
		var px := r.size.x / 320.0
		var good := 0
		for x in range(320):
			_mouse_motion(canvas_rect, r.position + Vector2((x + 0.5) * px, (x % 200 + 0.5) * px))
			if gm.mouse_x == x and gm.mouse_y == x % 200:
				good += 1
		_check(good == 320, "mouse %s: each canvas column and row maps to its pixel (%d of 320)" % [mode, good])
		# outside the image (an empty band, or a drag that left the control)
		_mouse_motion(canvas_rect, r.position - Vector2(50, 50))
		_check(gm.mouse_x == 0 and gm.mouse_y == 0, "mouse %s: a position before the image clamps to 0,0" % mode)
		_mouse_motion(canvas_rect, r.end + Vector2(50, 50))
		_check(gm.mouse_x == 319 and gm.mouse_y == 199, "mouse %s: a position after the image clamps to 319,199" % mode)

	# buttons: the mask of the held buttons, press and release
	var r: Rect2 = main.canvas_image_rect()
	var at := r.position + Vector2(10.5, 20.5) * (r.size.x / 320.0)
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	_check(gm.mouse_buttons == 1 and gm.mouse_x == 10 and gm.mouse_y == 20, "mouse: left press sets bit 0 and the position")
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_RIGHT, true, MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)
	_check(gm.mouse_buttons == 3, "mouse: left and right held is 3")
	_mouse_motion(canvas_rect, at, MOUSE_BUTTON_MASK_MIDDLE)
	_check(gm.mouse_buttons == 4, "mouse: middle held in a drag is 4")
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_XBUTTON1, true, MOUSE_BUTTON_MASK_MB_XBUTTON1)
	_check(gm.mouse_buttons == 0, "mouse: an extra button is not a game button")
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_LEFT, false, 0)
	_check(gm.mouse_buttons == 0, "mouse: release clears the buttons")

	# the cart reads the state: register W each frame, and 'm gm
	gm.stop()
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_LEFT, true, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_WHEEL_UP, true, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_WHEEL_UP, true, MOUSE_BUTTON_MASK_LEFT)
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_WHEEL_UP, false, MOUSE_BUTTON_MASK_LEFT)
	_check(gm.mouse_wheel == 2, "mouse: two wheel up steps are +2 (release is no step)")
	gm.force_frames(1)
	var w: int = main.vm._gr("W")
	_check((w & 0x3FF) == 10 and ((w >> 10) & 0x3FF) == 20 and ((w >> 20) & 0x3F) == 2 and ((w >> 26) & 0x3F) == 1,
		"mouse: register W has x, y, wheel and buttons after a frame (got $%x)" % w)
	gm.force_frames(1)
	w = main.vm._gr("W")
	_check(((w >> 20) & 0x3F) == 0 and ((w >> 26) & 0x3F) == 1, "mouse: the wheel is per frame, the held button stays")
	_mouse_button(canvas_rect, at, MOUSE_BUTTON_WHEEL_DOWN, true, 0)
	gm.force_frames(1)
	w = main.vm._gr("W")
	_check(((w >> 20) & 0x3F) == 0x3F and ((w >> 26) & 0x3F) == 0, "mouse: wheel down is -1 in 6 bits")
	for i in range(100):
		_mouse_button(canvas_rect, at, MOUSE_BUTTON_WHEEL_UP, true, 0)
	_check(gm.mouse_wheel == 31, "mouse: the wheel sum stays in the 6-bit range")
	gm.force_frames(1)
	var depth: int = main.vm.ds.size()
	main.vm.dput("m".unicode_at(0))
	gm._gm()
	var my: int = main.vm.dpop()
	var mx: int = main.vm.dpop()
	_check(mx == 10 and my == 20 and main.vm.ds.size() == depth, "mouse: 'm gm pushes x y (got %d %d)" % [mx, my])
	gm.start()
	main._set_play_fullscreen(false)
	await _frames(3)


func _click_signal(c: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = c.size / 2
	c.gui_input.emit(ev)


func load_giraffe_code() -> String:
	return load("res://game/Cart.gd").load_file("res://carts/giraffe.b4").code_text
