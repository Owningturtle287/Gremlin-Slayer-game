extends RefCounted

# All distances are in half-squares. Both displays measure size by image height.
const HIP_HALF := 0.048
const HIP_DROP := 0.06
const LCD_HALF := 0.23
const PLUS := 0.080
const STROKE := 0.008
const RING := 0.392
const DOTS := 48
const CORNER := 0.44
const TORSO := 1.0
const HEAD := 1.5
const LIMB := 0.5


# Brackets pinch and a ring opens on each actual exposure. The animation
# finishes before the next shot, even in continuous drive.
static func snap(age: float, continuous: bool) -> float:
	var t := clampf(age / (0.098 if continuous else 0.175), 0.0, 1.0)
	return (1.0 - smoothstep(0.13, 1.0, t)) * (0.6 + 0.4 * smoothstep(0.0, 0.13, t))


static func power(offset: Vector2) -> float:
	var p := offset.abs()
	var edge := maxf(p.x, p.y)
	if edge > 1.0:
		return 0.0
	if edge <= PLUS and minf(p.x, p.y) <= STROKE:
		return 100.0
	var r := p.length()
	if r <= RING:
		var cross_edge := r * minf(PLUS / edge, STROKE / maxf(0.000001, minf(p.x, p.y)))
		return lerpf(99.0, 75.0, (r - cross_edge) / (RING - cross_edge))
	# Continue along the same ray to the actual square, including its corners.
	return lerpf(74.0, 1.0, (r - RING) / (r / edge - RING))


static func configure_lcd(material: ShaderMaterial) -> void:
	material.set_shader_parameter("half_extent", LCD_HALF)
	material.set_shader_parameter("plus_size", PLUS)
	material.set_shader_parameter("stroke", STROKE)
	material.set_shader_parameter("ring", RING)
	material.set_shader_parameter("dots", float(DOTS))
	material.set_shader_parameter("corner", CORNER)


# Snapshot the animated landmarks at shutter time. The rendering and physics
# callbacks can be a frame apart, especially during a leap or quick turn.
var view: Transform3D
var scale_factor: float
var origin_shift: Vector2
var targets: Array[Dictionary] = []
var scores: Array[float] = []
var cone: Vector2


func _init(transform: Transform3D, fov: float, aimed: bool, shift: Vector2) -> void:
	view = transform.affine_inverse()
	var half_size := LCD_HALF if aimed else HIP_HALF
	scale_factor = 1.0 / (2.0 * half_size * tan(deg_to_rad(fov) * 0.5))
	origin_shift = Vector2.ZERO if aimed else shift / half_size
	cone = (origin_shift.abs() + Vector2.ONE) / scale_factor


func sample(enemy: CharacterBody3D) -> void:
	# A conservative sphere around the moving pelvis includes the fingers
	# and feet at full extension. Reject distant misses before sampling joints.
	const REACH := 1.5
	var hip: Vector3 = enemy.pelvis.global_position
	var center := view * hip
	var far_depth := REACH - center.z
	if far_depth <= 0.05 or -center.z - REACH > 25.0:
		return
	if absf(center.x) > REACH + cone.x * far_depth or absf(center.y) > REACH + cone.y * far_depth:
		return
	var sternum: Vector3 = enemy.chest.to_global(Vector3(0, 0.19, 0.07))
	var face: Vector3 = enemy.focus.global_position
	segment(enemy, face, enemy.head.to_global(Vector3(0, 0.08, 0.09)), HEAD)
	segment(enemy, sternum, hip, TORSO)
	for i in 2:
		var shoulder: Vector3 = enemy.arms[i].global_position
		var elbow: Vector3 = enemy.forearms[i].global_position
		var wrist: Vector3 = enemy.hands[i].global_position
		var thigh: Vector3 = enemy.legs[i].thigh.global_position
		var knee: Vector3 = enemy.legs[i].shin.global_position
		var heel: Vector3 = enemy.legs[i].foot.global_position
		segment(enemy, sternum, shoulder.lerp(sternum, 0.18), TORSO)
		segment(enemy, shoulder, elbow, LIMB)
		segment(enemy, elbow, wrist, LIMB)
		segment(enemy, wrist, enemy.hands[i].to_global(Vector3(0, -0.17, 0.076)), LIMB)
		segment(enemy, thigh, knee, LIMB)
		segment(enemy, knee, heel, LIMB)
		segment(enemy, heel, enemy.legs[i].foot.to_global(Vector3(0, -0.04, 0.18)), LIMB)


func segment(enemy: CharacterBody3D, a: Vector3, b: Vector3, multiplier: float) -> void:
	var start := view * a
	var end := view * b
	if maxf(start.z, end.z) >= -0.05 or minf(start.z, end.z) < -25.0:
		return
	var u := Vector2(start.x, -start.y) * (scale_factor / -start.z) - origin_shift
	var v := Vector2(end.x, -end.y) * (scale_factor / -end.z) - origin_shift
	var span := v - u
	# Clip to the square before finding the nearest point. A segment can
	# graze a corner even when both endpoints lie outside the brackets.
	var lo := 0.0
	var hi := 1.0
	if maxf(maxf(absf(u.x), absf(u.y)), maxf(absf(v.x), absf(v.y))) > 1.0:
		for axis in 2:
			if absf(span[axis]) < 0.000001:
				if absf(u[axis]) > 1.0:
					return
				continue
			var near := (-1.0 - u[axis]) / span[axis]
			var far := (1.0 - u[axis]) / span[axis]
			lo = maxf(lo, minf(near, far))
			hi = minf(hi, maxf(near, far))
			if lo > hi:
				return
	var t := clampf(-u.dot(span) / maxf(span.length_squared(), 1.0e-12), lo, hi)
	var p := (u + t * span).clamp(Vector2(-1, -1), Vector2.ONE)
	# Perspective-correct interpolation recovers the point for wall checks and smoke.
	var world_t := t * start.z / lerpf(end.z, start.z, t)
	var depth := -lerpf(start.z, end.z, world_t)
	# Keep a short numeric index ordered as we go. Avoid script callbacks
	# and dictionary lookups for every comparison during rapid exposures.
	var score := p.length_squared() + depth * 0.00000001
	var at := scores.bsearch(score, false)
	scores.insert(at, score)
	targets.insert(at, {"enemy": enemy, "point": a.lerp(b, world_t), "damage": power(p) * multiplier})
