extends Control
## Neon Mahjong Parlor Title Screen (v0.2.0 — Vintage Tavern Pixel Art + Clean Centered Menu).
## Matches 1.png layout:
##   - Top centered 3-tile emblem (1m / 7z / 6z), title, subtitle
##   - Centered menu cards: Solo Mode (SOLO), LAN Multiplayer (LAN),
##     Character Select (bottom-left), Settings (bottom-right)
##   - Top-right utility buttons: Game Guide & Stats/Yaku Gallery; bottom-right Quit
##   - Dedicated modals: CharacterSelectModal, SettingsModal, GuideModal, Stats/Yaku Gallery

var _bg_tex: Texture2D = null
var _bg_img: Image = null
var _glow_tex: Texture2D = null
var _bg_time: float = 0.0
var _emblem_tex_rect: TextureRect = null
var _rain_streaks: Array[Dictionary] = []
var _glass_drops: Array[Dictionary] = []

var _title_lbl: Label
var _solo_btn: Button
var _solo_title_lbl: Label
var _solo_sub_lbl: Label
var _solo_badge_lbl: Label
var _training_btn: Button
var _training_title_lbl: Label
var _training_sub_lbl: Label
var _training_badge_lbl: Label
var _brawl_btn: Button
var _brawl_title_lbl: Label
var _brawl_sub_lbl: Label
var _brawl_badge_lbl: Label
var _lan_btn: Button
var _lan_title_lbl: Label
var _lan_sub_lbl: Label
var _lan_badge_lbl: Label
var _char_btn: Button
var _char_portrait: AnimatedPortrait
var _char_title_badge_lbl: Label
var _char_divider: ColorRect
var _char_name_lbl: Label
var _char_hint_lbl: Label
var _settings_btn: Button

var _guide_btn: Button
var _stats_btn: Button
var _stats_title_lbl: Label
var _stats_sub_lbl: Label
var _stats_badge_lbl: Label
var _quit_btn: Button

const ReplayModalCls = preload("res://src/ui/replay_modal.gd")
const BrawlLobbyModalCls = preload("res://src/ui/brawl_lobby_modal.gd")

var _vfx: VfxOverlay
var _char_modal: CharacterSelectModal
var _settings_modal: SettingsModal
var _guide_modal: GuideModal
var _replay_modal: ColorRect
var _brawl_modal: ColorRect
var _stats_overlay: Control
var _stats_panel: PanelContainer

func _ready() -> void:
	Updater.mark_boot_ok()
	GameSession.sync_from_settings_for_solo()
	theme = I18n.get_theme()
	I18n.locale_changed.connect(_on_locale_changed)
	if not Settings.tile_back_color_changed.is_connected(_refresh_emblem_tiles):
		Settings.tile_back_color_changed.connect(_refresh_emblem_tiles)
	BgmManager.play_track("title", 0.5)
	_bg_tex = _load_tex("res://assets/ui/title_bg_elegant.png")
	if _bg_tex != null:
		_bg_img = _bg_tex.get_image()
		if _bg_img != null and not _bg_img.is_empty():
			if _bg_img.is_compressed():
				_bg_img.decompress()
			_bg_img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	_glow_tex = _build_radial_glow_tex()
	_init_dynamic_rain()
	_build_ui()
	var komachi := NeonStyle.make_button("月见小町", NeonStyle.NEON_AMBER, Vector2(106, 36), 15)
	komachi.name = "KomachiButton"
	komachi.position = Vector2(700, 14)
	komachi.pressed.connect(func():
		BgmManager.stop_all()
		get_tree().change_scene_to_file("res://komachi06/inn.tscn")
	)
	add_child(komachi)
	move_child(komachi, _guide_btn.get_index())
	_refresh_texts()
	call_deferred("_prewarm_assets")

func _prewarm_assets() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	var tier := "master" if Settings.ai_difficulty == "master" else "hard"
	var mode := Settings.normalize_match_mode(Settings.match_mode)
	if mode.begins_with("3p_"):
		NnAi3P.preload_async(tier)
	else:
		NnAi4P.preload_async(tier)
	var style := Settings.table_style
	if style == "pixel":
		ResourceLoader.load_threaded_request("res://assets/ui/match/table_felt_pixel.png")
		ResourceLoader.load_threaded_request("res://assets/ui/match/table_wood_pixel.png")
	else:
		ResourceLoader.load_threaded_request("res://assets/ui/match/table_felt_hd.png")
		ResourceLoader.load_threaded_request("res://assets/ui/match/table_wood_hd.png")

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_refresh_emblem_tiles):
		Settings.tile_back_color_changed.disconnect(_refresh_emblem_tiles)

func _refresh_emblem_tiles(_color_id: String = "") -> void:
	if not is_instance_valid(_emblem_tex_rect):
		return
	var col := Settings.tile_back_color if Settings.tile_back_color in Settings.TILE_BACK_COLORS else "green"
	var tex := _load_tex("res://assets/ui/emblem_%s.png" % ("green" if col == "jade_ginkgo" else col))
	if tex != null:
		_emblem_tex_rect.texture = tex

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is Texture2D:
			return r
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null

func _process(delta: float) -> void:
	_bg_time += delta
	queue_redraw()

