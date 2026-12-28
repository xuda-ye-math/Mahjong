extends Node
## F6 on MotionLab.tscn. Uses the real table and local discard path.
var table
var slow := false
var index := 0
const NAMES := ["吃", "碰", "大明杠", "暗杠", "加杠", "立直"]
var case_name := ""
var chosen := 6
var recording := false
var again := false
var in_show := false
var block := Control.new()
var label := Label.new()
var auto_test := false
var errors := 0
var impacts := 0
var frozen := false

func _ready() -> void:
	if "--crisp" in OS.get_cmdline_user_args(): Settings.crisp_discard = true
	auto_test = "--verify" in OS.get_cmdline_user_args()
	Settings.ai_speed_fast = false
	GameSession.is_lan_match = false
	GameSession.is_training_mode = false
	table = preload("res://src/scenes/table_scene.tscn").instantiate()
	add_child(table)
	table.motion_landed.connect(func(): impacts += 1)
	table.set_process(false)
	table.lab_mode = true
	table.recording = recording
	if is_instance_valid(table._opening): table._opening.finish()
	table.lab_next.connect(func():
		if not auto_test and chosen >= 6 and chosen <= 9:
			chosen = 6 + (chosen-5)%4
		again = true
	)
	block.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(block)
	label.theme = I18n.get_theme()
	label.position = Vector2(106, 416)
	label.size = Vector2(748, 34)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("8cf8eb"))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color("12152df5")
	panel.border_color = Color("49b6bb")
	panel.border_width_bottom = 1
	label.add_theme_stylebox_override("normal", panel)
	block.add_child(label)
	run.call_deferred()

func _input(event: InputEvent) -> void:
	if auto_test or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode in [KEY_ESCAPE,KEY_ENTER] and is_instance_valid(table._outage):
		table._outage.finish()
		get_viewport().set_input_as_handled()
		return
	if in_show and event.keycode in [KEY_0,KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,KEY_B,KEY_D,KEY_F]:
		again = true
	match event.keycode:
		KEY_7, KEY_8, KEY_9:
			chosen = event.keycode-KEY_1
		KEY_F:
			chosen = 11
		KEY_D:
			chosen = 10
		KEY_B:
			chosen = 9
		KEY_ENTER:
			again = true
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			chosen = event.keycode - KEY_1
		KEY_0:
			chosen = -1
		KEY_C:
			Settings.crisp_discard = not Settings.crisp_discard
		KEY_SPACE:
			slow = not slow
		KEY_TAB:
			table._table_3d._apply_table_style("hd" if table._table_3d.get_active_style() == "pixel" else "pixel")
		KEY_ESCAPE:
			get_tree().quit()
		KEY_P:
			frozen = not frozen
			get_tree().paused = frozen
	_display()
	get_viewport().set_input_as_handled()

func _display() -> void:
	label.text = "C 手感·%s   /   %s    ·    %s    ·    %s       SPACE  速度     TAB  桌面     P  暂停     ESC  退出" % ["利落" if Settings.crisp_discard else "柔和",table._table_3d.get_active_style().to_upper(), case_name if case_name != "" else ("摸切" if index % 3 == 2 else "手切"), "暂停" if frozen else ("0.25×" if slow else "1×")]

func check(ok: bool, msg: String) -> void:
	if not ok:
		errors += 1
		push_error(msg)

