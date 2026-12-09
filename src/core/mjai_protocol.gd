class_name MjaiProtocol
extends RefCounted
## Clean-room MJAI JSON protocol encoder/decoder and legality validator.
## Translates MatchEngine state & replay events into standard MJAI events
## (start_game, start_kyoku, tsumo, dahai, chi, pon, daiminkan, kakan, ankan,
##  dora, reach, reach_accepted, hora, ryukyoku, end_kyoku, end_game)
## with strict per-seat information hiding, and validates bot responses
## against MatchEngine legal actions before returning engine-native dicts.

const HONOR_MJAI := ["E", "S", "W", "N", "P", "F", "C"]
const HONOR_FROM_MJAI := {"E": 27, "S": 28, "W": 29, "N": 30, "P": 31, "F": 32, "C": 33}

static func tile_id_to_mjai(tile_id: int, aka_enabled: bool = true) -> String:
	if tile_id < 0 or tile_id >= 136:
		return "?"
	if aka_enabled:
		if tile_id == MahjongTile.RED_5M_ID:
			return "5mr"
		if tile_id == MahjongTile.RED_5P_ID:
			return "5pr"
		if tile_id == MahjongTile.RED_5S_ID:
			return "5sr"
	var t := tile_id >> 2
	if t < 9:
		return "%dm" % (t + 1)
	if t < 18:
		return "%dp" % (t - 8)
	if t < 27:
		return "%ds" % (t - 17)
	return HONOR_MJAI[t - 27]

static func mjai_is_red_five(code: String) -> bool:
	return code in ["5mr", "5pr", "5sr", "0m", "0p", "0s"]

static func mjai_to_tile_type(code: String) -> int:
	if code == "" or code == "?":
		return -1
	if HONOR_FROM_MJAI.has(code):
		return int(HONOR_FROM_MJAI[code])
	var norm := code
	if norm.ends_with("r"):
		norm = norm.substr(0, norm.length() - 1)
	if norm.length() != 2:
		return -1
	var d_str := norm.substr(0, 1)
	var s_str := norm.substr(1, 1)
	if not (d_str >= "0" and d_str <= "9"):
		return -1
	var num := int(d_str)
	if num == 0:
		num = 5
	if num < 1 or num > 9:
		return -1
	match s_str:
		"m": return num - 1
		"p": return 9 + (num - 1)
		"s": return 18 + (num - 1)
		_: return -1

static func resolve_tile_id_in_hand(
	code: String, hand: Array[int], aka_enabled: bool = true, exclude: Array[int] = []
) -> int:
	var t := mjai_to_tile_type(code)
	if t < 0:
		return -1
	var want_red := aka_enabled and mjai_is_red_five(code)
	var is_five_type := (t == 4 or t == 13 or t == 22)
	for tid in hand:
		if tid in exclude:
			continue
		if (tid >> 2) != t:
			continue
		if aka_enabled and is_five_type:
			var is_red := MahjongTile.is_red_five(tid)
			if want_red != is_red:
				continue
		return tid
	return -1

static func create_session_state() -> Dictionary:
	return {
		"last_log_idx": 0,
		"game_started": false,
		"game_ended": false,
		"pending_reach_actor": -1,
		"dora_emitted": 1,
		"chankan_kakan_emitted": false,
	}

static func _flush_pending_reach(events: Array[Dictionary], state: Dictionary) -> void:
	var ra: int = int(state.get("pending_reach_actor", -1))
	if ra >= 0:
		events.append({"type": "reach_accepted", "actor": ra})
		state["pending_reach_actor"] = -1