func _build_radial_glow_tex() -> Texture2D:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := float(sz - 1) * 0.5
	for y in range(sz):
		var dy := (float(y) - half) / half
		for x in range(sz):
			var dx := (float(x) - half) / half
			var r2 := dx * dx + dy * dy
			var a := exp(-r2 * 4.2) * clampf(1.0 - sqrt(r2), 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)

func _init_dynamic_rain() -> void:
	_rain_streaks.clear()
	_glass_drops.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202

	# Two-depth slanted outdoor rain layers strictly inside the 6 arched windowpanes
	var panes := [
		# Right panoramic windows: far soft layer + near crisp layer
		{"rect": Rect2(783, 147, 72, 172), "arch_h": 27.0, "speed": 145.0, "len": 11.0, "alpha": 0.16, "count": 16, "w": 0.8},
		{"rect": Rect2(783, 147, 72, 172), "arch_h": 27.0, "speed": 255.0, "len": 20.0, "alpha": 0.28, "count": 18, "w": 1.0},
		{"rect": Rect2(716, 179, 35, 132), "arch_h": 18.0, "speed": 135.0, "len": 9.0,  "alpha": 0.14, "count": 9,  "w": 0.75},
		{"rect": Rect2(716, 179, 35, 132), "arch_h": 18.0, "speed": 225.0, "len": 15.0, "alpha": 0.24, "count": 10, "w": 0.95},
		{"rect": Rect2(676, 201, 19, 100), "arch_h": 12.0, "speed": 185.0, "len": 10.0, "alpha": 0.19, "count": 7,  "w": 0.8},
		# Distant back arched windows (soft atmospheric rain)
		{"rect": Rect2(376, 226, 56, 76),  "arch_h": 14.0, "speed": 125.0, "len": 7.5,  "alpha": 0.17, "count": 8,  "w": 0.75},
		{"rect": Rect2(448, 226, 66, 76),  "arch_h": 16.0, "speed": 130.0, "len": 8.0,  "alpha": 0.17, "count": 9,  "w": 0.75},
		{"rect": Rect2(526, 226, 58, 76),  "arch_h": 14.0, "speed": 125.0, "len": 7.5,  "alpha": 0.17, "count": 8,  "w": 0.75},
	]
	for p in panes:
		var r: Rect2 = p["rect"]
		for _i in range(int(p["count"])):
			_rain_streaks.append({
				"rect": r,
				"arch_h": float(p["arch_h"]),
				"u": rng.randf(),
				"v": rng.randf(),
				"speed": float(p["speed"]) * rng.randf_range(0.80, 1.24),
				"len": float(p["len"]) * rng.randf_range(0.75, 1.28),
				"alpha": float(p["alpha"]) * rng.randf_range(0.70, 1.15),
				"wind": rng.randf_range(-0.19, -0.15),
				"width": float(p["w"]),
			})

	# Delicate translucent glass moisture trickles (subtle elongated water sheen)
	var glass_panes := [
		{"rect": Rect2(784, 154, 70, 164), "arch_h": 26.0, "count": 8},
		{"rect": Rect2(717, 184, 33, 126), "arch_h": 17.0, "count": 4},
	]
	for gp in glass_panes:
		var r: Rect2 = gp["rect"]
		for _i in range(int(gp["count"])):
			_glass_drops.append({
				"rect": r,
				"arch_h": float(gp["arch_h"]),
				"x_u": rng.randf_range(0.10, 0.90),
				"phase": rng.randf_range(0.0, 16.0),
				"speed": rng.randf_range(7.0, 16.0),
				"wobble": rng.randf_range(0.6, 1.6),
				"warm": rng.randf() < 0.30,
			})

func _is_glass_px(px: float, py: float) -> bool:
	if _bg_img == null:
		return true
	var ix := clampi(int(roundf(px)), 0, 959)
	var iy := clampi(int(roundf(py)), 0, 539)
	var c := _bg_img.get_pixel(ix, iy)
	var lum := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	# Dark wooden frames & crossbars are dim warm brown; glass & city bokeh are brighter or cool-toned
	return (lum > 0.155) or (c.b > c.r + 0.025 and c.b > 0.16)

func _draw_glow(pos: Vector2, radius: float, col: Color) -> void:
	if _glow_tex == null or radius <= 1.0 or col.a <= 0.002:
		return
	draw_texture_rect(_glow_tex, Rect2(pos.x - radius, pos.y - radius, radius * 2.0, radius * 2.0), false, col)

func _pane_top_y(r: Rect2, arch_h: float, x: float) -> float:
	var nx := clampf((x - (r.position.x + r.size.x * 0.5)) / maxf(1.0, r.size.x * 0.5), -1.0, 1.0)
	return r.position.y + arch_h * (1.0 - sqrt(maxf(0.0, 1.0 - nx * nx)))

