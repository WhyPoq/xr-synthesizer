class_name SynthEnvelope
extends RefCounted

enum Stage { ATTACK, DECAY, SUSTAIN, RELEASE }

var stage: Stage = Stage.ATTACK
var level: float = 0.0
var _release_level: float = 0.0
var _attack: float
var _decay: float
var _release: float
var _sustain: float
var _smooth: float
var _rate: float = 0.0
var _follow32: float


func reset() -> void:
	stage = Stage.ATTACK
	level = 0.0
	_release_level = 0.0


func release() -> void:
	stage = Stage.RELEASE
	_release_level = level


func configure(attack: float, decay: float, sustain: float, release_time: float, rate: float) -> void:
	_attack = 1.0 / (attack * rate)
	_decay = (1.0 - sustain) / (decay * rate)
	_release = _release_level / (release_time * rate)
	_sustain = sustain
	if rate != _rate:
		_rate = rate
		_smooth = 1.0 - exp(-1.0 / (0.004 * rate))
		_follow32 = 1.0 - exp(-32.0 / (0.004 * rate))


func advance(frames: int = 1) -> float:
	match stage:
		Stage.ATTACK:
			level = minf(1.0, level + _attack * frames)
			if level >= 1.0:
				stage = Stage.DECAY
		Stage.DECAY:
			if level <= _sustain:
				stage = Stage.SUSTAIN
			else:
				level = maxf(_sustain, level - _decay * frames)
		Stage.SUSTAIN:
			var follow := _follow32 if frames == 32 else (1.0 - pow(1.0 - _smooth, frames) if frames > 1 else _smooth)
			level += (_sustain - level) * follow
		Stage.RELEASE:
			level = maxf(0.0, level - _release * frames)
	return level
