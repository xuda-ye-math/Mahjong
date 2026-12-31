class_name SettingsModal
extends ColorRect
## Unified Tabbed Settings Modal used by both Title Screen and In-Game Gear Settings.
## Organizes settings cleanly into 4 uncluttered pages:
##   1. Display  ("display"):  Language, Display Mode (Windowed/Fullscreen), Discard Shake, FPS Limit, 3D Table Style, Tile Back, Contrast
##   2. Audio    ("audio"):    BGM, Character Voice, Mahjong SFX (Mute toggles + sliders)
##   3. Gameplay ("gameplay"): In-Match Assist, Solo Match Rules (Title only), External AI (MJAI)
##   4. Version  ("version"):  Current version, In-game hot-update check/download/restart, Credits

signal settings_updated
signal assist_option_changed(option_id: String)
signal exit_match_requested
signal modal_closed

const TAB_ORDER: Array[String] = ["display", "audio", "gameplay", "version"]
const TAB_ACCENTS := {
	"display": NeonStyle.NEON_GREEN,
	"audio": NeonStyle.NEON_MAGENTA,
	"gameplay": NeonStyle.NEON_CYAN,
	"version": Color("#8fa8ff"),
}

var in_match_mode: bool = false
var _active_tab: String = "display"

var _panel: PanelContainer
var _title_lbl: Label
var _tab_buttons: Dictionary = {}
var _pages: Dictionary = {}

# Page 1: Display (merged General + Appearance + FPS Limit)
var _lang_lbl: Label
var _lang_ctrl: Dictionary = {}
var _lang_buttons: Dictionary = {}
var _display_sec_lbl: Label
var _win_btn: Button
var _fs_btn: Button
var _feel_btn: Button
var _shake_btn: Button
var _fps_lbl: Label
var _fps_buttons: Dictionary = {}
var _style_lbl: Label
var _table_style_buttons: Dictionary = {}
var _theme_picker := OptionButton.new()
var _track_picker := OptionButton.new()
var _track_label := Label.new()
var _track_note := Label.new()
var _ambience_btn: Button
var _previewing := false

func _end_preview() -> void:
	if _previewing:
		_previewing = false
		BgmManager.play_track("title", .5)

func _setup_picker(picker: OptionButton, width: int) -> void:
	picker.custom_minimum_size = Vector2(width,26)
	picker.fit_to_longest_item = false
	picker.add_theme_font_size_override("font_size",12)
	picker.get_popup().add_theme_font_size_override("font_size",13)

func _commit_table_options() -> void:
	Settings.save_settings()
	refresh()
	settings_updated.emit()

var _style_desc_lbl: Label
var _tile_color_lbl: Label
var _tc_ctrl: Dictionary = {}
var _tile_color_buttons: Dictionary = {}
var _contrast_lbl: Label
var _contrast_min_lbl: Label
var _contrast_slider: HSlider
var _contrast_val_lbl: Label

# Page 2: Audio
var _audio_lbl: Label
var _bgm_ctrl: Dictionary = {}
var _voice_ctrl: Dictionary = {}
var _sound_ctrl: Dictionary = {}
var _bgm_btn: Button
var _voice_btn: Button
var _sound_btn: Button

# Page 4: Gameplay
var _assist_lbl: Label
var _assist_buttons: Dictionary = {}
var _rules_box: VBoxContainer
var _mode_lbl: Label
var _mode_buttons: Dictionary = {}
var _diff_buttons: Dictionary = {}
var _aka_btn: Button
var _kuitan_btn: Button
var _mjai_lbl: Label
var _mjai_toggle_btn: Button
var _mjai_seat_btn: Button
var _mjai_url_edit: LineEdit
var _mjai_test_btn: Button
var _mjai_status_lbl: Label
var _mjai_probe: MjaiBridge
var _mjai_status_override: String = ""
var _mjai_status_color: Color = Color("#9fb3d6")

# Page 5: Version & Credits
var _ver_cur_title_lbl: Label
var _ver_cur_lbl: Label
var _ver_base_lbl: Label
var _ver_status_lbl: Label
var _ver_notes_lbl: Label
var _ver_progress: ProgressBar
var _ver_check_btn: Button
var _ver_update_btn: Button
var _ver_credits_title_lbl: Label
var _ver_credits_lbl: Label

# Footer
var _exit_match_btn: Button
var _close_btn: Button

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.82)
	size = Vector2(960, 540)
	visible = false
	_build_ui()
	var upd := _updater()
	if upd != null and not upd.status_changed.is_connected(_refresh_version_page):
		upd.status_changed.connect(_refresh_version_page)

func _exit_tree() -> void:
	var upd := _updater()
	if upd != null and upd.status_changed.is_connected(_refresh_version_page):
		upd.status_changed.disconnect(_refresh_version_page)

func _process(_delta: float) -> void:
	if not visible or _active_tab != "version":
		return
	var upd := _updater()
	if upd == null or str(upd.status) != "downloading":
		return
	var pct := float(upd.get_progress()) * 100.0
	if _ver_progress != null:
		_ver_progress.value = pct
	if _ver_status_lbl != null:
		_ver_status_lbl.text = I18n.t("ver_status_downloading", {"pct": int(round(pct))})

func _updater() -> Node:
	return get_node_or_null("/root/Updater")

static func _normalize_tab_id(raw: String) -> String:
	if raw == "general" or raw == "appearance":
		return "display"
	return raw

func open_modal(initial_tab: String = "") -> void:
	var norm := _normalize_tab_id(initial_tab)
	if norm != "" and norm in TAB_ORDER:
		_active_tab = norm
	visible = true
	refresh()

