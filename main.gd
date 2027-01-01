extends "res://art.gd"

const B = preload("res://battle.gd")
const R = preload("res://rules.gd")
const Human = preload("res://lordaeron.gd")
const Orc = preload("res://horde.gd")
const Land = preload("res://terrain.gd")
const MID = Vector2(720,354)
const MINI = Rect2(18,677,206,206)
const FIELD = Rect2(0,58,1440,601)
const HOTKEYS = [KEY_Q,KEY_W,KEY_E,KEY_R,KEY_A,KEY_S,KEY_D,KEY_F,KEY_Z,KEY_X,KEY_C,KEY_V]
const SPEEDS = [1,2,4,8]
const NET_PORT = 24567
const NET_MAX_CLIENTS = 3
var game:B
var me:B.Army
var local_side := 0
var net_role := "single" # single, host, client
var net_in_lobby := false
var net_in_match := false
var net_config := {}
var lobby_seats := [null,null,null,null]
var lobby_message := ""
var join_address := ""
var join_status := ""
var join_connecting := false
var join_focus := false
var join_box := Rect2(49,278,451,48)
var net_frames := []
var frame_cmds := []
var net_ip_nodes := []
var selected:B.Piece
var land := Land.new()
var cam := Vector2.ZERO
var zoom := 0.47
var scale_xy := Vector2.ONE
var speed := 0
var remainder := 0.0
var menu := "start"
var bonus := 0
var race := 0 # 0 undead, 1 human, 2 orc
var lordaeron := false
var buttons := []
var actions := []
var cursor := Vector2.ZERO
var targeting := -1
var tip := []
var message := ""
var until := 0.0
var dragging := false
var map_drag := false
var tower := 4
var fog := Image.create_empty(96,96,false,Image.FORMAT_RGBA8)
var veil:ImageTexture
var shown:Array[B.Piece] = []
var previous := {}
var sounds := []
var audio := AudioStreamPlayer.new()
var combat := AudioStreamPlayer.new()
var sound_on := true
var last_sfx := -1.0
var last_alarm := -100.0

func _ready():
	bold.base_font = font
	bold.variation_embolden = 0.55
	add_child(land)
	land.z_index=-1
	add_child(audio)
	add_child(combat)
	combat.volume_db=-18
	audio.volume_db=-14
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	for freq in [620,175,870]:
		var wav := AudioStreamWAV.new()
		wav.format=AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate=22050
		var data := PackedByteArray()
		data.resize(4850)
		for i in 2425:
			var t := i/22050.0
			data.encode_s16(i*2,int(22500*exp(-44*t)*sin(TAU*freq*t*(1.0-t))))
		wav.data=data
		sounds.append(wav)
	var noise := RandomNumberGenerator.new()
	noise.seed=424
	for variant in 3:
		var wav := AudioStreamWAV.new()
		wav.format=AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate=22050
		var data := PackedByteArray()
		data.resize(16536)
		var filtered := 0.0
		for i in 8268:
			var t := i/22050.0
			filtered=lerpf(filtered,noise.randf_range(-1,1),0.19)
			var value := 0.0
			match variant:
				0: value=(filtered+0.38*sin(TAU*135*t))*exp(-26*t)
				1: value=(filtered+0.23*sin(TAU*(335-400*t)*t))*exp(-17*t)
				2: value=(sin(TAU*290*t)+0.4*sin(TAU*582*t))*exp(-6*t)
			data.encode_s16(i*2,clampi(int(value*21600),-32767,32767))
		wav.data=data
		sounds.append(wav)
	reset()

func race_data(r:int = -1):
	if r < 0: r = race
	if r == 1: return Human
	if r == 2: return Orc
	return R

func reset():
	lordaeron = race == 1
	if net_in_match and not net_config.is_empty():
		game=B.new(0,int(net_config.seed),0,net_config.seats)
	else:
		game=B.new(bonus,randi(),race)
		local_side=0
	me=game.teams[local_side]
	selected=me.buildings[0]
	cam=B.HOMES[me.index]+Vector2(0,170)
	zoom=0.47
	targeting=-1
	tower=4
	speed=0
	previous.clear()
	remainder=0.0
	until=0
	last_alarm=-100.0
	last_sfx=-1.0
	update_fog()
	position_map()

func sound(index:int):
	if not sound_on: return
	audio.stream=sounds[index]
	audio.play()

func battlefield_audio():
	if not sound_on: return
	if last_alarm<game.alarm:
		last_alarm=game.alarm
		audio.stream=sounds[5]
		audio.play()
	if anim-last_sfx<0.13: return
	for i in range(game.effects.size()-1,-1,-1):
		var fx:Array=game.effects[i]
		if fx[4]<game.time: break
		if fx[3] not in [0,4] or not FIELD.has_point(screen(fx[1])): continue
		var tile := Vector2i((fx[1]+Vector2(6144,6144))/128).clamp(Vector2i.ZERO,Vector2i(95,95))
		if fog.get_pixelv(tile).a>0.44: continue
		combat.stream=sounds[3 if fx[3]==4 else 4]
		combat.pitch_scale=randf_range(0.84,1.14)
		combat.play()
		last_sfx=anim
		break

func flash(text:String):
	message=text
	until=anim+2.6
	sound(1 if text!="" else 0)

func position_map():
	if menu=="start":
		cam=Vector2(-620,-4870)
		zoom=0.46
	scale_xy=Vector2(zoom,zoom*0.76)
	cam=cam.clamp(Vector2(-5200,-5050),Vector2(5200,5050))
	land.position=MID-cam*scale_xy
	land.scale=scale_xy
	land.show_region(Rect2(world(FIELD.position),FIELD.size/scale_xy))

func screen(p:Vector2) -> Vector2:
	return MID+(p-cam)*scale_xy

func world(p:Vector2) -> Vector2:
	return cam+(p-MID)/scale_xy

func minimap_point(p:Vector2) -> Vector2:
	return MINI.get_center()+p*MINI.size/12288.0

func update_fog():
	shown.clear()
	var reveal:bool = me.tech[14]>0 or game.over
	fog.fill(Color(0.02,0.045,0.075,0 if reveal else 0.77))
	if not reveal:
		var sources := {}
		for u in game.pieces:
			if u.side!=me.index: continue
			var xy := Vector2i((u.pos+Vector2(6144,6144))/128)
			if sources.has(xy): continue
			sources[xy]=true
			for y in range(maxi(0,xy.y-10),mini(96,xy.y+11)):
				for x in range(maxi(0,xy.x-10),mini(96,xy.x+11)):
					var d := (x-xy.x)*(x-xy.x)+(y-xy.y)*(y-xy.y)
					if d>=100: continue
					var alpha := maxf(0,(d-64)*0.021)
					if alpha<fog.get_pixel(x,y).a: fog.set_pixel(x,y,Color(0.02,0.045,0.075,alpha))
	if veil==null: veil=ImageTexture.create_from_image(fog)
	else: veil.update(fog)
	for u in game.pieces:
		var xy := Vector2i((u.pos+Vector2(6144,6144))/128).clamp(Vector2i.ZERO,Vector2i(95,95))
		if reveal or u.side==me.index or fog.get_pixelv(xy).a<0.44: shown.append(u)
	shown.sort_custom(func(a,b):return a.pos.y<b.pos.y)
	if selected!=null and (selected.hp<=0 or (selected.side!=me.index and not shown.has(selected))):
		selected=me.buildings[0]

func _process(dt):
	anim+=dt
	cursor=get_local_mouse_position()
	if net_in_match:
		if net_role=="client":
			process_client_frames()
			if not game.over:
				remainder=minf(B.STEP,remainder+minf(dt,0.15)*SPEEDS[speed])
			update_aura_menu()
		elif net_role=="host":
			process_host(dt)
	elif not net_in_lobby:
		process_solo(dt)
	position_map()
	queue_redraw()

func process_solo(dt):
	if menu=="":
		var direction := Vector2(Input.get_axis("ui_left","ui_right"),Input.get_axis("ui_up","ui_down"))
		cam+=direction*dt*720/scale_xy
		remainder+=minf(dt,0.15)*SPEEDS[speed]
		if remainder>=B.STEP:
			while remainder>=B.STEP and not game.over:
				simulate_tick()
				remainder-=B.STEP
			update_fog()
			battlefield_audio()
	update_aura_menu()

func process_host(dt):
	if game.over:
		update_aura_menu()
		return
	if menu=="":
		var direction := Vector2(Input.get_axis("ui_left","ui_right"),Input.get_axis("ui_up","ui_down"))
		cam+=direction*dt*720/scale_xy
	remainder+=minf(dt,0.15)*SPEEDS[speed]
	if remainder>=B.STEP:
		while remainder>=B.STEP and not game.over:
			simulate_tick()
			remainder-=B.STEP
		update_fog()
		battlefield_audio()
	update_aura_menu()

# Тик хоста: сначала отправляем клиентам команды, накопленные с прошлого тика,
# затем все машины делают один и тот же тик с одинаковым RNG.
func simulate_tick():
	previous.clear()
	for u in game.pieces: previous[u]=u.pos
	if net_in_match and net_role=="host" and multiplayer.get_peers().size()>0:
		_net_frame.rpc({"tick": game.ticks+1, "cmds": frame_cmds.duplicate(true), "speed": speed})
	frame_cmds.clear()
	game.tick()

func update_aura_menu():
	if game==null or me==null: return
	if game.over:
		if menu!="end":
			menu="end"
			targeting=-1
			sound(2 if game.winner==local_side else 1)
		return
	if menu=="aura" and me.aura!=-2:
		menu=""
		if me.aura>=0:
			var auras:Array=race_data(me.race).AURAS
			if me.aura<auras.size(): flash("Аура выбрана: "+str(auras[me.aura].name))
	elif me.aura==-2 and menu=="":
		menu="aura"
		sound(2)

func process_client_frames():
	if game==null or me==null: return
	var got := false
	while not net_frames.is_empty():
		if game.over:
			net_frames.clear()
			break
		var frame = net_frames.pop_front()
		if int(frame.get("tick",-1))!=game.ticks+1:
			net_desync("ожидался тик %d, получен %d" % [game.ticks+1,int(frame.get("tick",-1))])
			return
		for cmd in frame.get("cmds",[]):
			var err:String=game.apply(cmd)
			if err!="":
				net_desync("команда %s отклонена: %s" % [str(cmd[0]),err])
				return
		speed=int(frame.get("speed",speed))
		previous.clear()
		for u in game.pieces: previous[u]=u.pos
		game.tick()
		remainder=0.0
		got=true
	if got:
		update_fog()
		battlefield_audio()

func net_desync(reason:String):
	push_error("Multiplayer desync: "+reason)
	leave_net_to_start("Расхождение состояния боя. Подключитесь заново.")

func choose(slot:int):
	var b := me.buildings[slot]
	if b.hp<=0:
		flash("Здание разрушено")
		return
	selected=b
	if slot>=4: tower=slot
	cam=B.HOMES[me.index]+Vector2(0,170)
	zoom=maxf(zoom,0.4)
	targeting=-1
	sound(0)

