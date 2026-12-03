class_name AnimatedPortrait
extends TextureRect
## Multi-frame pixel-art character animator for both Title/Select half-body portraits
## and in-game HUD avatars.
## Features:
##   - Pixel-locked 3-stage eye blinking (with occasional natural double-blinks)
##   - Smooth 4-to-5 stage character signature actions with subtle keyframe crossfading
##   - Seamless zoom-crossfade transitions when switching battle expressions
##     (neutral <-> confident <-> sweat), eliminating harsh 2-image snapping
##   - Continuous 60 FPS procedural overlay effects (twinkling sparkles & diagonal sheen
##     for confident; smoothly gliding sweatdrop & gentle tremor for sweat)

enum State { IDLE, BLINK, ACTION }

var mode: String = "half" # "half" or "avatar"
var profile: CharacterProfile = null
var expression: String = "neutral"

var _state: State = State.IDLE
var _rng := RandomNumberGenerator.new()
var _blink_cooldown: float = 2.6
var _action_cooldown: float = 4.2
var _step_timer: float = 0.0
var _step_idx: int = 0
var _seq_frames: Array[Texture2D] = []
var _seq_durs: Array[float] = []

## Smooth crossfade layer & 60 FPS procedural expression VFX overlay
var _fade_rect: TextureRect = null
var _fade_tween: Tween = null
var _fx_overlay: Control = null
var _fx_time: float = 0.0
var _sway_px: float = 0.0

func _ready() -> void:
	_rng.randomize()
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_blink_cooldown = _rng.randf_range(1.6, 4.0)
	_action_cooldown = _rng.randf_range(3.5, 6.5)
	_ensure_layers()

func _ensure_layers() -> void:
	if _fade_rect == null:
		_fade_rect = TextureRect.new()
		_fade_rect.name = "CrossfadeOverlay"
		_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fade_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_fade_rect.expand_mode = expand_mode
		_fade_rect.stretch_mode = stretch_mode
		_fade_rect.visible = false
		add_child(_fade_rect)

	if _fx_overlay == null:
		_fx_overlay = Control.new()
		_fx_overlay.name = "ExpressionFxOverlay"
		_fx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_fx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fx_overlay.draw.connect(_draw_expression_fx)
		add_child(_fx_overlay)

func setup(p: CharacterProfile, anim_mode: String = "half") -> void:
	profile = p
	mode = anim_mode
	expression = "neutral"
	_state = State.IDLE
	_seq_frames.clear()
	_seq_durs.clear()
	_fx_time = 0.0
	_sway_px = 0.0
	_blink_cooldown = _rng.randf_range(1.5, 3.6)
	_action_cooldown = _rng.randf_range(3.2, 6.0)
	if _fade_rect != null:
		_fade_rect.visible = false
	_apply_base_texture()
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()

func set_expression(expr: String) -> void:
	if expression == expr:
		return
	var prev_expr := expression
	var prev_tex := texture
	expression = expr
	_state = State.IDLE
	_seq_frames.clear()
	_seq_durs.clear()
	_fx_time = 0.0
	_sway_px = 0.0
	_apply_base_texture()

	# Smooth camera-guided crossfade between neutral (medium shot) and confident/sweat (close-up)
	if is_inside_tree() and prev_tex != null and prev_tex != texture:
		var zoom_target := 1.0
		if mode == "avatar":
			if prev_expr == "neutral" and expr != "neutral":
				zoom_target = 1.12
			elif prev_expr != "neutral" and expr == "neutral":
				zoom_target = 0.90
		_play_crossfade(prev_tex, 0.19, zoom_target)
	if _fx_overlay != null:
		_fx_overlay.queue_redraw()

