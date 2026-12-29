extends TextureRect
var rich := false
var kind := 0
var time := 0.0
var tick := 0.0
func _process(delta: float) -> void:
	time += delta
	tick += delta
	if tick >= .032:
		tick = 0
		queue_redraw()
func _draw() -> void:
	if rich and kind==7:
		var cycle:=floori((time+5.8)/6.2)
		var phase:=fmod(time+5.8,6.2)
		for burst in 2:
			var age:=phase-burst*.63
			if age<0 or age>1.83: continue
			var origin:=Vector2(304 if (cycle+burst)%2==0 else 684,57+burst*4)
			var hue:=Color("#ffce69") if burst==0 else Color("#ffa1af")
			var life:=1.-smoothstep(.32,1.83,age)
			draw_circle(origin,34.*exp(-age*3.),Color(1.,.72,.36,.44*life))
			for j in 46:
				var vec:=Vector2.from_angle(j*TAU/46.+cycle)*(.78+.19*sin(j*7.1))
				var radius:float=(47.-burst*10.)*(1.-exp(-age*3.4))
				var center:=origin+vec*radius+Vector2(0,age*age*8.)
				var tail:=center-vec*(3.+9.*life)-Vector2(0,4.*age)
				draw_line(center,tail,Color(hue,.29*life),3.3,true)
				draw_line(center,tail,Color(hue,.92*life),1.28,true)
				draw_circle(center,1.28,Color(1.,.97,.83,life))
	if kind == 2: return
	for i in range(100):
		var x := 0.0
		var y := 0.0
		if kind == 0 or kind == 1:
			var h := 61.0 if kind == 0 else 96.0
			x = (605.0 + fmod(i*47.3,161.0)) if kind == 0 else 126.0+fmod(i*53.71,652.0)
			y = fmod(i*13.7+time*(94+i%7*17),h)
			if kind == 0 and (i>32 or absf(x-650)<4 or absf(x-711)<4): continue
			draw_line(Vector2(x,y),Vector2(x-1,minf(h,y+5+i%6)),Color(.72,.84,1,.34),1.0)
		elif kind==5 and i<28:
			x=145+fmod(i*51.2,654.)+sin(time*1.3+i)*15
			y=fmod(i*17.3+time*(13+i%10),84.)
			draw_line(Vector2(x,y),Vector2(x+3*cos(time+i),y+1.7),Color(1,.72,.82,.8),1.7)
		elif kind==7 and i<36:
			x=138+fmod(i*61.3,685.)+sin(time+i)*6
			y=77.-fmod(i*19.+time*(10+i%9),75.)
			draw_circle(Vector2(x,y),.7+i%3*.36,Color(1,.62,.19,.4+.35*sin(time*3.+i)))
		elif kind == 3 or kind==6:
			x = 138+fmod(i*67.13,690.0)+sin(time+i)*5
			y = fmod(i*21.34+time*(11+i%13),84.)
			draw_circle(Vector2(x,y),.6+i%3*.38,Color(.93,.96,1,.56))
		elif i<22:
			x = 140+fmod(i*89.37,670.0)+sin(time+i)*6
			y = 28+sin(time*.69+i*1.4)*21
			draw_circle(Vector2(x,y),1.2,Color(1,.92,.44,.35+.29*sin(time*1.6+i)))
