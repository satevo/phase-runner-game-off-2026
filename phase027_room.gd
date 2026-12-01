extends "res://phase019.gd"

const Art = preload("res://phase027_art.gd")
const Beat = preload("res://phase022_music.gd")
const Work = preload("res://phase020_music.gd")
const TITLES := ["Shift School", "Tidal Works", "Prism Quarry"]
const LEVELS := [
	{
		"gate": 550.0, "zone": Vector2(395, 543), "finish": 1375.0,
		"decks": [Rect2(36, 550, 235, 170), Rect2(331, 550, 587, 170), Rect2(1000, 550, 440, 170)],
		"bridges": [Rect2(918, 550, 82, 170)],
		"marks": [Vector2(240, 550), Vector2(882, 550)],
		"belt": Vector2(640, 1150),
	}, {
		"gate": 522.0, "zone": Vector2(374, 516), "finish": 1743.0,
		"decks": [Rect2(36, 550, 741, 170), Rect2(860, 550, 170, 170),
			Rect2(1133, 550, 192, 170), Rect2(1440, 550, 370, 170)],
		"bridges": [Rect2(777, 550, 83, 170), Rect2(1030, 550, 103, 170)],
		"marks": [Vector2(744, 550), Vector2(999, 550), Vector2(1294, 550)],
		"belt": Vector2(619, 1300),
	}, {
		"gate": 522.0, "zone": Vector2(374, 516), "finish": 1674.0,
		"decks": [Rect2(36, 550, 769, 170), Rect2(907, 512, 114, 208),
			Rect2(1081, 466, 169, 254), Rect2(1354, 466, 391, 254)],
		"marks": [Vector2(773, 550), Vector2(986, 512), Vector2(1219, 466), Vector2(1443, 466)],
		"spring": Vector2(729, 790), "blocker": Rect2(1480, 415, 33, 51),
	},
]

var course_id := 0
var spec: Dictionary
var blocker: StaticBody2D
var saved := Vector2(START, FLOOR_Y)
var launch_carry := 0.0
var powered_used := false
var wrapped := 0
var prior_position := 0.0
var shift_clock := 0.0


func _ready() -> void:
	spec = LEVELS[course_id]
	for binding in [[LEFT, KEY_A, KEY_LEFT], [RIGHT, KEY_D, KEY_RIGHT], [JUMP, KEY_SPACE, KEY_UP]]:
		InputMap.add_action(binding[0])
		for key in [binding[1], binding[2]]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(binding[0], event)
	for rect: Rect2 in spec.decks:
		add_solid(rect)
	gate = add_solid(Rect2(spec.gate, 306, 28, 244))
	for rect: Rect2 in spec.get("bridges", []):
		rails.append(add_solid(rect))
	if spec.has("blocker"):
		blocker = add_solid(spec.blocker)
	player = CharacterBody2D.new()
	player.floor_snap_length = 5.0
	attach_shape(player, Vector2(24, 32))
	add_child(player)
	player.position = saved
	camera = Camera2D.new()
	add_child(camera)
	update_camera()
	music = AudioStreamPlayer.new()
	arrangement = Beat.arrangement()
	music.stream = arrangement
	music.volume_db = -10
	music.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(music)
	silent_clock = DisplayServer.get_name() == "headless"
	set_switch(false, false)
	update_mix()


func _input(event: InputEvent) -> void:
	var was_pending := shift_pending
	super._input(event)
	if shift_pending and not was_pending:
		shift_clock = music_clock


func start_run() -> void:
	saved = Vector2(START, FLOOR_Y)
	wrapped = 0
	prior_position = 0.0
	launch_carry = 0.0
	powered_used = false
	super.start_run()


func set_switch(open: bool, perfect: bool) -> void:
	super.set_switch(open, perfect)
	if is_instance_valid(blocker):
		blocker.collision_layer = int(not perfect)


func near_switch() -> bool:
	return player.position.x >= spec.zone.x and player.position.x <= spec.zone.y and player.position.y >= 450.0


func beat_offset() -> float:
	return offset_at(music_clock)


func offset_at(clock: float) -> float:
	return fposmod(clock + Beat.BAR * 0.5, Beat.BAR) - Beat.BAR * 0.5


func orange_ready() -> bool:
	return launched and orange_at(music_clock)


func orange_at(clock: float) -> bool:
	var offset := offset_at(clock)
	return offset >= -Beat.EARLY and offset <= Beat.LATE


