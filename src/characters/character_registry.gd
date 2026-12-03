extends Node
## Extensible Character Registry.
## Automatically scans built-in `res://data/characters/` and external `user://characters/`
## for character manifests (`character.json`), so new characters can be added
## with zero code modifications.

signal registry_reloaded

const BUILTIN_DIR := "res://data/characters"
const USER_MOD_DIR := "user://characters"
const BUILTIN_SORT_ORDER := {
	"rin": 1,
	"yoi": 2,
	"roxy": 3,
	"mio": 4,
	"neco_arc": 5,
	"sakiko": 6,
	"mutsumi": 7,
}

var _characters: Dictionary = {}       # id -> CharacterProfile
var _ordered_ids: Array[String] = []

func _ready() -> void:
	reload_all()

func reload_all() -> void:
	_characters.clear()
	_ordered_ids.clear()
	_scan_directory(BUILTIN_DIR)
	_scan_directory(USER_MOD_DIR)
	_ordered_ids.sort_custom(func(a: String, b: String) -> bool:
		var pa: CharacterProfile = _characters.get(a, null)
		var pb: CharacterProfile = _characters.get(b, null)
		var oa: int = pa.sort_order if pa != null else 100
		var ob: int = pb.sort_order if pb != null else 100
		if oa != ob:
			return oa < ob
		return a < b
	)
	registry_reloaded.emit()

