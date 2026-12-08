class_name ReplayExporter
extends RefCounted
## Match replay exporter supporting:
##   1. Native Neon Mahjong Parlor JSON (100% lossless, includes characters, wall & outcomes)
##   2. Tenhou / Tenhou-compatible JSON (`log` format for 3P/4P standard matches)

static func sanitize_json_value(val: Variant) -> Variant:
	match typeof(val):
		TYPE_FLOAT:
			var f := float(val)
			if is_finite(f) and absf(f - roundf(f)) < 0.0001:
				return int(roundf(f))
			return f
		TYPE_ARRAY:
			var out_arr: Array = []
			for item in (val as Array):
				out_arr.append(sanitize_json_value(item))
			return out_arr
		TYPE_DICTIONARY:
			var out_dict: Dictionary = {}
			var src: Dictionary = val
			for k in src.keys():
				out_dict[k] = sanitize_json_value(src[k])
			return out_dict
		_:
			return val

static func export_native_json(data: Dictionary) -> String:
	var clean := sanitize_json_value(data) as Dictionary
	return JSON.stringify(clean, "  ")

static func _tid_to_tenhou(tid: int, aka: bool) -> int:
	if aka:
		if tid == MahjongTile.RED_5M_ID:
			return 51
		if tid == MahjongTile.RED_5P_ID:
			return 52
		if tid == MahjongTile.RED_5S_ID:
			return 53
	var t := tid >> 2
	if t >= 0 and t <= 8:
		return 11 + t
	if t >= 9 and t <= 17:
		return 21 + (t - 9)
	if t >= 18 and t <= 26:
		return 31 + (t - 18)
	if t >= 27 and t <= 33:
		return 41 + (t - 27)
	return -1

static func _to_tenhou_codes(arr: Array, aka: bool, sort_codes: bool = false) -> Array[int]:
	var out: Array[int] = []
	for v in arr:
		var c := _tid_to_tenhou(int(v), aka)
		if c >= 0:
			out.append(c)
	if sort_codes:
		out.sort()
	return out

static func _format_tenhou_call(mtype: String, from_seat: int, seat: int, pcount: int, called_tid: int, tiles: Array, aka: bool) -> String:
	var c_str := "%02d" % _tid_to_tenhou(called_tid, aka)
	var others: Array[String] = []
	for raw_t in tiles:
		var ti := int(raw_t)
		if ti != called_tid:
			others.append("%02d" % _tid_to_tenhou(ti, aka))
	if mtype == "chi":
		return "c" + c_str + "".join(others)
	var rel := (from_seat - seat + pcount) % pcount
	if mtype == "pon" and others.size() >= 2:
		if pcount == 3:
			return ("p" + c_str + others[0] + others[1]) if rel == 2 else ("p" + others[0] + others[1] + c_str)
		if rel == 3:
			return "p" + c_str + others[0] + others[1]
		if rel == 2:
			return "p" + others[0] + c_str + others[1]
		return "p" + others[0] + others[1] + c_str
	if mtype == "daiminkan" and others.size() >= 3:
		if pcount == 3:
			return ("m" + c_str + others[0] + others[1] + others[2]) if rel == 2 else ("m" + others[0] + others[1] + others[2] + c_str)
		if rel == 3:
			return "m" + c_str + others[0] + others[1] + others[2]
		if rel == 2:
			return "m" + others[0] + c_str + others[1] + others[2]
		return "m" + others[0] + others[1] + others[2] + c_str
	return ""

