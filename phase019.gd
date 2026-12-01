extends Node2D

signal shifted(perfect: bool, clock: float, frame: int)

const Song = preload("res://phase019_music.gd")
const FLOOR := 550.0
const START := 110.0
const FINISH := 1812.0
const RUN_SPEED := 250.0
const RAIL_SPEED := 365.0
const GRAVITY := 1450.0
const JUMP_SPEED := 620.0
const TIMING_WINDOW := 0.090
const SWITCH_AREA := Vector2(390, 525)
const DOOR := Rect2(552, 323, 30, 227)
const TRACK := [
	Rect2(36, FLOOR, 689, 132), Rect2(805, FLOOR, 215, 132),
	Rect2(1120, FLOOR, 345, 132), Rect2(1573, FLOOR, 295, 132),
]
const RAIL := [Rect2(635, 434, 170, 21), Rect2(1040, 398, 88, 21)]
const TAKEOFF := [Vector2(515, FLOOR), Vector2(775, 434), Vector2(701, FLOOR), Vector2(994, FLOOR), Vector2(1442, FLOOR)]
const FLOOR_Y := 534.0
const LEFT := &"phase019_left"
const RIGHT := &"phase019_right"
const JUMP := &"phase019_jump"
const SKY := Color("131923")
const INK := Color("202c35")
const PAPER := Color("f4efdc")
const TEAL := Color("75d9cb")
const AMBER := Color("ffca79")
const RUST := Color("ff9583")

var player: CharacterBody2D
var camera: Camera2D
var gate: StaticBody2D
var rails: Array[StaticBody2D] = []
var music: AudioStreamPlayer
var arrangement: AudioStreamSynchronized
var started := false
var launched := false
var paused := false
var finished := false
var muted := false
var gate_open := false
var rail_armed := false
var boosting := false
var rail_landings := 0
var rail_miss_shown := false
var checkpoint := START
var music_clock := 0.0
var elapsed := 0.0
var break_mix := 0.0
var shift_pending := false
var shift_held := false
var jump_buffer := 0.0
var coyote := 0.0
var retries := 0
var hint := ""
var hint_left := 0.0
var silent_clock := false


func _ready() -> void:
	for binding in [[LEFT, KEY_A, KEY_LEFT], [RIGHT, KEY_D, KEY_RIGHT], [JUMP, KEY_SPACE, KEY_UP]]:
		InputMap.add_action(binding[0])
		for key in [binding[1], binding[2]]:
			var binding_event := InputEventKey.new()
			binding_event.physical_keycode = key
			InputMap.action_add_event(binding[0], binding_event)
	for rect in TRACK:
		add_solid(rect)
	gate = add_solid(DOOR)
	for rect in RAIL:
		var rail := add_solid(rect)
		rail.collision_layer = 0
		rails.append(rail)
	player = CharacterBody2D.new()
	player.floor_snap_length = 5.0
	attach_shape(player, Vector2(24, 32))
	add_child(player)
	player.position = Vector2(START, FLOOR_Y)
	camera = Camera2D.new()
	add_child(camera)
	update_camera()
	music = AudioStreamPlayer.new()
	arrangement = Song.arrangement()
	music.stream = arrangement
	music.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	music.volume_db = -10.0
	add_child(music)
	silent_clock = DisplayServer.get_name() == "headless"


func _exit_tree() -> void:
	for action in [LEFT, RIGHT, JUMP]:
		InputMap.erase_action(action)


