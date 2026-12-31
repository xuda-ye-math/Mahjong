class_name Table3DViewHD
extends TextureRect
## True Native-Resolution (up to 4K 3576x2012 MSAA 4X + 16X Anisotropic + 512x704 Vector Tiles)
## 3D Perspective Mahjong Table styled after 3.jpg.
## Uses TextureRect + standalone SubViewport (NOT SubViewportContainer stretch=true, which forces 960x540!).

const TILE_W := 0.42
const TILE_D := 0.58
const TILE_H := 0.24
const TILE_CORNER_R := 0.056

const TABLE_FELT_HALF := 5.32
const TABLE_FELT_CHAMFER := 0.52
const TABLE_FELT_RADIUS := 0.34
const WOOD_CREST_OFFSET := 0.26
const WOOD_OUTER_OFFSET := 0.82
const COMPASS_HALF := 1.37
const COMPASS_CHAMFER := 0.30
const COMPASS_RADIUS := 0.10

var _viewport: SubViewport
var _world: Node3D
var _camera: Camera3D

var _compass_vp: SubViewport
var _compass_round_lbl: Label
var _compass_rem_lbl: Label
var _compass_honba_lbl: Label
var _compass_score_lbls: Array[Label] = []
var _compass_arrows: Array[Label] = []
var _compass_active_bars: Array[ColorRect] = []
var _compass_riichi_sticks: Array[MeshInstance3D] = []

const PREBAKED_FELT_TEX: Texture2D = preload("res://assets/ui/match/table_felt_hd.png")
const PREBAKED_WOOD_TEX: Texture2D = preload("res://assets/ui/match/table_wood_hd.png")

static var _shared_tile_mesh: ArrayMesh = null
static var _shared_hl_collar_mesh: ArrayMesh = null
static var _shared_shadow_quad: QuadMesh = null
static var _shared_shadow_mat: ShaderMaterial = null
static var _shared_hl_collar_mat: StandardMaterial3D = null
static var _shared_mat_ivory: StandardMaterial3D = null
static var _shared_mat_ivory_tsumogiri: StandardMaterial3D = null
static var _shared_mat_ivory_last: StandardMaterial3D = null
static var _shared_mat_ivory_last_tsumogiri: StandardMaterial3D = null
static var _shared_felt_mesh: ArrayMesh = null
static var _shared_felt_mat: StandardMaterial3D = null
static var _shared_wood_mesh: ArrayMesh = null
static var _shared_wood_mat: StandardMaterial3D = null
static var _shared_neon_mesh: ArrayMesh = null
static var _shared_floor_mesh: BoxMesh = null
static var _shared_floor_mat: StandardMaterial3D = null
static var _shared_side_tex_cache: Dictionary = {}
static var _shared_face_mat_cache: Dictionary = {}
static var _shared_face_last_mat_cache: Dictionary = {}
static var _shared_face_tsumo_mat_cache: Dictionary = {}
static var _shared_face_last_tsumo_mat_cache: Dictionary = {}

var _river_root: Node3D
var _meld_root: Node3D
var _meld_tiles := {}
var _meld_aka := true
var _opp_hand_root: Node3D
var _wall_root: Node3D
var _hl_collar_root: Node3D
var _neon_tube_mat: StandardMaterial3D

var _tile_mesh: ArrayMesh
var _hl_collar_mesh: ArrayMesh
var _mat_ivory: StandardMaterial3D
var _mat_ivory_tsumogiri: StandardMaterial3D
var _mat_ivory_last: StandardMaterial3D
var _mat_ivory_last_tsumogiri: StandardMaterial3D
var _mat_jade_side: StandardMaterial3D
var _mat_jade_back: StandardMaterial3D
var _mat_shadow: ShaderMaterial
var _mat_hl_collar: StandardMaterial3D
var _shadow_unit_quad: QuadMesh
var _face_mat_cache: Dictionary = {}       # code -> StandardMaterial3D (normal tedashi)
var _face_last_mat_cache: Dictionary = {}  # code -> StandardMaterial3D (last discard tedashi)
var _face_tsumo_mat_cache: Dictionary = {} # code -> StandardMaterial3D (tsumogiri)
var _face_last_tsumo_mat_cache: Dictionary = {} # code -> StandardMaterial3D (last discard tsumogiri)

var _highlightable_tiles: Array[Dictionary] = []
var _current_hl_type: int = -1
var _anim_time: float = 0.0
var _riichi_pulse: bool = false
var _river_tiles := {}
var _river_strips := Node3D.new()
var _landing: MeshInstance3D
var _landing_shadow: MeshInstance3D
var _prev_riichi: Array[bool] = [false, false, false, false]

var _lounge := true
var _bar := preload("res://src/ui/izakaya.gd").new()
var _bar_felt := ShaderMaterial.new()
var _bar_wood: ShaderMaterial
var _tube: MeshInstance3D
var _rail: MeshInstance3D
var _cloth: MeshInstance3D
var _floor: MeshInstance3D
var _amber := OmniLight3D.new()
var _window := OmniLight3D.new()
var _ceiling: OmniLight3D

func _switch_bar(enabled: bool) -> void:
	_lounge = enabled
	_bar.visible = enabled
	_viewport.transparent_bg = enabled
	_floor.visible = not enabled
	_amber.visible = enabled
	_window.visible = enabled
	_ceiling.light_energy = 1.36 if enabled else 1.65
	_rail.material_override = _bar_wood if enabled else _shared_wood_mat
	_cloth.material_override = _bar_felt if enabled else _shared_felt_mat
	_neon_tube_mat.vertex_color_use_as_albedo = not enabled

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		_switch_bar(not _lounge)
		get_viewport().set_input_as_handled()

func _ready() -> void:
	_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bar.texture = preload("res://assets/ui/match/rain_room.png")
	_bar.size = Vector2(960,540)
	_bar.position.y = -39
	_bar.show_behind_parent = true
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bar.modulate = Color(.92,.93,.98)
	add_child(_bar)
	position = Vector2.ZERO
	size = Vector2(960, 540)
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode = TextureRect.STRETCH_SCALE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_viewport = SubViewport.new()
	_viewport.size = _compute_native_vp_size()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.anisotropic_filtering_level = Viewport.ANISOTROPY_16X
	_viewport.use_debanding = true
	_viewport.own_world_3d = true
	add_child(_viewport)
	texture = _viewport.get_texture()
	get_tree().root.size_changed.connect(_on_root_size_changed)

	_world = Node3D.new()
	_viewport.add_child(_world)

	_init_shared_materials()
	if _shared_tile_mesh == null:
		_shared_tile_mesh = _build_tile_block_mesh(TILE_W, TILE_H, TILE_D)
	if _shared_hl_collar_mesh == null:
		_shared_hl_collar_mesh = _build_highlight_collar_mesh(TILE_W + 0.06, TILE_D + 0.06, 0.042)
	_tile_mesh = _shared_tile_mesh
	_hl_collar_mesh = _shared_hl_collar_mesh

	_build_environment_and_camera()
	_build_table_geometry()
	_build_compass_3d()

	_wall_root = Node3D.new()
	_world.add_child(_wall_root)
	_opp_hand_root = Node3D.new()
	_world.add_child(_opp_hand_root)
	_river_root = Node3D.new()
	_world.add_child(_river_root)
	_river_root.add_child(_river_strips)
	_meld_root = Node3D.new()
	_world.add_child(_meld_root)
	_hl_collar_root = Node3D.new()
	_world.add_child(_hl_collar_root)
	if not Settings.tile_back_color_changed.is_connected(_apply_tile_back_color):
		Settings.tile_back_color_changed.connect(_apply_tile_back_color)

func _exit_tree() -> void:
	if Settings != null and Settings.tile_back_color_changed.is_connected(_apply_tile_back_color):
		Settings.tile_back_color_changed.disconnect(_apply_tile_back_color)

func _apply_tile_back_color(color_id: String = "") -> void:
	if _mat_jade_side != null:
		var side_c := TileAtlas.get_3d_side_color(color_id)
		_mat_jade_side.albedo_color = Color.WHITE
		_mat_jade_side.albedo_texture = _get_side_hd_tex(
			side_c, side_c.lightened(0.14), side_c.darkened(0.28), false, true
		)
	if _mat_jade_back != null:
		_mat_jade_back.albedo_texture = TileAtlas.get_hd_back_tex(color_id)
		var is_ginkgo := (Settings.tile_back_color if color_id == "" else color_id) == "jade_ginkgo"
		_mat_jade_back.roughness = 0.32 if is_ginkgo else 0.48
		_mat_jade_back.metallic = 0.16 if is_ginkgo else 0.05

func _compute_native_vp_size() -> Vector2i:
	var win_sz := get_tree().root.size if get_tree() != null and get_tree().root != null else Vector2i(1920, 1080)
	if win_sz.x < 960 or win_sz.y < 540:
		return Vector2i(1920, 1080)
	# Match exact 16:9 aspect inside the native window pixel resolution (1:1 crispness, zero upscaling blur!)
	var target_w := mini(win_sz.x, int(roundf(float(win_sz.y) * 16.0 / 9.0)))
	var target_h := mini(win_sz.y, int(roundf(float(win_sz.x) * 9.0 / 16.0)))
	return Vector2i(maxi(1920, target_w), maxi(1080, target_h))