func _draw() -> void:
	# 1. Refined vintage jazz tavern pixel-art backdrop
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, Rect2(0, 0, 960, 540), false)
	else:
		draw_rect(Rect2(0, 0, 960, 540), Color("#080c16"))

	# 2. Animated rain streaks & subtle glass moisture strictly inside arched glass (respecting wooden mullions!)
	var bokeh_pulse := 0.72 + 0.28 * sin(_bg_time * 1.15)
	_draw_glow(Vector2(822, 232), 78.0, Color(0.28, 0.88, 0.98, 0.13 * bokeh_pulse))
	_draw_glow(Vector2(735, 246), 48.0, Color(0.28, 0.86, 0.96, 0.10 * (0.78 + 0.22 * sin(_bg_time * 1.45 + 1.2))))
	_draw_glow(Vector2(480, 266), 115.0, Color(0.25, 0.82, 0.96, 0.09 * (0.80 + 0.20 * sin(_bg_time * 0.9 + 2.1))))
	_draw_glow(Vector2(834, 276), 24.0, Color(0.26, 0.96, 0.94, 0.12 * (0.65 + 0.35 * sin(_bg_time * 1.8))))
	_draw_glow(Vector2(824, 294), 22.0, Color(1.0, 0.72, 0.34, 0.11 * (0.65 + 0.35 * sin(_bg_time * 1.3 + 2.2))))

	for s in _rain_streaks:
		var r: Rect2 = s["rect"]
		var arch_h: float = float(s["arch_h"])
		var sy: float = r.position.y + fmod(float(s["v"]) * r.size.y + _bg_time * float(s["speed"]), r.size.y)
		var wind: float = float(s["wind"])
		var sx: float = r.position.x + fmod(float(s["u"]) * r.size.x + (sy - r.position.y) * wind + r.size.x * 4.0, r.size.x)
		var top_y := _pane_top_y(r, arch_h, sx)
		if sy < top_y + 2.0:
			continue
		var slen: float = float(s["len"])
		var p_tip := Vector2(sx, minf(r.end.y - 1.0, sy))
		var p_tail := Vector2(clampf(sx - slen * wind, r.position.x + 1.0, r.end.x - 1.0), maxf(top_y + 1.0, sy - slen))
		if p_tip.y <= p_tail.y + 1.5:
			continue
		var edge_fade := clampf(minf((p_tip.y - top_y) / 14.0, (r.end.y - p_tip.y) / 14.0), 0.12, 1.0)
		var base_a: float = float(s["alpha"]) * edge_fade
		var w: float = float(s["width"])
		var seg_alphas := [0.28, 0.62, 1.0]
		for k in range(3):
			var t0 := float(k) / 3.0
			var t1 := float(k + 1) / 3.0
			var a_pt := p_tail.lerp(p_tip, t0)
			var b_pt := p_tail.lerp(p_tip, t1)
			var mid_pt := (a_pt + b_pt) * 0.5
			if _is_glass_px(mid_pt.x, mid_pt.y):
				draw_line(a_pt, b_pt, Color(0.68, 0.92, 1.0, base_a * seg_alphas[k]), w)

	for gd in _glass_drops:
		var r: Rect2 = gd["rect"]
		var arch_h: float = float(gd["arch_h"])
		var cycle_t := _bg_time * float(gd["speed"]) + float(gd["phase"]) * 20.0
		var stutter := sin(_bg_time * 1.9 + float(gd["phase"])) * 2.4
		var dy := fmod(cycle_t + stutter + r.size.y * 4.0, r.size.y)
		var gx := r.position.x + float(gd["x_u"]) * r.size.x + sin(dy * 0.06 + float(gd["phase"])) * float(gd["wobble"])
		gx = clampf(gx, r.position.x + 2.0, r.end.x - 2.0)
		var gy := r.position.y + dy
		var top_y := _pane_top_y(r, arch_h, gx)
		if gy < top_y + 6.0 or gy > r.end.y - 4.0:
			continue
		if not _is_glass_px(gx, gy):
			continue
		var fade := clampf(minf((gy - top_y) / 18.0, (r.end.y - gy) / 18.0), 0.0, 1.0)
		var tint := Color(1.0, 0.86, 0.62) if bool(gd["warm"]) else Color(0.66, 0.94, 1.0)
		var tr_top := maxf(top_y + 3.0, gy - 9.0)
		if _is_glass_px(gx, (tr_top + gy) * 0.5):
			draw_line(Vector2(gx, tr_top), Vector2(gx, gy - 1.5), Color(tint.r, tint.g, tint.b, 0.11 * fade), 0.8)
		draw_rect(Rect2(gx - 0.5, gy - 1.4, 1.2, 2.4), Color(0.05, 0.16, 0.24, 0.24 * fade))
		draw_rect(Rect2(gx - 0.5, gy - 0.8, 1.0, 1.4), Color(tint.r, tint.g, tint.b, 0.34 * fade))
		draw_rect(Rect2(gx - 0.3, gy + 0.2, 0.8, 0.8), Color(0.92, 0.98, 1.0, 0.42 * fade))

	# 3. Dynamic warm Edison pendant lamps & mahogany pillar wall sconces (14 sources)
	var lamps := [
		{"pos": Vector2(97, 171),  "r": 108.0, "a": 0.24, "f": 2.1, "ph": 0.0},
		{"pos": Vector2(861, 171), "r": 108.0, "a": 0.24, "f": 1.85, "ph": 1.9},
		{"pos": Vector2(124, 203), "r": 46.0,  "a": 0.16, "f": 2.4, "ph": 0.7},
		{"pos": Vector2(216, 220), "r": 38.0,  "a": 0.14, "f": 2.2, "ph": 2.6},
		{"pos": Vector2(256, 95),  "r": 72.0,  "a": 0.22, "f": 1.7, "ph": 0.4},
		{"pos": Vector2(479, 95),  "r": 76.0,  "a": 0.20, "f": 1.5, "ph": 1.3},
		{"pos": Vector2(702, 95),  "r": 72.0,  "a": 0.22, "f": 1.9, "ph": 2.8},
		{"pos": Vector2(334, 152), "r": 46.0,  "a": 0.17, "f": 2.3, "ph": 3.5},
		{"pos": Vector2(479, 152), "r": 48.0,  "a": 0.16, "f": 2.0, "ph": 0.9},
		{"pos": Vector2(625, 152), "r": 46.0,  "a": 0.17, "f": 2.1, "ph": 4.2},
		{"pos": Vector2(368, 179), "r": 30.0,  "a": 0.14, "f": 2.6, "ph": 1.7},
		{"pos": Vector2(479, 179), "r": 32.0,  "a": 0.13, "f": 2.5, "ph": 5.1},
		{"pos": Vector2(591, 179), "r": 30.0,  "a": 0.14, "f": 2.4, "ph": 2.3},
		{"pos": Vector2(632, 260), "r": 76.0,  "a": 0.15, "f": 1.3, "ph": 3.1},
	]
	for lp in lamps:
		var f: float = float(lp["f"])
		var ph: float = float(lp["ph"])
		var pulse := 0.80 + 0.15 * sin(_bg_time * f + ph) + 0.05 * sin(_bg_time * (f * 3.7) + ph * 2.1)
		var pos: Vector2 = lp["pos"]
		var rad: float = float(lp["r"])
		var alpha: float = float(lp["a"]) * pulse
		_draw_glow(pos, rad, Color(1.0, 0.68, 0.26, alpha))
		_draw_glow(pos, rad * 0.36, Color(1.0, 0.90, 0.62, alpha * 0.95))

	# 4. Subtle animated warm & rainy-cyan floor reflections on the polished wooden planks
	var floor_p1 := 0.78 + 0.22 * sin(_bg_time * 1.4)
	var floor_p2 := 0.78 + 0.22 * sin(_bg_time * 1.7 + 2.0)
	_draw_glow(Vector2(280, 448), 110.0, Color(1.0, 0.62, 0.22, 0.075 * floor_p1))
	_draw_glow(Vector2(690, 448), 110.0, Color(1.0, 0.62, 0.22, 0.075 * floor_p2))
	_draw_glow(Vector2(505, 396), 120.0, Color(0.32, 0.85, 0.98, 0.065 * bokeh_pulse))

	# 5. Soft floating warm dust motes drifting lazily through the lamplight
	for i in range(22):
		var fi := float(i)
		var mx := fmod(fi * 47.3 + sin(_bg_time * 0.42 + fi) * 18.0 + 960.0, 960.0)
		var my := fmod(540.0 - fmod(_bg_time * (4.5 + fmod(fi * 1.9, 5.5)) + fi * 31.0, 540.0), 540.0)
		var ma := 0.14 + 0.14 * sin(_bg_time * 1.5 + fi * 1.3)
		var col := Color(1.0, 0.82, 0.44, ma) if (i % 4 != 0) else Color(0.50, 0.90, 1.0, ma * 0.70)
		draw_rect(Rect2(floorf(mx), floorf(my), 2.0, 2.0), col)

