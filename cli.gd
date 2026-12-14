"""
b4i for Godot: the interactive assembler and debugger of the b4 VM.

Run: godot --headless --path . --script cli.gd -- input.txt
With a file name, the commands come from res://<file>. Without one,
they come from stdin. The b4 repository tests this program with
b4-tests.org (./test gd).
"""
extends SceneTree

const B4VM = preload("res://B4VM.gd")

const REGS = "@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_"

var vm: B4VM
var labels: Dictionary = {} # name -> address, from ":name"
var done := false


func make_input_stream():
	# Returns a function that gets the next line, or null at the end of input.
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		var f = FileAccess.open("res://"+args[0],FileAccess.READ)
		if f == null:
			printerr("cannot open res://", args[0])
			return func(): return null
		return func():
			if f.eof_reached(): return null
			return f.get_line().strip_edges()
	else:
		return func():
			# A line from stdin ends with a newline. An empty string is the end.
			var s = OS.read_string_from_stdin()
			if s == "": return null
			return s.strip_edges()

func hexnum(n:int) -> String:
	# b4i shows a negative number as a minus sign and its magnitude
	if n < 0: return '-%X' % -n
	return '%X' % n

func hexdump(data:Array) -> String:
	var toks = []
	for n in data: toks.append(hexnum(n))
	return '[' + ' '.join(toks) + ']'

func is_hex(s:String) -> bool:
	# Hex digits are 0-9 and upper case A-F. "ad" is an op, "AD" is a number.
	if s == "": return false
	for c in s:
		if not c in "0123456789ABCDEF": return false
	return true

func is_signed_hex(s:String) -> bool:
	if s.begins_with("-"): return is_hex(s.right(-1))
	return is_hex(s)

func unhex(s:String) -> int:
	if s.begins_with("-"): return -s.right(-1).hex_to_int()
	return s.hex_to_int()

func is_reg(s:String) -> bool:
	return len(s) == 1 and REGS.contains(s)

func get_mem(adr:int)->String:
	var buf = []
	for i in range(adr, adr+16):
		if i < 0: continue
		if i >= vm.ram.size(): buf.append('..')
		else: buf.append(vm.dis(vm.ram[i]))
	return ' '.join(buf)

func fail(msg:String):
	print(msg)
	done = true

# -- assembler ---------------------------------------------------

func emit(b:int):
	var a = vm.here()
	if a < 0 or a >= vm.ram.size():
		fail("address %X is outside ram" % a)
		return
	vm.ram[a] = b & 0xFF
	vm.set_here(a + 1)

func emit_i32(v:int):
	for i in range(4): emit((v >> (8 * i)) & 0xFF)

func emit_op(opname:String):
	emit(vm.asm_tok(opname))

func find_addr(s:String) -> int:
	# The address of a label, or of a register. -1 when there is none.
	if labels.has(s): return labels[s]
	if is_reg(s): return vm.rega(s)
	return -1

func asm_def(s:String):
	# ":R" points register R at "here". ":100" and ":0" .. ":9" set "here".
	# ":+10" moves "here" forward. ":name" makes a label. ":" does nothing.
	if s == "": return
	if is_reg(s): vm.puti(vm.rega(s), vm.here())
	elif s[0] == "+" and is_hex(s.right(-1)): vm.set_here(vm.here() + unhex(s.right(-1)))
	elif is_hex(s): vm.set_here(unhex(s))
	else: labels[s] = vm.here()

func asm_tok(tok:String):
	# Assemble one token at "here".
	var rest = tok.right(-1)
	match tok[0]:
		":": asm_def(rest)
		"'":
			if len(tok) == 1: emit(32) # ord(' ')
			elif len(tok) == 2: emit(tok.unicode_at(1))
			else: fail("bad char: " + tok)
		"$":
			if is_signed_hex(rest): emit_i32(unhex(rest))
			else: fail("bad number: " + tok)
		"^", "+":
			if is_reg(rest): emit_op(tok)
			else: fail("bad word: " + tok)
		"@", "!":
			# "@R" and "!R" are ops. "@name" is "li <address> ri"
			# and "!name" is "li <address> wi".
			if is_reg(rest): emit_op(tok)
			elif labels.has(rest):
				emit_op("li")
				emit_i32(labels[rest])
				emit_op("ri" if tok[0] == "@" else "wi")
			else: fail("unknown word: " + tok)
		"`":
			var a = find_addr(rest)
			if a == -1: fail("unknown word: " + tok)
			else: emit_i32(a)
		_:
			if tok == "..": emit(0)
			elif is_signed_hex(tok): emit(unhex(tok))
			elif labels.has(tok):
				emit_op("cl")
				emit_i32(labels[tok])
			else:
				var op = vm.asm_tok(tok)
				if op == -1: fail("unknown word: " + tok)
				else: emit(op)

