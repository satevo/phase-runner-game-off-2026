extends Node2D

signal switched(section: int, timed: bool, clock: float, frame: int)
signal reward_used(section: int, time: float)
signal effect_used(section: int, bit: int, time: float)
signal music_changed(section: int, bar: int, clock: float)

enum Cue { BLUE, LEAD, ORANGE, OPEN, POWERED }
enum FinaleCue { NONE, PREVIEW, COIL_AHEAD, COIL_READY, AIRLOCK_AHEAD, AIRLOCK_READY, RESUME_HOLD, RELEASE_AHEAD, RELEASE_READY, LAND, LOWER }

const Course = preload("res://phase023_course.gd")
const Song = preload("res://phase023_music.gd")
const RUN_SPEED := 250.0
const BURST_SPEED := 560.0
const GRAVITY := 1450.0
const JUMP_SPEED := 620.0
const GLIDE_FALL := 32.0
const FINALE := 9
const RELEASE_DIAMOND := 1328.0
const RELEASE_APPROACH := RELEASE_DIAMOND - 12.0
const LEFT := &"phase023_left"
const RIGHT := &"phase023_right"
const JUMP := &"phase023_jump"
const SKY := Color("131823")
const PAPER := Color("fff2d8")
const ORANGE := Color("ffb675")
const BLUE := Color("78cef5")


class SectionState:
	var shutter: StaticBody2D
	var breakers: Array[StaticBody2D] = []
	var opened := false
	var timed := false
	var used := false
	var effects := 0


var states: Array[SectionState] = []
var player: CharacterBody2D
var camera: Camera2D
var music: AudioStreamPlayer
var effect: AudioStreamPlayer
var finale: AudioStreamPlayer
var arrangement: AudioStreamSynchronized
var score_variant: AudioStreamSynchronized
var confirmations: Array[AudioStreamWAV] = []
var mix: Array[float] = []
var music_section := 0
var requested_section := 0
var last_bar := -1
var raw_position := 0.0
var playback_wraps := 0
var music_clock := 0.0
var elapsed := 0.0
var silent_clock := false
var started := false
var launched := false
var paused := false
var finished := false
var muted := false
var section := 0
var checkpoint := Vector2(Course.START, Course.FLOOR - 16.0)
var shift_pending := false
var shift_clock := 0.0
var shift_held := false
var jump_buffer := 0.0
var coyote := 0.0
var belt_running := false
var belt_carry_left := 0.0
var spring_flying := false
var draft_running := false
var burst_left := 0.0
var gliding := false
var retries := 0
var hint := ""
var hint_left := 0.0


func _ready() -> void:
	for binding in [[LEFT, KEY_A, KEY_LEFT], [RIGHT, KEY_D, KEY_RIGHT], [JUMP, KEY_SPACE, KEY_UP]]:
		InputMap.add_action(binding[0])
		for key in [binding[1], binding[2]]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(binding[0], event)
	for index in Course.SECTIONS.size():
		build_section(index)
		mix.append(1.0 if index == 0 else 0.0)
		confirmations.append(Song.confirmation(index, true))
	confirmations.append(Song.confirmation(0, false))
	player = CharacterBody2D.new()
	player.floor_snap_length = 5.0
	shape(player, Vector2(24, 32))
	add_child(player)
	player.position = checkpoint
	camera = Camera2D.new()
	add_child(camera)
	update_camera()
	arrangement = score_variant if score_variant != null else Song.arrangement()
	music = audio_player(arrangement, -10.0)
	effect = audio_player(null, -12.0)
	finale = audio_player(Song.resolve(), -10.0)
	silent_clock = DisplayServer.get_name() == "headless"


func audio_player(stream: AudioStream, gain: float) -> AudioStreamPlayer:
	var node := AudioStreamPlayer.new()
	node.stream = stream
	node.volume_db = gain
	node.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	add_child(node)
	return node


func _exit_tree() -> void:
	for action in [LEFT, RIGHT, JUMP]:
		InputMap.erase_action(action)


func build_section(index: int) -> void:
	var spec: Dictionary = Course.SECTIONS[index]
	var state := SectionState.new()
	for world in Course.decks(index):
		var deck := solid(world)
		deck.set_meta(&"safe_point", world.position + Vector2(23.0, -16.0))
	state.shutter = solid(Course.world_rect(index, Course.SHUTTER))
	for blocker in spec.get("blockers", []):
		var hazard := solid(Course.world_rect(index, blocker))
		hazard.set_meta(&"hazard", true)
		state.breakers.append(hazard)
	states.append(state)