func _make_menu_card(accent: Color, bg_fill: Color, sz: Vector2, border_w: int = 2) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var normal_sb := NeonStyle.panel(accent, bg_fill, border_w, 10)
	var hover_sb := NeonStyle.panel(accent.lightened(0.28), bg_fill.lightened(0.10), border_w, 10)
	var press_sb := NeonStyle.panel(accent, bg_fill.darkened(0.12), border_w, 10)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.add_theme_stylebox_override("pressed", press_sb)
	return btn

func _make_wide_card(
	parent: Control,
	accent: Color,
	bg_fill: Color,
	height: int,
	icon_txt: String,
	sub_color: Color,
	on_pressed: Callable,
	width: int = 446
) -> Dictionary:
	var btn := _make_menu_card(accent, bg_fill, Vector2(width, height))
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)

	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 12)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(hb)

	var pad_l := Control.new()
	pad_l.custom_minimum_size = Vector2(6, 0)
	pad_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_l)

	var icon := Label.new()
	icon.text = icon_txt
	icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(icon, 12, accent)
	hb.add_child(icon)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_theme_constant_override("separation", 2)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(mid)

	var title_l := Label.new()
	title_l.clip_text = true
	title_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(title_l, 24, Color.WHITE)
	mid.add_child(title_l)

	var sub_l := Label.new()
	sub_l.clip_text = true
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(sub_l, 12, sub_color)
	mid.add_child(sub_l)

	var badge_l := Label.new()
	badge_l.visible = false
	badge_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(badge_l, 12, accent)
	hb.add_child(badge_l)

	var pad_r := Control.new()
	pad_r.custom_minimum_size = Vector2(8, 0)
	pad_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(pad_r)

	return {"btn": btn, "title": title_l, "sub": sub_l, "badge": badge_l}

