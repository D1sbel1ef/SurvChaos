extends RefCounted

# All ground troops stay inside the corridors shown by terrain.gd. Flying units
# can take a direct route, but still follow the strategic lane assignment.
const H = [Vector2(0,-4928),Vector2(4928,0),Vector2(0,4928),Vector2(-4928,0)]
const WIDTH = 335.0
const GATE = 1230.0

static func path(side:int,lane:int,target:int) -> PackedVector2Array:
	var origin:Vector2 = H[side]
	var destination:Vector2 = H[target]
	if lane == 1:
		return PackedVector2Array([origin,origin.normalized()*(4928-GATE),Vector2.ZERO,destination.normalized()*(4928-GATE),destination])
	var corner:Vector2 = origin+destination
	var inbound:Vector2 = origin+(corner-origin).normalized()*GATE
	var outbound:Vector2 = destination+(corner-destination).normalized()*GATE
	return PackedVector2Array([origin,inbound,corner,outbound,destination])

static func nearest_point(p:Vector2,route:PackedVector2Array,start_segment:int = 0) -> Vector2:
	var best := INF
	var point := p
	for index in range(start_segment,route.size()-1):
		var a:Vector2=route[index]
		var b:Vector2=route[index+1]
		var nearest:=Geometry2D.get_closest_point_to_segment(p,a,b)
		var d:=p.distance_squared_to(nearest)
		if d<best:
			best=d
			point=nearest
	return point

static func constrain(p:Vector2,route:PackedVector2Array,segment:int) -> Vector2:
	var nearest:=nearest_point(p,route,maxi(0,segment-1))
	if p.distance_squared_to(nearest)<=WIDTH*WIDTH: return p
	return nearest.move_toward(p,WIDTH)