func run() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	table.process_mode = Node.PROCESS_MODE_PAUSABLE
	table.set_process(false)
	while true:
		if not auto_test and chosen == 11:
			await street_play()
			continue
		if not auto_test and chosen == 10:
			await opening_demo()
			continue
		if not auto_test and chosen >= 6:
			await showcase(chosen)
			continue
		if not auto_test and (chosen >= 0 or index % 9 < 6):
			await special(chosen if chosen >= 0 else index % 9)
			index += 1
			continue
		case_name = ""
		if auto_test:
			table._table_3d._apply_table_style("pixel" if index < 3 else "hd")
			slow = index % 3 == 1
			Settings.ai_speed_fast = index % 3 == 2
		table.motion_rate = 0.25 if slow else 1.0
		table.engine.start_match(RulesConfig.new(), 5248)
		table._refresh_all()
		_display()
		await get_tree().create_timer(0.45, false).timeout
		var ids: Array = table._hand_buttons.keys()
		var tid := int(ids[[4, 9, 13][index % 3]])
		var btn: TextureButton = table._hand_buttons[tid]
		var original: TextureButton = table._hand_buttons[ids[0]]
		var screen: Vector2 = table._player_hand_layer.position + btn.position + btn.size * 0.5
		impacts = 0
		btn.pressed.emit()
		if auto_test:
			var view = table._table_3d._active_view
			var tile: MeshInstance3D = view._landing
			check(impacts == 0, "early clack")
			check(tile != null and tile.has_meta("airborne"), "discard not staged")
			if tile == null:
				get_tree().quit(1)
				return
			var actual: Vector2 = view._camera.unproject_position(tile.position) * view.size / Vector2(view._viewport.size)
			check(actual.distance_to(screen) < 0.2, "wrong projection %s vs %s" % [actual,screen])
			check(table._hand_buttons[ids[0]] == original, "button replaced")
			check(table._hand_buttons.size() == 13, "invalid hand")
			await get_tree().process_frame
			table._refresh_all()
			check(view._landing == tile, "mesh replaced during flight")
			await get_tree().create_timer(1.10, false).timeout
			check(not tile.has_meta("airborne") and is_equal_approx(tile.position.y, view.TILE_H * 0.5 + 0.005), "bad landing")
			check(impacts == 1, "impact count")
			for b in table._hand_buttons.values():
				check(absf(b.position.x - b.get_meta("slot").x) < 0.01, "bad slot")
				check(b.pressed.get_connections().size() == 1, "duplicate listener")
			if index % 3 == 0:
				await verify_cycle(view)
			print("Motion case ", index, " / ", table._table_3d.get_active_style(), " / errors ", errors)
			if index == 5:
				for style in ["pixel", "hd"]:
					table._table_3d._apply_table_style(style)
					for n in range(6):
						Settings.ai_speed_fast = n == 2
						slow = n == 3
						await special(n)
				slow = false
				Settings.ai_speed_fast = false
				await opening_demo()
				await street_play()
				for n in [6,7,8,9,6]:
					await showcase(n)
				print("Verification complete. Errors: ", errors)
				get_tree().quit(1 if errors else 0)
				return
		else:
			await get_tree().create_timer(1.65 if slow else 0.95, false).timeout
		index += 1

func verify_cycle(view) -> void:
	var game: MatchEngine = table.engine
	var retained: MeshInstance3D
	for seat in [1, 2, 3]:
		if game.phase == MatchEngine.Phase.WAIT_CLAIMS:
			for claimant in game.pending_claim_seats.duplicate():
				game.submit_claim(claimant, {"type":"skip"})
		check(game.turn_seat == seat, "unexpected turn")
		table._execute_discard_with_fx(seat, game.drawn_tile_id, false)
		var tile: MeshInstance3D = view._landing
		check(tile.has_meta("airborne"), "opponent flight")
		await get_tree().create_timer(0.29, false).timeout
		check(not tile.has_meta("airborne"), "opponent landing")
		if seat == 1:
			retained = view._river_tiles.values()[0].get_child(0)
		else:
			check(is_instance_valid(retained) and retained.is_inside_tree(), "stable river tile lost")
	check(impacts == 4, "unexpected number of impacts")
	if game.phase == MatchEngine.Phase.WAIT_CLAIMS:
		for claimant in game.pending_claim_seats.duplicate():
			game.submit_claim(claimant, {"type":"skip"})
	table._refresh_all()
	await get_tree().create_timer(0.22, false).timeout
	check(table._hand_buttons.size() == 14, "new draw missing")
	check(view._river_tiles.size() == 4, "river size")

