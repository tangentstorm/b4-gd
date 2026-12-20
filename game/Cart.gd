extends RefCounted
class_name B4Cart

## Single-file .b4 cart (PICO-8 spirit): __code__ / __gfx__ / __map__ / __palette__

const SEC_CODE := "__code__"
const SEC_GFX := "__gfx__"
const SEC_MAP := "__map__"
const SEC_PAL := "__palette__"

var code_text: String = ""
var gfx_text: String = ""
var map_text: String = ""
var pal_text: String = ""
## True when the text has a __gfx__ section line, also when the section is empty.
## A cart that draws only with gm boxes (ld28) has an empty __gfx__ section.
var has_gfx: bool = false

const EXT := ".b4"

## Names (no directory, no extension) of the .b4 carts in `dir`, sorted.
## With `gfx_only`, only the carts that have a __gfx__ section, empty or not (the
## carts of the gm canvas scene). A terminal cart (TermGrid) has only __code__.
static func list_names(dir: String, gfx_only: bool = false) -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(EXT) and f.length() > EXT.length():
			if gfx_only and not load_file(dir.path_join(f)).has_gfx:
				continue
			names.append(f.trim_suffix(EXT))
	names.sort()
	return names

## File name that a cart is saved or downloaded as: "giraffe" -> "giraffe.b4".
static func file_name(cart_name: String) -> String:
	var n := cart_name.strip_edges().validate_filename()
	return (n if not n.is_empty() else "cart") + EXT

## Write `text` to `path` and make sure that all of it is in the file.
## An open that is OK does not mean that the write is OK (disk full, quota).
## So: check the result of the write and of the flush, then read the file back.
## Returns OK only when the file has exactly `text`.
static func write_text(path: String, text: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var data := text.to_utf8_buffer()
	var stored := f.store_buffer(data)
	f.flush()
	var err := f.get_error()
	f.close()
	if not stored:
		return err if err != OK else ERR_FILE_CANT_WRITE
	if err != OK:
		return err
	return verify_text(path, text)

## OK only when the file at `path` has exactly `text` (no cut, not empty).
static func verify_text(path: String, text: String) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_CANT_WRITE
	if FileAccess.get_file_as_bytes(path) != text.to_utf8_buffer():
		return ERR_FILE_CANT_WRITE
	return OK

static func load_file(path: String) -> B4Cart:
	var cart := B4Cart.new()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Cart: cannot open %s" % path)
		return cart
	cart.parse(f.get_as_text())
	return cart

## Text with LF line ends only. A cart can come from an editor or a checkout
## that writes CRLF (or CR); all code that splits lines expects LF.
static func normalize_newlines(text: String) -> String:
	return text.replace("\r\n", "\n").replace("\r", "\n")

func parse(text: String) -> void:
	text = normalize_newlines(text)
	code_text = ""; gfx_text = ""; map_text = ""; pal_text = ""
	has_gfx = false
	var section := ""
	var buf: PackedStringArray = PackedStringArray()
	for raw in text.split("\n"):
		var line := raw
		var t := line.strip_edges()
		if t == SEC_CODE or t == SEC_GFX or t == SEC_MAP or t == SEC_PAL:
			_flush(section, buf)
			section = t
			if t == SEC_GFX:
				has_gfx = true
			buf = PackedStringArray()
			continue
		buf.append(line)
	_flush(section, buf)

func _flush(section: String, buf: PackedStringArray) -> void:
	var body := "\n".join(buf).strip_edges()
	match section:
		SEC_CODE: code_text = body
		SEC_GFX: gfx_text = body
		SEC_MAP: map_text = body
		SEC_PAL: pal_text = body

func apply_assets(sprites: B4SpriteStore, map_store: B4MapStore, palette: B4Palette) -> void:
	if not gfx_text.is_empty():
		sprites.import_all_hex(gfx_text)
	if not map_text.is_empty():
		map_store.import_hex(map_text)
	if not pal_text.is_empty():
		palette.import_hex(pal_text)

## Make the stores equal to this cart: a section that the cart does not have
## gives an empty (default) store. Use this to switch carts. apply_assets alone
## would keep the sprites, map rows and colors of the previous cart.
func replace_assets(sprites: B4SpriteStore, map_store: B4MapStore, palette: B4Palette) -> void:
	sprites.clear()
	map_store.clear()
	palette.reset()
	apply_assets(sprites, map_store, palette)

func serialize(sprites: B4SpriteStore, map_store: B4MapStore, palette: B4Palette, code: String = "") -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append(SEC_CODE)
	parts.append(code if not code.is_empty() else code_text)
	parts.append("")
	parts.append(SEC_GFX)
	# Only export sprites that have non-zero pixels (plus a few) for compact carts
	var gfx_parts: PackedStringArray = PackedStringArray()
	var last_nonempty := 0
	for i in range(B4SpriteStore.SPRITE_COUNT):
		var data := sprites.get_sprite_data(i)
		var any := false
		for b in data:
			if b != 0:
				any = true
				break
		if any:
			last_nonempty = i
	for i in range(last_nonempty + 1):
		gfx_parts.append(sprites.export_sprite_hex(i))
	parts.append("\n\n".join(gfx_parts))
	parts.append("")
	parts.append(SEC_MAP)
	# Export used map rows only (trim trailing empty)
	var map_lines := map_store.export_hex().split("\n")
	var last_row := 0
	for y in range(map_lines.size()):
		if map_lines[y].replace("0", "").strip_edges() != "":
			last_row = y
	var trimmed: PackedStringArray = PackedStringArray()
	for y in range(last_row + 1):
		trimmed.append(map_lines[y])
	parts.append("\n".join(trimmed))
	parts.append("")
	parts.append(SEC_PAL)
	parts.append(palette.export_hex())
	parts.append("")
	return "\n".join(parts)

## Assemble / run cart code with a minimal b4i subset (registers, asm, gm).
## Returns "" on success, or first assembler error string.
func run_code(vm: B4VM) -> String:
	return B4Asm.run(vm, code_text)
