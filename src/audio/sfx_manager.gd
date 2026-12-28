extends Node
## Procedural retro-tactile Mahjong SFX synthesizer (tile clack, draw, riichi, calls, win fanfare).
## Zero external WAV dependencies required; works immediately out of the box.

const SAMPLE_RATE := 22050

var _players: Array[AudioStreamPlayer] = []
var _voice_player: AudioStreamPlayer = null
var _streams: Dictionary = {}

func _ready() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		return
	for _i in range(6):
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.finished.connect(_advance_voice)
	_voice_player.volume_db = 2.0
	add_child(_voice_player)
	_build_all_sounds()
	Settings.settings_changed.connect(_on_settings_changed)

func _on_settings_changed() -> void:
	if _voice_player != null:
		if not Settings.voice_enabled or Settings.voice_volume <= 0.001:
			_voice_queue.clear()
			_voice_player.stop()
		else:
			_voice_player.volume_db = clampf(2.0 + linear_to_db(Settings.voice_volume), -48.0, 6.0)
	var sdb := linear_to_db(maxf(0.001, Settings.sound_volume))
	for p in _players:
		if not Settings.sound_enabled or Settings.sound_volume <= 0.001:
			p.stop()
		else:
			p.volume_db = sdb

func _exit_tree() -> void:
	_streams.clear()

func _build_all_sounds() -> void:
	_streams["snap"] = _hard_contact()
	_streams["clack"] = _make_tile_clack(0.065, 920.0, 2200.0)
	_streams["draw"] = _make_tile_clack(0.045, 620.0, 1400.0)
	_streams["hover"] = _make_tone_seq([[880.0, 0.025, 0.14]])
	_streams["riichi"] = _make_tone_seq([
		[523.25, 0.07, 0.30],
		[659.25, 0.07, 0.32],
		[1046.5, 0.18, 0.36],
	])
	_streams["call"] = _make_tone_seq([
		[440.0, 0.05, 0.28],
		[659.25, 0.10, 0.30],
	])
	_streams["win"] = _make_tone_seq([
		[523.25, 0.08, 0.32],
		[659.25, 0.08, 0.32],
		[783.99, 0.08, 0.34],
		[1046.5, 0.26, 0.38],
	])
	_streams["yakuman"] = _make_tone_seq([
		[523.25, 0.07, 0.35],
		[659.25, 0.07, 0.35],
		[783.99, 0.07, 0.35],
		[1046.5, 0.10, 0.38],
		[1318.5, 0.10, 0.38],
		[1567.98, 0.32, 0.42],
	])

func play(sfx_name: String, pitch: float = 1.0, gain_db: float = 0.0) -> void:
	if not Settings.sound_enabled or Settings.sound_volume <= 0.001:
		return
	if not _streams.has(sfx_name):
		return
	var db := clampf(linear_to_db(Settings.sound_volume), -48.0, 6.0)
	for p in _players:
		if not p.playing:
			p.stream = _streams[sfx_name]
			p.volume_db = db + gain_db
			p.pitch_scale = pitch
			p.play()
			return
	if not _players.is_empty():
		_players[0].stream = _streams[sfx_name]
		_players[0].volume_db = db + gain_db
		_players[0].pitch_scale = pitch
		_players[0].play()

func play_voice(profile: CharacterProfile, event_key: String) -> void:
	if _voice_player == null or profile == null:
		return
	if not Settings.voice_enabled or Settings.voice_volume <= 0.001:
		return
	var stream := _bank_voice(profile, event_key)
	if stream == null and event_key != "kita":
		stream = profile.get_voice(event_key)
	if stream == null:
		return
	_voice_queue.append(stream)
	if not _voice_player.playing:
		_advance_voice()

var _voice_queue: Array[AudioStream] = []

func clear_pending_voices() -> void:
	_voice_queue.clear()

