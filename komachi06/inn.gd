extends Node2D
const IDS=preload("res://komachi06/actor.gd").IDS
const SAVE="user://komachi06.json"
var state={"incidents31":{},"notes29":{},"gains28":{},"pause28":{},"bonds24":{},"parted24":{},"extras":[0,0,0,0,0,0,0],"weather":0,"layout":[-1,-1,-1,-1,-1,-1,-1,-1],"collection":[],"sand":[],"tint":0,"money":0,"matches":0,"quota":0,"pending":0,"parts":[0,0,0],"keys_open":[false,false,false,false,false],"stock":[2,1,0],"end":[0,0,0,0,0,0,0],"buff":0,"team":[0,1,2,3,4,5,8,7,6],"music":true,"fx":true,"loc":[0,0,0,0,0,0,0,0,0],"beds":[],"breaks":[],"next_bath":0,"outing":[0,0,0],"brews":0,"bottles":[[],[0,0,0],[],[0,0,0]],"day":"","wear":[],"duty":[false,true,true,false,false,false],"plan":[0,1],"owns":[false,false,false,false,false,false,false,false,false],"span":[180,240,360],"water":[false,false,false],"making":[0,1],"goods":[0,0,0,0,0,0,0],"meet":0,"love":[],"last_gift":[],"happy":[],"records":[],"pair":{},"story":-1,"previous":"","mute":false}
var scene_id=0
var time=0.0
var fonts=SystemFont.new()
var images=[]
var rooms=[]
var controls=[]
var note=""
var until=0
var next=0
var labels=["练习桌","和果子","酒坊","种糯米","种草莓","种青梅","普通泡汤"]
var rules=preload("res://komachi06/balance.json").data
var names="绫音 焰 蜜柑 理央 凛月 塞拉菲娜 汐音 祥子 睦 初华 海铃 若麦 爱尔奎特 艾莉丝 希露菲 洛琪希 水仙女人鱼 灯 爱音 乐奈 素世 立希".split(" ")
var panel=Panel.new()
var player=AudioStreamPlayer.new()
var page=0
var target=0
var auto_at=0
var talk_until=0
func now():
	return int(Time.get_unix_time_from_system())
var town_clock23: int = -1
var town_label23: Label
func advance_town23(tick: int):
	if town_clock23<0:
		town_clock23=tick
		return
	var elapsed := maxi(0,tick-town_clock23)
	if elapsed==0:return
	town_clock23=tick
	var gain=Wallet.town_income(state,elapsed)
	if gain>0:
		save()
		if !panel.visible:say(t27("小町营业  +%d 枚")%gain)
		elif page==17:menu(17)
		elif page in [0,7,11]:menu(page)
		elif is_instance_valid(town_label23) and page in [1,2,3,4,5,6,8,9,10,12]:
			town_label23.text=town_label23.text.split("　·　")[0]+t27("　·　%d 枚")%state.money
	elif int(state.town_seconds)%60<elapsed:save()
	if panel.visible and page==11 and is_instance_valid(town_clock_label23):
		town_clock_label23.text=income_tip23()

var town_clock_label23: Label
func income_tip23():
	var left=Wallet.TOWN_SECONDS-int(state.get("town_seconds",0))
	return t27("营业  ·  每 5 分钟 +1 枚   %02d:%02d")%[int(left/60),left%60]

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and world and is_node_ready():
		world.seen=now()
		save()
func save():
	if "--check" in OS.get_cmdline_user_args():return
	if !Wallet.write_state(SAVE,state):say(t27("保存失败"))
var locale27="zh_CN"
var font27:Font=PIXEL19
func t27(key:String)->String:
	return Chat20.tr27(key,locale27)

# Resource data is shared across visits. Localize a copy, keeping keys and saves stable.
func local27(value):
	if value is String:return t27(value)
	if value is Array:return value.map(local27)
	if value is Dictionary:
		var out={}
		for key in value:out[key]=local27(value[key])
		return out
	return value

func _ready():
	var lang=get_node_or_null("/root/I18n")
	if lang:
		locale27=lang.current_locale
		var face=FontVariation.new()
		face.base_font=lang.get_font(locale27)
		for code in Chat20.LANG27:
			if code!=locale27:face.fallbacks.append(lang.get_font(code))
		font27=face
		fonts.fallbacks=[font27]
	if locale27!="zh_CN":
		labels=labels.map(t27)
		roles=roles.map(t27)
		names=t27(" ".join(names)).split(" ")
		rules=local27(rules)
	add_child(chat20)
	scale=Vector2(2,2)
	fonts.font_names=PackedStringArray(["Microsoft YaHei","PingFang SC","Noto Sans CJK SC","Droid Sans Fallback"])
	for i in 22:
		state.wear.append(0)
		state.love.append(0)
		state.happy.append(0)
		state.last_gift.append(0)
	state.meet=now()+65
	add_child(player)
	for i in 3:state.beds.append({"op":0,"n":0,"wait":now()+i*2.3,"wet":0,"plots":[null,null,null,null,null,null,null,null,null],"face":0,"last":0})
	for i in 9:state.breaks.append({"stop":0,"kind":1})
	if !"--check" in OS.get_cmdline_user_args():
		var obj=Wallet.read_state(SAVE)
		if obj is Dictionary:
			state.merge(obj,true)
			if obj and Wallet.read_one(SAVE)==null:say(t27("已从上一次备份恢复"))
		else:say(t27("存档读取失败，已暂停写入"))
	if !(state.bonds24 is Dictionary):state.bonds24={}
	if !(state.incidents31 is Dictionary):state.incidents31={}
	if !(state.notes29 is Dictionary):state.notes29={}
	for id29 in state.notes29.keys():
		var j29=IDS.find(id29)
		if j29<0:continue
		var stored29=get_notes29(j29)
		if !stored29:state.notes29.erase(id29)
		else:state.notes29[id29]=stored29
	if !(state.gains28 is Dictionary):state.gains28={}
	if !(state.pause28 is Dictionary):state.pause28={}
	for k in state.pause28.keys():
		if typeof(state.pause28[k]) not in [TYPE_INT,TYPE_FLOAT]:state.pause28.erase(k)
	for field in ["love","wear","happy","last_gift"]:
		while state[field].size()<IDS.size():state[field].append(0)
		for j in IDS.size():state[field][j]=int(state[field][j])
	while state.owns.size()<18:state.owns.append(false)
	while state.keys_open.size()<rules.unlock.size():state.keys_open.append(false)
	while state.goods.size()<rules.recipes.size():state.goods.append(0)
	while state.bottles.size()<rules.recipes.size():state.bottles.append([0,0,0])
	while state.loc.size()<18:state.loc.append(0)
	if state.day!=Time.get_date_string_from_system():
		dress()
		save()
	state.sand=state.sand.filter(func(q):return int(q[0])!=6 or Vector2(q[1],q[2]).distance_to(Vector2(418,149))>=37)
	setup_world()
	load_floor15()
	assets()
	scene_id=5
	for legacy in [35,45]:settle16(legacy)
	scene_id=0
	if state.owns[5] and !"--check" in OS.get_cmdline_user_args() and now()-world.get("door",0)>2:
		sound(12)
		world.door=now()
		next_sfx[1]=now()+30
	for r in ["inn","farm","spa","sakura","alley","summer","coast","cafe","winter","zen","lux0","lux1","lux2","lux3"]:rooms.append(load("res://komachi06/rooms/"+r+".png"))
	for path in ["","yukata/","bath/"]:
		for id in IDS:
			var tex=load("res://komachi06/"+path+id+".png")
			assert(tex.get_size()==Vector2(768,192))
			images.append(tex)
			rims.append(load("res://komachi06/rim/"+path+id+".png"))
	var ui=CanvasLayer.new()
	add_child(ui)
	init_hud(ui)
	town_clock23=int(Time.get_ticks_msec()/1000)
	panel.hidden.connect(func():
		if page==5:
			for id in glow:glow[id][0]=time)
	if "--check" in OS.get_cmdline_user_args():
		state.duty.fill(false)
		task(0)
		state.end[0]=1
		_process(.01)
		assert(state.money==0)
		assert(Wallet.award(state,1,1,4)==24)
		assert(Wallet.award(state,1,1,4)==0)
		assert(Wallet.award(state,2,2,4)==16)
		learn(0)
		assert(state.money==8)
		work(2,4,1,0)
		state.beds[2].plots[4].end=1
		work(2,4,2,0)
		assert(state.goods[6]==1)
		order_item(0)
		put(0)
		put(1)
		cook()
		assert(state.end[1]>now())
		for j in 10:menu(j)
		for j in 5:shop_select(j)
		shelf_toggle()
		shelf_toggle()
		shop_tab=0
		for k in 4:
			open_shelf(k)
			open_shelf(k,1 if k==1 else 0)
		for j in 3:poke(0)
		assert(speaker==0)
		panel.hide()
		state.money=360
		layout(4)
		choose_place(0)
		assert(covered(0) and !covered(2))
		layout(8)
		assert(occupied(8,0))
		choose_place(1)
		assert(covered(2) and state.money==0)
		state.stock=[30,30,30]
		state.money=2000
		state.end[1]=0
		for item in range(7,13):
			learn(item-2)
			assert(knows(item))
			make(item)
			var job=station(item)
			assert(state.end[job]>now())
			state.end[job]=1
			next=0
			_process(.01)
			assert(state.goods[item]==1)
			if job==2:assert(state.bottles[item].count(1)==1)
		gift_toggle()
		give(7)
		assert(state.goods[7]==0)
		grade=state.bottles[12].find(1)+1
		sell(12)
		assert(state.goods[12]==0)
		layout(15)
		choose_place(0)
		assert(state.night)
		encounter()
		assert(state.firefly==1)
		panel.hide()
		state.owns.fill(true)
		state.goods[0]=1
		cast=[{"id":0,"x":120,"y":170,"clip":64}]
		var press=InputEventMouseButton.new()
		press.button_index=MOUSE_BUTTON_RIGHT
		press.position=Vector2(240,300)
		press.pressed=true
		_unhandled_input(press)
		assert(panel.visible and target==0 and page==12)
		panel.hide()
		press.button_index=MOUSE_BUTTON_LEFT
		_unhandled_input(press)
		held_at=time-.55
		_process(.01)
		assert(panel.visible and target==0 and page==12)
		hand(0,0)
		assert(state.goods[0]==0)
		menu(13)
		menu(14)
		panel.hide()
		state.money=200
		try_home(0)
		hs=0
		anchor15=Vector2(240,157)
		set_home()
		assert(state.money==200 and hp==0)
		anchor15=Vector2(135,80)
		set_home()
		assert(state.money==36 and at15(0)==Vector2(135,80))
		try_home(0)
		anchor15=Vector2(72,256)
		set_home()
		assert(state.money==36 and at15(0)==Vector2(72,256))
		for place in range(1,10):
			var id15=30+place
			var cash15=state.money
			state.money=300
			try_home(id15)
			hs=0
			anchor15=Vector2(89,253)
			set_home()
			assert(at15(id15)==Vector2(89,253))
			for col16 in 3:
				var item16=50+col16*10+place
				state.money=400
				try_home(item16)
				hs=0
				anchor15=Vector2([144,308,372][col16],263)
				set_home()
				assert(paid15(item16) and at15(item16)==Vector2([144,308,372][col16],263))
				assert(state.money==400-price15(item16))
			state.money=cash15
		menu(15)
		travel(0)
		zen_tool(10)
		etch(Vector2(160,199),true)
		etch(Vector2(334,189),false)
		assert(state.sand.size()==rules.sample.size()+1)
		zen_tool(8)
		menu(15)
		panel.hide()
		state.extras.fill(1)
		assert(crowd(0).size()==6 and crowd(1).size()==3 and crowd(2).size()==2)
		for i in 10:
			scene_id=i
			motion.clear()
			if i>=3 and i<=8 and crowd(i).size()==2:
				var ppl=crowd(i)
				var key=pair_key(ppl[0],ppl[1])
				world.meeting={"r":i,"a":ppl[0],"b":ppl[1],"idx":0,"key":key,"start":now()-5,"done":false}
				world_tick()
				assert(world.meeting.done)
			if i==9:
				world.meeting={}
				var src=3 if crowd(3).size()==2 else 4
				var ppl=crowd(src)
				world.rest={"r":src,"ids":ppl,"at":now()-21,"exit":now()+30,"cat":false,"flower":true,"mark":false}
				for id in ppl:send_to(id,9,now()-21)
				world_tick()
				assert(world.flower>now())
			await get_tree().process_frame
			await get_tree().process_frame
			for a in cast:assert(where(a.id)==i)
		world.rest.exit=now()-1
		world_tick()
		for j in 120:
			for item in world.guests.values():
				if item.has("leave"):item.leave.until=now()-1
			world.swap=now()-1
			world_tick()
			var total=crowd(-1).size()
			for k in 10:total+=crowd(k).size()
			assert(total==22)
			for id in world.guests:world.guests[id].at=now()-20
		for item in world.guests.values():
			if item.has("leave"):item.leave.until=now()-1
		world.swap=now()+24
		world_tick()
		for item in world.guests.values():item.at=now()-20
		state=JSON.parse_string(JSON.stringify(state))
		setup_world()
		assert(crowd(0).size()==6 and crowd(1).size()==3)
		menu(4)
		for test_room in [2,7]:
			scene_id=test_room
			if crowd(scene_id):
				target=crowd(scene_id)[0]
				menu(16)
				if test_room==7:
					state.money=7
					assert(page==17)
					confirm19()
				advance_near()
				animate_near()
				assert(near_data.pics.size()==6)
				assert(near_data.art.position==near_data.base.round())
				advance_near()
				if test_room==2:
					assert(wait16()>0)
					target=crowd(2)[-1]
					menu(16)
					assert(page==12 and invite_button16.disabled)
					panel.hide()
		menu(15)
		panel.hide()
		scene_id=4
		motion.clear()
		await get_tree().create_timer(1.25).timeout
		state.fx=false
		state.music=false
		for child in get_children():
			if child is AudioStreamPlayer:
				child.stop()
				child.stream=null
		await get_tree().create_timer(.35).timeout
		print("66 sheets + 10 scenes OK")
		get_tree().quit()
func say(s):
	note=s
	until=now()+5
func click(i):
	drawer.hide()
	if hp>=0:
		if i==8:cancel15()
		elif i==10 and hs>=0:set_home()
		return
	if editing>=0:
		if i==10 and candidate>=0:choose_place(candidate)
		elif i==8:choose_place(-1)
		return
	if i==13:
		leave()
		return
	if i==14:menu(13)
	elif i==15:menu(14 if scene_id==0 else 15)
	elif i>=16:zen_tool(i-16)
	elif i<3:
		if i<0:i=-i
		stroke=[]
		if i==scene_id:return
		exchange={}
		holding=-1
		talk_until=0
		spa_list.clear()
		speech_end=0
		motion.clear()
		cast.clear()
		if i==0 and state.owns[5] and now()-world.get("door",0)>2:
			world.door=now()
			sound(12)
			next_sfx[1]=now()+30
		scene_id=i
		entered=time
		mix_audio()
	elif i==3:
		glow.clear()
		menu(5)
	elif i==4:
		var old=state.wear.duplicate()
		dress()
		for k in 22:
			if old[k]!=state.wear[k]:glow[k]=[time,old[k]]
	elif i==5:state.duty.fill(state.duty.has(false))
	elif i==6:shop_select(0)
	elif i==7:open_shelf(0)
	elif i==11:menu(4)
	elif i==12:menu(6)
	else:
		var k=scene_id*3+i-8
		if k==1 or k==2:menu(k)
		else:task(k)
	save()
func task(i):
	if i>=7:return
	if i>=3 and i<=5:plot(i-3)
	elif !state.end[i]:state.end[i]=now()+(rules.round if i==0 else 60)
func station(i):return 2 if i in [1,3,10,11,12] else 1
func duration(i):return int(ceil(rules.recipes[i][2]*(.8 if state.owns[5+station(i)] else 1)))
func value(i):return int(round((rules.recipes[i][3]+(2 if state.owns[1] else 0))*(1+.25*(grade-1) if station(i)==2 else 1)))
func can(i):
	if !knows(i):return false
	for n in 3:
		if state.stock[n]<rules.recipes[i][1][n]:return false
	return !state.end[station(i)]
func make(i):
	if !can(i):return
	var k=station(i)
	for n in 3:state.stock[n]-=rules.recipes[i][1][n]
	state.making[k-1]=i
	state.end[k]=now()+duration(i)
	if k==1 and scene_id==0 and !"--check" in OS.get_cmdline_user_args():
		sound(9)
		get_tree().create_timer(2.25).timeout.connect(func():
			if scene_id==0 and state.end[1]:sound(10))
	save()
func _input(event):
	if event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		if is_instance_valid(sheet20):dismiss20()
		elif panel.visible:panel.hide()
		elif drawer.visible:toggle_drawer19()
		elif editing>=0:choose_place(-1)
		elif hp>=0:cancel15()
		else:return
		get_viewport().set_input_as_handled()
		return
	if panel.visible and page==16 and event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		if react19(panel.get_global_transform_with_canvas().affine_inverse()*event.position):
			get_viewport().set_input_as_handled()
			return
	if drag15 and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and !event.pressed:
		input15(event)
		get_viewport().set_input_as_handled()
func _process(delta):
	framesec=min(delta,.1)
	time+=framesec
	step_pair32()
	if page==16 and panel.visible:animate_near()
	if holding>=0:
		if panel.visible or editing>=0:holding=-1
		elif time-held_at>=.5:open_gift(holding)
	queue_redraw()
	gardens()
	if next==now():return
	next=now()
	advance_town23(int(Time.get_ticks_msec()/1000))
	if panel.visible and page==12:refresh_invite16()
	if panel.visible and page==8:refresh_farm19()
	ambience()
	var order=[6,0,1,2] if state.end[6]<=state.end[0] else [0,6,1,2]
	for i in order:
		if state.end[i] and state.end[i]<=next:
			state.end[i]=0
			if i==6:
				state.buff=4 if state.owns[3] else 3
				say(t27("泡汤归来，麻将奖金加成"))
			elif i==0:
				say(t27("练习结束 · 营业收入可在背包查看"))
			else:
				var item=int(state.making[i-1])
				state.goods[item]+=1
				say(rules.recipes[item][0]+t27("已装盒")+quality(item))
				rest(6+i)
			save()
			if panel.visible and page not in [16,17,18]:menu(page)
	world_tick()
	var traveling=crowd(-1).size()+world.guests.values().filter(func(g):return g.has("leave")).size()
	controls[11].tooltip_text=t27("%d 人出行")%traveling
	if page==4 and panel.visible:
		var sc=panel.get_child(-1)
		if sc is ScrollContainer:refresh_journal(sc.get_child(0))
	if panel.visible or editing>=0:return
	automate()
	if next>=state.meet:encounter(1 if state.owns[15] and state.get("night",false) and !state.get("firefly",0) else randi_range(0,2))
func menu(k):
	end_chat20()
	if k==16 and scene_id==7 and !paying19:
		cup19=0
		cake19=-1
		k=17
	near_data={}
	drawer.hide()
	holding=-1
	if k==15 and page!=15:tab15=clampi(scene_id,1,9)
	page=k
	for child in panel.get_children():
		panel.remove_child(child)
		child.queue_free()
	panel.scale=Vector2(1.2,1.2) if k==16 else Vector2.ONE
	panel.position=Vector2.ZERO if k==16 else Vector2(80,45)
	panel.size=Vector2(800,450)
	panel.show()
	panel.clip_contents=true
	if k==18:
		config_page20()
		return
	if k==17:
		order_page19()
		return
	if k not in [0,7,16]:
		paint(2,2,796,52,"294843")
		paint(2,53,796,2,"c69c6e")
	if k==16:
		open_near()
		return
	if k==15:
		local_shop()
		return
	if k==13:
		button_at(t27("各地陈设 · 季节"),436,15,202,menu.bind(15))
		line(t27("小町出游   ·   ")+rules.places[scene_id],26,22,22)
		button_at(t27("关闭"),686,16,90,panel.hide)
		for j in 10:
			var x=12+(j%5)*156
			var y=83+int(j/5)*168
			var a=TextureRect.new()
			a.texture=rooms[j]
			a.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			a.position=Vector2(x,y)
			a.size=Vector2(146,82)
			panel.add_child(a)
			button_at(rules.places[j],x,y+89,146,travel.bind(j))
		return
	if k==14:
		furnish()
		return
	if k in [0,7]:
		showcase(k)
		return
	town_label23=line([t27("商店"),t27("和果子铺"),t27("酒坊"),t27("礼盒"),t27("小町手账"),t27("排班"),t27("声音"),t27("解锁"),t27("选格"),t27("备料"),t27("模拟结算"),t27("小町背包"),t27("送给")+names[target]][k]+t27("　·　%d 枚")%state.money,25,17,21)
	button_at(t27("关闭"),703,13,75,panel.hide)
	if k==12:direct_menu()
	elif k==6:
		for i in 3:
			var key=["music","fx","mute"][i]
			line([t27("场景音乐"),t27("物件和流水"),t27("角色拟声")][i],58,85+75*i,20)
			button_at(t27("开") if state[key]!=(i==2) else t27("关"),565,82+75*i,135,toggle_audio.bind(key))
		line(t27("小町选曲"),58,296,18)
		for i in 4:
			var b=button_at([t27("自动 · 随场景"),t27("雀庄"),t27("庭院"),t27("雪见汤")][i],58+i*171,339,158,choose_music18.bind(i))
			b.disabled=i==state.get("music_pick",0)
		line(t27("只调整小町。牌桌选曲可在麻将设置的「音量」页更改。") if is_main() else t27("开启场景音乐后生效。"),58,392,15)
	elif k==5:board()
	elif k==11:cabinet()
	elif k==8:plot_menu()
	elif k==9:prep_menu()
	elif k==10 and !is_main():
		line(t27("仅供独立试玩。正式版按整场麻将名次发放。"),35,80)
		for i in 4:button_at(t27("第 %d 名 · %d 枚")%[i+1,[24,16,8,4][i]],200,130+i*55,360,trial.bind(i+1))
	elif k<=2:
		line(t27("糯米 %d    草莓 %d    青梅 %d")%state.stock,28,57)
		var y=93
		for i in rules.recipes.size():
			if i==6 or station(i)!=k:continue
			var r=rules.recipes[i]
			var need=""
			for n in 3:
				if r[1][n]:need+=[t27("糯米"),t27("草莓"),t27("青梅")][n]+" ×%d  "%r[1][n]
			dish(i,24,y,42)
			line(r[0]+"　"+need+t27("　%d 秒　%d 枚")%[duration(i),value(i)],81,y,15)
			line(r[4],81,y+21,13)
			button_at(t27("解锁") if !knows(i) else (t27("备料") if can(i) else (t27("制作中") if state.end[k] else t27("缺材料"))),657,y,110,order_item.bind(i)).disabled=knows(i) and !can(i)
			y+=44
		button_at(t27("查看礼盒"),30,404,140,menu.bind(3))
	elif k==3:
		line(t27("待兑 %d　额度 %d")%[state.pending,state.quota],370,20,15)
		button_at(t27("上一位"),25,62,90,select_person.bind(-1))
		button_at(t27("下一位"),125,62,90,select_person.bind(1))
		line(t27("%s　好感 %d　最爱 %s　%s")%[names[target],state.love[target],rules.recipes[int(rules.likes[target])][0],t27("开心") if state.happy[target]>now() else ""],224,66,15)
		button_at(t27("酒 · ")+"★".repeat(grade)+t27("  切换"),598,62,175,cycle_grade)
		button_at(t27("经典") if gift_more else t27("新品"),230,12,112,gift_toggle)
		for i in (range(7,13) if gift_more else range(7)):
			var y=108+(i%7)*45
			var count=state.bottles[i][grade-1] if station(i)==2 else state.goods[i]
			dish(i,25,y,43)
			var title=rules.recipes[i][0]+"  × %d"%count
			if station(i)==2:title+=t27("   一/二/三星  %d / %d / %d")%state.bottles[i]
			line(title,80,y+6,14)
			button_at(t27("送礼"),470,y,105,give.bind(i)).disabled=!count
			button_at(t27("寄售 %d 枚")%value(i),604,y,135,sell.bind(i)).disabled=!count
	else:
		var scroll=ScrollContainer.new()
		scroll.position=Vector2(25,63)
		scroll.size=Vector2(750,357)
		panel.add_child(scroll)
		var l=Label.new()
		l.add_theme_font_override("font",fonts)
		ink19(l)
		var paper=StyleBoxFlat.new()
		paper.bg_color=Color("f5e6c8")
		paper.border_color=Color("b98c64")
		paper.set_border_width_all(4)
		paper.set_content_margin_all(15)
		l.custom_minimum_size=Vector2(728,0)
		l.add_theme_stylebox_override("normal",paper)
		l.add_theme_color_override("font_color",Color("664637"))
		l.add_theme_constant_override("line_spacing",6)
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		refresh_journal(l)
		scroll.add_child(l)
