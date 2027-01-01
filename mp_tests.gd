extends SceneTree

const Battle = preload("res://battle.gd")

func _init():
	test_deterministic_commands()
	test_multiplayer_victory()
	print("Multiplayer commands, auras, AI takeover and victory OK")
	quit()

func both(a, b, cmd:Array):
	var ea:String = a.apply(cmd)
	var eb:String = b.apply(cmd)
	assert(ea == eb, "Command %s returned different results: '%s' / '%s'" % [str(cmd), ea, eb])
	return ea

func ticks_both(a, b, n:int):
	for i in n:
		a.tick()
		b.tick()
		if a.ticks % 25 == 0:
			same_state(a, b, "after tick %d" % a.ticks)

func piece_fields() -> Array:
	return ["side","kind","slot","pos","goal","route","segment","formation","rank","dest","lane","level","hp","maximum","armor","power","reach","rate","cd","ability","ultimate","life","web","ice","silence","stun","slow","chill","repair","fix_ready","last_hit","rot","renewal","guard","vampirism","exposed","exposure_end","shield","shield_ready","perk_ready","polymorph","burn_until","armor_curse","replacement","frenzy","infect","infect_side","blind","mana","max_mana","face","radius","wave","count","queue","stock","replenish","hero_cd","flying"]

func same_state(a, b, label:String):
	assert(a.ticks == b.ticks, label + ": ticks")
	assert(is_equal_approx(a.time, b.time), label + ": time")
	assert(a.over == b.over and a.winner == b.winner, label + ": result")
	assert(a.alarm == b.alarm, label + ": alarm")
	assert(a.rng.state == b.rng.state, label + ": rng state")
	assert(a.forts == b.forts, label + ": forts")
	assert(a.corpses == b.corpses, label + ": corpses")
	assert(a.effects == b.effects, label + ": effects")
	assert(a.events == b.events, label + ": events")
	assert(a.storms == b.storms, label + ": storms")
	for i in 4:
		var x = a.teams[i]
		var y = b.teams[i]
		for key in ["index","bonus","race","human","orc","gold","total","mana","cap","kills","razed","deaths","tech","xp","cooldown","hero_home","spells","ghosts","alive","think","focus","purchases","formed","aura","player"]:
			assert(x.get(key) == y.get(key), "%s: team %d field %s (%s != %s)" % [label, i, key, str(x.get(key)), str(y.get(key))])
		for h in 4:
			assert(a.pieces.find(x.heroes[h]) == b.pieces.find(y.heroes[h]), "%s: team %d hero %d" % [label, i, h])
		for k in x.buildings.size():
			assert(a.pieces.find(x.buildings[k]) == b.pieces.find(y.buildings[k]), "%s: team %d building %d" % [label, i, k])
	assert(a.pieces.size() == b.pieces.size(), "%s: piece count %d != %d" % [label, a.pieces.size(), b.pieces.size()])
	var fields := piece_fields()
	for i in a.pieces.size():
		var p = a.pieces[i]
		var q = b.pieces[i]
		for key in fields:
			assert(p.get(key) == q.get(key), "%s: piece %d (%s) field %s (%s != %s)" % [label, i, help(p), key, str(p.get(key)), str(q.get(key))])
		assert(a.pieces.find(p.provoked_by) == b.pieces.find(q.provoked_by), "%s: piece %d provoked_by" % [label, i])
		var ps = p.burn_source.get_ref() if p.burn_source != null else null
		var qs = q.burn_source.get_ref() if q.burn_source != null else null
		assert(a.pieces.find(ps) == b.pieces.find(qs), "%s: piece %d burn_source" % [label, i])

func help(p) -> String:
	return "side %d kind %d slot %d" % [p.side, p.kind, p.slot]

func test_deterministic_commands():
	var roster := [{"race":1,"bonus":2,"peer":1},{"race":2,"bonus":4,"peer":2},null,null]
	var seed_value := 424242
	var a = Battle.new(0, seed_value, 0, roster)
	var b = Battle.new(0, seed_value, 0, roster)
	assert(a.teams[0].player and a.teams[1].player and not a.teams[2].player and not a.teams[3].player)
	assert(a.teams[0].human and a.teams[1].orc and a.teams[1].bonus == 4)
	assert(b.teams[0].human and b.teams[1].orc)
	same_state(a, b, "start")
	for g in [a, b]:
		g.teams[0].gold = 5000
		g.teams[1].gold = 5000
	# Research, purchases, cancellation, repair and two base spells.
	assert(both(a, b, ["tech",0,0,0]) == "")
	assert(both(a, b, ["tech",1,0,0]) == "")
	assert(both(a, b, ["cancel",0,0]) == "")
	assert(both(a, b, ["tech",0,0,0]) == "")
	assert(both(a, b, ["buy",0,1,0]) == "")
	assert(both(a, b, ["buy",1,1,0]) == "")
	assert(both(a, b, ["mend",0,1]) != "")
	for g in [a, b]: g.teams[0].buildings[1].hp -= 500
	assert(both(a, b, ["mend",0,1]) == "")
	assert(both(a, b, ["cast",0,0,0.0,-4500.0,-1,-1]) == "")
	assert(both(a, b, ["cast",1,0,4500.0,0.0,-1,-1]) == "")
	ticks_both(a, b, 30)
	# Upgrade both player bases, finish the job on the next tick and pick auras.
	for g in [a, b]:
		g.teams[0].buildings[0].queue.clear()
		g.teams[1].buildings[0].queue.clear()
	assert(both(a, b, ["tech",0,0,-1]) == "")
	assert(both(a, b, ["tech",1,0,-1]) == "")
	for g in [a, b]:
		g.teams[0].buildings[0].queue[0].left = 0.1
		g.teams[1].buildings[0].queue[0].left = 0.1
	ticks_both(a, b, 1)
	assert(a.teams[0].aura == -2 and a.teams[1].aura == -2)
	assert(both(a, b, ["aura",0,1]) == "")
	assert(both(a, b, ["aura",1,2]) == "")
	assert(both(a, b, ["cast",0,1,0.0,-4928.0,-1,-1]) == "")
	assert(both(a, b, ["cast",1,1,0.0,4928.0,-1,-1]) == "")
	ticks_both(a, b, 20)
	# Taunt an enemy hero through the same command path.
	for g in [a, b]: g.spawn(1,9,1)
	assert(both(a, b, ["provoke",0,2,1,9]) == "")
	ticks_both(a, b, 40)
	# A disconnected human is handed over to the AI identically on every peer.
	assert(both(a, b, ["abandon",1]) == "")
	assert(not a.teams[1].player)
	ticks_both(a, b, 120)
	same_state(a, b, "end")
	assert(a.ticks == 211)
	assert(not a.over)

func test_multiplayer_victory():
	var roster := [{"race":0,"bonus":0,"peer":1},{"race":1,"bonus":0,"peer":2},null,null]
	var a = Battle.new(0, 77, 0, roster)
	for side in [2,3]:
		a.hit(a.teams[0].buildings[0], a.teams[side].buildings[0], 50000, true)
	a.tick()
	assert(not a.over, "two human armies are still fighting for the win")
	a.hit(a.teams[0].buildings[0], a.teams[1].buildings[0], 50000, true)
	a.tick()
	assert(a.over and a.winner == 0, "the host wins when only the host remains")
	a = Battle.new(0, 77, 0, roster)
	for side in [0,2,3]:
		a.hit(a.teams[1].buildings[0], a.teams[side].buildings[0], 50000, true)
	a.tick()
	assert(a.over and a.winner == 1, "the guest wins when only the guest remains")
