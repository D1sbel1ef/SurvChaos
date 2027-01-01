extends RefCounted

const R = preload("res://rules.gd")
const Human = preload("res://lordaeron.gd")
const Orc = preload("res://horde.gd")
const Lanes = preload("res://lanes.gd")
const STEP = 0.25
const HOMES = [Vector2(0,-4928),Vector2(4928,0),Vector2(0,4928),Vector2(-4928,0)]
const OFFSETS = [Vector2.ZERO,Vector2(-720,0),Vector2(0,720),Vector2(720,0),
	Vector2(-445,-365),Vector2(445,-365),Vector2(-445,395),Vector2(445,395)]
const GRAVES = [1,2,3]
const LANE_TARGET = [3,2,1]
const BASE_DEFENCE_RADIUS = 1150.0
const BASE_SCAN = 1450.0
const MID_RADIUS = 940.0
const MID_SCAN = 1550.0
const FORMATION_OFFSETS = [0.0,-0.65,0.65,-1.0,1.0,-0.32,0.32]
const ORDER = [2,4,0,1,0,1,4,3,0,1,2,4,5,6,0,1,8,7,4,3,9,12,10,11,2,13,14]

class Piece:
	var side:int
	var kind:int
	var slot:int
	var pos:Vector2
	var goal:Vector2
	var route:PackedVector2Array
	var segment := 0
	var formation := 0.0
	var rank := 0
	var provoked_by:Piece
	var dest:int
	var lane:int
	var level := 1
	var hp := 0.0
	var maximum := 0
	var armor := 0
	var power := 0
	var reach := 0
	var rate := 0.0
	var cd := 0.0
	var ability := 0.0
	var ultimate := 0.0
	var life := INF
	var web := 0.0
	var ice := 0.0
	var silence := 0.0
	var stun := 0.0
	var slow := 0.0
	var chill := 0.0
	var repair := 0.0
	var fix_ready := 0.0
	var last_hit := -100.0
	var rot := 0
	var renewal := 0
	var guard := 0
	var vampirism := 0.0
	var exposed := 0
	var exposure_end := 0.0
	var shield := 0.0
	var shield_ready := 0.0
	var perk_ready := 0.0
	var polymorph := 0.0
	var burn_until := 0.0
	var burn_source:WeakRef
	var armor_curse := 0.0
	var replacement := 0
	var frenzy := 0.0
	var infect := 0.0
	var infect_side := -1
	var blind := 0.0
	var mana := 350.0
	var max_mana := 0.0
	var face := Vector2.DOWN
	var radius := 36
	var wave := 15.0
	var count := 0
	var queue := []
	var stock := [2,1,1,1,1,1]
	var replenish := [0,0,0,0,0,0]
	var hero_cd := [0.0,0.0,0.0,0.0]
	var building:bool:
		get: return kind >= 13
	var hero:bool:
		get: return kind >= 9 and kind <= 12
	var flying := false

class Army:
	var index:int
	var bonus:int
	var race := 0 # 0 undead, 1 human, 2 orc
	var human:bool
	var orc:bool
	var gold := 360
	var total := 360
	var mana := 450.0
	var cap := 450
	var kills := 0
	var razed := 0
	var deaths := 0
	var buildings:Array[Piece] = []
	var tech := []
	var heroes := [null,null,null,null]
	var xp := [0,0,0,0]
	var cooldown := [0,0,0,0]
	var hero_home := [-1,-1,-1,-1]
	var spells := [0,0,0,0]
	var ghosts := 0.0
	var alive := true
	var think := 0.0
	var focus:int
	var purchases := 0
	var formed := [0,0,0]
	var aura := -1
	var player := false

	func _init(id:int, pick:int, faction = 0):
		index = id
		bonus = pick
		race = int(faction)
		human = race == 1
		orc = race == 2
		if human: mana = 400.0
		elif orc: mana = 400.0
		tech.resize(R.TECH.size())
		tech.fill(0)
		focus = [1,0,2,1][id]
		think = 2.0 + id

	func data():
		if human: return Human
		if orc: return Orc
		return R

	func pay(amount:int):
		gold += amount
		total += amount

	func pending(i:int) -> bool:
		for b in buildings:
			for job in b.queue:
				if job.id == i: return true
		return false

	func limit(i:int) -> int:
		var d = data()
		var extra := 0
		if human and i == 1: extra = 3 # racial: +3Lv Unit Armor
		if orc and i == 4: extra = 2 # racial: +2Lv Building Armor
		if i>=5 and i<14:
			if human:
				return 3 + (1 if i in Human.BONUS_TECH[bonus] else 0) + extra
			return 3 + (1 if d.limit_bonus(bonus,i) > 0 else 0) + extra
		return tech_data(i)[5] + extra

	func required(i:int,level:int) -> int:
		if human and i==1: return 1+level/4
		return data().required(i,level)

	func tech_data(i:int) -> Array:
		var d = data()
		return d.TECH[i]

	func title(k:int) -> String:
		var d = data()
		if human:
			if bonus in [1,2,3,4,5,6] and k==bonus-1: return Human.BONUS[bonus]
			return Human.NAMES[k]
		return d.title(bonus,k)

	func replacement_for(k:int) -> int:
		if human: return bonus if bonus in [1,2,3,4,5,6] and k==bonus-1 else 0
		return bonus if data().replacement(bonus,k) else 0

	func description(k:int) -> String:
		var d = data()
		var replacement := replacement_for(k)
		if replacement: return d.REPLACEMENT_SKILLS[replacement]
		return d.ROLES[k]

	func bonus_description() -> String:
		var d = data()
		return d.bonus_description(bonus)

	func spell_data(id:int) -> Array:
		var d = data()
		return d.SPELLS[id]

	func damage_dice(k:int) -> int:
		if human and k==12: return 81
		return data().DICE[k]

	func attack_type(u:Piece) -> int:
		if human and u.kind==13: return 3
		if human and u.kind in [14,15]: return 1
		if not human and not orc and u.kind==4 and bonus==4: return 4
		if not human and not orc and u.kind==12: return 4
		if orc and u.kind==4 and bonus==0 and false: pass
		return data().ATTACK[u.kind]

	func defence_type(k:int) -> int:
		var d = data()
		if not human and k==12: return d.DEFENCE[k]
		if human and k==5: return 1
		return d.DEFENCE[k]

var teams:Array[Army] = []
var pieces:Array[Piece] = []
var forts := [-1,-1,-1,-1]
var corpses := []
var effects := []
var events := []
var storms := []
var grid := {}
var ticks := 0
var time := 0.0
var over := false
var winner := -1
var auto_player := false
var graphics := true
var rng := RandomNumberGenerator.new()
var alarm := -100.0
var solo := true

func _init(bonus:int = 0, seed_value:int = 17, faction = false, seats:Array = []):
	rng.seed = seed_value
	solo = seats.is_empty()
	for i in 4:
		# Single player: South is the player, the other three courts are bots.
		# Multiplayer passes a full four-seat roster from the lobby.
		var ai_faction:int = [0,0,1,2][i]
		var race:int = ai_faction
		var pick:int = [0,1,2,1][i]
		var controlled := false
		if solo:
			if i == 0:
				race = int(faction)
				pick = bonus
				controlled = true
		elif seats[i] != null:
			race = int(seats[i].get("race",0))
			pick = int(seats[i].get("bonus",0))
			controlled = true
		var s := Army.new(i,pick,race)
		s.player = controlled
		teams.append(s)
		for k in 8:
			var b := Piece.new()
			b.side = i
			b.kind = 13 if k == 0 else (14 if k <= 3 else 15)
			b.slot = k
			b.radius = [210,165,105][b.kind-13]
			b.lane = k-1 if k in GRAVES else 1
			b.pos = HOMES[i]+OFFSETS[k].rotated(i*PI/2)
			stats(b)
			s.buildings.append(b)
			pieces.append(b)

