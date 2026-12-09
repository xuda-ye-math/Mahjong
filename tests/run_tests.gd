extends SceneTree
## Comprehensive headless test suite for Neon Mahjong Parlor:
##   1. Tile representation & notation
##   2. Shanten & Ukeire calculator (Standard, Chiitoitsu, Kokushi)
##   3. HandEval Yaku, Fu, Han & exact Riichi scoring (standard + Yakuman)
##   4. 4-language I18n & Extensible CharacterRegistry verification
##   5. Full 4-AI simulated Tonpuu & Hanchan matches across Easy/Normal/Hard
##      verifying zero deadlocks and exact 100,000-point conservation!

var _passed := 0
var _failed := 0

func _init() -> void:
	print("=== Neon Mahjong Parlor Headless Test Suite ===")
	_test_tiles()
	_test_shanten()
	_test_yaku_and_scoring()
	_test_i18n_and_characters()
	_test_full_ai_matches()
	_test_sanma_rules_and_matches()
	_test_meld_variants_and_draw_reveal()
	_test_replay_ai_analysis()
	_test_dora_stability_and_furiten_timing()
	_test_replay_call_and_kan_analysis()
	_test_replay_blunder_and_global_metrics()
	_test_daiminkan_and_kuikae_and_snapshot()
	_test_brawl_and_shouminkan_fixes()
	_test_global_mistakes_and_frontier_and_calls()
	_test_mjai_protocol()
	print("===============================================")
	print("Passed: %d | Failed: %d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

func _assert_eq(actual, expected, label: String) -> void:
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s: expected=%s got=%s" % [label, str(expected), str(actual)])

func _assert_true(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)

func _has_yaku(eval: Dictionary, key: String) -> bool:
	for y in eval.get("yaku", []):
		if y["key"] == key:
			return true
	return false

func _test_tiles() -> void:
	_assert_eq(MahjongTile.code_of(MahjongTile.RED_5M_ID), "0m", "Red 5m code")
	_assert_eq(MahjongTile.code_of(MahjongTile.RED_5P_ID), "0p", "Red 5p code")
	_assert_eq(MahjongTile.code_of(MahjongTile.RED_5S_ID), "0s", "Red 5s code")
	_assert_eq(MahjongTile.next_dora_type(8), 0, "Dora wrap 9m -> 1m")
	_assert_eq(MahjongTile.next_dora_type(30), 27, "Dora wrap North -> East")
	_assert_eq(MahjongTile.next_dora_type(33), 31, "Dora wrap Chun -> Haku")

func _test_shanten() -> void:
	# Complete hand (agari -> -1)
	var h1 := MahjongTile.parse_hand_notation("123m456p789s234m55p")
	_assert_eq(ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(h1), 0), -1, "Complete standard hand shanten=-1")

	# Tenpai ryanmen (waiting 1p, 4p)
	var h2 := MahjongTile.parse_hand_notation("123m23p789s234m55s")
	var c2 := MahjongTile.counts34_from_ids(h2)
	_assert_eq(ShantenCalc.calc_shanten(c2, 0), 0, "Tenpai standard hand shanten=0")
	var w2 := ShantenCalc.get_tenpai_waits(c2, 0)
	_assert_eq(w2, [9, 12], "Waits for 23p are 1p(9) and 4p(12)")

	# Chiitoitsu tenpai (6 pairs + 1 single -> 0 shanten)
	var h3 := MahjongTile.parse_hand_notation("11m33m55p77p22s99s1z")
	var c3 := MahjongTile.counts34_from_ids(h3)
	_assert_eq(ShantenCalc.calc_shanten(c3, 0), 0, "Chiitoitsu tenpai shanten=0")
	_assert_eq(ShantenCalc.get_tenpai_waits(c3, 0), [27], "Chiitoitsu waits on 1z")

	# Kokushi 13-wait tenpai
	var h4 := MahjongTile.parse_hand_notation("19m19p19s1234567z")
	var c4 := MahjongTile.counts34_from_ids(h4)
	_assert_eq(ShantenCalc.calc_shanten(c4, 0), 0, "Kokushi 13-wait shanten=0")
	_assert_eq(ShantenCalc.get_tenpai_waits(c4, 0).size(), 13, "Kokushi 13 waits")

func _test_yaku_and_scoring() -> void:
	var base_ctx := {
		"is_tsumo": true, "seat_wind": 1, "round_wind": 0,
		"is_riichi": false, "is_double_riichi": false, "is_ippatsu": false,
		"is_haitei": false, "is_houtei": false, "is_rinshan": false,
		"is_chankan": false, "is_tenhou": false, "is_chiihou": false,
		"dora_indicators": [], "ura_dora_indicators": [],
		"kuitan_allowed": true, "aka_dora_enabled": true,
	}

	# 1. Pinfu + Tsumo + Tanyao (20 fu, 3 han -> 700/1300 non-dealer)
	var hp := MahjongTile.parse_hand_notation("234m345p678s456m22p")
	var win_p := hp[2] # 4m completing 23m ryanmen
	var ep := HandEval.evaluate(hp, [], win_p, base_ctx)
	_assert_true(ep["valid"], "Pinfu Tsumo Tanyao valid")
	_assert_true(_has_yaku(ep, "yaku_pinfu"), "Has Pinfu")
	_assert_true(_has_yaku(ep, "yaku_tanyao"), "Has Tanyao")
	_assert_true(_has_yaku(ep, "yaku_tsumo"), "Has Menzen Tsumo")
	_assert_eq(ep["fu"], 20, "Pinfu Tsumo is 20 fu")
	_assert_eq(ep["han"], 3, "Pinfu + Tanyao + Tsumo = 3 han")
	_assert_eq(ep["tsumo_non_dealer"], 700, "3 han 20 fu non-dealer pays 700")
	_assert_eq(ep["tsumo_dealer"], 1300, "3 han 20 fu dealer pays 1300")

	# 2. Riichi + Ippatsu + Aka-5p + Pinfu (Ron 4 han 30 fu -> 7700 non-dealer)
	var ctx_r := base_ctx.duplicate()
	ctx_r["is_tsumo"] = false
	ctx_r["is_riichi"] = true
	ctx_r["is_ippatsu"] = true
	var hr := MahjongTile.parse_hand_notation("123m406p789s234m55s")
	var er := HandEval.evaluate(hr, [], hr[0], ctx_r) # 1m? Wait 1m on 23m is ryanmen!
	_assert_true(er["valid"], "Riichi Ippatsu Pinfu Aka valid")
	_assert_true(_has_yaku(er, "yaku_riichi"), "Has Riichi")
	_assert_true(_has_yaku(er, "yaku_ippatsu"), "Has Ippatsu")
	_assert_true(_has_yaku(er, "yaku_aka_dora"), "Has Aka Dora")
	_assert_eq(er["han"], 4, "4 han total")
	_assert_eq(er["fu"], 30, "Closed Pinfu Ron is 30 fu")
	_assert_eq(er["ron_points"], 7700, "4 han 30 fu non-dealer Ron = 7700")

	# 3. Kokushi Musou 13-Wait Double Yakuman (64000 non-dealer Ron)
	var ctx_k := base_ctx.duplicate()
	ctx_k["is_tsumo"] = false
	var hk := MahjongTile.parse_hand_notation("19m19p19s1234567z1m")
	var ek := HandEval.evaluate(hk, [], hk[-1], ctx_k)
	_assert_true(ek["valid"], "Kokushi 13-wait valid")
	_assert_true(_has_yaku(ek, "yaku_kokushi_13"), "Detected Kokushi 13-wait")
	_assert_eq(ek["yakuman_mult"], 2, "Double Yakuman")
	_assert_eq(ek["ron_points"], 64000, "Double Yakuman non-dealer Ron = 64000")

	# 4. Daisangen (Big Three Dragons) Yakuman (32000 non-dealer Ron)
	var hd := MahjongTile.parse_hand_notation("555z666z777z234m99p")
	var ed := HandEval.evaluate(hd, [], hd[-1], ctx_k)
	_assert_true(ed["valid"], "Daisangen valid")
	_assert_true(_has_yaku(ed, "yaku_daisangen"), "Detected Daisangen")
	_assert_eq(ed["ron_points"], 32000, "Yakuman non-dealer Ron = 32000")

	# 5. Chiitoitsu + Chinitsu = 8 han (Baiman 16000 non-dealer Ron)
	var hc := MahjongTile.parse_hand_notation("11m22m33m44m66m77m99m")
	var ec := HandEval.evaluate(hc, [], hc[-1], ctx_k)
	_assert_true(ec["valid"], "Chiitoitsu Chinitsu valid")
	_assert_true(_has_yaku(ec, "yaku_chiitoitsu"), "Has Chiitoitsu")
	_assert_true(_has_yaku(ec, "yaku_chinitsu"), "Has Chinitsu")
	_assert_eq(ec["limit_key"], "limit_baiman", "8 han is Baiman")
	_assert_eq(ec["ron_points"], 16000, "Baiman non-dealer Ron = 16000")

	# 6. No-yaku hand rejected (Dora alone is NOT a yaku!)
	var ctx_ny := base_ctx.duplicate()
	ctx_ny["is_tsumo"] = false
	var hny := MahjongTile.parse_hand_notation("123m406p789s234m55z")
	var eny := HandEval.evaluate(hny, [], hny[1], ctx_ny) # 2m kanchan -> no pinfu, no tanyao, only aka-dora
	_assert_true(not eny["valid"], "No-yaku hand with only Aka-Dora must be invalid")

