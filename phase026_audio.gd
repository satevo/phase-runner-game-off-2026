extends RefCounted

const Backing = preload("res://phase024_score.gd")
const Base = preload("res://phase020_music.gd")
const BASS_LEVEL := 0.841395
const BACKING_SCALE := 0.70
const ACTION_DB := -23.0
const EIGHTH := Base.BEAT * 0.5
const EIGHTH_SAMPLES := Base.BEAT_SAMPLES >> 1

enum Action { JUMP, LAND, BURST, RETRY }


static func mix_backing(stream: AudioStreamSynchronized, sections: int) -> void:
	# One voice per section keeps the established timing and mixer workload.
	# Compensating for the packing scale at playback leaves room inside the WAV.
	for section in sections:
		var dry: AudioStreamWAV = stream.get_sync_stream(section)
		var pcm := dry.data
		var bass := bass_phrase(section)
		for byte in range(0, pcm.size(), 2):
			var sum := float(pcm.decode_s16(byte)) + float(bass.decode_s16(byte)) * BASS_LEVEL
			pcm.encode_s16(byte, clampi(roundi(sum * BACKING_SCALE), -32768, 32767))
		stream.set_sync_stream(section, Base.waveform(pcm, true))
		stream.set_sync_stream_volume(section, linear_to_db((1.0 if section == 0 else 0.0001) / BACKING_SCALE))


static func bass_phrase(section: int) -> PackedByteArray:
	var pcm := PackedByteArray()
	pcm.resize(Base.THEME_BEATS * Base.BEAT_SAMPLES * 2)
	var seed := 997 + section * 317
	var noise_memory := 0.0
	for bar in 4:
		var notes: Array = Backing.BASS_LINES[section][bar]
		var kick_age := 1.0
		var hz := 0.0
		var note_age := 1.0
		var tail := EIGHTH
		for step in 8:
			var note: int = notes[step]
			var roll := section >= 5 and section != 7
			var airy := section == 7 or (section == 4 and bar < 2)
			var kick: bool = Backing.KICKS[section][bar][step] == "x"
			var ghost := roll and step == 5 and bar % 2 == 1
			if kick:
				kick_age = 0.0
			if note > 0:
				hz = Backing.frequency(note)
				if hz > 88.0:
					hz *= 0.5
				note_age = 0.0
				var sustain: bool = step < 7 and notes[step + 1] == 0 and (airy or step == 0)
				tail = EIGHTH * (1.65 if sustain else (0.82 if step % 2 and roll else 0.98))
			var offset := (bar * 8 + step) * EIGHTH_SAMPLES
			for sample in EIGHTH_SAMPLES:
				var time := float(sample) / Base.RATE
				var chord_age := note_age + time
				var hit_age := kick_age + time
				var duck := 0.38 + 0.62 * minf(hit_age / 0.093, 1.0)
				var bass := reese(hz, chord_age, tail, section, step) * duck
				var body := sin(TAU * (47.0 * hit_age + 1.2 * (1.0 - exp(-hit_age * 39.0)))) 					* minf(hit_age * 470.0, 1.0) * exp(-hit_age * 28.0) * 0.24 if hit_age < 0.15 else 0.0
				var off_beat := time - EIGHTH * 0.52
				var shuffle := 0.0
				if ghost and off_beat >= 0.0 and off_beat < 0.06:
					seed = (seed * 1664525 + 1013904223) & 0x7fffffff
					var noise := float(seed) / 1073741824.0 - 1.0
					shuffle = (noise - noise_memory) * exp(-off_beat * 58.0) * 0.045
					noise_memory = noise
				pcm.encode_s16((offset + sample) * 2, roundi(tanh(bass + body + shuffle) * 30400.0))
			note_age += EIGHTH
			kick_age += EIGHTH
	return pcm


static func reese(hz: float, age: float, duration: float, section: int, step: int) -> float:
	if hz == 0.0 or age >= duration:
		return 0.0
	var phase := TAU * hz * age
	var envelope := minf(age * 88.0, 1.0) * minf((duration - age) * 56.0, 1.0)
	var drift := 0.10 * sin(TAU * age * (4.0 + section * 0.33))
	var foundation := sin(phase) * 0.64
	var body := 0.24 * sin(phase * 2.0 + drift) + 0.085 * sin(phase * 3.0 - drift)
	if section in [2, 5, 6, 8, 9] and step % 2 == 1:
		body += 0.08 * sin(phase * 3.98)
	return envelope * (foundation + body)


static func movement(action: Action) -> AudioStreamWAV:
	var lengths := [0.12, 0.11, 0.17, 0.23]
	var length: float = lengths[action]
	var count := roundi(Base.RATE * length)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var seed := 789
	var low_noise := 0.0
	for tick in count:
		var time := float(tick) / Base.RATE
		var progress := time / length
		seed = (seed * 1664525 + 1013904223) & 0x7fffffff
		var noise := float(seed) / 1073741824.0 - 1.0
		low_noise = lerpf(low_noise, noise, 0.17)
		var voice := 0.0
		match action:
			Action.JUMP:
				voice = sin(TAU * time * (148.0 + 112.0 * progress)) * 0.52 + low_noise * 0.15
			Action.LAND:
				voice = sin(TAU * time * (98.0 - 32.0 * progress)) * 0.55 + low_noise * 0.62
			Action.BURST:
				voice = sin(TAU * time * (108.0 + 194.0 * progress)) * 0.40 + low_noise * 0.94
			Action.RETRY:
				voice = sin(TAU * time * (168.0 - 62.0 * progress)) * (0.71 if progress < 0.37 else 0.34) + low_noise * 0.20
		var envelope := minf(time * 230.0, 1.0) * pow(1.0 - progress, 1.7)
		pcm.encode_s16(tick * 2, roundi(voice * envelope * 27000.0))
	return Base.waveform(pcm, false)