func stats(u:Piece):
	var s := teams[u.side]
	var t := s.tech
	var k := u.kind
	var prev := u.maximum
	var l := u.level-1
	var d = s.data()
	if not u.building:
		u.replacement = s.replacement_for(k)
	u.maximum = d.HP[k]
	u.armor = d.ARMOR[k]
	u.power = d.DMG[k]
	u.rate = d.RATE[k]
	u.reach = d.REACH[k]
	if u.building:
		u.maximum += 500*t[4]+[5000,750,0][k-13]*l
		u.armor += t[4]*(2 if (s.human or s.orc) else 1)+[4,2,0][k-13]*l
		u.power += t[3]*([20,13,13][k-13] if s.human else (d.UP[k] if k < d.UP.size() else 0))
		if s.human:
			u.armor += 1
			u.rate /= 1.05
		elif s.orc:
			u.power = int(round(u.power * 1.2))
		if not s.human and not s.orc and s.bonus==4:
			u.maximum+=2000
			u.armor+=2
		if k == 13:
			s.cap = (400+200*l) if s.human else (400+200*l if s.orc else 450+225*l)
			if s.orc and s.bonus==8: s.cap = int(s.cap*1.1)
			if not s.human and not s.orc: s.cap = int(round(s.cap*1.125)) # undead +12.5% mana
			u.max_mana = float(s.cap)
			u.mana = minf(s.mana,u.max_mana)
	elif u.hero:
		u.maximum += l*275
		u.armor += l/2
		u.rate /= 1.0+l*0.01
		u.power += l*5
		u.max_mana = (250.0+l*10) + (50.0 if (s.orc and k==12) else 0.0)
		if s.human: u.rate /= 1.05
		elif s.orc: u.power = int(round(u.power*1.12))
		elif s.race==0: u.power = int(round(u.power*0.88)); u.armor -= 2
	elif s.human:
		u.maximum += 20*t[1]
		u.armor += 2*t[1]
		u.power += [4*t[0],4*(t[3]+t[8]),12*t[2],6*t[0],24*t[2],12*(t[0]+t[8]),4*t[0],0,0][k]
		if k in [1,5]: u.rate /= 1.0+0.1*t[8]
		if k in [3,4]:
			u.maximum += 25*t[10]
			u.rate /= 1.0+0.05*t[10]
		if k in [2,4,8]: u.max_mana = 300.0 if k==4 else 350.0
		if s.bonus==7 and k in [0,1,2,3,6]: u.maximum+=25
		if k==s.bonus-1:
			match s.bonus:
				1: u.power+=8; u.maximum+=25; u.rate/=0.8
				2: u.power+=4; u.maximum+=25
				3: u.power+=8; u.max_mana+=50; u.rate/=0.9
				4: u.power+=6; u.armor+=2
				5: u.maximum-=100
				6: u.reach+=200; u.rate/=0.9
		u.rate /= 1.05 # racial: Human +5% attack speed
	elif s.orc:
		u.maximum += 25*t[1] + (25*t[5] if k in [0,1,2,3] else 0)
		u.armor += 2*t[1]
		u.power += [4*t[0],4*t[3],12*t[2],6*t[0],8*t[3],12*t[3],0,0,0][k]
		if k in [2,3]: u.rate /= 1.0+0.05*t[8]
		if k in [2,8]: u.max_mana = 350.0
		if s.bonus==1 and k in [0,1,2,3]: u.maximum+=50
		if s.bonus==2 and k in [0,2,3]: u.rate/=1.07
		match s.bonus:
			4:
				if k==0: u.maximum+=125; u.rate*=1.2
			5:
				if k==2: u.max_mana+=75; u.rate/=1.1
			6:
				if k==3: u.maximum+=150; u.armor+=3
			7:
				if k==5: u.maximum+=800; u.rate/=1.2
			10:
				if k==1: u.maximum+=50; u.power+=4; u.rate/=1.2
			11:
				if k==2: u.maximum+=25; u.max_mana+=100
		if s.bonus==8 and k==2: u.max_mana = int(u.max_mana*1.1)
		u.power = int(round(u.power*1.12)) # racial: Orc +12% damage
	else:
		# undead 1.57f
		if s.bonus==2 and k==1:
			u.maximum+=75; u.rate/=1.2
		elif s.bonus==3 and k==5:
			u.maximum+=1200; u.armor+=3; u.rate/=1.6
		elif s.bonus==4 and k==4:
			u.rate/=1.05; u.reach+=100; u.power+=8
		elif s.bonus==6 and k==3:
			u.maximum+=100; u.armor+=2
		elif s.bonus==7 and k==4:
			u.maximum+=150; u.rate/=1.1; u.max_mana=250
		elif s.bonus==8 and k==2:
			u.maximum+=50; u.max_mana+=75; u.rate/=1.05
		elif s.bonus==11 and k==0:
			u.rate/=1.1; u.maximum=maxi(1,int(u.maximum*0.5))
		u.maximum += 20*t[1]
		u.armor += 2*t[1]
		# Unholy Strength (tech 0): ghoul/crypt +4, abom +6, garg +8, meat wagon +12.
		if k < 6: u.power += d.UP[k]*t[0]
		if k==1: u.reach += 0 # web upgrade handled elsewhere
		if k in [2,8]: u.max_mana = 350.0
		if k==3: u.max_mana = 200.0
		u.power = int(round(u.power*0.88)) # racial: Undead -12% damage
		u.armor -= 2
	u.mana = minf(u.mana,u.max_mana) if u.max_mana>0 else 0.0
	u.hp += u.maximum-prev

func note(msg:String):
	events.push_front([time,msg])
	if events.size()>6: events.pop_back()

func effect(a:Vector2,b:Vector2,side:int,mode:int,scale:float = 1.0):
	if graphics: effects.append([a,b,side,mode,time,scale])

func research(s:Army,b:Piece,id:int,execute:bool = true) -> String:
	if not s.alive or b.hp<=0 or b.side!=s.index or over: return "Здание разрушено"
	if b.queue.size()>=7: return "Очередь заполнена"
	var price:int
	var duration:int
	if id == -1:
		if b.kind == 15 or b.level >= (3 if b.kind == 13 else 4): return "Максимальный уровень"
		for job in b.queue:
			if job.id == -1: return "Уже в очереди"
		price = ([1500,2500] if b.kind == 13 else [1000,1500,2000])[b.level-1]
		duration = 30 if b.kind == 13 else 1
	else:
		if b.kind != (15 if id>=5 and id<14 else 13): return "Выберите нужное здание"
		var level:int = s.tech[id]
		if level>=s.limit(id): return "Максимальный уровень"
		if s.pending(id): return "Уже в очереди"
		var required := s.required(id,level)
		if s.buildings[0].level < required: return "Нужен уровень базы %d" % required
		var data := s.tech_data(id)
		price = data[1]+level*data[2]
		duration = data[3]+level*data[4]
		if s.race == 0: price = int(ceil(price * 0.95)) # Undead: -5% upgrade cost
	if s.gold < price: return "Не хватает %d золота" % (price-s.gold)
	if execute:
		s.gold -= price
		b.queue.append({"id":id,"price":price,"left":float(duration),"duration":duration})
	return ""

func cancel(b:Piece):
	if not b.queue.is_empty():
		teams[b.side].gold += b.queue.pop_back().price

func finish(s:Army,b:Piece):
	var id:int = b.queue.pop_front().id
	if id == -1:
		b.level += 1
		if b.kind == 13:
			s.mana += 200 if (s.human or s.orc) else 225
			if b.level == 2 and s.aura < 0:
				if s.player and not (auto_player and s.index == 0):
					s.aura = -2 # ждёт выбора игрока
				else:
					s.aura = rng.randi_range(0,2)
		stats(b)
		if s.player: note("%s  •  Уровень %d" % [s.title(b.kind),b.level])
	else:
		s.tech[id] += 1
		if id == 15: s.mana = minf(s.cap,s.mana+200)
		for u in pieces:
			if u.side == s.index and u.hp>0: stats(u)
		if s.player: note("%s  •  Уровень %d" % [s.tech_data(id)[0],s.tech[id]])
	effect(b.pos,b.pos,s.index,1,210)

func spawn(side:int,k:int,lane:int,origin:Piece = null,duration:float = INF) -> Piece:
	var u := Piece.new()
	u.side = side
	u.kind = k
	u.lane = lane
	u.life = duration
	var s := teams[side]
	var sequence:int=s.formed[lane]
	s.formed[lane]+=1
	u.formation=FORMATION_OFFSETS[sequence%FORMATION_OFFSETS.size()]
	u.rank=(sequence/FORMATION_OFFSETS.size())%3
	u.replacement = s.replacement_for(k)
	u.flying = k==4 and (s.bonus!=5 if s.human else s.bonus not in [5,7])
	if origin != null and not origin.building:
		u.dest = origin.dest
		u.goal = origin.goal
		u.route = origin.route.duplicate()
		u.segment = origin.segment
		u.pos = origin.pos+Vector2.from_angle(rng.randf()*TAU)*70
	else:
		u.dest = (side+LANE_TARGET[lane])%4
		u.route = Lanes.path(side,lane,u.dest)
		u.goal = u.route[1]
		var barracks := s.buildings[lane+1]
		var inward := barracks.pos.direction_to(HOMES[side])
		u.pos = barracks.pos+inward*(barracks.radius+60+u.rank*22)+inward.orthogonal()*(u.formation*90+rng.randf_range(-20,20))
	if not u.flying and not inside_own_base(u,u.pos):
		u.pos = Lanes.constrain(u.pos,u.route,u.segment)
	if u.hero:
		u.level = mini(20,1+int(sqrt(s.xp[k-9]/3.0)))
		s.heroes[k-9] = u
		u.radius = 78 if k == 12 else 59
		note("%s  •  %s  /  %s" % [R.TEAMS[side],s.title(k),R.LANES[lane]])
	elif k in [3,4,5]: u.radius = 48
	u.cd = rng.randf()*0.55
	stats(u)
	if u.max_mana>0: u.mana=u.max_mana
	pieces.append(u)
	return u

func wave(b:Piece):
	b.count += 1
	var s := teams[b.side]
	var d = s.data()
	for lv in b.level:
		for k in d.WAVE[lv]:
			spawn(b.side,k,b.lane)
			if s.race==0 and s.bonus==11 and k==0:
				spawn(b.side,k,b.lane)
	if s.human and s.tech[13]>0 and b.count%2==0: spawn(b.side,6,b.lane)
	if not s.human and not s.orc and s.tech[12]>0: spawn(b.side,8,b.lane)
	if b.level == 4 and b.count%2 == 1: spawn(b.side,5,b.lane)
	effect(b.pos,b.pos,b.side,6,115)

func price_for(s:Army,k:int) -> int:
	var c:int = s.data().COST[k]
	if s.race == 0 and k < 6: c = int(ceil(c * 0.7)) # Undead: -30% buy cost
	return c