func add_solid(rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	attach_shape(body, rect.size)
	add_child(body)
	return body


func attach_shape(body: PhysicsBody2D, size: Vector2) -> void:
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		set_paused(true)


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_SHIFT and not event.pressed:
		shift_held = false
	if not event.pressed or event.echo:
		return
	match code:
		KEY_ENTER:
			if not started or finished:
				start_run()
		KEY_SHIFT:
			if started and not paused and not finished and not shift_held:
				shift_held = true
				shift_pending = true
		KEY_ESCAPE:
			set_paused(not paused)
		KEY_R:
			if launched and not paused and not finished:
				retry("CHECKPOINT")
		KEY_M:
			if is_instance_valid(music):
				muted = not muted
				music.volume_db = -80.0 if muted else -10.0


func set_paused(value: bool) -> void:
	if not started or finished:
		return
	paused = value
	music.stream_paused = value
	for action in [LEFT, RIGHT, JUMP]:
		Input.action_release(action)
	shift_held = false
	shift_pending = false
	jump_buffer = 0.0
	queue_redraw()


func start_run() -> void:
	started = true
	launched = false
	finished = false
	elapsed = 0.0
	music_clock = 0.0
	retries = 0
	checkpoint = START
	break_mix = 0.0
	hint_left = 0.0
	set_switch(false, false)
	reset_runner(START)
	update_mix()
	music.stop()
	queue_redraw()


func reset_runner(x: float) -> void:
	player.position = Vector2(x, FLOOR_Y)
	player.velocity = Vector2.ZERO
	jump_buffer = 0.0
	coyote = 0.0
	boosting = false
	rail_landings = 0
	rail_miss_shown = false
	shift_pending = false
	update_camera()


func retry(message: String) -> void:
	retries += 1
	if checkpoint <= 350.0:
		set_switch(false, false)
	reset_runner(checkpoint)
	show_hint(message)


func show_hint(message: String) -> void:
	hint = message
	hint_left = 1.65


func near_switch() -> bool:
	return player.position.x >= SWITCH_AREA.x and player.position.x <= SWITCH_AREA.y and player.position.y >= 450.0


func set_switch(open: bool, perfect: bool) -> void:
	gate_open = open
	rail_armed = perfect
	gate.collision_layer = 0 if open else 1
	for rail in rails:
		rail.collision_layer = 1 if perfect else 0


func apply_shift() -> void:
	if gate_open:
		return
	if not near_switch():
		show_hint("SHIFT AT THE STRIPED FLOOR")
		return
	var beat_dist := absf(fposmod(music_clock + Song.BAR * 0.5, Song.BAR) - Song.BAR * 0.5)
	var perfect := beat_dist <= TIMING_WINDOW
	set_switch(true, perfect)
	show_hint("RAIL LIVE  /  JUMP ON HIGH TONE" if perfect else "GATE OPEN  /  TAKE THE LOWER LINE")
	shifted.emit(perfect, music_clock, Engine.get_physics_frames())


func move_runner(delta: float) -> void:
	if Input.is_action_just_pressed(JUMP):
		jump_buffer = 0.104
	else:
		jump_buffer = maxf(jump_buffer - delta, 0.0)
	coyote = 0.090 if player.is_on_floor() else maxf(coyote - delta, 0.0)
	var direction := Input.get_axis(LEFT, RIGHT)
	var speed := RAIL_SPEED if boosting and direction > 0.0 else RUN_SPEED
	player.velocity.x = move_toward(player.velocity.x, speed * direction, 2250.0 * delta)
	player.velocity.y += GRAVITY * delta
	if jump_buffer > 0.0 and coyote > 0.0:
		player.velocity.y = -JUMP_SPEED
		jump_buffer = 0.0
		coyote = 0.0
	player.move_and_slide()
	if player.position.x < 52.0:
		player.position.x = 52.0


func track_progress() -> void:
	var x := player.position.x
	var feet := player.position.y + 16.0
	if x >= 350.0 and x < 420.0 and checkpoint < 350.0 and player.is_on_floor():
		checkpoint = 350.0
	if player.is_on_floor() and feet < FLOOR - 12.0:
		var landing := 1 if x < 900.0 else 2
		if landing > rail_landings:
			rail_landings = landing
			boosting = true
			show_hint("RAIL LIVE  /  JUMP AT THE NOTCH" if landing == 1 else "RAIL CLEARED  /  LAND AND JUMP FOR THE EXIT")
	if player.is_on_floor() and absf(feet - FLOOR) < 3.0:
		if rail_armed and rail_landings == 0 and x >= 644.0 and not rail_miss_shown:
			rail_miss_shown = true
			show_hint("LOWER LINE  /  JUMP AT THE LIT EDGE")
		if x >= 1120.0 and x <= 1465.0:
			checkpoint = maxf(checkpoint, 1164.0)
		elif x >= 805.0 and x <= 1020.0:
			checkpoint = maxf(checkpoint, 843.0)
		if boosting:
			boosting = false
			if rail_landings < 2:
				show_hint("RAIL MISSED  /  LOWER LINE AHEAD")
	if player.position.y > 704.0:
		retry("PIT  /  JUMP FROM THE LIT EDGE")
	elif x >= FINISH and player.is_on_floor():
		finished = true
		music.stop()


func update_mix() -> void:
	arrangement.set_sync_stream_volume(0, linear_to_db(maxf(1.0 - break_mix, 0.0001)))
	arrangement.set_sync_stream_volume(1, linear_to_db(maxf(break_mix, 0.0001)))


func update_camera() -> void:
	camera.position = Vector2(clampf(player.position.x + 262.0, 576.0, 1330.0), 360.0)


func _physics_process(delta: float) -> void:
	if not started or paused or finished:
		return
	if not launched:
		# Start the musical approach and the first step on the same physics frame.
		if Input.get_axis(LEFT, RIGHT) <= 0.0:
			shift_pending = false
			return
		launched = true
		if not silent_clock:
			music.play()
	elapsed += delta
	if silent_clock:
		music_clock += delta
	else:
		music_clock = music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	if shift_pending:
		shift_pending = false
		apply_shift()
	move_runner(delta)
	track_progress()
	if player.position.x > 800.0 and break_mix < 1.0:
		break_mix = move_toward(break_mix, 1.0, 4.0 * delta)
		update_mix()
	hint_left = maxf(hint_left - delta, 0.0)
	update_camera()
	queue_redraw()


func label(at: Vector2, words: String, size: int, color := PAPER) -> void:
	draw_string(ThemeDB.fallback_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func draw_structure() -> void:
	draw_rect(Rect2(0, 0, 1930, 720), SKY)
	draw_rect(Rect2(0, 285, 1930, 435), Color("19222d"))
	for x in range(0, 1930, 174):
		draw_rect(Rect2(x, 100, 22, 580), Color("242d3a"))
		draw_line(Vector2(x + 18, 130), Vector2(x + 122, 19), Color("323849"), 7)
		for y in [174, 343, 488]:
			draw_circle(Vector2(x + 11, y), 2, Color("464650"))
	for y in [145, 164, 296]:
		draw_line(Vector2(0, y), Vector2(1930, y), Color("343b49"), 2)
	draw_rect(Rect2(0, 682, 1930, 38), Color("282133"))
	for x in range(29, 1930, 24):
		draw_line(Vector2(x, 684), Vector2(x + 15, 714), Color("3f2838"), 3)


func draw_deck(rect: Rect2) -> void:
	draw_rect(rect, INK)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4)), TEAL.darkened(0.30))
	draw_line(rect.position + Vector2(0, 36), rect.position + Vector2(rect.size.x, 36), Color("354451"), 3)
	for x in range(int(rect.position.x) + 14, int(rect.end.x) - 4, 43):
		draw_line(Vector2(x, rect.position.y + 42), Vector2(x + 21, rect.end.y - 10), Color("303d47"), 5)
		draw_circle(Vector2(x, rect.position.y + 13), 2, TEAL.darkened(0.55))


