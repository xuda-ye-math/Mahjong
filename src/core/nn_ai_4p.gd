class_name NnAi4P
extends RefCounted
## Pure-GDScript Vector4-SIMD 4-Player Neural Network Riichi Mahjong AI (MJNN v2).
## Teacher-Student distilled from a 1.80M-param MixerResNet trained on 33.6M augmented
## Tenhou Phoenix & Mahjong Soul Throne positions (76.10% Top-1, 76.97% DefAcc, 82.3% Riichi F1, 77.6% Claim F1).
## Runs folded float16 StudentDiscardNet (460K params) + StudentClaimNet (139K params)
## at ~159M MACs/s via native Godot PackedVector4Array.dot() with zero external DLLs.

const DEFAULT_WEIGHTS_PATH := "res://assets/ai/mahjong_nn_4p.bin"
const LITE_WEIGHTS_PATH := "res://assets/ai/mahjong_nn_4p_lite.bin"

const TIER_WEIGHTS_PATHS := {
	"master": DEFAULT_WEIGHTS_PATH,
	"hard": LITE_WEIGHTS_PATH,
}

# Softmax sampling temperature per tier (0.0 = strict argmax; >0 = human-like top-candidate sampling)
static var tier_temperatures: Dictionary = {
	"master": 0.0,
	"hard": 1.15,
}

static func _pick_logit_index(scores: Array, ids: Array, temp: float, rng: RandomNumberGenerator, max_gap: float = 1.8) -> int:
	var best_pos := 0
	var best_v: float = float(scores[0])
	for i in range(1, scores.size()):
		if float(scores[i]) > best_v:
			best_v = float(scores[i])
			best_pos = i
	if temp <= 0.01 or scores.size() <= 1:
		return int(ids[best_pos])
	var weights: Array[float] = []
	var cand_ids: Array[int] = []
	var w_sum := 0.0
	var inv_t := 1.0 / temp
	for i in range(scores.size()):
		var diff: float = best_v - float(scores[i])
		if diff <= max_gap:
			var w := exp(-diff * inv_t)
			weights.append(w)
			cand_ids.append(int(ids[i]))
			w_sum += w
	if cand_ids.size() <= 1 or w_sum <= 0.0:
		return int(ids[best_pos])
	var r := rng.randf() * w_sum
	var acc := 0.0
	for i in range(weights.size()):
		acc += weights[i]
		if r <= acc:
			return cand_ids[i]
	return cand_ids[cand_ids.size() - 1]

# Loaded model bundles keyed by tier ("master", "hard", or custom benchmark slot)
static var _models: Dictionary = {}
static var _load_attempted: Dictionary = {}
static var _buf_max_H: int = 0
static var _async_mutex := Mutex.new()
static var _async_threads: Dictionary = {}
static var _async_pending: Dictionary = {}

# Pre-allocated scratch buffers (zero per-turn heap allocations; shared across tiers)
static var _x_a := PackedFloat32Array()
static var _x_b := PackedFloat32Array()
static var _x_v4 := PackedVector4Array()
static var _h_v4 := PackedVector4Array()
static var _h_tmp := PackedFloat32Array()
static var _gm := PackedFloat32Array()
static var _gx := PackedFloat32Array()
static var _g_cat_v4 := PackedVector4Array()
static var _g_ctx := PackedFloat32Array()
static var _tf_v4 := PackedVector4Array()
static var _gf_v4 := PackedVector4Array()

static func _ensure_scratch_buffers(max_H: int) -> void:
	if max_H > _buf_max_H:
		_buf_max_H = max_H
		_x_a.resize(34 * max_H)
		_x_b.resize(34 * max_H)
		_x_v4.resize(34 * (max_H / 4))
		_h_v4.resize(34 * (max_H / 4))
		_h_tmp.resize(max_H)
		_gm.resize(max_H)
		_gx.resize(max_H)
		_g_cat_v4.resize((2 * max_H) / 4)
		_g_ctx.resize(max_H)
		_tf_v4.resize(34 * 16)
		_gf_v4.resize(12)

static func _commit_decoded(tier: String, decoded: Dictionary) -> bool:
	_load_attempted[tier] = true
	if not bool(decoded.get("ok", false)):
		return false
	_models[tier] = {
		"disc": decoded["disc"], "disc_cfg": decoded["disc_cfg"],
		"claim": decoded["claim"], "claim_cfg": decoded["claim_cfg"],
	}
	_ensure_scratch_buffers(int(decoded.get("max_H", 0)))
	return true

static func _worker_load(bin_path: String, tier: String) -> void:
	var res := _decode_weights_pure(bin_path)
	_async_mutex.lock()
	_async_pending[tier] = res
	_async_mutex.unlock()

static func preload_async(tier: String = "master") -> void:
	if _models.has(tier) or _load_attempted.has(tier):
		return
	var path: String = str(TIER_WEIGHTS_PATHS.get(tier, DEFAULT_WEIGHTS_PATH))
	_async_mutex.lock()
	if _async_threads.has(tier) or _async_pending.has(tier):
		_async_mutex.unlock()
		return
	var thr := Thread.new()
	_async_threads[tier] = thr
	_async_mutex.unlock()
	if thr.start(_worker_load.bind(path, tier)) != OK:
		_async_mutex.lock()
		_async_threads.erase(tier)
		_async_mutex.unlock()
		load_weights(path, tier)

static func poll_async(tier: String = "master") -> bool:
	_async_mutex.lock()
	var has_res := _async_pending.has(tier)
	var res: Dictionary = _async_pending.get(tier, {}) if has_res else {}
	var thr: Thread = null
	if has_res:
		_async_pending.erase(tier)
		if _async_threads.has(tier):
			thr = _async_threads[tier]
			_async_threads.erase(tier)
	_async_mutex.unlock()
	if has_res:
		if thr != null:
			thr.wait_to_finish()
		return _commit_decoded(tier, res)
	return _models.has(tier)

static func shutdown_async() -> void:
	_async_mutex.lock()
	var threads: Array = _async_threads.values()
	_async_threads.clear()
	_async_pending.clear()
	_async_mutex.unlock()
	for thr in threads:
		if thr is Thread:
			(thr as Thread).wait_to_finish()

static func is_ready(tier: String = "master") -> bool:
	if _models.has(tier):
		return true
	poll_async(tier)
	if _models.has(tier):
		return true
	_async_mutex.lock()
	var thr: Thread = _async_threads.get(tier, null)
	if thr != null:
		_async_threads.erase(tier)
	_async_mutex.unlock()
	if thr != null:
		thr.wait_to_finish()
		_async_mutex.lock()
		var res: Dictionary = _async_pending.get(tier, {})
		_async_pending.erase(tier)
		_async_mutex.unlock()
		return _commit_decoded(tier, res)
	if not _load_attempted.has(tier):
		var path: String = str(TIER_WEIGHTS_PATHS.get(tier, DEFAULT_WEIGHTS_PATH))
		load_weights(path, tier)
	return _models.has(tier)

