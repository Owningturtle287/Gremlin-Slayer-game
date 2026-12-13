extends SceneTree

# Integrate one diffuse bounce from solid station surfaces. Each voxel gets
# the same spherical Fibonacci sample set, so adjacent probes vary smoothly.
const STATION = preload("res://game/station.gd")
const RAYS := 96
var lights: Array[Light3D] = []
var directions: Array[Vector3] = []
var space: PhysicsDirectSpaceState3D
var query := PhysicsRayQueryParameters3D.new()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var station := STATION.new()
	root.add_child(station)
	station.set_process(false)
	await physics_frame
	await physics_frame
	space = station.get_world_3d().direct_space_state
	for node in station.get_children():
		if node is Light3D:
			lights.append(node)
	for i in RAYS:
		var y := 1.0 - (2.0 * i + 1.0) / RAYS
		var radius := sqrt(1.0 - y * y)
		directions.append(Vector3(cos(i * 2.399963) * radius, y, sin(i * 2.399963) * radius))
	var atlas := Image.create(40 * 8, 54, false, Image.FORMAT_RGB8)
	for layer in 8:
		for row in 54:
			for col in 40:
				var point := Vector3(-9.75 + 0.5 * col, 0.15 + 0.48 * layer, -20.75 + 0.5 * row)
				if point.z > -11.0 and absf(point.x) > 3.6:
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
				atlas.set_pixel(col + 40 * layer, row, Color(sqrt(radiance.x), sqrt(radiance.y), sqrt(radiance.z)))
		print("Baked layer ", layer + 1)
	var result := atlas.save_png("res://art/station_bounce.png")
	quit(0 if result == OK else 1)


func bounce(hit: Dictionary) -> Vector3:
	var normal: Vector3 = hit.normal
	var start: Vector3 = hit.position + normal * 0.015
	var albedo: Vector3 = hit.collider.get_meta("diffuse", Vector3(0.1, 0.1, 0.1))
	var incident := Vector3.ZERO
	for light in lights:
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
