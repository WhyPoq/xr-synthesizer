extends Node

const MusicVolume = preload("res://scripts/synth/music_volume.gd")

func _ready() -> void:
	get_parent().ready.connect(_bind, CONNECT_ONE_SHOT)

func _bind() -> void:
	var slider := get_parent() as SynthSlider
	slider.value_changed.connect(MusicVolume.set_volume)
	MusicVolume.watch_volume(slider.set_value)