func buy(s:Army,b:Piece,k:int,execute:bool = true) -> String:
	if over or not s.alive or b.hp<=0 or b.side!=s.index or b.kind!=14: return "Нужны свои %s" % s.title(14)
	var need:int = [1,1,1,2,3,4,0,0,0,2,2,2,3][k]
	if b.level<need: return "Нужен уровень военного здания %d" % need
	if k>=9:
		if s.buildings[0].level<need: return "Нужен уровень базы %d" % need
		if s.heroes[k-9]!=null: return "На поле боя"
		if b.hero_cd[k-9]>time: return "Возврат через %d с" % ceili(b.hero_cd[k-9]-time)
	elif b.stock[k]<=0: return "Пополнение через %d с" % ceili(b.replenish[k]-time)
	var cost := price_for(s,k)
	if s.gold<cost: return "Не хватает %d золота" % (cost-s.gold)
	if execute:
		s.gold -= cost
		s.purchases += 1
		if k>=9:
			s.hero_home[k-9] = b.slot
		else:
			b.stock[k] -= 1
			if b.replenish[k]<=time: b.replenish[k] = time+restock_time(s,k)
		var unit := spawn(s.index,k,b.lane)
		if s.race==0 and s.bonus==11 and k==0:
			var unit2 := spawn(s.index,k,b.lane)
			unit2.pos = unit.pos + Vector2(24,-12)
		effect(unit.pos,unit.pos,s.index,6,115)
	return ""

func restock_time(s:Army,k:int) -> float:
	var base := float(s.data().RESTOCK[k])
	if s.human: return base/0.7
	if s.race == 0: return base * 0.7 # Undead: -30% buy cooldown
	return base

func spell_unlocked(s:Army,id:int) -> bool:
	return id==0 or s.buildings[0].level>=2

func spell_ready(s:Army,id:int) -> String:
	if not spell_unlocked(s,id): return "Нужен уровень базы 2"
	if id==3 and s.tech[14]==0: return "Нужно высшее оружие"
	if time<s.spells[id]: return "Перезарядка %d с" % ceili(s.spells[id]-time)
	if s.mana<s.spell_data(id)[1]: return "Мало маны"
	return ""

func mend(b:Piece,execute:bool=true) -> String:
	if b.kind!=14 or b.hp<=0: return "Нужно кладбище"
	if time<b.fix_ready: return "Перезарядка %d с" % ceili(b.fix_ready-time)
	if b.hp>=b.maximum: return "Здание цело"
	if execute:
		b.repair=time+15
		b.fix_ready=time+300
		effect(b.pos,b.pos,b.side,1,150)
	return ""

func cast(s:Army,id:int,pos:Vector2,b:Piece = null,execute:bool = true) -> String:
	if over or not s.alive: return "Матч завершён"
	var err := spell_ready(s,id)
	if err!="": return err
	if id==0:
		if pos.distance_to(HOMES[s.index])>2050: return "Только вблизи своей базы"
		if execute: storms.append([s.index,pos,time,1])
	elif id==1:
		if execute:
			if s.human:
				for enemy in pieces:
					if enemy.side!=s.index and not enemy.building and enemy.pos.distance_squared_to(HOMES[s.index])<1000000:
						hit(s.buildings[0],enemy,700,true)
			elif s.orc:
				s.ghosts=time+18
			else:
				s.ghosts=time+30
			effect(HOMES[s.index],HOMES[s.index],s.index,1,700)
	else:
		if b==null or not b.building or b.hp<=0: return "Выберите здание"
		if (b.side==s.index)==(id==3): return "Неверная сторона"
		if id==2:
			if b.kind!=14: return "Выберите кладбище"
			if execute: wave(b)
		else:
			if b.kind==13 and intact(teams[b.side])==3: return "Сначала разрушьте кладбище"
			if execute: hit(s.buildings[0],b,3500,true)
		if execute: effect(b.pos,b.pos,s.index,1,350)
	if not execute: return ""
	var data := s.spell_data(id)
	s.mana -= data[1]
	var cd:float = float(data[2])
	if s.orc and s.bonus==8 and id in [0,1,2]: cd *= 0.7
	s.spells[id] = time+cd
	return ""

func intact(s:Army) -> int:
	var n := 0
	for i in GRAVES:
		if s.buildings[i].hp>0: n+=1
	return n

func tick():
	if over: return
	ticks += 1
	time = ticks*STEP
	if graphics:
		while effects.size()>0 and effects[0][4]+0.8<time: effects.pop_front()
	while corpses.size()>0 and corpses[0][1]<time: corpses.pop_front()
	for s in teams:
		if not s.alive: continue
		s.mana = minf(s.cap,s.mana+0.2*STEP)
		if s.ghosts>time and ticks%2==0:
			if s.orc:
				# Lightning Storm: 300 damage every 3s for 18s around base.
				if ticks % 12 == 0:
					for enemy in pieces:
						if enemy.side==s.index or enemy.hp<=0 or enemy.building: continue
						if enemy.pos.distance_squared_to(HOMES[s.index]) < 1000000:
							effect(HOMES[s.index],enemy.pos,s.index,3)
							hit(s.buildings[0],enemy,300,true)
			else:
				var targets := []
				for enemy in pieces:
					if enemy.side!=s.index and enemy.hp>0 and not enemy.building and enemy.pos.distance_to(HOMES[s.index])<2000:
						targets.append(enemy)
				for i in mini(5,targets.size()):
					var v:Piece=targets[rng.randi_range(0,targets.size()-1)]
					effect(HOMES[s.index],v.pos,s.index,3)
					hit(s.buildings[0],v,65,true)
		if ticks%40==0:
			s.pay(60+20*int(time/900)+forts.count(s.index)*10)
			if ticks%120==0: s.pay(s.tech[4]*25)
		for b in s.buildings:
			if b.kind==14 and (b.hp>0 or b.wave>0):
				b.wave -= STEP
				if b.wave<=0:
					wave(b)
					var pd = s.data().PERIOD
					b.wave = pd[b.level-1] if b.hp>0 else [100,92,85,82][b.level-1]
				for k in 6:
					if b.replenish[k]>0 and b.replenish[k]<=time:
						b.stock[k]+=1
						b.replenish[k] = time+restock_time(s,k) if b.stock[k]<[4,3,3,2,2,1][k] else 0
			if b.hp<=0: continue
			if not s.human and s.aura==0 and b.pos.distance_squared_to(HOMES[s.index])<=4500*4500:
				b.hp=minf(b.maximum,b.hp+1.0*STEP)
			if not b.queue.is_empty():
				b.queue[0].left -= STEP
				if b.queue[0].left<=0: finish(s,b)
		if (not s.player or (auto_player and s.index==0)) and s.think<=time:
			brain(s)
	for storm in storms:
		if storm[2]>time: continue
		storm[2] += 1
		storm[3] -= 1
		effect(storm[1],storm[1],storm[0],2,170)
		for u in pieces:
			if not u.building and u.side!=storm[0] and u.hp>0 and u.pos.distance_to(storm[1])<=170:
				hit(teams[storm[0]].buildings[0],u,400,true)
	while not storms.is_empty() and storms[0][3]==0: storms.pop_front()
	grid.clear()
	for u in pieces:
		var key := cell(u.pos)
		if not grid.has(key): grid[key]=[]
		grid[key].append(u)
	var n := pieces.size()
	for i in n:
		var u := pieces[i if ticks%2==0 else n-1-i]
		if u.hp>0 and teams[u.side].alive:
			if ticks%4==0 and not u.building: auras(u)
			if u.hp>0: act(u)
	if ticks%4==0: capture()
	for i in range(pieces.size()-1,-1,-1):
		if pieces[i].hp<=0: pieces.remove_at(i)
	if solo:
		if not teams[0].alive or (not teams[1].alive and not teams[2].alive and not teams[3].alive):
			over = true
			if teams[0].alive: winner = 0
	else:
		var living := 0
		var last := -1
		for s in teams:
			if s.alive:
				living += 1
				last = s.index
		if living <= 1:
			over = true
			winner = last if living == 1 else -1

func cell(p:Vector2) -> int:
	return floori(p.x/1250)+floori(p.y/1250)*32

func capture():
	for i in 4:
		var pos:Vector2 = HOMES[i]+HOMES[(i+1)%4]
		var owner := -1
		for u in pieces:
			if u.hp>0 and u.pos.distance_squared_to(pos)<360000:
				if owner>=0 and owner!=u.side:
					owner = -1
					break
				owner = u.side
		if owner>=0 and owner!=forts[i]:
			if teams[owner].player: note("Форт захвачен  •  +10 золота за 10 с")
			elif forts[i]>=0 and teams[forts[i]].player: note("Форт потерян")
			forts[i] = owner

