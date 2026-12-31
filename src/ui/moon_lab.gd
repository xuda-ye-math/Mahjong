extends "res://src/ui/art_lab.gd"

var glass: ShaderMaterial
var sky_mat: ShaderMaterial
var reflection: SubViewport
const RIPPLE_LIMIT := 32
const RIPPLE_LIFE := 1.95
var ripples:=PackedVector4Array()
var ripple_count:=0
var elapsed := 0.0
var petals: Array[MeshInstance3D] = []


var standalone:=false
var moon:=false
var moon_button:Button
var mirror_surface:MeshInstance3D
var previous_material:Material

func _ready():
	standalone=scene_file_path=="res://MoonLab.tscn"
	moon=standalone
	super()
	if standalone:
		for i in 8: buttons[i].hide()
		buttons[3].show()
		buttons[3].disabled=true
		bar.position=Vector2(302,423)
	else:
		moon_button=Button.new()
		moon_button.text="镜花水月"
		moon_button.focus_mode=Control.FOCUS_NONE
		moon_button.pressed.connect(select_moon)
		bar.add_child(moon_button)
		bar.move_child(moon_button,8)
		bar.add_theme_constant_override("separation",2)
		for b in bar.get_children():
			b.add_theme_font_size_override("font_size",11)
			b.custom_minimum_size=Vector2(55 if b.get_index()<9 else 41,29)
		bar.position.x=100
		refresh_bar()
	if "--moon-test" in OS.get_cmdline_user_args(): check_moon.call_deferred()

func select_moon():
	moon=true
	choice=3
	update_view()

func _input(e:InputEvent):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_9,KEY_LEFT,KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		if standalone: return
		var idx:int=8 if moon else choice
		if e.keycode==KEY_9: idx=8
		else: idx=(idx+(1 if e.keycode==KEY_RIGHT else 8))%9
		if idx==8: select_moon()
		else: action(idx)
		return
	super(e)

func refresh_bar():
	super()
	if standalone: buttons[3].text="镜花水月"
	elif is_instance_valid(moon_button):
		moon_button.modulate=Color(1,.78,.43) if moon else Color.WHITE
		if moon: buttons[3].modulate=Color.WHITE

func action(i:int):
	if i<8:
		if standalone: return
		moon=false
	super(i)
	if moon and i==9: mark_tiles()
	if moon and i==10: room.set_process(false)

func mark_tiles():
	var v=board._active_view
	for node in v._world.find_children("*","MeshInstance3D",true,false):
		if node.mesh==v._tile_mesh: node.set_layer_mask_value(18,true)

func update_view():
	if is_instance_valid(reflection):
		if is_instance_valid(mirror_surface): mirror_surface.material_override=previous_material
		for leaf in petals: leaf.queue_free()
		petals.clear()
		glass=null
		sky_mat=null
		reflection.render_target_update_mode=SubViewport.UPDATE_DISABLED
		reflection.queue_free()
		reflection=null
	super()
	if not moon: return
	var v=board._active_view
	if is_instance_valid(detail):
		detail.queue_free()
		detail=null
	room.set_process(false)
	room.modulate=Color(.79,.84,.94)
	room.kind=2
	room.queue_redraw()
	sky_mat=ShaderMaterial.new()
	sky_mat.shader=preload("res://src/ui/moon_window.gdshader")
	sky_mat.set_shader_parameter("pixel",not hd)
	if hd: room.material=sky_mat
	else: backing.material=sky_mat
	var rail=v._rail if hd else v._wood_node
	var lacquer=StandardMaterial3D.new()
	lacquer.albedo_color=Color("1c2739")
	lacquer.metallic=.42
	lacquer.roughness=.29
	rail.material_override=lacquer
	v._neon_tube_mat.albedo_color=Color("a39b82")
	reflection=SubViewport.new()
	reflection.transparent_bg=true
	reflection.size=Vector2i(960,540) if hd else Vector2i(240,135)
	reflection.world_3d=v._viewport.world_3d
	reflection.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	v._viewport.add_child(reflection)
	var cam=Camera3D.new()
	reflection.add_child(cam)
	var source:Camera3D=v._camera
	cam.fov=source.fov
	cam.keep_aspect=source.keep_aspect
	cam.cull_mask=1<<17
	var mirror=Basis(Vector3.RIGHT,Vector3.DOWN,Vector3.BACK)
	cam.global_transform=Transform3D(mirror*source.global_basis*mirror,mirror*source.global_position)
	cam.current=true
	mark_tiles()
	glass=ShaderMaterial.new()
	glass.shader=preload("res://src/ui/moon_glass.gdshader")
	glass.set_shader_parameter("sky",preload("res://assets/ui/match/winter.png"))
	glass.set_shader_parameter("tiles",reflection.get_texture())
	glass.set_shader_parameter("pixel",not hd)
	var surface=v._cloth if hd else v._felt_node
	mirror_surface=surface
	previous_material=surface.material_override
	surface.material_override=glass
	reset_petals(v)
	ripples.resize(RIPPLE_LIMIT)
	ripple_count=0
	glass.set_shader_parameter("ripple_count",0)

func strike(tid:int=-1):
	if not moon:
		super(tid)
		return
	choice=4
	super(tid)
	choice=3
	sample.tile.set_layer_mask_value(18,true)
	sample.fx.layers=0
	for grain in sample.grains: grain.layers=0
	sample.quiet=true
	sample.voice.stream=load("res://assets/moon/%s%d.wav"%["snap" if crisp else "clack",sample.sample_id])
	sample.touched.connect(on_touch)

