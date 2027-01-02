extends Control
## Neon Mahjong Parlor — Playable 960x540 Hi-Bit Pixel Riichi Mahjong Table.
## Refined to closely match the Neon Mahjong Parlor concept art:
##   - Trapezoidal mahogany & dithered jade felt backdrop with cyan/amber neon bloom
##   - Beveled cyber-retro center compass with active turn indicators
##   - Centered-pivot symmetrical discard rivers with pixel drop shadows
##   - Strict 12px / 24px Ark Pixel typography for razor-sharp text

const TILE_SHADER := preload("res://assets/shaders/tile_glow.gdshader")

var engine: MatchEngine = MatchEngine.new()
var seat_chars: Array[CharacterProfile] = []
var difficulty: String = "normal"
var _local_seat: int = 0
var _is_lan_match: bool = false
var _is_lan_host: bool = false
var _is_lan_client: bool = false
var _is_training_mode: bool = false
var _training_ai_enabled: bool = false
var _training_reveal_hands: bool = false
var _training_show_wall: bool = false
var _undo_stack: Array[Dictionary] = []
var _live_analysis_sig: String = ""
var _live_analysis_cache: Dictionary = {}
var _training_bookmarks_placed: bool = false
var _client_snap_received: bool = false
var _client_action_sent: bool = false
var _client_self_actions: Dictionary = {}
var _client_legal_discards: Array[int] = []
var _client_claim_options: Dictionary = {}
var _client_furiten: bool = false
var _client_riichi_furiten: bool = false
var _client_visible_counts34: Array[int] = []
var _client_final_standings: Array[Dictionary] = []
var _client_washizu_turn_drawn_tid: int = -1

# Interaction state
var _riichi_arm_mode: bool = false
var _ai_timer: float = 0.0
var _busy_waiting: bool = false
var _hovered_tile_id: int = -1
var _bg_time: float = 0.0
var _round_stats_recorded: bool = false
var _match_stats_recorded: bool = false
var _match_replay_id: int = 0
var _manual_hand_order: Array[int] = []
var _seat_exprs: Array[String] = ["neutral", "neutral", "neutral", "neutral"]
var _mjai_bridge: MjaiBridge
var _mjai_waiting: bool = false
var _mjai_epoch: int = 0

# Scene layers
var _shake_root: Control
var _table_3d: Table3DView
var _dora_tray: PanelContainer
var _dora_lbl: Label
var _dora_box: HBoxContainer
var _dora_tile_entries: Array[Dictionary] = []
var _top_bar: HBoxContainer
var _btn_settings: Button
var _live_btn: Button
# Event counts include prior rounds. Only convert to a round-relative step on click.
var _live_target := -1
var _live_marks: Dictionary = {}

# Seat HUDs
var _seat_panels: Array[PanelContainer] = []
var _seat_avatars: Array[AnimatedPortrait] = []
var _seat_wind_lbls: Array[Label] = []
var _seat_name_lbls: Array[Label] = []
var _seat_normal_styles: Array[StyleBoxTexture] = []
var _seat_active_styles: Array[StyleBoxTexture] = []
var _seat_bubbles: Array[PanelContainer] = []
var _seat_bubble_lbls: Array[Label] = []
var _seat_bubble_timers: Array[float] = [0.0, 0.0, 0.0, 0.0]

# Dynamic 2D player hand & action overlays (table felt, compass, rivers, melds & opp hands live in _table_3d)
var _player_hand_layer: Control
const Motion = preload("res://src/motion/tile_motion.gd")
const Calls = preload("res://src/motion/call_motion.gd")
var _indicators: Array[int] = []
var _tray_aka := false
var _sound_index := 0
var motion_rate := 1.0
var _hand_buttons := {}
var _slide_pending := false

func _motion_speed() -> float:
	return motion_rate * (2.38 if Settings.ai_speed_fast else 1.0)

signal motion_landed

var _live_skin
var _rail_shift:=0
func _apply_theme(_quality:String="") -> void:
	if lab_mode: return
	if is_instance_valid(_opening): _opening.finish()
	var v=_table_3d._active_view
	var selected:=Settings.TABLE_THEMES.find(Settings.table_theme)
	if selected<=0:
		if is_instance_valid(_live_skin) and _live_skin.get_parent()==v:
			_table_3d._active_style=""
			_table_3d._apply_table_style(Settings.table_style)
		_live_skin=null
		_player_hand_layer.position.y=466
	else:
		if not is_instance_valid(_live_skin) or _live_skin.get_parent()!=v:
			_live_skin=load("res://src/ui/live_table_theme.gd").new()
			_live_skin.table=self
			_live_skin.board=_table_3d
			v.add_child(_live_skin)
		_live_skin.apply_choice(selected-1)
	_rail_shift=int(_player_hand_layer.position.y)-466
	_wait_helper_panel.position.y=(378 if _training_bookmarks_placed else 424)+_rail_shift

func _impact(point:Vector3=Vector3.ZERO) -> void:
	motion_landed.emit()
	_sound_index = (_sound_index + 1) % 5
	if is_instance_valid(_live_skin):
		_live_skin.land(point)
	else:
		SfxManager.play("snap" if Settings.crisp_discard else "clack", [1.0, 0.977, 1.023, 0.991, 1.012][_sound_index])
	if Settings.discard_shake_enabled:
		_vfx.trigger_shake(1.5, 0.06)

func _animate_play(seat: int, tid: int, sound: bool) -> void:
	var start := Vector2.ZERO
	if seat == _local_seat and _hand_buttons.has(tid):
		var btn: TextureButton = _hand_buttons[tid]
		start = _player_hand_layer.position + btn.position + btn.size * 0.5
		_slide_pending = true
	_refresh_all()
	_slide_pending = false
	var view = _table_3d._active_view
	if view._landing != null and view._landing_shadow != null:
		var vs := _logical_to_visual_seat(seat)
		var last: Dictionary = engine.discards[seat].back()
		var riichi := bool(last.get("is_riichi_tile", false))
		var quick := bool(last.get("is_tsumogiri", false)) and not riichi
		var speed := _motion_speed() * (1.18 if quick else 1.0)
		Motion.launch(view, view._landing, view._landing_shadow, vs, start, speed, _impact.bind(view._landing.position) if sound else Callable())
		if riichi:
			Calls.stick(view._compass_riichi_sticks[vs], vs, _motion_speed())
	elif sound:
		_impact()

var _wait_helper_panel: PanelContainer
var _wait_helper_box: HBoxContainer
var _action_bar: GridContainer
var _right_skip_button: Button
var _chi_picker_panel: PanelContainer
var _chi_picker_box: HBoxContainer

# Training mode overlays
var _train_badge: PanelContainer
var _train_badge_lbl: Label
var _train_bar: HBoxContainer
var _train_ai_btn: Button
var _train_undo_btn: Button
var _train_hands_btn: Button
var _train_wall_btn: Button
var _train_save_bm_btn: Button
var _train_bookmark_layer: Control
var _train_claim_bar: VBoxContainer
var _train_ai_panel: PanelContainer
var _train_ai_title_lbl: Label
var _train_ai_body: VBoxContainer
var _train_wall_panel: PanelContainer
var _train_wall_title_lbl: Label
var _train_wall_next_lbl: Label
var _train_wall_grid: GridContainer
var _train_wall_dead_row: HBoxContainer
var _train_wall_dead_row2: HBoxContainer

# Neon Brawl HUD & Interactive Modals (2v2 Dual Resonance / 1v1 Ten-Harada Duel)
var _brawl_hud: PanelContainer
var _brawl_blue_lbl: Label
var _brawl_red_lbl: Label
var _brawl_status_lbl: Label
var _brawl_action_btn: Button
var _brawl_modal_overlay: ColorRect

# Overlays
var _vfx: VfxOverlay
const Opening = preload("res://src/motion/opening.gd")
var _opening: Control
var _reveal: Control

func _deal_motion() -> void:
	if _hand_buttons.size() < 13: return
	if is_instance_valid(_opening): _opening.finish()
	_opening = Opening.new()
	add_child(_opening)
	_opening.begin(self)

func _ordinary_reveal() -> void:
	if is_instance_valid(_reveal) or _played_outage: return
	var data := Tide.make_data(engine,seat_chars)
	if data.is_empty() or data.tier == "yakuman": return
	_reveal = Outage.new()
	add_child(_reveal)
	_reveal.start(_table_3d._active_view,data,seat_chars[data.seat],motion_rate if lab_mode else 1.0,true)

const Tide = preload("res://src/motion/tide_bridge.gd")
const Outage = preload("res://src/motion/blackout.gd")
const TidePanel = preload("res://settlement/Result.tscn")
var _outage: Control
var _tide: Control
var _played_outage := false
var lab_mode := false
var recording := false
signal lab_next

func _clear_cinema() -> void:
	if is_instance_valid(_reveal):
		_reveal.finish()
		_reveal = null
	_played_outage = false
	if is_instance_valid(_outage):
		var old := _outage
		_outage = null
		old.finish()
	if is_instance_valid(_tide):
		_tide.hide()
		_tide.queue_free()
		_tide = null

func _start_outage() -> bool:
	if _played_outage: return true
	var winner := Tide.hero(engine.last_round_result)
	if winner.is_empty() or winner.eval.get("limit_key","") not in ["limit_yakuman","limit_double_yakuman"]:
		return false
	var d := Tide.make_data(engine,seat_chars)
	_played_outage = true
	_outage = Outage.new()
	_outage.recording = recording
	add_child(_outage)
	_outage.start(_table_3d._active_view,d,seat_chars[d.seat],motion_rate if lab_mode else 1.0)
	_outage.ended.connect(func():
		if _outage == null: return
		_outage = null
		if engine.phase == MatchEngine.Phase.ROUND_OVER:
			_busy_waiting = false
			_show_round_result()
	)
	return true

func _tide_result(next_btn: Button) -> void:
	var data := Tide.make_data(engine,seat_chars)
	if data.is_empty(): return
	if is_instance_valid(_tide):
		_tide.hide()
		_tide.queue_free()
	_tide = TidePanel.instantiate()
	_tide.recording = recording
	_tide.z_index = 190
	_result_overlay.add_child(_tide)
	if not _tide.set_result(data):
		_tide.queue_free()
		_tide = null
		return
	_tide.classic_requested.connect(_tide.hide)
	_tide.next_requested.connect(func():
		if not next_btn.disabled: next_btn.pressed.emit()
	)

var _result_overlay: Control
var _result_panel: PanelContainer
var _settings_overlay: SettingsModal

func _ready() -> void:
	theme = I18n.get_theme()
	I18n.locale_changed.connect(_on_locale_changed)
	if not Settings.tile_back_color_changed.is_connected(_on_tile_back_color_changed):
		Settings.tile_back_color_changed.connect(_on_tile_back_color_changed)

	_is_lan_match = GameSession.is_lan_match
	_is_lan_host = _is_lan_match and GameSession.is_lan_host
	_is_lan_client = _is_lan_match and not GameSession.is_lan_host
	_is_training_mode = (not _is_lan_match) and GameSession.is_training_mode
	if _is_training_mode:
		_training_ai_enabled = Settings.training_ai_enabled
		_training_reveal_hands = Settings.training_reveal_hands
		_training_show_wall = Settings.training_show_wall
	_local_seat = GameSession.local_seat if _is_lan_match else 0

	var has_bm_resume := (not _is_lan_match) and _is_training_mode and (not GameSession.pending_training_snapshot.is_empty())
	if has_bm_resume:
		_local_seat = GameSession.pending_training_local_seat
	seat_chars = GameSession.build_seat_characters()
	if has_bm_resume and not GameSession.pending_training_chars.is_empty():
		var bm_chars: Array = GameSession.pending_training_chars
		var pcount_bm := seat_chars.size()
		for i in range(mini(pcount_bm, bm_chars.size())):
			if typeof(bm_chars[i]) == TYPE_DICTIONARY:
				var cid := str(bm_chars[i].get("id", ""))
				if cid != "":
					var prof := CharacterRegistry.resolve_character(cid, Settings.get_character_skin(cid))
					if prof != null:
						seat_chars[i] = prof
	difficulty = GameSession.ai_difficulty

	if _is_lan_client:
		LanNetwork.net_snapshot_received.connect(_on_net_snapshot_received)
		LanNetwork.net_fx_event_received.connect(_on_net_fx_event_received)
	elif _is_lan_host:
		LanNetwork.net_client_action_received.connect(_on_net_client_action_received)
		LanNetwork.net_client_next_round_received.connect(_on_net_client_next_round_received)
		LanNetwork.net_peer_disconnected_takeover.connect(_on_net_peer_disconnected_takeover)

	_build_scene_tree()
	if not lab_mode:
		Settings.table_theme_changed.connect(_apply_theme)
		Settings.table_style_changed.connect(_apply_theme)
		_apply_theme()
	if _is_lan_client:
		var cfg := GameSession.build_rules_config()
		engine.rules = cfg
		engine.player_count = cfg.player_count
		engine.scores.resize(cfg.player_count)
		engine.scores.fill(cfg.starting_points)
		engine.hands = []; engine.melds = []; engine.discards = []; engine.kitas = []; engine.is_riichi = []
		for _i in range(cfg.player_count):
			engine.hands.append([]); engine.melds.append([]); engine.discards.append([]); engine.kitas.append([]); engine.is_riichi.append(false)
		engine.dead_wall = []
		engine.dead_wall.resize(14)
		engine.dead_wall.fill(-1)
		BgmManager.play_track("match", 0.5)
	elif has_bm_resume:
		_start_from_pending_bookmark()
	else:
		_start_new_match()
		if _is_lan_host:
			# Re-broadcast initial snapshot once clients finish scene transition
			get_tree().create_timer(0.45).timeout.connect(func():
				if is_instance_valid(self) and _is_lan_host:
					_broadcast_lan_snapshots()
			)

var _voice_draw_seat := -1
var _voice_draw_cycle := 0

func _exit_tree() -> void:
	_finish_live_bookmarks()
	SfxManager.clear_pending_voices()
	if _played_outage: BgmManager.power_cut(false)
	_mjai_epoch += 1
	_mjai_waiting = false
	if _mjai_bridge != null and is_instance_valid(_mjai_bridge):
		_mjai_bridge.close_all()
	if Settings != null and Settings.tile_back_color_changed.is_connected(_on_tile_back_color_changed):
		Settings.tile_back_color_changed.disconnect(_on_tile_back_color_changed)
	if LanNetwork != null:
		if LanNetwork.net_snapshot_received.is_connected(_on_net_snapshot_received):
			LanNetwork.net_snapshot_received.disconnect(_on_net_snapshot_received)
		if LanNetwork.net_fx_event_received.is_connected(_on_net_fx_event_received):
			LanNetwork.net_fx_event_received.disconnect(_on_net_fx_event_received)
		if LanNetwork.net_client_action_received.is_connected(_on_net_client_action_received):
			LanNetwork.net_client_action_received.disconnect(_on_net_client_action_received)
		if LanNetwork.net_client_next_round_received.is_connected(_on_net_client_next_round_received):
			LanNetwork.net_client_next_round_received.disconnect(_on_net_client_next_round_received)
		if LanNetwork.net_peer_disconnected_takeover.is_connected(_on_net_peer_disconnected_takeover):
			LanNetwork.net_peer_disconnected_takeover.disconnect(_on_net_peer_disconnected_takeover)

func _is_human_seat(s: int) -> bool:
	if not _is_lan_match:
		return s == _local_seat
	return s >= 0 and s < GameSession.lan_seat_is_human.size() and GameSession.lan_seat_is_human[s]

func _seat_display_name(s: int) -> String:
	if _is_lan_match and s >= 0 and s < GameSession.lan_seat_names.size() and GameSession.lan_seat_names[s] != "":
		return GameSession.lan_seat_names[s]
	if s >= 0 and s < seat_chars.size():
		return seat_chars[s].get_display_name()
	return "P%d" % (s + 1)

func _on_tile_back_color_changed(_color_id: String) -> void:
	# Hot-swap all 2D tiles instantaneously (3D tiles update simultaneously via Table3DView)
	_indicators.clear()
	_refresh_dora_tray()
	_refresh_player_hand()
	_update_wait_helper(_hovered_tile_id)
	if _is_training_mode and _training_show_wall:
		_refresh_training_wall_panel()

func _load_ui_tex(path: String) -> Texture2D:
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

func _logical_to_visual_seat(seat: int) -> int:
	if seat < 0:
		return -1
	var pcount := engine.player_count
	var rel := (seat - _local_seat + pcount) % pcount
	if pcount == 2:
		# 1v1 Duel maps local player to Bottom(0) and opponent to Top(2)
		return 0 if rel == 0 else 2
	if pcount == 3:
		# 3P Sanma maps seats to Bottom(0), Right(1), Left(3), hiding Top slot (2)
		return 0 if rel == 0 else (1 if rel == 1 else 3)
	return rel

func _start_new_match() -> void:
	_finish_live_bookmarks()
	_riichi_arm_mode = false
	_round_stats_recorded = false
	_match_stats_recorded = false
	_match_replay_id = int(Time.get_unix_time_from_system())
	_manual_hand_order.clear()
	_undo_stack.clear()
	_live_analysis_sig = ""
	_live_analysis_cache = {}
	_mjai_epoch += 1
	_mjai_waiting = false
	if _mjai_bridge != null:
		_mjai_bridge.reset_game()
	_clear_cinema()
	_result_overlay.visible = false
	var cfg := GameSession.build_rules_config()
	engine.start_match(cfg)
	if not lab_mode and _local_seat >= 0 and _local_seat < seat_chars.size():
		SfxManager.play_voice(seat_chars[_local_seat], "start")
	_update_dynamic_bgm()
	_refresh_all()
	_deal_motion()
	_schedule_next_step(0.87)

func _build_scene_tree() -> void:
	_shake_root = Control.new()
	_shake_root.size = Vector2(960, 540)
	add_child(_shake_root)

	# True 3D perspective Hi-Bit Mahjong Table (felt, rails, neon strips, 3D compass, rivers, melds, opp hands & walls)
	_table_3d = Table3DView.new()
	_shake_root.add_child(_table_3d)

	_build_dora_tray()
	_build_top_bar()
	_build_seat_huds()
	_build_ally_lens()

	# Player interactive hand container (14 flush standing tiles, 44x62 each)
	_player_hand_layer = Control.new()
	_player_hand_layer.position = Vector2(112, 466)
	_player_hand_layer.size = Vector2(624, 74)
	_shake_root.add_child(_player_hand_layer)

	# Tenpai wait helper tooltip bar (white highlight theme)
	_wait_helper_panel = PanelContainer.new()
	_wait_helper_panel.position = Vector2(104, 424)
	_wait_helper_panel.visible = false
	_wait_helper_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wait_helper_panel.add_theme_stylebox_override("panel", NeonStyle.panel(Color.WHITE, Color("#0b1222", 0.95), 2, 4))
	_shake_root.add_child(_wait_helper_panel)

	_wait_helper_box = HBoxContainer.new()
	_wait_helper_box.add_theme_constant_override("separation", 5)
	_wait_helper_panel.add_child(_wait_helper_box)

	# Bottom-Right Action Prompt Buttons
	_action_bar = GridContainer.new()
	_action_bar.columns = 2
	_action_bar.position = Vector2(746, 468)
	_action_bar.size = Vector2(206, 66)
	_action_bar.add_theme_constant_override("h_separation", 6)
	_action_bar.add_theme_constant_override("v_separation", 6)
	_shake_root.add_child(_action_bar)

	# Chi combo selector popup
	_chi_picker_panel = PanelContainer.new()
	_chi_picker_panel.position = Vector2(560, 412)
	_chi_picker_panel.visible = false
	_chi_picker_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0d1728", 0.96), 2, 6))
	_shake_root.add_child(_chi_picker_panel)
	_chi_picker_box = HBoxContainer.new()
	_chi_picker_box.add_theme_constant_override("separation", 8)
	_chi_picker_panel.add_child(_chi_picker_box)

	if _is_training_mode:
		_build_training_ui()
	if GameSession.brawl_mode != "":
		_build_brawl_ui()

	# VFX & Cut-in overlay
	_vfx = VfxOverlay.new()
	add_child(_vfx)
	_vfx.set_shake_target(_shake_root)

	# Round Result / Match End Overlay
	_result_overlay = ColorRect.new()
	_result_overlay.color = Color(0.03, 0.05, 0.10, 0.78)
	_result_overlay.size = Vector2(960, 540)
	_clear_cinema()
	_result_overlay.visible = false
	add_child(_result_overlay)

	_result_panel = PanelContainer.new()
	_result_panel.position = Vector2(100, 44)
	_result_panel.size = Vector2(760, 452)
	_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 12))
	_result_overlay.add_child(_result_panel)

	_mjai_bridge = MjaiBridge.new()
	add_child(_mjai_bridge)

# Fixed-size, nearest-filtered match art. Dynamic data remains in Godot labels.
func _match_art_style(file: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/match/" + file) as Texture2D
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	return sb

func _match_label(parent: Control, rect: Rect2, color: Color = Color.WHITE) -> Label:
	var lbl := Label.new()
	NeonStyle.apply_label(lbl, 12, color)
	lbl.position = rect.position
	lbl.size = rect.size
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lbl)
	return lbl

func _build_dora_tray() -> void:
	_dora_tray = PanelContainer.new()
	_dora_tray.position = Vector2(10, 8)
	_dora_tray.size = Vector2(174, 76)
	_dora_tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_dora_tray.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dora_tray.add_theme_stylebox_override("panel", _match_art_style("dora_frame.png"))
	_shake_root.add_child(_dora_tray)
	var content := Control.new()
	content.custom_minimum_size = Vector2(174, 76)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dora_tray.add_child(content)
	_dora_lbl = _match_label(content, Rect2(22, 4, 130, 19), Color("#ffe0a1"))
	_dora_lbl.add_theme_font_size_override("font_size", 14)
	_dora_box = HBoxContainer.new()
	_dora_box.position = Vector2(12, 26)
	_dora_box.size = Vector2(150, 36)
	_dora_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_dora_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dora_box.add_theme_constant_override("separation", 3)
	content.add_child(_dora_box)

