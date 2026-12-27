extends RefCounted
## One presentation pass per committed board change. Never consumes match RNG.
const TRAVEL := 0.184
const STAGGER := 0.016
const FLIP := 0.190

static func play_melds(view, old: Dictionary, hands: Dictionary, hand_layer: Control, river: Dictionary, rate: float) -> bool:
	var newcomers := []
	for key in view._meld_tiles:
		if not old.has(key):
			newcomers.append(key)
	if newcomers.is_empty() or newcomers.size() > 4:
		return false
	var last_hand = newcomers.back()
	for candidate in newcomers:
		if candidate[1] != river.get("id", -1):
			last_hand = candidate
	var i := 0
	var local := false
	for key in newcomers:
		var holder: Node3D = view._meld_tiles[key]
		var tile: MeshInstance3D = holder.get_child(0)
		var shadow: MeshInstance3D = holder.get_child(1)
		var vs := int(key[0])
		var tid := int(key[1])
		var called: bool = tid == int(river.get("id", -1)) and holder.get_meta("called")
		var from := Transform3D.IDENTITY
		if called:
			from = river.transform
		elif vs == 0 and hands.has(tid):
			var btn: TextureButton = hands[tid]
			var screen := hand_layer.position + btn.position + btn.size * 0.5
			var cam: Camera3D = view._camera
			var ratio: Vector2 = Vector2(view._viewport.size) / view.size
			from.origin = cam.project_position(screen * ratio, 8.0)
			var w := from.origin.distance_to(cam.project_position((screen + Vector2(43,0)) * ratio,8.0))
			from.basis = (cam.global_basis * Basis(Vector3.RIGHT, PI/2)).scaled(Vector3.ONE * (w / view.TILE_W))
			local = true
		elif vs != 0:
			var yaw := vs * PI/2
			from.origin = Vector3((float(i)-1.0)*0.41, 0.38, 4.48).rotated(Vector3.UP, yaw)
			from.basis = Basis.from_euler(Vector3(1.48, yaw, 0))
		else:
			continue
		_fly(view, tile, shadow, from, 0.0 if called else STAGGER * (i + 1), rate, called, holder.get_meta("back"), tid, key == last_hand)
		if not called:
			i += 1
	return local

static func _fly(view, tile: MeshInstance3D, shadow: MeshInstance3D, source: Transform3D, delay: float, rate: float, claimed: bool, back: bool, tid: int, click: bool) -> void:
	var dest := tile.transform
	dest.origin.y = view.TILE_H * 0.5 + 0.005
	var floor_pose := shadow.transform
	var q0 := source.basis.get_rotation_quaternion()
	var q1 := dest.basis.get_rotation_quaternion()
	var a := source.basis.get_scale()
	var b := dest.basis.get_scale()
	var tw := tile.create_tween().set_speed_scale(rate)
	tile.set_meta("airborne", true)
	# The outer tiles of an ankan reveal the jade reverse as they turn over.
	if back:
		tile.set_surface_override_material(0, view._get_face_mat(MahjongTile.code_of(tid, view._meld_aka)))
	var step := func(t: float):
		var u := 1.0 - pow(1.0-t, 1.55)
		var arc := (0.97 if claimed else 0.68) * 4.0 * t * (1.0-t)
		var q := q0.slerp(q1, smoothstep(0.05, 0.94, t))
		if back:
			var face_up := q1 * Quaternion(Vector3.FORWARD, PI)
			q = q0.slerp(face_up, smoothstep(0.0,0.48,t)) * Quaternion(Vector3.BACK, PI*smoothstep(0.38,0.96,t))
		tile.transform = Transform3D(Basis(q).scaled(a.lerp(b, u)), source.origin.lerp(dest.origin,u) + Vector3.UP * arc)
		shadow.visible = t > 0.32 or claimed
		shadow.position = floor_pose.origin + Vector3(tile.position.x-dest.origin.x, 0, tile.position.z-dest.origin.z)
		shadow.scale = floor_pose.basis.get_scale() * (1.0 - 0.45 * arc)
	step.call(0.0)
	if delay > 0:
		tw.tween_interval(delay)
	tw.tween_method(step, 0.0, 1.0, TRAVEL)
	tw.tween_callback(func():
		tile.transform = dest
		shadow.transform = floor_pose
		shadow.visible = true
		tile.remove_meta("airborne")
		if click:
			SfxManager.play("clack", 1.06, -5.0)
		if view._current_hl_type >= 0:
			view.highlight_tile_type(view._current_hl_type)
	)

static func stick(node: MeshInstance3D, seat: int, rate: float) -> void:
	var end: Vector3 = node.get_meta("rest")
	var begin := end + Vector3(0, 0.40, 1.85).rotated(Vector3.UP, seat*PI/2)
	node.position = begin
	node.visible = false
	var tw := node.create_tween().set_speed_scale(rate)
	node.set_meta("push", tw)
	tw.tween_interval(0.215)
	tw.tween_callback(node.show)
	tw.tween_method(func(t: float):
		node.position = begin.lerp(end, 1.0-pow(1.0-t, 2.1)) + Vector3.UP * 0.16 * sin(t*PI)
	, 0.0, 1.0, 0.245)
	tw.tween_callback(func():
		node.position = end
		node.remove_meta("push")
		SfxManager.play("clack", 1.18, -7.0)
	)

static func flip(rect: TextureRect, face: Texture2D, rate: float) -> void:
	rect.pivot_offset = Vector2(13,18)
	rect.set_meta("flipping", true)
	var tw := rect.create_tween().set_speed_scale(rate)
	tw.tween_interval(0.105)
	tw.tween_method(func(t: float):
		rect.scale = Vector2(maxf(0.035,absf(cos(t*PI))), 1.0+0.09*sin(PI*t))
		rect.position.y = -4.0*sin(PI*t)
		if t >= 0.5:
			rect.texture = face
	, 0.0, 1.0, FLIP)
	tw.tween_callback(func():
		rect.texture = face
		rect.position.y = 0
		rect.scale = Vector2.ONE
		rect.remove_meta("flipping")
	)
