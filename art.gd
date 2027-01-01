extends Node2D

const INK = Color("0d1219")
const PANEL = Color("141f27")
const EDGE = Color("42525a")
const IVORY = Color("eee9d9")
const GOLD = Color("ecc779")
const DIM = Color("a3b7b9")
const JADE = Color("70ebc2")
const BLUE = Color("79baff")
const RED = Color("fb8c78")
const TEAL = Color("21594f")
const COLORS = [Color("64eac0"),Color("ff745c"),Color("cc95ff"),Color("ffcc56")]
const BRONZE = Color("a58b5e")
const BONE = Color("dbd6bc")
const IRON = Color("485361")
const ROCK = Color("26313e")
var font:Font = ThemeDB.fallback_font
var bold := FontVariation.new()
var anim := 0.0

func label(x:float,y:float,s:String,size:int = 16,c:Color = IVORY,width:float = -1,heavy := false):
	draw_string(bold if heavy else font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_CENTER if width>0 else HORIZONTAL_ALIGNMENT_LEFT,width,size,c)

func paragraph(x:float,y:float,w:float,s:String,size:int = 16,c:Color = DIM):
	draw_multiline_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,w,size,-1,c,TextServer.BREAK_MANDATORY|TextServer.BREAK_WORD_BOUND)

func box(r:Rect2,c:Color = PANEL,border:Color = EDGE):
	draw_rect(r,c)
	draw_rect(r,border,false,1)

func bar(p:Vector2,w:float,h:float,portion:float,c:Color):
	draw_rect(Rect2(p-Vector2.ONE,Vector2(w+2,h+2)),INK)
	draw_rect(Rect2(p,Vector2(w,h)),Color("2e3439"))
	draw_rect(Rect2(p,Vector2(w*clampf(portion,0,1),h)),c)

func poly(coords:Array,c:Color,outline:Color = Color.TRANSPARENT):
	var points := PackedVector2Array()
	for i in range(0,coords.size(),2): points.append(Vector2(coords[i],coords[i+1]))
	draw_colored_polygon(points,c)
	if outline.a>0:
		points.append(points[0])
		draw_polyline(points,outline,1.5,true)

func gem(p:Vector2,r:float,c:Color):
	var x := p.x
	var y := p.y
	poly([x-r,y,x,y-1.4*r,x+r,y,x,y+1.4*r],c,INK)
	poly([x-r,y,x,y-1.4*r,x,y+0.2*r],c.lightened(0.55))
	poly([x+r,y,x,y+1.4*r,x,y+0.2*r],c.darkened(0.48))

func glow(p:Vector2,r:float,c:Color):
	for j in 4:
		draw_circle(p,r*(1.0-0.18*j),Color(c,0.07+0.05*j))
	draw_circle(p,r*0.19,c.lightened(0.7))

func skull(p:Vector2,r:float,c:Color):
	draw_circle(p,r*1.14,INK)
	draw_circle(p,r,BONE)
	draw_rect(Rect2(p+Vector2(-0.56,0.1)*r,Vector2(1.12,1.13)*r),BONE)
	for d in [-1,1]:
		draw_circle(p+Vector2(0.47*d,0.1)*r,r*0.32,INK)
		draw_circle(p+Vector2(0.47*d,0.1)*r,r*0.16,c)
		draw_line(p+Vector2(d*0.2,0.91)*r,p+Vector2(d*0.2,1.24)*r,INK,r*0.12)
	draw_circle(p+Vector2(0,0.57)*r,r*0.15,INK)

func steeple(x:float,y:float,h:float,w:float,c:Color):
	var t := y-h
	poly([x-w,y,x-w*0.72,t+13,x,t,x+w*0.72,t+13,x+w,y,x,y+w*0.52],ROCK,INK)
	poly([x-w,y,x-w*0.72,t+13,x,t,x,y+w*0.52],IRON)
	poly([x-w*1.2,t+16,x,t-14,x+w*1.2,t+16,x,t+22],c.darkened(0.6),INK)
	poly([x-w*1.2,t+16,x,t-14,x,t+22],c.darkened(0.25))
	draw_line(Vector2(x-w,t+16),Vector2(x,t+22),BRONZE,2)
	draw_line(Vector2(x+w,t+16),Vector2(x,t+22),BRONZE,2)
	draw_line(Vector2(x,t-9),Vector2(x,t-21),GOLD,1.8)
	gem(Vector2(x,y-h*0.33),w*0.29,c)