func solid(rect: Rect2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	shape(body, rect.size)
	add_child(body)
	return body


func shape(body: PhysicsBody2D, size: Vector2) -> void:
	var node := CollisionShape2D.new()
	var bounds := RectangleShape2D.new()
	bounds.size = size
	node.shape = bounds
	body.add_child(node)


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
			if launched and not paused and not finished and not shift_held:
				shift_held = true
				shift_clock = music_clock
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
				effect.volume_db = -80.0 if muted else -12.0
				finale.volume_db = music.volume_db


func set_paused(value: bool) -> void:
	if not started or finished:
		return
	paused = value
	music.stream_paused = value
	effect.stream_paused = value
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
	section = 0
	checkpoint = Vector2(Course.START, Course.FLOOR - 16.0)
	elapsed = 0.0
	music_clock = 0.0
	raw_position = 0.0
	playback_wraps = 0
	music_section = 0
	requested_section = 0
	last_bar = -1
	retries = 0
	hint_left = 0.0
	for i in states.size():
		set_switch(i, false, false)
		mix[i] = 1.0 if i == 0 else 0.0
	music.stop()
	effect.stop()
	finale.stop()
	reset_runner()
	apply_mix()
	queue_redraw()


func reset_runner() -> void:
	player.position = checkpoint
	player.velocity = Vector2.ZERO
	belt_running = false
	belt_carry_left = 0.0
	spring_flying = false
	draft_running = false
	burst_left = 0.0
	gliding = false
	shift_pending = false
	jump_buffer = 0.0
	coyote = 0.0
	update_camera()


func retry(message: String) -> void:
	retries += 1
	section = Course.section_at(checkpoint.x)
	var state := states[section]
	var local_x := checkpoint.x - float(Course.STARTS[section])
	if local_x < Course.SWITCH.x:
		set_switch(section, false, false)
	elif is_equal_approx(local_x, Course.APPROACH_CHECKPOINT):
		set_switch(section, state.opened, state.timed)
	else:
		var pockets: Array = Course.SECTIONS[section].get("bursts", [])
		for i in pockets.size():
			if local_x < pockets[i].end.x:
				state.effects &= ~(Course.BURST << i)
		state.used = (state.effects & int(Course.SECTIONS[section].required)) == int(Course.SECTIONS[section].required)
	reset_runner()
	show_hint(message)


func show_hint(message: String) -> void:
	hint = message
	hint_left = 1.5


func set_switch(index: int, opened: bool, timed: bool) -> void:
	var state := states[index]
	state.opened = opened
	state.timed = timed
	state.used = false
	state.effects = 0
	state.shutter.collision_layer = int(not opened)
	for hazard in state.breakers:
		hazard.collision_layer = int(not timed)


func local_position() -> float:
	return player.position.x - float(Course.STARTS[section])


func inside(x: float, bounds: Vector2) -> bool:
	return x >= bounds.x and x <= bounds.y


func near_switch() -> bool:
	return inside(local_position(), Course.SWITCH) and player.position.y >= 450.0


func accent_offset(clock: float) -> float:
	return fposmod(clock + Song.CADENCE * 0.5, Song.CADENCE) - Song.CADENCE * 0.5


func ready_at(clock: float) -> bool:
	var offset := accent_offset(clock)
	return offset >= -Song.EARLY and offset <= Song.LATE


func cue_state(index: int) -> Cue:
	var state := states[index]
	if state.opened:
		return Cue.POWERED if state.timed else Cue.OPEN
	return song_cue()


func song_cue() -> Cue:
	if not launched:
		return Cue.BLUE
	if ready_at(music_clock):
		return Cue.ORANGE
	var offset := accent_offset(music_clock)
	if offset < -Song.EARLY and offset >= -Song.LEAD:
		return Cue.LEAD
	return Cue.BLUE


func apply_shift() -> void:
	var state := states[section]
	if state.opened:
		if state.timed and not player.is_on_floor():
			activate_burst()
		return
	if not near_switch():
		show_hint("SHIFT ON THE STRIPED APPROACH")
		return
	var timed := ready_at(shift_clock)
	set_switch(section, true, timed)
	show_hint(Course.SECTIONS[section].reward if timed else "BLUE LINE OPEN")
	if not silent_clock:
		effect.stream = confirmations[section if timed else states.size()]
		effect.play()
	switched.emit(section, timed, shift_clock, Engine.get_physics_frames())


func activate_burst() -> void:
	var spec: Dictionary = Course.SECTIONS[section]
	var pockets: Array = spec.get("bursts", [])
	var pos := Vector2(local_position(), player.position.y)
	for i in pockets.size():
		var bit := Course.BURST << i
		if pockets[i].has_point(pos) and (states[section].effects & bit) == 0:
			burst_left = spec.burst_time
			player.velocity.x = BURST_SPEED
			player.velocity.y = minf(player.velocity.y, -180.0)
			use_effect(bit, "AIR BURST %d/%d" % [i + 1, pockets.size()] if pockets.size() > 1 else "AIR BURST")
			return


func use_effect(bit: int, message: String) -> void:
	var state := states[section]
	if (state.effects & bit) != 0:
		return
	state.effects |= bit
	if not message.is_empty():
		show_hint(message)
	effect_used.emit(section, bit, elapsed)
	var required: int = Course.SECTIONS[section].required
	if (state.effects & required) == required:
		state.used = true
		reward_used.emit(section, elapsed)


func update_clock(delta: float) -> void:
	if silent_clock:
		music_clock += delta
		return
	var position := music.get_playback_position()
	if position < raw_position - Song.THEME_TIME * 0.5:
		playback_wraps += 1
	raw_position = position
	var played := position + playback_wraps * Song.THEME_TIME
	music_clock = maxf(music_clock, played + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency())


func move_runner(delta: float) -> void:
	if Input.is_action_just_pressed(JUMP):
		jump_buffer = 0.104
	else:
		jump_buffer = maxf(jump_buffer - delta, 0.0)
	var grounded := player.is_on_floor()
	coyote = 0.090 if grounded else maxf(coyote - delta, 0.0)
	var direction := Input.get_axis(LEFT, RIGHT)
	var spec: Dictionary = Course.SECTIONS[section]
	var powered := states[section].timed
	var local_x := local_position()
	var feet := player.position.y + 16.0
	var belt := active_belt(spec, local_x, feet) if powered and grounded and direction > 0.0 else -1
	var draft: Vector3 = spec.get("draft", Vector3.ZERO)
	var glide: Vector2 = spec.get("glide", Vector2.ZERO)
	var speed := RUN_SPEED
	belt_running = belt >= 0
	# A short entry nozzle feeds the recessed vent. Leaving the floor breaks its push.
	var enters_draft := draft_running or local_x <= float(spec.get("nozzle_end", draft.y))
	draft_running = powered and grounded and direction > 0.0 and draft != Vector3.ZERO and on_strip(local_x, feet, draft) and enters_draft
	gliding = powered and not grounded and glide != Vector2.ZERO and inside(local_x, glide) and Input.is_action_pressed(JUMP)
	if belt_running:
		speed = spec.belt_speed
		use_effect(Course.BELT << belt, "")
	if belt_carry_left > 0.0:
		speed = spec.belt_speed
		belt_carry_left = maxf(belt_carry_left - delta, 0.0)
	if draft_running:
		speed = spec.draft_speed
		use_effect(Course.DRAFT, "")
	if gliding:
		speed = spec.glide_speed
	if spring_flying:
		speed = spec.spring_speed
	if burst_left > 0.0:
		speed = BURST_SPEED
		burst_left = maxf(burst_left - delta, 0.0)
	player.velocity.x = move_toward(player.velocity.x, speed * direction, 2250.0 * delta)
	player.velocity.y += GRAVITY * delta
	if jump_buffer > 0.0 and coyote > 0.0:
		take_off(spec, powered and grounded, belt, local_x, feet, direction)
	if gliding and player.velocity.y > GLIDE_FALL:
		player.velocity.y = GLIDE_FALL
		use_effect(Course.GLIDE, "" if section == FINALE else "GLIDING / RELEASE AT THE CHEVRONS")
	player.move_and_slide()
	player.position.x = maxf(player.position.x, 36.0)
	if player.is_on_floor():
		burst_left = 0.0
		belt_carry_left = 0.0
		spring_flying = false


func on_strip(local_x: float, feet: float, strip: Vector3) -> bool:
	return inside(local_x, Vector2(strip.x, strip.y)) and absf(feet - strip.z) < 4.0


func active_belt(spec: Dictionary, local_x: float, feet: float) -> int:
	var belts: Array = spec.get("belts", [])
	var heights: Array = spec.get("belt_floor", [Course.FLOOR])
	for i in belts.size():
		if inside(local_x, belts[i]) and absf(feet - float(heights[i])) < 4.0:
			return i
	return -1


func take_off(spec: Dictionary, powered: bool, belt: int, local_x: float, feet: float, direction: float) -> void:
	jump_buffer = 0.0
	coyote = 0.0
	player.velocity.y = -JUMP_SPEED
	if belt >= 0 and absf(player.velocity.x) >= float(spec.belt_speed) - 30.0:
		belt_carry_left = spec.get("belt_carry", 0.0)
	if not powered:
		return
	var springs: Array = spec.get("springs", [])
	for i in springs.size():
		if on_strip(local_x, feet, springs[i]):
			player.velocity.y = -float(spec.spring_heights[i])
			player.velocity.x = float(spec.spring_speed) * direction
			spring_flying = true
			use_effect(Course.SPRING << i, "SPRING %d/%d" % [i + 1, springs.size()] if springs.size() > 1 else "SPRING VAULT")
			return


func track_progress() -> void:
	var entered := Course.section_at(player.position.x)
	if entered != section:
		section = entered
		burst_left = 0.0
		belt_carry_left = 0.0
		spring_flying = false
		requested_section = maxi(requested_section, section)
	var grounded := player.is_on_floor()
	for i in player.get_slide_collision_count():
		var collision := player.get_slide_collision(i)
		var collider := collision.get_collider() as StaticBody2D
		if collider == null:
			continue
		if collider.has_meta(&"hazard"):
			retry("TEETH / JUMP FROM THE LIT EDGE")
			return
		if collision.get_normal().y < -0.7 and collider.has_meta(&"safe_point"):
			var safe: Vector2 = collider.get_meta(&"safe_point")
			if safe.x > checkpoint.x and player.position.x >= safe.x:
				checkpoint = safe
	if grounded:
		advance_approach_checkpoint()
	if player.position.y > 705.0:
		retry("PIT / JUMP FROM THE LIT EDGE")
	elif player.position.x >= Course.EXIT and grounded:
		finished = true
		music.stop()
		if not silent_clock:
			finale.play()


func advance_approach_checkpoint() -> void:
	var state := states[section]
	var x := local_position()
	var safe_x := Course.APPROACH_CHECKPOINT if state.opened else Course.SWITCH.x - 32.0
	var limit := 657.0 if state.opened else Course.SWITCH.x
	var world_x := float(Course.STARTS[section]) + safe_x
	if x >= safe_x and x < limit and world_x > checkpoint.x:
		checkpoint = Vector2(world_x, Course.FLOOR - 16.0)


func update_music(delta: float) -> void:
	var bar := floori(music_clock / Song.BAR)
	if bar > last_bar:
		last_bar = bar
		if requested_section > music_section:
			music_section = requested_section
			music_changed.emit(music_section, bar, music_clock)
	for i in mix.size():
		mix[i] = move_toward(mix[i], float(i == music_section), delta * 12.0)
	apply_mix()


func apply_mix() -> void:
	for i in mix.size():
		arrangement.set_sync_stream_volume(i, linear_to_db(maxf(mix[i], 0.0001)))


func update_camera() -> void:
	camera.position = Vector2(clampf(player.position.x + 266.0, 576.0, Course.END - 576.0), 360.0)


func _physics_process(delta: float) -> void:
	if not started or paused or finished:
		return
	if not launched:
		if Input.get_axis(LEFT, RIGHT) <= 0.0:
			return
		launched = true
		if not silent_clock:
			music.play()
	elapsed += delta
	update_clock(delta)
	if shift_pending:
		shift_pending = false
		apply_shift()
	move_runner(delta)
	track_progress()
	update_music(delta)
	hint_left = maxf(hint_left - delta, 0.0)
	update_camera()
	queue_redraw()


func label(at: Vector2, words: String, size: int, color := PAPER) -> void:
	draw_string(ThemeDB.fallback_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func draw_structure() -> void:
	var left := maxi(0, floori((camera.position.x - 600.0) / 165.0) * 165)
	var right := mini(int(Course.END), ceili((camera.position.x + 600.0) / 165.0) * 165)
	draw_rect(Rect2(left, 0, right - left, 720), SKY)
	draw_rect(Rect2(left, 283, right - left, 437), Color("1a2430"))
	for x in range(left, right, 165):
		var color: Color = Course.SECTIONS[Course.section_at(x)].color
		draw_rect(Rect2(x + 16, 125, 20, 554), Color("263543"))
		draw_line(Vector2(x + 34, 140), Vector2(x + 128, 46), Color("303a4b"), 8.0)
		draw_circle(Vector2(x + 25, 286), 5.0, color.darkened(0.60))
		draw_line(Vector2(x + 10, 680), Vector2(x + 36, 718), Color("443240"), 6.0)
	for y in [144, 291, 665]:
		draw_line(Vector2(left, y), Vector2(right, y), Color("37404d"), 2.0)


func draw_deck(rect: Rect2, color: Color) -> void:
	draw_rect(rect, Color("2a3b44"))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), color)
	draw_line(rect.position + Vector2(0, 32), Vector2(rect.end.x, rect.position.y + 32), Color("42606a"), 2.0)
	for x in range(int(rect.position.x) + 12, int(rect.end.x) - 9, 42):
		draw_line(Vector2(x, rect.position.y + 43), Vector2(x + 19, rect.end.y - 9), Color("344852"), 5.0)


