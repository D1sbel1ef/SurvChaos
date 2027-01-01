extends Node2D

const B = preload("res://battle.gd")
const TILE = 1536
var rand := RandomNumberGenerator.new()
var detail := {}
var active := {}
var visible_tiles := Rect2i()
var ground_details:=Node2D.new()
var road_details:=Node2D.new()
var forest_details:=Node2D.new()

class TileArt extends Node2D:
	var stamps: Array
	var forest: bool

	func _draw():
		var rng := RandomNumberGenerator.new()
		for stamp in stamps:
			rng.seed=stamp[3]
			var p:Vector2=stamp[0]
			var radius:float=stamp[1]
			if forest: tree(p,radius,rng)
			else: blob(p,radius,stamp[2],rng,0.8)

	func blob(p:Vector2,r:float,c:Color,rng:RandomNumberGenerator,stretch:float):
		var points:=PackedVector2Array()
		for i in 12:
			var v:=Vector2.from_angle(i*TAU/12)*r*rng.randf_range(0.82,1.15)
			points.append(p+Vector2(v.x,v.y*stretch))
		draw_colored_polygon(points,c)

	func tree(p:Vector2,r:float,rng:RandomNumberGenerator):
		var tint:=rng.randf_range(0.8,1.22)
		blob(p+Vector2(12,46),r*0.9,Color("071216"),rng,0.6)
		draw_line(p,p+Vector2(0,-95),Color("342e29"),18)
		for layer in 3:
			var q:=p-Vector2(0,r*(0.1+layer*0.6))
			var size:=r*(0.91-0.16*layer)
			var top:=q-Vector2(0,1.5*size)
			var left:=q+Vector2(-size,0.25*size)
			var mid:=q+Vector2(0.08*size,0.53*size)
			var right:=q+Vector2(size,0.25*size)
			draw_colored_polygon([left,top,mid],Color("1c3e38")*(tint+layer*0.08))
			draw_colored_polygon([mid,top,right],Color("102828")*(tint+layer*0.12))
			draw_line(left,top,Color("31574a"),3)

func _ready():
	var ground:=Node2D.new()
	ground.show_behind_parent=true
	ground.draw.connect(func():
		ground.draw_rect(Rect2(-16000,-16000,32000,32000),Color("0c191e"))
		ground.draw_rect(Rect2(-6000,-6000,12000,12000),Color("244338")))
	add_child(ground)
	ground_details.show_behind_parent=true
	add_child(ground_details)
	add_child(road_details)
	add_child(forest_details)
	rand.seed=913
	for i in 2200:
		var p := Vector2(rand.randf_range(-6000,6000),rand.randf_range(-6000,6000))
		store(p,rand.randf_range(60,520),[Color("2b4a39"),Color("284035"),Color("304a38"),Color("203d35")][i%4],0)
	for k in 4:
		var base:Vector2=B.HOMES[k]
		var next:Vector2=B.HOMES[(k+1)%4]
		for path in [[base,base+next,next],[base,Vector2.ZERO]]:
			for i in 140:
				var j:=rand.randi_range(0,path.size()-2)
				var p:Vector2=path[j].lerp(path[j+1],rand.randf())+Vector2.from_angle(rand.randf()*TAU)*rand.randf_range(0,295)
				store(p,rand.randf_range(12,85),Color("736348") if i%2 else Color("544938"),1)
		for i in 900:
			var offset:=Vector2(rand.randf_range(-1530,1530),rand.randf_range(-1040,1040))
			if offset.length_squared()>1390*1390: continue
			store(base+offset,rand.randf_range(8,68),[Color("414740"),Color("303a37"),Color("363c38")][i%3],1)
	for i in 3400:
		var p := Vector2(rand.randf_range(-6310,6310),rand.randf_range(-6310,6310))
		var a := p.abs()
		if p.length_squared()<pow(B.MID_RADIUS+180,2): continue
		if absf(a.x-4928)<520 or absf(a.y-4928)<520: continue
		if minf(a.x,a.y)<615 and maxf(a.x,a.y)<5500: continue
		if a.distance_to(Vector2(2830,2860))<1420: continue
		if a.distance_to(Vector2(0,4928))<1250 or a.distance_to(Vector2(4928,0))<1250: continue
		store(p,rand.randf_range(68,160),Color.WHITE,2)
	for layers in detail.values():
		layers[2].sort_custom(func(a,b):return a[0].y<b[0].y)

