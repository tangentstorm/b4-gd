extends RefCounted
class_name B4Canvas

## Host-side 320×200 pixel canvas (not VM VRAM). Matches web b4-canvas.

const W := 320
const H := 200

var image: Image
var fill_color: int = 0 # palette index OR packed AARRGGBB when |_fill_packed|
var _fill_packed: bool = false
var dirty: bool = true

func _init() -> void:
	image = Image.create(W, H, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 1))

func set_fill(color: int) -> void:
	# Palette index (0..255) or packed AARRGGBB (web gm contract).
	if color < 0 or color > 255:
		fill_color = color
		_fill_packed = true
	else:
		fill_color = color & 0xFF
		_fill_packed = false

func _fill_godot_color(palette: B4Palette) -> Color:
	if _fill_packed:
		var c: int = fill_color
		# interpret as unsigned 32-bit AARRGGBB
		if c < 0:
			c += 0x100000000
		var a := ((c >> 24) & 0xFF) / 255.0
		var r := ((c >> 16) & 0xFF) / 255.0
		var g := ((c >> 8) & 0xFF) / 255.0
		var b := (c & 0xFF) / 255.0
		return Color(r, g, b, a)
	return palette.godot_color(fill_color)

func clear(palette: B4Palette) -> void:
	image.fill(_fill_godot_color(palette))
	dirty = true

func draw_box(palette: B4Palette, x: int, y: int, w: int, h: int) -> void:
	var col := _fill_godot_color(palette)
	for py in range(maxi(0, y), mini(H, y + h)):
		for px in range(maxi(0, x), mini(W, x + w)):
			image.set_pixel(px, py, col)
	dirty = true

func draw_circle(palette: B4Palette, cx: int, cy: int, r: int) -> void:
	var col := _fill_godot_color(palette)
	var r2 := r * r
	for py in range(maxi(0, cy - r), mini(H, cy + r + 1)):
		for px in range(maxi(0, cx - r), mini(W, cx + r + 1)):
			var dx := px - cx
			var dy := py - cy
			if dx * dx + dy * dy <= r2:
				image.set_pixel(px, py, col)
	dirty = true

func invert() -> void:
	for py in range(H):
		for px in range(W):
			var c := image.get_pixel(px, py)
			image.set_pixel(px, py, Color(1.0 - c.r, 1.0 - c.g, 1.0 - c.b, 1.0))
	dirty = true

func draw_sprite(pixels: PackedByteArray, palette: B4Palette, x: int, y: int, flip_h: bool = false) -> void:
	var sw := B4SpriteStore.SPRITE_W
	var sh := B4SpriteStore.SPRITE_H
	for py in range(sh):
		for px in range(sw):
			var src_x := (sw - 1 - px) if flip_h else px
			var ci := pixels[py * sw + src_x]
			if ci == 0:
				continue # transparent
			var dx := x + px
			var dy := y + py
			if dx < 0 or dy < 0 or dx >= W or dy >= H:
				continue
			image.set_pixel(dx, dy, palette.godot_color(ci))
	dirty = true

func draw_map_region(
	map_store: B4MapStore,
	sprites: B4SpriteStore,
	palette: B4Palette,
	mx: int, my: int, sx: int, sy: int, w: int, h: int
) -> void:
	var sw := B4SpriteStore.SPRITE_W
	var sh := B4SpriteStore.SPRITE_H
	for ty in range(h):
		for tx in range(w):
			var si := map_store.get_cell(mx + tx, my + ty)
			if si == 0:
				continue
			draw_sprite(sprites.get_sprite_data(si), palette, sx + tx * sw, sy + ty * sh)

func to_texture() -> ImageTexture:
	return ImageTexture.create_from_image(image)

func save_png(path: String) -> Error:
	return image.save_png(path)
