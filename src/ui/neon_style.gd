class_name NeonStyle
extends RefCounted
## Pixel-crisp Neon Mahjong Parlor UI StyleBox and button helpers.
## All font sizes strictly use integer multiples of Ark Pixel 12px (12, 24, 36).

const BG_DARK := Color("#0c1220")
const BG_PANEL := Color("#10182b")
const BG_PANEL_ALT := Color("#162138")
const FELT_DARK := Color("#134234")
const FELT_MID := Color("#1a5846")
const WOOD_DARK := Color("#2e1812")
const WOOD_MID := Color("#4b261b")
const NEON_CYAN := Color("#38e8ff")
const NEON_AMBER := Color("#ffb84d")
const NEON_PURPLE := Color("#b86bff")
const NEON_MAGENTA := Color("#ff62c8")
const NEON_CRIMSON := Color("#ff3b5c")
const NEON_GREEN := Color("#3de896")
const TEXT_MAIN := Color("#f4f6fb")
const TEXT_DIM := Color("#8ea2c0")

static func snap_font_size(size: int) -> int:
	if size >= 30:
		return 36
	if size >= 18:
		return 24
	return 12

static func panel(border_color: Color = NEON_CYAN, bg: Color = BG_PANEL, border_w: int = 2, pad: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_color
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 2
	sb.shadow_offset = Vector2(0, 2)
	return sb

static func make_button(text: String, accent: Color = NEON_CYAN, min_size: Vector2 = Vector2(72, 26), font_size: int = 12) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	apply_button_style(btn, accent, font_size)
	return btn

static func apply_button_style(btn: Button, accent: Color, font_size: int = 12) -> void:
	var fs := snap_font_size(font_size)
	var normal := panel(accent, Color(accent.r * 0.14 + 0.05, accent.g * 0.14 + 0.06, accent.b * 0.14 + 0.10, 0.96), 2, 4)
	var hover := panel(accent.lightened(0.25), Color(accent.r * 0.28 + 0.07, accent.g * 0.28 + 0.08, accent.b * 0.28 + 0.12, 0.98), 2, 4)
	var pressed := panel(Color.WHITE, Color(accent.r * 0.42, accent.g * 0.42, accent.b * 0.42, 1.0), 2, 4)
	var disabled := panel(Color("#3a4559"), Color("#121722", 0.7), 1, 4)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", TEXT_MAIN)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color("#56647a"))
	btn.add_theme_font_size_override("font_size", fs)

static var _speaker_tex_cache: Dictionary = {}
static var _grabber_tex_cache: Dictionary = {}
static var _gear_tex_cache: Dictionary = {}
static var _question_tex_cache: Dictionary = {}
static var _power_tex_cache: Dictionary = {}
static var _close_x_tex_cache: Dictionary = {}
static var _play_tex_cache: Dictionary = {}
static var _pause_tex_cache: Dictionary = {}
static var _bookmark_tex_cache: Dictionary = {}

static func get_play_icon(col: Color = Color("#f4f6fb")) -> ImageTexture:
	var key := col.to_html(true)
	if _play_tex_cache.has(key):
		return _play_tex_cache[key]
	var im := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var rows := [
		"............",
		"..##........",
		"..####......",
		"..######....",
		"..########..",
		"..#########.",
		"..#########.",
		"..########..",
		"..######....",
		"..####......",
		"..##........",
		"............",
	]
	for y in range(12):
		var r: String = rows[y]
		for x in range(12):
			if r[x] == "#":
				im.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(im)
	_play_tex_cache[key] = tex
	return tex

static func get_pause_icon(col: Color = Color("#f4f6fb")) -> ImageTexture:
	var key := col.to_html(true)
	if _pause_tex_cache.has(key):
		return _pause_tex_cache[key]
	var im := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var rows := [
		"............",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"..###..###..",
		"............",
	]
	for y in range(12):
		var r: String = rows[y]
		for x in range(12):
			if r[x] == "#":
				im.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(im)
	_pause_tex_cache[key] = tex
	return tex

static func apply_label(lbl: Label, size: int = 12, color: Color = TEXT_MAIN) -> void:
	lbl.add_theme_font_size_override("font_size", snap_font_size(size))
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)

