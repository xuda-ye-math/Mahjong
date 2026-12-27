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
	_voice_player.volume_db = 2.0
	add_child(_voice_player)
	_build_all_sounds()
	Settings.settings_changed.connect(_on_settings_changed)

func _on_settings_changed() -> void:
	if _voice_player != null:
		if not Settings.voice_enabled or Settings.voice_volume <= 0.001:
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
	var stream := profile.get_voice(event_key)
	if stream == null:
		return
	BgmManager.duck_briefly(1.3)
	_voice_player.stop()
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