func _advance_voice() -> void:
	if _voice_player == null or _voice_player.playing or _voice_queue.is_empty(): return
	if not Settings.voice_enabled or Settings.voice_volume <= 0.001:
		clear_pending_voices()
		return
	var stream: AudioStream = _voice_queue.pop_front()
	BgmManager.duck_briefly(stream.get_length()+0.12)
	_voice_player.stream = stream
	_voice_player.volume_db = clampf(2.0 + linear_to_db(Settings.voice_volume), -48.0, 6.0)
	_voice_player.play()

func _make_tile_clack(duration: float, f1: float, f2: float) -> AudioStreamWAV:
	var n := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in range(n):
		var t := float(i) / float(SAMPLE_RATE)
		var env := exp(-t * 58.0)
		var noise := rng.randf_range(-1.0, 1.0) * exp(-t * 140.0) * 0.55
		var body := (sin(TAU * f1 * t) * 0.45 + sin(TAU * f2 * t) * 0.30) * env
		var sample := clampf((noise + body) * 0.65, -1.0, 1.0)
		var s16 := int(sample * 32767.0)
		data[i * 2] = s16 & 0xFF
		data[i * 2 + 1] = (s16 >> 8) & 0xFF
	return _wrap_wav(data)

func _make_tone_seq(notes: Array) -> AudioStreamWAV:
	var total_samples := 0
	for note in notes:
		total_samples += int(SAMPLE_RATE * float(note[1]))
	var data := PackedByteArray()
	data.resize(total_samples * 2)
	var offset := 0
	for note in notes:
		var freq := float(note[0])
		var dur := float(note[1])
		var vol := float(note[2])
		var n := int(SAMPLE_RATE * dur)
		for i in range(n):
			var t := float(i) / float(SAMPLE_RATE)
			var env := minf(1.0, t / 0.008) * exp(-t * 6.5)
			# Crisp retro pulse-triangle hybrid wave
			var ph := fmod(freq * t, 1.0)
			var sq := 1.0 if ph < 0.35 else -1.0
			var tri := 4.0 * absf(ph - 0.5) - 1.0
			var sample := clampf((sq * 0.45 + tri * 0.55) * vol * env, -1.0, 1.0)
			var s16 := int(sample * 32767.0)
			var idx := (offset + i) * 2
			data[idx] = s16 & 0xFF
			data[idx + 1] = (s16 >> 8) & 0xFF
		offset += n
	return _wrap_wav(data)