func store(p:Vector2,r:float,c:Color,layer:int):
	var key := Vector2i((p/TILE).floor())
	if not detail.has(key): detail[key]=[[],[],[]]
	detail[key][layer].append([p-Vector2(key)*TILE,r,c,rand.randi()])

func show_region(bounds:Rect2):
	# Include artwork that extends past the edge of its own tile.
	var region := bounds.grow(620)
	var first := Vector2i((region.position/TILE).floor())
	var last := Vector2i((region.end/TILE).floor())
	var tiles:=Rect2i(first,last-first+Vector2i.ONE)
	if tiles==visible_tiles: return
	visible_tiles=tiles
	for key in active.keys():
		if key.x<first.x or key.x>last.x or key.y<first.y or key.y>last.y:
			for tile in active[key]:
				tile.hide()
				tile.queue_free()
			active.erase(key)
	var containers:=[ground_details,road_details,forest_details]
	for y in range(first.y,last.y+1):
		for x in range(first.x,last.x+1):
			var key:=Vector2i(x,y)
			if active.has(key) or not detail.has(key): continue
			var layers:= []
			for layer in 3:
				if detail[key][layer].is_empty(): continue
				var tile:=TileArt.new()
				tile.stamps=detail[key][layer]
				tile.forest=layer==2
				tile.position=Vector2(key)*TILE
				containers[layer].add_child(tile)
				layers.append(tile)
			active[key]=layers

func blob(p:Vector2,r:float,c:Color,stretch := 1.0):
	var pts := PackedVector2Array()
	for i in 12:
		var v := Vector2.from_angle(i*TAU/12)*r*rand.randf_range(0.82,1.15)
		pts.append(p+Vector2(v.x,v.y*stretch))
	draw_colored_polygon(pts,c)

func _draw():
	rand.seed=913
	for k in 4:
		var rot := k*PI/2
		var base:Vector2 = B.HOMES[k]
		var corner:Vector2 = base+B.HOMES[(k+1)%4]
		var water := Vector2(2830,-2860).rotated(rot)
		blob(water,1590,Color("243831"))
		blob(water,1420,Color("345a54"))
		blob(water,1280,Color("1a454d"))
		blob(water,1030,Color("193946"))
		for i in 32:
			var q := water+Vector2.from_angle(rand.randf()*TAU)*rand.randf_range(50,1020)
			draw_line(q,q+Vector2(rand.randf_range(45,180),0),Color("39656a"),6)
		for path in [PackedVector2Array([base,corner,B.HOMES[(k+1)%4]]),PackedVector2Array([base,Vector2.ZERO])]:
			for j in 35:
				var p:Vector2 = path[0].lerp(path[1],j/35.0)
				if path.size()==3 and j%2==0:
					blob(path[1].lerp(path[2],j/35.0),515,Color("344c39"))
				blob(p,542,Color("354c39"))
			draw_polyline(path,Color("54503d"),635)
			draw_polyline(path,Color("655740"),480)
		blob(corner,430,Color("555644"))
	for k in 4:
		var rot := k*PI/2
		var base:Vector2 = B.HOMES[k]
		blob(base,1540,Color("273432"),0.84)
		blob(base,1310,Color("383e3b"),0.85)
		for start in B.OFFSETS.slice(1,4):
			var d:Vector2 = start.rotated(rot).normalized()
			for j in 22:
				var q := base+d*(380+j*59)+d.orthogonal()*rand.randf_range(-95,95)
				blob(q,rand.randf_range(46,102),Color("50534a"),0.66)
		for r in [360,410,1020]:
			draw_arc(base,r,0,TAU,90,Color("606451"),7)
		for j in 24:
			var d := Vector2.from_angle(j*TAU/24)
			draw_line(base+d*386,base+d*430,Color("9d9160"),12)
	blob(Vector2.ZERO,B.MID_RADIUS,Color("49493d"))
	for r in [310,376,600,880]:
		draw_arc(Vector2.ZERO,r,0,TAU,84,Color("ab9561"),14)
	for i in 8:
		var d := Vector2.from_angle(TAU*i/8)
		draw_line(d*110,d*560,Color("83714e"),20)
		draw_circle(d*376,38,Color("bdab71"))
