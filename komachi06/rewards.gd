extends RefCounted

const FILE="user://komachi06.json"
static func redeem(s):
	var amount=mini(int(s.get("pending",0)),int(s.get("quota",0)))
	s.pending=int(s.get("pending",0))-amount
	s.quota=int(s.get("quota",0))-amount
	s.money=int(s.get("money",0))+amount
	return amount

const TOWN_SECONDS = 300

# Elapsed time provided by the active town scene only. Never mint sale quota here.
static func town_income(s: Dictionary, seconds: int) -> int:
	var total := clampi(int(s.get("town_seconds",0)),0,TOWN_SECONDS-1)+maxi(0,seconds)
	var earned := int(total/TOWN_SECONDS)
	s.town_seconds=total%TOWN_SECONDS
	s.money=int(s.get("money",0))+earned
	return earned

static func base_prize(rank:int,count:int,duel_margin=null) -> int:
	if rank<1 or rank>count:return 0
	if duel_margin!=null:
		if count not in [2,4]:return 0
		if duel_margin==0:return 12
		return 16 if duel_margin>0 else 8
	if count==4:return [24,16,8,4][rank-1]
	if count==3:return [24,12,4][rank-1]
	return 0

static func award(s,match_id,rank,count,duel_margin=null):
	var base := base_prize(rank,count,duel_margin)
	if match_id<=0 or base<=0:return 0
	var paid=s.get("paid",{})
	var key=str(int(match_id))
	if paid.has(key):return 0
	var own=s.get("owns",[])
	var buff=int(s.get("buff",0))
	var n=base+(2 if own.size()>2 and own[2] else 0)+(3 if buff>0 else 0)
	s.buff=maxi(0,buff-1)
	s.money=int(s.get("money",0))+n
	s.quota=int(s.get("quota",0))+int(base/4)
	s.matches=int(s.get("matches",0))+1
	paid[key]=n
	s.paid=paid
	return n+redeem(s)

static func finish(match_id,rank,count,duel_margin=null):
	var s=read_state(FILE)
	if s==null:return 0
	var n=award(s,match_id,rank,count,duel_margin)
	if n>0 and !write_state(FILE,s):return 0
	return n

# Keep both game modes on the original user:// path. Never rotate a broken primary over a good backup.
static func read_one(path):
	if !FileAccess.file_exists(path):return null
	var doc=JSON.new()
	if doc.parse(FileAccess.get_file_as_string(path))!=OK:return null
	var data=doc.data
	if !(data is Dictionary) or !(data.get("money") is float or data.get("money") is int):return null
	for k in ["beds","love","wear","happy","last_gift","team","stock","goods","owns","layout","collection","owned15","extras","records","breaks","sand","duty","water","keys_open","bottles"]:
		if data.has(k) and !(data[k] is Array):return null
	for k in ["pair","paid","floor15","world11","bonds24","parted24"]:
		if data.has(k) and !(data[k] is Dictionary):return null
	var minimum={"beds":3,"team":9,"stock":3,"layout":8,"extras":7,"breaks":9,"duty":6,"water":3}
	for k in minimum:
		if data.has(k) and data[k].size()<minimum[k]:return null
	for bed in data.get("beds",[]):
		if !(bed is Dictionary) or !(bed.get("plots") is Array) or bed.plots.size()<9:return null
	return data

static func read_state(path):
	var data=read_one(path)
	if data!=null:return data
	if FileAccess.file_exists(path+".bak"):return read_one(path+".bak")
	return null if FileAccess.file_exists(path) else {}

static func write_state(path,s):
	var old=read_one(path)
	if old!=null:
		if !store24(path+".bak",old):return false
	elif read_state(path)==null:return false
	elif !FileAccess.file_exists(path+".bak") and !store24(path+".bak",s):return false
	return store24(path,s)

static func store24(path,s):
	var f=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if !f:return false
	f.store_string(JSON.stringify(s))
	f.flush()
	var ok=f.get_error()==OK
	f.close()
	if !ok:return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK
