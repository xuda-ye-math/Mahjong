class_name CharacterSelectModal
extends ColorRect
## Dedicated Character Selection modal triggered from the redesigned Title Screen.
## Preserves full half-body animated portrait (natural blinking + signature animations),
## voice preview, accent VFX burst, and zero-code CharacterRegistry extensibility.

signal character_confirmed(char_id: String)

var _selected_char_id: String = "rin"
var _selected_skin_id: String = ""
var _panel: PanelContainer
var _title_lbl: Label
var _portrait_frame: PanelContainer
var _portrait_rect: AnimatedPortrait
var _char_name_lbl: Label
var _char_title_lbl: Label
var _char_bio_lbl: Label
var _skin_row: HBoxContainer
var _skin_lbl: Label
var _skin_btns_box: HBoxContainer
var _skin_buttons: Dictionary = {}
var _char_scroll: ScrollContainer
var _char_slider: HSlider
var _syncing_slider: bool = false
var _char_cards_box: HBoxContainer
var _char_buttons: Dictionary = {}
var _confirm_btn: Button
var _close_btn: Button
var _vfx_target: VfxOverlay = null

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.84)
	size = Vector2(960, 540)
	visible = false
	_build_ui()

func set_vfx_overlay(vfx: VfxOverlay) -> void:
	_vfx_target = vfx

func open_modal(current_char_id: String) -> void:
	var parts := CharacterRegistry.split_spec(current_char_id)
	_selected_char_id = parts[0]
	if CharacterRegistry.get_character(_selected_char_id) == null:
		var def_p := CharacterRegistry.get_default_character()
		_selected_char_id = def_p.id if def_p != null else "rin"
	_selected_skin_id = parts[1] if parts[1] != "" else Settings.get_character_skin(_selected_char_id)
	visible = true
	refresh()
	call_deferred("_sync_slider_range")
	call_deferred("_scroll_to_selected")

func close_modal() -> void:
	visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_modal()
		get_viewport().set_input_as_handled()