func refresh_journal(l):
	var text15=t27("◇  小町足迹\n")+"\n".join(world.get("routes",[]))+t27("\n\n◇  小町里的羁绊\n")
	for key in state.pair:
		var ab=key.split("-")
		text15+="%s × %s    ♥ %d\n"%[names[int(ab[0])],names[int(ab[1])],state.pair[key]]
		if close24(key):text15=text15.trim_suffix("\n")+t27("  ·  有点暧昧\n")
	if state.bonds24:
		text15+=t27("\n◇  和我的约定\n")
		for j in IDS.size():
			if bond24(j):text15+=names[j]+suffix24(j)+"\n"
	text15+=t27("\n◇  此刻大家在哪里\n")
	for r in [0,1,2,3,4,5,6,7,8,9,-1]:
		var labels11=crowd(r).map(location_label)
		text15+=(rules.places[r] if r>=0 else t27("在路上"))+"   "+(", " if locale27=="en" else "、").join(labels11)+"\n"
	text15+=t27("\n◇  日常\n")+"\n\n".join(state.records)
	if text15!=l.text:l.text=text15
func order_item(i):
	if !knows(i):
		shop_select(4 if station(i)==2 else 3)
		return
	selected=i
	tray.clear()
	menu(9)
func select_person(d):
	target=posmod(target+d,22)
	menu(3)
func sell(i):
	if !spend(i):return
	state.pending+=value(i)
	Wallet.redeem(state)
	save()
	menu(3)
func give(i):
	if !spend(i):return
	var fav=rules.likes[target]==i
	var recent=now()-state.last_gift[target]<120
	state.last_gift[target]=now()
	gift_id=target
	gift_start12=time
	state.love[target]=min(100,state.love[target]+(1 if recent else (5 if fav else 3))+(grade-1 if station(i)==2 else 0))
	state.happy[target]=now()+300
	panel.hide()
	var s=rules.thanks[target] if fav else t27("我想把这一份带到窗边慢慢吃。")
	if station(i)==2:s=t27("瓶子上的小纸签是你写的吗？我想留作纪念。")
	if i>=7:s=rules.replies[i-7]
	if recent:s=t27("已经收到好多了。下一份留给大家吧。")
	if rules.giftVoice[target]!=null:
		s=rules.giftVoice[target][3 if recent else (2 if station(i)==2 else (0 if fav else 1))]
	tell(target,-1,names[target]+"　"+s+t27("\n收到")+rules.recipes[i][0]+t27("　好感 %d / 100")%state.love[target],[s],"",true,i)
func encounter(site=scene_id):
	var pool=[]
	var slots=crowd(site)
	for u in slots:
		for v in slots:
			if u>=v:continue
			var a=u
			var b=v
			var key="%d-%d"%[min(a,b),max(a,b)]
			if key==state.previous:continue
			for _j in ((4 if rules.world[a]==rules.world[b] else 1)*(30+mini(30,state.pair.get(key,0)))):pool.append([a,b,key])
	if !pool:
		state.meet=now()+35
		return
	var p=pool.pick_random()
	var a=p[0]
	var b=p[1]
	var key=p[2]
	if randf()<.5:
		a=p[1]
		b=p[0]
	var caption32=""
	var gift=randf()<.28
	state.story=(int(state.story)+randi_range(1,2))%3
	var s=rules.stories[site][int(state.story)]
	if gift:
		s=[[t27("一枚枫叶书签"),t27("一只手缝香囊"),t27("一颗星形石子")].pick_random()+t27("，给你。"),t27("那我可要好好收着了。")]
		state.happy[b]=now()+300
	else:
		for sp in rules.special:
			if sp[0]==min(a,b) and sp[1]==max(a,b):
				a=int(sp[0])
				b=int(sp[1])
				s=[sp[2],sp[3]]
	if !gift and close24(key) and randf()<.4:s=beat24(a,b)
	if site==1 and state.owns[15] and state.get("night",false) and (!state.get("firefly",0) or randf()<.45):
		var f=int(state.get("firefly",0))
		s=rules.night_lines[f%3]
		caption32=t27("赏萤")
		state.firefly=f+1
		gift=false
	elif !gift and randf()<.25:
		if site==0:
			state.stock[0]+=1
			caption32=t27("糯米 +1")
			s=[t27("米袋里还剩一点，够不够？"),t27("够啦，我去洗糯米。")]
		if site==1:
			var helped=false
			for n in 3:
				for plant in state.beds[n].plots:
					if plant!=null and plant.end>now()+15:
						plant.end-=15
						caption32=t27("提前 15 秒")
						s=[t27("这株也归我浇吧。"),t27("我来扶水壶！")]
						helped=true
						break
				if helped:break
			if !helped:
				state.stock[1]+=1
				caption32=t27("草莓 +1")
				s=[t27("叶子底下还藏了一颗！"),t27("明天做大福吧。")]
		if site==2:
			state.buff=min(4,state.buff+1)
			caption32=t27("汤泉剩 %d 桌")%state.buff
			s=[t27("我替你留了靠窗的位子。"),t27("能看见雪的那个？")]
	state.previous=key
	state.pair[key]=min(100,state.pair.get(key,0)+(3 if gift else 1))
	state.meet=now()+randi_range(150,300)
	var msg=names[a]+"　"+s[0]+"\n"+names[b]+"　"+s[1]+("  "+caption32 if caption32 else "")+"　♥ %d"%state.pair[key]
	if scene_id==site and !panel.visible and now()>talk_until and now()>world.mute_to and randf()<.48:
		world.mute_to=now()+105
		tell(a,b,msg,s,t27("赠礼") if gift else caption32,gift)
	else:
		world_record(msg)
		save()
func tell(a,b,msg,words,caption,gift,food=-1):
	state.records.push_front(msg)
	if state.records.size()>36:state.records.pop_back()
	save()
	talk_until=now()+9
	until=talk_until
	note=""
	show_pair32(a,b,words,caption,gift,food)
	chirp(a)
	if b>=0:get_tree().create_timer(.8).timeout.connect(chirp.bind(b))
func chirp(id):
	if state.mute:return
	var stream=AudioStreamWAV.new()
	stream.mix_rate=22050
	stream.format=AudioStreamWAV.FORMAT_16_BITS
	var data=PackedByteArray()
	var beat=int(22.05*rules.tone[id][1])
	data.resize(beat*10)
	var phase=0.0
	for i in 5*beat:
		var f=(i%beat)/float(beat)
		phase+=TAU*(rules.tone[id][0]+90*f+30*(int(i/beat)%3))/22050.0
		data.encode_s16(2*i,int(2100*sin(phase)*sin(PI*f)*exp(-3*f)))
	stream.data=data
	player.stream=stream
	player.play()
# Flush each group before its foreground scenery. Keep hit testing in paint order.
var people_to_draw: Array = []
func flush_people():
	people_to_draw.sort_custom(func(a,b):return a.depth<b.depth if a.depth!=b.depth else a.slot<b.slot)
	for row in people_to_draw:
		row.paint.call()
		if row.effect.is_valid():row.effect.call()
	people_to_draw.clear()

func person(i,x,y,face=0,d=-1,bath=false,clip=64,light=-1.0,effect:Callable=Callable(),waterline=null):
	var id=int(state.team[i]) if i<9 else int(i-9)
	if where(id)!=scene_id:return
	if toy and toy.j==i and toy.room==scene_id:
		x=toy.x
		y=toy.y+round(2*sin((toy.stop-time)*4))
		face=-1 if x>pos(toy.i).x else 1
		d=-1
		clip=64
	if scene_id==0:y=aisle15(i,x,y)
	if scene_id!=2:
		var dest=Vector2(x,y)
		if i>=9 and motion.has(i) and time-motion[i].get("seen",time)>1:motion.erase(i)
		if !motion.has(i):motion[i]={"pos":dest,"path":0.0,"side":0}
		var m=motion[i]
		m.seen=time
		var diff=dest-m.pos
		if abs(diff.x)>32:m.side=sign(diff.x)
		elif abs(diff.x)<2 or diff.x*m.side<0:m.side=0
		var step=min(diff.length(),(51 if i>=9 else 37)*framesec)
		m.pos=m.pos.move_toward(dest,step)
		if step>0:
			m.path+=min(step,framesec*22)
			d=m.path
			if m.side:face=m.side
			elif abs(diff.x)>.01 and abs(face)==1:face=sign(diff.x)
			clip=64
		else:
			m.side=0
			if d>=0:d=m.path
			else:m.path=0
		x=m.pos.x
		y=m.pos.y
	# Use the interpolated position before hops. A submerged sprite has a hidden foot offset.
	people_to_draw.append({"depth":roundi(y if waterline==null else waterline),"slot":i,
		"paint":paint_person.bind(id,x,y,face,d,clip,light),"effect":effect})

func paint_person(id,x,y,face,d,clip,light):
	var ground_y := roundi(y)
	cast.append({"id":id,"x":x,"y":y,"clip":clip})
	if pats.has(id):
		var age=time-pats[id].last
		if age<.34:
			var hop=round((3 if clip<64 else 7)*sin(PI*age/.34))
			y-=hop
			if clip<64:clip+=hop
	var joy=time-gift_start12 if id==gift_id else 10.
	if joy<1.45:
		face=0
		d=-1
		var jump=round((4 if clip<64 else 8)*sin(PI*fmod(joy,.4)/.4)) if joy<.8 else 0.
		y-=jump
		if clip<64:clip+=jump
		for j in 3:
			var p=(joy-j*.19)/1.06
			if p>0 and p<1:
				var hx=x+(j-1)*(10+p*8)
				var hy=y-(41 if clip<64 else 53)-p*17
				for h in [[-3,0,2],[1,0,2],[-4,1,8],[-3,3,6],[-2,4,4],[-1,5,2]]:box(hx+h[0],hy+h[1],h[2],2,"ffbbca" if j==1 else "f17a89")
	var f=4+int(d/2)%8 if d>=0 else int(sin(time*2.4+id)>0)+2*int(face!=2 and fmod(time+id*0.9,2.7+id*.096)<.14)
	var foot_y := roundi(y)
	var facing_scale := Vector2(-1 if face<0 else 1,1)
	var h=clip
	var shine=glow.get(id,[-100,0])
	var elapsed=time-shine[0]
	var z=(light-.26)/1.03 if scene_id==2 else (1.0 if panel.visible else elapsed/.96)
	var old=int(state.wear[id]) if scene_id==2 else int(shine[1])
	var dest_style=2 if scene_id==2 else int(state.wear[id])
	var progress=clamp(z,0,1)
	var power=sin(PI*progress)
	var cut=round(h*smoothstep(0,1,progress))
	if scene_id==4:
		# Anchor the wet pavement to the walking lane. Match the reflection's vertical scale.
		const REFLECT_Y := 0.82
		var mirror_y := ground_y + roundi((ground_y-foot_y)*REFLECT_Y)
		draw_set_transform(Vector2(round(x),mirror_y),0,facing_scale)
		for n in range(0,51,2):
			var shift=round((.4+n*.019)*sin(time*2+n*.6+x))
			draw_texture_rect_region(images[dest_style*22+id],Rect2(-32+shift,2+round(n*REFLECT_Y),64,2),Rect2(f*64,abs(face)*64+58-n,64,2),Color(1,1,1,.58*(1-n/72.)))
	draw_set_transform(Vector2(round(x),foot_y),0,facing_scale)
	for part in 2:
		var top=cut if part else 0
		var span=h-cut if part else cut
		if span<=0:continue
		var idx=(old if part else dest_style)*22+id
		var dst=Rect2(-32,-60+top,64,span)
		var src=Rect2(64*f,64*abs(face)+top,64,span)
		if power>.01:draw_texture_rect_region(rims[idx],dst,src,Color(1,1,1,.59*power))
		draw_texture_rect_region(images[idx],dst,src)
		if scene_id==1 and state.owns[15] and state.get("night",false) and editing<0:
			var aim=pos(15)-Vector2(0,21)
			if x<90:aim=Vector2(40,101)
			var heat=maxf(0,1-aim.distance_to(Vector2(x,y-30))/139.)
			var shift=32 if (aim.x>x)!=(face<0) else 0
			if heat>0:draw_texture_rect_region(rims[idx],Rect2(-32+shift,dst.position.y,32,span),Rect2(src.position.x+shift,src.position.y,32,span),Color(1,.72,.41,heat*.51))
	if power>.01:
		for k in 9:
			var a=k*2.4+z*4
			var xx=round((13+3*sin(k))*cos(a))
			var yy=round(-60+cut+4*sin(a)+4*cos(k))
			draw_rect(Rect2(xx,yy,2,1),Color(1,.98,.86,power))
			if k%3==0:draw_rect(Rect2(xx,yy-1,1,3),Color(1,1,.92,power))
	draw_set_transform(Vector2.ZERO)

	if joy>=1.45 and state.happy[id]>now():
		box(x+11,y-57,3,3,"eb8288")
		box(x+15,y-57,3,3,"eb8288")
		box(x+12,y-55,5,3,"eb8288")
func stroll(i,a,b,y):
	var w=b-a
	var d=fmod((time+i*3.37)*20,2*w+124)
	var rev=d>=w+62
	d=fmod(d,w+62)
	person(i,b-min(w,d) if rev else a+min(w,d),y,(-1 if rev else 1) if d<w else (0 if rev else 2),d if d<w else -1)
func box(x,y,w,h,col):
	draw_rect(Rect2(x,y,w,h),Color(col))
func _draw():
	toy_time()
	cast.clear()
	draw_texture_rect(rooms[scene_id],Rect2(0,0,480,270),false)
	sync_controls18()
	if scene_id in [1,2]:local_decor()
	if scene_id==0:parlor()
	elif scene_id==1:farm_draw()
	elif scene_id==2:spa_draw()
	elif scene_id==9:sand_draw()
	else:walk_town()
	if scene_id!=0:draw_items15(floor_line15(),300)
	if hp>=0:preview15()
	chatter()
	if editing>=0:
		for i in 3:controls[i+8].visible=false
		controls[8].visible=true
		controls[10].visible=true
		controls[8].text=t27("取消")
		controls[10].text=t27("点击地面试摆") if candidate<0 else (t27("确认摆放") if state.owns[editing] else t27("购买 %d 枚")%rules.furniture[editing][2])
		grid()

# A HUD-only event view. Values are snapshots taken after settlement, never rewards.
var vignette32={}
func label32(parent,words,x,y,ink):
	var l=Label.new()
	ink19(l)
	l.position=Vector2(x,y)
	l.text=words
	l.add_theme_color_override("font_color",Color(ink))
	parent.add_child(l)
	return l

func sprite32(parent,id,x,y):
	var atlas=AtlasTexture.new()
	var style=2 if scene_id==2 else int(state.wear[id])
	atlas.atlas=images[style*22+id]
	atlas.region=Rect2(0,0,64,64)
	atlas.filter_clip=true
	var icon=TextureRect.new()
	icon.texture=atlas
	icon.size=Vector2(64,64)
	icon.position=Vector2(x,y)
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon

func width32(s):
	return ceili(font27.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x)

func show_pair32(a,b,words,caption,gift,food):
	clear_pair32()
	var pair=b>=0
	var head=caption
	if pair:
		var key=pair_key(a,b)
		head=rules.places[scene_id]+" · "+(caption if caption else t27("偶遇"))
		head+="    "+t27("两人好感")+" %d/100"%int(state.pair.get(key,0))
		if close24(key):head+=t27("  ·  有点暧昧\n").strip_edges(false,true)
	else:
		head=rules.recipes[food][0]+t27("　好感 %d / 100")%int(state.love[a])
	var card=Panel.new()
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel",lacquer19("1f2935","d1a875"))
	hud.add_child(card)
	var count=2 if pair else 1
	var ids=[a,b]
	var col=width32(names[a])
	if pair:col=maxi(col,width32(names[b]))
	col+=10
	var inner=maxi(198,width32(head)+4)
	for words32 in words:inner=maxi(inner,col+width32(words32)+6)
	inner=mini(410,inner)
	var w=inner+124
	var pitch=maxi(16,ceili(font27.get_height(12))+1)
	var top=7
	label32(card,head,62,top,"b1dccc")
	top+=pitch+2
	for j in count:
		label32(card,names[ids[j]],62,top,"ffd38c")
		var l=label32(card,words[j],62+col,top,"fff0cf")
		var span=inner-col
		l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		var lines=font27.get_multiline_string_size(words[j],HORIZONTAL_ALIGNMENT_LEFT,span,12)
		var rows=maxi(1,roundi(lines.y/font27.get_height(12)))
		l.add_theme_constant_override("line_spacing",1)
		l.size=Vector2(span,rows*pitch)
		top+=rows*pitch+1
	var h=maxi(68,top+6)
	card.size=Vector2(w,h)
	var icons=[]
	for j in count:icons.append(sprite32(card,ids[j],w-65 if j else 1,0))
	if !pair:
		var dish32=TextureRect.new()
		dish32.texture=props[int(rules.pics[food])]
		dish32.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		dish32.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		dish32.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		dish32.size=Vector2(42,42)
		dish32.position=Vector2(w-53,round((h-42)*.5))
		dish32.mouse_filter=Control.MOUSE_FILTER_IGNORE
		card.add_child(dish32)
	var heart=label32(card,"♥",w-19 if pair else 45,0,"ff9aaa")
	heart.hide()
	vignette32={"card":card,"icons":icons,"heart":heart,"gift":gift,"start":time,"site":scene_id}
	step_pair32()

func clear_pair32():
	if !vignette32:return
	vignette32.card.hide()
	vignette32.card.queue_free()
	vignette32={}

func step_pair32():
	if !vignette32:return
	var v=vignette32
	if now()>=talk_until or v.site!=scene_id:
		clear_pair32()
		return
	var c=v.card
	c.visible=!panel.visible and !drawer.visible and hp<0 and editing<0
	if !c.visible:return
	var age=time-v.start
	var bottom=490 if scene_id in [0,1,2,9] else 522
	if toast.visible:bottom=mini(bottom,int(toast.position.y)-6)
	c.position=Vector2(16,bottom-c.size.y+round(4*(1.-smoothstep(0.,.2,age))))
	c.modulate.a=smoothstep(0.,.14,age)*smoothstep(0.,.4,talk_until-Time.get_unix_time_from_system())
	for j in v.icons.size():
		var icon=v.icons[j]
		var t=age-j*.8
		var frame=int(sin(t*2.6)>0)+2*int(fposmod(t+1.1,3.2)<.14)
		icon.texture.region=Rect2(64*frame,0,64,64)
		var hop=4*sin(PI*clampf(t/.34,0.,1.))
		icon.position.y=round((c.size.y-64)*.5+1-sin(t*2.6)-hop)
	var u=age-(.88 if v.icons.size()==2 else .08)
	v.heart.visible=v.gift and u>0 and u<1.5
	if v.heart.visible:
		v.heart.position.y=round((c.size.y-64)*.5+14-11*minf(u,1.))
		v.heart.modulate.a=smoothstep(0.,.15,u)*smoothstep(0.,.4,1.5-u)

var roles=["东家","南家","西家","北家","糯米田","草莓田","青梅田","和果子铺","酒坊"]
var chosen=4
func dress():
	state.wear.fill(0)
	var bag=state.team.duplicate()
	bag.shuffle()
	for i in 2:state.wear[int(bag[i])]=1
	state.day=Time.get_date_string_from_system()
func pick_slot(j):
	chosen=j
	menu(5)
func assign(id):
	choosing19=false
	var prev=int(state.team[chosen])
	var old=state.team.find(id)
	if old>=0:state.team[old]=state.team[chosen]
	state.team[chosen]=id
	if old<0:
		var r=world.guests[str(id)].r
		var old_side=world.guests[str(id)].side
		if world.rest and id in world.rest.ids:
			r=world.rest.r
			for a in world.rest.ids:send_to(a,r,now()+8)
			world.rest={}
		world.guests.erase(str(id))
		send_to(prev,r,now()+9,old_side)
	world.meeting={}
	world.staff=state.team.duplicate()
	save()
	menu(5)
func toggle_role():
	var index=max(0,chosen-3)
	state.duty[index]=!state.duty[index]
	save()
	menu(5)
func change_robe():
	var id=int(state.team[chosen])
	glow[id]=[time,state.wear[id]]
	state.wear[id]=1-int(state.wear[id])
	save()
	menu(5)
func change_recipe():
	var k=chosen-7
	var opts=([0,2,4,5,7,8,9] if k==0 else [1,3,10,11,12]).filter(knows)
	if opts.is_empty():
		shop_select(4)
		return
	state.plan[k]=opts[(opts.find(int(state.plan[k]))+1)%opts.size()]
	save()
	menu(5)
func phase(i):return fmod(time+i*2.7,16.0)
func automate():
	var changed=false
	if state.day!=Time.get_date_string_from_system():
		dress()
		changed=true
	if state.duty[0] and !state.end[0]:
		task(0)
		changed=true
	for k in 2:
		var i=int(state.plan[k])
		if state.breaks[7+k].stop<=now() and state.duty[4+k] and state.goods[i]<3 and fmod(time+5*k,14)<4 and can(i):
			make(i)
			say(names[int(state.team[7+k])]+t27("开始做")+rules.recipes[i][0])
	if changed:save()
