extends SceneTree
## Headless proof for cart save / download and the cart picker (b4-gd #10).
##
## Run (once per fresh checkout: godot --headless --path . --import):
##   godot --headless --path . --script res://tools/test_cart_save.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL".
## Exit code 0 on PASS. No network. Files go only to a new directory below the
## system temp directory, and the test deletes it at the end.
##
## Option (after --):  shots=<dir>   save PNGs of the edit screen (needs a
##                                   display, for example xvfb-run; not with --headless)

const MainScene := preload("res://scenes/Main.tscn")

const VIEW := Vector2(960, 640)
const CARTS := "res://carts"

var _checks := 0
var _fail := 0
var _shots_dir := ""
var _tmp := ""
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


func _on_screen(c: Control) -> bool:
	var r := c.get_global_rect()
	return c.is_visible_in_tree() and r.size.x > 0 and r.size.y > 0 \
		and Rect2(Vector2.ZERO, VIEW).encloses(r)


func _read(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	return f.get_as_text() if f else ""


## New stores with the assets of a .b4 text: [sprites, map, palette].
func _stores_of(text: String) -> Array:
	var c := B4Cart.new()
	c.parse(text)
	var s := B4SpriteStore.new()
	var m := B4MapStore.new()
	var p := B4Palette.new()
	c.apply_assets(s, m, p)
	return [s, m, p]


func _same_assets(a: Array, s: B4SpriteStore, m: B4MapStore, p: B4Palette) -> bool:
	return a[0].sprites == s.sprites and a[1].map == m.map and a[2].colors == p.colors


func _live_equals(text: String) -> bool:
	return _same_assets(_stores_of(text), main.sprites, main.map_store, main.palette)


func _rm_tmp() -> void:
	if _tmp == "":
		return
	var d := DirAccess.open(_tmp)
	if d:
		for f in d.get_files():
			d.remove(f)
	DirAccess.remove_absolute(_tmp)


func _cart_rules() -> void:
	# --- rule: both carts are in the project and in the export ---------------
	var all_names := B4Cart.list_names(CARTS)
	_check(all_names.has("giraffe") and all_names.has("hello") and all_names.has("hello-term"),
		"list_names: all .b4 files, with the terminal carts (%s)" % str(all_names))
	var names := B4Cart.list_names(CARTS, true)
	_check(names == PackedStringArray(["giraffe", "hello", "ld28"]),
		"list_names gfx_only: the editor carts are [giraffe, hello, ld28] (%s)" % str(names))
	# An empty __gfx__ section counts (ld28 draws only gm boxes); no section does not.
	var g := B4Cart.new()
	g.parse("__code__\nrt\n\n__gfx__\n\n__palette__\n666666\n")
	_check(g.has_gfx and g.gfx_text.is_empty(), "has_gfx: an empty __gfx__ section counts")
	g.parse("__code__\nrt\n")
	_check(not g.has_gfx, "has_gfx: a parse with no __gfx__ section resets it")
	var preset := ConfigFile.new()
	_check(preset.load("res://export_presets.cfg") == OK, "export_presets.cfg loads")
	var exclude := str(preset.get_value("preset.0", "exclude_filter", "?"))
	var include := str(preset.get_value("preset.0", "include_filter", ""))
	_check(not exclude.contains("hello") and not exclude.contains(".b4"),
		"export: no exclude of hello.b4 (exclude_filter=\"%s\")" % exclude)
	_check(include.contains("*.b4"), "export: include_filter has *.b4")

	_check(B4Cart.file_name("giraffe") == "giraffe.b4", "file_name: giraffe -> giraffe.b4")
	_check(B4Cart.file_name("") == "cart.b4", "file_name: empty name -> cart.b4")
	_check(not B4Cart.file_name("a/b:c").contains("/"), "file_name: no path separator in the name")

	# --- rule: serialize gives the four sections and loads back the same -----
	for n in names:
		var src := _read("%s/%s.b4" % [CARTS, n])
		var c := B4Cart.new()
		c.parse(src)
		var st := _stores_of(src)
		var out := c.serialize(st[0], st[1], st[2])
		var order_ok := true
		var last := -1
		for sec in ["__code__", "__gfx__", "__map__", "__palette__"]:
			var at := out.find(sec + "\n")
			if at <= last:
				order_ok = false
			last = at
		_check(order_ok, "%s: serialize has __code__ __gfx__ __map__ __palette__ in order" % n)
		var back := B4Cart.new()
		back.parse(out)
		_check(back.code_text == c.code_text and not back.code_text.is_empty(),
			"%s: serialize keeps __code__" % n)
		_check(_same_assets(_stores_of(out), st[0], st[1], st[2]),
			"%s: serialize keeps gfx / map / palette" % n)

	# --- rule: a cart switch replaces the assets, it does not mix them -------
	var s := B4SpriteStore.new()
	var m := B4MapStore.new()
	var p := B4Palette.new()
	s.fill_sprite(200, 7)
	m.set_cell(63, 63, 9)
	p.set_color(255, 0xFF123456)
	var hello_src := _read(CARTS + "/hello.b4")
	var hello := B4Cart.new()
	hello.parse(hello_src)
	hello.replace_assets(s, m, p)
	_check(_same_assets(_stores_of(hello_src), s, m, p),
		"replace_assets: nothing of the previous cart stays in the stores")
	var empty := B4Cart.new()
	empty.parse("__code__\nrt\n")
	empty.replace_assets(s, m, p)
	_check(_same_assets([B4SpriteStore.new(), B4MapStore.new(), B4Palette.new()], s, m, p),
		"replace_assets: a cart with no asset sections gives default stores")


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			_shots_dir = a.substr(6)
	_tmp = OS.get_temp_dir().path_join("b4gd-cart-save-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_tmp)

	_cart_rules()

	var giraffe_src := _read(CARTS + "/giraffe.b4")
	var hello_src := _read(CARTS + "/hello.b4")
	var giraffe := B4Cart.new()
	giraffe.parse(giraffe_src)
	var hello := B4Cart.new()
	hello.parse(hello_src)

	root.size = Vector2i(VIEW)
	main = MainScene.instantiate()
	main.auto_proof = false
	root.add_child(main)
	main.screenshot_mode = true # no window / browser calls in the test
	await _frames(3)

	var pick: OptionButton = main.get_node("%CartPick")
	var save_btn: Button = main.get_node("%SaveBtn")
	var cart_row: Control = main.get_node("%CartRow")
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var status: Label = main.get_node("%StatusLabel")

	_check(not main.proof_mode, "test scene is not in proof mode")

	# --- rule: the UI has a cart picker with both carts ----------------------
	var items: Array = []
	for i in range(pick.item_count):
		items.append(pick.get_item_text(i))
	_check(items == ["giraffe", "hello", "ld28"], "picker: items are [giraffe, hello, ld28] (%s)" % str(items))
	_check(pick.get_item_text(pick.selected) == "giraffe", "picker: giraffe is selected at the start")
	_check(_on_screen(pick) and _on_screen(save_btn) and save_btn.text == "Save .b4",
		"edit mode: picker and [Save .b4] are on screen at 960x640")
	for path in ["%Title", "%CanvasRect", "%StatusLabel", "%Hint", "%Right"]:
		_check(_on_screen(main.get_node(path)), "edit mode: %s is on screen with the cart row" % path)
	_check(main.get_node("%CanvasRect").size.y >= 400, "edit mode: the canvas keeps its 400px height")
	_check(code_edit.text == giraffe.code_text and _live_equals(giraffe_src),
		"start: giraffe code is in the editor and its assets are live")
	if _shots_dir != "":
		await _frames(3)
		root.get_texture().get_image().save_png("%s/cart-row.png" % _shots_dir)

	# --- rule: a switch loads __code__ into the editor and applies the assets
	pick.select(1)
	pick.item_selected.emit(1)
	await _frames(2)
	_check(main._cart_name == "hello" and code_edit.text == hello.code_text,
		"pick hello: hello __code__ is in the editor")
	_check(_live_equals(hello_src), "pick hello: live gfx / map / palette are those of hello only")
	_check(status.text.begins_with("loaded res://carts/hello.b4") and main.vm._gr("U") != 0
		and main.gm.animating, "pick hello: the cart runs (%s)" % status.text)

	if _shots_dir != "":
		await _frames(3)
		root.get_texture().get_image().save_png("%s/cart-hello.png" % _shots_dir)

	# --- rule: editors stay authoritative in memory until save ---------------
	main.sprites.set_pixel(5, 3, 4, 9)
	main.map_store.set_cell(7, 2, 5)
	main.palette.set_color(3, 0xFF102030)
	code_edit.text = hello.code_text + "\n# edited"
	var edited := str(main.cart_text())
	var edited_cart := B4Cart.new()
	edited_cart.parse(edited)
	_check(edited_cart.code_text == code_edit.text.strip_edges(), "cart_text: has the code buffer, not the packed code")
	var es := _stores_of(edited)
	_check(es[0].get_pixel(5, 3, 4) == 9 and es[1].get_cell(7, 2) == 5 and es[2].to_hex_rrggbb(3) == "102030",
		"cart_text: has the live sprite / map / palette edits")

	# --- rule: save writes the buffer + live assets as a .b4 file (native) ---
	var packed_before := FileAccess.get_file_as_bytes(CARTS + "/hello.b4")
	var out_path := _tmp.path_join("hello-out.b4")
	var err: Error = main.save_cart_to(out_path)
	_check(err == OK and FileAccess.file_exists(out_path), "save: the file is written")
	_check(_read(out_path) == edited, "save: the file is the code buffer + live assets")
	_check(main.last_saved == out_path and status.text.begins_with("saved " + out_path),
		"save: status names the file (%s)" % status.text)
	var reload := B4Cart.load_file(out_path)
	_check(reload.code_text == edited_cart.code_text and _live_equals(_read(out_path)),
		"save: the file loads back as the same cart")
	_check(FileAccess.get_file_as_bytes(CARTS + "/hello.b4") == packed_before,
		"save: the packed res://carts/hello.b4 does not change")
	err = main.save_cart_to(_tmp.path_join("noext"))
	_check(err == OK and FileAccess.file_exists(_tmp.path_join("noext.b4")),
		"save: a name with no extension gets .b4")
	err = main.save_cart_to(_tmp.path_join("no-such-dir/x.b4"))
	_check(err != OK and status.text.begins_with("save error:"),
		"save: a write error is reported, not hidden (%s)" % status.text)
	_check(B4Cart.file_name(main._cart_name) == "hello.b4", "save: the offered file name is hello.b4")

	# --- rule: a write that fails after an open that is OK is an error --------
	# A test cannot make the disk full. So it checks the read-back step with a
	# file that has only a part of the text (a cut write), and an empty file.
	_check(main.last_saved == _tmp.path_join("noext.b4"), "save: a failed save does not change last_saved")
	var cut := _tmp.path_join("cut.b4")
	var cf := FileAccess.open(cut, FileAccess.WRITE)
	cf.store_string(edited.substr(0, 100))
	cf.close()
	_check(B4Cart.verify_text(cut, edited) != OK, "verify_text: a cut file is not OK")
	cf = FileAccess.open(cut, FileAccess.WRITE)
	cf.close()
	_check(B4Cart.verify_text(cut, edited) != OK, "verify_text: an empty file is not OK")
	_check(B4Cart.verify_text(_tmp.path_join("none.b4"), edited) != OK, "verify_text: no file is not OK")
	_check(B4Cart.verify_text(out_path, edited) == OK, "verify_text: the whole text is OK")
	var wt := _tmp.path_join("wt.b4")
	_check(B4Cart.write_text(wt, "a\nb") == OK and _read(wt) == "a\nb", "write_text: OK only with the whole text in the file")
	_check(B4Cart.write_text(_tmp.path_join("no-such-dir/y.b4"), "a") != OK, "write_text: open error is returned")

	# --- rule: a switch does not lose the edits of the cart that was left ----
	pick.select(0)
	pick.item_selected.emit(0)
	await _frames(2)
	_check(code_edit.text == giraffe.code_text and _live_equals(giraffe_src),
		"pick giraffe: giraffe code and assets, no hello edits")
	_check(status.text.begins_with("loaded res://carts/giraffe.b4"),
		"pick giraffe: a cart with no edits loads from its file (%s)" % status.text)
	main.switch_cart("hello")
	await _frames(2)
	_check(pick.get_item_text(pick.selected) == "hello" and code_edit.text == edited_cart.code_text
		and _live_equals(edited), "back to hello: the edits of this session are there")
	_check(status.text.begins_with("loaded hello (edits of this session)"),
		"back to hello: status says that it is the session copy (%s)" % status.text)
	main.switch_cart("hello")
	_check(_live_equals(edited), "pick the current cart: no reload")

	# --- rule: a cart that is not there is an error, the editor stays --------
	main.switch_cart("nope")
	await _frames(1)
	_check(status.text.begins_with("cart not found:") and main._cart_name == "hello"
		and pick.get_item_text(pick.selected) == "hello" and code_edit.text == edited_cart.code_text
		and _live_equals(edited) and not main._session_carts.has("nope"),
		"unknown cart: status says not found, hello stays (%s)" % status.text)
	main.switch_cart("giraffe")
	await _frames(1)
	_check(main._cart_name == "giraffe" and _live_equals(giraffe_src), "giraffe loads after the error")

	# --- rule: play mode keeps the large canvas (cart row is an edit tool) ---
	main._set_play_fullscreen(true)
	await _frames(2)
	_check(not cart_row.is_visible_in_tree(), "play mode: cart row is hidden")
	main._set_play_fullscreen(false)
	await _frames(2)
	_check(_on_screen(pick) and _on_screen(save_btn), "edit mode again: cart row is back")

	_rm_tmp()
	_check(not DirAccess.dir_exists_absolute(_tmp), "the temp directory is removed")

	print("checks: %d  failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	main.queue_free()
	await _frames(2)
	quit(0 if _fail == 0 else 1)