func draw_jump_mark(at: Vector2, color: Color, hot := false) -> void:
	var ink := color if hot else color.darkened(0.26)
	draw_rect(Rect2(at - Vector2(16, 3), Vector2(32, 5)), ink)
	for i in 3:
		var base := at + Vector2(float(i - 1) * 9.0, 8.0)
		draw_polyline(PackedVector2Array([base + Vector2(-3, 3), base, base + Vector2(3, 3)]), ink, 2)


func draw_switch() -> void:
	var phase := fposmod(music_clock, Song.BAR)
	var beat_hot := launched and (phase <= TIMING_WINDOW or phase >= Song.BAR - TIMING_WINDOW)
	var jump_hot := absf(phase - Song.JUMP_CUE) < 0.085
	var tint := AMBER if (beat_hot and not gate_open) or rail_armed else TEAL
	var box := Rect2(351, 355, 194, 87)
	draw_rect(box, Color("20262d"))
	draw_rect(box, tint.darkened(0.50), false, 2)
	label(Vector2(368, 385), "SHIFT GATE", 23)
	label(Vector2(368, 414), "ON FLASH: SPEED RAIL", 15, AMBER)
	var cable := PackedVector2Array([Vector2(545, 405), Vector2(574, 405), Vector2(574, 313), Vector2(632, 313), Vector2(632, 418)])
	draw_polyline(cable, SKY, 9)
	draw_polyline(cable, tint if gate_open else tint.darkened(0.50), 3)
	for x in range(int(SWITCH_AREA.x), int(SWITCH_AREA.y), 13):
		draw_line(Vector2(x, 552), Vector2(x + 8, 565), tint, 4)
	var button := Vector2(433, 484)
	draw_circle(button, 25.0 if beat_hot else 21.0, tint.darkened(0.63))
	draw_circle(button, 16.0, tint, false, 3.0, true)
	if not gate_open:
		draw_arc(button, 24.0, -PI / 2, -PI / 2 + TAU * phase / Song.BAR, 30, tint, 2.0, true)
		draw_circle(button, 8.0, AMBER if beat_hot else tint.darkened(0.34))
	else:
		draw_circle(button, 8.0, tint)
	var shown_door := DOOR if not gate_open else Rect2(DOOR.position - Vector2(0, 133), Vector2(DOOR.size.x, 32))
	draw_rect(shown_door, Color("332d35"))
	draw_rect(shown_door, tint.darkened(0.31), false, 2.0)
	for y in range(int(shown_door.position.y) + 8, int(shown_door.end.y) - 6, 15):
		draw_line(Vector2(555, y), Vector2(578, y + 6), tint.darkened(0.22), 3)
	draw_rect(Rect2(542, 188, 53, 21), Color("424752"))
	draw_rect(Rect2(547, 536, 42, 14), Color("424752"))
	if rail_armed:
		draw_jump_mark(TAKEOFF[0], AMBER, jump_hot)
		var lamp := Vector2(515, 470)
		draw_circle(lamp, 11.0 if jump_hot else 6.0, AMBER if jump_hot else AMBER.darkened(0.53))
		label(Vector2(483, 452), "JUMP", 15, AMBER)


