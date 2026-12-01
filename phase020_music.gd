extends RefCounted

const RATE := 28000
const BEAT_SAMPLES := 10000
const BEAT := float(BEAT_SAMPLES) / RATE
const BAR := BEAT * 4.0
const THEME_BEATS := 16
const THEME_TIME := BEAT * THEME_BEATS
const TAKEOFF_CUE := BEAT * 0.5
const THEMES := [
	[43.65, 43.65, 51.91, 38.89, 43.65, 43.65, 51.91, 46.25, 43.65, 58.27, 51.91, 38.89, 43.65, 43.65, 51.91, 38.89],
	[43.65, 58.27, 51.91, 43.65, 46.25, 61.74, 51.91, 38.89, 43.65, 65.41, 58.27, 43.65, 46.25, 61.74, 51.91, 38.89],
	[38.89, 38.89, 43.65, 51.91, 38.89, 58.27, 43.65, 51.91, 38.89, 46.25, 51.91, 58.27, 38.89, 58.27, 51.91, 0.0],
	[43.65, 0.0, 51.91, 0.0, 38.89, 38.89, 58.27, 43.65, 46.25, 0.0, 61.74, 51.91, 43.65, 58.27, 51.91, 38.89],
	[43.65, 65.41, 51.91, 58.27, 38.89, 58.27, 51.91, 43.65, 46.25, 69.30, 61.74, 51.91, 43.65, 58.27, 65.41, 87.30],
]
const SHIFT_STEM := 5
const JUMP_STEM := SHIFT_STEM + 1


static func arrangement() -> AudioStreamSynchronized:
	var stream := AudioStreamSynchronized.new()
	stream.stream_count = THEMES.size() + 2
	for theme in THEMES.size():
		stream.set_sync_stream(theme, render_theme(theme))
		stream.set_sync_stream_volume(theme, 0.0 if theme == 0 else -80.0)
	stream.set_sync_stream(SHIFT_STEM, cue(660.0, 0.0, 0.41))
	stream.set_sync_stream(JUMP_STEM, cue(990.0, TAKEOFF_CUE, 0.54))
	stream.set_sync_stream_volume(SHIFT_STEM, -80.0)
	stream.set_sync_stream_volume(JUMP_STEM, -80.0)
	return stream


static func render_theme(theme: int) -> AudioStreamWAV:
	# Two eight-beat phrases, grouped in four-beat cells with their own pickups.
	var count := THEME_BEATS * BEAT_SAMPLES
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := 20139 + 719 * theme
	var previous := 0.0
	for i in count:
		var beat := floori(float(i) / BEAT_SAMPLES)
		var age := float(i % BEAT_SAMPLES) / RATE
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var noise := float(rng) / 1073741824.0 - 1.0
		var bright := (noise - previous) * 0.5
		previous = noise
		var drums := percussion(theme, beat, age, noise, bright)
		var low := bass(THEMES[theme][beat], theme, beat, age)
		var call := 0.0
		if beat in [3, 7, 11, 15]:
			call = strike(age - BEAT * 0.5, 220.0 + 55.0 * theme, 0.16)
			if beat >= 8:
				call += strike(age - BEAT * 0.75, 330.0 + 55.0 * theme, 0.12)
		pcm.encode_s16(i * 2, int(tanh(drums + low + call) * 29600.0))
	return waveform(pcm, true)


static func percussion(theme: int, beat: int, age: float, noise: float, bright: float) -> float:
	var step := beat % 4
	var kick := kick_at(age) if step in [0, 3] else 0.0
	if theme in [1, 4] and step in [1, 3]:
		kick += kick_at(age - BEAT * 0.5) * 0.82
	if theme == 2 and step == 2:
		kick += kick_at(age - BEAT * 0.75) * 0.80
	if theme == 3 and beat >= 8 and step == 1:
		kick += kick_at(age - BEAT * 0.25) * 0.72
	var snare_step := 2 if theme == 3 and beat < 8 else 1
	var snare := snare_at(age, noise, bright) if step == snare_step else 0.0
	if step == 3 and (theme != 3 or beat >= 8):
		snare += 0.83 * snare_at(age - BEAT * 0.5, noise, bright)
	if beat in [7, 15] or (theme >= 2 and beat in [10, 14]):
		snare += 0.36 * snare_at(age - BEAT * 0.75, noise, bright)
	var hat_step := BEAT / (4.0 if theme in [1, 2, 4] else 2.0)
	var hat := bright * exp(-fposmod(age + hat_step * 0.5, hat_step) * 145.0) * (0.13 if theme == 4 else 0.085)
	return kick + snare + hat


static func kick_at(age: float) -> float:
	if age < 0.0:
		return 0.0
	return sin(TAU * (44.0 * age + 4.9 * (1.0 - exp(-age * 45.0)))) * exp(-age * 25.0) * 0.51


static func snare_at(age: float, noise: float, bright: float) -> float:
	if age < 0.0:
		return 0.0
	return (bright * 0.34 + noise * 0.12 + sin(TAU * 178.0 * age) * 0.15) * exp(-age * 24.0)


static func bass(hz: float, theme: int, beat: int, age: float) -> float:
	if hz == 0.0:
		return 0.0
	var duration := BEAT * (0.62 if theme == 1 and beat % 2 else 0.96)
	var env := minf(age * 150.0, 1.0) * clampf((duration - age) * 88.0, 0.0, 1.0)
	var wobble := 0.7 + float(theme) * 0.39
	var movement := 0.63 + 0.37 * sin(TAU * age * wobble / BEAT + float(beat % 4))
	var reese := tanh((sin(TAU * hz * age) + 0.62 * sin(TAU * hz * 1.009 * age + float(theme) * 0.3)
		+ 0.25 * sin(TAU * hz * 2.01 * age)) * 2.5)
	return (0.22 * sin(TAU * hz * age) + reese * (0.13 + float(theme) * 0.019) * movement) * env


static func strike(age: float, hz: float, gain: float) -> float:
	if age < 0.0 or age >= 0.15:
		return 0.0
	var env := minf(age * 560.0, 1.0) * exp(-age * 27.0) * minf((0.15 - age) * 140.0, 1.0)
	return (sin(TAU * hz * age) + 0.24 * sin(TAU * hz * 1.5 * age)) * env * gain


static func cue(hz: float, onset: float, gain: float) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(BEAT_SAMPLES * 2)
	for i in BEAT_SAMPLES:
		pcm.encode_s16(i * 2, int(strike(float(i) / RATE - onset, hz, gain) * 32767.0))
	return waveform(pcm, true)


static func resolve() -> AudioStreamWAV:
	var count := roundi(BEAT_SAMPLES * 2.0)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var chord := strike(t, 440.0, 0.31) + strike(t - BEAT * 0.5, 659.25, 0.33)
		chord += strike(t - BEAT, 880.0, 0.38) + strike(t - BEAT, 1108.73, 0.24)
		pcm.encode_s16(i * 2, int(tanh(chord) * 30400.0))
	return waveform(pcm, false)


static func waveform(pcm: PackedByteArray, loops: bool) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = pcm
	if loops:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = floori(float(pcm.size()) / 2.0)
	return stream
