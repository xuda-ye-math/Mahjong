class_name TileAtlas
extends RefCounted
## Cached loader for Hi-Bit pixel mahjong tile textures (hand 44x62, table 28x38, 3D HD 480x660, riichi stick)
## with instant runtime palette remapping for selectable tile back colors: green, blue, yellow, pink.

static var _raw_hand_cache: Dictionary = {}   # code -> Texture2D (original green)
static var _hand_cache: Dictionary = {}       # "color:code" -> Texture2D
static var _table_cache: Dictionary = {}      # code -> Texture2D
static var _hd_cache: Dictionary = {}         # code -> Texture2D
static var _hd_back_cache: Dictionary = {}    # color -> Texture2D (480x660 mipmapped)
static var _riichi_stick: Texture2D = null

const COLOR_ACCENTS := {
	"jade_ginkgo": Color("#ebc17a"),
	"green": Color("#28d99a"),
	"blue": Color("#38b6ff"),
	"yellow": Color("#ffca3a"),
	"pink": Color("#ff7eb3"),
	"purple": Color("#b57aff"),
	"red": Color("#ff4d5a"),
}

const SIDE_3D_COLORS := {
	"jade_ginkgo": Color("#096d52"),
	"green": Color("#157d5b"),
	"blue": Color("#16599c"),
	"yellow": Color("#b87f16"),
	"pink": Color("#bd4978"),
	"purple": Color("#6a3ea6"),
	"red": Color("#8f1b24"),
}

# Exact palette remap from build_pixel_tiles.py emerald hexes -> blue / yellow / pink
const PALETTE_MAPS := {
	"blue": {
		"1e9b71": Color("#1e6db8"),
		"38d49c": Color("#54bdff"),
		"136e52": Color("#124b87"),
		"1c8c68": Color("#1b62a6"),
		"178f68": Color("#1862ab"),
		"0f694d": Color("#0e447a"),
		"1ea377": Color("#2276c7"),
		"0c523c": Color("#0b3561"),
	},
	"yellow": {
		"1e9b71": Color("#cf941d"),
		"38d49c": Color("#ffd766"),
		"136e52": Color("#99670d"),
		"1c8c68": Color("#b88014"),
		"178f68": Color("#c28817"),
		"0f694d": Color("#875a0a"),
		"1ea377": Color("#d99e26"),
		"0c523c": Color("#6e4807"),
	},
	"pink": {
		"1e9b71": Color("#d65d8c"),
		"38d49c": Color("#ffa3c6"),
		"136e52": Color("#a13a63"),
		"1c8c68": Color("#bf4e7a"),
		"178f68": Color("#c9507f"),
		"0f694d": Color("#8f3056"),
		"1ea377": Color("#de6897"),
		"0c523c": Color("#732343"),
	},
	"purple": {
		"1e9b71": Color("#7e4ec4"),
		"38d49c": Color("#c294ff"),
		"136e52": Color("#522d8a"),
		"1c8c68": Color("#7245b5"),
		"178f68": Color("#6c40ad"),
		"0f694d": Color("#49267d"),
		"1ea377": Color("#8655cf"),
		"0c523c": Color("#361963"),
	},
	"red": {
		"1e9b71": Color("#b8252e"),
		"38d49c": Color("#ff6b73"),
		"136e52": Color("#7d141c"),
		"1c8c68": Color("#a61f28"),
		"178f68": Color("#ad2029"),
		"0f694d": Color("#6e1017"),
		"1ea377": Color("#c72c36"),
		"0c523c": Color("#520b10"),
	},
}

static func _active_color() -> String:
	return Settings.tile_back_color if Settings != null else "green"

static func get_color_accent(color_id: String) -> Color:
	return COLOR_ACCENTS.get(color_id, COLOR_ACCENTS["green"])

static func get_3d_side_color(color_id: String = "") -> Color:
	var cid := _active_color() if color_id == "" else color_id
	return SIDE_3D_COLORS.get(cid, SIDE_3D_COLORS["green"])

static func get_hand_tex(tile_id: int, aka_enabled: bool = true) -> Texture2D:
	var code := MahjongTile.code_of(tile_id, aka_enabled)
	return get_hand_tex_by_code(code)