func march(u:Piece):
	if u.hero and u.provoked_by!=null:
		if u.provoked_by.hp<=0 or not teams[u.provoked_by.side].alive:
			u.provoked_by=null
		else:
			while u.segment<u.route.size()-2 and u.pos.distance_to(u.route[u.segment+1])<105:
				u.segment+=1
			u.goal=u.route[u.segment+1] if u.segment<u.route.size()-2 else u.provoked_by.pos
			return
	if not teams[u.dest].alive:
		var closest := INF
		var next := -1
		for s2 in teams:
			if not s2.alive or s2.index==u.side: continue
			var d:=u.pos.distance_squared_to(HOMES[s2.index])
			if d<closest:
				closest=d
				next=s2.index
		if next>=0:
			var route := u.route.slice(u.segment)
			var old_home:Vector2 = HOMES[u.dest]
			if route[route.size()-1]!=old_home: route.append(old_home)
			if u.lane == 1:
				# Mid lane may pass through center.
				route.append(Vector2.ZERO)
				route.append(HOMES[next])
			else:
				# Side lane: stay on outer corridors, never cut through mid.
				var corner:Vector2 = old_home + HOMES[next]
				if corner == Vector2.ZERO:
					# Opposite corner would route through mid; go around map edge via adjacent home.
					var mid_home := -1
					for cand in 4:
						if cand==u.side or cand==u.dest or cand==next: continue
						mid_home=cand
						break
					if mid_home>=0:
						var c1:Vector2 = old_home + HOMES[mid_home]
						route.append(old_home + (c1-old_home).normalized()*Lanes.GATE)
						route.append(c1)
						route.append(HOMES[mid_home] + (c1-HOMES[mid_home]).normalized()*Lanes.GATE)
						route.append(HOMES[mid_home])
						var c2:Vector2 = HOMES[mid_home] + HOMES[next]
						route.append(HOMES[mid_home] + (c2-HOMES[mid_home]).normalized()*Lanes.GATE)
						route.append(c2)
						route.append(HOMES[next] + (c2-HOMES[next]).normalized()*Lanes.GATE)
						route.append(HOMES[next])
					else:
						route.append(HOMES[next])
				else:
					var inbound:Vector2 = old_home + (corner-old_home).normalized()*Lanes.GATE
					var outbound:Vector2 = HOMES[next] + (corner-HOMES[next]).normalized()*Lanes.GATE
					route.append(inbound)
					route.append(corner)
					route.append(outbound)
					route.append(HOMES[next])
			u.route=route
			u.dest=next
			u.segment=0
	while u.segment<u.route.size()-2 and u.pos.distance_to(u.route[u.segment+1])<105:
		u.segment+=1
	u.goal=u.route[u.segment+1]
	if u.segment==u.route.size()-2:
		var target:=teams[u.dest].buildings[3-u.lane]
		if target.hp>0: u.goal=target.pos
		else: u.goal=HOMES[u.dest]
	else:
		var direction:=u.route[u.segment].direction_to(u.goal)
		var spread:=clampf((u.pos.distance_to(u.goal)-110)/430,0.0,1.0)
		u.goal+=direction.orthogonal()*u.formation*245*spread

func inside_own_base(u:Piece,pos:Vector2) -> bool:
	return pos.distance_squared_to(HOMES[u.side])<=BASE_DEFENCE_RADIUS*BASE_DEFENCE_RADIUS

func holds_mid(u:Piece) -> bool:
	return not u.building and u.lane==1 and u.provoked_by==null and u.pos.length_squared()<=MID_RADIUS*MID_RADIUS

func choose_defended_lane(u:Piece):
	# Compare the three exits, with a bias towards the current line so that
	# small collision adjustments cannot repeatedly flip the destination.
	var home:Vector2=HOMES[u.side]
	if u.pos.distance_squared_to(home)<400*400: return
	var best := INF
	var lane := u.lane
	for candidate in 3:
		var dest:int=(u.side+LANE_TARGET[candidate])%4
		var gate:Vector2 = Vector2.ZERO if candidate==1 else home+HOMES[dest]
		gate=home.move_toward(gate,Lanes.GATE)
		var nearest:=Geometry2D.get_closest_point_to_segment(u.pos,home,gate)
		var score:=u.pos.distance_to(nearest)+(0 if candidate==u.lane else 95)
		if score<best:
			best=score
			lane=candidate
	if lane==u.lane: return
	var dest:int=(u.side+LANE_TARGET[lane])%4
	if not teams[dest].alive: return
	u.lane=lane
	u.dest=dest
	u.route=Lanes.path(u.side,lane,dest)
	u.segment=0

func auras(u:Piece):
	var key := cell(u.pos)
	var source:Piece
	u.rot = 0
	u.renewal = 0
	u.guard = 0
	u.vampirism = 0
	for shift in [-33,-32,-31,-1,0,1,31,32,33]:
		for v:Piece in grid.get(key+shift,[]):
			if v.hp<=0: continue
			var d := v.pos.distance_squared_to(u.pos)
			if d>490000: continue
			if v.side==u.side:
				var friendly := teams[v.side]
				if friendly.human and v.kind in [3,6] and friendly.tech[9]>0:
					var level:int = friendly.tech[9]
					if d<=pow(200+100*level,2): u.guard=maxi(u.guard,1+2*level)
				if friendly.human and v.replacement==1 and v!=u and u.kind!=12 and d<=10000:
					u.guard=maxi(u.guard,3)
				if not friendly.human and v.kind==9: u.renewal=maxi(u.renewal,mini(4,v.level))
				if not friendly.human and v.kind==3 and friendly.tech[6]>0 and u.kind in [0,3,5,6]:
					var level:int = friendly.tech[6]
					if d<=pow(250+50*level,2): u.vampirism=0.1+0.2*level
				if friendly.human and v.kind==12 and d<=75625: u.guard=maxi(u.guard,mini(9,3+v.level/2))
				continue
			var enemy := teams[v.side]
			var decay := 0
			if not enemy.human and v.kind==13 and enemy.tech[4]>0:
				var decay_range := 4500.0 + (750.0 if enemy.aura==1 else 0.0)
				if d <= decay_range*decay_range:
					decay=8+2*enemy.tech[4]
			if decay>u.rot:
				u.rot=decay
				source=v
			if not enemy.human and v.kind==11: freeze(u,0.15,2)
	if source!=null: hit(source,u,u.rot,true)

func act(u:Piece):
	if u.life<=time:
		u.hp=0
		return
	var s := teams[u.side]
	var t := s.tech
	var k := u.kind
	if u.burn_source!=null:
		var source:Piece=u.burn_source.get_ref()
		if u.burn_until<=time or source==null:
			u.burn_source=null
		else:
			hit(source,u,15*STEP,true)
			if u.hp<=0: return
	u.cd = maxf(u.cd-STEP,-STEP+0.001)
	if u.max_mana>0 and not u.building:
		var regen := 1.0
		if k==2: regen+=0.25*t[2]
		if s.orc and s.bonus==11 and k==2: regen+=2.0
		if k==11: regen=1.5
		if s.human and k==12: regen=0.9
		if s.orc and s.bonus==8 and k==2: regen*=1.1
		u.mana=minf(u.max_mana,u.mana+regen*STEP)
	if u.hp<u.maximum:
		var regen:float = 1 if u.building else (5 if u.hero else (3 if s.human else (6 if u.pos.distance_squared_to(HOMES[u.side])<2250000 else 0)))
		if u.repair>time: regen += u.level*100.0/15
		u.hp = minf(u.maximum,u.hp+(regen+u.renewal)*STEP)
	if u.stun>time or u.polymorph>time or (u.building and u.cd>0): return
	var defending := not u.building and u.provoked_by==null and inside_own_base(u,u.pos)
	var midfield := holds_mid(u)
	if not u.building: march(u)
	var best := INF
	var foe:Piece
	var spacing := Vector2.ZERO
	var near := []
	var key := cell(u.pos)
	var caster := (k in [2,4,6] or u.hero) if s.human else ((k in [2] or u.hero) if s.orc else (k in [2,3,8] or u.hero))
	var aid := caster and (u.ability<=time or (u.hero and u.ultimate<=time)) and u.silence<=time and (u.max_mana==0 or u.mana>=10)
	var scan := float(u.reach) if u.building else (MID_SCAN if midfield else (BASE_SCAN if defending else 725.0))
	var scan_cells := 2 if defending or midfield else 1
	for row in range(-scan_cells,scan_cells+1):
		for column in range(-scan_cells,scan_cells+1):
			for other:Piece in grid.get(key+row*32+column,[]):
				if other==u or other.hp<=0: continue
				var d2 := u.pos.distance_squared_to(other.pos)
				if aid and d2<490000: near.append(other)
				if d2<40000 and not u.building:
					var r := u.radius+other.radius+(28 if other.side==u.side and not other.building else 0)
					if d2<r*r and d2>0:
						var d := sqrt(d2)
						spacing += (u.pos-other.pos)*((r-d)/d)*0.45
				if other.side==u.side or d2>pow(scan+other.radius,2): continue
				if other.flying and other.web<=time and u.reach<250: continue
				var local_enemy := not other.building and ((defending and inside_own_base(u,other.pos)) or (midfield and other.pos.length_squared()<=MID_RADIUS*MID_RADIUS))
				if not local_enemy and d2>pow((float(u.reach) if u.building else 725.0)+other.radius,2): continue
				if u.provoked_by!=null and other!=u.provoked_by and d2>pow(u.reach+other.radius+60,2): continue
				var score := sqrt(d2)-other.radius
				if other.building and k not in [3,5]: score+=210
				if other.hero and k==10: score-=100
				if score>=best: continue
				if not local_enemy and not u.building and not u.flying:
					var nearest:=Lanes.nearest_point(other.pos,u.route,u.segment)
					var limit:=Lanes.WIDTH+u.reach+other.radius
					if other.pos.distance_squared_to(nearest)>limit*limit: continue
				foe=other
				best=score
	if aid and foe!=null:
		if s.human: human_magic(u,foe,near)
		elif s.orc: orc_magic(u,foe,near)
		else: magic(u,foe,near)
	if foe!=null and u.replacement>0 and u.perk_ready<=time and u.silence<=time:
		replacement_cast(u,foe,s)
	if u.provoked_by!=null and u.provoked_by.hp>0:
		# Taunted heroes can still defend themselves from nearby attackers, but
		# do not pursue them or forget the chosen tower / barracks.
		if u.pos.distance_to(u.provoked_by.pos)<=u.reach+u.provoked_by.radius+80:
			foe=u.provoked_by
		elif foe!=null and u.pos.distance_to(foe.pos)>u.reach+foe.radius+10:
			foe=null
	if u.building and foe==null: return
	var point := u.goal
	if foe!=null and foe.hp>0:
		point=foe.pos
	if foe!=null and foe.hp>0 and u.pos.distance_squared_to(foe.pos)<=pow(u.reach+foe.radius+10,2):
		if u.cd<=0 and foe.hp>0:
			u.face = u.pos.direction_to(point)
			strike(u,foe)
	elif not u.building and u.web<=time:
		u.face = u.pos.direction_to(point)
		var velocity := 240.0*(1.0-u.slow if u.chill>time else 1.0)
		u.pos=u.pos.move_toward(point,velocity*STEP)
	if not u.building:
		var was_inside := defending and inside_own_base(u,u.pos)
		u.pos += spacing.limit_length(30)
		if defending and (was_inside or inside_own_base(u,u.pos)): choose_defended_lane(u)
		if not u.flying and not (defending and inside_own_base(u,u.pos)):
			u.pos=Lanes.constrain(u.pos,u.route,u.segment)