static func _read_f16_f32(buf: PackedByteArray, off: Array, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	var pos: int = off[0]
	for i in range(count):
		out[i] = buf.decode_half(pos)
		pos += 2
	off[0] = pos
	return out

static func _read_f16_v4(buf: PackedByteArray, off: Array, float_count: int) -> PackedVector4Array:
	var n4 := float_count / 4
	var out := PackedVector4Array()
	out.resize(n4)
	var pos: int = off[0]
	for i in range(n4):
		out[i] = Vector4(
			buf.decode_half(pos),
			buf.decode_half(pos + 2),
			buf.decode_half(pos + 4),
			buf.decode_half(pos + 6)
		)
		pos += 8
	off[0] = pos
	return out

static func _load_backbone(buf: PackedByteArray, off: Array, H: int, n_blocks: int, G: int) -> Dictionary:
	var d := {}
	d["tw_v4"] = _read_f16_v4(buf, off, H * 64)
	d["gw_v4"] = _read_f16_v4(buf, off, H * 48)
	d["gb"] = _read_f16_f32(buf, off, H)
	var blocks: Array = []
	for _b in range(n_blocks):
		var blk := {}
		blk["dw_w"] = _read_f16_f32(buf, off, H * 5)
		blk["hon_w"] = _read_f16_f32(buf, off, H)
		blk["rank_w"] = _read_f16_f32(buf, off, H)
		blk["tm_w"] = _read_f16_f32(buf, off, G * 34 * 34)
		blk["tm_s"] = _read_f16_f32(buf, off, H)
		blk["gw_v4"] = _read_f16_v4(buf, off, H * 2 * H)
		blk["gb"] = _read_f16_f32(buf, off, H)
		blk["pw_v4"] = _read_f16_v4(buf, off, H * H)
		blk["pw_b"] = _read_f16_f32(buf, off, H)
		blocks.append(blk)
	d["blocks"] = blocks
	return d

static func _decode_weights_pure(bin_path: String) -> Dictionary:
	var f := FileAccess.open(bin_path, FileAccess.READ)
	if f == null:
		printerr("NnAi4P: Cannot open ", bin_path)
		return {"ok": false}
	var buf := f.get_buffer(f.get_length())
	f.close()
	if buf.size() < 48 or buf.slice(0, 4).get_string_from_ascii() != "MJNN":
		printerr("NnAi4P: Invalid header")
		return {"ok": false}
	var ver := buf.decode_u32(4)
	if ver != 2:
		printerr("NnAi4P: Unsupported version ", ver)
		return {"ok": false}

	var dH := buf.decode_u32(8)
	var dB := buf.decode_u32(12)
	var dG := buf.decode_u32(16)
	var dC := buf.decode_u32(20)
	var dFC := buf.decode_u32(24)
	var cH := buf.decode_u32(28)
	var cB := buf.decode_u32(32)
	var cG := buf.decode_u32(36)
	var cC := buf.decode_u32(40)
	var cFC := buf.decode_u32(44)
	var disc_cfg := {"H": dH, "B": dB, "G": dG, "comp": dC, "fc": dFC}
	var claim_cfg := {"H": cH, "B": cB, "G": cG, "comp": cC, "fc": cFC}

	var off := [48]
	var disc := _load_backbone(buf, off, dH, dB, dG)
	disc["comp_v4"] = _read_f16_v4(buf, off, dC * dH)
	disc["comp_b"] = _read_f16_f32(buf, off, dC)
	disc["wfc_v4"] = _read_f16_v4(buf, off, dFC * (34 * dC + 48))
	disc["wfc_b"] = _read_f16_f32(buf, off, dFC)
	disc["film_v4"] = _read_f16_v4(buf, off, dH * dFC)
	disc["film_b"] = _read_f16_f32(buf, off, dH)
	disc["ht_v4"] = _read_f16_v4(buf, off, 2 * dH)
	disc["ht_b"] = _read_f16_f32(buf, off, 2)
	disc["hd_v4"] = _read_f16_v4(buf, off, 68 * dFC)
	disc["hd_b"] = _read_f16_f32(buf, off, 68)

	var claim := _load_backbone(buf, off, cH, cB, cG)
	claim["comp_v4"] = _read_f16_v4(buf, off, cC * cH)
	claim["comp_b"] = _read_f16_f32(buf, off, cC)
	claim["ctx_v4"] = _read_f16_v4(buf, off, cFC * (34 * cC + cH + 48))
	claim["ctx_b"] = _read_f16_f32(buf, off, cFC)
	claim["opt_v4"] = _read_f16_v4(buf, off, cFC * 16)
	claim["out_w"] = _read_f16_f32(buf, off, cFC)
	claim["out_b"] = _read_f16_f32(buf, off, 1)

	return {
		"ok": true,
		"disc": disc, "disc_cfg": disc_cfg,
		"claim": claim, "claim_cfg": claim_cfg,
		"max_H": maxi(dH, cH),
	}

static func load_weights(bin_path: String = DEFAULT_WEIGHTS_PATH, tier: String = "master", force_reload: bool = false) -> bool:
	if _models.has(tier) and not force_reload:
		return true
	_load_attempted[tier] = true
	return _commit_decoded(tier, _decode_weights_pure(bin_path))

static func _dot_v4(a: PackedVector4Array, a_off: int, b: PackedVector4Array, b_off: int, n4: int) -> float:
	var acc := 0.0
	var k := 0
	while k + 3 < n4:
		acc += a[a_off + k].dot(b[b_off + k]) + a[a_off + k + 1].dot(b[b_off + k + 1]) + a[a_off + k + 2].dot(b[b_off + k + 2]) + a[a_off + k + 3].dot(b[b_off + k + 3])
		k += 4
	while k < n4:
		acc += a[a_off + k].dot(b[b_off + k])
		k += 1
	return acc

static func _pack_to_v4(src: PackedFloat32Array, dst: PackedVector4Array, n_floats: int) -> void:
	var n4 := n_floats / 4
	for i in range(n4):
		var j := i * 4
		dst[i] = Vector4(src[j], src[j + 1], src[j + 2], src[j + 3])

static func _run_backbone(net: Dictionary, cfg: Dictionary, tf: PackedFloat32Array, gf: PackedFloat32Array) -> PackedFloat32Array:
	var H: int = cfg["H"]
	var H4: int = H / 4
	var n_blocks: int = cfg["B"]
	var G: int = cfg["G"]
	var Cg: int = H / G

	_pack_to_v4(tf, _tf_v4, 34 * 64)
	_pack_to_v4(gf, _gf_v4, 48)

	var tw_v4: PackedVector4Array = net["tw_v4"]
	var gw_v4: PackedVector4Array = net["gw_v4"]
	var gb: PackedFloat32Array = net["gb"]

	# 1. Global input projection
	for o in range(H):
		_g_ctx[o] = gb[o] + _dot_v4(_gf_v4, 0, gw_v4, o * 12, 12)

	# 2. Tile input projection + ReLU -> _x_a
	for t in range(34):
		var t4 := t * 16
		var xb := t * H
		for o in range(H):
			var acc := _g_ctx[o] + _dot_v4(_tf_v4, t4, tw_v4, o * 16, 16)
			_x_a[xb + o] = acc if acc > 0.0 else 0.0

	var blocks: Array = net["blocks"]
	var cur := _x_a
	var nxt := _x_b
	var two_H4 := 2 * H4

	for bi in range(n_blocks):
		var blk: Dictionary = blocks[bi]
		var dw_w: PackedFloat32Array = blk["dw_w"]
		var hon_w: PackedFloat32Array = blk["hon_w"]
		var rank_w: PackedFloat32Array = blk["rank_w"]
		var tm_w: PackedFloat32Array = blk["tm_w"]
		var tm_s: PackedFloat32Array = blk["tm_s"]
		var bgw_v4: PackedVector4Array = blk["gw_v4"]
		var bgb: PackedFloat32Array = blk["gb"]
		var pw_v4: PackedVector4Array = blk["pw_v4"]
		var pw_b: PackedFloat32Array = blk["pw_b"]

		# Pack cur into _x_v4 for fast Vector4 tile-mixing
		_pack_to_v4(cur, _x_v4, 34 * H)

		# Global mean & max pool -> _g_cat_v4 -> _g_ctx
		for c in range(H):
			var ss := 0.0
			var sm := -1e30
			for t in range(34):
				var v := cur[t * H + c]
				ss += v
				if v > sm: sm = v
			_gm[c] = ss * (1.0 / 34.0)
			_gx[c] = sm
		for i in range(H4):
			var j := i * 4
			_g_cat_v4[i] = Vector4(_gm[j], _gm[j + 1], _gm[j + 2], _gm[j + 3])
			_g_cat_v4[H4 + i] = Vector4(_gx[j], _gx[j + 1], _gx[j + 2], _gx[j + 3])
		for o in range(H):
			_g_ctx[o] = bgb[o] + _dot_v4(_g_cat_v4, 0, bgw_v4, o * two_H4, two_H4)

		# Combined Depthwise Suit Conv1D + Same-Rank + All-to-All Tile-Mixer + Global Context + ReLU -> _h_v4
		# First compute all-to-all tile mixer per tile in Vector4 chunks!
		var Cg4 := Cg / 4
		for t in range(34):
			var out_v4_base := t * H4
			# 1. All-to-all grouped tile mixer -> accumulate directly into _h_v4[out_v4_base..]
			for g in range(G):
				var w_row := (g * 34 + t) * 34
				var g_v4 := g * Cg4
				# Cg4 is 4 (for H=128, G=8) or 2 or 3 (for H=80, G=8 -> Cg=10 not mult of 4? WAIT!)
				# Handle arbitrary Cg cleanly via float buf if Cg % 4 != 0, or Vector4 if Cg % 4 == 0!
				if Cg % 4 == 0:
					for k4 in range(Cg4):
						var acc_v := Vector4.ZERO
						var j := 0
						while j < 34:
							acc_v += _x_v4[j * H4 + g_v4 + k4] * tm_w[w_row + j]
							j += 1
						_h_v4[out_v4_base + g_v4 + k4] = acc_v

			# 2. Add suit conv1d + rank + global + ReLU and pack into _h_v4
			var is_suit := t < 27
			var s_off := (t / 9) * 9
			var r := t % 9
			var r0 := r * H
			var r1 := (9 + r) * H
			var r2 := (18 + r) * H
			var b_m2 := (t - 2) * H if (is_suit and r >= 2) else -1
			var b_m1 := (t - 1) * H if (is_suit and r >= 1) else -1
			var b_0 := t * H
			var b_p1 := (t + 1) * H if (is_suit and r <= 7) else -1
			var b_p2 := (t + 2) * H if (is_suit and r <= 6) else -1

			if Cg % 4 == 0:
				for i4 in range(H4):
					var c0 := i4 * 4
					var mv := _h_v4[out_v4_base + i4]
					_h_tmp[c0] = mv.x
					_h_tmp[c0 + 1] = mv.y
					_h_tmp[c0 + 2] = mv.z
					_h_tmp[c0 + 3] = mv.w
				for c in range(H):
					var acc: float = _g_ctx[c] + _h_tmp[c] * tm_s[c]
					if is_suit:
						var k5 := c * 5
						acc += cur[b_0 + c] * dw_w[k5 + 2]
						if b_m2 >= 0: acc += cur[b_m2 + c] * dw_w[k5]
						if b_m1 >= 0: acc += cur[b_m1 + c] * dw_w[k5 + 1]
						if b_p1 >= 0: acc += cur[b_p1 + c] * dw_w[k5 + 3]
						if b_p2 >= 0: acc += cur[b_p2 + c] * dw_w[k5 + 4]
						acc += (cur[r0 + c] + cur[r1 + c] + cur[r2 + c]) * rank_w[c]
					else:
						acc += cur[b_0 + c] * hon_w[c]
					_h_tmp[c] = acc if acc > 0.0 else 0.0
				for i4 in range(H4):
					var c0 := i4 * 4
					_h_v4[out_v4_base + i4] = Vector4(_h_tmp[c0], _h_tmp[c0 + 1], _h_tmp[c0 + 2], _h_tmp[c0 + 3])
			else:
				# General fallback (e.g. H=80, G=8 -> Cg=10)
				for g in range(G):
					var w_row := (g * 34 + t) * 34
					var c_start := g * Cg
					for dc in range(Cg):
						var c := c_start + dc
						var msum := 0.0
						for j in range(34):
							msum += cur[j * H + c] * tm_w[w_row + j]
						var acc: float = _g_ctx[c] + msum * tm_s[c]
						if is_suit:
							var k5 := c * 5
							acc += cur[b_0 + c] * dw_w[k5 + 2]
							if b_m2 >= 0: acc += cur[b_m2 + c] * dw_w[k5]
							if b_m1 >= 0: acc += cur[b_m1 + c] * dw_w[k5 + 1]
							if b_p1 >= 0: acc += cur[b_p1 + c] * dw_w[k5 + 3]
							if b_p2 >= 0: acc += cur[b_p2 + c] * dw_w[k5 + 4]
							acc += (cur[r0 + c] + cur[r1 + c] + cur[r2 + c]) * rank_w[c]
						else:
							acc += cur[b_0 + c] * hon_w[c]
						_h_tmp[c] = acc if acc > 0.0 else 0.0
				for i4 in range(H4):
					var c0 := i4 * 4
					_h_v4[out_v4_base + i4] = Vector4(_h_tmp[c0], _h_tmp[c0 + 1], _h_tmp[c0 + 2], _h_tmp[c0 + 3])

		# Pointwise Linear (H -> H) via Vector4.dot() + Residual + ReLU -> nxt
		for t in range(34):
			var h4_base := t * H4
			var xb := t * H
			for o in range(H):
				var acc := pw_b[o] + cur[xb + o] + _dot_v4(_h_v4, h4_base, pw_v4, o * H4, H4)
				nxt[xb + o] = acc if acc > 0.0 else 0.0

		var tmp := cur
		cur = nxt
		nxt = tmp

	return cur

static func forward_discard(tf: PackedFloat32Array, gf: PackedFloat32Array, tier: String = "master") -> PackedFloat32Array:
	var m: Dictionary = _models[tier]
	var disc: Dictionary = m["disc"]
	var disc_cfg: Dictionary = m["disc_cfg"]
	var x := _run_backbone(disc, disc_cfg, tf, gf)
	var H: int = disc_cfg["H"]
	var H4: int = H / 4
	var comp_c: int = disc_cfg["comp"]
	var fc_dim: int = disc_cfg["fc"]
	var fc4: int = fc_dim / 4

	_pack_to_v4(x, _x_v4, 34 * H)

	# 1. Compress [34, H] -> [34, comp_c] + ReLU + concat gf[48] -> wcat_v4
	var comp_v4: PackedVector4Array = disc["comp_v4"]
	var comp_b: PackedFloat32Array = disc["comp_b"]
	var wcat_len := 34 * comp_c + 48
	var wcat_f := PackedFloat32Array(); wcat_f.resize(wcat_len)
	for t in range(34):
		var x4 := t * H4
		var cb := t * comp_c
		for o in range(comp_c):
			var v := comp_b[o] + _dot_v4(_x_v4, x4, comp_v4, o * H4, H4)
			wcat_f[cb + o] = v if v > 0.0 else 0.0
	var g_off := 34 * comp_c
	for k in range(48):
		wcat_f[g_off + k] = gf[k]
	var wcat_n4 := wcat_len / 4
	var wcat_v4 := PackedVector4Array(); wcat_v4.resize(wcat_n4)
	_pack_to_v4(wcat_f, wcat_v4, wcat_len)

	# 2. Whole-hand FC -> wctx [fc_dim] + ReLU
	var wfc_v4: PackedVector4Array = disc["wfc_v4"]
	var wfc_b: PackedFloat32Array = disc["wfc_b"]
	var wctx_f := PackedFloat32Array(); wctx_f.resize(fc_dim)
	for o in range(fc_dim):
		var v := wfc_b[o] + _dot_v4(wcat_v4, 0, wfc_v4, o * wcat_n4, wcat_n4)
		wctx_f[o] = v if v > 0.0 else 0.0
	var wctx_v4 := PackedVector4Array(); wctx_v4.resize(fc4)
	_pack_to_v4(wctx_f, wctx_v4, fc_dim)

	# 3. FiLM bias [H] from wctx
	var film_v4: PackedVector4Array = disc["film_v4"]
	var film_b: PackedFloat32Array = disc["film_b"]
	var film_vec := PackedFloat32Array(); film_vec.resize(H)
	for o in range(H):
		film_vec[o] = film_b[o] + _dot_v4(wctx_v4, 0, film_v4, o * fc4, fc4)

	# 4. Per-tile head + Direct whole-hand head -> 68 logits
	var ht_v4: PackedVector4Array = disc["ht_v4"]
	var ht_b: PackedFloat32Array = disc["ht_b"]
	var hd_v4: PackedVector4Array = disc["hd_v4"]
	var hd_b: PackedFloat32Array = disc["hd_b"]
	var logits := PackedFloat32Array(); logits.resize(68)
	var xf_v4 := PackedVector4Array(); xf_v4.resize(H4)
	for t in range(34):
		var xb := t * H
		for i4 in range(H4):
			var c := i4 * 4
			var v0 := x[xb + c] + film_vec[c]
			var v1 := x[xb + c + 1] + film_vec[c + 1]
			var v2 := x[xb + c + 2] + film_vec[c + 2]
			var v3 := x[xb + c + 3] + film_vec[c + 3]
			xf_v4[i4] = Vector4(v0 if v0 > 0.0 else 0.0, v1 if v1 > 0.0 else 0.0, v2 if v2 > 0.0 else 0.0, v3 if v3 > 0.0 else 0.0)
		var d_base := ht_b[0] + _dot_v4(xf_v4, 0, ht_v4, 0, H4)
		var r_delta := ht_b[1] + _dot_v4(xf_v4, 0, ht_v4, H4, H4)
		logits[t] = d_base + hd_b[t] + _dot_v4(wctx_v4, 0, hd_v4, t * fc4, fc4)
		logits[34 + t] = (d_base + r_delta) + hd_b[34 + t] + _dot_v4(wctx_v4, 0, hd_v4, (34 + t) * fc4, fc4)
	return logits

static func forward_claim(tf: PackedFloat32Array, gf: PackedFloat32Array, opts: PackedFloat32Array, tier: String = "master") -> PackedFloat32Array:
	var m: Dictionary = _models[tier]
	var claim: Dictionary = m["claim"]
	var claim_cfg: Dictionary = m["claim_cfg"]
	var x := _run_backbone(claim, claim_cfg, tf, gf)
	var H: int = claim_cfg["H"]
	var H4: int = H / 4
	var comp_c: int = claim_cfg["comp"]
	var fc_dim: int = claim_cfg["fc"]

	_pack_to_v4(x, _x_v4, 34 * H)

	var claim_t := -1
	for t in range(34):
		if tf[t * 64 + 6] > 0.5:
			claim_t = t
			break

	var comp_v4: PackedVector4Array = claim["comp_v4"]
	var comp_b: PackedFloat32Array = claim["comp_b"]
	var gin_len := 34 * comp_c + H + 48
	var gin_f := PackedFloat32Array(); gin_f.resize(gin_len)
	for t in range(34):
		var x4 := t * H4
		var cb := t * comp_c
		for o in range(comp_c):
			var v := comp_b[o] + _dot_v4(_x_v4, x4, comp_v4, o * H4, H4)
			gin_f[cb + o] = v if v > 0.0 else 0.0
	var off_c := 34 * comp_c
	if claim_t >= 0:
		var xb := claim_t * H
		for c in range(H):
			gin_f[off_c + c] = x[xb + c]
	var off_g := off_c + H
	for k in range(48):
		gin_f[off_g + k] = gf[k]

	var gin_n4 := gin_len / 4
	var gin_v4 := PackedVector4Array(); gin_v4.resize(gin_n4)
	_pack_to_v4(gin_f, gin_v4, gin_len)

	var ctx_v4: PackedVector4Array = claim["ctx_v4"]
	var ctx_b: PackedFloat32Array = claim["ctx_b"]
	var ctx := PackedFloat32Array(); ctx.resize(fc_dim)
	for o in range(fc_dim):
		ctx[o] = ctx_b[o] + _dot_v4(gin_v4, 0, ctx_v4, o * gin_n4, gin_n4)

	var opt_v4: PackedVector4Array = claim["opt_v4"]
	var out_w: PackedFloat32Array = claim["out_w"]
	var ob0 := (claim["out_b"] as PackedFloat32Array)[0]
	var logits := PackedFloat32Array(); logits.resize(6)
	var opt_in_v4 := PackedVector4Array(); opt_in_v4.resize(4)
	for a in range(6):
		var ob := a * 10
		# Pack [opts[0..9], one_hot(a, 6)] into 4 Vector4s (16 floats)
		var e0 := 1.0 if a == 0 else 0.0
		var e1 := 1.0 if a == 1 else 0.0
		var e2 := 1.0 if a == 2 else 0.0
		var e3 := 1.0 if a == 3 else 0.0
		var e4 := 1.0 if a == 4 else 0.0
		var e5 := 1.0 if a == 5 else 0.0
		opt_in_v4[0] = Vector4(opts[ob], opts[ob + 1], opts[ob + 2], opts[ob + 3])
		opt_in_v4[1] = Vector4(opts[ob + 4], opts[ob + 5], opts[ob + 6], opts[ob + 7])
		opt_in_v4[2] = Vector4(opts[ob + 8], opts[ob + 9], e0, e1)
		opt_in_v4[3] = Vector4(e2, e3, e4, e5)
		var lg := ob0
		for o in range(fc_dim):
			var w4 := o * 4
			var h := ctx[o] + opt_in_v4[0].dot(opt_v4[w4]) + opt_in_v4[1].dot(opt_v4[w4 + 1]) + opt_in_v4[2].dot(opt_v4[w4 + 2]) + opt_in_v4[3].dot(opt_v4[w4 + 3])
			if h > 0.0:
				lg += h * out_w[o]
		logits[a] = lg
	return logits

# =============================================================================
# V2 FEATURE EXTRACTION (100% BIT-EXACT WITH build_dataset_v2.py)
# =============================================================================

static func _is_yaochuu(t: int) -> bool:
	return t >= 27 or (t % 9) == 0 or (t % 9) == 8

static func _dominant_flush_suit(seat_melds: Array) -> int:
	var open_cnt := 0
	var suit_cnt := [0, 0, 0]
	var total_suited := 0
	for m in seat_melds:
		if m["type"] == "ankan": continue
		open_cnt += 1
		for tid in m["tiles"]:
			var t := int(tid) >> 2
			if t < 27:
				suit_cnt[t / 9] += 1
				total_suited += 1
	if open_cnt < 2 or total_suited == 0:
		return -1
	for s in range(3):
		if float(suit_cnt[s]) / float(total_suited) >= 0.75:
			return s
	return -1

static func _collect_post_riichi_genbutsu(engine: MatchEngine) -> Array:
	var out: Array = [{}, {}, {}, {}]
	var r_seen := [false, false, false, false]
	var start_idx := 0
	for i in range(engine.replay_log.size() - 1, -1, -1):
		if engine.replay_log[i].get("event", "") == "round_start":
			start_idx = i + 1
			break
	for i in range(start_idx, engine.replay_log.size()):
		var ev: Dictionary = engine.replay_log[i]
		if ev.get("event", "") == "discard":
			var ds: int = int(ev["seat"])
			var dt: int = int(ev["tile"]) >> 2
			if bool(ev.get("riichi", false)):
				r_seen[ds] = true
				for d in engine.discards[ds]:
					out[ds][int(d["tile_id"]) >> 2] = true
			for s in range(4):
				if r_seen[s]:
					out[s][dt] = true
	return out

static func _check_open_yaku_viable(h_cnt: Array[int], own_meld_c: Array[int], claim_t: int, opt_idx: int, rw: int, sw: int) -> float:
	if opt_idx >= 4 and (claim_t >= 31 or claim_t == 27 + rw or claim_t == 27 + sw):
		return 1.0
	for yt in [27 + rw, 27 + sw, 31, 32, 33]:
		if own_meld_c[yt] >= 3 or h_cnt[yt] >= 3:
			return 1.0
	var meld_has_yao := false
	for yt in [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]:
		if own_meld_c[yt] > 0:
			meld_has_yao = true; break
	if not meld_has_yao:
		var mt: Array[int] = []
		if opt_idx == 1: mt = [claim_t, claim_t + 1, claim_t + 2]
		elif opt_idx == 2: mt = [claim_t - 1, claim_t, claim_t + 1]
		elif opt_idx == 3: mt = [claim_t - 2, claim_t - 1, claim_t]
		else: mt = [claim_t]
		var mt_yao := false
		for x in mt:
			if _is_yaochuu(x): mt_yao = true; break
		if not mt_yao:
			var hand_yao := 0
			for yt in [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33]:
				hand_yao += h_cnt[yt]
			if hand_yao <= 2:
				return 1.0
	var suit_c := [0, 0, 0]
	var hon_c := 0
	for t in range(34):
		var cnt := h_cnt[t] + own_meld_c[t]
		if t < 27: suit_c[t / 9] += cnt
		else: hon_c += cnt
	if maxi(suit_c[0], maxi(suit_c[1], suit_c[2])) + hon_c >= 11:
		return 1.0
	for yt in [27 + rw, 27 + sw, 31, 32, 33]:
		if h_cnt[yt] >= 2:
			return 0.65
	return 0.0

static func _extract_v2_features(
	engine: MatchEngine, seat: int,
	is_claim_mode: bool, claim_tile: int, cur_waits34: Array[int],
	can_riichi_arr: Array[int], sh_arr: Array[int], uk_arr: Array[int], furi_arr: Array[int], dw_arr: Array[int],
	min_sh: int, best_uk: int, chiitoi_sh: int
) -> Array:
	var tf := PackedFloat32Array(); tf.resize(34 * 64); tf.fill(0.0)
	var gf := PackedFloat32Array(); gf.resize(48); gf.fill(0.0)

	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var aka_cnt: Array[int] = []; aka_cnt.resize(34); aka_cnt.fill(0)
	if engine.rules.aka_dora_enabled:
		for tid in hand:
			if MahjongTile.is_red_five(tid):
				aka_cnt[tid >> 2] += 1

	var melds_all: Array = []
	var melds_aka := [0, 0, 0, 0]
	var open_meld_cnts := [0, 0, 0, 0]
	for s in range(4):
		var mc: Array[int] = []; mc.resize(34); mc.fill(0)
		for m in engine.melds[s]:
			if m["type"] != "ankan": open_meld_cnts[s] += 1
			for tid in m["tiles"]:
				mc[int(tid) >> 2] += 1
				if engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid)):
					melds_aka[s] += 1
		melds_all.append(mc)

	var vis := engine.get_visible_counts34(seat)
	for t in range(34):
		if vis[t] > 4: vis[t] = 4

	var dora_mult: Array[int] = []; dora_mult.resize(34); dora_mult.fill(0)
	var dora_ind_cnt: Array[int] = []; dora_ind_cnt.resize(34); dora_ind_cnt.fill(0)
	for di in engine.get_dora_indicators():
		var dit := int(di) >> 2
		dora_ind_cnt[dit] += 1
		dora_mult[MahjongTile.next_dora_type(dit, false)] += 1

	var own_meld_c: Array = melds_all[seat]
	var suit_tot := [0, 0, 0, 0]
	var all_own_cnt := 0
	var own_hand_yao := 0
	var own_meld_yao := 0
	for t in range(34):
		var ch := h_cnt[t]
		var cm := int(own_meld_c[t])
		suit_tot[t / 9 if t < 27 else 3] += ch + cm
		all_own_cnt += ch + cm
		if _is_yaochuu(t):
			own_hand_yao += ch
			own_meld_yao += cm
	var inv_own := 1.0 / float(maxi(1, all_own_cnt))

	var river_sets: Array = []
	var river_early: Array = []
	var river_late: Array = []
	var tedashi_sets: Array = []
	var riichi_sengen := [-1, -1, -1, -1]
	for s in range(4):
		var rs := {}; var re := {}; var rl := {}; var ts := {}
		var darr: Array = engine.discards[s]
		var n := darr.size()
		for i in range(n):
			var d: Dictionary = darr[i]
			var dt := int(d["tile_id"]) >> 2
			rs[dt] = true
			if i < 5: re[dt] = true
			if i >= n - 4: rl[dt] = true
			if not bool(d.get("is_tsumogiri", false)): ts[dt] = true
			if bool(d.get("is_riichi_tile", false)): riichi_sengen[s] = dt
		river_sets.append(rs); river_early.append(re); river_late.append(rl); tedashi_sets.append(ts)

	var post_r_gen := _collect_post_riichi_genbutsu(engine)
	var opp_flush := [-1, -1, -1]
	var n_opp_riichi := 0
	for ri in range(3):
		var opp := (seat + 1 + ri) % 4
		opp_flush[ri] = _dominant_flush_suit(engine.melds[opp])
		if engine.is_riichi[opp]: n_opp_riichi += 1
	var has_any_riichi := n_opp_riichi > 0

	var drawn_t := (engine.drawn_tile_id >> 2) if (not is_claim_mode and engine.drawn_tile_id >= 0) else -1
	var last_table_d := (engine.last_discard_tile_id >> 2) if engine.last_discard_tile_id >= 0 else -1
	var seat_wind := engine.seat_wind_of(seat)
	var own_rset: Dictionary = river_sets[seat]
	var own_rec: Dictionary = river_late[seat]

	for t in range(34):
		var tb := t * 64
		var hc := h_cnt[t]
		if hc >= 1: tf[tb + 0] = 1.0
		if hc >= 2: tf[tb + 1] = 1.0
		if hc >= 3: tf[tb + 2] = 1.0
		if hc >= 4: tf[tb + 3] = 1.0
		if aka_cnt[t] > 0: tf[tb + 4] = 1.0
		tf[tb + 5] = float(own_meld_c[t]) * 0.25

		if is_claim_mode:
			if t == claim_tile: tf[tb + 6] = 1.0
			if cur_waits34[t] > 0: tf[tb + 19] = 1.0
		else:
			if t == drawn_t: tf[tb + 6] = 1.0
			if can_riichi_arr[t] > 0: tf[tb + 7] = 1.0
			if hc > 0:
				if sh_arr[t] == min_sh:
					tf[tb + 12] = 1.0
					if best_uk > 0 and uk_arr[t] == best_uk: tf[tb + 15] = 1.0
				elif sh_arr[t] == min_sh + 1:
					tf[tb + 13] = 1.0
				if sh_arr[t] <= min_sh + 1:
					tf[tb + 14] = minf(1.5, float(uk_arr[t]) / 32.0)
				if sh_arr[t] == 0:
					if furi_arr[t] > 0: tf[tb + 16] = 1.0
					if uk_arr[t] >= 6: tf[tb + 17] = 1.0
					if dw_arr[t] > 0: tf[tb + 18] = 1.0
				if own_meld_yao == 0:
					var rem_y := own_hand_yao - (1 if _is_yaochuu(t) else 0)
					if rem_y <= 1: tf[tb + 19] = 1.0 if rem_y == 0 else 0.5

		if t < 27:
			var r := t % 9
			var a1 := (h_cnt[t - 1] if r > 0 else 0) + (h_cnt[t + 1] if r < 8 else 0)
			var a2 := (h_cnt[t - 2] if r > 1 else 0) + (h_cnt[t + 2] if r < 7 else 0)
			tf[tb + 8] = minf(1.0, float(a1) * 0.5)
			tf[tb + 9] = minf(1.0, float(a2) * 0.5)
			tf[tb + 10] = float(suit_tot[t / 9]) * inv_own
			var kb := 0.0
			if r == 0 and vis[t + 1] >= 3: kb = 1.0 if vis[t + 1] >= 4 else 0.5
			elif r == 8 and vis[t - 1] >= 3: kb = 1.0 if vis[t - 1] >= 4 else 0.5
			elif r == 1 and vis[t + 1] >= 3: kb = 1.0 if vis[t + 1] >= 4 else 0.5
			elif r == 7 and vis[t - 1] >= 3: kb = 1.0 if vis[t - 1] >= 4 else 0.5
			elif r >= 2 and r <= 6:
				if vis[t - 1] >= 4 or vis[t + 1] >= 4: kb = 0.75
				elif vis[t - 1] >= 3 or vis[t + 1] >= 3: kb = 0.35
			tf[tb + 11] = kb
		else:
			tf[tb + 10] = float(suit_tot[3]) * inv_own
			if vis[t] >= 3: tf[tb + 11] = 1.0

		tf[tb + 20] = float(dora_mult[t]) * 0.25
		tf[tb + 21] = float(dora_ind_cnt[t]) * 0.25
		if t == 27 + engine.round_wind: tf[tb + 22] = 1.0
		if t == 27 + seat_wind: tf[tb + 23] = 1.0
		if t >= 31: tf[tb + 24] = 1.0
		if t < 27:
			var r := t % 9
			if r == 0 or r == 8: tf[tb + 25] = 1.0
			elif r >= 3 and r <= 5: tf[tb + 26] = 1.0
		else:
			tf[tb + 27] = 1.0

		var vc := vis[t]
		if vc >= 1: tf[tb + 28] = 1.0
		if vc >= 2: tf[tb + 29] = 1.0
		if vc >= 3: tf[tb + 30] = 1.0
		if vc >= 4: tf[tb + 31] = 1.0
		if own_rset.has(t): tf[tb + 32] = 1.0
		if own_rec.has(t): tf[tb + 33] = 1.0
		if t == last_table_d: tf[tb + 36] = 1.0

		var gen_all := has_any_riichi
		var suji_all := has_any_riichi
		for ri in range(3):
			var opp := (seat + 1 + ri) % 4
			var base := tb + 37 + ri * 9
			var rset: Dictionary = river_sets[opp]
			var in_r := rset.has(t)
			var in_prg: bool = bool(engine.is_riichi[opp]) and post_r_gen[opp].has(t)
			if in_r: tf[base + 0] = 1.0
			if in_prg: tf[base + 1] = 1.0
			if river_early[opp].has(t): tf[base + 2] = 1.0
			if river_late[opp].has(t): tf[base + 3] = 1.0
			if tedashi_sets[opp].has(t): tf[base + 4] = 1.0
			tf[base + 5] = float(melds_all[opp][t]) * 0.25
			var sj_full := false
			var sj_half := false
			if t < 27:
				var r := t % 9
				if r <= 2: sj_full = rset.has(t + 3)
				elif r >= 6: sj_full = rset.has(t - 3)
				else:
					var lo := rset.has(t - 3); var hi := rset.has(t + 3)
					sj_full = lo and hi
					sj_half = lo != hi
			if sj_full: tf[base + 6] = 1.0
			if sj_half: tf[base + 7] = 1.0
			var threat := false
			if engine.is_riichi[opp]:
				var sg: int = riichi_sengen[opp]
				if sg >= 0 and sg < 27 and t < 27 and (sg / 9) == (t / 9) and absi(t - sg) <= 2:
					threat = true
				if not (in_r or in_prg): gen_all = false
				if not (in_r or in_prg or sj_full): suji_all = false
			if opp_flush[ri] >= 0 and t < 27 and (t / 9) == opp_flush[ri]:
				threat = true
			if threat: tf[base + 8] = 1.0

		if gen_all: tf[tb + 34] = 1.0
		if suji_all: tf[tb + 35] = 1.0

	var own_dora: int = melds_aka[seat]
	for t in range(34):
		own_dora += (h_cnt[t] + int(own_meld_c[t])) * dora_mult[t] + aka_cnt[t]

	var my_score := engine.scores[seat]
	var sorted_sc: Array[int] = [engine.scores[0], engine.scores[1], engine.scores[2], engine.scores[3]]
	sorted_sc.sort()
	var rank := 1
	for s in range(4):
		if s != seat and engine.scores[s] > my_score:
			rank += 1

	var yakuhai_pt := 0
	for yt in [27 + engine.round_wind, 27 + seat_wind, 31, 32, 33]:
		if h_cnt[yt] + int(own_meld_c[yt]) >= 2:
			yakuhai_pt += 1

	var any_can_r := false
	if not is_claim_mode:
		for t in range(34):
			if can_riichi_arr[t] > 0: any_can_r = true; break

	var max_wind := engine.rules.max_round_wind()
	var max_ri := engine.rules.max_rounds_in_wind() - 1
	gf[0] = float(engine.round_wind)
	gf[1] = float(engine.round_index) / 3.0
	gf[2] = minf(2.0, float(engine.honba) / 5.0)
	gf[3] = minf(2.0, float(engine.riichi_sticks) / 4.0)
	gf[4] = maxf(0.0, float(engine.get_wall_remaining())) / 70.0
	gf[5] = minf(1.5, float(engine.discards[seat].size()) / 18.0)
	gf[6] = 1.0 if seat == engine.dealer_seat else 0.0
	gf[7] = 1.0 if open_meld_cnts[seat] == 0 else 0.0
	gf[8] = float(open_meld_cnts[seat]) * 0.25
	gf[9] = minf(2.0, float(own_dora) / 6.0)
	gf[10] = float(min_sh) / 6.0
	gf[11] = 1.0 if min_sh == 0 else 0.0
	gf[12] = 1.0 if min_sh == 1 else 0.0
	gf[13] = 1.0 if any_can_r else 0.0
	for rel in range(4):
		gf[14 + rel] = clampf(float(engine.scores[(seat + rel) % 4] - 25000) / 25000.0, -2.0, 2.0)
	gf[18] = float(rank - 1) / 3.0
	gf[19] = clampf(float(my_score - sorted_sc[3]) / 25000.0, -2.0, 2.0)
	gf[20] = clampf(float(my_score - sorted_sc[0]) / 25000.0, -2.0, 2.0)
	gf[21] = 1.0 if (engine.round_wind >= max_wind and engine.round_index >= max_ri) else 0.0
	gf[22] = minf(1.5, float(yakuhai_pt) / 3.0)
	gf[23] = minf(1.0, float(own_hand_yao + own_meld_yao) / 13.0)
	gf[24] = float(maxi(suit_tot[0], maxi(suit_tot[1], suit_tot[2]))) * inv_own
	gf[25] = float(chiitoi_sh) / 6.0
	gf[26] = float(n_opp_riichi) / 3.0

	for ri in range(3):
		var opp := (seat + 1 + ri) % 4
		var b := 27 + ri * 7
		if engine.is_riichi[opp]:
			gf[b + 0] = 1.0
			var rt := maxi(0, engine.discards[opp].size() - maxi(0, engine.riichi_discard_index[opp]))
			gf[b + 1] = minf(1.5, float(rt) / 12.0)
		gf[b + 2] = float(open_meld_cnts[opp]) * 0.25
		gf[b + 3] = 1.0 if opp == engine.dealer_seat else 0.0
		var opp_vis_dora: int = melds_aka[opp]
		for t in range(34):
			opp_vis_dora += int(melds_all[opp][t]) * dora_mult[t]
		gf[b + 4] = minf(2.0, float(opp_vis_dora) / 4.0)
		var darr: Array = engine.discards[opp]
		var dn := darr.size()
		if dn > 0:
			var r_cnt := mini(4, dn)
			var ted := 0
			for i in range(dn - r_cnt, dn):
				if not bool((darr[i] as Dictionary).get("is_tsumogiri", false)):
					ted += 1
			gf[b + 5] = float(ted) / float(r_cnt)
		gf[b + 6] = 1.0 if opp_flush[ri] >= 0 else 0.0

	return [tf, gf]

