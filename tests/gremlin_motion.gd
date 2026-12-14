extends SceneTree

# Replay individual approaches on the real station floor with fixed seeds.
const Gremlin = preload("res://game/gremlin.gd")
const DT := 1.0 / 60.0
var failures := 0
var game: Node
var paces := {}
var moves := {}
var attacks := {}
var falls := {}
var peak := 0.0
var lateral := 0.0
var contacts := 0
var hit_count := 0
var raised_ears := false
var tucked_ears := false
var checked_hands := 0


# Measure the actual distal claw vertices in hand space. A wrist-only test
# would miss a flipped claw in a regenerated model.
func claw_tip(hand: Node3D) -> Vector3:
	var mesh := (hand.get_child(0) as MeshInstance3D).mesh
	var tips := Vector3.ZERO
	var count := 0
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface).resource_name != "Gremlin Enamel":
			continue
		for point: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			if point.y < -0.21:
				tips += point
				count += 1
	check(count > 0, "missing claw tips on " + hand.name)
	return tips / maxi(1, count)


func check_pose(enemy: Gremlin, tips: Array[Vector3]) -> void:
	for i in 2:
		var ear := enemy.ears[i]
		var fold := enemy.ear_meshes[i].get_blend_shape_value(enemy.fold_index[i])
		check(ear.rotation.is_finite() and fold >= 0.0 and fold <= 1.0, "invalid ear pose")
		if enemy.state == Gremlin.State.HUNT and enemy.maneuver == Gremlin.Move.CHECK:
			if ear.rotation.z * enemy.legs[i].side > 0.32 and fold < 0.25:
				raised_ears = true
		var direction := enemy.global_basis.inverse() * enemy.hands[i].global_basis * tips[i].normalized()
		if enemy.state == Gremlin.State.COIL and enemy.windup > 0.90:
			check(direction.y < -0.85 and absf(direction.x) < 0.35, "claws twisted during windup")
			checked_hands += 1
		if enemy.state == Gremlin.State.STRIKE and enemy.leap and enemy.extension > 0.95:
			check(direction.z > 0.85, "claws failed to reach forward on leap")
			if ear.rotation.y * enemy.legs[i].side > 0.55 and fold > 0.75:
				tucked_ears = true


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func approach(variation: int, dodge: bool) -> void:
	var gremlin := Gremlin.new()
	gremlin.observer = game.player
	gremlin.station = game.station
	gremlin.pack = []
	gremlin.configure(Vector3(0, 0, -6.5), variation, 0.68, 0.0)
	game.round_state.add_child(gremlin)
	gremlin.set_physics_process(false)
	var tips: Array[Vector3] = [claw_tip(gremlin.hands[0]), claw_tip(gremlin.hands[1])]
	check(tips[0].distance_to(tips[1] * Vector3(-1, 1, 1)) < 0.006, "claws are not mirrored")
	gremlin.strike.connect(func(_damage: int) -> void: hit_count += 1)
	hit_count = 0
	paces[gremlin.pace] = true
	var origin: Vector3 = game.player.position
	var locked := Vector3.ZERO
	var ready := false
	var previous := gremlin.hands[0].global_position
	var recovered := false
	for tick in 540:
		gremlin._physics_process(DT)
		check_pose(gremlin, tips)
		var hand := gremlin.hands[0].global_position
		if gremlin.state == Gremlin.State.HUNT:
			peak = maxf(peak, gremlin.ground_speed)
			lateral = maxf(lateral, absf(gremlin.position.x))
			moves[gremlin.maneuver] = true
			if gremlin.on_hands > 0.9 and gremlin.legs[0].palm.progress == 1.0:
				if hand.distance_to(previous) < 0.001 and hand.y < 0.20:
					contacts += 1
		elif gremlin.state == Gremlin.State.COIL and not ready:
			var cues := Gremlin.VOICES.LEAPS if gremlin.leap else Gremlin.VOICES.SWIPES
			check(gremlin.voice.stream in cues, "attack windup plays its own vocalization")
			check(gremlin.voice.pitch_scale <= 1.0, "attack does not speed up the voice")
			locked = gremlin.attack_axis
			ready = true
			if dodge:
				game.player.position.x += 1.9
		elif gremlin.state == Gremlin.State.STRIKE:
			attacks[gremlin.leap] = true
			check(ready and locked.is_equal_approx(gremlin.attack_axis), "attack changed course after windup")
		elif gremlin.state == Gremlin.State.RECOVER:
			recovered = true
			break
		if not hand.is_finite() or not gremlin.head.global_position.is_finite():
			check(false, "non-finite pose for seed %d" % variation)
			break
		previous = hand
	check(recovered, "stalled chase for seed %d" % variation)
	check(hit_count == (0 if dodge else 1), "unexpected strike count for seed %d" % variation)
	game.player.position = origin
	gremlin.collapse()
	falls[gremlin.fall_style] = true
	gremlin._physics_process(DT)
	check(gremlin.velocity.is_zero_approx() and not gremlin.focus.is_in_group("photo_focus_targets"), "fallen gremlin remained active")
	var start := gremlin.head.global_position
	for tick in 24:
		gremlin._physics_process(DT)
		for leg in gremlin.legs:
			check(leg.foot.global_position.y >= -.005, "fall ankle below floor for seed %d" % variation)
	check(gremlin.landed, "impact event failed to trigger")
	check(gremlin.head.global_position.is_finite() and gremlin.head.global_position.y < start.y - 0.2,
		"collapse failed to bring the head down")
	check(hit_count == (0 if dodge else 1), "a fallen gremlin continued attacking")
	gremlin.free()


func run() -> void:
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.platform = "desktop"
	game.deploy()
	game.round_state.set_active(false)
	await physics_frame
	for variation in range(1, 33):
		approach(variation, false)
	approach(4, true)
	approach(6, true)
	print("Paces ", paces.size(), ", maneuvers ", moves.size(), ", attack types ", attacks.size(),
		", top chase speed %.2f m/s, lateral travel %.2f m, planted wrist frames %d" % [peak, lateral, contacts])
	check(paces.size() == 3 and moves.size() == 4, "missing approach variation")
	check(peak > 4.2 and peak < 4.86 and lateral > 0.60, "missing burst or sidestep")
	check(contacts > 30, "hands failed to support a bound")
	check(checked_hands > 0, "windup not exercised")
	check(raised_ears and tucked_ears, "ears did not respond to listening and leaping")
	check(falls.size() == 3, "missing collapse variation")
	check(attacks.size() == 2, "missing leap or swipe")
	if not failures:
		print("Gremlin motion test passed")
	quit(1 if failures else 0)
