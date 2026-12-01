extends "res://phase025.gd"

signal gameplay_sound(action: int, clock: float)

const BassSong = preload("res://phase026_audio.gd")
const INK := Color("0b1320")
const PANEL := Color("111e2c")
const EDGE := Color("314b60")
const RAIL := Color("79e2e0")
const SOFT := Color("9ab7c8")

var action_voice: AudioStreamPlayer
var action_sounds: Array[AudioStreamWAV] = []
var feedback_action := -1
var feedback_at := Vector2.ZERO
var feedback_time := -1.0


func _ready() -> void:
	super._ready()
	BassSong.mix_backing(arrangement, mix.size())
	action_voice = audio_player(null, BassSong.ACTION_DB)
	for action in BassSong.Action.size():
		action_sounds.append(BassSong.movement(action))
	effect_used.connect(on_powered_action)
	var overlay := get_children().filter(func(child: Node) -> bool: return child is CanvasLayer).front() as CanvasLayer
	var button := overlay.get_child(0) as Button
	button.add_theme_stylebox_override("normal", button_style(PANEL, EDGE))
	button.add_theme_stylebox_override("hover", button_style(EDGE, RAIL))
	button.add_theme_stylebox_override("pressed", button_style(EDGE, ORANGE))


func button_style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	return style


func apply_mix() -> void:
	for index in mix.size():
		arrangement.set_sync_stream_volume(index,
			linear_to_db(maxf(mix[index], 0.0001) / BassSong.BACKING_SCALE))


func _input(event: InputEvent) -> void:
	var before := muted
	super._input(event)
	if is_instance_valid(action_voice) and muted != before:
		if muted:
			action_voice.stop()
		action_voice.volume_db = -80.0 if muted else BassSong.ACTION_DB


func set_paused(value: bool) -> void:
	super.set_paused(value)
	if paused and is_instance_valid(action_voice):
		action_voice.stop()


func start_run() -> void:
	action_voice.stop()
	feedback_action = -1
	super.start_run()


func retry(message: String) -> void:
	super.retry(message)
	sound_action(BassSong.Action.RETRY)


func open_picker() -> void:
	action_voice.stop()
	super.open_picker()


func on_powered_action(_gate: int, bit: int, _time: float) -> void:
	if bit in [Course.BURST, Course.BURST_TWO]:
		sound_action(BassSong.Action.BURST)


func take_off(spec: Dictionary, powered: bool, belt: int, local_x: float, feet: float, direction: float) -> void:
	super.take_off(spec, powered, belt, local_x, feet, direction)
	sound_action(BassSong.Action.JUMP)


func move_runner(delta: float) -> void:
	var in_air := not player.is_on_floor()
	var impact := player.velocity.y
	super.move_runner(delta)
	if in_air and impact > 115.0 and player.is_on_floor():
		sound_action(BassSong.Action.LAND)


func track_progress() -> void:
	super.track_progress()
	if finished:
		action_voice.stop()


func sound_action(action: BassSong.Action) -> void:
	feedback_action = action
	feedback_time = elapsed
	feedback_at = player.position
	if not muted and not silent_clock:
		action_voice.stream = action_sounds[action]
		action_voice.play()
	gameplay_sound.emit(action, music_clock)


func _draw() -> void:
	if not is_instance_valid(player):
		return
	draw_structure()
	var first := Course.section_at(camera.position.x - 600.0)
	var last := Course.section_at(camera.position.x + 600.0)
	for index in range(first, last + 1):
		draw_section(index)
	if last == FINALE:
		draw_exit()
	var cue := finale_cue()
	var hint_text := visible_hint()
	draw_action_feedback()
	draw_runner(hint_text if cue == FinaleCue.NONE else "")
	draw_finale_markers(cue)
	draw_finale_guide(cue, hint_text)
	if launched and not finished:
		draw_run_hud(cue)
	draw_overlay()