func maker(k):
	var u=fmod(time+5*k,14)
	var dir=-1 if k else 1
	var x=350 if k else 114
	var d=min(60,max(0,(u-4)*20),max(0,(13-u)*20))
	if u<4:
		person(7+k,x,146+(round(1+sin(u*4)) if state.end[k+1] else 0),2)
		return
	person(7+k,x+dir*d*.07,146+d*.57,0 if u<7 else (dir if u<10 else 2),(d if u<7 else 60-d) if u<7 or u>=10 else -1)

var props=[]
var audio=[]
var bgm=AudioStreamPlayer.new()
var water_sound=AudioStreamPlayer.new()
var next_sfx=[0,0,0]
var editing=-1
var entered=0.0
var glow={}
var grade=1
var gift_more=false
func gift_toggle():
	gift_more=!gift_more
	menu(3)
const ORDER=[0,3,6,7,4,1,2,5,8]
func assets():
	state.music_pick=clampi(int(state.get("music_pick",0)),0,3)
	for i in 139:props.append(load("res://komachi06/props/p%d.png"%i))
	for i in 14:
		var a=load("res://komachi06/sounds/a%d.mp3"%i)
		a.loop=i<3 or i==8
		audio.append(a)
	add_child(bgm)
	add_child(water_sound)
	bgm.volume_db=-10
	water_sound.stream=audio[8]
	water_sound.volume_db=-19
	mix_audio()
func choose_music18(n):
	state.music_pick=n
	mix_audio()
	save()
	menu(6)
func mix_audio():
	var chosen_song=int(state.get("music_pick",0))-1
	if chosen_song<0:chosen_song=[0,1,2,2,0,0,1,0,2,1][scene_id]
	if bgm.stream!=audio[chosen_song]:
		bgm.stream=audio[chosen_song]
	if state.music and !bgm.playing:bgm.play()
	if !state.music:bgm.stop()
	if state.fx and (scene_id==2 or (scene_id==1 and state.owns[0])):
		if !water_sound.playing:water_sound.play()
	else:water_sound.stop()
func toggle_audio(k):
	state[k]=!state[k]
	mix_audio()
	menu(6)
	save()
func sound(i):
	if !state.fx:return
	var p=AudioStreamPlayer.new()
	add_child(p)
	p.stream=audio[i]
	if i==11:p.pitch_scale=.94+.09*sin(time*7.5)
	p.volume_db=(-18 if i==11 and !stroke else -20 if i==11 else -14) if i>=6 else -11
	p.finished.connect(p.queue_free)
	p.play()
func ambience():
	if scene_id==0 and state.end[0] and next_sfx[0]<now():
		sound(3)
		next_sfx[0]=now()+randi_range(4,7)
	if scene_id==0 and state.owns[5] and next_sfx[1]<now():
		sound(7)
		next_sfx[1]=now()+randi_range(24,50)
	if scene_id==1 and state.owns[4] and next_sfx[2]<now():
		sound(6)
		next_sfx[2]=now()+18
func quality(i):
	if station(i)!=2:return ""
	var v=randf()+min(.18,state.brews*.015)+(.1 if state.owns[7] else 0.0)
	var n=3 if v>.9 else (2 if v>.53 else 1)
	state.brews+=1
	state.bottles[i][n-1]+=1
	return "★".repeat(n)
func spend(i):
	if state.goods[i]<1:return false
	if station(i)==2:
		if state.bottles[i][grade-1]<1:return false
		state.bottles[i][grade-1]-=1
	state.goods[i]-=1
	return true
func cycle_grade():
	grade=grade%3+1
	menu(3)
func dish(i,x,y,size):
	var icon=TextureRect.new()
	icon.texture=props[int(rules.pics[i])]
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.position=Vector2(x,y)
	icon.size=Vector2(size,size)
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_child(icon)
func spot(i,n):
	var k=ORDER[n]
	var r=int(k/3)
	return Vector2([145,251,356][i]+(k%3-1)*(23+r*1.5)+(i-1)*(r-1)*2,117+r*21)
func rest(j):
	var u=randf()
	state.breaks[j]={"stop":now()+9,"kind":0 if j<7 and u<.46 else (1 if u<.73 else 2)}
func prop(n,x,y):
	var z=props[n]
	draw_texture(z,Vector2(round(x-z.get_width()*.5),round(y-z.get_height())))
func pos(i):
	if state.has("floor15") and state.floor15.has(str(i+10)):
		var a=state.floor15[str(i+10)]
		return Vector2(a[0],a[1])
	var p=rules.map.cells[i][int(state.loc[i])]
	return Vector2(p[0],p[1])
func occupied(i,j):
	var p=rules.map.cells[i][j]
	for a in items15():
		var b=at15(a)
		var z=foot15(a)
		if i==2 and (b.y>109 and b.y-z.y<193 and abs(p[0]-b.x)<z.x+87 or b.y>=194 and b.y-z.y<212 and abs(p[0]-b.x)<z.x+19):return true
		if scene_id and abs(b.x-p[0])<z.x+17 and abs(b.y-p[1])<24:return true
	for k in 18:
		if k!=i and k in [4,8] and i in [4,8] and state.owns[k] and int(state.loc[k])%2==j%2:return true
		if k!=i and state.owns[k] and rules.map.room[i]==rules.map.room[k] and abs(pos(k).x-p[0])<30 and abs(pos(k).y-p[1])<26:return true
	return false
func layout(i):
	if i in FSHOP:
		try_home(10+i)
		return
	candidate=-1
	if scene_id!=rules.map.room[i]:
		spa_list.clear()
		motion.clear()
	editing=i
	panel.hide()
	if scene_id!=rules.map.room[i]:entered=time
	scene_id=int(rules.map.room[i])
	mix_audio()
func grid():
	if candidate<0:return
	var p=rules.map.cells[editing][candidate]
	if editing in [4,8]:
		for bed in [candidate%2,candidate%2+1]:box([145,251,356][bed]-40,98,80,69,"6ed2dd40")
	prop(int(rules.map.sprite[editing]),p[0],p[1])
	box(p[0]-15,p[1]-3,30,3,"ff776b" if occupied(editing,candidate) else "74caff")
func furniture(i):
	if !state.owns[i] or editing==i and candidate>=0:return
	var x=pos(i).x
	var y=pos(i).y
	if i==5:
		x+=round(sin(time*1.5))
		box(x,0,1,y-28,"473237")
	else:box(x-12,y-3,24,4,"281c2859")
	var a=time-taps.get(i,-10)
	if a>=0 and a<1.85:
		var q=sin(a*8)*(1-a/1.85)
		if i==10:x+=round(7*sin(a*PI/1.85))
		elif i in [5,13,16]:x+=round(3*q)
		elif i not in [0,4,8,15]:y-=round(abs(4*q))
		prop_effect(i,x,y,a)
	if i==13:
		box(x-6,y-5,12,5,"a5634f")
		box(x-7,y-6,14,2,"e19f72")
		y-=5
	prop(86+int(state.tint) if i==16 and state.tint else int(rules.map.sprite[i]),x,y)
	if i==0:
		draw_set_transform(Vector2(x+1,y-34),time*.36)
		draw_texture(props[9],Vector2(-19,-19))
		draw_set_transform(Vector2.ZERO)
		for j in 9:box(x-3+j%5,y-18+fmod(j*3+time*15,9),1,2,"b4e5e4aa")
	if i in [4,8]:spray(i,x,y)
	if i in [6,7] and state.end[i-5]:
		for j in 6:draw_circle(Vector2(x+sin(j+time)*5,y-29-fmod(time*10+j*4,20)),3,Color("fff6e024"))
func relax(j,x,y,kind):
	person(j,x,y+6 if kind==0 else y,1 if kind==0 else 0,-1,false,53 if kind==0 else 64,-1,relax_prop.bind(x,y,kind))

func relax_prop(x,y,kind):
	if kind==0:
		prop(45,x+21+sin(time)*2,y+1)
	elif kind==1:
		prop(44,x+6,y-14+sin(time*2)*2)
		for n in 4:box(x+5+sin(time+n)*2,y-21-fmod(time*7+n*4,14),2,2,"fff4d896")
	else:
		prop(49,x-15,y)
		draw_string(fonts,Vector2(x+12,y-48+sin(time)*2),"zZ",HORIZONTAL_ALIGNMENT_LEFT,-1,9,Color.BISQUE)
func night_garden():
	draw_texture(rooms[10+int(state.loc[15])],Vector2.ZERO)
	draw_circle(pos(15)-Vector2(0,21),9,Color(1,.8,.45,.07+.035*sin(time*3)))
	for i in 19:
		var u=i*7+time*.79
		var p=Vector2(round(36+(i*137)%397+sin(u)*9),round(66+(i*61)%122+cos(.7*u)*6))
		var alpha=.6+.4*cos(u*2.3)
		draw_circle(p,5,Color(.84,.94,.4,.08*alpha))
		draw_circle(p,2,Color(.84,.94,.4,.25*alpha))
		draw_rect(Rect2(p,Vector2.ONE),Color(1,.96,.68,alpha))
func farm_draw():
	furniture(0)
	furniture(10)
	furniture(11)
	for i in 3:
		var b=state.beds[i]
		for m in 9:
			var n=ORDER.find(m)
			var pt=spot(i,n)
			draw_circle(pt-Vector2(0,2),5,Color("382a2d77"))
			var plant=b.plots[n]
			if plant!=null:prop(10+6*int(plant.kind)+stage(plant),pt.x,pt.y)
	furniture(4)
	furniture(8)
	if state.owns[15] and state.get("night",false) and editing<0:
		night_garden()
		for i in [4,8]:
			if state.owns[i]:spray(i,pos(i).x,pos(i).y,true)
	furniture(15)
	for i in [0,2,1]:
		var b=state.beds[i]
		var x=[145,251,356][i]
		var j=i+4
		var a=state.breaks[j]
		if int(state.team[j])==gift_id and time-gift_start12<1.45:
			var still=motion[j].pos if motion.has(j) else Vector2(x,208)
			person(j,still.x,still.y)
			continue
		if b.op or b.face>now():
			var pt=spot(i,int(b.n if b.op else b.last))
			var foot=208
			var stand=x+25*(ORDER[int(b.n if b.op else b.last)]%3-1)
			var prev=motion[j].pos if motion.has(j) else Vector2(stand,foot)
			var left=b.get("at",0)-Time.get_unix_time_from_system()
			var f=clamp(1-left/.59,0,1)
			var side=-1 if pt.x<x else 1
			if b.op and prev.distance_to(Vector2(stand,foot))<3:
				var arm=sin(PI*clamp((1-left/1.35-.39)/.42,0,1))
				if b.op==1 and arm>.05:
					var hx=round(prev.x+side*(7+arm*5))
					var hy=round(prev.y-16-8*arm)
					box(hx-2,hy-1,4,4,"714758")
					box(hx-1,hy-1,2,3,"ffdab8")
				if f>0 and b.op!=3 and (b.op!=1 or f>.07):
					var v=1-f if b.op==2 else f
					var sx=round(pt.x+side*(10*(1-v)+16*sin(PI*v)))
					var sy=round(foot-22+(pt.y-foot+22)*v-19*sin(PI*v))
					box(sx-1,sy-1,3,3,"bd813d" if b.op==1 else ("9ccedd" if b.op==3 else "a1c069"))
					box(sx-1,sy-1,2,2,"d1f8ff" if b.op==3 else "ffe5a1")
			person(j,stand,foot,2,-1,false,64,-1,farm_tool.bind(b,prev,stand,left,f,foot,pt))
		elif a.stop>now():relax(j,x,212,int(a.kind))
		else:
			var u=fmod(time+i*8.7,37)
			if u<6:relax(j,x,212,(i+int((time+i*8.7)/37))%3)
			else:
				var s=(u-6)/31*TAU
				var off=39*sin(s)
				person(j,x+off,214+5*sin(s*2),0 if abs(cos(s))<.32 else (1 if cos(s)>0 else -1),-1 if abs(cos(s))<.32 else (39+off if cos(s)>0 else 39-off))
	flush_people()

func farm_tool(b,prev,stand,left,f,foot,pt):
	if b.op==2:prop(47,prev.x+12,prev.y-5)
	if b.op==3 and abs(prev.x-stand)<3 and left<.87:
		var tilt=sin(PI*f)
		var ax=stand+13
		var ay=foot-15-tilt*3
		draw_set_transform(Vector2(ax,round(ay)),.32*tilt,Vector2(-1,1))
		prop(46,0,0)
		draw_set_transform(Vector2.ZERO)
		for k in 8:
			var z=(f-.04*k)/.71
			if z>0 and z<1:box(ax+8+(pt.x-ax-8)*z+5*sin(PI*z)+k%3-1,ay-10+(pt.y-ay+10)*z-13*sin(PI*z),1,2,"9fd0e3" if k%2 else "dbf5ed")

func spa_ripple(xx,l,v,i):
	if v>0:
		for n in range(-21,22):
			var weight=.51*(1-abs(n)/22.)*v
			var lift=round(1.1*sin(n*.18+time+i))
			draw_rect(Rect2(xx+n,l+lift,1,2),Color(.53,.71,.71,weight))
			if sin(n*.38-time+i)>.12:draw_rect(Rect2(xx+n,l+lift+2,1,1),Color(.88,.97,.91,weight))

func spa_draw():
	furniture(3)
	furniture(12)
	furniture(14)
	furniture(17)
	if state.owns[3] or state.end[6]:
		for k in 4:draw_circle(Vector2([119,158,302,342][k],149+sin(time+k)),4,Color("ebb557"))
	if state.owns[3]:
		var dx=344+sin(time*.5)*9
		draw_circle(Vector2(dx,110),6,Color.GOLD)
		draw_circle(Vector2(dx+5,105),4,Color.GOLD)
		box(dx+6,104,1,1,"392532")
		box(dx+8,106,4,2,"cc7042")
	var stamp=Time.get_unix_time_from_system()
	var slots=bath_slots()
	for j in slots.size():
		var i=int(world.guests[str(slots[j]-9)].side)
		var origin=246 if i%2 else 207
		var x=[147,298,194,270][i]
		var y=[105,99,137,132][i]+sin(time*1.4+i)*1.3
		var u=stamp-world.guests[str(slots[j]-9)].at
		var plan=world.guests[str(slots[j]-9)].get("leave",{})
		if plan:u=6.36*clampf((plan.until-stamp)/5.4,0,1)
		if u<0:continue
		var p=clamp((u-1.35)/1.65,0,1)
		var step=clamp((u-3)/.76,0,1)
		var q=clamp((u-3.76)/2.6,0,1)
		var v=clamp((u-3.76)/1.32,0,1)
		var l=round(161+(y-161)*q)
		var yy=round(227-42*p-24*step-6*sin(PI*step)+(l-161)+v*21)
		var xx=round(origin+(x-origin)*q)
		if plan and u<1.35:yy+=round(110*(1-u/1.35))
		person(slots[j],xx,yy,0 if plan else 2 if q<1 else ((-1 if i%2 else 1) if fmod(time+i*2,9)<4 else 0),p*42+step*24 if (plan or u>1.35) and u<3.76 else -1,u>=.85,64-round(25*v),u,spa_ripple.bind(xx,l,v,i),l if step>=1 else yy)
	flush_people()
	for i in 62:box(fmod(i*97+time*6,480),fmod(i*37+time*(9+i%9),255),2,1,"fff8ee99")
func parlor():
	furniture(5)
	draw_items15(-1,104)
	var x=pos(2).x if state.owns[2] else 240
	if state.owns[2]:
		for p in [[0,111],[-73,151],[73,151],[0,199]]:prop(6,x+p[0],p[1])
	if state.end[0]:
		person(0,x,114)
		person(1,x-72,149,1)
		person(2,x+72,149,-1)
	else:stroll(0,180,300,100)
	flush_people()
	draw_items15(104,139)
	prop(0,x,187)
	draw_items15(139,204)
	if state.end[0]:
		for n in int(time)%20:
			var xx=x-16+n%5*7
			var yy=128+int(n/5)*4
			if abs(xx-x)<6 and abs(yy-137)<6:continue
			box(xx,yy,6,4,"1b3539")
			box(xx,yy-1,5,4,"efdbb8")
			box(xx+2,yy,2,2,"334f4e" if n%3 else "b65a52")
		person(3,x,207,2)
	else:
		stroll(1,53,154,207)
		stroll(2,322,426,207)
		stroll(3,172,300,214)
	for k in 2:
		var a=state.breaks[k+7]
		if a.stop>now():relax(k+7,350 if k else 116,174,int(a.kind))
		else:maker(k)
	flush_people()
	draw_items15(204,300)

var motion={}
var rims=[]
var plot_i=0
var cell=-1
var candidate=-1
var selected=0
var tray=[]
var framesec=.016
var check_mode="--check" in OS.get_cmdline_user_args()
const Wallet=preload("res://komachi06/rewards.gd")
const TITLE="res://src/scenes/title_screen.tscn"
func is_main():return ResourceLoader.exists(TITLE)
func trial(rank):
	if is_main():return
	var gain=Wallet.award(state,int(state.matches)+1,rank,4)
	save()
	panel.hide()
	say(t27("模拟第 %d 名 · 收到 %d 枚")%[rank,gain])
func leave():
	if is_main():
		save()
		get_tree().change_scene_to_file(TITLE)
	else:menu(10)
func covered(i):
	for k in [4,8]:
		if state.owns[k] and i in [int(state.loc[k])%2,int(state.loc[k])%2+1]:return true
	return false
func knows(i):
	if i in [0,2]:return true
	for j in range(1,rules.unlockIds.size()):
		if rules.unlockIds[j]==i:return state.keys_open[j]
	return false
func learn(i):
	if state.keys_open[i] or state.money<rules.unlock[i][1]:return
	state.money-=rules.unlock[i][1]
	state.keys_open[i]=true
	if i==0:state.duty[3]=true
	var item=int(rules.unlockIds[i])
	if station(item)==2 and !knows(int(state.plan[1])):state.plan[1]=item
	shop_tab=4 if station(item)==2 else 3
	save()
	menu(7)
func plot(i,n=-1):
	harvest_info19=""
	plot_i=i
	cell=n
	menu(8)
func toggle_bed():
	state.duty[plot_i+1]=!state.duty[plot_i+1]
	state.beds[plot_i].op=0
	save()
	menu(8)
func work(i,n,op,seed,by_hand=false):
	var b=state.beds[i]
	var p=b.plots[n]
	if op==1 and p==null:
		if seed==2 and !state.keys_open[0]:return
		var span=rules.grow[seed]*(.75 if covered(i) else 1)
		b.plots[n]={"seed":seed,"kind":3 if n==4 and state.team[i+4]==8 else seed,"end":now()+span,"span":span,"wet":false}
		if scene_id==1:sound(4)
	elif op==3 and p!=null and !p.wet and p.end>now():
		p.wet=true
		p.end=max(now(),p.end-p.span*.1)
		b.wet=now()+2
		if scene_id==1:sound(6)
	elif op==2 and p!=null and p.end<=now():
		if p.kind==3:state.goods[6]+=1
		var j=int(p.seed)
		state.parts[j]+=3 if state.owns[0] else 2
		if state.parts[j]>=9:
			state.parts[j]-=9
			state.stock[j]+=1
		b.plots[n]=null
		if scene_id==1 and !by_hand:sound(5)
		if b.plots.count(null)==9:rest(i+4)
	else:return
	b.face=now()+2
	b.last=n
	if !by_hand:save()
func manual(op,seed=0):
	if op==2:
		harvest19(plot_i,[cell])
		return
	harvest_info19=""
	if seed==2 and !state.keys_open[0]:
		menu(7)
		return
	state.duty[plot_i+1]=false
	state.beds[plot_i].op=0
	work(plot_i,cell,op,seed)
	menu(8)
func gardens():
	if panel.visible or editing>=0:return
	var d=Time.get_unix_time_from_system()
	for i in 3:
		var b=state.beds[i]
		if int(state.team[i+4])==gift_id and time-gift_start12<1.45:
			if b.op:b.at=max(b.at,d+.85)
			continue
		if !state.duty[i+1]:
			b.op=0
			continue
		if b.op:
			if d<b.at:continue
			work(i,int(b.n),int(b.op),i)
			b.op=0
			b.wait=d+.08
			save()
			continue
		if d<b.wait or state.breaks[i+4].stop>d:continue
		for op in [2,1,3]:
			if b.op:break
			for n in 9:
				var p=b.plots[n]
				if (op==2 and p!=null and p.end<=d) or (op==1 and p==null and (i!=2 or state.keys_open[0])) or (op==3 and p!=null and !p.wet):
					b.op=op
					b.n=n
					var goal=[145,251,356][i]+25*(ORDER[n]%3-1)
					var origin=motion[i+4].pos.x if motion.has(i+4) and scene_id==1 else [145,251,356][i]+25*(ORDER[int(b.last)]%3-1)
					b.at=d+(.90 if op==3 else 1.35)+.028*abs(goal-origin)
					break
func stage(p):
	var u=1.0-max(0,p.end-now())/p.span
	return 5 if u>=1 else (4 if u>.75 else (3 if u>.48 else (2 if u>.24 else (1 if u>.08 else 0))))
func put(i):
	if i<0:tray.remove_at(-i-1)
	else:tray.append(i)
	menu(9)
func cook():
	var need=rules.recipes[selected][1]
	for i in 3:
		if tray.count(i)!=need[i]:return
	if can(selected):
		make(selected)
		panel.hide()
func prep_menu():
	var r=rules.recipes[selected]
	dish(selected,40,69,126)
	line(r[0]+"　"+r[4],185,85)
	var size_n=int(r[1][0]+r[1][1]+r[1][2])
	var ok=can(selected)
	for i in 3:
		var n=tray.count(i)
		if n!=r[1][i]:ok=false
		var txt=[t27("糯米"),t27("草莓"),t27("青梅")][i]
		line(txt+t27("需 %d")%r[1][i],188+i*158,135)
		button_at(txt+" ×%d"%(state.stock[i]-n),42+i*239,281,220,put.bind(i)).disabled=n>=state.stock[i] or tray.size()>=size_n
	for i in size_n:
		button_at(t27("＋ 空格") if tray.size()<=i else [t27("糯米"),t27("草莓"),t27("青梅")][tray[i]]+" ×",42+175*i,213,158,put.bind(-i-1)).disabled=tray.size()<=i
	line(t27("点原料放入，点已有格子撤回，确认后才扣库存。"),42,334)
	button_at(t27("返回"),42,378,120,menu.bind(station(selected)))
	button_at(t27("确认制作"),570,378,175,cook).disabled=!ok
func choose_place(j):
	if j<0:
		editing=-1
		return
	if occupied(editing,j):return
	if !state.owns[editing]:
		var cost=rules.furniture[editing][2]
		if state.money<cost:
			say(t27("还差 %d 枚")%(cost-state.money))
			return
		state.money-=cost
		state.owns[editing]=true
	if editing==15 and !state.has("night"):
		state.night=true
		state.meet=min(state.meet,now()+22)
		say(t27("夜庭已开启 · 点石灯切换昼夜"))
	state.loc[editing]=j
	editing=-1
	candidate=-1
	mix_audio()
	save()
