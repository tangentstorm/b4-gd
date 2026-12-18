extends RefCounted
class_name B4DrawTools

## Draw tools for the sprite and map editors (b4-gd #11).
##
## Same rules as the Memory Browser (b4/web/src/b4-grid-editor.ts):
## - pencil: paints the cell under the mouse, also while the mouse drags.
## - box: a filled rectangle from the press cell to the release cell.
## - line: a Bresenham line from the press cell to the release cell.
## - circle: a filled circle. The center is the press cell, the radius is
##   the rounded distance to the release cell.
## - fill: a 4-way flood fill from the pressed cell.
## The editors show the shape while the mouse drags, and write it on release.

const PENCIL := "pencil"
const BOX := "box"
const LINE := "line"
const CIRCLE := "circle"
const FILL := "fill"

## The tools in the order of the tool row.
const TOOLS: PackedStringArray = [PENCIL, BOX, LINE, CIRCLE, FILL]
## The labels of the tool row (same order as TOOLS).
const LABELS: PackedStringArray = ["Pen", "Box", "Line", "Circle", "Fill"]

const BUTTON_W := 46
const BUTTON_H := 18
const BUTTON_GAP := 2


## True for a tool that writes on release (a drag from a start cell to an end cell).
static func is_shape(tool: String) -> bool:
	return tool == BOX or tool == LINE or tool == CIRCLE


## Cells of the shape `tool` from (x0, y0) to (x1, y1). Cells can be outside
## the grid: the caller drops them. Unknown tool: no cells.
static func shape_points(tool: String, x0: int, y0: int, x1: int, y1: int) -> Array[Vector2i]:
	var pts: Array[Vector2i] = []
	match tool:
		BOX:
			for y in range(mini(y0, y1), maxi(y0, y1) + 1):
				for x in range(mini(x0, x1), maxi(x0, x1) + 1):
					pts.append(Vector2i(x, y))
		LINE:
			var dx := absi(x1 - x0)
			var dy := absi(y1 - y0)
			var sx := 1 if x0 < x1 else -1
			var sy := 1 if y0 < y1 else -1
			var err := dx - dy
			var x := x0
			var y := y0
			while true:
				pts.append(Vector2i(x, y))
				if x == x1 and y == y1:
					break
				var e2 := 2 * err
				if e2 > -dy:
					err -= dy
					x += sx
				if e2 < dx:
					err += dx
					y += sy
		CIRCLE:
			var r := int(round(sqrt(float((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)))))
			for ddy in range(-r, r + 1):
				for ddx in range(-r, r + 1):
					if ddx * ddx + ddy * ddy <= r * r:
						pts.append(Vector2i(x0 + ddx, y0 + ddy))
	return pts


## Cells that a 4-way flood fill from (sx, sy) changes on a w x h grid.
## `get_cell` is called with (x, y) and returns the value of a cell. The fill
## changes each cell that has the value of the start cell and touches it
## through such cells. No cells when the start cell already has `value`, or
## when the start cell is outside the grid.
static func flood_points(get_cell: Callable, w: int, h: int, sx: int, sy: int, value: int) -> Array[Vector2i]:
	var pts: Array[Vector2i] = []
	if sx < 0 or sx >= w or sy < 0 or sy >= h:
		return pts
	var target: int = get_cell.call(sx, sy)
	if target == value:
		return pts
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack: Array[Vector2i] = [Vector2i(sx, sy)]
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if p.x < 0 or p.x >= w or p.y < 0 or p.y >= h:
			continue
		var k := p.y * w + p.x
		if seen[k] != 0:
			continue
		seen[k] = 1
		if int(get_cell.call(p.x, p.y)) != target:
			continue
		pts.append(p)
		stack.append(Vector2i(p.x - 1, p.y))
		stack.append(Vector2i(p.x + 1, p.y))
		stack.append(Vector2i(p.x, p.y - 1))
		stack.append(Vector2i(p.x, p.y + 1))
	return pts


## Width of a tool row.
static func row_width() -> int:
	return TOOLS.size() * (BUTTON_W + BUTTON_GAP) - BUTTON_GAP


## Rectangle of tool button `i` in a tool row whose top left corner is `origin`.
static func button_rect(origin: Vector2, i: int) -> Rect2:
	return Rect2(origin.x + i * (BUTTON_W + BUTTON_GAP), origin.y, BUTTON_W, BUTTON_H)


## Tool of the button at `m` in a tool row at `origin`, or "".
static func tool_at(origin: Vector2, m: Vector2) -> String:
	for i in range(TOOLS.size()):
		if button_rect(origin, i).has_point(m):
			return TOOLS[i]
	return ""


## Draw a tool row on `c` at `origin`. The button of `current` is marked.
static func draw_row(c: CanvasItem, origin: Vector2, current: String) -> void:
	var font := ThemeDB.fallback_font
	for i in range(TOOLS.size()):
		var r := button_rect(origin, i)
		var on := TOOLS[i] == current
		c.draw_rect(r, Color(0.2, 0.2, 0.33) if on else Color(0.13, 0.13, 0.13), true)
		c.draw_rect(r, Color(0.35, 0.55, 1.0) if on else Color(0.33, 0.33, 0.33), false, 1.0)
		c.draw_string(font, Vector2(r.position.x + 4, r.end.y - 4), LABELS[i],
			HORIZONTAL_ALIGNMENT_LEFT, BUTTON_W - 6, 12, Color.WHITE if on else Color(0.8, 0.8, 0.8))
