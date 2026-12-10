class_name Table3DView
extends Control
## Dual-style 3D Mahjong Table wrapper supporting live hot-switching between:
##   - "pixel" (default): 1440x810 nearest-neighbor octagonal pixel-art table
##   - "hd":              Native-resolution (up to 4K MSAA 4X) classic rounded-rectangle table
##                        with world-space analytical compact soft shadows

var _active_style: String = ""
var _active_view: TextureRect = null
var _last_state: Dictionary = {}
var _current_hl_type: int = -1

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(960, 540)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_table_style(Settings.table_style if Settings != null else "pixel")
	if Settings != null and not Settings.table_style_changed.is_connected(_apply_table_style):
		Settings.table_style_changed.connect(_apply_table_style)

func _exit_tree() -> void:
	if Settings != null and Settings.table_style_changed.is_connected(_apply_table_style):
		Settings.table_style_changed.disconnect(_apply_table_style)

func get_active_style() -> String:
	return _active_style

func _apply_table_style(style_id: String = "") -> void:
	var target := style_id if style_id in Settings.TABLE_STYLES else "pixel"
	if target == _active_style and is_instance_valid(_active_view):
		return
	_active_style = target
	if is_instance_valid(_active_view):
		remove_child(_active_view)
		_active_view.queue_free()
		_active_view = null

	if target == "pixel":
		_active_view = Table3DViewPixel.new()
	else:
		_active_view = Table3DViewHD.new()
	add_child(_active_view)

	if not _last_state.is_empty():
		_active_view.sync_from_state(_last_state)
	if _current_hl_type >= 0:
		_active_view.highlight_tile_type(_current_hl_type)

func sync_from_state(state: Dictionary) -> void:
	_last_state = state.duplicate(true)
	if is_instance_valid(_active_view):
		_active_view.sync_from_state(state)

func highlight_tile_type(tile_type: int) -> void:
	_current_hl_type = tile_type
	if is_instance_valid(_active_view):
		_active_view.highlight_tile_type(tile_type)

static func compute_river_layout(riv: Array) -> Array[Dictionary]:
	## Computes visible river entries, carrying Riichi sideways orientation forward
	## to the next non-called discard if the Riichi declaration tile was claimed.
	var out: Array[Dictionary] = []
	var visual_idx := 0
	var pending_riichi_turn := false
	for d in riv:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var is_called := bool(d.get("called", false))
		var is_r := bool(d.get("is_riichi_tile", false))
		if is_called:
			if is_r:
				pending_riichi_turn = true
			continue
		if pending_riichi_turn:
			is_r = true
			pending_riichi_turn = false
		var row := visual_idx / 6
		var col := visual_idx % 6
		visual_idx += 1
		out.append({
			"tile_id": int(d.get("tile_id", -1)),
			"is_riichi": is_r,
			"is_tsumogiri": bool(d.get("is_tsumogiri", false)),
			"row": row,
			"col": col,
		})
	return out

static func compute_meld_placement(m: Dictionary, pcount: int) -> Array[Dictionary]:
	## Meld tiles in PLACEMENT order: starts at the owner's RIGHT end and moves left (3D views lay melds from the right edge).
	## The claimed tile is turned sideways on the side of the seat it came from: kamicha -> left end, toimen -> middle, shimocha -> right end.
	## A shouminkan's added tile is returned LAST with "added" = true (stacked beside the sideways tile).
	## Entry: {"tile_id": int, "side": bool, "added": bool, "back": bool}
	var out: Array[Dictionary] = []
	var mtype: String = str(m.get("type", "pon"))
	var tiles: Array = m.get("tiles", [])
	if tiles.is_empty():
		return out

	if mtype == "kita":
		for t in tiles:
			out.append({"tile_id": int(t), "side": false, "added": false, "back": false})
		return out

	var n: int = tiles.size()
	if mtype == "ankan":
		for i in range(n - 1, -1, -1):
			out.append({
				"tile_id": int(tiles[i]),
				"side": false,
				"added": false,
				"back": (n == 4 and (i == 0 or i == n - 1)),
			})
		return out

	var base: Array = tiles.slice(0, 3) if (mtype == "shouminkan" and n >= 4) else tiles.duplicate()
	var added_tid: int = int(tiles[3]) if (mtype == "shouminkan" and n >= 4) else -1
	var bn: int = base.size()
	var from_rel: int = int(m.get("from_rel", 0))

	var side_pos: int = -1
	if bn >= 3:
		if pcount == 2:
			side_pos = 1
		elif pcount == 3:
			side_pos = (bn - 1) if from_rel == 1 else 0
		else:
			if from_rel == 1:
				side_pos = bn - 1
			elif from_rel == 2:
				side_pos = 1
			else:
				side_pos = 0

	var ltr: Array[int] = []
	if side_pos < 0:
		for t in base:
			ltr.append(int(t))
	else:
		var called_raw: int = int(m.get("called_tile", -1))
		var ci: int = base.find(called_raw)
		if ci < 0 and called_raw >= 0:
			var ct: int = called_raw >> 2
			for i in range(bn):
				if (int(base[i]) >> 2) == ct:
					ci = i
					break
		if ci < 0:
			ci = 0
		var called_tid: int = int(base[ci])
		var rest: Array[int] = []
		for i in range(bn):
			if i != ci:
				rest.append(int(base[i]))
		rest.insert(clampi(side_pos, 0, rest.size()), called_tid)
		ltr = rest

	for i in range(ltr.size() - 1, -1, -1):
		out.append({
			"tile_id": ltr[i],
			"side": (i == side_pos),
			"added": false,
			"back": false,
		})
	if added_tid >= 0:
		out.append({"tile_id": added_tid, "side": false, "added": true, "back": false})
	return out