func _build_ui() -> void:
	# === TOP-RIGHT 3-BUTTON SQUARE UTILITY ROW (?, Gear Settings, Power Quit) ===
	# 1. Guide '?' (amber)
	_guide_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(36, 36), 12)
	_guide_btn.position = Vector2(818, 14)
	_guide_btn.size = Vector2(36, 36)
	_guide_btn.pressed.connect(func():
		SfxManager.play("hover")
		_guide_modal.open_guide(0)
	)
	var q_icon := TextureRect.new()
	q_icon.texture = NeonStyle.get_question_icon(NeonStyle.NEON_AMBER)
	q_icon.set_anchors_preset(Control.PRESET_CENTER)
	q_icon.custom_minimum_size = Vector2(20, 20)
	q_icon.size = Vector2(20, 20)
	q_icon.position = Vector2(-10, -10)
	q_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	q_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	q_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	q_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide_btn.add_child(q_icon)
	add_child(_guide_btn)

	# 2. Settings Gear (metallic steel-blue, 24x24 symmetrical gear matching TableScene)
	_settings_btn = NeonStyle.make_button("", Color("#8698b5"), Vector2(36, 36), 12)
	_settings_btn.position = Vector2(862, 14)
	_settings_btn.size = Vector2(36, 36)
	_settings_btn.pressed.connect(func():
		SfxManager.play("hover")
		_settings_modal.open_modal()
	)
	var g_icon := TextureRect.new()
	g_icon.texture = NeonStyle.get_gear_icon(Color("#b8c8df"))
	g_icon.set_anchors_preset(Control.PRESET_CENTER)
	g_icon.custom_minimum_size = Vector2(24, 24)
	g_icon.size = Vector2(24, 24)
	g_icon.position = Vector2(-12, -12)
	g_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	g_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_btn.add_child(g_icon)
	add_child(_settings_btn)

	# 3. Quit Power (crimson)
	_quit_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(36, 36), 12)
	_quit_btn.position = Vector2(906, 14)
	_quit_btn.size = Vector2(36, 36)
	_quit_btn.pressed.connect(func(): get_tree().quit())
	var p_icon := TextureRect.new()
	p_icon.texture = NeonStyle.get_power_icon(NeonStyle.NEON_CRIMSON)
	p_icon.set_anchors_preset(Control.PRESET_CENTER)
	p_icon.custom_minimum_size = Vector2(20, 20)
	p_icon.size = Vector2(20, 20)
	p_icon.position = Vector2(-10, -10)
	p_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_quit_btn.add_child(p_icon)
	add_child(_quit_btn)

	# === TOP CENTER: EMBLEM + TITLE ===
	_emblem_tex_rect = TextureRect.new()
	_emblem_tex_rect.position = Vector2(408, 22)
	_emblem_tex_rect.size = Vector2(144, 78)
	_emblem_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_emblem_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_emblem_tex_rect)
	_refresh_emblem_tiles()

	_title_lbl = Label.new()
	_title_lbl.position = Vector2(80, 96)
	_title_lbl.size = Vector2(800, 56)
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 36, NeonStyle.NEON_AMBER)
	_title_lbl.add_theme_font_size_override("font_size", 48)
	add_child(_title_lbl)

	# === MIDDLE HERO ROW: LEFT CHARACTER SHOWCASE (252x294) + RIGHT 5 CARDS (446x294) ===
	# Symmetric 122px margins on left & right (122 + 252 + 18 + 446 + 122 = 960)
	_char_btn = _make_menu_card(NeonStyle.NEON_MAGENTA, Color("#0c1220", 0.56), Vector2(252, 294))
	_char_btn.position = Vector2(122, 166)
	_char_btn.size = Vector2(252, 294)
	_char_btn.clip_contents = true
	_char_btn.pressed.connect(func():
		SfxManager.play("hover")
		_char_modal.open_modal(Settings.player_character_id)
	)
	add_child(_char_btn)

	# Reserve top strip (24px) and bottom nameplate (38px) so portrait stays unclipped
	_char_portrait = AnimatedPortrait.new()
	_char_portrait.position = Vector2(6, 26)
	_char_portrait.size = Vector2(240, 228)
	_char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_char_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(_char_portrait)

	var char_head_bar := ColorRect.new()
	char_head_bar.position = Vector2(2, 2)
	char_head_bar.size = Vector2(248, 22)
	char_head_bar.color = Color("#080c16", 0.72)
	char_head_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(char_head_bar)

	_char_title_badge_lbl = Label.new()
	_char_title_badge_lbl.position = Vector2(8, 2)
	_char_title_badge_lbl.size = Vector2(236, 22)
	_char_title_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_title_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_char_title_badge_lbl.clip_text = true
	_char_title_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_char_title_badge_lbl, 12, Color("#b6e4ff"))
	_char_btn.add_child(_char_title_badge_lbl)

	# Bottom nameplate strip inside the character frame with 1px top accent divider
	_char_divider = ColorRect.new()
	_char_divider.position = Vector2(2, 255)
	_char_divider.size = Vector2(248, 1)
	_char_divider.color = Color(NeonStyle.NEON_MAGENTA.r, NeonStyle.NEON_MAGENTA.g, NeonStyle.NEON_MAGENTA.b, 0.55)
	_char_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(_char_divider)

	var name_bar := ColorRect.new()
	name_bar.position = Vector2(2, 256)
	name_bar.size = Vector2(248, 36)
	name_bar.color = Color("#080c16", 0.86)
	name_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(name_bar)

	var name_hb := HBoxContainer.new()
	name_hb.position = Vector2(10, 256)
	name_hb.size = Vector2(232, 36)
	name_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	name_hb.add_theme_constant_override("separation", 6)
	name_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_char_btn.add_child(name_hb)

	_char_name_lbl = Label.new()
	_char_name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_char_name_lbl.clip_text = true
	_char_name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_char_name_lbl, 12, Color.WHITE)
	name_hb.add_child(_char_name_lbl)

	_char_hint_lbl = Label.new()
	_char_hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_char_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_char_hint_lbl, 12, NeonStyle.NEON_AMBER)
	name_hb.add_child(_char_hint_lbl)

	# Right 5-Card Stack (446px wide, 5 x 54px + 4 x 6px = 294px exact height match!)
	var menu_vb := VBoxContainer.new()
	menu_vb.position = Vector2(392, 166)
	menu_vb.size = Vector2(446, 294)
	menu_vb.add_theme_constant_override("separation", 6)
	add_child(menu_vb)

	# Card 1: SOLO MODE (Amber)
	var solo_c := _make_wide_card(menu_vb, NeonStyle.NEON_AMBER, Color("#1f170d", 0.88), 54, "▶", Color("#d4b483"), _on_solo_pressed, 446)
	_solo_btn = solo_c["btn"]
	_solo_title_lbl = solo_c["title"]
	_solo_sub_lbl = solo_c["sub"]
	_solo_badge_lbl = solo_c["badge"]

	# Card 2: TRAINING MODE directly below SOLO MODE (Emerald Green)
	var train_c := _make_wide_card(menu_vb, NeonStyle.NEON_GREEN, Color("#0b241b", 0.90), 54, "◈", Color("#8de2be"), _on_training_pressed, 446)
	_training_btn = train_c["btn"]
	_training_title_lbl = train_c["title"]
	_training_sub_lbl = train_c["sub"]
	_training_badge_lbl = train_c["badge"]

	# Card 3: NEON BRAWL directly below TRAINING MODE (Rainbow Gradient!)
	var brawl_c := _make_wide_card(menu_vb, Color("#ff66d9"), Color("#121226", 0.72), 54, "★", Color("#eef6ff"), _on_brawl_pressed, 446)
	_brawl_btn = brawl_c["btn"]
	_brawl_title_lbl = brawl_c["title"]
	_brawl_sub_lbl = brawl_c["sub"]
	_brawl_badge_lbl = brawl_c["badge"]
	_apply_brawl_rainbow_style(_brawl_btn)

	# Card 4: LAN MULTIPLAYER (Cyan)
	var lan_c := _make_wide_card(menu_vb, NeonStyle.NEON_CYAN, Color("#0d2233", 0.90), 54, "◈", Color("#88c4dc"), _on_lan_pressed, 446)
	_lan_btn = lan_c["btn"]
	_lan_title_lbl = lan_c["title"]
	_lan_sub_lbl = lan_c["sub"]
	_lan_badge_lbl = lan_c["badge"]

	# Card 5: STATS & YAKU GALLERY (Sky Blue)
	var stats_c := _make_wide_card(menu_vb, Color("#5bbcff"), Color("#0d1a30", 0.90), 54, "★", Color("#8fb4e0"), func():
		SfxManager.play("hover")
		_open_stats_modal()
	, 446)
	_stats_btn = stats_c["btn"]
	_stats_title_lbl = stats_c["title"]
	_stats_sub_lbl = stats_c["sub"]
	_stats_badge_lbl = stats_c["badge"]

	# === MODALS & VFX OVERLAY ===
	_vfx = VfxOverlay.new()
	add_child(_vfx)

	_char_modal = CharacterSelectModal.new()
	_char_modal.set_vfx_overlay(_vfx)
	_char_modal.character_confirmed.connect(func(cid: String):
		Settings.player_character_id = cid
		Settings.save_settings()
		GameSession.player_character_id = cid
		GameSession.player_character_skin = Settings.get_character_skin(cid)
		_refresh_texts()
	)
	add_child(_char_modal)

	_settings_modal = SettingsModal.new()
	_settings_modal.settings_updated.connect(func():
		GameSession.sync_from_settings_for_solo()
		_refresh_texts()
	)
	add_child(_settings_modal)

	_guide_modal = GuideModal.new()
	add_child(_guide_modal)

	_replay_modal = ReplayModalCls.new()
	add_child(_replay_modal)

	_brawl_modal = BrawlLobbyModalCls.new()
	add_child(_brawl_modal)

	_stats_overlay = ColorRect.new()
	_stats_overlay.color = Color(0.03, 0.05, 0.10, 0.82)
	_stats_overlay.size = Vector2(960, 540)
	_stats_overlay.visible = false
	add_child(_stats_overlay)

	_stats_panel = PanelContainer.new()
	_stats_panel.position = Vector2(88, 36)
	_stats_panel.size = Vector2(784, 468)
	_stats_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0d1526", 0.98), 2, 12))
	_stats_overlay.add_child(_stats_panel)