func apply_shift() -> void:
	if gate_open:
		return
	if not near_switch():
		show_hint("SHIFT AT THE STRIPED AREA")
		return
	var approach := float(spec.zone.x) - 21.0
	if saved.x < approach:
		saved = Vector2(approach, FLOOR_Y)
	var timed := orange_at(shift_clock)
	set_switch(true, timed)
	if timed:
		show_hint("ORANGE / JUMP ON THE COIL" if course_id == 2 else "ORANGE / BRIDGE ON. KEEP RUNNING.")
	else:
		show_hint("BLUE / OPEN. KEEP GOING OR PRESS R." if course_id == 0 else "BLUE / OPEN. JUMP THE LIT EDGES.")
	shifted.emit(timed, shift_clock, Engine.get_physics_frames())


func retry(message: String) -> void:
	retries += 1
	if saved.x < float(spec.gate):
		set_switch(false, false)
		powered_used = false
	launch_carry = 0.0
	reset_runner(saved.x)
	player.position.y = saved.y
	show_hint(message)


func move_runner(delta: float) -> void:
	launch_carry = maxf(launch_carry - delta, 0.0)
	var x := player.position.x
	var grounded := player.is_on_floor()
	var belt: Vector2 = spec.get("belt", Vector2.ZERO)
	boosting = rail_armed and (launch_carry > 0.0 or (grounded and x >= belt.x and x <= belt.y))
	super.move_runner(delta)
	if rail_armed and spec.has("spring") and grounded and x >= spec.spring.x and x <= spec.spring.y and player.velocity.y < -420.0:
		player.velocity.y = -820.0
		player.velocity.x = 384.0 * signf(player.velocity.x)
		launch_carry = 0.9
		powered_used = true
	if rail_armed and player.is_on_floor():
		for bridge: Rect2 in spec.get("bridges", []):
			if player.position.x > bridge.position.x + 4 and player.position.x < bridge.end.x - 4:
				powered_used = true


func track_progress() -> void:
	var x := player.position.x
	if player.is_on_floor():
		if x >= spec.zone.x - 21 and x < spec.zone.x + 4 and saved.x < spec.zone.x - 21:
			saved = Vector2(spec.zone.x - 21, FLOOR_Y)
		for deck: Rect2 in spec.decks:
			if deck.position.x + 28.0 > saved.x and x >= deck.position.x + 30.0 and x < deck.end.x and absf(player.position.y + 16.0 - deck.position.y) < 3.0:
				saved = Vector2(deck.position.x + 28.0, deck.position.y - 16.0)
		if x >= spec.finish:
			finished = true
			music.stop()
	elif player.position.y > 704.0:
		retry("PIT / TRY THE MARKED JUMP AGAIN")


func update_mix() -> void:
	for i in Work.THEMES.size():
		var level := 0.0001
		if i == course_id:
			level = maxf(1.0 - break_mix, 0.0001)
		elif i == course_id + 2:
			level = maxf(break_mix, 0.0001)
		arrangement.set_sync_stream_volume(i, linear_to_db(level))


func update_camera() -> void:
	camera.position = Vector2(clampf(player.position.x + 262.0, 576.0, spec.finish - 480.0), 360.0)


func _physics_process(delta: float) -> void:
	if not started or paused or finished:
		return
	if not launched:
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
		var position := music.get_playback_position()
		if position < prior_position - Beat.THEME_TIME * 0.5:
			wrapped += 1
		prior_position = position
		music_clock = maxf(music_clock, position + wrapped * Beat.THEME_TIME + AudioServer.get_time_since_last_mix()
			- AudioServer.get_output_latency())
	if shift_pending:
		shift_pending = false
		apply_shift()
	move_runner(delta)
	track_progress()
	if player.position.x > spec.gate + 130:
		break_mix = move_toward(break_mix, 1.0, delta * 4.0)
		update_mix()
	hint_left = maxf(hint_left - delta, 0.0)
	update_camera()
	queue_redraw()


