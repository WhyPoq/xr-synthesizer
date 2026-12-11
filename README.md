# XR Synthesizer

The game icon is AI-generated using ChatGPT image generation.

**Name:** Konstantin Skliar

**Student Number:** D23125128

**Class Group:** TU856

**Team:** Individual project

**Video:** [Project walkthrough on YouTube](https://www.youtube.com/watch?v=dzG61vI3C68)

[![XR Synthesizer video walkthrough](https://img.youtube.com/vi/dzG61vI3C68/hqdefault.jpg)](https://www.youtube.com/watch?v=dzG61vI3C68)

## Description of the project

XR Synthesizer teaches the basics of sound synthesis through a virtual instrument
in XR. The learner uses their hands to play a keyboard, press buttons,
flip switches, and move sliders to create new sounds.

The tutorial introduces these controls one module at a time. There are several challenges which give a sample sound and ask the user to match the settings to produce the same sound.

At the end, the learner makes a pad, a pluck, and a bass sound. These three sounds
then play together as a song.

## Instructions for use

### Setup

The main scene is `scenes/synthesizer.tscn`. The project includes an Android export preset for Meta Quest. Install the Android export tools and build template before exporting, and enable hand tracking on the headset.

### Playing

1. Follow the tutorial screen
2. Press keyboard keys with your fingers to play notes
3. Change synth settings to create new sounds
4. Pinch a slider and move your hand to adjust it. While holding it, move your
   hand away from the slider while still pinching for finer adjustment

## How it works

The project was built on [Godó Hands](https://github.com/skooter500/hands)
starter project. The hand-tracking and XR setup came from that base, including
the hand models, pose detector, OpenXR configuration, and XR libraries

### Project structure

```text
scenes/synthesizer.tscn     Main scene: XR setup, instrument, and tutorial
scenes/controls/            Reusable buttons, switches, sliders, keys, and lights
scenes/modules/             Panels assembled from controls and models
scenes/interaction/         Hand interaction
scenes/tutorial/            Module unlock cube
scenes/instruments/         Keyboard scene
scripts/controls/           Touch, pinch, control movement, and control sounds
scripts/synth/              Synthesis, audio output, MIDI, and synth settings
scripts/tutorial/           Lessons
scripts/instruments/        Keyboard logic
scripts/visuals/            Oscilloscope drawing
resources/                  Sound assignments, MIDI files, and default synth settings
assets/                     Models, materials, textures, and WAV files
addons/                     Third-party XR and hand-tracking libraries
examples/hands/             Camera and fingertip setup retained from the starter
```

### Architecture

`SynthPatch` stores the settings that define a sound: wave shape, pitch range,
filter cutoff, and envelope values. It does not generate audio itself. Saving a
pad, pluck, or bass sound makes a copy of these settings for later playback.

`SynthVoice` generates the audio for one note using those settings. It tracks
the note's pitch, waveform position, filter state, and envelope stage. Playing
a three-note chord uses three voices, so each note can start and fade separately.

`SynthInstrument` connects the sound controls to the engine. A wave, pitch,
filter, or envelope control emits a signal; a parameter binding passes its value
to `SynthInstrument`, which updates a shared `SynthPatch`. For example, moving the cutoff
slider changes `filter_cutoff_hz`, and the engine uses that value while rendering the next audio
block. Keyboard keys and MIDI playback send note-on and note-off events to the
same engine.

`SynthEngine` manages the active `SynthVoice` objects and mixes their samples.
The audio worker renders blocks on a separate thread and fills the playback
buffer used by `SynthAudioOutput`. This keeps audio generation separate from
hand tracking and scene updates.

`SynthTutorial` sits above the instrument: it chooses which modules are visible,
checks answers, and stores the three final patches. The panels reuse the same
control scenes, so button detection or slider movement can be changed in one
place for the whole instrument.

### Project settings

| Resource | What to edit |
| --- | --- |
| `scripts/tutorial/tutorial_lessons.gd` | Lesson text, recipes, and answer checks |
| `resources/midi/tutorial_step_midi.tres` | Music for each step and the final parts |
| `resources/audio/control_sounds.tres` | Button, switch, slider, and keyboard WAV effects |
| `scenes/tutorial/module_unlock_zone.tscn` | Unlock effects and sounds |

## List of classes/assets in the project

### Synthesis and playback

These files are in `scripts/synth/`.

| Class/file | Purpose | Source |
| --- | --- | --- |
| `SynthInstrument` (`synth_instrument.gd`) | Receives parameter edits and note events; captures and restores patches. | Self written |
| `SynthPatch` (`synth_patch.gd`) | Stores wave, pitch range, filter, and envelope settings with valid ranges. | Self written | Assigns notes to voices, schedules MIDI events, and mixes audio samples. | Project code (Codex-assisted) |
| `SynthVoice` (`synth_voice.gd`) | Renders one note's oscillator, filter, and envelope; smooths sound changes. | Written with codex help |
| `SynthWavetables` (`wavetables.gd`) | Builds sine, triangle, saw, and square tables with fewer harmonics for high notes. | Codex-written |
| `SynthEnvelope` (`envelope.gd`) | Calculates the Attack, Decay, Sustain, and Release stages. | Written with codex help  |
| `SynthAudioOutput` (`audio_output.gd`) | Sets up the 3D audio stream and starts its worker. | Written with codex help |
| `audio_worker.gd` | Renders audio on a thread and keeps the playback buffer filled. | Written with codex help |
| `SynthMidiClip` (`midi_clip.gd`) | Reads MIDI note, tempo, and sustain-pedal events. | Codex-written |
| `SynthMidiData` (`midi_data.gd`) | Resource type for storing MIDI bytes inside Godot. | Self written |
| `midi_ensemble.gd` | Renders and mixes the three final instrument parts on one clock. | Written with codex help |
| `SynthPresetLibrary` (`preset_library.gd`) | Keeps named copies of patches in memory. | Self written |
| `SynthParameterBinding` (`parameter_binding.gd`) | Connects a control's value to an instrument parameter in both directions. | Self written |
| `music_volume.gd` | Creates and controls the shared Music bus. | Written with codex help |
| `music_volume_binding.gd` | Connects the Volume slider to the Music bus. | Written with codex help |

### Controls and keyboard

Control scripts are in `scripts/controls/`; the keyboard script is in
`scripts/instruments/`.

| Class/file | Purpose | Source |
| --- | --- | --- |
| `hand_interactor.gd` | Uses hand tracking and pinch gestures to select, move, and release sliders. | Self written |
| `FingerTouchDetector` (`finger_touch_detector.gd`) | Tracks fingertip contacts and selects a single key when key areas overlap. |Self written |
| `ControlTouchArea` (`control_touch_area.gd`) | Checks press depth and prevents another activation until the release delay ends. | Self written |
| `ControlGrabArea` (`control_grab_area.gd`) | Gives one hand ownership of a grabbed slider and forwards drag positions. | Self written |
| `SynthButton` (`synth_button.gd`) | Emits a press signal, plays its click, and tracks its selected state. | Self written |
| `SynthButtonGroup` (`synth_button_group.gd`) | Keeps one wave-shape or pitch-range button selected at a time. | Self written |
| `SynthSwitch` (`synth_switch.gd`) | Toggles a module on or off and updates the rocker position. | Self written |
| `SynthSlider` (`synth_slider.gd`) | Converts dragging into a value, moves the handle, and updates its number label. | Self written |
| `ControlMotion` (`control_motion.gd`) | Tweens button positions and switch angles between their two states. | Self written |
| `SynthIndicatorLight` (`indicator_light.gd`) | Changes the lens material and glow when a control changes state. | Self written |
| `SynthControlSounds` (`control_sounds.gd`) | Stores the assigned WAV effects and their playback levels. | Self written |
| `SynthControlFeedback` (`control_feedback.gd`) | Plays control clicks and starts or stops the slider movement loop. | Self written |
| `SynthKeyboardKey` (`keyboard_key.gd`) | Animates a key and emits key-press and key-release signals. | Self written |
| `keyboard.gd` | Maps the model's named keys to MIDI pitches and sends notes to the instrument. | Self written |
| `SynthMidiPanel` (`midi_panel.gd`) | Handles Play/Stop, selects the step's music, and starts the final song. | Written with codex help |

### Tutorial and display

| Class/file | Purpose | Source |
| --- | --- | --- |
| `SynthTutorial` (`scripts/tutorial/synth_tutorial.gd`) | Handles navigation, hints, reference notes, answers, and saved final sounds. | Self written |
| `SynthTutorialLessons` (`scripts/tutorial/tutorial_lessons.gd`) | Defines lesson text, reference patches, recipes, and answer tolerances. | Self written |
| `SynthModuleUnlockZone` (`scripts/tutorial/module_unlock_zone.gd`) | Tracks the hand hold and animates the unlock cube and its sounds. | Written with codex help |
| `SynthStepMidiMap` (`scripts/tutorial/step_midi_map.gd`) | Stores MIDI paths for lesson IDs and the three final parts. | Self written |
| `scripts/visuals/oscilloscope.gd` | Reads the instrument's samples and displays a viewport texture on the screen. | Written with codex help |
| `SynthScopeDraw` (`scripts/visuals/scope_draw.gd`) | Draws the green waveform and grid from those samples. | Written with codex help |

### Scenes and project assets

| Asset/location | Description | Source |
| --- | --- | --- |
| `assets/icons/icon.png` | Game icon used in Godot and the Android launcher. | AI-generated using ChatGPT image generation |
| `scenes/synthesizer.tscn` | Places the instrument panels, keyboard, tutorial, and tracked hands. |Adapted from [Godó Hands](https://github.com/skooter500/hands) |
| `scenes/controls/`, `scenes/modules/` | Assemble models, collision areas, labels, lights, and parameter bindings. | Self created |
| `scenes/tutorial/module_unlock_zone.tscn` | Glass cube, outline, progress text, and unlock audio players. | Codex-assisted |
| `assets/synth_assets/controls/` | Push and plastic buttons, rocker switch, two slider sizes, and indicator light. | Made by me in Blender |
| `assets/synth_assets/modules/` | Panel bases for the speaker, screens, playback controls, and other modules. | Self created in Blender |
| `assets/synth_assets/keyboard/piano.glb` | Keyboard with separately named white and black key meshes. | Self created in Blender |
| `assets/synth_assets/details/` | Wave-shape symbols, ADSR diagram, label plates, screws, and speaker cone. | Self created in Blender |
| `assets/synth_assets/materials/` | Shared wood, metal, plastic, key, and screen materials. | Self created in Blender |
| `assets/synth_assets/textures/` | Wood, metal, plastic, and screen images used by the model materials. | [ambientCG](https://ambientcg.com/) and [Poly Haven](https://polyhaven.com/) |
| `button_press.wav`, `switch.wav`, `slider_loop.wav` | Button click, switch click, and looping slider movement sound. | Self made in REAPER |
| `key_press.wav`, `key_release.wav` | Separate effects for pressing and releasing keyboard keys. | Self made in REAPER |
| `unlock_charging.wav`, `unlock_complete.wav` | Sound while holding an unlock cube and sound when it finishes. | Self made in REAPER |
| `resources/midi/midi*.mid` | Short music clips used while learning the controls. | Self made in REAPER |
| `resources/midi/final_*_test.mid` | Separate clips for trying the pad, pluck, and bass recipes. | Self made in REAPER |
| `final_chords.mid`, `final_pluck.mid`, `final_bass.mid` | The three parts played together at the end. | Self made in REAPER |
| `resources/presets/default.tres` | Starting instrument settings. | Project resource (Codex-assisted) |


### Borrowed components

| Component | Use | Source |
| --- | --- | --- |
| Base project, hand tracking, and XR setup | Starting scene, hand models, pose detection, OpenXR setup, bundled XR libraries, and camera/fingertip setup retained in `examples/hands/`. | Adapted from  [Godó Hands](https://github.com/skooter500/hands) |
| `addons/godot-xr-tools/` | XR support scenes and functions. | [Godot XR Tools](https://github.com/GodotVR/godot-xr-tools) |
| `addons/godotopenxrvendors/` | Device-specific OpenXR features, including Quest passthrough. | [Godot OpenXR Vendors](https://github.com/GodotVR/godot_openxr_vendors) |
| `addons/hand_pose_detector/` | Hand models, pose detection, and pinch recognition. | [Hand Pose Detector](https://github.com/Malcolmnixon/GodotHandPoseDetector) |
| `addons/debug_draw_3d/` | Drawing/debugging utility included with the starter. | [Debug Draw 3D](https://github.com/DmitriySalnikov/godot_debug_draw_3d) |

## References

- [Godó Hands](https://github.com/skooter500/hands) — base project, hand tracking, and XR setup.
- [Godot XR Tools](https://github.com/GodotVR/godot-xr-tools) — XR support scenes and functions.
- [Godot OpenXR Vendors](https://github.com/GodotVR/godot_openxr_vendors) — device-specific OpenXR features.
- [Hand Pose Detector](https://github.com/Malcolmnixon/GodotHandPoseDetector) — hand models and pose detection.
- [Debug Draw 3D](https://github.com/DmitriySalnikov/godot_debug_draw_3d) — debugging utility included with the starter.
- [ambientCG](https://ambientcg.com/) — texture images.
- [Poly Haven](https://polyhaven.com/) — texture images.

## What I am most proud of in the assignment

- **Blender models:** I learned Blender for this project and made the instrument's
  panels, buttons, switches, sliders, keyboard, and small details such as screws
  and wave-shape symbols. The controls have separate moving parts, so the button
  caps, slider handles, and keys can move inside Godot.
- **Sound effects:** I made the clicks, key press/release sounds, slider loop, and
  unlock sounds in REAPER. This really adds to the feel and makes it so much more engaging to use.
- **Sound synthesis code:** Instead of just using prerecorded wav files, there is code to do sound generation. Additionally, to be performant and not lag, audio worker needed to be used, it fixed the audio artifacts.

## What I learned

I learned the basics of blender modeling, uv unwrapping and texturing.

Also, I learned more in depth how to use Godot for XR interactions and, overall, many features of godot such as Resources, StringName, RefCounted, etc.

Additionally, I learned how to generate sounds programmatically.

## Proposal submitted earlier

The user will learn how to generate sounds using synthesizers

How will users learn:

1) Users will be introduced to each component of the synthesizer step by step:
    - Oscillator (sin, triangle, saw, square)
    - Filter
    - Envelope (can control both filter and amplitude)

2) Users will get a challenge on each step:
    - Identify the shape of the wave they hear
    - Try to tweak the filter to closely match the reference sound
    - Create fade in effect using envelope

3) After the introduction, users will be able to create 3 instruments (f.e., bass, flute, strings) and they will be used to play a song

For technologies, XR tools will be used to allow for all the interactions with the synthesizer (nobs, switches, buttons)

I will be working on the project alone

![Keyboard cat](images/Keyboard_cat.jpg)