func _open_stats_modal() -> void:
	for c in _stats_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_stats_panel.add_child(vb)

	var head := Label.new()
	head.text = I18n.t("stats_title")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(head, 24, NeonStyle.NEON_CYAN)
	vb.add_child(head)

	var sum_row := HBoxContainer.new()
	sum_row.add_theme_constant_override("separation", 10)
	vb.add_child(sum_row)

	var metrics := [
		{"txt": I18n.t("stats_matches", {"n": StatsManager.matches_played}), "col": NeonStyle.NEON_CYAN},
		{"txt": I18n.t("stats_first", {"n": StatsManager.first_place_count}), "col": NeonStyle.NEON_AMBER},
		{"txt": I18n.t("stats_wins", {"n": StatsManager.hands_won}), "col": NeonStyle.NEON_GREEN},
		{"txt": I18n.t("stats_best_hand", {"pts": StatsManager.best_hand_points}), "col": NeonStyle.NEON_MAGENTA},
	]
	for m in metrics:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", NeonStyle.panel(m["col"], Color("#121c33"), 1, 6))
		var ml := Label.new()
		ml.text = m["txt"]
		ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(ml, 12, m["col"])
		card.add_child(ml)
		sum_row.add_child(card)

	var gal_lbl := Label.new()
	gal_lbl.text = I18n.t("stats_yaku_gallery", {
		"got": StatsManager.get_unlocked_yaku_count(),
		"total": StatsManager.ALL_YAKU_KEYS.size(),
	})
	NeonStyle.apply_label(gal_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(gal_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)

	for yk in StatsManager.ALL_YAKU_KEYS:
		var cnt: int = int(StatsManager.yaku_counts.get(yk, 0))
		var unlocked := cnt > 0
		var cell := PanelContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_stylebox_override(
			"panel",
			NeonStyle.panel(NeonStyle.NEON_AMBER if unlocked else Color("#24314a"), Color("#182540") if unlocked else Color("#0d1322"), 1, 5)
		)
		var hb := HBoxContainer.new()
		cell.add_child(hb)
		var nl := Label.new()
		nl.text = I18n.t(yk)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NeonStyle.apply_label(nl, 12, NeonStyle.NEON_AMBER if unlocked else Color("#586882"))
		hb.add_child(nl)
		var cl := Label.new()
		cl.text = ("x%d" % cnt) if unlocked else "--"
		NeonStyle.apply_label(cl, 12, NeonStyle.NEON_CYAN if unlocked else Color("#3c4a63"))
		hb.add_child(cl)
		grid.add_child(cell)

	var foot_hb := HBoxContainer.new()
	foot_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	foot_hb.add_theme_constant_override("separation", 14)
	vb.add_child(foot_hb)

	var replay_btn := NeonStyle.make_button(I18n.t("replay_open_btn"), NeonStyle.NEON_CYAN, Vector2(150, 32), 12)
	replay_btn.pressed.connect(func():
		SfxManager.play("hover")
		_stats_overlay.visible = false
		if _replay_modal != null:
			_replay_modal.open_replays()
	)
	foot_hb.add_child(replay_btn)

	var bm_cnt := StatsManager.list_bookmarks().size()
	var bm_btn_txt := "%s (%d)" % [I18n.t("bm_open_btn"), bm_cnt] if bm_cnt > 0 else I18n.t("bm_open_btn")
	var bm_btn := NeonStyle.make_button(bm_btn_txt, NeonStyle.NEON_AMBER, Vector2(150, 32), 12)
	bm_btn.pressed.connect(func():
		SfxManager.play("hover")
		_stats_overlay.visible = false
		if _replay_modal != null:
			_replay_modal.open_bookmarks()
	)
	foot_hb.add_child(bm_btn)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(120, 32), 12)
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		_stats_overlay.visible = false
	)
	foot_hb.add_child(close_btn)

	_stats_overlay.visible = true

