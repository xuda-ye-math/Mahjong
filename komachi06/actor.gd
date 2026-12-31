extends Sprite2D
const IDS = ["ayane","homura","mikan","rio","ritsuki","seraphina","shione",
	"sakiko","mutsumi","uika","umiri","nyamu","arcueid","eris","sylphy","roxy","kitkallos",
	"tomori","anon","rana","soyo","taki"]
var facing := Vector2.DOWN
var walking := false
var travel_px := -1.0 # Set to absolute path length in unscaled pixels for grounded movement.
var clock := 0.0
var blink := 0.0
var phase := 0.0
var interval := 0.0
var rng := RandomNumberGenerator.new()

func setup(id:String) -> void:
	assert(id in IDS)
	texture=load("res://komachi06/"+id+".png")
	hframes=12
	vframes=3
	centered=false
	offset=Vector2(-32,-60)
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	rng.randomize()
	phase=rng.randf_range(0,TAU)
	interval=rng.randf_range(0.4,2.9)

func _process(delta:float) -> void:
	if texture==null: return
	clock+=delta
	phase+=delta*2.4
	interval-=delta
	blink=maxf(0,blink-delta)
	if interval<=0:
		blink=0.135
		interval=rng.randf_range(2.1,5.2)
	flip_h=facing.x<0
	var row:=1 if facing.x!=0 else (2 if facing.y<0 else 0)
	var col:=int(sin(phase)>0)+2*int(blink>0 and row!=2)
	if walking: col=4+int(travel_px * 0.5 if travel_px >= 0 else clock * 10)%8
	frame=row*12+col
