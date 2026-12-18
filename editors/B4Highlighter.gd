extends SyntaxHighlighter
class_name B4Highlighter

## Syntax highlighting for the __code__ editor (b4-gd #11).
##
## The token kinds follow cm6-lang-b4.mts of the Memory Browser, with the
## token rules of B4Asm in this tree: a line is split at spaces, and a "#"
## starts a comment that goes to the end of the line (also inside a word,
## as B4Asm cuts the line at the first "#").

const COMMENT := "comment"
const LABEL := "label" # :name, :R, ":" and ";"
const MACRO := "macro" # .i .e .t and other control-flow macros
const OPCODE := "opcode" # ad sb ... gm tm, and the c0/c1/c2/n1/c4/ls/ss/.. names
const REGISTER := "register" # @A !B +C ^D `E
const NUMBER := "number" # $hex, or bare hex with no lower case letters
const CHAR := "char" # 'x

const COLORS := {
	COMMENT: Color(0.45, 0.6, 0.45),
	LABEL: Color(1.0, 0.85, 0.4),
	MACRO: Color(1.0, 0.6, 0.3),
	OPCODE: Color(0.45, 0.7, 1.0),
	REGISTER: Color(0.8, 0.55, 1.0),
	NUMBER: Color(0.55, 0.9, 0.55),
	CHAR: Color(1.0, 0.55, 0.7),
}

const EXTRA_OPS: PackedStringArray = ["..", "c0", "c1", "c2", "n1", "c4", "gm", "tm", "ss", "ls"]


## Kind of one token (no spaces, no "#"), or "" for a plain word (a call).
static func token_kind(tok: String) -> String:
	if tok.is_empty():
		return ""
	var t := tok[0]
	if tok == ";" or t == ":":
		return LABEL
	if t == "." and tok != ".." and tok.length() >= 2:
		return MACRO
	if t == "'":
		return CHAR
	if t == "$":
		return NUMBER if B4Asm._parse_signed_hex(tok.substr(1)) != null else ""
	if tok.length() == 2 and t in "^@!+`" and B4Asm.REGS.contains(tok[1]):
		return REGISTER
	if EXTRA_OPS.has(tok) or B4VM.named_op(tok) != -1:
		return OPCODE
	if B4Asm._parse_signed_hex(tok) != null and tok == tok.to_upper():
		return NUMBER
	return ""


## Spans of one source line: an array of [start, end, kind], in order, with
## `end` exclusive. Plain words and spaces have no span.
static func classify_line(line: String) -> Array:
	var spans := []
	var code := line
	var hash_i := line.find("#")
	if hash_i >= 0:
		code = line.substr(0, hash_i)
	var i := 0
	while i < code.length():
		if code[i] == " " or code[i] == "\t":
			i += 1
			continue
		var start := i
		while i < code.length() and code[i] != " " and code[i] != "\t":
			i += 1
		var kind := token_kind(code.substr(start, i - start))
		if not kind.is_empty():
			spans.append([start, i, kind])
	if hash_i >= 0:
		spans.append([hash_i, line.length(), COMMENT])
	return spans


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var te := get_text_edit()
	if te == null:
		return {}
	var plain: Color = te.get_theme_color("font_color")
	var out := {}
	for s in classify_line(te.get_line(line)):
		out[s[0]] = {"color": COLORS[s[2]]}
		out[s[1]] = {"color": plain}
	return out