func diamond(at: Vector2, radius: float, color: Color, filled: bool) -> void:
	var points := PackedVector2Array([at + Vector2(0, -radius), at + Vector2(radius, 0),
		at + Vector2(0, radius), at + Vector2(-radius, 0), at + Vector2(0, -radius)])
	if filled:
		draw_colored_polygon(points.slice(0, 4), color)
	else:
		draw_polyline(points, color, 2.0, true)


func draw_switch(index: int) -> void:
	var state := states[index]
	var cue := cue_state(index)
	var x := float(Course.STARTS[index])
	var at := Vector2(x + Course.SWITCH.x - 44, 438)
	var amber := cue in [Cue.ORANGE, Cue.POWERED]
	var color := ORANGE if amber else BLUE
	var structure := ORANGE if state.timed else BLUE
	var plate := Rect2(at - Vector2(27, 29), Vector2(153, 57))
	draw_rect(plate, SKY)
	draw_rect(plate, structure.darkened(0.36), false, 2.0)
	if amber:
		diamond(at, 14, color, true)
	else:
		draw_rect(Rect2(at - Vector2(9, 9), Vector2(18, 18)), BLUE)
		if cue == Cue.LEAD:
			var swell := inverse_lerp(-Song.LEAD, -Song.EARLY, accent_offset(music_clock))
			diamond(at, lerpf(14.0, 22.0, swell), ORANGE, false)
	var message := "SHIFT / BONUS" if amber else "SHIFT / OPEN"
	if state.opened:
		message = "POWERED" if state.timed else "OPEN"
	label(at + Vector2(26, 6), message, 15, color)
	for px in range(int(x + Course.SWITCH.x), int(x + Course.SWITCH.y), 16):
		draw_line(Vector2(px, 553), Vector2(px + 9, 568), structure, 4.0)
	draw_circle(Vector2(x + Course.SWITCH_CENTER, 549), 4.5, PAPER)
	var gate := Course.world_rect(index, Course.SHUTTER)
	var shown := gate if not state.opened else Rect2(gate.position - Vector2(0, 67), Vector2(gate.size.x, 26))
	draw_line(at + Vector2(128, -9), shown.position + Vector2(0, 10), structure.darkened(0.58), 3.0)
	draw_rect(shown, Color("3a4652"))
	draw_rect(shown, structure, false, 2.0)
	for y in range(int(shown.position.y) + 7, int(shown.end.y) - 5, 15):
		draw_line(Vector2(shown.position.x + 4, y), Vector2(shown.end.x - 3, y + 5), structure.darkened(0.35), 3.0)


