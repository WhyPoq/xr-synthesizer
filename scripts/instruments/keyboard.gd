extends Node3D

const KEY_SCENE := preload("res://scenes/controls/keyboard_key.tscn")
const NOTES := {"C4": 60, "CSharp4": 61, "D4": 62, "DSharp4": 63, "E4": 64,
	"F4": 65, "FSharp4": 66, "G4": 67, "GSharp4": 68, "A4": 69, "ASharp4": 70,
	"B4": 71, "C5": 72}

@export var instrument: SynthInstrument

var _held_notes: Dictionary = {}
var _source: StringName


func _ready() -> void:
	if not instrument:
		var ancestor := get_parent()
		while ancestor and not ancestor is SynthInstrument:
			ancestor = ancestor.get_parent()
		instrument = ancestor as SynthInstrument
	_source = StringName("keyboard_%d" % get_instance_id())
	for mesh: MeshInstance3D in $content/Model.find_children("*", "MeshInstance3D", true, false):
		var key := KEY_SCENE.instantiate() as SynthKeyboardKey
		key.name = mesh.name
		key.transform = mesh.transform
		key.is_black = mesh.name.begins_with("BlackKey")
		key.mesh = mesh
		var note: int = NOTES[String(mesh.name).get_slice("_", 1)]
		key.key_pressed.connect(_on_key_pressed.bind(note))
		key.key_released.connect(_on_key_released.bind(note))
		mesh.name = "Mesh"
		mesh.get_parent().add_child(key)


func _on_key_pressed(note: int) -> void:
	if instrument:
		_held_notes[note] = instrument.note_on(note, 1.0, _source)


func _on_key_released(note: int) -> void:
	if instrument and _held_notes.has(note):
		instrument.note_off(_held_notes[note])
	_held_notes.erase(note)


func _exit_tree() -> void:
	if is_instance_valid(instrument):
		for note_id in _held_notes.values():
			instrument.note_off(note_id)