func lordaeron_crest(p:Vector2,r:float,c:Color):
	draw_set_transform(p,0,Vector2.ONE*r)
	poly([-1,-0.8,1,-0.8,0.82,0.45,0,1,-0.82,0.45],c,GOLD)
	draw_line(Vector2(-0.3,-0.42),Vector2(-0.3,0.42),IVORY,r*0.02+0.12)
	draw_line(Vector2(-0.3,0.42),Vector2(0.42,0.42),IVORY,r*0.02+0.12)
	draw_set_transform(Vector2.ZERO)

func building(p:Vector2,k:int,side:int,scale_factor:float,level:int,human:bool=false,race:int=-1):
	if race < 0: race = 1 if human else 0
	draw_set_transform(p,0,Vector2.ONE*scale_factor)
	var c:Color = COLORS[side] if side>=0 else GOLD
	var bob := sin(anim*2.7+p.x)*2.5
	draw_set_transform(p,0,Vector2(1,0.42)*scale_factor)
	draw_circle(Vector2.ZERO,62,Color(0.015,0.04,0.055,0.65))
	draw_arc(Vector2.ZERO,56,0,TAU,32,c.darkened(0.24),2.5)
	draw_set_transform(p,0,Vector2.ONE*scale_factor)
	poly([-54,0,-38,-20,16,-25,54,-8,50,9,10,26,-32,19],ROCK,INK)
	poly([-54,-5,-25,-23,27,-22,54,-9,41,5,7,18,-34,11],IRON,BRONZE)
	if race == 2:
		# Orcish fortress/barracks/tower: spiky wood and red banners.
		var wood := Color("7a4a2a")
		var dark := Color("4a2d1a")
		var banner := Color("b33a2a").lerp(c,0.25)
		var height:float = [74+level*4,48,68][k-13]
		var width:float = [42,36,24][k-13]
		poly([-width,6,-width,-height+10,-width*0.3,-height,width*0.3,-height,width,-height+10,width,6],wood,INK)
		poly([0,6,0,-height,width,-height+10,width,6],dark,INK)
		for i in 3:
			draw_line(Vector2(-width+8+i*width*0.45,-height+18+i*2),Vector2(-width+8+i*width*0.45,0),Color("3a2315"),2)
		# spikes
		for sx in [-width*0.7,0.0,width*0.7]:
			poly([sx-6,-height+8,sx,-height-18,sx+6,-height+8],BONE,INK)
		# banner
		poly([width-2,-height+12,width+22,-height+18,width+18,-height+34,width-2,-height+26],banner,INK)
		draw_line(Vector2(width-2,-height+8),Vector2(width-2,2),BONE,3)
		# door
		poly([-12,6,-12,-14,-6,-22,6,-22,12,-14,12,6],INK,BRONZE)
		gem(Vector2(0,-height*0.45),width*0.22,c)
		if k==13:
			draw_line(Vector2(-width-10,-20),Vector2(-width-10,-height+5),BONE,3)
			poly([-width-18,-height+10,-width-10,-height-8,-width-2,-height+10],banner,INK)
	elif race == 1:
		var height:float = [78+level*4,50,73][k-13]
		var width:float = [43,38,23][k-13]
		var stone := Color("cebfa0")
		var roof := Color("355883").lerp(c,0.28)
		poly([-width,5,-width,-height,width,-height,width,5],stone,INK)
		poly([0,5,0,-height,width,-height,width,5],Color("9b927f"),INK)
		for row in range(1,5):
			var wall_y:float = -height+row*height/5
			draw_line(Vector2(-width,wall_y),Vector2(width,wall_y),Color("897d69"),1)
		for i in 3:
			draw_rect(Rect2(-width+i*width*0.78,-height-9,width*0.44,13),stone)
		draw_rect(Rect2(-10,-height+16,20,25),c)
		draw_polyline([Vector2(-4,-height+22),Vector2(-4,-height+34),Vector2(5,-height+34)],GOLD,3)
		poly([-12,6,-12,-11,-7,-20,7,-20,12,-11,12,6],INK,BRONZE)
		match k:
			13:
				for d in [-1,1]:
					var x:float=d*39
					draw_rect(Rect2(x-8,-66,16,67),stone)
					poly([x-13,-65,x,-91,x+13,-65],roof,GOLD)
				draw_line(Vector2(0,-height-8),Vector2(0,-height-23),GOLD,2)
				poly([1,-height-23,20,-height-20,14,-height-14,1,-height-15],c)
			14:
				poly([-width-5,-height,-12,-height-18,width+6,-height],roof,GOLD)
			15:
				poly([-width-5,-height,0,-height-17,width+5,-height],roof,GOLD)
	elif k==13:
		for i in [-1,1]: steeple(i*33,-10,49+level*5,12,c)
		steeple(0,-11,78+level*4,20,c)
		poly([-35,4,-28,-31,0,-55,28,-31,35,4,0,17],ROCK,BRONZE)
		poly([-32,-22,0,-61,32,-22,0,-36],c.darkened(0.3),INK)
		poly([-18,10,-16,-15,0,-34,16,-15,18,10,0,17],INK,BRONZE)
		for d in [-1,1]:
			steeple(d*44,6,36,9,c)
			draw_line(Vector2(d*13,8),Vector2(d*10,-15),c,2)
			glow(Vector2(d*16,11+bob),12,c)
		skull(Vector2(0,-27),10,c)
		glow(Vector2(0,-5+bob),19,c)
	elif k==14:
		poly([-38,-34,-6,-54,36,-42,36,1,-1,16,-38,3],ROCK,INK)
		poly([-38,-34,-6,-54,-6,-4,-38,3],IRON)
		poly([-49,-22,-12,-72,40,-54,49,-18,0,-4],c.darkened(0.62),INK)
		poly([-49,-22,-12,-72,0,-4],c.darkened(0.31),BRONZE)
		poly([-26,5,-26,-19,-12,-36,3,-12,3,14],INK,BRONZE)
		for d in [-1,1]: steeple(36*d,2,30+level*3,8,c)
		for i in level: gem(Vector2(7+i*8,-23-i*2),3.7,GOLD)
		skull(Vector2(-12,-38),9,c)
		glow(Vector2(-12,-7),16,c)
	else:
		for d in [-1,1]:
			poly([d*49,4,d*30,-24,d*40,-65,d*17,-44,d*16,7],ROCK,BRONZE)
			poly([d*43,1,d*30,-24,d*40,-65,d*24,-28],IRON)
		poly([-30,5,-16,-34,0,-45,16,-34,30,5,0,17],ROCK,INK)
		poly([-30,5,0,-45,0,17],IRON)
		gem(Vector2(0,-10),9,c)
		glow(Vector2(0,-52+bob),33,c)
		gem(Vector2(0,-52+bob),16,c)
		draw_arc(Vector2(0,-52+bob),24,anim,anim+4.9,24,GOLD,2)
	draw_set_transform(Vector2.ZERO)

