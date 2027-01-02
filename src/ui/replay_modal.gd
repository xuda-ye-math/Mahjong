class_name ReplayModal
extends ColorRect
## Interactive Match Replay List & Step-by-Step Table Viewer Modal.
## Reconstructs open 4-player hands, melds, kitas, rivers, Dora indicators, scores, and outcomes
## from StatsManager JSON replays saved by MatchEngine.

const TILE_SHADER := preload("res://assets/shaders/tile_glow.gdshader")
const ReplayExporterCls := preload("res://src/core/replay_exporter.gd")

var _panel: PanelContainer
var _root_vb: VBoxContainer

var _replays_meta: Array[Dictionary] = []
var _bookmarks_meta: Array[Dictionary] = []
var _list_tab: String = "replays" # "replays" | "bookmarks"
var _bm_filter: String = "all"    # "all" | "live" | "mistakes" | "training"
var _current_path: String = ""
var _current_data: Dictionary = {}
var _viewing_bookmark_id: String = ""
var _rounds: Array[Dictionary] = []
var _cur_round_idx: int = 0
var _cur_step_idx: int = 0
var _playing: bool = false
var _play_speed: float = 1.0
var _play_accum: float = 0.0

var _ai_enabled: bool = true
var _reveal_all_hands: bool = false
var _analyzer: ReplayAnalyzer = ReplayAnalyzer.new()
var _round_analyzers: Array[ReplayAnalyzer] = []
var _scan_cooldown: float = 0.0
var _last_summary_sig: String = ""
var _confirm_clear_all: bool = false
var _confirm_clear_bookmarks: bool = false

var _round_scroll: ScrollContainer = null
var _round_tabs_box: HBoxContainer = null
var _round_tab_btns: Array[Button] = []
var _saved_round_scroll_h: int = 0
var _bookmark_btn: Button = null
var _practice_btn: Button = null
var _step_btn: Button
var _step_picker_overlay: ColorRect = null
var _step_picker_scroll: ScrollContainer = null
var _step_picker_list_vb: VBoxContainer = null
var _step_picker_btns: Array[Button] = []
var _step_picker_meta: Array[Dictionary] = []
var _picker_next_row: int = 0
var _picker_last_cur_step: int = -1
var _picker_built_round: int = -1
var _picker_styles: Dictionary = {}
var _round_states: Array[Dictionary] = []
var _round_states_idx: int = -1
var _warmup_stage: int = 0
var _play_btn: Button
var _play_icon_tr: TextureRect
var _play_lbl: Label
var _speed_btn: Button
var _reveal_hands_btn: Button
var _wall_toggle_btn: Button
var _show_wall: bool = false
var _ai_toggle_btn: Button
var _arena: PanelContainer
var _arena_stack: Control
var _live_3d_container: Control
var _stage_pivot: Control
var _replay_table_3d: Table3DView
var _replay_dora_lbl: Label
var _replay_dora_box: HBoxContainer
var _replay_dora_entries: Array[Dictionary] = []
var _replay_seat_panels: Array[PanelContainer] = []
var _replay_seat_avatars: Array[AnimatedPortrait] = []
var _replay_seat_wind_lbls: Array[Label] = []
var _replay_seat_name_lbls: Array[Label] = []
var _replay_seat_bubbles: Array[PanelContainer] = []
var _replay_seat_bubble_lbls: Array[Label] = []
var _replay_hand_layer: Control
var _replay_bookmark_layer: Control
var _replay_claim_bar: VBoxContainer
var _replay_wait_panel: PanelContainer
var _replay_wait_box: HBoxContainer
var _replay_result_panel: PanelContainer
var _replay_result_peek_btn: Button
var _replay_result_collapsed: bool = false
var _replay_hand_mat_entries: Array[Dictionary] = []
var _replay_wall_panel: PanelContainer
var _replay_wall_title_lbl: Label
var _replay_wall_next_lbl: Label
var _replay_wall_grid: GridContainer
var _replay_wall_dead_row: HBoxContainer
var _replay_wall_dead_row2: HBoxContainer
var _ai_panel: PanelContainer
var _ai_global_rate_lbl: Label
var _ai_global_blunder_lbl: Label
var _ai_rate_lbl: Label
var _ai_blunder_lbl: Label
var _ai_prev_err_btn: Button
var _ai_next_err_btn: Button
var _shown_decision_step := -1
var _ai_body_box: VBoxContainer

var _last_st: Dictionary = {}

func _ready() -> void:
	color = Color(0.03, 0.05, 0.10, 0.86)
	size = Vector2(960, 540)
	visible = false
	_build_shell()
	if Settings != null and not Settings.tile_back_color_changed.is_connected(_on_replay_tile_color_changed):
		Settings.tile_back_color_changed.connect(_on_replay_tile_color_changed)

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_on_replay_tile_color_changed):
		Settings.tile_back_color_changed.disconnect(_on_replay_tile_color_changed)

func _on_replay_tile_color_changed(_cid: String) -> void:
	if visible and not _rounds.is_empty() and _arena != null:
		_render_board()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay) and _step_picker_overlay.visible:
			if event.keycode == KEY_ESCAPE:
				_close_step_picker()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()
		elif not _rounds.is_empty():
			if event.keycode == KEY_LEFT:
				_step_delta(-1)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_RIGHT:
				_step_delta(1)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_SPACE:
				_toggle_play()
				get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not visible or _rounds.is_empty():
		return
	# Staged post-entry warmup: viewer renders immediately on frame 0, then caches warm incrementally
	if _warmup_stage == 1:
		_precache_round_states(_cur_round_idx)
		_warmup_stage = 2
	elif _warmup_stage == 2:
		_analyzer.get_decision_steps(_player_seat())
		_init_step_picker_shell()
		_warmup_stage = 3
		_refresh_ai_summary_header()
	elif _warmup_stage == 3:
		if _pump_step_picker_rows(28):
			_warmup_stage = 4
	elif _ai_enabled and not _playing and _ai_panel != null and is_instance_valid(_ai_panel):
		_scan_cooldown -= delta
		if _scan_cooldown <= 0.0:
			_scan_cooldown = 0.015
			var pseat := _player_seat()
			var progressed := false
			var summary := _analyzer.get_round_summary(pseat)
			if not bool(summary["done"]):
				_analyzer.step_background_scan(pseat, 1)
				progressed = true
			else:
				for r_off in range(1, _round_analyzers.size()):
					var r_i := (_cur_round_idx + r_off) % _round_analyzers.size()
					var ran: ReplayAnalyzer = _round_analyzers[r_i]
					if not ran.is_seat_prepared(pseat):
						ran.get_decision_steps(pseat)
						progressed = true
						break
					var rs_sum := ran.get_round_summary(pseat)
					if not bool(rs_sum["done"]):
						ran.step_background_scan(pseat, 1)
						progressed = true
						break
			if progressed:
				_refresh_ai_summary_header()
	if not _playing:
		return
	var steps: Array = _rounds[_cur_round_idx]["steps"]
	if _cur_step_idx >= steps.size():
		_playing = false
		_update_playback_labels()
		return
	_play_accum += delta * _play_speed
	if _play_accum >= 0.55:
		_play_accum = 0.0
		_cur_step_idx += 1
		if _cur_step_idx >= steps.size():
			_playing = false
		_render_board()

func _build_shell() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 10)
	_panel.size = Vector2(928, 520)
	_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0d1526", 0.98), 2, 8))
	add_child(_panel)

	_root_vb = VBoxContainer.new()
	_root_vb.add_theme_constant_override("separation", 5)
	_panel.add_child(_root_vb)

func open_replays() -> void:
	_list_tab = "replays"
	_bm_filter = "all"
	_viewing_bookmark_id = ""
	_playing = false
	_confirm_clear_all = false
	_confirm_clear_bookmarks = false
	_rounds.clear()
	_current_data.clear()
	_replays_meta = StatsManager.list_replays()
	_bookmarks_meta = StatsManager.list_bookmarks()
	visible = true
	_show_list_view()

func open_bookmarks() -> void:
	_list_tab = "bookmarks"
	_bm_filter = "all"
	_viewing_bookmark_id = ""
	_playing = false
	_confirm_clear_all = false
	_confirm_clear_bookmarks = false
	_rounds.clear()
	_current_data.clear()
	_replays_meta = StatsManager.list_replays()
	_bookmarks_meta = StatsManager.list_bookmarks()
	visible = true
	_show_list_view()

func close_modal() -> void:
	_destroy_step_picker()
	_round_states.clear()
	_round_states_idx = -1
	_round_analyzers.clear()
	_analyzer = ReplayAnalyzer.new()
	_warmup_stage = 0
	_playing = false
	_confirm_clear_all = false
	_confirm_clear_bookmarks = false
	visible = false

func _clear_root() -> void:
	_round_scroll = null
	_round_tabs_box = null
	_round_tab_btns.clear()
	_bookmark_btn = null
	_practice_btn = null
	_arena = null
	_arena_stack = null
	_live_3d_container = null
	_stage_pivot = null
	_replay_table_3d = null
	_replay_dora_lbl = null
	_replay_dora_box = null
	_replay_dora_entries.clear()
	_replay_seat_panels.clear()
	_replay_seat_avatars.clear()
	_replay_seat_wind_lbls.clear()
	_replay_seat_name_lbls.clear()
	_replay_seat_bubbles.clear()
	_replay_seat_bubble_lbls.clear()
	_replay_hand_layer = null
	_replay_bookmark_layer = null
	_replay_claim_bar = null
	_replay_wait_panel = null
	_replay_wait_box = null
	_replay_result_panel = null
	_replay_result_peek_btn = null
	_replay_wall_panel = null
	_replay_wall_title_lbl = null
	_replay_wall_next_lbl = null
	_replay_wall_grid = null
	_replay_wall_dead_row = null
	_replay_wall_dead_row2 = null
	_replay_hand_mat_entries.clear()
	for c in _root_vb.get_children():
		_root_vb.remove_child(c)
		c.queue_free()

func _show_list_view() -> void:
	_destroy_step_picker()
	_warmup_stage = 0
	_round_analyzers.clear()
	_analyzer = ReplayAnalyzer.new()
	_replays_meta = StatsManager.list_replays()
	_bookmarks_meta = StatsManager.list_bookmarks()
	theme = I18n.get_theme()
	_clear_root()

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	_root_vb.add_child(hdr)

	var rep_tab_btn := NeonStyle.make_button(
		I18n.t("bm_tab_replays"),
		NeonStyle.NEON_CYAN if _list_tab == "replays" else Color("#3a4966"),
		Vector2(108, 28),
		12
	)
	rep_tab_btn.pressed.connect(func():
		SfxManager.play("hover")
		_list_tab = "replays"
		_confirm_clear_all = false
		_confirm_clear_bookmarks = false
		_show_list_view()
	)
	hdr.add_child(rep_tab_btn)

	var bm_tab_btn := NeonStyle.make_button(
		I18n.t("bm_tab_bookmarks", {"n": _bookmarks_meta.size()}),
		NeonStyle.NEON_AMBER if _list_tab == "bookmarks" else Color("#3a4966"),
		Vector2(138, 28),
		12
	)
	bm_tab_btn.pressed.connect(func():
		SfxManager.play("hover")
		_list_tab = "bookmarks"
		_confirm_clear_all = false
		_confirm_clear_bookmarks = false
		_show_list_view()
	)
	hdr.add_child(bm_tab_btn)

	var hdr_sp := Control.new()
	hdr_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hdr_sp)

	if _list_tab == "replays":
		var import_btn := NeonStyle.make_button(I18n.t("replay_import_btn"), NeonStyle.NEON_GREEN, Vector2(96, 28), 12)
		import_btn.pressed.connect(func():
			SfxManager.play("hover")
			_open_import_dialog()
		)
		hdr.add_child(import_btn)

		if not _replays_meta.is_empty():
			var clear_txt := I18n.t("replay_delete_all_confirm") if _confirm_clear_all else I18n.t("replay_delete_all")
			var clear_btn := NeonStyle.make_button(clear_txt, NeonStyle.NEON_AMBER if _confirm_clear_all else NeonStyle.NEON_CRIMSON, Vector2(124 if _confirm_clear_all else 96, 28), 12)
			clear_btn.pressed.connect(func():
				if not _confirm_clear_all:
					SfxManager.play("hover")
					_confirm_clear_all = true
					_show_list_view()
				else:
					SfxManager.play("clack")
					_confirm_clear_all = false
					StatsManager.delete_all_replays()
					_replays_meta = StatsManager.list_replays()
					_show_list_view()
			)
			hdr.add_child(clear_btn)
	else:
		for fkey: String in ["all", "live", "mistakes", "training"]:
			var fbtn := NeonStyle.make_button(
				I18n.t("bm_filter_" + fkey),
				NeonStyle.NEON_CYAN if _bm_filter == fkey else Color("#3a4966"),
				Vector2(74, 28),
				12
			)
			var cap_f := fkey
			fbtn.pressed.connect(func():
				SfxManager.play("hover")
				_bm_filter = cap_f
				_show_list_view()
			)
			hdr.add_child(fbtn)

		if not _bookmarks_meta.is_empty():
			var bm_clr_txt := I18n.t("bm_clear_confirm") if _confirm_clear_bookmarks else I18n.t("bm_clear_all")
			var bm_clr_btn := NeonStyle.make_button(bm_clr_txt, NeonStyle.NEON_AMBER if _confirm_clear_bookmarks else NeonStyle.NEON_CRIMSON, Vector2(114 if _confirm_clear_bookmarks else 92, 28), 12)
			bm_clr_btn.pressed.connect(func():
				if not _confirm_clear_bookmarks:
					SfxManager.play("hover")
					_confirm_clear_bookmarks = true
					_show_list_view()
				else:
					SfxManager.play("clack")
					_confirm_clear_bookmarks = false
					StatsManager.delete_all_bookmarks()
					_bookmarks_meta = StatsManager.list_bookmarks()
					_show_list_view()
			)
			hdr.add_child(bm_clr_btn)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_AMBER, Vector2(86, 28), 12)
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	hdr.add_child(close_btn)

	if _list_tab == "bookmarks":
		_render_bookmarks_list()
	else:
		_render_replays_list()

func _render_replays_list() -> void:
	if _replays_meta.is_empty():
		var sp1 := Control.new(); sp1.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp1)
		var empty_l := Label.new()
		empty_l.text = I18n.t("replay_empty")
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(empty_l, 12, NeonStyle.TEXT_DIM)
		_root_vb.add_child(empty_l)
		var sp2 := Control.new(); sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp2)
		return

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vb.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 6)
	scroll.add_child(list_vb)

	for entry in _replays_meta:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2a3f66"), Color("#121c33", 0.94), 1, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var ts := int(entry.get("timestamp", 0))
		var dt := Time.get_datetime_string_from_unix_time(ts, true) if ts > 0 else "--"
		var mode_k := "mode_" + Settings.normalize_match_mode(str(entry.get("match_mode", "4p_east")))
		var char_names: Array[String] = []
		for cinfo in entry.get("chars", []):
			if typeof(cinfo) == TYPE_DICTIONARY:
				var names_d: Dictionary = cinfo.get("names", {})
				char_names.append(str(names_d.get(I18n.current_locale, names_d.get("zh_CN", cinfo.get("id", "?")))))
		var c_str := " / ".join(char_names) if not char_names.is_empty() else ("%dP" % int(entry.get("player_count", 4)))

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 3)
		row.add_child(info_vb)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 6)
		info_vb.add_child(top_hb)

		var top_l := Label.new()
		top_l.text = "%s  ·  %s  (%d局 / %d步)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))] if I18n.current_locale.begins_with("zh") else ("%s  ·  %s  (%d rounds / %d steps)" % [dt, I18n.t(mode_k), int(entry.get("round_count", 1)), int(entry.get("event_count", 0))])
		NeonStyle.apply_label(top_l, 12, NeonStyle.NEON_AMBER)
		top_hb.add_child(top_l)

		if bool(entry.get("is_training", false)):
			var t_sb := NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0a1d17", 0.92), 1, 1)
			t_sb.content_margin_left = 5
			t_sb.content_margin_right = 5
			var t_pill := PanelContainer.new()
			t_pill.add_theme_stylebox_override("panel", t_sb)
			var t_l := Label.new()
			t_l.text = I18n.t("train_mode_tag")
			NeonStyle.apply_label(t_l, 12, NeonStyle.NEON_GREEN)
			t_pill.add_child(t_l)
			top_hb.add_child(t_pill)

		var ai_diff := str(entry.get("ai_difficulty", ""))
		if ai_diff in ["easy", "normal", "hard", "master"]:
			var d_col := Color("#5eead4") if ai_diff == "easy" else (NeonStyle.NEON_CYAN if ai_diff == "normal" else (NeonStyle.NEON_AMBER if ai_diff == "hard" else NeonStyle.NEON_MAGENTA))
			var d_sb := NeonStyle.panel(d_col, Color("#0b1324", 0.92), 1, 1)
			d_sb.content_margin_left = 5
			d_sb.content_margin_right = 5
			var d_pill := PanelContainer.new()
			d_pill.add_theme_stylebox_override("panel", d_sb)
			var d_l := Label.new()
			d_l.text = I18n.t("diff_" + ai_diff)
			NeonStyle.apply_label(d_l, 11, d_col)
			d_pill.add_child(d_l)
			top_hb.add_child(d_pill)

		if bool(entry.get("is_lan", false)):
			var lan_sb := NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1324", 0.92), 1, 1)
			lan_sb.content_margin_left = 5
			lan_sb.content_margin_right = 5
			var lan_pill := PanelContainer.new()
			lan_pill.add_theme_stylebox_override("panel", lan_sb)
			var lan_l := Label.new()
			lan_l.text = I18n.t("home_lan_badge")
			NeonStyle.apply_label(lan_l, 11, NeonStyle.NEON_CYAN)
			lan_pill.add_child(lan_l)
			top_hb.add_child(lan_pill)

		var sub_l := Label.new()
		sub_l.text = c_str
		NeonStyle.apply_label(sub_l, 12, NeonStyle.TEXT_MAIN)
		info_vb.add_child(sub_l)

		if bool(entry.get("has_result", false)):
			var pcount := int(entry.get("player_count", 4))
			var rank := int(entry.get("player_rank", 0))
			var score := int(entry.get("player_score", 0))
			var r_col := NeonStyle.NEON_AMBER if rank == 1 else (NeonStyle.NEON_CYAN if rank == 2 else (NeonStyle.NEON_CRIMSON if rank >= pcount else NeonStyle.TEXT_MAIN))
			var res_vb := VBoxContainer.new()
			res_vb.custom_minimum_size = Vector2(78, 0)
			res_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			res_vb.add_theme_constant_override("separation", 1)
			var rk_l := Label.new()
			rk_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			rk_l.text = I18n.t("replay_rank_fmt", {"n": rank})
			NeonStyle.apply_label(rk_l, 13, r_col)
			res_vb.add_child(rk_l)
			var sc_l := Label.new()
			sc_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			sc_l.text = str(score)
			NeonStyle.apply_label(sc_l, 11, NeonStyle.NEON_CRIMSON if score < 0 else NeonStyle.NEON_CYAN)
			res_vb.add_child(sc_l)
			row.add_child(res_vb)

		var cap_path := str(entry["path"])
		var open_b := NeonStyle.make_button(I18n.t("replay_play"), NeonStyle.NEON_CYAN, Vector2(84, 32), 12)
		open_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		open_b.pressed.connect(func():
			SfxManager.play("hover")
			_confirm_clear_all = false
			_open_replay_file(cap_path)
		)
		row.add_child(open_b)

		var exp_b := NeonStyle.make_button(I18n.t("replay_export_short"), NeonStyle.NEON_GREEN, Vector2(58, 32), 12)
		exp_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		exp_b.pressed.connect(func():
			SfxManager.play("hover")
			var rdata := StatsManager.load_replay(cap_path)
			if not rdata.is_empty():
				ReplayExporterCls.open_export_dialog(self, rdata)
		)
		row.add_child(exp_b)

		var del_b := NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(32, 32), 12)
		del_b.size = Vector2(32, 32)
		del_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		del_b.tooltip_text = I18n.t("replay_delete")
		del_b.pressed.connect(func():
			SfxManager.play("clack")
			_confirm_clear_all = false
			StatsManager.delete_replay(cap_path)
			_replays_meta = StatsManager.list_replays()
			_show_list_view()
		)
		var x_center := CenterContainer.new()
		x_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		x_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		del_b.add_child(x_center)
		var x_icon := TextureRect.new()
		x_icon.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CRIMSON)
		x_icon.custom_minimum_size = Vector2(18, 18)
		x_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		x_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		x_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		x_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		x_center.add_child(x_icon)
		row.add_child(del_b)
		list_vb.add_child(card)