func _build_top_bar() -> void:
	_top_bar = HBoxContainer.new()
	_top_bar.position = Vector2(914, 8)
	_top_bar.size = Vector2(36, 36)
	_top_bar.alignment = BoxContainer.ALIGNMENT_END
	_shake_root.add_child(_top_bar)

	# Keep the gear anchored, including in training and brawl with their own HUDs.
	if not (lab_mode or recording or _is_training_mode or _is_lan_client):
		_live_btn = NeonStyle.make_button("", Color("#8698b5"), Vector2(36, 36), 12)
		_live_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_live_btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_live_btn.pressed.connect(_toggle_live_bookmark)
		_live_btn.hide()
		_top_bar.add_theme_constant_override("separation", 4)
		_top_bar.add_child(_live_btn)

	# Identical 36x36 steel-blue square settings button as TitleScreen (P1).
	_btn_settings = NeonStyle.make_button("", Color("#8698b5"), Vector2(36, 36), 12)
	_btn_settings.pressed.connect(func():
		SfxManager.play("hover")
		_open_settings_overlay()
	)
	var gear_icon := TextureRect.new()
	gear_icon.texture = NeonStyle.get_gear_icon(Color("#b8c8df"))
	gear_icon.set_anchors_preset(Control.PRESET_CENTER)
	gear_icon.custom_minimum_size = Vector2(24, 24)
	gear_icon.size = Vector2(24, 24)
	gear_icon.position = Vector2(-12, -12)
	gear_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gear_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gear_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	gear_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_btn_settings.add_child(gear_icon)
	_top_bar.add_child(_btn_settings)

func _build_seat_huds() -> void:
	# Unified 96x100 frame for all 4 seats (including top/opposite), with wind overlapping the portrait corner & clean centered name.
	var rects := [
		Rect2(6, 360, 96, 100),
		Rect2(858, 166, 96, 100),
		Rect2(432, 0, 96, 100),
		Rect2(6, 166, 96, 100),
	]
	var kinds := ["self", "right", "top", "left"]
	var bubble_pos := [
		Vector2(106, 376), Vector2(674, 180),
		Vector2(534, 14), Vector2(106, 180),
	]
	_seat_panels.clear()
	_seat_avatars.clear()
	_seat_wind_lbls.clear()
	_seat_name_lbls.clear()
	_seat_normal_styles.clear()
	_seat_active_styles.clear()
	_seat_bubbles.clear()
	_seat_bubble_lbls.clear()

	for s in range(4):
		var prof := seat_chars[s % seat_chars.size()]
		var kind: String = kinds[s]
		var normal_style := _match_art_style("seat_%s_normal.png" % kind)
		var active_style := _match_art_style("seat_%s_active.png" % kind)
		_seat_normal_styles.append(normal_style)
		_seat_active_styles.append(active_style)
		var pnl := PanelContainer.new()
		pnl.position = rects[s].position
		pnl.size = rects[s].size
		pnl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pnl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		pnl.add_theme_stylebox_override("panel", normal_style)
		_shake_root.add_child(pnl)
		_seat_panels.append(pnl)
		var content := Control.new()
		content.custom_minimum_size = rects[s].size
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pnl.add_child(content)

		var avatar_rect := Rect2(20, 13, 56, 56)
		var portrait_clip := Control.new()
		portrait_clip.position = avatar_rect.position
		portrait_clip.size = avatar_rect.size
		portrait_clip.clip_contents = true
		portrait_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(portrait_clip)
		var av := AnimatedPortrait.new()
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.setup(prof, "avatar")
		av.position = Vector2.ZERO
		av.size = avatar_rect.size
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		portrait_clip.add_child(av)
		_seat_avatars.append(av)

		var avatar_border := TextureRect.new()
		avatar_border.texture = preload("res://assets/ui/match/portrait_chamfer_overlay.png")
		avatar_border.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar_border.stretch_mode = TextureRect.STRETCH_SCALE
		avatar_border.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		avatar_border.position = Vector2(18, 11)
		avatar_border.size = Vector2(60, 60)
		avatar_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(avatar_border)

		# Brown chamfered octagon wind badge hugging and overlapping the portrait's top-right corner.
		var wbadge := TextureRect.new()
		wbadge.texture = preload("res://assets/ui/match/wind_badge.png")
		wbadge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wbadge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		wbadge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		wbadge.position = Vector2(65, 10)
		wbadge.size = Vector2(19, 19)
		wbadge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(wbadge)

		# Optical centering inside 19x19 octagon (11x11 glyph ink sits slightly down-left inside 12px advance).
		var wlbl := _match_label(wbadge, Rect2(1, -2, 19, 19), NeonStyle.NEON_CYAN)
		wlbl.add_theme_font_size_override("font_size", 12)
		wlbl.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		wlbl.add_theme_constant_override("outline_size", 0)
		wlbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_seat_wind_lbls.append(wlbl)

		var nlbl := _match_label(content, Rect2(11, 68, 74, 18), Color.WHITE)
		_seat_name_lbls.append(nlbl)

		# Character Speech Bubble
		var bp := PanelContainer.new()
		bp.position = bubble_pos[s]
		bp.visible = false
		bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bp.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b1222", 0.96), 2, 5))
		_shake_root.add_child(bp)
		var bl := Label.new()
		NeonStyle.apply_label(bl, 12, Color.WHITE)
		bp.add_child(bl)
		_seat_bubbles.append(bp)
		_seat_bubble_lbls.append(bl)

func _build_settings_overlay() -> void:
	_settings_overlay = SettingsModal.new()
	_settings_overlay.in_match_mode = true
	_settings_overlay.z_index = 120
	_settings_overlay.assist_option_changed.connect(func(cid: String):
		if cid == "helper":
			_update_wait_helper(-1)
		elif cid == "auto_sort":
			_refresh_player_hand()
		_refresh_top_bar()
	)
	_settings_overlay.exit_match_requested.connect(func():
		if _is_lan_match:
			LanNetwork.leave_room()
			GameSession.is_lan_match = false
		SceneTransition.transition_to("res://src/scenes/title_screen.tscn", NeonStyle.NEON_CYAN)
	)
	_settings_overlay.modal_closed.connect(func():
		_try_auto_human_action()
	)
	add_child(_settings_overlay)

func _ensure_settings_overlay() -> void:
	if _settings_overlay == null or not is_instance_valid(_settings_overlay):
		_build_settings_overlay()

func _open_settings_overlay() -> void:
	_ensure_settings_overlay()
	_settings_overlay.open_modal()

func _process(delta: float) -> void:
	_bg_time += delta
	_update_ally_lens()

	for s in range(4):
		if _seat_bubble_timers[s] > 0.0:
			_seat_bubble_timers[s] -= delta
			if _seat_bubble_timers[s] <= 0.0:
				_seat_bubbles[s].visible = false

	if not lab_mode and _busy_waiting and not _mjai_waiting and not _result_overlay.visible and not _is_lan_client:
		_ai_timer -= delta
		if _ai_timer <= 0.0:
			_busy_waiting = false
			_step_game_loop()

func _update_dynamic_bgm() -> void:
	## Calm -> Intense dynamic BGM pacing (similar to 欢乐斗地主):
	##   Early/Mid round: calm smooth parlor Lo-Fi ("match")
	##   Climax (Riichi declared, <= 20 tiles left, or All-Last): intense arcade ("riichi")
	var any_riichi := false
	for s in range(mini(engine.player_count, engine.is_riichi.size())):
		if engine.is_riichi[s]:
			any_riichi = true
			break
	var low_wall := engine.get_wall_remaining() <= 20
	var is_all_last := (
		not (engine.rules.match_mode in ["single", "4p_single", "3p_single"])
		and engine.round_wind == engine.rules.max_round_wind()
		and engine.round_index == engine.rules.max_rounds_in_wind() - 1
	)
	if any_riichi or low_wall or is_all_last:
		BgmManager.play_track("riichi", 0.45)
	else:
		BgmManager.play_track("match", 0.55)

func _schedule_next_step(delay_normal: float = 0.28) -> void:
	_ai_timer = delay_normal * (0.42 if Settings.ai_speed_fast else 1.0)
	_busy_waiting = true

func _try_auto_human_action() -> bool:
	if _is_lan_client:
		if _client_action_sent:
			return false
		if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
			if Settings.auto_win_enabled and bool(_client_self_actions.get("can_tsumo", false)):
				_submit_local_self_action({"action": "tsumo"})
				return true
			if Settings.auto_tsumogiri_enabled and engine.drawn_tile_id != -1 and (not bool(_client_self_actions.get("can_tsumo", false))) and (engine.drawn_tile_id in _client_legal_discards):
				_submit_local_self_action({"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false})
				return true
		elif engine.phase == MatchEngine.Phase.WAIT_CLAIMS and bool(_client_claim_options.get("has_any", false)):
			if Settings.auto_win_enabled and bool(_client_claim_options.get("can_ron", false)):
				_submit_local_claim({"type": "ron"})
				return true
			if Settings.no_call_enabled and not bool(_client_claim_options.get("can_ron", false)):
				_submit_local_claim({"type": "skip"})
				return true
		return false

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat and _is_human_seat(_local_seat):
		var acts := engine.get_self_actions(_local_seat)
		if Settings.auto_win_enabled and bool(acts.get("can_tsumo", false)):
			_apply_authoritative_self_action(_local_seat, {"action": "tsumo"})
			return true
		if Settings.auto_tsumogiri_enabled and engine.drawn_tile_id != -1 and (not bool(acts.get("can_tsumo", false))):
			var legals := engine.get_legal_discards(_local_seat)
			if engine.drawn_tile_id in legals:
				_apply_authoritative_self_action(_local_seat, {"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": false})
				return true
	elif engine.phase == MatchEngine.Phase.WAIT_CLAIMS and _is_human_seat(_local_seat) and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat):
		var opts := engine.get_claim_options(_local_seat)
		if Settings.auto_win_enabled and bool(opts.get("can_ron", false)):
			_apply_authoritative_claim(_local_seat, {"type": "ron"})
			return true
		if Settings.no_call_enabled and not bool(opts.get("can_ron", false)):
			_apply_authoritative_claim(_local_seat, {"type": "skip"})
			return true
	return false

func _step_game_loop() -> void:
	if _is_lan_client:
		return
	if engine.phase == MatchEngine.Phase.ROUND_OVER:
		_show_round_result()
		if _is_lan_host:
			_broadcast_lan_snapshots()
		return
	if engine.phase == MatchEngine.Phase.MATCH_OVER:
		_show_match_end()
		if _is_lan_host:
			_broadcast_lan_snapshots()
		return

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
		var s := engine.turn_seat
		if _is_human_seat(s):
			if _try_auto_human_action():
				return
			var acts := engine.get_self_actions(s)
			if engine.is_riichi[s] and (not acts["can_tsumo"]) and acts["ankan_types"].is_empty() and acts["kita_tiles"].is_empty():
				_execute_discard_with_fx(s, engine.drawn_tile_id, false)
			else:
				_refresh_all()
			return
		else:
			if _mjai_bridge != null and _mjai_bridge.is_seat_enabled(engine, s, _local_seat):
				_mjai_waiting = true
				var cap_epoch := _mjai_epoch
				var cap_seat: int = int(s)
				_mjai_bridge.request_self_action(engine, cap_seat, func(mjai_act: Dictionary):
					if not is_instance_valid(self) or _mjai_epoch != cap_epoch:
						return
					_mjai_waiting = false
					if engine.phase != MatchEngine.Phase.WAIT_SELF_ACTION or engine.turn_seat != cap_seat:
						return
					var act := mjai_act if not mjai_act.is_empty() else AiPlayer.choose_self_action(engine, cap_seat, difficulty, seat_chars[cap_seat].ai_profile)
					_perform_ai_self_action(cap_seat, act)
				)
				return
			var act := AiPlayer.choose_self_action(engine, s, difficulty, seat_chars[s].ai_profile)
			_perform_ai_self_action(s, act)
			return

	if engine.phase == MatchEngine.Phase.DUEL_B_GUESS:
		var def_seat := engine.duel_defender
		if _is_human_seat(def_seat):
			_refresh_all()
			if not _brawl_modal_overlay.visible:
				_open_duel_b_guess_modal()
			return
		else:
			var ai_g := AiPlayer.choose_duel_b_guess(engine, def_seat)
			_apply_authoritative_duel_b_guess(def_seat, ai_g)
			return

	if engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
		var pending := engine.pending_claim_seats.duplicate()
		var any_human_pending := false
		for s in pending:
			if _is_human_seat(s) and not engine.submitted_claims.has(s):
				any_human_pending = true
		for s in pending:
			if _is_human_seat(s) or engine.submitted_claims.has(s):
				continue
			if _mjai_bridge != null and _mjai_bridge.is_seat_enabled(engine, s, _local_seat):
				_mjai_waiting = true
				var cap_epoch := _mjai_epoch
				var cap_seat: int = int(s)
				var cap_human_pending := any_human_pending
				_mjai_bridge.request_claim_action(engine, cap_seat, func(mjai_cl: Dictionary):
					if not is_instance_valid(self) or _mjai_epoch != cap_epoch:
						return
					_mjai_waiting = false
					if engine.phase != MatchEngine.Phase.WAIT_CLAIMS or engine.submitted_claims.has(cap_seat):
						return
					var cl := mjai_cl if not mjai_cl.is_empty() else AiPlayer.choose_claim_action(engine, cap_seat, difficulty, seat_chars[cap_seat].ai_profile)
					var ctype: String = str(cl.get("type", "skip"))
					engine.submit_claim(cap_seat, cl)
					if ctype != "skip" and ctype != "ron" and not cap_human_pending:
						_announce_call_fx(cap_seat, ctype)
					_step_game_loop()
				)
				return
			var cl := AiPlayer.choose_claim_action(engine, s, difficulty, seat_chars[s].ai_profile)
			var ctype: String = str(cl.get("type", "skip"))
			engine.submit_claim(s, cl)
			if ctype != "skip" and ctype != "ron" and not any_human_pending:
				_announce_call_fx(s, ctype)

		if engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
			if _try_auto_human_action():
				return
			for s in engine.pending_claim_seats:
				if _is_human_seat(s) and not engine.submitted_claims.has(s):
					_refresh_all()
					return

		if _handle_blood_win_if_any():
			_refresh_all()
			_schedule_next_step(1.05)
			return

		if engine.phase == MatchEngine.Phase.ROUND_OVER and str(engine.last_round_result.get("type", "")) == "ron":
			var winners: Array = engine.last_round_result.get("winners", [])
			if not winners.is_empty():
				_announce_win_fx(int(winners[0]["seat"]), "ron")
			_refresh_all()
			_schedule_next_step(1.05)
			return

		_refresh_all()
		_schedule_next_step(0.32)

func _handle_blood_win_if_any() -> bool:
	var bw := engine.consume_blood_win()
	if bw.is_empty():
		return false
	var wtype := str(bw.get("win_type", "ron"))
	var seats_won: Array = bw.get("seats", [int(bw.get("seat", 0))])
	if not seats_won.is_empty():
		_announce_win_fx(int(seats_won[0]), wtype)
	for ws_v in seats_won:
		var ws := int(ws_v)
		var w_order := 1
		for bi in range(engine.brawl_round_wins.size()):
			if int(engine.brawl_round_wins[bi].get("seat", -1)) == ws:
				w_order = bi + 1
				break
		_show_bubble(ws, I18n.t("brawl_blood_won_banner", {"idx": w_order}))
	return true

func _perform_ai_self_action(seat: int, act: Dictionary) -> void:
	match act["action"]:
		"tsumo":
			engine.do_tsumo(seat)
			if not _handle_blood_win_if_any():
				_announce_win_fx(seat, "tsumo")
			_refresh_all()
			_schedule_next_step(1.05)
		"ankan":
			_announce_call_fx(seat, "kan")
			engine.do_ankan(seat, int(act["tile_type"]))
			_refresh_all()
			_schedule_next_step(0.45)
		"shouminkan":
			_announce_call_fx(seat, "kan")
			engine.do_shouminkan(seat, int(act["tile_id"]))
			_refresh_all()
			_schedule_next_step(0.45)
		"kita":
			_announce_call_fx(seat, "kita")
			engine.do_kita(seat, int(act["tile_id"]))
			_refresh_all()
			_schedule_next_step(0.42)
		"kyuushu":
			engine.do_kyuushu_draw(seat)
			_refresh_all()
			_schedule_next_step(0.5)
		_:
			_execute_discard_with_fx(seat, int(act["tile_id"]), bool(act.get("riichi", false)))

func _riichi_portrait(prof: CharacterProfile) -> void:
	# Keep the middle of the board visible until the stick is on the felt.
	var speed := _motion_speed()
	var tw := create_tween().set_speed_scale(speed)
	tw.tween_interval(0.46)
	tw.tween_callback(func():
		_vfx.show_cutin(prof, I18n.t("act_riichi") + "!", prof.get_line("riichi"), 0.52 / speed)
	)

func _execute_discard_with_fx(seat: int, tile_id: int, declare_riichi: bool) -> void:
	_riichi_arm_mode = false
	_chi_picker_panel.visible = false
	_wait_helper_panel.visible = false

	var ok := engine.do_discard(seat, tile_id, declare_riichi)
	if not ok:
		return

	if declare_riichi:
		SfxManager.play("riichi")
		_update_dynamic_bgm()
		var prof := seat_chars[seat]
		SfxManager.play_voice(prof, "riichi")
		_bounce_seat_hud(seat)
		_show_bubble(seat, prof.get_line("riichi"))
		_riichi_portrait(prof)
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "riichi", "seat": seat})
		_animate_play(seat, tile_id, true)
		_schedule_next_step(1.00)
	else:
		_update_dynamic_bgm()
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "clack", "seat": seat, "snapshot_sound": true})
		_animate_play(seat, tile_id, true)
		if engine.phase == MatchEngine.Phase.DUEL_B_GUESS:
			var atk_prof := seat_chars[seat]
			SfxManager.play("riichi")
			SfxManager.play_voice(atk_prof, "riichi")
			_bounce_seat_hud(seat)
			_show_bubble(seat, I18n.t("brawl_stage_b"))
			_vfx.show_cutin(atk_prof, I18n.t("brawl_stage_b"), I18n.t("brawl_duel_sub"), 0.95)
			if _is_lan_host:
				LanNetwork.broadcast_fx_event({"type": "duel_stage_b", "seat": seat})
			_schedule_next_step(1.05)
		else:
			_schedule_next_step(0.24)

func _announce_call_fx(seat: int, ctype: String) -> void:
	if _is_lan_host:
		LanNetwork.broadcast_fx_event({"type": "call", "seat": seat, "call_type": ctype})
	SfxManager.play("call")
	var prof := seat_chars[seat]
	var key := "act_ron"
	var line_key := "ron"
	var col := prof.accent_color
	match ctype:
		"pon":
			key = "act_pon"; line_key = "pon"; col = NeonStyle.NEON_CYAN
		"chi":
			key = "act_chi"; line_key = "chi"; col = NeonStyle.NEON_GREEN
		"kan", "daiminkan":
			key = "act_kan"; line_key = "kan"; col = NeonStyle.NEON_MAGENTA
		"kita":
			key = "act_kita"; line_key = "kita"; col = NeonStyle.NEON_CYAN
		"ron":
			_announce_win_fx(seat, "ron")
			return
	SfxManager.play_voice(prof, line_key)
	_bounce_seat_hud(seat)
	_show_bubble(seat, prof.get_line(line_key) if ctype != "kita" else I18n.t("act_kita") + "!")
	var anchors: Array[Vector2] = [Vector2(480, 380), Vector2(720, 235), Vector2(480, 120), Vector2(240, 235)]
	var vs := _logical_to_visual_seat(seat)
	var seat_anchor: Vector2 = anchors[vs if vs >= 0 else 0]
	_vfx.show_call_banner(I18n.t(key) + "!", col, seat_anchor)
	_vfx.spawn_themed_burst(seat_anchor, prof.vfx_theme, col, prof.secondary_color, 22, 135.0)
	_vfx.trigger_shake(3.0, 0.12)

func _announce_win_fx(seat: int, wtype: String) -> void:
	if _is_lan_host:
		LanNetwork.broadcast_fx_event({"type": "win", "seat": seat, "win_type": wtype, "outage": Tide.hero(engine.last_round_result).get("eval",{}).get("limit_key","") in ["limit_yakuman","limit_double_yakuman"]})
	if _start_outage(): return
	_ordinary_reveal()
	var rres := engine.last_round_result
	if str(rres.get("type", "")) == "duel_counter":
		var cseat := int(rres.get("counter_seat", seat))
		var bseat := int(rres.get("blocked_seat", 1 - cseat))
		var cprof := seat_chars[cseat]
		SfxManager.play("yakuman")
		SfxManager.play_voice(cprof, "ron")
		_bounce_seat_hud(cseat)
		var ptid := int(rres.get("win_tile", 0))
		var tname := MahjongTile.code_of(ptid, engine.rules.aka_dora_enabled)
		_vfx.show_cutin(cprof, I18n.t("brawl_counter_banner"), I18n.t("brawl_counter_desc", {"tile": tname, "pts": int(rres.get("bounty", 8000))}), 1.25, I18n.t("brawl_counter_banner"), true)
		_show_bubble(bseat, seat_chars[bseat].get_line("deal_in"))
		return
	var prof := seat_chars[seat]
	var rank_badge := ""
	var is_grand := false
	var is_yakuman := false
	var winners_list: Array = rres.get("winners", []) if not rres.is_empty() else engine.brawl_round_wins
	for w in winners_list:
		if int(w["seat"]) == seat:
			var lk := str(w["eval"].get("limit_key", ""))
			if lk != "":
				rank_badge = I18n.t(lk) + "!"
				is_grand = true
				if lk == "limit_yakuman" or lk == "limit_double_yakuman":
					is_yakuman = true

	SfxManager.play("yakuman" if is_yakuman else "win")
	SfxManager.play_voice(prof, wtype)
	_bounce_seat_hud(seat)

	var loser_seat: int = int(rres.get("loser_seat", -1))
	if loser_seat >= 0 and loser_seat < engine.player_count and loser_seat != seat:
		_show_bubble(loser_seat, seat_chars[loser_seat].get_line("deal_in"))

	var headline := (I18n.t("act_tsumo") if wtype == "tsumo" else I18n.t("act_ron")) + "!"
	_show_bubble(seat, prof.get_line(wtype))
	_vfx.show_cutin(prof, headline, prof.get_line(wtype), 1.15 if is_grand else 0.95, rank_badge, is_grand)