static func collect_new_events(engine: MatchEngine, seat: int, state: Dictionary) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var aka := engine.rules.aka_dora_enabled
	var pcount := engine.player_count

	if not bool(state.get("game_started", false)):
		events.append({"type": "start_game", "id": seat})
		state["game_started"] = true

	var last_idx: int = int(state.get("last_log_idx", 0))
	if last_idx > engine.replay_log.size():
		# Engine was reset or rewound; re-sync from scratch.
		last_idx = 0
		state["pending_reach_actor"] = -1
		state["dora_emitted"] = 1
		state["chankan_kakan_emitted"] = false

	while last_idx < engine.replay_log.size():
		var ev: Dictionary = engine.replay_log[last_idx]
		last_idx += 1
		var etype: String = str(ev.get("event", ""))
		match etype:
			"round_start":
				state["pending_reach_actor"] = -1
				state["chankan_kakan_emitted"] = false
				var dora_inds: Array = ev.get("dora_indicators", [])
				state["dora_emitted"] = dora_inds.size()
				var dora_marker := tile_id_to_mjai(int(dora_inds[0]), aka) if not dora_inds.is_empty() else "?"
				var rw: int = int(ev.get("round_wind", 0))
				var ri: int = int(ev.get("round_index", 0))
				var raw_hands: Array = ev.get("hands", [])
				var tehais: Array = []
				for s in range(pcount):
					var sh_arr: Array = []
					var h_list: Array = raw_hands[s] if s < raw_hands.size() else []
					for tid in h_list:
						sh_arr.append(tile_id_to_mjai(int(tid), aka) if s == seat else "?")
					tehais.append(sh_arr)
				var raw_scores: Array = ev.get("scores", [])
				var scores_copy: Array = []
				for sc in raw_scores:
					scores_copy.append(int(sc))
				events.append({
					"type": "start_kyoku",
					"bakaze": HONOR_MJAI[rw % 4],
					"dora_marker": dora_marker,
					"kyoku": ri + 1,
					"honba": int(ev.get("honba", 0)),
					"kyotaku": int(ev.get("riichi_sticks", 0)),
					"oya": int(ev.get("dealer", 0)),
					"scores": scores_copy,
					"tehais": tehais,
				})
			"draw":
				_flush_pending_reach(events, state)
				state["chankan_kakan_emitted"] = false
				var s: int = int(ev.get("seat", 0))
				var tid: int = int(ev.get("tile", -1))
				events.append({
					"type": "tsumo",
					"actor": s,
					"pai": tile_id_to_mjai(tid, aka) if s == seat else "?",
				})
			"discard":
				var s: int = int(ev.get("seat", 0))
				var tid: int = int(ev.get("tile", -1))
				var is_r: bool = bool(ev.get("riichi", false))
				var is_tsumogiri: bool = bool(ev.get("tsumogiri", false))
				if is_r:
					events.append({"type": "reach", "actor": s})
					state["pending_reach_actor"] = s
				events.append({
					"type": "dahai",
					"actor": s,
					"pai": tile_id_to_mjai(tid, aka),
					"tsumogiri": is_tsumogiri,
				})
			"chi", "pon", "daiminkan":
				_flush_pending_reach(events, state)
				var s: int = int(ev.get("seat", 0))
				var from_s: int = int(ev.get("from", 0))
				var called_tid: int = int(ev.get("called_tile", -1))
				var all_tiles: Array = ev.get("tiles", [])
				var consumed: Array = []
				var skipped_called := false
				for t_raw in all_tiles:
					var ti := int(t_raw)
					if ti == called_tid and not skipped_called:
						skipped_called = true
						continue
					consumed.append(tile_id_to_mjai(ti, aka))
				events.append({
					"type": etype,
					"actor": s,
					"target": from_s,
					"pai": tile_id_to_mjai(called_tid, aka),
					"consumed": consumed,
				})
			"kan":
				var s: int = int(ev.get("seat", 0))
				var kind: String = str(ev.get("kan_kind", ""))
				var ktiles: Array = ev.get("tiles", [])
				if kind == "ankan":
					var cons_a: Array = []
					for t_raw in ktiles:
						cons_a.append(tile_id_to_mjai(int(t_raw), aka))
					events.append({
						"type": "ankan",
						"actor": s,
						"consumed": cons_a,
					})
				elif kind == "shouminkan":
					if not bool(state.get("chankan_kakan_emitted", false)) and ktiles.size() == 4:
						var added_tid := int(ktiles[3])
						var cons_k: Array = []
						for idx_k in range(3):
							cons_k.append(tile_id_to_mjai(int(ktiles[idx_k]), aka))
						events.append({
							"type": "kakan",
							"actor": s,
							"pai": tile_id_to_mjai(added_tid, aka),
							"consumed": cons_k,
						})
					state["chankan_kakan_emitted"] = false
				var dora_list: Array = ev.get("dora_indicators", [])
				var prev_dora: int = int(state.get("dora_emitted", 1))
				while prev_dora < dora_list.size():
					events.append({
						"type": "dora",
						"dora_marker": tile_id_to_mjai(int(dora_list[prev_dora]), aka),
					})
					prev_dora += 1
				state["dora_emitted"] = prev_dora
			"tsumo":
				var s: int = int(ev.get("seat", 0))
				var res: Dictionary = ev.get("result", {})
				var raw_deltas: Array = ev.get("deltas", [])
				var deltas: Array = []
				for d in raw_deltas:
					deltas.append(int(d))
				var ura: Array = []
				for u in res.get("ura_dora_indicators", []):
					ura.append(tile_id_to_mjai(int(u), aka))
				events.append({
					"type": "hora",
					"actor": s,
					"target": s,
					"deltas": deltas,
					"ura_markers": ura,
				})
				events.append({"type": "end_kyoku"})
			"ron":
				state["pending_reach_actor"] = -1
				state["chankan_kakan_emitted"] = false
				var winners: Array = ev.get("winners", [])
				var loser: int = int(ev.get("loser", 0))
				var res: Dictionary = ev.get("result", {})
				var raw_deltas: Array = ev.get("deltas", [])
				var deltas: Array = []
				for d in raw_deltas:
					deltas.append(int(d))
				var ura: Array = []
				for u in res.get("ura_dora_indicators", []):
					ura.append(tile_id_to_mjai(int(u), aka))
				for idx_w in range(winners.size()):
					events.append({
						"type": "hora",
						"actor": int(winners[idx_w]),
						"target": loser,
						"deltas": deltas if idx_w == 0 else [],
						"ura_markers": ura if idx_w == 0 else [],
					})
				events.append({"type": "end_kyoku"})
			"round_draw", "abort":
				_flush_pending_reach(events, state)
				state["chankan_kakan_emitted"] = false
				var raw_deltas: Array = ev.get("deltas", [])
				var deltas: Array = []
				for d in raw_deltas:
					deltas.append(int(d))
				events.append({
					"type": "ryukyoku",
					"deltas": deltas,
				})
				events.append({"type": "end_kyoku"})

	state["last_log_idx"] = last_idx

	# Synthesize live kakan event during a Chankan claim window before kan log is written.
	if (
		engine.phase == MatchEngine.Phase.WAIT_CLAIMS
		and engine.chankan_mode
		and (not engine.chankan_is_kita)
		and (not bool(state.get("chankan_kakan_emitted", false)))
		and engine.chankan_seat >= 0
		and engine.chankan_tile_id >= 0
	):
		var cseat := engine.chankan_seat
		var ctid := engine.chankan_tile_id
		var cons_live: Array = []
		for m in engine.melds[cseat]:
			if str(m.get("type", "")) == "shouminkan" and (ctid in m.get("tiles", [])):
				for mtid in m["tiles"]:
					if int(mtid) != ctid:
						cons_live.append(tile_id_to_mjai(int(mtid), aka))
				break
		if cons_live.size() == 3:
			events.append({
				"type": "kakan",
				"actor": cseat,
				"pai": tile_id_to_mjai(ctid, aka),
				"consumed": cons_live,
			})
			state["chankan_kakan_emitted"] = true

	if engine.phase == MatchEngine.Phase.MATCH_OVER and not bool(state.get("game_ended", false)):
		events.append({"type": "end_game"})
		state["game_ended"] = true

	return events