func _render_bookmarks_list() -> void:
	var filtered: Array[Dictionary] = []
	for bm in _bookmarks_meta:
		var grade := str(bm.get("ai_grade", ""))
		var src := str(bm.get("source", "replay"))
		if _bm_filter == "mistakes" and not (grade in ["inaccuracy", "mistake"]):
			continue
		if _bm_filter in ["training", "live"] and src != _bm_filter:
			continue
		filtered.append(bm)

	if filtered.is_empty():
		var sp1 := Control.new(); sp1.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp1)
		var empty_l := Label.new()
		empty_l.text = I18n.t("bm_empty")
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		NeonStyle.apply_label(empty_l, 12, NeonStyle.TEXT_DIM)
		_root_vb.add_child(empty_l)
		var sp2 := Control.new(); sp2.size_flags_vertical = Control.SIZE_EXPAND_FILL; _root_vb.add_child(sp2)
		return

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vb.add_child(scroll)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 6)
	scroll.add_child(list_vb)

	for bm in filtered:
		var card := PanelContainer.new()
		var grade := str(bm.get("ai_grade", ""))
		var border_col := _grade_color(grade) if (grade in ["optimal", "good", "inaccuracy", "mistake"]) else Color("#2f4770")
		card.add_theme_stylebox_override("panel", NeonStyle.panel(border_col, Color("#121c33", 0.94), 1, 8))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.add_theme_constant_override("separation", 4)
		row.add_child(info_vb)

		var top_hb := HBoxContainer.new()
		top_hb.add_theme_constant_override("separation", 6)
		info_vb.add_child(top_hb)

		var rwind := int(bm.get("round_wind", 0))
		var ridx := int(bm.get("round_index", 0))
		var rtxt := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % rwind), "num": ridx + 1})
		var hb_n := int(bm.get("honba", 0))
		if hb_n > 0:
			rtxt += "-%d" % hb_n
		var tnum := int(bm.get("turn_num", 1))
		var ts := int(bm.get("created_at", 0))
		var dt := Time.get_datetime_string_from_unix_time(ts, true) if ts > 0 else "--"
		var ttl_l := Label.new()
		ttl_l.text = "%s · %s  (%s)" % [rtxt, I18n.t("replay_turn_fmt", {"n": tnum}), dt]
		NeonStyle.apply_label(ttl_l, 12, NeonStyle.NEON_AMBER)
		top_hb.add_child(ttl_l)

		var src := str(bm.get("source", "replay"))
		var src_col := NeonStyle.NEON_AMBER if src == "live" else (NeonStyle.NEON_GREEN if src == "training" else NeonStyle.NEON_CYAN)
		var src_sb := NeonStyle.panel(src_col, Color("#0a1426", 0.92), 1, 1)
		src_sb.content_margin_left = 5
		src_sb.content_margin_right = 5
		var src_pill := PanelContainer.new()
		src_pill.add_theme_stylebox_override("panel", src_sb)
		var src_l := Label.new()
		src_l.text = I18n.t("bm_src_" + src) if src in ["training", "live"] else I18n.t("bm_src_replay")
		NeonStyle.apply_label(src_l, 12, src_col)
		src_pill.add_child(src_l)
		top_hb.add_child(src_pill)

		if grade in ["optimal", "good", "inaccuracy", "mistake", "pending"]:
			var g_col := NeonStyle.NEON_CYAN if grade == "pending" else _grade_color(grade)
			var g_sb := NeonStyle.panel(g_col, Color("#0a1426", 0.92), 1, 1)
			g_sb.content_margin_left = 5
			g_sb.content_margin_right = 5
			var g_pill := PanelContainer.new()
			g_pill.add_theme_stylebox_override("panel", g_sb)
			var g_l := Label.new()
			g_l.text = I18n.t("bm_pending_ai") if grade == "pending" else I18n.t("replay_ai_grade_" + grade)
			NeonStyle.apply_label(g_l, 12, g_col)
			g_pill.add_child(g_l)
			top_hb.add_child(g_pill)

		# Mini hand preview + Dora strip
		var rdata: Dictionary = bm.get("round_data", {})
		var rs: Dictionary = rdata.get("start", {})
		var aka := bool(rs.get("aka_dora_enabled", true))
		var hprev: Array = bm.get("hand_preview", [])
		var drawn_tid := int(bm.get("drawn_tile", -1))
		var dora_inds: Array = bm.get("dora_indicators", [])
		if not hprev.is_empty():
			var hrow := HBoxContainer.new()
			hrow.add_theme_constant_override("separation", 1)
			info_vb.add_child(hrow)
			var pool_h: Array[int] = []
			var has_d := false
			for rt in hprev:
				var tid := int(rt)
				if drawn_tid >= 0 and tid == drawn_tid and not has_d:
					has_d = true
					continue
				pool_h.append(tid)
			MahjongTile.sort_ids(pool_h)
			for tid in pool_h:
				hrow.add_child(_tile_icon(tid, aka, Vector2(16, 22)))
			if has_d:
				var gap_d := Control.new()
				gap_d.custom_minimum_size = Vector2(4, 1)
				hrow.add_child(gap_d)
				hrow.add_child(_tile_icon(drawn_tid, aka, Vector2(16, 22), false, true))
			if not dora_inds.is_empty():
				var gap_dr := Control.new()
				gap_dr.custom_minimum_size = Vector2(10, 1)
				hrow.add_child(gap_dr)
				var dl := Label.new()
				dl.text = I18n.t("dora_label") + ":"
				NeonStyle.apply_label(dl, 12, NeonStyle.TEXT_DIM)
				hrow.add_child(dl)
				for di in dora_inds:
					hrow.add_child(_tile_icon(int(di), aka, Vector2(15, 21)))

		var best_d: Dictionary = bm.get("ai_best", {})
		var act_d: Dictionary = bm.get("ai_actual", {})
		if not best_d.is_empty():
			var ai_line := Label.new()
			var b_str := "%s (%.1f%%)" % [_format_cand_label(best_d, aka), float(best_d.get("prob", 0.0)) * 100.0]
			if not act_d.is_empty():
				var a_str := "%s (%.1f%%)" % [_format_cand_label(act_d, aka), float(bm.get("ai_actual_prob", 0.0)) * 100.0]
				if bool(bm.get("ai_is_best", false)):
					ai_line.text = "%s: %s" % [I18n.t("replay_ai_best"), b_str]
					NeonStyle.apply_label(ai_line, 12, NeonStyle.NEON_GREEN)
				else:
					ai_line.text = "%s: %s   →   %s: %s" % [I18n.t("replay_ai_actual"), a_str, I18n.t("replay_ai_best"), b_str]
					NeonStyle.apply_label(ai_line, 12, _grade_color(grade) if grade != "" else NeonStyle.NEON_CYAN)
			else:
				ai_line.text = "%s: %s" % [I18n.t("replay_ai_best"), b_str]
				NeonStyle.apply_label(ai_line, 12, NeonStyle.NEON_CYAN)
			info_vb.add_child(ai_line)

		var note_str := str(bm.get("note", "")).strip_edges()
		if note_str != "":
			var nl := Label.new()
			nl.text = I18n.t("bm_note_prefix", {"note": note_str})
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			NeonStyle.apply_label(nl, 12, Color("#fde68a"))
			info_vb.add_child(nl)

		var cap_bm: Dictionary = bm
		var cap_id := str(bm.get("id", ""))

		var rev_b := NeonStyle.make_button(I18n.t("bm_review_btn"), NeonStyle.NEON_CYAN, Vector2(68, 32), 12)
		rev_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rev_b.pressed.connect(func():
			SfxManager.play("hover")
			_confirm_clear_bookmarks = false
			_open_bookmark_viewer(cap_bm)
		)
		row.add_child(rev_b)

		var prac_b := NeonStyle.make_button(I18n.t("bm_practice_btn"), NeonStyle.NEON_GREEN, Vector2(80, 32), 12)
		prac_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prac_b.pressed.connect(func():
			SfxManager.play("riichi")
			_confirm_clear_bookmarks = false
			_practice_from_bookmark(cap_bm)
		)
		row.add_child(prac_b)

		var note_b := NeonStyle.make_button(I18n.t("bm_note_btn"), NeonStyle.NEON_AMBER, Vector2(56, 32), 12)
		note_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		note_b.pressed.connect(func():
			SfxManager.play("hover")
			_open_bookmark_note_dialog(cap_bm, func(): _show_list_view())
		)
		row.add_child(note_b)

		var del_b := NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(32, 32), 12)
		del_b.size = Vector2(32, 32)
		del_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		del_b.tooltip_text = I18n.t("replay_delete")
		del_b.pressed.connect(func():
			SfxManager.play("clack")
			_confirm_clear_bookmarks = false
			StatsManager.delete_bookmark(cap_id)
			_bookmarks_meta = StatsManager.list_bookmarks()
			_show_list_view()
		)
		var xc := CenterContainer.new()
		xc.set_anchors_preset(Control.PRESET_FULL_RECT)
		xc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		del_b.add_child(xc)
		var xi := TextureRect.new()
		xi.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CRIMSON)
		xi.custom_minimum_size = Vector2(18, 18)
		xi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		xi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		xi.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		xi.mouse_filter = Control.MOUSE_FILTER_IGNORE
		xc.add_child(xi)
		row.add_child(del_b)
		list_vb.add_child(card)

func _open_bookmark_viewer(bm: Dictionary) -> void:
	var rdata: Dictionary = bm.get("round_data", {})
	if rdata.is_empty() or not rdata.has("start"):
		return
	var rs: Dictionary = rdata["start"]
	var steps: Array = rdata.get("steps", [])
	var evs: Array = [rs]
	evs.append_array(steps)
	_viewing_bookmark_id = str(bm.get("id", ""))
	_current_path = "bookmark:" + _viewing_bookmark_id
	_current_data = {
		"timestamp": int(bm.get("match_id", bm.get("created_at", 0))),
		"match_mode": str(bm.get("match_mode", rs.get("match_mode", "4p_east"))),
		"player_count": int(bm.get("player_count", rs.get("player_count", 4))),
		"chars": bm.get("chars", []),
		"local_seat": int(bm.get("local_seat", 0)),
		"events": evs,
	}
	_rounds = [{"start": rs, "steps": steps}]
	_cur_round_idx = 0
	_cur_step_idx = clampi(int(bm.get("step_idx", 0)), 0, steps.size())
	_reveal_all_hands = false
	_replay_result_collapsed = false
	_playing = false
	_saved_round_scroll_h = 0
	_rebuild_round_analyzers()
	_show_viewer()

func _practice_from_bookmark(bm: Dictionary) -> void:
	var snap: Dictionary = (bm.get("engine_snapshot", {}) as Dictionary).duplicate(true)
	if snap.is_empty():
		var rdata: Dictionary = bm.get("round_data", {})
		if rdata.is_empty():
			return
		var pov := int(bm.get("local_seat", 0))
		snap = ReplayAnalyzer.build_playable_snapshot(rdata, int(bm.get("step_idx", 0)), pov)
	elif not snap.has("_resume_replay_log"):
		var rdata2: Dictionary = bm.get("round_data", {})
		if rdata2.has("start"):
			var rlog: Array = [(rdata2["start"] as Dictionary).duplicate(true)]
			var rsteps: Array = rdata2.get("steps", [])
			var lim := clampi(int(bm.get("step_idx", 0)), 0, rsteps.size())
			for idx in range(lim):
				rlog.append((rsteps[idx] as Dictionary).duplicate(true))
			snap["_resume_replay_log"] = rlog
	if snap.is_empty():
		return
	GameSession.setup_training_from_bookmark(bm, snap)
	close_modal()
	if get_tree() != null:
		SceneTransition.transition_to("res://src/scenes/table_scene.tscn", NeonStyle.NEON_GREEN)

func _practice_from_current() -> void:
	if _rounds.is_empty() or _cur_round_idx < 0 or _cur_round_idx >= _rounds.size():
		return
	var rdata: Dictionary = _rounds[_cur_round_idx]
	var steps: Array = rdata.get("steps", [])
	var practice_step := _cur_step_idx
	if practice_step >= steps.size() and practice_step > 0:
		var st_cur := _reconstruct_state(_cur_round_idx, practice_step)
		if not (st_cur.get("round_result", {}) as Dictionary).is_empty():
			practice_step = maxi(0, steps.size() - 1)
	var pov := _player_seat()
	var snap := ReplayAnalyzer.build_playable_snapshot(rdata, practice_step, pov)
	if snap.is_empty():
		return
	var rs: Dictionary = rdata.get("start", {})
	var bm_ctx := {
		"match_mode": str(_current_data.get("match_mode", rs.get("match_mode", "4p_east"))),
		"player_count": int(rs.get("player_count", _current_data.get("player_count", 4))),
		"chars": _current_data.get("chars", []),
		"local_seat": pov,
	}
	GameSession.setup_training_from_bookmark(bm_ctx, snap)
	close_modal()
	if get_tree() != null:
		SceneTransition.transition_to("res://src/scenes/table_scene.tscn", NeonStyle.NEON_GREEN)

func _open_bookmark_note_dialog(bm: Dictionary, on_done: Callable = Callable()) -> void:
	var refresh_cb := func():
		_bookmarks_meta = StatsManager.list_bookmarks()
		if on_done.is_valid():
			on_done.call()
	NeonStyle.open_bookmark_note_dialog(self, bm, refresh_cb, refresh_cb)

func _open_replay_file(path: String) -> void:
	var data := StatsManager.load_replay(path)
	if data.is_empty():
		return
	_viewing_bookmark_id = ""
	_current_path = path
	_current_data = data
	_rounds.clear()
	var events: Array = data.get("events", [])
	var cur_round: Dictionary = {}
	for ev in events:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		if str(ev.get("event", "")) == "round_start":
			if not cur_round.is_empty():
				_rounds.append(cur_round)
			cur_round = {"start": ev, "steps": []}
		elif not cur_round.is_empty():
			cur_round["steps"].append(ev)
	if not cur_round.is_empty():
		_rounds.append(cur_round)

	if _rounds.is_empty():
		return
	_cur_round_idx = 0
	_cur_step_idx = 0
	_reveal_all_hands = false
	_replay_result_collapsed = false
	_playing = false
	_saved_round_scroll_h = 0
	_rebuild_round_analyzers()
	_show_viewer()

func _rebuild_round_analyzers() -> void:
	_round_analyzers.clear()
	for i in range(_rounds.size()):
		var an := ReplayAnalyzer.new()
		an.bind_round(_rounds[i], "%s:%d" % [_current_path, i])
		_round_analyzers.append(an)
	if _cur_round_idx >= 0 and _cur_round_idx < _round_analyzers.size():
		_analyzer = _round_analyzers[_cur_round_idx]
	else:
		_analyzer = ReplayAnalyzer.new()

func _player_seat() -> int:
	var pcount: int = int(_rounds[_cur_round_idx]["start"].get("player_count", 4)) if not _rounds.is_empty() else int(_current_data.get("player_count", 4))
	return clampi(int(_current_data.get("local_seat", 0)), 0, maxi(0, pcount - 1))

func _apply_speed_btn_style() -> void:
	if _speed_btn == null or not is_instance_valid(_speed_btn):
		return
	var is_fast := _play_speed >= 1.5
	var acc := NeonStyle.NEON_AMBER if is_fast else NeonStyle.NEON_CYAN
	_speed_btn.text = "x2" if is_fast else "x1"
	_speed_btn.tooltip_text = "x2" if is_fast else "x1"
	NeonStyle.apply_button_style(_speed_btn, acc, 12)
	for st_name in ["normal", "hover", "pressed", "disabled"]:
		var sb := _speed_btn.get_theme_stylebox(st_name) as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = 0
			sb.content_margin_right = 0

func _toggle_speed() -> void:
	SfxManager.play("hover")
	_play_speed = 2.0 if _play_speed < 1.5 else 1.0
	_apply_speed_btn_style()

func _open_import_dialog() -> void:
	var ov := ColorRect.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.04, 0.09, 0.86)
	add_child(ov)

	var pnl := PanelContainer.new()
	pnl.position = Vector2(150, 70)
	pnl.size = Vector2(660, 400)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0b1322", 0.98), 2, 10))
	ov.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pnl.add_child(vb)

	var hdr := Label.new()
	hdr.text = "导入外部牌谱 (天凤 / 雀魂 / 原生 JSON)" if I18n.current_locale.begins_with("zh") else "Import Replay (Tenhou / Majsoul / Native JSON)"
	NeonStyle.apply_label(hdr, 12, NeonStyle.NEON_GREEN)
	vb.add_child(hdr)

	var te := TextEdit.new()
	te.size_flags_vertical = Control.SIZE_EXPAND_FILL
	te.placeholder_text = "粘贴天凤 log JSON、雀魂导出 JSON 或本游戏牌谱 JSON..." if I18n.current_locale.begins_with("zh") else "Paste Tenhou log JSON, Majsoul JSON, or native replay JSON..."
	vb.add_child(te)

	var err_l := Label.new()
	err_l.text = ""
	NeonStyle.apply_label(err_l, 12, NeonStyle.NEON_CRIMSON)
	vb.add_child(err_l)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)

	var file_btn := NeonStyle.make_button("选择文件..." if I18n.current_locale.begins_with("zh") else "From File...", NeonStyle.NEON_CYAN, Vector2(110, 28), 12)
	file_btn.pressed.connect(func():
		var fd := FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.filters = PackedStringArray(["*.json,*.txt ; Replay JSON/Text"])
		fd.file_selected.connect(func(path: String):
			var f := FileAccess.open(path, FileAccess.READ)
			if f != null:
				te.text = f.get_as_text()
				f.close()
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free())
		ov.add_child(fd)
		fd.popup_centered(Vector2i(620, 420))
	)
	row.add_child(file_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	var ok_btn := NeonStyle.make_button("确认导入" if I18n.current_locale.begins_with("zh") else "Import", NeonStyle.NEON_GREEN, Vector2(100, 28), 12)
	ok_btn.pressed.connect(func():
		var imp_cls = preload("res://src/core/replay_importer.gd")
		var res: Dictionary = imp_cls.parse_text(te.text)
		if not bool(res.get("ok", false)):
			err_l.text = str(res.get("error", "Import failed"))
			return
		var meta: Dictionary = res["meta"]
		var evs: Array = res["events"]
		var rid := int(Time.get_unix_time_from_system())
		StatsManager.save_match_replay(rid, meta, evs)
		_replays_meta = StatsManager.list_replays()
		ov.queue_free()
		_show_list_view()
	)
	row.add_child(ok_btn)

	var cancel_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(88, 28), 12)
	cancel_btn.pressed.connect(func(): ov.queue_free())
	row.add_child(cancel_btn)

