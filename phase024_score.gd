extends RefCounted

const Base = preload("res://phase020_music.gd")
const Downbeat = preload("res://phase022_music.gd")
const Original = preload("res://phase023_music.gd")
const RATE := Base.RATE
const BEAT := Base.BEAT
const EIGHTH := BEAT * 0.5
const HALF_SAMPLES := Base.BEAT_SAMPLES >> 1

# The four bars per section share a clock but have independent drum patterns,
# bass phrases and chord voicings. Each percussion character is one eighth note.
const KICKS := [
	["x...x...", "x..xx...", "x...x..x", "x..x...."],
	["x..xx...", "x...x..x", "x..x.x..", "x.x.x..."],
	["x..x.x..", "x..xx..x", "x.x..x..", "x..x.x.."],
	["x.....x.", "x..x..x.", "x.x...x.", "x...x..."],
	["x...x...", "x......x", "x...x.x.", "x...x..."],
	["x..xx..x", "x.x.xx..", "x..x.x..", "x.x.xx.x"],
	["x...x.x.", "x..x.x..", "x.x.x..x", "x..xx..."],
	["x....x..", "x.......", "x..x....", "x..x...x"],
	["x..x.x.x", "x.x.xx..", "x..xx..x", "x.x.x..."],
	["x..xx..x", "x.x.x..x", "x.xx.x.x", "x...x..."],
]
const SNARES := [
	["..x...x.", "..x...x.", "..x...x.", "..x...x."],
	["..x...x.", "..x...x.", "..x..xx.", "..x...xx"],
	["..x...x.", "..x..xx.", "..x...x.", "..x.xx.x"],
	["....x...", "....x.x.", "..x...x.", "..x...xx"],
	["....x...", "....x...", "..x...x.", "..x...x."],
	["..x...x.", "..x.x.x.", "..x...xx", "..x.xxx."],
	["..x...x.", "..x..xx.", "..x...x.", "..x.x.xx"],
	["....x...", "....x...", "....x...", "....x.xx"],
	["..x...x.", "..x.xx..", "..x...xx", "..x.xxx."],
	["..x...x.", "..x.x.xx", "..x..xxx", "..x.x..."],
]
const BASS_LINES := [
	[[36, 0, 36, 0, 43, 0, 0, 0], [36, 0, 43, 0, 39, 0, 43, 0], [32, 0, 32, 0, 39, 0, 0, 41], [34, 0, 34, 0, 41, 0, 0, 35]],
	[[36, 0, 0, 43, 36, 39, 0, 43], [39, 0, 43, 0, 39, 46, 43, 0], [32, 0, 39, 0, 44, 43, 0, 39], [31, 0, 38, 0, 43, 41, 38, 35]],
	[[36, 0, 39, 43, 0, 36, 0, 43], [34, 0, 41, 0, 38, 41, 0, 46], [32, 0, 39, 0, 44, 0, 39, 41], [31, 0, 0, 38, 43, 0, 38, 35]],
	[[41, 0, 0, 0, 36, 0, 41, 0], [32, 0, 0, 39, 44, 0, 0, 39], [36, 0, 39, 0, 43, 39, 0, 36], [31, 0, 38, 0, 43, 0, 38, 35]],
	[[32, 0, 0, 0, 39, 0, 0, 0], [34, 0, 0, 0, 41, 0, 0, 0], [36, 0, 0, 43, 39, 0, 43, 0], [36, 0, 43, 0, 39, 43, 46, 0]],
	[[36, 0, 43, 36, 39, 0, 43, 36], [39, 0, 43, 0, 46, 43, 39, 0], [41, 0, 48, 41, 44, 0, 48, 44], [31, 0, 38, 43, 38, 41, 43, 35]],
	[[32, 0, 39, 0, 44, 46, 0, 48], [34, 0, 41, 46, 50, 0, 48, 46], [36, 0, 43, 48, 51, 0, 48, 43], [31, 0, 38, 43, 47, 0, 43, 35]],
	[[36, 0, 0, 0, 0, 36, 0, 0], [32, 0, 0, 0, 0, 0, 39, 0], [34, 0, 0, 41, 0, 0, 38, 0], [31, 0, 0, 38, 0, 43, 0, 35]],
	[[36, 0, 43, 36, 39, 43, 0, 46], [34, 0, 41, 0, 38, 41, 46, 41], [32, 0, 39, 44, 39, 0, 44, 39], [31, 0, 38, 43, 47, 0, 43, 35]],
	[[41, 0, 48, 41, 44, 0, 48, 53], [32, 0, 39, 44, 48, 0, 44, 51], [31, 0, 38, 43, 47, 50, 47, 43], [36, 0, 43, 48, 52, 0, 0, 0]],
]
const HARMONY := [
	[[60, 63, 67], [60, 63, 67], [56, 60, 63], [58, 62, 65]],
	[[60, 63, 67], [63, 67, 70], [56, 60, 63], [55, 59, 62]],
	[[60, 63, 67], [58, 62, 65], [56, 60, 63], [55, 59, 62]],
	[[65, 68, 72], [56, 60, 63], [60, 63, 67], [55, 59, 62]],
	[[56, 60, 63], [58, 62, 65], [60, 63, 67], [60, 63, 70]],
	[[60, 63, 67], [63, 67, 70], [65, 68, 72], [55, 59, 62]],
	[[56, 60, 63], [58, 62, 65], [60, 63, 67], [55, 59, 62]],
	[[60, 63, 67], [56, 60, 63], [58, 62, 65], [55, 59, 62]],
	[[60, 63, 67], [58, 62, 65], [56, 60, 63], [55, 59, 62]],
	[[65, 68, 72], [56, 60, 63], [55, 59, 62], [60, 64, 67]],
]
# Motif contour is expressed as chord tones per eighth (a dot is a rest).
const MELODY := [
	["........", "....0...", "........", "....20.."],
	["...0.1..", "...2.1..", "....0.2.", "..2.1..."],
	["..0..21.", "..0.2.1.", "...1.2..", "..210..."],
	["......2.", "....2...", "..0.2.1.", "..2.10.."],
	["....2...", "....2.1.", "..0.2...", "..2.1..."],
	["..02.1..", "...0.21.", "..01.2..", "..210..."],
	["..0.1.2.", "...12.1.", "..0.2.2.", "..21.2.."],
	["....0...", "........", "....1...", "..0.2..."],
	["..0.21.2", "..01.212", "..2.10.2", "..01.2.."],
	["..0.1.22", "..1.20.2", "..01.22.", "..210..."],
]

