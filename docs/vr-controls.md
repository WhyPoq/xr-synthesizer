# Buttons, switches, and lights

Touch a button or switch with the index fingertip. A contact activates once. Switches remain latched until all fingers leave their larger `ReleaseArea`, which extends 12 mm beyond the activation box on each side. Crossing just the inner boundary or briefly losing tracking does not rearm a switch. Buttons rearm when all contacts leave. The fingertip detector is a 28 mm capsule with a 6 mm radius, offset 8 mm back along the finger's local Y axis so it extends inside the finger. It uses layer 22 and monitors touch areas on layer 21, separately from the larger pinch-selection area used by [sliders](vr-sliders.md).

`SynthButtonGroup` is a separate `content/ButtonGroup` object, instanced from `scenes/controls/button_group.tscn`. It stores an integer selection for Low/Middle/High or Sine/Triangle/Saw/Square and updates only the previous and new button. Button `active_changed` signals connect directly to their lights: selected is yellow, inactive is dark grey.

`SynthSwitch` stores a boolean. Its `toggled` signal updates its red/green light. Both labels are children of the moving rocker, slightly above its surface. Switching a module off preserves its slider settings and bypasses that audio stage, with a short transition to avoid clicks.

`ControlTouchArea` handles contact activation and last-finger release; `ControlMotion` reuses cancellable 60 ms tweens. Buttons rise 2 mm when inactive and depress 4.5 mm when selected, relative to their original pose. `SynthIndicatorLight` owns an opaque, lit lens material with glossy highlights and colored emission. Inactive group lights use dark grey (0.12); switch lights emit in both red/off and green/on states. There are no additional light nodes, transparency, or glow post-processing.

Controls are standalone nodes with a typed `value`, `value_changed`, and `set_value()`: sliders use floats in Hz/seconds/gain, button groups use integers, and switches use booleans. A child `SynthParameterBinding` connects any control to the ancestor instrument. Bindings live in module scenes; interaction and presentation live in control scenes. Parameter updates from code refresh the corresponding control through a per-parameter signal. There is no shared control base class.

Module scenes use the `_module.tscn` suffix and have only `base` (housing/screws) and `content` (controls, labels, groups, bindings) at their roots. Hide `content` to leave the base visible; hidden areas ignore new touches and release held keys. The main scene keeps the keyboard alongside the modules, rather than inside the speaker.

Control scenes include `push_button.tscn`, `toggle_switch.tscn`, the two slider sizes, `indicator_light.tscn`, and `keyboard_key.tscn`. The hand rig scene is in `scenes/interaction/`; the keyboard scene is `scenes/modules/keyboard_module.tscn`.
