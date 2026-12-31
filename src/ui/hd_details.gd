extends Node3D

var mode:int
var cloth:ShaderMaterial
var elapsed:=0.
var since:=100.
var cars:Array[Node3D]=[]
var wheelsets:Array[Node3D]=[]
var deck:Node3D
var arm:Node3D
var pieces:Array[Node3D]=[]
var surfaces:Dictionary={}
const GOLD:="#ce9856"
const COAL:="#191a21"
const RED:="#a82e25"
const PINE:="#184538"
const ICE:="#e3ecff"

func group(parent:Node,at:Vector3)->Node3D:
	var n:=Node3D.new()
	parent.add_child(n)
	n.position=at
	return n

func solid(parent:Node,shape:Mesh,at:Vector3,hex:String)->MeshInstance3D:
	if not surfaces.has(hex):
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color(hex)
		material.roughness=.44
		if hex==GOLD: material.metallic=.26
		if hex=="#ffdc84":
			material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		surfaces[hex]=material
	var m:=MeshInstance3D.new()
	m.mesh=shape
	m.material_override=surfaces[hex]
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	m.position=at
	return m

func box(parent:Node,at:Vector3,sz:Vector3,col:String)->Node3D:
	var mesh:=BoxMesh.new()
	mesh.size=sz
	return solid(parent,mesh,at,col)

func cylinder(parent:Node,at:Vector3,r:float,h:float,col:String,top:float=-1.)->Node3D:
	var mesh:=CylinderMesh.new()
	mesh.radial_segments=32 if r>.25 else 12
	mesh.rings=1
	mesh.top_radius=r if top<0 else top
	mesh.bottom_radius=r
	mesh.height=h
	return solid(parent,mesh,at,col)

func ring(parent:Node,at:Vector3,r:float,line:float,col:String)->Node3D:
	var mesh:=TorusMesh.new()
	mesh.inner_radius=r-line
	mesh.outer_radius=r+line
	mesh.rings=48
	mesh.ring_segments=6
	return solid(parent,mesh,at,col)

func record() -> void:
	deck=group(self,Vector3(-3.69,.028,-3.67))
	cylinder(deck,Vector3.ZERO,.59,.026,COAL)
	for i in 7: ring(deck,Vector3(0,.015,0),.27+.045*i,.004,"#47414a")
	cylinder(deck,Vector3(0,.02,0),.197,.012,RED)
	ring(deck,Vector3(0,.028,0),.167,.007,GOLD)
	cylinder(deck,Vector3(.12,.029,0),.024,.005,"#ffdc84")
	cylinder(deck,Vector3(0,.035,0),.032,.022,GOLD)
	arm=group(self,deck.position+Vector3(.61,.05,-.44))
	cylinder(arm,Vector3.ZERO,.074,.06,GOLD)
	box(arm,Vector3(-.135,.04,.276),Vector3(.035,.027,.627),GOLD).rotation.y=-.455
	box(arm,Vector3(-.277,.024,.547),Vector3(.08,.06,.137),"#d8c4a8").rotation.y=-.455

const WR := 5.23
const BACK := -5.23
const FRONT := 5.15
const TURN := 1.12
const LONG := FRONT-BACK-2.*TURN
const ACROSS := 2.*(WR-TURN)
const QUARTER := PI*.5*TURN
const LOOP := 2.*(LONG+ACROSS)+TAU*TURN
const RATE := 1.52

# Parametrized by distance so the wheels and wagons share the same speed.
func route(distance:float)->Vector3:
	var d:=fposmod(distance,LOOP)
	var pt:=Vector2(-WR,BACK+TURN)
	var tangent:=Vector2.DOWN
	for run in [LONG,ACROSS,LONG,ACROSS]:
		if d<=run:
			pt+=tangent*d
			break
		pt+=tangent*float(run)
		d-=run
		var normal:=Vector2(tangent.y,-tangent.x)
		var angle:=minf(d,QUARTER)/TURN
		pt+=TURN*(tangent*sin(angle)+normal*(1.-cos(angle)))
		if d<=QUARTER: break
		tangent=normal
		d-=QUARTER
	return Vector3(pt.x,0,pt.y)

