extends Node3D
var glass := ShaderMaterial.new()
var bed := ShaderMaterial.new()
var swimmers := []
var ripples := []
var bubbles := []
var clock := 0.0
var rng := RandomNumberGenerator.new()
var next_wave:=5.0
var waves:=0
var wave:=Vector4(0.,0.,3.,0.)
var next_visit := 3.2
var visits := 0
var scares := 0
var eye_mesh := SphereMesh.new()
var bubble_mesh := SphereMesh.new()

func part(parent:Node, mesh:Mesh, pos:Vector3, mat:Material) -> MeshInstance3D:
	var m:=MeshInstance3D.new()
	m.mesh=mesh
	m.material_override=mat
	m.position=pos
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func plain(col:Color) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color=col
	if col.a<1.0:
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.render_priority=-5
	return m

func setup(view) -> void:
	rng.randomize()
	next_wave=rng.randf_range(4.5,7.5)
	glass.shader=preload("res://src/ui/glass.gdshader")
	glass.render_priority=-3
	view._cloth.material_override=glass
	bed.shader=preload("res://src/ui/pond_floor.gdshader")
	bed.set_shader_parameter("bed",preload("res://assets/ui/match/pond.png"))
	var bottom:=part(self,view._cloth.mesh,Vector3(0,-.65,-.6),bed)
	bottom.scale=Vector3(1.074,1,1.074)
	eye_mesh.radius=.024
	eye_mesh.height=.048
	bubble_mesh.radius=.038
	bubble_mesh.height=.076
	var shade:=PlaneMesh.new()
	shade.size=Vector2(1.65,.73)
	var penumbra:=ShaderMaterial.new()
	penumbra.shader=preload("res://src/ui/fish_shadow.gdshader")
	penumbra.render_priority=-6
	var body:=make_fish()
	var fins:=make_fins()
	for i in 4:
		var root:=Node3D.new()
		add_child(root)
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://src/ui/pond_body.gdshader")
		mat.set_shader_parameter("pigment",Color(["#f36123","#faa538","#ee4821","#ff9862"][i]))
		mat.set_shader_parameter("variety",float(i))
		part(root,body,Vector3.ZERO,mat)
		var fin:=ShaderMaterial.new()
		fin.shader=preload("res://src/ui/pond_fins.gdshader")
		fin.render_priority=-4
		fin.set_shader_parameter("pigment",mat.get_shader_parameter("pigment"))
		fin.set_shader_parameter("variety",float(i))
		part(root,fins,Vector3.ZERO,fin)
		for side in [-1,1]:
			var ep:=Vector3(-.257,.055,.085*side)
			part(root,eye_mesh,ep,plain(Color("#dca753")))
			part(root,eye_mesh,ep+Vector3(-.004,.009,.006*side),plain(Color("#191c26"))).scale=Vector3.ONE*.78
			part(root,eye_mesh,ep+Vector3(-.011,.025,.010*side),plain(Color("#fbf3da"))).scale=Vector3.ONE*.23
		root.scale=Vector3.ONE*[.94,.78,1.06,.88][i]
		var q:Vector2=[Vector2(-3.45,1.3),Vector2(3.55,-.6),Vector2(-2.8,-3.18),Vector2(2.55,3.55)][i]
		var shadow:=part(self,shade,Vector3.ZERO,penumbra.duplicate())
		shadow.scale=root.scale
		swimmers.append({"root":root,"fin":fin,"turn":0.0,"coast":rng.randf_range(.2,1.5),"pace":rng.randf_range(.8,1.22),"mat":mat,"p":q,"yaw":rng.randf_range(-PI,PI),"target":goal(),"speed":.32,"phase":i*1.47,"wait":0.0,"dash":0.0,"rise":0.0,"depth":-.3-.044*i,"shadow":shadow})
	_process(0.)

func goal()->Vector2:
	return Vector2.from_angle(rng.randf_range(-PI,PI))*rng.randf_range(3.45,4.14)

func make_fish() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		for j in 20:
			for c in [0,1,2,2,1,3]:
				var t:float=(i+(c%2))/24.
				var angle:float=TAU*(j+(1 if c>=2 else 0))/20.
				var w:=.149*pow(maxf(0.,sin(t*PI)),.59)*(1.16-.89*t)+.021*t+.028*pow(1.-t,10.)
				st.set_uv(Vector2(t,angle/TAU))
				st.add_vertex(Vector3(-.36+t*.70,w*.83*cos(angle),w*sin(angle)))
	st.generate_normals()
	return st.commit()

func make_fins() -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.,1.]:
		for wing in [0,1,2]:
			for i in 15:
				for j in 12:
					for c in [0,1,2,2,1,3]:
						var t:float=(i+c%2)/15.
						var v:float=(j+(1 if c>=2 else 0))/12.
						st.set_uv(Vector2(t,v))
						st.set_uv2(Vector2(0. if wing==0 else 1.,0.))
						if wing==0:
							var x:=.287+t*(.237+.295*sin(2.18*v)+.018*sin(22.*v))
							var z:=.006+.011*v+t*(.014+.222*v)+.045*sin(PI*t)*v
							st.add_vertex(Vector3(x,.055*t*sin(4.*v)-.027*t*t,side*z))
						else:
							var k:=1.0 if wing==1 else .62
							var len_f:=t*k*(.72+.28*sin(v*PI))
							st.add_vertex(Vector3((-.18 if wing==1 else .056)+len_f*(.078+.196*v),-.014+.025*sin(v*PI)*t,side*k*(.099+len_f*(.173-.081*v))))
	st.generate_normals()
	return st.commit()