static func export_tenhou_data(data: Dictionary) -> Dictionary:
	var mode := str(data.get("match_mode", "4p_east"))
	var pcount := int(data.get("player_count", 4))
	if mode.begins_with("brawl_") or not (pcount in [3, 4]):
		return {"ok": false, "error": I18n.t("replay_export_tenhou_unavail")}

	var events: Array = data.get("events", [])
	var rounds: Array[Dictionary] = []
	var cur_round: Dictionary = {}
	for ev in events:
		if typeof(ev) != TYPE_DICTIONARY:
			continue
		if str(ev.get("event", "")) == "round_start":
			if not cur_round.is_empty():
				rounds.append(cur_round)
			cur_round = {"start": ev, "steps": []}
		elif not cur_round.is_empty():
			(cur_round["steps"] as Array).append(ev)
	if not cur_round.is_empty():
		rounds.append(cur_round)
	if rounds.is_empty():
		return {"ok": false, "error": "Replay has 0 rounds"}

	var names: Array[String] = []
	var chars: Array = data.get("chars", [])
	for s in range(pcount):
		var nm := "Player %d" % (s + 1)
		if s < chars.size() and typeof(chars[s]) == TYPE_DICTIONARY:
			var nd: Dictionary = chars[s].get("names", {})
			nm = str(nd.get(I18n.current_locale, nd.get("zh_CN", nd.get("en", nm))))
		names.append(nm)

	var first_rs: Dictionary = rounds[0]["start"]
	var first_aka := bool(first_rs.get("aka_dora_enabled", true))
	var first_kuitan := bool(first_rs.get("kuitan_allowed", true))
	var disp_str := ("三" if pcount == 3 else "四") + ("南" if mode.ends_with("_south") else "東") + ("喰" if first_kuitan else "") + ("赤" if first_aka else "")

	var log_arr: Array = []
	for r in rounds:
		var rs: Dictionary = r["start"]
		var steps: Array = r["steps"]
		var aka := bool(rs.get("aka_dora_enabled", true))
		var rwind := int(rs.get("round_wind", 0))
		var rindex := int(rs.get("round_index", 0))
		var honba := int(rs.get("honba", 0))
		var rsticks := int(rs.get("riichi_sticks", 0))
		var rinfo := [rwind * pcount + rindex, honba, rsticks]

		var init_scores: Array[int] = []
		var raw_sc: Array = rs.get("scores", [])
		for s in range(pcount):
			init_scores.append(int(raw_sc[s]) if s < raw_sc.size() else (35000 if pcount == 3 else 25000))

		var dora_codes := _to_tenhou_codes(rs.get("dora_indicators", []), aka)
		var ura_codes: Array[int] = []

		var init_hands: Array = []
		var raw_hands: Array = rs.get("hands", [])
		for s in range(pcount):
			var sh: Array = raw_hands[s] if s < raw_hands.size() else []
			init_hands.append(_to_tenhou_codes(sh, aka, true))

		var draws: Array = []
		var discs: Array = []
		var last_drawn: Array[int] = []
		for _s in range(pcount):
			draws.append([])
			discs.append([])
			last_drawn.append(-1)

		var outcome: Array = ["流局"]
		for ev in steps:
			if typeof(ev) != TYPE_DICTIONARY:
				continue
			var etype := str(ev.get("event", ""))
			if etype == "draw" and ev.has("tenpai"):
				etype = "round_draw"
			match etype:
				"draw":
					var s := clampi(int(ev.get("seat", 0)), 0, pcount - 1)
					var tid := int(ev.get("tile", -1))
					if tid >= 0:
						(draws[s] as Array).append(_tid_to_tenhou(tid, aka))
						last_drawn[s] = tid
				"discard":
					var s := clampi(int(ev.get("seat", 0)), 0, pcount - 1)
					var tid := int(ev.get("tile", -1))
					var is_ri := bool(ev.get("riichi", false))
					var is_ts := bool(ev.get("tsumogiri", tid == last_drawn[s]))
					var code := 60 if is_ts else _tid_to_tenhou(tid, aka)
					(discs[s] as Array).append(("r%d" % code) if is_ri else code)
					last_drawn[s] = -1
				"chi", "pon", "daiminkan":
					var s := clampi(int(ev.get("seat", 0)), 0, pcount - 1)
					var fs := clampi(int(ev.get("from", 0)), 0, pcount - 1)
					var ctid := int(ev.get("called_tile", -1))
					var mtiles: Array = ev.get("tiles", [])
					var cstr := _format_tenhou_call(etype, fs, s, pcount, ctid, mtiles, aka)
					if cstr != "":
						(draws[s] as Array).append(cstr)
						if etype == "daiminkan":
							(discs[s] as Array).append(0)
					last_drawn[s] = -1
				"kan":
					var s := clampi(int(ev.get("seat", 0)), 0, pcount - 1)
					var kkind := str(ev.get("kan_kind", ""))
					if ev.has("dora_indicators"):
						dora_codes = _to_tenhou_codes(ev["dora_indicators"], aka)
					var ktiles: Array = ev.get("tiles", [])
					if ktiles.size() >= 4 and (kkind == "ankan" or kkind == "shouminkan"):
						var pref := "a" if kkind == "ankan" else "k"
						var kparts: Array[String] = []
						for kt in ktiles:
							kparts.append("%02d" % _tid_to_tenhou(int(kt), aka))
						(discs[s] as Array).append(pref + "".join(kparts))
					last_drawn[s] = -1
				"kita":
					var s := clampi(int(ev.get("seat", 0)), 0, pcount - 1)
					(discs[s] as Array).append("n")
					last_drawn[s] = -1
				"tsumo", "ron":
					var rr: Dictionary = ev.get("result", {})
					var any_r := false
					for w in rr.get("winners", []):
						if bool(w.get("is_riichi", false)):
							any_r = true
							break
					if any_r:
						ura_codes = _to_tenhou_codes(rr.get("ura_dora_indicators", []), aka)
					var deltas: Array[int] = []
					var raw_d: Array = rr.get("deltas", [])
					for s in range(pcount):
						deltas.append(int(raw_d[s]) if s < raw_d.size() else 0)
					var win_out: Array = ["和了"]
					var winners: Array = rr.get("winners", [])
					for wi in range(winners.size()):
						var w: Dictionary = winners[wi]
						var ws := int(w.get("seat", 0))
						var ls := ws if etype == "tsumo" else int(rr.get("loser_seat", 0))
						var ev_d: Dictionary = w.get("eval", {})
						var han := int(ev_d.get("han", 0))
						var fu := int(ev_d.get("fu", 30))
						var pts := int(ev_d.get("total_win_points", ev_d.get("ron_points", 0)))
						var winfo: Array = [ws, ls, ws, "%d符%d飜%d点" % [fu, han, pts]]
						for yk in ev_d.get("yaku", []):
							var yname := I18n.t(str(yk.get("key", "")))
							if bool(yk.get("is_yakuman", false)):
								winfo.append(yname)
							else:
								winfo.append("%s(%d飜)" % [yname, int(yk.get("han", 1))])
						win_out.append(deltas.duplicate() if wi == 0 else ([0, 0, 0] if pcount == 3 else [0, 0, 0, 0]))
						win_out.append(winfo)
					outcome = win_out
				"round_draw":
					var rr: Dictionary = ev.get("result", {})
					var deltas: Array[int] = []
					var raw_d: Array = rr.get("deltas", [])
					for s in range(pcount):
						deltas.append(int(raw_d[s]) if s < raw_d.size() else 0)
					outcome = ["流局", deltas]
				"abort":
					var reason := str(ev.get("reason", "res_draw"))
					match reason:
						"res_abort_9": outcome = ["九種九牌"]
						"res_abort_4w": outcome = ["四風連打"]
						"res_abort_4r": outcome = ["四家立直"]
						"res_abort_4k": outcome = ["四槓散了"]
						_: outcome = ["流局"]

		var r_arr: Array = [rinfo, init_scores, dora_codes, ura_codes]
		for s in range(pcount):
			r_arr.append(init_hands[s])
			r_arr.append(draws[s])
			r_arr.append(discs[s])
		r_arr.append(outcome)
		log_arr.append(r_arr)

	var ts := int(data.get("timestamp", 0))
	var dt := Time.get_datetime_string_from_unix_time(ts, true) if ts > 0 else ""
	var out_dict := {
		"title": ["Neon Mahjong Parlor", dt],
		"name": names,
		"rule": {
			"disp": disp_str,
			"aka": 1 if first_aka else 0,
			"aka51": 1 if first_aka else 0,
			"aka52": 1 if first_aka else 0,
			"aka53": 1 if first_aka else 0,
		},
		"log": log_arr,
	}
	return {"ok": true, "data": out_dict, "json": JSON.stringify(out_dict)}