func on_touch(point:Vector3):
	add_ripple(point)
	if not muted and Settings.sound_enabled and Settings.sound_volume>.001:
		sample.voice.volume_db=linear_to_db(Settings.sound_volume)
		sample.voice.play()

func add_ripple(point:Vector3):
	if ripple_count>=RIPPLE_LIMIT: return
	ripples[ripple_count]=Vector4(point.x,point.z,0.,0.)
	ripple_count+=1
	advance_ripples(0.)

func advance_ripples(dt:float):
	if ripple_count==0: return
	var kept:=0
	for i in ripple_count:
		var pulse:=ripples[i]
		pulse.z+=dt
		if pulse.z>=RIPPLE_LIFE: continue
		pulse.w=smoothstep(0.,.09,pulse.z)*(1.-smoothstep(.2,RIPPLE_LIFE,pulse.z))
		ripples[kept]=pulse
		kept+=1
	ripple_count=kept
	glass.set_shader_parameter("ripples",ripples)
	glass.set_shader_parameter("ripple_count",kept)


func _process(delta):
	if glass==null: return
	if moving: elapsed+=delta
	advance_ripples(delta)
	glass.set_shader_parameter("clock",elapsed)
	sky_mat.set_shader_parameter("clock",elapsed)
	update_petals()

func check_moon():
	for i in 2:
		action(9)
		action(13)
		strike()
		assert(sample.voice.stream!=null)
		for j in 25: await get_tree().process_frame
		assert(ripple_count>0)
		var count=0
		for node in board._active_view._world.find_children("*","MeshInstance3D",true,false):
			if node.get_layer_mask_value(18): count+=1
		print("Mirror tiles ",count)
		action(8)
	clear_sample()
	for j in 100: await get_tree().process_frame
	get_tree().quit()

func reset_petals(view):
	for leaf in petals: leaf.queue_free()
	petals.clear()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(.16,.16)
	for i in (6 if hd else 4):
		var leaf:=MeshInstance3D.new()
		leaf.mesh=plane
		leaf.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://src/ui/moon_petal.gdshader")
		mat.set_shader_parameter("pixel",not hd)
		leaf.material_override=mat
		view._world.add_child(leaf)
		petals.append(leaf)
	update_petals()

func update_petals():
	for i in petals.size():
		var leaf:=petals[i]
		var cycle:=19.0+i*.41
		var time:float=elapsed+[.5,10.,5.7,15.,3.1,12.4][i]
		var lap:=floorf(time/cycle)
		var t:=fmod(time,cycle)
		var seed:=fposmod(.618*lap+.379*i+.19,1.)
		var phase:=TAU*seed
		var air:=3.1+.9*seed
		var drift:=t-air
		var sinking:=smoothstep(9.+seed*2.,12.+seed*2.,drift)
		leaf.visible=sinking<1.
		if not leaf.visible: continue
		var side:=1. if i%2==0 else -1.
		var f:=clampf(-drift/air,0.,1.)
		var pos:=Vector2(side*(2.54+.85*seed),-2.6+3.55*fposmod(seed+.26*i,1.))
		pos+=Vector2(f*(.78+.52*sin(t*2.4+phase)), -1.25*f)
		var afloat:=maxf(0.,drift)
		pos+=Vector2(.24*sin(afloat*.54+phase),afloat*.21+.17*sin(afloat*.86+phase))
		var lift:=0.
		var push:=Vector2.ZERO
		for j in ripple_count:
			var pulse:=ripples[j]
			var delta:=pos-Vector2(pulse.x,pulse.y)
			var wave:=delta.length()-pulse.z*3.75
			var h:=exp(-wave*wave*4.)*sin(wave*14.)*pulse.w*(1.-smoothstep(0.,.1,f))
			lift+=h
			push+=delta.normalized()*h
		lift=clampf(lift,-1.4,1.4)
		pos+=push.limit_length(1.4)*.052
		leaf.position=Vector3(pos.x,.015+3.8*f+.008*lift,pos.y+.15*sinking)
		leaf.rotation=Vector3(f*sin(t*3.+phase)*1.15+.12*lift,phase+.35*t+.42*sin(t*.71+phase),f*cos(t*2.1)*.86+sinking*.8)
		leaf.scale=Vector3.ONE*(.85+.36*seed)*(1.-.46*sinking)
		leaf.material_override.set_shader_parameter("depth_fade",sinking)
		leaf.material_override.set_shader_parameter("opacity",.88*smoothstep(0.,.4,t)*(1.-sinking))

func verify():
	await get_tree().process_frame
	assert(bar.position.x+bar.size.x<=960)
	for i in 2:
		moon_button.pressed.emit()
		await get_tree().process_frame
		assert(moon and petals.size()==(6 if hd else 4))
		action(9)
		strike()
		sample._process(.19)
		assert(sample.hit and sample.voice.stream.resource_path.begins_with("res://assets/moon/"))
		var old_ref=weakref(reflection)
		buttons[4].pressed.emit()
		await get_tree().process_frame
		assert(not moon and glass==null and petals.is_empty() and old_ref.get_ref()==null)
		assert(board._active_view._cloth.material_override==pond.glass if hd else board._active_view._felt_node.material_override==board._active_view._night_felt)
		action(8)
	print("NINE SWITCH PASS ",bar.size)
	await super()
