extends RefCounted

static func hero(res: Dictionary) -> Dictionary:
	if res.get("type","") not in ["ron","tsumo"]: return {}
	var winners: Array = res.get("winners",[])
	for entry in winners:
		if entry.eval.get("limit_key","") in ["limit_yakuman","limit_double_yakuman"]:
			return entry
	return winners.front() if not winners.is_empty() else {}

static func make_data(game: MatchEngine, profiles: Array) -> Dictionary:
	var res := game.last_round_result
	var w := hero(res)
	if w.is_empty(): return {}
	var seat := int(w.seat)
	var prof: CharacterProfile = profiles[seat]
	var ev: Dictionary = w.eval
	var limit := str(ev.get("limit_key",""))
	var tier := "normal" if limit.is_empty() else "big"
	if limit in ["limit_yakuman","limit_double_yakuman"]: tier = "yakuman"
	var skin := prof.id
	if prof.active_skin_id != "": skin += "/" + prof.active_skin_id
	var roles := []
	var names := PackedStringArray()
	for y in ev.yaku:
		var text := I18n.t(y.key)
		if y.is_yakuman: names.append(text)
		roles.append([text, I18n.t("limit_yakuman") if y.is_yakuman else str(y.han)+" 番"])
	var rank := I18n.t(limit) if limit != "" else ""
	if tier != "yakuman": rank += "  "+I18n.t("han_fu_fmt",{"han":ev.han,"fu":ev.fu})
	var info := []
	var aka := game.rules.aka_dora_enabled
	var cards: Array[int] = []
	cards.assign(w.hand)
	cards.erase(int(w.win_tile))
	MahjongTile.sort_ids(cards)
	for m in w.get("melds",[]):
		for tid in m.tiles: cards.append(int(tid))
	cards.append(int(w.win_tile))
	var tiles := PackedStringArray()
	for id in cards: tiles.append(MahjongTile.code_of(id,aka))
	var indicators := {"dora_indicators":[], "ura_dora_indicators":[]}
	for k in ["dora_indicators","ura_dora_indicators"]:
		if k == "ura_dora_indicators" and not w.get("is_riichi",false): continue
		var codes := PackedStringArray()
		for tid in res.get(k,[]):
			if int(tid) >= 0 and int(tid) < 136 and codes.size() < 5:
				codes.append(MahjongTile.code_of(int(tid),aka))
		indicators[k].assign(codes)
		if not codes.is_empty(): info.append(("宝牌指示　" if k=="dora_indicators" else "里宝牌指示　")+"  ".join(codes))
	for winner in res.winners:
		if int(winner.seat) != seat:
			info.append(profiles[int(winner.seat)].get_display_name()+"  "+I18n.t("res_ron")+"  "+str(winner.eval.total_win_points))
			for y in winner.eval.yaku: info.append("   "+I18n.t(y.key)+"   "+str(y.han)+" 番")
	for i in game.player_count:
		info.append("%s     %d    (%+d)" % [profiles[i].get_display_name(),game.scores[i],int(res.deltas[i])])
	var r := I18n.t("round_fmt",{"wind":I18n.t("wind_%d"%game.round_wind),"num":game.round_index+1})
	return {"front":indicators.dora_indicators,"under":indicators.ura_dora_indicators,"riichi":bool(w.get("is_riichi",false)),"tier":tier,"skin":skin,"fallback":prof.portrait_half,"name":prof.get_display_name(),"kind":res.type,"seat":seat,
		"method":I18n.t("res_tsumo" if res.type=="tsumo" else "res_ron"),"round":r,
		"score":int(res.deltas[seat]),"rank":rank.strip_edges(),"yaku":roles,"tiles":tiles,"details":info,"special_name":" · ".join(names)}
