extends CanvasLayer

signal command(action: String)
signal menu_press(action: String)
signal preference(key: String, value: Variant)

const BOLD = preload("res://art/fonts/BarlowCondensed-Bold.ttf")
const MEDIUM = preload("res://art/fonts/BarlowCondensed-Medium.ttf")
const MENU_SHADER = preload("res://game/menu_grade.gdshader")
const SIGHT = preload("res://game/sight.gd")
const TOUCH_ACTION = preload("res://game/touch_action.gd")
const TOUCH_STICK = preload("res://game/touch_stick.gd")
const INK := Color("#e3e5db")
const MUTED := Color("#9faeab")
const AMBER := Color("#f0ad78")
const BLACK := Color("#11191a")
const RESOLUTIONS := [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]

var root: Control
var menu: Control
var menu_content: Control
var safe_start := Vector2.ZERO
var safe_end := Vector2.ZERO
var column: VBoxContainer
var hud: Control
var portrait: ColorRect
var fade: ColorRect
var move_stick: Control
var look_stick: Control
var item_status: Label
var compass: Label
var focus_status: Label
var fps: Label
var count: Label
var focused: Button
var content: Label
var tween: Tween
var reticle: Control
var touch_buttons: Array[Button] = []
var drive_button: Button
var photo_view: TextureRect
var photo_status: Label
var result: Label
var score: Label
var pulse: ColorRect
var health_meter: ProgressBar
var damage_tween: Tween


func _ready() -> void:
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	build_hud()
	fade = screen_rect(Color(0, 0, 0, 0))
	root.add_child(fade)
	portrait = screen_rect(Color("#0d171a"))
	portrait.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(portrait)
	var portrait_center := CenterContainer.new()
	portrait.add_child(portrait_center)
	portrait_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait_center.add_child(label("TURN YOUR PHONE TO LANDSCAPE", 32, INK, BOLD))
	portrait.hide()


