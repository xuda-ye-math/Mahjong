extends TextureRect

var elapsed := 0.0
var clock := 0.0
var drops := PackedVector3Array()

func _ready() -> void:
	texture = preload("res://assets/ui/match/rain_room.png")
	expand_mode = EXPAND_IGNORE_SIZE
	size = Vector2(960,540)
	position.y = -39
	stretch_mode = STRETCH_SCALE
	texture_filter = TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	modulate = Color(0.76,0.81,0.88)
	var sharpen := ShaderMaterial.new()
	sharpen.shader = preload("res://src/ui/room_detail.gdshader")
	material = sharpen
	var rng := RandomNumberGenerator.new()
	rng.seed = 708
	for i in 92:
		drops.append(Vector3(rng.randf_range(210,749),rng.randf_range(0,94),rng.randf_range(56,146)))

func _process(delta: float) -> void:
	if not visible: return
	elapsed += delta
	clock += delta
	if clock >= 0.05:
		clock = fmod(clock,0.05)
		queue_redraw()

func _draw() -> void:
	for d in drops:
		var y := 46.0 + floorf(fmod(d.y+elapsed*d.z,94.0)/2.0)*2.0
		var x := floorf((d.x-y*0.08)/2.0)*2.0
		if (x > 253 and x < 273) or (x > 370 and x < 383) or (x > 475 and x < 494) or (x > 685 and x < 703): continue
		draw_rect(Rect2(x,y,2,4 if d.z<100 else 8),Color(0.62,0.82,0.96,0.21 if d.z>100 else 0.12))
