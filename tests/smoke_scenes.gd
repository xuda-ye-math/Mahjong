extends Node
const ReplayExporterCls := preload("res://src/core/replay_exporter.gd")
## Headless Scene & Autoload Integration Smoke Test.
## Run via: godot --headless --path /data/projects/Mahjong res://tests/smoke_scenes.tscn

func _ready() -> void:
	print("=== Scene & Autoload Smoke Test ===")
	var errs := 0

	# 1. Verify Autoloads & 4-language I18n
	for code in ["zh_CN", "en", "ja", "zh_TW"]:
		I18n.set_locale(code)
		var title := I18n.t("game_title")
		var font := I18n.get_font(code)
		if title == "game_title" or font == null:
			printerr("[FAIL] I18n check failed for %s (title=%s, font=%s)" % [code, title, str(font)])
			errs += 1
		else:
			print("  [OK] Locale %s -> %s" % [code, title])

	# 2. Verify CharacterRegistry discovery & extensibility API
	var chars := CharacterRegistry.get_all_characters()
	if chars.size() != 17 or CharacterRegistry.get_character("rin") != null or CharacterRegistry.get_character("yoi") != null or CharacterRegistry.get_character("mio") != null or CharacterRegistry.get_character("neco_arc") != null:
		printerr("[FAIL] Expected 17 built-in characters without rin/yoi/mio/standalone neco_arc, got %d" % chars.size())
		errs += 1
	else:
		print("  [OK] CharacterRegistry loaded %d characters: %s" % [chars.size(), str(CharacterRegistry.get_character_ids())])

	# Verify Arcueid & Neco-Arc skin resolution + per-skin custom voice/lines + 12/8-frame anims
	var arc_def := CharacterRegistry.resolve_character("arcueid:default")
	var arc_neco := CharacterRegistry.resolve_character("arcueid:neco_arc")
	var arc_alias := CharacterRegistry.resolve_character("neco_arc")
	if arc_def == null or arc_neco == null or arc_alias == null or arc_alias.active_skin_id != "neco_arc" or arc_def.portrait_half == arc_neco.portrait_half or arc_def.get_line("tsumo") == arc_neco.get_line("tsumo") or arc_def.get_voice("riichi") == arc_neco.get_voice("riichi") or arc_neco.half_action_frames.size() != 12 or arc_neco.avatar_action_frames.size() != 8 or arc_def.half_action_frames.size() != 12:
		printerr("[FAIL] Arcueid / Neco-Arc 2-skin resolution / per-skin voice check failed")
		errs += 1
	else:
		print("  [OK] Arcueid & Neco-Arc skin + per-skin voices/lines & 12/8-frame animations verified")

	# Verify the 7 original characters resolve with full animations, voices & lines
	for oid: String in ["ritsuki", "ayane", "homura", "mikan", "seraphina", "shione", "rio"]:
		var orig := CharacterRegistry.resolve_character(oid)
		if orig == null or orig.id != oid or orig.portrait_half == null or orig.avatars.size() != 3 or orig.half_blink_frames.size() != 2 or orig.half_action_frames.size() != 12 or orig.avatar_action_frames.size() != 8 or orig.avatar_expr_alts.size() != 2 or orig.avatar_blink_tex == null or orig.avatar_blink_half_tex == null or orig.voices.size() != 7 or orig.get_line("riichi") == "":
			printerr("[FAIL] Original character %s resolution / animation check failed" % oid)
			errs += 1
		else:
			print("  [OK] Original character %s resolved cleanly" % oid)

	# Verify Tearlaments Kitkallos resolution & 12/8-frame animations
	var kit := CharacterRegistry.resolve_character("kitkallos")
	if kit == null or kit.portrait_half == null or kit.half_blink_frames.size() != 2 or kit.half_action_frames.size() != 12 or kit.avatar_action_frames.size() != 8 or kit.voices.size() != 7:
		printerr("[FAIL] Kitkallos character resolution / animation check failed")
		errs += 1
	else:
		print("  [OK] Kitkallos resolved cleanly with 12/8-frame animations & 7 voices")

	# Verify Mushoku Tensei & Ave Mujica multi-skin & per-skin bio/title resolution
	I18n.set_locale("zh_CN")
	var roxy_m := CharacterRegistry.resolve_character("roxy:mage")
	var roxy_c := CharacterRegistry.resolve_character("roxy:casual")
	var syl_c := CharacterRegistry.resolve_character("sylphy:casual")
	var syl_f := CharacterRegistry.resolve_character("sylphy:fitz")
	var eri_d := CharacterRegistry.resolve_character("eris:default")
	var eri_k := CharacterRegistry.resolve_character("eris:sword_king")
	if roxy_m == null or roxy_c == null or roxy_m.portrait_half == roxy_c.portrait_half or roxy_m.voices.size() != 7 or syl_c == null or syl_f == null or syl_c.get_title() == syl_f.get_title() or syl_f.voices.size() != 7 or eri_d == null or eri_k == null or eri_d.get_bio() == eri_k.get_bio() or eri_k.half_action_frames.size() != 12 or eri_k.avatar_action_frames.size() != 8:
		printerr("[FAIL] Mushoku Tensei 2-skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Roxy / Sylphy / Eris 2-skin & 12/8-frame animations verified")

	var sakiko := CharacterRegistry.get_character("sakiko")
	var s_uni := CharacterRegistry.resolve_character("sakiko:uniform")
	var s_obl := CharacterRegistry.resolve_character("sakiko:oblivionis")
	var s_dem := CharacterRegistry.resolve_character("sakiko:demon")
	if sakiko == null or sakiko.skins.size() != 3 or s_uni == null or s_obl == null or s_dem == null or s_obl.portrait_half == s_uni.portrait_half or s_dem.portrait_half == s_obl.portrait_half or s_obl.get_full_spec() != "sakiko:oblivionis" or s_uni.get_bio() == s_dem.get_bio():
		printerr("[FAIL] Sakiko 3-skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Sakiko 3-skin resolution verified (%s / %s / %s)" % [s_uni.active_skin_id, s_obl.active_skin_id, s_dem.active_skin_id])

	var m_sch := CharacterRegistry.resolve_character("mutsumi:school")
	var m_stg := CharacterRegistry.resolve_character("mutsumi:stage")
	var m_col := CharacterRegistry.resolve_character("mutsumi:collab")
	if m_sch == null or m_stg == null or m_col == null or m_sch.get_title() == m_stg.get_title() or m_stg.get_title() == m_col.get_title() or m_col.half_action_frames.size() != 12 or m_col.avatar_action_frames.size() != 8 or m_col.voices.size() != 7:
		printerr("[FAIL] Mutsumi skin/animation/voice check failed")
		errs += 1
	else:
		print("  [OK] Mutsumi 3-skin & 12/8-frame animations verified")

	# Dynamically register a 5th custom character to verify future extensibility
	var custom := CharacterProfile.new()
	custom.id = "test_guest"
	custom.names = {"zh_CN": "测试雀士", "en": "Guest", "ja": "ゲスト", "zh_TW": "測試雀士"}
	CharacterRegistry.register_character(custom)
	if CharacterRegistry.get_character("test_guest") == null:
		printerr("[FAIL] Dynamic character registration failed")
		errs += 1
	else:
		print("  [OK] Dynamic character extension API verified")
	CharacterRegistry.reload_all()

	# 3. Instantiate TitleScreen & switch languages
	var title_packed := load("res://src/scenes/title_screen.tscn") as PackedScene
	if title_packed == null:
		printerr("[FAIL] Failed to load title_screen.tscn")
		errs += 1
	else:
		var title_node := title_packed.instantiate()
		add_child(title_node)
		I18n.set_locale("ja")
		I18n.set_locale("en")
		I18n.set_locale("zh_TW")
		I18n.set_locale("zh_CN")
		await get_tree().process_frame
		if title_node._training_btn == null or title_node._training_btn.get_index() <= title_node._solo_btn.get_index() or title_node._training_btn.position.y <= title_node._solo_btn.position.y or title_node._brawl_btn == null or title_node._brawl_btn.position.y <= title_node._training_btn.position.y or title_node._brawl_modal == null:
			printerr("[FAIL] TitleScreen training/brawl card check failed")
			errs += 1
		else:
			title_node._brawl_btn.emit_signal("pressed")
			if not title_node._brawl_modal.visible or title_node._brawl_modal._dual_help_btn == null or title_node._brawl_modal._vslider == null:
				printerr("[FAIL] BrawlLobbyModal did not open or missing wide bar help/? & pixel vslider")
				errs += 1
			else:
				title_node._brawl_modal._duel_help_btn.emit_signal("pressed")
				var help_opened: bool = title_node._brawl_modal._help_overlay.visible
				title_node._brawl_modal._help_close_btn.emit_signal("pressed")
				if not help_opened or title_node._brawl_modal._help_overlay.visible or I18n.t("home_brawl_sub") != "趣味模式":
					printerr("[FAIL] BrawlLobbyModal help popup or home_brawl_sub check failed")
					errs += 1
				else:
					print("  [OK] TitleScreen + BrawlLobbyModal wide bars, ? help popup & pixel slider verified")
		title_node.queue_free()

	# 4. Instantiate TableScene (Solo & Training Mode) and verify Training AI/Hands/Wall/Undo
	var table_packed := load("res://src/scenes/table_scene.tscn") as PackedScene
	if table_packed == null:
		printerr("[FAIL] Failed to load table_scene.tscn")
		errs += 1
	else:
		GameSession.sync_from_settings_for_solo()
		var table_node := table_packed.instantiate()
		add_child(table_node)
		I18n.set_locale("ja")
		I18n.set_locale("zh_CN")
		print("  [OK] TableScene instantiated cleanly (wall left=%d, seat0 hand=%d)" % [
			table_node.engine.get_wall_remaining(),
			table_node.engine.hands[0].size(),
		])
		table_node.queue_free()

		var prev_ai := Settings.training_ai_enabled
		var prev_hands := Settings.training_reveal_hands
		var prev_wall := Settings.training_show_wall
		Settings.training_ai_enabled = false
		Settings.training_reveal_hands = false
		Settings.training_show_wall = false
		GameSession.sync_from_settings_for_training()
		var train_node := table_packed.instantiate()
		add_child(train_node)
		if not train_node._is_training_mode or train_node._train_bar == null or train_node._train_badge == null:
			printerr("[FAIL] TableScene Training Mode toolbar missing")
			errs += 1
		else:
			train_node._train_ai_btn.emit_signal("pressed")
			train_node._train_hands_btn.emit_signal("pressed")
			train_node._train_wall_btn.emit_signal("pressed")
			var h0_before: int = train_node.engine.hands[0].size()
			var cut_t: int = train_node.engine.hands[0][-1]
			train_node._apply_authoritative_self_action(0, {"action": "discard", "tile_id": cut_t, "riichi": false})
			var undo_ready: int = train_node._undo_stack.size()
			train_node._undo_training_step()
			var h0_after_undo: int = train_node.engine.hands[0].size()
			if not train_node._train_ai_panel.visible or train_node._train_ai_body.get_child_count() == 0 or not Settings.training_reveal_hands or not train_node._train_wall_panel.visible or train_node._train_wall_grid.get_child_count() == 0 or undo_ready < 1 or h0_after_undo != h0_before:
				printerr("[FAIL] Training Mode UI/Undo verification failed (ai_vis=%s, ai_rows=%d, wall_vis=%s, wall_tiles=%d, undo_n=%d, h=%d->%d)" % [
					str(train_node._train_ai_panel.visible),
					train_node._train_ai_body.get_child_count(),
					str(train_node._train_wall_panel.visible),
					train_node._train_wall_grid.get_child_count(),
					undo_ready,
					h0_before,
					h0_after_undo,
				])
				errs += 1
			else:
				print("  [OK] Training Mode verified (AI rows=%d, Wall tiles=%d, OpenHands=%s, Undo restored %d tiles)" % [
					train_node._train_ai_body.get_child_count(),
					train_node._train_wall_grid.get_child_count(),
					str(Settings.training_reveal_hands),
					h0_after_undo,
				])
		train_node.queue_free()
		Settings.training_ai_enabled = prev_ai
		Settings.training_reveal_hands = prev_hands
		Settings.training_show_wall = prev_wall
		Settings.save_settings()
		GameSession.sync_from_settings_for_solo()

		# 4b. Brawl Modes smoke (2v2 Dual Resonance + 1v1 Ten-Harada Duel + LAN Lobby Brawl Playstyle)
		GameSession.sync_from_settings_for_brawl("dual_2v2")
		var b2_node := table_packed.instantiate()
		add_child(b2_node)
		b2_node._open_dual_swap_modal()
		if not b2_node.engine.rules.is_dual_2v2() or b2_node._brawl_hud == null or not b2_node._brawl_modal_overlay.visible:
			printerr("[FAIL] 2v2 Dual Resonance scene/swap modal verification failed")
			errs += 1
		else:
			print("  [OK] 2v2 Dual Resonance desktop shared score, open teammate & swap modal verified")
		b2_node.queue_free()

		GameSession.sync_from_settings_for_brawl("duel_1v1")
		var b1_node := table_packed.instantiate()
		add_child(b1_node)
		b1_node.engine.duel_stage = "B"
		b1_node.engine.duel_attacker = 1
		b1_node.engine.duel_defender = 0
		b1_node.engine.duel_b_round = 1
		b1_node.engine.phase = MatchEngine.Phase.DUEL_B_GUESS
		b1_node._refresh_all()
		b1_node._open_duel_b_guess_modal()
		if not b1_node.engine.rules.is_duel_1v1() or b1_node.engine.player_count != 2 or b1_node._seat_panels[1].visible or not b1_node._seat_panels[2].visible or b1_node._seat_panels[3].visible or b1_node._brawl_hud == null or not b1_node._brawl_modal_overlay.visible:
			printerr("[FAIL] 1v1 Ten-Harada Duel Stage B modal / 2-player HUD verification failed")
			errs += 1
		else:
			print("  [OK] 1v1 Ten-Harada Duel 2-player HUD & Stage B 2-tile guess modal verified")
		b1_node.queue_free()
		GameSession.sync_from_settings_for_solo()

		# 4c. LAN Lobby Brawl Playstyle row verification
		var lan_packed := load("res://src/scenes/lan_lobby.tscn") as PackedScene
		if lan_packed != null:
			var lan_node := lan_packed.instantiate()
			add_child(lan_node)
			if not lan_node._playstyle_btns.has("brawl_duel_1v1") or not lan_node._playstyle_btns.has("brawl_dual_2v2"):
				printerr("[FAIL] LanLobby missing Brawl playstyle buttons")
				errs += 1
			else:
				(lan_node._playstyle_btns["brawl_duel_1v1"] as Button).emit_signal("pressed")
				if lan_node._create_mode != "brawl_duel_1v1" or Settings.normalize_match_mode("brawl_duel_1v1") != "brawl_duel_1v1":
					printerr("[FAIL] LanLobby playstyle selection failed (%s)" % str(lan_node._create_mode))
					errs += 1
				else:
					print("  [OK] LanLobby Brawl playstyle row (2v2 / 1v1) verified")
			lan_node.queue_free()

	# 5. Instantiate ReplayModal with JSON-parsed TYPE_FLOAT hands & multi-round global AI UI checks
	var modal := ReplayModal.new()
	add_child(modal)
	var h0 := MahjongTile.parse_hand_notation("123m456p78s11124z")
	var cut_5p := h0[4] # initial dealt tile (will become TYPE_FLOAT after JSON round-trip)
	var draw_5z := 31 * 4 + 1
	var raw_json := JSON.stringify({
		"player_count": 4,
		"local_seat": 0,
		"match_mode": "4p_east",
		"events": [
			{
				"event": "round_start", "player_count": 4, "match_mode": "4p_east",
				"aka_dora_enabled": true, "kuitan_allowed": true, "round_wind": 0, "round_index": 0,
				"dealer": 0, "honba": 0, "riichi_sticks": 0, "wall_remaining": 68,
				"dora_indicators": [32 * 4], "scores": [25000, 25000, 25000, 25000],
				"hands": [
					h0,
					MahjongTile.parse_hand_notation("123456789p1234z"),
					MahjongTile.parse_hand_notation("123456789m1234z"),
					MahjongTile.parse_hand_notation("11223344556677s"),
				],
			},
			{"event": "draw", "seat": 0, "tile": draw_5z, "rinshan": false, "wall_remaining": 67},
			{"event": "discard", "seat": 0, "tile": cut_5p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
			{"event": "draw", "seat": 1, "tile": 33 * 4, "rinshan": false, "wall_remaining": 66},
		],
	})
	var parsed_replay: Dictionary = JSON.parse_string(raw_json)
	var evs: Array = parsed_replay["events"]
	modal._current_path = "smoke_test_json"
	modal._current_data = parsed_replay
	modal._rounds = [{"start": evs[0], "steps": evs.slice(1)}]
	modal._cur_round_idx = 0
	modal._cur_step_idx = 0
	modal._rebuild_round_analyzers()
	modal._precache_round_states(0)
	var st_after_disc := modal._reconstruct_state(0, 2)
	var seat0_len: int = (st_after_disc["hands"][0] as Array).size()
	var seat0_final_len: int = (modal._reconstruct_state(0, 3)["hands"][0] as Array).size()
	if seat0_len != 13 or seat0_final_len != 13:
		printerr("[FAIL] ReplayModal JSON float-discard regression: expected 13 tiles, got %d / %d" % [seat0_len, seat0_final_len])
		errs += 1
	else:
		print("  [OK] ReplayModal JSON float-discard hand count strictly 13 tiles (no extra tile bug)")
	modal._show_viewer()
	modal._warmup_stage = 4
	modal._jump_mistake(1)
	if modal._cur_step_idx != 1 or modal._ai_prev_err_btn == null or modal._ai_next_err_btn == null or modal._ai_global_rate_lbl == null or modal._ai_global_blunder_lbl == null or modal._ai_blunder_lbl == null or modal._wall_toggle_btn == null:
		printerr("[FAIL] ReplayModal AI blunder/global/jump UI check failed (step=%d)" % modal._cur_step_idx)
		errs += 1
	elif ("_overview_layer" in modal) or ("_overview_toggle_btn" in modal):
		printerr("[FAIL] ReplayModal still has 2D overview properties (_overview_layer / _overview_toggle_btn)")
		errs += 1
	else:
		modal._wall_toggle_btn.emit_signal("pressed")
		if not modal._replay_wall_panel.visible or modal._replay_wall_grid.get_child_count() == 0:
			printerr("[FAIL] ReplayModal wall viewer failed to open")
			errs += 1
		else:
			print("  [OK] ReplayModal Global/Round blunder rates, wall viewer & 2D overview removal verified (step=%d)" % modal._cur_step_idx)
	modal.queue_free()

	# 6. Verify CharacterSelectModal clipped viewport & skin scroll freeze
	var cmodal := CharacterSelectModal.new()
	add_child(cmodal)
	cmodal.open_modal("nyamu")
	await get_tree().process_frame
	cmodal._apply_viewport_scroll(cmodal._char_slider.max_value)
	var before_sx: float = cmodal._char_scroll_x
	if cmodal._skin_buttons.size() >= 2:
		var skin_keys: Array = cmodal._skin_buttons.keys()
		(cmodal._skin_buttons[skin_keys[1]] as Button).emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	if absf(cmodal._char_scroll_x - before_sx) > 0.5 or absf(cmodal._char_slider.value - before_sx) > 0.5:
		printerr("[FAIL] CharacterSelectModal scroll jumped on skin switch (%f -> %f)" % [before_sx, cmodal._char_scroll_x])
		errs += 1
	else:
		print("  [OK] CharacterSelectModal slider stayed rock-steady on penultimate char skin click (%f)" % cmodal._char_scroll_x)
	cmodal.queue_free()

	# 7. Verify 3D River Layout (called-Riichi carry-over + tsumogiri) & Pixel/HD face materials
	var riv_single_called: Array = [
		{"tile_id": 0, "is_riichi_tile": true, "called": true, "is_tsumogiri": false},
		{"tile_id": 4, "is_riichi_tile": false, "called": false, "is_tsumogiri": true},
		{"tile_id": 8, "is_riichi_tile": false, "called": false, "is_tsumogiri": false},
	]
	var lay1 := Table3DView.compute_river_layout(riv_single_called)
	var riv_double_called: Array = [
		{"tile_id": 0, "is_riichi_tile": true, "called": true, "is_tsumogiri": false},
		{"tile_id": 4, "is_riichi_tile": false, "called": true, "is_tsumogiri": false},
		{"tile_id": 12, "is_riichi_tile": false, "called": false, "is_tsumogiri": false},
	]
	var lay2 := Table3DView.compute_river_layout(riv_double_called)
	if lay1.size() != 2 or int(lay1[0]["tile_id"]) != 4 or not bool(lay1[0]["is_riichi"]) or not bool(lay1[0]["is_tsumogiri"]) or bool(lay1[1]["is_riichi"]) or lay2.size() != 1 or int(lay2[0]["tile_id"]) != 12 or not bool(lay2[0]["is_riichi"]):
		printerr("[FAIL] Table3DView.compute_river_layout called-Riichi / tsumogiri carry-over failed: lay1=%s lay2=%s" % [str(lay1), str(lay2)])
		errs += 1
	else:
		print("  [OK] Table3DView.compute_river_layout carried Riichi tilt across called tiles & preserved tsumogiri")

	var view_px := Table3DViewPixel.new()
	var view_hd := Table3DViewHD.new()
	add_child(view_px)
	add_child(view_hd)
	for pair in [["Pixel", view_px], ["HD", view_hd]]:
		var sname: String = pair[0]
		var v = pair[1]
		var mat_ted: StandardMaterial3D = v._get_face_mat("5p", false, false)
		var mat_tsu: StandardMaterial3D = v._get_face_mat("5p", false, true)
		var mat_last: StandardMaterial3D = v._get_face_mat("5p", true, false)
		var mat_last_tsu: StandardMaterial3D = v._get_face_mat("5p", true, true)
		if mat_tsu.albedo_color.get_luminance() >= mat_ted.albedo_color.get_luminance() * 0.80 or v._mat_ivory_tsumogiri.albedo_color.get_luminance() >= v._mat_ivory.albedo_color.get_luminance() * 0.80:
			printerr("[FAIL] %s tsumogiri material not noticeably darker than tedashi" % sname)
			errs += 1
		elif mat_last.albedo_color.b > 0.40 or not mat_last.emission_enabled or mat_last.emission_texture == null or mat_last_tsu.albedo_color.get_luminance() >= mat_last.albedo_color.get_luminance():
			printerr("[FAIL] %s last-discard yellow/emission material check failed" % sname)
			errs += 1
		else:
			v.sync_from_state({
				"player_count": 4,
				"local_seat": 0,
				"current_turn": 1,
				"last_discard_seat": 0,
				"last_discard_tile_id": 8,
				"round_wind": 0,
				"round_index": 0,
				"honba": 0,
				"riichi_sticks": 0,
				"wall_remaining": 66,
				"aka_dora_enabled": true,
				"dora_indicators": [32 * 4],
				"scores": [25000, 25000, 25000, 25000],
				"riichi": [true, false, false, false],
				"hands": [[], [0, 1], [0, 1], [0, 1]],
				"melds": [[], [], [], []],
				"kitas": [[], [], [], []],
				"discards": [riv_single_called, [], [], []],
			})
			print("  [OK] %s 3D table tsumogiri shading & deeper last-discard yellow verified" % sname)
	view_px.queue_free()
	view_hd.queue_free()

	# 8. Verify ReplayExporter (Native JSON + 4P/3P Tenhou JSON + Brawl guard + Export dialog)
	var tenhou_ready_round := parsed_replay.duplicate(true)
	tenhou_ready_round["chars"] = [{"id": "roxy", "names": {"zh_CN": "洛琪希", "en": "Roxy"}}, {}, {}, {}]
	var native_str := ReplayExporterCls.export_native_json(tenhou_ready_round)
	var imp_native := ReplayImporter.parse_text(native_str)
	var t4_res := ReplayExporterCls.export_tenhou_data(tenhou_ready_round)
	var imp_tenhou := ReplayImporter.parse_text(str(t4_res.get("json", "")))
	var sanma_replay := {
		"player_count": 3,
		"local_seat": 0,
		"match_mode": "3p_east",
		"timestamp": 1700000123,
		"events": [
			{
				"event": "round_start", "player_count": 3, "match_mode": "3p_east",
				"aka_dora_enabled": true, "kuitan_allowed": true, "round_wind": 0, "round_index": 0,
				"dealer": 0, "honba": 0, "riichi_sticks": 0, "wall_remaining": 55,
				"dora_indicators": [32 * 4], "scores": [35000, 35000, 35000],
				"hands": [
					MahjongTile.parse_hand_notation("19m123456p789s12z"),
					MahjongTile.parse_hand_notation("111p222p333p44s11z"),
					MahjongTile.parse_hand_notation("444s555s666s11m99s"),
				],
			},
			{"event": "draw", "seat": 0, "tile": 31 * 4, "rinshan": false, "wall_remaining": 54},
			{"event": "discard", "seat": 0, "tile": 31 * 4, "riichi": false, "tsumogiri": true, "scores": [35000, 35000, 35000], "riichi_sticks": 0},
		],
	}
	var t3_res := ReplayExporterCls.export_tenhou_data(sanma_replay)
	var imp_t3 := ReplayImporter.parse_text(str(t3_res.get("json", "")))
	var brawl_exp := ReplayExporterCls.export_tenhou_data({"player_count": 4, "match_mode": "brawl_dual_2v2", "events": parsed_replay["events"]})
	if not bool(imp_native.get("ok", false)) or (imp_native.get("meta", {}).get("chars", []) as Array).size() != 4 or not bool(t4_res.get("ok", false)) or not bool(imp_tenhou.get("ok", false)) or (imp_tenhou.get("events", []) as Array).is_empty() or not bool(t3_res.get("ok", false)) or not bool(imp_t3.get("ok", false)) or int(imp_t3.get("meta", {}).get("player_count", 0)) != 3 or bool(brawl_exp.get("ok", true)):
		printerr("[FAIL] ReplayExporter verification failed: native=%s t4=%s imp_t4=%s t3=%s brawl=%s" % [str(imp_native.get("ok")), str(t4_res.get("ok")), str(imp_tenhou.get("ok")), str(t3_res.get("ok")), str(brawl_exp.get("ok"))])
		errs += 1
	else:
		print("  [OK] ReplayExporter Native + 4P/3P Tenhou round-trip & Brawl Tenhou guard verified")

	# 9. Verify Multi-Round Scroll Preservation, Whole-Hanchan Mistake Jump, Export Dialog, Bookmarks & Practice Resume
	StatsManager.delete_all_bookmarks()
	var multi_events: Array = []
	for r_i in range(14):
		var rs_base: Dictionary = (parsed_replay["events"][0] as Dictionary).duplicate(true)
		rs_base["round_wind"] = r_i / 4
		rs_base["round_index"] = r_i % 4
		rs_base["honba"] = 0
		multi_events.append(rs_base)
		if r_i == 0 or r_i == 12:
			multi_events.append({"event": "draw", "seat": 0, "tile": draw_5z, "rinshan": false, "wall_remaining": 67})
			multi_events.append({"event": "discard", "seat": 0, "tile": cut_5p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0})
			multi_events.append({"event": "draw", "seat": 1, "tile": 33 * 4, "rinshan": false, "wall_remaining": 66})

	var modal2 := ReplayModal.new()
	add_child(modal2)
	var parsed_multi_res := ReplayImporter.parse_text(JSON.stringify({
		"player_count": 4, "local_seat": 0, "match_mode": "4p_south", "timestamp": 1700000999, "events": multi_events
	}))
	var multi_data: Dictionary = (parsed_multi_res["meta"] as Dictionary).duplicate(true)
	multi_data["timestamp"] = 1700000999
	multi_data["events"] = parsed_multi_res["events"]
	modal2.visible = true
	modal2._viewing_bookmark_id = ""
	modal2._current_path = "smoke_multi_test"
	modal2._current_data = multi_data
	modal2._rounds.clear()
	var cur_r: Dictionary = {}
	for ev in multi_data["events"]:
		if str(ev.get("event", "")) == "round_start":
			if not cur_r.is_empty():
				modal2._rounds.append(cur_r)
			cur_r = {"start": ev, "steps": []}
		elif not cur_r.is_empty():
			(cur_r["steps"] as Array).append(ev)
	if not cur_r.is_empty():
		modal2._rounds.append(cur_r)
	modal2._cur_round_idx = 0
	modal2._cur_step_idx = 1
	modal2._rebuild_round_analyzers()
	modal2._show_viewer()
	await get_tree().process_frame
	await get_tree().process_frame

	var max_sh := maxi(0, int(modal2._round_tabs_box.size.x) - int(modal2._round_scroll.size.x))
	var keep_target := mini(max_sh, 100)
	if max_sh <= 20 or modal2._round_tab_btns.size() <= 4:
		printerr("[FAIL] ReplayModal round tabs did not overflow horizontally (vw=%.1f cw=%.1f)" % [modal2._round_scroll.size.x, modal2._round_tabs_box.size.x])
		errs += 1
	else:
		# Pick a round tab visible within [keep_target, keep_target + vw]
		var vw_sz := int(modal2._round_scroll.size.x)
		var test_btn_idx := -1
		for bi in range(modal2._round_tab_btns.size()):
			var b: Button = modal2._round_tab_btns[bi]
			if int(b.position.x) >= keep_target and int(b.position.x + b.size.x) <= keep_target + vw_sz:
				test_btn_idx = bi
				break
		if test_btn_idx < 0:
			printerr("[FAIL] Could not pick visible round tab inside [keep_target, keep_target+vw]")
			errs += 1
		else:
			modal2._round_scroll.scroll_horizontal = keep_target
			modal2._saved_round_scroll_h = keep_target
			modal2._switch_round(test_btn_idx, 0)
			await get_tree().process_frame
			await get_tree().process_frame
			if abs(int(modal2._round_scroll.scroll_horizontal) - keep_target) > 4:
				printerr("[FAIL] ReplayModal round scroll jumped on visible tab click (%d -> %d)" % [keep_target, int(modal2._round_scroll.scroll_horizontal)])
				errs += 1
			else:
				print("  [OK] ReplayModal top round bar scroll preserved on visible round click (scroll=%d)" % int(modal2._round_scroll.scroll_horizontal))

	modal2._switch_round(0, 1)
	await get_tree().process_frame
	modal2._jump_mistake(1)
	await get_tree().process_frame
	await get_tree().process_frame
	if modal2._cur_round_idx != 12 or modal2._cur_step_idx != 1 or int(modal2._round_scroll.scroll_horizontal) <= 0:
		printerr("[FAIL] ReplayModal global forward mistake jump failed: round=%d step=%d scroll=%d" % [modal2._cur_round_idx, modal2._cur_step_idx, int(modal2._round_scroll.scroll_horizontal)])
		errs += 1
	else:
		modal2._jump_mistake(-1)
		if modal2._cur_round_idx != 0 or modal2._cur_step_idx != 1:
			printerr("[FAIL] ReplayModal global backward mistake jump failed: round=%d step=%d" % [modal2._cur_round_idx, modal2._cur_step_idx])
			errs += 1
		else:
			print("  [OK] ReplayModal whole-hanchan mistake jump (R0 <-> R12 across 11 clean rounds) & auto-scroll verified")

	ReplayExporterCls.open_export_dialog(modal2, multi_data)
	modal2._on_bookmark_btn_pressed()
	var saved_bms := StatsManager.list_bookmarks()
	if saved_bms.size() != 1:
		printerr("[FAIL] Replay bookmark save failed: count=%d" % saved_bms.size())
		errs += 1
	else:
		var bmid := str(saved_bms[0]["id"])
		StatsManager.update_bookmark_note(bmid, "Test study note")
		var reloaded_bms := StatsManager.list_bookmarks()
		if reloaded_bms.is_empty() or str(reloaded_bms[0].get("note", "")) != "Test study note":
			printerr("[FAIL] StatsManager bookmark note update failed")
			errs += 1
		else:
			var snap_bm := ReplayAnalyzer.build_playable_snapshot(modal2._rounds[0], 1, 0)
			GameSession.setup_training_from_bookmark(reloaded_bms[0], snap_bm)
			var bm_train_node := (load("res://src/scenes/table_scene.tscn") as PackedScene).instantiate()
			add_child(bm_train_node)
			bm_train_node._on_training_bookmark_pressed()
			var bms_after_train := StatsManager.list_bookmarks()
			if bm_train_node.engine.phase == MatchEngine.Phase.MATCH_OVER or bm_train_node._train_save_bm_btn == null or bms_after_train.size() != 2:
				printerr("[FAIL] Training bookmark save / bookmark-to-training resume failed: train_bms=%d" % bms_after_train.size())
				errs += 1
			else:
				print("  [OK] Bookmarks CRUD, Replay -> Practice Resume & Training Mode bookmark verified (total=%d)" % bms_after_train.size())
			bm_train_node.queue_free()
	modal2.queue_free()
	StatsManager.delete_all_bookmarks()

	# Live MJAI TCPServer loopback test (including hello/join + 2-step Riichi reach -> dahai)
	var srv := TCPServer.new()
	var listen_port := 0
	for cand_port in range(18920, 18940):
		if srv.listen(cand_port, "127.0.0.1") == OK:
			listen_port = cand_port
			break
	if listen_port == 0:
		printerr("[FAIL] Could not bind local TCPServer for MJAI loopback test")
		errs += 1
	else:
		var prev_en := Settings.mjai_enabled
		var prev_ep := Settings.mjai_endpoint
		var prev_sm := Settings.mjai_seat_mode
		var prev_to := Settings.mjai_timeout_sec
		Settings.mjai_enabled = true
		Settings.mjai_endpoint = "tcp://127.0.0.1:%d" % listen_port
		Settings.mjai_seat_mode = "all"
		Settings.mjai_timeout_sec = 3.0

		var eng_m := MatchEngine.new()
		eng_m.start_match(RulesConfig.from_mode("4p_east"), 777)
		eng_m.hands[1] = MahjongTile.parse_hand_notation("123m456p789s23m55z")
		var draw1 := MahjongTile.parse_hand_notation("1m")
		eng_m.hands[1].append(draw1[0])
		eng_m.turn_seat = 1
		eng_m.drawn_tile_id = draw1[0]
		eng_m.phase = MatchEngine.Phase.WAIT_SELF_ACTION
		var acts1 := eng_m.get_self_actions(1)
		var riichi_cut_code := MjaiProtocol.tile_id_to_mjai(int(acts1["riichi_discards"][0]), true)

		var bridge := MjaiBridge.new()
		add_child(bridge)
		var got_res := {"done": false, "act": {}}
		bridge.request_self_action(eng_m, 1, func(act: Dictionary):
			got_res["act"] = act
			got_res["done"] = true
		)

		var peer: StreamPeerTCP = null
		var rx_acc := ""
		var sent_hello := false
		for _tick in range(120):
			if peer == null and srv.is_connection_available():
				peer = srv.take_connection()
			if peer != null:
				peer.poll()
				if not sent_hello and peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
					peer.put_data((JSON.stringify({"type": "hello"}) + "\n").to_utf8_buffer())
					sent_hello = true
				var av := peer.get_available_bytes()
				if av > 0:
					rx_acc += peer.get_utf8_string(av)
				while rx_acc.find("\n") != -1:
					var nl := rx_acc.find("\n")
					var line := rx_acc.substr(0, nl).strip_edges()
					rx_acc = rx_acc.substr(nl + 1)
					if line == "":
						continue
					var msg: Variant = JSON.parse_string(line)
					if typeof(msg) != TYPE_DICTIONARY:
						continue
					var mtype := str((msg as Dictionary).get("type", ""))
					if mtype == "join":
						continue
					elif mtype == "tsumo" and int((msg as Dictionary).get("actor", -1)) == 0:
						# Passive event -> none; Wait: for self action on seat 1, reply reach on the final event
						peer.put_data((JSON.stringify({"type": "reach", "actor": 1}) + "\n").to_utf8_buffer())
					elif mtype == "reach":
						peer.put_data((JSON.stringify({"type": "dahai", "actor": 1, "pai": riichi_cut_code, "tsumogiri": false}) + "\n").to_utf8_buffer())
					else:
						peer.put_data((JSON.stringify({"type": "none"}) + "\n").to_utf8_buffer())
			if bool(got_res["done"]):
				break
			await get_tree().process_frame

		var act_out: Dictionary = got_res["act"]
		if not bool(got_res["done"]) or str(act_out.get("action", "")) != "discard" or not bool(act_out.get("riichi", false)):
			printerr("[FAIL] MJAI TCP loopback 2-step Riichi failed: done=%s act=%s" % [str(got_res["done"]), str(act_out)])
			errs += 1
		else:
			print("  [OK] MjaiBridge TCP NDJSON loopback & 2-step Riichi (reach -> dahai) verified")

		if peer != null:
			peer.disconnect_from_host()
		srv.stop()
		bridge.queue_free()
		Settings.mjai_enabled = prev_en
		Settings.mjai_endpoint = prev_ep
		Settings.mjai_seat_mode = prev_sm
		Settings.mjai_timeout_sec = prev_to

	print("=== Smoke Test Complete (errors=%d) ===" % errs)
	get_tree().quit(0 if errs == 0 else 1)