static func get_hand_tex_by_code(code: String, color_id: String = "") -> Texture2D:
	var cid := _active_color() if color_id == "" else color_id
	var key := "%s:%s" % [cid, code]
	if _hand_cache.has(key):
		return _hand_cache[key]

	if cid == "jade_ginkgo" and code == "back":
		var jade_tex := _load_tex("res://assets/tiles/hand/back_jade_ginkgo.png")
		_hand_cache[key] = jade_tex
		return jade_tex

	var base_tex := _get_raw_hand_tex(code)
	if base_tex == null or cid == "green" or not PALETTE_MAPS.has(cid):
		_hand_cache[key] = base_tex
		return base_tex

	var img := base_tex.get_image()
	if img == null:
		return base_tex
	img = img.duplicate()
	var pmap: Dictionary = PALETTE_MAPS[cid]
	var w := img.get_width()
	var h := img.get_height()
	var is_back := (code == "back")

	for y in range(h):
		for x in range(w):
			# On front tiles, ONLY recolor the top 3D back-depth cap (y <= 7 near corners)
			# so green bamboo/hatsu glyphs inside the ivory face are NEVER altered!
			if not is_back:
				if y > 7:
					continue
				if y >= 6 and x >= 5 and x < w - 5:
					continue
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var hex := c.to_html(false).to_lower()
			if pmap.has(hex):
				var nc: Color = pmap[hex]
				img.set_pixel(x, y, Color(nc.r, nc.g, nc.b, c.a))

	var out_tex := ImageTexture.create_from_image(img)
	_hand_cache[key] = out_tex
	return out_tex

static func get_hd_back_tex(color_id: String = "") -> Texture2D:
	var cid := _active_color() if color_id == "" else color_id
	if _hd_back_cache.has(cid):
		return _hd_back_cache[cid]
	if cid == "jade_ginkgo":
		var jade_tex := _load_tex("res://assets/tiles/hd/back_jade_ginkgo.png")
		if jade_tex != null:
			var img := jade_tex.get_image()
			if img != null:
				if not img.has_mipmaps():
					img.generate_mipmaps()
				jade_tex = ImageTexture.create_from_image(img)
		_hd_back_cache[cid] = jade_tex
		return jade_tex
	if cid == "green" or not PALETTE_MAPS.has(cid):
		var base := get_hd_tex_by_code("back")
		_hd_back_cache[cid] = base
		return base

	# Recolor full-bleed 504x660 back texture cleanly via its exact 42x55 pixel grid (<1ms)
	var base_hd := get_hd_tex_by_code("back")
	if base_hd == null:
		return base_hd
	var src_img := base_hd.get_image()
	if src_img == null:
		return base_hd
	var small: Image = src_img.duplicate() as Image
	small.resize(42, 55, Image.INTERPOLATE_NEAREST)
	var pmap: Dictionary = PALETTE_MAPS[cid]
	for y in range(55):
		for x in range(42):
			var c: Color = small.get_pixel(x, y)
			var hex: String = c.to_html(false).to_lower()
			if pmap.has(hex):
				var nc: Color = pmap[hex]
				small.set_pixel(x, y, Color(nc.r, nc.g, nc.b, c.a))
	small.resize(504, 660, Image.INTERPOLATE_NEAREST)
	small.generate_mipmaps()
	var out_tex := ImageTexture.create_from_image(small)
	_hd_back_cache[cid] = out_tex
	return out_tex

static func _get_raw_hand_tex(code: String) -> Texture2D:
	if _raw_hand_cache.has(code):
		return _raw_hand_cache[code]
	var tex := _load_tex("res://assets/tiles/hand/%s.png" % code)
	_raw_hand_cache[code] = tex
	return tex

static func get_table_tex(tile_id: int, aka_enabled: bool = true) -> Texture2D:
	var code := MahjongTile.code_of(tile_id, aka_enabled)
	return get_table_tex_by_code(code)

static func get_table_tex_by_code(code: String) -> Texture2D:
	if code == "back" and _active_color() == "jade_ginkgo":
		if not _table_cache.has("back_jade_ginkgo"):
			_table_cache["back_jade_ginkgo"] = _load_tex("res://assets/tiles/table/back_jade_ginkgo.png")
		return _table_cache["back_jade_ginkgo"]
	if _table_cache.has(code):
		return _table_cache[code]
	var tex := _load_tex("res://assets/tiles/table/%s.png" % code)
	_table_cache[code] = tex
	return tex

static func get_hd_tex_by_code(code: String) -> Texture2D:
	if _hd_cache.has(code):
		return _hd_cache[code]
	var tex := _load_tex("res://assets/tiles/hd/%s.png" % code)
	if tex == null:
		tex = get_hand_tex_by_code(code)
	_hd_cache[code] = tex
	return tex

static func get_riichi_stick_tex() -> Texture2D:
	if _riichi_stick == null:
		_riichi_stick = _load_tex("res://assets/tiles/riichi_stick.png")
	return _riichi_stick

static func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is Texture2D:
			return r
	var abs_p := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null:
			return ImageTexture.create_from_image(img)
	return null
