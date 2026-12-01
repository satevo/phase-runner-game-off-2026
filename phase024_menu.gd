extends Control

const Score = preload("res://phase024_score.gd")
const LEVELS := [
	preload("res://phase019.tscn"),
	preload("res://phase022.tscn"),
	preload("res://phase023.tscn"),
]
const LEVEL_NAMES := ["Continuous Flow", "Downbeat Circuit", "Resonance Circuit"]
const DESCRIPTIONS := [
	"Start here · One room to learn Shift and take the faster route",
	"Five gates · Keep your speed from one downbeat to the next",
	"Ten gates · An extended circuit with an evolving score",
]
const PAPER := Color("fff2d8")
const BLUE := Color("78cef5")
const ORANGE := Color("ffb675")
const DIM := Color("9db2bf")

var active_level: Node2D
var selected := 0
var transitioning := false
var muted := false
var held_bindings: Dictionary[int, Array] = {}
var movement_actions: Array[StringName] = []
var picker := Control.new()
var choices: Array[Button] = []
var status: Label
var return_button: Button
var score_thread: Thread
var score_phrases: Array[AudioStreamWAV] = []


func _ready() -> void:
	build_picker()
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	add_child(overlay)
	return_button = Button.new()
	return_button.text = "LEVEL SELECT  /  BACKSPACE"
	return_button.position = Vector2(858, 18)
	return_button.size = Vector2(276, 34)
	return_button.focus_mode = Control.FOCUS_NONE
	style_button(return_button, 14)
	overlay.add_child(return_button)
	return_button.pressed.connect(request_return)
	return_button.hide()
	choices[0].grab_focus()
	set_process(false)


func _exit_tree() -> void:
	if score_thread != null:
		score_thread.wait_to_finish()


func _process(_delta: float) -> void:
	if score_thread.is_alive():
		return
	prepare_score(score_thread.wait_to_finish())
	score_thread = null
	set_process(false)
	open_level.call_deferred()


func build_picker() -> void:
	add_child(picker)
	picker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 602
	column.position = Vector2(112, 88)
	column.add_theme_constant_override("separation", 13)
	picker.add_child(column)

	var title := make_label("Phase Runner", 66, PAPER)
	column.add_child(title)
	column.add_child(make_label("Select a level", 21, DIM))
	for index in LEVELS.size():
		var button := Button.new()
		button.text = LEVEL_NAMES[index]
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size.y = 89.0
		style_button(button, 25, true)
		column.add_child(button)
		var description := make_label(DESCRIPTIONS[index], 16, BLUE if index == 0 else DIM)
		description.position = Vector2(19, 51)
		button.add_child(description)
		button.pressed.connect(request_level.bind(index))
		choices.append(button)
	for index in choices.size():
		choices[index].focus_neighbor_top = choices[index].get_path_to(choices[posmod(index - 1, choices.size())])
		choices[index].focus_neighbor_bottom = choices[index].get_path_to(choices[(index + 1) % choices.size()])

	status = make_label("↑ ↓  Select       Enter  Play", 15, DIM)
	column.add_child(status)
	column.add_child(make_label("A / D or arrows  Move     Space  Jump     Shift  Activate     Esc  Pause     M  Audio", 15, DIM))


func style_button(button: Button, font_size: int, two_lines := false) -> void:
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", PAPER)
	button.add_theme_color_override("font_hover_color", PAPER)
	button.add_theme_color_override("font_focus_color", PAPER)
	button.add_theme_color_override("font_pressed_color", PAPER)
	button.add_theme_stylebox_override("normal", button_box(Color("182530"), Color("344b59"), two_lines))
	button.add_theme_stylebox_override("hover", button_box(Color("243847"), BLUE, two_lines))
	button.add_theme_stylebox_override("pressed", button_box(Color("364150"), ORANGE, two_lines))
	button.add_theme_stylebox_override("focus", button_box(Color.TRANSPARENT, ORANGE, two_lines))


func button_box(fill: Color, edge: Color, two_lines: bool) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(2)
	box.border_width_left = 4
	box.content_margin_left = 19.0
	box.content_margin_right = 19.0
	box.content_margin_bottom = 26.0 if two_lines else 0.0
	return box


func make_label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _draw() -> void:
	if active_level != null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("101922"))
	var deck := PackedVector2Array([Vector2(742, 720), Vector2(933, 0), Vector2(1152, 0), Vector2(1152, 720)])
	draw_colored_polygon(deck, Color("172834"))
	draw_line(Vector2(781, 720), Vector2(977, 0), Color("2e4755"), 3.0)
	draw_line(Vector2(827, 720), Vector2(1023, 0), Color("344d5b"), 2.0)
	draw_line(Vector2(912, 720), Vector2(1108, 0), Color("293d4a"), 3.0)
	draw_line(Vector2(919, 720), Vector2(1115, 0), Color("5f493b"), 4.0)
	for y: float in [158, 292, 426, 560, 694]:
		var x := 977.0 - y * 196.0 / 720.0
		draw_line(Vector2(x, y), Vector2(x + 138, y), Color("29424e"), 3.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(986, 354), Vector2(1014, 382), Vector2(986, 410), Vector2(958, 382)
	]), ORANGE)
	draw_colored_polygon(PackedVector2Array([
		Vector2(986, 367), Vector2(1001, 382), Vector2(986, 397), Vector2(971, 382)
	]), Color("172834"))


func _input(event: InputEvent) -> void:
	if active_level == null or not event is InputEventKey:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_BACKSPACE and event.pressed and not event.echo:
		get_viewport().set_input_as_handled()
		request_return()
	if held_bindings.has(code) and not event.echo:
		var binding: Array = held_bindings[code]
		InputMap.action_add_event(binding[0], binding[1])
		held_bindings.erase(code)
		if event.pressed:
			Input.action_press(binding[0])


func request_level(index: int) -> void:
	if transitioning or active_level != null:
		return
	transitioning = true
	selected = index
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	status.text = "Opening %s…" % LEVEL_NAMES[selected]
	if selected == 2 and score_phrases.is_empty():
		score_thread = Thread.new()
		if score_thread.start(Score.render_phrases) == OK:
			set_process(true)
			return
		score_thread = null
		prepare_score(Score.render_phrases())
	open_level.call_deferred()


func prepare_score(phrases: Array[PackedByteArray]) -> void:
	for phrase in phrases:
		score_phrases.append(Score.Base.waveform(phrase, true))


func open_level() -> void:
	active_level = LEVELS[selected].instantiate()
	if selected == 2:
		active_level.score_variant = Score.arrangement(score_phrases)
	picker.hide()
	add_child(active_level)
	var constants: Dictionary = active_level.get_script().get_script_constant_map()
	movement_actions.assign([constants.LEFT, constants.RIGHT, constants.JUMP])
	release_movement()
	# Temporarily remove a held key's binding so key repeat can't start the next run.
	# Other keys mapped to the same action stay available.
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


func request_return() -> void:
	if transitioning or active_level == null:
		return
	transitioning = true
	return_to_picker.call_deferred()


func return_to_picker() -> void:
	muted = active_level.muted
	for child in active_level.get_children():
		if child is AudioStreamPlayer:
			child.stop()
	release_movement()
	remove_child(active_level)
	active_level.queue_free()
	active_level = null
	movement_actions.clear()
	held_bindings.clear()
	return_button.hide()
	picker.show()
	status.text = "↑ ↓  Select       Enter  Play"
	choices[selected].grab_focus()
	transitioning = false
	queue_redraw()


func release_movement() -> void:
	for action in movement_actions:
		Input.action_release(action)