static func parse_self_action(
	engine: MatchEngine, seat: int, mjai_act: Dictionary, pending_riichi: bool = false
) -> Dictionary:
	if mjai_act.is_empty():
		return {}
	if engine.phase != MatchEngine.Phase.WAIT_SELF_ACTION or engine.turn_seat != seat:
		return {}
	if mjai_act.has("actor") and int(mjai_act["actor"]) != seat:
		return {}

	var mtype := str(mjai_act.get("type", ""))
	var acts := engine.get_self_actions(seat)
	var aka := engine.rules.aka_dora_enabled
	var hand: Array[int] = engine.hands[seat]

	match mtype:
		"hora":
			if bool(acts.get("can_tsumo", false)):
				return {"action": "tsumo"}
			return {}
		"ryukyoku":
			if bool(acts.get("can_kyuushu", false)):
				return {"action": "kyuushu"}
			return {}
		"reach":
			if pending_riichi:
				return {}
			if bool(acts.get("can_riichi", false)):
				return {"action": "_mjai_reach_step"}
			return {}
		"dahai":
			var pai := str(mjai_act.get("pai", ""))
			var legals := engine.get_legal_discards(seat)
			var candidates: Array[int] = acts["riichi_discards"] if pending_riichi else legals
			if pending_riichi and not bool(acts.get("can_riichi", false)):
				return {}
			var want_tsumogiri := bool(mjai_act.get("tsumogiri", false))
			if want_tsumogiri and engine.drawn_tile_id >= 0 and (engine.drawn_tile_id in candidates):
				var drawn_code := tile_id_to_mjai(engine.drawn_tile_id, aka)
				if drawn_code == pai or pai == "":
					return {"action": "discard", "tile_id": engine.drawn_tile_id, "riichi": pending_riichi}
			var tid := resolve_tile_id_in_hand(pai, candidates, aka)
			if tid == -1 and aka:
				# Graceful match if bot omitted 'r' suffix when only one 5 exists or vice versa
				var want_t := mjai_to_tile_type(pai)
				for c_tid in candidates:
					if (c_tid >> 2) == want_t:
						tid = c_tid
						break
			if tid != -1:
				return {"action": "discard", "tile_id": tid, "riichi": pending_riichi}
			return {}
		"ankan":
			if pending_riichi:
				return {}
			var cons: Array = mjai_act.get("consumed", [])
			var ktype := -1
			if not cons.is_empty():
				ktype = mjai_to_tile_type(str(cons[0]))
			elif mjai_act.has("pai"):
				ktype = mjai_to_tile_type(str(mjai_act["pai"]))
			if ktype >= 0 and (ktype in acts.get("ankan_types", [])):
				return {"action": "ankan", "tile_type": ktype}
			return {}
		"kakan":
			if pending_riichi:
				return {}
			var kp := str(mjai_act.get("pai", ""))
			var sm_tiles: Array[int] = acts.get("shouminkan_tiles", [])
			var ktid := resolve_tile_id_in_hand(kp, sm_tiles, aka)
			if ktid == -1:
				var kt := mjai_to_tile_type(kp)
				for stid in sm_tiles:
					if (stid >> 2) == kt:
						ktid = stid
						break
			if ktid != -1:
				return {"action": "shouminkan", "tile_id": ktid}
			return {}
		_:
			return {}