static func get_speaker_icon(muted: bool, accent: Color) -> ImageTexture:
	var key := "%s:%s" % ["mute" if muted else "on", accent.to_html(false)]
	if _speaker_tex_cache.has(key):
		return _speaker_tex_cache[key]

	var im := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var body_col := Color("#5f6d87") if muted else Color("#f4f6fb")
	var wave_col := accent
	var x_col := Color("#ff4d6a")

	# Pixel speaker cone (x=2..7)
	var rows := [
		"..............",
		".......#......",
		"......##......",
		".....###......",
		"..######......",
		"..######......",
		"..######......",
		"..######......",
		"..######......",
		"..######......",
		".....###......",
		"......##......",
		".......#......",
		"..............",
	]
	for y in range(14):
		var r: String = rows[y]
		for x in range(14):
			if r[x] == "#":
				im.set_pixel(x, y, body_col)

	if muted:
		for i in range(5):
			im.set_pixel(9 + i, 4 + i, x_col)
			im.set_pixel(13 - i, 4 + i, x_col)
	else:
		# Two crisp pixel sound arcs
		for p in [Vector2i(9, 5), Vector2i(10, 6), Vector2i(10, 7), Vector2i(9, 8)]:
			im.set_pixel(p.x, p.y, wave_col)
		for p in [Vector2i(11, 3), Vector2i(12, 4), Vector2i(12, 5), Vector2i(12, 6), Vector2i(12, 7), Vector2i(12, 8), Vector2i(12, 9), Vector2i(11, 10)]:
			im.set_pixel(p.x, p.y, wave_col)

	var tex := ImageTexture.create_from_image(im)
	_speaker_tex_cache[key] = tex
	return tex

static func _get_slider_grabber(accent: Color, w: int = 14, h: int = 18) -> ImageTexture:
	var key := "%s_%dx%d" % [accent.to_html(false), w, h]
	if _grabber_tex_cache.has(key):
		return _grabber_tex_cache[key]
	var bevel := 3
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var inside := func(px: int, py: int) -> bool:
		if px < 0 or px >= w or py < 0 or py >= h:
			return false
		var dx := mini(px, w - 1 - px)
		var dy := mini(py, h - 1 - py)
		return (dx + dy) >= bevel
	for y in range(h):
		for x in range(w):
			if not inside.call(x, y):
				continue
			var is_edge: bool = (not inside.call(x - 1, y)) or (not inside.call(x + 1, y)) or (not inside.call(x, y - 1)) or (not inside.call(x, y + 1))
			if is_edge:
				im.set_pixel(x, y, Color("#080d18"))
			elif y <= 2 or (x <= 2 and y < h - 3):
				im.set_pixel(x, y, accent.lightened(0.42))
			elif y >= h - 3 or (x >= w - 3 and y > 2):
				im.set_pixel(x, y, accent.darkened(0.38))
			elif w >= 28 and (x in [w / 2 - 4, w / 2, w / 2 + 4]) and y >= 5 and y <= h - 6:
				im.set_pixel(x, y, Color("#0a101d"))
			elif y == 3:
				im.set_pixel(x, y, accent.lightened(0.18))
			else:
				im.set_pixel(x, y, accent)
	var tex := ImageTexture.create_from_image(im)
	_grabber_tex_cache[key] = tex
	return tex