func draw_jump(at: Vector2, color: Color) -> void:
	draw_rect(Rect2(at - Vector2(15, 3), Vector2(30, 5)), color)
	for i in 3:
		var base := at + Vector2(float(i - 1) * 8.0, 8.0)
		draw_polyline(PackedVector2Array([base + Vector2(-3, 4), base, base + Vector2(3, 4)]), color, 2.0)


func draw_reward(index: int) -> void:
	var spec: Dictionary = Course.SECTIONS[index]
	var state := states[index]
	var x := float(Course.STARTS[index])
	var lit := ORANGE if state.timed else Color("715c56")
	var belts: Array = spec.get("belts", [])
	for i in belts.size():
		var belt: Vector2 = belts[i]
		var y: float = spec.get("belt_floor", [Course.FLOOR])[i]
		draw_rect(Rect2(x + belt.x, y - 13, belt.y - belt.x, 12), lit.darkened(0.61))
		var phase := int(elapsed * 108.0) % 31 if state.timed else 0
		for tooth in range(int(x + belt.x) + phase, int(x + belt.y) - 12, 31):
			draw_polyline(PackedVector2Array([Vector2(tooth, y - 12), Vector2(tooth + 10, y - 7), Vector2(tooth, y - 2)]), lit, 2.0)
		if state.timed:
			label(Vector2(x + belt.x, y - 44), "CARRY THIS JUMP" if belts.size() > 1 else "RUN THROUGH THE BELT", 15, lit)
	for pad: Vector3 in spec.get("springs", []):
		var width := pad.y - pad.x
		draw_rect(Rect2(x + pad.x, pad.z - 8, width, 11), lit.darkened(0.54))
		var coil := PackedVector2Array()
		for i in 9:
			coil.append(Vector2(x + pad.x + i * width / 8.0, pad.z - 2 - 13 * (i % 2)))
		draw_polyline(coil, lit, 3.0, true)
		if state.timed and index != FINALE:
			label(Vector2(x + pad.x - 13, pad.z - 39), "SPRING JUMP", 15, lit)
	draw_traps(index, state, lit)
	if spec.has("glide"):
		draw_glide(x, spec.glide, state.timed, lit, index != FINALE)
	var pockets: Array = spec.get("bursts", [])
	for i in pockets.size():
		var portal := Course.world_rect(index, pockets[i])
		var spent := (state.effects & (Course.BURST << i)) != 0
		if index == FINALE:
			draw_rect(portal, lit.darkened(0.72 if spent else 0.35), false, 3.0)
			if not spent:
				var mark := Rect2(portal.get_center() - Vector2(8, 8), Vector2(16, 16))
				draw_rect(mark, lit, false, 3.0)
		else:
			draw_rect(portal, lit.darkened(0.35), false, 3.0)
			diamond(portal.get_center(), 11.0, lit, spent)
		if state.timed and index != FINALE:
			var prompt := "SHIFT IN AIR %d/%d" % [i + 1, pockets.size()] if pockets.size() > 1 else "SHIFT IN AIR"
			label(portal.position + Vector2(-22, -16), prompt, 15, lit)