func _bounce_seat_hud(seat: int) -> void:
	var vs := _logical_to_visual_seat(seat)
	if vs < 0 or vs >= _seat_panels.size():
		return
	var pnl := _seat_panels[vs]
	pnl.pivot_offset = pnl.size * 0.5
	pnl.scale = Vector2(1.14, 1.14)
	var tw := create_tween()
	tw.tween_property(pnl, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _show_bubble(seat: int, text: String) -> void:
	if text == "":
		return
	var vs := _logical_to_visual_seat(seat)
	if vs < 0 or vs >= _seat_bubbles.size():
		return
	var bp := _seat_bubbles[vs]
	_seat_bubble_lbls[vs].text = text
	bp.visible = true
	bp.scale = Vector2(0.75, 0.75)
	var tw := create_tween()
	tw.tween_property(bp, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_seat_bubble_timers[vs] = 2.8

func _on_locale_changed(_code: String) -> void:
	theme = I18n.get_theme()
	_refresh_all()
	if _result_overlay.visible:
		if engine.phase == MatchEngine.Phase.MATCH_OVER:
			_show_match_end()
		else:
			_show_round_result()

# ==================== UI RENDERING ====================

func _refresh_all() -> void:
	_refresh_top_bar()
	_refresh_dora_tray()
	_sync_table_3d()
	_refresh_seat_huds()
	_refresh_player_hand()
	_slide_pending = false
	_refresh_action_buttons()
	if _is_training_mode:
		_refresh_training_controls()
		_refresh_training_wall_panel()
	if engine.rules.is_brawl():
		_refresh_brawl_hud()
	if _is_lan_host:
		_broadcast_lan_snapshots()

func _refresh_top_bar() -> void:
	_refresh_live_bookmark()
	if _btn_settings != null:
		_btn_settings.tooltip_text = I18n.t("menu_settings")
	if _is_training_mode:
		_refresh_training_controls()

func _refresh_dora_tray() -> void:
	_dora_lbl.text = I18n.t("dora_label")
	var inds := engine.get_dora_indicators()
	if inds == _indicators and _tray_aka == engine.rules.aka_dora_enabled and _dora_box.get_child_count() == 5:
		return
	var reveal := not _indicators.is_empty() and inds.size() == _indicators.size()+1 and inds.slice(0,_indicators.size()) == _indicators
	_indicators = inds.duplicate()
	_tray_aka = engine.rules.aka_dora_enabled
	for c in _dora_box.get_children():
		_dora_box.remove_child(c)
		c.queue_free()
	_dora_tile_entries.clear()
	for i in range(5):
		var slot := Control.new()
		slot.custom_minimum_size = Vector2(26, 36)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_dora_box.add_child(slot)
		var tr := TextureRect.new()
		tr.size = slot.custom_minimum_size
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(tr)
		tr.texture = TileAtlas.get_hand_tex_by_code("back")
		if i < inds.size():
			var face := TileAtlas.get_hand_tex(inds[i], engine.rules.aka_dora_enabled)
			if reveal and i == inds.size()-1:
				Calls.flip(tr, face, _motion_speed())
			else:
				tr.texture = face
			_dora_tile_entries.append({"rect": tr, "type": int(inds[i]) >> 2})

func _highlight_dora_tray(tile_type: int) -> void:
	for entry in _dora_tile_entries:
		var r: TextureRect = entry["rect"]
		if not is_instance_valid(r):
			continue
		var matched: bool = (tile_type >= 0 and int(entry["type"]) == tile_type)
		r.modulate = Color(1.22, 1.22, 1.22, 1.0) if matched else Color.WHITE

func _sync_table_3d() -> void:
	if _table_3d == null:
		return
	var wind_str := I18n.t("wind_%d" % engine.round_wind)
	var round_title := I18n.t("round_fmt", {"wind": wind_str, "num": engine.round_index + 1})

	# Map logical seats -> visual slots 0(Bottom), 1(Right), 2(Top), 3(Left)
	var scores_v: Array[int] = [0, 0, 0, 0]
	var riichi_v: Array[bool] = [false, false, false, false]
	var counts_v: Array[int] = [0, 0, 0, 0]
	var opp_hands_v: Array = [[], [], [], []]
	var discards_v: Array = [[], [], [], []]
	var melds_v: Array = [[], [], [], []]

	var pcount := engine.player_count
	var washizu_drawn_vs := -1
	var washizu_drawn_tid := -1
	for s in range(pcount):
		var vs := _logical_to_visual_seat(s)
		scores_v[vs] = engine.team_scores[engine.rules.team_of(s)] if engine.rules.is_dual_2v2() else engine.scores[s]
		riichi_v[vs] = engine.is_riichi[s]
		counts_v[vs] = engine.hands[s].size()
		var reveal_this := (_is_training_mode and _training_reveal_hands and s != _local_seat) or (engine.rules.is_teammate(s, _local_seat))
		var blood_won := engine.rules.is_blood_battle() and s < engine.brawl_won_seats.size() and engine.brawl_won_seats[s] and s != _local_seat
		if reveal_this:
			var oh: Array[int] = []
			for htid in engine.hands[s]:
				oh.append(int(htid))
			var dt_opp := (_net_ally_draw if _is_lan_client and engine.rules.is_teammate(s, _local_seat) else engine.drawn_tile_id) if (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == s) else -1
			if dt_opp >= 0 and (dt_opp in oh):
				oh.erase(dt_opp)
				MahjongTile.sort_ids(oh)
				oh.append(dt_opp)
			else:
				MahjongTile.sort_ids(oh)
			opp_hands_v[vs] = oh
		elif blood_won:
			var won_hand: Array[int] = []
			for rw in engine.brawl_round_wins:
				if int(rw.get("seat", -1)) == s:
					for htid in rw.get("hand", []):
						won_hand.append(int(htid))
					break
			if won_hand.is_empty():
				for htid in engine.hands[s]:
					won_hand.append(int(htid))
			MahjongTile.sort_ids(won_hand)
			counts_v[vs] = won_hand.size()
			opp_hands_v[vs] = won_hand
		elif engine.rules.is_washizu() and s != _local_seat:
			if _is_lan_client:
				var wh_c: Array[int] = []
				for htid in engine.hands[s]:
					wh_c.append(int(htid))
				opp_hands_v[vs] = wh_c
				if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == s:
					washizu_drawn_vs = vs
					washizu_drawn_tid = _client_washizu_turn_drawn_tid
			else:
				var dt_w := engine.drawn_tile_id if (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == s) else -1
				var wpool: Array[int] = []
				var skipped_w := false
				for htid in engine.hands[s]:
					var ti := int(htid)
					if dt_w >= 0 and ti == dt_w and not skipped_w:
						skipped_w = true
						continue
					wpool.append(ti)
				MahjongTile.sort_ids(wpool)
				var wh: Array[int] = []
				for ti in wpool:
					wh.append(ti if RulesConfig.is_glass_tile(ti) else -1)
				if dt_w >= 0 and skipped_w:
					var w_is_glass := RulesConfig.is_glass_tile(dt_w)
					wh.append(dt_w if w_is_glass else -1)
					washizu_drawn_vs = vs
					washizu_drawn_tid = dt_w if w_is_glass else -2
				opp_hands_v[vs] = wh
		discards_v[vs] = engine.discards[s]
		var formatted_melds: Array = []
		for m in engine.melds[s]:
			var fm: Dictionary = m.duplicate()
			var fseat: int = int(m.get("from_seat", s))
			fm["from_rel"] = (fseat - s + pcount) % pcount
			formatted_melds.append(fm)
		# Append Sanma Kita (extracted North) tiles as one compact upright group
		if s < engine.kitas.size() and not (engine.kitas[s] as Array).is_empty():
			var sk_tiles: Array[int] = []
			for ktid in engine.kitas[s]:
				sk_tiles.append(int(ktid))
			formatted_melds.append({"type": "kita", "tiles": sk_tiles, "from_rel": 0})
		melds_v[vs] = formatted_melds

	var turn_vs := _logical_to_visual_seat(engine.turn_seat) if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION else -1
	var drawn_vs := -1
	var drawn_tid_3d := -1
	var reveal_drawn := (_is_training_mode and _training_reveal_hands) or engine.rules.is_teammate(engine.turn_seat, _local_seat)
	if reveal_drawn and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat != _local_seat:
		drawn_vs = _logical_to_visual_seat(engine.turn_seat)
		drawn_tid_3d = _net_ally_draw if _is_lan_client and engine.rules.is_teammate(engine.turn_seat, _local_seat) else engine.drawn_tile_id
	elif washizu_drawn_vs >= 0:
		drawn_vs = washizu_drawn_vs
		drawn_tid_3d = washizu_drawn_tid
	var last_vs := _logical_to_visual_seat(engine.last_discard_seat) if engine.last_discard_seat >= 0 else -1
	var view = _table_3d._active_view
	# Rebuild erases reused keys from its old dictionary. Keep a separate key snapshot.
	var old: Dictionary = view._meld_tiles.duplicate()
	var prev := _table_3d._last_state
	var river := {}
	if is_instance_valid(view._landing):
		river = {"id": prev.get("last_discard_tile_id", -1), "transform": view._landing.transform}
	var read_ally := engine.rules.is_dual_2v2() and pcount == 4 and _local_seat >= 0
	var left_limit := -3.52
	if read_ally and not melds_v[2].is_empty():
		left_limit = -4.45 + .14 + .16 * (melds_v[2].size() - 1)
		for meld in melds_v[2]:
			for piece in Table3DView.compute_meld_placement(meld, 4):
				if not piece.added:
					left_limit += (.58 if piece.side else .42) * .9 + .002
	_sync_ally_lens(opp_hands_v[2] if read_ally else [], left_limit, drawn_tid_3d if drawn_vs == 2 else -1, engine.rules.aka_dora_enabled)
	_table_3d.sync_from_state({
		"read_ally": read_ally,
		"ally_left": left_limit,
		"player_count": pcount,
		"round_title": round_title,
		"wall_remaining": engine.get_wall_remaining(),
		"honba": engine.honba,
		"riichi_sticks": engine.riichi_sticks,
		"scores": scores_v,
		"turn_visual_seat": turn_vs,
		"is_riichi": riichi_v,
		"opp_hand_counts": counts_v,
		"opp_hands": opp_hands_v,
		"drawn_visual_seat": drawn_vs,
		"drawn_tile_id": drawn_tid_3d,
		"discards": discards_v,
		"melds": melds_v,
		"last_discard_visual_seat": last_vs,
		"last_discard_tile_id": engine.last_discard_tile_id,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
	})
	if is_instance_valid(_live_skin) and _live_skin.moon: _live_skin.mark_tiles()
	if prev.get("round_title", "") == round_title and prev.get("honba", -1) == engine.honba and view._meld_tiles.size() > old.size():
		if Calls.play_melds(view, old, _hand_buttons, _player_hand_layer, river, _motion_speed()):
			_slide_pending = true

func _refresh_seat_huds() -> void:
	var pcount := engine.player_count
	_seat_panels[1].visible = (pcount >= 3)
	_seat_panels[2].visible = (pcount == 4 or pcount == 2)
	_seat_panels[3].visible = (pcount >= 3)
	if pcount == 3:
		_seat_bubbles[2].visible = false
	elif pcount == 2:
		_seat_bubbles[1].visible = false
		_seat_bubbles[3].visible = false

	var any_other_riichi: Array[bool] = []
	any_other_riichi.resize(pcount)
	any_other_riichi.fill(false)
	for s in range(pcount):
		for o in range(pcount):
			if o != s and engine.is_riichi[o]:
				any_other_riichi[s] = true

	for s in range(pcount):
		var vs := _logical_to_visual_seat(s)
		var prof := seat_chars[s]
		if _seat_avatars[vs].profile != prof:
			_seat_avatars[vs].setup(prof, "avatar")
		var sw := engine.seat_wind_of(s)
		var is_active := (engine.turn_seat == s and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION)
		_seat_panels[vs].visible = true
		_seat_panels[vs].add_theme_stylebox_override("panel", _seat_active_styles[vs] if is_active else _seat_normal_styles[vs])
		_seat_bubbles[vs].add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0b1222", 0.96), 2, 5))
		_seat_wind_lbls[vs].text = I18n.t("wind_%d" % sw)
		_seat_wind_lbls[vs].add_theme_color_override("font_color", NeonStyle.NEON_AMBER if sw == 0 else NeonStyle.NEON_CYAN)
		_seat_name_lbls[vs].text = _seat_display_name(s)

		var expr := "neutral"
		if engine.is_riichi[s]:
			expr = "confident"
		elif engine.phase == MatchEngine.Phase.ROUND_OVER:
			var rres := engine.last_round_result
			var won := false
			for w in rres.get("winners", []):
				if int(w["seat"]) == s:
					won = true
			if won:
				expr = "confident"
			elif int(rres.get("loser_seat", -1)) == s:
				expr = "sweat"
		elif any_other_riichi[s]:
			expr = "sweat"
		_seat_exprs[vs] = expr
		_seat_avatars[vs].set_expression(expr)

func _refresh_player_hand() -> void:
	if is_instance_valid(_opening): _opening.finish()
	var old_hand := _hand_buttons
	_hand_buttons = {}
	if _local_seat < 0 or _local_seat >= engine.hands.size():
		for old in old_hand.values():
			old.hide()
			old.queue_free()
	if _is_training_mode:
		_clear_training_analysis_overlays()
	_training_bookmarks_placed = false
	if _local_seat < 0 or _local_seat >= engine.hands.size():
		return

	var h: Array[int] = engine.hands[_local_seat]
	var is_my_turn := (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat and not _client_action_sent)
	var acts: Dictionary = {}
	var legal_discards: Array[int] = []
	if is_my_turn:
		if _is_lan_client:
			acts = _client_self_actions
			legal_discards = _client_legal_discards
		else:
			acts = engine.get_self_actions(_local_seat)
			legal_discards = engine.get_legal_discards(_local_seat)
	var riichi_list: Array = acts.get("riichi_discards", [])

	var analysis := {}
	if _is_training_mode and _training_ai_enabled:
		analysis = _compute_live_training_analysis()
		_render_training_ai_panel(analysis)

	var claim_hl_counts := {}
	if _is_training_mode and _training_ai_enabled and bool(analysis.get("valid", false)) and str(analysis.get("kind", "")) == "claim":
		var focus_c: Dictionary = analysis.get("best", {})
		var act_name := str(focus_c.get("action", ""))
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

	var dora_types: Array[int] = []
	for ind in engine.get_dora_indicators():
		dora_types.append(MahjongTile.next_dora_type(ind >> 2, engine.rules.is_sanma()))

	var display_order: Array[int] = []
	var drawn_id := engine.drawn_tile_id if is_my_turn else -1
	var pool: Array[int] = []
	for tid in h:
		if tid != drawn_id:
			pool.append(tid)
	if Settings.auto_sort_enabled:
		MahjongTile.sort_ids(pool)
		display_order = pool
	else:
		for prev_tid in _manual_hand_order:
			if prev_tid in pool:
				display_order.append(prev_tid)
				pool.erase(prev_tid)
		for rem_tid in pool:
			display_order.append(rem_tid)
	_manual_hand_order = display_order.duplicate()
	var has_drawn := (drawn_id != -1 and drawn_id in h)
	if has_drawn:
		display_order.append(drawn_id)

	var x := 0.0
	var tile_slots: Array[Dictionary] = []
	for idx in range(display_order.size()):
		var tid := display_order[idx]
		if has_drawn and idx == display_order.size() - 1:
			x += 8.0

		var base_y := 8.0
		var ctt := tid >> 2
		if int(claim_hl_counts.get(ctt, 0)) > 0:
			claim_hl_counts[ctt] = int(claim_hl_counts[ctt]) - 1
			base_y = 2.0

		var btn: TextureButton = old_hand.get(tid)
		var fresh := btn == null
		if fresh:
			btn = TextureButton.new()
			_player_hand_layer.add_child(btn)
		else:
			for sig in [btn.mouse_entered, btn.mouse_exited, btn.pressed]:
				for link in sig.get_connections():
					sig.disconnect(link.callable)
			if btn.has_meta("hover_motion"):
				var hover: Tween = btn.get_meta("hover_motion")
				if hover.is_valid():
					hover.kill()
			btn.rotation = 0.0
			_player_hand_layer.move_child(btn, -1)
		_hand_buttons[tid] = btn
		btn.texture_normal = TileAtlas.get_hand_tex(tid, engine.rules.aka_dora_enabled)
		btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if engine.rules.is_washizu():
			btn.modulate = Color(0.84, 0.98, 1.08) if RulesConfig.is_glass_tile(tid) else Color(1.08, 1.05, 0.98)
		else:
			btn.modulate = Color(1.06, 1.055, 1.045)
		var target := Vector2(x, base_y)
		var incoming := fresh and tid == drawn_id and old_hand.size() == display_order.size() - 1 and old_hand.size() > 0
		if (_slide_pending and not fresh) or incoming:
			Motion.move_hand(btn, target, _motion_speed(), incoming, idx)
		elif not btn.has_meta("slot") or btn.get_meta("slot") != target:
			if btn.has_meta("slide"):
				var slide: Tween = btn.get_meta("slide")
				if slide.is_valid():
					slide.kill()
			btn.position = target
			btn.z_index = 0
		else:
			btn.position.y = base_y
		btn.set_meta("slot", target)
		btn.size = Vector2(44, 62)
		btn.focus_mode = Control.FOCUS_NONE

		var mat := btn.material as ShaderMaterial
		if mat == null:
			mat = ShaderMaterial.new()
		mat.set_shader_parameter("is_dimmed", false)
		mat.set_shader_parameter("is_riichi_choice", false)
		mat.set_shader_parameter("is_hovered", btn.is_hovered())
		mat.shader = TILE_SHADER
		var is_dora := (ctt in dora_types) or (engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid))
		mat.set_shader_parameter("is_dora", is_dora)

		var clickable := false
		var local_won := engine.rules.is_blood_battle() and _local_seat < engine.brawl_won_seats.size() and engine.brawl_won_seats[_local_seat]
		if local_won:
			mat.set_shader_parameter("is_dimmed", true)
		elif is_my_turn:
			if _riichi_arm_mode:
				clickable = tid in riichi_list
				mat.set_shader_parameter("is_riichi_choice", clickable)
				mat.set_shader_parameter("is_dimmed", not clickable)
			else:
				clickable = tid in legal_discards
				mat.set_shader_parameter("is_dimmed", not clickable)
		btn.material = mat
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
		tile_slots.append({"idx": idx, "tid": tid, "type": ctt, "x": x, "base_y": base_y, "btn": btn, "bookmark": null})

		var cap_tid := tid
		var cap_btn := btn
		var cap_mat := mat
		var cap_click := clickable
		var cap_by := base_y
		var cap_slot_idx := idx

		btn.mouse_entered.connect(func():
			_hovered_tile_id = cap_tid
			cap_mat.set_shader_parameter("is_hovered", true)
			cap_btn.z_index = 5
			if cap_slot_idx < tile_slots.size():
				var bm = tile_slots[cap_slot_idx]["bookmark"]
				if bm != null and is_instance_valid(bm):
					bm.z_index = 25
			if _table_3d != null:
				_table_3d.highlight_tile_type(cap_tid >> 2)
			_highlight_dora_tray(cap_tid >> 2)
			if not cap_click:
				return
			Motion.hover(cap_btn, 0.0)
			_update_wait_helper(cap_tid)
		)
		btn.mouse_exited.connect(func():
			if _hovered_tile_id == cap_tid:
				_hovered_tile_id = -1
				if _table_3d != null:
					_table_3d.highlight_tile_type(-1)
				_highlight_dora_tray(-1)
			cap_mat.set_shader_parameter("is_hovered", false)
			cap_btn.z_index = 0
			if cap_slot_idx < tile_slots.size():
				var bm = tile_slots[cap_slot_idx]["bookmark"]
				if bm != null and is_instance_valid(bm):
					bm.z_index = 0
			Motion.hover(cap_btn, cap_by)
			_update_wait_helper(-1)
		)
		btn.pressed.connect(func():
			if not cap_click:
				return
			if _table_3d != null:
				_table_3d.highlight_tile_type(-1)
			_highlight_dora_tray(-1)
			_submit_local_self_action({"action": "discard", "tile_id": cap_tid, "riichi": _riichi_arm_mode})
		)

		x += 43.0

	for removed in old_hand:
		if not _hand_buttons.has(removed):
			var obsolete: TextureButton = old_hand[removed]
			obsolete.hide()
			obsolete.queue_free()

	if _is_training_mode and _training_ai_enabled and bool(analysis.get("valid", false)):
		var akind := str(analysis.get("kind", ""))
		if akind == "self" or akind == "tsumo":
			_training_bookmarks_placed = _render_training_bookmarks(analysis, tile_slots)
		elif akind == "claim" or akind == "ron":
			_render_training_claim_bookmarks(analysis)

	_wait_helper_panel.position = Vector2(104, (378 if _training_bookmarks_placed else 424)+_rail_shift)
	_update_wait_helper(-1)

func _update_wait_helper(hover_discard_tid: int) -> void:
	if not Settings.helper_enabled or _local_seat >= engine.hands.size():
		_wait_helper_panel.visible = false
		return
	var h: Array[int] = engine.hands[_local_seat].duplicate()
	var m_cnt: int = engine.melds[_local_seat].size()

	if hover_discard_tid != -1 and (hover_discard_tid in h):
		h.erase(hover_discard_tid)
	elif h.size() % 3 == 2:
		_wait_helper_panel.visible = false
		return

	var waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(h), m_cnt)
	if waits.is_empty():
		_wait_helper_panel.visible = false
		return

	for c in _wait_helper_box.get_children():
		_wait_helper_box.remove_child(c)
		c.queue_free()

	var lbl := Label.new()
	lbl.text = I18n.t("wait_hint") + ":"
	NeonStyle.apply_label(lbl, 12, Color.WHITE)
	_wait_helper_box.add_child(lbl)

	var visible: Array[int] = _client_visible_counts34 if (_is_lan_client and _client_visible_counts34.size() == 34) else engine.get_visible_counts34(_local_seat)
	var seat_w := engine.seat_wind_of(_local_seat)
	var riichi_flag := (engine.is_riichi[_local_seat] if _local_seat < engine.is_riichi.size() else false) or _riichi_arm_mode
	var local_kitas: Array = engine.kitas[_local_seat] if _local_seat < engine.kitas.size() else []
	for wt in waits:
		if engine.rules.is_sanma() and wt >= 1 and wt <= 7:
			continue
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 2)
		var icon := TextureRect.new()
		icon.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(wt))
		icon.custom_minimum_size = Vector2(24, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		item.add_child(icon)

		# Check if Ron on this wait has a valid Yaku (prevents beginner No-Yaku surprises!)
		var test_tid: int = int(wt) * 4 + 1
		var test_h: Array[int] = h.duplicate()
		test_h.append(test_tid)
		var ron_eval := HandEval.evaluate(test_h, engine.melds[_local_seat], test_tid, {
			"is_tsumo": false,
			"seat_wind": seat_w,
			"round_wind": engine.round_wind,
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
			"kuitan_allowed": engine.rules.kuitan_allowed,
			"aka_dora_enabled": engine.rules.aka_dora_enabled,
			"is_sanma": engine.rules.is_sanma(),
			"kita_tiles": local_kitas,
		})
		var has_ron_yaku: bool = bool(ron_eval.get("valid", false))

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
		_wait_helper_box.add_child(item)

	var is_furi := false
	if hover_discard_tid != -1:
		var rf := _client_riichi_furiten if _is_lan_client else engine.riichi_furiten[_local_seat]
		is_furi = MatchEngine.is_post_discard_furiten(h, m_cnt, engine.discards[_local_seat], hover_discard_tid, rf)
	else:
		is_furi = _client_furiten if _is_lan_client else engine.is_furiten(_local_seat)
	if is_furi:
		var flbl := Label.new()
		flbl.text = "[" + I18n.t("furiten_warn") + "]"
		NeonStyle.apply_label(flbl, 12, NeonStyle.NEON_CRIMSON)
		_wait_helper_box.add_child(flbl)

	_wait_helper_panel.visible = true

func _layout_action_bar() -> void:
	var btn_cnt := _action_bar.get_child_count()
	var rows := maxi(1, int(ceil(float(btn_cnt) / 2.0)))
	var bar_h := rows * 30 + (rows - 1) * 6
	_action_bar.position = Vector2(746, 534 - bar_h)
	_action_bar.size = Vector2(206, bar_h)
	if _train_badge != null:
		_train_badge.visible = (btn_cnt == 0)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_B and event.pressed and not event.echo and event.get_modifiers_mask() == 0:
		if _toggle_live_bookmark():
			get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_RIGHT:
		return
	if event.double_click or lab_mode or recording or not Settings.right_click_skip or not is_instance_valid(_right_skip_button):
		return
	if not _right_skip_button.is_visible_in_tree() or _right_skip_button.disabled or _client_action_sent:
		return
	if engine.phase != MatchEngine.Phase.WAIT_CLAIMS or _local_seat < 0:
		return
	for panel in [_settings_overlay, _result_overlay, _brawl_modal_overlay, _chi_picker_panel]:
		if is_instance_valid(panel) and panel.is_visible_in_tree():
			return
	get_viewport().set_input_as_handled()
	_right_skip_button.pressed.emit()

func _refresh_action_buttons() -> void:
	_right_skip_button = null
	for c in _action_bar.get_children():
		_action_bar.remove_child(c)
		c.queue_free()
	_chi_picker_panel.visible = false
	if _client_action_sent:
		_layout_action_bar()
		return

	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
		var acts: Dictionary = _client_self_actions if _is_lan_client else engine.get_self_actions(_local_seat)
		if bool(acts.get("can_tsumo", false)):
			var b := NeonStyle.make_button(I18n.t("act_tsumo"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "tsumo"}))
			_action_bar.add_child(b)

		if bool(acts.get("can_riichi", false)):
			var col := Color.WHITE if _riichi_arm_mode else NeonStyle.NEON_AMBER
			var b := NeonStyle.make_button(I18n.t("act_riichi"), col, Vector2(98, 30), 12)
			b.pressed.connect(func():
				SfxManager.play("hover")
				_riichi_arm_mode = not _riichi_arm_mode
				_refresh_player_hand()
				_refresh_action_buttons()
			)
			_action_bar.add_child(b)

		var kan_options: Array[Dictionary] = []
		var local_hand: Array[int] = engine.hands[_local_seat] if _local_seat < engine.hands.size() else []
		for kt_v in acts.get("ankan_types", []):
			var kt: int = int(kt_v)
			var rep_tid: int = kt * 4
			for tid in local_hand:
				if (int(tid) >> 2) == kt:
					rep_tid = int(tid)
					break
			kan_options.append({"action": "ankan", "tile_type": kt, "tile_id": rep_tid})
		for ktid_v in acts.get("shouminkan_tiles", []):
			var ktid: int = int(ktid_v)
			kan_options.append({"action": "shouminkan", "tile_type": ktid >> 2, "tile_id": ktid})
		if not kan_options.is_empty():
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if kan_options.size() == 1:
					var opt: Dictionary = kan_options[0]
					if str(opt["action"]) == "ankan":
						_submit_local_self_action({"action": "ankan", "tile_type": int(opt["tile_type"])})
					else:
						_submit_local_self_action({"action": "shouminkan", "tile_id": int(opt["tile_id"])})
				else:
					_show_kan_picker(kan_options)
			)
			_action_bar.add_child(b)

		var kitas_a: Array = acts.get("kita_tiles", [])
		if not kitas_a.is_empty():
			var kita_tid: int = int(kitas_a[0])
			var b := NeonStyle.make_button(I18n.t("act_kita"), NeonStyle.NEON_CYAN, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "kita", "tile_id": kita_tid}))
			_action_bar.add_child(b)

		if bool(acts.get("can_kyuushu", false)):
			var b := NeonStyle.make_button(I18n.t("act_kyuushu"), Color("#8ea2c0"), Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_self_action({"action": "kyuushu"}))
			_action_bar.add_child(b)
		_layout_action_bar()
		return

	var has_claim := false
	var opts: Dictionary = {}
	if _is_lan_client:
		opts = _client_claim_options
		has_claim = engine.phase == MatchEngine.Phase.WAIT_CLAIMS and bool(opts.get("has_any", false))
	else:
		has_claim = engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat)
		if has_claim:
			opts = engine.get_claim_options(_local_seat)

	if has_claim:
		if bool(opts.get("can_ron", false)):
			var b := NeonStyle.make_button(I18n.t("act_ron"), NeonStyle.NEON_CRIMSON, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_claim({"type": "ron"}))
			_action_bar.add_child(b)

		if bool(opts.get("can_pon", false)):
			var p_combos: Array = opts.get("pon_combos", [])
			if p_combos.is_empty():
				p_combos = [opts["pon_tiles"]]
			var b := NeonStyle.make_button(I18n.t("act_pon"), NeonStyle.NEON_CYAN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if p_combos.size() == 1:
					_submit_local_claim({"type": "pon", "tiles": p_combos[0]})
				else:
					_show_meld_picker("pon", p_combos)
			)
			_action_bar.add_child(b)

		if bool(opts.get("can_daiminkan", false)):
			var ktiles: Array = opts["daiminkan_tiles"]
			var b := NeonStyle.make_button(I18n.t("act_kan"), NeonStyle.NEON_MAGENTA, Vector2(98, 30), 12)
			b.pressed.connect(func(): _submit_local_claim({"type": "daiminkan", "tiles": ktiles}))
			_action_bar.add_child(b)

		var c_combos: Array = opts.get("chi_combos", [])
		if not c_combos.is_empty():
			var b := NeonStyle.make_button(I18n.t("act_chi"), NeonStyle.NEON_GREEN, Vector2(98, 30), 12)
			b.pressed.connect(func():
				if c_combos.size() == 1:
					_submit_local_claim({"type": "chi", "tiles": c_combos[0]})
				else:
					_show_meld_picker("chi", c_combos)
			)
			_action_bar.add_child(b)

		var skip_b := NeonStyle.make_button(I18n.t("act_skip"), Color("#6d7b94"), Vector2(98, 30), 12)
		skip_b.pressed.connect(func():
			SfxManager.play("hover")
			_submit_local_claim({"type": "skip"})
		)
		_action_bar.add_child(skip_b)
		# Passing a winning tile causes furiten. Always require an explicit choice.
		if not bool(opts.get("can_ron", false)) and (bool(opts.get("can_pon", false)) or bool(opts.get("can_daiminkan", false)) or not c_combos.is_empty()):
			_right_skip_button = skip_b
	_layout_action_bar()

