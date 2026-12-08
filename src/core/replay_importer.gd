class_name ReplayImporter
extends RefCounted
## External Mahjong replay importer supporting:
##   1. Native Neon Mahjong Parlor JSON replays
##   2. Tenhou / Tenhou-compatible JSON replays (including Majsoul-to-Tenhou exports)
##   3. Common Majsoul action-stream JSON exports

static func parse_text(raw_text: String) -> Dictionary:
	var txt := raw_text.strip_edges()
	if txt.is_empty():
		return {"ok": false, "error": "Empty input"}

	var parsed = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "error": "Invalid JSON object"}

	var data: Dictionary = parsed
	if data.has("events") and typeof(data["events"]) == TYPE_ARRAY:
		return _import_native(data)
	if data.has("log") and typeof(data["log"]) == TYPE_ARRAY:
		return _import_tenhou(data)
	if data.has("actions") and typeof(data["actions"]) == TYPE_ARRAY:
		return _import_majsoul_actions(data)
	return {"ok": false, "error": "Unrecognized replay format (expected native events, Tenhou log, or Majsoul actions)"}

static func _import_native(data: Dictionary) -> Dictionary:
	var evs: Array = data.get("events", [])
	if evs.is_empty():
		return {"ok": false, "error": "Replay has 0 events"}
	var pcount := int(data.get("player_count", 4))
	var mode := str(data.get("match_mode", "3p_east" if pcount == 3 else "4p_east"))
	var meta := {
		"match_mode": mode,
		"player_count": pcount,
		"local_seat": int(data.get("local_seat", 0)),
		"is_imported": true,
		"source": "native",
	}
	for opt_k in ["chars", "ai_difficulty", "final_scores", "player_rank", "player_score", "match_finished", "is_lan"]:
		if data.has(opt_k):
			meta[opt_k] = data[opt_k]
	return {"ok": true, "meta": meta, "events": evs}

# ==================== TENHOU JSON IMPORTER ====================

static func _tenhou_code_to_type(code: int) -> int:
	if code == 51:
		return 4 # 5m
	if code == 52:
		return 13 # 5p
	if code == 53:
		return 22 # 5s
	if code >= 11 and code <= 19:
		return code - 11
	if code >= 21 and code <= 29:
		return 9 + (code - 21)
	if code >= 31 and code <= 39:
		return 18 + (code - 31)
	if code >= 41 and code <= 47:
		return 27 + (code - 41)
	return -1

static func _alloc_tid(code: int, used_slots: Dictionary) -> int:
	var t := _tenhou_code_to_type(code)
	if t < 0:
		return -1
	if code == 51:
		used_slots[MahjongTile.RED_5M_ID] = true
		return MahjongTile.RED_5M_ID
	if code == 52:
		used_slots[MahjongTile.RED_5P_ID] = true
		return MahjongTile.RED_5P_ID
	if code == 53:
		used_slots[MahjongTile.RED_5S_ID] = true
		return MahjongTile.RED_5S_ID
	var start_off := 1 if (t == 4 or t == 13 or t == 22) else 0
	for off in range(start_off, 4):
		var cand := t * 4 + off
		if not used_slots.has(cand):
			used_slots[cand] = true
			return cand
	return t * 4

static func _extract_two_digit_codes(s: String) -> Array[int]:
	var digits := ""
	for i in range(s.length()):
		var ch := s.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += ch
	var out: Array[int] = []
	var idx := 0
	while idx + 1 < digits.length():
		out.append(int(digits.substr(idx, 2)))
		idx += 2
	return out

static func _take_matching_tid(hand: Array, code: int, used_slots: Dictionary) -> int:
	var t := _tenhou_code_to_type(code)
	if t < 0:
		return -1
	var want_red := (code == 51 or code == 52 or code == 53)
	for i in range(hand.size()):
		var tid := int(hand[i])
		if (tid >> 2) == t:
			if want_red and MahjongTile.is_red_five(tid):
				hand.remove_at(i)
				return tid
			if not want_red and not MahjongTile.is_red_five(tid):
				hand.remove_at(i)
				return tid
	for i in range(hand.size()):
		var tid2 := int(hand[i])
		if (tid2 >> 2) == t:
			hand.remove_at(i)
			return tid2
	return _alloc_tid(code, used_slots)