static func make_audio_slider_row(
	label_text: String,
	accent: Color,
	initial_enabled: bool,
	initial_volume: float,
	on_toggle: Callable,
	on_slide: Callable,
	on_commit: Callable
) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var mute_btn := Button.new()
	mute_btn.custom_minimum_size = Vector2(28, 24)
	mute_btn.focus_mode = Control.FOCUS_NONE
	mute_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.add_child(mute_btn)

	var icon_tr := TextureRect.new()
	icon_tr.set_anchors_preset(Control.PRESET_CENTER)
	icon_tr.custom_minimum_size = Vector2(14, 14)
	icon_tr.size = Vector2(14, 14)
	icon_tr.position = Vector2(-7, -7)
	icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mute_btn.add_child(icon_tr)

	var name_lbl := Label.new()
	name_lbl.text = label_text
	name_lbl.custom_minimum_size = Vector2(78, 0)
	name_lbl.clip_text = true
	row.add_child(name_lbl)

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = clampf(initial_volume, 0.0, 1.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(96, 18)
	slider.focus_mode = Control.FOCUS_NONE
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.add_child(slider)

	var pct_lbl := Label.new()
	pct_lbl.custom_minimum_size = Vector2(36, 0)
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(pct_lbl)

	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#0c1424")
	track_sb.border_color = Color("#2a3d61")
	track_sb.set_border_width_all(1)
	track_sb.set_corner_radius_all(2)
	track_sb.content_margin_top = 4
	track_sb.content_margin_bottom = 4

	var fill_active_sb := StyleBoxFlat.new()
	fill_active_sb.bg_color = accent
	fill_active_sb.set_corner_radius_all(2)
	fill_active_sb.content_margin_top = 4
	fill_active_sb.content_margin_bottom = 4

	var fill_muted_sb := StyleBoxFlat.new()
	fill_muted_sb.bg_color = Color("#3a4861")
	fill_muted_sb.set_corner_radius_all(2)
	fill_muted_sb.content_margin_top = 4
	fill_muted_sb.content_margin_bottom = 4

	slider.add_theme_stylebox_override("slider", track_sb)

	var sync_visual := func(enabled: bool, vol: float) -> void:
		var is_muted := (not enabled) or (vol <= 0.001)
		var btn_acc := Color("#465570") if is_muted else accent
		apply_button_style(mute_btn, btn_acc, 12)
		icon_tr.texture = get_speaker_icon(is_muted, accent)
		apply_label(name_lbl, 12, Color("#73829e") if is_muted else accent)
		var col_use := Color("#4e5e7a") if is_muted else accent
		var fill_sb := fill_muted_sb if is_muted else fill_active_sb
		slider.add_theme_stylebox_override("grabber_area", fill_sb)
		slider.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
		var g_tex := _get_slider_grabber(col_use)
		slider.add_theme_icon_override("grabber", g_tex)
		slider.add_theme_icon_override("grabber_highlight", _get_slider_grabber(col_use.lightened(0.20)))
		slider.set_value_no_signal(clampf(vol, 0.0, 1.0))
		pct_lbl.text = "OFF" if is_muted else ("%d%%" % int(roundf(vol * 100.0)))
		apply_label(pct_lbl, 12, Color("#6a7994") if is_muted else TEXT_MAIN)

	sync_visual.call(initial_enabled, initial_volume)

	mute_btn.pressed.connect(func():
		on_toggle.call()
	)
	slider.value_changed.connect(func(v: float):
		on_slide.call(v)
	)
	slider.drag_ended.connect(func(_changed: bool):
		on_commit.call()
	)

	return {
		"row": row,
		"mute_btn": mute_btn,
		"slider": slider,
		"pct_lbl": pct_lbl,
		"name_lbl": name_lbl,
		"sync": sync_visual,
	}

static func make_setting_audio_row(kind: String, on_updated: Callable = Callable()) -> Dictionary:
	var cfgs := {
		"bgm": {"i18n": "opt_bgm", "accent": NEON_MAGENTA, "en_prop": "bgm_enabled", "vol_prop": "bgm_volume"},
		"voice": {"i18n": "opt_voice", "accent": NEON_AMBER, "en_prop": "voice_enabled", "vol_prop": "voice_volume"},
		"sound": {"i18n": "opt_sound", "accent": NEON_GREEN, "en_prop": "sound_enabled", "vol_prop": "sound_volume"},
	}
	var cfg: Dictionary = cfgs[kind]
	var en_prop: String = cfg["en_prop"]
	var vol_prop: String = cfg["vol_prop"]
	var accent: Color = cfg["accent"]
	var i18n_key: String = cfg["i18n"]

	var ctrl_ref: Dictionary = {}
	ctrl_ref.merge(make_audio_slider_row(
		I18n.t(i18n_key), accent,
		bool(Settings.get(en_prop)), float(Settings.get(vol_prop)),
		func():
			var next_en := not bool(Settings.get(en_prop))
			Settings.set(en_prop, next_en)
			if next_en and float(Settings.get(vol_prop)) <= 0.05:
				Settings.set(vol_prop, 0.75)
			Settings.save_settings()
			SfxManager.play("hover")
			ctrl_ref["sync"].call(bool(Settings.get(en_prop)), float(Settings.get(vol_prop)))
			if on_updated.is_valid():
				on_updated.call(),
		func(v: float):
			Settings.set(vol_prop, v)
			if v > 0.001:
				Settings.set(en_prop, true)
			Settings.notify_settings_changed()
			ctrl_ref["sync"].call(bool(Settings.get(en_prop)), float(Settings.get(vol_prop))),
		func():
			Settings.save_settings()
			if kind == "sound":
				SfxManager.play("hover")
			if on_updated.is_valid():
				on_updated.call()
	))
	ctrl_ref["i18n_key"] = i18n_key
	ctrl_ref["en_prop"] = en_prop
	ctrl_ref["vol_prop"] = vol_prop
	return ctrl_ref

static func make_chamfered_bezel_tex(w: int, h: int, cut: int = 3) -> ImageTexture:
	# Compact pixel-beveled cyber chassis texture matching the octagonal center compass
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	for y in range(h):
		for x in range(w):
			var d_edge := mini(mini(x, w - 1 - x), mini(y, h - 1 - y))
			var d_diag := mini(
				mini(x + y - cut, (w - 1 - x) + y - cut),
				mini(x + (h - 1 - y) - cut, (w - 1 - x) + (h - 1 - y) - cut)
			)
			var d := mini(d_edge, d_diag)
			if d < 0:
				continue
			var col := Color("#121a2d")
			if d == 0:
				col = Color("#080c16")
			elif d == 1:
				if x <= 2 and y > cut and y < h - 1 - cut:
					col = Color("#34b8d6")
				elif x >= w - 3 and y > cut and y < h - 1 - cut:
					col = Color("#d98f32")
				elif y <= 2:
					col = Color("#5472ab")
				else:
					col = Color("#28395c")
			elif d == 2:
				col = Color("#1d2b47")
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)