# =============================================================================
# PUBLIC DECISION & REPLAY ANALYSIS API
# =============================================================================

static func _pick_hand_tile_id(engine: MatchEngine, hand: Array[int], tile_type: int) -> int:
	var chosen_tid := -1
	for tid in hand:
		if (tid >> 2) == tile_type:
			if chosen_tid == -1:
				chosen_tid = tid
			else:
				var pr := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(chosen_tid)
				var cr := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(tid)
				if pr and not cr:
					chosen_tid = tid
				elif (not cr) and tid == engine.drawn_tile_id:
					chosen_tid = tid
	return chosen_tid

static func _rank_candidates(raw: Array[Dictionary]) -> Array[Dictionary]:
	if raw.is_empty():
		return []
	var ranked: Array[Dictionary] = raw.duplicate()
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["logit"]) > float(b["logit"])
	)
	var max_lg := float(ranked[0]["logit"])
	var sum_exp := 0.0
	var exps: Array[float] = []
	for c in ranked:
		var e := exp(clampf(float(c["logit"]) - max_lg, -30.0, 0.0))
		exps.append(e)
		sum_exp += e
	var inv_sum := 1.0 / maxf(1e-9, sum_exp)
	for i in range(ranked.size()):
		var c: Dictionary = ranked[i]
		c["prob"] = exps[i] * inv_sum
		c["delta"] = maxf(0.0, max_lg - float(c["logit"]))
		c["rank_idx"] = i
	return ranked

