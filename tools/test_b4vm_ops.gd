extends SceneTree
## Headless test of the B4VM op table and of the memory and io ops.
## The op bytes must match the b4 opcode table (doc/opcodes.org in b4).
##
## Run: godot --headless --path . --script res://tools/test_b4vm_ops.gd
## Prints "ok: ..." / "FAIL: ..." lines, then "proof: PASS" or "proof: FAIL";
## exit code 0 on PASS.

const B4VMScript := preload("res://B4VM.gd")

## Rows $80 and $90 of the b4 opcode table.
const TABLE := [
	"ad", "sb", "ml", "dv", "md", "sh", "an", "or",
	"xr", "nt", "eq", "lt", "du", "sw", "ov", "zp",
	"dc", "cd", "rb", "ri", "wb", "wi", "lb", "li",
	"rs", "ls", "jm", "hp", "h0", "cl", "rt", "nx",
]
## Ops at other bytes. rv, wv, vb and vi are Godot ops in the private range.
const OTHERS := {
	"c0": 0xC0, "c1": 0xC1, "c2": 0xF6, "n1": 0xF7, "c4": 0xF8,
	"io": 0xFD, "db": 0xFE, "hl": 0xFF,
	"rv": 0xC2, "wv": 0xC3, "vb": 0xC4, "vi": 0xC5,
	"^A": 0x01, "@A": 0x21, "!A": 0x41, "+A": 0x61, "+_": 0x7F,
}

var vm: B4VM
var _checks := 0
var _fail := 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("ok: ", msg)
	else:
		print("FAIL: ", msg)
		_fail += 1


func _eq(got, want, msg: String) -> void:
	_check(got == want, "%s (got %s, expected %s)" % [msg, got, want])


## Assemble the tokens at $100 and call the code. Returns the data stack.
func _run(toks: Array, args: Array = []) -> Array:
	vm.ds.clear()
	vm.cs.clear()
	var a := 0x100
	for t in toks:
		vm.ram[a] = vm.asm_tok(t) & 0xFF
		a += 1
	for x in args:
		vm.dput(x)
	vm.imrun(0x100)
	return vm.ds.duplicate()


func _init() -> void:
	vm = B4VMScript.new()

	for i in range(TABLE.size()):
		var name: String = TABLE[i]
		_eq(vm.asm_tok(name), 0x80 + i, "byte of '%s'" % name)
		_eq(vm.dis(0x80 + i), name, "name of byte $%02X" % (0x80 + i))
	for name in OTHERS:
		_eq(vm.asm_tok(name), OTHERS[name], "byte of '%s'" % name)
		_eq(vm.dis(OTHERS[name]), name, "name of byte $%02X" % OTHERS[name])

	# Each byte has at most one name, so each op that step() reads is the
	# op that asm_tok() wrote.
	var seen := {}
	for name in TABLE + OTHERS.keys():
		var b := vm.asm_tok(name)
		_check(not seen.has(b), "byte $%02X of '%s' has one name only" % [b, name])
		seen[b] = name

	# Op names are lower case. Upper case hex digits are a number.
	for s in ["AD", "DC", "CD", "DB"]:
		_eq(B4VMScript.named_op(s), -1, "'%s' is not an op name" % s)
		_eq(vm.asm_tok(s), s.hex_to_int(), "'%s' is a hex byte" % s)
	_eq(vm.asm_tok("zz"), -1, "'zz' is not a token")

	# Memory ops, as bytecode.
	vm.ram[0x200] = 0x7F
	vm.ram[0x201] = 0xFF
	vm.ram[0x202] = 0x02
	vm.ram[0x203] = 0x01
	_eq(_run(["rb", "rt"], [0x201]), [0xFF], "rb reads a byte without a sign")
	_eq(_run(["rs", "rt"], [0x201]), [-1], "rs reads a byte with a sign")
	_eq(_run(["rs", "rt"], [0x200]), [0x7F], "rs reads a positive byte")
	_eq(_run(["ri", "rt"], [0x200]), [0x0102FF7F], "ri reads 4 bytes, low byte first")
	_eq(_run(["wb", "rt"], [0xAABBCCDD, 0x300]), [], "wb takes the value and the address")
	_eq([vm.ram[0x300], vm.ram[0x301]], [0xDD, 0], "wb writes the low byte only")
	_run(["wi", "rt"], [0xAABBCCDD, 0x310])
	_eq([vm.ram[0x310], vm.ram[0x311], vm.ram[0x312], vm.ram[0x313]],
		[0xDD, 0xCC, 0xBB, 0xAA], "wi writes 4 bytes, low byte first")
	_eq(_run(["lb", "FF", "ls", "FF", "rt"]), [0xFF, -1], "lb has no sign, ls has a sign")
	_eq(_run(["c1", "hp", "03", "c2", "c4", "rt"]), [1, 4], "hp hops forward")
	_eq(_run(["c0", "h0", "03", "c2", "c4", "rt"]), [4], "h0 hops when the value is 0")
	_eq(_run(["c1", "h0", "03", "c2", "c4", "rt"]), [2, 4], "h0 does not hop when the value is 1")

	# The Godot ops for the carts have their own bytes: vb and vi are not c0 and c1.
	_run(["vb", "rt"])
	_eq(vm.vw, 1, "vb as bytecode sets the value width to 1")
	_eq(_run(["rv", "rt"], [0x201]), [0xFF], "rv reads a byte when the width is 1")
	_run(["vi", "rt"])
	_eq(vm.vw, 4, "vi as bytecode sets the value width to 4")
	_eq(_run(["rv", "rt"], [0x200]), [0x0102FF7F], "rv reads an int when the width is 4")
	_run(["wv", "rt"], [0x11223344, 0x320])
	_eq(vm.geti(0x320), 0x11223344, "wv writes an int when the width is 4")

	# io 'e' adds a character to the output buffer. 65 is 'e'.
	_eq(_run(["lb", "65", "io", "rt"], [0x68]), [], "io 'e' takes the character")
	_run(["lb", "65", "io", "rt"], [0x09])
	_eq(vm.ob, "h ", "io 'e' collects text, and a control character becomes a space")
	vm.clear()
	_eq(vm.ob, "", "clear() empties the output buffer")

	var ok := _fail == 0
	print("proof: %s (%d checks, %d failed)" % ["PASS" if ok else "FAIL", _checks, _fail])
	vm.free()
	quit(0 if ok else 1)
