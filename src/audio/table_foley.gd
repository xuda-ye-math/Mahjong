extends Node
## Each live table owns the lifetime of its own scene sounds.
## Level in dB, then a randomized pause. No global game RNG draws.
const MARKS={
	"vinyl":["vinylfx",-27.,35.,70.],
	"ginkgo":["rain",-25.,15.,29.],
	"tsukimi":["glass",-16.,27.,52.],
	"snow":["snowfx",-19.,29.,59.],
	"pond":["splash",-13.,20.,44.],
	"sakura":["breeze",-24.,28.,53.],
	"festival":["bell",-22.,30.,62.],
	"mirror":["drop",-22.,22.,48.]
}
const ROOT="res://assets/audio/tables/"
const BUS=&"NeonSmallTrain"
var theme:=""
var train
var next_sound:=0.
var next_call:=0.
var roll:=AudioStreamPlayer.new()
var cue:=AudioStreamPlayer.new()
var pan:AudioEffectPanner
var rng:=RandomNumberGenerator.new()
var _atten:=0.
var _bed:=-24.
var _presence:=0.
var _last_z:=-9.
var _first:=true
var _clips:={}

func _ready():
	rng.randomize()
	add_child(roll)
	add_child(cue)
	Settings.settings_changed.connect(_sync)
	reset()

func reset():
	roll.stop()
	cue.stop()
	train=null
	theme=""
	_clips.clear()
	_presence=0.
	_last_z=-9.
	_first=true

func _load_clip(id:String) -> AudioStreamOggVorbis:
	if not _clips.has(id):
		var f:=ROOT+id+".ogg"
		if not ResourceLoader.exists(f):return null
		var a:AudioStreamOggVorbis=load(f)
		a.loop=id=="rails"
		_clips[id]=a
	return _clips[id]

func configure(id:String,detail):
	reset()
	theme=id
	next_sound=rng.randf_range(6.,14.)
	if theme=="noel" and is_instance_valid(detail) and detail.mode==6:
		train=detail
		var idx:=AudioServer.get_bus_index(BUS)
		if idx<0:
			idx=AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(idx,BUS)
			AudioServer.set_bus_send(idx,&"Master")
			AudioServer.add_bus_effect(idx,AudioEffectPanner.new())
		pan=AudioServer.get_bus_effect(idx,0)
		roll.bus=BUS
		cue.bus=BUS
		roll.stream=_load_clip("rails")
		_load_clip("whistle")
		next_call=2.
	else:
		cue.bus=&"Master"
		if MARKS.has(theme):_load_clip(MARKS[theme][0])
	_sync()

func _audible()->bool:
	return Settings.table_ambience and Settings.sound_enabled and Settings.sound_volume>.001 and theme==Settings.table_theme and not BgmManager.cut_active

func _trim()->float:
	var gain:=Settings.sound_volume
	if Settings.bgm_enabled and Settings.bgm_volume>.001:gain=minf(gain,Settings.bgm_volume)
	return linear_to_db(maxf(.001,gain))-_atten

func _sync():
	if not _audible():
		roll.stop()
		cue.stop()
	elif cue.playing:cue.volume_db=_bed+_trim()

func _play(id:String,level:float):
	if not _audible() or BgmManager.quiet_scene() or cue.playing:return
	var clip:=_load_clip(id)
	if not clip:return
	_bed=level
	cue.stream=clip
	cue.volume_db=level+_trim()
	cue.pitch_scale=rng.randf_range(.96,1.025)
	cue.play()

func _process(delta:float):
	if not _audible():
		if roll.playing or cue.playing:_sync()
		return
	var quiet:=BgmManager.quiet_scene()
	_atten=move_toward(_atten,13. if quiet else 0.,delta*(122. if quiet else 28.))
	if cue.playing:cue.volume_db=_bed+_trim()
	if is_instance_valid(train) and not train.cars.is_empty():
		if not train.is_processing():
			roll.stop()
			cue.stop()
			return
		# Follow the actual engine, even when switching between pixel and HD.
		var pos:Vector3=train.cars[0].position
		pan.pan=clampf(pos.x*.083,-.44,.44)
		var front:=smoothstep(-4.8,4.25,pos.z)
		_presence=minf(1.,_presence+delta*.85)
		if roll.stream:
			roll.volume_db=lerpf(-30.,-18.5,front)+_trim()+linear_to_db(maxf(.001,_presence))
			if not roll.playing:roll.play()
		next_call-=delta
		if _last_z<4.46 and pos.z>=4.46 and next_call<=0 and not quiet and (_first or rng.randf()<.74):
			_play("whistle",-20.)
			next_call=rng.randf_range(40.,61.)
			_first=false
		_last_z=pos.z
	elif MARKS.has(theme):
		next_sound-=delta
		if next_sound>0 or quiet or cue.playing:return
		var settings:Array=MARKS[theme]
		_play(settings[0],settings[1])
		next_sound=rng.randf_range(settings[2],settings[3])