func lordaeron_soldier(p:Vector2,k:int,side:int,z:float,facing:float,flying:bool,replacement:int):
	var c:Color=COLORS[side]
	var steel:=Color("c2d0db")
	var blue:=Color("355883").lerp(c,0.38)
	draw_set_transform(p,0,Vector2(z,z*0.45))
	draw_circle(Vector2.ZERO,15,Color(0,0,0,0.5))
	if k>=9: draw_arc(Vector2.ZERO,18,0,TAU,24,GOLD,2)
	var lift:=9.0 if flying else 0.0
	draw_set_transform(p+Vector2(0,(sin(anim*7+p.x)*1.25-lift)*z),0,Vector2(z*facing,z))
	match k:
		5,12:
			poly([-17,-1,-15,-19,16,-19,18,-1],Color("6b4935"),INK)
			for i in [-1,1]:
				draw_circle(Vector2(i*11,0),6,INK)
				draw_circle(Vector2(i*11,0),3,GOLD)
			if k==5:
				draw_line(Vector2(-10,-10),Vector2(16,-29),steel,4)
				draw_arc(Vector2(16,-29),5,0,PI,10,GOLD,3)
			else:
				poly([-14,-18,-12,-39,12,-39,15,-18],blue,GOLD)
				draw_line(Vector2(-14,-39),Vector2(17,-39),steel,3)
		2,4,8,11:
			if flying:
				for d in [-1,1]:
					poly([0,-10,d*14,-22,d*26,-16,d*16,-11,d*7,-6],steel,blue)
			poly([-13,1,-6,-22,5,-22,12,1,1,-4],blue,GOLD)
			poly([-8,-20,0,-34,9,-20],blue,GOLD)
			draw_circle(Vector2(0,-19),4,Color("d6ba90"))
			draw_line(Vector2(14,0),Vector2(14,-30),GOLD,2)
			gem(Vector2(14,-31),5,BLUE)
		_:
			if k in [3,10]:
				poly([-16,2,-14,-13,13,-13,20,-2,14,3],Color("755542"),INK)
			poly([-12,0,-9,-18,9,-18,12,0,1,-5],blue,INK)
			poly([-9,-16,-7,-25,6,-25,10,-16],steel,INK)
			draw_line(Vector2(-4,-18),Vector2(7,-18),INK,2)
			if k in [1,7]:
				draw_arc(Vector2(9,-12),10,-PI/2,PI/2,12,GOLD,2)
				draw_line(Vector2(10,-22),Vector2(10,-2),steel,1)
				if replacement==2: draw_line(Vector2(4,-12),Vector2(22,-12),steel,2)
			else:
				poly([-13,-14,-2,-14,-3,-5,-8,0,-13,-5],c,GOLD)
				draw_line(Vector2(8,-5),Vector2(23,-32 if replacement==1 else -23),steel,3)
				if replacement==1: poly([19,-29,25,-36,25,-26],GOLD)
	draw_set_transform(Vector2.ZERO)