func tapped_crop19(xy):
	var closest=[]
	var best=1e9
	for i in 3:
		for n in 9:
			var dist=xy-spot(i,n)+Vector2(0,7)
			if abs(dist.x)<=13 and abs(dist.y)<=11 and dist.length_squared()<best:
				best=dist.length_squared()
				closest=[i,n]
	return closest
func _unhandled_input(e):
	if panel.visible:return
	if drawer.visible and e is InputEventMouseButton and e.pressed:
		toggle_drawer19()
		return
	if editing>=0 and (e is InputEventScreenDrag or (e is InputEventMouseMotion and (e.button_mask&MOUSE_BUTTON_MASK_LEFT))):
		var pt15=e.position/2
		var best15=1e9
		for j in rules.map.cells[editing].size():
			var cell15=rules.map.cells[editing][j]
			var dst15=pt15.distance_squared_to(Vector2(cell15[0],cell15[1]))
			if dst15<best15:
				best15=dst15
				candidate=j
		return
	if editing<0 and input15(e):return
	if scene_id==9 or hp>=0:
		if (e is InputEventScreenTouch or e is InputEventScreenDrag) and ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true):return
		if e is InputEventMouseMotion or e is InputEventScreenDrag:
			if stroke and scene_id==9:etch(e.position/2,false)
		elif e is InputEventScreenTouch or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT):
			if !e.pressed:
				stroke=[]
				save()
			elif scene_id==9:etch(e.position/2,true)
		return
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if holding>=0 and held_pos.distance_to(e.position)>14:holding=-1
		return
	if e is InputEventScreenTouch:
		if ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true):return
	elif !(e is InputEventMouseButton) or !(e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]):return
	var right=e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_RIGHT
	if !e.pressed:
		if holding>=0 and !right:
			if time-held_at>=.5:open_gift(holding)
			else:poke(holding)
		holding=-1
		return
	if right and editing>=0:return
	var xy=e.position/2
	if scene_id==1 and !right and editing<0:
		var hit=tapped_crop19(xy)
		if hit and hit[1] in ripe19(hit[0]):
			harvest19(hit[0],[hit[1]])
			return
	if editing<0:
		for j in range(cast.size()-1,-1,-1):
			var a=cast[j]
			if abs(xy.x-a.x)<=14 and xy.y>=a.y-51 and xy.y<=a.y+a.clip-62:
				if right:open_gift(a.id)
				else:
					holding=a.id
					held_pos=e.position
					held_at=time
				return
		if right:return
		for i in 18:
			if !state.owns[i] or rules.map.room[i]!=scene_id:continue
			var delta_=xy-pos(i)
			var sz=props[int(rules.map.sprite[i])].get_size()
			if abs(delta_.x)<max(12,sz.x/2) and delta_.y>-max(22,sz.y) and delta_.y<=3:
				if i==16:
					state.tint=(int(state.tint)+1)%4
					save()
				tap_prop(i)
				return
	if editing>=0:
		var nearest=1e9
		for j in rules.map.cells[editing].size():
			var p=rules.map.cells[editing][j]
			var dst=xy.distance_squared_to(Vector2(p[0],p[1]))
			if dst<nearest:
				nearest=dst
				candidate=j
		return
	elif scene_id==1:
		var closest=tapped_crop19(xy)
		if closest:choose_crop19(closest[0],closest[1])
	elif scene_id==0 and xy.y<155 and (xy.x<125 or xy.x>355):
		menu(1 if xy.x<125 else 2)
var shop_tab=0
var extra_shelf=false
var taps={}
var next_tap=0.0
var next_play=25.0
var toy={}
func tap_prop(i):
	if time<next_tap:return
	if i==15:
		state.night=!state.get("night",false)
		save()
		say(t27("灯亮了，等一等萤火虫吧。") if state.night else t27("日光庭院 · 再点石灯切换"))
	taps[i]=time
	next_tap=time+.32
	sound(int(rules.sfx[i]))
func toy_time():
	if toy:
		var j=toy.j
		if time>toy.stop or scene_id!=toy.room or editing>=0 or panel.visible or (scene_id==0 and ((j<4 and state.end[0]) or (j>=7 and state.end[j-6]))) or (scene_id==1 and state.beds[j-4].op):toy={}
	if toy or time<next_play or editing>=0 or panel.visible:return
	next_play=time+2.6
	var options=[]
	for i in range(9,18):
		if i==15:continue
		if !state.owns[i] or rules.map.room[i]!=scene_id:continue
		for a in cast:
			var j=state.team.find(a.id)
			if j<0 or (scene_id==0 and ((j<4 and (state.end[0] or j==0)) or (j>=7 and state.end[j-6]))) or (scene_id==1 and (j<4 or j>6 or state.beds[j-4].op)) or (scene_id==2 and a.y<215):continue
			if pos(i).distance_to(Vector2(a.x,a.y))<51:options.append({"room":scene_id,"i":i,"j":j,"x":a.x,"y":a.y,"stop":time+2.4})
	if options:
		toy=options.pick_random()
		tap_prop(toy.i)
		next_play=time+randf_range(55,110)
func prop_effect(i,x,y,a):
	for k in 5:
		var u=(a-k*.12)/1.1
		if u<=0 or u>=1:continue
		var xx=round(x+sin(4*k+3*u)*9)
		var yy=round(y-13-17*u)
		if i==9:draw_circle(Vector2(xx,yy),1+u*2,Color("fff5dc65"))
		elif i in [11,3,0,4,8,17]:box(round(x+(k-2)*6*u),round(y-12-9*sin(PI*u)+10*u),2,2,"c2efff")
		elif i==13:
			box(xx,yy,3,2,"f8babe")
			box(xx+1,yy-1,1,3,"ffe0cc")
		else:
			box(xx-1,yy,3,1,"ffdd87")
			box(xx,yy-1,1,3,"fff1b4")
func spray(i,x,y,shine=false):
	var base=int(state.loc[i])%2
	for s in [-1,1]:
		var bed=base+int(s>0)
		var sx=x+s*7
		var sy=y-20
		if !shine:draw_line(Vector2(x,y-18),Vector2(sx,sy),Color("aa8051"),2)
		box(sx-1,sy-1,3,3,"e5bf78")
		for k in 32:
			var f=fmod(time/.61+k/32.0,1)
			var phase_=(time-.61*f)*1.43+i+s
			var tx=[145,251,356][bed]+25*sin(phase_)+sin(k*7)*2
			var ty=135+20*sin(.67*phase_+s)+cos(k*3)*2
			if shine:
				var p=Vector2(round(sx+(tx-sx)*f),round(sy+(ty-sy)*f-99*f*(1-f)))
				var near=minf(p.distance_to(pos(15)-Vector2(0,16)),p.distance_to(Vector2(130,68))*1.5)
				box(p.x,p.y,1+int(k%5==0),1,"ffdf96d9" if near<100 else "a8d3f370")
				if near<80 and k%6==0:box(p.x,p.y-1,1,3,"fff1cd")
				continue
			box(round(sx+(tx-sx)*f),round(sy+(ty-sy)*f-99*f*(1-f)),1+int(k%4==0),1,"bdeafaac" if k%3 else "effbfff2")
			if f>.91 and k%3==0:
				var w=(f-.91)*39
				for side in [-1,1]:box(round(tx+side*w),round(ty-w*.45),1,1,"cff7ffbb")
func paint(x,y,w,h,c):
	var rect=ColorRect.new()
	rect.color=Color(c)
	rect.position=Vector2(x,y)
	rect.size=Vector2(w,h)
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(rect)
func shop_select(k):
	shop_tab=k
	menu(7 if k>=3 else 0)
func showcase(k):
	var tab=(4 if shop_tab==4 else 3) if k==7 else shop_tab%3
	paint(0,0,800,450,"30232a")
	paint(0,0,800,51,"345951")
	paint(0,50,800,3,"c19969")
	line(t27("小町杂货铺"),24,10,23)
	button_at(t27("陈设 · 染色"),201,8,156,menu.bind(14))
	button_at(t27("各地陈设"),363,8,155,menu.bind(15))
	line(t27("余额  %d 枚")%state.money,558,14,18)
	button_at(t27("关闭"),700,8,80,panel.hide)
	for n in 5:
		var b=button_at([t27("家什"),t27("庭院"),t27("闲趣"),t27("种子与食谱"),t27("酒谱")][n],26+n*150,60,140,shop_select.bind(n))
		if tab==n:b.modulate=Color("ffda95")
	var goods=rules.shops[tab]
	for j in goods.size():
		var i=int(goods[j])
		var x=15+(j%3)*259
		var y=103+int(j/3)*155
		var seed=tab>=3
		var info=rules.unlock[i] if seed else rules.furniture[i]
		var price=info[1] if seed else info[2]
		var done=state.keys_open[i] if seed else state.owns[i]
		var locked=!seed and i==8 and !state.owns[4]
		paint(x,y,251,147,"513838")
		paint(x,y,251,73,"67473a")
		paint(x,y+73,251,4,"c48c55")
		var pic=int(rules.unlockPics[i]) if seed else (65+i-15 if i>=15 else (57 if i==9 else int(rules.map.sprite[i])))
		art(pic,x+11,y+4,65,66)
		line(info[0].split(" · ")[-1],x+87,y+10,17)
		line((t27("种子") if i==0 else (t27("酒谱") if tab==4 else t27("食谱"))) if seed else info[0].split(" · ")[0],x+88,y+39,14)
		line(rules.tips[i] if seed else info[1],x+10,y+80,13)
		var label=(t27("已习得") if done else t27("%d 枚解锁")%price) if seed else (t27("移动") if done else (t27("先购第一台") if locked else t27("预览 · %d 枚")%price))
		var btn=button_at(label,x+24,y+105,202,learn.bind(i) if seed else layout.bind(i))
		btn.disabled=locked or (seed and (done or state.money<price))
	line(t27("每得 4 枚对局基础奖金，可兑现 1 枚寄售款。待兑 %d　额度 %d")%[state.pending,state.quota] if tab>=3 else t27("选好位置再付款，已购家什可免费移动。点摆好的小物试试。"),150,414,15)
func shelf_toggle():
	extra_shelf=!extra_shelf
	open_shelf(3)
var cast=[]
var pats={}
var speech=Label.new()
var speaker=-1
var speech_end=0.0
var smalltalk=0.0
var spa_list=[]
var shelf=0
var detail=-1
func speak(id,words):
	speaker=id
	speech_end=time+2.4
	speech.text="  "+words+"  "
	speech.reset_size()
	chirp(id)
func poke(id):
	var a=pats.get(id,{"start":time,"n":0})
	if time-a.start>1.9:a={"start":time,"n":0}
	a.n+=1
	a.last=time
	pats[id]=a
	if a.n>=3 and time>=response19.get(id,{}).get("next",0.0):
		var turn=response19.get(id,{}).get("turn",0)
		response19[id]={"turn":1-turn,"next":time+3.2}
		a.n=0
		speak(id,t27(PERSONAL19[id][2+turn]))
func chatter():
	speech.hide()
	if scene_id!=0 or !state.end[0]:smalltalk=0
	elif !smalltalk:smalltalk=time+randf_range(14,39)
	elif time>=smalltalk and time>speech_end and now()>talk_until and !panel.visible and editing<0:
		smalltalk=time+randf_range(48,96)
		if randf()<.78:speak(int(state.team[randi_range(0,3)]),[t27("立直！"),t27("让我想想…"),t27("这张先留着。"),t27("好险。"),t27("差一张呀。")].pick_random())
	if time>=speech_end or panel.visible or editing>=0:return
	for a in cast:
		if a.id==speaker:
			speech.position=Vector2(clamp(round(a.x*2-speech.size.x/2),6,954-speech.size.x),max(48,round(a.y*2-148)))
			speech.show()
func open_shelf(k,item=-1):
	shelf=k
	detail=item
	menu(11)
func art(n,x,y,w,h):
	var a=TextureRect.new()
	a.texture=props[n]
	a.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	a.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	a.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	a.position=Vector2(x,y)
	a.size=Vector2(w,h)
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(a)
	if n==1:
		var ratio=min(w/60.0,h/58.0)
		art(9,x+w*.5-18*ratio,y+h*.5-24*ratio,38*ratio,38*ratio)
func cabinet():
	town_clock_label23=line(income_tip23(),348,18,14)
	town_clock_label23.modulate=Color("ffda95")
	for j in 4:
		var tab19=button_at([t27("和果子"),t27("酒藏"),t27("原料"),t27("家具与工具")][j],24+j*188,61,178,open_shelf.bind(j))
		if j==shelf:finish19(tab19,true)
	var ids=[[0,2,4,5,6,7,8,9],[1,3,10,11,12],[0,1,2],(range(9,18) if extra_shelf else range(9))][shelf]
	if shelf==3:button_at(t27("前一页") if extra_shelf else t27("更多小物"),320,392,160,shelf_toggle)
	for j in ids.size():
		var i=ids[j]
		if detail>=0 and detail!=i:continue
		var n=[int(rules.pics[i]) if i<13 else 0,int(rules.pics[i]) if i<13 else 0,15+i*6,(65+i-15 if i>=15 else (57 if i==9 else int(rules.map.sprite[i])))][shelf]
		var title=""
		var note=""
		var tip=""
		if shelf==3:
			title=rules.furniture[i][0].split(" · ")[1]
			note=t27("已布置") if state.owns[i] else t27("未购 · %d 枚")%rules.furniture[i][2]
			tip=rules.furniture[i][1]
		elif shelf==2:
			title=[t27("糯米"),t27("草莓"),t27("青梅")][i]
			note=t27("库存 %d · %d/9")%[state.stock[i],state.parts[i]]
			tip=t27("基础生长时间 %d 秒")%rules.grow[i]
		else:
			title=rules.recipes[i][0]
			note=t27("库存 × %d")%state.goods[i]
			if shelf==1:note=t27("★ 至 ★★★  %d / %d / %d")%state.bottles[i]
			tip=rules.recipes[i][4]
		if detail>=0:
			art(n,55,128,215,206)
			line(title,315,150,23)
			line(note,315,203)
			line(tip,315,249)
			button_at(t27("返回背包"),318,302,150,open_shelf.bind(shelf))
			if shelf==3 and state.owns[i]:button_at(t27("移动家具"),490,302,150,layout.bind(i))
		else:
			var x=24+(j%3)*251
			var y=100+int(j/3)*94
			var btn=button_at("",x,y,242,open_shelf.bind(shelf,i))
			btn.size.y=87
			art(n,x+6,y+7,73,73)
			line(title,x+84,y+15)
			line(note,x+84,y+47,13)
	button_at(t27("送礼与寄售"),30,392,188,menu.bind(3))
	button_at(t27("商店"),620,392,145,shop_select.bind(0))

var holding=-1
var held_pos=Vector2.ZERO
var held_at=0.0
var gift_start=0
var exchange={}
func open_gift(who):
	holding=-1
	if world.guests.get(str(who),{}).has("leave"):
		say(names[who]+t27("正要去")+rules.places[int(world.guests[str(who)].leave.r)]+"。")
		return
	target=who
	gift_start=0
	menu(12)
func hand(i,n):
	if n:grade=n
	give(i)
func turn_gift(n):
	gift_start=n
	menu(12)
var invite_button16:Button
func wait16():
	return maxi(0,int(state.get("soakUntil16",0))-now())
func refresh_invite16():
	if scene_id!=2 or !is_instance_valid(invite_button16):return
	var seconds=wait16()
	invite_button16.disabled=seconds>0
	invite_button16.text=t27("休息中 %d:%02d")%[int(seconds/60),seconds%60] if seconds else t27("一起泡温泉")
func direct_menu():
	if scene_id in [2,7]:
		invite_button16=button_at(t27("一起泡温泉") if scene_id==2 else t27("一起喝咖啡"),492,14,175,menu.bind(16))
		refresh_invite16()
	var fav=int(rules.likes[target])
	line(t27("好感 %d / 100     最爱  ")%state.love[target]+rules.recipes[fav][0],26,62)
	var rows=[]
	var ids=range(rules.recipes.size())
	ids.erase(fav)
	ids.push_front(fav)
	for i in ids:
		if !state.goods[i]:continue
		if station(i)==2:
			for n in range(1,4):
				if state.bottles[i][n-1]:rows.append([i,n,state.bottles[i][n-1]])
		else:rows.append([i,0,state.goods[i]])
	if !rows:
		line(t27("礼盒空了。等点心装盒后再来吧。"),30,140)
		button_at(t27("去和果子铺"),30,200,168,func():
			click(0)
			menu(1))
		return
	if gift_start>0:button_at(t27("上一页"),530,55,106,turn_gift.bind(gift_start-6))
	if gift_start+6<rows.size():button_at(t27("下一页"),652,55,106,turn_gift.bind(gift_start+6))
	for j in range(gift_start,mini(gift_start+6,rows.size())):
		var row=rows[j]
		var y=103+(j-gift_start)*51
		dish(row[0],28,y,46)
		line((t27("最爱  ") if row[0]==fav else "")+rules.recipes[row[0]][0]+"  "+"★".repeat(row[1])+"   × %d"%row[2],93,y+7)
		button_at(t27("送一份"),600,y,142,hand.bind(row[0],row[1]))
var world={}
func pair_key(a,b):return "%d-%d"%[min(a,b),max(a,b)]
func where(id):
	var j=state.team.find(id)
	if j>=0:return 1 if j in [4,5,6] else 0
	var q=world.guests.get(str(int(id)),{})
	return int(q.r) if q and q.at<=now() else -1
func crowd(r):
	var ids=[]
	for i in 22:
		if where(i)==r:ids.append(i)
	if r>=2:ids.sort_custom(func(a,b):return world.guests[str(a)].side<world.guests[str(b)].side)
	return ids
func send_to(i,r,at,side=-1):
	var k=str(int(i))
	if side<0:side=world.guests.get(k,{}).get("side",0)
	if world.guests.has(k) and at>now():
		if !world.has("routes"):world.routes=[]
		world.routes.push_front(names[int(i)]+"　"+rules.places[int(world.guests[k].r)]+" → "+rules.places[int(r)])
		if world.routes.size()>10:world.routes.pop_back()
	world.guests[k]={"r":r,"at":at,"side":side}
func setup_world():
	for j in 9:state.team[j]=int(state.team[j])
	for j in 7:state.extras[j]=int(state.extras[j])
	for j in state.collection.size():state.collection[j]=int(state.collection[j])
	for j in state.layout.size():state.layout[j]=int(state.layout[j])
	world=state.get("world11",{})
	if world and world.staff.map(func(n):return int(n))==state.team:
		var elapsed=now()-world.get("seen",0)
		if elapsed>180 or (elapsed>=35 and !world.rest and !in_transit()):
			var slots=world.guests.values()
			var order=[]
			for g in slots:order.append([world.rest.r if g.r==9 and world.rest else g.r,g.side])
			order.shuffle()
			var same=true
			for idx in slots.size():
				if order[idx][0]!=slots[idx].r:same=false
			if same:order.append(order.pop_front())
			for idx in slots.size():
				var val=order[idx]
				slots[idx].erase("leave")
				slots[idx].r=val[0]
				slots[idx].side=val[1]
				slots[idx].at=now()-15
			world.rest={}
			world.meeting={}
			world.swap=now()+18
			world.roll=now()+18
			world.visit=now()+125
		world.seen=now()
		if world.rest:world.rest.ids=world.rest.ids.map(func(n):return int(n))
		if world.meeting:
			world.meeting.a=int(world.meeting.a)
			world.meeting.b=int(world.meeting.b)
		return
	world={"staff":state.team.duplicate(),"guests":{},"seen":now(),"swap":now()+24,"roll":now()+23,"visit":now()+155,"rest":{},"meeting":{},"paw":0,"cat_after":0,"flower":0,"mute_to":0,"cool":{}}
	var pool=range(22)
	for id in state.team:pool.erase(id)
	pool.shuffle()
	var route=range(3,9)
	route.shuffle()
	route.push_front(2)
	for r in route:
		var a=pool.pop_back()
		send_to(a,r,now()-14)
		if !pool:break
		var best=-1
		var pick=0
		for b in pool:
			var weight=(4 if rules.world[a]==rules.world[b] else 1)*(1+state.pair.get(pair_key(a,b),0)/35.)
			var w=pow(randf(),1./weight)
			if w>best:
				best=w
				pick=b
		send_to(pick,r,now()-14,1)
		pool.erase(pick)
	state.world11=world
	save()
func bath_slots():
	var ids=[]
	for id in crowd(2):ids.append(9+id)
	return ids
func location_label(id):
	var g=world.guests.get(str(id),{})
	if g.has("leave"):return names[id]+t27("（正要去")+rules.places[int(g.leave.r)]+(")" if locale27=="en" else "）")
	if g and g.at>now():return names[id]+" → "+rules.places[int(g.r)]+t27("　%d 秒")%(g.at-now())
	return names[id]
func world_record(msg):
	state.records.push_front(msg)
	if state.records.size()>36:state.records.pop_back()
func in_transit():
	return world.guests.values().any(func(g):return g.has("leave") or g.at>now())
func pack_bag(id,r,side):
	var d=Time.get_unix_time_from_system()
	world.guests[str(id)].leave={"r":r,"side":side,"start":d,"until":d+5.4}
func zen_visit(d):
	if world.rest or in_transit() or randf()>.22:return
	var opts=[]
	for r in range(3,9):
		var v=crowd(r)
		if v.size()!=2:continue
		opts.append(r)
		if rules.world[v[0]]==rules.world[v[1]] or state.pair.get(pair_key(v[0],v[1]),0)>1:opts.append_array([r,r])
	if !opts:return
	var r=opts.pick_random()
	var ids=crowd(r)
	world.rest={"r":r,"ids":ids,"at":d+8,"exit":d+65,"cat":19 in ids and d>world.cat_after and randf()<.18,"flower":randf()<.44,"mark":false}
	for id in ids:send_to(id,9,d+8)
