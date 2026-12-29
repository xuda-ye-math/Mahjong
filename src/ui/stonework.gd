extends RefCounted
# Continuous masonry base with two staggered courses. Arclength follows the rounded corners.
static func build(view)->ArrayMesh:
	var centre:Array[Vector2]=view._build_rounded_octagon_points(5.70,.743,.72,16)
	var path:=Curve2D.new()
	for p in centre: path.add_point(p)
	path.add_point(centre[0])
	path.bake_interval=.023
	var length:=path.get_baked_length()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in 3:
		var count:int=[1,33,26][tier]
		var width:float=[.343,.38,.402][tier]
		var foot:float=[-.21,-.18,.132][tier]
		var pitch:=length/count
		for b in count:
			var shade:=fposmod(19.72*b+tier*3.19,1.)
			var top:float=[.246,.129,.307][tier]+(.014*shade if tier==2 else 0.)
			var start:=pitch*(b+.37*tier)
			var gap:=.006 if tier else 0.
			var slices:=ceili(pitch/.066)
			for j in slices:
				for k in 5:
					for c in [0,1,2,2,1,3]:
						var f:float=(j+c%2)/float(slices)
						var u:=gap+f*(pitch-2.*gap)
						var s:=fposmod(start+u,length)
						var centre_pt:=path.sample_baked(s)
						var tangent:=(path.sample_baked(fposmod(s+.042,length))-path.sample_baked(fposmod(s-.042,length))).normalized()
						var across:=Vector2(tangent.y,-tangent.x)
						var side:=k+(1 if c>1 else 0)
						var x:float=[-width,-width,-width+.03,width-.03,width,width][side]
						var cut:=maxf(0.,1.-minf(u,pitch-u)/.055)
						var y:float=[foot,top-.03,top,top,top-.03,foot][side]
						if tier>0 and side in [2,3]: y-=cut*.022
						var point:=centre_pt+across*x
						st.set_uv(Vector2(u,x))
						st.set_color(Color(shade,tier*.5,clampf(1.-cut,0.,1.)))
						st.add_vertex(Vector3(point.x,y,point.y))
	st.generate_normals()
	return st.commit()