func _show_kan_picker(kan_options: Array[Dictionary]) -> void:
	for c in _chi_picker_box.get_children():
		_chi_picker_box.remove_child(c)
		c.queue_free()
	_chi_picker_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0d1728", 0.96), 2, 6))
	for opt in kan_options:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(46, 44)
		btn.focus_mode = Control.FOCUS_NONE
		NeonStyle.apply_button_style(btn, NeonStyle.NEON_MAGENTA, 12)
		var tr := TextureRect.new()
		tr.texture = TileAtlas.get_hand_tex(int(opt.get("tile_id", int(opt["tile_type"]) * 4)), engine.rules.aka_dora_enabled)
		tr.set_anchors_preset(Control.PRESET_CENTER)
		tr.custom_minimum_size = Vector2(26, 36)
		tr.size = Vector2(26, 36)
		tr.position = Vector2(-13, -18)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(tr)
		var cap_opt: Dictionary = opt.duplicate()
		btn.pressed.connect(func():
			_chi_picker_panel.visible = false
			if str(cap_opt["action"]) == "ankan":
				_submit_local_self_action({"action": "ankan", "tile_type": int(cap_opt["tile_type"])})
			else:
				_submit_local_self_action({"action": "shouminkan", "tile_id": int(cap_opt["tile_id"])})
		)
		_chi_picker_box.add_child(btn)
	_chi_picker_panel.visible = true
	_chi_picker_panel.reset_size()
	var est_w := maxf(_chi_picker_panel.size.x, float(kan_options.size()) * 54.0 + 16.0)
	_chi_picker_panel.position = Vector2(clampf(944.0 - est_w, 24.0, 820.0), _action_bar.position.y - 56.0)

func _show_meld_picker(claim_type: String, combos: Array) -> void:
	for c in _chi_picker_box.get_children():
		_chi_picker_box.remove_child(c)
		c.queue_free()
	var accent := NeonStyle.NEON_CYAN if claim_type == "pon" else NeonStyle.NEON_GREEN
	_chi_picker_panel.add_theme_stylebox_override("panel", NeonStyle.panel(accent, Color("#0d1728", 0.96), 2, 6))
	for combo in combos:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(64, 42)
		btn.focus_mode = Control.FOCUS_NONE
		NeonStyle.apply_button_style(btn, accent, 12)
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hb)
		for tid in combo:
			var tr := TextureRect.new()
			tr.texture = TileAtlas.get_hand_tex(int(tid), engine.rules.aka_dora_enabled)
			tr.custom_minimum_size = Vector2(26, 36)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(tr)
		var cap_combo: Array = combo
		var cap_type := claim_type
		btn.pressed.connect(func():
			_chi_picker_panel.visible = false
			_submit_local_claim({"type": cap_type, "tiles": cap_combo})
		)
		_chi_picker_box.add_child(btn)
	_chi_picker_panel.visible = true
	_chi_picker_panel.reset_size()
	var est_w := maxf(_chi_picker_panel.size.x, float(combos.size()) * 72.0 + 16.0)
	_chi_picker_panel.position = Vector2(clampf(944.0 - est_w, 24.0, 720.0), 412.0)

func _show_chi_picker(combos: Array) -> void:
	_show_meld_picker("chi", combos)

# ==================== ROUND RESULT & MATCH END ====================

func _show_round_result() -> void:
	_finish_live_bookmarks()
	if is_instance_valid(_outage): return
	if not _played_outage and _start_outage(): return
	if _result_overlay.visible and is_instance_valid(_tide): return
	if is_instance_valid(_reveal): _reveal.finish()
	if _mjai_bridge != null and not _is_lan_client:
		_mjai_bridge.sync_round_end(engine)
	var res := engine.last_round_result
	for c in _result_panel.get_children():
		c.queue_free()

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_result_panel.add_child(vb)

	var rtype: String = str(res.get("type", "draw"))

	if not lab_mode and (not _is_lan_client) and (not engine.rules.is_brawl()) and (not _round_stats_recorded) and _match_replay_id > 0:
		StatsManager.save_match_replay(_match_replay_id, _build_replay_meta(false, 0), engine.replay_log)

	if rtype == "duel_caught":
		var dseat := int(res.get("defender", 0))
		var aseat := int(res.get("attacker", 1))
		var dprof := seat_chars[dseat]
		SfxManager.play("yakuman")
		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0e1526", 0.98), 2, 12))
		var chdr := HBoxContainer.new()
		chdr.add_theme_constant_override("separation", 10)
		vb.add_child(chdr)
		var cav := TextureRect.new()
		cav.texture = dprof.get_avatar("confident")
		cav.custom_minimum_size = Vector2(56, 56)
		cav.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cav.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cav.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chdr.add_child(cav)
		var cinfo := VBoxContainer.new()
		cinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chdr.add_child(cinfo)
		var ct := Label.new()
		ct.text = "%s — %s" % [dprof.get_display_name(), I18n.t("brawl_caught_title")]
		NeonStyle.apply_label(ct, 22, NeonStyle.NEON_CYAN)
		cinfo.add_child(ct)
		var g_strs: Array[String] = []
		for gt in res.get("guesses", []):
			g_strs.append(MahjongTile.type_code(int(gt)))
		var cs := Label.new()
		cs.text = I18n.t("brawl_caught_desc", {"tiles": " / ".join(g_strs), "atk": seat_chars[aseat].get_display_name()})
		NeonStyle.apply_label(cs, 12, NeonStyle.NEON_AMBER)
		cinfo.add_child(cs)

		var bh_row := HBoxContainer.new()
		bh_row.add_theme_constant_override("separation", 2)
		vb.add_child(bh_row)
		for tid in res.get("hand", []):
			bh_row.add_child(_make_result_tile(int(tid), Vector2(26, 36)))
		for m in res.get("melds", []):
			var g := Control.new()
			g.custom_minimum_size = Vector2(6, 1)
			bh_row.add_child(g)
			for mtid in m.get("tiles", []):
				bh_row.add_child(_make_result_tile(int(mtid), Vector2(26, 36)))

		var w_row := HBoxContainer.new()
		w_row.add_theme_constant_override("separation", 6)
		vb.add_child(w_row)
		var wl := Label.new()
		wl.text = I18n.t("wait_hint") + ":"
		NeonStyle.apply_label(wl, 12, NeonStyle.NEON_GREEN)
		w_row.add_child(wl)
		for wt in res.get("attacker_waits", []):
			var wic := TextureRect.new()
			wic.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(wt)))
			wic.custom_minimum_size = Vector2(24, 34)
			wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			wic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			w_row.add_child(wic)
	elif rtype == "duel_counter":
		var cseat := int(res.get("counter_seat", 0))
		var bseat := int(res.get("blocked_seat", 1))
		var cprof := seat_chars[cseat]
		SfxManager.play("yakuman")
		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 12))
		var chdr := HBoxContainer.new()
		chdr.add_theme_constant_override("separation", 10)
		vb.add_child(chdr)
		var cav := TextureRect.new()
		cav.texture = cprof.get_avatar("confident")
		cav.custom_minimum_size = Vector2(56, 56)
		cav.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cav.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cav.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		chdr.add_child(cav)
		var cinfo := VBoxContainer.new()
		cinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chdr.add_child(cinfo)
		var ct := Label.new()
		ct.text = "%s — %s" % [cprof.get_display_name(), I18n.t("brawl_counter_banner")]
		NeonStyle.apply_label(ct, 24, NeonStyle.NEON_AMBER)
		cinfo.add_child(ct)
		var ptid_c := int(res.get("win_tile", 0))
		var cs := Label.new()
		cs.text = I18n.t("brawl_counter_desc", {"tile": MahjongTile.code_of(ptid_c, engine.rules.aka_dora_enabled), "pts": int(res.get("bounty", 8000))})
		NeonStyle.apply_label(cs, 12, NeonStyle.NEON_CYAN)
		cinfo.add_child(cs)
		var bh_row := HBoxContainer.new()
		bh_row.add_theme_constant_override("separation", 2)
		vb.add_child(bh_row)
		for tid in res.get("hand", []):
			bh_row.add_child(_make_result_tile(int(tid), Vector2(28, 39)))
		for m in res.get("melds", []):
			var g := Control.new()
			g.custom_minimum_size = Vector2(6, 1)
			bh_row.add_child(g)
			for mtid in m.get("tiles", []):
				bh_row.add_child(_make_result_tile(int(mtid), Vector2(28, 39)))
	elif rtype == "tsumo" or rtype == "ron":
		if not _round_stats_recorded:
			_round_stats_recorded = true
			if not lab_mode and not _is_training_mode and not engine.rules.is_brawl():
				for win_entry in res.get("winners", []):
					if int(win_entry["seat"]) == 0:
						StatsManager.record_player_win(win_entry["eval"])
		var w: Dictionary = res["winners"][0]
		var wseat: int = w["seat"]
		var eval: Dictionary = w["eval"]
		var prof := seat_chars[wseat]

		if not _played_outage and str(eval["limit_key"]) in ["limit_yakuman","limit_double_yakuman"]:
			SfxManager.play("yakuman")

		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color, Color("#0e1526", 0.98), 2, 12))

		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 10)
		vb.add_child(header)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("confident")
		av.custom_minimum_size = Vector2(56, 56)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		header.add_child(av)

		var hinfo := VBoxContainer.new()
		hinfo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(hinfo)

		var title_l := Label.new()
		var kind_txt := I18n.t("res_tsumo") if rtype == "tsumo" else I18n.t("res_ron")
		title_l.text = "%s — %s" % [prof.get_display_name(), kind_txt]
		NeonStyle.apply_label(title_l, 24, prof.accent_color)
		hinfo.add_child(title_l)

		var rank_str := ""
		if str(eval["limit_key"]) != "":
			rank_str = " · " + I18n.t(str(eval["limit_key"]))
		var disp_pts := int(res.get("pot_taken", eval["total_win_points"]))
		var score_l := Label.new()
		if res.has("pot_taken"):
			score_l.text = "%s%s  (%s · %s)" % [
				I18n.t("han_fu_fmt", {"han": eval["han"], "fu": eval["fu"]}),
				rank_str,
				I18n.t("pts_fmt", {"pts": disp_pts}),
				I18n.t("brawl_pot_rem_fmt", {"pts": int(res.get("brawl_pot", engine.brawl_pot))}),
			]
		else:
			score_l.text = "%s%s  (%s)" % [
				I18n.t("han_fu_fmt", {"han": eval["han"], "fu": eval["fu"]}),
				rank_str,
				I18n.t("pts_fmt", {"pts": disp_pts}),
			]
		NeonStyle.apply_label(score_l, 12, NeonStyle.NEON_AMBER)
		hinfo.add_child(score_l)

		# Winning Hand Tiles Strip
		var hand_row := HBoxContainer.new()
		hand_row.add_theme_constant_override("separation", 2)
		vb.add_child(hand_row)
		var win_tid: int = w["win_tile"]
		var closed_h: Array = w["hand"].duplicate()
		closed_h.erase(win_tid)
		var sorted_c: Array[int] = []
		for t in closed_h:
			sorted_c.append(int(t))
		MahjongTile.sort_ids(sorted_c)
		for tid in sorted_c:
			hand_row.add_child(_make_result_tile(tid))
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(8, 1)
		hand_row.add_child(gap)
		var wtile := _make_result_tile(win_tid)
		wtile.modulate = Color(1.2, 1.15, 0.9, 1.0)
		hand_row.add_child(wtile)

		for m in w["melds"]:
			var mgap := Control.new()
			mgap.custom_minimum_size = Vector2(8, 1)
			hand_row.add_child(mgap)
			for mtid in m["tiles"]:
				hand_row.add_child(_make_result_tile(int(mtid)))

		var w_kitas: Array = w.get("kitas", [])
		if not w_kitas.is_empty():
			var kgap := Control.new()
			kgap.custom_minimum_size = Vector2(8, 1)
			hand_row.add_child(kgap)
			for ktid in w_kitas:
				hand_row.add_child(_make_result_tile(int(ktid)))

		# Dora & Ura-Dora Strip
		var dora_row := HBoxContainer.new()
		dora_row.add_theme_constant_override("separation", 6)
		vb.add_child(dora_row)
		var dl := Label.new()
		dl.text = I18n.t("dora_label") + ":"
		NeonStyle.apply_label(dl, 12, NeonStyle.NEON_CYAN)
		dora_row.add_child(dl)
		for ind in res.get("dora_indicators", []):
			dora_row.add_child(_make_result_tile(int(ind), Vector2(22, 30)))
		if bool(w["is_riichi"]):
			var ul := Label.new()
			ul.text = "  " + I18n.t("ura_dora_label") + ":"
			NeonStyle.apply_label(ul, 12, NeonStyle.NEON_MAGENTA)
			dora_row.add_child(ul)
			for uind in res.get("ura_dora_indicators", []):
				dora_row.add_child(_make_result_tile(int(uind), Vector2(22, 30)))

		# Yaku Grid (2 columns)
		var yaku_grid := GridContainer.new()
		yaku_grid.columns = 2
		yaku_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		yaku_grid.add_theme_constant_override("h_separation", 24)
		yaku_grid.add_theme_constant_override("v_separation", 4)
		vb.add_child(yaku_grid)
		for y in eval["yaku"]:
			var ycard := PanelContainer.new()
			ycard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ycard.add_theme_stylebox_override("panel", NeonStyle.panel(Color("#253756"), Color("#121c33", 0.92), 1, 5))
			var row := HBoxContainer.new()
			row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ycard.add_child(row)
			var yn := Label.new()
			yn.text = I18n.t(str(y["key"]))
			yn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			NeonStyle.apply_label(yn, 12, NeonStyle.NEON_AMBER if bool(y["is_yakuman"]) else NeonStyle.TEXT_MAIN)
			row.add_child(yn)
			var yh := Label.new()
			yh.text = I18n.t("limit_yakuman") if bool(y["is_yakuman"]) else ("%d" % int(y["han"]))
			NeonStyle.apply_label(yh, 12, NeonStyle.NEON_CYAN)
			row.add_child(yh)
			yaku_grid.add_child(ycard)
	else:
		_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0e1526", 0.98), 2, 12))
		var title_l := Label.new()
		title_l.text = I18n.t(str(res.get("draw_reason_key", "res_draw")))
		title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(title_l, 24, NeonStyle.NEON_CYAN)
		vb.add_child(title_l)

		var tenpai_arr: Array = res.get("tenpai", [false, false, false, false])
		var rev_by_seat: Dictionary = {}
		for rh in res.get("revealed_hands", []):
			rev_by_seat[int(rh.get("seat", -1))] = rh

		var tgrid := VBoxContainer.new()
		tgrid.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tgrid.alignment = BoxContainer.ALIGNMENT_CENTER
		tgrid.add_theme_constant_override("separation", 5)
		vb.add_child(tgrid)

		for s in range(engine.player_count):
			var is_tp := bool(tenpai_arr[s])
			var row_card := PanelContainer.new()
			row_card.add_theme_stylebox_override(
				"panel",
				NeonStyle.panel(NeonStyle.NEON_GREEN.darkened(0.2) if is_tp else Color("#24314a"), Color("#121c33", 0.92), 1, 5)
			)
			var rhb := HBoxContainer.new()
			rhb.add_theme_constant_override("separation", 6)
			row_card.add_child(rhb)

			var status_s := I18n.t("tenpai_label") if is_tp else I18n.t("noten_label")
			var l := Label.new()
			l.text = "%s (%s) · %s" % [seat_chars[s].get_display_name(), I18n.t("wind_%d" % engine.seat_wind_of(s)), status_s]
			l.custom_minimum_size = Vector2(150, 0)
			NeonStyle.apply_label(l, 12, NeonStyle.NEON_GREEN if is_tp else NeonStyle.TEXT_DIM)
			rhb.add_child(l)

			if rev_by_seat.has(s):
				var info: Dictionary = rev_by_seat[s]
				var hand_strip := HBoxContainer.new()
				hand_strip.add_theme_constant_override("separation", 1)
				rhb.add_child(hand_strip)
				for tid in info.get("hand", []):
					hand_strip.add_child(_make_result_tile(int(tid), Vector2(21, 29)))
				for m in info.get("melds", []):
					var mg := Control.new()
					mg.custom_minimum_size = Vector2(5, 1)
					hand_strip.add_child(mg)
					for mtid in m.get("tiles", []):
						hand_strip.add_child(_make_result_tile(int(mtid), Vector2(21, 29)))
				for ktid in info.get("kitas", []):
					var kg := Control.new()
					kg.custom_minimum_size = Vector2(4, 1)
					hand_strip.add_child(kg)
					hand_strip.add_child(_make_result_tile(int(ktid), Vector2(21, 29)))

				var waits: Array = info.get("waits", [])
				if not waits.is_empty():
					var w_lbl := Label.new()
					w_lbl.text = "  %s:" % I18n.t("wait_hint")
					NeonStyle.apply_label(w_lbl, 12, Color.WHITE)
					rhb.add_child(w_lbl)
					for wt in waits:
						var wtr := TextureRect.new()
						wtr.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(wt)))
						wtr.custom_minimum_size = Vector2(18, 25)
						wtr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
						wtr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
						wtr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
						rhb.add_child(wtr)

			tgrid.add_child(row_card)

	# Player Score Delta Bar
	var deltas: Array = res.get("deltas", [0, 0, 0, 0])
	var score_row := HBoxContainer.new()
	score_row.add_theme_constant_override("separation", 8)
	vb.add_child(score_row)
	for s in range(engine.player_count):
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", NeonStyle.panel(seat_chars[s].accent_color.darkened(0.25), Color("#121c31"), 1, 5))
		var cv := VBoxContainer.new()
		card.add_child(cv)
		var nl := Label.new()
		nl.text = seat_chars[s].get_display_name()
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(nl, 12, seat_chars[s].accent_color)
		cv.add_child(nl)
		var sl := Label.new()
		var d: int = int(deltas[s])
		var d_str := ("+%d" % d) if d > 0 else (str(d) if d < 0 else "±0")
		sl.text = "%d (%s)" % [engine.scores[s], d_str]
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var dcol := NeonStyle.NEON_GREEN if d > 0 else (NeonStyle.NEON_CRIMSON if d < 0 else NeonStyle.TEXT_MAIN)
		NeonStyle.apply_label(sl, 12, dcol)
		cv.add_child(sl)
		score_row.add_child(card)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	if _is_training_mode and not _undo_stack.is_empty():
		var undo_res_btn := NeonStyle.make_button(I18n.t("train_undo_btn"), NeonStyle.NEON_CYAN, Vector2(140, 34), 12)
		undo_res_btn.pressed.connect(func():
			_undo_training_step()
		)
		btn_row.add_child(undo_res_btn)

	var next_btn := NeonStyle.make_button(I18n.t("menu_next_round"), NeonStyle.NEON_AMBER, Vector2(180, 34), 12)
	next_btn.pressed.connect(func():
		if lab_mode:
			lab_next.emit()
			return
		SfxManager.play("clack")
		if _is_lan_client:
			next_btn.disabled = true
			LanNetwork.send_next_round_to_host()
			return
		_advance_round_as_authority()
	)
	btn_row.add_child(next_btn)

	_result_overlay.visible = true
	if rtype in ["ron","tsumo"]: _tide_result(next_btn)
	_play_table_reactions(res, mini(engine.player_count,seat_chars.size()))

