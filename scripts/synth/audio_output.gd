class_name SynthAudioOutput
extends AudioStreamPlayer3D

const AudioWorker = preload("res://scripts/synth/audio_worker.gd")

var engine: SynthEngine
var _worker: RefCounted


func _init() -> void:
	max_db = 0.0


func start(synth_engine: SynthEngine) -> void:
	engine = synth_engine
	SynthWavetables.prepare()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = engine.sample_rate
	# Some drivers consume large batches; the queue must cover at least one batch.
	var mix_period := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	var queue_seconds := maxf(0.020, mix_period + 0.010)
	generator.buffer_length = maxf(0.06, queue_seconds * 2.0)
	stream = generator
	play()
	_worker = AudioWorker.new(engine, get_stream_playback(), queue_seconds)
	_worker.start()


func get_underruns() -> int:
	return _worker.get_underruns()


func _exit_tree() -> void:
	if _worker:
		_worker.stop()
		_worker = null
	stop()