func draw_structure() -> void:
	var left := camera.position.x - 576.0
	var section_ink: Color = Course.SECTIONS[section].color
	for strip in 24:
		var shade := float(strip) / 23.0
		var fill := INK.lerp(Color("172a3b").lerp(section_ink, 0.09), sin(shade * PI))
		draw_rect(Rect2(left - 1, strip * 30, 1154, 31), fill)
	# Distant suspended machinery moves slowly behind the structural ribs.
	var far := fposmod(camera.position.x * 0.15, 246.0)
	for i in range(-1, 6):
		var x := left + i * 246.0 - far
		var block := Color("132537").lerp(section_ink, 0.075)
		draw_colored_polygon(PackedVector2Array([Vector2(x, 430), Vector2(x + 34, 214), Vector2(x + 98, 194),
			Vector2(x + 126, 257), Vector2(x + 218, 266), Vector2(x + 252, 430)]), block)
		for j in 3:
			draw_line(Vector2(x + 48 + 13 * j, 247), Vector2(x + 52 + 13 * j, 301), Color(section_ink, 0.14), 3)
	var middle := fposmod(camera.position.x * 0.42, 292.0)
	for i in range(-1, 5):
		var x := left + i * 292.0 - middle
		var beam := Color("22384a")
		var rib := PackedVector2Array([Vector2(x - 65, 0), Vector2(x + 19, 100), Vector2(x + 70, 191),
			Vector2(x + 58, 525), Vector2(x + 10, 618)])
		draw_polyline(rib, Color("0c1621"), 19.0, true)
		draw_polyline(rib, beam, 7.0, true)
		draw_line(Vector2(x + 66, 231), Vector2(x + 64, 285), Color(section_ink, 0.23), 3)
	var near := fposmod(camera.position.x * 0.68, 183.0)
	for i in range(-1, 8):
		var x := left + i * 183.0 - near
		draw_line(Vector2(x, 510), Vector2(x + 85, 510), Color(section_ink, 0.16), 2)
		draw_line(Vector2(x + 56, 401), Vector2(x + 51, 476), Color("203447"), 3)
	draw_line(Vector2(left, 415), Vector2(left + 1152, 415), Color("203345"), 2)
	draw_line(Vector2(left, 482), Vector2(left + 1152, 482), Color("1c2d3b"), 2)
	draw_rect(Rect2(left, 682, 1152, 38), Color("0b131e"))


func draw_deck(rect: Rect2, color: Color) -> void:
	draw_rect(rect, Color("142631"))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 19.0)), Color("304651"))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), color.lightened(0.20))
	draw_line(rect.position + Vector2(0, 21), rect.position + Vector2(rect.size.x, 21), Color("0a1520"), 2)
	for x in range(int(rect.position.x) + 22, int(rect.end.x) - 52, 92):
		var y := rect.position.y + 34.0
		draw_rect(Rect2(x, y, 58, 18), Color("10212b"))
		draw_line(Vector2(x + 6, y + 13), Vector2(x + 34, y + 13), Color(color, 0.32), 1.5)
		draw_circle(Vector2(x + 49, y + 9), 2.0, Color("435966"))