# Isolated deterministic test deals. Reserve the tiles for each example, then
# redistribute the remainder once, so the same physical ID never appears twice.
func deal(g: MatchEngine, n: int) -> void:
	g.start_match(RulesConfig.new(), 5248)
	var cards: Array[int] = [20,32,40,48,56,64,72,80,88,96]
	var reserve: Array[int] = []
	if n < 3:
		cards.append_array([0,8,100] if n == 0 else ([5,6,100] if n == 1 else [5,6,7]))
		reserve.append(4)
	elif n == 3:
		cards.append_array([4,5,6,7])
	elif n == 4:
		cards.append(7)
		reserve.append_array([4,5,6])
		g.melds[0].append({"type":"pon","tiles":[4,5,6],"called_tile":4,"from_seat":3})
	else:
		cards.assign([0,4,8,36,40,44,72,76,80,108,109,110,120,132])
	var pool: Array[int] = []
	for i in range(136):
		var id := (i * 37 + 29) % 136
		if not cards.has(id) and not reserve.has(id):
			pool.append(id)
	g.hands[0] = cards
	for seat in range(1,4):
		g.hands[seat] = pool.slice(0,13)
		pool = pool.slice(13)
	g.dead_wall = pool.slice(0,14)
	g.wall = pool.slice(14)
	g.turn_seat = 3 if n < 3 else 0
	g.drawn_tile_id = 4 if n < 3 else cards.back()
	if n < 3:
		g.hands[3].append(4)

func special(n: int) -> void:
	var g: MatchEngine = table.engine
	case_name = NAMES[n]
	table.motion_rate = 0.25 if slow else 1.0
	var rate: float = table._motion_speed()
	_display()
	deal(g, n)
	table._table_3d._last_state = {}
	table._refresh_all()
	await get_tree().create_timer(0.36, false).timeout
	var src := Vector3.ZERO
	if n < 3:
		table._execute_discard_with_fx(3, 4, false)
		await get_tree().create_timer(0.37/rate, false).timeout
		src = table._table_3d._active_view._landing.position
		var chosen_tiles := [[0,8],[5,6],[5,6,7]]
		for who in g.pending_claim_seats.duplicate():
			if who != 0:
				g.submit_claim(who, {"type":"skip"})
		table._apply_authoritative_claim(0, {"type":["chi","pon","daiminkan"][n], "tiles":chosen_tiles[n]})
	elif n == 3:
		table._apply_authoritative_self_action(0, {"action":"ankan", "tile_type":1})
	elif n == 4:
		table._apply_authoritative_self_action(0, {"action":"shouminkan", "tile_id":7})
		for who in g.pending_claim_seats.duplicate():
			g.submit_claim(who, {"type":"skip"})
		table._refresh_all()
	else:
		table._execute_discard_with_fx(0,132,true)
	var view = table._table_3d._active_view
	if auto_test:
		var moving := 0
		for key in view._meld_tiles:
			var mesh: MeshInstance3D = view._meld_tiles[key].get_child(0)
			if mesh.has_meta("airborne"):
				moving += 1
			if n < 3 and key[1] == 4:
				check(mesh.position.is_equal_approx(src), "claimed tile origin")
		check(moving == [3,3,4,4,1,0][n], "moving count %d in %s" % [moving,case_name])
		if n in [2,3,4]:
			check(table._dora_tile_entries.size() == 2 and table._dora_tile_entries[1].rect.has_meta("flipping"), "indicator missing")
		if n == 5:
			check(g.is_riichi[0] and view._compass_riichi_sticks[0].has_meta("push"), "no stick")
		table._refresh_all()
	await get_tree().create_timer(0.58/rate + (0.0 if auto_test else 0.82), false).timeout
	if auto_test:
		for key in view._meld_tiles:
			var mesh: MeshInstance3D = view._meld_tiles[key].get_child(0)
			check(not mesh.has_meta("airborne") and mesh.position.is_equal_approx(key[3]), "wrong final slot")
			check(mesh.quaternion.angle_to(Basis.from_euler(key[4] * PI / 180.0).get_rotation_quaternion()) < 0.002, "wrong face")
		if n == 5:
			var stick: MeshInstance3D = view._compass_riichi_sticks[0]
			check(stick.visible and stick.position.is_equal_approx(stick.get_meta("rest")), "stick final pose")
		if n in [2,3,4] and table._dora_tile_entries.size() == 2:
			var r: TextureRect = table._dora_tile_entries[1].rect
			check(not r.has_meta("flipping") and r.texture == TileAtlas.get_hand_tex(g.get_dora_indicators()[1],true), "wrong dora face")
		print(case_name, " / ",table._table_3d.get_active_style()," / errors ",errors)

