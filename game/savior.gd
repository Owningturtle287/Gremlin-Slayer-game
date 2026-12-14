extends Node3D

const PLAN = preload("res://game/facility.gd")
const BUNDLE = preload("res://game/swaddle.gd")
const REACH := 1.85

var carried := false
var lift_time := 0.0
var sling_drop := 0.0
var baby: Node3D
var route := PackedVector2Array()
var distance := 0.0
var waypoint := Vector3.ZERO
var next_route := 0.0
var last_position := Vector3.INF
var clock := 0.0
var objective: Node3D
var beacon: OmniLight3D
var ring := StandardMaterial3D.new()


func _ready() -> void:
	baby = BUNDLE.new()
	add_child(baby)
	baby.position = PLAN.COT + Vector3.UP * 1.104
	baby.rotation = Vector3(-.50,0,.19)
	objective = Node3D.new()
	add_child(objective)
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.albedo_color = Color("#ffd794")
	var mesh := TorusMesh.new()
	mesh.inner_radius = 1.38
	mesh.outer_radius = 1.425
	mesh.rings = 52
	mesh.ring_segments = 6
	mesh.material = ring
	var halo := MeshInstance3D.new()
	halo.mesh = mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.position.y = .026
	objective.add_child(halo)
	beacon = OmniLight3D.new()
	beacon.light_color = Color("#ffce91")
	beacon.position.y = 1.96
	beacon.omni_range = 3.5
	beacon.light_bake_mode = Light3D.BAKE_DISABLED
	objective.add_child(beacon)
	objective.position = PLAN.COT


func destination() -> Vector3:
	return PLAN.ENTRY if carried else PLAN.PICKUP


func tick(session: Node, delta: float) -> bool:
	var player: CharacterBody3D = session.player
	var here := player.global_position
	clock += delta
	beacon.light_energy = 1.52 + sin(clock*2.3)*.29
	if not carried:
		baby.position.y = 1.104 + .005 * sin(clock*3.7)
		var center := PLAN.COT + Vector3.UP*1.10
		if here.distance_squared_to(PLAN.COT) <= REACH*REACH and session.clear_line(player.camera.global_position, center):
			carried = true
			route.clear()
			# A front sling leaves both hands available. Camera-only meshes
			# stay out of the LCD, saved photographs and world shadow maps.
			baby.reparent(player.camera, false)
			baby.scale = Vector3.ONE * .35
			baby.rotation = Vector3(-.35,-.23,.29)
			for mesh: MeshInstance3D in baby.get_children():
				mesh.layers = 2
				mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sling(player, delta)
			objective.position = PLAN.ENTRY
			beacon.light_color = Color("#80f5d5")
			ring.albedo_color = beacon.light_color
			player.equipment.show_notice("BABY SECURED   /   RETURN TO ENTRY")
			player.equipment.sound.emit("insert")
			session.until_spawn = minf(session.until_spawn, 2.2)
			last_position = Vector3.INF
			next_route = 0.0
	else:
		sling(player, delta)
		if here.distance_to(PLAN.ENTRY) <= 1.43:
			return true
	next_route -= delta
	if next_route <= 0.0 and here.distance_squared_to(last_position) > .05:
		refresh(here, session.station.paths)
	return false


func sling(player: Node, delta: float) -> void:
	var lower: float = maxf(player.equipment.prop.aim_blend, float(player.equipment.reloading))
	lift_time += delta
	sling_drop = lerpf(sling_drop, lower, 1.0 - exp(-18.0 * delta))
	var lift := 1.0 - smoothstep(.0,.46,lift_time)
	var sway: float = sin(player.gait * PI) * player.foot_weight * player.motion
	baby.rotation.z = .29 - .16*lift + .018*sway
	baby.position = Vector3(-.256 + .006*sway, -.238 - sling_drop*.24 - .15*lift
		+ .003*sin(clock*3.7), -.47 - .035*lift)


func refresh(here: Vector3, paths: RefCounted) -> void:
	last_position = here
	# Reuse the untraveled path until the player deviates from it. A turn
	# in the other wing or a change in objective forces a full route.
	var from := Vector2(here.x,here.z)
	var best := -1
	var closest := .72*.72
	for i in mini(18,route.size()):
		var d := route[i].distance_squared_to(from)
		if d < closest:
			closest = d
			best = i
	if best < 0:
		route = paths.route(here, destination())
	elif best > 0:
		route = route.slice(best)
	distance = 0.0
	waypoint = destination()
	for i in range(1,route.size()):
		distance += route[i-1].distance_to(route[i])
	# Do not point through a door jamb or across a cabinet at a bend.
	for i in range(mini(13,route.size()-1),0,-1):
		var goal := Vector3(route[i].x,0,route[i].y)
		if i <= 2 or paths.clear_to(here,goal):
			waypoint = goal
			break
	next_route = .10 if waypoint.distance_to(here) < 2.0 else .22


# Score existing entry points against the next stretch of the actual route.
# An enemy across a solid wall can look close while being a room behind.
func intercept_score(point: Vector3) -> float:
	var xz := Vector2(point.x, point.z)
	var offset := 12.0
	for i in range(21, mini(53, route.size()), 3):
		offset = minf(offset, xz.distance_to(route[i]))
	return -offset * 0.30