func draw_runner(message: String) -> void:
	var at := player.position
	var on_deck := player.is_on_floor()
	var powered := belt_running or belt_carry_left > 0.0 or spring_flying or draft_running or burst_left > 0.0 or gliding
	var light := ORANGE if powered else RAIL
	var speed := absf(player.velocity.x)
	var face := -1.0 if player.velocity.x < -5.0 else 1.0
	var stride := sin(elapsed * speed * 0.048) * 8.0 if on_deck and speed > 10.0 else 0.0
	var lift := sin(elapsed * speed * 0.048 + PI * 0.5) * 2.0 if on_deck and speed > 10.0 else 0.0
	if speed > 170.0:
		for i in range(3 if powered else 2):
			var tail := at + Vector2(-face * (14.0 + i * 12.0), 1.0 - i * 3)
			draw_line(tail, tail - Vector2(face * (8.0 + i * 4.0), 0), Color(light, 0.38 - i * 0.08), 2.0, true)
	var ankle_a := at + Vector2(face * (stride - 5.0), 16.0 - maxf(lift, 0.0))
	var ankle_b := at + Vector2(face * (5.0 - stride), 16.0 + minf(lift, 0.0))
	if not on_deck:
		ankle_a = at + Vector2(-face * 11, 12 if gliding else 15)
		ankle_b = at + Vector2(face * 6, 10)
	draw_line(at + Vector2(-4, 4), ankle_a, Color("62849a"), 4, true)
	draw_line(at + Vector2(3, 5), ankle_b, PAPER, 4, true)
	draw_line(ankle_b, ankle_b + Vector2(face * 5, 0), light, 3, true)
	var shell := PackedVector2Array([at + Vector2(-9, -7), at + Vector2(6, -6), at + Vector2(9, 1),
		at + Vector2(4, 9), at + Vector2(-6, 8), at + Vector2(-10, 1)])
	draw_colored_polygon(shell, Color("29465b"))
	draw_polyline(shell, light, 1.5, true)
	draw_line(at + Vector2(face * 4, -3), at + Vector2(face * (8.0 - stride * 0.45), 5.5), PAPER, 3, true)
	var helmet := PackedVector2Array([at + Vector2(-8, -15), at + Vector2(-5, -19), at + Vector2(6, -19),
		at + Vector2(10, -13), at + Vector2(8, -7), at + Vector2(-7, -7)])
	draw_colored_polygon(helmet, PAPER)
	draw_line(at + Vector2(face * 2, -13), at + Vector2(face * 9, -13), INK, 4, true)
	draw_line(at + Vector2(face * 4, -13), at + Vector2(face * 9, -13), light, 1.7, true)
	if not message.is_empty():
		var width := ThemeDB.fallback_font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var x := clampf(at.x - 95.0, camera.position.x - 552.0, camera.position.x + 545.0 - width)
		var banner := Vector2(x, maxf(at.y - 54.0, 211.0))
		draw_plate(Rect2(banner, Vector2(width + 20.0, 28.0)), EDGE)
		label(banner + Vector2(10, 19), message, 14, ORANGE if states[section].timed else RAIL)


func draw_action_feedback() -> void:
	var age := elapsed - feedback_time
	if feedback_action < 0 or age < 0.0 or age > 0.21 or finished:
		return
	var alpha := 1.0 - age / 0.21
	match feedback_action:
		BassSong.Action.LAND:
			var feet := feedback_at + Vector2(0, 15)
			draw_line(feet - Vector2(6 + age * 63, 0), feet + Vector2(6 + age * 63, 0), Color(RAIL, alpha * 0.56), 2)
		BassSong.Action.BURST:
			draw_arc(feedback_at, 10 + age * 84, -1.3, 1.3, 12, Color(ORANGE, alpha * 0.65), 2, true)
		BassSong.Action.RETRY:
			draw_arc(feedback_at, 11 + age * 98, 0.0, TAU, 20, Color(RAIL, alpha * 0.52), 2, true)


func draw_plate(rect: Rect2, color: Color) -> void:
	draw_rect(rect, PANEL)
	draw_rect(rect, color, false, 1.0)
	draw_rect(Rect2(rect.position, Vector2(3.0, rect.size.y)), color)


func center_available(index: int) -> bool:
	return index == section and index >= PRECISION_FROM and index > resolved_through and not states[index].opened


