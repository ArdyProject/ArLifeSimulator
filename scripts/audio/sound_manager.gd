extends Node
class_name SoundManager

var _crash_player: AudioStreamPlayer
var _footstep_player: AudioStreamPlayer
var _scream_player: AudioStreamPlayer
var _laugh_player: AudioStreamPlayer
var _wave_clear_player: AudioStreamPlayer
var _gunshot_player: AudioStreamPlayer
var _monster_die_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer

var _scream_streams: Array[AudioStream] = []
var _muted: bool = false
var _volume: float = 0.75
var _music_wanted: bool = false

var _last_scream_ms: int = 0
var _last_laugh_ms: int = 0
var _last_hit_ms: int = 0


func _ready() -> void:
	_crash_player = _make_player("res://assets/audio/crash_impact.wav", -2.0)
	_footstep_player = _make_player("res://assets/audio/footstep.wav", -9.0)
	_scream_player = _make_player("res://assets/audio/npc_scream_1.wav", -7.0)
	_laugh_player = _make_player("res://assets/audio/monster_laugh.wav", -3.0)
	_wave_clear_player = _make_player("res://assets/audio/wave_clear.wav", -6.0)
	_gunshot_player = _make_player("res://assets/audio/gunshot.wav", -6.5)
	_monster_die_player = _make_player("res://assets/audio/monster_die.wav", -3.5)
	_music_player = _make_player("res://assets/audio/horror_ambience.wav", -18.0)

	var s1 := load("res://assets/audio/npc_scream_1.wav") as AudioStream
	var s2 := load("res://assets/audio/npc_scream_2.wav") as AudioStream
	if s1 != null:
		_scream_streams.append(s1)
	if s2 != null:
		_scream_streams.append(s2)

	if _music_player.stream is AudioStreamWAV:
		var wav := _music_player.stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
	_music_player.finished.connect(_on_music_finished)
	_apply_volume()


func _make_player(res_path: String, base_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(res_path) as AudioStream
	p.volume_db = base_db
	p.set_meta("base_db", base_db)
	add_child(p)
	return p


func set_audio_prefs(muted: bool, volume: float) -> void:
	_muted = muted
	_volume = clampf(volume, 0.0, 1.0)
	_apply_volume()


func _apply_volume() -> void:
	var gain_db := -80.0 if (_muted or _volume <= 0.001) else linear_to_db(_volume)
	for p in [_crash_player, _footstep_player, _scream_player, _laugh_player, _wave_clear_player, _gunshot_player, _monster_die_player, _music_player]:
		if p != null:
			var base_db := float(p.get_meta("base_db", 0.0))
			p.volume_db = -80.0 if gain_db <= -79.0 else (base_db + gain_db)

	if _muted and _music_player != null and _music_player.playing:
		_music_player.stop()
	elif not _muted and _music_wanted and _music_player != null and not _music_player.playing:
		_music_player.play()


func set_horror_music_active(active: bool) -> void:
	_music_wanted = active
	if _music_player == null:
		return
	if active and not _muted:
		if not _music_player.playing:
			_music_player.play()
	else:
		if _music_player.playing:
			_music_player.stop()


func _on_music_finished() -> void:
	if _music_wanted and not _muted:
		_music_player.play()


func play_footstep(sprinting: bool) -> void:
	if _muted or _footstep_player == null or _footstep_player.stream == null:
		return
	_footstep_player.pitch_scale = randf_range(1.02, 1.18) if sprinting else randf_range(0.88, 1.02)
	_footstep_player.play()


func play_crash_impact() -> void:
	if _muted or _crash_player == null or _crash_player.stream == null:
		return
	_crash_player.pitch_scale = randf_range(0.94, 1.04)
	_crash_player.play()


func play_npc_scream(force: bool = false) -> void:
	if _muted or _scream_player == null or _scream_streams.is_empty():
		return
	var now := Time.get_ticks_msec()
	if not force and now - _last_scream_ms < 950:
		return
	_last_scream_ms = now
	_scream_player.stream = _scream_streams[randi() % _scream_streams.size()]
	_scream_player.pitch_scale = randf_range(0.92, 1.12)
	_scream_player.play()


func play_monster_laugh(force: bool = false) -> void:
	if _muted or _laugh_player == null or _laugh_player.stream == null:
		return
	var now := Time.get_ticks_msec()
	if not force and now - _last_laugh_ms < 2200:
		return
	_last_laugh_ms = now
	_laugh_player.pitch_scale = randf_range(0.95, 1.05)
	_laugh_player.play()


func play_wave_clear() -> void:
	if _muted or _wave_clear_player == null or _wave_clear_player.stream == null:
		return
	_wave_clear_player.play()


func play_gunshot() -> void:
	if _muted or _gunshot_player == null or _gunshot_player.stream == null:
		return
	_gunshot_player.pitch_scale = randf_range(0.94, 1.08)
	_gunshot_player.play()


func play_monster_hit() -> void:
	if _muted or _footstep_player == null or _footstep_player.stream == null:
		return
	var now := Time.get_ticks_msec()
	if now - _last_hit_ms < 90:
		return
	_last_hit_ms = now
	_footstep_player.pitch_scale = 1.65
	_footstep_player.play()


func play_monster_death() -> void:
	if _muted or _monster_die_player == null or _monster_die_player.stream == null:
		return
	_monster_die_player.pitch_scale = randf_range(0.95, 1.05)
	_monster_die_player.play()
