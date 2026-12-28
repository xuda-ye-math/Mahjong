extends "res://src/motion/motion_lab.gd"
## One-pass recording mode. No interaction, persistent scores or networking.
var veil := ColorRect.new()
var ended := false
var duration := 0.0
var previous_mouse := Input.MOUSE_MODE_VISIBLE
var result_count := 0
var stage := ""
var verify := false

func _ready() -> void:
	recording = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	verify = "--reel-test" in OS.get_cmdline_user_args()
	previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Settings.auto_sort_enabled = true
	Settings.auto_win_enabled = false
	GameSession.match_mode = "4p_east"
	super._ready()
	label.hide()
	veil.color = Color("080f21")
	veil.size = Vector2(960,540)
	veil.z_index = 350
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(veil)
	table._table_3d._apply_table_style("pixel")

func _exit_tree() -> void:
	Input.mouse_mode = previous_mouse

func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE: get_tree().quit()
			KEY_R:
				get_tree().paused = false
				get_tree().reload_current_scene.call_deferred()
			KEY_P, KEY_SPACE:
				get_tree().paused = not get_tree().paused
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	if not ended and not get_tree().paused: duration += dt

func _fade(alpha: float, seconds: float) -> Tween:
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	tw.tween_property(veil,"modulate:a",alpha,seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return tw

func mark(s: String) -> void:
	stage = s
	print("Reel  %.2f  %s" % [duration,stage])

func run() -> void:
	auto_test = false
	slow = false
	table.process_mode = Node.PROCESS_MODE_PAUSABLE
	table.set_process(true)
	# Preload the large plates while the screen is covered.
	var warm := []
	for path in ["rio/default/full_win_big", "sakiko/demon/full_win_yakuman","mutsumi/stage/full_win_yakuman"]:
		warm.append(load("res://settlement/portraits/"+path+".png"))
	await get_tree().create_timer(0.48,false).timeout
	mark("deal")
	_fade(0.0,0.25)
	await street_play()
	for n in [0,1,2,3,4,5]:
		await _fade(1.0,0.13).finished
		mark(NAMES[n])
		_fade(0.0,0.15)
		await special(n)
		await get_tree().create_timer(0.26,false).timeout
	for n in [8,9,7,6]:
		await _fade(1.0,0.19).finished
		mark("hand"+str(n))
		_fade(0.0,0.22)
		await showcase(n)
	check(result_count == 4,"expected four settlements")
	ended = true
	print("Reel finished  %.2f  errors=%d" % [duration,errors])
	if verify:
		get_tree().quit(1 if errors else 0)

func hold_result(n: int) -> void:
	result_count += 1
	mark("result"+str(n))
	check(is_instance_valid(table._tide) and table._tide.recording,"clean settlement")
	check(not BgmManager.cut_active,"music not restored")
	if n==9:
		check(table._tide.result.front==["2m"] and table._tide.result.under==["1p"],"reel riichi")
	await get_tree().create_timer(3.45 if n==6 else 2.82,false).timeout
	await _fade(1.0,0.36).finished
