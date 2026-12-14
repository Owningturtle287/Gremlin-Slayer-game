extends Control

# Top-down slice of the same clearance grid the pursuers use. Furniture,
# doors and walls are baked once per station, without a third scene pass.
const PLAN = preload("res://game/facility.gd")
const FONT = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const MINT := Color("#8df7d8")
const GOLD := Color("#ffbc75")
const SCALE := 5.6
const MAP := Rect2(1, 27, 178, 130)
var sheet: ImageTexture
var cell_size := 0.0
var origin := Vector2.ZERO
var here := Vector2.ZERO
var direction := Vector2.UP
var room := ""
var route := PackedVector2Array()
var goal := Vector2.INF
var cooldown := 0.0


func build(paths: RefCounted) -> void:
	var grid: AStarGrid2D = paths.grid
	var area := grid.region
	cell_size = paths.CELL
	origin = (Vector2(area.position) - Vector2.ONE * .5) * cell_size
	var bitmap := Image.create(area.size.x, area.size.y, false, Image.FORMAT_RGBA8)
	bitmap.fill(Color.TRANSPARENT)
	var neighbors := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	for y in area.size.y:
		for x in area.size.x:
			var cell := area.position + Vector2i(x,y)
			if grid.is_point_solid(cell):
				continue
			var edge := false
			for offset: Vector2i in neighbors:
				if not grid.is_in_boundsv(cell + offset) or grid.is_point_solid(cell + offset):
					edge = true
					break
			bitmap.set_pixel(x, y, Color("#85b4b5") if edge else Color("#294447"))
	sheet = ImageTexture.create_from_image(bitmap)


func track(session: Node, delta: float) -> void:
	cooldown -= delta
	if cooldown > 0.0:
		return
	cooldown = .04
	var pos: Vector3 = session.player.global_position
	here = Vector2(pos.x, pos.z)
	direction = Vector2.UP.rotated(-session.player.heading)
	room = PLAN.room(pos)
	route.clear()
	goal = Vector2.INF
	if session.mission:
		var dest: Vector3 = session.mission.destination()
		goal = Vector2(dest.x, dest.z)
		for i in range(0, session.mission.route.size(), 3):
			var point: Vector2 = session.mission.route[i]
			var pixel := MAP.get_center() + (point - here) * SCALE
			if not MAP.grow(-2).has_point(pixel):
				break
			route.append(pixel)
	queue_redraw()


func _draw() -> void:
	if not sheet:
		return
	var center := MAP.get_center()
	draw_rect(Rect2(Vector2.ZERO,size),Color("#061214d9"))
	var sheet_rect := Rect2(center + (origin - here) * SCALE, sheet.get_size() * cell_size * SCALE)
	var dest := MAP.intersection(sheet_rect)
	var source := Rect2((dest.position - sheet_rect.position) / (cell_size * SCALE), dest.size / (cell_size * SCALE))
	draw_texture_rect_region(sheet,dest,source)
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var half_span := axis.dot(MAP.size) * .5
		var lateral := Vector2(axis.y,axis.x)
		var offset := fposmod(-here.dot(lateral) * SCALE, 5.0*SCALE)
		for i in range(-4,4):
			var p := center + lateral * (offset + i*5*SCALE)
			if MAP.has_point(p):
				draw_line(p-axis*half_span, p+axis*half_span, Color("#a2dcd61a"))
	if route.size() > 1:
		draw_polyline(route, GOLD, 1.7, true)
	if goal.is_finite():
		var pin := center + (goal-here) * SCALE
		if MAP.grow(-7).has_point(pin):
			draw_circle(pin,6.0,GOLD,false,1.5,true)
			draw_circle(pin,2.0,GOLD)
	var side := direction.orthogonal()
	draw_colored_polygon(PackedVector2Array([center,center+direction*30+side*19,
		center+direction*30-side*19]), Color("#87fff038"))
	draw_circle(center,8,Color("#061516"))
	draw_colored_polygon(PackedVector2Array([center+direction*9,center-direction*6+side*6,
		center-direction*3,center-direction*6-side*6]), MINT)
	draw_rect(Rect2(Vector2.ZERO,size), Color("#82bcb79c"), false, 1)
	draw_string(FONT,Vector2(9,19),room,HORIZONTAL_ALIGNMENT_LEFT,133,16,Color("#e4f3eb"))
	draw_string(FONT,Vector2(147,19),"N ↑",HORIZONTAL_ALIGNMENT_LEFT,-1,15,MINT)