static func make_rounded_bezel_tex(w: int, h: int, radius: float = 5.5) -> ImageTexture:
	# Rounded pixel-beveled chassis texture matching the rounded corners of hand tiles
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var hx := float(w - 1) * 0.5
	var hy := float(h - 1) * 0.5
	var r := minf(radius, minf(hx, hy))
	for y in range(h):
		for x in range(w):
			var px := absf(float(x) - hx) - (hx - r)
			var py := absf(float(y) - hy) - (hy - r)
			var dist_out := Vector2(maxf(px, 0.0), maxf(py, 0.0)).length() + minf(maxf(px, py), 0.0) - r
			if dist_out > 0.35:
				continue
			var col := Color("#121a2d")
			if dist_out > -0.75:
				col = Color("#080c16")
			elif dist_out > -1.85:
				if float(x) <= 2.5 and float(y) > r and float(y) < float(h - 1) - r:
					col = Color("#34b8d6")
				elif float(x) >= float(w) - 3.5 and float(y) > r and float(y) < float(h - 1) - r:
					col = Color("#d98f32")
				elif float(y) <= 2.5:
					col = Color("#5472ab")
				else:
					col = Color("#28395c")
			elif dist_out > -2.85:
				col = Color("#1d2b47")
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)

static func get_gear_icon(tint: Color = Color("#b8c8df")) -> ImageTexture:
	## 24x24 symmetrical 8-tooth metallic pixel-art gear icon for the top-right table button.
	var key := "24:" + tint.to_html(false)
	if _gear_tex_cache.has(key):
		return _gear_tex_cache[key]
	var sz := 24
	var center := 11.5
	var r_hole := 3.35
	var r_ring := 5.45
	var r_body := 7.65
	var r_tip := 10.65

	var mask: Array[bool] = []
	mask.resize(sz * sz)
	mask.fill(false)

	for y in range(sz):
		var dy := float(y) - center
		for x in range(sz):
			var dx := float(x) - center
			var r := sqrt(dx * dx + dy * dy)
			if r < r_hole or r > r_tip:
				continue
			var inside := false
			if r <= r_body:
				inside = true
			else:
				var ang := atan2(dy, dx)
				var step := PI * 0.25
				var d_ang := absf(fposmod(ang + step * 0.5, step) - step * 0.5)
				var t := clampf((r - r_body) / (r_tip - r_body), 0.0, 1.0)
				var half_w := lerpf(0.215, 0.140, t)
				if d_ang <= half_w:
					inside = true
			mask[y * sz + x] = inside

	var im := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	for y in range(sz):
		var dy := float(y) - center
		for x in range(sz):
			var dx := float(x) - center
			if mask[y * sz + x]:
				var r := sqrt(dx * dx + dy * dy)
				# Top-left metallic light direction
				var lit := (-dx * 0.68 - dy * 0.73) / r_tip
				var c := tint
				if r < r_ring:
					# Slightly recessed inner hub collar with crisp rim contrast
					c = tint.darkened(0.14)
					if lit > 0.12:
						c = tint.lightened(0.08)
					elif lit < -0.18:
						c = tint.darkened(0.30)
				else:
					if lit > 0.32:
						c = tint.lightened(0.30)
					elif lit > 0.05:
						c = tint.lightened(0.12)
					elif lit < -0.35:
						c = tint.darkened(0.30)
					elif lit < -0.10:
						c = tint.darkened(0.14)
				im.set_pixel(x, y, c)
			else:
				var adj := false
				for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + off.x
					var ny: int = y + off.y
					if nx >= 0 and nx < sz and ny >= 0 and ny < sz and mask[ny * sz + nx]:
						adj = true
						break
				if adj:
					im.set_pixel(x, y, Color("#0d1422", 0.92))
	var tex := ImageTexture.create_from_image(im)
	_gear_tex_cache[key] = tex
	return tex

