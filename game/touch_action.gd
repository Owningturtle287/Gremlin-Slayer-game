extends Button

var finger := -1


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	set_process_input(false)


func set_active(active: bool) -> void:
	set_process_input(active)
	if not active and finger != -1:
		finger = -1
		set_pressed_no_signal(false)
		button_up.emit()


func _input(event: InputEvent) -> void:
	if event is not InputEventScreenTouch:
		return
	if event.pressed and finger == -1 and get_global_rect().has_point(event.position):
		finger = event.index
		set_pressed_no_signal(true)
		button_down.emit()
		get_viewport().set_input_as_handled()
	elif event.index == finger and (not event.pressed or event.canceled):
		finger = -1
		set_pressed_no_signal(false)
		button_up.emit()
		if not event.canceled and get_global_rect().has_point(event.position):
			pressed.emit()
		get_viewport().set_input_as_handled()
