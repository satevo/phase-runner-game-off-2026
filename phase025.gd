extends "res://phase023.gd"

signal chain_event(kind: StringName, gate: int, length: int, clock: float)
signal layer_changed(tier: int, clock: float)

const ChainSong = preload("res://phase025_music.gd")
const PickerScene = preload("res://phase024_menu.tscn")
const PRECISION_FROM := 6
const PRECISION_MARGIN := 0.110
const HARMONY_AT := 2
const FULL_AT := 4

var chain_length := 0
var best_chain := 0
var resolved_through := -1
var pending_gate := -1
var layer_tier := 0
var next_layer_bar := -1
var layer_gain := 0.0001
var octave_gain := 0.0001
var chain_feedback := ""
var chain_feedback_left := 0.0
var finale_missed := false
var coming_back := false
var normal_finish: AudioStream
var chain_finish: AudioStream


func _ready() -> void:
	score_variant = ChainSong.arrangement()
	super._ready()
	normal_finish = finale.stream
	chain_finish = ChainSong.resolve()
	switched.connect(chain_switch)
	reward_used.connect(chain_reward)
	var overlay := CanvasLayer.new()
	overlay.layer = 3
	add_child(overlay)
	var button := Button.new()
	button.text = "LEVEL SELECT  /  BACKSPACE"
	button.position = Vector2(858, 18)
	button.size = Vector2(276, 34)
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 14)
	overlay.add_child(button)
	button.pressed.connect(request_picker)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo and event.pressed:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		if code == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			request_picker()
			return
	super._input(event)


func request_picker() -> void:
	if coming_back:
		return
	coming_back = true
	open_picker.call_deferred()


func open_picker() -> void:
	music.stop()
	effect.stop()
	finale.stop()
	for action in [LEFT, RIGHT, JUMP]:
		Input.action_release(action)
	var picker := PickerScene.instantiate()
	picker.muted = muted
	get_tree().change_scene_to_node(picker)


func start_run() -> void:
	chain_length = 0
	best_chain = 0
	pending_gate = -1
	resolved_through = -1
	chain_feedback = ""
	chain_feedback_left = 0.0
	finale_missed = false
	finale.stream = normal_finish
	reset_layer()
	super.start_run()


func retry(message: String) -> void:
	var attempt_gate := section
	super.retry(message)
	effect.stop()
	resolved_through = maxi(resolved_through, maxi(attempt_gate, section))
	pending_gate = -1
	chain_length = 0
	reset_layer()
	finale.stream = normal_finish
	note_chain(&"retry", attempt_gate, "CHAIN RESET / NEXT GATE CAN SCORE")


func reset_layer() -> void:
	next_layer_bar = -1
	layer_gain = 0.0001
	octave_gain = 0.0001
	arrangement.set_sync_stream_volume(ChainSong.CHAIN_TRACK, ChainSong.SILENT_DB)
	arrangement.set_sync_stream_volume(ChainSong.OCTAVE_TRACK, ChainSong.SILENT_DB)
	set_layer_tier(0)


func set_layer_tier(value: int) -> void:
	if layer_tier == value:
		return
	layer_tier = value
	layer_changed.emit(layer_tier, music_clock)


func centered(clock: float) -> bool:
	return absf(accent_offset(clock)) <= PRECISION_MARGIN


func chain_switch(gate: int, timed: bool, clock: float, _frame: int) -> void:
	if gate <= resolved_through:
		return
	if not timed:
		break_chain(gate, &"blue", "CHAIN BROKEN / BLUE")
	elif gate >= PRECISION_FROM and not centered(clock):
		break_chain(gate, &"edge", "CHAIN BROKEN / AIM FOR CENTER")
	else:
		pending_gate = gate
		note_chain(&"armed", gate, "ORANGE SHIFT / CHAIN ARMED")


func chain_reward(gate: int, _time: float) -> void:
	if gate != pending_gate or gate <= resolved_through:
		return
	pending_gate = -1
	resolved_through = gate
	chain_length += 1
	best_chain = maxi(best_chain, chain_length)
	if reward_tier() > layer_tier and next_layer_bar < 0:
		next_layer_bar = floori(music_clock / Song.BAR) + 1
	if gate == FINALE and chain_length >= FULL_AT:
		finale.stream = chain_finish
	note_chain(&"earned", gate, "CLEAN GATE / CHAIN +1")


func break_chain(gate: int, kind: StringName, message: String) -> void:
	resolved_through = gate
	pending_gate = -1
	var had_chain := chain_length > 0
	chain_length = 0
	next_layer_bar = -1
	set_layer_tier(0)
	note_chain(kind, gate, message if had_chain else message.replace("CHAIN BROKEN", "NO CHAIN CREDIT"))