static func _import_tenhou(data: Dictionary) -> Dictionary:
	var logs: Array = data.get("log", [])
	if logs.is_empty():
		return {"ok": false, "error": "Tenhou log is empty"}

	var names_arr: Array = data.get("name", [])
	var pcount := 3 if names_arr.size() == 3 else 4
	if logs[0] is Array and (logs[0] as Array).size() < 16:
		pcount = 3
	var mode := "3p_east" if pcount == 3 else "4p_east"
	var rule_d: Dictionary = data.get("rule", {}) if typeof(data.get("rule", {})) == TYPE_DICTIONARY else {}
	var aka := int(rule_d.get("aka", 1)) > 0

	var events: Array = []
	var final_scores: Array[int] = []
	for s in range(pcount):
		final_scores.append(25000 if pcount == 4 else 35000)

	for r_entry in logs:
		if typeof(r_entry) != TYPE_ARRAY:
			continue
		var r: Array = r_entry
		if r.size() < 4 + pcount * 3:
			continue

		var used_slots: Dictionary = {}
		var rinfo: Array = r[0] if typeof(r[0]) == TYPE_ARRAY else [0, 0, 0]
		var r_abs := int(rinfo[0]) if rinfo.size() > 0 else 0
		var honba := int(rinfo[1]) if rinfo.size() > 1 else 0
		var rsticks := int(rinfo[2]) if rinfo.size() > 2 else 0
		var round_wind := int(r_abs / pcount)
		var round_index := r_abs % pcount
		var dealer := round_index

		var scores: Array[int] = []
		var raw_sc: Array = r[1] if typeof(r[1]) == TYPE_ARRAY else []
		for s in range(pcount):
			scores.append(int(raw_sc[s]) if s < raw_sc.size() else 25000)
		final_scores = scores.duplicate()

		var dora_ind: Array[int] = []
		for dc in (r[2] if typeof(r[2]) == TYPE_ARRAY else []):
			var dtid := _alloc_tid(int(dc), used_slots)
			if dtid >= 0:
				dora_ind.append(dtid)

		var ura_ind: Array[int] = []
		for uc in (r[3] if typeof(r[3]) == TYPE_ARRAY else []):
			var utid := _alloc_tid(int(uc), used_slots)
			if utid >= 0:
				ura_ind.append(utid)

		var dw_arr: Array[int] = [-1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1]
		for di2 in range(mini(5, dora_ind.size())):
			dw_arr[4 + di2] = dora_ind[di2]
		for ui2 in range(mini(5, ura_ind.size())):
			dw_arr[9 + ui2] = ura_ind[ui2]

		var hands: Array = []
		var draws: Array = []
		var discs: Array = []
		for s in range(pcount):
			var base := 4 + s * 3
			var h: Array[int] = []
			for hc in (r[base] if typeof(r[base]) == TYPE_ARRAY else []):
				var htid := _alloc_tid(int(hc), used_slots)
				if htid >= 0:
					h.append(htid)
			hands.append(h)
			draws.append(r[base + 1] if typeof(r[base + 1]) == TYPE_ARRAY else [])
			discs.append(r[base + 2] if typeof(r[base + 2]) == TYPE_ARRAY else [])

		var wall_rem := 55 if pcount == 3 else 70
		events.append({
			"event": "round_start",
			"player_count": pcount,
			"match_mode": mode,
			"aka_dora_enabled": aka,
			"kuitan_allowed": true,
			"round_wind": round_wind,
			"round_index": round_index,
			"dealer": dealer,
			"honba": honba,
			"riichi_sticks": rsticks,
			"wall_remaining": wall_rem,
			"dead_wall": dw_arr,
			"dora_indicators": dora_ind,
			"scores": scores.duplicate(),
			"hands": hands.duplicate(true),
		})

		var draw_idx: Array[int] = []
		var disc_idx: Array[int] = []
		for _s in range(pcount):
			draw_idx.append(0)
			disc_idx.append(0)

		var cur_seat := dealer
		var last_disc_tid := -1
		var last_disc_seat := -1
		var safety := 0
		while safety < 400:
			safety += 1
			var d_arr: Array = draws[cur_seat]
			var di: int = draw_idx[cur_seat]
			if di >= d_arr.size():
				break
			var d_item = d_arr[di]
			draw_idx[cur_seat] = di + 1
			var drawn_tid := -1

			if typeof(d_item) == TYPE_STRING:
				var ds: String = str(d_item)
				var codes := _extract_two_digit_codes(ds)
				if ds.begins_with("c") and codes.size() >= 3:
					var c_tid := last_disc_tid if last_disc_tid >= 0 else _alloc_tid(codes[0], used_slots)
					var ct := c_tid >> 2
					var h_tiles: Array[int] = []
					var skipped := false
					for cd in codes:
						if not skipped and _tenhou_code_to_type(cd) == ct:
							skipped = true
							continue
						h_tiles.append(_take_matching_tid(hands[cur_seat], cd, used_slots))
					var m_tiles: Array[int] = [c_tid]
					m_tiles.append_array(h_tiles)
					events.append({
						"event": "chi", "seat": cur_seat,
						"from": last_disc_seat if last_disc_seat >= 0 else ((cur_seat + pcount - 1) % pcount),
						"called_tile": c_tid, "tiles": m_tiles,
					})
				elif ds.begins_with("p") and codes.size() >= 3:
					var p_tid := last_disc_tid if last_disc_tid >= 0 else _alloc_tid(codes[0], used_slots)
					var h_tiles_p: Array[int] = [
						_take_matching_tid(hands[cur_seat], codes[1], used_slots),
						_take_matching_tid(hands[cur_seat], codes[2], used_slots),
					]
					var m_tiles_p: Array[int] = [p_tid]
					m_tiles_p.append_array(h_tiles_p)
					events.append({
						"event": "pon", "seat": cur_seat,
						"from": last_disc_seat if last_disc_seat >= 0 else ((cur_seat + 1) % pcount),
						"called_tile": p_tid, "tiles": m_tiles_p,
					})
				elif (ds.begins_with("m") or ds.begins_with("k")) and codes.size() >= 4:
					var k_tid := last_disc_tid if last_disc_tid >= 0 else _alloc_tid(codes[0], used_slots)
					var k_from := last_disc_seat if last_disc_seat >= 0 else ((cur_seat + pcount - 1) % pcount)
					var k_htiles: Array[int] = []
					var k_skip := false
					var k_ct := k_tid >> 2
					for cd in codes:
						if not k_skip and _tenhou_code_to_type(cd) == k_ct:
							k_skip = true
							continue
						k_htiles.append(_take_matching_tid(hands[cur_seat], cd, used_slots))
					var k_all: Array[int] = [k_tid]
					k_all.append_array(k_htiles)
					events.append({
						"event": "daiminkan", "seat": cur_seat,
						"from": k_from, "called_tile": k_tid, "tiles": k_all,
					})
					var d_oi: int = disc_idx[cur_seat]
					if d_oi < (discs[cur_seat] as Array).size() and typeof((discs[cur_seat] as Array)[d_oi]) != TYPE_STRING and int((discs[cur_seat] as Array)[d_oi]) == 0:
						disc_idx[cur_seat] = d_oi + 1
					continue
			else:
				var d_code := int(d_item)
				drawn_tid = _alloc_tid(d_code, used_slots)
				if drawn_tid >= 0:
					(hands[cur_seat] as Array).append(drawn_tid)
					wall_rem = maxi(0, wall_rem - 1)
					events.append({
						"event": "draw", "seat": cur_seat, "tile": drawn_tid,
						"rinshan": false, "wall_remaining": wall_rem,
					})

			# Discard step for cur_seat
			var o_arr: Array = discs[cur_seat]
			var oi: int = disc_idx[cur_seat]
			if oi >= o_arr.size():
				break
			var o_item = o_arr[oi]
			disc_idx[cur_seat] = oi + 1

			var is_riichi := false
			var is_tsumogiri := false
			var disc_tid := -1
			if typeof(o_item) == TYPE_STRING:
				var os: String = str(o_item)
				if os.begins_with("r"):
					is_riichi = true
					var r_code := int(os.substr(1))
					if r_code == 60:
						is_tsumogiri = true
						disc_tid = drawn_tid
						(hands[cur_seat] as Array).erase(disc_tid)
					else:
						disc_tid = _take_matching_tid(hands[cur_seat], r_code, used_slots)
				elif os.begins_with("a") or os.begins_with("k"):
					var kcodes := _extract_two_digit_codes(os)
					var kkind := "ankan" if os.begins_with("a") else "shouminkan"
					var k_all_tids: Array[int] = []
					if kkind == "ankan":
						for kcd in kcodes:
							k_all_tids.append(_take_matching_tid(hands[cur_seat], kcd, used_slots))
					elif not kcodes.is_empty():
						var kt4 := _take_matching_tid(hands[cur_seat], kcodes[-1], used_slots)
						k_all_tids = [kt4, kt4, kt4, kt4]
					if k_all_tids.is_empty():
						var fallback_kt := _alloc_tid(kcodes[0], used_slots) if not kcodes.is_empty() else 0
						k_all_tids = [fallback_kt, fallback_kt, fallback_kt, fallback_kt]
					events.append({
						"event": "kan", "seat": cur_seat, "kan_kind": kkind,
						"tiles": k_all_tids, "dora_indicators": dora_ind.duplicate(),
					})
					continue
				elif os.begins_with("n"):
					var n_tid := _take_matching_tid(hands[cur_seat], 44, used_slots)
					events.append({"event": "kita", "seat": cur_seat, "tile": n_tid})
					continue
			else:
				var o_code := int(o_item)
				if o_code == 0:
					continue
				if o_code == 60:
					is_tsumogiri = true
					disc_tid = drawn_tid
					(hands[cur_seat] as Array).erase(disc_tid)
				else:
					disc_tid = _take_matching_tid(hands[cur_seat], o_code, used_slots)

			if disc_tid >= 0:
				if is_riichi:
					scores[cur_seat] -= 1000
					rsticks += 1
				events.append({
					"event": "discard", "seat": cur_seat, "tile": disc_tid,
					"riichi": is_riichi, "tsumogiri": is_tsumogiri,
					"scores": scores.duplicate(), "riichi_sticks": rsticks,
				})
				last_disc_tid = disc_tid
				last_disc_seat = cur_seat

			# Advance to next seat whose draw cursor can claim or draw
			var jumped := false
			for off in range(1, pcount + 1):
				var cand_s := (cur_seat + off) % pcount
				var cdi: int = draw_idx[cand_s]
				if cdi < (draws[cand_s] as Array).size():
					var nxt = (draws[cand_s] as Array)[cdi]
					if typeof(nxt) == TYPE_STRING and (str(nxt).begins_with("p") or str(nxt).begins_with("m") or str(nxt).begins_with("k")):
						cur_seat = cand_s
						jumped = true
						break
			if not jumped:
				cur_seat = (cur_seat + 1) % pcount

		events.append({"event": "round_end", "result": {"type": "draw", "scores": scores.duplicate()}})

	var chars: Array = []
	for s in range(pcount):
		var nm := str(names_arr[s]) if s < names_arr.size() else ("Player %d" % (s + 1))
		chars.append({"id": "ext_%d" % s, "names": {"zh_CN": nm, "en": nm, "ja": nm, "zh_TW": nm}})

	return {
		"ok": true,
		"meta": {
			"match_mode": mode,
			"player_count": pcount,
			"chars": chars,
			"local_seat": 0,
			"final_scores": final_scores,
			"is_imported": true,
			"source": "tenhou",
		},
		"events": events,
	}

