extends SceneTree

# Replay individual approaches on the real station floor with fixed seeds.
const Gremlin = preload("res://game/gremlin.gd")
const DT := 1.0 / 60.0
var failures := 0
var game: Node
var paces := {}
var moves := {}
var attacks := {}
var peak := 0.0
var lateral := 0.0
var contacts := 0
var hit_count := 0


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
		var hand := gremlin.hands[0].global_position
		if gremlin.state == Gremlin.State.HUNT:
			peak = maxf(peak, gremlin.ground_speed)
			lateral = maxf(lateral, absf(gremlin.position.x))
			moves[gremlin.maneuver] = true
			if gremlin.on_hands > 0.9 and gremlin.legs[0].palm.progress == 1.0:
				if hand.distance_to(previous) < 0.001 and hand.y < 0.20:
					contacts += 1
		elif gremlin.state == Gremlin.State.COIL and not ready:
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
	gremlin._physics_process(DT)
	check(gremlin.velocity.is_zero_approx() and not gremlin.focus.is_in_group("photo_focus_targets"), "fallen gremlin remained active")
	var start := gremlin.head.global_position
	for tick in 24:
		gremlin._physics_process(DT)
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
	check(attacks.size() == 2, "missing leap or swipe")
	if not failures:
		print("Gremlin motion test passed")
	quit(1 if failures else 0)