func provoke(building:Piece,hero:Piece,owner_side:int = 0) -> String:
	if over or building==null or hero==null: return "Нельзя применить агр"
	if building.hp<=0 or building.side!=owner_side or not building.building: return "Выберите своё целое здание"
	if hero.hp<=0 or not hero.hero or hero.side==building.side: return "Выберите вражеского героя"
	if not teams[hero.side].alive: return "Герой выбывшей стороны"
	var destination:Vector2 = HOMES[building.side]
	var route := PackedVector2Array([hero.pos])
	# All buildings sit in a cleared base area; there is no need to make a
	# nearby hero retreat to a remote lane waypoint before it attacks.
	if hero.pos.distance_to(destination)>1150:
		for i in range(hero.segment+1,hero.route.size()):
			route.append(hero.route[i])
		# Keep the already occupied corridor, then use the cleared central
		# crossing and the radial road to the selected base.
		if route[route.size()-1].distance_to(destination)>1150:
			if route[route.size()-1].distance_to(Vector2.ZERO)>100:
				route.append(Vector2.ZERO)
			route.append(destination)
	if route[route.size()-1].distance_to(building.pos)>50:
		route.append(building.pos)
	if route.size()==1: route.append(building.pos)
	hero.route=route
	hero.segment=0
	hero.dest=building.side
	hero.provoked_by=building
	hero.goal=route[1]
	note("%s  •  %s направлен к зданию" % [R.TEAMS[hero.side],teams[hero.side].title(hero.kind)])
	effect(hero.pos,building.pos,building.side,1,120)
	return ""

# Единая точка выполнения команд игрока. Хост применяет команду сразу и
# записывает её в кадр; остальные машины применяют тот же кадр перед тиком.
# Поэтому состояние боя на всех машинах остаётся одинаковым.
func apply(cmd:Array) -> String:
	if cmd.size()<2: return "Некорректная команда"
	var action := str(cmd[0])
	var side := int(cmd[1])
	if side<0 or side>=teams.size(): return "Неверная сторона"
	var s := teams[side]
	if action == "abandon":
		s.player = false
		if s.aura == -2: s.aura = rng.randi_range(0,2)
		return ""
	if action == "aura":
		if cmd.size()<3: return "Некорректная команда"
		if s.aura != -2: return "Выбор ауры недоступен"
		var aura := int(cmd[2])
		if aura<0 or aura>=s.data().AURAS.size(): return "Неверная аура"
		s.aura = aura
		return ""
	if cmd.size()<3: return "Некорректная команда"
	var slot := int(cmd[2])
	var b:Piece = null
	if slot>=0 and slot<s.buildings.size(): b = s.buildings[slot]
	match action:
		"tech":
			if cmd.size()<4 or b==null: return "Некорректная команда"
			return research(s,b,int(cmd[3]))
		"buy":
			if cmd.size()<4 or b==null: return "Некорректная команда"
			return buy(s,b,int(cmd[3]))
		"cancel":
			if b==null or b.side!=side or b.hp<=0: return "Здание разрушено"
			if b.queue.is_empty(): return "Нет заказов для отмены"
			cancel(b)
			return ""
		"mend":
			if b==null or b.side!=side: return "Нужно кладбище"
			return mend(b)
		"provoke":
			if cmd.size()<5 or b==null: return "Некорректная команда"
			var hero_side := int(cmd[3])
			var hero_kind := int(cmd[4])
			if hero_side<0 or hero_side>=teams.size() or hero_kind<9 or hero_kind>12: return "Выберите вражеского героя"
			var hero:Piece = teams[hero_side].heroes[hero_kind-9]
			if hero==null: return "Выберите вражеского героя"
			return provoke(b,hero,side)
		"cast":
			if cmd.size()<7: return "Некорректная команда"
			var target_side := int(cmd[5])
			var target_slot := int(cmd[6])
			var target:Piece = null
			if target_side>=0 and target_side<teams.size() and target_slot>=0 and target_slot<teams[target_side].buildings.size():
				target = teams[target_side].buildings[target_slot]
			return cast(s,int(cmd[2]),Vector2(float(cmd[3]),float(cmd[4])),target)
	return "Неизвестная команда"

func freeze(v:Piece,strength:float,duration:float):
	v.slow = maxf(strength,v.slow if v.chill>time else 0.0)
	v.chill = time+duration

func magic(u:Piece,foe:Piece,near:Array):
	var s := teams[u.side]
	var t := s.tech
	var lv := u.level
	if u.kind in [2,3]:
		# Death Knight replacement (bonus 6) uses Death Coil instead of raise dead.
		if u.replacement==6 and u.kind==3:
			if u.ability<=time and u.mana>=50:
				# Heal most injured ally or damage foe.
				var target_ally:Piece = null
				var best_missing := 0.0
				for ally in near:
					if ally.side!=u.side or ally.building or ally.hp<=0: continue
					var missing:float = float(ally.maximum - ally.hp)
					if missing > best_missing:
						best_missing = missing
						target_ally = ally
				if target_ally!=null and best_missing>150:
					target_ally.hp = minf(target_ally.maximum, target_ally.hp + 220)
					effect(u.pos,target_ally.pos,u.side,3)
				elif foe!=null and not foe.building:
					hit(u,foe,220,true)
					effect(u.pos,foe.pos,u.side,1,120)
				else:
					return
				u.mana-=50
				u.ability=time+12
			return
		var level:int = t[2] if u.kind==2 else t[5]
		if level>0 and u.ability<=time and u.mana>=50:
			for j in range(corpses.size()-1,-1,-1):
				var p:Vector2 = corpses[j][0]
				if p.distance_squared_to(u.pos)>396900: continue
				corpses.remove_at(j)
				var summoned := spawn(u.side,mini(8,5+level) if u.kind==2 else 6,u.lane,u,25)
				summoned.pos=p if inside_own_base(summoned,p) else Lanes.constrain(p,summoned.route,summoned.segment)
				u.mana-=50
				u.ability=time+15
				effect(p,p,u.side,1,100)
				break
		# Necromancy extra spells for Necromancer
		if u.kind==2 and t[2]>=3 and u.ability<=time and u.mana>=100 and foe!=null:
			for v in near:
				if v.side!=u.side and not v.building and v.pos.distance_to(foe.pos)<225:
					hit(u,v,90,true)
					freeze(v,0.25,5)
			u.mana-=100
			u.ability=time+45
			effect(foe.pos,foe.pos,u.side,1,225)
			return
		if u.kind==2 and t[2]>=2 and u.ability<=time and u.mana>=15:
			for ally in near:
				if ally.side==u.side and not ally.building and ally.ice<=time:
					ally.ice=time+60
					u.mana-=15
					u.ability=time+15
					effect(u.pos,ally.pos,u.side,3)
					break
		return
	if u.ability<=time:
		u.ability = time+1
		match u.kind:
			8:
				if t[12]>=2 and u.mana>=45:
					for ally in near:
						if ally.side==u.side and not ally.building and ally.ice<=time:
							ally.ice = time+20
							u.mana-=45
							u.ability = maxf(u.ability,time+6)
							break
			9:
				if u.mana>=40:
					var direction := u.pos.direction_to(foe.pos)
					for enemy in near:
						if enemy.side==u.side or enemy.building: continue
						var offset:Vector2=enemy.pos-u.pos
						if offset.dot(direction)>0 and absf(offset.cross(direction))<135:
							hit(u,enemy,mini(375,210+15*lv),true)
					u.mana-=40
					u.ability=time+30
			10:
				if u.mana>=95:
					for enemy in near:
						if enemy.side!=u.side and not enemy.building:
							enemy.silence = time+12+lv
					u.mana-=95
					u.ability = time+36
			11,12:
				var cost := 10 if u.kind==12 else 75
				if u.mana>=cost:
					var lord := u.kind==12
					for enemy in near:
						if enemy.side!=u.side and not enemy.building and enemy.pos.distance_to(foe.pos)<(150 if lord else 320):
							hit(u,enemy,mini(350,185+lv*15),true)
							if lord: enemy.stun = time+1
							else: freeze(enemy,0.2,5)
					u.mana-=cost
					effect(foe.pos,foe.pos,u.side,1,150 if lord else 320)
					u.ability = time+(20 if lord else 30)
	if u.ultimate>time: return
	u.ultimate = time+1
	if u.kind==8 and t[12]>=3 and u.mana>=75:
		for v in near:
			if v.side!=u.side and not v.building and v.pos.distance_to(foe.pos)<270:
				hit(u,v,125 if t[12]==3 else 175,true)
				freeze(v,0.25,5)
		u.ultimate = time+22
		u.mana-=75
		effect(foe.pos,foe.pos,u.side,1,260)
	elif u.hero and lv>=6 and u.mana>=30:
		u.ultimate = time+(25 if u.kind==9 else 60)
		u.mana-=30
		if u.kind==11:
			for v in near:
				if v.side!=u.side and not v.building and v.kind!=12: v.stun = time+14
		elif u.kind==10: u.frenzy = time+mini(8,4+lv/3)
		elif u.kind==12:
			for v in near:
				if v.side!=u.side and not v.building and v.kind!=12 and v.pos.distance_squared_to(foe.pos)<90000:
					v.stun=time+mini(16,8+lv/2)
		else:
			for i in mini(8,4+lv/4):
				spawn(u.side,rng.randi_range(6,8),u.lane,u,25)

