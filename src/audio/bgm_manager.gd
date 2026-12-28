extends Node
## Looping Background Music manager with smooth crossfades and voice-ducking.
## Tracks (CC0 Public Domain from OpenGameArt):
##   "title"  -> res://assets/audio/bgm/bgm_title.ogg  (Chill Lofi Neon Parlor)
##   "match"  -> res://assets/audio/bgm/bgm_match.ogg  (Retro Arcade Match)
##   "riichi" -> res://assets/audio/bgm/bgm_riichi.ogg (High-Tension Riichi Rush)

const TRACK_PATHS := {
	"title": "res://assets/audio/bgm/bgm_title.ogg",
	"match": "res://assets/audio/bgm/bgm_match.ogg",
	"riichi": "res://assets/audio/bgm/bgm_riichi.ogg",
}

const BASE_DB := -8.0
const DUCK_DB := -14.5
const SILENT_DB := -48.0

var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _active_player: AudioStreamPlayer
var _current_track: String = ""
var _streams: Dictionary = {}
var _fade_tween: Tween = null
var _duck_timer: float = 0.0
var _is_headless: bool = false

func _ready() -> void:
	_is_headless = DisplayServer.get_name().to_lower().contains("headless")
	if _is_headless:
		return
	_player_a = AudioStreamPlayer.new()
	_player_b = AudioStreamPlayer.new()
	_player_a.volume_db = SILENT_DB
	_player_b.volume_db = SILENT_DB
	add_child(_player_a)
	add_child(_player_b)
	_active_player = _player_a
	Settings.settings_changed.connect(_on_settings_changed)

func _exit_tree() -> void:
	stop_all()
	_streams.clear()

func _target_db(is_ducked: bool = false) -> float:
	if not Settings.bgm_enabled or Settings.bgm_volume <= 0.001:
		return SILENT_DB
	var base := DUCK_DB if is_ducked else BASE_DB
	return clampf(base + linear_to_db(Settings.bgm_volume), SILENT_DB, 6.0)

func _process(delta: float) -> void:
	if _is_headless or _duck_timer <= 0.0:
		return
	_duck_timer -= delta
	if _duck_timer <= 0.0 and Settings.bgm_enabled and Settings.bgm_volume > 0.001 and _active_player != null and _active_player.playing:
		var tw := create_tween()
		tw.tween_property(_active_player, "volume_db", _target_db(false), 0.35)

func play_track(track_id: String, fade_sec: float = 0.55) -> void:
	if _is_headless:
		_current_track = track_id
		return
	if track_id == _current_track and _active_player.playing:
		if not Settings.bgm_enabled or Settings.bgm_volume <= 0.001:
			_active_player.stop()
		return
	_current_track = track_id
	if not Settings.bgm_enabled or Settings.bgm_volume <= 0.001:
		stop_all()
		return

	var stream := _get_stream(track_id)
	if stream == null:
		return

	var incoming := _player_b if _active_player == _player_a else _player_a
	var outgoing := _active_player
	_active_player = incoming

	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()

	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.set_parallel(true)
	_fade_tween.tween_property(incoming, "volume_db", _target_db(_duck_timer > 0.0), fade_sec)
	if outgoing.playing:
		_fade_tween.tween_property(outgoing, "volume_db", SILENT_DB, fade_sec)
		_fade_tween.chain().tween_callback(func(): outgoing.stop())

func stop_all() -> void:
	if _is_headless:
		return
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	if _player_a != null:
		_player_a.stop()
	if _player_b != null:
		_player_b.stop()

func duck_briefly(duration: float = 1.4) -> void:
	if _is_headless or not Settings.bgm_enabled or Settings.bgm_volume <= 0.001:
		return
	if _active_player == null or not _active_player.playing:
		return
	_duck_timer = maxf(_duck_timer, duration)
	var tw := create_tween()
	tw.tween_property(_active_player, "volume_db", _target_db(true), 0.12)

func _on_settings_changed() -> void:
	if _is_headless:
		return
	if Settings.bgm_enabled and Settings.bgm_volume > 0.001:
		if _current_track != "" and not _active_player.playing:
			var t := _current_track
			_current_track = ""
			play_track(t, 0.35)
		elif _active_player != null and _active_player.playing:
			if _fade_tween != null and _fade_tween.is_valid():
				_fade_tween.kill()
			_active_player.volume_db = _target_db(_duck_timer > 0.0)
	else:
		stop_all()

func _get_stream(track_id: String) -> AudioStream:
	if _streams.has(track_id):
		return _streams[track_id]
	var path: String = TRACK_PATHS.get(track_id, "")
	if path == "":
		return null
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	else:
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p):
			stream = AudioStreamOggVorbis.load_from_file(abs_p)
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	_streams[track_id] = stream
	return stream

# Only the two music players route through this bus. Voice, relay and tiles
# remain audible. A muted bus cannot be reopened by a pending volume tween.
var cut_active := false
const CUT_BUS := &"NeonTableMusic"
func power_cut(value: bool) -> void:
	cut_active = value
	if _is_headless: return
	var idx := AudioServer.get_bus_index(CUT_BUS)
	if idx < 0:
		if not value: return
		idx = AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(idx,CUT_BUS)
		AudioServer.set_bus_send(idx,&"Master")
	_player_a.bus = CUT_BUS
	_player_b.bus = CUT_BUS
	AudioServer.set_bus_mute(idx,value)