func _on_locale_changed(_code: String) -> void:
	theme = I18n.get_theme()
	_refresh_texts()
	if _stats_overlay.visible:
		_open_stats_modal()
	if _guide_modal != null and _guide_modal.visible:
		_guide_modal.refresh()
	if _char_modal != null and _char_modal.visible:
		_char_modal.refresh()
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.refresh()
	if _brawl_modal != null and _brawl_modal.visible:
		_brawl_modal.refresh()

func _refresh_texts() -> void:
	var town_btn = get_node_or_null("KomachiButton")
	if town_btn: town_btn.text = {"en":"Komachi","ja":"月見小町","zh_TW":"月見小町"}.get(I18n.current_locale,"月见小町")
	_title_lbl.text = I18n.t("title_main_short")
	_title_lbl.add_theme_font_size_override("font_size", 36 if I18n.current_locale == "en" else 48)
	_guide_btn.tooltip_text = I18n.t("menu_guide")
	_quit_btn.text = ""
	_quit_btn.tooltip_text = I18n.t("menu_quit")

	var norm_mode := Settings.normalize_match_mode(Settings.match_mode)
	var mode_short := I18n.t("mode_" + norm_mode)
	var mode_full_key := "mode_" + norm_mode + "_full"
	var mode_str := I18n.t(mode_full_key)
	if mode_str == mode_full_key:
		mode_str = mode_short
	var diff_str := I18n.t("diff_" + Settings.ai_difficulty)

	_solo_title_lbl.text = I18n.t("home_solo")
	_solo_sub_lbl.text = I18n.t("home_solo_sub_fmt", {"mode": mode_str, "diff": diff_str})
	_solo_badge_lbl.text = ""

	if _training_title_lbl != null:
		_training_title_lbl.text = I18n.t("home_training")
		_training_sub_lbl.text = I18n.t("home_training_sub")
		_training_badge_lbl.text = ""

	if _brawl_title_lbl != null:
		_brawl_title_lbl.text = I18n.t("home_brawl")
		_brawl_sub_lbl.text = I18n.t("home_brawl_sub")
		_brawl_badge_lbl.text = ""

	_lan_title_lbl.text = I18n.t("home_lan")
	_lan_sub_lbl.text = I18n.t("home_lan_sub")
	_lan_badge_lbl.text = ""

	_stats_title_lbl.text = I18n.t("menu_stats")
	_stats_sub_lbl.text = I18n.t("home_stats_sub_fmt", {
		"matches": StatsManager.matches_played,
		"got": StatsManager.get_unlocked_yaku_count(),
		"total": StatsManager.ALL_YAKU_KEYS.size(),
	})
	_stats_badge_lbl.text = ""

	var prof := CharacterRegistry.resolve_character(Settings.player_character_id, Settings.get_character_skin(Settings.player_character_id))
	if prof == null:
		prof = CharacterRegistry.get_default_character()
	_char_btn.tooltip_text = I18n.t("home_char")
	_settings_btn.tooltip_text = I18n.t("home_settings")
	if prof != null:
		if _char_portrait != null:
			_char_portrait.setup(prof, "half")
		var acc := prof.accent_color
		var bg_fill := Color("#0c1220", 0.56)
		_char_btn.add_theme_stylebox_override("normal", NeonStyle.panel(acc, bg_fill, 2, 0))
		_char_btn.add_theme_stylebox_override("hover", NeonStyle.panel(acc.lightened(0.28), Color("#151f33", 0.72), 2, 0))
		_char_btn.add_theme_stylebox_override("pressed", NeonStyle.panel(acc, Color("#0a0e1a", 0.78), 2, 0))
		if _char_divider != null:
			_char_divider.color = Color(acc.r, acc.g, acc.b, 0.55)
		if _char_title_badge_lbl != null:
			var ptitle := prof.get_title()
			_char_title_badge_lbl.text = ptitle if ptitle != "" else I18n.t("home_char")
			_char_title_badge_lbl.add_theme_color_override("font_color", acc.lightened(0.32))
		_char_name_lbl.text = prof.get_display_name()
		_char_hint_lbl.text = I18n.t("home_char")
		_char_hint_lbl.add_theme_color_override("font_color", acc.lightened(0.18))