func startle(point:Vector3) -> void:
	if not is_processing(): return
	for fish in swimmers:
		var away:Vector2=fish.p-Vector2(point.x,point.z)
		if away.length()<3.45:
			fish.target=(fish.p+away.normalized()*1.45).limit_length(4.22)
			fish.dash=rng.randf_range(.38,.61)
			fish.wait=0.
			fish.rise=0.
			scares+=1

func surface(fish) -> void:
	visits+=1
	var p:Vector2=fish.p-Vector2.from_angle(fish.yaw)*.30
	for i in 3:
		var b:=part(self,bubble_mesh,Vector3(p.x,-.28,p.y),plain(Color(.68,.94,1,.61)))
		bubbles.append({"node":b,"time":-.13*i,"x":p.x+.056*i})
	for i in 2:
		var ring:=TorusMesh.new()
		ring.inner_radius=.48
		ring.outer_radius=.51
		ring.rings=40
		ring.ring_segments=6
		var m:=part(self,ring,Vector3(p.x,-.024,p.y),plain(Color(.61,.94,1,0)))
		ripples.append({"node":m,"time":-.36-.16*i})

func _process(dt:float) -> void:
	clock+=dt
	wave.z+=dt
	if clock>=next_wave:
		var x:=rng.randf_range(.26,.34)*(-1. if rng.randf()<.5 else 1.)
		wave=Vector4(.5+x,rng.randf_range(.24,.75),0.,rng.randf_range(.73,1.))
		next_wave=clock+rng.randf_range(11.,19.)
		waves+=1
	if wave.z<2.5 or wave.z-dt<2.5:
		glass.set_shader_parameter("wave",wave)
		bed.set_shader_parameter("wave",wave)
	bed.set_shader_parameter("clock",clock)
	glass.set_shader_parameter("clock",clock)
	if clock>=next_visit:
		var f=swimmers[rng.randi_range(0,3)]
		if f.dash<=0. and f.p.length()>2.7:
			f.rise=1.65
			f.wait=1.6
			next_visit=clock+rng.randf_range(6.,12.)
		else: next_visit=clock+.8
	for f in swimmers:
		var q:Vector2=f.p
		f.wait=maxf(0,f.wait-dt)
		f.dash=maxf(0,f.dash-dt)
		var prev:float=f.rise
		f.rise=maxf(0,f.rise-dt)
		if prev>1.13 and f.rise<=1.13: surface(f)
		if q.distance_to(f.target)<.38:
			f.target=goal()
			if f.dash<=0 and f.rise<=0: f.wait=rng.randf_range(.12,1.32)
		var steer:Vector2=q.direction_to(f.target)
		for other in swimmers:
			var diff:Vector2=q-other.p
			if diff.length()<1.26: steer+=diff.normalized()*(1.26-diff.length())*1.75
		if q.length()<3.18: steer+=q.normalized()*(3.18-q.length())*2.8+q.orthogonal().normalized()*.61
		if q.length()>4.1: steer-=q.normalized()*(q.length()-4.1)*6.
		f.coast-=dt
		if f.coast<=0.: f.coast=rng.randf_range(1.42,3.0)
		var stroke:=smoothstep(.0,.36,f.coast)*(1.-smoothstep(.36,.85,f.coast))
		var steer_angle:=steer.angle()
		if f.dash<=0. and f.wait<=0.:
			# A small heading change on the power stroke, then glide.
			steer_angle+=.11*stroke*sin(clock*1.31+f.pace*17.)
		var omega:=clampf(angle_difference(f.yaw,steer_angle)*2.32,-1.49,1.49)
		if f.dash>0: omega*=2.61
		if f.wait>0: omega*=.14
		f.turn=lerpf(f.turn,omega,1.-exp(-dt*(11. if f.dash>0 else 5.1)))
		f.yaw+=f.turn*dt
		var speed:float=1.96 if f.dash>0 else (.028 if f.wait>0 else (.32+.57*stroke)*f.pace)
		f.speed=lerpf(f.speed,speed,1.-exp(-dt*(8. if f.dash>0 else (4.8 if stroke>.45 else 1.85))))
		f.p=(q+Vector2.from_angle(f.yaw)*f.speed*dt).limit_length(4.43)
		var lift:=sin(PI*f.rise/1.65)
		f.root.position=Vector3(f.p.x,lerpf(f.depth,-.204,lift)+.018*sin(clock*1.72+f.phase*.2),f.p.y)
		f.root.rotation=Vector3(.12*f.turn,PI-f.yaw,-.21*lift+.037*sin(f.phase*.37))
		var gap:float=f.root.position.y+.65
		f.shadow.position=Vector3(f.p.x+.31*gap,-.624,f.p.y+.26*gap)
		f.shadow.rotation.y=f.root.rotation.y
		f.shadow.material_override.set_shader_parameter("swim",Vector3(f.phase,gap,f.turn))
		f.phase+=dt*(2.5*f.pace+4.6*f.speed+stroke*2.85)
		for m in [f.mat,f.fin]:
			m.set_shader_parameter("phase",f.phase)
			m.set_shader_parameter("bend",clampf(f.turn*.6,-1.,1.))
			m.set_shader_parameter("effort",.044+.042*f.speed+.053*stroke)
	for b in bubbles.duplicate():
		b.time+=dt
		b.node.visible=b.time>=0.
		b.node.position.y=-.28+.69*b.time
		b.node.position.x=b.x+.036*sin(15.*b.time)
		if b.time>.36:
			b.node.queue_free()
			bubbles.erase(b)
	for r in ripples.duplicate():
		r.time+=dt
		var t:=maxf(.001,r.time)
		r.node.visible=r.time>0.
		r.node.scale=Vector3.ONE*(.11+1.28*t)
		r.node.material_override.albedo_color=Color(.62,.94,1.,.46*maxf(0.,1.-t/.82))
		if t>.82:
			r.node.queue_free()
			ripples.erase(r)
