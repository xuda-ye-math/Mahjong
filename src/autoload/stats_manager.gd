extends Node
## Persistent Player Match Stats, Yaku Collection Encyclopedia, and Match Replay Saver.

const STATS_PATH := "user://profile_stats.json"
const REPLAY_DIR := "user://replays"
const BOOKMARK_DIR := "user://bookmarks"
const ReplayExporterCls := preload("res://src/core/replay_exporter.gd")

const ALL_YAKU_KEYS: Array[String] = [
	"yaku_riichi", "yaku_double_riichi", "yaku_ippatsu", "yaku_tsumo",
	"yaku_tanyao", "yaku_pinfu", "yaku_iipeikou",
	"yaku_yakuhai_seat", "yaku_yakuhai_round",
	"yaku_yakuhai_haku", "yaku_yakuhai_hatsu", "yaku_yakuhai_chun",
	"yaku_haitei", "yaku_houtei", "yaku_rinshan", "yaku_chankan",
	"yaku_sanshoku_doujun", "yaku_ittsuu", "yaku_chanta", "yaku_chiitoitsu",
	"yaku_toitoi", "yaku_sanankou", "yaku_sanshoku_doukou", "yaku_sankantsu",
	"yaku_honroutou", "yaku_shousangen", "yaku_honitsu", "yaku_junchan",
	"yaku_ryanpeikou", "yaku_chinitsu",
	"yaku_kokushi", "yaku_kokushi_13", "yaku_suuankou", "yaku_suuankou_tanki",
	"yaku_daisangen", "yaku_shousuushii", "yaku_daisuushii", "yaku_tsuuiisou",
	"yaku_chinroutou", "yaku_ryuuiisou", "yaku_chuuren", "yaku_chuuren_9",
	"yaku_suukantsu", "yaku_tenhou", "yaku_chiihou",
]

var matches_played: int = 0
var first_place_count: int = 0
var hands_won: int = 0
var best_hand_points: int = 0
var yaku_counts: Dictionary = {}

func _ready() -> void:
	load_stats()

func load_stats() -> void:
	if not FileAccess.file_exists(STATS_PATH):
		return
	var raw := FileAccess.get_file_as_string(STATS_PATH)
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		return
	matches_played = int(data.get("matches_played", 0))
	first_place_count = int(data.get("first_place_count", 0))
	hands_won = int(data.get("hands_won", 0))
	best_hand_points = int(data.get("best_hand_points", 0))
	var yc = data.get("yaku_counts", {})
	if typeof(yc) == TYPE_DICTIONARY:
		yaku_counts = yc

func save_stats() -> void:
	var data := {
		"matches_played": matches_played,
		"first_place_count": first_place_count,
		"hands_won": hands_won,
		"best_hand_points": best_hand_points,
		"yaku_counts": yaku_counts,
	}
	var f := FileAccess.open(STATS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data, "  "))
		f.close()

func record_player_win(eval: Dictionary) -> void:
	hands_won += 1
	var pts := int(eval.get("total_win_points", 0))
	if pts > best_hand_points:
		best_hand_points = pts
	for y in eval.get("yaku", []):
		var k := str(y.get("key", ""))
		if k in ALL_YAKU_KEYS:
			yaku_counts[k] = int(yaku_counts.get(k, 0)) + 1
	save_stats()

func record_match_finish(player_rank_1_based: int, replay_log: Array, meta: Dictionary = {}) -> void:
	matches_played += 1
	if player_rank_1_based == 1:
		first_place_count += 1
	save_stats()
	_save_replay(replay_log, meta)

func get_unlocked_yaku_count() -> int:
	var cnt := 0
	for k in ALL_YAKU_KEYS:
		if int(yaku_counts.get(k, 0)) > 0:
			cnt += 1
	return cnt

const VALID_AI_DIFFS: Array[String] = ["easy", "normal", "hard", "master"]

func _normalize_ai_difficulty(raw: String) -> String:
	var d := raw.strip_edges().to_lower()
	return d if d in VALID_AI_DIFFS else ""

func _extract_final_scores(events: Array) -> Array[int]:
	for i in range(events.size() - 1, -1, -1):
		var ev = events[i]
		if typeof(ev) == TYPE_DICTIONARY and typeof(ev.get("scores", null)) == TYPE_ARRAY:
			var raw_sc: Array = ev["scores"]
			if not raw_sc.is_empty():
				var out: Array[int] = []
				for v in raw_sc:
					out.append(int(v))
				return out
	return []

func _compute_rank_for_seat(scores: Array, seat: int, pcount: int) -> int:
	var n := mini(pcount, scores.size())
	if n <= 0 or seat < 0 or seat >= n:
		return 0
	var order: Array[int] = []
	for s in range(n):
		order.append(s)
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := int(scores[a])
		var sb := int(scores[b])
		if sa != sb:
			return sa > sb
		return a < b
	)
	for idx in range(order.size()):
		if order[idx] == seat:
			return idx + 1
	return 0