func _show_viewer() -> void:
	_destroy_step_picker()
	_round_states.clear()
	_round_states_idx = -1
	theme = I18n.get_theme()
	_clear_root()
	_ai_panel = null
	_ai_global_rate_lbl = null
	_ai_global_blunder_lbl = null
	_ai_rate_lbl = null
	_ai_blunder_lbl = null
	_ai_prev_err_btn = null
	_ai_next_err_btn = null
	_ai_body_box = null
	_last_summary_sig = ""

	if _round_analyzers.size() != _rounds.size():
		_rebuild_round_analyzers()
	if _cur_round_idx >= 0 and _cur_round_idx < _round_analyzers.size():
		_analyzer = _round_analyzers[_cur_round_idx]
	else:
		_analyzer.bind_round(_rounds[_cur_round_idx], "%s:%d" % [_current_path, _cur_round_idx])
	_warmup_stage = 1

	# Top bar: Back to list + Round selector tabs + AI Review Toggle + Speed + Close
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	_root_vb.add_child(top)

	var back_b := NeonStyle.make_button(I18n.t("replay_back_list"), NeonStyle.NEON_AMBER, Vector2(96, 26), 12)
	back_b.pressed.connect(func():
		SfxManager.play("hover")
		_playing = false
		_show_list_view()
	)
	top.add_child(back_b)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_scroll.custom_minimum_size = Vector2(0, 28)
	r_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var r_hsb := r_scroll.get_h_scroll_bar()
	if r_hsb != null:
		r_hsb.custom_minimum_size = Vector2(0, 6)
		r_hsb.value_changed.connect(func(val: float):
			_saved_round_scroll_h = int(val)
		)
	r_scroll.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_LEFT:
				r_scroll.scroll_horizontal = maxi(0, r_scroll.scroll_horizontal - 56)
				_saved_round_scroll_h = r_scroll.scroll_horizontal
				r_scroll.accept_event()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN or ev.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
				r_scroll.scroll_horizontal += 56
				_saved_round_scroll_h = r_scroll.scroll_horizontal
				r_scroll.accept_event()
	)
	top.add_child(r_scroll)
	_round_scroll = r_scroll

	var r_tabs := HBoxContainer.new()
	r_tabs.add_theme_constant_override("separation", 4)
	r_scroll.add_child(r_tabs)
	_round_tabs_box = r_tabs
	_round_tab_btns.clear()
	for i in range(_rounds.size()):
		var rs: Dictionary = _rounds[i]["start"]
		var rtxt := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(rs.get("round_wind", 0))), "num": int(rs.get("round_index", 0)) + 1})
		var hb_n := int(rs.get("honba", 0))
		if hb_n > 0:
			rtxt += "-%d" % hb_n
		var rb := NeonStyle.make_button(rtxt, NeonStyle.NEON_CYAN if i == _cur_round_idx else Color("#3a4966"), Vector2(54, 24), 12)
		var cap_i := i
		rb.pressed.connect(func():
			SfxManager.play("hover")
			_switch_round(cap_i, 0)
		)
		r_tabs.add_child(rb)
		_round_tab_btns.append(rb)
	_sync_round_tab_scroll.call_deferred(false)
	r_scroll.resized.connect(_sync_round_tab_scroll.bind(false), CONNECT_ONE_SHOT)

	_reveal_hands_btn = NeonStyle.make_button(
		"%s: %s" % [I18n.t("replay_reveal_hands"), "ON" if _reveal_all_hands else "OFF"],
		NeonStyle.NEON_AMBER if _reveal_all_hands else Color("#3a4966"),
		Vector2(94, 26),
		12
	)
	_reveal_hands_btn.pressed.connect(func():
		SfxManager.play("hover")
		_reveal_all_hands = not _reveal_all_hands
		_reveal_hands_btn.text = "%s: %s" % [I18n.t("replay_reveal_hands"), "ON" if _reveal_all_hands else "OFF"]
		NeonStyle.apply_button_style(_reveal_hands_btn, NeonStyle.NEON_AMBER if _reveal_all_hands else Color("#3a4966"), 12)
		_refresh_step_picker_privacy()
		_render_board()
	)
	top.add_child(_reveal_hands_btn)

	_wall_toggle_btn = NeonStyle.make_button(
		"%s: %s" % [I18n.t("train_wall_btn"), "ON" if _show_wall else "OFF"],
		NeonStyle.NEON_GREEN if _show_wall else Color("#3a4966"),
		Vector2(94, 26),
		12
	)
	_wall_toggle_btn.pressed.connect(func():
		SfxManager.play("hover")
		_show_wall = not _show_wall
		_wall_toggle_btn.text = "%s: %s" % [I18n.t("train_wall_btn"), "ON" if _show_wall else "OFF"]
		NeonStyle.apply_button_style(_wall_toggle_btn, NeonStyle.NEON_GREEN if _show_wall else Color("#3a4966"), 12)
		_refresh_replay_wall_panel(_reconstruct_state(_cur_round_idx, _cur_step_idx))
	)
	top.add_child(_wall_toggle_btn)

	_ai_toggle_btn = NeonStyle.make_button(
		"%s: %s" % [I18n.t("replay_ai_toggle"), "ON" if _ai_enabled else "OFF"],
		NeonStyle.NEON_MAGENTA if _ai_enabled else Color("#3a4966"),
		Vector2(102, 26),
		12
	)
	_ai_toggle_btn.pressed.connect(func():
		SfxManager.play("hover")
		_ai_enabled = not _ai_enabled
		_show_viewer()
	)
	top.add_child(_ai_toggle_btn)

	var close_b := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(64, 26), 12)
	close_b.pressed.connect(func():
		SfxManager.play("hover")
		close_modal()
	)
	top.add_child(close_b)

	# Body Row: Left 3D Table Arena + Right Master AI Review Panel
	var body_hb := HBoxContainer.new()
	body_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hb.add_theme_constant_override("separation", 6)
	_root_vb.add_child(body_hb)

	_arena = PanelContainer.new()
	_arena.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena.clip_contents = true
	_arena.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN.darkened(0.35), Color("#0c0912", 1.0), 2, 2))
	body_hb.add_child(_arena)
	_build_arena_views()

	if _ai_enabled:
		_build_ai_panel(body_hb)

	# Bottom Playback Controls
	var ctrl := HBoxContainer.new()
	ctrl.alignment = BoxContainer.ALIGNMENT_CENTER
	ctrl.add_theme_constant_override("separation", 6)
	_root_vb.add_child(ctrl)

	var start_b := NeonStyle.make_button(I18n.t("replay_start"), NeonStyle.NEON_CRIMSON, Vector2(78, 28), 12)
	start_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = 0
		_render_board()
	)
	ctrl.add_child(start_b)

	var prev_b := NeonStyle.make_button(I18n.t("replay_prev"), NeonStyle.NEON_CYAN, Vector2(86, 28), 12)
	prev_b.pressed.connect(func(): _step_delta(-1))
	ctrl.add_child(prev_b)

	_play_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(88, 28), 12)
	_play_btn.pressed.connect(_toggle_play)
	var play_hb := HBoxContainer.new()
	play_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	play_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	play_hb.add_theme_constant_override("separation", 6)
	play_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_btn.add_child(play_hb)
	_play_icon_tr = TextureRect.new()
	_play_icon_tr.custom_minimum_size = Vector2(12, 12)
	_play_icon_tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_play_icon_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_play_icon_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_play_icon_tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_play_icon_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_hb.add_child(_play_icon_tr)
	_play_lbl = Label.new()
	_play_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_play_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_play_lbl, 12, NeonStyle.TEXT_MAIN)
	play_hb.add_child(_play_lbl)
	ctrl.add_child(_play_btn)

	_speed_btn = NeonStyle.make_button("x1", NeonStyle.NEON_CYAN, Vector2(28, 28), 12)
	_speed_btn.size = Vector2(28, 28)
	_speed_btn.pressed.connect(_toggle_speed)
	_apply_speed_btn_style()
	ctrl.add_child(_speed_btn)

	var next_b := NeonStyle.make_button(I18n.t("replay_next"), NeonStyle.NEON_CYAN, Vector2(86, 28), 12)
	next_b.pressed.connect(func(): _step_delta(1))
	ctrl.add_child(next_b)

	var end_b := NeonStyle.make_button(I18n.t("replay_end"), NeonStyle.NEON_CRIMSON, Vector2(78, 28), 12)
	end_b.pressed.connect(func():
		_playing = false
		_cur_step_idx = _rounds[_cur_round_idx]["steps"].size()
		_render_board()
	)
	ctrl.add_child(end_b)

	_step_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(114, 28), 12)
	_step_btn.tooltip_text = I18n.t("replay_jump_tip")
	_step_btn.pressed.connect(_open_step_picker)
	ctrl.add_child(_step_btn)

	_bookmark_btn = NeonStyle.make_button(I18n.t("bm_add_btn"), NeonStyle.NEON_AMBER, Vector2(88, 28), 12)
	_bookmark_btn.pressed.connect(_on_bookmark_btn_pressed)
	ctrl.add_child(_bookmark_btn)

	_practice_btn = NeonStyle.make_button(I18n.t("bm_practice_btn"), NeonStyle.NEON_GREEN, Vector2(88, 28), 12)
	_practice_btn.pressed.connect(func():
		SfxManager.play("riichi")
		_practice_from_current()
	)
	ctrl.add_child(_practice_btn)

	var export_b := NeonStyle.make_button(I18n.t("replay_export_btn"), NeonStyle.NEON_CYAN, Vector2(88, 28), 12)
	export_b.pressed.connect(func():
		SfxManager.play("hover")
		_playing = false
		if not _current_data.is_empty():
			ReplayExporterCls.open_export_dialog(self, _current_data)
	)
	ctrl.add_child(export_b)

	_render_board()

func _refresh_round_tab_styles() -> void:
	for i in range(_round_tab_btns.size()):
		var rb := _round_tab_btns[i]
		if is_instance_valid(rb):
			NeonStyle.apply_button_style(rb, NeonStyle.NEON_CYAN if i == _cur_round_idx else Color("#3a4966"), 12)

func _sync_round_tab_scroll(center_even_if_visible: bool = false) -> void:
	if _round_scroll == null or not is_instance_valid(_round_scroll) or _round_tabs_box == null or not is_instance_valid(_round_tabs_box):
		return
	if _cur_round_idx < 0 or _cur_round_idx >= _round_tab_btns.size():
		return
	var btn := _round_tab_btns[_cur_round_idx]
	if not is_instance_valid(btn):
		return
	var vw := int(_round_scroll.size.x)
	var cw := int(_round_tabs_box.size.x)
	if vw <= 0 or cw <= 0:
		return
	var max_h := maxi(0, cw - vw)
	var cur_h := clampi(_saved_round_scroll_h, 0, max_h)
	var bx0 := int(btn.position.x)
	var bx1 := int(btn.position.x + btn.size.x)
	var target_h := cur_h
	if center_even_if_visible or bx0 < cur_h or bx1 > cur_h + vw:
		target_h = clampi(bx0 + int(btn.size.x * 0.5) - int(vw * 0.5), 0, max_h)
	_round_scroll.scroll_horizontal = target_h
	_saved_round_scroll_h = target_h

func _switch_round(target_round: int, target_step: int = 0) -> void:
	if _rounds.is_empty():
		return
	var clamped_r := clampi(target_round, 0, _rounds.size() - 1)
	if _round_scroll != null and is_instance_valid(_round_scroll):
		_saved_round_scroll_h = int(_round_scroll.scroll_horizontal)
	_playing = false
	_destroy_step_picker()
	_round_states.clear()
	_round_states_idx = -1
	_replay_result_collapsed = false
	_last_summary_sig = ""
	_cur_round_idx = clamped_r
	var steps_arr: Array = _rounds[_cur_round_idx]["steps"]
	_cur_step_idx = clampi(target_step, 0, steps_arr.size())
	if _round_analyzers.size() != _rounds.size():
		_rebuild_round_analyzers()
	_analyzer = _round_analyzers[_cur_round_idx]
	_warmup_stage = 1
	_refresh_round_tab_styles()
	_sync_round_tab_scroll.call_deferred(false)
	_render_board()

func _current_bookmark_dedup_key() -> String:
	if _rounds.is_empty() or _cur_round_idx < 0 or _cur_round_idx >= _rounds.size():
		return ""
	if _viewing_bookmark_id != "":
		for bm in _bookmarks_meta:
			if str(bm.get("id", "")) == _viewing_bookmark_id and int(bm.get("step_idx", -1)) == _cur_step_idx:
				return str(bm.get("dedup_key", ""))
	var rs: Dictionary = _rounds[_cur_round_idx]["start"]
	var match_id = _current_data.get("timestamp", 0)
	if str(match_id) in ["0", "0.0", ""]:
		match_id = _current_path.get_file()
	return StatsManager.replay_bookmark_key(match_id, rs, _cur_step_idx)

func _refresh_bookmark_btn() -> void:
	if _bookmark_btn == null or not is_instance_valid(_bookmark_btn):
		return
	var dkey := _current_bookmark_dedup_key()
	var saved := not StatsManager.find_bookmark_by_dedup_key(dkey).is_empty() if dkey != "" else false
	_bookmark_btn.text = I18n.t("bm_saved_btn") if saved else I18n.t("bm_add_btn")
	_bookmark_btn.tooltip_text = I18n.t("bm_saved_tip") if saved else I18n.t("bm_add_tip")
	NeonStyle.apply_button_style(_bookmark_btn, NeonStyle.NEON_AMBER if saved else Color("#4ea8de"), 12)

func _on_bookmark_btn_pressed() -> void:
	if _rounds.is_empty() or _cur_round_idx < 0 or _cur_round_idx >= _rounds.size():
		return
	SfxManager.play("hover")
	_playing = false
	var dkey := _current_bookmark_dedup_key()
	var existing := StatsManager.find_bookmark_by_dedup_key(dkey)
	if not existing.is_empty():
		_open_bookmark_note_dialog(existing, func(): _refresh_bookmark_btn())
		return

	var st := _reconstruct_state(_cur_round_idx, _cur_step_idx)
	var pov := _player_seat()
	var rdata: Dictionary = _rounds[_cur_round_idx]
	var rs: Dictionary = rdata["start"]
	var analysis := _analyzer.analyze_step(_cur_step_idx, pov, true)
	var turns_arr: Array = st.get("turns_taken", [0, 0, 0, 0])
	var turn_num := 1
	if pov >= 0 and pov < turns_arr.size():
		turn_num = int(turns_arr[pov]) + 1
	var hprev: Array = (st["hands"][pov] as Array).duplicate() if pov < (st["hands"] as Array).size() else []
	var dtid := int(st.get("drawn_tile", -1)) if int(st.get("drawn_seat", -1)) == pov else -1
	var bm := {
		"dedup_key": dkey,
		"source": "replay",
		"note": "",
		"match_mode": str(_current_data.get("match_mode", rs.get("match_mode", "4p_east"))),
		"player_count": int(st.get("player_count", 4)),
		"local_seat": pov,
		"chars": _current_data.get("chars", []),
		"round_wind": int(st.get("round_wind", 0)),
		"round_index": int(st.get("round_index", 0)),
		"honba": int(st.get("honba", 0)),
		"round_idx": _cur_round_idx,
		"step_idx": _cur_step_idx,
		"turn_num": turn_num,
		"hand_preview": hprev,
		"drawn_tile": dtid,
		"dora_indicators": (st.get("dora_indicators", []) as Array).duplicate(),
		"ai_grade": str(analysis.get("grade", "")) if bool(analysis.get("valid", false)) else "",
		"ai_best": (analysis.get("best", {}) as Dictionary).duplicate(true) if bool(analysis.get("valid", false)) else {},
		"ai_actual": (analysis.get("actual", {}) as Dictionary).duplicate(true) if bool(analysis.get("valid", false)) else {},
		"ai_actual_prob": float(analysis.get("actual_prob", 0.0)),
		"ai_is_best": bool(analysis.get("is_best", false)),
		"round_data": rdata.duplicate(true),
	}
	StatsManager.save_bookmark(bm)
	_bookmarks_meta = StatsManager.list_bookmarks()
	SfxManager.play("clack")
	_refresh_bookmark_btn()

func _get_picker_style_pack(kind: String) -> Dictionary:
	if _picker_styles.has(kind):
		return _picker_styles[kind]
	var acc := Color("#283a5c")
	var font_col := NeonStyle.TEXT_MAIN
	if kind == "cur":
		acc = NeonStyle.NEON_AMBER
		font_col = NeonStyle.NEON_AMBER
	elif kind == "dec":
		acc = NeonStyle.NEON_CYAN
		font_col = NeonStyle.NEON_CYAN
	var normal := NeonStyle.panel(acc, Color(acc.r * 0.14 + 0.05, acc.g * 0.14 + 0.06, acc.b * 0.14 + 0.10, 0.96), 1 if kind == "normal" else 2, 3)
	var hover := NeonStyle.panel(acc.lightened(0.28), Color(acc.r * 0.28 + 0.07, acc.g * 0.28 + 0.08, acc.b * 0.28 + 0.12, 0.98), 2, 3)
	var pressed := NeonStyle.panel(Color.WHITE, Color(acc.r * 0.42, acc.g * 0.42, acc.b * 0.42, 1.0), 2, 3)
	for sb in [normal, hover, pressed]:
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.shadow_size = 0
	var pack := {"normal": normal, "hover": hover, "pressed": pressed, "font_col": font_col}
	_picker_styles[kind] = pack
	return pack

func _destroy_step_picker() -> void:
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay):
		_step_picker_overlay.queue_free()
	_step_picker_overlay = null
	_step_picker_scroll = null
	_step_picker_list_vb = null
	_step_picker_btns.clear()
	_step_picker_meta.clear()
	_picker_next_row = 0
	_picker_last_cur_step = -1
	_picker_built_round = -1

func _close_step_picker() -> void:
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay):
		_step_picker_overlay.visible = false

func _apply_picker_row_visual(step_i: int, is_cur: bool) -> void:
	if step_i < 0 or step_i >= _step_picker_btns.size() or step_i >= _step_picker_meta.size():
		return
	var btn: Button = _step_picker_btns[step_i]
	if not is_instance_valid(btn):
		return
	var meta: Dictionary = _step_picker_meta[step_i]
	var is_dec: bool = bool(meta["is_dec"])
	var kind := "cur" if is_cur else ("dec" if is_dec else "normal")
	var pack := _get_picker_style_pack(kind)
	btn.add_theme_stylebox_override("normal", pack["normal"])
	btn.add_theme_stylebox_override("hover", pack["hover"])
	btn.add_theme_stylebox_override("pressed", pack["pressed"])
	btn.add_theme_color_override("font_color", pack["font_col"])
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	var desc: String = str(meta["desc_reveal"]) if _reveal_all_hands else str(meta["desc_hidden"])
	var prefix := "[%s] " % I18n.t("replay_step_cur_tag") if is_cur else ("★ " if is_dec else "  ")
	btn.text = "%s%s   %s" % [prefix, str(meta["left"]), desc]

func _refresh_step_picker_privacy() -> void:
	if _step_picker_overlay == null or not is_instance_valid(_step_picker_overlay):
		return
	for i in range(_step_picker_btns.size()):
		if bool(_step_picker_meta[i].get("privacy_sensitive", false)):
			_apply_picker_row_visual(i, i == _picker_last_cur_step)

func _init_step_picker_shell() -> void:
	if _rounds.is_empty() or _cur_round_idx < 0 or _cur_round_idx >= _rounds.size():
		return
	if _step_picker_overlay != null and is_instance_valid(_step_picker_overlay) and _picker_built_round == _cur_round_idx:
		return
	_destroy_step_picker()
	_picker_built_round = _cur_round_idx

	var r: Dictionary = _rounds[_cur_round_idx]
	var rs: Dictionary = r["start"]
	var steps: Array = r["steps"]
	var aka: bool = bool(rs.get("aka_dora_enabled", true))
	var pcount: int = int(rs.get("player_count", 4))
	var pseat: int = _player_seat()

	var dstep_set: Dictionary = {}
	for sidx in _analyzer.get_decision_steps(pseat):
		dstep_set[int(sidx)] = true

	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.04, 0.09, 0.72)
	overlay.position = Vector2.ZERO
	overlay.size = Vector2(960, 540)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_close_step_picker()
	)
	add_child(overlay)
	_step_picker_overlay = overlay

	var win := PanelContainer.new()
	win.position = Vector2(240, 62)
	win.size = Vector2(480, 416)
	win.mouse_filter = Control.MOUSE_FILTER_STOP
	win.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0d1526", 0.99), 2, 10))
	overlay.add_child(win)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	win.add_child(vb)

	# Sub-window header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)

	var r_title := I18n.t("round_fmt", {"wind": I18n.t("wind_%d" % int(rs.get("round_wind", 0))), "num": int(rs.get("round_index", 0)) + 1})
	var ttl := Label.new()
	ttl.text = "%s  ·  %s" % [I18n.t("replay_jump_title"), r_title]
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(ttl, 14, NeonStyle.NEON_AMBER)
	hdr.add_child(ttl)

	var close_b := NeonStyle.make_button("", NeonStyle.NEON_CRIMSON, Vector2(26, 26), 12)
	close_b.size = Vector2(26, 26)
	close_b.tooltip_text = I18n.t("menu_close")
	close_b.pressed.connect(func():
		SfxManager.play("hover")
		_close_step_picker()
	)
	var x_center := CenterContainer.new()
	x_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	x_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	close_b.add_child(x_center)
	var x_ic := TextureRect.new()
	x_ic.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CRIMSON)
	x_ic.custom_minimum_size = Vector2(14, 14)
	x_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	x_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	x_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	x_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	x_center.add_child(x_ic)
	hdr.add_child(close_b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_step_picker_scroll = scroll

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 3)
	scroll.add_child(list_vb)
	_step_picker_list_vb = list_vb

	# Precompute lightweight metadata rows (buttons are created incrementally per frame)
	var start_lbl := I18n.t("replay_start").replace("|◀ ", "").replace("|◀", "").strip_edges()
	_step_picker_meta.append({
		"left": I18n.t("replay_turn_step_fmt", {"t": 0, "s": 0}),
		"desc_hidden": start_lbl,
		"desc_reveal": start_lbl,
		"is_dec": false,
		"privacy_sensitive": false,
	})

	var turns_taken: Array[int] = [0, 0, 0, 0]
	var cur_turn := 1
	for idx in range(1, steps.size() + 1):
		var ev: Dictionary = steps[idx - 1]
		var etype := str(ev.get("event", ""))
		if etype == "draw" and ev.has("tenpai"):
			etype = "round_draw"
		var s := clampi(int(ev.get("seat", 0)), 0, maxi(0, pcount - 1))
		if etype in ["draw", "discard", "chi", "pon", "daiminkan", "kan", "kita"]:
			cur_turn = maxi(cur_turn, turns_taken[s] + 1)

		var desc_hidden := ""
		var desc_reveal := ""
		var priv := false
		match etype:
			"draw":
				var tid := int(ev.get("tile", -1))
				var full_t := "%s %s %s" % [_seat_name(s), I18n.t("replay_ev_draw"), MahjongTile.code_of(tid, aka)] if tid >= 0 else "%s %s" % [_seat_name(s), I18n.t("replay_ev_draw")]
				desc_reveal = full_t
				if s == pseat:
					desc_hidden = full_t
				else:
					desc_hidden = "%s %s" % [_seat_name(s), I18n.t("replay_ev_draw")]
					priv = true
			"discard":
				var tid := int(ev.get("tile", -1))
				var ri := bool(ev.get("riichi", false))
				desc_hidden = "%s %s %s%s" % [
					_seat_name(s),
					I18n.t("replay_ev_discard"),
					MahjongTile.code_of(tid, aka) if tid >= 0 else "",
					(" [%s]" % I18n.t("act_riichi")) if ri else "",
				]
				desc_reveal = desc_hidden
			"chi", "pon", "daiminkan":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_" + ("kan" if etype == "daiminkan" else etype))]
				desc_reveal = desc_hidden
			"kan":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kan")]
				desc_reveal = desc_hidden
			"kita":
				desc_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kita")]
				desc_reveal = desc_hidden
			"tsumo":
				desc_hidden = "%s · %s" % [_seat_name(s), I18n.t("res_tsumo")]
				desc_reveal = desc_hidden
			"ron":
				desc_hidden = I18n.t("res_ron")
				desc_reveal = desc_hidden
			"round_draw":
				desc_hidden = I18n.t("res_draw")
				desc_reveal = desc_hidden
			"abort":
				desc_hidden = I18n.t(str(ev.get("reason", "res_draw")))
				desc_reveal = desc_hidden
			_:
				desc_hidden = etype
				desc_reveal = etype

		_step_picker_meta.append({
			"left": I18n.t("replay_turn_step_fmt", {"t": cur_turn, "s": idx}),
			"desc_hidden": desc_hidden,
			"desc_reveal": desc_reveal,
			"is_dec": dstep_set.has(idx),
			"privacy_sensitive": priv,
		})
		if etype == "discard":
			turns_taken[s] += 1

	_picker_next_row = 0
	_picker_last_cur_step = _cur_step_idx

