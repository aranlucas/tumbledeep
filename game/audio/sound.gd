class_name Sound extends Node
## Pooled sound effects and cross-faded music. All audio is made by tools/make_audio.ts.
var _voices: Array[AudioStreamPlayer] = []
var _next := 0
var _clips := {}
var _last := {}
var _music := AudioStreamPlayer.new()
var _track := ""
var _gem_t := 0.0
var _gem_n := 0

func _ready() -> void:
	for n: String in ["Music", "Sfx"]:
		if AudioServer.get_bus_index(n) < 0: AudioServer.add_bus(); AudioServer.set_bus_name(AudioServer.bus_count - 1, n)
	# Effects play below full volume so a four-player brawl stays clear of the limiter.
	var lim := AudioEffectHardLimiter.new(); lim.ceiling_db = -1.0; AudioServer.add_bus_effect(0, lim)
	for i in 20: var v := AudioStreamPlayer.new(); v.bus = "Sfx"; v.volume_db = -7.0; add_child(v); _voices.append(v)
	_music.bus = "Music"; add_child(_music); _music.finished.connect(func() -> void: _music.play())
	for f in ResourceLoader.list_directory("res://audio/sfx"): if f.ends_with(".wav"): _clips[StringName(f.get_basename())] = load("res://audio/sfx/" + f)

func play(id: StringName, vary := 0.0, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec()
	# Ten slimes popping at once should be one good pop, not mud.
	if not _clips.has(id) or now - _last.get(id, -1000) < 35: return
	_last[id] = now
	var v := _voices[_next]; _next = (_next + 1) % _voices.size()
	v.stream = _clips[id]; v.pitch_scale = pitch * randf_range(1.0 - vary, 1.0 + vary); v.play()

## Gems climb a scale while they keep coming.
func gem() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_gem_n = 0 if now - _gem_t > 0.7 else _gem_n + 1
	_gem_t = now
	const STEPS := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]
	play(&"gem", 0.0, pow(2.0, STEPS[mini(_gem_n / 2, 10)] / 12.0))

func music(track: String) -> void:
	if track == _track: return
	_track = track
	var t := create_tween(); t.tween_property(_music, "volume_db", -40.0, 0.35 if _music.playing else 0.01)
	t.tween_callback(func() -> void: _music.stream = load("res://audio/music/%s.wav" % track); _music.volume_db = -7.0; _music.play())