func show_menu(screen: String, platform: String, prefs: Dictionary, native_mobile: bool, web: bool) -> void:
	remove_menu()
	menu = Control.new()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu)
	root.move_child(menu, root.get_child_count() - 3)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grade := screen_rect(Color.WHITE)
	var effect := ShaderMaterial.new()
	effect.shader = MENU_SHADER
	grade.material = effect
	menu.add_child(grade)
	menu_content = Control.new()
	menu_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(menu_content)
	menu_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply_insets(menu_content)
	var header := label("GREMLIN SLAYER", 19, INK, BOLD)
	place(menu_content, header, Vector2(0, 0), Vector2(58, 25), Vector2(200, 26))
	header.visible = screen != "main"
	var version := str(ProjectSettings.get_setting("application/config/version"))
	place(menu_content, label("V" + version, 19, MUTED), Vector2(1, 0), Vector2(-110, 25), Vector2(72, 28))
	var address := label("RELAY STATION 07", 23, INK, BOLD)
	address.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	place(menu_content, address, Vector2(1, 1), Vector2(-330, -65), Vector2(272, 25))
	var line := label("UNDERGROUND SIGNAL FACILITY", 15, MUTED)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	place(menu_content, line, Vector2(1, 1), Vector2(-330, -42), Vector2(272, 24))
	column = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 10)
	var anchor := Vector2(0, 0.5)
	place(menu_content, column, anchor, Vector2(60, -226), Vector2(435, 0))
	focused = null
	match screen:
		"main":
			kicker("FIRST-PERSON SURVIVAL")
			var word := label("GREMLIN\nSLAYER", 103, INK, BOLD)
			word.add_theme_constant_override("line_spacing", -30)
			word.add_theme_constant_override("outline_size", 4)
			word.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.18))
			column.add_child(word)
			spacer(12)
			button(column, "PLAY", "platform", true)
			button(column, "SETTINGS", "settings")
			button(column, "EXIT GAME", "quit")
		"platform":
			kicker("PLAY")
			title("SELECT PLATFORM")
			spacer(15)
			button(column, "MOBILE MODE", "mobile", native_mobile)
			column.add_child(label("Landscape  /  Twin touch joysticks", 20, MUTED))
			spacer(3)
			button(column, "DESKTOP MODE", "desktop", not native_mobile)
			column.add_child(label("Mouse and keyboard", 20, MUTED))
			spacer(16)
			button(column, "BACK", "main")
		"lobby", "countdown":
			kicker(platform.to_upper() + " MODE")
			title("GAME MODE")
			spacer(18)
			if screen == "lobby":
				button(column, "BASIC SURVIVAL 100", "launch", true)
				column.add_child(label("Line up the + for full flash power.", 22, INK))
				column.add_child(label("Perfect hits   ·   Head 2   /   Chest 3   /   Limbs 6", 20, MUTED))
				column.add_child(label("Rapid flashes in Auto. Adjust in Settings.", 19, AMBER))
				spacer(12)
				button(column, "CHANGE PLATFORM", "platform")
			else:
				column.add_child(label("BASIC SURVIVAL 100", 29, INK, BOLD))
				count = label("10", 110, AMBER, BOLD)
				column.add_child(count)
				column.add_child(label("DEPLOYING TO RELAY STATION 07", 22, MUTED))
				spacer(10)
				button(column, "CANCEL", "lobby")
		"settings":
			kicker("GREMLIN SLAYER")
			title("SETTINGS")
			spacer(8)
			if not native_mobile and not web:
				var values: Array[String] = []
				for resolution in RESOLUTIONS:
					values.append("%d × %d" % [resolution.x, resolution.y])
				options("Window resolution", "resolution", values, prefs.resolution, prefs.window != 0)
				options("Window mode", "window", ["Windowed", "Fullscreen"], prefs.window)
			options("Graphics", "quality", ["Performance", "Balanced", "High"], prefs.quality)
			slider("Look sensitivity", "sensitivity", 0.3, 2.5, prefs.sensitivity)
			slider("Master volume", "volume", 0.0, 1.0, prefs.volume)
			options("Camera motion", "motion", ["Reduced", "Full"], prefs.motion)
			options("Shutter flash", "flash", ["Reduced", "Full"], prefs.flash)
			options("FPS counter", "fps", ["Off", "On"], prefs.fps)
			spacer(6)
			button(column, "BACK", "back")
		"victory", "defeat":
			kicker("BASIC SURVIVAL 100")
			title("YOU SURVIVED" if screen == "victory" else "SIGNAL LOST")
			result = label("", 23, INK, BOLD)
			column.add_child(result)
			spacer(26)
			button(column, "PLAY AGAIN", "retry", true)
			button(column, "PHOTOGRAPHS", "gallery")
			button(column, "MAIN MENU", "main")
		"pause":
			kicker("BASIC SURVIVAL 100")
			title("PAUSED")
			spacer(16)
			button(column, "RESUME", "resume", true)
			button(column, "PHOTOGRAPHS", "gallery")
			button(column, "SETTINGS", "settings")
			button(column, "MAIN MENU", "main")
		"gallery":
			title("PHOTOGRAPHS")
			photo_status = label("", 21, MUTED)
			column.add_child(photo_status)
			spacer(17)
			button(column, "PREVIOUS", "previous_photo")
			button(column, "NEXT", "next_photo")
			button(column, "BACK", "close_gallery")
			photo_view = TextureRect.new()
			photo_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
			photo_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			photo_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			menu_content.add_child(photo_view)
			photo_view.anchor_left = 0.43
			photo_view.anchor_right = 0.95
			photo_view.anchor_top = 0.21
			photo_view.anchor_bottom = 0.84
		"exited":
			kicker("GREMLIN SLAYER")
			title("GAME CLOSED")
			column.add_child(label("You can close this tab.", 23, MUTED))
			spacer(19)
			button(column, "MAIN MENU", "main", true)
	column.modulate.a = 0.0
	var transition := create_tween()
	transition.tween_property(column, "modulate:a", 1.0, 0.18)
	hud.hide()
	set_sticks(false)