# Ordinary winning routes for a non-dealer in last place. Never consult other
# hands, future tiles, ura, or assume an ippatsu. A player's own stick is returned
# on a win, so only the current table sticks improve the pre-declaration gap.
static func _can_escape_last(engine: MatchEngine, seat: int, discard_id: int, visible: Array[int], river: Dictionary) -> bool:
	var h: Array[int] = engine.hands[seat].duplicate()
	h.erase(discard_id)
	var waits := ShantenCalc.get_tenpai_waits(MahjongTile.counts34_from_ids(h), engine.melds[seat].size())
	var furiten: bool = engine.riichi_furiten[seat]
	for w in waits:
		if w == (discard_id >> 2) or river.has(w): furiten = true
	var ctx := {
		"is_riichi":true, "is_double_riichi":engine.first_turn_intact and engine.turns_taken[seat]==0,
		"seat_wind":engine.seat_wind_of(seat), "round_wind":engine.round_wind,
		"dora_indicators":engine.get_dora_indicators(), "ura_dora_indicators":[],
		"aka_dora_enabled":engine.rules.aka_dora_enabled, "kuitan_allowed":engine.rules.kuitan_allowed
	}
	for w in waits:
		if visible[w] >= 4: continue
		# Price an ordinary draw, retaining red fives already in the hand.
		var tid := w * 4 + 1
		while tid < w * 4 + 3 and tid in h: tid += 1
		h.append(tid)
		for tsumo in [true,false]:
			if not tsumo and furiten: continue
			ctx["is_tsumo"] = tsumo
			var win := HandEval.evaluate(h, engine.melds[seat], tid, ctx)
			if not win["valid"]: continue
			var income := int(win["total_win_points"]) + 300 * engine.honba + 1000 * engine.riichi_sticks
			for other in range(4):
				if seat == other: continue
				var paid := int(win["ron_points"]) + 300 * engine.honba
				if tsumo:
					paid = int(win["tsumo_dealer"] if other == engine.dealer_seat else win["tsumo_non_dealer"]) + 100 * engine.honba
				var lead := engine.scores[seat] + income - (engine.scores[other] - paid)
				if lead > 0 or (lead == 0 and seat < other): return true
		h.pop_back()
	return false

