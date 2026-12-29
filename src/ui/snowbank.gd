extends RefCounted

# Closed, uneven snow pillows with a recessed blue underside.
static func build(host,view,rail:bool)->void:
	var path:=Curve2D.new()
	if rail:
		for i in 640:
			var p:Vector3=host.route(host.LOOP*i/640.)
			path.add_point(Vector2(p.x,p.z))
	else:
		for p in view._build_rounded_octagon_points(5.70,.743,.72,16):
			path.add_point(p)
	path.add_point(path.get_point_position(0))
	path.bake_interval=.014
	var length:=path.get_baked_length()
	var noise:=FastNoiseLite.new()
	noise.seed=173
	noise.frequency=1.
	noise.fractal_octaves=3
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint:=[Color("394863"),Color("8297bf"),Color("b7ccea"),Color("e2edff"),Color("f5f7ff"),Color("e6efff"),Color("c0d4ef"),Color("8fa6ce"),Color("46597b")]
	for side in ([1,-1] if rail else [1]):
		var prev:=PackedVector3Array()
		var last:=PackedColorArray()
		var steps:=ceili(length/.025)
		for i in range(steps+1):
			var s:=length*(i%steps)/steps
			var p:=path.sample_baked(s)
			var t:=(path.sample_baked(fposmod(s+.044,length))-path.sample_baked(fposmod(s-.044,length))).normalized()
			var normal:=Vector2(t.y,-t.x)*(-float(side) if rail else 1.)
			var q:=p+Vector2(7.,4.)*float(side)
			var wind:=noise.get_noise_2dv(q*.79)
			var lumps:=noise.get_noise_2dv(q*3.7)
			var fill:=smoothstep(-.38 if side==1 else .04,.34,wind+.16*lumps)
			if not rail: fill=.74+.21*noise.get_noise_2dv(q*.34)+.064*wind
			var width:float=(.098 if rail else .371)*fill*(1.+(.36 if rail else .059)*lumps)
			var mid:float=(.246 if side==1 else .221) if rail else -.058
			mid+=wind*(.034 if rail else .048)
			var row:=PackedVector3Array()
			var colors:=PackedColorArray()
			for j in 9:
				var a:float=[-.88,-1.,-.94,-.69,-.26,.24,.69,1.,.87][j]
				var h:float=[-.84,-.12,.35,.78,1.,.94,.69,.19,-.86][j]
				var chip:=noise.get_noise_2dv(q*(11. if rail else 1.8)+Vector2(a*2.,0))
				var x:=mid+width*a*(1.+(.15 if rail else .033)*chip)
				if rail: x=maxf(.158,x)
				var at:=p+normal*x
				var base:=(-.018 if rail else .326-.24*absf(x+.12))
				var y:=base+fill*(.099 if rail else .164)*(h+.10*lumps+.034*chip)-(.064 if rail else .024)*(1.-fill)
				row.append(Vector3(at.x,y,at.y))
				var col:Color=tint[j]
				if not rail:
					var moon:=exp(-.112*at.distance_squared_to(Vector2(-3.6,-5.5)))
					var branch:=smoothstep(.15,.58,noise.get_noise_2dv(at*Vector2(.8,1.35)))
					col=col*Color(.65+.23*moon,.73+.17*moon,.94,1.)
					col=col.darkened(.14*branch+.05*(1.-moon))
				col=col.lerp(Color("ffdfba"),.29*exp(-.33*at.distance_squared_to(Vector2(-5.,-4.))))
				colors.append(col.darkened(clampf(.056-.055*chip-.06*lumps,.0,.18)))
			if i>0:
				for j in 8:
					for c in [0,1,2,2,1,3]:
						var ix:int=j+c%2
						st.set_color(colors[ix] if c>1 else last[ix])
						st.add_vertex(row[ix] if c>1 else prev[ix])
			prev=row
			last=colors
	var node:=MeshInstance3D.new()
	node.mesh=st.commit()
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo=true
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	node.material_override=mat
	host.add_child(node)
