extends RefCounted
class_name B4Palette

## 256-color AARRGGBB palette (PICO-8 base 16). Color 0 = transparent at draw time.

const SIZE := 256
var colors: PackedInt32Array = PackedInt32Array()

func _init() -> void:
	colors.resize(SIZE)
	_fill_default()

## All 256 colors back to the default palette (as a new store).
func reset() -> void:
	_fill_default()

func _fill_default() -> void:
	var p8 := [
		0xFF000000, 0xFF1D2B53, 0xFF7E2553, 0xFF008751,
		0xFFAB5236, 0xFF5F574F, 0xFFC2C3C7, 0xFFFFF1E8,
		0xFFFF004D, 0xFFFFA300, 0xFFFFEC27, 0xFF00E436,
		0xFF29ADFF, 0xFF83769C, 0xFFFF77A8, 0xFFFFCCAA,
	]
	for i in range(16):
		colors[i] = p8[i]
	# 16-31 grayscale
	for i in range(16):
		var v := int(round(i * 255.0 / 15.0))
		colors[16 + i] = 0xFF000000 | (v << 16) | (v << 8) | v
	# 32-255 hue ramps
	for h in range(7):
		for s in range(32):
			var idx := 32 + h * 32 + s
			if idx >= 256:
				break
			var t := s / 31.0
			var hue := h / 7.0
			var rgb := _hsl_to_rgb(hue, 0.7 + t * 0.3, 0.1 + t * 0.8)
			colors[idx] = 0xFF000000 | (rgb[0] << 16) | (rgb[1] << 8) | rgb[2]

func _hsl_to_rgb(h: float, s: float, l: float) -> Array:
	var r: float
	var g: float
	var b: float
	if s == 0.0:
		r = l; g = l; b = l
	else:
		var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
		var p := 2.0 * l - q
		r = _hue2rgb(p, q, h + 1.0 / 3.0)
		g = _hue2rgb(p, q, h)
		b = _hue2rgb(p, q, h - 1.0 / 3.0)
	return [int(round(r * 255)), int(round(g * 255)), int(round(b * 255))]

func _hue2rgb(p: float, q: float, t: float) -> float:
	if t < 0.0: t += 1.0
	if t > 1.0: t -= 1.0
	if t < 1.0 / 6.0: return p + (q - p) * 6.0 * t
	if t < 1.0 / 2.0: return q
	if t < 2.0 / 3.0: return p + (q - p) * (2.0 / 3.0 - t) * 6.0
	return p

func set_color(index: int, aarrggbb: int) -> void:
	if index >= 0 and index < SIZE:
		colors[index] = aarrggbb

func get_color(index: int) -> int:
	if index < 0 or index >= SIZE:
		return 0
	return colors[index]

func to_hex_rrggbb(index: int) -> String:
	var c := get_color(index)
	var r := (c >> 16) & 0xFF
	var g := (c >> 8) & 0xFF
	var b := c & 0xFF
	return "%02x%02x%02x" % [r, g, b]

func from_hex_rrggbb(hex: String) -> int:
	var h := hex.strip_edges().trim_prefix("#")
	return 0xFF000000 | h.hex_to_int()

func export_hex() -> String:
	var lines: PackedStringArray = PackedStringArray()
	for i in range(SIZE):
		lines.append(to_hex_rrggbb(i))
	return "\n".join(lines)

func import_hex(text: String) -> void:
	var lines := text.strip_edges().split("\n")
	var i := 0
	for line in lines:
		var l := line.strip_edges()
		if l.is_empty() or l.begins_with(";"):
			continue
		if i >= SIZE:
			break
		colors[i] = from_hex_rrggbb(l)
		i += 1

func godot_color(index: int) -> Color:
	var c := get_color(index)
	var a := ((c >> 24) & 0xFF) / 255.0
	var r := ((c >> 16) & 0xFF) / 255.0
	var g := ((c >> 8) & 0xFF) / 255.0
	var b := (c & 0xFF) / 255.0
	return Color(r, g, b, a)