static func _review_last_place(engine: MatchEngine, seat: int, candidates: Array[Dictionary], visible: Array[int], river: Dictionary) -> void:
	if engine.rules.is_brawl() or engine.rules.max_rounds_in_wind() != 4 or not engine.is_final_scheduled_hand(): return
	if seat == engine.dealer_seat: return
	var standings := engine.get_final_standings()
	if int(standings.back()["seat"]) != seat: return
	# With very few draws left, chasing a lucky bonus may be the only route.
	if engine.get_wall_remaining() < 12: return
	var flexible := -INF
	var short_waits: Array[Dictionary] = []
	for c in candidates:
		if c.action == "riichi" and c.ukeire > 0 and not _can_escape_last(engine,seat,int(c.tile_id),visible,river):
			short_waits.append(c)
		elif c.shanten <= 1 and c.ukeire > 0:
			flexible = maxf(flexible,float(c.logit))
	if short_waits.is_empty() or flexible == -INF: return
	for c in short_waits:
		# A soft preference for keeping the hand changeable, not a ban.
		c.logit = float(c.logit) - clampf(float(c.logit) - flexible + 0.9, 0.0, 4.0)
	for c in candidates:
		c["placement_gap"] = int(standings[2]["score"]) - engine.scores[seat]

static func _score_self_candidates(engine: MatchEngine, seat: int, acts: Dictionary, tier: String = "master") -> Dictionary:
	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()
	var vis := engine.get_visible_counts34(seat)
	var forbid: Array = acts["forbidden_discard_types"]

	var own_rset := {}
	for d in engine.discards[seat]:
		own_rset[int(d["tile_id"]) >> 2] = true
	var dora_mult: Array[int] = []; dora_mult.resize(34); dora_mult.fill(0)
	for di in engine.get_dora_indicators():
		dora_mult[MahjongTile.next_dora_type(int(di) >> 2, false)] += 1

	var sh_arr: Array[int] = []; sh_arr.resize(34); sh_arr.fill(99)
	var uk_arr: Array[int] = []; uk_arr.resize(34); uk_arr.fill(0)
	var furi_arr: Array[int] = []; furi_arr.resize(34); furi_arr.fill(0)
	var dw_arr: Array[int] = []; dw_arr.resize(34); dw_arr.fill(0)
	var can_r_arr: Array[int] = []; can_r_arr.resize(34); can_r_arr.fill(0)
	var zeros34: Array[int] = []; zeros34.resize(34); zeros34.fill(0)

	var min_sh := 99
	for t in range(34):
		if h_cnt[t] <= 0: continue
		h_cnt[t] -= 1
		var sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
		h_cnt[t] += 1
		sh_arr[t] = sh
		if sh < min_sh: min_sh = sh

	var best_uk := 0
	for t in range(34):
		if h_cnt[t] <= 0 or sh_arr[t] > min_sh + 1: continue
		h_cnt[t] -= 1
		var uk := ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)
		h_cnt[t] += 1
		uk_arr[t] = int(uk["count"])
		if sh_arr[t] == min_sh and uk_arr[t] > best_uk: best_uk = uk_arr[t]
		if sh_arr[t] == 0:
			for wt in uk["tiles"]:
				var wti := int(wt)
				if own_rset.has(wti): furi_arr[t] = 1
				if dora_mult[wti] > 0 or wti == 4 or wti == 13 or wti == 22: dw_arr[t] = 1

	var ch_sh := ShantenCalc.calc_chiitoi_shanten(h_cnt) if meld_cnt == 0 else 6

	var riichi_tid_by_type := {}
	if acts["can_riichi"]:
		for tid in acts["riichi_discards"]:
			var t := int(tid) >> 2
			can_r_arr[t] = 1
			if not riichi_tid_by_type.has(t):
				riichi_tid_by_type[t] = int(tid)
			else:
				var prev := int(riichi_tid_by_type[t])
				var pr := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(prev)
				var cr := engine.rules.aka_dora_enabled and MahjongTile.is_red_five(int(tid))
				if (pr and not cr) or (not cr and int(tid) == engine.drawn_tile_id):
					riichi_tid_by_type[t] = int(tid)

	var feats := _extract_v2_features(engine, seat, false, -1, zeros34, can_r_arr, sh_arr, uk_arr, furi_arr, dw_arr, min_sh, best_uk, ch_sh)
	var logits := forward_discard(feats[0], feats[1], tier)
	var pctx := AiPlayer._score_placement_context(engine, seat)
	var protect_lead: bool = bool(pctx["protect_lead"])

	var cand_ids: Array[int] = []
	var cand_scores: Array[float] = []
	var raw_cands: Array[Dictionary] = []
	for t in range(34):
		if h_cnt[t] <= 0 or (t in forbid): continue
		var d_lg := logits[t]
		var rep_tid := _pick_hand_tile_id(engine, hand, t)
		cand_ids.append(t)
		cand_scores.append(d_lg)
		raw_cands.append({
			"key": "discard:%d" % t,
			"action": "discard",
			"tile_type": t,
			"tile_id": rep_tid,
			"logit": d_lg,
			"shanten": sh_arr[t],
			"ukeire": uk_arr[t],
		})
		if can_r_arr[t] > 0:
			var r_lg := logits[34 + t]
			# Guard 1: Never declare dead 0-live-tile Karaten Riichi
			if uk_arr[t] <= 0:
				r_lg -= 4.0
			# Guard 2: Verify close Dama picks actually have at least 1 valid Ron Yaku
			elif d_lg > r_lg and (d_lg - r_lg) < 1.2 and uk_arr[t] >= 3 and not protect_lead:
				var rem_hand: Array[int] = []
				var dropped := false
				for tid in hand:
					if not dropped and (tid >> 2) == t:
						dropped = true; continue
					rem_hand.append(tid)
				var has_dama_yaku := false
				h_cnt[t] -= 1
				var uk_t := ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)
				h_cnt[t] += 1
				for wt in uk_t["tiles"]:
					var w_tid := int(wt) * 4 + 1
					var h14: Array[int] = rem_hand.duplicate()
					h14.append(w_tid)
					var w_ev := HandEval.evaluate(h14, engine.melds[seat], w_tid, {
						"is_tsumo": false, "is_riichi": false, "is_double_riichi": false, "is_ippatsu": false,
						"is_rinshan": false, "is_chankan": false, "is_haitei": false, "is_houtei": false,
						"is_tenhou": false, "is_chiihou": false, "round_wind": engine.round_wind,
						"seat_wind": engine.seat_wind_of(seat), "dora_indicators": engine.get_dora_indicators(),
						"ura_dora_indicators": [], "kuitan_allowed": engine.rules.kuitan_allowed,
						"aka_dora_enabled": engine.rules.aka_dora_enabled,
					})
					if bool(w_ev.get("valid", false)):
						has_dama_yaku = true; break
				if not has_dama_yaku:
					r_lg += 1.25
			cand_ids.append(34 + t)
			cand_scores.append(r_lg)
			raw_cands.append({
				"key": "riichi:%d" % t,
				"action": "riichi",
				"tile_type": t,
				"tile_id": int(riichi_tid_by_type.get(t, rep_tid)),
				"logit": r_lg,
				"shanten": sh_arr[t],
				"ukeire": uk_arr[t],
			})

	if not riichi_tid_by_type.is_empty():
		_review_last_place(engine,seat,raw_cands,vis,own_rset)
		for i in range(raw_cands.size()):
			cand_scores[i] = float(raw_cands[i]["logit"])

	return {
		"cand_ids": cand_ids,
		"cand_scores": cand_scores,
		"riichi_tid_by_type": riichi_tid_by_type,
		"candidates": _rank_candidates(raw_cands),
	}