func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(104, 24)
	_panel.size = Vector2(752, 492)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0d1526", 0.98), 2, 12))
	add_child(_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_panel.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_title_lbl, 24, NeonStyle.NEON_MAGENTA)
	vb.add_child(_title_lbl)

	# Upper showcase: Animated half-body portrait + Name / Title / Bio / Skins (unstretched aspect)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 14)
	detail_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(detail_row)

	_portrait_frame = PanelContainer.new()
	_portrait_frame.custom_minimum_size = Vector2(260, 260)
	_portrait_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait_frame.clip_contents = true
	_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0b101d"), 2, 2))
	detail_row.add_child(_portrait_frame)

	_portrait_rect = AnimatedPortrait.new()
	_portrait_rect.custom_minimum_size = Vector2(256, 256)
	_portrait_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_portrait_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_frame.add_child(_portrait_rect)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 8)
	detail_row.add_child(info_box)

	_char_name_lbl = Label.new()
	NeonStyle.apply_label(_char_name_lbl, 24, NeonStyle.NEON_AMBER)
	info_box.add_child(_char_name_lbl)

	_char_title_lbl = Label.new()
	NeonStyle.apply_label(_char_title_lbl, 12, NeonStyle.NEON_CYAN)
	info_box.add_child(_char_title_lbl)

	var sep := HSeparator.new()
	info_box.add_child(sep)

	_char_bio_lbl = Label.new()
	_char_bio_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_char_bio_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_char_bio_lbl, 12, NeonStyle.TEXT_MAIN)
	info_box.add_child(_char_bio_lbl)

	_skin_row = HBoxContainer.new()
	_skin_row.add_theme_constant_override("separation", 6)
	_skin_row.visible = false
	info_box.add_child(_skin_row)

	_skin_lbl = Label.new()
	NeonStyle.apply_label(_skin_lbl, 12, NeonStyle.NEON_AMBER)
	_skin_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skin_row.add_child(_skin_lbl)

	_skin_btns_box = HBoxContainer.new()
	_skin_btns_box.add_theme_constant_override("separation", 6)
	_skin_btns_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skin_row.add_child(_skin_btns_box)

	# Bottom character cards carousel + draggable horizontal slider bar
	_char_scroll = ScrollContainer.new()
	_char_scroll.custom_minimum_size = Vector2(0, 86)
	_char_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_char_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var hsb := _char_scroll.get_h_scroll_bar()
	if hsb != null:
		hsb.modulate = Color(1, 1, 1, 0)
		hsb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var empty_sb := StyleBoxEmpty.new()
		hsb.add_theme_stylebox_override("scroll", empty_sb)
		hsb.add_theme_stylebox_override("grabber", empty_sb)
		hsb.add_theme_stylebox_override("grabber_highlight", empty_sb)
		hsb.add_theme_stylebox_override("grabber_pressed", empty_sb)
		hsb.value_changed.connect(func(v: float):
			if not _syncing_slider and is_instance_valid(_char_slider):
				_syncing_slider = true
				_char_slider.set_value_no_signal(v)
				_syncing_slider = false
		)
	_char_scroll.resized.connect(_sync_slider_range)
	_char_scroll.gui_input.connect(_on_scroll_gui_input)
	vb.add_child(_char_scroll)

	_char_cards_box = HBoxContainer.new()
	_char_cards_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_char_cards_box.add_theme_constant_override("separation", 10)
	_char_cards_box.resized.connect(_sync_slider_range)
	_char_scroll.add_child(_char_cards_box)

	for prof in CharacterRegistry.get_all_characters():
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 82)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var bvb := VBoxContainer.new()
		bvb.alignment = BoxContainer.ALIGNMENT_CENTER
		bvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		bvb.add_theme_constant_override("separation", 3)
		bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(bvb)

		var resolved := prof.resolve_skin(Settings.get_character_skin(prof.id))
		var av := TextureRect.new()
		av.name = "AvatarTex"
		av.texture = resolved.get_avatar("neutral")
		av.custom_minimum_size = Vector2(52, 52)
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bvb.add_child(av)

		var nlbl := Label.new()
		nlbl.name = "NameLbl"
		nlbl.clip_text = true
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		NeonStyle.apply_label(nlbl, 12, Color.WHITE)
		bvb.add_child(nlbl)

		var cid := prof.id
		btn.pressed.connect(func():
			SfxManager.play("clack")
			_selected_char_id = cid
			_selected_skin_id = Settings.get_character_skin(cid)
			_apply_selection()
			_play_select_fx(cid, _selected_skin_id)
			_scroll_to_selected(true)
			character_confirmed.emit(cid)
		)
		_char_cards_box.add_child(btn)
		_char_buttons[cid] = btn

	_char_slider = _build_horizontal_slider()
	vb.add_child(_char_slider)

	# Footer action bar
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	vb.add_child(foot)

	_confirm_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(180, 32), 12)
	_confirm_btn.pressed.connect(func():
		SfxManager.play("clack")
		Settings.set_character_skin(_selected_char_id, _selected_skin_id)
		character_confirmed.emit(_selected_char_id)
		close_modal()
	)
	foot.add_child(_confirm_btn)

	_close_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(110, 32), 12)
	_close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	foot.add_child(_close_btn)

func refresh() -> void:
	theme = I18n.get_theme()
	_title_lbl.text = I18n.t("char_modal_title")
	_skin_lbl.text = I18n.t("char_skin_lbl") + ":"
	_confirm_btn.text = I18n.t("char_confirm")
	_close_btn.text = I18n.t("menu_close")
	for cid in _char_buttons.keys():
		var prof := CharacterRegistry.resolve_character(cid, Settings.get_character_skin(cid))
		if prof != null:
			var nlbl: Label = _char_buttons[cid].find_child("NameLbl", true, false)
			if nlbl != null:
				nlbl.text = prof.get_display_name()
			var av: TextureRect = _char_buttons[cid].find_child("AvatarTex", true, false)
			if av != null:
				av.texture = prof.get_avatar("neutral")
	_apply_selection()

