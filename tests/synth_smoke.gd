extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var started := Time.get_ticks_usec()
	SynthWavetables.prepare()
	print("Wavetable preparation: %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	assert(_check_pitch_and_waves())
	assert(_check_filter_and_envelope())
	assert(_check_polyphony())
	assert(_check_voice_stealing())
	assert(_check_filter_envelope())
	assert(_check_midi())
	assert(_check_patches_and_keyboard())
	assert(_check_block_timing())
	assert(await _check_output())
	_benchmark()
	print("PASS: synthesis, bounded voice stealing, filter ADSR, MIDI timing, presets, VR controls, and threaded Godot playback")
	quit()


func _plain_engine() -> SynthEngine:
	var engine := SynthEngine.new()
	engine.patch.envelope_enabled = false
	engine.patch.filter_enabled = false
	engine.patch.output_gain = 0.8
	return engine


func _samples(engine: SynthEngine, count: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	while count > 0:
		var frames := mini(count, 480)
		result.append_array(engine.render(frames))
		count -= frames
	return result


func _rms(samples: PackedVector2Array) -> float:
	var energy := 0.0
	for sample in samples:
		assert(is_finite(sample.x) and is_finite(sample.y) and maxf(absf(sample.x), absf(sample.y)) <= 1.0)
		energy += sample.x * sample.x
	return sqrt(energy / samples.size())


func _magnitude(samples: PackedVector2Array, frequency: float) -> float:
	var coefficient := 2.0 * cos(TAU * frequency / SynthEngine.SAMPLE_RATE)
	var a := 0.0
	var b := 0.0
	for sample in samples:
		var next := sample.x + coefficient * a - b
		b = a
		a = next
	return sqrt(maxf(0.0, a * a + b * b - coefficient * a * b)) / samples.size()


func _check_pitch_and_waves() -> bool:
	for waveform in range(4):
		var engine := _plain_engine()
		engine.patch.waveform = waveform
		engine.note_on(69)
		_samples(engine, 4800)
		var data := _samples(engine, 48000)
		assert(_rms(data) > 0.02)
		var fundamental := _magnitude(data, 440.0)
		var second := _magnitude(data, 880.0) / fundamental
		var third := _magnitude(data, 1320.0) / fundamental
		match waveform:
			SynthPatch.Waveform.SINE: assert(second < 0.001 and third < 0.001)
			SynthPatch.Waveform.TRIANGLE: assert(absf(third - 1.0 / 9.0) < 0.02)
			SynthPatch.Waveform.SAW: assert(absf(second - 0.5) < 0.02)
			SynthPatch.Waveform.SQUARE: assert(absf(third - 1.0 / 3.0) < 0.02)
	var engine := _plain_engine()
	engine.note_on(69)
	for register in range(3):
		engine.patch.base_frequency = register
		_samples(engine, 4800)
		var data := _samples(engine, 48000)
		var crossings := 0
		for i in range(1, data.size()):
			if data[i - 1].x <= 0.0 and data[i].x > 0.0:
				crossings += 1
		assert(absf(crossings - [110, 440, 880][register]) < 2)
	return true


func _check_filter_and_envelope() -> bool:
	var engine := _plain_engine()
	engine.note_on(69)
	_samples(engine, 4800)
	var dry := _rms(_samples(engine, 4800))
	engine.patch.filter_enabled = true
	engine.patch.filter_cutoff_hz = 100.0
	_samples(engine, 9600)
	assert(_rms(_samples(engine, 4800)) < dry * 0.15)
	engine.patch.filter_enabled = false
	_samples(engine, 4800)
	assert(absf(_rms(_samples(engine, 4800)) - dry) < 0.002)
	engine.patch.filter_enabled = true
	engine.patch.filter_cutoff_hz = 440.0
	_samples(engine, 9600)
	assert(absf(_rms(_samples(engine, 4800)) / dry - 1.0 / sqrt(2.0)) < 0.01)
	engine.patch.filter_enabled = false
	engine.patch.output_gain = 0.0
	_samples(engine, 4800)
	assert(_rms(_samples(engine, 4800)) < 0.00001)
	engine.patch.output_gain = 1.0
	engine.patch.waveform = SynthPatch.Waveform.SQUARE
	_samples(engine, 4800)
	assert(_rms(_samples(engine, 4800)) > 0.05)
	for cutoff in [20.0, 20000.0, 40.0, 12000.0]:
		engine.patch.filter_enabled = true
		engine.patch.filter_cutoff_hz = cutoff
		assert(is_finite(_rms(engine.render(960))))
	engine = SynthEngine.new()
	engine.patch.attack_seconds = 0.02
	engine.patch.decay_seconds = 0.03
	engine.patch.sustain_level = 0.4
	engine.patch.release_seconds = 0.04
	var id := engine.note_on(69)
	engine.render(480)
	assert(absf(engine.voices[0].envelope.level - 0.5) < 0.002)
	engine.render(2400)
	assert(absf(engine.voices[0].envelope.level - 0.4) < 0.002)
	engine.note_off(id)
	_samples(engine, 4800)
	assert(not engine.voices[0].active)
	assert(_rms(engine.render(480)) == 0.0)
	var sustained := engine.note_on(69)
	_samples(engine, 4800)
	engine.patch.sustain_level = 0.8
	_samples(engine, 4800)
	assert(engine.voices[0].envelope.stage == SynthEnvelope.Stage.SUSTAIN)
	assert(absf(engine.voices[0].envelope.level - 0.8) < 0.002)
	engine.note_off(sustained)
	return true


func _check_polyphony() -> bool:
	var engine := _plain_engine()
	var first := engine.note_on(60, 1.0, &"one")
	var second := engine.note_on(60, 1.0, &"two")
	assert(first != second)
	engine.note_off(first)
	assert(not engine.voices[0].held and engine.voices[1].held)
	engine.all_notes_off(&"one")
	assert(engine.voices[1].held)
	for note in range(62, 70):
		engine.note_on(note)
	var newest := engine.voices[0].note_id
	engine.note_off(first) # A stale release must not stop a stolen/reused voice.
	assert(engine.voices[0].held and engine.voices[0].note_id == newest)
	var chord := _samples(engine, 4800)
	assert(_rms(chord) > 0.03)
	engine.all_notes_off()
	_samples(engine, 4800)
	for voice in engine.voices:
		assert(not voice.active)
	engine = _plain_engine()
	engine.patch.output_gain = 1.0
	for i in range(8):
		engine.note_on(69)
	assert(_rms(_samples(engine, 4800)) > 0.3) # Eight unison voices also stay finite and bounded.
	return true


func _check_voice_stealing() -> bool:
	var engine := SynthEngine.new(1)
	engine.patch.envelope_enabled = false
	engine.patch.filter_enabled = false
	engine.note_on(69)
	var before := engine.render(4817)
	var slot := engine.voices[0]
	var old_id := engine.voices[0].note_id
	var new_id := engine.note_on(76)
	assert(engine.voices[0] == slot and slot.note == 76 and slot.note_id == new_id)
	var after := engine.render(144)
	assert(absf(after[0].x - before[-1].x) < 0.04)
	assert(engine.voices.size() == 1)
	engine.note_off(old_id)
	assert(engine.voices[0].held and engine.voices[0].note_id == new_id)
	engine.note_on(79)
	engine.note_off(engine.voices[0].note_id) # An immediate release must apply to the reused slot.
	_samples(engine, 4800)
	assert(not engine.voices[0].active)
	engine = _plain_engine()
	engine.patch.envelope_enabled = true
	engine.patch.release_seconds = 5.0
	var slots := engine.voices.duplicate()
	for i in range(64):
		var id := engine.note_on(48 + i % 36)
		assert(_rms(engine.render(240)) < 0.8)
		engine.note_off(id)
		assert(engine._notes.size() <= 8 and engine.voices.size() == 8)
		assert(engine.voices == slots)
	engine.all_notes_off()
	_samples(engine, 250000)
	assert(_rms(engine.render(480)) == 0.0)
	engine = SynthEngine.new()
	engine.patch.release_seconds = 5.0
	engine.patch.filter_envelope_enabled = true
	for waveform in [0, 2, 3]:
		engine.patch.waveform = waveform
		for i in range(128):
			engine.patch.filter_cutoff_hz = 200.0 if i % 16 < 8 else 20000.0
			var id := engine.note_on(48 + i % 36)
			engine.render(480)
			engine.note_off(id)
			for voice in engine.voices:
				for sample in voice._buffer:
					assert(is_finite(sample) and absf(sample) <= 1.00001, "Filter automation amplified a reused voice")
	for waveform in range(4):
		var peak := 0.0
		for sample in SynthWavetables.get_table(waveform, 6):
			peak = maxf(peak, absf(sample))
		assert(absf(peak - SynthWavetables.LEVELS[waveform]) < 0.00001)
	return true


func _check_filter_envelope() -> bool:
	var engine := _plain_engine()
	engine.patch.waveform = SynthPatch.Waveform.SAW
	engine.patch.filter_enabled = true
	engine.patch.filter_cutoff_hz = 4000.0
	engine.patch.filter_envelope_enabled = true
	engine.patch.filter_attack_seconds = 0.05
	engine.patch.filter_decay_seconds = 0.05
	engine.patch.filter_sustain_level = 0.0
	engine.note_on(69)
	engine.render(480)
	var dark := _rms(engine.render(480))
	engine.render(1440)
	var bright := _rms(engine.render(480))
	assert(bright > dark * 3.0)
	engine.render(4800)
	assert(_rms(engine.render(480)) < bright * 0.1)
	engine.patch.filter_envelope_enabled = false
	engine.render(4800)
	assert(_rms(engine.render(480)) > bright * 0.5)
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	instrument.apply_patch(engine.patch)
	var saved := instrument.capture_patch()
	instrument.set_parameter(&"filter_attack_seconds", 1.0)
	assert(saved.filter_attack_seconds == 0.05 and instrument.patch.attack_seconds == 0.01)
	instrument.free()
	return true


func _check_midi() -> bool:
	var clip := SynthMidiClip.new()
	assert(clip.load_file("res://resources/midi/test.mid"))
	print("MIDI fixture: ", clip.events.size(), " events; ", clip.duration, " seconds")
	assert(clip.events.size() == 88 and absf(clip.duration - 8.8) < 0.00001)
	var data := FileAccess.get_file_as_bytes("res://resources/midi/test.mid")
	var bundled: SynthMidiData = load("res://resources/midi/test.tres")
	assert(bundled.bytes == data and SynthMidiClip.new().parse(bundled.bytes))
	for end in range(data.size()):
		assert(not SynthMidiClip.new().parse(data.slice(0, end)))
	var engine := _plain_engine()
	var manual := engine.note_on(35)
	engine.play_midi(clip)
	engine.render(1)
	assert(engine._notes.size() == 5)
	var pitches: Array = []
	for voice in engine.voices:
		if voice.held:
			pitches.append(voice.note)
	for pitch in [35, 48, 52, 55, 72]:
		assert(pitches.has(pitch))
	engine.stop_midi()
	assert(not engine.is_midi_playing() and engine._notes[manual].held)
	for voice in engine.voices:
		assert(voice.source != &"midi" or not voice.held)
	var whole := _plain_engine()
	var chunked := _plain_engine()
	whole.play_midi(clip)
	chunked.play_midi(clip)
	var a := whole.render(120000)
	var b := _samples(chunked, 120000)
	for i in range(a.size()):
		assert(absf(a[i].x - b[i].x) < 0.000001)
	_samples(chunked, 310000)
	assert(not chunked.is_midi_playing())
	_samples(chunked, 4800)
	for voice in chunked.voices:
		assert(not voice.active)
	var pedal_clip := SynthMidiClip.new()
	assert(pedal_clip.parse(("4d546864000000060000000100604d54726b00000014" +
		"00903c6400b0407f60903c0060b0400000ff2f00").hex_decode()))
	engine = _plain_engine()
	engine.play_midi(pedal_clip)
	engine.render(24001)
	assert(engine.voices[0].held) # Velocity-zero note-off is held by CC64.
	engine.render(24000)
	assert(not engine.voices[0].held and not engine.is_midi_playing())
	return true


func _check_patches_and_keyboard() -> bool:
	var instrument := SynthInstrument.new()
	instrument.audio_enabled = false
	instrument.initial_patch = load("res://resources/presets/default.tres")
	instrument.add_child(load("res://scenes/modules/volume_module.tscn").instantiate())
	var keyboard := load("res://scenes/modules/keyboard_module.tscn").instantiate() as Node3D
	instrument.add_child(keyboard)
	root.add_child(instrument)
	var a := keyboard.find_child("WhiteKey_A4", true, false) as SynthKeyboardKey
	var c := keyboard.find_child("WhiteKey_C4", true, false) as SynthKeyboardKey
	var finger_a := Node3D.new()
	var finger_c := Node3D.new()
	root.add_child(finger_a)
	root.add_child(finger_c)
	a.get_node("TouchArea").touch(finger_a)
	c.get_node("TouchArea").touch(finger_c)
	assert(instrument.engine.voices[0].note == 69 and instrument.engine.voices[1].note == 60)
	assert(instrument.engine.voices[0].held and instrument.engine.voices[1].held)
	a.get_node("TouchArea").untouch(finger_a)
	assert(not instrument.engine.voices[0].held and instrument.engine.voices[1].held)
	instrument.presets.save_patch(&"My sound", instrument.capture_patch())
	instrument.set_parameter(&"waveform", SynthPatch.Waveform.SAW)
	var saved := instrument.presets.get_patch(&"My sound")
	assert(saved.waveform == SynthPatch.Waveform.SINE)
	saved.output_gain = 0.1
	assert(instrument.presets.get_patch(&"My sound").output_gain == 0.5)
	var other := SynthInstrument.new()
	other.apply_patch(saved)
	other.note_on(48)
	assert(other.patch.output_gain == 0.1 and instrument.patch.output_gain == 0.5)
	preload("res://scripts/synth/music_volume.gd").set_volume(0.8)
	assert(other.patch.output_gain == 0.1)
	assert(instrument.get_node("Volume/content/SliderLarge").value == 0.8)
	assert(instrument.initial_patch.output_gain == 0.5)
	assert(_rms(_samples(other.engine, 4800)) > 0.001)
	assert(_rms(_samples(instrument.engine, 4800)) > 0.01)
	keyboard.get_node("content").hide()
	assert(not instrument.engine.voices[1].held)
	finger_a.free()
	finger_c.free()
	other.free()
	instrument.free()
	return true


func _check_block_timing() -> bool:
	var a := _plain_engine()
	var b := _plain_engine()
	for engine in [a, b]:
		engine.patch.filter_enabled = true
		engine.patch.filter_envelope_enabled = true
		engine.patch.waveform = SynthPatch.Waveform.SAW
	a.note_on(69)
	b.note_on(69)
	var whole := a.render(4800)
	var blocks := _samples(b, 4800)
	for i in range(whole.size()):
		assert(absf(whole[i].x - blocks[i].x) < 0.000001)
	assert(a.frame_position == 4800 and b.frame_position == 4800)
	assert(is_equal_approx(a.get_waveform()[1023], whole[4799].x))
	return true


func _check_output() -> bool:
	var bus_index := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(bus_index, "SynthTest")
	var capture := AudioEffectCapture.new()
	AudioServer.add_bus_effect(bus_index, capture)
	root.audio_listener_enable_3d = true
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var listener := AudioListener3D.new()
	root.add_child(listener)
	listener.position = Vector3(0, 0, 1)
	listener.make_current()
	var instrument := SynthInstrument.new()
	var speaker := load("res://scenes/modules/speaker_module.tscn").instantiate() as Node3D
	instrument.add_child(speaker)
	instrument.audio_output = speaker.get_node("content/AudioOutput")
	instrument.audio_output.bus = &"SynthTest"
	root.add_child(instrument)
	var output := instrument.audio_output
	assert(output is AudioStreamPlayer3D)
	assert(output.global_position.is_equal_approx(speaker.get_node("content/SpeakerCone").global_position))
	assert(output.playing and output.stream is AudioStreamGenerator)
	instrument.note_on(69)
	await create_timer(0.2).timeout # Allow the real audio driver to start.
	var peak := 0.0
	for sample in instrument.engine.get_waveform():
		peak = maxf(peak, absf(sample))
	assert(peak > 0.001)
	await create_timer(0.15).timeout
	var available := capture.get_frames_available()
	assert(available > 0)
	assert(_rms(capture.get_buffer(available)) > 0.001)
	for note in [48, 52, 55, 60, 64, 67, 72]:
		instrument.note_on(note)
	await create_timer(0.2).timeout
	capture.clear_buffer()
	var skips := output.get_underruns()
	assert(instrument.play_midi("res://resources/midi/test.mid"))
	instrument.set_parameter(&"filter_envelope_enabled", true)
	instrument.set_parameter(&"release_seconds", 5.0)
	for cutoff in [200.0, 16000.0, 2000.0]:
		instrument.set_parameter(&"filter_cutoff_hz", cutoff)
		instrument.set_parameter(&"waveform", SynthPatch.Waveform.SAW)
		var id := instrument.note_on(60)
		instrument.note_off(id)
		OS.delay_msec(100) # Slow VR frames must not interrupt a chord or live edits.
		await create_timer(0.05).timeout
	assert(output.get_underruns() == skips, "Rendering stalled the audio producer")
	var recorded := capture.get_buffer(capture.get_frames_available())
	for i in range(0, recorded.size() - 256, 256):
		assert(_rms(recorded.slice(i, i + 256)) > 0.00001, "Audio contains a silent gap")
	instrument.all_notes_off()
	instrument.free()
	listener.free()
	camera.free()
	AudioServer.remove_bus(bus_index)
	return true


func _benchmark() -> void:
	var engine := SynthEngine.new()
	for note in [48, 52, 55, 60, 64, 67, 72, 76]:
		engine.note_on(note)
	engine.render(480)
	var started := Time.get_ticks_usec()
	for block in range(32):
		engine.render(480)
	print("Eight voices, 10 ms block: %.2f ms mean on this desktop" % ((Time.get_ticks_usec() - started) / 32000.0))
