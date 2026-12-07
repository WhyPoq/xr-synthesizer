# Synthesis

Each `SynthInstrument` owns an independent patch, eight-voice `SynthEngine`, in-memory `SynthPresetLibrary`, and `AudioStreamGenerator` output. The visible controls only edit its patch. Background instruments need no panel or keyboard.

The main instrument's `audio_output` points to `Speaker/content/AudioOutput`, an `AudioStreamPlayer3D` at the speaker cone. Sound follows the module with distance attenuation and stereo positioning relative to the XR camera's listener. Instruments without an assigned output create one at their own position. Audio generation still runs on the dedicated worker thread.

The engine produces stereo PCM at 48 kHz: band-limited sine/triangle/saw/square tables → a two-stage low-pass filter per voice → velocity and amplitude ADSR → voice sum, instrument volume, and a soft output limiter. Both filter stages use bounded one-pole blends; their coefficient is compensated so the combined response is -3 dB at the cutoff slider's frequency. This avoids gain bursts during rapid envelope/cutoff changes. Low/Middle/High shift keyboard pitch down two octaves, unchanged, or up one octave. Filter and envelope switches bypass their respective stages.

Oscillator phase advances per audio sample. ADSR targets update every 32 samples (0.67 ms at 48 kHz), with volume interpolated per sample between targets. The hot loop uses typed local state rather than per-sample object calls. Live changes affect sounding voices without restarting them. Gain, pitch, filter coefficients/bypass, envelope bypass, and waveform changes transition over a few milliseconds. Bypassed envelopes still use a short gate fade to prevent clicks. When full, the pool immediately reassigns the oldest released voice, otherwise the oldest held voice. It resets both envelopes, preserves oscillator/filter continuity, and smooths amplitude over 1.5 ms. There are no pending replacements or extra tail voices; stale note IDs cannot release a replacement. Fixed mixing headroom and no proximity gain boost keep full chords from clipping. Saw and square tables have hidden amplitude factors of 0.75 and 0.65 respectively.

`Envelope` is the volume ADSR. `FilterEnvelope` inherits the same scene with separate parameter bindings, so controls, animations, and indicators stay shared. Its switch enables a per-note ADSR sweep from 20 Hz to the low-pass cutoff slider's value on a logarithmic scale. Sustain controls the position within that sweep. Filter ADSR runs at a 32-sample control interval with smoothly interpolated coefficients; disabling the low-pass filter bypasses the whole filter stage. Both envelopes are part of patch snapshots and live editing.

The common note interface uses MIDI pitches, velocity 0–1, source IDs, and unique note IDs:

```gdscript
var id = instrument.note_on(60, 0.8, &"sequence")
instrument.note_off(id)
instrument.all_notes_off(&"sequence")
```

`engine.frame_position` counts generated sample frames. MIDI events split audio blocks at their exact sample positions, independent of render frame rate. Note IDs prevent an old release or one input source from stopping another note with the same pitch.

The **Test MIDI / Play / Stop** button below the speaker cone plays an original four-bar chord progression plus an overlapping melody, with a tempo change (8.8 seconds). Its `resources/midi/test.tres` contains the bytes of `test.mid` as a referenced `SynthMidiData` resource, so Android exports include it automatically even if the editor's raw-file include filter is stale. Press again to stop; natural completion resets the button and light. Release tails finish normally. Playback uses the current patch and responds to live edits; the keyboard can play alongside it within the same voice limit.

Use `instrument.play_midi("res://resources/midi/test.mid")` and `instrument.engine.stop_midi()` in code. The loader supports Standard MIDI File formats 0/1 with PPQ timing, tempo maps, running status, note velocities, overlapping notes, and CC64 sustain. All channels use this instrument's patch; program changes, pitch bend, and other controllers are ignored. SMPTE timing and format 2 are rejected. Parsing happens off the audio worker; the Android export includes `.mid`/`.midi` files.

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

The GDScript backend precomputes waveform tables and reuses voice buffers. A dedicated high-priority thread renders blocks of at most 5 ms, independently of rendering and physics. On Android it requests audio thread priority, falling back to display priority if restricted, and queues two driver mix periods plus 5 ms to absorb scheduler jitter. Other platforms target 20 ms or one driver period plus 10 ms, whichever is larger. Each underrun adds 5 ms of queue margin, capped at 60 ms (or the initial target for drivers with larger batches). Buffer capacity is separate from queued latency. Engine note events, parameter writes, and waveform reads use a mutex; the worker never accesses scene nodes. Use `instrument.set_parameter()` for live edits instead of writing `patch` fields directly.

`AudioOutput.get_audio_stats()` reports underruns, average render load (1.0 means the audio deadline is fully consumed), worst render block time, and queued/target milliseconds. New underruns also produce a throttled console warning. `get_underruns()` remains available. The playback test captures an eight-note chord while repeatedly stalling the main thread for 100 ms and changing parameters, checking both underruns and silent gaps. Profile on the target headset before increasing polyphony or adding many simultaneous instruments; the backend can be replaced without changing controls or note sources.

Run checks from the project root:

```sh
godot --headless --xr-mode off --audio-driver Dummy --path . --script tests/synth_smoke.gd
godot --headless --xr-mode off --audio-driver Dummy --path . --script tests/controls_smoke.gd
```
