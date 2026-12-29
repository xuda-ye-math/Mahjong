extends Node
const BG := ["lounge","rain_room","tsukimi","winter","summer","sakura","noel","matsuri"]
const MARK := ["lounge","ginkgo","moon_wave","plum","koi","sakura","noel","matsuri"]
const TITLES := ["午夜黑胶","雨夜银杏","月见居酒屋","雪夜白梅","夏祭金鱼","花见春宵","圣诞炉火","神社夜祭"]
const TINT := [Color(1.23,.83,.78),Color.WHITE,Color(1.12,.94,.91),Color(1.18,.75,1.56),Color(.86,1.09,1.24),Color(1.93,.73,1.14),Color(.95,.92,.76),Color(2.21,.62,.59)]
var table
var board
var room
var backing
var bar := HBoxContainer.new()
var hd := true
var choice := 3
var blocks:ArrayMesh
var full := false
var moving := true
var base: Dictionary
var original_hand: Array
var buttons: Array = []
func _ready() -> void:
	GameSession.is_lan_match = false
	GameSession.is_training_mode = false
	table = preload("res://src/scenes/table_scene.tscn").instantiate()
	table.lab_mode = true
	add_child(table)
	table.set_process(false)
	if is_instance_valid(table._opening): table._opening.finish()
	table.engine.start_match(RulesConfig.new(),5248)
	table._refresh_all()
	table._busy_waiting = false
	original_hand = table.engine.hands[0].duplicate()
	board = table._table_3d
	base = board._last_state.duplicate(true)
	var shield := Control.new()
	shield.size = Vector2(960,540)
	add_child(shield)
	bar.theme = I18n.get_theme()
	bar.position = Vector2(97,423)
	bar.add_theme_constant_override("separation",3)
	add_child(bar)
	for i in 14:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(60 if i<8 else 44,29)
		b.add_theme_font_size_override("font_size",12)
		b.pressed.connect(action.bind(i))
		buttons.append(b)
		bar.add_child(b)
	update_view()
	if "--art-check" in OS.get_cmdline_user_args(): verify.call_deferred()

var sample
var pond
var detail
var muted := false
var crisp:bool=Settings.crisp_discard
var sequence := 0
func clear_sample() -> void:
	if is_instance_valid(sample):
		sample.queue_free()
		sample=null

func strike(tid:int=-1) -> void:
	clear_sample()
	var view=board._active_view
	sample=preload("res://src/ui/landing_sample.gd").new()
	view._world.add_child(sample)
	sample.setup(view,choice,hd,full,original_hand[-1] if tid<0 else tid,sequence,muted)
	sample.crisp=crisp
	if is_instance_valid(pond): sample.touched.connect(pond.startle)
	if is_instance_valid(detail): sample.touched.connect(detail.impact)
	sequence+=1

func update_view() -> void:
	clear_sample()
	if is_instance_valid(detail):
		detail.queue_free()
		detail=null
	if is_instance_valid(pond):
		pond.queue_free()
		pond=null
	board._apply_table_style("hd" if hd else "pixel")
	var v = board._active_view
	if is_instance_valid(backing):
		backing.get_parent().remove_child(backing)
		backing.queue_free()
		backing=null
	if is_instance_valid(room):
		room.get_parent().remove_child(room)
		room.queue_free()
	if hd: v._bar.hide()
	else: v._room.hide()
	v._camera.fov = 39.5
	room = preload("res://src/ui/art_weather.gd").new()
	room.kind = choice
	room.rich = hd
	room.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.texture = load("res://assets/ui/match/"+BG[choice]+".png")
	room.size = Vector2(960,540)
	if choice >= 5:
		room.size.y = 562
		room.position.y = -22
	if choice == 2:
		room.size.y = 566
		room.position.y = -26
	if choice == 1:
		room.size.y = 608
		room.position.y = -64
	room.show_behind_parent = true
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.modulate = Color(.72,.74,.78) if choice==0 else Color(.91,.92,.96)
	room.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR if hd else CanvasItem.TEXTURE_FILTER_NEAREST
	v.add_child(room)
	if not hd:
		backing = TextureRect.new()
		backing.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		backing.texture = room.texture
		backing.size = room.size
		backing.position = room.position
		backing.modulate = room.modulate
		backing.show_behind_parent = true
		backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backing.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var shader := ShaderMaterial.new()
		shader.shader = preload("res://src/ui/art_pixel.gdshader")
		backing.material = shader
		v.add_child(backing)
		v.move_child(backing,0)
		room.texture = null
		room.modulate = Color.WHITE
	room.set_process(moving)
	var mat = v._bar_felt if hd else v._night_felt
	mat.set_shader_parameter("foil" if hd else "stitch",load("res://src/ui/"+MARK[choice]+".svg"))
	if hd and choice in [1,3]: mat.set_shader_parameter("foil",preload("res://src/ui/ginkgo_hd.svg") if choice==1 else preload("res://src/ui/plum_hd.svg"))
	mat.set_shader_parameter("dye",TINT[choice])
	var rim:=ShaderMaterial.new()
	rim.shader=preload("res://src/ui/edge_gallery.gdshader")
	rim.set_shader_parameter("theme",choice)
	rim.set_shader_parameter("pixels",not hd)
	var frame = v._rail if hd else v._wood_node
	if choice==4 and blocks==null: blocks=preload("res://src/ui/stonework.gd").build(v)
	if hd:
		frame.mesh=blocks if choice==4 else Table3DViewHD._shared_wood_mesh
		frame.visible=choice!=6
		v._tube.visible=choice!=6
		frame.material_override=rim
	else:
		frame.mesh=blocks if choice==4 else Table3DViewPixel._shared_wood_mesh
		if choice==4:
			frame.material_override=rim
		else:
			var old:StandardMaterial3D=Table3DViewPixel._shared_wood_mat.duplicate()
			old.albedo_color=Color(["f0ede8","e4eedc","ffe4c1","cfddff","ffffff","ffdbe9","fff2d5","ffc7b6"][choice])
			frame.material_override=old
	table._player_hand_layer.position.y=429 if hd and choice==6 else 466
	v._neon_tube_mat.vertex_color_use_as_albedo=false
	v._neon_tube_mat.albedo_color=Color(["b68b50","806741","b68348","87a6be","91c5c2","bd9089","416450","cd953e"][choice])
	frame.set_meta("art_tint",v._neon_tube_mat.albedo_color)
	bar.position.y=386 if hd and choice==6 else 423
	if hd:
		v._cloth.material_override=mat
		v._bar_wood.set_shader_parameter("timber",Color(["472b23","352621","49261b","212535","133334","4a2a36","342322","4d1919"][choice]))
		v._bar_wood.set_shader_parameter("metal",Color("a5caca" if choice in [3,4] else "ba955c"))
		if choice==4:
			pond=preload("res://src/ui/pond.gd").new()
			v._world.add_child(pond)
			pond.setup(v)
			pond.set_process(moving)
		else:
			detail=preload("res://src/ui/hd_details.gd").new()
			v._world.add_child(detail)
			detail.setup(v,choice)
			detail.set_process(moving)
	refresh_bar()

func refresh_bar() -> void:
	var names = TITLES.duplicate()
	names.append_array(["高清" if hd else "像素","清空" if full else "中盘","静止" if moving else "动态","隐藏 H","退出","利落 C" if crisp else "柔和 C"])
	for i in 14:
		buttons[i].text = names[i]
		buttons[i].modulate = Color(1,.78,.43) if i==choice else Color.WHITE

func action(i: int) -> void:
	if i<8:
		choice=i
		update_view()
	elif i==8:
		hd=not hd
		update_view()
	elif i==9:
		clear_sample()
		full=not full
		var state=base.duplicate(true)
		if full:
			var taken := {}
			for hand in table.engine.hands:
				for tid in hand: taken[tid]=true
			for tid in table.engine.dead_wall: taken[tid]=true
			var n := 0
			for k in 136:
				var id := (k*37+9)%136
				if taken.has(id): continue
				state.discards[n%4].append({"tile_id":id})
				n+=1
				if n==24: break
			state.wall_remaining-=24
		board.sync_from_state(state)
		board._active_view._camera.fov=39.5
	elif i==10:
		moving=not moving
		room.set_process(moving)
		if is_instance_valid(pond): pond.set_process(moving)
		if is_instance_valid(detail): detail.set_process(moving)
	elif i==11: bar.visible=not bar.visible
	elif i==13:
		crisp=not crisp
		if is_instance_valid(sample): sequence=maxi(0,sequence-1)
	else: get_tree().quit()
	refresh_bar()

func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		for id in table._hand_buttons:
			if table._hand_buttons[id].get_global_rect().has_point(e.position):
				strike(int(id))
				get_viewport().set_input_as_handled()
				return
	if not e is InputEventKey or not e.pressed or e.echo: return
	get_viewport().set_input_as_handled()
	if e.keycode>=KEY_1 and e.keycode<=KEY_8: action(e.keycode-KEY_1)
	match e.keycode:
		KEY_LEFT: action((choice+7)%8)
		KEY_RIGHT: action((choice+1)%8)
		KEY_TAB: action(8)
		KEY_R: action(9)
		KEY_SPACE: action(10)
		KEY_H: action(11)
		KEY_ENTER,KEY_KP_ENTER: strike()
		KEY_C: action(13)
		KEY_M: muted=not muted
		KEY_BACKSPACE: clear_sample()
		KEY_ESCAPE: action(12)

func verify() -> void:
	for i in 8:
		action(i)
		for j in 2:
			action(8)
			action(9)
			await get_tree().process_frame
			if hd and choice!=4: assert(board._active_view._cloth.material_override==board._active_view._bar_felt)
			assert(room.visible and (room.texture != null if hd else backing.texture != null))
			assert(board._active_view._river_tiles.size()==(24 if full else 0))
			assert(table.engine.hands[0]==original_hand and not table._result_overlay.visible)
			action(10)
			action(11)
			strike()
			assert(sample.voice.stream != null)
			assert(sample.crisp==crisp)
			action(13)
			strike()
			assert(sample.crisp==crisp)
			action(13)
			sample._process(.18)
			assert(sample.hit and sample.fx.visible)
			if hd and choice!=4:
				assert(is_instance_valid(detail))
				detail.set_process(true)
				detail.impact(Vector3(0,0,2.33))
				for step in 450: detail._process(.05)
				assert(detail.since>22.)
				if choice==6:
					assert(detail.cars.size()==3 and not board._active_view._rail.visible and not board._active_view._tube.visible)
					var cam=board._active_view._camera
					var factor:float=540./board._active_view._viewport.size.y
					var inner:float=cam.unproject_position(Vector3(0,.07,detail.FRONT-.16)).y*factor
					var outer:float=cam.unproject_position(Vector3(0,.02,detail.FRONT+.22)).y*factor
					var bottom:=0.
					for b in table._hand_buttons.values(): bottom=maxf(bottom,b.get_global_rect().end.y)
					print("FRONT ",inner," ",outer," HAND ",bottom)
					assert(inner>=bottom and outer<=540.)
					var curve_length:float=detail.LOOP
					var begin:Vector3=detail.route(0.)
					assert(begin.distance_to(detail.route(curve_length))<.0001)
					var minimum:=1.
					var maximum:=0.
					for q in 1200:
						var d:=curve_length*q/1200.
						var transform_a:Transform3D=detail.frame_at(d,.155)
						var transform_b:Transform3D=detail.frame_at(d-.67,.155)
						var gap:=transform_a.origin.distance_to(transform_b.origin)
						minimum=minf(minimum,gap)
						maximum=maxf(maximum,gap)
						assert(transform_a.basis.is_conformal() and transform_a.is_finite())
						assert(detail.route(d).distance_to(detail.route(d+.01))<.0101)
					assert(minimum>.61 and maximum<.68)
					print("TRACK PASS ",curve_length/detail.RATE," spacing ",minimum," ",maximum)
			if not hd: assert(detail==null and pond==null)
			if hd and choice==4:
				assert(pond.swimmers.size()==4)
				pond.set_process(true)
				pond.startle(pond.swimmers[0].root.position)
				assert(pond.scares>0)
				var travel := [0.,0.,0.,0.]
				for step in 6000:
					var old := []
					for f in pond.swimmers: old.append(f.p)
					pond._process(.02)
					for k in 4:
						var at:Vector2=pond.swimmers[k].p
						assert(at.is_finite() and at.length()<4.45)
						travel[k]+=at.distance_to(old[k])
					assert(pond.ripples.size()<=2 and pond.bubbles.size()<=3)
				print("TRAVEL ",travel)
				assert(travel.min()>12.)
				assert(pond.visits>0)
				assert(pond.waves>=6 and pond.waves<=11)
				print("WAVES ",pond.waves)
				print("POND ",pond.visits," ",pond.scares)
			sample._process(1.3)
			assert(not sample.fx.visible)
			clear_sample()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(bar.size.x<870)
	table.queue_free()
	await get_tree().create_timer(.4).timeout
	print("ARTLAB PASS ",bar.size)
	get_tree().quit()