func draw_routes() -> void:
	for i in RAIL.size():
		var rect: Rect2 = RAIL[i]
		var ink := AMBER if rail_armed else Color("665448")
		draw_rect(rect, Color("342e36"))
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), ink)
		for x in range(int(rect.position.x) + 9, int(rect.end.x) - 3, 14):
			draw_line(Vector2(x, rect.position.y + 6), Vector2(x + 6, rect.end.y - 2), ink.darkened(0.23), 2)
	label(Vector2(647, 407), "SPEED RAIL", 20, AMBER if rail_armed else Color("9b7c62"))
	if rail_armed:
		draw_jump_mark(TAKEOFF[1], AMBER, true)
		label(Vector2(1051, 381), "LAND", 16, AMBER)
	label(Vector2(605, 524), "LOWER LINE", 16, TEAL)
	for i in range(2, TAKEOFF.size()):
		draw_jump_mark(TAKEOFF[i], TEAL, true)
	for x in [350.0, 843.0, 1164.0]:
		var dot := Color("83d19c") if checkpoint >= x else Color("53695c")
		draw_rect(Rect2(x - 6.0, FLOOR + 20.0, 12.0, 9.0), dot)
	draw_rect(Rect2(1790, 427, 58, 123), Color("2d3e40"))
	draw_rect(Rect2(1790, 427, 58, 123), TEAL, false, 3.0)
	label(Vector2(1797, 411), "EXIT", 20, TEAL)