func draw_traps(index: int, state: SectionState, lit: Color) -> void:
	var spec: Dictionary = Course.SECTIONS[index]
	for blocker: Rect2 in spec.get("blockers", []):
		var rect := Course.world_rect(index, blocker)
		if state.timed:
			rect.position.y += rect.size.y + 6.0
		draw_rect(rect, Color("583c46"))
		for i in 3:
			var left := rect.position + Vector2(rect.size.x / 3.0 * i, 3)
			draw_colored_polygon(PackedVector2Array([left, left + Vector2(7, -11), left + Vector2(14, 0)]), lit)
	if spec.has("draft") and state.timed:
		var draft: Vector3 = spec.draft
		var x := float(Course.STARTS[index])
		var message := "STAY LOW IN THE DRAFT"
		if spec.has("nozzle_end"):
			draw_rect(Rect2(x + draft.x, draft.z - 9, float(spec.nozzle_end) - draft.x, 9), lit)
			message = "DROP ONTO THE NOZZLE"
		label(Vector2(x + draft.x + 8, draft.z - 45), message, 15, lit)
		var advance := int(elapsed * 190.0) % 42
		for px in range(int(x + draft.x) + advance, int(x + draft.y) - 20, 42):
			draw_line(Vector2(px, draft.z - 18), Vector2(px + 18, draft.z - 18), ORANGE, 2.0)
			draw_line(Vector2(px + 10, draft.z - 11), Vector2(px + 28, draft.z - 11), Color(ORANGE, 0.53), 2.0)


