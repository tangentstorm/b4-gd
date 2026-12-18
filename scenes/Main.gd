extends Control

## Hello-cart main: canvas + editors + load/run .b4 cart.

@onready var canvas_rect: TextureRect = %CanvasRect
@onready var sprite_ed: SpriteEditor = %SpriteEditor
@onready var map_ed: MapEditor = %MapEditor
@onready var pal_ed: PaletteEditor = %PaletteEditor
@onready var status_label: Label = %StatusLabel
@onready var right_panel: TabContainer = %Right
@onready var code_tab: Control = %Code
@onready var code_status: RichTextLabel = %CodeStatus
@onready var fullscreen_btn: Button = %FullscreenBtn
@onready var code_btn: Button = %CodeBtn
@onready var title_label: Label = %Title
@onready var hint_label: Label = %Hint
@onready var code_edit: TextEdit = %CodeEdit
@onready var run_btn: Button = %RunBtn
@onready var cart_row: Control = %CartRow
@onready var cart_pick: OptionButton = %CartPick
@onready var save_btn: Button = %SaveBtn

## Design size of this scene. The layout and the fonts are made for it.
const DESIGN_SIZE := Vector2i(960, 640)

var vm: B4VM
var canvas: B4Canvas
var palette: B4Palette
var sprites: B4SpriteStore
var map_store: B4MapStore
var gm: B4Gm
var cart: B4Cart

## A test sets this to false before it adds the scene, so a headless run
## does not go into proof mode (which writes a PNG and quits).
var auto_proof: bool = true
var proof_mode: bool = false
var screenshot_mode: bool = false
var proof_frames_left: int = 0
var _tex: ImageTexture
var _cart_path: String = ""
## Name of the cart in the editor ("giraffe" for res://carts/giraffe.b4).
var _cart_name: String = ""
## Names in the cart picker, in the order of its items.
var _cart_names: PackedStringArray = PackedStringArray()
## Cart name -> .b4 text of a cart that the user left with the picker.
## It is memory only: it keeps the edits while the user looks at another cart.
## A page reload gives the packed carts again. Save .b4 makes the real file.
var _session_carts: Dictionary = {}
var _save_dialog: FileDialog
## Last file that Save .b4 wrote or offered ("" = none). For the status line and tests.
var last_saved: String = ""
var _play_fullscreen: bool = false
## Play mode only: the code editor + Run are shown next to the large canvas.
## The value is kept when play mode goes off, so the next play mode starts the same.
var _show_code: bool = false
## True while %Right shows only the Code tab, without the tab bar (play mode + show-code).
var _code_only: bool = false
## The tab that was open before %Right went to code-only. It comes back after.
var _edit_tab: int = 0
## True while _apply_play_layout changes the tab. Then the tab change moves no focus.
var _layout_tab_change: bool = false
## True after we successfully asked the browser for Fullscreen API (web only).
var _js_fs_requested: bool = false
## First part of the status line: "loaded <path>", "run buffer" or "asm error ...".
var _status_head: String = ""
## Assembler warnings of the last load / run ("line N: message").
var _asm_warnings: PackedStringArray = PackedStringArray()

## Most stack cells and warnings that the Code tab status shows.
const STATUS_STACK_CELLS := 8
const STATUS_WARNINGS := 20

const CART_PATH := "res://carts/giraffe.b4"
const PROOF_PNG := "/workspace/b4-godot-dig/giraffe-frame.png"
const HELLO_CART := "res://carts/hello.b4"
const CARTS_DIR := "res://carts"
## Carts of the export. Used when the directory list of the pack is empty.
const PACKED_CARTS: Array[String] = ["giraffe", "hello"]