func orc_soldier(p:Vector2,k:int,side:int,z:float,facing:float,flying:bool,replacement:int):
	var c:Color=COLORS[side]
	var skin:=Color("7ea35a")
	var armor:=Color("6a4a2f")
	draw_set_transform(p,0,Vector2(z,z*0.45))
	draw_circle(Vector2.ZERO,15,Color(0,0,0,0.5))
	if k>=9: draw_arc(Vector2.ZERO,18,0,TAU,24,GOLD,2)
	var bob := sin(anim*6+floorf(p.x/10))*1.6
	var lift:=9.0 if flying else 0.0
	draw_set_transform(p+Vector2(0,(bob-lift)*z),0,Vector2(z*facing,z))
	if flying:
		for d in [-1,1]:
			poly([0,-10,d*10,-20,d*24,-14+bob*2,d*12,-6],Color("8d6a4f"),INK)
	if k==5 or k==12:
		poly([-18,-2,-16,-18,17,-18,20,-2],Color("6b4935"),INK)
		for i in [-1,1]:
			draw_circle(Vector2(i*12,0),6,INK)
			draw_circle(Vector2(i*12,0),3,GOLD)
		poly([-12,-18,-8,-34,10,-34,14,-18],armor,INK)
	else:
		poly([-12,0,-9,-18,9,-18,12,0,0,-4],armor,INK)
		poly([-9,-17,2,-24,12,-16,6,-9,-4,-10],c.darkened(0.25),INK)
		# shoulders
		poly([-14,-18,-8,-28,-4,-16],Color("8b5a3a"),INK)
		poly([14,-18,8,-28,4,-16],Color("8b5a3a"),INK)
		# head
		draw_circle(Vector2(1,-24),6,skin)
		# tusks
		draw_line(Vector2(-2,-20),Vector2(-5,-16),BONE,2)
		draw_line(Vector2(4,-20),Vector2(7,-16),BONE,2)
		# weapon
		if k in [1,9,11] or replacement==9:
			draw_line(Vector2(10,-5),Vector2(24,-28),BONE,3)
		elif k==2 or replacement in [4,10]:
			draw_line(Vector2(14,0),Vector2(14,-30),BRONZE,3)
			gem(Vector2(14,-32),5,BLUE)
		elif k==3:
			draw_line(Vector2(9,-4),Vector2(24,-20),IRON,4)
			poly([18,-22,28,-24,24,-14],IRON,INK)
		else:
			draw_line(Vector2(8,-6),Vector2(22,-24),IRON,4)
	if k>=9:
		poly([-6,-28,-10,-36,-2,-32,2,-40,6,-32,12,-35,8,-28],GOLD,INK)
	draw_set_transform(Vector2.ZERO)