func _play_table_reactions(res: Dictionary, count: int) -> void:
	if count < 1: return
	var kind := str(res.get("type",""))
	if kind == "draw" and res.get("draw_reason_key","res_draw") == "res_draw":
		if _voice_draw_seat < 0: _voice_draw_seat = maxi(_local_seat,0)
		_voice_draw_seat = (_voice_draw_seat + 1) % count
		var flags: Array = res.get("tenpai",[])
		var cue := "draw"
		if _voice_draw_seat < flags.size() and _voice_draw_cycle % 2 == 1:
			cue = "tenpai" if flags[_voice_draw_seat] else "noten"
		if _voice_draw_seat == maxi(_local_seat,0): _voice_draw_cycle += 1
		SfxManager.play_voice(seat_chars[_voice_draw_seat],cue)
	elif kind in ["ron","tsumo"] and not res.get("winners",[]).is_empty():
		var hero: Dictionary = res["winners"][0]
		var winner := int(hero.get("seat",-1))
		var tier := str(hero.get("eval",{}).get("limit_key",""))
		if winner >= 0 and winner < count and not tier.is_empty():
			SfxManager.play_voice(seat_chars[winner],"yakuman" if tier in ["limit_yakuman","limit_double_yakuman"] else "big")
		var loser := int(res.get("loser_seat",-1))
		if kind == "ron" and loser >= 0 and loser < count and loser != winner:
			SfxManager.play_voice(seat_chars[loser],"deal_in")

func _build_replay_meta(match_finished: bool, my_rank: int = 0) -> Dictionary:
	var r_chars: Array = []
	for sc in seat_chars:
		r_chars.append({"id": sc.id, "names": sc.names})
	var sc_arr: Array[int] = engine.scores.duplicate()
	var my_score := int(sc_arr[_local_seat]) if (_local_seat >= 0 and _local_seat < sc_arr.size()) else 0
	return {
		"match_mode": engine.rules.match_mode,
		"player_count": engine.player_count,
		"chars": r_chars,
		"ai_difficulty": difficulty,
		"is_lan": _is_lan_match,
		"is_training": _is_training_mode,
		"local_seat": _local_seat,
		"final_scores": sc_arr,
		"player_rank": my_rank,
		"player_score": my_score,
		"match_finished": match_finished,
	}

var _komachi_gain := 0

func _pay_town_reward(rank: int, standings: Array[Dictionary]) -> int:
	if lab_mode or _is_training_mode or engine.phase != MatchEngine.Phase.MATCH_OVER:
		return 0
	if standings.size() != engine.player_count or not ResourceLoader.exists("res://komachi06/rewards.gd"):
		return 0
	var margin: Variant = null
	if engine.rules.is_dual_2v2():
		var team := engine.rules.team_of(_local_seat)
		margin = engine.team_scores[team] - engine.team_scores[1 - team]
	elif engine.rules.is_duel_1v1():
		margin = engine.scores[_local_seat] - engine.scores[1 - _local_seat]
	return int(load("res://komachi06/rewards.gd").finish(_match_replay_id, rank, engine.player_count, margin))

func _show_match_end() -> void:
	_clear_cinema()
	if _mjai_bridge != null and not _is_lan_client:
		_mjai_bridge.end_game(engine)
	for c in _result_panel.get_children():
		c.queue_free()
	_result_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#0e1526", 0.98), 2, 16))

	var standings: Array[Dictionary] = _client_final_standings if (_is_lan_client and not _client_final_standings.is_empty()) else engine.get_final_standings()
	if not _match_stats_recorded:
		_match_stats_recorded = true
		_komachi_gain = 0
		var my_rank := engine.player_count
		for idx in range(standings.size()):
			if int(standings[idx]["seat"]) == _local_seat:
				my_rank = idx + 1
				_komachi_gain = _pay_town_reward(my_rank, standings)
				break
		if standings.size() >= 2:
			SfxManager.play_voice(seat_chars[int(standings[0]["seat"])],"first")
			SfxManager.play_voice(seat_chars[int(standings[-1]["seat"])],"last")
		if not _is_lan_client and not engine.rules.is_brawl():
			var r_meta := _build_replay_meta(true, my_rank)
			if _is_training_mode:
				if _match_replay_id > 0:
					StatsManager.save_match_replay(_match_replay_id, r_meta, engine.replay_log)
			elif _match_replay_id > 0:
				StatsManager.record_match_finish(my_rank, [])
				StatsManager.save_match_replay(_match_replay_id, r_meta, engine.replay_log)
			else:
				StatsManager.record_match_finish(my_rank, engine.replay_log, r_meta)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	_result_panel.add_child(vb)

	var title := Label.new()
	title.text = I18n.t("res_match_end")
	if _komachi_gain > 0:
		title.text += "    %s +%d" % [{"en":"Komachi","ja":"月見小町","zh_TW":"月見小町"}.get(I18n.current_locale,"月见小町"), _komachi_gain]
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(title, 24, NeonStyle.NEON_AMBER)
	vb.add_child(title)

	if engine.rules.is_dual_2v2():
		var t0 := engine.team_scores[0]
		var t1 := engine.team_scores[1]
		var team_banner := Label.new()
		team_banner.text = "%s   VS   %s" % [I18n.t("brawl_team_blue", {"pts": t0}), I18n.t("brawl_team_red", {"pts": t1})]
		team_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(team_banner, 24, NeonStyle.NEON_CYAN if t0 >= t1 else NeonStyle.NEON_CRIMSON)
		vb.add_child(team_banner)
	elif engine.rules.is_duel_1v1():
		var pot_banner := Label.new()
		pot_banner.text = I18n.t("brawl_pot_rem_fmt", {"pts": engine.brawl_pot})
		pot_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		NeonStyle.apply_label(pot_banner, 14, NeonStyle.NEON_MAGENTA)
		vb.add_child(pot_banner)

	var rank_colors := [NeonStyle.NEON_AMBER, NeonStyle.NEON_CYAN, NeonStyle.TEXT_MAIN, NeonStyle.TEXT_DIM]
	for i in range(standings.size()):
		var st: Dictionary = standings[i]
		var s: int = st["seat"]
		var prof := seat_chars[s]
		var row_p := PanelContainer.new()
		row_p.add_theme_stylebox_override("panel", NeonStyle.panel(prof.accent_color if i == 0 else Color("#2d3e5e"), Color("#121c33"), 2 if i == 0 else 1, 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		row_p.add_child(hb)

		var r_lbl := Label.new()
		r_lbl.text = "#%d" % (i + 1)
		r_lbl.custom_minimum_size = Vector2(40, 0)
		NeonStyle.apply_label(r_lbl, 24, rank_colors[i])
		hb.add_child(r_lbl)

		var av := TextureRect.new()
		av.texture = prof.get_avatar("confident" if i == 0 else "neutral")
		av.custom_minimum_size = Vector2(40, 40)
		av.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		hb.add_child(av)

		var name_l := Label.new()
		var tag := (" [" + I18n.t("you_tag") + "]") if s == _local_seat else ""
		name_l.text = prof.get_display_name() + tag
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		NeonStyle.apply_label(name_l, 12, prof.accent_color)
		hb.add_child(name_l)

		var pts_l := Label.new()
		pts_l.text = I18n.t("pts_fmt", {"pts": st["score"]})
		NeonStyle.apply_label(pts_l, 12, Color.WHITE)
		hb.add_child(pts_l)

		vb.add_child(row_p)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 12)
	vb.add_child(btn_row)

	var rematch := NeonStyle.make_button(I18n.t("menu_rematch"), NeonStyle.NEON_AMBER, Vector2(138, 36), 12)
	rematch.pressed.connect(func():
		SfxManager.play("riichi")
		_start_new_match()
	)
	btn_row.add_child(rematch)

	if not engine.replay_log.is_empty():
		var my_r := engine.player_count
		for idx in range(standings.size()):
			if int(standings[idx]["seat"]) == _local_seat:
				my_r = idx + 1
				break
		var exp_btn := NeonStyle.make_button(I18n.t("replay_export_btn"), NeonStyle.NEON_GREEN, Vector2(138, 36), 12)
		exp_btn.pressed.connect(func():
			SfxManager.play("hover")
			var payload := _build_replay_meta(true, my_r)
			payload["timestamp"] = _match_replay_id if _match_replay_id > 0 else int(Time.get_unix_time_from_system())
			payload["events"] = engine.replay_log.duplicate(true)
			preload("res://src/core/replay_exporter.gd").open_export_dialog(self, payload)
		)
		btn_row.add_child(exp_btn)

	var back := NeonStyle.make_button(I18n.t("menu_back"), NeonStyle.NEON_CYAN, Vector2(138, 36), 12)
	back.pressed.connect(func():
		SfxManager.play("clack")
		if _is_lan_match:
			LanNetwork.leave_room()
			GameSession.is_lan_match = false
		SceneTransition.transition_to("res://src/scenes/title_screen.tscn", NeonStyle.NEON_CYAN)
	)
	btn_row.add_child(back)

	_result_overlay.visible = true

func _make_result_tile(tid: int, sz: Vector2 = Vector2(30, 42)) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = TileAtlas.get_hand_tex(tid, engine.rules.aka_dora_enabled)
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return tr

# ==================== AUTHORITATIVE LAN MULTIPLAYER SYNC ====================

func _submit_local_self_action(act: Dictionary) -> void:
	if _is_lan_client:
		_riichi_arm_mode = false
		_client_action_sent = true
		_refresh_action_buttons()
		LanNetwork.send_action_to_host(act)
		return
	_apply_authoritative_self_action(_local_seat, act)

func _submit_local_claim(claim: Dictionary) -> void:
	if _is_lan_client:
		_client_action_sent = true
		_refresh_action_buttons()
		LanNetwork.send_action_to_host({"action": "claim", "claim": claim})
		return
	_apply_authoritative_claim(_local_seat, claim)

func _apply_authoritative_self_action(seat: int, act: Dictionary) -> void:
	if _is_training_mode and seat == _local_seat and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
		_push_undo_snapshot()
	var kind := str(act.get("action", "discard"))
	match kind:
		"tsumo":
			if engine.do_tsumo(seat):
				if not _handle_blood_win_if_any():
					_announce_win_fx(seat, "tsumo")
				_refresh_all()
				_schedule_next_step(1.05)
		"ankan":
			if engine.do_ankan(seat, int(act.get("tile_type", 0))):
				_announce_call_fx(seat, "kan")
				_refresh_all()
				_schedule_next_step(0.35)
		"shouminkan":
			if engine.do_shouminkan(seat, int(act.get("tile_id", -1))):
				_announce_call_fx(seat, "kan")
				_refresh_all()
				_schedule_next_step(0.35)
		"kita":
			if engine.do_kita(seat, int(act.get("tile_id", -1))):
				_announce_call_fx(seat, "kita")
				_refresh_all()
				_schedule_next_step(0.35)
		"kyuushu":
			if engine.do_kyuushu_draw(seat):
				_refresh_all()
				_schedule_next_step(0.4)
		"discard":
			_execute_discard_with_fx(seat, int(act.get("tile_id", -1)), bool(act.get("riichi", false)))

func _apply_authoritative_claim(seat: int, claim: Dictionary) -> void:
	if _is_training_mode and seat == _local_seat and engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat):
		_push_undo_snapshot()
	var ctype := str(claim.get("type", "skip"))
	if not engine.submit_claim(seat, claim):
		return
	if _handle_blood_win_if_any():
		_refresh_all()
		_schedule_next_step(1.05)
		return
	if ctype == "ron" and engine.phase == MatchEngine.Phase.ROUND_OVER:
		_announce_win_fx(seat, "ron")
		_refresh_all()
		_schedule_next_step(1.05)
		return
	if ctype in ["pon", "chi", "daiminkan"] and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == seat:
		_announce_call_fx(seat, ctype)
	_refresh_all()
	_schedule_next_step(0.25)

func _advance_round_as_authority() -> void:
	_finish_live_bookmarks()
	_clear_cinema()
	_result_overlay.visible = false
	_round_stats_recorded = false
	_manual_hand_order.clear()
	_undo_stack.clear()
	_live_analysis_sig = ""
	_live_analysis_cache = {}
	var cont := engine.advance_next_round()
	if cont:
		_update_dynamic_bgm()
		_refresh_all()
		_deal_motion()
		_schedule_next_step(0.87)
	else:
		_show_match_end()
		if _is_lan_host:
			_broadcast_lan_snapshots()

func _broadcast_lan_snapshots() -> void:
	if not _is_lan_host:
		return
	for s in range(1, engine.player_count):
		if not _is_human_seat(s):
			continue
		var pid := LanNetwork.get_peer_id_for_seat(s)
		if pid <= 1:
			continue
		var snap := _build_sanitized_snapshot_for_seat(s)
		LanNetwork.send_snapshot_to_peer(pid, snap)

func _build_sanitized_snapshot_for_seat(seat: int) -> Dictionary:
	var hcounts: Array[int] = []
	for s in range(engine.player_count):
		hcounts.append(engine.hands[s].size())
	var my_turn := (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == seat)
	var has_claim := (engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (seat in engine.pending_claim_seats) and not engine.submitted_claims.has(seat))
	var reveal_res := (engine.phase == MatchEngine.Phase.ROUND_OVER or engine.phase == MatchEngine.Phase.MATCH_OVER)
	var washizu_hands: Array = []
	var washizu_turn_drawn_tid := -1
	if engine.rules.is_washizu():
		for ws in range(engine.player_count):
			if ws == seat:
				washizu_hands.append([])
				continue
			var dt_ws := engine.drawn_tile_id if (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == ws) else -1
			var pool_w: Array[int] = []
			var skipped_w := false
			for htid in engine.hands[ws]:
				var ti := int(htid)
				if dt_ws >= 0 and ti == dt_ws and not skipped_w:
					skipped_w = true
					continue
				pool_w.append(ti)
			MahjongTile.sort_ids(pool_w)
			var masked: Array[int] = []
			for ti in pool_w:
				masked.append(ti if RulesConfig.is_glass_tile(ti) else -1)
			if dt_ws >= 0 and skipped_w:
				var dt_glass := RulesConfig.is_glass_tile(dt_ws)
				masked.append(dt_ws if dt_glass else -1)
				washizu_turn_drawn_tid = dt_ws if dt_glass else -2
			washizu_hands.append(masked)
	return {
		"player_count": engine.player_count,
		"match_mode": engine.rules.match_mode,
		"aka_dora_enabled": engine.rules.aka_dora_enabled,
		"kuitan_allowed": engine.rules.kuitan_allowed,
		"round_wind": engine.round_wind,
		"round_index": engine.round_index,
		"dealer_seat": engine.dealer_seat,
		"honba": engine.honba,
		"riichi_sticks": engine.riichi_sticks,
		"wall_remaining": engine.get_wall_remaining(),
		"dora_indicators": engine.get_dora_indicators(),
		"phase": int(engine.phase),
		"turn_seat": engine.turn_seat,
		"drawn_tile_id": engine.drawn_tile_id if my_turn else -1,
		"last_discard_seat": engine.last_discard_seat,
		"last_discard_tile_id": engine.last_discard_tile_id,
		"scores": engine.scores.duplicate(),
		"is_riichi": engine.is_riichi.duplicate(),
		"discards": engine.discards.duplicate(true),
		"motion_audio": true,
		"melds": engine.melds.duplicate(true),
		"kitas": engine.kitas.duplicate(true),
		"hand_counts": hcounts,
		# Strictly sanitized private data for THIS seat only!
		"my_hand": engine.hands[seat].duplicate(),
		"my_self_actions": engine.get_self_actions(seat) if my_turn else {},
		"my_legal_discards": engine.get_legal_discards(seat) if my_turn else [],
		"my_claim_options": engine.get_claim_options(seat) if has_claim else {},
		"my_furiten": engine.is_furiten(seat),
		"my_riichi_furiten": engine.riichi_furiten[seat],
		"visible_counts34": engine.get_visible_counts34(seat),
		"last_round_result": engine.last_round_result.duplicate(true) if reveal_res else {},
		"match_replay_id": _match_replay_id,
		"final_standings": engine.get_final_standings() if engine.phase == MatchEngine.Phase.MATCH_OVER else [],
		"brawl_mode": engine.rules.brawl_mode,
		"brawl_pot": engine.brawl_pot,
		"brawl_won_seats": engine.brawl_won_seats.duplicate(),
		"brawl_round_wins": engine.brawl_round_wins.duplicate(true),
		"washizu_hands": washizu_hands,
		"washizu_turn_drawn_tid": washizu_turn_drawn_tid,
		"team_scores": engine.team_scores.duplicate(),
		"dual_swap_used": engine.dual_swap_used.duplicate(),
		"duel_stage": engine.duel_stage,
		"duel_attacker": engine.duel_attacker,
		"duel_defender": engine.duel_defender,
		"duel_b_round": engine.duel_b_round,
		"duel_b_guesses": engine.duel_b_guesses.duplicate(),
		"duel_b_drawn": engine.duel_b_drawn.duplicate(),
		"duel_b_history": engine.duel_b_history.duplicate(true),
		"duel_b_outcome": engine.duel_b_outcome,
		"ally_draw": engine.drawn_tile_id if engine.rules.is_teammate(seat, engine.turn_seat) and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.drawn_tile_id in engine.hands[engine.turn_seat] else -1,
		"ally_seat": engine.rules.teammate_of(seat) if engine.rules.is_dual_2v2() else -1,
		"ally_hand": engine.hands[engine.rules.teammate_of(seat)].duplicate() if engine.rules.is_dual_2v2() else [],
	}

