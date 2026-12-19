extends Node
## Sound effects (autoload "Sfx"). Sfx.play("card_play") picks one of the
## numbered variations (card_play_01..04.wav) in assets/sfx so repeats don't sound identical.
## Volume comes from the Master bus, set in Options.

const DIR := "res://assets/sfx/"
const VOICES := 16

var _streams := {}
var _players: Array = []
var _next := 0
var _last := {}                 # name -> msec last played, to stop machine-gun repeats


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func play(name: String, db := 0.0, pitch := 1.0, min_gap_ms := 45) -> void:
	if not _streams.has(name):
		var list := []
		for i in range(1, 5):
			var path := DIR + "%s_%02d.wav" % [name, i]
			if ResourceLoader.exists(path):
				list.append(load(path))
		_streams[name] = list
	var streams: Array = _streams[name]
	if streams.is_empty():
		return
	var now := Time.get_ticks_msec()
	if now - int(_last.get(name, -100000)) < min_gap_ms:
		return
	_last[name] = now
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = streams.pick_random()
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()


func _exit_tree() -> void:
	# Stop anything still playing so the streams are released cleanly on quit.
	for p in _players:
		p.stop()
		p.stream = null
	_streams.clear()
