extends SceneTree

# godot --headless --fixed-fps 60 --script res://tests/survival.gd
const Profile = preload("res://game/flash_profile.gd")
var game: Node
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, reason: String) -> void:
	if not ok:
		failures += 1
		push_error(reason)


func run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.platform = "desktop"
	game.deploy()
	await physics_frame
	var station: Node3D = game.station
	print("Static station parts: ", station.static_parts, " in ", station.batch_count, " batches")
	check(station.batch_count < station.static_parts / 5, "batch static geometry")
	for level in 3:
		station.set_quality(level)
		var shadows := 0
		for lamp in station.key_lights:
			if lamp.shadow_enabled:
				shadows += 1
		check(shadows > 0 and shadows <= station.shadow_budget, "respect the shadow budget")
	var session: Node = game.round_state
	session.rng.seed = 8132
	var first: Node3D = session.living.front()
	first.random.seed = 171
	var original: Vector3 = first.position
	var spawn_left: float = session.until_spawn
	game.change_screen("pause")
	for i in 18:
		await physics_frame
	check(first.position == original and session.until_spawn == spawn_left, "pause freezes the hunt and spawn clock")
	game.resume()
	for frame in 80:
		await physics_frame
	var eye: Transform3D = game.player.camera.global_transform
	session.frame_shot(eye.looking_at(eye.origin + Vector3.RIGHT), eye, null)
	await physics_frame
	check(session.kills == 0 and first.health == 300.0, "an off-axis exposure misses")
	first.position = Vector3(8, 0, -15)
	first.path_delay = 0.0
	var aimed := eye.looking_at(first.focus.global_position)
	var correction := atan(Profile.HIP_DROP * 2.0 * tan(deg_to_rad(game.player.camera.fov) * 0.5))
	session.frame_shot(aimed.rotated_local(Vector3.RIGHT, correction), aimed, null)
	await physics_frame
	check(session.kills == 0 and first.health == 300.0, "junction wall occludes an otherwise aligned subject")
	# Force a route around the blind corner, then let the pack attack freely.
	var saw_windup := false
	var saw_strike := false
	var closest := INF
	for i in 2700:
		await physics_frame
		closest = minf(closest, first.position.distance_to(game.player.position))
		saw_windup = saw_windup or first.windup > 0.5
		saw_strike = saw_strike or first.extension > 0.5
		if session.over:
			break
	check(closest < 1.25 and saw_windup and saw_strike, "a flanking gremlin reaches the player, telegraphs and strikes")
	check(session.health == 0 and game.screen == "defeat" and not game.player.controls_active, "an undefended player can lose")
	game.handle_command("retry")
	await physics_frame
	session = game.round_state
	session.rng.seed = 892
	check(session.kills == 0 and session.health == 100 and session.living.size() == 1, "retry resets the session")
	var player: Node = game.player
	var rig: Node = player.equipment
	var last_interval: float = session.interval()
	var previous := 0
	var max_pack := 0
	var swaps := 0
	# Play the whole round through actual input, motion, reloads, occlusion
	# and the regular spawn clock. Never write the kill count.
	rig.toggle_drive()
	for tick in 24000:
		await physics_frame
		if session.over:
			break
		max_pack = maxi(max_pack, session.living.size())
		if session.kills != previous:
			check(session.kills == previous + 1 and session.interval() < last_interval, "every kill accelerates spawns")
			last_interval = session.interval()
			previous = session.kills
		if rig.remaining == 0 and not rig.reloading:
			game.handle_command("reload")
			swaps += 1
		if rig.reloading or rig.recovery > 0.0:
			continue
		var target: Node3D
		var best := INF
		var origin: Vector3 = player.camera.global_position
		for enemy in session.living:
			if not enemy.exposed():
				continue
			var distance := origin.distance_to(enemy.focus.global_position)
			if distance < best and distance < 23 and session.clear_line(origin, enemy.focus.global_position):
				target = enemy
				best = distance
		if target:
			var dir := origin.direction_to(target.focus.global_position)
			player.heading = atan2(-dir.x, -dir.z)
			player.pitch = asin(dir.y) + atan(Profile.HIP_DROP * 2.0 * tan(deg_to_rad(player.camera.fov) * 0.5))
			game.handle_command("shutter_down")
			game.handle_command("shutter_up")
	print("Round: ", session.kills, " kills, ", rig.exposures_taken, " shots, ", swaps, " swaps, peak ", max_pack)
	check(session.kills == 100 and game.screen == "victory", "victory occurs at the 100th kill")
	check(swaps >= 6 and rig.exposures_taken >= 200, "winning requires multiple card changes")
	check(session.living.is_empty() and not session.active, "no enemies or continued spawning after victory")
	for i in 160:
		await physics_frame
	check(session.dying.is_empty() and session.kills == 100, "the last body burns away after victory")
	game.handle_command("gallery")
	game.handle_command("close_gallery")
	check(game.screen == "victory" and game.interface.result.text.begins_with("100 / 100"), "gallery returns to the final result")
	game.handle_command("main")
	await process_frame
	check(game.player == null and game.round_state == null, "return to main releases session")
	if failures == 0:
		print("Gremlin Slayer survival test passed")
	quit(1 if failures else 0)
