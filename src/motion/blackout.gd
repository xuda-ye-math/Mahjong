extends Control
## The live board remains under the scrim. The reveal uses a local 3D world,
## so its lights never alter the table or the next round.
signal ended
const DURATION := 3.60
const FONT = preload("res://settlement/fusion.ttf")
var elapsed := 0.0
var rate := 1.0
var cards: Array[MeshInstance3D] = []
var portrait := TextureRect.new()
var row := TextureRect.new()
var title := ""
var badge := ""
var name_text := ""
var cyan := Color("63f9ec")
var rose := Color("ff648b")
var cues := 0
var closed := false
var ordinary := false
var recording := false
var glints: Array[Texture2D] = []
var sound := AudioStreamPlayer.new()
var profile: CharacterProfile
var method := ""

static func ballast() -> AudioStreamWAV:
	# Short relay click and two decaying 120 Hz fluorescent ballast starts.
	var pcm := PackedByteArray()
	var rng := RandomNumberGenerator.new()
	rng.seed = 318
	for i in 15435:
		var s := i / 22050.0
		var v := 0.0
		for onset in [0.0, 0.225]:
			var t: float = s - onset
			if t >= 0.0:
				v += rng.randf_range(-0.39,0.39)*exp(-t*92.0) + 0.14*exp(-10*t)*tanh(3.0*sin(TAU*120.0*t))
		pcm.append(int(v*32767.0) & 255)
		pcm.append((int(v*32767.0) >> 8) & 255)
	return SfxManager._wrap_wav(pcm)

func start(view, data: Dictionary, prof: CharacterProfile, speed: float, simple: bool = false) -> void:
	ordinary = simple
	profile = prof
	rate = speed
	method = data.kind
	size = Vector2(960,540)
	z_index = 240
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	name_text = prof.get_display_name()
	title = data.get("special_name","")
	badge = data.rank
	if title == "":
		title = badge
		badge = data.method
	portrait.texture = prof.portrait_half if prof.portrait_half != null else prof.get_avatar("confident")
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.texture_filter = TEXTURE_FILTER_NEAREST
	portrait.size = Vector2(395,395)
	portrait.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(portrait)
	var vp := SubViewport.new()
	vp.size = Vector2i(1536,232)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node3D.new()
	vp.add_child(root)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = maxf(6.36, data.tiles.size()*0.44+0.35)
	camera.position = Vector3(0,7,2.8)
	root.add_child(camera)
	camera.look_at(Vector3(0,0.21,0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-62, -20, 0)
	light.light_energy = 1.25
	root.add_child(light)
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78,0.87,1)
	env.ambient_light_energy = 0.68
	camera.environment = env
	for j in data.tiles.size():
		if not ordinary: glints.append(load("res://settlement/tiles/"+str(data.tiles[j])+".webp"))
		var x: float = (j-(data.tiles.size()-1)*0.5)*0.434 + (0.10 if j == data.tiles.size()-1 else -0.05)
		var mi: MeshInstance3D = view._spawn_tile_3d(root,data.tiles[j],Vector3(x,0.29,0),Vector3(-90,0,0),j==data.tiles.size()-1,false)
		cards.append(mi)
	row.texture = vp.get_texture()
	row.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	row.size = Vector2(768,116)
	row.position = Vector2(96,378)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(row)
	add_child(sound)
	if not ordinary and Settings.sound_enabled and Settings.sound_volume > 0.001:
		sound.stream = ballast()
		sound.volume_db = linear_to_db(Settings.sound_volume)
	_update(0.0)

func _process(dt: float) -> void:
	if closed: return
	elapsed += dt * rate
	_update(elapsed)
	if elapsed >= (1.04 if ordinary else DURATION): finish()

func _update(t: float) -> void:
	if ordinary:
		portrait.hide()
		row.modulate.a = smoothstep(0.06,0.2,t)
		_roll(t,0.14)
		queue_redraw()
		return
	if t >= 0.18 and cues == 0:
		BgmManager.power_cut(true)
		SfxManager.play("clack",0.65,-3.0)
		cues = 1
	if t >= 0.83 and cues == 1:
		if sound.stream != null: sound.play()
		cues = 2
	if t >= 1.42 and cues == 2:
		SfxManager.play_voice(profile,method)
		cues = 3
	if t >= 2.45 and cues == 3:
		SfxManager.play("yakuman")
		cues = 4
	var reveal := smoothstep(1.17,1.70,t)
	portrait.position = Vector2(19-40*(1-reveal),34)
	portrait.modulate = Color(0.45+0.55*reveal,0.50+0.5*reveal,1,reveal)
	row.modulate = Color(1,1,1,smoothstep(1.53,1.94,t))
	_roll(t,1.88)

