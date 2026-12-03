class_name CharacterProfile
extends Resource
## Data-driven character definition supporting 4-language localization,
## expression avatars, Cut-in portraits, VFX theming, and AI playstyle weights.
##
## New characters can be added by dropping a folder into:
##   res://data/characters/<id>/character.json
## or user mod folder:
##   user://characters/<id>/character.json

@export var id: String = ""
@export var names: Dictionary = {}        # {"zh_CN": ..., "en": ..., "ja": ..., "zh_TW": ...}
@export var titles: Dictionary = {}       # Localized subtitle / parlor role
@export var bios: Dictionary = {}         # Localized character description
@export var lines: Dictionary = {}        # {"riichi": {lang: text}, "ron": ..., "tsumo": ..., "pon": ..., "chi": ..., "kan": ..., "deal_in": ...}

@export var accent_color: Color = Color("#ffb84d")
@export var secondary_color: Color = Color("#38e8ff")
@export var vfx_theme: String = "amber_sparks"
var sort_order: int = 100
var active_skin_id: String = ""
var skins: Array[Dictionary] = [] # Optional skin descriptors [{id, names, accent_color, secondary_color, vfx_theme, portrait_half, avatars, ...}]

## Loaded Texture2D resources
var portrait_half: Texture2D = null
var avatars: Dictionary = {} # "neutral", "confident", "sweat" (extensible: "win", "shock")

## Optional multi-frame pixel animation textures (blinking + signature actions)
var half_blink_frames: Array[Texture2D] = []
var half_action_frames: Array[Texture2D] = []
var half_action_durs: Array[float] = []
var avatar_blink_half_tex: Texture2D = null
var avatar_blink_tex: Texture2D = null
var avatar_action_lead_in: Texture2D = null
var avatar_action_frames: Array[Texture2D] = []
var avatar_action_lead_out: Texture2D = null
var avatar_action_durs: Array[float] = []
var avatar_expr_alts: Dictionary = {} # "confident" -> Texture2D, "sweat" -> Texture2D

## Loaded per-character AudioStream voice clips ("riichi", "pon", "chi", "kan", "ron", "tsumo", "deal_in")
var voices: Dictionary = {}

## AI personality weights (0.0 .. 1.0)
## Modulates Normal & Hard AI without breaking core tactical soundness.
var ai_profile: Dictionary = {
	"call_tendency": 0.45,
	"defense_bias": 0.50,
	"flush_weight": 0.30,
	"dama_bias": 0.20,
	"riichi_aggression": 0.60,
}

func get_display_name() -> String:
	return I18n.pick_localized(names, id.capitalize())

func get_title() -> String:
	return I18n.pick_localized(titles, "")

func get_bio() -> String:
	return I18n.pick_localized(bios, "")

func get_line(event_key: String) -> String:
	if not lines.has(event_key):
		return ""
	var entry = lines[event_key]
	if typeof(entry) == TYPE_DICTIONARY:
		return I18n.pick_localized(entry, "")
	return str(entry)

func get_avatar(expression: String = "neutral") -> Texture2D:
	if avatars.has(expression) and avatars[expression] != null:
		return avatars[expression]
	if avatars.has("neutral") and avatars["neutral"] != null:
		return avatars["neutral"]
	return portrait_half

func get_voice(event_key: String) -> AudioStream:
	if voices.has(event_key) and voices[event_key] != null:
		return voices[event_key]
	return null

func has_skins() -> bool:
	return skins.size() > 1

func get_default_skin_id() -> String:
	if skins.is_empty():
		return ""
	return str(skins[0].get("id", ""))

func get_skin_ids() -> Array[String]:
	var out: Array[String] = []
	for sk in skins:
		out.append(str(sk.get("id", "")))
	return out

func get_skin_display_name(skin_id: String = "") -> String:
	var target := skin_id if skin_id != "" else active_skin_id
	for sk in skins:
		if str(sk.get("id", "")) == target:
			var nd = sk.get("names", {})
			if typeof(nd) == TYPE_DICTIONARY:
				return I18n.pick_localized(nd, target)
			return target
	return ""

func get_full_spec() -> String:
	if active_skin_id != "" and active_skin_id != get_default_skin_id():
		return "%s:%s" % [id, active_skin_id]
	return id

func resolve_skin(skin_id: String = "") -> CharacterProfile:
	if skins.is_empty():
		return self
	var target := skin_id if skin_id != "" else get_default_skin_id()
	var chosen: Dictionary = skins[0]
	for sk in skins:
		if str(sk.get("id", "")) == target:
			chosen = sk
			break
	if str(chosen.get("id", "")) == active_skin_id and active_skin_id != "":
		return self

	var copy := CharacterProfile.new()
	copy.id = id
	copy.names = names
	var sk_titles = chosen.get("titles", {})
	copy.titles = sk_titles if (typeof(sk_titles) == TYPE_DICTIONARY and not sk_titles.is_empty()) else titles
	var sk_bios = chosen.get("bios", {})
	copy.bios = sk_bios if (typeof(sk_bios) == TYPE_DICTIONARY and not sk_bios.is_empty()) else bios
	copy.lines = lines
	copy.voices = voices
	copy.ai_profile = ai_profile
	copy.sort_order = sort_order
	copy.skins = skins
	copy.active_skin_id = str(chosen.get("id", ""))
	copy.accent_color = chosen.get("accent_color", accent_color)
	copy.secondary_color = chosen.get("secondary_color", secondary_color)
	copy.vfx_theme = str(chosen.get("vfx_theme", vfx_theme))
	copy.portrait_half = chosen.get("portrait_half", portrait_half)
	copy.avatars = chosen.get("avatars", avatars)
	copy.half_blink_frames = chosen.get("half_blink_frames", half_blink_frames)
	copy.half_action_frames = chosen.get("half_action_frames", half_action_frames)
	copy.half_action_durs = chosen.get("half_action_durs", half_action_durs)
	copy.avatar_blink_half_tex = chosen.get("avatar_blink_half_tex", avatar_blink_half_tex)
	copy.avatar_blink_tex = chosen.get("avatar_blink_tex", avatar_blink_tex)
	copy.avatar_action_lead_in = chosen.get("avatar_action_lead_in", avatar_action_lead_in)
	copy.avatar_action_frames = chosen.get("avatar_action_frames", avatar_action_frames)
	copy.avatar_action_lead_out = chosen.get("avatar_action_lead_out", avatar_action_lead_out)
	copy.avatar_action_durs = chosen.get("avatar_action_durs", avatar_action_durs)
	copy.avatar_expr_alts = chosen.get("avatar_expr_alts", avatar_expr_alts)
	return copy
