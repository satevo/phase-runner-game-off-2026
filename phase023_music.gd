extends RefCounted

const Base = preload("res://phase020_music.gd")
const Downbeat = preload("res://phase022_music.gd")
const BEAT := Downbeat.BEAT
const BAR := Downbeat.BAR
const THEME_TIME := Downbeat.THEME_TIME
const RATE := Downbeat.RATE
const CUE_TRACK := 10
const CADENCE := Downbeat.CADENCE
const LEAD := Downbeat.LEAD
const EARLY := Downbeat.EARLY
const LATE := Downbeat.LATE
const ACCENT_GAIN_DB := Downbeat.ACCENT_GAIN_DB

const LATE_BASS := [
	[43.65, 51.91, 58.27, 43.65, 46.25, 61.74, 51.91, 38.89, 43.65, 65.41, 58.27, 43.65, 46.25, 69.30, 61.74, 38.89],
	[43.65, 51.91, 58.27, 65.41, 46.25, 55.00, 61.74, 69.30, 51.91, 61.74, 69.30, 77.78, 43.65, 58.27, 65.41, 87.30],
	[38.89, 0.0, 38.89, 0.0, 38.89, 43.65, 0.0, 51.91, 38.89, 58.27, 51.91, 43.65, 38.89, 46.25, 65.41, 0.0],
	[43.65, 65.41, 51.91, 58.27, 43.65, 0.0, 69.30, 61.74, 43.65, 73.42, 58.27, 65.41, 46.25, 69.30, 61.74, 77.78],
	[43.65, 43.65, 58.27, 65.41, 51.91, 65.41, 69.30, 73.42, 43.65, 58.27, 65.41, 77.78, 43.65, 65.41, 87.30, 0.0],
]


static func arrangement() -> AudioStreamSynchronized:
	var stream := AudioStreamSynchronized.new()
	stream.stream_count = CUE_TRACK + 1
	for index in CUE_TRACK:
		var phrase := Base.render_theme(index) if index < Base.THEMES.size() else late_phrase(index - Base.THEMES.size())
		stream.set_sync_stream(index, phrase)
		stream.set_sync_stream_volume(index, 0.0 if index == 0 else -80.0)
	stream.set_sync_stream(CUE_TRACK, Downbeat.accent_loop())
	stream.set_sync_stream_volume(CUE_TRACK, ACCENT_GAIN_DB)
	return stream


static func late_phrase(section: int) -> AudioStreamWAV:
	# Each variant is 16 beats. The same phase lets a bar transition crossfade without resetting accents.
	var count := Base.THEME_BEATS * Base.BEAT_SAMPLES
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := 23977 + 431 * section
	var previous := 0.0
	for i in count:
		var beat := floori(float(i) / Base.BEAT_SAMPLES)
		var step := beat % 4
		var age := float(i % Base.BEAT_SAMPLES) / RATE
		rng = (rng * 1664525 + 1013904223) & 0x7fffffff
		var noise := float(rng) / 1073741824.0 - 1.0
		var bright := (noise - previous) * 0.5
		previous = noise
		var kick := Base.kick_at(age) if step == 0 or (step == 2 and section != 2) else 0.0
		if (section == 0 and step == 3) or (section == 3 and step == 1) or (section == 4 and beat >= 8 and step == 2):
			kick += Base.kick_at(age - BEAT * 0.5) * 0.78
		var snare := 0.0
		if step == (2 if section == 2 and beat < 8 else 1) or (step == 3 and not (section == 2 and beat < 8)):
			snare = Base.snare_at(age, noise, bright)
		if beat in [7, 11, 15]:
			snare += 0.34 * Base.snare_at(age - BEAT * 0.75, noise, bright)
		var hat_spacing := BEAT * (0.5 if section == 2 and beat < 8 else 0.25)
		var hats := bright * exp(-fposmod(age + hat_spacing * 0.5, hat_spacing) * 130.0) * 0.102
		var low := Base.bass(LATE_BASS[section][beat], section + 1, beat, age)
		var harmonic := 0.0
		if (section == 1 and step in [0, 2]) or (section == 4 and beat >= 8) or (section == 3 and step % 2 == 1):
			var pitch: float = [261.63, 329.63, 392.0, 523.25][step]
			harmonic = Base.strike(age - BEAT * 0.25, pitch, 0.12)
			if section == 3:
				harmonic += Base.strike(age - BEAT * 0.66, pitch, 0.07)
		if step == 3:
			harmonic += Base.strike(age - BEAT * 0.52, 246.94 + section * 20.0, 0.12)
		pcm.encode_s16(i * 2, int(tanh(kick + snare + hats + low + harmonic) * 29600.0))
	return Base.waveform(pcm, true)


static func resolve() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var count := Base.BEAT_SAMPLES * 3
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var tone := Base.strike(t, 261.63, 0.31) + Base.strike(t - BEAT * 0.5, 392.0, 0.31)
		tone += Base.strike(t - BEAT, 523.25, 0.41) + Base.strike(t - BEAT, 659.25, 0.23)
		tone += Base.strike(t - BEAT * 1.5, 783.99, 0.25) + Base.strike(t - BEAT * 2.0, 1046.5, 0.24)
		pcm.encode_s16(i * 2, int(tanh(tone) * 30000.0))
	return Base.waveform(pcm, false)


static func confirmation(index: int, timed: bool) -> AudioStreamWAV:
	return Downbeat.confirmation(index, timed)
