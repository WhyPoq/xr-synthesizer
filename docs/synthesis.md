# Synthesis

Each `SynthInstrument` owns an independent patch, eight-voice `SynthEngine`, in-memory `SynthPresetLibrary`, and `AudioStreamGenerator` output. The visible controls only edit its patch. Background instruments need no panel or keyboard.

The engine produces stereo PCM at 48 kHz: band-limited sine/triangle/saw/square tables → a 12 dB/octave Butterworth low-pass filter per voice → velocity and amplitude ADSR → voice sum, instrument volume, and a soft output limiter. Low/Middle/High shift keyboard pitch down one octave, unchanged, or up one octave. Filter and envelope switches bypass their respective stages.

Envelopes and oscillator phase advance per audio sample. Live changes affect sounding voices without restarting them. Gain, pitch, filter coefficients/bypass, envelope bypass, and waveform changes transition over a few milliseconds. Bypassed envelopes still use a short gate fade to prevent clicks. Voice stealing prefers released voices, then the oldest held voice, and fades its last sample into the replacement.

The common note interface uses MIDI pitches, velocity 0–1, source IDs, and unique note IDs:

```gdscript
var id = instrument.note_on(60, 0.8, &"sequence")
instrument.note_off(id)
instrument.all_notes_off(&"sequence")
```

`engine.frame_position` is the count of generated sample frames for a future shared MIDI transport. MIDI file parsing/playback is not implemented yet; it should call the same note interface. Note IDs prevent an old release or one input source from stopping another note with the same pitch.

Factory patches are editable `.tres` resources; the main scene uses `resources/presets/default.tres`. Assign another resource to an instrument's `initial_patch`. Player patches are copies held only in memory:

```gdscript
instrument.presets.save_patch(&"My bass", instrument.capture_patch())
var saved = instrument.presets.get_patch(&"My bass")
instrument.apply_patch(saved)

var background = SynthInstrument.new()
background.apply_patch(saved)
add_child(background)
background.note_on(48, 1.0, &"sequence")
```

Saving, retrieving, and applying patches do not share mutable settings. Nothing writes player presets or performances to disk. Applying a patch updates bound controls and the running engine through the existing parameter signals.

The oscilloscope reads the actual post-filter/envelope/volume mixed samples from a bounded history buffer. Its 384×384 viewport updates at 30 Hz when visible, with a rising zero-crossing trigger. Chords display their composite waveform; silence becomes a flat line.

The GDScript backend precomputes waveform tables and reuses voice buffers. A dedicated high-priority thread renders blocks of at most 5 ms, independently of rendering and physics. The queue targets 20 ms or one audio-driver mix period plus 10 ms, whichever is larger; buffer capacity is separate from queued latency. This also handles the Dummy test driver's unusually large batches. Engine note events, parameter writes, and waveform reads use a mutex; the worker never accesses scene nodes. Use `instrument.set_parameter()` for live edits instead of writing `patch` fields directly.

`AudioOutput.get_underruns()` exposes skipped playback buffers. The playback test captures an eight-note chord while repeatedly stalling the main thread for 100 ms and changing parameters, checking both underruns and silent gaps. Profile on the target headset before increasing polyphony or adding many simultaneous instruments; the backend can be replaced without changing controls or note sources.

Run checks from the project root:

```sh
godot --headless --xr-mode off --audio-driver Dummy --path . --script tests/synth_smoke.gd
godot --headless --xr-mode off --audio-driver Dummy --path . --script tests/controls_smoke.gd
```