# -- immediate mode ----------------------------------------------

func run():
	# "/g": run until the program halts or reaches "db".
	# The step limit (vm.max_steps) stops a program that does not end.
	# Then the program is not complete: say so, and set vm.guard_hit as
	# B4VM.imrun does. The next "/g" continues from the same ip.
	vm.st = 1
	vm.dbg = 0
	vm.guard_hit = false
	var guard = 0
	while vm.st and not vm.dbg and guard < vm.max_steps:
		if not vm.step(): return
		guard += 1
	if vm.st and not vm.dbg:
		vm.guard_hit = true
		print("!! /g stopped at the step limit (", guard, " steps), ip: ",
			'%X' % vm.ip, ". The program is not complete. /g continues.")

func is_mem_query(a:String)->bool:
	# "?100" and "?0" show memory. "?A" is a register, because one
	# letter names a register: only "?0" .. "?9" are one-digit addresses.
	return is_hex(a) and not is_reg(a)

func query(cmd:String):
	var a = cmd.right(-1)
	if is_reg(a): print('%08X' % (vm.geti(vm.rega(a)) & 0xFFFFFFFF))
	elif is_mem_query(a): print(get_mem(a.hex_to_int()))
	elif labels.has(a): print(get_mem(labels[a]))
	else: print("?.no: ", cmd)

func imm_reg(cmd:String):
	# "^R" calls the word at the address in R. "@R" and "!R" read and write
	# R. "+R" is the stream op. "`R" is the address of R.
	var ra = vm.rega(cmd[1])
	match cmd[0]:
		"^": vm.imrun(vm.geti(ra))
		"!": vm.puti(ra, vm.dpop())
		"@": vm.dput(vm.geti(ra))
		"+": vm._ir(ra)
		"`": vm.dput(ra)

func imm_label(cmd:String):
	# "@name" and "!name" read and write the cell at a label.
	# "`name" is the address of the label.
	var a = labels[cmd.right(-1)]
	match cmd[0]:
		"@": vm.dput(vm.geti(a))
		"!": vm.puti(a, vm.dpop())
		"`": vm.dput(a)

func imm_tok(cmd:String):
	# Run one token now.
	match cmd:
		"/C":
			vm.clear()
			labels.clear()
		"/q": done = true
		"/s": vm.step()
		"/g": run()
		"?d": print('ds: ', hexdump(vm.ds))
		"?c": print('cs: ', hexdump(vm.cs))
		"?i": print('ip: ', '%X' % vm.ip)
		_:
			var rest = cmd.right(-1)
			if cmd[0] == "?": query(cmd)
			elif cmd[0] == "'":
				if len(cmd) > 1: vm.dput(cmd.unicode_at(1))
				else: vm.dput(32) # ord(' ')
			elif cmd[0] in "^@!+`" and is_reg(rest): imm_reg(cmd)
			elif cmd[0] in "@!`" and labels.has(rest): imm_label(cmd)
			elif is_signed_hex(cmd): vm.dput(unhex(cmd))
			elif labels.has(cmd): vm.imrun(labels[cmd])
			elif vm.run_op(cmd): pass
			else: fail("!! what does '" + cmd + "' mean?")

func do_line(line:String):
	# A line starts in immediate mode. A token that starts with ":" changes
	# the mode to assembly. ";" changes it back. "#" starts a comment.
	var asm = false
	for tok in line.replace("\t", " ").split(" ", false):
		if done: break
		if tok[0] == "#": break
		if asm:
			if tok == ";": asm = false
			else: asm_tok(tok)
		elif tok[0] == ":":
			asm = true
			asm_def(tok.right(-1))
		else: imm_tok(tok)
	# "io" with 'e' collects characters. Show them at the end of the line.
	if vm.ob != "":
		print(vm.ob)
		vm.ob = ""

func _init():
	var get_line = make_input_stream()
	vm = B4VM.new()
	while not done:
		var line = get_line.call()
		if line == null: break
		do_line(line)
	vm.free()
	quit()