func _wrap_wav(pcm16: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = pcm16
	return wav

const VOICE_BANK = {
 "ayane": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "homura": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "kitkallos": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav",
   "draw_02.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "mikan": {
  "big": [
   "big_01.wav",
   "big_02.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav",
   "deal_in_03.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav",
   "last_02.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav",
   "pon_05.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav",
   "riichi_04.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav",
   "ron_04.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav",
   "tsumo_04.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "rio": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "ritsuki": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "seraphina": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "shione": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "anon": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav",
   "last_02.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "arcueid": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "eris": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav",
   "last_02.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "eris/sword_king": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "mutsumi": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav",
   "draw_02.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav",
   "ron_04.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "mutsumi/collab": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "mutsumi/stage": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "neco_arc": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav",
   "kita_04.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "nyamu/amoris": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "nyamu": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "nyamu/nekomata": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "rana": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav",
   "pon_05.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "roxy": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav",
   "deal_in_03.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav",
   "riichi_04.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "roxy/casual": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "sakiko": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav",
   "riichi_04.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "sakiko/demon": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "sakiko/oblivionis": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "soyo": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav",
   "deal_in_02.wav",
   "deal_in_03.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "sylphy": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "sylphy/fitz": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "taki": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav",
   "kan_03.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav",
   "pon_05.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav",
   "start_02.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "tomori": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav",
   "draw_02.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav",
   "riichi_03.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav",
   "start_02.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "uika": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav",
   "draw_02.wav"
  ],
  "first": [
   "first_01.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav",
   "tsumo_03.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "uika/collab": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "uika/stage": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "umiri": {
  "big": [
   "big_01.wav"
  ],
  "chi": [
   "chi_01.wav",
   "chi_02.wav",
   "chi_03.wav"
  ],
  "deal_in": [
   "deal_in_01.wav"
  ],
  "draw": [
   "draw_01.wav"
  ],
  "first": [
   "first_01.wav",
   "first_02.wav"
  ],
  "kan": [
   "kan_01.wav",
   "kan_02.wav"
  ],
  "kita": [
   "kita_01.wav",
   "kita_02.wav",
   "kita_03.wav"
  ],
  "last": [
   "last_01.wav"
  ],
  "noten": [
   "noten_01.wav"
  ],
  "pon": [
   "pon_01.wav",
   "pon_02.wav",
   "pon_03.wav",
   "pon_04.wav"
  ],
  "riichi": [
   "riichi_01.wav",
   "riichi_02.wav"
  ],
  "ron": [
   "ron_01.wav",
   "ron_02.wav",
   "ron_03.wav",
   "ron_04.wav"
  ],
  "start": [
   "start_01.wav"
  ],
  "tenpai": [
   "tenpai_01.wav"
  ],
  "tsumo": [
   "tsumo_01.wav",
   "tsumo_02.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "umiri/collab": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 },
 "umiri/stage": {
  "kita": [
   "kita_01.wav"
  ],
  "pon": [
   "pon_01.wav"
  ],
  "riichi": [
   "riichi_01.wav"
  ],
  "yakuman": [
   "yakuman_01.wav"
  ]
 }
}
var _since_long := {}
var _previous_clip := {}
var _voice_rng := RandomNumberGenerator.new()

func _bank_voice(profile: CharacterProfile, event: String) -> AudioStream:
	var base := profile.id
	if base == "arcueid" and profile.active_skin_id == "neco_arc":
		base = "neco_arc"
	var options: Array[String] = []
	for folder in [base, base + "/" + profile.active_skin_id]:
		for clip in VOICE_BANK.get(folder, {}).get(event, []):
			options.append("res://assets/neon_voice/" + folder + "/" + clip)
	if options.is_empty(): return null
	var key := base + ":" + profile.active_skin_id + ":" + event
	var lengths := {}
	var longs: Array[String] = []
	var longest := ""
	for path in options:
		if not ResourceLoader.exists(path): continue
		var audio := load(path) as AudioStream
		if audio == null: continue
		lengths[path] = audio
		if longest.is_empty() or audio.get_length() > lengths[longest].get_length(): longest = path
		if audio.get_length() >= 2.0: longs.append(path)
	if longest.is_empty(): return null
	var pool: Array = lengths.keys()
	var previous: String = _previous_clip.get(key,"")
	if pool.size() > 1:
		pool.erase(previous)
		longs.erase(previous)
	var picked: String
	if previous.is_empty() and longs.is_empty():
		picked = longest
	elif not longs.is_empty() and (int(_since_long.get(key,2)) >= 2 or _voice_rng.randf() < 0.65):
		picked = longs[_voice_rng.randi_range(0,longs.size()-1)]
	else:
		picked = pool[_voice_rng.randi_range(0,pool.size()-1)]
	_previous_clip[key] = picked
	_since_long[key] = 0 if lengths[picked].get_length() >= 2.0 else int(_since_long.get(key,0))+1
	return lengths[picked]

func _hard_contact() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(2 * int(SAMPLE_RATE * 0.052))
	var noise := RandomNumberGenerator.new()
	noise.seed = 207
	for i in range(pcm.size() >> 1):
		var t := float(i) / SAMPLE_RATE
		var attack := noise.randf_range(-0.48,0.48) * exp(-720.0*t)
		var body := 0.35*sin(TAU*510*t)*exp(-100*t)
		var click := (0.31*sin(TAU*1820*t)+0.22*sin(TAU*3270*t))*exp(-208*t)
		var after := maxf(0.0,t-0.006)
		var hit := attack+body+click+0.14*sin(TAU*1190*after)*exp(-240*after)
		pcm.encode_s16(i*2,int(clampf(hit,-0.96,0.96)*32767))
	return _wrap_wav(pcm)