func _ready() -> void:
	# The project viewport is 1280x720 for the TermGrid scenes. This scene is
	# laid out for 960x640, so it sets its own design size.
	get_window().content_scale_size = DESIGN_SIZE
	var args := OS.get_cmdline_user_args()
	proof_mode = "proof" in args or (auto_proof and DisplayServer.get_name() == "headless")
	screenshot_mode = "screenshot" in args
	_cart_name = CART_PATH.get_file().get_basename()
	for a in args:
		if a.begins_with("cart="):
			_cart_name = a.substr(5)
			break
	_cart_path = _cart_file(_cart_name)

	vm = B4VM.new()
	canvas = B4Canvas.new()
	palette = B4Palette.new()
	sprites = B4SpriteStore.new()
	map_store = B4MapStore.new()
	gm = B4Gm.new()
	gm.setup(vm, canvas, palette, sprites, map_store)
	gm.frame_advanced.connect(_on_frame)

	_tex = ImageTexture.create_from_image(canvas.image)
	canvas_rect.texture = _tex
	canvas_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	sprite_ed.setup(sprites, palette)
	map_ed.setup(map_store, sprites, palette)
	pal_ed.setup(palette)
	pal_ed.color_selected.connect(_on_color_selected)
	canvas_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas_rect.gui_input.connect(_on_canvas_gui_input)
	sprite_ed.sprite_changed.connect(func(): map_ed.queue_redraw())
	# The map brush is the sprite that is selected in the Sprites tab.
	sprite_ed.sprite_selected.connect(map_ed.set_brush)
	map_ed.set_brush(sprite_ed.current_sprite)
	map_ed.map_changed.connect(func(): pass)

	if fullscreen_btn and not proof_mode:
		fullscreen_btn.pressed.connect(_toggle_play_fullscreen)
	if code_btn and not proof_mode:
		code_btn.pressed.connect(_toggle_show_code)
	if run_btn and not proof_mode:
		run_btn.pressed.connect(_reboot_from_buffer)
	# b4 syntax highlighting for the __code__ buffer (b4-gd #11).
	if code_edit:
		code_edit.syntax_highlighter = B4Highlighter.new()
	# Code editor unused in headless proof (no need to focus / type).
	if code_edit and proof_mode:
		code_edit.editable = false
	right_panel.tab_changed.connect(_on_tab_changed)

	_fill_cart_picker()
	if cart_pick and not proof_mode:
		cart_pick.item_selected.connect(_on_cart_picked)
	if save_btn and not proof_mode:
		save_btn.pressed.connect(_on_save_pressed)

	_load_and_boot(_cart_path)

	if proof_mode:
		if not gm.animating:
			gm.start()
		gm.set_key_bits(2) # right — walk
		proof_frames_left = 30
		gm.force_frames(30)
		_refresh_canvas()
		var err := canvas.save_png(PROOF_PNG)
		status_label.text = "proof PNG -> %s (err=%s) tick=%d" % [PROOF_PNG, err, gm.frame_count]
		print(status_label.text)
		if DisplayServer.get_name() == "headless":
			await get_tree().create_timer(0.1).timeout
			get_tree().quit(0)
	elif screenshot_mode:
		if not gm.animating:
			gm.start()
		gm.set_key_bits(2)
		gm.force_frames(8)
		_refresh_canvas()
		call_deferred("_capture_window")

func _cart_file(cart_name: String) -> String:
	return "%s/%s%s" % [CARTS_DIR, cart_name, B4Cart.EXT]

## Fill the picker with the carts of res://carts and select the current cart.
func _fill_cart_picker() -> void:
	# Only carts with __gfx__: the terminal carts (hello-term, mineswpr) are for other scenes.
	_cart_names = B4Cart.list_names(CARTS_DIR, true)
	if _cart_names.is_empty():
		for n in PACKED_CARTS:
			if FileAccess.file_exists(_cart_file(n)):
				_cart_names.append(n)
	if not _cart_names.has(_cart_name):
		# cart=name user arg with a name that is not in the list.
		_cart_names.append(_cart_name)
	if cart_pick == null:
		return
	cart_pick.clear()
	for n in _cart_names:
		cart_pick.add_item(n)
	cart_pick.select(_cart_names.find(_cart_name))

func _on_cart_picked(idx: int) -> void:
	# Give the arrow keys back to the game.
	cart_pick.release_focus()
	if idx >= 0 and idx < _cart_names.size():
		switch_cart(_cart_names[idx])

