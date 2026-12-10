# XR Synthesizer

## Control sounds (WAV only)

Copy your `.wav` files into `assets/audio/`. Disable looping for button, switch
and keyboard clicks in the Import dock, then click Reimport. For the slider WAV,
enable Normalize and Forward looping, then Reimport. Open
`resources/audio/control_sounds.tres` and assign the WAV files in the Inspector:

| Property | Used for |
| --- | --- |
| Button Press | All push/plastic buttons, including tutorial and Play/Stop |
| Switch Toggle | Toggle switches, in either direction |
| Slider Move | Large and small sliders while dragging |
| Key Press | Optional mechanical keyboard press click |
| Key Release | Optional mechanical keyboard release click |

Empty slots are silent. The resource also has volume settings for each control
type. The slider WAV loops continuously while moving, without repeated restarts.
It stops immediately on release, stationary drag updates, hiding or focus loss;
an idle timeout of 60 ms stops it when movement updates cease. Slider Volume Db
defaults to -12 dB after normalization and can be adjusted in this resource.
Only user interactions play these sounds; setting parameters from code is silent.
Keyboard clicks are separate from the notes played by the synthesizer.

For unlock sounds, open `scenes/tutorial/module_unlock_zone.tscn` and set:

- **UnlockCharge > Stream**: your charging WAV. Enable **Forward** looping in
  that WAV's Import settings and Reimport. It plays at its original pitch;
  code fades its volume in/out.
- **UnlockComplete > Stream**: your completion WAV, with looping disabled.
  Adjust this player's **Volume dB** to set completion loudness.

Set these on the reusable unlock scene to apply them to all module unlocks.
Use separate files for looping charge audio and one-shot control/completion sounds.

## Precise slider adjustment

While pinching a slider, pull your hand away from its rail to slow adjustment.
Move closer again for normal speed. Distance changes do not move the value by
themselves. Each slider exposes **Precision Distance** (extra distance in metres
that halves speed) and **Minimum Drag Speed** (default 10% of normal speed).

## Step MIDI playback

`scenes/modules/play_panel.tscn` uses `play_panel_base.glb` and provides Play and
Stop buttons above the speaker. Play starts the current tutorial step's MIDI
through the current synth settings. Further Play presses are ignored until the
music stops or finishes. Stop releases MIDI notes while preserving
keyboard notes. Changing steps stops playback.

To assign MIDI, open `resources/midi/tutorial_step_midi.tres` in Godot's Inspector
and edit **Midi By Step**. Each key is a stable lesson ID from
`scripts/tutorial/tutorial_lessons.gd`; each value is a `res://` path to a `.mid`
or `.midi` file. For example, `"bass": "res://resources/midi/midi3.mid"`.
Empty or missing paths reuse the nearest earlier step's MIDI, including during
unlock steps. **Default Midi File** supplies music before the first assignment.
The panel stays available throughout the tutorial. The assignments are starting
defaults you can replace.

The panel's **Step Midi** property selects this resource; **Instrument** and
**Tutorial** are wired in `scenes/synthesizer.tscn`.

Name: Konstantin Skliar

Student Number: D23125128

Class Group: TU856


## Proposal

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
