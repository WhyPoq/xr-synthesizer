class_name SynthAudioOutput
extends AudioStreamPlayer3D

const AudioWorker = preload("res://scripts/synth/audio_worker.gd")
const MusicVolume = preload("res://scripts/synth/music_volume.gd")

var engine: SynthEngine
var _worker: RefCounted
var _stats_time: float = 0.0
var _last_underruns: int = 0


func _init() -> void:
	max_db = 0.0
	MusicVolume.ensure_bus()
	bus = MusicVolume.BUS_NAME


func start(synth_engine: SynthEngine) -> void:
	engine = synth_engine
	SynthWavetables.prepare()
	var generator := AudioStreamGenerator.new()
	generator.mix_rate = engine.sample_rate
	# Some drivers consume large batches; the queue must cover at least one batch.
	var mix_period := AudioServer.get_time_since_last_mix() + AudioServer.get_time_to_next_mix()
	var queue_seconds := maxf(0.020, mix_period + 0.010)
	if OS.get_name() == "Android":
		queue_seconds = maxf(queue_seconds, mix_period * 2.0 + 0.005)
	generator.buffer_length = maxf(0.06, queue_seconds * 2.0)
	stream = generator
	play()
	_worker = AudioWorker.new(engine, get_stream_playback(), queue_seconds)
	_worker.start()


func get_underruns() -> int:
	return _worker.get_underruns()


func get_audio_stats() -> Dictionary:
	return _worker.get_stats()


func _process(delta: float) -> void:
	_stats_time += delta
	if not _worker or _stats_time < 1.0:
		return
	_stats_time = 0.0
	var stats := get_audio_stats()
	if stats.underruns > _last_underruns:
		push_warning("Synth audio underruns: %d; render load %.0f%%; queued %.1f ms" %
			[stats.underruns, stats.render_load * 100.0, stats.queued_ms])
	_last_underruns = stats.underruns


func _exit_tree() -> void:
	if _worker:
		_worker.stop()
		_worker = null
	stop()