func execute(cmd:String,id:int):
	match cmd:
		"start":
			if net_role!="single": return
			menu=""
			reset()
			sound(2)
		"pick":
			bonus=id
			sound(0)
		"faction":
			if net_role!="single": return
			race=id
			lordaeron = race==1
			bonus=0
			sound(0)
		"mp_host": host_lobby()
		"mp_join": open_join_menu()
		"mp_connect": connect_to_host()
		"mp_back","mp_leave": leave_net_to_start("")
		"mp_race": lobby_choose("race",id)
		"mp_bonus": lobby_choose("bonus",id)
		"mp_rechoose": lobby_choose("rechoose",0)
		"restart":
			if net_role!="single": return
			menu="start"
			reset()
		"rematch": request_rematch()
		"leave":
			if net_role!="single": leave_net_to_start("")
			else: get_tree().quit()
		"resume": menu=""
		"sound":
			sound_on=not sound_on
			sound(0)
		"aura_pick":
			var aura_err := team_command(["aura",me.index,id])
			if aura_err!="": flash(aura_err)
		"pause","score","help","bonus": menu=cmd
		"speed":
			if net_in_match and net_role=="client": _net_request.rpc_id(1,["speed"])
			else: speed=(speed+1)%4
		"select": choose(id)
		"tech":
			if selected==null: return
			var err := game.research(me,selected,id,false)
			if err!="": flash(err)
			else:
				err=team_command(["tech",me.index,selected.slot,id])
				if err!="": flash(err)
		"buy":
			if selected==null: return
			var err := game.buy(me,selected,id,false)
			if err!="": flash(err)
			else:
				err=team_command(["buy",me.index,selected.slot,id])
				if err!="": flash(err)
		"cancel":
			if selected!=null and selected.side==me.index and not selected.queue.is_empty():
				var err := team_command(["cancel",me.index,selected.slot])
				if err!="": flash(err)
		"mend":
			if selected==null: return
			var err := game.mend(selected,false)
			if err!="": flash(err)
			else:
				err=team_command(["mend",me.index,selected.slot])
				if err!="": flash(err)
		"spell":
			var err := game.spell_ready(me,id)
			if err!="": flash(err)
			elif id==1:
				var caster:B.Piece = me.buildings[0]
				var cast_err := team_command(["cast",me.index,1,caster.pos.x,caster.pos.y,-1,-1])
				if cast_err!="": flash(cast_err)
			else:
				targeting=id
				sound(2)
				until=0
		"hero":
			var hero:B.Piece = me.heroes[id]
			if hero!=null:
				cam=hero.pos
				selected=hero
				targeting=-1
		"mid": cam=Vector2.ZERO
	buttons.clear()
	actions.clear()
	if menu not in ["mp_lobby","mp_join"]:
		update_aura_menu()
	queue_redraw()

# Клиент только отправляет команду хосту. Хост применяет её у себя и кладёт
# в следующий кадр, который все машины выполняют перед одним и тем же тиком.
func team_command(cmd:Array) -> String:
	if net_in_match and net_role=="client":
		_net_request.rpc_id(1,cmd)
		return ""
	return commit_command(cmd)

func commit_command(cmd:Array) -> String:
	var err:String=game.apply(cmd)
	if err=="" and net_in_match and net_role=="host":
		frame_cmds.append(cmd.duplicate(true))
	return err

func pick_at(p:Vector2) -> B.Piece:
	var found:B.Piece
	var best := INF
	for u in shown:
		if targeting>=1 and not u.building: continue
		var center := screen(u.pos)
		var radius := maxf(13,u.radius*zoom)
		center.y -= radius*0.39
		var d := center.distance_to(p)/radius
		if d<1.12 and d<best:
			best=d
			found=u
	return found

func _input(e):
	if e is InputEventKey and e.pressed and not e.echo:
		var key:int = e.physical_keycode
		if key==0: key=e.keycode
		if key==KEY_F11:
			var win := get_window()
			win.mode=Window.MODE_WINDOWED if win.mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			return
		if menu=="mp_join":
			join_key(e,key)
			return
		if menu=="mp_lobby":
			if key==KEY_ESCAPE: execute("mp_leave",0)
			return
		if menu=="start":
			if key==KEY_ENTER: execute("start",0)
			if key>=KEY_1 and key<=KEY_8: execute("pick",key-KEY_1)
			return
		if menu=="end":
			if key==KEY_ENTER: execute("rematch" if net_in_match else "restart",0)
			return
		if key==KEY_ESCAPE or key==KEY_SPACE:
			if targeting>=0: targeting=-1
			elif menu=="aura":
				pass
			else: menu="pause" if menu=="" else ""
			return
		if key==KEY_TAB:
			menu="" if menu=="score" else "score"
			return
		if menu!="": return
		if key==KEY_F1: menu="help"
		elif key==KEY_B: menu="bonus"
		elif key==KEY_H or key==KEY_1: choose(0)
		elif key>=KEY_2 and key<=KEY_4: choose(key-KEY_1)
		elif key==KEY_5:
			for i in 4:
				tower=4+(tower-3)%4
				if me.buildings[tower].hp>0:
					choose(tower)
					break
		elif key==KEY_M: cam=Vector2.ZERO
		elif key==KEY_T: execute("speed",0)
		elif key==KEY_BACKSPACE: execute("cancel",0)
		elif key in HOTKEYS and targeting<0:
			var index := HOTKEYS.find(key)
			if index<actions.size(): execute(actions[index][0],actions[index][1])
	elif e is InputEventMouseMotion:
		if menu!="": return
		if dragging: cam-=e.relative/scale_xy
		if map_drag: cam=(e.position-MINI.get_center())*12288/MINI.size
	elif e is InputEventMouseButton:
		cursor=e.position
		if menu=="mp_join":
			join_mouse(e)
			return
		if not e.pressed:
			if e.button_index==MOUSE_BUTTON_LEFT: map_drag=false
			if e.button_index in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]: dragging=false
			return
		if e.button_index==MOUSE_BUTTON_LEFT:
			for button in buttons:
				if button[0].has_point(cursor):
					execute(button[1],button[2])
					return
		if menu!="": return
		if e.button_index in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
			if targeting>=0: targeting=-1
			else: dragging=true
		elif e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and FIELD.has_point(cursor):
			var before := world(cursor)
			zoom=clampf(zoom*(1.15 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.15),0.085,0.87)
			position_map()
			cam+=before-world(cursor)
		elif e.button_index==MOUSE_BUTTON_LEFT:
			if MINI.has_point(cursor):
				map_drag=true
				cam=(cursor-MINI.get_center())*12288/MINI.size
			elif FIELD.has_point(cursor):
				var u := pick_at(cursor)
				if targeting>=0:
					var target:B.Piece = u if targeting>0 else null
					var target_side := -1
					var target_slot := -1
					if target!=null:
						target_side=target.side
						target_slot=target.slot
					var pos := world(cursor)
					var err := game.cast(me,targeting,pos,target,false)
					if err!="": flash(err)
					else:
						var cast_cmd := ["cast",me.index,targeting,pos.x,pos.y,target_side,target_slot]
						if net_in_match and net_role=="client":
							team_command(cast_cmd)
							targeting=-1
						else:
							err=team_command(cast_cmd)
							if err!="": flash(err)
							else: targeting=-1
				elif u!=null:
					if selected!=null and selected.building and selected.side==me.index and u.hero and u.side!=me.index and not e.shift_pressed:
						var perr := team_command(["provoke",me.index,selected.slot,u.side,u.kind])
						if perr!="": flash(perr)
					else:
						selected=u
						if u.side==me.index and u.kind==15: tower=u.slot
						actions.clear()
						sound(0)

func clean_address(text:String) -> String:
	var out := ""
	for ch in text.strip_edges():
		if ch in "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.-:_":
			out+=ch
	return out.left(64)

func join_key(e:InputEventKey,key:int):
	if key==KEY_ESCAPE:
		execute("mp_back",0)
		return
	if e.ctrl_pressed and key==KEY_V:
		if not join_connecting: join_address=clean_address(DisplayServer.clipboard_get())
		join_focus=true
		return
	if join_connecting: return
	if key==KEY_ENTER or key==KEY_KP_ENTER:
		execute("mp_connect",0)
		return
	if key==KEY_BACKSPACE:
		if join_address.length()>0: join_address=join_address.substr(0,join_address.length()-1)
		join_focus=true
		return
	if key==KEY_DELETE:
		join_address=""
		join_focus=true
		return
	var uni:int=e.unicode
	if uni>=33 and uni<=126 and join_address.length()<64:
		var ch:=String.chr(uni)
		if ch in "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.-:_":
			join_address+=ch
			join_focus=true

func join_mouse(e:InputEventMouseButton):
	if not e.pressed or e.button_index!=MOUSE_BUTTON_LEFT: return
	join_focus=join_box.has_point(cursor)
	for button in buttons:
		if button[0].has_point(cursor):
			execute(button[1],button[2])
			return

# ---------------------------------------------------------------------------
# Сетевая игра: лобби и синхронизация боя
# ---------------------------------------------------------------------------

func close_multiplayer_peer():
	var p = multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer: p.close()
	multiplayer.multiplayer_peer=null

func seat_for_peer(pid:int) -> int:
	for i in 4:
		var st = lobby_seats[i]
		if st!=null and int(st.get("peer",-1))==pid: return i
	return -1

func local_seat_from_lobby() -> int:
	return seat_for_peer(multiplayer.get_unique_id())

func local_ip_list() -> Array:
	# Сначала показываем адрес Tailscale (100.64.0.0/10) и обычные домашние
	# сети, затем остальные интерфейсы вроде виртуальных адаптеров.
	var found := []
	var seen := {}
	for addr in IP.get_local_addresses():
		var a:=str(addr)
		if a.find(":")>=0 or a=="127.0.0.1" or a.begins_with("169.254."): continue
		var parts:=a.split(".")
		if parts.size()!=4: continue
		var priority:=4
		if a.begins_with("100.") and int(parts[1])>=64 and int(parts[1])<=127: priority=0
		elif a.begins_with("192.168."): priority=1
		elif a.begins_with("10."): priority=2
		elif a.begins_with("172.") and int(parts[1])>=16 and int(parts[1])<=31: priority=3
		if seen.has(a): continue
		seen[a]=true
		found.append([priority,found.size(),a])
	found.sort_custom(func(x,y): return x[0]<y[0] if x[0]!=y[0] else x[1]<y[1])
	var out := []
	for item in found: out.append(item[2])
	return out

func host_lobby():
	if net_role!="single": return
	close_multiplayer_peer()
	var peer:=ENetMultiplayerPeer.new()
	var err:=peer.create_server(NET_PORT,NET_MAX_CLIENTS)
	if err!=OK:
		flash("Не удалось создать комнату: порт %d занят" % NET_PORT)
		return
	net_role="host"
	multiplayer.multiplayer_peer=peer
	net_in_lobby=true
	net_in_match=false
	net_config={}
	local_side=0
	lobby_seats=[{"peer":multiplayer.get_unique_id(),"race":-1,"bonus":-1},null,null,null]
	lobby_message=""
	net_ip_nodes=local_ip_list()
	join_focus=false
	targeting=-1
	menu="mp_lobby"
	sound(0)

func open_join_menu():
	if net_role!="single": return
	menu="mp_join"
	join_connecting=false
	join_status=""
	join_focus=false