func world_tick():
	var d=now()
	var held=(panel.visible and page in [12,16,17]) or time-gift_start12<1.45
	if d-world.get("seen",0)>14:
		world.seen=d
		save()
	var e=world.meeting
	var v=world.rest
	var changed=false
	for id in world.guests.keys():
		var plan=world.guests[id].get("leave",{})
		if plan and Time.get_unix_time_from_system()>=plan.until:
			send_to(int(id),plan.r,ceili(plan.until)+8,plan.side)
			changed=true
	if e:
		if where(e.a)!=e.r or where(e.b)!=e.r or d-e.start>9.3:
			world.meeting={}
			changed=true
		elif !e.done and d>=e.start+3.15:
			e.done=true
			var data=rules.walks[int(e.r)-3][int(e.idx)]
			state.pair[e.key]=min(100,state.pair.get(e.key,0)+(3 if data[0]>=0 else 1))
			if data[0]<0 and close24(e.key) and randf()<.4:data=[-1]+beat24(e.a,e.b)
			state.previous=e.key
			if data[0]>=0:state.happy[e.b]=d+300
			var msg=names[e.a]+"　"+data[1]+"\n"+names[e.b]+"　"+data[2]+"  · "+rules.places[e.r]+" ♥ %d"%state.pair[e.key]
			if scene_id==e.r and !panel.visible and d>talk_until and d>world.mute_to and d-e.start<6:
				tell(e.a,e.b,msg,[data[1],data[2]],t27("赠礼") if data[0]>=0 else "",data[0]>=0)
				world.mute_to=d+105
			else:world_record(msg)
			changed=true
	if v and d>=v.exit:
		for id in v.ids:send_to(id,v.r,d+8)
		world.rest={}
		changed=true
	elif v and d>v.at+14.5 and !v.mark:
		v.mark=true
		var k=pair_key(v.ids[0],v.ids[1])
		state.pair[k]=min(100,state.pair.get(k,0)+1)
		var who=names[v.ids[0]]+t27("和")+names[v.ids[1]]
		if v.cat:
			world.cat_after=d+2700
			world.paw=d+480
			world_record(t27("枯山水 · 乐奈在沙地悄悄画了一只猫。"))
		elif v.flower and state.sand.any(func(a):return int(a[0]) in [2,3]):
			world.flower=d+600
			world_record(who+t27("在石头旁留了一朵小花。"))
		elif close24(k):world_record(who+t27("挨得很近。水声停了，谁也没先起身。"))
		else:world_record(who+t27("并肩听了一会儿水声。"))
		changed=true
	if !held and d>=world.visit and !world.meeting:
		world.visit=d+randi_range(150,240)
		zen_visit(d)
		changed=true
	if !held and d>=world.swap and !world.meeting and !world.rest and !in_transit():
		var r=scene_id if scene_id>=2 and scene_id<=8 and (!world.get("routes",[]) or randf()<.78) else randi_range(2,8)
		var u=2+(r-2+randi_range(1,6))%7
		var a=crowd(r)
		var b=crowd(u)
		if a and b:
			if r!=2 and u!=2 and a.size()!=b.size():
				if a.size()==1:pack_bag(b[0],r,1-world.guests[str(a[0])].side)
				else:pack_bag(a[0],u,1-world.guests[str(b[0])].side)
			else:
				var first=a.pick_random()
				var second=b.pick_random()
				var old_side=world.guests[str(first)].side
				pack_bag(first,u,world.guests[str(second)].side)
				pack_bag(second,r,old_side)
		world.swap=d+randi_range(53,91)
		changed=true
	if !held and d>=world.roll and !world.meeting and !in_transit():
		world.roll=d+randi_range(28,54)
		changed=true
		if randf()<.56:
			var best=-1
			for r in range(3,9):
				var ids=crowd(r)
				if ids.size()!=2:continue
				var a=ids[0]
				var b=ids[1]
				var k=pair_key(a,b)
				if k==state.previous or d-world.cool.get(str(r),0)<190 or d-max(world.guests[str(a)].at,world.guests[str(b)].at)<10:continue
				var weight=(4 if rules.world[a]==rules.world[b] else 1)*(1+min(1,state.pair.get(k,0)/30.))
				var w=pow(randf(),1./weight)
				if w>best:
					best=w
					world.meeting={"a":a,"b":b,"r":r,"key":k,"idx":randi_range(0,2),"start":Time.get_unix_time_from_system(),"done":false}
			if world.meeting:world.cool[str(world.meeting.r)]=d
	if changed:save()
func walk_town():
	season()
	local_decor()
	var people=crowd(scene_id)
	var e=world.meeting
	var focus=e and e.r==scene_id and e.a in people and e.b in people
	var age=Time.get_unix_time_from_system()-e.start if focus else -1.
	var lane=[0,0,0,208,201,231,232,198,204][scene_id]
	for j in people.size():
		var id=people[j]
		var dir=-1 if world.guests[str(id)].side else 1
		var u=fmod(Time.get_unix_time_from_system()*.22,TAU)+id*.9
		var x=240-dir*(91+40*sin(u))
		var g=clampf(min(age/2.85,(9.2-age)/2.85),0,1) if focus else 0.
		x=x*(1-g)+(240-dir*23)*g
		var arrival=clampf((Time.get_unix_time_from_system()-world.guests[str(id)].at)/3.6,0,1)
		x=lerpf(240-dir*222,x,arrival)
		var dx=dir if arrival<1 else -dir*cos(u)
		if g>0 and g<1:dx=dir if age<5 else -dir
		var plan=world.guests[str(id)].get("leave",{})
		if plan:
			x=lerpf(x,240-dir*265,clampf((Time.get_unix_time_from_system()-plan.start)/5.4,0,1))
			dx=-dir
		var face=dir if g>=1 else (0 if abs(dx)<.19 else sign(dx))
		person(9+id,x,lane,face)
	flush_people()
	if focus and age>3.02 and age<5.06:
		var pic=int(rules.walks[scene_id-3][e.idx][0])
		var f=clampf((age-3.15)/1.22,0,1)
		if pic>=0:draw_texture_rect(props[pic],Rect2(round(254-28*f if world.guests[str(e.a)].side else 226+28*f)-9,round(lane-26-8*sin(PI*f))-9,18,18),false)
	if scene_id==3:
		for n in 31:
			var x=round(fposmod(n*139+12*time+16*sin(time+n),480))
			var y=round(fposmod(n*61+time*(10+n%9),264))
			box(x,y,2+int(n%3==0),1,"ffd1e2db")
			box(x+1,y-1,1,1,"e893b4c2")
	elif scene_id==4:
		for n in 12:
			var p=fmod(time*.67+n*.27,1)
			if p<.36:
				draw_set_transform(Vector2(32+n*37,165+(n*29)%91),0,Vector2(1,.28))
				draw_arc(Vector2.ZERO,2+18*p,0,TAU,16,Color(.7,.92,1,.36-p))
				draw_set_transform(Vector2.ZERO,0)

var hp=-1
var hs=-1
var stroke=[]
var ztool=0
var before=[]
var knock=-1
func travel(j):
	panel.hide()
	click(-j)
func furnish():
	line(t27("雀庄陈设　·　%d 枚")%state.money,18,12,21)
	button_at(t27("关闭"),696,9,85,panel.hide)
	if state.owns[16]:
		for j in 4:button_at([t27("朱红"),t27("青瓷"),t27("藤紫"),t27("山吹")][j],270+j*96,10,89,dye.bind(j))
	else:line(t27("购入福愿达摩后可换色"),285,16)
	for j in 10:
		var x=14+(j%5)*155
		var y=57+int(j/5)*165
		paint(x,y,147,154,"5a3f34")
		art(int(rules.hpic[j]),x+15,y+3,117,65)
		line(rules.home[j][0],x+25,y+69)
		button_at(t27("摆放") if j in state.collection else t27("试摆 %d枚")%rules.home[j][1],x+4,y+102,75 if at15(j)!=null else 138,try_home.bind(j))
		if at15(j)!=null:button_at(t27("收起"),x+83,y+102,60,store_home.bind(j))
	line(t27("拖动或点击地面试摆。蓝色可放，红色需挪开。确认后扣款。"),25,401)
func dye(j):
	state.tint=j
	save()
	menu(14)
const FSHOP=[1,6,7,9,13,16]
var anchor15=Vector2(-1,-1)
var drag15={}
var hovering15=false
var tab15=1
func load_floor15():
	if !state.has("floor15"):
		state.floor15={}
		for j in 8:
			if int(state.layout[j])>=0:state.floor15[str(int(state.layout[j]))]=rules.slots[j].duplicate()
	state.owned15=state.get("owned15",[]).map(func(v):return int(v))
func info15(i):
	if i>=50:return rules.more16[(i%10-1)*3+int(i/10)-5]
	return rules.stalls[i-43] if i>=40 else (rules.local15[i-31] if i>=30 else (rules.furniture[i-10] if i>=10 else rules.home[i]))
func pic15(i):
	if i>=30:return int(info15(i)[2])
	if i==26 and state.tint:return 86+int(state.tint)
	return int(rules.map.sprite[i-10] if i>=10 else rules.hpic[i])
func paid15(i):
	if i>=40 and i<50:return state.extras[i-43]!=0
	if i>=30:return i in state.owned15
	if i>=10:return state.owns[i-10]
	return i in state.collection
func price15(i):
	return int(info15(i)[2 if i>=10 and i<30 else 1])
func at15(i):
	var p=state.floor15.get(str(i),[])
	if i>=40 and i<50:
		var v=state.extras[i-43]
		if v in [0,3]:return null
		if !p:
			var a=info15(i)
			return Vector2((353 if i==49 else 480-a[3]) if v==2 else a[3],[189,186,255,225,183,180,214][i-43])
	if p:return Vector2(p[0],p[1])
	if i>=10 and i<30 and paid15(i):return pos(i-10)
	return null
func decor16(r):
	var ids=[30+r]
	if r>=3:ids.append(40+r)
	ids.append_array([50+r,60+r,70+r])
	return ids
func settle16(i):
	var p=at15(i)
	if p==null or p.y>=249:return
	for gap in 481:
		for x in [p.x-gap,p.x+gap]:
			for y in [255,251,262,267]:
				if !conflict15(i,Vector2(x,y)):
					state.floor15[str(i)]=[int(x),y]
					return
func items15():
	var items=range(10) if scene_id==0 else decor16(scene_id)
	if !scene_id:
		for i in FSHOP:items.append(10+i)
	items=items.filter(func(i):return at15(i)!=null)
	items.sort_custom(func(a,b):return at15(a).y<at15(b).y)
	return items
func foot15(i):
	return Vector2(ceil(props[pic15(i)].get_width()*.5)-1,[11,11,13,11,24,12,13,17,10,12][i] if i<10 else 11)
func conflict15(i,p):
	var x=p.x
	var y=p.y
	var w=foot15(i).x
	var h=foot15(i).y
	var r=scene_id
	if x-w<4 or x+w>476 or y>267 or y<[80,180,203,149,145,197,207,150,159,140][r]:return t27("超出地面")
	for limits in rules.footLimits[r]:
		if x+w>=limits[0] and x-w<=limits[1] and y<limits[2]:return t27("原有陈设需要留空")
	if !r:
		var cx=pos(2).x if state.owns[2] else 240
		if y<193 and (x-w<35 or x+w>451 or x-w<89 and y<158 or x+w>374 and y<127):return t27("柜台或酒桶")
		if y>109 and y-h<193 and abs(x-cx)<w+87 or y>=194 and y-h<212 and abs(x-cx)<w+19:return t27("牌桌和座位")
		if y>=96 and y-h<=105 and x+w>=166 and x-w<=314:return t27("窗边通道")
		if y>=135 and y-h<187 and (abs(x-116)<w+15 or abs(x-349)<w+15):return t27("作坊通道")
		if y>=203 and y-h<=212:return t27("过道需要留空")
	else:
		if r==5 and i in [35,45,75] and y<249:return t27("浅盆请放在石板路前侧")
		var lane=[0,209,0,208,201,231,232,198,204,0][r]
		if lane and y>=lane-6 and y-h<=lane+6 and (r!=1 or x+w>78 and x-w<415):return t27("请留出走道")
		if r==1 and y<227 and x+w>78 and x-w<415:return t27("田边通道")
		if r==2 and x+w>=190 and x-w<=263:return t27("下水通道")
		if r==9:
			if (x+w>=395 and y-props[pic15(i)].get_height()<151) or (x+w>139 and x-w<340 and y-h<230):return t27("留给鹿威和访客")
			for entry in state.sand:
				if entry[0]>1 and abs(entry[1]-x)<w+18 and abs(entry[2]-y)<20:return t27("已有景石或花木")
		for j in 18:
			if state.owns[j] and int(rules.map.room[j])==r and abs(pos(j).x-x)<w+17 and abs(pos(j).y-y)<24:return t27("位置已占用")
	for k in items15():
		if k==i:continue
		var b=at15(k)
		var size=foot15(k)
		var near_id=k if b.y>y else i
		var gap=maxf(14.,props[pic15(near_id)].get_height()*.58)
		if abs(b.x-x)<w+size.x+3 and ((b.y>=y-h-3 and b.y-size.y<=y+3) or abs(b.y-y)<gap):return t27("家具重叠")
	for a in cast:
		if abs(x-a.x)<w+9 and a.y>=y-h-3 and a.y<=y+3:return t27("有人经过")
	return ""
func try_home(j):
	travel(j%10 if j>=30 else 0)
	hp=j
	holding=-1
	var p=at15(j)
	hovering15=p==null
	anchor15=Vector2(-1,-1) if p==null else p
	hs=0 if p!=null else -1
func store_home(j):
	state.floor15.erase(str(j))
	if j>=40 and j<50:state.extras[j-43]=3
	if j in state.layout:state.layout[state.layout.find(j)]=-1
	save()
	menu(14 if j<30 else 15)
func cancel15():
	hp=-1
	hs=-1
	drag15={}
	hovering15=false
	controls[10].disabled=false
func set_home():
	if hp<0 or hs<0:return
	var why=conflict15(hp,anchor15)
	if why:
		say(why)
		return
	if !paid15(hp):
		var price=price15(hp)
		if state.money<price:
			say(t27("还差 %d 枚")%(price-state.money))
			return
		state.money-=price
		if hp<10:state.collection.append(hp)
		elif hp<30:state.owns[hp-10]=true
		elif hp<40 or hp>=50:state.owned15.append(hp)
	if hp>=40 and hp<50:state.extras[hp-43]=1
	state.floor15[str(hp)]=[int(anchor15.x),int(anchor15.y)]
	cancel15()
	save()
	sound(3)
func preview15():
	for j in 3:controls[8+j].visible=false
	for j in [8,10]:controls[j].visible=true
	controls[8].text=t27("取消")
	var why=t27("拖动或点击地面") if hs<0 else conflict15(hp,anchor15)
	controls[10].text=why if why else (t27("确认摆放") if paid15(hp) else t27("购入 %d 枚")%price15(hp))
	controls[10].disabled=why!=""
	if hs<0:return
	var f=foot15(hp)
	var pic=props[pic15(hp)]
	draw_texture(pic,anchor15-Vector2(round(pic.get_width()*.5),pic.get_height()),Color(1,1,1,.49 if why else .88))
	var area=Rect2(anchor15-f,Vector2(f.x*2,f.y))
	draw_rect(area,Color("ff443a63" if why else "208def68"))
	draw_rect(area,Color("ff776b" if why else "74caff"),false,1)
func draw_items15(lo,hi):
	for i in items15():
		if i==hp:continue
		var p=at15(i)
		if p.y<=lo or p.y>hi:continue
		if i>=10 and i<30:
			furniture(i-10)
			continue
		var pic=props[pic15(i)]
		var sz=pic.get_size()
		var fade=0.
		for who in cast:
			if p.y>who.y:
				fade=maxf(fade,clampf((sz.x*.5+17-abs(p.x-who.x))/15.,0,1)*clampf((who.y-24-p.y+sz.y)/15.,0,1))
		if i in [35,45,75]:
			draw_set_transform(p-Vector2(1,1),0,Vector2(1,6.8/sz.x))
			draw_circle(Vector2.ZERO,sz.x*.53,Color("2313264d"))
			draw_set_transform(p-Vector2(0,1),0,Vector2(1,4.8/sz.x))
			draw_circle(Vector2.ZERO,sz.x*.42,Color("241726ad"))
			draw_set_transform(Vector2.ZERO)
		else:box(p.x-sz.x*.45,p.y-4,sz.x*.9,4,"23152055")
		if i in [3,34,43,54,72]:
			for d in 8:draw_circle(p-Vector2(0,sz.y*.45),sz.y*.65-d*1.7,Color("ffc2690d"))
		draw_texture(pic,p-Vector2(round(sz.x*.5),sz.y),Color(1,1,1,1-.63*fade))
func aisle15(j,x,y):
	if j<1 or j>3 or y<198:return y
	for i in items15():
		var pt=at15(i)
		var sz=foot15(i)
		var k=clampf((sz.x+31-abs(x-pt.x))/21,0,1)
		if pt.y>=185 and pt.y<=202:y=max(y,207+(pt.y-185)*.21*k)
		if pt.y-sz.y>212 and pt.y-sz.y<227:y=min(y,214-7*k)
	return y
func over15(i,p):
	var sz=props[pic15(i)].get_size()
	return Rect2(at15(i)-Vector2(sz.x/2,sz.y),sz).has_point(p)
func input15(e):
	if e is InputEventKey and hp>=0 and e.pressed:
		if e.keycode==KEY_ESCAPE:cancel15()
		elif hs>=0:
			var d={KEY_LEFT:Vector2.LEFT,KEY_RIGHT:Vector2.RIGHT,KEY_UP:Vector2.UP,KEY_DOWN:Vector2.DOWN}
			if e.keycode in d:
				anchor15+=d[e.keycode]*(4 if e.shift_pressed else 1)
				hovering15=false
		return true
	if !(e is InputEventMouse or e is InputEventScreenTouch or e is InputEventScreenDrag):return false
	if (e is InputEventScreenTouch or e is InputEventScreenDrag) and ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch",true):return false
	var p=(e.position/2).round()
	if e is InputEventMouseMotion or e is InputEventScreenDrag:
		if drag15:
			if hp<0 and p.distance_to(drag15.start)<4:return true
			if hp<0:try_home(drag15.i)
			anchor15=p+drag15.offset
			hs=0
			hovering15=false
			return true
		if hp>=0 and hovering15:
			anchor15=p
			hs=0
		return hp>=0
	if e is InputEventMouseButton and e.button_index!=MOUSE_BUTTON_LEFT:return false
	if !e.pressed:
		if drag15:
			if hp>=0:
				anchor15=p+drag15.offset
				hs=0
			elif drag15.i>=10 and drag15.i<30:
				if drag15.i==26:state.tint=(int(state.tint)+1)%4
				tap_prop(drag15.i-10)
				save()
			drag15={}
			return true
		return hp>=0
	var idx=hp
	if idx<0:
		if cast.any(func(a):return abs(p.x-a.x)<14 and p.y>=a.y-51 and p.y<=a.y+2):return false
		for i in items15():
			if over15(i,p):idx=i
		if idx<0:return false
	var offset=Vector2.ZERO
	if hp<0:offset=at15(idx)-p
	elif hs>=0 and Rect2(anchor15-Vector2(foot15(idx).x,props[pic15(idx)].get_height()),props[pic15(idx)].get_size()).has_point(p):offset=anchor15-p
	drag15={"i":idx,"offset":offset,"start":p}
	if hp>=0:
		hovering15=false
		anchor15=p+offset
		hs=0
	return true

func zen_tool(n):
	stroke=[]
	if n==8:
		if state.sand:state.sand.pop_back()
		elif before:
			state.sand=before
			before=[]
	elif n>=9:
		before=state.sand
		state.sand=rules.sample.duplicate(true) if n==10 else []
		ztool=0
	else:ztool=n
	save()
func etch(p,first):
	if !Rect2(0,122,480,148).has_point(p):return
	if first:
		if state.sand.size()>=80:
			say(t27("已满 80 笔，可撤销或重整"))
			return
		if ztool>=2:
			for i in items15():
				var a=at15(i)
				if abs(a.x-p.x)<foot15(i).x+18 and abs(a.y-p.y)<20:
					say(t27("这里已经有陈设了"))
					return
		if ztool==6 and p.clamp(Vector2(25,134),Vector2(454,261)).distance_to(Vector2(418,149))<37:
			say(t27("这里已经有一只石钵了"))
			return
		if ztool:
			state.sand.append([ztool,clampf(p.x,25,454),clampf(p.y,134,261)])
			sound(3)
		else:
			if time-rake_at>.205:
				sound(11)
				rake_at=time
			stroke=[[p.x,p.y]]
			state.sand.append([0,stroke])
		save()
	elif stroke and stroke.size()<145:
		if p.distance_to(Vector2(stroke[-1][0],stroke[-1][1]))>3:
			stroke.append([p.x,p.y])
			if time-rake_at>.205:
				sound(11)
				rake_at=time
func cat_point(progress):
	var path=[[219,212],[215,218],[207,221],[197,221],[189,218],[185,212],[186,201],[195,206],[209,206],[218,201],[219,212]]
	var j=clampi(floori(progress),0,9)
	return Vector2(path[j][0],path[j][1]).lerp(Vector2(path[j+1][0],path[j+1][1]),clampf(progress-j,0,1)).round()