func _on_net_snapshot_received(snap: Dictionary) -> void:
	if not _is_lan_client:
		return
	var live := _client_snap_received and int(snap.get("round_wind", -1)) == engine.round_wind and int(snap.get("round_index", -1)) == engine.round_index and int(snap.get("honba", -1)) == engine.honba
	var previous := 0
	for river in engine.discards:
		previous += river.size()
	_client_snap_received = true
	var incoming_id := int(snap.get("match_replay_id", _match_replay_id))
	if incoming_id != _match_replay_id:
		_match_stats_recorded = false
		_komachi_gain = 0
	_match_replay_id = incoming_id
	_client_action_sent = false
	_riichi_arm_mode = false

	var pcount: int = int(snap.get("player_count", 4))
	engine.rules = RulesConfig.from_mode(str(snap.get("match_mode", "4p_east")))
	engine.rules.aka_dora_enabled = bool(snap.get("aka_dora_enabled", true))
	engine.rules.kuitan_allowed = bool(snap.get("kuitan_allowed", true))
	var sb_mode := str(snap.get("brawl_mode", ""))
	if sb_mode != "":
		engine.rules.brawl_mode = sb_mode
	engine.player_count = pcount
	var next_rw := int(snap.get("round_wind", 0))
	var next_ri := int(snap.get("round_index", 0))
	var next_hb := int(snap.get("honba", 0))
	if next_rw != engine.round_wind or next_ri != engine.round_index or next_hb != engine.honba:
		_manual_hand_order.clear()
	engine.round_wind = next_rw
	engine.round_index = next_ri
	engine.dealer_seat = int(snap.get("dealer_seat", 0))
	engine.honba = next_hb
	engine.riichi_sticks = int(snap.get("riichi_sticks", 0))
	engine.phase = int(snap.get("phase", 0)) as MatchEngine.Phase
	engine.turn_seat = int(snap.get("turn_seat", 0))
	engine.drawn_tile_id = int(snap.get("drawn_tile_id", -1))
	engine.last_discard_seat = int(snap.get("last_discard_seat", -1))
	engine.last_discard_tile_id = int(snap.get("last_discard_tile_id", -1))

	# Mirror wall count & dora indicators for UI rendering
	engine.wall.clear()
	engine.wall.resize(int(snap.get("wall_remaining", 0)))
	var d_inds: Array = snap.get("dora_indicators", [])
	engine.dora_count = maxi(1, d_inds.size())
	engine.dead_wall.clear()
	engine.dead_wall.resize(14)
	engine.dead_wall.fill(-1)
	for i in range(mini(d_inds.size(), 5)):
		engine.dead_wall[4 + i] = int(d_inds[i])

	engine.scores.clear()
	for sc in snap.get("scores", []):
		engine.scores.append(int(sc))
	engine.is_riichi.clear()
	for ir in snap.get("is_riichi", []):
		engine.is_riichi.append(bool(ir))
	engine.discards = snap.get("discards", [])
	engine.melds = snap.get("melds", [])
	engine.kitas = snap.get("kitas", [])

	engine.brawl_pot = int(snap.get("brawl_pot", 100000))
	engine.brawl_won_seats.clear()
	for bws in snap.get("brawl_won_seats", []):
		engine.brawl_won_seats.append(bool(bws))
	while engine.brawl_won_seats.size() < pcount:
		engine.brawl_won_seats.append(false)
	engine.brawl_round_wins = (snap.get("brawl_round_wins", []) as Array).duplicate(true)
	_client_washizu_turn_drawn_tid = int(snap.get("washizu_turn_drawn_tid", -1))
	engine.team_scores.clear()
	for ts in snap.get("team_scores", [50000, 50000]):
		engine.team_scores.append(int(ts))
	if engine.team_scores.size() < 2:
		engine.team_scores = [50000, 50000]
	engine.dual_swap_used.clear()
	for dsu in snap.get("dual_swap_used", [false, false]):
		engine.dual_swap_used.append(bool(dsu))
	engine.duel_stage = str(snap.get("duel_stage", "A"))
	engine.duel_attacker = int(snap.get("duel_attacker", -1))
	engine.duel_defender = int(snap.get("duel_defender", -1))
	engine.duel_b_round = int(snap.get("duel_b_round", 0))
	engine.duel_b_guesses.clear()
	for dg in snap.get("duel_b_guesses", []):
		engine.duel_b_guesses.append(int(dg))
	engine.duel_b_drawn.clear()
	for dd in snap.get("duel_b_drawn", []):
		engine.duel_b_drawn.append(int(dd))
	engine.duel_b_history = snap.get("duel_b_history", []).duplicate(true)
	engine.duel_b_outcome = str(snap.get("duel_b_outcome", ""))

	# Populate own real hand, ally hand in 2v2, & opaque placeholder counts for opponents
	var ally_s: int = int(snap.get("ally_seat", -1))
	var ally_h: Array = snap.get("ally_hand", [])
	_net_ally_draw = int(snap.get("ally_draw", -1))
	if not engine.rules.is_teammate(_local_seat, engine.turn_seat) or _net_ally_draw not in ally_h:
		_net_ally_draw = -1
	var washizu_h: Array = snap.get("washizu_hands", [])
	var hcounts: Array = snap.get("hand_counts", [])
	engine.hands = []
	for s in range(pcount):
		if s == _local_seat:
			var mh: Array[int] = []
			for tid in snap.get("my_hand", []):
				mh.append(int(tid))
			engine.hands.append(mh)
		elif engine.rules.is_dual_2v2() and s == ally_s and not ally_h.is_empty():
			var ah: Array[int] = []
			for tid in ally_h:
				ah.append(int(tid))
			engine.hands.append(ah)
		elif engine.rules.is_washizu() and s < washizu_h.size() and typeof(washizu_h[s]) == TYPE_ARRAY and not (washizu_h[s] as Array).is_empty():
			var wh_arr: Array[int] = []
			for tid in washizu_h[s]:
				wh_arr.append(int(tid))
			engine.hands.append(wh_arr)
		else:
			var dummy: Array[int] = []
			dummy.resize(int(hcounts[s]) if s < hcounts.size() else 13)
			dummy.fill(-1)
			engine.hands.append(dummy)

	_client_self_actions = snap.get("my_self_actions", {})
	_client_legal_discards.clear()
	for lid in snap.get("my_legal_discards", []):
		_client_legal_discards.append(int(lid))
	_client_claim_options = snap.get("my_claim_options", {})
	_client_furiten = bool(snap.get("my_furiten", false))
	_client_riichi_furiten = bool(snap.get("my_riichi_furiten", false))
	_client_visible_counts34.clear()
	for vc in snap.get("visible_counts34", []):
		_client_visible_counts34.append(int(vc))
	engine.last_round_result = snap.get("last_round_result", {})
	_client_final_standings.clear()
	for st in snap.get("final_standings", []):
		_client_final_standings.append(st)

	_update_dynamic_bgm()
	var total := 0
	for river in engine.discards:
		total += river.size()
	var source := engine.last_discard_seat
	var tid := engine.last_discard_tile_id
	if live and total == previous + 1 and source >= 0 and source < pcount and tid >= 0 and not engine.discards[source].is_empty() and int(engine.discards[source].back().get("tile_id", -1)) == tid:
		_animate_play(source, tid, bool(snap.get("motion_audio", false)))
	else:
		_refresh_all()
	if not live and total == 0 and engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION: _deal_motion()
	if _try_auto_human_action():
		return

	if engine.phase == MatchEngine.Phase.ROUND_OVER and not engine.last_round_result.is_empty():
		if is_instance_valid(_brawl_modal_overlay):
			_brawl_modal_overlay.visible = false
		_show_round_result()
	elif engine.phase == MatchEngine.Phase.MATCH_OVER:
		if is_instance_valid(_brawl_modal_overlay):
			_brawl_modal_overlay.visible = false
		_show_match_end()
	elif engine.phase == MatchEngine.Phase.DUEL_B_GUESS and engine.duel_defender == _local_seat and not _client_action_sent:
		_clear_cinema()
		_result_overlay.visible = false
		_round_stats_recorded = false
		_open_duel_b_guess_modal()
	else:
		_clear_cinema()
		_result_overlay.visible = false
		_round_stats_recorded = false

func _on_net_fx_event_received(ev: Dictionary) -> void:
	if not _is_lan_client:
		return
	var etype := str(ev.get("type", ""))
	var s: int = int(ev.get("seat", 0))
	match etype:
		"clack":
			if bool(ev.get("snapshot_sound", false)):
				return
			SfxManager.play("snap" if Settings.crisp_discard else "clack")
			if Settings.discard_shake_enabled:
				_vfx.trigger_shake(1.5, 0.06)
		"riichi":
			SfxManager.play("riichi")
			if s >= 0 and s < seat_chars.size():
				var prof := seat_chars[s]
				SfxManager.play_voice(prof, "riichi")
				_bounce_seat_hud(s)
				_show_bubble(s, prof.get_line("riichi"))
				_riichi_portrait(prof)
		"call":
			_announce_call_fx(s, str(ev.get("call_type", "pon")))
		"win":
			if bool(ev.get("outage",false)): return
			_announce_win_fx(s, str(ev.get("win_type", "tsumo")))
		"disconnect_ai":
			_show_bubble(s, I18n.t("lan_disconnect_ai", {"name": str(ev.get("name", "Player"))}))
		"duel_stage_b":
			SfxManager.play("riichi")
			if s >= 0 and s < seat_chars.size():
				var prof_b := seat_chars[s]
				SfxManager.play_voice(prof_b, "riichi")
				_bounce_seat_hud(s)
				_show_bubble(s, I18n.t("brawl_stage_b"))
				_vfx.show_cutin(prof_b, I18n.t("brawl_stage_b"), I18n.t("brawl_duel_sub"), 0.95)
		"duel_caught":
			SfxManager.play("yakuman")
			_vfx.show_call_banner(I18n.t("brawl_b_hit_banner"), NeonStyle.NEON_CYAN, Vector2(480, 220))
		"duel_miss":
			SfxManager.play("call")
			var ds: Array[String] = []
			for dtid in ev.get("drawn", []):
				ds.append(MahjongTile.code_of(int(dtid), engine.rules.aka_dora_enabled))
			_vfx.show_call_banner(I18n.t("brawl_b_miss_fmt", {"tiles": " ".join(ds)}), NeonStyle.NEON_MAGENTA, Vector2(480, 220))

func _on_net_client_action_received(seat: int, act: Dictionary) -> void:
	if not _is_lan_host:
		return
	var kind := str(act.get("action", ""))
	if kind == "claim":
		_apply_authoritative_claim(seat, act.get("claim", {"type": "skip"}))
	elif kind == "dual_swap":
		if engine.do_dual_swap(seat, int(act.get("my_tid", -1)), int(act.get("ally_tid", -1))):
			SfxManager.play("pon")
			LanNetwork.broadcast_fx_event({"type": "call", "seat": seat, "call_type": "pon"})
			_refresh_all()
	elif kind == "duel_b_guess":
		var g_arr: Array[int] = []
		for gt in act.get("guesses", []):
			g_arr.append(int(gt))
		_apply_authoritative_duel_b_guess(seat, g_arr)
	else:
		_apply_authoritative_self_action(seat, act)

func _on_net_client_next_round_received(_seat: int) -> void:
	if not _is_lan_host:
		return
	if engine.phase == MatchEngine.Phase.ROUND_OVER:
		_advance_round_as_authority()

func _on_net_peer_disconnected_takeover(seat: int, player_name: String) -> void:
	if not _is_lan_host:
		return
	_show_bubble(seat, I18n.t("lan_disconnect_ai", {"name": player_name}))
	_refresh_all()
	_schedule_next_step(0.35)

# ==================== TRAINING MODE (AI / UNDO / OPEN HANDS / WALL) ====================

func _build_training_ui() -> void:
	# Top-right Training Toolbar (between Top seat HUD & Settings Gear)
	_train_bar = HBoxContainer.new()
	_train_bar.position = Vector2(546, 8)
	_train_bar.size = Vector2(362, 34)
	_train_bar.alignment = BoxContainer.ALIGNMENT_END
	_train_bar.add_theme_constant_override("separation", 5)
	_shake_root.add_child(_train_bar)

	_train_ai_btn = NeonStyle.make_button("", NeonStyle.NEON_MAGENTA, Vector2(72, 30), 12)
	_train_ai_btn.pressed.connect(func():
		SfxManager.play("hover")
		_training_ai_enabled = not _training_ai_enabled
		Settings.training_ai_enabled = _training_ai_enabled
		Settings.save_settings()
		_live_analysis_sig = ""
		_refresh_training_controls()
		_refresh_player_hand()
	)
	_train_bar.add_child(_train_ai_btn)

	_train_undo_btn = NeonStyle.make_button("", NeonStyle.NEON_CYAN, Vector2(54, 30), 12)
	_train_undo_btn.pressed.connect(func():
		_undo_training_step()
	)
	_train_bar.add_child(_train_undo_btn)

	_train_hands_btn = NeonStyle.make_button("", NeonStyle.NEON_AMBER, Vector2(72, 30), 12)
	_train_hands_btn.pressed.connect(func():
		SfxManager.play("hover")
		_training_reveal_hands = not _training_reveal_hands
		Settings.training_reveal_hands = _training_reveal_hands
		Settings.save_settings()
		_refresh_training_controls()
		_sync_table_3d()
	)
	_train_bar.add_child(_train_hands_btn)

	_train_wall_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(72, 30), 12)
	_train_wall_btn.pressed.connect(func():
		SfxManager.play("hover")
		_training_show_wall = not _training_show_wall
		Settings.training_show_wall = _training_show_wall
		Settings.save_settings()
		_refresh_training_controls()
		_refresh_training_wall_panel()
	)
	_train_bar.add_child(_train_wall_btn)

	_train_save_bm_btn = NeonStyle.make_button("", Color("#4ea8de"), Vector2(74, 30), 12)
	_train_save_bm_btn.pressed.connect(func():
		_on_training_bookmark_pressed()
	)
	_train_bar.add_child(_train_save_bm_btn)

	# Training Mode indicator badge in bottom-right corner
	_train_badge = PanelContainer.new()
	_train_badge.position = Vector2(874, 504)
	_train_badge.custom_minimum_size = Vector2(76, 26)
	_train_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsb := NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0a1d17", 0.92), 1, 3)
	bsb.content_margin_left = 7
	bsb.content_margin_right = 7
	_train_badge.add_theme_stylebox_override("panel", bsb)
	_shake_root.add_child(_train_badge)

	_train_badge_lbl = Label.new()
	_train_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_train_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(_train_badge_lbl, 12, NeonStyle.NEON_GREEN)
	_train_badge.add_child(_train_badge_lbl)

	# On-hand bookmark overlay & Claim bar
	_train_bookmark_layer = Control.new()
	_train_bookmark_layer.position = Vector2(112, 418)
	_train_bookmark_layer.size = Vector2(624, 122)
	_train_bookmark_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_train_bookmark_layer.z_index = 14
	_shake_root.add_child(_train_bookmark_layer)

	_train_claim_bar = VBoxContainer.new()
	_train_claim_bar.position = Vector2(740, 336)
	_train_claim_bar.size = Vector2(210, 126)
	_train_claim_bar.alignment = BoxContainer.ALIGNMENT_END
	_train_claim_bar.add_theme_constant_override("separation", 4)
	_train_claim_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_train_claim_bar.z_index = 14
	_shake_root.add_child(_train_claim_bar)

	# Floating Live Master AI Analysis Card (top-left-center gap between Dora & Top HUD)
	_train_ai_panel = PanelContainer.new()
	_train_ai_panel.position = Vector2(188, 8)
	_train_ai_panel.size = Vector2(238, 152)
	_train_ai_panel.visible = false
	_train_ai_panel.z_index = 18
	_train_ai_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0d1324", 0.90), 2, 6))
	_shake_root.add_child(_train_ai_panel)

	var ai_vb := VBoxContainer.new()
	ai_vb.add_theme_constant_override("separation", 4)
	_train_ai_panel.add_child(ai_vb)

	var ai_hdr := HBoxContainer.new()
	ai_hdr.add_theme_constant_override("separation", 4)
	ai_hdr.mouse_default_cursor_shape = Control.CURSOR_MOVE
	ai_vb.add_child(ai_hdr)
	_make_panel_draggable(_train_ai_panel, ai_hdr)

	var ai_pip := ColorRect.new()
	ai_pip.custom_minimum_size = Vector2(4, 10)
	ai_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ai_pip.color = NeonStyle.NEON_MAGENTA
	ai_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ai_hdr.add_child(ai_pip)

	_train_ai_title_lbl = Label.new()
	_train_ai_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_train_ai_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_train_ai_title_lbl, 12, NeonStyle.NEON_MAGENTA)
	ai_hdr.add_child(_train_ai_title_lbl)

	_train_ai_body = VBoxContainer.new()
	_train_ai_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_train_ai_body.add_theme_constant_override("separation", 3)
	ai_vb.add_child(_train_ai_body)

	# Floating Wall Inspector Panel (top-right gap below toolbar, clearing Top & Right HUDs)
	_train_wall_panel = PanelContainer.new()
	_train_wall_panel.position = Vector2(534, 46)
	_train_wall_panel.size = Vector2(322, 174)
	_train_wall_panel.visible = false
	_train_wall_panel.z_index = 18
	_train_wall_panel.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_GREEN, Color("#0a1622", 0.90), 2, 6))
	_shake_root.add_child(_train_wall_panel)

	var wall_vb := VBoxContainer.new()
	wall_vb.add_theme_constant_override("separation", 4)
	_train_wall_panel.add_child(wall_vb)

	var wall_hdr := HBoxContainer.new()
	wall_hdr.add_theme_constant_override("separation", 6)
	wall_hdr.mouse_default_cursor_shape = Control.CURSOR_MOVE
	wall_vb.add_child(wall_hdr)
	_make_panel_draggable(_train_wall_panel, wall_hdr)

	var w_pip := ColorRect.new()
	w_pip.custom_minimum_size = Vector2(4, 10)
	w_pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	w_pip.color = NeonStyle.NEON_GREEN
	w_pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall_hdr.add_child(w_pip)

	_train_wall_title_lbl = Label.new()
	_train_wall_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_train_wall_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_train_wall_title_lbl, 12, NeonStyle.NEON_GREEN)
	wall_hdr.add_child(_train_wall_title_lbl)

	var next_pill := PanelContainer.new()
	next_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nsb := NeonStyle.panel(NeonStyle.NEON_AMBER, Color("#24190a", 0.92), 1, 2)
	nsb.content_margin_left = 5
	nsb.content_margin_right = 5
	next_pill.add_theme_stylebox_override("panel", nsb)
	wall_hdr.add_child(next_pill)

	_train_wall_next_lbl = Label.new()
	_train_wall_next_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	NeonStyle.apply_label(_train_wall_next_lbl, 12, NeonStyle.NEON_AMBER)
	next_pill.add_child(_train_wall_next_lbl)

	_train_wall_grid = GridContainer.new()
	_train_wall_grid.columns = 18
	_train_wall_grid.add_theme_constant_override("h_separation", 1)
	_train_wall_grid.add_theme_constant_override("v_separation", 1)
	wall_vb.add_child(_train_wall_grid)

	var w_div := ColorRect.new()
	w_div.custom_minimum_size = Vector2(0, 1)
	w_div.color = Color("#243d52")
	wall_vb.add_child(w_div)

	_train_wall_dead_row = HBoxContainer.new()
	_train_wall_dead_row.add_theme_constant_override("separation", 3)
	wall_vb.add_child(_train_wall_dead_row)

	_train_wall_dead_row2 = HBoxContainer.new()
	_train_wall_dead_row2.add_theme_constant_override("separation", 3)
	wall_vb.add_child(_train_wall_dead_row2)

	_refresh_training_controls()

func _make_panel_draggable(panel: Control, handle: Control) -> void:
	var drag_state := {"dragging": false, "offset": Vector2.ZERO}
	handle.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				drag_state["dragging"] = true
				drag_state["offset"] = panel.get_global_mouse_position() - panel.position
			else:
				drag_state["dragging"] = false
		elif ev is InputEventMouseMotion and bool(drag_state["dragging"]):
			var target_pos: Vector2 = panel.get_global_mouse_position() - (drag_state["offset"] as Vector2)
			target_pos.x = clampf(target_pos.x, 0.0, maxf(0.0, 960.0 - panel.size.x))
			target_pos.y = clampf(target_pos.y, 0.0, maxf(0.0, 540.0 - panel.size.y))
			panel.position = target_pos
	)

func _refresh_training_controls() -> void:
	if not _is_training_mode:
		return
	if _train_badge_lbl != null:
		_train_badge_lbl.text = I18n.t("train_mode_tag")
	if _train_ai_btn != null:
		_train_ai_btn.text = I18n.t("train_ai_btn")
		NeonStyle.apply_button_style(_train_ai_btn, NeonStyle.NEON_MAGENTA if _training_ai_enabled else Color("#3a4966"), 12)
	if _train_undo_btn != null:
		_train_undo_btn.text = I18n.t("train_undo_btn")
		var can_undo := (not _undo_stack.is_empty()) and (engine.phase != MatchEngine.Phase.MATCH_OVER)
		_train_undo_btn.disabled = not can_undo
		_train_undo_btn.tooltip_text = I18n.t("train_undo_count_tip", {"n": _undo_stack.size()}) if can_undo else I18n.t("train_undo_empty")
		NeonStyle.apply_button_style(_train_undo_btn, NeonStyle.NEON_CYAN if can_undo else Color("#3a4966"), 12)
	if _train_hands_btn != null:
		_train_hands_btn.text = I18n.t("train_hands_btn")
		NeonStyle.apply_button_style(_train_hands_btn, NeonStyle.NEON_AMBER if _training_reveal_hands else Color("#3a4966"), 12)
	if _train_wall_btn != null:
		_train_wall_btn.text = I18n.t("train_wall_btn")
		NeonStyle.apply_button_style(_train_wall_btn, NeonStyle.NEON_GREEN if _training_show_wall else Color("#3a4966"), 12)
	if _train_save_bm_btn != null:
		var dkey := _training_bookmark_dedup_key()
		var bm_saved := (dkey != "") and (not StatsManager.find_bookmark_by_dedup_key(dkey).is_empty())
		_train_save_bm_btn.text = I18n.t("bm_saved_btn") if bm_saved else I18n.t("bm_add_btn")
		_train_save_bm_btn.tooltip_text = I18n.t("bm_saved_tip") if bm_saved else I18n.t("bm_add_tip")
		NeonStyle.apply_button_style(_train_save_bm_btn, NeonStyle.NEON_AMBER if bm_saved else Color("#4ea8de"), 12)
	if _train_ai_panel != null:
		_train_ai_panel.visible = _training_ai_enabled
		if _train_ai_title_lbl != null:
			_train_ai_title_lbl.text = I18n.t("train_ai_panel_title")