func _test_i18n_and_characters() -> void:
	# Verify all 4 locale files parse and contain required keys
	for code in ["zh_CN", "en", "ja", "zh_TW"]:
		var txt := FileAccess.get_file_as_string("res://data/i18n/%s.json" % code)
		var parsed = JSON.parse_string(txt)
		_assert_true(typeof(parsed) == TYPE_DICTIONARY and parsed.has("game_title") and parsed.has("yaku_riichi"), "Locale %s valid" % code)
		for rk in [
			"replay_ai_round_rate_fmt", "replay_ai_round_blunder_fmt", "replay_ai_global_rate_fmt",
			"replay_ai_global_blunder_fmt", "replay_ai_global_scanning", "replay_ai_global_no_decisions",
			"replay_ai_prev_err", "replay_ai_next_err",
			"replay_export_btn", "replay_export_short", "replay_export_title",
			"replay_export_fmt_native", "replay_export_fmt_tenhou",
			"replay_export_copy", "replay_export_copied", "replay_export_save",
			"replay_export_saved_fmt", "replay_export_save_err", "replay_export_tenhou_unavail",
			"bm_tab_replays", "bm_tab_bookmarks", "bm_open_btn", "bm_add_btn", "bm_saved_btn",
			"bm_add_tip", "bm_saved_tip", "bm_empty", "bm_clear_all", "bm_clear_confirm",
			"bm_filter_all", "bm_filter_mistakes", "bm_filter_training", "bm_src_replay", "bm_src_training",
			"bm_review_btn", "bm_practice_btn", "bm_note_btn", "bm_note_title", "bm_note_ph",
			"bm_note_save", "bm_remove_btn", "bm_pending_ai", "bm_note_prefix",
		]:
			_assert_true(parsed.has(rk), "Locale %s contains %s" % [code, rk])

	# Verify all 10 character manifests exist and parse cleanly
	var skin_specs := {
		"roxy": ["mage", "casual"],
		"sylphy": ["casual", "fitz"],
		"eris": ["default", "sword_king"],
		"arcueid": ["default", "neco_arc"],
		"sakiko": ["uniform", "oblivionis", "demon"],
		"mutsumi": ["school", "stage", "collab"],
		"uika": ["school", "stage", "collab"],
		"umiri": ["school", "stage", "collab"],
		"nyamu": ["uniform", "amoris", "nekomata"],
		"ritsuki": ["kimono"],
		"ayane": ["crimson"],
		"homura": ["street"],
		"mikan": ["hoodie"],
		"seraphina": ["gothic"],
		"shione": ["default"],
		"rio": ["default"],
	}
	_assert_true(not FileAccess.file_exists("res://data/characters/rin/character.json"), "Removed rin manifest")
	_assert_true(not FileAccess.file_exists("res://data/characters/yoi/character.json"), "Removed yoi manifest")
	_assert_true(not FileAccess.file_exists("res://data/characters/mio/character.json"), "Removed mio manifest")
	_assert_true(not FileAccess.file_exists("res://data/characters/neco_arc/character.json"), "Removed standalone neco_arc manifest")
	for cid in ["roxy", "sylphy", "eris", "arcueid", "sakiko", "mutsumi", "uika", "umiri", "nyamu", "kitkallos", "ritsuki", "ayane", "homura", "mikan", "seraphina", "shione", "rio"]:
		var txt := FileAccess.get_file_as_string("res://data/characters/%s/character.json" % cid)
		var parsed = JSON.parse_string(txt)
		_assert_true(typeof(parsed) == TYPE_DICTIONARY and parsed.get("id", "") == cid, "Character manifest %s valid" % cid)
		for lang in ["zh_CN", "en", "ja", "zh_TW"]:
			_assert_true(parsed.get("names", {}).has(lang), "Character %s has name in %s" % [cid, lang])
			_assert_true(parsed.get("titles", {}).has(lang), "Character %s has title in %s" % [cid, lang])
			_assert_true(parsed.get("bios", {}).has(lang), "Character %s has bio in %s" % [cid, lang])
		var voices: Dictionary = parsed.get("voices", {})
		_assert_true(voices.size() == 7, "Character %s has 7 voices" % cid)
		var lines_d: Dictionary = parsed.get("lines", {})
		_assert_true(lines_d.size() == 7, "Character %s has 7 lines" % cid)
		if skin_specs.has(cid):
			var expected_ids: Array = skin_specs[cid]
			var skins: Array = parsed.get("skins", [])
			_assert_true(skins.size() == expected_ids.size(), "%s manifest defines %d skins" % [cid, expected_ids.size()])
			for si in range(expected_ids.size()):
				_assert_true(str(skins[si].get("id", "")) == str(expected_ids[si]), "%s skin[%d] id=%s" % [cid, si, str(expected_ids[si])])
				_assert_true(skins[si].get("titles", {}).has("zh_CN") and skins[si].get("bios", {}).has("zh_CN"), "%s skin[%d] defines per-skin title & bio" % [cid, si])

func _test_full_ai_matches() -> void:
	var profiles := [
		{"call_tendency": 0.35, "defense_bias": 0.50, "flush_weight": 0.25, "dama_bias": 0.15, "riichi_aggression": 0.72},
		{"call_tendency": 0.25, "defense_bias": 0.85, "flush_weight": 0.25, "dama_bias": 0.35, "riichi_aggression": 0.55},
		{"call_tendency": 0.80, "defense_bias": 0.30, "flush_weight": 0.55, "dama_bias": 0.10, "riichi_aggression": 0.80},
		{"call_tendency": 0.40, "defense_bias": 0.60, "flush_weight": 0.78, "dama_bias": 0.45, "riichi_aggression": 0.65},
	]

	var diffs := ["easy", "normal", "hard", "master"]
	_assert_true(NnAi4P.is_ready("master"), "NnAi4P master weights loaded cleanly from res://assets/ai/mahjong_nn_4p.bin")
	_assert_true(NnAi4P.is_ready("hard"), "NnAi4P hard weights loaded cleanly from res://assets/ai/mahjong_nn_4p_lite.bin")
	_assert_true(NnAi3P.is_ready("master"), "NnAi3P master weights loaded cleanly from res://assets/ai/mahjong_nn_3p.bin")
	_assert_true(NnAi3P.is_ready("hard"), "NnAi3P hard weights loaded cleanly from res://assets/ai/mahjong_nn_3p_lite.bin")
	for di in range(diffs.size()):
		var diff: String = diffs[di]
		var engine := MatchEngine.new()
		var cfg := RulesConfig.from_mode("tonpuu")
		engine.start_match(cfg, 1001 + di * 77)

		var steps := 0
		var rounds_played := 0
		var wins := 0
		var draws := 0

		while engine.phase != MatchEngine.Phase.MATCH_OVER and steps < 8000:
			steps += 1
			if engine.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
				var s := engine.turn_seat
				var act := AiPlayer.choose_self_action(engine, s, diff, profiles[s])
				var ok := false
				match act["action"]:
					"tsumo": ok = engine.do_tsumo(s)
					"ankan": ok = engine.do_ankan(s, int(act["tile_type"]))
					"shouminkan": ok = engine.do_shouminkan(s, int(act["tile_id"]))
					"kyuushu": ok = engine.do_kyuushu_draw(s)
					_: ok = engine.do_discard(s, int(act["tile_id"]), bool(act.get("riichi", false)))
				if not ok:
					printerr("[FAIL] Illegal AI self action in %s: %s" % [diff, str(act)])
					_failed += 1
					break
			elif engine.phase == MatchEngine.Phase.WAIT_CLAIMS:
				var seats := engine.pending_claim_seats.duplicate()
				for cs in seats:
					var cl := AiPlayer.choose_claim_action(engine, cs, diff, profiles[cs])
					engine.submit_claim(cs, cl)
			elif engine.phase == MatchEngine.Phase.ROUND_OVER:
				rounds_played += 1
				var rt: String = str(engine.last_round_result.get("type", ""))
				if rt == "ron" or rt == "tsumo":
					wins += 1
				else:
					draws += 1
				# Verify 100,000 point conservation (scores + riichi sticks on table)
				var total := engine.scores[0] + engine.scores[1] + engine.scores[2] + engine.scores[3] + engine.riichi_sticks * 1000
				_assert_eq(total, 100000, "Point conservation after %s round %d" % [diff, rounds_played])
				engine.advance_next_round()

		_assert_eq(engine.phase, MatchEngine.Phase.MATCH_OVER, "Tonpuu match (%s) finished cleanly" % diff)
		print("  [%s] Tonpuu completed: %d rounds (%d wins, %d draws), final scores=%s" % [diff, rounds_played, wins, draws, str(engine.scores)])