func sand_draw():
	if weather()==4:box(0,121,480,149,"eef5ff49")
	var things=[]
	for a in state.sand:
		if a[0]>1:
			things.append(a)
			continue
		if a[0]==1:
			draw_set_transform(Vector2(a[1],maxf(151,a[2])),0,Vector2(1,.5))
			draw_circle(Vector2.ZERO,60,Color("decfbc"))
		for off in [1,0]:
			var col=Color("fff8dfab" if off else "735f5088")
			for n in range(-2,3):
				if a[0]==1:
					draw_arc(Vector2(0,off*2),40+n*8,0,TAU,90,col,1.45)
				else:
					var arr=a[1]
					var pts=PackedVector2Array()
					for j in arr.size():
						var v=arr[maxi(0,j-2)]
						var w=arr[mini(arr.size()-1,j+2)]
						var u=atan2(2.*(w[1]-v[1]),w[0]-v[0])
						pts.append(Vector2(arr[j][0]-8*n*sin(u),maxf(121,arr[j][1]+4*n*cos(u)+off)))
					if pts.size()>1:draw_polyline(pts,col,1)
					else:draw_line(pts[0]-Vector2(5,0),pts[0]+Vector2(5,0),col)
		draw_set_transform(Vector2.ZERO)
	things.sort_custom(func(a,b):return a[2]<b[2])
	for a in things:
		box(a[1]-21,a[2]-5,42,5,"462f1733")
		prop(77+int(a[0]),a[1],a[2])
	local_decor()
	var f=fmod(time,9)/9.
	var u=0. if f<.71 else (pow(clampf((f-.71)/.13,0,1),2) if f<.84 else (1. if f<.905 else 1-sin((f-.905)/.095*PI/2)))
	var angle=.19-.88*u
	draw_set_transform(Vector2(437,132),0,Vector2(1,.16))
	draw_circle(Vector2.ZERO,25,Color("47372533"))
	draw_set_transform(Vector2(413,146),0,Vector2(1,.24))
	draw_circle(Vector2.ZERO,21,Color("48352240"))
	draw_set_transform(Vector2.ZERO)
	prop(100,435,130)
	prop(138,449,135)
	var reach=126 if u>.72 else roundi(108-20*tan(angle))
	for j in range(92,reach):
		box(418,j,1,1,"81afafbc")
		if (j-roundi(time*30))%7:box(417,j,1,1,"e5fcf3da")
	draw_set_transform(Vector2(438,108),angle)
	prop(101,-6,4)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect_region(props[100],Rect2(435,108,6,23),Rect2(34,22,8,29))
	box(436,106,4,4,"473124")
	box(437,107,2,2,"e2b771")
	prop(94,413,149)
	if u>.51:
		var lip=Vector2(438,108)-22*Vector2(cos(angle),sin(angle))
		for j in range(roundi(lip.y),127):
			var pct=(j-lip.y)/(126-lip.y)
			var xx=roundi(lerpf(lip.x,414,2*pct-pct*pct))
			box(xx,j,1,1,"e4ffff")
			if (j-roundi(time*34))%5:box(xx+1,j,1,1,"afe4e5c9")
	if u>.51 or (f>.905 and f<.98):
		draw_set_transform(Vector2(414,126),0,Vector2(1,.24))
		draw_arc(Vector2.ZERO,3+fmod(time*7,4) if u>.51 else 4+(f-.905)*66,0,TAU,24,Color(.78,.95,.94,.63 if u>.51 else (.98-f)*6),1)
		draw_set_transform(Vector2.ZERO)
	if f>.967 and knock!=int(time/9):
		sound(13)
		knock=int(time/9)
	if stroke:
		for n in 22:box(stroke[-1][0]+sin(n*42)*12,stroke[-1][1]-2-fmod(n+time*20,9),2,1,"fff2d9" if n%2 else "b49d82")
	var s=weather()
	for j in 29:
		var x=fmod(47*j+10*sin(j+time),480)
		var y=fmod(j*71+time*(4 if s==2 else 12+j%8),270)
		if s==2:
			if j%3==0:box(x,y,2,1,"ffe7a381")
			continue
		box(x,y,3,2,["","f6baccce","","c46636ca","fafbffee"][s])
		box(x+1,y-1,1,2,"a84126" if s==3 else "fff6f3")
	var sketch=Time.get_unix_time_from_system()-world.rest.at if world.rest and world.rest.cat else -1.
	var ink=clampf((sketch-11)/3.4,0,1)
	if ink>0 and ink<1 and sin(ink*7*PI)>-.4 and time-rake_at>.205:
		rake_at=time
		sound(11)
	if now()<world.paw or ink>0:
		var pts=PackedVector2Array()
		var k=ink if ink>0 else 1.
		var count=minf(10.,k*10./.73)
		for j in range(ceili(count)+1):pts.append(cat_point(minf(j,count)))
		var alpha=1. if ink>0 else clampf((world.paw-now())/30.,0,1)
		draw_set_transform(Vector2(0,1))
		draw_polyline(pts,Color(.98,.94,.84,alpha),1.4)
		draw_set_transform(Vector2.ZERO)
		draw_polyline(pts,Color(.53,.43,.35,alpha),1.4)
		for a in [-1,1]:
			if k>.74+(a+1)*.036:draw_rect(Rect2(201+6*a,211,2,3),Color(.45,.36,.29,alpha))
			if k>.89:
				for n in [0,3]:draw_rect(Rect2(198+14*a,213+n,8,1),Color(.56,.45,.33,alpha))
		if k>.83:draw_rect(Rect2(201,214,3,2),Color(.51,.4,.29,alpha))
	if now()<world.flower:
		for a in things:
			if int(a[0]) in [2,3]:
				box(a[1]+20,a[2]-4,2,7,"55773e")
				for j in 6:box(a[1]+20+3*cos(j),a[2]-4+2*sin(j),3,3,"ffadc5")
				box(a[1]+20,a[2]-4,2,2,"ffde89")
				break
	var v=world.rest
	if v and now()>=v.at:
		for i in 2:
			var age=Time.get_unix_time_from_system()-v.at
			var g=clampf(min(age,57-age)/3.8,0,1)
			var x=240+(1 if i else -1)*(20+62*g)
			if v.cat and int(v.ids[i])==19 and age>6 and age<21:
				var z=clamp(min((age-6)/4.7,(21-age)/5.7),0,1)
				var beat=sin(age*6.45)
				var tip=cat_point(10*ink/.73) if ink<.73 else Vector2(202+sin(ink*42)*8,212+3*beat)
				var reach15=clampf((age-10.7)*4,0,1)*clampf((15.3-age)*3,0,1) if z==1 else 0.
				var xx=x+(235-x)*z+reach15*(beat*.85+.29*(tip.x-219))
				var yy=114+22*g+88*z+reach15*(1.8*beat+.26*(tip.y-211))
				person(28,xx,yy,-1 if z==1 else (0 if age<15 else 2),-1,false,64,-1,sand_brush.bind(z,tip,reach15,ink))
				continue
			if g>=1:prop(6,x,133)
			person(9+int(v.ids[i]),x,114+22*g,0 if g>=1 else (1 if i else -1)*(1 if age<40 else -1),-1,false,55 if g>=1 else 64)
		flush_people()

func sand_brush(z,tip,reach15,ink):
	if z==1:
		var hand=motion[28].pos.round()-Vector2(7,19)
		tip=hand.lerp(tip,reach15)
		draw_line(hand,tip,Color("72543d"),2)
		box(hand.x-2,hand.y-1,4,3,"f7d0ab")
		if ink>0 and ink<1:
			for j in 4:box(tip.x+4*sin(7*j+time*5),tip.y-fmod(time*20+j*3,6),1,1,"fff4dc")
var rake_at=-99.
func weather():
	if state.weather:return int(state.weather)
	return 1+int(((int(Time.get_date_dict_from_system().month)+9)%12)/3)
func floor_line15():return [0,209,200,208,201,231,232,198,204,231][scene_id]
func local_decor():
	draw_items15(-1,floor_line15())
func local_tab15(k):
	tab15=k
	menu(15)
func local_shop():
	line(t27("各地陈设   ·   %d 枚")%state.money,18,9,22)
	button_at(t27("关闭"),690,10,90,panel.hide)
	for j in range(1,10):
		button_at(rules.places[j],14+(j-1)*86,51,82,local_tab15.bind(j)).disabled=j==tab15
	button_at(t27("季节 · ")+rules.seas[state.weather],507,10,158,rotate_season)
	var ids=decor16(tab15)
	for j in ids.size():
		var i=ids[j]
		var x=16+j%3*258
		var y=100+int(j/3)*146
		paint(x,y,246,138,"5a3f34")
		art(pic15(i),x+72,y,96,64)
		line(rules.places[i%10]+" · "+info15(i)[0],x+18,y+64,15)
		button_at(t27("摆放") if paid15(i) else t27("试摆 %d 枚")%price15(i),x+12,y+91,123,try_home.bind(i))
		if at15(i)!=null:button_at(t27("收起"),x+143,y+91,90,store_home.bind(i))
	line(t27("拖动或点地面试摆，蓝色可放，红色需挪开。"),22,405,16)
func rotate_season():
	state.weather=(int(state.weather)+1)%5
	save()
	menu(15)
func season():
	if scene_id==5:
		for j in 3:
			var f=fmod(time+j*1.73,5.2)/2.4
			if f>=1:continue
			var x=[152,318,236][j]
			var y=[59,70,47][j]
			var col=Color(["ffcf86","f9b4ae","c2e4dd"][j])
			for a in 42:
				for h in 7:
					var g=f-h*.022
					if g<0:continue
					var d=(1-pow(1-g,3))*(46 if a%2 else 30)
					col.a=(1-f*f)*(1-h*.14)
					draw_rect(Rect2(round(x+d*cos(a*2.4)),round(y+d*sin(a*2.4)+18*g*g),2,2 if h==0 else 1),col)
			for n in 9:box(x+sin(4*time+n)*6,179+n,7,1,"ffd79666")
	if scene_id==6:
		for n in 21:box(175+(n*53)%251,117+(n*13)%21,3,1,"ffeed477")

		var tx=round(748-fmod(time,24)*127)
		if tx> -350:
			prop(90,tx,185)
			prop(90,tx-230,185)
	if scene_id in [7,8]:
		for n in 55:
			var x=153+(n*73)%208
			var y=30+fmod(n*31+time*(97 if scene_id==7 else 9+n%12),78 if scene_id==7 else 65)
			if scene_id==7:box(x,y,1,4,"b4dbee5b")
			else:box(x+6*sin(time+n),y,2,2,"fff5e6c7")

var gift_start12=-20.
var gift_id=-1
var near_data={}
func open_near():
	if where(target)!=scene_id or scene_id not in [2,7] or world.guests.get(str(target),{}).has("leave"):
		panel.hide()
		return
	var hot=scene_id==2
	if hot and wait16()>0:
		menu(12)
		return
	if !hot and (!paying19 or state.money<cafe_price19()):
		menu(17)
		return
	var level=0 if state.love[target]<15 else (1 if state.love[target]<45 else 2)
	var bg=TextureRect.new()
	bg.texture=load("res://komachi06/talk/"+("snow" if hot else "rain")+".webp")
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bg.size=Vector2(800,450)
	bg.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	var lens=ShaderMaterial.new()
	lens.shader=preload("res://komachi06/depth16.gdshader")
	bg.material=lens
	panel.add_child(bg)
	var sheet=load("res://komachi06/talk/"+("s" if hot else "c")+str(target)+".webp").get_image()
	if sheet.is_compressed():sheet.decompress()
	var a=rules.spaAnchor[target] if hot else rules.anchor[target]
	var frames=[]
	var mat:ShaderMaterial
	for n in 6:
		var pic=sheet.get_region(Rect2i(0,0,256,256))
		if n:pic.blit_rect(sheet,Rect2i(n%2*128,256+84*int(n/2),120,84),Vector2i(a[2]-60,a[5]-31))
		frames.append(ImageTexture.create_from_image(pic))
	var art=TextureRect.new()
	art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	art.size=Vector2(256,256)
	art.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_child(art)
	var k=327.5/(a[6]-rules.bathTop[target]) if hot else 1.875
	art.scale=Vector2.ONE*k
	if hot:
		mat=ShaderMaterial.new()
		mat.shader=preload("res://komachi06/bath_surface.gdshader")
		mat.set_shader_parameter("origin_x",float(a[0]))
		mat.set_shader_parameter("pixel",float(k))
		art.material=mat
	var water=preload("res://komachi06/steam.gd").new()
	water.size=Vector2(800,450)
	water.hero=art
	water.hot=hot
	water.center=a[0]
	water.level=int(a[6])
	panel.add_child(water)
	var card=Panel.new()
	card.position=Vector2(55,356)
	card.size=Vector2(690,79)
	card.add_theme_stylebox_override("panel",lacquer19("202b32","d1a875"))
	panel.add_child(card)
	var tx=76
	var dishes20=[]
	if !hot:
		tile_art19(cup19,66,371,48)
		dishes20.append(panel.get_child(-1))
		tx=127
		if cake19>=0:
			tile_art19(cake19,114,371,48)
			dishes20.append(panel.get_child(-1))
			tx=171
	var title19=line(near_title19(),tx,368)
	title19.modulate=Color("ffd69b")
	var text12=rules.chat[target][level+3] if hot else cafe_lines19(level)
	text12=Voices20.script_lines(IDS[target],hot,level,text12).map(t27)
	var caption=line(text12[0],tx,392)
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.size=Vector2(627-tx,39)
	var more=button_at(t27("继续"),641,379,84,advance_near)
	button_at(t27("离开"),717,14,68,panel.hide)
	near_data={"bg":bg,"art":art,"base":Vector2(436-a[0]*k,337.5-a[6]*k) if hot else Vector2(clampf(560-a[0]*k,300,310),12),"pics":frames,"mat":mat,"lag":Vector2.ZERO,"velocity":Vector2.ZERO,"far":Vector2.ZERO,"prev":time,"blink":time+1.3,"smile":-10.,"caption":caption,"lines":text12,"more":more,"water":water,"move":Vector2.ZERO}
	near_data.merge({"anchor":a,"mask":sheet,"cool":-1.,"reacting":-1.,"title":title19,"warm":false})
	near_data.card=card
	near_data.dishes=dishes20
	init_emote24(near_data)
	init_talk20(near_data)
	if hot:state.soakUntil16=now()+int(rules.soakSeconds)
	else:
		state.money-=cafe_price19()
		world_record(t27("咖啡厅  ·  请")+names[target]+t27("享用")+cafe_name19()+t27("  -%d 枚")%cafe_price19())
	save()
	animate_near()
	chirp(target)
func animate_near():
	var n=near_data
	if !n or !is_instance_valid(n.bg):return
	var point=(panel.get_local_mouse_position()/Vector2(400,225)-Vector2.ONE).clamp(Vector2(-1,-1),Vector2.ONE)
	var dt=clampf(time-n.prev,0,.1)
	n.prev=time
	var steps=ceili(dt*150)
	for j in steps:
		var h=dt/steps
		n.lag=n.lag.lerp(point,1.-exp(-h*17.))
		n.velocity+=((n.lag-n.move)*164.-n.velocity*15.3)*h
		n.move+=n.velocity*h
		n.far=n.far.lerp(n.move,1.-exp(-h*7.))
	n.bg.material.set_shader_parameter("look",n.far)
	n.water.drift=n.move
	n.art.position=n.base.round()
	var u=time-n.blink
	var duration=.34 if n.smile>=0 and n.blink-n.smile<.5 else .16
	var step=0 if u<0 or u>duration+.06 else (1 if u<.06 or u>duration else 2)
	if u>duration+.06:n.blink=time+randf_range(2.3,5.3)
	var frame=step+(3 if n.smile>=0 and time>n.smile+.09 else 0)
	if n.reacting>0:
		if time>=n.reacting:restore_line19()
		else:
			var age=2.65-(n.reacting-time)
			if n.warm:frame=3 if age<.15 or age>.55 else (4 if age<.23 or age>.47 else 5)
			else:frame=1 if age<1.25 else 0
	if n.free and n.reacting<=0 and n.get("mood","")=="upset":
		var span=time-n.mood_at
		# Use the original half blink and neutral master only.
		if span<1.35:frame=1
		elif span<1.53:frame=0
		else:frame=step
	n.art.texture=n.pics[frame]
	tick_emote24(n)
	if n.water.hot:
		n.mat.set_shader_parameter("water_row",(337.5+sin(time*1.08)-n.art.position.y)/n.art.scale.y)
		n.mat.set_shader_parameter("phase",time)
	n.water.clock=time
	n.water.queue_redraw()

const TILE19=preload("res://komachi06/kissa19.png")
const PIXEL19=preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")
const PICK19=preload("res://komachi06/pick19.ogg")
var hud=Control.new()
var shade=ColorRect.new()
var drawer=Panel.new()
var fold=Button.new()
var toast=Label.new()
var hint19=Label.new()
var choosing19=false
var roster_page=0
var last_hud19=[]
var tiles19=[]
var status19=Label.new()

func lacquer19(fill,edge,depth=2):
	var s=StyleBoxFlat.new()
	s.bg_color=Color(fill)
	s.set_corner_radius_all(3)
	s.corner_detail=1
	s.set_border_width_all(1)
	s.border_color=Color(edge)
	s.shadow_size=depth
	s.shadow_color=Color("130e19b0")
	s.shadow_offset=Vector2(0,depth)
	s.set_content_margin_all(2)
	return s
func ink19(c,size=12):
	c.add_theme_font_override("font",font27 if size==12 else fonts)
	c.add_theme_font_size_override("font_size",size)
	c.add_theme_color_override("font_color",Color("fff0cf"))
	c.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	if c is Label:c.mouse_filter=Control.MOUSE_FILTER_IGNORE
func finish19(b,marked=false):
	ink19(b)
	b.add_theme_stylebox_override("normal",lacquer19("356058" if marked else "40323c","f4ce89" if marked else "98735f"))
	b.add_theme_stylebox_override("hover",lacquer19("416d63","ffdc9c"))
	b.add_theme_stylebox_override("pressed",lacquer19("25443f","e6b670",0))
	b.add_theme_stylebox_override("disabled",lacquer19("302931","60515a",0))
	b.add_theme_color_override("font_disabled_color",Color("aa97a1"))
	b.add_theme_color_override("font_hover_color",Color("fff7d6"))
	b.add_theme_constant_override("icon_max_width",26)
	b.add_theme_constant_override("h_separation",5)
	b.focus_mode=Control.FOCUS_NONE
func tile19(id):
	if !tiles19:
		for j in 16:
			var tex=AtlasTexture.new()
			tex.atlas=TILE19
			tex.region=Rect2(j%4*64,int(j/4)*64,64,64)
			tex.filter_clip=true
			tiles19.append(tex)
	return tiles19[id]
func badge19(b,id,tip):
	b.icon=tile19(id)
	b.expand_icon=true
	b.tooltip_text=tip
	if !b.text:b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
func init_hud(ui):
	hud.size=Vector2(960,540)
	hud.mouse_filter=Control.MOUSE_FILTER_IGNORE
	ui.add_child(hud)
	drawer.position=Vector2(787,52)
	drawer.size=Vector2(163,318)
	drawer.add_theme_stylebox_override("panel",lacquer19("292431","ba9065",3))
	hud.add_child(drawer)
	finish19(settings20)
	settings20.text=t27("邀约聊天")
	settings20.position=Vector2(8,274)
	settings20.size=Vector2(147,29)
	settings20.pressed.connect(menu.bind(18))
	drawer.add_child(settings20)
	drawer.hide()
	for i in 27:
		var b=Button.new()
		finish19(b)
		b.pressed.connect(click.bind(i))
		hud.add_child(b)
		controls.append(b)
		b.hide()
	finish19(fold)
	fold.text=t27("小町")
	fold.position=Vector2(872,10)
	fold.size=Vector2(78,34)
	badge19(fold,15,t27("经营、排班与设置"))
	fold.pressed.connect(toggle_drawer19)
	hud.add_child(fold)
	for l in [toast,hint19,status19,speech]:
		ink19(l)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		l.add_theme_stylebox_override("normal",lacquer19("253938","b7966b"))
		hud.add_child(l)
		l.hide()
	speech.add_theme_color_override("font_color",Color("51333c"))
	var paper=lacquer19("fff1cf","653e41")
	paper.set_content_margin_all(4)
	speech.add_theme_stylebox_override("normal",paper)
	status19.position=Vector2(795,58)
	status19.size=Vector2(147,25)
	hint19.position=Vector2(12,501)
	hint19.size=Vector2(166,26)
	shade.size=hud.size
	shade.color=Color("120e1c83")
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	ui.add_child(shade)
	ui.add_child(panel)
	panel.add_theme_stylebox_override("panel",lacquer19("28232f","d2a675",4))
	panel.position=Vector2(80,45)
	panel.size=Vector2(800,450)
	panel.hide()
	shade.hide()
	panel.visibility_changed.connect(func():
		drawer.hide()
		hud.visible=!panel.visible
		shade.visible=panel.visible
		if !panel.visible:
			end_chat20()
			near_data={}
			choosing19=false
			sync_controls18())
	sync_controls18()
func toggle_drawer19():
	drawer.visible=!drawer.visible
	sync_controls18()
func slot19(i,text,x,y,w,h=32,pic=-1,tip=""):
	var b=controls[i]
	b.text=text
	b.icon=null
	b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.tooltip_text=tip
	if pic>=0:badge19(b,pic,tip)
	b.position=Vector2(x,y)
	b.size=Vector2(w,h)
	b.show()
func sync_controls18():
	if panel.visible:return
	var placing=hp>=0 or editing>=0
	if placing:drawer.hide()
	var snapshot=[scene_id,placing,drawer.visible,state.money,state.buff,state.duty.duplicate(),ztool]
	if snapshot!=last_hud19:
		last_hud19=snapshot
		for b in controls:b.hide()
		fold.visible=!placing
		status19.visible=drawer.visible
		hint19.visible=scene_id==1 and !placing
		if placing:
			slot19(8,t27("取消"),286,495,110)
			slot19(10,t27("确认"),528,495,160)
		else:
			slot19(14,rules.places[scene_id],10,10,107,34,8,t27("出游地图"))
			slot19(6,"",788,10,36,34,10,t27("商店"))
			slot19(7,"",830,10,36,34,9,t27("背包 · %d 枚 · 小町每 5 分钟 +1 枚")%state.money)
			var auto19=t27("全部改自动") if state.duty.has(false) else t27("全部改手动")
			if drawer.visible:
				status19.text=t27("%d 枚  ·  汤泉加成 %d")%[state.money,state.buff]
				var rows=[[3,t27("排班"),12],[11,t27("手账"),11],[15,t27("雀庄陈设") if scene_id==0 else t27("当地陈设"),13],[4,t27("随机穿搭"),-1],[5,auto19,-1],[12,t27("声音"),-1],[13,t27("返回麻将") if is_main() else t27("模拟结算"),-1]]
				for j in rows.size():
					var r=rows[j]
					slot19(r[0],r[1],795,88+j*34,147,29,r[2])
			if scene_id==9:
				for j in 11:slot19(16+j,rules.zenkit[j],18+84*j,498,78)
			if scene_id in [0,1,2]:
				for j in (1 if scene_id==2 else 3):
					slot19(8+j,"",842-(0 if scene_id==2 else 2-j)*115,498,106,31,14 if scene_id==1 else -1)
	if placing:
		toast.visible=until>now() and note!=""
		if toast.visible:
			toast.text="  "+note+"  "
			toast.reset_size()
			toast.position=Vector2(round(480-toast.size.x*.5),460)
		return
	if scene_id==9:
		for j in 11:controls[16+j].modulate=Color("ffcd83") if ztool==j else Color.WHITE
	elif scene_id in [0,1,2]:
		var ready19=0
		for j in (1 if scene_id==2 else 3):
			var k=scene_id*3+j
			var b=controls[8+j]
			if scene_id==1:
				var count=ripe19(j).size()
				ready19+=count
				b.text=roles[j+4]+(t27("  收 %d")%count if count else "")
				b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
			else:
				b.text=labels[k]+("  %ds"%maxi(0,int(state.end[k])-now()) if state.end[k] else "")
		if scene_id==1:hint19.text=t27("点成熟作物收取  ·  %d 格")%ready19 if ready19 else t27("点空地播种 · 点幼苗浇水")
	toast.visible=until>now() and note!="" and !drawer.visible
	if toast.visible:
		toast.text="  "+note+"  "
		toast.reset_size()
		toast.size.y=26
		toast.position=Vector2(round(480-toast.size.x*.5),500 if scene_id in [3,4,5,6,7,8] else 462)

func button_at(s,x,y,w,fn):
	var b=Button.new()
	finish19(b)
	b.text=s
	b.position=Vector2(x,y)
	b.size=Vector2(w,32)
	b.pressed.connect(fn)
	panel.add_child(b)
	return b
func line(s,x,y,size=16):
	var l=Label.new()
	ink19(l,16 if size>=21 else 12)
	l.text=s
	l.position=Vector2(x,y)
	panel.add_child(l)
	return l
func portrait19(id,x,y,side):
	var a=TextureRect.new()
	var tex=AtlasTexture.new()
	tex.atlas=images[int(state.wear[id])*22+id]
	tex.region=Rect2(0,0,64,64)
	tex.filter_clip=true
	a.texture=tex
	a.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	a.position=Vector2(x,y)
	a.size=Vector2(side,side)
	a.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(a)
