extends SceneTree
## Headless proof for the LD28 map-editor cart (b4-gd #6).
##
## Run (once per fresh checkout: godot --headless --path . --import):
##   godot --headless --path . --script res://tools/test_ld28.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL".
## Exit code 0 on PASS. No network, no files written.

const MainScene := preload("res://scenes/Main.tscn")
const CART := "res://carts/ld28.b4"

const GW := 24
const GH := 16
const CW := 10
const ROOM := 0x4000
const TOOL_Y := 170 # tool bar top
const TOOL_W := 20  # tool slot size
const LEFT := 1     # left button mask

var _checks := 0
var _fail := 0

var vm: B4VM
var gm: B4Gm
var canvas: B4Canvas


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


## A new VM + gm with ld28 booted. Returns the assembler error ("" = OK).
func _boot() -> String:
	vm = B4VM.new()
	canvas = B4Canvas.new()
	var pal := B4Palette.new()
	var spr := B4SpriteStore.new()
	var mp := B4MapStore.new()
	gm = B4Gm.new()
	gm.setup(vm, canvas, pal, spr, mp)
	var c := B4Cart.load_file(CART)
	c.replace_assets(spr, mp, pal)
	return c.run_code(vm)


func _tile(i: int) -> int:
	return vm.ram[ROOM + i]


func _set_tile(i: int, t: int) -> void:
	vm.ram[ROOM + i] = t


func _idx(cx: int, cy: int) -> int:
	return cy * GW + cx


## Mouse at the center of grid cell (cx, cy) with `buttons`, then one frame.
func _at_cell(cx: int, cy: int, buttons: int) -> void:
	gm.set_mouse(cx * CW + 5, cy * CW + 5, buttons)
	gm.force_frames(1)


## Click (press frame, release frame) on tool slot t of the tool bar.
func _pick_tool(t: int) -> void:
	gm.set_mouse(t * TOOL_W + 10, TOOL_Y + 10, LEFT)
	gm.force_frames(1)
	gm.set_mouse(t * TOOL_W + 10, TOOL_Y + 10, 0)
	gm.force_frames(1)


func _release() -> void:
	gm.set_mouse(0, 0, 0)
	gm.force_frames(1)


func _hero_cells() -> Array:
	var out := []
	for i in range(GW * GH):
		if _tile(i) == 3:
			out.append(i)
	return out


func _px(x: int, y: int) -> Color:
	return canvas.image.get_pixel(x, y)


func _same(a: Color, hex: int) -> bool:
	return a.to_argb32() == hex


