extends SceneTree

# Exercise movement, walls and pickup in real physics ticks. No teleporting,
# health resets, debug kills or forced objective transitions.
const PLAN = preload("res://game/facility.gd")
const GRAPHICS = preload("res://game/graphics.gd")
const PROFILE = preload("res://game/flash_profile.gd")
var game: Node
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func check_graphics() -> void:
	check(GRAPHICS.classify(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU) == "DEDICATED GPU", "dedicated")
	check(GRAPHICS.classify(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU) == "INTEGRATED GPU", "integrated")
	check(GRAPHICS.classify(RenderingDevice.DEVICE_TYPE_CPU).begins_with("CPU"), "software")
	check(GRAPHICS.classify(RenderingDevice.DEVICE_TYPE_OTHER).ends_with("UNAVAILABLE"), "unknown")
	check(GRAPHICS.sync_mode(true) == DisplayServer.VSYNC_ENABLED, "vsync on")
	check(GRAPHICS.sync_mode(false) == DisplayServer.VSYNC_DISABLED, "vsync off")
	game.handle_command("settings")
	await process_frame
	await process_frame
	var column: Control = game.interface.column
	check(column.size.y <= 570 and root.get_visible_rect().encloses(column.get_global_rect()), "settings fit the base resolution")
	check(game.interface.sync_label.text.contains(GRAPHICS.sync_text()), "show actual sync status")
	game.handle_command("back")


func steer(session: Node) -> void:
	var player: CharacterBody3D = session.player
	var rig: Node = player.equipment
	var origin: Vector3 = player.camera.global_position
	var nearest := 8.5
	var target: Node3D
	for enemy in session.living:
		if not enemy.exposed():
			continue
		var point: Vector3 = enemy.focus.global_position
		var distance := origin.distance_to(point)
		if distance < nearest and session.clear_line(origin, point):
			target = enemy
			nearest = distance
	if rig.remaining == 0:
		game.handle_command("reload")
	if target and not rig.reloading:
		Input.action_release("move_forward")
		var dir := origin.direction_to(target.focus.global_position)
		player.heading = atan2(-dir.x, -dir.z)
		player.pitch = asin(dir.y) + atan(PROFILE.HIP_DROP * 2.0 * tan(deg_to_rad(player.camera.fov) * 0.5))
		if rig.recovery <= 0.0:
			game.handle_command("shutter_down")
			game.handle_command("shutter_up")
	else:
		Input.action_press("move_forward")
		var toward: Vector3 = session.mission.waypoint - player.position
		player.heading = atan2(-toward.x, -toward.z)
		player.pitch = 0.0


func check_doors(station: Node3D) -> void:
	var space := station.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .32
	capsule.height = 1.75
	query.shape = capsule
	var doors := [[Vector3(0,0,-11.1),Vector3.FORWARD], [Vector3(0,0,-20.9),Vector3.FORWARD]]
	for row in PLAN.ROOMS.size() - 1:
		for side in [-1,0]:
			doors.append([PLAN.cross_portal(row,side),Vector3.RIGHT])
		for col in PLAN.GATES[row]:
			doors.append([PLAN.north_portal(row,col),Vector3.FORWARD])
	for door in doors:
		for direction in [-1.0,1.0]:
			var start: Vector3 = door[0] + Vector3.UP*.9 + door[1]*direction*2.5
			query.transform = Transform3D(Basis.IDENTITY,start)
			query.motion = door[1]*direction*-5.0
			check(space.cast_motion(query)[0] > .9999, "blocked passage at " + str(door[0]))


func run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await check_graphics()
	var building: Node = game.station
	await physics_frame
	check_doors(building)
	for vent in building.ducts:
		var entry: Vector3 = vent.landing
		check(building.paths.walkable(entry) and building.paths.route(PLAN.ENTRY, entry).size() > 1,
			"no isolated spawns: " + str(entry))
	game.handle_command("desktop")
	game.handle_command("savior")
	game.countdown_end = 0
	await process_frame
	await process_frame
	await physics_frame
	var session: Node = game.round_state
	var mission: Node = session.mission
	var mini: Control = game.interface.minimap
	check(mini.sheet.get_size() == Vector2(building.paths.grid.region.size), "minimap uses entire nav grid")
	check(mini.get_global_rect().end.x < root.get_visible_rect().end.x, "minimap fits on screen")
	check(mission.baby.get_child(0).mesh.get_surface_count() >= 8, "sculpted swaddle model loaded")
	session.rng.seed = 435
	session.until_spawn = session.interval()
	check(not mission.carried and mission.distance > 115.0, "start at entry with distant nursery")
	check(session.living.size() == 1 and not session.over, "initial encounter")
	var secured := false
	var kills_before := 0
	var ticks := 0
	Input.action_press("sprint")
	for i in 6000:
		await physics_frame
		ticks = i
		if session.over:
			break
		if not secured and mission.carried:
			secured = true
			kills_before = session.kills
			check(mission.baby.get_child(0).layers == 2, "baby stays off LCD when collected")
			check(mini.room == "NURSERY", "HUD tracks the nursery")
			check(PLAN.room(game.player.position) == "NURSERY", "only collect at the cot")
			check(mission.baby.get_parent() == game.player.camera, "carried in sling")
			check(mission.distance > 115.0 and mission.destination() == PLAN.ENTRY, "new return route")
			var time_left: float = session.until_spawn
			game.handle_command("pause")
			for j in 12:
				await physics_frame
			check(session.until_spawn == time_left and mission.carried, "pause preserves mission")
			game.handle_command("resume")
		steer(session)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	print("Savior trip ", ticks, " ticks, ", session.kills, " kills, ", session.health,
		" HP, ", game.screen, " at ", game.player.position)
	check(mini.goal == Vector2(PLAN.ENTRY.x, PLAN.ENTRY.z), "minimap switches to entry")
	check(secured and session.over and game.screen == "victory", "rescue and extract")
	check(game.player.position.distance_to(PLAN.ENTRY) <= 1.45, "win inside entry marker")
	check(kills_before >= 1 and session.kills > kills_before, "encounters on both legs")
	game.handle_command("retry")
	check(game.round_state.mission != null and not game.round_state.mission.carried, "reset rescue on retry")
	game.round_state.end(false)
	check(game.screen == "defeat" and not game.round_state.active, "defeat stops mission")
	game.handle_command("main")
	await process_frame
	check(game.player == null and game.round_state == null, "release rescue on exit")
	game.handle_command("mobile")
	game.handle_command("launch")
	game.countdown_end = 0
	await process_frame
	await process_frame
	await process_frame
	check(not mini.goal.is_finite() and mini.route.is_empty(), "normal survival clears rescue guide")
	check(mini.position.y > 76, "mobile minimap clears Pause")
	check(game.round_state.mission == null and not game.interface.objective.visible, "normal survival after rescue")
	game.handle_command("main")
	await process_frame
	if failures == 0:
		print("Gremlin Slayer Savior test passed")
	quit(1 if failures else 0)