func showcase(n: int) -> void:
	in_show = true
	again = false
	table._clear_cinema()
	table._result_overlay.hide()
	table._busy_waiting = false
	table.motion_rate = 0.25 if slow else 1.0
	table.seat_chars[0] = CharacterRegistry.resolve_character(["sakiko:demon","mutsumi:stage","anon:outfit","rio:default"][n-6])
	var g: MatchEngine = table.engine
	g.start_match(RulesConfig.new(), 789)
	g.first_turn_intact = false
	g.turns_taken[0] = 2
	var ids: Array[int] = []
	match n:
		6: ids.assign([0,1,32,36,68,72,104,108,112,116,120,124,128,132])
		7: ids.assign([0,4,8,36,37,124,125,126,128,129,130,132,133,134])
		8: ids.assign([0,4,8,40,44,48,80,84,88,100,104,112,113,96])
		9: ids.assign([8,12,16,17,20,24,40,44,48,60,64,76,77,56])
	var rest: Array[int] = []
	for i in 136:
		if i not in ids: rest.append(i)
	if n == 9:
		# A declared riichi hand with both an omote and an ura indicator.
		# Swap actual physical tiles into the dead wall; do not fabricate scores.
		g.is_riichi[0] = true
		g.ippatsu_active[0] = true
		g.riichi_sticks = 1
		g.scores[0] -= 1000
		for pair in [[43,4],[48,36]]:
			var idx := rest.find(pair[1])
			if idx >= 0:
				var tmp := rest[pair[0]]
				rest[pair[0]] = rest[idx]
				rest[idx] = tmp
	g.turn_seat = 3 if n==7 else 0
	g.drawn_tile_id = ids.back()
	g.hands[0]=ids.duplicate()
	for s in range(1,4):
		g.hands[s] = rest.slice(0,13)
		rest = rest.slice(13)
	if n==7:
		g.hands[0].pop_back()
		g.hands[3].append(134)
	g.dead_wall = rest.slice(0,14)
	g.wall = rest.slice(14)
	table._refresh_all()
	if n == 6 and not recording: table._deal_motion()
	block.show()
	label.text = "D 配牌    F 出牌    7 国士无双    8 大三元    9 普通    B 大牌    0 轮播    ESC 跳过"
	await get_tree().create_timer(1.08/table.motion_rate if n==6 and not recording else 0.65,false).timeout
	block.hide()
	if n==7:
		table._execute_discard_with_fx(3,134,false)
		await get_tree().create_timer(0.29/table.motion_rate,false).timeout
		for s in g.pending_claim_seats.duplicate():
			if s != 0: g.submit_claim(s,{"type":"skip"})
		table._apply_authoritative_claim(0,{"type":"ron"})
	else:
		table._apply_authoritative_self_action(0,{"action":"tsumo"})
	if g.phase != MatchEngine.Phase.ROUND_OVER:
		check(false,"demo hand rejected: %d"%n)
		get_tree().quit(1)
		return
	if n < 8:
		if auto_test:
			check(is_instance_valid(table._outage),"missing blackout")
			await get_tree().create_timer(0.36,false).timeout
			check(BgmManager.cut_active, "music not muted")
			if n == 7 and is_instance_valid(table._outage): table._outage.finish()
		while is_instance_valid(table._outage):
			if again: table._outage.finish()
			await get_tree().process_frame
	else:
		if auto_test: check(is_instance_valid(table._reveal), "ordinary reveal missing")
		await get_tree().create_timer(1.27/table.motion_rate,false).timeout
		table._show_round_result()
	if auto_test:
		check(not BgmManager.cut_active,"music remained muted")
		check(is_instance_valid(table._tide),"no settlement")
		if is_instance_valid(table._tide):
			var ui = table._tide
			print("Settlement ",n," ",ui.result.rank," ",ui.result.score," ",ui.result.skin," half=",ui.half)
			check(ui.result.tier == ["yakuman","yakuman","normal","big"][n-6],"tier")
			check(ui.half == (n==8),"wrong portrait")
			check(ui.front.size()==1 and ui.under.size()==1,"indicator count")
			check((ui.under[0]!=null)==(n==9),"ura eligibility")
			if n==9:
				check(ui.result.front==["2m"] and ui.result.under==["1p"],"indicator identity")
				check(ui.result.rank.contains("符"),"missing fu")
			check(ui.hand.size() == 14 and ui.result.score == g.last_round_result.deltas[0],"result data mismatch")
			await get_tree().process_frame
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = true
			ev.position = Vector2(85,498)
			ui._gui_input(ev)
			check(ui.expanded,"cannot open details")
			while ui.expanded: ui._gui_input(ev)
			ev.position = Vector2(866,502)
			ui._gui_input(ev)
			check(again,"no next event")
	elif recording:
		await hold_result(n)
	else:
		while not again: await get_tree().process_frame
	table._clear_cinema()
	table._result_overlay.hide()
	block.show()
	in_show = false