func connect_to_host():
	if join_connecting or net_role!="single": return
	join_address=clean_address(join_address)
	var address:String=join_address if join_address!="" else "127.0.0.1"
	close_multiplayer_peer()
	var peer:=ENetMultiplayerPeer.new()
	var err:=peer.create_client(address,NET_PORT)
	if err!=OK:
		join_status="Не удалось начать подключение"
		return
	net_role="client"
	net_in_lobby=false
	net_in_match=false
	multiplayer.multiplayer_peer=peer
	join_connecting=true
	join_status="Подключение к %s:%d…" % [address,NET_PORT]

func leave_net_to_start(message:String):
	net_role="single"
	close_multiplayer_peer()
	net_in_lobby=false
	net_in_match=false
	net_config={}
	lobby_seats=[null,null,null,null]
	lobby_message=""
	net_frames.clear()
	frame_cmds.clear()
	join_connecting=false
	join_status=""
	join_focus=false
	net_ip_nodes=[]
	targeting=-1
	speed=0
	remainder=0
	menu="start"
	reset()
	if message!="": flash(message)

func _on_connected_to_server():
	if net_role!="client" or not join_connecting: return
	join_connecting=false
	join_status="Соединение установлено. Ожидание лобби…"
	_net_join_request.rpc_id(1)

func _on_connection_failed():
	if net_role!="client": return
	net_role="single"
	close_multiplayer_peer()
	join_connecting=false
	join_status="Не удалось подключиться. Проверьте IP и что хост создал игру."
	menu="mp_join"

func _on_server_disconnected():
	if net_role!="client": return
	leave_net_to_start("Соединение с хостом закрыто")

func _on_peer_disconnected(pid:int):
	if net_role!="host": return
	var seat:=seat_for_peer(pid)
	if seat<0: return
	if net_in_lobby:
		lobby_seats[seat]=null
		broadcast_lobby()
		maybe_start_lobby_match()
	elif net_in_match and game!=null and seat<game.teams.size():
		lobby_seats[seat]=null
		commit_command(["abandon",seat])
		flash("Игрок %d отключился — его армией управляет ИИ" % (seat+1))

@rpc("any_peer","call_remote","reliable")
func _net_join_request():
	if net_role!="host": return
	var pid:=multiplayer.get_remote_sender_id()
	if not net_in_lobby:
		_net_reject.rpc_id(pid,"Матч уже идёт" if net_in_match else "Лобби закрыто")
		return
	var seat:=seat_for_peer(pid)
	if seat<0:
		for i in range(1,4):
			if lobby_seats[i]==null:
				seat=i
				break
	if seat<0:
		_net_reject.rpc_id(pid,"Лобби заполнено")
		return
	if seat_for_peer(pid)<0:
		lobby_seats[seat]={"peer":pid,"race":-1,"bonus":-1}
	broadcast_lobby()

@rpc("authority","call_remote","reliable")
func _net_reject(reason:String):
	if net_role!="client": return
	net_role="single"
	close_multiplayer_peer()
	join_connecting=false
	join_status=reason
	menu="mp_join"

func broadcast_lobby():
	if net_role=="host":
		_net_lobby_state.rpc({"seats":lobby_seats.duplicate(true)})

@rpc("authority","call_remote","reliable")
func _net_lobby_state(state:Dictionary):
	if net_role!="client": return
	lobby_seats=state.get("seats",[null,null,null,null]).duplicate(true)
	var seat:=local_seat_from_lobby()
	if seat<0: return
	local_side=seat
	net_in_lobby=true
	net_in_match=false
	join_connecting=false
	join_status=""
	lobby_message=""
	targeting=-1
	menu="mp_lobby"

func lobby_choose(action:String,id:int):
	if net_role=="host":
		lobby_host_action(local_side,action,id)
	elif net_role=="client":
		_net_lobby_action.rpc_id(1,action,id)

@rpc("any_peer","call_remote","reliable")
func _net_lobby_action(action:String,value:int):
	if net_role!="host" or not net_in_lobby: return
	var seat:=seat_for_peer(multiplayer.get_remote_sender_id())
	if seat>0: lobby_host_action(seat,action,value)

func lobby_host_action(seat:int,action:String,value:int):
	if not net_in_lobby or seat<0 or seat>=4: return
	var st = lobby_seats[seat]
	if st==null: return
	match action:
		"race":
			if value<0 or value>2: return
			if int(st.get("race",-1))==value: return
			st["race"]=value
			st["bonus"]=-1
		"bonus":
			var race:=int(st.get("race",-1))
			if race<0 or race>2: return
			if value<0 or value>=race_data(race).BONUS.size(): return
			st["bonus"]=value
		"rechoose":
			st["bonus"]=-1
		_:
			return
	lobby_seats[seat]=st
	broadcast_lobby()
	maybe_start_lobby_match()

func maybe_start_lobby_match():
	if net_role!="host" or not net_in_lobby: return
	var count:=0
	var ready:=0
	for st in lobby_seats:
		if st==null: continue
		count+=1
		if int(st.get("race",-1))>=0 and int(st.get("bonus",-1))>=0: ready+=1
	if count>=2 and ready==count:
		start_host_match()

func start_host_match():
	if net_role!="host" or not net_in_lobby: return
	var seats_cfg=[null,null,null,null]
	for i in 4:
		var st = lobby_seats[i]
		if st!=null:
			seats_cfg[i]={"race":int(st.race),"bonus":int(st.bonus),"peer":int(st.peer)}
	var config:Dictionary={"seed":randi(),"seats":seats_cfg}
	net_in_lobby=false
	_net_start.rpc(config)
	begin_mp_game(config)

func begin_mp_game(config:Dictionary):
	net_config=config.duplicate(true)
	net_in_match=true
	net_in_lobby=false
	net_frames.clear()
	frame_cmds.clear()
	net_ip_nodes=[]
	var seats:Array=net_config.get("seats",[])
	var uid:=multiplayer.get_unique_id()
	local_side=-1
	for i in seats.size():
		if seats[i]!=null and int(seats[i].get("peer",-1))==uid: local_side=i
	if local_side<0:
		push_error("Local player seat was not found in the match roster")
		local_side=0
	menu=""
	targeting=-1
	speed=0
	remainder=0
	buttons.clear()
	actions.clear()
	reset()
	sound(2)

@rpc("authority","call_remote","reliable")
func _net_start(config:Dictionary):
	if net_role!="client" or not net_in_lobby: return
	begin_mp_game(config)

@rpc("authority","call_remote","reliable")
func _net_frame(frame:Dictionary):
	if net_role!="client" or not net_in_match: return
	net_frames.append(frame)

@rpc("authority","call_remote","reliable")
func _net_result(text:String):
	if net_role=="client" and text!="": flash(text)

@rpc("any_peer","call_remote","reliable")
func _net_request(req:Array):
	if net_role!="host" or not net_in_match: return
	var pid:=multiplayer.get_remote_sender_id()
	if req.is_empty(): return
	var action:=str(req[0])
	if action=="speed":
		if seat_for_peer(pid)>=0: speed=(speed+1)%4
		return
	if action not in ["tech","buy","cancel","mend","cast","provoke","aura"]: return
	var side:=seat_for_peer(pid)
	if side<0 or req.size()<2: return
	var cmd:Array=req.duplicate(true)
	cmd[1]=side
	var err:=commit_command(cmd)
	if err!="": _net_result.rpc_id(pid,err)

func request_rematch():
	if net_role=="host":
		host_return_to_lobby()
	elif net_role=="client" and net_in_match:
		_net_return_lobby.rpc_id(1)

func host_return_to_lobby():
	if net_role!="host" or not net_in_match or not game.over: return
	net_in_match=false
	net_frames.clear()
	frame_cmds.clear()
	net_config={}
	net_in_lobby=true
	local_side=0
	targeting=-1
	menu="mp_lobby"
	speed=0
	remainder=0
	for st in lobby_seats:
		if st!=null: st["bonus"]=-1
	_net_enter_lobby.rpc({"seats":lobby_seats.duplicate(true)})
	sound(0)

@rpc("authority","call_remote","reliable")
func _net_enter_lobby(state:Dictionary):
	if net_role!="client": return
	lobby_seats=state.get("seats",[null,null,null,null]).duplicate(true)
	var seat:=local_seat_from_lobby()
	if seat<0: return
	local_side=seat
	net_in_match=false
	net_in_lobby=true
	net_config={}
	net_frames.clear()
	frame_cmds.clear()
	targeting=-1
	menu="mp_lobby"
	speed=0
	remainder=0
	join_connecting=false
	sound(0)

@rpc("any_peer","call_remote","reliable")
func _net_return_lobby():
	if net_role!="host" or not net_in_match or not game.over: return
	host_return_to_lobby()

func _draw():
	buttons.clear()
	actions.clear()
	tip.clear()
	draw_field()
	if menu=="start":
		lobby()
		return
	if menu=="mp_lobby":
		mp_lobby()
		return
	if menu=="mp_join":
		mp_join()
		return
	hud()
	if menu!="":
		buttons.clear()
		overlay()
	elif not tip.is_empty(): tooltip()

func sparks(p:Vector2,elapsed:float,c:Color):
	if zoom<0.24 or elapsed>=0.21: return
	for i in 3:
		var ray := Vector2.from_angle(-2.7+i*1.1)
		var tip_pos := p+ray*(3+elapsed*75)
		draw_line(tip_pos-ray*4,tip_pos,Color(c,1-elapsed/0.21),1.5,true)