func build_hud() -> void:
	hud = Control.new()
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pulse = screen_rect(Color.WHITE)
	var impact := ShaderMaterial.new()
	impact.shader = preload("res://game/impact.gdshader")
	pulse.material = impact
	hud.add_child(pulse)
	score = label("", 24, INK, BOLD)
	score.add_theme_constant_override("outline_size", 4)
	place(hud, score, Vector2.ZERO, Vector2(37, 24), Vector2(245, 33))
	health_meter = ProgressBar.new()
	health_meter.show_percentage = false
	health_meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var track := StyleBoxFlat.new()
	track.bg_color = Color("#11191ac0")
	health_meter.add_theme_stylebox_override("background", track)
	health_meter.add_theme_stylebox_override("fill", StyleBoxFlat.new())
	place(hud, health_meter, Vector2.ZERO, Vector2(37, 61), Vector2(182, 7))
	reset_survival()
	compass = label("N   ·   000°", 20, INK, BOLD)
	compass.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(hud, compass, Vector2(0.5, 0), Vector2(-105, 26), Vector2(210, 28))
	focus_status = label("", 16, MUTED, BOLD)
	focus_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(hud, focus_status, Vector2(0.5, 0), Vector2(-145, 56), Vector2(290, 22))
	fps = label("", 16, MUTED)
	place(hud, fps, Vector2(0, 0), Vector2(37, 82), Vector2(200, 25))
	reticle = SIGHT.new()
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(reticle)
	reticle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	item_status = label("SD  30 / 30   ·   SEMI", 24, INK, BOLD)
	item_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(hud, item_status, Vector2(0.5, 1), Vector2(-185, -75), Vector2(370, 30))
	content = label("", 17, MUTED)
	content.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(hud, content, Vector2(0.5, 1), Vector2(-410, -47), Vector2(820, 28))
	var mobile := Control.new()
	mobile.name = "MobileControls"
	mobile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(mobile)
	mobile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_stick = TOUCH_STICK.new()
	look_stick = TOUCH_STICK.new()
	look_stick.tap_to_aim = true
	look_stick.double_tapped.connect(func() -> void: command.emit("aim_toggle"))
	place(mobile, move_stick, Vector2(0, 1), Vector2(34, -195), Vector2(158, 158))
	place(mobile, look_stick, Vector2(1, 1), Vector2(-192, -195), Vector2(158, 158))
	var move_label := label("MOVE", 17, MUTED, BOLD)
	var look_label := label("DOUBLE-TAP TO AIM", 17, MUTED, BOLD)
	move_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place(mobile, move_label, Vector2(0, 1), Vector2(34, -33), Vector2(158, 23))
	place(mobile, look_label, Vector2(1, 1), Vector2(-192, -33), Vector2(158, 23))
	add_touch_button(mobile, "PAUSE", "pause", Vector2(1, 0), Vector2(-164, 25), Vector2(127, 51))
	add_touch_button(mobile, "RELOAD", "reload", Vector2.ONE, Vector2(-428, -135), Vector2(103, 68))
	add_touch_button(mobile, "SHOOT", "shutter", Vector2.ONE, Vector2(-312, -135), Vector2(103, 68), true)
	drive_button = add_touch_button(mobile, "SEMI", "drive", Vector2.ONE, Vector2(-312, -205), Vector2(103, 54))
	set_sticks(false)
	hud.hide()


func add_touch_button(parent: Control, words: String, action: String, anchor: Vector2, offset: Vector2, bounds: Vector2, primary := false) -> Button:
	var widget := TOUCH_ACTION.new() as Button
	widget.text = words
	widget.alignment = HORIZONTAL_ALIGNMENT_CENTER
	style_button(widget, primary)
	place(parent, widget, anchor, offset, bounds)
	if action == "pause":
		widget.button_down.connect(func() -> void: menu_press.emit(action))
	if action == "shutter":
		widget.button_down.connect(func() -> void: command.emit("shutter_down"))
		widget.button_up.connect(func() -> void: command.emit("shutter_up"))
	else:
		widget.pressed.connect(func() -> void: command.emit(action))
	touch_buttons.append(widget)
	return widget


func show_gameplay(mobile: bool, show_fps: bool) -> void:
	remove_menu()
	hud.show()
	set_sticks(mobile)
	fps.visible = show_fps
	content.text = "" if mobile else "CLICK  SHOOT    ·    RIGHT CLICK  AIM    ·    R  RELOAD    ·    B  DRIVE"


