extends Control

const PLAN = preload("res://game/facility.gd")
const FONT = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const INK := Color("#dae9df")
const GOLD := Color("#ffba7e")
const MINT := Color("#8ae2cd")
const WALL := Color("#547174")
const UNIT := 5.1
var position_xz := Vector2(0, 3.15)
var heading := 0.0
var path := PackedVector2Array()
var rescuing := false
var returning := false


func setup(session: Node) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if session:
		var p: Vector3 = session.player.global_position
		position_xz = Vector2(p.x,p.z)
		heading = session.player.heading
		rescuing = session.mission != null
		if rescuing:
			returning = session.mission.carried
			path = session.mission.route


func at(point: Vector2) -> Vector2:
	return Vector2(size.x*.5, 504) + point * UNIT


func room(mid: Vector2, extent: Vector2, text: String, lit: bool) -> void:
	var center := at(mid)
	var box := Rect2(center-extent*UNIT*.5, extent*UNIT)
	draw_rect(box, Color("#355552") if lit else Color("#15272b"))
	draw_rect(box, MINT if lit else WALL, false, 1.5)
	if not text.is_empty():
		draw_string(FONT, center+Vector2(-40,5), text, HORIZONTAL_ALIGNMENT_CENTER,80,13,INK)


func door(spot: Vector2, horizontal: bool) -> void:
	var d := Vector2.RIGHT if horizontal else Vector2.DOWN
	draw_line(at(spot)-d*8,at(spot)+d*8, Color("#16282b"),4)
	draw_line(at(spot)-d*7,at(spot)+d*7,MINT,1)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("#081317e8"))
	draw_rect(Rect2(Vector2.ZERO,size),Color("#476164"),false,1.0)
	draw_string(FONT,Vector2(20,26),"07    /    FACILITY PLAN",HORIZONTAL_ALIGNMENT_LEFT,-1,17,GOLD)
	draw_string(FONT,Vector2(size.x-46,26),"N ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,16,INK)
	for row in PLAN.ROOMS.size():
		for col in range(-1,2):
			var title: String = PLAN.ROOMS[row][col+1]
			if title.is_empty():
				continue
			var c := PLAN.center(col,row)
			var mid := Vector2(c.x,c.z)
			room(mid,Vector2(16,14),title,absf(position_xz.x-c.x)<8 and absf(position_xz.y-c.z)<7)
	room(Vector2(0,-16),Vector2(19.4,10),"RELAY",position_xz.y > -21 and position_xz.y <= -11)
	room(Vector2(0,-3),Vector2(7.3,16),"",position_xz.y > -11)
	door(Vector2(0,-21),true)
	door(Vector2(0,-11),true)
	for row in 4:
		for col in [-1,0]:
			var cross_gate := PLAN.cross_portal(row,col)
			door(Vector2(cross_gate.x,cross_gate.z),false)
		for col in PLAN.GATES[row]:
			var north_gate := PLAN.north_portal(row,col)
			door(Vector2(north_gate.x,north_gate.z),true)
	draw_string(FONT,at(Vector2(5.4,2.5)),"ENTRY",HORIZONTAL_ALIGNMENT_LEFT,-1,14,MINT)
	if rescuing:
		var stroke := PackedVector2Array()
		for i in range(0,path.size(),3):
			stroke.append(at(path[i]))
		if stroke.size() > 1:
			draw_polyline(stroke,Color("#ffa359b0"),2.6,true)
		var goal := at(Vector2(0,PLAN.ENTRY.z if returning else PLAN.COT.z))
		draw_arc(goal,7,0,TAU,24,GOLD,2,true)
		draw_circle(goal,3,GOLD)
	var here := at(position_xz)
	draw_circle(here,8,Color("#051913"))
	draw_circle(here,5,MINT)
	draw_line(here,here+Vector2.UP.rotated(-heading)*14,MINT,3,true)
	draw_string(FONT,Vector2(20,553),"YOU",HORIZONTAL_ALIGNMENT_LEFT,-1,15,MINT)
	if rescuing:
		draw_string(FONT,Vector2(76,553),"RETURN TO ENTRY" if returning else "REACH THE NURSERY",HORIZONTAL_ALIGNMENT_LEFT,-1,15,GOLD)
