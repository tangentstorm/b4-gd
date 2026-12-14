extends Control
class_name PaletteEditor

signal color_selected(index: int)
signal palette_changed

var palette: B4Palette
var selected: int = 8
var sw: int = 14

func setup(p_pal: B4Palette) -> void:
	palette = p_pal
	queue_redraw()

## Size of all that _draw() paints.
func content_size() -> Vector2:
	return Vector2(16 * sw, 16 * sw + 20)

func _draw() -> void:
	if palette == null:
		return
	# 16x16 swatches
	for i in range(256):
		var x := (i % 16) * sw
		var y := int(i / 16) * sw
		draw_rect(Rect2(x, y, sw - 1, sw - 1), palette.godot_color(i), true)
		if i == selected:
			draw_rect(Rect2(x, y, sw - 1, sw - 1), Color.WHITE, false, 2.0)
	draw_string(ThemeDB.fallback_font, Vector2(4, 16 * sw + 16), "palette[%d]=#%s" % [selected, palette.to_hex_rrggbb(selected)], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

func _gui_input(event: InputEvent) -> void:
	if palette == null:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var m: Vector2 = event.position
		var ix := int(m.x / sw)
		var iy := int(m.y / sw)
		if ix >= 0 and ix < 16 and iy >= 0 and iy < 16:
			selected = iy * 16 + ix
			color_selected.emit(selected)
			queue_redraw()