func draw_switch(index: int) -> void:
	var state := states[index]
	var cue := cue_state(index)
	var origin: float = Course.STARTS[index]
	var at := Vector2(origin + Course.SWITCH.x - 60.0, 435)
	var amber := cue in [Cue.ORANGE, Cue.POWERED]
	var color := ORANGE if amber else RAIL
	var centered_here := launched and center_available(index) and centered(music_clock)
	var plate := Rect2(at - Vector2(24, 26), Vector2(176, 52))
	draw_plate(plate, color if centered_here else color.darkened(0.40))
	if amber:
		diamond(at, 12, color, true)
		if centered_here:
			diamond(at, 18, PAPER, false)
	else:
		draw_rect(Rect2(at - Vector2(8, 8), Vector2(16, 16)), RAIL)
		if cue == Cue.LEAD:
			var swell := inverse_lerp(-Song.LEAD, -Song.EARLY, accent_offset(music_clock))
			diamond(at, lerpf(12.0, 18.0, swell), ORANGE, false)
	var words := "SHIFT / BONUS" if amber else "SHIFT / OPEN"
	if state.opened:
		words = "POWERED" if state.timed else "OPEN"
	elif centered_here:
		words = "SHIFT / CENTER"
	label(at + Vector2(23, 6), words, 15, color)
	var frame := ORANGE if state.timed else RAIL
	for px in range(int(origin + Course.SWITCH.x), int(origin + Course.SWITCH.y), 16):
		draw_line(Vector2(px, 553), Vector2(px + 9, 563), Color(frame, 0.75), 3.0)
	diamond(Vector2(origin + Course.SWITCH_CENTER, 548), 4.0, PAPER, true)
	var gate := Course.world_rect(index, Course.SHUTTER)
	var shown := gate if not state.opened else Rect2(gate.position - Vector2(0, 67), Vector2(gate.size.x, 26))
	var link := Vector2(plate.end.x, plate.get_center().y)
	draw_polyline(PackedVector2Array([link, link + Vector2(13, 0), shown.position + Vector2(0, 11)]),
		frame.darkened(0.49), 2.0, true)
	draw_rect(shown, PANEL)
	draw_rect(shown, frame, false, 2.0)
	draw_line(shown.position + Vector2(5, 3), Vector2(shown.position.x + 5, shown.end.y - 2), Color(frame, 0.34), 2.0)
	for y in range(int(shown.position.y) + 8, int(shown.end.y) - 6, 15):
		draw_line(Vector2(shown.position.x + 8, y), Vector2(shown.end.x - 4, y + 6), frame.darkened(0.44), 2.0)


func draw_run_hud(cue: FinaleCue) -> void:
	var left := camera.position.x - 576.0
	var amber := song_cue() == Cue.ORANGE
	var presignal := song_cue() == Cue.LEAD
	var precision := center_available(section)
	var target := precision and centered(music_clock)
	var physical := near_switch() and not states[section].opened
	var beat_color := ORANGE if amber or presignal else RAIL
	var beat_card := Rect2(left + 404, 18, 344, 68)
	draw_plate(beat_card, beat_color if target else EDGE)
	var glyph := beat_card.position + Vector2(28, 27)
	if amber:
		diamond(glyph, 10.0, ORANGE, true)
		if target:
			diamond(glyph, 16.0, PAPER, false)
	else:
		draw_rect(Rect2(glyph - Vector2(7, 7), Vector2(14, 14)), RAIL)
		if presignal:
			diamond(glyph, 13.0, ORANGE, false)
	var rhythm := "ORANGE / BONUS" if amber else ("COUNT-IN" if presignal else "BLUE / OPEN")
	if states[section].opened and not presignal:
		rhythm = "ORANGE WINDOW" if amber else "BEAT CLOCK"
	if target:
		rhythm = "CENTER / SHIFT NOW" if physical else "CENTER FLASH"
	label(beat_card.position + Vector2(53, 33), rhythm, 17, beat_color)
	var beat := floori(fposmod(music_clock, Song.BAR) / Song.BEAT)
	for i in 4:
		var at := beat_card.position + Vector2(253 + i * 21, 27)
		if i == 0:
			diamond(at, 5.0, ORANGE if i == beat else EDGE, i == beat)
		else:
			draw_circle(at, 4.0, beat_color if i == beat else EDGE, i == beat, -1.0 if i == beat else 1.0, true)
	var status := ("IN THE STRIP" if physical else "CENTER WINDOW") if target else "KEEP MOVING"
	if not paused:
		if chain_feedback_left > 0.0:
			status = chain_feedback
		elif pending_gate == section:
			status = "CHAIN ARMED" if cue != FinaleCue.NONE else "FINISH THE POWERED LINE"
		elif precision and not target:
			status = "AIM FOR THE CENTER FLASH"
		elif not states[section].opened and section > resolved_through and not target:
			status = "ORANGE SHIFT + POWERED LINE"
		elif not states[section].opened and not target:
			status = "ORANGE STILL POWERS THIS GATE"
	label(beat_card.position + Vector2(16, 55), status if not paused else "TIMING HELD", 13, SOFT)

	var chain_card := Rect2(left + 18, 18, 316, 68)
	draw_plate(chain_card, ORANGE.darkened(0.34) if layer_tier > 0 else EDGE)
	label(chain_card.position + Vector2(15, 30), "CHAIN %02d" % chain_length, 22, PAPER)
	var held := "HARMONY OFF"
	if layer_tier == 1:
		held = "HARMONY"
	elif layer_tier == 2:
		held = "HARMONY + OCTAVE"
	if next_layer_bar >= 0:
		held = "LAYER AT DOWNBEAT"
	label(chain_card.position + Vector2(157, 28), held, 14, ORANGE if layer_tier > 0 else SOFT)
	for i in 4:
		var pip := Rect2(chain_card.position + Vector2(17 + i * 18, 44), Vector2(12, 5))
		draw_rect(pip, ORANGE if i < chain_length else EDGE)
	label(chain_card.position + Vector2(157, 52), "GATE %02d / %02d" % [section + 1, states.size()], 13, SOFT)


