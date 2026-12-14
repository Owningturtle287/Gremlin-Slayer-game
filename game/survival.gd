extends Node

signal finished(won: bool)
signal hurt(direction: float)
signal eliminated

const PROFILE = preload("res://game/flash_profile.gd")
const GREMLIN = preload("res://game/gremlin.gd")
const SAVIOR = preload("res://game/savior.gd")
const GOAL := 100
const DUCT = preload("res://game/duct.gd")

var busy: Array[DUCT] = []
var mission: SAVIOR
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


func begin(subject: CharacterBody3D, level: Node3D, gain: float, rescue := false) -> void:
	player = subject
	station = level
	volume = gain
	player.equipment.exposed.connect(frame_shot)
	if rescue:
		mission = SAVIOR.new()
		add_child(mission)
		mission.refresh(player.global_position, station.paths)
	spawn(station.ducts.front())
	until_spawn = interval()


func _exit_tree() -> void:
	for vent in busy:
		if is_instance_valid(vent):
			vent.reset()
	busy.clear()


func set_active(enabled: bool) -> void:
	active = enabled and not over
	for vent in busy:
		vent.sound.stream_paused = not active
	for enemy in living:
		enemy.set_active(active)
	for enemy in dying:
		enemy.set_active(active or over)


func interval() -> float:
	if mission:
		return rng.randf_range(4.4,7.2) if mission.carried else rng.randf_range(6.2,10.4)
	return lerpf(3.6, 0.52, float(kills) / GOAL)


func spawn(vent: DUCT) -> void:
	if vent.timer < DUCT.RESET:
		return
	vent.reserve(rng.randf_range(.96, 1.04))
	busy.append(vent)
	var enemy := GREMLIN.new()
	enemy.observer = player
	enemy.station = station
	enemy.pack = living
	enemy.intercept = mission != null
	var pressure := (0.62 if mission.carried else 0.32) if mission else float(kills) / GOAL
	enemy.configure(vent.landing, rng.randi(), rng.randf_range(0.65, 0.71), pressure)
	add_child(enemy)
	enemy.set_volume(volume)
	enemy.enter_duct(vent)
	enemy.strike.connect(take_hit.bind(enemy))
	living.append(enemy)
	enemy.set_active(active)


func choose_entry() -> void:
	var best := -INF
	var selected: DUCT
	var intercept := mission != null and rng.randf() < 0.8
	for vent: DUCT in station.ducts:
		if vent.timer < DUCT.RESET:
			continue
		var point := vent.landing
		var distance := point.distance_to(player.global_position)
		if distance < 7.0 or distance > 23.0 or not station.paths.walkable(point):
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
			if mission:
				score = rng.randf() - absf(distance - 12.0) * .09
				if intercept:
					score += mission.intercept_score(point)
			if score > best:
				best = score
				selected = vent
	if selected:
		spawn(selected)
		until_spawn = interval()
	else:
		until_spawn = 0.2


func _physics_process(delta: float) -> void:
	for i in range(dying.size() - 1, -1, -1):
		if dying[i].death_time >= GREMLIN.FALL_TIME:
			dying[i].queue_free()
			dying.remove_at(i)
	if not active:
		return
	for i in range(busy.size()-1, -1, -1):
		var vent := busy[i]
		vent.advance(delta, volume)
		if vent.timer >= DUCT.RESET:
			busy.remove_at(i)
	grace = maxf(0.0, grace - delta)
	for shot in pending:
		resolve(shot)
		if over:
			break
	pending.clear()
	if over:
		return
	if mission and mission.tick(self, delta):
		end(true)
		return
	until_spawn -= delta
	if until_spawn <= 0.0:
		var limit := mini(3 + floori(kills * 0.08), GOAL - kills)
		if mission:
			limit = 4 if mission.carried else 3
		# Drop distant pursuers without awarding a kill. A group several
		# rooms behind should not monopolize the spawn or pathfinding budget.
		for i in range(living.size() - 1, -1, -1):
			var enemy := living[i]
			if enemy.global_position.distance_squared_to(player.global_position) > 30.0 * 30.0:
				living.remove_at(i)
				enemy.queue_free()
		if living.size() < limit:
			choose_entry()
		else:
			until_spawn = 0.45


# Autofocus can confirm a subject but never enlarges the reticle or the damage.
func frame_shot(eye: Transform3D, lens: Transform3D, _tracking: Node3D) -> void:
	if not active:
		return
	var rig: Node = player.equipment
	var aimed: bool = rig.aiming
	var camera: Camera3D = rig.sensor if aimed else player.camera
	var profile := PROFILE.new(lens if aimed else eye, camera.fov, aimed, rig.sight_shift)
	for enemy in living:
		if enemy.exposed():
			profile.sample(enemy)
	pending.append({"origin": eye.origin, "lens": lens.origin, "targets": profile.targets})


func resolve(shot: Dictionary) -> void:
	if shot.origin != shot.lens and not clear_line(shot.origin, shot.lens):
		return
	# Only the nearest visible region can absorb the exposure. Overlapping
	# joints and multiple targets cannot multiply the same flash.
	for candidate in shot.targets:
		var victim: GREMLIN = candidate.enemy
		if not living.has(victim) or not clear_line(shot.origin, candidate.point):
			continue
		if shot.origin != shot.lens and not clear_line(shot.lens, candidate.point):
			continue
		if not victim.receive_flash(candidate.damage, candidate.point):
			return
		living.erase(victim)
		dying.append(victim)
		kills += 1
		player.equipment.confirmation = 0.18
		eliminated.emit()
		if not mission:
			until_spawn = minf(until_spawn, interval())
		if not mission and kills == GOAL:
			end(true)
		return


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