func frame_at(d:float,span:float=.045)->Transform3D:
	var nose:=route(d+span)
	var rear:=route(d-span)
	var front:=(nose-rear).normalized()
	return Transform3D(Basis(Vector3.UP.cross(front),Vector3.UP,front),(nose+rear)*.5)

var steam:Array[Node3D]=[]
var finishes:Array[ShaderMaterial]=[]
var beam:OmniLight3D
func finish(layer:int)->ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=preload("res://src/ui/old_station.gdshader")
	m.set_shader_parameter("layer",layer)
	finishes.append(m)
	return m

func ballast(track:Node)->void:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path:=[Vector2(-.255,-.14),Vector2(-.255,-.063),Vector2(-.206,-.043),Vector2(.206,-.043),Vector2(.255,-.063),Vector2(.255,-.14)]
	for i in 512:
		for j in 5:
			for c in [0,1,2,2,1,3]:
				var u:float=LOOP*(i+c%2)/512.
				var pt:Vector2=path[j+(1 if c>1 else 0)]
				st.set_uv(Vector2(u,.5+pt.x/.51))
				st.add_vertex(frame_at(u)*Vector3(pt.x,pt.y,0))
	st.generate_normals()
	var base:=MeshInstance3D.new()
	base.mesh=st.commit()
	base.material_override=finish(0)
	track.add_child(base)

func station(arch:Node3D)->void:
	for x in [-.26,.26]:
		for i in 6:
			var p:=Vector3(x,.043+i*.084,0)
			box(arch,p,Vector3(.121,.081,.42),["#624035","#83533f","#764431"][i%3])
			box(arch,p+Vector3(0,.002,.218),Vector3(.11,.074,.027),"#a07557")
		for z in [-.218,.218]:
			box(arch,Vector3(x,.36,z),Vector3(.068,.122,.072),"#ffdc84")
			box(arch,Vector3(x,.433,z),Vector3(.096,.026,.098),COAL)
		var roof:=box(arch,Vector3(x*.72,.65,0),Vector3(.413,.059,.578),"#493831")
		roof.rotation.z=-signf(x)*.39
		var snow:=box(arch,roof.position+Vector3(0,.038,0),Vector3(.422,.036,.59),ICE)
		snow.rotation.z=roof.rotation.z
		for j in 5:
			cylinder(arch,Vector3(x*1.41,.533,j*.115-.24),.004,.068+.042*sin(float(j)),ICE,.024)
	box(arch,Vector3(0,.539,0),Vector3(.65,.069,.496),"#72382a")
	box(arch,Vector3(0,.586,.255),Vector3(.257,.105,.032),"#23342d")
	for i in [-1,0,1]:
		cylinder(arch,Vector3(i*.065,.588,.275),.016,.016,GOLD).rotation.x=PI*.5

func engine_details(car:Node3D)->void:
	for z in [.016,.165]:
		ring(car,Vector3(0,.247,z),.122,.008,GOLD).rotation.x=PI*.5
	for x in [-.14,.14]:
		box(car,Vector3(x,.339,-.16),Vector3(.016,.112,.014),COAL)
		box(car,Vector3(x,.265,-.16),Vector3(.015,.018,.22),GOLD)
		for z in [-.24,-.08,.08,.24]:
			cylinder(car,Vector3(x,.136,z),.009,.022,GOLD).rotation.z=PI*.5
		box(car,Vector3(x,.084,0),Vector3(.016,.019,.33),"#978264")
	box(car,Vector3(0,.109,.297),Vector3(.32,.039,.065),COAL)
	for j in [-1,1]:
		cylinder(car,Vector3(j*.094,.118,.337),.033,.033,GOLD).rotation.x=PI*.5
	beam=OmniLight3D.new()
	beam.light_color=Color("#ffc66a")
	beam.light_energy=.56
	beam.omni_range=.98
	car.add_child(beam)
	beam.position=Vector3(0,.3,.41)
	for i in 9:
		var m:=StandardMaterial3D.new()
		m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		var cloud:=MeshInstance3D.new()
		var sphere:=SphereMesh.new()
		sphere.radial_segments=12
		sphere.rings=6
		cloud.mesh=sphere
		cloud.material_override=m
		add_child(cloud)
		steam.append(cloud)