func update_gameplay(heading: float, equipment: Node3D, diagnostic: bool) -> void:
	var bearing := posmod(roundi(-rad_to_deg(heading)), 360)
	var directions := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	compass.text = "%s   ·   %03d°" % [directions[roundi(bearing / 45.0) % 8], bearing]
	var mode := "AUTO" if equipment.automatic else "SEMI"
	drive_button.text = mode
	item_status.text = "SD  %02d / 30   ·   %s" % [equipment.remaining, mode]
	item_status.add_theme_color_override("font_color", AMBER if equipment.remaining == 0 else INK)
	if equipment.reloading:
		item_status.text = "REPLACING SD CARD"
	elif equipment.notice_time > 0.0:
		item_status.text = equipment.notice
	elif equipment.remaining == 0:
		item_status.text = "SD CARD FULL  /  RELOAD"
	focus_status.visible = equipment.aiming
	focus_status.text = "AF-C  /  TRACKING" if equipment.focus_locked else "AF-C  /  SEARCHING"
	focus_status.add_theme_color_override("font_color", Color("#99e7c2") if equipment.focus_locked else MUTED)
	if diagnostic:
		fps.text = "%d FPS" % Engine.get_frames_per_second()


func reset_survival() -> void:
	if damage_tween:
		damage_tween.kill()
	pulse.modulate.a = 0.0
	health_meter.value = 0
	update_survival(100, 0)


func update_survival(health: int, kills: int) -> void:
	if int(health_meter.value) != health:
		health_meter.value = health
		var fill := health_meter.get_theme_stylebox("fill") as StyleBoxFlat
		fill.bg_color = Color("#ee644c") if health <= 35 else AMBER
	score.text = "%03d / 100    ·    %d HP" % [kills, health]