static func render_phrases() -> Array[PackedByteArray]:
	var phrases: Array[PackedByteArray] = []
	for index in Original.CUE_TRACK:
		phrases.append(render_phrase(index))
	return phrases


static func arrangement(phrases: Array[AudioStreamWAV]) -> AudioStreamSynchronized:
	var stream := AudioStreamSynchronized.new()
	stream.stream_count = Original.CUE_TRACK + 1
	for index in Original.CUE_TRACK:
		stream.set_sync_stream(index, phrases[index])
		stream.set_sync_stream_volume(index, 0.0 if index == 0 else -80.0)
	stream.set_sync_stream(Original.CUE_TRACK, Downbeat.accent_loop())
	stream.set_sync_stream_volume(Original.CUE_TRACK, Original.ACCENT_GAIN_DB)
	return stream


static func render_phrase(section: int) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(Base.THEME_BEATS * Base.BEAT_SAMPLES * 2)
	var rng := 29041 + section * 5437
	var previous := 0.0
	for bar in 4:
		var beat_in_bar := 0.0
		var kick_age := -1.0
		var snare_age := -1.0
		var bass_hz := 0.0
		var bass_age := 0.0
		var bass_length := 0.0
		var chord: Array = HARMONY[section][bar]
		var chord_notes := [frequency(chord[0]), frequency(chord[1]), frequency(chord[2])]
		var half_time := section == 7 or (section == 4 and bar < 2)
		var chord_gain := 0.052 if half_time else 0.035 + 0.004 * section
		var top_gain := 0.093 if section < 5 or section == 7 else 0.14
		for step in 8:
			var kick_on: bool = KICKS[section][bar][step] == "x"
			var snare_on: bool = SNARES[section][bar][step] == "x"
			var note: int = BASS_LINES[section][bar][step]
			if note != 0:
				bass_hz = frequency(note)
				bass_age = 0.0
				bass_length = EIGHTH * (0.88 if (step % 2) else 1.0)
				if half_time and step < 7 and BASS_LINES[section][bar][step + 1] == 0:
					bass_length = BEAT * 0.87
			var lead_slot: String = MELODY[section][bar][step]
			var lead_hz := 0.0 if lead_slot == "." else float(chord_notes[int(lead_slot)])
			var hat_spacing := EIGHTH * (0.5 if section >= 5 and not half_time and (bar % 2 or step >= 6) else 1.0)
			var hat_gain := 0.065 if half_time else 0.10
			var offset := (bar * 8 + step) * HALF_SAMPLES
			if kick_on:
				kick_age = 0.0
			if snare_on:
				snare_age = 0.0
			for sample in HALF_SAMPLES:
				var age := float(sample) / RATE
				rng = (rng * 1664525 + 1013904223) & 0x7fffffff
				var noise := float(rng) / 1073741824.0 - 1.0
				var bright := (noise - previous) * 0.5
				previous = noise
				var kick := Base.kick_at(kick_age + age) * 0.84 if kick_age >= 0.0 and kick_age < BEAT else 0.0
				var snare := Base.snare_at(snare_age + age, noise, bright) * (0.66 if step % 2 else 0.84) if snare_age >= 0.0 and snare_age < BEAT else 0.0
				var hat := bright * exp(-fposmod(age + hat_spacing * 0.5, hat_spacing) * 150.0) * hat_gain
				var bass := bass_note(bass_hz, bass_age + age, bass_length, section)
				var pad := chord_at(chord_notes, beat_in_bar + age, chord_gain)
				var lead := Base.strike(age, lead_hz, top_gain) if lead_hz > 0.0 else 0.0
				if section >= 8 and lead_hz > 0.0:
					lead += Base.strike(age - 0.085, lead_hz * 2.0, 0.055)
				var time := beat_in_bar + age
				# Reserve room in the arrangement for the established lead-in and downbeat.
				var before_lead := (Downbeat.BAR - Downbeat.LEAD - time) / 0.06
				var after_accent := (time - 0.10) / 0.08
				var cue_space := 0.55 + 0.45 * clampf(minf(before_lead, after_accent), 0.0, 1.0)
				var mix_sample := kick + bass + cue_space * (snare + hat + pad + lead)
				pcm.encode_s16((offset + sample) * 2, int(tanh(mix_sample) * 28900.0))
			if kick_age >= 0.0:
				kick_age += EIGHTH
			if snare_age >= 0.0:
				snare_age += EIGHTH
			bass_age += EIGHTH
			beat_in_bar += EIGHTH
	return pcm


static func frequency(note: int) -> float:
	return 440.0 * pow(2.0, (note - 69) / 12.0)


static func bass_note(hz: float, age: float, duration: float, section: int) -> float:
	if hz <= 0.0 or age >= duration:
		return 0.0
	var angle := TAU * hz * age
	var envelope := minf(age * 100.0, 1.0) * minf((duration - age) * 64.0, 1.0)
	return envelope * (0.24 * sin(angle) + (0.052 + 0.004 * section) * sin(angle * 2.0) + 0.021 * sin(angle * 3.0))


static func chord_at(notes: Array, time: float, gain: float) -> float:
	var envelope := minf(time * 9.0, 1.0) * minf((Downbeat.BAR - time) * 14.0, 1.0)
	var swell := 0.67 + 0.33 * sin(TAU * time / Downbeat.BAR - PI * 0.5)
	return envelope * swell * gain * (sin(TAU * notes[0] * time) + 0.77 * sin(TAU * notes[1] * time) + 0.62 * sin(TAU * notes[2] * time))
