extends Node

signal finished(won: bool)
signal hurt(direction: float)
signal eliminated

const GREMLIN = preload("res://game/gremlin.gd")
const GOAL := 100
const OPENING := Vector3(0.0, 0.0, -10.8)
const ENTRIES := [
	Vector3(-1.1, 0, 4.2), Vector3(1.1, 0, 4.2),
	Vector3(-1.4, 0, -9.9), Vector3(1.4, 0, -9.9),
	Vector3(-8.6, 0, -16.4), Vector3(8.6, 0, -16.4),
	Vector3(-1.0, 0, -19.9), Vector3(1.0, 0, -19.9),
	Vector3(-1.0, 0, -4.7), Vector3(1.0, 0, -4.7)
]

var player: CharacterBody3D
var station: Node3D
var living: Array[GREMLIN] = []
var dying: Array[GREMLIN] = []
var kills := 0
var health := 100
var grace := 0.0
var until_spawn := 0.0
var volume := 1.0
var active := false
var over := false
var rng := RandomNumberGenerator.new()
var pending: Array[Dictionary] = []


func begin(subject: CharacterBody3D, level: Node3D, gain: float) -> void:
	player = subject
	station = level
	volume = gain
	player.equipment.exposed.connect(frame_shot)
	spawn(OPENING)
	until_spawn = interval()


func set_active(enabled: bool) -> void:
	active = enabled and not over
	for enemy in living:
		enemy.set_active(active)
	for enemy in dying:
		enemy.set_active(active)


func interval() -> float:
	return lerpf(3.6, 0.52, float(kills) / GOAL)


func spawn(point: Vector3) -> void:
	var enemy := GREMLIN.new()
	enemy.observer = player
	enemy.station = station
	enemy.pack = living
	enemy.configure(point, rng.randi(), rng.randf_range(0.65, 0.71), float(kills) / GOAL)
	add_child(enemy)
	enemy.set_volume(volume)
	enemy.strike.connect(take_hit.bind(enemy))
	living.append(enemy)
	enemy.set_active(active)


func choose_entry() -> void:
	var best := -INF
	var selected := Vector3.ZERO
	for point: Vector3 in ENTRIES:
		var distance := point.distance_to(player.global_position)
		if distance < 7.0:
			continue
		var free := true
		for enemy in living:
			if enemy.global_position.distance_squared_to(point) < 1.7:
				free = false
				break
		if free:
			# Favour the forward arc early. Later, allow more flanking entries.
			var facing: float = -player.camera.global_basis.z.dot(player.global_position.direction_to(point))
			var score := rng.randf() + facing * lerpf(0.85, 0.12, float(kills) / GOAL)
			if score > best:
				best = score
				selected = point
	if best > -INF:
		spawn(selected)
		until_spawn = interval()
	else:
		until_spawn = 0.2


func _physics_process(delta: float) -> void:
	if not active:
		return
	grace = maxf(0.0, grace - delta)
	for shot in pending:
		resolve(shot)
		if over:
			break
	pending.clear()
	if over:
		return
	until_spawn -= delta
	var limit := 3 + floori(kills * 0.08)
	if until_spawn <= 0.0 and living.size() < mini(limit, GOAL - kills):
		choose_entry()
	for i in range(dying.size() - 1, -1, -1):
		if dying[i].death_time >= GREMLIN.FALL_TIME:
			dying[i].queue_free()
			dying.remove_at(i)


# Freeze the aim and target points on the exposure frame. Query the physics
# space on the next tick, after the sensor has rendered the living subject.
func frame_shot(eye: Transform3D, lens: Transform3D, tracking: Node3D) -> void:
	if not active:
		return
	var candidates: Array[Dictionary] = []
	for enemy in living:
		var target: Vector3 = enemy.focus.global_position
		var chest: Vector3 = enemy.chest.to_global(Vector3(0, 0.19, 0.07))
		var best := INF
		var point := Vector3.ZERO
		for sample: Vector3 in [target, chest, enemy.pelvis.global_position]:
			var relative := sample - eye.origin
			var depth := -eye.basis.z.dot(relative)
			if depth <= 0.05 or depth > 25.0:
				continue
			var error := (relative + eye.basis.z * depth).length()
			var radius := 0.24 + depth * (0.041 if player.mobile_mode else 0.024)
			if tracking == enemy.focus:
				radius += depth * 0.05
			if error > radius:
				continue
			var score := error / radius + depth * 0.022
			if score < best:
				best = score
				point = sample
		if best < INF:
			candidates.append({"enemy": enemy, "point": point, "score": best})
	pending.append({"origin": eye.origin, "lens": lens.origin, "targets": candidates})


func resolve(shot: Dictionary) -> void:
	var best := INF
	var victim: GREMLIN
	for candidate in shot.targets:
		if candidate.score >= best or not living.has(candidate.enemy):
			continue
		if not clear_line(shot.origin, candidate.point) or not clear_line(shot.origin, shot.lens):
			continue
		if not clear_line(shot.lens, candidate.point):
			continue
		victim = candidate.enemy
		best = candidate.score
	if not victim:
		return
	living.erase(victim)
	dying.append(victim)
	victim.collapse()
	kills += 1
	eliminated.emit()
	until_spawn = minf(until_spawn, interval())
	if kills == GOAL:
		end(true)


func clear_line(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, [player.get_rid()])
	return player.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func take_hit(damage: int, enemy: GREMLIN) -> void:
	if not active or grace > 0.0 or not living.has(enemy):
		return
	if not clear_line(enemy.focus.global_position, player.global_position + Vector3.UP * 0.91):
		return
	grace = 0.72
	health = maxi(0, health - damage)
	var side: float = player.camera.global_basis.x.dot(player.global_position.direction_to(enemy.global_position))
	hurt.emit(side)
	if health == 0:
		end(false)


func end(won: bool) -> void:
	over = true
	set_active(false)
	finished.emit(won)