func _on_root_size_changed() -> void:
	if _viewport != null:
		_viewport.size = _compute_native_vp_size()

func _process(delta: float) -> void:
	_anim_time += delta
	if _neon_tube_mat != null:
		if _riichi_pulse:
			var p := 1.0 + 0.35 * sin(_anim_time * 6.0)
			_neon_tube_mat.albedo_color = Color(1.0, 0.72, 0.72) * p
		else:
			var p := 0.96 + 0.08 * sin(_anim_time * 2.0)
			_neon_tube_mat.albedo_color = (Color("#735639") if _lounge else Color.WHITE) * p
			if _rail.has_meta("art_tint"):
				_neon_tube_mat.albedo_color = _rail.get_meta("art_tint")

func _get_side_hd_tex(base_col: Color, top_col: Color, bot_col: Color, rim_top: bool, rim_bot: bool) -> ImageTexture:
	var key := "%s|%s|%s|%s|%s" % [base_col.to_html(false), top_col.to_html(false), bot_col.to_html(false), rim_top, rim_bot]
	if _shared_side_tex_cache.has(key):
		return _shared_side_tex_cache[key]
	var tex := _build_side_hd_tex(base_col, top_col, bot_col, rim_top, rim_bot)
	_shared_side_tex_cache[key] = tex
	return tex

func _build_side_hd_tex(base_col: Color, top_col: Color, bot_col: Color, rim_top: bool, rim_bot: bool) -> ImageTexture:
	# Smooth 256x48 HD sidewall texture with soft dark AO crevices at the 4 rounded corners
	# and smooth bevel highlight/shadow gradients (matches segs_per_corner=8 perimeter UVs).
	var w := 256
	var h := 48
	var im := Image.create(w, h, false, Image.FORMAT_RGB8)
	var corner_us := [4.0 / 36.0, 13.0 / 36.0, 22.0 / 36.0, 31.0 / 36.0]
	var rim_dark := Color("#161d29")
	for y in range(h):
		var v := float(y) / float(h - 1)
		var row_c := base_col
		if v < 0.24:
			row_c = top_col.lerp(base_col, smoothstep(0.05, 0.24, v))
		elif v > 0.72:
			row_c = base_col.lerp(bot_col, smoothstep(0.72, 0.96, v))
		# Soft dark bevel crevice along top rim (ivory) or bottom rim (jade)
		if rim_top and v < 0.10:
			var f := 1.0 - smoothstep(0.0, 0.10, v)
			row_c = row_c.lerp(rim_dark, f * 0.62)
		if rim_bot and v > 0.86:
			var f := smoothstep(0.86, 1.0, v)
			row_c = row_c.lerp(rim_dark, f * 0.68)
		for x in range(w):
			var u := float(x) / float(w)
			# Compute smooth Gaussian darkening at the 4 rounded corners for clear tile-to-tile separation
			var min_du := 1.0
			for cu in corner_us:
				var du := absf(u - cu)
				if du > 0.5:
					du = 1.0 - du
				if du < min_du:
					min_du = du
			var corner_ao := exp(-pow(min_du / 0.036, 2.0))
			var c := row_c.lerp(rim_dark, corner_ao * 0.42)
			im.set_pixel(x, y, c)
	return ImageTexture.create_from_image(im)

func _init_shared_materials() -> void:
	if _shared_mat_ivory == null:
		_shared_mat_ivory = StandardMaterial3D.new()
		_shared_mat_ivory.albedo_color = Color.WHITE
		_shared_mat_ivory.albedo_texture = _get_side_hd_tex(
			Color("#e5dcc5"), Color("#f8f2e2"), Color("#cfc2a4"), true, false
		)
		_shared_mat_ivory.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_shared_mat_ivory.roughness = 0.56
		_shared_mat_ivory.metallic = 0.02
	_mat_ivory = _shared_mat_ivory

	if _shared_mat_ivory_tsumogiri == null:
		_shared_mat_ivory_tsumogiri = _make_ivory_variant(Color(0.66, 0.69, 0.74))
	if _shared_mat_ivory_last == null:
		_shared_mat_ivory_last = _make_ivory_variant(Color(1.0, 0.84, 0.34), Color(0.45, 0.30, 0.03), 0.45)
	if _shared_mat_ivory_last_tsumogiri == null:
		_shared_mat_ivory_last_tsumogiri = _make_ivory_variant(Color(0.74, 0.63, 0.28), Color(0.24, 0.16, 0.02), 0.35)
	_mat_ivory_tsumogiri = _shared_mat_ivory_tsumogiri
	_mat_ivory_last = _shared_mat_ivory_last
	_mat_ivory_last_tsumogiri = _shared_mat_ivory_last_tsumogiri

	_mat_jade_side = StandardMaterial3D.new()
	var side_c := TileAtlas.get_3d_side_color()
	_mat_jade_side.albedo_color = Color.WHITE
	_mat_jade_side.albedo_texture = _get_side_hd_tex(
		side_c, side_c.lightened(0.14), side_c.darkened(0.28), false, true
	)
	_mat_jade_side.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_jade_side.roughness = 0.46
	_mat_jade_side.metallic = 0.04

	_mat_jade_back = StandardMaterial3D.new()
	_mat_jade_back.albedo_texture = TileAtlas.get_hd_back_tex()
	_mat_jade_back.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_jade_back.roughness = 0.32 if Settings.tile_back_color == "jade_ginkgo" else 0.48
	_mat_jade_back.metallic = 0.16 if Settings.tile_back_color == "jade_ginkgo" else 0.05

	if _shared_shadow_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform float blur_w = 0.055;