func _draw() -> void:
	if not is_instance_valid(player):
		return
	var left := camera.position.x - 576.0
	Art.backdrop(self, left, camera.position.x, course_id)
	for rect: Rect2 in spec.decks:
		paint_deck(rect, false)
	for rect: Rect2 in spec.get("bridges", []):
		if rail_armed:
			paint_deck(rect, true)
		else:
			draw_dashed_line(rect.position + Vector2(0, 7), Vector2(rect.end.x, rect.position.y + 7),
				Color(Art.PAPER, 0.32), 2, 10)
	var marks: Array = spec.marks
	if rail_armed:
		match course_id:
			0: marks = [marks[0]]
			1: marks = [marks[2]]
			2: marks = [marks[2]]
	for mark: Vector2 in marks:
		draw_polyline(PackedVector2Array([mark + Vector2(-10, -5), mark + Vector2(0, -12), mark + Vector2(10, -5)]),
			Art.PAPER, 3, true)
	if course_id == 2:
		paint_prism()
	else:
		var belt: Vector2 = spec.belt
		if rail_armed:
			for x in range(int(belt.x), int(belt.y), 27):
				var at := Vector2(x, 551)
				draw_polyline(PackedVector2Array([at + Vector2(-7, 8), at, at + Vector2(-7, -8)]), Art.ORANGE, 2)
	draw_circle(saved + Vector2(0, 23), 5, Art.BLUE, true, -1, true)
	paint_gate()
	paint_exit()
	paint_runner()
	paint_hud(left)


func paint_deck(rect: Rect2, powered: bool) -> void:
	var trim := Art.ORANGE if powered else Art.PAPER
	draw_rect(rect, Art.INK)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), trim)
	draw_line(rect.position + Vector2(0, 24), Vector2(rect.end.x, rect.position.y + 24), Color(trim, 0.34), 2)
	for x in range(int(rect.position.x) + 18, int(rect.end.x) - 12, 41):
		draw_line(Vector2(x, rect.position.y + 33), Vector2(x - 14, rect.position.y + 53), Color(trim, 0.24), 2)


func paint_prism() -> void:
	if rail_armed:
		for offset in range(729, 790, 10):
			draw_line(Vector2(offset, 549), Vector2(offset + 9, 536 if offset % 20 > 9 else 547), Art.ORANGE, 3)
		label(Vector2(701, 517), "SPACE / COIL VAULT", 15, Art.INK)
	else:
		var hazard: Rect2 = spec.blocker
		draw_rect(hazard, Art.INK)
		var top := hazard.position
		draw_polyline(PackedVector2Array([top + Vector2(0, 9), top + Vector2(9, 1), top + Vector2(17, 9),
			top + Vector2(25, 1), top + Vector2(33, 9)]), Art.ORANGE, 3)


func paint_gate() -> void:
	var x: float = spec.gate
	var amber := rail_armed if gate_open else orange_ready()
	var open_color := Art.ORANGE if amber else Art.BLUE
	var panel := Rect2(x - 236, 412, 197, 41)
	Art.card(self, panel, open_color)
	var glyph := panel.position + Vector2(20, 20)
	if amber:
		diamond(glyph, 9, open_color, true)
	else:
		draw_rect(Rect2(glyph - Vector2(6, 6), Vector2(12, 12)), open_color)
	var words := "SHIFT / ORANGE" if orange_ready() else "SHIFT / OPEN"
	if gate_open:
		words = "POWERED" if rail_armed else "OPEN / LOWER"
	label(panel.position + Vector2(36, 26), words, 16, open_color)
	for mark in range(int(spec.zone.x), int(spec.zone.y), 13):
		draw_line(Vector2(mark, 553), Vector2(mark + 7, 562), open_color, 2)
	var shutter := Rect2(x, 306, 28, 40 if gate_open else 244)
	draw_rect(shutter, Art.INK)
	draw_rect(shutter, open_color, false, 2)
	for y in range(317, int(shutter.end.y) - 4, 14):
		draw_line(Vector2(x + 4, y), Vector2(x + 23, y + 7), Color(open_color, 0.64), 2)


func paint_exit() -> void:
	var floor_height: float = spec.decks[-1].position.y
	var gate_rect := Rect2(spec.finish - 4, floor_height - 106, 49, 106)
	draw_rect(gate_rect, Art.INK, false, 6)
	draw_rect(gate_rect.grow(-6), Art.PAPER, false, 2)
	label(gate_rect.position + Vector2(-5, -9), "EXIT", 18, Art.INK)


func paint_runner() -> void:
	var at := player.position
	var speed := absf(player.velocity.x)
	var facing := -1.0 if player.velocity.x < -4 else 1.0
	var stride := sin(elapsed * speed * 0.051) * 8.0 if player.is_on_floor() else 6.0
	var accent := Art.ORANGE if boosting else Art.BLUE
	draw_line(at + Vector2(-4, 6), at + Vector2(-6 + stride, 16), Art.INK, 5, true)
	draw_line(at + Vector2(4, 6), at + Vector2(5 - stride, 16), Art.PAPER, 5, true)
	draw_colored_polygon(PackedVector2Array([at + Vector2(-10, -9), at + Vector2(8, -8),
		at + Vector2(9, 7), at + Vector2(-7, 9)]), Art.INK)
	draw_line(at + Vector2(-5, 5), at + Vector2(6, -5), accent, 3, true)
	draw_circle(at + Vector2(0, -12), 9, Art.PAPER, true, -1, true)
	draw_line(at + Vector2(facing * 1, -12), at + Vector2(facing * 8, -12), Art.INK, 3, true)


