extends Control
## One presentation clock. No mutation of tile IDs, order, deal RNG or rules.
const LENGTH := 0.84
var hand := []
var others := []
var time := 0.0
var speed := 1.0
var beat := -1
var finished := false

func begin(table) -> void:
	size = Vector2(960,540)
	z_index = 155
	speed = table._motion_speed()
	var buttons: Array = table._hand_buttons.values()
	var count := buttons.size()
	for i in count:
		var b: TextureButton = buttons[i]
		for key in ["slide","hover_motion"]:
			if b.has_meta(key):
				var prev: Tween = b.get_meta(key)
				if prev.is_valid(): prev.kill()
		var dest: Vector2 = b.get_meta("slot")
		# A short local permutation within packets keeps crossing distances small.
		var k := i
		if Settings.auto_sort_enabled and i < 12:
			k = i-i%4 + int([1,3,0,2][i%4])
		var start := Vector2(43*k,dest.y) if i < 12 else dest
		hand.append([b,dest,start,k])
		b.pivot_offset = Vector2(22,60)
	var view = table._table_3d._active_view
	var counts := [0,0,0,0]
	for item in view._opp_hand_root.get_children():
		if not item is MeshInstance3D or item.is_queued_for_deletion(): continue
		var pos: Vector3 = item.position
		if pos.y < 0.04: continue
		var seat := 2 if absf(pos.z)>absf(pos.x) else (1 if pos.x>0 else 3)
		others.append([item,pos,counts[seat],seat])
		counts[seat] += 1
	_sample(0.0)

func _process(dt: float) -> void:
	if finished: return
	time += dt*speed
	_sample(time)
	if time >= LENGTH: finish()

func _sample(t: float) -> void:
	var packet := mini(3, floori(t/0.112))
	if packet != beat:
		beat = packet
		SfxManager.play("draw",0.94+0.035*beat,-4)
	for record in hand:
		if not is_instance_valid(record[0]): continue
		var b: TextureButton = record[0]
		var dest: Vector2 = record[1]
		var start: Vector2 = record[2]
		var k: int = record[3]
		var age := t - floorf(k/4.0)*0.112 - (k%4)*0.012
		b.visible = age >= 0
		var arrive := 1.0-pow(1.0-clampf(age/0.142,0,1),3)
		var sort := smoothstep(0.51+0.005*k,0.755+0.005*k,t)
		var lift := sin(PI*sort) if start.x != dest.x else 0.0
		var high := start.x>dest.x
		b.position = start.lerp(dest,sort) + Vector2(19,67)*(1-arrive) - Vector2(0, (22 if high else 4)*lift)
		b.rotation = 0.05*(1-arrive) + (-0.045 if high else 0.025)*lift
		b.z_index = 3 if high and lift>0.01 else 0
	for record in others:
		if not is_instance_valid(record[0]): continue
		var node: MeshInstance3D = record[0]
		var pos: Vector3 = record[1]
		var age := t - floorf(record[2]/4.0)*0.112 - float(record[3])*0.018
		node.visible = age>=0
		var k := smoothstep(0.0,0.148,age)
		node.position = pos + (Vector3.UP*0.49 - pos.normalized()*0.62)*(1-k)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		accept_event()
		finish()

func finish() -> void:
	if finished: return
	finished = true
	for record in hand:
		if not is_instance_valid(record[0]): continue
		var btn: TextureButton = record[0]
		if is_instance_valid(btn):
			btn.position = record[1]
			btn.rotation = 0
			btn.z_index = 0
			btn.show()
	for record in others:
		if not is_instance_valid(record[0]): continue
		var node: MeshInstance3D = record[0]
		if is_instance_valid(node):
			node.position = record[1]
			node.show()
	hide()
	queue_free()
