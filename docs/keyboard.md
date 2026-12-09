# Keyboard

`scenes/modules/keyboard_module.tscn` uses the 13 separate keys in the existing piano model. At startup, `scripts/instruments/keyboard.gd` wraps each mesh in the reusable `keyboard_key.tscn` control while preserving its original placement.

Each finger selects only one overlapping key. When first entering overlapping keys, it chooses the nearest and holds that selection until leaving its collider; it then releases that key before selecting another. Different fingers can hold different keys, and a key releases when its last finger leaves. Tracking loss and hiding `content` also release keys.

Keys C4–C5 send MIDI pitches 60–72 to the ancestor `SynthInstrument`. Each press gets a unique note ID; release stops that occurrence without affecting another source playing the same pitch. An exported `instrument` reference can target another instrument explicitly. Standalone keyboards still animate when no instrument is assigned.

Keys reuse `ControlTouchArea`, the fingertip capsule, and `ControlMotion`. Each mesh pivots at its rear top edge: 2.5 degrees for white keys and 3 degrees for black keys. Touch boxes cover almost the entire key mesh, inset 2 mm on every side, including its length and thickness. They stay stationary while meshes animate.