func _start_from_pending_bookmark() -> void:
	var snap := GameSession.pending_training_snapshot.duplicate(true)
	GameSession.clear_pending_training_bookmark()
	_riichi_arm_mode = false
	_round_stats_recorded = false
	_match_stats_recorded = false
	_match_replay_id = int(Time.get_unix_time_from_system())
	_manual_hand_order.clear()
	_undo_stack.clear()
	_live_analysis_sig = ""
	_live_analysis_cache = {}
	_mjai_epoch += 1
	_mjai_waiting = false
	if _mjai_bridge != null:
		_mjai_bridge.reset_game()
	_clear_cinema()
	_result_overlay.visible = false
	engine.rules = GameSession.build_rules_config()
	engine.restore_snapshot(snap)
	if snap.has("_resume_replay_log") and typeof(snap["_resume_replay_log"]) == TYPE_ARRAY:
		engine.replay_log.clear()
		for rev in snap["_resume_replay_log"]:
			if typeof(rev) == TYPE_DICTIONARY:
				engine.replay_log.append((rev as Dictionary).duplicate(true))
		_undo_stack.clear()
	_update_dynamic_bgm()
	_refresh_all()
	var human_ready := (
		(engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat)
		or (engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat))
	)
	if not human_ready:
		_schedule_next_step(0.25)

# Pin the choice before the action, even if B is pressed during an opponent's turn.
func _refresh_live_bookmark() -> void:
	if _live_btn == null:
		return
	var enabled := not (engine.rules.is_brawl() or lab_mode or recording or _is_training_mode or _is_lan_client)
	_live_btn.visible = enabled
	_top_bar.position.x = 874 if enabled else 914
	_top_bar.size.x = 76 if enabled else 36
	if not enabled:
		return
	var own_turn := engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat
	var claim := (engine.phase == MatchEngine.Phase.WAIT_CLAIMS
		and _local_seat in engine.pending_claim_seats and not engine.submitted_claims.has(_local_seat))
	if own_turn or claim:
		_live_target = engine.replay_log.size()
	_live_btn.disabled = _live_target < 1 or engine.phase in [MatchEngine.Phase.ROUND_OVER, MatchEngine.Phase.MATCH_OVER]
	var saved := _live_marks.has(_live_target)
	var ink := NeonStyle.NEON_AMBER if saved else Color("#b8c8df")
	_live_btn.icon = NeonStyle.get_bookmark_tex(ink, ink if saved else Color("#253651"), ink, Vector2i(14, 20))
	var tip := "bm_live_remove" if saved else ("bm_live_add" if own_turn or claim else "bm_live_last")
	_live_btn.tooltip_text = I18n.t("bm_live_add" if _live_btn.disabled else tip)

func _toggle_live_bookmark() -> bool:
	if _live_btn == null or not _live_btn.is_visible_in_tree() or _live_btn.disabled:
		return false
	for panel in [_settings_overlay, _result_overlay, _brawl_modal_overlay, _opening, _outage, _reveal]:
		if is_instance_valid(panel) and panel.is_visible_in_tree():
			return false
	if _live_marks.has(_live_target):
		var id := str(_live_marks[_live_target].get("id", ""))
		if id != "" and not StatsManager.delete_bookmark(id):
			_live_btn.tooltip_text = I18n.t("bm_live_error")
			return true
		_live_marks.erase(_live_target)
	else:
		var data := _current_round_slice()
		if data.is_empty():
			return false
		var steps: Array = data["steps"]
		var step := steps.size() - (engine.replay_log.size() - _live_target)
		if step < 1 or step > steps.size():
			return false
		var state := ReplayAnalyzer.build_engine_at(data, step)
		var mark := {
			"source": "live", "match_id": _match_replay_id,
			"dedup_key": StatsManager.replay_bookmark_key(_match_replay_id, data["start"], step),
			"match_mode": engine.rules.match_mode, "player_count": engine.player_count,
			"local_seat": _local_seat, "chars": _build_replay_meta(false)["chars"],
			"round_wind": state.round_wind, "round_index": state.round_index, "honba": state.honba,
			"step_idx": step, "turn_num": state.turns_taken[_local_seat] + 1,
			"hand_preview": state.hands[_local_seat].duplicate(),
			"drawn_tile": state.drawn_tile_id if state.turn_seat == _local_seat else -1,
			"dora_indicators": state.get_dora_indicators(), "note": "",
			"round_data": data,
		}
		# Keep unrevealed LAN hands and the wall off disk until the round ends.
		var saved := mark if _is_lan_host else StatsManager.save_live_bookmark(mark)
		if saved.is_empty():
			_live_btn.tooltip_text = I18n.t("bm_live_error")
			return true
		saved.erase("round_data")
		_live_marks[_live_target] = saved
	_refresh_live_bookmark()
	SfxManager.play("hover")
	return true

# A pre-discard bookmark is playable immediately. Complete its replay so review
# can compare the actual choice with AI and continue past it, even after deletion of the match.
func _finish_live_bookmarks() -> void:
	_live_target = -1
	if _live_marks.is_empty():
		return
	var data := _current_round_slice()
	for mark: Dictionary in _live_marks.values():
		mark["round_data"] = data
		if StatsManager.save_live_bookmark(mark).is_empty():
			push_warning("Could not complete live bookmark %s" % mark["dedup_key"])
	_live_marks.clear()

func _current_round_slice() -> Dictionary:
	var start_idx := -1
	for i in range(engine.replay_log.size() - 1, -1, -1):
		if str(engine.replay_log[i].get("event", "")) == "round_start":
			start_idx = i
			break
	if start_idx < 0:
		return {}
	return {
		"start": (engine.replay_log[start_idx] as Dictionary).duplicate(true),
		"steps": engine.replay_log.slice(start_idx + 1).duplicate(true),
	}

func _training_bookmark_dedup_key() -> String:
	var rdata := _current_round_slice()
	if rdata.is_empty():
		return ""
	var steps: Array = rdata.get("steps", [])
	return "training:%d:%d:%d:%d:%d" % [
		_match_replay_id,
		engine.round_wind,
		engine.round_index,
		engine.honba,
		steps.size(),
	]

func _on_training_bookmark_pressed() -> void:
	if not _is_training_mode:
		return
	var rdata := _current_round_slice()
	if rdata.is_empty():
		return
	var dkey := _training_bookmark_dedup_key()
	var existing := StatsManager.find_bookmark_by_dedup_key(dkey)
	if not existing.is_empty():
		SfxManager.play("hover")
		_open_training_bm_note_dialog(existing)
		return

	var steps: Array = rdata.get("steps", [])
	var meta := _build_replay_meta(false, 0)
	var analysis := _compute_live_training_analysis()
	var has_ai := bool(analysis.get("valid", false))
	var drawn_t := engine.drawn_tile_id if (engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat) else -1
	var turn_num := 1
	if _local_seat >= 0 and _local_seat < engine.turns_taken.size():
		turn_num = int(engine.turns_taken[_local_seat]) + 1
	var bm := {
		"dedup_key": dkey,
		"source": "training",
		"note": "",
		"match_mode": engine.rules.match_mode,
		"player_count": engine.player_count,
		"local_seat": _local_seat,
		"chars": meta.get("chars", []),
		"round_wind": engine.round_wind,
		"round_index": engine.round_index,
		"honba": engine.honba,
		"round_idx": 0,
		"step_idx": steps.size(),
		"turn_num": turn_num,
		"hand_preview": (engine.hands[_local_seat] as Array).duplicate(),
		"drawn_tile": drawn_t,
		"dora_indicators": engine.get_dora_indicators(),
		"ai_grade": "pending" if has_ai else "",
		"ai_best": (analysis.get("best", {}) as Dictionary).duplicate(true) if has_ai else {},
		"ai_actual": {},
		"ai_actual_prob": 0.0,
		"ai_is_best": false,
		"round_data": rdata,
		"engine_snapshot": engine.export_snapshot(),
	}
	StatsManager.save_bookmark(bm)
	SfxManager.play("clack")
	_refresh_training_controls()

func _open_training_bm_note_dialog(bm: Dictionary) -> void:
	var refresh_cb := func():
		_refresh_training_controls()
	NeonStyle.open_bookmark_note_dialog(self, bm, refresh_cb, refresh_cb)

func _clear_training_analysis_overlays() -> void:
	if _train_bookmark_layer != null:
		for c in _train_bookmark_layer.get_children():
			_train_bookmark_layer.remove_child(c)
			c.queue_free()
	if _train_claim_bar != null:
		for c in _train_claim_bar.get_children():
			_train_claim_bar.remove_child(c)
			c.queue_free()
	if _train_ai_panel != null:
		_train_ai_panel.visible = _training_ai_enabled

func _push_undo_snapshot() -> void:
	if not _is_training_mode:
		return
	_undo_stack.append({
		"engine": engine.export_snapshot(),
		"manual_hand_order": _manual_hand_order.duplicate(),
	})
	if _undo_stack.size() > 80:
		_undo_stack.pop_front()

func _undo_training_step() -> void:
	if not _is_training_mode or _undo_stack.is_empty() or engine.phase == MatchEngine.Phase.MATCH_OVER:
		return
	SfxManager.play("hover")
	_busy_waiting = false
	_mjai_waiting = false
	_mjai_epoch += 1
	if _mjai_bridge != null:
		_mjai_bridge.reset_game()
	_ai_timer = 0.0
	_clear_cinema()
	_result_overlay.visible = false
	_chi_picker_panel.visible = false
	_wait_helper_panel.visible = false
	for s in range(4):
		_seat_bubble_timers[s] = 0.0
		if s < _seat_bubbles.size():
			_seat_bubbles[s].visible = false
	if _vfx != null:
		_vfx.clear_active_fx()

	var snap: Dictionary = _undo_stack.pop_back()
	engine.restore_snapshot(snap["engine"])
	_manual_hand_order.clear()
	for v in snap.get("manual_hand_order", []):
		_manual_hand_order.append(int(v))
	_riichi_arm_mode = false
	_hovered_tile_id = -1
	_round_stats_recorded = false
	_live_analysis_sig = ""
	_live_analysis_cache.clear()
	if _table_3d != null:
		_table_3d.highlight_tile_type(-1)
	_highlight_dora_tray(-1)
	_update_dynamic_bgm()
	_refresh_all()

func _compute_live_training_analysis() -> Dictionary:
	var aka := engine.rules.aka_dora_enabled
	if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION and engine.turn_seat == _local_seat:
		var acts := engine.get_self_actions(_local_seat)
		var sig := "self:%d:%d:%d:%d:%d:%s:%s:%s" % [
			engine.round_wind, engine.round_index, engine.honba,
			engine.get_wall_remaining(), engine.drawn_tile_id,
			str(engine.hands[_local_seat]), str(engine.melds[_local_seat].size()),
			str(engine.forbidden_discard_types),
		]
		if sig == _live_analysis_sig and not _live_analysis_cache.is_empty():
			return _live_analysis_cache
		_live_analysis_sig = sig

		if bool(acts.get("can_tsumo", false)):
			var t_tid := engine.drawn_tile_id
			var best_t := {"key": "tsumo", "action": "tsumo", "tile_type": t_tid >> 2, "tile_id": t_tid, "prob": 1.0, "rank_idx": 0}
			_live_analysis_cache = {"valid": true, "kind": "tsumo", "seat": _local_seat, "aka": aka, "best": best_t, "candidates": [best_t]}
			return _live_analysis_cache

		if engine.is_riichi[_local_seat] and (acts.get("ankan_types", []) as Array).is_empty() and (acts.get("kita_tiles", []) as Array).is_empty():
			_live_analysis_cache = {"valid": false, "status": "riichi_locked"}
			return _live_analysis_cache

		var raw := NnAi3P.analyze_self_action(engine, _local_seat, acts, "master") if engine.rules.is_sanma() else NnAi4P.analyze_self_action(engine, _local_seat, acts, "master")
		if bool(raw.get("valid", false)):
			raw["aka"] = aka
			_live_analysis_cache = raw
			return _live_analysis_cache
		_live_analysis_cache = {"valid": false, "status": "waiting"}
		return _live_analysis_cache

	if engine.phase == MatchEngine.Phase.WAIT_CLAIMS and (_local_seat in engine.pending_claim_seats) and not engine.submitted_claims.has(_local_seat):
		var opts := engine.get_claim_options(_local_seat)
		var sig := "claim:%d:%d:%d:%d:%d:%s" % [
			engine.round_wind, engine.round_index, engine.honba,
			engine.get_wall_remaining(), engine.last_discard_tile_id,
			str(engine.hands[_local_seat]),
		]
		if sig == _live_analysis_sig and not _live_analysis_cache.is_empty():
			return _live_analysis_cache
		_live_analysis_sig = sig

		if bool(opts.get("can_ron", false)):
			var r_tid := engine.chankan_tile_id if engine.chankan_mode else engine.last_discard_tile_id
			var best_r := {"key": "ron", "action": "ron", "tile_type": r_tid >> 2, "tile_id": r_tid, "prob": 1.0, "rank_idx": 0}
			_live_analysis_cache = {"valid": true, "kind": "ron", "seat": _local_seat, "aka": aka, "called_tile_id": r_tid, "best": best_r, "candidates": [best_r]}
			return _live_analysis_cache

		var raw_c := NnAi3P.analyze_claim_action(engine, _local_seat, opts, "master") if engine.rules.is_sanma() else NnAi4P.analyze_claim_action(engine, _local_seat, opts, "master")
		if bool(raw_c.get("valid", false)):
			raw_c["aka"] = aka
			_live_analysis_cache = raw_c
			return _live_analysis_cache
		_live_analysis_cache = {"valid": false, "status": "waiting"}
		return _live_analysis_cache

	_live_analysis_sig = ""
	_live_analysis_cache = {"valid": false, "status": "waiting"}
	return _live_analysis_cache

func _render_training_ai_panel(analysis: Dictionary) -> void:
	if _train_ai_panel == null or _train_ai_body == null:
		return
	_train_ai_panel.visible = _training_ai_enabled
	if not _training_ai_enabled:
		return
	for c in _train_ai_body.get_children():
		_train_ai_body.remove_child(c)
		c.queue_free()

	if not bool(analysis.get("valid", false)):
		var msg := Label.new()
		msg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if I18n.current_locale == "en" else TextServer.AUTOWRAP_ARBITRARY
		msg.text = I18n.t("train_ai_riichi_locked") if str(analysis.get("status", "")) == "riichi_locked" else I18n.t("train_ai_waiting")
		NeonStyle.apply_label(msg, 12, NeonStyle.TEXT_DIM)
		_train_ai_body.add_child(msg)
		return

	var aka := bool(analysis.get("aka", engine.rules.aka_dora_enabled))
	var akind := str(analysis.get("kind", "self"))

	if akind == "tsumo" or akind == "ron":
		var win_card := PanelContainer.new()
		var wcol := NeonStyle.NEON_GREEN if akind == "tsumo" else NeonStyle.NEON_CRIMSON
		win_card.add_theme_stylebox_override("panel", NeonStyle.panel(wcol, Color("#152036", 0.94), 1, 5))
		var whb := HBoxContainer.new()
		whb.add_theme_constant_override("separation", 6)
		win_card.add_child(whb)
		var wtid := int(analysis["best"].get("tile_id", -1))
		if wtid >= 0:
			var wic := TextureRect.new()
			wic.texture = TileAtlas.get_hand_tex(wtid, aka)
			wic.custom_minimum_size = Vector2(16, 22)
			wic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			wic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			wic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			whb.add_child(wic)
		var wl := Label.new()
		wl.text = I18n.t("train_ai_tsumo_ready" if akind == "tsumo" else "train_ai_ron_ready")
		NeonStyle.apply_label(wl, 12, wcol)
		whb.add_child(wl)
		_train_ai_body.add_child(win_card)
		return

	var best_c: Dictionary = analysis["best"]
	var best_sh := int(best_c.get("shanten", -1))
	var best_uk := int(best_c.get("ukeire", -1))
	if best_sh >= 0 and best_sh < 20 and best_uk >= 0:
		var sh_l := Label.new()
		sh_l.text = I18n.t("replay_ai_shanten_tenpai", {"u": best_uk}) if best_sh == 0 else I18n.t("replay_ai_shanten_fmt", {"s": best_sh, "u": best_uk})
		NeonStyle.apply_label(sh_l, 12, NeonStyle.NEON_AMBER)
		_train_ai_body.add_child(sh_l)

	var cands: Array = analysis.get("candidates", [])
	for idx in range(mini(4, cands.size())):
		var cd: Dictionary = cands[idx]
		var is_top := (idx == 0)
		var prob := float(cd.get("prob", 0.0))
		var bar_col := NeonStyle.NEON_CYAN if is_top else Color("#6e84ab")

		var row_vb := VBoxContainer.new()
		row_vb.add_theme_constant_override("separation", 1)
		_train_ai_body.add_child(row_vb)

		var rtop := HBoxContainer.new()
		rtop.add_theme_constant_override("separation", 4)
		row_vb.add_child(rtop)

		var ctid := int(cd.get("tile_id", -1))
		if ctid >= 0 and str(cd.get("action", "")) != "skip":
			var ic := TextureRect.new()
			ic.texture = TileAtlas.get_hand_tex(ctid, aka)
			ic.custom_minimum_size = Vector2(13, 18)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			rtop.add_child(ic)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		lbl.text = "#%d %s%s" % [idx + 1, NeonStyle.format_ai_cand_label(cd, aka), " ★" if is_top else ""]
		NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN if is_top else NeonStyle.TEXT_MAIN)
		rtop.add_child(lbl)

		var plbl := Label.new()
		plbl.text = "%.1f%%" % (prob * 100.0)
		NeonStyle.apply_label(plbl, 12, bar_col)
		rtop.add_child(plbl)

		var bar_bg := ColorRect.new()
		bar_bg.custom_minimum_size = Vector2(0, 3)
		bar_bg.color = Color("#1a243b")
		row_vb.add_child(bar_bg)

		var bar_fill := ColorRect.new()
		bar_fill.color = bar_col
		bar_fill.anchor_left = 0.0
		bar_fill.anchor_top = 0.0
		bar_fill.anchor_bottom = 1.0
		bar_fill.anchor_right = clampf(prob, 0.015, 1.0)
		bar_bg.add_child(bar_fill)

func _render_training_bookmarks(analysis: Dictionary, tile_slots: Array[Dictionary]) -> bool:
	if _train_bookmark_layer == null:
		return false
	var cands: Array = analysis.get("candidates", [])
	if cands.is_empty() or tile_slots.is_empty():
		return false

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

		var top_col := NeonStyle.NEON_GREEN if act_name == "tsumo" else (NeonStyle.NEON_AMBER if act_name == "riichi" else (NeonStyle.NEON_MAGENTA if act_name in ["ankan", "shouminkan"] else (NeonStyle.NEON_CYAN if is_top else Color("#4ea8de"))))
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
		if act_name == "tsumo":
			tag_prefix = "W" if I18n.current_locale == "en" else "和"
		elif act_name == "riichi":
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
		NeonStyle.apply_label(lbl, 12, Color("#fff3b0") if is_top else Color.WHITE)
		bm.add_child(lbl)

		slot["bookmark"] = bm
		_train_bookmark_layer.add_child(bm)

	return any_placed

func _render_training_claim_bookmarks(analysis: Dictionary) -> void:
	if _train_claim_bar == null:
		return
	var aka := bool(analysis.get("aka", engine.rules.aka_dora_enabled))
	var cands: Array = analysis.get("candidates", [])
	for idx in range(mini(4, cands.size())):
		var cd: Dictionary = cands[idx]
		var is_top := (idx == 0)
		var prob := float(cd.get("prob", 0.0))
		var bcol := NeonStyle.NEON_CRIMSON if str(cd.get("action", "")) == "ron" else (NeonStyle.NEON_CYAN if is_top else Color("#334a70"))

		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", NeonStyle.panel(bcol, Color("#0c1426", 0.94), 2 if is_top else 1, 4))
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
		lbl.text = "%s%s" % [NeonStyle.format_ai_cand_label(cd, aka), " ★" if is_top else ""]
		NeonStyle.apply_label(lbl, 12, NeonStyle.NEON_CYAN if is_top else NeonStyle.TEXT_MAIN)
		hb.add_child(lbl)

		var pl := Label.new()
		pl.text = NeonStyle.format_bookmark_pct(prob)
		NeonStyle.apply_label(pl, 12, Color("#fff3b0") if is_top else bcol)
		hb.add_child(pl)

		_train_claim_bar.add_child(card)

func _make_wall_tile_widget(tid: int, sz: Vector2, border_col: Color = Color(0, 0, 0, 0), tip: String = "", tint: Color = Color.WHITE) -> Control:
	var aka := engine.rules.aka_dora_enabled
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

