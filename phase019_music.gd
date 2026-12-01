extends RefCounted

const RATE := 28000
const SAMPLES_PER_BEAT := 10000
const BEAT := float(SAMPLES_PER_BEAT) / RATE
const BAR := BEAT * 4.0
const JUMP_CUE := 0.248
const LENGTH := 8 * SAMPLES_PER_BEAT


static func arrangement() -> AudioStreamSynchronized:
	var stream := AudioStreamSynchronized.new()
	stream.stream_count = 2
	stream.set_sync_stream(0, loop(false))
	stream.set_sync_stream(1, loop(true))
	stream.set_sync_stream_volume(1, -80.0)
	return stream


static func loop(full_break: bool) -> AudioStreamWAV:
	# The drop adds double kicks, ghost snares and a different bass line.
	# Both loops share the timing accents so the controls never change with the mix.
	var notes := [43.65, 43.65, 51.91, 38.89, 43.65, 58.27, 51.91, 38.89]
	if full_break:
		notes = [43.65, 65.41, 48.99, 58.27, 43.65, 38.89, 51.91, 58.27]
	var pcm := PackedByteArray()
	pcm.resize(LENGTH * 2)
	var rng := 19027
	var last_white := 0.0
	for i in LENGTH:
		var beat := floori(float(i) / SAMPLES_PER_BEAT)
		var age := float(i % SAMPLES_PER_BEAT) / RATE
		var in_bar := float(i % (4 * SAMPLES_PER_BEAT)) / RATE
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var white := float(rng) / 1073741824.0 - 1.0
		var bright := (white - last_white) * 0.5
		last_white = white
		var drums := percussion(beat, age, white, bright, full_break)
		var bass := bass_note(notes[beat], beat, age, full_break)
		var accents := tone(in_bar, 660.0, 0.0, 0.23)
		accents += tone(in_bar, 990.0, JUMP_CUE, 0.34)
		accents += tone(in_bar, 440.0, BAR - BEAT * 0.5, 0.16)
		pcm.encode_s16(i * 2, int(tanh(drums + bass + accents) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = LENGTH
	return stream


static func percussion(beat: int, age: float, white: float, bright: float, full_break: bool) -> float:
	var kick := 0.0
	if beat in [0, 3, 4, 7]:
		kick += kick_at(age)
	if full_break and beat in [1, 3, 5, 7]:
		kick += 0.8 * kick_at(age - BEAT * 0.5)
	var snare := 0.0
	if beat in [2, 6]:
		snare += (bright * 0.36 + white * 0.10 + sin(TAU * 178.0 * age) * 0.19) * exp(-age * 25.0)
	if full_break and beat in [2, 5, 7] and age >= BEAT * 0.75:
		snare += (bright * 0.16 + white * 0.05) * exp(-(age - BEAT * 0.75) * 56.0)
	var hat_step := BEAT * (0.25 if full_break else 0.5)
	var hat_gain := 0.10 if age < BEAT * 0.5 else 0.067
	return kick + snare + bright * exp(-fposmod(age, hat_step) * 145.0) * hat_gain


static func kick_at(age: float) -> float:
	if age < 0.0:
		return 0.0
	return sin(TAU * (44.0 * age + 4.9 * (1.0 - exp(-age * 45.0)))) * exp(-age * 25.0) * 0.54


static func bass_note(hz: float, beat: int, age: float, full_break: bool) -> float:
	var duration := BEAT * (0.72 if beat % 2 else 0.96)
	var env := minf(age * 150.0, 1.0) * clampf((duration - age) * 88.0, 0.0, 1.0)
	var wobble_rate := 2.0 if full_break else 0.75
	var movement := 0.56 + 0.44 * sin(TAU * age * wobble_rate / BEAT + float(beat % 4))
	var bend := 0.21 * sin(TAU * age * 2.0 / BEAT) if full_break else 0.0
	var reese := tanh((sin(TAU * hz * age) + 0.62 * sin(TAU * hz * 1.009 * age + 0.4 + bend) + 0.25 * sin(TAU * hz * 2.01 * age)) * 2.5)
	return (0.22 * sin(TAU * hz * age) + reese * 0.17 * movement) * env


static func tone(in_bar: float, hz: float, offset: float, gain: float) -> float:
	var age := in_bar - offset
	if age < 0.0 or age >= 0.16:
		return 0.0
	var envelope := minf(age * 500.0, 1.0) * exp(-age * 24.0) * minf((0.16 - age) * 90.0, 1.0)
	return (sin(TAU * hz * age) + sin(TAU * hz * 1.5 * age) * 0.26) * envelope * gain
