extends Node
## Auto follows the board in calm play. A fixed choice also overrides the
## tension cue while preserving speech ducking and the blackout effect.
const TRACK_PATHS := {
	"title":"res://assets/audio/bgm/bgm_title.ogg",
	"match":"res://assets/audio/bgm/bgm_match.ogg",
	"riichi":"res://assets/audio/bgm/bgm_riichi.ogg",
}
const BASE_DB := -8.0
const DUCK_DB := -14.5
const SILENT_DB := -80.0
const CUT_BUS := &"NeonTableMusic"
var cut_active := false
var _player_a: AudioStreamPlayer
var _player_b: AudioStreamPlayer
var _active_player: AudioStreamPlayer
var _current_track := ""
var _cue := ""
var _streams := {}
var _bookmark := {}
var _blend := 1.0
var _start_gain := 0.0
var _fade_seconds := .55
var _duck_timer := 0.0
var _duck := 0.0
var _is_headless := false

func _ready() -> void:
	_is_headless = DisplayServer.get_name()=="headless" and not "--sound-check" in OS.get_cmdline_user_args()
	Settings.table_theme_changed.connect(_theme)
	if _is_headless:return
	_player_a=AudioStreamPlayer.new()
	_player_b=AudioStreamPlayer.new()
	add_child(_player_a)
	add_child(_player_b)
	_active_player=_player_a
	Settings.settings_changed.connect(_on_settings_changed)

func _theme() -> void:
	if _cue=="match":play_track(_cue,.95)

func _other() -> AudioStreamPlayer:
	return _player_b if _active_player==_player_a else _player_a

func _enabled() -> bool:
	return Settings.bgm_enabled and Settings.bgm_volume>.001

func _get_stream(key:String) -> AudioStream:
	if _streams.has(key):return _streams[key]
	var path:String=TRACK_PATHS.get(key,"res://assets/audio/tables/"+key+".ogg")
	var music:AudioStreamOggVorbis
	if ResourceLoader.exists(path):music=load(path)
	elif FileAccess.file_exists(path):music=AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
	if music:
		music.loop=true
		_streams[key]=music
	return music

func play_track(track_id:String,fade_sec:float=.55) -> void:
	_cue=track_id
	var selected:=track_id
	if track_id in ["match","riichi"] and Settings.table_music!="auto":
		selected=Settings.table_music
	elif track_id=="match" and Settings.table_theme!="classic":selected=Settings.table_theme
	if _is_headless:
		_current_track=selected
		return
	if selected==_current_track and _active_player.playing:return
	if not _enabled():return
	var stream:=_get_stream(selected)
	if not stream and track_id=="match":
		selected="match"
		stream=_get_stream(selected)
	if not stream:return
	var outgoing:=_active_player
	var incoming:=_other()
	_start_gain=sin(_blend*PI*.5) if outgoing.playing else 0.
	if outgoing.playing and not _current_track in TRACK_PATHS:
		_bookmark[_current_track]=outgoing.get_playback_position()
	if track_id=="title":_bookmark.clear()
	incoming.stop()
	incoming.stream=stream
	incoming.volume_db=SILENT_DB
	incoming.play(fposmod(float(_bookmark.get(selected,0.)),maxf(.01,stream.get_length())))
	_active_player=incoming
	_current_track=selected
	_blend=0.
	_fade_seconds=maxf(.04,fade_sec)

func _level() -> float:
	return lerpf(BASE_DB,DUCK_DB,_duck)+linear_to_db(maxf(.001,Settings.bgm_volume))

func _mix() -> void:
	var level:=_level()
	var angle:=_blend*PI*.5
	if _active_player.playing:_active_player.volume_db=maxf(SILENT_DB,level+linear_to_db(maxf(.0001,sin(angle))))
	var previous:=_other()
	if previous.playing:
		if _blend>=1.:previous.stop()
		else:previous.volume_db=maxf(SILENT_DB,level+linear_to_db(maxf(.0001,_start_gain*cos(angle))))

func _process(delta:float) -> void:
	if _is_headless:return
	_duck_timer=maxf(0.,_duck_timer-delta)
	_duck=move_toward(_duck,1. if _duck_timer>0 else 0.,delta/(.11 if _duck_timer>0 else .38))
	_blend=minf(1.,_blend+delta/_fade_seconds)
	_mix()

func duck_briefly(duration:float=1.4) -> void:
	_duck_timer=maxf(_duck_timer,duration)

func quiet_scene() -> bool:
	return _duck_timer>0. or _duck>.12 or _cue=="riichi" or cut_active

func _silence() -> void:
	if is_instance_valid(_player_a):_player_a.stop()
	if is_instance_valid(_player_b):_player_b.stop()
	_current_track=""

func stop_all() -> void:
	_silence()
	_cue=""
	_bookmark.clear()
	_duck=0.
	_duck_timer=0.

func _on_settings_changed() -> void:
	if not _enabled():_silence()
	elif not _cue.is_empty():
		play_track(_cue,.65)
		_mix()

func power_cut(value:bool) -> void:
	cut_active=value
	if _is_headless:return
	var idx:=AudioServer.get_bus_index(CUT_BUS)
	if idx<0:
		if not value:return
		idx=AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(idx,CUT_BUS)
		AudioServer.set_bus_send(idx,&"Master")
	_player_a.bus=CUT_BUS
	_player_b.bus=CUT_BUS
	AudioServer.set_bus_mute(idx,value)

func _exit_tree() -> void:
	stop_all()
	_streams.clear()