func orc_magic(u:Piece,foe:Piece,near:Array):
	var s := teams[u.side]
	var t := s.tech
	var lv := u.level
	# Shaman / Elder Shaman / Warlock (kind 2)
	if u.kind == 2:
		if u.ability<=time and t[2]>=1 and u.mana>=15:
			for ally in near:
				if ally.side==u.side and not ally.building and ally.frenzy<=time:
					ally.frenzy = time+60
					u.mana-=15
					u.ability=time+14
					effect(u.pos,ally.pos,u.side,3)
					return
		if u.ability<=time and t[2]>=2 and u.mana>=25 and foe!=null and not foe.building:
			dispel(foe)
			freeze(foe,0.5,10)
			u.mana-=25
			u.ability=time+15
			effect(u.pos,foe.pos,u.side,3)
			return
		if u.ability<=time and t[2]>=3 and u.mana>=100:
			var count := 0
			var last := foe
			for enemy in near:
				if enemy.side==u.side or enemy.building: continue
				if enemy.pos.distance_squared_to(u.pos) > 810000: continue
				hit(u,enemy,200,true)
				effect(last.pos if last!=null else u.pos,enemy.pos,u.side,3)
				last=enemy
				count+=1
				if count>=8: break
			if count>0:
				u.mana-=100
				u.ability=time+45
			return
		# Elder Shaman bonus: fireball air + healing ward approximation
		if u.replacement==5 and u.ability<=time and u.mana>=35 and foe.flying:
			hit(u,foe,350,true)
			u.mana-=35
			u.ability=time+12
			effect(u.pos,foe.pos,u.side,3)
			return
		# Warlock bonus: summon spirit / concussion
		if u.replacement==11 and u.ability<=time and u.mana>=50:
			spawn(u.side,6,u.lane,u,20)
			u.mana-=50
			u.ability=time+35
			effect(u.pos,u.pos,u.side,1,120)
			return
		return
	# Heroes
	if u.hero and u.ultimate<=time and lv>=6:
		if u.kind==9 and s.bonus==3 and u.mana>=30 and u.hp < u.maximum*0.6:
			u.hp=minf(u.maximum,u.hp+500+150*lv)
			u.mana-=30
			u.ultimate=time+45
			effect(u.pos,u.pos,u.side,3)
			return
		if u.kind==9 and s.bonus!=2 and u.mana>=80:
			for i in mini(4,2+lv/5): spawn(u.side,6,u.lane,u,30)
			u.mana-=80
			u.ultimate=time+90
			effect(u.pos,u.pos,u.side,1,180)
			return
		if u.kind==10 and u.mana>=25:
			u.frenzy=time+8
			u.mana-=25
			u.ultimate=time+60
			return
		if u.kind==11 and u.mana>=100:
			for enemy in near:
				if enemy.side==u.side or enemy.building: continue
				if enemy.pos.distance_squared_to(foe.pos) < 490000:
					hit(u,enemy,30+3*lv,true)
					freeze(enemy,0.2,3)
			effect(foe.pos,foe.pos,u.side,1,700)
			u.mana-=100
			u.ultimate=time+100
			return
		if u.kind==12 and u.mana>=25:
			u.frenzy=time+20
			u.mana-=25
			u.ultimate=time+60
			return
	if u.ability<=time:
		u.ability=time+1
		match u.kind:
			9:
				if u.mana>=50:
					var r := 275.0 + lv*12
					for enemy in near:
						if enemy.side==u.side or enemy.building: continue
						if enemy.pos.distance_squared_to(u.pos)<=r*r:
							hit(u,enemy,175+15*lv,true)
							freeze(enemy,0.15,3)
					effect(u.pos,u.pos,u.side,1,r)
					u.mana-=50
					u.ability=time+30
			10:
				if u.mana>=35 and not foe.building:
					hit(u,foe,200+20*lv,true)
					foe.stun=maxf(foe.stun,time+minf(3.0,1.5+lv*0.1))
					u.mana-=35
					u.ability=time+30
			11:
				if u.mana>=50:
					var count := 0
					var last := foe
					for enemy in near:
						if enemy.side==u.side or enemy.building: continue
						if enemy.pos.distance_squared_to(u.pos) > 490000: continue
						hit(u,enemy,225+15*lv,true)
						effect(last.pos if last!=null else u.pos,enemy.pos,u.side,3)
						last=enemy
						count+=1
						if count>=min(12,6+lv/2): break
					if count>0:
						u.mana-=50
						u.ability=time+30
			12:
				if u.mana>=50:
					for enemy in near:
						if enemy.side==u.side or enemy.building: continue
						if enemy.pos.distance_squared_to(u.pos) < 160000:
							hit(u,enemy,250+15*lv,true)
							enemy.stun=maxf(enemy.stun,time+minf(6.0,3.0+lv*0.4))
					effect(u.pos,u.pos,u.side,1,400)
					u.mana-=50
					u.ability=time+45

func human_magic(u:Piece,foe:Piece,near:Array):
	if u.hero and u.level>=6 and u.ultimate<=time:
		if u.kind==9 and u.hp<u.maximum*0.4 and u.mana>=10:
			u.shield=time+mini(14,8+u.level/3)
			u.ultimate=time+48
			u.mana-=10
		elif u.kind==11 and u.mana>=90:
			var radius:float=mini(600,260+20*u.level)
			for enemy in near:
				if enemy.side!=u.side and not enemy.building and enemy.pos.distance_squared_to(foe.pos)<=radius*radius:
					hit(u,enemy,mini(600,260+20*u.level),true)
					freeze(enemy,0.2,5)
			effect(foe.pos,foe.pos,u.side,1,radius)
			u.ultimate=time+90
			u.mana-=90
	if u.ability>time: return
	u.ability=time+1
	var t := teams[u.side].tech
	if u.kind==6 or (u.kind==9 and u.mana>=25):
		for ally in near:
			if ally.side!=u.side or ally.building or ally.hp>ally.maximum-150: continue
			ally.hp=minf(ally.maximum,ally.hp+(100+100*t[13] if u.kind==6 else 300+15*u.level))
			effect(u.pos,ally.pos,u.side,3)
			u.ability=time+(40 if u.hero else 18)
			if u.hero: u.mana-=25
			return
	if u.kind in [2,4] and t[12]>0 and foe.hero and u.mana>=50:
		u.shield=time+1+t[12]
		u.mana-=50
		u.ability=time+25
	elif u.kind==2 and t[2]>=3 and u.mana>=100:
		for i in 2: spawn(u.side,rng.randi_range(0,3),u.lane,u,30)
		u.mana-=100
		u.ability=time+30
	elif u.kind==2 and t[2]>=2 and u.mana>=75 and not foe.building:
		hit(u,foe,225,true)
		u.mana-=75
		u.ability=time+15
	elif (u.kind==4 and t[7]>0 and u.mana>=75) or (u.hero and u.mana>=50):
		var damage:float = 75*t[7] if u.kind==4 else mini(375,165+15*u.level)
		var radius:float = [250,200,125,600][u.kind-9] if u.hero else 175
		for enemy in near:
			if enemy.side!=u.side and not enemy.building and enemy.pos.distance_squared_to(foe.pos)<=radius*radius:
				hit(u,enemy,damage,true)
				if u.kind==10: freeze(enemy,0.2,4)
		effect(foe.pos,foe.pos,u.side,1,radius)
		u.mana-=50 if u.hero else 75
		u.ability=time+(45 if u.kind==4 else 30)

func nearby(pos:Vector2,radius:float) -> Array[Piece]:
	var result:Array[Piece]=[]
	var key := cell(pos)
	for shift in [-33,-32,-31,-1,0,1,31,32,33]:
		for v:Piece in grid.get(key+shift,[]):
			if v.hp>0 and v.pos.distance_squared_to(pos)<=radius*radius: result.append(v)
	return result

func mechanical(u:Piece) -> bool:
	var human := teams[u.side].human
	return u.building or (u.kind in [5,12] if human else u.kind==4 and u.replacement==7)

func strong(u:Piece) -> bool:
	return (not u.building and not u.hero and u.kind>=3) or u.kind==12

func dispel(u:Piece) -> int:
	var count := 0
	if u.ice>time: count+=1
	if u.shield>time: count+=1
	if u.chill>time: count+=1
	if u.web>time: count+=1
	if u.polymorph>time: count+=1
	u.ice=0
	u.shield=0
	u.chill=0
	u.web=0
	u.polymorph=0
	return count

