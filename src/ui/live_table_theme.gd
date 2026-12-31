extends "res://src/ui/moon_lab.gd"
# Use only the gallery's renderer. Never create a second match or input layer.
var effects:Array[Node3D]=[]
var foley=preload("res://src/audio/table_foley.gd").new()
func _ready():
	add_child(foley)
	set_process_input(false)
	add_child(bar)
	bar.hide()
	get_parent().set_process_unhandled_key_input(false)

func refresh_bar():
	pass

func apply_choice(id:int):
	for effect in effects:
		if is_instance_valid(effect): effect.queue_free()
	effects.clear()
	moon=id==8
	choice=3 if moon else id
	hd=board.get_active_style()=="hd"
	update_view()
	foley.configure(Settings.TABLE_THEMES[id+1],detail if hd and id==6 else null)

func land(point:Vector3):
	var v=board._active_view
	var slot:=sequence%3
	sequence+=1
	if moon:
		add_ripple(point)
		if not Settings.sound_enabled or Settings.sound_volume<=.001: return
		var sound:=AudioStreamPlayer.new()
		add_child(sound)
		sound.stream=load("res://assets/moon/%s%d.wav"%["snap" if Settings.crisp_discard else "clack",slot])
		sound.volume_db=linear_to_db(Settings.sound_volume)
		sound.finished.connect(sound.queue_free)
		sound.play()
		return
	var effect=preload("res://src/ui/landing_sample.gd").new()
	v._world.add_child(effect)
	effects.append(effect)
	effect.touched.connect(func(_p):
		if is_instance_valid(pond): pond.startle(point)
		if is_instance_valid(detail): detail.impact(point)
	)
	effect.setup(v,choice,hd,false,0,slot,false,true)
	effect.position=Vector3(point.x,0.,point.z)
	var cleanup:=Timer.new()
	effect.add_child(cleanup)
	cleanup.one_shot=true
	cleanup.start(1.35)
	cleanup.timeout.connect(func():
		effects.erase(effect)
		if is_instance_valid(effect): effect.queue_free()
	)