func close_modal() -> void:
	if not visible:
		return
	_end_preview()
	if _mjai_url_edit != null:
		Settings.mjai_endpoint = _mjai_url_edit.text.strip_edges()
	Settings.save_settings()
	visible = false
	modal_closed.emit()

func select_tab(tab_id: String) -> void:
	var norm := _normalize_tab_id(tab_id)
	if norm not in TAB_ORDER:
		return
	if norm != "audio": _end_preview()
	_active_tab = norm
	_sync_tab_visibility()

func get_active_tab() -> String:
	return _active_tab

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	var border_col := Color("#7c8aa3") if in_match_mode else NeonStyle.NEON_GREEN
	var panel_h := 496.0
	var panel_y := (540.0 - panel_h) * 0.5
	_panel = PanelContainer.new()
	_panel.name = "SettingsPanel"
	_panel.position = Vector2(170, panel_y)
	_panel.size = Vector2(620, panel_h)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(border_col, Color("#0d1626", 0.98), 2, 14))
	add_child(_panel)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 7)
	_panel.add_child(root_vb)

	# Title
	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_CYAN if in_match_mode else NeonStyle.NEON_GREEN)
	root_vb.add_child(_title_lbl)

	# Horizontal 4-Tab Bar
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root_vb.add_child(tab_row)
	for tid: String in TAB_ORDER:
		var tb := NeonStyle.make_button("", TAB_ACCENTS[tid], Vector2(0, 30), 12)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_t := tid
		tb.pressed.connect(func():
			SfxManager.play("hover")
			select_tab(cap_t)
		)
		tab_row.add_child(tb)
		_tab_buttons[tid] = tb

	# Subtle divider under tabs
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 2)
	div.color = Color("#1e3150")
	root_vb.add_child(div)

	# Page host container (fills vertical space cleanly)
	var page_host := Control.new()
	page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vb.add_child(page_host)

	_build_page_display(page_host)
	_build_page_audio(page_host)
	_build_page_gameplay(page_host)
	_build_page_version(page_host)

	# Footer bar
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 12)
	root_vb.add_child(foot)

	if in_match_mode:
		_exit_match_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(0, 32), 12)
		_exit_match_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_exit_match_btn.pressed.connect(func():
			SfxManager.play("clack")
			visible = false
			exit_match_requested.emit()
		)
		foot.add_child(_exit_match_btn)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(180 if not in_match_mode else 0, 32), 12)
	if in_match_mode:
		_close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	foot.add_child(_close_btn)

	_sync_tab_visibility()

func _make_page(host: Control, tid: String, sep: int = 12) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", sep)
	vb.visible = (tid == _active_tab)
	host.add_child(vb)
	_pages[tid] = vb
	return vb