func select_roster19(index):
	choosing19=index>=0
	roster_page=maxi(0,index)
	menu(5)
func board():
	var who=int(state.team[chosen])
	if choosing19:
		line(roles[chosen]+t27("  ·  选择接班人"),32,73)
		button_at(t27("返回岗位"),620,61,144,select_roster19.bind(-1))
		for j in 12:
			var id=j+roster_page*12
			if id>=22:break
			var x=32+j%4*186
			var y=108+int(j/4)*87
			var b=button_at("          "+names[id],x,y,176,assign.bind(id))
			b.size.y=77
			b.disabled=who==id
			portrait19(id,x+2,y+5,64)
			var job=state.team.find(id)
			b.tooltip_text=t27("与")+roles[job]+t27("对调") if job>=0 else t27("换班")
		line(t27("已有岗位的角色会互换位置"),32,396)
		button_at(t27("下一页  1 / 2") if !roster_page else t27("上一页  2 / 2"),592,385,174,select_roster19.bind(1-roster_page))
		return
	for j in 9:
		var id=int(state.team[j])
		var x=28+j%3*250
		var y=69+int(j/3)*84
		var b=button_at("",x,y,241,pick_slot.bind(j))
		b.size.y=74
		if j==chosen:finish19(b,true)
		portrait19(id,x+7,y+4,64)
		line(roles[j],x+79,y+14).modulate=Color("e7b97d")
		line(names[id],x+79,y+41)
		if state.duty[maxi(0,j-3)]:line(t27("自动"),x+193,y+14).modulate=Color("92d9bb")
	paint(28,332,741,1,"745859")
	line(roles[chosen]+"  ·  "+names[who],30,351)
	button_at(t27("换人"),27,383,132,select_roster19.bind(0))
	button_at((t27("整桌") if chosen<4 else t27("岗位"))+(t27("改手动") if state.duty[maxi(0,chosen-3)] else t27("改自动")),168,383,156,toggle_role)
	button_at(t27("换常服") if state.wear[who] else t27("换浴衣"),333,383,143,change_robe)
	if chosen>=7:button_at(t27("换配方 · ")+rules.recipes[int(state.plan[chosen-7])][0],486,383,283,change_recipe)

var harvest_info19=""
var farm_buttons19=[]
var farm_all19:Button
func ripe19(i):
	var ids=[]
	var plots=state.beds[i].plots
	for n in 9:
		if plots[n]!=null and plots[n].end<=now():ids.append(n)
	return ids
func pick_sound19():
	if !state.fx:return
	var fx=AudioStreamPlayer.new()
	fx.stream=PICK19
	fx.pitch_scale=randf_range(.96,1.06)
	fx.volume_db=-6
	add_child(fx)
	fx.finished.connect(fx.queue_free)
	fx.play()
func harvest19(i,selection):
	var picked=0
	var gain=[0,0,0]
	var before=state.stock.duplicate()
	var cucumber=state.goods[6]
	for n in selection:
		var p=state.beds[i].plots[n]
		if p==null or p.end>now():continue
		gain[int(p.seed)]+=1
		picked+=1
		state.duty[i+1]=false
		state.beds[i].op=0
		work(i,n,2,0,true)
	if !picked:return
	save()
	pick_sound19()
	var parts=PackedStringArray()
	for j in 3:
		if gain[j]:
			var delta=int(state.stock[j]-before[j])
			parts.append([t27("糯米"),t27("草莓"),t27("青梅")][j]+(" +%d "%delta if delta else " ")+"%d/9"%state.parts[j])
	if state.goods[6]>cucumber:parts.append(t27("黄瓜 +1"))
	harvest_info19=t27("收下 %d 格   ")%picked+"  ".join(parts)
	if panel.visible and page==8:
		cell=-1
		menu(8)
	else:say(harvest_info19+t27("  ·  本田转手动"))
func choose_crop19(i,n):
	var p=state.beds[i].plots[n]
	if p!=null and p.end<=now():harvest19(i,[n])
	else:plot(i,n)
func all_ripe19():
	harvest19(plot_i,ripe19(plot_i))
func refresh_farm19():
	var b=state.beds[plot_i]
	var count=ripe19(plot_i).size()
	farm_all19.text=t27("收下成熟  × %d")%count
	farm_all19.disabled=!count
	for n in 9:
		var p=b.plots[n]
		var btn=farm_buttons19[n]
		btn.text=t27("空地")
		if p==null:continue
		btn.icon=props[10+6*int(p.kind)+stage(p)]
		btn.text=t27("收取") if p.end<=now() else "%ds"%ceili(p.end-now())
		btn.tooltip_text=[t27("糯米"),t27("草莓"),t27("青梅"),t27("黄瓜")][int(p.kind)]
		btn.modulate=Color("ffce82") if p.end<=now() else Color.WHITE
func plot_menu():
	var b=state.beds[plot_i]
	line(roles[plot_i+4]+"  ·  "+names[int(state.team[4+plot_i])]+(t27("  ·  喷灌") if covered(plot_i) else ""),33,76)
	button_at(t27("自动中 · 改手动") if state.duty[plot_i+1] else t27("手动中 · 改自动"),590,65,174,toggle_bed)
	farm_buttons19=[]
	for n in 9:
		var m=ORDER[n]
		var btn=button_at("",33+(m%3)*139,115+int(m/3)*80,130,choose_crop19.bind(plot_i,n))
		btn.size.y=71
		btn.add_theme_constant_override("icon_max_width",43)
		btn.expand_icon=true
		if n==cell:finish19(btn,true)
		farm_buttons19.append(btn)
	farm_all19=button_at("",474,115,290,all_ripe19)
	farm_all19.size.y=44
	badge19(farm_all19,14,t27("也可在庭院直接点成熟作物"))
	finish19(farm_all19,true)
	refresh_farm19()
	if cell>=0 and b.plots[cell]==null:
		for i in 3:button_at(t27("解锁青梅") if i==2 and !state.keys_open[0] else t27("种")+[t27("糯米"),t27("草莓"),t27("青梅")][i],474,172+i*43,290,manual.bind(1,i))
	elif cell>=0 and b.plots[cell].end>now():
		button_at(t27("已浇水") if b.plots[cell].wet else t27("浇这一格"),474,175,290,water19).disabled=b.plots[cell].wet
	else:
		line(t27("空地播种，幼苗浇水。"),484,198)
		line(t27("在庭院点成熟作物就能收下。"),484,226)
	line(t27("操作后本田转手动  ·  每格 +%d 点")%(3 if state.owns[0] else 2),478,317)
	paint(32,363,732,1,"725459")
	line(t27("集满 9 点入库     糯米 %d/9     草莓 %d/9     青梅 %d/9")%state.parts,33,387)
	if harvest_info19:line(harvest_info19,33,413).modulate=Color("a8e6c5")
func water19():
	if cell in ripe19(plot_i):harvest19(plot_i,[cell])
	else:manual(3)

const FOODS19=["冰美式","手冲咖啡","焦糖拿铁","抹茶拿铁","焦糖布丁","草莓蛋糕","咖啡冻","抹茶卷"]
const PRICES19=[2,3,4,4,2,3,2,3]
var cup19=0
var cake19=-1
var paying19=false
var response19={}
# Preference: region, trust, two greetings, boundary, familiar response. Same order as IDS.
const PERSONAL19=[
	["刘海",30,"听着呢，慢慢说。","留了个靠窗的位子。","刘海刚理好。让我自己来吧。","嗯，左边总有一缕不听话。谢谢。"],
	["发顶",20,"这节拍不错。","再敲两下就成歌了。","喂，别拿我的脑袋当鼓敲。","三连音？好，下段前奏就这么来。"],
	["脸颊",15,"轮到我了吗？","嘘，我在攒运气。","别戳啦，腮帮子又没藏糖。","被发现了？是偷偷吃了一颗糖。"],
	["鬓发",35,"第三次，记下了。","我在想刚才那一步。","耳边突然有动静，很难集中。","嗯，我知道是你。这次没被吓到。"],
	["鬓发",45,"有事就过来坐。","别急，还没打烊。","发簪容易松。别碰了。","簪子歪了？难怪一直听见流苏响。"],
	["发顶",30,"钟还没敲呢。","我在，这就过去。","请先问一声。突然这样，我会吃惊。","替我拂掉了什么吗？谢谢你的细心。"],
	["刘海",25,"嗯……刚才有风。","听到了。像雨点。","眼前暗下来……我不太喜欢。","啊，拨开以后，灯光像星星一样。"],
	["刘海",45,"有何贵干？","请说，我在听。","请不要随意碰我的头发。","是挡住眼睛了吗？多谢提醒。"],
	["脸颊",40,"……嗯。","在看叶子。","……不喜欢这样。","……这里沾了东西？谢谢。"],
	["鬓发",35,"刚才在想旋律。","嗯？我听着呢。","抱歉，靠耳朵太近了。","嗯，头发别到耳后，听得更清楚了。"],
	["发顶",40,"请说。","还有五分钟。","我不太习惯别人摸我的头。","是静电吗？这边的头发总是翘起来。"],
	["刘海",30,"等一下，换个角度。","镜头在这边哦。","停，刘海定型花了我半小时呢。","这边分开一点？嗯，镜头里确实好看。"],
	["脸颊",20,"找到你啦！","要去哪里玩？","怎么突然戳我？我可要躲开了。","在看我有没有睡着？我醒着呢！"],
	["发顶",35,"干嘛？我听见了！","有话就直说！","别摸我的头！我又不是小孩子！","头发乱了？……好啦，帮我弄好。"],
	["鬓发",30,"找我帮忙吗？","啊，刚才走神了。","那个……耳朵旁边，能别碰吗？","是有一缕头发缠住了呀，麻烦你了。"],
	["刘海",40,"请先举手。","哪里没听懂吗？","请别拨我的刘海。这样很失礼。","有墨迹吗？看来抄写时又不小心了。"],
	["鬓发",35,"水面动了一下。","你也听见回声了？","别扯那缕发丝，它还缠着水珠。","你接住了？我以为那滴水要落下去了。"],
	["脸颊",45,"……是在叫我吗？","刚才，有个词……","……对不起。能离远一点吗？","……脸上有东西？谢谢你告诉我。"],
	["刘海",25,"诶，找 Anon？","来得正好，帮我选！","哎，别动刘海！今天好不容易卷好的。","这样更自然吗？我拍一张看看！"],
	["发顶",30,"嗯？","有抹茶吗？","……别摸。","……像猫一样。"],
	["脸颊",45,"怎么啦？","嗯，我没走远。","那个，还是先打个招呼吧。","有东西沾着吗？谢谢。刚刚没注意到呢。"],
	["发顶",45,"听到了，有事？","……别一直敲啊。","别碰我头发。有什么事直接说。","又翘起来了？……谢了。"]
]
func cafe_price19():
	return PRICES19[cup19]+(0 if cake19<0 else PRICES19[cake19])
func cafe_name19():
	return t27(FOODS19[cup19])+("" if cake19<0 else " · "+t27(FOODS19[cake19]))
func choose_food19(i):
	if i<4:cup19=i
	else:cake19=-1 if cake19==i else i
	menu(17)
func tile_art19(id,x,y,w):
	var a=TextureRect.new()
	a.texture=tile19(id)
	a.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	a.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	a.position=Vector2(x,y)
	a.size=Vector2(w,w)
	a.mouse_filter=Control.MOUSE_FILTER_IGNORE
	panel.add_child(a)
func order_page19():
	line(t27("请")+names[target]+t27("喝咖啡"),30,17,21)
	line(t27("余 %d 枚")%state.money,502,23)
	button_at(t27("返回"),600,13,86,menu.bind(12))
	button_at(t27("关闭"),697,13,79,panel.hide)
	line(t27("饮品  ·  选一杯"),30,67)
	line(t27("甜点  ·  可选，再点一次取消"),30,211)
	for i in 8:
		var x=29+i%4*187
		var y=92+int(i/4)*143
		var b=button_at("",x,y,178,choose_food19.bind(i))
		b.size.y=107
		var chosen19=i==cup19 or i==cake19
		if chosen19:
			finish19(b,true)
			line(t27("已选"),x+9,y+9).modulate=Color("ffda93")
		tile_art19(i,x+57,y+8,64)
		line(t27(FOODS19[i]),x+20,y+80)
		line(t27("%d 枚")%PRICES19[i],x+128,y+80).modulate=Color("ffd48d")
	var cost=cafe_price19()
	line(cafe_name19()+t27("     合计 %d 枚")%cost,30,372)
	line(t27("余额不足。小町每 5 分钟 +1 枚，打完娱乐局也有奖励。") if state.money<cost else t27("确认后付给店家，入座与")+names[target]+t27("聊天。"),30,404)
	var pay=button_at(t27("付款入座  ·  %d 枚")%cost,547,372,222,confirm19)
	pay.size.y=45
	finish19(pay,true)
	pay.disabled=state.money<cost
func confirm19():
	if !panel.visible or page!=17 or scene_id!=7 or state.money<cafe_price19():return
	paying19=true
	menu(16)
	paying19=false
func cafe_lines19(level):
	var lines=rules.chat[target][level].duplicate()
	if level==0:
		match target:
			2:lines=[t27("那一份甜点，咱们分着吃？"),t27("我先问过了哦。")] if cake19>=0 else [t27("杯垫背面有个小印章！"),t27("集齐一排，能换一份布丁呢。")]
			4:lines[1]=t27("下回换我请。")
			7:lines=[t27("这里连杯碟都挑得很用心。"),t27("……多谢款待。")]
			8:lines=[t27("窗台上……"),t27("薄荷长新叶了。")]
			10:lines[1]=t27("来得及。谢谢。")
			11:lines=[t27("等一下，先别动杯子！"),t27("好，拍到了。窗上的雨也拍进去了。")]
			13:lines=[t27("好甜！"),t27("……谁说我不喜欢了？再给我一点！")] if cup19>=2 else lines
			14:lines[1]=t27("沾了一点水。我这儿有张干净的餐巾。")
			18:lines[0]=t27("这家店的桌子好上镜！")
			19:lines=[t27("抹茶。"),t27("……还想再来一份。")] if cup19==3 or cake19==7 else [t27("……下次要抹茶。"),t27("最大的。")]
			20:lines[1]=t27("嗯，谢谢你请我。")
			21:lines=[t27("……我今天没在 RiNG 上班。"),t27("这杯是给我的？谢了。")]
	if level==1 and target==11:lines[0]=t27("这杯在镜头里偏黄呢。")
	if level==1 and target==13 and cake19!=5:lines=[t27("你看，雨快停了。"),t27("喝完去练剑！你也来！")]
	if level==1:
		if target==3:lines=[t27("我记了二十次你点的饮品。"),t27("今天这杯，刚好排在第二十一格。")]
		if target==15 and cup19==3:lines=[t27("这抹茶的颜色真漂亮。"),t27("得记下来。研磨的粗细会有影响吗？")]
		if target==20:lines[1]=t27("谢谢。其实这杯不加糖也很香哦。")
	if level==2:
		if target==19 and cake19<0:lines=[t27("……听。"),t27("店里换歌了。")]
		if target==20:lines[1]=t27("其实我想吃那块草莓蛋糕。嗯，就最后那块。")
		if target==11:lines[1]=t27("拍到了窗外的猫。喵梦亲决定把它收进私人相册。")
		if target==14:lines[1]=t27("嗯，真的很好喝。下次换我请你，好吗？")
		if target==19:lines=[t27("……给你一口。"),t27("只一口。")]
	return lines
func near_title19():
	return names[target]+t27("    好感 %d")%state.love[target]+suffix24(target)
func region19(p,a):
	var dx=absf(p.x-a[2])
	var dy=p.y-a[5]
	if dy<=-27 and dx<35:return "发顶"
	if dy< -4 and dx<29:return "刘海"
	if dy>=2 and p.y<a[1]-4 and dx>=9 and dx<28:return "脸颊"
	if dx>=29 and dx<48 and dy>=-23 and dy<16:return "鬓发"
	return ""
const STOP27=["……手拿开。我不喜欢这样。", "喂！别乱碰，听见没有？", "这样一点也不好玩！", "请把手收回去。现在。", "失礼了吧。请自重。", "请停下。这让我很不舒服。", "……别碰我。", "请您知分寸。", "……不要。", "……请别这样。我很困扰。", "请保持距离。", "停。这个真的不行。", "我说，手拿开。", "你干什么啊！离我远点！", "……我不喜欢这样。请住手。", "这可不礼貌。请把手拿开。", "退后。别再靠近。", "……我不喜欢。别这样。", "等一下！这样很没礼貌诶！", "……走开。", "……我说，可以停下了吗？", "喂！手拿开！"]
const WARM27=["想坐近一点？先问我呀。", "胆子不小啊。想牵手就直说嘛。", "欸，撒娇也得先打声招呼吧？", "想靠近我的话，好好说出来。", "急什么。先问问我的意思吧？", "慢一点。牵手的话，我倒是愿意。", "……先问我。手，可以给你牵。", "笨蛋！想牵我的手就直说啊。", "先问我一下嘛……我也会害羞的。", "先征求我的意见。牵手倒是可以。"]
func react19(local):
	if !near_data or page!=16 or !panel.visible or is_instance_valid(sheet20) or near_data.get("waiting",false):return false
	var n=near_data
	if !Rect2(0,0,800,335 if n.water.hot else 450).has_point(local) or n.card.get_rect().has_point(local):return false
	var p=(local-n.art.position)/n.art.scale
	if !Rect2(0,0,256,256).has_point(p) or n.mask.get_pixelv(Vector2i(p)).a<.65:return false
	var pref=PERSONAL19[target]
	if time<n.cool:return false
	var dy=p.y-n.anchor[1]
	var body=dy>=26 and dy<=73 and absf(p.x-n.anchor[0])<=32
	if !body and region19(p,n.anchor)!=pref[0]:return false
	var high=state.love[target]>=pref[1]
	var adult=Chat20.ROMANCE24.find(IDS[target])
	if body:high=adult>=0 and state.love[target]>=75 and !cooling24(target)
	n.cool=time+3.2
	n.reacting=time+2.65
	n.warm=high
	if body:emote24("blush" if high else "anger",2.6)
	else:emote24(("blush" if target%2==0 else "sweat") if high else ("anger" if target in [1,2,7,13,21] else "sweat"),2.6)
	var old=int(state.love[target])
	if !high:
		state.happy[target]=0
		state.love[target]=maxi(-100,old-1)
		n.title.text=near_title19()+("  (-1)" if old>state.love[target] else "")
	var response=pref[5 if high else 4]
	if body:response=WARM27[adult] if high else STOP27[target]
	n.caption.text=Chat20.tr27(response,chat20.last_lang27 if n.free and chat20.last_lang27 else locale27)
	remember28(n,"上身衣物附近" if body else pref[0],!high,old-int(state.love[target]))
	if !high:save()
	if n.free:n.tip.text=n.title.text
	cafe_header32(n)
	n.more.text=t27("接着聊")
	chirp(target)
	animate_near()
	return true
func restore_line19():
	var n=near_data
	n.reacting=-1.
	emote24("none")
	refresh_caption20()
	n.blink=time+1.4

var first20={}
func opening20(n):
	var id=IDS[target]
	var turn=first20.get(id,randi_range(0,1))
	first20[id]=1-turn
	return t27(Voices20.VOICE[id][turn])

func mood20(kind):
	var n=near_data
	n.mood=kind
	n.mood_at=time
	n.smile=time if kind=="smile" else -1.
	n.blink=time+.18 if kind=="smile" else time+randf_range(1.6,2.8)
	animate_near()

const Chat20=preload("res://komachi06/chat20.gd")
const Voices20=preload("res://komachi06/voices20.gd")
var chat20=Chat20.new()
var sheet20:ColorRect
var fields20=[]
var help20:Label
var settings20=Button.new()

func end_chat20():
	chat20.reset_session()
	dismiss20()

func dismiss20():
	if is_instance_valid(sheet20):
		sheet20.hide()
		sheet20.queue_free()
	sheet20=null
	fields20.clear()
	help20=null

func edit20(parent,x,y,w,placeholder,secret=false):
	var e=LineEdit.new()
	e.position=Vector2(x,y)
	e.size=Vector2(w,30)
	e.placeholder_text=placeholder
	e.secret=secret
	e.secret_character="*"
	e.max_length=512 if secret else 240
	e.add_theme_stylebox_override("normal",lacquer19("181f29","85654f"))
	e.add_theme_stylebox_override("focus",lacquer19("193433","ddbb89"))
	ink19(e)
	e.add_theme_color_override("font_placeholder_color",Color("cebba6"))
	e.add_theme_color_override("caret_color",Color("fff4d1"))
	parent.add_child(e)
	return e

func to_sheet20(c):
	c.reparent(sheet20,false)
	return c

func open_config20():
	if is_instance_valid(sheet20) or is_instance_valid(chat20.request_node):return
	sheet20=ColorRect.new()
	sheet20.color=Color("10131ec4")
	sheet20.size=Vector2(800,450)
	panel.add_child(sheet20)
	var board20=Panel.new()
	board20.position=Vector2(82,34)
	board20.size=Vector2(636,382)
	board20.add_theme_stylebox_override("panel",lacquer19("292531","d4ab74"))
	sheet20.add_child(board20)
	to_sheet20(line(t27("邀约聊天"),109,54,22))
	to_sheet20(button_at("DeepSeek",242,49,104,deepseek21))
	to_sheet20(button_at(t27("本机 Ollama"),355,49,116,preset20))
	to_sheet20(button_at(t27("关闭聊天"),482,49,103,disable20))
	to_sheet20(button_at(t27("返回"),597,49,96,dismiss20))
	for j in 3:
		to_sheet20(line([t27("接口地址"),t27("模型名称"),t27("API 密钥")][j],111,111+j*48))
		var e=edit20(sheet20,198,104+j*48,494,[t27("https://你的服务地址/v1"),t27("填写服务端的模型名"),t27("本机可留空，本次小町内有效")][j],j==2)
		fields20.append(e)
	fields20[0].text=chat20.endpoint
	fields20[1].text=chat20.model
	fields20[2].text=chat20.token
	fields20[0].text_changed.connect(func(_s):
		if fields20.size()==3 and fields20[2].text!="":
			fields20[2].clear()
			help20.text=t27("地址已修改，原密钥已清除。请重新粘贴密钥。"))
	to_sheet20(line(t27("点发送后，服务会收到角色和场景、好感与关系、称呼和约定、"),111,251))
	to_sheet20(line(t27("最近点击、六轮对话及新消息。外部服务可能计费，只填信任的地址。"),111,273))
	to_sheet20(line(t27("关系、称呼和约定随存档保留。不存密钥和整段聊天。"),111,295))
	help20=to_sheet20(line(t27("尚未开启，仍可阅读剧情。") if !chat20.endpoint else t27("已开启  ·  ")+(t27("本机服务") if chat20.local else t27("外部服务")),111,325))
	help20.modulate=Color("ffd086")
	to_sheet20(line(t27("跟随聊天用语，也可以直接说「请用日语回复」。"),111,367)).modulate=Color("acccc4")
	to_sheet20(button_at(t27("应用并返回"),513,359,177,apply20))