func draw_field():
	if menu=="start":
		draw_rect(Rect2(0,0,1440,900),Color(0.02,0.06,0.09,0.18))
	elif menu=="mp_lobby" or menu=="mp_join":
		draw_rect(Rect2(0,0,1440,900),Color(0.02,0.05,0.08,0.68))
	for i in 4:
		var corner:Vector2 = B.HOMES[i]+B.HOMES[(i+1)%4]
		var p := screen(corner)
		if FIELD.grow(180).has_point(p):
			building(p,15,game.forts[i],zoom*3,1)
			label(p.x-70,p.y+32,"Форт  +10",15,GOLD,140,true)
	for s in game.teams:
		if s.ghosts>game.time and (s==me or shown.has(s.buildings[0])):
			var center := screen(B.HOMES[s.index])
			for i in 14:
				var a := (game.time+remainder)*2.8+TAU*i/14
				var d := Vector2(cos(a),0.66*sin(a))
				glow(center+d*zoom*(540+sin(2*a)*150),10,COLORS[s.index])
		for b in s.buildings:
			if b.hp<=0 and b.kind==14:
				var p := screen(b.pos)
				if not FIELD.grow(65).has_point(p): continue
				draw_circle(p,zoom*105,Color("282825"))
				if s==me and s.alive: label(p.x-60,p.y+3,"Руины  %d" % ceili(b.wave),14,DIM,120)
	for corpse in game.corpses:
		var p := screen(corpse[0])
		if FIELD.has_point(p): skull(p,zoom*10,EDGE)
	for u in shown:
		if u.hp<=0: continue
		var p := screen(previous.get(u,u.pos).lerp(u.pos,remainder/B.STEP))
		var extent:float = u.radius*zoom
		var bounds := Rect2(p-Vector2(1.25,2.4)*extent-Vector2(8,38),Vector2(2.5,2.9)*extent+Vector2(16,54))
		if not FIELD.intersects(bounds): continue
		var c:Color=COLORS[u.side]
		if u==selected and menu!="start":
			draw_set_transform(p,0,Vector2(1,0.55))
			draw_arc(Vector2.ZERO,maxf(14,(u.radius+44)*zoom),0,TAU,50,GOLD,2.5,true)
			draw_set_transform(Vector2.ZERO)
		var y:float
		var human:bool=game.teams[u.side].human
		var rrace:int = game.teams[u.side].race
		if menu=="start":
			human = race==1
			rrace = race
		if u.building:
			var z:float=zoom*[3.55,2.7,1.94][u.kind-13]
			building(p,u.kind,u.side,z,u.level,human,rrace)
			y=p.y-z*[108+4*u.level,80,89][u.kind-13]-9
		else:
			var z:float=zoom*u.radius/16.0
			if u.polymorph>game.time:
				draw_circle(p-Vector2(0,7*z),9*z,IVORY)
				draw_circle(p+Vector2(9,-7)*z,4*z,IRON)
			else:
				soldier(p,u.kind,u.side,z,1 if u.face.x>=0 else -1,human,u.flying,u.replacement,rrace)
			y=p.y-z*(42 if u.hero or u.kind==4 else 34)-6
			if u.ice>game.time or u.stun>game.time or u.web>game.time:
				draw_arc(p,14*z,0,TAU,20,GOLD if u.stun>game.time else BLUE,1.8)
		var w := maxf(12,u.radius*zoom*1.52)
		if menu!="start" and (u.building or u.hero or zoom>0.18):
			bar(Vector2(p.x-w/2,y),w,6 if u.building else 4,u.hp/u.maximum,RED if u.side==me.index and game.time-u.last_hit<0.5 else c)
			if u.max_mana>0:
				var current_mana:float = game.teams[u.side].mana if u.kind==13 else u.mana
				bar(Vector2(p.x-w/2,y+7),w,3,current_mana/u.max_mana,BLUE)
			if u.hero and u.provoked_by!=null and u.provoked_by.hp>0:
				draw_arc(p,21*zoom+9,0,TAU,24,GOLD,2)
			if u.side==me.index and u.building and not u.queue.is_empty():
				bar(Vector2(p.x-w/2,y+8),w,3,1-u.queue[0].left/u.queue[0].duration,GOLD)
			if u.side==me.index and u.kind==14 and zoom>0.19:
				box(Rect2(p.x-17,y-30,34,25),INK,BRONZE)
				label(p.x-17,y-11,str(ceili(u.wave)),16,GOLD,34,true)
			if u.hero:
				label(p.x-28,y-4,str(u.level),14,GOLD,56,true)
	for fx in game.effects:
		var elapsed:float=game.time+remainder-fx[4]
		if elapsed>0.65: continue
		var a := screen(fx[0])
		var b := screen(fx[1])
		var margin:float = fx[5]*zoom+14 if fx[3] in [1,2,6] else 45
		if not Rect2(a,Vector2.ZERO).expand(b).grow(margin).intersects(FIELD): continue
		var c:Color = COLORS[fx[2]]
		if fx[3]==5:
			if zoom>0.22 and FIELD.has_point(b):
				label(b.x-35,b.y-26-55*elapsed,"+%d" % fx[5],15,Color(GOLD,1-elapsed),70,true)
		elif fx[3] in [0,3]:
			var t := minf(elapsed*3,1)
			var p := a.lerp(b,t)-Vector2(0,18)
			draw_line(p,p.lerp(a-Vector2(0,18),0.2),Color(c,0.72),3)
			glow(p,9,c)
			if t>=1.0 and fx[3]==0: sparks(b-Vector2(0,18),elapsed-0.33,c)
		elif fx[3]==4:
			if elapsed<0.26:
				draw_line(b+Vector2(-8,0),b+Vector2(8,-20),Color(BONE,1-elapsed/0.26),2,true)
				sparks(b-Vector2(0,8),elapsed,GOLD)
		elif fx[3]==6:
			for i in 4:
				var d:=Vector2.from_angle(i*TAU/4+0.4)
				d.y*=0.48
				var q:=a+d*zoom*(16+95*elapsed)
				draw_circle(q,zoom*(8+20*elapsed),Color("b9a482")*Color(1,1,1,0.34*(1-elapsed/0.65)))
		else:
			if fx[3]==2: c=Color("ff864d")
			draw_arc(a,fx[5]*zoom*(0.5+elapsed),0,TAU,50,Color(c,1-elapsed*1.5),3)
			glow(a,fx[5]*zoom*0.46,c)
	var fog_area:=Rect2(screen(Vector2(-6144,-6144)),scale_xy*12288)
	var visible_fog:=fog_area.intersection(FIELD)
	if visible_fog.has_area():
		var source:=Rect2((visible_fog.position-fog_area.position)/(scale_xy*128),visible_fog.size/(scale_xy*128))
		draw_texture_rect_region(veil,visible_fog,source)
	if targeting>=0 and FIELD.has_point(cursor):
		draw_arc(cursor,zoom*170 if targeting==0 else 28,0,TAU,44,GOLD,2)
	if menu in ["start","mp_lobby","mp_join"]: return
	var lines := 0
	for row in game.events:
		if game.time-row[0]>11 or lines>=3: break
		var y := 625-lines*30
		draw_rect(Rect2(15,y-20,420,27),Color(0.03,0.07,0.09,0.84))
		label(25,y,R.clock(row[0]),14,DIM)
		label(87,y,row[1],15,IVORY)
		lines+=1
	var msg := ""
	if targeting>=0: msg=me.spell_data(targeting)[0]+"  •  Укажите цель   /   ПКМ — отмена"
	if until>anim and message!="": msg=message
	if msg!="":
		box(Rect2(443,601,554,39),INK,BRONZE)
		label(443,627,msg,17,GOLD,554)

func button(r:Rect2,title:String,cmd:String,id := 0,active := false,size := 16):
	var hover := r.has_point(cursor)
	box(r,TEAL if active else (Color("2b3d45") if hover else PANEL),GOLD if hover else (JADE if active else EDGE))
	label(r.position.x,r.get_center().y+size*0.36,title,size,IVORY if hover or active else DIM,r.size.x,true)
	buttons.append([r,cmd,id])

func lobby():
	draw_rect(Rect2(0,0,558,900),Color("0c151df9"))
	draw_line(Vector2(557,0),Vector2(557,900),BRONZE,2)
	draw_line(Vector2(549,0),Vector2(549,900),EDGE,1)
	label(48,68,"S U R V I V A L    C H A O S",17,GOLD,-1,true)
	var data = race_data()
	var lobby_title:String = str(data.LOBBY_TITLE)
	label(45,118,lobby_title,42,IVORY,-1,true)
	var race_trait := ""
	if race == 1: race_trait = "Раса: +5% скорости атаки войск, здания +1 броня/+5% скорости атаки, +3 ур. брони войск."
	elif race == 2: race_trait = "Раса: +12% урона войск, +20% урона зданий, +2 ур. брони зданий."
	else: race_trait = "Раса: -30% цена/кд найма, -12% урон и -2 броня войск, +12.5% мана базы, -5% цена улучшений."
	label(49,192,race_trait,12,GOLD,-1,true)
	button(Rect2(49,140,145,42),"Нежить","faction",0,race==0,15)
	button(Rect2(201,140,145,42),"Лордерон","faction",1,race==1,15)
	button(Rect2(353,140,145,42),"Орда","faction",2,race==2,15)
	label(49,230,"Выберите бонус фракции",21,IVORY,-1,true)
	var bonuses: Array = data.BONUS
	var perks: Array = data.PERKS
	var compact := bonuses.size() > 10
	var row_h := 31 if compact else (38 if bonuses.size()>8 else 44)
	var y0 := 242
	for i in bonuses.size():
		var y := y0+i*row_h
		button(Rect2(49,y,451,row_h-3),"","pick",i,i==bonus,13 if compact else 15)
		gem(Vector2(78,y+(row_h-3)*0.5),6 if compact else 7,JADE if bonus==i else IRON)
		label(106,y+(row_h-3)*0.5+(5 if compact else 6),bonuses[i],13 if compact else 15,IVORY if bonus==i else DIM,-1,true)
		label(455,y+(row_h-3)*0.5+(5 if compact else 6),str(i+1),13,GOLD)
	var desc_y := y0+bonuses.size()*row_h+15
	paragraph(50,desc_y,440,perks[bonus],13 if compact else 15,JADE)
	var repl_skills:Array = data.REPLACEMENT_SKILLS
	var repl_skill:String = repl_skills[bonus] if bonus < repl_skills.size() else ""
	if repl_skill!="":
		paragraph(50,desc_y+(60 if compact else 70),440,"Способность заменённого бойца: "+repl_skill,12 if compact else 14,GOLD)
	var btn_y := 786
	button(Rect2(49,btn_y,451,48),"Вступить в бой     [Enter]","start",0,true,21)
	button(Rect2(49,btn_y+56,451,36),"Выйти из игры","leave",0,false,15)
	box(Rect2(681,744,635,108),Color("101c22f5"),BRONZE)
	label(705,781,"Последняя уцелевшая база побеждает",21,GOLD,-1,true)
	paragraph(705,813,590,"Войска идут сами. Улучшайте три военных здания, заказывайте исследования в башнях и призывайте героев на нужную линию.",16,IVORY)
	net_entry()

func net_entry():
	box(Rect2(681,128,635,284),Color("101c22f2"),BRONZE)
	label(705,168,"СЕТЕВАЯ ИГРА",25,GOLD,-1,true)
	paragraph(705,200,585,"Играйте с другом по сети бесплатно. Один создаёт комнату, второй подключается по IP. До четырёх игроков; свободные места занимают боты.",15,IVORY)
	button(Rect2(705,278,278,54),"Создать игру","mp_host",0,true,18)
	button(Rect2(999,278,278,54),"Подключиться","mp_join",0,false,18)
	paragraph(705,356,585,"В одной сети подойдёт локальный IP. Через интернет используйте бесплатный Tailscale или проброс UDP-порта 24567.",13,DIM)

