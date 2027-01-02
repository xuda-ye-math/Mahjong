extends SceneTree
## Run with godot --headless --path . -s tests/live_bookmarks.gd
## Uses the real top bar, replay decoder and local store. Removes only test-created IDs.

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var stats := root.get_node("StatsManager")
	var table = load("res://src/scenes/table_scene.gd").new()
	table._shake_root = Control.new()
	root.add_child(table._shake_root)
	table._build_top_bar()
	for mode in ["4p_east", "3p_east"]:
		var eng: MatchEngine = table.engine
		eng.start_match(RulesConfig.from_mode(mode), 7777 if mode == "4p_east" else 8888)
		table._match_replay_id = -Time.get_ticks_usec()
		table._refresh_top_bar()
		await process_frame
		_check(table._btn_settings.global_position == Vector2(914, 8), "Gear moved")
		_check(table._live_btn.global_position == Vector2(874, 8), "Ribbon moved")
		var hand: Array = eng.hands[0].duplicate()
		var drawn := eng.drawn_tile_id
		table._live_btn.pressed.emit()
		_check(table._live_marks.size() == 1, "No immediate bookmark")
		var first_id := str(table._live_marks[2]["id"])
		table._live_btn.pressed.emit()
		_check(table._live_marks.is_empty() and not FileAccess.file_exists(stats._bookmark_path_for_id(first_id)), "Toggle failed")
		if mode == "4p_east":
			table._live_btn.pressed.emit()
		var act := AiPlayer.choose_self_action(eng, 0, "master", {})
		_check(act["action"] == "discard", "Seed needs a normal first discard")
		eng.do_discard(0, act["tile_id"], act.get("riichi", false))
		table._refresh_top_bar()
		if mode == "3p_east":
			table._live_btn.pressed.emit()
		var saved: Dictionary = table._live_marks[2]
		_check(saved.step_idx == 1 and saved.drawn_tile == drawn and saved.hand_preview == hand, "Wrong pre-discard state")
		eng._finish_abortive_draw("res_abort_4r")
		table._finish_live_bookmarks()
		var bm: Dictionary = stats.find_bookmark_by_dedup_key(saved.dedup_key)
		_check(bm.source == "live" and bm.round_data.steps[1].tile == act.tile_id, "Actual move missing")
		var modal = load("res://src/ui/replay_modal.gd").new()
		modal._current_data = JSON.parse_string(JSON.stringify({"timestamp": table._match_replay_id}))
		modal._rounds.append(bm.round_data)
		modal._cur_step_idx = 1
		_check(modal._current_bookmark_dedup_key() == saved.dedup_key, "Duplicate in full replay")
		modal.free()
		var analyzer := ReplayAnalyzer.new()
		analyzer.bind_round(bm.round_data, mode)
		var analysis := analyzer.analyze_step(int(bm.step_idx), 0, false)
		_check(analysis.get("grade") == "optimal", "A correct choice should still be reviewable")
		var snapshot := ReplayAnalyzer.build_playable_snapshot(bm.round_data, int(bm.step_idx), 0)
		_check(snapshot.drawn_tile_id == drawn and snapshot.hands[0] == hand, "Practice hand differs")
		_check(stats.delete_bookmark(str(saved.id)), "Test cleanup failed")
		eng.advance_next_round()
		table._refresh_top_bar()
		_check(table._live_marks.is_empty(), "Marker leaked into repeat hand")
		table._live_btn.pressed.emit()
		var repeat_mark: Dictionary = table._live_marks[table._live_target]
		_check(repeat_mark.honba == 1 and repeat_mark.step_idx == 1 and repeat_mark.dedup_key != saved.dedup_key, "Honba/step mismatch")
		table._live_btn.pressed.emit()
		table._finish_live_bookmarks()
		print(mode, " first decision: ", analysis.get("grade"))
	# Find a real call window, then mark both the opener and the call for the host.
	table._is_lan_host = true
	var game: MatchEngine = table.engine
	game.start_match(RulesConfig.from_mode("4p_east"), 7210)
	table._refresh_top_bar()
	table._live_btn.pressed.emit()
	var opening_key: String = table._live_marks[2].dedup_key
	_check(stats.find_bookmark_by_dedup_key(opening_key).is_empty(), "LAN saved too early")
	var called := false
	for i in 160:
		if game.phase == MatchEngine.Phase.WAIT_SELF_ACTION:
			game.do_discard(game.turn_seat, game.drawn_tile_id)
		elif game.phase == MatchEngine.Phase.WAIT_CLAIMS:
			if 0 in game.pending_claim_seats:
				table._refresh_top_bar()
				table._live_btn.pressed.emit()
				called = true
			for seat in game.pending_claim_seats.duplicate():
				game.submit_claim(seat, {"type": "skip"})
			if called:
				break
		else:
			break
	_check(called and table._live_marks.size() == 2, "Missing claim decision")
	var marks: Array = table._live_marks.values()
	game._finish_abortive_draw("res_abort_4r")
	table._finish_live_bookmarks()
	for mark in marks:
		var stored: Dictionary = stats.find_bookmark_by_dedup_key(mark.dedup_key)
		var step := int(stored.step_idx)
		if step > 1:
			_check(stored.round_data.steps[step - 1].event == "discard", "Wrong claim step")
		_check(stats.delete_bookmark(str(stored.id)), "Host cleanup failed")
	table.engine.rules = RulesConfig.from_mode("brawl_dual_2v2")
	table._refresh_top_bar()
	await process_frame
	_check(not table._live_btn.visible and table._btn_settings.global_position.x == 914, "Brawl HUD overlap")
	table._shake_root.free()
	table.free()
	print("Live bookmark failures: ", failures)
	quit(1 if failures else 0)