func _test_sanma_rules_and_matches() -> void:
	# 1. Sanma RulesConfig & 1m -> 9m Dora wrap
	var cfg3e := RulesConfig.from_mode("3p_east")
	_assert_true(cfg3e.is_sanma(), "3p_east is Sanma")
	_assert_eq(cfg3e.player_count, 3, "3p_east player_count == 3")
	_assert_eq(cfg3e.starting_points, 35000, "3p_east starting_points == 35000")
	_assert_eq(cfg3e.max_rounds_in_wind(), 3, "3p_east has 3 rounds in wind")
	_assert_eq(cfg3e.max_round_wind(), 0, "3p_east is East-only")
	var cfg3s := RulesConfig.from_mode("3p_south")
	_assert_eq(cfg3s.max_round_wind(), 1, "3p_south is East+South")
	_assert_eq(MahjongTile.next_dora_type(0, true), 8, "Sanma Dora wrap 1m -> 9m")
	_assert_eq(MahjongTile.next_dora_type(0, false), 1, "4P Dora wrap 1m -> 2m")

	# 2. 108-tile deck (zero 2m..8m) & 55 live wall tiles (54 after dealer initial draw)
	var eng := MatchEngine.new()
	eng.start_match(cfg3e, 3030)
	_assert_eq(eng.scores.size(), 3, "Sanma scores array length == 3")
	_assert_eq(eng.get_wall_remaining(), 54, "Sanma live wall has 54 tiles left after dealer initial draw (55 - 1)")
	var all_round_tiles: Array[int] = []
	all_round_tiles.append_array(eng.wall)
	all_round_tiles.append_array(eng.dead_wall)
	for s in range(3):
		all_round_tiles.append_array(eng.hands[s])
	_assert_eq(all_round_tiles.size(), 108, "Sanma deck has exactly 108 tiles")
	var bad_manzu := 0
	for tid in all_round_tiles:
		var t := tid >> 2
		if t >= 1 and t <= 7:
			bad_manzu += 1
	_assert_eq(bad_manzu, 0, "Sanma deck contains zero 2m..8m tiles")

	# 3. Chi strictly prohibited in Sanma
	eng.hands[1] = MahjongTile.parse_hand_notation("23p456p789s111z55z")
	var chi_opts := eng._compute_claim_options(1, 0, MahjongTile.parse_hand_notation("1p")[0], false)
	_assert_true(chi_opts["chi_combos"].is_empty(), "Sanma prohibits Chi even from Kamicha")

	# 4. Kita extraction + Rinshan draw + HandEval yaku_kita (+1 han, preserves Chinitsu/Tanyao)
	var kita_hand := MahjongTile.parse_hand_notation("123456789p22333p")
	var win_3p: int = kita_hand[-1]
	var north_tid := 30 * 4 # 4z North
	var eval_k := HandEval.evaluate(kita_hand, [], win_3p, {
		"is_tsumo": true, "seat_wind": 1, "round_wind": 0, "is_riichi": false,
		"dora_indicators": [29 * 4], # West -> North is Dora too!
		"ura_dora_indicators": [], "kuitan_allowed": true, "aka_dora_enabled": false,
		"is_sanma": true, "kita_tiles": [north_tid],
	})
	_assert_true(eval_k["valid"], "Sanma hand with Kita is valid")
	_assert_true(_has_yaku(eval_k, "yaku_chinitsu"), "Extracted Kita does NOT break Chinitsu")
	_assert_true(_has_yaku(eval_k, "yaku_kita"), "Extracted Kita awards yaku_kita")
	_assert_true(_has_yaku(eval_k, "yaku_dora"), "Extracted Kita also counts when North is Dora")

	# 5. Live MatchEngine do_kita removes North, appends kitas, draws Rinshan
	var eng_k := MatchEngine.new()
	eng_k.start_match(cfg3e, 4040)
	var test_north := 30 * 4 + 1
	var kh: Array[int] = MahjongTile.parse_hand_notation("111p222p333s444s5s")
	kh.append(test_north)
	eng_k.hands[0] = kh
	eng_k.drawn_tile_id = test_north
	eng_k.turn_seat = 0
	eng_k.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	var s_acts := eng_k.get_self_actions(0)
	_assert_true(test_north in s_acts["kita_tiles"], "get_self_actions exposes Kita tile in Sanma")
	var ok_k := eng_k.do_kita(0, test_north)
	_assert_true(ok_k, "do_kita succeeded")
	_assert_eq(eng_k.kitas[0].size(), 1, "kitas[0] recorded extracted North")
	_assert_eq(eng_k.hands[0].size(), 14, "do_kita drew Rinshan replacement tile (14 tiles in hand)")
	_assert_true(eng_k.rinshan_pending, "rinshan_pending active after do_kita")

	# 6. Full automated 3P East & 3P South AI matches (105,000-pt conservation & zero deadlocks!)
	var profiles := [
		{"call_tendency": 0.40, "defense_bias": 0.50, "flush_weight": 0.45, "dama_bias": 0.15, "riichi_aggression": 0.75},
		{"call_tendency": 0.30, "defense_bias": 0.75, "flush_weight": 0.35, "dama_bias": 0.30, "riichi_aggression": 0.60},
		{"call_tendency": 0.65, "defense_bias": 0.35, "flush_weight": 0.60, "dama_bias": 0.15, "riichi_aggression": 0.80},
	]
	for mode_name: String in ["3p_east", "3p_south"]:
		var eng3 := MatchEngine.new()
		eng3.start_match(RulesConfig.from_mode(mode_name), 7001 if mode_name == "3p_east" else 8002)
		var steps := 0
		var rounds := 0
		var kitas_called := 0
		while eng3.phase != MatchEngine.Phase.MATCH_OVER and steps < 9000:
			steps += 1
			if eng3.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
				var s := eng3.turn_seat
				var act := AiPlayer.choose_self_action(eng3, s, "normal", profiles[s])
				var ok := false
				match act["action"]:
					"tsumo": ok = eng3.do_tsumo(s)
					"ankan": ok = eng3.do_ankan(s, int(act["tile_type"]))
					"shouminkan": ok = eng3.do_shouminkan(s, int(act["tile_id"]))
					"kita":
						ok = eng3.do_kita(s, int(act["tile_id"]))
						if ok: kitas_called += 1
					"kyuushu": ok = eng3.do_kyuushu_draw(s)
					_: ok = eng3.do_discard(s, int(act["tile_id"]), bool(act.get("riichi", false)))
				if not ok:
					printerr("[FAIL] Illegal 3P AI self action in %s: %s" % [mode_name, str(act)])
					_failed += 1
					break
			elif eng3.phase == MatchEngine.Phase.WAIT_CLAIMS:
				var seats := eng3.pending_claim_seats.duplicate()
				for cs in seats:
					var cl := AiPlayer.choose_claim_action(eng3, cs, "normal", profiles[cs])
					_assert_true(str(cl.get("type", "")) != "chi", "3P AI never emits Chi")
					eng3.submit_claim(cs, cl)
			elif eng3.phase == MatchEngine.Phase.ROUND_OVER:
				rounds += 1
				var total3 := eng3.scores[0] + eng3.scores[1] + eng3.scores[2] + eng3.riichi_sticks * 1000
				_assert_eq(total3, 105000, "Sanma 105,000-pt conservation after %s round %d" % [mode_name, rounds])
				eng3.advance_next_round()
		_assert_eq(eng3.phase, MatchEngine.Phase.MATCH_OVER, "%s full AI match finished cleanly" % mode_name)
		_assert_true(kitas_called > 0, "%s exercised Sanma Kita (%d times)" % [mode_name, kitas_called])
		print("  [%s] Sanma completed: %d rounds, %d kitas, final scores=%s" % [mode_name, rounds, kitas_called, str(eng3.scores)])

func _test_meld_variants_and_draw_reveal() -> void:
	# 1. Chi & Pon with vs without Red 5 (Aka-5)
	var eng := MatchEngine.new()
	var cfg := RulesConfig.from_mode("4p_east")
	cfg.aka_dora_enabled = true
	eng.start_match(cfg, 9091)
	eng.phase = MatchEngine.Phase.WAIT_CLAIMS
	eng.turn_seat = 3
	eng.last_discard_seat = 3
	eng.last_discard_tile_id = 12 # 4m (type 3) discarded by Kamicha (3) for seat 0
	eng.hands[0] = MahjongTile.parse_hand_notation("123p456p789s11z")
	eng.hands[0].append(16) # 0m (Red 5m)
	eng.hands[0].append(17) # 5m (Black 5m)
	eng.hands[0].append(20) # 6m
	eng.melds[0].clear()
	eng.is_riichi[0] = false
	eng.pending_claim_seats.assign([0])
	eng.submitted_claims.clear()
	var chi_opts := eng.get_claim_options(0)
	_assert_true(chi_opts["chi_combos"].size() >= 2, "Chi offers both Red-5 and normal-5 options (%d)" % chi_opts["chi_combos"].size())
	var has_red_chi := false
	var has_norm_chi := false
	for cc in chi_opts["chi_combos"]:
		if 16 in cc and 20 in cc:
			has_red_chi = true
		if 17 in cc and 20 in cc:
			has_norm_chi = true
	_assert_true(has_red_chi and has_norm_chi, "Chi distinguishes [0m,6m] and [5m,6m]")

	# Pon choice with 0m + 5m + 5m against discarded 5m (19)
	eng.last_discard_seat = 1
	eng.last_discard_tile_id = 19 # 5m
	eng.hands[0] = MahjongTile.parse_hand_notation("123p456p789s1z")
	eng.hands[0].append(16) # 0m
	eng.hands[0].append(17) # 5m
	eng.hands[0].append(18) # 5m
	var pon_opts := eng.get_claim_options(0)
	_assert_eq(pon_opts["pon_combos"].size(), 2, "Pon offers both non-red and red-5 variants when holding 0m+5m+5m")
	_assert_true((17 in pon_opts["pon_combos"][0]) and (18 in pon_opts["pon_combos"][0]), "Pon option 0 uses normal 5m pairs")
	_assert_true((16 in pon_opts["pon_combos"][1]), "Pon option 1 uses Red 0m")

	# 2. Exhaustive draw reveals hands strictly for Tenpai players
	eng.start_match(cfg, 9092)
	eng.hands[0] = MahjongTile.parse_hand_notation("111234567m123p5s") # Tenpai on 5s
	eng.hands[1] = MahjongTile.parse_hand_notation("159m159p159s1234z") # Noten
	eng.hands[2] = MahjongTile.parse_hand_notation("123456789p234s1z") # Tenpai on 1z
	eng.hands[3] = MahjongTile.parse_hand_notation("147m258p369s1234z") # Noten
	eng.wall.clear()
	eng._draw_for_turn(0, false)
	_assert_eq(eng.phase, MatchEngine.Phase.ROUND_OVER, "Empty wall triggers ROUND_OVER")
	_assert_eq(eng.last_round_result["type"], "draw", "Exhaustive draw sets result type='draw'")
	var rev: Array = eng.last_round_result.get("revealed_hands", [])
	_assert_eq(rev.size(), 2, "Only the 2 Tenpai players have revealed hands on exhaustive draw")
	var rev_seats := []
	for rh in rev:
		rev_seats.append(int(rh["seat"]))
	_assert_true((0 in rev_seats) and (2 in rev_seats) and not (1 in rev_seats), "Tenpai reveal matches seats 0 & 2 only")

	# 3. Replay log captures initial hands & round_draw result
	_assert_true(not eng.replay_log.is_empty(), "Replay log is populated")
	_assert_true(eng.replay_log[0].has("hands") and eng.replay_log[0]["hands"].size() == 4, "round_start logs all 4 starting hands")
	_assert_eq(eng.replay_log[-1]["event"], "round_draw", "Exhaustive draw logs distinct 'round_draw' event")

