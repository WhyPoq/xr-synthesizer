# VR sliders

Pinch while the index finger overlaps a slider handle, then move the hand up/down. Open the pinch to release. Either hand can control a slider; only one hand can own it at a time.

`HandInteractor` uses the existing pose detector's pinch events. Its selection area follows the index-fingertip `BoneAttachment3D`, with a 25 mm sphere radius. The separate `drag_point` references the hand's tracked `XRNode3D` (palm). Finger movement while opening a pinch therefore does not drive the slider. Change the radius in `scenes/interaction/hand_interactor.tscn`.

`ControlGrabArea` handles exclusive ownership and emits `grabbed`, `moved`, and `released`. The interactor supplies the palm position for both acquisition and movement, preserving the initial offset. A held control stays captured when the fingertip leaves its area, until the pinch ends or tracking is lost. Collision layer 20 is reserved for selection areas.

`SynthSlider` stores its value in real units and handles its own linear/logarithmic travel and label. A child `SynthParameterBinding` connects it to a setting in the ancestor `SynthInstrument`. The instrument sends updates through a per-parameter signal without searching controls. Multiple controls can watch the same parameter.

Volume and sustain display percentages, cutoff displays Hz, and attack/decay/release display seconds. Cutoff and envelope times use logarithmic ranges. Configure each slider in its module scene; travel limits match the model's tick marks.

Run the headless check from the project root:

```sh
godot --headless --xr-mode off --audio-driver Dummy --path . --script tests/controls_smoke.gd
```