static func _append_kan_analysis_candidates(engine: MatchEngine, seat: int, acts: Dictionary, raw_cands: Array[Dictionary]) -> void:
	var ankans: Array = acts.get("ankan_types", [])
	var shouminkans: Array = acts.get("shouminkan_tiles", [])
	if ankans.is_empty() and shouminkans.is_empty():
		return

	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()
	var vis := engine.get_visible_counts34(seat)
	var bsh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)

	var max_lg := -999.0
	for rc in raw_cands:
		max_lg = maxf(max_lg, float(rc.get("logit", 0.0)))
	if max_lg < -500.0:
		max_lg = 0.0

	var any_opp_r := false
	for s in range(engine.player_count):
		if s != seat and engine.is_riichi[s]:
			any_opp_r = true
			break

	for kt in ankans:
		var t := int(kt)
		var saved := h_cnt[t]
		h_cnt[t] = 0
		var ash := ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
		var auk := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
		h_cnt[t] = saved

		var pick_ankan := false
		if engine.is_riichi[seat]:
			var dctx_r := AiPlayer._build_defense_context(engine, seat)
			var al := AiPlayer._score_placement_context(engine, seat)
			pick_ankan = (not bool(dctx_r["any_threat"])) and (not bool(al["protect_lead"])) and engine.get_wall_remaining() >= 10
		else:
			pick_ankan = (not any_opp_r) and engine.get_wall_remaining() >= 12 and bsh <= 1 and ash <= bsh

		var k_lg := max_lg + 1.5
		if not pick_ankan:
			if ash > bsh:
				k_lg = max_lg - 3.6
			elif any_opp_r or engine.get_wall_remaining() < 12:
				k_lg = max_lg - 2.3
			else:
				k_lg = max_lg - 0.85

		raw_cands.append({
			"key": "ankan:%d" % t,
			"action": "ankan",
			"tile_type": t,
			"tile_id": _pick_hand_tile_id(engine, hand, t),
			"logit": k_lg,
			"shanten": ash,
			"ukeire": auk,
		})

	for sk in shouminkans:
		var sk_tid := int(sk)
		var t := sk_tid >> 2
		h_cnt[t] -= 1
		var ssh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
		var suk := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)["count"])
		h_cnt[t] += 1

		var sk_lg := max_lg - (0.75 if (not any_opp_r and engine.get_wall_remaining() >= 16 and ssh <= bsh) else 2.8)
		raw_cands.append({
			"key": "shouminkan:%d" % t,
			"action": "shouminkan",
			"tile_type": t,
			"tile_id": sk_tid,
			"logit": sk_lg,
			"shanten": ssh,
			"ukeire": suk,
		})

