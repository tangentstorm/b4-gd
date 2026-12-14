"""
Hello
"""
extends SceneTree

const B4VM = preload("res://B4VM.gd")


func make_input_stream():
	# returns a function that gets a string
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		var f = FileAccess.open("res://"+args[0],FileAccess.READ)
		return func():
			return f.get_line().strip_edges()
	else:
		return func():
			return OS.read_string_from_stdin().strip_edges()

func hexnum(n:int) -> String:
	# b4i shows a negative number as a minus sign and its magnitude
	if n < 0: return '-%X' % -n
	return '%X' % n

func hexdump(data:Array) -> String:
	var toks = []
	for n in data: toks.append(hexnum(n))
	return '[' + ' '.join(toks) + ']'


func get_mem(vm:B4VM, adr:int)->String:
	var buf = []
	for i in range(adr, adr+16):
		if i < 0: continue
		if i >= vm.ram.size(): buf.append('..')
		else: buf.append(vm.dis(vm.ram[i]))
	return ' '.join(buf)

func put_mem(vm:B4VM, line:String):
	# ":100 lb 05" writes at address 100. ":0" .. ":9" are addresses too.
	# ":R" points register R at "here" and writes there. ":" writes at "here".
	var toks = line.split(" ", false)
	var head = toks[0].right(-1)
	var at_here = false
	var addr = 0
	if head == "":
		at_here = true
		addr = vm.here()
	elif len(head) == 1 and REGS.contains(head):
		at_here = true
		addr = vm.here()
		vm.puti(vm.rega(head), addr)
	else:
		addr = head.hex_to_int()
	for i in range(1, toks.size()):
		var tok = toks[i]
		if tok[0] == "#": break
		vm.ram[addr] = asm_tok(vm, tok) & 0xFF
		addr += 1
	if at_here: vm.set_here(addr)

func asm_tok(vm:B4VM, s:String)->int:
	if len(s) == 2 and s[0] == "'": return s.to_ascii_buffer()[1]
	if s == "'": return 32
	var op = vm.asm_tok(s)
	if op == -1:
		printerr("unknown assembly token: ", s)
		return 0
	return op

func ord(s:String)->int:
	return s.to_ascii_buffer()[0]

const REGS = "@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_"

func is_mem_query(cmd:String)->bool:
	# "?100" and "?0" show memory. "?A" is a register, because one
	# letter names a register: only "?0" .. "?9" are one-digit addresses.
	var a = cmd.right(-1)
	if a == "" or not a.is_valid_hex_number(): return false
	if len(a) == 1 and REGS.contains(a): return false
	return true

func run(vm:B4VM):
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

func _init():
	var get_cmds = make_input_stream()
	var vm = B4VM.new()
	var done = false
	while not done:
		var line = get_cmds.call()
		if line == "": continue
		if line[0]==":":
			put_mem(vm, line)
			continue
		var cmds = line.split(" ")
		for cmd in cmds:
			if done: break
			if cmd == "": continue
			if cmd[0] == "#": break
			match cmd:
				"/C": vm.clear()
				"/q": done = true
				"/s": vm.step()
				"/g": run(vm)
				"?d": print('ds: ', hexdump(vm.ds))
				"?c": print('cs: ', hexdump(vm.cs))
				"?i": print('ip: ', '%X' % vm.ip)
				_:
					if cmd[0]=="?":
						if len(cmd)==2 and REGS.contains(cmd[1]):
							print('%08X' % (vm.geti(vm.rega(cmd[1])) & 0xFFFFFFFF))
						elif is_mem_query(cmd): print(get_mem(vm, cmd.right(-1).hex_to_int()))
						else: print("?.no: ", cmd)
					elif cmd[0]=="'":
						if len(cmd) > 1: vm.dput(cmd[1].to_ascii_buffer()[0])
						else: vm.dput(32) # ord(' ')
					elif cmd[0]=="`":
						if len(cmd) != 2: print("malformed dictionary address: ", cmd)
						else: vm.dput(4*(ord(cmd[1])-64))
					elif vm.run_op(cmd): pass
					elif cmd.is_valid_hex_number() and (cmd==cmd.to_upper()):
						vm.dput(cmd.hex_to_int())
					elif len(cmd)==2 and cmd[0] in "!@+`" and cmd[1] in REGS:
						var ra = vm.rega(cmd[1])
						match cmd[0]:
							"!": vm.puti(ra, vm.dpop())
							"@": vm.dput(vm.geti(ra))
							"+": vm._ir(ra)
							"`": vm.dput(ra)
							_: print("!! what does '",cmd,"' mean?"); done=true
					else:
						print("!! what does '",cmd,"' mean?")
						done = true
	vm.free()
	quit()