# ==================== MAJSOUL ACTIONS IMPORTER ====================

static func _ms_tile_to_tenhou(tstr: String) -> int:
	if tstr.length() < 2:
		return -1
	var num := int(tstr.substr(0, 1))
	var suit := tstr.substr(1, 1)
	if num == 0:
		if suit == "m": return 51
		if suit == "p": return 52
		if suit == "s": return 53
	if suit == "m": return 10 + num
	if suit == "p": return 20 + num
	if suit == "s": return 30 + num
	if suit == "z": return 40 + num
	return -1

static func _import_majsoul_actions(data: Dictionary) -> Dictionary:
	var acts: Array = data.get("actions", [])
	if acts.is_empty():
		return {"ok": false, "error": "Majsoul actions array is empty"}
	var events: Array = []
	var used_slots: Dictionary = {}
	var pcount := 4
	for act in acts:
		if typeof(act) != TYPE_DICTIONARY:
			continue
		var nm := str(act.get("name", act.get("type", "")))
		var d: Dictionary = act.get("data", act) if typeof(act.get("data", act)) == TYPE_DICTIONARY else {}
		if nm == "RecordNewRound":
			used_slots.clear()
			var sc: Array = d.get("scores", [25000, 25000, 25000, 25000])
			pcount = sc.size() if sc.size() in [3, 4] else 4
			var hands: Array = []
			for s in range(pcount):
				var key := "tiles%d" % s
				var h: Array[int] = []
				for ts in d.get(key, []):
					var tid := _alloc_tid(_ms_tile_to_tenhou(str(ts)), used_slots)
					if tid >= 0: h.append(tid)
				hands.append(h)
			var doras: Array[int] = []
			for ds in d.get("doras", []):
				var dtid := _alloc_tid(_ms_tile_to_tenhou(str(ds)), used_slots)
				if dtid >= 0: doras.append(dtid)
			events.append({
				"event": "round_start", "player_count": pcount,
				"match_mode": "3p_east" if pcount == 3 else "4p_east",
				"aka_dora_enabled": true, "kuitan_allowed": true,
				"round_wind": int(d.get("chang", 0)), "round_index": int(d.get("ju", 0)),
				"dealer": int(d.get("ju", 0)), "honba": int(d.get("ben", 0)),
				"riichi_sticks": int(d.get("liqibang", 0)),
				"wall_remaining": int(d.get("left_tile_count", 70)),
				"dora_indicators": doras, "scores": sc.duplicate(), "hands": hands,
			})
		elif nm == "RecordDealTile":
			var tid := _alloc_tid(_ms_tile_to_tenhou(str(d.get("tile", ""))), used_slots)
			if tid >= 0:
				events.append({"event": "draw", "seat": int(d.get("seat", 0)), "tile": tid, "rinshan": false, "wall_remaining": int(d.get("left_tile_count", 60))})
		elif nm == "RecordDiscardTile":
			var tid := _alloc_tid(_ms_tile_to_tenhou(str(d.get("tile", ""))), used_slots)
			if tid >= 0:
				events.append({"event": "discard", "seat": int(d.get("seat", 0)), "tile": tid, "riichi": bool(d.get("is_liqi", false)), "tsumogiri": bool(d.get("moqie", false)), "scores": [25000, 25000, 25000, 25000], "riichi_sticks": 0})
	if events.is_empty():
		return {"ok": false, "error": "No valid Majsoul round events found"}
	return {"ok": true, "meta": {"match_mode": "3p_east" if pcount == 3 else "4p_east", "player_count": pcount, "local_seat": 0, "is_imported": true, "source": "majsoul"}, "events": events}