## Switch to another cart: its __code__ goes into the editor, and its gfx / map /
## palette replace the live stores. The cart that the user leaves is kept in
## memory (buffer + live assets), so its edits are there when the user comes back.
func switch_cart(cart_name: String) -> void:
	if cart_name == _cart_name:
		return
	if not _session_carts.has(cart_name) and not FileAccess.file_exists(_cart_file(cart_name)):
		# Stay on the current cart: the editor, the stores and the VM do not change.
		_say("cart not found: %s" % _cart_file(cart_name))
		if cart_pick:
			cart_pick.select(_cart_names.find(_cart_name))
		return
	if cart != null:
		# Keep a session copy only when the cart is not the same as its file.
		var now := cart_text()
		if now != _packed_text(_cart_name):
			_session_carts[_cart_name] = now
		else:
			_session_carts.erase(_cart_name)
	_cart_name = cart_name
	_cart_path = _cart_file(cart_name)
	if cart_pick:
		cart_pick.select(_cart_names.find(cart_name))
	_load_and_boot(_cart_path)

## The .b4 text that cart_text() gives for the cart file with no edits ("" = no file).
func _packed_text(cart_name: String) -> String:
	var path := _cart_file(cart_name)
	if not FileAccess.file_exists(path):
		return ""
	var c := B4Cart.load_file(path)
	var s := B4SpriteStore.new()
	var m := B4MapStore.new()
	var p := B4Palette.new()
	c.apply_assets(s, m, p)
	return c.serialize(s, m, p)

## The cart as .b4 text: the code buffer + the live sprite / map / palette stores.
func cart_text() -> String:
	var out := B4Cart.new()
	out.code_text = code_edit.text if code_edit else (cart.code_text if cart else "")
	return out.serialize(sprites, map_store, palette)

func _load_and_boot(path: String) -> void:
	var source := path
	vm.clear()
	gm.stop()
	if _session_carts.has(_cart_name):
		cart = B4Cart.new()
		cart.parse(_session_carts[_cart_name])
		source = "%s (edits of this session)" % _cart_name
	elif not FileAccess.file_exists(path):
		# Keep the editor as it is. Nothing runs.
		_say("cart not found: %s" % path)
		_refresh_canvas()
		return
	else:
		cart = B4Cart.load_file(path)
	cart.replace_assets(sprites, map_store, palette)
	sprite_ed.queue_redraw()
	map_ed.queue_redraw()
	pal_ed.queue_redraw()
	# Seed in-memory __code__ buffer from cart (disk only on initial load).
	if code_edit:
		code_edit.text = cart.code_text
	# Assemble + boot Forth (:I / :U / :R then 'p gm)
	_run_cart_code("loaded %s" % source)

## Re-assemble from the in-memory TextEdit buffer (not disk). Keeps live gfx/map/palette.
func _reboot_from_buffer() -> void:
	if cart == null:
		return
	var buf := code_edit.text if code_edit else cart.code_text
	cart.code_text = buf
	vm.clear()
	gm.stop()
	# Keep existing sprite/map/palette stores (pencil editors stay authoritative).
	_run_cart_code("run buffer")

## Assemble + boot cart.code_text, then show the result in both status lines.
## `ok_head` is the first part of the status when the assembler has no error.
func _run_cart_code(ok_head: String) -> void:
	var err := cart.run_code(vm)
	_asm_warnings = B4Asm.warnings()
	if err.is_empty():
		_status_head = ok_head
	else:
		# Don't leave VM half-booted after a failed assemble.
		vm.clear()
		gm.stop()
		_status_head = "asm error (line %d): %s" % [B4Asm.error_line(), err]
	_update_status()
	print(status_label.text)
	for w in _asm_warnings:
		print("asm warning: ", w)
	_refresh_canvas()

func _registers_text() -> String:
	return "U=%d R=%d I=%d anim=%s" % [
		vm._gr("U"), vm._gr("R"), vm._gr("I"), str(gm.animating)
	]

