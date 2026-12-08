extends Node
## Shared match configuration passed from Title Screen / LAN Lobby to Table Scene.

var player_character_id: String = "roxy"
var player_character_skin: String = ""
var opponent_character_ids: Array[String] = ["sylphy", "eris", "sakiko"]
var ai_difficulty: String = "normal"   # "easy", "normal", "hard", "master"
var match_mode: String = "4p_east"     # "4p_east", "4p_south", "3p_east", "3p_south", "4p_single", "3p_single"
var aka_dora_enabled: bool = true
var kuitan_allowed: bool = true

# LAN multiplayer, Training & Neon Brawl session metadata
var is_training_mode: bool = false
var brawl_mode: String = ""            # "", "dual_2v2", "duel_1v1"
var brawl_ally_char_id: String = ""
var brawl_foe_char_id: String = ""
var is_lan_match: bool = false
var is_lan_host: bool = false
var local_seat: int = 0
var lan_seat_char_ids: Array[String] = []
var lan_seat_names: Array[String] = []
var lan_seat_is_human: Array[bool] = []
var pending_training_snapshot: Dictionary = {}
var pending_training_chars: Array = []
var pending_training_local_seat: int = 0

func sync_from_settings_for_solo() -> void:
	is_training_mode = false
	brawl_mode = ""
	brawl_ally_char_id = ""
	brawl_foe_char_id = ""
	is_lan_match = false
	is_lan_host = false
	local_seat = 0
	if CharacterRegistry != null and CharacterRegistry.get_character(Settings.player_character_id) == null:
		var def_p := CharacterRegistry.get_default_character()
		if def_p != null:
			Settings.player_character_id = def_p.id
	player_character_id = Settings.player_character_id
	player_character_skin = Settings.get_character_skin(player_character_id)
	ai_difficulty = Settings.ai_difficulty
	match_mode = Settings.normalize_match_mode(Settings.match_mode)
	aka_dora_enabled = Settings.aka_dora_enabled
	kuitan_allowed = Settings.kuitan_allowed
	lan_seat_char_ids.clear()
	lan_seat_names.clear()
	lan_seat_is_human.clear()
	clear_pending_training_bookmark()

func clear_pending_training_bookmark() -> void:
	pending_training_snapshot = {}
	pending_training_chars = []
	pending_training_local_seat = 0

func setup_training_from_bookmark(bm: Dictionary, snapshot: Dictionary) -> void:
	sync_from_settings_for_training()
	match_mode = Settings.normalize_match_mode(str(bm.get("match_mode", "4p_east")))
	pending_training_snapshot = snapshot.duplicate(true)
	pending_training_chars = (bm.get("chars", []) as Array).duplicate(true)
	pending_training_local_seat = clampi(int(bm.get("local_seat", 0)), 0, maxi(0, int(bm.get("player_count", 4)) - 1))

func sync_from_settings_for_training() -> void:
	sync_from_settings_for_solo()
	is_training_mode = true

func sync_from_settings_for_brawl(mode_key: String, ally_cid: String = "", foe_cid: String = "") -> void:
	sync_from_settings_for_solo()
	brawl_mode = mode_key
	brawl_ally_char_id = ally_cid
	brawl_foe_char_id = foe_cid
	match_mode = "brawl_dual_2v2" if mode_key == "dual_2v2" else "brawl_duel_1v1"

func build_rules_config() -> RulesConfig:
	var cfg := RulesConfig.from_mode(match_mode)
	cfg.aka_dora_enabled = aka_dora_enabled
	cfg.kuitan_allowed = kuitan_allowed
	return cfg

func get_player_count() -> int:
	if brawl_mode == "duel_1v1":
		return 2
	if brawl_mode == "dual_2v2":
		return 4
	return 3 if match_mode.begins_with("3p_") else 4

func build_seat_characters() -> Array[CharacterProfile]:
	var count := get_player_count()
	var profiles: Array[CharacterProfile] = []
	if is_lan_match and lan_seat_char_ids.size() >= count:
		for i in range(count):
			var p := CharacterRegistry.resolve_character(lan_seat_char_ids[i])
			if p == null:
				p = CharacterRegistry.get_default_character()
			profiles.append(p)
		return profiles

	var player_prof := CharacterRegistry.resolve_character(player_character_id, player_character_skin)
	if player_prof == null:
		player_prof = CharacterRegistry.get_default_character()
	profiles.append(player_prof)

	var pool: Array[CharacterProfile] = []
	for p in CharacterRegistry.get_all_characters():
		if p.id != player_prof.id:
			var ai_skin := Settings.get_character_skin(p.id)
			pool.append(p.resolve_skin(ai_skin))
	if pool.size() > 1:
		pool.shuffle()

	if brawl_mode == "duel_1v1":
		var foe_p: CharacterProfile = null
		if brawl_foe_char_id != "":
			foe_p = CharacterRegistry.resolve_character(brawl_foe_char_id, Settings.get_character_skin(brawl_foe_char_id))
		if foe_p == null:
			foe_p = pool[0] if not pool.is_empty() else player_prof
		profiles.append(foe_p)
		return profiles

	if brawl_mode == "dual_2v2":
		var ally_p: CharacterProfile = null
		if brawl_ally_char_id != "":
			ally_p = CharacterRegistry.resolve_character(brawl_ally_char_id, Settings.get_character_skin(brawl_ally_char_id))
		if ally_p == null:
			ally_p = pool[0] if not pool.is_empty() else player_prof
		var foes: Array[CharacterProfile] = []
		for cp in pool:
			if cp.id != ally_p.id:
				foes.append(cp)
		var f1 := foes[0] if foes.size() > 0 else (pool[0] if not pool.is_empty() else player_prof)
		var f2 := foes[1] if foes.size() > 1 else f1
		return [player_prof, f1, ally_p, f2]

	var idx := 0
	while profiles.size() < count:
		if pool.is_empty():
			profiles.append(player_prof)
		else:
			profiles.append(pool[idx % pool.size()])
			idx += 1
	return profiles
