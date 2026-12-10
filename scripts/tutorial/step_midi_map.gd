class_name SynthStepMidiMap
extends Resource

## Used before the first lesson with an assigned MIDI.
@export_file("*.mid", "*.midi") var default_midi_file: String = "res://resources/midi/midi1.mid"

## Tutorial lesson ID -> res:// MIDI path. Empty or missing entries inherit
## the nearest earlier assignment, or the default before any assignment.
## IDs are stable even when lessons or unlock steps are reordered.
@export var midi_by_step: Dictionary[String, String] = {}
