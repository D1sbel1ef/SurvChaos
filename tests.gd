extends SceneTree

const Battle = preload("res://battle.gd")
const Lanes = preload("res://lanes.gd")

func _init():
	var g := Battle.new()
	g.graphics = false
	var s := g.teams[0]
	var h := s.buildings[0]
	assert(g.research(s,h,2)!="")
	assert(g.research(s,h,0)=="")
	g.cancel(h)
	assert(s.gold==360)
	for i in 60: g.tick()
	assert(s.gold==420 and s.buildings[1].wave==40)
	assert(g.pieces.size()==32+3*4*4)
	assert(g.buy(s,s.buildings[1],0)=="")
	assert(s.gold==395)
	assert(g.research(s,h,0)=="")
	for i in 100: g.tick()
	assert(s.tech[0]==1)
	assert(g.cast(s,0,Vector2.ZERO)!="")
	assert(g.cast(s,0,h.pos)=="")
	assert(g.cast(s,0,h.pos)!="")
	print("Economy, waves, orders, cooldowns OK")
	check_armies()
	check_end()
	check_paths_and_aggro()
	check_mana()
	check_lordaeron()
	check_base_spell()
	check_replacements()
	check_orc()
	check_cross_lane_defence()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		g = Battle.new(0,int(args[0]),"lordaeron" in args)
		g.graphics = false
		g.auto_player = args.size()>1
		var start := Time.get_ticks_msec()
		while not g.over and g.time<4200:
			g.tick()
			if g.ticks%1200==0:
				print(g.time,"  pieces ",g.pieces.size(),"  bases ",g.teams.map(func(t):return [int(t.buildings[0].hp),g.intact(t),t.gold,t.kills]))
		print("End ",g.time," winner ",g.winner," elapsed ",Time.get_ticks_msec()-start)
		if not g.over: quit(1)
		else: quit()
	else: quit()

func check_armies():
	for bonus in 8:
		var g := Battle.new(bonus)
		var s := g.teams[0]
		var grave := s.buildings[2]
		var home := s.buildings[0]
		s.gold=20000
		assert(g.buy(s,grave,9)!="")
		assert(g.research(s,grave,-1)=="")
		assert(g.research(s,home,-1)=="")
		for i in 120: g.tick()
		assert(home.level==2 and grave.level==2 and s.cap==759)
		assert(g.buy(s,grave,9)=="")
		assert(g.buy(s,grave,9)!="")
		assert(g.research(s,s.buildings[4],5)=="")
		assert(g.research(s,s.buildings[5],5)!="")
		grave.hp-=400
		assert(g.mend(grave)=="")
		assert(g.mend(grave)!="")
		assert(g.cast(s,1,home.pos)=="")
		assert(g.cast(s,2,grave.pos,grave)=="")
		assert(g.research(s,grave,-1)=="")
		for i in 4: g.tick()
		assert(g.research(s,grave,-1)=="")
		for i in 4: g.tick()
		var n := g.pieces.size()
		grave.count=0
		g.wave(grave)
		assert(g.pieces.size()-n==13)
		n=g.pieces.size()
		g.wave(grave)
		assert(g.pieces.size()-n==12)
	print("All faction choices, levels, hero, tower queue, artillery and repair OK")

func check_end():
	var g := Battle.new()
	for i in [1,2,3]:
		g.hit(g.teams[0].buildings[0],g.teams[i].buildings[0],20000,true)
	g.tick()
	assert(g.over and g.winner==0)
	g=Battle.new()
	g.hit(g.teams[1].buildings[0],g.teams[0].buildings[0],20000,true)
	g.tick()
	assert(g.over and g.winner==-1)
	print("Victory and defeat OK")

