extends RefCounted
class_name B4SpriteStore

## 256 sprites × 16×16 palette indices (65536 bytes). Color 0 = transparent.

const SPRITE_W := 16
const SPRITE_H := 16
const SPRITE_COUNT := 256
const SPRITE_SIZE := SPRITE_W * SPRITE_H # 256

var sprites: PackedByteArray = PackedByteArray()

func _init() -> void:
	sprites.resize(SPRITE_COUNT * SPRITE_SIZE)
	sprites.fill(0)

## All pixels back to 0 (as a new store).
func clear() -> void:
	sprites.fill(0)

func get_sprite_data(index: int) -> PackedByteArray:
	var off := clampi(index, 0, SPRITE_COUNT - 1) * SPRITE_SIZE
	return sprites.slice(off, off + SPRITE_SIZE)

func set_pixel(si: int, x: int, y: int, color_index: int) -> void:
	if si < 0 or si >= SPRITE_COUNT: return
	if x < 0 or x >= SPRITE_W or y < 0 or y >= SPRITE_H: return
	sprites[si * SPRITE_SIZE + y * SPRITE_W + x] = color_index & 0xFF

func get_pixel(si: int, x: int, y: int) -> int:
	if si < 0 or si >= SPRITE_COUNT: return 0
	if x < 0 or x >= SPRITE_W or y < 0 or y >= SPRITE_H: return 0
	return sprites[si * SPRITE_SIZE + y * SPRITE_W + x]

func export_sprite_hex(index: int) -> String:
	var data := get_sprite_data(index)
	var lines: PackedStringArray = PackedStringArray()
	for y in range(SPRITE_H):
		var line := ""
		for x in range(SPRITE_W):
			line += "%02x" % data[y * SPRITE_W + x]
		lines.append(line)
	return "\n".join(lines)

func import_sprite_hex(index: int, text: String) -> void:
	var lines := text.strip_edges().split("\n")
	var off := clampi(index, 0, SPRITE_COUNT - 1) * SPRITE_SIZE
	for y in range(mini(lines.size(), SPRITE_H)):
		var line := lines[y].strip_edges()
		for x in range(mini(int(line.length() / 2), SPRITE_W)):
			sprites[off + y * SPRITE_W + x] = line.substr(x * 2, 2).hex_to_int() & 0xFF

func export_all_hex() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i in range(SPRITE_COUNT):
		parts.append(export_sprite_hex(i))
	return "\n\n".join(parts)

func import_all_hex(text: String) -> void:
	# A sprite block is a run of lines that are not blank. The line end can be
	# LF, CRLF or CR, and a "blank" line can have spaces.
	var index := 0
	var block: PackedStringArray = PackedStringArray()
	for raw in (B4Cart.normalize_newlines(text) + "\n").split("\n"):
		var line := raw.strip_edges()
		if not line.is_empty():
			block.append(line)
		elif not block.is_empty():
			if index < SPRITE_COUNT:
				import_sprite_hex(index, "\n".join(block))
			index += 1
			block = PackedStringArray()

func fill_sprite(si: int, color_index: int) -> void:
	var off := clampi(si, 0, SPRITE_COUNT - 1) * SPRITE_SIZE
	for i in range(SPRITE_SIZE):
		sprites[off + i] = color_index & 0xFF
