extends SceneTree

# Integrate one diffuse bounce from solid station surfaces. Each voxel gets
# the same spherical Fibonacci sample set, so adjacent probes vary smoothly.
const STATION = preload("res://game/station.gd")
const RAYS := 96
const PATHS = preload("res://game/station_paths.gd")
const COLS := 64
const ROWS := 124
var nearby := {}
var directions: Array[Vector3] = []
var space: PhysicsDirectSpaceState3D
var query := PhysicsRayQueryParameters3D.new()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var station := STATION.new()
	root.add_child(station)
	station.set_process(false)
	if station.static_parts < 1000 or station.key_lights.size() < 40:
		push_error("Incomplete building")
		quit(1)
		return
	await physics_frame
	await physics_frame
	space = station.get_world_3d().direct_space_state
	for node in station.get_children():
		if node is Light3D:
			# Index lights once, so each bounce only visits adjacent fixtures.
			var cell := Vector2i(floori(node.position.x / 8.0), floori(node.position.z / 8.0))
			for x in range(-1,2):
				for z in range(-1,2):
					var id := cell+Vector2i(x,z)
					if not nearby.has(id):
						nearby[id] = []
					nearby[id].append(node)
	for i in RAYS:
		var y := 1.0 - (2.0 * i + 1.0) / RAYS
		var radius := sqrt(1.0 - y * y)
		directions.append(Vector3(cos(i * 2.399963) * radius, y, sin(i * 2.399963) * radius))
	var atlas := Image.create(COLS * 8, ROWS, false, Image.FORMAT_RGB8)
	for layer in 8:
		for row in ROWS:
			for col in COLS:
				var point := Vector3(-25.2 + 0.8 * col, 0.15 + 0.48 * layer, -92.4 + 0.8 * row)
				if not PATHS.inside(Vector2(point.x,point.z)):
					continue
				var radiance := Vector3.ZERO
				for direction in directions:
					query.from = point
					query.to = point + direction * 16.0
					var hit := space.intersect_ray(query)
					if not hit.is_empty():
						radiance += bounce(hit)
				radiance /= RAYS
				# Square root encoding preserves very dim corners in RGB8.
				atlas.set_pixel(col + COLS * layer, row, Color(sqrt(radiance.x), sqrt(radiance.y), sqrt(radiance.z)))
		print("Baked layer ", layer + 1)
	var result := atlas.save_png("res://art/station_bounce.png")
	quit(0 if result == OK else 1)


func bounce(hit: Dictionary) -> Vector3:
	var normal: Vector3 = hit.normal
	var start: Vector3 = hit.position + normal * 0.015
	var albedo: Vector3 = hit.collider.get_meta("diffuse", Vector3(0.1, 0.1, 0.1))
	var incident := Vector3.ZERO
	var cell := Vector2i(floori(start.x/8.0), floori(start.z/8.0))
	for light: Light3D in nearby.get(cell, []):
		var offset := light.position - start
		var range_m := (light as OmniLight3D).omni_range if light is OmniLight3D else (light as SpotLight3D).spot_range
		if offset.length_squared() > range_m * range_m:
			continue
		var distance := maxf(offset.length(), 0.12)
		var axis := offset / distance
		var lambert := normal.dot(axis)
		if lambert <= 0.0:
			continue
		if light is SpotLight3D:
			var cutoff := cos(deg_to_rad((light as SpotLight3D).spot_angle))
			lambert *= smoothstep(cutoff, 1.0, light.basis.z.dot(axis))
			if lambert <= 0.0:
				continue
		query.from = start
		query.to = light.position
		if not space.intersect_ray(query).is_empty():
			continue
		var flux := light.light_color.srgb_to_linear() * light.light_energy
		var falloff := pow(1.0 - pow(distance / range_m, 4.0), 2.0) / (1.0 + distance * distance * 0.24)
		incident += Vector3(flux.r, flux.g, flux.b) * lambert * falloff
	return incident * albedo