func soldier(p:Vector2,k:int,side:int,z:float,facing:float,human:bool,flying:bool,replacement:int=0,race:int=-1):
	if race < 0: race = 1 if human else 0
	if race == 1:
		lordaeron_soldier(p,k,side,z,facing,flying,replacement)
		return
	if race == 2:
		orc_soldier(p,k,side,z,facing,flying,replacement)
		return
	var c:Color = COLORS[side]
	var hero := k>=9
	var bone := k>=6 and k<=8
	draw_set_transform(p,0,Vector2(z,z*0.43))
	draw_circle(Vector2.ZERO,15,Color(0,0,0,0.5))
	if hero: draw_arc(Vector2.ZERO,18,0,TAU,24,GOLD,2)
	var bob := sin(anim*6+floorf(p.x/10))*1.6
	draw_set_transform(p+Vector2(0,bob*z),0,Vector2(z*facing,z))
	if flying:
		draw_set_transform(p+Vector2(0,(-12+bob)*z),0,Vector2(z*facing,z))
		for d in [-1,1]:
			poly([0,-14,d*12,-28,d*28,-31+bob*3,d*20,-8,d*11,-14,d*10,-5],c.darkened(0.4),INK)
	if k==1:
		for i in 3:
			for d in [-1,1]:
				draw_polyline([Vector2(0,-11),Vector2(d*(16-i*3),-16+i*4),Vector2(d*(20-i*3),1+i*2)],INK,3)
	var cloak := k in [2,8,10,11]
	if hero: poly([-6,-23,-22,4,-6,-2,4,3,11,-17],c.darkened(0.4),GOLD)
	poly([-13,0,-9,-18,2,-25,11,-18,12,0,0,-4],c.darkened(0.34),INK)
	poly([-9,-17,2,-25,12,-16,6,-9,-4,-10],c)
	if cloak:
		draw_line(Vector2(14,0),Vector2(14,-31),BRONZE,3)
		gem(Vector2(14,-32),5,c if k!=11 else BLUE)
		poly([-10,-19,0,-35,11,-19,4,-13,-5,-13],ROCK,c)
	elif k in [3,5,9,12]:
		draw_line(Vector2(8,-7),Vector2(21,-31),BONE,4)
		poly([13,-31,23,-34,28,-21,18,-25],IRON,INK)
	elif k in [0,6,7]:
		draw_line(Vector2(6,-13),Vector2(17,-18),BONE,3)
	if bone or hero: skull(Vector2(2,-20),7,c)
	else:
		draw_circle(Vector2(2,-19),7,INK)
		draw_circle(Vector2(2,-20),5,IRON)
		draw_line(Vector2(2,-20),Vector2(8,-20),c.lightened(0.4),2)
	if hero:
		poly([-7,-25,-10,-35,-3,-30,1,-38,5,-30,12,-34,10,-25],GOLD,INK)
	draw_set_transform(Vector2.ZERO)