func opening_demo() -> void:
	table.motion_rate = 0.25 if slow else 1.0
	table.engine.start_match(RulesConfig.new(), 1763)
	table._refresh_all()
	label.text = "D  配牌与理牌     SPACE  速度     0  轮播     7  役满"
	var ids: Array = table.engine.hands[0].duplicate()
	table._deal_motion()
	if auto_test:
		check(table._opening.hand.size()==14 and table._opening.others.size()==39,"deal counts")
	await get_tree().create_timer(1.04/table.motion_rate,false).timeout
	if auto_test:
		check(ids==table.engine.hands[0],"deal changed IDs")
		for btn in table._hand_buttons.values():
			check(btn.visible and btn.position.is_equal_approx(btn.get_meta("slot")) and is_zero_approx(btn.rotation),"deal slot")
		table._deal_motion()
		table._opening.finish()
		check(table._opening.finished,"deal skip")
	else:
		await get_tree().create_timer(0.60,false).timeout

func hold_result(_n: int) -> void:
	pass

func street_play() -> void:
	var g: MatchEngine = table.engine
	g.start_match(RulesConfig.new(),5248)
	table._busy_waiting = false
	table.motion_rate = 0.25 if slow else 1.0
	table._refresh_all()
	table._deal_motion()
	label.text = "手切  /  摸切      SPACE  速度      TAB  桌面      0  轮播"
	var rate: float = table._motion_speed()
	await get_tree().create_timer(1.15/rate,false).timeout
	var sequence := [0,1,2,3,0,1,2,3,0]
	for turn in sequence.size():
		var seat: int = sequence[turn]
		if g.phase != MatchEngine.Phase.WAIT_SELF_ACTION or g.turn_seat != seat:
			check(false,"unexpected seat in discard reel")
			return
		if seat==0:
			var id := g.drawn_tile_id if turn==4 else int(table._hand_buttons.keys()[4 if turn==0 else 9])
			var b: TextureButton = table._hand_buttons[id]
			b.mouse_entered.emit()
			await get_tree().create_timer(0.28/rate,false).timeout
			b.pressed.emit()
		else:
			table._execute_discard_with_fx(seat,g.drawn_tile_id,false)
		await get_tree().create_timer((0.60 if seat==0 else 0.42)/rate,false).timeout
		if g.phase == MatchEngine.Phase.WAIT_CLAIMS:
			for who in g.pending_claim_seats.duplicate():
				g.submit_claim(who,{"type":"skip"})
			table._refresh_all()
		if g.turn_seat==0: await get_tree().create_timer(0.26/rate,false).timeout
	check(g.discards[0].size()==3 and g.discards[0][1].is_tsumogiri and not g.discards[0][0].is_tsumogiri,"discard reel")
	await get_tree().create_timer(0.32,false).timeout
