extends RefCounted
class_name B4Gm

## gm opcode @ 0xA0 + 30fps U/R loop. Host graphics via B4Canvas.

signal animating_changed(animating: bool)
signal frame_advanced(tick: int)

var vm: B4VM
var canvas: B4Canvas
var palette: B4Palette
var sprites: B4SpriteStore
var map_store: B4MapStore

var mouse_x: int = 0
var mouse_y: int = 0
var mouse_buttons: int = 0
var mouse_wheel: int = 0
var key_bits: int = 0 # L=1 R=2 U=4 D=8

var frame_count: int = 0
var animating: bool = false
var _accum: float = 0.0
const FRAME_SEC := 1.0 / 30.0

var reg_keys := "Q"
var reg_tick := "T"
var reg_mouse := "W"
var reg_update := "U"
var reg_render := "R"

func setup(p_vm: B4VM, p_canvas: B4Canvas, p_pal: B4Palette, p_spr: B4SpriteStore, p_map: B4MapStore) -> void:
	vm = p_vm
	canvas = p_canvas
	palette = p_pal
	sprites = p_spr
	map_store = p_map
	vm.add_op(B4VM.OP_GM, "gm", _gm)

func _gm() -> void:
	var cmd := vm.dpop_char()
	match cmd:
		"v":
			canvas.invert()
		"f":
			canvas.set_fill(vm.dpop())
		"b":
			var h = vm.dpop(); var w = vm.dpop(); var y = vm.dpop(); var x = vm.dpop()
			canvas.draw_box(palette, x, y, w, h)
		"X":
			canvas.clear(palette)
		"c":
			var r = vm.dpop(); var cy = vm.dpop(); var cx = vm.dpop()
			canvas.draw_circle(palette, cx, cy, r)
		"m":
			vm.dput(mouse_x); vm.dput(mouse_y)
		"p":
			start()
		"P":
			stop()
		"s":
			var y = vm.dpop(); var x = vm.dpop(); var si = vm.dpop()
			canvas.draw_sprite(sprites.get_sprite_data(si), palette, x, y, false)
		"F":
			var fy = vm.dpop(); var fx = vm.dpop(); var fsi = vm.dpop()
			canvas.draw_sprite(sprites.get_sprite_data(fsi), palette, fx, fy, true)
		"g":
			var gy = vm.dpop(); var gx = vm.dpop()
			vm.dput(map_store.get_cell(gx, gy))
		"M":
			var h = vm.dpop(); var w = vm.dpop()
			var sy = vm.dpop(); var sx = vm.dpop()
			var my = vm.dpop(); var mx = vm.dpop()
			canvas.draw_map_region(map_store, sprites, palette, mx, my, sx, sy, w, h)
		_:
			push_warning("gm: unknown cmd '%s'" % cmd)

func start() -> void:
	if not animating:
		animating = true
		frame_count = 0
		_accum = 0.0
		animating_changed.emit(true)

func stop() -> void:
	if animating:
		animating = false
		animating_changed.emit(false)

func set_key_bits(bits: int) -> void:
	key_bits = bits

func tick_delta(delta: float) -> void:
	if not animating:
		return
	_accum += delta
	while _accum >= FRAME_SEC:
		_accum -= FRAME_SEC
		_do_frame()

## Mouse state from the host: canvas pixel and the mask of the held buttons
## (bit 0 left, bit 1 right, bit 2 middle).
func set_mouse(x: int, y: int, buttons: int) -> void:
	mouse_x = x
	mouse_y = y
	mouse_buttons = buttons & 0x3F

## Wheel steps since the last frame (+1 up, -1 down). Register W holds the sum
## as a 6-bit two's complement field, so the sum stays in -32..31.
func add_wheel(steps: int) -> void:
	mouse_wheel = clampi(mouse_wheel + steps, -32, 31)

func force_frames(n: int) -> void:
	## Headless: run n frames regardless of animating flag.
	for i in range(n):
		_do_frame()

func _do_frame() -> void:
	vm._sr(reg_tick, frame_count)
	var mx := mouse_x & 0x3FF
	var my := (mouse_y & 0x3FF) << 10
	var mw := (mouse_wheel & 0x3F) << 20
	var mb := (mouse_buttons & 0x3F) << 26
	vm._sr(reg_mouse, mx | my | mw | mb)
	mouse_wheel = 0
	vm._sr(reg_keys, key_bits)
	var addr_u := vm._gr(reg_update)
	var addr_r := vm._gr(reg_render)
	if addr_u:
		vm.imrun(addr_u)
	if addr_r:
		vm.imrun(addr_r)
	frame_advanced.emit(frame_count)
	frame_count += 1
