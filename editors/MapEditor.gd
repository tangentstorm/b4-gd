extends Control
class_name MapEditor

## Map view + editor with the draw tools of B4DrawTools (pen, box, line,
## circle, fill). The tools put the brush sprite in the cells. Fill works on
## the cells of the view only (the part of the map that the user sees).

signal map_changed

var map_store: B4MapStore
var sprites: B4SpriteStore
var palette: B4Palette
## Sprite that a left click puts in a cell. Main sets it from the sprite
## that is selected in the Sprites tab.
var brush: int = 2
var cell: int = 8
var view_w: int = 20
var view_h: int = 12
const LINE_H := 18
const TOOL_GAP := 4 # between the map view and the tool row
## Current draw tool, one of B4DrawTools.TOOLS.
var tool: String = B4DrawTools.PENCIL
## A drag of the left button started in the map view and is not done.
var drawing := false
var drag_start := Vector2i.ZERO
var drag_end := Vector2i.ZERO

func setup(p_map: B4MapStore, p_spr: B4SpriteStore, p_pal: B4Palette) -> void:
	map_store = p_map
	sprites = p_spr
	palette = p_pal
	queue_redraw()

## Top left corner of the tool row (below the map view).
func tool_row_origin() -> Vector2:
	return Vector2(0, view_h * cell + TOOL_GAP)

## Size of all that _draw() paints.
func content_size() -> Vector2:
	return Vector2(maxi(view_w * cell, B4DrawTools.row_width()),
		tool_row_origin().y + B4DrawTools.BUTTON_H + 2 * LINE_H + 4)

## Select draw tool `t` (one of B4DrawTools.TOOLS). Other values are ignored.
func set_tool(t: String) -> void:
	if not B4DrawTools.TOOLS.has(t):
		return
	tool = t
	drawing = false
	queue_redraw()

## Map cell at the local position `m`, clamped to the view.
func cell_at(m: Vector2) -> Vector2i:
	return Vector2i(clampi(int(floor(m.x / cell)), 0, view_w - 1),
		clampi(int(floor(m.y / cell)), 0, view_h - 1))

## True when the local position `m` is in the map view.
func in_view(m: Vector2) -> bool:
	return Rect2(0, 0, view_w * cell, view_h * cell).has_point(m)

## Put sprite `si` in the cells `pts`. Cells outside the view are dropped.
func _put_cells(pts: Array[Vector2i], si: int) -> void:
	for p in pts:
		if p.x >= 0 and p.x < view_w and p.y >= 0 and p.y < view_h:
			map_store.set_cell(p.x, p.y, si)
	map_changed.emit()
	queue_redraw()

func set_brush(si: int) -> void:
	brush = clampi(si, 0, B4SpriteStore.SPRITE_COUNT - 1)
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
	# Shape preview while the mouse drags
	if drawing and B4DrawTools.is_shape(tool):
		for p in B4DrawTools.shape_points(tool, drag_start.x, drag_start.y, drag_end.x, drag_end.y):
			if p.x >= 0 and p.x < view_w and p.y >= 0 and p.y < view_h:
				draw_rect(Rect2(p.x * cell, p.y * cell, cell, cell), Color(1, 1, 1, 0.3), true)
	var tro := tool_row_origin()
	B4DrawTools.draw_row(self, tro, tool)
	var ty0 := tro.y + B4DrawTools.BUTTON_H
	draw_string(ThemeDB.fallback_font, Vector2(4, ty0 + 16), "brush sprite=%d  tool %s  right: clear" % [brush, tool], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(ThemeDB.fallback_font, Vector2(4, ty0 + 16 + LINE_H), "brush = sprite picked in Sprites tab", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

func _gui_input(event: InputEvent) -> void:
	if map_store == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var m: Vector2 = event.position
		if not event.pressed:
			if drawing:
				drawing = false
				if B4DrawTools.is_shape(tool):
					var e := cell_at(m)
					_put_cells(B4DrawTools.shape_points(tool, drag_start.x, drag_start.y, e.x, e.y), brush)
				queue_redraw()
			return
		var picked_tool := B4DrawTools.tool_at(tool_row_origin(), m)
		if not picked_tool.is_empty():
			set_tool(picked_tool)
			return
		if not in_view(m):
			return
		var c := cell_at(m)
		match tool:
			B4DrawTools.PENCIL:
				drawing = true
				_put_cells([c], brush)
			B4DrawTools.FILL:
				_put_cells(B4DrawTools.flood_points(
					func(x: int, y: int) -> int: return map_store.get_cell(x, y),
					view_w, view_h, c.x, c.y, brush), brush)
			_:
				drawing = true
				drag_start = c
				drag_end = c
				queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if in_view(event.position):
			_put_cells([cell_at(event.position)], 0)
	elif event is InputEventMouseMotion and drawing:
		if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			drawing = false
			queue_redraw()
			return
		var c2 := cell_at(event.position)
		if tool == B4DrawTools.PENCIL:
			_put_cells([c2], brush)
		else:
			drag_end = c2
			queue_redraw()