func mp_join():
	draw_rect(Rect2(0,0,558,900),Color("0c151df9"))
	draw_line(Vector2(557,0),Vector2(557,900),BRONZE,2)
	draw_line(Vector2(549,0),Vector2(549,900),EDGE,1)
	label(48,68,"S U R V I V A L    C H A O S",17,GOLD,-1,true)
	label(45,122,"Подключение к игре",38,IVORY,-1,true)
	paragraph(49,180,451,"Хост должен нажать «Создать игру». Введите его IP-адрес (для игры на одном компьютере оставьте поле пустым), затем нажмите «Подключиться».",15,DIM)
	label(49,250,"IP-адрес хоста",15,GOLD,-1,true)
	var focus_now:bool=join_focus and not join_connecting
	box(join_box,Color("0a1218"),GOLD if focus_now else EDGE)
	var shown_text:String=join_address if join_address!="" else "например, 127.0.0.1"
	var text_color:Color=IVORY if join_address!="" else Color(DIM,0.55)
	label(63,310,shown_text,21,text_color)
	if focus_now and join_address!="" and fmod(anim,1.0)<0.55:
		var tw:float=font.get_string_size(shown_text,HORIZONTAL_ALIGNMENT_LEFT,-1,21).x
		draw_line(Vector2(65+tw,290),Vector2(65+tw,315),GOLD,2)
	var connect_title:String="Подключение…" if join_connecting else "Подключиться     [Enter]"
	button(Rect2(49,352,451,48),connect_title,"mp_connect",0,not join_connecting,20)
	button(Rect2(49,410,451,40),"Назад     [Esc]","mp_back",0,false,16)
	if join_status!="":
		var status_color:Color=RED if join_status.begins_with("Не удалось") else GOLD
		paragraph(49,486,451,join_status,15,status_color)
	paragraph(49,700,451,"ЛКМ по полю — ввод адреса. Ctrl+V — вставить из буфера. Enter — подключиться.",13,DIM)
	box(Rect2(681,150,635,430),Color("101c22f2"),BRONZE)
	label(705,192,"ИГРА ВДВОЁМ ПО СЕТИ",24,GOLD,-1,true)
	paragraph(705,232,585,"1. Хост создаёт комнату и видит в лобби свои IP-адреса.\n\n2. Второй игрок вводит IP хоста и подключается.\n\n3. В лобби каждый выбирает фракцию и стартовый бонус. Все видят выбор друг друга.\n\n4. Как только все игроки выбрали бонус, матч начинается автоматически.",16,IVORY)
	paragraph(705,512,585,"Нужен только интернет или общая сеть. Выделенный сервер не требуется.",13,DIM)

func mp_lobby():
	draw_rect(Rect2(0,0,558,900),Color("0c151df9"))
	draw_line(Vector2(557,0),Vector2(557,900),BRONZE,2)
	draw_line(Vector2(549,0),Vector2(549,900),EDGE,1)
	label(48,68,"S U R V I V A L    C H A O S",17,GOLD,-1,true)
	label(45,116,"СЕТЕВОЕ ЛОББИ",38,IVORY,-1,true)
	var seat = lobby_seats[local_side] if local_side>=0 and local_side<4 else null
	var my_race:int=int(seat.get("race",-1)) if seat!=null else -1
	var my_bonus:int=int(seat.get("bonus",-1)) if seat!=null else -1
	button(Rect2(49,136,145,40),"Нежить","mp_race",0,my_race==0,15)
	button(Rect2(201,136,145,40),"Лордерон","mp_race",1,my_race==1,15)
	button(Rect2(353,136,145,40),"Орда","mp_race",2,my_race==2,15)
	if my_race>=0:
		var data=race_data(my_race)
		var race_trait:String=""
		if my_race==1: race_trait="Раса: +5% скорости атаки войск, здания +1 броня/+5% скорости атаки, +3 ур. брони войск."
		elif my_race==2: race_trait="Раса: +12% урона войск, +20% урона зданий, +2 ур. брони зданий."
		else: race_trait="Раса: -30% цена/кд найма, -12% урон и -2 броня войск, +12.5% мана базы, -5% цена улучшений."
		label(49,190,race_trait,12,GOLD,-1,true)
		label(49,224,"Стартовый бонус фракции",20,IVORY,-1,true)
		var bonuses:Array=data.BONUS
		var perks:Array=data.PERKS
		var compact:bool=bonuses.size()>10
		var medium:bool=bonuses.size()>8 and not compact
		var row_h:int=26 if compact else (38 if medium else 44)
		var row_font:int=12 if compact else (13 if medium else 15)
		var desc_font:int=12 if compact else (14 if medium else 15)
		var y0:int=236
		for i in bonuses.size():
			var y:int=y0+i*row_h
			button(Rect2(49,y,451,row_h-3),"","mp_bonus",i,i==my_bonus,1)
			gem(Vector2(78,y+(row_h-3)*0.5),5 if compact else (6 if medium else 7),JADE if my_bonus==i else IRON)
			var text_y:float=y+(row_h-3)*0.5+(4.5 if compact else 5.5)
			label(106,text_y,bonuses[i],row_font,IVORY if my_bonus==i else DIM,-1,true)
			label(455,text_y,str(i+1),row_font,GOLD)
		var desc_y:int=y0+bonuses.size()*row_h+10
		if my_bonus>=0:
			paragraph(50,desc_y,440,perks[my_bonus],desc_font,JADE)
			var repl_skills:Array=data.REPLACEMENT_SKILLS
			var repl_skill:String=repl_skills[my_bonus] if my_bonus<repl_skills.size() else ""
			if repl_skill!="":
				var repl_offset:int=54 if compact else (60 if medium else 68)
				paragraph(50,desc_y+repl_offset,440,"Способность заменённого бойца: "+repl_skill,11 if compact else (12 if medium else 14),GOLD)
		else:
			paragraph(50,desc_y,440,"Нажмите на бонус, чтобы выбрать его. После выбора вы сразу будете готовы к бою.",13 if compact else 14,DIM)
		var count_players:=0
		var count_ready:=0
		for st in lobby_seats:
			if st==null: continue
			count_players+=1
			if int(st.get("race",-1))>=0 and int(st.get("bonus",-1))>=0: count_ready+=1
		var status_text:String=""
		if my_bonus>=0:
			if count_players<2: status_text="Вы готовы. Ждём второго игрока…"
			elif count_ready==count_players: status_text="Все готовы — матч начинается!"
			else: status_text="Вы готовы. Ждём остальных игроков…"
		else:
			status_text="Выберите стартовый бонус, чтобы быть готовым."
		label(49,736,status_text,16,JADE if my_bonus>=0 else GOLD,-1,true)
		if my_bonus>=0:
			button(Rect2(49,754,220,42),"Изменить бонус","mp_rechoose",0,false,15)
			button(Rect2(279,754,221,42),"Покинуть лобби","mp_leave",0,false,15)
		else:
			button(Rect2(49,754,451,42),"Покинуть лобби","mp_leave",0,false,15)
		paragraph(49,832,451,"Выбор бонуса делает вас готовым. Сменить фракцию можно кнопками сверху.",12,DIM)
	else:
		label(49,236,"Выберите фракцию",26,IVORY,-1,true)
		paragraph(49,278,451,"Фракция определяет войска, героев, заклинания и древо развития. После выбора откроется список стартовых бонусов.\n\nВсе игроки в лобби видят, кто какую фракцию выбрал.",16,DIM)
		button(Rect2(49,754,451,42),"Покинуть лобби","mp_leave",0,false,15)
		paragraph(49,832,451,"Можно выбрать ту же фракцию, что и у друга: базы всё равно находятся в разных углах карты.",12,DIM)
	# Состав комнаты
	var race_names=["Нежить","Лордерон","Орда"]
	var side_names=["Север","Восток","Юг","Запад"]
	box(Rect2(681,120,635,380),Color("101c22f5"),BRONZE)
	label(705,158,"СОСТАВ ИГРОКОВ",22,GOLD,-1,true)
	var player_count:=0
	for st in lobby_seats:
		if st!=null: player_count+=1
	label(1090,158,"%d / 4" % player_count,15,DIM,205,true)
	for i in 4:
		var st=lobby_seats[i]
		var ry:float=176+i*78
		var row:=Rect2(697,ry,603,68)
		if st==null:
			box(row,Color("0d171e"),EDGE)
			gem(Vector2(720,ry+34),8,IRON)
			label(742,ry+26,"Свободное место",17,DIM,-1,true)
			label(742,ry+49,side_names[i]+"  •  в бою будет бот",13,DIM)
			label(1040,ry+40,"Бот",15,DIM,245)
		else:
			var mine:bool=i==local_side
			box(row,TEAL if mine else PANEL,GOLD if mine else EDGE)
			gem(Vector2(720,ry+34),10,COLORS[i])
			var who:String=("Хост" if i==0 else "Игрок %d" % (i+1))+("  •  ВЫ" if mine else "")
			label(742,ry+26,who,18,IVORY,-1,true)
			label(742,ry+49,side_names[i],13,DIM)
			var race:int=int(st.get("race",-1))
			var bonus:int=int(st.get("bonus",-1))
			if race<0:
				label(1000,ry+40,"выбирает фракцию…",15,DIM,280)
			else:
				label(1000,ry+26,race_names[race],19,IVORY,280,true)
				if bonus<0:
					label(1000,ry+50,"выбирает бонус…",13,DIM,280)
				else:
					var bonus_name:String=str(race_data(race).BONUS[bonus])
					if bonus_name.length()>31: bonus_name=bonus_name.left(30)+"…"
					label(1000,ry+50,"Бонус: "+bonus_name,12,GOLD,280,true)
	# Подключение и правила
	box(Rect2(681,516,635,206),Color("101c22f5"),BRONZE)
	label(705,552,"ПОДКЛЮЧЕНИЕ",20,GOLD,-1,true)
	if net_role=="host":
		label(705,582,"IP для друга:",14,DIM)
		label(1050,582,"Порт UDP: %d" % NET_PORT,14,DIM,242)
		if net_ip_nodes.is_empty():
			label(705,614,"Локальный IP не найден — используйте Tailscale или IP сети",17,GOLD,-1,true)
		else:
			for i in mini(3,net_ip_nodes.size()):
				label(705+i*195,616,str(net_ip_nodes[i]),19,GOLD,-1,true)
		paragraph(705,650,585,"Друг нажимает «Подключиться» и вводит этот IP. Для игры через интернет бесплатно используйте Tailscale или проброс UDP-порта %d." % NET_PORT,13,IVORY)
	else:
		paragraph(705,586,585,"Вы подключены к хосту. Выберите фракцию и стартовый бонус. Когда все игроки будут готовы, матч начнётся автоматически.",15,IVORY)
		label(705,678,"Свободные места занимают боты.",13,GOLD)
	box(Rect2(681,738,635,132),Color("101c22f5"),BRONZE)
	label(705,774,"ПРАВИЛА ЛОББИ",20,GOLD,-1,true)
	paragraph(705,802,585,"До 4 игроков. Каждый играет за свою базу: Север, Восток, Юг или Запад. Фракции могут повторяться. Свободные места занимают боты.",14,IVORY)