func _pump_step_picker_rows(budget: int) -> bool:
	if _step_picker_list_vb == null or not is_instance_valid(_step_picker_list_vb):
		return true
	var total := _step_picker_meta.size()
	var end_i := mini(total, _picker_next_row + budget)
	var fs := NeonStyle.snap_font_size(12)
	for step_i in range(_picker_next_row, end_i):
		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 26)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.clip_text = true
		row_btn.focus_mode = Control.FOCUS_NONE
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_btn.add_theme_font_size_override("font_size", fs)
		var cap_step := step_i
		row_btn.pressed.connect(func():
			SfxManager.play("hover")
			_cur_step_idx = cap_step
			_close_step_picker()
			_render_board()
		)
		_step_picker_btns.append(row_btn)
		_apply_picker_row_visual(step_i, step_i == _picker_last_cur_step)
		_step_picker_list_vb.add_child(row_btn)
	_picker_next_row = end_i
	return _picker_next_row >= total

func _ensure_step_picker_built() -> void:
	_init_step_picker_shell()
	if _picker_next_row < _step_picker_meta.size():
		_pump_step_picker_rows(_step_picker_meta.size())
	if _warmup_stage > 0 and _warmup_stage < 4:
		_warmup_stage = 4

func _open_step_picker() -> void:
	if _rounds.is_empty():
		return
	SfxManager.play("hover")
	_playing = false
	_update_playback_labels()
	_ensure_step_picker_built()
	if _step_picker_overlay == null or not is_instance_valid(_step_picker_overlay):
		return
	if _picker_last_cur_step != _cur_step_idx:
		var old_s := _picker_last_cur_step
		_picker_last_cur_step = _cur_step_idx
		_apply_picker_row_visual(old_s, false)
		_apply_picker_row_visual(_cur_step_idx, true)
	_step_picker_overlay.visible = true
	var target_y := maxi(0, _cur_step_idx * 29 - 140)
	if _step_picker_scroll != null and is_instance_valid(_step_picker_scroll):
		_step_picker_scroll.scroll_vertical = target_y
		_step_picker_scroll.set_deferred("scroll_vertical", target_y)

func _toggle_play() -> void:
	if _rounds.is_empty():
		return
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	if max_s == 0:
		return
	if not _playing and _cur_step_idx >= max_s:
		_cur_step_idx = 0
		_render_board()
	_playing = not _playing
	_play_accum = 0.42 if _playing else 0.0
	_update_playback_labels()

func _step_delta(delta: int) -> void:
	_playing = false
	var max_s: int = _rounds[_cur_round_idx]["steps"].size()
	_cur_step_idx = clampi(_cur_step_idx + delta, 0, max_s)
	_render_board()

func _update_playback_labels() -> void:
	if _play_icon_tr != null and is_instance_valid(_play_icon_tr) and _play_lbl != null and is_instance_valid(_play_lbl):
		if _playing:
			_play_icon_tr.texture = NeonStyle.get_pause_icon()
			_play_lbl.text = I18n.t("replay_pause").replace("⏸ ", "").replace("⏸", "").strip_edges()
		else:
			_play_icon_tr.texture = NeonStyle.get_play_icon()
			_play_lbl.text = I18n.t("replay_play").replace("▶ ", "").replace("▶", "").strip_edges()
	if _step_btn != null and is_instance_valid(_step_btn) and not _rounds.is_empty():
		_step_btn.text = I18n.t("replay_step_fmt", {"cur": _cur_step_idx, "total": _rounds[_cur_round_idx]["steps"].size()})

func _compute_live_ranks(scores: Array, pcount: int) -> Array[int]:
	var rank_order: Array[int] = []
	for s in range(pcount):
		rank_order.append(s)
	rank_order.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(scores[a])
		var sb := int(scores[b])
		if sa != sb:
			return sa > sb
		return a < b
	)
	var ranks: Array[int] = [1, 2, 3, 4]
	for ri_idx in range(rank_order.size()):
		ranks[rank_order[ri_idx]] = ri_idx + 1
	return ranks

static func _to_int_array(raw_arr: Array) -> Array[int]:
	var out: Array[int] = []
	for v in raw_arr:
		out.append(int(v))
	return out

static func _array_has_int(arr: Array, target: int) -> bool:
	for v in arr:
		if int(v) == target:
			return true
	return false

func _precache_round_states(round_idx: int) -> void:
	_round_states.clear()
	_round_states_idx = round_idx
	if round_idx < 0 or round_idx >= _rounds.size():
		return

	var r: Dictionary = _rounds[round_idx]
	var rs: Dictionary = r["start"]
	var pcount: int = int(rs.get("player_count", 4))
	var aka: bool = bool(rs.get("aka_dora_enabled", true))
	var kuitan: bool = bool(rs.get("kuitan_allowed", true))
	var rwind: int = int(rs.get("round_wind", 0))
	var rindex: int = int(rs.get("round_index", 0))
	var dealer: int = int(rs.get("dealer", 0))
	var honba: int = int(rs.get("honba", 0))
	var pseat: int = _player_seat()

	var scores: Array[int] = _to_int_array(rs.get("scores", [25000, 25000, 25000, 25000]))
	var ranks: Array[int] = _compute_live_ranks(scores, pcount)
	var hands: Array = []
	var raw_hands: Array = rs.get("hands", [])
	for s in range(pcount):
		var sh0: Array[int] = _to_int_array(raw_hands[s]) if s < raw_hands.size() else ([] as Array[int])
		hands.append(sh0)
	var melds: Array = [[], [], [], []]
	var discards: Array = [[], [], [], []]
	var kitas: Array = [[], [], [], []]
	var is_riichi: Array[bool] = [false, false, false, false]
	var turns_taken: Array[int] = [0, 0, 0, 0]
	var dora_inds: Array[int] = _to_int_array(rs.get("dora_indicators", []))
	var wall_rem: int = int(rs.get("wall_remaining", 55 if pcount == 3 else 70))
	var wall_tiles: Array[int] = _to_int_array(rs.get("wall", []))
	var dead_wall_tiles: Array[int] = _to_int_array(rs.get("dead_wall", []))
	var has_full_wall: bool = not wall_tiles.is_empty()
	var steps: Array = r["steps"]
	if not has_full_wall:
		for back_i in range(steps.size() - 1, -1, -1):
			var bev: Dictionary = steps[back_i]
			if str(bev.get("event", "")) == "draw" and not bev.has("tenpai") and not bool(bev.get("rinshan", false)):
				var btid := int(bev.get("tile", -1))
				if btid >= 0:
					wall_tiles.append(btid)
	var rsticks: int = int(rs.get("riichi_sticks", 0))
	var drawn_seat := -1
	var drawn_tile := -1
	var turn_seat := -1
	var last_discard_seat := -1
	var last_discard_idx := -1
	var last_discard_tile_id := -1
	var last_ev_seat := -1
	var last_ev_type := ""
	var temp_furiten: Array[bool] = [false, false, false, false]
	var riichi_furiten: Array[bool] = [false, false, false, false]
	var last_ev_hidden := ""
	var last_ev_reveal := ""
	var round_res: Dictionary = {}

	var st0 := {
		"player_count": pcount,
		"aka": aka,
		"kuitan": kuitan,
		"round_wind": rwind,
		"round_index": rindex,
		"dealer": dealer,
		"honba": honba,
		"riichi_sticks": rsticks,
		"wall_remaining": wall_rem,
		"wall": wall_tiles.duplicate(),
		"dead_wall": dead_wall_tiles.duplicate(),
		"has_full_wall": has_full_wall,
		"dora_indicators": dora_inds,
		"scores": scores,
		"ranks": ranks,
		"turns_taken": turns_taken.duplicate(),
		"hands": hands.duplicate(),
		"melds": melds.duplicate(),
		"discards": discards.duplicate(),
		"kitas": kitas.duplicate(),
		"is_riichi": is_riichi.duplicate(),
		"temp_furiten": temp_furiten.duplicate(),
		"riichi_furiten": riichi_furiten.duplicate(),
		"turn_seat": turn_seat,
		"drawn_seat": drawn_seat,
		"drawn_tile": drawn_tile,
		"last_discard_seat": last_discard_seat,
		"last_discard_idx": last_discard_idx,
		"last_discard_tile_id": last_discard_tile_id,
		"last_ev_seat": last_ev_seat,
		"last_ev_type": last_ev_type,
		"last_ev_hidden": last_ev_hidden,
		"last_ev_reveal": last_ev_reveal,
		"last_ev_text": last_ev_hidden,
		"round_result": round_res,
	}
	_round_states.append(st0)

	for idx in range(steps.size()):
		var ev: Dictionary = steps[idx]
		var etype := str(ev.get("event", ""))
		if etype == "draw" and ev.has("tenpai"):
			etype = "round_draw"
		match etype:
			"draw":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				if tid >= 0:
					var sh: Array[int] = (hands[s] as Array[int]).duplicate()
					sh.append(tid)
					hands[s] = sh
				if not bool(ev.get("rinshan", false)) and not wall_tiles.is_empty():
					if wall_tiles[-1] == tid:
						wall_tiles.pop_back()
					else:
						var wi_found := -1
						for wi in range(wall_tiles.size() - 1, -1, -1):
							if wall_tiles[wi] == tid:
								wi_found = wi
								break
						if wi_found >= 0:
							wall_tiles.remove_at(wi_found)
						else:
							wall_tiles.pop_back()
				turn_seat = s
				drawn_seat = s
				drawn_tile = tid
				temp_furiten[s] = false
				last_ev_seat = s
				last_ev_type = "draw"
				if ev.has("wall_remaining"):
					wall_rem = int(ev["wall_remaining"])
				else:
					wall_rem = maxi(0, wall_rem - 1)
				var full_t := "%s %s" % [_seat_name(s), MahjongTile.code_of(tid, aka)] if tid >= 0 else _seat_name(s)
				last_ev_reveal = full_t
				last_ev_hidden = full_t if s == pseat else _seat_name(s)
			"discard":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				var was_tsumogiri := bool(ev.get("tsumogiri", tid == drawn_tile))
				var sh: Array[int] = (hands[s] as Array[int]).duplicate()
				sh.erase(tid)
				MahjongTile.sort_ids(sh)
				hands[s] = sh
				var ri := bool(ev.get("riichi", false))
				var sd: Array = discards[s].duplicate()
				sd.append({
					"tile_id": tid,
					"is_riichi_tile": ri,
					"is_tsumogiri": was_tsumogiri,
					"called": false,
				})
				discards[s] = sd
				turns_taken[s] += 1
				temp_furiten[s] = false
				last_discard_seat = s
				last_discard_idx = sd.size() - 1
				last_discard_tile_id = tid
				last_ev_seat = s
				last_ev_type = "riichi" if ri else "discard"
				if ri:
					is_riichi[s] = true
				if ev.has("scores"):
					scores = _to_int_array(ev["scores"])
					ranks = _compute_live_ranks(scores, pcount)
				if ev.has("riichi_sticks"):
					rsticks = int(ev["riichi_sticks"])
				turn_seat = -1
				drawn_seat = -1
				drawn_tile = -1
				if pseat != s and pseat >= 0 and pseat < pcount and not temp_furiten[pseat] and not riichi_furiten[pseat]:
					var pov_h: Array[int] = []
					for htid in hands[pseat]:
						pov_h.append(int(htid))
					var in_disc := false
					for pd in discards[pseat]:
						if (int(pd["tile_id"]) >> 2) == (tid >> 2):
							in_disc = true
							break
					if not in_disc and pov_h.size() == 13 - 3 * (melds[pseat] as Array).size():
						var pov_waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(pov_h), (melds[pseat] as Array).size())
						if (tid >> 2) in pov_waits:
							var test_h := pov_h.duplicate()
							test_h.append(tid)
							var pov_ev := HandEval.evaluate(test_h, melds[pseat], tid, {
								"is_tsumo": false,
								"seat_wind": (pseat - dealer + pcount) % pcount,
								"round_wind": rwind,
								"is_riichi": is_riichi[pseat],
								"is_double_riichi": false,
								"is_ippatsu": false,
								"is_haitei": false,
								"is_houtei": (wall_rem == 0),
								"is_rinshan": false,
								"is_chankan": false,
								"is_tenhou": false,
								"is_chiihou": false,
								"dora_indicators": dora_inds,
								"ura_dora_indicators": [],
								"kuitan_allowed": kuitan,
								"aka_dora_enabled": aka,
								"is_sanma": (pcount == 3),
								"kita_tiles": kitas[pseat],
							})
							if bool(pov_ev.get("valid", false)):
								var won_next := false
								if idx + 1 < steps.size():
									var nev: Dictionary = steps[idx + 1]
									if str(nev.get("event", "")) == "ron":
										var ws: Array = nev.get("winners", [])
										won_next = _array_has_int(ws, pseat) or (int(nev.get("seat", -1)) == pseat)
								if not won_next:
									temp_furiten[pseat] = true
									if is_riichi[pseat]:
										riichi_furiten[pseat] = true
				last_ev_hidden = "%s -> %s%s" % [_seat_name(s), MahjongTile.code_of(tid, aka), (" [%s]" % I18n.t("act_riichi")) if ri else ""]
				last_ev_reveal = last_ev_hidden
			"chi", "pon", "daiminkan":
				var s := int(ev.get("seat", 0))
				var fs := int(ev.get("from", 0))
				var ctid := int(ev.get("called_tile", -1))
				var mtiles: Array[int] = _to_int_array(ev.get("tiles", []))
				var sh: Array[int] = (hands[s] as Array[int]).duplicate()
				for t in mtiles:
					if t != ctid:
						sh.erase(t)
				MahjongTile.sort_ids(sh)
				hands[s] = sh
				if not discards[fs].is_empty():
					var fd: Array = discards[fs].duplicate()
					var last_d: Dictionary = fd[-1].duplicate()
					last_d["called"] = true
					fd[-1] = last_d
					discards[fs] = fd
				var sm: Array = melds[s].duplicate()
				sm.append({"type": etype, "tiles": mtiles, "from": fs, "called_tile": ctid})
				melds[s] = sm
				turn_seat = -1 if etype == "daiminkan" else s
				drawn_seat = -1
				drawn_tile = -1
				last_discard_seat = -1
				last_discard_idx = -1
				last_discard_tile_id = -1
				last_ev_seat = s
				last_ev_type = "kan" if etype == "daiminkan" else etype
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_" + ("kan" if etype == "daiminkan" else etype))]
				last_ev_reveal = last_ev_hidden
			"kan":
				var s := int(ev.get("seat", 0))
				var kkind := str(ev.get("kan_kind", ""))
				var ktiles: Array[int] = _to_int_array(ev.get("tiles", []))
				if ev.has("dora_indicators"):
					dora_inds = _to_int_array(ev["dora_indicators"])
				if kkind == "ankan":
					var sh: Array[int] = (hands[s] as Array[int]).duplicate()
					for t in ktiles:
						sh.erase(t)
					MahjongTile.sort_ids(sh)
					hands[s] = sh
					var sm: Array = melds[s].duplicate()
					sm.append({"type": "ankan", "tiles": ktiles, "from": s, "called_tile": -1})
					melds[s] = sm
				elif kkind == "shouminkan" and not ktiles.is_empty():
					var kt := ktiles[-1]
					var sh: Array[int] = (hands[s] as Array[int]).duplicate()
					sh.erase(kt)
					MahjongTile.sort_ids(sh)
					hands[s] = sh
					var sm: Array = melds[s].duplicate()
					for mi in range(sm.size()):
						if sm[mi]["type"] == "pon" and MahjongTile.type_of(int(sm[mi]["tiles"][0])) == (kt >> 2):
							var nm: Dictionary = sm[mi].duplicate()
							nm["type"] = "shouminkan"
							var nt: Array = nm["tiles"].duplicate()
							nt.append(kt)
							nm["tiles"] = nt
							sm[mi] = nm
							break
					melds[s] = sm
				last_ev_seat = s
				last_ev_type = "kan"
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kan")]
				last_ev_reveal = last_ev_hidden
			"kita":
				var s := int(ev.get("seat", 0))
				var tid := int(ev.get("tile", -1))
				var sh: Array[int] = (hands[s] as Array[int]).duplicate()
				sh.erase(tid)
				MahjongTile.sort_ids(sh)
				hands[s] = sh
				var sk: Array[int] = _to_int_array(kitas[s])
				sk.append(tid)
				kitas[s] = sk
				last_ev_seat = s
				last_ev_type = "kita"
				last_ev_hidden = "%s [%s]" % [_seat_name(s), I18n.t("act_kita")]
				last_ev_reveal = last_ev_hidden
			"tsumo", "ron", "round_draw", "abort":
				if ev.has("scores"):
					scores = _to_int_array(ev["scores"])
					ranks = _compute_live_ranks(scores, pcount)
				round_res = ev.get("result", {})
				turn_seat = -1
				last_discard_seat = -1
				last_discard_idx = -1
				last_discard_tile_id = -1
				last_ev_seat = int(ev.get("seat", -1))
				last_ev_type = etype
				if etype == "tsumo" or etype == "ron":
					rsticks = 0
				if etype == "tsumo":
					last_ev_hidden = "%s · %s" % [_seat_name(int(ev.get("seat", 0))), I18n.t("res_tsumo")]
				elif etype == "ron":
					last_ev_hidden = I18n.t("res_ron")
				elif etype == "round_draw":
					last_ev_hidden = I18n.t("res_draw")
				else:
					last_ev_hidden = I18n.t(str(ev.get("reason", "res_draw")))
				last_ev_reveal = last_ev_hidden
		_round_states.append({
			"player_count": pcount,
			"aka": aka,
			"kuitan": kuitan,
			"round_wind": rwind,
			"round_index": rindex,
			"dealer": dealer,
			"honba": honba,
			"riichi_sticks": rsticks,
			"wall_remaining": wall_rem,
			"wall": wall_tiles.duplicate(),
			"dead_wall": dead_wall_tiles.duplicate(),
			"has_full_wall": has_full_wall,
			"dora_indicators": dora_inds,
			"scores": scores,
			"ranks": ranks,
			"turns_taken": turns_taken.duplicate(),
			"hands": hands.duplicate(),
			"melds": melds.duplicate(),
			"discards": discards.duplicate(),
			"kitas": kitas.duplicate(),
			"is_riichi": is_riichi.duplicate(),
			"temp_furiten": temp_furiten.duplicate(),
			"riichi_furiten": riichi_furiten.duplicate(),
			"turn_seat": turn_seat,
			"drawn_seat": drawn_seat,
			"drawn_tile": drawn_tile,
			"last_discard_seat": last_discard_seat,
			"last_discard_idx": last_discard_idx,
			"last_discard_tile_id": last_discard_tile_id,
			"last_ev_seat": last_ev_seat,
			"last_ev_type": last_ev_type,
			"last_ev_hidden": last_ev_hidden,
			"last_ev_reveal": last_ev_reveal,
			"last_ev_text": last_ev_hidden,
			"round_result": round_res,
		})

