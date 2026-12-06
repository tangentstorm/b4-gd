extends Control
class_name SpriteEditor

## Simple sprite sheet view + pencil editor.

signal sprite_changed

var sprites: B4SpriteStore
var palette: B4Palette
var current_sprite: int = 1
var current_color: int = 8
var zoom: int = 10
var sheet_zoom: int = 2

func setup(p_sprites: B4SpriteStore, p_pal: B4Palette) -> void:
	sprites = p_sprites
	palette = p_pal
	queue_redraw()

func _draw() -> void:
	if sprites == null or palette == null:
		return
	# Sheet preview: first 16 sprites in a row
	var ox := 4
	var oy := 4
	for i in range(16):
		_draw_sprite_preview(i, ox + i * (16 * sheet_zoom + 2), oy, sheet_zoom)
		if i == current_sprite:
			draw_rect(Rect2(ox + i * (16 * sheet_zoom + 2) - 1, oy - 1, 16 * sheet_zoom + 2, 16 * sheet_zoom + 2), Color.WHITE, false, 1.0)
	# Big editor
	var ex := 4
	var ey := oy + 16 * sheet_zoom + 12
	for y in range(16):
		for x in range(16):
			var ci := sprites.get_pixel(current_sprite, x, y)
			var col := palette.godot_color(ci) if ci != 0 else Color(0.15, 0.15, 0.15)
			draw_rect(Rect2(ex + x * zoom, ey + y * zoom, zoom, zoom), col, true)
	draw_rect(Rect2(ex, ey, 16 * zoom, 16 * zoom), Color(0.5, 0.5, 0.5), false, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(ex, ey + 16 * zoom + 16), "sprite %d  color %d (click pencil)" % [current_sprite, current_color], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

func _draw_sprite_preview(si: int, px: int, py: int, z: int) -> void:
	for y in range(16):
		for x in range(16):
			var ci := sprites.get_pixel(si, x, y)
			if ci == 0:
				draw_rect(Rect2(px + x * z, py + y * z, z, z), Color(0.1, 0.1, 0.1), true)
			else:
				draw_rect(Rect2(px + x * z, py + y * z, z, z), palette.godot_color(ci), true)

func _gui_input(event: InputEvent) -> void:
	if sprites == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m: Vector2 = event.position
		var ox := 4
		var oy := 4
		# sheet pick
		if m.y >= oy and m.y < oy + 16 * sheet_zoom:
			var i := int((m.x - ox) / (16 * sheet_zoom + 2))
			if i >= 0 and i < 16:
				current_sprite = i
				queue_redraw()
				return
		var ex := 4
		var ey := oy + 16 * sheet_zoom + 12
		var lx := int((m.x - ex) / zoom)
		var ly := int((m.y - ey) / zoom)
		if lx >= 0 and lx < 16 and ly >= 0 and ly < 16:
			sprites.set_pixel(current_sprite, lx, ly, current_color)
			sprite_changed.emit()
			queue_redraw()
