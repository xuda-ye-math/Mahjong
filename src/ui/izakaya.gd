extends TextureRect

# Coordinates in the game's 960 x 540 canvas. Only paint the window opening.
const PANES := [Rect2(119,48,135,106), Rect2(274,48,95,106), Rect2(384,48,90,106),
	Rect2(495,48,189,106), Rect2(705,48,102,106)]
var drops := PackedVector4Array()
var elapsed := 0.0
var accumulator := 0.0
var streaks := PackedVector2Array()
var colors := PackedColorArray()

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 204
	for pane in PANES:
		for i in range(roundi(pane.size.x * 0.24)):
			var near := i % 3 == 0
			drops.append(Vector4(rng.randf_range(pane.position.x+3,pane.end.x-3),rng.randf(),rng.randf_range(170,235) if near else rng.randf_range(85,145),rng.randf_range(10,15) if near else rng.randf_range(4,8)))
	_update_rain()

func _process(delta: float) -> void:
	if not visible: return
	elapsed += delta
	accumulator += delta
	if accumulator >= 1.0/40.0:
		accumulator = fmod(accumulator,1.0/40.0)
		_update_rain()

func _update_rain() -> void:
	streaks.clear()
	colors.clear()
	for d in drops:
		for pane in PANES:
			if d.x < pane.position.x or d.x >= pane.end.x: continue
			var period: float = pane.size.y + d.w
			var y: float = pane.position.y + fmod(d.y*period+elapsed*d.z,period)
			var a := maxf(pane.position.y,y-d.w)
			var b := minf(y,pane.end.y)
			if b<=a: continue
			streaks.append(Vector2(d.x,a))
			streaks.append(Vector2(d.x-(b-a)*0.13,b))
			colors.append(Color(.68,.83,1.0,.56 if d.z>160 else .32))
	queue_redraw()

func _draw() -> void:
	for i in colors.size():
		draw_line(streaks[i*2],streaks[i*2+1],colors[i],1.3 if colors[i].a>.4 else .85,true)