func _build_step0_state(round_idx: int) -> Dictionary:
	var r: Dictionary = _rounds[round_idx]
	var rs: Dictionary = r["start"]
	var pcount: int = int(rs.get("player_count", 4))
	var wall0: Array[int] = _to_int_array(rs.get("wall", []))
	var dw0: Array[int] = _to_int_array(rs.get("dead_wall", []))
	var has_fw := not wall0.is_empty()
	if not has_fw:
		var steps0: Array = r["steps"]
		for bi in range(steps0.size() - 1, -1, -1):
			var bev0: Dictionary = steps0[bi]
			if str(bev0.get("event", "")) == "draw" and not bev0.has("tenpai") and not bool(bev0.get("rinshan", false)):
				var btid0 := int(bev0.get("tile", -1))
				if btid0 >= 0:
					wall0.append(btid0)
	var scores: Array[int] = _to_int_array(rs.get("scores", [25000, 25000, 25000, 25000]))
	var hands: Array = []
	var raw_hands: Array = rs.get("hands", [])
	for s in range(pcount):
		hands.append(_to_int_array(raw_hands[s]) if s < raw_hands.size() else ([] as Array[int]))
	return {
		"player_count": pcount,
		"aka": bool(rs.get("aka_dora_enabled", true)),
		"kuitan": bool(rs.get("kuitan_allowed", true)),
		"round_wind": int(rs.get("round_wind", 0)),
		"round_index": int(rs.get("round_index", 0)),
		"dealer": int(rs.get("dealer", 0)),
		"honba": int(rs.get("honba", 0)),
		"riichi_sticks": int(rs.get("riichi_sticks", 0)),
		"wall_remaining": int(rs.get("wall_remaining", 55 if pcount == 3 else 70)),
		"wall": wall0,
		"dead_wall": dw0,
		"has_full_wall": has_fw,
		"dora_indicators": _to_int_array(rs.get("dora_indicators", [])),
		"scores": scores,
		"ranks": _compute_live_ranks(scores, pcount),
		"turns_taken": [0, 0, 0, 0],
		"hands": hands,
		"melds": [[], [], [], []],
		"discards": [[], [], [], []],
		"kitas": [[], [], [], []],
		"is_riichi": [false, false, false, false],
		"temp_furiten": [false, false, false, false],
		"riichi_furiten": [false, false, false, false],
		"turn_seat": -1,
		"drawn_seat": -1,
		"drawn_tile": -1,
		"last_discard_seat": -1,
		"last_discard_idx": -1,
		"last_discard_tile_id": -1,
		"last_ev_seat": -1,
		"last_ev_type": "",
		"last_ev_hidden": "",
		"last_ev_reveal": "",
		"last_ev_text": "",
		"round_result": {},
	}

func _reconstruct_state(round_idx: int, step_idx: int) -> Dictionary:
	if _round_states_idx != round_idx or _round_states.is_empty():
		if step_idx == 0:
			return _build_step0_state(round_idx)
		_precache_round_states(round_idx)
	var clamped := clampi(step_idx, 0, maxi(0, _round_states.size() - 1))
	var st: Dictionary = _round_states[clamped]
	st["last_ev_text"] = st["last_ev_reveal"] if _reveal_all_hands else st["last_ev_hidden"]
	return st

func _seat_name(seat: int) -> String:
	var chars: Array = _current_data.get("chars", [])
	if seat >= 0 and seat < chars.size() and typeof(chars[seat]) == TYPE_DICTIONARY:
		var names_d: Dictionary = chars[seat].get("names", {})
		return str(names_d.get(I18n.current_locale, names_d.get("zh_CN", "P%d" % (seat + 1))))
	return "%s%d" % [I18n.t("ai_tag"), seat + 1]

func _tile_icon(tid: int, aka: bool, sz: Vector2, dim: bool = false, hl: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex(tid, aka)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hl:
		tr.modulate = Color(1.22, 1.22, 0.85, 1.0)
	elif dim:
		tr.modulate = Color(0.55, 0.55, 0.62, 0.85)
	return tr

func _tile_back_icon(sz: Vector2, hl: bool = false) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex_by_code("back")
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hl:
		tr.modulate = Color(1.18, 1.18, 0.90, 1.0)
	return tr

func _make_meld_strip(m: Dictionary, seat: int, pcount: int, aka: bool, sz: Vector2 = Vector2(14, 20), _register_hl: bool = false) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 1)
	var mtype := str(m.get("type", ""))
	var mtiles: Array = m.get("tiles", [])
	var ctid := int(m.get("called_tile", -1))
	var fseat := int(m.get("from", m.get("from_seat", seat)))

	if mtype == "ankan" and mtiles.size() == 4:
		var b0 := _tile_back_icon(sz)
		b0.tooltip_text = I18n.t("act_kan")
		b0.mouse_filter = Control.MOUSE_FILTER_PASS
		hb.add_child(b0)
		for idx in [1, 2]:
			var mti := int(mtiles[idx])
			var ic := _tile_icon(mti, aka, sz)
			ic.tooltip_text = I18n.t("act_kan")
			ic.mouse_filter = Control.MOUSE_FILTER_PASS
			hb.add_child(ic)
		var b3 := _tile_back_icon(sz)
		b3.tooltip_text = I18n.t("act_kan")
		b3.mouse_filter = Control.MOUSE_FILTER_PASS
		hb.add_child(b3)
		return hb

	if fseat >= 0 and fseat != seat and pcount >= 3:
		var rel := (fseat - seat + pcount) % pcount
		var arrow := ""
		if pcount == 4:
			arrow = "→" if rel == 1 else ("↑" if rel == 2 else "←")
		else:
			arrow = "→" if rel == 1 else "←"
		var al := Label.new()
		al.text = arrow
		al.tooltip_text = _seat_name(fseat)
		al.mouse_filter = Control.MOUSE_FILTER_PASS
		NeonStyle.apply_label(al, 10, NeonStyle.TEXT_DIM)
		hb.add_child(al)

	for mt in mtiles:
		var mti := int(mt)
		var ic := _tile_icon(mti, aka, sz)
		if mti == ctid:
			var wrap := Control.new()
			wrap.custom_minimum_size = sz + Vector2(0, 2)
			ic.position = Vector2.ZERO
			ic.size = sz
			wrap.add_child(ic)
			var bar := ColorRect.new()
			bar.color = NeonStyle.NEON_AMBER
			bar.position = Vector2(0, sz.y)
			bar.size = Vector2(sz.x, 2)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(bar)
			hb.add_child(wrap)
		else:
			hb.add_child(ic)
	return hb

func _is_seat_revealed_at_end(st: Dictionary, seat: int) -> bool:
	var rr: Dictionary = st.get("round_result", {})
	if rr.is_empty():
		return false
	for w in rr.get("winners", []):
		if int(w.get("seat", -1)) == seat:
			return true
	for rh in rr.get("revealed_hands", []):
		if int(rh.get("seat", -1)) == seat:
			return true
	return false

func _build_ai_panel(parent: Control) -> void:
	_ai_panel = PanelContainer.new()
	_ai_panel.custom_minimum_size = Vector2(232, 0)
	_ai_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ai_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#11172a", 0.98), 2, 7))
	parent.add_child(_ai_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_ai_panel.add_child(vb)

	var ttl := Label.new()
	ttl.text = I18n.t("replay_ai_title")
	NeonStyle.apply_label(ttl, 12, NeonStyle.NEON_MAGENTA)
	vb.add_child(ttl)

	# Global & Round match-rate / blunder-rate summary block
	var stats_vb := VBoxContainer.new()
	stats_vb.add_theme_constant_override("separation", 1)
	vb.add_child(stats_vb)

	_ai_global_rate_lbl = Label.new()
	NeonStyle.apply_label(_ai_global_rate_lbl, 12, NeonStyle.TEXT_DIM)
	stats_vb.add_child(_ai_global_rate_lbl)

	_ai_global_blunder_lbl = Label.new()
	NeonStyle.apply_label(_ai_global_blunder_lbl, 12, NeonStyle.NEON_AMBER)
	stats_vb.add_child(_ai_global_blunder_lbl)

	_ai_rate_lbl = Label.new()
	NeonStyle.apply_label(_ai_rate_lbl, 12, NeonStyle.NEON_AMBER)
	stats_vb.add_child(_ai_rate_lbl)

	_ai_blunder_lbl = Label.new()
	NeonStyle.apply_label(_ai_blunder_lbl, 12, NeonStyle.NEON_AMBER)
	stats_vb.add_child(_ai_blunder_lbl)

	# Quick Jump Controls (Decision Turns & Mistakes)
	var nav_vb := VBoxContainer.new()
	nav_vb.add_theme_constant_override("separation", 4)
	vb.add_child(nav_vb)

	var jmp_hb := HBoxContainer.new()
	jmp_hb.add_theme_constant_override("separation", 6)
	nav_vb.add_child(jmp_hb)

	var prev_dec := NeonStyle.make_button(I18n.t("replay_ai_prev_dec"), NeonStyle.NEON_CYAN, Vector2(0, 24), 12)
	prev_dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prev_dec.pressed.connect(func(): _jump_decision(-1))
	jmp_hb.add_child(prev_dec)

	var next_dec := NeonStyle.make_button(I18n.t("replay_ai_next_dec"), NeonStyle.NEON_CYAN, Vector2(0, 24), 12)
	next_dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_dec.pressed.connect(func(): _jump_decision(1))
	jmp_hb.add_child(next_dec)

	var err_hb := HBoxContainer.new()
	err_hb.add_theme_constant_override("separation", 6)
	nav_vb.add_child(err_hb)

	_ai_prev_err_btn = NeonStyle.make_button(I18n.t("replay_ai_prev_err"), NeonStyle.NEON_AMBER, Vector2(0, 24), 12)
	_ai_prev_err_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_prev_err_btn.pressed.connect(func(): _jump_mistake(-1))
	err_hb.add_child(_ai_prev_err_btn)

	_ai_next_err_btn = NeonStyle.make_button(I18n.t("replay_ai_next_err"), NeonStyle.NEON_AMBER, Vector2(0, 24), 12)
	_ai_next_err_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_next_err_btn.pressed.connect(func(): _jump_mistake(1))
	err_hb.add_child(_ai_next_err_btn)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0, 1)
	div.color = Color("#283654")
	vb.add_child(div)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_ai_body_box = VBoxContainer.new()
	_ai_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ai_body_box.add_theme_constant_override("separation", 4)
	scroll.add_child(_ai_body_box)

static func _match_rate_color(pct: int) -> Color:
	return NeonStyle.NEON_GREEN if pct >= 70 else (NeonStyle.NEON_AMBER if pct >= 45 else NeonStyle.NEON_CRIMSON)

static func _blunder_rate_color(pct: int) -> Color:
	return NeonStyle.NEON_GREEN if pct <= 10 else (NeonStyle.NEON_AMBER if pct <= 25 else NeonStyle.NEON_CRIMSON)

func _refresh_ai_summary_header() -> void:
	if _ai_rate_lbl == null or not is_instance_valid(_ai_rate_lbl):
		return
	if _warmup_stage > 0 and _warmup_stage < 3:
		_last_summary_sig = ""
		_ai_prev_err_btn.disabled = false
		_ai_next_err_btn.disabled = false
		_ai_prev_err_btn.text = I18n.t("replay_ai_prev_err")
		_ai_next_err_btn.text = I18n.t("replay_ai_next_err")
		_ai_global_rate_lbl.text = I18n.t("replay_ai_global_scanning", {"cur": 0, "total": "?"})
		_ai_global_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_global_blunder_lbl.visible = false
		_ai_rate_lbl.text = I18n.t("replay_ai_scanning", {"cur": 0, "total": "?"})
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_blunder_lbl.visible = false
		return

	var pseat := _player_seat()
	var s := _analyzer.get_round_summary(pseat)
	var gs := ReplayAnalyzer.aggregate_summaries(_round_analyzers, pseat)
	var sig := "%s:%d:%d:%d:%d|%s:%s:%d:%d:%d:%d:%d" % [
		str(s["done"]), int(s["scanned"]), int(s["decisions"]), int(s["optimal"]), int(s["blunders"]),
		str(gs["done"]), str(gs["prepared"]), int(gs["scanned"]), int(gs["total_candidates"]),
		int(gs["decisions"]), int(gs["optimal"]), int(gs["blunders"]),
	]
	sig += ":%d:%d:%d" % [_cur_round_idx, _shown_decision_step, int(gs["inaccuracies"])]
	if sig == _last_summary_sig:
		return
	_last_summary_sig = sig

	if not bool(gs["done"]):
		var total_str: Variant = int(gs["total_candidates"]) if bool(gs["prepared"]) else "?"
		_ai_global_rate_lbl.text = I18n.t("replay_ai_global_scanning", {"cur": int(gs["scanned"]), "total": total_str})
		_ai_global_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_global_blunder_lbl.visible = false
	elif int(gs["decisions"]) <= 0:
		_ai_global_rate_lbl.text = I18n.t("replay_ai_global_no_decisions")
		_ai_global_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_global_blunder_lbl.visible = false
	else:
		var g_pct := int(roundf(float(gs["match_rate"]) * 100.0))
		var g_bpct := int(roundf(float(gs["blunder_rate"]) * 100.0))
		_ai_global_rate_lbl.text = I18n.t("replay_ai_global_rate_fmt", {"rate": g_pct, "opt": int(gs["optimal"]), "total": int(gs["decisions"])})
		_ai_global_rate_lbl.add_theme_color_override("font_color", _match_rate_color(g_pct))
		_ai_global_blunder_lbl.visible = true
		_ai_global_blunder_lbl.text = I18n.t("replay_ai_global_blunder_fmt", {"rate": g_bpct, "bad": int(gs["blunders"]), "total": int(gs["decisions"])})
		_ai_global_blunder_lbl.add_theme_color_override("font_color", _blunder_rate_color(g_bpct))

	if not bool(s["done"]):
		_ai_rate_lbl.text = I18n.t("replay_ai_scanning", {"cur": int(s["scanned"]), "total": int(s["total_candidates"])})
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_blunder_lbl.visible = false
	elif int(s["decisions"]) <= 0:
		_ai_rate_lbl.text = I18n.t("replay_ai_no_decisions")
		_ai_rate_lbl.add_theme_color_override("font_color", NeonStyle.TEXT_DIM)
		_ai_blunder_lbl.visible = false
	else:
		var pct := int(roundf(float(s["match_rate"]) * 100.0))
		var bpct := int(roundf(float(s["blunder_rate"]) * 100.0))
		_ai_rate_lbl.text = I18n.t("replay_ai_round_rate_fmt", {"rate": pct, "opt": int(s["optimal"]), "total": int(s["decisions"])})
		_ai_rate_lbl.add_theme_color_override("font_color", _match_rate_color(pct))
		_ai_blunder_lbl.visible = true
		_ai_blunder_lbl.text = I18n.t("replay_ai_round_blunder_fmt", {"rate": bpct, "bad": int(s["blunders"]), "total": int(s["decisions"])})
		_ai_blunder_lbl.add_theme_color_override("font_color", _blunder_rate_color(bpct))

	var total_global_errs := int(gs["inaccuracies"]) + int(gs["blunders"])
	var done := bool(gs["done"])
	var here: bool = _shown_decision_step in s["mistake_steps"]
	var blocked := done and (total_global_errs == 0 or (total_global_errs == 1 and here))
	var suffix := ""
	if done:
		suffix = " (1/1)" if total_global_errs == 1 and here else " (%d)" % total_global_errs
	if is_instance_valid(_ai_prev_err_btn):
		_ai_prev_err_btn.disabled = blocked
		_ai_prev_err_btn.text = I18n.t("replay_ai_prev_err") + suffix
	if is_instance_valid(_ai_next_err_btn):
		_ai_next_err_btn.disabled = blocked
		_ai_next_err_btn.text = I18n.t("replay_ai_next_err") + suffix

# The frame directly after an action may still show the preceding decision.
func _navigation_origin() -> int:
	return _shown_decision_step if _shown_decision_step >= 0 else _cur_step_idx

func _jump_mistake(direction: int) -> void:
	SfxManager.play("hover")
	_playing = false
	if _round_analyzers.is_empty():
		return
	var seat := _player_seat()
	var origin := _navigation_origin()
	var hit := ReplayAnalyzer.find_next_mistake_global(_round_analyzers, seat, _cur_round_idx, origin, direction)
	var target_r := int(hit.get("round", -1))
	var target_s := int(hit.get("step", -1))
	if target_r == -1 or target_s == -1 or (target_r == _cur_round_idx and target_s == origin):
		_refresh_ai_summary_header()
		_update_playback_labels()
		return
	if target_r != _cur_round_idx:
		_switch_round(target_r, target_s)
	else:
		_cur_step_idx = target_s
		_render_board()

func _jump_decision(direction: int) -> void:
	SfxManager.play("hover")
	_playing = false
	var dsteps := _analyzer.get_decision_steps(_player_seat())
	if dsteps.is_empty():
		_update_playback_labels()
		return
	var origin := _navigation_origin()
	var target := -1
	if direction >= 0:
		for sidx in dsteps:
			if sidx > origin:
				target = sidx
				break
		if target == -1:
			target = dsteps[0]
	else:
		for i in range(dsteps.size() - 1, -1, -1):
			if dsteps[i] < origin:
				target = dsteps[i]
				break
		if target == -1:
			target = dsteps[-1]
	if target == origin:
		_update_playback_labels()
		return
	_cur_step_idx = target
	_render_board()

func _format_cand_label(cand: Dictionary, aka: bool) -> String:
	return NeonStyle.format_ai_cand_label(cand, aka)

func _grade_color(grade: String) -> Color:
	match grade:
		"optimal": return NeonStyle.NEON_GREEN
		"good": return NeonStyle.NEON_CYAN
		"inaccuracy": return NeonStyle.NEON_AMBER
		_: return NeonStyle.NEON_CRIMSON