func _rebuild_skin_row(base_prof: CharacterProfile, active_skin_id: String) -> void:
	_skin_buttons.clear()
	for c in _skin_btns_box.get_children():
		_skin_btns_box.remove_child(c)
		c.queue_free()
	if base_prof == null or not base_prof.has_skins():
		_skin_row.visible = false
		return
	_skin_row.visible = true
	for sk in base_prof.skins:
		var sid := str(sk.get("id", ""))
		var acc: Color = sk.get("accent_color", base_prof.accent_color)
		var is_sel := (sid == active_skin_id)
		var sbtn := NeonStyle.make_button(base_prof.get_skin_display_name(sid), acc if is_sel else Color("#4a5b7a"), Vector2(88, 26), 12)
		sbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sbtn.pressed.connect(func():
			SfxManager.play("clack")
			_selected_skin_id = sid
			Settings.set_character_skin(_selected_char_id, sid)
			_apply_selection()
			_play_select_fx(_selected_char_id, sid)
			character_confirmed.emit(_selected_char_id)
		)
		_skin_btns_box.add_child(sbtn)
		_skin_buttons[sid] = sbtn

func _apply_selection() -> void:
	var prof := CharacterRegistry.resolve_character(_selected_char_id, _selected_skin_id)
	if prof == null:
		prof = CharacterRegistry.get_default_character()
	if prof != null:
		if _selected_skin_id == "" and prof.active_skin_id != "":
			_selected_skin_id = prof.active_skin_id
		var changed := (_portrait_rect.profile != prof or _portrait_rect.texture != prof.portrait_half)
		if changed:
			_portrait_rect.setup(prof, "half")
		_portrait_frame.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b101d"), 2, 2))
		_char_name_lbl.text = prof.get_display_name()
		_char_name_lbl.add_theme_color_override("font_color", prof.accent_color)
		_char_title_lbl.text = prof.get_title()
		_char_bio_lbl.text = prof.get_bio()
		_rebuild_skin_row(prof, prof.active_skin_id)
		if _char_buttons.has(prof.id):
			var av: TextureRect = _char_buttons[prof.id].find_child("AvatarTex", true, false)
			if av != null:
				av.texture = prof.get_avatar("neutral")

	for cid in _char_buttons.keys():
		var p := CharacterRegistry.resolve_character(cid, _selected_skin_id if cid == _selected_char_id else Settings.get_character_skin(cid))
		var col := p.accent_color if (cid == _selected_char_id and p != null) else Color("#334466")
		var bg := Color("#1c2742") if cid == _selected_char_id else Color("#10182b")
		var btn: Button = _char_buttons[cid]
		btn.add_theme_stylebox_override("normal", NeonStyle.panel(col, bg, 2 if cid == _selected_char_id else 1, 4))
		btn.add_theme_stylebox_override("hover", NeonStyle.panel(col.lightened(0.25), bg.lightened(0.08), 2, 4))
		btn.add_theme_stylebox_override("pressed", NeonStyle.panel(col, bg.darkened(0.1), 2, 4))

func _play_select_fx(char_id: String, skin_id: String = "") -> void:
	var prof := CharacterRegistry.resolve_character(char_id, skin_id)
	if prof == null:
		return
	var voices: Array[String] = ["riichi", "tsumo", "pon", "ron"]
	for vk in voices:
		if prof.get_voice(vk) != null:
			SfxManager.play_voice(prof, vk)
			break
	_portrait_rect.trigger_action()
	if _vfx_target != null:
		_vfx_target.spawn_themed_burst(Vector2(246, 206), prof.vfx_theme, prof.accent_color, prof.secondary_color, 20, 145.0)