func draw_overlay() -> void:
	if started and not paused and not finished and launched:
		return
	var card := Rect2(camera.position.x - 300.0, 147, 600, 236)
	draw_plate(card, ORANGE.darkened(0.28) if finished else RAIL.darkened(0.40))
	var at := card.position
	if finished:
		var powered := states.filter(func(state: SectionState) -> bool: return state.used).size()
		var orange_count := states.filter(func(state: SectionState) -> bool: return state.timed).size()
		var summary := "RESONANCE COMPLETE" if states[FINALE].used else "CIRCUIT CLOSED"
		label(at + Vector2(25, 52), summary, 36, PAPER)
		draw_line(at + Vector2(25, 67), at + Vector2(574, 67), EDGE, 1)
		label(at + Vector2(25, 96), "TIME  %.2fs" % elapsed, 20, PAPER)
		label(at + Vector2(235, 96), "BEST CHAIN  %d" % best_chain, 20, ORANGE)
		label(at + Vector2(441, 96), "RETRIES  %d" % retries, 17, SOFT)
		label(at + Vector2(25, 130), "%d/10 ORANGE  /  %d POWERED LINES" % [orange_count, powered], 17, SOFT)
		if finale_missed:
			label(at + Vector2(25, 160), chain_feedback, 16, RAIL)
		label(at + Vector2(25, 204), "ENTER  Run again", 19, RAIL)
	elif paused:
		label(at + Vector2(25, 66), "PAUSED", 40, PAPER)
		label(at + Vector2(25, 112), "ESC  Resume    M  Toggle audio", 20, SOFT)
	else:
		label(at + Vector2(25, 58), "RESONANCE BASSLINE", 39, PAPER)
		label(at + Vector2(25, 94), "A / D or arrows  Move     SPACE  Jump     SHIFT  Activate", 18, SOFT)
		label(at + Vector2(25, 126), "Two clean powered lines unlock harmony. Four add an octave.", 17, ORANGE)
		label(at + Vector2(25, 152), "From gate 7, hit the center flash to keep the chain.", 17, SOFT)
		var ready_text := "HOLD D OR RIGHT TO RUN" if started else "ENTER  Ready"
		label(at + Vector2(25, 201), ready_text, 20, RAIL)