func replacement_cast(u:Piece,foe:Piece,s:Army):
	var replacement := u.replacement
	if s.human:
		match replacement:
			3:
				var gain := 0
				for v in nearby(foe.pos,150):
					if not v.hero and not mechanical(v):
						gain+=dispel(v)*10*clampi(s.tech[2]+1,1,4)
				if gain>0:
					u.mana=minf(u.max_mana,u.mana+gain)
					u.perk_ready=time+12
				elif not foe.hero and not mechanical(foe) and u.mana>=50:
					foe.polymorph=time+2+s.tech[2]
					u.mana-=50
					u.perk_ready=time+18
					effect(u.pos,foe.pos,u.side,3)
			4:
				if u.pos.distance_squared_to(foe.pos)>62500: return
				for v in nearby(u.pos,250):
					if v.side!=u.side and not v.hero and not strong(v) and not mechanical(v):
						v.stun=maxf(v.stun,time+2)
						hit(u,v,100,true)
				u.perk_ready=time+18
			5:
				if u.mana<50: return
				for v in nearby(foe.pos,150):
					if v.side!=u.side and not v.building: hit(u,v,100,true)
				u.mana-=50
				u.perk_ready=time+12
				effect(foe.pos,foe.pos,u.side,1,150)
	elif s.orc:
		match replacement:
			4:
				# Warrior (Grunt replacement): Inner Vitality self-heal
				if u.hp < u.maximum*0.7:
					u.hp = minf(u.maximum, u.hp + 200)
					u.perk_ready=time+20
					effect(u.pos,u.pos,u.side,3)
			5:
				# Elder Shaman: Healing Ward approximation (AoE heal)
				var healed := false
				for v in nearby(u.pos,250):
					if v.side==u.side and not v.building and v.hp < v.maximum:
						v.hp = minf(v.maximum, v.hp + 40)
						healed = true
				if healed:
					u.perk_ready=time+12
					effect(u.pos,u.pos,u.side,3)
			6:
				# Veteran Raider: Feral Howl (slow organic enemies)
				var hit_any := false
				for v in nearby(u.pos,260):
					if v.side!=u.side and not v.building and not mechanical(v):
						freeze(v,0.15,5)
						hit_any=true
				if hit_any:
					u.perk_ready=time+20
					effect(u.pos,u.pos,u.side,1,260)
			7:
				# Warmachine: Firing Position
				u.frenzy=time+15
				u.perk_ready=time+45
				effect(u.pos,u.pos,u.side,1,120)
			10:
				# Spearthrower: Acid Bomb / Land Mine
				if foe.building or foe.pos.distance_squared_to(u.pos)>90000: return
				foe.exposed = max(foe.exposed,4)
				foe.exposure_end = maxf(foe.exposure_end,time+10)
				for v in nearby(foe.pos,200):
					if v.side!=u.side and not v.building:
						hit(u,v,100,true)
				u.perk_ready=time+20
				effect(foe.pos,foe.pos,u.side,1,200)
	elif s.race == 0:
		match replacement:
			1:
				# Thebis'Ahn: acid spitball / impale-lite handled via hero spells; no auto cast here.
				pass
			2:
				# Nerubian Corruptor: Acid Spitball (400 dmg to air) or Parasite (infect non-hero ground).
				var count := 0
				for v in nearby(foe.pos,300):
					if v.side==u.side or not v.flying: continue
					hit(u,v,400,true)
					count+=1
					if count==3: break
				if count==0:
					if foe.hero or foe.building or mechanical(foe): return
					foe.infect = time+60
					foe.infect_side = u.side
					foe.burn_source = weakref(u)
					foe.burn_until = time+10
				u.perk_ready=time+18
				effect(foe.pos,foe.pos,u.side,1,300)
			7:
				# Sphinx: Devour Magic or chase air.
				var gain := 0
				for v in nearby(foe.pos,175):
					if not v.hero and not mechanical(v): gain+=30*dispel(v)
				if gain>0:
					u.mana=minf(u.max_mana,u.mana+gain)
					u.perk_ready=time+12
				elif foe.flying and not u.flying:
					u.flying=true
					u.perk_ready=time+12
					effect(u.pos,u.pos,u.side,1,120)

func strike(u:Piece,v:Piece):
	var k := u.kind
	var s := teams[u.side]
	var t := s.tech
	if u.blind>time and rng.randf()<0.25:
		effect(u.pos,v.pos,u.side,0)
		return
	u.cd += u.rate/(1.0-u.slow if u.chill>time else 1.0)
	if u.frenzy>time: u.cd/=1.65
	var amount := float(u.power+rng.randi_range(1,s.damage_dice(k)))
	amount *= R.MULTIPLIERS[s.attack_type(u)][teams[v.side].defence_type(v.kind)]
	if k in [14,15] and v.hero: amount *= 2.0
	if s.human:
		if k in [0,3] and rng.randf()<0.1*t[5]: amount*=2
		if u.replacement==1 and strong(v) and rng.randf()<0.4: amount*=2.5
		if k in [1,15] and t[11]>0 and v.kind!=12:
			v.exposed=3*t[11]
			v.exposure_end=time+(6 if v.hero else 12)
		if u.replacement==2 and u.perk_ready<=time and not v.hero and not v.building:
			v.web=time+15
			u.perk_ready=time+30
		if u.replacement==5:
			var count := 0
			for target in nearby(u.pos,u.reach):
				if target==v or target.side==u.side: continue
				hit(u,target,amount,false)
				effect(u.pos,target.pos,u.side,0)
				count+=1
				if count==2: break
		if k==15 and rng.randf()<0.15:
			for a in nearby(v.pos,125):
				if a.side!=u.side and not a.building and a.hp>0:
					hit(u,a,30,true)
	elif s.orc:
		if k in [1,4] and t[7]>0 and not v.building:
			# Slow Poison (research): damage over time approximation
			v.burn_source=weakref(u)
			v.burn_until=time+(10 + t[7]*2)
			freeze(v,0.1+0.02*t[7],2)
		if k in [0,3] and t[6]>0 and rng.randf() < 0.15:
			# Battle Frenzy proc (simplified)
			amount *= 1.0 + 0.12*t[6]
		if k==2 and t[11]>0 and rng.randf() < 0.1*t[11]:
			hit(u,v,10+5*t[11],true)
			if not v.hero: v.stun=maxf(v.stun,time+1.0+0.1*t[11])
		if s.bonus==2 and k in [0,2,3] and rng.randf() < (0.14 if s.buildings[0].level==1 else (0.18 if s.buildings[0].level==2 else 0.22)):
			var count := 0
			for a in nearby(v.pos,220):
				if a.side==u.side or a==v: continue
				hit(u,a,25,true)
				count+=1
				if count>=2: break
		if u.replacement==6 and not v.building and rng.randf()<0.30 and mechanical(v):
			v.stun=maxf(v.stun,time+0.5)
			hit(u,v,50,true)
		if u.replacement==7 and not v.building and rng.randf()<0.2:
			for a in nearby(v.pos,250):
				if a.side==u.side or a.building: continue
				hit(u,a,125,true)
		if u.replacement==11 and not v.building and not v.hero and not mechanical(v) and rng.randf()<0.25:
			v.blind=maxf(v.blind,time+5)
		if u.replacement==4 and k==0 and not v.building and not v.hero and rng.randf()<0.35:
			hit(u,v,40,true)
			v.stun=maxf(v.stun,time+2)
		if t[12]>0 and u.kind==3 and (v.building or mechanical(v)):
			s.gold += 3*t[12]
		if k==15:
			var count := 0
			for a in nearby(v.pos,450):
				if a==v or a.side==u.side or a.hp<=0: continue
				hit(u,a,amount,false)
				effect(u.pos,a.pos,u.side,0)
				count+=1
				if count>=2: break
	else:
		if k==6 and rng.randf()<0.15: amount*=2.5
		if k==1 and t[8]>0 and u.ability<=time and not v.hero and not v.building:
			v.web=time+5*t[8]
			u.ability=time+45
		if k in [2,8,15] and t[11]>0 and not v.building and v.kind!=12:
			freeze(v,minf(0.9,t[11]*0.15),1 if v.hero else 6-t[11])
		match u.replacement:
			4:
				# Frost Wyrm: freezing breath chance + splash.
				if v.building or rng.randf()<0.2: v.stun=maxf(v.stun,time+(2 if v.building else 3))
				for a in nearby(v.pos,250):
					if a==v or a.side==u.side or a.hp<=0: continue
					hit(u,a,amount*0.5,false)
			3:
				# Heap of Flesh: curse armor on hit.
				v.armor_curse=time+12
			7:
				# Sphinx: magic surge (AoE) when mana allows.
				if u.mana>=50:
					u.mana-=50
					for a in nearby(v.pos,200):
						if a.side!=u.side and not a.building:
							hit(u,a,35,true)
			11:
				# Zombie: infectious bite.
				if not v.building and not v.hero and not mechanical(v) and rng.randf()<0.10:
					v.infect=time+40
					v.infect_side=u.side
		if k==11 and not v.building: freeze(v,0.14,6)
		if u.vampirism>0 and not v.building and not v.hero:
			u.hp=minf(u.maximum,u.hp+amount*u.vampirism)
		if k==15 and not v.building and not mechanical(v) and not strong(v):
			var dur := 5.0 if v.hero else 10.0
			freeze(v, 0.05, dur)
	if k==5 and s.human:
		for a in nearby(v.pos,210):
			if a.side==u.side: continue
			if a!=v: hit(u,a,amount*0.55,true)
			if u.replacement==6 and not a.flying and (a==v or (not a.building and a.pos.distance_squared_to(v.pos)<=22500)):
				a.burn_source=weakref(u)
				a.burn_until=time+(20 if a.building else 3)
	effect(u.pos,v.pos,u.side,0 if u.reach>200 else 4)
	hit(u,v,amount,false)

