extends RefCounted
class_name B4MapStore

## 64×64 tile map; each cell = sprite index (0 = empty).

const MAP_W := 64
const MAP_H := 64
const MAP_SIZE := MAP_W * MAP_H # 4096

var map: PackedByteArray = PackedByteArray()

func _init() -> void:
	map.resize(MAP_SIZE)
	map.fill(0)

## All cells back to 0 (as a new store).
func clear() -> void:
	map.fill(0)

func set_cell(x: int, y: int, si: int) -> void:
	if x < 0 or x >= MAP_W or y < 0 or y >= MAP_H: return
	map[y * MAP_W + x] = si & 0xFF

func get_cell(x: int, y: int) -> int:
	if x < 0 or x >= MAP_W or y < 0 or y >= MAP_H: return 0
	return map[y * MAP_W + x]

func export_hex() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for y in range(MAP_H):
		var line := ""
		for x in range(MAP_W):
			line += "%02x" % map[y * MAP_W + x]
		lines.append(line)
	return "\n".join(lines)

func import_hex(text: String) -> void:
	var lines := text.strip_edges().split("\n")
	for y in range(mini(lines.size(), MAP_H)):
		var line := lines[y].strip_edges()
		for x in range(mini(int(line.length() / 2), MAP_W)):
			map[y * MAP_W + x] = line.substr(x * 2, 2).hex_to_int() & 0xFF