static func _rasterize_outlined_icon_18x18(rows: Array, highlight_col: Color, body_col: Color) -> ImageTexture:
	var im := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	for y in range(18):
		var r: String = rows[y]
		for x in range(18):
			if r[x] == "#":
				im.set_pixel(x, y, highlight_col if (x + y <= 14 or y <= 2) else body_col)
			else:
				var adj := false
				for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + off.x
					var ny: int = y + off.y
					if nx >= 0 and nx < 18 and ny >= 0 and ny < 18 and rows[ny][nx] == "#":
						adj = true
						break
				if adj:
					im.set_pixel(x, y, Color("#111722"))
	return ImageTexture.create_from_image(im)

static func get_question_icon(accent: Color = NEON_AMBER) -> ImageTexture:
	## Bold 18x18 pixel-art '?' icon for the square top-right Guide button.
	var key := accent.to_html(false)
	if _question_tex_cache.has(key):
		return _question_tex_cache[key]
	var rows := [
		"..................",
		".....########.....",
		"...############...",
		"..####......####..",
		"..###........###..",
		"..###........###..",
		"............###...",
		"..........####....",
		"........####......",
		".......###........",
		".......###........",
		".......###........",
		"..................",
		".......###........",
		".......###........",
		".......###........",
		"..................",
		"..................",
	]
	var tex := _rasterize_outlined_icon_18x18(rows, Color("#fff3db"), accent.lightened(0.35))
	_question_tex_cache[key] = tex
	return tex