func hud():
	draw_rect(Rect2(0,0,1440,58),INK)
	draw_line(Vector2(0,57),Vector2(1440,57),BRONZE,2)
	if me.human:
		lordaeron_crest(Vector2(32,27),14,Color("355883"))
	elif me.orc:
		gem(Vector2(32,27),14,Color("d06a3a"))
	else:
		skull(Vector2(32,27),14,JADE)
	label(59,36,("ЛОРДЕРОН" if me.human else ("ОРДА" if me.orc else "НЕЖИТЬ")),20,JADE,-1,true)
	label(194,35,R.clock(game.time),19,IVORY,-1,true)
	gem(Vector2(289,28),10,GOLD)
	label(309,36,str(me.gold),22,GOLD,-1,true)
	label(395,34,"+%d / 10 с" % (60+20*int(game.time/900)+10*game.forts.count(0)),15,DIM)
	gem(Vector2(526,28),10,BLUE)
	label(546,36,"%d / %d" % [int(me.mana),me.cap],19,BLUE,-1,true)
	label(690,35,"Форты  %d / 4" % game.forts.count(0),16,IVORY)
	button(Rect2(827,10,87,37),"×%d  T" % SPEEDS[speed],"speed")
	button(Rect2(922,10,138,37),"Счёт   Tab","score")
	button(Rect2(1068,10,164,37),"Помощь   F1","help")
	button(Rect2(1240,10,181,37),"Пауза   Esc","pause")
	button(Rect2(208,69,235,34),"Стартовый бонус  [B]","bonus",0,false,15)
	draw_rect(Rect2(0,659,1440,241),INK)
	draw_line(Vector2(0,659),Vector2(1440,659),BRONZE,2)
	draw_map()
	var x := 242
	for i in 5:
		var b := me.buildings[i if i<4 else tower]
		var text:String=["База","Лево","Центр","Право","Башни"][i]
		if i in B.GRAVES: text+="  %d" % ceili(b.wave)
		var slot := b.slot
		if i==4:
			for j in 4:
				var idx := 4+(tower-3+j)%4
				if me.buildings[idx].hp>0:
					slot=idx
					break
		button(Rect2(x+105*i,676,100,38),"%d  %s" % [i+1,text],"select",slot,selected==b,14)
		if b.hp<=0: draw_line(Vector2(x+105*i,695),Vector2(x+105*i+100,695),RED,2)
	var u := selected
	var color:Color=COLORS[u.side]
	var army := game.teams[u.side]
	var title := army.title(u.kind)
	if u.kind==14: title+="  /  "+R.LANES[u.lane]
	label(x,747,title,21,IVORY,-1,true)
	label(634,745,R.TEAMS[u.side]+"   •   "+str(u.level)+" ур.",16,color)
	bar(Vector2(x,761),515,9,u.hp/u.maximum,color)
	label(x,795,"%d / %d" % [ceili(u.hp),u.maximum],16,color,-1,true)
	if u.max_mana>0:
		var current:float = game.teams[u.side].mana if u.kind==13 else u.mana
		bar(Vector2(x,778),181,5,current/u.max_mana,BLUE)
		label(431,791,"%d / %d маны" % [ceili(current),ceili(u.max_mana)],15,BLUE)
	else:
		label(393,795,"Урон  %d–%d" % [u.power+1,u.power+army.damage_dice(u.kind)],16)
	label(620,795,"Броня  %d" % (u.armor+u.guard-(u.exposed if u.exposure_end>game.time else 0)),16)
	if not u.queue.is_empty() and u.side==me.index:
		var job:Dictionary=u.queue[0]
		var name_job:String="Улучшение" if job.id==-1 else army.tech_data(job.id)[0]
		label(x,828,"%s  •  %d с   /   В очереди: %d" % [name_job,ceili(job.left),u.queue.size()],16,GOLD)
		bar(Vector2(x,841),318,7,1-job.left/job.duration,GOLD)
		button(Rect2(574,815,183,36),"Отменить последнее","cancel",0,false,14)
	elif u.building:
		var desc:String
		match u.kind:
			13: desc="Бонус: "+(Human.BONUS if army.human else R.BONUS)[army.bonus]+"   •   Развивает армию и открывает героев."
			14: desc="Волна через %d с   •   Интервал %d с. Покупки сразу отправляются на эту линию." % [ceili(u.wave),R.PERIOD[u.level-1]]
			15: desc="Исследования действуют на всю армию. В каждом зиккурате своя очередь."
		paragraph(x,824,512,desc)
	else:
		var status:=army.description(u.kind)
		if u.hero and u.provoked_by!=null and u.provoked_by.hp>0:
			status+="  •  Агр: "+R.TEAMS[u.provoked_by.side]+" / "+game.teams[u.provoked_by.side].title(u.provoked_by.kind)
		paragraph(x,804,512,status,14)
		draw_skills(u,x,852)
	label(x,880,"Стрелки / ПКМ — камера    •    Колесо — масштаб    •    M — центр",14,DIM)
	draw_line(Vector2(774,675),Vector2(774,884),EDGE,1)
	if u.building and u.side==me.index:
		if u.kind!=15: upgrade(u)
		if u.kind==13:
			for id in [0,1,2,3,4,14,15]: tech(u,id)
			for id in 4:
				if id==1 and not game.spell_unlocked(me,id): continue
				var data:=me.spell_data(id)
				var cd_left := maxf(0.0, me.spells[id]-game.time)
				action("spell",id,data[0],"%d маны" % data[1],data[3]+" Перезарядка: %d с." % data[2],game.spell_ready(me,id),BLUE,cd_left,float(data[2]))
		elif u.kind==14:
			for k in [0,1,2,3,4,5,9,10,11,12]:
				var price := str(game.price_for(me,k))
				if k<6: price+="   •   ×%d" % u.stock[k]
				var name_unit := me.title(k)
				var desc:=me.description(k)
				var cd_left := 0.0
				var cd_total := 0.0
				if k>=9:
					cd_left = maxf(0.0, u.hero_cd[k-9]-game.time)
					cd_total = 480.0 if (me.orc and me.bonus==3) else (600.0 if me.human else 540.0)
					if cd_left>0.05:
						desc = "Возврат через %d с. " % ceili(cd_left) + desc
				else:
					cd_left = maxf(0.0, u.replenish[k]-game.time)
					cd_total = game.restock_time(me,k)
					if cd_left>0.05:
						desc = "Пополнение через %d с. " % ceili(cd_left) + desc
				action("buy",k,name_unit,price,desc,game.buy(me,u,k,false),JADE if k>=9 else GOLD,cd_left,cd_total)
			var mend_cd := maxf(0.0, u.fix_ready-game.time)
			action("mend",0,"Ремонт","Бесплатно","Восстановить %d здоровья за 15 с. Перезарядка 300 с." % (100*u.level),game.mend(u,false),JADE,mend_cd,300.0)
		else:
			for id in range(5,14): tech(u,id)
	else:
		label(803,709,"Быстрый доступ",21,GOLD,-1,true)
		for i in 4: button(Rect2(800+155*i,734,145,50),[me.title(13),"Лево","Центр","Право"][i],"select",i)
		paragraph(802,825,550,"Войска сражаются автоматически. Выделите своё здание и нажмите на вражеского героя, чтобы перенаправить его к зданию. Shift + клик — осмотреть героя.",16)
	for i in 4:
		var h:B.Piece=me.heroes[i]
		if h==null: continue
		button(Rect2(16,75+i*49,188,42),"%s  •  %d" % [me.title(h.kind),h.level],"hero",i,selected==h,14)
		bar(Vector2(17,112+i*49),186,4,h.hp/h.maximum,JADE)

func draw_map():
	box(MINI.grow(4),PANEL,BRONZE)
	draw_rect(MINI,Color("263f36"))
	var corners := []
	for i in 4:
		var corner:Vector2=B.HOMES[i]+B.HOMES[(i+1)%4]
		corners.append(minimap_point(corner))
		draw_circle(minimap_point(corner*0.55),22,Color("193344"))
		draw_line(minimap_point(B.HOMES[i]),MINI.get_center(),Color("736a50"),8)
	draw_rect(Rect2(corners[3],corners[1]-corners[3]),Color("867b5e"),false,7)
	draw_texture_rect(veil,MINI,false)
	for i in 4:
		gem(corners[i],4,COLORS[game.forts[i]] if game.forts[i]>=0 else DIM)
		if game.teams[i].alive:
			draw_circle(minimap_point(B.HOMES[i]),7,COLORS[i])
	if game.time-game.alarm<8:
		draw_arc(minimap_point(B.HOMES[me.index]),10+fmod(anim*14,8),0,TAU,32,RED,2)
	for u in shown:
		if u.building: continue
		draw_circle(minimap_point(u.pos),3.7 if u.hero else 1.8,COLORS[u.side])
	var r := Rect2(minimap_point(world(FIELD.position)),FIELD.size/scale_xy*MINI.size/12288)
	draw_rect(r.intersection(MINI),IVORY,false,1.3)

func upgrade(u:B.Piece):
	var main := u.kind==13
	var maxed := u.level>=(3 if main else 4)
	var price := "Максимум" if maxed else str(([1500,2500] if main else [1000,1500,2000])[u.level-1])
	var desc := "Ещё 5000 здоровья, %d маны и 4 брони. Уровень II открывает героев и второе заклинание базы, III — особого бойца. Время: 30 с." % (200 if me.human else 225)
	if not main:
		desc=["+1 пехотинец, +2 осадных бойца. Герои при базе II.","+1 стрелок, +1 маг, +1 воздушный боец. Особый боец при базе III.","+1 пехотинец, +1 осадный боец, тяжёлый осадный боец через волну.","Все улучшения завершены."][u.level-1]
		desc+=" +750 здоровья, +2 брони. Время: 1 с."
	action("tech",-1,"Улучшить",price,desc,game.research(me,u,-1,false),GOLD)

func tech(u:B.Piece,id:int):
	var data:=me.tech_data(id)
	var lv:int=me.tech[id]
	var price := "%d   •   %d/%d" % [data[1]+lv*data[2],lv,me.limit(id)]
	if lv==me.limit(id): price="Максимум"
	action("tech",id,data[0],price,data[6]+" Время: %d с." % (data[3]+lv*data[4]),game.research(me,u,id,false),GOLD)

func action(cmd:String,id:int,title:String,price:String,desc:String,err:String,c:Color, cd_left:float = 0.0, cd_total:float = 0.0):
	var index := actions.size()
	var x := 790+(index%4)*160
	var y := 675+(index/4)*71
	var r := Rect2(x,y,153,65)
	var hover := r.has_point(cursor) and menu==""
	var enabled := err==""
	var shade:Color = Color("203238") if enabled else Color("171f28")
	if hover: shade=shade.lightened(0.09)
	box(r,shade,GOLD if hover else (Color("54706d") if enabled else Color("303943")))
	draw_line(Vector2(x+1,y+1),Vector2(x+1,y+64),c if enabled else EDGE,2)
	var size := 15 if title.length()<14 else 13
	label(x+9,y+24,title,size,IVORY if enabled else DIM,-1,true)
	var bottom := price
	var bottom_color:Color = c if enabled else Color("97a3a5")
	if cd_left > 0.05:
		bottom = "КД %dс" % ceili(cd_left)
		bottom_color = GOLD
		bar(Vector2(x+8,y+56),136,4,1.0 - clampf(cd_left/maxf(cd_total,0.001),0.0,1.0),GOLD)
	elif not enabled and (err.begins_with("Перезарядка") or err.begins_with("Возврат через") or err.begins_with("Пополнение через")):
		bottom = err
		bottom_color = GOLD
	label(x+9,y+50,bottom,15,bottom_color)
	var hot := "QWERASDFZXCV"[index]
	label(x+127,y+50,hot,13,JADE if enabled else DIM)
	if hover: tip=[title,price,desc,err]
	actions.append([cmd,id])
	buttons.append([r,cmd,id])