func drive(t:float)->void:
	var d:=t*RATE+2.83
	if is_instance_valid(_paint): _paint.queue_redraw()
	for i in cars.size():
		var s:=d-i*.67
		var f:=frame_at(s,.155)
		var yaw:=frame_at(s+.16).basis.z.cross(frame_at(s-.16).basis.z).y
		f.basis=f.basis.rotated(f.basis.z,.008*sin(s*15.)+.076*yaw)
		f.origin.y=.0032*sin(32.7*s)+.0025*sin(13.*s)
		cars[i].transform=f
	for axle in wheelsets: axle.rotation.x=t*RATE/.073
	for m in finishes:
		m.set_shader_parameter("head",route(d+.55))
		m.set_shader_parameter("engine",cars[0].position)
		m.set_shader_parameter("wagon_a",cars[1].position)
		m.set_shader_parameter("wagon_b",cars[2].position)
	for i in steam.size():
		var age:=fposmod(t+i*.096,.864)
		var u:=age/.864
		var p:=route(d+.15-age*RATE*.84)
		p.y=.535+.68*u-.19*u*u
		p.x+=.092*sin(i*5.7+age*3.)*u
		steam[i].position=p
		steam[i].scale=Vector3(.96,.77,1.1)*(.065+.225*u)
		steam[i].material_override.albedo_color=Color(.94,.925,.86,.31*(1.-u)*(1.-u))

func batch(track:Node,poses:Array[Transform3D],sz:Vector3,layer:int)->void:
	var mesh:=BoxMesh.new()
	mesh.size=sz
	mesh.material=finish(layer)
	var group_mesh:=MultiMesh.new()
	group_mesh.transform_format=MultiMesh.TRANSFORM_3D
	group_mesh.mesh=mesh
	group_mesh.instance_count=poses.size()
	for i in poses.size(): group_mesh.set_instance_transform(i,poses[i])
	var segment:=MultiMeshInstance3D.new()
	segment.multimesh=group_mesh
	track.add_child(segment)