func _build_page_display(host: Control) -> void:
	var vb := _make_page(host, "display", 3)

	_lang_lbl = Label.new()
	NeonStyle.apply_label(_lang_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(_lang_lbl)

	_lang_ctrl = NeonStyle.make_language_row(false, 24, func():
		refresh()
		settings_updated.emit()
	)
	_lang_buttons = _lang_ctrl["buttons"]
	vb.add_child(_lang_ctrl["row"])

	_display_sec_lbl = Label.new()
	NeonStyle.apply_label(_display_sec_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(_display_sec_lbl)

	var disp_row := HBoxContainer.new()
	disp_row.add_theme_constant_override("separation", 8)
	vb.add_child(disp_row)

	_win_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 26), 12)
	_win_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_win_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(false)
		refresh()
		settings_updated.emit()
	)
	disp_row.add_child(_win_btn)

	_fs_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 26), 12)
	_fs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fs_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.set_fullscreen(true)
		refresh()
		settings_updated.emit()
	)
	disp_row.add_child(_fs_btn)

	_shake_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 26), 12)
	_shake_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shake_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.discard_shake_enabled = not Settings.discard_shake_enabled
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	disp_row.add_child(_shake_btn)
	_feel_btn = NeonStyle.make_button("",NeonStyle.NEON_AMBER,Vector2(0,26),12)
	_feel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_feel_btn.pressed.connect(func():
		Settings.crisp_discard = not Settings.crisp_discard
		Settings.save_settings()
		SfxManager.play("snap" if Settings.crisp_discard else "clack")
		refresh()
		settings_updated.emit()
	)
	disp_row.add_child(_feel_btn)

	_fps_lbl = Label.new()
	NeonStyle.apply_label(_fps_lbl, 12, NeonStyle.NEON_CYAN)
	vb.add_child(_fps_lbl)

	var fps_row := HBoxContainer.new()
	fps_row.add_theme_constant_override("separation", 6)
	vb.add_child(fps_row)
	_fps_buttons.clear()
	for lim: int in Settings.FPS_LIMITS:
		var fb := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 24), 12)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_lim: int = lim
		fb.pressed.connect(func():
			SfxManager.play("hover")
			Settings.set_fps_limit(cap_lim)
			refresh()
			settings_updated.emit()
		)
		fps_row.add_child(fb)
		_fps_buttons[lim] = fb

	_style_lbl = Label.new()
	NeonStyle.apply_label(_style_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_style_lbl)

	var style_row := HBoxContainer.new()
	style_row.add_theme_constant_override("separation", 8)
	vb.add_child(style_row)
	for sid: String in Settings.TABLE_STYLES:
		var acc := NeonStyle.NEON_CYAN if sid == "hd" else NeonStyle.NEON_AMBER
		var b := NeonStyle.make_button("", acc, Vector2(0, 26), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_s := sid
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.set_table_style(cap_s)
			refresh()
			settings_updated.emit()
		)
		style_row.add_child(b)
		_table_style_buttons[sid] = b

	_theme_picker.custom_minimum_size=Vector2(184,26)
	_theme_picker.fit_to_longest_item=false
	_theme_picker.add_theme_font_size_override("font_size",12)
	_theme_picker.get_popup().add_theme_font_size_override("font_size",13)
	_theme_picker.item_selected.connect(func(idx:int):
		Settings.set_table_theme(Settings.TABLE_THEMES[idx])
		settings_updated.emit()
	)
	style_row.add_child(_theme_picker)
	_style_desc_lbl = Label.new()
	_style_desc_lbl.clip_text = true
	_style_desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	NeonStyle.apply_label(_style_desc_lbl, 12, Color("#9bb0cc"))
	vb.add_child(_style_desc_lbl)

	_tile_color_lbl = Label.new()
	NeonStyle.apply_label(_tile_color_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_tile_color_lbl)

	_tc_ctrl = NeonStyle.make_tile_color_row(24, func():
		settings_updated.emit()
	)
	_tile_color_buttons = _tc_ctrl["buttons"]
	vb.add_child(_tc_ctrl["row"])

	_contrast_lbl = Label.new()
	NeonStyle.apply_label(_contrast_lbl, 12, NeonStyle.NEON_GREEN)
	vb.add_child(_contrast_lbl)

	var c_row := HBoxContainer.new()
	c_row.add_theme_constant_override("separation", 10)
	vb.add_child(c_row)

	_contrast_min_lbl = Label.new()
	_contrast_min_lbl.custom_minimum_size = Vector2(44, 0)
	NeonStyle.apply_label(_contrast_min_lbl, 12, NeonStyle.TEXT_DIM)
	c_row.add_child(_contrast_min_lbl)

	_contrast_slider = HSlider.new()
	_contrast_slider.min_value = 0.0
	_contrast_slider.max_value = 1.0
	_contrast_slider.step = 0.02
	_contrast_slider.value = Settings.color_contrast
	_contrast_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contrast_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_contrast_slider.custom_minimum_size = Vector2(180, 18)
	_contrast_slider.focus_mode = Control.FOCUS_NONE
	_contrast_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#0c1424")
	track_sb.border_color = Color("#2a3d61")
	track_sb.set_border_width_all(1)
	track_sb.set_corner_radius_all(2)
	track_sb.content_margin_top = 4
	track_sb.content_margin_bottom = 4
	_contrast_slider.add_theme_stylebox_override("slider", track_sb)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = NeonStyle.NEON_GREEN
	fill_sb.set_corner_radius_all(2)
	fill_sb.content_margin_top = 4
	fill_sb.content_margin_bottom = 4
	_contrast_slider.add_theme_stylebox_override("grabber_area", fill_sb)
	_contrast_slider.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	_contrast_slider.add_theme_icon_override("grabber", NeonStyle._get_slider_grabber(NeonStyle.NEON_GREEN))
	_contrast_slider.add_theme_icon_override("grabber_highlight", NeonStyle._get_slider_grabber(NeonStyle.NEON_GREEN.lightened(0.20)))
	_contrast_slider.value_changed.connect(func(v: float):
		Settings.set_color_contrast(v, false)
		_sync_contrast_label()
	)
	_contrast_slider.drag_ended.connect(func(_changed: bool):
		Settings.set_color_contrast(_contrast_slider.value, true)
		settings_updated.emit()
	)
	c_row.add_child(_contrast_slider)

	_contrast_val_lbl = Label.new()
	_contrast_val_lbl.custom_minimum_size = Vector2(56, 0)
	_contrast_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	NeonStyle.apply_label(_contrast_val_lbl, 12, NeonStyle.TEXT_MAIN)
	c_row.add_child(_contrast_val_lbl)

func _build_page_audio(host: Control) -> void:
	var vb := _make_page(host, "audio", 12)

	_audio_lbl = Label.new()
	NeonStyle.apply_label(_audio_lbl, 12, NeonStyle.NEON_MAGENTA)
	vb.add_child(_audio_lbl)

	_bgm_ctrl = NeonStyle.make_setting_audio_row("bgm", func(): settings_updated.emit())
	_bgm_btn = _bgm_ctrl["mute_btn"]
	vb.add_child(_bgm_ctrl["row"])
	var track_row := HBoxContainer.new()
	track_row.add_theme_constant_override("separation",10)
	vb.add_child(track_row)
	NeonStyle.apply_label(_track_label, 13, NeonStyle.NEON_CYAN)
	track_row.add_child(_track_label)
	_setup_picker(_track_picker,236)
	_track_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_row.add_child(_track_picker)
	_track_picker.item_selected.connect(func(idx:int):
		Settings.table_music = Settings.MUSIC_CHOICES[idx]
		_commit_table_options()
		if not in_match_mode:
			_previewing = true
			BgmManager.play_track("match", .5)
	)
	_ambience_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(148,28),12)
	track_row.add_child(_ambience_btn)
	_ambience_btn.pressed.connect(func():
		Settings.table_ambience = not Settings.table_ambience
		_commit_table_options()
	)
	NeonStyle.apply_label(_track_note, 12, Color("#a9c0d8"))
	vb.add_child(_track_note)

	_voice_ctrl = NeonStyle.make_setting_audio_row("voice", func(): settings_updated.emit())
	_voice_btn = _voice_ctrl["mute_btn"]
	vb.add_child(_voice_ctrl["row"])

	_sound_ctrl = NeonStyle.make_setting_audio_row("sound", func(): settings_updated.emit())
	_sound_btn = _sound_ctrl["mute_btn"]
	vb.add_child(_sound_ctrl["row"])