func skills_of(u:B.Piece) -> Array:
	var army := game.teams[u.side]
	var t := army.tech
	var out := []
	if u.building:
		if u.kind == 15:
			if army.human:
				out.append({"name":"Взрывной выстрел","desc":"Пассивно: 15% шанс нанести 30 урона в области 125.","left":0.0,"total":0.0,"passive":true})
			elif army.orc:
				out.append({"name":"Мультивыстрел","desc":"Пассивно: атаки поражают до 3 целей.","left":0.0,"total":0.0,"passive":true})
			else:
				out.append({"name":"Леденящий мороз","desc":"Пассивно: замедляет органическую цель на 5% на 10 с (герои 5 с).","left":0.0,"total":0.0,"passive":true})
		return out
	if army.human:
		match u.kind:
			0:
				if t[6]>0: out.append({"name":"Защита","desc":"Пассивно: %d%% шанс заблокировать удар." % (15*t[6]),"left":0.0,"total":0.0,"passive":true})
				if u.replacement==1: out.append({"name":"Держать строй","desc":"Пассивно: +3 брони союзникам рядом. Длинное оружие бьёт сильных врагов сильнее.","left":0.0,"total":0.0,"passive":true})
			1:
				if t[11]>0: out.append({"name":"Огненные стрелы","desc":"Пассивно: снижает броню цели на %d." % (3*t[11]),"left":0.0,"total":0.0,"passive":true})
				if u.replacement==2: out.append({"name":"Бола","desc":"Опутывает обычного бойца на 15 с. Перезарядка 30 с.","left":maxf(0,u.perk_ready-game.time),"total":30.0,"passive":false})
			2:
				if t[2]>=2: out.append({"name":"Магический удар","desc":"Наносит 225 магического урона. 75 маны, 15 с.","left":maxf(0,u.ability-game.time),"total":15.0,"passive":false})
				if t[2]>=3: out.append({"name":"Призыв","desc":"Призывает 2 бойцов на 30 с. 100 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				if t[12]>0: out.append({"name":"Магический щит","desc":"Блокирует следующее заклинание или даёт краткий щит против героя.","left":maxf(0,u.shield_ready-game.time),"total":30.0,"passive":t[2]<2})
			3:
				if t[9]>0: out.append({"name":"Аура защиты","desc":"Пассивно: +%d брони союзникам рядом." % (1+2*t[9]),"left":0.0,"total":0.0,"passive":true})
				if u.replacement==4: out.append({"name":"Топот","desc":"По области: 100 урона и оглушение слабых врагов на 2 с.","left":maxf(0,u.perk_ready-game.time),"total":18.0,"passive":false})
			4:
				if t[7]>0: out.append({"name":"Метель","desc":"75 урона за уровень в радиусе 175. 75 маны, 45 с.","left":maxf(0,u.ability-game.time),"total":45.0,"passive":false})
				if t[12]>0: out.append({"name":"Магический щит","desc":"Краткий щит против героя/заклинания.","left":maxf(0,u.shield_ready-game.time),"total":30.0,"passive":false})
				if u.replacement==5: out.append({"name":"Бомбардировка","desc":"100 урона по области вокруг цели. 50 маны, 12 с. Пассивно: залп по 3 целям.","left":maxf(0,u.perk_ready-game.time),"total":12.0,"passive":false})
			5:
				if u.replacement==6: out.append({"name":"Горящие снаряды","desc":"Пассивно: поджигает землю/здания вокруг попадания.","left":0.0,"total":0.0,"passive":true})
				else: out.append({"name":"Осадный огонь","desc":"Пассивно: урон по площади.","left":0.0,"total":0.0,"passive":true})
			6:
				out.append({"name":"Лечение","desc":"Лечит союзника. 18 с.","left":maxf(0,u.ability-game.time),"total":18.0,"passive":false})
			9:
				out.append({"name":"Святой свет","desc":"Лечит сильно раненого союзника. 25 маны, 40 с.","left":maxf(0,u.ability-game.time),"total":40.0,"passive":false})
				out.append({"name":"Божественный щит","desc":"При низком здоровье: почти неуязвимость. 10 маны.","left":maxf(0,u.ultimate-game.time),"total":48.0,"passive":u.level<6})
			10:
				out.append({"name":"Ударная волна","desc":"Урон и замедление по области. 50 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Боевой клич","desc":"На 6 уровне: временно усиливает атаку.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			11:
				out.append({"name":"Огненный шар","desc":"Урон по области. 50 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Великая метель","desc":"На 6 уровне: сильный урон и замедление по большой области. 90 маны.","left":maxf(0,u.ultimate-game.time),"total":90.0,"passive":u.level<6})
			12:
				out.append({"name":"Аура защиты","desc":"Пассивно: даёт броню союзникам рядом.","left":0.0,"total":0.0,"passive":true})
	elif army.orc:
		match u.kind:
			0:
				out.append({"name":"Боевое безумие","desc":"Пассивно: шанс получить бонус к урону на время.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==4: out.append({"name":"Живучесть/Баш","desc":"Живучесть: лечит себя. Баш: 35% шанс оглушить на 2 с и нанести 40 урона.","left":maxf(0,u.perk_ready-game.time),"total":20.0,"passive":false})
			1:
				out.append({"name":"Яд","desc":"Пассивно: отравляет цель.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==10: out.append({"name":"Кислотная бомба","desc":"Снижает броню врагов и наносит урон в области. 20 с.","left":maxf(0,u.perk_ready-game.time),"total":20.0,"passive":false})
			2:
				if t[2]>=1: out.append({"name":"Жажда крови","desc":"Ускоряет атаку союзника. 15 маны, 14 с.","left":maxf(0,u.ability-game.time),"total":14.0,"passive":false})
				if t[2]>=2: out.append({"name":"Очищение","desc":"Снимает баффы и замедляет врага. 25 маны, 15 с.","left":maxf(0,u.ability-game.time),"total":15.0,"passive":false})
				if t[2]>=3: out.append({"name":"Цепная молния","desc":"Бьёт до 8 целей. 100 маны, 45 с.","left":maxf(0,u.ability-game.time),"total":45.0,"passive":false})
				if u.replacement==5: out.append({"name":"Огненный шар","desc":"300-450 урона по воздушной цели. 35 маны, 12 с.","left":maxf(0,u.ability-game.time),"total":12.0,"passive":false})
				if u.replacement==5: out.append({"name":"Лечебный идол","desc":"Лечит союзников рядом. 12 с.","left":maxf(0,u.perk_ready-game.time),"total":12.0,"passive":false})
				if u.replacement==11: out.append({"name":"Дух волка","desc":"Призывает духа волка. 50 маны, 35 с.","left":maxf(0,u.ability-game.time),"total":35.0,"passive":false})
				if u.replacement==11: out.append({"name":"Сотрясение","desc":"Пассивно: 25% шанс ослепить органическую цель (промахи).","left":0.0,"total":0.0,"passive":true})
			3:
				out.append({"name":"Осадный урон","desc":"Пассивно: силён против зданий.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==6: out.append({"name":"Дикий вой","desc":"Замедляет органических врагов рядом. 20 с.","left":maxf(0,u.perk_ready-game.time),"total":20.0,"passive":false})
				if u.replacement==6: out.append({"name":"Бонк","desc":"Пассивно: 30% шанс оглушить механическую цель.","left":0.0,"total":0.0,"passive":true})
			4:
				out.append({"name":"Отравленные копья","desc":"Пассивно: яд по целям.","left":0.0,"total":0.0,"passive":true})
			5:
				out.append({"name":"Осадный огонь","desc":"Пассивно: урон по зданиям.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==7: out.append({"name":"Огневая позиция","desc":"Усиливает атаку катапульты на 15 с. 45 с.","left":maxf(0,u.perk_ready-game.time),"total":45.0,"passive":false})
			9:
				out.append({"name":"Оглушающий рёв","desc":"Урон и замедление по области. 50 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Призыв/Живучесть","desc":"На 6 уровне: сильная способность героя.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			10:
				out.append({"name":"Удар клинка","desc":"Сильный удар по цели. 35 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Ярость клинка","desc":"На 6 уровне: ускоряет атаку.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			11:
				out.append({"name":"Цепная молния","desc":"Поражает несколько целей. 50 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Грозовой шторм","desc":"На 6 уровне: урон по области. 100 маны.","left":maxf(0,u.ultimate-game.time),"total":100.0,"passive":u.level<6})
			12:
				out.append({"name":"Сокрушение земли","desc":"Урон и оглушение по области. 50 маны, 45 с.","left":maxf(0,u.ability-game.time),"total":45.0,"passive":false})
				out.append({"name":"Жажда крови","desc":"На 6 уровне: усиливает атаку.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
	else:
		match u.kind:
			0:
				out.append({"name":"Когти","desc":"Пассивно: быстрые атаки ближнего боя.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==8: out.append({"name":"Чумной укус","desc":"Пассивно: отравляет цель на 8 с (15 урона/с). При смерти заражает слабых врагов рядом.","left":0.0,"total":0.0,"passive":true})
			1:
				if t[8]>0: out.append({"name":"Паутина","desc":"Опутывает обычного бойца на %d с. Перезарядка 45 с." % (5*t[8]),"left":maxf(0,u.ability-game.time),"total":45.0,"passive":false})
				if u.replacement==1: out.append({"name":"Кокон/Паук","desc":"Урон по воздуху или оглушение обычных войск в радиусе 300. 18 с.","left":maxf(0,u.perk_ready-game.time),"total":18.0,"passive":false})
			2:
				if t[2]>0: out.append({"name":"Поднятие мертвеца","desc":"Поднимает скелета из трупа рядом. 50 маны, 15 с.","left":maxf(0,u.ability-game.time),"total":15.0,"passive":false})
			3:
				if t[5]>0: out.append({"name":"Поднятие скелета","desc":"Поднимает скелета-воина из трупа. 50 маны, 15 с.","left":maxf(0,u.ability-game.time),"total":15.0,"passive":false})
				if t[6]>0: out.append({"name":"Вампирическая аура","desc":"Пассивно: вампиризм для ближайших союзников ближнего боя.","left":0.0,"total":0.0,"passive":true})
			4:
				if u.replacement==2: out.append({"name":"Ледяное дыхание","desc":"Пассивно: замораживает здания/войска с шансом.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==5: out.append({"name":"Шипастый удар","desc":"Пассивно: шанс урона и оглушения по сильным целям.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==7: out.append({"name":"Пожирание магии","desc":"Снимает чары и восстанавливает себе здоровье/ману. 12 с.","left":maxf(0,u.perk_ready-game.time),"total":12.0,"passive":false})
			5:
				if t[9]>0: out.append({"name":"Мёртвая плоть","desc":"Пассивно: меньше урона от магии и ослабление атак.","left":0.0,"total":0.0,"passive":true})
				if t[10]>0: out.append({"name":"Облако болезни","desc":"Пассивно: при смерти наносит урон и снижает броню рядом.","left":0.0,"total":0.0,"passive":true})
				if u.replacement==3: out.append({"name":"Мешок костей","desc":"Пассивно: после смерти оставляет 4 трупа.","left":0.0,"total":0.0,"passive":true})
			6:
				out.append({"name":"Скелет-воин","desc":"Пассивно: временный призванный боец.","left":0.0,"total":0.0,"passive":true})
			7:
				out.append({"name":"Скелет-лучник","desc":"Пассивно: временный стрелок.","left":0.0,"total":0.0,"passive":true})
			8:
				if t[12]>=2: out.append({"name":"Ледяная броня","desc":"Даёт ледяную броню союзнику. 45 маны, 6 с.","left":maxf(0,u.ability-game.time),"total":6.0,"passive":false})
				if t[12]>=3: out.append({"name":"Ледяная вспышка","desc":"Урон и замедление по области. 75 маны, 22 с.","left":maxf(0,u.ultimate-game.time),"total":22.0,"passive":false})
			9:
				out.append({"name":"Ледяная скорбь","desc":"Линейный урон перед героем. 40 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Восстание мёртвых","desc":"На 6 уровне: призывает скелетов. 30 маны.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			10:
				out.append({"name":"Тишина","desc":"Запрещает магию врагам рядом. 95 маны, 36 с.","left":maxf(0,u.ability-game.time),"total":36.0,"passive":false})
				out.append({"name":"Ярость","desc":"На 6 уровне: ускоряет атаки.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			11:
				out.append({"name":"Морозная вспышка","desc":"Урон и замедление по области. 75 маны, 30 с.","left":maxf(0,u.ability-game.time),"total":30.0,"passive":false})
				out.append({"name":"Ледяная тюрьма","desc":"На 6 уровне: оглушает обычных врагов.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
			12:
				out.append({"name":"Подземный удар","desc":"Урон и оглушение перед героем. 10 маны, 20 с.","left":maxf(0,u.ability-game.time),"total":20.0,"passive":false})
				out.append({"name":"Кокон","desc":"На 6 уровне: оглушает врагов в области. 30 маны.","left":maxf(0,u.ultimate-game.time),"total":60.0,"passive":u.level<6})
	if not out.is_empty():
		# show common passive auras as info when present
		pass
	return out

func statuses_of(u:B.Piece) -> Array:
	var out := []
	if u.building: return out
	if u.shield>game.time: out.append({"name":"Щит","desc":"Почти неуязвим к урону.","left":u.shield-game.time,"good":true})
	if u.frenzy>game.time: out.append({"name":"Ярость","desc":"Атака ускорена.","left":u.frenzy-game.time,"good":true})
	if u.ice>game.time: out.append({"name":"Лёд","desc":"Ледяная броня: +4 брони.","left":u.ice-game.time,"good":true})
	if u.guard>0: out.append({"name":"Броня +%d" % u.guard,"desc":"Броня усилена аурой/эффектом.","left":0.0,"good":true})
	if u.renewal>0: out.append({"name":"Реген %d" % u.renewal,"desc":"Восстанавливает здоровье каждую секунду.","left":0.0,"good":true})
	if u.vampirism>0: out.append({"name":"Вампиризм","desc":"Возвращает часть урона здоровьем.","left":0.0,"good":true})
	if u.web>game.time: out.append({"name":"Паутина","desc":"Не может двигаться.","left":u.web-game.time,"good":false})
	if u.stun>game.time: out.append({"name":"Оглушение","desc":"Не может действовать.","left":u.stun-game.time,"good":false})
	if u.silence>game.time: out.append({"name":"Безмолвие","desc":"Не может использовать способности.","left":u.silence-game.time,"good":false})
	if u.chill>game.time: out.append({"name":"Замедление","desc":"Скорость снижена.","left":u.chill-game.time,"good":false})
	if u.polymorph>game.time: out.append({"name":"Полиморф","desc":"Превращён и обезврежен.","left":u.polymorph-game.time,"good":false})
	if u.burn_until>game.time: out.append({"name":"Горение","desc":"Получает периодический урон.","left":u.burn_until-game.time,"good":false})
	if u.exposure_end>game.time: out.append({"name":"Броня -%d" % u.exposed,"desc":"Броня снижена огненными стрелами.","left":u.exposure_end-game.time,"good":false})
	if u.armor_curse>game.time: out.append({"name":"Проклятие","desc":"Броня снижена.","left":u.armor_curse-game.time,"good":false})
	if u.blind>game.time: out.append({"name":"Сотрясение","desc":"Цель промахивается (25%).","left":u.blind-game.time,"good":false})
	return out

func draw_skills(u:B.Piece,x:float,y:float):
	var skills := skills_of(u)
	var statuses := statuses_of(u)
	if skills.is_empty() and statuses.is_empty(): return
	var px := x
	for st in statuses:
		var sw := 86
		var sr := Rect2(px,y-18,sw,18)
		var sc := JADE if st.good else RED
		box(sr,Color("1a2a30") if st.good else Color("301d1d"),sc.darkened(0.35))
		var text:String = st.name
		if st.left>0.05: text += " %d" % ceili(st.left)
		label(px+4,y-5,text,11,sc,-1,true)
		if sr.has_point(cursor):
			var sstatus := "Действует" if st.left<=0.05 else "Осталось: %d с" % ceili(st.left)
			tip=[st.name,sstatus,st.desc,""]
		px += sw+4
		if px>740: break
	px = x
	var shown := 0
	for sk in skills:
		var w := 118
		var r := Rect2(px,y,w,34)
		var cd_left:float = sk.left
		var total:float = sk.total
		var ready:bool = sk.passive or cd_left<=0.05
		var shade := Color("1f3138") if ready else Color("171f28")
		if r.has_point(cursor): shade=shade.lightened(0.08)
		box(r,shade,GOLD if r.has_point(cursor) else (JADE if ready else EDGE))
		var name:String=sk.name
		label(px+6,y+14,name,12,IVORY if ready else DIM,-1,true)
		if sk.passive:
			label(px+6,y+28,"пассивно",11,JADE)
		elif cd_left>0.05:
			var ratio := clampf(1.0-cd_left/maxf(total,0.001),0.0,1.0)
			bar(Vector2(px+5,y+24),w-10,4,ratio,BLUE)
			label(px+6,y+28,"%d с" % ceili(cd_left),11,GOLD)
		else:
			bar(Vector2(px+5,y+24),w-10,4,1.0,GOLD)
			label(px+6,y+28,"готово",11,JADE)
		if r.has_point(cursor):
			var sstatus := "Пассивная способность" if sk.passive else ("Готово" if cd_left<=0.05 else "Перезарядка: %d с" % ceili(cd_left))
			tip=[sk.name,sstatus,sk.desc,""]
		px += w+8
		shown += 1
		if shown>=4 or px>740: break

func tooltip():
	box(Rect2(911,461,505,183),Color("0c161dfb"),BRONZE)
	label(932,493,tip[0],20,IVORY,-1,true)
	label(1220,492,tip[1],17,GOLD,172)
	paragraph(932,524,462,tip[2],16,DIM)
	label(932,624,"Доступно" if tip[3]=="" else tip[3],16,JADE if tip[3]=="" else RED,-1,true)

func overlay():
	draw_rect(Rect2(0,0,1440,900),Color(0.015,0.027,0.05,0.74))
	box(Rect2(282,163,876,574),PANEL,BRONZE)
	box(Rect2(290,171,860,558),PANEL,EDGE)
	var title:String={"pause":"Пауза","help":"Как играть","bonus":"Стартовый бонус","score":"Сводка боя","aura":"Выбор ауры базы","end":"Победа" if game.winner==local_side else "Поражение"}[menu]
	label(300,238,title,35,GOLD,840,true)
	draw_line(Vector2(340,263),Vector2(1100,263),EDGE,1)
	if menu=="bonus":
		var names:Array = race_data(me.race).BONUS
		label(342,319,names[me.bonus],27,JADE,-1,true)
		paragraph(342,361,758,me.bonus_description(),20,IVORY)
		button(Rect2(530,646,380,51),"Продолжить","resume",0,true)
	elif menu=="aura":
		paragraph(342,305,758,"База достигла II уровня. Выберите одну из 3 аур. Выбор постоянный.",18,IVORY)
		var auras:Array = race_data(me.race).AURAS
		for i in range(auras.size()):
			var a:Dictionary = auras[i]
			var y:float = 360.0 + i*95
			button(Rect2(340,y,760,78),str(a.name),"aura_pick",i,false,20)
			paragraph(360,y+44,720,str(a.desc),15,DIM)
	elif menu=="pause":
		button(Rect2(515,301,410,56),"Продолжить","resume",0,true,19)
		button(Rect2(515,370,410,56),"Как играть","help")
		button(Rect2(515,439,410,56),"Статистика","score")
		if net_in_match:
			button(Rect2(515,508,410,56),"Покинуть матч","leave")
			button(Rect2(515,577,410,56),"Звук: "+("вкл." if sound_on else "выкл."),"sound")
			label(515,672,"Матч не ставится на паузу, пока вы в меню",14,DIM,410)
		else:
			button(Rect2(515,508,410,56),"Начать заново","restart")
			button(Rect2(515,577,410,56),"Выйти из игры","leave")
			button(Rect2(515,646,410,46),"Звук: "+("вкл." if sound_on else "выкл."),"sound")
	elif menu=="help":
		var rows := [
			["Цель","Уничтожьте три вражеские базы. Ваша база — один из четырёх углов карты. Фланги идут через угловые форты, центр — к противоположной базе."],
			["Начало","Золото приходит за убийства и каждые 10 с. Волны выходят сами. Улучшение военного здания до II уровня стоит 1000."],
			["Развитие","1 — база, 2–4 — военные здания, 5 — смена башни. Для героя нужны база и военное здание II уровня."],
			["Управление","ЛКМ — выбор. Выделите своё здание и кликните по вражескому герою, чтобы заманить его к выбранному зданию. Shift+ЛКМ — осмотреть героя. ПКМ — отмена цели или сдвиг камеры."],
			["Клавиши","QWER / ASDF / ZXCV — команды. T — скорость, Tab — счёт, пробел — меню паузы, F11 — полный экран. Backspace — отменить последний заказ."]
		]
		for i in rows.size():
			label(325,307+i*65,rows[i][0],17,JADE,-1,true)
			paragraph(472,307+i*65,627,rows[i][1],16,IVORY)
		button(Rect2(530,646,380,51),"Продолжить","resume",0,true)
	else:
		label(300,304,"Время матча   "+R.clock(game.time),18,DIM,840)
		var cols := [333,492,620,730,864,1012]
		for j in cols.size():
			label(cols[j],361,["База","Золото","Убито","Потери","Постройки","Нанято"][j],16,GOLD)
		for i in 4:
			var s := game.teams[i]
			var row := [R.TEAMS[i]+("  •  Вы" if i==local_side else ""),s.total,s.kills,s.deaths,s.razed,s.purchases]
			for j in cols.size():
				label(cols[j],407+i*49,str(row[j]),18,COLORS[i] if s.alive else DIM)
			label(cols[0],426+i*49,("Лордерон" if s.human else ("Орда" if s.orc else "Нежить")),13,DIM)
			if not s.alive: draw_line(Vector2(331,401+i*49),Vector2(449,401+i*49),RED,2)
		if menu=="end":
			if net_in_match:
				button(Rect2(367,627,327,55),"В лобби","rematch",0,true,19)
				button(Rect2(739,627,327,55),"Выйти в меню","leave")
			else:
				button(Rect2(367,627,327,55),"Новый матч","restart",0,true,19)
				button(Rect2(739,627,327,55),"Выйти","leave")
		else: button(Rect2(530,627,380,55),"Продолжить","resume",0,true)