func _scan_directory(base_dir: String) -> void:
	var dir := DirAccess.open(base_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var folders: Array[String] = []
	var fname := dir.get_next()
	while fname != "":
		if dir.current_is_dir() and not fname.begins_with("."):
			folders.append(fname)
		fname = dir.get_next()
	dir.list_dir_end()
	folders.sort()

	for folder in folders:
		var manifest_path := "%s/%s/character.json" % [base_dir, folder]
		if FileAccess.file_exists(manifest_path):
			var profile := _load_character_manifest(manifest_path, "%s/%s" % [base_dir, folder])
			if profile != null:
				register_character(profile)

func register_character(profile: CharacterProfile) -> void:
	if profile == null or profile.id == "":
		return
	if not _characters.has(profile.id):
		_ordered_ids.append(profile.id)
	_characters[profile.id] = profile

func get_character(char_id: String) -> CharacterProfile:
	var base_id := split_spec(char_id)[0]
	return _characters.get(base_id, null)

static func split_spec(spec: String) -> Array[String]:
	if ":" in spec:
		var parts := spec.split(":", false, 1)
		if parts.size() >= 2:
			return [parts[0], parts[1]]
	return [spec, ""]

func resolve_character(spec: String, fallback_skin: String = "") -> CharacterProfile:
	var parts := split_spec(spec)
	var base_id: String = parts[0]
	var skin_id: String = parts[1] if parts[1] != "" else fallback_skin
	var prof := get_character(base_id)
	if prof == null:
		prof = get_default_character()
	if prof == null:
		return null
	return prof.resolve_skin(skin_id)

func get_default_character() -> CharacterProfile:
	if _ordered_ids.is_empty():
		return null
	return _characters[_ordered_ids[0]]

func get_all_characters() -> Array[CharacterProfile]:
	var out: Array[CharacterProfile] = []
	for cid in _ordered_ids:
		out.append(_characters[cid])
	return out

func get_character_ids() -> Array[String]:
	return _ordered_ids.duplicate()

func _load_visual_bundle(asset_map: Dictionary, folder_path: String) -> Dictionary:
	var bundle := {
		"portrait_half": null,
		"avatars": {},
		"half_blink_frames": [] as Array[Texture2D],
		"half_action_frames": [] as Array[Texture2D],
		"half_action_durs": [] as Array[float],
		"avatar_blink_half_tex": null,
		"avatar_blink_tex": null,
		"avatar_action_lead_in": null,
		"avatar_action_frames": [] as Array[Texture2D],
		"avatar_action_lead_out": null,
		"avatar_action_durs": [] as Array[float],
		"avatar_expr_alts": {},
	}
	var half_path := _resolve_asset_path(str(asset_map.get("portrait_half", "")), folder_path)
	bundle["portrait_half"] = _load_texture(half_path)
	var av_map = asset_map.get("avatars", {})
	if typeof(av_map) == TYPE_DICTIONARY:
		for expr in av_map.keys():
			var av_path := _resolve_asset_path(str(av_map[expr]), folder_path)
			var tex := _load_texture(av_path)
			if tex != null:
				bundle["avatars"][str(expr)] = tex

	var anim_map = asset_map.get("animations", {})
	if typeof(anim_map) == TYPE_DICTIONARY:
		for rel in anim_map.get("half_blink", []):
			var t := _load_texture(_resolve_asset_path(str(rel), folder_path))
			if t != null:
				bundle["half_blink_frames"].append(t)
		for rel in anim_map.get("half_action", []):
			var t := _load_texture(_resolve_asset_path(str(rel), folder_path))
			if t != null:
				bundle["half_action_frames"].append(t)
		for d in anim_map.get("half_action_durs", []):
			bundle["half_action_durs"].append(float(d))
		var ab_path := _resolve_asset_path(str(anim_map.get("avatar_blink", "")), folder_path)
		bundle["avatar_blink_tex"] = _load_texture(ab_path)
		var raw_av_act = anim_map.get("avatar_action", [])
		var explicit_av_seq: bool = (typeof(raw_av_act) == TYPE_ARRAY and raw_av_act.size() > 2)
		if ab_path != "":
			var av_dir := ab_path.get_base_dir()
			bundle["avatar_blink_half_tex"] = _load_texture("%s/avatar_blink_1.png" % av_dir)
			if not explicit_av_seq:
				bundle["avatar_action_lead_in"] = _load_texture("%s/avatar_act_0.png" % av_dir)
				bundle["avatar_action_lead_out"] = _load_texture("%s/avatar_act_3.png" % av_dir)
		for rel in raw_av_act:
			var t := _load_texture(_resolve_asset_path(str(rel), folder_path))
			if t != null:
				bundle["avatar_action_frames"].append(t)
		for d in anim_map.get("avatar_action_durs", []):
			bundle["avatar_action_durs"].append(float(d))
		var alt_map = anim_map.get("avatar_expr_alts", {})
		if typeof(alt_map) == TYPE_DICTIONARY:
			for k in alt_map.keys():
				var t := _load_texture(_resolve_asset_path(str(alt_map[k]), folder_path))
				if t != null:
					bundle["avatar_expr_alts"][str(k)] = t
	return bundle

func _apply_visual_bundle(p: CharacterProfile, b: Dictionary) -> void:
	p.portrait_half = b["portrait_half"]
	p.avatars = b["avatars"]
	p.half_blink_frames = b["half_blink_frames"]
	p.half_action_frames = b["half_action_frames"]
	p.half_action_durs = b["half_action_durs"]
	p.avatar_blink_half_tex = b["avatar_blink_half_tex"]
	p.avatar_blink_tex = b["avatar_blink_tex"]
	p.avatar_action_lead_in = b["avatar_action_lead_in"]
	p.avatar_action_frames = b["avatar_action_frames"]
	p.avatar_action_lead_out = b["avatar_action_lead_out"]
	p.avatar_action_durs = b["avatar_action_durs"]
	p.avatar_expr_alts = b["avatar_expr_alts"]

func _load_character_manifest(manifest_path: String, folder_path: String) -> CharacterProfile:
	var raw := FileAccess.get_file_as_string(manifest_path)
	var data = JSON.parse_string(raw)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Invalid character manifest JSON: " + manifest_path)
		return null

	var p := CharacterProfile.new()
	p.id = str(data.get("id", folder_path.get_file()))
	p.sort_order = int(data.get("sort_order", BUILTIN_SORT_ORDER.get(p.id, 100)))
	p.names = data.get("names", {})
	p.titles = data.get("titles", {})
	p.bios = data.get("bios", {})
	p.lines = data.get("lines", {})
	p.accent_color = Color(str(data.get("accent_color", "#ffb84d")))
	p.secondary_color = Color(str(data.get("secondary_color", "#38e8ff")))
	p.vfx_theme = str(data.get("vfx_theme", "amber_sparks"))

	var ai_data = data.get("ai_profile", {})
	if typeof(ai_data) == TYPE_DICTIONARY:
		for k in ai_data.keys():
			p.ai_profile[k] = float(ai_data[k])

	var assets = data.get("assets", {})
	if typeof(assets) == TYPE_DICTIONARY and not assets.is_empty():
		_apply_visual_bundle(p, _load_visual_bundle(assets, folder_path))

	var skin_list = data.get("skins", [])
	if typeof(skin_list) == TYPE_ARRAY:
		for sk_raw in skin_list:
			if typeof(sk_raw) != TYPE_DICTIONARY:
				continue
			var sk_assets = sk_raw.get("assets", {})
			var sk_bundle: Dictionary = _load_visual_bundle(sk_assets if typeof(sk_assets) == TYPE_DICTIONARY else {}, folder_path)
			var sk_entry := {
				"id": str(sk_raw.get("id", "default")),
				"names": sk_raw.get("names", {}),
				"titles": sk_raw.get("titles", {}),
				"bios": sk_raw.get("bios", {}),
				"accent_color": Color(str(sk_raw.get("accent_color", data.get("accent_color", "#ffb84d")))),
				"secondary_color": Color(str(sk_raw.get("secondary_color", data.get("secondary_color", "#38e8ff")))),
				"vfx_theme": str(sk_raw.get("vfx_theme", p.vfx_theme)),
				"portrait_half": sk_bundle["portrait_half"],
				"avatars": sk_bundle["avatars"],
				"half_blink_frames": sk_bundle["half_blink_frames"],
				"half_action_frames": sk_bundle["half_action_frames"],
				"half_action_durs": sk_bundle["half_action_durs"],
				"avatar_blink_half_tex": sk_bundle["avatar_blink_half_tex"],
				"avatar_blink_tex": sk_bundle["avatar_blink_tex"],
				"avatar_action_lead_in": sk_bundle["avatar_action_lead_in"],
				"avatar_action_frames": sk_bundle["avatar_action_frames"],
				"avatar_action_lead_out": sk_bundle["avatar_action_lead_out"],
				"avatar_action_durs": sk_bundle["avatar_action_durs"],
				"avatar_expr_alts": sk_bundle["avatar_expr_alts"],
			}
			p.skins.append(sk_entry)
		if not p.skins.is_empty() and p.portrait_half == null:
			var first_sk: Dictionary = p.skins[0]
			p.active_skin_id = str(first_sk.get("id", ""))
			p.accent_color = first_sk["accent_color"]
			p.secondary_color = first_sk["secondary_color"]
			p.vfx_theme = str(first_sk["vfx_theme"])
			_apply_visual_bundle(p, first_sk)

	var voice_map = data.get("voices", {})
	if typeof(voice_map) == TYPE_DICTIONARY:
		for ev_key in voice_map.keys():
			var v_path := _resolve_asset_path(str(voice_map[ev_key]), folder_path)
			var stream := _load_audio(v_path)
			if stream != null:
				p.voices[str(ev_key)] = stream

	return p

func _resolve_asset_path(rel_or_res: String, folder_path: String) -> String:
	if rel_or_res == "":
		return ""
	if rel_or_res.begins_with("res://") or rel_or_res.begins_with("user://") or rel_or_res.begins_with("/"):
		return rel_or_res
	return "%s/%s" % [folder_path, rel_or_res]

func _load_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null

func _load_audio(path: String) -> AudioStream:
	if path == "":
		return null
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is AudioStream:
			return res
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path) and abs_path.to_lower().ends_with(".ogg"):
		return AudioStreamOggVorbis.load_from_file(abs_path)
	return null