static func parse_claim_action(engine: MatchEngine, seat: int, mjai_act: Dictionary) -> Dictionary:
	if mjai_act.is_empty():
		return {}
	if engine.phase != MatchEngine.Phase.WAIT_CLAIMS or not (seat in engine.pending_claim_seats):
		return {}
	if mjai_act.has("actor") and int(mjai_act["actor"]) != seat:
		return {}

	var mtype := str(mjai_act.get("type", ""))
	var opts := engine.get_claim_options(seat)
	var aka := engine.rules.aka_dora_enabled

	match mtype:
		"none":
			return {"type": "skip"}
		"hora":
			if bool(opts.get("can_ron", false)):
				return {"type": "ron"}
			return {}
		"daiminkan":
			if bool(opts.get("can_daiminkan", false)):
				return {"type": "daiminkan"}
			return {}
		"pon":
			if not bool(opts.get("can_pon", false)):
				return {}
			var cons: Array = mjai_act.get("consumed", [])
			var combos: Array = opts.get("pon_combos", [])
			if cons.size() == 2:
				var want_reds := (1 if mjai_is_red_five(str(cons[0])) else 0) + (1 if mjai_is_red_five(str(cons[1])) else 0)
				for pc in combos:
					var has_reds := 0
					for pid in pc:
						if aka and MahjongTile.is_red_five(int(pid)):
							has_reds += 1
					if has_reds == want_reds:
						return {"type": "pon", "tiles": pc}
			return {"type": "pon", "tiles": opts["pon_tiles"]}
		"chi":
			if not bool(opts.get("chi_combos", []).is_empty()):
				var cons_c: Array = mjai_act.get("consumed", [])
				var chi_combos: Array = opts["chi_combos"]
				if cons_c.size() == 2:
					var want_codes := [str(cons_c[0]), str(cons_c[1])]
					want_codes.sort()
					for cc in chi_combos:
						var have_codes := [tile_id_to_mjai(int(cc[0]), aka), tile_id_to_mjai(int(cc[1]), aka)]
						have_codes.sort()
						if have_codes == want_codes:
							return {"type": "chi", "tiles": cc}
					# Fallback: match tile types ignoring red-five flag if combo types match
					var want_types := [mjai_to_tile_type(str(cons_c[0])), mjai_to_tile_type(str(cons_c[1]))]
					want_types.sort()
					for cc in chi_combos:
						var have_types := [int(cc[0]) >> 2, int(cc[1]) >> 2]
						have_types.sort()
						if have_types == want_types:
							return {"type": "chi", "tiles": cc}
			return {}
		_:
			return {}
