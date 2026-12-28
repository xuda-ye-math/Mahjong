extends RefCounted
## Times in seconds. The match engine owns the clock and never waits for a tween.
const IMPACT := 0.210
const SETTLE := 0.028
const SLIDE := 0.148
const HOLD := 0.044

static func move_hand(btn: TextureButton, target: Vector2, rate: float, drawn: bool, slot: int = 0) -> void:
	if Settings.crisp_discard and not drawn: rate *= 1.30
	var old: Tween = btn.get_meta("slide", null) if btn.has_meta("slide") else null
	if old != null and old.is_valid():
		old.kill()
	if drawn:
		btn.position = target + Vector2(23, -12)
	elif absf(btn.position.x - target.x) < 0.1:
		btn.position = target
		return
	var tw := btn.create_tween().set_speed_scale(rate)
	btn.set_meta("slide", tw)
	if not drawn:
		tw.tween_interval(HOLD + minf(slot * 0.003, 0.026))
	var from := btn.position
	var lift := 12.0 if absf(from.x - target.x) > 50.0 else 0.0
	btn.z_index = 2 if lift > 0 else 0
	tw.tween_method(func(t: float):
		var k := t * t * (3.0 - 2.0 * t)
		btn.position.x = lerpf(from.x, target.x, k)
		if not btn.is_hovered():
			btn.position.y = lerpf(from.y, target.y, k) - sin(PI * k) * lift
	, 0.0, 1.0, SLIDE)
	tw.tween_callback(func():
		if not btn.is_hovered():
			btn.z_index = 0
			btn.position.y = target.y
	)

static func hover(btn: TextureButton, y: float) -> void:
	if btn.has_meta("hover_motion"):
		var old: Tween = btn.get_meta("hover_motion")
		if old.is_valid():
			old.kill()
	var tw := btn.create_tween().set_parallel()
	btn.pivot_offset = btn.size * 0.5
	tw.tween_property(btn, "rotation_degrees", -1.0 if is_zero_approx(y) else 0.0, 0.07)
	btn.set_meta("hover_motion", tw)
	tw.tween_property(btn, "position:y", y, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

static func launch(view, mi: MeshInstance3D, shadow: MeshInstance3D, seat: int, origin: Vector2, rate: float, impact: Callable) -> void:
	var crisp := Settings.crisp_discard
	var end := mi.position
	var final_rot := mi.quaternion
	var start: Vector3
	var initial: Quaternion
	var initial_scale := 1.0
	if seat == 0:
		# The hand is a 960x540 Control. Project its actual button centre into the
		# native-resolution SubViewport, even on a scaled or ultrawide window.
		var camera: Camera3D = view._camera
		var ratio: Vector2 = Vector2(view._viewport.size) / view.size
		var screen := origin if origin != Vector2.ZERO else Vector2(421, 504)
		start = camera.project_position(screen * ratio, 8.0)
		var edge := camera.project_position((screen + Vector2(43, 0)) * ratio, 8.0)
		initial_scale = start.distance_to(edge) / view.TILE_W
		initial = (camera.global_basis * Basis(Vector3.RIGHT, PI * 0.5)).get_rotation_quaternion()
	else:
		# Concealed hands always use a common take-off point. No hidden order leaks.
		start = [Vector3.ZERO, Vector3(4.40, 0.36, 0), Vector3(0, 0.36, -4.40), Vector3(-4.40, 0.36, 0)][seat]
		initial = Basis.from_euler(Vector3(-1.35, seat * PI * 0.5, 0)).get_rotation_quaternion()
	var shadow_end := shadow.position
	var footprint := shadow.scale
	var distance_factor := clampf((start.distance_to(end) - 3.5) * 0.015, -0.035, 0.02)
	var tw := mi.create_tween().set_speed_scale(rate / (1.0 + distance_factor))
	mi.set_meta("airborne", true)
	var step := func(t: float):
		var u := t / 0.82
		var k := 1.0 - pow(1.0 - minf(u, 1.0), 1.65)
		var drop := clampf((t - 0.82) / 0.18, 0.0, 1.0)
		var height := (0.62 if seat == 0 else 0.82) * sin(PI * k) + 0.16 * (k - drop * drop)
		if crisp:
			k = 1.0 - pow(1.0-t,1.32)
			height = (0.39 if seat == 0 else 0.51)*sin(PI*k) + 0.13*(t-pow(t,6.0))
		mi.position = start.lerp(end, k) + Vector3.UP * height
		mi.quaternion = initial.slerp(final_rot, smoothstep(0.0, 0.80 if crisp else 0.93, t))
		mi.scale = Vector3.ONE * lerpf(initial_scale, 1.0, k)
		shadow.visible = k > 0.45
		shadow.position = shadow_end + Vector3(mi.position.x - end.x, 0, mi.position.z - end.z)
		shadow.scale = footprint * lerpf(0.52, 1.0, smoothstep(0.55, 1.0, t))
	step.call(0.0)
	tw.tween_method(step, 0.0, 1.0, 0.148 if crisp else IMPACT)
	tw.tween_callback(func():
		mi.position = end
		mi.quaternion = final_rot
		mi.scale = Vector3.ONE
		if impact.is_valid():
			impact.call()
	)
	tw.tween_method(func(t: float):
		mi.position.y = end.y + (0.003 if crisp else 0.013) * sin(PI * t)
	, 0.0, 1.0, 0.016 if crisp else SETTLE)
	tw.tween_callback(func():
		mi.remove_meta("airborne")
		mi.position = end
		if view._current_hl_type >= 0:
			view.highlight_tile_type(view._current_hl_type)
	)