func _sync_contrast_label() -> void:
	if _contrast_val_lbl == null:
		return
	var pct := int(roundf(Settings.color_contrast * 100.0))
	if _contrast_lbl != null:
		_contrast_lbl.text = "%s (%d%%)" % [I18n.t("opt_contrast"), pct]
	_contrast_val_lbl.text = I18n.t("contrast_default")
	_contrast_val_lbl.add_theme_color_override("font_color", NeonStyle.NEON_GREEN if pct >= 99 else NeonStyle.TEXT_MAIN)

func _build_page_gameplay(host: Control) -> void:
	var vb := _make_page(host, "gameplay", 5 if not in_match_mode else 8)

	_assist_lbl = Label.new()
	NeonStyle.apply_label(_assist_lbl, 12, NeonStyle.NEON_CYAN)
	# Keep the three existing rows and leave room for solo rules.
	var heading := HBoxContainer.new()
	vb.add_child(heading)
	_assist_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_assist_lbl)

	var agrid := GridContainer.new()
	agrid.columns = 2
	agrid.add_theme_constant_override("h_separation", 8)
	agrid.add_theme_constant_override("v_separation", 4 if not in_match_mode else 6)
	vb.add_child(agrid)

	var btn_h := 28 if in_match_mode else 22
	var toggle_actions := {
		"right_skip": func(): Settings.right_click_skip = not Settings.right_click_skip,
		"auto_sort": func(): Settings.auto_sort_enabled = not Settings.auto_sort_enabled,
		"auto_win": func(): Settings.auto_win_enabled = not Settings.auto_win_enabled,
		"no_call": func(): Settings.no_call_enabled = not Settings.no_call_enabled,
		"auto_tsumogiri": func(): Settings.auto_tsumogiri_enabled = not Settings.auto_tsumogiri_enabled,
		"speed": func(): Settings.ai_speed_fast = not Settings.ai_speed_fast,
		"helper": func(): Settings.helper_enabled = not Settings.helper_enabled,
	}
	for aid: String in ["right_skip", "auto_sort", "auto_win", "no_call", "auto_tsumogiri", "speed", "helper"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, btn_h), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_a := aid
		b.pressed.connect(func():
			SfxManager.play("hover")
			(toggle_actions[cap_a] as Callable).call()
			Settings.save_settings()
			refresh()
			assist_option_changed.emit(cap_a)
			settings_updated.emit()
		)
		if aid == "right_skip":
			heading.add_child(b)
		else:
			agrid.add_child(b)
		_assist_buttons[aid] = b

	# Solo Match Rules (Title Screen only)
	_rules_box = VBoxContainer.new()
	_rules_box.add_theme_constant_override("separation", 4)
	_rules_box.visible = not in_match_mode
	vb.add_child(_rules_box)

	_mode_lbl = Label.new()
	NeonStyle.apply_label(_mode_lbl, 12, NeonStyle.NEON_AMBER)
	_rules_box.add_child(_mode_lbl)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 6)
	_rules_box.add_child(mode_row)
	for m_id: String in ["4p_east", "4p_south", "3p_east", "3p_south"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(0, 23), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_m := m_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.match_mode = cap_m
			Settings.save_settings()
			refresh()
			settings_updated.emit()
		)
		mode_row.add_child(b)
		_mode_buttons[m_id] = b

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 5)
	_rules_box.add_child(diff_row)
	for d_id: String in ["easy", "normal", "hard", "master"]:
		var b := NeonStyle.make_button("", NeonStyle.NEON_MAGENTA if d_id == "master" else NeonStyle.NEON_AMBER, Vector2(0, 23), 11)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cap_d := d_id
		b.pressed.connect(func():
			SfxManager.play("hover")
			Settings.ai_difficulty = cap_d
			Settings.save_settings()
			refresh()
			settings_updated.emit()
		)
		diff_row.add_child(b)
		_diff_buttons[d_id] = b

	var rule_row := HBoxContainer.new()
	rule_row.add_theme_constant_override("separation", 6)
	_rules_box.add_child(rule_row)

	_aka_btn = NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(0, 23), 12)
	_aka_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aka_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.aka_dora_enabled = not Settings.aka_dora_enabled
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_aka_btn)

	_kuitan_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 23), 12)
	_kuitan_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_kuitan_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.kuitan_allowed = not Settings.kuitan_allowed
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	rule_row.add_child(_kuitan_btn)

	# External AI (MJAI protocol for Mortal / Akagi / custom bots)
	_mjai_probe = MjaiBridge.new()
	add_child(_mjai_probe)

	var mjai_sep := ColorRect.new()
	mjai_sep.custom_minimum_size = Vector2(0, 1)
	mjai_sep.color = Color("#1e3150")
	vb.add_child(mjai_sep)

	var mjai_head := HBoxContainer.new()
	mjai_head.add_theme_constant_override("separation", 6)
	vb.add_child(mjai_head)

	_mjai_lbl = Label.new()
	_mjai_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mjai_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_mjai_lbl, 12, NeonStyle.NEON_MAGENTA)
	mjai_head.add_child(_mjai_lbl)

	_mjai_toggle_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(126, 24), 12)
	_mjai_toggle_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.mjai_enabled = not Settings.mjai_enabled
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	mjai_head.add_child(_mjai_toggle_btn)

	_mjai_seat_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(126, 24), 12)
	_mjai_seat_btn.pressed.connect(func():
		SfxManager.play("hover")
		var idx := Settings.MJAI_SEAT_MODES.find(Settings.mjai_seat_mode)
		Settings.mjai_seat_mode = Settings.MJAI_SEAT_MODES[(idx + 1) % Settings.MJAI_SEAT_MODES.size()]
		Settings.save_settings()
		refresh()
		settings_updated.emit()
	)
	mjai_head.add_child(_mjai_seat_btn)

	var mjai_ep_row := HBoxContainer.new()
	mjai_ep_row.add_theme_constant_override("separation", 6)
	vb.add_child(mjai_ep_row)

	_mjai_url_edit = LineEdit.new()
	_mjai_url_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mjai_url_edit.custom_minimum_size = Vector2(0, 26)
	_mjai_url_edit.add_theme_font_size_override("font_size", 12)
	_mjai_url_edit.add_theme_color_override("font_color", NeonStyle.TEXT_MAIN)
	_mjai_url_edit.add_theme_stylebox_override("normal", NeonStyle.panel(Color("#3a4966"), Color("#0b1222", 0.95), 1, 4))
	_mjai_url_edit.add_theme_stylebox_override("focus", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0d1628", 0.98), 1, 4))
	_mjai_url_edit.text_submitted.connect(func(txt: String):
		Settings.mjai_endpoint = txt.strip_edges()
		Settings.save_settings()
		_mjai_status_override = ""
		refresh()
		settings_updated.emit()
	)
	_mjai_url_edit.focus_exited.connect(func():
		var cleaned := _mjai_url_edit.text.strip_edges()
		if cleaned != Settings.mjai_endpoint:
			Settings.mjai_endpoint = cleaned
			Settings.save_settings()
			settings_updated.emit()
	)
	mjai_ep_row.add_child(_mjai_url_edit)

	_mjai_test_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(94, 26), 12)
	_mjai_test_btn.pressed.connect(func():
		SfxManager.play("hover")
		Settings.mjai_endpoint = _mjai_url_edit.text.strip_edges()
		Settings.save_settings()
		_mjai_status_override = I18n.t("mjai_testing")
		_mjai_status_color = NeonStyle.NEON_AMBER
		_refresh_mjai_controls()
		_mjai_probe.test_connection(Settings.mjai_endpoint, func(ok: bool, msg: String):
			if not is_instance_valid(self):
				return
			_mjai_status_override = I18n.t("mjai_test_ok" if ok else "mjai_test_fail", {"msg": msg})
			_mjai_status_color = NeonStyle.NEON_GREEN if ok else NeonStyle.NEON_CRIMSON
			_refresh_mjai_controls()
		)
	)
	mjai_ep_row.add_child(_mjai_test_btn)

	_mjai_status_lbl = Label.new()
	_mjai_status_lbl.clip_text = true
	_mjai_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	NeonStyle.apply_label(_mjai_status_lbl, 12, Color("#9fb3d6"))
	vb.add_child(_mjai_status_lbl)