## Data stack, top cell last: "stack(3): 1 2 FF". Only the top cells are shown.
func _stack_text() -> String:
	var n: int = vm.ds.size()
	var cells: PackedStringArray = PackedStringArray()
	for i in range(maxi(0, n - STATUS_STACK_CELLS), n):
		cells.append("%X" % (int(vm.ds[i]) & 0xFFFFFFFF))
	var lead := ".. " if n > STATUS_STACK_CELLS else ""
	return "stack(%d): %s%s" % [n, lead, " ".join(cells)]

## Full status for the Code tab: result, registers, stack, assembler warnings.
func _code_status_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(_status_head)
	lines.append(_registers_text())
	lines.append(_stack_text())
	if _asm_warnings.is_empty():
		lines.append("no asm warnings")
	else:
		lines.append("asm warnings: %d" % _asm_warnings.size())
		for i in range(mini(_asm_warnings.size(), STATUS_WARNINGS)):
			lines.append(_asm_warnings[i])
		if _asm_warnings.size() > STATUS_WARNINGS:
			lines.append(".. and %d more" % (_asm_warnings.size() - STATUS_WARNINGS))
	return "\n".join(lines)

## Show a result that is not from the assembler (save, download, cart not found).
## It is the head of both status lines until the next load or run.
func _say(head: String) -> void:
	_status_head = head
	_update_status()
	print(status_label.text)

## Write the short status (left column) and the full status (Code tab).
## The text is set only when it changes, so this is safe to call each frame.
func _update_status() -> void:
	var short_text := "%s | %s" % [_status_head, _registers_text()]
	if not _asm_warnings.is_empty():
		short_text += " | warnings=%d" % _asm_warnings.size()
	if status_label.text != short_text:
		status_label.text = short_text
	var full_text := _code_status_text()
	if code_status.text != full_text:
		code_status.text = full_text

## The Code tab opens with the caret in the buffer, so no extra click is necessary.
func _on_tab_changed(tab: int) -> void:
	if proof_mode or code_edit == null or _layout_tab_change:
		return
	if right_panel.get_tab_control(tab) == code_tab:
		code_edit.grab_focus()

func _on_save_pressed() -> void:
	save_btn.release_focus()
	save_cart()

## Save .b4: the code buffer + live gfx / map / palette as one .b4 file.
## Web: the browser downloads the file. The page has no disk cart, so the
## packed cart does not change. Native: a file dialog, then a write to disk.
func save_cart() -> void:
	var file_name := B4Cart.file_name(_cart_name)
	if OS.has_feature("web"):
		var data := cart_text().to_utf8_buffer()
		JavaScriptBridge.download_buffer(data, file_name, "text/plain")
		last_saved = file_name
		_say("download %s (%d bytes) | a browser download: the packed cart does not change" % [
			file_name, data.size()
		])
		return
	if _save_dialog == null:
		_save_dialog = FileDialog.new()
		_save_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_save_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_save_dialog.filters = PackedStringArray(["*.b4 ; b4 cart"])
		_save_dialog.title = "Save cart as .b4"
		_save_dialog.file_selected.connect(save_cart_to)
		add_child(_save_dialog)
	_save_dialog.current_file = file_name
	_save_dialog.popup_centered_ratio(0.7)

## Write the cart text to a file (native). Returns OK or the file error.
func save_cart_to(path: String) -> Error:
	if not path.ends_with(B4Cart.EXT):
		path += B4Cart.EXT
	var text := cart_text()
	var err := B4Cart.write_text(path, text)
	if err != OK:
		# Do not name the file as saved: it can be empty or cut.
		_say("save error: cannot write %s (%s)" % [path, error_string(err)])
		return err
	last_saved = path
	_say("saved %s (%d bytes)" % [path, text.to_utf8_buffer().size()])
	return OK

func _code_editor_focused() -> bool:
	if code_edit == null:
		return false
	if code_edit.has_focus():
		return true
	var fo := get_viewport().gui_get_focus_owner()
	return fo != null and (fo == code_edit or code_edit.is_ancestor_of(fo))