func show_hit(side: float) -> void:
	if damage_tween:
		damage_tween.kill()
	pulse.material.set_shader_parameter("side", side)
	pulse.modulate.a = 1.0
	damage_tween = create_tween()
	damage_tween.tween_property(pulse, "modulate:a", 0.0, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func confirm_kill() -> void:
	reticle.confirm()


func show_photo(image: Image, index: int, total: int) -> void:
	if not is_instance_valid(photo_view):
		return
	photo_view.texture = ImageTexture.create_from_image(image) if image != null and not image.is_empty() else null
	photo_status.text = "Exposure %d of %d" % [index + 1, total] if photo_view.texture else "No exposures saved"


func set_countdown(seconds: int) -> void:
	if is_instance_valid(count):
		count.text = "%02d" % seconds


func set_sticks(active: bool) -> void:
	hud.get_node("MobileControls").visible = active
	move_stick.set_enabled(active)
	look_stick.set_enabled(active)
	for widget in touch_buttons:
		widget.set_active(active)


func set_safe_area(start: Vector2, end: Vector2) -> void:
	safe_start = start
	safe_end = end
	apply_insets(hud)
	if is_instance_valid(menu_content):
		apply_insets(menu_content)


func apply_insets(control: Control) -> void:
	control.offset_left = safe_start.x
	control.offset_top = safe_start.y
	control.offset_right = -safe_end.x
	control.offset_bottom = -safe_end.y


func set_portrait(active: bool) -> void:
	portrait.visible = active


func fade_in() -> void:
	if tween and tween.is_valid():
		tween.kill()
	fade.color.a = 1.0
	tween = create_tween()
	tween.tween_property(fade, "color:a", 0.0, 0.52).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func set_fade(strength: float) -> void:
	fade.color.a = clampf(strength, 0.0, 1.0)


func remove_menu() -> void:
	if is_instance_valid(menu):
		menu.hide()
		menu.queue_free()
	menu = null
	photo_view = null
	photo_status = null
	count = null
	focused = null


func options(caption: String, key: String, values: Array, selected: int, disabled := false) -> void:
	var row := setting_row(caption)
	var select := OptionButton.new()
	select.custom_minimum_size = Vector2(180, 34)
	for value in values:
		select.add_item(value)
	select.select(selected)
	select.disabled = disabled
	style_button(select, false)
	row.add_child(select)
	select.button_down.connect(func() -> void: menu_press.emit("select"))
	select.item_selected.connect(func(index: int) -> void: preference.emit(key, index))


func slider(caption: String, key: String, low: float, high: float, value: float) -> void:
	var row := setting_row(caption)
	var slider_control := HSlider.new()
	slider_control.custom_minimum_size = Vector2(180, 34)
	slider_control.min_value = low
	slider_control.max_value = high
	slider_control.step = 0.025
	slider_control.value = value
	slider_control.tooltip_text = caption
	var fill_style := StyleBoxFlat.new()
	fill_style.bg_color = AMBER
	fill_style.content_margin_top = 3.0
	fill_style.content_margin_bottom = 3.0
	var track := fill_style.duplicate() as StyleBoxFlat
	track.bg_color = Color("#475250")
	slider_control.add_theme_stylebox_override("slider", track)
	slider_control.add_theme_stylebox_override("grabber_area", fill_style)
	slider_control.add_theme_stylebox_override("grabber_area_highlight", fill_style)
	row.add_child(slider_control)
	slider_control.drag_ended.connect(func(changed: bool) -> void:
		if changed:
			menu_press.emit("select"))
	slider_control.value_changed.connect(func(amount: float) -> void: preference.emit(key, amount))


func setting_row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := label(caption, 22, INK)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	column.add_child(row)
	return row


func kicker(words: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 13)
	var rule := ColorRect.new()
	rule.custom_minimum_size = Vector2(29, 2)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.color = AMBER
	row.add_child(rule)
	row.add_child(label(words, 21, AMBER, BOLD))
	column.add_child(row)


func title(words: String) -> void:
	column.add_child(label(words, 67, INK, BOLD))


func spacer(height: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = height
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(gap)


func button(parent: Control, words: String, action: String, primary := false) -> void:
	var widget := make_button(words, action, primary)
	parent.add_child(widget)
	if not focused or primary:
		focused = widget


func make_button(words: String, action: String, primary := false) -> Button:
	var widget := Button.new()
	widget.text = words
	widget.alignment = HORIZONTAL_ALIGNMENT_LEFT
	widget.custom_minimum_size = Vector2(0, 48)
	widget.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	style_button(widget, primary)
	widget.button_down.connect(func() -> void: menu_press.emit(action))
	widget.pressed.connect(func() -> void: command.emit(action))
	return widget


func style_button(widget: BaseButton, primary: bool) -> void:
	widget.add_theme_font_override("font", BOLD)
	widget.add_theme_font_size_override("font_size", 23)
	widget.add_theme_color_override("font_color", BLACK if primary else INK)
	widget.add_theme_color_override("font_hover_color", BLACK if primary else AMBER)
	widget.add_theme_color_override("font_focus_color", BLACK if primary else AMBER)
	widget.add_theme_color_override("font_pressed_color", BLACK)
	widget.add_theme_stylebox_override("normal", button_box(AMBER if primary else Color("#152022d9"), AMBER if primary else Color("#465754")))
	widget.add_theme_stylebox_override("hover", button_box(Color("#ffd3ab") if primary else Color("#273230"), AMBER))
	widget.add_theme_stylebox_override("pressed", button_box(Color("#c88c58"), AMBER))
	widget.add_theme_stylebox_override("disabled", button_box(Color("#192021"), Color("#34403e")))
	var outline := button_box(Color.TRANSPARENT, Color("#ffd6b1"))
	outline.draw_center = false
	outline.expand_margin_left = 3
	outline.expand_margin_right = 3
	outline.expand_margin_top = 3
	outline.expand_margin_bottom = 3
	widget.add_theme_stylebox_override("focus", outline)


func button_box(fill: Color, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.border_width_left = 3
	box.content_margin_left = 17
	box.content_margin_right = 14
	box.content_margin_top = 3
	box.content_margin_bottom = 3
	return box


func label(words: String, points: int, ink: Color, font: Font = MEDIUM) -> Label:
	var widget := Label.new()
	widget.text = words
	widget.mouse_filter = Control.MOUSE_FILTER_IGNORE
	widget.add_theme_font_override("font", font)
	widget.add_theme_font_size_override("font_size", points)
	widget.add_theme_color_override("font_color", ink)
	return widget


func screen_rect(color: Color) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.color = color
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return rect


func place(parent: Control, child: Control, anchors: Vector2, offset: Vector2, dimensions: Vector2) -> void:
	parent.add_child(child)
	child.anchor_left = anchors.x
	child.anchor_right = anchors.x
	child.anchor_top = anchors.y
	child.anchor_bottom = anchors.y
	child.offset_left = offset.x
	child.offset_top = offset.y
	child.offset_right = offset.x + dimensions.x
	child.offset_bottom = offset.y + dimensions.y