func _render_ai_analysis(analysis: Dictionary) -> void:
	_shown_decision_step = int(analysis.get("decision_step", _cur_step_idx)) if analysis.get("valid", false) else _cur_step_idx
	_refresh_ai_summary_header()
	if _ai_body_box == null or not is_instance_valid(_ai_body_box):
		return
	for c in _ai_body_box.get_children():
		c.queue_free()

	if not bool(analysis.get("valid", false)):
		var wait_l := Label.new()
		wait_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wait_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if I18n.current_locale == "en" else TextServer.AUTOWRAP_ARBITRARY
		wait_l.text = I18n.t("replay_ai_wait_turn", {"name": _seat_name(_player_seat())})
		NeonStyle.apply_label(wait_l, 12, NeonStyle.TEXT_DIM)
		_ai_body_box.add_child(wait_l)
		return

	var aka: bool = bool(analysis.get("aka", true))
	var is_pending := bool(analysis.get("is_pending", false)) or (analysis.get("actual", {}) as Dictionary).is_empty()
	var grade := str(analysis.get("grade", "good"))
	var gcol := NeonStyle.NEON_CYAN if is_pending else _grade_color(grade)
	var is_prev := bool(analysis.get("is_review_prev", false))

	# Verdict Summary Card
	var vcard := PanelContainer.new()
	vcard.add_theme_stylebox_override("panel", NeonStyle.panel(gcol, Color("#151f36", 0.96), 1, 4))
	_ai_body_box.add_child(vcard)
	var vvb := VBoxContainer.new()
	vvb.add_theme_constant_override("separation", 2)
	vcard.add_child(vvb)

	var vhdr := HBoxContainer.new()
	vhdr.add_theme_constant_override("separation", 4)
	vvb.add_child(vhdr)
	var glbl := Label.new()
	glbl.text = I18n.t("bm_pending_ai") if is_pending else (I18n.t("replay_ai_grade_" + grade) + (" " + I18n.t("replay_ai_prev_tag") if is_prev else ""))
	glbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(glbl, 12, gcol)
	vhdr.add_child(glbl)

	var best_c: Dictionary = analysis["best"]
	if best_c.has("placement_gap"):
		var hint := Label.new()
		var msg := str({"zh_CN":"避四差 %d", "zh_TW":"避四差 %d", "ja":"3位まで %d", "en":"3rd +%d"}.get(I18n.current_locale,"3rd +%d"))
		hint.text = msg % int(best_c["placement_gap"])
		hint.tooltip_text = str({"zh_CN":"部分立直通常和牌仍是第四。已计本场和供托，未预设一发、里宝牌。百分比是选牌倾向。","zh_TW":"部分立直通常和牌仍是第四。已計本場和供託，不預設一發、裏寶牌。","ja":"通常の和了で4位のままの立直あり。本場・供託込み、一発・裏ドラなし。"}.get(I18n.current_locale,"Some riichi wins still finish last. Includes repeats and sticks, without ippatsu or ura."))
		NeonStyle.apply_label(hint, 12, NeonStyle.NEON_AMBER)
		vhdr.add_child(hint)
	var act_d: Dictionary = analysis.get("actual", {})
	var act_pct := float(analysis.get("actual_prob", 0.0)) * 100.0
	var best_pct := float(best_c.get("prob", 0.0)) * 100.0

	# Actual vs Best line
	if not is_pending:
		var cmp_row := HBoxContainer.new()
		cmp_row.add_theme_constant_override("separation", 4)
		vvb.add_child(cmp_row)
		var act_l := Label.new()
		act_l.text = "%s: %s (%.1f%%)" % [I18n.t("replay_ai_actual"), _format_cand_label(act_d, aka), act_pct]
		NeonStyle.apply_label(act_l, 12, Color.WHITE if bool(analysis.get("is_best", false)) else gcol)
		cmp_row.add_child(act_l)

	if is_pending or not bool(analysis.get("is_best", false)):
		var best_row := HBoxContainer.new()
		best_row.add_theme_constant_override("separation", 4)
		vvb.add_child(best_row)
		var best_l := Label.new()
		best_l.text = "%s: %s (%.1f%%)" % [I18n.t("replay_ai_best"), _format_cand_label(best_c, aka), best_pct]
		NeonStyle.apply_label(best_l, 12, NeonStyle.NEON_CYAN)
		best_row.add_child(best_l)

	# Shanten / Ukeire summary for optimal pick
	var best_sh := int(best_c.get("shanten", -1))
	var best_uk := int(best_c.get("ukeire", -1))
	if best_sh >= 0 and best_sh < 20 and best_uk >= 0:
		var sh_l := Label.new()
		if best_sh == 0:
			sh_l.text = I18n.t("replay_ai_shanten_tenpai", {"u": best_uk})
		else:
			sh_l.text = I18n.t("replay_ai_shanten_fmt", {"s": best_sh, "u": best_uk})
		NeonStyle.apply_label(sh_l, 12, NeonStyle.TEXT_DIM)
		vvb.add_child(sh_l)

	# Top-5 Candidates with Policy Softmax Probability Bars
	var cands: Array = analysis["candidates"]
	var actual_key := str(act_d.get("key", ""))
	var shown_actual := is_pending
	var show_list: Array[Dictionary] = []
	for i in range(mini(5, cands.size())):
		var cd: Dictionary = cands[i]
		if actual_key != "" and str(cd["key"]) == actual_key:
			shown_actual = true
		show_list.append(cd)
	# If the actual played move ranked outside Top-5, append it at the bottom for comparison
	if not shown_actual and actual_key != "":
		for i in range(5, cands.size()):
			if str(cands[i]["key"]) == actual_key:
				show_list.append(cands[i])
				break

	for idx in range(show_list.size()):
		var cd: Dictionary = show_list[idx]
		var is_top := (int(cd.get("rank_idx", idx)) == 0)
		var is_act := (actual_key != "" and str(cd["key"]) == actual_key)
		var prob := float(cd.get("prob", 0.0))
		var bar_col := NeonStyle.NEON_CYAN if is_top else (gcol if is_act else Color("#5e7499"))

		var row_card := PanelContainer.new()
		var rborder := NeonStyle.NEON_CYAN if is_top else (gcol if is_act else Color("#24314a"))
		row_card.add_theme_stylebox_override("panel", NeonStyle.panel(rborder, Color("#0e1629", 0.94), 1, 3))
		_ai_body_box.add_child(row_card)

		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 2)
		row_card.add_child(rvb)

		var rtop := HBoxContainer.new()
		rtop.add_theme_constant_override("separation", 5)
		rvb.add_child(rtop)

		var ctid := int(cd.get("tile_id", -1))
		if ctid >= 0 and str(cd.get("action", "")) != "skip":
			rtop.add_child(_tile_icon(ctid, aka, Vector2(14, 20), false, is_top))

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tag := ""
		if is_top and is_act:
			tag = " ★✓"
		elif is_top:
			tag = " ★"
		elif is_act:
			tag = " ●"
		lbl.text = "#%d %s%s" % [int(cd.get("rank_idx", idx)) + 1, _format_cand_label(cd, aka), tag]
		NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN if is_top else (gcol if is_act else NeonStyle.TEXT_MAIN))
		rtop.add_child(lbl)

		var plbl := Label.new()
		plbl.text = "%.1f%%" % (prob * 100.0)
		NeonStyle.apply_label(plbl, 12, bar_col)
		rtop.add_child(plbl)

		# Proportional Policy Probability Bar
		var bar_bg := ColorRect.new()
		bar_bg.custom_minimum_size = Vector2(0, 4)
		bar_bg.color = Color("#1a243b")
		rvb.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.color = bar_col
		bar_fill.anchor_left = 0.0
		bar_fill.anchor_top = 0.0
		bar_fill.anchor_bottom = 1.0
		bar_fill.anchor_right = clampf(prob, 0.015, 1.0)
		bar_bg.add_child(bar_fill)

func _build_settlement_card(st: Dictionary) -> Control:
	var rr: Dictionary = st["round_result"]
	var rtype := str(rr.get("type", ""))
	var aka := bool(st["aka"])
	var pcount := int(st["player_count"])
	var dealer := int(st["dealer"])
	var is_win := (rtype == "tsumo" or rtype == "ron")

	var card := PanelContainer.new()
	card.add_theme_stylebox_override(
		"panel",
		NeonStyle.panel(NeonStyle.NEON_AMBER if is_win else NeonStyle.NEON_CYAN, Color("#0d1a26", 0.96), 2, 6)
	)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	# Header: outcome title + loser (if ron) + Ura-Dora (if any winner declared Riichi)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vb.add_child(hdr)

	var title_l := Label.new()
	if rtype == "tsumo":
		title_l.text = I18n.t("res_tsumo")
	elif rtype == "ron":
		var loser := int(rr.get("loser_seat", -1))
		if loser >= 0:
			title_l.text = "%s  ·  %s" % [I18n.t("res_ron"), I18n.t("replay_from_loser", {"name": _seat_name(loser)})]
		else:
			title_l.text = I18n.t("res_ron")
	else:
		title_l.text = I18n.t(str(rr.get("draw_reason_key", "res_draw")))
	NeonStyle.apply_label(title_l, 14, NeonStyle.NEON_AMBER if is_win else NeonStyle.NEON_CYAN)
	hdr.add_child(title_l)

	var any_riichi_winner := false
	for w in rr.get("winners", []):
		if bool(w.get("is_riichi", false)):
			any_riichi_winner = true
			break
	var ura_inds: Array = rr.get("ura_dora_indicators", [])
	if any_riichi_winner and not ura_inds.is_empty():
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_child(sp)
		var ul := Label.new()
		ul.text = I18n.t("ura_dora_label") + ":"
		NeonStyle.apply_label(ul, 12, NeonStyle.NEON_MAGENTA)
		hdr.add_child(ul)
		for uind in ura_inds:
			hdr.add_child(_tile_icon(int(uind), aka, Vector2(16, 22)))

	if is_win:
		for w in rr.get("winners", []):
			var wseat := int(w.get("seat", 0))
			var wind := (wseat - dealer + pcount) % pcount
			var ev: Dictionary = w.get("eval", {})
			var han := int(ev.get("han", 0))
			var fu := int(ev.get("fu", 0))
			var lim_key := str(ev.get("limit_key", ""))
			var ymult := int(ev.get("yakuman_mult", 0))
			var pts := int(ev.get("total_win_points", ev.get("ron_points", 0)))

			var wbox := VBoxContainer.new()
			wbox.add_theme_constant_override("separation", 3)
			vb.add_child(wbox)

			var whdr := HBoxContainer.new()
			whdr.add_theme_constant_override("separation", 8)
			wbox.add_child(whdr)

			var wn := Label.new()
			wn.text = "[%s] %s" % [I18n.t("wind_%d" % wind), _seat_name(wseat)]
			NeonStyle.apply_label(wn, 13, Color.WHITE)
			whdr.add_child(wn)

			var score_txt := ""
			if ymult > 0 and lim_key != "":
				score_txt = "%s  (%d)" % [I18n.t(lim_key), pts]
			elif lim_key != "":
				score_txt = "%s · %s  (%d)" % [I18n.t(lim_key), I18n.t("han_fu_fmt", {"han": han, "fu": fu}), pts]
			else:
				score_txt = "%s  (%d)" % [I18n.t("han_fu_fmt", {"han": han, "fu": fu}), pts]
			var ws := Label.new()
			ws.text = score_txt
			NeonStyle.apply_label(ws, 13, NeonStyle.NEON_AMBER)
			whdr.add_child(ws)

			# Winning hand + melds + kitas + highlighted win_tile
			var hrow := HBoxContainer.new()
			hrow.add_theme_constant_override("separation", 1)
			wbox.add_child(hrow)

			var win_tid := int(w.get("win_tile", -1))
			var sorted_h: Array[int] = []
			for tid in w.get("hand", []):
				sorted_h.append(int(tid))
			MahjongTile.sort_ids(sorted_h)
			var skipped_win := false
			for tid in sorted_h:
				if tid == win_tid and not skipped_win:
					skipped_win = true
					continue
				hrow.add_child(_tile_icon(tid, aka, Vector2(18, 25)))
			if win_tid >= 0:
				var wg := Control.new(); wg.custom_minimum_size = Vector2(5, 1); hrow.add_child(wg)
				var wholder := Control.new()
				wholder.custom_minimum_size = Vector2(20, 27)
				var wbg := ColorRect.new()
				wbg.color = NeonStyle.NEON_AMBER
				wbg.size = Vector2(20, 27)
				wholder.add_child(wbg)
				var wic := _tile_icon(win_tid, aka, Vector2(18, 25), false, true)
				wic.position = Vector2(1, 1)
				wic.size = Vector2(18, 25)
				wholder.add_child(wic)
				hrow.add_child(wholder)
			for m in w.get("melds", []):
				var mg := Control.new(); mg.custom_minimum_size = Vector2(5, 1); hrow.add_child(mg)
				hrow.add_child(_make_meld_strip(m, wseat, pcount, aka, Vector2(15, 21), false))
			var wkitas: Array = w.get("kitas", [])
			if not wkitas.is_empty():
				var kg := Control.new(); kg.custom_minimum_size = Vector2(5, 1); hrow.add_child(kg)
				var kl := Label.new()
				kl.text = I18n.t("replay_kita_tag", {"n": wkitas.size()})
				NeonStyle.apply_label(kl, 11, NeonStyle.NEON_CYAN)
				hrow.add_child(kl)
				for kt in wkitas:
					hrow.add_child(_tile_icon(int(kt), aka, Vector2(15, 21)))

			# Yaku list
			var yaku_arr: Array = ev.get("yaku", [])
			if not yaku_arr.is_empty():
				var yflow := HFlowContainer.new()
				yflow.add_theme_constant_override("h_separation", 8)
				yflow.add_theme_constant_override("v_separation", 2)
				wbox.add_child(yflow)
				for yk in yaku_arr:
					var yl := Label.new()
					var yname := I18n.t(str(yk.get("key", "")))
					if bool(yk.get("is_yakuman", false)):
						yl.text = yname
						NeonStyle.apply_label(yl, 12, NeonStyle.NEON_AMBER)
					else:
						yl.text = "%s %d" % [yname, int(yk.get("han", 0))]
						NeonStyle.apply_label(yl, 12, NeonStyle.NEON_CYAN)
					yflow.add_child(yl)
	else:
		# Exhaustive or abortive draw: Tenpai revealed hands + waits & Noten summary
		var rev_hands: Array = rr.get("revealed_hands", [])
		for rh in rev_hands:
			var rseat := int(rh.get("seat", 0))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			vb.add_child(row)

			var rl := Label.new()
			rl.text = "%s [%s]" % [_seat_name(rseat), I18n.t("tenpai_label")]
			NeonStyle.apply_label(rl, 12, NeonStyle.NEON_AMBER)
			row.add_child(rl)

			for tid in rh.get("hand", []):
				row.add_child(_tile_icon(int(tid), aka, Vector2(15, 21)))
			for m in rh.get("melds", []):
				var mg := Control.new(); mg.custom_minimum_size = Vector2(4, 1); row.add_child(mg)
				row.add_child(_make_meld_strip(m, rseat, pcount, aka, Vector2(13, 19), false))
			var rwaits: Array = rh.get("waits", [])
			if not rwaits.is_empty():
				var wg := Control.new(); wg.custom_minimum_size = Vector2(6, 1); row.add_child(wg)
				var wl := Label.new()
				wl.text = I18n.t("wait_hint") + ":"
				NeonStyle.apply_label(wl, 11, NeonStyle.NEON_CYAN)
				row.add_child(wl)
				for wt in rwaits:
					var wic := TextureRect.new()
					wic.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(wt)))
					wic.custom_minimum_size = Vector2(14, 20)
					wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					wic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
					row.add_child(wic)

		var tenpai_arr: Array = rr.get("tenpai", [])
		var noten_names: PackedStringArray = []
		for s in range(mini(pcount, tenpai_arr.size())):
			if not bool(tenpai_arr[s]):
				noten_names.append(_seat_name(s))
		if not noten_names.is_empty():
			var nl := Label.new()
			nl.text = "%s: %s" % [I18n.t("replay_noten"), ", ".join(noten_names)]
			NeonStyle.apply_label(nl, 11, NeonStyle.TEXT_DIM)
			vb.add_child(nl)

	# Score deltas row
	var deltas: Array = rr.get("deltas", [])
	if not deltas.is_empty():
		var dflow := HFlowContainer.new()
		dflow.add_theme_constant_override("h_separation", 12)
		dflow.add_theme_constant_override("v_separation", 2)
		vb.add_child(dflow)
		for s in range(mini(pcount, deltas.size())):
			var dv := int(deltas[s])
			var dstr := "+%d" % dv if dv > 0 else ("%d" % dv if dv < 0 else "±0")
			var dcol := Color("#4ade80") if dv > 0 else (NeonStyle.NEON_CRIMSON if dv < 0 else NeonStyle.TEXT_DIM)
			var dl := Label.new()
			dl.text = "%s %s (%d)" % [_seat_name(s), dstr, int(st["scores"][s])]
			NeonStyle.apply_label(dl, 12, dcol)
			dflow.add_child(dl)

	return card

func _logical_to_visual_seat(seat: int, pcount: int, pov: int) -> int:
	if seat < 0:
		return -1
	var rel := (seat - pov + pcount) % pcount
	if pcount == 3:
		return 0 if rel == 0 else (1 if rel == 1 else 3)
	return rel

func _replay_seat_characters(pcount: int) -> Array[CharacterProfile]:
	var out: Array[CharacterProfile] = []
	var raw_chars: Array = _current_data.get("chars", [])
	var all_chars := CharacterRegistry.get_all_characters()
	for s in range(pcount):
		var prof: CharacterProfile = null
		if s < raw_chars.size() and typeof(raw_chars[s]) == TYPE_DICTIONARY:
			var cid := str(raw_chars[s].get("id", ""))
			if cid != "":
				prof = CharacterRegistry.resolve_character(cid)
		if prof == null and not all_chars.is_empty():
			prof = all_chars[s % all_chars.size()]
		out.append(prof)
	return out

func _layout_3d_stage() -> void:
	if _live_3d_container == null or not is_instance_valid(_live_3d_container):
		return
	if _stage_pivot == null or not is_instance_valid(_stage_pivot):
		return
	var avail := _live_3d_container.size
	if avail.x < 10.0 or avail.y < 10.0:
		return
	var sc := minf(avail.x / 960.0, avail.y / 540.0)
	_stage_pivot.scale = Vector2(sc, sc)
	_stage_pivot.position = (avail - Vector2(960.0 * sc, 540.0 * sc)) * 0.5

func _build_arena_views() -> void:
	_arena_stack = Control.new()
	_arena_stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	_arena_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_arena_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_arena_stack.clip_contents = true
	_arena.add_child(_arena_stack)

	# Default Layer: Live 3D Replay Stage (exact 960x540 layout matching live gameplay)
	_live_3d_container = Control.new()
	_live_3d_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_live_3d_container.clip_contents = true
	_arena_stack.add_child(_live_3d_container)
	_live_3d_container.resized.connect(_layout_3d_stage)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("#0c0912", 1.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_live_3d_container.add_child(bg)

	_stage_pivot = Control.new()
	_stage_pivot.position = Vector2.ZERO
	_stage_pivot.size = Vector2(960, 540)
	_live_3d_container.add_child(_stage_pivot)

	_replay_table_3d = Table3DView.new()
	_stage_pivot.add_child(_replay_table_3d)

	_build_replay_dora_tray()
	_build_replay_seat_huds()

	_replay_hand_layer = Control.new()
	_replay_hand_layer.position = Vector2(112, 466)
	_replay_hand_layer.size = Vector2(624, 74)
	_stage_pivot.add_child(_replay_hand_layer)

	_replay_bookmark_layer = Control.new()
	_replay_bookmark_layer.position = Vector2(112, 418)
	_replay_bookmark_layer.size = Vector2(624, 122)
	_replay_bookmark_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_bookmark_layer.z_index = 14
	_stage_pivot.add_child(_replay_bookmark_layer)

	_replay_claim_bar = VBoxContainer.new()
	_replay_claim_bar.position = Vector2(740, 412)
	_replay_claim_bar.size = Vector2(210, 122)
	_replay_claim_bar.alignment = BoxContainer.ALIGNMENT_END
	_replay_claim_bar.add_theme_constant_override("separation", 4)
	_replay_claim_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_claim_bar.z_index = 14
	_stage_pivot.add_child(_replay_claim_bar)

	_replay_wait_panel = PanelContainer.new()
	_replay_wait_panel.position = Vector2(104, 424)
	_replay_wait_panel.visible = false
	_replay_wait_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_replay_wait_panel.z_index = 15
	_replay_wait_panel.add_theme_stylebox_override("panel", NeonStyle.panel(Color.WHITE, Color("#0b1222", 0.95), 2, 4))
	_stage_pivot.add_child(_replay_wait_panel)

	_replay_wait_box = HBoxContainer.new()
	_replay_wait_box.add_theme_constant_override("separation", 5)
	_replay_wait_panel.add_child(_replay_wait_box)

	_replay_result_panel = PanelContainer.new()
	_replay_result_panel.position = Vector2(108, 92)
	_replay_result_panel.size = Vector2(744, 326)
	_replay_result_panel.visible = false
	_replay_result_panel.z_index = 20
	_replay_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0d1526", 0.96), 2, 8))
	_stage_pivot.add_child(_replay_result_panel)

	_replay_result_peek_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(118, 28), 12)
	_replay_result_peek_btn.position = Vector2(828, 10)
	_replay_result_peek_btn.size = Vector2(118, 28)
	_replay_result_peek_btn.visible = false
	_replay_result_peek_btn.z_index = 21
	_replay_result_peek_btn.pressed.connect(func():
		SfxManager.play("hover")
		_replay_result_collapsed = false
		if not _last_st.is_empty():
			_sync_replay_round_result(_last_st)
	)
	_stage_pivot.add_child(_replay_result_peek_btn)

	# Draggable Wall Inspector Panel (same design as Training Mode)
	_replay_wall_panel = PanelContainer.new()
	_replay_wall_panel.position = Vector2(534, 8)
	_replay_wall_panel.custom_minimum_size = Vector2(322, 0)
	_replay_wall_panel.size = Vector2(322, 64)
	_replay_wall_panel.visible = false
	_replay_wall_panel.z_index = 18
	_replay_wall_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0a1622", 0.92), 2, 6))
	_stage_pivot.add_child(_replay_wall_panel)

	var rwall_vb := VBoxContainer.new()
	rwall_vb.add_theme_constant_override("separation", 4)
	_replay_wall_panel.add_child(rwall_vb)

	var rwall_hdr := HBoxContainer.new()
	rwall_hdr.add_theme_constant_override("separation", 6)
	rwall_hdr.mouse_default_cursor_shape = Control.CURSOR_MOVE
	rwall_vb.add_child(rwall_hdr)

	var drag_state := {"dragging": false, "offset": Vector2.ZERO}
	rwall_hdr.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				drag_state["dragging"] = true
				drag_state["offset"] = _stage_pivot.get_local_mouse_position() - _replay_wall_panel.position
			else:
				drag_state["dragging"] = false
		elif ev is InputEventMouseMotion and bool(drag_state["dragging"]):
			var target_pos: Vector2 = _stage_pivot.get_local_mouse_position() - (drag_state["offset"] as Vector2)
			target_pos.x = clampf(target_pos.x, 0.0, maxf(0.0, 960.0 - _replay_wall_panel.size.x))
			target_pos.y = clampf(target_pos.y, 0.0, maxf(0.0, 540.0 - _replay_wall_panel.size.y))
			_replay_wall_panel.position = target_pos
	)

	var rw_pip := ColorRect.new()
	rw_pip.custom_minimum_size = Vector2(4, 10)
	rw_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rw_pip.color = NeonStyle.NEON_GREEN
	rw_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rwall_hdr.add_child(rw_pip)

	_replay_wall_title_lbl = Label.new()
	_replay_wall_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_replay_wall_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_replay_wall_title_lbl, 12, NeonStyle.NEON_GREEN)
	rwall_hdr.add_child(_replay_wall_title_lbl)

	var next_pill := PanelContainer.new()
	next_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nsb := NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#24190a", 0.92), 1, 2)
	nsb.content_margin_left = 5
	nsb.content_margin_right = 5
	next_pill.add_theme_stylebox_override("panel", nsb)
	rwall_hdr.add_child(next_pill)

	_replay_wall_next_lbl = Label.new()
	_replay_wall_next_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_replay_wall_next_lbl, 12, NeonStyle.NEON_AMBER)
	next_pill.add_child(_replay_wall_next_lbl)

	_replay_wall_grid = GridContainer.new()
	_replay_wall_grid.columns = 18
	_replay_wall_grid.add_theme_constant_override("h_separation", 1)
	_replay_wall_grid.add_theme_constant_override("v_separation", 1)
	rwall_vb.add_child(_replay_wall_grid)

	var rw_div := ColorRect.new()
	rw_div.custom_minimum_size = Vector2(0, 1)
	rw_div.color = Color("#243d52")
	rwall_vb.add_child(rw_div)

	_replay_wall_dead_row = HBoxContainer.new()
	_replay_wall_dead_row.add_theme_constant_override("separation", 3)
	rwall_vb.add_child(_replay_wall_dead_row)

	_replay_wall_dead_row2 = HBoxContainer.new()
	_replay_wall_dead_row2.add_theme_constant_override("separation", 3)
	rwall_vb.add_child(_replay_wall_dead_row2)

	_layout_3d_stage.call_deferred()