func _build_horizontal_slider() -> HSlider:
	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.custom_minimum_size = Vector2(0, 20)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.focus_mode = Control.FOCUS_NONE
	sl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var track_sb := StyleBoxFlat.new()
	track_sb.bg_color = Color("#080e1c")
	track_sb.border_color = NeonStyle.NEON_CYAN.darkened(0.32)
	track_sb.set_border_width_all(1)
	track_sb.set_corner_radius_all(4)
	track_sb.content_margin_top = 5
	track_sb.content_margin_bottom = 5

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = Color(NeonStyle.NEON_MAGENTA.r, NeonStyle.NEON_MAGENTA.g, NeonStyle.NEON_MAGENTA.b, 0.34)
	fill_sb.set_corner_radius_all(4)
	fill_sb.content_margin_top = 5
	fill_sb.content_margin_bottom = 5

	sl.add_theme_stylebox_override("slider", track_sb)
	sl.add_theme_stylebox_override("grabber_area", fill_sb)
	sl.add_theme_stylebox_override("grabber_area_highlight", fill_sb)
	sl.add_theme_icon_override("grabber", _make_h_grabber_tex(NeonStyle.NEON_CYAN))
	sl.add_theme_icon_override("grabber_highlight", _make_h_grabber_tex(NeonStyle.NEON_AMBER))
	sl.value_changed.connect(func(v: float):
		if _syncing_slider or not is_instance_valid(_char_scroll):
			return
		_syncing_slider = true
		_char_scroll.scroll_horizontal = int(roundf(v))
		_syncing_slider = false
	)
	return sl

func _make_h_grabber_tex(accent: Color) -> ImageTexture:
	var w := 64
	var h := 14
	var im := Image.create(w, h, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	for y in range(h):
		for x in range(w):
			var corner := (x <= 1 or x >= w - 2) and (y <= 1 or y >= h - 2)
			if corner and (x == 0 or x == w - 1) and (y == 0 or y == h - 1):
				continue
			if x == 0 or x == w - 1 or y == 0 or y == h - 1:
				im.set_pixel(x, y, Color("#0a101d"))
			elif y <= 2:
				im.set_pixel(x, y, accent.lightened(0.32))
			elif y >= h - 3:
				im.set_pixel(x, y, accent.darkened(0.30))
			elif (x in [27, 31, 35]) and y >= 4 and y <= h - 5:
				im.set_pixel(x, y, Color("#0a101d"))
			else:
				im.set_pixel(x, y, accent)
	return ImageTexture.create_from_image(im)

func _on_scroll_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var step_px := 56
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
			_char_scroll.scroll_horizontal = mini(_char_scroll.scroll_horizontal + step_px, int(_char_slider.max_value))
			_char_scroll.accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_LEFT:
			_char_scroll.scroll_horizontal = maxi(_char_scroll.scroll_horizontal - step_px, 0)
			_char_scroll.accept_event()

func _sync_slider_range() -> void:
	if not is_instance_valid(_char_scroll) or not is_instance_valid(_char_cards_box) or not is_instance_valid(_char_slider):
		return
	var total_w := _char_cards_box.get_combined_minimum_size().x
	var view_w := _char_scroll.size.x
	var max_scroll := maxf(0.0, total_w - view_w)
	_syncing_slider = true
	_char_slider.max_value = maxf(1.0, max_scroll)
	_char_slider.editable = max_scroll > 1.0
	var cur := clampf(float(_char_scroll.scroll_horizontal), 0.0, _char_slider.max_value)
	_char_slider.set_value_no_signal(cur)
	_syncing_slider = false

func _scroll_to_selected(only_if_clipped: bool = false) -> void:
	if not _char_buttons.has(_selected_char_id) or not is_instance_valid(_char_scroll):
		return
	_sync_slider_range()
	var btn: Button = _char_buttons[_selected_char_id]
	var view_w := _char_scroll.size.x
	if view_w <= 1.0:
		return
	var cur_scroll := float(_char_scroll.scroll_horizontal)
	if only_if_clipped and btn.position.x >= cur_scroll and (btn.position.x + btn.size.x) <= (cur_scroll + view_w):
		return
	var target := clampf(btn.position.x + btn.size.x * 0.5 - view_w * 0.5, 0.0, _char_slider.max_value)
	_syncing_slider = true
	_char_scroll.scroll_horizontal = int(roundf(target))
	_char_slider.set_value_no_signal(float(_char_scroll.scroll_horizontal))
	_syncing_slider = false