func coach() -> String:
	if hint_left > 0:
		return hint
	if not launched:
		return "A / D OR ARROWS  •  MOVE RIGHT TO START"
	if course_id == 0 and player.position.x < 334:
		return "SPACE AT THE LIT MARK  •  CLEAR THE PRACTICE GAP"
	if not gate_open:
		if course_id == 0:
			return "SHIFT IN THE STRIP  •  SQUARE OPENS. DIAMOND POWERS THE BRIDGE."
		return "SHIFT IN THE STRIP  •  ORANGE POWERS THE FAST LINE."
	if rail_armed:
		if course_id == 2 and not powered_used:
			return "SPACE AT THE COIL  •  VAULT UP TO THE HIGH DECK"
		if course_id == 0:
			return "BRIDGE ON  •  KEEP RUNNING TO THE EXIT"
		if course_id == 1:
			return "BRIDGES ON  •  JUMP THE FINAL CHANNEL"
		return "HIGH DECK  •  JUMP THE LIT EDGE"
	if course_id == 0 and player.position.x < 665:
		return "BLUE ROUTE OPEN  •  PRESS R HERE TO TRY THE ORANGE TIMING"
	return "LOWER LINE  •  SPACE AT THE LIT EDGES. R RETRIES."


func paint_hud(left: float) -> void:
	Art.card(self, Rect2(left + 18, 18, 263, 50), Art.PAPER)
	label(Vector2(left + 31, 50), TITLES[course_id], 23, Art.PAPER)
	var at := Vector2(left + 416, 18)
	var amber := rail_armed if gate_open else orange_ready()
	var color := Art.ORANGE if amber else Art.BLUE
	Art.card(self, Rect2(at, Vector2(316, 50)), color)
	if amber:
		diamond(at + Vector2(22, 24), 11, color, true)
	else:
		draw_rect(Rect2(at + Vector2(15, 17), Vector2(14, 14)), color)
		if not gate_open and launched and beat_offset() < -Beat.EARLY and beat_offset() >= -Beat.LEAD:
			diamond(at + Vector2(22, 24), 12, Art.ORANGE, false)
	var beat_words := "ORANGE / POWER" if orange_ready() else "BLUE / OPEN"
	if gate_open:
		beat_words = "POWERED ROUTE" if rail_armed else "LOWER ROUTE"
	label(at + Vector2(42, 30), beat_words, 17, color)
	var beat := floori(fposmod(music_clock, Beat.BAR) / Beat.BEAT)
	for i in 4:
		draw_circle(at + Vector2(237 + i * 18, 24), 4, color if beat == i else Color("60576c"), true)
	if finished or paused:
		var box := Rect2(left + 306, 169, 540, 195)
		Art.card(self, box, Art.ORANGE if finished else Art.PAPER)
		var title := "POWERED LINE CLEARED" if powered_used else "LOWER LINE CLEARED"
		if not finished:
			title = "PAUSED"
		label(box.position + Vector2(23, 62), title, 30, Art.PAPER)
		label(box.position + Vector2(23, 104), "%.2fs  /  %d retries" % [elapsed, retries] if finished else "Esc  Resume", 18, Art.PAPER)
		label(box.position + Vector2(23, 150), "Enter  Replay     Backspace  Level Select" if finished else "M  Audio     Backspace  Level Select", 18, Art.BLUE)
	else:
		var tip := coach()
		var size := ThemeDB.fallback_font.get_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		var card := Rect2(left + 18, 85, maxf(438.0, size.x + 28), 36)
		Art.card(self, card, Art.ORANGE if hint_left > 0.0 else Art.PAPER)
		label(card.position + Vector2(12, 24), tip, 15, Art.PAPER)


func diamond(at: Vector2, radius: float, ink: Color, filled: bool) -> void:
	var points := PackedVector2Array([at + Vector2(0, -radius), at + Vector2(radius, 0),
		at + Vector2(0, radius), at + Vector2(-radius, 0)])
	if filled:
		draw_colored_polygon(points, ink)
	else:
		points.append(points[0])
		draw_polyline(points, ink, 2, true)