static func get_power_icon(accent: Color = NEON_CRIMSON) -> ImageTexture:
	## Crisp 18x18 pixel-art power symbol for the square bottom-right Quit button.
	var key := accent.to_html(false)
	if _power_tex_cache.has(key):
		return _power_tex_cache[key]
	var rows := [
		"..................",
		"........##........",
		"........##........",
		"....##..##..##....",
		"...###..##..###...",
		"..###...##...###..",
		"..##....##....##..",
		".###....##....###.",
		".##............##.",
		".##............##.",
		".##............##.",
		".###..........###.",
		"..###........###..",
		"...####....####...",
		"....##########....",
		"......######......",
		"..................",
		"..................",
	]
	var tex := _rasterize_outlined_icon_18x18(rows, Color("#ffe6eb"), accent.lightened(0.38))
	_power_tex_cache[key] = tex
	return tex

static func get_close_x_icon(accent: Color = NEON_CRIMSON) -> ImageTexture:
	## Crisp symmetrical 18x18 pixel-art red 'X' icon for square delete buttons.
	var key := accent.to_html(false)
	if _close_x_tex_cache.has(key):
		return _close_x_tex_cache[key]
	var rows := [
		"..................",
		"..................",
		"..###........###..",
		"..####......####..",
		"...####....####...",
		"....####..####....",
		".....########.....",
		"......######......",
		".......####.......",
		".......####.......",
		"......######......",
		".....########.....",
		"....####..####....",
		"...####....####...",
		"..####......####..",
		"..###........###..",
		"..................",
		"..................",
	]
	var tex := _rasterize_outlined_icon_18x18(rows, accent.lightened(0.32), accent)
	_close_x_tex_cache[key] = tex
	return tex