static func analyze_self_action(engine: MatchEngine, seat: int, acts: Dictionary, tier: String = "master") -> Dictionary:
	if engine.player_count != 4 or not is_ready(tier):
		return {"valid": false}
	if engine.is_riichi[seat]:
		var ankans: Array = acts.get("ankan_types", [])
		if ankans.is_empty():
			return {"valid": false}
		var hand: Array[int] = engine.hands[seat]
		var dtid := engine.drawn_tile_id if engine.drawn_tile_id != -1 else hand[hand.size() - 1]
		var dt := dtid >> 2
		var h_cnt := MahjongTile.counts34_from_ids(hand)
		var meld_cnt: int = (engine.melds[seat] as Array).size()
		var vis := engine.get_visible_counts34(seat)
		h_cnt[dt] -= 1
		var dsh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
		var duk := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)["count"])
		h_cnt[dt] += 1
		var rcands: Array[Dictionary] = [{
			"key": "discard:%d" % dt,
			"action": "discard",
			"tile_type": dt,
			"tile_id": dtid,
			"logit": 0.0,
			"shanten": dsh,
			"ukeire": duk,
		}]
		_append_kan_analysis_candidates(engine, seat, acts, rcands)
		var rranked := _rank_candidates(rcands)
		return {
			"valid": true,
			"kind": "self",
			"seat": seat,
			"best": rranked[0],
			"candidates": rranked,
		}
	var scored := _score_self_candidates(engine, seat, acts, tier)
	var raw_cands: Array[Dictionary] = []
	for cd in scored["candidates"]:
		raw_cands.append((cd as Dictionary).duplicate())
	_append_kan_analysis_candidates(engine, seat, acts, raw_cands)
	var ranked := _rank_candidates(raw_cands)
	if ranked.is_empty():
		return {"valid": false}
	return {
		"valid": true,
		"kind": "self",
		"seat": seat,
		"best": ranked[0],
		"candidates": ranked,
	}

static func choose_self_action(engine: MatchEngine, seat: int, acts: Dictionary, profile: Dictionary = {}, tier: String = "master") -> Dictionary:
	if engine.player_count != 4 or not is_ready(tier):
		return AiPlayer._choose_self_action_hard(engine, seat, acts, profile)

	if acts["can_tsumo"]:
		return {"action": "tsumo"}
	var hand: Array[int] = engine.hands[seat]
	if engine.is_riichi[seat]:
		var fb: int = engine.drawn_tile_id if engine.drawn_tile_id != -1 else hand[hand.size() - 1]
		return {"action": "discard", "tile_id": fb, "riichi": false}
	if acts["can_kyuushu"]:
		var sh_k := ShantenCalc.calc_shanten(MahjongTile.counts34_from_ids(hand), (engine.melds[seat] as Array).size())
		if sh_k >= 3:
			return {"action": "kyuushu"}

	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()

	# Safe Ankan/Shouminkan when no opponent is in Riichi
	var any_opp_r := false
	for s in range(4):
		if s != seat and engine.is_riichi[s]: any_opp_r = true; break
	if not any_opp_r and engine.get_wall_remaining() >= 12:
		if not acts["ankan_types"].is_empty():
			var bsh := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
			if bsh <= 1:
				for kt in acts["ankan_types"]:
					var t := int(kt)
					if h_cnt[t] == 4:
						h_cnt[t] = 0
						var ash := ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
						h_cnt[t] = 4
						if ash <= bsh: return {"action": "ankan", "tile_type": t}

	var scored := _score_self_candidates(engine, seat, acts, tier)
	var cand_ids: Array[int] = scored["cand_ids"]
	var cand_scores: Array[float] = scored["cand_scores"]
	var riichi_tid_by_type: Dictionary = scored["riichi_tid_by_type"]

	if cand_ids.is_empty():
		return {"action": "discard", "tile_id": hand[0], "riichi": false}

	var temp: float = float(tier_temperatures.get(tier, 0.0))
	var best_idx := _pick_logit_index(cand_scores, cand_ids, temp, engine.rng, 2.0)

	var do_riichi := best_idx >= 34
	var chosen_t := best_idx - 34 if do_riichi else best_idx
	var chosen_tid: int = int(riichi_tid_by_type[chosen_t]) if (do_riichi and riichi_tid_by_type.has(chosen_t)) else _pick_hand_tile_id(engine, hand, chosen_t)
	return {"action": "discard", "tile_id": chosen_tid, "riichi": do_riichi}