func note_chain(kind: StringName, gate: int, message: String) -> void:
	chain_feedback = message
	chain_feedback_left = 1.4
	chain_event.emit(kind, gate, chain_length, music_clock)


func reward_tier() -> int:
	if chain_length >= FULL_AT:
		return 2
	return int(chain_length >= HARMONY_AT)


func _physics_process(delta: float) -> void:
	var previous := section
	var was_active := started and not paused and not finished
	super._physics_process(delta)
	if not was_active or not launched:
		return
	if finished and pending_gate == FINALE:
		finale_missed = true
		break_chain(FINALE, &"missed", "CHAIN BROKEN / FINAL POWERED LINE MISSED")
		reset_layer()
		return
	if section > previous and previous > resolved_through:
		break_chain(previous, &"missed", "CHAIN BROKEN / POWERED LINE MISSED")
	if next_layer_bar >= 0 and last_bar >= next_layer_bar:
		next_layer_bar = -1
		set_layer_tier(reward_tier())
	var target := 0.0001
	if layer_tier == 1:
		target = 0.67
	elif layer_tier == 2:
		target = 1.0
	layer_gain = move_toward(layer_gain, target, delta * 10.0)
	arrangement.set_sync_stream_volume(ChainSong.CHAIN_TRACK, linear_to_db(layer_gain))
	octave_gain = move_toward(octave_gain, 0.90 if layer_tier == 2 else 0.0001, delta * 10.0)
	arrangement.set_sync_stream_volume(ChainSong.OCTAVE_TRACK, linear_to_db(octave_gain))
	chain_feedback_left = maxf(chain_feedback_left - delta, 0.0)


func draw_overlay() -> void:
	super.draw_overlay()
	if not started:
		var x := camera.position.x - 280.0
		draw_rect(Rect2(x - 22.0, 244, 588, 49), Color("17212b"))
		label(Vector2(x, 257), "SHIFT CHAIN / COMPLETE 2 ORANGE POWERED LINES FOR HARMONY", 16, ORANGE)
		label(Vector2(x, 281), "From gate 7, hit the bright center flash to keep the chain.", 16, PAPER)


func _draw() -> void:
	super._draw()
	if not launched or not is_instance_valid(player):
		return
	var at := camera.position + Vector2(-558, -342)
	var box := Rect2(at, Vector2(378, 97))
	var tracking_gate := section > resolved_through and not states[section].opened
	var center_flash := tracking_gate and section >= PRECISION_FROM and centered(music_clock)
	var color := ORANGE if layer_tier > 0 or center_flash else BLUE
	draw_rect(box, SKY)
	draw_rect(box, color, false, 2.0)
	var tier_text := "HARMONY + OCTAVE" if layer_tier == 2 else "HARMONY"
	if layer_tier == 0:
		tier_text = "HARMONY OFF" if finale_missed else "2 CLEAN GATES FOR HARMONY"
	if next_layer_bar >= 0:
		tier_text = "HARMONY AT NEXT DOWNBEAT" if reward_tier() == 1 else "FULL HARMONY NEXT DOWNBEAT"
	label(at + Vector2(12, 24), "SHIFT CHAIN  %d   /   %s" % [chain_length, tier_text], 14, color)
	if finished:
		label(at + Vector2(12, 53), "BEST CHAIN  %d" % best_chain, 18, PAPER)
		if finale_missed:
			label(at + Vector2(12, 79), chain_feedback, 14, BLUE)
		return
	if paused:
		return
	if pending_gate == section:
		label(at + Vector2(12, 53), "FINISH THE POWERED LINE", 15, PAPER)
	elif states[section].opened:
		label(at + Vector2(12, 53), "KEEP MOVING / NEXT GATE AHEAD", 15, PAPER)
	elif not tracking_gate:
		label(at + Vector2(12, 53), "ORANGE STILL POWERS THIS GATE", 15, PAPER)
	elif section < PRECISION_FROM:
		label(at + Vector2(12, 53), "ORANGE SHIFT + FINISH THE POWERED LINE", 14, PAPER)
	else:
		var timing := "GATE 7+ / SHIFT ON THE CENTER FLASH"
		if center_flash:
			timing = "CENTER / SHIFT NOW" if near_switch() else "CENTER FLASH"
		if center_flash:
			diamond(at + Vector2(348, 47), 10.0, ORANGE, true)
		label(at + Vector2(12, 53), timing, 16, color if center_flash else PAPER)
	if chain_feedback_left > 0.0:
		label(at + Vector2(12, 79), chain_feedback, 14, color)