static func make_language_row(compact: bool = false, height: int = 25, on_changed: Callable = Callable()) -> Dictionary:
	## Shared 4-locale button row ordered strictly: zh_CN -> zh_TW -> en -> ja.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4 if compact else 6)
	var labels := (
		{"zh_CN": "简体", "zh_TW": "繁體", "en": "EN", "ja": "日本語"}
		if compact else
		{"zh_CN": "简体中文", "zh_TW": "繁體中文", "en": "English", "ja": "日本語"}
	)
	var buttons: Dictionary = {}
	var sync_fn := func() -> void:
		for loc: String in I18n.SUPPORTED_LOCALES:
			var b: Button = buttons[loc]
			apply_button_style(b, NEON_GREEN if loc == I18n.current_locale else Color("#3a4966"), 12)
	for loc: String in I18n.SUPPORTED_LOCALES:
		var b := make_button(labels[loc], NEON_GREEN, Vector2(0, height), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_l := loc
		b.pressed.connect(func():
			SfxManager.play("hover")
			I18n.set_locale(cap_l)
			Settings.locale = cap_l
			Settings.save_settings()
			sync_fn.call()
			if on_changed.is_valid():
				on_changed.call()
		)
		row.add_child(b)
		buttons[loc] = b
	sync_fn.call()
	return {"row": row, "buttons": buttons, "sync": sync_fn}

static func make_tile_color_row(height: int = 25, on_changed: Callable = Callable()) -> Dictionary:
	## Shared 6-color tile back selector (green / blue / yellow / pink / purple / red) in a crisp 3x2 grid.
	var row := GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	var buttons: Dictionary = {}
	var sync_fn := func() -> void:
		for cid: String in Settings.TILE_BACK_COLORS:
			var b: Button = buttons[cid]
			b.text = I18n.t("tile_color_" + cid)
			var acc := TileAtlas.get_color_accent(cid) if cid == Settings.tile_back_color else Color("#3a4966")
			apply_button_style(b, acc, 12)
	for cid: String in Settings.TILE_BACK_COLORS:
		var b := make_button("", TileAtlas.get_color_accent(cid), Vector2(0, height), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_c := cid
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.set_tile_back_color(cap_c)
			sync_fn.call()
			if on_changed.is_valid():
				on_changed.call()
		)
		row.add_child(b)
		buttons[cid] = b
	sync_fn.call()
	return {"row": row, "buttons": buttons, "sync": sync_fn}

static func make_assist_display_grid(btn_height: int = 24, on_changed: Callable = Callable()) -> Dictionary:
	## Shared 2-column grid: Ri-Ho-Naki-Kiri controls (理/和/鸣/切) + speed, helper, shake, display.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	var buttons: Dictionary = {}

	var sync_fn := func() -> void:
		var entries := [
			["auto_sort", "%s: %s" % [I18n.t("opt_auto_sort"), "ON" if Settings.auto_sort_enabled else "OFF"], NEON_GREEN, Settings.auto_sort_enabled],
			["auto_win", "%s: %s" % [I18n.t("opt_auto_win"), "ON" if Settings.auto_win_enabled else "OFF"], NEON_CRIMSON, Settings.auto_win_enabled],
			["no_call", "%s: %s" % [I18n.t("opt_no_call"), "ON" if Settings.no_call_enabled else "OFF"], NEON_MAGENTA, Settings.no_call_enabled],
			["auto_tsumogiri", "%s: %s" % [I18n.t("opt_auto_tsumogiri"), "ON" if Settings.auto_tsumogiri_enabled else "OFF"], NEON_AMBER, Settings.auto_tsumogiri_enabled],
			["speed", "%s: %s" % [I18n.t("opt_speed_short"), "2x" if Settings.ai_speed_fast else "1x"], NEON_AMBER, Settings.ai_speed_fast],
			["helper", "%s: %s" % [I18n.t("opt_helper"), "ON" if Settings.helper_enabled else "OFF"], NEON_CYAN, Settings.helper_enabled],
			["shake", "%s: %s" % [I18n.t("opt_shake"), "ON" if Settings.discard_shake_enabled else "OFF"], NEON_GREEN, Settings.discard_shake_enabled],
			["display", "%s: %s" % [I18n.t("menu_resolution"), I18n.t("res_fullscreen") if Settings.fullscreen else I18n.t("res_windowed")], Color("#5bbcff"), Settings.fullscreen],
		]
		for e in entries:
			var b: Button = buttons[e[0]]
			b.text = e[1]
			apply_button_style(b, e[2] if e[3] else Color("#3a4966"), 12)

	var toggle_actions := {
		"auto_sort": func():
			Settings.auto_sort_enabled = not Settings.auto_sort_enabled
			Settings.save_settings(),
		"auto_win": func():
			Settings.auto_win_enabled = not Settings.auto_win_enabled
			Settings.save_settings(),
		"no_call": func():
			Settings.no_call_enabled = not Settings.no_call_enabled
			Settings.save_settings(),
		"auto_tsumogiri": func():
			Settings.auto_tsumogiri_enabled = not Settings.auto_tsumogiri_enabled
			Settings.save_settings(),
		"speed": func():
			Settings.ai_speed_fast = not Settings.ai_speed_fast
			Settings.save_settings(),
		"helper": func():
			Settings.helper_enabled = not Settings.helper_enabled
			Settings.save_settings(),
		"shake": func():
			Settings.discard_shake_enabled = not Settings.discard_shake_enabled
			Settings.save_settings(),
		"display": func():
			Settings.set_fullscreen(not Settings.fullscreen),
	}

	for id: String in ["auto_sort", "auto_win", "no_call", "auto_tsumogiri", "speed", "helper", "shake", "display"]:
		var b := make_button("", NEON_CYAN, Vector2(0, btn_height), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_id := id
		b.pressed.connect(func():
			SfxManager.play("hover")
			(toggle_actions[cap_id] as Callable).call()
			sync_fn.call()
			if on_changed.is_valid():
				on_changed.call(cap_id)
		)
		grid.add_child(b)
		buttons[id] = b

	sync_fn.call()
	return {"grid": grid, "buttons": buttons, "sync": sync_fn}

static func get_bookmark_tex(top_col: Color, body_col: Color, border_col: Color, sz: Vector2i) -> ImageTexture:
	var key := "%s:%s:%s:%dx%d" % [top_col.to_html(false), body_col.to_html(false), border_col.to_html(false), sz.x, sz.y]
	if _bookmark_tex_cache.has(key):
		return _bookmark_tex_cache[key]
	var w := sz.x
	var h := sz.y
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var notch_h := maxi(5, h / 5)
	var mid_x := float(w - 1) * 0.5
	for y in range(h):
		var notch_half_w := 0.0
		if y >= h - notch_h:
			var t := float(y - (h - notch_h)) / float(maxi(1, notch_h - 1))
			notch_half_w = t * (float(w) * 0.34)
		for x in range(w):
			if (x == 0 or x == w - 1) and y == 0:
				continue
			if notch_half_w > 0.0 and absf(float(x) - mid_x) < notch_half_w:
				continue
			var is_edge := (x == 0 or x == w - 1 or y == 0)
			if not is_edge and y >= h - notch_h - 1:
				var next_t := float(y + 1 - (h - notch_h)) / float(maxi(1, notch_h - 1))
				var next_hw := next_t * (float(w) * 0.34) if (y + 1 >= h - notch_h) else 0.0
				if y == h - 1 or absf(float(x) - mid_x) < next_hw + 0.9 or (x == 1 or x == w - 2) and y == h - 1:
					is_edge = true
			if is_edge:
				im.set_pixel(x, y, border_col)
			elif y <= 3:
				im.set_pixel(x, y, top_col)
			else:
				im.set_pixel(x, y, body_col)
	var tex := ImageTexture.create_from_image(im)
	_bookmark_tex_cache[key] = tex
	return tex

static func format_bookmark_pct(prob: float) -> String:
	if prob <= 0.0:
		return "0%"
	if prob < 0.01:
		return "<1%"
	return "%d%%" % clampi(int(roundf(prob * 100.0)), 1, 100)

static func format_ai_cand_label(cand: Dictionary, aka: bool) -> String:
	var act := str(cand.get("action", "discard"))
	var tid := int(cand.get("tile_id", -1))
	if act == "tsumo":
		return I18n.t("act_tsumo")
	if act == "ron":
		return I18n.t("act_ron")
	var act_txt := I18n.t("replay_ai_act_" + act)
	if act == "skip" or act == "kita":
		return act_txt
	if tid >= 0:
		return "%s %s" % [act_txt, MahjongTile.code_of(tid, aka)]
	return act_txt

static func open_bookmark_note_dialog(parent: Control, bm: Dictionary, on_saved: Callable = Callable(), on_removed: Callable = Callable()) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var ov := ColorRect.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.04, 0.09, 0.84)
	ov.z_index = 95
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(ov)

	var pnl := PanelContainer.new()
	pnl.position = Vector2(210, 128)
	pnl.size = Vector2(540, 260)
	pnl.add_theme_stylebox_override("panel", panel(NEON_AMBER, Color("#0b1322", 0.98), 2, 10))
	ov.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pnl.add_child(vb)

	var hdr := Label.new()
	hdr.text = I18n.t("bm_note_title")
	apply_label(hdr, 14, NEON_AMBER)
	vb.add_child(hdr)

	var te := TextEdit.new()
	te.size_flags_vertical = Control.SIZE_EXPAND_FILL
	te.text = str(bm.get("note", ""))
	te.placeholder_text = I18n.t("bm_note_ph")
	vb.add_child(te)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)

	var cap_id := str(bm.get("id", ""))
	var rm_b := make_button(I18n.t("bm_remove_btn"), NEON_CRIMSON, Vector2(104, 30), 12)
	rm_b.pressed.connect(func():
		SfxManager.play("clack")
		StatsManager.delete_bookmark(cap_id)
		ov.queue_free()
		if on_removed.is_valid():
			on_removed.call()
	)
	row.add_child(rm_b)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	var save_b := make_button(I18n.t("bm_note_save"), NEON_GREEN, Vector2(104, 30), 12)
	save_b.pressed.connect(func():
		SfxManager.play("clack")
		StatsManager.update_bookmark_note(cap_id, te.text)
		ov.queue_free()
		if on_saved.is_valid():
			on_saved.call()
	)
	row.add_child(save_b)

	var cancel_b := make_button(I18n.t("menu_close"), NEON_CYAN, Vector2(84, 30), 12)
	cancel_b.pressed.connect(func():
		SfxManager.play("hover")
		ov.queue_free()
	)
	row.add_child(cancel_b)
