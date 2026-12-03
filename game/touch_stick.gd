extends Control

signal double_tapped

var value := Vector2.ZERO
var finger := -1
var visual := Vector2.ZERO
var tap_to_aim := false
var touch_begin := Vector2.ZERO
var touch_time := 0
var last_tap := -1000
var dragged := false
var center := Vector2.ZERO
var reach := 49.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process_input(false)


func set_enabled(enabled: bool) -> void:
	set_process_input(enabled)
	if not enabled:
		finger = -1
		last_tap = -1000
		value = Vector2.ZERO
		visual = Vector2.ZERO
		queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and finger == -1 and get_global_rect().has_point(event.position):
			finger = event.index
			touch_begin = event.position
			touch_time = Time.get_ticks_msec()
			dragged = false
			if not tap_to_aim:
				update_value(event.position - global_position - size * 0.5)
			get_viewport().set_input_as_handled()
		elif finger == event.index and (not event.pressed or event.canceled):
			finger = -1
			value = Vector2.ZERO
			if tap_to_aim:
				check_tap(event)
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == finger:
		dragged = dragged or event.position.distance_squared_to(touch_begin) > 144.0
		if tap_to_aim:
			if dragged:
				update_value(event.position - touch_begin)
		else:
			update_value(event.position - global_position - size * 0.5)
		get_viewport().set_input_as_handled()


func check_tap(event: InputEventScreenTouch) -> void:
	var now := Time.get_ticks_msec()
	if event.canceled or dragged or not get_global_rect().has_point(event.position) or now - touch_time > 290:
		last_tap = -1000
		return
	if now - last_tap <= 390:
		last_tap = -1000
		double_tapped.emit()
	else:
		last_tap = now


func _process(delta: float) -> void:
	var next := visual.lerp(value, 1.0 - exp(-21.0 * delta))
	if next.distance_squared_to(visual) > 0.000001:
		visual = next
		queue_redraw()


func _draw() -> void:
	center = size * 0.5
	draw_circle(center, reach + 7.0, Color(0.04, 0.07, 0.08, 0.51), true, -1.0, true)
	draw_arc(center, reach + 7.0, 0, TAU, 60, Color(0.76, 0.85, 0.84, 0.55), 1.5, true)
	draw_arc(center, reach + 2.0, -2.79, -0.35, 24, Color(0.94, 0.64, 0.41, 0.62), 1.5, true)
	draw_circle(center + visual * reach, 22.5, Color(0.66, 0.75, 0.75, 0.43), true, -1.0, true)
	draw_arc(center + visual * reach, 22.5, 0, TAU, 35, Color(0.83, 0.9, 0.88, 0.83), 1.5, true)


func update_value(offset: Vector2) -> void:
	var normalized := (offset / reach).limit_length()
	var magnitude := normalized.length()
	value = normalized.normalized() * smoothstep(0.12, 1.0, magnitude)
	queue_redraw()
