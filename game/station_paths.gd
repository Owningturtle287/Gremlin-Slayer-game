extends RefCounted

# Rasterise the station's solid geometry once. Enemy steering only needs a
# short visible waypoint, so paths can be refreshed at staggered intervals.
const CELL := 0.32
var grid := AStarGrid2D.new()


func _init() -> void:
	grid.region = Rect2i(-75, -285, 151, 302)
	grid.cell_size = Vector2.ONE * CELL
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for y in range(grid.region.position.y, grid.region.end.y):
		for x in range(grid.region.position.x, grid.region.end.x):
			if not inside(Vector2(x, y)*CELL):
				grid.set_point_solid(Vector2i(x, y))


static func inside(p: Vector2) -> bool:
	if p.y > -11.15:
		return absf(p.x) <= 3.56 and p.y < 5.23
	if p.y > -20.9:
		return absf(p.x) <= 9.55
	if p.y > -77.0:
		return absf(p.x) < 23.92
	return absf(p.x) < 7.92 and p.y > -90.92


func mark(pos: Vector3, size: Vector3, yaw: float) -> void:
	if pos.y - size.y * 0.5 > 0.78 or pos.y + size.y * 0.5 < 0.1:
		return
	var origin := Vector2(pos.x, pos.z)
	var extent := Vector2(size.x, size.z) * 0.5 + Vector2.ONE * 0.47
	var reach := extent if is_zero_approx(yaw) else Vector2.ONE * extent.length()
	var start := Vector2i(((origin - reach) / CELL).floor()).max(grid.region.position)
	var stop := Vector2i(((origin + reach) / CELL).ceil()).min(grid.region.end)
	for y in range(start.y, stop.y):
		for x in range(start.x, stop.x):
			var cell := Vector2i(x, y)
			var offset := (Vector2(cell) * CELL - origin).rotated(yaw).abs()
			if offset.x <= extent.x and offset.y <= extent.y:
				grid.set_point_solid(cell)


func nearest(pos: Vector3) -> Vector2i:
	var point := Vector2i((Vector2(pos.x, pos.z) / CELL).round())
	for radius in range(5):
		for y in range(-radius, radius + 1):
			for x in range(-radius, radius + 1):
				var candidate := point + Vector2i(x, y)
				if grid.is_in_boundsv(candidate) and not grid.is_point_solid(candidate):
					return candidate
	return Vector2i.ZERO


func walkable(pos: Vector3) -> bool:
	var cell := Vector2i((Vector2(pos.x, pos.z) / CELL).round())
	return grid.is_in_boundsv(cell) and not grid.is_point_solid(cell)


func route(pos: Vector3, target: Vector3) -> PackedVector2Array:
	return grid.get_point_path(nearest(pos), nearest(target))


func clear_to(pos: Vector3, goal: Vector3) -> bool:
	var steps := ceili(pos.distance_to(goal) / (CELL * 0.45))
	for i in range(1, steps + 1):
		if not walkable(pos.lerp(goal, float(i) / steps)):
			return false
	return true


func waypoint(pos: Vector3, target: Vector3) -> Vector3:
	# In the open, let a feint carry through instead of steering back to a
	# neighbouring grid cell on each path refresh. Solids include hull clearance.
	var goal := Vector3(target.x, 0.0, target.z)
	if clear_to(pos,goal):
		return goal
	var path := route(pos, target)
	if path.size() < 4:
		return goal
	# Don't cut diagonal corners on the approach to a turn.
	var step := 1
	while step < mini(5, path.size() - 1) and (path[step] - path[0]).normalized().dot((path[step + 1] - path[step]).normalized()) > 0.99:
		step += 1
	return Vector3(path[step].x, 0.0, path[step].y)