func _build_page_version(host: Control) -> void:
	var vb := _make_page(host, "version", 10)

	_ver_cur_title_lbl = Label.new()
	NeonStyle.apply_label(_ver_cur_title_lbl, 12, Color("#8fa8ff"))
	vb.add_child(_ver_cur_title_lbl)

	_ver_cur_lbl = Label.new()
	NeonStyle.apply_label(_ver_cur_lbl, 24, NeonStyle.NEON_CYAN)
	vb.add_child(_ver_cur_lbl)

	_ver_base_lbl = Label.new()
	_ver_base_lbl.visible = false
	NeonStyle.apply_label(_ver_base_lbl, 12, Color("#9fb3d6"))
	vb.add_child(_ver_base_lbl)

	_ver_status_lbl = Label.new()
	_ver_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	NeonStyle.apply_label(_ver_status_lbl, 12, Color("#9fb3d6"))
	vb.add_child(_ver_status_lbl)

	_ver_progress = ProgressBar.new()
	_ver_progress.min_value = 0.0
	_ver_progress.max_value = 100.0
	_ver_progress.value = 0.0
	_ver_progress.show_percentage = false
	_ver_progress.custom_minimum_size = Vector2(0, 10)
	_ver_progress.visible = false
	_ver_progress.add_theme_stylebox_override("background", NeonStyle.panel(Color("#3a4966"), Color("#0b1222"), 1, 3))
	_ver_progress.add_theme_stylebox_override("fill", NeonStyle.panel(NeonStyle.NEON_CYAN, NeonStyle.NEON_CYAN, 1, 3))
	vb.add_child(_ver_progress)

	_ver_notes_lbl = Label.new()
	_ver_notes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ver_notes_lbl.max_lines_visible = 4
	_ver_notes_lbl.visible = false
	NeonStyle.apply_label(_ver_notes_lbl, 12, Color("#c9d6ee"))
	vb.add_child(_ver_notes_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	vb.add_child(btn_row)

	_ver_check_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(0, 34), 12)
	_ver_check_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ver_check_btn.pressed.connect(func():
		SfxManager.play("hover")
		var upd := _updater()
		if upd != null:
			upd.check_for_updates()
	)
	btn_row.add_child(_ver_check_btn)

	_ver_update_btn = NeonStyle.make_button("", Color("#3a4966"), Vector2(0, 34), 12)
	_ver_update_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ver_update_btn.pressed.connect(func():
		SfxManager.play("hover")
		var upd := _updater()
		if upd == null:
			return
		var st: String = str(upd.status)
		if st == "ready":
			upd.restart_to_apply()
		elif st == "available":
			upd.start_update()
	)
	btn_row.add_child(_ver_update_btn)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 2)
	div.color = Color("#1e3150")
	vb.add_child(div)

	_ver_credits_title_lbl = Label.new()
	NeonStyle.apply_label(_ver_credits_title_lbl, 12, NeonStyle.NEON_AMBER)
	vb.add_child(_ver_credits_title_lbl)

	_ver_credits_lbl = Label.new()
	NeonStyle.apply_label(_ver_credits_lbl, 12, Color("#d4b483"))
	vb.add_child(_ver_credits_lbl)

