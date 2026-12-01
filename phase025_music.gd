extends RefCounted

const Previous = preload("res://phase024_score.gd")
const Base = preload("res://phase020_music.gd")
const HOOK_TRACK := 11
const CHAIN_TRACK := 12
const OCTAVE_TRACK := 13
const SILENT_DB := -80.0
const RunSong = preload("res://phase023_music.gd")
const HOOK_DB := -2.5

# The same short call and longer answer recur through the changing accompaniment.
# Each row holds the beat position, MIDI pitch, and gain for one note.
const CALL := [
	[0.50, 79, 0.45], [1.0, 75, 0.40], [1.375, 72, 0.43], [2.0, 79, 0.46],
]
const ANSWER := [
	[0.50, 79, 0.45], [1.0, 75, 0.40], [1.375, 72, 0.43], [2.0, 74, 0.37], [2.25, 72, 0.43],
]
const COUNTER := [
	[[0.75, 67, 0.36], [1.25, 72, 0.31], [1.75, 74, 0.34], [2.25, 67, 0.34]],
	[[0.75, 67, 0.36], [1.25, 72, 0.31], [1.75, 70, 0.32], [2.25, 67, 0.38]],
]


static func arrangement() -> AudioStreamSynchronized:
	var phrases: Array[AudioStreamWAV] = []
	for phrase in Previous.render_phrases():
		phrases.append(Base.waveform(phrase, true))
	var stream := Previous.arrangement(phrases)
	stream.stream_count = OCTAVE_TRACK + 1
	stream.set_sync_stream(HOOK_TRACK, render_loop([CALL, ANSWER], false))
	stream.set_sync_stream_volume(HOOK_TRACK, HOOK_DB)
	stream.set_sync_stream(CHAIN_TRACK, render_loop(COUNTER, true))
	stream.set_sync_stream_volume(CHAIN_TRACK, SILENT_DB)
	stream.set_sync_stream(OCTAVE_TRACK, render_loop(COUNTER, true, 12, 0.50))
	stream.set_sync_stream_volume(OCTAVE_TRACK, SILENT_DB)
	return stream


static func render_loop(patterns: Array, chorus: bool, transpose := 0, gain := 1.0) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(Base.THEME_BEATS * Base.BEAT_SAMPLES * 2)
	for bar in 4:
		var bar_start := bar * 4 * Base.BEAT_SAMPLES
		for note: Array in patterns[bar % patterns.size()]:
			add_note(pcm, bar_start + roundi(float(note[0]) * Base.BEAT_SAMPLES),
				Previous.frequency(int(note[1]) + transpose), float(note[2]) * gain, 0.095 if chorus else 0.115, chorus)
	return Base.waveform(pcm, true)


static func add_note(pcm: PackedByteArray, sample: int, hz: float, power: float, length: float, chorus: bool) -> void:
	var sample_count := mini(roundi(length * Base.RATE), (pcm.size() >> 1) - sample)
	for i in sample_count:
		var time := float(i) / Base.RATE
		var phase := TAU * hz * time
		var envelope := minf(time / 0.011, 1.0) * pow(1.0 - time / length, 1.6)
		var wave := sin(phase) + 0.21 * sin(phase * 2.0)
		if chorus:
			wave += 0.19 * sin(phase * 0.997) + 0.11 * sin(phase * 3.0)
		else:
			wave += 0.08 * sin(phase * 4.0)
		var byte_index := (sample + i) * 2
		var value := pcm.decode_s16(byte_index) + roundi(power * envelope * wave * 27000.0)
		pcm.encode_s16(byte_index, clampi(value, -32768, 32767))


static func resolve() -> AudioStreamWAV:
	var pcm: PackedByteArray = RunSong.resolve().data
	# Resolve the minor call to a major third over the inherited finish chord.
	for note: Array in [[0.50, 79], [1.0, 76], [1.375, 72], [2.0, 79]]:
		add_note(pcm, roundi(float(note[0]) * Base.BEAT_SAMPLES), Previous.frequency(note[1]), 0.32, 0.14, true)
	return Base.waveform(pcm, false)
