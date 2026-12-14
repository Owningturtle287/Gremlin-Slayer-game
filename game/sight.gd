extends Control

const PROFILE = preload("res://game/flash_profile.gd")
var extent := 0.0
var marked := 0.0
var snap := 0.0
var scoped := false


func confirm() -> void:
	marked = 0.18
	queue_redraw()


func refresh(hide_hip: bool, shift: Vector2, pulse := 0.0) -> void:
	var viewport := get_viewport().get_visible_rect().size
	# Move a cached draw list with the optical axis, even when standing still.
	global_position = viewport * 0.5 + shift * viewport.y
	var radius := viewport.y * PROFILE.HIP_HALF
	if snap != pulse or scoped != hide_hip or not is_equal_approx(radius, extent) or marked > 0.0:
		snap = pulse
		extent = radius
		scoped = hide_hip
		marked = maxf(0.0, marked - get_process_delta_time())
		queue_redraw()


func _draw() -> void:
	if scoped:
		return
	var ink := Color(0.96, 0.97, 0.94, 0.94).lerp(Color(1, 0.59, 0.25), marked / 0.18)
	var width := maxf(1.1, extent * PROFILE.STROKE * 2.0)
	var corner := PROFILE.CORNER - 0.21 * snap
	if snap > 0.0:
		draw_arc(Vector2.ZERO, extent * lerpf(0.85, PROFILE.RING, snap), 0, TAU, 48,
			Color(0.68, 0.96, 1.0, snap * 0.8), width, true)
	for outline in [true, false]:
		var color := Color(0.012, 0.017, 0.022, 0.74) if outline else ink
		var line := width + (1.45 if outline else 0.0)
		for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
			var tip := axis * maxf(3.7, extent * PROFILE.PLUS)
			draw_line(-tip, tip, color, line, true)
		# Space the dots far enough apart to survive the smaller radius at 720p.
		var dots := clampi(floori(TAU * PROFILE.RING * extent / 3.6), 16, PROFILE.DOTS)
		for i in dots:
			var dot := Vector2.from_angle(TAU * i / dots) * extent * PROFILE.RING
			draw_circle(dot, line * 0.56, color, true, -1.0, true)
		for direction: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var c := direction * extent
			draw_polyline(PackedVector2Array([c * Vector2(1.0 - corner, 1),
				c, c * Vector2(1, 1.0 - corner)]), color, line, true)
