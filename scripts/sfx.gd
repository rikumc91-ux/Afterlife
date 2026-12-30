# All sound is synthesised at start-up, so the game ships no audio files.
extends Node

const RATE = 22050

var sounds := {}
var voices := []
var music: AudioStreamPlayer
var next_voice := 0
var muted := false

func _ready() -> void:
	sounds = {
		"click": _tones([[660, 0.05]], 0.25),
		"coin": _tones([[988, 0.07], [1319, 0.16]], 0.3),
		"win": _tones([[523, 0.1], [659, 0.1], [784, 0.1], [1047, 0.3]], 0.3),
		"lose": _tones([[330, 0.15], [247, 0.3]], 0.3),
		"talk": _tones([[440, 0.04], [554, 0.05]], 0.18),
		"jump": _tones([[330, 0.05], [494, 0.08]], 0.2),
		"boom": _boom(),
		"pad0": _tones([[262, 0.28]], 0.4),
		"pad1": _tones([[330, 0.28]], 0.4),
		"pad2": _tones([[392, 0.28]], 0.4),
		"pad3": _tones([[523, 0.28]], 0.4),
	}
	for i in 5:
		var p = AudioStreamPlayer.new()
		add_child(p)
		voices.append(p)
	music = AudioStreamPlayer.new()
	music.stream = _ambient()
	music.volume_db = -14.0
	add_child(music)
	music.play()

func play(id: String) -> void:
	if muted or not sounds.has(id):
		return
	var p: AudioStreamPlayer = voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	p.stream = sounds[id]
	p.play()

func set_muted(value: bool) -> void:
	muted = value
	music.stream_paused = value

func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w

func _tones(notes: Array, volume: float) -> AudioStreamWAV:
	var data = PackedByteArray()
	for note in notes:
		var count = int(RATE * note[1])
		var start = data.size()
		data.resize(start + count * 2)
		for i in count:
			var t = float(i) / RATE
			var env = min(1.0, i / 200.0) * (1.0 - float(i) / count)
			var s = sin(TAU * note[0] * t) + 0.25 * sin(TAU * note[0] * 2.0 * t)
			data.encode_s16(start + i * 2, int(clamp(s * env * volume, -1.0, 1.0) * 32767))
	return _wav(data)

func _boom() -> AudioStreamWAV:
	var count = int(RATE * 0.8)
	var data = PackedByteArray()
	data.resize(count * 2)
	var low = 0.0
	for i in count:
		low = lerp(low, randf_range(-1.0, 1.0), 0.08)
		data.encode_s16(i * 2, int(clamp(low * pow(1.0 - float(i) / count, 2.0) * 1.6, -1.0, 1.0) * 32767))
	return _wav(data)

# A four-chord synth pad with a soft arpeggio, looped seamlessly.
func _ambient() -> AudioStreamWAV:
	var chords = [[220.0, 261.63, 329.63], [174.61, 220.0, 261.63], [130.81, 196.0, 329.63], [196.0, 246.94, 293.66]]
	var bar = int(RATE * 3.0)
	var data = PackedByteArray()
	data.resize(bar * chords.size() * 2)
	for c in chords.size():
		for i in bar:
			var t = float(i) / RATE
			var env = min(1.0, min(t / 0.4, (3.0 - t) / 0.4))
			var s = 0.0
			for f in chords[c]:
				s += sin(TAU * f * t) * 0.13
			var step = int(t / 0.375)
			var local = fmod(t, 0.375)
			s += sin(TAU * chords[c][step % 3] * 2.0 * t) * 0.12 * exp(-local * 9.0) * min(1.0, local * 200.0)
			data.encode_s16((c * bar + i) * 2, int(clamp(s * env, -1.0, 1.0) * 32767))
	var w = _wav(data)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = bar * chords.size()
	return w
