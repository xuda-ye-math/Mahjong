extends SceneTree
var hit := false
func click(ui,pt):
 var e = InputEventMouseButton.new()
 e.position = pt
 e.pressed = true
 e.button_index = MOUSE_BUTTON_LEFT
 ui._gui_input(e)
func _initialize():
 test.call_deferred()
func test():
 var ui=load("res://mahjong_tide_test/settlement/Result.tscn").instantiate()
 root.add_child(ui)
 await process_frame
 var count=0
 for skin in FileAccess.get_file_as_string("res://mahjong_tide_test/skins.txt").strip_edges().split("\n"):
  for j in 3:
   ui.sample(j)
   var d=ui.result.duplicate(true)
   d.skin=skin
   assert(ui.set_result(d))
   assert(ui.layers[2].get_width()>=512 and ui.hand.size()==14)
   count+=1
 var data=ui.result.duplicate(true)
 data.yaku=[["门前清自摸和","1 番"],["断幺九","1 番"],["立直","1 番"],["一发","1 番"],["平和","1 番"],["宝牌","2 番"],["里宝牌","1 番"]]
 ui.set_result(data)
 await process_frame
 click(ui,Vector2(141,740))
 assert(ui.expanded)
 await process_frame
 click(ui,Vector2(140,741))
 assert(ui.page==1)
 click(ui,Vector2(140,741))
 assert(not ui.expanded)
 ui.next_requested.connect(func(): hit=true)
 click(ui,Vector2(1240,752))
 assert(hit)
 var motion=InputEventMouseMotion.new()
 motion.position=Vector2(1400,800)
 ui._gui_input(motion)
 ui._process(0.1)
 assert(ui.drift.x>0 and ui.drift.y>0)
 ui.mouse_exited.emit()
 ui._process(1.0)
 assert(ui.drift.length()<0.002)
 print("PASS ",count," skins x tiers, details, signal")
 quit()
