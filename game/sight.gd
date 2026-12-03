extends Control

var point := Vector2.ZERO


func refresh(aiming: bool) -> void:
	visible = not aiming
	if visible:
		point = get_viewport().get_visible_rect().size * 0.5 - global_position
		queue_redraw()


func _draw() -> void:
	draw_circle(point, 4.2, Color(0.02, 0.04, 0.05, 0.71), true, -1.0, true)
	draw_circle(point, 2.05, Color(0.92, 0.96, 0.92, 0.91), true, -1.0, true)
