extends "res://phase024_menu.gd"

const Art = preload("res://phase027_art.gd")
const Room = preload("res://phase027_room.gd")
const RoomScene = preload("res://phase027_room.tscn")
const Bassline = preload("res://phase026.gd")
const BasslineScene = preload("res://phase026.tscn")
const TITLES := ["Shift School", "Tidal Works", "Prism Quarry", "Resonance Bassline"]
const DETAILS := [
	"Start here  /  Play the controls, orange timing, and a quick retry",
	"Cross the flood channels  /  Power the bridges and belt",
	"Climb the quarry  /  Vault from the coil and clear the teeth",
	"Take on the full ten-gate course with its bass-heavy score",
]


func build_picker() -> void:
	add_child(picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 627
	column.position = Vector2(100, 47)
	column.add_theme_constant_override("separation", 10)
	picker.add_child(column)
	column.add_child(make_label("Phase Runner", 66, Art.INK))
	column.add_child(make_label("Choose a destination", 22, Art.INK))
	for index in TITLES.size():
		var button := Button.new()
		button.text = TITLES[index]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 78
		style_button(button, 23, true)
		column.add_child(button)
		var detail := make_label(DETAILS[index], 15, Art.ORANGE if index == 0 else Art.PAPER)
		detail.position = Vector2(19, 45)
		button.add_child(detail)
		button.pressed.connect(request_level.bind(index))
		choices.append(button)
	for index in choices.size():
		choices[index].focus_neighbor_top = choices[index].get_path_to(choices[posmod(index - 1, choices.size())])
		choices[index].focus_neighbor_bottom = choices[index].get_path_to(choices[(index + 1) % choices.size()])
	status = make_label("↑ ↓  Select       Enter  Play", 16, Art.INK)
	column.add_child(status)


func style_button(button: Button, font_size: int, two_lines := false) -> void:
	super.style_button(button, font_size, two_lines)
	button.add_theme_stylebox_override("normal", button_box(Art.INK, Art.INK, two_lines))
	button.add_theme_stylebox_override("hover", button_box(Color("403548"), Art.BLUE, two_lines))
	button.add_theme_stylebox_override("pressed", button_box(Color("49394b"), Art.ORANGE, two_lines))
	button.add_theme_stylebox_override("focus", button_box(Color.TRANSPARENT, Art.ORANGE, two_lines))


func request_level(index: int) -> void:
	if transitioning or active_level != null:
		return
	transitioning = true
	selected = index
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	status.text = "Opening %s…" % TITLES[index]
	open_level.call_deferred()


func open_level() -> void:
	if selected == 3:
		active_level = BasslineScene.instantiate()
		movement_actions.assign([Bassline.LEFT, Bassline.RIGHT, Bassline.JUMP])
	else:
		active_level = RoomScene.instantiate()
		active_level.course_id = selected
		movement_actions.assign([Room.LEFT, Room.RIGHT, Room.JUMP])
	picker.hide()
	add_child(active_level)
	if selected == 3:
		# The picker owns Backspace and the return button when Bassline is embedded.
		# Forward the remaining key input to the original scene's normal handler.
		active_level.set_process_input(false)
		for child in active_level.get_children():
			if child is CanvasLayer:
				child.hide()
	release_movement()
	for action in movement_actions:
		for event in InputMap.action_get_events(action):
			if Input.is_physical_key_pressed(event.physical_keycode):
				held_bindings[event.physical_keycode] = [action, event]
				InputMap.action_erase_event(action, event)
	if muted:
		active_level.muted = true
		for child in active_level.get_children():
			if child is AudioStreamPlayer:
				child.volume_db = -80.0
	active_level.start_run()
	return_button.show()
	transitioning = false
	queue_redraw()


func _input(event: InputEvent) -> void:
	super._input(event)
	if active_level != null and selected == 3 and event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code != KEY_BACKSPACE:
			active_level._input(event)


func _draw() -> void:
	if active_level != null:
		return
	Art.backdrop(self, 0, 0, 0)
	var poster := Rect2(769, 92, 295, 510)
	draw_rect(poster, Color("b68a60"))
	draw_rect(poster.grow(-10), Art.INK, false, 2)
	draw_rect(poster.grow(-19), Color("e2bb83"))
	var p := Vector2(916, 305)
	var points := PackedVector2Array([p + Vector2(0, -104), p + Vector2(104, 0), p + Vector2(0, 104), p + Vector2(-104, 0)])
	draw_colored_polygon(points, Art.INK)
	var inner := PackedVector2Array([p + Vector2(0, -79), p + Vector2(79, 0), p + Vector2(0, 79), p + Vector2(-79, 0)])
	draw_colored_polygon(inner, Art.ORANGE)
	var slash := PackedVector2Array([p + Vector2(-19, 46), p + Vector2(-14, 7), p + Vector2(-32, 7),
		p + Vector2(22, -48), p + Vector2(16, -12), p + Vector2(36, -12)])
	draw_colored_polygon(slash, Art.INK)
	for x in range(797, 1036, 16):
		draw_line(Vector2(x, 528), Vector2(x + 11, 560), Color(Art.INK, 0.40), 2)
