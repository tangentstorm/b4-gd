extends SceneTree
## Headless test for the draw tools and the code highlighting (b4-gd #11).
##
## Run (once per fresh checkout: godot --headless --path . --import):
##   godot --headless --path . --script res://tools/test_editor_tools.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL".
## Exit code 0 on PASS. No network, no files.

const MainScene := preload("res://scenes/Main.tscn")

var _checks := 0
var _fail := 0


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


func _run() -> void:
	_test_shapes()
	_test_flood()
	await _test_sprite_editor()
	await _test_map_editor()
	_test_highlight_rules()
	await _test_highlight_in_main()
	print("checks: %d  failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)


# --- helpers -------------------------------------------------------------

func _press(c: Control, pos: Vector2, pressed: bool = true, button: int = MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = pos
	if pressed and button == MOUSE_BUTTON_LEFT:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	c._gui_input(ev)


func _move(c: Control, pos: Vector2, held: bool = true) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	c._gui_input(ev)


## Press at `a`, drag to `b`, release at `b`.
func _drag(c: Control, a: Vector2, b: Vector2) -> void:
	_press(c, a)
	_move(c, (a + b) / 2)
	_move(c, b)
	_press(c, b, false)


func _set_of(pts: Array) -> Dictionary:
	var d := {}
	for p in pts:
		d[p] = true
	return d


func _cells_of(pts: Array) -> String:
	var a := []
	for p in pts:
		a.append("(%d,%d)" % [p.x, p.y])
	return " ".join(a)


# --- pure shape rules ----------------------------------------------------

func _test_shapes() -> void:
	var T := B4DrawTools
	# box: filled, the same for each corner order
	var box := T.shape_points(T.BOX, 1, 2, 3, 5)
	_check(box.size() == 3 * 4, "box: filled rectangle (%d cells)" % box.size())
	_check(_set_of(box) == _set_of(T.shape_points(T.BOX, 3, 5, 1, 2)), "box: same cells for each drag direction")
	_check(box.has(Vector2i(1, 2)) and box.has(Vector2i(3, 5)) and box.has(Vector2i(2, 3)), "box: corners and inside are in it")
	_check(T.shape_points(T.BOX, 4, 4, 4, 4) == [Vector2i(4, 4)], "box: one cell when press = release")

	# line: Bresenham, both ends, one cell per step of the long axis
	var ln := T.shape_points(T.LINE, 0, 0, 5, 2)
	_check(ln[0] == Vector2i(0, 0) and ln[-1] == Vector2i(5, 2), "line: starts at the press cell and ends at the release cell")
	_check(ln.size() == 6, "line: one cell per x step (%s)" % _cells_of(ln))
	var connected := true
	for i in range(1, ln.size()):
		var d: Vector2i = ln[i] - ln[i - 1]
		if absi(d.x) > 1 or absi(d.y) > 1 or d == Vector2i.ZERO:
			connected = false
	_check(connected, "line: each cell touches the cell before it")
	var diag := T.shape_points(T.LINE, 3, 3, 0, 0)
	_check(diag == [Vector2i(3, 3), Vector2i(2, 2), Vector2i(1, 1), Vector2i(0, 0)], "line: diagonal, also from the right to the left")
	_check(T.shape_points(T.LINE, 7, 1, 7, 4).size() == 4, "line: vertical")
	_check(T.shape_points(T.LINE, 2, 2, 2, 2) == [Vector2i(2, 2)], "line: one cell when press = release")

	# circle: filled, center = press cell, radius = rounded distance
	_check(T.shape_points(T.CIRCLE, 5, 5, 5, 5) == [Vector2i(5, 5)], "circle: radius 0 is the center cell")
	var c1 := _set_of(T.shape_points(T.CIRCLE, 5, 5, 6, 5))
	_check(c1 == _set_of([Vector2i(5, 5), Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4), Vector2i(5, 6)]), "circle: radius 1 is a plus of 5 cells")
	var c5 := T.shape_points(T.CIRCLE, 8, 8, 11, 12) # distance 5
	var r5_ok := true
	for p in c5:
		if (p.x - 8) * (p.x - 8) + (p.y - 8) * (p.y - 8) > 25:
			r5_ok = false
	_check(r5_ok and c5.has(Vector2i(13, 8)) and c5.has(Vector2i(8, 3)) and not c5.has(Vector2i(13, 9)) and c5.size() == 81,
		"circle: radius from (3,4) is 5, all cells with dx*dx+dy*dy <= 25 (%d cells)" % c5.size())
	_check(T.shape_points(T.CIRCLE, 8, 8, 9, 9).size() == 5, "circle: radius sqrt(2) rounds to 1")

	_check(T.shape_points(T.PENCIL, 0, 0, 3, 3).is_empty() and T.shape_points(T.FILL, 0, 0, 3, 3).is_empty(),
		"pencil and fill are not shapes")
	_check(T.is_shape(T.BOX) and T.is_shape(T.LINE) and T.is_shape(T.CIRCLE) and not T.is_shape(T.PENCIL) and not T.is_shape(T.FILL),
		"is_shape: box, line, circle")


func _test_flood() -> void:
	var T := B4DrawTools
	# 5x4 grid. A wall of 1 in column 2 splits it. (0,0) region is columns 0-1.
	var g := [
		[0, 0, 1, 0, 0],
		[0, 0, 1, 0, 0],
		[0, 0, 1, 0, 0],
		[0, 0, 0, 0, 0],
	]
	var get_c := func(x: int, y: int) -> int: return g[y][x]
	var all := T.flood_points(get_c, 5, 4, 0, 0, 7)
	_check(all.size() == 17, "fill: fills each connected cell of the start value (%d of 17)" % all.size())
	_check(not all.has(Vector2i(2, 0)), "fill: does not change a cell of another value")
	g[3][2] = 1
	var left := T.flood_points(get_c, 5, 4, 0, 0, 7)
	_check(left.size() == 8 and not left.has(Vector2i(3, 0)), "fill: stops at a wall (%d cells, left side only)" % left.size())
	g[0][1] = 1
	g[1][0] = 1
	g[1][1] = 0 # the diagonal neighbour has the start value
	var corner := T.flood_points(get_c, 5, 4, 0, 0, 7)
	_check(corner == [Vector2i(0, 0)], "fill: 4-way only, no diagonal step (%s)" % _cells_of(corner))
	_check(T.flood_points(get_c, 5, 4, 2, 0, 1).is_empty(), "fill: nothing when the start cell has the fill value")
	_check(T.flood_points(get_c, 5, 4, 5, 0, 7).is_empty() and T.flood_points(get_c, 5, 4, -1, 0, 7).is_empty(),
		"fill: nothing when the start cell is outside the grid")


# --- sprite editor -------------------------------------------------------

func _new_sprite_editor() -> SpriteEditor:
	var ed := SpriteEditor.new()
	ed.size = Vector2(400, 700)
	root.add_child(ed)
	ed.size = Vector2(400, 700)
	ed.setup(B4SpriteStore.new(), B4Palette.new())
	ed.select_sprite(5)
	ed.current_color = 9
	return ed


## Center of pixel (x, y) of the big editor.
func _px(ed: SpriteEditor, x: int, y: int) -> Vector2:
	return ed.editor_rect().position + (Vector2(x, y) + Vector2(0.5, 0.5)) * ed.zoom


func _count_color(ed: SpriteEditor, ci: int) -> int:
	var n := 0
	for y in range(16):
		for x in range(16):
			if ed.sprites.get_pixel(ed.current_sprite, x, y) == ci:
				n += 1
	return n


func _clear_sprite(ed: SpriteEditor) -> void:
	for y in range(16):
		for x in range(16):
			ed.sprites.set_pixel(ed.current_sprite, x, y, 0)


func _tool_button(ed: Control, t: String) -> Vector2:
	return B4DrawTools.button_rect(ed.tool_row_origin(), B4DrawTools.TOOLS.find(t)).get_center()


func _test_sprite_editor() -> void:
	var ed := _new_sprite_editor()
	await _frames(2)
	var T := B4DrawTools
	_check(ed.tool == T.PENCIL, "sprites: pencil is the first tool")

	# the tool row is in the drawn content, below the editor, and each button works
	var row := Rect2(ed.tool_row_origin(), Vector2(T.row_width(), T.BUTTON_H))
	_check(not row.intersects(ed.editor_rect()) and row.position.y >= ed.editor_rect().end.y,
		"sprites: tool row is below the pixel editor")
	_check(Rect2(Vector2.ZERO, ed.content_size()).encloses(row), "sprites: content_size includes the tool row")
	var picked := 0
	for t in T.TOOLS:
		_press(ed, _tool_button(ed, t))
		_press(ed, _tool_button(ed, t), false)
		if ed.tool == t:
			picked += 1
	_check(picked == T.TOOLS.size(), "sprites: a click on each tool button selects it (%d of %d)" % [picked, T.TOOLS.size()])
	_check(_count_color(ed, 9) == 0, "sprites: a click on a tool button paints nothing")

	# pencil: a drag paints each pixel under the mouse
	ed.set_tool(T.PENCIL)
	_press(ed, _px(ed, 1, 1))
	_move(ed, _px(ed, 2, 1))
	_move(ed, _px(ed, 3, 1))
	_press(ed, _px(ed, 3, 1), false)
	_move(ed, _px(ed, 9, 9), false)
	_check(_count_color(ed, 9) == 3 and ed.sprites.get_pixel(5, 3, 1) == 9, "sprites: pencil drag paints the pixels it passes")
	_check(ed.sprites.get_pixel(5, 9, 9) == 0, "sprites: no paint after release")
	_clear_sprite(ed)

	# box: nothing before release, a filled box on release
	ed.set_tool(T.BOX)
	_press(ed, _px(ed, 2, 3))
	_move(ed, _px(ed, 5, 6))
	_check(_count_color(ed, 9) == 0 and ed.drawing, "sprites: box shows a preview only while the mouse drags")
	_press(ed, _px(ed, 5, 6), false)
	_check(_count_color(ed, 9) == 16 and ed.sprites.get_pixel(5, 2, 3) == 9 and ed.sprites.get_pixel(5, 5, 6) == 9,
		"sprites: box on release paints the filled 4x4 box (%d)" % _count_color(ed, 9))
	_check(not ed.drawing, "sprites: release ends the drag")
	_clear_sprite(ed)

	# line
	ed.set_tool(T.LINE)
	_drag(ed, _px(ed, 0, 0), _px(ed, 15, 15))
	var diag := 0
	for i in range(16):
		if ed.sprites.get_pixel(5, i, i) == 9:
			diag += 1
	_check(diag == 16 and _count_color(ed, 9) == 16, "sprites: line paints the diagonal")
	_clear_sprite(ed)

	# a drag that ends outside the editor clamps to the edge
	_drag(ed, _px(ed, 0, 4), _px(ed, 40, 4))
	_check(_count_color(ed, 9) == 16 and ed.sprites.get_pixel(5, 15, 4) == 9, "sprites: a drag past the edge clamps to the last pixel")
	_clear_sprite(ed)

	# circle: cells outside the sprite are dropped
	ed.set_tool(T.CIRCLE)
	_drag(ed, _px(ed, 8, 8), _px(ed, 9, 8))
	_check(_count_color(ed, 9) == 5, "sprites: circle radius 1 paints 5 pixels")
	_clear_sprite(ed)
	_drag(ed, _px(ed, 0, 0), _px(ed, 2, 0))
	_check(_count_color(ed, 9) == 6, "sprites: circle at the corner keeps only the pixels in the sprite (%d)" % _count_color(ed, 9))
	_clear_sprite(ed)

	# fill: flood on press, stops at another color
	for y in range(16):
		ed.sprites.set_pixel(5, 7, y, 3)
	ed.set_tool(T.FILL)
	var changes := [0]
	ed.sprite_changed.connect(func(): changes[0] += 1)
	_press(ed, _px(ed, 0, 0))
	_press(ed, _px(ed, 0, 0), false)
	_check(_count_color(ed, 9) == 7 * 16 and ed.sprites.get_pixel(5, 8, 0) == 0 and ed.sprites.get_pixel(5, 7, 0) == 3,
		"sprites: fill paints the left side and stops at the wall (%d)" % _count_color(ed, 9))
	_check(changes[0] == 1, "sprites: a fill sends sprite_changed once")
	_check(not ed.drawing, "sprites: fill does not start a drag")
	# a click in the sheet still picks a sprite with each tool
	_press(ed, ed.sheet_rect(4).get_center())
	_check(ed.current_sprite == 4 and _count_color(ed, 9) == 0, "sprites: the sheet still picks a sprite with the fill tool")
	ed.set_tool("spray")
	_check(ed.tool == T.FILL, "sprites: an unknown tool is ignored")
	ed.queue_free()


# --- map editor ----------------------------------------------------------

func _cell(ed: MapEditor, x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2(0.5, 0.5)) * ed.cell


func _count_brush(ed: MapEditor, si: int) -> int:
	var n := 0
	for y in range(B4MapStore.MAP_H):
		for x in range(B4MapStore.MAP_W):
			if ed.map_store.get_cell(x, y) == si:
				n += 1
	return n


func _clear_map(ed: MapEditor) -> void:
	for y in range(B4MapStore.MAP_H):
		for x in range(B4MapStore.MAP_W):
			ed.map_store.set_cell(x, y, 0)


func _test_map_editor() -> void:
	var ed := MapEditor.new()
	root.add_child(ed)
	ed.size = Vector2(400, 300)
	ed.setup(B4MapStore.new(), B4SpriteStore.new(), B4Palette.new())
	ed.set_brush(16)
	await _frames(2)
	var T := B4DrawTools
	_check(ed.tool == T.PENCIL, "map: pencil is the first tool")
	var row := Rect2(ed.tool_row_origin(), Vector2(T.row_width(), T.BUTTON_H))
	_check(row.position.y >= ed.view_h * ed.cell, "map: tool row is below the map view")
	_check(Rect2(Vector2.ZERO, ed.content_size()).encloses(row), "map: content_size includes the tool row")
	var picked := 0
	for t in T.TOOLS:
		_press(ed, _tool_button(ed, t))
		if ed.tool == t:
			picked += 1
	_check(picked == T.TOOLS.size(), "map: a click on each tool button selects it")
	_check(_count_brush(ed, 16) == 0, "map: a click on a tool button puts nothing")

	ed.set_tool(T.PENCIL)
	_press(ed, _cell(ed, 1, 1))
	_move(ed, _cell(ed, 1, 2))
	_press(ed, _cell(ed, 1, 2), false)
	_check(_count_brush(ed, 16) == 2, "map: pencil drag puts the brush in each cell it passes")
	_press(ed, _cell(ed, 1, 1), true, MOUSE_BUTTON_RIGHT)
	_check(ed.map_store.get_cell(1, 1) == 0 and _count_brush(ed, 16) == 1, "map: right click clears the cell")
	_clear_map(ed)

	ed.set_tool(T.BOX)
	_press(ed, _cell(ed, 2, 2))
	_move(ed, _cell(ed, 4, 3))
	_check(_count_brush(ed, 16) == 0, "map: box puts nothing before release")
	_press(ed, _cell(ed, 4, 3), false)
	_check(_count_brush(ed, 16) == 6, "map: box on release puts the brush in the 3x2 box")
	_clear_map(ed)

	ed.set_tool(T.LINE)
	_drag(ed, _cell(ed, 0, 5), _cell(ed, 9, 5))
	_check(_count_brush(ed, 16) == 10 and ed.map_store.get_cell(9, 5) == 16, "map: line puts the brush in a row of 10 cells")
	_clear_map(ed)
	# a drag past the view clamps to the last cell of the view
	_drag(ed, _cell(ed, 0, 0), _cell(ed, 100, 0))
	_check(_count_brush(ed, 16) == ed.view_w and ed.map_store.get_cell(ed.view_w, 0) == 0,
		"map: a drag past the view stops at the last cell of the view")
	_clear_map(ed)

	ed.set_tool(T.CIRCLE)
	_drag(ed, _cell(ed, 5, 5), _cell(ed, 5, 7))
	_check(_count_brush(ed, 16) == 13, "map: circle radius 2 puts 13 cells (%d)" % _count_brush(ed, 16))
	_clear_map(ed)

	# fill: only the cells of the view
	ed.set_tool(T.FILL)
	_press(ed, _cell(ed, 0, 0))
	_check(_count_brush(ed, 16) == ed.view_w * ed.view_h, "map: fill of an empty map fills the view (%d)" % _count_brush(ed, 16))
	_check(ed.map_store.get_cell(ed.view_w, 0) == 0 and ed.map_store.get_cell(0, ed.view_h) == 0,
		"map: fill does not change cells outside the view")
	_clear_map(ed)
	for y in range(ed.view_h):
		ed.map_store.set_cell(3, y, 2)
	_press(ed, _cell(ed, 0, 0))
	_check(_count_brush(ed, 16) == 3 * ed.view_h, "map: fill stops at another sprite")
	# a press below the view (not on a button) puts nothing
	_clear_map(ed)
	ed.set_tool(T.PENCIL)
	_press(ed, Vector2(ed.view_w * ed.cell + 30, 5))
	_press(ed, Vector2(5, ed.content_size().y - 2))
	_check(_count_brush(ed, 16) == 0, "map: a press outside the view puts nothing")
	ed.queue_free()


# --- highlighting --------------------------------------------------------

func _kinds(line: String) -> Array:
	var out := []
	for s in B4Highlighter.classify_line(line):
		out.append([line.substr(s[0], s[1] - s[0]), s[2]])
	return out


func _test_highlight_rules() -> void:
	var H := B4Highlighter
	var cases := {
		"ad": H.OPCODE, "gm": H.OPCODE, "c0": H.OPCODE, "ls": H.OPCODE, "..": H.OPCODE, "li": H.OPCODE,
		":I": H.LABEL, ":draw-map": H.LABEL, ";": H.LABEL,
		".i": H.MACRO, ".t": H.MACRO, ".e": H.MACRO,
		"@A": H.REGISTER, "!B": H.REGISTER, "+C": H.REGISTER, "^I": H.REGISTER, "`E": H.REGISTER,
		"$200": H.NUMBER, "$-C0": H.NUMBER, "0D": H.NUMBER, "50": H.NUMBER, "-4": H.NUMBER,
		"'g": H.CHAR, "'M": H.CHAR,
		"abs": "", "bL?": "", "to-int": "", "draw-map": "", "add": "", "$zz": "", "@a": "", "AD": H.NUMBER,
	}
	var bad := []
	for tok in cases:
		if H.token_kind(tok) != cases[tok]:
			bad.append("%s=%s" % [tok, H.token_kind(tok)])
	_check(bad.is_empty(), "highlight: each token has its kind %s" % str(bad))

	var k := _kinds(":  li $1000 @B lt .i ^I .t    # respawn on fall")
	_check(k == [[":", H.LABEL], ["li", H.OPCODE], ["$1000", H.NUMBER], ["@B", H.REGISTER], ["lt", H.OPCODE],
		[".i", H.MACRO], ["^I", H.REGISTER], [".t", H.MACRO], ["# respawn on fall", H.COMMENT]],
		"highlight: a giraffe line %s" % str(k))
	_check(_kinds("lb 'g#x ad") == [["lb", H.OPCODE], ["'g", H.CHAR], ["#x ad", H.COMMENT]],
		"highlight: '#' inside a word starts the comment, as in B4Asm")
	_check(_kinds("") == [] and _kinds("   ") == [], "highlight: empty line has no spans")
	_check(_kinds("abs to-int") == [], "highlight: calls of words have no span")

	# Each token of the giraffe code is a known kind or a word that the code defines.
	var code: String = load("res://game/Cart.gd").load_file("res://carts/giraffe.b4").code_text
	var defined := {}
	for line in code.split("\n"):
		for s in H.classify_line(line):
			if s[2] == H.LABEL:
				defined[line.substr(s[0] + 1, s[1] - s[0] - 1)] = true
	var unknown := []
	for line in code.split("\n"):
		var c: String = line.split("#")[0]
		for tok in c.split(" ", false):
			if tok.strip_edges().is_empty():
				continue
			if H.token_kind(tok) == "" and not defined.has(tok):
				unknown.append(tok)
	_check(unknown.is_empty(), "highlight: each giraffe token is highlighted or is a defined word %s" % str(unknown))


func _test_highlight_in_main() -> void:
	var main: Control = MainScene.instantiate()
	main.auto_proof = false # no proof PNG, no quit
	root.add_child(main)
	await _frames(3)
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var hl := code_edit.syntax_highlighter
	_check(hl is B4Highlighter, "main: the code editor uses B4Highlighter")
	code_edit.text = "lb 'g gm # hi"
	await _frames(1)
	var d: Dictionary = hl.get_line_syntax_highlighting(0)
	var plain: Color = code_edit.get_theme_color("font_color")
	_check(d.has(0) and d[0]["color"] == B4Highlighter.COLORS[B4Highlighter.OPCODE], "main: column 0 (lb) has the opcode color")
	_check(d.has(3) and d[3]["color"] == B4Highlighter.COLORS[B4Highlighter.CHAR], "main: column 3 ('g) has the char color")
	_check(d.has(2) and d[2]["color"] == plain, "main: the space after a token has the plain color")
	_check(d.has(9) and d[9]["color"] == B4Highlighter.COLORS[B4Highlighter.COMMENT], "main: the comment has the comment color")
	main.queue_free()
	await _frames(2)