func _refresh_version_page() -> void:
	if _ver_cur_lbl == null:
		return
	var upd := _updater()
	var cur_ver: String = str(upd.current_version) if upd != null else "0.4.1"
	var base_ver: String = str(upd.base_version) if upd != null else cur_ver
	var patched: bool = bool(upd.patch_active) if upd != null else false
	var st: String = str(upd.status) if upd != null else "idle"
	var detail: String = str(upd.status_detail) if upd != null else ""
	var err_kind: String = str(upd.last_error_kind) if upd != null else ""

	_ver_cur_title_lbl.text = I18n.t("ver_current")
	_ver_cur_lbl.text = "v" + cur_ver
	_ver_base_lbl.visible = patched
	if patched:
		_ver_base_lbl.text = I18n.t("ver_base_patched", {"base": base_ver})

	var hot_ok: bool = bool(upd.can_hot_patch()) if upd != null else false
	var status_col := Color("#9fb3d6")
	match st:
		"checking":
			_ver_status_lbl.text = I18n.t("ver_status_checking")
		"up_to_date":
			_ver_status_lbl.text = I18n.t("ver_status_latest")
		"available":
			status_col = NeonStyle.NEON_GREEN
			_ver_status_lbl.text = I18n.t("ver_status_available" if hot_ok else "ver_status_full_only", {"ver": detail})
		"downloading":
			var pct: int = int(round(float(upd.get_progress()) * 100.0)) if upd != null else 0
			_ver_status_lbl.text = I18n.t("ver_status_downloading", {"pct": pct})
			if _ver_progress != null:
				_ver_progress.value = float(pct)
		"ready":
			status_col = NeonStyle.NEON_GREEN
			_ver_status_lbl.text = I18n.t("ver_status_ready", {"ver": detail})
		"opened":
			_ver_status_lbl.text = I18n.t("ver_status_opened")
		"error":
			status_col = NeonStyle.NEON_CRIMSON
			_ver_status_lbl.text = I18n.t("ver_status_dl_error" if err_kind == "download" else "ver_status_error", {"msg": detail})
		_:
			_ver_status_lbl.text = I18n.t("ver_status_idle")
	_ver_status_lbl.add_theme_color_override("font_color", status_col)

	_ver_progress.visible = (st == "downloading")

	var notes_txt: String = str(upd.get_release_notes(I18n.current_locale)) if (upd != null and st == "available") else ""
	_ver_notes_lbl.visible = (st == "available" and notes_txt != "")
	if _ver_notes_lbl.visible:
		_ver_notes_lbl.text = notes_txt

	_ver_check_btn.text = I18n.t("ver_check_btn")
	_ver_check_btn.disabled = (st == "checking" or st == "downloading")
	NeonStyle.apply_button_style(_ver_check_btn, Color("#3a4966") if _ver_check_btn.disabled else NeonStyle.NEON_GREEN, 12)

	if st == "available":
		_ver_update_btn.text = I18n.t("ver_update_btn" if hot_ok else "ver_full_btn")
		_ver_update_btn.disabled = false
		NeonStyle.apply_button_style(_ver_update_btn, NeonStyle.NEON_CYAN if hot_ok else NeonStyle.NEON_AMBER, 12)
	elif st == "ready":
		_ver_update_btn.text = I18n.t("ver_restart_btn")
		_ver_update_btn.disabled = false
		NeonStyle.apply_button_style(_ver_update_btn, NeonStyle.NEON_MAGENTA, 12)
	else:
		_ver_update_btn.text = I18n.t("ver_update_btn")
		_ver_update_btn.disabled = true
		NeonStyle.apply_button_style(_ver_update_btn, Color("#3a4966"), 12)

	_ver_credits_title_lbl.text = I18n.t("ver_sec_credits")
	_ver_credits_lbl.text = I18n.t("credits_authors")

func _refresh_mjai_controls() -> void:
	if _mjai_lbl == null:
		return
	_mjai_lbl.text = I18n.t("sec_mjai")
	_mjai_toggle_btn.text = "%s: %s" % [I18n.t("mjai_toggle"), "ON" if Settings.mjai_enabled else "OFF"]
	NeonStyle.apply_button_style(_mjai_toggle_btn, NeonStyle.NEON_MAGENTA if Settings.mjai_enabled else Color("#3a4966"), 12)
	_mjai_seat_btn.text = I18n.t("mjai_seat_" + Settings.mjai_seat_mode)
	NeonStyle.apply_button_style(_mjai_seat_btn, NeonStyle.NEON_CYAN if Settings.mjai_enabled else Color("#3a4966"), 12)
	if not _mjai_url_edit.has_focus():
		_mjai_url_edit.text = Settings.mjai_endpoint
	_mjai_url_edit.placeholder_text = I18n.t("mjai_endpoint_ph")
	_mjai_test_btn.text = I18n.t("mjai_test_btn")
	if _mjai_status_override != "":
		_mjai_status_lbl.text = _mjai_status_override
		_mjai_status_lbl.add_theme_color_override("font_color", _mjai_status_color)
	else:
		_mjai_status_lbl.text = I18n.t("mjai_hint")
		_mjai_status_lbl.add_theme_color_override("font_color", Color("#9fb3d6"))

