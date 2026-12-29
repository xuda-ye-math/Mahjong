extends Node3D
signal touched(point:Vector3)
var age := -.165
var kind := 0
var hit := false
var tile: MeshInstance3D
var fx := MeshInstance3D.new()
var mat := ShaderMaterial.new()
var grains: Array[MeshInstance3D] = []
var sample_id := 0
var quiet := false
var crisp:bool=Settings.crisp_discard
var voice := AudioStreamPlayer.new()

func setup(view, theme_id:int, hd:bool, mid:bool, tid:int, variation:int, mute:bool, live:bool=false) -> void:
	kind=theme_id
	sample_id=variation%3
	quiet=mute
	position=Vector3(.22,0,2.94 if mid else 2.33)
	if live:
		# The match already owns the tile. Only draw the contact effect.
		tile=MeshInstance3D.new()
		add_child(tile)
		age=0.
	else: tile=view._spawn_tile_3d(self,MahjongTile.code_of(tid,true),Vector3(0,.125,0),Vector3.ZERO)
	var patch:=PlaneMesh.new()
	patch.size=Vector2(2.4,2.4)
	if kind==3:
		patch.subdivide_width=95
		patch.subdivide_depth=95
	fx.mesh=patch
	mat.shader=preload("res://src/ui/touch.gdshader")
	mat.set_shader_parameter("pixel",not hd)
	mat.set_shader_parameter("kind",kind)
	fx.material_override=mat
	fx.position.y=.009
	fx.visible=false
	add_child(fx)
	add_child(voice)
	voice.stream=load("res://assets/impacts/i%d%d.wav"%[kind,sample_id])
	var granule:=BoxMesh.new()
	granule.size=Vector3.ONE
	var tint:=StandardMaterial3D.new()
	tint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color=Color("#e1efff") if kind==3 else Color("#91bbb9")
	if kind>=5: tint.albedo_color=Color(["#f8b7c8","#ffeac1","#ffc55b"][kind-5])
	if kind==5: granule.size=Vector3(1.65,.35,.91)
	if kind==7: granule.size=Vector3(.72,.34,1.94)
	granule.material=tint
	for i in range([0,5,0,14,3,7,6,9][kind]):
		var g:=MeshInstance3D.new()
		g.mesh=granule
		g.hide()
		add_child(g)
		grains.append(g)
	_process(0)

func _process(delta:float) -> void:
	age+=delta
	if age<0:
		var u:=clampf(1.+age/.165,0.,1.)
		tile.position=Vector3(0,.125+.56*(1.-u*u),.39*(1.-u)*(1.-u))
		tile.rotation.x=-.17*(1.-u)
		return
	if not hit:
		hit=true
		fx.show()
		touched.emit(position)
		if not quiet and Settings.sound_enabled and Settings.sound_volume>.001:
			if kind!=3:
				var gain:float=[-3.,-9.,-3.,-13.,-3.,-6.,-6.,-4.][kind]
				if kind==1 and crisp: gain=-11.5
				SfxManager.play("snap" if crisp else "clack",.99+.01*sample_id,gain)
			voice.volume_db=linear_to_db(Settings.sound_volume)
			voice.play()
	var t:=age
	var displacement:=.026*absf(sin(t*42.))*exp(-t*18.)
	if kind==3: displacement=-.024*sin(minf(t/.09,1.)*PI*.5)*(1.-smoothstep(.2,.82,t))
	if kind==4: displacement=-.018*sin(39.*t)*exp(-t*12.)
	tile.position=Vector3(0,.125+displacement,0)
	tile.rotation.x=0
	mat.set_shader_parameter("age",t)
	for i in grains.size():
		var g:=grains[i]
		var a:=i*2.4+.38*sample_id
		var u:=t/((.35 if kind>=5 else .14)+.023*(i%6))
		g.visible=u<1.
		if g.visible:
			if kind>=5: g.rotation=Vector3(u*5.,a+u*3.,u*2.)
			var d:=Vector2.from_angle(a)
			var radius:=minf(.21/maxf(.001,absf(d.x)),.29/maxf(.001,absf(d.y)))+u*(.078+.037*(i%5))
			g.position=Vector3(d.x*radius,.019+(.29+.07*(i%4))*u*(1.-u),d.y*radius)
			g.scale=Vector3.ONE*(.018+.007*(i%3))*(1.-u*u)
	if age>1.2:
		fx.hide()
		tile.position=Vector3(0,.125,0)
		set_process(false)