func draw_glide(x: float, zone: Vector2, timed: bool, lit: Color, show_labels: bool) -> void:
	var rect := Rect2(x + zone.x, 293, zone.y - zone.x, 212)
	draw_rect(rect, Color(lit, 0.10 if timed else 0.024))
	for px in range(int(rect.position.x) + 18, int(rect.end.x), 38):
		draw_line(Vector2(px, 506), Vector2(px, 314), Color(lit, 0.25 if timed else 0.11), 2.0)
	if timed and show_labels:
		label(rect.position + Vector2(0, -14), "HOLD JUMP TO GLIDE", 16, lit)
		label(Vector2(rect.end.x - 94, 394), "RELEASE", 16, lit)
		diamond(Vector2(rect.end.x - 19, 408), 12.0, lit, true)


func draw_section(index: int) -> void:
	var spec: Dictionary = Course.SECTIONS[index]
	var state := states[index]
	var x := float(Course.STARTS[index])
	var color: Color = spec.color
	var name_plate := Rect2(x + 43, 252, 227, 51)
	draw_rect(name_plate, Color("202c36"))
	draw_rect(name_plate, color.darkened(0.46), false, 2.0)
	label(name_plate.position + Vector2(13, 33), spec.name, 23, color)
	for deck in Course.decks(index):
		draw_deck(deck, color.darkened(0.33))
	draw_switch(index)
	draw_reward(index)
	for i in spec.marks.size():
		if spec.has("draft") and state.timed and i < spec.marks.size() - 1:
			continue
		draw_jump(spec.marks[i] + Vector2(x, 0), color)
	if launched and Course.section_at(checkpoint.x) == index:
		draw_circle(checkpoint + Vector2(0, 26), 4.0, BLUE)


func visible_hint() -> String:
	if hint_left <= 0.0:
		return ""
	if section == FINALE and hint in ["BLUE LINE OPEN", "SPRING VAULT", "AIR BURST", Course.SECTIONS[FINALE].reward]:
		return ""
	return hint


func draw_runner(message: String) -> void:
	var at := player.position
	var powered := belt_running or belt_carry_left > 0.0 or spring_flying or draft_running or burst_left > 0.0 or gliding
	var ink := ORANGE if powered else BLUE
	var stride := sin(elapsed * absf(player.velocity.x) * 0.086) * 6.0 if player.is_on_floor() else 4.0
	if absf(player.velocity.x) > 170.0:
		var facing := signf(player.velocity.x)
		for i in range(5 if powered else 3):
			var trail := at - Vector2(facing * float(18 + i * 11), float(i * 3))
			draw_line(trail, trail - Vector2(facing * 7.0, 0), ink.darkened(0.24 + i * 0.13), 2.0)
	draw_line(at + Vector2(-4, 7), at + Vector2(-5 + stride, 15), PAPER, 3.0)
	draw_line(at + Vector2(4, 7), at + Vector2(5 - stride, 15), PAPER, 3.0)
	draw_rect(Rect2(at - Vector2(8, 9), Vector2(16, 18)), ink)
	draw_rect(Rect2(at - Vector2(7, 15), Vector2(14, 9)), PAPER)
	draw_rect(Rect2(at + Vector2(2, -13), Vector2(7, 4)), SKY)
	if not message.is_empty():
		var banner := at + Vector2(-97.0, -47.0)
		var width := ThemeDB.fallback_font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_rect(Rect2(banner - Vector2(7, 16), Vector2(width + 14, 23)), SKY)
		label(banner, message, 15, ORANGE if states[section].timed else BLUE)


func draw_exit() -> void:
	var at := Vector2(Course.EXIT - 38, 407)
	var color := ORANGE if finished else BLUE
	for i in range(4):
		var spread := Vector2(8, 8) * i
		draw_rect(Rect2(at - spread, Vector2(82, 143) + spread * 2.0), color.darkened(0.17 + i * 0.13), false, 2.0)
	label(at - Vector2(0, 10), "EXIT", 21, color)


func draw_song_cue() -> void:
	if not launched:
		return
	var cue := song_cue()
	var at := camera.position + Vector2(-149, -328)
	var box := Rect2(at, Vector2(298, 65))
	draw_rect(box, SKY)
	draw_rect(box, BLUE.darkened(0.43), false, 2.0)
	var center := at + Vector2(28, 30)
	if cue == Cue.ORANGE:
		diamond(center, 14, ORANGE, true)
	else:
		draw_rect(Rect2(center - Vector2(8, 8), Vector2(16, 16)), BLUE)
		if cue == Cue.LEAD:
			var swell := inverse_lerp(-Song.LEAD, -Song.EARLY, accent_offset(music_clock))
			diamond(center, lerpf(12.0, 20.0, swell), ORANGE, false)
	var text := "ORANGE / BONUS" if cue == Cue.ORANGE else "BLUE / OPEN"
	label(at + Vector2(52, 35), text, 17, ORANGE if cue == Cue.ORANGE else BLUE)
	var beat_in_bar := floori(fposmod(music_clock, Song.BAR) / Song.BEAT)
	for i in 4:
		var dot := at + Vector2(208 + 19 * i, 30)
		if i == 0:
			diamond(dot, 5.0, ORANGE if beat_in_bar == i else ORANGE.darkened(0.54), true)
		else:
			draw_circle(dot, 4.0, BLUE if beat_in_bar == i else BLUE.darkened(0.58))


