extends Control
class_name MapEditor

signal map_changed

var map_store: B4MapStore
var sprites: B4SpriteStore
var palette: B4Palette
var brush: int = 2
var cell: int = 8
var view_w: int = 20
var view_h: int = 12

func setup(p_map: B4MapStore, p_spr: B4SpriteStore, p_pal: B4Palette) -> void:
	map_store = p_map
	sprites = p_spr
	palette = p_pal
	queue_redraw()

func _draw() -> void:
	if map_store == null:
		return
	for ty in range(view_h):
		for tx in range(view_w):
			var si := map_store.get_cell(tx, ty)
			var r := Rect2(tx * cell, ty * cell, cell, cell)
			if si == 0:
				draw_rect(r, Color(0.12, 0.12, 0.18), true)
			else:
				# average-ish: draw first non-zero pixel color
				var col := Color(0.3, 0.3, 0.3)
				for i in range(256):
					var ci := sprites.sprites[si * 256 + i]
					if ci != 0:
						col = palette.godot_color(ci)
						break
				draw_rect(r, col, true)
			draw_rect(r, Color(0.25, 0.25, 0.25), false, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(4, view_h * cell + 16), "map brush sprite=%d (click)" % brush, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

func _gui_input(event: InputEvent) -> void:
	if map_store == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m: Vector2 = event.position
		var tx := int(m.x / cell)
		var ty := int(m.y / cell)
		if tx >= 0 and tx < view_w and ty >= 0 and ty < view_h:
			map_store.set_cell(tx, ty, brush)
			map_changed.emit()
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var m2: Vector2 = event.position
		var tx2 := int(m2.x / cell)
		var ty2 := int(m2.y / cell)
		if tx2 >= 0 and tx2 < view_w and ty2 >= 0 and ty2 < view_h:
			map_store.set_cell(tx2, ty2, 0)
			map_changed.emit()
			queue_redraw()
