extends Control
var clock:=0.0
var hero:TextureRect
var drift:=Vector2.ZERO
var level:=0
var center:=0.0
var hot:=false
var plume:GradientTexture2D
func _ready():
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	plume=GradientTexture2D.new()
	plume.width=96
	plume.height=96
	plume.fill=GradientTexture2D.FILL_RADIAL
	plume.fill_from=Vector2(.5,.5)
	plume.fill_to=Vector2(1,.5)
	var grad=Gradient.new()
	grad.colors=PackedColorArray([Color("e4f3f1"),Color("e4f3f100")])
	plume.gradient=grad
func _draw():
	if !is_instance_valid(hero) or !hero.texture:return
	var t=clock
	var surface=roundi(hero.position.y+level*hero.scale.y)
	var cx=roundi(hero.position.x+center*hero.scale.x)
	if hot:
		surface=roundi(337.5+sin(t*1.08))
		for n in range(-77,78):
			var off=n*3.
			var z=t*1.04
			var wave=round(1.45*sin(.043*off-z)+.71*sin(.094*off+z*1.24)+.44*sin(.156*off-z))
			var edge=clampf((214.-absf(off))/80.,0.,1.)
			var spark=maxf(0.,sin(off*.076-z*.74)+.54*sin(off*.14+z*1.45)+.31*sin(off*.035+z)-.33)
			draw_rect(Rect2(cx+off,surface+wave,3,2),Color(.45,.62,.66,edge*.22))
			if spark>.03:draw_rect(Rect2(cx+off,surface+wave-1,3,2 if spark>1.2 else 1),Color(.84,.96,.91,edge*spark*.47))
		for i in 22:
			var r=i*3.72
			var phase=fposmod(t*.21+i*.617,1.)
			var fade=pow(sin(PI*phase),2)
			var dx=(1 if i%2 else -1)*(44+i*7+13*sin(r+.4*t))
			draw_rect(Rect2(round(cx+dx),surface+round(4+17*phase+sin(r+t)*2),round(4+12*fade),1),Color(.83,.91,.89,fade*(.12+.11*sin(r))))
	for k in (5 if hot else 1):
		var u=fposmod(t*(.091 if hot else .162)+k*.393,1.)
		if u>.63:continue
		u/=.63
		var px=([293,622,178,545,79][k] if hot else 178)+sin(u*4+k*8)*22
		var py=(surface+22 if hot else 334)-u*(150 if hot else 69)
		for j in 4:
			var r=(27 if hot else 10)*(1+u*.89)
			var point=Vector2(px-drift.x*8+sin(j*1.51+u*4+k)*r*.59,py-drift.y*3+j*r*.57)
			var dim=Vector2(1.02+u*.58,1.21)*r
			draw_texture_rect(plume,Rect2(point-dim,dim*2),false,Color(1,1,1,(.116 if hot else .09)*sin(u*PI)))
