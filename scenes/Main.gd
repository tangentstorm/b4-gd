extends Control

## Hello-cart main: canvas + editors + load/run .b4 cart.

@onready var canvas_rect: TextureRect = %CanvasRect
@onready var sprite_ed: SpriteEditor = %SpriteEditor
@onready var map_ed: MapEditor = %MapEditor
@onready var pal_ed: PaletteEditor = %PaletteEditor
@onready var status_label: Label = %StatusLabel
@onready var right_panel: VBoxContainer = %Right
@onready var fullscreen_btn: Button = %FullscreenBtn
@onready var title_label: Label = %Title
@onready var hint_label: Label = %Hint
@onready var code_edit: TextEdit = %CodeEdit
@onready var run_btn: Button = %RunBtn

var vm: B4VM
var canvas: B4Canvas
var palette: B4Palette
var sprites: B4SpriteStore
var map_store: B4MapStore
var gm: B4Gm
var cart: B4Cart

var proof_mode: bool = false
var screenshot_mode: bool = false
var proof_frames_left: int = 0
var _tex: ImageTexture
var _cart_path: String = ""
var _play_fullscreen: bool = false
## True after we successfully asked the browser for Fullscreen API (web only).
var _js_fs_requested: bool = false

const CART_PATH := "res://carts/giraffe.b4"
const PROOF_PNG := "/workspace/b4-godot-dig/giraffe-frame.png"
const HELLO_CART := "res://carts/hello.b4"

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	proof_mode = "proof" in args or DisplayServer.get_name() == "headless"
	screenshot_mode = "screenshot" in args
	_cart_path = CART_PATH
	for a in args:
		if a.begins_with("cart="):
			var name := a.substr(5)
			_cart_path = "res://carts/%s.b4" % name
			break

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
	sprite_ed.sprite_changed.connect(func(): map_ed.queue_redraw())
	map_ed.map_changed.connect(func(): pass)

	if fullscreen_btn and not proof_mode:
		fullscreen_btn.pressed.connect(_toggle_play_fullscreen)
	if run_btn and not proof_mode:
		run_btn.pressed.connect(_reboot_from_buffer)
	# Code editor unused in headless proof (no need to focus / type).
	if code_edit and proof_mode:
		code_edit.editable = false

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

func _load_and_boot(path: String) -> void:
	cart = B4Cart.load_file(path)
	cart.apply_assets(sprites, map_store, palette)
	sprite_ed.queue_redraw()
	map_ed.queue_redraw()
	pal_ed.queue_redraw()
	# Seed in-memory __code__ buffer from cart (disk only on initial load).
	if code_edit:
		code_edit.text = cart.code_text
	# Assemble + boot Forth (:I / :U / :R then 'p gm)
	var err := cart.run_code(vm)
	if not err.is_empty():
		vm.clear()
		gm.stop()
		status_label.text = "asm error: %s" % err
		print(status_label.text)
		_refresh_canvas()
		return
	status_label.text = "loaded %s | U=%d R=%d I=%d anim=%s" % [
		path, vm._gr("U"), vm._gr("R"), vm._gr("I"), str(gm.animating)
	]
	print(status_label.text)
	_refresh_canvas()

## Re-assemble from the in-memory TextEdit buffer (not disk). Keeps live gfx/map/palette.
func _reboot_from_buffer() -> void:
	if cart == null:
		return
	var buf := code_edit.text if code_edit else cart.code_text
	cart.code_text = buf
	vm.clear()
	gm.stop()
	# Keep existing sprite/map/palette stores (pencil editors stay authoritative).
	var err := cart.run_code(vm)
	if not err.is_empty():
		# Don't leave VM half-booted after a failed assemble.
		vm.clear()
		gm.stop()
		status_label.text = "asm error: %s" % err
		print(status_label.text)
		_refresh_canvas()
		return
	status_label.text = "run buffer | U=%d R=%d I=%d anim=%s" % [
		vm._gr("U"), vm._gr("R"), vm._gr("I"), str(gm.animating)
	]
	print(status_label.text)
	_refresh_canvas()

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

func _update_keys() -> void:
	var bits := 0
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		bits |= 1
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		bits |= 2
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_X):
		bits |= 4
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		bits |= 8
	gm.set_key_bits(bits)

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
		elif k == KEY_ESCAPE and _play_fullscreen:
			_set_play_fullscreen(false)
			get_viewport().set_input_as_handled()

func _toggle_play_fullscreen() -> void:
	_set_play_fullscreen(not _play_fullscreen)

## Playable fullscreen: hide editor sidebar so 320×200 canvas scales up (nearest).
## On web, also toggle the browser Fullscreen API on the Godot canvas.
func _set_play_fullscreen(on: bool, touch_js: bool = true) -> void:
	_play_fullscreen = on
	if right_panel:
		right_panel.visible = not on
	if fullscreen_btn:
		fullscreen_btn.text = "[Exit FS]" if on else "[Fullscreen]"
	if title_label:
		if on:
			title_label.text = "b4-gd Giraffe — PLAY · Esc/F exit fullscreen · F5 run buffer"
		else:
			title_label.text = "b4-gd Giraffe — arrows/WASD · F fullscreen · F5 run buffer"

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
