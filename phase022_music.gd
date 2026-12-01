extends RefCounted

const Base = preload("res://phase020_music.gd")
const BEAT := Base.BEAT
const BAR := Base.BAR
const THEME_TIME := Base.THEME_TIME
const RATE := Base.RATE
const CUE_TRACK := Base.SHIFT_STEM
const CADENCE := BAR
const LEAD := 0.528
const EARLY := 0.200
const LATE := 0.225
const ACCENT_GAIN_DB := -5.0


static func arrangement() -> AudioStreamSynchronized:
	var stream := Base.arrangement()
	stream.set_sync_stream(Base.JUMP_STEM, null)
	stream.stream_count = CUE_TRACK + 1
	stream.set_sync_stream(CUE_TRACK, accent_loop())
	stream.set_sync_stream_volume(CUE_TRACK, ACCENT_GAIN_DB)
	return stream


static func accent_loop() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var count := Base.BEAT_SAMPLES * 4
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var lead := Base.strike(t - (CADENCE - LEAD), 440.0, 0.24)
		var count_in := Base.strike(t - (CADENCE - BEAT * 0.75), 550.0, 0.25)
		var accent := Base.strike(t, 660.0, 0.58)
		pcm.encode_s16(i * 2, int(tanh(lead + count_in + accent) * 30000.0))
	return Base.waveform(pcm, true)


static func resolve() -> AudioStreamWAV:
	return Base.resolve()


static func confirmation(index: int, timed: bool) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var count := roundi(RATE * 0.30)
	var base := 310.0 + 42.0 * index
	pcm.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var note := Base.strike(t, base, 0.42)
		if timed:
			note += Base.strike(t - 0.069, base * 1.5, 0.42)
			note += Base.strike(t - 0.133, base * 2.0, 0.30)
		pcm.encode_s16(i * 2, int(tanh(note) * 30000.0))
	return Base.waveform(pcm, false)