func _apply_brawl_rainbow_style(btn: Button) -> void:
	btn.clip_contents = true
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color("#e62e8a"),
		Color("#ff991f"),
		Color("#2ee89e"),
		Color("#28d8ff"),
		Color("#9d4edd"),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.50, 0.75, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 256
	gtex.height = 32
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.0, 0.15)
	gtex.fill_to = Vector2(1.0, 0.85)

	var bg_tr := TextureRect.new()
	bg_tr.texture = gtex
	bg_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tr.stretch_mode = TextureRect.STRETCH_SCALE
	bg_tr.modulate = Color(1, 1, 1, 0.42)
	bg_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(bg_tr)
	btn.move_child(bg_tr, 0)

	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color("#080c18", 0.36)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(scrim)
	btn.move_child(scrim, 1)

	btn.add_theme_stylebox_override("normal", NeonStyle.panel(Color("#ff66e0"), Color("#121024", 0.60), 2, 10))
	btn.add_theme_stylebox_override("hover", NeonStyle.panel(Color("#5ceeff"), Color("#1b1636", 0.45), 2, 10))
	btn.add_theme_stylebox_override("pressed", NeonStyle.panel(Color("#ffb84d"), Color("#0b0d1b", 0.70), 2, 10))

func _on_brawl_pressed() -> void:
	SfxManager.play("hover")
	if _brawl_modal != null:
		_brawl_modal.open_modal()

func _on_solo_pressed() -> void:
	SfxManager.play("riichi")
	GameSession.sync_from_settings_for_solo()
	var prof := CharacterRegistry.resolve_character(GameSession.player_character_id, GameSession.player_character_skin)
	var accent := prof.accent_color if prof != null else NeonStyle.NEON_AMBER
	SceneTransition.transition_to("res://src/scenes/table_scene.tscn", accent)

func _on_training_pressed() -> void:
	SfxManager.play("riichi")
	GameSession.sync_from_settings_for_training()
	var prof := CharacterRegistry.resolve_character(GameSession.player_character_id, GameSession.player_character_skin)
	var accent := prof.accent_color if prof != null else NeonStyle.NEON_GREEN
	SceneTransition.transition_to("res://src/scenes/table_scene.tscn", accent)

func _on_lan_pressed() -> void:
	SfxManager.play("clack")
	SceneTransition.transition_to("res://src/scenes/lan_lobby.tscn", NeonStyle.NEON_CYAN)