func winter_train() -> void:
	var track:=group(self,Vector3(0,.052,0))
	ballast(track)
	var bolts:Array[Transform3D]=[]
	var sleepers:Array[Transform3D]=[]
	var rails:Array[Transform3D]=[]
	var count:=ceili(LOOP/.192)
	for i in count:
		var t:=frame_at(LOOP*i/count)
		sleepers.append(t.translated_local(Vector3(.009*sin(i*9.2),-.024,0)).rotated_local(Vector3.UP,.023*sin(i*4.)))
		for x in [-.154,.154]: bolts.append(t.translated_local(Vector3(x,-.004,0)))
		for j in 3:
			var a:=frame_at(LOOP*(i+j/3.)/count)
			for x in [-.115,.115]: rails.append(a.translated_local(Vector3(x,0,0)))
	batch(track,sleepers,Vector3(.384,.033,.073),1)
	batch(track,rails,Vector3(.029,.032,.077),2)
	batch(track,bolts,Vector3(.027,.014,.026),3)
	for i in 3:
		var car:=group(track,Vector3.ZERO)
		cars.append(car)
		box(car,Vector3(0,.132,0),Vector3(.29,.072,.56),RED if i!=1 else PINE)
		for z in [-.155,.155]:
			var axle:=group(car,Vector3(0,.083,z))
			wheelsets.append(axle)
			for x in [-.124,.124]:
				cylinder(axle,Vector3(x,0,0),.073,.041,COAL).rotation.z=PI*.5
				cylinder(axle,Vector3(x*1.2,.019,.016),.021,.019,GOLD).rotation.z=PI*.5
		if i==0:
			engine_details(car)
			cylinder(car,Vector3(0,.247,.075),.119,.335,PINE).rotation.x=PI*.5
			box(car,Vector3(0,.285,-.16),Vector3(.265,.275,.211),RED)
			box(car,Vector3(0,.339,-.16),Vector3(.269,.103,.126),"#ffdc84")
			box(car,Vector3(0,.438,-.16),Vector3(.326,.044,.287),COAL)
			box(car,Vector3(0,.464,-.16),Vector3(.299,.018,.274),ICE)
			cylinder(car,Vector3(0,.378,.15),.041,.15,COAL,.065)
			cylinder(car,Vector3(0,.46,.15),.07,.025,GOLD)
			cylinder(car,Vector3(0,.245,.25),.052,.021,"#ffdc84").rotation.x=PI*.5
		else:
			for j in 2:
				var gift:=group(car,Vector3(0,.169,.123 if j else -.123))
				var h:=.156+.058*((j+i)%2)
				box(gift,Vector3(0,h*.5,0),Vector3(.212,h,.207),[PINE,RED,"#e6c28b"][i+j-1])
				box(gift,Vector3(0,h*.5,0),Vector3(.046,h+.006,.213),GOLD)
				box(gift,Vector3(0,h*.5,0),Vector3(.219,h+.009,.037),GOLD)
				for direction in [-1,1]:
					var ribbon:=ring(gift,Vector3(.038*direction,h+.019,0),.035,.007,GOLD)
					ribbon.rotation.z=direction*.36
					ribbon.scale.z=.63
	for z in [-3.32,1.83]:
		var arch:=group(track,Vector3(-WR if z<0 else WR,0,z))
		station(arch)
	for i in 4:
		var tree:=group(self,Vector3(-4.65+.26*i,.038,-4.1-.12*i))
		tree.scale=Vector3.ONE*(.55+.19*(i%3))
		for n in 3:
			cylinder(tree,Vector3(0,.29+.17*n,0),.22-.036*n,.36,PINE,0.)
			cylinder(tree,Vector3(0,.36+.17*n,0),.151-.022*n,.25,ICE,0.)
		cylinder(tree,Vector3(0,.857,0),.058,.135,"#ffdc84",0.)
		for dec in 9:
			var phi:=dec*2.4+i
			var radius:=.172-.01*dec
			cylinder(tree,Vector3(radius*cos(phi),.185+.051*dec,radius*sin(phi)),.022,.036,["#ffdc84",RED,GOLD][dec%3],.014)

func setup(v,k:int)->void:
	mode=k
	cloth=v._bar_felt
	cloth.set_shader_parameter("theme_id",k)
	if k==0: record()
	if k==6:
		winter_train()
		_mount_foreground(v)
	if k in [3,6]: preload("res://src/ui/snowbank.gd").build(self,v,k==6)
	if k in [1,5]:
		for i in (6 if k==1 else 14):
			var n:=group(self,Vector3.ZERO)
			pieces.append(n)
			var mesh:=SphereMesh.new()
			mesh.radial_segments=12
			mesh.rings=5
			var leaf:=solid(n,mesh,Vector3.ZERO,["#ba8637","#e0b85d","#936827"][i%3] if k==1 else ["#f5bcca","#fff0dc","#df8eaa"][i%3])
			leaf.scale=Vector3(.135,.011,.239) if k==1 else Vector3(.082,.009,.142)
			if k==1: box(n,Vector3(0,.007,.065),Vector3(.009,.007,.23),"#c0a163")
	if k==7:
		arm=group(self,Vector3(5.67,.399,-2.12))
		var silk:=PlaneMesh.new()
		silk.size=Vector2(.76,1.36)
		var charm:=solid(arm,silk,Vector3(0,0,.32),"#ffffff")
		var fabric:=StandardMaterial3D.new()
		fabric.albedo_texture=preload("res://src/ui/omamori.svg")
		fabric.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		fabric.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		charm.material_override=fabric
	_process(0.)

