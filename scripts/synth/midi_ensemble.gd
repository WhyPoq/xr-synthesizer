extends SynthEngine

# One audio worker renders all parts, keeping their MIDI clocks sample-aligned.
var parts: Array[SynthEngine] = []

func configure(clips: Array[SynthMidiClip], patches: Array[SynthPatch], polyphony: int) -> void:
	for i in clips.size():
		var part := SynthEngine.new(polyphony)
		part.sample_rate = sample_rate
		part.patch = patches[i].duplicate(true)
		part.play_midi(clips[i])
		parts.append(part)

func render(frames: int) -> PackedVector2Array:
	_mutex.lock()
	var mixed := PackedVector2Array()
	mixed.resize(frames)
	for part in parts:
		var samples := part.render(frames)
		for i in frames:
			mixed[i] += samples[i] / float(parts.size())
	frame_position += frames
	_mutex.unlock()
	return mixed

func is_midi_playing() -> bool:
	_mutex.lock()
	var playing := false
	for part in parts:
		# Keep rendering after the last MIDI event so release tails can finish.
		if part.is_midi_playing() or part.voices.any(func(voice): return voice.active):
			playing = true
	_mutex.unlock()
	return playing

func stop_midi() -> void:
	_mutex.lock()
	for part in parts: part.stop_midi()
	_mutex.unlock()