func _cart_rules() -> void:
	# --- rule: the cart assembles, its code is far below the room ----------
	var err := _boot()
	_check(err == "", "ld28 assembles with no error (%s)" % err)
	_check(B4Asm.warnings().is_empty(), "ld28 assembles with no warning (%s)" % str(B4Asm.warnings()))
	_check(vm.here() < ROOM, "code ends at %d, below the room at $4000" % vm.here())
	_check(gm.animating, "'p gm starts the frame loop")
	_check(vm._gr("U") > 0 and vm._gr("R") > 0 and vm._gr("I") > 0, "I, U and R are set")
	_check(vm._gr("B") == 1, "start tool is wall (B=1)")
	_check(_hero_cells() == [0] and vm._gr("A") == 0, "start: hero at cell 0, the only hero")

	# --- rule: gravity - hero falls one cell every other frame to the floor
	gm.force_frames(2)
	_check(vm._gr("A") == GW and _hero_cells() == [GW], "two frames: hero fell one row")
	gm.force_frames(80)
	var floor_i := _idx(0, GH - 1)
	_check(vm._gr("A") == floor_i and _hero_cells() == [floor_i], "hero stops on the floor row")

	# --- rule: paint with a drag, with the start tool (wall) ---------------
	_boot()
	for cx in range(3, 8):
		_at_cell(cx, 10, LEFT)
	_release()
	var row_ok := true
	for cx in range(3, 8):
		row_ok = row_ok and _tile(_idx(cx, 10)) == 1
	_check(row_ok, "drag paints walls on cells (3..7, 10)")
	_check(_tile(_idx(8, 10)) == 0 and _tile(_idx(2, 10)) == 0, "drag paints only the cells under the mouse")
	gm.set_mouse(5 * CW + 5, 4 * CW + 5, 0)
	gm.force_frames(3)
	_check(_tile(_idx(5, 4)) == 0, "no paint when the button is up")

	# --- rule: tool bar picks a tool; each tool paints its tile ------------
	for t in range(6):
		if t == 3:
			continue
		_pick_tool(t)
		_check(vm._gr("B") == t, "tool bar slot %d picks tool %d" % [t, t])
		_at_cell(20, 2 + t, LEFT)
		_release()
		_check(_tile(_idx(20, 2 + t)) == t, "tool %d paints tile %d" % [t, t])

	# --- rule: hero tool moves the one hero; it lands on a wall ------------
	_pick_tool(1)
	_at_cell(12, 9, LEFT)
	_release()
	_pick_tool(3)
	_at_cell(12, 2, LEFT)
	_release()
	_check(vm._gr("A") == _idx(12, 2) or vm._gr("A") == _idx(12, 3), "hero tool puts the hero at (12, 2)")
	_check(_hero_cells().size() == 1, "hero tool keeps one hero only (%s)" % str(_hero_cells()))
	gm.force_frames(40)
	_check(vm._gr("A") == _idx(12, 8) and _hero_cells() == [_idx(12, 8)], "hero falls and stops on the wall at (12, 9)")
	_check(_tile(_idx(12, 9)) == 1, "the wall below the hero stays")

	# --- rule: a press on the grid that drags into the tool bar keeps B ----
	_pick_tool(2)
	_at_cell(15, 12, LEFT)
	gm.set_mouse(4 * TOOL_W + 10, TOOL_Y + 10, LEFT)
	gm.force_frames(2)
	_release()
	_check(vm._gr("B") == 2, "drag from the grid into the tool bar does not pick a tool")

	# --- rule: clicks outside the grid and the tool slots change nothing ---
	_boot()
	var before := vm.ram.slice(ROOM, ROOM + GW * GH)
	for p in [Vector2i(250, 50), Vector2i(319, 199), Vector2i(6 * TOOL_W + 5, TOOL_Y + 5), Vector2i(50, 165)]:
		gm.set_mouse(p.x, p.y, LEFT)
		gm.force_frames(1)
		_release()
	var after := vm.ram.slice(ROOM, ROOM + GW * GH)
	# Gravity moved the hero: compare without the hero.
	for i in range(before.size()):
		if before[i] == 3: before[i] = 0
		if after[i] == 3: after[i] = 0
	_check(before == after, "clicks off the grid paint nothing")
	_check(vm._gr("B") == 1, "clicks off the tool slots keep the tool (B=%d)" % vm._gr("B"))

	# --- rule: painting over the hero removes it; no ghost hero ------------
	_boot()
	gm.force_frames(4) # hero at row 2
	var h: int = vm._gr("A")
	_at_cell(h % GW, h / GW, LEFT) # wall tool over the hero
	_release()
	_check(_tile(h) == 1 and _hero_cells().is_empty(), "wall painted over the hero replaces it")
	gm.force_frames(10)
	_check(_tile(h) == 1 and _tile(h + GW) == 0, "gravity does not move the wall that replaced the hero")
	_pick_tool(3)
	_at_cell(1, 1, LEFT)
	_release()
	_check(_tile(h) == 1 and _hero_cells().size() == 1, "a new hero does not erase the wall at the old hero cell")

	# --- rule: render draws the room, the tool bar and the selected tool ---
	_boot()
	_set_tile(_idx(2, 3), 5) # gold
	_set_tile(_idx(4, 3), 4) # baddie
	gm.force_frames(1)
	_check(_same(_px(2 * CW + 4, 3 * CW + 4), 0xFFFFCC44), "gold cell is drawn gold")
	_check(_same(_px(4 * CW + 4, 3 * CW + 4), 0xFFEE2244), "baddie cell is drawn red")
	_check(_same(_px(9 * CW + 4, 9 * CW + 4), 0xFF666666), "empty cell is drawn gray")
	_check(_same(_px(9 * CW + 9, 9 * CW + 4), 0xFF444444), "grid line between cells shows the background")
	_check(_same(_px(1 * TOOL_W + 10, TOOL_Y + 10), 0xFF999999), "tool slot 1 has the wall color")
	_check(_same(_px(1 * TOOL_W + 1, TOOL_Y + 1), 0xFFFFFFFF), "selected tool (wall) has a white frame")
	_check(_same(_px(2 * TOOL_W + 1, TOOL_Y + 1), 0xFF444444), "other tool slots have no frame")


func _main_rules() -> void:
	# --- rule: Main shows ld28 in the picker, with its code in the editor --
	var c := B4Cart.load_file(CART)
	var main: Control = MainScene.instantiate()
	main.auto_proof = false
	root.add_child(main)
	main.screenshot_mode = true
	await _frames(3)
	var pick: OptionButton = main.get_node("%CartPick")
	var code_edit: TextEdit = main.get_node("%CodeEdit")
	var idx := -1
	for i in range(pick.item_count):
		if pick.get_item_text(i) == "ld28":
			idx = i
	_check(idx >= 0, "picker lists ld28")
	pick.select(idx)
	pick.item_selected.emit(idx)
	await _frames(2)
	_check(main._cart_name == "ld28", "pick ld28: it is the current cart")
	_check(code_edit.text == c.code_text and code_edit.text.contains(":paint"),
		"pick ld28: its b4 source is in the code editor")
	_check(main.gm.animating and main.vm._gr("U") > 0, "pick ld28: the cart runs (U set, frame loop on)")
	# Click a wall into the grid through the canvas input of Main.
	main.gm.set_mouse(5 * CW + 5, 12 * CW + 5, LEFT)
	main.gm.force_frames(1)
	main.gm.set_mouse(5 * CW + 5, 12 * CW + 5, 0)
	main.gm.force_frames(1)
	_check(main.vm.ram[ROOM + _idx(5, 12)] == 1, "pick ld28: mouse paints a wall in the room")
	# An edit of the code buffer + Run re-assembles from the buffer.
	code_edit.text = code_edit.text.replace(":I clr c0 !A c0 move c1 !B", ":I clr c0 !A c0 move c2 !B")
	main._reboot_from_buffer()
	await _frames(1)
	_check(main.vm._gr("B") == 2, "edit + Run: the edited b4 code runs (start tool B=2)")
	main.queue_free()
	await _frames(1)


func _run() -> void:
	_cart_rules()
	await _main_rules()
	print("checks: %d, failed: %d" % [_checks, _fail])
	print("proof: %s" % ("PASS" if _fail == 0 else "FAIL"))
	quit(0 if _fail == 0 else 1)