func check_paths_and_aggro():
	var g:=Battle.new()
	g.graphics=false
	var hero=g.spawn(1,9,0)
	var tower=g.teams[0].buildings[6]
	assert(g.provoke(tower,hero)=="")
	assert(hero.provoked_by==tower and hero.dest==0)
	assert(g.provoke(g.teams[1].buildings[0],hero)!="")
	assert(g.provoke(tower,g.spawn(0,9,1))!="")
	for i in 200:
		g.tick()
		if hero.hp<=0: break
		assert(hero.pos.distance_to(Lanes.nearest_point(hero.pos,hero.route))<=Lanes.WIDTH+0.01)
	assert(g.provoke(tower,g.teams[1].buildings[0])!="")
	g=Battle.new()
	g.graphics=false
	tower=g.teams[0].buildings[6]
	hero=g.spawn(1,9,0)
	hero.pos=tower.pos+Vector2(250,0)
	assert(g.provoke(tower,hero)=="")
	var hp:float=tower.hp
	for i in 20: g.tick()
	assert(tower.hp<hp)
	var far:=g.spawn(2,9,0)
	assert(far.dest!=0)
	assert(g.provoke(tower,far)=="")
	assert(far.route[far.route.size()-2]==Battle.HOMES[0])
	for i in 80:
		g.tick()
		if far.hp<=0: break
		assert(far.pos.distance_to(Lanes.nearest_point(far.pos,far.route))<=Lanes.WIDTH+0.01)
	g=Battle.new()
	g.graphics=false
	var barracks=g.teams[0].buildings[2]
	hero=g.spawn(1,9,0)
	hero.pos=barracks.pos+Vector2(200,0)
	assert(g.provoke(barracks,hero)=="")
	assert(hero.provoked_by==barracks)
	hp=barracks.hp
	for i in 20: g.tick()
	assert(barracks.hp<hp)
	print("Aggro + forest-proof ground corridors OK")

func check_mana():
	var g:=Battle.new()
	var s:=g.teams[0]
	var base=s.buildings[0]
	assert(base.max_mana==s.cap and base.mana==450)
	var necro=g.spawn(0,2,1)
	var hero=g.spawn(0,9,0)
	var skull=g.spawn(0,8,2)
	assert(necro.max_mana>0 and necro.mana==necro.max_mana)
	assert(hero.max_mana>0 and hero.mana==hero.max_mana)
	assert(skull.max_mana>0 and skull.mana==skull.max_mana)
	print("Mana pools initialized OK")

func check_lordaeron():
	var g:=Battle.new(2,17,true)
	g.graphics=false
	var s:=g.teams[0]
	assert(s.human and not g.teams[1].human and g.teams[2].human)
	assert(s.buildings[0].max_mana==400 and s.title(13)=="Замок")
	assert(s.limit(11)==4 and s.limit(8)==3)
	assert(g.price_for(s,0)==50 and g.price_for(g.teams[1],0)==25)
	var footman:=g.spawn(0,0,1)
	var archer:=g.spawn(0,1,1)
	var ghoul:=g.spawn(1,0,1)
	assert(footman.maximum==550 and ghoul.maximum==500)
	assert(archer.maximum==550 and archer.power==26)
	s.gold=20000
	var barracks:=s.buildings[2]
	assert(g.research(s,barracks,-1)=="")
	assert(g.research(s,s.buildings[0],-1)=="")
	for i in 120: g.tick()
	assert(s.cap==600 and barracks.level==2)
	assert(g.research(s,s.buildings[4],8)=="")
	assert(g.buy(s,barracks,9)=="")
	assert(s.heroes[0].maximum==6000 and s.heroes[0].max_mana==250)
	print("Lordaeron roster/research and 1.57f Undead base stats OK")

func check_base_spell():
	for human in [false,true]:
		var g:=Battle.new(0,17,human)
		g.graphics=false
		var s:=g.teams[0]
		var base:=s.buildings[0]
		assert(g.teams[1].human!=g.teams[2].human)
		assert(not g.spell_unlocked(s,1))
		assert(g.cast(s,1,base.pos)!="")
		s.gold=2000
		assert(g.research(s,base,-1)=="")
		for i in 119: g.tick()
		assert(not g.spell_unlocked(s,1))
		g.tick()
		assert(g.spell_unlocked(s,1))
		assert(g.cast(s,1,base.pos)=="")
	print("Both second base spells unlock when level II completes")

