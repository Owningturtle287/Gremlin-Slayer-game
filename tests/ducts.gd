extends SceneTree

const GREMLIN = preload("res://game/gremlin.gd")
const DUCT = preload("res://game/duct.gd")
const PLAN = preload("res://game/facility.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, reason: String) -> void:
	if not condition:
		failures += 1
		push_error(reason)


func run() -> void:
	var game := load("res://game/main.tscn").instantiate() as Node
	root.add_child(game)
	await process_frame
	game.platform = "desktop"
	game.deploy()
	await physics_frame
	var session: Node = game.round_state
	var vents: Array = game.station.ducts
	var overhead := 0
	var wall: DUCT
	var space: PhysicsDirectSpaceState3D = game.station.get_world_3d().direct_space_state
	var cast := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = .31
	cast.shape = sphere
	cast.collision_mask = 1
	cast.exclude = [game.player.get_rid()]
	for vent: DUCT in vents:
		if vent.overhead:
			overhead += 1
		elif not wall:
			wall = vent
		var target := vent.landing
		check(game.station.paths.walkable(target) and game.station.paths.route(PLAN.ENTRY,target).size() > 1,
			"no isolated landing at " + str(target))
		var start := vent.position + vent.outward * DUCT.DEPTH
		cast.transform = Transform3D(Basis.IDENTITY, start)
		cast.motion = target + Vector3.UP*.36 - start
		check(space.intersect_shape(cast,1).is_empty() and space.cast_motion(cast)[0] > .999,
			"no obstructions from the mouth to the landing at " + str(target))
	check(overhead >= 15 and vents.size()-overhead >= 10, "both mounting styles cover the facility")
	var first: GREMLIN = session.living.front()
	var ceiling := first.duct
	check(ceiling.overhead and not first.exposed() and not first.model.visible, "hidden opening encounter")
	var view: Transform3D = game.player.camera.global_transform.looking_at(first.focus.global_position)
	session.frame_shot(view,view,null)
	check(session.pending.back().targets.is_empty(), "closed grilles block sampling")
	check(not first.receive_flash(300.0,first.focus.global_position) and first.health == 300.0,
		"no damage behind a closed grille")
	session.spawn(ceiling)
	check(session.living.size() == 1, "an occupied vent cannot release a second gremlin")
	session.spawn(wall)
	var second: GREMLIN = session.living.back()
	var start := second.position
	for frame in 18:
		await physics_frame
	check(ceiling.doors[0].rotation.y < -.5 and ceiling.doors[1].rotation.y > .5,
		"both halves swing out")
	check(ceiling.sound.stream == DUCT.OPEN and ceiling.sound.bus == &"Station", "spatial opening cue")
	check(second.model.visible and not second.exposed(), "the grille reveals the gremlin before release")
	var time := ceiling.timer
	var position := first.position
	game.change_screen("pause")
	for frame in 10:
		await physics_frame
	check(ceiling.timer == time and first.position == position, "pause freezes both pose and hardware")
	game.resume()
	for frame in 25:
		await physics_frame
	check(first.exposed() and second.exposed() and first.position.y > 1.0, "airborne targets can be flashed")
	check((second.position - start).dot(wall.outward) > .8, "wall jumper travels into the room")
	check(first.state == GREMLIN.State.EMERGE and second.state == GREMLIN.State.EMERGE, "no attacks before landing")
	var head := first.focus.global_position
	var eye: Vector3 = game.player.camera.global_position
	session.resolve({"origin":eye, "lens":eye, "targets":[{"enemy":first,"damage":300.0,"point":head}]})
	check(session.kills == 1 and first.state == GREMLIN.State.FALL, "airborne kill counts exactly once")
	check(head.distance_to(first.focus.global_position) < .005, "no teleport on midair ignition")
	for frame in 30:
		await physics_frame
	check(second.state == GREMLIN.State.HUNT and second.touched_down and second.position.y == 0.0,
		"wall entry lands before pursuit begins")
	for frame in 22:
		await physics_frame
	check(first.landed and first.pelvis.global_position.y < .32, "airborne kill finishes on the floor")
	check(ceiling.sound.stream == DUCT.SHUT and is_zero_approx(ceiling.doors[0].rotation.y),
		"grille closes even after an airborne kill")
	session.spawn(ceiling)
	check(session.living.size() == 1, "cooldown applies after the doors close")
	game.clear_session()
	check(ceiling.timer == DUCT.RESET and wall.timer == DUCT.RESET, "leaving releases all vents")
	game.deploy()
	check(game.round_state.living.front().duct == ceiling, "retry starts a fresh drop")
	game.clear_session()
	await process_frame
	print("Ducts checked: ", overhead, " overhead, ", vents.size()-overhead, " wall, failures ", failures)
	quit(1 if failures else 0)