func deepseek21():
	if Chat20.checked_url(fields20[0].text)!=Chat20.checked_url(Chat20.DEEPSEEK):
		fields20[2].clear()
	fields20[0].text=Chat20.DEEPSEEK
	fields20[1].text=Chat20.FLASH
	help20.text=t27("请粘贴 DeepSeek 完整密钥。发送消息会使用 API 余额。")
	fields20[2].grab_focus()

func preset20():
	fields20[0].text=Chat20.LOCAL
	fields20[1].text=Chat20.MODEL
	fields20[2].clear()
	help20.text=t27("请先在本机启动 Ollama，并准备对应模型。")
func disable20():
	chat20.disable()
	if near_data:near_data.erase("opener")
	dismiss20()
	if near_data:leave_free20()
	elif page==18:panel.hide()
func apply20():
	var msg=chat20.configure(fields20[0].text,fields20[1].text,fields20[2].text)
	if msg:
		help20.text=t27(msg)
		return
	dismiss20()
	if near_data:
		near_data.erase("opener")
		leave_free20()
		begin_free20()
	elif page==18:panel.hide()
func config_page20():
	open_config20()
	# This page only hosts the configuration dialog. Return to the town on dismissal.
	sheet20.tree_exited.connect(func():
		if page==18 and panel.visible:panel.hide(),CONNECT_ONE_SHOT)

func get_notes29(j):
	return Chat20.clean29(state.notes29.get(IDS[j],[]),bond24(j))

func store_notes29(j,rows):
	if !rows:state.notes29.erase(IDS[j])
	else:state.notes29[IDS[j]]=rows
	save()

func notes29():
	if !near_data or !near_data.free or near_data.waiting or is_instance_valid(sheet20):return
	near_data.input.release_focus()
	sheet20=ColorRect.new()
	sheet20.color=Color("10131e99")
	sheet20.size=Vector2(800,450)
	panel.add_child(sheet20)
	var board=Panel.new()
	board.position=Vector2(127,54)
	board.size=Vector2(546,342)
	board.add_theme_stylebox_override("panel",lacquer19("292531","d4ab74"))
	sheet20.add_child(board)
	to_sheet20(line(names[target]+"  ·  "+t27("小约定"),150,78,22)).modulate=Color("ffdb99")
	to_sheet20(button_at(t27("返回"),565,70,84,dismiss20))
	var rows=get_notes29(target)
	var labels29={"character":"你叫她","player":"她叫你","gift":"约好送她","plan":"约好去做","received":"已收下","done":"已完成"}
	if !rows:
		to_sheet20(line(t27("还没有约定。聊聊下次想一起做的事吧。"),152,199)).modulate=Color("efd6b5")
	var y=116
	for row in rows:
		to_sheet20(line(t27(labels29[row.kind]),152,y+6)).modulate=Color("9ad6c5")
		var v=to_sheet20(line(row.value,263,y+6))
		v.clip_text=true
		v.size=Vector2(292,20)
		v.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		v.tooltip_text=row.value
		v.mouse_filter=Control.MOUSE_FILTER_PASS
		var b=to_sheet20(button_at(t27("忘记"),565,y,84,forget29.bind(row)))
		b.size.y=26
		y+=34
	var help="已满。忘记一条会清空本次聊天上下文。" if rows.filter(func(r):return r.kind in ["gift","plan"]).size()>=Chat20.MAX_OPEN29 else "忘记一条会清空本次聊天上下文。"
	to_sheet20(line(t27(help),152,360)).modulate=Color("d1bdab")

func forget29(row):
	if !near_data or !is_instance_valid(sheet20):return
	var rows=get_notes29(target)
	if row not in rows:return
	rows.erase(row)
	store_notes29(target,rows)
	chat20.history.clear()
	chat20.edits29=[]
	near_data.last_spoken=near_data.opener
	near_data.last_face="calm"
	if near_data.reacting>0:restore_line19()
	display_answer20(near_data.opener)
	emote24("none")
	mood20("calm")
	dismiss20()
	notes29()

# One scale across the cafe cast. The dialogue column stays clear of the portrait.
func cafe_card32(n):
	if n.water.hot:return
	n.title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	n.tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	n.title.clip_text=true
	n.tip.clip_text=true
	n.title.size=Vector2(184,34)
	n.tip.size=Vector2(260,34)
	n.caption.position=Vector2(30,292 if n.free else 342)
	n.caption.max_lines_visible=4 if n.free else 3
	n.caption.size=Vector2(260,68 if n.free else 51)
	n.status.position=Vector2(30,403)
	n.chatbtn.position=Vector2(110,396)
	n.more.position=Vector2(207,396)
	n.more.size.x=84
	n.input.position=Vector2(28,362)
	n.input.size=Vector2(187,30)
	n.send.position=Vector2(222,362)
	n.send.size.x=69
	n.book.position=Vector2(28,396)
	n.book.size.x=78
	n.gear.position=Vector2(113,396)
	n.gear.size.x=86
	cafe_header32(n)

# Grow up, never push the response down across the input field.
func cafe_header32(n):
	if n.water.hot:return
	var l=n.tip if n.free else n.title
	var w=260 if n.free else (184 if n.dishes.size()==2 else 220)
	var key=[n.free,l.text,w]
	if n.get("header32",[])==key:return
	n.header32=key
	l.size=Vector2(w,16)
	var height=maxi(16,l.get_line_count()*(l.get_line_height()+2))
	var y=int(n.caption.position.y)-height-6
	l.position=Vector2(30,y)
	l.size=Vector2(w,height)
	var top=y-10
	if !n.free:
		top=mini(top,302)
		for j in n.dishes.size():
			var dish=n.dishes[j]
			dish.size=Vector2(38,38)
			dish.position=Vector2(253-j*38,top+2)
	n.card.position=Vector2(16,top)
	n.card.size=Vector2(288,434-top)

func init_talk20(n):
	n.merge({"actions28":[],"earned28":false,"good28":0,"seen28":[],"index":0,"free":false,"waiting":false,"answer":[],"part":0,"current":n.lines[0]})
	n.chatbtn=button_at(t27("聊一聊"),641,360,84,begin_free20)
	n.chatbtn.size.y=30
	n.more.position.y=396
	n.more.size.y=30
	n.book=button_at(t27("约定"),459,401,74,notes29)
	n.book.size.y=30
	n.input=edit20(panel,73,401,378,t27("说点什么……"))
	n.input.text_submitted.connect(send20)
	n.send=button_at(t27("发送"),541,401,82,submit20)
	n.send.size.y=30
	n.gear=button_at(t27("设置"),641,401,84,open_config20)
	n.gear.size.y=30
	n.tip=line("",76,351)
	n.tip.modulate=Color("ffe2a9")
	for c in [n.input,n.send,n.gear,n.tip,n.book]:c.hide()
	n.caption.position.y=390
	n.caption.size.y=39
	n.caption.clip_text=true
	n.caption.max_lines_visible=2
	n.caption.add_theme_constant_override("line_spacing",1)
	n.normal_x=n.caption.position.x
	n.status=line("",577,368)
	n.status.modulate=Color("e6c291")
	cafe_card32(n)
	refresh_caption20()

func refresh_caption20():
	var n=near_data
	if !n:return
	n.title.text=near_title19()
	if n.free:
		n.caption.text=n.current
		n.tip.text=names[target]+"  ♥ %d"%state.love[target]+suffix24(target)+"   "+(t27("本机") if chat20.local else t27("外部"))+"  ·  "+(t27("等回复中…") if n.waiting else t27("自由聊天"))
		if n.answer.size()>1:n.tip.text+="  %d / %d"%[n.part+1,n.answer.size()]
		n.more.text=t27("下一页") if n.part+1<n.answer.size() else t27("回剧情")
		if n.waiting:n.more.text=t27("取消")
		n.more.disabled=false
		n.gear.disabled=n.waiting
		n.book.disabled=n.waiting
		n.send.disabled=n.waiting
		n.input.editable=!n.waiting
	else:
		n.current=n.lines[n.index]
		n.caption.text=n.current
		n.more.text=t27("回去") if n.index==n.lines.size()-1 else t27("继续")
		n.status.text="%d / %d"%[n.index+1,n.lines.size()]
	cafe_header32(n)

func begin_free20():
	var n=near_data
	if !n:return
	if !chat20.endpoint:
		open_config20()
		return
	if n.reacting>0:restore_line19()
	n.free=true
	n.card.position.y=345
	n.card.size.y=95
	n.title.hide()
	n.status.hide()
	n.chatbtn.hide()
	for c in n.dishes:c.hide()
	for c in [n.input,n.send,n.gear,n.tip,n.book]:c.show()
	n.more.position.y=362
	n.caption.position=Vector2(76,368)
	n.caption.size=Vector2(547,33)
	n.caption.max_lines_visible=2
	cafe_card32(n)
	n.story_smile=n.smile
	if !n.has("opener"):
		n.opener=opening20(n)
		n.last_spoken=n.opener
		n.last_face="calm"
	n.current=n.last_spoken
	mood20(n.last_face)
	if !chat20.history and n.current==n.opener:chirp(target)
	display_answer20(n.current)
	n.input.grab_focus()

func leave_free20():
	var n=near_data
	if !n:return
	chat20.cancel()
	n.waiting=false
	n.free=false
	emote24("none")
	n.smile=n.get("story_smile",n.smile)
	n.card.position.y=356
	n.card.size.y=79
	n.answer=[]
	n.title.show()
	n.status.show()
	n.chatbtn.show()
	for c in n.dishes:c.show()
	for c in [n.input,n.send,n.gear,n.tip,n.book]:c.hide()
	n.input.clear()
	n.more.position.y=396
	n.caption.max_lines_visible=2
	n.caption.position=Vector2(n.normal_x,390)
	n.caption.size=Vector2(627-n.normal_x,39)
	cafe_card32(n)
	refresh_caption20()

func submit20():
	if near_data:send20(near_data.input.text)
func send20(words):
	var n=near_data
	if !n or !n.free or n.waiting or !chat20.endpoint or is_instance_valid(sheet20):return
	var text=words.strip_edges()
	if text.is_empty():return
	if n.reacting>0:restore_line19()
	n.waiting=true
	emote24("none")
	mood20("calm")
	n.sent=text
	n.answer=[]
	n.part=0
	n.current=t27("你  ·  ")+text.left(37)+("…" if text.length()>37 else "")
	n.input.clear()
	n.input.release_focus()
	refresh_caption20()
	var ctx={"score":state.love[target],"hot":scene_id==2,"order":cafe_name19(),"id":IDS[target],"nickname":names[target],"boundary":PERSONAL19[target][0],"spoken":" / ".join(n.lines.slice(maxi(0,n.index-1),n.index+1))+"。闲聊开场说过："+n.opener}
	ctx.bond=bond24(target)
	ctx.cooldown=cooling24(target)
	ctx.peers=peers24(target)
	ctx.locale=locale27
	ctx.notes29=get_notes29(target)
	ctx.repair31=incident31(IDS[target],now()).get("open",false)
	ctx.actions28=n.actions28.duplicate(true)
	chat20.send(ctx,text,reply20)

# This bookkeeping belongs to the invite. Only cooldown timestamps go into the save.
const CHAT_DELAY28=1800
const CHAT_LIMIT28=3
const CHAT_PAUSE28=300
func remember28(n,area,refused,loss):
	n.actions28.append({"area":area,"refused":refused,"loss":loss,"line":n.caption.text,"turns":0})
	if n.actions28.size()>3:n.actions28.pop_front()
	if refused:
		n.good28=0
		state.pause28[IDS[target]]=now()+CHAT_PAUSE28

func ready28(id,tick):
	if tick<int(state.pause28.get(id,0)):return false
	var dates=state.gains28.get(id,[])
	if !(dates is Array):return false
	var count=0
	for stamp in dates:
		if not (stamp is int or stamp is float):return false
		if tick-int(stamp)<CHAT_DELAY28:return false
		if tick-int(stamp)<86400:count+=1
	return count<CHAT_LIMIT28

# Times and the pre-incident ceiling only. No transcript in the save.
const CHAT_COOLDOWN31=120
const REPAIR_WINDOW31=1800
func incident31(id,tick):
	var item=state.incidents31.get(id,{})
	if !(item is Dictionary):return {}
	for key in ["at","before","open"]:
		if !item.has(key):return {}
	if typeof(item.at) not in [TYPE_FLOAT,TYPE_INT] or typeof(item.before) not in [TYPE_FLOAT,TYPE_INT] or !(item.open is bool):return {}
	var age=tick-int(item.at)
	if age<0 or age>=REPAIR_WINDOW31 or item.before< -100 or item.before>100:return {}
	return item

func resolve31(n):
	var id=IDS[target]
	var tick=now()
	var item=incident31(id,tick)
	var delta=chat20.effect31
	var score=int(state.love[target])
	if delta<0:
		n.good28=0
		if item and tick-int(item.at)<CHAT_COOLDOWN31:return 0
		state.love[target]=maxi(-100,score+delta)
		state.happy[target]=0
		state.pause28[id]=tick+CHAT_PAUSE28
		state.incidents31[id]={"at":tick,"before":score,"open":state.love[target]<score}
	elif delta==1 and item and item.open:
		item.open=false
		if score<int(item.before):state.love[target]=mini(100,score+1)
	else:return 0
	save()
	return int(state.love[target])-score

func progress28(n,skip_reward=false):
	if !chat20.answered28 or chat20.last_boundary:return false
	var recent=false
	for entry in n.actions28:
		if entry.refused:recent=true
		entry.turns+=1
	n.actions28=n.actions28.filter(func(e):return e.turns<3)
	if skip_reward or recent or n.earned28 or chat20.last_bond or cooling24(target):return false
	if chat20.last_mood=="upset" or chat20.last_sticker=="anger":return false
	var key=chat20.normal28(n.sent)
	if key.length()<4 or key in n.seen28 or Chat20.proposal24(n.sent)!="":return false
	n.seen28.append(key)
	if n.seen28.size()>32:n.seen28.pop_front()
	n.good28+=1
	if n.good28<3 or !chat20.connected28 or int(state.love[target])>=100:return false
	var id=IDS[target]
	var tick=now()
	if !ready28(id,tick):return false
	var stamps=state.gains28.get(id,[]).filter(func(t):return tick-int(t)<86400)
	stamps.append(tick)
	state.gains28[id]=stamps
	state.love[target]=mini(100,int(state.love[target])+1)
	n.earned28=true
	save()
	return true

func reply20(words,reason):
	var n=near_data
	if !n or !n.free or !n.waiting:return
	n.waiting=false
	if reason:
		n.input.text=n.sent
		display_answer20(reason)
		n.tip.text=t27("未收到回复  ·  可重试或回剧情")
		cafe_header32(n)
		return
	if chat20.last_bond:
		set_bond24(target,chat20.last_bond)
	n.last_spoken=words
	n.last_face=chat20.last_mood
	var updated29=false
	if chat20.answered28 and !chat20.last_boundary and chat20.edits29:
		var old29=get_notes29(target)
		var next29=Chat20.apply29(old29,chat20.edits29,bond24(target))
		chat20.edits29=[]
		if next29!=old29:
			store_notes29(target,next29)
			updated29=true
	var delta31=resolve31(n)
	var gained28=progress28(n,chat20.effect31!=0 or Chat20.apology31(n.sent))
	n.sent=""
	display_answer20(words)
	if delta31<0:n.tip.text+="   ♥ %d"%delta31
	elif gained28 or delta31>0:n.tip.text+="   ♥ +1"
	if updated29:n.tip.text+="   "+t27("约定已更新")
	cafe_header32(n)
	emote24(chat20.last_sticker)
	mood20(n.last_face)
	chirp(target)
	n.input.grab_focus()

func display_answer20(words):
	var n=near_data
	var font=n.caption.get_theme_font("font")
	n.answer=[]
	n.part=0
	var line20=""
	var limit=515 if n.water.hot else 252
	var page_rows=2 if n.water.hot else 4
	var width=0.
	var rows=[]
	var tokens=RegEx.new()
	tokens.compile("[A-Za-z0-9'’_-]+|.")
	for hit in tokens.search_all(words):
		var token=hit.get_string()
		var w=font.get_string_size(token,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
		if line20 and (width+w>limit or (width>limit*.666 and line20.right(1) in ["。","！","？","，","…"])):
			rows.append(line20.strip_edges())
			width=0.
			line20=""
		if not line20 and token==" ":continue
		if w<=limit:
			line20+=token
			width+=w
		else:
			for ch in token:
				var cw=font.get_string_size(ch,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
				if width+cw>limit:
					rows.append(line20)
					line20=""
					width=0.
				line20+=ch
				width+=cw
	if line20:rows.append(line20)
	for j in range(0,rows.size(),page_rows):
		n.answer.append("\n".join(rows.slice(j,j+page_rows)))
	n.current=n.answer[0] if n.answer else ""
	refresh_caption20()

func advance_near():
	var n=near_data
	if !n:return
	if n.reacting>0:
		restore_line19()
		return
	if n.free:
		if n.waiting:
			chat20.cancel()
			n.waiting=false
			n.input.text=n.sent
			display_answer20(t27("已停止等待。"))
		elif n.part+1<n.answer.size():
			n.part+=1
			n.current=n.answer[n.part]
			refresh_caption20()
		else:leave_free20()
		return
	if n.index+1>=n.lines.size():
		panel.hide()
		return
	n.index+=1
	refresh_caption20()
	n.smile=time if n.index%2==1 or n.index==n.lines.size()-1 else -1.
	n.blink=time+.19
	emote24("spark" if n.index==n.lines.size()-1 and state.love[target]>=45 else "none")
	chirp(target)

# Left cheek, right cheek, temple. Offsets in the original 256px face coordinate system.
const FACE24=[
	[-12, 14, 12, 7, 27, -23],
	[-11, 14, 10, 6, 24, -27],
	[-17, 15, 14, 8, -28, -26],
	[-12, 14, 8, 9, 23, -24],
	[-13, 14, 12, 8, -25, -20],
	[-14, 12, 14, 11, -24, -23],
	[-15, 12, 13, 8, 29, -22],
	[-18, 15, 16, 9, -28, -22],
	[-13, 12, 13, 8, 26, -26],
	[-18, 15, 14, 8, -26, -20],
	[-15, 10, 16, 16, 27, -21],
	[-16, 14, 12, 6, -24, -23],
	[-12, 12, 10, 8, 23, -24],
	[-15, 8, 9, 13, 26, -20],
	[-11, 13, 13, 8, 26, -23],
	[-13, 13, 10, 8, -26, -22],
	[-12, 14, 13, 6, 19, -27],
	[-12, 14, 13, 11, 25, -25],
	[-17, 12, 6, 8, -25, -24],
	[-14, 14, 15, 10, 29, -24],
	[-14, 14, 12, 10, 27, -25],
	[-14, 11, 15, 11, -23, -24]
]
const MARK24=preload("res://komachi06/emotes24.png")
func init_emote24(n):
	n.marks=[]
	n.mark_end=-1.
	for j in 3:
		var icon=TextureRect.new()
		var atlas=AtlasTexture.new()
		atlas.atlas=MARK24
		atlas.filter_clip=true
		icon.texture=atlas
		icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
		icon.hide()
		n.art.add_child(icon)
		n.marks.append(icon)

func emote24(kind,duration=3.8):
	var n=near_data
	var mixed=kind=="fluster"
	var slot=2 if mixed else ["anger","sweat","blush","spark"].find(kind)
	n.mark_end=time+duration if slot>=0 else -1.
	n.mark_start=time
	var points=FACE24[target]
	for j in 3:
		var icon=n.marks[j]
		icon.hide()
		if slot<0 or (j and slot!=2) or (j==2 and !mixed):continue
		if j==2:slot=1
		var ix=2*j if slot==2 else 4
		# Keep the pre-sized marks at 1:1 on the 256 px master, with transparent padding.
		var side=32
		icon.texture.region=Rect2(slot*32,0,32,32)
		icon.size=Vector2.ONE*side
		icon.position=Vector2(n.anchor[2]+points[ix],n.anchor[5]+points[ix+1])-Vector2.ONE*int(side/2)
		icon.modulate.a=0.
		icon.show()

func tick_emote24(n):
	if n.mark_end<0:return
	var remaining=n.mark_end-time
	for icon in n.marks:
		if remaining<=0:icon.hide()
		elif icon.visible:icon.modulate.a=smoothstep(0.,.18,time-n.mark_start)*smoothstep(0.,.48,remaining)
	if remaining<=0:n.mark_end=-1.

func bond24(j):
	var b=state.bonds24.get(IDS[j],"")
	if b=="恋人" and IDS[j] not in Chat20.ROMANCE24:return ""
	return b if b in Chat20.BONDS24 else ""
func suffix24(j):
	var b=bond24(j)
	var result="  ·  "+t27(b) if b else ""
	if cooling24(j):
		var c=state.parted24[IDS[j]]
		var hours=ceili((c.get("until",0)-now())/3600.)
		var diff=int(c.get("goal",0))-int(state.love[j])
		result+=t27("  ·  缓一缓")+(t27(" %d小时")%hours if hours>0 else "")+(t27("  好感还差%d")%diff if diff>0 else "")
	return result
func close24(key):
	return Voices20.BEATS24.has(key) and int(state.pair.get(key,0))>=60
func beat24(a,b):
	var lines=Voices20.BEATS24[pair_key(a,b)].map(t27)
	return lines if a<b else [lines[1],lines[0]]
func peers24(j):
	var best=-1
	var top=0
	for i in IDS.size():
		var k=pair_key(j,i)
		if close24(k) and state.pair[k]>top:
			top=state.pair[k]
			best=i
	if best<0:return ""
	return "小町里，你和"+names[best]+"之间有一点还没说破的好感。仅在相关话题里自然流露偏心，不宣布交往。这与玩家的关系无关。"

const BREAK_HOURS24=24
func cooling24(j):
	var c=state.parted24.get(IDS[j],{})
	return c is Dictionary and (now()<int(c.get("until",0)) or int(state.love[j])<int(c.get("goal",-100)))

func set_bond24(j,label):
	var id=IDS[j]
	var current=bond24(j)
	if current==label:return
	if label=="已解除":
		if current not in ["恋人","挚友","好哥们"]:return
		if current=="恋人":
			var before=int(state.love[j])
			state.love[j]=maxi(-100,before-20)
			state.parted24[id]={"until":now()+BREAK_HOURS24*3600,"goal":maxi(75,int(state.love[j])+10)}
			say(t27("好感 %d  ·  先给彼此一些时间")%(state.love[j]-before))
	else:
		if !Chat20.allowed24({"id":id,"score":state.love[j],"bond":current,"cooldown":cooling24(j)},label):return
		if label=="恋人":state.parted24.erase(id)
	state.bonds24[id]=label
	if label=="已解除" and incident31(id,now()):state.incidents31[id].open=false
	if label=="已解除" and state.notes29.has(id):
		state.notes29[id]=get_notes29(j).filter(func(row):return row.kind not in ["character","player"])
	save()