uniform float corner_r = 0.025;
uniform float max_alpha = 0.35;
varying vec2 v_size;
varying vec2 v_pos;
void vertex() {
	v_size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	v_pos = (UV - vec2(0.5)) * v_size;
}
void fragment() {
	vec2 half_core = max(v_size * 0.5 - vec2(blur_w), vec2(0.01));
	float r = min(corner_r, min(half_core.x, half_core.y));
	vec2 q = abs(v_pos) - (half_core - vec2(r));
	float sdf = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
	float t = clamp(sdf / max(blur_w, 0.001), 0.0, 1.0);
	float falloff = 1.0 - smoothstep(0.0, 1.0, t);
	ALBEDO = vec3(0.006, 0.024, 0.014);
	ALPHA = falloff * falloff * max_alpha;
}
"""
		_shared_shadow_mat = ShaderMaterial.new()
		_shared_shadow_mat.shader = sh
		_shared_shadow_mat.render_priority = -1
	_mat_shadow = _shared_shadow_mat

	if _shared_shadow_quad == null:
		_shared_shadow_quad = QuadMesh.new()
		_shared_shadow_quad.size = Vector2(1.0, 1.0)
	_shadow_unit_quad = _shared_shadow_quad

	if _shared_hl_collar_mat == null:
		_shared_hl_collar_mat = StandardMaterial3D.new()
		_shared_hl_collar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_hl_collar_mat.albedo_color = Color("#ffffff")
		_shared_hl_collar_mat.emission_enabled = true
		_shared_hl_collar_mat.emission = Color("#ffffff")
		_shared_hl_collar_mat.emission_energy_multiplier = 1.15
	_mat_hl_collar = _shared_hl_collar_mat

func _make_ivory_variant(albedo: Color, emit_col: Color = Color.BLACK, emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := _mat_ivory.duplicate() as StandardMaterial3D
	m.albedo_color = albedo
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission_texture = _mat_ivory.albedo_texture
		m.emission = emit_col
		m.emission_energy_multiplier = emit_energy
	return m

func _get_face_mat(code: String, is_last: bool = false, is_tsumogiri: bool = false) -> StandardMaterial3D:
	var cache: Dictionary = _shared_face_mat_cache
	if is_last and is_tsumogiri:
		cache = _shared_face_last_tsumo_mat_cache
	elif is_last:
		cache = _shared_face_last_mat_cache
	elif is_tsumogiri:
		cache = _shared_face_tsumo_mat_cache
	if cache.has(code):
		return cache[code]

	var mat := StandardMaterial3D.new()
	var tex := TileAtlas.get_hd_tex_by_code(code)
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.72
	if is_last and is_tsumogiri:
		mat.albedo_color = Color(0.72, 0.60, 0.22)
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission = Color(0.32, 0.22, 0.02)
		mat.emission_energy_multiplier = 0.40
	elif is_last:
		mat.albedo_color = Color(1.0, 0.82, 0.28)
		mat.emission_enabled = true
		mat.emission_texture = tex
		mat.emission = Color(0.62, 0.42, 0.03)
		mat.emission_energy_multiplier = 0.52
	elif is_tsumogiri:
		mat.albedo_color = Color(0.56, 0.59, 0.65)
	else:
		mat.albedo_color = Color(0.90, 0.89, 0.87)
	cache[code] = mat
	return mat

func _build_environment_and_camera() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#0c0912")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e0e2e0")
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = false

	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)

	# Warm overhead parlor lamp
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color("#ffeed6")
	key_light.light_energy = 1.02
	key_light.rotation_degrees = Vector3(-58.0, 18.0, 0.0)
	key_light.shadow_enabled = false
	_world.add_child(key_light)

	# Subtle warm central overhead pool light
	var overhead := OmniLight3D.new()
	overhead.light_color = Color("#ffefd6")
	overhead.light_energy = 1.65
	overhead.omni_range = 15.0
	overhead.position = Vector3(0.0, 6.2, -0.3)
	_world.add_child(overhead)
	_ceiling = overhead
	_amber.light_color = Color("#ffac56")
	_amber.light_energy = 1.25
	_amber.omni_range = 7.0
	_amber.position = Vector3(-5.6,2.6,-3.1)
	_world.add_child(_amber)
	_window.light_color = Color("#87b0e6")
	_window.light_energy = .77
	_window.omni_range = 5.3
	_window.position = Vector3(3.4,2.5,-5.3)
	_world.add_child(_window)

	# Camera closely matched to 3.jpg:
	#   - Full top rounded mahogany border & dark parlor top margin clearly visible
	#   - Foreground trapezoid extends smoothly behind bottom player hand (no visible bottom border gap!)
	#   - Top opponent's 13 standing tiles sit cleanly below the top portrait (zero occlusion!)
	_camera = Camera3D.new()
	_camera.fov = 39.5
	_camera.near = 0.5
	_camera.far = 60.0
	_camera.position = Vector3(0.0, 8.15, 9.25)
	_world.add_child(_camera)
	_camera.look_at(Vector3(0.0, -0.40, -0.20), Vector3.UP)

func _build_rounded_rect_points(half_x: float, half_z: float, radius: float, segs_per_corner: int = 12) -> Array[Vector2]:
	# Counter-clockwise perimeter points of a rounded rectangle centered at (0,0)
	var pts: Array[Vector2] = []
	var corners := [
		{"c": Vector2(half_x - radius, half_z - radius), "a0": 0.0, "a1": PI * 0.5},          # Bottom-Right
		{"c": Vector2(-half_x + radius, half_z - radius), "a0": PI * 0.5, "a1": PI},          # Bottom-Left
		{"c": Vector2(-half_x + radius, -half_z + radius), "a0": PI, "a1": PI * 1.5},         # Top-Left
		{"c": Vector2(half_x - radius, -half_z + radius), "a0": PI * 1.5, "a1": PI * 2.0},    # Top-Right
	]
	for cd in corners:
		var c: Vector2 = cd["c"]
		var a0: float = float(cd["a0"])
		var a1: float = float(cd["a1"])
		for i in range(segs_per_corner + 1):
			var t := float(i) / float(segs_per_corner)
			var ang := lerpf(a0, a1, t)
			pts.append(Vector2(c.x + cos(ang) * radius, c.y + sin(ang) * radius))
	return pts

static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 1e-8:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)

static func _octagon_sdf(px: float, pz: float, half_ext: float, chamfer: float, radius: float) -> float:
	var u := maxf(absf(px), absf(pz))
	var v := minf(absf(px), absf(pz))
	var k_ext := 2.0 * half_ext - chamfer
	var hi := half_ext - radius
	var ki := k_ext - radius * 1.41421356
	var flat_half := ki - hi
	if u <= hi and (u + v) <= ki:
		var d_card := hi - u
		var d_diag := (ki - u - v) * 0.70710678
		return -minf(d_card, d_diag) - radius
	var p := Vector2(u, v)
	var a := Vector2(hi, 0.0)
	var b := Vector2(hi, flat_half)
	var c := Vector2(ki * 0.5, ki * 0.5)
	return minf(_seg_dist(p, a, b), _seg_dist(p, b, c)) - radius

func _build_rounded_octagon_points(half_ext: float, chamfer: float, radius: float, segs_per_corner: int = 12) -> Array[Vector2]:
	var verts: Array[Vector2] = [
		Vector2(half_ext, half_ext - chamfer),
		Vector2(half_ext - chamfer, half_ext),
		Vector2(-half_ext + chamfer, half_ext),
		Vector2(-half_ext, half_ext - chamfer),
		Vector2(-half_ext, -half_ext + chamfer),
		Vector2(-half_ext + chamfer, -half_ext),
		Vector2(half_ext - chamfer, -half_ext),
		Vector2(half_ext, -half_ext + chamfer),
	]
	var d_tan := radius * tan(PI / 8.0)
	var pts: Array[Vector2] = []
	for k in range(8):
		var v_prev: Vector2 = verts[(k + 7) % 8]
		var v_cur: Vector2 = verts[k]
		var v_next: Vector2 = verts[(k + 1) % 8]
		var u_in := (v_cur - v_prev).normalized()
		var u_out := (v_next - v_cur).normalized()
		var p_start := v_cur - u_in * d_tan
		var p_end := v_cur + u_out * d_tan
		var n_in := Vector2(-u_in.y, u_in.x)
		var center := p_start + n_in * radius
		var a0 := atan2(p_start.y - center.y, p_start.x - center.x)
		var a1 := atan2(p_end.y - center.y, p_end.x - center.x)
		var da := wrapf(a1 - a0, 0.0, TAU)
		for i in range(segs_per_corner + 1):
			var ang := a0 + da * (float(i) / float(segs_per_corner))
			pts.append(Vector2(center.x + cos(ang) * radius, center.y + sin(ang) * radius))
	return pts

func _neon_gradient_color(p: Vector2, half_x: float) -> Color:
	var t := clampf((p.x / half_x) * 0.5 + 0.5, 0.0, 1.0)
	var s := smoothstep(0.28, 0.72, t)
	var cyan := Color("#98ffff")
	var jade := Color("#27f3dd")
	return cyan.lerp(jade, s * 0.65)

func _wood_depth_tint(p: Vector2, half_x: float, is_inner_wall: bool) -> Color:
	var depth_fade := clampf(1.0 - (maxf(0.0, -p.y / half_x)) * 0.24, 0.72, 1.0)
	var base := Color(depth_fade, depth_fade, depth_fade)
	if is_inner_wall and p.y <= 5.15:
		var neon_c := _neon_gradient_color(p, half_x)
		base = base.lerp(neon_c, 0.055)
	return base

func _build_wood_hd_texture() -> ImageTexture:
	# Smooth 768x96 HD Art Deco mahogany rail texture with brass inlays and gold lozenges.
	var w := 768
	var h := 96
	var im := Image.create(w, h, false, Image.FORMAT_RGB8)
	var pal: Array[Color] = [
		Color("#190b16"), # 0: outer/inner dark outline
		Color("#321219"), # 1: deep shadow mahogany
		Color("#47201f"), # 2: dark mahogany
		Color("#68302a"), # 3: mid mahogany
		Color("#884333"), # 4: rich mahogany
		Color("#b16a47"), # 5: sunlit mahogany crown
	]
	for y in range(h):
		var v := float(y) / float(h - 1)
		for x in range(w):
			var fx := float(x) * 0.5
			var fy := float(y) * 0.5
			var grain := sin(fx * 0.24 + sin(fy * 0.55) * 2.0) * 0.11 + sin(fx * 0.09) * 0.08
			var shade := 2.0
			if v < 0.21:
				shade = 1.45 + v * 3.0 + grain * 0.4
			elif v < 0.36:
				shade = 3.6 + (v - 0.21) * 6.0 + grain * 0.35
			elif v < 0.78:
				var vt := (v - 0.36) / 0.42
				var crown := exp(-pow((vt - 0.26) / 0.34, 2.0))
				shade = 1.85 + crown * 2.25 + grain * 0.5
			else:
				var vt := (v - 0.78) / 0.22
				shade = 2.0 - vt * 1.15 + grain * 0.3
			var col: Color
			if y <= 1 or y >= h - 2:
				col = pal[0]
			else:
				var tone := clampf(shade, 1.0, 5.0)
				var idx := int(floorf(tone))
				col = pal[idx].lerp(pal[mini(idx + 1, 5)], tone - float(idx))
			# Thin lacquer specular band on the crown
			if y >= 40 and y <= 43:
				col = col.lerp(Color("#e9b580"), 0.26 if y <= 41 else 0.10)
			# Two warm brass inlays following the curved UV rail
			if y in [22, 23, 70, 71]:
				col = Color("#a56a36")
			elif y in [24, 25, 68, 69]:
				col = Color("#edb97a")
			elif y in [26, 27, 72, 73]:
				col = Color("#633322")
			# Repeated recessed Art Deco lozenges along the rail crown
			var mx := absf(fmod(fx, 64.0) - 32.0)
			var my := absf(fy - 26.0)
			var d_loz := mx + my * 2.0
			if mx <= 12.0 and absf(d_loz - 12.0) <= 0.65:
				col = col.lerp(Color("#e4ad65"), 0.90)
			elif absf(d_loz - 14.0) <= 0.65 and fy >= 19.0 and fy <= 33.0:
				col = col.lerp(Color("#6b3023"), 0.85)
			im.set_pixel(x, y, col)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func _build_rounded_wood_frame() -> void:
	if _shared_wood_mesh == null:
		var h_in := TABLE_FELT_HALF
		var c_in := TABLE_FELT_CHAMFER
		var r_in := TABLE_FELT_RADIUS
		var c_mid := c_in + WOOD_CREST_OFFSET * (2.0 - 1.41421356)
		var h_mid := h_in + WOOD_CREST_OFFSET
		var r_mid := r_in + WOOD_CREST_OFFSET
		var c_out := c_in + WOOD_OUTER_OFFSET * (2.0 - 1.41421356)
		var h_out := h_in + WOOD_OUTER_OFFSET
		var r_out := r_in + WOOD_OUTER_OFFSET

		var inner_pts := _build_rounded_octagon_points(h_in, c_in, r_in, 16)
		var mid_pts := _build_rounded_octagon_points(h_mid, c_mid, r_mid, 16)
		var outer_pts := _build_rounded_octagon_points(h_out, c_out, r_out, 16)
		var n := inner_pts.size()

		var mesh := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var y_felt := 0.0
		var y_inner := 0.25
		var y_crest := 0.34
		var y_outer := 0.20
		var y_bot := -0.26

		var arc_u := 0.0
		for i in range(n):
			var j := (i + 1) % n
			var pi0 := inner_pts[i]; var pi1 := inner_pts[j]
			var pm0 := mid_pts[i];   var pm1 := mid_pts[j]
			var po0 := outer_pts[i]; var po1 := outer_pts[j]

			var seg_len := pm0.distance_to(pm1)
			var u0 := arc_u * 0.12
			arc_u += seg_len
			var u1 := arc_u * 0.12

			var ci_w0 := _wood_depth_tint(pi0, h_out, true)
			var ci_w1 := _wood_depth_tint(pi1, h_out, true)
			var ci0 := _wood_depth_tint(pi0, h_out, false)
			var ci1 := _wood_depth_tint(pi1, h_out, false)
			var cm0 := _wood_depth_tint(pm0, h_out, false)
			var cm1 := _wood_depth_tint(pm1, h_out, false)
			var co0 := _wood_depth_tint(po0, h_out, false)
			var co1 := _wood_depth_tint(po1, h_out, false)

			_add_uv_color_quad(
				st,
				Vector3(pi0.x, y_felt, pi0.y), Vector3(pi1.x, y_felt, pi1.y),
				Vector3(pi1.x, y_inner, pi1.y), Vector3(pi0.x, y_inner, pi0.y),
				Vector2(u0, 0.02), Vector2(u1, 0.02), Vector2(u1, 0.21), Vector2(u0, 0.21),
				ci_w0, ci_w1, ci_w1, ci_w0
			)
			_add_uv_color_quad(
				st,
				Vector3(pi0.x, y_inner, pi0.y), Vector3(pi1.x, y_inner, pi1.y),
				Vector3(pm1.x, y_crest, pm1.y), Vector3(pm0.x, y_crest, pm0.y),
				Vector2(u0, 0.21), Vector2(u1, 0.21), Vector2(u1, 0.36), Vector2(u0, 0.36),
				ci0, ci1, cm1, cm0
			)
			_add_uv_color_quad(
				st,
				Vector3(pm0.x, y_crest, pm0.y), Vector3(pm1.x, y_crest, pm1.y),
				Vector3(po1.x, y_outer, po1.y), Vector3(po0.x, y_outer, po0.y),
				Vector2(u0, 0.36), Vector2(u1, 0.36), Vector2(u1, 0.78), Vector2(u0, 0.78),
				cm0, cm1, co1, co0
			)
			_add_uv_color_quad(
				st,
				Vector3(po0.x, y_outer, po0.y), Vector3(po1.x, y_outer, po1.y),
				Vector3(po1.x, y_bot, po1.y), Vector3(po0.x, y_bot, po0.y),
				Vector2(u0, 0.78), Vector2(u1, 0.78), Vector2(u1, 1.0), Vector2(u0, 1.0),
				co0, co1, co1, co0
			)

		st.generate_normals()
		st.commit(mesh)
		_shared_wood_mesh = mesh

	if _shared_wood_mat == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = PREBAKED_WOOD_TEX
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shared_wood_mat = mat

	var mi := MeshInstance3D.new()
	mi.mesh = _shared_wood_mesh
	_rail = mi
	_bar_wood = ShaderMaterial.new()
	_bar_wood.shader = preload("res://src/ui/lacquer.gdshader")
	mi.material_override = _shared_wood_mat
	_world.add_child(mi)

func _build_rounded_neon_tube() -> void:
	if _shared_neon_mesh == null:
		var h_in := TABLE_FELT_HALF - 0.022
		var c_in := TABLE_FELT_CHAMFER - 0.022 * (2.0 - 1.41421356)
		var r_in := TABLE_FELT_RADIUS - 0.022
		var h_out := TABLE_FELT_HALF + 0.016
		var c_out := TABLE_FELT_CHAMFER + 0.016 * (2.0 - 1.41421356)
		var r_out := TABLE_FELT_RADIUS + 0.016

		var p_in := _build_rounded_octagon_points(h_in, c_in, r_in, 16)
		var p_out := _build_rounded_octagon_points(h_out, c_out, r_out, 16)
		var n := p_in.size()

		var mesh := ArrayMesh.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		var y0 := 0.015
		var y1 := 0.045

		for i in range(n):
			var j := (i + 1) % n
			var pi0 := p_in[i]; var pi1 := p_in[j]
			if pi0.y > 5.05 and pi1.y > 5.05:
				continue
			var po0 := p_out[i]; var po1 := p_out[j]
			var c0 := _neon_gradient_color(pi0, h_out)
			var c1 := _neon_gradient_color(pi1, h_out)

			var pm0 := pi0.lerp(po0, 0.5)
			var pm1 := pi1.lerp(po1, 0.5)
			var core := Color("#d6ffff")
			_add_colored_quad(st, Vector3(pi0.x, y1, pi0.y), Vector3(pi1.x, y1, pi1.y), Vector3(pm1.x, y1, pm1.y), Vector3(pm0.x, y1, pm0.y), c0, c1, core, core)
			_add_colored_quad(st, Vector3(pm0.x, y1, pm0.y), Vector3(pm1.x, y1, pm1.y), Vector3(po1.x, y1, po1.y), Vector3(po0.x, y1, po0.y), core, core, c1, c0)
			_add_colored_quad(
				st,
				Vector3(pi0.x, y0, pi0.y), Vector3(pi1.x, y0, pi1.y),
				Vector3(pi1.x, y1, pi1.y), Vector3(pi0.x, y1, pi0.y),
				c0 * 0.85, c1 * 0.85, c1, c0
			)

		st.generate_normals()
		st.commit(mesh)
		_shared_neon_mesh = mesh

	_neon_tube_mat = StandardMaterial3D.new()
	_neon_tube_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_neon_tube_mat.vertex_color_use_as_albedo = true
	_neon_tube_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_neon_tube_mat.albedo_color = Color(1.0, 1.0, 1.0)

	var mi := MeshInstance3D.new()
	_tube = mi
	mi.mesh = _shared_neon_mesh
	mi.material_override = _neon_tube_mat
	_world.add_child(mi)

func _add_colored_quad(
	st: SurfaceTool,
	v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	st.set_color(c0); st.add_vertex(v0)
	st.set_color(c2); st.add_vertex(v2)
	st.set_color(c1); st.add_vertex(v1)
	st.set_color(c0); st.add_vertex(v0)
	st.set_color(c3); st.add_vertex(v3)
	st.set_color(c2); st.add_vertex(v2)

func _add_uv_color_quad(
	st: SurfaceTool,
	v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3,
	uv0: Vector2, uv1: Vector2, uv2: Vector2, uv3: Vector2,
	c0: Color, c1: Color, c2: Color, c3: Color
) -> void:
	st.set_color(c0); st.set_uv(uv0); st.add_vertex(v0)
	st.set_color(c2); st.set_uv(uv2); st.add_vertex(v2)
	st.set_color(c1); st.set_uv(uv1); st.add_vertex(v1)
	st.set_color(c0); st.set_uv(uv0); st.add_vertex(v0)
	st.set_color(c3); st.set_uv(uv3); st.add_vertex(v3)
	st.set_color(c2); st.set_uv(uv2); st.add_vertex(v2)

func _build_table_geometry() -> void:
	# 1. Pre-baked 768x768 HD Art Deco octagonal emerald felt + cached 3D felt mesh
	if _shared_felt_mesh == null:
		var h_felt := TABLE_FELT_HALF + WOOD_CREST_OFFSET
		var c_felt := TABLE_FELT_CHAMFER + WOOD_CREST_OFFSET * (2.0 - 1.41421356)
		var r_felt := TABLE_FELT_RADIUS + WOOD_CREST_OFFSET
		var felt_pts := _build_rounded_octagon_points(h_felt, c_felt, r_felt, 16)
		var fn := felt_pts.size()
		var felt_mesh := ArrayMesh.new()
		var st_f := SurfaceTool.new()
		st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
		st_f.set_normal(Vector3.UP)
		var span := h_felt * 2.0
		for i in range(fn):
			var j := (i + 1) % fn
			var p0 := felt_pts[i]
			var p1 := felt_pts[j]
			st_f.set_uv(Vector2(0.5, 0.5)); st_f.add_vertex(Vector3(0.0, 0.0, 0.0))
			st_f.set_uv(Vector2(p0.x / span + 0.5, p0.y / span + 0.5)); st_f.add_vertex(Vector3(p0.x, 0.0, p0.y))
			st_f.set_uv(Vector2(p1.x / span + 0.5, p1.y / span + 0.5)); st_f.add_vertex(Vector3(p1.x, 0.0, p1.y))
		st_f.commit(felt_mesh)
		_shared_felt_mesh = felt_mesh

	if _shared_felt_mat == null:
		var felt_mat := StandardMaterial3D.new()
		felt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		felt_mat.albedo_texture = PREBAKED_FELT_TEX
		felt_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_shared_felt_mat = felt_mat

	var felt_inst := MeshInstance3D.new()
	felt_inst.mesh = _shared_felt_mesh
	felt_inst.material_override = _shared_felt_mat
	felt_inst.position = Vector3.ZERO
	_world.add_child(felt_inst)

	_build_rounded_wood_frame()
	_build_rounded_neon_tube()

	# 3. Parlor floor outside the octagonal table matching Art Deco backdrop
	if _shared_floor_mesh == null:
		var fm := BoxMesh.new()
		fm.size = Vector3(32.0, 0.1, 32.0)
		_shared_floor_mesh = fm
	if _shared_floor_mat == null:
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color("#1b1424")
		fmat.roughness = 0.96
		_shared_floor_mat = fmat
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = _shared_floor_mesh
	floor_mi.material_override = _shared_floor_mat
	floor_mi.position = Vector3(0.0, -0.45, 0.0)
	_world.add_child(floor_mi)
	_cloth = felt_inst
	_floor = floor_mi
	_bar_felt.shader = preload("res://src/ui/bar_felt.gdshader")
	_bar_felt.set_shader_parameter("felt",PREBAKED_FELT_TEX)
	_bar_felt.set_shader_parameter("foil",preload("res://src/ui/moon_wave.svg"))
	_switch_bar(true)

func _load_hd_tex(path: String) -> Texture2D:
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

func _build_compass_sheen(root: Control) -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var sheen := ColorRect.new()
	sheen.size = Vector2(1024, 1024)
	sheen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/compass_sheen.gdshader")
	sheen.material = mat
	sheen.hide()
	root.add_child(sheen)
	var timer := Timer.new()
	timer.one_shot = true
	root.add_child(timer)
	timer.timeout.connect(func():
		sheen.show()
		var tw := root.create_tween()
		tw.tween_method(func(value: float): mat.set_shader_parameter("sweep", value), -0.25, 1.25, 1.15)
		tw.tween_callback(func():
			sheen.hide()
			timer.start(rng.randf_range(14.0, 25.0))
		)
	)
	timer.start(rng.randf_range(7.0, 13.0))

func _build_compass_3d() -> void:
	# 1024x1024 HD Art Deco octagonal compass SubViewport
	_compass_vp = SubViewport.new()
	_compass_vp.size = Vector2i(1024, 1024)
	_compass_vp.transparent_bg = true
	_compass_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_compass_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	_world.add_child(_compass_vp)

	var root := Control.new()
	root.size = Vector2(1024, 1024)
	root.theme = I18n.get_theme()
	_compass_vp.add_child(root)

	var bg_tex := TextureRect.new()
	bg_tex.texture = _load_hd_tex("res://assets/ui/match/compass_hd.png")
	bg_tex.size = Vector2(1024, 1024)
	bg_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(bg_tex)
	_build_compass_sheen(root)

	var bar_cfgs := [
		Rect2(288, 780, 448, 16),
		Rect2(780, 288, 16, 448),
		Rect2(288, 228, 448, 16),
		Rect2(228, 288, 16, 448),
	]
	_compass_active_bars.clear()
	for s in range(4):
		var br := ColorRect.new()
		br.position = bar_cfgs[s].position
		br.size = bar_cfgs[s].size
		br.color = NeonStyle.NEON_AMBER
		br.visible = false
		root.add_child(br)
		_compass_active_bars.append(br)

	# 120px crisp amber Round Headline
	_compass_round_lbl = Label.new()
	_compass_round_lbl.position = Vector2(228, 292)
	_compass_round_lbl.size = Vector2(568, 152)
	_compass_round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_round_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_round_lbl.add_theme_font_size_override("font_size", 120)
	_compass_round_lbl.add_theme_color_override("font_color", NeonStyle.NEON_AMBER)
	_compass_round_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	_compass_round_lbl.add_theme_constant_override("shadow_offset_x", 5)
	_compass_round_lbl.add_theme_constant_override("shadow_offset_y", 5)
	root.add_child(_compass_round_lbl)

	# 72px honba & riichi count row
	_compass_honba_lbl = Label.new()
	_compass_honba_lbl.position = Vector2(228, 452)
	_compass_honba_lbl.size = Vector2(568, 80)
	_compass_honba_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_honba_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_honba_lbl.add_theme_font_size_override("font_size", 72)
	_compass_honba_lbl.add_theme_color_override("font_color", Color("#f4f5f9"))
	root.add_child(_compass_honba_lbl)

	# 96px remaining wall count
	_compass_rem_lbl = Label.new()
	_compass_rem_lbl.position = Vector2(228, 538)
	_compass_rem_lbl.size = Vector2(568, 120)
	_compass_rem_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_rem_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_compass_rem_lbl.add_theme_font_size_override("font_size", 96)
	_compass_rem_lbl.add_theme_color_override("font_color", NeonStyle.NEON_CYAN)
	_compass_rem_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	_compass_rem_lbl.add_theme_constant_override("shadow_offset_x", 4)
	_compass_rem_lbl.add_theme_constant_override("shadow_offset_y", 4)
	root.add_child(_compass_rem_lbl)

	# 96px score readouts centered in the 4 wells; seat 2 (top) is rotated 180 degrees to face opposite seat.
	var score_cfgs := [
		{"center": Vector2(512, 878), "rot": 0.0},
		{"center": Vector2(876, 512), "rot": -90.0},
		{"center": Vector2(512, 144), "rot": 180.0},
		{"center": Vector2(148, 512), "rot": 90.0},
	]
	_compass_score_lbls.clear()
	for s in range(4):
		var sc: Dictionary = score_cfgs[s]
		var lbl := Label.new()
		lbl.size = Vector2(544, 120)
		lbl.pivot_offset = lbl.size * 0.5
		var score_center: Vector2 = sc["center"]
		lbl.position = score_center - lbl.pivot_offset
		lbl.rotation_degrees = sc["rot"]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 96)
		lbl.add_theme_color_override("font_color", Color("#f6f9ff"))
		lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
		lbl.add_theme_constant_override("shadow_offset_x", 4)
		lbl.add_theme_constant_override("shadow_offset_y", 4)
		root.add_child(lbl)
		_compass_score_lbls.append(lbl)

	var arrow_cfgs := [
		{"pos": Vector2(480, 654), "txt": "▼"},
		{"pos": Vector2(738, 484), "txt": "▶"},
		{"pos": Vector2(480, 242), "txt": "▲"},
		{"pos": Vector2(222, 484), "txt": "◀"},
	]
	_compass_arrows.clear()
	for s in range(4):
		var ac: Dictionary = arrow_cfgs[s]
		var al := Label.new()
		al.text = ac["txt"]
		al.position = ac["pos"]
		al.size = Vector2(64, 60)
		al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		al.add_theme_font_size_override("font_size", 48)
		al.add_theme_color_override("font_color", NeonStyle.NEON_AMBER)
		al.visible = false
		root.add_child(al)
		_compass_arrows.append(al)

	# 3D Rounded Octagonal Compass Plinth + Octagonal Top Display Mesh
	var p_outer := _build_rounded_octagon_points(COMPASS_HALF + 0.03, COMPASS_CHAMFER + 0.03 * (2.0 - 1.41421356), COMPASS_RADIUS + 0.03, 12)
	var p_top := _build_rounded_octagon_points(COMPASS_HALF, COMPASS_CHAMFER, COMPASS_RADIUS, 12)
	var pn := p_outer.size()

	var plinth_mesh := ArrayMesh.new()
	var st_p := SurfaceTool.new()
	st_p.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(pn):
		var j := (i + 1) % pn
		var po0 := p_outer[i]; var po1 := p_outer[j]
		var pt0 := p_top[i];   var pt1 := p_top[j]
		_add_colored_quad(
			st_p,
			Vector3(pt0.x, 0.072, pt0.y), Vector3(pt1.x, 0.072, pt1.y),
			Vector3(po1.x, 0.000, po1.y), Vector3(po0.x, 0.000, po0.y),
			Color("#52647c"), Color("#52647c"), Color("#081522"), Color("#081522")
		)
	st_p.generate_normals()
	st_p.commit(plinth_mesh)

	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.vertex_color_use_as_albedo = true
	plinth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	plinth_mat.roughness = 0.45
	var plinth_mi := MeshInstance3D.new()
	plinth_mi.mesh = plinth_mesh
	plinth_mi.material_override = plinth_mat
	_world.add_child(plinth_mi)

	var top_mesh := ArrayMesh.new()
	var st_t := SurfaceTool.new()
	st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_t.set_normal(Vector3.UP)
	var cspan := COMPASS_HALF * 2.0
	for i in range(pn):
		var j := (i + 1) % pn
		var pt0 := p_top[i]; var pt1 := p_top[j]
		st_t.set_uv(Vector2(0.5, 0.5)); st_t.add_vertex(Vector3(0.0, 0.074, 0.0))
		st_t.set_uv(Vector2(pt0.x / cspan + 0.5, pt0.y / cspan + 0.5)); st_t.add_vertex(Vector3(pt0.x, 0.074, pt0.y))
		st_t.set_uv(Vector2(pt1.x / cspan + 0.5, pt1.y / cspan + 0.5)); st_t.add_vertex(Vector3(pt1.x, 0.074, pt1.y))
	st_t.commit(top_mesh)

	var qmat := StandardMaterial3D.new()
	qmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qmat.albedo_texture = _compass_vp.get_texture()
	qmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var qmi := MeshInstance3D.new()
	qmi.mesh = top_mesh
	qmi.material_override = qmat
	_world.add_child(qmi)

	var stick_mesh := BoxMesh.new(); stick_mesh.size = Vector3(1.06, 0.060, 0.095)
	var stick_mat := StandardMaterial3D.new(); stick_mat.albedo_color = Color("#f5f0e2"); stick_mat.roughness = 0.34
	var dot_mesh := BoxMesh.new(); dot_mesh.size = Vector3(0.12, 0.070, 0.065)
	var dot_mat := StandardMaterial3D.new(); dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dot_mat.albedo_color = Color("#e82c3c")

	var stick_cfgs := [
		{"pos": Vector3(0.0, 0.095, 1.27), "rot_y": 0.0},
		{"pos": Vector3(1.27, 0.095, 0.0), "rot_y": 90.0},
		{"pos": Vector3(0.0, 0.095, -1.27), "rot_y": 0.0},
		{"pos": Vector3(-1.27, 0.095, 0.0), "rot_y": 90.0},
	]
	_compass_riichi_sticks.clear()
	for s in range(4):
		var sc: Dictionary = stick_cfgs[s]
		var smi := MeshInstance3D.new(); smi.mesh = stick_mesh; smi.material_override = stick_mat
		smi.position = sc["pos"]; smi.rotation_degrees = Vector3(0.0, sc["rot_y"], 0.0); smi.visible = false
		var dmi := MeshInstance3D.new(); dmi.mesh = dot_mesh; dmi.material_override = dot_mat
		smi.add_child(dmi)
		_world.add_child(smi)
		smi.set_meta("rest", smi.position)
		_compass_riichi_sticks.append(smi)

func _add_side_band(st: SurfaceTool, p_hi: Array[Vector2], p_lo: Array[Vector2], y_hi: float, y_lo: float, v_hi: float, v_lo: float) -> void:
	var n := p_hi.size()
	for i in range(n):
		var j := (i + 1) % n
		var u0 := float(i) / float(n)
		var u1 := float(i + 1) / float(n)
		var v0 := Vector3(p_hi[j].x, y_hi, p_hi[j].y)
		var v1 := Vector3(p_hi[i].x, y_hi, p_hi[i].y)
		var v2 := Vector3(p_lo[i].x, y_lo, p_lo[i].y)
		var v3 := Vector3(p_lo[j].x, y_lo, p_lo[j].y)
		st.set_uv(Vector2(u1, v_hi)); st.add_vertex(v0)
		st.set_uv(Vector2(u0, v_hi)); st.add_vertex(v1)
		st.set_uv(Vector2(u0, v_lo)); st.add_vertex(v2)
		st.set_uv(Vector2(u1, v_hi)); st.add_vertex(v0)
		st.set_uv(Vector2(u0, v_lo)); st.add_vertex(v2)
		st.set_uv(Vector2(u1, v_lo)); st.add_vertex(v3)

func _build_tile_block_mesh(w: float, h: float, d: float) -> ArrayMesh:
	# Smooth rounded-4-corner HD 3D mahjong tile mesh with tactile top & bottom chamfers
	var hw := w * 0.5
	var hh := h * 0.5
	var hd := d * 0.5
	var split_y := -hh + h * 0.36
	var bev := 0.015
	var bev_y := 0.019

	var p_in := _build_rounded_rect_points(hw - bev, hd - bev, TILE_CORNER_R - bev, 8)
	var p_out := _build_rounded_rect_points(hw, hd, TILE_CORNER_R, 8)
	var n := p_in.size()

	var mesh := ArrayMesh.new()

	# Surface 0: Rounded top ivory face
	var st0 := SurfaceTool.new()
	st0.begin(Mesh.PRIMITIVE_TRIANGLES)
	st0.set_normal(Vector3.UP)
	for i in range(n):
		var j := (i + 1) % n
		var pi := p_in[i]; var pj := p_in[j]
		st0.set_uv(Vector2(0.5, 0.5)); st0.add_vertex(Vector3(0.0, hh, 0.0))
		st0.set_uv(Vector2((pi.x + hw) / w, (pi.y + hd) / d)); st0.add_vertex(Vector3(pi.x, hh, pi.y))
		st0.set_uv(Vector2((pj.x + hw) / w, (pj.y + hd) / d)); st0.add_vertex(Vector3(pj.x, hh, pj.y))
	st0.commit(mesh)

	# Surface 1: Upper ivory bevel & upper sidewall
	var st1 := SurfaceTool.new()
	st1.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_side_band(st1, p_in, p_out, hh, hh - bev_y, 0.0, 0.25)
	_add_side_band(st1, p_out, p_out, hh - bev_y, split_y, 0.25, 0.85)
	st1.generate_normals()
	st1.commit(mesh)

	# Surface 2: Lower colored sidewall & bottom bevel
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_side_band(st2, p_out, p_out, split_y, -hh + bev_y, 0.15, 0.80)
	_add_side_band(st2, p_out, p_in, -hh + bev_y, -hh, 0.80, 1.0)
	st2.generate_normals()
	st2.commit(mesh)

	# Surface 3: Rounded bottom back face
	var st3 := SurfaceTool.new()
	st3.begin(Mesh.PRIMITIVE_TRIANGLES)
	st3.set_normal(Vector3.DOWN)
	for i in range(n):
		var j := (i + 1) % n
		var pi := p_in[i]; var pj := p_in[j]
		st3.set_uv(Vector2(0.5, 0.5)); st3.add_vertex(Vector3(0.0, -hh, 0.0))
		st3.set_uv(Vector2((pj.x + hw) / w, (-pj.y + hd) / d)); st3.add_vertex(Vector3(pj.x, -hh, pj.y))
		st3.set_uv(Vector2((pi.x + hw) / w, (-pi.y + hd) / d)); st3.add_vertex(Vector3(pi.x, -hh, pi.y))
	st3.commit(mesh)

	return mesh

func _build_highlight_collar_mesh(ow: float, od: float, rim: float) -> ArrayMesh:
	var hw := ow * 0.5
	var hd := od * 0.5
	var r_out := TILE_CORNER_R + 0.025
	var r_in := maxf(0.012, r_out - rim)
	var p_out := _build_rounded_rect_points(hw, hd, r_out, 8)
	var p_in := _build_rounded_rect_points(hw - rim, hd - rim, r_in, 8)
	var n := p_out.size()

	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in range(n):
		var j := (i + 1) % n
		var po0 := p_out[i]; var po1 := p_out[j]
		var pi0 := p_in[i];  var pi1 := p_in[j]
		_add_uv_quad(
			st,
			Vector3(po0.x, 0.0, po0.y),
			Vector3(po1.x, 0.0, po1.y),
			Vector3(pi1.x, 0.0, pi1.y),
			Vector3(pi0.x, 0.0, pi0.y),
			Vector3.UP
		)
	st.commit(mesh)
	return mesh

func _add_uv_quad(st: SurfaceTool, v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(v1)
	st.set_uv(Vector2(1, 1)); st.add_vertex(v2)
	st.set_uv(Vector2(0, 0)); st.add_vertex(v0)
	st.set_uv(Vector2(1, 1)); st.add_vertex(v2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(v3)

func _spawn_tile_3d(
	parent: Node3D,
	code: String,
	pos: Vector3,
	rot_deg: Vector3,
	is_last: bool = false,
	add_shadow: bool = true,
	scale_vec: Vector3 = Vector3.ONE,
	is_tsumogiri: bool = false
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _tile_mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.scale = scale_vec
	var rim_mat := _mat_ivory
	if code == "back":
		mi.set_surface_override_material(0, _mat_ivory)
	else:
		mi.set_surface_override_material(0, _get_face_mat(code, is_last, is_tsumogiri))
		if is_last and is_tsumogiri:
			rim_mat = _mat_ivory_last_tsumogiri
		elif is_last:
			rim_mat = _mat_ivory_last
		elif is_tsumogiri:
			rim_mat = _mat_ivory_tsumogiri
	mi.set_surface_override_material(1, rim_mat)
	mi.set_surface_override_material(2, _mat_jade_side)
	mi.set_surface_override_material(3, _mat_jade_back)
	parent.add_child(mi)

	if add_shadow:
		_spawn_soft_shadow_rect(
			parent,
			Vector2(pos.x, pos.z),
			TILE_W * scale_vec.x * 1.04,
			TILE_D * scale_vec.z * 1.04,
			rot_deg.y
		)
	return mi

func _spawn_soft_shadow_rect(
	parent: Node3D,
	center_xz: Vector2,
	core_w: float,
	core_d: float,
	rot_y_deg: float,
	offset_xz: Vector2 = Vector2(0.038, 0.046)
) -> void:
	const BLUR_W := 0.055
	var smi := MeshInstance3D.new()
	smi.mesh = _shadow_unit_quad
	smi.material_override = _mat_shadow
	smi.position = Vector3(center_xz.x + offset_xz.x, 0.006, center_xz.y + offset_xz.y)
	smi.rotation_degrees = Vector3(-90.0, rot_y_deg, 0.0)
	smi.scale = Vector3(core_w + BLUR_W * 2.0, core_d + BLUR_W * 2.0, 1.0)
	parent.add_child(smi)

func sync_from_state(state: Dictionary) -> void:
	if _compass_vp == null:
		return

	var pcount: int = int(state.get("player_count", 4))
	var aka: bool = bool(state.get("aka_dora_enabled", true))

	if _compass_vp.get_child_count() > 0:
		(_compass_vp.get_child(0) as Control).theme = I18n.get_theme()
	_compass_round_lbl.text = str(state.get("round_title", ""))
	var wall_rem: int = int(state.get("wall_remaining", 70))
	_compass_rem_lbl.text = I18n.t("match_compass_wall", {"n": wall_rem})
	var honba: int = int(state.get("honba", 0))
	var rpool: int = int(state.get("riichi_sticks", 0))
	var count_text := I18n.t("match_compass_counts", {"h": honba, "r": rpool})
	var count_font := I18n.get_font()
	var count_size := 72
	if count_font != null and count_font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, count_size).x > 528.0:
		count_text = count_text.replace(" · ", "·")
		if count_font.get_string_size(count_text, HORIZONTAL_ALIGNMENT_LEFT, -1, count_size).x > 528.0:
			count_size = 48
	_compass_honba_lbl.add_theme_font_size_override("font_size", count_size)
	_compass_honba_lbl.text = count_text

	var scores: Array = state.get("scores", [25000, 25000, 25000, 25000])
	var is_riichi: Array = state.get("is_riichi", [false, false, false, false])
	var turn_vs: int = int(state.get("turn_visual_seat", 0))
	var any_r := false
	for vs in range(4):
		var active_slot := (pcount == 4) or (pcount == 3 and vs != 2) or (pcount == 2 and (vs == 0 or vs == 2))
		_compass_score_lbls[vs].visible = active_slot
		if active_slot:
			_compass_score_lbls[vs].text = str(int(scores[vs]))
			_compass_score_lbls[vs].add_theme_color_override("font_color", NeonStyle.NEON_AMBER if vs == turn_vs else Color("#f6f9ff"))
		var is_turn := active_slot and (vs == turn_vs)
		_compass_arrows[vs].visible = is_turn
		_compass_active_bars[vs].visible = is_turn
		var r_on := active_slot and bool(is_riichi[vs])
		var r_stick := _compass_riichi_sticks[vs]
		if not r_on and r_stick.has_meta("push"):
			var push: Tween = r_stick.get_meta("push")
			push.kill()
			r_stick.remove_meta("push")
		if not r_stick.has_meta("push"):
			r_stick.visible = r_on
			r_stick.position = r_stick.get_meta("rest")
		_prev_riichi[vs] = r_on
		if r_on:
			any_r = true
	_riichi_pulse = any_r

	_highlightable_tiles.clear()
	_rebuild_walls(wall_rem, pcount)
	_rebuild_opponent_hands(
		state.get("opp_hand_counts", [13, 13, 13, 13]),
		pcount,
		state.get("opp_hands", []),
		aka,
		int(state.get("drawn_visual_seat", -1)),
		int(state.get("drawn_tile_id", -1)),
		bool(state.get("read_ally", false)),
		float(state.get("ally_left", -3.52))
	)
	_rebuild_rivers(
		state.get("discards", [[], [], [], []]),
		int(state.get("last_discard_visual_seat", -1)),
		int(state.get("last_discard_tile_id", -1)),
		aka,
		pcount
	)
	_rebuild_melds(state.get("melds", [[], [], [], []]), aka, pcount)

	if _current_hl_type >= 0:
		highlight_tile_type(_current_hl_type)
	else:
		_clear_node3d(_hl_collar_root)

func _clear_node3d(n: Node3D) -> void:
	for c in n.get_children():
		c.queue_free()

func _rebuild_walls(_wall_rem: int, _pcount: int) -> void:
	_clear_node3d(_wall_root)

func _rebuild_opponent_hands(counts: Array, pcount: int, opp_hands: Array = [], aka: bool = true, drawn_vs: int = -1, drawn_tid: int = -1, read_ally: bool = false, ally_left: float = -3.52) -> void:
	_clear_node3d(_opp_hand_root)
	var svec := Vector3(0.96, 0.96, 0.96)
	var step := TILE_W * 0.96 + 0.002
	var stand_y := TILE_D * 0.48
	var sh_depth := TILE_D * 0.96 * 1.04

	var slots := [2] if pcount == 2 else ([1, 3] if pcount == 3 else [1, 2, 3])
	for vs in slots:
		var open_ids: Array = opp_hands[vs] if vs < opp_hands.size() and typeof(opp_hands[vs]) == TYPE_ARRAY else []
		if not open_ids.is_empty():
			# Only the already-visible partner in a four-player team match.
			var ally: bool = read_ally and pcount == 4 and vs == 2
			var factor := 1.14 if ally else 0.90
			var open_scale := Vector3.ONE * factor
			var open_step := TILE_W * factor + 0.002
			var open_gap := 0.19 if ally else 0.14
			var open_y := TILE_H * factor * 0.5 + 0.005
			var top_z := -4.33 if ally else -4.62
			var ordered: Array[int] = []
			var has_drawn: bool = false
			var skipped_d := false
			if drawn_vs == vs and drawn_tid == -2 and not open_ids.is_empty():
				for tid in open_ids:
					ordered.append(int(tid))
				has_drawn = true
				skipped_d = true
			else:
				has_drawn = drawn_vs == vs and drawn_tid >= 0 and open_ids.has(drawn_tid)
				for tid in open_ids:
					var ti := int(tid)
					if has_drawn and ti == drawn_tid and not skipped_d:
						skipped_d = true
						continue
					ordered.append(ti)
				if has_drawn and skipped_d:
					ordered.append(drawn_tid)
			var total_w := float(ordered.size() - 1) * open_step + (open_gap if (has_drawn and skipped_d and ordered.size() > 1) else 0.0)
			var half_span := total_w * 0.5
			var sh_w := total_w + TILE_W * factor * 1.04
			var sh_d := TILE_D * factor * 1.04
			var center_x := maxf(0.0, ally_left + sh_w * .5) if ally else 0.0
			if vs == 2:
				_spawn_soft_shadow_rect(_opp_hand_root, Vector2(center_x, top_z), sh_w, sh_d, 0.0)
			elif vs == 3:
				_spawn_soft_shadow_rect(_opp_hand_root, Vector2(-4.66, 0.0), sh_w, sh_d, 90.0)
			else:
				_spawn_soft_shadow_rect(_opp_hand_root, Vector2(4.66, 0.0), sh_w, sh_d, -90.0)
			for i in range(ordered.size()):
				var tid := ordered[i]
				var along := -half_span + float(i) * open_step + (open_gap if (has_drawn and skipped_d and i == ordered.size() - 1) else 0.0)
				var pos := Vector3.ZERO
				var rot := Vector3.ZERO
				if vs == 2:
					pos = Vector3(center_x + (along if ally else -along), open_y, top_z)
					rot = Vector3.ZERO if ally else Vector3(0.0, 180.0, 0.0)
				elif vs == 3:
					pos = Vector3(-4.66, open_y, along)
					rot = Vector3(0.0, -90.0, 0.0)
				else:
					pos = Vector3(4.66, open_y, -along)
					rot = Vector3(0.0, 90.0, 0.0)
				var is_concealed := (tid < 0)
				if is_concealed:
					rot.z = 180.0
				var code := "back" if is_concealed else MahjongTile.code_of(tid, aka)
				var mi := _spawn_tile_3d(_opp_hand_root, code, pos, rot, false, false, open_scale)
				if not is_concealed:
					_highlightable_tiles.append({
						"mesh": mi,
						"tile_type": tid >> 2,
						"code": code,
						"base_y": open_y,
						"rot_y": rot.y,
						"scale": open_scale,
						"is_last": false,
					})
			continue

		var cnt: int = int(counts[vs]) if vs < counts.size() else 0
		if cnt <= 0:
			continue
		var span := float(cnt - 1) * step + TILE_W * 0.96 * 1.04
		var start_off := -(float(cnt - 1) * step) * 0.5
		if vs == 2:
			_spawn_soft_shadow_rect(_opp_hand_root, Vector2(0.0, -4.55), span, sh_depth, 0.0)
			for i in range(cnt):
				_spawn_tile_3d(_opp_hand_root, "back", Vector3(start_off + float(i) * step, stand_y, -4.55), Vector3(-90.0, 0.0, 0.0), false, false, svec)
		elif vs == 3:
			_spawn_soft_shadow_rect(_opp_hand_root, Vector2(-4.58, 0.0), span, sh_depth, 90.0)
			for i in range(cnt):
				_spawn_tile_3d(_opp_hand_root, "back", Vector3(-4.58, stand_y, start_off + float(i) * step), Vector3(-90.0, 90.0, 0.0), false, false, svec)
		else:
			_spawn_soft_shadow_rect(_opp_hand_root, Vector2(4.58, 0.0), span, sh_depth, -90.0)
			for i in range(cnt):
				_spawn_tile_3d(_opp_hand_root, "back", Vector3(4.58, stand_y, start_off + float(i) * step), Vector3(-90.0, -90.0, 0.0), false, false, svec)

func _rebuild_rivers(discards_by_vs: Array, last_vs: int, last_tid: int, aka: bool, pcount: int) -> void:
	_clear_node3d(_river_strips)
	var stale := _river_tiles
	_river_tiles = {}
	_landing = null
	_landing_shadow = null
	var base_y := TILE_H * 0.5 + 0.005
	var col_step := TILE_W + 0.002
	var row_step := TILE_D + 0.002
	var river_half := col_step * 2.5
	var riichi_extra := (TILE_D - TILE_W) * 0.5

	for vs in range(4):
		if (pcount == 3 and vs == 2) or (pcount == 2 and (vs == 1 or vs == 3)):
			continue
		var riv: Array = discards_by_vs[vs]
		var layout_entries := Table3DView.compute_river_layout(riv)
		var row_offsets: Dictionary = {}
		# Group contiguous non-riichi tiles per row into seamless compact shadow strips (zero overlap blotches!)
		var row_runs: Dictionary = {} # row -> Array[Array[Vector2]] of tile XZ centers

		for d in layout_entries:
			var row: int = int(d["row"])
			var col: int = int(d["col"])
			var tid: int = int(d["tile_id"])
			var is_r: bool = bool(d["is_riichi"])
			var is_tsumogiri: bool = bool(d["is_tsumogiri"])
			var code := MahjongTile.code_of(tid, aka)
			var is_last := (vs == last_vs and tid == last_tid)

			var extra_before: float = float(row_offsets.get(row, 0.0))
			var along: float = float(col) * col_step + extra_before + (riichi_extra if is_r else 0.0)
			var out_dist: float = 1.72 + float(row) * row_step
			if is_r:
				row_offsets[row] = extra_before + (TILE_D - TILE_W)

			var pos := Vector3.ZERO
			var rot_y := 0.0
			match vs:
				0:
					pos = Vector3(-river_half + along, base_y, out_dist)
					rot_y = -90.0 if is_r else 0.0
				1:
					pos = Vector3(out_dist, base_y, river_half - along)
					rot_y = 0.0 if is_r else 90.0
				2:
					pos = Vector3(river_half - along, base_y, -out_dist)
					rot_y = 90.0 if is_r else 180.0
				3:
					pos = Vector3(-out_dist, base_y, -river_half + along)
					rot_y = 180.0 if is_r else -90.0

			# Only invalidate changed slots, including the previous last-tile tint.
			var key := [vs, tid, row, col, code, is_last, is_r, is_tsumogiri, pos]
			var holder: Node3D = stale.get(key)
			if holder == null:
				holder = Node3D.new()
				_river_root.add_child(holder)
				_spawn_tile_3d(holder, code, pos, Vector3(0, rot_y, 0), is_last, is_r or is_last, Vector3.ONE, is_tsumogiri)
			else:
				stale.erase(key)
			_river_tiles[key] = holder
			var mi := holder.get_child(0) as MeshInstance3D
			if not mi.has_meta("airborne"):
				mi.position = pos
			if is_last:
				_landing = mi
				_landing_shadow = holder.get_child(1) as MeshInstance3D
			if not is_r and not is_last:
				if not row_runs.has(row):
					row_runs[row] = [[]]
				var runs_arr: Array = row_runs[row]
				runs_arr[runs_arr.size() - 1].append(Vector2(pos.x, pos.z))
			else:
				if row_runs.has(row):
					row_runs[row].append([])

			_highlightable_tiles.append({
				"mesh": mi,
				"tile_type": tid >> 2,
				"code": code,
				"base_y": base_y,
				"rot_y": rot_y,
				"scale": Vector3.ONE,
				"is_last": is_last,
			})

		var strip_rot_y := 0.0 if (vs == 0 or vs == 2) else 90.0
		for row_key in row_runs.keys():
			for run in row_runs[row_key]:
				if run.is_empty():
					continue
				var p_first: Vector2 = run[0]
				var p_last: Vector2 = run[run.size() - 1]
				var mid := (p_first + p_last) * 0.5
				var span := p_first.distance_to(p_last) + TILE_W * 1.04
				_spawn_soft_shadow_rect(_river_strips, mid, span, TILE_D * 1.04, strip_rot_y)

	for holder in stale.values():
		holder.visible = false
		holder.queue_free()


func _rebuild_melds(melds_by_vs: Array, aka: bool, pcount: int) -> void:
	_meld_aka = aka
	var stale := _meld_tiles
	_meld_tiles = {}
	var base_y := TILE_H * 0.5 + 0.005
	var mscale := Vector3(0.90, 0.90, 0.90)
	var tw := TILE_W * 0.90
	var td := TILE_D * 0.90

	for vs in range(4):
		if (pcount == 3 and vs == 2) or (pcount == 2 and (vs == 1 or vs == 3)):
			continue
		var mlist: Array = melds_by_vs[vs]
		if mlist.is_empty():
			continue

		var cursor := 0.0
		for m in mlist:
			var placement := Table3DView.compute_meld_placement(m, pcount)
			var side_center_offset := 0.0
			for e in placement:
				var tid := int(e["tile_id"])
				var is_ankan_back := bool(e["back"])
				var code := "back" if is_ankan_back else MahjongTile.code_of(tid, aka)
				var is_side := bool(e["side"])
				var is_added_kan := bool(e["added"])

				var step_len := td if is_side else tw
				var center_offset := cursor + step_len * 0.5
				if is_side:
					side_center_offset = center_offset
				if is_added_kan:
					center_offset = side_center_offset
				else:
					cursor += step_len + 0.002

				var pos := Vector3.ZERO
				var rot := Vector3.ZERO
				match vs:
					0:
						var x := 4.18 - center_offset
						var z := 4.24 - (tw * 0.95 if is_added_kan else 0.0)
						pos = Vector3(x, base_y, z)
						rot = Vector3(0.0, -90.0 if (is_side or is_added_kan) else 0.0, 180.0 if is_ankan_back else 0.0)
					1:
						var x := 4.02 - (tw * 0.95 if is_added_kan else 0.0)
						var z := -4.15 + center_offset
						pos = Vector3(x, base_y, z)
						rot = Vector3(0.0, 0.0 if (is_side or is_added_kan) else 90.0, 180.0 if is_ankan_back else 0.0)
					2:
						var x := -4.45 + center_offset
						var z := -3.95 + (tw * 0.95 if is_added_kan else 0.0)
						pos = Vector3(x, base_y, z)
						rot = Vector3(0.0, 90.0 if (is_side or is_added_kan) else 180.0, 180.0 if is_ankan_back else 0.0)
					3:
						var x := -4.02 + (tw * 0.95 if is_added_kan else 0.0)
						var z := 3.55 - center_offset
						pos = Vector3(x, base_y, z)
						rot = Vector3(0.0, 180.0 if (is_side or is_added_kan) else -90.0, 180.0 if is_ankan_back else 0.0)

				var key := [vs, tid, code, pos, rot]
				var holder: Node3D = stale.get(key)
				if holder == null:
					holder = Node3D.new()
					holder.set_meta("called", is_side)
					holder.set_meta("back", is_ankan_back)
					_meld_root.add_child(holder)
					_spawn_tile_3d(holder, code, pos, rot, false, true, mscale)
				else:
					stale.erase(key)
				_meld_tiles[key] = holder
				var mi := holder.get_child(0) as MeshInstance3D
				if not mi.has_meta("airborne"):
					mi.position = pos
				if not is_ankan_back:
					_highlightable_tiles.append({
						"mesh": mi,
						"tile_type": tid >> 2,
						"code": code,
						"base_y": base_y,
						"rot_y": rot.y,
						"scale": mscale,
						"is_last": false,
					})
			cursor += 0.16

	for holder in stale.values():
		holder.visible = false
		holder.queue_free()

func highlight_tile_type(tile_type: int) -> void:
	_current_hl_type = tile_type
	_clear_node3d(_hl_collar_root)
	for entry in _highlightable_tiles:
		var mi: MeshInstance3D = entry["mesh"]
		if not is_instance_valid(mi) or mi.has_meta("airborne"):
			continue
		var matched: bool = (tile_type >= 0 and int(entry["tile_type"]) == tile_type)
		mi.position.y = float(entry["base_y"]) + (0.045 if matched else 0.0)
		if matched:
			var collar := MeshInstance3D.new()
			collar.mesh = _hl_collar_mesh
			collar.material_override = _mat_hl_collar
			var svec: Vector3 = entry["scale"]
			collar.scale = svec
			collar.position = Vector3(mi.position.x, mi.position.y + TILE_H * svec.y * 0.5 + 0.006, mi.position.z)
			collar.rotation_degrees = Vector3(0.0, float(entry["rot_y"]), 0.0)
			_hl_collar_root.add_child(collar)