func _process(delta: float) -> void:
	_update_keys()
	gm.tick_delta(delta)
	if canvas.dirty:
		_refresh_canvas()
	# Stack / U R I / anim change while the cart runs: keep the status current.
	if not proof_mode and cart != null:
		_update_status()
	# If the user left browser fullscreen via Esc, drop playable fullscreen too.
	if _play_fullscreen and _js_fs_requested and OS.has_feature("web") and not proof_mode:
		if not _js_is_fullscreen():
			_js_fs_requested = false
			_set_play_fullscreen(false, false)

func _refresh_canvas() -> void:
	_tex = ImageTexture.create_from_image(canvas.image)
	canvas_rect.texture = _tex
	canvas.dirty = false

func _on_frame(_tick: int) -> void:
	pass

func _on_color_selected(idx: int) -> void:
	sprite_ed.current_color = idx
	sprite_ed.queue_redraw()

## True while a text control has the keyboard focus (the user types text).
## Then the keys are text, not game input.
func _typing_text() -> bool:
	var fo := get_viewport().gui_get_focus_owner()
	return fo != null and fo.is_visible_in_tree() and (fo is TextEdit or fo is LineEdit)

## Input on the play canvas. A click gives the keys back to the game.
## Motion, buttons and the wheel go to the game device (`'m gm`, register W).
func _on_canvas_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouse):
		return
	var p := canvas_point(event.position)
	gm.set_mouse(p.x, p.y, event.button_mask & 7)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			gm.add_wheel(1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			gm.add_wheel(-1)
		var fo := get_viewport().gui_get_focus_owner()
		if fo != null:
			fo.release_focus()

## The rectangle of the 320x200 image inside CanvasRect (local coordinates).
## CanvasRect keeps the aspect ratio and centers the image, so there can be
## empty bands at the sides or at the top and bottom.
func canvas_image_rect() -> Rect2:
	var tex := Vector2(canvas.image.get_size())
	var box := canvas_rect.size
	var k: float = min(box.x / tex.x, box.y / tex.y)
	if k <= 0.0:
		return Rect2(Vector2.ZERO, tex)
	var size := tex * k
	return Rect2((box - size) / 2.0, size)

## A CanvasRect local position as a canvas pixel. A position outside the image
## (an empty band, or a drag that left the control) gives the nearest pixel.
func canvas_point(local: Vector2) -> Vector2i:
	var r := canvas_image_rect()
	var tex := canvas.image.get_size()
	var q := (local - r.position) / r.size * Vector2(tex)
	return Vector2i(clampi(floori(q.x), 0, tex.x - 1), clampi(floori(q.y), 0, tex.y - 1))

func _update_keys() -> void:
	# Input.is_key_pressed() is global: it does not know that a TextEdit used
	# the key. So the game gets neutral keys while the user types.
	gm.set_key_bits(0 if _typing_text() else _poll_key_bits())

func _poll_key_bits() -> int:
	var bits := 0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		bits |= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		bits |= 2
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_X):
		bits |= 4
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		bits |= 8
	return bits

func _unhandled_input(event: InputEvent) -> void:
	if proof_mode:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: Key = event.keycode
		if k == KEY_F5:
			_reboot_from_buffer()
			get_viewport().set_input_as_handled()
		elif k == KEY_F or k == KEY_F11:
			# Don't steal F/F11 for fullscreen while typing in the code buffer.
			if _code_editor_focused():
				return
			_toggle_play_fullscreen()
			get_viewport().set_input_as_handled()
		elif k == KEY_C and _play_fullscreen:
			# Play mode only. Don't steal C while typing in the code buffer.
			if _code_editor_focused():
				return
			_toggle_show_code()
			get_viewport().set_input_as_handled()
		elif k == KEY_ESCAPE and _play_fullscreen:
			_set_play_fullscreen(false)
			get_viewport().set_input_as_handled()

func _toggle_play_fullscreen() -> void:
	_set_play_fullscreen(not _play_fullscreen)

func _toggle_show_code() -> void:
	_set_show_code(not _show_code)

