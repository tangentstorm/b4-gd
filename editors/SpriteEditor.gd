extends Control
class_name SpriteEditor

## Simple sprite sheet view + pencil editor.

signal sprite_changed
## The user picked sprite `index` in the sheet.
signal sprite_selected(index: int)

## Sprites in the sheet. The giraffe cart uses 0..0x10 (0x10 is the ground tile).
const SHEET_COUNT := 32
const MARGIN := 4
const SHEET_GAP := 12 # between the sheet and the big editor
const LABEL_H := 20 # room for the text line below the big editor

var sprites: B4SpriteStore
var palette: B4Palette
var current_sprite: int = 1
var current_color: int = 8
var zoom: int = 10
var sheet_zoom: int = 2

func _ready() -> void:
	resized.connect(_on_resized)
	_on_resized()

func _on_resized() -> void:
	# The sheet wraps to the width, so the needed height follows the width.
	custom_minimum_size.y = content_size().y
	queue_redraw()

func setup(p_sprites: B4SpriteStore, p_pal: B4Palette) -> void:
	sprites = p_sprites
	palette = p_pal
	queue_redraw()

## Distance from one sheet cell to the next (preview + 2 px gap).
func sheet_step() -> int:
	return 16 * sheet_zoom + 2

## Columns of the sheet. It wraps so that each cell is inside the control.
func sheet_cols() -> int:
	return sheet_cols_for(size.x)

## Columns of the sheet for a control that is `width` wide. 1 at least.
func sheet_cols_for(width: float) -> int:
	return clampi(int((width - 2 * MARGIN + 2) / sheet_step()), 1, SHEET_COUNT)

func sheet_rows() -> int:
	return int(ceil(float(SHEET_COUNT) / sheet_cols()))

## Rectangle of the preview of sprite `i` in the sheet (local coordinates).
func sheet_rect(i: int) -> Rect2:
	var cols := sheet_cols()
	return Rect2(MARGIN + (i % cols) * sheet_step(), MARGIN + int(i / cols) * sheet_step(),
		16 * sheet_zoom, 16 * sheet_zoom)

## Sheet sprite at the local position `m`, or -1.
func sheet_index_at(m: Vector2) -> int:
	for i in range(SHEET_COUNT):
		if sheet_rect(i).has_point(m):
			return i
	return -1

## Rectangle of the big pixel editor (local coordinates).
func editor_rect() -> Rect2:
	return Rect2(MARGIN, MARGIN + sheet_rows() * sheet_step() + SHEET_GAP, 16 * zoom, 16 * zoom)

## Size of all that _draw() paints, for the current width.
func content_size() -> Vector2:
	var er := editor_rect()
	var sheet_w := MARGIN + sheet_cols() * sheet_step()
	return Vector2(maxf(sheet_w, er.end.x + MARGIN), er.end.y + LABEL_H)

func select_sprite(i: int) -> void:
	if i < 0 or i >= B4SpriteStore.SPRITE_COUNT:
		return
	current_sprite = i
	sprite_selected.emit(i)
	queue_redraw()

func _draw() -> void:
	if sprites == null or palette == null:
		return
	for i in range(SHEET_COUNT):
		var r := sheet_rect(i)
		_draw_sprite_preview(i, int(r.position.x), int(r.position.y), sheet_zoom)
		if i == current_sprite:
			draw_rect(r.grow(1), Color.WHITE, false, 1.0)
	# Big editor
	var er := editor_rect()
	var ex := int(er.position.x)
	var ey := int(er.position.y)
	for y in range(16):
		for x in range(16):
			var ci := sprites.get_pixel(current_sprite, x, y)
			var col := palette.godot_color(ci) if ci != 0 else Color(0.15, 0.15, 0.15)
			draw_rect(Rect2(ex + x * zoom, ey + y * zoom, zoom, zoom), col, true)
	draw_rect(er, Color(0.5, 0.5, 0.5), false, 1.0)
	draw_string(ThemeDB.fallback_font, Vector2(ex, er.end.y + 16), "sprite %d  color %d (click pencil)" % [current_sprite, current_color], HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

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
		var picked := sheet_index_at(m)
		if picked >= 0:
			select_sprite(picked)
			return
		var er := editor_rect()
		if er.has_point(m):
			var lx := int((m.x - er.position.x) / zoom)
			var ly := int((m.y - er.position.y) / zoom)
			sprites.set_pixel(current_sprite, lx, ly, current_color)
			sprite_changed.emit()
			queue_redraw()