func _play_crossfade(old_tex: Texture2D, duration: float, end_scale: float = 1.0) -> void:
	if not is_inside_tree() or old_tex == null or old_tex == texture:
		return
	_ensure_layers()
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_rect.texture = old_tex
	_fade_rect.expand_mode = expand_mode
	_fade_rect.stretch_mode = stretch_mode
	_fade_rect.pivot_offset = size * 0.5
	_fade_rect.scale = Vector2.ONE
	_fade_rect.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_fade_rect.visible = true

	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(_fade_rect, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if absf(end_scale - 1.0) > 0.005:
		_fade_tween.tween_property(_fade_rect, "scale", Vector2(end_scale, end_scale), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade_tween.set_parallel(false)
	_fade_tween.tween_callback(func():
		if is_instance_valid(_fade_rect):
			_fade_rect.visible = false
			_fade_rect.scale = Vector2.ONE
	)

func trigger_action() -> void:
	if profile == null:
		return
	if mode == "half":
		if profile.half_action_frames.is_empty():
			return
		_state = State.ACTION
		_seq_frames.clear()
		_seq_durs.clear()
		var af := profile.half_action_frames
		var durs := profile.half_action_durs
		var is_dense := af.size() > 5
		for i in range(af.size()):
			_seq_frames.append(af[i])
			if i < durs.size() and durs[i] > 0.0:
				_seq_durs.append(durs[i])
			elif is_dense:
				_seq_durs.append(0.075)
			else:
				_seq_durs.append(0.30 if i == 2 else (0.14 if i == 1 else 0.10))
		_start_sequence()
	else:
		if expression != "neutral" or profile.avatar_action_frames.is_empty():
			return
		_state = State.ACTION
		_seq_frames.clear()
		_seq_durs.clear()
		var af := profile.avatar_action_frames
		var durs := profile.avatar_action_durs
		if profile.avatar_action_lead_in != null:
			_seq_frames.append(profile.avatar_action_lead_in)
			_seq_durs.append(0.09)
		var is_dense := af.size() > 3
		for i in range(af.size()):
			_seq_frames.append(af[i])
			if i < durs.size() and durs[i] > 0.0:
				_seq_durs.append(durs[i])
			elif is_dense:
				_seq_durs.append(0.085)
			else:
				_seq_durs.append(0.24 if i == 0 else 0.18)
		if profile.avatar_action_lead_out != null:
			_seq_frames.append(profile.avatar_action_lead_out)
			_seq_durs.append(0.09)
		_start_sequence()

func _trigger_blink() -> void:
	if profile == null:
		return
	if mode == "half":
		if profile.half_blink_frames.size() >= 2:
			_state = State.BLINK
			var f1 := profile.half_blink_frames[0]
			var f2 := profile.half_blink_frames[1]
			_seq_frames = [f1, f2, f1]
			_seq_durs = [0.055, 0.085, 0.055]
			if _rng.randf() < 0.22:
				_seq_frames.append_array([profile.portrait_half, f1, f2, f1])
				_seq_durs.append_array([0.09, 0.05, 0.075, 0.05])
			_start_sequence()
	else:
		if expression != "neutral":
			return
		if profile.avatar_blink_half_tex != null and profile.avatar_blink_tex != null:
			_state = State.BLINK
			var h1 := profile.avatar_blink_half_tex
			var c2 := profile.avatar_blink_tex
			_seq_frames = [h1, c2, h1]
			_seq_durs = [0.045, 0.085, 0.045]
			if _rng.randf() < 0.22:
				_seq_frames.append_array([profile.get_avatar("neutral"), h1, c2, h1])
				_seq_durs.append_array([0.085, 0.045, 0.075, 0.045])
			_start_sequence()
		elif profile.avatar_blink_tex != null:
			_state = State.BLINK
			_seq_frames = [profile.avatar_blink_tex]
			_seq_durs = [0.11]
			_start_sequence()

func _start_sequence() -> void:
	if _seq_frames.is_empty():
		_state = State.IDLE
		_apply_base_texture()
		return
	var prev_tex := texture
	_step_idx = 0
	_step_timer = _seq_durs[0]
	texture = _seq_frames[0]
	if _state == State.ACTION and prev_tex != null:
		var fade_dur := 0.025 if _seq_frames.size() > 5 else 0.055
		_play_crossfade(prev_tex, fade_dur, 1.0)

func _apply_base_texture() -> void:
	if profile == null:
		return
	if mode == "half":
		texture = profile.portrait_half
	else:
		texture = profile.get_avatar(expression)

func _process(delta: float) -> void:
	if profile == null:
		return

	# Non-neutral avatar expressions: smooth 60 FPS procedural effects (no 2-frame GIF toggling!)
	if mode == "avatar" and expression != "neutral":
		_fx_time += delta
		if expression == "sweat":
			# Subtle organic tension shiver on sweat state without jagged pixel snapping
			_sway_px = sin(_fx_time * 18.0) * 0.45 * (0.5 + 0.5 * sin(_fx_time * 3.1))
		else:
			_sway_px = 0.0
		if _fx_overlay != null:
			_fx_overlay.queue_redraw()
		return

	if _state != State.IDLE:
		_step_timer -= delta
		if _step_timer <= 0.0:
			var prev_tex := texture
			var was_action := (_state == State.ACTION)
			_step_idx += 1
			if _step_idx >= _seq_frames.size():
				_state = State.IDLE
				_apply_base_texture()
			else:
				_step_timer = _seq_durs[_step_idx]
				texture = _seq_frames[_step_idx]
			if was_action and prev_tex != null and prev_tex != texture:
				var fade_dur := 0.025 if _seq_frames.size() > 5 else 0.055
				_play_crossfade(prev_tex, fade_dur, 1.0)
		return

	# Idle timers for natural blink & periodic signature pose
	_blink_cooldown -= delta
	_action_cooldown -= delta
	if _action_cooldown <= 0.0:
		_action_cooldown = _rng.randf_range(4.8, 8.2)
		_blink_cooldown = maxf(_blink_cooldown, 1.4)
		trigger_action()
	elif _blink_cooldown <= 0.0:
		_blink_cooldown = _rng.randf_range(2.4, 5.2)
		_trigger_blink()

func _draw_expression_fx() -> void:
	if _fx_overlay == null or profile == null or mode != "avatar" or expression == "neutral":
		return
	var sz := _fx_overlay.size
	if sz.x < 8.0 or sz.y < 8.0:
		return
	var u := minf(sz.x, sz.y) / 64.0

	if expression == "confident":
		var acc := profile.accent_color
		# 1. Subtle diagonal luminous sheen sweeping smoothly across the portrait
		var sweep_phase := fmod(_fx_time * 0.42, 1.0)
		if sweep_phase < 0.48:
			var sp := sweep_phase / 0.48
			var cx := lerpf(-sz.x * 0.35, sz.x * 1.35, sp)
			var bw := sz.x * 0.16
			var pts := PackedVector2Array([
				Vector2(cx - bw, 0.0),
				Vector2(cx + bw, 0.0),
				Vector2(cx + bw - sz.y * 0.45, sz.y),
				Vector2(cx - bw - sz.y * 0.45, sz.y),
			])
			var sa := sin(sp * PI) * 0.16
			_fx_overlay.draw_colored_polygon(pts, Color(acc.r, acc.g, acc.b, sa))

		# 2. Soft breathing warm corner rim glow
		var rim_a := 0.06 + 0.05 * (0.5 + 0.5 * sin(_fx_time * 3.4))
		_fx_overlay.draw_rect(Rect2(Vector2.ZERO, Vector2(sz.x, 2.0 * u)), Color(acc.r, acc.g, acc.b, rim_a))
		_fx_overlay.draw_rect(Rect2(Vector2(0.0, sz.y - 2.0 * u), Vector2(sz.x, 2.0 * u)), Color(acc.r, acc.g, acc.b, rim_a))

		# 3. Three smoothly pulsing & drifting 4-point pixel sparkles
		var stars := [
			[0.16, 0.20, 0.0, 4.4],
			[0.84, 0.26, 2.1, 3.6],
			[0.82, 0.78, 4.2, 3.2],
		]
		for st in stars:
			var pulse := 0.5 + 0.5 * sin(_fx_time * 4.4 + float(st[2]))
			var alpha := 0.22 + 0.78 * pulse * pulse
			var rad := float(st[3]) * u * (0.55 + 0.55 * pulse)
			var sx := float(st[0]) * sz.x
			var sy := float(st[1]) * sz.y - pulse * 2.2 * u
			_draw_pixel_sparkle(_fx_overlay, Vector2(sx, sy), rad, acc, alpha)

	elif expression == "sweat":
		# 1. Subtle cool-blue top tension vignette pulse
		var top_a := 0.10 + 0.07 * (0.5 + 0.5 * sin(_fx_time * 5.2))
		for k in range(4):
			var frac := 1.0 - float(k) / 4.0
			_fx_overlay.draw_rect(
				Rect2(0.0, float(k) * 3.0 * u, sz.x, 3.2 * u),
				Color(0.20, 0.56, 0.96, top_a * frac)
			)

		# 2. Smoothly gliding cyan anime sweatdrop along upper-right temple
		var drop_p := fmod(_fx_time * 0.78, 1.0)
		var drop_ease := drop_p * drop_p
		var drop_a := 1.0
		if drop_p < 0.14:
			drop_a = drop_p / 0.14
		elif drop_p > 0.76:
			drop_a = (1.0 - drop_p) / 0.24
		var dx := sz.x * 0.88 + _sway_px
		var dy := lerpf(sz.y * 0.28, sz.y * 0.58, drop_ease)
		var dr := 2.0 * u
		# Outer soft rim + bright cyan body + crisp white specular glint
		_fx_overlay.draw_circle(Vector2(dx, dy + dr * 0.35), dr * 1.15, Color(0.08, 0.28, 0.58, 0.55 * drop_a))
		var tip := PackedVector2Array([
			Vector2(dx, dy - dr * 1.35),
			Vector2(dx + dr * 0.92, dy + dr * 0.30),
			Vector2(dx - dr * 0.92, dy + dr * 0.30),
		])
		_fx_overlay.draw_colored_polygon(tip, Color(0.45, 0.88, 1.0, 0.88 * drop_a))
		_fx_overlay.draw_circle(Vector2(dx, dy + dr * 0.35), dr * 0.90, Color(0.45, 0.88, 1.0, 0.90 * drop_a))
		_fx_overlay.draw_circle(Vector2(dx - dr * 0.26, dy + dr * 0.12), dr * 0.32, Color(1.0, 1.0, 1.0, 0.92 * drop_a))

func _draw_pixel_sparkle(canvas: Control, center: Vector2, radius: float, accent: Color, alpha: float) -> void:
	var t := maxf(1.0, radius * 0.26)
	var ray_col := Color(accent.r, accent.g, accent.b, alpha * 0.82)
	var core_col := Color(1.0, 1.0, 1.0, alpha)
	# Horizontal & vertical tapered rays
	canvas.draw_rect(Rect2(center.x - radius, center.y - t * 0.5, radius * 2.0, t), ray_col)
	canvas.draw_rect(Rect2(center.x - t * 0.5, center.y - radius, t, radius * 2.0), ray_col)
	# Bright white center cross
	var cr := radius * 0.48
	canvas.draw_rect(Rect2(center.x - cr, center.y - t * 0.5, cr * 2.0, t), core_col)
	canvas.draw_rect(Rect2(center.x - t * 0.5, center.y - cr, t, cr * 2.0), core_col)
