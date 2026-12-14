extends SceneTree

func _init():
	var vm = B4VM.new()
	var canvas = B4Canvas.new()
	var palette = B4Palette.new()
	var sprites = B4SpriteStore.new()
	var map_store = B4MapStore.new()
	var gm = B4Gm.new()
	gm.setup(vm, canvas, palette, sprites, map_store)
	var cart = B4Cart.load_file("res://carts/giraffe.b4")
	cart.apply_assets(sprites, map_store, palette)
	var nz1 = 0
	for b in sprites.get_sprite_data(1):
		if b != 0: nz1 += 1
	var nz2 = 0
	for b in sprites.get_sprite_data(2):
		if b != 0: nz2 += 1
	print("sprite1 nonzero=", nz1, " sprite2 nonzero=", nz2)
	print("map(0,0)=", map_store.get_cell(0,0), " map(1,0)=", map_store.get_cell(1,0))
	cart.run_code(vm)
	print("I=", vm._gr("I"), " U=", vm._gr("U"), " R=", vm._gr("R"), " X=", vm._gr("X"), " Y=", vm._gr("Y"))
	print("HERE=", vm.here(), " anim=", gm.animating)
	# dump first bytes of :R
	var r = vm._gr("R")
	var toks = []
	for i in range(r, r+40):
		toks.append(vm.dis(vm.ram[i]))
	print("R dis: ", " ".join(toks))
	gm.set_key_bits(2)
	gm.force_frames(5)
	print("after frames X=", vm._gr("X"), " Y=", vm._gr("Y"), " tick=", gm.frame_count)
	canvas.save_png("/workspace/b4-godot-dig/giraffe-frame.png")
	# count non-bg pixels
	var bg = 0
	var other = 0
	for y in range(200):
		for x in range(320):
			var c = canvas.image.get_pixel(x,y)
			if abs(c.r-29/255.0)<0.02 and abs(c.g-43/255.0)<0.02 and abs(c.b-83/255.0)<0.02:
				bg += 1
			else:
				other += 1
	print("bg=", bg, " other=", other)
	quit()