func _test_replay_ai_analysis() -> void:
	for mode in ["4p_east", "3p_east"]:
		var eng := MatchEngine.new()
		eng.start_match(RulesConfig.from_mode(mode), 7777 if mode == "4p_east" else 8888)
		var steps := 0
		while eng.phase != MatchEngine.Phase.ROUND_OVER and eng.phase != MatchEngine.Phase.MATCH_OVER and steps < 600:
			steps += 1
			if eng.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
				var act := AiPlayer.choose_self_action(eng, eng.turn_seat, "master", {})
				match act["action"]:
					"tsumo": eng.do_tsumo(eng.turn_seat)
					"ankan": eng.do_ankan(eng.turn_seat, act["tile_type"])
					"shouminkan": eng.do_shouminkan(eng.turn_seat, act["tile_id"])
					"kita": eng.do_kita(eng.turn_seat, act["tile_id"])
					"kyuushu": eng.do_kyuushu_abort(eng.turn_seat)
					_: eng.do_discard(eng.turn_seat, act["tile_id"], act.get("riichi", false))
			elif eng.phase == MatchEngine.Phase.WAIT_CLAIMS:
				var pend := eng.pending_claim_seats.duplicate()
				for s in pend:
					var cl := AiPlayer.choose_claim_action(eng, s, "master", {})
					eng.submit_claim(s, cl)

		var rdata := {"start": eng.replay_log[0], "steps": eng.replay_log.slice(1)}
		var analyzer := ReplayAnalyzer.new()
		analyzer.bind_round(rdata, mode + ":0")
		while not analyzer.step_background_scan(0, 16):
			pass
		var summary := analyzer.get_round_summary(0)
		_assert_true(int(summary["decisions"]) > 0, "[%s] ReplayAnalyzer found seat-0 decisions (%d)" % [mode, int(summary["decisions"])])
		_assert_eq(int(summary["optimal"]), int(summary["decisions"]), "[%s] Master-played round achieves 100%% replay reconstruction parity (%d/%d)" % [mode, int(summary["optimal"]), int(summary["decisions"])])

		# Verify Softmax probability sum on first valid decision step
		var checked_prob := false
		for sidx in analyzer.get_decision_steps(0):
			var res := analyzer.analyze_step(sidx, 0, false)
			if bool(res.get("valid", false)):
				var psum := 0.0
				for cd in res["candidates"]:
					psum += float(cd["prob"])
				_assert_true(absf(psum - 1.0) < 0.002, "[%s] Replay candidate policy softmax sums to 1.0 (%.4f)" % [mode, psum])
				checked_prob = true
				break
		_assert_true(checked_prob, "[%s] Verified at least one valid analyzed decision step" % mode)
		print("  [%s] ReplayAnalyzer parity verified: %d/%d optimal (100%%)" % [mode, int(summary["optimal"]), int(summary["decisions"])])

func _test_dora_stability_and_furiten_timing() -> void:
	# 1. Dora & Ura-Dora indicators (dead_wall[4..8], [9..13]) must NEVER shift on Rinshan draws (Kita / Kan)
	var eng3 := MatchEngine.new()
	eng3.start_match(RulesConfig.from_mode("3p_east"), 5151)
	var init_d0 := eng3.dead_wall[4]
	var init_u0 := eng3.dead_wall[9]
	var north_ids: Array[int] = [120, 121, 122, 123]
	for k in range(4):
		var nid := north_ids[k]
		if not (nid in eng3.hands[0]):
			eng3.hands[0][0] = nid
		eng3.drawn_tile_id = nid
		eng3.turn_seat = 0
		eng3.phase = MatchEngine.Phase.WAIT_SELF_ACTION
		var ok := eng3.do_kita(0, nid)
		_assert_true(ok, "Sanma Kita #%d succeeded" % (k + 1))
		if eng3.phase == MatchEngine.Phase.WAIT_CLAIMS:
			for cs in eng3.pending_claim_seats.duplicate():
				eng3.submit_claim(cs, {"type": "skip"})
		_assert_eq(eng3.get_dora_indicators()[0], init_d0, "Dora indicator 0 unchanged after Kita #%d" % (k + 1))
		_assert_eq(eng3.get_ura_dora_indicators()[0], init_u0, "Ura-dora indicator 0 unchanged after Kita #%d" % (k + 1))

	# 4P Ankan + Shouminkan preserve Dora indicator 0 while revealing additional indicators
	var eng4 := MatchEngine.new()
	eng4.start_match(RulesConfig.from_mode("4p_east"), 6262)
	var d4_0 := eng4.dead_wall[4]
	var d4_1 := eng4.dead_wall[5]
	var u4_0 := eng4.dead_wall[9]
	eng4.hands[0] = MahjongTile.parse_hand_notation("1111m456p789s234m5s")
	eng4.drawn_tile_id = eng4.hands[0][-1]
	eng4.turn_seat = 0
	eng4.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	_assert_true(eng4.do_ankan(0, 0), "Ankan succeeded")
	_assert_eq(eng4.get_dora_indicators(), [d4_0, d4_1], "Ankan preserves Dora[0] and reveals Dora[1]")
	_assert_eq(eng4.get_ura_dora_indicators()[0], u4_0, "Ankan preserves Ura-Dora[0]")

	# 2. Furiten timing: 14-tile pre-discard hand must NOT trigger false furiten before discarding
	var eng_f := MatchEngine.new()
	eng_f.start_match(RulesConfig.from_mode("4p_east"), 7373)
	eng_f.discards[0] = [{"tile_id": 21 * 4, "is_riichi_tile": false, "is_tsumogiri": false, "called": false}] # 4s in discards
	# 14-tile hand before discarding: must NOT report discard-furiten on 14 tiles
	eng_f.hands[0] = MahjongTile.parse_hand_notation("123m456p45678s77z1s")
	eng_f.melds[0] = []
	eng_f.temp_furiten[0] = false
	eng_f.riichi_furiten[0] = false
	_assert_true(not eng_f.is_furiten(0), "14-tile pre-discard hand does NOT report false discard-furiten")

	var h13_waits_47 := MahjongTile.parse_hand_notation("123m456p11s56s777z") # 13 tiles waiting 4s/7s
	_assert_true(MatchEngine.is_post_discard_furiten(h13_waits_47, 0, eng_f.discards[0], -1, false), "Post-discard hand waiting on discarded 4s is furiten")

	var h_no_furi := MahjongTile.parse_hand_notation("123m456p567s77z23p") # 13 tiles waiting 1p/4p (not 4s)
	_assert_true(not MatchEngine.is_post_discard_furiten(h_no_furi, 0, eng_f.discards[0], -1, false), "Post-discard hand waiting on 1p/4p is NOT furiten")

	# Hovering a discard that creates self-discard furiten (23455m discarding 5m -> 2345m nobetan waits 2m/5m)
	var h_2345m := MahjongTile.parse_hand_notation("2345m456p789s111z")
	_assert_true(MatchEngine.is_post_discard_furiten(h_2345m, 0, [], 4 * 4 + 1, false), "Hovering 5m on 23455m preview detects post-discard furiten")
	_assert_true(not MatchEngine.is_post_discard_furiten(h_2345m, 0, [], 8 * 4, false), "Hovering 9m on 2345m does not trigger furiten")

	# Temporary furiten clears upon completing a discard after Pon
	eng_f.temp_furiten[0] = true
	eng_f.turn_seat = 0
	eng_f.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	eng_f.hands[0] = MahjongTile.parse_hand_notation("123m456p789s11z223p")
	eng_f.drawn_tile_id = -1
	_assert_true(eng_f.do_discard(0, eng_f.hands[0][-1], false), "Discard after Pon succeeds")
	_assert_true(not eng_f.temp_furiten[0], "temp_furiten clears upon completing discard")