func hit(u:Piece,v:Piece,amount:float,spell:bool,reflected:bool=false):
	if v.hp<=0 or not teams[u.side].alive: return
	var t := teams[v.side].tech
	var army := teams[v.side]
	var k := v.kind
	if v.shield>time: amount*=0.1
	if army.race==0 and k==10 and v.frenzy>time: amount*=2
	if not spell:
		if army.human and v.replacement==2 and not reflected and rng.randf()<0.3:
			if teams[u.side].attack_type(u)==1: hit(v,u,amount,false,true)
			return
		if army.human and k in [0,6] and rng.randf()<0.15*t[6]: return
		if army.human and k==10 and rng.randf()<minf(0.4,0.3+v.level*0.005): return
		if army.race==0 and k in [0,1,4,6,7,8] and rng.randf()<0.05*t[7]: return
		if army.race==0 and k==5 and t[9]>0 and rng.randf()<0.45: amount=minf(amount,maxf(0,75-15*t[9]))
		if army.orc and k in [0,1,2,3] and army.bonus==0: amount*=0.8
		if army.orc and t[9]>0 and k in [2,3,4] and rng.randf()<0.05*t[9]: return
		var armor := v.armor+v.guard+(4 if v.ice>time else 0)-(v.exposed if v.exposure_end>time else 0)-(4 if v.armor_curse>time else 0)
		amount *= 1.0/(1+0.03*armor) if armor>=0 else 2-pow(0.97,-armor)
	elif army.human:
		if k==2 and t[2]>0 and v.shield_ready<=time:
			v.shield_ready=time+30
			return
		if army.bonus==7 and k in [0,1,2,3,6]: amount*=0.8
	elif army.orc:
		if army.bonus==1 and k in [0,1,2,3]: amount*=0.8
	elif army.race==0:
		if k==5: amount*=1.0-0.15*t[9]
		if v.building and army.bonus==4: amount*=0.5
	v.last_hit=time
	if v.building and teams[v.side].player and time-alarm>=12:
		alarm=time
		note("Атака на базу  •  "+(R.LANES[v.lane] if k==14 else R.NAMES[k]))
	v.hp -= amount
	if v.hp<=0: die(u,v)

func die(u:Piece,v:Piece):
	var s := teams[u.side]
	var victim := teams[v.side]
	v.hp = 0
	var reward:int = victim.data().BOUNTY[v.kind]
	if v.building:
		var phase := int(time/300)
		match v.kind:
			13: reward=mini(500*v.level,100*v.level+200*phase)
			14: reward=mini(200+200*v.level,50*v.level+50*phase)
			15: reward=mini(400,100+25*phase)
		victim.pay(reward)
	elif u.lane==1 and not u.building and v.pos.length_squared()>MID_RADIUS*MID_RADIUS:
		reward=int(reward*0.75)
	s.pay(reward)
	if s.player: effect(v.pos,v.pos,u.side,5,reward)
	if v.building:
		v.queue.clear()
		s.razed += 1
		note("%s  •  %s: разрушено" % [R.TEAMS[v.side],victim.title(v.kind)])
		if v.kind==13:
			victim.alive = false
			for a in pieces:
				if a.side==v.side: a.hp=0
			for i in 4:
				if forts[i]==v.side: forts[i]=-1
			note("%s выбывает из битвы" % R.TEAMS[v.side])
		return
	s.kills+=1
	victim.deaths+=1
	if v.hero:
		var hi:int = v.kind-9
		victim.heroes[hi]=null
		var home_slot:int = int(victim.hero_home[hi])
		var cd:float = 480.0 if (victim.orc and victim.bonus==3) else (600.0 if victim.human else 540.0)
		if home_slot >= 0 and home_slot < victim.buildings.size() and victim.buildings[home_slot].kind == 14:
			victim.buildings[home_slot].hero_cd[hi] = time + cd
		else:
			for bld in victim.buildings:
				if bld.kind==14: bld.hero_cd[hi] = time + cd
		victim.hero_home[hi] = -1
		if not s.human: s.mana = minf(s.cap,s.mana+10*s.tech[13])
		note("%s  •  %s: погиб" % [R.TEAMS[v.side],victim.title(v.kind)])
	elif v.kind<6:
		corpses.append([v.pos,time+25])
		if victim.race==0 and v.replacement==3:
			for i in 3: corpses.append([v.pos+Vector2.from_angle(i*TAU/3)*40,time+25])
		if victim.race==0 and v.replacement==11:
			# Neurotoxins: 15 dmg in 175 AoE on death.
			for a in pieces:
				if a.side==v.side or a.building or a.hero or a.hp<=0: continue
				if a.pos.distance_squared_to(v.pos)<=30625:
					hit(v,a,15,true)
		if victim.race==0 and victim.tech[10]>0 and v.kind in [3,5]:
			# Disease Cloud: damage and armor reduction in area
			for a in pieces:
				if a.side==v.side or a.building or a.hero or a.hp<=0: continue
				if a.pos.distance_squared_to(v.pos)<=40000:
					hit(v,a,10+5*victim.tech[10],true)
					a.armor_curse=maxf(a.armor_curse,time+12)
					a.exposed=max(a.exposed,3)
					a.exposure_end=maxf(a.exposure_end,time+12)
		if v.infect_side>=0 and v.infect>time:
			# Infectious Bite / Parasite: infected unit spawns an undead on death.
			var inf_side := v.infect_side
			if inf_side>=0 and inf_side < teams.size() and teams[inf_side].race == 0 and teams[inf_side].bonus == 11:
				spawn(inf_side,0,v.lane,v,60)
			elif inf_side>=0 and inf_side < teams.size():
				spawn(inf_side,6,v.lane,v,60)
			effect(v.pos,v.pos,inf_side,1,90)
		if victim.race==0 and u.kind==10 and rng.randf()<minf(0.2,0.15+u.level*0.005):
			spawn(u.side,8,u.lane,u,25)
	for hero:Piece in s.heroes:
		if hero==null or hero.pos.distance_to(v.pos)>1050: continue
		var index := hero.kind-9
		s.xp[index]+=12 if v.hero else 2
		if hero.level<20 and s.xp[index]>=3*hero.level*hero.level:
			hero.level+=1
			stats(hero)
	if not victim.human and v.kind==5 and victim.tech[10]>0:
		for a in pieces:
			if a.side!=v.side and not a.building and a.hp>0 and a.pos.distance_squared_to(v.pos)<22500:
				a.exposed=3*victim.tech[10]
				a.exposure_end=time+10
				hit(v,a,100*victim.tech[10],true)

# ИИ тратит ту же валюту, пользуется теми же очередями и запасами.
func brain(s:Army):
	s.think = time+rng.randf_range(3,6)
	var home := s.buildings[0]
	var lane:Piece
	var danger:Piece
	var count := 0
	var broken:Piece
	var tower:Piece
	for b in s.buildings:
		if b.hp<=0: continue
		if b.hp<b.maximum-1200 and (broken==null or b.hp/b.maximum<broken.hp/broken.maximum): broken=b
		if b.kind==15 and b.queue.is_empty(): tower=b
	for v in pieces:
		if v.side==s.index or v.building: continue
		if v.pos.distance_to(home.pos)<1420:
			count+=1
			danger=v
	if broken!=null: mend(broken)
	if count>=3: cast(s,0,danger.pos)
	if count>=7: cast(s,1,home.pos)
	var weight := -INF
	for i in GRAVES:
		var b := s.buildings[i]
		if b.hp<=0: continue
		var score := 2.0 if b.lane==s.focus else 0.0
		if danger!=null: score -= b.pos.distance_to(danger.pos)/240
		if score>weight:
			weight=score
			lane=b
	if lane!=null and (count>=3 or lane.level>=3): cast(s,2,lane.pos,lane)
	if s.tech[14]>0:
		var target:Piece
		for enemy in teams:
			if enemy==s or not enemy.alive: continue
			for j in [0,1,2,3]:
				var b := enemy.buildings[j]
				if b.hp<=0 or (j==0 and intact(enemy)==3): continue
				if target==null or (j==0 and target.kind!=13) or (target.kind==b.kind and b.hp<target.hp): target=b
		if target!=null: cast(s,3,target.pos,target)
	if lane!=null and count>=3:
		if buy(s,lane,11)=="" or buy(s,lane,9)=="": return
		if count>=6 and s.gold>150:
			for k in [3,0,1,2]: buy(s,lane,k)
	var since := int(time)
	# Накопление перед переходом на следующий уровень.
	if lane!=null and lane.level==1 and since>95:
		research(s,lane,-1)
		return
	if home.queue.is_empty() and ((home.level==1 and since>210) or (home.level==2 and since>700)):
		research(s,home,-1)
		return
	for i in GRAVES:
		var b := s.buildings[i]
		if b.hp<=0 or b.level==4 or not b.queue.is_empty(): continue
		var due:int = [150,440,900][b.level-1]+(0 if b==lane else 130*i)
		if since>due:
			research(s,b,-1)
			return
	if lane!=null and home.level>=2 and lane.level>=2:
		for k in [12,9,10,11]:
			if k==12 and (home.level<3 or lane.level<3): continue
			if s.heroes[k-9]!=null or lane.hero_cd[k-9]>time: continue
			if since> [330,620,960,1100][k-9]:
				buy(s,lane,k)
				return
	if home.queue.is_empty() and home.level>=2 and since>1000 and s.tech[14]==0:
		research(s,home,14)
		return
	var seen := {}
	for id in ORDER:
		seen[id] = seen.get(id,0)+1
		if s.tech[id]>=mini(seen[id],s.limit(id)) or s.pending(id) or s.required(id,s.tech[id])>home.level: continue
		var lab:Piece = tower if id>=5 and id<14 else home
		if lab!=null and lab.queue.is_empty():
			research(s,lab,id)
			return
	if s.gold>800:
		var i := rng.randi_range(0,13)
		var lab:Piece = tower if i>=5 else home
		if lab!=null and lab.queue.is_empty(): research(s,lab,i)
		if lane!=null and s.gold>2000:
			for k in 6: buy(s,lane,k)