func check_replacements():
	for human in [false,true]:
		var max_bonus := 9 if not human else 8
		for bonus in range(1,max_bonus):
			var g:=Battle.new(bonus,17,human)
			var s:=g.teams[0]
			for k in 6:
				var u:=g.spawn(0,k,1)
				if u.replacement==0: continue
				assert(s.bonus_description().contains(s.description(k)))
	var human_game:=Battle.new(3,17,true)
	var sorceress:=human_game.spawn(0,2,1)
	var ghoul:=human_game.spawn(1,0,1)
	human_game.replacement_cast(sorceress,ghoul,human_game.teams[0])
	assert(ghoul.polymorph>0 and sorceress.mana<sorceress.max_mana)
	var undead_game:=Battle.new(4)
	var wyrm:=undead_game.spawn(0,4,1)
	var tower:=undead_game.teams[1].buildings[4]
	undead_game.strike(wyrm,tower)
	assert(tower.stun==2)
	var golem_game:=Battle.new(3)
	var golem:=golem_game.spawn(0,5,1)
	golem_game.hit(golem_game.teams[1].buildings[0],golem,20000,true)
	assert(golem_game.corpses.size()==4)
	var z_game:=Battle.new(11)
	var zombie:=z_game.spawn(0,0,1)
	var victim:=z_game.spawn(1,0,1)
	zombie.pos=Vector2.ZERO
	victim.pos=Vector2(50,0)
	z_game.hit(z_game.teams[1].buildings[0],zombie,20000,true)
	assert(victim.hp < victim.maximum)
	var infect_game:=Battle.new(2)
	var corrupter:=infect_game.spawn(0,1,1)
	var air:=infect_game.spawn(1,4,1)
	air.pos=Vector2(100,0)
	corrupter.pos=Vector2.ZERO
	corrupter.perk_ready=0
	infect_game.grid.clear()
	for u in infect_game.pieces:
		var key := infect_game.cell(u.pos)
		if not infect_game.grid.has(key): infect_game.grid[key]=[]
		infect_game.grid[key].append(u)
	infect_game.replacement_cast(corrupter,air,infect_game.teams[0])
	assert(air.hp < air.maximum)
	print("Replacement descriptions, Polymorph, Freezing Breath, Bag of Bones, Zombie and Corruptor OK")

func check_orc():
	var g := Battle.new(0,17,2)
	g.graphics=false
	var s := g.teams[0]
	assert(s.orc and not s.human)
	assert(s.buildings[0].max_mana==400 and s.title(13)=="Крепость")
	s.gold=5000
	var barracks:=s.buildings[2]
	assert(g.research(s,barracks,-1)=="")
	assert(g.research(s,s.buildings[0],-1)=="")
	for i in 120: g.tick()
	assert(s.cap==600 and barracks.level==2)
	assert(g.buy(s,barracks,9)=="")
	assert(s.heroes[0]!=null)
	# shamanism gives bloodlust
	s.gold=5000
	assert(g.research(s,s.buildings[0],2)=="")
	for i in 200: g.tick()
	assert(s.tech[2]>=1)
	var shaman = g.spawn(0,2,1)
	var grunt = g.spawn(0,0,1)
	grunt.pos=shaman.pos+Vector2(50,0)
	g.grid.clear()
	for u in g.pieces:
		var key=g.cell(u.pos)
		if not g.grid.has(key): g.grid[key]=[]
		g.grid[key].append(u)
	var foe=g.spawn(1,0,1)
	foe.pos=shaman.pos+Vector2(120,0)
	shaman.mana=100
	shaman.ability=0
	g.orc_magic(shaman,foe,[grunt,foe])
	assert(grunt.frenzy>g.time or shaman.mana<100)
	print("Orc roster, research, hero and shamanism OK")

func check_cross_lane_defence():
	var g:=Battle.new()
	g.graphics=false
	var s:=g.teams[0]
	var base:=s.buildings[0]
	var flank:=s.buildings[1]
	s.buildings[2].hp=0
	for army in g.teams:
		army.think=INF
		for building in army.buildings:
			building.cd=INF
	var invader:=g.spawn(2,10,1)
	invader.pos=base.pos+Vector2(0,875)
	invader.web=INF
	invader.cd=INF
	var hero:=g.spawn(0,9,0)
	var soldier:=g.spawn(0,0,0)
	assert(hero.pos.distance_to(base.pos)<flank.pos.distance_to(base.pos))
	assert(soldier.pos.distance_to(base.pos)<flank.pos.distance_to(base.pos))
	for i in 48: g.tick()
	assert(invader.last_hit>0)
	assert(hero.lane==1 and hero.dest==2)
	assert(soldier.lane==1 and soldier.dest==2)
	invader.hp=0
	var before:=hero.pos.distance_to(base.pos)
	for i in 20: g.tick()
	assert(hero.pos.distance_to(base.pos)>before+500)
	assert(hero.pos.distance_to(Lanes.nearest_point(hero.pos,hero.route))<=Lanes.WIDTH+0.01)
	print("Flank reinforcements defend a destroyed centre barracks and advance down the centre")