func _refresh_training_wall_panel() -> void:
	if not _is_training_mode or _train_wall_panel == null:
		return
	_train_wall_panel.visible = _training_show_wall
	if not _training_show_wall:
		return

	_train_wall_title_lbl.text = I18n.t("train_wall_title", {"n": engine.wall.size()})
	_train_wall_next_lbl.text = I18n.t("train_wall_next")

	for c in _train_wall_grid.get_children():
		_train_wall_grid.remove_child(c)
		c.queue_free()
	for c in _train_wall_dead_row.get_children():
		_train_wall_dead_row.remove_child(c)
		c.queue_free()
	for c in _train_wall_dead_row2.get_children():
		_train_wall_dead_row2.remove_child(c)
		c.queue_free()

	var aka := engine.rules.aka_dora_enabled
	var tsz := Vector2(16, 22)
	# Live wall is drawn from wall.pop_back(), so index wall.size()-1 is the immediate next tile
	var draw_idx := 0
	for wi in range(engine.wall.size() - 1, -1, -1):
		var tid: int = int(engine.wall[wi])
		var is_next := (draw_idx == 0)
		var bcol := NeonStyle.NEON_AMBER if is_next else Color(0, 0, 0, 0)
		var tip := "#%d %s" % [draw_idx + 1, MahjongTile.code_of(tid, aka)]
		if is_next:
			tip = "%s · %s" % [I18n.t("train_wall_next"), tip]
		_train_wall_grid.add_child(_make_wall_tile_widget(tid, tsz, bcol, tip))
		draw_idx += 1

	# Dead wall summary: Rinshan (0..3), Unflipped Dora indicators (4+dora_count..8), Ura-Dora (9..13)
	var dsz := Vector2(14, 19)
	var r_lbl := Label.new()
	r_lbl.text = I18n.t("train_wall_rinshan") + ":"
	NeonStyle.apply_label(r_lbl, 12, NeonStyle.NEON_CYAN)
	_train_wall_dead_row.add_child(r_lbl)
	for i in range(4):
		var rtid: int = int(engine.dead_wall[i]) if i < engine.dead_wall.size() else -1
		if rtid >= 0:
			_train_wall_dead_row.add_child(_make_wall_tile_widget(rtid, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(rtid, aka)))

	if engine.dora_count < 5:
		var k_lbl := Label.new()
		k_lbl.text = " " + I18n.t("train_wall_kan_dora") + ":"
		NeonStyle.apply_label(k_lbl, 12, NeonStyle.NEON_AMBER)
		_train_wall_dead_row.add_child(k_lbl)
		for i in range(engine.dora_count, 5):
			var d_idx := 4 + i
			var dtid: int = int(engine.dead_wall[d_idx]) if d_idx < engine.dead_wall.size() else -1
			if dtid >= 0:
				_train_wall_dead_row.add_child(_make_wall_tile_widget(dtid, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(dtid, aka), Color(0.78, 0.85, 0.96, 0.92)))

	var u_lbl := Label.new()
	u_lbl.text = I18n.t("train_wall_ura") + ":"
	NeonStyle.apply_label(u_lbl, 12, NeonStyle.NEON_MAGENTA)
	_train_wall_dead_row2.add_child(u_lbl)
	for i in range(5):
		var u_idx := 9 + i
		var utid: int = int(engine.dead_wall[u_idx]) if u_idx < engine.dead_wall.size() else -1
		if utid >= 0:
			_train_wall_dead_row2.add_child(_make_wall_tile_widget(utid, dsz, Color(0, 0, 0, 0), MahjongTile.code_of(utid, aka), Color(0.95, 0.82, 0.96, 0.95)))

# ==================== NEON BRAWL HUD & MODALS ====================

func _build_brawl_ui() -> void:
	_brawl_hud = PanelContainer.new()
	_brawl_hud.position = Vector2(546, 8)
	_brawl_hud.custom_minimum_size = Vector2(362, 34)
	_brawl_hud.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN if GameSession.brawl_mode == "dual_2v2" else NeonStyle.NEON_MAGENTA, Color("#0a1224", 0.92), 2, 6))
	_shake_root.add_child(_brawl_hud)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_brawl_hud.add_child(hb)

	_brawl_blue_lbl = Label.new()
	NeonStyle.apply_label(_brawl_blue_lbl, 12, NeonStyle.NEON_CYAN)
	hb.add_child(_brawl_blue_lbl)

	_brawl_red_lbl = Label.new()
	NeonStyle.apply_label(_brawl_red_lbl, 12, NeonStyle.NEON_CRIMSON)
	hb.add_child(_brawl_red_lbl)

	_brawl_status_lbl = Label.new()
	_brawl_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	NeonStyle.apply_label(_brawl_status_lbl, 12, NeonStyle.NEON_AMBER)
	hb.add_child(_brawl_status_lbl)

	_brawl_action_btn = NeonStyle.make_button("", NeonStyle.NEON_GREEN, Vector2(104, 28), 12)
	_brawl_action_btn.pressed.connect(func():
		SfxManager.play("hover")
		if engine.rules.is_dual_2v2():
			_open_dual_swap_modal()
		elif engine.rules.is_duel_1v1():
			_open_duel_b_guess_modal()
	)
	hb.add_child(_brawl_action_btn)

	_brawl_modal_overlay = ColorRect.new()
	_brawl_modal_overlay.size = Vector2(960, 540)
	_brawl_modal_overlay.color = Color(0.03, 0.05, 0.11, 0.84)
	_brawl_modal_overlay.visible = false
	_brawl_modal_overlay.z_index = 30
	add_child(_brawl_modal_overlay)
	_refresh_brawl_hud()

func _refresh_brawl_hud() -> void:
	if _brawl_hud == null or not is_instance_valid(_brawl_hud):
		return
	var hud_border := NeonStyle.NEON_CYAN
	if engine.rules.is_duel_1v1():
		hud_border = NeonStyle.NEON_MAGENTA
	elif engine.rules.is_dora_fiesta():
		hud_border = NeonStyle.NEON_AMBER
	elif engine.rules.is_blood_battle():
		hud_border = NeonStyle.NEON_CRIMSON
	elif engine.rules.is_washizu():
		hud_border = Color("#66ffdd")
	_brawl_hud.add_theme_stylebox_override("panel", NeonStyle.panel(hud_border, Color("#0a1224", 0.92), 2, 6))
	if engine.rules.is_dual_2v2():
		var my_team := engine.rules.team_of(_local_seat)
		_brawl_blue_lbl.visible = true
		_brawl_red_lbl.visible = false
		_brawl_blue_lbl.text = I18n.t("brawl_team_blue" if my_team == 0 else "brawl_team_red", {"pts": engine.team_scores[my_team]})
		_brawl_blue_lbl.add_theme_color_override("font_color", NeonStyle.NEON_CYAN if my_team == 0 else NeonStyle.NEON_CRIMSON)
		_brawl_status_lbl.text = I18n.t("brawl_dual_desktop_hint")
		_brawl_status_lbl.clip_text = true
		var rem_swaps := 0 if engine.dual_swap_used[my_team] else 1
		var can_sw := engine.can_dual_swap(_local_seat)
		_brawl_action_btn.visible = true
		_brawl_action_btn.disabled = not can_sw
		_brawl_action_btn.text = I18n.t("brawl_swap_btn", {"n": rem_swaps}) if rem_swaps > 0 else I18n.t("brawl_swap_used")
		NeonStyle.apply_button_style(_brawl_action_btn, NeonStyle.NEON_GREEN if can_sw else Color("#3a4966"), 12)
	elif engine.rules.is_duel_1v1():
		_brawl_blue_lbl.visible = true
		_brawl_red_lbl.visible = false
		_brawl_blue_lbl.text = I18n.t("brawl_pot_lbl", {"pts": engine.brawl_pot})
		_brawl_blue_lbl.add_theme_color_override("font_color", NeonStyle.NEON_AMBER)
		if engine.duel_stage == "B":
			_brawl_status_lbl.text = I18n.t("brawl_stage_b") + " #%d" % engine.duel_b_round
			var can_pick := (engine.phase == MatchEngine.Phase.DUEL_B_GUESS and engine.duel_defender == _local_seat and not _client_action_sent)
			_brawl_action_btn.visible = can_pick
			_brawl_action_btn.disabled = not can_pick
			_brawl_action_btn.text = I18n.t("brawl_b_pick_btn")
			NeonStyle.apply_button_style(_brawl_action_btn, NeonStyle.NEON_MAGENTA if can_pick else Color("#3a4966"), 12)
		else:
			_brawl_status_lbl.text = I18n.t("brawl_stage_a")
			_brawl_action_btn.visible = false
	elif engine.rules.is_dora_fiesta():
		_brawl_blue_lbl.visible = false
		_brawl_red_lbl.visible = false
		_brawl_status_lbl.text = I18n.t("brawl_hud_fiesta")
		_brawl_action_btn.visible = false
	elif engine.rules.is_blood_battle():
		_brawl_blue_lbl.visible = false
		_brawl_red_lbl.visible = false
		_brawl_status_lbl.text = I18n.t("brawl_hud_blood", {"n": engine._active_seat_count()})
		_brawl_action_btn.visible = false
	elif engine.rules.is_washizu():
		_brawl_blue_lbl.visible = false
		_brawl_red_lbl.visible = false
		_brawl_status_lbl.text = I18n.t("brawl_hud_washizu")
		_brawl_action_btn.visible = false

func _open_dual_swap_modal() -> void:
	if not engine.can_dual_swap(_local_seat) or _brawl_modal_overlay == null:
		return
	for c in _brawl_modal_overlay.get_children():
		c.queue_free()

	var ally := engine.rules.teammate_of(_local_seat)
	var state := {"my_tid": -1, "ally_tid": -1}

	var pnl := PanelContainer.new()
	pnl.position = Vector2(110, 88)
	pnl.size = Vector2(740, 364)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1324", 0.98), 2, 10))
	_brawl_modal_overlay.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pnl.add_child(vb)

	var hdr := Label.new()
	hdr.text = I18n.t("brawl_swap_title")
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(hdr, 24, NeonStyle.NEON_CYAN)
	vb.add_child(hdr)

	var ally_l := Label.new()
	ally_l.text = "%s (%s):" % [I18n.t("brawl_swap_ally_hdr"), seat_chars[ally].get_display_name()]
	NeonStyle.apply_label(ally_l, 12, NeonStyle.NEON_GREEN)
	vb.add_child(ally_l)

	var ally_row := HBoxContainer.new()
	ally_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ally_row.add_theme_constant_override("separation", 4)
	vb.add_child(ally_row)

	var self_l := Label.new()
	self_l.text = I18n.t("brawl_swap_self_hdr") + ":"
	NeonStyle.apply_label(self_l, 12, NeonStyle.NEON_AMBER)
	vb.add_child(self_l)

	var self_row := HBoxContainer.new()
	self_row.alignment = BoxContainer.ALIGNMENT_CENTER
	self_row.add_theme_constant_override("separation", 4)
	vb.add_child(self_row)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)
	vb.add_child(foot)

	var confirm_btn := NeonStyle.make_button(I18n.t("brawl_swap_confirm"), NeonStyle.NEON_GREEN, Vector2(160, 32), 12)
	confirm_btn.disabled = true
	foot.add_child(confirm_btn)

	var cancel_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(110, 32), 12)
	cancel_btn.pressed.connect(func(): _brawl_modal_overlay.visible = false)
	foot.add_child(cancel_btn)

	var ally_btns: Dictionary = {}
	var self_btns: Dictionary = {}
	var update_hl := func():
		confirm_btn.disabled = (int(state["my_tid"]) < 0 or int(state["ally_tid"]) < 0)
		for tid_k in ally_btns.keys():
			var sel := (int(tid_k) == int(state["ally_tid"]))
			(ally_btns[tid_k] as Button).add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_GREEN if sel else Color("#2a3e60"), Color("#162c22") if sel else Color("#101a2e"), 2 if sel else 1, 4))
		for tid_k in self_btns.keys():
			var sel := (int(tid_k) == int(state["my_tid"]))
			(self_btns[tid_k] as Button).add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_AMBER if sel else Color("#2a3e60"), Color("#2c2212") if sel else Color("#101a2e"), 2 if sel else 1, 4))

	var aka := engine.rules.aka_dora_enabled
	var ah_sorted: Array[int] = (engine.hands[ally] as Array).duplicate()
	MahjongTile.sort_ids(ah_sorted)
	for atid in ah_sorted:
		var ab := Button.new()
		ab.custom_minimum_size = Vector2(40, 56)
		ab.focus_mode = Control.FOCUS_NONE
		var ic := TextureRect.new()
		ic.texture = TileAtlas.get_hand_tex(int(atid), aka)
		ic.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ab.add_child(ic)
		var cap_id := int(atid)
		ab.pressed.connect(func():
			SfxManager.play("clack")
			state["ally_tid"] = cap_id
			update_hl.call()
		)
		ally_row.add_child(ab)
		ally_btns[cap_id] = ab

	for mtid in (engine.hands[_local_seat] as Array):
		var mb := Button.new()
		mb.custom_minimum_size = Vector2(40, 56)
		mb.focus_mode = Control.FOCUS_NONE
		var ic2 := TextureRect.new()
		ic2.texture = TileAtlas.get_hand_tex(int(mtid), aka)
		ic2.set_anchors_preset(Control.PRESET_FULL_RECT)
		ic2.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic2.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic2.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mb.add_child(ic2)
		var cap_mid := int(mtid)
		mb.pressed.connect(func():
			SfxManager.play("clack")
			state["my_tid"] = cap_mid
			update_hl.call()
		)
		self_row.add_child(mb)
		self_btns[cap_mid] = mb

	confirm_btn.pressed.connect(func():
		var my_t := int(state["my_tid"])
		var ally_t := int(state["ally_tid"])
		if _is_lan_client:
			_brawl_modal_overlay.visible = false
			_client_action_sent = true
			LanNetwork.send_action_to_host({"action": "dual_swap", "my_tid": my_t, "ally_tid": ally_t})
			return
		if engine.do_dual_swap(_local_seat, my_t, ally_t):
			SfxManager.play("pon")
			_brawl_modal_overlay.visible = false
			_vfx.show_call_banner(I18n.t("brawl_dual_title"), NeonStyle.NEON_CYAN, Vector2(480, 260))
			_refresh_all()
	)
	update_hl.call()
	_brawl_modal_overlay.visible = true

func _apply_authoritative_duel_b_guess(defender_seat: int, guesses: Array[int]) -> void:
	var res := engine.submit_duel_b_guess(defender_seat, guesses)
	if not bool(res.get("ok", false)):
		return
	var outcome := str(res.get("outcome", ""))
	if outcome == "guessed_hit":
		SfxManager.play("yakuman")
		_vfx.show_call_banner(I18n.t("brawl_b_hit_banner"), NeonStyle.NEON_CYAN, Vector2(480, 220))
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "duel_caught", "seat": defender_seat, "guesses": guesses})
		_refresh_all()
		_schedule_next_step(0.95)
	elif outcome == "drawn_won":
		_announce_win_fx(engine.duel_attacker, "tsumo")
		_refresh_all()
		_schedule_next_step(1.05)
	elif outcome == "drawn_exhausted":
		SfxManager.play("clack")
		_refresh_all()
		_schedule_next_step(0.65)
	elif outcome == "drawn_missed_repeat":
		SfxManager.play("call")
		var ds: Array[String] = []
		for dtid in res.get("drawn", []):
			ds.append(MahjongTile.code_of(int(dtid), engine.rules.aka_dora_enabled))
		_vfx.show_call_banner(I18n.t("brawl_b_miss_fmt", {"tiles": " ".join(ds)}), NeonStyle.NEON_MAGENTA, Vector2(480, 220))
		if _is_lan_host:
			LanNetwork.broadcast_fx_event({"type": "duel_miss", "seat": engine.duel_attacker, "drawn": res.get("drawn", [])})
		_refresh_all()
		_schedule_next_step(1.25)

func _open_duel_b_guess_modal() -> void:
	if _brawl_modal_overlay == null:
		return
	if engine.phase != MatchEngine.Phase.DUEL_B_GUESS or engine.duel_defender != _local_seat:
		return
	for c in _brawl_modal_overlay.get_children():
		c.queue_free()

	var pnl := PanelContainer.new()
	pnl.position = Vector2(110, 44)
	pnl.size = Vector2(740, 452)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#0b1122", 0.98), 2, 10))
	_brawl_modal_overlay.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pnl.add_child(vb)

	var hdr := Label.new()
	hdr.text = "%s · #%d" % [I18n.t("brawl_b_pick2_title"), maxi(1, engine.duel_b_round)]
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(hdr, 14, NeonStyle.NEON_AMBER)
	vb.add_child(hdr)

	var atk_name := seat_chars[engine.duel_attacker].get_display_name() if (engine.duel_attacker >= 0 and engine.duel_attacker < seat_chars.size()) else "?"
	var sub_l := Label.new()
	sub_l.text = I18n.t("brawl_b_sub_info", {"atk": atk_name, "wall": engine.get_wall_remaining(), "pot": engine.brawl_pot})
	sub_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	NeonStyle.apply_label(sub_l, 12, NeonStyle.NEON_CYAN)
	vb.add_child(sub_l)

	# Deduction history (prior missed guesses + attacker's 5 non-winning draws)
	if not engine.duel_b_history.is_empty():
		var hist_box := HBoxContainer.new()
		hist_box.alignment = BoxContainer.ALIGNMENT_CENTER
		hist_box.add_theme_constant_override("separation", 10)
		vb.add_child(hist_box)
		var last_idx := maxi(0, engine.duel_b_history.size() - 2)
		for idx in range(last_idx, engine.duel_b_history.size()):
			var entry: Dictionary = engine.duel_b_history[idx]
			var gs: Array[String] = []
			for gtt in entry.get("guesses", []):
				gs.append(MahjongTile.type_code(int(gtt)))
			var ds: Array[String] = []
			for dtid in entry.get("drawn", []):
				ds.append(MahjongTile.code_of(int(dtid), engine.rules.aka_dora_enabled))
			var hl := Label.new()
			hl.text = "#%d [%s] -> %s" % [int(entry.get("round", idx + 1)), ",".join(gs), " ".join(ds)]
			NeonStyle.apply_label(hl, 11, NeonStyle.TEXT_DIM)
			hist_box.add_child(hl)

	var picked: Array[int] = []
	var tile_btns: Dictionary = {}

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 14)

	var confirm_btn := NeonStyle.make_button(I18n.t("brawl_b_confirm"), NeonStyle.NEON_MAGENTA, Vector2(180, 32), 12)
	confirm_btn.disabled = true
	foot.add_child(confirm_btn)

	var hide_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CYAN, Vector2(110, 32), 12)
	hide_btn.pressed.connect(func(): _brawl_modal_overlay.visible = false)
	foot.add_child(hide_btn)

	var update_sel := func():
		confirm_btn.disabled = (picked.size() != 2)
		for tt_k in tile_btns.keys():
			var sel := (int(tt_k) in picked)
			var btn_t: Button = tile_btns[tt_k]
			btn_t.add_theme_stylebox_override("normal", NeonStyle.panel(NeonStyle.NEON_MAGENTA if sel else Color("#36486e"), Color("#34154a") if sel else Color("#121a30"), 2 if sel else 1, 5))

	var suits := [range(0, 9), range(9, 18), range(18, 27), range(27, 34)]
	for srow in suits:
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 6)
		vb.add_child(hb)
		for tt in srow:
			var b := Button.new()
			b.custom_minimum_size = Vector2(46, 62)
			b.focus_mode = Control.FOCUS_NONE
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.add_theme_stylebox_override("normal", NeonStyle.panel(Color("#36486e"), Color("#121a30"), 1, 5))
			b.add_theme_stylebox_override("hover", NeonStyle.panel(NeonStyle.NEON_MAGENTA, Color("#24143a"), 2, 5))
			var ic := TextureRect.new()
			ic.texture = TileAtlas.get_hand_tex_by_code(MahjongTile.type_code(int(tt)))
			ic.set_anchors_preset(Control.PRESET_FULL_RECT)
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(ic)
			var cap_t := int(tt)
			b.pressed.connect(func():
				SfxManager.play("clack")
				if cap_t in picked:
					picked.erase(cap_t)
				elif picked.size() < 2:
					picked.append(cap_t)
				else:
					picked.remove_at(0)
					picked.append(cap_t)
				update_sel.call()
			)
			hb.add_child(b)
			tile_btns[cap_t] = b

	vb.add_child(foot)
	confirm_btn.pressed.connect(func():
		if picked.size() != 2:
			return
		var g_typed: Array[int] = []
		for gp in picked:
			g_typed.append(int(gp))
		SfxManager.play("riichi")
		_brawl_modal_overlay.visible = false
		if _is_lan_client:
			_client_action_sent = true
			LanNetwork.send_action_to_host({"action": "duel_b_guess", "guesses": g_typed})
			return
		_apply_authoritative_duel_b_guess(_local_seat, g_typed)
	)
	_brawl_modal_overlay.visible = true


# Inspection reads the same sorted public tiles as the 3D renderer, including LAN snapshots.
var _net_ally_draw := -1
var _ally_lens: Panel
var _ally_row: Rect2
var _ally_key: Array = []
var _ally_hover := 0.0

func _build_ally_lens() -> void:
	_ally_lens = Panel.new()
	_ally_lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ally_lens.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#102137"), 1, 5))
	_ally_lens.hide()
	_shake_root.add_child(_ally_lens)

func _sync_ally_lens(hand: Array, left_limit: float, drawn: int, aka: bool) -> void:
	if not is_instance_valid(_ally_lens): return
	var key := [hand.duplicate(), left_limit, drawn, aka]
	if _ally_key == key: return
	_ally_key = key
	_ally_row = Rect2()
	_ally_lens.hide()
	for child in _ally_lens.get_children():
		_ally_lens.remove_child(child)
		child.queue_free()
	if hand.is_empty() or hand.any(func(tid): return int(tid) < 0):
		_ally_hover = 0.0
		return
	var split := drawn >= 0 and hand.size() > 1 and int(hand.back()) == drawn
	var span := hand.size() * .4808 + (.19 if split else 0.0)
	var cx := 480.0 + 49.0 * maxf(0.0, left_limit + span * .5)
	var half := 25.0 * span + 4.0
	_ally_row = Rect2(cx - half, 100, half * 2.0, 31)
	var w := 44 * hand.size() + 12 + (10 if split else 0)
	_ally_lens.position = Vector2(roundf(cx - w * .5), 100)
	_ally_lens.size = Vector2(w, 74)
	for i in hand.size():
		var tile := TextureRect.new()
		tile.texture = TileAtlas.get_hand_tex(int(hand[i]), aka)
		tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tile.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tile.position = Vector2(6 + 44 * i + (10 if split and i == hand.size()-1 else 0), 6)
		tile.size = Vector2(44, 62)
		tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ally_lens.add_child(tile)

func _update_ally_lens() -> void:
	if not is_instance_valid(_ally_lens) or not _ally_row.has_area(): return
	var here := _shake_root.get_local_mouse_position()
	var active := _ally_row.has_point(here) or (_ally_lens.visible and _ally_lens.get_rect().has_point(here))
	if active:
		for dialog in [_settings_overlay, _result_overlay, _brawl_modal_overlay, _chi_picker_panel, _opening, _reveal, _outage]:
			if is_instance_valid(dialog) and dialog.is_visible_in_tree():
				active = false
				break
	_ally_hover = _ally_hover + get_process_delta_time() if active else 0.0
	_ally_lens.visible = _ally_hover >= .18