func impact(at:Vector3)->void:
	if not is_processing(): return
	since=0.
	cloth.set_shader_parameter("contact",Vector2(at.x,at.z)/11.16+Vector2(.5,.5))

func _process(dt:float)->void:
	elapsed+=dt
	since+=dt
	var t:=elapsed
	var kick:=exp(-3.*since)*sin(9.*since)
	cloth.set_shader_parameter("seconds",t)
	cloth.set_shader_parameter("since",since)
	if mode==0:
		deck.rotation.y=-.56*t
		arm.rotation.y=.115*sin(.137*t)+.044*kick
		arm.rotation.x=-.064*kick
	elif mode==6:
		drive(t)
	elif mode==7:
		arm.rotation.y=.075*sin(1.25*t)+.025*sin(2.14*t)+kick*.16
	elif mode in [1,5]:
		for i in pieces.size():
			var side:=1. if i%2 else -1.
			var n:=pieces[i]
			var a:=i*2.37+t*(.076+.015*(i%3))
			var z:=2.92*sin(a)
			var x:=side*(3.47+.378*cos(2.*a+i)+.13*kick)
			n.position=Vector3(x,.026+.012*sin(3.*a)+.036*absf(kick),z)
			n.rotation=Vector3(.069*sin(t+i),i+.41*sin(2.*a)+kick*.54,0)


# Reuse the rendered train in front of the hand. Clip to the tile feet,
# without putting a second camera or a mouse target over the game.
var _strip:Control
var _paint:Node2D
var _parts:Array[Array]=[]

func _mount_foreground(view:TextureRect)->void:
	_strip=Control.new()
	_strip.position=Vector2(0,528)
	_strip.size=Vector2(960,12)
	_strip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_strip.z_index=1
	_strip.clip_contents=true
	view.add_child(_strip)
	tree_exiting.connect(_strip.queue_free,CONNECT_ONE_SHOT)
	_paint=Node2D.new()
	_strip.add_child(_paint)
	_paint.draw.connect(_paint_train.bind(view))
	for car in cars:
		var pieces_for_car:Array[PackedVector3Array]=[]
		for part:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
			# The wheels and underframe project below the screen.
			var local:=car.global_transform.affine_inverse()*part.global_transform
			var bounds:AABB=local*part.get_aabb()
			if bounds.end.y<.245: continue
			var points:=PackedVector3Array()
			for j in 8: points.append(bounds.get_endpoint(j))
			pieces_for_car.append(points)
		_parts.append(pieces_for_car)

func _paint_train(view:TextureRect)->void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	var cam:Camera3D=view.get("_camera")
	var scale_to_ui:=view.size/Vector2(cam.get_viewport().size)
	for i in cars.size():
		var car:=cars[i]
		if car.position.z<FRONT-.3: continue
		for vertices in _parts[i]:
			var projected:=PackedVector2Array()
			for p:Vector3 in vertices:
				projected.append(cam.unproject_position(car.to_global(p))*scale_to_ui)
			var hull:=Geometry2D.convex_hull(projected)
			if hull.size()<4: continue
			hull.resize(hull.size()-1)
			var uv:=PackedVector2Array()
			for j in hull.size():
				uv.append(hull[j]/view.size)
				hull[j]-=_strip.position
			_paint.draw_colored_polygon(hull,Color.WHITE,uv,view.texture)