## Show-code toggle (play mode): show the Code tab (Run, editor, status) next to
## the canvas, without the tab bar. Palette / sprites / map stay hidden.
## Outside play mode the flag has no effect.
func _set_show_code(on: bool) -> void:
	_show_code = on
	_apply_play_layout()
	if not _play_fullscreen or proof_mode or code_edit == null:
		return
	if on:
		# Caret in the buffer, so no extra click is necessary.
		code_edit.grab_focus()
	elif _code_editor_focused():
		# Give the keys (F, C, Esc) back to the play screen.
		get_viewport().gui_release_focus()

## Set the visibility of the right column and its parts from the two flags.
func _apply_play_layout() -> void:
	var code_on := _play_fullscreen and _show_code
	if right_panel:
		right_panel.visible = not _play_fullscreen or code_on
		if code_on != _code_only:
			_code_only = code_on
			# Code-only: the Code tab is open and there is no tab bar, so there
			# is no way to the palette / sprites / map tabs.
			_layout_tab_change = true
			if code_on:
				_edit_tab = right_panel.current_tab
				right_panel.current_tab = right_panel.get_tab_idx_from_control(code_tab)
			else:
				right_panel.current_tab = _edit_tab
			_layout_tab_change = false
			right_panel.tabs_visible = not code_on
	# Cart picker + Save are edit tools: play mode keeps the canvas large.
	if cart_row:
		cart_row.visible = not _play_fullscreen
	if fullscreen_btn:
		fullscreen_btn.text = "[Exit FS]" if _play_fullscreen else "[Fullscreen]"
	if code_btn:
		code_btn.visible = _play_fullscreen
		code_btn.text = "[Hide code]" if code_on else "[Show code]"
	if title_label:
		if _play_fullscreen:
			title_label.text = "b4-gd Giraffe — PLAY · Esc/F exit fullscreen · C code · F5 run buffer"
		else:
			title_label.text = "b4-gd Giraffe — arrows/WASD · F fullscreen · F5 run buffer"

## Playable fullscreen: hide editor sidebar so 320×200 canvas scales up (nearest).
## The show-code toggle brings back only the code editor (see _set_show_code).
## On web, also toggle the browser Fullscreen API on the Godot canvas.
func _set_play_fullscreen(on: bool, touch_js: bool = true) -> void:
	_play_fullscreen = on
	_apply_play_layout()

	if proof_mode or screenshot_mode:
		return

	if OS.has_feature("web"):
		if touch_js:
			_js_set_fullscreen(on)
	else:
		# Native: window chrome fullscreen pairs with sidebar hide.
		if DisplayServer.get_name() != "headless":
			if on:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _js_set_fullscreen(on: bool) -> void:
	if not OS.has_feature("web"):
		return
	# Godot 4.x web: JavaScriptBridge.eval (singleton present in official templates).
	if on:
		_js_fs_requested = true
		JavaScriptBridge.eval("""
(function () {
  var el = document.getElementById('canvas') || document.documentElement;
  if (!document.fullscreenElement && el && el.requestFullscreen) {
    el.requestFullscreen().catch(function (e) { console.warn('b4 fullscreen:', e); });
  }
})();
""", true)
	else:
		_js_fs_requested = false
		JavaScriptBridge.eval("""
(function () {
  if (document.fullscreenElement && document.exitFullscreen) {
    document.exitFullscreen();
  }
})();
""", true)

func _js_is_fullscreen() -> bool:
	if not OS.has_feature("web"):
		return false
	var r: Variant = JavaScriptBridge.eval("document.fullscreenElement !== null", true)
	return r == true or r == 1

func _capture_window() -> void:
	await get_tree().create_timer(0.4).timeout
	var tex := get_viewport().get_texture()
	if tex:
		var img := tex.get_image()
		img.save_png("/workspace/b4-godot-dig/giraffe-window.png")
		print("window screenshot saved")
	else:
		canvas.save_png("/workspace/b4-godot-dig/giraffe-window.png")
		print("window screenshot fallback=canvas")
	get_tree().quit(0)