func _build_replay_dora_tray() -> void:
	var tray := PanelContainer.new()
	tray.position = Vector2(10, 8)
	tray.size = Vector2(156, 62)
	var sb := StyleBoxTexture.new()
	sb.texture = NeonStyle.make_rounded_bezel_tex(80, 36, 5.5)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tray.add_theme_stylebox_override("panel", sb)
	_stage_pivot.add_child(tray)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	tray.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	vb.add_child(hdr)

	var pip := ColorRect.new()
	pip.custom_minimum_size = Vector2(4, 4)
	pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pip.color = NeonStyle.NEON_AMBER
	hdr.add_child(pip)

	_replay_dora_lbl = Label.new()
	NeonStyle.apply_label(_replay_dora_lbl, 12, NeonStyle.NEON_AMBER)
	hdr.add_child(_replay_dora_lbl)

	var well := PanelContainer.new()
	well.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#2d436e"), Color("#080d18", 0.96), 1, 6))
	vb.add_child(well)

	_replay_dora_box = HBoxContainer.new()
	_replay_dora_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_replay_dora_box.add_theme_constant_override("separation", 2)
	well.add_child(_replay_dora_box)

func _build_replay_seat_huds() -> void:
	var rects := [
		Rect2(12, 366, 84, 88),
		Rect2(864, 174, 84, 88),
		Rect2(438, 4, 84, 88),
		Rect2(12, 174, 84, 88),
	]
	var bubble_pos := [
		Vector2(102, 376),
		Vector2(746, 174),
		Vector2(528, 16),
		Vector2(102, 174),
	]
	_replay_seat_panels.clear()
	_replay_seat_avatars.clear()
	_replay_seat_wind_lbls.clear()
	_replay_seat_name_lbls.clear()
	_replay_seat_bubbles.clear()
	_replay_seat_bubble_lbls.clear()

	for vs in range(4):
		var pnl := PanelContainer.new()
		pnl.position = rects[vs].position
		pnl.size = rects[vs].size
		pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0c1324", 0.96), 2, 4))
		_stage_pivot.add_child(pnl)
		_replay_seat_panels.append(pnl)

		var av_wrap := Control.new()
		av_wrap.custom_minimum_size = Vector2(72, 58)
		var av := AnimatedPortrait.new()
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.set_anchors_preset(Control.PRESET_FULL_RECT)
		av_wrap.add_child(av)
		_replay_seat_avatars.append(av)

		var wbadge := PanelContainer.new()
		wbadge.position = Vector2(52, 0)
		wbadge.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#1f304d"), Color("#090f1d", 0.88), 1, 2))
		var wlbl := Label.new()
		NeonStyle.apply_label(wlbl, 12, NeonStyle.NEON_AMBER)
		wbadge.add_child(wlbl)
		av_wrap.add_child(wbadge)
		_replay_seat_wind_lbls.append(wlbl)

		var nlbl := Label.new()
		nlbl.clip_text = true
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(nlbl, 12, Color.WHITE)
		_replay_seat_name_lbls.append(nlbl)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		pnl.add_child(vb)
		vb.add_child(av_wrap)
		vb.add_child(nlbl)

		var bp := PanelContainer.new()
		bp.position = bubble_pos[vs]
		bp.visible = false
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bp.z_index = 16
		bp.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1222", 0.96), 2, 5))
		_stage_pivot.add_child(bp)
		var bl := Label.new()
		NeonStyle.apply_label(bl, 12, Color.WHITE)
		bp.add_child(bl)
		_replay_seat_bubbles.append(bp)
		_replay_seat_bubble_lbls.append(bl)

func _highlight_replay_dora_tray(tile_type: int) -> void:
	for entry in _replay_dora_entries:
		var r: TextureRect = entry["rect"]
		if not is_instance_valid(r):
			continue
		var matched := (tile_type >= 0 and int(entry["type"]) == tile_type)
		r.modulate = Color(1.22, 1.22, 1.22, 1.0) if matched else Color.WHITE

func _set_3d_hover_tile(tile_id: int) -> void:
	var ttype := (tile_id >> 2) if tile_id >= 0 else -1
	if _replay_table_3d != null and is_instance_valid(_replay_table_3d):
		_replay_table_3d.highlight_tile_type(ttype)
	_highlight_replay_dora_tray(ttype)
	_update_3d_wait_helper(tile_id)

func _sync_live_3d_view(st: Dictionary, analysis: Dictionary) -> void:
	if _replay_table_3d == null or not is_instance_valid(_replay_table_3d):
		return
	_layout_3d_stage()

	var pcount: int = int(st["player_count"])
	var aka: bool = bool(st["aka"])
	var pov_seat := _player_seat()
	var wind_str := I18n.t("wind_%d" % int(st["round_wind"]))
	var round_title := I18n.t("round_fmt", {"wind": wind_str, "num": int(st["round_index"]) + 1})

	# 1. Sync Table3DView state (exact same format as TableScene._sync_table_3d!)
	var scores_v: Array[int] = [0, 0, 0, 0]
	var riichi_v: Array[bool] = [false, false, false, false]
	var counts_v: Array[int] = [0, 0, 0, 0]
	var opp_hands_v: Array = [[], [], [], []]
	var discards_v: Array = [[], [], [], []]
	var melds_v: Array = [[], [], [], []]

	for s in range(pcount):
		var vs := _logical_to_visual_seat(s, pcount, pov_seat)
		scores_v[vs] = int(st["scores"][s])
		riichi_v[vs] = bool(st["is_riichi"][s])
		counts_v[vs] = (st["hands"][s] as Array).size()
		discards_v[vs] = st["discards"][s]
		if s != pov_seat and (_reveal_all_hands or _is_seat_revealed_at_end(st, s)):
			opp_hands_v[vs] = (st["hands"][s] as Array).duplicate()
		var formatted_melds: Array = []
		for m in st["melds"][s]:
			var fm: Dictionary = (m as Dictionary).duplicate()
			var fseat: int = int(m.get("from", m.get("from_seat", s)))
			fm["from_rel"] = (fseat - s + pcount) % pcount
			formatted_melds.append(fm)
		var st_kitas: Array[int] = []
		for ktid in st["kitas"][s]:
			st_kitas.append(int(ktid))
		if not st_kitas.is_empty():
			formatted_melds.append({"type": "kita", "tiles": st_kitas, "from_rel": 0})
		melds_v[vs] = formatted_melds

	var turn_s := int(st.get("turn_seat", st.get("drawn_seat", -1)))
	var turn_vs := _logical_to_visual_seat(turn_s, pcount, pov_seat) if turn_s >= 0 else -1
	var drawn_s := int(st.get("drawn_seat", -1))
	var drawn_vs := _logical_to_visual_seat(drawn_s, pcount, pov_seat) if drawn_s >= 0 else -1
	var last_ds := int(st.get("last_discard_seat", -1))
	var last_vs := _logical_to_visual_seat(last_ds, pcount, pov_seat) if last_ds >= 0 else -1
	var last_dtid := int(st.get("last_discard_tile_id", -1))

	_replay_table_3d.sync_from_state({
		"player_count": pcount,
		"round_title": round_title,
		"wall_remaining": int(st["wall_remaining"]),
		"honba": int(st["honba"]),
		"riichi_sticks": int(st["riichi_sticks"]),
		"scores": scores_v,
		"turn_visual_seat": turn_vs,
		"is_riichi": riichi_v,
		"opp_hand_counts": counts_v,
		"opp_hands": opp_hands_v,
		"drawn_visual_seat": drawn_vs,
		"drawn_tile_id": int(st.get("drawn_tile", -1)),
		"discards": discards_v,
		"melds": melds_v,
		"last_discard_visual_seat": last_vs,
		"last_discard_tile_id": last_dtid,
		"aka_dora_enabled": aka,
	})

	# 2. Refresh Dora tray
	_replay_dora_lbl.text = I18n.t("dora_label")
	for c in _replay_dora_box.get_children():
		_replay_dora_box.remove_child(c)
		c.queue_free()
	_replay_dora_entries.clear()
	var d_inds: Array = st["dora_indicators"]
	for i in range(5):
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(26, 36)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if i < d_inds.size():
			var d_tid := int(d_inds[i])
			tr.texture = TileAtlas.get_hand_tex(d_tid, aka)
			_replay_dora_entries.append({"rect": tr, "type": d_tid >> 2})
		else:
			tr.texture = TileAtlas.get_hand_tex_by_code("back")
		_replay_dora_box.add_child(tr)

	# 3. Refresh Seat HUDs & Event Callout Bubbles
	var chars := _replay_seat_characters(pcount)
	var dealer := int(st["dealer"])
	var any_other_riichi: Array[bool] = []
	any_other_riichi.resize(pcount)
	any_other_riichi.fill(false)
	for s in range(pcount):
		for o in range(pcount):
			if o != s and bool(st["is_riichi"][o]):
				any_other_riichi[s] = true

	_replay_seat_panels[2].visible = (pcount == 4)
	for bp in _replay_seat_bubbles:
		bp.visible = false

	var rr: Dictionary = st.get("round_result", {})
	var ev_seat := int(st.get("last_ev_seat", -1))
	var ev_type := str(st.get("last_ev_type", ""))
	for s in range(pcount):
		var vs := _logical_to_visual_seat(s, pcount, pov_seat)
		var prof := chars[s]
		var accent := prof.accent_color if prof != null else NeonStyle.NEON_CYAN
		if prof != null and _replay_seat_avatars[vs].profile != prof:
			_replay_seat_avatars[vs].setup(prof, "avatar")
		var sw := (s - dealer + pcount) % pcount
		var is_active := (turn_s == s)
		var border_col := accent if is_active else accent.darkened(0.45)
		_replay_seat_panels[vs].visible = true
		_replay_seat_panels[vs].add_theme_stylebox_override("panel", NeonStyle.panel(border_col, Color("#0c1324", 0.96), 2 if is_active else 1, 4))
		_replay_seat_wind_lbls[vs].text = I18n.t("wind_%d" % sw)
		_replay_seat_wind_lbls[vs].add_theme_color_override("font_color", NeonStyle.NEON_AMBER if sw == 0 else NeonStyle.NEON_CYAN)
		_replay_seat_name_lbls[vs].text = _seat_name(s)

		var expr := "neutral"
		if bool(st["is_riichi"][s]):
			expr = "confident"
		elif not rr.is_empty():
			var won := false
			for w in rr.get("winners", []):
				if int(w.get("seat", -1)) == s:
					won = true
			if won:
				expr = "confident"
			elif int(rr.get("loser_seat", -1)) == s:
				expr = "sweat"
		elif any_other_riichi[s]:
			expr = "sweat"
		_replay_seat_avatars[vs].set_expression(expr)

		if s == ev_seat and ev_type in ["riichi", "chi", "pon", "kan", "kita", "tsumo", "ron"]:
			var b_txt := ""
			var b_col := accent
			match ev_type:
				"riichi": b_txt = I18n.t("act_riichi") + "!"; b_col = NeonStyle.NEON_AMBER
				"chi": b_txt = I18n.t("act_chi") + "!"; b_col = NeonStyle.NEON_GREEN
				"pon": b_txt = I18n.t("act_pon") + "!"; b_col = NeonStyle.NEON_CYAN
				"kan": b_txt = I18n.t("act_kan") + "!"; b_col = NeonStyle.NEON_MAGENTA
				"kita": b_txt = I18n.t("act_kita") + "!"; b_col = NeonStyle.NEON_CYAN
				"tsumo": b_txt = I18n.t("act_tsumo") + "!"; b_col = NeonStyle.NEON_AMBER
				"ron": b_txt = I18n.t("act_ron") + "!"; b_col = NeonStyle.NEON_CRIMSON
			if b_txt != "":
				_replay_seat_bubbles[vs].add_theme_stylebox_override("panel", NeonStyle.panel(b_col, Color("#0b1222", 0.96), 2, 5))
				_replay_seat_bubble_lbls[vs].text = b_txt
				_replay_seat_bubbles[vs].visible = true

	# 4. Refresh POV bottom hand + AI bookmarks + claim probability badges
	_render_3d_player_hand_and_ai(st, analysis)
	_sync_replay_round_result(st)
	_refresh_replay_wall_panel(st)

func _make_replay_wall_tile(tid: int, aka: bool, sz: Vector2, border_col: Color = Color(0, 0, 0, 0), tip: String = "", tint: Color = Color.WHITE) -> Control:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex(tid, aka) if tid >= 0 else TileAtlas.get_hand_tex_by_code("back")
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.modulate = tint
	if tip != "":
		tr.tooltip_text = tip
		tr.mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if border_col.a <= 0.01:
		return tr
	var holder := Control.new()
	holder.custom_minimum_size = sz
	holder.tooltip_text = tip
	holder.mouse_filter = Control.MOUSE_FILTER_PASS if tip != "" else Control.MOUSE_FILTER_IGNORE
	tr.position = Vector2.ZERO
	tr.size = sz
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(tr)
	var top_bar := ColorRect.new()
	top_bar.color = border_col
	top_bar.position = Vector2(0, 0)
	top_bar.size = Vector2(sz.x, 2)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(top_bar)
	var bot_bar := ColorRect.new()
	bot_bar.color = border_col
	bot_bar.position = Vector2(0, sz.y - 2)
	bot_bar.size = Vector2(sz.x, 2)
	bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(bot_bar)
	return holder

func _refresh_replay_wall_panel(st: Dictionary) -> void:
	if _replay_wall_panel == null:
		return
	_replay_wall_panel.visible = _show_wall
	if not _show_wall or st.is_empty():
		return

	var aka: bool = bool(st.get("aka", true))
	var wall_arr: Array = st.get("wall", [])
	var dw_arr: Array = st.get("dead_wall", [])
	var wall_rem: int = int(st.get("wall_remaining", wall_arr.size()))

	_replay_wall_title_lbl.text = I18n.t("train_wall_title", {"n": wall_rem})
	_replay_wall_next_lbl.text = I18n.t("train_wall_next")

	for c in _replay_wall_grid.get_children():
		_replay_wall_grid.remove_child(c)
		c.queue_free()
	for c in _replay_wall_dead_row.get_children():
		_replay_wall_dead_row.remove_child(c)
		c.queue_free()
	for c in _replay_wall_dead_row2.get_children():
		_replay_wall_dead_row2.remove_child(c)
		c.queue_free()

	var tsz := Vector2(16, 22)
	var draw_idx := 0
	for wi in range(wall_arr.size() - 1, -1, -1):
		var tid: int = int(wall_arr[wi])
		var is_next := (draw_idx == 0)
		var bcol := NeonStyle.NEON_AMBER if is_next else Color(0, 0, 0, 0)
		var tip := "#%d %s" % [draw_idx + 1, MahjongTile.code_of(tid, aka)]
		if is_next:
			tip = "%s · %s" % [I18n.t("train_wall_next"), tip]
		_replay_wall_grid.add_child(_make_replay_wall_tile(tid, aka, tsz, bcol, tip))
		draw_idx += 1

	var dsz := Vector2(14, 19)
	if not dw_arr.is_empty():
		var r_lbl := Label.new()
		r_lbl.text = I18n.t("train_wall_rinshan") + ":"
		NeonStyle.apply_label(r_lbl, 12, NeonStyle.NEON_CYAN)
		_replay_wall_dead_row.add_child(r_lbl)
		for i in range(4):
			var rtid: int = int(dw_arr[i]) if i < dw_arr.size() else -1
			_replay_wall_dead_row.add_child(_make_replay_wall_tile(rtid, aka, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(rtid, aka) if rtid >= 0 else "?"))

		var d_inds: Array = st.get("dora_indicators", [])
		var cur_dora_cnt := maxi(1, d_inds.size())
		if cur_dora_cnt < 5:
			var k_lbl := Label.new()
			k_lbl.text = " " + I18n.t("train_wall_kan_dora") + ":"
			NeonStyle.apply_label(k_lbl, 12, NeonStyle.NEON_AMBER)
			_replay_wall_dead_row.add_child(k_lbl)
			for i in range(cur_dora_cnt, 5):
				var d_idx := 4 + i
				var dtid: int = int(dw_arr[d_idx]) if d_idx < dw_arr.size() else -1
				_replay_wall_dead_row.add_child(_make_replay_wall_tile(dtid, aka, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(dtid, aka) if dtid >= 0 else "?", Color(0.78, 0.85, 0.96, 0.92)))

		var u_lbl := Label.new()
		u_lbl.text = I18n.t("train_wall_ura") + ":"
		NeonStyle.apply_label(u_lbl, 12, NeonStyle.NEON_MAGENTA)
		_replay_wall_dead_row2.add_child(u_lbl)
		for i in range(5):
			var u_idx := 9 + i
			var utid: int = int(dw_arr[u_idx]) if u_idx < dw_arr.size() else -1
			_replay_wall_dead_row2.add_child(_make_replay_wall_tile(utid, aka, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(utid, aka) if utid >= 0 else "?", Color(0.95, 0.82, 0.96, 0.95)))

