extends Control
signal next_requested
signal details_requested(data: Dictionary)
@export var parallax := true
@export_range(0.0, 1.0) var amount := 1.0
const ROOT = "res://settlement/"
const FONT = preload("res://settlement/fusion.ttf")
const TIERS = ["normal","big","yakuman"]
const PAPER = Color("fff1d3")
const NEXT = Rect2(1180,710,235,95)
const MORE = Rect2(72,706,200,90)
const STAGE = Vector2(1440,810)
var result := {}
var layers := []
var hand := []
var drift := Vector2.ZERO
var target := Vector2.ZERO
var demo := false
var half := false
var front := []
var under := []
var recording := false
var entry_time := 0.0
signal classic_requested
var index := 1
var expanded := false
var page := 0
var zoom := 1.0
var origin := Vector2.ZERO
var hover := false

func _ready():
 texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
 mouse_exited.connect(func(): target = Vector2.ZERO; hover = false; queue_redraw())


func sample(i: int):
 index = posmod(i,3)
 var j := index
 set_result({
  "tier":TIERS[j],"skin":["sakiko/uniform","sakiko/oblivionis","sakiko/demon"][j],
  "name":"丰川 祥子","method":"荣和","round":"东三局",
  "score":[1300,12000,32000][j],"rank":["1 番  40 符","跳满   7 番","役满"][j],
  "yaku":[[["役牌 白","1 番"]],[["清一色","6 番"],["平和","1 番"]],[["国士无双",""]]][j],
  "tiles":["1p 2p 3p 4p 5p 6p 7s 8s 9s 5z 5z 5z 2s 2s","1p 2p 3p 3p 4p 5p 5p 6p 7p 7p 8p 2p 2p 9p","1m 9m 1p 9p 1s 9s 1z 2z 3z 4z 5z 6z 1m 7z"][j].split(" "),
  "details":["宝牌指示牌　西","南　丰川祥子　+"+str([1300,12000,32000][j]),"东　三角初华　-"+str([1300,12000,32000][j]),"西　若叶睦　±0"]})
 demo = true

func set_result(data: Dictionary):
 var tier = data.get("tier","normal")
 if not tier in TIERS: tier = "normal"
 var skin = data.get("skin","sakiko/uniform")
 var portrait = ROOT+"portraits/"+skin+"/full_win_"+tier+".png"
 half = not ResourceLoader.exists(portrait)
 var picture = data.get("fallback") if half else load(portrait)
 if picture == null: return false
 material = null
 if half and skin=="anon/outfit" and picture.get_width()==256:
  var key := ShaderMaterial.new()
  key.shader = preload("res://settlement/hair_matte.gdshader")
  material = key
 front.clear()
 under.clear()
 for code in data.get("front",[]).slice(0,5):
  front.append(load(ROOT+"tiles/"+str(code)+".webp"))
 var ura = data.get("under",[]) if data.get("riichi",false) else []
 for i in front.size():
  under.append(load(ROOT+"tiles/"+str(ura[i])+".webp") if i<ura.size() else null)
 entry_time = 0.0
 var art = ROOT+"art/"+tier+"_"
 var tiles := []
 for id in data.get("tiles",[]):
  var path = ROOT+"tiles/"+str(id)+".webp"
  if not ResourceLoader.exists(path):
   push_error("Invalid tile: "+str(id))
   return false
  tiles.append(load(path))
 layers = [load(art+"sky.png"),load(art+"moon.png"),picture,load(art+"wave.png")]
 hand = tiles
 result = data.duplicate(true)
 result.tier = tier
 demo = false
 expanded = false
 page = 0
 queue_redraw()
 return true

func _process(dt):
 if entry_time < 1.30 or recording:
  entry_time += dt
  queue_redraw()
 var goal = target*amount if parallax else Vector2.ZERO
 if recording: goal=Vector2(sin(entry_time*1.45),cos(entry_time*1.3))*0.62
 if drift.distance_to(goal)>0.001:
  drift = drift.lerp(goal,1-exp(-10*dt))
  queue_redraw()

func _gui_input(e):
 if recording: return
 if e is InputEventMouseMotion:
  var pt = (e.position-origin)/zoom
  target = (pt/STAGE*2-Vector2.ONE).clamp(-Vector2.ONE,Vector2.ONE)
  var over = NEXT.has_point(pt)
  if over != hover:
   hover = over
   queue_redraw()
 if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
  var pt = (e.position-origin)/zoom
  if expanded:
   page += 1
   if page*7>=lines().size(): expanded = false
   queue_redraw()
  elif Rect2(448,704,278,92).has_point(pt):
   classic_requested.emit()
  elif NEXT.has_point(pt):
   if demo: sample(index+1)
   else: next_requested.emit()
  elif MORE.has_point(pt) and lines().size()>0:
   expanded = true
   page = 0
   queue_redraw()
   details_requested.emit(result)

func _unhandled_key_input(e):
 if not is_visible_in_tree() or not e.pressed or e.echo: return
 if e.keycode == KEY_ESCAPE:
  expanded = false
  queue_redraw()
 elif demo and e.keycode in [KEY_LEFT,KEY_RIGHT]: sample(index+(1 if e.keycode==KEY_RIGHT else -1))