func finale_cue() -> FinaleCue:
	if not launched or paused or finished or section != FINALE:
		return FinaleCue.NONE
	var state := states[FINALE]
	var local_x := local_position()
	var spec: Dictionary = Course.SECTIONS[FINALE]
	var pad: Vector3 = spec.springs[0]
	if not state.opened:
		return FinaleCue.PREVIEW
	if not state.timed:
		return FinaleCue.LOWER if local_x < pad.y else FinaleCue.NONE
	var grounded := player.is_on_floor()
	if (state.effects & Course.SPRING) == 0:
		if grounded and on_strip(local_x, player.position.y + 16.0, pad):
			return FinaleCue.COIL_READY
		if local_x < pad.y:
			return FinaleCue.COIL_AHEAD
		return FinaleCue.LOWER if local_x < spec.decks[-2].position.x else FinaleCue.NONE
	if grounded:
		return FinaleCue.LOWER if local_x < spec.decks.back().position.x else FinaleCue.NONE
	if local_x >= spec.glide.y:
		return FinaleCue.LAND
	var held := Input.is_action_pressed(JUMP)
	if local_x >= RELEASE_APPROACH:
		return FinaleCue.RELEASE_READY if held else FinaleCue.LAND
	if not held:
		return FinaleCue.RESUME_HOLD
	var pocket: Rect2 = spec.bursts[0]
	if (state.effects & Course.BURST) == 0 and local_x < pocket.end.x:
		return FinaleCue.AIRLOCK_READY if pocket.has_point(Vector2(local_x, player.position.y)) else FinaleCue.AIRLOCK_AHEAD
	return FinaleCue.RELEASE_AHEAD


func finale_instruction(cue: FinaleCue) -> String:
	match cue:
		FinaleCue.PREVIEW: return "AFTER ORANGE SHIFT"
		FinaleCue.COIL_AHEAD: return "HOLD SPACE AT THE SPRING"
		FinaleCue.COIL_READY: return "HOLD SPACE NOW"
		FinaleCue.AIRLOCK_AHEAD: return "HOLD SPACE  /  SHIFT AT THE AIRLOCK"
		FinaleCue.AIRLOCK_READY: return "PRESS SHIFT  /  KEEP SPACE HELD"
		FinaleCue.RESUME_HOLD: return "HOLD SPACE AGAIN TO GLIDE"
		FinaleCue.RELEASE_AHEAD:
			var burst := (states[FINALE].effects & Course.BURST) != 0
			return "BURST FIRED  /  RELEASE AT THE DIAMOND" if burst else "RELEASE SPACE AT THE DIAMOND"
		FinaleCue.RELEASE_READY: return "RELEASE SPACE NOW"
		FinaleCue.LAND: return "LAND AT THE EXIT"
		FinaleCue.LOWER: return "LOWER ROUTE  /  FOLLOW THE FLOOR MARKS"
	return ""


func draw_finale_guide(cue: FinaleCue, feedback: String) -> void:
	if cue == FinaleCue.NONE:
		return
	var at := camera.position + Vector2(-244, -250)
	if cue == FinaleCue.LOWER:
		draw_rect(Rect2(at, Vector2(488, 42)), SKY)
		draw_rect(Rect2(at, Vector2(488, 42)), BLUE.darkened(0.42), false, 2.0)
		label(at + Vector2(15, 27), finale_instruction(cue) if feedback.is_empty() else feedback, 18, BLUE)
		return
	var box := Rect2(at, Vector2(488, 83 if feedback.is_empty() else 108))
	draw_rect(box, SKY)
	draw_rect(box, ORANGE.darkened(0.40), false, 2.0)
	var active := -1
	if cue in [FinaleCue.COIL_READY, FinaleCue.RESUME_HOLD]:
		active = 0
	elif cue == FinaleCue.AIRLOCK_READY:
		active = 1
	elif cue == FinaleCue.RELEASE_READY:
		active = 2
	var state := states[FINALE]
	var released := cue == FinaleCue.LAND and not Input.is_action_pressed(JUMP)
	var done := [(state.effects & Course.SPRING) != 0, (state.effects & Course.BURST) != 0, released]
	var words := ["HOLD SPACE", "AIR SHIFT", "RELEASE SPACE"]
	for i in words.size():
		var cell := at + Vector2(12 + i * 156, 8)
		var color := ORANGE if i == active or done[i] else PAPER
		if i == active:
			draw_rect(Rect2(cell, Vector2(149, 32)), ORANGE.darkened(0.72))
			draw_rect(Rect2(cell, Vector2(149, 32)), ORANGE, false, 2.0)
		var icon := cell + Vector2(13, 17)
		var filled: bool = i == active or done[i]
		if i == 0:
			draw_circle(icon, 5.0, color, filled, -1.0 if filled else 2.0)
		elif i == 1:
			draw_rect(Rect2(icon - Vector2(5, 5), Vector2(10, 10)), color, filled, -1.0 if filled else 2.0)
		else:
			diamond(icon, 6.0, color, filled)
		label(cell + Vector2(25, 23), words[i], 15, color)
	label(at + Vector2(14, 66), finale_instruction(cue), 18, ORANGE if active >= 0 else PAPER)
	if not feedback.is_empty():
		var status := "PIT / BACK AT CHECKPOINT" if feedback == "PIT / JUMP FROM THE LIT EDGE" else feedback
		draw_line(at + Vector2(14, 76), at + Vector2(474, 76), BLUE.darkened(0.60), 1.0)
		label(at + Vector2(14, 96), status, 15, BLUE)