func _test_replay_call_and_kan_analysis() -> void:
	# Verify ReplayAnalyzer detects & analyzes Chi, Pon, Daiminkan, Ankan, and Shouminkan!
	var start_ev := {
		"event": "round_start",
		"player_count": 4,
		"match_mode": "4p_east",
		"aka_dora_enabled": true,
		"kuitan_allowed": true,
		"round_wind": 0,
		"round_index": 0,
		"dealer": 0,
		"honba": 0,
		"riichi_sticks": 0,
		"wall_remaining": 64,
		"dora_indicators": [31 * 4],
		"scores": [25000, 25000, 25000, 25000],
		"hands": [
			MahjongTile.parse_hand_notation("23m44p5555s111z22z"), # seat 0: has 5555s (ankan), 44p (pon), 23m (chi)
			MahjongTile.parse_hand_notation("123456789p1234z"),
			MahjongTile.parse_hand_notation("123456789m1234z"),
			MahjongTile.parse_hand_notation("11223344556677s"),
		],
	}
	var h0: Array = start_ev["hands"][0]
	var tile_5s_list: Array[int] = []
	var tile_4p_list: Array[int] = []
	var tile_2z := -1
	for tid in h0:
		if (tid >> 2) == 22: tile_5s_list.append(int(tid))
		elif (tid >> 2) == 12: tile_4p_list.append(int(tid))
		elif (tid >> 2) == 28: tile_2z = int(tid)
	var draw_6p := 14 * 4 + 1
	var disc_1m := 0 * 4 + 1 # seat 3 discards 1m -> seat 0 can Chi!
	var disc_4p := 12 * 4 + 2 # seat 1 discards 4p -> seat 0 can Pon!
	var draw_4p := 12 * 4 + 3 # seat 0 draws 4th 4p -> can Shouminkan!

	var steps := [
		{"event": "draw", "seat": 0, "tile": draw_6p, "rinshan": false, "wall_remaining": 63},
		{"event": "kan", "seat": 0, "kan_kind": "ankan", "tiles": tile_5s_list, "dora_indicators": [31 * 4, 32 * 4], "total_kans": 1},
		{"event": "draw", "seat": 0, "tile": 33 * 4, "rinshan": true, "wall_remaining": 62},
		{"event": "discard", "seat": 0, "tile": tile_2z, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
		{"event": "discard", "seat": 1, "tile": disc_4p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
		{"event": "pon", "seat": 0, "from": 1, "called_tile": disc_4p, "tiles": [disc_4p, tile_4p_list[0], tile_4p_list[1]]},
		{"event": "discard", "seat": 0, "tile": 33 * 4, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
		{"event": "draw", "seat": 0, "tile": draw_4p, "rinshan": false, "wall_remaining": 61},
		{"event": "kan", "seat": 0, "kan_kind": "shouminkan", "tiles": [disc_4p, tile_4p_list[0], tile_4p_list[1], draw_4p], "dora_indicators": [31 * 4, 32 * 4, 33 * 4], "total_kans": 2},
		{"event": "draw", "seat": 0, "tile": 29 * 4, "rinshan": true, "wall_remaining": 60},
		{"event": "discard", "seat": 0, "tile": draw_6p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
		{"event": "discard", "seat": 3, "tile": disc_1m, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
		{"event": "draw", "seat": 0, "tile": 30 * 4, "rinshan": false, "wall_remaining": 59}, # seat 0 skipped Chi on 1m
	]
	var rdata := {"start": start_ev, "steps": steps}
	var an := ReplayAnalyzer.new()
	an.bind_round(rdata, "kan_call_test")
	var dsteps := an.get_decision_steps(0)
	_assert_true(1 in dsteps, "Ankan step detected as decision step")
	_assert_true(5 in dsteps, "Pon claim step detected as decision step")
	_assert_true(8 in dsteps, "Shouminkan step detected as decision step")
	_assert_true(12 in dsteps, "Chi skip claim step detected as decision step")

	var res_ankan := an.analyze_step(1, 0, false)
	_assert_true(bool(res_ankan.get("valid", false)) and str(res_ankan["actual"]["action"]) == "ankan", "Ankan decision analyzed with actual=ankan")
	var has_ankan_cand := false
	for cd in res_ankan.get("candidates", []):
		if str(cd.get("action", "")) == "ankan":
			has_ankan_cand = true
	_assert_true(has_ankan_cand, "Ankan candidate present in Softmax candidates")

	var res_pon := an.analyze_step(5, 0, false)
	_assert_true(bool(res_pon.get("valid", false)) and str(res_pon["actual"]["action"]) == "pon", "Pon claim analyzed with actual=pon")

	var res_kakan := an.analyze_step(8, 0, false)
	_assert_true(bool(res_kakan.get("valid", false)) and str(res_kakan["actual"]["action"]) == "shouminkan", "Shouminkan analyzed with actual=shouminkan")

	var res_chi := an.analyze_step(12, 0, false)
	_assert_true(bool(res_chi.get("valid", false)) and str(res_chi["actual"]["action"]) == "skip", "Skipped Chi claim analyzed with actual=skip")

func _test_replay_blunder_and_global_metrics() -> void:
	# Build 2 rounds: R0 has an obvious blunder (breaking a closed meld), R1 has an optimal Master move
	var h0_opt := MahjongTile.parse_hand_notation("123m456p78s11124z")
	var d_5z := 31 * 4 + 1 # unrelated honor draw; cutting 5p breaks completed 456p meld
	var cut_5p := h0_opt[4] # 5p
	var r0_raw := {
		"start": {
			"event": "round_start", "player_count": 4, "match_mode": "4p_east",
			"aka_dora_enabled": true, "kuitan_allowed": true, "round_wind": 0, "round_index": 0,
			"dealer": 0, "honba": 0, "riichi_sticks": 0, "wall_remaining": 68,
			"dora_indicators": [32 * 4], "scores": [25000, 25000, 25000, 25000],
			"hands": [
				h0_opt,
				MahjongTile.parse_hand_notation("123456789p1234z"),
				MahjongTile.parse_hand_notation("123456789m1234z"),
				MahjongTile.parse_hand_notation("11223344556677s"),
			],
		},
		"steps": [
			{"event": "draw", "seat": 0, "tile": d_5z, "rinshan": false, "wall_remaining": 67},
			{"event": "discard", "seat": 0, "tile": cut_5p, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
			{"event": "draw", "seat": 1, "tile": 33 * 4, "rinshan": false, "wall_remaining": 66},
		],
	}
	var eng1 := MatchEngine.new()
	eng1.start_match(RulesConfig.from_mode("4p_east"), 7711)
	var first_dec := AiPlayer.choose_self_action(eng1, 0, "master", {})
	if str(first_dec.get("action", "")) == "discard":
		eng1.do_discard(0, int(first_dec["tile_id"]), bool(first_dec.get("riichi", false)))
	else:
		eng1.do_discard(0, eng1.get_legal_discards(0)[0], false)
	var r1_raw := {"start": eng1.replay_log[0], "steps": eng1.replay_log.slice(1)}

	# Round-trip via JSON string so integer fields become TYPE_FLOAT just like disk replays
	var r0: Dictionary = JSON.parse_string(JSON.stringify(r0_raw))
	var r1: Dictionary = JSON.parse_string(JSON.stringify(r1_raw))

	var an0 := ReplayAnalyzer.new()
	an0.bind_round(r0, "test_blunder:0")
	an0.step_background_scan(0, 16)
	var s0 := an0.get_round_summary(0)
	_assert_eq(int(s0["decisions"]), 1, "R0 has 1 decision")
	_assert_eq(int(s0["blunders"]), 1, "R0 flags breaking completed 456p meld as blunder")
	_assert_true(absf(float(s0["blunder_rate"]) - 1.0) < 0.001, "R0 blunder_rate == 1.0")
	_assert_eq(an0.find_next_mistake(0, 0, 1), 1, "find_next_mistake locates step 1")

	var an1 := ReplayAnalyzer.new()
	an1.bind_round(r1, "test_blunder:1")
	an1.step_background_scan(0, 16)
	var s1 := an1.get_round_summary(0)
	_assert_eq(int(s1["decisions"]), 1, "R1 has 1 decision")
	_assert_eq(int(s1["optimal"]), 1, "R1 Master pick is optimal")
	_assert_eq(int(s1["blunders"]), 0, "R1 blunder count == 0")

	var gs := ReplayAnalyzer.aggregate_summaries([an0, an1], 0)
	_assert_true(bool(gs["done"]) and bool(gs["prepared"]), "Global summary marks all prepared/done")
	_assert_eq(int(gs["decisions"]), 2, "Global decisions == 2")
	_assert_eq(int(gs["optimal"]), 1, "Global optimal == 1")
	_assert_eq(int(gs["blunders"]), 1, "Global blunders == 1")
	_assert_true(absf(float(gs["match_rate"]) - 0.5) < 0.001, "Global match_rate == 0.5")
	_assert_true(absf(float(gs["blunder_rate"]) - 0.5) < 0.001, "Global blunder_rate == 0.5")

func _test_daiminkan_and_kuikae_and_snapshot() -> void:
	# 1. Daiminkan 4-tile meld integrity (NN AI "tiles" + engine open-meld defense)
	var eng_k4 := MatchEngine.new()
	eng_k4.start_match(RulesConfig.from_mode("4p_east"), 5150)
	eng_k4.hands[1] = MahjongTile.parse_hand_notation("123m45p777p89s123z")
	var used_7p: Array[int] = []
	for tid in eng_k4.hands[1]:
		if (tid >> 2) == 15:
			used_7p.append(tid)
	var fourth_7p := -1
	for off in range(4):
		var cand := 15 * 4 + off
		if not (cand in used_7p):
			fourth_7p = cand
			break
	eng_k4.hands[0][0] = fourth_7p
	eng_k4.drawn_tile_id = fourth_7p
	eng_k4.turn_seat = 0
	eng_k4.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	_assert_true(eng_k4.do_discard(0, fourth_7p, false), "Daiminkan setup discard succeeded")
	_assert_eq(eng_k4.phase, MatchEngine.Phase.WAIT_CLAIMS, "Engine entered WAIT_CLAIMS after 7p discard")
	var opts_k4 := eng_k4.get_claim_options(1)
	_assert_true(bool(opts_k4["can_daiminkan"]) and (opts_k4["daiminkan_tiles"] as Array).size() == 3, "Claim options report 3-tile daiminkan_tiles")

	# Verify NN claim output always attaches tiles when returning pon/chi/daiminkan
	var nn_claim4 := NnAi4P.choose_claim_action(eng_k4, 1, opts_k4, {}, "master")
	if str(nn_claim4.get("type", "")) in ["pon", "chi", "daiminkan"]:
		var exp_n := 3 if str(nn_claim4["type"]) == "daiminkan" else 2
		_assert_eq((nn_claim4.get("tiles", []) as Array).size(), exp_n, "NnAi4P claim includes exact hand tile count")

	for cs in eng_k4.pending_claim_seats.duplicate():
		if cs != 1:
			eng_k4.submit_claim(cs, {"type": "skip"})
	_assert_true(eng_k4.submit_claim(1, {"type": "daiminkan", "tiles": opts_k4["daiminkan_tiles"]}), "Submit daiminkan claim succeeded")
	_assert_eq(eng_k4.melds[1].size(), 1, "Daiminkan creates 1 meld")
	_assert_eq((eng_k4.melds[1][0]["tiles"] as Array).size(), 4, "Daiminkan meld contains all 4 tiles")
	var rem_7p := 0
	for tid in eng_k4.hands[1]:
		if (tid >> 2) == 15:
			rem_7p += 1
	_assert_eq(rem_7p, 0, "0 copies of called 7p remain in hand after Daiminkan")

	# Defensive engine fallback if a Daiminkan caller omits "tiles" (3P check too)
	var eng_def := MatchEngine.new()
	eng_def.start_match(RulesConfig.from_mode("3p_east"), 5151)
	eng_def.hands[1] = MahjongTile.parse_hand_notation("123m45p777p89s123z")
	var opts_def := eng_def._compute_claim_options(1, 0, fourth_7p, false)
	var nn_claim3 := NnAi3P.choose_claim_action(eng_def, 1, opts_def, {}, "master")
	if str(nn_claim3.get("type", "")) in ["pon", "daiminkan"]:
		var exp_n3 := 3 if str(nn_claim3["type"]) == "daiminkan" else 2
		_assert_eq((nn_claim3.get("tiles", []) as Array).size(), exp_n3, "NnAi3P claim includes exact hand tile count")
	eng_def.discards[0] = [{"tile_id": fourth_7p, "is_riichi_tile": false, "is_tsumogiri": false, "called": false}]
	eng_def._execute_open_meld(1, 0, fourth_7p, "daiminkan", [])
	_assert_eq((eng_def.melds[1][0]["tiles"] as Array).size(), 4, "Engine defensive Daiminkan fallback still builds 4-tile kan")
	var rem_def := 0
	for tid in eng_def.hands[1]:
		if (tid >> 2) == 15:
			rem_def += 1
	_assert_eq(rem_def, 0, "Engine defensive Daiminkan fallback removes all 3 matching tiles from hand")

	# 2. Kuikae lockout: disallow Chi/Pon if ALL remaining post-call hand tiles are Kuikae-forbidden
	var eng_ku := MatchEngine.new()
	eng_ku.start_match(RulesConfig.from_mode("4p_east"), 5252)
	eng_ku.hands[1] = MahjongTile.parse_hand_notation("23m14m") # 3 melds exposed -> 4 tiles left: 1m,2m,3m,4m
	var tid_1m_other := 1 # seat 1 holds 1m id 0; seat 0 discards id 1
	var opts_ku_chi := eng_ku._compute_claim_options(1, 0, tid_1m_other, false)
	_assert_eq((opts_ku_chi["chi_combos"] as Array).size(), 0, "Kuikae forbids Chi when remaining hand [1m,4m] are both swap-forbidden")
	eng_ku.hands[0][0] = tid_1m_other
	eng_ku.drawn_tile_id = tid_1m_other
	eng_ku.turn_seat = 0
	eng_ku.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	eng_ku.do_discard(0, tid_1m_other, false)
	_assert_true(not (1 in eng_ku.pending_claim_seats), "Seat 1 not prompted for dead-end Kuikae Chi")

	# Contrast: if at least 1 non-forbidden tile (5m) remains, Chi IS allowed & legal discards only include 5m
	var h_legal_chi: Array[int] = MahjongTile.parse_hand_notation("23m15m")
	eng_ku.hands[1] = h_legal_chi
	var opts_ku_ok := eng_ku._compute_claim_options(1, 0, tid_1m_other, false)
	_assert_eq((opts_ku_ok["chi_combos"] as Array).size(), 1, "Chi allowed when 5m remains legal after Kuikae")
	_assert_true(not MatchEngine._has_legal_discard_after_call([0, 1, 2, 3], "pon", 0, [0, 1]), "Pon static guard rejects all-same remaining tiles")
	_assert_true(MatchEngine._has_legal_discard_after_call([0, 1, 2, 16], "pon", 0, [0, 1]), "Pon static guard allows call when non-forbidden tile remains")

	# 3. MatchEngine snapshot export/restore (Training Mode Undo + RNG determinism)
	var eng_s := MatchEngine.new()
	eng_s.start_match(RulesConfig.from_mode("4p_south"), 8899)
	var snap0 := eng_s.export_snapshot()
	var wall0 := eng_s.wall.duplicate()
	var hand0: Array = (eng_s.hands[0] as Array).duplicate()
	var drawn0 := eng_s.drawn_tile_id
	var scores0 := eng_s.scores.duplicate()
	var rlog0 := eng_s.replay_log.size()

	var cut0 := int(eng_s.hands[0][0])
	_assert_true(eng_s.do_discard(0, cut0, false), "Snapshot test discard succeeded")
	if eng_s.phase == MatchEngine.Phase.WAIT_CLAIMS:
		for cs in eng_s.pending_claim_seats.duplicate():
			eng_s.submit_claim(cs, {"type": "skip"})
	var hand1_after: Array = (eng_s.hands[1] as Array).duplicate()
	_assert_true(eng_s.wall.size() != wall0.size() and eng_s.replay_log.size() > rlog0, "Engine state mutated after discard + draw")

	eng_s.restore_snapshot(snap0)
	_assert_eq(eng_s.wall, wall0, "Snapshot restores exact wall")
	_assert_eq(eng_s.hands[0], hand0, "Snapshot restores exact seat 0 hand")
	_assert_eq(eng_s.drawn_tile_id, drawn0, "Snapshot restores drawn_tile_id")
	_assert_eq(eng_s.scores, scores0, "Snapshot restores scores")
	_assert_eq(eng_s.replay_log.size(), rlog0, "Snapshot trims replay_log back")
	_assert_eq(eng_s.turn_seat, 0, "Snapshot restores turn_seat")
	_assert_eq(eng_s.phase, MatchEngine.Phase.WAIT_SELF_ACTION, "Snapshot restores WAIT_SELF_ACTION phase")

	_assert_true(eng_s.do_discard(0, cut0, false), "Re-playing same discard after snapshot succeeds")
	if eng_s.phase == MatchEngine.Phase.WAIT_CLAIMS:
		for cs in eng_s.pending_claim_seats.duplicate():
			eng_s.submit_claim(cs, {"type": "skip"})
	_assert_eq(eng_s.hands[1], hand1_after, "Restored RNG seed/state reproduces identical subsequent draw")

	# 4. External ReplayImporter (Tenhou JSON + Majsoul actions)
	var tenhou_json := JSON.stringify({
		"name": ["P1", "P2", "P3", "P4"],
		"rule": {"aka": 1},
		"log": [[
			[0, 0, 0],
			[25000, 25000, 25000, 25000],
			[41], [],
			[11, 12, 13, 21, 22, 23, 31, 32, 33, 41, 41, 42, 42], [14], [60],
			[11, 12, 13, 21, 22, 23, 31, 32, 33, 43, 43, 44, 44], [24], [60],
			[15, 16, 17, 25, 26, 27, 35, 36, 37, 45, 45, 46, 46], [], [],
			[18, 19, 28, 29, 38, 39, 47, 47, 51, 52, 53, 11, 21], [], [],
			["流局"]
		]]
	})
	var imp_cls = preload("res://src/core/replay_importer.gd")
	var imp_t: Dictionary = imp_cls.parse_text(tenhou_json)
	_assert_true(bool(imp_t.get("ok", false)) and (imp_t.get("events", []) as Array).size() >= 4, "Tenhou JSON replay imported cleanly")

func _test_brawl_and_shouminkan_fixes() -> void:
	# 1. Shouminkan from Shimocha preserves base_count = 3 (sideways_idx = 2, NOT 3)
	var eng_sh := MatchEngine.new()
	eng_sh.start_match(RulesConfig.from_mode("4p_east"), 4141)
	eng_sh.melds[0] = [{"type": "pon", "tiles": [28 * 4, 28 * 4 + 1, 28 * 4 + 2], "called_tile": 28 * 4 + 2, "from_seat": 1}]
	eng_sh.hands[0] = MahjongTile.parse_hand_notation("123m456p789s2z")
	eng_sh.hands[0].append(28 * 4 + 3)
	eng_sh.drawn_tile_id = 28 * 4 + 3
	eng_sh.turn_seat = 0
	eng_sh.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	_assert_true(eng_sh.do_shouminkan(0, 28 * 4 + 3), "Shouminkan execution succeeds")
	_assert_eq(eng_sh.melds[0][0]["type"], "shouminkan", "Meld upgraded to shouminkan")
	_assert_eq((eng_sh.melds[0][0]["tiles"] as Array).size(), 4, "Shouminkan meld holds 4 tiles")

	# 2. 2v2 Dual Resonance: no Ron on ally, cross-table Chi from ally, 1 swap/round, shared team score until bust
	var eng2 := MatchEngine.new()
	eng2.start_match(RulesConfig.from_mode("brawl_dual_2v2"), 6260)
	_assert_eq(eng2.team_scores, [50000, 50000], "2v2 starts with 50000 shared pts per team")
	# Seat 0 waits on 1m & 4m; Seat 2 (Toimen ally) discards 1m -> NO Ron on teammate, YES Chi cross-table!
	eng2.hands[0] = MahjongTile.parse_hand_notation("23m456p789s111z22z")
	eng2.melds[0] = []
	eng2.hands[2] = MahjongTile.parse_hand_notation("1m123456789p123s")
	var tid_1m := int(eng2.hands[2][0])
	eng2.turn_seat = 2
	eng2.drawn_tile_id = tid_1m
	eng2.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	_assert_true(eng2.do_discard(2, tid_1m, false), "Seat 2 ally discard succeeded")
	var opts2 := eng2._compute_claim_options(0, 2, tid_1m, false)
	_assert_true(not bool(opts2["can_ron"]), "Cannot Ron teammate's discard in 2v2")
	_assert_true((opts2["chi_combos"] as Array).size() >= 1, "Can Chi teammate's discard even from Toimen across table")
	if eng2.phase == MatchEngine.Phase.WAIT_CLAIMS:
		for cs in eng2.pending_claim_seats.duplicate():
			eng2.submit_claim(cs, {"type": "skip"})

	# Swap 1 card once per round
	eng2.turn_seat = 0
	eng2.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	var my_t0 := int(eng2.hands[0][0])
	var al_t0 := int(eng2.hands[2][0])
	_assert_true(eng2.can_dual_swap(0), "Dual swap allowed once per round on player's turn")
	_assert_true(eng2.do_dual_swap(0, my_t0, al_t0), "Dual swap succeeded")
	_assert_true((al_t0 in eng2.hands[0]) and (my_t0 in eng2.hands[2]), "Dual swap exchanged exact tile IDs")
	_assert_true(not eng2.can_dual_swap(0), "Dual swap disabled after using 1st charge in round")

	# Team bust check only triggers when team total < 0
	eng2.scores = [25000, -5000, 25000, 25000]
	eng2._sync_dual_team_scores(false)
	eng2.phase = MatchEngine.Phase.ROUND_OVER
	eng2.last_round_result = {"type": "draw", "dealer_repeats": false}
	_assert_true(eng2.advance_next_round(), "Match continues when Seat 1 < 0 but Team 1 total = 20000 >= 0")
	eng2.scores = [25000, -20000, 25000, 15000]
	eng2._sync_dual_team_scores(false)
	eng2.phase = MatchEngine.Phase.ROUND_OVER
	_assert_true(not eng2.advance_next_round(), "Match ends when Team 1 shared score busts < 0")

	# 3. 1v1 Ten-Harada Duel: 2 players, Stage A race -> Stage B (Guess 2 vs Draw 5), 100k pot
	var eng1 := MatchEngine.new()
	eng1.start_match(RulesConfig.from_mode("brawl_duel_1v1"), 7171)
	_assert_eq(eng1.player_count, 2, "1v1 duel sets player_count = 2")
	_assert_eq(eng1.scores, [0, 0], "1v1 duel starts players at 0 pts")
	_assert_eq(eng1.brawl_pot, 100000, "1v1 duel starts with 100,000 extra pot")
	_assert_eq(eng1.duel_stage, "A", "1v1 duel begins in Stage A")

	# Stage A discard into Tenpai forces immediate declaration & transition to Stage B
	eng1.hands[0] = MahjongTile.parse_hand_notation("23m456p789s111z22z")
	var cut_9s := 26 * 4 + 3
	eng1.hands[0].append(cut_9s)
	eng1.drawn_tile_id = cut_9s
	eng1.turn_seat = 0
	eng1.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	_assert_true(eng1.do_discard(0, cut_9s, false), "Stage A Tenpai discard succeeds")
	_assert_eq(eng1.phase, MatchEngine.Phase.DUEL_B_GUESS, "Stage A Tenpai transitions immediately to DUEL_B_GUESS")
	_assert_eq(eng1.duel_stage, "B", "duel_stage transitions to B")
	_assert_eq(eng1.duel_attacker, 0, "Seat 0 recorded as Stage B attacker")
	_assert_eq(eng1.duel_defender, 1, "Seat 1 recorded as Stage B defender")

	# AI Stage B predictor returns 2 distinct valid tile types
	var ai_g := AiPlayer.choose_duel_b_guess(eng1, 1)
	_assert_eq(ai_g.size(), 2, "AI Stage B defender picks exactly 2 tiles")
	_assert_true(ai_g[0] != ai_g[1] and ai_g[0] >= 0 and ai_g[1] < 34, "AI Stage B guesses are 2 distinct valid types")

	# Miss both guesses -> attacker draws 5 non-winning tiles -> repeats Stage B
	eng1.wall = [28 * 4, 29 * 4, 30 * 4, 32 * 4, 33 * 4, 28 * 4 + 1, 29 * 4 + 1, 30 * 4 + 1, 32 * 4 + 1, 33 * 4 + 1]
	var miss_res := eng1.submit_duel_b_guess(1, [5, 6])
	_assert_true(bool(miss_res.get("ok", false)), "Stage B miss resolution succeeds")
	_assert_eq(miss_res.get("outcome", ""), "drawn_missed_repeat", "All 5 non-winning draws repeat Stage B")
	_assert_eq((miss_res.get("drawn", []) as Array).size(), 5, "Attacker draws 5 tiles on defender miss")
	_assert_eq(eng1.duel_b_round, 2, "Stage B advances to sub-round #2")
	_assert_eq(eng1.duel_b_history.size(), 1, "Stage B records prior miss cycle in history")

	# Second cycle: miss guesses + winning 1m inside 5 draws -> claims from 100k pot without deducting defender
	eng1.wall.append(29 * 4 + 2)
	eng1.wall.append(30 * 4 + 2)
	eng1.wall.append(0 * 4 + 2) # 1m wins on draw!
	eng1.wall.append(32 * 4 + 2)
	eng1.wall.append(33 * 4 + 2)
	var win_res := eng1.submit_duel_b_guess(1, [7, 8])
	_assert_eq(win_res.get("outcome", ""), "drawn_won", "Winning within 5 draws ends Stage B with drawn_won")
	_assert_true(eng1.brawl_pot < 100000 and eng1.scores[0] == 100000 - eng1.brawl_pot, "Attacker claims from 100k pot cleanly")
	_assert_eq(eng1.scores[1], 0, "Defender score is NOT deducted on pot payout")

	# Defender hits attacker wait -> round ends immediately (duel_caught)
	var eng1b := MatchEngine.new()
	eng1b.start_match(RulesConfig.from_mode("brawl_duel_1v1"), 7272)
	eng1b.hands[0] = MahjongTile.parse_hand_notation("23m456p789s111z22z")
	eng1b.hands[0].append(26 * 4 + 2)
	eng1b.drawn_tile_id = 26 * 4 + 2
	eng1b.turn_seat = 0
	eng1b.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	eng1b.do_discard(0, 26 * 4 + 2, false)
	var hit_res := eng1b.submit_duel_b_guess(1, [0, 12]) # 0 == 1m wait!
	_assert_eq(hit_res.get("outcome", ""), "guessed_hit", "Matching wait ends round immediately")
	_assert_eq(eng1b.phase, MatchEngine.Phase.ROUND_OVER, "Hit moves match to ROUND_OVER")
	_assert_eq(eng1b.last_round_result.get("type", ""), "duel_caught", "Hit records duel_caught result")

	# Depleting 100k pot ends match
	eng1.brawl_pot = 0
	eng1.phase = MatchEngine.Phase.ROUND_OVER
	_assert_true(not eng1.advance_next_round(), "1v1 duel ends once 100,000 pot reaches 0")

func _test_global_mistakes_and_frontier_and_calls() -> void:
	# 1. Cross-round global mistake navigation (forward, backward, wrapping, skipping clean rounds)
	var hand0_bad := MahjongTile.parse_hand_notation("123m456p78s11124z")
	var draw_5z := 31 * 4 + 1
	var cut_5p_bad := hand0_bad[4]
	var round_with_mistake := {
		"start": {
			"event": "round_start", "player_count": 4, "match_mode": "4p_east",
			"aka_dora_enabled": true, "kuitan_allowed": true, "round_wind": 0, "round_index": 0,
			"dealer": 0, "honba": 0, "riichi_sticks": 0, "wall_remaining": 68,
			"dora_indicators": [32 * 4], "scores": [25000, 25000, 25000, 25000],
			"hands": [
				hand0_bad,
				MahjongTile.parse_hand_notation("123456789p1234z"),
				MahjongTile.parse_hand_notation("123456789m1234z"),
				MahjongTile.parse_hand_notation("11223344556677s"),
			],
		},
		"steps": [
			{"event": "draw", "seat": 0, "tile": draw_5z, "rinshan": false, "wall_remaining": 67},
			{"event": "discard", "seat": 0, "tile": cut_5p_bad, "riichi": false, "tsumogiri": false, "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0},
			{"event": "draw", "seat": 1, "tile": 33 * 4, "rinshan": false, "wall_remaining": 66},
		],
	}
	var round_empty := {
		"start": round_with_mistake["start"].duplicate(true),
		"steps": [],
	}
	var an0 := ReplayAnalyzer.new()
	an0.bind_round(round_with_mistake, "test_r0")
	var an1 := ReplayAnalyzer.new()
	an1.bind_round(round_empty, "test_r1")
	var an2 := ReplayAnalyzer.new()
	an2.bind_round(round_with_mistake.duplicate(true), "test_r2")
	var analyzers := [an0, an1, an2]

	var j1 := ReplayAnalyzer.find_next_mistake_global(analyzers, 0, 0, 0, 1)
	_assert_eq(int(j1["round"]), 0, "Global jump forward from R0 step 0 hits R0 mistake")
	_assert_eq(int(j1["step"]), 1, "Global jump forward from R0 step 0 hits step 1")

	var j2 := ReplayAnalyzer.find_next_mistake_global(analyzers, 0, 0, 1, 1)
	_assert_eq(int(j2["round"]), 2, "Global jump forward from R0 skips clean R1 and reaches R2")
	_assert_eq(int(j2["step"]), 1, "Global jump forward into R2 lands on step 1")

	var j3 := ReplayAnalyzer.find_next_mistake_global(analyzers, 0, 2, 1, 1)
	_assert_eq(int(j3["round"]), 0, "Global jump forward from last mistake wraps to R0")

	var jb1 := ReplayAnalyzer.find_next_mistake_global(analyzers, 0, 2, 1, -1)
	_assert_eq(int(jb1["round"]), 0, "Global jump backward from R2 skips clean R1 and reaches R0")

	var jb2 := ReplayAnalyzer.find_next_mistake_global(analyzers, 0, 0, 1, -1)
	_assert_eq(int(jb2["round"]), 2, "Global jump backward from R0 first mistake wraps to R2")

	# 2. Frontier analysis (step_idx == steps.size()) for live Training bookmarks + build_playable_snapshot
	var live_round := {
		"start": round_with_mistake["start"].duplicate(true),
		"steps": [
			{"event": "draw", "seat": 0, "tile": draw_5z, "rinshan": false, "wall_remaining": 67},
		],
	}
	var an_front := ReplayAnalyzer.new()
	an_front.bind_round(live_round, "test_live")
	var front_res := an_front.analyze_step(1, 0)
	_assert_true(bool(front_res.get("valid", false)), "Frontier training step (steps.size()) produces valid NN analysis")
	_assert_eq(str(front_res.get("grade", "")), "pending", "Frontier training step grade is pending")
	_assert_true((front_res.get("candidates", []) as Array).size() >= 1, "Frontier training step yields >= 1 AI candidates")

	var snap_live := ReplayAnalyzer.build_playable_snapshot(live_round, 1, 0)
	var restored := MatchEngine.new()
	restored.start_match(RulesConfig.from_mode("4p_east"), 1234)
	restored.restore_snapshot(snap_live)
	_assert_eq(int(restored.hands[0].size()), 14, "build_playable_snapshot restores 14-tile drawn hand for Training resume")
	_assert_eq(int(restored.phase), int(MatchEngine.Phase.WAIT_SELF_ACTION), "build_playable_snapshot restores WAIT_SELF_ACTION phase")

	# 3. ReplayImporter Tenhou daiminkan + kita + tsumogiri parsing
	var tenhou_kan_json := JSON.stringify({
		"rule": {"disp": "四東喰赤", "aka": 1},
		"name": ["P0", "P1", "P2", "P3"],
		"log": [[
			[0, 0, 0],
			[25000, 25000, 25000, 25000],
			[45],
			[],
			[11, 11, 11, 12, 13, 14, 15, 16, 17, 18, 19, 21, 22], [23], [60],
			[24, 24, 24, 25, 25, 25, 26, 26, 26, 27, 27, 28, 28], [29], [60],
			[31, 31, 31, 32, 32, 32, 33, 33, 33, 34, 34, 35, 35], ["m11111111", 36], [0, 60],
			[11, 12, 13, 41, 41, 41, 42, 42, 42, 43, 43, 44, 44], [46], [11],
			["流局", [0, 0, 0, 0]]
		]],
	})
	var imp_res := ReplayImporter.parse_text(tenhou_kan_json)
	_assert_true(bool(imp_res.get("ok", false)), "Tenhou replay with daiminkan dummy-0 and tsumogiri parses cleanly")
	var seen_dm := false
	var seen_tsumo := false
	for ev in imp_res.get("events", []):
		if str(ev.get("event", "")) == "daiminkan":
			seen_dm = true
		elif str(ev.get("event", "")) == "discard" and bool(ev.get("tsumogiri", false)):
			seen_tsumo = true
	_assert_true(seen_dm, "Tenhou import emitted daiminkan event")
	_assert_true(seen_tsumo, "Tenhou import emitted tsumogiri=true on code 60 discard")
	print("  [GlobalMistakes + Frontier + TenhouDaiminkan] verified")

func _test_mjai_protocol() -> void:
	# 1. Tile conversion round-trip across all 34 types + red fives + "?"
	for t in range(34):
		var normal_tid := t * 4 + (1 if (t == 4 or t == 13 or t == 22) else 0)
		var code := MjaiProtocol.tile_id_to_mjai(normal_tid, true)
		_assert_eq(MjaiProtocol.mjai_to_tile_type(code), t, "MJAI round-trip type %d (%s)" % [t, code])
	_assert_eq(MjaiProtocol.tile_id_to_mjai(MahjongTile.RED_5M_ID, true), "5mr", "Red 5m -> 5mr")
	_assert_eq(MjaiProtocol.tile_id_to_mjai(MahjongTile.RED_5P_ID, true), "5pr", "Red 5p -> 5pr")
	_assert_eq(MjaiProtocol.tile_id_to_mjai(MahjongTile.RED_5S_ID, true), "5sr", "Red 5s -> 5sr")
	_assert_eq(MjaiProtocol.tile_id_to_mjai(-1, true), "?", "Unknown tile -> ?")
	_assert_eq(MjaiProtocol.mjai_to_tile_type("?"), -1, "? -> -1")

	# 2. Endpoint URL parser
	var ep_http := MjaiBridge.parse_endpoint("http://127.0.0.1:8080/react")
	_assert_true(bool(ep_http.get("ok", false)) and ep_http["scheme"] == "http" and int(ep_http["port"]) == 8080 and ep_http["path"] == "/react", "Parse HTTP endpoint")
	var ep_tcp := MjaiBridge.parse_endpoint("127.0.0.1:9001")
	_assert_true(bool(ep_tcp.get("ok", false)) and ep_tcp["scheme"] == "tcp" and int(ep_tcp["port"]) == 9001, "Parse bare host:port as TCP")
	var ep_ws := MjaiBridge.parse_endpoint("ws://localhost:7777/mjai")
	_assert_true(bool(ep_ws.get("ok", false)) and ep_ws["scheme"] == "ws" and int(ep_ws["port"]) == 7777, "Parse WS endpoint")
	_assert_true(not bool(MjaiBridge.parse_endpoint("").get("ok", false)), "Empty endpoint rejected")

	# 3. Incremental event translation & strict per-seat information hiding
	var eng := MatchEngine.new()
	eng.start_match(RulesConfig.from_mode("4p_east"), 2026)
	var st_seat2 := MjaiProtocol.create_session_state()
	var evs := MjaiProtocol.collect_new_events(eng, 2, st_seat2)
	_assert_true(evs.size() >= 3, "Initial MJAI batch emits start_game, start_kyoku, tsumo")
	_assert_eq(str(evs[0].get("type", "")), "start_game", "Event 0 is start_game")
	_assert_eq(str(evs[1].get("type", "")), "start_kyoku", "Event 1 is start_kyoku")
	var tehais: Array = evs[1]["tehais"]
	_assert_eq(str(tehais[0][0]), "?", "Opponent seat 0 starting hand is masked '?' for seat 2")
	_assert_eq(str(tehais[1][0]), "?", "Opponent seat 1 starting hand is masked '?' for seat 2")
	_assert_eq(str(tehais[3][0]), "?", "Opponent seat 3 starting hand is masked '?' for seat 2")
	_assert_true(str(tehais[2][0]) != "?", "Own seat 2 starting hand is visible for seat 2")
	_assert_eq(str(evs[2].get("type", "")), "tsumo", "Event 2 is dealer draw")
	_assert_eq(str(evs[2].get("pai", "")), "?", "Dealer draw tile is masked '?' for seat 2")

	# 4. Self-action & claim validation (including illegal move rejection & Aka-5 Pon/Chi matching)
	var eng2 := MatchEngine.new()
	eng2.start_match(RulesConfig.from_mode("4p_east"), 42)
	eng2.hands[0] = MahjongTile.parse_hand_notation("234m456p789s123m55z")
	var drawn0: Array[int] = MahjongTile.parse_hand_notation("4m")
	eng2.hands[0].append(drawn0[0])
	eng2.drawn_tile_id = drawn0[0]
	eng2.turn_seat = 0
	eng2.phase = MatchEngine.Phase.WAIT_SELF_ACTION
	var leg0 := eng2.get_legal_discards(0)
	var cut_tid := leg0[0]
	var cut_code := MjaiProtocol.tile_id_to_mjai(cut_tid, true)
	var ok_dahai := MjaiProtocol.parse_self_action(eng2, 0, {"type": "dahai", "actor": 0, "pai": cut_code, "tsumogiri": false}, false)
	_assert_eq(str(ok_dahai.get("action", "")), "discard", "Legal dahai parses to discard")
	_assert_eq(int(ok_dahai.get("tile_id", -1)), cut_tid, "Legal dahai resolves exact tile_id")
	var bad_dahai := MjaiProtocol.parse_self_action(eng2, 0, {"type": "dahai", "actor": 0, "pai": "7z", "tsumogiri": false}, false)
	_assert_true(bad_dahai.is_empty(), "Illegal dahai (tile not in hand) returns empty for safe fallback")
	var bad_hora := MjaiProtocol.parse_self_action(eng2, 0, {"type": "hora", "actor": 0}, false)
	_assert_true(bad_hora.is_empty(), "Illegal hora (not winning hand) returns empty")

	# Aka-5 Pon selection
	eng2.hands[1] = MahjongTile.parse_hand_notation("0m5m123p456s789s11z")
	eng2.melds[1] = []
	eng2.hands[0] = MahjongTile.parse_hand_notation("123m456p789s234m5m")
	eng2.hands[0].append(MahjongTile.parse_hand_notation("9z" if false else "1z")[0])
	var disc_5m: int = int(eng2.hands[0][12]) # normal 5m
	eng2.turn_seat = 0
	eng2.drawn_tile_id = eng2.hands[0][13]
	eng2.do_discard(0, disc_5m, false)
	var pon_red := MjaiProtocol.parse_claim_action(eng2, 1, {"type": "pon", "actor": 1, "target": 0, "pai": "5m", "consumed": ["5mr", "5m"]})
	_assert_eq(str(pon_red.get("type", "")), "pon", "MJAI Pon with red-5 parses cleanly")
	_assert_true(MahjongTile.RED_5M_ID in pon_red.get("tiles", []), "MJAI Pon preserves red-5 selection")
	var skip_cl := MjaiProtocol.parse_claim_action(eng2, 1, {"type": "none", "actor": 1})
	_assert_eq(str(skip_cl.get("type", "")), "skip", "MJAI none claim parses to skip")
	print("  [MjaiProtocol] verified")
