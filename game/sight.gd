extends Control

var point := Vector2.ZERO
var marked := 0.0
var scoped := false


func confirm() -> void:
	marked = 0.18
	queue_redraw()


func refresh(aiming: bool) -> void:
	var center := get_viewport().get_visible_rect().size * 0.5 - global_position
	if scoped != aiming or point != center or marked > 0.0:
		point = center
		scoped = aiming
		marked = maxf(0, marked - get_process_delta_time())
		queue_redraw()


func _draw() -> void:
	if not scoped:
		draw_circle(point, 4.2, Color(0.02, 0.04, 0.05, 0.71), true, -1.0, true)
		draw_circle(point, 2.05, Color(0.92, 0.96, 0.92, 0.91), true, -1.0, true)
	if marked > 0.0:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var gap := 11.0 - 27.0 * marked
			draw_line(point + corner * gap, point + corner * (gap + 5.0), Color(1, 0.68, 0.4, marked * 8.0), 2.0, true)