static func _score_claim_candidates(engine: MatchEngine, seat: int, opts: Dictionary, tier: String = "master", include_guarded: bool = false) -> Dictionary:
	var claim_tid := engine.last_discard_tile_id
	var claim_t := claim_tid >> 2
	var src_seat := engine.last_discard_seat
	var hand: Array[int] = engine.hands[seat]
	var h_cnt := MahjongTile.counts34_from_ids(hand)
	var meld_cnt: int = (engine.melds[seat] as Array).size()
	var vis := engine.get_visible_counts34(seat)

	var legal := [true, false, false, false, false, false]
	var chi_by_kind := {}
	for combo in opts["chi_combos"]:
		var t0 := int(combo[0]) >> 2
		var t1 := int(combo[1]) >> 2
		var lo := mini(t0, t1); var hi := maxi(t0, t1)
		var kind := -1
		if lo == claim_t + 1 and hi == claim_t + 2: kind = 1
		elif lo == claim_t - 1 and hi == claim_t + 1: kind = 2
		elif lo == claim_t - 2 and hi == claim_t - 1: kind = 3
		if kind > 0:
			legal[kind] = true
			if not chi_by_kind.has(kind): chi_by_kind[kind] = combo
			elif engine.rules.aka_dora_enabled and (MahjongTile.is_red_five(int(combo[0])) or MahjongTile.is_red_five(int(combo[1]))):
				chi_by_kind[kind] = combo
	if opts["can_pon"]: legal[4] = true
	if opts["can_daiminkan"]: legal[5] = true
	var any_call := false
	for i in range(1, 6):
		if legal[i]: any_call = true; break
	if not any_call:
		return {"any_call": false, "candidates": []}

	var sh_before := ShantenCalc.calc_shanten(h_cnt, meld_cnt)
	var uk_res := ShantenCalc.calc_ukeire(h_cnt, meld_cnt, vis)
	var uk_before := int(uk_res["count"])
	var cur_waits34: Array[int] = []; cur_waits34.resize(34); cur_waits34.fill(0)
	if sh_before == 0:
		for wt in uk_res["tiles"]: cur_waits34[int(wt)] = 1
	var ch_sh := ShantenCalc.calc_chiitoi_shanten(h_cnt) if meld_cnt == 0 else 6

	var own_meld_c: Array[int] = []; own_meld_c.resize(34); own_meld_c.fill(0)
	for m in engine.melds[seat]:
		for tid in m["tiles"]: own_meld_c[int(tid) >> 2] += 1

	var dora_mult_t := 0
	for di in engine.get_dora_indicators():
		if MahjongTile.next_dora_type(int(di) >> 2, false) == claim_t: dora_mult_t += 1
	var uses_dora := 1.0 if (dora_mult_t > 0 or (engine.rules.aka_dora_enabled and MahjongTile.is_red_five(claim_tid))) else 0.0
	var sw := engine.seat_wind_of(seat)
	var is_yakuhai_t := (claim_t >= 31) or (claim_t == 27 + engine.round_wind) or (claim_t == 27 + sw)
	var from_rel := float((src_seat - seat + 4) % 4) / 3.0

	var op_arr := PackedFloat32Array(); op_arr.resize(6 * 10); op_arr.fill(0.0)
	var sh_by_a: Array[int] = [sh_before, -1, -1, -1, -1, -1]
	var uk_by_a: Array[int] = [uk_before, -1, -1, -1, -1, -1]
	op_arr[0] = 1.0
	op_arr[1] = float(sh_before) / 6.0
	op_arr[2] = float(sh_before) / 6.0
	op_arr[4] = minf(1.5, float(uk_before) / 32.0)
	op_arr[7] = from_rel

	for k in range(1, 6):
		if not legal[k]: continue
		var rem: Array[int] = []
		if k == 1: rem = [claim_t + 1, claim_t + 2]
		elif k == 2: rem = [claim_t - 1, claim_t + 1]
		elif k == 3: rem = [claim_t - 2, claim_t - 1]
		elif k == 4: rem = [claim_t, claim_t]
		else: rem = [claim_t, claim_t, claim_t]

		for rt in rem: h_cnt[rt] -= 1
		var sh_a := 99; var uk_a := 0
		if k == 5:
			sh_a = ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
			uk_a = int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
		else:
			for dt in range(34):
				if h_cnt[dt] <= 0: continue
				h_cnt[dt] -= 1
				var sh := ShantenCalc.calc_shanten(h_cnt, meld_cnt + 1)
				if sh < sh_a:
					sh_a = sh; uk_a = int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
				elif sh == sh_a:
					var u := int(ShantenCalc.calc_ukeire(h_cnt, meld_cnt + 1, vis)["count"])
					if u > uk_a: uk_a = u
				h_cnt[dt] += 1
		for rt in rem: h_cnt[rt] += 1

		sh_by_a[k] = sh_a
		uk_by_a[k] = uk_a
		var yaku_v := _check_open_yaku_viable(h_cnt, own_meld_c, claim_t, k, engine.round_wind, sw)
		var ob := k * 10
		op_arr[ob + 0] = 1.0
		op_arr[ob + 1] = float(sh_before) / 6.0
		op_arr[ob + 2] = float(sh_a) / 6.0
		op_arr[ob + 3] = clampf(float(sh_before - sh_a) * 0.5, -1.0, 1.0)
		op_arr[ob + 4] = minf(1.5, float(uk_a) / 32.0)
		op_arr[ob + 5] = 1.0 if (k >= 4 and is_yakuhai_t) else 0.0
		op_arr[ob + 6] = uses_dora
		op_arr[ob + 7] = from_rel
		op_arr[ob + 8] = yaku_v
		op_arr[ob + 9] = 1.0 if sh_a == 0 else 0.0

	var zeros34: Array[int] = []; zeros34.resize(34); zeros34.fill(0)
	var feats := _extract_v2_features(engine, seat, true, claim_t, cur_waits34, zeros34, zeros34, zeros34, zeros34, zeros34, sh_before, 0, ch_sh)
	var logits := forward_claim(feats[0], feats[1], op_arr, tier)

	var key_names := ["skip", "chi_low", "chi_mid", "chi_high", "pon", "daiminkan"]
	var act_names := ["skip", "chi", "chi", "chi", "pon", "daiminkan"]
	var cand_a: Array[int] = [0]
	var cand_v: Array[float] = [logits[0]]
	var raw_cands: Array[Dictionary] = [{
		"key": "skip",
		"action": "skip",
		"claim_code": 0,
		"tile_type": -1,
		"tile_id": claim_tid,
		"logit": logits[0],
		"shanten": sh_by_a[0],
		"ukeire": uk_by_a[0],
	}]
	for a in range(1, 6):
		if not legal[a]: continue
		var ob := a * 10
		# Guard 3: Never open a non-tenpai hand with zero viable open yaku
		var is_guarded := (a <= 4 and op_arr[ob + 9] < 0.5 and op_arr[ob + 8] <= 0.0)
		if is_guarded and not include_guarded:
			continue
		var cand_lg := minf(logits[a], logits[0] - 4.5) if is_guarded else logits[a]
		cand_a.append(a)
		cand_v.append(cand_lg)
		raw_cands.append({
			"key": key_names[a],
			"action": act_names[a],
			"claim_code": a,
			"tile_type": claim_t,
			"tile_id": claim_tid,
			"chi_tiles": chi_by_kind.get(a, []),
			"logit": cand_lg,
			"shanten": sh_by_a[a],
			"ukeire": uk_by_a[a],
		})

	return {
		"any_call": true,
		"cand_a": cand_a,
		"cand_v": cand_v,
		"chi_by_kind": chi_by_kind,
		"candidates": _rank_candidates(raw_cands),
	}

static func analyze_claim_action(engine: MatchEngine, seat: int, opts: Dictionary, tier: String = "master") -> Dictionary:
	if engine.player_count != 4 or not is_ready(tier):
		return {"valid": false}
	if not opts.get("has_any", false):
		return {"valid": false}
	var scored := _score_claim_candidates(engine, seat, opts, tier, true)
	if not bool(scored.get("any_call", false)):
		return {"valid": false}
	var ranked: Array[Dictionary] = scored["candidates"]
	if ranked.size() <= 1:
		return {"valid": false}
	return {
		"valid": true,
		"kind": "claim",
		"seat": seat,
		"called_tile_id": engine.last_discard_tile_id,
		"from_seat": engine.last_discard_seat,
		"best": ranked[0],
		"candidates": ranked,
	}

static func choose_claim_action(engine: MatchEngine, seat: int, opts: Dictionary, profile: Dictionary = {}, tier: String = "master") -> Dictionary:
	if engine.player_count != 4 or not is_ready(tier):
		return AiPlayer._choose_claim_action_hard(engine, seat, opts, profile)

	if opts["can_ron"]: return {"type": "ron"}
	if not opts["has_any"]: return {"type": "skip"}

	var scored := _score_claim_candidates(engine, seat, opts, tier)
	if not bool(scored.get("any_call", false)):
		return {"type": "skip"}

	var cand_a: Array[int] = scored["cand_a"]
	var cand_v: Array[float] = scored["cand_v"]
	var chi_by_kind: Dictionary = scored["chi_by_kind"]

	var temp: float = float(tier_temperatures.get(tier, 0.0))
	var best_a := _pick_logit_index(cand_v, cand_a, temp * 0.75, engine.rng, 1.5)

	match best_a:
		0: return {"type": "skip"}
		1, 2, 3: return {"type": "chi", "tiles": chi_by_kind[best_a]}
		4:
			var p_combos: Array = opts.get("pon_combos", [opts["pon_tiles"]])
			var best_pon: Array = p_combos[0]
			if engine.rules.aka_dora_enabled:
				for pc in p_combos:
					if MahjongTile.is_red_five(int(pc[0])) or MahjongTile.is_red_five(int(pc[1])):
						best_pon = pc; break
			return {"type": "pon", "tiles": best_pon}
		5: return {"type": "daiminkan", "tiles": opts["daiminkan_tiles"]}
	return {"type": "skip"}