func _sync_tab_visibility() -> void:
	for tid: String in TAB_ORDER:
		if _pages.has(tid):
			(_pages[tid] as Control).visible = (tid == _active_tab)
		if _tab_buttons.has(tid):
			var b: Button = _tab_buttons[tid]
			var acc: Color = TAB_ACCENTS[tid] if tid == _active_tab else Color("#3a4966")
			NeonStyle.apply_button_style(b, acc, 12)

func refresh() -> void:
	theme = I18n.get_theme()
	_title_lbl.text = I18n.t("menu_settings")
	for tid: String in TAB_ORDER:
		(_tab_buttons[tid] as Button).text = I18n.t("tab_" + tid)
	_sync_tab_visibility()

	# Page 1: Display
	_lang_lbl.text = I18n.t("menu_language")
	(_lang_ctrl["sync"] as Callable).call()
	_display_sec_lbl.text = I18n.t("sec_display")
	_win_btn.text = I18n.t("res_windowed")
	_fs_btn.text = I18n.t("res_fullscreen")
	NeonStyle.apply_button_style(_win_btn, NeonStyle.NEON_CYAN if not Settings.fullscreen else Color("#3a4966"), 12)
	NeonStyle.apply_button_style(_fs_btn, NeonStyle.NEON_CYAN if Settings.fullscreen else Color("#3a4966"), 12)
	var feel_names: Array = {"en":["Soft","Crisp"],"ja":["打牌・柔","打牌・鋭"],"zh_TW":["出牌：柔和","出牌：俐落"]}.get(I18n.current_locale,["出牌：柔和","出牌：利落"])
	_feel_btn.text = feel_names[int(Settings.crisp_discard)]
	NeonStyle.apply_button_style(_feel_btn,NeonStyle.NEON_AMBER if Settings.crisp_discard else NeonStyle.NEON_CYAN,12)
	_shake_btn.text = "%s: %s" % [I18n.t("opt_shake"), "ON" if Settings.discard_shake_enabled else "OFF"]
	NeonStyle.apply_button_style(_shake_btn, NeonStyle.NEON_GREEN if Settings.discard_shake_enabled else Color("#3a4966"), 12)

	_fps_lbl.text = I18n.t("opt_fps_limit")
	for lim: int in Settings.FPS_LIMITS:
		var fb: Button = _fps_buttons[lim]
		fb.text = I18n.t("fps_unlimited") if lim == 0 else ("%d FPS" % lim)
		NeonStyle.apply_button_style(fb, NeonStyle.NEON_CYAN if Settings.fps_limit == lim else Color("#3a4966"), 12)

	var theme_names:Array={
		"en":["Board","Original","Midnight Vinyl","Rainy Ginkgo","Moonlit Tavern","Snow Plum","Goldfish","Cherry Blossom","Christmas","Shrine Festival","Mirror Moon"],
		"ja":["卓","標準","真夜中のレコード","雨夜の銀杏","月見居酒屋","雪夜の白梅","夏祭りの金魚","花見の宵","クリスマス","神社の夜祭","鏡花水月"],
		"zh_TW":["牌桌主題","原版","午夜黑膠","雨夜銀杏","月見居酒屋","雪夜白梅","夏祭金魚","花見春宵","聖誕爐火","神社夜祭","鏡花水月"]
	}.get(I18n.current_locale,["牌桌主题","原版","午夜黑胶","雨夜银杏","月见居酒屋","雪夜白梅","夏祭金鱼","花见春宵","圣诞炉火","神社夜祭","镜花水月"])
	if _theme_picker.get_meta("locale","")!=I18n.current_locale:
		_theme_picker.set_meta("locale",I18n.current_locale)
		_theme_picker.clear()
		for i in Settings.TABLE_THEMES.size():
			_theme_picker.add_item(theme_names[0]+" · "+theme_names[i+1])
	_theme_picker.select(Settings.TABLE_THEMES.find(Settings.table_theme))
	var opt_text: Array = {
		"en":["Match BGM","Auto · Follow board","Standard","Riichi","Title","Ambience","Auto uses tension music for riichi and endgame. Fixed music stays on."],
		"ja":["対局曲","自動 · 卓に合わせる","通常","立直","タイトル","環境音","自動では立直や終盤で緊迫曲に切替。曲を固定すると対局中は変わりません。"],
		"zh_TW":["對局選曲","自動 · 跟隨牌桌","原版對局","立直","標題曲","牌桌環境音","自動模式會在立直、終盤等時機切換緊張曲。固定選曲後整場沿用。"]
	}.get(I18n.current_locale,["对局选曲","自动 · 跟随牌桌","原版对局","立直","标题曲","牌桌环境声","自动模式会在立直、终盘等时机切换紧张曲。固定选曲后整场沿用。"])
	if _track_picker.get_meta("locale","") != I18n.current_locale:
		_track_picker.set_meta("locale",I18n.current_locale)
		_track_picker.clear()
		_track_picker.add_item(opt_text[1])
		_track_picker.add_item(opt_text[2])
		var titles := ["唱针落下","檐下等雨","末班车以后","雪落无声","一尾朱砂","落花时","绕炉一周","灯火参道","月轮碎影"]
		for i in titles.size():
			_track_picker.add_item(theme_names[i+2] + (" · " + titles[i] if I18n.current_locale=="zh_CN" else ""))
		_track_picker.add_item(opt_text[3])
		_track_picker.add_item(opt_text[4])
	_track_label.text = opt_text[0]
	_track_note.text = opt_text[6]
	_track_picker.select(Settings.MUSIC_CHOICES.find(Settings.table_music))
	_ambience_btn.text = opt_text[5] + ("  ON" if Settings.table_ambience else "  OFF")
	_style_lbl.text = I18n.t("opt_table_style")
	for sid: String in Settings.TABLE_STYLES:
		var b: Button = _table_style_buttons[sid]
		b.text = I18n.t("table_style_" + sid)
		var acc := (NeonStyle.NEON_CYAN if sid == "hd" else NeonStyle.NEON_AMBER) if sid == Settings.table_style else Color("#3a4966")
		NeonStyle.apply_button_style(b, acc, 12)
	_style_desc_lbl.text = I18n.t("table_style_%s_desc" % Settings.table_style)
	_tile_color_lbl.text = I18n.t("opt_tile_color")
	(_tc_ctrl["sync"] as Callable).call()
	_contrast_lbl.text = I18n.t("opt_contrast")
	_contrast_min_lbl.text = I18n.t("contrast_gray")
	_contrast_slider.set_value_no_signal(Settings.color_contrast)
	_sync_contrast_label()

	# Page 2: Audio
	_audio_lbl.text = I18n.t("sec_audio")
	(_bgm_ctrl["name_lbl"] as Label).text = I18n.t("opt_bgm")
	_bgm_ctrl["sync"].call(Settings.bgm_enabled, Settings.bgm_volume)
	(_voice_ctrl["name_lbl"] as Label).text = I18n.t("opt_voice")
	_voice_ctrl["sync"].call(Settings.voice_enabled, Settings.voice_volume)
	(_sound_ctrl["name_lbl"] as Label).text = I18n.t("opt_sound")
	_sound_ctrl["sync"].call(Settings.sound_enabled, Settings.sound_volume)

	# Page 3: Gameplay
	_assist_lbl.text = I18n.t("sec_assist")
	var skip_label: String = {"en":"Right-click to pass calls", "ja":"右クリックで鳴きパス", "zh_TW":"右鍵跳過副露"}.get(I18n.current_locale, "右键跳过副露")
	var assist_entries := [
		["right_skip", "%s: %s" % [skip_label, "ON" if Settings.right_click_skip else "OFF"], NeonStyle.NEON_CYAN, Settings.right_click_skip],
		["auto_sort", "%s: %s" % [I18n.t("opt_auto_sort"), "ON" if Settings.auto_sort_enabled else "OFF"], NeonStyle.NEON_GREEN, Settings.auto_sort_enabled],
		["auto_win", "%s: %s" % [I18n.t("opt_auto_win"), "ON" if Settings.auto_win_enabled else "OFF"], NeonStyle.NEON_CRIMSON, Settings.auto_win_enabled],
		["no_call", "%s: %s" % [I18n.t("opt_no_call"), "ON" if Settings.no_call_enabled else "OFF"], NeonStyle.NEON_MAGENTA, Settings.no_call_enabled],
		["auto_tsumogiri", "%s: %s" % [I18n.t("opt_auto_tsumogiri"), "ON" if Settings.auto_tsumogiri_enabled else "OFF"], NeonStyle.NEON_AMBER, Settings.auto_tsumogiri_enabled],
		["speed", "%s: %s" % [I18n.t("opt_speed_short"), "2x" if Settings.ai_speed_fast else "1x"], NeonStyle.NEON_AMBER, Settings.ai_speed_fast],
		["helper", "%s: %s" % [I18n.t("opt_helper"), "ON" if Settings.helper_enabled else "OFF"], NeonStyle.NEON_CYAN, Settings.helper_enabled],
	]
	for e in assist_entries:
		var b: Button = _assist_buttons[e[0]]
		b.text = e[1]
		NeonStyle.apply_button_style(b, e[2] if e[3] else Color("#3a4966"), 12)

	_rules_box.visible = not in_match_mode
	_mode_lbl.text = "%s · %s" % [I18n.t("rule_match_type"), I18n.t("menu_difficulty")]
	var cur_mode := Settings.normalize_match_mode(Settings.match_mode)
	for m_id in _mode_buttons.keys():
		var b: Button = _mode_buttons[m_id]
		b.text = I18n.t("mode_" + m_id)
		NeonStyle.apply_button_style(b, NeonStyle.NEON_CYAN if m_id == cur_mode else Color("#3a4966"), 12)

	for d_id in _diff_buttons.keys():
		var b: Button = _diff_buttons[d_id]
		b.text = I18n.t("diff_" + d_id)
		var d_acc := NeonStyle.NEON_MAGENTA if d_id == "master" else NeonStyle.NEON_AMBER
		NeonStyle.apply_button_style(b, d_acc if d_id == Settings.ai_difficulty else Color("#3a4966"), 11)

	_aka_btn.text = "%s: %s" % [I18n.t("rule_aka_dora"), "ON" if Settings.aka_dora_enabled else "OFF"]
	NeonStyle.apply_button_style(_aka_btn, NeonStyle.NEON_CRIMSON if Settings.aka_dora_enabled else Color("#3a4966"), 12)

	_kuitan_btn.text = "%s: %s" % [I18n.t("rule_kuitan"), "ON" if Settings.kuitan_allowed else "OFF"]
	NeonStyle.apply_button_style(_kuitan_btn, NeonStyle.NEON_GREEN if Settings.kuitan_allowed else Color("#3a4966"), 12)

	_refresh_mjai_controls()
	_refresh_version_page()

	# Footer
	if _exit_match_btn != null:
		_exit_match_btn.text = I18n.t("menu_exit_match")
	_close_btn.text = I18n.t("menu_close")