func draw_runner() -> void:
	var at := player.position
	var ink := AMBER if boosting else TEAL
	var stride := sin(elapsed * absf(player.velocity.x) * 0.086) * 6.0 if player.is_on_floor() else 4.0
	if absf(player.velocity.x) > 170.0:
		var facing := signf(player.velocity.x)
		for i in 3:
			var trail := at - Vector2(facing * float(20 + i * 9), float(i * 4))
			draw_line(trail, trail - Vector2(facing * 6.0, 0), ink.darkened(0.31 + i * 0.14), 2.0)
	draw_line(at + Vector2(-4, 7), at + Vector2(-5 + stride, 15), PAPER, 3.0)
	draw_line(at + Vector2(4, 7), at + Vector2(5 - stride, 15), PAPER, 3.0)
	draw_rect(Rect2(at - Vector2(8, 9), Vector2(16, 18)), ink)
	draw_rect(Rect2(at - Vector2(7, 15), Vector2(14, 9)), PAPER)
	draw_rect(Rect2(at - Vector2(2, 13), Vector2(9, 4)), SKY)
	if hint_left > 0.0:
		var x := clampf(at.x - 105.0, camera.position.x - 557.0, camera.position.x + 210.0)
		var y := at.y - 46.0
		var size := ThemeDB.fallback_font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		draw_rect(Rect2(Vector2(x - 8, y - 17), Vector2(size.x + 16.0, 24)), SKY)
		label(Vector2(x, y), hint, 16, ink)


func draw_overlay() -> void:
	if started and not paused and not finished:
		if not launched:
			draw_rect(Rect2(53, 443, 243, 37), SKY)
			label(Vector2(65, 469), "HOLD D OR RIGHT TO RUN", 18, TEAL)
		return
	var x := camera.position.x - 300.0
	var card := Rect2(x, 140, 600, 207)
	draw_rect(card, Color("161d28"))
	draw_rect(card, TEAL.darkened(0.44), false, 2.0)
	if finished:
		label(Vector2(x + 24, 198), "EXIT REACHED", 41)
		var summary := "SPEED RAIL CLEARED" if rail_landings == 2 else "LOWER LINE CLEARED"
		label(Vector2(x + 24, 245), "%s  /  %.2fs  /  %d RETRIES" % [summary, elapsed, retries], 21, AMBER)
		label(Vector2(x + 24, 301), "ENTER  Run again", 20, TEAL)
	elif paused:
		label(Vector2(x + 24, 216), "PAUSED", 41)
		label(Vector2(x + 24, 276), "ESC  Resume  /  M  Toggle audio", 20, TEAL)
	else:
		label(Vector2(x + 24, 198), "CONTINUOUS FLOW", 41)
		label(Vector2(x + 24, 242), "A/D or ARROWS  Move     SPACE  Jump     SHIFT  Open gate", 19)
		label(Vector2(x + 24, 273), "Shift on the gate flash for the speed rail.", 19, AMBER)
		label(Vector2(x + 24, 311), "ENTER  Ready   /   R  Retry   /   M  Toggle audio", 18, TEAL)


func _draw() -> void:
	if not is_instance_valid(player):
		return
	draw_structure()
	for rect in TRACK:
		draw_deck(rect)
	draw_routes()
	draw_switch()
	draw_runner()
	draw_overlay()