func _render_3d_player_hand_and_ai(st: Dictionary, analysis: Dictionary) -> void:
	for c in _replay_hand_layer.get_children():
		_replay_hand_layer.remove_child(c)
		c.queue_free()
	for c in _replay_bookmark_layer.get_children():
		_replay_bookmark_layer.remove_child(c)
		c.queue_free()
	for c in _replay_claim_bar.get_children():
		_replay_claim_bar.remove_child(c)
		c.queue_free()
	_replay_hand_mat_entries.clear()

	var pcount: int = int(st["player_count"])
	var aka: bool = bool(st["aka"])
	var pov_seat := _player_seat()
	if pov_seat < 0 or pov_seat >= pcount:
		return

	var raw_h: Array = st["hands"][pov_seat]
	var drawn_id := int(st["drawn_tile"]) if int(st["drawn_seat"]) == pov_seat else -1
	var pool: Array[int] = []
	var has_drawn := false
	for raw_tid in raw_h:
		var tid := int(raw_tid)
		if drawn_id >= 0 and tid == drawn_id and not has_drawn:
			has_drawn = true
			continue
		pool.append(tid)
	MahjongTile.sort_ids(pool)
	var display_order: Array[int] = pool.duplicate()
	if has_drawn:
		display_order.append(drawn_id)

	var dora_types: Array[int] = []
	for ind in st["dora_indicators"]:
		dora_types.append(MahjongTile.next_dora_type(int(ind) >> 2, pcount == 3))

	var ai_valid := _ai_enabled and bool(analysis.get("valid", false)) and int(analysis.get("seat", -1)) == pov_seat and not bool(analysis.get("is_review_prev", false))
	var ai_kind := str(analysis.get("kind", "")) if ai_valid else ""

	# Highlight tiles involved in a recommended/actual claim call
	var claim_hl_counts := {}
	if ai_valid and ai_kind == "claim":
		var focus_c: Dictionary = analysis["best"]
		var act_name := str(focus_c.get("action", ""))
		if act_name == "skip" and analysis.has("actual") and str(analysis["actual"].get("action", "skip")) != "skip":
			act_name = str(analysis["actual"].get("action", ""))
		if act_name == "chi":
			for ct in focus_c.get("chi_tiles", []):
				var ctt := int(ct) >> 2
				claim_hl_counts[ctt] = int(claim_hl_counts.get(ctt, 0)) + 1
		elif act_name == "pon":
			var ptt := int(analysis.get("called_tile_id", -1)) >> 2
			claim_hl_counts[ptt] = 2
		elif act_name == "daiminkan":
			var ktt := int(analysis.get("called_tile_id", -1)) >> 2
			claim_hl_counts[ktt] = 3

	var x := 0.0
	var tile_slots: Array[Dictionary] = []
	for idx in range(display_order.size()):
		var tid := display_order[idx]
		if has_drawn and idx == display_order.size() - 1 and display_order.size() > 1:
			x += 8.0

		var base_y := 8.0
		var ctt := tid >> 2
		if int(claim_hl_counts.get(ctt, 0)) > 0:
			claim_hl_counts[ctt] = int(claim_hl_counts[ctt]) - 1
			base_y = 2.0

		var btn := TextureButton.new()
		btn.texture_normal = TileAtlas.get_hand_tex(tid, aka)
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		btn.modulate = Color(1.06, 1.055, 1.045)
		btn.position = Vector2(x, base_y)
		btn.size = Vector2(44, 62)
		btn.focus_mode = Control.FOCUS_NONE

		var mat := ShaderMaterial.new()
		mat.shader = TILE_SHADER
		var is_dora := (ctt in dora_types) or (aka and MahjongTile.is_red_five(tid))
		mat.set_shader_parameter("is_dora", is_dora)
		btn.material = mat

		tile_slots.append({"idx": idx, "tid": tid, "type": ctt, "x": x, "base_y": base_y, "btn": btn, "bookmark": null})
		_replay_hand_mat_entries.append({"btn": btn, "mat": mat, "tid": tid, "type": ctt, "base_y": base_y})

		var cap_tid := tid
		var cap_btn := btn
		var cap_mat := mat
		var cap_by := base_y
		var cap_slot_idx := idx
		btn.mouse_entered.connect(func():
			cap_mat.set_shader_parameter("is_hovered", true)
			cap_btn.z_index = 5
			var tw := create_tween()
			tw.tween_property(cap_btn, "position:y", cap_by - 8.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			if cap_slot_idx < tile_slots.size():
				var bm = tile_slots[cap_slot_idx]["bookmark"]
				if bm != null and is_instance_valid(bm):
					bm.z_index = 25
			_set_3d_hover_tile(cap_tid)
		)
		btn.mouse_exited.connect(func():
			cap_mat.set_shader_parameter("is_hovered", false)
			cap_btn.z_index = 0
			var tw := create_tween()
			tw.tween_property(cap_btn, "position:y", cap_by, 0.07)
			if cap_slot_idx < tile_slots.size():
				var bm = tile_slots[cap_slot_idx]["bookmark"]
				if bm != null and is_instance_valid(bm):
					bm.z_index = 0
			_set_3d_hover_tile(-1)
		)

		_replay_hand_layer.add_child(btn)
		x += 43.0

	var has_bookmarks := false
	if ai_valid and ai_kind == "self":
		has_bookmarks = _render_3d_ai_bookmarks(st, analysis, tile_slots)
	elif ai_valid and ai_kind == "claim":
		_render_3d_claim_bookmarks(st, analysis)
		var ctid := int(analysis.get("called_tile_id", -1))
		if ctid >= 0 and _replay_table_3d != null and is_instance_valid(_replay_table_3d):
			_replay_table_3d.highlight_tile_type(ctid >> 2)

	_replay_wait_panel.position = Vector2(104, 378 if has_bookmarks else 424)
	_update_3d_wait_helper(-1)

func _render_3d_ai_bookmarks(_st: Dictionary, analysis: Dictionary, tile_slots: Array[Dictionary]) -> bool:
	var cands: Array = analysis.get("candidates", [])
	if cands.is_empty() or tile_slots.is_empty():
		return false

	# Pick top candidate per tile_type, keeping rank 0 + high-probability candidates (prob >= 6%, max 4)
	var seen_types := {}
	var picks: Array[Dictionary] = []
	for cd in cands:
		var t := int(cd.get("tile_type", -1))
		if t < 0 or seen_types.has(t):
			continue
		seen_types[t] = true
		var prob := float(cd.get("prob", 0.0))
		if picks.is_empty() or (picks.size() < 4 and prob >= 0.06):
			picks.append(cd)
		if picks.size() >= 4:
			break

	var used_slots := {}
	var any_placed := false
	var act_d: Dictionary = analysis.get("actual", {})
	var act_tid := int(act_d.get("tile_id", -1))
	var act_type := int(act_d.get("tile_type", -1))
	var act_key := str(act_d.get("key", ""))
	var is_pending := bool(analysis.get("is_pending", false)) or act_d.is_empty()
	var grade := str(analysis.get("grade", "good"))
	var gcol := NeonStyle.NEON_CYAN if is_pending else _grade_color(grade)

	for i in range(picks.size()):
		var cd: Dictionary = picks[i]
		var t := int(cd.get("tile_type", -1))
		var pref_tid := int(cd.get("tile_id", -1))
		var slot_idx := -1
		for si in range(tile_slots.size()):
			if not used_slots.has(si) and int(tile_slots[si]["tid"]) == pref_tid:
				slot_idx = si
				break
		if slot_idx == -1:
			for si in range(tile_slots.size()):
				if not used_slots.has(si) and int(tile_slots[si]["type"]) == t:
					slot_idx = si
					break
		if slot_idx == -1:
			continue
		used_slots[slot_idx] = true
		any_placed = true

		var slot := tile_slots[slot_idx]
		var is_top := (i == 0)
		var act_name := str(cd.get("action", "discard"))
		var prob := float(cd.get("prob", 0.0))
		var is_actual_pick := (str(cd.get("key", "")) == act_key)

		var top_col := NeonStyle.NEON_AMBER if act_name == "riichi" else (NeonStyle.NEON_MAGENTA if act_name in ["ankan", "shouminkan"] else (NeonStyle.NEON_CYAN if is_top else Color("#4ea8de")))
		var body_col := Color("#231c0b", 0.96) if (is_top and act_name == "riichi") else (Color("#0d2536", 0.96) if is_top else Color("#111b2e", 0.94))
		var border_col := Color("#ffe694") if is_top else top_col
		var bw := 42 if is_top else 38
		var bh := 29 if is_top else 25

		var bm := Control.new()
		bm.position = Vector2(float(slot["x"]) + (44.0 - float(bw)) * 0.5, 48.0 + float(slot["base_y"]) - float(bh) + 2.0)
		bm.size = Vector2(bw, bh)
		bm.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var rib := TextureRect.new()
		rib.texture = NeonStyle.get_bookmark_tex(top_col, body_col, border_col, Vector2i(bw, bh))
		rib.set_anchors_preset(Control.PRESET_FULL_RECT)
		rib.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rib.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bm.add_child(rib)

		var tag_prefix := ""
		if act_name == "riichi":
			tag_prefix = "R" if I18n.current_locale == "en" else "立"
		elif act_name in ["ankan", "shouminkan"]:
			tag_prefix = "K" if I18n.current_locale == "en" else "杠"
		elif act_name == "kita":
			tag_prefix = "N" if I18n.current_locale == "en" else "北"
		var pct_str := NeonStyle.format_bookmark_pct(prob)
		var lbl := Label.new()
		lbl.text = "%s%s" % [tag_prefix, pct_str]
		lbl.position = Vector2(0, 2)
		lbl.size = Vector2(bw, bh - 7)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		NeonStyle.apply_label(lbl, 12, Color("#fff3b0") if is_top else (gcol if is_actual_pick else Color.WHITE))
		bm.add_child(lbl)

		slot["bookmark"] = bm
		_replay_bookmark_layer.add_child(bm)

	# Mark the player's actual played tile at the bottom edge of the tile
	var act_slot := -1
	if not is_pending:
		for si in range(tile_slots.size()):
			if int(tile_slots[si]["tid"]) == act_tid:
				act_slot = si
				break
		if act_slot == -1 and act_type >= 0:
			for si in range(tile_slots.size()):
				if int(tile_slots[si]["type"]) == act_type:
					act_slot = si
					break
	if act_slot >= 0:
		var aslot := tile_slots[act_slot]
		var bar := ColorRect.new()
		bar.color = gcol
		bar.position = Vector2(float(aslot["x"]) + 2.0, 48.0 + float(aslot["base_y"]) + 60.0)
		bar.size = Vector2(40, 4)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_replay_bookmark_layer.add_child(bar)

	return any_placed

func _render_3d_claim_bookmarks(_st: Dictionary, analysis: Dictionary) -> void:
	var aka := bool(analysis.get("aka", true))
	var cands: Array = analysis.get("candidates", [])
	var act_key := str(analysis.get("actual", {}).get("key", ""))
	var is_pending := bool(analysis.get("is_pending", false)) or act_key == ""
	var gcol := NeonStyle.NEON_CYAN if is_pending else _grade_color(str(analysis.get("grade", "good")))

	var show_cands: Array[Dictionary] = []
	var has_act := is_pending
	for i in range(mini(4, cands.size())):
		var cd: Dictionary = cands[i]
		if not is_pending and str(cd.get("key", "")) == act_key:
			has_act = true
		show_cands.append(cd)
	if not has_act:
		for i in range(4, cands.size()):
			if str(cands[i].get("key", "")) == act_key:
				show_cands.append(cands[i])
				break

	for idx in range(show_cands.size()):
		var cd: Dictionary = show_cands[idx]
		var is_top := (int(cd.get("rank_idx", idx)) == 0)
		var is_act := (not is_pending) and (str(cd.get("key", "")) == act_key)
		var prob := float(cd.get("prob", 0.0))
		var bcol := NeonStyle.NEON_CYAN if is_top else (gcol if is_act else Color("#334a70"))

		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", NeonStyle.panel(bcol, Color("#0c1426", 0.94), 2 if (is_top or is_act) else 1, 4))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(hb)

		var bm_ic := TextureRect.new()
		bm_ic.texture = NeonStyle.get_bookmark_tex(bcol, Color("#12233d"), Color.WHITE if is_top else bcol, Vector2i(12, 16))
		bm_ic.custom_minimum_size = Vector2(12, 16)
		bm_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bm_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		bm_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(bm_ic)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mark := " ★✓" if (is_top and is_act) else (" ★" if is_top else (" ●" if is_act else ""))
		lbl.text = "%s%s" % [_format_cand_label(cd, aka), mark]
		NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN if is_top else (gcol if is_act else NeonStyle.TEXT_MAIN))
		hb.add_child(lbl)

		var pl := Label.new()
		pl.text = NeonStyle.format_bookmark_pct(prob)
		NeonStyle.apply_label(pl, 12, Color("#fff3b0") if is_top else bcol)
		hb.add_child(pl)

		_replay_claim_bar.add_child(card)

func _update_3d_wait_helper(hover_discard_tid: int) -> void:
	if _replay_wait_panel == null or not is_instance_valid(_replay_wait_panel):
		return
	for c in _replay_wait_box.get_children():
		_replay_wait_box.remove_child(c)
		c.queue_free()
	_replay_wait_panel.visible = false

	if _last_st.is_empty() or not _last_st["round_result"].is_empty():
		return
	var pcount: int = int(_last_st["player_count"])
	var aka: bool = bool(_last_st["aka"])
	var pov_seat := _player_seat()
	if pov_seat < 0 or pov_seat >= pcount:
		return

	var raw_h: Array = _last_st["hands"][pov_seat]
	var melds_s: Array = _last_st["melds"][pov_seat]
	var m_cnt := melds_s.size()
	var target_len := 13 - 3 * m_cnt

	var h_ids: Array[int] = []
	for tid in raw_h:
		h_ids.append(int(tid))

	if hover_discard_tid >= 0:
		if not (hover_discard_tid in h_ids) or h_ids.size() != target_len + 1:
			return
		h_ids.erase(hover_discard_tid)
	elif h_ids.size() != target_len:
		return

	var waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(h_ids), m_cnt)
	if waits.is_empty():
		return

	var visible: Array[int] = []
	visible.resize(34)
	visible.fill(0)
	for ind in _last_st["dora_indicators"]:
		var it := int(ind) >> 2
		if it >= 0 and it < 34:
			visible[it] += 1
	for s in range(pcount):
		for d in _last_st["discards"][s]:
			if not bool(d.get("called", false)):
				var dt := int(d["tile_id"]) >> 2
				if dt >= 0 and dt < 34:
					visible[dt] += 1
		for m in _last_st["melds"][s]:
			for mt in m.get("tiles", []):
				var mtt := int(mt) >> 2
				if mtt >= 0 and mtt < 34:
					visible[mtt] += 1
		for kt in _last_st["kitas"][s]:
			var ktt := int(kt) >> 2
			if ktt >= 0 and ktt < 34:
				visible[ktt] += 1
	for htid in raw_h:
		var htt := int(htid) >> 2
		if htt >= 0 and htt < 34:
			visible[htt] += 1

	var lbl := Label.new()
	lbl.text = I18n.t("wait_hint") + ":"
	NeonStyle.apply_label(lbl, 12, Color.WHITE)
	_replay_wait_box.add_child(lbl)

	var dealer := int(_last_st["dealer"])
	var seat_w := (pov_seat - dealer + pcount) % pcount
	var riichi_flag := bool(_last_st["is_riichi"][pov_seat])
	var local_kitas: Array = _last_st["kitas"][pov_seat]
	var kuitan_flag := bool(_last_st.get("kuitan", true))

	for wt in waits:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(wt))
		icon.custom_minimum_size = Vector2(22, 31)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		item.add_child(icon)

		var test_tid: int = int(wt) * 4 + 1
		var test_h: Array[int] = h_ids.duplicate()
		test_h.append(test_tid)
		var ron_eval := HandEval.evaluate(test_h, melds_s, test_tid, {
			"is_tsumo": false,
			"seat_wind": seat_w,
			"round_wind": int(_last_st["round_wind"]),
			"is_riichi": riichi_flag,
			"is_double_riichi": false,
			"is_ippatsu": false,
			"is_haitei": false,
			"is_houtei": false,
			"is_rinshan": false,
			"is_chankan": false,
			"is_tenhou": false,
			"is_chiihou": false,
			"dora_indicators": [],
			"ura_dora_indicators": [],
			"kuitan_allowed": kuitan_flag,
			"aka_dora_enabled": aka,
			"is_sanma": (pcount == 3),
			"kita_tiles": local_kitas,
		})
		var has_ron_yaku := bool(ron_eval.get("valid", false))
		var cnt_lbl := Label.new()
		var left_txt := I18n.t("wait_left", {"n": maxi(0, 4 - visible[wt])})
		if not has_ron_yaku:
			icon.modulate = Color(0.74, 0.70, 0.76, 1.0)
			cnt_lbl.text = "%s[%s]" % [left_txt, I18n.t("no_yaku_warn")]
			NeonStyle.apply_label(cnt_lbl, 12, NeonStyle.NEON_CRIMSON)
		else:
			cnt_lbl.text = left_txt
			NeonStyle.apply_label(cnt_lbl, 12, Color.WHITE)
		item.add_child(cnt_lbl)
		_replay_wait_box.add_child(item)

	var rf_arr: Array = _last_st.get("riichi_furiten", [false, false, false, false])
	var tf_arr: Array = _last_st.get("temp_furiten", [false, false, false, false])
	var riichi_furi: bool = bool(rf_arr[pov_seat]) if pov_seat < rf_arr.size() else false
	var temp_furi: bool = bool(tf_arr[pov_seat]) if pov_seat < tf_arr.size() else false
	var is_furi := false
	if hover_discard_tid >= 0:
		is_furi = MatchEngine.is_post_discard_furiten(h_ids, m_cnt, _last_st["discards"][pov_seat], hover_discard_tid, riichi_furi)
	else:
		is_furi = temp_furi or MatchEngine.is_post_discard_furiten(h_ids, m_cnt, _last_st["discards"][pov_seat], -1, riichi_furi)
	if is_furi:
		var flbl := Label.new()
		flbl.text = "[%s]" % I18n.t("furiten_warn")
		NeonStyle.apply_label(flbl, 12, NeonStyle.NEON_CRIMSON)
		_replay_wait_box.add_child(flbl)

	_replay_wait_panel.visible = true
	_replay_wait_panel.reset_size()

func _sync_replay_round_result(st: Dictionary) -> void:
	if _replay_result_panel == null or not is_instance_valid(_replay_result_panel):
		return
	for c in _replay_result_panel.get_children():
		_replay_result_panel.remove_child(c)
		c.queue_free()
	var rr: Dictionary = st.get("round_result", {})
	if rr.is_empty():
		_replay_result_panel.visible = false
		_replay_result_peek_btn.visible = false
		_replay_result_collapsed = false
		return

	var rtype := str(rr.get("type", ""))
	var title_str := I18n.t("res_tsumo") if rtype == "tsumo" else (I18n.t("res_ron") if rtype == "ron" else I18n.t(str(rr.get("draw_reason_key", "res_draw"))))
	_replay_result_peek_btn.text = title_str
	if _replay_result_collapsed:
		_replay_result_panel.visible = false
		_replay_result_peek_btn.visible = true
		return

	_replay_result_peek_btn.visible = false
	_replay_result_panel.visible = true
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 4)
	_replay_result_panel.add_child(wrap)

	var top_bar := HBoxContainer.new()
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	wrap.add_child(top_bar)
	var hide_b := NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(24, 24), 12)
	hide_b.tooltip_text = I18n.t("menu_close")
	hide_b.pressed.connect(func():
		SfxManager.play("hover")
		_replay_result_collapsed = true
		_sync_replay_round_result(_last_st)
	)
	var xc := CenterContainer.new()
	xc.set_anchors_preset(Control.PRESET_FULL_RECT)
	xc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide_b.add_child(xc)
	var xic := TextureRect.new()
	xic.texture = NeonStyle.get_close_x_icon(NeonStyle.NEON_CYAN)
	xic.custom_minimum_size = Vector2(14, 14)
	xic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	xic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	xic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	xic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xc.add_child(xic)
	top_bar.add_child(hide_b)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_child(sc)
	var card := _build_settlement_card(st)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(card)

func _render_board() -> void:
	_update_playback_labels()
	_refresh_bookmark_btn()
	if _arena == null:
		return

	var st := _reconstruct_state(_cur_round_idx, _cur_step_idx)
	_last_st = st

	var analysis: Dictionary = {}
	if _ai_enabled:
		analysis = _analyzer.analyze_step(_cur_step_idx, _player_seat(), true)
		_render_ai_analysis(analysis)

	_sync_live_3d_view(st, analysis)