func draw_finale_markers(cue: FinaleCue) -> void:
	if cue == FinaleCue.NONE or cue == FinaleCue.PREVIEW or cue == FinaleCue.LOWER:
		return
	var spec: Dictionary = Course.SECTIONS[FINALE]
	var x := float(Course.STARTS[FINALE])
	if cue in [FinaleCue.COIL_AHEAD, FinaleCue.COIL_READY]:
		var pad: Vector3 = spec.springs[0]
		var at := Vector2(x + (pad.x + pad.y) * 0.5, pad.z - 26)
		var filled := cue == FinaleCue.COIL_READY
		draw_circle(at, 9.0, ORANGE, filled, -1.0 if filled else 3.0, true)
	elif cue in [FinaleCue.AIRLOCK_AHEAD, FinaleCue.AIRLOCK_READY]:
		var pocket := Course.world_rect(FINALE, spec.bursts[0])
		var color := ORANGE if cue == FinaleCue.AIRLOCK_READY else ORANGE.darkened(0.33)
		draw_rect(pocket.grow(4.0), color, false, 4.0)
	if cue in [FinaleCue.RELEASE_AHEAD, FinaleCue.RELEASE_READY]:
		var color := ORANGE if cue == FinaleCue.RELEASE_READY else ORANGE.lightened(0.14)
		var at := Vector2(x + RELEASE_DIAMOND, 401)
		draw_line(at - Vector2(0, 78), at + Vector2(0, 90), color.darkened(0.26), 2.0)
		diamond(at, 17.0, color, cue == FinaleCue.RELEASE_READY)


func draw_overlay() -> void:
	if started and not paused and not finished:
		if not launched:
			label(Vector2(54, 453), "HOLD D OR RIGHT TO RUN", 18, BLUE)
		return
	var x := camera.position.x - 304.0
	var card := Rect2(x, 126, 608, 234)
	draw_rect(card, Color("17212b"))
	draw_rect(card, BLUE.darkened(0.42), false, 2.0)
	if finished:
		var mastered := 0
		var timed_gates := 0
		for state in states:
			mastered += int(state.used)
			timed_gates += int(state.timed)
		var resolved := "RESONANCE COMPLETE" if states.back().used else "CIRCUIT CLOSED"
		label(Vector2(x + 24, 190), resolved, 41, ORANGE)
		label(Vector2(x + 24, 239), "%.2fs  /  %d RETRIES" % [elapsed, retries], 21)
		label(Vector2(x + 24, 270), "%d/%d ORANGE GATES  /  %d POWERED LINES" % [timed_gates, states.size(), mastered], 18, ORANGE)
		label(Vector2(x + 24, 307), "ENTER  Run again", 20, BLUE)
	elif paused:
		label(Vector2(x + 24, 204), "PAUSED", 41)
		label(Vector2(x + 24, 273), "ESC  Resume   /   M  Toggle audio", 20, BLUE)
	else:
		label(Vector2(x + 24, 184), "RESONANCE CIRCUIT", 41)
		label(Vector2(x + 24, 228), "A/D or ARROWS  Move    SPACE  Jump    SHIFT  Switch", 19)
		label(Vector2(x + 24, 264), "Follow the song cue. Orange speeds you toward the next gate.", 17, ORANGE)
		label(Vector2(x + 24, 315), "ENTER  Ready   /   R  Retry   /   M  Toggle audio", 18, BLUE)


func _draw() -> void:
	if not is_instance_valid(player):
		return
	draw_structure()
	var first := Course.section_at(camera.position.x - 600.0)
	var last := Course.section_at(camera.position.x + 600.0)
	for index in range(first, last + 1):
		draw_section(index)
	if last == Course.SECTIONS.size() - 1:
		draw_exit()
	var cue := finale_cue()
	var feedback := visible_hint()
	draw_runner(feedback if cue == FinaleCue.NONE else "")
	draw_song_cue()
	draw_finale_markers(cue)
	draw_finale_guide(cue, feedback)
	draw_overlay()