func save_match_replay(match_id: int, meta: Dictionary, replay_log: Array) -> void:
	if replay_log.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REPLAY_DIR))
	var path := "%s/match_%d.json" % [REPLAY_DIR, match_id]
	var pcount := int(meta.get("player_count", 4))
	var local_seat := int(meta.get("local_seat", 0))
	var final_scores: Array[int] = []
	if typeof(meta.get("final_scores", null)) == TYPE_ARRAY and not (meta["final_scores"] as Array).is_empty():
		for v in meta["final_scores"]:
			final_scores.append(int(v))
	else:
		final_scores = _extract_final_scores(replay_log)
	var player_rank := int(meta.get("player_rank", 0))
	if player_rank <= 0 and not final_scores.is_empty():
		player_rank = _compute_rank_for_seat(final_scores, local_seat, pcount)
	var has_score := meta.has("player_score") or (local_seat >= 0 and local_seat < final_scores.size())
	var player_score := int(meta.get("player_score", final_scores[local_seat] if (local_seat >= 0 and local_seat < final_scores.size()) else 0))

	var payload := {
		"timestamp": match_id,
		"match_mode": str(meta.get("match_mode", "4p_east")),
		"player_count": pcount,
		"chars": meta.get("chars", []),
		"events": replay_log,
	}
	var ai_diff := _normalize_ai_difficulty(str(meta.get("ai_difficulty", "")))
	if ai_diff != "":
		payload["ai_difficulty"] = ai_diff
	if bool(meta.get("is_lan", false)):
		payload["is_lan"] = true
	if local_seat != 0:
		payload["local_seat"] = local_seat
	if not final_scores.is_empty():
		payload["final_scores"] = final_scores
	if player_rank > 0:
		payload["player_rank"] = player_rank
	if has_score:
		payload["player_score"] = player_score
	if meta.has("match_finished"):
		payload["match_finished"] = bool(meta["match_finished"])

	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()

func _save_replay(replay_log: Array, meta: Dictionary = {}) -> void:
	if replay_log.is_empty():
		return
	var ts := int(Time.get_unix_time_from_system())
	save_match_replay(ts, meta, replay_log)

func list_replays() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return out
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var fpath := "%s/%s" % [abs_dir, fname]
			var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
			if typeof(data) == TYPE_DICTIONARY and typeof(data.get("events", null)) == TYPE_ARRAY:
				var evs: Array = data["events"]
				var r_cnt := 0
				for ev in evs:
					if typeof(ev) == TYPE_DICTIONARY and str(ev.get("event", "")) == "round_start":
						r_cnt += 1
				if r_cnt > 0:
					var pcount := int(data.get("player_count", 4))
					var local_seat := int(data.get("local_seat", 0))
					var final_scores: Array[int] = []
					if typeof(data.get("final_scores", null)) == TYPE_ARRAY and not (data["final_scores"] as Array).is_empty():
						for v in data["final_scores"]:
							final_scores.append(int(v))
					else:
						final_scores = _extract_final_scores(evs)
					var has_result := false
					var player_rank := int(data.get("player_rank", 0))
					var player_score := 0
					if player_rank > 0 and data.has("player_score"):
						has_result = true
						player_score = int(data["player_score"])
					elif not final_scores.is_empty() and local_seat >= 0 and local_seat < final_scores.size():
						player_rank = _compute_rank_for_seat(final_scores, local_seat, pcount)
						player_score = int(final_scores[local_seat])
						has_result = (player_rank > 0)
					out.append({
						"path": fpath,
						"filename": fname,
						"timestamp": int(data.get("timestamp", 0)),
						"match_mode": str(data.get("match_mode", "4p_east")),
						"player_count": pcount,
						"chars": data.get("chars", []),
						"round_count": r_cnt,
						"event_count": evs.size(),
						"ai_difficulty": _normalize_ai_difficulty(str(data.get("ai_difficulty", ""))),
						"is_lan": bool(data.get("is_lan", false)),
						"has_result": has_result,
						"player_rank": player_rank,
						"player_score": player_score,
						"final_scores": final_scores,
						"match_finished": bool(data.get("match_finished", true)),
					})
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["timestamp"]) > int(b["timestamp"])
	)
	if out.size() > 30:
		out.resize(30)
	return out

func load_replay(fpath: String) -> Dictionary:
	if not FileAccess.file_exists(fpath):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	return data

func delete_replay(fpath: String) -> bool:
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR).simplify_path()
	var abs_path := ProjectSettings.globalize_path(fpath).simplify_path()
	if not abs_path.begins_with(abs_dir + "/") or not abs_path.ends_with(".json"):
		return false
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK

func delete_all_replays() -> int:
	var abs_dir := ProjectSettings.globalize_path(REPLAY_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return 0
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return 0
	var to_remove: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			to_remove.append("%s/%s" % [abs_dir, fname])
		fname = dir.get_next()
	dir.list_dir_end()
	var removed := 0
	for p in to_remove:
		if DirAccess.remove_absolute(p) == OK:
			removed += 1
	return removed

# ==================== BOOKMARKS / STUDY COLLECTION (错题集) ====================

var _bm_seq: int = 0

func _bookmark_path_for_id(bm_id: String) -> String:
	var safe_id := bm_id.strip_edges().replace("/", "_").replace("\\", "_").replace("..", "_")
	return "%s/bm_%s.json" % [ProjectSettings.globalize_path(BOOKMARK_DIR), safe_id]

func list_bookmarks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var abs_dir := ProjectSettings.globalize_path(BOOKMARK_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return out
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var fpath := "%s/%s" % [abs_dir, fname]
			var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
			if typeof(data) == TYPE_DICTIONARY and data.has("round_data"):
				var item: Dictionary = data
				item["path"] = fpath
				if str(item.get("id", "")) == "":
					item["id"] = fname.trim_prefix("bm_").trim_suffix(".json")
				out.append(item)
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca := int(a.get("created_at", 0))
		var cb := int(b.get("created_at", 0))
		if ca != cb:
			return ca > cb
		return str(a.get("id", "")) > str(b.get("id", ""))
	)
	return out

func find_bookmark_by_dedup_key(dedup_key: String) -> Dictionary:
	if dedup_key == "":
		return {}
	for bm in list_bookmarks():
		if str(bm.get("dedup_key", "")) == dedup_key:
			return bm
	return {}

func replay_bookmark_key(match_id: Variant, start: Dictionary, step: int) -> String:
	# Match historical keys made from JSON timestamps (floats, e.g. "123.0").
	var signature := str(float(match_id)) if match_id is int or match_id is float else str(match_id)
	return "replay:%s:%d:%d:%d:%d" % [signature, int(start.get("round_wind", 0)),
		int(start.get("round_index", 0)), int(start.get("honba", 0)), step]

# The table owns one ID per marked decision. Avoid reading the whole study
# collection during play. Replace the initial snapshot only after a successful write.
func save_live_bookmark(mark: Dictionary) -> Dictionary:
	var payload := mark.duplicate()
	if not payload.has("id"):
		_bm_seq += 1
		payload["created_at"] = int(Time.get_unix_time_from_system())
		payload["id"] = "%d_live_%d_%d" % [payload["created_at"], Time.get_ticks_usec(), _bm_seq]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BOOKMARK_DIR))
	var path := _bookmark_path_for_id(str(payload["id"]))
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return {}
	file.store_string(JSON.stringify(payload))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	if not ok or DirAccess.rename_absolute(temp, path) != OK:
		DirAccess.remove_absolute(temp)
		return {}
	return payload

func save_bookmark(bm: Dictionary) -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BOOKMARK_DIR))
	var payload: Dictionary = ReplayExporterCls.sanitize_json_value(bm.duplicate(true))
	var dkey := str(payload.get("dedup_key", ""))
	if dkey != "":
		var existing := find_bookmark_by_dedup_key(dkey)
		if not existing.is_empty():
			payload["id"] = str(existing["id"])
			if str(payload.get("note", "")) == "" and str(existing.get("note", "")) != "" and not bool(payload.get("_overwrite_note", false)):
				payload["note"] = str(existing["note"])
			if int(existing.get("created_at", 0)) > 0:
				payload["created_at"] = int(existing["created_at"])
	payload.erase("_overwrite_note")
	if str(payload.get("id", "")) == "":
		_bm_seq += 1
		payload["id"] = "%d_%d" % [int(Time.get_unix_time_from_system()), _bm_seq]
	if int(payload.get("created_at", 0)) <= 0:
		payload["created_at"] = int(Time.get_unix_time_from_system())
	var fpath := _bookmark_path_for_id(str(payload["id"]))
	payload.erase("path")
	var f := FileAccess.open(fpath, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(payload, "  "))
		f.close()
	payload["path"] = fpath
	return payload

func update_bookmark_note(bm_id: String, note_text: String) -> bool:
	var fpath := _bookmark_path_for_id(bm_id)
	if not FileAccess.file_exists(fpath):
		return false
	var data = JSON.parse_string(FileAccess.get_file_as_string(fpath))
	if typeof(data) != TYPE_DICTIONARY:
		return false
	var item: Dictionary = ReplayExporterCls.sanitize_json_value(data)
	item["note"] = note_text.strip_edges()
	var f := FileAccess.open(fpath, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(item, "  "))
	f.close()
	return true

func delete_bookmark(bm_id_or_path: String) -> bool:
	var abs_dir := ProjectSettings.globalize_path(BOOKMARK_DIR).simplify_path()
	var abs_path := ""
	if bm_id_or_path.ends_with(".json"):
		abs_path = ProjectSettings.globalize_path(bm_id_or_path).simplify_path()
	else:
		abs_path = _bookmark_path_for_id(bm_id_or_path).simplify_path()
	if not abs_path.begins_with(abs_dir + "/") or not abs_path.ends_with(".json"):
		return false
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK

func delete_all_bookmarks() -> int:
	var abs_dir := ProjectSettings.globalize_path(BOOKMARK_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return 0
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return 0
	var to_remove: Array[String] = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			to_remove.append("%s/%s" % [abs_dir, fname])
		fname = dir.get_next()
	dir.list_dir_end()
	var removed := 0
	for p in to_remove:
		if DirAccess.remove_absolute(p) == OK:
			removed += 1
	return removed