func _roll(t: float, onset: float) -> void:
	for j in cards.size():
		var tile := cards[j]
		var start := onset + j*0.029
		var k := smoothstep(start,start+0.18,t)
		tile.rotation.x = -PI*0.5*(1-k)
		tile.position.y = 0.29*cos(k*PI/2)+0.12*sin(k*PI/2)
		tile.position.z = 0.13*(1-k)
		if k >= 1.0 and not tile.has_meta("down"):
			tile.set_meta("down",true)
			if j%4==0: SfxManager.play("clack",0.97+j*0.006,-9.0)
	queue_redraw()

func tube(a: Vector2,b: Vector2,c: Color,energy: float) -> void:
	draw_line(a,b,Color("1d2033"),5)
	if energy <= 0: return
	for w in [15,8,4,1]:
		draw_line(a,b,Color(c.lightened(0.6 if w==1 else 0.0),energy*(0.065 if w>4 else 0.94)),w)

func _draw() -> void:
	var t := elapsed
	if ordinary:
		draw_rect(Rect2(0,376,960,164),Color(0.012,0.024,0.066,0.89*smoothstep(0.02,0.17,t)))
		tube(Vector2(86,485),Vector2(874,485),cyan,smoothstep(0.08,0.5,t))
		return
	if t < 0.16: return
	var dark := smoothstep(0.16,0.205,t)
	draw_rect(Rect2(0,0,960,540),Color(0.012,0.016,0.048,dark*(0.967-0.07*smoothstep(1.22,1.8,t))))
	# Cold, low-level reflections travel briefly across the winning hand.
	var glimmer := smoothstep(0.19,0.36,t)*(1.0-smoothstep(1.10,1.56,t))
	for i in glints.size():
		var x := 480.0 + (i-glints.size()/2.0)*43.0
		var strength := exp(-pow((i-((t-0.25)*17.0))/2.4,2.0))
		draw_texture_rect(glints[i],Rect2(x,413,41,57),false,Color(0.40,0.74,0.88,glimmer*(0.09+strength*0.17)))
		draw_rect(Rect2(x+2,414,37,1),Color(cyan,glimmer*(0.12+0.32*strength)))
	if t < 0.69: return
	for j in 5:
		var on := smoothstep(0.81+j*0.105,0.96+j*0.105,t)
		if j==0 and t>0.96 and t<1.055: on *= 0.21
		tube(Vector2(42+j*177,38),Vector2(211+j*177,38),cyan if j<3 else rose,on)
		tube(Vector2(42+j*177,502),Vector2(211+j*177,502),rose if j<3 else cyan,on)
	for j in 9:
		var x := 87+j*38
		var a := smoothstep(1.03+j*0.04,1.3+j*0.04,t)
		tube(Vector2(x,75),Vector2(x-92,356),Color(rose,1),0.34*a)
	var show := smoothstep(1.38,1.81,t)
	var gold := Color("ffe6ad")
	draw_string(FONT,Vector2(439,145),name_text,HORIZONTAL_ALIGNMENT_LEFT,452,25,Color(cyan,show))
	draw_line(Vector2(440,165),Vector2(440+422*show,165),Color(cyan,show),2)
	var scale_in := smoothstep(2.24,2.51,t)
	var fs := 74
	while fs > 20 and FONT.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>454: fs-=2
	draw_string(FONT,Vector2(436,256+12*(1-scale_in)),title,HORIZONTAL_ALIGNMENT_LEFT,460,fs,Color(gold,scale_in))
	draw_string(FONT,Vector2(442,323),badge,HORIZONTAL_ALIGNMENT_LEFT,435,38,Color(rose,smoothstep(1.81,2.07,t)))
	if not recording: draw_string(FONT,Vector2(825,527),"ESC  ››",HORIZONTAL_ALIGNMENT_LEFT,100,13,Color(1,1,1,0.55))

func _input(event: InputEvent) -> void:
	if ordinary: return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ESCAPE,KEY_ENTER]:
		get_viewport().set_input_as_handled()
		finish()

func finish() -> void:
	if closed: return
	closed = true
	sound.stop()
	if not ordinary: BgmManager.power_cut(false)
	hide()
	ended.emit()
	queue_free()

func _exit_tree() -> void:
	if not closed and not ordinary: BgmManager.power_cut(false)