func lines():
 var rows := []
 for y in result.get("yaku",[]): rows.append(str(y[0])+"    "+str(y[1]))
 for line in result.get("details",[]): rows.append(str(line))
 return rows

func label(s,x,y,px,col=PAPER,limit=700):
 s = str(s)
 while px>14 and FONT.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>limit: px -= 2
 draw_string(FONT,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,limit,px,col)

func points(v):
 var s = str(absi(int(v)))
 var j = s.length()-3
 while j>0:
  s = s.insert(j,",")
  j -= 3
 return ("+" if int(v)>=0 else "-")+s

func indicators(gold):
 if front.is_empty(): return
 var back = preload("res://settlement/tiles/back.webp")
 var x = maxi(426, 576 - front.size()*40)
 for r in 2:
  var y = 87 + r*57
  label("表宝" if r==0 else "里宝",x-69,y+35,24,gold if r==0 or result.get("riichi",false) else Color("bdc9ca"),61)
  for i in front.size():
   var face = front[i] if r==0 else under[i]
   var t = smoothstep(0.30+0.27*r+0.057*i,0.53+0.27*r+0.057*i,entry_time) if face!=null else 0.0
   var w = maxf(1,absf(cos(t*PI))*36)
   draw_texture_rect(back if t<0.5 else face,Rect2(x+40*i+(36-w)*0.5,y-3*sin(t*PI),w,51),false,Color.WHITE if face!=null else Color(0.77,0.80,0.85))
 
func _draw():
 if layers.is_empty(): return
 zoom = minf(size.x/1440.0,size.y/810.0)
 if zoom<=0: return
 origin = (size-STAGE*zoom)*0.5
 draw_rect(Rect2(Vector2.ZERO,size),Color("0c1c32"))
 draw_set_transform(origin,0,Vector2.ONE*zoom)
 var gold = [Color("a7e0d3"),Color("f8c780"),Color("ffd69a")][TIERS.find(result.tier)]
 draw_texture_rect(layers[0],Rect2(Vector2.ZERO,STAGE),false)
 draw_texture_rect(layers[1],Rect2(-drift*Vector2(6,3),STAGE),false)
 var w = clampf(result.get("width",610),440,660)
 var u = smoothstep(0,0.48,entry_time)
 var dims = Vector2(w,w*1.5) if not half else Vector2(622,622)
 var pos = Vector2(1088-dims.x/2,20 if not half else 119)
 draw_texture_rect(layers[2],Rect2(pos+drift*Vector2(6,3)+Vector2(50*(1-u),0),dims),false,Color(1,1,1,u))
 draw_texture_rect(layers[3],Rect2(-STAGE*0.02+drift*Vector2(15,6),STAGE*1.04),false)
 draw_rect(Rect2(92,107,54,83),Color("bd4433"))
 var method = str(result.get("method","荣和"))
 label(method.left(1),101,142,36)
 label(method.substr(1,1),101,181,36)
 label(result.get("name",""),171,146,36,PAPER,maxi(174,325-40*front.size()))
 indicators(gold)
 label(result.get("round",""),171,187,24,Color("bbc8cc"),174)
 label(points(roundi(result.get("score",0)*smoothstep(0.04,0.6,entry_time))),84,351,168,PAPER,618)
 label(result.get("rank",""),94,435,48,gold,610)
 draw_rect(Rect2(94,474,607,2),Color("dfc49387"))
 var roles = result.get("yaku",[])
 var many = roles.size()>2
 for j in mini(roles.size(),8):
  var x = 94+316*(j%2)
  var y = 506+35*floori(j/2.0) if many else 546
  if roles.size()>6: y = 500+28*floori(j/2.0)
  label(roles[j][0],x,y,(23 if roles.size()>6 else 26) if many else 48,PAPER,210 if roles.size()>1 else 490)
  label(roles[j][1],x+(222 if roles.size()>1 else 501),y,(21 if roles.size()>6 else 24) if many else 30,gold,80)
 var step = minf(47,642.0/maxi(hand.size(),1))
 for j in hand.size():
  var last = j==hand.size()-1
  var visible_k = smoothstep(0.12+j*0.018,0.31+j*0.018,entry_time)
  if last:
   draw_rect(Rect2(94+j*step+22,590+(step-3)*1.41+5,step-5,3),Color(gold,visible_k))
  draw_texture_rect(hand[j],Rect2(94+j*step+(21 if last else 0),(590 if last else 603)+23*(1-visible_k),step-3,(step-3)*1.41),false,Color(1,1,1,visible_k))
 if recording: return
 if lines().size()>0: label("明细 +" if roles.size()<=8 else "全部役种 +",94,757,24,Color("d0d8de"))
 label("原版结算",507,757,24,Color("d0d8de"))
 label("下一局",1221,768,30,gold if hover else PAPER)
 draw_colored_polygon(PackedVector2Array([Vector2(1337,746),Vector2(1354,756),Vector2(1337,766)]),gold)
 if expanded:
  draw_rect(Rect2(54,76,722,650),Color("0c1c32fb"))
  label("和牌明细",100,154,42,gold)
  var rows = lines()
  for k in range(page*7,mini(page*7+7,rows.size())): label(rows[k],100,225+59*(k%7),30,PAPER,620)
  label("点击翻页" if (page+1)*7<rows.size() else "点击收起",100,680,24,gold)