static func open_export_dialog(parent: Control, data: Dictionary) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var ov := ColorRect.new()
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.color = Color(0.02, 0.04, 0.09, 0.86)
	ov.z_index = 90
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(ov)

	var pnl := PanelContainer.new()
	pnl.position = Vector2(150, 62)
	pnl.size = Vector2(660, 416)
	pnl.add_theme_stylebox_override("panel", NeonStyle.panel(NeonStyle.NEON_CYAN, Color("#0b1322", 0.98), 2, 10))
	ov.add_child(pnl)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	pnl.add_child(vb)

	var hdr := Label.new()
	hdr.text = I18n.t("replay_export_title")
	NeonStyle.apply_label(hdr, 14, NeonStyle.NEON_CYAN)
	vb.add_child(hdr)

	var fmt_row := HBoxContainer.new()
	fmt_row.add_theme_constant_override("separation", 8)
	vb.add_child(fmt_row)

	var native_btn := NeonStyle.make_button(I18n.t("replay_export_fmt_native"), NeonStyle.NEON_CYAN, Vector2(0, 28), 12)
	native_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fmt_row.add_child(native_btn)

	var tenhou_res := export_tenhou_data(data)
	var tenhou_ok := bool(tenhou_res.get("ok", false))
	var tenhou_btn := NeonStyle.make_button(I18n.t("replay_export_fmt_tenhou"), Color("#3a4966"), Vector2(0, 28), 12)
	tenhou_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tenhou_btn.disabled = not tenhou_ok
	if not tenhou_ok:
		tenhou_btn.tooltip_text = str(tenhou_res.get("error", ""))
	fmt_row.add_child(tenhou_btn)

	var te := TextEdit.new()
	te.size_flags_vertical = Control.SIZE_EXPAND_FILL
	te.editable = false
	vb.add_child(te)

	var status_l := Label.new()
	status_l.text = ""
	status_l.clip_text = true
	NeonStyle.apply_label(status_l, 12, NeonStyle.NEON_GREEN)
	vb.add_child(status_l)

	var state := {"fmt": "native"}
	var apply_fmt := func(fmt: String) -> void:
		state["fmt"] = fmt
		if fmt == "tenhou" and tenhou_ok:
			te.text = str(tenhou_res["json"])
			NeonStyle.apply_button_style(native_btn, Color("#3a4966"), 12)
			NeonStyle.apply_button_style(tenhou_btn, NeonStyle.NEON_AMBER, 12)
		else:
			state["fmt"] = "native"
			te.text = export_native_json(data)
			NeonStyle.apply_button_style(native_btn, NeonStyle.NEON_CYAN, 12)
			NeonStyle.apply_button_style(tenhou_btn, Color("#3a4966"), 12)
		status_l.text = ""

	native_btn.pressed.connect(func():
		SfxManager.play("hover")
		apply_fmt.call("native")
	)
	tenhou_btn.pressed.connect(func():
		if not tenhou_ok:
			return
		SfxManager.play("hover")
		apply_fmt.call("tenhou")
	)
	apply_fmt.call("native")

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)

	var copy_btn := NeonStyle.make_button(I18n.t("replay_export_copy"), NeonStyle.NEON_GREEN, Vector2(124, 30), 12)
	copy_btn.pressed.connect(func():
		SfxManager.play("clack")
		DisplayServer.clipboard_set(te.text)
		status_l.add_theme_color_override("font_color", NeonStyle.NEON_GREEN)
		status_l.text = I18n.t("replay_export_copied")
	)
	row.add_child(copy_btn)

	var save_btn := NeonStyle.make_button(I18n.t("replay_export_save"), NeonStyle.NEON_AMBER, Vector2(130, 30), 12)
	save_btn.pressed.connect(func():
		SfxManager.play("hover")
		var fd := FileDialog.new()
		fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		fd.access = FileDialog.ACCESS_FILESYSTEM
		fd.filters = PackedStringArray(["*.json ; Replay JSON"])
		var ts := int(data.get("timestamp", Time.get_unix_time_from_system()))
		fd.current_file = "mahjong_%s_%d.json" % [str(state["fmt"]), ts]
		fd.file_selected.connect(func(path: String):
			var out_path := path if path.to_lower().ends_with(".json") else (path + ".json")
			var f := FileAccess.open(out_path, FileAccess.WRITE)
			if f != null:
				f.store_string(te.text)
				f.close()
				SfxManager.play("clack")
				status_l.add_theme_color_override("font_color", NeonStyle.NEON_GREEN)
				status_l.text = I18n.t("replay_export_saved_fmt", {"path": out_path})
			else:
				status_l.add_theme_color_override("font_color", NeonStyle.NEON_CRIMSON)
				status_l.text = I18n.t("replay_export_save_err")
			fd.queue_free()
		)
		fd.canceled.connect(func(): fd.queue_free())
		ov.add_child(fd)
		fd.popup_centered(Vector2i(620, 420))
	)
	row.add_child(save_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)

	var close_btn := NeonStyle.make_button(I18n.t("menu_close"), NeonStyle.NEON_CRIMSON, Vector2(96, 30), 12)
	close_btn.pressed.connect(func():
		SfxManager.play("hover")
		ov.queue_free()
	)
	row.add_child(close_btn)
